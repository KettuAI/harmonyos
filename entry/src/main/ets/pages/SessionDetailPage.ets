import type { ConversationRow, QuestionAnswer, QueuedMessage, SessionCommand } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { ComposerBar } from '../components/ComposerBar';
import { KettuIcon } from '../components/KettuIcon';
import { ComposerMenuLayer } from '../components/NewSessionComposer';
import type { ComposerCardKind, ComposerGeometry } from '../components/NewSessionComposer';
import { PlanStrip } from '../components/PlanStrip';
import { RunStatusLine } from '../components/RunStatusLine';
import { SessionHeader } from '../components/SessionHeader';
import { ThreadEntryView } from '../components/ThreadEntryView';
import { WorkLine } from '../components/WorkLine';

@Component
export struct SessionDetailPage {
  @ObjectLink store: AppStore;
  @Prop @Watch('resetScroll') sessionId: string;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop showBackButton: boolean = true;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;
  @State followReplies: boolean = true;
  @State expandedKeys: string[] = [];
  @State card: ComposerCardKind = 'none';
  @State geometry: ComposerGeometry = { controlsY: 0, trayItemY: 0, composerY: 0 };
  private scroller: Scroller = new Scroller();
  private scrollTimer: number = -1;
  private anchorHeight: number = 0;
  private anchorOffset: number = 0;
  private contentHeight: number = 0;
  onBack: () => void = () => {};

  resetScroll(): void {
    this.followReplies = true;
    this.expandedKeys = [];
    this.anchorHeight = 0;
    this.toBottom();
  }

  aboutToDisappear(): void { clearTimeout(this.scrollTimer); }

  private toBottom(): void {
    clearTimeout(this.scrollTimer);
    this.scrollTimer = setTimeout((): void => this.scroller.scrollEdge(Edge.Bottom), 16);
  }

  private toggle(id: string): void {
    this.followReplies = false;
    this.expandedKeys = this.expandedKeys.includes(id) ? this.expandedKeys.filter((key: string): boolean => key !== id)
      : this.expandedKeys.concat([id]);
  }

  private toggleCard(kind: ComposerCardKind): void {
    if (this.card !== kind && kind === 'model') {
      // The room above the card cuts it short: the keyboard goes away while the menu is open.
      this.getUIContext().getFocusController().clearFocus();
    }
    animateTo({ duration: 150, curve: Curve.EaseOut }, () => {
      this.card = this.card === kind ? 'none' : kind;
    });
  }

  private closeCard(): void {
    animateTo({ duration: 150, curve: Curve.EaseOut }, () => {
      this.card = 'none';
    });
  }

  private async older(): Promise<void> {
    if (this.store.pageLoading || !this.store.isLive(this.sessionId)) return;
    const sessionId = this.sessionId;
    const first = this.store.activeThread.entries[0]?.id;
    this.followReplies = false;
    this.anchorHeight = this.contentHeight;
    this.anchorOffset = this.scroller.currentOffset().yOffset;
    await this.store.loadOlder(this.sessionId);
    if (sessionId !== this.sessionId || first === this.store.activeThread.entries[0]?.id) {
      this.anchorHeight = 0;
      return;
    }
    clearTimeout(this.scrollTimer);
    this.scrollTimer = setTimeout((): void => {
      if (this.anchorHeight === 0) return;
      this.scroller.scrollTo({ xOffset: 0, yOffset: this.anchorOffset + this.contentHeight - this.anchorHeight });
      this.anchorHeight = 0;
    }, 16);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        SessionHeader({
          session: this.store.activeSummary, host: this.store.activeHost, palette: this.palette, strings: this.strings,
          textSizeIndex: this.store.textSizeIndex, showBack: this.showBackButton,
          canStop: this.store.activeThread.status === 'running' || this.store.activeThread.status === 'awaiting_permission',
          failed: this.store.activeThread.status === 'failed',
          onBack: (): void => this.onBack(),
          onRetry: (): void => { void this.store.retrySession(this.sessionId); },
          onStop: (): void => { void this.store.sessionAction(this.sessionId, 'cancel'); },
          onRetryTurn: (): void => { void this.store.sessionAction(this.sessionId, 'retry'); },
        });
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
                    expandedKeys: this.expandedKeys, palette: this.palette, language: this.strings.language,
                    textSizeIndex: this.store.textSizeIndex, onToggle: (id: string): void => this.toggle(id),
                  });
                } else {
                  ThreadEntryView({
                    row, palette: this.palette, strings: this.strings, textSizeIndex: this.store.textSizeIndex,
                    online: this.store.readySession === this.sessionId &&
                      this.store.activeHost?.connection !== 'offline',
                    onResolvePermission: (requestId: string, optionId: string, note?: string): Promise<void> =>
                      this.store.resolvePermission(this.sessionId, requestId, optionId, note),
                    onSubmitQuestion: (requestId: string, answers: QuestionAnswer[]): Promise<void> =>
                      this.store.submitQuestion(this.sessionId, requestId, answers),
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
          }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
            .onDidScroll((_x: number, y: number): void => { if (y < 0) this.followReplies = false; })
            .onReachEnd((): void => { this.followReplies = true; });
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
                .onClick((): void => { this.followReplies = true; this.toBottom(); });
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
        if (this.store.activeSummary !== undefined) {
          ComposerBar({
            session: this.store.activeSummary, thread: this.store.activeThread, host: this.store.activeHost,
            draft: this.store.draft, held: this.store.heldMessages, queuedSend: this.store.queuedSend,
            palette: this.palette, strings: this.strings, textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            online: this.store.readySession === this.sessionId &&
              this.store.activeHost?.connection !== 'offline',
            canSend: this.store.activeThread.status !== 'starting' && this.store.activeThread.status !== 'closed' &&
              this.store.activeThread.status !== 'auth_required' &&
              (this.store.activeHost?.signal === 'reconnecting' || this.store.activeHost?.signal === 'connecting' ||
                (this.store.readySession === this.sessionId && this.store.activeHost?.connection !== 'offline')),
            openCard: this.card,
            onDraft: (text: string): void => this.store.setDraft(this.sessionId, text),
            onSend: (text: string, action: 'send' | 'now' | 'deny'): Promise<boolean> => this.store.sendMessage(this.sessionId, text, action),
            onStop: (): Promise<void> => this.store.sessionAction(this.sessionId, 'cancel'),
            onQueue: (item: QueuedMessage, action: 'sendNow' | 'edit' | 'remove'): Promise<void> =>
              this.store.queueAction(this.sessionId, item, action),
            onRemoveHeld: (id: string): void => { void this.store.removeHeld(this.sessionId, id); },
            onResume: (): Promise<void> => this.store.sessionAction(this.sessionId, 'resumeQueue'),
            onCardToggle: (kind: ComposerCardKind): void => this.toggleCard(kind),
            onGeometry: (geometry: ComposerGeometry): void => {
              this.geometry = geometry;
            },
          });
        }
      }.width('100%').height('100%').backgroundColor(this.palette.app);

      // The floating menu cards over the page, right at their buttons, as on the new session page.
      ComposerMenuLayer({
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
          this.store.setDraft(this.sessionId, `/${command.name} ${this.store.draft}`);
        },
        onClose: (): void => this.closeCard(),
      });
    }
    .width('100%')
    .height('100%');
  }
}
