import { composerControls, waitingPermission } from '@kettu/kit';
import type {
  ComposerControls, ConfigChoice, HostSummary, QueuedMessage, SessionCommand, SessionConfig,
  SessionStatus, SessionSummary, SessionThread,
} from '@kettu/kit';
import type { HeldMessage } from '../state/DraftStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { ConnectionMark } from './ConnectionMark';

@Component
export struct ComposerBar {
  @Prop session: SessionSummary;
  @Prop thread: SessionThread;
  @Prop host: HostSummary | undefined = undefined;
  @Prop draft: string = '';
  @Prop held: HeldMessage[] = [];
  @Prop queuedSend: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = false;
  @Prop canSend: boolean = false;
  @State submitting: boolean = false;
  onDraft: (text: string) => void = () => {};
  onSend: (text: string, action: 'send' | 'now' | 'deny') => Promise<boolean> = async () => false;
  onStop: () => Promise<void> = async () => {};
  onConfig: (id: string, value: string | boolean) => Promise<void> = async () => {};
  onQueue: (item: QueuedMessage, action: 'sendNow' | 'edit' | 'remove') => Promise<void> = async () => {};
  onRemoveHeld: (id: string) => void = () => {};
  onResume: () => Promise<void> = async () => {};

  private status(): SessionStatus {
    return this.thread.status ?? (this.session.phase === 'running' ? 'running' :
      this.session.phase === 'needs_you' ? 'awaiting_permission' : 'ready');
  }

  private running(): boolean {
    return this.status() === 'running' || this.status() === 'awaiting_permission';
  }

  private controls(): ComposerControls {
    return composerControls(this.status(), waitingPermission(this.thread.entries), this.draft.trim().length > 0,
      this.canSend && !this.submitting, this.online, this.thread.queuedMessages, this.thread.queuePaused === true,
      this.submitting || this.queuedSend.length > 0);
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
    return copy.reply;
  }

  private async submit(): Promise<void> {
    const control = this.controls();
    if (this.submitting || !control.enabled) return;
    this.submitting = true;
    try {
      if (control.action === 'stop') await this.onStop();
      else if (control.action === 'sendQueued' && control.item !== undefined) await this.onQueue(control.item, 'sendNow');
      else await this.onSend(this.draft, control.action === 'deny' ? 'deny' : 'send');
    } finally {
      this.submitting = false;
    }
  }

  private configLabel(category: string): string {
    const option = this.thread.config?.find((item: SessionConfig): boolean => item.category === category);
    if (option !== undefined) {
      return option.choices.find((choice: ConfigChoice): boolean => choice.value === option.value)?.name ?? String(option.value);
    }
    if (category === 'model') return this.session.model;
    if (this.session.permissionMode === 'auto') return sessionStrings(this.strings.language).auto;
    return this.session.permissionMode;
  }

  @Builder
  private ModeMenu() {
    Menu() {
      ForEach((this.thread.config ?? []).filter((item: SessionConfig): boolean => item.category === 'mode'),
        (option: SessionConfig) => {
          MenuItemGroup({ header: option.name }) {
            ForEach(option.choices, (choice: ConfigChoice) => {
              MenuItem({ content: choice.name, endIcon: choice.value === option.value ? $r('sys.symbol.checkmark') : undefined })
                .enabled(this.online && !(option.idleOnly && this.running()))
                .onClick((): void => { void this.onConfig(option.id, choice.value); });
            }, (choice: ConfigChoice): string => choice.value);
          }
        }, (option: SessionConfig): string => option.id);
    }
  }

  @Builder
  private ModelMenu() {
    Menu() {
      ForEach((this.thread.config ?? []).filter((item: SessionConfig): boolean => item.category !== 'mode'),
        (option: SessionConfig) => {
          MenuItemGroup({ header: option.name }) {
            if (typeof option.value === 'boolean') {
              MenuItem({ content: option.name }).selected(option.value)
                .enabled(this.online && !(option.idleOnly && this.running()))
                .onClick((): void => { void this.onConfig(option.id, !option.value); });
            } else {
              ForEach(option.choices, (choice: ConfigChoice) => {
                MenuItem({ content: choice.name, endIcon: choice.value === option.value ? $r('sys.symbol.checkmark') : undefined })
                  .enabled(this.online && !(option.idleOnly && this.running()))
                  .onClick((): void => { void this.onConfig(option.id, choice.value); });
              }, (choice: ConfigChoice): string => choice.value);
            }
          }
        }, (option: SessionConfig): string => option.id);
    }
  }

  @Builder
  private Commands() {
    Menu() {
      if ((this.thread.commands?.length ?? 0) === 0) {
        MenuItem({ content: sessionStrings(this.strings.language).noCommands }).enabled(false);
      }
      ForEach(this.thread.commands ?? [], (command: SessionCommand) => {
        MenuItem({ content: `/${command.name}`, labelInfo: command.description })
          .onClick((): void => this.onDraft(`/${command.name} ${this.draft}`));
      }, (command: SessionCommand): string => command.name);
    }
  }

  @Builder
  private SendActions() {
    Menu() {
      MenuItem({ content: sessionStrings(this.strings.language).sendNow })
        .enabled(this.online && !this.submitting && this.draft.trim().length > 0)
        .onClick((): void => { void this.onSend(this.draft, 'now'); });
      MenuItem({ content: this.strings.composerQueue })
        .enabled(this.canSend && !this.submitting && this.draft.trim().length > 0)
        .onClick((): void => { void this.onSend(this.draft, 'send'); });
    }
  }

  build() {
    Column({ space: 0 }) {
      if (this.held.length > 0 || this.thread.queuedMessages.length > 0 || this.thread.queuePaused === true) {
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
            Repeat<HeldMessage>(this.held).each((item: RepeatItem<HeldMessage>) => {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'clock', iconSize: 14, tint: this.palette.attDot });
                Text(item.item.text).fontColor(this.palette.ink2).fontSize(scaledFont(13, this.textSizeIndex))
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
                Button() { KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink3 }); }
                  .width(30).height(30).backgroundColor(Color.Transparent)
                  .accessibilityText(sessionStrings(this.strings.language).remove)
                  .onClick((): void => this.onRemoveHeld(item.item.id));
              }.width('100%').padding({ left: 12, right: 6 }).backgroundColor(this.palette.subtle).borderRadius(12);
            }).key((item: HeldMessage): string => item.id);
          }.width('100%');
        }.constraintSize({ maxHeight: 150 }).scrollBar(BarState.Off).margin({ bottom: 6 }).width('100%');
      }

      Column({ space: 0 }) {
        TextArea({ placeholder: this.placeholder(), text: this.draft })
          .fontSize(scaledFont(16, this.textSizeIndex)).fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint).backgroundColor(Color.Transparent)
          .constraintSize({ minHeight: 53, maxHeight: 160 }).width('100%')
          .padding({ top: 14, left: 14, right: 14, bottom: 6 })
          .onChange((text: string): void => this.onDraft(text));

        Row({ space: 7 }) {
          Button() { KettuIcon({ icon: 'plus', iconSize: 22, tint: this.palette.ink3 }); }
            .width(30).height(34).backgroundColor(Color.Transparent)
            .accessibilityText(sessionStrings(this.strings.language).commands).bindMenu(this.Commands);
          Row({ space: 4 }) {
            KettuIcon({ icon: 'shield', iconSize: 15, tint: this.palette.ink3 });
            Text(this.configLabel('mode')).fontColor(this.palette.ink2).fontSize(scaledFont(12, this.textSizeIndex))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
          }.constraintSize({ maxWidth: 88 }).height(34).bindMenu(this.ModeMenu)
            .accessibilityDescription(sessionStrings(this.strings.language).mode);
          Row({ space: 4 }) {
            KettuIcon({ icon: 'sparkles', iconSize: 14, tint: this.palette.ink3 });
            Text(this.configLabel('model')).fontColor(this.palette.ink2).fontSize(scaledFont(12, this.textSizeIndex))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
            KettuIcon({ icon: 'chevron-down', iconSize: 10, tint: this.palette.ink3 });
          }.layoutWeight(1).height(34).bindMenu(this.ModelMenu)
            .accessibilityDescription(sessionStrings(this.strings.language).model);
          if (this.controls().separateStop) {
            Button() { KettuIcon({ icon: 'stop', iconSize: 13, tint: this.palette.ink3 }); }
              .width(28).height(32).backgroundColor(Color.Transparent).enabled(this.controls().stopEnabled)
              .accessibilityText(this.strings.composerStop).onClick((): void => { void this.onStop(); });
          }
          Button() {
            KettuIcon({ icon: this.controls().action === 'stop' ? 'stop' :
              this.controls().action === 'queue' ? 'clock' : 'send-up', iconSize: 19,
              tint: this.controls().enabled && this.controls().action !== 'stop' ? this.palette.onFill : this.palette.ink3 });
          }.width(34).height(34).type(ButtonType.Circle)
            .backgroundColor(this.controls().enabled && this.controls().action !== 'stop' ? this.palette.inkFill : this.palette.selected)
            .enabled(this.controls().enabled && !this.submitting).accessibilityText(this.actionLabel())
            .bindContextMenu(this.SendActions, ResponseType.LongPress)
            .onClick((): void => { void this.submit(); });
        }.width('100%').padding({ left: 10, right: 10, bottom: 8 });

        Row({ space: 6 }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            KettuIcon({ icon: this.host?.platform === 'win32' ? 'windows' : 'computer', iconSize: 14, tint: this.palette.ink3 });
            ConnectionMark({ signal: this.host?.signal ?? (this.online ? 'connected' : 'offline'), palette: this.palette, dotSize: 5 });
          }
          Text(this.session.hostName).fontSize(scaledFont(11, this.textSizeIndex)).fontColor(this.palette.ink3)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '38%' });
          KettuIcon({ icon: 'folder', iconSize: 13, tint: this.palette.ink3 });
          Text(this.session.projectName).fontSize(scaledFont(11, this.textSizeIndex)).fontColor(this.palette.ink3)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
          if (!this.online && this.canSend) {
            Text(sessionStrings(this.strings.language).whenConnected).fontSize(scaledFont(11, this.textSizeIndex))
              .fontColor(this.palette.ink3).maxLines(1);
          } else if ((this.thread.contextPercent ?? this.session.contextPercent) > 0) {
            Text(`${Math.round(this.thread.contextPercent ?? this.session.contextPercent)}%`)
              .fontSize(scaledFont(11, this.textSizeIndex)).fontColor(this.palette.ink3);
          }
        }.width('100%').height(31).padding({ left: 14, right: 14 })
          .border({ width: { top: 0.5 }, color: this.palette.lineSubtle });
      }.width('100%').backgroundColor(this.palette.composerCard).borderRadius(24)
        .border({ width: 1, color: this.palette.line }).clip(true);
    }.width('100%').padding({ left: 10, right: 10, top: 5, bottom: 8 }).backgroundColor(this.palette.app);
  }
}
