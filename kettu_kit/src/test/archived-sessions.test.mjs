import test from 'node:test';
import assert from 'node:assert/strict';
import {
  archivedAgentFacets,
  archivedFilterAll,
  archivedFilterNoProject,
  archivedFilterProject,
  archivedHighlightSpans,
  archivedProjectFacets,
  archivedQueryWords,
  filterArchivedSessions,
  groupArchivedByDate,
} from '../main/ets/index.ts';

function archivedSession(overrides) {
  return {
    id: overrides.id,
    hostId: 'h1',
    hostName: 'Mac',
    title: overrides.title,
    projectName: overrides.scratch ? '' : (overrides.projectName ?? 'Kettu'),
    projectPath: overrides.scratch ? '' : (overrides.projectPath ?? '/dev/kettu'),
    scratch: overrides.scratch ?? false,
    branch: overrides.branch,
    agentId: overrides.agentId ?? 'claude-code',
    agentName: overrides.agentName ?? 'Claude Code',
    model: 'sonnet',
    effort: 'medium',
    permissionMode: 'default',
    phase: 'idle',
    pendingRequestCount: 0,
    contextPercent: 0,
    updatedAt: overrides.updatedAt ?? 1000,
    archivedAt: overrides.archivedAt ?? overrides.updatedAt ?? 1000,
    unread: false,
  };
}

test('ArchivedSessionsModel filters by project, noProject, agent, and multi-word query', () => {
  const list = [
    archivedSession({ id: 'h1/1', title: 'Fix OAuth login', projectPath: '/dev/kettu', projectName: 'Kettu', branch: 'fix/oauth', agentId: 'claude-code' }),
    archivedSession({ id: 'h1/2', title: 'Migrate database', projectPath: '/dev/cloud', projectName: 'Cloud', agentId: 'codex' }),
    archivedSession({ id: 'h1/3', title: 'Quick scratch note', scratch: true, agentId: 'claude-code' }),
  ];

  const pName = (p) => (p === '/dev/kettu' ? 'Kettu' : 'Cloud');
  const aName = (a) => (a === 'codex' ? 'Codex' : 'Claude Code');

  assert.deepEqual(archivedQueryWords('  oauth   kettu '), ['oauth', 'kettu']);
  assert.deepEqual(
    filterArchivedSessions(list, archivedFilterAll(), undefined, 'oauth kettu', pName, aName).map((s) => s.id),
    ['h1/1'],
  );
  assert.deepEqual(
    filterArchivedSessions(list, archivedFilterProject('/dev/cloud'), 'codex', '', pName, aName).map((s) => s.id),
    ['h1/2'],
  );
  assert.deepEqual(
    filterArchivedSessions(list, archivedFilterNoProject(), undefined, '', pName, aName).map((s) => s.id),
    ['h1/3'],
  );
});

test('ArchivedSessionsModel computes sorted project and agent facets with No project last', () => {
  const list = [
    archivedSession({ id: '1', title: 'A', projectPath: '/dev/b' }),
    archivedSession({ id: '2', title: 'B', projectPath: '/dev/a' }),
    archivedSession({ id: '3', title: 'C', projectPath: '/dev/a', agentId: 'codex' }),
    archivedSession({ id: '4', title: 'D', scratch: true, agentId: 'claude-code' }),
    archivedSession({ id: '5', title: 'E', scratch: true, agentId: 'claude-code' }),
    archivedSession({ id: '6', title: 'F', scratch: true, agentId: 'claude-code' }),
  ];
  const pFacets = archivedProjectFacets(list, (p) => (p === '/dev/a' ? 'Alpha' : 'Beta'), 'No project');
  assert.deepEqual(
    pFacets.map((f) => [f.name, f.count]),
    [['Alpha', 2], ['Beta', 1], ['No project', 3]],
  );

  const aFacets = archivedAgentFacets(list, (a) => (a === 'codex' ? 'Codex' : 'Claude Code'));
  assert.deepEqual(
    aFacets.map((f) => [f.agentId, f.count]),
    [['claude-code', 5], ['codex', 1]],
  );
});

test('ArchivedSessionsModel groups by date bucket and builds highlight spans', () => {
  const now = new Date(2026, 5, 18, 15, 0, 0).getTime();
  const list = [
    archivedSession({ id: '1', title: 'Today fix', archivedAt: new Date(2026, 5, 18, 9, 0, 0).getTime() }),
    archivedSession({ id: '2', title: 'Yesterday fix', archivedAt: new Date(2026, 5, 17, 9, 0, 0).getTime() }),
    archivedSession({ id: '3', title: 'Older fix', archivedAt: new Date(2026, 3, 5, 9, 0, 0).getTime() }),
  ];
  const groups = groupArchivedByDate(list, now, 0);
  assert.deepEqual(groups.map((g) => g.kind), ['today', 'yesterday', 'month']);
  assert.equal(groups[2].monthIndex, 3);

  const spans = archivedHighlightSpans('Fix OAuth Login Flow', ['oauth', 'flow']);
  assert.deepEqual(spans, [
    { text: 'Fix ', matched: false },
    { text: 'OAuth', matched: true },
    { text: ' Login ', matched: false },
    { text: 'Flow', matched: true },
  ]);
});
