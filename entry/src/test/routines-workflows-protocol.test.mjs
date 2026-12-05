import test from 'node:test';
import assert from 'node:assert/strict';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';
import { buildGlobalNeedItems } from '../main/ets/state/RequestStore.ts';

function callWire(wire, req, result) {
  return wire.receive({ type: 'response', id: req.id, result });
}

function sampleRoutineWire(overrides = {}) {
  return {
    id: 'rt-1',
    name: 'Morning Digest',
    prompt: 'Summarize overnight PRs',
    agentId: 'claude-code',
    projectPath: '/repo/kettu',
    options: [{ id: 'model', value: 'claude-sonnet-4' }, { id: 'effort', value: 'medium' }],
    trigger: {
      kind: 'schedule',
      schedule: { kind: 'weekly', days: [1, 3, 5], time: '09:30' },
    },
    scope: { level: 'commands', web: true },
    timeLimitMinutes: 60,
    enabled: true,
    botId: 'bot-dev',
    createdAt: 1000,
    updatedAt: 2000,
    checkedThrough: 1500,
    state: 'waiting',
    unseen: { failed: 0, ended: 0 },
    sessions: 4,
    activeRun: {
      id: 'run-1',
      routineId: 'rt-1',
      sessionId: 'sess-run-1',
      status: 'waiting',
      trigger: 'schedule',
      count: 1,
      startedAt: 1800,
      workingMs: 4200,
      changedFiles: [],
      seen: false,
    },
    nextRunAt: 3000,
    ...overrides,
  };
}

function sampleWorkflowEntryWire(overrides = {}) {
  return {
    id: 'wf-code-review',
    source: 'added',
    name: 'Code Review',
    origin: { kind: 'github', url: 'https://github.com/KettuAI/workflows/blob/main/review.yaml', repo: 'KettuAI/workflows', commit: 'abc1234' },
    approval: 'changed',
    approvedAt: 1700000000000,
    changedAt: 1700050000000,
    hash: 'sha256-new',
    pins: {
      review: { agentId: 'claude-code', model: 'claude-opus-4', effort: 'high' },
    },
    workflow: {
      name: 'Code Review',
      nameZh: '代码审查',
      description: 'Plan, build, and review.',
      descriptionZh: '规划、实现并审查。',
      steps: [
        {
          id: 'plan',
          name: 'Plan',
          kind: 'agent',
          review: true,
          outcomes: [{ key: 'next', label: 'Proceed', to: 'build' }],
        },
        {
          id: 'build',
          name: 'Build',
          kind: 'agent',
          outcomes: [{ key: 'next', label: 'Done', to: 'review' }],
        },
        {
          id: 'review',
          name: 'Review',
          kind: 'agent',
          reviewOf: 'build',
          outcomes: [{ key: 'pass', label: 'Ship' }, { key: 'fix', label: 'Fix', to: 'build' }],
        },
      ],
    },
    ...overrides,
  };
}

function sampleTaskWire(overrides = {}) {
  return {
    id: 'task-1',
    title: 'Ship HM-5',
    workflowId: 'wf-code-review',
    workflowName: 'Code Review',
    workflowNameZh: '代码审查',
    projectPath: '/repo/kettu',
    projectName: 'kettu',
    text: 'Achieve 1:1 parity with iOS',
    pace: 'balanced',
    status: 'waiting',
    createdAt: 1000,
    updatedAt: 2500,
    workflow: {
      name: 'Code Review',
      nameZh: '代码审查',
      steps: [
        { id: 'plan', name: 'Plan', kind: 'agent', review: true },
        { id: 'build', name: 'Build', kind: 'agent' },
        { id: 'review', name: 'Review', kind: 'agent', reviewOf: 'build' },
      ],
    },
    rounds: [
      {
        id: 'r-1',
        stepId: 'plan',
        n: 1,
        state: 'done',
        asking: false,
        sessionId: 's-plan-1',
        agentId: 'claude-code',
        model: 'claude-sonnet-4',
        startedAt: 1000,
        endedAt: 1400,
        outcome: 'next',
        outcomeLabel: 'Proceed',
        summary: 'Drafted full plan',
        document: { id: 'art-plan-1', title: 'Plan.md', version: 2 },
      },
    ],
    needs: [
      { kind: 'review', roundId: 'r-1', stepId: 'plan', title: 'Plan.md' },
    ],
    waiting: [
      {
        kind: 'review',
        roundId: 'r-1',
        stepId: 'plan',
        document: { id: 'art-plan-1', title: 'Plan.md', version: 2 },
        summary: 'Ready for approval',
      },
    ],
    arrows: [
      { from: 'plan', outcome: 'next', to: ['build'], back: false, taken: 1 },
      { from: 'review', outcome: 'fix', to: ['build'], back: true, taken: 0, limit: 3 },
    ],
    notes: [
      { text: 'Keep strict ArkTS rules', at: 1500 },
    ],
    deliverables: [
      { kind: 'document', title: 'Plan.md', artifactId: 'art-plan-1', version: 2 },
      { kind: 'pull_request', url: 'https://github.com/KettuAI/harmonyos/pull/99' },
    ],
    pins: {
      build: { agentId: 'codex', model: 'gpt-5-codex', effort: 'high' },
    },
    ...overrides,
  };
}

test('LiveSessions encodes and decodes all 9 routines.* RPCs, live events, and routine_change entries', () => {
  const wire = new LiveSessions('host-1', 'Mac Studio');

  // 1. routines.list preserves backwards-compatible search list + fullRoutines
  const listReq = wire.listRoutines();
  assert.equal(listReq.method, 'routines.list');
  const listUpdate = callWire(wire, listReq, {
    routines: [sampleRoutineWire()],
    problem: null,
  });
  assert.equal(listUpdate.routines?.length, 1);
  assert.equal(listUpdate.fullRoutines?.length, 1);
  assert.equal(listUpdate.fullRoutines?.[0].id, 'rt-1');
  assert.equal(listUpdate.fullRoutines?.[0].botId, 'bot-dev');
  assert.equal(listUpdate.fullRoutines?.[0].trigger.schedule.kind, 'weekly');
  assert.equal(listUpdate.fullRoutines?.[0].activeRun?.status, 'waiting');

  // 2. routines.create
  const createReq = wire.createRoutine({
    name: 'Nightly Checks',
    prompt: 'Run tests',
    agentId: 'claude-code',
    projectPath: '/repo/kettu',
    options: [{ id: 'model', value: 'claude-sonnet-4' }],
    schedule: { kind: 'every', minutes: 360, from: 1000 },
    scope: { level: 'commands', web: false },
    timeLimitMinutes: 45,
  });
  assert.equal(createReq.method, 'routines.create');
  assert.equal(createReq.params.name, 'Nightly Checks');
  assert.deepEqual(createReq.params.trigger, {
    kind: 'schedule',
    schedule: { kind: 'every', minutes: 360, from: 1000 },
  });
  const createUpdate = callWire(wire, createReq, sampleRoutineWire({ id: 'rt-2', name: 'Nightly Checks' }));
  assert.equal(createUpdate.routineChanged?.id, 'rt-2');

  // 3. routines.update
  const updateReq = wire.updateRoutine('rt-1', {
    name: 'Updated Digest',
    enabled: false,
    projectPathSet: true,
    projectPath: null,
  });
  assert.equal(updateReq.method, 'routines.update');
  assert.equal(updateReq.params.routineId, 'rt-1');
  assert.equal(updateReq.params.changes.name, 'Updated Digest');
  assert.equal(updateReq.params.changes.enabled, false);
  assert.equal(updateReq.params.changes.projectPath, null);
  const updateRes = callWire(wire, updateReq, sampleRoutineWire({ name: 'Updated Digest', enabled: false }));
  assert.equal(updateRes.routineChanged?.enabled, false);

  // 4. routines.delete
  const deleteReq = wire.deleteRoutine('rt-1');
  assert.equal(deleteReq.method, 'routines.delete');
  assert.deepEqual(deleteReq.params, { routineId: 'rt-1' });
  const deleteRes = callWire(wire, deleteReq, { ok: true });
  assert.equal(deleteRes.routineRemovedId, 'rt-1');

  // 5. routines.runNow
  const runNowReq = wire.runRoutineNow('rt-1');
  assert.equal(runNowReq.method, 'routines.runNow');
  const runNowRes = callWire(wire, runNowReq, {
    id: 'run-2',
    routineId: 'rt-1',
    sessionId: 'sess-run-2',
    status: 'running',
    trigger: 'manual',
    count: 1,
    startedAt: 4000,
    workingMs: 0,
    changedFiles: [],
    seen: false,
  });
  assert.equal(runNowRes.routineRunEvent?.id, 'run-2');
  assert.equal(runNowRes.routineRunEvent?.trigger, 'manual');

  // 6. routines.runs (paginated)
  const runsReq = wire.listRoutineRuns('rt-1', 4000);
  assert.equal(runsReq.method, 'routines.runs');
  assert.deepEqual(runsReq.params, { routineId: 'rt-1', before: 4000 });
  const runsRes = callWire(wire, runsReq, {
    runs: [
      { id: 'run-1', routineId: 'rt-1', sessionId: 'sess-run-1', status: 'done', trigger: 'schedule', count: 1, startedAt: 1800, endedAt: 2200, workingMs: 400, changedFiles: [], seen: true },
    ],
    older: 1800,
  });
  assert.equal(runsRes.routineRunPage?.runs.length, 1);
  assert.equal(runsRes.routineRunPage?.older, 1800);

  // 7. routines.markSeen & routines.cancelRun & routines.answerChange
  const seenReq = wire.markRoutineSeen('rt-1');
  assert.equal(seenReq.method, 'routines.markSeen');
  assert.deepEqual(seenReq.params, { routineId: 'rt-1' });
  const cancelReq = wire.cancelRoutineRun('run-2');
  assert.equal(cancelReq.method, 'routines.cancelRun');
  assert.deepEqual(cancelReq.params, { runId: 'run-2' });
  const answerReq = wire.answerRoutineChange('sess-1', 'rc-1', 'confirm');
  assert.equal(answerReq.method, 'routines.answerChange');
  assert.deepEqual(answerReq.params, { sessionId: 'sess-1', entryId: 'rc-1', decision: 'confirm' });

  // 8. Live events: routine.changed, routine.removed, routine.run
  const evChanged = wire.receive({ type: 'routine.changed', routine: sampleRoutineWire({ name: 'Live Rename' }) });
  assert.equal(evChanged?.routineChanged?.name, 'Live Rename');
  const evRemoved = wire.receive({ type: 'routine.removed', routineId: 'rt-9' });
  assert.equal(evRemoved?.routineRemovedId, 'rt-9');
  const evRun = wire.receive({
    type: 'routine.run',
    run: {
      id: 'run-3',
      routineId: 'rt-1',
      sessionId: 's-3',
      status: 'failed',
      trigger: 'schedule',
      count: 1,
      startedAt: 5000,
      endedAt: 5200,
      workingMs: 200,
      changedFiles: [],
      seen: false,
      error: { message: 'timeout' },
    },
  });
  assert.equal(evRun?.routineRunEvent?.status, 'failed');
  assert.equal(evRun?.routineRunEvent?.error?.message, 'timeout');

  // 9. routine_change thread entry decoding + before/after diff fields (via sessions.open)
  const openReqs = wire.openSession('sess-1');
  const readRes = callWire(wire, openReqs[1], {
    seq: 1,
    session: { id: 'sess-1', agentId: 'claude-code', status: 'idle', title: 'Test', createdAt: 1000, updatedAt: 6000 },
    entries: [
      {
        id: 'rc-entry-1',
        kind: 'routine_change',
        at: 6000,
        action: 'update',
        routineId: 'rt-1',
        expiresAt: 999999,
        routine: {
          name: 'Morning Digest',
          prompt: 'Check PRs and issues',
          schedule: { kind: 'weekly', days: [0, 1, 2, 3, 4, 5, 6], time: '09:00' },
          agentId: 'claude-code',
          scope: { level: 'commands', web: true },
          permissionMode: 'full',
          timeLimitMinutes: 60,
          enabled: true,
        },
        before: {
          name: 'Morning Digest',
          prompt: 'Check PRs',
          schedule: { kind: 'weekly', days: [1, 3, 5], time: '09:30' },
          agentId: 'claude-code',
          scope: { level: 'read', web: false },
          permissionMode: 'auto',
          timeLimitMinutes: 30,
          enabled: true,
        },
      },
    ],
  });
  const entry = readRes?.thread?.entries?.[0];
  assert.equal(entry?.kind, 'routine_change');
  assert.equal(entry?.routineChange?.action, 'update');
  assert.equal(entry?.routineChange?.routine.permissionMode, 'full');
  assert.equal(entry?.routineChange?.before?.permissionMode, 'auto');
  assert.equal(entry?.routineChange?.outcome, undefined);
});

test('RoutineNeeds surfaces waiting routine runs in global RequestStore', () => {
  const waitingRoutine = {
    id: 'rt-1',
    hostId: 'host-1',
    name: 'Deploy Check',
    prompt: 'Verify staging',
    agentId: 'claude-code',
    options: [],
    trigger: { kind: 'schedule', schedule: { kind: 'every', minutes: 60, from: 1000 } },
    scope: { level: 'commands', web: false },
    timeLimitMinutes: 60,
    enabled: true,
    createdAt: 1000,
    updatedAt: 2000,
    checkedThrough: 1000,
    state: 'waiting',
    unseen: { failed: 0, ended: 0 },
    sessions: 1,
    activeRun: {
      id: 'run-1',
      routineId: 'rt-1',
      sessionId: 'sess-wait',
      status: 'waiting',
      trigger: 'schedule',
      count: 1,
      startedAt: 2100,
      workingMs: 100,
      changedFiles: [],
      seen: false,
    },
  };
  const doneRoutine = {
    ...waitingRoutine,
    id: 'rt-2',
    name: 'Done Job',
    state: 'on',
    activeRun: undefined,
    lastRun: { ...waitingRoutine.activeRun, id: 'run-2', status: 'done', endedAt: 2200 },
  };

  const items = buildGlobalNeedItems({
    hosts: [{ id: 'host-1', name: 'Mac Studio', version: '0.1.51', platform: 'darwin', connection: 'relay', signal: 'connected', latencyMs: 12, addresses: [], activeSessions: 0, needsYouCount: 0, pairedAt: 1 }],
    hostOnline: () => true,
    sessions: [],
    subSessions: [],
    subagents: [],
    tasks: [],
    taskSessions: [],
    bots: [],
    botRequests: [],
    botSessions: [],
    routines: [waitingRoutine, doneRoutine],
    pendingAsks: {},
  });
  assert.equal(items.length, 1);
  assert.equal(items[0].kind, 'routine_run');
  assert.equal(items[0].routine?.id, 'rt-1');
  assert.equal(items[0].sessionId, 'host-1/sess-wait');
  assert.equal(items[0].title, 'Deploy Check');
});

test('LiveSessions encodes and decodes all tasks.* and workflows.* RPCs, approved diff snapshots, and task_delivery entries', () => {
  const wire = new LiveSessions('host-1', 'Mac Studio');

  // tasks.start
  const startReq = wire.startTask({
    workflowId: 'wf-code-review',
    projectPath: '/repo/kettu',
    text: 'Build HM-5',
    pace: 'thorough',
    agentId: 'claude-code',
    options: {},
    pins: { build: { agentId: 'codex', model: 'gpt-5-codex', effort: 'high' } },
  });
  assert.equal(startReq.method, 'tasks.start');
  assert.equal(startReq.params.workflowId, 'wf-code-review');
  assert.equal(startReq.params.pace, 'thorough');
  assert.equal(startReq.params.pins.build.agentId, 'codex');
  const startRes = callWire(wire, startReq, sampleTaskWire());
  assert.equal(startRes.taskView?.summary.id, 'task-1');
  assert.equal(startRes.taskView?.deliverables?.length, 2);
  assert.equal(startRes.taskView?.arrows.length, 2);
  assert.equal(startRes.taskView?.notes.length, 1);

  // tasks.review / answer / retry / cancel / note / pin / saveWorkflow / publishWorkflow
  assert.deepEqual(wire.reviewTaskRound('task-1', 'r-1', true, 'LGTM').params, {
    taskId: 'task-1', roundId: 'r-1', approve: true, note: 'LGTM',
  });
  assert.deepEqual(wire.reviewTaskRound('task-1', 'r-1', false, 'Fix edge case').params, {
    taskId: 'task-1', roundId: 'r-1', approve: false, note: 'Fix edge case',
  });
  assert.deepEqual(wire.answerTaskStep('task-1', 'r-1', 'pass', 'Ship it').params, {
    taskId: 'task-1', roundId: 'r-1', outcome: 'pass', note: 'Ship it',
  });
  assert.deepEqual(wire.retryTaskStep('task-1', 'build', 'Retry with clean build').params, {
    taskId: 'task-1', stepId: 'build', note: 'Retry with clean build',
  });
  assert.equal(wire.cancelTask('task-1').method, 'tasks.cancel');
  assert.deepEqual(wire.addTaskNote('task-1', 'Please verify zh-CN').params, {
    taskId: 'task-1', text: 'Please verify zh-CN',
  });
  assert.deepEqual(wire.pinTaskStep('task-1', 'review', { agentId: 'claude-code', model: 'claude-opus-4' }).params, {
    taskId: 'task-1', stepId: 'review', pick: { agentId: 'claude-code', model: 'claude-opus-4' },
  });
  assert.deepEqual(wire.pinTaskStep('task-1', 'review', null).params, {
    taskId: 'task-1', stepId: 'review', pick: null,
  });
  assert.equal(wire.saveTaskWorkflow('task-1').method, 'tasks.saveWorkflow');
  assert.equal(wire.publishTaskWorkflow('task-1').method, 'tasks.publishWorkflow');

  // task_delivery entry (via sessions.open)
  const tdReqs = wire.openSession('sess-origin');
  const tdRes = callWire(wire, tdReqs[1], {
    seq: 1,
    session: { id: 'sess-origin', agentId: 'claude-code', status: 'idle', title: 'Origin', createdAt: 1000, updatedAt: 7000 },
    entries: [
      {
        id: 'td-1',
        kind: 'task_delivery',
        at: 7000,
        taskId: 'task-1',
        title: 'Ship HM-5',
        status: 'done',
        steps: 3,
        durationMs: 42000,
        deliverables: [
          { kind: 'pull_request', url: 'https://github.com/KettuAI/harmonyos/pull/99' },
        ],
      },
    ],
  });
  const tdEntry = tdRes?.thread?.entries?.[0];
  assert.equal(tdEntry?.kind, 'task_delivery');
  assert.equal(tdEntry?.taskDelivery?.taskId, 'task-1');
  assert.equal(tdEntry?.taskDelivery?.deliverables.length, 1);

  // workflows.list
  const wfListReq = wire.listWorkflows();
  assert.equal(wfListReq.method, 'workflows.list');
  const wfListRes = callWire(wire, wfListReq, [sampleWorkflowEntryWire()]);
  assert.equal(wfListRes.workflows?.length, 1);
  assert.equal(wfListRes.workflows?.[0].approval, 'changed');
  assert.equal(wfListRes.workflows?.[0].approvedAt, 1700000000000);
  assert.equal(wfListRes.workflows?.[0].changedAt, 1700050000000);
  assert.equal(wfListRes.workflows?.[0].pins.review?.agentId, 'claude-code');

  // workflows.read with approved snapshot for unified diff
  const wfReadReq = wire.readWorkflow('wf-code-review');
  assert.equal(wfReadReq.method, 'workflows.read');
  const wfReadRes = callWire(wire, wfReadReq, {
    entry: sampleWorkflowEntryWire(),
    text: 'name: Code Review\nsteps:\n  - id: plan\n  - id: audit\n',
    approved: {
      text: 'name: Code Review\nsteps:\n  - id: plan\n',
      hash: 'sha256-old',
      approvedAt: 1700000000000,
    },
  });
  assert.equal(wfReadRes.workflowFile?.entry.hash, 'sha256-new');
  assert.equal(wfReadRes.workflowFile?.approved?.hash, 'sha256-old');
  assert.equal(wfReadRes.workflowFile?.approved?.approvedAt, 1700000000000);

  // workflows.add (url & file), update, approve, remove, pin, settings, setSettings
  assert.deepEqual(wire.addWorkflowUrl('https://github.com/a/b').params, { kind: 'url', url: 'https://github.com/a/b' });
  assert.deepEqual(wire.addWorkflowFile('my.yaml', 'name: My').params, { kind: 'file', name: 'my.yaml', text: 'name: My' });
  const refreshReq = wire.refreshWorkflow('wf-code-review');
  assert.equal(refreshReq.method, 'workflows.update');
  const refreshRes = callWire(wire, refreshReq, {
    changed: true,
    entry: sampleWorkflowEntryWire({ hash: 'sha256-refreshed' }),
  });
  assert.equal(refreshRes.workflowRefresh?.changed, true);
  assert.equal(refreshRes.workflowRefresh?.entry?.hash, 'sha256-refreshed');

  assert.deepEqual(wire.approveWorkflow('wf-code-review', 'sha256-new').params, { workflowId: 'wf-code-review', hash: 'sha256-new' });
  assert.deepEqual(wire.removeWorkflow('wf-code-review').params, { workflowId: 'wf-code-review' });
  assert.deepEqual(wire.pinWorkflowStep('wf-code-review', 'build', { agentId: 'codex' }).params, {
    workflowId: 'wf-code-review', stepId: 'build', pick: { agentId: 'codex' },
  });
  const settingsReq = wire.getWorkflowSettings();
  const settingsRes = callWire(wire, settingsReq, {
    suggest: true,
    agents: [{ agentId: 'claude-code', allowed: true, byDefault: true }],
  });
  assert.equal(settingsRes.workflowSettings?.suggest, true);
  assert.equal(settingsRes.workflowSettings?.agents[0].agentId, 'claude-code');
  assert.equal(settingsRes.workflowSettings?.agents[0].allowed, true);
  assert.deepEqual(wire.setWorkflowSettings(false, { codex: null }).params, { suggest: false, autoPick: { codex: null } });

  // Live workflows.changed event
  assert.equal(wire.receive({ type: 'workflows.changed' })?.workflowsChanged, true);
});

test('LiveSessions handles git.branches, sessions.create worktree, sessions.outputs, artifacts.comments, and AgentGuide RPCs', () => {
  const wire = new LiveSessions('host-1', 'Mac Studio');

  // git.branches
  const brReq = wire.gitBranches('/repo/kettu');
  assert.equal(brReq.method, 'git.branches');
  const brRes = callWire(wire, brReq, {
    branches: [{ name: 'dev', current: true, oid: 'abc1234567' }, { name: 'main', current: false }],
    remoteBranches: [{ name: 'origin/dev', oid: 'abc1234567' }],
    remotes: [{ name: 'origin', url: 'https://github.com/KettuAI/harmonyos.git' }],
  });
  assert.equal(brRes.branchList?.branches.length, 2);
  assert.equal(brRes.branchList?.branches[0].current, true);
  assert.equal(brRes.branchList?.remoteBranches[0].name, 'origin/dev');

  // sessions.create with worktree
  const createSessReq = wire.createSession(
    'claude-code',
    '/repo/kettu',
    {},
    'Ship HM-5',
    undefined,
    [],
    undefined,
    { base: 'origin/dev', branch: 'kettu/hm-5' },
  );
  assert.equal(createSessReq.method, 'sessions.create');
  assert.deepEqual(createSessReq.params.worktree, { base: 'origin/dev', branch: 'kettu/hm-5' });

  // sessions.outputs
  const outReq = wire.sessionOutputs('sess-1');
  assert.equal(outReq.method, 'sessions.outputs');
  const outRes = callWire(wire, outReq, {
    artifacts: [{ id: 'art-1', title: 'Report' }],
    references: ['https://github.com/KettuAI/harmonyos/pull/42'],
    reply: 'Finished build',
    plan: [{ content: 'Verify CI', status: 'in_progress' }],
  });
  assert.equal(outRes.sessionOutputs?.artifacts[0].id, 'art-1');
  assert.equal(outRes.sessionOutputs?.references[0], 'https://github.com/KettuAI/harmonyos/pull/42');
  assert.equal(outRes.sessionOutputs?.plan?.[0].status, 'in_progress');

  // artifacts.comments
  const cmtReq = wire.artifactComments('art-1');
  assert.equal(cmtReq.method, 'artifacts.comments');
  const cmtRes = callWire(wire, cmtReq, [
    {
      id: 'thr-1',
      resolved: false,
      anchor: { text: 'strict ArkTS', missing: false },
      comments: [{ id: 'c-1', author: { kind: 'user' }, body: 'Check this line', createdAt: 9000 }],
    },
  ]);
  assert.equal(cmtRes.artifactComments?.length, 1);
  assert.equal(cmtRes.artifactComments?.[0].anchorText, 'strict ArkTS');
  assert.equal(cmtRes.artifactComments?.[0].comments[0].body, 'Check this line');

  // agents.list allAgents + detectedPrograms + installAgent
  const agReq = wire.listAgents();
  const agRes = callWire(wire, agReq, [
    { id: 'claude-code', name: 'Claude Code', state: 'ready', registered: true, cliInstalled: true, hasInstallMethods: true },
    { id: 'codex', name: 'Codex', state: 'uninstalled', registered: true, uninstalled: true, cliInstalled: false, hasInstallMethods: true },
  ]);
  assert.equal(agRes.agents?.length, 2);
  assert.equal(agRes.allAgents?.length, 2);
  assert.equal(agRes.allAgents?.[1].uninstalled, true);

  const detReq = wire.detectedPrograms();
  assert.equal(detReq.method, 'agents.detectedPrograms');
  const detRes = callWire(wire, detReq, ['claude-code', 'opencode']);
  assert.deepEqual(detRes.detectedPrograms, ['claude-code', 'opencode']);

  const instReq = wire.installAgent('codex', 'npm');
  assert.equal(instReq.method, 'agents.install');
  assert.deepEqual(instReq.params, { agentId: 'codex', method: 'npm' });
});
