// Settings page covering theme, bilingual language toggle, 7 text sizes, relay URL, and offline demo mode.

import type { AppStore, LanguagePreference, ThemePreference } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont, TEXT_SCALE_STEPS } from '../theme/Typography';

@Component
export struct SettingsPage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  build() {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Button('‹ ' + this.strings.back)
          .height(32)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.control)
          .backgroundColor('transparent')
          .padding({ left: 4, right: 8 })
          .onClick(() => {
            this.onBack();
          });
        Text(this.strings.navSettings)
          .fontSize(scaledFont(19, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 12, bottom: 10 })
      .backgroundColor(this.palette.app)
      .border({ width: { bottom: 1 }, color: this.palette.lineSubtle });

      Scroll() {
        Column({ space: 16 }) {
          // Appearance & Language group
          Column({ space: 12 }) {
            Text(this.strings.settingsAppearance)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink3)
              .width('100%');

            Row({ space: 8 }) {
              this.ThemeOption('system', this.strings.themeSystem);
              this.ThemeOption('light', this.strings.themeLight);
              this.ThemeOption('dark', this.strings.themeDark);
            }
            .width('100%');

            Divider().color(this.palette.lineSubtle);

            Row() {
              Text(this.strings.settingsLanguage)
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              Row({ space: 6 }) {
                this.LangChip('system', this.strings.themeSystem);
                this.LangChip('zh-CN', '简体中文');
                this.LangChip('en', 'English');
              }
            }
            .width('100%');

            Divider().color(this.palette.lineSubtle);

            Column({ space: 6 }) {
              Row() {
                Text(this.strings.settingsTextSize)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
                Text(`${Math.round(TEXT_SCALE_STEPS[this.store.textSizeIndex] * 100)}%`)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .width('100%');

              Slider({
                value: this.store.textSizeIndex,
                min: 0,
                max: TEXT_SCALE_STEPS.length - 1,
                step: 1,
              })
                .selectedColor(this.palette.control)
                .onChange((val: number) => {
                  this.store.textSizeIndex = Math.round(val);
                });
            }
            .width('100%');
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.palette.card)
          .borderRadius(16)
          .border({ width: 1, color: this.palette.lineSubtle });

          // Connection & Offline Demo group
          Column({ space: 12 }) {
            Text(this.strings.settingsConnection)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink3)
              .width('100%');

            Row() {
              Text(this.strings.settingsRelayUrl)
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              Text(this.store.relayUrl)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .width('100%');

            Divider().color(this.palette.lineSubtle);

            Row() {
              Text(this.strings.settingsOfflineDemo)
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              Toggle({ type: ToggleType.Switch, isOn: this.store.demoMode })
                .selectedColor(this.palette.switchOn)
                .onChange((isOn: boolean) => {
                  if (isOn) {
                    this.store.enableDemoMode();
                  } else {
                    this.store.disableDemoMode();
                  }
                });
            }
            .width('100%');
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.palette.card)
          .borderRadius(16)
          .border({ width: 1, color: this.palette.lineSubtle });

          // About
          Column({ space: 6 }) {
            Text(this.strings.settingsAbout)
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink);
            Text('v0.0.1 · sh.kettu.harmonyos')
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.ink2);
            Text(this.strings.settingsEncryptionNote)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(14)
          .backgroundColor(this.palette.card)
          .borderRadius(16)
          .border({ width: 1, color: this.palette.lineSubtle });
        }
        .padding(16);
      }
      .layoutWeight(1)
      .width('100%');
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }

  @Builder
  private ThemeOption(pref: ThemePreference, label: string) {
    Text(label)
      .fontSize(scaledFont(13, this.store.textSizeIndex))
      .fontWeight(this.store.themePreference === pref ? 600 : FontWeight.Normal)
      .fontColor(this.store.themePreference === pref ? this.palette.primaryInk : this.palette.ink2)
      .backgroundColor(
        this.store.themePreference === pref ? this.palette.primaryBg : this.palette.subtle
      )
      .textAlign(TextAlign.Center)
      .padding({ top: 8, bottom: 8 })
      .borderRadius(10)
      .layoutWeight(1)
      .onClick(() => {
        this.store.themePreference = pref;
      });
  }

  @Builder
  private LangChip(lang: LanguagePreference, label: string) {
    Text(label)
      .fontSize(scaledFont(13, this.store.textSizeIndex))
      .fontWeight(this.store.languagePreference === lang ? 600 : FontWeight.Normal)
      .fontColor(this.store.languagePreference === lang ? this.palette.primaryInk : this.palette.ink2)
      .backgroundColor(this.store.languagePreference === lang ? this.palette.primaryBg : this.palette.subtle)
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(8)
      .onClick(() => {
        this.store.languagePreference = lang;
      });
  }
}
