// Global swipeable RequestSheet modal pager allowing every pending request across all computers
// to be answered in-place without leaving the current screen.

import {
  extractLastAgentMessage,
  inboxFilterMatches,
  inboxNeedCategoryOf,
} from '@kettu/kit';
import type {
  DecisionEntry,
  ElicitationFormValue,
  GenUiStateMap,
  InboxNeedFilter,
  OpenRequest,
  QuestionAnswer,
  TaskViewSummary,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { NeedItem, PendingSessionAskState } from '../state/RequestStore';
import { fillIn, homeWords } from '../theme/HomeWords';
import { Motion, TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import { projectStrings } from '../theme/ProjectStrings';
import { requestStrings } from '../theme/RequestStrings';
import { routineCopy } from '../theme/RoutineStrings';
import { stringsFor } from '../theme/Strings';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { BotChannelReplyCard, BotDeliveryCard, BotWorkRequestCard } from './BotThreadCardsV2';
import { DecisionCompareSheet } from './DecisionCards';
import { ElicitationCard } from './ElicitationCards';
import { Drawer, DrawerBar } from './Drawer';
import { GlassButton } from './GlassParts';
import { buildPanoramaLiveJobs } from './OverviewReviewTypes';
import type { PanoramaLiveJob } from './OverviewReviewTypes';
import { formatRelativeClock } from './ClockText';
import { KettuButton } from './KettuControls';
import { KettuIcon } from './KettuIcon';
import { QuestionCard } from './QuestionCard';
import { NeedSourceMark } from './RequestBar';
import { needItemSummary } from './RequestCopy';
import { RequestDock } from './RequestDock';
import { TurnDots } from './TurnDots';
import { GenUiCard } from './WorkflowGenUiCards';

@Component
export struct RequestSheet {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @Prop initialItemId: string = '';
  @Prop scopeHostId: string | null = null;
  @Prop inboxFilter: InboxNeedFilter = 'all';
  @State activeIndex: number = 0;
  @State justSaidExpanded: boolean = false;
  @State compareDecision: DecisionEntry | null = null;
  @State compareInitialOptionId: string = '';
  @State compareHostId: string = '';
  @State compareSessionId: string = '';
  @State private shown: boolean = true;
  /** Which way the last turn went, for the page's slide. */
  private forward: boolean = true;
  @State private pulledUp: boolean = false;
  onDismiss: () => void = () => {};
  onOpenOverview: () => void = () => {};
  onOpenItem: (item: NeedItem) => void = () => {};
  onOpenSession: (sessionId: string) => void = () => {};

  aboutToAppear(): void {
    // After the build that opened it, since reading changes the store at once.
    setTimeout((): void => {
      this.store.refreshPendingAsks();
      this.ensureJustSaidLoaded();
    }, 0);
    const list = this.items();
    if (this.initialItemId.length > 0) {
      const found = list.findIndex((it: NeedItem): boolean => it.id === this.initialItemId);
      if (found >= 0) {
        this.activeIndex = found;
      }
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

  private safeIndex(): number {
    const list = this.items();
    if (list.length === 0) return 0;
    return Math.max(0, Math.min(this.activeIndex, list.length - 1));
  }

  private current(): NeedItem | undefined {
    const list = this.items();
    if (list.length === 0) return undefined;
    return list[this.safeIndex()];
  }

  private step(delta: number): void {
    const len = this.items().length;
    if (len <= 1) return;
    this.forward = delta > 0;
    this.activeIndex = (this.safeIndex() + delta + len) % len;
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

  private lastAgentMessageFor(item: NeedItem): string {
    if (item.sessionId === undefined) return '';
    const thread = this.store.threads[item.sessionId];
    const outputs = this.store.sessionOutputsFor(item.hostId, item.sessionId);
    return extractLastAgentMessage(thread?.entries, outputs?.reply);
  }

  private ensureJustSaidLoaded(): void {
    const item = this.current();
    if (item?.task !== undefined && item.hostOnline) {
      void this.store.loadTaskView(item.hostId, item.task.id, item.task.updatedAt);
    }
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
    const remaining = this.items();
    if (remaining.length === 0) {
      this.putAway();
    } else {
      if (this.activeIndex >= remaining.length) {
        this.activeIndex = remaining.length - 1;
      }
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
          onAnswered: (): void => this.handleAnswered(item),
          onOpenDecisionCompare: (decEntry: DecisionEntry, selectedOptionId: string): void => {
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
          onSubmit: async (requestId: string, answers: QuestionAnswer[]): Promise<void> => {
            await this.store.submitQuestion(item.sessionId!, requestId, answers);
            this.handleAnswered(item);
          },
        });
      } else if (req.kind === 'mcp_ask' && req.entry?.permission !== undefined && item.sessionId !== undefined) {
        ElicitationCard({
          request: req.entry.permission,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          online: item.hostOnline,
          isDark: this.isDark,
          onSubmitForm: async (requestId: string, values: Record<string, ElicitationFormValue>): Promise<void> => {
            await this.store.submitElicitationForm(item.sessionId!, requestId, values);
            this.handleAnswered(item);
          },
          onRespondOption: async (requestId: string, optionId: string): Promise<void> => {
            await this.store.resolvePermission(item.sessionId!, requestId, optionId);
            this.handleAnswered(item);
          },
        });
      } else if (req.kind === 'bot_channel_reply' && req.entry?.botChannelReply !== undefined) {
        BotChannelReplyCard({
          store: this.store,
          hostId: item.hostId,
          entry: req.entry.botChannelReply,
          online: item.hostOnline,
          palette: this.palette,
          lang: this.lang,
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
          onSubmitAction: async (
            entryId: string,
            action: string,
            state: GenUiStateMap,
            label?: string,
            summary?: string,
          ): Promise<void> => {
            await this.store.genUiSubmit(item.sessionId!, entryId, action, state, label, summary);
            this.handleAnswered(item);
          },
          onDismiss: async (entryId: string): Promise<void> => {
            await this.store.genUiDismiss(item.sessionId!, entryId);
            this.handleAnswered(item);
          },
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
          this.WayThere(item);
        }
        .width('100%');
      }
    }
    .width('100%');
  }

  /** For what is only settled on a page of its own, a way there. */
  @Builder
  private WayThere(item: NeedItem) {
    KettuButton({
      text: this.jumpLabel(item), buttonStyle: 'raised', palette: this.palette, textSizeIndex: this.textSizeIndex,
      onTap: (): void => this.open(item),
    });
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
        this.WayThere(item);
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
        this.WayThere(item);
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
        this.WayThere(item);
      }
      .width('100%');
    }
  }

  /** What agents posted to look at and what runs now, on the page that lists them. */
  private posted(): number {
    return this.store.openAgentInboxItems(this.scopeHostId).length;
  }

  private running(): number {
    return buildPanoramaLiveJobs(this.store, this.scopeHostId, this.lang)
      .filter((job: PanoramaLiveJob): boolean => job.state === 'running').length;
  }

  private footWords(): string {
    const words = homeWords(this.lang);
    const parts: string[] = [];
    if (this.posted() > 0) parts.push(fillIn(words.toLookAt, this.posted()));
    if (this.running() > 0) parts.push(fillIn(words.runningCount, this.running()));
    return parts.join(' · ');
  }

  private barTitle(): string {
    const count = this.items().length;
    return count > 1
      ? requestStrings(this.lang).requestOf.replace('{index}', String(this.safeIndex() + 1)).replace('{total}', String(count))
      : homeWords(this.lang).needsYou;
  }

  private open(item: NeedItem): void {
    this.onDismiss();
    this.onOpenItem(item);
  }

  /** The drawer leaves with its motion; its owner takes it out afterwards. */
  private putAway(): void {
    this.shown = false;
    setTimeout((): void => this.onDismiss(), this.store.reduceMotion ? Motion.reduced : Motion.drawerClose);
  }

  @Builder
  private NextButton() {
    if (this.items().length > 1) {
      GlassButton({
        icon: 'chevron-right', label: homeWords(this.lang).nextRequest, palette: this.palette, isDark: this.isDark,
        onTap: (): void => this.step(1),
      });
    }
  }

  /** Who asks, where, and how long it has waited; a tap opens it. */
  @Builder
  private Head(item: NeedItem) {
    Row({ space: 10 }) {
      NeedSourceMark({
        store: this.store,
        item,
        markSize: 20,
        palette: this.palette,
        isDark: this.isDark,
        ringColor: this.palette.card,
        bare: true,
      });
      Column({ space: 1 }) {
        Text(item.botName !== undefined && item.botName.length > 0 ? item.botName : item.title)
          .fontSize(scaledFont(16, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Text(this.headerSubtitle(item))
          .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      Text(formatRelativeClock(item.askedAt, stringsFor(this.lang)))
        .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
        .fontColor(this.palette.ink3);
      KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.faint });
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityDescription(this.jumpLabel(item))
    .onClick((): void => this.open(item));
  }

  @Builder
  private Panel() {
    Column() {
      DrawerBar({
        title: this.barTitle(),
        closeLabel: homeWords(this.lang).close,
        palette: this.palette,
        isDark: this.isDark,
        textSizeIndex: this.textSizeIndex,
        trail: (): void => { this.NextButton(); },
        onClose: (): void => this.putAway(),
      });
      Column() {
        // One page for each request, so the next one never keeps what the last one showed.
        ForEach(this.shownItems(), (item: NeedItem) => {
          Column({ space: 8 }) {
            this.Head(item);
            this.NeedBody(item);
          }
          .width('100%')
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: this.forward ? 60 : -60 }))
              .animation({ duration: this.store.reduceMotion ? 0 : 300, curve: Curve.EaseOut }),
            TransitionEffect.IDENTITY,
          ));
        }, (item: NeedItem): string => this.pageKey(item));
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal, distance: 24 })
          .onActionEnd((event: GestureEvent): void => this.swiped(event.offsetX)),
      );
      if (this.footWords().length > 0) {
        Row({ space: 4 }) {
          Text(this.footWords())
            .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1);
          KettuIcon({ icon: 'chevron-right', iconSize: 11, tint: this.palette.ink3 });
        }
        .justifyContent(FlexAlign.Center)
        .constraintSize({ minHeight: 44 })
        .margin({ left: 20, right: 20, top: 14 })
        .border({ width: { top: 0.5 }, color: this.palette.line })
        .accessibilityGroup(true)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => {
          this.onDismiss();
          this.onOpenOverview();
        });
      }
    }
    .width('100%')
    .padding({ bottom: 6 });
  }

  private shownItems(): NeedItem[] {
    const item = this.current();
    return item === undefined ? [] : [item];
  }

  private pageKey(item: NeedItem): string {
    const ask = this.askStateFor(item);
    const task = this.taskViewFor(item);
    return `${item.id}|${this.activeRequestOf(item)?.id ?? ''}|${item.hostOnline}|${ask?.loading === true}|` +
      `${ask?.failure ?? ''}|${task?.needs.length ?? -1}`;
  }

  /** A sideways swipe looks at the request before or after; it never answers one. */
  private swiped(offset: number): void {
    const next = this.safeIndex() + (offset < 0 ? 1 : -1);
    if (next >= 0 && next < this.items().length) this.step(offset < 0 ? 1 : -1);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Drawer({
        open: this.shown,
        pulledUp: $pulledUp,
        ground: this.palette.card,
        palette: this.palette,
        isDark: this.isDark,
        reduceMotion: this.store.reduceMotion,
        closeLabel: homeWords(this.lang).close,
        content: (): void => { this.Panel(); },
        onPutAway: (): void => this.putAway(),
      });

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
          onAnswered: (): void => {
            const cur = this.current();
            this.compareDecision = null;
            if (cur !== undefined) {
              this.handleAnswered(cur);
            }
          },
        });
      }
    }
    .width('100%')
    .height('100%');
  }
}
