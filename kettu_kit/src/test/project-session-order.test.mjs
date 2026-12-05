import test from 'node:test';
import assert from 'node:assert/strict';
import {
  buildHomeGroups,
  buildHomeProjects,
  groupProjectSessions,
  homeNodeMatchesQuery,
  moveHomeBotOrder,
  orderHomeBots,
} from '../main/ets/index.ts';

function makeSession(overrides) {
  return {
    id: overrides.id,
    hostId: overrides.hostId ?? 'h1',
    hostName: overrides.hostName ?? 'Mac',
    title: overrides.title ?? overrides.id,
    projectName: overrides.scratch ? '' : (overrides.projectName ?? 'app'),
    projectPath: overrides.scratch ? '' : (overrides.projectPath ?? '/work/app'),
    scratch: overrides.scratch ?? false,
    branch: overrides.branch,
    agentId: overrides.agentId ?? 'claude-code',
    agentName: overrides.agentName ?? 'Claude Code',
    model: 'sonnet',
    effort: 'medium',
    permissionMode: 'default',
    phase: overrides.phase ?? 'idle',
    status: overrides.status ?? 'ready',
    attention: overrides.attention ?? 'none',
    pendingRequestCount: overrides.pendingRequestCount ?? 0,
    contextPercent: 10,
    createdAt: overrides.createdAt ?? overrides.updatedAt ?? 1000,
    updatedAt: overrides.updatedAt ?? 1000,
    unread: overrides.unread ?? false,
    pinned: overrides.pinnedAt !== undefined,
    pinnedAt: overrides.pinnedAt,
    lastTurnReason: overrides.lastTurnReason,
    lastTurn: overrides.lastTurn,
    origin: 'user',
  };
}

test('groupProjectSessions buckets Pinned, Today, Yesterday, Earlier this week, and Months', () => {
  // Fixed Thursday 2026-06-18 15:00 local time (weekStartsOn = 0 -> Sunday 2026-06-14)
  const now = new Date(2026, 5, 18, 15, 0, 0).getTime();
  const today = new Date(2026, 5, 18, 10, 0, 0).getTime();
  const yesterday = new Date(2026, 5, 17, 14, 0, 0).getTime();
  const thisWeek = new Date(2026, 5, 15, 9, 0, 0).getTime();
  const prevMonth = new Date(2026, 4, 20, 12, 0, 0).getTime();

  const sessions = [
    makeSession({ id: 'h1/s-pin-2', title: 'Pinned 2', pinnedAt: 200, updatedAt: prevMonth }),
    makeSession({ id: 'h1/s-pin-1', title: 'Pinned 1', pinnedAt: 100, updatedAt: today }),
    makeSession({ id: 'h1/s-today', title: 'Today', updatedAt: today }),
    makeSession({ id: 'h1/s-yest', title: 'Yesterday', updatedAt: yesterday }),
    makeSession({ id: 'h1/s-week', title: 'Monday', updatedAt: thisWeek }),
    makeSession({ id: 'h1/s-may', title: 'May work', updatedAt: prevMonth }),
  ];

  const homeGroups = buildHomeGroups(sessions, [], [], null);
  const allNodes = homeGroups.needsYou.concat(homeGroups.running, homeGroups.recent);
  const groups = groupProjectSessions(allNodes, 'activity', undefined, 'pin', undefined, now, 0);

  assert.deepEqual(groups.map((g) => g.kind), ['pinned', 'today', 'yesterday', 'this_week', 'month']);
  assert.deepEqual(groups[0].nodes.map((n) => n.id), ['h1/s-pin-1', 'h1/s-pin-2']);
  assert.equal(groups[4].monthYear, 2026);
  assert.equal(groups[4].monthIndex, 4);
});

test('groupProjectSessions honors custom sort unlisted-top for rest and unlisted-bottom for pinned', () => {
  const sessions = [
    makeSession({ id: 'h1/p1', title: 'Pin 1', pinnedAt: 10, updatedAt: 100 }),
    makeSession({ id: 'h1/p2', title: 'Pin 2', pinnedAt: 20, updatedAt: 200 }),
    makeSession({ id: 'h1/a', title: 'Alpha', createdAt: 100, updatedAt: 100 }),
    makeSession({ id: 'h1/b', title: 'Beta', createdAt: 200, updatedAt: 200 }),
    makeSession({ id: 'h1/c', title: 'Gamma', createdAt: 300, updatedAt: 300 }),
  ];
  const hg = buildHomeGroups(sessions, [], [], null);
  const nodes = hg.recent;

  const custom = groupProjectSessions(nodes, 'custom', ['a', 'b'], 'custom', ['p2']);
  assert.equal(custom.length, 2);
  // Pinned: listed 'p2' comes first, unlisted 'p1' follows at bottom
  assert.deepEqual(custom[0].nodes.map((n) => n.id), ['h1/p2', 'h1/p1']);
  // Rest: unlisted 'c' leads at top, then listed 'a', 'b'
  assert.deepEqual(custom[1].nodes.map((n) => n.id), ['h1/c', 'h1/a', 'h1/b']);

  const byName = groupProjectSessions(nodes, 'name', undefined, 'pin', undefined);
  assert.deepEqual(byName[1].nodes.map((n) => n.id), ['h1/a', 'h1/b', 'h1/c']);
  assert.equal(homeNodeMatchesQuery(nodes[0], 'pin'), true);
  assert.equal(homeNodeMatchesQuery(nodes[0], 'nonexistent'), false);
});

test('buildHomeProjects places No project first, respects host project order, and prioritizes row lines', () => {
  const hosts = [{
    id: 'h1', name: 'Studio', platform: 'darwin', version: '0.1.51',
    connection: 'direct', latencyMs: 4, addresses: [], activeSessions: 3, needsYouCount: 1, pairedAt: 1,
  }];
  const projectsByHost = {
    h1: [
      { path: '/p/first', name: 'First', missing: false, lastOpenedAt: 10, movable: true, isRepository: true },
      { path: '/p/archived', name: 'Old', missing: false, lastOpenedAt: 5, archivedAt: 99, movable: true, isRepository: false },
      { path: '/p/second', name: 'Second', missing: false, lastOpenedAt: 20, movable: true, isRepository: false },
    ],
  };
  const sessions = [
    makeSession({ id: 'h1/scratch1', scratch: true, title: 'Quick ask', updatedAt: 500 }),
    makeSession({ id: 'h1/s1', projectPath: '/p/first', projectName: 'First', title: 'Wait', phase: 'needs_you', pendingRequestCount: 1, updatedAt: 300 }),
    makeSession({ id: 'h1/s2', projectPath: '/p/first', projectName: 'First', title: 'Run', phase: 'running', updatedAt: 400 }),
    makeSession({ id: 'h1/s3', projectPath: '/p/second', projectName: 'Second', title: 'Hit limit', lastTurn: { reason: 'limit', endedAt: 450 }, updatedAt: 450 }),
  ];
  const hg = buildHomeGroups(sessions, [], [], null);
  const rows = buildHomeProjects(hosts, projectsByHost, hg.needsYou.concat(hg.running, hg.recent));

  assert.equal(rows.length, 3);
  assert.equal(rows[0].project, undefined);
  assert.equal(rows[1].project?.path, '/p/first');
  assert.equal(rows[1].line.kind, 'waiting');
  assert.equal(rows[2].project?.path, '/p/second');
  assert.equal(rows[2].line.kind, 'stopped');
  assert.equal(rows[2].line.stoppedKind, 'limit');
});

test('HomeBotOrder preserves off-filter host Bots when moving visible Bots', () => {
  const bots = [
    { id: 'b1', hostId: 'h1', name: 'One', createdAt: 10 },
    { id: 'b2', hostId: 'h2', name: 'Two', createdAt: 20 },
    { id: 'b3', hostId: 'h1', name: 'Three', createdAt: 30 },
  ];
  const initial = orderHomeBots(bots, '');
  assert.deepEqual(initial.map((b) => b.id), ['b1', 'b2', 'b3']);

  const savedAll = 'h1/b1\nh2/b2\nh1/b3';
  // Filter to h1 only (h1/b1, h1/b3) and swap them
  const next = moveHomeBotOrder('h1/b3', 'h1/b1', ['h1/b1', 'h1/b3'], savedAll);
  assert.equal(next, 'h1/b3\nh2/b2\nh1/b1');

  const reordered = orderHomeBots(bots, next ?? '');
  assert.deepEqual(reordered.map((b) => b.id), ['b3', 'b2', 'b1']);
});
