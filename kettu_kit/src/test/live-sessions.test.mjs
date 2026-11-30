import test from 'node:test';
import assert from 'node:assert/strict';
import { HostSessions } from '../../../entry/src/main/ets/state/HostSessions.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';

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
    { path: 'E:\code\harmonyos', name: 'harmonyos' },
    { path: 'E:\code\gone', name: 'gone', missing: true },
    { path: 'C:/work/unnamed' },
  ]);
  assert.deepEqual(projects.projects, [
    { path: 'E:\code\harmonyos', name: 'harmonyos' },
    { path: 'C:/work/unnamed', name: 'unnamed' },
  ]);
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
  assert.equal(event(client, { type: 'projects.changed', projects: [] }), null);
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
