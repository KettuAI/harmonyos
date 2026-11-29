// "You" settings screen ported from Kettu for Android YouScreen: sign-in prompt, GitHub star card,
// Computers, This device, Connection and About & Support groups, plus the Appearance and Language
// sub pages. Rows that lead to features the HarmonyOS app does not have yet show a toast.

import { common } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import type { HostSummary } from '@kettu/kit';
import type { AppStore, LanguagePreference, ThemePreference } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont, TEXT_SCALE_STEPS } from '../theme/Typography';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';

export type YouSubPage = 'none' | 'appearance' | 'language';

const KETTU_GITHUB_URL: string = 'https://github.com/KettuAI/Kettu';
const APP_VERSION: string = '0.0.1';

@Component
export struct SettingsPage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};
  onOpenHosts: () => void = () => {};
  onAddComputer: () => void = () => {};
  @Link subPage: YouSubPage;

  private isZh(): boolean {
    return this.strings.youTitle === '你';
  }

  private title(): string {
    if (this.subPage === 'appearance') {
      return this.strings.settingsAppearance;
    }
    if (this.subPage === 'language') {
      return this.strings.settingsLanguage;
    }
    return this.strings.youTitle;
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (e) {
      // A toast that cannot show is not worth surfacing.
    }
  }

  private comingSoon(): void {
    this.toast(this.isZh() ? '鸿蒙版暂未支持' : 'Not available on HarmonyOS yet');
  }

  private deviceName(): string {
    const name = deviceInfo.marketName;
    return name !== undefined && name.length > 0 ? name : deviceInfo.productModel;
  }

  private themeLabel(pref: ThemePreference): string {
    if (pref === 'light') {
      return this.strings.themeLight;
    }
    if (pref === 'dark') {
      return this.strings.themeDark;
    }
    return this.strings.themeSystem;
  }

  private languageLabel(pref: LanguagePreference): string {
    if (pref === 'zh-CN') {
      return '简体中文';
    }
    if (pref === 'en') {
      return 'English';
    }
    return this.strings.languageSystem;
  }

  // Back from a sub page first, then out of the screen. Index does the same for the system back.
  private handleBack(): void {
    if (this.subPage !== 'none') {
      this.subPage = 'none';
    } else {
      this.onBack();
    }
  }

  build() {
    Column() {
      this.TopBar();
      Scroll() {
        Column({ space: 20 }) {
          if (this.subPage === 'appearance') {
            this.AppearanceContent();
          } else if (this.subPage === 'language') {
            this.LanguageContent();
          } else {
            this.YouContent();
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 36 });
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }

  // Android SettingsTopBar: round back button, centered title, hairline divider.
  @Builder
  private TopBar() {
    Column() {
      Row() {
        Stack() {
          KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
        }
        .width(38)
        .height(38)
        .borderRadius(19)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .onClick(() => {
          this.handleBack();
        });
        Text(this.title())
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .layoutWeight(1);
        Blank().width(38);
      }
      .width('100%')
      .height(52)
      .padding({ left: 12, right: 12 });
      Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
    }
    .backgroundColor(this.palette.app);
  }

  @Builder
  private YouContent() {
    Column({ space: 12 }) {
      this.SignInCard();
      if (!this.store.starDismissed) {
        this.StarCard();
      }
    }
    .width('100%');

    // Computers
    Column() {
      this.GroupHeader(this.strings.youComputers);
      Column() {
          this.ComputersRows();
      }
      .groupCard();
    }
    .width('100%');

    // This device
    Column() {
      this.GroupHeader(this.strings.youThisDevice);
      Column() {
          this.DeviceRows();
      }
      .groupCard();
    }
    .width('100%');

    // Connection
    Column() {
      this.GroupHeader(this.strings.youConnection);
      Column() {
          this.ItemRow('relay', this.strings.youRelay, this.strings.youNeedsAccount, () => {
            this.comingSoon();
          });
          this.RowDivider();
          this.ToggleRow('sparkles', this.strings.settingsOfflineDemo, this.store.demoMode, (on: boolean) => {
            if (on) {
              this.store.enableDemoMode();
            } else {
              this.store.disableDemoMode();
            }
          });
      }
      .groupCard();
    }
    .width('100%');

    // About & Support
    Column() {
      this.GroupHeader(this.strings.youAboutSupport);
      Column() {
          this.ItemRow('bug', this.strings.youReport, '', () => {
            this.comingSoon();
          });
          this.RowDivider();
          this.ItemRow('help', this.strings.youHelp, '', () => {
            this.comingSoon();
          });
          this.RowDivider();
          this.ItemRow('sparkles', this.strings.youWhatsNew, '', () => {
            this.comingSoon();
          });
          this.RowDivider();
          this.ItemRow('info', this.strings.youAbout, APP_VERSION, () => {
            this.toast(`Kettu for HarmonyOS ${APP_VERSION} · ${this.strings.settingsEncryptionNote}`);
          });
      }
      .groupCard();
    }
    .width('100%');
  }

  @Builder
  private ComputersRows() {
    ForEach(this.store.hosts, (host: HostSummary) => {
      Row({ space: 12 }) {
        Stack() {
          KettuIcon({
            icon: 'computer',
            iconSize: 20,
            tint: host.connection === 'offline' ? this.palette.ink3 : this.palette.ink,
          });
        }
        .width(24);
        Text(host.name)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        Column()
          .width(7)
          .height(7)
          .borderRadius(7 / 2)
          .backgroundColor(host.connection === 'offline' ? this.palette.faint : this.palette.online);
        Text(host.connection === 'offline' ? this.strings.connectionOffline
          : host.connection === 'relay' ? this.strings.youRelay : this.strings.connectionDirect)
          .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1);
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 13, bottom: 13 })
      .onClick(() => {
        this.onOpenHosts();
      });
      this.RowDivider();
    }, (host: HostSummary) => host.id);

    if (this.store.hosts.length > 0) {
      this.ItemRow('computer', this.strings.allComputers, `${this.store.hosts.length}`, () => {
        this.onOpenHosts();
      });
      this.RowDivider();
    }

    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'plus', iconSize: 20, tint: this.palette.control });
      }
      .width(24);
      Text(this.strings.youAddComputer)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.control)
        .layoutWeight(1);
      KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .onClick(() => {
      this.onAddComputer();
    });
  }

  @Builder
  private DeviceRows() {
    this.ItemRow('phone', this.strings.youName, this.deviceName(), () => {
      this.comingSoon();
    });
    this.RowDivider();
    this.ItemRow('bell', this.strings.youNotifications, this.strings.youOff, () => {
      this.comingSoon();
    });
    this.RowDivider();
    this.ItemRow('appearance', this.strings.settingsAppearance, this.themeLabel(this.store.themePreference), () => {
      this.subPage = 'appearance';
    });
    this.RowDivider();
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'apps', iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Text(this.strings.youAppIcon)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      Image($r('app.media.startIcon'))
        .width(22)
        .height(22)
        .borderRadius(6);
      Text('Kettu')
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontColor(this.palette.ink2);
      KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .onClick(() => {
      this.comingSoon();
    });
    this.RowDivider();
    this.ItemRow('language', this.strings.settingsLanguage, this.languageLabel(this.store.languagePreference), () => {
      this.subPage = 'language';
    });
    this.RowDivider();
    this.ItemRow('lock', this.strings.youSecurity, this.strings.youOff, () => {
      this.comingSoon();
    });
    this.RowDivider();
    this.ItemRow('database', this.strings.youStorage, '0 B', () => {
      this.comingSoon();
    });
  }

  @Builder
  private SignInCard() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Image($r('app.media.startIcon'))
          .width(48)
          .height(48)
          .borderRadius(12);
        Column({ space: 3 }) {
          Row({ space: 8 }) {
            Text(this.strings.youSignInTitle)
              .fontSize(scaledFont(18, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Text(this.strings.youLocalMode)
              .fontSize(scaledFont(11.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.info)
              .backgroundColor(this.palette.infoTint)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(6);
          }
          Text(this.strings.youSignInBody)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%');

      KettuButton({
        text: this.strings.youSignInButton,
        icon: 'user',
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        onTap: () => {
          this.toast(this.strings.onbSignInUnavailable);
        },
      });
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line });
  }

  // GitHub star card with a soft fox-orange radial glow, as YouGitHubStarCard.
  @Builder
  private StarCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        KettuIcon({ icon: 'github', iconSize: 18, tint: this.palette.ink });
        Text('KettuAI/Kettu')
          .fontSize(scaledFont(KettuType.buttonSmall.size, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Stack() {
          KettuIcon({ icon: 'close', iconSize: 13, tint: this.palette.ink3 });
        }
        .width(26)
        .height(26)
        .borderRadius(13)
        .backgroundColor(this.palette.subtle)
        .onClick(() => {
          this.store.starDismissed = true;
        });
      }
      .width('100%');

      Text() {
        Span(this.strings.youStarLead);
        Span(this.strings.youStarAccent).fontColor(this.palette.fox).fontWeight(FontWeight.Medium);
      }
      .width('100%')
      .fontSize(scaledFont(KettuType.body.size, this.store.textSizeIndex))
      .lineHeight(scaledFont(KettuType.body.lineHeight, this.store.textSizeIndex))
      .fontColor(this.palette.ink);

      KettuButton({
        text: this.strings.youStarButton,
        icon: 'star',
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        onTap: () => {
          const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
          void ctx.openLink(KETTU_GITHUB_URL).catch(() => {});
        },
      });
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(this.palette.card)
    .radialGradient({
      center: ['70%', '85%'],
      radius: '75%',
      colors: [['#24FA5615', 0], ['#00FA5615', 1]],
    })
    .border({ width: 0.5, color: this.palette.line });
  }

  @Builder
  private AppearanceContent() {
    Column() {
      this.GroupHeader(this.strings.youColorMode);
      Column() {
          this.ChoiceRow(this.strings.themeSystem, this.store.themePreference === 'system', () => {
            this.store.themePreference = 'system';
          });
          this.RowDivider(14);
          this.ChoiceRow(this.strings.themeLight, this.store.themePreference === 'light', () => {
            this.store.themePreference = 'light';
          });
          this.RowDivider(14);
          this.ChoiceRow(this.strings.themeDark, this.store.themePreference === 'dark', () => {
            this.store.themePreference = 'dark';
          });
      }
      .groupCard();
    }
    .width('100%');

    Column() {
      this.GroupHeader(this.strings.settingsTextSize);
      Column() {
          Column({ space: 6 }) {
            Row() {
              Text('A')
                .fontSize(13)
                .fontColor(this.palette.ink3);
              Blank();
              Text(`${Math.round(TEXT_SCALE_STEPS[this.store.textSizeIndex] * 100)}%`)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink2);
              Blank();
              Text('A')
                .fontSize(20)
                .fontColor(this.palette.ink3);
            }
            .width('100%');
            Slider({ value: this.store.textSizeIndex, min: 0, max: TEXT_SCALE_STEPS.length - 1, step: 1 })
              .selectedColor(this.palette.control)
              .showSteps(true)
              .onChange((val: number) => {
                this.store.textSizeIndex = Math.round(val);
              });
          }
          .padding(14);
      }
      .groupCard();
    }
    .width('100%');
  }

  @Builder
  private LanguageContent() {
    Column() {
      Column() {
          this.ChoiceRow(this.strings.languageSystem, this.store.languagePreference === 'system', () => {
            this.store.languagePreference = 'system';
          });
          this.RowDivider(14);
          this.ChoiceRow('简体中文', this.store.languagePreference === 'zh-CN', () => {
            this.store.languagePreference = 'zh-CN';
          });
          this.RowDivider(14);
          this.ChoiceRow('English', this.store.languagePreference === 'en', () => {
            this.store.languagePreference = 'en';
          });
      }
      .groupCard();
    }
    .width('100%');
  }

  // Android SettingsGroupSection: section header over a rounded hairline card.
  @Builder
  private GroupHeader(header: string) {
    Text(header)
      .fontSize(scaledFont(KettuType.section.size + 0.5, this.store.textSizeIndex))
      .fontColor(this.palette.ink3)
      .padding({ left: 6, right: 6, bottom: 7 })
      .width('100%');
  }

  @Styles
  groupCard() {
    .width('100%')
    .borderRadius(15)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .clip(true)
  }

  @Builder
  private RowDivider(indent: number = 48) {
    Divider()
      .color(this.palette.lineSubtle)
      .strokeWidth(0.5)
      .margin({ left: indent });
  }

  // Android SettingsItemRow with icon, title, value and chevron.
  @Builder
  private ItemRow(icon: string, title: string, value: string, action: () => void) {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: icon, iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Text(title)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (value.length > 0) {
        Text(value)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '50%' });
      }
      KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
      normal: {
        .backgroundColor(Color.Transparent)
      },
    })
    .onClick(() => {
      action();
    });
  }

  @Builder
  private ToggleRow(icon: string, title: string, isOn: boolean, onChange: (on: boolean) => void) {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: icon, iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Text(title)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(this.palette.switchOn)
        .onChange((on: boolean) => {
          onChange(on);
        });
    }
    .width('100%')
    .padding({ left: 14, right: 10, top: 8, bottom: 8 });
  }

  @Builder
  private ChoiceRow(title: string, selected: boolean, action: () => void) {
    Row() {
      Text(title)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      if (selected) {
        KettuIcon({ icon: 'check', iconSize: 18, tint: this.palette.control });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
    .onClick(() => {
      action();
    });
  }
}
