import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';
import { AttachmentDraft, restoredTile } from '../main/ets/state/AttachmentDraft.ts';
import { folderQuery, parentFolder } from '../main/ets/state/HostFolderPath.ts';
import { HostSessions } from '../main/ets/state/HostSessions.ts';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';
import { withSessionChanges, withThread } from '../main/ets/state/SessionUpdates.ts';
import { buildGlobalNeedItems, isSessionPending, pendingAskReadKey } from '../main/ets/state/RequestStore.ts';

const source = stripTypeScriptTypes(readFileSync(new URL('../main/ets/state/AppStore.ets', import.meta.url), 'utf8')
  .replace(/^@Observed\r?\n/gm, ''))
  .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
const factory = new Function(...Object.keys(kit), 'HostSessions', 'AttachmentDraft', 'restoredTile', 'withSessionChanges', 'withThread',
  'buildGlobalNeedItems', 'isSessionPending', 'pendingAskReadKey', 'showAppToast', 'askLinkConfirmation', 'writeAppearancePref',
  'APPEARANCE_KEY_HOST_FILTER', 'APPEARANCE_KEY_HOME_BOT_ORDER',
  'util', 'readDraft', 'writeDraft', source + '\nreturn AppStore;');

function setup(t, status = 'ready', entries = [], saved = new Map()) {
  const storage = { fail: false };
  const Store = factory(...Object.values(kit), HostSessions, AttachmentDraft, restoredTile, withSessionChanges, withThread,
    buildGlobalNeedItems, isSessionPending, pendingAskReadKey, () => {}, () => true, () => {},
    'hostFilter', 'homeBotOrder',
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
    async call(request, bytes) {
      calls.push(request);
      if (fixture.fail) {
        const error = fixture.fail(request);
        if (error) throw error;
      }
      if (fixture.respond) {
        const result = await fixture.respond(request, bytes);
        return wire.receive({ type: 'response', id: request.id, result });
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

test('browse and add use the selected computer and its returned project path', async t => {
  const f = setup(t);
  const projectPath = 'E:\\通信系统实验';
  connectSearchHost(t, f, 'second', request => {
    switch (request.method) {
      case 'paths.drives': return { type: 'response', result: ['C:\\', 'E:\\'] };
      case 'paths.complete':
        assert.equal(request.params.path, 'E:\\');
        return { type: 'response', result: { folder: 'E:\\', exact: { kind: 'folder' },
          entries: [{ name: '通信系统实验', kind: 'folder' }, { name: '.git', kind: 'folder' },
            { name: 'file', kind: 'file' }] } };
      case 'projects.add':
        assert.equal(request.params.path, projectPath);
        return { type: 'response', result: { path: projectPath, name: '实验' } };
      default: throw Error(request.method);
    }
  });
  const drives = await f.store.listDrives('second');
  const listing = await f.store.listFolder('second', folderQuery(drives[1], true));
  assert.deepEqual(listing, { folder: 'E:\\', readable: true, children: ['通信系统实验'] });
  const added = await f.store.addProject('second', listing.folder + listing.children[0]);
  assert.equal(added.path, projectPath);
  assert.equal(added.name, '实验');
  await assert.rejects(f.store.addProject('offline', projectPath), /offline/);
});

test('remote folder navigation preserves POSIX, drive and share roots', () => {
  assert.equal(folderQuery('~', true), '~\\');
  assert.equal(folderQuery('~', false), '~/');
  assert.equal(parentFolder('E:\\code', true), 'E:\\');
  assert.equal(parentFolder('E:\\', true), '');
  assert.equal(parentFolder('\\\\server\\share\\lab', true), '\\\\server\\share');
  assert.equal(parentFolder('\\\\server\\share', true), undefined);
  assert.equal(parentFolder('/a\\b', false), '/');
  assert.equal(parentFolder('/', false), undefined);
});

test('empty directories can be opened and missing directories cannot', async t => {
  const f = setup(t);
  f.respond = req => ({ folder: req.params.path, entries: [], exact: req.params.path === '/empty/' ? { kind: 'folder' } : null });
  assert.equal((await f.store.listFolder('host', '/empty/')).readable, true);
  assert.equal((await f.store.listFolder('host', '/gone/')).readable, false);
  f.respond = () => ({});
  await assert.rejects(f.store.addProject('host', '/gone'), /Missing project/);
});

function connectSearchHost(t, fixture, hostId, reply) {
  const client = new HostSessions(hostId, 'Desktop', async raw => {
    const request = JSON.parse(raw);
    fixture.calls.push({ ...request, hostId });
    const message = await reply(request);
    client.receive({ ...message, id: request.id });
  }, update => fixture.store.receiveUpdate(hostId, update));
  fixture.store.clients.set(hostId, client);
  t.after(() => client.close());
  return client;
}

test('store search returns host-qualified jump targets and routines through real host calls', async t => {
  const f = setup(t);
  f.store.hosts.push({ id: 'other', connection: 'direct', signal: 'connected' });
  const sessions = f.store.sessions;
  for (const hostId of ['host', 'other']) {
    connectSearchHost(t, f, hostId, request => ({ type: 'response', result: request.method === 'sessions.search'
      ? { hits: [{ sessionId: 'session', entryId: 'message', pos: 12, snippet: 'Found', matches: 2 }], indexing: { done: 0, total: 1 } }
      : { routines: [{ id: 'routine', name: 'Daily', prompt: 'Check', enabled: false }], problem: null } }));
    const result = await f.store.searchConversations(hostId, ' Found ');
    assert.deepEqual(result, { hits: [{ sessionId: hostId + '/session', entryId: 'message', pos: 12,
      snippet: 'Found', matches: 2 }], indexing: true });
    assert.deepEqual(await f.store.searchRoutines(hostId), [
      { id: 'routine', hostId, name: 'Daily', prompt: 'Check', enabled: false },
    ]);
  }
  assert.equal(f.store.findSession('host/session').id, 'host/session');
  assert.equal(f.store.sessions, sessions);
  assert.deepEqual(f.calls.map(({ hostId, method, params }) => ({ hostId, method, params })), [
    { hostId: 'host', method: 'sessions.search', params: { query: ' Found ' } },
    { hostId: 'host', method: 'routines.list', params: {} },
    { hostId: 'other', method: 'sessions.search', params: { query: ' Found ' } },
    { hostId: 'other', method: 'routines.list', params: {} },
  ]);
  assert.equal('searchQuery' in f.store, false);
  assert.equal('searchActive' in f.store, false);
});

test('store search rejects unknown and offline hosts before sending requests', async t => {
  const f = setup(t);
  for (const signal of ['offline', 'connecting', 'reconnecting', 'unreachable']) {
    f.store.hosts[0].signal = signal;
    for (const hostId of ['host', 'missing']) {
      await assert.rejects(f.store.searchConversations(hostId, 'text'), /offline/);
      await assert.rejects(f.store.searchRoutines(hostId), /offline/);
    }
  }
  f.store.hosts[0].signal = 'connected';
  f.store.clients.clear();
  await assert.rejects(f.store.searchConversations('host', 'text'), /offline/);
  await assert.rejects(f.store.searchRoutines('host'), /offline/);
  assert.equal(f.calls.length, 0);
});

test('store search propagates old-host errors, invalid responses and transport failures', async t => {
  const f = setup(t);
  let reply;
  connectSearchHost(t, f, 'host', () => reply());
  const calls = [() => f.store.searchConversations('host', 'text'), () => f.store.searchRoutines('host')];
  for (const code of ['unknown_method', 'internal']) {
    reply = () => ({ type: 'error', error: { code, message: 'Host request failed' } });
    for (const call of calls) await assert.rejects(call, error => error.code === code);
  }
  for (const result of [null, {}, { hits: [{}], routines: [{}], problem: null }]) {
    reply = () => ({ type: 'response', result });
    for (const call of calls) await assert.rejects(call, error => error.code === 'invalid_message');
  }
  reply = () => ({ type: 'response', result: { routines: [], problem: { reason: 'corrupt', backup: null } } });
  await assert.rejects(calls[1], /corrupt/);
  const transportError = new Error('Transport lost');
  reply = () => { throw transportError; };
  for (const call of calls) await assert.rejects(call, error => error === transportError);
});

test('concurrent store searches retain their own responses and reject on disconnect', async t => {
  const f = setup(t);
  const replies = [];
  const client = connectSearchHost(t, f, 'host', () => new Promise(resolve => replies.push(resolve)));
  const first = f.store.searchConversations('host', 'first');
  const second = f.store.searchConversations('host', 'second');
  replies[1]({ type: 'response', result: { hits: [], indexing: { done: 1, total: 2 } } });
  assert.deepEqual(await second, { hits: [], indexing: true });
  replies[0]({ type: 'response', result: { hits: [] } });
  assert.deepEqual(await first, { hits: [], indexing: false });
  const pending = [f.store.searchConversations('host', 'pending'), f.store.searchRoutines('host')];
  const rejected = pending.map(call => assert.rejects(call, /offline/));
  client.close();
  await Promise.all(rejected);
});

test('a closed session with history accepts a new prompt and keeps the previous reply', async t => {
  const f = setup(t, 'closed', [{ id: 'previous', kind: 'agent', markdown: 'Earlier reply' }]);
  f.store.setDraft(f.id, 'Continue');
  assert.equal(await f.store.sendMessage(f.id, f.store.activeDraft.text), true);
  assert.deepEqual(f.calls.map(request => request.method), ['sessions.prompt']);
  assert.deepEqual(f.store.activeThread.entries.map(entry => entry.text), ['Earlier reply', 'Continue']);
});

test('a late artifact list cannot replace a newer host revision or another computer’s list', async t => {
  const f = setup(t, 'ready', []);
  const row = { id: 'same', project: '', title: 'New', version: 2, updatedAt: 5 };
  f.store.artifacts = [{ ...row, hostId: 'another' }];
  const requests = [];
  f.respond = request => request.params.deleted ? [] : new Promise(resolve => requests.push(resolve));
  const slow = f.store.refreshArtifacts('host');
  const fast = f.store.refreshArtifacts('host');
  requests[1]([row]);
  await fast;
  requests[0]([{ ...row, title: 'Old', version: 1 }]);
  await slow;
  assert.deepEqual(f.store.artifacts.map(a => [a.hostId, a.title]), [['another', 'New'], ['host', 'New']]);
  assert.deepEqual(f.store.artifactLoading, []);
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


test('a removed in-flight upload releases the host record and cannot reappear in the draft', async t => {
  const f = setup(t);
  f.store.connections.set('host', { carriesBytes: true });
  const received = Promise.withResolvers();
  const reply = Promise.withResolvers();
  f.respond = (request, bytes) => {
    if (request.method !== 'attachments.add') return null;
    assert.deepEqual(Array.from(bytes), [65, 66]);
    received.resolve();
    return reply.promise;
  };
  assert.equal(f.store.attachPaste(f.id, 'host', 'AB', 'en'), true);
  await received.promise;
  assert.equal(await f.store.sendMessage(f.id, ''), false);
  f.store.removeAttachment(f.id, f.store.activeTiles[0].key);
  reply.resolve({ id: 'record', name: 'Pasted text 1', type: 'text' });
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(f.calls.map(r => r.method), ['attachments.add', 'attachments.remove']);
  assert.deepEqual(f.calls[1].params, { id: 'record' });
  assert.deepEqual(f.store.activeTiles, []);
});

test('restored records are checked before attachment-only send and survive offline queueing', async t => {
  const record = { id: 'record', type: 'file', name: 'design.pdf' };
  const save = new Map([['host/session', { text: '', held: [], attachments: [record], attachmentHost: 'host' }]]);
  const f = setup(t, 'ready', [], save);
  f.store.connections.set('host', { carriesBytes: true });
  const held = Promise.withResolvers();
  f.respond = r => r.method === 'attachments.held' ? held.promise : { itemId: 'queued' };
  f.store.restoreAttachments(f.id, 'host');
  assert.equal(await f.store.sendMessage(f.id, ''), false);
  held.resolve(['record']);
  await new Promise(resolve => setImmediate(resolve));
  f.store.hosts[0] = { ...f.store.hosts[0], signal: 'reconnecting', connection: 'offline' };
  assert.equal(await f.store.sendMessage(f.id, ''), true);
  assert.deepEqual(f.saved.get(f.id).held[0].attachments, [record]);
  f.store.hosts[0] = { ...f.store.hosts[0], signal: 'connected', connection: 'direct' };
  await f.store.flushHeld(f.id);
  assert.deepEqual(f.calls.map(r => r.method), ['attachments.held', 'sessions.queue']);
  assert.deepEqual(f.calls[1].params.content, [{ type: 'ref', ref: { kind: 'attachment', attachment: record } }]);
});

test('expired records block sending until removed', async t => {
  const record = { id: 'expired', type: 'file', name: 'old.zip' };
  const f = setup(t, 'ready', [], new Map([['host/session', { text: 'hello', held: [], attachments: [record] }]]));
  f.store.connections.set('host', { carriesBytes: true });
  f.respond = () => [];
  f.store.restoreAttachments(f.id, 'host');
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(f.store.activeTiles[0].error, 'attachment_expired');
  assert.equal(await f.store.sendMessage(f.id, 'hello'), false);
  f.store.removeAttachment(f.id, 'expired');
  assert.equal(await f.store.sendMessage(f.id, 'hello'), true);
});

test('new session attaches only records owned by the selected host', async t => {
  const record = { id: 'new-file', type: 'text', name: 'notes.md' };
  const f = setup(t, 'ready', [], new Map([['new-session', {
    text: '', held: [], attachments: [record], attachmentHost: 'host',
  }]]));
  f.store.connections.set('host', { carriesBytes: true });
  f.respond = request => request.method === 'attachments.held' ? [record.id] :
    { id: 'new', agentId: 'codex', projectPath: '', status: 'ready' };
  f.store.restoreAttachments('new-session', 'host');
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(await f.store.createSession('host', 'codex', null), 'host/new');
  assert.deepEqual(f.calls[1].params.prompt, [{ type: 'ref', ref: { kind: 'attachment', attachment: record } }]);
  assert.equal(f.store.newTiles.length, 0);
});

test('restoring a failed send alongside newer attachments keeps every tile and enforces the send limit', async t => {
  const f = setup(t);
  const box = f.store.attachmentBox(f.id, 'host');
  const tile = i => restoredTile({ id: String(i), type: 'file', name: i + '.pdf' }, false);
  box.putBack(Array.from({ length: 20 }, (_, i) => tile(i)));
  f.fail = () => {
    box.putBack([tile(20)]);
    return new Error('refused');
  };
  assert.equal(await f.store.sendMessage(f.id, ''), false);
  assert.equal(f.store.activeTiles.length, 21);
  assert.equal(await f.store.sendMessage(f.id, ''), false);
  assert.equal(f.calls.length, 1);
  box.remove('20');
  f.fail = null;
  assert.equal(await f.store.sendMessage(f.id, ''), true);
  assert.equal(f.calls.at(-1).params.content.length, 20);
});

test('heldOutside and auth_required block sending, pause held delivery, and resume when cleared', async t => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  for (const [label, blocked, cleared] of [
    ['heldOutside', { heldOutside: true }, { heldOutside: false }],
    ['auth_required', { status: 'auth_required' }, { status: 'ready' }],
  ]) {
    const f = setup(t, 'ready', [{ id: 'a1', kind: 'agent', markdown: 'Transcript retained' }],
      new Map([['host/session', { text: '', held: [{ id: 'h1', text: 'Queued while blocked', createdAt: 1 }] }]]));
    f.store.updateDraft(f.id, f.store.loadDraft(f.id));
    assert.equal(f.store.canSend(f.id), true, label + ' starts sendable');

    const blockUpdate = f.wire.receive({
      type: 'event',
      event: { type: 'session.patches', batch: { sessionId: 'session', seq: 1, patches: [{ op: 'session.update', changes: blocked }] } },
    });
    f.store.receiveUpdate('host', blockUpdate);
    assert.equal(f.store.canSend(f.id), false, label + ' blocks sending');
    assert.equal(f.store.activeThread.entries[0].text, 'Transcript retained');
    assert.equal(await f.store.sendMessage(f.id, 'Blocked message'), false);
    await f.store.flushHeld(f.id);
    assert.equal(f.calls.length, 0, label + ' pauses held-message flush');

    const clearUpdate = f.wire.receive({
      type: 'event',
      event: { type: 'session.patches', batch: { sessionId: 'session', seq: 2, patches: [{ op: 'session.update', changes: cleared }] } },
    });
    f.store.receiveUpdate('host', clearUpdate);
    assert.equal(f.store.canSend(f.id), true, label + ' restores sending');
    assert.equal(f.store.activeThread.entries[0].text, 'Transcript retained');
    t.mock.timers.tick(1000);
    await new Promise(resolve => setImmediate(resolve));
    assert.deepEqual(f.calls.map(r => r.method), ['sessions.queue'], label + ' resumes held delivery');
    assert.deepEqual(f.calls[0].params.content, [{ type: 'text', text: 'Queued while blocked' }]);
  }
});

test('offline host blocks sending while preserving history and reconnecting restores it', t => {
  const f = setup(t, 'ready', [{ id: 'a1', kind: 'agent', markdown: 'Saved reply' }]);
  f.store.hosts[0] = { ...f.store.hosts[0], signal: 'offline', connection: 'offline' };
  f.store.syncSelection();
  assert.equal(f.store.canSend(f.id), false);
  assert.equal(f.store.activeThread.entries[0].text, 'Saved reply');

  f.store.hosts[0] = { ...f.store.hosts[0], signal: 'connected', connection: 'direct' };
  f.store.syncSelection();
  assert.equal(f.store.canSend(f.id), true);
});

test('SessionStrings defines localized input-unavailable guidance for EN and ZH', () => {
  const stringsSource = stripTypeScriptTypes(readFileSync(new URL('../main/ets/theme/SessionStrings.ets', import.meta.url), 'utf8'))
    .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
  const sessionStrings = new Function(stringsSource + '\nreturn sessionStrings;')();
  for (const lang of ['en', 'zh']) {
    const s = sessionStrings(lang);
    assert.ok(s.away.includes('{host}'));
    assert.ok(s.terminalHeld.includes('/exit'));
    assert.ok(s.signInTitle.includes('{agent}'));
    assert.ok(s.signInHistory.length > 0);
    assert.ok(s.signInOnHost.includes('{host}') && s.signInOnHost.includes('{agent}'));
  }
});

test('AppStore keeps sub-agents out of main sessions, resolves parent/sub lookups, blocks sending, and sanitizes stale cache', async t => {
  const f = setup(t);
  const req = f.wire.listSessions();
  const listUpdate = f.wire.receive({
    type: 'response',
    id: req.id,
    result: [
      { id: 'main', agentId: 'codex', projectPath: '/repo', title: 'Main task', status: 'ready', origin: 'user', updatedAt: 10 },
      { id: 'sa1', agentId: 'codex', projectPath: '/repo', title: null, description: 'Read files', status: 'awaiting_permission', permissionCount: 1, origin: 'subagent', parentId: 'main', updatedAt: 20 },
    ],
  });
  f.store.receiveUpdate('host', listUpdate);

  assert.deepEqual(f.store.sessions.map(s => s.id), ['host/main']);
  assert.deepEqual(f.store.subSessions.map(s => s.id), ['host/sa1']);
  assert.equal(f.store.subSessions[0].parentId, 'host/main');
  assert.equal(f.store.findSession('host/sa1')?.description, 'Read files');
  assert.equal(f.store.parentSummaryOf('host/sa1')?.id, 'host/main');
  assert.deepEqual(f.store.subSessionsOf('host/main').map(s => s.id), ['host/sa1']);
  // Parent needs-you badge counts waiting sub-agents.
  assert.equal(f.store.needsYouTotal, 1);
  // Sub-agents are read-only and cannot accept user prompts.
  assert.equal(f.store.canSend('host/sa1'), false);

  // Stale cached lists containing sub-agents from older versions are sanitized on restore.
  f.store.sessions = [];
  f.store.subSessions = [];
  f.store.deviceCache = {
    lists: () => ({
      savedAt: 1,
      sessions: [
        { id: 'host/cached-main', hostId: 'host', hostName: 'Desktop', title: 'Cached', projectName: 'p', projectPath: '/p', agentId: 'codex', agentName: 'Codex', model: '', effort: 'medium', permissionMode: 'default', phase: 'idle', pendingRequestCount: 0, contextPercent: 0, updatedAt: 1, unread: false, origin: 'user' },
        { id: 'host/cached-sa', hostId: 'host', hostName: 'Desktop', title: 'p', projectName: 'p', projectPath: '/p', agentId: 'codex', agentName: 'Codex', model: '', effort: 'medium', permissionMode: 'default', phase: 'idle', pendingRequestCount: 0, contextPercent: 0, updatedAt: 2, unread: false, origin: 'subagent', parentId: 'host/cached-main' },
      ],
    }),
  };
  f.store.restoreCachedLists('host');
  assert.deepEqual(f.store.sessions.map(s => s.id), ['host/cached-main']);
  assert.deepEqual(f.store.subSessions.map(s => s.id), ['host/cached-sa']);
});
