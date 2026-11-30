import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';
import { HostSessions } from '../main/ets/state/HostSessions.ts';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';
import { withSessionChanges, withThread } from '../main/ets/state/SessionUpdates.ts';

const source = stripTypeScriptTypes(readFileSync(new URL('../main/ets/state/AppStore.ets', import.meta.url), 'utf8')
  .replace(/^@Observed\r?\n/gm, ''))
  .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
const factory = new Function(...Object.keys(kit), 'HostSessions', 'withSessionChanges', 'withThread', 'util',
  'readDraft', 'writeDraft', source + '\nreturn AppStore;');

function setup(t, status = 'ready', entries = [], saved = new Map()) {
  const storage = { fail: false };
  const Store = factory(...Object.values(kit), HostSessions, withSessionChanges, withThread,
    { generateRandomUUID: randomUUID }, id => saved.get(id) ?? { text: '', held: [] },
    async (id, draft) => {
      if (storage.fail) throw new Error('Disk unavailable');
      saved.set(id, structuredClone(draft));
    });
  const store = new Store();
  const id = 'host/session';
  const wire = new LiveSessions('host', 'Desktop');
  wire.identify('Desktop', 'phone', false);
  const requests = wire.openSession('session');
  wire.receive({ type: 'response', id: requests[0].id, result: null });
  const update = wire.receive({ type: 'response', id: requests[1].id, result: {
    session: { id: 'session', title: 'Test', agentId: 'codex', status, updatedAt: 1 }, entries, seq: 0,
  } });
  store.hosts = [{ id: 'host', name: 'Desktop', connection: 'direct', signal: 'connected' }];
  store.sessions = [{ ...update.summary, id }];
  store.activeSessionId = id;
  store.readySession = id;
  store.installThread(id, update.thread);
  store.syncSelection();
  const calls = [];
  const fixture = { store, id, wire, calls, saved, storage, fail: null };
  const client = {
    wire,
    close() { wire.reset(); },
    async call(request) {
      calls.push(request);
      if (fixture.fail) {
        const error = fixture.fail(request);
        if (error) throw error;
      }
      return wire.receive({ type: 'response', id: request.id,
        result: request.method === 'sessions.queue' ? { itemId: 'queued' } : null });
    },
  };
  store.clients.set('host', client);
  t.after(() => {
    clearTimeout(store.heldTimer);
    for (const timer of store.draftTimers.values()) clearTimeout(timer);
  });
  return fixture;
}

test('a closed session with history accepts a new prompt and keeps the previous reply', async t => {
  const f = setup(t, 'closed', [{ id: 'previous', kind: 'agent', markdown: 'Earlier reply' }]);
  f.store.setDraft(f.id, 'Continue');
  assert.equal(await f.store.sendMessage(f.id, f.store.activeDraft.text), true);
  assert.deepEqual(f.calls.map(request => request.method), ['sessions.prompt']);
  assert.deepEqual(f.store.activeThread.entries.map(entry => entry.text), ['Earlier reply', 'Continue']);
});

test('typing updates the composer without publishing changes to the conversation page', t => {
  const f = setup(t, 'ready', [{ id: 'reply', kind: 'agent', markdown: 'First.\n\nSecond.' }]);
  const pageWrites = [];
  const store = new Proxy(f.store, {
    set(target, key, value) {
      pageWrites.push(key);
      return Reflect.set(target, key, value);
    },
  });
  for (const text of ['h', 'he', 'hey']) store.setDraft(f.id, text);
  assert.equal(store.activeDraft.text, 'hey');
  assert.deepEqual(pageWrites, []);
});

test('normal send uses prompt when idle and queues while running or awaiting approval', async t => {
  for (const status of ['ready', 'running', 'awaiting_permission']) {
    const f = setup(t, status);
    f.store.setDraft(f.id, 'Hello');
    assert.equal(await f.store.sendMessage(f.id, 'Hello'), true);
    assert.equal(f.calls[0].method, status === 'ready' ? 'sessions.prompt' : 'sessions.queue');
    assert.equal(f.store.activeDraft.text, '');
    if (status === 'ready') {
      assert.equal(f.store.activeThread.entries[0].text, 'Hello');
      await f.store.sendMessage(f.id, 'Follow up');
      assert.equal(f.calls[1].method, 'sessions.queue');
    }
  }
});

test('denial notes are sent once and standalone denials queue and send the replacement', async t => {
  for (const note of [true, false]) {
    const f = setup(t, 'awaiting_permission', [{ id: 'approval', kind: 'tool',
      permission: { requestId: 'permission', options: [{ id: 'deny', kind: 'reject_once', note }] } }]);
    await f.store.sendMessage(f.id, 'Do this instead', 'deny');
    assert.deepEqual(f.calls.map(request => request.method),
      note ? ['permissions.respond'] : ['permissions.respond', 'sessions.queue', 'sessions.sendNow']);
    assert.equal(f.calls[0].params.note, note ? 'Do this instead' : undefined);
  }
});

test('reconnecting stores messages and drains them through queue in order', async t => {
  const f = setup(t, 'running');
  f.store.hosts = [{ ...f.store.hosts[0], signal: 'reconnecting', connection: 'offline' }];
  await f.store.sendMessage(f.id, 'First');
  await f.store.sendMessage(f.id, 'Second');
  assert.equal(f.calls.length, 0);
  assert.deepEqual(f.store.activeDraft.held.map(item => item.text), ['First', 'Second']);
  await f.store.persistDraft(f.id);
  assert.equal(f.saved.get(f.id).held.length, 2);
  f.store.hosts = [{ ...f.store.hosts[0], signal: 'connected', connection: 'direct' }];
  await f.store.flushHeld(f.id);
  assert.deepEqual(f.calls.map(request => request.params.content[0].text), ['First', 'Second']);
  assert.deepEqual(f.calls.map(request => request.method), ['sessions.queue', 'sessions.queue']);
  assert.equal(f.store.activeDraft.held.length, 0);
});

test('failed prompt restores editable draft but failed immediate send retains an accepted host queue item', async t => {
  const f = setup(t);
  f.store.setDraft(f.id, 'Keep this text');
  f.fail = () => new Error('host_restarted');
  assert.equal(await f.store.sendMessage(f.id, 'Keep this text'), false);
  assert.equal(f.store.activeDraft.text, 'Keep this text');
  assert.equal(f.store.activeThread.entries.length, 0);
  assert.equal(f.store.sessionIssue, 'send');
  f.fail = request => request.method === 'sessions.sendNow' ? new Error('cannot steer') : null;
  f.store.setDraft(f.id, 'Queued');
  assert.equal(await f.store.sendMessage(f.id, 'Queued', 'now'), false);
  assert.equal(f.store.activeDraft.text, '');
  assert.equal(f.store.activeThread.entries.length, 0);
});

test('held messages survive another network loss and failed unqueue never replaces the draft', async t => {
  const f = setup(t);
  f.store.hosts[0] = { ...f.store.hosts[0], signal: 'reconnecting', connection: 'offline' };
  await f.store.sendMessage(f.id, 'Retain');
  f.store.hosts[0] = { ...f.store.hosts[0], signal: 'connected', connection: 'direct' };
  f.fail = () => new Error('offline');
  await f.store.flushHeld(f.id);
  assert.equal(f.store.activeDraft.held[0].text, 'Retain');
  f.store.setDraft(f.id, 'Existing draft');
  await f.store.queueAction(f.id, { id: 'queued', text: 'Old item', textOnly: true }, 'edit');
  assert.equal(f.store.activeDraft.text, 'Existing draft');
});

test('closing or resetting a session restores failed text, while confirmed echoes survive reset without duplication', async t => {
  for (const echoed of [false, true]) {
    const f = setup(t);
    f.fail = () => {
      if (echoed) {
        f.wire.receive({ type: 'event', event: { type: 'session.patches', batch: {
          sessionId: 'session', seq: 1, patches: [{ op: 'entry.add', entry: {
            id: 'echo', kind: 'user', device: { id: 'phone' }, content: [{ type: 'text', text: 'Sent' }],
          } }],
        } } });
      }
      f.store.setDraft(f.id, 'New draft');
      f.wire.reset();
      return new Error('offline');
    };
    f.store.setDraft(f.id, 'Sent');
    assert.equal(await f.store.sendMessage(f.id, 'Sent'), false);
    assert.equal(f.store.activeDraft.text, echoed ? 'New draft' : 'Sent\n\nNew draft');
  }
});

test('deny and send prefers reject_once regardless of host option ordering', async t => {
  for (const kinds of [['reject_always', 'reject_once'], ['reject_once', 'reject_always'], ['reject_always']]) {
    const f = setup(t, 'awaiting_permission', [{ id: 'approval', kind: 'tool',
      permission: { requestId: 'permission', options: kinds.map(kind => ({ id: kind, kind, note: true })) } }]);
    await f.store.sendMessage(f.id, 'Replacement', 'deny');
    assert.equal(f.calls[0].params.optionId, kinds.includes('reject_once') ? 'reject_once' : 'reject_always');
    assert.equal(f.calls.length, 1);
  }
});

test('failed held-message persistence restores text and reports failure', async t => {
  const f = setup(t);
  f.store.hosts = [{ ...f.store.hosts[0], signal: 'reconnecting', connection: 'offline' }];
  f.storage.fail = true;
  f.store.setDraft(f.id, 'Important');
  assert.equal(await f.store.sendMessage(f.id, 'Important'), false);
  assert.equal(f.store.activeDraft.text, 'Important');
  assert.equal(f.store.activeDraft.held.length, 0);
  assert.equal(f.store.sessionIssues.get(f.id), 'draft');
  assert.equal(f.calls.length, 0);
});

test('a failed held-message removal remains visible for retry', async t => {
  const f = setup(t);
  f.store.hosts = [{ ...f.store.hosts[0], signal: 'reconnecting', connection: 'offline' }];
  await f.store.sendMessage(f.id, 'Pending');
  const item = f.store.activeDraft.held[0];
  f.storage.fail = true;
  await f.store.removeHeld(f.id, item.id);
  assert.equal(f.store.activeDraft.held[0].id, item.id);
  assert.equal(f.store.sessionIssue, 'draft');
});

test('accepted held messages with failed removal are restored for confirmation after restart', async t => {
  const f = setup(t);
  f.store.hosts = [{ ...f.store.hosts[0], signal: 'reconnecting', connection: 'offline' }];
  await f.store.sendMessage(f.id, 'Potentially accepted');
  f.store.hosts = [{ ...f.store.hosts[0], signal: 'connected', connection: 'direct' }];
  f.fail = () => { f.storage.fail = true; return null; };
  await f.store.flushHeld(f.id);
  assert.equal(f.calls.length, 1);
  assert.equal(f.saved.get(f.id).held[0].sending, true);
  const restored = setup(t, 'ready', [], f.saved);
  const draft = restored.store.loadDraft(restored.id);
  assert.equal(draft.text, 'Potentially accepted');
  assert.equal(draft.held.length, 0);
  await restored.store.flushHeld(restored.id);
  assert.equal(restored.calls.length, 0);
  assert.equal(restored.store.sessionIssues.get(restored.id), 'delivery');
});

test('host initialization failure can retry credential loading with a new link', async t => {
  const f = setup(t);
  let attempts = 0;
  f.store.savedHosts.set('host', { id: 'host', name: 'Desktop', addresses: [] });
  f.store.newLink = () => ({
    async connect() { if (++attempts === 1) throw new Error('Asset store unavailable'); },
    disconnect() {},
  });
  await f.store.reconnect('host');
  assert.equal(f.store.connections.has('host'), false);
  await f.store.reconnect('host');
  assert.equal(attempts, 2);
  assert.equal(f.store.connections.has('host'), true);
});

