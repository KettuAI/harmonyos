// Root ArkUI entry page matching Kettu for iOS MainView:
// - Welcome gate before pairing / demo
// - 4-tab shell (Sessions, Bots, Artifacts, Usage) on phones
// - Split master-detail layout on tablets & unfolded foldables (>= 720vp)
// - Modal PairingSheet overlay and pushed Hosts / Settings / SessionDetail routes

import { ComponentContent, window } from '@kit.ArkUI';
import type { BotSummary, HostSummary } from '@kettu/kit';
import {
  BOTTOM_INSET_KEY,
  HOST_FOREGROUND_KEY,
  HOST_NETWORK_KEY,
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
import {
  DividerShowType, HdsBarStyle, HdsNavigation, HdsNavigationTitleMode, HdsTabs, HdsTabsController,
  SystemMaterialParams, TextStyleMode, hdsMaterial,
} from '@kit.UIDesignKit';
import { KettuIcon } from '../components/KettuIcon';
import { ArtifactsTabView } from './ArtifactsTabView';
import { BotsTabView } from './BotsTabView';
import { HomeSessionsTab } from './HomeSessionsTab';
import { HostsView } from './HostsView';
import { NewSessionPage } from './NewSessionPage';
import { OverviewPage } from './OverviewPage';
import { PairingSheet } from './PairingSheet';
import { SessionDetailPage } from './SessionDetailPage';
import { SettingsPage, YouSubPage } from './SettingsPage';
import { UsageTabView } from './UsageTabView';
import { WelcomeView } from './WelcomeView';

type OverlayRoute = 'none' | 'session' | 'hosts' | 'settings' | 'create' | 'overview';

interface DockTab {
  index: number;
  icon: string;
  label: string;
}

interface HostMenuOptions {
  items: MenuElement[];
}

@Builder
function HostMenu(options: HostMenuOptions) {
  Menu() {
    ForEach(options.items, (item: MenuElement) => {
      MenuItem({ content: item.value })
        .onClick(() => item.action());
    });
  }
}

// Floating dock geometry (Android PhoneFloatingBottomBar: capsule + round compose button).
const DOCK_HEIGHT: number = 56;
const GLASS_MATERIAL: SystemMaterialParams = {
  materialType: hdsMaterial.MaterialType.IMMERSIVE,
  materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE,
};

@Entry
@Component
struct Index {
  @StorageLink(SYSTEM_DARK_MODE_KEY) @Watch('syncStatusBar') systemDark: boolean = false;
  @StorageLink(SYSTEM_LANGUAGE_KEY) systemLanguage: string = 'zh-Hans';
  @StorageLink(TOP_INSET_KEY) topInset: number = 0;
  @StorageLink(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @StorageLink(HOST_FOREGROUND_KEY) @Watch('syncHostForeground') hostForeground: boolean = true;
  @StorageLink(HOST_NETWORK_KEY) @Watch('syncHostNetwork') hostNetwork: string = '';
  @StorageLink(PENDING_PAIRING_LINK_KEY) @Watch('consumePairingLink') pendingPairingLink: string = '';
  @State @Watch('syncStatusBar') store: AppStore = new AppStore();
  @State currentTab: number = 0;
  @State overlayRoute: OverlayRoute = 'none';
  // Session detail reached from the Overview returns there instead of the home shell.
  @State returnToOverview: boolean = false;
  @State viewportWidth: number = 390;
  private tabsController: HdsTabsController = new HdsTabsController();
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
    if (this.overlayRoute === 'session' && this.returnToOverview) {
      this.returnToOverview = false;
      this.store.closeSession();
      this.overlayRoute = 'overview';
      return true;
    }
    if (this.overlayRoute !== 'none') {
      if (this.overlayRoute === 'session') {
        this.store.closeSession();
      }
      this.overlayRoute = 'none';
      return true;
    }
    return false;
  }

  private setDockExpanded(expanded: boolean): void {
    if (this.dockExpanded === expanded) {
      return;
    }
    this.tabsController.applyMiniBarStyle(expanded ? HdsBarStyle.COLLAPSE : HdsBarStyle.EXPAND);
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
    this.syncHostForeground();
    this.syncHostNetwork();
    this.store.restoreHosts();
    this.consumePairingLink();
  }

  aboutToDisappear(): void {
    this.store.closeConnections();
  }

  syncHostForeground(): void {
    this.store.setForeground(this.hostForeground);
  }

  syncHostNetwork(): void {
    this.store.networkChanged(this.hostNetwork.endsWith(':cellular'));
  }

  consumePairingLink(): void {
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
      } else if (this.overlayRoute === 'create') {
        NewSessionPage({
          store: this.store, palette: this.palette(), strings: this.strings(),
          isDark: this.isDark(), topInset: this.topInset,
          onBack: () => { this.overlayRoute = 'none'; },
          onCreated: (id: string) => {
            this.store.openSession(id);
            this.overlayRoute = this.isSplitLayout() ? 'none' : 'session';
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
      } else if (this.overlayRoute === 'overview') {
        OverviewPage({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          onBack: () => {
            this.overlayRoute = 'none';
          },
          onOpenSession: (sessionId: string) => {
            void this.store.openSession(sessionId);
            if (this.isSplitLayout()) {
              this.overlayRoute = 'none';
            } else {
              this.returnToOverview = true;
              this.overlayRoute = 'session';
            }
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
            this.store.closeSession();
            if (this.returnToOverview) {
              this.returnToOverview = false;
              this.overlayRoute = 'overview';
            } else {
              this.overlayRoute = 'none';
            }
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
    WithTheme({ colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
      Column() {
        this.TopBar();
        if (this.store.searchActive) {
          this.SearchField();
        }
        Stack({ alignContent: Alignment.Top }) {
          HdsTabs({ barPosition: BarPosition.End, index: this.currentTab, controller: this.tabsController }) {
            TabContent() {
              HomeSessionsTab({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                isDark: this.isDark(),
                bottomSpace: this.dockSpace(),
                onSelectSession: (sessionId: string) => {
                  this.store.openSession(sessionId);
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
            .tabBar(this.DockItem(this.dockTabs()[0]))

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
            .tabBar(this.DockItem(this.dockTabs()[1]))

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
            .tabBar(this.DockItem(this.dockTabs()[2]))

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
            .tabBar(this.DockItem(this.dockTabs()[3]))
          }
          .barOverlap(true)
          .barHeight(DOCK_HEIGHT)
          .barFloatingStyle({
            barBottomMargin: (this.isPhoneShell() ? this.bottomInset : 0) + 12,
            gradientMask: { maskColor: this.palette().app },
            systemMaterialEffect: GLASS_MATERIAL,
            miniBar: {
              miniBarBuilder: () => this.ComposeButton(),
              miniBarWidth: { smallWidth: DOCK_HEIGHT, mediumWidth: DOCK_HEIGHT, largeWidth: DOCK_HEIGHT },
              onBarStyleChange: (_miniStyle: HdsBarStyle, tabStyle: HdsBarStyle) => {
                this.dockExpanded = tabStyle === HdsBarStyle.EXPAND;
              },
            },
          })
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
      .height('100%')
      .backgroundColor(this.palette().app);
    }
  }

  private openHostMenu(): void {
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
    const context = this.getUIContext();
    const menu = new ComponentContent(context, wrapBuilder(HostMenu), { items } as HostMenuOptions);
    context.getPromptAction().openMenu(menu, { id: 'hostScope' }, {
      onDisappear: () => menu.dispose(),
    }).catch((error: Error) => {
      menu.dispose();
      console.error('Failed to open the computer menu', error.message);
    });
  }

  private scopeLabel(): string {
    const id = this.store.selectedHostId;
    const host = id === null ? undefined : this.store.hosts.find((h: HostSummary) => h.id === id);
    return host === undefined ? this.strings().allComputers : host.name;
  }

  // Android PhoneUnifiedTopBar: avatar, computer scope capsule, Overview and Search round buttons.
  @Builder
  private TopBar() {
    HdsNavigation() {}
      .height(56)
      .width('100%')
      .mode(NavigationMode.Stack)
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(false)
      .withTheme({ enableThemeColorMode: true })
      .titleBar({
        avoidLayoutSafeArea: false,
        enableComponentSafeArea: false,
        content: {
          backIcon: {
            icon: $r('sys.symbol.person'),
            label: this.strings().navAccount,
            action: () => this.openSettings(),
          },
          subIcon: {
            content: {
              label: this.scopeLabel(),
              type: TextStyleMode.NORMAL,
              componentId: 'hostScope',
              action: () => this.openHostMenu(),
            },
          },
          menu: {
            value: [{
              content: {
                icon: $r('sys.symbol.square_grid_2x2'),
                label: this.strings().navOverview,
                action: () => { this.overlayRoute = 'overview'; },
              },
              badge: this.store.needsYouTotal > 0 ? { count: this.store.needsYouTotal } : undefined,
            }, {
              content: {
                icon: $r('sys.symbol.magnifyingglass'),
                label: this.strings().navSearch,
                action: () => {
                  if (this.store.searchActive) {
                    this.closeSearch();
                  } else {
                    this.store.searchActive = true;
                  }
                },
              },
            }],
          },
          divider: { showType: DividerShowType.OFF },
        },
        style: {
          systemMaterialEffect: GLASS_MATERIAL,
          originalStyle: { contentStyle: { subIconStyle: { textColor: this.palette().ink } } },
        },
      });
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

  @Builder
  private ComposeButton() {
    Stack() {
      KettuIcon({ icon: 'edit', iconSize: 24, tint: this.palette().ink });
    }
    .width('100%')
    .height('100%')
    .accessibilityText(this.strings().newSession)
    .onClick(() => {
      if (this.store.hosts.length === 0 && !this.store.demoMode) {
        this.store.openPairingSheet();
      } else if (this.store.demoMode) {
        this.getUIContext().getPromptAction().showToast({ message: this.strings().demoCreate });
      } else {
        this.overlayRoute = 'create';
      }
    });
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
    .width('100%')
    .height('100%')
    .accessibilityText(tab.label);
  }
}
