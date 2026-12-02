import type { ConversationRow, QuestionAnswer, QueuedMessage, SessionCommand, SessionConfig } from '@kettu/kit';
import { isBooleanOption } from '@kettu/kit';
import { common } from '@kit.AbilityKit';
import type { AttachmentSource } from '../state/AttachmentPicker';
import { ATTACHMENT_COUNT } from '../state/AttachmentDraft';
import type { AppStore } from '../state/AppStore';
import { usageLimitsBarName } from '../state/UsageLimitsFormat';
import { usageLimitsForAgent, usageLimitsHolding, usageLimitsTightest } from '../state/UsageLimitsModel';
import type { UsageLimitsCardWindow } from '../state/UsageLimitsModel';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { ComposerBar } from '../components/ComposerBar';
import { ContextSheet } from '../components/ContextSheet';
import { KettuIcon } from '../components/KettuIcon';
import { ComposerMenuLayer } from '../components/NewSessionComposer';
import type { ComposerCardKind, ComposerGeometry } from '../components/NewSessionComposer';
import { PlanStrip } from '../components/PlanStrip';
import { RunStatusLine } from '../components/RunStatusLine';
import { SessionHeader } from '../components/SessionHeader';
import { SubagentBar, SubSessionsSheet } from '../components/SubagentViews';
import { ThreadEntryView } from '../components/ThreadEntryView';
import { WorkLine } from '../components/WorkLine';

@Component
export struct SessionDetailPage {
  private editor: TextAreaController = new TextAreaController();
  @ObjectLink store: AppStore;
  @Prop @Watch('resetScroll') sessionId: string;
  @Prop @Watch('searchChanged') searchEntryId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop showBackButton: boolean = true;
  @Prop hideHeader: boolean = false;
  @Prop hideComposer: boolean = false;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;
  @State followReplies: boolean = true;
  @State searching: boolean = false;
  @State searchRowId: string = '';
  @State expandedKeys: string[] = [];
  @State card: ComposerCardKind = 'none';
  @State infoOpen: boolean = false;
  @State subSessionsOpen: boolean = false;
  @State geometry: ComposerGeometry = { controlsY: 0, trayItemY: 0, composerY: 0 };
  private scroller: Scroller = new Scroller();
  private scrollTimer: number = -1;
  private searchTimer: number = -1;
  private scrollGeneration: number = 0;
  private searchDeadline: number = 0;
  private searchPages: number = 0;
  private searchBefore: number = Number.POSITIVE_INFINITY;
  private contentHeight: number = 0;
  onBack: () => void = () => {};
  onOpenUsage: (hostId: string) => void = () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};

  private resolvedHostId(): string {
    const summaryHost = this.store.activeSummary?.hostId;
    if (summaryHost !== undefined && summaryHost.length > 0) return summaryHost;
    const slash = this.sessionId.indexOf('/');
    return slash > 0 ? this.sessionId.substring(0, slash) : '';
  }

  aboutToAppear(): void {
    this.resetScroll();
    this.store.ensureSessionLimits?.(this.sessionId);
  }

  resetScroll(): void {
    this.expandedKeys = [];
    this.infoOpen = false;
    this.subSessionsOpen = false;
    this.store.ensureSessionLimits?.(this.sessionId);
    this.searchChanged();
    if (this.searchEntryId.length === 0) {
      this.followReplies = true;
      this.toBottom();
    }
  }

  aboutToDisappear(): void { this.cancelSearch(); }

  private cancelSearch(): void {
    clearTimeout(this.searchTimer);
    clearTimeout(this.scrollTimer);
    this.scrollGeneration++;
    this.searching = false;
    this.searchRowId = '';
  }

  searchChanged(): void {
    this.cancelSearch();
    if (this.searchEntryId.length === 0) return;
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
    if (Date.now() >= this.searchDeadline || this.store.activeSessionId !== this.sessionId) {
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
      item.entries.some((entry): boolean => entry.id === this.searchEntryId));
    if (this.store.activeThread.sessionId === this.sessionId && row !== undefined) {
      if (this.searchRowId !== row.id) {
        this.searchRowId = row.id;
        if (row.work) {
          this.expandedKeys = Array.from(new Set(this.expandedKeys.concat([row.id, this.searchEntryId])));
        }
        // Expansion and newly prepended rows must be laid out before measuring.
        this.scheduleSearch();
        return;
      }
      const context = this.getUIContext();
      const components = context.getComponentUtils();
      const anchor = `transcript:${encodeURIComponent(this.sessionId)}:${encodeURIComponent(row.id)}`;
      const target = components.getRectangleById(row.work && row.entries.length > 1 ?
        `${anchor}:${encodeURIComponent(this.searchEntryId)}` : anchor);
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
        this.store.activeThread.entries.some((entry): boolean => entry.id === this.searchEntryId)) {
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
    clearTimeout(this.scrollTimer);
    const generation = this.scrollGeneration;
    this.scrollTimer = setTimeout((): void => {
      if (generation === this.scrollGeneration && this.followReplies && !this.searching) this.scroller.scrollEdge(Edge.Bottom);
    }, 16);
  }

  private didScroll(y: number, state: ScrollState): void {
    if (this.searching) return;
    if (state !== ScrollState.Idle) {
      this.cancelSearch();
      this.followReplies = this.scroller.isAtEnd();
    } else if (y < 0) {
      this.followReplies = false;
    }
  }

  private toggle(id: string): void {
    this.cancelSearch();
    this.followReplies = false;
    this.expandedKeys = this.expandedKeys.includes(id) ? this.expandedKeys.filter((key: string): boolean => key !== id)
      : this.expandedKeys.concat([id]);
  }

  private toggleCard(kind: ComposerCardKind): void {
    if (this.card !== kind && kind === 'model') {
      // The room above the card cuts it short: the keyboard goes away while the menu is open.
      this.getUIContext().getFocusController().clearFocus();
    }
    animateTo({ duration: this.store.reduceMotion ? 0 : 150, curve: Curve.EaseOut }, () => {
      this.card = this.card === kind ? 'none' : kind;
    });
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
    return `${this.sessionId}:${usage?.used ?? 0}/${usage?.size ?? 0}/${usage?.pending === true}/${running}/${mcpChanged}`;
  }

  private compactNow(): void {
    this.infoOpen = false;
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

  private isSubagentSession(): boolean {
    return this.store.activeSummary?.origin === 'subagent' || this.store.activeThread.origin === 'subagent';
  }

  private parentSessionTitle(): string {
    return this.store.parentSummaryOf(this.sessionId)?.title ?? '';
  }

  private childSubSessionsCount(): number {
    return this.isSubagentSession() ? 0 : this.store.subSessionsOf(this.sessionId).length;
  }

  private childSubSessionsNeedsYou(): boolean {
    return !this.isSubagentSession() && this.store.subSessionIndex().hasWaiting(this.sessionId);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        if (!this.hideHeader) {
          SessionHeader({
            session: this.store.activeSummary, host: this.store.activeHost, palette: this.palette, strings: this.strings,
            textSizeIndex: this.store.textSizeIndex, showBack: this.showBackButton,
            canStop: this.store.activeThread.status === 'running' || this.store.activeThread.status === 'awaiting_permission',
            failed: this.store.activeThread.status === 'failed',
            isSubagent: this.isSubagentSession(),
            parentTitle: this.parentSessionTitle(),
            subSessionCount: this.childSubSessionsCount(),
            subSessionNeedsYou: this.childSubSessionsNeedsYou(),
            onBack: (): void => this.onBack(),
            onRetry: (): void => { void this.store.retrySession(this.sessionId); },
            onStop: (): void => { void this.store.sessionAction(this.sessionId, 'cancel'); },
            onRetryTurn: (): void => { void this.store.sessionAction(this.sessionId, 'retry'); },
            onOpenSubSessions: (): void => {
              this.getUIContext().getFocusController().clearFocus();
              this.card = 'none';
              this.subSessionsOpen = true;
            },
          });
        }
        PlanStrip({
          steps: this.store.activeThread.plan ?? [], palette: this.palette, textSizeIndex: this.store.textSizeIndex,
          running: this.store.activeThread.status === 'running' || this.store.activeThread.status === 'awaiting_permission',
          label: sessionStrings(this.strings.language).plan,
        });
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
                LoadingProgress().width(26).height(26).color(this.palette.ink3);
              }
              ForEach(this.store.conversation, (row: ConversationRow) => {
                if (row.work) {
                  WorkLine({
                    keyId: row.id, entries: row.entries, times: this.store.toolTimes,
                    anchorId: `transcript:${encodeURIComponent(this.sessionId)}:${encodeURIComponent(row.id)}`,
                    expandedKeys: this.expandedKeys, palette: this.palette, language: this.strings.language,
                    textSizeIndex: this.store.textSizeIndex, onToggle: (id: string): void => this.toggle(id),
                  });
                } else {
                  ThreadEntryView({
                    store: this.store,
                    sessionId: this.sessionId,
                    hostId: this.resolvedHostId(),
                    row, palette: this.palette, strings: this.strings, textSizeIndex: this.store.textSizeIndex,
                    anchorId: `transcript:${encodeURIComponent(this.sessionId)}:${encodeURIComponent(row.id)}`,
                    searchTarget: this.searchRowId === row.id,
                    online: this.store.readySession === this.sessionId &&
                      this.store.activeHost?.connection !== 'offline',
                    isDark: this.isDark,
                    onResolvePermission: (requestId: string, optionId: string, note?: string): Promise<void> =>
                      this.store.resolvePermission(this.sessionId, requestId, optionId, note),
                    onSubmitQuestion: (requestId: string, answers: QuestionAnswer[]): Promise<void> =>
                      this.store.submitQuestion(this.sessionId, requestId, answers),
                    onOpenSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
                    onOpenBot: (hostId: string, botId: string): void => this.onOpenBot(hostId, botId),
                  });
                }
              }, (row: ConversationRow): string => `${row.id}:${row.revision}`);
              if (this.store.activeThread.status === 'running' || this.store.activeThread.status === 'awaiting_permission') {
                RunStatusLine({
                  status: this.store.activeThread.status, entries: this.store.activeThread.entries,
                  startedAt: this.store.activeThread.startedAt ?? 0, tokens: this.store.activeThread.tokensUsed ?? 0,
                  palette: this.palette, language: this.strings.language, textSizeIndex: this.store.textSizeIndex,
                });
              }
              if (this.store.activeThread.error) {
                Text(this.store.activeThread.error).fontColor(this.palette.danger).fontSize(scaledFont(14, this.store.textSizeIndex))
                  .width('100%');
              }
            }.width('100%').alignItems(HorizontalAlign.Start)
              .padding({ left: 16, right: 16, top: 16, bottom: 18 })
              .onAreaChange((_old: Area, next: Area): void => {
                this.contentHeight = Number(next.height);
                if (this.followReplies) this.toBottom();
              });
          }.id(`transcript:${encodeURIComponent(this.sessionId)}`).width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
            .onTouch((event: TouchEvent): void => {
              if (event.type === TouchType.Down) this.cancelSearch();
            })
            .onDidScroll((_x: number, y: number, state: ScrollState): void => this.didScroll(y, state));
          Column().width('100%').height(18)
            .linearGradient({ angle: 180, colors: [[this.palette.app, 0], ['#00' + this.palette.app.substring(1), 1]] })
            .hitTestBehavior(HitTestMode.None);
          if (!this.followReplies) {
            Column() {
              Blank();
              Button() {
                KettuIcon({ icon: 'chevron-down', iconSize: 20, tint: this.palette.ink });
              }.width(36).height(36).type(ButtonType.Circle).backgroundColor(this.palette.subtle)
                .border({ width: 0.5, color: this.palette.line }).margin({ bottom: 7 })
                .accessibilityText(sessionStrings(this.strings.language).bottom)
                .onClick((): void => { this.cancelSearch(); this.followReplies = true; this.toBottom(); });
            }.height('100%').hitTestBehavior(HitTestMode.Transparent);
          }
        }.width('100%').layoutWeight(1);
        if (this.store.sessionIssue.length > 0) {
          Text(this.store.sessionIssue === 'draft' ? sessionStrings(this.strings.language).draftFailed :
            this.store.sessionIssue === 'delivery' ? sessionStrings(this.strings.language).deliveryUnknown :
            this.store.sessionIssue === 'send' ? this.strings.sendFailed : sessionStrings(this.strings.language).actionFailed)
            .fontColor(this.palette.danger).fontSize(scaledFont(13, this.store.textSizeIndex))
            .padding({ left: 16, right: 16, top: 6, bottom: 2 }).width('100%');
        }
        if (!this.hideComposer && this.isSubagentSession()) {
          SubagentBar({
            session: this.store.activeSummary,
            parentTitle: this.parentSessionTitle(),
            thread: this.store.activeThread,
            online: this.store.isLive(this.sessionId),
            palette: this.palette,
            strings: this.strings,
            textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            onStop: (): void => { void this.store.sessionAction(this.sessionId, 'cancel'); },
            onOpenInfo: (): void => {
              this.getUIContext().getFocusController().clearFocus();
              this.card = 'none';
              this.infoOpen = true;
            },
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
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor(this.palette.card);
        } else if (this.store.activeSummary && this.store.activeHost?.signal === 'offline') {
          Text(sessionStrings(this.strings.language).away.replace('{host}', this.store.activeSummary.hostName))
            .width('100%').padding(16).fontColor(this.palette.ink3).fontSize(scaledFont(14, this.store.textSizeIndex));
        } else if (this.store.activeThread.heldOutside) {
          Text(sessionStrings(this.strings.language).terminalHeld)
            .width('100%').padding(16).fontColor(this.palette.ink3).fontSize(scaledFont(14, this.store.textSizeIndex));
        } else if (!this.hideComposer && this.store.activeSummary !== undefined) {
          ComposerBar({
            editor: this.editor,
            session: this.store.activeSummary, thread: this.store.activeThread, host: this.store.activeHost,
            items: this.store.activeTiles,
            canAttach: this.canAttach(),
            onRemoveAttachment: (key: string): void => this.store.removeAttachment(this.sessionId, key),
            onPasteAttachment: (text: string): boolean => this.store.attachPaste(this.sessionId,
              this.store.activeSummary?.hostId ?? '', text, this.strings.language),
            draft: this.store.activeDraft, queuedSend: this.store.queuedSend,
            palette: this.palette, strings: this.strings, textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            online: this.store.isLive(this.sessionId),
            canSend: this.store.canSend(this.sessionId),
            openCard: this.card,
            limitPercent: this.tightestLimit()?.percent ?? -1,
            limitLabel: this.tightestLimit() !== null ? usageLimitsBarName(this.tightestLimit()!.limit, this.strings.language) : '',
            limitLevel: this.tightestLimit()?.level ?? 'ok',
            limitReached: this.tightestLimit()?.reached === true,
            onDraft: (text: string): void => this.store.setDraft(this.sessionId, text),
            onSend: (text: string, action: 'send' | 'now' | 'deny'): Promise<boolean> => this.store.sendMessage(this.sessionId, text, action),
            onStop: (): Promise<void> => this.store.sessionAction(this.sessionId, 'cancel'),
            onQueue: (item: QueuedMessage, action: 'sendNow' | 'edit' | 'remove'): Promise<void> =>
              this.store.queueAction(this.sessionId, item, action),
            onRemoveHeld: (id: string): void => { void this.store.removeHeld(this.sessionId, id); },
            onResume: (): Promise<void> => this.store.sessionAction(this.sessionId, 'resumeQueue'),
            onCardToggle: (kind: ComposerCardKind): void => this.toggleCard(kind),
            onOpenInfo: (): void => {
              this.getUIContext().getFocusController().clearFocus();
              this.card = 'none';
              this.infoOpen = true;
            },
            onGeometry: (geometry: ComposerGeometry): void => {
              this.geometry = geometry;
            },
          });
        }
      }.width('100%').height('100%').backgroundColor(this.palette.app)
        .onTouch((event: TouchEvent): void => {
          if (event.type === TouchType.Up) this.editor.stopEditing();
        })
        .bindSheet($$this.subSessionsOpen, this.SubSessionsModal, {
          height: SheetSize.MEDIUM,
          dragBar: true,
          showClose: false,
          backgroundColor: this.palette.card,
        });

      // The floating menu cards over the page, right at their buttons, as on the new session page.
      ComposerMenuLayer({
        canAttach: this.canAttach(),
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
        }] : [],
        agentId: this.store.activeSummary?.agentId ?? '',
        config: this.store.activeThread.config ?? [],
        commands: this.store.activeThread.commands ?? [],
        onPick: (id: string, value: string | boolean): void => {
          void this.store.setConfig(this.sessionId, id, value);
        },
        onPickCommand: (command: SessionCommand): void => {
          this.store.setDraft(this.sessionId, `/${command.name} ${this.store.activeDraft.text}`);
        },
        onClose: (): void => this.closeCard(),
      });
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.infoOpen, this.SessionInfoSheet, {
      height: SheetSize.LARGE,
      dragBar: true,
      showClose: false,
      backgroundColor: this.palette.card,
    });
  }

  @Builder
  private SubSessionsModal() {
    SubSessionsSheet({
      store: this.store,
      sessionId: this.sessionId,
      palette: this.palette,
      strings: this.strings,
      isDark: this.isDark,
      onSelectSession: (fullSessionId: string): void => this.onOpenSession(fullSessionId),
      onClose: (): void => { this.subSessionsOpen = false; },
    });
  }

  @Builder
  private SessionInfoSheet() {
    ContextSheet({
      store: this.store,
      sessionId: this.sessionId,
      metricsKey: this.infoMetricsKey(),
      palette: this.palette,
      strings: this.strings,
      isDark: this.isDark,
      onClose: (): void => { this.infoOpen = false; },
      onCompact: (): void => this.compactNow(),
      onOpenUsage: (hostId: string): void => this.onOpenUsage(hostId),
    });
  }
}
