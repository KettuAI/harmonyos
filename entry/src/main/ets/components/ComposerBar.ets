// The session's composer, restyled as New session's iOS one: the field's card in a tray with
// +, the mode chip, the model chip and the send face, and under it the tray's row naming the
// computer and the project. Unlike the new-session one it carries a session's own controls —
// stop, queue and resume, queued and held messages — from ComposerControls.ts, and its mode and
// model chips open the same floating cards over the page.

import { composerControls, waitingPermission } from '@kettu/kit';
import { activeSpeed, isBooleanOption, shownEffortName, ultracodeOn } from '@kettu/kit';
import type {
  ComposerControls, ConfigChoice, HostSummary, QueuedMessage, SessionConfig, SessionStatus, SessionSummary,
  SessionThread,
} from '@kettu/kit';
import type { ActiveDraft } from '../state/AppStore';
import type { DraftTile } from '../state/AttachmentDraft';
import type { HeldMessage } from '../state/DraftStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { ConnectionMark } from './ConnectionMark';
import { OnlineMark, ProjectFolderMark } from './ComposerParts';
import { ContextPie, LimitRing } from './ContextMarks';
import { isFullAccessMode, modeIconOf } from './ModeMenuCard';
import type { ComposerCardKind, ComposerGeometry } from './NewSessionComposer';
import { AttachmentTray } from './AttachmentTray';
import { attachmentsReady } from '../state/AttachmentDraft';

interface SuggestionTouch {
  sessionId: string;
  text: string;
  x: number;
  y: number;
}

@Component
export struct ComposerBar {
  editor: TextAreaController = new TextAreaController();
  @Prop session: SessionSummary;
  @Prop thread: SessionThread;
  @Prop host: HostSummary | undefined = undefined;
  @ObjectLink draft: ActiveDraft;
  @Prop queuedSend: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = false;
  @Prop canSend: boolean = false;
  @Prop items: DraftTile[] = [];
  @Prop canAttach: boolean = false;
  @Prop isDark: boolean = false;
  @Prop openCard: ComposerCardKind = 'none';
  @Prop limitPercent: number = -1;
  @Prop limitLabel: string = '';
  @Prop limitLevel: 'ok' | 'warn' | 'bad' = 'ok';
  @Prop limitReached: boolean = false;
  @State submitting: boolean = false;
  onDraft: (text: string) => void = () => {};
  onSend: (text: string, action: 'send' | 'now' | 'deny') => Promise<boolean> = async () => false;
  onStop: () => Promise<void> = async () => {};
  onQueue: (item: QueuedMessage, action: 'sendNow' | 'edit' | 'remove') => Promise<void> = async () => {};
  onRemoveHeld: (id: string) => void = () => {};
  onRemoveAttachment: (key: string) => void = () => {};
  onPasteAttachment: (text: string) => boolean = () => false;
  onResume: () => Promise<void> = async () => {};
  onCardToggle: (kind: ComposerCardKind) => void = () => {};
  onOpenInfo: () => void = () => {};
  onGeometry: (geometry: ComposerGeometry) => void = () => {};
  private controlsY: number = 0;
  private trayItemY: number = 0;
  private composerY: number = 0;
  private caret: number = 0;
  private suggestionTouch?: SuggestionTouch;

  private status(): SessionStatus {
    return this.thread.status ?? (this.session.phase === 'running' ? 'running' :
      this.session.phase === 'needs_you' ? 'awaiting_permission' : 'ready');
  }

  private running(): boolean {
    return this.status() === 'running' || this.status() === 'awaiting_permission';
  }

  private controls(): ComposerControls {
    return composerControls(this.status(), waitingPermission(this.thread.entries), this.hasContent(),
      this.canSend && attachmentsReady(this.items) && !this.submitting, this.online, this.thread.queuedMessages, this.thread.queuePaused === true,
      this.submitting || this.queuedSend.length > 0);
  }

  private hasContent(): boolean {
    return this.draft.text.trim().length > 0 || this.items.length > 0;
  }

  private pasteAttachment(text: string, event: PasteEvent): void {
    if (event.preventDefault !== undefined && text.length > 10000 && this.canAttach && this.onPasteAttachment(text)) {
      event.preventDefault();
    }
  }

  private pasteAsText(key: string): void {
    const tile = this.items.find((item: DraftTile): boolean => item.key === key);
    if (tile?.pasted === undefined) return;
    const at = Math.max(0, Math.min(this.caret, this.draft.text.length));
    this.onDraft(this.draft.text.slice(0, at) + tile.pasted + this.draft.text.slice(at));
    this.onRemoveAttachment(key);
    const nextCaret = at + tile.pasted.length;
    setTimeout((): void => this.editor.caretPosition(nextCaret), 0);
  }

  private heldText(item: HeldMessage): string {
    return [item.text, ...(item.attachments ?? []).map((record): string => record.name)]
      .filter((text: string): boolean => text.length > 0).join('\n');
  }

  private actionLabel(): string {
    const copy = sessionStrings(this.strings.language);
    switch (this.controls().action) {
      case 'stop': return this.strings.composerStop;
      case 'queue': return this.strings.composerQueue;
      case 'deny': return copy.denyAndSend;
      case 'sendQueued': return copy.sendNow;
      default: return this.strings.composerSend;
    }
  }

  private placeholder(): string {
    const copy = sessionStrings(this.strings.language);
    if (this.status() === 'starting') return copy.starting.replace('{agent}', this.session.agentName);
    if (waitingPermission(this.thread.entries)) return copy.answerInstead.replace('{agent}', this.session.agentName);
    return this.offeredSuggestion() ?? copy.reply;
  }

  private offeredSuggestion(): string | undefined {
    if (!this.thread.suggestion || !this.online || this.submitting || this.draft.text.length > 0 ||
      this.items.length > 0 || (this.thread.status !== 'ready' && this.thread.status !== 'closed') ||
      waitingPermission(this.thread.entries)) return undefined;
    return this.thread.suggestion;
  }

  private touchEditor(event: TouchEvent): void {
    event.stopPropagation();
    const point = event.changedTouches[0];
    if (event.type === TouchType.Cancel || event.touches.length > 1 || !point) {
      this.suggestionTouch = undefined;
    } else if (event.type === TouchType.Down) {
      const text = this.offeredSuggestion();
      this.suggestionTouch = text === undefined ? undefined :
        { sessionId: this.session.id, text, x: point.windowX, y: point.windowY };
    } else if (event.type === TouchType.Up) {
      const start = this.suggestionTouch;
      this.suggestionTouch = undefined;
      if (!start || start.sessionId !== this.session.id || start.text !== this.offeredSuggestion()) return;
      const left = start.x - point.windowX;
      if (left < 100 || left < 2 * Math.abs(start.y - point.windowY)) return;
      this.onDraft(start.text);
      this.getUIContext().getFocusController().requestFocus('session-reply');
      setTimeout((): void => this.editor.caretPosition(start.text.length), 0);
    }
  }

  private async submit(): Promise<void> {
    const control = this.controls();
    if (this.submitting || !control.enabled) return;
    this.submitting = true;
    try {
      if (control.action === 'stop') await this.onStop();
      else if (control.action === 'sendQueued' && control.item !== undefined) await this.onQueue(control.item, 'sendNow');
      else await this.onSend(this.draft.text, control.action === 'deny' ? 'deny' : 'send');
    } finally {
      this.submitting = false;
    }
  }

  private async sendDraft(action: 'send' | 'now'): Promise<void> {
    if (!this.canSend || this.submitting || !this.hasContent() || !attachmentsReady(this.items) ||
      (action === 'now' && !this.online)) return;
    this.submitting = true;
    try {
      await this.onSend(this.draft.text, action);
    } finally {
      this.submitting = false;
    }
  }

  private config(): SessionConfig[] {
    return this.thread.config ?? [];
  }

  private modeOption(): SessionConfig | undefined {
    return this.config().find((option: SessionConfig): boolean => option.category === 'mode' && !isBooleanOption(option));
  }

  private modelOption(): SessionConfig | undefined {
    return this.config().find((option: SessionConfig): boolean => option.category === 'model' && !isBooleanOption(option));
  }

  private modeChipValue(): string {
    const option = this.modeOption();
    return typeof option?.value === 'string' ? option.value : '';
  }

  private modeChipName(): string {
    const option = this.modeOption();
    if (option === undefined) return '';
    const choice = option.choices.find((item: ConfigChoice): boolean => item.value === option.value);
    return choice?.name ?? String(option.value);
  }

  private modelChipName(): string {
    const option = this.modelOption();
    if (option === undefined) return this.session.agentName;
    const choice = option.choices.find((item: ConfigChoice): boolean => item.value === option.value);
    return choice?.name ?? this.session.model;
  }

  private speedBadge(): string | null {
    const speed = activeSpeed(this.config());
    if (speed === null) return null;
    return speed.ultrafast ? 'ultrafast' : 'fast';
  }

  private speedLabel(): string {
    return activeSpeed(this.config())?.label ?? '';
  }

  private effortName(): string {
    const effort = this.config().find((option: SessionConfig): boolean => option.category === 'thought_level' && !isBooleanOption(option));
    if (effort === undefined) return '';
    return shownEffortName(effort) ?? '';
  }

  private hasContext(): boolean {
    const usage = this.thread.usage;
    if (usage !== undefined && (usage.size > 0 || usage.pending === true)) return true;
    return (this.thread.contextPercent ?? this.session.contextPercent) > 0;
  }

  private contextPending(): boolean {
    return this.thread.usage?.pending === true;
  }

  private contextShare(): number {
    if (this.contextPending()) return 0;
    const usage = this.thread.usage;
    if (usage !== undefined && usage.size > 0) {
      return Math.min(1, Math.max(0, usage.used / usage.size));
    }
    const percent = this.thread.contextPercent ?? this.session.contextPercent;
    return Math.min(1, Math.max(0, percent / 100));
  }

  private hasPlanLimit(): boolean {
    return this.online && this.limitPercent >= 0;
  }

  private measure(): void {
    this.onGeometry({ controlsY: this.controlsY, trayItemY: this.trayItemY, composerY: this.composerY });
  }

  @Builder
  private SendActions() {
    Menu() {
      MenuItem({ content: sessionStrings(this.strings.language).sendNow })
        .enabled(this.online && this.canSend && !this.submitting && this.hasContent() && attachmentsReady(this.items))
        .onClick((): void => { void this.sendDraft('now'); });
      MenuItem({ content: this.strings.composerQueue })
        .enabled(this.canSend && !this.submitting && this.hasContent() && attachmentsReady(this.items))
        .onClick((): void => { void this.sendDraft('send'); });
    }
  }

  build() {
    Column({ space: 0 }) {
      if (this.draft.held.length > 0 || this.thread.queuedMessages.length > 0 || this.thread.queuePaused === true) {
        Scroll() {
          Column({ space: 4 }) {
            if (this.thread.queuePaused === true) {
              Row() {
                Text(sessionStrings(this.strings.language).paused).fontColor(this.palette.ink3).layoutWeight(1);
                Button(sessionStrings(this.strings.language).resume).height(30).fontSize(12)
                  .fontColor(this.palette.control).backgroundColor(Color.Transparent).enabled(this.online)
                  .onClick((): void => { void this.onResume(); });
              }.width('100%');
            }
            Repeat<QueuedMessage>(this.thread.queuedMessages).each((item: RepeatItem<QueuedMessage>) => {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'clock', iconSize: 14, tint: this.palette.ink3 });
                Text(item.item.text).fontColor(this.palette.ink2).fontSize(scaledFont(13, this.textSizeIndex))
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
                Button() { KettuIcon({ icon: 'send-up', iconSize: 16, tint: this.palette.control }); }
                  .width(30).height(30).backgroundColor(Color.Transparent)
                  .accessibilityText(sessionStrings(this.strings.language).sendNow)
                  .enabled(this.online && this.queuedSend.length === 0 && item.item.sendable !== false)
                  .onClick((): void => { void this.onQueue(item.item, 'sendNow'); });
                Button() { KettuIcon({ icon: 'more', iconSize: 16, tint: this.palette.ink3 }); }
                  .width(30).height(30).backgroundColor(Color.Transparent).enabled(this.online)
                  .accessibilityText(sessionStrings(this.strings.language).more)
                  .bindMenu([
                    { value: sessionStrings(this.strings.language).edit, enabled: item.item.textOnly === true,
                      action: (): void => { void this.onQueue(item.item, 'edit'); } },
                    { value: sessionStrings(this.strings.language).remove,
                      action: (): void => { void this.onQueue(item.item, 'remove'); } },
                  ]);
              }.width('100%').padding({ left: 12, right: 6 }).backgroundColor(this.palette.subtle).borderRadius(12);
            }).key((item: QueuedMessage): string => `${item.id}:${item.sendable}:${item.textOnly}`);
            Repeat<HeldMessage>(this.draft.held).each((item: RepeatItem<HeldMessage>) => {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'clock', iconSize: 14, tint: this.palette.attDot });
                Text(this.heldText(item.item)).fontColor(this.palette.ink2).fontSize(scaledFont(13, this.textSizeIndex))
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
                Button() { KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink3 }); }
                  .width(30).height(30).backgroundColor(Color.Transparent)
                  .accessibilityText(sessionStrings(this.strings.language).remove)
                  .onClick((): void => this.onRemoveHeld(item.item.id));
              }.width('100%').padding({ left: 12, right: 6 }).backgroundColor(this.palette.subtle).borderRadius(12);
            }).key((item: HeldMessage): string => item.id);
          }.width('100%');
        }.constraintSize({ maxHeight: 150 }).scrollBar(BarState.Off).margin({ bottom: 6 }).width('100%')
          .padding({ left: 8, right: 8 });
      }

      // The tray, as New session's: the field's card, and under it the computer and the project.
      Column() {
        Column({ space: 0 }) {
          if (this.items.length > 0) {
            AttachmentTray({
              items: this.items, palette: this.palette, strings: this.strings, textSizeIndex: this.textSizeIndex,
              onRemoveAttachment: (key: string): void => this.onRemoveAttachment(key),
              onPasteAsText: (key: string): void => this.pasteAsText(key),
            });
          }
          TextArea({ placeholder: this.placeholder(), text: this.draft.text, controller: this.editor })
            .id('session-reply')
            .fontSize(scaledFont(16, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(Color.Transparent)
            .constraintSize({ minHeight: 53, maxHeight: 160 })
            .width('100%')
            .padding({ left: 14, right: 14, bottom: 2 })
            .onTouch((event: TouchEvent): void => this.touchEditor(event))
            .onTextSelectionChange((_start: number, end: number): void => { this.caret = end; })
            .onPaste((text: string, event: PasteEvent): void => this.pasteAttachment(text, event))
            .onChange((text: string): void => this.onDraft(text));
          if (this.offeredSuggestion() !== undefined) {
            Text(sessionStrings(this.strings.language).swipeSuggestion)
              .fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.ink3)
              .width('100%').textAlign(TextAlign.End).padding({ left: 14, right: 14, bottom: 4 })
              .onTouch((event: TouchEvent): void => this.touchEditor(event));
          }
          Row({ space: 4 }) {
            this.AttachButton();
            this.ModeChip();
            Row() {
              this.ModelChip();
            }
            .layoutWeight(1)
            .justifyContent(FlexAlign.End);
            if (this.controls().separateStop) {
              Row() {
                KettuIcon({ icon: 'stop', iconSize: 13, tint: this.palette.ink3 });
              }
              .width(30)
              .height(34)
              .justifyContent(FlexAlign.Center)
              .accessibilityText(this.strings.composerStop)
              .opacity(this.controls().stopEnabled ? 1 : 0.45)
              .onClick((): void => {
                if (this.controls().stopEnabled) void this.onStop();
              });
            }
            Row() {
              // Drawn inline, not as a struct with props: state read here re-renders with the
              // draft, while method-call arguments into a child component freeze at first render.
              Stack({ alignContent: Alignment.Center }) {
                if (this.submitting) {
                  LoadingProgress()
                    .width(18)
                    .height(18)
                    .color(this.palette.ink3);
                } else {
                  KettuIcon({
                    icon: this.controls().action === 'stop' ? 'stop' : this.controls().action === 'queue' ? 'clock' : 'send-up',
                    iconSize: this.controls().action === 'stop' ? 15 : 17,
                    tint: this.controls().enabled && this.controls().action !== 'stop' ? this.palette.primaryInk : this.palette.threadFaint,
                  });
                }
              }
              .width(34)
              .height(34)
              .borderRadius(17)
              .backgroundColor(this.controls().enabled && this.controls().action !== 'stop' ? this.palette.primaryBg : this.palette.selected);
            }
            .onClick(() => {
              if (!this.submitting) void this.submit();
            })
            .enabled(this.controls().enabled && !this.submitting)
            .accessibilityText(this.actionLabel())
            .bindContextMenu(this.SendActions, ResponseType.LongPress);
          }
          .width('100%')
          .padding({ left: 8, right: 8, bottom: 8 })
          .onAreaChange((_old: Area, next: Area): void => {
            this.controlsY = Number(next.globalPosition.y);
            this.measure();
          });
        }
        .width('100%')
        .padding({ top: 7 })
        .backgroundColor(this.palette.card)
        .borderRadius(25)
        .border({ width: 0.5, color: this.palette.line })
        .shadow({ radius: 6, color: '#12000000', offsetY: 2 })
        .clip(true);

        Row({ space: 10 }) {
          Row({ space: 6 }) {
            Stack({ alignContent: Alignment.BottomEnd }) {
              KettuIcon({ icon: this.host?.platform === 'win32' ? 'windows' : 'computer', iconSize: 13, tint: this.palette.ink3 });
              ConnectionMark({ signal: this.host?.signal ?? (this.online ? 'connected' : 'offline'), palette: this.palette, dotSize: 5 });
            }
            Text(this.session.hostName)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: this.hasPlanLimit() ? 70 : 90 });
          }
          .flexShrink(0)
          .onAreaChange((_old: Area, next: Area): void => {
            this.trayItemY = Number(next.globalPosition.y);
            this.measure();
          });
          Row({ space: 6 }) {
            ProjectFolderMark({ markSize: 15 });
            Text(this.session.projectName)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }
          .layoutWeight(1)
          .clip(true);
          if (!this.online && this.canSend) {
            Text(sessionStrings(this.strings.language).whenConnected)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .flexShrink(0);
          } else if (this.hasPlanLimit() || this.hasContext()) {
            Row({ space: 10 }) {
              if (this.hasPlanLimit()) {
                Row({ space: 5 }) {
                  LimitRing({
                    percent: this.limitReached ? 100 : this.limitPercent,
                    level: this.limitLevel,
                    ringSize: 16,
                    strokeWidth: 2.5,
                    palette: this.palette,
                  });
                  Row({ space: 3 }) {
                    if (this.limitLabel.length > 0) {
                      Text(this.limitLabel)
                        .fontSize(scaledFont(12.5, this.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.faint)
                        .maxLines(1);
                    }
                    Text(`${this.limitPercent}%`)
                      .fontSize(scaledFont(12.5, this.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink2)
                      .maxLines(1);
                  }
                }
                .constraintSize({ minHeight: 34 })
                .alignItems(VerticalAlign.Center)
                .accessibilityGroup(true)
                .accessibilityText(`${this.limitLabel} ${this.limitPercent}%`)
                .onClick(() => this.onOpenInfo());
              }
              if (this.hasContext()) {
                Row({ space: 5 }) {
                  ContextPie({
                    share: this.contextShare(),
                    pieSize: 16,
                    palette: this.palette,
                  });
                  Text(this.contextPending() ? '—' : `${Math.round(this.contextShare() * 100)}%`)
                    .fontSize(scaledFont(12.5, this.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink2)
                    .maxLines(1);
                }
                .constraintSize({ minHeight: 34 })
                .alignItems(VerticalAlign.Center)
                .accessibilityGroup(true)
                .accessibilityText(this.contextPending()
                  ? sessionStrings(this.strings.language).session
                  : `${Math.round(this.contextShare() * 100)}%`)
                .onClick(() => this.onOpenInfo());
              }
            }
            .flexShrink(0)
            .opacity(this.online ? 1 : 0.45);
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 34 })
        .padding({ left: 18, right: 18 })
        .alignItems(VerticalAlign.Center);
      }
      .width('100%')
      .padding({ left: 8, right: 8, bottom: 2 })
      .borderRadius(30)
      .backgroundColor(this.palette.tray)
      .onAreaChange((_old: Area, next: Area): void => {
        this.composerY = Number(next.globalPosition.y);
        this.measure();
      });
    }
    .width('100%')
    .backgroundColor(this.palette.app);
  }

  // MARK: The controls

  @Builder
  private AttachButton() {
    Row() {
      KettuIcon({ icon: 'plus', iconSize: 20, tint: this.palette.threadMuted });
    }
    .width(34)
    .height(34)
    .justifyContent(FlexAlign.Center)
    .borderRadius(10)
    .backgroundColor(this.openCard === 'commands' ? this.palette.subtle : Color.Transparent)
    .onClick(() => this.onCardToggle('commands'))
    .accessibilityText(sessionStrings(this.strings.language).addAttachment);
  }

  @Builder
  private ModeChip() {
    if (this.modeOption() !== undefined) {
      Row({ space: 4 }) {
        KettuIcon({
          icon: modeIconOf(this.modeChipValue(), this.modeChipName()),
          iconSize: 18,
          tint: isFullAccessMode(this.modeChipValue(), this.modeChipName()) ? this.palette.dangerStrong : this.palette.ink,
        });
        Text(this.modeChipName())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(isFullAccessMode(this.modeChipValue(), this.modeChipName()) ? this.palette.dangerStrong : this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 90 });
      }
      .constraintSize({ minHeight: 34 })
      .padding({ left: 4, right: 4 })
      .borderRadius(10)
      .backgroundColor(this.openCard === 'mode' ? this.palette.subtle : Color.Transparent)
      .onClick(() => this.onCardToggle('mode'))
      .accessibilityText(sessionStrings(this.strings.language).mode);
    }
  }

  @Builder
  private ModelChip() {
    Row({ space: 4 }) {
      OnlineMark({
        agentId: this.session.agentId,
        agentName: this.session.agentName,
        markSize: 16,
        online: this.online,
        isDark: this.isDark,
        cardColor: this.palette.card,
      });
      Text(this.modelChipName())
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);
      if (this.speedBadge() !== null) {
        Row({ space: 2.5 }) {
          KettuIcon({ icon: 'bolt', iconSize: 11, tint: this.speedBadge() === 'ultrafast' ? this.palette.warning : this.palette.control });
          Text(this.speedLabel())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.speedBadge() === 'ultrafast' ? this.palette.warning : this.palette.control);
        }
        .padding({ left: 5, right: 5 })
        .height(18)
        .borderRadius(5)
        .backgroundColor(this.speedBadge() === 'ultrafast' ? this.palette.warningTint : this.palette.controlTint);
      } else if (this.effortName().length > 0 && !ultracodeOn(this.config())) {
        Text(this.effortName())
          .fontSize(14)
          .fontColor(this.palette.threadMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 50 });
      }
      KettuIcon({ icon: 'chevron-down', iconSize: 14, tint: this.palette.threadFaint });
    }
    .constraintSize({ minHeight: 34 })
    .padding({ left: 4, right: 4 })
    .borderRadius(10)
    .clip(true)
    .backgroundColor(this.openCard === 'model' ? this.palette.subtle : Color.Transparent)
    .onClick(() => this.onCardToggle('model'))
    .accessibilityText(sessionStrings(this.strings.language).model);
  }
}
