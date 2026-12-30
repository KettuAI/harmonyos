// Overview v2 unified decision detail page (`OverviewDetailPage.ets`):
// Works both as a pushed full-screen phone page and as the embedded right stage in foldable/tablet
// split layout (`embedded: true`).
// - Top bar: queue progress counter (`1 / N`) + up/down stepping across review items
// - Single-layer reading surface (no nested box shells) covering every item type:
//   safe/risky/destructive permissions, plan approval, decisions, questions, MCP forms, access
//   cards, Bot worktree pending deliveries (Merge / Push & PR / Continue / Discard), and
//   non-blocking `agentInbox` messages (`hand_off`, `default_chosen`, `report`, `failed`)
// - Context chips (`Changes diff` / `Artifacts` / `Recent thread`) opening a native half-screen
//   `bindSheet` (`OverviewContextSheet`)
// - Sticky bottom unified action dock + Undo toast

import {
  actionableTaskNeeds,
  AnswerNotShown,
  AnswerPause,
  DrawnItem,
  ReviewDesk,
  askedRequestOf,
  agentInboxPreferredImageBlob,
  agentInboxRecommendedOption,
  batchAllowOnceOption,
  batchDenyOption,
  botDeliveryAvailableActions,
  botDeliveryStoppedKind,
  defaultAgentInboxAnswerLabel,
  extractLastAgentMessage,
  formatWaitingDuration,
  homeMessageSecondary,
  homeMessageViewModeOf,
  parseMarkdown,
  boxAllowStep,
  permissionOpenKey,
  permissionRiskOf,
  planBuildOptions,
  planFeedbackOption,
  preferredPlanOptionId,
  resolveHomeMessagePrimary,
  resolveHomeMessageSentFeedback,
  sendAnswer,
  taskNeedKey,
} from '@kettu/kit';
import type {
  AgentInboxAnswer,
  AllowStep,
  AgentInboxFact,
  AgentInboxItem,
  AgentInboxOption,
  AgentInboxTone,
  AnswerCheck,
  AskedRequest,
  BotDeliveryAction,
  BotDeliveryCheck,
  BotRequest,
  DecisionEntry,
  DiffFile,
  ElicitationFormValue,
  GenUiStateMap,
  HomeMessagePrimaryAction,
  OpenRequest,
  OverviewReviewFilter,
  PermissionOption,
  PermissionRequest,
  QuestionAnswer,
  ReviewView,
} from '@kettu/kit';
import type { AnswerOutcome, AppStore } from '../state/AppStore';
import { evaluateAnswerOutcome } from '../state/RequestAnswerFeedback';
import { botActionFailedLead, formatBotActionFailure } from '../state/BotActionFeedback';
import type { BotActionError } from '../state/BotActionFeedback';
import { HOST_FOREGROUND_KEY } from '../entryability/EntryAbility';
import { ownAnswers } from '../state/HostSessions';
import type { NeedItem } from '../state/RequestStore';
import { discardQuestion } from '../state/WorktreeQuestions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { stringsFor } from '../theme/Strings';
import { fmtOverviewCount, overviewStrings } from '../theme/OverviewStrings';
import { requestStrings } from '../theme/RequestStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { ANSWER_WAIT_OPACITY, showSwitchedTitle } from '../components/AnswerSwitch';
import { AgentBubble } from '../components/AgentMark';
import { BotAvatarView } from '../components/BotAvatarView';
import { BotChannelReplyCard, BotWorkRequestCard } from '../components/BotThreadCardsV2';
import { DecisionCompareSheet } from '../components/DecisionCards';
import { DiffBlock } from '../components/DiffBlock';
import { DockActionRow } from '../components/DockActionRow';
import type { DockAction } from '../components/DockActionRow';
import { ElicitationCard } from '../components/ElicitationCards';
import { KettuIcon } from '../components/KettuIcon';
import { MarkdownText } from '../components/MarkdownText';
import { PermissionTargetBox } from '../components/PermissionTargetBox';
import { OverviewContextSheet } from '../components/OverviewContextSheet';
import type { OverviewContextTab } from '../components/OverviewContextSheet';
import {
  basenameOfFolder,
  buildUnifiedReviewItems,
  filterReviewItems,
  reviewItemAnswerId,
  reviewItemArtifacts,
  reviewItemFullSessionId,
  reviewItemProjectPath,
  reviewItemRevision,
  reviewItemSubtitle,
  reviewItemTagLabel,
  reviewItemIsMonoTitle,
  reviewItemTakes,
  reviewItemTitle,
  reviewItemTone,
} from '../components/OverviewReviewTypes';
import type { UnifiedReviewItem } from '../components/OverviewReviewTypes';
import { QuestionCard } from '../components/QuestionCard';
import { RequestDock } from '../components/RequestDock';
import { ReviewItemTitle } from '../components/ReviewItemTitle';
import { GenUiCard } from '../components/WorkflowGenUiCards';
import { askWorktreeRemoval } from '../components/WorktreeRemovalSheet';
import { BackArrow } from '../components/BackStep';

function dockBlurOptions(dark: boolean, fallback: string): BackgroundBlurStyleOptions {
  return {
    policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
    inactiveColor: fallback,
    colorMode: dark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
    adaptiveColor: AdaptiveColor.DEFAULT,
  };
}

@Component
export struct OverviewDetailPage {
  @ObjectLink @Watch('onQueueChanged') store: AppStore;
  /** Key of the review item to open (`need.id`, `bot-delivery:...`, or `msg:...`); see `view` for the one shown. */
  @Prop @Watch('onTargetChanged') rowId: string = '';
  @Prop hostId: string = '';
  @Prop @Watch('onQueueChanged') hostScope: string | null = null;
  @Prop @Watch('onQueueChanged') filter: OverviewReviewFilter = 'all';
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop embedded: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  onBack: () => void = () => {};
  onSelectKey?: (key: string) => void;
  onOpenSession: (sessionId: string) => void = () => {};
  onOpenTask: (hostId: string, taskId: string) => void = () => {};
  onOpenBot?: (hostId: string, botId: string) => void;
  onOpenDocument?: (hostId: string, artifactId: string, title: string, version?: number) => void;
  onOpenLink?: (url: string) => void;

  /** The one source of what the page shows and what its buttons act on; see `ReviewDesk`. */
  @State view: ReviewView<UnifiedReviewItem> = { index: -1, count: 0, gone: false };
  @State selectedOptionId: string = '';
  @State noteText: string = '';
  @State openedKey: string = '';
  @State submitting: boolean = false;
  @State dockHeight: number = 0;
  @State dockRowWidth: number = 0;
  @State contextSheetOpen: boolean = false;
  @State contextSheetItem: UnifiedReviewItem | undefined = undefined;
  @State contextSheetTab: OverviewContextTab = 'diff';
  @State compareDecision: DecisionEntry | null = null;
  @State compareInitialOptionId: string = '';
  @State compareHostId: string = '';
  @State compareSessionId: string = '';
  private compareCheck: AnswerCheck | undefined = undefined;

  private desk: ReviewDesk<UnifiedReviewItem> = new ReviewDesk<UnifiedReviewItem>(
    (item: UnifiedReviewItem): string => item.key,
    reviewItemAnswerId,
    reviewItemTakes,
  );
  /** The item on the screen, as its title tells; see `ReviewItemTitle`. */
  private drawn: DrawnItem = new DrawnItem();
  /** Counts how often the item was drawn anew because the screen did not match its buttons. */
  @State redraws: number = 0;
  private refreshTimer: number = -1;
  /** What the page shows began to ask something else by itself a moment ago; see `AnswerPause`. */
  @State answersWait: boolean = false;
  @State titleOpacity: number = 1;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  private pause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => {
    this.answersWait = waits;
    const item = this.view.item;
    if (waits && !this.pause.isOpening && !this.pause.isRevealing && item !== undefined) {
      showSwitchedTitle(this.getUIContext(), reviewItemTitle(item, this.lang), this.store.reduceMotion,
        (opacity: number): void => { this.titleOpacity = opacity; });
    }
  });

  aboutToAppear(): void {
    this.desk.open(this.rowId, this.queueItems());
    this.view = this.desk.view;
    this.pause.setActive(this.hostForeground);
    this.pause.show(this.askedNow());
    this.syncDraftForActiveItem();
  }

  aboutToDisappear(): void {
    clearTimeout(this.refreshTimer);
    this.pause.dispose();
  }

  onForegroundChanged(): void {
    this.pause.setActive(this.hostForeground);
  }

  private askedNow(): AskedRequest | undefined {
    const item = this.view.item;
    if (item === undefined) return undefined;
    const need = item.needItem;
    if (need?.request !== undefined) return askedRequestOf(need.sessionId ?? need.id, need.request);
    if (need?.task !== undefined) {
      const view = this.store.taskViewFor(need.hostId, need.task.id);
      const actionable = view !== undefined ? actionableTaskNeeds(view) : [];
      const stepNeed = actionable.length > 0 ? actionable[0] : undefined;
      if (stepNeed !== undefined) {
        return { key: `${need.id}\n${taskNeedKey(stepNeed)}`, answers: [], loading: false };
      }
    }
    const id = reviewItemAnswerId(item);
    const name = item.botRequest?.id ?? item.inboxItem?.id ?? '';
    return { key: id.length > 0 ? id : item.key, answers: [name], loading: id.length === 0 };
  }

  onTargetChanged(): void {
    if (this.rowId === this.desk.key) return;
    this.desk.open(this.rowId, this.queueItems());
    this.pause.leave();
    this.showDesk(false);
    this.contextSheetOpen = false;
    this.compareDecision = null;
    this.syncDraftForActiveItem();
  }

  /** Several changes made at once are read once. */
  onQueueChanged(): void {
    clearTimeout(this.refreshTimer);
    this.refreshTimer = setTimeout((): void => this.refreshQueue(), 0);
  }

  private refreshQueue(): void {
    this.desk.refresh(this.queueItems(), this.submitting);
    this.showDesk(false);
  }

  /** Draws what the desk shows now; `moved` when it is another item than before. */
  private showDesk(moved: boolean): void {
    const next = this.desk.view;
    const before = this.view;
    const same = (before.item === undefined ? '' : reviewItemRevision(before.item, this.lang)) ===
      (next.item === undefined ? '' : reviewItemRevision(next.item, this.lang));
    if (!same || before.index !== next.index || before.count !== next.count || before.gone !== next.gone) {
      this.view = next;
    }
    if (moved) this.pause.choose();
    this.pause.show(this.askedNow());
    if (moved) {
      this.contextSheetOpen = false;
      this.compareDecision = null;
      this.syncDraftForActiveItem();
    }
    if (this.desk.key !== this.rowId && this.onSelectKey !== undefined) {
      this.onSelectKey(this.desk.key);
    }
  }

  private textStep(): number {
    return this.store.textSizeIndex;
  }

  private queueItems(): UnifiedReviewItem[] {
    return filterReviewItems(buildUnifiedReviewItems(this.store, this.hostScope, Date.now()), this.filter);
  }

  /**
   * Checked at the tap: the item the button belongs to is the one on the screen, and it still asks
   * the same. Otherwise nothing is sent and the page shows how things are now.
   */
  private mayAnswer(item: UnifiedReviewItem): boolean {
    if (this.answersWait) return false;
    if (this.desk.mayAnswer(item, this.drawn.id, this.queueItems())) return true;
    this.reloadItem();
    return false;
  }

  /** Goes along with an answer of `item` to where it is sent, and stops it there. */
  private checkFor(item: UnifiedReviewItem): AnswerCheck {
    return (sentTo: string): void => {
      if (this.desk.maySend(item, this.drawn.id, sentTo)) return;
      this.reloadItem();
      throw new AnswerNotShown(overviewStrings(this.lang).detailItemChanged);
    };
  }

  /** Nothing was sent. Says so, and draws the item anew, text and buttons. */
  private reloadItem(): void {
    this.store.showToast(overviewStrings(this.lang).detailItemChanged, '', undefined, 'alert');
    this.redraws += 1;
    this.refreshQueue();
  }

  /** Sends an answer given on a card of the page, then moves on. */
  private acceptCardAnswer(outcome: AnswerOutcome): boolean {
    if (outcome.gone === true) return false;
    const decision = evaluateAnswerOutcome(outcome, this.lang);
    if (!decision.leaveRequest && decision.message.length > 0) {
      this.store.showToast(decision.message, '', undefined, 'alert', 4.5);
      return false;
    }
    return true;
  }

  private async answerOnCard(item: UnifiedReviewItem, send: (check: AnswerCheck) => Promise<boolean>): Promise<void> {
    if (this.submitting || !this.mayAnswer(item)) return;
    this.submitting = true;
    try {
      const ok = await send(this.checkFor(item));
      if (ok) {
        this.advanceAfterResolve(item.key);
      }
    } catch (err) {
      if (!(err instanceof AnswerNotShown)) throw err as Error;
    } finally {
      this.endSubmitting();
    }
  }

  private endSubmitting(): void {
    this.submitting = false;
    this.refreshQueue();
  }

  private syncDraftForActiveItem(): void {
    this.noteText = '';
    this.selectedOptionId = '';
    const item = this.view.item;
    if (item === undefined) return;
    if (item.kind === 'message' && item.inboxItem !== undefined) {
      const msg = item.inboxItem;
      if (msg.unread) {
        void this.store.markAgentInboxRead(item.hostId, msg.id, false);
      }
      const rec = agentInboxRecommendedOption(msg);
      if (rec !== undefined && msg.kind === 'default_chosen') {
        this.selectedOptionId = rec.id;
      }
      // Pre-load option visual preview blobs lazily.
      const opts = msg.options ?? [];
      const fullSid = reviewItemFullSessionId(item);
      if (fullSid !== undefined) {
        for (let i = 0; i < opts.length; i++) {
          const p = opts[i].preview;
          if (p !== undefined) {
            const hash = agentInboxPreferredImageBlob(p);
            if (hash !== undefined) {
              this.store.ensureSessionBlob(fullSid, hash);
            }
          }
        }
      }
    }
    const fullSid = reviewItemFullSessionId(item);
    if (fullSid !== undefined && this.store.hostOnline(item.hostId)) {
      void this.store.refreshSessionOutputs(item.hostId, fullSid, item.askedAt);
    }
  }

  private stepQueue(delta: number): void {
    this.desk.step(delta, this.queueItems());
    this.showDesk(true);
  }

  private advanceAfterResolve(resolvedKey: string): void {
    const moved = this.desk.key === resolvedKey;
    const more = this.desk.moveOn(resolvedKey, this.queueItems());
    this.showDesk(moved);
    if (!more && !this.embedded) this.onBack();
  }

  private toneFg(tone: AgentInboxTone): string {
    if (tone === 'danger') return this.palette.dangerStrong;
    if (tone === 'wait') return this.palette.attDot;
    if (tone === 'ok') return this.palette.ok;
    return this.palette.info;
  }

  private toneBg(tone: AgentInboxTone): string {
    if (tone === 'danger') return this.palette.dangerTint;
    if (tone === 'wait') return this.palette.attTint;
    if (tone === 'ok') return this.palette.successTint;
    return this.palette.infoTint;
  }

  private openContextSheet(tab: OverviewContextTab): void {
    this.contextSheetItem = this.view.item;
    this.contextSheetTab = tab;
    this.contextSheetOpen = true;
  }

  private inlineDiffOf(item: UnifiedReviewItem): DiffFile | undefined {
    if (item.kind !== 'blocking' || item.needItem === undefined) return undefined;
    const perm = item.needItem.request?.entry?.permission;
    if (perm === undefined) return undefined;
    if (perm.diff !== undefined) return perm.diff;
    if (perm.diffs !== undefined && perm.diffs.length > 0) return perm.diffs[0];
    return undefined;
  }

  private lastAgentMsgOf(item: UnifiedReviewItem): string {
    const fullSid = reviewItemFullSessionId(item);
    if (fullSid === undefined) return '';
    const thread = this.store.threads[fullSid];
    const outputs = this.store.sessionOutputsFor(item.hostId, fullSid);
    return extractLastAgentMessage(thread?.entries, outputs?.reply);
  }

  private isPlainPermission(item: UnifiedReviewItem): boolean {
    if (item.kind !== 'blocking' || item.needItem === undefined) return false;
    const req = item.needItem.request;
    return req !== undefined && req.kind === 'permission' && req.entry?.permission !== undefined;
  }

  private isPlanApproval(item: UnifiedReviewItem): boolean {
    if (item.kind !== 'blocking' || item.needItem === undefined) return false;
    const req = item.needItem.request;
    return req !== undefined && req.kind === 'plan' && req.entry?.permission?.plan !== undefined;
  }

  private targetOpen(perm: PermissionRequest): boolean {
    return this.openedKey === permissionOpenKey(perm);
  }

  private setTargetOpen(perm: PermissionRequest, open: boolean): void {
    const wasOpen = this.targetOpen(perm);
    this.openedKey = open ? permissionOpenKey(perm) : '';
    if (open && !wasOpen) this.pause.reveal();
  }

  private allowStep(perm: PermissionRequest): AllowStep {
    return boxAllowStep(perm, this.targetOpen(perm), false);
  }

  private findAllowAlwaysOption(perm: PermissionRequest): PermissionOption | undefined {
    for (let i = 0; i < perm.options.length; i++) {
      const opt = perm.options[i];
      if (opt.kind === 'allow_always' || opt.optionId === '__kettu_allow_session__') {
        return opt;
      }
    }
    return undefined;
  }

  // -------------------------------------------------------------------------
  // Action Handlers with Undo Toast
  // -------------------------------------------------------------------------

  private async submitPlainPermission(
    item: UnifiedReviewItem,
    need: NeedItem,
    perm: PermissionRequest,
    option: PermissionOption,
  ): Promise<void> {
    if (this.submitting || need.sessionId === undefined || !this.mayAnswer(item)) return;
    this.submitting = true;
    const s = overviewStrings(this.lang);
    const note = this.noteText.trim();
    const isDeny = option.tone === 'danger' || option.kind === 'reject_once' || option.kind === 'reject_always';
    if (option.optionId !== batchDenyOption(perm)?.optionId && this.allowStep(perm) !== 'now') {
      this.submitting = false;
      this.setTargetOpen(perm, true);
      return;
    }
    try {
      const err = await this.store.resolvePermissionWithReason(
        need.sessionId,
        perm.requestId,
        option.optionId,
        note.length > 0 ? note : undefined,
        this.checkFor(item),
      );
      if (err !== undefined && err.length > 0) {
        const message = err === this.store.requestsGoneText()
          ? err
          : formatBotActionFailure(botActionFailedLead('bot_answer_request', this.lang), err, this.lang);
        this.store.showToast(message, '', undefined, 'alert', 4.5);
        return;
      }
      this.store.markRequestAnsweredOptimistically(need.sessionId, need.request?.id);
      const answerLabel = option.label.length > 0
        ? option.label
        : (isDeny ? s.detailAnsweredDenied : s.detailAnsweredAllowed);
      this.store.recordOverviewResolved({
        key: item.key,
        hostId: item.hostId,
        hostName: item.hostName,
        title: reviewItemTitle(item, this.lang),
        answerLabel,
        declined: isDeny,
        at: Date.now(),
        sessionId: need.sessionId,
        agentId: need.session?.agentId,
        agentName: need.session?.agentName,
        botId: need.botId,
        projectName: need.projectName,
        note: note.length > 0 ? note : undefined,
      });

      const targetSessionId = need.sessionId;
      this.store.showToast(
        answerLabel,
        !isDeny ? s.detailUndo : '',
        !isDeny
          ? (): void => {
            void this.store.sendMessage(targetSessionId, s.detailUndoPrompt, 'now')
              .then((ok: boolean): void => {
                this.store.showToast(ok ? s.toastUndone : s.toastUndoFailed);
              })
              .catch((): void => {
                this.store.showToast(s.toastUndoFailed);
              });
          }
          : undefined,
        'check-circle',
        4,
      );
      this.advanceAfterResolve(item.key);
    } catch (err) {
      if (!(err instanceof AnswerNotShown)) throw err as Error;
    } finally {
      this.endSubmitting();
    }
  }

  private async submitPlanDecision(
    item: UnifiedReviewItem,
    need: NeedItem,
    perm: PermissionRequest,
    approve: boolean,
  ): Promise<void> {
    if (this.submitting || need.sessionId === undefined) return;
    const s = overviewStrings(this.lang);
    const note = this.noteText.trim();
    let optionId = '';
    if (approve) {
      optionId = preferredPlanOptionId(perm.options) ?? planBuildOptions(perm.options)[0]?.optionId ?? perm.options[0]?.optionId ?? '';
    } else {
      const fb = planFeedbackOption(perm.options) ?? batchDenyOption(perm);
      optionId = fb?.optionId ?? '';
    }
    if (optionId.length === 0 || !this.mayAnswer(item)) return;

    this.submitting = true;
    try {
      const err = await this.store.resolvePermissionWithReason(
        need.sessionId,
        perm.requestId,
        optionId,
        note.length > 0 ? note : undefined,
        this.checkFor(item),
      );
      if (err !== undefined && err.length > 0) {
        const message = err === this.store.requestsGoneText()
          ? err
          : formatBotActionFailure(botActionFailedLead('bot_answer_request', this.lang), err, this.lang);
        this.store.showToast(message, '', undefined, 'alert', 4.5);
        return;
      }
      this.store.markRequestAnsweredOptimistically(need.sessionId, need.request?.id);
      const label = approve ? s.detailApprovePlan : s.detailRequestChanges;
      this.store.recordOverviewResolved({
        key: item.key,
        hostId: item.hostId,
        hostName: item.hostName,
        title: reviewItemTitle(item, this.lang),
        answerLabel: label,
        declined: !approve,
        at: Date.now(),
        sessionId: need.sessionId,
        agentId: need.session?.agentId,
        agentName: need.session?.agentName,
        botId: need.botId,
        projectName: need.projectName,
        note: note.length > 0 ? note : undefined,
      });
      const sid = need.sessionId;
      this.store.showToast(
        label,
        approve ? s.detailUndo : '',
        approve
          ? (): void => {
            void this.store.sendMessage(sid, s.detailUndoPrompt, 'now')
              .then((ok: boolean): void => {
                this.store.showToast(ok ? s.toastUndone : s.toastUndoFailed);
              });
          }
          : undefined,
        'check-circle',
        4,
      );
      this.advanceAfterResolve(item.key);
    } catch (err) {
      if (!(err instanceof AnswerNotShown)) throw err as Error;
    } finally {
      this.endSubmitting();
    }
  }

  private async submitBotDelivery(
    item: UnifiedReviewItem,
    req: BotRequest,
    action: BotDeliveryAction,
  ): Promise<void> {
    if (this.submitting || !this.mayAnswer(item)) return;
    this.submitting = true;
    try {
      // The Bot's own computer keeps the request, also when the work ran on another one.
      if (action === 'discard') {
        const question = await discardQuestion(this.store, {
          hostId: req.hostId, requestId: req.id, targetHostId: req.targetHostId, sessionId: req.sessionId,
          branch: req.branch, summary: req.delivery?.summary || req.title,
        }, this.lang, this.checkFor(item));
        // Reading the worktree took a while, and the request may be settled by now.
        if (!this.mayAnswer(item)) return;
        if (question !== undefined) {
          question.onRemoved = (text: string): void => this.finishBotDelivery(item, req, action, text);
          askWorktreeRemoval(question);
          return;
        }
      }
      await this.store.botDeliveryAction(req.hostId, req.id, action, undefined, this.checkFor(item));
      this.finishBotDelivery(item, req, action, overviewStrings(this.lang).toastBotDeliveryDone);
    } catch (err) {
      if (err instanceof AnswerNotShown) return;
      this.store.showToast(
        formatBotActionFailure(botActionFailedLead('bot_answer_request', this.lang), err as BotActionError, this.lang),
        '',
        undefined,
        'alert',
        4.5,
      );
    } finally {
      this.endSubmitting();
    }
  }

  private finishBotDelivery(item: UnifiedReviewItem, req: BotRequest, action: BotDeliveryAction, toast: string): void {
    const actionLabel = this.botDeliveryActionLabel(req, action);
    this.store.recordOverviewResolved({
      key: item.key,
      hostId: item.hostId,
      hostName: item.hostName,
      title: reviewItemTitle(item, this.lang),
      answerLabel: actionLabel,
      declined: action === 'discard',
      at: Date.now(),
      sessionId: reviewItemFullSessionId(item),
      botId: req.botId,
      projectName: req.projectName || basenameOfFolder(req.projectPath ?? ''),
    });
    if (toast.length > 0) this.store.showToast(toast, '', undefined, 'check-circle', 3);
    this.advanceAfterResolve(item.key);
  }

  private async submitAgentInbox(
    item: UnifiedReviewItem,
    msg: AgentInboxItem,
    answer: AgentInboxAnswer,
    explicitLabel?: string,
  ): Promise<void> {
    if (this.submitting || !this.mayAnswer(item)) return;
    this.submitting = true;
    const s = overviewStrings(this.lang);
    const zh = this.lang === 'zh-CN';
    const label = explicitLabel ?? defaultAgentInboxAnswerLabel(msg, answer, zh);
    try {
      if (answer === 'archive') {
        await this.store.archiveAgentInbox(item.hostId, msg.id, this.checkFor(item));
      } else {
        await this.store.answerAgentInbox(item.hostId, msg.id, answer, label, this.checkFor(item));
      }
      const feedback = resolveHomeMessageSentFeedback(msg, answer);
      const toastText = feedback === 'archived'
        ? s.detailSentArchived
        : (feedback === 'kept_default'
          ? s.detailSentKeptDefault
          : (feedback === 'declined' ? s.detailSentDeclined : s.detailSentTitle));
      const hostId = item.hostId;
      const msgId = msg.id;
      this.store.showToast(
        toastText,
        s.detailUndo,
        (): void => {
          void this.store.reopenAgentInbox(hostId, msgId)
            .then((): void => {
              this.store.showToast(s.toastReopened);
            })
            .catch((): void => {
              this.store.showToast(s.toastUndoFailed);
            });
        },
        'check-circle',
        4,
      );
      this.advanceAfterResolve(item.key);
    } catch (err) {
      if (err instanceof AnswerNotShown) return;
      this.store.showToast(
        formatBotActionFailure(botActionFailedLead('bot_answer_request', this.lang), err as BotActionError, this.lang),
        '',
        undefined,
        'alert',
        4.5,
      );
    } finally {
      this.endSubmitting();
    }
  }

  private async deferActiveItem(item: UnifiedReviewItem): Promise<void> {
    if (this.submitting || !this.mayAnswer(item)) return;
    const s = overviewStrings(this.lang);
    if (item.kind === 'message' && item.inboxItem !== undefined) {
      this.submitting = true;
      try {
        await this.store.laterAgentInbox(item.hostId, item.inboxItem.id);
        this.store.showToast(s.toastMovedToEnd);
        this.advanceAfterResolve(item.key);
      } catch (err) {
        this.store.showToast((err as Error)?.message ?? 'Request failed');
      } finally {
        this.endSubmitting();
      }
      return;
    }
    this.store.deferOverviewItem(item.key);
    this.store.showToast(s.toastMovedToEnd);
    this.advanceAfterResolve(item.key);
  }

  private handlePrimaryInboxSubmit(item: UnifiedReviewItem, msg: AgentInboxItem): void {
    const s = overviewStrings(this.lang);
    const res = resolveHomeMessagePrimary(msg, {
      option: this.selectedOptionId.length > 0 ? this.selectedOptionId : undefined,
      text: this.noteText,
    });
    if (!res.ready || res.answer === null) {
      this.store.showToast(res.nudge === 'write_answer' ? s.detailNudgeWriteAnswer : s.detailNudgePickOption);
      return;
    }
    void this.submitAgentInbox(item, msg, res.answer);
  }

  private openItemSource(item: UnifiedReviewItem): void {
    if (item.kind === 'blocking' && item.needItem !== undefined) {
      const n = item.needItem;
      if (n.kind === 'task' && n.task !== undefined) {
        this.onOpenTask(n.hostId, n.task.id);
        return;
      }
      if (n.kind === 'bot_work' && n.botId !== undefined && this.onOpenBot !== undefined) {
        this.onOpenBot(n.botHomeHostId ?? n.hostId, n.botId);
        return;
      }
    }
    if (item.kind === 'bot_delivery' && item.botRequest !== undefined) {
      const fullSid = reviewItemFullSessionId(item);
      if (fullSid !== undefined) {
        this.onOpenSession(fullSid);
      } else if (this.onOpenBot !== undefined) {
        this.onOpenBot(item.botRequest.hostId, item.botRequest.botId);
      }
      return;
    }
    if (item.kind === 'message' && item.inboxItem !== undefined && item.inboxItem.taskId !== undefined) {
      this.onOpenTask(item.hostId, item.inboxItem.taskId);
      return;
    }
    const sid = reviewItemFullSessionId(item);
    if (sid !== undefined) this.onOpenSession(sid);
  }

  private openSourceLabel(item: UnifiedReviewItem | undefined): string {
    if (item === undefined) return '';
    const s = overviewStrings(this.lang);
    if (item.kind === 'blocking' && item.needItem?.kind === 'task') return s.detailOpenTask;
    if (item.kind === 'blocking' && item.needItem?.kind === 'bot_work') return s.detailOpenBot;
    if (item.kind === 'message' && item.inboxItem?.taskId !== undefined) return s.detailOpenTask;
    return s.detailOpenSession;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // Top bar with queue progress counter & up/down steppers
        this.DetailTopBar();

        if (this.view.item === undefined) {
          this.EmptyStage();
        } else {
          Stack({ alignContent: Alignment.Bottom }) {
            // A builder keeps the item it was called with. The key draws the text and the buttons
            // anew, together, for every other item and whenever this one changes.
            ForEach(
              this.stageItems(),
              (item: UnifiedReviewItem) => { this.Stage(item); },
              (item: UnifiedReviewItem): string => `${this.redraws}/${reviewItemRevision(item, this.lang)}`,
            );
          }
          .width('100%')
          .layoutWeight(1);
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.app);

      // Half-screen native bindSheet context preview (`Changes diff` / `Artifacts` / `Recent thread`)
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.contextSheetOpen, this.ContextSheetBuilder(), {
          height: SheetSize.MEDIUM,
          dragBar: true,
          backgroundColor: this.palette.card,
          showClose: false,
        });

      // Full-screen decision compare modal when triggered from a blocking decision card
      if (this.compareDecision !== null) {
        DecisionCompareSheet({
          store: this.store,
          entry: this.compareDecision,
          initialOptionId: this.compareInitialOptionId,
          hostId: this.compareHostId,
          fullSessionId: this.compareSessionId,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textStep(),
          isDark: this.isDark,
          check: this.compareCheck,
          onDismiss: (): void => { this.compareDecision = null; },
        });
      }
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private Stage(item: UnifiedReviewItem) {
    Stack({ alignContent: Alignment.Bottom }) {
      this.DetailStageScroll(item);

      // Sticky bottom unified action dock (for plain permission, plan, bot delivery, and agentInbox)
      if (this.showsUnifiedBottomDock(item)) {
        this.StickyActionDock(item);
      }
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private ContextSheetBuilder() {
    OverviewContextSheet({
      store: this.store,
      initialTab: this.contextSheetTab,
      hostId: this.contextSheetItem?.hostId ?? '',
      sessionId: this.contextSheetItem !== undefined ? (reviewItemFullSessionId(this.contextSheetItem) ?? '') : '',
      projectPath: this.contextSheetItem !== undefined ? reviewItemProjectPath(this.contextSheetItem) : '',
      inlineDiff: this.contextSheetItem !== undefined ? this.inlineDiffOf(this.contextSheetItem) : undefined,
      artifacts: this.contextSheetItem !== undefined ? reviewItemArtifacts(this.contextSheetItem, this.store) : [],
      palette: this.palette,
      lang: this.lang,
      textSizeIndex: this.textStep(),
      isDark: this.isDark,
      onClose: (): void => { this.contextSheetOpen = false; },
      onOpenArtifact: (hId: string, artId: string, title: string, version: number): void => {
        if (this.onOpenDocument !== undefined) {
          this.onOpenDocument(hId, artId, title, version);
        }
      },
      onOpenSession: (sid: string): void => this.onOpenSession(sid),
    });
  }

  /** The item shown, as the one entry of the stage's list. */
  private stageItems(): UnifiedReviewItem[] {
    return this.view.item === undefined ? [] : [this.view.item];
  }

  private canStep(): boolean {
    return this.view.count > (this.view.item === undefined ? 0 : 1);
  }

  private showsUnifiedBottomDock(item: UnifiedReviewItem): boolean {
    if (item.kind === 'bot_delivery' || item.kind === 'message') return true;
    return this.isPlainPermission(item) || this.isPlanApproval(item);
  }

  @Builder
  private DetailTopBar() {
    Row({ space: 8 }) {
      if (!this.embedded) {
        Stack({ alignContent: Alignment.Center }) {
          BackArrow({ iconSize: 18, tint: this.palette.ink, onBack: (): void => this.onBack() });
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => this.onBack());
      }

      if (this.view.count > 0) {
        Row({ space: 6 }) {
          Text(`${this.view.item === undefined ? '–' : this.view.index + 1} / ${this.view.count}`)
            .fontSize(scaledFont(13, this.textStep()))
            .fontFamily(MONO_FONT_FAMILY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink2);

          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({
              icon: 'chevron-up',
              iconSize: 15,
              tint: this.canStep() ? this.palette.ink : this.palette.faint,
            });
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor(this.palette.subtle)
          .enabled(this.canStep())
          .onClick((): void => this.stepQueue(-1));

          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({
              icon: 'chevron-down',
              iconSize: 15,
              tint: this.canStep() ? this.palette.ink : this.palette.faint,
            });
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor(this.palette.subtle)
          .enabled(this.canStep())
          .onClick((): void => this.stepQueue(1));
        }
        .alignItems(VerticalAlign.Center);
      }

      Blank();

      if (this.view.item !== undefined) {
        Row({ space: 4 }) {
          Text(this.openSourceLabel(this.view.item))
            .fontSize(scaledFont(12.5, this.textStep()))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control);
          KettuIcon({ icon: 'external', iconSize: 12, tint: this.palette.control });
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(999)
        .backgroundColor(this.palette.controlTint)
        .onClick((): void => { if (this.view.item !== undefined) this.openItemSource(this.view.item); });
      }
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: this.embedded ? 10 : (this.topInset + 8),
      bottom: 10,
    })
    .backgroundColor(this.palette.app)
    .border({ width: { bottom: 0.5 }, color: this.palette.lineSubtle })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private EmptyStage() {
    Column({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        KettuIcon({ icon: 'check-circle', iconSize: 24, tint: this.palette.ok });
      }
      .width(46)
      .height(46)
      .borderRadius(23)
      .backgroundColor(this.palette.successTint);

      Text(this.view.gone && this.view.count > 0
        ? overviewStrings(this.lang).detailItemGone : overviewStrings(this.lang).queueCaughtUpTitle)
        .fontSize(scaledFont(16, this.textStep()))
        .fontWeight(FontWeight.Bold)
        .fontColor(this.palette.ink);

      if (this.view.gone && this.view.count > 0) {
        Text(overviewStrings(this.lang).detailItemGoneNext)
          .fontSize(scaledFont(13.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .padding({ left: 18, right: 18, top: 10, bottom: 10 })
          .borderRadius(11)
          .backgroundColor(this.palette.control)
          .margin({ top: 4 })
          .onClick((): void => this.stepQueue(1));
      } else {
        Text(overviewStrings(this.lang).queueEmptyNoSelection)
          .fontSize(scaledFont(13.5, this.textStep()))
          .fontColor(this.palette.ink3)
          .textAlign(TextAlign.Center);
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding(24);
  }

  // -------------------------------------------------------------------------
  // Single-Layer Reading Stage (去套壳单一阅读面)
  // -------------------------------------------------------------------------

  @Builder
  private DetailStageScroll(item: UnifiedReviewItem) {
    Scroll() {
      Column({ space: 16 }) {
        // Unified reading header (status pill + waiting duration + title + source subtitle)
        this.StageHeader(item);

        // Context preview chips bar (Diff / Artifacts / Recent thread -> native bindSheet)
        this.ContextChipsRow(item);

        Divider().color(this.palette.lineSubtle);

        // Type-specific single-layer reading body
        Column() {
          if (item.kind === 'blocking' && item.needItem !== undefined) {
            this.BlockingBody(item, item.needItem);
          } else if (item.kind === 'bot_delivery' && item.botRequest !== undefined) {
            this.BotDeliveryBody(item.botRequest);
          } else if (item.kind === 'message' && item.inboxItem !== undefined) {
            this.AgentInboxBody(item, item.inboxItem);
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .enabled(!this.answersWait)
        .opacity(this.answersWait && !this.showsUnifiedBottomDock(item) ? ANSWER_WAIT_OPACITY : 1);
      }
      .width('100%')
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: 18,
        right: 18,
        top: 16,
        bottom: this.showsUnifiedBottomDock(item) ? (this.dockHeight + 16) : (this.bottomInset + 32),
      })
      .alignItems(HorizontalAlign.Start);
    }
    .align(Alignment.Top)
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  @Builder
  private StageHeader(item: UnifiedReviewItem) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(reviewItemTagLabel(item, this.lang))
          .fontSize(scaledFont(11.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.toneFg(reviewItemTone(item)))
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
          .borderRadius(999)
          .backgroundColor(this.toneBg(reviewItemTone(item)));

        if (item.deferred) {
          Text(overviewStrings(this.lang).tagDeferred)
            .fontSize(scaledFont(11, this.textStep()))
            .fontColor(this.palette.ink3)
            .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
            .borderRadius(999)
            .backgroundColor(this.palette.subtle);
        }

        Blank();

        Text(formatWaitingDuration(item.askedAt, Date.now(), this.lang === 'zh-CN'))
          .fontSize(scaledFont(12, this.textStep()))
          .fontFamily(MONO_FONT_FAMILY)
          .fontColor(this.palette.ink3);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      ReviewItemTitle({
        title: reviewItemTitle(item, this.lang),
        itemId: this.desk.idOf(item),
        palette: this.palette,
        textSizeIndex: this.textStep(),
        // The whole command stands in the body.
        lines: reviewItemIsMonoTitle(item, this.lang) ? 3 : 1000,
        drawn: this.drawn,
      })
        .opacity(this.titleOpacity);

      if (reviewItemSubtitle(item, this.store.hosts.length > 1).length > 0) {
        Text(reviewItemSubtitle(item, this.store.hosts.length > 1))
          .fontSize(scaledFont(13, this.textStep()))
          .fontColor(this.palette.ink3);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private ContextChipsRow(item: UnifiedReviewItem) {
    Scroll() {
      Row({ space: 8 }) {
        // Diff chip
        if (this.inlineDiffOf(item) !== undefined || reviewItemProjectPath(item).length > 0) {
          Row({ space: 5 }) {
            KettuIcon({ icon: 'git-compare', iconSize: 13, tint: this.palette.ink2 });
            Text(
              item.kind === 'bot_delivery' && item.botRequest?.delivery?.files !== undefined
                ? fmtOverviewCount(overviewStrings(this.lang).ctxDiffFiles, item.botRequest.delivery.files)
                : overviewStrings(this.lang).ctxDiff
            )
              .fontSize(scaledFont(12.5, this.textStep()))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink2);
          }
          .padding({ left: 11, right: 11, top: 6, bottom: 6 })
          .borderRadius(999)
          .backgroundColor(this.palette.subtle)
          .border({ width: 0.5, color: this.palette.line })
          .onClick((): void => this.openContextSheet('diff'));
        }

        // Artifacts chip
        if (reviewItemArtifacts(item, this.store).length > 0) {
          Row({ space: 5 }) {
            KettuIcon({ icon: 'doc', iconSize: 13, tint: this.palette.control });
            Text(
              reviewItemArtifacts(item, this.store).length === 1
                ? overviewStrings(this.lang).ctxArtifact.replace('{title}', reviewItemArtifacts(item, this.store)[0]?.title ?? '')
                : fmtOverviewCount(overviewStrings(this.lang).ctxArtifacts, reviewItemArtifacts(item, this.store).length)
            )
              .fontSize(scaledFont(12.5, this.textStep()))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control)
              .maxLines(1)
              .constraintSize({ maxWidth: 190 })
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .padding({ left: 11, right: 11, top: 6, bottom: 6 })
          .borderRadius(999)
          .backgroundColor(this.palette.controlTint)
          .border({ width: 0.5, color: this.palette.lineSubtle })
          .onClick((): void => this.openContextSheet('artifact'));
        }

        // Recent thread chip
        if (reviewItemFullSessionId(item) !== undefined) {
          Row({ space: 5 }) {
            KettuIcon({ icon: 'chat', iconSize: 13, tint: this.palette.ink2 });
            Text(overviewStrings(this.lang).ctxThread)
              .fontSize(scaledFont(12.5, this.textStep()))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink2);
          }
          .padding({ left: 11, right: 11, top: 6, bottom: 6 })
          .borderRadius(999)
          .backgroundColor(this.palette.subtle)
          .border({ width: 0.5, color: this.palette.line })
          .onClick((): void => this.openContextSheet('thread'));
        }
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%');
  }

  // -------------------------------------------------------------------------
  // Blocking Request Body
  // -------------------------------------------------------------------------

  @Builder
  private BlockingBody(item: UnifiedReviewItem, need: NeedItem) {
    this.BlockingRequestView(item, need, need.request);
  }

  @Builder
  private BlockingRequestView(item: UnifiedReviewItem, need: NeedItem, req: OpenRequest | undefined) {
    if (req !== undefined && req.kind === 'permission' && req.entry?.permission !== undefined) {
      this.PlainPermissionBody(item, need, req.entry.permission);
    } else if (req !== undefined && req.kind === 'plan' && req.entry?.permission?.plan !== undefined) {
      this.PlanBody(req.entry.permission);
    } else if (req !== undefined && !req.answeredInline && need.sessionId !== undefined) {
      RequestDock({
        store: this.store,
        sessionId: need.sessionId,
        hostId: need.hostId,
        hostName: need.hostName,
        agentName: need.session?.agentName ?? '',
        folder: need.folder,
        requests: [req],
        online: need.hostOnline,
        palette: this.palette,
        lang: this.lang,
        textSizeIndex: this.textStep(),
        isDark: this.isDark,
        hideReplyInstead: true,
        inSheet: true,
        onOpenRequest: (): void => { if (need.sessionId !== undefined) this.onOpenSession(need.sessionId); },
        check: this.checkFor(item),
        onAnswered: (): void => {
          this.store.markRequestAnsweredOptimistically(need.sessionId!, req.id);
          this.store.recordOverviewResolved({
            key: item.key,
            hostId: item.hostId,
            hostName: item.hostName,
            title: reviewItemTitle(item, this.lang),
            answerLabel: overviewStrings(this.lang).detailAnsweredDone,
            declined: false,
            at: Date.now(),
            sessionId: need.sessionId,
            agentId: need.session?.agentId,
            agentName: need.session?.agentName,
            botId: need.botId,
            projectName: need.projectName,
          });
          this.advanceAfterResolve(item.key);
        },
        onOpenDecisionCompare: (decEntry: DecisionEntry, selectedOptionId: string): void => {
          this.compareCheck = this.checkFor(item);
          this.compareDecision = decEntry;
          this.compareInitialOptionId = selectedOptionId;
          this.compareHostId = need.hostId;
          this.compareSessionId = need.sessionId ?? '';
        },
      });
    } else if (req !== undefined && req.kind === 'questions' && req.entry?.question !== undefined && need.sessionId !== undefined) {
      QuestionCard({
        question: req.entry.question,
        agentId: need.session?.agentId ?? '',
        agentName: need.session?.agentName ?? '',
        palette: this.palette,
        strings: stringsFor(this.lang),
        textSizeIndex: this.textStep(),
        online: need.hostOnline,
        isDark: this.isDark,
        onSubmit: (requestId: string, answers: QuestionAnswer[]): Promise<void> =>
          this.answerOnCard(item, async (check: AnswerCheck): Promise<boolean> => {
            const outcome = await this.store.submitQuestion(need.sessionId!, requestId, answers, check);
            if (!this.acceptCardAnswer(outcome)) return false;
            this.store.markRequestAnsweredOptimistically(need.sessionId!, req.id);
            return true;
          }),
      });
    } else if (req !== undefined && req.kind === 'mcp_ask' && req.entry?.permission !== undefined && need.sessionId !== undefined) {
      ElicitationCard({
        request: req.entry.permission,
        palette: this.palette,
        lang: this.lang,
        textSizeIndex: this.textStep(),
        online: need.hostOnline,
        isDark: this.isDark,
        onSubmitForm: (requestId: string, values: Record<string, ElicitationFormValue>): Promise<void> =>
          this.answerOnCard(item, async (check: AnswerCheck): Promise<boolean> => {
            const outcome = await this.store.submitElicitationForm(need.sessionId!, requestId, values, check);
            if (!this.acceptCardAnswer(outcome)) return false;
            this.store.markRequestAnsweredOptimistically(need.sessionId!, req.id);
            return true;
          }),
        onRespondOption: (requestId: string, optionId: string): Promise<void> =>
          this.answerOnCard(item, async (check: AnswerCheck): Promise<boolean> => {
            const outcome = await this.store.resolvePermission(need.sessionId!, requestId, optionId, undefined, check);
            if (!this.acceptCardAnswer(outcome)) return false;
            this.store.markRequestAnsweredOptimistically(need.sessionId!, req.id);
            return true;
          }),
      });
    } else if (req !== undefined && req.kind === 'bot_channel_reply' && req.entry?.botChannelReply !== undefined) {
      BotChannelReplyCard({
        store: this.store,
        hostId: need.hostId,
        entry: req.entry.botChannelReply,
        online: need.hostOnline,
        palette: this.palette,
        lang: this.lang,
        check: this.checkFor(item),
        onAnswered: (): void => this.advanceAfterResolve(item.key),
      });
    } else if (req !== undefined && req.kind === 'bot_work_request' && req.entry?.botWorkRequest !== undefined) {
      BotWorkRequestCard({
        store: this.store,
        hostId: need.hostId,
        entry: req.entry.botWorkRequest,
        palette: this.palette,
        lang: this.lang,
        onOpenSession: (fid: string): void => this.onOpenSession(fid),
        check: this.checkFor(item),
        onAnswered: (): void => this.advanceAfterResolve(item.key),
      });
    } else if (req !== undefined && req.kind === 'genui' && req.entry?.genUi !== undefined && need.sessionId !== undefined) {
      GenUiCard({
        entry: req.entry.genUi,
        online: need.hostOnline,
        palette: this.palette,
        lang: this.lang,
        textSizeIndex: this.textStep(),
        isDark: this.isDark,
        onSaveState: (entryId: string, state: GenUiStateMap): Promise<void> =>
          this.store.genUiSaveState(need.sessionId!, entryId, state),
        onSubmitAction: (
          entryId: string,
          action: string,
          state: GenUiStateMap,
          label?: string,
          summary?: string,
        ): Promise<void> => this.answerOnCard(item, async (check: AnswerCheck): Promise<boolean> => {
          const outcome = await sendAnswer(entryId, check, (): Promise<AnswerOutcome> =>
            this.store.genUiSubmit(need.sessionId!, entryId, action, state, label, summary));
          return this.acceptCardAnswer(outcome);
        }),
        onDismiss: (entryId: string): Promise<void> => this.answerOnCard(item, async (check: AnswerCheck): Promise<boolean> => {
          const outcome = await sendAnswer(entryId, check, (): Promise<AnswerOutcome> =>
            this.store.genUiDismiss(need.sessionId!, entryId));
          return this.acceptCardAnswer(outcome);
        }),
        onPromote: (entryId: string): Promise<string | undefined> =>
          this.store.genUiPromote(need.sessionId!, entryId),
      });
    } else {
      Column({ space: 10 }) {
        Text(need.title)
          .fontSize(scaledFont(14.5, this.textStep()))
          .lineHeight(scaledFont(21, this.textStep()))
          .fontColor(this.palette.ink2);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    }
  }

  @Builder
  private PlainPermissionBody(item: UnifiedReviewItem, need: NeedItem, perm: PermissionRequest) {
    Column({ space: 14 }) {
      if (permissionRiskOf(perm) === 'destructive') {
        Row({ space: 10 }) {
          KettuIcon({ icon: 'alert', iconSize: 18, tint: this.palette.dangerStrong });
          Column({ space: 3 }) {
            Text(overviewStrings(this.lang).detailDestructiveTitle)
              .fontSize(scaledFont(13.5, this.textStep()))
              .fontWeight(FontWeight.Bold)
              .fontColor(this.palette.dangerStrong);
            Text(overviewStrings(this.lang).detailDestructiveBody)
              .fontSize(scaledFont(12.5, this.textStep()))
              .lineHeight(scaledFont(18, this.textStep()))
              .fontColor(this.palette.ink);
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor(this.palette.dangerTint)
        .border({ width: 0.75, color: this.palette.dangerBorder })
        .alignItems(VerticalAlign.Top);
      }

      if (this.lastAgentMsgOf(item).length > 0) {
        Text(this.lastAgentMsgOf(item))
          .fontSize(scaledFont(14, this.textStep()))
          .lineHeight(scaledFont(20.5, this.textStep()))
          .fontColor(this.palette.prose);
      }

      // Command / target facts
      Column({ space: 8 }) {
        PermissionTargetBox({
          request: perm,
          folder: need.folder,
          open: this.targetOpen(perm),
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textStep(),
          onOpenChange: (open: boolean): void => this.setTargetOpen(perm, open),
        });
        if (need.folder.length > 0) {
          this.FactRow(overviewStrings(this.lang).detailFactDirectory, need.folder, true);
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);

      if (perm.diff !== undefined) {
        DiffBlock({
          diff: perm.diff,
          palette: this.palette,
          textSizeIndex: this.textStep(),
        });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private PlanBody(perm: PermissionRequest) {
    Column({ space: 12 }) {
      if (perm.plan !== undefined && perm.plan.markdown.trim().length > 0) {
        MarkdownText({
          blocks: parseMarkdown(perm.plan.markdown),
          palette: this.palette,
          language: this.lang,
          textSizeIndex: this.textStep(),
          isDark: this.isDark,
        });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  // -------------------------------------------------------------------------
  // Bot Worktree Pending Delivery Body
  // -------------------------------------------------------------------------

  private botDeliveryLeadText(req: BotRequest): string {
    const s = overviewStrings(this.lang);
    const stopped = req.delivery !== undefined ? botDeliveryStoppedKind(req.delivery) : null;
    if (stopped === 'merge') return s.detailBotDeliveryMergeStopped;
    if (stopped === 'pr') return s.detailBotDeliveryPrStopped;
    if (stopped === 'steps') {
      return s.detailBotDeliveryStuck.replace('{project}', req.projectName || basenameOfFolder(req.projectPath ?? ''));
    }
    return req.delivery?.held === true ? s.detailBotDeliveryHeld : s.detailBotDeliveryNoRule;
  }

  private botDeliveryStatsText(req: BotRequest): string {
    const d = req.delivery;
    if (d === undefined) return '';
    const parts: string[] = [];
    if (d.files !== undefined) {
      parts.push(fmtOverviewCount(overviewStrings(this.lang).detailBotDeliveryFiles, d.files));
    }
    if (d.added !== undefined || d.removed !== undefined) {
      parts.push(`+${d.added ?? 0} / −${d.removed ?? 0}`);
    }
    return parts.join(' · ');
  }

  @Builder
  private BotDeliveryBody(req: BotRequest) {
    Column({ space: 14 }) {
      if (req.delivery !== undefined) {
        Text(this.botDeliveryLeadText(req))
          .fontSize(scaledFont(14, this.textStep()))
          .lineHeight(scaledFont(20.5, this.textStep()))
          .fontColor(this.palette.prose);

        // Structured facts
        Column({ space: 0 }) {
          if (req.delivery.base !== undefined && req.delivery.base.length > 0) {
            this.FactRow(overviewStrings(this.lang).detailBotDeliveryBase, req.delivery.base, true);
          }
          if (req.delivery.files !== undefined || req.delivery.added !== undefined || req.delivery.removed !== undefined) {
            this.FactRow(overviewStrings(this.lang).detailBotDeliveryStats, this.botDeliveryStatsText(req), true);
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .borderRadius(12)
        .backgroundColor(this.palette.subtle)
        .border({ width: 0.5, color: this.palette.lineSubtle });

        // Verification checks list
        if (req.delivery.checks.length > 0) {
          Column({ space: 6 }) {
            Text(overviewStrings(this.lang).detailBotDeliveryChecks)
              .fontSize(scaledFont(12, this.textStep()))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);

            ForEach(
              req.delivery.checks,
              (chk: BotDeliveryCheck) => {
                Row({ space: 8 }) {
                  KettuIcon({
                    icon: chk.ok ? 'check-circle' : 'x-circle',
                    iconSize: 14,
                    tint: chk.ok ? this.palette.ok : this.palette.danger,
                  });
                  Text(chk.count !== undefined ? `${chk.name} (${chk.count})` : chk.name)
                    .fontSize(scaledFont(13, this.textStep()))
                    .fontColor(this.palette.ink);
                }
                .alignItems(VerticalAlign.Center);
              },
              (chk: BotDeliveryCheck): string => `${chk.name}:${chk.ok}`,
            );
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  // -------------------------------------------------------------------------
  // Non-Blocking `agentInbox` Body (`hand_off` / `default_chosen` / `report` / `failed`)
  // -------------------------------------------------------------------------

  @Builder
  private AgentInboxBody(item: UnifiedReviewItem, msg: AgentInboxItem) {
    Column({ space: 14 }) {
      if (msg.kind === 'default_chosen') {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'info', iconSize: 15, tint: this.palette.info });
          Text(overviewStrings(this.lang).detailDefaultChosenHint)
            .fontSize(scaledFont(13, this.textStep()))
            .lineHeight(scaledFont(18.5, this.textStep()))
            .fontColor(this.palette.ink2)
            .layoutWeight(1);
        }
        .width('100%')
        .padding(11)
        .borderRadius(12)
        .backgroundColor(this.palette.infoTint)
        .alignItems(VerticalAlign.Top);
      }

      if (msg.context !== undefined && msg.context.trim().length > 0) {
        MarkdownText({
          blocks: parseMarkdown(msg.context),
          palette: this.palette,
          language: this.lang,
          textSizeIndex: this.textStep(),
          isDark: this.isDark,
        });
      }

      // Selectable options list
      if (msg.options !== undefined && msg.options.length > 0) {
        Column({ space: 8 }) {
          ForEach(
            msg.options,
            (opt: AgentInboxOption) => {
              this.InboxOptionCard(item, opt);
            },
            (opt: AgentInboxOption): string => `${opt.id}:${this.selectedOptionId === opt.id}`,
          );
        }
        .width('100%');
      }

      // Grouped facts
      if (msg.facts !== undefined && msg.facts.length > 0) {
        Column({ space: 0 }) {
          ForEach(
            msg.facts,
            (fact: AgentInboxFact, idx: number) => {
              Column() {
                if (idx > 0) Divider().color(this.palette.lineSubtle);
                this.FactRow(fact.label, fact.value, fact.mono === true);
              }
              .width('100%');
            },
            (fact: AgentInboxFact): string => `${fact.label}:${fact.value}`,
          );
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 4, bottom: 4 })
        .borderRadius(12)
        .backgroundColor(this.palette.subtle)
        .border({ width: 0.5, color: this.palette.lineSubtle });
      }

      // External action link
      if (msg.link !== undefined) {
        Row({ space: 10 }) {
          KettuIcon({ icon: 'link', iconSize: 15, tint: this.palette.control });
          Column({ space: 2 }) {
            Text(msg.link.label)
              .fontSize(scaledFont(13.5, this.textStep()))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (msg.link.subtitle !== undefined && msg.link.subtitle.length > 0) {
              Text(msg.link.subtitle)
                .fontSize(scaledFont(12, this.textStep()))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
          KettuIcon({ icon: 'external', iconSize: 13, tint: this.palette.control });
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .borderRadius(12)
        .backgroundColor(this.palette.controlTint)
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          if (this.onOpenLink !== undefined && msg.link !== undefined) {
            this.onOpenLink(msg.link.url);
          }
        });
      }

      // Quick-reply suggestion chips
      if (msg.suggestions !== undefined && msg.suggestions.length > 0) {
        Column({ space: 6 }) {
          Text(overviewStrings(this.lang).detailSuggestions)
            .fontSize(scaledFont(12, this.textStep()))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(
              msg.suggestions,
              (sug: string) => {
                Text(sug)
                  .fontSize(scaledFont(12.5, this.textStep()))
                  .fontColor(this.palette.ink)
                  .padding({ left: 11, right: 11, top: 6, bottom: 6 })
                  .borderRadius(999)
                  .backgroundColor(this.palette.subtle)
                  .border({ width: 0.5, color: this.palette.line })
                  .margin({ right: 6, bottom: 6 })
                  .onClick((): void => {
                    this.noteText = sug;
                  });
              },
              (sug: string): string => sug,
            );
          }
          .width('100%');
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private InboxOptionCard(item: UnifiedReviewItem, opt: AgentInboxOption) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.selectedOptionId === opt.id) {
            Column().width(9).height(9).borderRadius(4.5).backgroundColor(this.palette.control);
          }
        }
        .width(18)
        .height(18)
        .borderRadius(9)
        .border({
          width: 1.5,
          color: this.selectedOptionId === opt.id ? this.palette.control : this.palette.lineStrong,
        });

        Text(opt.title)
          .fontSize(scaledFont(14.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .layoutWeight(1);

        if (opt.recommended === true) {
          Text(overviewStrings(this.lang).detailRecommended)
            .fontSize(scaledFont(11, this.textStep()))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ok)
            .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
            .borderRadius(999)
            .backgroundColor(this.palette.successTint);
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (opt.summary !== undefined && opt.summary.length > 0) {
        Text(opt.summary)
          .fontSize(scaledFont(13, this.textStep()))
          .lineHeight(scaledFont(18.5, this.textStep()))
          .fontColor(this.palette.ink2)
          .padding({ left: 26 });
      }

      if (opt.preview !== undefined) {
        this.OptionPreviewImage(item, opt);
      }

      if ((opt.pros !== undefined && opt.pros.length > 0) || (opt.cons !== undefined && opt.cons.length > 0)) {
        Column({ space: 3 }) {
          if (opt.pros !== undefined) {
            ForEach(
              opt.pros,
              (p: string) => {
                Text(`+ ${p}`)
                  .fontSize(scaledFont(12, this.textStep()))
                  .fontColor(this.palette.ok);
              },
              (p: string): string => `pro:${p}`,
            );
          }
          if (opt.cons !== undefined) {
            ForEach(
              opt.cons,
              (c: string) => {
                Text(`− ${c}`)
                  .fontSize(scaledFont(12, this.textStep()))
                  .fontColor(this.palette.danger);
              },
              (c: string): string => `con:${c}`,
            );
          }
        }
        .width('100%')
        .padding({ left: 26, top: 2 })
        .alignItems(HorizontalAlign.Start);
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.selectedOptionId === opt.id ? this.palette.selected : this.palette.card)
    .border({
      width: this.selectedOptionId === opt.id ? 1.25 : 0.75,
      color: this.selectedOptionId === opt.id ? this.palette.control : this.palette.lineSubtle,
    })
    .alignItems(HorizontalAlign.Start)
    .onClick((): void => {
      this.selectedOptionId = this.selectedOptionId === opt.id ? '' : opt.id;
    });
  }

  @Builder
  private OptionPreviewImage(item: UnifiedReviewItem, opt: AgentInboxOption) {
    this.OptionPreviewResolved(
      reviewItemFullSessionId(item) ?? '',
      opt.preview !== undefined ? (agentInboxPreferredImageBlob(opt.preview) ?? '') : '',
    );
  }

  @Builder
  private OptionPreviewResolved(fullSid: string, hash: string) {
    if (fullSid.length > 0 && hash.length > 0 && this.store.sessionBlobUrl(fullSid, hash) !== undefined) {
      Image(this.store.sessionBlobUrl(fullSid, hash)!)
        .width('100%')
        .height(140)
        .objectFit(ImageFit.Cover)
        .borderRadius(8)
        .margin({ left: 26, top: 4 });
    }
  }

  @Builder
  private FactRow(label: string, value: string, mono: boolean) {
    Row({ space: 10 }) {
      Text(label)
        .fontSize(scaledFont(12.5, this.textStep()))
        .fontColor(this.palette.ink3)
        .constraintSize({ minWidth: 64 });
      Text(value)
        .fontSize(scaledFont(12.5, this.textStep()))
        .fontFamily(mono ? MONO_FONT_FAMILY : undefined)
        .fontColor(this.palette.ink)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .width('100%')
    .padding({ top: 7, bottom: 7 })
    .alignItems(VerticalAlign.Top);
  }

  // -------------------------------------------------------------------------
  // Sticky Bottom Unified Action Dock
  // -------------------------------------------------------------------------

  @Builder
  private StickyActionDock(item: UnifiedReviewItem) {
    Column({ space: 0 }) {
      Column({ space: 8 }) {
        // Optional note / answer input for permissions, plans, and agentInbox items
        if (item.kind !== 'bot_delivery') {
          TextInput({
            text: this.noteText,
            placeholder: this.isPlanApproval(item)
              ? overviewStrings(this.lang).detailNotePlaceholderPlan
              : (item.kind === 'message' && item.inboxItem !== undefined && homeMessageViewModeOf(item.inboxItem) === 'question'
                ? overviewStrings(this.lang).detailAnswerPlaceholder
                : overviewStrings(this.lang).detailNotePlaceholder),
          })
            .height(38)
            .fontSize(scaledFont(13.5, this.textStep()))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .padding({ left: 12, right: 12 })
            .onChange((val: string): void => { this.noteText = val; });
        }

        // Action buttons tailored to item kind
        if (item.kind === 'blocking' && item.needItem !== undefined && this.isPlainPermission(item)) {
          this.PlainPermissionDockButtons(item, item.needItem, item.needItem.request!.entry!.permission!);
        } else if (item.kind === 'blocking' && item.needItem !== undefined && this.isPlanApproval(item)) {
          this.PlanDockButtons(item, item.needItem, item.needItem.request!.entry!.permission!);
        } else if (item.kind === 'bot_delivery' && item.botRequest !== undefined) {
          this.BotDeliveryDockButtons(item, item.botRequest);
        } else if (item.kind === 'message' && item.inboxItem !== undefined) {
          this.AgentInboxDockButtons(item, item.inboxItem);
        }
      }
      .enabled(!this.answersWait)
      .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
      .width('100%')
      .constraintSize({ maxWidth: 680 })
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .borderRadius(18)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, dockBlurOptions(this.isDark, this.palette.card))
      .border({ width: 0.5, color: this.isDark ? '#30FFFFFF' : this.palette.line })
      .shadow({ radius: 12, color: this.isDark ? '#40000000' : '#16000000', offsetY: 3 })
      .clip(true);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 12, right: 12, bottom: this.embedded ? 12 : (this.bottomInset + 10) })
    .onAreaChange((_before: Area, now: Area): void => {
      const height = Number(now.height);
      if (Math.abs(height - this.dockHeight) >= 1) this.dockHeight = height;
    });
  }

  private permissionActions(perm: PermissionRequest): DockAction[] {
    const s = overviewStrings(this.lang);
    const actions: DockAction[] = [{ id: 'later', label: s.detailLater, tone: 'plain' }];
    const deny = batchDenyOption(perm);
    if (deny !== undefined) {
      const label = deny.kind === 'reject_always' ? s.detailDenyAlways : s.detailDeny;
      actions.push({ id: 'deny', label, tone: 'danger' });
    }
    const step = this.allowStep(perm);
    if (step !== 'now') {
      const rs = requestStrings(this.lang);
      if (step === 'open') actions.push({ id: 'open', label: rs.targetOpen, tone: 'main' });
      if (step === 'elsewhere') actions.push({ id: 'open', label: rs.open, tone: 'main' });
      return actions;
    }
    const always = this.findAllowAlwaysOption(perm);
    if (always !== undefined) {
      const label = always.optionId === '__kettu_allow_session__' ? s.detailAllowSession : s.detailAllowAlways;
      actions.push({ id: 'always', label, tone: 'plain' });
    }
    if (perm.options.length > 0) {
      actions.push({
        id: 'once',
        label: s.detailAllowOnce,
        tone: permissionRiskOf(perm) === 'destructive' ? 'main_danger' : 'main',
      });
    }
    return actions;
  }

  private onPermissionAction(item: UnifiedReviewItem, need: NeedItem, perm: PermissionRequest, id: string): void {
    if (id === 'later') {
      void this.deferActiveItem(item);
      return;
    }
    if (id === 'open') {
      if (this.allowStep(perm) !== 'elsewhere') this.setTargetOpen(perm, true);
      else if (need.sessionId !== undefined) this.onOpenSession(need.sessionId);
      return;
    }
    let option: PermissionOption | undefined = undefined;
    if (id === 'deny') option = batchDenyOption(perm);
    else if (id === 'always') option = this.findAllowAlwaysOption(perm);
    else if (id === 'once') option = batchAllowOnceOption(perm) ?? perm.options[0];
    if (option !== undefined) void this.submitPlainPermission(item, need, perm, option);
  }

  @Builder
  private PlainPermissionDockButtons(item: UnifiedReviewItem, need: NeedItem, perm: PermissionRequest) {
    DockActionRow({
      actions: this.permissionActions(perm),
      rowWidth: this.dockRowWidth,
      busy: this.submitting,
      palette: this.palette,
      textSizeIndex: this.textStep(),
      onAction: (id: string): void => this.onPermissionAction(item, need, perm, id),
    });
  }

  @Builder
  private PlanDockButtons(item: UnifiedReviewItem, need: NeedItem, perm: PermissionRequest) {
    Row({ space: 8 }) {
      Text(overviewStrings(this.lang).detailRequestChanges)
        .fontSize(scaledFont(13.5, this.textStep()))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .borderRadius(11)
        .backgroundColor(this.palette.subtle)
        .border({ width: 0.5, color: this.palette.line })
        .opacity(this.submitting ? 0.5 : 1)
        .onClick((): void => { void this.submitPlanDecision(item, need, perm, false); });

      Text(overviewStrings(this.lang).detailApprovePlan)
        .fontSize(scaledFont(13.5, this.textStep()))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .layoutWeight(1)
        .padding({ top: 10, bottom: 10 })
        .borderRadius(11)
        .backgroundColor(this.palette.control)
        .opacity(this.submitting ? 0.5 : 1)
        .onClick((): void => { void this.submitPlanDecision(item, need, perm, true); });
    }
    .width('100%')
    .alignItems(VerticalAlign.Center);
  }

  private botDeliveryActions(req: BotRequest): BotDeliveryAction[] {
    return req.delivery !== undefined ? botDeliveryAvailableActions(req.delivery) : [];
  }

  private botDeliveryActionLabel(req: BotRequest, action: BotDeliveryAction): string {
    const s = overviewStrings(this.lang);
    if (action === 'continue') return s.detailBotDeliveryContinue;
    if (action === 'push_pr') return s.detailBotDeliveryPushPr;
    if (action === 'discard') return s.detailBotDeliveryDiscard;
    const base = req.delivery?.base ?? '';
    return base.length > 0 ? s.detailBotDeliveryMerge.replace('{base}', base) : s.detailBotDeliveryMergeAny;
  }

  private deliveryDockActions(req: BotRequest): DockAction[] {
    const available = this.botDeliveryActions(req);
    const actions: DockAction[] = [];
    if (available.includes('discard')) {
      actions.push({ id: 'discard', label: this.botDeliveryActionLabel(req, 'discard'), tone: 'danger' });
    }
    if (available.includes('push_pr')) {
      actions.push({ id: 'push_pr', label: this.botDeliveryActionLabel(req, 'push_pr'), tone: 'plain' });
    }
    if (available.includes('continue')) {
      actions.push({ id: 'continue', label: this.botDeliveryActionLabel(req, 'continue'), tone: 'main' });
    } else if (available.includes('merge')) {
      actions.push({ id: 'merge', label: this.botDeliveryActionLabel(req, 'merge'), tone: 'main' });
    }
    return actions;
  }

  @Builder
  private BotDeliveryDockButtons(item: UnifiedReviewItem, req: BotRequest) {
    DockActionRow({
      actions: this.deliveryDockActions(req),
      rowWidth: this.dockRowWidth,
      busy: this.submitting,
      palette: this.palette,
      textSizeIndex: this.textStep(),
      onAction: (id: string): void => { void this.submitBotDelivery(item, req, id as BotDeliveryAction); },
    });
  }

  private inboxPrimaryAction(msg: AgentInboxItem): HomeMessagePrimaryAction {
    return resolveHomeMessagePrimary(msg, {
      option: this.selectedOptionId.length > 0 ? this.selectedOptionId : undefined,
      text: this.noteText,
    }).action;
  }

  private inboxSecondaryAction(msg: AgentInboxItem): 'archive' | 'decline' | undefined {
    return homeMessageSecondary(msg, this.inboxPrimaryAction(msg));
  }

  private inboxPrimaryLabel(msg: AgentInboxItem): string {
    const s = overviewStrings(this.lang);
    const action = this.inboxPrimaryAction(msg);
    if (action === 'archive') return s.detailArchive;
    if (action === 'approve') return s.detailApprove;
    return action === 'keep_default' ? s.detailKeepDefault : s.detailSend;
  }

  /** The buttons read the note themselves: a value handed to a builder stays as it was when it was first drawn. */
  @Builder
  private AgentInboxDockButtons(item: UnifiedReviewItem, msg: AgentInboxItem) {
    Row({ space: 8 }) {
      Text(overviewStrings(this.lang).detailLater)
        .fontSize(scaledFont(13, this.textStep()))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink2)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .borderRadius(11)
        .backgroundColor(this.palette.subtle)
        .opacity(this.submitting ? 0.5 : 1)
        .onClick((): void => { void this.deferActiveItem(item); });

      if (this.inboxSecondaryAction(msg) !== undefined) {
        Text(this.inboxSecondaryAction(msg) === 'archive' ? overviewStrings(this.lang).detailArchive : overviewStrings(this.lang).detailDecline)
          .fontSize(scaledFont(13.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.inboxSecondaryAction(msg) === 'archive' ? this.palette.ink : this.palette.dangerStrong)
          .padding({ left: 13, right: 13, top: 10, bottom: 10 })
          .borderRadius(11)
          .backgroundColor(this.inboxSecondaryAction(msg) === 'archive' ? this.palette.subtle : this.palette.dangerTint)
          .opacity(this.submitting ? 0.5 : 1)
          .onClick((): void => {
            const answer = this.inboxSecondaryAction(msg);
            if (answer !== undefined) void this.submitAgentInbox(item, msg, answer);
          });
      }

      Text(this.inboxPrimaryLabel(msg))
        .fontSize(scaledFont(13.5, this.textStep()))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .layoutWeight(1)
        .padding({ top: 10, bottom: 10 })
        .borderRadius(11)
        .backgroundColor(this.palette.control)
        .opacity(this.submitting ? 0.5 : 1)
        .onClick((): void => this.handlePrimaryInboxSubmit(item, msg));
    }
    .width('100%')
    .alignItems(VerticalAlign.Center);
  }
}
