// Root ArkUI entry page matching Kettu for iOS MainView:
// - Welcome gate before pairing
// - 4-tab shell (Sessions, Artifacts, Routines, Usage) on phones, matching iOS TabsMain
// - Bots pushed from Home's Bots row or You settings
// - Split master-detail layout on tablets & unfolded foldables (>= 720vp)
// - Modal PairingSheet overlay and pushed Hosts / Settings / SessionDetail / RoutineDetail routes

import { ComponentContent, KeyboardAvoidMode, window } from '@kit.ArkUI';
import { AccountViewState, initialAccountState } from '@kettu/kit';
import type { HostSummary, PendingPairingCard, RoutineRunRef } from '@kettu/kit';
import { ACCOUNT_STATE_KEY } from '../state/AccountState';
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
import { deviceCache } from '../state/DeviceCacheStore';
import { MONO_FONT_FAMILY, SERIF_FONT_FAMILY } from '../theme/Typography';
import { resolvePalette, ThemePalette } from '../theme/Palette';
import { KettuStrings, stringsFor } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import { routineStrings } from '../theme/RoutineStrings';
import {
  DividerShowType, HdsBarStyle, HdsNavigation, HdsNavigationTitleMode, HdsTabs, HdsTabsController,
  TextStyleMode,
} from '@kit.UIDesignKit';
import { GLASS_MATERIAL, PageTitleBar } from '../components/PageTitleBar';
import { BOT_AVATAR_ACTIVE_TAB_KEY } from '../components/BotAvatarView';
import { KettuIcon } from '../components/KettuIcon';
import { AppLockOverlay } from '../components/AppLockOverlay';
import { LaunchSplash } from '../components/LaunchSplash';
import { PairingRequestSheet } from '../components/PairingRequestSheet';
import { emptySecuritySnapshot, SECURITY_LOCK_STATE_KEY, SecurityLockSnapshot } from '../state/SecurityLockStore';
import { ArtifactsTabView } from './ArtifactsTabView';
import { BotChatPage } from './BotChatPage';
import { BotsTabView } from './BotsTabView';
import { HomeSessionsTab } from './HomeSessionsTab';
import { HostsView } from './HostsView';
import { NewRoutinePage } from './NewRoutinePage';
import { NewSessionPage } from './NewSessionPage';
import { OverviewPage } from './OverviewPage';
import { PairingSheet } from './PairingSheet';
import { ProjectSessionsPage } from './ProjectSessionsPage';
import { RoutineDetailPage } from './RoutineDetailPage';
import { RoutinesTabView } from './RoutinesTabView';
import { SessionDetailPage } from './SessionDetailPage';
import { SettingsPage, YouSubPage } from './SettingsPage';
import { UsageTabView } from './UsageTabView';
import { GlobalSearchPage } from './GlobalSearchPage';
import { MarketplacePage } from './MarketplacePage';
import { WelcomeView } from './WelcomeView';

type OverlayRoute =
  | 'none'
  | 'project'
  | 'session'
  | 'bot'
  | 'bots'
  | 'routines'
  | 'routine'
  | 'newRoutine'
  | 'usage'
  | 'hosts'
  | 'settings'
  | 'create'
  | 'overview'
  | 'search'
  | 'market';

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

@Entry
@Component
struct Index {
  @StorageLink(ACCOUNT_STATE_KEY) @Watch('syncHostAccount') account: AccountViewState = initialAccountState();
  @StorageLink(SYSTEM_DARK_MODE_KEY) @Watch('syncStatusBar') systemDark: boolean = false;
  @StorageLink(SYSTEM_LANGUAGE_KEY) systemLanguage: string = 'zh-Hans';
  @StorageLink(TOP_INSET_KEY) topInset: number = 0;
  @StorageLink(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @StorageLink(HOST_FOREGROUND_KEY) @Watch('syncHostForeground') hostForeground: boolean = true;
  @StorageLink(HOST_NETWORK_KEY) @Watch('syncHostNetwork') hostNetwork: string = '';
  @StorageLink(PENDING_PAIRING_LINK_KEY) @Watch('consumePairingLink') pendingPairingLink: string = '';
  @StorageLink(SECURITY_LOCK_STATE_KEY) @Watch('onSecurityChange') security: SecurityLockSnapshot = emptySecuritySnapshot();
  @State @Watch('syncStatusBar') store: AppStore = new AppStore();
  // Animated launch splash covering the live app beneath until it flies out.
  @State @Watch('syncActiveMainTab') splashActive: boolean = true;
  // Defer heavy MainTabs hydration by one beat so LaunchSplash presents frame 0 immediately
  // without stalling behind a 700-row initial list build.
  @State shellReady: boolean = false;
  @State @Watch('syncActiveMainTab') currentTab: number = 0;
  @State usageRefresh: number = 0;
  @State usageBusy: boolean = false;
  @State pushedUsageRefresh: number = 0;
  @State pushedUsageBusy: boolean = false;
  @State overlayRoute: OverlayRoute = 'none';
  @State searchEntryId: string = '';
  @State marketHost: string = '';
  @State marketReturnRoute: 'settings' | 'search' = 'search';
  @State marketSubDepth: number = 0;
  @State marketBackSignal: number = 0;
  // Session detail reached from the Overview, a Project page, a Bot, or a Routine returns there instead of the home shell.
  @State returnToOverview: boolean = false;
  @State returnToBot: boolean = false;
  @State returnToBotsList: boolean = false;
  @State returnToProject: boolean = false;
  @State returnToRoutine: boolean = false;
  @State returnToSettings: boolean = false;
  @State returnToRoutinesOverlay: boolean = false;
  // Active project page target (used as full-screen route on phone, sidebar drill-in on split layout).
  @State activeProjectHostId: string = '';
  @State activeProjectPath: string = '';
  @State activeProjectIsNone: boolean = false;
  // Optional preselected host/project target when opening NewSessionPage from a project page.
  @State createHostId: string = '';
  @State createProjectPath: string = '';
  @State createNoProject: boolean = false;
  // Parent session history when drilling into sub-agents or child sub-sessions from a conversation.
  @State sessionStack: string[] = [];
  @State activeBotHostId: string = '';
  @State activeBotId: string = '';
  @State botCreateTrigger: number = 0;
  @State activeRoutineHostId: string = '';
  @State activeRoutineId: string = '';
  @State newRoutineExampleId: string = '';
  @State activeRoutineRun: RoutineRunRef | undefined = undefined;
  @State viewportWidth: number = 390;
  private tabsController: HdsTabsController = new HdsTabsController();
  @State settingsSubPage: YouSubPage = 'none';
  @State hostsRemoteAccessHostId: string = '';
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
    if (this.security.locked) {
      return false;
    }
    if (this.store.frontPairingRequest !== null && !this.store.pairingRequestDismissed) {
      this.store.dismissPairingRequestSheet();
      return true;
    }
    if (this.store.pairing.active) {
      this.store.closePairingSheet();
      return true;
    }
    if (this.store.showsOnboarding && this.store.onboardingStep === 'pair') {
      this.store.onboardingStep = 'welcome';
      return true;
    }
    if (this.overlayRoute === 'hosts' && this.hostsRemoteAccessHostId.length > 0) {
      this.hostsRemoteAccessHostId = '';
      return true;
    }
    if (this.overlayRoute === 'settings' && this.settingsSubPage !== 'none') {
      this.settingsSubPage = 'none';
      return true;
    }
    if (this.overlayRoute === 'market') {
      if (this.marketSubDepth > 0) {
        this.marketBackSignal++;
      } else {
        this.overlayRoute = this.marketReturnRoute;
      }
      return true;
    }
    if ((this.overlayRoute === 'session' || (this.isSplitLayout() && this.overlayRoute === 'none')) &&
      this.popChildSession()) {
      return true;
    }
    if (this.overlayRoute === 'session' && this.returnToOverview) {
      this.returnToOverview = false;
      this.sessionStack = [];
      this.store.closeSession();
      this.overlayRoute = 'overview';
      return true;
    }
    if (this.overlayRoute === 'session' && this.returnToBot) {
      this.returnToBot = false;
      this.activeRoutineRun = undefined;
      this.sessionStack = [];
      this.store.closeSession();
      this.overlayRoute = 'bot';
      return true;
    }
    if (this.overlayRoute === 'session' && this.returnToProject) {
      this.returnToProject = false;
      this.activeRoutineRun = undefined;
      this.sessionStack = [];
      this.store.closeSession();
      this.overlayRoute = 'project';
      return true;
    }
    if (this.overlayRoute === 'session' && this.returnToRoutine && this.activeRoutineId.length > 0) {
      this.returnToRoutine = false;
      this.activeRoutineRun = undefined;
      this.sessionStack = [];
      this.store.closeSession();
      this.overlayRoute = 'routine';
      return true;
    }
    if (this.overlayRoute === 'session' && this.returnToRoutinesOverlay) {
      this.returnToRoutinesOverlay = false;
      this.activeRoutineRun = undefined;
      this.sessionStack = [];
      this.store.closeSession();
      this.overlayRoute = 'routines';
      return true;
    }
    if (this.overlayRoute === 'create' && this.returnToProject) {
      this.returnToProject = false;
      this.clearCreateTarget();
      this.overlayRoute = this.isSplitLayout() ? 'none' : 'project';
      return true;
    }
    if (this.overlayRoute === 'project') {
      this.closeProject();
      return true;
    }
    if (this.overlayRoute === 'bot' && this.returnToBotsList) {
      this.returnToBotsList = false;
      this.sessionStack = [];
      this.store.closeSession();
      this.activeBotHostId = '';
      this.activeBotId = '';
      this.overlayRoute = 'bots';
      return true;
    }
    if ((this.overlayRoute === 'routine' || this.overlayRoute === 'newRoutine') && this.returnToRoutinesOverlay) {
      this.returnToRoutinesOverlay = false;
      this.activeRoutineHostId = '';
      this.activeRoutineId = '';
      this.newRoutineExampleId = '';
      this.overlayRoute = 'routines';
      return true;
    }
    if ((this.overlayRoute === 'bots' || this.overlayRoute === 'routines' ||
      this.overlayRoute === 'usage' || this.overlayRoute === 'hosts') && this.returnToSettings) {
      this.returnToSettings = false;
      this.hostsRemoteAccessHostId = '';
      this.overlayRoute = 'settings';
      return true;
    }
    if (this.isSplitLayout() && this.overlayRoute === 'none' && this.activeProjectHostId.length > 0) {
      this.closeProject();
      return true;
    }
    if (this.overlayRoute !== 'none') {
      if (this.overlayRoute === 'session') {
        this.sessionStack = [];
        this.activeRoutineRun = undefined;
        this.store.closeSession();
      } else if (this.overlayRoute === 'bot') {
        this.sessionStack = [];
        this.store.closeSession();
        this.activeBotHostId = '';
        this.activeBotId = '';
      } else if (this.overlayRoute === 'routine') {
        this.activeRoutineHostId = '';
        this.activeRoutineId = '';
      } else if (this.overlayRoute === 'newRoutine') {
        this.newRoutineExampleId = '';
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

  private openSettings(): void {
    this.settingsSubPage = 'none';
    this.returnToSettings = false;
    this.returnToRoutinesOverlay = false;
    this.overlayRoute = 'settings';
  }

  private openBot(hostId: string, botId: string): void {
    this.searchEntryId = '';
    this.returnToOverview = false;
    this.returnToBot = false;
    this.sessionStack = [];
    this.activeBotHostId = hostId;
    this.activeBotId = botId;
    const bot = this.store.botById(hostId, botId);
    if (bot !== undefined && bot.mainSessionId !== undefined && bot.mainSessionId.length > 0) {
      void this.store.openSession(`${hostId}/${bot.mainSessionId}`);
    } else {
      this.store.closeSession();
    }
    if (!this.isSplitLayout()) {
      this.overlayRoute = 'bot';
    }
  }

  private openSessionFromBot(fullSessionId: string): void {
    this.searchEntryId = '';
    this.sessionStack = [];
    void this.store.openSession(fullSessionId);
    if (this.isSplitLayout()) {
      this.returnToBot = true;
      this.overlayRoute = 'none';
    } else {
      this.returnToBot = true;
      this.overlayRoute = 'session';
    }
  }

  private clearCreateTarget(): void {
    this.createHostId = '';
    this.createProjectPath = '';
    this.createNoProject = false;
  }

  private openProject(hostId: string, projectPath: string | null): void {
    this.activeProjectHostId = hostId;
    this.activeProjectPath = projectPath ?? '';
    this.activeProjectIsNone = projectPath === null;
    this.returnToProject = false;
    if (!this.isSplitLayout()) {
      this.overlayRoute = 'project';
    }
  }

  private closeProject(): void {
    this.activeProjectHostId = '';
    this.activeProjectPath = '';
    this.activeProjectIsNone = false;
    this.returnToProject = false;
    if (this.overlayRoute === 'project') {
      this.overlayRoute = 'none';
    }
  }

  private openSessionFromProject(sessionId: string): void {
    this.searchEntryId = '';
    this.activeBotHostId = '';
    this.activeBotId = '';
    this.returnToBot = false;
    this.returnToOverview = false;
    this.sessionStack = [];
    void this.store.openSession(sessionId);
    if (!this.isSplitLayout()) {
      this.returnToProject = true;
      this.overlayRoute = 'session';
    }
  }

  private openNewSessionForProject(hostId: string, projectPath: string | null, fromProjectPage: boolean): void {
    this.createHostId = hostId;
    this.createProjectPath = projectPath ?? '';
    this.createNoProject = projectPath === null;
    this.returnToProject = fromProjectPage;
    this.overlayRoute = 'create';
  }

  private openStandaloneSession(sessionId: string): void {
    this.searchEntryId = '';
    this.activeBotHostId = '';
    this.activeBotId = '';
    this.returnToBot = false;
    this.returnToProject = false;
    this.returnToRoutine = false;
    this.activeRoutineRun = undefined;
    this.sessionStack = [];
    void this.store.openSession(sessionId);
    if (!this.isSplitLayout()) {
      this.overlayRoute = 'session';
    }
  }

  private openRoutine(hostId: string, routineId: string): void {
    this.activeRoutineHostId = hostId;
    this.activeRoutineId = routineId;
    this.newRoutineExampleId = '';
    this.overlayRoute = 'routine';
  }

  private openNewRoutine(exampleId: string): void {
    this.newRoutineExampleId = exampleId;
    this.overlayRoute = 'newRoutine';
  }

  private openRoutineRun(ref: RoutineRunRef, fromDetail: boolean): void {
    this.searchEntryId = '';
    this.activeBotHostId = '';
    this.activeBotId = '';
    this.returnToBot = false;
    this.returnToOverview = false;
    this.returnToRoutine = fromDetail;
    this.activeRoutineRun = ref;
    this.sessionStack = [];
    void this.store.openSession(`${ref.hostId}/${ref.sessionId}`);
    if (!this.isSplitLayout()) {
      this.overlayRoute = 'session';
    }
  }

  private pushChildSession(fullSessionId: string): void {
    if (fullSessionId.length === 0) return;
    this.searchEntryId = '';
    const current = this.store.activeSessionId;
    if (current !== null && current.length > 0 && current !== fullSessionId) {
      this.sessionStack = this.sessionStack.concat([current]);
    }
    void this.store.openSession(fullSessionId);
    if (!this.isSplitLayout()) {
      this.overlayRoute = 'session';
    }
  }

  private popChildSession(): boolean {
    if (this.sessionStack.length === 0) return false;
    const parentId = this.sessionStack[this.sessionStack.length - 1];
    this.sessionStack = this.sessionStack.slice(0, this.sessionStack.length - 1);
    this.searchEntryId = '';
    void this.store.openSession(parentId);
    return true;
  }

  private hasConnectedHost(): boolean {
    return this.store.hosts.some((h: HostSummary) => this.store.isHostConnected(h.id));
  }

  private routinesEmptyForScope(allHosts: boolean = false): boolean {
    const _rev = this.store.routinesRevision;
    void _rev;
    const only = allHosts ? null : this.store.selectedHostId;
    const hosts = only !== null
      ? this.store.hosts.filter((h: HostSummary): boolean => h.id === only)
      : this.store.hosts;
    const connected = hosts.filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
    if (connected.length === 0) return false;
    for (let i = 0; i < connected.length; i++) {
      const list = this.store.routinesForHost(connected[i].id);
      if (list === undefined || list.length > 0) return false;
    }
    for (let i = 0; i < hosts.length; i++) {
      const list = this.store.routinesForHost(hosts[i].id);
      if (list !== undefined && list.length > 0) return false;
    }
    return true;
  }

  private dockTabs(): DockTab[] {
    return [
      { index: 0, icon: 'sessions', label: this.strings().tabSessions },
      { index: 1, icon: 'artifacts', label: this.strings().tabArtifacts },
      { index: 2, icon: 'routines', label: this.strings().tabRoutines },
      { index: 3, icon: 'usage', label: this.strings().tabUsage },
    ];
  }

  // Room the tab pages keep clear below their last row for the floating dock.
  private dockSpace(): number {
    return DOCK_HEIGHT + (this.isPhoneShell() ? this.bottomInset : 0) + 28;
  }

  aboutToAppear(): void {
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    const font = this.getUIContext().getFont();
    font.registerFont({ familyName: SERIF_FONT_FAMILY, familySrc: $rawfile('fonts/source_serif_4.ttf') });
    font.registerFont({ familyName: MONO_FONT_FAMILY, familySrc: $rawfile('fonts/jetbrains_mono.ttf') });
    this.store.deviceCache = deviceCache() ?? null;
    this.store.loadAppearance();
    this.syncStatusBar();
    this.syncHostForeground();
    this.syncActiveMainTab();
    this.syncHostNetwork();
    this.syncHostAccount();
    this.store.restoreHosts();
    this.consumePairingLink();
    setTimeout(() => {
      this.shellReady = true;
    }, 80);
  }

  aboutToDisappear(): void {
    this.store.closeConnections();
  }

  syncHostForeground(): void {
    this.store.setForeground(this.hostForeground);
  }

  syncActiveMainTab(): void {
    const active = (!this.splashActive && !this.security.locked) ? this.currentTab : -1;
    AppStorage.setOrCreate<number>(BOT_AVATAR_ACTIVE_TAB_KEY, active);
  }

  syncHostNetwork(): void {
    this.store.networkChanged(this.hostNetwork.endsWith(':cellular'));
  }

  syncHostAccount(): void {
    this.store.accountChanged();
  }

  onSecurityChange(): void {
    this.syncActiveMainTab();
    if (!this.security.locked) {
      this.consumePairingLink();
    }
  }

  consumePairingLink(): void {
    if (this.security.locked) {
      return;
    }
    if (this.pendingPairingLink.length > 0) {
      const link = this.pendingPairingLink;
      this.pendingPairingLink = '';
      this.store.openPairingSheet();
      void this.store.submitPairingLink(link);
    }
  }

  build() {
    // Outer edge-to-edge layer: the launch splash must ignore the content insets.
    Stack({ alignContent: Alignment.Center }) {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.store.showsOnboarding) {
        WelcomeView({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          topInset: this.topInset,
          bottomInset: this.bottomInset,
        });
      } else if (!this.shellReady) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.palette().app);
      } else if (this.overlayRoute === 'search') {
        GlobalSearchPage({
          store: this.store, palette: this.palette(), strings: this.strings(), dark: this.isDark(),
          onCancel: () => { this.overlayRoute = 'none'; },
          onSession: (id: string, entryId: string) => {
            this.searchEntryId = entryId;
            this.activeBotHostId = '';
            this.activeBotId = '';
            this.returnToBot = false;
            this.sessionStack = [];
            void this.store.openSession(id);
            this.overlayRoute = this.isSplitLayout() ? 'none' : 'session';
          },
          onCreate: () => {
            this.clearCreateTarget();
            this.returnToProject = false;
            if (this.store.hosts.length > 0) this.overlayRoute = 'create';
            else { this.overlayRoute = 'none'; this.store.openPairingSheet(); }
          },
          onMarket: (hostId: string) => {
            this.marketHost = hostId;
            this.marketReturnRoute = 'search';
            this.marketSubDepth = 0;
            this.overlayRoute = 'market';
          },
          onSettings: (sub: YouSubPage) => { this.settingsSubPage = sub; this.overlayRoute = 'settings'; },
          onRoutine: (hostId: string, routineId: string) => { this.openRoutine(hostId, routineId); },
        });
      } else if (this.overlayRoute === 'market') {
        MarketplacePage({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          initialHostId: this.marketHost,
          subDepth: $marketSubDepth,
          backSignal: this.marketBackSignal,
          onBack: () => {
            this.marketSubDepth = 0;
            this.overlayRoute = this.marketReturnRoute;
          },
        });
      } else if (this.overlayRoute === 'create') {
        NewSessionPage({
          hosts: this.store.hosts, store: this.store, palette: this.palette(), strings: this.strings(),
          isDark: this.isDark(), topInset: this.topInset,
          initialHostId: this.createHostId,
          initialProjectPath: this.createProjectPath,
          initialNoProject: this.createNoProject,
          onBack: () => {
            const backToProject = this.returnToProject;
            this.returnToProject = false;
            this.clearCreateTarget();
            this.overlayRoute = (backToProject && !this.isSplitLayout()) ? 'project' : 'none';
          },
          onCreated: (id: string) => {
            this.searchEntryId = '';
            this.activeBotHostId = '';
            this.activeBotId = '';
            this.returnToBot = false;
            this.sessionStack = [];
            this.clearCreateTarget();
            this.store.openSession(id);
            this.overlayRoute = this.isSplitLayout() ? 'none' : 'session';
          },
        });
      } else if (!this.isSplitLayout() && this.overlayRoute === 'project' && this.activeProjectHostId.length > 0) {
        ProjectSessionsPage({
          store: this.store,
          hostId: this.activeProjectHostId,
          initialProjectPath: this.activeProjectPath,
          initialNoProject: this.activeProjectIsNone,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          onBack: () => {
            this.closeProject();
          },
          onSelectSession: (sessionId: string) => {
            this.openSessionFromProject(sessionId);
          },
          onNewSession: (hostId: string, projectPath: string | null) => {
            this.openNewSessionForProject(hostId, projectPath, true);
          },
        });
      } else if (this.overlayRoute === 'hosts') {
        HostsView({
          isDark: this.isDark(),
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          remoteAccessHostId: $hostsRemoteAccessHostId,
          onBack: () => {
            this.hostsRemoteAccessHostId = '';
            if (this.returnToSettings) {
              this.returnToSettings = false;
              this.overlayRoute = 'settings';
            } else {
              this.overlayRoute = 'none';
            }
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
            this.searchEntryId = '';
            this.activeBotHostId = '';
            this.activeBotId = '';
            this.returnToBot = false;
            this.sessionStack = [];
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
          isDark: this.isDark(),
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          subPage: $settingsSubPage,
          onBack: () => {
            this.overlayRoute = 'none';
          },
          onOpenHosts: () => {
            this.returnToSettings = true;
            this.hostsRemoteAccessHostId = '';
            this.overlayRoute = 'hosts';
          },
          onOpenBots: () => {
            this.returnToSettings = true;
            this.returnToBotsList = false;
            this.overlayRoute = 'bots';
          },
          onOpenMarketplace: (hostId: string) => {
            this.marketHost = hostId;
            this.marketReturnRoute = 'settings';
            this.marketSubDepth = 0;
            this.overlayRoute = 'market';
          },
          onOpenRoutines: () => {
            this.returnToSettings = true;
            this.returnToRoutinesOverlay = false;
            this.overlayRoute = 'routines';
          },
          onOpenUsage: () => {
            this.returnToSettings = true;
            this.overlayRoute = 'usage';
          },
          onAddComputer: () => {
            this.store.openPairingSheet();
          },
        });
      } else if (this.overlayRoute === 'bots') {
        Column() {
          PageTitleBar({
            title: this.strings().tabBots,
            backLabel: this.strings().back,
            palette: this.palette(),
            isDark: this.isDark(),
            textStep: this.store.textSizeIndex,
            menu: this.hasConnectedHost() ? {
              value: [{
                content: {
                  icon: $r('sys.symbol.plus'),
                  label: botStrings(this.strings().language).newBot,
                  isEnabled: this.hasConnectedHost(),
                  action: () => {
                    if (this.hasConnectedHost()) this.botCreateTrigger++;
                  },
                },
              }],
            } : undefined,
            onBack: () => {
              if (this.returnToSettings) {
                this.returnToSettings = false;
                this.overlayRoute = 'settings';
              } else {
                this.overlayRoute = 'none';
              }
            },
          });
          BotsTabView({
            store: this.store,
            palette: this.palette(),
            strings: this.strings(),
            isDark: this.isDark(),
            bottomSpace: 28,
            allHosts: this.returnToSettings,
            createTrigger: this.botCreateTrigger,
            onOpenBot: (hostId: string, botId: string) => {
              this.returnToBotsList = true;
              this.openBot(hostId, botId);
            },
            onOpenSession: (fullSessionId: string) => {
              this.openStandaloneSession(fullSessionId);
            },
          })
            .layoutWeight(1)
            .width('100%');
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette().app);
      } else if (this.overlayRoute === 'routines') {
        Column() {
          PageTitleBar({
            title: this.strings().tabRoutines,
            backLabel: this.strings().back,
            palette: this.palette(),
            isDark: this.isDark(),
            textStep: this.store.textSizeIndex,
            menu: (!this.routinesEmptyForScope(true) && this.hasConnectedHost()) ? {
              value: [{
                content: {
                  icon: $r('sys.symbol.plus'),
                  label: routineStrings(this.strings().language).newRoutine,
                  isEnabled: true,
                  action: () => {
                    this.returnToRoutinesOverlay = true;
                    this.openNewRoutine('');
                  },
                },
              }],
            } : undefined,
            onBack: () => {
              if (this.returnToSettings) {
                this.returnToSettings = false;
                this.overlayRoute = 'settings';
              } else {
                this.overlayRoute = 'none';
              }
            },
          });
          RoutinesTabView({
            store: this.store,
            palette: this.palette(),
            strings: this.strings(),
            isDark: this.isDark(),
            bottomSpace: 28,
            allHosts: true,
            onOpenRoutine: (hostId: string, routineId: string) => {
              this.returnToRoutinesOverlay = true;
              this.openRoutine(hostId, routineId);
            },
            onNewRoutine: (exampleId: string) => {
              this.returnToRoutinesOverlay = true;
              this.openNewRoutine(exampleId);
            },
            onOpenRun: (ref: RoutineRunRef) => {
              this.returnToRoutinesOverlay = true;
              this.openRoutineRun(ref, false);
            },
          })
            .layoutWeight(1)
            .width('100%');
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette().app);
      } else if (this.overlayRoute === 'usage') {
        Column() {
          PageTitleBar({
            title: this.strings().tabUsage,
            backLabel: this.strings().back,
            palette: this.palette(),
            isDark: this.isDark(),
            textStep: this.store.textSizeIndex,
            menu: {
              value: [{
                content: {
                  icon: $r('sys.symbol.arrow_clockwise'),
                  label: this.strings().language === 'zh-CN' ? '刷新用量' : 'Refresh usage',
                  isEnabled: !this.pushedUsageRefreshing(),
                  action: () => {
                    if (!this.pushedUsageRefreshing()) this.pushedUsageRefresh++;
                  },
                },
              }],
            },
            onBack: () => {
              if (this.returnToSettings) {
                this.returnToSettings = false;
                this.overlayRoute = 'settings';
              } else {
                this.overlayRoute = 'none';
              }
            },
          });
          UsageTabView({
            store: this.store,
            palette: this.palette(),
            strings: this.strings(),
            bottomSpace: 28,
            allHosts: true,
            refreshRequest: this.pushedUsageRefresh,
            onBusy: (busy: boolean) => {
              this.pushedUsageBusy = busy;
            },
          })
            .layoutWeight(1)
            .width('100%');
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette().app);
      } else if (this.overlayRoute === 'routine' && this.activeRoutineId.length > 0) {
        RoutineDetailPage({
          store: this.store,
          hostId: this.activeRoutineHostId,
          routineId: this.activeRoutineId,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          onBack: () => {
            this.activeRoutineHostId = '';
            this.activeRoutineId = '';
            if (this.returnToRoutinesOverlay) {
              this.returnToRoutinesOverlay = false;
              this.overlayRoute = 'routines';
            } else {
              this.overlayRoute = 'none';
            }
          },
          onOpenRun: (ref: RoutineRunRef) => {
            this.openRoutineRun(ref, true);
          },
        });
      } else if (this.overlayRoute === 'newRoutine') {
        NewRoutinePage({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          exampleId: this.newRoutineExampleId,
          initialHostId: this.returnToRoutinesOverlay ? '' : (this.store.selectedHostId ?? ''),
          onBack: () => {
            this.newRoutineExampleId = '';
            if (this.returnToRoutinesOverlay) {
              this.returnToRoutinesOverlay = false;
              this.overlayRoute = 'routines';
            } else {
              this.overlayRoute = 'none';
            }
          },
          onCreated: (hostId: string, routineId: string) => {
            this.openRoutine(hostId, routineId);
          },
        });
      } else if (!this.isSplitLayout() && this.overlayRoute === 'bot' && this.activeBotId.length > 0) {
        BotChatPage({
          store: this.store,
          hostId: this.activeBotHostId,
          botId: this.activeBotId,
          palette: this.palette(),
          strings: this.strings(),
          showBackButton: true,
          isDark: this.isDark(),
          topInset: this.topInset,
          onBack: () => {
            this.store.closeSession();
            this.activeBotHostId = '';
            this.activeBotId = '';
            if (this.returnToBotsList) {
              this.returnToBotsList = false;
              this.overlayRoute = 'bots';
            } else {
              this.overlayRoute = 'none';
            }
          },
          onOpenSession: (fullSessionId: string) => {
            this.openSessionFromBot(fullSessionId);
          },
          onOpenBot: (hostId: string, botId: string) => {
            this.openBot(hostId, botId);
          },
          onOpenUsage: (hostId: string) => {
            this.store.closeSession();
            this.activeBotHostId = '';
            this.activeBotId = '';
            this.returnToBot = false;
            this.overlayRoute = 'none';
            this.store.selectedHostId = hostId;
            this.currentTab = 3;
            this.tabsController.changeIndex(3);
            this.store.updateUsageHosts();
          },
        });
      } else if (!this.isSplitLayout() && this.overlayRoute === 'session' && this.store.activeSessionId !== null) {
        SessionDetailPage({
          store: this.store,
          sessionId: this.store.activeSessionId,
          searchEntryId: this.searchEntryId,
          palette: this.palette(),
          strings: this.strings(),
          showBackButton: true,
          isDark: this.isDark(),
          topInset: this.topInset,
          routineRunBanner: this.activeRoutineRun,
          onBack: () => {
            if (this.popChildSession()) return;
            this.store.closeSession();
            this.activeRoutineRun = undefined;
            if (this.returnToOverview) {
              this.returnToOverview = false;
              this.overlayRoute = 'overview';
            } else if (this.returnToBot) {
              this.returnToBot = false;
              this.overlayRoute = 'bot';
            } else if (this.returnToProject) {
              this.returnToProject = false;
              this.overlayRoute = 'project';
            } else if (this.returnToRoutine && this.activeRoutineId.length > 0) {
              this.returnToRoutine = false;
              this.overlayRoute = 'routine';
            } else if (this.returnToRoutinesOverlay) {
              this.returnToRoutinesOverlay = false;
              this.overlayRoute = 'routines';
            } else {
              this.overlayRoute = 'none';
            }
          },
          onOpenSession: (fullSessionId: string) => {
            this.pushChildSession(fullSessionId);
          },
          onOpenBot: (hostId: string, botId: string) => {
            this.openBot(hostId, botId);
          },
          onOpenRoutine: (hostId: string, routineId: string) => {
            this.sessionStack = [];
            this.activeRoutineRun = undefined;
            this.returnToOverview = false;
            this.returnToBot = false;
            this.returnToRoutine = false;
            this.store.closeSession();
            this.openRoutine(hostId, routineId);
          },
          onOpenUsage: (hostId: string) => {
            this.sessionStack = [];
            this.store.closeSession();
            this.returnToOverview = false;
            this.returnToBot = false;
            this.overlayRoute = 'none';
            this.store.selectedHostId = hostId;
            this.currentTab = 3;
            this.tabsController.changeIndex(3);
            this.store.updateUsageHosts();
          },
        });
      } else if (this.isSplitLayout()) {
        Row() {
          Column() {
            if (this.activeProjectHostId.length > 0) {
              ProjectSessionsPage({
                store: this.store,
                hostId: this.activeProjectHostId,
                initialProjectPath: this.activeProjectPath,
                initialNoProject: this.activeProjectIsNone,
                palette: this.palette(),
                strings: this.strings(),
                isDark: this.isDark(),
                onBack: () => {
                  this.closeProject();
                },
                onSelectSession: (sessionId: string) => {
                  this.openSessionFromProject(sessionId);
                },
                onNewSession: (hostId: string, projectPath: string | null) => {
                  this.openNewSessionForProject(hostId, projectPath, true);
                },
              });
            } else {
              this.MainTabs();
            }
          }
          .width(360)
          .height('100%')
          .border({ width: { right: 1 }, color: this.palette().lineSubtle });

          Column() {
            if (this.activeBotId.length > 0 && !this.returnToBot) {
              BotChatPage({
                store: this.store,
                hostId: this.activeBotHostId,
                botId: this.activeBotId,
                palette: this.palette(),
                strings: this.strings(),
                showBackButton: false,
                isDark: this.isDark(),
                topInset: this.topInset,
                onOpenSession: (fullSessionId: string) => {
                  this.openSessionFromBot(fullSessionId);
                },
                onOpenBot: (hostId: string, botId: string) => {
                  this.openBot(hostId, botId);
                },
                onOpenUsage: (hostId: string) => {
                  this.store.selectedHostId = hostId;
                  this.currentTab = 3;
                  this.tabsController.changeIndex(3);
                  this.store.updateUsageHosts();
                },
              });
            } else if (this.store.activeSessionId !== null) {
              SessionDetailPage({
                store: this.store,
                sessionId: this.store.activeSessionId,
                searchEntryId: this.searchEntryId,
                palette: this.palette(),
                strings: this.strings(),
                showBackButton: this.sessionStack.length > 0 || this.returnToBot,
                isDark: this.isDark(),
                topInset: this.topInset,
                routineRunBanner: this.activeRoutineRun,
                onBack: () => {
                  if (this.popChildSession()) return;
                  if (this.returnToBot && this.activeBotId.length > 0) {
                    this.returnToBot = false;
                    const bot = this.store.botById(this.activeBotHostId, this.activeBotId);
                    if (bot !== undefined && bot.mainSessionId !== undefined && bot.mainSessionId.length > 0) {
                      void this.store.openSession(`${this.activeBotHostId}/${bot.mainSessionId}`);
                    } else {
                      this.store.closeSession();
                    }
                  }
                },
                onOpenSession: (fullSessionId: string) => {
                  this.pushChildSession(fullSessionId);
                },
                onOpenBot: (hostId: string, botId: string) => {
                  this.openBot(hostId, botId);
                },
                onOpenRoutine: (hostId: string, routineId: string) => {
                  this.openRoutine(hostId, routineId);
                },
                onOpenUsage: (hostId: string) => {
                  this.store.selectedHostId = hostId;
                  this.currentTab = 3;
                  this.tabsController.changeIndex(3);
                  this.store.updateUsageHosts();
                },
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

      if (this.store.frontPairingRequest !== null && !this.store.pairingRequestDismissed && !this.security.locked) {
        this.PairingRequestOverlay(this.store.frontPairingRequest);
      }

      if (this.security.locked) {
        AppLockOverlay({
          palette: this.palette(),
          isDark: this.isDark(),
          strings: this.strings(),
          textSizeIndex: this.store.textSizeIndex,
          topInset: this.topInset,
          bottomInset: this.bottomInset,
          canAutoPrompt: !this.splashActive && this.hostForeground,
        });
      }

      if (this.splashActive) {
        LaunchSplash({
          tagline: this.strings().welcomeTagline,
          dark: this.isDark(),
          landsInSnow: this.store.showsOnboarding,
          reduceMotion: this.store.reduceMotion,
          onDone: () => {
            this.splashActive = false;
          },
        });
      }
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private PairingRequestOverlay(request: PendingPairingCard) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette().scrim)
        .onClick((): void => {
          // Dismissing collapses the modal to the Computers top banner while retaining the request.
          this.store.dismissPairingRequestSheet();
        });

      PairingRequestSheet({
        store: this.store,
        request: request,
        palette: this.palette(),
        strings: this.strings(),
        bottomInset: this.bottomInset,
        queueCount: this.store.pendingPairingCount,
        onDismiss: () => {
          this.store.dismissPairingRequestSheet();
        },
      });
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private MainTabs() {
    WithTheme({ colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
      Column() {
        if (this.currentTab === 1) {
          this.ArtifactsTopBar();
        } else if (this.currentTab === 2) {
          this.RoutinesTopBar();
        } else if (this.currentTab === 3) {
          this.UsageTopBar();
        } else {
          this.TopBar();
        }
        Stack({ alignContent: Alignment.Top }) {
          HdsTabs({ barPosition: BarPosition.End, index: this.currentTab, controller: this.tabsController }) {
            TabContent() {
              HomeSessionsTab({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                isDark: this.isDark(),
                accountName: this.account.reading?.account.name ?? '',
                bottomSpace: this.dockSpace(),
                onSelectSession: (sessionId: string) => {
                  this.openStandaloneSession(sessionId);
                },
                onOpenProject: (hostId: string, projectPath: string | null) => {
                  this.openProject(hostId, projectPath);
                },
                onNewSessionInProject: (hostId: string, projectPath: string | null) => {
                  this.openNewSessionForProject(hostId, projectPath, false);
                },
                onAddComputer: () => {
                  this.store.openPairingSheet();
                },
                onOpenBots: () => {
                  this.returnToSettings = false;
                  this.returnToBotsList = false;
                  this.overlayRoute = 'bots';
                  this.setDockExpanded(true);
                },
                onCreateBot: () => {
                  if (this.hasConnectedHost()) {
                    this.currentTab = 1;
                    this.tabsController.changeIndex(1);
                    this.setDockExpanded(true);
                    this.botCreateTrigger++;
                  }
                },
                onOpenBot: (hostId: string, botId: string) => {
                  this.returnToBotsList = false;
                  this.openBot(hostId, botId);
                },
                onDockScroll: (delta: number, atTop: boolean) => {
                  this.handleDockScroll(delta, atTop);
                },
              });
            }
            .tabBar(this.DockItem(this.dockTabs()[0]))

            TabContent() {
              ArtifactsTabView({
                dark: this.isDark(),
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                bottomSpace: this.dockSpace(),
                onDockScroll: (delta: number, atTop: boolean) => {
                  this.handleDockScroll(delta, atTop);
                },
              });
            }
            .onWillShow(() => this.store.showArtifactLibrary(true))
            .onWillHide(() => this.store.showArtifactLibrary(false))
            .tabBar(this.DockItem(this.dockTabs()[1]))

            TabContent() {
              RoutinesTabView({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                isDark: this.isDark(),
                bottomSpace: this.dockSpace(),
                onOpenRoutine: (hostId: string, routineId: string) => {
                  this.openRoutine(hostId, routineId);
                },
                onNewRoutine: (exampleId: string) => {
                  this.openNewRoutine(exampleId);
                },
                onOpenRun: (ref: RoutineRunRef) => {
                  this.openRoutineRun(ref, false);
                },
                onDockScroll: (delta: number, atTop: boolean) => {
                  this.handleDockScroll(delta, atTop);
                },
              });
            }
            .onWillShow(() => { void this.store.refreshRoutines(); })
            .tabBar(this.DockItem(this.dockTabs()[2]))

            TabContent() {
              if (this.currentTab === 3) {
                UsageTabView({
                  store: this.store,
                  palette: this.palette(),
                  strings: this.strings(),
                  bottomSpace: this.dockSpace(),
                  refreshRequest: this.usageRefresh,
                  onBusy: (busy: boolean) => { this.usageBusy = busy; },
                  onDockScroll: (delta: number, atTop: boolean) => {
                    this.handleDockScroll(delta, atTop);
                  },
                });
              }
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
        this.store.updateUsageHosts();
      },
    }];
    this.store.hosts.forEach((host: HostSummary) => {
      items.push({
        value: (this.store.selectedHostId === host.id ? '✓ ' : '') + host.name,
        action: () => {
          this.store.selectedHostId = host.id;
          this.store.updateUsageHosts();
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

  private usageRefreshing(): boolean {
    return this.usageBusy || this.store.usageLimitsBusy || this.store.usage?.syncing === true;
  }

  private pushedUsageRefreshing(): boolean {
    return this.pushedUsageBusy || this.store.usageLimitsBusy || this.store.usage?.syncing === true;
  }

  private usageGlass(): BackgroundBlurStyleOptions {
    return { policy: BlurStyleActivePolicy.ALWAYS_ACTIVE, inactiveColor: this.palette().tray,
      colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT, adaptiveColor: AdaptiveColor.DEFAULT };
  }

  private accountInitial(): string {
    const profile = this.account.reading?.account;
    return (profile?.name || profile?.email || '').trim().slice(0, 1).toUpperCase();
  }

  @Builder
  private UsageTopBar() {
    Row({ space: 9 }) {
      Button({ type: ButtonType.Circle }) {
        if (this.accountInitial()) {
          Text(this.accountInitial()).fontSize(16).fontWeight(600).fontColor(Color.White);
        } else {
          KettuIcon({ icon: 'user', iconSize: 18, tint: '#FFFFFF' });
        }
      }.width(36).height(36).backgroundColor(this.accountInitial() ? this.palette().fox : '#39424C')
        .accessibilityText(this.strings().navAccount).onClick(() => this.openSettings());
      Button({ type: ButtonType.Capsule }) {
        Row({ space: 6 }) {
          KettuIcon({ icon: 'layers', iconSize: 17, tint: this.palette().ink });
          Text(this.scopeLabel()).fontSize(15).fontWeight(500).fontColor(this.palette().ink)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1);
          KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette().ink3 });
        }
      }.id('hostScope').height(38).constraintSize({ maxWidth: '49%' }).padding({ left: 11, right: 11 })
        .backgroundColor(Color.Transparent).backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.usageGlass())
        .border({ width: 0.5, color: this.palette().line }).onClick(() => this.openHostMenu());
      Blank();
      Button({ type: ButtonType.Circle }) {
        if (this.usageRefreshing()) {
          LoadingProgress().width(18).height(18).color(this.palette().ink3);
        } else {
          KettuIcon({ icon: 'refresh', iconSize: 20, tint: this.palette().ink });
        }
      }.width(42).height(42).backgroundColor(Color.Transparent)
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.usageGlass()).border({ width: 0.5, color: this.palette().line })
        .accessibilityText(this.strings().language === 'zh-CN' ? '刷新用量' : 'Refresh usage')
        .enabled(!this.usageRefreshing()).onClick(() => { this.usageRefresh++; });
      Button({ type: ButtonType.Circle }) {
        KettuIcon({ icon: 'search', iconSize: 20, tint: this.palette().ink });
      }.width(42).height(42).backgroundColor(Color.Transparent)
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.usageGlass()).border({ width: 0.5, color: this.palette().line })
        .accessibilityText(this.strings().navSearch).onClick(() => {
          this.overlayRoute = 'search';
        });
    }.width('100%').height(52).padding({ left: 16, right: 16 });
  }

  private artifactGlass(): BackgroundBlurStyleOptions {
    return { policy: BlurStyleActivePolicy.ALWAYS_ACTIVE, inactiveColor: this.palette().tray,
      colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT };
  }

  @Builder
  private RoutinesTopBar() {
    Row({ space: 10 }) {
      Stack() {
        if (this.accountInitial()) {
          Text(this.accountInitial())
            .fontColor(Color.White).fontWeight(FontWeight.Medium).fontSize(16);
        } else {
          KettuIcon({ icon: 'user', iconSize: 18, tint: '#FFFFFF' });
        }
      }.width(36).height(36).borderRadius(18).backgroundColor(this.accountInitial() ? this.palette().fox : '#39424C')
      .accessibilityText(this.strings().navAccount).onClick(() => this.openSettings());
      Row({ space: 7 }) {
        KettuIcon({ icon: 'layers', iconSize: 16, tint: this.palette().ink });
        Text(this.scopeLabel()).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette().ink)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 145 });
        KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette().ink3 });
      }.height(38).padding({ left: 12, right: 12 }).borderRadius(20)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.artifactGlass())
      .border({ width: 0.5, color: this.palette().line }).id('hostScope').onClick(() => this.openHostMenu());
      Blank().layoutWeight(1);
      if (!this.routinesEmptyForScope() && this.hasConnectedHost()) {
        Stack() {
          KettuIcon({ icon: 'plus', iconSize: 20, tint: this.palette().ink });
        }.width(42).height(42).borderRadius(21).clip(true)
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.artifactGlass())
        .border({ width: 0.5, color: this.palette().line })
        .accessibilityText(routineStrings(this.strings().language).newRoutine)
        .onClick(() => {
          this.openNewRoutine('');
        });
      }
    }.width('100%').height(56).padding({ left: 16, right: 16 });
  }

  @Builder
  private ArtifactsTopBar() {
    Row({ space: 10 }) {
      Stack() {
        if (this.account.reading?.account.name || this.account.reading?.account.email) {
          Text((this.account.reading?.account.name || this.account.reading?.account.email || '').slice(0, 1).toUpperCase())
            .fontColor(Color.White).fontWeight(FontWeight.Medium).fontSize(16);
        } else {
          KettuIcon({ icon: 'user', iconSize: 18, tint: '#FFFFFF' });
        }
      }.width(36).height(36).borderRadius(18).backgroundColor(this.palette().fox)
      .accessibilityText(this.strings().navAccount).onClick(() => this.openSettings());
      Row({ space: 7 }) {
        KettuIcon({ icon: 'layers', iconSize: 16, tint: this.palette().ink });
        Text(this.scopeLabel()).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette().ink)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 145 });
        KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette().ink3 });
      }.height(38).padding({ left: 12, right: 12 }).borderRadius(20)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.artifactGlass())
      .border({ width: 0.5, color: this.palette().line }).id('hostScope').onClick(() => this.openHostMenu());
      Blank().layoutWeight(1);
      Stack() {
        KettuIcon({ icon: 'search', iconSize: 19, tint: this.palette().ink });
      }.width(42).height(42).borderRadius(21)
      .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.artifactGlass()).border({ width: 0.5, color: this.palette().line })
      .accessibilityText(this.strings().navSearch).onClick(() => {
        this.overlayRoute = 'search';
      });
    }.width('100%').height(56).padding({ left: 16, right: 16 });
  }

  // iOS TabTopBar: account avatar circle, liquid-glass computer scope capsule, Overview & Search circles.
  @Builder
  private TopBar() {
    Row({ space: 9 }) {
      Button({ type: ButtonType.Circle }) {
        if (this.accountInitial()) {
          Text(this.accountInitial()).fontSize(16).fontWeight(600).fontColor(Color.White);
        } else {
          KettuIcon({ icon: 'user', iconSize: 18, tint: '#FFFFFF' });
        }
      }
      .width(36)
      .height(36)
      .backgroundColor(this.accountInitial() ? this.palette().fox : '#39424C')
      .accessibilityText(this.strings().navAccount)
      .onClick(() => this.openSettings());

      Row({ space: 6 }) {
        KettuIcon({ icon: 'layers', iconSize: 17, tint: this.palette().ink });
        Text(this.scopeLabel())
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette().ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 145 });
        KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette().ink3 });
      }
      .id('hostScope')
      .height(38)
      .padding({ left: 12, right: 12 })
      .borderRadius(19)
      .clip(true)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.usageGlass())
      .border({ width: 0.5, color: this.palette().line })
      .onClick(() => this.openHostMenu());

      Blank();

      Stack({ alignContent: Alignment.TopEnd }) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .borderRadius(21)
            .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.usageGlass());
          if (this.isDark()) {
            Column().width('100%').height('100%').borderRadius(21).backgroundColor('#14FFFFFF');
          }
          KettuIcon({ icon: 'overview', iconSize: 20, tint: this.palette().ink });
        }
        .width(42)
        .height(42)
        .borderRadius(21)
        .clip(true)
        .border({ width: 0.5, color: this.palette().line })
        .accessibilityText(this.strings().navOverview)
        .onClick(() => {
          this.overlayRoute = 'overview';
        });

        if (this.store.needsYouTotal > 0) {
          Column()
            .width(9)
            .height(9)
            .borderRadius(4.5)
            .backgroundColor(this.palette().attDot)
            .border({ width: 1.5, color: this.palette().app })
            .offset({ x: -1, y: 1 });
        }
      }
      .width(42)
      .height(42);

      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(21)
          .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.usageGlass());
        if (this.isDark()) {
          Column().width('100%').height('100%').borderRadius(21).backgroundColor('#14FFFFFF');
        }
        KettuIcon({ icon: 'search', iconSize: 20, tint: this.palette().ink });
      }
      .width(42)
      .height(42)
      .borderRadius(21)
      .clip(true)
      .border({ width: 0.5, color: this.palette().line })
      .accessibilityText(this.strings().navSearch)
      .onClick(() => {
        this.overlayRoute = 'search';
      });
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 });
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
      if (this.store.hosts.length === 0) {
        this.store.openPairingSheet();
      } else {
        this.clearCreateTarget();
        this.returnToProject = false;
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
        if (tab.index === 0 && this.store.needsYouTotal > 0) {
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
