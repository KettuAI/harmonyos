import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';
import * as swarm from '../main/ets/state/SwarmProtocol.ts';
import { HostSessions } from '../main/ets/state/HostSessions.ts';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';

function createAppStoreClass() {
  const source = stripTypeScriptTypes(readFileSync(new URL('../main/ets/state/AppStore.ets', import.meta.url), 'utf8')
    .replace(/^@Observed\r?\n/gm, ''))
    .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
  const scope = {
    ...kit, ...swarm, HostSessions, isSessionPending: () => false, PreferencesDraftStorage: class {},
    ComposerDrafts: class { close() {} }, relayRegions: { officialPinOf: () => null }, accountSession: { state: { status: 'signedOut' } },
  };
  return new Function(...Object.keys(scope), `${source}\nreturn AppStore;`)(...Object.values(scope));
}

const swarmOf = (id, text) => ({
  swarmId: `sw-${id}`, title: 'Ship it', status: 'active', channels: ['main'],
  members: [
    { name: 'coordinator', conversationId: 'c0', sessionId: id, role: 'coordinator', state: 'working', workspaceMode: 'inherit' },
    { name: 'ui', conversationId: 'c1', sessionId: `${id}-ui`, role: 'worker', state: 'working', workspaceMode: 'share' },
  ],
  posts: [{ seq: 1, agent: 'ui', text, kind: 'normal', channel: 'main', mentions: [] }],
});
const patches = (sessionId, seq, changes) => ({
  type: 'event', event: { type: 'session.patches', batch: { sessionId, seq, patches: [{ op: 'session.update', changes }] } },
});

/** A store with one computer that holds a swarm: coordinator `id`, member `<id>-ui`. */
function setup(id) {
  const store = new (createAppStoreClass())();
  const wire = new LiveSessions('h1', 'Mac');
  const calls = [];
  let text = 'one';
  store.scheduleNotificationSync = () => {};
  store.refreshSwarmMemberAsks = () => {};
  store.requestHost = async (hostId, method, params) => {
    calls.push(`read ${params.sessionId}`);
    return params.sessionId === id
      ? { session: { id, swarm: swarmOf(id, text) } }
      : { session: { id: params.sessionId, subagent: { swarmMember: { coordinatorSessionId: id, name: 'ui', role: 'worker', workspaceMode: 'share' } } } };
  };
  store.clients.set('h1', {
    wire,
    async call(request) {
      calls.push(`${request.method} ${request.params.sessionId}`);
      return {};
    },
  });
  return {
    store, wire, calls,
    says: (next) => { text = next; },
    receive: (message) => store.receiveUpdate('h1', wire.receive(message)),
    shown: () => store.swarmSnapshotFor(`h1/${id}-ui`)?.posts.map((post) => post.text),
  };
}

test('a swarm panel opened from a member follows the swarm until it closes', async () => {
  const { store, calls, receive, shown } = setup('a0');
  store.activeSessionId = 'h1/a0-ui';
  await store.followSwarm('panel', 'h1/a0-ui');
  // Read once more after the watch began, so that no change falls in between.
  assert.deepEqual(calls.slice(-2), ['sessions.watch a0', 'read a0']);
  assert.deepEqual(shown(), ['one']);

  const heard = [];
  store.onHostEvent((hostId, event) => heard.push(event.type));
  const before = store.swarmRevision;
  receive(patches('a0', 7, { swarm: swarmOf('a0', 'two') }));
  assert.deepEqual(shown(), ['two']);
  assert.ok(store.swarmRevision > before);
  assert.deepEqual(heard, ['session.patches']);

  // What else happens in that session is not passed on.
  receive(patches('a0', 8, { title: 'Renamed' }));
  assert.equal(heard.length, 1);

  store.unfollowSwarm('panel');
  assert.equal(calls.at(-1), 'sessions.unwatch a0');
});

test('the session that is open stays watched, whichever panel closes', async () => {
  const { store, calls } = setup('b0');
  store.activeSessionId = 'h1/b0';
  await store.followSwarm('own', 'h1/b0');
  store.unfollowSwarm('own');
  assert.deepEqual(calls.filter((call) => !call.startsWith('read')), []);

  // The user opens the coordinator from the panel of a member.
  store.activeSessionId = 'h1/b0-ui';
  await store.followSwarm('first', 'h1/b0-ui');
  await store.followSwarm('second', 'h1/b0-ui');
  store.unfollowSwarm('first');
  store.activeSessionId = 'h1/b0';
  store.unfollowSwarm('second');
  assert.equal(calls.some((call) => call.startsWith('sessions.unwatch')), false);
});

test('a panel that closed before its swarm was known watches nothing', async () => {
  const { store, calls } = setup('c0');
  const opening = store.followSwarm('panel', 'h1/c0-ui');
  store.unfollowSwarm('panel');
  await opening;
  assert.equal(calls.some((call) => call.startsWith('sessions.')), false);
});

test('after a lost connection the panel watches and reads the swarm again', async () => {
  const { store, calls, shown, says } = setup('d0');
  await store.followSwarm('panel', 'h1/d0-ui');
  const again = /new Set\(this\.swarmFollowers\.values\(\)\)[\s\S]*?\n    \}\);/.exec(
    readFileSync(new URL('../main/ets/state/AppStore.ets', import.meta.url), 'utf8').split('private connected(')[1])[0];
  calls.length = 0;
  says('missed');
  new Function('host', stripTypeScriptTypes(again)).call(store, { id: 'h1' });
  await new Promise((resolve) => setTimeout(resolve, 5));
  assert.deepEqual(calls, ['sessions.watch d0', 'read d0']);
  assert.deepEqual(shown(), ['missed']);
});

test('a coordinator that is opened gets its whole thread, not only its swarm', () => {
  const wire = new LiveSessions('h1', 'Mac');
  wire.watchSwarm('e0');
  assert.equal(wire.receive(patches('e0', 3, { swarm: swarmOf('e0', 'x') })).hostEvent.type, 'session.patches');
  const open = wire.openSession('e0')[1];
  wire.receive({ type: 'response', id: open.id, result: { session: { id: 'e0', agentId: 'claude-code', status: 'ready', title: 'Lead' }, entries: [], seq: 3 } });
  const update = wire.receive(patches('e0', 4, { title: 'Renamed' }));
  assert.equal(update.hostEvent, undefined);
  assert.equal(update.thread.sessionId, 'e0');
});
