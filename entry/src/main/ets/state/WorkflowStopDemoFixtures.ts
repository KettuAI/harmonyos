// Debug-only demo fixtures for workflow stop & user-held step states,
// consumed solely by DemoHostResponder (gated behind BuildProfile.DEBUG && kettu_demo).
// Pure TypeScript with ArkTS-strict types.

type JsonObj = Record<string, unknown>;

export const WF_DEMO_PROJECT: string = '/Users/demo/Dev/shop-web';
export const WF_DEMO_BRANCH: string = 'kettu/checkout-total';

export const WF_DEMO_TASK_RUNNING: string = 'wf-task-running';
export const WF_DEMO_TASK_HELD_STOPPED: string = 'wf-task-held-stopped';
export const WF_DEMO_TASK_HELD_QUEUED: string = 'wf-task-held-queued';
export const WF_DEMO_TASK_HELD_BUSY: string = 'wf-task-held-busy';
export const WF_DEMO_TASK_HELD_TALKING: string = 'wf-task-held-talking';
export const WF_DEMO_TASK_STOPPED: string = 'wf-task-stopped';
export const WF_DEMO_TASK_STOPPED_NO_ORIGIN: string = 'wf-task-stopped-no-origin';
export const WF_DEMO_TASK_STOPPED_EMPTY: string = 'wf-task-stopped-empty';
export const WF_DEMO_TASK_STUCK: string = 'wf-task-stuck';

export const WF_DEMO_ORIGIN_RUNNING: string = 'wf-origin-running';
export const WF_DEMO_ORIGIN_HELD: string = 'wf-origin-held';
export const WF_DEMO_ORIGIN_TALKING: string = 'wf-origin-talking';
export const WF_DEMO_ORIGIN_STOPPED: string = 'wf-origin-stopped';
export const WF_DEMO_ORIGIN_STOPPED_EMPTY: string = 'wf-origin-stopped-empty';
export const WF_DEMO_ORIGIN_DELIVERY_ONLY: string = 'wf-origin-delivery-only';

export const WF_DEMO_STEP_RUNNING: string = 'wf-step-running';
export const WF_DEMO_STEP_HELD_STOPPED: string = 'wf-step-held-stopped';
export const WF_DEMO_STEP_HELD_QUEUED: string = 'wf-step-held-queued';
export const WF_DEMO_STEP_HELD_BUSY: string = 'wf-step-held-busy';
export const WF_DEMO_STEP_HELD_TALKING: string = 'wf-step-held-talking';
export const WF_DEMO_STEP_STOPPED: string = 'wf-step-stopped';
export const WF_DEMO_STEP_STOPPED_NO_ORIGIN: string = 'wf-step-stopped-no-origin';
export const WF_DEMO_STEP_STUCK: string = 'wf-step-stuck';

interface DemoTaskState {
  id: string;
  status: 'running' | 'cancelled';
  heldByUser?: 'stopped' | 'talking';
  stuck: boolean;
  originSessionId?: string;
  stepSessionId?: string;
  branch?: string;
  hasStartedSteps: boolean;
  queued: boolean;
  sessionRunning: boolean;
}

function buildWorkflowDef(): JsonObj {
  return {
    format: 1,
    name: 'Feature development',
    description: 'Locate the root cause, make the change, run tests, review, and ship.',
    sendBackLimit: 3,
    locales: {
      'zh-CN': {
        name: '功能开发',
        description: '定位原因、修改、测试、复查并交付。',
        steps: {
          cause: '定位原因',
          change: '修改',
          test: '测试',
          review: '复查',
          ship: '交付',
        },
      },
    },
    steps: [
      { id: 'cause', name: 'Find the cause', prompt: 'Locate the root cause.', by: 'agent', handIn: 'outcome', outcomes: [{ name: 'Done', to: ['change'] }], youReview: false, reviewOf: [], tools: { mcp: [], skills: [] } },
      { id: 'change', name: 'Change', prompt: 'Apply the fix.', by: 'agent', handIn: 'outcome', outcomes: [{ name: 'Done', to: ['test'] }], youReview: false, reviewOf: [], tools: { mcp: [], skills: [] } },
      { id: 'test', name: 'Test', prompt: 'Run the test suite.', by: 'agent', handIn: 'outcome', outcomes: [{ name: 'Done', to: ['review'] }], youReview: false, reviewOf: [], tools: { mcp: [], skills: [] } },
      { id: 'review', name: 'Review', prompt: 'Review edge cases and refunds.', by: 'agent', handIn: 'outcome', outcomes: [{ name: 'Done', to: ['ship'] }], youReview: false, reviewOf: ['change'], tools: { mcp: [], skills: [] } },
      { id: 'ship', name: 'Ship', prompt: 'Commit and summarize changes.', by: 'agent', handIn: 'outcome', outcomes: [{ name: 'Done', to: [], end: 'done' }], youReview: false, reviewOf: [], tools: { mcp: [], skills: [] } },
    ],
  };
}

function demoConfig(): JsonObj[] {
  return [
    {
      id: 'mode',
      name: 'Mode',
      category: 'mode',
      type: 'select',
      value: 'default',
      choices: [{ value: 'default', name: 'Ask', description: 'Asks before edits' }],
    },
    {
      id: 'model',
      name: 'Model',
      category: 'model',
      type: 'select',
      value: 'gemini-4-neon',
      choices: [
        { value: 'gemini-4-neon', name: 'Gemini 4 Neon' },
        { value: 'claude-opus-4-6', name: 'Opus 4.6' },
      ],
    },
    {
      id: 'effort',
      name: 'Effort',
      category: 'thought_level',
      type: 'select',
      value: 'high',
      choices: [
        { value: 'medium', name: 'Medium' },
        { value: 'high', name: 'High' },
      ],
    },
  ];
}

export class WorkflowStopDemoState {
  private readonly baseNow: number;
  private readonly tasks: Map<string, DemoTaskState> = new Map();

  constructor(baseNow: number) {
    this.baseNow = baseNow;
    this.seed();
  }

  private seed(): void {
    const entries: DemoTaskState[] = [
      {
        id: WF_DEMO_TASK_RUNNING,
        status: 'running',
        stuck: false,
        originSessionId: WF_DEMO_ORIGIN_RUNNING,
        stepSessionId: WF_DEMO_STEP_RUNNING,
        branch: WF_DEMO_BRANCH,
        hasStartedSteps: true,
        queued: false,
        sessionRunning: true,
      },
      {
        id: WF_DEMO_TASK_HELD_STOPPED,
        status: 'running',
        heldByUser: 'stopped',
        stuck: false,
        originSessionId: WF_DEMO_ORIGIN_HELD,
        stepSessionId: WF_DEMO_STEP_HELD_STOPPED,
        branch: WF_DEMO_BRANCH,
        hasStartedSteps: true,
        queued: false,
        sessionRunning: false,
      },
      {
        id: WF_DEMO_TASK_HELD_QUEUED,
        status: 'running',
        heldByUser: 'stopped',
        stuck: false,
        originSessionId: WF_DEMO_ORIGIN_HELD,
        stepSessionId: WF_DEMO_STEP_HELD_QUEUED,
        branch: WF_DEMO_BRANCH,
        hasStartedSteps: true,
        queued: true,
        sessionRunning: false,
      },
      {
        id: WF_DEMO_TASK_HELD_BUSY,
        status: 'running',
        heldByUser: 'stopped',
        stuck: false,
        originSessionId: WF_DEMO_ORIGIN_HELD,
        stepSessionId: WF_DEMO_STEP_HELD_BUSY,
        branch: WF_DEMO_BRANCH,
        hasStartedSteps: true,
        queued: false,
        sessionRunning: true,
      },
      {
        id: WF_DEMO_TASK_HELD_TALKING,
        status: 'running',
        heldByUser: 'talking',
        stuck: false,
        originSessionId: WF_DEMO_ORIGIN_TALKING,
        stepSessionId: WF_DEMO_STEP_HELD_TALKING,
        branch: WF_DEMO_BRANCH,
        hasStartedSteps: true,
        queued: false,
        sessionRunning: false,
      },
      {
        id: WF_DEMO_TASK_STOPPED,
        status: 'cancelled',
        stuck: false,
        originSessionId: WF_DEMO_ORIGIN_STOPPED,
        stepSessionId: WF_DEMO_STEP_STOPPED,
        branch: WF_DEMO_BRANCH,
        hasStartedSteps: true,
        queued: false,
        sessionRunning: false,
      },
      {
        id: WF_DEMO_TASK_STOPPED_NO_ORIGIN,
        status: 'cancelled',
        stuck: false,
        stepSessionId: WF_DEMO_STEP_STOPPED_NO_ORIGIN,
        hasStartedSteps: true,
        queued: false,
        sessionRunning: false,
      },
      {
        id: WF_DEMO_TASK_STOPPED_EMPTY,
        status: 'cancelled',
        stuck: false,
        originSessionId: WF_DEMO_ORIGIN_STOPPED_EMPTY,
        hasStartedSteps: false,
        queued: false,
        sessionRunning: false,
      },
      {
        id: WF_DEMO_TASK_STUCK,
        status: 'running',
        stuck: true,
        originSessionId: WF_DEMO_ORIGIN_RUNNING,
        stepSessionId: WF_DEMO_STEP_STUCK,
        branch: WF_DEMO_BRANCH,
        hasStartedSteps: true,
        queued: false,
        sessionRunning: false,
      },
    ];
    for (let i = 0; i < entries.length; i++) {
      this.tasks.set(entries[i].id, entries[i]);
    }
  }

  private findByStepSession(rawSessionId: string): DemoTaskState | undefined {
    let found: DemoTaskState | undefined = undefined;
    this.tasks.forEach((st: DemoTaskState): void => {
      if (st.stepSessionId === rawSessionId) found = st;
    });
    return found;
  }

  private findByOriginSession(rawSessionId: string): DemoTaskState | undefined {
    if (rawSessionId === WF_DEMO_ORIGIN_RUNNING) return this.tasks.get(WF_DEMO_TASK_RUNNING);
    if (rawSessionId === WF_DEMO_ORIGIN_HELD) return this.tasks.get(WF_DEMO_TASK_HELD_STOPPED);
    if (rawSessionId === WF_DEMO_ORIGIN_TALKING) return this.tasks.get(WF_DEMO_TASK_HELD_TALKING);
    if (rawSessionId === WF_DEMO_ORIGIN_STOPPED) return this.tasks.get(WF_DEMO_TASK_STOPPED);
    if (rawSessionId === WF_DEMO_ORIGIN_STOPPED_EMPTY) return this.tasks.get(WF_DEMO_TASK_STOPPED_EMPTY);
    return undefined;
  }

  private buildSteps(st: DemoTaskState): JsonObj[] {
    const start = this.baseNow - 24 * 60000;
    if (!st.hasStartedSteps) {
      return [
        { id: 'cause', name: 'Find the cause', state: 'not_reached', rounds: 0 },
        { id: 'change', name: 'Change', state: 'not_reached', rounds: 0 },
        { id: 'test', name: 'Test', state: 'not_reached', rounds: 0 },
        { id: 'review', name: 'Review', state: 'not_reached', rounds: 0 },
        { id: 'ship', name: 'Ship', state: 'not_reached', rounds: 0 },
      ];
    }
    const reviewState = st.status === 'cancelled'
      ? 'not_reached'
      : (st.stuck ? 'error' : (st.heldByUser !== undefined ? 'waiting' : 'running'));
    const reviewStep: JsonObj = {
      id: 'review',
      name: 'Review',
      state: reviewState,
      rounds: 1,
      agentId: 'antigravity',
      sessionId: st.stepSessionId,
      startedAt: start + 14 * 60000,
    };
    if (st.heldByUser !== undefined) {
      reviewStep['heldByUser'] = st.heldByUser;
    }
    return [
      { id: 'cause', name: 'Find the cause', state: 'done', rounds: 1, agentId: 'claude-code', startedAt: start, endedAt: start + 4 * 60000 },
      { id: 'change', name: 'Change', state: 'done', rounds: 1, agentId: 'claude-code', startedAt: start + 4 * 60000, endedAt: start + 10 * 60000 },
      { id: 'test', name: 'Test', state: 'done', rounds: 1, agentId: 'codex', startedAt: start + 10 * 60000, endedAt: start + 14 * 60000 },
      reviewStep,
      { id: 'ship', name: 'Ship', state: 'not_reached', rounds: 0 },
    ];
  }

  private buildSummary(st: DemoTaskState): JsonObj {
    const start = this.baseNow - 24 * 60000;
    const summary: JsonObj = {
      id: st.id,
      projectPath: WF_DEMO_PROJECT,
      title: 'Fix the checkout total',
      workflowId: 'feature-dev',
      workflowName: 'Feature development',
      status: st.status,
      steps: this.buildSteps(st),
      at: st.hasStartedSteps ? 4 : 1,
      needsYou: st.status === 'running' && st.stuck && st.heldByUser === undefined,
      needKinds: st.status === 'running' && st.stuck && st.heldByUser === undefined ? ['stuck'] : [],
      error: st.status === 'running' && st.stuck && st.heldByUser === undefined,
      running: st.status === 'running' && !st.stuck && st.heldByUser === undefined,
      agents: ['claude-code', 'codex', 'antigravity'],
      unread: false,
      createdAt: start,
      updatedAt: this.baseNow - 30000,
    };
    if (st.branch !== undefined) summary['branch'] = st.branch;
    if (st.originSessionId !== undefined) summary['from'] = { sessionId: st.originSessionId };
    if (st.status === 'cancelled') summary['endedAt'] = this.baseNow - 25000;
    return summary;
  }

  private buildTaskViewObj(st: DemoTaskState): JsonObj {
    const start = this.baseNow - 24 * 60000;
    const base = this.buildSummary(st);
    const rounds: JsonObj[] = [];
    if (st.hasStartedSteps) {
      rounds.push(
        { id: 'r-cause-1', stepId: 'cause', n: 1, state: 'done', by: { agentId: 'claude-code', model: 'claude-opus-4-6', effort: 'high' }, pickedBy: { kind: 'first' }, queuedAt: start, startedAt: start, endedAt: start + 4 * 60000, outcome: 'Done', asking: false },
        { id: 'r-change-1', stepId: 'change', n: 1, state: 'done', by: { agentId: 'claude-code', model: 'claude-opus-4-6', effort: 'high' }, pickedBy: { kind: 'agent' }, queuedAt: start + 4 * 60000, startedAt: start + 4 * 60000, endedAt: start + 10 * 60000, outcome: 'Done', asking: false },
        { id: 'r-test-1', stepId: 'test', n: 1, state: 'done', by: { agentId: 'codex', model: 'gpt-5.3-codex', effort: 'high' }, pickedBy: { kind: 'agent' }, queuedAt: start + 10 * 60000, startedAt: start + 10 * 60000, endedAt: start + 14 * 60000, outcome: 'Done', asking: false },
      );
      const reviewRound: JsonObj = {
        id: `r-review-${st.id}`,
        stepId: 'review',
        n: 1,
        state: st.status === 'cancelled' ? 'stopped' : (st.stuck ? 'stuck' : 'working'),
        by: { agentId: 'antigravity', model: 'gemini-4-neon', effort: 'high' },
        pickedBy: { kind: 'agent' },
        sessionId: st.stepSessionId,
        queuedAt: start + 14 * 60000,
        startedAt: start + 14 * 60000,
        asking: false,
      };
      if (st.status === 'cancelled') reviewRound['endedAt'] = this.baseNow - 25000;
      if (st.heldByUser !== undefined) reviewRound['heldByUser'] = st.heldByUser;
      if (st.stuck) reviewRound['stuck'] = { reason: 'no_report', detail: null };
      rounds.push(reviewRound);
    }

    const needs: JsonObj[] = [];
    // Include a stale stuck need on held-stopped to prove held steps suppress stuck docks everywhere.
    if (st.status === 'running' && (st.stuck || st.id === WF_DEMO_TASK_HELD_STOPPED)) {
      needs.push({
        kind: 'stuck',
        stepId: 'review',
        roundId: `r-review-${st.id}`,
        sessionId: st.stepSessionId,
        reason: 'no_report',
        detail: null,
      });
    }

    base['workflow'] = buildWorkflowDef();
    base['text'] = 'Fix the 1-cent rounding discrepancy when a coupon and tax are both applied on checkout.';
    base['pace'] = 'balanced';
    base['rounds'] = rounds;
    base['waiting'] = [];
    base['arrows'] = [
      { from: 'cause', outcome: 'Done', to: ['change'], back: false, taken: st.hasStartedSteps ? 1 : 0 },
      { from: 'change', outcome: 'Done', to: ['test'], back: false, taken: st.hasStartedSteps ? 1 : 0 },
      { from: 'test', outcome: 'Done', to: ['review'], back: false, taken: st.hasStartedSteps ? 1 : 0 },
    ];
    base['needs'] = needs;
    base['notes'] = [];
    return base;
  }

  private buildStepSessionSummary(st: DemoTaskState): JsonObj {
    const now = this.baseNow;
    return {
      id: st.stepSessionId,
      title: 'Review',
      agentId: 'antigravity',
      model: 'gemini-4-neon',
      projectPath: WF_DEMO_PROJECT,
      branch: st.branch,
      status: st.sessionRunning ? 'running' : 'ready',
      attention: 'none',
      permissionCount: 0,
      origin: 'task',
      task: { taskId: st.id, stepId: 'review', roundId: `r-review-${st.id}` },
      turnStartedAt: st.sessionRunning ? now - 15000 : null,
      createdAt: now - 10 * 60000,
      updatedAt: now - 30000,
    };
  }

  private buildOriginSessionSummary(rawId: string): JsonObj {
    const now = this.baseNow;
    return {
      id: rawId,
      title: 'Fix the checkout total',
      agentId: 'claude-code',
      model: 'claude-opus-4-6',
      projectPath: WF_DEMO_PROJECT,
      branch: WF_DEMO_BRANCH,
      status: 'ready',
      attention: 'none',
      permissionCount: 0,
      origin: 'user',
      createdAt: now - 30 * 60000,
      updatedAt: now - 20000,
    };
  }

  taskSummaries(): JsonObj[] {
    const out: JsonObj[] = [];
    this.tasks.forEach((st: DemoTaskState): void => {
      out.push(this.buildSummary(st));
    });
    return out;
  }

  originSessions(): JsonObj[] {
    return [
      this.buildOriginSessionSummary(WF_DEMO_ORIGIN_RUNNING),
      this.buildOriginSessionSummary(WF_DEMO_ORIGIN_HELD),
      this.buildOriginSessionSummary(WF_DEMO_ORIGIN_TALKING),
      this.buildOriginSessionSummary(WF_DEMO_ORIGIN_STOPPED),
      this.buildOriginSessionSummary(WF_DEMO_ORIGIN_STOPPED_EMPTY),
      this.buildOriginSessionSummary(WF_DEMO_ORIGIN_DELIVERY_ONLY),
    ];
  }

  allStepSessions(): JsonObj[] {
    const out: JsonObj[] = [];
    this.tasks.forEach((st: DemoTaskState): void => {
      if (st.stepSessionId !== undefined) out.push(this.buildStepSessionSummary(st));
    });
    return out;
  }

  taskView(taskId: string): JsonObj | null {
    const st = this.tasks.get(taskId);
    if (st === undefined) return null;
    return this.buildTaskViewObj(st);
  }

  taskSessions(taskId: string): JsonObj[] | null {
    const st = this.tasks.get(taskId);
    if (st === undefined) return null;
    return st.stepSessionId !== undefined ? [this.buildStepSessionSummary(st)] : [];
  }

  cancelTask(taskId: string): JsonObj | null {
    const st = this.tasks.get(taskId);
    if (st === undefined) return null;
    st.status = 'cancelled';
    st.heldByUser = undefined;
    st.stuck = false;
    st.sessionRunning = false;
    return this.buildTaskViewObj(st);
  }

  retryTask(taskId: string): JsonObj | null {
    const st = this.tasks.get(taskId);
    if (st === undefined) return null;
    st.status = 'running';
    st.heldByUser = undefined;
    st.stuck = false;
    st.sessionRunning = true;
    return this.buildTaskViewObj(st);
  }

  suggestionsForSession(rawSessionId: string): JsonObj[] | null {
    const st = this.findByOriginSession(rawSessionId);
    if (st === undefined) return null;
    return [
      {
        id: `wfs-${st.id}`,
        sessionId: rawSessionId,
        purpose: 'start',
        source: { kind: 'library', workflowId: 'feature-dev' },
        workflow: buildWorkflowDef(),
        hash: 'demo-hash-1',
        approves: false,
        task: 'Fix the checkout total rounding discrepancy.',
        title: 'Fix the checkout total',
        pace: 'balanced',
        agentId: 'claude-code',
        tools: [],
        facts: { runs: 6, worktree: true },
        answer: {
          kind: 'started',
          taskId: st.id,
          items: [],
        },
        createdAt: this.baseNow - 24 * 60000,
      },
    ];
  }

  sessionSnapshot(rawSessionId: string): JsonObj | null {
    const stepTask = this.findByStepSession(rawSessionId);
    if (stepTask !== undefined) {
      return this.buildStepSnapshot(stepTask);
    }
    const originTask = this.findByOriginSession(rawSessionId);
    if (originTask !== undefined) {
      return this.buildOriginSnapshot(rawSessionId, originTask);
    }
    if (rawSessionId === WF_DEMO_ORIGIN_DELIVERY_ONLY) {
      return this.buildDeliveryOnlyOriginSnapshot(rawSessionId);
    }
    return null;
  }

  private buildStepSnapshot(st: DemoTaskState): JsonObj {
    const now = this.baseNow;
    const entries: JsonObj[] = [
      {
        id: `${st.id}-t1`,
        kind: 'tool',
        at: now - 240000,
        title: 'git diff',
        toolKind: 'execute',
        status: 'completed',
        content: [{ type: 'text', text: '2 files changed, 18 insertions(+), 6 deletions(-)' }],
        locations: [],
      },
      {
        id: `${st.id}-a1`,
        kind: 'agent',
        at: now - 180000,
        markdown: 'The change touches 2 files (`total.ts` and `tax.ts`). The previous test step passed all 48 cart tests with none skipped.\n\nNext I will check refunds, invoices, and exports one by one, rerun the 48 cart tests, and write a review report.',
        attachments: [],
        streaming: false,
      },
    ];

    if (st.heldByUser === 'talking') {
      entries.push(
        {
          id: `${st.id}-u2`,
          kind: 'user',
          at: now - 90000,
          content: [{ type: 'text', text: 'Skip the refund path for now, another branch is touching it.' }],
        },
        {
          id: `${st.id}-a2`,
          kind: 'agent',
          at: now - 60000,
          markdown: 'Got it, I will leave the refund path alone.',
          attachments: [],
          streaming: false,
        },
      );
    } else if (!st.stuck) {
      entries.push(
        {
          id: `${st.id}-u2`,
          kind: 'user',
          at: now - 90000,
          content: [{ type: 'text', text: 'This is too much, stop' }],
        },
        {
          id: `${st.id}-a2`,
          kind: 'agent',
          at: now - 60000,
          markdown: 'OK, I stopped.',
          attachments: [],
          streaming: false,
        },
      );
    }

    if (st.sessionRunning) {
      entries.push({
        id: `${st.id}-u3`,
        kind: 'user',
        at: now - 15000,
        content: [{ type: 'text', text: 'Also check how tax rounding behaves on export CSV rows.' }],
      });
    } else {
      entries.push({
        id: `${st.id}-end`,
        kind: 'turn_end',
        at: now - 55000,
        stopReason: 'end_turn',
        durationMs: 38000,
      });
    }

    const queue: JsonObj[] = st.queued
      ? [
        {
          id: 'q-wf-1',
          content: [{ type: 'text', text: 'Also check whether Escape dismisses the coupon hint.' }],
          at: now - 12000,
        },
      ]
      : [];

    return {
      session: {
        id: st.stepSessionId,
        agentId: 'antigravity',
        projectPath: WF_DEMO_PROJECT,
        status: st.sessionRunning ? 'running' : 'ready',
        title: 'Review',
        config: demoConfig(),
        usage: { used: 74000, size: 200000 },
        error: null,
        turnStartedAt: st.sessionRunning ? now - 15000 : null,
        createdAt: now - 10 * 60000,
        updatedAt: now - 30000,
        parentId: null,
        origin: 'task',
        task: { taskId: st.id, stepId: 'review', roundId: `r-review-${st.id}` },
        queue,
        queuePaused: false,
        commands: [],
      },
      entries,
      seq: 1,
      older: null,
    };
  }

  private buildOriginSnapshot(rawSessionId: string, st: DemoTaskState): JsonObj {
    const now = this.baseNow;
    const entries: JsonObj[] = [
      {
        id: `${rawSessionId}-u1`,
        kind: 'user',
        at: now - 1800000,
        content: [{ type: 'text', text: 'Where is checkout tax calculated?' }],
      },
      {
        id: `${rawSessionId}-a1`,
        kind: 'agent',
        at: now - 1780000,
        markdown: 'In `src/cart/tax.ts` — both checkout and invoices use it.',
        attachments: [],
        streaming: false,
      },
      {
        id: `${rawSessionId}-u2`,
        kind: 'user',
        at: now - 1600000,
        content: [{ type: 'text', text: 'When a coupon and tax are both applied, the total is off by 1 cent. Please fix it.' }],
      },
      {
        id: `${rawSessionId}-a2`,
        kind: 'agent',
        at: now - 1500000,
        markdown: 'Tax and the discounted subtotal are rounded separately before adding. I will run a workflow for this: Find the cause, Change, Test, Review, Ship.',
        attachments: [],
        streaming: false,
      },
      {
        id: `${rawSessionId}-wfs`,
        kind: 'tool',
        at: now - 1480000,
        title: 'Start workflow',
        toolKind: 'other',
        status: 'completed',
        structured: { suggestion: { id: `wfs-${st.id}` } },
        content: [{ type: 'text', text: `wfs-${st.id}` }],
        locations: [],
      },
      {
        id: `${rawSessionId}-end`,
        kind: 'turn_end',
        at: now - 1475000,
        stopReason: 'end_turn',
        durationMs: 9000,
      },
    ];

    if (st.status === 'cancelled') {
      entries.push({
        id: `${rawSessionId}-td`,
        kind: 'task_delivery',
        at: now - 25000,
        taskId: st.id,
        title: 'Fix the checkout total',
        status: 'cancelled',
        steps: st.hasStartedSteps ? 3 : 0,
        durationMs: st.hasStartedSteps ? 14 * 60000 : 0,
        deliverables: [],
      });
    }

    return {
      session: {
        id: rawSessionId,
        agentId: 'claude-code',
        projectPath: WF_DEMO_PROJECT,
        status: 'ready',
        title: 'Fix the checkout total',
        config: demoConfig(),
        usage: { used: 42000, size: 200000 },
        error: null,
        turnStartedAt: null,
        createdAt: now - 30 * 60000,
        updatedAt: now - 20000,
        parentId: null,
        origin: 'user',
        queue: [],
        queuePaused: false,
        commands: [],
      },
      entries,
      seq: 1,
      older: null,
    };
  }

  private buildDeliveryOnlyOriginSnapshot(rawSessionId: string): JsonObj {
    const now = this.baseNow;
    return {
      session: {
        id: rawSessionId,
        agentId: 'claude-code',
        projectPath: WF_DEMO_PROJECT,
        status: 'ready',
        title: 'Fix the checkout total',
        config: demoConfig(),
        usage: { used: 42000, size: 200000 },
        error: null,
        turnStartedAt: null,
        createdAt: now - 30 * 60000,
        updatedAt: now - 20000,
        parentId: null,
        origin: 'user',
        queue: [],
        queuePaused: false,
        commands: [],
      },
      entries: [
        {
          id: `${rawSessionId}-u1`,
          kind: 'user',
          at: now - 1600000,
          content: [{ type: 'text', text: 'When a coupon and tax are both applied, the total is off by 1 cent. Please fix it.' }],
        },
        {
          id: `${rawSessionId}-td`,
          kind: 'task_delivery',
          at: now - 25000,
          taskId: 'wf-task-orphan-stopped',
          title: 'Fix the checkout total',
          status: 'cancelled',
          steps: 3,
          durationMs: 14 * 60000,
          deliverables: [],
        },
      ],
      seq: 1,
      older: null,
    };
  }
}
