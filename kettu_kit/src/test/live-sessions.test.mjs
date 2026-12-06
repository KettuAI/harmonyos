import test from 'node:test';
import assert from 'node:assert/strict';
import { HostSessions } from '../../../entry/src/main/ets/state/HostSessions.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';
import { OptimisticSend } from '../../../entry/src/main/ets/state/OptimisticSend.ts';
import { ConversationRows } from '../main/ets/model/Conversation.ts';

import { HostDownloads } from '../main/ets/protocol/HostDownloads.ts';
import { documentPaper, slidesPaper } from '../main/ets/model/ArtifactPaper.ts';

test('library uses the host, version and kind of each readable artifact', () => {
  const wire = new LiveSessions('a', 'Desk');
  const item = { id: 'same', title: 'Report', version: 2, updatedAt: 42, project: 'lab', pages: 2 };
  const req = wire.listArtifacts(true);
  assert.deepEqual(req.params, { deleted: true });
  const result = response(wire, req, [null, item, { ...item, type: 'slides' }, { ...item, type: 'document' }]);
  assert.deepEqual(result.artifacts.map(a => [a.hostId, a.kind, a.version]),
    [['a', 'canvas', 2], ['a', 'slides', 2], ['a', 'document', 2]]);
  assert.deepEqual(event(wire, { type: 'artifacts.changed' }), { artifactsChanged: true });
  assert.ok(response(wire, wire.readArtifact('same', 2), { version: 1, html: '' }).error);
  assert.equal(wire.artifactFile('same', 2, 'document.md').params.path, 'document.md');
});

test('file responses wait for the final frame and reject incomplete or oversized streams', () => {
  const replies = [], cancelled = [];
  const transfer = new HostDownloads(raw => replies.push(JSON.parse(raw)), id => cancelled.push(id));
  transfer.begin(11, 2, 3, { type: 'text/markdown' });
  transfer.begin(12, 4, 2, {});
  transfer.append(2, Uint8Array.of(97, 98));
  transfer.end(4, true);
  transfer.append(2, Uint8Array.of(99));
  transfer.end(2, true);
  assert.deepEqual(replies.map(r => [r.id, r.type]), [[12, 'error'], [11, 'response']]);
  assert.equal(replies[1].result.bytes, 'YWJj');
  assert.equal(replies[1].result.type, 'text/markdown');
  transfer.begin(13, 6, 2 ** 30, {});
  assert.deepEqual(cancelled, [6]);
  assert.equal(replies[2].type, 'error');
});

test('typed previews render content with escaped text and version-local image sources', () => {
  const doc = documentPaper('# Title\n\n![plot](images/plot.png)\n\n<sample>', true);
  assert.match(doc, /<h1>.*Title.*<\/h1>/);
  assert.match(doc, /src="images\/plot.png"/);
  assert.match(doc, /&lt;sample&gt;/);
  assert.match(slidesPaper(JSON.stringify({ slides: [{ layout: 'quote', quote: 'Less < more' }] })), /Less &lt; more/);
});

const summary = (changes = {}) => ({
  id: 'session-1', agentId: 'codex', projectPath: 'E:\\code\\project',
  title: 'Chat', status: 'ready', attention: 'none', updatedAt: 123,
  ...changes,
});
const response = (client, request, result) => client.receive({ type: 'response', id: request.id, result });
const event = (client, value) => client.receive({ type: 'event', event: value });
const patches = (client, seq, values, extra = {}) => event(client, {
  type: 'session.patches', batch: { sessionId: 'session-1', seq, patches: values, ...extra },
});
const attachment = (changes = {}) => ({
  id: 'attachment-1', type: 'image', name: 'photo.png', mimeType: 'image/png', size: 3,
  thumb: 'data:image/png;base64,YWJj', ...changes,
});
const attachmentRef = record => ({ type: 'ref', ref: { kind: 'attachment', attachment: record } });

const searchHit = (changes = {}) => ({
  sessionId: 'session-1', entryId: 'entry-1', pos: 0, role: 'agent', snippet: 'Matching text', matches: 3,
  ...changes,
});

test('search requests preserve the desktop query and enforce its length contract', () => {
  const wire = new LiveSessions('host-1', 'Desktop');
  assert.deepEqual(wire.searchConversations(' hello\n'), {
    type: 'request', id: 1, method: 'sessions.search', params: { query: ' hello\n' },
  });
  assert.deepEqual(wire.listRoutines(), { type: 'request', id: 2, method: 'routines.list', params: {} });
  for (const query of ['a', ' ', 'a'.repeat(200)]) assert.equal(wire.searchConversations(query).params.query, query);
  for (const query of ['', 'a'.repeat(201), null, 42]) assert.throws(() => wire.searchConversations(query), /query/);
});

test('conversation search qualifies every session id and retains jump targets and indexing', () => {
  for (const hostId of ['host-1', 'host-2']) {
    const wire = new LiveSessions(hostId, 'Desktop');
    for (const indexing of [undefined, null, { done: 1, total: 4 }]) {
      const hit = searchHit();
      const update = response(wire, wire.searchConversations('text'), { hits: [hit], indexing });
      assert.deepEqual(update.conversationSearch, {
        hits: [{ sessionId: hostId + '/session-1', entryId: 'entry-1', pos: 0, snippet: 'Matching text', matches: 3 }],
        indexing: indexing != null,
      });
      assert.equal(update.sessions, undefined);
      assert.equal(hit.sessionId, 'session-1');
    }
    const older = response(wire, wire.searchConversations('text'), {
      hits: [searchHit({ sessionId: hostId + '/nested', pos: 27, matches: undefined })],
    });
    assert.equal(older.conversationSearch.hits[0].sessionId, hostId + '/' + hostId + '/nested');
    assert.equal(older.conversationSearch.hits[0].matches, 1);
    assert.equal(older.conversationSearch.hits[0].pos, 27);
    assert.deepEqual(response(wire, wire.searchConversations('none'), { hits: [] }).conversationSearch,
      { hits: [], indexing: false });
  }
});

test('conversation search rejects malformed hits and indexing without returning partial results', () => {
  const wire = new LiveSessions('host', 'Desktop');
  const invalidHits = [null, [], searchHit({ sessionId: '' }), searchHit({ sessionId: 1 }),
    searchHit({ entryId: undefined }), searchHit({ entryId: '' }), searchHit({ snippet: null }),
    ...[undefined, null, -1, 0.5, '1', Infinity, Number.MAX_SAFE_INTEGER + 1].map(pos => searchHit({ pos })),
    ...[null, 0, -1, 0.5, '1', Infinity, Number.MAX_SAFE_INTEGER + 1].map(matches => searchHit({ matches }))];
  const invalidResults = [null, [], {}, { hits: {} },
    ...invalidHits.map(hit => ({ hits: [searchHit(), hit] })),
    ...[false, true, [], {}, { done: -1, total: 2 }, { done: 1, total: '2' }, { done: 1, total: 0.5 }]
      .map(indexing => ({ hits: [], indexing }))];
  for (const result of invalidResults) {
    const request = wire.searchConversations('text');
    const update = response(wire, request, result);
    assert.equal(update.error?.code, 'invalid_message');
    assert.equal(update.error?.requestId, request.id);
    assert.equal(update.conversationSearch, undefined);
    assert.equal(update.ack, undefined);
  }
});

test('routine search reads the desktop list envelope and binds routines to the responding host', () => {
  const wire = new LiveSessions('host', 'Desktop');
  const routine = { id: 'r-0123456789ab', hostId: 'untrusted', name: 'Daily', prompt: ' Check\nthis ', enabled: true };
  const update = response(wire, wire.listRoutines(), {
    routines: [routine, { ...routine, id: 'r-0123456789ac', enabled: false }], problem: null,
  });
  assert.deepEqual(update.routines, [
    { ...routine, hostId: 'host' }, { ...routine, id: 'r-0123456789ac', hostId: 'host', enabled: false },
  ]);
  assert.deepEqual(response(wire, wire.listRoutines(), { routines: [], problem: null }).routines, []);
});

test('routine search rejects malformed records and propagates routine file problems', () => {
  const wire = new LiveSessions('host', 'Desktop');
  const routine = { id: 'r-0123456789ab', name: 'Daily', prompt: 'Check', enabled: true };
  const invalid = [null, [], {}, { routines: [] }, { routines: {}, problem: null },
    ...[null, { ...routine, id: '' }, { ...routine, name: 1 }, { ...routine, prompt: null },
      { ...routine, enabled: undefined }, { ...routine, enabled: 'false' }]
      .map(row => ({ routines: [routine, row], problem: null }))];
  for (const result of invalid) {
    const update = response(wire, wire.listRoutines(), result);
    assert.equal(update.error?.code, 'invalid_message');
    assert.equal(update.routines, undefined);
  }
  for (const reason of ['corrupt', 'newer']) {
    const update = response(wire, wire.listRoutines(), { routines: [], problem: { reason, backup: null } });
    assert.match(update.error.message, new RegExp(reason));
    assert.equal(update.routines, undefined);
  }
});

function open(client, entries = [], extra = {}) {
  const requests = client.openSession('session-1');
  assert.deepEqual(requests.map((request) => request.method), ['sessions.watch', 'sessions.open']);
  response(client, requests[0], null);
  return response(client, requests[1], { session: summary(), entries, seq: 0, ...extra });
}

test('live session requests match Android RPC envelopes and preserve user text', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  assert.deepEqual(client.listSessions(), { type: 'request', id: 1, method: 'sessions.list', params: {} });
  assert.deepEqual(client.sendText('session-1', ' hi\n'), {
    type: 'request', id: 2, method: 'sessions.prompt',
    params: { sessionId: 'session-1', content: [{ type: 'text', text: ' hi\n' }] },
  });
  assert.equal(client.queueText('session-1', 'next').method, 'sessions.queue');
  assert.equal(client.snapshotSession('session-1').method, 'sessions.snapshot');
  assert.equal(client.unwatchSession('session-1').method, 'sessions.unwatch');
  assert.throws(() => client.sendText('session-1', '  '), /empty/);
  assert.throws(() => client.openSession(''), /identifier/);
});

test('attachment RPCs preserve iOS envelopes, records, acknowledgements and named validation', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const record = attachment({ uri: 'file:///attachments/photo.png', sent: 'image', blob: 'stored-hash' });
  const add = client.addAttachment(record.name, record.mimeType, record.thumb);
  assert.deepEqual(add.params, { source: { bytes: null, name: record.name, mimeType: record.mimeType }, thumb: record.thumb });
  assert.equal(add.method, 'attachments.add');
  const added = response(client, add, record);
  assert.deepEqual(added.attachment, record);
  assert.equal(added.ack.requestId, add.id);
  const minimal = { id: 'file', type: 'file', name: 'notes.txt', thumb: null, size: null };
  assert.deepEqual(response(client, client.addAttachment('notes.txt', 'text/plain', null), minimal).attachment, minimal);
  const held = client.heldAttachments(['attachment-1', 'expired']);
  assert.equal(held.method, 'attachments.held');
  assert.deepEqual(held.params, { ids: ['attachment-1', 'expired'] });
  assert.deepEqual(response(client, held, ['attachment-1']).heldAttachments, ['attachment-1']);
  assert.deepEqual(response(client, client.heldAttachments([]), []).heldAttachments, []);
  const remove = client.removeAttachment('attachment-1');
  assert.equal(remove.method, 'attachments.remove');
  assert.deepEqual(remove.params, { id: 'attachment-1' });
  assert.equal(response(client, remove, null).ack.method, 'attachments.remove');
  assert.throws(() => client.addAttachment(' ', 'image/png', null), /name/);
  assert.throws(() => client.addAttachment('x.png', ' ', null), /MIME/);
  assert.throws(() => client.heldAttachments(['']), /identifier/);
  assert.throws(() => client.removeAttachment(''), /identifier/);
  for (const [field, value] of [['id', ''], ['type', null], ['name', 1], ['uri', 2], ['mimeType', []],
    ['size', -1], ['size', 0.5], ['size', Infinity], ['sent', false], ['thumb', {}], ['blob', []]]) {
    const invalid = response(client, client.addAttachment('x.png', 'image/png', null), attachment({ [field]: value }));
    assert.equal(invalid.error.code, 'invalid_message');
    assert.match(invalid.error.message, new RegExp(field));
    assert.equal(invalid.attachment, undefined);
    assert.equal(invalid.ack, undefined);
  }
  assert.equal(response(client, client.heldAttachments(['attachment-1']), [null]).error.code, 'invalid_message');
  assert.equal(response(client, client.heldAttachments(['attachment-1']), {}).error.code, 'invalid_message');
});

test('send, queue and create carry attachment refs, including attachment-only prompts', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const records = [attachment(), attachment({ id: 'file-1', type: 'file', name: 'notes.txt', thumb: null })];
  const refs = records.map(attachmentRef);
  const content = [{ type: 'text', text: ' See these\n' }, ...refs];
  assert.deepEqual(client.sendText('session-1', ' See these\n', records).params, { sessionId: 'session-1', content });
  assert.deepEqual(client.queueText('session-1', '', records).params.content, refs);
  assert.deepEqual(client.sendText('session-1', '  ', records).params.content, refs);
  assert.deepEqual(client.createSession('codex', null, {}, ' See these\n', 'prepared-1', records).params, {
    agentId: 'codex', projectPath: null, options: {}, prompt: content, preparedId: 'prepared-1',
  });
  assert.deepEqual(client.createSession('codex', null, {}, undefined, undefined, records).params.prompt, refs);
  assert.equal(client.createSession('codex', null, {}, ' ').params.prompt, undefined);
  assert.throws(() => client.queueText('session-1', '', []), /empty/);
  assert.throws(() => client.sendText('', '', records), /identifier/);
});

test('attachment content displays thumbnails and names in snapshots, queue updates and echoes', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const image = attachment();
  const file = attachment({ id: 'file-1', type: 'file', name: 'notes.txt', thumb: null });
  const unsafe = attachment({ id: 'unsafe', name: 'remote.png', thumb: 'https://example.com/private.png' });
  const content = [{ type: 'text', text: 'Look' }, ...[image, file, unsafe].map(attachmentRef)];
  const update = open(client, [{ id: 'user', kind: 'user', content }], {
    session: summary({ queue: [{ id: 'queued', content }, { id: 'only-file', content: [attachmentRef(file)] }] }),
  });
  assert.deepEqual(update.thread.entries[0].attachments, [image, file, unsafe]);
  assert.deepEqual(update.thread.entries[0].images, [image.thumb]);
  assert.equal(update.thread.entries[0].text, 'Look');
  assert.deepEqual(update.thread.queuedMessages[0], {
    id: 'queued', text: 'Look\nphoto.png\nnotes.txt\nremote.png', textOnly: false, sendable: true, attachments: [image, file, unsafe],
  });
  assert.equal(update.thread.queuedMessages[1].text, 'notes.txt');
  const echoed = patches(client, 1, [
    { op: 'session.update', changes: { queue: [] } },
    { op: 'entry.add', entry: { id: 'echo', kind: 'user', content: [attachmentRef(file)] } },
    { op: 'entry.add', entry: { id: 'image', kind: 'user', content: [
      { type: 'ref', ref: { kind: 'image', mimeType: 'image/png', data: 'YWJj' } },
      { type: 'ref', ref: { type: 'image', mimeType: 'image/jpeg', data: 'YWJj' } },
    ] } },
  ]);
  assert.deepEqual(echoed.thread.queuedMessages, []);
  assert.equal(echoed.thread.entries[1].attachments[0].name, 'notes.txt');
  assert.deepEqual(echoed.thread.entries[2].images, [image.thumb, 'data:image/jpeg;base64,YWJj']);
});

test('attachment optimistic echoes match ordered IDs and normalized text once with host metadata', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  client.identify('Desktop', 'phone', false);
  open(client);
  const records = [attachment(), attachment({ id: 'file-1', type: 'file', name: 'notes.txt', thumb: null })];
  const receipt = { echoed: false };
  const local = client.beginOptimistic('session-1', 'local', ' Look\r\n', true, 100, receipt, records);
  assert.deepEqual(local.entries[0].attachments, records);
  assert.deepEqual(local.entries[0].images, [records[0].thumb]);
  const echo = { id: 'echo', kind: 'user', at: 101, device: { id: 'phone' }, steered: true,
    content: [{ type: 'command', text: 'Look' }, ...records.map(record => attachmentRef({ ...record, sent: 'file', blob: 'new-hash' }))] };
  let seq = 0;
  const mismatches = [
    { device: { id: 'desktop' } }, { device: undefined }, { from: { id: 'other' } }, { approval: true }, { kettu: true },
    { content: [{ type: 'text', text: 'Look' }] },
    { content: [{ type: 'text', text: 'Look' }, ...records.slice().reverse().map(attachmentRef)] },
    { content: [{ type: 'text', text: 'Look' }, attachmentRef(attachment({ id: 'different' })), attachmentRef(records[1])] },
    { content: [{ type: 'text', text: 'Other' }, ...records.map(attachmentRef)] },
  ];
  for (const change of mismatches) {
    patches(client, ++seq, [{ op: 'entry.add', entry: { ...echo, ...change, id: `other-${seq}` } }]);
    assert.equal(client.hasOptimistic('session-1'), true);
    assert.equal(receipt.echoed, false);
  }
  const matched = patches(client, ++seq, [{ op: 'entry.add', entry: echo }]);
  assert.equal(client.hasOptimistic('session-1'), false);
  assert.equal(receipt.echoed, true);
  assert.equal(matched.thread.entries.at(-1).renderId, 'local');
  assert.equal(matched.thread.entries.filter(entry => entry.id === 'local').length, 0);
  assert.equal(matched.thread.entries.at(-1).attachments[0].blob, 'new-hash');
  client.beginOptimistic('session-1', 'second', 'Look', false, 200, undefined, records);
  response(client, client.snapshotSession('session-1'), { session: summary(), entries: [echo], seq });
  assert.equal(client.hasOptimistic('session-1'), true);
  assert.equal(client.rollbackOptimistic('session-1', 'second'), true);
});

test('attachment-only sends reconcile on snapshots and repeated sends consume distinct echoes', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  client.identify('Desktop', 'phone', false);
  open(client);
  const records = [attachment()];
  const first = { echoed: false };
  const second = { echoed: false };
  client.beginOptimistic('session-1', 'first', '', false, 100, first, records);
  client.beginOptimistic('session-1', 'second', '', false, 101, second, records);
  const echo = { id: 'echo', kind: 'user', content: records.map(attachmentRef), device: { id: 'phone' }, at: 102 };
  const result = response(client, client.snapshotSession('session-1'), { session: summary(), entries: [echo], seq: 0 });
  assert.deepEqual(result.thread.entries.map(entry => entry.renderId ?? entry.id), ['first', 'second']);
  assert.equal(first.echoed, true);
  assert.equal(second.echoed, false);
  patches(client, 1, [{ op: 'entry.add', entry: { ...echo, id: 'echo-2' } }]);
  assert.equal(second.echoed, true);
  assert.equal(client.hasOptimistic('session-1'), false);
  const optimistic = new OptimisticSend();
  optimistic.append([], 'local', '', false, 0, undefined, records);
  records[0].id = 'changed-by-caller';
  assert.equal(optimistic.entries()[0].content[0].ref.attachment.id, 'attachment-1');
});

test('conversation rows refresh when an attachment name changes on an otherwise identical reply', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const rows = new ConversationRows();
  const initial = open(client, [{ id: 'reply', kind: 'agent', markdown: 'Here', attachments: [attachmentRef(attachment())] }]);
  const before = rows.build(initial.thread.entries)[0];
  const changed = patches(client, 1, [{ op: 'entry.update', id: 'reply', changes: {
    attachments: [attachmentRef(attachment({ name: 'renamed.png' }))],
  } }]);
  const after = rows.build(changed.thread.entries)[0];
  assert.equal(after.id, before.id);
  assert.notEqual(after.revision, before.revision);
  assert.equal(after.entries[0].attachments[0].name, 'renamed.png');
});

test('installed agent selection and creating a scratch session use Android fields', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const update = response(client, client.listAgents(), [
    { id: 'codex', name: 'Codex', state: 'ready' },
    { id: 'cli', name: 'CLI', state: 'ready', package: { installed: false }, cli: {} },
    { id: 'missing', state: 'not-installed' },
    { id: 'node', state: 'node-outdated' },
    { id: 'disabled', state: 'ready', disabled: true },
    { id: 'hidden', state: 'ready', hidden: true },
    { id: 'unregistered', state: 'ready', registered: false },
    { id: 'package', state: 'ready', package: { installed: false } },
  ]);
  assert.deepEqual(update.agents, [{ id: 'codex', name: 'Codex' }, { id: 'cli', name: 'CLI' }]);
  const create = client.createSession('codex', null, {}, 'Build the thing', 'prepared-1');
  assert.deepEqual(create.params, {
    agentId: 'codex', projectPath: null, options: {},
    prompt: [{ type: 'text', text: 'Build the thing' }], preparedId: 'prepared-1',
  });
  const created = response(client, create, summary({ projectPath: '', title: null }));
  assert.equal(created.summary.agentName, 'Codex');
  assert.equal(created.summary.hostId, 'host-1');
  assert.equal(created.summary.id, 'session-1');
  assert.equal(created.sessions.length, 1);
  assert.equal(created.ack.method, 'sessions.create');
  assert.equal(client.createSession('codex', '/work').params.projectPath, '/work');
});

test('prepared sessions and projects list map their iOS envelopes', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const prepare = client.prepareSession('codex', 'E:\code\project', { mode: 'auto' });
  assert.deepEqual(prepare.params, { agentId: 'codex', projectPath: 'E:\code\project', options: { mode: 'auto' } });
  const prepared = response(client, prepare, {
    id: 'prepared-1', agentId: 'codex', projectPath: 'E:\code\project', status: 'ready', updatedAt: 1,
    prepared: { openedAt: 1, config: [
      { id: 'mode', category: 'mode', name: 'Mode', type: 'select', value: 'auto', choices: [
        { value: 'auto', name: 'Auto review', description: 'Ask only when unsafe' },
      ] },
      { id: 'fast', category: 'other', name: 'Fast mode', type: 'boolean', value: false, choices: [] },
    ] },
  });
  assert.equal(prepared.preparedSessionId, 'prepared-1');
  assert.equal(prepared.preparedConfig.length, 2);
  assert.equal(prepared.preparedConfig[0].type, 'select');
  assert.equal(prepared.preparedConfig[0].choices[0].description, 'Ask only when unsafe');
  assert.equal(prepared.preparedConfig[1].type, 'boolean');
  const discard = client.discardSession('prepared-1');
  assert.equal(discard.method, 'sessions.discard');
  const list = client.listProjects();
  assert.equal(list.method, 'projects.list');
  const projects = response(client, list, [
    { path: 'E:\\code\\harmonyos', name: 'harmonyos', icon: { kind: 'icon', value: 'rocket', color: 'orange' }, movable: true },
    { path: 'E:\\code\\gone', name: 'gone', missing: true },
    { path: 'C:/work/unnamed' },
  ]);
  assert.equal(projects.projects.length, 3);
  assert.equal(projects.projects[0].path, 'E:\\code\\harmonyos');
  assert.equal(projects.projects[0].name, 'harmonyos');
  assert.deepEqual(projects.projects[0].icon, { kind: 'icon', value: 'rocket', color: 'orange' });
  assert.equal(projects.projects[0].movable, true);
  assert.equal(projects.projects[1].missing, true);
  assert.equal(projects.projects[2].path, 'C:/work/unnamed');
  assert.equal(projects.projects[2].name, 'unnamed');
});

test('session lists support arrays, deltas, live changes and removals', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const result = response(client, client.listSessions(), [summary(), summary({ id: 'archived', archivedAt: 10 })]);
  assert.equal(result.sessions.length, 1);
  assert.equal(result.sessions[0].projectName, 'project');
  assert.equal(result.sessions[0].phase, 'idle');
  const changed = event(client, { type: 'session.summary', summary: summary({ status: 'awaiting_permission', permissionCount: 2 }), rev: 3 });
  assert.equal(changed.summary.phase, 'needs_you');
  assert.equal(changed.summary.pendingRequestCount, 2);
  const delta = response(client, client.listSessions(), {
    revision: 4, full: false, changed: [summary({ id: 'second', status: 'failed' })], removed: ['session-1'],
  });
  assert.deepEqual(delta.sessions.map((session) => session.id), ['second']);
  assert.equal(delta.sessions[0].phase, 'error');
  const removed = event(client, { type: 'session.removed', sessionId: 'second', rev: 5 });
  assert.equal(removed.removedSessionId, 'second');
  assert.deepEqual(removed.sessions, []);
});

test('list refresh keeps newer events and ignores older concurrent replies', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const old = client.listSessions();
  const current = client.listSessions();
  event(client, { type: 'session.summary', summary: summary({ title: 'New title' }) });
  const result = response(client, current, [summary()]);
  assert.equal(result.sessions[0].title, 'New title');
  assert.equal(response(client, old, []).sessions, undefined);
  const refresh = client.listSessions();
  event(client, { type: 'session.removed', sessionId: 'session-1' });
  assert.deepEqual(response(client, refresh, [summary()]).sessions, []);
});

test('the composer receives the host suggestion from snapshots and patches until cleared', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const loaded = open(client, [], { session: summary({ suggestion: 'Run tests' }) });
  assert.equal(loaded.thread.suggestion, 'Run tests');
  const changed = patches(client, 1, [{ op: 'session.update', changes: { suggestion: 'Review changes' } }]);
  assert.equal(changed.thread.suggestion, 'Review changes');
  assert.equal(client.beginOptimistic('session-1', 'optimistic:1', 'Review changes', false, 10).suggestion, undefined);
  client.rollbackOptimistic('session-1', 'optimistic:1');
  assert.equal(client.thread('session-1').suggestion, 'Review changes');
  const cleared = patches(client, 2, [{ op: 'session.update', changes: { suggestion: null } }]);
  assert.equal(cleared.thread.suggestion, undefined);
});

test('snapshot and ordered patches map streaming, tool output, plans and queue state', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const loaded = open(client, [
    { id: 'user', kind: 'user', content: [{ type: 'text', text: 'Hello' }], at: 10 },
    { id: 'reply', kind: 'agent', markdown: 'Hi', streaming: true },
    { id: 'tool', kind: 'tool', title: 'Shell', status: 'in_progress', content: [] },
    { id: 'plan', kind: 'plan', items: [{ content: 'Implement', status: 'in_progress' }] },
    { id: 'future', kind: 'future-entry', payload: 42 },
  ]);
  assert.equal(loaded.thread.entries.length, 4);
  assert.equal(loaded.thread.entries[0].text, 'Hello');
  assert.equal(loaded.thread.entries[0].createdAt, 10);
  assert.deepEqual(loaded.thread.entries[3].planSteps, [{ title: 'Implement', status: 'in_progress' }]);
  const streamed = patches(client, 1, [
    { op: 'entry.appendText', id: 'reply', text: ' there' },
    { op: 'entry.appendOutput', id: 'tool', text: 'line 1\n' },
    { op: 'session.update', changes: { status: 'running', queue: [{ id: 'queue-1', content: [{ type: 'text', text: 'Next' }] }] } },
  ]);
  assert.equal(streamed.thread.entries[1].text, 'Hi there');
  assert.equal(streamed.thread.entries[1].streaming, true);
  assert.deepEqual(streamed.thread.queuedMessages, [{ id: 'queue-1', text: 'Next', textOnly: true, sendable: true }]);
  assert.equal(streamed.summary.phase, 'running');
  const finished = patches(client, 2, [
    { op: 'entry.update', id: 'reply', changes: { streaming: false } },
    { op: 'entry.appendOutput', id: 'tool', text: 'line 2\n' },
    { op: 'entry.update', id: 'tool', changes: { status: 'completed' } },
    { op: 'session.update', changes: { status: 'ready', queue: [] } },
  ]);
  assert.equal(finished.thread.entries[1].streaming, false);
  assert.equal(finished.thread.entries[2].tool.output, '```\nline 1\nline 2\n```');
  assert.equal(finished.thread.entries[2].tool.status, 'done');
  assert.deepEqual(finished.thread.queuedMessages, []);
  assert.equal(loaded.thread.entries[1].text, 'Hi');
});

test('permissions and structured answers use request IDs, zero-based choices and optional notes', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const update = open(client, [
    { id: 'permission', kind: 'tool', toolKind: 'execute', title: 'Run', rawInput: '{"command":"npm test"}',
      permission: { requestId: 'approve-1', options: [{ id: 'reject', name: 'Deny', kind: 'reject_once', note: true }] } },
    { id: 'question', kind: 'tool', permission: { requestId: 'answer-1', questions: [
      { question: 'Pick', multiSelect: true, allowsText: true, options: [{ label: 'One' }, { label: 'Two' }] },
      { question: 'Other', allowsText: true, secret: true, options: [] },
    ] } },
  ]);
  assert.equal(update.thread.entries[0].permission.command, 'npm test');
  assert.equal(update.thread.entries[0].permission.options[0].takesNote, true);
  assert.equal(update.thread.entries[1].question.prompts[1].secret, true);
  assert.deepEqual(client.respond('session-1', 'approve-1', 'reject', 'Try again').params,
    { sessionId: 'session-1', requestId: 'approve-1', optionId: 'reject', note: 'Try again' });
  assert.deepEqual(client.answer('session-1', 'answer-1', [{ question: 0, choices: [0, 1], text: 'Custom' }]).params,
    { sessionId: 'session-1', requestId: 'answer-1', answers: [{ question: 0, choices: [0, 1], text: 'Custom' }] });
});

test('history pages merge before current streaming entries and ignore stale cursors', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  open(client, [{ id: 'tail', kind: 'agent', markdown: 'A' }], { older: 10 });
  const page = client.page('session-1', 10);
  const stale = client.page('session-1', 10);
  assert.deepEqual(page.params, { sessionId: 'session-1', before: 10 });
  patches(client, 1, [{ op: 'entry.appendText', id: 'tail', text: 'B' }]);
  const update = response(client, page, { older: 3, entries: [
    { id: 'head', kind: 'user', content: [{ type: 'text', text: 'Older' }] },
    { id: 'tail', kind: 'agent', markdown: 'Stale' },
  ] });
  assert.deepEqual(update.thread.entries.map(entry => entry.id), ['head', 'tail']);
  assert.equal(update.thread.entries[1].text, 'AB');
  assert.equal(update.thread.older, 3);
  assert.equal(response(client, stale, { older: 0, entries: [] }).thread, undefined);
  assert.equal(response(client, client.page('session-1', 3), { older: 3, entries: [] }).error.code, 'invalid_message');
});

test('own echoed prompts replace optimistic bubbles without matching another device', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  client.identify('Desktop', 'phone', false);
  open(client);
  assert.equal(client.beginOptimistic('session-1', 'local', 'Hello', false, 100).entries[0].id, 'local');
  const desktop = { id: 'desktop', kind: 'user', device: { id: 'desktop' }, content: [{ type: 'text', text: 'Hello' }], at: 101 };
  patches(client, 1, [{ op: 'entry.add', entry: desktop }]);
  assert.equal(client.hasOptimistic('session-1'), true);
  const echo = patches(client, 2, [{ op: 'entry.add', entry: { ...desktop, id: 'echo', device: { id: 'phone' } } }]);
  assert.equal(echo.thread.entries.length, 2);
  assert.equal(echo.thread.entries[1].renderId, 'local');
  assert.equal(client.hasOptimistic('session-1'), false);
  assert.equal(client.rollbackOptimistic('session-1', 'local'), false);
});

test('frame-coalesced updates publish the current optimistic state after insertion and rollback', async t => {
  const published = [];
  const host = new HostSessions('host-1', 'Desktop', async () => {}, update => published.push(update));
  t.after(() => host.close());
  open(host.wire, [{ id: 'reply', kind: 'agent', markdown: 'A' }]);
  host.receive(JSON.stringify({ type: 'event', event: { type: 'session.patches',
    batch: { sessionId: 'session-1', seq: 1, patches: [{ op: 'entry.appendText', id: 'reply', text: 'B' }] } } }));
  host.wire.beginOptimistic('session-1', 'local', 'Hello', false, 100);
  await new Promise(resolve => setTimeout(resolve, 25));
  assert.equal(published.at(-1).thread.entries.at(-1).id, 'local');
  host.receive(JSON.stringify({ type: 'event', event: { type: 'session.patches',
    batch: { sessionId: 'session-1', seq: 2, patches: [{ op: 'entry.appendText', id: 'reply', text: 'C' }] } } }));
  host.wire.rollbackOptimistic('session-1', 'local');
  await new Promise(resolve => setTimeout(resolve, 25));
  assert.deepEqual(published.at(-1).thread.entries.map(entry => entry.id), ['reply']);
  assert.equal(published.at(-1).thread.entries[0].text, 'ABC');
});

test('answered question results preserve skipped and secret answers', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const update = open(client, [{ id: 'answered', kind: 'tool', permissionResult: { questions: [
    { question: 'Normal', answered: true, answer: 'One' },
    { question: 'Secret', answered: true },
    { question: 'Skipped', answered: false },
  ] } }]);
  assert.deepEqual(update.thread.entries[0].questionResults, [
    { question: 'Normal', answered: true, answer: 'One' },
    { question: 'Secret', answered: true, answer: undefined },
    { question: 'Skipped', answered: false, answer: undefined },
  ]);
});

test('an own echo loaded from history reconciles the pending bubble', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  client.identify('Desktop', 'phone', false);
  open(client, [{ id: 'anchor', kind: 'agent', markdown: 'Before' }]);
  client.beginOptimistic('session-1', 'local', 'Hello', false, 100000);
  response(client, client.snapshotSession('session-1'), { session: summary(),
    entries: [{ id: 'tail', kind: 'agent', markdown: 'After' }], older: 5, seq: 2 });
  assert.equal(client.hasOptimistic('session-1'), true);
  const update = response(client, client.page('session-1', 5), { entries: [{
    id: 'echo', kind: 'user', device: { id: 'phone' }, content: [{ type: 'text', text: 'Hello' }], at: 100001,
  }] });
  assert.equal(client.hasOptimistic('session-1'), false);
  assert.equal(update.thread.entries[0].renderId, 'local');
});

test('patch duplicates, merged ranges, truncate, reset and upsert are deterministic', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  open(client, [{ id: 'reply', kind: 'agent', markdown: 'A' }]);
  const first = patches(client, 2, [{ op: 'entry.appendText', id: 'reply', text: 'B' }], { from: 1 });
  assert.equal(first.thread.entries[0].text, 'AB');
  const duplicate = patches(client, 2, [{ op: 'entry.appendText', id: 'reply', text: 'B' }]);
  assert.equal(duplicate.thread.entries[0].text, 'AB');
  patches(client, 3, [{ op: 'entry.add', entry: { id: 'reply', kind: 'agent', markdown: 'Replacement' } }]);
  const truncated = patches(client, 4, [{ op: 'thread.truncate', id: 'reply' }]);
  assert.deepEqual(truncated.thread.entries, []);
  const reset = patches(client, 5, [{ op: 'entry.add', entry: { id: 'new', kind: 'agent', markdown: 'New' } }, { op: 'thread.reset' }]);
  assert.deepEqual(reset.thread.entries, []);
});

test('patches arriving before the snapshot are replayed once', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const requests = client.openSession('session-1');
  patches(client, 1, [{ op: 'entry.appendText', id: 'reply', text: 'B' }]);
  patches(client, 2, [{ op: 'entry.appendText', id: 'reply', text: 'C' }]);
  const result = response(client, requests[1], {
    session: summary(), entries: [{ id: 'reply', kind: 'agent', markdown: 'AB' }], seq: 1,
  });
  assert.equal(result.thread.entries[0].text, 'ABC');
});

test('patch gaps and invalid batches request resync without partially applying changes', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  open(client, [{ id: 'reply', kind: 'agent', markdown: 'A' }]);
  const gap = patches(client, 2, [{ op: 'entry.appendText', id: 'reply', text: 'B' }]);
  assert.equal(gap.resyncSessionId, 'session-1');
  assert.equal(gap.error.code, 'invalid_message');
  const invalid = patches(client, 1, [
    { op: 'entry.appendText', id: 'reply', text: 'B' },
    { op: 'entry.update', id: 'missing', changes: {} },
  ]);
  assert.equal(invalid.thread, undefined);
  const retry = patches(client, 1, [{ op: 'entry.appendText', id: 'reply', text: 'C' }]);
  assert.equal(retry.thread.entries[0].text, 'AC');
  const snapshot = client.snapshotSession('session-1');
  patches(client, 3, [{ op: 'entry.appendText', id: 'reply', text: 'E' }]);
  const recovered = response(client, snapshot, { session: summary(), entries: [{ id: 'reply', kind: 'agent', markdown: 'ACD' }], seq: 2 });
  assert.equal(recovered.thread.entries[0].text, 'ACDE');
});

test('partial snapshots tolerate patches for older unloaded entries', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  open(client, [], { older: 10 });
  const result = patches(client, 1, [{ op: 'entry.update', id: 'older-entry', changes: { streaming: false } }]);
  assert.deepEqual(result.thread.entries, []);
  assert.equal(result.error, undefined);
});

test('errors, acknowledgements, transport failures and unrelated messages remain distinguishable', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const prompt = client.sendText('session-1', 'Hello');
  const error = client.receive({ type: 'error', id: prompt.id, error: { code: 'busy', message: 'Already running', data: { reason: 'turn_active' } } });
  assert.deepEqual(error.error, { requestId: prompt.id, method: 'sessions.prompt', sessionId: 'session-1', code: 'busy', message: 'Already running', reason: 'turn_active' });
  assert.equal(error.ack, undefined);
  const queued = response(client, client.queueText('session-1', 'Next'), { itemId: 'q1' });
  assert.equal(queued.ack.itemId, 'q1');
  assert.equal(response(client, client.queueText('session-1', 'Now'), null).ack.itemId, null);
  const failedRequest = client.listSessions();
  assert.equal(client.failRequest(failedRequest.id, 'Disconnected').error.code, 'transport');
  assert.equal(response(client, failedRequest, []), null);
  assert.equal(client.receive({ type: 'pong' }), null);
  assert.equal(event(client, { type: 'unknown.event', items: [] }), null);
  assert.deepEqual(event(client, { type: 'projects.changed', projects: [] }), { projects: [] });
  assert.equal(client.receive('{').error.code, 'invalid_message');
  const malformed = response(client, client.listSessions(), [{ id: 'bad' }]);
  assert.equal(malformed.error.code, 'invalid_message');
  assert.equal(malformed.ack, undefined);
});

test('host instances isolate raw IDs and reset rejects delayed replies', () => {
  const first = new LiveSessions('one', 'First');
  const second = new LiveSessions('two', 'Second');
  assert.equal(response(first, first.listSessions(), [summary()]).sessions[0].hostId, 'one');
  assert.equal(response(second, second.listSessions(), [summary()]).sessions[0].hostId, 'two');
  const old = first.listSessions();
  first.reset();
  const current = first.listSessions();
  assert.ok(current.id > old.id);
  assert.equal(response(first, old, [summary()]), null);
  assert.deepEqual(response(first, current, []).sessions, []);
});

test('new sessions survive a list request started before creation', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const list = client.listSessions();
  response(client, client.createSession('codex', null), summary());
  assert.equal(response(client, list, []).sessions[0].id, 'session-1');
});

test('summary changes survive subsequent thread patches', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  open(client, [{ id: 'reply', kind: 'agent', markdown: 'A' }]);
  event(client, { type: 'session.summary', summary: summary({ title: 'Renamed', attention: 'unread' }) });
  const result = patches(client, 1, [{ op: 'entry.appendText', id: 'reply', text: 'B' }]);
  assert.equal(result.summary.title, 'Renamed');
  assert.equal(result.summary.unread, true);
});

test('a removed session cannot be resurrected by a pending snapshot', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const requests = client.openSession('session-1');
  event(client, { type: 'session.removed', sessionId: 'session-1' });
  const result = response(client, requests[1], { session: summary(), entries: [], seq: 0 });
  assert.equal(result.thread, undefined);
  assert.equal(result.summary, undefined);
  assert.equal(result.ack.method, 'sessions.open');
});

test('failed snapshot requests release buffering and allow later patches', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  open(client, [{ id: 'reply', kind: 'agent', markdown: 'A' }]);
  const snapshot = client.snapshotSession('session-1');
  client.failRequest(snapshot.id, 'Timed out');
  const result = patches(client, 1, [{ op: 'entry.appendText', id: 'reply', text: 'B' }]);
  assert.equal(result.thread.entries[0].text, 'AB');
});

test('host calls settle on their own reply and release pending sends on disconnect', async () => {
  const sent = [];
  const client = new HostSessions('host', 'Computer', async raw => sent.push(JSON.parse(raw)), () => {});
  const pending = client.call(client.wire.sendText('session-1', 'first'));
  const queued = client.call(client.wire.queueText('session-1', 'second'));
  client.receive(JSON.stringify({ type: 'response', id: sent[1].id, result: { itemId: 'q' } }));
  assert.equal((await queued).ack.itemId, 'q');
  client.close();
  await assert.rejects(pending);
  client.receive(JSON.stringify({ type: 'response', id: sent[0].id, result: null }));
});

test('decodes takeover, diff, rewound, waitingBackground, browser.tabs, star, outline, mentions, and account.attach', () => {
  const client = new LiveSessions('host-1', 'Desktop');
  const openRes = open(client, [
    { id: 'u1', kind: 'user', at: 10, content: [{ type: 'text', text: 'First prompt' }] },
    { id: 'd1', kind: 'diff', at: 20, files: [{ path: 'src/a.ts', edits: [{ oldText: 'old', newText: 'new' }] }] },
    { id: 'tk1', kind: 'takeover', at: 30, agentId: 'claude', turns: 4, omitted: 1, carried: 'summary', summarize: true },
    { id: 'te1', kind: 'turn_end', at: 40, stopReason: 'end_turn', durationMs: 1200, used: 3500 },
  ], { session: summary({ waitingBackground: true, noRewind: false, rewound: { turns: 2, entryId: 'u1' } }) });
  assert.equal(openRes.thread.waitingBackground, true);
  assert.equal(openRes.thread.rewound.turns, 2);
  assert.equal(openRes.thread.entries[1].kind, 'diff');
  assert.equal(openRes.thread.entries[1].diffFiles[0].path, 'src/a.ts');
  assert.equal(openRes.thread.entries[2].kind, 'takeover');
  assert.equal(openRes.thread.entries[2].takeover.agentId, 'claude');
  assert.equal(openRes.thread.entries[2].takeover.turns, 4);
  assert.equal(openRes.thread.entries[3].turnUsed, 3500);

  const tabsEvt = event(client, {
    type: 'browser.tabs',
    sessionId: 'session-1',
    tabs: [{ id: 'tab-abc12345', title: 'PR #10', url: 'https://github.com/KettuAI/harmonyos/pull/10', active: true, by: 'user', allowed: true }],
  });
  assert.equal(tabsEvt.browserTabsEvent.tabs.length, 1);
  assert.equal(tabsEvt.browserTabsEvent.tabs[0].id, 'tab-abc12345');

  const starReq = client.starState();
  const starRes = response(client, starReq, { gh: { installed: true, account: 'octocat' }, starred: false, dismissed: false, opened: false });
  assert.equal(starRes.starState.ghInstalled, true);
  assert.equal(starRes.starState.ghAccount, 'octocat');

  const settingsReq = client.updatePromptSuggestions(false);
  assert.deepEqual(settingsReq.params, { patch: { general: { promptSuggestions: false } } });
  const settingsRes = response(client, settingsReq, { cloud: { enabled: false }, general: { promptSuggestions: false } });
  assert.equal(settingsRes.cloudEnabled, false);
  assert.equal(settingsRes.promptSuggestions, false);

  const rewindReq = client.rewindSession('session-1', 'u1', 'draft');
  const rewindRes = response(client, rewindReq, { content: [{ type: 'text', text: 'First prompt' }] });
  assert.equal(rewindRes.rewoundContent.text, 'First prompt');

  const putBackReq = client.putBackSession('session-1');
  const putBackRes = response(client, putBackReq, { draft: [{ type: 'text', text: 'draft' }] });
  assert.equal(putBackRes.rewoundContent.text, 'draft');

  const outlineReq = client.sessionOutline('session-1');
  const outlineRes = response(client, outlineReq, { entries: [{ pos: 0, entryId: 'u1', text: 'First prompt' }] });
  assert.equal(outlineRes.outlineEntries.length, 1);
  assert.equal(outlineRes.outlineEntries[0].id, 'u1');

  const attachReq = client.accountAttach({
    familyId: 'fam-1',
    refreshToken: 'rt-1',
    account: { id: 'acc-1', email: 'a@example.com', name: 'A' },
    subscription: 'active',
  });
  const attachRes = response(client, attachReq, { status: 'attached', accountId: 'acc-1', clientId: 'cli-1' });
  assert.equal(attachRes.accountAttachResult.status, 'attached');

  const switchReq = client.switchSessionAgent('session-1', 'claude', 'Continue', { model: 'sonnet' }, true, [], [
    { kind: 'page', id: 'tab-abc12345', name: 'PR #10', token: '@page:tab-abc1' },
  ]);
  assert.equal(switchReq.method, 'sessions.switchAgent');
  assert.equal(switchReq.params.summarize, true);
  assert.equal(switchReq.params.content[1].ref.kind, 'page');
});

test('decodes HM-2 project RPCs, projects.changed, archivedSessions, import, requests, and runningWork', () => {
  const client = new LiveSessions('host-1', 'Desktop');

  // Archived sessions partition out of active sessions and into archivedSessions.
  const listRes = response(client, client.listSessions(), [
    summary({ id: 'live-1', updatedAt: 100 }),
    summary({ id: 'arch-1', archivedAt: 90, updatedAt: 90 }),
    summary({ id: 'arch-2', archivedAt: 120, updatedAt: 120 }),
    summary({ id: 'sub-arch', origin: 'subagent', parentId: 'arch-1', archivedAt: 95 }),
  ]);
  assert.deepEqual(listRes.sessions.map((s) => s.id), ['live-1']);
  assert.deepEqual(listRes.archivedSessions.map((s) => s.id), ['arch-2', 'arch-1']);

  // projects.update encodes icon and decodes updatedProject without wiping projects.
  const updReq = client.updateProject('/repo/a', { icon: { kind: 'emoji', value: '🦊' } });
  assert.equal(updReq.method, 'projects.update');
  assert.deepEqual(updReq.params, { path: '/repo/a', icon: { kind: 'emoji', value: '🦊' } });
  const updRes = response(client, updReq, { path: '/repo/a', name: 'a', icon: { kind: 'emoji', value: '🦊' }, isRepository: true });
  assert.equal(updRes.projects, undefined);
  assert.equal(updRes.updatedProject.path, '/repo/a');
  assert.deepEqual(updRes.updatedProject.icon, { kind: 'emoji', value: '🦊' });
  assert.equal(updRes.updatedProject.isRepository, true);

  // projects.changed updates both projects and noProject.
  const changedEvt = event(client, {
    type: 'projects.changed',
    projects: [
      { path: '/repo/a', name: 'a', order: 0, sessionSort: 'created', sessionOrder: ['s1'] },
      { path: '/repo/b', name: 'b', order: 1, archivedAt: 500 },
    ],
    noProject: { sessionSort: 'name', sessionOrder: ['s2'] },
  });
  assert.equal(changedEvt.projects.length, 2);
  assert.equal(changedEvt.projects[0].sessionSort, 'created');
  assert.deepEqual(changedEvt.projects[0].sessionOrder, ['s1']);
  assert.equal(changedEvt.projects[1].archivedAt, 500);
  assert.deepEqual(changedEvt.noProject, { sessionSort: 'name', sessionOrder: ['s2'] });

  // projects.move, remove, noProject, setSessionSort, worktreeSettings, setWorktreeSettings.
  const mvReq = client.moveProject('/repo/b', '/repo/a');
  assert.deepEqual(mvReq.params, { path: '/repo/b', before: '/repo/a' });
  const rmReq = client.removeProject('/repo/b');
  assert.deepEqual(rmReq.params, { path: '/repo/b' });
  const npReq = client.noProject();
  const npRes = response(client, npReq, { sessionSort: 'custom', sessionOrder: ['x', 'y'] });
  assert.deepEqual(npRes.noProject, { sessionSort: 'custom', sessionOrder: ['x', 'y'] });
  const sortReq = client.setSessionSort('name', { kind: 'no_project' });
  assert.deepEqual(sortReq.params, { sort: 'name', path: null });
  const wtReq = client.worktreeSettings('/repo/a');
  const wtRes = response(client, wtReq, { branchTemplate: 'feat/{slug}', copy: ['.env'], setup: 'pnpm i', waitForSetup: true });
  assert.deepEqual(wtRes.worktreeSettings, { branchTemplate: 'feat/{slug}', copy: ['.env'], setup: 'pnpm i', waitForSetup: true });
  const setWtReq = client.setWorktreeSettings('/repo/a', { branchTemplate: 'kettu/{slug}', copy: [], setup: '', waitForSetup: false });
  assert.equal(setWtReq.method, 'projects.setWorktreeSettings');

  // agents.listSessions & sessions.import & sessions.unarchive.
  const impListReq = client.importableSessions('claude', '/repo/a');
  assert.equal(impListReq.method, 'agents.listSessions');
  const impListRes = response(client, impListReq, {
    sessions: [{ acpSessionId: 'ext-1', title: 'Fix auth', updatedAt: '2026-12-05T10:00:00Z', imported: false, held: true }],
    nextCursor: 'cur-2',
  });
  assert.equal(impListRes.importableSessions.sessions[0].acpSessionId, 'ext-1');
  assert.equal(impListRes.importableSessions.sessions[0].held, true);
  assert.equal(impListRes.importableSessions.nextCursor, 'cur-2');
  const impReq = client.importSession('claude', '/repo/a', 'ext-1', true);
  assert.deepEqual(impReq.params, { agentId: 'claude', projectPath: '/repo/a', acpSessionId: 'ext-1', fork: true });
  const unarchReq = client.unarchiveSession('arch-1');
  assert.equal(unarchReq.method, 'sessions.unarchive');

  // sessions.requests & sessions.runningWork.
  const reqsReq = client.sessionRequests('live-1');
  const reqsRes = response(client, reqsReq, {
    askedAt: { p1: 2000 },
    entries: [{
      id: 'p1',
      kind: 'tool',
      title: 'Run npm test',
      toolKind: 'execute',
      status: 'pending',
      permission: { requestId: 'r1', options: [{ id: 'yes', name: 'Allow', kind: 'allow_once' }] },
    }],
    suggestions: [],
  });
  assert.equal(reqsRes.sessionRequests.askedAt.p1, 2000);
  assert.equal(reqsRes.sessionRequests.entries.length, 1);
  const rwReq = client.runningWork(['live-1']);
  const rwRes = response(client, rwReq, {
    sessions: [{ sessionId: 'live-1', agentId: 'claude', turn: true, waiting: 1, commands: ['npm test'], tasks: [], subagents: ['sub-1', 'sub-2'], scheduled: 0 }],
  });
  assert.equal(rwRes.runningWork.length, 1);
  assert.equal(rwRes.runningWork[0].subagents.length, 2);
  assert.equal(rwRes.runningWork[0].commands[0], 'npm test');
});

test('scratch sessions clear derived projectName on Windows paths while named projects keep basename', () => {
  const client = new LiveSessions('host-win', 'Windows PC');
  const update = response(client, client.listSessions(), [
    summary({
      id: 'scratch-win',
      agentId: 'codex',
      projectPath: 'C:\\Users\\feng\\AppData\\Roaming\\Kettu\\scratch\\scratch-2026-12-06-a3f9c2',
      scratch: true,
      title: null,
    }),
    summary({
      id: 'named-win',
      agentId: 'codex',
      projectPath: 'C:\\Users\\feng\\DevProjects\\KettuAI\\',
      scratch: false,
      title: 'Fix bug',
    }),
  ]);
  const scratchSession = update.sessions.find(item => item.id === 'scratch-win');
  const namedSession = update.sessions.find(item => item.id === 'named-win');
  assert.equal(scratchSession.scratch, true);
  assert.equal(scratchSession.projectName, '');
  assert.equal(scratchSession.title, 'codex');
  assert.equal(namedSession.scratch, undefined);
  assert.equal(namedSession.projectName, 'KettuAI');
});
