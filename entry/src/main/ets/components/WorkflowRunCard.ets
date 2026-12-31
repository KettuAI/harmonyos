// A started workflow in the conversation it came from, from its start to its result: what each step
// did, does or waits for, and the one thing to press when it waits for the user. The rules it draws
// by are in the kit's WorkflowRun, shared with the computer's own card.

import { curves } from '@kit.ArkUI';
import {
  countDoneSteps,
  foldedEnds,
  halfwaySteps,
  isTaskOver,
  lastDoneStep,
  runFocus,
  runStepHelp,
  startedTaskSteps,
  stepDoing,
  stepLook,
  stepTook,
  stepsTook,
  taskRingStatesKey,
  workflowStepDisplayName,
  workflowStepName,
} from '@kettu/kit';
import type {
  FoldedEnds,
  GitChangedFileItem,
  GitPanelStatus,
  RunFocus,
  RunStepHelp,
  SessionSummary,
  StepLook,
  TaskDeliverable,
  TaskDeliveryEntry,
  TaskNeedSummary,
  TaskStatus,
  TaskStepSummary,
  TaskSummary,
  TaskViewSummary,
  WorkflowDefinition,
} from '@kettu/kit';
import { SYSTEM_FONT_SCALE_KEY } from '../entryability/EntryAbility';
import { AppStore } from '../state/AppStore';
import { HostCallError } from '../state/HostSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { blockedReasonText, stuckReasonText, workflowCopy } from '../theme/WorkflowStrings';
import {
  joinQuotedSteps,
  joinSteps,
  runningFor,
  stepDoingText,
  withStep,
  workflowRunCopy,
} from '../theme/WorkflowRunStrings';
import type { WorkflowRunCopy } from '../theme/WorkflowRunStrings';
import { KettuIcon } from './KettuIcon';
import { TaskDeliverablesList } from './TaskDeliverables';
import { TaskRing } from './TaskRing';
import {
  RUN_BUTTON_FONT,
  RUN_CARD_INSET_VP,
  RUN_ICON_COLUMN_VP,
  RUN_ICON_GAP_VP,
  RUN_TOUCH_VP,
  RunButton,
  RunClock,
  WorkflowRunAnswer,
  WorkflowRunFoldRow,
  WorkflowRunRow,
  runButtonPad,
} from './WorkflowRunParts';
import type { RunButtonLook } from './WorkflowRunParts';

const FOLD_MS: number = 280;
const CHEVRON_VP: number = 32;
const HEAD_END_VP: number = 6;
const SUB_FONT: number = 13.5;
/** A title narrower than this gives its line to the buttons, which then go below it. */
const TITLE_MIN_VP: number = 128;

const FOLD_BEFORE: string = 'fold:before';
const FOLD_AFTER: string = 'fold:after';

type RunActionId = 'stop' | 'go' | 'help' | 'save' | 'changes';

interface RunAction {
  id: RunActionId;
  label: string;
  look: RunButtonLook;
  usable: boolean;
}

interface RunRow {
  key: string;
  step?: TaskStepSummary;
  look: StepLook;
  name: string;
  text: string;
  stateWord: string;
  agentId: string;
  agentName: string;
  since: number;
  took: string;
  buttonLabel: string;
  opens: boolean;
  help?: RunStepHelp;
}

/** A row for a file that is not committed yet, or for several, in words alone. */
interface RunFile {
  words: string;
  name: string;
  insertions: number;
  deletions: number;
}

/** All the card says, worked out once for each change of what it is about. */
interface RunCardModel {
  title: string;
  status: TaskStatus;
  over: boolean;
  /** The result shows further down, so here the card is one line and, opened, its steps. */
  above: boolean;
  statesKey: string;
  sub: string;
  subSince: number;
  /** What a folded card says instead: what is going on. */
  brief: string;
  rows: RunRow[];
  /** The step that waits first, for the buttons in the title. */
  first?: RunRow;
  says: string;
  deliverables: TaskDeliverable[];
  /** The files that are not committed: the first by name, or all as a count. */
  files: RunFile[];
  canSeeChanges: boolean;
  canSave: boolean;
  saved: boolean;
}

const EMPTY_ROW: RunRow = {
  key: '', look: 'wait', name: '', text: '', stateWord: '', agentId: '', agentName: '', since: 0, took: '',
  buttonLabel: '', opens: false,
};

/** As many files as the card names. */
const SHOWN_FILES: number = 3;

function counted(count: number, one: string, many: string): string {
  return (count === 1 ? one : many).replace('{count}', String(count));
}

function runFile(file: GitChangedFileItem): RunFile {
  const cut = file.path.lastIndexOf('/') + 1;
  return {
    words: file.path.substring(0, cut), name: file.path.substring(cut),
    insertions: file.insertions, deletions: file.deletions,
  };
}

@Component
export struct WorkflowRunCard {
  @ObjectLink @Watch('onStoreChanged') store: AppStore;
  @Prop hostId: string = '';
  @Prop taskId: string = '';
  /** The workflow's own name, for a task the computer no longer lists. */
  @Prop fallbackTitle: string = '';
  @Prop workflow: WorkflowDefinition | undefined = undefined;
  /** The agent wrote the workflow, so the user can keep it. */
  @Prop written: boolean = false;
  /** The card at the end of a conversation that went on: the result alone. */
  @Prop result: boolean = false;
  /** The entry that tells how it ended; empty while there is none. */
  @Prop endEntryId: string = '';
  @Prop below: boolean = false;
  @Prop past: boolean = false;
  @Prop folder: string = '';
  @Prop @Watch('readChanges') online: boolean = true;
  @Prop stopping: boolean = false;
  @Prop anchorId: string = '';
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @StorageProp(SYSTEM_FONT_SCALE_KEY) systemFontScale: number = 1;
  /** The question whose field is open, and the last one answered: the next question is neither. */
  @State private answering: string = '';
  @State private answered: string = '';
  @State private stepsShown: boolean = false;
  @State private beforeShown: boolean = false;
  @State private afterShown: boolean = false;
  @State private busy: boolean = false;
  @State private cardWidth: number = 0;
  /** What is not committed in its folder; undefined until it is read, and where it cannot be. */
  @State private changed: GitChangedFileItem[] | undefined = undefined;
  private changedOf: string = '';
  private modelInputs: Array<Object | undefined> = [];
  private modelWords: string = '';
  private model: RunCardModel | undefined = undefined;
  onOpenTask?: (hostId: string, taskId: string, stepId?: string) => void;
  onOpenSession: (fullSessionId: string) => void = () => {};
  onStopWorkflow?: (task: TaskSummary, view: TaskViewSummary | undefined) => void;
  onViewChanges?: (task: TaskSummary) => void;
  onOpenDocument?: (hostId: string, artifactId: string, version: number, title: string) => void;
  onOpenLink?: (url: string) => void;
  onOpenFile?: (path: string) => void;
  onFieldFocus: (fieldId: string) => void = () => {};
  onFieldBlur: (fieldId: string) => void = () => {};
  onResized: (bottomBefore: number, grew: number) => void = () => {};

  aboutToAppear(): void {
    this.readChanges();
  }

  // MARK: What it is about

  private task(): TaskSummary | undefined {
    const tasks = this.store.tasks;
    for (let i = 0; i < tasks.length; i++) {
      if (tasks[i].id === this.taskId && tasks[i].hostId === this.hostId) return tasks[i];
    }
    return this.store.taskViewFor(this.hostId, this.taskId)?.summary;
  }

  private endEntry(): TaskDeliveryEntry | undefined {
    if (this.endEntryId.length === 0) return undefined;
    const entries = this.store.activeThread.entries;
    for (let i = entries.length - 1; i >= 0; i--) {
      if (entries[i].id === this.endEntryId) return entries[i].taskDelivery;
    }
    return undefined;
  }

  private fullSessionId(sessionId: string | undefined): string {
    if (sessionId === undefined || sessionId.length === 0) return '';
    return sessionId.includes('/') ? sessionId : `${this.hostId}/${sessionId}`;
  }

  private sessionOf(step: TaskStepSummary): SessionSummary | undefined {
    const id = this.fullSessionId(step.sessionId);
    return id.length > 0 ? this.store.findSession(id) : undefined;
  }

  private changesFolder(task: TaskSummary | undefined): string {
    const own = task?.worktreePath ?? '';
    return own.length > 0 ? own : this.folder;
  }

  private gitStatus(task: TaskSummary | undefined): GitPanelStatus | undefined {
    return this.store.gitStatusFor(this.hostId, this.changesFolder(task));
  }

  /** Files in a folder the user went on working in may be from later work. */
  private tellsFiles(task: TaskSummary | undefined): boolean {
    return (task?.worktreePath ?? '').length > 0 || !this.past;
  }

  /**
   * Reads which files are not committed once the result shows, and again when their count changes. A
   * read the connection cut off is made again once it is back; what the computer refuses stays so.
   */
  private readChanges(): void {
    if (!this.isOpen() || this.stepsOnly() || !this.online) return;
    const task = this.task();
    const folder = this.changesFolder(task);
    if (folder.length === 0 || !this.tellsFiles(task)) return;
    const asked = `${folder}\n${this.gitStatus(task)?.changeCount ?? ''}`;
    if (asked === this.changedOf) return;
    this.changedOf = asked;
    this.store.gitChangesDetailed(this.hostId, folder).then((files: GitChangedFileItem[]): void => {
      if (asked === this.changedOf) this.changed = files;
    }, (error: Error): void => {
      if (asked !== this.changedOf) return;
      this.changed = undefined;
      if (!(error instanceof HostCallError)) this.changedOf = '';
    });
  }

  private nameOf(step: TaskStepSummary, view: TaskViewSummary | undefined): string {
    const locale = this.lang === 'zh-CN' ? 'zh-CN' : 'en';
    if (view === undefined && this.workflow !== undefined) {
      return workflowStepDisplayName(this.workflow, step.id, locale);
    }
    return workflowStepName(view, step, locale);
  }

  onStoreChanged(): void {
    this.readChanges();
    // The step's question went away: the same words later on are a new one.
    if (this.answered.length === 0 && this.answering.length === 0) return;
    const asked = this.card().rows.map((row: RunRow): string => row.help?.asked ?? '');
    if (this.answered.length > 0 && !asked.includes(this.answered)) this.answered = '';
    if (this.answering.length > 0 && !asked.includes(this.answering)) this.answering = '';
  }

  // MARK: What it says

  private card(): RunCardModel {
    const task = this.task();
    const view = this.store.taskViewFor(this.hostId, this.taskId);
    const entry = this.endEntry();
    const inputs: Array<Object | undefined> = [task, view, entry, this.workflow, this.gitStatus(task),
      this.changed, this.store.workflows];
    const steps = task?.steps ?? [];
    for (let i = 0; i < steps.length; i++) {
      if (steps[i].state === 'running' || steps[i].heldByUser !== undefined) inputs.push(this.sessionOf(steps[i]));
    }
    const words = `${this.lang}|${this.result}|${this.below}|${this.past}|${this.written}|${this.fallbackTitle}`;
    if (this.model !== undefined && words === this.modelWords && inputs.length === this.modelInputs.length &&
      inputs.every((input: Object | undefined, i: number): boolean => input === this.modelInputs[i])) {
      return this.model;
    }
    this.modelInputs = inputs;
    this.modelWords = words;
    this.model = this.makeModel(task, view, entry);
    return this.model;
  }

  private makeModel(
    task: TaskSummary | undefined,
    view: TaskViewSummary | undefined,
    entry: TaskDeliveryEntry | undefined,
  ): RunCardModel {
    const c = workflowRunCopy(this.lang);
    const status: TaskStatus = entry?.status ?? task?.status ?? 'running';
    const over = isTaskOver(status);
    const rows = (task?.steps ?? []).map((step: TaskStepSummary): RunRow => this.makeRow(step, over, view));
    const focus: RunFocus | undefined = task !== undefined && !over ? runFocus(task) : undefined;
    const first = focus !== undefined && focus.steps.length > 0
      ? rows.find((row: RunRow): boolean => row.key === focus.steps[0].id) : undefined;
    const runs = focus !== undefined && focus.look === 'run';
    const sub = focus !== undefined ? this.runningLine(focus, c) : this.endedLine(status, task, entry, view, c);
    const taskTitle = task?.title ?? '';
    const entryTitle = entry?.title ?? '';
    const title = taskTitle.length > 0 ? taskTitle : (entryTitle.length > 0 ? entryTitle : this.fallbackTitle);
    const git = this.gitStatus(task);
    const ownFolder = (task?.worktreePath ?? '').length > 0;
    const tells = this.tellsFiles(task);
    const changed = tells ? this.changed : undefined;
    const deliverables = entry?.deliverables ?? [];
    const named = (changed ?? []).filter((file: GitChangedFileItem): boolean =>
      !deliverables.some((item: TaskDeliverable): boolean =>
        item.kind === 'file' && item.path !== undefined && `/${item.path}`.endsWith(`/${file.path}`)));
    // Files that are only counted say themselves that they are not committed.
    const count = tells && changed === undefined && git !== undefined && git.hasRepo ? git.changeCount : 0;
    const files = named.slice(0, SHOWN_FILES).map((file: GitChangedFileItem): RunFile => runFile(file));
    if (named.length > SHOWN_FILES) {
      const words = c.moreFiles.replace('{count}', String(named.length - SHOWN_FILES));
      files.push({ words, name: '', insertions: 0, deletions: 0 });
    } else if (count > 0) {
      const lines = git?.changes;
      files.push({
        words: counted(count, c.uncommittedOne, c.uncommittedMany), name: '',
        insertions: lines?.insertions ?? 0, deletions: lines?.deletions ?? 0,
      });
    }
    const clean = this.changed !== undefined ? this.changed.length === 0
      : git !== undefined && git.hasRepo && git.changeCount === 0;
    const says = this.resultText(status, task, entry, view, (changed ?? []).length > 0, c);
    const hash = view?.workflowHash ?? '';
    return {
      title,
      status,
      over,
      above: over && !this.result && this.below,
      statesKey: taskRingStatesKey(task),
      sub,
      subSince: runs && task !== undefined ? this.store.onPhoneClock(this.hostId, task.createdAt) : 0,
      brief: focus !== undefined && first !== undefined ? this.briefLine(focus, first, rows, c) : sub,
      rows,
      first,
      says,
      deliverables,
      files,
      canSeeChanges: task !== undefined && startedTaskSteps(task).length > 0 && !(status === 'done' && clean) &&
        (ownFolder || git === undefined || git.hasRepo),
      canSave: this.written && status === 'done' && task !== undefined,
      saved: hash.length > 0 && this.store.workflowsForHost(this.hostId).some((one): boolean => one.hash === hash),
    };
  }

  private runningLine(focus: RunFocus, c: WorkflowRunCopy): string {
    const at = String(focus.at);
    if (focus.look === 'ask') return c.askAt.replace('{at}', at);
    if (focus.look === 'bad') return c.badAt.replace('{at}', at);
    if (focus.look === 'held') return c.heldAt.replace('{at}', at);
    return c.at.replace('{at}', at).replace('{total}', String(focus.total));
  }

  private endedLine(
    status: TaskStatus,
    task: TaskSummary | undefined,
    entry: TaskDeliveryEntry | undefined,
    view: TaskViewSummary | undefined,
    c: WorkflowRunCopy,
  ): string {
    if (status === 'running') return '';
    const count = task !== undefined ? countDoneSteps(task) : (entry?.steps ?? 0);
    if (status === 'cancelled') return count > 0 ? counted(count, c.stoppedOne, c.stoppedMany) : c.stopped;
    let took = entry?.durationMs ?? 0;
    if (took <= 0 && task?.endedAt !== undefined) took = Math.max(0, task.endedAt - task.createdAt);
    const time = took > 0 ? ` · ${runningFor(took, this.lang)}` : '';
    if (status === 'dropped') return `${c.dropped}${time}`;
    const last = task?.endedEarly === true ? lastDoneStep(task) : undefined;
    if (last !== undefined) return `${withStep(c.doneEarly, this.nameOf(last, view))}${time}`;
    return `${counted(count, c.doneOne, c.doneMany)}${time}`;
  }

  private briefLine(focus: RunFocus, first: RunRow, rows: RunRow[], c: WorkflowRunCopy): string {
    if (focus.look === 'ask') {
      return first.help?.question !== undefined
        ? withStep(c.asks, first.name).replace('{question}', (): string => first.text)
        : c.askAt.replace('{at}', String(focus.at));
    }
    if (focus.look === 'held') return withStep(c.heldIn, first.name);
    if (focus.steps.length > 1 && focus.look === 'run') {
      const names = focus.steps.map((step: TaskStepSummary): string =>
        rows.find((row: RunRow): boolean => row.key === step.id)?.name ?? step.name);
      return c.doingSeveral.replace('{steps}', (): string => joinSteps(names, this.lang));
    }
    return withStep(c.doing, first.name).replace('{text}', (): string => first.text);
  }

  /** What came of it. A step cut off halfway never lets an earlier one's report stand for the result. */
  private resultText(
    status: TaskStatus,
    task: TaskSummary | undefined,
    entry: TaskDeliveryEntry | undefined,
    view: TaskViewSummary | undefined,
    uncommitted: boolean,
    c: WorkflowRunCopy,
  ): string {
    if (status === 'running') return '';
    if (status === 'cancelled') return uncommitted ? c.keptUncommitted : c.kept;
    const halfway = task !== undefined ? halfwaySteps(task) : [];
    if (halfway.length > 0) {
      const text = halfway.length === 1
        ? (uncommitted ? c.halfwayUncommittedOne : c.halfwayOne)
        : (uncommitted ? c.halfwayUncommittedMany : c.halfwayMany);
      return withStep(text, joinQuotedSteps(
        halfway.map((step: TaskStepSummary): string => this.nameOf(step, view)), this.lang));
    }
    return (task?.result ?? entry?.result ?? '').trim();
  }

  private makeRow(step: TaskStepSummary, over: boolean, view: TaskViewSummary | undefined): RunRow {
    const c = workflowRunCopy(this.lang);
    const look = stepLook(step, over);
    const row: RunRow = {
      key: step.id, step, look, name: this.nameOf(step, view), text: '', stateWord: '', agentId: '', agentName: '',
      since: 0, took: '', buttonLabel: '', opens: look !== 'wait',
    };
    let took: number | undefined = undefined;
    if (look === 'done') {
      row.text = step.did ?? '';
      row.stateWord = c.stateDone;
      took = stepTook(step);
    } else if (look === 'run') {
      row.text = stepDoingText(stepDoing(this.sessionOf(step)), this.lang);
      row.stateWord = c.stateRunning;
      const from = step.roundStartedAt ?? step.startedAt;
      row.since = from !== undefined ? this.store.onPhoneClock(this.hostId, from) : 0;
    } else if (look === 'held') {
      row.text = step.heldByUser === 'talking' ? c.talkingNote : c.youStopped;
      row.stateWord = c.stateStopped;
      // A held step has not ended; its session tells when it stopped working.
      const stoppedAt = this.sessionOf(step)?.lastTurn?.endedAt;
      took = stoppedAt !== undefined ? stepTook(step, stoppedAt) : undefined;
    } else if (look === 'ask' || look === 'bad') {
      row.help = runStepHelp(step, over, view);
      row.text = row.help !== undefined ? this.helpText(row.help) : '';
      row.stateWord = look === 'ask' ? c.stateNeedsYou : c.stateFailed;
      row.buttonLabel = this.helpLabel(row.help);
    } else if (look === 'cut') {
      row.text = step.skipped === true ? c.leftOutNote : (step.stoppedHalfway === true ? c.unfinished : c.notRun);
      row.stateWord = row.text;
      row.opens = (step.sessionId ?? '').length > 0;
    } else {
      row.stateWord = c.stateWaiting;
    }
    const worked = look === 'cut' ? step.skipped !== true && step.stoppedHalfway === true : look !== 'wait';
    if (worked && step.agentId !== undefined && step.agentId.length > 0) {
      row.agentId = step.agentId;
      row.agentName = this.store.agentDisplayName(this.hostId, step.agentId);
      row.took = took !== undefined ? runningFor(took, this.lang) : '';
    }
    return row;
  }

  private helpText(help: RunStepHelp): string {
    const c = workflowRunCopy(this.lang);
    if (help.question !== undefined) return help.question;
    const need: TaskNeedSummary | undefined = help.need;
    if (need === undefined) return help.press === 'retry' ? c.stuck : c.asksInSession;
    switch (need.kind) {
      case 'review': return c.yourReview;
      case 'person': return c.yourTurn;
      case 'blocked': return need.blockedReason !== undefined ? blockedReasonText(need.blockedReason, this.lang) : c.stuck;
      case 'stuck': return stuckReasonText(need.stuckReason, need.detail, this.lang);
      case 'end_merge': return need.error ?? c.stuck;
      default: return c.asksInSession;
    }
  }

  private helpLabel(help: RunStepHelp | undefined): string {
    if (help === undefined) return '';
    const c = workflowRunCopy(this.lang);
    if (help.press === 'retry') return workflowCopy(this.lang).retry;
    return help.asks ? c.answer : c.openThis;
  }

  // MARK: What is shown of it

  private foldKey(): string {
    const base = `${this.hostId}/${this.taskId}`;
    if (this.result) return `${base}:below`;
    return this.card().above ? `${base}:above` : base;
  }

  /** Only the user's own choice opens or folds it, but for one whose result moved further down. */
  private isOpen(): boolean {
    return this.store.workflowCardOpen(this.foldKey()) ?? !this.card().above;
  }

  private animated(change: () => void): void {
    this.getUIContext().animateTo({
      duration: this.store.reduceMotion ? 0 : FOLD_MS,
      curve: curves.cubicBezierCurve(0.2, 0.8, 0.2, 1),
    }, change);
  }

  private toggleFold(): void {
    const next = !this.isOpen();
    this.animated((): void => {
      if (!next) this.answering = '';
      this.store.setWorkflowCardOpen(this.foldKey(), next);
    });
    this.readChanges();
  }

  /** Running, or its result is elsewhere: the steps are all there is below the title. */
  private stepsOnly(): boolean {
    const model = this.card();
    return !model.over || (model.above && this.endEntryId.length > 0);
  }

  private showsSteps(): boolean {
    return this.card().rows.length > 0 && (this.stepsOnly() || this.stepsShown);
  }

  private ends(): FoldedEnds {
    const model = this.card();
    return model.over ? { before: 0, after: 0 } : foldedEnds(model.rows.map((row: RunRow): StepLook => row.look));
  }

  /** The keys of the rows in order, with the line of a folded part before the rows it holds. */
  private rowKeys(): string[] {
    const rows = this.card().rows;
    const ends = this.ends();
    const keys: string[] = [];
    for (let i = 0; i < rows.length; i++) {
      if (i === 0 && ends.before > 0) keys.push(FOLD_BEFORE);
      if (ends.after > 0 && i === rows.length - ends.after) keys.push(FOLD_AFTER);
      if (i < ends.before && !this.beforeShown) continue;
      if (i >= rows.length - ends.after && !this.afterShown) continue;
      keys.push(rows[i].key);
    }
    return keys;
  }

  private rowOf(key: string): RunRow {
    return this.card().rows.find((row: RunRow): boolean => row.key === key) ?? EMPTY_ROW;
  }

  private foldLabel(key: string): string {
    const c = workflowRunCopy(this.lang);
    const rows = this.card().rows;
    const ends = this.ends();
    const folded = key === FOLD_BEFORE ? rows.slice(0, ends.before) : rows.slice(rows.length - ends.after);
    const count = folded.filter((row: RunRow): boolean => row.step?.skipped !== true).length;
    return key === FOLD_BEFORE
      ? counted(count, c.foldedDoneOne, c.foldedDoneMany)
      : counted(count, c.foldedNextOne, c.foldedNextMany);
  }

  private foldTook(key: string): string {
    if (key !== FOLD_BEFORE) return '';
    const steps = (this.task()?.steps ?? []).slice(0, this.ends().before);
    const took = stepsTook(steps);
    return took !== undefined ? runningFor(took, this.lang) : '';
  }

  /** The button of a question is gone while its field is open, and once it is answered. */
  private buttonOf(row: RunRow): string {
    const asked = row.help?.asked;
    if (row.help?.press === 'answer' && asked !== undefined && (asked === this.answering || asked === this.answered)) return '';
    return row.buttonLabel;
  }

  private isAnswering(key: string): boolean {
    const asked = this.rowOf(key).help?.asked;
    return asked !== undefined && asked === this.answering;
  }

  private headActions(): RunAction[] {
    const model = this.card();
    const out: RunAction[] = [];
    if (model.over || this.task() === undefined) return out;
    const c = workflowCopy(this.lang);
    const usable = this.online && !this.busy && !this.stopping;
    if (this.onStopWorkflow !== undefined) out.push({ id: 'stop', label: c.cancelTask, look: 'quiet', usable });
    const first = model.first;
    if (first === undefined) return out;
    if (first.look === 'held') out.push({ id: 'go', label: c.holdKeepGoing, look: 'primary', usable });
    const help = this.buttonOf(first);
    if (!this.isOpen() && help.length > 0) out.push({ id: 'help', label: help, look: 'primary', usable });
    return out;
  }

  private footActions(): RunAction[] {
    const model = this.card();
    const c = workflowRunCopy(this.lang);
    const out: RunAction[] = [];
    if (model.canSave) {
      out.push({
        id: 'save', label: model.saved ? c.savedAsMine : c.saveAsMine, look: 'quiet',
        usable: this.online && !this.busy && !model.saved,
      });
    }
    if (model.canSeeChanges && this.onViewChanges !== undefined) {
      out.push({ id: 'changes', label: c.viewChanges, look: 'line', usable: true });
    }
    return out;
  }

  private actionKey(action: RunAction): string {
    return `${action.id}:${action.label}:${action.usable ? 1 : 0}`;
  }

  private widthOf(text: string, size: number, weight: FontWeight | number): number {
    const ui = this.getUIContext();
    const measured = ui.getMeasureUtils().measureTextSize({
      textContent: text, fontSize: scaledFont(size, this.textSizeIndex), fontWeight: weight, maxLines: 1,
    });
    return Math.ceil(ui.px2vp(Number(measured.width)));
  }

  private linesOf(text: string, size: number, room: number): number {
    const measure = this.getUIContext().getMeasureUtils();
    const fontSize = scaledFont(size, this.textSizeIndex);
    const all = measure.measureTextSize({ textContent: text, fontSize, constraintWidth: room });
    const one = measure.measureTextSize({ textContent: text, fontSize, maxLines: 1 });
    return Math.round(Number(all.height) / Math.max(1, Number(one.height)));
  }

  private widthOfActions(actions: RunAction[]): number {
    let width = 0;
    for (let i = 0; i < actions.length; i++) {
      width += Math.max(RUN_TOUCH_VP, this.widthOf(actions[i].label, RUN_BUTTON_FONT, FontWeight.Medium) + 2 * runButtonPad(actions[i].look));
    }
    return width;
  }

  /** The width the title has beside these buttons. */
  private titleRoom(actions: RunAction[]): number {
    return this.cardWidth - RUN_CARD_INSET_VP - RUN_ICON_COLUMN_VP - RUN_ICON_GAP_VP - CHEVRON_VP - HEAD_END_VP -
      this.widthOfActions(actions);
  }

  /** Whether the buttons leave the title enough of its line; the system's text size counts too. */
  private headFits(): boolean {
    const actions = this.headActions();
    if (actions.length === 0) return true;
    if (this.cardWidth <= 0 || this.systemFontScale <= 0) return true;
    const room = this.titleRoom(actions);
    if (room < Math.min(TITLE_MIN_VP, this.widthOf(this.card().title, 16, 600))) return false;
    // The line below the title is never cut while the card is open; a time takes the second one.
    return !this.isOpen() || this.linesOf(this.card().sub, SUB_FONT, room) <= (this.card().subSince > 0 ? 1 : 2);
  }

  private footFits(): boolean {
    const actions = this.footActions();
    if (actions.length === 0 || this.cardWidth <= 0 || this.systemFontScale <= 0) return true;
    const more = this.widthOf(this.moreLabel(), RUN_BUTTON_FONT, FontWeight.Normal) + RUN_ICON_COLUMN_VP + 8;
    return more + this.widthOfActions(actions) + 2 * RUN_CARD_INSET_VP + 8 <= this.cardWidth;
  }

  private moreLabel(): string {
    return this.card().rows.length > 0 ? workflowRunCopy(this.lang).seeSteps : workflowCopy(this.lang).deliveryOpenTask;
  }

  private spokenTitle(): string {
    const c = workflowRunCopy(this.lang);
    const open = this.isOpen();
    const model = this.card();
    const parts = [model.title, open ? model.sub : model.brief, open ? c.expanded : c.collapsed];
    return parts.filter((part: string): boolean => part.length > 0).join(this.lang === 'zh-CN' ? '，' : ', ');
  }

  // MARK: What a tap does

  private openRow(row: RunRow): void {
    const id = this.fullSessionId(row.step?.sessionId);
    if (id.length > 0) this.onOpenSession(id);
    else this.openTask();
  }

  private openTask(stepId?: string): void {
    if (this.onOpenTask !== undefined) this.onOpenTask(this.hostId, this.taskId, stepId);
  }

  private pressRow(row: RunRow): void {
    const help = row.help;
    if (help === undefined) return;
    if (help.press === 'retry') {
      this.letGoOn(row);
    } else if (help.press === 'page') {
      this.openTask(row.key);
    } else if (help.press === 'open' || help.asked === undefined) {
      this.openRow(row);
    } else {
      const asked = help.asked;
      this.animated((): void => {
        if (!this.isOpen()) this.store.setWorkflowCardOpen(this.foldKey(), true);
        this.answering = asked;
      });
    }
  }

  private letGoOn(row: RunRow): void {
    void this.ask((): Promise<Object> => this.store.retryTaskStep(this.hostId, this.taskId, row.key));
  }

  private async ask(work: () => Promise<Object>): Promise<boolean> {
    if (this.busy) return false;
    this.busy = true;
    try {
      await work();
      return true;
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert', 4.5);
      return false;
    } finally {
      this.busy = false;
    }
  }

  private async sendAnswer(row: RunRow, text: string): Promise<boolean> {
    const sessionId = row.step?.sessionId;
    const asked = row.help?.asked ?? '';
    if (sessionId === undefined || asked.length === 0) return false;
    const sent = await this.ask(async (): Promise<Object> => {
      await this.store.answerStepSession(this.hostId, sessionId, text);
      return text;
    });
    if (sent) {
      this.animated((): void => {
        this.answered = asked;
        if (this.answering === asked) this.answering = '';
      });
    }
    return sent;
  }

  private runAction(id: RunActionId): void {
    const task = this.task();
    const first = this.card().first;
    if (id === 'help') {
      if (first !== undefined) this.pressRow(first);
    } else if (id === 'go') {
      if (first !== undefined) this.letGoOn(first);
    } else if (task !== undefined) {
      if (id === 'stop' && this.onStopWorkflow !== undefined) {
        this.onStopWorkflow(task, this.store.taskViewFor(this.hostId, this.taskId));
      } else if (id === 'changes' && this.onViewChanges !== undefined) {
        this.onViewChanges(task);
      } else if (id === 'save') {
        void this.ask((): Promise<Object> => this.store.saveTaskWorkflow(this.hostId, this.taskId));
      }
    }
  }

  // MARK: Layout

  @Builder
  private ActionButtons(foot: boolean) {
    ForEach(foot ? this.footActions() : this.headActions(), (action: RunAction) => {
      RunButton({
        label: action.label,
        look: action.look,
        usable: action.usable,
        palette: this.palette,
        textSizeIndex: this.textSizeIndex,
        onPress: (): void => this.runAction(action.id),
      });
    }, (action: RunAction): string => this.actionKey(action));
  }

  @Builder
  private Actions(foot: boolean) {
    Row() {
      this.ActionButtons(foot);
    }
    .alignItems(VerticalAlign.Center);
  }

  /** The buttons below what they belong to, on as many lines as large text needs. */
  @Builder
  private ActionLines(foot: boolean) {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, alignItems: ItemAlign.Center }) {
      this.ActionButtons(foot);
    }
    .width('100%');
  }

  @Builder
  private Lead() {
    if (this.card().status === 'running') {
      TaskRing({
        statesKey: this.card().statesKey,
        ended: false,
        ringSize: 17,
        strokeWidth: 2.4,
        okColor: this.palette.ok,
        foxColor: this.palette.fox,
        amberColor: this.palette.limitWarn,
        dangerColor: this.palette.dangerStrong,
        trackColor: this.palette.ringTrack,
        offColor: this.palette.lineSubtle,
        reduceMotion: this.store.reduceMotion,
      });
    } else {
      KettuIcon({
        icon: this.card().status === 'done' ? 'check-circle' : (this.card().status === 'cancelled' ? 'stop-circle' : 'minus-circle'),
        iconSize: 17,
        tint: this.card().status === 'done' ? this.palette.ok : this.palette.ink3,
      });
    }
  }

  @Builder
  private Head() {
    Column() {
      Row() {
        Row({ space: RUN_ICON_GAP_VP }) {
          Column() {
            this.Lead();
          }
          .width(RUN_ICON_COLUMN_VP)
          .height(scaledFont(22, this.textSizeIndex))
          .justifyContent(FlexAlign.Center);

          Column({ space: 1 }) {
            Text(this.card().title)
              .fontSize(scaledFont(16, this.textSizeIndex))
              .lineHeight(scaledFont(22, this.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink)
              .maxLines(this.isOpen() ? 2 : 1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            RunClock({
              words: this.isOpen() ? this.card().sub : this.card().brief,
              since: this.isOpen() ? this.card().subSince : 0,
              fontPx: scaledFont(SUB_FONT, this.textSizeIndex),
              color: this.isOpen() ? this.palette.ink3 : this.palette.ink2,
              lang: this.lang,
              lines: 2,
              room: this.cardWidth > 0 ? Math.max(1, this.titleRoom(this.headFits() ? this.headActions() : [])) : 0,
            });
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);
        }
        .layoutWeight(1)
        .constraintSize({ minHeight: RUN_TOUCH_VP })
        .padding({ top: 11, bottom: 10 })
        .alignItems(VerticalAlign.Top)
        .accessibilityGroup(true)
        .accessibilityText(this.spokenTitle())
        .onClick((): void => this.toggleFold());

        if (this.headFits()) {
          this.Actions(false);
        }

        Column() {
          KettuIcon({ icon: this.isOpen() ? 'chevron-up' : 'chevron-down', iconSize: 15, tint: this.palette.ink3 });
        }
        .width(CHEVRON_VP)
        .constraintSize({ minHeight: RUN_TOUCH_VP })
        .justifyContent(FlexAlign.Center)
        .accessibilityLevel('no')
        .onClick((): void => this.toggleFold());
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (!this.headFits()) {
        Column() {
          this.ActionLines(false);
        }
        .width('100%')
        .padding({ right: 8, bottom: 4 });
      }
    }
    .width('100%')
    .padding({ left: RUN_CARD_INSET_VP, right: HEAD_END_VP });
  }

  @Builder
  private Rule() {
    Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: RUN_CARD_INSET_VP, right: RUN_CARD_INSET_VP });
  }

  @Builder
  private Steps() {
    Column() {
      this.Rule();
      Column() {
        ForEach(this.rowKeys(), (key: string) => {
          if (key === FOLD_BEFORE || key === FOLD_AFTER) {
            WorkflowRunFoldRow({
              label: this.foldLabel(key),
              took: this.foldTook(key),
              open: key === FOLD_BEFORE ? this.beforeShown : this.afterShown,
              palette: this.palette,
              lang: this.lang,
              textSizeIndex: this.textSizeIndex,
              onToggle: (): void => this.animated((): void => {
                if (key === FOLD_BEFORE) this.beforeShown = !this.beforeShown;
                else this.afterShown = !this.afterShown;
              }),
            });
          } else {
            Column() {
              WorkflowRunRow({
                look: this.rowOf(key).look,
                name: this.rowOf(key).name,
                text: this.rowOf(key).text,
                stateWord: this.rowOf(key).stateWord,
                agentId: this.rowOf(key).agentId,
                agentName: this.rowOf(key).agentName,
                since: this.rowOf(key).since,
                took: this.rowOf(key).took,
                buttonLabel: this.buttonOf(this.rowOf(key)),
                buttonUsable: this.online && !this.busy,
                opens: this.rowOf(key).opens,
                palette: this.palette,
                lang: this.lang,
                textSizeIndex: this.textSizeIndex,
                isDark: this.isDark,
                reduceMotion: this.store.reduceMotion,
                onOpen: (): void => this.openRow(this.rowOf(key)),
                onPress: (): void => this.pressRow(this.rowOf(key)),
              });
              if (this.isAnswering(key)) {
                WorkflowRunAnswer({
                  asked: this.answering,
                  stepName: this.rowOf(key).name,
                  fieldId: `${this.anchorId}:answer:${key}`,
                  usable: this.online && !this.busy,
                  palette: this.palette,
                  lang: this.lang,
                  textSizeIndex: this.textSizeIndex,
                  onSend: (text: string): Promise<boolean> => this.sendAnswer(this.rowOf(key), text),
                  onCancel: (): void => this.animated((): void => { this.answering = ''; }),
                  onFieldFocus: this.onFieldFocus,
                  onFieldBlur: this.onFieldBlur,
                })
                  .transition(TransitionEffect.OPACITY);
              }
            }
            .width('100%');
          }
        }, (key: string): string => key);
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 5, bottom: 5 });
    }
    .width('100%')
    .transition(TransitionEffect.OPACITY);
  }

  @Builder
  private FileRow(file: RunFile) {
    Row({ space: 9 }) {
      KettuIcon({ icon: 'file', iconSize: 16, tint: this.palette.ink3 });
      Row() {
        if (file.words.length > 0) {
          Text(file.words)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .ellipsisMode(EllipsisMode.START)
            .flexShrink(1);
        }
        if (file.name.length > 0) {
          Text(file.name)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .ellipsisMode(EllipsisMode.CENTER)
            .constraintSize({ maxWidth: '80%' });
        }
      }
      .layoutWeight(1);
      if (file.insertions > 0 || file.deletions > 0) {
        Text(`+${file.insertions}`)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.added);
        Text(`−${file.deletions}`)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.removed);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: RUN_TOUCH_VP })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .onClick((): void => this.runAction('changes'));
  }

  @Builder
  private Result() {
    if (this.card().says.length > 0 || this.card().deliverables.length > 0 || this.card().files.length > 0) {
      this.Rule();
      Column({ space: 8 }) {
        if (this.card().says.length > 0) {
          Text(this.card().says)
            .fontSize(scaledFont(15, this.textSizeIndex))
            .lineHeight(scaledFont(22, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .copyOption(CopyOptions.LocalDevice)
            .width('100%');
        }
        if (this.card().deliverables.length > 0) {
          TaskDeliverablesList({
            deliverables: this.card().deliverables,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
            onOpenDocument: (artifactId: string, version: number, title: string): void => {
              if (this.onOpenDocument !== undefined) this.onOpenDocument(this.hostId, artifactId, version, title);
            },
            onOpenLink: this.onOpenLink,
            onOpenFile: this.onOpenFile,
          });
        }
        if (this.card().files.length > 0) {
          Column() {
            ForEach(this.card().files, (file: RunFile) => {
              this.FileRow(file);
            }, (file: RunFile): string => `${file.words}${file.name}|${file.insertions}|${file.deletions}`);
          }
          .width('100%');
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({
        left: RUN_CARD_INSET_VP, right: RUN_CARD_INSET_VP, top: 12,
        bottom: this.card().files.length > 0 ? 2 : 12,
      });
    }
  }

  @Builder
  private Foot() {
    this.Rule();
    Column() {
      Row() {
        Row({ space: 9 }) {
          KettuIcon({
            icon: this.stepsShown && this.card().rows.length > 0 ? 'chevron-down' : 'chevron-right',
            iconSize: 13,
            tint: this.palette.ink3,
          });
          Text(this.moreLabel())
            .fontSize(scaledFont(RUN_BUTTON_FONT, this.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .constraintSize({ minHeight: RUN_TOUCH_VP })
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText(this.moreLabel())
        .onClick((): void => {
          if (this.card().rows.length === 0) this.openTask();
          else this.animated((): void => { this.stepsShown = !this.stepsShown; });
        });
        Blank();
        if (this.footFits()) {
          this.Actions(true);
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
      if (!this.footFits()) {
        this.ActionLines(true);
      }
    }
    .width('100%')
    .padding({ left: RUN_CARD_INSET_VP + 2, right: 8, top: 2, bottom: 2 });
  }

  build() {
    Column() {
      this.Head();
      if (this.isOpen()) {
        Column() {
          if (!this.stepsOnly()) {
            this.Result();
            this.Foot();
          }
          if (this.showsSteps()) {
            this.Steps();
          }
        }
        .width('100%')
        .transition(TransitionEffect.OPACITY);
      }
    }
    .width('100%')
    .backgroundColor(this.palette.card)
    .borderRadius(18)
    .border({ width: 0.5, color: this.palette.line })
    .clip(true)
    .onAreaChange((old: Area, next: Area): void => {
      const width = Number(next.width);
      if (width > 0 && Math.abs(width - this.cardWidth) >= 1) this.cardWidth = width;
      const before = Number(old.height);
      const grew = Number(next.height) - before;
      if (before > 0 && Math.abs(grew) >= 1) this.onResized(Number(old.globalPosition.y ?? 0) + before, grew);
    });
  }
}
