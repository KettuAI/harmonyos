import type {
  AskedRequest,
  ArtifactSummary,
  BotGrantLevel,
  BoundModelProvider,
  CarriedContentRef,
  ContentRefItem,
  ConversationRow,
  DecisionEntry,
  EditFromFacts,
  GitPanelStatus,
  HeldByUser,
  HostSummary,
  MediaItem,
  ModelWords,
  OpenRequest,
  BotRequest,
  OutlineEntry,
  PinScope,
  QuestionAnswer,
  QueuedMessage,
  SessionCommand,
  SessionConfig,
  SessionProviderView,
  SessionSummary,
  SessionViewer,
  StepCheckPickItem,
  StepHoldBarState,
  SwarmActivityCounts,
  SwarmPendingApproval,
  TaskNeedSummary,
  TaskStepSummary,
  TaskSummary,
  TaskViewSummary,
  ThreadEntry,
  ThreadRefTarget,
  WorkflowPlace,
  WorkflowPlacement,
  WebPicture,
  WorkflowSuggestionItem,
} from '@kettu/kit';
import {
  actionableTaskNeeds,
  botChatForSessionId,
  buildMediaViewerList,
  canFinishTaskEarly,
  canonicalMediaFileKey,
  canSkipTaskStep,
  classifyLocalFileLink,
  computeEditFromFacts,
  countSwarmActivity,
  decisionEntryOf,
  defaultBotChat,
  dockOpenRequests,
  editableEntryIds,
  effectiveSessionPinScope,
  extractMediaReferencesFromMarkdown,
  findInLoadedEntries,
  isBooleanOption,
  isBotWorkHostRestrictedRequest,
  mediaBlobSourceKey,
  mediaCarriedSourceKey,
  mediaDisplayName,
  mediaFileSourceKey,
  needsRewindConfirmation,
  parseGitHubPrUrl,
  placeWorkflows,
  rawSessionIdOf,
  resolveStepHoldBarState,
  resolveStepHeldByUser,
  resolveTurnRunState,
  sessionContinuesAtOf,
  startedTaskSteps,
  stepCheckDataOf,
  stepsAfterSkip,
  stepsSinceSkip,
  stepToSkip,
  AnswerPause,
  askedRequestOf,
  DockPlace,
  waitingOpenRequests,
  workflowPlaceOf,
  workflowStepName,
} from '@kettu/kit';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import type { AttachmentSource } from '../state/AttachmentPicker';
import { ATTACHMENT_COUNT } from '../state/AttachmentDraft';
import type { AppStore } from '../state/AppStore';
import { HOST_FOREGROUND_KEY } from '../entryability/EntryAbility';
import { ownAnswers } from '../state/HostSessions';
import { sessionWorktreeQuestion } from '../state/WorktreeQuestions';
import { ThreadRefDirectory } from '../state/ThreadRefDirectory';
import { scrollOffsetToShowField } from '../state/ThreadFieldScroll';
import { webPictureItem } from '../state/WebPictures';
import { usageLimitsBarName } from '../state/UsageLimitsFormat';
import { usageLimitsForAgent, usageLimitsHolding, usageLimitsTightest } from '../state/UsageLimitsModel';
import type { UsageLimitsCardWindow, UsageLimitsWindow } from '../state/UsageLimitsModel';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { projectStrings } from '../theme/ProjectStrings';
import { requestStrings } from '../theme/RequestStrings';
import { joinQuotedSteps, withStep, workflowRunCopy } from '../theme/WorkflowRunStrings';
import { workflowCopy, workflowStopPromptFromTask } from '../theme/WorkflowStrings';
import { workbenchSwarmCopy } from '../theme/WorkbenchSwarmStrings';
import { scaledFont } from '../theme/Typography';
import { botV2Strings } from '../theme/BotV2Strings';
import type { NewBotPrefill } from '../theme/BotV2Strings';
import { ArchivedBar } from '../components/ArchivedBar';
import { EmptyReplyNotice } from '../components/EmptyReplyNotice';
import { BotWorkReadOnlyBar } from '../components/BotThreadCardsV2';
import { ComposerBar } from '../components/ComposerBar';
import { ContextSheet } from '../components/ContextSheet';
import { DecisionCompareSheet } from '../components/DecisionCards';
import { EditFromHereSheet } from '../components/EditFromHereSheet';
import { KettuIcon } from '../components/KettuIcon';
import { agentAccountLabel, reachedPlanLimitForSession } from '../components/LimitReachedNotice';
import { askLinkConfirmation } from '../components/LinkConfirmationSheet';
import { flattenPluginSources } from '../components/MentionList';
import type { PluginMentionGroupResult } from '../components/MentionList';
import { OutlineScrubber } from '../components/OutlineScrubber';
import { archiveSessionWithPinUndo, executePinChoice } from '../components/PinPlaceSheet';
import type { PinTarget } from '../components/PinPlaceSheet';
import { TurnDots } from '../components/TurnDots';
import { RoutineRunBanner } from './RoutinePage';
import { ComposerMenuLayer } from '../components/NewSessionComposer';
import type { ComposerCardKind, ComposerGeometry } from '../components/NewSessionComposer';
import { PlanStrip, planStripVisible } from '../components/PlanStrip';
import { askWorktreeRemoval } from '../components/WorktreeRemovalSheet';
import { RequestDock } from '../components/RequestDock';
import { BotLiveWorkStrip } from '../components/BotApprovalViews';
import { RunStatusLine } from '../components/RunStatusLine';
import { SessionBarMenuLayer } from '../components/SessionBarMenus';
import type { SessionBarMenuKind, SessionPanelKind, SessionSheetPanelKind } from '../components/SessionBarMenus';
import { SessionHeader } from '../components/SessionHeader';
import { ThemeBackgroundLayer } from '../components/ThemeBackgroundLayer';
import { PullRequestPreviewSheet, SessionPanelSheet } from '../components/SessionPanelSheets';
import {
  ForkChoiceSheet,
  RateLimitCard,
  SessionBranchesSheet,
  SessionDelegateSheet,
  SessionExportSheet,
  SessionOutlineSheet,
} from '../components/SessionSheets';
import { SideChatSheet } from '../components/SideChatSheet';
import type { StepRowKind } from '../components/StepHoldRow';
import { SubagentBar } from '../components/SubagentViews';
import { SubagentInfoSheet } from '../components/SubagentInfoSheet';
import { SwarmThreadApprovalRows } from '../components/SwarmMarks';
import { TaskDock } from '../components/TaskDock';
import { showStopWorkflowConfirm } from '../components/WorkflowStopDialog';
import type { SwarmSidebarMember } from '../state/SwarmProtocol';
import { StoreThreadEntryView, ThreadEntryView } from '../components/ThreadEntryView';
import { ThreadRefDetailsSheet } from '../components/ThreadRefViews';
import { ThreadCarriedRefsView } from '../components/ThreadRichCards';
import {
  AlsoOpenOnCapsule,
  AwayBar,
  BotWorkHeaderPill,
  ComputerUseLiveBanner,
} from '../components/ThreadParityCards';
import type { StepPickName } from '../components/ThreadParityCards';
import { WorkLine } from '../components/WorkLine';
import { AudioClipView, LocalFilePreviewSheet, MediaViewerSheet } from '../components/MediaViewerSheet';
import { ArtifactViewerPage } from './ArtifactViewerPage';
import { BOTTOM_INSET_KEY, KEYBOARD_UP_KEY } from '../entryability/EntryAbility';

const THREAD_HORIZONTAL_INSET_VP: number = 16;

type ActiveSheetKind =
  | 'none'
  | 'info'
  | 'sideChat'
  | 'panel'
  | 'pr'
  | 'editFromHere'
  | 'media'
  | 'audio'
  | 'localFile'
  | 'artifact'
  | 'outline'
  | 'branches'
  | 'export'
  | 'delegate'
  | 'threadRef';

/** The step left out from its own session, and the user's last message when they did. */
interface JustSkipped {
  stepId: string;
  after: string;
}

@Component
export struct SessionDetailPage {
  private editor: TextAreaController = new TextAreaController();
  @ObjectLink @Watch('onStoreChanged') store: AppStore;
  @Prop @Watch('resetScroll') sessionId: string;
  @Prop @Watch('searchChanged') searchEntryId: string = '';
  @Prop palette: ThemePalette;
  @Prop @Watch('syncThreadRefs') strings: KettuStrings;
  @Prop splitDetail: boolean = false;
  @Prop showBackButton: boolean = true;
  @Prop showPanelButton: boolean = true;
  @Prop hideHeader: boolean = false;
  @Prop @Watch('syncDockPlace') hideComposer: boolean = false;
  /** A task the Bot of this chat has running, shown on a strip above the bar. */
  @Prop botWork: BotRequest | undefined = undefined;
  @Prop botWorkCount: number = 0;
  onOpenBotWork: () => void = () => {};
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @StorageProp(KEYBOARD_UP_KEY) @Watch('onKeyboardChanged') keyboardUp: boolean = false;
  @Prop botChatCeiling: BotGrantLevel | '' = '';
  @Prop modeFooterNote: string = '';
  @Prop modeFooterActionTitle: string = '';
  /** Whether the Swarm panel is currently visible for this session. */
  @Prop swarmPanelOpen: boolean = false;
  /** Monotonic `<seq>:<action>` signal from Workbench / keyboard shortcuts. */
  @Prop @Watch('onExternalActionChanged') externalActionSignal: string = '';
  @State followReplies: boolean = true;
  @State searching: boolean = false;
  @State searchRowId: string = '';
  @State expandedKeys: string[] = [];
  @State card: ComposerCardKind = 'none';
  @State geometry: ComposerGeometry = { controlsY: 0, trayItemY: 0, composerY: 0 };

  // Session bar dropdown menus, inline rename, find bar, and interactive sheets.
  @State barMenu: SessionBarMenuKind = 'none';
  @State headerBarHeight: number = 55;
  @State renaming: boolean = false;
  @State renameDraft: string = '';
  @State finding: boolean = false;
  @State findQuery: string = '';
  @State findMatches: string[] = [];
  @State findIndex: number = 0;
  @State findTargetEntryId: string = '';
  @State sheetOpen: boolean = false;
  @State activeSheetKind: ActiveSheetKind = 'none';
  @State activePanel: SessionSheetPanelKind = 'files';
  @State activePrUrl: string = '';
  @State mediaViewerItems: MediaItem[] = [];
  @State mediaViewerInitialKey: string = '';
  @State audioPreviewPath: string = '';
  @State audioPreviewName: string = '';
  @State localPreviewPath: string = '';
  @State localPreviewLine: number = 0;
  @State viewingArtifact: ArtifactSummary | null = null;
  @State toastMessage: string = '';
  @State seenChangesKey: string = '';
  @State seenArtifactsCount: number = -1;
  @State suppressedDockSignature: string = '';
  /** A card was handled elsewhere and folded a moment ago, so the ones near it moved; see `AnswerPause`. */
  @State cardsWait: boolean = false;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  /** Tells a request that came up by itself while the composer stood there from one the user opened. */
  private dockPlace: DockPlace = new DockPlace();
  private writing: boolean = false;
  private cardsPause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => { this.cardsWait = waits; });
  @State hasNewBelow: boolean = false;
  @State outlineEntries: OutlineEntry[] = [];
  @State editFromTargetId: string = '';
  @State editFromFacts: EditFromFacts | null = null;
  @State editFromBusy: boolean = false;
  @State editFromError: string = '';
  @State switchingToAgentId: string = '';
  @State switchSummarize: boolean = false;
  @State mentionFiles: string[] = [];
  @State pluginMentionGroups: PluginMentionGroupResult[] = [];
  @State mentionSearching: boolean = false;
  @State forkChoiceOpen: boolean = false;
  @State forkTargetEntryId: string = '';
  @State compareDecision: DecisionEntry | null = null;
  @State compareInitialOptionId: string = '';
  @State continueCancelledLocally: boolean = false;
  @State stepActionBusy: boolean = false;
  @State justSkipped: JustSkipped | null = null;
  @State stepDockFolded: boolean = false;
  @State threadRefTarget: ThreadRefTarget | null = null;
  private threadRefs: ThreadRefDirectory = new ThreadRefDirectory();

  private scroller: Scroller = new Scroller();
  private scrollTimer: number = -1;
  private revealTimer: number = -1;
  @State focusedFieldId: string = '';
  private viewportHeight: number = 0;
  private fieldScrolledAway: boolean = false;
  private touchActive: boolean = false;
  private touchDragging: boolean = false;
  private touchStartY: number = 0;
  private userScrollGesture: boolean = false;
  private revealingFocusedField: boolean = false;
  private searchTimer: number = -1;
  private findTimer: number = -1;
  private toastTimer: number = -1;
  private mentionSearchTimer: number = -1;
  private mentionSearchGen: number = 0;
  private mentionFilesFolder: string = '';
  private scrollGeneration: number = 0;
  private searchDeadline: number = 0;
  private searchPages: number = 0;
  private searchBefore: number = Number.POSITIVE_INFINITY;
  private contentHeight: number = 0;
  private watchedGitHost: string = '';
  private watchedGitFolder: string = '';
  private placed: WorkflowPlacement | undefined = undefined;
  private placedRows: ConversationRow[] = [];
  private placedCards: WorkflowSuggestionItem[] | undefined = undefined;
  private placedReading: boolean = false;
  private shownRows: ConversationRow[] = [];

  onBack: () => void = () => {};
  onOpenUsage: (hostId: string) => void = () => {};
  onSubSessions: (sessionId: string, page: 'subSessions' | 'newSubSession') => void = () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onReturnToOrigin?: (fullOriginSessionId: string) => void;
  onOpenSessionChanges?: (fullSessionId: string) => void;
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenBotChat: (hostId: string, botId: string, chatId: string, draftQuote?: string) => void = () => {};
  onWriting: (writing: boolean) => void = () => {};
  onOpenBotMemory: () => void = () => {};
  onOpenBotTasks: (hostId: string, botId: string, requestId?: string) => void = () => {};
  onOpenNewBot: (hostId: string, prefill: NewBotPrefill) => void = () => {};
  onOpenRoutine?: (hostId: string, routineId: string) => void;
  onOpenTask?: (hostId: string, taskId: string, stepId?: string) => void;
  onOpenTaskDocument?: (hostId: string, artifactId: string, version: number, title: string) => void;
  onOpenMcpServer?: (hostId: string, serverId: string) => void;
  onManageMcp?: (hostId: string) => void;
  onModeFooterAction: () => void = () => {};
  /** Integration hooks for H3 Workbench, Swarm panel, and Computer Use live panel. */
  onOpenWorkbench?: (panel?: SessionPanelKind) => void;
  onOpenSwarm?: () => void;
  onOpenSwarmApproval?: (approval: SwarmPendingApproval) => void;
  onOpenComputerPanel?: () => void;

  private isBotWorkSession(): boolean {
    return this.store.activeSummary?.origin === 'bot_work' || this.store.activeThread.origin === 'bot_work';
  }

  private isStepSession(): boolean {
    return this.store.activeSummary?.task !== undefined ||
      this.store.activeSummary?.origin === 'task' ||
      this.store.activeThread.origin === 'task';
  }

  private stepTaskSummary(): TaskSummary | undefined {
    const hostId = this.resolvedHostId();
    const taskId = this.store.activeSummary?.task?.taskId;
    if (taskId !== undefined && taskId.length > 0) {
      for (let i = 0; i < this.store.tasks.length; i++) {
        const t = this.store.tasks[i];
        if (t.hostId === hostId && t.id === taskId) return t;
      }
    }
    const rawSid = rawSessionIdOf(this.sessionId);
    if (rawSid.length === 0) return undefined;
    for (let i = 0; i < this.store.tasks.length; i++) {
      const t = this.store.tasks[i];
      if (t.hostId !== hostId) continue;
      for (let j = 0; j < t.steps.length; j++) {
        const sid = t.steps[j].sessionId;
        if (sid !== undefined && rawSessionIdOf(sid) === rawSid) return t;
      }
    }
    return undefined;
  }

  private stepTaskId(): string {
    return this.store.activeSummary?.task?.taskId ?? this.stepTaskSummary()?.id ?? '';
  }

  private stepTaskView(): TaskViewSummary | undefined {
    const tid = this.stepTaskId();
    if (tid.length === 0) return undefined;
    return this.store.taskViewFor(this.resolvedHostId(), tid);
  }

  private stepIdForSession(): string | undefined {
    const fromRef = this.store.activeSummary?.task?.stepId;
    if (fromRef !== undefined && fromRef.length > 0) return fromRef;
    const task = this.stepTaskView()?.summary ?? this.stepTaskSummary();
    if (task === undefined) return undefined;
    const rawSid = rawSessionIdOf(this.sessionId);
    for (let i = 0; i < task.steps.length; i++) {
      const sid = task.steps[i].sessionId;
      if (sid !== undefined && rawSessionIdOf(sid) === rawSid) return task.steps[i].id;
    }
    return undefined;
  }

  private stepDisplayName(): string {
    const view = this.stepTaskView();
    const task = view?.summary ?? this.stepTaskSummary();
    const stepId = this.stepIdForSession();
    const locale = this.strings.language === 'zh-CN' ? 'zh-CN' : 'en';
    if (task !== undefined && stepId !== undefined) {
      for (let i = 0; i < task.steps.length; i++) {
        if (task.steps[i].id === stepId) {
          return workflowStepName(view, task.steps[i], locale);
        }
      }
    }
    return this.store.activeSummary?.title ?? this.store.activeThread.title ?? '';
  }

  private stepOriginSessionId(): string | undefined {
    const raw = this.stepTaskView()?.from?.sessionId ?? this.stepTaskSummary()?.from?.sessionId;
    if (raw === undefined || raw.length === 0) return undefined;
    const full = raw.includes('/') ? raw : `${this.resolvedHostId()}/${raw}`;
    return full === this.sessionId ? undefined : full;
  }

  private stepHeldByUser(): HeldByUser | undefined {
    if (!this.isStepSession()) return undefined;
    return resolveStepHeldByUser(
      this.stepTaskSummary(),
      this.stepTaskView(),
      this.sessionId,
      this.stepIdForSession(),
      this.store.activeSummary?.task?.roundId,
    );
  }

  private isStepTurnRunning(): boolean {
    const st = this.store.activeThread.status;
    if (st === undefined) return this.store.activeSummary?.phase === 'running';
    // A turn that only waits for its background work is over as far as the user is concerned.
    return st === 'awaiting_permission' ||
      resolveTurnRunState(st, this.store.activeThread.waitingBackground) === 'running';
  }

  private stepHoldBarState(): StepHoldBarState | null {
    if (!this.isStepSession()) return null;
    const view = this.stepTaskView();
    const task = view?.summary ?? this.stepTaskSummary();
    return resolveStepHoldBarState({
      taskStatus: task?.status,
      heldByUser: this.stepHeldByUser(),
      isSessionRunning: this.isStepTurnRunning(),
      stepName: this.stepDisplayName(),
      canReturnToOrigin: this.stepOriginSessionId() !== undefined,
    });
  }

  // MARK: Leaving steps out

  /** The running workflow this conversation is about, for the ways to make it shorter. */
  private leaveOutView(): TaskViewSummary | undefined {
    const hostId = this.resolvedHostId();
    if (!this.store.hostSupportsWorkflowLeaveOut(hostId)) return undefined;
    const taskId = this.isStepSession() ? this.stepTaskId() : this.originStartedTask()?.id ?? '';
    const view = taskId.length > 0 ? this.store.taskViewFor(hostId, taskId) : undefined;
    return view?.summary.status === 'running' ? view : undefined;
  }

  /** The step the title's menu skips; the session of an earlier round skips nothing. */
  private skippableStepId(): string {
    const view = this.leaveOutView();
    if (view === undefined) return '';
    let stepId = '';
    if (this.isStepSession()) {
      stepId = this.stepIdForSession() ?? '';
      const latest = view.summary.steps.find((step: TaskStepSummary): boolean => step.id === stepId)?.sessionId;
      if (latest !== undefined && rawSessionIdOf(latest) !== rawSessionIdOf(this.sessionId)) return '';
    } else {
      stepId = stepToSkip(view.summary)?.id ?? '';
    }
    return stepId.length > 0 && canSkipTaskStep(view, stepId) ? stepId : '';
  }

  private taskStepNames(view: TaskViewSummary, stepIds: string[]): string[] {
    const locale = this.strings.language === 'zh-CN' ? 'zh-CN' : 'en';
    return view.summary.steps
      .filter((step: TaskStepSummary): boolean => stepIds.includes(step.id))
      .map((step: TaskStepSummary): string => workflowStepName(view, step, locale));
  }

  private skipMenuLabel(): string {
    const view = this.leaveOutView();
    const stepId = this.skippableStepId();
    if (view === undefined || stepId.length === 0) return '';
    return withStep(workflowRunCopy(this.strings.language).skipStep, this.taskStepNames(view, [stepId]).join(''));
  }

  private skipMenuDetail(): string {
    const view = this.leaveOutView();
    const stepId = this.skippableStepId();
    if (view === undefined || stepId.length === 0) return '';
    const copy = workflowRunCopy(this.strings.language);
    const next = this.taskStepNames(view, stepsAfterSkip(view, stepId));
    return next.length === 0 ? copy.skipToEnd
      : copy.skipTo.split('{next}').join(joinQuotedSteps(next, this.strings.language));
  }

  /** Leaves the step out at once: it can be brought back, so nothing is asked. */
  private handleSkipStep(): void {
    const view = this.leaveOutView();
    const stepId = this.skippableStepId();
    if (view === undefined || stepId.length === 0) return;
    const own = this.isStepSession();
    const sessionId = this.sessionId;
    void this.runStepTaskAction(
      (): Promise<TaskViewSummary> => this.store.skipTaskStep(this.resolvedHostId(), view.summary.id, stepId, true),
      (): void => {
        if (own && this.sessionId === sessionId) {
          this.justSkipped = { stepId, after: this.lastOwnMessageId() };
        }
      },
    );
  }

  private handleFinishEarly(): void {
    const view = this.leaveOutView();
    if (view === undefined) return;
    void this.runStepTaskAction((): Promise<TaskViewSummary> =>
      this.store.finishTaskEarly(this.resolvedHostId(), view.summary.id));
  }

  private lastOwnMessageId(): string {
    const entries = this.store.activeThread.entries;
    for (let i = entries.length - 1; i >= 0; i--) {
      if (entries[i].kind === 'user') return entries[i].id;
    }
    return '';
  }

  /** The task whose step was left out here a moment ago: until the user sends a message or leaves. */
  private justSkippedTask(): TaskSummary | undefined {
    const skipped = this.justSkipped;
    if (skipped === null || skipped.after !== this.lastOwnMessageId()) return undefined;
    const task = this.stepTaskView()?.summary ?? this.stepTaskSummary();
    if (task === undefined || task.status === 'cancelled') return undefined;
    const out = task.steps.some((step: TaskStepSummary): boolean => step.id === skipped.stepId && step.skipped === true);
    return out ? task : undefined;
  }

  /** The step the workflow went on to since; undefined when none is left. */
  private stepSinceSkip(): TaskStepSummary | undefined {
    const view = this.stepTaskView();
    if (this.justSkipped === null || view === undefined || view.summary.status !== 'running') return undefined;
    const next = stepsSinceSkip(view, this.justSkipped.stepId);
    return next.length > 0 ? view.summary.steps.find((step: TaskStepSummary): boolean => step.id === next[0]) : undefined;
  }

  private nameSinceSkip(): string {
    const view = this.stepTaskView();
    const next = this.justSkippedTask() !== undefined ? this.stepSinceSkip() : undefined;
    return view !== undefined && next !== undefined ? this.taskStepNames(view, [next.id]).join('') : '';
  }

  private handleUndoSkip(): void {
    const stepId = this.justSkipped?.stepId ?? '';
    const taskId = this.stepTaskId();
    if (stepId.length === 0 || taskId.length === 0) return;
    void this.runStepTaskAction((): Promise<TaskViewSummary> =>
      this.store.skipTaskStep(this.resolvedHostId(), taskId, stepId, false));
  }

  private openStepSinceSkip(): void {
    const sessionId = this.stepSinceSkip()?.sessionId ?? '';
    const hostId = this.resolvedHostId();
    if (sessionId.length > 0) {
      this.onOpenSession(sessionId.includes('/') ? sessionId : `${hostId}/${sessionId}`);
    } else if (this.onOpenTask !== undefined) {
      this.onOpenTask(hostId, this.stepTaskId());
    }
  }

  private stepRowKind(): StepRowKind | '' {
    return this.justSkippedTask() !== undefined ? 'skipped' : this.stepHoldBarState()?.kind ?? '';
  }

  private runsOwnWorkflow(): boolean {
    return this.originStartedTask()?.status === 'running';
  }

  /** The agent that started a running workflow can tell about it and change it. */
  private composerHint(): string {
    if (!this.runsOwnWorkflow() || !this.store.hostSupportsWorkflowLeaveOut(this.resolvedHostId())) return '';
    return workflowRunCopy(this.strings.language).changeablePlaceholder;
  }

  private stepActionableNeeds(): TaskNeedSummary[] {
    if (!this.isStepSession() || this.stepHeldByUser() !== undefined) return [];
    const view = this.stepTaskView();
    if (view === undefined) return [];
    const rawCurrent = rawSessionIdOf(this.sessionId);
    return actionableTaskNeeds(view).filter((n: TaskNeedSummary): boolean => {
      if (n.kind === 'asking' && n.sessionId !== undefined && rawSessionIdOf(n.sessionId) === rawCurrent) {
        return false;
      }
      return true;
    });
  }

  private shouldShowStepTaskDock(): boolean {
    return !this.hideComposer && this.isStepSession() && !this.stepDockFolded && this.stepActionableNeeds().length > 0;
  }

  /** The workflow this conversation started: the one that runs, else the latest. */
  private originStartedTask(): TaskSummary | undefined {
    if (this.isStepSession()) return undefined;
    const hostId = this.resolvedHostId();
    const rawSid = rawSessionIdOf(this.sessionId);
    const seen = new Set<string>();
    let best: TaskSummary | undefined = undefined;
    const consider = (task: TaskSummary | undefined): void => {
      if (task === undefined || seen.has(task.id)) return;
      seen.add(task.id);
      const runs = task.status === 'running';
      const better = best === undefined ||
        (runs === (best.status === 'running') ? task.createdAt > best.createdAt : runs);
      if (better) best = task;
    };
    const cards = this.store.workflowSuggestionsFor(this.sessionId);
    for (let i = 0; i < cards.length; i++) {
      const card = cards[i];
      if (card.answer.kind === 'started' && card.answer.taskId !== undefined && card.answer.taskId.length > 0) {
        const found = this.store.tasks.find((t: TaskSummary): boolean =>
          t.hostId === hostId && t.id === card.answer.taskId);
        consider(found);
      }
    }
    for (let i = 0; i < this.store.tasks.length; i++) {
      const t = this.store.tasks[i];
      if (t.hostId === hostId && t.from?.sessionId !== undefined && rawSessionIdOf(t.from.sessionId) === rawSid) {
        consider(t);
      }
    }
    return best;
  }

  private canStopWorkflowInMenu(): boolean {
    if (this.isStepSession()) {
      const status = this.stepTaskView()?.summary.status ?? this.stepTaskSummary()?.status;
      return status === 'running';
    }
    return this.runsOwnWorkflow();
  }

  private ensureRelevantTaskViewLoaded(): void {
    const hostId = this.resolvedHostId();
    if (hostId.length === 0) return;
    const stepTid = this.stepTaskId();
    if (stepTid.length > 0 && this.store.taskViewFor(hostId, stepTid) === undefined) {
      void this.store.loadTaskView(hostId, stepTid);
    }
    const originTask = this.originStartedTask();
    if (originTask !== undefined && this.store.taskViewFor(hostId, originTask.id) === undefined) {
      void this.store.loadTaskView(hostId, originTask.id);
    }
  }

  private returnToOriginIfAvailable(): void {
    const originId = this.stepOriginSessionId();
    if (originId === undefined) return;
    if (this.onReturnToOrigin !== undefined) {
      this.onReturnToOrigin(originId);
    } else {
      this.onOpenSession(originId);
    }
  }

  private async runStepTaskAction(work: () => Promise<TaskViewSummary>, onSuccess?: () => void): Promise<void> {
    if (this.stepActionBusy) return;
    this.stepActionBusy = true;
    try {
      await work();
      if (onSuccess !== undefined) onSuccess();
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert', 4.5);
    } finally {
      this.stepActionBusy = false;
    }
  }

  private handleStepKeepGoing(): void {
    const hostId = this.resolvedHostId();
    const taskId = this.stepTaskId();
    const stepId = this.stepIdForSession();
    if (hostId.length === 0 || taskId.length === 0 || stepId === undefined || stepId.length === 0) return;
    void this.runStepTaskAction((): Promise<TaskViewSummary> =>
      this.store.retryTaskStep(hostId, taskId, stepId));
  }

  /** Stops the workflow directly from the step hold bar without an extra confirmation dialog. */
  private handleStepStopWorkflowDirect(): void {
    const hostId = this.resolvedHostId();
    const taskId = this.stepTaskId();
    if (hostId.length === 0 || taskId.length === 0) return;
    void this.runStepTaskAction(
      (): Promise<TaskViewSummary> => this.store.cancelTask(hostId, taskId),
      (): void => this.returnToOriginIfAvailable(),
    );
  }

  private openStopWorkflowConfirm(
    task: TaskSummary,
    view: TaskViewSummary | undefined,
    fromStep: boolean,
    preferredStepId?: string,
  ): void {
    const prompt = workflowStopPromptFromTask(task, view, this.strings.language, preferredStepId);
    showStopWorkflowConfirm(this.getUIContext(), prompt, this.palette, this.strings.language, (): void => {
      void this.runStepTaskAction(
        (): Promise<TaskViewSummary> => this.store.cancelTask(task.hostId, task.id),
        (): void => {
          if (fromStep) this.returnToOriginIfAvailable();
        },
      );
    });
  }

  private handleOpenWorkflowChanges(task: TaskSummary): void {
    const started = startedTaskSteps(task);
    let lastStepSessionId: string | undefined = undefined;
    for (let i = started.length - 1; i >= 0; i--) {
      const sid = started[i].sessionId;
      if (sid !== undefined && sid.length > 0) {
        lastStepSessionId = sid;
        break;
      }
    }
    if (lastStepSessionId !== undefined && this.onOpenSessionChanges !== undefined) {
      const fullSid = lastStepSessionId.includes('/') ? lastStepSessionId : `${task.hostId}/${lastStepSessionId}`;
      const stepSummary = this.store.findSession(fullSid);
      if ((stepSummary !== undefined && stepSummary.projectPath.length > 0) ||
        (task.worktreePath !== undefined && task.worktreePath.length > 0)) {
        this.onOpenSessionChanges(fullSid);
        return;
      }
    }
    if ((task.worktreePath === undefined || task.worktreePath.length === 0) && this.resolvedFolder().length > 0) {
      this.openPanel('changes');
      return;
    }
    if (this.onOpenTask !== undefined) {
      this.onOpenTask(task.hostId, task.id);
    }
  }

  private handleMenuStopWorkflow(): void {
    if (this.isStepSession()) {
      const view = this.stepTaskView();
      const task = view?.summary ?? this.stepTaskSummary();
      if (task !== undefined && task.status === 'running') {
        this.openStopWorkflowConfirm(task, view, true, this.stepIdForSession());
      }
      return;
    }
    const originTask = this.originStartedTask();
    if (originTask !== undefined && originTask.status === 'running') {
      const view = this.store.taskViewFor(originTask.hostId, originTask.id);
      this.openStopWorkflowConfirm(originTask, view, false);
    }
  }

  private resolvedHostId(): string {
    const summaryHost = this.store.activeSummary?.hostId;
    if (summaryHost !== undefined && summaryHost.length > 0) return summaryHost;
    const slash = this.sessionId.indexOf('/');
    return slash > 0 ? this.sessionId.substring(0, slash) : '';
  }

  private resolvedFolder(): string {
    const summary = this.store.activeSummary;
    const wt = summary?.worktree;
    if (wt !== undefined && wt.path.length > 0 && wt.state !== 'removed' && wt.state !== 'gone') {
      return wt.path;
    }
    if (summary !== undefined && summary.projectPath.length > 0) return summary.projectPath;
    return this.store.activeThread?.projectPath ?? '';
  }

  private resolvedJumpEntryId(): string {
    return this.findTargetEntryId.length > 0 ? this.findTargetEntryId : this.searchEntryId;
  }

  aboutToAppear(): void {
    this.cardsPause.setActive(this.hostForeground);
    this.threadRefs.onOpen = (target: ThreadRefTarget): void => this.openThreadRef(target);
    this.threadRefs.onDetails = (target: ThreadRefTarget): void => {
      if (this.threadRefs.find(target) === null) return;
      this.threadRefTarget = target;
      this.openSheet('threadRef');
    };
    this.resetScroll();
    this.syncWebPictures();
    this.store.ensureSessionLimits?.(this.sessionId);
    this.store.refreshSwarmMemberAsks(this.sessionId);
    if (this.isSubAgentSession()) {
      const above = this.store.sessionAboveSubagent(this.sessionId);
      if (above.length > 0) this.store.ensureParentModelMenus(above);
    }
  }

  onForegroundChanged(): void {
    this.cardsPause.setActive(this.hostForeground);
  }

  onStoreChanged(): void {
    this.syncThreadRefs();
    this.syncDockPlace();
    this.ensureRelevantTaskViewLoaded();
    if (this.store.activeThread.sessionId !== this.sessionId) return;
    this.syncWebPictures();
    this.cardsPause.showCards(waitingOpenRequests(
      this.store.activeThread.entries,
      this.store.workflowSuggestionsFor(this.sessionId),
    ).map((r: OpenRequest): AskedRequest => askedRequestOf(this.sessionId, r)));
  }

  private syncWebPictures(): void {
    if (this.store.activeThread.sessionId !== this.sessionId) return;
    this.store.webPicturesFor(this.sessionId).sync(
      this.store.conversation,
      this.store.readySession === this.sessionId && this.store.activeHost?.connection !== 'offline',
      this.store.showsRiskyPictures,
    );
  }

  /** Before the change is drawn, so that the dock learns how it came up. */
  syncDockPlace(): void {
    if (this.store.activeThread.sessionId !== this.sessionId) return;
    this.dockPlace.update(
      this.shouldShowRequestDock() || this.shouldShowStepTaskDock(),
      this.store.readySession === this.sessionId,
      this.writing,
    );
  }

  private syncThreadRefs(): void {
    this.threadRefs.sync(this.store, this.sessionId.split('/')[0], this.strings.language);
    // The message that switched it arrived though its answer did not.
    if (this.switchingToAgentId.length > 0 &&
      this.switchingToAgentId === this.store.findSession(this.sessionId)?.agentId) this.chooseSwitchAgent('', false);
  }

  private unsureWords(): string {
    return sessionStrings(this.strings.language).sendUnsure.replace('{host}', this.store.activeHost?.name ?? '');
  }

  /**
   * Opens the session a reply names, or the job in its Bot's tasks while it has no session listed.
   * The link is an agent's: it can lead to a page of a listed record and do nothing else.
   */
  private openThreadRef(target: ThreadRefTarget): void {
    const record = this.threadRefs.find(target);
    if (record === null) return;
    this.sheetOpen = false;
    const session = record.session;
    if (session !== undefined) {
      const bot = session.bot;
      if (bot !== undefined && bot.role === 'main') {
        const homeId = bot.homeHostId ?? session.hostId;
        const owner = this.store.botById(homeId, bot.botId);
        const chat = owner === undefined ? undefined : botChatForSessionId(owner, rawSessionIdOf(session.id));
        if (chat !== undefined) {
          this.onOpenBotChat(homeId, bot.botId, chat.id);
          return;
        }
      }
      this.onOpenSession(session.id);
    } else if (record.request !== undefined) {
      this.onOpenBotTasks(record.request.hostId, record.request.botId, record.request.id);
    }
  }

  resetScroll(): void {
    this.cardsPause.leave();
    this.syncThreadRefs();
    this.expandedKeys = [];
    this.barMenu = 'none';
    this.renaming = false;
    this.finding = false;
    this.findQuery = '';
    this.findMatches = [];
    this.findIndex = 0;
    this.findTargetEntryId = '';
    this.sheetOpen = false;
    this.activeSheetKind = 'none';
    this.seenChangesKey = '';
    this.seenArtifactsCount = -1;
    this.suppressedDockSignature = '';
    this.dockPlace.open();
    this.syncDockPlace();
    this.hasNewBelow = false;
    this.outlineEntries = [];
    this.editFromTargetId = '';
    this.editFromFacts = null;
    this.editFromBusy = false;
    this.editFromError = '';
    this.restoreSwitchChoice();
    this.mentionFiles = [];
    this.pluginMentionGroups = [];
    this.mentionSearching = false;
    this.mentionFilesFolder = '';
    this.forkChoiceOpen = false;
    this.forkTargetEntryId = '';
    this.compareDecision = null;
    this.compareInitialOptionId = '';
    this.continueCancelledLocally = false;
    this.stepActionBusy = false;
    this.justSkipped = null;
    this.stepDockFolded = false;
    this.focusedFieldId = '';
    this.fieldScrolledAway = false;
    this.touchActive = false;
    this.touchDragging = false;
    this.userScrollGesture = false;
    this.revealingFocusedField = false;
    clearTimeout(this.revealTimer);
    clearTimeout(this.findTimer);
    clearTimeout(this.mentionSearchTimer);
    this.store.ensureSessionLimits?.(this.sessionId);
    if (this.isSubAgentSession()) {
      const above = this.store.sessionAboveSubagent(this.sessionId);
      if (above.length > 0) this.store.ensureParentModelMenus(above);
    }
    if (this.store.hasSwarmFor(this.sessionId)) {
      void this.store.ensureSwarmSnapshot(this.sessionId);
      this.store.refreshSwarmMemberAsks(this.sessionId);
    }
    this.ensureRelevantTaskViewLoaded();
    this.syncPanelWatch();
    void this.refreshOutline();
    this.searchChanged();
    if (this.searchEntryId.length === 0) {
      this.followReplies = true;
      this.toBottom();
    }
  }

  aboutToDisappear(): void {
    this.threadRefs.dispose();
    this.cardsPause.dispose();
    this.cancelSearch();
    clearTimeout(this.revealTimer);
    clearTimeout(this.findTimer);
    clearTimeout(this.toastTimer);
    clearTimeout(this.mentionSearchTimer);
    this.releasePanelWatch();
  }

  private syncPanelWatch(): void {
    const nextHost = this.resolvedHostId();
    const nextFolder = this.resolvedFolder();
    if (this.watchedGitHost !== nextHost || this.watchedGitFolder !== nextFolder) {
      this.releasePanelWatch();
      if (nextHost.length > 0 && nextFolder.length > 0) {
        this.watchedGitHost = nextHost;
        this.watchedGitFolder = nextFolder;
        const gitPromise = this.store.watchPanelGit?.(nextHost, nextFolder);
        if (gitPromise !== undefined) {
          void gitPromise.then((): void => {
            if (this.seenChangesKey.length === 0) {
              this.seenChangesKey = this.currentChangesSignature();
            }
          });
        }
      }
    }
    if (nextHost.length > 0) {
      const artPromise = this.store.refreshArtifacts?.(nextHost);
      if (artPromise !== undefined) {
        void artPromise.then((): void => {
          if (this.seenArtifactsCount < 0) {
            this.seenArtifactsCount = this.projectArtifactsCount();
          }
        });
      }
    }
  }

  private releasePanelWatch(): void {
    if (this.watchedGitHost.length > 0 && this.watchedGitFolder.length > 0) {
      this.store.unwatchPanelGit?.(this.watchedGitHost, this.watchedGitFolder);
    }
    this.watchedGitHost = '';
    this.watchedGitFolder = '';
  }

  private cancelSearch(): void {
    clearTimeout(this.searchTimer);
    clearTimeout(this.scrollTimer);
    this.scrollGeneration++;
    this.searching = false;
    this.searchRowId = '';
  }

  searchChanged(): void {
    this.cancelSearch();
    if (this.resolvedJumpEntryId().length === 0) return;
    this.followReplies = false;
    this.searching = true;
    this.searchPages = 0;
    this.searchBefore = Number.POSITIVE_INFINITY;
    this.searchDeadline = Date.now() + 30000;
    this.scheduleSearch();
  }

  private scheduleSearch(): void {
    const generation = this.scrollGeneration;
    this.searchTimer = setTimeout((): void => this.seekSearchEntry(generation), 100);
  }

  private seekSearchEntry(generation: number): void {
    if (generation !== this.scrollGeneration) return;
    const targetId = this.resolvedJumpEntryId();
    if (targetId.length === 0 || Date.now() >= this.searchDeadline || this.store.activeSessionId !== this.sessionId) {
      this.cancelSearch();
      return;
    }
    const host = this.store.activeHost;
    const offline = host === undefined || (host.signal === undefined ? host.connection === 'offline' : host.signal === 'offline');
    const useCache = offline || this.store.threadError === this.sessionId;
    // Opening a live session replaces cached pages with its latest snapshot.
    if (!this.store.isLive(this.sessionId) && !useCache) {
      this.searchRowId = '';
      this.scheduleSearch();
      return;
    }
    const row = this.store.conversation.find((item: ConversationRow): boolean =>
      item.entries.some((entry): boolean => entry.id === targetId));
    if (this.store.activeThread.sessionId === this.sessionId && row !== undefined) {
      if (this.searchRowId !== row.id) {
        this.searchRowId = row.id;
        if (row.work) {
          this.expandedKeys = Array.from(new Set(this.expandedKeys.concat([row.id, targetId])));
        }
        // Expansion and newly prepended rows must be laid out before measuring.
        this.scheduleSearch();
        return;
      }
      const context = this.getUIContext();
      const components = context.getComponentUtils();
      const anchor = `transcript:${encodeURIComponent(this.sessionId)}:${encodeURIComponent(row.id)}`;
      const target = components.getRectangleById(row.work && row.entries.length > 1 ?
        `${anchor}:${encodeURIComponent(targetId)}` : anchor);
      const viewport = components.getRectangleById(`transcript:${encodeURIComponent(this.sessionId)}`);
      if (target.size.height > 0 && viewport.size.height > 0) {
        const offset = this.scroller.currentOffset().yOffset + context.px2vp(target.windowOffset.y - viewport.windowOffset.y);
        this.scroller.scrollTo({ xOffset: 0, yOffset: Math.max(0, offset - 16) });
        this.cancelSearch();
        this.followReplies = false;
        return;
      }
    } else if (useCache) {
      this.cancelSearch();
      return;
    } else if (!this.store.pageLoading) {
      const before = this.store.activeThread.older;
      // A finite page budget also bounds hosts that keep returning empty pages.
      if (before === undefined || before >= this.searchBefore || this.searchPages >= 20 ||
        this.store.activeThread.entries.some((entry): boolean => entry.id === targetId)) {
        this.cancelSearch();
        return;
      }
      this.searchBefore = before;
      this.searchPages++;
      void this.store.loadOlder(this.sessionId).catch((): void => {
        if (generation === this.scrollGeneration) this.cancelSearch();
      });
    }
    this.scheduleSearch();
  }

  private toBottom(): void {
    if (this.focusedFieldId && this.focusedFieldId.length > 0) return;
    clearTimeout(this.scrollTimer);
    const generation = this.scrollGeneration;
    this.scrollTimer = setTimeout((): void => {
      if (generation === this.scrollGeneration && this.followReplies && !this.searching &&
        (!this.focusedFieldId || this.focusedFieldId.length === 0)) {
        this.scroller.scrollEdge(Edge.Bottom);
      }
    }, 16);
  }

  /** Goes to the end and stays there as replies come in, until the user scrolls away. */
  private followToEnd(): void {
    this.cancelSearch();
    this.focusedFieldId = '';
    this.fieldScrolledAway = false;
    this.userScrollGesture = false;
    clearTimeout(this.revealTimer);
    this.followReplies = true;
    this.hasNewBelow = false;
    this.toBottom();
  }

  private onTranscriptTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.cancelSearch();
      this.touchActive = true;
      this.touchDragging = false;
      this.touchStartY = event.touches.length > 0 ? event.touches[0].y : 0;
    } else if (event.type === TouchType.Move) {
      if (this.touchActive && !this.touchDragging && event.touches.length > 0) {
        if (Math.abs(event.touches[0].y - this.touchStartY) >= 8) {
          this.touchDragging = true;
          this.userScrollGesture = true;
        }
      }
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.touchActive = false;
      this.touchDragging = false;
    }
  }

  private willScroll(y: number, state: ScrollState, source: ScrollSource): void | OffsetResult {
    if (this.searching || this.revealingFocusedField) return;
    if (!this.focusedFieldId || this.focusedFieldId.length === 0 || this.fieldScrolledAway) return;
    if (source === ScrollSource.DRAG || source === ScrollSource.OTHER_USER_INPUT ||
      source === ScrollSource.SCROLL_BAR || source === ScrollSource.SCROLL_BAR_FLING) {
      this.userScrollGesture = true;
      return;
    }
    if (source === ScrollSource.FLING && this.userScrollGesture) return;
    // Block system keyboard-resize auto-scrolling while keeping a focused thread input visible.
    if (y !== 0 && state !== ScrollState.Idle) {
      return { xOffset: 0, yOffset: 0 };
    }
  }

  private onScrollStopped(): void {
    if (!this.touchActive) this.userScrollGesture = false;
    if (this.focusedFieldId && this.focusedFieldId.length > 0 &&
      !this.fieldScrolledAway && this.keyboardUp && !this.revealingFocusedField) {
      this.keepFocusedFieldVisible();
    }
  }

  /**
   * Only the user scrolling up stops following. An idle list also moves by itself: it gets taller
   * when the keyboard closes, and shorter when a part of it folds.
   */
  private didScroll(y: number, state: ScrollState): void {
    if (this.searching || state === ScrollState.Idle) {
      if (state === ScrollState.Idle && !this.touchActive) this.userScrollGesture = false;
      if (state === ScrollState.Idle && this.focusedFieldId && this.focusedFieldId.length > 0 &&
        !this.fieldScrolledAway && this.keyboardUp && !this.revealingFocusedField) {
        this.keepFocusedFieldVisible();
      }
      return;
    }
    if (this.focusedFieldId && this.focusedFieldId.length > 0) {
      if (!this.userScrollGesture) {
        // Non-user scroll (such as ArkUI's keyboard-resize avoidance animation or our own reveal
        // scroll): never treat it as the user scrolling away or turn off followReplies.
        if (!this.fieldScrolledAway && !this.revealingFocusedField) {
          this.keepFocusedFieldVisible();
          this.scheduleKeepFocusedFieldVisible();
        }
        return;
      }
      this.cancelSearch();
      this.fieldScrolledAway = true;
      clearTimeout(this.revealTimer);
    } else {
      this.cancelSearch();
    }
    if (this.scroller.isAtEnd()) {
      this.followReplies = true;
      this.hasNewBelow = false;
    } else if (y < 0) {
      this.followReplies = false;
    } else if (this.followReplies && (!this.focusedFieldId || this.focusedFieldId.length === 0)) {
      this.toBottom();
    }
  }

  private onThreadFieldFocus(fieldId: string): void {
    if (fieldId.length === 0) return;
    this.focusedFieldId = fieldId;
    this.fieldScrolledAway = false;
    this.userScrollGesture = false;
    clearTimeout(this.scrollTimer);
    this.scheduleKeepFocusedFieldVisible();
  }

  private onThreadFieldBlur(fieldId: string): void {
    if (this.focusedFieldId !== fieldId) return;
    this.focusedFieldId = '';
    this.fieldScrolledAway = false;
    clearTimeout(this.revealTimer);
  }

  onKeyboardChanged(): void {
    if (!this.keyboardUp) {
      if (this.followReplies && (!this.focusedFieldId || this.focusedFieldId.length === 0)) {
        this.toBottom();
      }
      return;
    }
    if (this.focusedFieldId && this.focusedFieldId.length > 0) {
      this.fieldScrolledAway = false;
      this.userScrollGesture = false;
      this.scheduleKeepFocusedFieldVisible();
    } else if (this.followReplies) {
      this.toBottom();
    }
  }

  private onViewportAreaChanged(nextHeight: number): void {
    const prevHeight = this.viewportHeight;
    this.viewportHeight = nextHeight;
    if (prevHeight <= 0 || Math.abs(nextHeight - prevHeight) <= 1) return;
    if (this.focusedFieldId && this.focusedFieldId.length > 0) {
      if (nextHeight < prevHeight) {
        this.fieldScrolledAway = false;
        this.userScrollGesture = false;
      }
      if (!this.fieldScrolledAway) this.scheduleKeepFocusedFieldVisible();
    } else if (nextHeight < prevHeight && this.followReplies) {
      this.toBottom();
    }
  }

  private onContentAreaChanged(nextHeight: number): void {
    const grew = nextHeight > this.contentHeight + 4;
    this.contentHeight = nextHeight;
    if (this.focusedFieldId && this.focusedFieldId.length > 0) {
      if (grew) this.hasNewBelow = true;
      if (this.keyboardUp && !this.fieldScrolledAway) this.scheduleKeepFocusedFieldVisible();
    } else if (this.followReplies) {
      this.toBottom();
    } else if (grew) {
      this.hasNewBelow = true;
    }
  }

  private scheduleKeepFocusedFieldVisible(): void {
    clearTimeout(this.revealTimer);
    const targetField = this.focusedFieldId;
    const generation = this.scrollGeneration;
    this.revealTimer = setTimeout((): void => {
      if (generation !== this.scrollGeneration || this.focusedFieldId !== targetField || this.searching) return;
      this.keepFocusedFieldVisible();
    }, 16);
  }

  private keepFocusedFieldVisible(): void {
    if (!this.focusedFieldId || this.focusedFieldId.length === 0 || this.searching) return;
    const context = this.getUIContext();
    const components = context.getComponentUtils();
    const viewport = components.getRectangleById(`transcript:${encodeURIComponent(this.sessionId)}`);
    const target = components.getRectangleById(this.focusedFieldId);
    const nextY = scrollOffsetToShowField(
      this.scroller.currentOffset().yOffset,
      context.px2vp(viewport.windowOffset.y),
      context.px2vp(viewport.size.height),
      context.px2vp(target.windowOffset.y),
      context.px2vp(target.size.height),
    );
    if (nextY !== null) {
      this.revealingFocusedField = true;
      try {
        this.scroller.scrollTo({ xOffset: 0, yOffset: nextY });
      } finally {
        this.revealingFocusedField = false;
      }
    }
  }

  private isThreadRunning(): boolean {
    const status = this.store.activeThread.status;
    return status === 'running' || status === 'awaiting_permission';
  }

  /** Whether the plan shown is what the turn that runs works through. */
  private isPlanRunning(): boolean {
    return this.isThreadRunning() && this.store.activeThread.planOwnTurn === true;
  }

  /** When the running turn began, by this phone's clock; 0 when the computer did not say. */
  private turnStartedAt(): number {
    const at = this.store.activeThread.startedAt ?? 0;
    return at > 0 ? this.store.onPhoneClock(this.sessionId.split('/')[0], at) : 0;
  }

  private reachedPlanLimit(): UsageLimitsWindow | null {
    if (this.isThreadRunning() || !this.store.isLive(this.sessionId)) return null;
    return reachedPlanLimitForSession(this.store.usageLimitHosts, this.store.activeSummary, this.store.activeThread);
  }

  private activeAccountLabel(): string {
    const summary = this.store.activeSummary;
    if (summary === undefined) return '';
    return agentAccountLabel(this.store.usageLimitHosts, summary.hostId, summary.agentId);
  }

  private supportsSteeringNow(): boolean {
    const caps = this.store.agentCapabilitiesFor(this.resolvedHostId(), this.resolvedAgentId());
    return caps?.steering === true;
  }

  private editableEntryIdSet(): Set<string> {
    if (!this.store.isLive(this.sessionId)) return new Set<string>();
    const caps = this.store.agentCapabilitiesFor(this.resolvedHostId(), this.resolvedAgentId());
    const archived = this.store.activeSummary?.archivedAt !== undefined;
    return editableEntryIds(this.store.activeThread.entries, this.store.activeThread, caps, archived);
  }

  private startEditFromHere(entryId: string): void {
    const caps = this.store.agentCapabilitiesFor(this.resolvedHostId(), this.resolvedAgentId());
    const facts = computeEditFromFacts(this.store.activeThread.entries, this.store.activeThread, caps, entryId);
    if (facts === null) return;
    this.editFromTargetId = entryId;
    this.editFromFacts = facts;
    this.editFromError = '';
    if (!needsRewindConfirmation(facts)) {
      void this.confirmEditFromHere();
      return;
    }
    this.openSheet('editFromHere');
  }

  private async confirmEditFromHere(): Promise<void> {
    if (this.editFromBusy || this.editFromTargetId.length === 0) return;
    this.editFromBusy = true;
    this.editFromError = '';
    try {
      const res = await this.store.rewindSession(
        this.sessionId,
        this.editFromTargetId,
        this.store.activeDraft.text,
      );
      if (res !== null) {
        this.sheetOpen = false;
        this.activeSheetKind = 'none';
        this.editFromTargetId = '';
        this.editFromFacts = null;
        this.getUIContext().getFocusController().requestFocus('session-reply');
      }
    } catch (error) {
      this.editFromError = error instanceof Error ? error.message : String(error);
    } finally {
      this.editFromBusy = false;
    }
  }

  private async handlePutBack(): Promise<void> {
    try {
      await this.store.putBackRewound(this.sessionId);
    } catch {
      this.showToast(sessionStrings(this.strings.language).actionFailed);
    }
  }

  private async handleSwitchAgentSend(text: string, refs: ContentRefItem[]): Promise<boolean> {
    const targetAgent = this.switchingToAgentId;
    if (targetAgent.length === 0) return false;
    this.followToEnd();
    const ok = await this.store.switchSessionAgent(
      this.sessionId,
      targetAgent,
      text,
      {},
      this.switchSummarize,
      refs,
    );
    if (ok) {
      this.chooseSwitchAgent('', false);
    }
    return ok;
  }

  /** The agent the draft goes to is part of the draft, and is there again with it. */
  private chooseSwitchAgent(agentId: string, summarize: boolean): void {
    this.switchingToAgentId = agentId;
    this.switchSummarize = summarize;
    this.store.setDraftOptions(this.sessionId, agentId.length > 0 ? { agentId, summarize } : undefined);
  }

  private restoreSwitchChoice(): void {
    const saved = this.store.draftOptions(this.sessionId);
    const agentId = saved?.agentId ?? '';
    // Switched to it meanwhile, from here or another device.
    const stale = agentId.length === 0 || agentId === this.store.findSession(this.sessionId)?.agentId;
    this.switchingToAgentId = stale ? '' : agentId;
    this.switchSummarize = !stale && saved?.summarize === true;
  }

  private async refreshOutline(): Promise<void> {
    const targetSession = this.sessionId;
    const promise = this.store.fetchSessionOutline?.(targetSession);
    if (promise === undefined) return;
    const entries = await promise;
    if (this.sessionId === targetSession) {
      this.outlineEntries = entries;
    }
  }

  private jumpToOutlineEntry(entryId: string): void {
    this.findTargetEntryId = entryId;
    this.searchChanged();
  }

  private handleMentionQueryChange(query: string | null): void {
    clearTimeout(this.mentionSearchTimer);
    this.mentionSearchGen++;
    const gen = this.mentionSearchGen;
    if (query === null) {
      this.mentionSearching = false;
      this.pluginMentionGroups = [];
      return;
    }
    const hId = this.resolvedHostId();
    const folder = this.resolvedFolder();
    if (hId.length === 0) return;

    void this.store.refreshBrowserTabs(this.sessionId);
    void this.store.refreshSurfaces(hId);

    if (folder.length > 0 && this.mentionFilesFolder !== folder) {
      this.mentionFilesFolder = folder;
      void this.store.listProjectFiles(hId, folder).then((res): void => {
        if (this.mentionFilesFolder === folder) {
          this.mentionFiles = res.paths;
        }
      }).catch((): void => {});
    }

    this.mentionSearching = true;
    this.mentionSearchTimer = setTimeout((): void => {
      void this.runMentionSearch(gen, hId, query);
    }, 180);
  }

  private async runMentionSearch(gen: number, hostId: string, query: string): Promise<void> {
    try {
      const refs = this.store.pluginRefsByHost[hostId] ?? await this.store.refreshPluginRefs(hostId);
      if (gen !== this.mentionSearchGen) return;
      const withMentions = flattenPluginSources(refs);
      const groups: PluginMentionGroupResult[] = [];
      for (let i = 0; i < withMentions.length; i++) {
        const plugin = withMentions[i];
        for (let m = 0; m < plugin.mentions.length; m++) {
          const decl = plugin.mentions[m];
          const res = await this.store.searchPluginMentions(hostId, plugin.pluginId, decl.name, query);
          if (gen !== this.mentionSearchGen) return;
          if (res !== null && res.ok && res.items.length > 0) {
            groups.push({
              pluginId: plugin.pluginId,
              pluginTitle: plugin.title,
              sourceName: decl.name,
              sourceTitle: decl.title,
              items: res.items,
            });
          }
        }
      }
      if (gen === this.mentionSearchGen) {
        this.pluginMentionGroups = groups;
      }
    } finally {
      if (gen === this.mentionSearchGen) {
        this.mentionSearching = false;
      }
    }
  }

  private toggle(id: string): void {
    this.cancelSearch();
    this.followReplies = false;
    this.expandedKeys = this.expandedKeys.includes(id) ? this.expandedKeys.filter((key: string): boolean => key !== id)
      : this.expandedKeys.concat([id]);
  }

  private toggleCard(kind: ComposerCardKind): void {
    this.barMenu = 'none';
    if (this.card !== kind && kind === 'model') {
      // The room above the card cuts it short: the keyboard goes away while the menu is open.
      this.getUIContext().getFocusController().clearFocus();
    }
    animateTo({ duration: this.store.reduceMotion ? 0 : 150, curve: Curve.EaseOut }, () => {
      this.card = this.card === kind ? 'none' : kind;
    });
  }

  private toggleBarMenu(kind: SessionBarMenuKind): void {
    if (this.barMenu === kind) {
      this.barMenu = 'none';
      return;
    }
    this.getUIContext().getFocusController().clearFocus();
    this.card = 'none';
    this.syncPanelWatch();
    const hId = this.resolvedHostId();
    if (kind === 'panel' && hId.length > 0) {
      void this.store.refreshSurfaces(hId);
    }
    if (kind === 'session' && hId.length > 0) {
      if ((this.store.hostAgentsByHost[hId] ?? []).length === 0) {
        void this.store.refreshHostAgents(hId);
      }
      if (this.store.activeHost?.pushSupported === true && !this.store.canMuteHost(hId)) {
        void this.store.refreshHostNotifications(hId);
      }
    }
    animateTo({ duration: this.store.reduceMotion ? 0 : 140, curve: Curve.EaseOut }, () => {
      this.barMenu = kind;
    });
  }

  private closeBarMenu(): void {
    animateTo({ duration: this.store.reduceMotion ? 0 : 140, curve: Curve.EaseOut }, () => {
      this.barMenu = 'none';
    });
  }

  private openRemoveWorktree(): void {
    const summary = this.store.activeSummary;
    if (summary === undefined) return;
    const question = sessionWorktreeQuestion(this.store, this.sessionId, summary, this.strings.language);
    question.onRemoved = (text: string): void => {
      if (text.length > 0) this.showToast(text);
    };
    this.getUIContext().getFocusController().clearFocus();
    this.barMenu = 'none';
    askWorktreeRemoval(question);
  }

  private openSheet(kind: ActiveSheetKind): void {
    this.getUIContext().getFocusController().clearFocus();
    this.barMenu = 'none';
    this.card = 'none';
    this.activeSheetKind = kind;
    this.sheetOpen = true;
  }

  private openPanel(panel: SessionPanelKind): void {
    const hId = this.resolvedHostId();
    if (hId.length > 0) {
      AppStorage.setOrCreate(`kettu.lastPanel.${hId}`, panel);
    }
    if (this.onOpenWorkbench !== undefined) {
      this.closeBarMenu();
      this.onOpenWorkbench(panel);
      return;
    }
    if (panel === 'subSessions') {
      this.closeBarMenu();
      this.onSubSessions(this.sessionId, 'subSessions');
      return;
    }
    if (panel === 'changes') {
      this.seenChangesKey = this.currentChangesSignature();
    } else if (panel === 'artifacts') {
      this.seenArtifactsCount = this.projectArtifactsCount();
    }
    this.activePanel = panel;
    this.openSheet('panel');
  }

  private openSwarmPanel(): void {
    if (this.onOpenSwarm !== undefined) {
      this.onOpenSwarm();
      return;
    }
    if (this.onOpenWorkbench !== undefined) {
      this.onOpenWorkbench('board');
      return;
    }
    this.openPanel('board');
  }

  private openComputerPanel(): void {
    if (this.onOpenComputerPanel !== undefined) {
      this.onOpenComputerPanel();
      return;
    }
    if (this.onOpenWorkbench !== undefined) {
      this.onOpenWorkbench('surfaces');
      return;
    }
    this.openPanel('surfaces');
  }

  onExternalActionChanged(): void {
    const raw = this.externalActionSignal;
    if (raw.length === 0) return;
    const colon = raw.indexOf(':');
    const action = colon >= 0 ? raw.slice(colon + 1) : raw;
    if (action === 'sideChat') {
      this.openSheet('sideChat');
    } else if (action === 'outline') {
      this.openSheet('outline');
    } else if (action === 'findInSession') {
      this.startFinding();
    } else if (action === 'sessionInfo') {
      this.openSheet('info');
    } else if (action === 'focusComposer') {
      try {
        this.getUIContext().getFocusController().requestFocus('session-reply');
      } catch {
        // Ignore focus errors when composer is hidden or unmounted.
      }
    } else if (action === 'commands') {
      this.toggleCard('commands');
    }
  }

  private hasSwarmSession(): boolean {
    const rev = this.store.swarmRevision;
    if (rev < 0) return false;
    return this.store.hasSwarmFor(this.sessionId);
  }

  private swarmPendingApprovals(): SwarmPendingApproval[] {
    const rev = this.store.swarmRevision;
    if (rev < 0) return [];
    const fallback = workbenchSwarmCopy(this.strings.language).swarmApprovalFallbackTitle;
    return this.store.swarmApprovalsFor(this.sessionId, fallback, this.strings.language === 'zh-CN');
  }

  private swarmActivityCounts(): SwarmActivityCounts {
    const rev = this.store.swarmRevision;
    if (rev < 0) return { workingCount: 0, needsYouCount: 0 };
    return countSwarmActivity(
      this.store.swarmSnapshotFor(this.sessionId),
      this.swarmPendingApprovals(),
      this.store.swarmBadgeFor(this.sessionId),
    );
  }

  private swarmThreadMemberApprovals(): SwarmPendingApproval[] {
    if (this.isSubAgentSession() || !this.hasSwarmSession() || this.swarmPanelOpen) return [];
    const all = this.swarmPendingApprovals();
    const out: SwarmPendingApproval[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].sessionId !== this.sessionId) out.push(all[i]);
    }
    return out;
  }

  private openSwarmApproval(approval: SwarmPendingApproval): void {
    if (this.onOpenSwarmApproval !== undefined) {
      this.onOpenSwarmApproval(approval);
      return;
    }
    const snap = this.store.swarmSnapshotFor(this.sessionId);
    this.store.requestOpenSwarmApproval({
      swarmId: snap?.swarmId ?? this.store.swarmCoordinatorIdFor(this.sessionId) ?? this.sessionId,
      sessionId: approval.sessionId,
      entryId: approval.entryId,
      memberName: approval.memberName,
    });
    this.openSwarmPanel();
  }

  private supportsNativeBranches(): boolean {
    const id = this.resolvedAgentId().toLowerCase();
    return id === 'pi' || id.startsWith('pi-') || id.startsWith('pi_');
  }

  private canForkSession(): boolean {
    return this.store.canForkSession(this.resolvedHostId(), this.resolvedAgentId());
  }

  private hasGitProject(): boolean {
    const summary = this.store.activeSummary;
    if (summary === undefined) return false;
    return this.store.projectIsRepo(summary.hostId, summary.projectPath);
  }

  private openForkFlow(entryId: string = ''): void {
    this.closeBarMenu();
    this.forkTargetEntryId = entryId;
    this.forkChoiceOpen = true;
  }

  private otherViewers(): SessionViewer[] {
    return this.store.viewersForSession(this.sessionId);
  }

  private showsBotWorkHeaderPill(): boolean {
    return this.isBotWorkSession() && (this.store.activeSummary?.bot?.botId?.length ?? 0) > 0;
  }

  private showsAlsoOpenCapsule(): boolean {
    return !this.finding &&
      !planStripVisible(this.store.activeThread.plan ?? [], this.isPlanRunning()) &&
      !this.showsBotWorkHeaderPill() &&
      this.otherViewers().length > 0;
  }

  private activeBotName(): string {
    const botRef = this.store.activeSummary?.bot;
    if (botRef === undefined || botRef.botId.length === 0) return '';
    const homeHostId = botRef.homeHostId !== undefined && botRef.homeHostId.length > 0
      ? botRef.homeHostId : this.resolvedHostId();
    return this.store.botById(homeHostId, botRef.botId)?.name ?? '';
  }

  private hasAnotherOnlineHost(): boolean {
    const originHost = this.resolvedHostId();
    const hosts: HostSummary[] = this.store.hosts;
    for (let i = 0; i < hosts.length; i++) {
      if (hosts[i].id !== originHost && this.store.isHostConnected(hosts[i].id)) return true;
    }
    return false;
  }

  private isComputerUseLive(): boolean {
    if (!this.isThreadRunning() || !this.store.isLive(this.sessionId)) return false;
    const entries = this.store.activeThread.entries;
    const start = Math.max(0, entries.length - 12);
    for (let i = entries.length - 1; i >= start; i--) {
      const e = entries[i];
      if (e.kind === 'tool' && e.tool !== undefined) {
        const lower = e.tool.name.toLowerCase();
        if (lower.includes('computer') || lower.includes('desktop_screenshot') || lower.includes('screen_click')) {
          return true;
        }
      }
      if (e.kind === 'control_ask' && e.controlAsk?.surface === 'computer' && e.controlAsk.outcome === undefined) {
        return true;
      }
      if (e.kind === 'host_request' && e.hostRequest?.subjectKind === 'app' &&
        (e.hostRequest.answer === 'session' || e.hostRequest.answer === 'always')) {
        return true;
      }
    }
    return false;
  }

  private openArtifactById(artifactId: string): void {
    const hId = this.resolvedHostId();
    const match = this.store.artifacts.find((a: ArtifactSummary): boolean => a.hostId === hId && a.id === artifactId);
    if (match !== undefined) {
      this.openArtifactViewer(match);
    } else {
      this.openPanel('artifacts');
    }
  }

  private openLastPanel(): void {
    const hId = this.resolvedHostId();
    if (hId.length === 0) return;
    const saved = AppStorage.get<string>(`kettu.lastPanel.${hId}`);
    if (saved === 'files' || saved === 'changes' || saved === 'artifacts' ||
      saved === 'surfaces' || saved === 'board' || saved === 'subSessions' || saved === 'requests') {
      if (saved === 'surfaces' && !this.showSurfacesRow()) return;
      if (saved === 'subSessions' && this.isSubAgentSession()) return;
      this.openPanel(saved);
    }
  }

  private startRename(): void {
    this.renameDraft = this.store.activeSummary?.rawTitle ?? this.store.activeSummary?.title ?? '';
    this.renaming = true;
  }

  private finishRename(): void {
    if (!this.renaming) return;
    this.renaming = false;
    const trimmed = this.renameDraft.trim();
    const current = this.store.activeSummary?.rawTitle ?? this.store.activeSummary?.title ?? '';
    if (trimmed !== current) {
      void this.store.renameSession(this.sessionId, trimmed);
    }
  }

  private startFinding(): void {
    this.finding = true;
    this.findQuery = '';
    this.findMatches = [];
    this.findIndex = 0;
    this.findTargetEntryId = '';
  }

  private closeFinding(): void {
    clearTimeout(this.findTimer);
    this.finding = false;
    this.findQuery = '';
    this.findMatches = [];
    this.findIndex = 0;
    this.findTargetEntryId = '';
    this.cancelSearch();
  }

  private onFindQueryChange(value: string): void {
    this.findQuery = value;
    clearTimeout(this.findTimer);
    const trimmed = value.trim();
    if (trimmed.length < 2) {
      this.findMatches = [];
      this.findIndex = 0;
      this.findTargetEntryId = '';
      return;
    }
    const targetSession = this.sessionId;
    this.findTimer = setTimeout((): void => {
      void this.runSessionFind(targetSession, trimmed);
    }, 250);
  }

  private async runSessionFind(targetSession: string, query: string): Promise<void> {
    let matches: string[] = [];
    const remote = await this.store.findInSession(targetSession, query);
    if (targetSession !== this.sessionId || this.findQuery.trim() !== query) return;
    if (remote !== null) {
      const seen = new Set<string>();
      for (let i = 0; i < remote.matches.length; i++) {
        const eid = remote.matches[i].entryId;
        if (!seen.has(eid)) {
          seen.add(eid);
          matches.push(eid);
        }
      }
    } else {
      matches = findInLoadedEntries(this.store.activeThread.entries, query);
    }
    this.findMatches = matches;
    this.findIndex = 0;
    this.jumpToCurrentFindMatch();
  }

  private stepFind(delta: number): void {
    if (this.findMatches.length === 0) return;
    this.findIndex = Math.max(0, Math.min(this.findMatches.length - 1, this.findIndex + delta));
    this.jumpToCurrentFindMatch();
  }

  private jumpToCurrentFindMatch(): void {
    if (this.findMatches.length === 0) {
      this.findTargetEntryId = '';
      return;
    }
    const idx = this.findMatches.length - 1 - Math.min(this.findIndex, this.findMatches.length - 1);
    const entryId = this.findMatches[idx];
    if (entryId !== undefined && entryId.length > 0) {
      this.findTargetEntryId = entryId;
      this.searchChanged();
    }
  }

  private showToast(message: string): void {
    clearTimeout(this.toastTimer);
    this.toastMessage = message;
    this.toastTimer = setTimeout((): void => { this.toastMessage = ''; }, 2400);
  }

  private copyToClipboard(text: string, toast: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      void pasteboard.getSystemPasteboard().setData(data);
      this.showToast(toast);
    } catch { /* ignore */ }
  }

  private confirmDeleteSession(): void {
    const copy = sessionStrings(this.strings.language);
    const title = this.store.activeSummary?.title ?? copy.session;
    const hostName = this.store.activeHost?.name ?? this.store.activeSummary?.hostName ?? '';
    this.getUIContext().showAlertDialog({
      title: copy.deleteConfirmTitle,
      message: copy.deleteConfirmBody.replace('{title}', title).replace('{host}', hostName),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: copy.cancelButton,
        fontColor: this.palette.ink2,
        action: (): void => {},
      },
      secondaryButton: {
        value: copy.deleteButton,
        fontColor: this.palette.dangerStrong,
        action: (): void => {
          void this.store.deleteSession(this.sessionId).then((ok: boolean): void => {
            if (ok) this.onBack();
          });
        },
      },
    });
  }

  private async handleFork(): Promise<void> {
    const forked = await this.store.forkSession(this.sessionId);
    if (forked !== null && forked.length > 0) {
      this.onOpenSession(forked);
    }
  }

  private async handleDetachBotSession(): Promise<void> {
    const hId = this.resolvedHostId();
    const rawId = rawSessionIdOf(this.sessionId);
    if (hId.length === 0 || rawId.length === 0) return;
    const ok = await this.store.detachBotSession(hId, rawId);
    if (ok) {
      this.showToast(sessionStrings(this.strings.language).movedToRegularSessions);
    }
  }

  private quoteIntoComposer(answer: string): void {
    const quoted = answer.split('\n').map((line: string): string => `> ${line}`).join('\n');
    const existing = this.store.activeDraft.text;
    const combined = existing.trim().length > 0 ? `${quoted}\n\n${existing}` : `${quoted}\n\n`;
    this.store.setDraft(this.sessionId, combined);
  }

  private isSubAgentSession(): boolean {
    return (this.store.activeThread.origin ?? this.store.activeSummary?.origin) === 'subagent';
  }

  private activeSwarmMember(): SwarmSidebarMember | undefined {
    if (!this.isSubAgentSession() || this.store.swarmRevision < 0) return undefined;
    const parentId = this.parentSessionSummary()?.id ?? '';
    if (parentId.length === 0) return undefined;
    const members = this.store.swarmSidebarMembersFor(parentId);
    for (let i = 0; i < members.length; i++) {
      if (members[i].sessionId === this.sessionId || members[i].summary?.id === this.sessionId) {
        return members[i];
      }
    }
    return undefined;
  }

  private isBotWorkDirectRestricted(): boolean {
    return this.isBotWorkSession() && this.store.isBotWorkDirectRestricted(this.sessionId);
  }

  private hasBotWorkRestrictedPending(): boolean {
    if (!this.isBotWorkDirectRestricted()) return false;
    const all = waitingOpenRequests(
      this.store.activeThread.entries,
      this.store.workflowSuggestionsFor(this.sessionId),
    );
    for (let i = 0; i < all.length; i++) {
      if (isBotWorkHostRestrictedRequest(all[i].kind)) return true;
    }
    return false;
  }

  private openBotWorkFallbackChat(): void {
    const botRef = this.store.activeSummary?.bot;
    if (botRef === undefined || botRef.botId.length === 0) return;
    const homeHostId = botRef.homeHostId !== undefined && botRef.homeHostId.length > 0
      ? botRef.homeHostId : this.resolvedHostId();
    const bot = this.store.botById(homeHostId, botRef.botId);
    let chatId = 'main';
    if (bot !== undefined) {
      if (botRef.requestId !== undefined && botRef.requestId.length > 0) {
        const req = this.store.requestsForBot(homeHostId, bot.id)
          .find((r): boolean => r.id === botRef.requestId);
        const sourceSid = req?.escalatedSessionId ?? req?.source.sessionId;
        if (sourceSid !== undefined && sourceSid.length > 0) {
          const matched = botChatForSessionId(bot, sourceSid);
          if (matched !== undefined && !matched.archived) chatId = matched.id;
        }
      }
      if (chatId === 'main') {
        chatId = defaultBotChat(bot)?.id ?? 'main';
      }
    }
    this.onOpenBotChat(homeHostId, botRef.botId, chatId);
  }

  private pendingDockRequests(): OpenRequest[] {
    const reqs = dockOpenRequests(
      this.store.activeThread.entries,
      this.store.workflowSuggestionsFor(this.sessionId),
    );
    if (!this.isBotWorkDirectRestricted()) return reqs;
    return reqs.filter((r: OpenRequest): boolean => !isBotWorkHostRestrictedRequest(r.kind));
  }

  private dockSignature(): string {
    return this.pendingDockRequests().map((r: OpenRequest): string => r.id).join(',');
  }

  private isReplyingInstead(): boolean {
    const sig = this.dockSignature();
    return sig.length > 0 && this.suppressedDockSignature === sig;
  }

  private shouldShowRequestDock(): boolean {
    if (this.hideComposer || this.isSubAgentSession()) return false;
    if (this.store.activeThread.status === 'auth_required' || this.store.activeThread.heldOutside) return false;
    if (this.store.activeHost?.signal === 'offline') return false;
    if (this.pendingDockRequests().length === 0) return false;
    return !this.isReplyingInstead();
  }

  private resolvedAgentId(): string {
    return this.store.activeSummary?.agentId ?? this.store.activeThread.agentId ?? '';
  }

  private resolvedAgentName(): string {
    const id = this.resolvedAgentId();
    if (this.store.activeSummary !== undefined && this.store.activeSummary.agentName.length > 0) {
      return this.store.activeSummary.agentName;
    }
    return this.store.agentNameForHost(this.resolvedHostId(), id);
  }

  private resolvedHostName(): string {
    return this.store.activeHost?.name ?? this.store.activeSummary?.hostName ?? this.resolvedHostId();
  }

  private activeSessionProvider(): SessionProviderView | null {
    const _rev = this.store.providersRevision;
    void _rev;
    return this.store.effectiveSessionProvider(this.sessionId);
  }

  private baseSessionProvider(): SessionProviderView | null {
    const _rev = this.store.providersRevision;
    void _rev;
    return this.store.baseSessionProvider(this.sessionId);
  }

  private sessionBoundProviders(): BoundModelProvider[] {
    const _rev = this.store.providersRevision;
    void _rev;
    const hId = this.resolvedHostId();
    const aId = this.resolvedAgentId();
    if (hId.length === 0 || aId.length === 0) return [];
    return this.store.boundProviders(hId, aId);
  }

  private sessionOfficialDisabled(): boolean {
    const _rev = this.store.providersRevision;
    void _rev;
    const hId = this.resolvedHostId();
    const aId = this.resolvedAgentId();
    if (hId.length === 0 || aId.length === 0) return false;
    return this.store.isOfficialDisabled(hId, aId);
  }

  private sessionHasTurns(): boolean {
    if (this.store.activeThread.older !== undefined) return true;
    const entries = this.store.activeThread.entries;
    for (let i = 0; i < entries.length; i++) {
      if (entries[i].kind === 'user') return true;
    }
    return false;
  }

  private chosenModelWords(): ModelWords | null {
    return this.store.chosenModelWords(this.resolvedHostId(), this.resolvedAgentId(), this.activeSessionProvider(),
      this.store.activeThread.config ?? []);
  }

  private parentSessionSummary(): SessionSummary | undefined {
    const fromStore = this.store.parentSummaryOf?.(this.sessionId);
    if (fromStore !== undefined) return fromStore;
    const rawParent = this.store.activeSummary?.parentId ?? this.store.activeThread.parentId;
    if (rawParent === undefined || rawParent.length === 0) return undefined;
    const hId = this.resolvedHostId();
    if (hId.length === 0) return undefined;
    return this.store.findSession(`${hId}/${rawParent}`);
  }

  private currentGitStatus(): GitPanelStatus | undefined {
    return this.store.gitStatusFor(this.resolvedHostId(), this.resolvedFolder());
  }

  private currentChangesSignature(): string {
    const st = this.currentGitStatus();
    if (st === undefined || !st.hasRepo) return '';
    return `${st.changeCount}:${st.changes.insertions}:${st.changes.deletions}`;
  }

  private sessionArtifactsCount(): number {
    const hId = this.resolvedHostId();
    const rawId = rawSessionIdOf(this.sessionId);
    let count = 0;
    for (let i = 0; i < this.store.artifacts.length; i++) {
      const a: ArtifactSummary = this.store.artifacts[i];
      if (a.hostId === hId && a.sessionId === rawId) count++;
    }
    return count;
  }

  private projectArtifactsCount(): number {
    const hId = this.resolvedHostId();
    const proj = this.store.activeSummary?.projectPath || this.store.activeThread.projectPath || '';
    if (proj.length === 0) return this.sessionArtifactsCount();
    let count = 0;
    for (let i = 0; i < this.store.artifacts.length; i++) {
      const a: ArtifactSummary = this.store.artifacts[i];
      if (a.hostId === hId && a.project === proj) count++;
    }
    return count;
  }

  private panelHasNew(): boolean {
    const sig = this.currentChangesSignature();
    if (sig.length > 0 && this.seenChangesKey.length > 0 && this.seenChangesKey !== sig) {
      return true;
    }
    const artCount = this.projectArtifactsCount();
    if (this.seenArtifactsCount >= 0 && artCount !== this.seenArtifactsCount) {
      return true;
    }
    return false;
  }

  private showSurfacesRow(): boolean {
    const hId = this.resolvedHostId();
    return this.store.activeHost?.terminalAllowed === true ||
      this.store.hasDevicesForSession(hId, this.sessionId) ||
      this.store.browserTabsForSession(this.sessionId).length > 0;
  }

  private canAttach(): boolean {
    return this.store.activeHost?.signal === 'connected' && this.store.activeTiles.length < ATTACHMENT_COUNT && this.store.canUpload(this.store.activeSummary?.hostId ?? '');
  }

  private async pickAttachment(source: AttachmentSource): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      await this.store.pickFiles(this.sessionId, this.store.activeSummary?.hostId ?? '', source, context, this.strings.language);
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: (error as Error).message });
    }
  }

  private closeCard(): void {
    animateTo({ duration: this.store.reduceMotion ? 0 : 150, curve: Curve.EaseOut }, () => {
      this.card = 'none';
    });
  }

  private tightestLimit(): UsageLimitsCardWindow | null {
    const summary = this.store.activeSummary;
    if (!summary || !this.store.isLive(this.sessionId)) return null;
    const reading = usageLimitsForAgent(this.store.usageLimitHosts, summary.hostId, summary.agentId);
    if (reading.limits.length === 0) return null;
    const modelOption = (this.store.activeThread.config ?? []).find(
      (option: SessionConfig): boolean => option.category === 'model' && !isBooleanOption(option));
    return usageLimitsTightest(usageLimitsHolding(reading.limits, modelOption), Date.now());
  }

  private infoMetricsKey(): string {
    const usage = this.store.activeThread.usage;
    const running = this.store.activeThread.status === 'running' || this.store.activeThread.status === 'awaiting_permission';
    const mcpChanged = (this.store.activeThread.mcpChanged ?? []).join(',');
    return `${this.sessionId}:${usage?.used ?? 0}/${usage?.size ?? 0}/${usage?.autoCompactWindow ?? 0}/${usage?.pending === true}/${running}/${mcpChanged}`;
  }

  private compactNow(): void {
    this.sheetOpen = false;
    this.followToEnd();
    void this.store.sendMessage(this.sessionId, '/compact', 'send');
  }

  private async older(): Promise<void> {
    if (this.store.pageLoading || !this.store.isLive(this.sessionId)) return;
    this.cancelSearch();
    const generation = this.scrollGeneration;
    const sessionId = this.sessionId;
    const first = this.store.activeThread.entries[0]?.id;
    this.followReplies = false;
    const anchorHeight = this.contentHeight;
    const anchorOffset = this.scroller.currentOffset().yOffset;
    await this.store.loadOlder(this.sessionId);
    if (generation !== this.scrollGeneration || sessionId !== this.sessionId || first === this.store.activeThread.entries[0]?.id) return;
    clearTimeout(this.scrollTimer);
    this.scrollTimer = setTimeout((): void => {
      if (generation !== this.scrollGeneration) return;
      this.scroller.scrollTo({ xOffset: 0, yOffset: anchorOffset + this.contentHeight - anchorHeight });
    }, 16);
  }

  private collectThreadMediaItems(): MediaItem[] {
    const out: MediaItem[] = [];
    const entries: ThreadEntry[] = this.store.activeThread.entries;
    const projectPath = this.resolvedFolder();
    const blobs = this.store.sessionBlobsByKey;
    for (let i = 0; i < entries.length; i++) {
      const e = entries[i];
      const imgs = e.images ?? [];
      for (let j = 0; j < imgs.length; j++) {
        const key = `${this.sessionId}/${e.id}#${j}`;
        out.push({
          sourceKey: mediaCarriedSourceKey(key),
          canonicalKey: canonicalMediaFileKey(key),
          sourceKind: 'carried',
          mediaKind: 'image',
          name: `image-${j + 1}.png`,
          sessionId: this.sessionId,
          dataUrl: imgs[j],
          carriedKey: key,
        });
      }
      const imgBlobs = e.imageBlobs ?? [];
      for (let j = 0; j < imgBlobs.length; j++) {
        const b = imgBlobs[j];
        out.push({
          sourceKey: mediaBlobSourceKey(this.sessionId, b.hash),
          canonicalKey: canonicalMediaFileKey(`${this.sessionId}:${b.hash}`),
          sourceKind: 'blob',
          mediaKind: 'image',
          name: `image-${j + 1}.png`,
          sessionId: this.sessionId,
          blobHash: b.hash,
          mimeType: b.mimeType,
          dataUrl: blobs[`${this.sessionId}:${b.hash}`],
        });
      }
      if (e.tool !== undefined) {
        const tImgs = e.tool.images ?? [];
        for (let j = 0; j < tImgs.length; j++) {
          const key = `${this.sessionId}/${e.id}#tool-${j}`;
          out.push({
            sourceKey: mediaCarriedSourceKey(key),
            canonicalKey: canonicalMediaFileKey(key),
            sourceKind: 'carried',
            mediaKind: 'image',
            name: `${e.tool.name}-${j + 1}.png`,
            sessionId: this.sessionId,
            dataUrl: tImgs[j],
            carriedKey: key,
          });
        }
      }
      if (e.kind === 'assistant') {
        const pictures = this.store.webPicturesFor(this.sessionId);
        for (const picture of pictures.savedIn(e.id)) {
          const saved = pictures.stateOf(picture.address);
          if (saved !== undefined) out.push(webPictureItem(this.sessionId, picture, saved));
        }
      }
      if ((e.kind === 'assistant' || e.kind === 'user' || e.kind === 'session_message') && e.text && e.text.length > 0) {
        const hostId = this.resolvedHostId();
        const refs = extractMediaReferencesFromMarkdown(e.text, projectPath);
        for (let j = 0; j < refs.length; j++) {
          const ref = refs[j];
          if (ref.mediaKind === 'audio') continue;
          const baseName = mediaDisplayName(ref.path);
          const cached = ref.mediaKind === 'image'
            ? this.store.peekGalleryImage(hostId, projectPath, ref.path, this.sessionId)
            : undefined;
          out.push({
            sourceKey: mediaFileSourceKey(projectPath, ref.path, this.sessionId),
            canonicalKey: canonicalMediaFileKey(ref.path, projectPath),
            sourceKind: 'file',
            mediaKind: ref.mediaKind,
            name: baseName,
            projectPath,
            path: ref.path,
            sessionId: this.sessionId,
            dataUrl: cached?.dataUrl,
            mimeType: cached?.mimeType,
            width: cached?.width,
            height: cached?.height,
            size: cached?.size,
          });
        }
      }
    }
    return out;
  }

  private openMediaItem(tapped: MediaItem): void {
    const all = this.collectThreadMediaItems();
    const list = buildMediaViewerList(all, tapped, new Set<string>());
    this.mediaViewerItems = list;
    this.mediaViewerInitialKey = tapped.sourceKey;
    this.openSheet('media');
  }

  private openWebPicture(picture: WebPicture, copy: string): void {
    const saved = this.store.webPicturesFor(this.sessionId).stateOf(picture.address);
    if (saved !== undefined) this.openMediaItem(webPictureItem(this.sessionId, picture, saved, copy));
  }

  private openGalleryImage(rawPath: string): void {
    const hostId = this.resolvedHostId();
    const projectPath = this.resolvedFolder();
    const cached = this.store.peekGalleryImage(hostId, projectPath, rawPath, this.sessionId);
    const action = classifyLocalFileLink(rawPath, projectPath);
    if (action !== null && action.kind === 'media') {
      const mKind = action.mediaKind === 'video' ? 'video' : 'image';
      this.openMediaItem({
        sourceKey: mediaFileSourceKey(projectPath, action.path, this.sessionId),
        canonicalKey: canonicalMediaFileKey(action.path, projectPath),
        sourceKind: 'file',
        mediaKind: mKind,
        name: mediaDisplayName(action.path),
        projectPath,
        path: action.path,
        sessionId: this.sessionId,
        dataUrl: mKind === 'image' ? cached?.dataUrl : undefined,
        mimeType: cached?.mimeType,
        width: cached?.width,
        height: cached?.height,
        size: cached?.size,
      });
      return;
    }
    if (cached !== undefined) {
      this.openMediaItem({
        sourceKey: mediaFileSourceKey(projectPath, rawPath, this.sessionId),
        canonicalKey: canonicalMediaFileKey(rawPath, projectPath),
        sourceKind: 'file',
        mediaKind: 'image',
        name: mediaDisplayName(rawPath),
        projectPath,
        path: rawPath,
        sessionId: this.sessionId,
        dataUrl: cached.dataUrl,
        mimeType: cached.mimeType,
        width: cached.width,
        height: cached.height,
        size: cached.size,
      });
      return;
    }
    this.openLocalFileLink(rawPath);
  }

  private openLocalFileLink(rawPath: string): void {
    const projectPath = this.resolvedFolder();
    const action = classifyLocalFileLink(rawPath, projectPath);
    if (action === null) return;
    const baseName = mediaDisplayName(action.path);
    if (action.kind === 'media') {
      const mKind = action.mediaKind === 'video' ? 'video' : 'image';
      const cached = mKind === 'image'
        ? this.store.peekGalleryImage(this.resolvedHostId(), projectPath, action.path, this.sessionId)
        : undefined;
      this.openMediaItem({
        sourceKey: mediaFileSourceKey(projectPath, action.path, this.sessionId),
        canonicalKey: canonicalMediaFileKey(action.path, projectPath),
        sourceKind: 'file',
        mediaKind: mKind,
        name: baseName,
        projectPath,
        path: action.path,
        sessionId: this.sessionId,
        dataUrl: cached?.dataUrl,
        mimeType: cached?.mimeType,
        width: cached?.width,
        height: cached?.height,
        size: cached?.size,
      });
      return;
    }
    if (action.kind === 'audio') {
      this.audioPreviewPath = action.path;
      this.audioPreviewName = baseName;
      this.openSheet('audio');
      return;
    }
    if (action.kind === 'projectFile') {
      this.localPreviewPath = action.path;
      this.localPreviewLine = action.line ?? 0;
      this.openSheet('localFile');
      return;
    }
    this.showToast(this.strings.language === 'zh-CN' ? '无法在项目中预览此路径' : 'Cannot preview this file path');
  }

  private openDeliveredLink(url: string): void {
    if (parseGitHubPrUrl(url) !== null) {
      this.activePrUrl = url;
      this.openSheet('pr');
    } else if (/^https?:\/\//i.test(url)) {
      askLinkConfirmation(url);
    }
  }

  private openArtifactViewer(art: ArtifactSummary): void {
    this.viewingArtifact = art;
    this.openSheet('artifact');
  }

  private handoffPromptToComposer(prompt: string): void {
    const existing = this.store.activeDraft.text;
    const combined = existing.trim().length > 0 ? `${existing}\n\n${prompt}` : prompt;
    this.store.setDraft(this.sessionId, combined);
    this.sheetOpen = false;
  }

  /** Where each workflow's card and result go, worked out once for each change of the conversation. */
  private workflowPlacement(): WorkflowPlacement {
    const rows = this.store.conversation;
    const cards: WorkflowSuggestionItem[] | undefined = this.store.workflowSuggestionsBySession[this.sessionId];
    // While the computer has yet to list the suggestions, a card may still turn out to have started one.
    const reading = cards === undefined && this.store.threadError !== this.sessionId &&
      this.store.hostSignal(this.store.activeHost) === 'connected';
    if (this.placed === undefined || this.placedRows !== rows || this.placedCards !== cards || this.placedReading !== reading) {
      this.placedRows = rows;
      this.placedCards = cards;
      this.placedReading = reading;
      this.placed = placeWorkflows(this.store.activeThread.entries, (cardId: string): string | undefined => {
        const answer = cards?.find((card: WorkflowSuggestionItem): boolean => card.id === cardId)?.answer;
        if (answer === undefined) return reading ? undefined : '';
        return answer.kind === 'started' ? answer.taskId ?? '' : '';
      });
      const hidden = this.placed.hiddenEnds;
      this.shownRows = hidden.length === 0 ? rows : rows.filter((row: ConversationRow): boolean =>
        row.work || !hidden.includes(row.entries[0]?.id ?? ''));
    }
    return this.placed;
  }

  private visibleConversationRows(): ConversationRow[] {
    this.workflowPlacement();
    return this.shownRows;
  }

  private workflowPlaceOfRow(row: ConversationRow): WorkflowPlace | undefined {
    const entry = row.entries[0];
    if (entry?.taskDelivery !== undefined) return workflowPlaceOf(this.workflowPlacement(), entry.taskDelivery.taskId);
    if (entry?.workflowSuggestionId === undefined) return undefined;
    const answer = this.store.workflowSuggestionsBySession[this.sessionId]
      ?.find((card: WorkflowSuggestionItem): boolean => card.id === entry.workflowSuggestionId)?.answer;
    return answer?.kind === 'started' ? workflowPlaceOf(this.workflowPlacement(), answer.taskId ?? '') : undefined;
  }

  /**
   * What changed its height above what the user reads moves the text on screen by nothing. `edge` is the
   * bottom of a card, and the top of a picture, since what is below it is read while it comes.
   */
  private keepReadingPlace(edge: number, grew: number): void {
    if (this.followReplies || this.searching || this.touchActive) return;
    const context = this.getUIContext();
    const viewport = context.getComponentUtils().getRectangleById(`transcript:${encodeURIComponent(this.sessionId)}`);
    if (edge <= context.px2vp(viewport.windowOffset.y)) this.scroller.scrollBy(0, grew);
  }

  private isStoreBackedRow(row: ConversationRow): boolean {
    const entry = row.entries[0];
    if (entry === undefined) return false;
    const kind = entry.kind;
    if (kind === 'question') return entry.question !== undefined;
    if (kind === 'tool') return entry.workflowSuggestionId !== undefined;
    if (kind === 'unsupported') {
      return decisionEntryOf(entry) !== undefined;
    }
    return kind === 'permission' || kind === 'elicitation' || kind === 'device_access' ||
      kind === 'surface_access' || kind === 'host_request' || kind === 'control_ask' ||
      kind === 'project_mcp' || kind === 'project_hooks' || kind === 'mcp_change' ||
      kind === 'settings_change' || kind === 'memory' || kind === 'problem_report' ||
      kind === 'market_publish' || kind === 'genui' ||
      kind === 'remote_delegation' || kind === 'file_access' ||
      kind === 'decision' || kind === 'swarm_receipt' ||
      kind === 'bot_dispatch' || kind === 'bot_handoff' || kind === 'bot_change' ||
      kind === 'bot_receipt' || kind === 'bot_delivery' || kind === 'bot_notice' ||
      kind === 'bot_target_access' || kind === 'bot_ssh_access' || kind === 'bot_channel_reply' ||
      kind === 'bot_work_request' || kind === 'subagent' ||
      kind === 'routine_change' || kind === 'task_delivery' ||
      kind === 'ssh_access' || kind === 'ssh_exec' || kind === 'ssh_alert' ||
      kind === 'artifact' || kind === 'ref';
  }

  /** Who the picks of a step check name, by the agents and the models of the session's computer. */
  private stepPickNames(entry: ThreadEntry | undefined): StepPickName[] {
    const hostId = this.resolvedHostId();
    return (stepCheckDataOf(entry)?.picks ?? []).map((pick: StepCheckPickItem): StepPickName => ({
      agent: this.store.agentDisplayName(hostId, pick.agentId),
      model: pick.model !== undefined && pick.model.length > 0
        ? this.store.modelWordsFor(hostId, pick.agentId, pick.model) : undefined,
    }));
  }

  private nonDuplicateCarriedRefs(entry: ThreadEntry | undefined): CarriedContentRef[] {
    if (entry === undefined || entry.carriedRefs === undefined || entry.carriedRefs.length === 0) return [];
    const hasImages = (entry.images?.length ?? 0) > 0 || (entry.imageBlobs?.length ?? 0) > 0;
    const out: CarriedContentRef[] = [];
    for (let i = 0; i < entry.carriedRefs.length; i++) {
      const ref = entry.carriedRefs[i];
      if (ref.kind === 'image' && hasImages) continue;
      out.push(ref);
    }
    return out;
  }
  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      ThemeBackgroundLayer({
        region: 'thread',
        fallbackRegion: 'window',
        isDark: this.isDark,
        reduceMotion: this.store.reduceMotion,
      });
      Column() {
        if (!this.hideHeader) {
          SessionHeader({
            session: this.store.activeSummary,
            host: this.store.activeHost,
            projectIcon: this.store.activeSummary !== undefined
              ? this.store.projectIconFor(this.store.activeSummary.hostId, this.store.activeSummary.projectPath)
              : undefined,
            projectRepo: this.store.activeSummary !== undefined
              ? this.store.projectIsRepo(this.store.activeSummary.hostId, this.store.activeSummary.projectPath)
              : false,
            palette: this.palette,
            strings: this.strings,
            textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            showBack: this.showBackButton,
            showPanelButton: this.showPanelButton,
            displayTitle: this.store.activeSummary?.title ?? this.store.activeThread.title ?? '',
            isSubAgent: this.isSubAgentSession(),
            parentTitle: this.parentSessionSummary()?.title ?? '',
            openOn: this.otherViewers().length + 1,
            hideViewersInSubtitle: this.showsAlsoOpenCapsule(),
            waitingElsewhere: this.store.waitingElsewhereCount(this.sessionId),
            panelHasNew: this.panelHasNew(),
            renaming: this.renaming,
            renameDraft: this.renameDraft,
            finding: this.finding,
            findQuery: this.findQuery,
            findIndex: this.findIndex,
            findTotal: this.findMatches.length,
            hasSwarm: this.hasSwarmSession(),
            swarmWorkingCount: this.swarmActivityCounts().workingCount,
            swarmNeedsYouCount: this.swarmActivityCounts().needsYouCount,
            swarmPanelOpen: this.swarmPanelOpen,
            onBack: (): void => this.onBack(),
            onRetry: (): void => { void this.store.retrySession(this.sessionId); },
            onToggleSessionMenu: (): void => this.toggleBarMenu('session'),
            onTogglePanelMenu: (): void => {
              if (this.onOpenWorkbench !== undefined) {
                this.onOpenWorkbench();
              } else {
                this.toggleBarMenu('panel');
              }
            },
            onOpenLastPanel: (): void => this.openLastPanel(),
            onOpenSwarm: (): void => this.openSwarmPanel(),
            onToggleViewersMenu: (): void => this.toggleBarMenu('viewers'),
            onRenameChange: (val: string): void => { this.renameDraft = val; },
            onFinishRename: (): void => this.finishRename(),
            onFindQueryChange: (val: string): void => this.onFindQueryChange(val),
            onFindStep: (delta: number): void => this.stepFind(delta),
            onCloseFind: (): void => this.closeFinding(),
            onBarHeightChange: (h: number): void => { this.headerBarHeight = h; },
          });
        }
        if (!this.hideHeader && (this.showsBotWorkHeaderPill() || this.showsAlsoOpenCapsule())) {
          Row({ space: 8 }) {
            if (this.showsBotWorkHeaderPill()) {
              BotWorkHeaderPill({
                botName: this.activeBotName(),
                palette: this.palette,
                lang: this.strings.language,
                textSizeIndex: this.store.textSizeIndex,
                isDark: this.isDark,
                onTap: (): void => this.openBotWorkFallbackChat(),
              });
            } else if (this.showsAlsoOpenCapsule()) {
              AlsoOpenOnCapsule({
                viewers: this.otherViewers(),
                palette: this.palette,
                lang: this.strings.language,
                textSizeIndex: this.store.textSizeIndex,
                isDark: this.isDark,
                onTap: (): void => this.toggleBarMenu('viewers'),
              });
            }
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 4, bottom: 2 });
        }
        if (this.store.activeSummary?.routine !== undefined) {
          Column() {
            RoutineRunBanner({
              routineRef: this.store.activeSummary.routine,
              routineName: this.store.routineFor(this.resolvedHostId(), this.store.activeSummary.routine.routineId)?.name ?? '',
              palette: this.palette,
              lang: this.strings.language,
              isDark: this.isDark,
              onOpenRoutine: this.onOpenRoutine !== undefined
                ? (): void => {
                  const ref = this.store.activeSummary?.routine;
                  if (ref !== undefined && this.onOpenRoutine !== undefined) {
                    this.onOpenRoutine(this.resolvedHostId(), ref.routineId);
                  }
                }
                : undefined,
            });
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 6, bottom: 4 });
        }
        if (this.store.threadError === this.sessionId) {
          Row({ space: 8 }) {
            Text(this.strings.chatFailed).fontColor(this.palette.danger).layoutWeight(1);
            Button(this.strings.retry).height(32).fontColor(this.palette.control).backgroundColor(Color.Transparent)
              .onClick((): void => { void this.store.retrySession(this.sessionId); });
          }.padding(12).width('100%');
        }
        Stack({ alignContent: Alignment.Top }) {
          Scroll(this.scroller) {
            Column({ space: 16 }) {
              if (this.store.activeThread.older !== undefined) {
                Button(this.store.pageLoading ? sessionStrings(this.strings.language).loading : sessionStrings(this.strings.language).history)
                  .fontColor(this.palette.control).fontSize(scaledFont(13, this.store.textSizeIndex))
                  .backgroundColor(Color.Transparent).height(32).enabled(!this.store.pageLoading)
                  .onClick((): void => { void this.older(); });
              }
              if (this.store.readySession !== this.sessionId &&
                this.store.activeThread.entries.length === 0 && this.store.threadError === null) {
                TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20, reduceMotion: this.store.reduceMotion });
              }
              ForEach(this.visibleConversationRows(), (row: ConversationRow) => {
                if (row.work) {
                  WorkLine({
                    store: this.store,
                    keyId: row.id, entries: row.entries, times: this.store.toolTimes,
                    anchorId: `transcript:${encodeURIComponent(this.sessionId)}:${encodeURIComponent(row.id)}`,
                    expandedKeys: this.expandedKeys,
                    online: this.store.readySession === this.sessionId &&
                      this.store.activeHost?.connection !== 'offline',
                    palette: this.palette, language: this.strings.language,
                    textSizeIndex: this.store.textSizeIndex,
                    hostId: this.resolvedHostId(),
                    folder: this.resolvedFolder(),
                    sessionId: this.sessionId,
                    blobUrls: this.store.sessionBlobsByKey,
                    blobsRevision: this.store.sessionBlobsRevision,
                    onToggle: (id: string): void => this.toggle(id),
                    onUndoMemory: (entryId: string): Promise<void> => this.store.undoMemory(this.sessionId, entryId),
                    onOpenBotMemory: (): void => this.onOpenBotMemory(),
                    onEnsureBlob: (hash: string): void => this.store.ensureSessionBlob(this.sessionId, hash),
                    onHydrateEntry: (entryId: string): void => {
                      void this.store.hydrateToolEntry(this.sessionId, entryId);
                    },
                    onOpenMedia: (item: MediaItem): void => this.openMediaItem(item),
                  });
                } else if (this.isStoreBackedRow(row)) {
                  StoreThreadEntryView({
                    store: this.store,
                    sessionId: this.sessionId,
                    hostId: this.resolvedHostId(),
                    hostName: this.resolvedHostName(),
                    agentId: this.resolvedAgentId(),
                    agentName: this.resolvedAgentName(),
                    folder: this.resolvedFolder(),
                    running: this.store.activeThread.status === 'running' || this.store.activeThread.status === 'awaiting_permission',
                    answersInDock: this.shouldShowRequestDock(),
                    answersWait: this.cardsWait,
                    row, palette: this.palette, strings: this.strings, textSizeIndex: this.store.textSizeIndex,
                    anchorId: `transcript:${encodeURIComponent(this.sessionId)}:${encodeURIComponent(row.id)}`,
                    online: this.store.readySession === this.sessionId &&
                      this.store.activeHost?.connection !== 'offline',
                    isDark: this.isDark,
                    onResolvePermission: async (requestId: string, optionId: string, note?: string): Promise<void> => {
                      await this.store.resolvePermission(this.sessionId, requestId, optionId, note);
                    },
                    onSubmitQuestion: async (requestId: string, answers: QuestionAnswer[]): Promise<void> => {
                      await this.store.submitQuestion(this.sessionId, requestId, answers);
                    },
                    onOpenSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
                    onOpenBot: (hostId: string, botId: string): void => this.onOpenBot(hostId, botId),
                    onOpenBotTasks: (hostId: string, botId: string): void => this.onOpenBotTasks(hostId, botId),
                    onOpenNewBot: (hostId: string, prefill: NewBotPrefill): void => this.onOpenNewBot(hostId, prefill),
                    onOpenRoutine: this.onOpenRoutine,
                    onOpenTask: this.onOpenTask,
                    onOpenTaskDocument: this.onOpenTaskDocument,
                    stoppingWorkflow: this.stepActionBusy,
                    onStopWorkflow: (task: TaskSummary, view: TaskViewSummary | undefined): void => {
                      this.openStopWorkflowConfirm(task, view, false);
                    },
                    onOpenWorkflowChanges: (task: TaskSummary): void => this.handleOpenWorkflowChanges(task),
                    workflowEnd: this.workflowPlaceOfRow(row)?.end ?? '',
                    workflowBelow: this.workflowPlaceOfRow(row)?.below ?? false,
                    workflowPast: this.workflowPlaceOfRow(row)?.past ?? false,
                    onOpenWebLink: (url: string): void => this.openDeliveredLink(url),
                    onOpenFile: (path: string): void => this.openLocalFileLink(path),
                    onWorkflowResized: (top: number, grew: number): void => this.keepReadingPlace(top, grew),
                    onOpenArtifact: (art: ArtifactSummary): void => this.openArtifactViewer(art),
                    onOpenMedia: (item: MediaItem): void => this.openMediaItem(item),
                    onOpenMcpServer: this.onOpenMcpServer,
                    onOpenDecisionCompare: (decEntry: DecisionEntry, selectedOptionId: string): void => {
                      this.compareDecision = decEntry;
                      this.compareInitialOptionId = selectedOptionId;
                    },
                    onFieldFocus: (fieldId: string): void => this.onThreadFieldFocus(fieldId),
                    onFieldBlur: (fieldId: string): void => this.onThreadFieldBlur(fieldId),
                  });
                } else {
                  if (row.entries[0]?.kind === 'turn_end') {
                    EmptyReplyNotice({
                      store: this.store,
                      sessionId: this.sessionId,
                      endId: row.entries[0].id,
                      palette: this.palette,
                      strings: this.strings,
                    });
                  }
                  ThreadEntryView({
                    row, palette: this.palette, strings: this.strings, textSizeIndex: this.store.textSizeIndex,
                    isDark: this.isDark,
                    sessionId: this.sessionId,
                    hostId: this.resolvedHostId(),
                    hostName: this.resolvedHostName(),
                    agentName: this.resolvedAgentName(),
                    online: this.store.readySession === this.sessionId &&
                      this.store.activeHost?.connection !== 'offline',
                    canFork: this.canForkSession(),
                    pickNames: this.stepPickNames(row.entries[0]),
                    blobUrls: this.store.sessionBlobsByKey,
                    blobsRevision: this.store.sessionBlobsRevision,
                    onEnsureBlob: (hash: string): void => this.store.ensureSessionBlob(this.sessionId, hash),
                    canEdit: row.entries[0]?.kind === 'user' && this.editableEntryIdSet().has(row.entries[0].id),
                    takeoverAgentName: row.entries[0]?.takeover !== undefined
                      ? this.store.agentNameForHost(this.resolvedHostId(), row.entries[0].takeover.agentId)
                      : '',
                    onEditFromHere: (entryId: string): void => this.startEditFromHere(entryId),
                    onForkFromEntry: (entryId: string): void => this.openForkFlow(entryId),
                    onOpenSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
                    onOpenLocalLink: (rawPath: string): void => this.openLocalFileLink(rawPath),
                    onOpenGalleryImage: (rawPath: string): void => this.openGalleryImage(rawPath),
                    galleryLoader: this.store.galleryLoaderFor(
                      this.resolvedHostId(),
                      this.resolvedFolder(),
                      this.sessionId,
                    ),
                    threadRefs: this.threadRefs,
                    webPictures: this.store.webPicturesFor(this.sessionId),
                    onOpenWebPicture: (picture: WebPicture, copy: string): void => this.openWebPicture(picture, copy),
                    onWebPictureResized: (top: number, grew: number): void => this.keepReadingPlace(top, grew),
                    onOpenMedia: (item: MediaItem): void => this.openMediaItem(item),
                    onOpenPullRequestUrl: (url: string): void => {
                      this.activePrUrl = url;
                      this.openSheet('pr');
                    },
                    anchorId: `transcript:${encodeURIComponent(this.sessionId)}:${encodeURIComponent(row.id)}`,
                    searchTarget: this.searchRowId === row.id,
                  });
                  if ((row.entries[0]?.kind === 'user' || row.entries[0]?.kind === 'assistant') &&
                    row.id === row.entries[0].id &&
                    this.nonDuplicateCarriedRefs(row.entries[0]).length > 0) {
                    Column() {
                      ThreadCarriedRefsView({
                        store: this.store,
                        hostId: this.resolvedHostId(),
                        sessionId: this.sessionId,
                        projectPath: this.resolvedFolder(),
                        refs: this.nonDuplicateCarriedRefs(row.entries[0]),
                        palette: this.palette,
                        language: this.strings.language,
                        textSizeIndex: this.store.textSizeIndex,
                        onOpenMedia: (item: MediaItem): void => this.openMediaItem(item),
                      });
                    }
                    .width('100%')
                    .padding({ left: row.entries[0].kind === 'user' ? 59 : 0 })
                    .alignItems(row.entries[0].kind === 'user' ? HorizontalAlign.End : HorizontalAlign.Start);
                  }
                }
              }, (row: ConversationRow): string => `${row.id}:${row.revision}`);
              if (this.store.activeThread.status === 'running' || this.store.activeThread.status === 'awaiting_permission') {
                RunStatusLine({
                  status: this.store.activeThread.status, entries: this.store.activeThread.entries,
                  startedAt: this.turnStartedAt(), tokens: this.store.activeThread.tokensUsed ?? 0,
                  palette: this.palette, language: this.strings.language, textSizeIndex: this.store.textSizeIndex,
                });
              }
              if (this.swarmThreadMemberApprovals().length > 0) {
                SwarmThreadApprovalRows({
                  approvals: this.swarmThreadMemberApprovals(),
                  palette: this.palette,
                  language: this.strings.language,
                  textSizeIndex: this.store.textSizeIndex,
                  onOpenApproval: (approval: SwarmPendingApproval): void => this.openSwarmApproval(approval),
                });
              }
              if (this.store.activeThread.error) {
                Text(this.store.activeThread.error).fontColor(this.palette.danger).fontSize(scaledFont(14, this.store.textSizeIndex))
                  .width('100%');
              }
            }.width('100%').alignItems(HorizontalAlign.Start)
              .padding({
                left: THREAD_HORIZONTAL_INSET_VP,
                right: THREAD_HORIZONTAL_INSET_VP,
                top: planStripVisible(this.store.activeThread.plan ?? [], this.isPlanRunning()) ? 52 : 16,
                bottom: 18,
              })
              .onAreaChange((_old: Area, next: Area): void => this.onContentAreaChanged(Number(next.height)));
          }.id(`transcript:${encodeURIComponent(this.sessionId)}`).width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
            .onAreaChange((_old: Area, next: Area): void => this.onViewportAreaChanged(Number(next.height)))
            .onTouch((event: TouchEvent): void => this.onTranscriptTouch(event))
            .onWillScroll((_x: number, y: number, state: ScrollState, source: ScrollSource): void | OffsetResult =>
              this.willScroll(y, state, source))
            .onDidScroll((_x: number, y: number, state: ScrollState): void => this.didScroll(y, state))
            .onScrollStop((): void => this.onScrollStopped());
          Column().width('100%').height(18)
            .linearGradient({ angle: 180, colors: [[this.palette.app, 0], ['#00' + this.palette.app.substring(1), 1]] })
            .hitTestBehavior(HitTestMode.None);

          // Floating centered Liquid Glass PlanStrip capsule overlaid at top of transcript
          PlanStrip({
            steps: this.store.activeThread.plan ?? [],
            palette: this.palette,
            isDark: this.isDark,
            textSizeIndex: this.store.textSizeIndex,
            running: this.isPlanRunning(),
            label: sessionStrings(this.strings.language).plan,
          });

          // Trailing-edge outline scrubber for long threads (`sessions.outline`)
          if (this.outlineEntries.length >= 4) {
            Column() {
              OutlineScrubber({
                entries: this.outlineEntries,
                palette: this.palette,
                language: this.strings.language,
                textSizeIndex: this.store.textSizeIndex,
                isDark: this.isDark,
                onJump: (entryId: string): void => this.jumpToOutlineEntry(entryId),
              });
            }
            .width('100%')
            .height('100%')
            .alignItems(HorizontalAlign.End)
            .justifyContent(FlexAlign.Center)
            .hitTestBehavior(HitTestMode.Transparent);
          }

          if (!this.followReplies && !(this.focusedFieldId.length > 0 && this.keyboardUp)) {
            Column() {
              Blank();
              Stack({ alignContent: Alignment.TopEnd }) {
                Button() {
                  KettuIcon({ icon: 'chevron-down', iconSize: 20, tint: this.palette.ink });
                }
                .width(36)
                .height(36)
                .type(ButtonType.Circle)
                .backgroundColor(this.palette.subtle)
                .border({ width: 0.5, color: this.palette.line })
                .accessibilityText(sessionStrings(this.strings.language).bottom)
                .onClick((): void => {
                  this.followToEnd();
                });
                if (this.hasNewBelow || this.pendingDockRequests().length > 0) {
                  Circle()
                    .width(9)
                    .height(9)
                    .fill(this.palette.attDot)
                    .border({ width: 1.5, color: this.palette.app })
                    .offset({ x: 1, y: -1 });
                }
              }
              .margin({ bottom: 7 });
            }.height('100%').hitTestBehavior(HitTestMode.Transparent);
          }
        }.width('100%').layoutWeight(1);
        if (this.isComputerUseLive()) {
          Column() {
            ComputerUseLiveBanner({
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              isDark: this.isDark,
              onOpen: (): void => this.openComputerPanel(),
            });
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 4, bottom: 4 });
        }
        if (this.store.sessionIssue.length > 0) {
          Text(this.store.sessionIssue === 'draft' ? sessionStrings(this.strings.language).draftFailed :
            this.store.sessionIssue === 'delivery' ? sessionStrings(this.strings.language).deliveryUnknown :
            this.store.sessionIssue === 'unsure' ? this.unsureWords() :
            this.store.sessionIssue === 'send' ? this.strings.sendFailed : sessionStrings(this.strings.language).actionFailed)
            .fontColor(this.store.sessionIssue === 'unsure' ? this.palette.warning : this.palette.danger).fontSize(scaledFont(13, this.store.textSizeIndex))
            .padding({ left: 16, right: 16, top: 6, bottom: 2 }).width('100%');
        }
        // In the column, so it stands above whatever the bar is: the composer or a question card of any height.
        // Not while typing: the keyboard leaves little room, and a note in a question card has to stay in sight.
        if (this.botWork !== undefined && !this.keyboardUp) {
          Column() {
            BotLiveWorkStrip({
              request: this.botWork!,
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              reduceMotion: this.store.reduceMotion,
              activeCount: this.botWorkCount,
              onTap: (): void => this.onOpenBotWork(),
            });
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 4, bottom: 6 });
        }
        if (!this.hideComposer && this.isSubAgentSession()) {
          SubagentBar({
            store: this.store,
            sessionId: this.sessionId,
            session: this.store.activeSummary,
            thread: this.store.activeThread,
            online: this.store.isLive(this.sessionId),
            clockOffset: this.store.onPhoneClock(this.sessionId.split('/')[0], 0),
            palette: this.palette,
            strings: this.strings,
            textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            swarmMember: this.activeSwarmMember(),
            onStop: (): void => { void this.store.sessionAction(this.sessionId, 'cancel'); },
            onOpenInfo: (): void => this.openSheet('info'),
          });
        } else if (this.store.activeSummary && this.store.activeThread.status === 'auth_required') {
          Column({ space: 8 }) {
            Text(sessionStrings(this.strings.language).signInTitle.replace('{agent}', this.store.activeSummary.agentName))
              .fontSize(scaledFont(16, this.store.textSizeIndex)).fontWeight(FontWeight.Medium).fontColor(this.palette.ink);
            Text(sessionStrings(this.strings.language).signInHistory)
              .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink3);
            Text(sessionStrings(this.strings.language).signInOnHost.replace('{host}', this.store.activeSummary.hostName)
              .replace('{agent}', this.store.activeSummary.agentName))
              .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink);
          }.width('100%').alignItems(HorizontalAlign.Start)
            .padding({ left: 16, right: 16, top: 16, bottom: 16 + this.bottomInset })
            .backgroundColor(this.palette.card);
        } else if (this.store.activeSummary !== undefined && this.store.activeSummary.archivedAt !== undefined) {
          ArchivedBar({
            online: this.store.isHostConnected(this.store.activeSummary.hostId),
            busy: false,
            palette: this.palette,
            lang: this.strings.language,
            textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion,
            onRestore: (): void => {
              const sid = this.sessionId;
              const title = this.store.activeSummary?.title ?? projectStrings(this.strings.language).untitledSession;
              void this.store.unarchiveSession(sid).then((ok: boolean): void => {
                if (ok) {
                  const ps = projectStrings(this.strings.language);
                  this.store.showToast(
                    ps.restoredOneToast.replace('{title}', title),
                    ps.undo,
                    (): void => { void this.store.archiveSession(sid); },
                    'undo',
                  );
                }
              });
            },
            onDelete: (): void => {
              const sid = this.sessionId;
              void this.store.deleteSession(sid).then((ok: boolean): void => {
                if (ok) this.onBack();
              });
            },
          });
        } else if (this.store.activeSummary && this.store.activeHost?.signal === 'offline') {
          Column() {
            AwayBar({
              hostName: this.store.activeSummary.hostName,
              offlineSince: this.store.hostOfflineSince[this.resolvedHostId()] ?? 0,
              hasOtherHost: this.hasAnotherOnlineHost(),
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              onContinueElsewhere: (): void => this.openSheet('delegate'),
            });
          }
          .width('100%')
          .padding({ bottom: this.bottomInset });
        } else if (this.store.activeThread.heldOutside) {
          Text(sessionStrings(this.strings.language).terminalHeld)
            .width('100%').padding({ left: 16, right: 16, top: 16, bottom: 16 + this.bottomInset }).fontColor(this.palette.ink3).fontSize(scaledFont(14, this.store.textSizeIndex));
        } else if (this.shouldShowRequestDock()) {
          Column() {
            RequestDock({
              store: this.store,
              sessionId: this.sessionId,
              hostId: this.resolvedHostId(),
              hostName: this.resolvedHostName(),
              agentName: this.resolvedAgentName(),
              folder: this.resolvedFolder(),
              requests: this.pendingDockRequests(),
              online: this.store.isLive(this.sessionId),
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              isDark: this.isDark,
              hideReplyInstead: this.isBotWorkSession(),
              arrival: this.dockPlace.entry,
              onReplyInstead: (): void => {
                this.suppressedDockSignature = this.dockSignature();
                this.syncDockPlace();
              },
              onOpenRequest: (entryId: string): void => this.jumpToOutlineEntry(entryId),
              onOpenDecisionCompare: (decEntry: DecisionEntry, selectedOptionId: string): void => {
                this.compareDecision = decEntry;
                this.compareInitialOptionId = selectedOptionId;
              },
            });
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 4, bottom: 10 + this.bottomInset });
        } else if (this.isBotWorkSession()) {
          Column({ space: 0 }) {
            if (this.hasBotWorkRestrictedPending()) {
              Column() {
                Row({ space: 9 }) {
                  Column()
                    .width(7)
                    .height(7)
                    .borderRadius(3.5)
                    .backgroundColor(this.palette.attDot);
                  Text(botV2Strings(this.strings.language).botWorkRestrictedBanner)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .layoutWeight(1)
                    .maxLines(2);
                  if (this.store.activeSummary?.bot?.botId !== undefined &&
                    this.store.activeSummary.bot.botId.length > 0) {
                    Button(botV2Strings(this.strings.language).answerInBotChat, { type: ButtonType.Normal })
                      .height(32)
                      .padding({ left: 10, right: 10 })
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.primaryInk)
                      .backgroundColor(this.palette.primaryBg)
                      .borderRadius(10)
                      .onClick((): void => this.openBotWorkFallbackChat());
                  }
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .backgroundColor(this.palette.attTint)
                .borderRadius(14)
                .border({ width: 0.8, color: this.palette.attRing })
                .alignItems(VerticalAlign.Center);
              }
              .width('100%')
              .padding({ left: 12, right: 12, bottom: 4 });
            }
            BotWorkReadOnlyBar({
              store: this.store,
              sessionId: this.sessionId,
              summary: this.store.activeSummary,
              thread: this.store.activeThread,
              online: this.store.isLive(this.sessionId),
              palette: this.palette,
              lang: this.strings.language,
              isDark: this.isDark,
              onStop: (): void => { void this.store.sessionAction(this.sessionId, 'cancel'); },
              onTellBot: (hId: string, bId: string, cId: string, quote: string): void =>
                this.onOpenBotChat(hId, bId, cId, quote),
              onOpenSession: (fid: string): void => this.onOpenSession(fid),
            });
          }
          .width('100%');
        } else if (this.shouldShowStepTaskDock() && this.stepTaskView() !== undefined) {
          Column() {
            TaskDock({
              taskView: this.stepTaskView()!,
              hostId: this.resolvedHostId(),
              hostOnline: this.store.isHostConnected(this.resolvedHostId()),
              busy: this.stepActionBusy,
              palette: this.palette,
              lang: this.strings.language,
              isDark: this.isDark,
              textSizeIndex: this.store.textSizeIndex,
              currentSessionId: this.sessionId,
              arrival: this.dockPlace.entry,
              onFold: (): void => {
                this.stepDockFolded = true;
                this.syncDockPlace();
              },
              onReview: (roundId: string, approve: boolean, note?: string): void => {
                const tid = this.stepTaskId();
                if (tid.length > 0) {
                  void this.runStepTaskAction((): Promise<TaskViewSummary> =>
                    this.store.reviewTaskRound(this.resolvedHostId(), tid, roundId, approve, note));
                }
              },
              onAnswer: (roundId: string, outcome: string, note?: string): void => {
                const tid = this.stepTaskId();
                if (tid.length > 0) {
                  void this.runStepTaskAction((): Promise<TaskViewSummary> =>
                    this.store.answerTaskStep(this.resolvedHostId(), tid, roundId, outcome, note));
                }
              },
              onRetryStep: (stepId: string, note?: string): void => {
                const tid = this.stepTaskId();
                if (tid.length > 0) {
                  void this.runStepTaskAction((): Promise<TaskViewSummary> =>
                    this.store.retryTaskStep(this.resolvedHostId(), tid, stepId, note));
                }
              },
              onCancelTask: (): void => {
                const view = this.stepTaskView();
                const task = view?.summary ?? this.stepTaskSummary();
                if (task !== undefined) {
                  this.openStopWorkflowConfirm(task, view, true, this.stepIdForSession());
                }
              },
              onOpenSession: (sid: string): void => this.onOpenSession(sid),
              onOpenDocument: (artifactId: string, version: number, title: string): void => {
                if (this.onOpenTaskDocument !== undefined) {
                  this.onOpenTaskDocument(this.resolvedHostId(), artifactId, version, title);
                }
              },
            });
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 4, bottom: 10 + this.bottomInset });
        } else if (!this.hideComposer && this.store.activeSummary !== undefined) {
          if (this.reachedPlanLimit() !== null) {
            Column() {
              RateLimitCard({
                store: this.store,
                hostId: this.resolvedHostId(),
                fullSessionId: this.sessionId,
                agentId: this.resolvedAgentId(),
                agentName: this.resolvedAgentName(),
                accountLabel: this.activeAccountLabel(),
                limit: this.reachedPlanLimit()!,
                continuesAt: this.continueCancelledLocally ? 0 : (sessionContinuesAtOf(this.sessionId) ?? 0),
                palette: this.palette,
                lang: this.strings.language,
                textSizeIndex: this.store.textSizeIndex,
                onSwitchAgent: (): void => this.toggleBarMenu('session'),
                onViewUsage: (): void => this.onOpenUsage(this.resolvedHostId()),
                onContinueCancelled: (): void => { this.continueCancelledLocally = true; },
              });
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 4, bottom: 4 });
          }
          if (this.isReplyingInstead()) {
            Row({ space: 6 }) {
              Column()
                .width(7)
                .height(7)
                .borderRadius(3.5)
                .backgroundColor(this.palette.attDot);
              Text(requestStrings(this.strings.language).waitingForYou)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .layoutWeight(1);
              Text(requestStrings(this.strings.language).backToRequest)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control)
                .onClick((): void => {
                  this.dockPlace.ask();
                  this.suppressedDockSignature = '';
                });
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .backgroundColor(this.palette.attTint)
            .border({ width: { top: 0.5 }, color: this.palette.attRing });
          }
          if (this.isStepSession() && this.stepDockFolded && this.stepActionableNeeds().length > 0) {
            Row({ space: 6 }) {
              KettuIcon({ icon: 'alert-circle', iconSize: 14, tint: this.palette.danger });
              Text(workflowCopy(this.strings.language).stuckHeading.replace('{step}', this.stepDisplayName()))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
              Text(workflowCopy(this.strings.language).stuckBackToCard)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control)
                .onClick((): void => {
                  this.dockPlace.ask();
                  this.stepDockFolded = false;
                  this.syncDockPlace();
                });
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .backgroundColor(this.palette.dangerTint)
            .border({ width: { top: 0.5 }, color: this.palette.dangerBorder });
          }
          ComposerBar({
            cardInset: this.splitDetail ? THREAD_HORIZONTAL_INSET_VP : 0,
            hint: this.composerHint(),
            runsWorkflow: this.runsOwnWorkflow(),
            stepHoldKind: this.stepRowKind(),
            stepHoldStepName: this.stepDisplayName(),
            stepHoldCanSkip: this.skippableStepId().length > 0,
            stepHoldCanUndo: this.justSkippedTask()?.status === 'running',
            stepHoldNextName: this.nameSinceSkip(),
            onStepSkip: (): void => this.handleSkipStep(),
            onStepUndoSkip: (): void => this.handleUndoSkip(),
            onStepOpenNext: (): void => this.openStepSinceSkip(),
            stepHoldCanReturn: this.stepHoldBarState()?.canReturnToOrigin ?? false,
            stepHoldBusy: this.stepActionBusy,
            onStepKeepGoing: (): void => this.handleStepKeepGoing(),
            onStepStopWorkflow: (): void => this.handleStepStopWorkflowDirect(),
            onStepReturnToOrigin: (): void => this.returnToOriginIfAvailable(),
            editor: this.editor,
            onWriting: (writing: boolean): void => {
              this.writing = writing;
              this.onWriting(writing);
            },
            session: this.store.activeSummary, thread: this.store.activeThread, host: this.store.activeHost,
            clockOffset: this.store.onPhoneClock(this.sessionId.split('/')[0], 0),
            projectIcon: this.store.activeSummary !== undefined
              ? this.store.projectIconFor(this.store.activeSummary.hostId, this.store.activeSummary.projectPath)
              : undefined,
            projectRepo: this.store.activeSummary !== undefined
              ? this.store.projectIsRepo(this.store.activeSummary.hostId, this.store.activeSummary.projectPath)
              : false,
            activeProvider: this.activeSessionProvider(),
            modelWords: this.chosenModelWords(),
            officialDisabled: this.sessionOfficialDisabled(),
            hasUsableProvider: this.sessionBoundProviders().length > 0,
            items: this.store.activeTiles,
            canAttach: this.canAttach(),
            onRemoveAttachment: (key: string): void => this.store.removeAttachment(this.sessionId, key),
            onPasteAttachment: (text: string): boolean => this.store.attachPaste(this.sessionId,
              this.store.activeSummary?.hostId ?? '', text, this.strings.language),
            draft: this.store.activeDraft, queuedSend: this.store.queuedSend,
            palette: this.palette, strings: this.strings, textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion,
            online: this.store.isLive(this.sessionId),
            canSend: this.store.canSend(this.sessionId),
            openCard: this.card,
            limitPercent: this.tightestLimit()?.percent ?? -1,
            limitLabel: this.tightestLimit() !== null ? usageLimitsBarName(this.tightestLimit()!.limit, this.strings.language) : '',
            limitLevel: this.tightestLimit()?.level ?? 'ok',
            limitReached: this.tightestLimit()?.reached === true,
            planLimitDisplayMode: this.store.planLimitDisplayMode,
            returnToSend: this.store.returnToSend,
            runningSendMode: this.store.runningSendMode,
            supportsSteering: this.supportsSteeringNow(),
            promptSuggestionsEnabled: this.store.hostPromptSuggestionsEnabled(this.resolvedHostId()),
            switchingToAgentId: this.switchingToAgentId,
            switchingToAgentName: this.switchingToAgentId.length > 0
              ? this.store.agentNameForHost(this.resolvedHostId(), this.switchingToAgentId)
              : '',
            switchSummarize: this.switchSummarize,
            mentionFiles: this.mentionFiles,
            browserTabs: this.store.browserTabsForSession(this.sessionId),
            sessionTerminals: this.store.sessionTerminalsByHost[this.resolvedHostId()] ?? [],
            sessionDevices: this.store.sessionDevicesByHost[this.resolvedHostId()] ?? [],
            pluginMentionGroups: this.pluginMentionGroups,
            mentionSearching: this.mentionSearching,
            onDraft: (text: string): void => this.store.setDraft(this.sessionId, text),
            onTyped: (text: string): void => this.store.typeDraft(this.sessionId, text),
            onRefs: (refs: ContentRefItem[]): void => this.store.setDraftRefs(this.sessionId, refs),
            onSend: (text: string, action: 'send' | 'now' | 'deny', refs: ContentRefItem[]): Promise<boolean> => {
              this.followToEnd();
              return this.store.sendMessage(this.sessionId, text, action, refs);
            },
            onSwitchAgentSend: (text: string, refs: ContentRefItem[]): Promise<boolean> =>
              this.handleSwitchAgentSend(text, refs),
            onCancelSwitchAgent: (): void => {
              this.chooseSwitchAgent('', false);
            },
            onToggleSwitchSummarize: (): void => {
              this.chooseSwitchAgent(this.switchingToAgentId, !this.switchSummarize);
            },
            onPutBack: (): Promise<void> => this.handlePutBack(),
            onAttachProjectFile: async (path: string): Promise<void> => {
              const folder = this.resolvedFolder();
              if (folder.length > 0) {
                await this.store.attachProjectFile(this.sessionId, folder, path);
              }
            },
            onMentionQueryChange: (query: string | null): void => this.handleMentionQueryChange(query),
            onStop: (): Promise<void> => this.store.sessionAction(this.sessionId, 'cancel'),
            onQueue: (item: QueuedMessage, action: 'sendNow' | 'edit' | 'remove'): Promise<void> =>
              this.store.queueAction(this.sessionId, item, action),
            onRemoveHeld: (id: string): void => { void this.store.removeHeld(this.sessionId, id); },
            onResume: (): Promise<void> => this.store.sessionAction(this.sessionId, 'resumeQueue'),
            onCardToggle: (kind: ComposerCardKind): void => this.toggleCard(kind),
            onOpenInfo: (): void => this.openSheet('info'),
            suppressLimitTab: this.reachedPlanLimit() !== null,
            onCompactBeforeSend: async (): Promise<void> => {
              await this.store.sendMessage(this.sessionId, '/compact', 'send');
            },
            onGeometry: (geometry: ComposerGeometry): void => {
              this.geometry = geometry;
            },
          });
        } else if (this.botWork !== undefined) {
          // No bar, as when the app starts with the computer away: the strip keeps clear of the screen's edge.
          Column().width('100%').height(this.bottomInset);
        }
      }.width('100%').height('100%').backgroundColor(this.palette.app)
        .onTouch((event: TouchEvent): void => {
          if (event.type === TouchType.Up) this.editor.stopEditing();
        });

      // Floating liquid-glass dropdown menus from the top session bar (`...`, title, eye badge).
      if (!this.hideHeader) {
        SessionBarMenuLayer({
          menu: this.barMenu,
          topOffset: this.headerBarHeight + 2,
          bottomClearance: (this.hideComposer ? 24 : 136) + this.bottomInset,
          sessionId: this.sessionId,
          summary: this.store.activeSummary,
          thread: this.store.activeThread,
          host: this.store.activeHost,
          hostSessions: this.store.allHostSessions(this.resolvedHostId()),
          parentSession: this.parentSessionSummary(),
          agentDisplayName: this.store.agentNameForHost(
            this.resolvedHostId(), this.store.activeThread.agentId || this.store.activeSummary?.agentId || ''),
          modelWords: this.chosenModelWords(),
          hostAgents: this.store.hostAgentsByHost[this.resolvedHostId()] ?? [],
          viewers: this.store.viewersForSession(this.sessionId),
          gitStatus: this.currentGitStatus(),
          sessionArtifactsCount: this.sessionArtifactsCount(),
          projectArtifactsCount: this.projectArtifactsCount(),
          surfaceNames: this.store.surfaceNamesForSession(this.resolvedHostId(), this.sessionId),
          showSurfaces: this.showSurfacesRow(),
          canFork: this.canForkSession(),
          canMute: this.store.canMuteHost(this.resolvedHostId()),
          isMuted: this.store.isSessionMuted(this.sessionId),
          hasBot: this.store.activeSummary?.bot?.botId !== undefined &&
            this.store.botById(this.resolvedHostId(), this.store.activeSummary.bot.botId) !== undefined,
          outlineCount: this.outlineEntries.length,
          supportsBranches: this.supportsNativeBranches(),
          supportsSidebarPins: this.store.hostSupportsSidebarPins(this.resolvedHostId()),
          showComputerPinPlace: this.store.showsComputerPinPlace(),
          canStopWorkflow: this.canStopWorkflowInMenu(),
          skipLabel: this.skipMenuLabel(),
          skipDetail: this.skipMenuDetail(),
          canFinishEarly: canFinishTaskEarly(this.leaveOutView()?.summary),
          onSkipStep: (): void => this.handleSkipStep(),
          onFinishEarly: (): void => this.handleFinishEarly(),
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.store.textSizeIndex,
          isDark: this.isDark,
          onClose: (): void => this.closeBarMenu(),
          onOpenPanel: (panel: SessionPanelKind): void => this.openPanel(panel),
          onOpenFind: (): void => this.startFinding(),
          onOpenOutline: (): void => this.openSheet('outline'),
          onOpenBranches: (): void => this.openSheet('branches'),
          onOpenExport: (): void => this.openSheet('export'),
          onOpenDelegate: (): void => this.openSheet('delegate'),
          onOpenSideChat: (): void => this.openSheet('sideChat'),
          onOpenInfo: (): void => this.openSheet('info'),
          onStartRename: (): void => this.startRename(),
          onPickPinScope: (scope: PinScope | null): void => {
            const s = this.store.activeSummary;
            const hostId = this.resolvedHostId();
            const target: PinTarget = {
              kind: 'session',
              hostId,
              hostName: this.store.hostById(hostId)?.name ?? s?.hostName ?? '',
              title: s?.title ?? '',
              sessionId: this.sessionId,
              isScratch: s !== undefined && (s.scratch === true || s.projectPath.length === 0),
              currentScope: s !== undefined ? effectiveSessionPinScope(s.pinnedAt, s.pinScope) : null,
              outOfView: true,
            };
            void executePinChoice(this.store, target, scope, this.strings.language, this.getUIContext());
          },
          onFork: (): void => this.openForkFlow(''),
          onNewSubSession: (): void => this.onSubSessions(this.sessionId, 'newSubSession'),
          onToggleUnread: (): void => {
            const nextUnread = this.store.activeSummary?.unread !== true;
            void this.store.markSessionUnread(this.sessionId, nextUnread);
          },
          onToggleMute: (): void => {
            const nextMuted = !this.store.isSessionMuted(this.sessionId);
            void this.store.toggleSessionMutedAction(this.sessionId, nextMuted, this.strings.language);
          },
          onOpenPullRequest: (url: string): void => {
            this.activePrUrl = url;
            this.openSheet('pr');
          },
          onStop: (): void => { void this.store.sessionAction(this.sessionId, 'cancel'); },
          onRetry: (): void => { void this.store.sessionAction(this.sessionId, 'retry'); },
          onCopyResumeCommand: (cmd: string): void => {
            this.copyToClipboard(cmd, sessionStrings(this.strings.language).copiedResumeCommand);
          },
          onCopySessionId: (rawId: string): void => {
            this.copyToClipboard(rawId, sessionStrings(this.strings.language).copiedSessionId);
          },
          onRemoveWorktree: (): void => this.openRemoveWorktree(),
          onArchive: (): void => {
            void archiveSessionWithPinUndo(this.store, this.sessionId, this.strings.language);
            this.onBack();
          },
          onStopWorkflow: (): void => this.handleMenuStopWorkflow(),
          onDelete: (): void => this.confirmDeleteSession(),
          onOpenBotChat: (botId: string): void => this.onOpenBot(this.resolvedHostId(), botId),
          onDetachBotSession: (): void => { void this.handleDetachBotSession(); },
          onOpenParentSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
          onSwitchAgent: (agentId: string): void => {
            this.chooseSwitchAgent(agentId, false);
            this.getUIContext().getFocusController().requestFocus('session-reply');
          },
        });
      }

      // The floating menu cards over the page, right at their buttons, as on the new session page.
      ComposerMenuLayer({
        canAttach: this.canAttach(),
        botChatCeiling: this.botChatCeiling,
        modeFooterNote: this.modeFooterNote,
        modeFooterActionTitle: this.modeFooterActionTitle,
        onModeFooterAction: (): void => this.onModeFooterAction(),
        onPickAttachment: (source: AttachmentSource): void => { void this.pickAttachment(source); },
        card: this.card,
        geometry: this.geometry,
        palette: this.palette,
        strings: this.strings,
        textSizeIndex: this.store.textSizeIndex,
        isDark: this.isDark,
        topBarHeight: this.topInset + 52,
        host: this.store.activeHost,
        onlineHosts: [],
        agents: this.store.activeSummary !== undefined ? [{
          id: this.store.activeSummary.agentId,
          name: this.store.activeSummary.agentName,
          account: this.store.agentAccount(this.resolvedHostId(), this.store.activeSummary.agentId),
        }] : [],
        agentId: this.store.activeSummary?.agentId ?? '',
        config: this.store.activeThread.config ?? [],
        boundProviders: this.sessionBoundProviders(),
        hostProviders: this.store.providersForHost(this.resolvedHostId()),
        activeProvider: this.activeSessionProvider(),
        baseProvider: this.baseSessionProvider(),
        officialDisabled: this.sessionOfficialDisabled(),
        hasTurns: this.sessionHasTurns(),
        commands: this.store.activeThread.commands ?? [],
        onPick: (id: string, value: string | boolean): void => {
          void this.store.setConfig(this.sessionId, id, value);
        },
        onPickProvider: (provider: SessionProviderView | null, officialModelId?: string): void => {
          void this.store.setSessionProvider(this.sessionId, provider, officialModelId);
        },
        onPickCommand: (command: SessionCommand): void => {
          this.store.setDraft(this.sessionId, `/${command.name} ${this.store.activeDraft.text}`);
        },
        onClose: (): void => this.closeCard(),
      });

      // Fork choice modal (new worktree vs same worktree)
      if (this.forkChoiceOpen) {
        ForkChoiceSheet({
          store: this.store,
          hostId: this.resolvedHostId(),
          fullSessionId: this.sessionId,
          entryId: this.forkTargetEntryId,
          hasGitProject: this.hasGitProject(),
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          onForked: (newFullId: string): void => {
            this.forkChoiceOpen = false;
            this.forkTargetEntryId = '';
            this.onOpenSession(newFullId);
          },
          onDismiss: (): void => {
            this.forkChoiceOpen = false;
            this.forkTargetEntryId = '';
          },
        });
      }

      // Fullscreen visual decision comparison modal (Swipe / Side-by-side / Flip)
      if (this.compareDecision !== null) {
        DecisionCompareSheet({
          store: this.store,
          hostId: this.resolvedHostId(),
          fullSessionId: this.sessionId,
          entry: this.compareDecision,
          initialOptionId: this.compareInitialOptionId,
          online: this.store.isLive(this.sessionId),
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          isDark: this.isDark,
          onDismiss: (): void => {
            this.compareDecision = null;
            this.compareInitialOptionId = '';
          },
          onOpenArtifact: (artifactId: string): void => {
            this.compareDecision = null;
            this.compareInitialOptionId = '';
            this.openArtifactById(artifactId);
          },
          onAnswered: (): void => {
            this.compareDecision = null;
            this.compareInitialOptionId = '';
          },
        });
      }

      // Floating confirmation toast pill at top
      if (this.toastMessage.length > 0) {
        Column() {
          Row({ space: 8 }) {
            KettuIcon({ icon: 'check-circle', iconSize: 16, tint: this.palette.ok });
            Text(this.toastMessage)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.toastInk)
              .maxLines(2);
          }
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius(20)
          .backgroundColor(this.palette.toast)
          .shadow({ radius: 16, color: '#33000000', offsetY: 6 })
          .margin({ top: this.headerBarHeight + 10, left: 20, right: 20 });
          Blank();
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None);
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.sheetOpen, this.ActiveSheet, {
      height: (this.activeSheetKind === 'threadRef' || (this.activeSheetKind === 'info' && this.isSubAgentSession()))
        ? SheetSize.FIT_CONTENT : SheetSize.LARGE,
      dragBar: true,
      showClose: false,
      backgroundColor: this.palette.card,
      onDisappear: (): void => {
        this.sheetOpen = false;
        this.activeSheetKind = 'none';
      },
    });
  }

  @Builder
  private ActiveSheet() {
    if (this.activeSheetKind === 'info' && this.isSubAgentSession()) {
      SubagentInfoSheet({
        store: this.store,
        sessionId: this.sessionId,
        session: this.store.activeSummary,
        thread: this.store.activeThread,
        palette: this.palette,
        strings: this.strings,
        isDark: this.isDark,
        swarmMember: this.activeSwarmMember(),
        onClose: (): void => { this.sheetOpen = false; },
      });
    } else if (this.activeSheetKind === 'info') {
      ContextSheet({
        store: this.store,
        sessionId: this.sessionId,
        modelWords: this.chosenModelWords(),
        metricsKey: this.infoMetricsKey(),
        palette: this.palette,
        strings: this.strings,
        isDark: this.isDark,
        onClose: (): void => { this.sheetOpen = false; },
        onCompact: (): void => this.compactNow(),
        onOpenUsage: (hostId: string): void => this.onOpenUsage(hostId),
        onManageMcp: (hostId: string): void => {
          if (this.onManageMcp !== undefined) this.onManageMcp(hostId);
        },
        onOpenMcpServer: (hostId: string, serverId: string): void => {
          if (this.onOpenMcpServer !== undefined) this.onOpenMcpServer(hostId, serverId);
        },
      });
    } else if (this.activeSheetKind === 'sideChat') {
      SideChatSheet({
        store: this.store,
        sessionId: this.sessionId,
        palette: this.palette,
        strings: this.strings,
        isDark: this.isDark,
        onClose: (): void => { this.sheetOpen = false; },
        onQuoteToComposer: (answer: string): void => this.quoteIntoComposer(answer),
      });
    } else if (this.activeSheetKind === 'panel') {
      SessionPanelSheet({
        store: this.store,
        panel: this.activePanel,
        sessionId: this.sessionId,
        palette: this.palette,
        strings: this.strings,
        isDark: this.isDark,
        onClose: (): void => { this.sheetOpen = false; },
        onOpenSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
        onHandoffToComposer: (prompt: string): void => this.handoffPromptToComposer(prompt),
      });
    } else if (this.activeSheetKind === 'editFromHere' && this.editFromFacts !== null) {
      EditFromHereSheet({
        facts: this.editFromFacts,
        agentId: this.resolvedAgentId(),
        modelName: this.store.activeSummary?.model ?? '',
        cache: this.store.activeThread.usage?.cache ?? this.store.activeSummary?.cache,
        clockOffset: this.store.onPhoneClock(this.sessionId.split('/')[0], 0),
        busy: this.editFromBusy,
        errorText: this.editFromError,
        palette: this.palette,
        language: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        onConfirm: (): void => { void this.confirmEditFromHere(); },
        onCancel: (): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
        },
      });
    } else if (this.activeSheetKind === 'pr') {
      PullRequestPreviewSheet({
        store: this.store,
        hostId: this.resolvedHostId(),
        prUrl: this.activePrUrl,
        palette: this.palette,
        strings: this.strings,
        isDark: this.isDark,
        onClose: (): void => { this.sheetOpen = false; },
        onCopied: (): void => this.showToast(sessionStrings(this.strings.language).sideChatCopied),
      });
    } else if (this.activeSheetKind === 'media') {
      MediaViewerSheet({
        store: this.store,
        hostId: this.resolvedHostId(),
        items: this.mediaViewerItems,
        initialSourceKey: this.mediaViewerInitialKey,
        zh: this.strings.language === 'zh-CN',
        palette: this.palette,
        onClose: (): void => { this.sheetOpen = false; },
        onShowInFiles: (_path: string): void => {
          this.activePanel = 'files';
          this.activeSheetKind = 'panel';
        },
      });
    } else if (this.activeSheetKind === 'threadRef' && this.threadRefTarget !== null) {
      ThreadRefDetailsSheet({
        store: this.store,
        target: this.threadRefTarget,
        directory: this.threadRefs,
        palette: this.palette,
        language: this.strings.language,
        isDark: this.isDark,
        onOpen: (): void => {
          if (this.threadRefTarget !== null) this.openThreadRef(this.threadRefTarget);
        },
        onClose: (): void => { this.sheetOpen = false; },
      });
    } else if (this.activeSheetKind === 'audio') {
      Column({ space: 14 }) {
        AudioClipView({
          store: this.store,
          hostId: this.resolvedHostId(),
          projectPath: this.resolvedFolder(),
          filePath: this.audioPreviewPath,
          sessionId: this.sessionId,
          displayName: this.audioPreviewName,
          palette: this.palette,
          zh: this.strings.language === 'zh-CN',
        });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 20, bottom: 28 })
      .backgroundColor(this.palette.card);
    } else if (this.activeSheetKind === 'localFile') {
      LocalFilePreviewSheet({
        store: this.store,
        hostId: this.resolvedHostId(),
        projectPath: this.resolvedFolder(),
        relativePath: this.localPreviewPath,
        focusLine: this.localPreviewLine,
        zh: this.strings.language === 'zh-CN',
        palette: this.palette,
        onClose: (): void => { this.sheetOpen = false; },
      });
    } else if (this.activeSheetKind === 'outline') {
      SessionOutlineSheet({
        store: this.store,
        hostId: this.resolvedHostId(),
        fullSessionId: this.sessionId,
        entries: this.store.activeThread.entries,
        online: this.store.isLive(this.sessionId),
        palette: this.palette,
        lang: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        onJumpToEntry: (entryId: string): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
          this.jumpToOutlineEntry(entryId);
        },
        onDismiss: (): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
        },
      });
    } else if (this.activeSheetKind === 'branches') {
      SessionBranchesSheet({
        store: this.store,
        hostId: this.resolvedHostId(),
        fullSessionId: this.sessionId,
        running: this.isThreadRunning(),
        online: this.store.isLive(this.sessionId),
        palette: this.palette,
        lang: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        onSwitched: (): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
          void this.store.retrySession(this.sessionId);
        },
        onDismiss: (): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
        },
      });
    } else if (this.activeSheetKind === 'export') {
      SessionExportSheet({
        fullSessionId: this.sessionId,
        title: this.store.activeSummary?.title ?? this.store.activeThread.title ?? '',
        agentName: this.resolvedAgentName(),
        hostName: this.resolvedHostName(),
        projectName: this.store.activeSummary?.projectName ?? '',
        entries: this.store.activeThread.entries,
        palette: this.palette,
        lang: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        onDismiss: (): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
        },
      });
    } else if (this.activeSheetKind === 'delegate') {
      SessionDelegateSheet({
        store: this.store,
        originHostId: this.resolvedHostId(),
        originFullSessionId: this.sessionId,
        summary: this.store.activeSummary,
        thread: this.store.activeThread,
        palette: this.palette,
        lang: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        onDelegated: (newFullId: string): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
          this.onOpenSession(newFullId);
        },
        onDismiss: (): void => {
          this.sheetOpen = false;
          this.activeSheetKind = 'none';
        },
      });
    } else if (this.activeSheetKind === 'artifact' && this.viewingArtifact !== null) {
      ArtifactViewerPage({
        store: this.store,
        art: this.viewingArtifact,
        palette: this.palette,
        language: this.strings.language,
        isDark: this.isDark,
        onClose: (): void => { this.sheetOpen = false; },
      });
    }
  }
}
