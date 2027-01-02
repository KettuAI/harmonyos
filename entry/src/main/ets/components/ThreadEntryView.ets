import { pasteboard } from '@kit.BasicServicesKit';
import {
  canonicalMediaFileKey,
  decisionEntryOf,
  FILE_ACCESS_TOOL,
  isKettuDividerEvent,
  isKettuInlineEvent,
  kettuEventOf,
  mediaCarriedSourceKey,
  openRequestFromEntry,
  stepCheckDataOf,
  stepTime,
  swarmReceiptOf,
  unknownEntryKindOf,
} from '@kettu/kit';
import type {
  ArtifactSummary,
  AttachmentRecord,
  CompactionStatus,
  ComputerAppChoice,
  ControlAskAnswer,
  ConversationRow,
  DecisionEntry,
  DeviceAccessChoice,
  ElicitationFormValue,
  GenUiStateMap,
  ImageBlobRef,
  MarketPublishDecision,
  MarketPublishVisibility,
  McpChangeDecision,
  MediaItem,
  ProblemReportOutcome,
  ProjectHooksChoice,
  ProjectMcpChoice,
  QuestionAnswer,
  QuestionResult,
  RemoteDelegationEntry,
  SettingsChangeDecision,
  SiteAccessChoice,
  SurfaceAccessChoice,
  TaskSummary,
  TaskViewSummary,
  ThreadEntry,
  WebPicture,
  WorkflowSuggestionItem,
  WorkflowSuggestionReply,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ReplyGalleryLoader } from '../state/ReplyGalleryCache';
import type { ThreadRefDirectory } from '../state/ThreadRefDirectory';
import type { WebPictures } from '../state/WebPictures';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { compactionLabel, sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import type { NewBotPrefill } from '../theme/BotV2Strings';
import { ANSWER_WAIT_OPACITY } from './AnswerSwitch';
import {
  ControlAskCard,
  ControlNoteDivider,
  DeviceAccessCard,
  FileAccessCard,
  HostRequestCard,
  SurfaceAccessCard,
} from './AccessRequestCards';
import { ApprovalCard } from './ApprovalCard';
import { RoutineChangeCard } from './RoutineChangeCards';
import { BotChangeCard, BotDispatchCard, BotHandoffRow } from './BotThreadCards';
import {
  BotChannelReplyCard,
  BotDeliveryCard,
  BotEventLine,
  BotNoticeCard,
  BotReceiptCard,
  BotSshAccessCard,
  BotTargetAccessCard,
  BotWorkRequestCard,
} from './BotThreadCardsV2';
import { ChangesCard } from './ChangesCard';
import { DecisionThreadCard } from './DecisionCards';
import { ElicitationCard } from './ElicitationCards';
import { MarkdownText } from './MarkdownText';
import { PlanApprovalCard } from './PlanApprovalCard';
import { ProblemReportCard, PublishCard } from './PublishReportCards';
import { QuestionCard } from './QuestionCard';
import { SshAccessCard, SshAlertCard, SshExecCard } from './SshSessionCards';
import { ThreadSubagentCard } from './SubagentViews';
import {
  McpChangeCard,
  MemoryProposalCard,
  PluginDenialLine,
  ProjectHooksCard,
  ProjectMcpCard,
  SettingsChangeCard,
} from './SystemRequestCards';
import { TakeoverLine } from './TakeoverLine';
import {
  KettuDividerRow,
  KettuEventLine,
  RemoteDelegationEntryCard,
  StepCheckCard,
  TurnFooter,
  UnknownEntryCard,
} from './ThreadParityCards';
import type { StepPickName } from './ThreadParityCards';
import {
  ThreadArtifactCard,
  ThreadCarriedRefsView,
  ThreadGitLine,
  ThreadSessionMessageCard,
} from './ThreadRichCards';
import { showAppToast } from './ToastOverlay';
import { TurnDots } from './TurnDots';
import { GenUiCard, WorkflowSuggestionCard } from './WorkflowGenUiCards';
import { WorkflowRunCard } from './WorkflowRunCard';

@Component
export struct ThreadEntryView {
  @Prop row: ConversationRow;
  @Prop anchorId: string = '';
  @Prop @Watch('revealSearchHit') searchTarget: boolean = false;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @Prop canEdit: boolean = false;
  @Prop canFork: boolean = false;
  @Prop online: boolean = true;
  @Prop hostName: string = '';
  @Prop agentName: string = '';
  @Prop takeoverAgentName: string = '';
  @Prop sessionId: string = '';
  @Prop hostId: string = '';
  @Prop isSubagentSession: boolean = false;
  @Prop parentAgentName: string = '';
  /** The names for the picks of a step check. */
  @Prop pickNames: StepPickName[] = [];
  @Prop blobUrls: Record<string, string> = {};
  @Prop blobsRevision: number = 0;
  onEditFromHere: (entryId: string) => void = () => {};
  onForkFromEntry: (entryId: string) => void = () => {};
  onEnsureBlob: (hash: string) => void = () => {};
  onOpenLocalLink?: (rawTarget: string) => void;
  onOpenGalleryImage?: (path: string) => void;
  galleryLoader?: ReplyGalleryLoader;
  threadRefs?: ThreadRefDirectory;
  webPictures?: WebPictures;
  onOpenWebPicture: (picture: WebPicture, copy: string) => void = () => {};
  onWebPictureResized: (topBefore: number, grew: number) => void = () => {};
  onOpenMedia?: (item: MediaItem) => void;
  onOpenSession?: (fullSessionId: string) => void;
  onOpenPullRequestUrl?: (url: string) => void;
  @State expanded: boolean = false;
  @State canExpand: boolean = false;
  @State private userBubbleAvailableWidthVp: number = 0;

  aboutToAppear(): void {
    this.revealSearchHit();
    this.requestBlobs();
  }

  private requestBlobs(): void {
    const blobs = this.row?.entries?.[0]?.imageBlobs ?? [];
    for (let i = 0; i < blobs.length; i++) {
      if (this.blobUrls[`${this.sessionId}:${blobs[i].hash}`] === undefined) {
        this.onEnsureBlob(blobs[i].hash);
      }
    }
  }

  private resolvedImages(): string[] {
    const out: string[] = (this.row.entries[0]?.images ?? []).slice();
    const blobs = this.row.entries[0]?.imageBlobs ?? [];
    for (let i = 0; i < blobs.length; i++) {
      const url = this.blobUrls[`${this.sessionId}:${blobs[i].hash}`];
      if (url !== undefined && url.length > 0) out.push(url);
    }
    return out;
  }

  private pendingBlobs(): ImageBlobRef[] {
    const blobs = this.row.entries[0]?.imageBlobs ?? [];
    const out: ImageBlobRef[] = [];
    for (let i = 0; i < blobs.length; i++) {
      if (this.blobUrls[`${this.sessionId}:${blobs[i].hash}`] === undefined) {
        out.push(blobs[i]);
      }
    }
    return out;
  }

  revealSearchHit(): void {
    if (this.searchTarget) this.expanded = true;
  }

  private copyUserText(): void {
    const raw = this.row.entries[0]?.text ?? '';
    if (raw.length === 0) return;
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, raw);
      void board.setData(data).then((): void => {
        showAppToast(this.strings.actionCopied, 'copy');
      }).catch((): void => {});
    } catch {
      // Clipboard unavailable.
    }
  }

  @Builder
  private UserBubbleMenu() {
    Menu() {
      MenuItem({ content: sessionStrings(this.strings.language).sideChatCopy })
        .onClick((): void => { this.copyUserText(); });
      if (this.canEdit && this.row.entries[0] !== undefined) {
        MenuItem({ content: sessionStrings(this.strings.language).editFromHereAction })
          .onClick((): void => {
            const targetId = this.row.entries[0]?.id ?? '';
            if (targetId.length > 0) this.onEditFromHere(targetId);
          });
      }
    }
  }

  @Builder
  private Images() {
    ForEach(this.resolvedImages(), (source: string, index: number) => {
      Image(source)
        .constraintSize({ maxHeight: 260 })
        .objectFit(ImageFit.Contain)
        .borderRadius(8)
        .onClick((): void => {
          if (this.onOpenMedia !== undefined) {
            const key = `${this.sessionId}/${this.row.entries[0]?.id ?? 'img'}#${index}`;
            this.onOpenMedia({
              sourceKey: mediaCarriedSourceKey(key),
              canonicalKey: canonicalMediaFileKey(key),
              sourceKind: 'carried',
              mediaKind: 'image',
              name: `image-${index + 1}.png`,
              sessionId: this.sessionId,
              dataUrl: source,
              carriedKey: key,
            });
          }
        });
    }, (_source: string, index: number): string => `${this.blobsRevision}:${index}`);
    ForEach(this.pendingBlobs(), (ref: ImageBlobRef) => {
      Row({ space: 6 }) {
        TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 14 });
        Text(this.strings.language === 'zh-CN' ? '正在加载图片…' : 'Loading image…')
          .fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.threadMuted);
      }.padding({ left: 8, right: 8, top: 6, bottom: 6 }).borderRadius(8).backgroundColor(this.palette.card)
        .onAppear((): void => { this.onEnsureBlob(ref.hash); });
    }, (ref: ImageBlobRef): string => ref.hash);
    ForEach(this.row.entries[0].attachments ?? [], (attachment: AttachmentRecord) => {
      Text(attachment.name).fontSize(scaledFont(12.5, this.textSizeIndex)).fontColor(this.palette.threadMuted);
    }, (attachment: AttachmentRecord, index: number): string => `${index}:${attachment.id}:${attachment.name}`);
  }

  @Builder
  private UserBubble() {
    Column({ space: 4 }) {
      Scroll() {
        Column({ space: 5 }) {
          MarkdownText({
            blocks: this.row.markdown,
            user: true,
            availableWidthVp: this.userBubbleAvailableWidthVp,
            palette: this.palette,
            language: this.strings.language,
            textSizeIndex: this.textSizeIndex,
            isDark: this.isDark,
            galleryOnline: this.online,
            onOpenLocalLink: this.onOpenLocalLink,
            onOpenGalleryImage: this.onOpenGalleryImage,
            galleryLoader: this.galleryLoader,
          });
          this.Images();
        }.alignItems(HorizontalAlign.Start).onAreaChange((_old: Area, next: Area): void => {
          this.canExpand = Number(next.height) > scaledFont(21 * 6, this.textSizeIndex);
        });
      }
      .constraintSize({ maxHeight: this.expanded ? 100000 : scaledFont(21 * 6, this.textSizeIndex) })
      .enableScrollInteraction(false).scrollBar(BarState.Off).align(Alignment.TopStart);
      if (this.canExpand) {
        Button(this.expanded ? sessionStrings(this.strings.language).showLess : sessionStrings(this.strings.language).showMore)
          .height(28).padding(0).fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.control)
          .backgroundColor(Color.Transparent).onClick((): void => { this.expanded = !this.expanded; });
      }
    }.alignItems(HorizontalAlign.Start).padding({ left: 14, right: 14, top: 9, bottom: 9 })
      .backgroundColor(this.palette.messageUserBg).borderRadius(this.palette.radii.messageUser)
      .bindContextMenu(this.UserBubbleMenu, ResponseType.LongPress);
    if (this.row.entries[0].steered === true) {
      Text(sessionStrings(this.strings.language).steered).fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.threadMuted);
    }
  }

  private compactionText(): string {
    const entry = this.row.entries[0];
    const status: CompactionStatus = entry.compaction !== undefined
      ? entry.compaction.status
      : (entry.streaming === true ? 'in_progress' : 'completed');
    return compactionLabel(status, entry.compaction?.trigger, this.strings.language);
  }

  private stopLabel(): string {
    const entry = this.row.entries[0];
    const copy = sessionStrings(this.strings.language);
    const chinese = this.strings.language === 'zh-CN';
    const duration = stepTime(this.row.turnDurationMs ?? entry.durationMs ?? 0, chinese);
    if (entry.stopReason === 'end_turn' || entry.stopReason === 'completed' || entry.stopReason === '') {
      return `${copy.turnEnd} ${duration}`;
    }
    let reason = copy.stopped;
    if (entry.stopReason === 'refusal') reason = chinese ? '已拒绝' : 'Refused';
    else if (entry.stopReason === 'max_tokens') reason = chinese ? '已在 token 上限处停止' : 'Stopped at the token limit';
    else if (entry.stopReason === 'cancelled') reason = chinese ? '已取消' : 'Cancelled';
    return `${reason} · ${duration}`;
  }

  build() {
    Column({ space: 5 }) {
      if (this.row.entries[0].kind === 'user' && isKettuDividerEvent(kettuEventOf(this.row.entries[0]))) {
        KettuDividerRow({
          event: kettuEventOf(this.row.entries[0])!,
          fallbackText: this.row.entries[0].text ?? '',
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'user' && isKettuInlineEvent(kettuEventOf(this.row.entries[0]))) {
        KettuEventLine({
          event: kettuEventOf(this.row.entries[0])!,
          fallbackText: this.row.entries[0].text ?? '',
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'tool' && stepCheckDataOf(this.row.entries[0]) !== undefined) {
        StepCheckCard({
          toolTitle: this.row.entries[0].tool?.name ?? 'report_step',
          checkData: stepCheckDataOf(this.row.entries[0])!,
          pickNames: this.pickNames,
          durationLabel: this.row.entries[0].tool?.durationMs !== undefined
            ? stepTime(this.row.entries[0].tool.durationMs, this.strings.language === 'zh-CN')
            : '',
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'session_message' ||
        (this.row.entries[0].kind === 'user' &&
          (this.row.entries[0].fromSessionId !== undefined || this.row.entries[0].fromSessionEnded !== undefined ||
            this.row.entries[0].kettu === true || this.isSubagentSession))) {
        ThreadSessionMessageCard({
          entry: this.row.entries[0],
          markdown: this.row.markdown ?? [],
          isSubagentSession: this.isSubagentSession,
          parentAgentName: this.parentAgentName,
          hostId: this.hostId,
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          galleryOnline: this.online,
          onOpenSession: this.onOpenSession,
          onOpenLocalLink: this.onOpenLocalLink,
          onOpenGalleryImage: this.onOpenGalleryImage,
          galleryLoader: this.galleryLoader,
          threadRefs: this.threadRefs,
        });
      } else if (this.row.entries[0].kind === 'user') {
        Column({ space: 4 }) { this.UserBubble(); }
          .alignItems(HorizontalAlign.End).padding({ left: 59 }).width('100%')
          .onAreaChange((_old: Area, next: Area): void => {
            // Available content width inside UserBubble = full row width - left indent (59) - bubble horizontal padding (14 * 2).
            const rowW = Number(next.width);
            if (!Number.isFinite(rowW) || rowW <= 0) return;
            const avail = Math.max(120, Math.floor(rowW - 59 - 28));
            if (Math.abs(avail - this.userBubbleAvailableWidthVp) >= 2) {
              this.userBubbleAvailableWidthVp = avail;
            }
          });
      } else if (this.row.entries[0].kind === 'assistant') {
        MarkdownText({
          blocks: this.row.markdown,
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          streaming: this.row.entries[0].streaming === true,
          galleryOnline: this.online,
          onOpenLocalLink: this.onOpenLocalLink,
          onOpenGalleryImage: this.onOpenGalleryImage,
          galleryLoader: this.galleryLoader,
          threadRefs: this.threadRefs,
          webPictures: this.webPictures,
          entryId: this.row.entries[0].id,
          onOpenWebPicture: (picture: WebPicture, copy: string): void => this.onOpenWebPicture(picture, copy),
          onWebPictureResized: (topBefore: number, grew: number): void => this.onWebPictureResized(topBefore, grew),
        });
        if (this.row.id === this.row.entries[0].id) this.Images();
      } else if (this.row.entries[0].kind === 'git' && this.row.entries[0].gitEntry !== undefined) {
        ThreadGitLine({
          entry: this.row.entries[0].gitEntry,
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          onOpenPullRequestUrl: this.onOpenPullRequestUrl,
        });
      } else if (this.row.entries[0].kind === 'control_note' && this.row.entries[0].controlNote !== undefined) {
        ControlNoteDivider({
          entry: this.row.entries[0].controlNote,
          agentName: this.agentName,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'bot_event' && this.row.entries[0].botEvent !== undefined) {
        BotEventLine({
          entry: this.row.entries[0].botEvent,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'plugin_denial' && this.row.entries[0].pluginDenial !== undefined) {
        PluginDenialLine({
          entry: this.row.entries[0].pluginDenial,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'changes' && this.row.fileChanges !== undefined && this.row.fileChanges.length > 0) {
        ChangesCard({
          changes: this.row.fileChanges,
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'takeover' && this.row.entries[0].takeover !== undefined) {
        TakeoverLine({
          entry: this.row.entries[0].takeover,
          agentName: this.takeoverAgentName,
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
        });
      } else if (this.row.entries[0].kind === 'turn_end') {
        TurnFooter({
          label: this.stopLabel(),
          replyMarkdown: this.row.replyMarkdown ?? '',
          replyEntryId: this.row.replyEntryId ?? this.row.entries[0].id,
          canFork: this.canFork,
          online: this.online,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          onFork: (entryId: string): void => this.onForkFromEntry(entryId),
        });
      } else if (this.row.entries[0].kind === 'compaction') {
        Text(this.compactionText()).fontColor(this.palette.threadMuted)
          .fontSize(scaledFont(12, this.textSizeIndex)).padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(12).backgroundColor(this.palette.subtle);
      } else if (this.row.entries[0].questionResults !== undefined) {
        ForEach(this.row.entries[0].questionResults, (result: QuestionResult) => {
          Column({ space: 4 }) {
            Text(result.question).fontColor(this.palette.ink2).fontSize(scaledFont(14, this.textSizeIndex));
            Text(result.answered ? result.answer ?? this.strings.questionSubmitted : sessionStrings(this.strings.language).skip)
              .fontColor(this.palette.threadMuted).fontSize(scaledFont(13, this.textSizeIndex));
          }.width('100%').alignItems(HorizontalAlign.Start).padding(10).borderRadius(10).backgroundColor(this.palette.subtle);
        }, (_result: QuestionResult, index: number): string => String(index));
      } else if (this.row.entries[0].kind === 'notice') {
        Text(this.row.entries[0].text ?? '')
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.row.entries[0].severity === 'error' ? this.palette.danger :
            this.row.entries[0].severity === 'warning' ? this.palette.warning : this.palette.ink2)
          .padding(10).width('100%').borderRadius(10)
          .backgroundColor(this.row.entries[0].severity === 'error' ? this.palette.dangerTint : this.palette.subtle);
      } else if (this.row.entries[0].kind === 'unsupported' && swarmReceiptOf(this.row.entries[0]) === undefined) {
        UnknownEntryCard({
          hostName: this.hostName,
          rawKind: unknownEntryKindOf(this.row.entries[0]) ?? '',
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      }
    }.id(this.anchorId).width('100%').alignItems(HorizontalAlign.Start);
  }
}

@Component
export struct StoreThreadEntryView {
  @ObjectLink store: AppStore;
  @Prop sessionId: string = '';
  @Prop hostId: string = '';
  @Prop hostName: string = '';
  @Prop agentId: string = '';
  @Prop agentName: string = '';
  @Prop folder: string = '';
  @Prop running: boolean = false;
  @Prop answersInDock: boolean = false;
  /** The card moved a moment ago, as one near it was handled elsewhere; see `AnswerPause`. */
  @Prop answersWait: boolean = false;
  @Prop row: ConversationRow;
  @Prop anchorId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = true;
  @Prop isDark: boolean = false;
  onResolvePermission: (requestId: string, optionId: string, note?: string) => Promise<void> = async () => {};
  onSubmitQuestion: (requestId: string, answers: QuestionAnswer[]) => Promise<void> = async () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenBotTasks: (hostId: string, botId: string) => void = () => {};
  onOpenNewBot: (hostId: string, prefill: NewBotPrefill) => void = () => {};
  onOpenRoutine?: (hostId: string, routineId: string) => void;
  onOpenTask?: (hostId: string, taskId: string, stepId?: string) => void;
  onOpenTaskDocument?: (hostId: string, artifactId: string, version: number, title: string) => void;
  onStopWorkflow?: (task: TaskSummary, view: TaskViewSummary | undefined) => void;
  onOpenWorkflowChanges?: (task: TaskSummary) => void;
  onOpenWebLink?: (url: string) => void;
  onOpenFile?: (path: string) => void;
  /** A workflow's card grew or shrank: where its lower edge was in the window, and by how much. */
  onWorkflowResized: (bottomBefore: number, grew: number) => void = () => {};
  @Prop stoppingWorkflow: boolean = false;
  /** Where the workflow this row started stands in the conversation; see the kit's `placeWorkflows`. */
  @Prop workflowEnd: string = '';
  @Prop workflowBelow: boolean = false;
  @Prop workflowPast: boolean = false;
  onOpenArtifact?: (artifact: ArtifactSummary) => void;
  onOpenMedia?: (item: MediaItem) => void;
  onOpenMcpServer?: (hostId: string, serverId: string) => void;
  onOpenDecisionCompare?: (entry: DecisionEntry, selectedOptionId: string) => void;
  onFieldFocus: (fieldId: string) => void = () => {};
  onFieldBlur: (fieldId: string) => void = () => {};

  private waitsAfterMove(): boolean {
    const entry = this.row.entries[0];
    return this.answersWait && (openRequestFromEntry(entry) !== undefined || entry.workflowSuggestionId !== undefined);
  }

  private workflowSuggestionFor(cardId: string): WorkflowSuggestionItem | undefined {
    const list = this.store.workflowSuggestionsFor(this.sessionId);
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === cardId) return list[i];
    }
    return undefined;
  }

  /** The suggestion of this row, once it is known. */
  private rowSuggestion(): WorkflowSuggestionItem | undefined {
    const entry = this.row.entries[0];
    if (entry.kind !== 'tool' || entry.workflowSuggestionId === undefined) return undefined;
    return this.workflowSuggestionFor(entry.workflowSuggestionId);
  }

  private startedTaskId(): string {
    const answer = this.rowSuggestion()?.answer;
    return answer?.kind === 'started' ? answer.taskId ?? '' : '';
  }

  /** Whether the workflow this row started can be told about: a computer drops old tasks from its list. */
  private showsStartedWorkflow(): boolean {
    const taskId = this.startedTaskId();
    if (taskId.length === 0) return false;
    return this.workflowEnd.length > 0 || this.store.taskViewFor(this.hostId, taskId) !== undefined ||
      this.store.tasks.some((task: TaskSummary): boolean => task.id === taskId && task.hostId === this.hostId);
  }

  /** The suggestion a delivered workflow came from. */
  private deliveredSuggestion(): WorkflowSuggestionItem | undefined {
    const taskId = this.row.entries[0].taskDelivery?.taskId;
    return this.store.workflowSuggestionsFor(this.sessionId).find((card: WorkflowSuggestionItem): boolean =>
      card.answer.kind === 'started' && card.answer.taskId === taskId);
  }

  private settledReportForDelegation(delegationId: string): RemoteDelegationEntry | undefined {
    const entries: ThreadEntry[] = this.store.activeThread.entries;
    for (let i = entries.length - 1; i >= 0; i--) {
      const rd = entries[i].remoteDelegation;
      if (rd !== undefined && rd.phase === 'report' && rd.delegationId === delegationId) {
        return rd;
      }
    }
    return undefined;
  }

  private hasMatchingFileAccessToolRow(): boolean {
    const entries: ThreadEntry[] = this.store.activeThread.entries;
    for (let i = 0; i < entries.length; i++) {
      const t = entries[i].tool;
      if (t !== undefined &&
        (t.name === FILE_ACCESS_TOOL || t.name.endsWith(`_${FILE_ACCESS_TOOL}`) || t.name.endsWith(`:${FILE_ACCESS_TOOL}`))) {
        return true;
      }
    }
    return false;
  }

  private sessionModeLabel(): string {
    const mode: string = this.store.activeSummary?.permissionMode ?? '';
    if (mode.length === 0) return '';
    const zh = this.strings.language === 'zh-CN';
    if (mode === 'plan') return zh ? '计划模式' : 'Plan';
    if (mode === 'auto-edit' || mode === 'acceptEdits') return zh ? '自动编辑' : 'Auto-edit';
    if (mode === 'full-access' || mode === 'bypassPermissions') return zh ? '完全访问' : 'Full access';
    return mode;
  }

  build() {
    Column({ space: 5 }) {
      if (this.row.entries[0].kind === 'permission' && this.row.entries[0].permission !== undefined) {
        if (this.row.entries[0].permission.plan !== undefined) {
          PlanApprovalCard({
            request: this.row.entries[0].permission,
            palette: this.palette,
            strings: this.strings,
            online: this.online,
            answersInDock: this.answersInDock,
            fieldAnchorPrefix: this.anchorId,
            textSizeIndex: this.textSizeIndex,
            onRespond: (requestId: string, optionId: string, note?: string): Promise<void> =>
              this.onResolvePermission(requestId, optionId, note),
            onFieldFocus: this.onFieldFocus,
            onFieldBlur: this.onFieldBlur,
          });
        } else {
          ApprovalCard({
            request: this.row.entries[0].permission,
            agentId: this.agentId,
            agentName: this.agentName,
            folder: this.folder,
            palette: this.palette,
            strings: this.strings,
            online: this.online,
            isDark: this.isDark,
            answersInDock: this.answersInDock,
            fieldAnchorPrefix: this.anchorId,
            textSizeIndex: this.textSizeIndex,
            onRespond: (requestId: string, optionId: string, note?: string): Promise<void> =>
              this.onResolvePermission(requestId, optionId, note),
            onFieldFocus: this.onFieldFocus,
            onFieldBlur: this.onFieldBlur,
          });
        }
      } else if (this.row.entries[0].kind === 'elicitation' && this.row.entries[0].permission !== undefined) {
        ElicitationCard({
          request: this.row.entries[0].permission,
          hostName: this.hostName,
          palette: this.palette,
          lang: this.strings.language,
          online: this.online,
          isDark: this.isDark,
          answersInDock: this.answersInDock,
          fieldAnchorPrefix: this.anchorId,
          textSizeIndex: this.textSizeIndex,
          onSubmitForm: async (requestId: string, values: Record<string, ElicitationFormValue>): Promise<void> => {
            await this.store.submitElicitationForm(this.sessionId, requestId, values);
          },
          onRespondOption: (requestId: string, optionId: string): Promise<void> =>
            this.onResolvePermission(requestId, optionId),
          onFieldFocus: this.onFieldFocus,
          onFieldBlur: this.onFieldBlur,
        });
      } else if (this.row.entries[0].kind === 'question' && this.row.entries[0].question !== undefined) {
        QuestionCard({
          question: this.row.entries[0].question,
          agentId: this.agentId,
          agentName: this.agentName,
          palette: this.palette,
          strings: this.strings,
          online: this.online,
          isDark: this.isDark,
          fieldAnchorPrefix: this.anchorId,
          textSizeIndex: this.textSizeIndex,
          onSubmit: (requestId: string, answers: QuestionAnswer[]): Promise<void> => this.onSubmitQuestion(requestId, answers),
          onFieldFocus: this.onFieldFocus,
          onFieldBlur: this.onFieldBlur,
        });
      } else if (this.row.entries[0].kind === 'device_access' && this.row.entries[0].deviceAccess !== undefined) {
        DeviceAccessCard({
          entry: this.row.entries[0].deviceAccess,
          clockOffset: this.store.onPhoneClock(this.hostId, 0),
          agentId: this.agentId,
          agentName: this.agentName,
          running: this.running,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, decision: DeviceAccessChoice): Promise<void> => {
            await this.store.answerDeviceAccess(this.sessionId, entryId, decision);
          },
          onRevoke: (deviceId: string): Promise<void> =>
            this.store.revokeDeviceAccess(this.sessionId, deviceId),
        });
      } else if (this.row.entries[0].kind === 'surface_access' && this.row.entries[0].surfaceAccess !== undefined) {
        SurfaceAccessCard({
          entry: this.row.entries[0].surfaceAccess,
          clockOffset: this.store.onPhoneClock(this.hostId, 0),
          agentName: this.agentName,
          running: this.running,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, decision: SurfaceAccessChoice): Promise<void> => {
            await this.store.answerSurfaceAccess(this.sessionId, entryId, decision);
          },
          onRevokeTerminal: (terminalId: string): Promise<void> =>
            this.store.revokeTerminalAccess(this.sessionId, terminalId),
        });
      } else if (this.row.entries[0].kind === 'host_request' && this.row.entries[0].hostRequest !== undefined) {
        HostRequestCard({
          entry: this.row.entries[0].hostRequest,
          clockOffset: this.store.onPhoneClock(this.hostId, 0),
          agentId: this.agentId,
          agentName: this.agentName,
          hostName: this.hostName,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswerSite: async (entryId: string, decision: SiteAccessChoice): Promise<void> => {
            await this.store.answerBrowserOrigin(this.sessionId, entryId, decision);
          },
          onAnswerApp: async (entryId: string, decision: ComputerAppChoice): Promise<void> => {
            await this.store.answerComputerApp(this.sessionId, entryId, decision);
          },
          onDeclineSetup: async (entryId: string): Promise<void> => {
            await this.store.declineComputerSetup(this.sessionId, entryId);
          },
        });
      } else if (this.row.entries[0].kind === 'control_ask' && this.row.entries[0].controlAsk !== undefined) {
        ControlAskCard({
          entry: this.row.entries[0].controlAsk,
          hostName: this.hostName,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, outcome: ControlAskAnswer): Promise<void> => {
            await this.store.answerControlAsk(this.sessionId, entryId, outcome);
          },
        });
      } else if (this.row.entries[0].kind === 'project_mcp' && this.row.entries[0].projectMcp !== undefined) {
        ProjectMcpCard({
          entry: this.row.entries[0].projectMcp,
          agentName: this.agentName,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, decision: ProjectMcpChoice): Promise<void> => {
            await this.store.answerProjectMcp(this.sessionId, entryId, decision);
          },
        });
      } else if (this.row.entries[0].kind === 'project_hooks' && this.row.entries[0].projectHooks !== undefined) {
        ProjectHooksCard({
          entry: this.row.entries[0].projectHooks,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, decision: ProjectHooksChoice): Promise<void> => {
            await this.store.answerProjectHooks(this.sessionId, entryId, decision);
          },
        });
      } else if (this.row.entries[0].kind === 'mcp_change' && this.row.entries[0].mcpChange !== undefined) {
        McpChangeCard({
          entry: this.row.entries[0].mcpChange,
          clockOffset: this.store.onPhoneClock(this.hostId, 0),
          hostName: this.hostName,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, decision: McpChangeDecision): Promise<void> => {
            await this.store.answerMcpChange(this.sessionId, entryId, decision);
          },
          onUndo: (entryId: string): Promise<void> =>
            this.store.undoMcpChange(this.sessionId, entryId),
          onOpenMcpServer: this.onOpenMcpServer !== undefined
            ? (serverId: string): void => {
                if (this.onOpenMcpServer !== undefined) this.onOpenMcpServer(this.hostId, serverId);
              }
            : undefined,
        });
      } else if (this.row.entries[0].kind === 'settings_change' && this.row.entries[0].settingsChange !== undefined) {
        SettingsChangeCard({
          entry: this.row.entries[0].settingsChange,
          clockOffset: this.store.onPhoneClock(this.hostId, 0),
          hostName: this.hostName,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, decision: SettingsChangeDecision): Promise<void> => {
            await this.store.answerSettingsChange(this.sessionId, entryId, decision);
          },
          onUndo: (entryId: string): Promise<void> =>
            this.store.undoSettingsChange(this.sessionId, entryId),
        });
      } else if (this.row.entries[0].kind === 'memory' && this.row.entries[0].memoryWrite !== undefined) {
        MemoryProposalCard({
          entry: this.row.entries[0].memoryWrite,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (entryId: string, remember: boolean): Promise<void> => {
            await this.store.answerMemory(this.sessionId, entryId, remember);
          },
        });
      } else if (this.row.entries[0].kind === 'problem_report' && this.row.entries[0].problemReport !== undefined) {
        ProblemReportCard({
          entry: this.row.entries[0].problemReport,
          hostName: this.hostName,
          online: this.online,
          cloudEnabled: this.store.isHostCloudEnabled(this.hostId),
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onSendReport: (entryId: string, description: string, errorText?: string): Promise<string> =>
            this.store.submitProblemReport(this.sessionId, entryId, description, errorText),
          onSkipReport: async (entryId: string, outcome: ProblemReportOutcome): Promise<void> => {
            await this.store.answerReportOutcome(this.sessionId, entryId, outcome);
          },
        });
      } else if (this.row.entries[0].kind === 'market_publish' && this.row.entries[0].marketPublish !== undefined) {
        PublishCard({
          entry: this.row.entries[0].marketPublish,
          online: this.online,
          answersInDock: this.answersInDock,
          fieldAnchorPrefix: this.anchorId,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: (
            entryId: string,
            decision: MarketPublishDecision,
            visibility?: MarketPublishVisibility,
            notes?: string,
            handle?: string,
          ): Promise<void> =>
            this.store.answerPublish(this.sessionId, entryId, decision, visibility, notes, handle),
          onFieldFocus: this.onFieldFocus,
          onFieldBlur: this.onFieldBlur,
        });
      } else if (this.row.entries[0].kind === 'genui' && this.row.entries[0].genUi !== undefined) {
        GenUiCard({
          entry: this.row.entries[0].genUi,
          online: this.online,
          fieldAnchorPrefix: this.anchorId,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onSaveState: (entryId: string, state: GenUiStateMap): Promise<void> =>
            this.store.genUiSaveState(this.sessionId, entryId, state),
          onSubmitAction: async (entryId: string, action: string, state: GenUiStateMap, label?: string, summary?: string): Promise<void> => {
            await this.store.genUiSubmit(this.sessionId, entryId, action, state, label, summary);
          },
          onDismiss: async (entryId: string): Promise<void> => {
            await this.store.genUiDismiss(this.sessionId, entryId);
          },
          onPromote: (entryId: string): Promise<string | undefined> =>
            this.store.genUiPromote(this.sessionId, entryId),
          onFieldFocus: this.onFieldFocus,
          onFieldBlur: this.onFieldBlur,
        });
      } else if (this.showsStartedWorkflow()) {
        WorkflowRunCard({
          store: this.store,
          hostId: this.hostId,
          taskId: this.startedTaskId(),
          fallbackTitle: this.rowSuggestion()?.title ?? this.rowSuggestion()?.workflowName ?? '',
          workflow: this.rowSuggestion()?.workflow,
          written: this.rowSuggestion()?.source.kind === 'draft',
          endEntryId: this.workflowEnd,
          below: this.workflowBelow,
          past: this.workflowPast,
          folder: this.folder,
          online: this.online,
          stopping: this.stoppingWorkflow,
          anchorId: this.anchorId,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenTask: this.onOpenTask,
          onOpenSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
          onStopWorkflow: this.onStopWorkflow,
          onViewChanges: this.onOpenWorkflowChanges,
          onOpenDocument: this.onOpenTaskDocument,
          onOpenLink: this.onOpenWebLink,
          onOpenFile: this.onOpenFile,
          onResized: (bottomBefore: number, grew: number): void => this.onWorkflowResized(bottomBefore, grew),
          onFieldFocus: this.onFieldFocus,
          onFieldBlur: this.onFieldBlur,
        });
      } else if (this.rowSuggestion() !== undefined) {
        WorkflowSuggestionCard({
          card: this.rowSuggestion()!,
          skips: this.store.suggestionSkips(this.rowSuggestion()!),
          canLeaveOut: this.store.hostSupportsWorkflowLeaveOut(this.hostId),
          agentName: this.agentName,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onAnswer: async (cardId: string, reply: WorkflowSuggestionReply): Promise<void> => {
            await this.store.answerWorkflowSuggestion(this.sessionId, cardId, reply);
          },
          onSkip: (stepId: string, skip: boolean): void => {
            const card = this.rowSuggestion();
            if (card !== undefined) this.store.setSuggestionSkip(card, stepId, skip);
          },
          onOpenTask: (taskId: string): void => {
            if (this.onOpenTask !== undefined) this.onOpenTask(this.hostId, taskId);
          },
        });
      } else if (this.row.entries[0].kind === 'bot_dispatch' && this.row.entries[0].botDispatch !== undefined) {
        BotDispatchCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botDispatch,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      } else if (this.row.entries[0].kind === 'bot_handoff' && this.row.entries[0].botHandoff !== undefined) {
        BotHandoffRow({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botHandoff,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onOpenBot: (hId: string, bId: string): void => this.onOpenBot(hId, bId),
        });
      } else if (this.row.entries[0].kind === 'bot_change' && this.row.entries[0].botChange !== undefined) {
        BotChangeCard({
          store: this.store,
          fullSessionId: this.sessionId,
          hostId: this.hostId,
          entry: this.row.entries[0].botChange,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onEditFirstBot: (hId: string, prefill: NewBotPrefill): void => this.onOpenNewBot(hId, prefill),
        });
      } else if (this.row.entries[0].kind === 'bot_receipt' && this.row.entries[0].botReceipt !== undefined) {
        BotReceiptCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botReceipt,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
          onOpenBotTasks: (hId: string, bId: string): void => this.onOpenBotTasks(hId, bId),
        });
      } else if (this.row.entries[0].kind === 'bot_delivery' && this.row.entries[0].botDelivery !== undefined) {
        BotDeliveryCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botDelivery,
          online: this.online,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      } else if (this.row.entries[0].kind === 'bot_notice' && this.row.entries[0].botNotice !== undefined) {
        BotNoticeCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botNotice,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      } else if (this.row.entries[0].kind === 'bot_target_access' && this.row.entries[0].botTargetAccess !== undefined) {
        BotTargetAccessCard({
          store: this.store,
          fullSessionId: this.sessionId,
          entry: this.row.entries[0].botTargetAccess,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
        });
      } else if (this.row.entries[0].kind === 'bot_ssh_access' && this.row.entries[0].botSshAccess !== undefined) {
        BotSshAccessCard({
          store: this.store,
          fullSessionId: this.sessionId,
          entry: this.row.entries[0].botSshAccess,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
        });
      } else if (this.row.entries[0].kind === 'ssh_access' && this.row.entries[0].sshAccess !== undefined) {
        SshAccessCard({
          store: this.store,
          fullSessionId: this.sessionId,
          hostId: this.hostId,
          hostName: this.hostName,
          agentName: this.agentName,
          entry: this.row.entries[0].sshAccess,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'ssh_exec' && this.row.entries[0].sshExec !== undefined) {
        SshExecCard({
          store: this.store,
          fullSessionId: this.sessionId,
          hostName: this.hostName,
          agentName: this.agentName,
          entry: this.row.entries[0].sshExec,
          clockOffset: this.store.onPhoneClock(this.hostId, 0),
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'ssh_alert' && this.row.entries[0].sshAlert !== undefined) {
        SshAlertCard({
          entry: this.row.entries[0].sshAlert,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      } else if (this.row.entries[0].kind === 'bot_channel_reply' && this.row.entries[0].botChannelReply !== undefined) {
        BotChannelReplyCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botChannelReply,
          online: this.online,
          palette: this.palette,
          lang: this.strings.language,
        });
      } else if (this.row.entries[0].kind === 'bot_work_request' && this.row.entries[0].botWorkRequest !== undefined) {
        BotWorkRequestCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botWorkRequest,
          inThread: true,
          palette: this.palette,
          lang: this.strings.language,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      } else if (this.row.entries[0].kind === 'routine_change' && this.row.entries[0].routineChange !== undefined) {
        RoutineChangeCard({
          store: this.store,
          sessionId: this.sessionId,
          hostId: this.hostId,
          entry: this.row.entries[0].routineChange,
          palette: this.palette,
          lang: this.strings.language,
          answersInDock: this.answersInDock,
          onOpenRoutine: this.onOpenRoutine,
        });
      } else if (this.row.entries[0].kind === 'task_delivery' && this.row.entries[0].taskDelivery !== undefined) {
        WorkflowRunCard({
          store: this.store,
          hostId: this.hostId,
          taskId: this.row.entries[0].taskDelivery.taskId,
          fallbackTitle: this.row.entries[0].taskDelivery.title,
          workflow: this.deliveredSuggestion()?.workflow,
          written: this.row.entries[0].taskDelivery.written !== undefined || this.deliveredSuggestion()?.source.kind === 'draft',
          result: true,
          endEntryId: this.row.entries[0].id,
          past: this.workflowPast,
          folder: this.folder,
          online: this.online,
          stopping: this.stoppingWorkflow,
          anchorId: this.anchorId,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenTask: this.onOpenTask,
          onOpenSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
          onStopWorkflow: this.onStopWorkflow,
          onViewChanges: this.onOpenWorkflowChanges,
          onOpenDocument: this.onOpenTaskDocument,
          onOpenLink: this.onOpenWebLink,
          onOpenFile: this.onOpenFile,
          onResized: (bottomBefore: number, grew: number): void => this.onWorkflowResized(bottomBefore, grew),
          onFieldFocus: this.onFieldFocus,
          onFieldBlur: this.onFieldBlur,
        });
      } else if (this.row.entries[0].kind === 'artifact' && this.row.entries[0].artifactEntry !== undefined) {
        ThreadArtifactCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].artifactEntry,
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenArtifact: (art: ArtifactSummary): void => {
            if (this.onOpenArtifact !== undefined) this.onOpenArtifact(art);
          },
        });
      } else if (this.row.entries[0].kind === 'ref' && this.row.entries[0].carriedRefs !== undefined &&
        this.row.entries[0].carriedRefs.length > 0) {
        ThreadCarriedRefsView({
          store: this.store,
          hostId: this.hostId,
          sessionId: this.sessionId,
          projectPath: this.folder,
          refs: this.row.entries[0].carriedRefs,
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          onOpenMedia: (item: MediaItem): void => {
            if (this.onOpenMedia !== undefined) this.onOpenMedia(item);
          },
        });
      } else if (this.row.entries[0].kind === 'subagent') {
        ThreadSubagentCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0],
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      } else if (this.row.entries[0].kind === 'remote_delegation' && this.row.entries[0].remoteDelegation !== undefined) {
        RemoteDelegationEntryCard({
          store: this.store,
          entry: this.row.entries[0].remoteDelegation,
          settledReport: this.row.entries[0].remoteDelegation.phase === 'started'
            ? this.settledReportForDelegation(this.row.entries[0].remoteDelegation.delegationId)
            : undefined,
          hostId: this.hostId,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      } else if (this.row.entries[0].kind === 'file_access' && this.row.entries[0].fileAccess !== undefined) {
        FileAccessCard({
          entry: this.row.entries[0].fileAccess,
          agentId: this.agentId,
          agentName: this.agentName,
          hostName: this.hostName,
          sessionModeName: this.sessionModeLabel(),
          hasMatchingToolRow: this.hasMatchingFileAccessToolRow(),
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onDecline: async (entryId: string): Promise<void> => {
            await this.store.declineFileAccess(this.sessionId, entryId);
          },
          onDismissFallback: (entryId: string): Promise<void> =>
            this.store.dismissFileAccessFallback(this.sessionId, entryId),
        });
      } else if ((this.row.entries[0].kind === 'decision' || this.row.entries[0].kind === 'unsupported') &&
        decisionEntryOf(this.row.entries[0]) !== undefined) {
        DecisionThreadCard({
          store: this.store,
          hostId: this.hostId,
          fullSessionId: this.sessionId,
          agentId: this.agentId,
          agentName: this.agentName,
          entry: decisionEntryOf(this.row.entries[0])!,
          online: this.online,
          answersInDock: this.answersInDock,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenCompare: (dec: DecisionEntry, selectedId: string): void => {
            if (this.onOpenDecisionCompare !== undefined) {
              this.onOpenDecisionCompare(dec, selectedId);
            }
          },
        });
      } else if (this.row.entries[0].kind === 'swarm_receipt' ||
        (this.row.entries[0].kind === 'unsupported' && swarmReceiptOf(this.row.entries[0]) !== undefined)) {
        // Legacy Swarm receipt entries are retired in favor of the top-bar Swarm chip and lanes view.
      } else if (this.row.entries[0].kind === 'unsupported' && swarmReceiptOf(this.row.entries[0]) === undefined) {
        UnknownEntryCard({
          hostName: this.hostName,
          rawKind: unknownEntryKindOf(this.row.entries[0]) ?? '',
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.textSizeIndex,
        });
      }
    }.id(this.anchorId).width('100%').alignItems(HorizontalAlign.Start)
      .enabled(!this.waitsAfterMove())
      .opacity(this.waitsAfterMove() ? ANSWER_WAIT_OPACITY : 1);
  }
}
