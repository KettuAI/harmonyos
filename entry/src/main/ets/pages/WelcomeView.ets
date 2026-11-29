// First-run onboarding view matching Kettu for iOS WelcomeView.

import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { FoxBadge } from '../components/FoxMark';

@Component
export struct WelcomeView {
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  onPairComputer: () => void = () => {};
  onTryDemo: () => void = () => {};

  build() {
    Column({ space: 24 }) {
      Blank();

      Column({ space: 16 }) {
        FoxBadge({ badgeSize: 72, palette: this.palette });

        Text('Kettu')
          .fontSize(scaledFont(32, this.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink);

        Text(this.strings.welcomeTagline)
          .fontSize(scaledFont(17, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink2);

        Text(this.strings.welcomeSubtitle)
          .fontSize(scaledFont(14.5, this.textSizeIndex))
          .lineHeight(scaledFont(21, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 340 });
      }
      .alignItems(HorizontalAlign.Center);

      Blank();

      Column({ space: 12 }) {
        Button(this.strings.pairComputer)
          .width('100%')
          .height(50)
          .fontSize(scaledFont(16, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.onFill)
          .backgroundColor(this.palette.inkFill)
          .borderRadius(14)
          .onClick(() => {
            this.onPairComputer();
          });

        Button(this.strings.tryDemo)
          .width('100%')
          .height(48)
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.primaryBg)
          .borderRadius(14)
          .onClick(() => {
            this.onTryDemo();
          });

        Text(this.strings.settingsEncryptionNote)
          .fontSize(scaledFont(11.5, this.textSizeIndex))
          .fontColor(this.palette.faint)
          .textAlign(TextAlign.Center)
          .margin({ top: 6 });
      }
      .width('100%')
      .constraintSize({ maxWidth: 400 })
      .padding({ left: 24, right: 24, bottom: 32 });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app)
    .alignItems(HorizontalAlign.Center);
  }
}
