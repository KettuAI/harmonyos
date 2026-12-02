import test from 'node:test';
import assert from 'node:assert/strict';
import {
  canRemoveWorktree,
  canRetrySession,
  directSubagentsOf,
  findInLoadedEntries,
  isSessionRunning,
  isWorktreeLive,
  menuPullRequestsOf,
  panelArtifactsCount,
  panelBoardRunningCount,
  panelChangesDisplay,
  panelSubSessionsDisplay,
  parseGitHubPrUrl,
  pullRequestColor,
  pullRequestIcon,
  pullRequestStateLabel,
  rawSessionIdOf,
  resumeCommandOf,
  sessionFolderOf,
  sessionNeedsAnswer,
  subSessionListOf,
  threadEndsInError,
  worktreeRemoveChoice,
} from '../main/ets/index.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';

function makeSummary(overrides = {}) {
  return {
    id: 'host-1/s1',
    hostId: 'host-1',
    hostName: 'Desktop',
    title: 'Main',
    projectName: 'harmonyos',
    projectPath: '/work/harmonyos',
    agentId: 'claude-code',
    agentName: 'Claude Code',
    model: 'sonnet',
    effort: 'medium',
    permissionMode: 'default',
    phase: 'idle',
    pendingRequestCount: 0,
    contextPercent: 0,
    updatedAt: 100,
    unread: false,
    pinned: false,
    ...overrides,
  };
}

function respond(client, req, result) {
  return client.receive({ type: 'response', id: req.id, result });
}

test('resumeCommandOf formats POSIX and Windows shell commands and skips added/unsupported agents', () => {
  const posix = makeSummary({ agentId: 'claude-code', acpSessionId: 'abc-123', projectPath: '/Users/dev/my app' });
  assert.equal(resumeCommandOf(posix), "cd '/Users/dev/my app' && claude --resume abc-123");

  const win = makeSummary({
    agentId: 'codex',
    acpSessionId: 'xyz 456',
    projectPath: 'E:\\code\\my repo',
    worktree: { path: 'E:\\code\\wt 1', branch: 'kettu/wt', base: 'main', baseOid: '111', state: 'ready' },
  });
  assert.equal(resumeCommandOf(win), 'pushd "E:\\code\\wt 1" && codex resume "xyz 456"');

  assert.equal(resumeCommandOf(makeSummary({ agentId: 'claude-code~custom', acpSessionId: 'abc' })), null);
  assert.equal(resumeCommandOf(makeSummary({ agentId: 'antigravity', acpSessionId: 'abc' })), null);
  assert.equal(resumeCommandOf(makeSummary({ agentId: 'claude-code', acpSessionId: undefined })), null);
});

test('sessionFolderOf prefers live worktree path and falls back to projectPath', () => {
  const liveWt = makeSummary({
    worktree: { path: '/wt/1', branch: 'feat', base: 'main', baseOid: 'a', state: 'ready' },
  });
  assert.equal(sessionFolderOf(liveWt, undefined), '/wt/1');
  assert.equal(isWorktreeLive(liveWt.worktree), true);
  assert.equal(canRemoveWorktree(liveWt.worktree), true);

  const removedWt = makeSummary({
    worktree: { path: '/wt/1', branch: 'feat', base: 'main', baseOid: 'a', state: 'removed' },
  });
  assert.equal(sessionFolderOf(removedWt, undefined), '/work/harmonyos');
  assert.equal(isWorktreeLive(removedWt.worktree), false);
  assert.equal(canRemoveWorktree(removedWt.worktree), false);

  const setupWt = makeSummary({
    worktree: { path: '/wt/1', branch: 'feat', base: 'main', baseOid: 'a', state: 'setup' },
  });
  assert.equal(isWorktreeLive(setupWt.worktree), true);
  assert.equal(canRemoveWorktree(setupWt.worktree), false);
});

test('worktreeRemoveChoice mirrors iOS clean/merged/atStake decision logic', () => {
  assert.equal(worktreeRemoveChoice({
    exists: true, branchExists: true, head: 'abc', uncommitted: 0, unpushed: 0, merged: true, others: [],
  }), 'branch');
  assert.equal(worktreeRemoveChoice({
    exists: true, branchExists: true, head: 'abc', uncommitted: 0, unpushed: 2, merged: true, others: [],
  }), 'branch');
  assert.equal(worktreeRemoveChoice({
    exists: true, branchExists: true, head: 'abc', uncommitted: 0, unpushed: 0, merged: false, others: [],
  }), 'worktree');
  assert.equal(worktreeRemoveChoice({
    exists: true, branchExists: true, head: 'abc', uncommitted: 1, unpushed: 0, merged: true, others: [],
  }), 'atStake');
  assert.equal(worktreeRemoveChoice({
    exists: true, branchExists: true, head: 'abc', uncommitted: 0, unpushed: 1, merged: false, others: [],
  }), 'atStake');
});

test('parseGitHubPrUrl, menuPullRequestsOf, and PR look helpers map states accurately', () => {
  assert.deepEqual(parseGitHubPrUrl('https://github.com/KettuAI/harmonyos/pull/42'), {
    owner: 'KettuAI', repo: 'harmonyos', number: 42,
  });
  assert.equal(parseGitHubPrUrl('https://example.com/not-a-pr'), null);

  const fromLegacyPr = menuPullRequestsOf(makeSummary({
    pr: { number: 7, state: 'merged', url: 'https://github.com/KettuAI/harmonyos/pull/7' },
  }));
  assert.equal(fromLegacyPr.length, 1);
  assert.equal(fromLegacyPr[0].owner, 'KettuAI');
  assert.equal(fromLegacyPr[0].state, 'merged');

  assert.equal(pullRequestIcon('merged'), 'merge');
  assert.equal(pullRequestIcon('closed'), 'pr-closed');
  assert.equal(pullRequestIcon('draft'), 'pr-draft');
  assert.equal(pullRequestIcon('open'), 'pr');
  assert.equal(pullRequestColor('merged', false), '#8250DF');
  assert.equal(pullRequestColor('merged', true), '#A371F7');
  assert.equal(pullRequestStateLabel('merged', 'zh-CN'), '已合并');
  assert.equal(pullRequestStateLabel('draft', 'en'), 'draft');
});

test('sub-sessions, sub-agents, board running count, panel badges, retry, and local find work cleanly', () => {
  assert.equal(rawSessionIdOf('host-1/s1'), 's1');
  assert.equal(rawSessionIdOf('s1'), 's1');

  const sessions = [
    makeSummary({ id: 'host-1/parent', status: 'ready' }),
    makeSummary({ id: 'host-1/sub-wait', parentId: 'parent', origin: 'user', status: 'awaiting_permission', pendingRequestCount: 1, updatedAt: 50 }),
    makeSummary({ id: 'host-1/sub-run', parentId: 'parent', origin: 'user', status: 'running', updatedAt: 80 }),
    makeSummary({ id: 'host-1/sub-done', parentId: 'parent', origin: 'user', status: 'ready', updatedAt: 90 }),
    makeSummary({ id: 'host-1/agent-1', parentId: 'parent', origin: 'subagent', status: 'running', createdAt: 10 }),
    makeSummary({ id: 'host-1/agent-2', parentId: 'parent', origin: 'subagent', status: 'ready', createdAt: 20 }),
  ];

  assert.equal(isSessionRunning(sessions[2]), true);
  assert.equal(sessionNeedsAnswer(sessions[1]), true);
  assert.equal(directSubagentsOf(sessions, 'host-1/parent').length, 2);
  const subs = subSessionListOf(sessions, 'host-1/parent');
  assert.equal(subs.length, 5);
  assert.deepEqual(panelSubSessionsDisplay(subs, 'zh-CN'), {
    waiting: 1, running: 2, total: 5, text: '1 个等你处理',
  });
  assert.deepEqual(panelSubSessionsDisplay([sessions[2]], 'en'), {
    waiting: 0, running: 1, total: 1, text: '1 running',
  });
  assert.deepEqual(panelSubSessionsDisplay([sessions[3]], 'zh-CN'), {
    waiting: 0, running: 0, total: 1, text: '1 个已完成',
  });

  const thread = {
    sessionId: 'host-1/parent',
    status: 'ready',
    entries: [
      { id: 'e1', kind: 'user', text: 'Check liquid glass menu', createdAt: 1 },
      { id: 'e2', kind: 'assistant', text: 'Updated liquid glass card', createdAt: 2 },
      { id: 'e3', kind: 'notice', severity: 'error', text: 'Rate limit exceeded', createdAt: 3 },
    ],
    queuedMessages: [],
    background: [
      { id: 'bg1', kind: 'shell', title: 'build', status: 'running', startedAt: 1 },
      { id: 'bg2', kind: 'shell', title: 'test', status: 'completed', startedAt: 2 },
    ],
  };

  assert.equal(panelBoardRunningCount(sessions, 'host-1/parent', thread), 2);
  assert.equal(threadEndsInError(thread.entries), true);
  assert.equal(canRetrySession(thread, true), true);
  assert.equal(canRetrySession(thread, false), false);
  assert.deepEqual(findInLoadedEntries(thread.entries, 'liquid GLASS'), ['e1', 'e2']);
  assert.deepEqual(findInLoadedEntries(thread.entries, 'a'), []);

  assert.deepEqual(panelChangesDisplay(null, 0, 0, 'zh-CN'), { kind: 'none', insertions: 0, deletions: 0, text: '' });
  assert.deepEqual(panelChangesDisplay(0, 0, 0, 'zh-CN'), { kind: 'text', insertions: 0, deletions: 0, text: '没有改动' });
  assert.deepEqual(panelChangesDisplay(2, 14, 3, 'zh-CN'), { kind: 'diff', insertions: 14, deletions: 3, text: '+14 −3' });
  assert.deepEqual(panelChangesDisplay(2, 0, 0, 'en'), { kind: 'text', insertions: 0, deletions: 0, text: '2' });

  const artifacts = [
    { id: 'a1', title: 'Page 1', hostId: 'host-1', hostName: 'Desktop', sessionId: 'parent', project: '/p', version: 1, updatedAt: 1, writing: false, kind: 'page' },
    { id: 'a2', title: 'Page 2', hostId: 'host-1', hostName: 'Desktop', sessionId: 'other', project: '/p', version: 1, updatedAt: 2, writing: false, kind: 'page' },
  ];
  assert.deepEqual(panelArtifactsCount(artifacts, 'host-1', '/p', 'parent'), { projectCount: 2, sessionCount: 1, badge: '1' });
  assert.deepEqual(panelArtifactsCount(artifacts, 'host-1', '/p', 'none'), { projectCount: 2, sessionCount: 0, badge: '2' });
  assert.deepEqual(panelArtifactsCount([], 'host-1', '/p', 'parent'), { projectCount: 0, sessionCount: 0, badge: '' });
});

test('LiveSessions parses session menu RPCs, viewers/git events, worktree/PR fields, and sideChat', () => {
  const client = new LiveSessions('host-1', 'Desktop');

  // agents.list forkSession capability
  const agentsReq = client.listAgents();
  const agentsUpd = respond(client, agentsReq, [
    { id: 'antigravity', name: 'Google Antigravity', state: 'ready', capabilities: { forkSession: false } },
    { id: 'claude-code', name: 'Claude Code', state: 'ready', capabilities: { forkSession: true } },
  ]);
  assert.equal(agentsUpd.agents[0].forkSession, false);
  assert.equal(agentsUpd.agents[1].forkSession, true);

  // Extended summary & thread parsing
  const openReqs = client.openSession('s1');
  respond(client, openReqs[0], {});
  const snap = respond(client, openReqs[1], {
    seq: 1,
    session: {
      id: 's1',
      agentId: 'antigravity',
      projectPath: '/work/harmonyos',
      title: 'Hide Sub-Agent Sessions in List',
      status: 'running',
      attention: 'none',
      permissionCount: 0,
      updatedAt: 1000,
      createdAt: 500,
      pinnedAt: 900,
      branch: 'kettu/session-699f24',
      acpSessionId: 'acp-1',
      pr: { number: 12, state: 'open', url: 'https://github.com/KettuAI/harmonyos/pull/12' },
      prs: [{ url: 'https://github.com/KettuAI/harmonyos/pull/12', owner: 'KettuAI', repo: 'harmonyos', number: 12, state: 'open', failing: false }],
      worktree: { path: '/wt/699f24', branch: 'kettu/session-699f24', base: 'main', baseOid: 'deadbeef', state: 'ready' },
      sideChat: { route: 'hidden', entries: [{ id: 'sc1', question: 'Why?', agentId: 'antigravity', route: 'hidden', status: 'answered', answer: 'Because.', steps: [], askedAt: 950 }] },
      background: [{ id: 'bg1', kind: 'shell', title: 'npm test', status: 'running', startedAt: 980 }],
    },
    entries: [],
  });
  assert.equal(snap.summary.rawTitle, 'Hide Sub-Agent Sessions in List');
  assert.equal(snap.summary.pinnedAt, 900);
  assert.equal(snap.summary.pr.number, 12);
  assert.equal(snap.summary.worktree.state, 'ready');
  assert.equal(snap.thread.sideChat.entries[0].answer, 'Because.');
  assert.equal(snap.thread.background[0].status, 'running');

  // session.viewers & git.changed live events
  const viewersEvent = client.receive({
    type: 'event',
    event: { type: 'session.viewers', sessionId: 's1', viewers: [{ kind: 'host', name: 'DESKTOP-CA' }] },
  });
  assert.equal(viewersEvent.viewers.sessionId, 's1');
  assert.equal(viewersEvent.viewers.viewers.length, 1);

  const gitEvent = client.receive({
    type: 'event',
    event: {
      type: 'git.changed',
      status: {
        projectPath: '/wt/699f24',
        repo: { root: '/wt/699f24', gitDir: '/wt/699f24/.git' },
        head: { branch: 'kettu/session-699f24', detached: false },
        changes: { staged: 1, unstaged: 2, untracked: 0, conflicted: 0, insertions: 10, deletions: 4 },
        updatedAt: 2000,
      },
    },
  });
  assert.equal(gitEvent.gitStatus.hasRepo, true);
  assert.equal(gitEvent.gitStatus.changeCount, 3);
  assert.equal(gitEvent.gitStatus.changes.insertions, 10);

  // RPC request payloads
  assert.deepEqual(client.renameSession('s1', 'New').params, { sessionId: 's1', title: 'New' });
  assert.deepEqual(client.renameSession('s1', null).params, { sessionId: 's1', title: null });
  assert.deepEqual(client.pinSession('s1', true).params, { sessionId: 's1', pinned: true });
  assert.deepEqual(client.markSessionUnread('s1', true).params, { sessionId: 's1', unread: true });
  assert.deepEqual(client.archiveSession('s1').params, { sessionId: 's1' });
  assert.deepEqual(client.deleteSession('s1').params, { sessionId: 's1' });
  assert.deepEqual(client.createSession('antigravity', '/work', {}, 'Sub', undefined, [], 's1').params.parentId, 's1');
  assert.equal(client.getNotifications().params, null);
  assert.deepEqual(client.setMutedSessions(['s1']).params, { choices: { muted: ['s1'] } });

  // notifications.get response
  const notifReq = client.getNotifications();
  const notifUpd = respond(client, notifReq, { choices: { muted: ['s1', 's2'] } });
  assert.deepEqual(notifUpd.mutedSessions, ['s1', 's2']);

  // sessions.find response
  const findReq = client.findInSession('s1', 'liquid');
  const findUpd = respond(client, findReq, { matches: [{ pos: 2, entryId: 'e2', role: 'agent' }], capped: false });
  assert.equal(findUpd.sessionFind.matches.length, 1);
  assert.equal(findUpd.sessionFind.matches[0].entryId, 'e2');

  // worktrees.inspect & remove
  const inspReq = client.inspectWorktree('s1');
  const inspUpd = respond(client, inspReq, {
    exists: true, branchExists: true, head: 'abc', uncommitted: 0, unpushed: 0, merged: true, others: [],
  });
  assert.equal(inspUpd.worktreeInspection.merged, true);
  const remReq = client.removeWorktree('s1', true, inspUpd.worktreeInspection);
  assert.equal(remReq.params.branch, 'delete');
  assert.equal(remReq.params.expected.head, 'abc');
});
