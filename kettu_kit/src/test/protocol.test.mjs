// End-to-end protocol verification for @kettu/kit against Kettu's 4 shared test vector suites.

import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  applyThreadPatch,
  bytesEqual,
  createDemoSessions,
  createDemoThreads,
  currentCryptoPrimitives,
  decodeBase64Url,
  decodeHex,
  decodePairing,
  decodeSealedEnvelope,
  encodeBase64Url,
  encodeHex,
  encodePairing,
  EncryptedChannel,
  groupInboxSessions,
  groupPairCode,
  linkPairingCode,
  NoiseHandshake,
  openPush,
  pairCode,
  pairingLink,
  parseDeviceToRelay,
  parseHostToRelay,
  parsePairingLink,
  parsePushRequest,
  parseRelayHosts,
  parseRelayInfo,
  parseRelayToHost,
  pushRequestText,
  pushTag,
  relayHostId,
  relayList,
  relayRefusal,
  sealPushBytes,
  signInText,
  signRelayChallenge,
  tokenizeCodeLine,
  utf8Decode,
  utf8Encode,
  verifyRelaySignature,
} from '../main/ets/index.ts';

const testDir = dirname(fileURLToPath(import.meta.url));
const readVector = (name) => JSON.parse(readFileSync(resolve(testDir, 'vectors', name), 'utf8'));

test('Noise_IK and Noise_IKpsk1 match shared noise-vectors.json byte-for-byte', async () => {
  const { vectors } = readVector('noise-vectors.json');
  const crypto = currentCryptoPrimitives();

  for (const vec of vectors) {
    const pattern = vec.protocol_name.includes('IKpsk1') ? 'IKpsk1' : 'IK';
    const initStatic = await crypto.importX25519KeyPair(decodeHex(vec.init_static));
    const initEphemeral = await crypto.importX25519KeyPair(decodeHex(vec.init_ephemeral));
    const respStatic = await crypto.importX25519KeyPair(decodeHex(vec.resp_static));
    const respEphemeral = await crypto.importX25519KeyPair(decodeHex(vec.resp_ephemeral));

    assert.equal(encodeHex(respStatic.publicKey), vec.init_remote_static);

    const initiator = await NoiseHandshake.create({
      pattern,
      role: 'initiator',
      staticKey: initStatic,
      ephemeral: initEphemeral,
      remoteStaticKey: decodeHex(vec.init_remote_static),
      prologue: decodeHex(vec.init_prologue),
      psk: vec.init_psks ? decodeHex(vec.init_psks[0]) : undefined,
    });
    const responder = await NoiseHandshake.create({
      pattern,
      role: 'responder',
      staticKey: respStatic,
      ephemeral: respEphemeral,
      prologue: decodeHex(vec.resp_prologue),
      psk: vec.resp_psks ? decodeHex(vec.resp_psks[0]) : undefined,
      accept: (pub) => bytesEqual(pub, initStatic.publicKey),
    });

    // Handshake message 1: initiator -> responder
    const m1 = await initiator.writeMessage(decodeHex(vec.messages[0].payload));
    assert.equal(encodeHex(m1), vec.messages[0].ciphertext);
    const p1 = await responder.readMessage(m1);
    assert.equal(encodeHex(p1), vec.messages[0].payload);

    // Handshake message 2: responder -> initiator
    const m2 = await responder.writeMessage(decodeHex(vec.messages[1].payload));
    assert.equal(encodeHex(m2), vec.messages[1].ciphertext);
    const p2 = await initiator.readMessage(m2);
    assert.equal(encodeHex(p2), vec.messages[1].payload);

    assert.equal(encodeHex(initiator.handshakeHash), vec.handshake_hash);
    assert.equal(encodeHex(responder.handshakeHash), vec.handshake_hash);

    const initTransport = await initiator.split();
    const respTransport = await responder.split();

    // Transport messages alternate initiator -> responder and responder -> initiator
    for (let i = 2; i < vec.messages.length; i++) {
      const sender = i % 2 === 0 ? initTransport.send : respTransport.send;
      const receiver = i % 2 === 0 ? respTransport.receive : initTransport.receive;
      const ct = await sender.encrypt(decodeHex(vec.messages[i].payload));
      assert.equal(encodeHex(ct), vec.messages[i].ciphertext);
      const pt = await receiver.decrypt(ct);
      assert.equal(encodeHex(pt), vec.messages[i].payload);
    }
  }
});

test('Discovery single and group 6-digit codes match shared pair-code-vectors.json', async () => {
  const vectors = readVector('pair-code-vectors.json');

  for (const item of vectors.single) {
    const code = await pairCode(
      decodeBase64Url(item.hash),
      decodeBase64Url(item.hostNonce),
      decodeBase64Url(item.deviceNonce)
    );
    assert.equal(code, item.code);
  }

  for (const item of vectors.group) {
    const parts = item.hosts.map((h) => ({
      relayId: h.relayId,
      hash: decodeBase64Url(h.hash),
      hostNonce: decodeBase64Url(h.hostNonce),
      deviceNonce: decodeBase64Url(h.deviceNonce),
    }));
    const code = await groupPairCode(parts);
    assert.equal(code, item.code);
  }
});

test('Relay host IDs, sign-in signatures, close codes, and parsers match relay-vectors.json', async () => {
  const vectors = readVector('relay-vectors.json');
  const crypto = currentCryptoPrimitives();

  const seed = decodeBase64Url(vectors.key.seed);
  const keyPair = await crypto.importEd25519KeyPair(seed);
  assert.equal(encodeBase64Url(keyPair.publicKey), vectors.key.publicKey);
  assert.equal(await relayHostId(keyPair.publicKey), vectors.key.id);

  assert.equal(
    utf8Decode(signInText(vectors.signIn.origin, vectors.key.id, vectors.signIn.nonce)),
    vectors.signIn.text
  );
  const sig = await signRelayChallenge(
    seed,
    vectors.signIn.origin,
    vectors.key.id,
    vectors.signIn.nonce
  );
  assert.equal(sig, vectors.signIn.signature);
  assert.equal(
    await verifyRelaySignature(
      keyPair.publicKey,
      decodeBase64Url(sig),
      utf8Encode(vectors.signIn.text)
    ),
    true
  );

  for (const [code, expected] of Object.entries(vectors.closes)) {
    assert.equal(relayRefusal(Number(code)), expected);
  }

  for (const msg of vectors.hostMessages.valid) {
    assert.notEqual(parseHostToRelay(msg), null, `Expected valid host message: ${msg}`);
  }
  for (const msg of vectors.hostMessages.invalid) {
    assert.equal(parseHostToRelay(msg), null, `Expected invalid host message: ${msg}`);
  }

  for (const msg of vectors.relayMessages.valid) {
    assert.notEqual(parseRelayToHost(msg), null, `Expected valid relay message: ${msg}`);
  }
  for (const msg of vectors.relayMessages.invalid) {
    assert.equal(parseRelayToHost(msg), null, `Expected invalid relay message: ${msg}`);
  }

  for (const msg of vectors.deviceMessages.valid) {
    assert.notEqual(parseDeviceToRelay(msg), null, `Expected valid device message: ${msg}`);
  }
  for (const msg of vectors.deviceMessages.invalid) {
    assert.equal(parseDeviceToRelay(msg), null, `Expected invalid device message: ${msg}`);
  }

  const info = parseRelayInfo(vectors.info.answer);
  assert.notEqual(info, null);
  assert.deepEqual(relayList('https://relay.kettu.sh', info.regions), vectors.info.list);

  assert.notEqual(parseRelayHosts(vectors.hosts.valid), null);
  for (const bad of vectors.hosts.invalid) {
    assert.equal(parseRelayHosts(bad), null);
  }
});

test('End-to-end encrypted push envelopes, tags, and requests match push-vectors.json', async () => {
  const vectors = readVector('push-vectors.json');
  const crypto = currentCryptoPrimitives();

  const hostSeed = decodeBase64Url(vectors.keys.hostSeed);
  const hostPub = decodeBase64Url(vectors.keys.hostPublicKey);
  const devicePair = await crypto.importX25519KeyPair(decodeBase64Url(vectors.keys.devicePrivateKey));
  const ephPair = await crypto.importX25519KeyPair(decodeBase64Url(vectors.keys.ephemeralPrivateKey));

  assert.equal(encodeBase64Url(devicePair.publicKey), vectors.keys.devicePublicKey);
  assert.equal(encodeBase64Url(ephPair.publicKey), vectors.keys.ephemeralPublicKey);

  for (const [subject, expectedTag] of Object.entries(vectors.tags)) {
    assert.equal(await pushTag(devicePair.publicKey, vectors.keys.hostId, subject), expectedTag);
  }

  for (const item of vectors.sealed) {
    const sealed = await sealPushBytes(
      utf8Encode(item.body),
      devicePair.publicKey,
      hostSeed,
      ephPair
    );
    assert.equal(encodeBase64Url(sealed), item.envelope);

    const opened = await openPush(decodeSealedEnvelope(item.envelope), devicePair);
    assert.notEqual(opened, null);
    assert.equal(utf8Decode(opened.body), item.body);
    assert.equal(encodeBase64Url(opened.signature), item.signature);
    assert.equal(encodeBase64Url(opened.signed), item.signed);
    assert.equal(await verifyRelaySignature(hostPub, opened.signature, opened.signed), true);
  }

  assert.equal(
    utf8Decode(pushRequestText(vectors.request.origin, vectors.request.id, vectors.request.body)),
    vectors.request.text
  );
  const reqSig = await crypto.ed25519Sign(hostSeed, utf8Encode(vectors.request.text));
  assert.equal(encodeBase64Url(reqSig), vectors.request.signature);

  for (const valid of vectors.requests.valid) {
    assert.notEqual(parsePushRequest(valid), null);
  }
  for (const invalid of vectors.requests.invalid) {
    assert.equal(parsePushRequest(invalid), null);
  }
});

test('Pairing v1/v2/v3 roundtrip, link parsing, and 6-digit link verification code', async () => {
  const crypto = currentCryptoPrimitives();
  const hostKey = crypto.randomBytes(32);
  const secret = crypto.randomBytes(32);
  const pin = encodeBase64Url(crypto.randomBytes(32));

  const payload = {
    version: 3,
    hostKey,
    secret,
    addresses: [{ host: '192.168.1.24', port: 4831 }],
    relay: {
      id: 'eh7ddx5bksrgcytl7bkai36se4',
      urls: ['https://relay.kettu.sh'],
      pin,
    },
  };

  const encoded = encodePairing(payload);
  const decoded = decodePairing(encoded);
  assert.notEqual(decoded, null);
  assert.equal(decoded.version, 3);
  assert.equal(bytesEqual(decoded.hostKey, hostKey), true);
  assert.equal(bytesEqual(decoded.secret, secret), true);
  assert.equal(decoded.relay?.pin, pin);
  assert.deepEqual(decoded.addresses, payload.addresses);

  const link = pairingLink(payload);
  const parsed = parsePairingLink(link);
  assert.notEqual(parsed, null);
  assert.equal(parsed.relay?.id, payload.relay.id);

  const hash = new Uint8Array(32).fill(7);
  const code = await linkPairingCode(hash);
  assert.match(code, /^\d{6}$/);
  assert.equal(await linkPairingCode(hash), code);
});

test('EncryptedChannel roundtrips JSON, fragmented binary streams, and automatic rekey', async () => {
  const crypto = currentCryptoPrimitives();
  const clientKey = await crypto.generateX25519KeyPair();
  const hostKey = await crypto.generateX25519KeyPair();

  const initiator = await NoiseHandshake.create({
    pattern: 'IK',
    role: 'initiator',
    staticKey: clientKey,
    remoteStaticKey: hostKey.publicKey,
  });
  const responder = await NoiseHandshake.create({
    pattern: 'IK',
    role: 'responder',
    staticKey: hostKey,
    accept: (pub) => bytesEqual(pub, clientKey.publicKey),
  });

  const m1 = await initiator.writeMessage();
  await responder.readMessage(m1);
  const m2 = await responder.writeMessage();
  await initiator.readMessage(m2);

  const initCiphers = await initiator.split();
  const respCiphers = await responder.split();

  const received = [];
  let clientEndError = null;
  let hostEndError = null;

  const hostChannel = new EncryptedChannel(respCiphers, {
    write: (frame) => {
      void clientChannel.receive(frame);
    },
    message: (msg) => received.push(msg),
    end: (err) => {
      hostEndError = err;
    },
  });

  const clientChannel = new EncryptedChannel(
    initCiphers,
    {
      write: (frame) => {
        void hostChannel.receive(frame);
      },
      message: () => {},
      end: (err) => {
        clientEndError = err;
      },
    },
    { rekeyBytes: 512 }
  );

  await clientChannel.send({ kind: 'json', value: { type: 'hello', client: 'harmonyos' } });
  const bigChunk = new Uint8Array(90_000);
  for (let i = 0; i < bigChunk.length; i++) {
    bigChunk[i] = i & 0xff;
  }
  await clientChannel.send({ kind: 'bytes', stream: 42, data: bigChunk });
  await clientChannel.send({ kind: 'json', value: { type: 'ping' } }, { priority: 'high' });

  // Wait for queued receive promises to settle
  await new Promise((r) => setTimeout(r, 30));

  assert.equal(clientEndError, null);
  assert.equal(hostEndError, null);
  assert.equal(received.length, 3);
  assert.deepEqual(received[0], { kind: 'json', value: { type: 'hello', client: 'harmonyos' } });
  assert.equal(received[1].kind, 'bytes');
  assert.equal(received[1].stream, 42);
  assert.equal(bytesEqual(received[1].data, bigChunk), true);
  assert.deepEqual(received[2], { kind: 'json', value: { type: 'ping' } });
});

test('Inbox prioritization, thread patch reducer, and syntax highlighter', () => {
  const sessions = createDemoSessions();
  const grouped = groupInboxSessions(sessions, null, '');
  assert.equal(grouped.needsYou.length, 2);
  assert.equal(grouped.running.length, 1);
  assert.equal(grouped.recent.length, 2);

  const filtered = groupInboxSessions(sessions, 'host-linux', 'scroll');
  assert.equal(filtered.running.length, 1);
  assert.equal(filtered.needsYou.length, 0);

  const thread = createDemoThreads()['sess-harmony-kit'];
  const afterApprove = applyThreadPatch(thread, {
    type: 'permission.resolve',
    requestId: 'req-run-tests',
    optionId: 'allow',
  });
  const permEntry = afterApprove.entries.find((e) => e.id === 'e-4');
  assert.equal(permEntry?.permission?.resolvedOptionId, 'allow');

  const tokens = tokenizeCodeLine('export async function connect(port: number) { return 4831; } // ok');
  assert.equal(tokens.some((t) => t.kind === 'keyword' && t.text === 'async'), true);
  assert.equal(tokens.some((t) => t.kind === 'number' && t.text === '4831'), true);
  assert.equal(tokens.some((t) => t.kind === 'comment'), true);
});
