import test from 'node:test';
import assert from 'node:assert/strict';
import { setTimeout as delay } from 'node:timers/promises';
import { currentCryptoPrimitives, encodeBase64Url, EncryptedChannel, HostLink, NoiseHandshake } from '../main/ets/index.ts';

async function until(predicate) {
  for (let i = 0; i < 1000; i++) {
    if (predicate()) return;
    await delay(1);
  }
  assert.fail('Host state did not settle');
}

async function fixture(t, welcome = () => ({})) {
  const crypto = currentCryptoPrimitives();
  const hostKey = await crypto.generateX25519KeyPair();
  const key = await crypto.generateX25519KeyPair();
  const rounds = [];
  const states = [];
  const connections = [];
  const received = [];
  const dialer = {
    async dialDirect() {
      const handshake = await NoiseHandshake.create({ role: 'responder', pattern: 'IK', staticKey: hostKey });
      const round = { messages: [], requests: [], closed: false };
      rounds.push(round);
      let frameHandler;
      let closeHandler;
      let channel;
      round.send = value => channel.send({ kind: 'json', value });
      round.drop = () => closeHandler(1006);
      return {
        onFrame(handler) { frameHandler = handler; },
        onClose(handler) { closeHandler = handler; },
        close() { round.closed = true; },
        async send(frame) {
          if (!handshake.finished) {
            await handshake.readMessage(frame);
            const response = await handshake.writeMessage();
            channel = new EncryptedChannel(await handshake.split(), {
              write(bytes) { frameHandler(bytes); },
              message(message) {
                round.messages.push(message.value);
                if (message.value.type === 'request') round.requests.push(message.value);
              },
              end(error) { throw error; },
            });
            frameHandler(response);
          } else {
            if (round.blockWrites) await round.blockWrites;
            const before = round.messages.length;
            await channel.receive(frame);
            for (const message of round.messages.slice(before)) {
              if (message.type === 'hello') {
                round.hello = message;
                await round.send({
                  type: 'welcome', protocol: 4, resume: 'test-token',
                  host: { name: 'Desktop', platform: 'linux', version: '1' }, device: { id: 'phone' },
                  ...await welcome(rounds.length, message),
                });
              }
              if (message.type === 'ping') await round.send({ type: 'pong' });
            }
          }
        },
      };
    },
  };
  const link = new HostLink(dialer, { appVersion: '1', osVersion: 'HarmonyOS', device: { name: 'Phone', model: 'Test' } }, {
    onState(state) { states.push(state); },
    onConnected(host, resumed, deviceId) { connections.push({ host, resumed, deviceId }); },
    onReceive(raw) { received.push(JSON.parse(raw)); },
  });
  t.after(() => link.close());
  const id = encodeBase64Url(hostKey.publicKey);
  const host = { id, hostKey: id, name: 'Desktop', platform: 'linux', version: '1', route: 'direct',
    addresses: [{ host: '127.0.0.1', port: 1234 }] };
  link.start(host, key);
  await until(() => connections.length === 1);
  return { link, rounds, states, connections, received, dialer, host, key };
}

test('resume preserves read requests, retransmits unread requests with fresh wire IDs and carries receive cursor', async t => {
  const f = await fixture(t, round => round > 1 ? { resumed: { request: 1 } } : {});
  const one = f.link.send(JSON.stringify({ type: 'request', id: 41, method: 'sessions.prompt', params: {} }));
  const two = f.link.send(JSON.stringify({ type: 'request', id: 42, method: 'sessions.queue', params: {} }));
  await until(() => f.rounds[0].requests.length === 2);
  await f.rounds[0].send({ type: 'event', event: { type: 'session.summary' } });
  await until(() => f.received.length === 1);
  f.rounds[0].drop();
  await until(() => f.connections.length === 2 && f.rounds[1].requests.length === 1);
  assert.deepEqual(f.rounds[1].hello.resume, { token: 'test-token', received: 1 });
  assert.deepEqual(f.rounds[1].requests.map(request => [request.id, request.method]), [[3, 'sessions.queue']]);
  assert.equal(f.connections[1].resumed, true);
  await f.rounds[1].send({ type: 'response', id: 1, result: null });
  await f.rounds[1].send({ type: 'response', id: 3, result: { itemId: 'queued' } });
  await Promise.all([one, two]);
  assert.deepEqual(f.received.slice(1).map(message => message.id), [41, 42]);
  await until(() => f.rounds[1].messages.some(message => message.type === 'ack' && message.received === 3));
  assert.equal(f.states.includes('reconnecting'), true);
});

test('fresh host session rejects uncertain sent writes instead of replaying them', async t => {
  const f = await fixture(t);
  const pending = f.link.send(JSON.stringify({ type: 'request', id: 7, method: 'sessions.prompt', params: {} }));
  const failed = assert.rejects(pending, /host_restarted/);
  await until(() => f.rounds[0].requests.length === 1);
  f.rounds[0].drop();
  await failed;
  await until(() => f.connections.length === 2);
  assert.equal(f.rounds[1].requests.length, 0);
  const next = f.link.send(JSON.stringify({ type: 'request', id: 8, method: 'sessions.list', params: {} }));
  await until(() => f.rounds[1].requests.length === 1);
  assert.equal(f.rounds[1].requests[0].id, 1);
  await f.rounds[1].send({ type: 'response', id: 1, result: [] });
  await next;
});

test('background pace and network probes are control messages outside receive acknowledgement counts', async t => {
  const f = await fixture(t);
  f.link.setForeground(false);
  await until(() => f.rounds[0].messages.some(message => message.type === 'pace' && message.ms === 1000));
  f.link.setForeground(true);
  await until(() => f.rounds[0].messages.some(message => message.type === 'pace' && message.ms === 0));
  f.link.networkChanged(false);
  await until(() => f.rounds[0].messages.some(message => message.type === 'ping'));
  await f.rounds[0].send({ type: 'ping' });
  await until(() => f.rounds[0].messages.some(message => message.type === 'pong'));
  assert.deepEqual(f.received, []);
  assert.equal(f.rounds[0].messages.some(message => message.type === 'ack'), false);
});

test('closing rejects pending requests and closes the transport', async t => {
  const f = await fixture(t);
  const pending = f.link.send(JSON.stringify({ type: 'request', id: 9, method: 'sessions.queue', params: {} }));
  const failed = assert.rejects(pending, /host_restarted|offline/);
  await until(() => f.rounds[0].requests.length === 1);
  f.link.close();
  await failed;
  assert.equal(f.rounds[0].closed, true);
  await assert.rejects(f.link.send(JSON.stringify({ type: 'request', id: 10 })), /offline/);
});

test('oversized local messages fail once while the existing connection remains usable', async t => {
  const f = await fixture(t);
  const request = { type: 'request', id: 1, method: 'sessions.prompt', params: { text: 'x'.repeat(32 * 1024 * 1024) } };
  await assert.rejects(f.link.send(JSON.stringify(request)), /32 MiB/);
  assert.equal(f.connections.length, 1);
  assert.equal(f.rounds[0].closed, false);
  const next = f.link.send(JSON.stringify({ type: 'request', id: 2, method: 'sessions.list', params: {} }));
  await until(() => f.rounds[0].requests.length === 1);
  await f.rounds[0].send({ type: 'response', id: f.rounds[0].requests[0].id, result: [] });
  await next;
});

test('a resume started before expiry can finish after expiry without losing pending requests', async t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 100000 });
  let welcome;
  const heldWelcome = new Promise(resolve => { welcome = resolve; });
  const f = await fixture(t, round => round === 2 ? heldWelcome : {});
  const pending = f.link.send(JSON.stringify({ type: 'request', id: 1, method: 'sessions.prompt', params: {} }));
  let failure;
  pending.catch(error => { failure = error; });
  await until(() => f.rounds[0].requests.length === 1);
  f.link.setForeground(false);
  f.rounds[0].drop();
  await until(() => f.states.includes('reconnecting'));
  t.mock.timers.tick(299000);
  f.link.setForeground(true);
  await until(() => f.rounds[1]?.hello);
  t.mock.timers.tick(1000);
  await Promise.resolve();
  assert.equal(failure, undefined);
  welcome({ resumed: { request: 1 } });
  await until(() => f.connections.length === 2);
  await f.rounds[1].send({ type: 'response', id: 1, result: null });
  await pending;
  assert.equal(f.rounds[1].requests.length, 0);
});

test('a heartbeat queued behind an upload starts its timeout only after being written', async t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 100000 });
  const f = await fixture(t);
  let release;
  f.rounds[0].blockWrites = new Promise(resolve => { release = resolve; });
  const pending = f.link.send(JSON.stringify({ type: 'request', id: 1, method: 'sessions.prompt', params: {} }));
  let failure;
  pending.catch(error => { failure = error; });
  t.mock.timers.tick(2000);
  t.mock.timers.tick(4000);
  assert.equal(f.link.signal, 'connected');
  assert.equal(failure, undefined);
  assert.equal(f.rounds[0].messages.some(message => message.type === 'ping'), false);
  release();
  await until(() => f.rounds[0].requests.length === 1);
  await f.rounds[0].send({ type: 'response', id: 1, result: null });
  await pending;
  assert.equal(f.rounds[0].closed, false);
});

test('late relay candidates receive a full connection window', async t => {
  const f = await fixture(t);
  f.link.close();
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 100000 });
  const urls = Array.from({ length: 8 }, (_, index) => `https://relay-${index}.example`);
  const attempted = [];
  let connected = false;
  const link = new HostLink({
    async dialRelay(url) {
      attempted.push(url);
      if (url !== urls[5]) throw new Error('Unavailable');
      return f.dialer.dialDirect();
    },
  }, { appVersion: '1', osVersion: 'HarmonyOS', device: { name: 'Phone', model: 'Test' } }, {
    onState() {}, onReceive() {}, onConnected() { connected = true; },
  });
  t.after(() => link.close());
  link.start({ ...f.host, addresses: [], relay: { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls } }, f.key);
  for (let index = 0; index < 5; index++) {
    await delay(2);
    t.mock.timers.tick(2000);
  }
  await until(() => connected);
  assert.equal(attempted.includes(urls[5]), true);
  assert.equal(link.signal, 'connected');
});
