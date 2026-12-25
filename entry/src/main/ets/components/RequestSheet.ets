// Global swipeable RequestSheet modal pager allowing every pending request across all computers
// to be answered in-place without leaving the current screen.

import {
  AnswerNotShown,
  AnswerPause,
  askedRequestOf,
  DrawnItem,
  extractLastAgentMessage,
  inboxFilterMatches,
  inboxNeedCategoryOf,
  pagerIndex,
  requestTakes,
  SecondTap,
  sendAnswer,
  taskNeedKey,
} from '@kettu/kit';
import type {
  AnswerCheck,
  AskedRequest,
  DecisionEntry,
  ElicitationFormValue,
  GenUiStateMap,
  InboxNeedFilter,
  OpenRequest,
  QuestionAnswer,
  TaskViewSummary,
} from '@kettu/kit';
import type { AnswerOutcome, AppStore } from '../state/AppStore';
import type { BotActionError } from '../state/BotActionFeedback';
import {
  evaluateAnswerOutcome,
  formatRequestAnswerError,
  isNotFoundAnswerError,
} from '../state/RequestAnswerFeedback';
import { ownAnswers } from '../state/HostSessions';
import type { NeedItem, PendingSessionAskState } from '../state/RequestStore';
import type { ThemePalette } from '../theme/Palette';
import { overviewStrings } from '../theme/OverviewStrings';
import { projectStrings } from '../theme/ProjectStrings';
import { requestStrings } from '../theme/RequestStrings';
import { routineCopy } from '../theme/RoutineStrings';
import { stringsFor } from '../theme/Strings';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { BOTTOM_INSET_KEY, HOST_FOREGROUND_KEY } from '../entryability/EntryAbility';
import { ANSWER_WAIT_OPACITY, showSwitchedTitle } from './AnswerSwitch';
import { BotChannelReplyCard, BotDeliveryCard, BotWorkRequestCard } from './BotThreadCardsV2';
import { DecisionCompareSheet } from './DecisionCards';
import { ElicitationCard } from './ElicitationCards';
import { HostIcon } from './HostIcon';
import { KettuIcon } from './KettuIcon';
import { QuestionCard } from './QuestionCard';
import { NeedSourceMark } from './RequestBar';
import { needItemSummary } from './RequestCopy';
import { ReviewItemTitle } from './ReviewItemTitle';
import { RequestDock } from './RequestDock';
import { TurnDots } from './TurnDots';
import { GenUiCard } from './WorkflowGenUiCards';
import { Scrim } from './Scrim';

function formatShortRelativeClock(ts: number, lang: AppLanguage): string {
  if (ts <= 0) return '';
  const diffSec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
  if (diffSec < 60) return lang === 'zh-CN' ? '刚刚' : 'now';
  const mins = Math.floor(diffSec / 60);
  if (mins < 60) return lang === 'zh-CN' ? `${mins} 分钟前` : `${mins}m`;
  const hrs = Math.floor(mins / 60);
  if (hrs < 24) return lang === 'zh-CN' ? `${hrs} 小时前` : `${hrs}h`;
  const days = Math.floor(hrs / 24);
  return lang === 'zh-CN' ? `${days} 天前` : `${days}d`;
}

@Component
export struct RequestSheet {
  @ObjectLink @Watch('onItemsChanged') store: AppStore;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  @Prop initialItemId: string = '';
  @Prop scopeHostId: string | null = null;
  @Prop inboxFilter: InboxNeedFilter = 'all';
  @State activeIndex: number = 0;
  /** The request shown took the place of one handled elsewhere a moment ago; see `AnswerPause`. */
  @State answersWait: boolean = false;
  @State titleOpacity: number = 1;
  private pause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => {
    this.answersWait = waits;
    const item = this.current();
    if (waits && !this.pause.isOpening && !this.pause.isRevealing && item !== undefined) {
      const summary = needItemSummary(item, this.askStateFor(item), this.taskViewFor(item), this.lang);
      showSwitchedTitle(this.getUIContext(), `${item.title}, ${summary}`, this.store.reduceMotion,
        (opacity: number): void => { this.titleOpacity = opacity; });
    }
  });
  /** `NeedItem.id` of the item shown: it stays while others come and go around it. */
  @State shownId: string = '';
  /** The item on the screen, as its title tells; see `ReviewItemTitle`. */
  private drawn: DrawnItem = new DrawnItem();
  @State redraws: number = 0;
  @State justSaidExpanded: boolean = false;
  @State compareDecision: DecisionEntry | null = null;
  @State compareInitialOptionId: string = '';
  @State compareHostId: string = '';
  @State compareSessionId: string = '';
  private compareItem: NeedItem | undefined = undefined;
  private compareCheck: AnswerCheck | undefined = undefined;
  private secondTap: SecondTap = new SecondTap();
  private answering: boolean = false;
  onDismiss: () => void = () => {};
  onOpenItem: (item: NeedItem) => void = () => {};
  onOpenSession: (sessionId: string) => void = () => {};

  aboutToAppear(): void {
    this.store.refreshPendingAsks();
    const list = this.items();
    if (this.initialItemId.length > 0) {
      const found = list.findIndex((it: NeedItem): boolean => it.id === this.initialItemId);
      if (found >= 0) {
        this.activeIndex = found;
      }
    }
    this.shownId = this.current()?.id ?? '';
    this.secondTap.choose(this.shownAnswerId());
    this.pause.setActive(this.hostForeground);
    this.pauseIfMoved();
    this.ensureJustSaidLoaded();
  }

  /** Stays on the item shown, or takes the one in its place once it is gone. */
  onItemsChanged(): void {
    const index = this.safeIndex();
    const id = this.items()[index]?.id ?? '';
    if (this.activeIndex !== index) this.activeIndex = index;
    this.pauseIfMoved();
    if (this.shownId === id) return;
    this.shownId = id;
    this.secondTap.show(this.shownAnswerId(), Date.now());
    this.justSaidExpanded = false;
    this.ensureJustSaidLoaded();
  }

  aboutToDisappear(): void {
    this.pause.dispose();
  }

  onForegroundChanged(): void {
    this.pause.setActive(this.hostForeground);
  }

  private pauseIfMoved(): void {
    const item = this.current();
    this.pause.show(item === undefined ? undefined : this.askedOf(item));
  }

  private askedOf(item: NeedItem): AskedRequest {
    const req = this.activeRequestOf(item);
    if (req !== undefined) return askedRequestOf(item.sessionId ?? item.id, req);
    if (item.task !== undefined) {
      const view = this.taskViewFor(item);
      const need = view !== undefined && view.needs.length > 0 ? view.needs[0] : undefined;
      if (need !== undefined) {
        return { key: `${item.id}\n${taskNeedKey(need)}`, answers: [], loading: false };
      }
    }
    return { key: item.id, answers: [], loading: true };
  }

  private items(): NeedItem[] {
    const raw = this.scopeHostId !== null
      ? this.store.globalNeedItems([this.scopeHostId])
      : this.store.globalNeedItems();
    if (this.inboxFilter === 'all') return raw;
    return raw.filter((item: NeedItem): boolean =>
      inboxFilterMatches(inboxNeedCategoryOf(item.request, item.session?.needsYouReason), this.inboxFilter));
  }

  private safeIndex(): number {
    const list = this.items();
    if (list.length === 0) return 0;
    return pagerIndex(list.map((it: NeedItem): string => it.id), this.shownId, this.activeIndex);
  }

  private current(): NeedItem | undefined {
    const list = this.items();
    if (list.length === 0) return undefined;
    return list[this.safeIndex()];
  }

  private step(delta: number): void {
    const len = this.items().length;
    if (len <= 1) return;
    const next = (this.safeIndex() + delta + len) % len;
    this.activeIndex = next;
    this.shownId = this.items()[next].id;
    this.secondTap.choose(this.shownAnswerId());
    this.pause.choose();
    this.pauseIfMoved();
    this.justSaidExpanded = false;
    this.ensureJustSaidLoaded();
  }

  private askStateFor(item: NeedItem): PendingSessionAskState | undefined {
    if (item.sessionId === undefined) return undefined;
    return this.store.pendingAsksBySession[item.sessionId];
  }

  private taskViewFor(item: NeedItem): TaskViewSummary | undefined {
    if (item.task === undefined) return undefined;
    return this.store.taskViewFor(item.hostId, item.task.id);
  }

  private activeRequestOf(item: NeedItem): OpenRequest | undefined {
    if (item.request !== undefined) return item.request;
    const state = this.askStateFor(item);
    if (state !== undefined && state.requests.length > 0) {
      return state.requests[0];
    }
    return undefined;
  }

  /** Names the item together with what it asks; the title drawn for it carries this. */
  private answerIdOf(item: NeedItem): string {
    const req = this.activeRequestOf(item);
    return `${item.id}\u0001${req?.id ?? ''}\u0001${req?.entry?.permission?.requestId ?? ''}`;
  }

  private shownAnswerId(): string {
    const item = this.current();
    return item === undefined ? '' : this.answerIdOf(item);
  }

  /**
   * A builder keeps the item it was called with, so this is the `ForEach` key of all that is drawn
   * from it: another item is drawn anew as a whole, name, request and buttons.
   */
  private revisionOf(item: NeedItem): string {
    const state = this.askStateFor(item);
    return [
      `${this.redraws}`, this.answerIdOf(item), item.title, item.projectName, item.hostName, `${item.hostOnline}`,
      `${state?.loading === true}`, `${state?.failure !== undefined}`,
      needItemSummary(item, state, this.taskViewFor(item), this.lang),
      // Its changes, plan and answers may change while the line that names it stays.
      JSON.stringify(this.activeRequestOf(item)?.entry?.permission) ?? '',
    ].join('\u0001');
  }

  /** Goes along with an answer of `item` to where it is sent, and stops it there when another item is shown. */
  private checkFor(item: NeedItem): AnswerCheck {
    const id = this.answerIdOf(item);
    const req = this.activeRequestOf(item);
    return (sentTo: string): void => {
      const shown = this.current();
      if (shown !== undefined && this.answerIdOf(shown) === id && this.drawn.id === id &&
        req !== undefined && requestTakes(req, sentTo)) {
        // Without a word: the first tap was sent.
        if (this.secondTap.drops(id, Date.now())) throw new AnswerNotShown('');
        return;
      }
      this.redraws += 1;
      const text = overviewStrings(this.lang).detailItemChanged;
      this.store.showToast(text, '', undefined, 'alert');
      throw new AnswerNotShown(text);
    };
  }

  /** Sends an answer given on a card that does not take the check itself, then moves on. */
  private async answerOnCard(item: NeedItem, send: (check: AnswerCheck) => Promise<AnswerOutcome>): Promise<void> {
    if (this.answering) return;
    this.answering = true;
    try {
      const outcome = await send(this.checkFor(item));
      const decision = evaluateAnswerOutcome(outcome, this.lang);
      if (!decision.leaveRequest) {
        if (item.sessionId !== undefined) this.store.clearActionIssue(item.sessionId);
        if (decision.message.length > 0) {
          this.store.showToast(decision.message, '', undefined, 'alert', 4.5);
        }
        return;
      }
    } catch (err) {
      if (err instanceof AnswerNotShown) return;
      if (isNotFoundAnswerError(err as Object)) {
        this.store.showToast(this.store.requestsGoneText());
        this.handleAnswered(item);
        return;
      }
      if (item.sessionId !== undefined) this.store.clearActionIssue(item.sessionId);
      this.store.showToast(formatRequestAnswerError(err as BotActionError, this.lang), '', undefined, 'alert', 4.5);
      return;
    } finally {
      this.answering = false;
    }
    this.handleAnswered(item);
  }

  private lastAgentMessageFor(item: NeedItem): string {
    if (item.sessionId === undefined) return '';
    const thread = this.store.threads[item.sessionId];
    const outputs = this.store.sessionOutputsFor(item.hostId, item.sessionId);
    return extractLastAgentMessage(thread?.entries, outputs?.reply);
  }

  private ensureJustSaidLoaded(): void {
    const item = this.current();
    if (item === undefined || item.sessionId === undefined || !item.hostOnline) return;
    const req = this.activeRequestOf(item);
    if (req === undefined || req.kind !== 'permission') return;
    if (this.lastAgentMessageFor(item).length > 0) return;
    void this.store.refreshSessionOutputs(item.hostId, item.sessionId, item.session?.updatedAt ?? item.askedAt);
  }

  private justSaidFadeStart(): string {
    return '#00' + this.palette.subtle.substring(1);
  }

  private handleAnswered(item: NeedItem): void {
    const req = this.activeRequestOf(item);
    if (item.sessionId !== undefined) {
      this.store.markRequestAnsweredOptimistically(item.sessionId, req?.id);
    }
    this.justSaidExpanded = false;
    if (this.items().length === 0) {
      this.onDismiss();
    } else {
      this.onItemsChanged();
      this.ensureJustSaidLoaded();
    }
  }

  private jumpLabel(item: NeedItem): string {
    const ps = projectStrings(this.lang);
    if (item.kind === 'bot_work' && item.botName !== undefined && item.botName.length > 0) {
      return ps.openBotName.replace('{name}', item.botName);
    }
    if (item.kind === 'task') {
      return ps.openTask;
    }
    if (item.kind === 'routine_run') {
      return routineCopy(this.lang).openRun;
    }
    return ps.openSession;
  }

  private headerSubtitle(item: NeedItem): string {
    const parts: string[] = [];
    if (item.projectName.length > 0) parts.push(item.projectName);
    if (item.parentTitle !== undefined && item.parentTitle.length > 0) parts.push(item.parentTitle);
    parts.push(item.hostName);
    const clock = formatShortRelativeClock(item.askedAt, this.lang);
    if (clock.length > 0) parts.push(clock);
    return parts.join(' · ');
  }

  @Builder
  private JustSaidBlock(message: string) {
    Column({ space: 4 }) {
      Text(requestStrings(this.lang).itJustSaid)
        .fontSize(scaledFont(11.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3);

      Stack({ alignContent: Alignment.Bottom }) {
        Text(message)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .lineHeight(scaledFont(18.5, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(this.justSaidExpanded ? 500 : 3)
          .textOverflow({ overflow: TextOverflow.Clip })
          .width('100%');

        if (!this.justSaidExpanded) {
          Column()
            .width('100%')
            .height(22)
            .hitTestBehavior(HitTestMode.None)
            .linearGradient({
              angle: 180,
              colors: [
                [this.justSaidFadeStart(), 0],
                [this.palette.subtle, 1],
              ],
            });
        }
      }
      .width('100%');
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(this.palette.subtle)
    .border({ width: 0.5, color: this.palette.lineSubtle })
    .margin({ bottom: 10 })
    .onClick((): void => {
      this.justSaidExpanded = !this.justSaidExpanded;
    });
  }

  @Builder
  private ResolvedRequestBody(item: NeedItem, req: OpenRequest) {
    Column({ space: 0 }) {
      if (!req.answeredInline && item.sessionId !== undefined) {
        RequestDock({
          store: this.store,
          sessionId: item.sessionId,
          hostId: item.hostId,
          hostName: item.hostName,
          agentName: item.session?.agentName ?? '',
          folder: item.folder,
          requests: [req],
          online: item.hostOnline,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          hideReplyInstead: true,
          inSheet: true,
          onOpenRequest: (): void => {
            this.onDismiss();
            this.onOpenSession(item.sessionId!);
          },
          check: this.checkFor(item),
          onAnswered: (): void => this.handleAnswered(item),
          onOpenDecisionCompare: (decEntry: DecisionEntry, selectedOptionId: string): void => {
            this.compareItem = item;
            this.compareCheck = this.checkFor(item);
            this.compareDecision = decEntry;
            this.compareInitialOptionId = selectedOptionId;
            this.compareHostId = item.hostId;
            this.compareSessionId = item.sessionId ?? '';
          },
        });
      } else if (req.kind === 'questions' && req.entry?.question !== undefined && item.sessionId !== undefined) {
        QuestionCard({
          question: req.entry.question,
          agentId: item.session?.agentId ?? '',
          agentName: item.session?.agentName ?? '',
          palette: this.palette,
          strings: stringsFor(this.lang),
          textSizeIndex: this.textSizeIndex,
          online: item.hostOnline,
          isDark: this.isDark,
          onSubmit: (requestId: string, answers: QuestionAnswer[]): Promise<void> =>
            this.answerOnCard(item, (check: AnswerCheck): Promise<AnswerOutcome> =>
              this.store.submitQuestion(item.sessionId!, requestId, answers, check)),
        });
      } else if (req.kind === 'mcp_ask' && req.entry?.permission !== undefined && item.sessionId !== undefined) {
        ElicitationCard({
          request: req.entry.permission,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          online: item.hostOnline,
          isDark: this.isDark,
          onSubmitForm: (requestId: string, values: Record<string, ElicitationFormValue>): Promise<void> =>
            this.answerOnCard(item, (check: AnswerCheck): Promise<AnswerOutcome> =>
              this.store.submitElicitationForm(item.sessionId!, requestId, values, check)),
          onRespondOption: (requestId: string, optionId: string): Promise<void> =>
            this.answerOnCard(item, (check: AnswerCheck): Promise<AnswerOutcome> =>
              this.store.resolvePermission(item.sessionId!, requestId, optionId, undefined, check)),
        });
      } else if (req.kind === 'bot_channel_reply' && req.entry?.botChannelReply !== undefined) {
        BotChannelReplyCard({
          store: this.store,
          hostId: item.hostId,
          entry: req.entry.botChannelReply,
          online: item.hostOnline,
          palette: this.palette,
          lang: this.lang,
          check: this.checkFor(item),
          onAnswered: (): void => this.handleAnswered(item),
        });
      } else if (req.kind === 'bot_work_request' && req.entry?.botWorkRequest !== undefined) {
        BotWorkRequestCard({
          store: this.store,
          hostId: item.hostId,
          entry: req.entry.botWorkRequest,
          palette: this.palette,
          lang: this.lang,
          onOpenSession: (fid: string): void => {
            this.onDismiss();
            this.onOpenSession(fid);
          },
          check: this.checkFor(item),
          onAnswered: (): void => this.handleAnswered(item),
        });
      } else if (req.kind === 'bot_delivery' && req.entry?.botDelivery !== undefined) {
        BotDeliveryCard({
          store: this.store,
          hostId: item.hostId,
          entry: req.entry.botDelivery,
          online: item.hostOnline,
          palette: this.palette,
          lang: this.lang,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => {
            this.onDismiss();
            this.onOpenSession(fid);
          },
          check: this.checkFor(item),
          onAnswered: (): void => this.handleAnswered(item),
        });
      } else if (req.kind === 'genui' && req.entry?.genUi !== undefined && item.sessionId !== undefined) {
        GenUiCard({
          entry: req.entry.genUi,
          online: item.hostOnline,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onSaveState: (entryId: string, state: GenUiStateMap): Promise<void> =>
            this.store.genUiSaveState(item.sessionId!, entryId, state),
          onSubmitAction: (
            entryId: string,
            action: string,
            state: GenUiStateMap,
            label?: string,
            summary?: string,
          ): Promise<void> => this.answerOnCard(item, (check: AnswerCheck): Promise<AnswerOutcome> =>
            sendAnswer(entryId, check, (): Promise<AnswerOutcome> =>
              this.store.genUiSubmit(item.sessionId!, entryId, action, state, label, summary))),
          onDismiss: (entryId: string): Promise<void> =>
            this.answerOnCard(item, (check: AnswerCheck): Promise<AnswerOutcome> =>
              sendAnswer(entryId, check, (): Promise<AnswerOutcome> => this.store.genUiDismiss(item.sessionId!, entryId))),
          onPromote: (entryId: string): Promise<string | undefined> =>
            this.store.genUiPromote(item.sessionId!, entryId),
        });
      } else {
        Column({ space: 8 }) {
          Text(needItemSummary(item, this.askStateFor(item), undefined, this.lang))
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.palette.subtle);
        }
        .width('100%');
      }
    }
    .width('100%');
  }

  @Builder
  private NeedBody(item: NeedItem) {
    if (!item.hostOnline) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'wifi-off', iconSize: 16, tint: this.palette.warning });
          Text(projectStrings(this.lang).requestOfflineHost.replace('{host}', item.hostName))
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .layoutWeight(1);
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.palette.subtle);
      }
      .width('100%');
    } else if (item.kind === 'task' && item.task !== undefined) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'flowchart', iconSize: 16, tint: this.palette.att });
          Text(needItemSummary(item, undefined, this.taskViewFor(item), this.lang))
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .layoutWeight(1);
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.palette.subtle);
      }
      .width('100%');
    } else if (this.activeRequestOf(item) !== undefined) {
      Column({ space: 0 }) {
        if (this.activeRequestOf(item)!.kind === 'permission' && this.lastAgentMessageFor(item).length > 0) {
          this.JustSaidBlock(this.lastAgentMessageFor(item));
        }
        this.ResolvedRequestBody(item, this.activeRequestOf(item)!);
      }
      .width('100%');
    } else if (this.askStateFor(item)?.loading === true) {
      Row({ space: 10 }) {
        TurnDots({
          phase: 'chase',
          color: this.palette.attDot,
          dotGridSize: 14,
          reduceMotion: this.store.reduceMotion,
        });
        Text(projectStrings(this.lang).readingRequest)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink2);
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 24, bottom: 24 });
    } else {
      Column({ space: 8 }) {
        Text(needItemSummary(item, this.askStateFor(item), undefined, this.lang))
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%')
          .padding(14)
          .borderRadius(14)
          .backgroundColor(this.palette.subtle);
        if (item.sessionId !== undefined && this.askStateFor(item)?.failure !== undefined) {
          Button(projectStrings(this.lang).retry, { type: ButtonType.Normal })
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .height(36)
            .onClick((): void => {
              this.store.refreshPendingAsks([item.sessionId!]);
            });
        }
      }
      .width('100%');
    }
  }

  @Builder
  private ItemPage(item: NeedItem) {
    Column({ space: 0 }) {
      // NeedHead: source mark, title, project/host/clock subtitle
      Row({ space: 10 }) {
        NeedSourceMark({
          store: this.store,
          item: item,
          markSize: 34,
          palette: this.palette,
          isDark: this.isDark,
          showAskDot: true,
          ringColor: this.palette.card,
        });
        Column({ space: 2 }) {
          ReviewItemTitle({
            title: item.title,
            itemId: this.answerIdOf(item),
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            lines: 1,
            titleSize: 15,
            weight: FontWeight.Medium,
            drawn: this.drawn,
          })
            .opacity(this.titleOpacity);
          Row({ space: 5 }) {
            HostIcon({
              platform: item.hostPlatform,
              iconSize: 11,
              tint: this.palette.ink3,
            });
            Text(this.headerSubtitle(item))
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 18, right: 18, bottom: 14 })
      .alignItems(VerticalAlign.Center);

      // Scrollable interactive body
      Scroll() {
        Column() {
          this.NeedBody(item);
        }
        .width('100%')
        .enabled(!this.answersWait)
        .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
        .padding({ left: 16, right: 16, bottom: 12 });
      }
      .scrollBar(BarState.Off)
      .constraintSize({ maxHeight: 460 })
      .width('100%');

      // Footer jump action: "Open session" / "Open <Bot>" / "Open task"
      Row() {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 6 }) {
            Text(this.jumpLabel(item))
              .fontSize(scaledFont(14.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.ink2 });
          }
          .alignItems(VerticalAlign.Center);
        }
        .width('100%')
        .height(44)
        .borderRadius(14)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => {
          this.onDismiss();
          this.onOpenItem(item);
        });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 24 + this.bottomInset })
      .border({ width: { top: 0.5 }, color: this.palette.line });
    }
    .width('100%');
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scrim({ tint: '#55000000', onBack: (): void => this.onDismiss() });

      if (this.current() === undefined) {
        Column({ space: 10 }) {
          KettuIcon({ icon: 'check', iconSize: 22, tint: this.palette.ok });
          Text(projectStrings(this.lang).allClear)
            .fontSize(scaledFont(15, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
        }
        .width('100%')
        .padding({ top: 28, bottom: 36 + this.bottomInset })
        .backgroundColor(this.palette.card)
        .borderRadius({ topLeft: 24, topRight: 24 })
        .onAppear((): void => {
          setTimeout((): void => this.onDismiss(), 450);
        });
      } else {
        Column({ space: 0 }) {
          // Handle bar
          Column()
            .width(36)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.palette.faint)
            .margin({ top: 10, bottom: 10 });

          // Top bar: "Needs you", 1/N pager controls, close button
          Row({ space: 8 }) {
            Text(projectStrings(this.lang).needsYouTitle)
              .fontSize(scaledFont(17, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .layoutWeight(1);

            if (this.items().length > 1) {
              Row({ space: 6 }) {
                Stack({ alignContent: Alignment.Center }) {
                  KettuIcon({ icon: 'chevron-left', iconSize: 13, tint: this.palette.ink2 });
                }
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => this.step(-1));

                Text(`${this.safeIndex() + 1} / ${this.items().length}`)
                  .fontSize(scaledFont(12.5, this.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink2);

                Stack({ alignContent: Alignment.Center }) {
                  KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.ink2 });
                }
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => this.step(1));
              }
              .alignItems(VerticalAlign.Center);
            }

            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'close', iconSize: 15, tint: this.palette.ink2 });
            }
            .width(30)
            .height(30)
            .borderRadius(15)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => this.onDismiss());
          }
          .width('100%')
          .padding({ left: 18, right: 16, bottom: 12 })
          .alignItems(VerticalAlign.Center);

          // Name, request and the way to it, always of one item
          ForEach([this.current()!], (item: NeedItem) => {
            this.ItemPage(item);
          }, (item: NeedItem): string => this.revisionOf(item));
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius({ topLeft: 24, topRight: 24 })
        .border({ width: { top: 0.5 }, color: this.palette.line })
        .shadow({ radius: 28, color: '#33000000', offsetY: -6 })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 32 })
            .onActionEnd((event: GestureEvent): void => {
              if (this.items().length <= 1) return;
              if (event.offsetX < -32) this.step(1);
              else if (event.offsetX > 32) this.step(-1);
            }),
        );
      }

      if (this.compareDecision !== null) {
        DecisionCompareSheet({
          store: this.store,
          hostId: this.compareHostId,
          fullSessionId: this.compareSessionId,
          entry: this.compareDecision,
          initialOptionId: this.compareInitialOptionId,
          online: this.current()?.hostOnline ?? true,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onDismiss: (): void => {
            this.compareDecision = null;
          },
          check: this.compareCheck,
          onAnswered: (): void => {
            const answered = this.compareItem;
            this.compareDecision = null;
            if (answered !== undefined) this.handleAnswered(answered);
          },
        });
      }
    }
    .width('100%')
    .height('100%');
  }
}
