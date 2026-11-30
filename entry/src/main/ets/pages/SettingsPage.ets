// "You" settings screen ported from Kettu for Android YouScreen: sign-in prompt, GitHub star card,
// Computers, This device, Connection and About & Support groups, plus the Appearance, Language and
// About sub pages. Rows that lead to features the HarmonyOS app does not have yet show a toast.

import { common } from '@kit.AbilityKit';
import { deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import type { HostSummary } from '@kettu/kit';
import type { AppStore, LanguagePreference, ThemePreference } from '../state/AppStore';
import { ACCOUNT_STATE_KEY, accountMessage, accountSession, signInAccount } from '../state/AccountState';
import { AccountViewState, initialAccountState } from '../state/AccountSession';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, MONO_FONT_FAMILY, scaledFont, TEXT_SCALE_STEPS } from '../theme/Typography';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';

export type YouSubPage = 'none' | 'appearance' | 'language' | 'about' | 'help';

const KETTU_GITHUB_URL: string = 'https://github.com/KettuAI/Kettu';
const KETTU_GITHUB_ISSUES_URL: string = 'https://github.com/KettuAI/Kettu/issues';
const KETTU_GITHUB_RELEASES_URL: string = 'https://github.com/KettuAI/Kettu/releases';
const KETTU_WEBSITE_URL: string = 'https://www.kettu.sh';
const KETTU_DOCS_URL: string = 'https://www.kettu.sh/docs/';
const KETTU_PRIVACY_URL: string = 'https://www.kettu.sh/privacy/';
// Mirrors AppScope/app.json5 versionName/versionCode until the app reads its bundle info.
const APP_VERSION: string = '0.1.0';
const APP_VERSION_CODE: number = 2;

interface LicenseEntry {
  name: string;
  license: string;
}

@Component
export struct SettingsPage {
  @StorageLink(ACCOUNT_STATE_KEY) account: AccountViewState = initialAccountState();
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};
  onOpenHosts: () => void = () => {};
  onAddComputer: () => void = () => {};
  @Link subPage: YouSubPage;
  @State editingDeviceName: boolean = false;
  @State deviceNameDraft: string = '';
  @State showingLicenses: boolean = false;
  // Mirrors the iOS "已 Star" state after the user taps the star row.
  @State starred: boolean = false;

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
    if (this.subPage === 'about') {
      return this.strings.aboutTitle;
    }
    if (this.subPage === 'help') {
      return this.strings.helpTitle;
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

  private openExternal(url: string): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void ctx.openLink(url).catch(() => {});
  }

  // The factory model name, the fallback shown in the field and to paired computers.
  private defaultDeviceName(): string {
    const name = deviceInfo.marketName;
    return name !== undefined && name.length > 0 ? name : deviceInfo.productModel;
  }

  private effectiveDeviceName(): string {
    return this.store.chosenDeviceName ?? this.defaultDeviceName();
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

  private appearanceKey(): string {
    if (this.store.themePreference === 'light') {
      return 'light';
    }
    if (this.store.themePreference === 'dark') {
      return 'dark';
    }
    return 'system';
  }

  private abi(): string {
    const list = deviceInfo.abiList;
    if (list === undefined || list.length === 0) {
      return 'unknown';
    }
    return list.split(',')[0].trim();
  }

  // Android AboutSettingsSubScreen buildDiagnosticsSummary: version & device facts, never secrets.
  private diagnosticsSummary(): string {
    const lines: string[] = [];
    lines.push(`Kettu for HarmonyOS v${APP_VERSION} (${APP_VERSION_CODE})`);
    lines.push(`Device: ${deviceInfo.manufacture} ${deviceInfo.productModel}`);
    lines.push(`OS: ${deviceInfo.osFullName} (API ${deviceInfo.sdkApiVersion})`);
    lines.push(`ABI: ${this.abi()}`);
    lines.push(`Language: ${this.store.languagePreference} | Appearance: ${this.appearanceKey()}`);
    lines.push(`Local mode: ${this.account.status !== 'signedIn'} | Relay enabled: true`);
    lines.push(`Signed in: ${this.account.status === 'signedIn'}`);
    lines.push(`Paired computers: ${this.store.hosts.length}`);
    return lines.join('\n');
  }

  private copyDiagnostics(): void {
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.diagnosticsSummary());
      board.setData(data).then(() => {
        this.toast(this.strings.actionCopied);
      }).catch(() => {});
    } catch (e) {
      // Clipboard unavailable; nothing to copy.
    }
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
    Stack() {
      Column() {
        this.TopBar();
        Scroll() {
          Column({ space: 20 }) {
            if (this.subPage === 'appearance') {
              this.AppearanceContent();
            } else if (this.subPage === 'language') {
              this.LanguageContent();
            } else if (this.subPage === 'about') {
              this.AboutContent();
            } else if (this.subPage === 'help') {
              this.HelpContent();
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
      .height('100%');

      if (this.editingDeviceName) {
        this.DeviceNameDialog();
      }
      if (this.showingLicenses) {
        this.LicensesDialog();
      }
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
          this.ItemRow('relay', this.strings.youRelay,
            this.account.status === 'signedIn' ? (this.isZh() ? '已登录' : 'Signed in') : this.strings.youNeedsAccount, () => {
            this.comingSoon();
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
            this.subPage = 'help';
          });
          this.RowDivider();
          this.ItemRow('sparkles', this.strings.youWhatsNew, '', () => {
            this.comingSoon();
          });
          this.RowDivider();
          this.ItemRow('info', this.strings.youAbout, APP_VERSION, () => {
            this.subPage = 'about';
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
    this.ItemRow('phone', this.strings.youName, this.effectiveDeviceName(), () => {
      this.deviceNameDraft = this.effectiveDeviceName();
      this.editingDeviceName = true;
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

  // ============================================================================
  // Help sub page (Kettu for iOS HelpView): Documentation / What's new group,
  // Report / GitHub star group, and a note footer. Reporting and starring have
  // no account or host CLI transport on HarmonyOS, so they open GitHub instead.
  // ============================================================================

  @Builder
  private HelpContent() {
    Column() {
      Column() {
        this.CardRow('doc', this.strings.helpDocs, '', 'kettu.sh', 'external', () => {
          this.openExternal(KETTU_DOCS_URL);
        });
        this.RowDivider();
        this.CardRow('sparkles', this.strings.youWhatsNew, '', APP_VERSION, 'chevron', () => {
          this.openExternal(KETTU_GITHUB_RELEASES_URL);
        });
      }
      .groupCard();
    }
    .width('100%');

    Column() {
      Column() {
        this.CardRow('bug', this.strings.youReport, '', '', 'chevron', () => {
          this.openExternal(KETTU_GITHUB_ISSUES_URL);
        });
        this.RowDivider();
        this.StarRow();
      }
      .groupCard();
      // iOS centers this note under the group; left-aligned to match the screenshot.
      Text(this.strings.helpReportNote)
        .fontSize(scaledFont(12, this.store.textSizeIndex))
        .lineHeight(scaledFont(17, this.store.textSizeIndex))
        .fontColor(this.palette.faint)
        .padding({ left: 12, right: 12, top: 8 })
        .width('100%');
    }
    .width('100%');
  }

  // The star row of the iOS Help screen: a filled fox-orange star that stays
  // "Starred" once tapped. HarmonyOS cannot reach the desktop GitHub CLI, so
  // the tap opens the repository where a signed-in user can star it.
  @Builder
  private StarRow() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'star-filled', iconSize: 20, tint: this.palette.fox });
      }
      .width(24);
      Text(this.strings.youStarButton)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.starred) {
        Text(this.strings.helpStarred)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1);
      } else {
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
      }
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
      this.starred = true;
      this.openExternal(KETTU_GITHUB_URL);
    });
  }

  // ============================================================================
  // About sub page (Android AboutSettingsSubScreen): brand hero, software update,
  // website/GitHub/privacy/licenses links, diagnostics copy card.
  // ============================================================================

  @Builder
  private AboutContent() {
    // 1. Brand hero: app icon, name, version/build and OS line.
    Column() {
      Image($r('app.media.startIcon'))
        .width(88)
        .height(88)
        .borderRadius(22)
        .shadow({ radius: 18, color: '#26000000', offsetY: 7 });
      Text(this.strings.aboutAppLine)
        .fontSize(scaledFont(21, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .margin({ top: 14 });
      Text(`v${APP_VERSION} (${APP_VERSION_CODE})`)
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink3)
        .margin({ top: 3 });
      Text(`${deviceInfo.osFullName} · API ${deviceInfo.sdkApiVersion}`)
        .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
        .fontColor(this.palette.faint)
        .margin({ top: 2 });
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 });

    // 1.5 Software update card. There is no update service on HarmonyOS yet, so it
    // always reads "up to date"; tapping rechecks, which is a no-op toast for now.
    Column() {
      this.GroupHeader(this.strings.aboutSoftwareUpdate);
      Column() {
        this.CardRow('refresh', this.strings.aboutUpToDate,
          this.strings.aboutUpToDateHint.replace('%s', `v${APP_VERSION}`),
          '', 'chevron', () => {
            this.toast(this.strings.aboutUpToDate);
          });
      }
      .groupCard();
    }
    .width('100%');

    // 2. Website, GitHub, privacy and open source licenses.
    Column() {
      Column() {
        this.CardRow('globe', this.strings.aboutWebsite, 'kettu.sh', '', 'external', () => {
          this.openExternal(KETTU_WEBSITE_URL);
        });
        this.RowDivider();
        this.CardRow('github', 'GitHub', 'KettuAI/Kettu', '', 'external', () => {
          this.openExternal(KETTU_GITHUB_URL);
        });
        this.RowDivider();
        this.CardRow('shield', this.strings.aboutPrivacy, '', '', 'external', () => {
          this.openExternal(KETTU_PRIVACY_URL);
        });
        this.RowDivider();
        this.CardRow('doc', this.strings.aboutLicenses, '', '', 'chevron', () => {
          this.showingLicenses = true;
        });
      }
      .groupCard();
      this.GroupFooter('© 2026 Kettu');
    }
    .width('100%');

    // 3. Diagnostics card with a copy-to-clipboard button.
    Column() {
      this.GroupHeader(this.strings.aboutDiagnostics);
      Column() {
        Text(this.diagnosticsSummary())
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .lineHeight(scaledFont(18, this.store.textSizeIndex))
          .fontFamily(MONO_FONT_FAMILY)
          .fontColor(this.palette.ink2)
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor(this.palette.codeBlock)
          .border({ width: 0.5, color: this.palette.line });
        KettuButton({
          text: this.strings.aboutCopyDiagnostics,
          icon: 'copy',
          palette: this.palette,
          textSizeIndex: this.store.textSizeIndex,
          onTap: () => {
            this.copyDiagnostics();
          },
        })
          .margin({ top: 12 });
      }
      .padding(14)
      .groupCard();
      this.GroupFooter(this.strings.aboutDiagnosticsNote);
    }
    .width('100%');
  }

  // ============================================================================
  // Dialogs
  // ============================================================================

  // Android EditDeviceNameDialog: title, hint, rounded text field, Cancel / Save.
  @Builder
  private DeviceNameDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick(() => {
          this.editingDeviceName = false;
        });
      Column({ space: 10 }) {
        Text(this.strings.deviceNameDialogTitle)
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .width('100%');
        Text(this.strings.deviceNameDialogHint)
          .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
          .lineHeight(scaledFont(KettuType.facts.lineHeight, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .width('100%');
        TextInput({ placeholder: this.defaultDeviceName(), text: this.deviceNameDraft })
          .width('100%')
          .height(44)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .border({ width: 0.5, color: this.palette.line })
          .padding({ left: 12, right: 12 })
          .maxLength(64)
          .margin({ top: 4 })
          .onChange((val: string) => {
            this.deviceNameDraft = val;
          });
        Row() {
          Blank();
          Text(this.strings.actionCancel)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .onClick(() => {
              this.editingDeviceName = false;
            });
          Text(this.strings.actionSave)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.deviceNameDraft.trim().length > 0 ? this.palette.control : this.palette.disabled)
            .padding({ left: 16, right: 4, top: 10, bottom: 10 })
            .onClick(() => {
              const cleaned = this.deviceNameDraft.trim();
              if (cleaned.length === 0) {
                return;
              }
              this.store.chosenDeviceName = cleaned === this.defaultDeviceName() ? null : cleaned;
              this.editingDeviceName = false;
              this.toast(this.strings.deviceNameUpdated);
            });
        }
        .width('100%')
        .margin({ top: 8 });
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {
        // Swallow taps so they never reach the scrim dismiss layer.
      });
    }
    .width('100%')
    .height('100%');
  }

  // Android licenses AlertDialog: library / license rows plus the trademark note.
  @Builder
  private LicensesDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick(() => {
          this.showingLicenses = false;
        });
      Column({ space: 9 }) {
        Text(this.strings.aboutLicenses)
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .width('100%')
          .margin({ bottom: 4 });
        ForEach(this.licenseEntries(), (entry: LicenseEntry) => {
          Row() {
            Text(entry.name)
              .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(entry.license)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink3);
          }
          .width('100%');
        }, (entry: LicenseEntry) => entry.name);
        Text(this.strings.aboutTrademarkNote)
          .fontSize(scaledFont(KettuType.tag.size, this.store.textSizeIndex))
          .fontColor(this.palette.faint)
          .width('100%')
          .margin({ top: 4 });
        Row() {
          Blank();
          Text(this.strings.actionDone)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control)
            .padding({ left: 16, right: 4, top: 10, bottom: 10 })
            .onClick(() => {
              this.showingLicenses = false;
            });
        }
        .width('100%')
        .margin({ top: 6 });
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {
        // Swallow taps so they never reach the scrim dismiss layer.
      });
    }
    .width('100%')
    .height('100%');
  }

  private licenseEntries(): LicenseEntry[] {
    return [
      { name: 'OpenHarmony SDK', license: 'Apache-2.0' },
      { name: 'JetBrains Mono & Source Serif 4', license: 'OFL-1.1' },
      { name: 'Hugeicons', license: 'MIT' },
    ];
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
            Text(this.account.reading?.account.name || this.account.reading?.account.email || this.strings.youSignInTitle)
              .fontSize(scaledFont(18, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontColor(this.palette.ink);
            Text(this.account.reading?.plan?.name || this.account.reading?.subscription.status || this.strings.youLocalMode)
              .fontSize(scaledFont(11.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.info)
              .backgroundColor(this.palette.infoTint)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(6);
          }
          Text(this.account.reading?.account.email || this.strings.youSignInBody)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%');

      if (this.account.reading?.usage) {
        Text(this.accountUsage())
          .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%');
      }
      if (accountMessage(this.account, this.isZh()).length > 0) {
        Text(accountMessage(this.account, this.isZh()))
          .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
          .fontColor(this.account.error.length > 0 ? this.palette.dangerStrong : this.palette.ink2)
          .width('100%');
      }
      KettuButton({
        text: this.account.status === 'signedIn' ? (this.isZh() ? '退出登录' : 'Sign out') :
          this.account.status === 'signingIn' ? this.strings.actionCancel : this.strings.youSignInButton,
        icon: 'user',
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        onTap: () => {
          if (this.account.status === 'signedIn') {
            void accountSession.signOut();
          } else if (this.account.status === 'signingIn') {
            accountSession.cancel();
          } else {
            void signInAccount(this.getUIContext().getHostContext(), this.isZh() ? 'zh-CN' : 'en', this.store.chosenDeviceName);
          }
        },
      });
      if (this.account.status === 'signedIn') {
        KettuButton({
          text: this.isZh() ? '刷新账号' : 'Refresh account',
          buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
          enabledState: !this.account.busy,
          onTap: () => {
            accountSession.setLanguage(this.isZh() ? 'zh-CN' : 'en');
            void accountSession.check();
          },
        });
      }
      if (this.account.error === 'storage') {
        KettuButton({
          text: this.isZh() ? '清除本机登录信息' : 'Clear saved sign-in',
          buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
          onTap: () => { void accountSession.signOut(); },
        });
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line });
  }

  private accountUsage(): string {
    const usage = this.account.reading?.usage;
    const plan = this.account.reading?.plan;
    if (!usage) {
      return '';
    }
    const devices = plan ? `${usage.devices} / ${plan.maxDevices}` : `${usage.devices}`;
    const storage = (usage.storageBytes / (1024 * 1024)).toFixed(1);
    const limit = plan ? ` / ${(plan.storageBytes / (1024 * 1024)).toFixed(1)}` : '';
    return this.isZh() ? `设备 ${devices} · 存储 ${storage}${limit} MiB` :
      `Devices ${devices} · Storage ${storage}${limit} MiB`;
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
          this.openExternal(KETTU_GITHUB_URL);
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

  // Android SettingsGroupSection footer: small note centered under the card.
  @Builder
  private GroupFooter(footer: string) {
    Text(footer)
      .fontSize(scaledFont(12, this.store.textSizeIndex))
      .lineHeight(scaledFont(17, this.store.textSizeIndex))
      .fontColor(this.palette.faint)
      .textAlign(TextAlign.Center)
      .padding({ left: 12, right: 12, top: 8 })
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
    this.CardRow(icon, title, '', value, 'chevron', action);
  }

  // Settings row with optional subtitle under the title and a chevron or external-link arrow.
  @Builder
  private CardRow(icon: string, title: string, subtitle: string, value: string, tail: 'chevron' | 'external' | 'none', action: () => void) {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: icon, iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Column({ space: 2 }) {
        Text(title)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .lineHeight(scaledFont(17, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      if (value.length > 0) {
        Text(value)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '40%' });
      }
      if (tail === 'chevron') {
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
      } else if (tail === 'external') {
        KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.faint });
      }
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
