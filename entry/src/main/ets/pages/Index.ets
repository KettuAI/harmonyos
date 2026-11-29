// Root ArkUI entry page matching Kettu for iOS MainView:
// - Welcome gate before pairing / demo
// - 4-tab shell (Sessions, Bots, Artifacts, Usage) on phones
// - Split master-detail layout on tablets & unfolded foldables (>= 720vp)
// - Modal PairingSheet overlay and pushed Hosts / Settings / SessionDetail routes

import { PENDING_PAIRING_LINK_KEY, SYSTEM_DARK_MODE_KEY } from '../entryability/EntryAbility';
import { AppStore } from '../state/AppStore';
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
  @StorageLink(SYSTEM_DARK_MODE_KEY) systemDark: boolean = false;
  @StorageLink(PENDING_PAIRING_LINK_KEY) pendingPairingLink: string = '';
  @State store: AppStore = new AppStore();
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
    return stringsFor(this.store.language);
  }

  private isSplitLayout(): boolean {
    return this.viewportWidth >= 720;
  }

  aboutToAppear(): void {
    if (this.pendingPairingLink.length > 0) {
      const link = this.pendingPairingLink;
      this.pendingPairingLink = '';
      this.store.openPairingSheet();
      void this.store.submitPairingLink(link);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (!this.store.hasWorkspace) {
        WelcomeView({
          palette: this.palette(),
          strings: this.strings(),
          textSizeIndex: this.store.textSizeIndex,
          onPairComputer: () => {
            this.store.openPairingSheet();
          },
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
          });
        }
        .width('100%')
        .height('100%');
      }
    }
    .width('100%')
    .height('100%')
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
