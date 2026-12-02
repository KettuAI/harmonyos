import { subagentDisplayTitle } from '@kettu/kit';
import type { HostSignal, HostSummary, SessionSummary } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { ConnectionMark, signalColor } from './ConnectionMark';

@Component
export struct SessionHeader {
  @Prop session: SessionSummary | undefined = undefined;
  @Prop @Watch('syncRestored') host: HostSummary | undefined = undefined;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop showBack: boolean = true;
  @Prop canStop: boolean = false;
  @Prop failed: boolean = false;
  @Prop isSubagent: boolean = false;
  @Prop parentTitle: string = '';
  @Prop subSessionCount: number = 0;
  @Prop subSessionNeedsYou: boolean = false;
  @State restored: boolean = false;
  private restoreTimer: number = -1;
  onBack: () => void = () => {};
  onRetry: () => void = () => {};
  onStop: () => void = () => {};
  onRetryTurn: () => void = () => {};
  onOpenSubSessions: () => void = () => {};

  aboutToAppear(): void { this.syncRestored(); }
  aboutToDisappear(): void { clearTimeout(this.restoreTimer); }

  syncRestored(): void {
    clearTimeout(this.restoreTimer);
    const remaining = (this.host?.restoredAt ?? 0) + 2500 - Date.now();
    this.restored = this.signal() === 'connected' && remaining > 0;
    if (this.restored) this.restoreTimer = setTimeout((): void => { this.restored = false; }, remaining);
  }

  private signal(): HostSignal {
    return this.host?.signal ?? (this.host !== undefined && this.host.connection !== 'offline' ? 'connected' : 'offline');
  }

  private headerTitle(): string {
    const copy = sessionStrings(this.strings.language);
    if (this.isSubagent) {
      return subagentDisplayTitle(this.session, copy.subagent, copy.session);
    }
    return this.session?.title ?? copy.session;
  }

  private subtitle(): string {
    const copy = sessionStrings(this.strings.language);
    if (this.signal() === 'connecting' || this.signal() === 'reconnecting') {
      return `${this.signal() === 'connecting' ? copy.connecting : copy.reconnecting} ${this.session?.hostName ?? ''}`;
    }
    if (this.restored) return copy.restored;
    if (this.isSubagent) {
      return copy.subagentOf.replace('{parent}', this.parentTitle.length > 0 ? this.parentTitle : copy.itsSession);
    }
    if (this.parentTitle.length > 0) {
      return copy.subSessionOf.replace('{parent}', this.parentTitle);
    }
    return this.session?.branch ?? '';
  }

  private showsBranchIcon(): boolean {
    if (this.signal() === 'reconnecting' || this.signal() === 'connecting' || this.restored) return false;
    if (this.isSubagent || this.parentTitle.length > 0) return false;
    return (this.session?.branch ?? '').length > 0;
  }

  private unavailable(): string {
    const copy = sessionStrings(this.strings.language);
    switch (this.host?.connectionReason) {
      case 'removed':
      case 'rejected': return copy.removed;
      case 'update_client': return copy.updateClient;
      case 'update_host': return copy.updateHost;
      case 'other_account': return copy.otherAccount;
      default: return this.signal() === 'unreachable' ? `${copy.unreachable} ${this.session?.hostName ?? ''}` :
        `${this.session?.hostName ?? ''} ${copy.disconnected}`;
    }
  }

  @Builder
  private Details() {
    Menu() {
      MenuItem({ content: this.session?.hostName ?? '' }).enabled(false);
      if (this.session?.projectPath) MenuItem({ content: this.session.projectPath }).enabled(false);
      if (this.session?.branch) MenuItem({ content: this.session.branch }).enabled(false);
      if (this.session?.model) MenuItem({ content: this.session.model }).enabled(false);
      if ((this.session?.contextPercent ?? 0) > 0) MenuItem({ content: `${Math.round(this.session?.contextPercent ?? 0)}%` }).enabled(false);
    }
  }

  @Builder
  private More() {
    Menu() {
      if (!this.isSubagent && this.subSessionCount > 0) {
        MenuItem({
          content: sessionStrings(this.strings.language).subSessionsCount.replace('{count}', `${this.subSessionCount}`),
        }).onClick((): void => this.onOpenSubSessions());
      }
      MenuItem({ content: sessionStrings(this.strings.language).reload }).onClick((): void => this.onRetry());
      if (this.canStop) MenuItem({ content: this.strings.composerStop }).onClick((): void => this.onStop());
      if (this.failed) MenuItem({ content: sessionStrings(this.strings.language).errorRetry }).onClick((): void => this.onRetryTurn());
    }
  }

  build() {
    Column({ space: 5 }) {
      Row({ space: 8 }) {
        if (this.showBack) {
          Button() {
            KettuIcon({ icon: 'back', iconSize: 24, tint: this.palette.ink });
          }
          .type(ButtonType.Circle).width(42).height(42).backgroundColor(this.palette.subtle)
          .accessibilityText(this.strings.back).onClick((): void => this.onBack());
        } else {
          Blank().width(42);
        }
        if (this.isSubagent) {
          Column() {
            Text(this.headerTitle())
              .fontSize(scaledFont(17, this.textSizeIndex)).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '100%' });
            if (this.subtitle().length > 0) {
              Row({ space: 4 }) {
                if (this.signal() === 'reconnecting' || this.signal() === 'connecting' || this.restored) {
                  ConnectionMark({ signal: this.signal(), palette: this.palette, dotSize: 6 });
                }
                Text(this.subtitle())
                  .fontSize(scaledFont(12.5, this.textSizeIndex)).fontColor(this.palette.ink3)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
              }.constraintSize({ maxWidth: '100%' });
            }
          }
          .justifyContent(FlexAlign.Center).height(47).layoutWeight(1)
          .accessibilityDescription(sessionStrings(this.strings.language).subagent);
        } else {
          Column() {
            Row({ space: 6 }) {
              Text(this.headerTitle())
                .fontSize(scaledFont(17, this.textSizeIndex)).fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: '90%' });
              Stack() {
                KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.ink3 });
              }.width(17).height(17).borderRadius(9).backgroundColor(this.palette.selected);
            }.justifyContent(FlexAlign.Center).width('100%');
            if (this.subtitle().length > 0) {
              Row({ space: 4 }) {
                if (this.signal() === 'reconnecting' || this.signal() === 'connecting' || this.restored) {
                  ConnectionMark({ signal: this.signal(), palette: this.palette, dotSize: 6 });
                } else if (this.showsBranchIcon()) {
                  KettuIcon({ icon: 'branch', iconSize: 12, tint: this.palette.ink3 });
                }
                Text(this.subtitle())
                  .fontSize(scaledFont(12.5, this.textSizeIndex)).fontColor(this.palette.ink3)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
              }.constraintSize({ maxWidth: '100%' });
            }
          }
          .justifyContent(FlexAlign.Center).height(47).layoutWeight(1)
          .bindMenu(this.Details)
          .accessibilityDescription(sessionStrings(this.strings.language).session);
        }

        if (!this.isSubagent && this.subSessionCount > 0) {
          Button() {
            Row({ space: 4 }) {
              KettuIcon({ icon: 'bot', iconSize: 15, tint: this.palette.ink2 });
              Text(`${this.subSessionCount}`)
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              if (this.subSessionNeedsYou) {
                Column().width(6).height(6).borderRadius(3).backgroundColor(this.palette.attDot);
              }
            }
            .padding({ left: 9, right: 9 });
          }
          .type(ButtonType.Capsule)
          .height(34)
          .backgroundColor(this.palette.subtle)
          .accessibilityText(sessionStrings(this.strings.language).subSessionsTitle)
          .onClick((): void => this.onOpenSubSessions());
        }

        Button() {
          KettuIcon({ icon: 'more', iconSize: 20, tint: this.palette.ink });
        }
        .type(ButtonType.Circle).width(42).height(42).backgroundColor(this.palette.subtle)
        .accessibilityText(sessionStrings(this.strings.language).more).bindMenu(this.More);
      }.height(55).width('100%').padding({ left: 12, right: 12 });

      if (this.signal() === 'unreachable' || this.signal() === 'offline') {
        Row({ space: 8 }) {
          ConnectionMark({ signal: this.signal(), palette: this.palette });
          Text(this.unavailable()).fontColor(signalColor(this.signal(), this.palette)).fontSize(scaledFont(13, this.textSizeIndex))
            .maxLines(2).layoutWeight(1);
          Button(this.strings.retry).height(30).fontSize(scaledFont(13, this.textSizeIndex))
            .fontColor(this.palette.control).backgroundColor(Color.Transparent).onClick((): void => this.onRetry());
        }.width('100%').padding({ left: 12, right: 6 }).backgroundColor(this.palette.subtle).borderRadius(16)
          .constraintSize({ minHeight: 36 }).margin({ bottom: 4 });
      }
    }.width('100%').padding({ bottom: 3 });
  }
}
