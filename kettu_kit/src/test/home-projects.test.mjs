import test from 'node:test';
import assert from 'node:assert/strict';

import {
  buildHomeProjects,
  buildHostHomeTree,
  groupProjectSessions,
  homeNodeMatchesQuery,
  parseProjectIcon,
  resolveHomeProjectLine,
  resolveProjectStartAgent,
} from '../main/ets/index.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';

function host(id, name, overrides = {}) {
  return {
    id,
    name,
    platform: 'win32',
    version: '0.1.50',
    connection: 'direct',
    signal: 'connected',
    latencyMs: 12,
    addresses: [],
    activeSessions: 0,
    needsYouCount: 0,
    pairedAt: 1000,
    ...overrides,
  };
}

function session(id, overrides = {}) {
  const hostId = overrides.hostId ?? 'h1';
  return {
    id: `${hostId}/${id}`,
    hostId,
    hostName: overrides.hostName ?? 'DESKTOP-1',
    title: overrides.title ?? `Session ${id}`,
    projectName: overrides.projectName ?? 'WeftLeaf',
    projectPath: overrides.projectPath ?? 'E:\\code\\WeftLeaf',
    agentId: overrides.agentId ?? 'claude-code',
    agentName: overrides.agentName ?? 'Claude Code',
    model: 'sonnet',
    effort: 'medium',
    permissionMode: 'default',
    phase: 'idle',
    pendingRequestCount: 0,
    contextPercent: 0,
    createdAt: overrides.createdAt ?? 1000,
    updatedAt: overrides.updatedAt ?? 2000,
    unread: false,
    ...overrides,
  };
}

test('buildHomeProjects places No project first, respects host project order, skips archived, and synthesizes fallbacks', () => {
  const h1 = host('h1', 'DESKTOP-1');
  const nodes = buildHostHomeTree('h1', [
    session('s-scratch', { scratch: true, projectName: '', projectPath: '', updatedAt: 5000, title: 'Scratch chat' }),
    session('s-wac', { projectName: 'WacOS', projectPath: 'E:\\code\\WacOS', updatedAt: 9000, title: 'Fix crash' }),
    session('s-weft', { projectName: 'WeftLeaf', projectPath: 'E:\\code\\WeftLeaf', updatedAt: 7000, title: 'Refactor' }),
    session('s-fallback', { projectName: 'legacy', projectPath: 'E:\\code\\legacy', updatedAt: 6000, branch: 'main' }),
  ], []);

  const projectsByHost = {
    h1: [
      { path: 'E:\\code\\WeftLeaf', name: 'WeftLeaf', isRepository: true, lastOpenedAt: 1000 },
      { path: 'E:\\code\\Archived', name: 'Archived', archivedAt: 1234 },
      { path: 'E:\\code\\WacOS', name: 'WacOS', isRepository: true, lastOpenedAt: 2000 },
      { path: 'E:\\code\\EmptyProj', name: 'EmptyProj', isRepository: false, lastOpenedAt: 500 },
    ],
  };

  const rows = buildHomeProjects([h1], projectsByHost, new Map([['h1', nodes]]));
  assert.deepEqual(
    rows.map((r) => r.project?.name ?? ':none'),
    [':none', 'WeftLeaf', 'WacOS', 'EmptyProj', 'legacy']
  );
  assert.equal(rows[0].nodes.length, 1);
  assert.equal(rows[0].line.kind, 'latest');
  assert.equal(rows[3].line.kind, 'empty');
  assert.equal(rows[4].project?.isRepository, true);
});

test('resolveHomeProjectLine prioritizes waiting > running > stopped > unread > latest > empty', () => {
  const makeNodes = (list) => buildHostHomeTree('h1', list, []);

  const waiting = makeNodes([
    session('a', { phase: 'running', updatedAt: 2000 }),
    session('b', { phase: 'needs_you', pendingRequestCount: 2, updatedAt: 1000 }),
  ]);
  assert.equal(resolveHomeProjectLine(waiting).kind, 'waiting');
  assert.equal(resolveHomeProjectLine(waiting).waitingCount, 2);

  const running = makeNodes([
    session('a', { phase: 'running', updatedAt: 2000 }),
    session('b', { phase: 'error', updatedAt: 3000 }),
  ]);
  assert.equal(resolveHomeProjectLine(running).kind, 'running');

  const stopped = makeNodes([
    session('a', { phase: 'error', updatedAt: 3000 }),
    session('b', { phase: 'idle', unread: true, updatedAt: 2000 }),
  ]);
  assert.equal(resolveHomeProjectLine(stopped).kind, 'stopped');

  const unread = makeNodes([
    session('a', { phase: 'idle', unread: false, updatedAt: 3000 }),
    session('b', { phase: 'idle', unread: true, updatedAt: 2000 }),
  ]);
  assert.equal(resolveHomeProjectLine(unread).kind, 'unread');
  assert.equal(resolveHomeProjectLine(unread).node?.session?.id, 'h1/b');

  assert.equal(resolveHomeProjectLine([]).kind, 'empty');
});

test('groupProjectSessions separates Pinned and groups by Today, Yesterday, Earlier this week, and Month', () => {
  // Wednesday, Dec 10, 2026 at 14:00 local time
  const now = new Date(2026, 11, 10, 14, 0, 0).getTime();
  const today = new Date(2026, 11, 10, 10, 0, 0).getTime();
  const yesterday = new Date(2026, 11, 9, 18, 0, 0).getTime();
  const earlierThisWeek = new Date(2026, 11, 7, 12, 0, 0).getTime(); // Monday of same week
  const lastMonth = new Date(2026, 10, 15, 12, 0, 0).getTime();

  const nodes = buildHostHomeTree('h1', [
    session('pinned', { pinnedAt: 100, updatedAt: lastMonth }),
    session('t1', { updatedAt: today, branch: 'main' }),
    session('y1', { updatedAt: yesterday, branch: 'kettu/session-1' }),
    session('w1', { updatedAt: earlierThisWeek }),
    session('m1', { updatedAt: lastMonth }),
  ], []);

  const groups = groupProjectSessions(nodes, 'activity', undefined, 'pin', undefined, now);
  assert.deepEqual(
    groups.map((g) => g.kind),
    ['pinned', 'today', 'yesterday', 'thisWeek', 'month']
  );
  assert.equal(groups[4].year, 2026);
  assert.equal(groups[4].month, 11);

  assert.equal(homeNodeMatchesQuery(nodes.find((n) => n.session?.id === 'h1/y1'), 'session-1'), true);
  assert.equal(homeNodeMatchesQuery(nodes.find((n) => n.session?.id === 'h1/y1'), 'nomatch'), false);
});

test('parseProjectIcon and resolveProjectStartAgent handle valid and fallback inputs', () => {
  assert.deepEqual(parseProjectIcon({ kind: 'icon', value: 'rocket', color: 'blue' }), {
    kind: 'icon',
    value: 'rocket',
    color: 'blue',
  });
  assert.deepEqual(parseProjectIcon({ kind: 'icon', value: 'code', color: 'unknown' }), {
    kind: 'icon',
    value: 'code',
  });
  assert.deepEqual(parseProjectIcon({ kind: 'emoji', value: '🦊' }), { kind: 'emoji', value: '🦊' });
  assert.equal(parseProjectIcon({ kind: 'invalid', value: 'x' }), undefined);

  const info = resolveProjectStartAgent(
    [{ id: 'antigravity', name: 'Antigravity' }, { id: 'claude-code', name: 'Claude Code' }],
    [{
      agentId: 'claude-code',
      config: [{
        id: 'model',
        category: 'model',
        name: 'Model',
        type: 'select',
        value: 'astra-6.2',
        choices: [{ value: 'astra-6.2', name: '6.2 Astra' }],
      }],
    }],
    'claude-code'
  );
  assert.deepEqual(info, { id: 'claude-code', label: '6.2 Astra' });
});

test('LiveSessions parses rich project metadata and projects.changed events', () => {
  const wire = new LiveSessions('h1', 'DESKTOP');
  const req = wire.listProjects();
  const res = wire.receive({
    type: 'response',
    id: req.id,
    ok: true,
    result: [{
      path: 'E:\\code\\WeftLeaf',
      name: 'WeftLeaf',
      icon: { kind: 'icon', value: 'rocket', color: 'orange' },
      lastOpenedAt: 5000,
      order: 1,
      sessionSort: 'created',
      repositories: [{ path: 'E:\\code\\WeftLeaf', name: 'WeftLeaf', source: 'root', git: true }],
    }],
  });
  assert.equal(res.projects?.length, 1);
  assert.equal(res.projects?.[0].isRepository, true);
  assert.equal(res.projects?.[0].movable, true);
  assert.equal(res.projects?.[0].sessionSort, 'created');
  assert.deepEqual(res.projects?.[0].icon, { kind: 'icon', value: 'rocket', color: 'orange' });

  const ev = wire.receive({ type: 'event', event: { type: 'projects.changed' } });
  assert.equal(ev.projectsChanged, true);
});
