import test from 'node:test';
import assert from 'node:assert/strict';
import {
  branchNameProblem,
  branchTemplateFrame,
  buildHomeGroups,
  buildOverviewFacts,
  buildOverviewRows,
  canAgentDoWorkflowSteps,
  computeTaskFlowLayout,
  computeTaskStepFacts,
  formatNamedBranch,
  isValidBranchName,
  isWorkflowBackArrow,
  isWorkflowUsable,
  workflowBlockKind,
  workflowStepChain,
} from '../main/ets/index.ts';

const sampleWorkflow = {
  format: 1,
  name: 'Feature flow',
  description: 'Plan, build in parallel, review, ship.',
  locales: {
    'zh-CN': {
      name: '功能开发流',
      steps: { design: '设计', frontend: '前端', backend: '后端', review: '审阅' },
    },
  },
  sendBackLimit: 3,
  steps: [
    {
      id: 'design',
      name: 'Design',
      prompt: 'Design the feature',
      by: 'agent',
      handIn: 'document',
      outcomes: [
        { name: 'Approved', to: ['frontend', 'backend'] },
        { name: 'Drop', to: [], end: 'dropped' },
      ],
      youReview: true,
      reviewOf: [],
      tools: { mcp: [], skills: [] },
    },
    {
      id: 'frontend',
      name: 'Frontend',
      prompt: 'Build UI',
      by: 'agent',
      handIn: 'outcome',
      outcomes: [{ name: 'Built', to: ['review'] }],
      youReview: false,
      reviewOf: [],
      tools: { mcp: [], skills: [] },
    },
    {
      id: 'backend',
      name: 'Backend',
      prompt: 'Build API',
      by: 'agent',
      handIn: 'outcome',
      outcomes: [{ name: 'Built', to: ['review'] }],
      youReview: false,
      reviewOf: [],
      tools: { mcp: [], skills: [] },
    },
    {
      id: 'review',
      name: 'Review',
      prompt: 'Review changes',
      by: 'agent',
      handIn: 'outcome',
      outcomes: [
        { name: 'Ship', to: [], end: 'done' },
        { name: 'Fix', to: ['design'], limit: 2 },
      ],
      youReview: false,
      reviewOf: ['frontend', 'backend'],
      tools: { mcp: [], skills: [] },
    },
  ],
};

test('TaskFlowLayout positions parallel rows, join dots, back lanes, and early-end stubs', () => {
  const layout = computeTaskFlowLayout(sampleWorkflow, () => 64);
  assert.equal(layout.nodes.length, 4);
  const byId = new Map(layout.nodes.map((n) => [n.id, n]));
  assert.equal(byId.get('design').row, 0);
  assert.equal(byId.get('frontend').row, 1);
  assert.equal(byId.get('backend').row, 1);
  assert.equal(byId.get('review').row, 2);
  assert.ok(byId.get('frontend').x < byId.get('backend').x);

  // Early dropped outcome on row 0 becomes a side stub
  assert.equal(layout.outs.length, 1);
  assert.equal(layout.outs[0].from, 'design');
  assert.equal(layout.outs[0].end, 'dropped');

  // Bottom done end circle
  assert.equal(layout.ends.length, 1);
  assert.equal(layout.ends[0].end, 'done');

  // Join edges into review have join=true
  const joinEdges = layout.edges.filter((e) => !e.back && e.to === 'review');
  assert.equal(joinEdges.length, 2);
  assert.ok(joinEdges.every((e) => e.join));

  // Back edge from review to design
  const backEdges = layout.edges.filter((e) => e.back);
  assert.equal(backEdges.length, 1);
  assert.equal(backEdges[0].from, 'review');
  assert.equal(backEdges[0].to, 'design');
  assert.equal(isWorkflowBackArrow(sampleWorkflow, 'review', sampleWorkflow.steps[3].outcomes[1]), true);
});

test('TaskStepFacts, WorkflowEntry helpers, and WorktreeBranch validation match iOS', () => {
  const view = {
    summary: {
      id: 't1',
      hostId: 'h1',
      hostName: 'Mac',
      projectPath: '/dev/app',
      projectName: 'app',
      title: 'Add flow',
      workflowId: 'wf1',
      workflowName: 'Feature flow',
      status: 'running',
      steps: [
        { id: 'design', name: 'Design', state: 'needs_you', rounds: 1 },
        { id: 'frontend', name: 'Frontend', state: 'not_reached', rounds: 0 },
      ],
      needsYou: true,
      error: false,
      running: true,
      agents: ['claude-code'],
      unread: true,
      createdAt: 1000,
      updatedAt: 2000,
    },
    fullWorkflow: sampleWorkflow,
    rounds: [],
    fullRounds: [
      {
        id: 'rd1',
        stepId: 'design',
        n: 1,
        state: 'reviewing',
        by: { agentId: 'claude-code', model: 'opus', effort: 'high' },
        pickedBy: { kind: 'first' },
        queuedAt: 1000,
        startedAt: 1100,
        asking: false,
      },
    ],
    needs: [{ kind: 'review', stepId: 'design', roundId: 'rd1' }],
  };

  const facts = computeTaskStepFacts(view, 'design');
  assert.ok(facts);
  assert.equal(facts.sees, true);
  assert.equal(facts.seesFirst, true);
  assert.equal(facts.height, 90);
  assert.equal(facts.live, true);

  assert.equal(workflowStepChain(sampleWorkflow, 'zh-CN'), '设计 → 前端, 后端 → 审阅');
  assert.equal(canAgentDoWorkflowSteps('claude-code'), true);
  assert.equal(canAgentDoWorkflowSteps('codex:pro'), true);
  assert.equal(canAgentDoWorkflowSteps('pi'), false);

  const changedEntry = {
    id: 'wf1',
    hostId: 'h1',
    source: 'github',
    workflow: sampleWorkflow,
    name: 'Feature flow',
    problems: [],
    approval: 'changed',
    hash: 'abc',
    approvedAt: 1000,
    changedAt: 2000,
    pins: {},
  };
  assert.equal(isWorkflowUsable(changedEntry), false);
  assert.equal(workflowBlockKind(changedEntry), 'changed');

  assert.equal(isValidBranchName('kettu/fix-login'), true);
  assert.equal(isValidBranchName('-bad'), false);
  assert.equal(isValidBranchName('a..b'), false);
  assert.ok(branchNameProblem('foo.lock'));
  assert.deepEqual(branchTemplateFrame('kettu/{type}/{slug}'), { before: 'kettu/feat/', after: '' });
  assert.equal(formatNamedBranch('oauth-fix', 'kettu/{issue}-{slug}'), 'kettu/oauth-fix');
});

test('OverviewModels classifies tasks & sessions and surfaces PRs, artifacts, and steps', () => {
  const session = {
    id: 'h1/s1',
    hostId: 'h1',
    hostName: 'Mac',
    title: 'Ship PR',
    projectName: 'app',
    projectPath: '/dev/app',
    agentId: 'claude-code',
    agentName: 'Claude Code',
    model: 'opus',
    effort: 'high',
    permissionMode: 'default',
    phase: 'idle',
    pendingRequestCount: 0,
    contextPercent: 12,
    updatedAt: 5000,
    unread: true,
    prs: [{ url: 'https://github.com/KettuAI/Kettu/pull/99', owner: 'KettuAI', repo: 'Kettu', number: 99, state: 'open', failing: false }],
  };
  const task = {
    id: 't1',
    hostId: 'h1',
    hostName: 'Mac',
    projectPath: '/dev/app',
    projectName: 'app',
    title: 'Refactor auth',
    workflowId: 'wf1',
    workflowName: 'Feature flow',
    status: 'running',
    steps: [{ id: 'design', name: 'Design', state: 'needs_you', rounds: 1 }],
    needsYou: true,
    error: false,
    running: true,
    agents: ['claude-code'],
    unread: false,
    createdAt: 1000,
    updatedAt: 6000,
  };
  const groups = buildHomeGroups([session], [task], [], null);
  const allNodes = groups.needsYou.concat(groups.running).concat(groups.recent);
  const rows = buildOverviewRows(allNodes);
  assert.equal(rows.length, 2);
  assert.equal(rows[0].state, 'ready'); // ready first
  assert.equal(rows[1].state, 'you');

  const sessFacts = buildOverviewFacts({
    row: rows[0],
    hostCount: 2,
    zh: false,
    sessionOutputs: {
      artifacts: [{ id: 'art1', title: 'Report' }],
      references: [],
      reply: '## Done\nAll green.',
    },
  });
  assert.equal(sessFacts.prCount, 1);
  assert.equal(sessFacts.artifactCount, 1);
  assert.equal(sessFacts.outputs.length, 2);
  assert.equal(sessFacts.hostName, 'Mac');
});
