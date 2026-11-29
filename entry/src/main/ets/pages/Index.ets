// Root ArkUI entry page matching Kettu for iOS MainView:
// - Welcome gate before pairing / demo
// - 4-tab shell (Sessions, Bots, Artifacts, Usage) on phones
// - Split master-detail layout on tablets & unfolded foldables (>= 720vp)
// - Modal PairingSheet overlay and pushed Hosts / Settings / SessionDetail routes

import { window } from '@kit.ArkUI';
import {
  BOTTOM_INSET_KEY,
  MAIN_WINDOW_KEY,
  PENDING_PAIRING_LINK_KEY,
  SYSTEM_DARK_MODE_KEY,
  SYSTEM_LANGUAGE_KEY,
  TOP_INSET_KEY,
} from '../entryability/EntryAbility';
import { AppStore, resolveLanguage } from '../state/AppStore';
import { MONO_FONT_FAMILY, SERIF_FONT_FAMILY } from '../theme/Typography';
import { resolvePalette, ThemePalette } from '../theme/Palette';
import { KettuStrings, stringsFor } from '../theme/Strings';
import { ArtifactsTabView } from './ArtifactsTabView';
import { BotsTabView } from './BotsTabView';
import { HomeSessionsTab } from './HomeSessionsTab';
import { HostsView } from './HostsView';
import { PairingSheet } from './PairingSheet';
import { SessionDetailPage } from './SessionDetailPage';
import { SettingsPage } from './SettingsPage';
import { UsageTabView } from './UsageTabView';
import { WelcomeView } from './WelcomeView';

type OverlayRoute = 'none' | 'session' | 'hosts' | 'settings';

@Entry
@Component
struct Index {
  @StorageLink(SYSTEM_DARK_MODE_KEY) @Watch('syncStatusBar') systemDark: boolean = false;
  @StorageLink(SYSTEM_LANGUAGE_KEY) systemLanguage: string = 'zh-Hans';
  @StorageLink(TOP_INSET_KEY) topInset: number = 0;
  @StorageLink(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @StorageLink(PENDING_PAIRING_LINK_KEY) pendingPairingLink: string = '';
  @State @Watch('syncStatusBar') store: AppStore = new AppStore();
  @State currentTab: number = 0;
  @State overlayRoute: OverlayRoute = 'none';
  @State viewportWidth: number = 390;

  private isDark(): boolean {
    if (this.store.themePreference === 'dark') {
      return true;
    }
    if (this.store.themePreference === 'light') {
      return false;
    }
    return this.systemDark;
  }

  private palette(): ThemePalette {
    return resolvePalette(this.isDark());
  }

  private strings(): KettuStrings {
    return stringsFor(resolveLanguage(this.store.languagePreference, this.systemLanguage));
  }

  private isSplitLayout(): boolean {
    return this.viewportWidth >= 720;
  }

  // Light status-bar glyphs over dark grounds, dark ones over light grounds.
  syncStatusBar(): void {
    const win = AppStorage.get<window.Window>(MAIN_WINDOW_KEY);
    if (win === undefined) {
      return;
    }
    const dark = this.isDark();
    void win.setWindowSystemBarProperties({
      statusBarContentColor: dark ? '#FFFFFF' : '#000000',
      navigationBarContentColor: dark ? '#FFFFFF' : '#000000',
    }).catch(() => {});
  }

  onBackPress(): boolean {
    if (this.store.pairing.active) {
      this.store.closePairingSheet();
      return true;
    }
    if (this.store.showsOnboarding && this.store.onboardingStep === 'pair') {
      this.store.onboardingStep = 'welcome';
      return true;
    }
    if (this.overlayRoute !== 'none') {
      this.overlayRoute = 'none';
      return true;
    }
    return false;
  }

  aboutToAppear(): void {
    const font = this.getUIContext().getFont();
    font.registerFont({ familyName: SERIF_FONT_FAMILY, familySrc: $rawfile('fonts/source_serif_4.ttf') });
    font.registerFont({ familyName: MONO_FONT_FAMILY, familySrc: $rawfile('fonts/jetbrains_mono.ttf') });
    this.syncStatusBar();
    if (this.pendingPairingLink.length > 0) {
      const link = this.pendingPairingLink;
      this.pendingPairingLink = '';
      this.store.openPairingSheet();
      void this.store.submitPairingLink(link);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.store.showsOnboarding) {
        WelcomeView({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          topInset: this.topInset,
          bottomInset: this.bottomInset,
          onTryDemo: () => {
            this.store.enableDemoMode();
          },
        });
      } else if (this.overlayRoute === 'hosts') {
        HostsView({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          onBack: () => {
            this.overlayRoute = 'none';
          },
        });
      } else if (this.overlayRoute === 'settings') {
        SettingsPage({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          onBack: () => {
            this.overlayRoute = 'none';
          },
        });
      } else if (!this.isSplitLayout() && this.overlayRoute === 'session' && this.store.activeSessionId !== null) {
        SessionDetailPage({
          store: this.store,
          sessionId: this.store.activeSessionId,
          palette: this.palette(),
          strings: this.strings(),
          showBackButton: true,
          onBack: () => {
            this.overlayRoute = 'none';
          },
        });
      } else if (this.isSplitLayout()) {
        Row() {
          Column() {
            this.MainTabs();
          }
          .width(360)
          .height('100%')
          .border({ width: { right: 1 }, color: this.palette().lineSubtle });

          Column() {
            if (this.store.activeSessionId !== null) {
              SessionDetailPage({
                store: this.store,
                sessionId: this.store.activeSessionId,
                palette: this.palette(),
                strings: this.strings(),
                showBackButton: false,
              });
            } else {
              Column({ space: 8 }) {
                Text(this.strings().welcomeTagline)
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette().ink3);
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.palette().app);
            }
          }
          .layoutWeight(1)
          .height('100%');
        }
        .width('100%')
        .height('100%');
      } else {
        this.MainTabs();
      }

      // Modal Pairing Sheet scrim + drawer
      if (this.store.pairing.active) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(this.palette().scrim)
            .onClick(() => {
              this.store.closePairingSheet();
            });

          PairingSheet({
            store: this.store,
            palette: this.palette(),
            strings: this.strings(),
            bottomInset: this.store.showsOnboarding ? this.bottomInset : 0,
          });
        }
        .width('100%')
        .height('100%');
      }
    }
    .width('100%')
    .height('100%')
    // Onboarding draws edge-to-edge itself; every other page keeps clear of the system bars.
    .padding(this.store.showsOnboarding ? 0 : { top: this.topInset, bottom: this.bottomInset })
    .backgroundColor(this.palette().app)
    .onAreaChange((_oldArea, newArea) => {
      if (typeof newArea.width === 'number') {
        this.viewportWidth = newArea.width;
      }
    });
  }

  @Builder
  private MainTabs() {
    Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
      TabContent() {
        HomeSessionsTab({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          onSelectSession: (sessionId: string) => {
            this.store.activeSessionId = sessionId;
            if (!this.isSplitLayout()) {
              this.overlayRoute = 'session';
            }
          },
          onOpenHosts: () => {
            this.overlayRoute = 'hosts';
          },
          onOpenSettings: () => {
            this.overlayRoute = 'settings';
          },
        });
      }
      .tabBar(this.TabItem(0, this.strings().tabSessions, this.store.needsYouTotal));

      TabContent() {
        BotsTabView({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
        });
      }
      .tabBar(this.TabItem(1, this.strings().tabBots, 0));

      TabContent() {
        ArtifactsTabView({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
        });
      }
      .tabBar(this.TabItem(2, this.strings().tabArtifacts, 0));

      TabContent() {
        UsageTabView({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
        });
      }
      .tabBar(this.TabItem(3, this.strings().tabUsage, 0));
    }
    .barBackgroundColor(this.palette().app)
    .onChange((index: number) => {
      this.currentTab = index;
    })
    .width('100%')
    .height('100%');
  }

  @Builder
  private TabItem(index: number, label: string, badgeCount: number) {
    Column({ space: 2 }) {
      Row({ space: 4 }) {
        Text(label)
          .fontSize(12.5)
          .fontWeight(this.currentTab === index ? 600 : FontWeight.Normal)
          .fontColor(this.currentTab === index ? this.palette().ink : this.palette().ink3);
        if (badgeCount > 0) {
          Text(`${badgeCount}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette().attDot)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .borderRadius(999);
        }
      }
    }
    .justifyContent(FlexAlign.Center)
    .height('100%');
  }
}
