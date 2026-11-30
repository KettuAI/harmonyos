// Desktop-grade mobile composer tray matching Kettu for iOS:
// model/effort/permission controls, context usage indicator, queued count, and send/queue action.

import type { EffortLevel, PermissionMode, SessionSummary } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';

const EFFORT_ORDER: EffortLevel[] = ['low', 'medium', 'high', 'max'];
const MODE_ORDER: PermissionMode[] = ['default', 'accept_edits', 'plan', 'auto'];

@Component
export struct ComposerBar {
  @Prop session: SessionSummary;
  @Prop queuedCount: number = 0;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = true;
  @Prop loading: boolean = false;
  @Prop demo: boolean = false;
  @State sending: boolean = false;
  @State sendFailed: boolean = false;
  @State draft: string = '';
  onSend: (text: string) => Promise<boolean> = async () => false;
  onUpdateControls: (effort: EffortLevel, mode: PermissionMode) => void = () => {};

  private async submit(): Promise<void> {
    if (this.sending || !this.online || this.draft.trim().length === 0) {
      return;
    }
    const draft = this.draft;
    this.sending = true;
    this.sendFailed = false;
    try {
      if (await this.onSend(draft.trim())) {
        if (this.draft === draft) {
          this.draft = '';
        }
      } else {
        this.sendFailed = true;
      }
    } finally {
      this.sending = false;
    }
  }

  private cycleEffort(): void {
    const idx = EFFORT_ORDER.indexOf(this.session.effort);
    const next = EFFORT_ORDER[(idx + 1) % EFFORT_ORDER.length];
    this.onUpdateControls(next, this.session.permissionMode);
  }

  private cycleMode(): void {
    const idx = MODE_ORDER.indexOf(this.session.permissionMode);
    const next = MODE_ORDER[(idx + 1) % MODE_ORDER.length];
    this.onUpdateControls(this.session.effort, next);
  }

  private contextColor(): string {
    const pct = this.session.contextPercent;
    if (pct >= 95) {
      return this.palette.usageRed;
    }
    if (pct >= 80) {
      return this.palette.usageOrange;
    }
    if (pct >= 50) {
      return this.palette.usageBlue;
    }
    return this.palette.usageGreen;
  }

  build() {
    Column({ space: 8 }) {
      if (this.sendFailed || !this.online) {
        Text(this.sendFailed ? this.strings.sendFailed : this.loading ? this.strings.connecting : this.strings.connectionOffline)
          .fontColor(this.palette.danger).fontSize(scaledFont(13, this.textSizeIndex));
      }
      if (!this.demo && this.session.phase === 'needs_you') {
        Text(this.strings.pendingOnHost).fontColor(this.palette.ink2).fontSize(scaledFont(13, this.textSizeIndex));
      }
      if (this.queuedCount > 0) {
        Row({ space: 6 }) {
          Text(`${this.strings.queuedLabel}: ${this.queuedCount}`)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontColor(this.palette.ink2);
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 4 });
      }

      Column({ space: 8 }) {
        TextArea({ placeholder: this.strings.composerPlaceholder, text: this.draft })
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor('transparent')
          .constraintSize({ minHeight: 40, maxHeight: 120 })
          .width('100%')
          .onChange((value: string) => {
            this.draft = value;
          });

        Row({ space: 6 }) {
          // Model pill
          Text(this.session.model)
            .fontSize(scaledFont(11.5, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .backgroundColor(this.palette.subtle)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(8)
            .maxLines(1);

          if (this.demo) {
            // Effort cycle chip
            Text(this.session.effort)
              .fontSize(scaledFont(11.5, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .backgroundColor(this.palette.subtle)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(8)
              .onClick(() => {
                this.cycleEffort();
              });

            // Permission mode chip
            Text(this.session.permissionMode)
              .fontSize(scaledFont(11.5, this.textSizeIndex))
              .fontColor(
                this.session.permissionMode === 'auto' ? this.palette.violet : this.palette.ink2
              )
              .backgroundColor(
                this.session.permissionMode === 'auto'
                  ? this.palette.violetTint
                  : this.palette.subtle
              )
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(8)
              .onClick(() => {
                this.cycleMode();
              });

          }

          Blank();

          // Context percentage badge
          Text(`${this.session.contextPercent}%`)
            .fontSize(scaledFont(11.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.contextColor())
            .margin({ right: 4 });

          Button(this.session.phase === 'running' ? this.strings.composerQueue : this.strings.composerSend)
            .height(32)
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onFill)
            .backgroundColor(this.palette.inkFill)
            .borderRadius(999)
            .padding({ left: 14, right: 14 })
            .enabled(this.online && !this.sending && this.draft.trim().length > 0)
            .opacity(this.draft.trim().length > 0 ? 1 : 0.4)
            .onClick(() => {
              void this.submit();
            });
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 10 })
      .backgroundColor(this.palette.composerCard)
      .borderRadius(18)
      .border({ width: 1, color: this.palette.line });
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 12 })
    .backgroundColor(this.palette.tray);
  }
}
