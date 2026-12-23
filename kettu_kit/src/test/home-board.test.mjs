import test from 'node:test';
import assert from 'node:assert/strict';
import {
  buildBotWorkNodes,
  buildHomeBoard,
  finishedBotWork,
  groupProjectSessions,
  homeNodeEnd,
  homeNodeTitle,
  homeRowEnd,
  isProjectListed,
} from '../main/ets/index.ts';

const PROJECT = '/Users/me/app';

function session(id, overrides = {}) {
  return {
    id: `h/${id}`, hostId: 'h', hostName: 'Mac', title: id, projectName: 'app', projectPath: PROJECT,
    agentId: 'claude-code', phase: 'ready', attention: 'none', pendingRequestCount: 0, unread: false,
    createdAt: 1, updatedAt: 1, origin: 'user', ...overrides,
  };
}

function work(id, botId, at, overrides = {}) {
  const { visibility = 'project', ...rest } = overrides;
  return session(id, {
    origin: 'bot_work', updatedAt: at, createdAt: at,
    bot: { botId, role: 'work', botName: botId, visibility }, ...rest,
  });
}

function rowsOf(sessions, path, sort = 'activity', order) {
  const nodes = buildBotWorkNodes(sessions, [], []);
  return groupProjectSessions(nodes, sort, order, 'pin', undefined, 100, 0, path).flatMap((g) => g.rows);
}

test('a work session shows in its project when it or its Bot says so', () => {
  assert.equal(isProjectListed(session('own'), []), true);
  assert.equal(isProjectListed(work('a', 'bot', 1), []), true);
  assert.equal(isProjectListed(work('a', 'bot', 1, { visibility: 'bot_private' }), ['bot']), false);
  const unset = work('a', 'bot', 1);
  delete unset.bot.visibility;
  assert.equal(isProjectListed(unset, []), false);
  assert.equal(isProjectListed(unset, ['bot']), true);
  assert.equal(isProjectListed({ ...unset, scratch: true }, ['bot']), false);
  assert.equal(isProjectListed(session('main', { origin: 'bot_main' }), ['bot']), false);
});

test('archived work sessions are left out, and a waiting one runs while its Bot answers', () => {
  const nodes = buildBotWorkNodes(
    [work('a', 'bot', 1, { archivedAt: 5 }), work('b', 'bot', 2, { phase: 'needs_you', pendingRequestCount: 1 })],
    [session('kid', { parentId: 'h/b' })], [],
  );
  assert.deepEqual(nodes.map((n) => n.id), ['h/b']);
  assert.equal(nodes[0].needsYou, false);
  assert.equal(nodes[0].running, true);
  assert.deepEqual(nodes[0].children.map((c) => c.id), ['h/kid']);
});

test('folds the work of each Bot that has several, where its latest would stand', () => {
  const sessions = [
    work('a1', 'a', 10), work('b1', 'b', 30), work('a2', 'a', 40), work('a-pinned', 'a', 1, { pinnedAt: 1 }),
  ];
  const fold = `bot-work:a:${PROJECT}`;
  const folded = rowsOf(sessions, PROJECT);
  assert.deepEqual(folded.map((r) => r.id), ['a-pinned', fold, 'b1']);
  assert.deepEqual(folded[1].nodes.map((n) => n.id), ['h/a2', 'h/a1']);
  assert.equal(folded[1].foldKey, `h/${fold}`);
  assert.deepEqual(rowsOf(sessions).map((r) => r.id), ['a-pinned', 'a2', 'b1', 'a1']);
  assert.deepEqual(rowsOf(sessions, PROJECT, 'custom', ['b1', fold]).map((r) => r.id), ['a-pinned', 'b1', fold]);
});

test('a folded row says the state that matters most', () => {
  const end = (...sessions) => homeRowEnd(rowsOf(sessions, PROJECT)[0]).kind;
  const quiet = work('q', 'a', 50);
  assert.equal(end(quiet, work('b', 'a', 40)), 'time');
  assert.equal(end(quiet, work('b', 'a', 40, { unread: true })), 'unread');
  assert.equal(end(quiet, work('b', 'a', 40, { phase: 'running' }), work('c', 'a', 30, { unread: true })), 'runs');
  // A failure counts while it is the latest or not seen yet, and then before what runs.
  assert.equal(end(quiet, work('b', 'a', 40, { phase: 'error' })), 'time');
  assert.equal(
    end(quiet, work('b', 'a', 40, { phase: 'error', attention: 'unread', unread: true }),
      work('c', 'a', 30, { phase: 'running' })), 'failed');
});

test('only work that is over can be archived together', () => {
  const row = rowsOf([
    work('done', 'a', 5), work('runs', 'a', 4, { phase: 'running' }), work('open', 'a', 3),
    work('left', 'a', 2, { backgroundWork: true }),
  ], PROJECT)[0];
  const requests = [{ sessionId: 'open', status: 'running' }, { sessionId: 'done', status: 'delivered' }];
  assert.deepEqual(finishedBotWork(row, requests).map((s) => s.id), ['h/done']);
});

test('the board puts pinned sessions first and No project last', () => {
  const host = { id: 'h', name: 'Mac' };
  const nodes = buildBotWorkNodes([work('a', 'a', 1), work('p', 'a', 2, { pinnedAt: 3 })], [], [])
    .concat([{ ...buildBotWorkNodes([work('s', 'a', 9)], [], [])[0], scratch: true }]);
  const input = {
    hosts: [host], several: false, nodes, projectsByHost: { h: [{ path: PROJECT, name: 'app' }, { path: '/b', name: 'b' }] },
    noProjectByHost: {}, bots: [], requests: [], botSessions: [], botOrder: '', layout: 'computer', sort: 'custom',
    showEmpty: true, flatOrder: [], only: 'all',
  };
  const board = buildHomeBoard(input);
  assert.equal(board.parts, true);
  assert.deepEqual(board.pinned.map((n) => n.id), ['h/p']);
  assert.deepEqual(board.projects.map((p) => p.project?.path), [PROJECT, '/b', undefined]);
  assert.deepEqual(board.projects[0].nodes.map((n) => n.id), ['h/a']);
  assert.equal(buildHomeBoard({ ...input, only: 'waiting' }).empty, true);
  const choosing = buildHomeBoard({ ...input, pinnedInPlace: true });
  assert.deepEqual(choosing.pinned, []);
  assert.deepEqual(choosing.projects[0].nodes.map((n) => n.id).sort(), ['h/a', 'h/p']);
});

test('what has no time yet says none, not the first day of 1970', () => {
  const task = { status: 'running', steps: [{}, {}], error: undefined, at: undefined };
  const node = { id: 't', kind: 'task', task, children: [], swarmMembers: [], group: 'running' };
  assert.equal(homeNodeEnd(node).kind, 'none');
  assert.equal(homeNodeEnd({ ...node, task: { ...task, at: 1 } }).step, '1/2');
  const row = { nodes: [{ group: 'earlier' }, { group: 'earlier' }], updatedAt: 0 };
  assert.equal(homeRowEnd(row).kind, 'none');
});

test('a session without a title of its own has none, whatever it is filed under', () => {
  assert.equal(homeNodeTitle({ session: session('s', { title: 'app', untitled: true }) }), '');
  assert.equal(homeNodeTitle({ session: session('s', { title: 'app' }) }), 'app');
});
