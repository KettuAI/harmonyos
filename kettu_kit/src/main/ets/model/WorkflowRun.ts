// What a started workflow shows in the conversation it came from, and which of its steps the user
// can leave out. The rules are the computer's own (`canSkipStep`, `wayForward`, the run card's model
// and its place in the thread), so every device decides alike.
// Pure ArkTS-strict TypeScript with zero Node/DOM globals.

import type { SessionSummary, ThreadEntry, ToolKind } from './DomainModels';
import { hostIsSince } from './HostVersion';
import {
  isWorkflowBackArrow,
  latestStepNeed,
} from './WorkflowModels';
import type {
  ArrowView,
  StepState,
  TaskNeedSummary,
  TaskStatus,
  TaskStepSummary,
  TaskSummary,
  TaskViewSummary,
  WorkflowDefinition,
  WorkflowOutcome,
  WorkflowStep,
} from './WorkflowModels';

// MARK: Leaving steps out

/** The first Kettu whose host takes `tasks.skipStep`, `tasks.finishEarly`, and `skip` at a start. */
export const WORKFLOW_LEAVE_OUT_SINCE: string = '0.2.4';

/** Whether the computer can leave steps out and end a workflow early; an unknown version counts as new. */
export function hostSupportsWorkflowLeaveOut(hostVersion: string | undefined): boolean {
  return hostIsSince(hostVersion, WORKFLOW_LEAVE_OUT_SINCE);
}

function workflowStepById(workflow: WorkflowDefinition, stepId: string): WorkflowStep | undefined {
  return workflow.steps.find((step: WorkflowStep): boolean => step.id === stepId);
}

/**
 * The one way a workflow goes on from a step without the step itself: its outcomes that lead
 * forward, when they all lead to the same place. An arrow back and one that gives the task up are no
 * way forward. Undefined when the choice between several is the user's.
 */
export function wayForward(workflow: WorkflowDefinition, stepId: string): WorkflowOutcome | undefined {
  const step = workflowStepById(workflow, stepId);
  if (step === undefined) return undefined;
  const forward = step.outcomes.filter((outcome: WorkflowOutcome): boolean =>
    outcome.end !== 'dropped' && !isWorkflowBackArrow(workflow, step.id, outcome));
  const places = new Set<string>();
  for (let i = 0; i < forward.length; i++) {
    const end = forward[i].end;
    places.add(end !== undefined ? `end:${end}` : forward[i].to.join('\n'));
  }
  return places.size === 1 ? forward[0] : undefined;
}

/** Whether a step waits for several branches, itself or through steps before it that merge nothing. */
function bringsTogether(workflow: WorkflowDefinition, stepId: string, skipped: Set<string>): boolean {
  const from = workflow.steps.filter((step: WorkflowStep): boolean =>
    step.outcomes.some((outcome: WorkflowOutcome): boolean =>
      outcome.to.includes(stepId) && !isWorkflowBackArrow(workflow, step.id, outcome)));
  if (from.length > 1) return true;
  return from.some((step: WorkflowStep): boolean =>
    (skipped.has(step.id) || step.by === 'you') && bringsTogether(workflow, step.id, skipped));
}

/**
 * Whether a step can be left out besides those in `skipped`: it has one way forward, another step
 * stays, and no step that brings branches together and splits again goes unmerged.
 */
export function canSkipStep(workflow: WorkflowDefinition, stepId: string, skipped: string[] = []): boolean {
  if (wayForward(workflow, stepId) === undefined) return false;
  const out = new Set<string>(skipped);
  out.add(stepId);
  if (workflow.steps.every((step: WorkflowStep): boolean => out.has(step.id))) return false;
  return !Array.from(out).some((id: string): boolean =>
    (wayForward(workflow, id)?.to.length ?? 0) > 1 && bringsTogether(workflow, id, out));
}

/** The steps picked to be left out that still can be, as the agent may have rewritten the workflow since. */
export function keptSkips(workflow: WorkflowDefinition | undefined, picked: string[]): string[] {
  const kept: string[] = [];
  if (workflow === undefined) return kept;
  for (let i = 0; i < picked.length; i++) {
    if (!kept.includes(picked[i]) && canSkipStep(workflow, picked[i], kept)) kept.push(picked[i]);
  }
  return kept;
}

/** The steps the user left out of a task. */
export function skippedStepIds(task: TaskSummary): string[] {
  return task.steps
    .filter((step: TaskStepSummary): boolean => step.skipped === true)
    .map((step: TaskStepSummary): string => step.id);
}

/** Whether a running task's step can be left out now: it is not done, and the task can pass it. */
export function canSkipTaskStep(view: TaskViewSummary | undefined, stepId: string): boolean {
  if (view === undefined || view.fullWorkflow === undefined || view.summary.status !== 'running') return false;
  const step = view.summary.steps.find((s: TaskStepSummary): boolean => s.id === stepId);
  if (step === undefined || step.state === 'done' || step.skipped === true) return false;
  return canSkipStep(view.fullWorkflow, stepId, skippedStepIds(view.summary));
}

/**
 * The step a whole workflow's menu skips: the one held, at work or waiting for the user, or the next
 * to begin.
 */
export function stepToSkip(task: TaskSummary): TaskStepSummary | undefined {
  const kept = task.steps.filter((step: TaskStepSummary): boolean => step.skipped !== true);
  return kept.find((step: TaskStepSummary): boolean => step.heldByUser !== undefined) ??
    kept.find((step: TaskStepSummary): boolean => step.state === 'running') ??
    kept.find((step: TaskStepSummary): boolean => step.state === 'needs_you' || step.state === 'error') ??
    kept.find((step: TaskStepSummary): boolean => step.state === 'waiting');
}

/**
 * Whether a task can end here as done: a step is done, or handed in its work and only waits for
 * what comes after. Without one it is a stop.
 */
export function canFinishTaskEarly(task: TaskSummary | undefined): boolean {
  return task !== undefined && task.status === 'running' &&
    task.steps.some((step: TaskStepSummary): boolean =>
      step.skipped !== true && (step.state === 'done' || step.handedIn === true));
}

/** The steps a task goes on to when `stepId` is left out too; none when it ends there. */
export function stepsAfterSkip(view: TaskViewSummary, stepId: string): string[] {
  const workflow = view.fullWorkflow;
  if (workflow === undefined) return [];
  const skipped = new Set<string>(skippedStepIds(view.summary));
  skipped.add(stepId);
  const reached: string[] = [];
  const seen = new Set<string>();
  const queue: string[] = [stepId];
  for (let i = 0; i < queue.length; i++) {
    const id = queue[i];
    if (seen.has(id)) continue;
    seen.add(id);
    if (!skipped.has(id)) {
      reached.push(id);
      continue;
    }
    const next = wayForward(workflow, id)?.to ?? [];
    for (let j = 0; j < next.length; j++) queue.push(next[j]);
  }
  return reached;
}

function isAtWork(state: StepState): boolean {
  return state === 'running' || state === 'needs_you' || state === 'error';
}

/**
 * What a running task does since `stepId` was left out: the steps after it that are at work, or
 * whichever are, such as another branch their join waits for, and the steps after it until any is.
 */
export function stepsSinceSkip(view: TaskViewSummary, stepId: string): string[] {
  const after = stepsAfterSkip(view, stepId);
  const atWork = view.summary.steps
    .filter((step: TaskStepSummary): boolean => step.skipped !== true && isAtWork(step.state))
    .map((step: TaskStepSummary): string => step.id);
  const next = after.filter((id: string): boolean => atWork.includes(id));
  if (next.length > 0) return next;
  return atWork.length > 0 ? atWork : after;
}

/** Whether the task went over this arrow, so that it stays in the chart whatever was left out since. */
function wasTaken(view: TaskViewSummary, stepId: string, outcome: string): boolean {
  return (view.arrows ?? []).some((arrow: ArrowView): boolean =>
    arrow.from === stepId && arrow.outcome === outcome && arrow.taken > 0);
}

/**
 * A task's workflow as its flowchart draws it: a step left out keeps its place and only its way
 * forward, and an arrow back is drawn while both of its ends remain, or once the task took it.
 */
export function workflowToDraw(view: TaskViewSummary): WorkflowDefinition | undefined {
  const workflow = view.fullWorkflow;
  const skipped = skippedStepIds(view.summary);
  if (workflow === undefined || skipped.length === 0) return workflow;
  const steps = workflow.steps.map((step: WorkflowStep): WorkflowStep => {
    const forward = skipped.includes(step.id) ? wayForward(workflow, step.id) : undefined;
    const outcomes: WorkflowOutcome[] = [];
    for (let i = 0; i < step.outcomes.length; i++) {
      const outcome = step.outcomes[i];
      if (wasTaken(view, step.id, outcome.name)) {
        outcomes.push(outcome);
      } else if (skipped.includes(step.id)) {
        if (outcome === forward) outcomes.push(outcome);
      } else if (!isWorkflowBackArrow(workflow, step.id, outcome)) {
        outcomes.push(outcome);
      } else {
        const to = outcome.to.filter((id: string): boolean => !skipped.includes(id));
        if (to.length > 0) outcomes.push({ name: outcome.name, to, end: outcome.end, limit: outcome.limit });
      }
    }
    return {
      id: step.id, name: step.name, prompt: step.prompt, by: step.by, handIn: step.handIn, outcomes,
      youReview: step.youReview, hint: step.hint, reviewOf: step.reviewOf, tools: step.tools,
    };
  });
  return {
    format: workflow.format, name: workflow.name, description: workflow.description,
    locales: workflow.locales, sendBackLimit: workflow.sendBackLimit, steps,
  };
}

/** The steps that stop when a step left out comes back; none while the task has yet to reach it. */
export function stoppedByBringBack(view: TaskViewSummary, stepId: string): string[] {
  const workflow = view.fullWorkflow;
  const forward = workflow !== undefined ? wayForward(workflow, stepId) : undefined;
  if (workflow === undefined || forward === undefined) return [];
  const seen = new Set<string>();
  const queue: string[] = forward.to.slice();
  for (let i = 0; i < queue.length; i++) {
    const id = queue[i];
    if (id === stepId || seen.has(id)) continue;
    seen.add(id);
    const outcomes = workflowStepById(workflow, id)?.outcomes ?? [];
    for (let j = 0; j < outcomes.length; j++) {
      if (isWorkflowBackArrow(workflow, id, outcomes[j])) continue;
      for (let k = 0; k < outcomes[j].to.length; k++) queue.push(outcomes[j].to[k]);
    }
  }
  return view.summary.steps
    .filter((step: TaskStepSummary): boolean =>
      seen.has(step.id) && step.skipped !== true && isAtWork(step.state))
    .map((step: TaskStepSummary): string => step.id);
}

// MARK: The card of a run

/** `cut` is a step that is not done and will not be: left out, or its workflow ended before it. */
export type StepLook = 'done' | 'run' | 'ask' | 'bad' | 'held' | 'wait' | 'cut';
export type RunFocusLook = 'ask' | 'bad' | 'held' | 'run';

export interface RunFocus {
  look: RunFocusLook;
  /** The steps that stand so, in order; none between two steps. */
  steps: TaskStepSummary[];
  /** The place of the first of them among the steps that are not left out, from 1. */
  at: number;
  total: number;
}

export interface FoldedEnds {
  before: number;
  after: number;
}

/** Up to this many steps every one has its row. */
const ALL_SHOWN: number = 6;

/** What waits for the user comes before what is only at work. */
const FOCUS_ORDER: RunFocusLook[] = ['ask', 'bad', 'held', 'run'];

export function isTaskOver(status: TaskStatus): boolean {
  return status === 'done' || status === 'dropped' || status === 'cancelled';
}

export function stepLook(step: TaskStepSummary, over: boolean): StepLook {
  if (step.skipped === true) return 'cut';
  if (step.state === 'done') return 'done';
  if (over) return 'cut';
  if (step.heldByUser !== undefined) return 'held';
  if (step.state === 'running') return 'run';
  if (step.state === 'needs_you') return 'ask';
  return step.state === 'error' ? 'bad' : 'wait';
}

/** What a running workflow's title tells of. */
export function runFocus(task: TaskSummary): RunFocus {
  const over = isTaskOver(task.status);
  const counted = task.steps.filter((step: TaskStepSummary): boolean => step.skipped !== true);
  const looks = counted.map((step: TaskStepSummary): StepLook => stepLook(step, over));
  const look = FOCUS_ORDER.find((one: RunFocusLook): boolean => looks.includes(one)) ?? 'run';
  const steps = counted.filter((_step: TaskStepSummary, i: number): boolean => looks[i] === look);
  const first = steps.length > 0 ? counted.indexOf(steps[0]) : looks.indexOf('wait');
  return { look, steps, at: first < 0 ? counted.length : first + 1, total: counted.length };
}

/**
 * How many rows a long workflow folds at its start and at its end: all but the last of the steps
 * done so far, and all but the next of the ones not begun.
 */
export function foldedEnds(looks: StepLook[]): FoldedEnds {
  if (looks.length <= ALL_SHOWN) return { before: 0, after: 0 };
  const begun = looks.findIndex((look: StepLook): boolean => look !== 'done' && look !== 'cut');
  const head = begun < 0 ? looks.length : begun;
  const before = looks.slice(0, head).lastIndexOf('done');
  let tail = looks.length;
  while (tail > head && (looks[tail - 1] === 'wait' || looks[tail - 1] === 'cut')) tail--;
  const next = looks.indexOf('wait', tail);
  const after = next < 0 ? 0 : looks.length - next - 1;
  return { before: before > 1 ? before : 0, after: after > 1 ? after : 0 };
}

/** How long a step's latest round took; undefined while it has not ended. */
export function stepTook(step: TaskStepSummary, endedAt: number | undefined = step.endedAt): number | undefined {
  const from = step.roundStartedAt ?? step.startedAt;
  return from === undefined || endedAt === undefined ? undefined : Math.max(0, endedAt - from);
}

/** From the first of these steps' start to the last one's end; undefined when none of them ran. */
export function stepsTook(steps: TaskStepSummary[]): number | undefined {
  let from: number | undefined = undefined;
  let to: number | undefined = undefined;
  for (let i = 0; i < steps.length; i++) {
    const startedAt = steps[i].startedAt;
    const endedAt = steps[i].endedAt;
    if (startedAt !== undefined && (from === undefined || startedAt < from)) from = startedAt;
    if (endedAt !== undefined && (to === undefined || endedAt > to)) to = endedAt;
  }
  return from === undefined || to === undefined ? undefined : Math.max(0, to - from);
}

/** The steps that are done, without those left out. */
export function countDoneSteps(task: TaskSummary): number {
  return task.steps.filter((step: TaskStepSummary): boolean =>
    step.state === 'done' && step.skipped !== true).length;
}

/** The last step a workflow finished, which one ended early names. */
export function lastDoneStep(task: TaskSummary): TaskStepSummary | undefined {
  for (let i = task.steps.length - 1; i >= 0; i--) {
    if (task.steps[i].state === 'done' && task.steps[i].skipped !== true) return task.steps[i];
  }
  return undefined;
}

/**
 * The steps stopped halfway as the user ended the workflow early, which may have changed files:
 * their report never came, so no earlier step's may stand for the result.
 */
export function halfwaySteps(task: TaskSummary): TaskStepSummary[] {
  if (task.endedEarly !== true) return [];
  return task.steps.filter((step: TaskStepSummary): boolean =>
    step.stoppedHalfway === true && step.skipped !== true);
}

/** What the button beside a step that waits for the user does: `page` goes to the task's page. */
export type RunStepPress = 'answer' | 'open' | 'page' | 'retry';

export interface RunStepHelp {
  press: RunStepPress;
  /** It asks something, if only in its session. */
  asks: boolean;
  /** What it asks, in the agent's words. */
  question?: string;
  /**
   * Which question it is, by its round and its words. A step can ask the next one without having
   * been seen at work in between, and an answer belongs to the one it was written for.
   */
  asked?: string;
  need?: TaskNeedSummary;
}

/** What a step asked and still waits for, wherever the computer says it; undefined before it told. */
export function stepQuestion(step: TaskStepSummary, view?: TaskViewSummary): string | undefined {
  if (step.question !== undefined) return step.question;
  const need = latestStepNeed(step.id, view);
  return need !== undefined && need.kind === 'asking' ? need.question : undefined;
}

export function runStepHelp(step: TaskStepSummary, over: boolean, view?: TaskViewSummary): RunStepHelp | undefined {
  const look = stepLook(step, over);
  if (look !== 'ask' && look !== 'bad') return undefined;
  const need = latestStepNeed(step.id, view);
  if (look === 'bad') return { press: 'retry', asks: false, need };
  const question = stepQuestion(step, view);
  if (question !== undefined) {
    const asked = `${step.id}/${need?.roundId ?? step.rounds}/${question}`;
    return { press: step.sessionId !== undefined ? 'answer' : 'page', asks: true, question, asked, need };
  }
  if (need !== undefined && need.kind === 'blocked') return { press: 'retry', asks: false, need };
  // A request is answered in the step's session, and everything else only on the task's page.
  const asks = need !== undefined && need.kind === 'asking';
  return { press: asks && step.sessionId !== undefined ? 'open' : 'page', asks, need };
}

// MARK: What a step is on

export type StepDoingKind = 'plan' | 'tool' | 'starting' | 'running';

export interface StepDoing {
  kind: StepDoingKind;
  toolKind?: ToolKind;
  /** The step of its plan, or what the call works on: a file's name, a command, a search, a tool's own name. */
  text: string;
  /** What a tool known by its own name works on. */
  target?: string;
}

function fileNameOf(path: string): string {
  const parts = path.replace(/[\\/]+$/, '').split(/[\\/]/);
  return parts[parts.length - 1];
}

/** What a running session is on: the step of its plan, else the call it makes. */
export function stepDoing(session: SessionSummary | undefined): StepDoing {
  const planned = session?.plan?.current?.text ?? '';
  if (planned.length > 0) return { kind: 'plan', text: planned };
  const activity = session?.activity;
  if (activity !== undefined) {
    const kind = activity.toolKind;
    const detail = activity.detail ?? '';
    const isFile = kind === 'read' || kind === 'edit' || kind === 'delete' || kind === 'move';
    // An MCP tool's own name says more than the kind it was sorted under.
    if (detail.length > 0 && activity.title.startsWith('mcp__')) {
      return { kind: 'tool', text: activity.title, target: isFile ? fileNameOf(detail) : detail };
    }
    if (detail.length === 0 || kind === 'think' || kind === 'other') {
      return { kind: 'tool', text: activity.title.length > 0 ? activity.title : detail };
    }
    return { kind: 'tool', toolKind: kind, text: isFile ? fileNameOf(detail) : detail };
  }
  return { kind: session?.status === 'starting' ? 'starting' : 'running', text: '' };
}

// MARK: Where a workflow's result shows

export interface WorkflowPlace {
  taskId: string;
  /** The entry that tells how it ended; undefined while there is none. */
  end?: string;
  /** The user wrote between its card and its end, so its result shows where that entry is. */
  below: boolean;
  /** The user wrote after it ended, and may have changed files since. */
  past: boolean;
}

export interface WorkflowPlacement {
  places: WorkflowPlace[];
  /** Ends the thread does not draw, since the card above shows the result. */
  hiddenEnds: string[];
}

function isOwnMessage(entry: ThreadEntry): boolean {
  return (entry.kind === 'user' || entry.kind === 'session_message') && entry.approval !== true &&
    entry.kettu !== true && entry.kettuEvent === undefined && entry.fromSessionId === undefined;
}

export function workflowPlaceOf(placement: WorkflowPlacement, taskId: string): WorkflowPlace | undefined {
  return placement.places.find((place: WorkflowPlace): boolean => place.taskId === taskId);
}

/**
 * Where each started workflow's result shows: in its own card while the user has said nothing since,
 * else at the end, where the conversation has gone on to. `started` tells what a card started: a task,
 * an empty string for nothing, or undefined while it is not read yet.
 */
export function placeWorkflows(
  entries: ThreadEntry[],
  started: (cardId: string) => string | undefined,
): WorkflowPlacement {
  const places: WorkflowPlace[] = [];
  const hiddenEnds: string[] = [];
  // An end waits unseen for the card above it to be read, rather than showing for a moment.
  let unread = false;
  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    if (entry.kind === 'tool' && entry.workflowSuggestionId !== undefined) {
      const taskId = started(entry.workflowSuggestionId);
      if (taskId === undefined) {
        unread = true;
      } else if (taskId.length > 0) {
        const at = places.findIndex((place: WorkflowPlace): boolean => place.taskId === taskId);
        const place: WorkflowPlace = { taskId, below: false, past: false };
        if (at >= 0) places[at] = place;
        else places.push(place);
      }
    } else if (isOwnMessage(entry)) {
      unread = false;
      for (let p = 0; p < places.length; p++) {
        if (places[p].end !== undefined) places[p].past = true;
        else places[p].below = true;
      }
    } else if (entry.kind === 'task_delivery' && entry.taskDelivery !== undefined) {
      const taskId = entry.taskDelivery.taskId;
      let place = places.find((one: WorkflowPlace): boolean => one.taskId === taskId);
      if (place !== undefined) {
        place.end = entry.id;
      } else if (!unread) {
        place = { taskId, end: entry.id, below: true, past: false };
        places.push(place);
      }
      if (place === undefined || !place.below) hiddenEnds.push(entry.id);
    }
  }
  return { places, hiddenEnds };
}

/** The calls that wrote a workflow whose card follows before the user writes again, by entry. */
function draftsOfCards(entries: ThreadEntry[]): Set<string> {
  const ids = new Set<string>();
  let follows = false;
  for (let i = entries.length - 1; i >= 0; i--) {
    const entry = entries[i];
    if (entry.kind === 'user' || entry.kind === 'session_message') follows = false;
    else if (entry.workflowSuggestionId !== undefined) follows = true;
    else if (follows && entry.workflowDraft === true) ids.add(entry.id);
  }
  return ids;
}

/**
 * The entries with each workflow card after what else its round shows, so what the agent says and
 * does stays above it, while it still writes as much as once it ended. The call that wrote the
 * workflow for a card is left out: the card stands for it.
 */
export function workflowCardsLast(entries: ThreadEntry[]): ThreadEntry[] {
  if (!entries.some((entry: ThreadEntry): boolean => entry.workflowSuggestionId !== undefined)) return entries;
  const drafts = draftsOfCards(entries);
  const out: ThreadEntry[] = [];
  let cards: ThreadEntry[] = [];
  const settle = (): void => {
    for (let i = 0; i < cards.length; i++) out.push(cards[i]);
    cards = [];
  };
  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    if (drafts.has(entry.id)) continue;
    if (entry.kind === 'tool' && entry.workflowSuggestionId !== undefined) {
      cards.push(entry);
      continue;
    }
    if (entry.kind === 'user' || entry.kind === 'session_message' || entry.kind === 'turn_end') settle();
    out.push(entry);
  }
  settle();
  return out;
}
