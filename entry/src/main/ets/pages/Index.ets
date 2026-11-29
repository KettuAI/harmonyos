// Root ArkUI entry page matching Kettu for iOS MainView:
// - Welcome gate before pairing / demo
// - 4-tab shell (Sessions, Bots, Artifacts, Usage) on phones
// - Split master-detail layout on tablets & unfolded foldables (>= 720vp)
// - Modal PairingSheet overlay and pushed Hosts / Settings / SessionDetail routes

import { curves, window } from '@kit.ArkUI';
import type { BotSummary, HostSummary } from '@kettu/kit';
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
import { GlassSurface } from '../components/GlassSurface';
import { KettuIcon } from '../components/KettuIcon';
import { ArtifactsTabView } from './ArtifactsTabView';
import { BotsTabView } from './BotsTabView';
import { HomeSessionsTab } from './HomeSessionsTab';
import { HostsView } from './HostsView';
import { PairingSheet } from './PairingSheet';
import { SessionDetailPage } from './SessionDetailPage';
import { SettingsPage, YouSubPage } from './SettingsPage';
import { UsageTabView } from './UsageTabView';
import { WelcomeView } from './WelcomeView';

type OverlayRoute = 'none' | 'session' | 'hosts' | 'settings';

interface DockTab {
  index: number;
  icon: string;
  label: string;
}

// Floating dock geometry (Android PhoneFloatingBottomBar: capsule + round compose button).
const DOCK_HEIGHT: number = 56;
const DOCK_SIDE: number = 16;
const DOCK_GAP: number = 12;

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
  @State shellWidth: number = 390;
  @State settingsSubPage: YouSubPage = 'none';
  // Folds to one glass circle while scrolling down; unfolds at the top or when tapped.
  @State dockExpanded: boolean = true;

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

  private isPhoneShell(): boolean {
    return !this.isSplitLayout() && this.overlayRoute === 'none' && !this.store.showsOnboarding;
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
    if (this.overlayRoute === 'settings' && this.settingsSubPage !== 'none') {
      this.settingsSubPage = 'none';
      return true;
    }
    if (this.store.searchActive && this.overlayRoute === 'none') {
      this.closeSearch();
      return true;
    }
    if (this.overlayRoute !== 'none') {
      this.overlayRoute = 'none';
      return true;
    }
    return false;
  }

  private setDockExpanded(expanded: boolean): void {
    if (this.dockExpanded === expanded) {
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.42, 0.78) }, () => {
      this.dockExpanded = expanded;
    });
  }

  private handleDockScroll(delta: number, atTop: boolean): void {
    if (atTop) {
      this.setDockExpanded(true);
    } else if (delta > 2) {
      this.setDockExpanded(false);
    }
  }

  private closeSearch(): void {
    this.store.searchActive = false;
    this.store.searchQuery = '';
  }

  private openSettings(): void {
    this.settingsSubPage = 'none';
    this.overlayRoute = 'settings';
  }

  private dockTabs(): DockTab[] {
    return [
      { index: 0, icon: 'sessions', label: this.strings().tabSessions },
      { index: 1, icon: 'bot', label: this.strings().tabBots },
      { index: 2, icon: 'artifacts', label: this.strings().tabArtifacts },
      { index: 3, icon: 'usage', label: this.strings().tabUsage },
    ];
  }

  // Room the tab pages keep clear below their last row for the floating dock.
  private dockSpace(): number {
    return DOCK_HEIGHT + (this.isPhoneShell() ? this.bottomInset : 0) + 28;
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
          subPage: $settingsSubPage,
          onBack: () => {
            this.overlayRoute = 'none';
          },
          onOpenHosts: () => {
            this.overlayRoute = 'hosts';
          },
          onAddComputer: () => {
            this.store.openPairingSheet();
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
    // Onboarding draws edge-to-edge itself. The phone tab shell runs its content under the
    // navigation bar behind the floating dock; every other page keeps clear of the system bars.
    .padding(this.store.showsOnboarding ? 0 : { top: this.topInset, bottom: this.isPhoneShell() ? 0 : this.bottomInset })
    .backgroundColor(this.palette().app)
    .onAreaChange((_oldArea, newArea) => {
      if (typeof newArea.width === 'number') {
        this.viewportWidth = newArea.width;
      }
    });
  }

  @Builder
  private MainTabs() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.TopBar();
        if (this.store.searchActive) {
          this.SearchField();
        }
        Stack({ alignContent: Alignment.Top }) {
          Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
            TabContent() {
              HomeSessionsTab({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                isDark: this.isDark(),
                bottomSpace: this.dockSpace(),
                onSelectSession: (sessionId: string) => {
                  this.store.activeSessionId = sessionId;
                  if (!this.isSplitLayout()) {
                    this.overlayRoute = 'session';
                  }
                },
                onAddComputer: () => {
                  this.store.openPairingSheet();
                },
                onOpenBots: () => {
                  this.currentTab = 1;
                  this.setDockExpanded(true);
                },
                onDockScroll: (delta: number, atTop: boolean) => {
                  this.handleDockScroll(delta, atTop);
                },
              });
            }

            TabContent() {
              BotsTabView({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                bottomSpace: this.dockSpace(),
                onDockScroll: (delta: number, atTop: boolean) => {
                  this.handleDockScroll(delta, atTop);
                },
              });
            }

            TabContent() {
              ArtifactsTabView({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                bottomSpace: this.dockSpace(),
                onDockScroll: (delta: number, atTop: boolean) => {
                  this.handleDockScroll(delta, atTop);
                },
              });
            }

            TabContent() {
              UsageTabView({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                bottomSpace: this.dockSpace(),
                onDockScroll: (delta: number, atTop: boolean) => {
                  this.handleDockScroll(delta, atTop);
                },
              });
            }
          }
          .barHeight(0)
          .scrollable(false)
          .animationDuration(0)
          .onChange((index: number) => {
            this.currentTab = index;
          })
          .width('100%')
          .height('100%');

          // Rows fade out under the top bar instead of being cut off, as on iOS.
          Column()
            .width('100%')
            .height(18)
            .linearGradient({ angle: 180, colors: [[this.palette().app, 0], ['#00' + this.palette().app.substring(1), 1]] })
            .hitTestBehavior(HitTestMode.None);
        }
        .layoutWeight(1)
        .width('100%');
      }
      .width('100%')
      .height('100%');

      this.FloatingDock();
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette().app)
    .onAreaChange((_oldArea, newArea) => {
      if (typeof newArea.width === 'number') {
        this.shellWidth = newArea.width;
      }
    });
  }

  private hostMenu(): MenuElement[] {
    const items: MenuElement[] = [{
      value: (this.store.selectedHostId === null ? '✓ ' : '') + this.strings().allComputers,
      action: () => {
        this.store.selectedHostId = null;
      },
    }];
    this.store.hosts.forEach((host: HostSummary) => {
      items.push({
        value: (this.store.selectedHostId === host.id ? '✓ ' : '') + host.name,
        action: () => {
          this.store.selectedHostId = host.id;
        },
      });
    });
    return items;
  }

  private scopeLabel(): string {
    const id = this.store.selectedHostId;
    const host = id === null ? undefined : this.store.hosts.find((h: HostSummary) => h.id === id);
    return host === undefined ? this.strings().allComputers : host.name;
  }

  // Android PhoneUnifiedTopBar: avatar, computer scope capsule, Overview and Search round buttons.
  @Builder
  private TopBar() {
    Row({ space: 10 }) {
      Stack() {
        KettuIcon({ icon: 'user', iconSize: 19, tint: this.palette().ink2 });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(this.palette().subtle)
      .border({ width: 0.5, color: this.palette().line })
      .accessibilityText(this.strings().navAccount)
      .onClick(() => {
        this.openSettings();
      });

      Stack() {
        GlassSurface({ isDark: this.isDark(), pressScale: 0.96 }) {
          Row({ space: 7 }) {
            KettuIcon({ icon: 'layers', iconSize: 17, tint: this.palette().ink });
            Text(this.scopeLabel())
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette().ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 140 });
            KettuIcon({ icon: 'chevron-down', iconSize: 13, tint: this.palette().ink3 });
          }
          .height(40)
          .padding({ left: 12, right: 12 });
        }
      }
      .bindMenu(this.hostMenu());

      Blank();

      Stack() {
        GlassSurface({ isDark: this.isDark(), fill: true }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Stack() {
              KettuIcon({ icon: 'overview', iconSize: 19, tint: this.palette().ink });
            }
            .width(40)
            .height(40);
            if (this.store.needsYouTotal > 0) {
              Text(`${this.store.needsYouTotal}`)
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .textAlign(TextAlign.Center)
                .constraintSize({ minWidth: 15 })
                .height(15)
                .padding({ left: 3, right: 3 })
                .borderRadius(8)
                .backgroundColor(this.palette().attDot)
                .margin({ top: 3, right: 3 });
            }
          }
        }
      }
      .width(40)
      .height(40)
      .accessibilityText(this.strings().navOverview)
      .onClick(() => {
        this.overlayRoute = 'hosts';
      });

      Stack() {
        GlassSurface({ isDark: this.isDark(), fill: true }) {
          KettuIcon({ icon: 'search', iconSize: 19, tint: this.palette().ink });
        }
      }
      .width(40)
      .height(40)
      .accessibilityText(this.strings().navSearch)
      .onClick(() => {
        if (this.store.searchActive) {
          this.closeSearch();
        } else {
          this.store.searchActive = true;
        }
      });
    }
    .width('100%')
    .height(58)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.palette().app);
  }

  @Builder
  private SearchField() {
    Row({ space: 10 }) {
      Row({ space: 8 }) {
        KettuIcon({ icon: 'search', iconSize: 16, tint: this.palette().ink3 });
        TextInput({ placeholder: this.strings().searchPlaceholder, text: this.store.searchQuery })
          .layoutWeight(1)
          .height(38)
          .fontSize(15)
          .fontColor(this.palette().ink)
          .placeholderColor(this.palette().faint)
          .backgroundColor(Color.Transparent)
          .padding(0)
          .defaultFocus(true)
          .onChange((val: string) => {
            this.store.searchQuery = val;
          });
      }
      .layoutWeight(1)
      .padding({ left: 12, right: 12 })
      .borderRadius(12)
      .backgroundColor(this.palette().subtle);
      Text(this.strings().back === '返回' ? '取消' : 'Cancel')
        .fontSize(15)
        .fontColor(this.palette().control)
        .onClick(() => {
          this.closeSearch();
        });
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 8 })
    .backgroundColor(this.palette().app);
  }

  private dockPillWidth(): number {
    return Math.max(DOCK_HEIGHT, this.shellWidth - DOCK_SIDE * 2 - DOCK_GAP - DOCK_HEIGHT);
  }

  // Android PhoneFloatingBottomBar in glass: icon-only tab capsule plus a round compose button.
  // Scrolling down folds the capsule into a single circle showing the current tab.
  @Builder
  private FloatingDock() {
    Row() {
      Stack() {
        GlassSurface({ isDark: this.isDark(), pressScale: this.dockExpanded ? 0.98 : 0.9, fill: true }) {
          if (this.dockExpanded) {
            Row() {
              ForEach(this.dockTabs(), (tab: DockTab) => {
                this.DockItem(tab);
              }, (tab: DockTab) => `${tab.index}`);
            }
            .width('100%')
            .height('100%')
            .padding(5)
            .transition(TransitionEffect.OPACITY.animation({ duration: 180 }));
          } else {
            Stack() {
              KettuIcon({ icon: this.dockTabs()[this.currentTab].icon, iconSize: 24, tint: this.palette().ink });
            }
            .width('100%')
            .height('100%')
            .transition(TransitionEffect.OPACITY.animation({ duration: 180 }));
          }
        }
      }
      .width(this.dockExpanded ? this.dockPillWidth() : DOCK_HEIGHT)
      .height(DOCK_HEIGHT)
      .accessibilityText(this.dockTabs()[this.currentTab].label)
      .onClick(() => {
        if (!this.dockExpanded) {
          this.setDockExpanded(true);
        }
      });

      Blank();

      Stack() {
        GlassSurface({ isDark: this.isDark(), pressScale: 0.9, fill: true }) {
          KettuIcon({ icon: 'edit', iconSize: 24, tint: this.palette().ink });
        }
      }
      .width(DOCK_HEIGHT)
      .height(DOCK_HEIGHT)
      .accessibilityText(this.strings().newSession)
      .onClick(() => {
        if (this.store.hosts.length === 0 && !this.store.demoMode) {
          this.store.openPairingSheet();
        } else {
          this.getUIContext().getPromptAction().showToast({ message: this.strings().newSessionSoon });
        }
      });
    }
    .width('100%')
    .padding({ left: DOCK_SIDE, right: DOCK_SIDE })
    .margin({ bottom: (this.isPhoneShell() ? this.bottomInset : 0) + 12 })
    .hitTestBehavior(HitTestMode.Transparent);
  }

  @Builder
  private DockItem(tab: DockTab) {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        KettuIcon({
          icon: tab.icon,
          iconSize: 23,
          tint: this.currentTab === tab.index ? this.palette().ink : this.palette().ink3,
        });
        if ((tab.index === 0 && this.store.needsYouTotal > 0) ||
          (tab.index === 1 && this.store.bots.some((b: BotSummary) => b.status === 'needs_you'))) {
          Column()
            .width(8)
            .height(8)
            .borderRadius(8 / 2)
            .backgroundColor(this.palette().attDot)
            .offset({ x: 3, y: -2 });
        }
      }
    }
    .layoutWeight(1)
    .height('100%')
    .borderRadius(999)
    .backgroundColor(this.currentTab === tab.index ? (this.isDark() ? '#5C000000' : '#12000000') : Color.Transparent)
    .animation({ duration: 220, curve: Curve.EaseOut })
    .accessibilityText(tab.label)
    .onClick(() => {
      this.currentTab = tab.index;
      this.setDockExpanded(true);
    });
  }
}
