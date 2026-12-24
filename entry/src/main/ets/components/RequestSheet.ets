// Global swipeable RequestSheet modal pager allowing every pending request across all computers
// to be answered in-place without leaving the current screen.

import {
  AnswerNotShown,
  DrawnItem,
  ReviewDesk,
  extractLastAgentMessage,
  inboxFilterMatches,
  inboxNeedCategoryOf,
  requestAnswerId,
  requestTakes,
  sendAnswer,
} from '@kettu/kit';
import type {
  AnswerCheck,
  DecisionEntry,
  ElicitationFormValue,
  GenUiStateMap,
  InboxNeedFilter,
  OpenRequest,
  QuestionAnswer,
  ReviewView,
  TaskViewSummary,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { NeedItem, PendingSessionAskState } from '../state/RequestStore';
import type { ThemePalette } from '../theme/Palette';
import { overviewStrings } from '../theme/OverviewStrings';
import { projectStrings } from '../theme/ProjectStrings';
import { requestStrings } from '../theme/RequestStrings';
import { routineCopy } from '../theme/RoutineStrings';
import { stringsFor } from '../theme/Strings';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';
import { BotChannelReplyCard, BotDeliveryCard, BotWorkRequestCard } from './BotThreadCardsV2';
import { DecisionCompareSheet } from './DecisionCards';
import { ElicitationCard } from './ElicitationCards';
import { HostIcon } from './HostIcon';
import { KettuIcon } from './KettuIcon';
import { QuestionCard } from './QuestionCard';
import { NeedSourceMark } from './RequestBar';
import { needItemSummary } from './RequestCopy';
import { RequestDock } from './RequestDock';
import { ReviewItemTitle } from './ReviewItemTitle';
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
  @ObjectLink @Watch('onQueueChanged') store: AppStore;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @Prop initialItemId: string = '';
  @Prop scopeHostId: string | null = null;
  @Prop inboxFilter: InboxNeedFilter = 'all';
  /** The one source of what the panel shows and what its buttons act on; see `ReviewDesk`. */
  @State view: ReviewView<NeedItem> = { index: -1, count: 0, gone: false };
  /** Counts how often the item was drawn anew because the screen did not match its buttons. */
  @State redraws: number = 0;
  @State justSaidExpanded: boolean = false;
  @State compareDecision: DecisionEntry | null = null;
  @State compareInitialOptionId: string = '';
  @State compareHostId: string = '';
  @State compareSessionId: string = '';
  /** The item the comparison was opened from; an answer given there goes to it. */
  private compareItem: NeedItem | undefined = undefined;
  private desk: ReviewDesk<NeedItem> = new ReviewDesk<NeedItem>(
    (item: NeedItem): string => item.id,
    (item: NeedItem): string => item.request === undefined ? '' : requestAnswerId(item.request),
    (item: NeedItem, sentTo: string): boolean => item.request !== undefined && requestTakes(item.request, sentTo),
  );
  /** The item on the screen, as its title tells; see `ReviewItemTitle`. */
  private drawn: DrawnItem = new DrawnItem();
  private refreshTimer: number = -1;
  onDismiss: () => void = () => {};
  onOpenItem: (item: NeedItem) => void = () => {};
  onOpenSession: (sessionId: string) => void = () => {};

  aboutToAppear(): void {
    this.store.refreshPendingAsks();
    const list = this.items();
    const start = list.some((it: NeedItem): boolean => it.id === this.initialItemId) ? this.initialItemId : '';
    this.desk.open(start, list);
    this.view = this.desk.view;
    this.ensureJustSaidLoaded();
  }

  aboutToDisappear(): void {
    clearTimeout(this.refreshTimer);
  }

  /** Several changes made at once are read once. */
  onQueueChanged(): void {
    clearTimeout(this.refreshTimer);
    this.refreshTimer = setTimeout((): void => this.refreshQueue(), 0);
  }

  private refreshQueue(): void {
    this.desk.refresh(this.items());
    this.showDesk(false);
  }

  /** Draws what the desk shows now; `moved` when it is another item than before. */
  private showDesk(moved: boolean): void {
    const next = this.desk.view;
    const before = this.view;
    const changed = this.revisionOf(before.item) !== this.revisionOf(next.item);
    if (changed || before.index !== next.index ||
      before.count !== next.count || before.gone !== next.gone) {
      this.view = next;
    }
    if (moved) {
      this.justSaidExpanded = false;
      this.compareDecision = null;
    }
    if (changed || moved) this.ensureJustSaidLoaded();
  }

  /**
   * Everything drawn from the item itself. A builder keeps the item it was called with, so this is
   * its `ForEach` key: a changed item is drawn anew, together with its buttons.
   */
  private revisionOf(item: NeedItem | undefined): string {
    if (item === undefined) return '';
    return [
      this.desk.idOf(item), item.title, item.projectName, item.parentTitle ?? '', item.hostName, `${item.askedAt}`,
      `${item.hostOnline}`, item.botName ?? '', JSON.stringify(item.request?.entry?.permission) ?? '',
    ].join('\u0001');
  }

  /** The item shown, as the one entry of the panel's list. */
  private stageItems(): NeedItem[] {
    return this.view.item === undefined ? [] : [this.view.item];
  }

  /**
   * Goes along with an answer of `item` to where it is sent. Unless that is the item on the screen
   * and it still asks the same, nothing is sent and the panel shows how things are now.
   */
  private checkFor(item: NeedItem): AnswerCheck {
    return (sentTo: string): void => {
      if (this.desk.mayAnswer(item, this.drawn.id, this.items()) && this.desk.maySend(item, this.drawn.id, sentTo)) return;
      this.store.showToast(overviewStrings(this.lang).detailItemChanged, '', undefined, 'alert');
      this.redraws += 1;
      this.refreshQueue();
      throw new AnswerNotShown(overviewStrings(this.lang).detailItemChanged);
    };
  }

  /** Sends an answer given on a card, then moves on. */
  private async answerOnCard(item: NeedItem, send: (check: AnswerCheck) => Promise<void>): Promise<void> {
    try {
      await send(this.checkFor(item));
      this.handleAnswered(item);
    } catch (err) {
      if (!(err instanceof AnswerNotShown)) throw err as Error;
    }
  }

  private items(): NeedItem[] {
    const raw = this.scopeHostId !== null
      ? this.store.globalNeedItems([this.scopeHostId])
      : this.store.globalNeedItems();
    if (this.inboxFilter === 'all') return raw;
    return raw.filter((item: NeedItem): boolean =>
      inboxFilterMatches(inboxNeedCategoryOf(item.request, item.session?.needsYouReason), this.inboxFilter));
  }

  private canStep(): boolean {
    return this.view.count > (this.view.item === undefined ? 0 : 1);
  }

  private step(delta: number): void {
    if (!this.canStep()) return;
    this.desk.step(delta, this.items());
    this.showDesk(true);
  }

  private askStateFor(item: NeedItem): PendingSessionAskState | undefined {
    if (item.sessionId === undefined) return undefined;
    return this.store.pendingAsksBySession[item.sessionId];
  }

  private taskViewFor(item: NeedItem): TaskViewSummary | undefined {
    if (item.task === undefined) return undefined;
    return this.store.taskViewFor(item.hostId, item.task.id);
  }

  private lastAgentMessageFor(item: NeedItem): string {
    if (item.sessionId === undefined) return '';
    const thread = this.store.threads[item.sessionId];
    const outputs = this.store.sessionOutputsFor(item.hostId, item.sessionId);
    return extractLastAgentMessage(thread?.entries, outputs?.reply);
  }

  private ensureJustSaidLoaded(): void {
    const item = this.view.item;
    if (item === undefined || item.sessionId === undefined || !item.hostOnline) return;
    const req = item.request;
    if (req === undefined || req.kind !== 'permission') return;
    if (this.lastAgentMessageFor(item).length > 0) return;
    void this.store.refreshSessionOutputs(item.hostId, item.sessionId, item.session?.updatedAt ?? item.askedAt);
  }

  private justSaidFadeStart(): string {
    return '#00' + this.palette.subtle.substring(1);
  }

  private handleAnswered(item: NeedItem): void {
    if (item.sessionId !== undefined) {
      this.store.markRequestAnsweredOptimistically(item.sessionId, item.request?.id);
    }
    const moved = this.desk.key === item.id;
    const more = this.desk.moveOn(item.id, this.items());
    this.showDesk(moved);
    if (!more) this.onDismiss();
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
  private JustSaidBlock(item: NeedItem) {
    Column({ space: 4 }) {
      Text(requestStrings(this.lang).itJustSaid)
        .fontSize(scaledFont(11.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3);

      Stack({ alignContent: Alignment.Bottom }) {
        Text(this.lastAgentMessageFor(item))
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
            this.answerOnCard(item, (check: AnswerCheck): Promise<void> =>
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
            this.answerOnCard(item, (check: AnswerCheck): Promise<void> =>
              this.store.submitElicitationForm(item.sessionId!, requestId, values, check)),
          onRespondOption: (requestId: string, optionId: string): Promise<void> =>
            this.answerOnCard(item, (check: AnswerCheck): Promise<void> =>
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
          ): Promise<void> => this.answerOnCard(item, (check: AnswerCheck): Promise<void> =>
            sendAnswer(entryId, check, (): Promise<void> =>
              this.store.genUiSubmit(item.sessionId!, entryId, action, state, label, summary))),
          onDismiss: (entryId: string): Promise<void> => this.answerOnCard(item, (check: AnswerCheck): Promise<void> =>
            sendAnswer(entryId, check, (): Promise<void> => this.store.genUiDismiss(item.sessionId!, entryId))),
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
    } else if (item.request !== undefined) {
      Column({ space: 0 }) {
        if (item.request!.kind === 'permission' && this.lastAgentMessageFor(item).length > 0) {
          this.JustSaidBlock(item);
        }
        this.ResolvedRequestBody(item, item.request!);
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

  /** The name, the request and the buttons of one item, always drawn together. */
  @Builder
  private Stage(item: NeedItem) {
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
            itemId: this.desk.idOf(item),
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            compact: true,
            lines: 1,
            drawn: this.drawn,
          });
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

  /** The item was handled elsewhere. It is not replaced by another one under the user's finger. */
  @Builder
  private GoneNote() {
    Column({ space: 10 }) {
      Text(overviewStrings(this.lang).detailItemGone)
        .fontSize(scaledFont(14, this.textSizeIndex))
        .fontColor(this.palette.ink2)
        .textAlign(TextAlign.Center);
      Button(overviewStrings(this.lang).detailItemGoneNext, { type: ButtonType.Normal })
        .fontSize(scaledFont(13.5, this.textSizeIndex))
        .fontColor(this.palette.ink)
        .backgroundColor(this.palette.subtle)
        .borderRadius(10)
        .onClick((): void => this.step(1));
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 14, bottom: 28 + this.bottomInset });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scrim({ tint: '#55000000', onBack: (): void => this.onDismiss() });

      if (this.view.count === 0 && this.view.item === undefined) {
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

            if (this.canStep()) {
              Row({ space: 6 }) {
                Stack({ alignContent: Alignment.Center }) {
                  KettuIcon({ icon: 'chevron-left', iconSize: 13, tint: this.palette.ink2 });
                }
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => this.step(-1));

                Text(`${this.view.item === undefined ? '–' : this.view.index + 1} / ${this.view.count}`)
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

          if (this.view.item === undefined) {
            this.GoneNote();
          } else {
            // A builder keeps the item it was called with. The key draws the name, the request and
            // the buttons anew, together, for every other item and whenever this one changes.
            ForEach(
              this.stageItems(),
              (item: NeedItem) => { this.Stage(item); },
              (item: NeedItem): string => `${this.redraws}/${this.revisionOf(item)}`,
            );
          }
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius({ topLeft: 24, topRight: 24 })
        .border({ width: { top: 0.5 }, color: this.palette.line })
        .shadow({ radius: 28, color: '#33000000', offsetY: -6 })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 32 })
            .onActionEnd((event: GestureEvent): void => {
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
          online: this.compareItem?.hostOnline ?? true,
          check: this.compareItem === undefined ? undefined : this.checkFor(this.compareItem),
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onDismiss: (): void => {
            this.compareDecision = null;
          },
          onAnswered: (): void => {
            this.compareDecision = null;
            if (this.compareItem !== undefined) this.handleAnswered(this.compareItem);
          },
        });
      }
    }
    .width('100%')
    .height('100%');
  }
}
