import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { TypeSize } from '../theme/Metrics';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

/** A read that is about to end says nothing; after this long it says what it waits for. */
const QUIET_MS: number = 1200;

/** Stands where Home will be until the paired computers are read, and says so when they cannot be. */
@Component
export struct HostsReadView {
  @Prop failed: boolean = false;
  @Prop retrying: boolean = false;
  @Prop palette: ThemePalette;
  strings: KettuStrings | undefined = undefined;
  textSizeIndex: number = 2;
  onRetry: () => void = () => {};
  onPair: () => void = () => {};
  onSettings: () => void = () => {};
  @State private slow: boolean = false;
  private timer: number = -1;

  aboutToAppear(): void {
    this.timer = setTimeout((): void => { this.slow = true; }, QUIET_MS);
  }

  aboutToDisappear(): void {
    clearTimeout(this.timer);
  }

  @Builder
  private Way(label: string, above: number, act: () => void) {
    Text(label)
      .fontSize(scaledFont(TypeSize.row, this.textSizeIndex))
      .fontColor(this.palette.control)
      .textAlign(TextAlign.Center)
      .padding({ left: 24, right: 24, top: 11, bottom: 11 })
      .constraintSize({ minHeight: 44 })
      .margin({ top: above })
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .onClick((): void => act());
  }

  build() {
    Column() {
      if (this.failed) {
        KettuIcon({ icon: 'alert', iconSize: 28, tint: this.palette.ink3 });
        Text(this.strings!.hostsReadFailedTitle)
          .fontSize(scaledFont(TypeSize.row + 3, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .textAlign(TextAlign.Center)
          .margin({ top: 14 });
        Text(this.strings!.hostsReadFailedNote)
          .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
          .lineHeight(scaledFont(TypeSize.detail + 7, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .textAlign(TextAlign.Center)
          .margin({ top: 6 });
        Row({ space: 8 }) {
          if (this.retrying) {
            LoadingProgress().width(16).height(16).color(this.palette.onFill);
          }
          Text(this.strings!.hostsReadRetry)
            .fontSize(scaledFont(TypeSize.row, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onFill);
        }
        .height(44)
        .padding({ left: 24, right: 24 })
        .borderRadius(22)
        .backgroundColor(this.palette.inkFill)
        .opacity(this.retrying ? 0.6 : 1)
        .margin({ top: 20 })
        .accessibilityGroup(true)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => {
          if (!this.retrying) this.onRetry();
        });
        this.Way(this.strings!.hostsReadPair, 8, this.onPair);
        this.Way(this.strings!.hostsReadSettings, 0, this.onSettings);
      } else if (this.slow) {
        LoadingProgress().width(24).height(24).color(this.palette.ink3);
        Text(this.strings!.hostsReading)
          .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .margin({ top: 10 });
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: '100%' })
    .padding({ left: 32, right: 32 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.palette.app);
  }
}
