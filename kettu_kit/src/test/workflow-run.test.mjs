// What a started workflow's card shows, where its result goes, and which steps can be left out.
// The case table is Kettu's own (`src/shared/workflow-skip.test.ts`): keep it as it is there.

import assert from 'node:assert/strict';
import test from 'node:test';
import {
  canFinishTaskEarly,
  canSkipStep,
  canSkipTaskStep,
  ConversationRows,
  countDoneSteps,
  foldedEnds,
  halfwaySteps,
  hostSupportsWorkflowLeaveOut,
  keptSkips,
  placeWorkflows,
  resolveStepHoldBarState,
  resolveTurnRunState,
  runFocus,
  runStepHelp,
  stepDoing,
  stepLook,
  stepsAfterSkip,
  stepsSinceSkip,
  stepToSkip,
  stoppedByBringBack,
  taskRingStatesKey,
  wayForward,
  workflowCardsLast,
  workflowToDraw,
} from '../main/ets/index.ts';
import { parseTaskDeliveryEntry, parseTaskSummary, parseTaskView } from '../../../entry/src/main/ets/state/WorkflowProtocol.ts';
import { isWorkflowDraftCall, parseStepCheckFromRawTool, parseWorkflowSuggestion } from '../../../entry/src/main/ets/state/RequestProtocol.ts';

const CASES = [
  {
    why: 'steps in a row, until one is left',
    steps: { plan: { to: [['build']] }, build: { to: [['ship']] }, ship: { to: [['end:done']] } },
    asks: [
      [[], 'plan', true],
      [[], 'build', true],
      [[], 'ship', true],
      [['plan'], 'build', true],
      [['plan', 'build'], 'ship', false],
      [['ship', 'plan'], 'build', false],
      [['build'], 'build', true],
      [[], 'nowhere', false],
    ],
  },
  {
    why: 'an arrow back and one that gives the task up are no way forward',
    steps: {
      build: { to: [['check']] },
      check: { to: [['ship'], ['build'], ['check'], ['end:dropped']] },
      ship: { to: [['end:done'], ['build']] },
      never: { to: [['build'], ['end:dropped']] },
    },
    asks: [
      [[], 'check', true],
      [[], 'ship', true],
      [[], 'never', false],
    ],
  },
  {
    why: 'outcomes that lead to different places leave the choice to the user',
    steps: {
      triage: { to: [['fix'], ['ask']] },
      fix: { to: [['ship'], ['ship']] },
      ask: { to: [['ship'], ['end:done']] },
      plan: { to: [['ship'], ['ship', 'tell']] },
      ship: { to: [['end:done'], ['end:done']] },
      tell: { to: [['end:done']] },
    },
    asks: [
      [[], 'triage', false],
      [[], 'fix', true],
      [[], 'ask', false],
      [[], 'plan', false],
      [[], 'ship', true],
    ],
  },
  {
    why: 'a step that splits, the branches, and the one that brings them together',
    steps: {
      split: { to: [['front', 'back']] },
      front: { to: [['join']] },
      back: { to: [['join']] },
      join: { to: [['ship'], ['split']] },
      ship: { to: [['end:done']] },
    },
    asks: [
      [[], 'split', true],
      [['split'], 'front', true],
      [['split', 'front'], 'back', true],
      [['split', 'front', 'back'], 'join', true],
      [['split', 'front', 'back', 'join'], 'ship', false],
    ],
  },
  {
    why: 'a step that brings branches together and splits again has to merge them',
    steps: {
      split: { to: [['a', 'b']] },
      a: { to: [['join']] },
      b: { to: [['join']] },
      join: { to: [['c', 'd']] },
      c: { to: [['end:done']] },
      d: { to: [['end:done']] },
    },
    asks: [
      [[], 'join', false],
      [['a', 'b'], 'join', false],
      [[], 'a', true],
    ],
  },
  {
    why: 'so has one of two steps in a row that do so together, whichever is asked about last',
    steps: {
      split: { to: [['a', 'b']] },
      a: { to: [['join']] },
      b: { to: [['join']] },
      join: { to: [['tidy']] },
      tidy: { to: [['again']] },
      again: { to: [['c', 'd'], ['join']] },
      c: { to: [['end:done']] },
      d: { to: [['end:done']] },
    },
    asks: [
      [[], 'join', true],
      [[], 'again', true],
      [['join'], 'again', true],
      [['again'], 'join', true],
      [['join', 'tidy'], 'again', false],
      [['join', 'again'], 'tidy', false],
      [['tidy', 'again'], 'join', false],
    ],
  },
  {
    why: 'the user merges nothing, so a step of theirs in between does not help',
    steps: {
      split: { to: [['a', 'b']] },
      a: { to: [['join']] },
      b: { to: [['join']] },
      join: { to: [['again']], by: 'you' },
      again: { to: [['c', 'd']] },
      c: { to: [['end:done']] },
      d: { to: [['end:done']] },
    },
    asks: [
      [[], 'again', false],
      [[], 'join', true],
    ],
  },
];

function workflowOf(steps) {
  return {
    format: 1,
    name: 'Flow',
    description: '',
    locales: {},
    sendBackLimit: 3,
    steps: Object.entries(steps).map(([id, { to, by }]) => ({
      id,
      name: id,
      prompt: id,
      by: by ?? 'agent',
      handIn: 'note',
      outcomes: to.map((ids, at) => {
        const end = ids[0] === 'end:done' ? 'done' : ids[0] === 'end:dropped' ? 'dropped' : null;
        return { name: `Outcome ${at + 1}`, to: end ? [] : ids, end, limit: null };
      }),
      youReview: false,
      hint: null,
      reviewOf: [],
      tools: { mcp: [], skills: [] },
    })),
  };
}

// The workflow goes through the decoder, as one from a computer does.
const readWorkflow = (steps) => viewOf({ workflow: workflowOf(steps) }).fullWorkflow;

for (const { why, steps, asks } of CASES) {
  test(`which steps can be left out: ${why}`, () => {
    for (const [skipped, step, can] of asks) {
      assert.equal(canSkipStep(readWorkflow(steps), step, skipped), can, `with [${skipped}] skipped, ${step}`);
    }
  });
}

const ROW = {
  plan: { to: [['build']] },
  build: { to: [['check']] },
  check: { to: [['ship'], ['build']] },
  ship: { to: [['end:done']] },
};

function wireStep(id, state, more = {}) {
  const ran = state !== 'not_reached';
  return {
    id, name: id, state, rounds: ran ? 1 : 0, agentId: ran ? 'codex' : null, sessionId: ran ? `s-${id}` : null,
    startedAt: ran ? 1000 : null, endedAt: state === 'done' ? 61000 : null, ...more,
  };
}

function viewOf(more = {}) {
  return parseTaskView({
    id: 't1', projectPath: '/code/shop', title: 'Fix it', workflowId: 'w', workflowName: 'Flow', status: 'running',
    steps: [wireStep('plan', 'done'), wireStep('build', 'done'), wireStep('check', 'running'), wireStep('ship', 'not_reached')],
    needsYou: false, error: false, running: true, agents: [], unread: false, createdAt: 1000, updatedAt: 1000,
    workflow: workflowOf(ROW), rounds: [], needs: [], ...more,
  }, 'h1', 'Mac');
}

test('the picks of a suggestion are kept while the workflow still allows them', () => {
  const workflow = readWorkflow(CASES[0].steps);
  assert.deepEqual(keptSkips(workflow, ['plan', 'build', 'ship', 'gone', 'plan']), ['plan', 'build']);
  assert.deepEqual(keptSkips(undefined, ['plan']), []);
  assert.equal(wayForward(readWorkflow(ROW), 'check').to[0], 'ship');
});

test('leaving a step out of a running task: when it may, and where it goes on', () => {
  const view = viewOf();
  assert.equal(canSkipTaskStep(view, 'check'), true);
  assert.equal(canSkipTaskStep(view, 'build'), false, 'a done step');
  assert.equal(canSkipTaskStep(undefined, 'check'), false, 'not read yet');
  assert.equal(canSkipTaskStep(viewOf({ status: 'cancelled' }), 'check'), false);
  assert.deepEqual(stepsAfterSkip(view, 'check'), ['ship']);
  assert.deepEqual(stepsAfterSkip(view, 'ship'), [], 'the last step ends the task');
  const skipped = viewOf({
    steps: [wireStep('plan', 'done'), wireStep('build', 'done'), wireStep('check', 'not_reached', { skipped: true }), wireStep('ship', 'running')],
  });
  assert.equal(canSkipTaskStep(skipped, 'check'), false, 'left out already');
  assert.deepEqual(stepsSinceSkip(skipped, 'check'), ['ship']);
  assert.deepEqual(stoppedByBringBack(skipped, 'check'), ['ship']);
  const notThere = viewOf({
    steps: [wireStep('plan', 'done'), wireStep('build', 'running'), wireStep('check', 'not_reached', { skipped: true }), wireStep('ship', 'not_reached')],
  });
  assert.deepEqual(stoppedByBringBack(notThere, 'check'), [], 'nothing past it is at work');
});

test('ending early takes a step that is done or handed in its work', () => {
  assert.equal(canFinishTaskEarly(viewOf().summary), true);
  assert.equal(canFinishTaskEarly(viewOf({ status: 'done' }).summary), false);
  assert.equal(canFinishTaskEarly(viewOf({ steps: [wireStep('plan', 'running'), wireStep('ship', 'not_reached')] }).summary), false);
  assert.equal(canFinishTaskEarly(undefined), false);
  const review = (more, state = 'needs_you') => viewOf({ steps: [wireStep('plan', state, more), wireStep('ship', 'not_reached')] }).summary;
  assert.equal(canFinishTaskEarly(review({ handedIn: true })), true, 'it only waits for a review');
  assert.equal(canFinishTaskEarly(review({ handedIn: true }, 'running')), true, 'it picks who does the next step');
  assert.equal(canFinishTaskEarly(review({ handedIn: true, skipped: true })), false);
  assert.equal(canFinishTaskEarly(review({ handedIn: 'yes' })), false, 'a wrong type');
  assert.equal(canFinishTaskEarly(review({})), false, 'an older computer does not tell');
  assert.equal(canFinishTaskEarly({ ...review({ handedIn: true }), status: 'done' }), false);
});

test('only a computer from 0.2.4 on is offered it, and a dev or unknown build counts as new', () => {
  for (const [version, can] of [['0.2.3', false], ['0.1.200', false], ['0.2.4-beta.1', false], ['0.2.4', true], ['v0.3.0', true],
    ['1.0.0', true], ['0.0.0', true], ['0.0.0-dev', true], ['', true], [undefined, true]]) {
    assert.equal(hostSupportsWorkflowLeaveOut(version), can, String(version));
  }
});

test('the new fields are read, and their absence or a wrong type never fails the task', () => {
  const step = { ...wireStep('check', 'needs_you'), skipped: true, did: ' Read 4 files ', question: 'Refunds too?', roundStartedAt: 5000 };
  const task = parseTaskSummary({ id: 't1', steps: [step], endedEarly: true, result: 'Fixed.' }, 'h1', 'Mac');
  assert.equal(task.endedEarly, true);
  assert.equal(task.result, 'Fixed.');
  assert.deepEqual([task.steps[0].skipped, task.steps[0].did, task.steps[0].question, task.steps[0].roundStartedAt],
    [true, 'Read 4 files', 'Refunds too?', 5000]);

  const old = parseTaskSummary({ id: 't1', steps: [wireStep('check', 'running')] }, 'h1', 'Mac');
  assert.deepEqual([old.endedEarly, old.result, old.steps[0].skipped, old.steps[0].did, old.steps[0].question],
    [undefined, undefined, undefined, undefined, undefined]);
  const odd = parseTaskSummary({ id: 't1', endedEarly: 'yes', result: 7, steps: [{ ...step, skipped: 1, did: {}, question: null }] }, 'h1', 'Mac');
  assert.deepEqual([odd.endedEarly, odd.result, odd.steps[0].skipped, odd.steps[0].did, odd.steps[0].question],
    [undefined, undefined, undefined, undefined, undefined]);

  assert.equal(parseTaskDeliveryEntry({ id: 'd', taskId: 't1', status: 'done', result: 'Fixed.' }).result, 'Fixed.');
  assert.equal(parseTaskDeliveryEntry({ id: 'd', taskId: 't1', status: 'done' }).result, undefined);
});

test('a question is read from the step, its round and its need, and the report that asked it', () => {
  const view = viewOf({
    steps: [wireStep('plan', 'done'), wireStep('check', 'needs_you')],
    rounds: [{ id: 'r1', stepId: 'check', n: 1, state: 'working', asking: true, question: 'Refunds too?' }],
    needs: [{ kind: 'asking', stepId: 'check', roundId: 'r1', sessionId: 's-check', question: 'Refunds too?' }],
  });
  assert.equal(view.fullRounds[0].question, 'Refunds too?');
  assert.equal(view.rounds[0].question, 'Refunds too?');
  assert.equal(view.needs[0].question, 'Refunds too?');
  assert.deepEqual(runStepHelp(view.summary.steps[1], false, view),
    { press: 'answer', asks: true, question: 'Refunds too?', asked: 'check/r1/Refunds too?', need: view.needs[0] });
  const report = parseStepCheckFromRawTool('report', false, '{"question":"Refunds too?"}', { accepted: true, next: { kind: 'user' } }, '');
  assert.equal(report.next.kind, 'user');
  const suggestion = parseWorkflowSuggestion({ id: 'wfs-1', sessionId: 's1', purpose: 'start', workflow: workflowOf(ROW), answer: { kind: 'waiting' } });
  assert.equal(suggestion.workflow.steps.length, 4);
});

test('what a waiting step offers: answer, open its session or the task, or retry', () => {
  const asking = (needs, more = { sessionId: 's-check' }) => viewOf({ steps: [wireStep('check', 'needs_you', more)], needs });
  const press = (view) => runStepHelp(view.summary.steps[0], false, view);
  assert.deepEqual(press(asking([{ kind: 'asking', stepId: 'check', sessionId: 's-check' }])).press, 'open', 'a permission');
  assert.equal(press(asking([{ kind: 'asking', stepId: 'check', sessionId: 's-check' }])).asks, true);
  assert.equal(press(asking([{ kind: 'asking', stepId: 'check' }], { sessionId: undefined })).press, 'page', 'no session to open');
  for (const kind of ['review', 'person', 'something_new']) {
    const help = press(asking([{ kind, stepId: 'check', roundId: 'r1' }]));
    assert.deepEqual([help.press, help.asks], ['page', false], `${kind} is handled on the task's page`);
  }
  assert.deepEqual([press(asking([])).press, press(asking([])).asks], ['page', false], 'not told what it waits for');
  assert.equal(press(asking([{ kind: 'blocked', stepId: 'check', reason: { kind: 'no_agent' } }])).press, 'retry');
  const stuck = viewOf({ steps: [wireStep('check', 'error')], needs: [{ kind: 'stuck', stepId: 'check', reason: 'no_report' }] });
  assert.equal(press(stuck).press, 'retry');
  assert.equal(press(stuck).need.stuckReason, 'no_report');
  assert.equal(runStepHelp(stuck.summary.steps[0], true, stuck), undefined, 'nothing once it is over');
});

test('a step ended halfway is not done, and what an earlier one reported is not its result', () => {
  const at = { startedAt: 2000 };
  const cut = { ...at, stoppedHalfway: true };
  const task = (steps) => viewOf({ status: 'done', endedEarly: true, steps }).summary;
  const early = task([wireStep('plan', 'done'), wireStep('check', 'not_reached', { skipped: true, ...cut }),
    wireStep('build', 'not_reached', cut), wireStep('ship', 'not_reached')]);
  assert.deepEqual(halfwaySteps(early).map((s) => s.id), ['build'], 'one left out while at work is not named');
  assert.equal(early.steps[1].stoppedHalfway, true);
  assert.equal(countDoneSteps(early), 1);
  assert.equal(taskRingStatesKey(early), 'done', 'its ring is full');
  assert.deepEqual(halfwaySteps({ ...early, endedEarly: undefined }), [], 'a workflow that went its way');
  const older = task([wireStep('plan', 'done'), wireStep('build', 'not_reached', at), wireStep('ship', 'not_reached', { stoppedHalfway: 1 })]);
  assert.deepEqual(halfwaySteps(older), [], 'a start alone does not tell it, nor a wrong type');
});

test('the next question of a step is another one, though it was never seen at work in between', () => {
  const asked = (question, roundId = 'r1') => {
    const view = viewOf({
      steps: [wireStep('check', 'needs_you', { question })],
      needs: [{ kind: 'asking', stepId: 'check', roundId, sessionId: 's-check', question }],
    });
    return runStepHelp(view.summary.steps[0], false, view).asked;
  };
  assert.equal(asked('Refunds too?'), asked('Refunds too?'));
  assert.notEqual(asked('Refunds too?'), asked('Rounded up?'));
  assert.notEqual(asked('Refunds too?'), asked('Refunds too?', 'r2'), 'the same words in another round');
});

test('how each step looks, and what the title tells of', () => {
  const task = viewOf({
    steps: [wireStep('a', 'done'), wireStep('b', 'not_reached', { skipped: true }), wireStep('c', 'running'),
      wireStep('d', 'running', { heldByUser: 'stopped' }), wireStep('e', 'needs_you'), wireStep('f', 'error'), wireStep('g', 'not_reached')],
  }).summary;
  const steps = task.steps;
  assert.deepEqual(steps.map((s) => stepLook(s, false)), ['done', 'cut', 'run', 'held', 'ask', 'bad', 'wait']);
  assert.deepEqual(steps.map((s) => stepLook(s, true)), ['done', 'cut', 'cut', 'cut', 'cut', 'cut', 'cut']);
  assert.equal(taskRingStatesKey(task), 'done,running,waiting,needs_you,error,not_reached');

  const focus = (picked) => {
    const found = runFocus(viewOf({ steps: picked }).summary);
    return [found.look, found.at, found.total, found.steps.map((s) => s.id).join()];
  };
  assert.deepEqual(focus([wireStep('a', 'done'), wireStep('b', 'not_reached', { skipped: true }), wireStep('c', 'running'), wireStep('d', 'not_reached')]),
    ['run', 2, 3, 'c'], 'a step left out is not counted');
  assert.deepEqual(focus([wireStep('a', 'running'), wireStep('b', 'running', { heldByUser: 'talking' }), wireStep('c', 'needs_you')]),
    ['ask', 3, 3, 'c'], 'what waits for the user comes first');
  assert.deepEqual(focus([wireStep('a', 'done'), wireStep('b', 'waiting')]), ['run', 2, 2, ''], 'between two steps');
  assert.deepEqual(focus([wireStep('a', 'done'), wireStep('b', 'done')]), ['run', 2, 2, '']);
});

test('a long workflow folds the steps before the last done and after the next one', () => {
  const looks = (text) => [...text].map((c) => ({ d: 'done', r: 'run', w: 'wait', c: 'cut' })[c]);
  assert.deepEqual(foldedEnds(looks('dddrww')), { before: 0, after: 0 }, 'six are all shown');
  assert.deepEqual(foldedEnds(looks('dddrwww')), { before: 2, after: 2 });
  assert.deepEqual(foldedEnds(looks('ddrwwww')), { before: 0, after: 3 }, 'one row is not folded');
  assert.deepEqual(foldedEnds(looks('dddddrw')), { before: 4, after: 0 });
  assert.deepEqual(foldedEnds(looks('dcdrwcw')), { before: 2, after: 2 });
});

const own = (id) => ({ id, kind: 'user', createdAt: 1, text: 'hi' });
const card = (id, cardId = 'wfs-1') => ({ id, kind: 'tool', createdAt: 1, workflowSuggestionId: cardId, tool: { id, name: 'suggest_workflow', category: 'other', status: 'done' } });
const end = (id, taskId = 't1') => ({ id, kind: 'task_delivery', createdAt: 1, taskDelivery: { id, taskId, title: '', status: 'done', steps: 1, durationMs: 1, deliverables: [] } });
const reply = (id) => ({ id, kind: 'assistant', createdAt: 1, text: id });

test('a result shows in its card, or at the end once the user has gone on', () => {
  const started = () => 't1';
  const place = (entries, by = started) => {
    const { places, hiddenEnds } = placeWorkflows(entries, by);
    return [places.map((p) => [p.end ?? '', p.below, p.past]), hiddenEnds];
  };
  assert.deepEqual(place([own('u1'), card('c'), reply('a')]), [[['', false, false]], []]);
  assert.deepEqual(place([own('u1'), card('c'), end('e')]), [[['e', false, false]], ['e']], 'in place');
  assert.deepEqual(place([own('u1'), card('c'), end('e'), own('u2')]), [[['e', false, true]], ['e']], 'files may have changed since');
  assert.deepEqual(place([own('u1'), card('c'), own('u2'), end('e')]), [[['e', true, false]], []], 'at the end');
  const note = { ...own('n'), kettu: true };
  const approval = { ...own('p'), approval: true };
  const other = { ...own('o'), kind: 'session_message', fromSessionId: 's9' };
  assert.deepEqual(place([own('u1'), card('c'), note, approval, other, end('e')]), [[['e', false, false]], ['e']], 'not the user’s words');
  assert.deepEqual(place([own('u1'), end('e')]), [[['e', true, false]], []], 'a workflow without a card');
  assert.deepEqual(place([own('u1'), card('c'), end('e')], () => undefined), [[], ['e']], 'waits for its card to be read');
  assert.deepEqual(place([own('u1'), card('c'), own('u2'), end('e')], () => undefined), [[['e', true, false]], []]);
  assert.deepEqual(place([own('u1'), card('c'), end('e')], () => ''), [[['e', true, false]], []], 'a card that started nothing');
});

test('a workflow card comes last in its round', () => {
  const rows = new ConversationRows().build([own('u1'), card('c1'), reply('a1'), own('u2'), reply('a2'), card('c2', 'wfs-2'), reply('a3')], 'running');
  assert.deepEqual(rows.map((row) => row.id), ['u1', 'a1', 'c1', 'u2', 'a2', 'a3', 'c2']);
});

test('a card comes last in its round, and stands for the call that wrote its workflow', () => {
  const user = (id) => ({ id, kind: 'user' });
  const says = (id) => ({ id, kind: 'assistant' });
  const draft = (id) => ({ id, kind: 'tool', workflowDraft: true });
  const card = (id) => ({ id, kind: 'tool', workflowSuggestionId: `wfs-${id}` });
  const end = (id) => ({ id, kind: 'turn_end' });
  const order = (...entries) => workflowCardsLast(entries).map((entry) => entry.id).join(' ');
  assert.equal(order(user('u1'), draft('d1'), card('c1'), says('a1'), end('e1')), 'u1 a1 c1 e1');
  assert.equal(order(user('u1'), draft('d1'), card('c1'), says('a1')), 'u1 a1 c1', 'while it still writes');
  assert.equal(order(user('u1'), card('c1'), says('a1'), end('e1'), user('u2'), says('a2')), 'u1 a1 c1 e1 u2 a2');
  assert.equal(order(user('u1'), draft('d1'), says('a1'), user('u2'), card('c1')), 'u1 d1 a1 u2 c1', 'a draft nobody was shown stays a step');
  assert.equal(order(user('u1'), draft('d1'), says('a1')), 'u1 d1 a1');

  const call = (structured, status = 'completed') => isWorkflowDraftCall({ status, structured });
  assert.equal(call({ draft: true, workflow_id: 'draft:1' }), true);
  assert.equal(call({ draft: true, workflow_id: 'draft:1' }, 'failed'), false);
  assert.equal(call({ suggestion: { id: 'wfs-1', workflow_id: 'draft:1' } }), false);
  assert.equal(call(undefined), false);
});

test('what a running step is on', () => {
  const doing = (more) => stepDoing({ status: 'running', ...more });
  assert.deepEqual(doing({ activity: { toolKind: 'read', title: 'Read', detail: '/code/shop/src/cart/total.ts' } }), { kind: 'tool', toolKind: 'read', text: 'total.ts' });
  assert.deepEqual(doing({ activity: { toolKind: 'execute', title: 'Run', detail: './gradlew test' } }), { kind: 'tool', toolKind: 'execute', text: './gradlew test' });
  assert.deepEqual(doing({ activity: { toolKind: 'other', title: 'kettu: get_task', detail: 't1' } }), { kind: 'tool', text: 'kettu: get_task' });
  assert.deepEqual(doing({ activity: { toolKind: 'read', title: 'mcp__docs__read_page', detail: '/docs/api.md' } }), { kind: 'tool', text: 'mcp__docs__read_page', target: 'api.md' });
  assert.deepEqual(doing({ activity: { toolKind: 'other', title: 'mcp__kettu__report_step' } }), { kind: 'tool', text: 'mcp__kettu__report_step' });
  assert.deepEqual(doing({ plan: { done: 0, total: 1, current: { index: 0, text: 'Read the diff' } }, activity: { toolKind: 'read', title: 'Read' } }), { kind: 'plan', text: 'Read the diff' });
  assert.equal(stepDoing({ status: 'starting' }).kind, 'starting');
  assert.equal(stepDoing(undefined).kind, 'running');
});

test('a held step keeps its row while its turn only waits on background work', () => {
  const shows = (heldByUser, status, waitingBackground, taskStatus = 'running') => resolveStepHoldBarState({
    taskStatus, heldByUser, isSessionRunning: resolveTurnRunState(status, waitingBackground) === 'running', stepName: 'Check', canReturnToOrigin: true,
  })?.kind ?? null;
  assert.equal(shows('stopped', 'running', true), 'stopped');
  assert.equal(shows('talking', 'running', true), 'talking');
  assert.equal(shows('stopped', 'running', false), null, 'a turn at work');
  assert.equal(shows('stopped', 'awaiting_permission', true), null, 'its request has the place');
  assert.equal(shows('stopped', 'ready', false), 'stopped');
  assert.equal(shows('talking', 'running', true, 'cancelled'), 'workflow_stopped');
});

test('the flowchart keeps a step left out in its place, with only its way forward', () => {
  const steps = [wireStep('plan', 'done'), wireStep('build', 'done'), wireStep('check', 'not_reached', { skipped: true }), wireStep('ship', 'running')];
  const drawn = workflowToDraw(viewOf({ steps }));
  const names = (id) => drawn.steps.find((step) => step.id === id).outcomes.map((outcome) => outcome.name);
  assert.deepEqual(drawn.steps.map((step) => step.id), ['plan', 'build', 'check', 'ship']);
  assert.equal(names('check').length, 1);
  const whole = viewOf();
  assert.equal(workflowToDraw(whole), whole.fullWorkflow, 'nothing is left out');
});

test('a whole workflow skips the step at work, or the next one', () => {
  const at = (...steps) => stepToSkip(viewOf({ steps }).summary)?.id;
  assert.equal(at(wireStep('plan', 'done'), wireStep('build', 'running'), wireStep('check', 'not_reached')), 'build');
  assert.equal(at(wireStep('plan', 'done'), wireStep('build', 'not_reached', { skipped: true }), wireStep('check', 'waiting')), 'check');
  assert.equal(at(wireStep('plan', 'done'), wireStep('build', 'done')), undefined);
});
