// Root ArkUI entry page matching Kettu for iOS MainView:
// - Welcome gate before pairing
// - 4-tab shell (Sessions, Artifacts, Routines, Usage) with unified TabTopBar + ComputerScopeCapsule
// - Multi-level NavRoute[] stack (ProjectPage, NoProjectPage, SessionDetailPage, BotChatPage,
//   BotsTabView, RoutinePage, NewRoutinePage, TaskScreen, TaskDocumentScreen, WorkflowLibraryPage,
//   WorkflowDetailPage, OverviewPage, OverviewDetailPage, ArchivedSessionsPage, WorktreeSettingsPage,
//   NewSessionPage, GlobalSearch, Hosts, Settings)
// - Global floating RequestBar + RequestSheet pager, RowDustOverlay, ToastOverlay, and LinkConfirmationOverlay

import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import {
  AccountViewState,
  initialAccountState,
  planExternalSession,
  planExternalTask,
} from '@kettu/kit';
import type {
  ExternalNavRoute,
  MarketplaceCategory,
  MarketplaceSpace,
  ExternalNavTab,
  ExternalSessionContext,
  HostSummary,
  PendingPairingCard,
  RecordedSpan,
  Routine,
  RoutineExample,
} from '@kettu/kit';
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
import type { NeedItem } from '../state/RequestStore';
import { MONO_FONT_FAMILY, SERIF_FONT_FAMILY } from '../theme/Typography';
import { resolvePalette, ThemePalette } from '../theme/Palette';
import { KettuStrings, stringsFor } from '../theme/Strings';
import type { BotPanelTab, BotSettingsTab, NewBotPrefill } from '../theme/BotV2Strings';
import { projectStrings } from '../theme/ProjectStrings';
import { HdsBarStyle, HdsTabs, HdsTabsController } from '@kit.UIDesignKit';
import { GLASS_MATERIAL } from '../components/PageTitleBar';
import { BOT_AVATAR_ACTIVE_TAB_KEY } from '../components/BotAvatarView';
import { ComputerPickerSheet } from '../components/ComputerPicker';
import { KettuIcon } from '../components/KettuIcon';
import { RequestBar } from '../components/RequestBar';
import { RequestSheet } from '../components/RequestSheet';
import { RowDustOverlay } from '../components/RowDustOverlay';
import { InlineMathHost } from '../components/InlineMathHost';
import { TabTopBar } from '../components/TabTopBar';
import { ToastOverlay } from '../components/ToastOverlay';
import { askLinkConfirmation, LinkConfirmationOverlay } from '../components/LinkConfirmationSheet';
import { AppLockOverlay } from '../components/AppLockOverlay';
import { LaunchSplash } from '../components/LaunchSplash';
import { PairingRequestSheet } from '../components/PairingRequestSheet';
import { emptySecuritySnapshot, SECURITY_LOCK_STATE_KEY, SecurityLockSnapshot } from '../state/SecurityLockStore';
import { ArchivedSessionsPage } from './ArchivedSessionsPage';
import { ArtifactsTabView } from './ArtifactsTabView';
import { BotChannelEntryPage } from './BotChannelEntryPage';
import { BotChatPage } from './BotChatPage';
import { BotPage } from './BotPage';
import { BotPanelPage } from './BotPanelPage';
import { BotSettingsPage } from './BotSettingsPage';
import { BotsTabView } from './BotsTabView';
import { BotWebhookDetailPage } from './BotWebhookDetailPage';
import { BotWorkRecordPage } from './BotWorkRecordPage';
import { HomeSessionsTab } from './HomeSessionsTab';
import { ComputerUsePage } from './ComputerUsePage';
import { HostAgentDetailPage } from './HostAgentDetailPage';
import { HostAgentsPage } from './HostAgentsPage';
import { HostDiagnosticsPage } from './HostDiagnosticsPage';
import { HostGeneralSettingsPage } from './HostGeneralSettingsPage';
import { HostHarnessesPage } from './HostHarnessesPage';
import { HostLoadPage } from './HostLoadPage';
import { HostMemoryPage } from './HostMemoryPage';
import { HostNotificationsSettingsPage } from './HostNotificationsSettingsPage';
import { HostOwnRelayPage } from './HostOwnRelayPage';
import { HostPluginsSettingsPage } from './HostPluginsSettingsPage';
import { HostRemoteActivityPage } from './HostRemoteActivityPage';
import { HostReportPage } from './HostReportPage';
import { HostSharingSettingsPage } from './HostSharingSettingsPage';
import { HostUpdatesPage } from './HostUpdatesPage';
import { HostArtifactsPermissionsPage } from './HostArtifactsPermissionsPage';
import { HostDevicesSettingsPage } from './HostDevicesSettingsPage';
import { HostManageDestination, HostViewPage } from './HostViewPage';
import { McpServerPage } from './McpServerPage';
import { HostsView } from './HostsView';
import { NewBotPage } from './NewBotPage';
import { NewRoutinePage } from './NewRoutinePage';
import { SubSessionsPage } from '../components/SubagentViews';
import { NewSubSessionPage } from './NewSubSessionPage';
import { NewSessionPage } from './NewSessionPage';
import { OverviewDetailPage } from './OverviewDetailPage';
import { OverviewPage } from './OverviewPage';
import { PairingSheet } from './PairingSheet';
import { ProjectPage } from './ProjectPage';
import { RoutinePage } from './RoutinePage';
import { RoutinesTabView } from './RoutinesTabView';
import { SessionDetailPage } from './SessionDetailPage';
import { SettingsPage, YouSubPage } from './SettingsPage';
import { TaskDocumentScreen } from './TaskDocumentScreen';
import { TaskScreen } from './TaskScreen';
import { UsageTabView } from './UsageTabView';
import { GlobalSearchPage } from './GlobalSearchPage';
import { SearchMarketplace } from './SearchMarketplace';
import { WelcomeView } from './WelcomeView';
import { WorkflowDetailPage } from './WorkflowDetailPage';
import { WorkflowLibraryPage } from './WorkflowLibraryPage';
import { WorktreeSettingsPage } from './WorktreeSettingsPage';

type NavRouteKind =
  | 'project'
  | 'noProject'
  | 'session'
  | 'subSessions'
  | 'newSubSession'
  | 'bots_list'
  | 'bot'
  | 'bot_hub'
  | 'bot_chat'
  | 'bot_panel'
  | 'bot_work_record'
  | 'bot_settings'
  | 'bot_channel_entry'
  | 'bot_webhook'
  | 'new_bot'
  | 'routine_detail'
  | 'new_routine'
  | 'task_detail'
  | 'task_document'
  | 'workflow_library'
  | 'workflow_detail'
  | 'overview_detail'
  | 'archived'
  | 'worktreeSettings'
  | 'hosts'
  | 'host_view'
  | 'host_load'
  | 'host_diagnostics'
  | 'host_report'
  | 'host_computer_use'
  | 'host_updates'
  | 'host_memory'
  | 'host_agents'
  | 'host_agent_detail'
  | 'host_harnesses'
  | 'host_general'
  | 'host_sharing'
  | 'host_own_relay'
  | 'host_plugins'
  | 'host_remote_activity'
  | 'host_notifications'
  | 'host_artifacts_permissions'
  | 'host_devices'
  | 'mcp_server'
  | 'settings'
  | 'create'
  | 'overview'
  | 'search'
  | 'market';

interface NavRoute {
  id: number;
  kind: NavRouteKind;
  hostId?: string;
  projectPath?: string | null;
  projectName?: string;
  sessionId?: string;
  entryId?: string;
  botId?: string;
  chatId?: string;
  draftQuote?: string;
  panelTab?: BotPanelTab;
  settingsTab?: BotSettingsTab;
  channelKey?: string;
  webhookId?: string;
  newBotPrefill?: NewBotPrefill;
  noProject?: boolean;
  routineId?: string;
  routineTemplate?: RoutineExample;
  duplicateRoutine?: Routine;
  taskId?: string;
  artifactId?: string;
  docVersion?: number;
  docTitle?: string;
  reviewRoundId?: string;
  workflowId?: string;
  overviewRowId?: string;
  agentId?: string;
  recordedFrom?: number;
  recordedTo?: number;
  mcpServerId?: string;
  marketSpace?: MarketplaceSpace;
  marketCategory?: MarketplaceCategory;
  initialPrompt?: string;
}

interface DockTab {
  index: number;
  icon: string;
  label: string;
}

// Floating dock geometry (capsule + round compose button).
const DOCK_HEIGHT: number = 56;
const TAB_TOP_BAR_HEIGHT: number = 54;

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
  @State shellReady: boolean = false;
  @State @Watch('syncActiveMainTab') currentTab: number = 0;
  @State tabScrolled: boolean = false;
  @State computerPickerOpen: boolean = false;
  @State usageRefresh: number = 0;
  @State usageBusy: boolean = false;
  @State navStack: NavRoute[] = [];
  @State activeBotHostId: string = '';
  @State activeBotId: string = '';
  @State botCreateTrigger: number = 0;
  @State viewportWidth: number = 390;
  private tabsController: HdsTabsController = new HdsTabsController();
  @State settingsSubPage: YouSubPage = 'none';
  @State hostsRemoteAccessHostId: string = '';
  // Folds to one glass circle while scrolling down; unfolds at the top or when tapped.
  @State dockExpanded: boolean = true;
  private routeSeq: number = 1;

  private isDark(): boolean {
    if (this.store.themePreference === 'dark') return true;
    if (this.store.themePreference === 'light') return false;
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

  private topRoute(): NavRoute | undefined {
    if (this.navStack.length === 0) return undefined;
    return this.navStack[this.navStack.length - 1];
  }

  private nextRouteId(): number {
    return this.routeSeq++;
  }

  private pushRoute(route: NavRoute): void {
    this.navStack = this.navStack.concat([route]);
  }

  private replaceRoutes(routes: NavRoute[]): void {
    this.navStack = routes;
  }

  private clearRoutes(): void {
    this.navStack = [];
    this.store.closeSession();
    this.activeBotHostId = '';
    this.activeBotId = '';
    this.settingsSubPage = 'none';
    this.hostsRemoteAccessHostId = '';
  }

  private popRoute(): boolean {
    if (this.navStack.length === 0) return false;
    const popped = this.navStack[this.navStack.length - 1];
    const nextStack = this.navStack.slice(0, this.navStack.length - 1);
    this.navStack = nextStack;
    const revealed = nextStack.length > 0 ? nextStack[nextStack.length - 1] : undefined;

    if (popped.kind === 'session') {
      if (revealed !== undefined && (revealed.kind === 'session' || revealed.kind === 'subSessions') && revealed.sessionId !== undefined) {
        void this.store.openSession(revealed.sessionId);
      } else if (revealed !== undefined && revealed.kind === 'bot_chat' &&
        revealed.hostId !== undefined && revealed.botId !== undefined) {
        this.activeBotHostId = revealed.hostId;
        this.activeBotId = revealed.botId;
      } else {
        this.store.closeSession();
      }
    } else if (popped.kind === 'bot' || popped.kind === 'bot_hub') {
      this.store.closeSession();
      this.activeBotHostId = '';
      this.activeBotId = '';
    } else if (popped.kind === 'bot_chat') {
      this.store.closeSession();
    } else if (popped.kind === 'settings') {
      this.settingsSubPage = 'none';
    } else if (popped.kind === 'hosts') {
      this.hostsRemoteAccessHostId = '';
    }
    return true;
  }

  // Light status-bar glyphs over dark grounds, dark ones over light grounds.
  syncStatusBar(): void {
    const win = AppStorage.get<window.Window>(MAIN_WINDOW_KEY);
    if (win === undefined) return;
    const dark = this.isDark();
    void win.setWindowSystemBarProperties({
      statusBarContentColor: dark ? '#FFFFFF' : '#000000',
      navigationBarContentColor: dark ? '#FFFFFF' : '#000000',
    }).catch(() => {});
  }

  onBackPress(): boolean {
    if (this.security.locked) return false;
    if (this.computerPickerOpen) {
      this.computerPickerOpen = false;
      return true;
    }
    if (this.store.requestSheetOpen) {
      this.store.closeRequestSheet();
      return true;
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
    const top = this.topRoute();
    if (top?.kind === 'hosts' && this.hostsRemoteAccessHostId.length > 0) {
      this.hostsRemoteAccessHostId = '';
      return true;
    }
    if (top?.kind === 'settings' && this.settingsSubPage !== 'none') {
      this.settingsSubPage = 'none';
      return true;
    }
    if (this.popRoute()) {
      return true;
    }
    return false;
  }

  private setDockExpanded(expanded: boolean): void {
    if (this.dockExpanded === expanded) return;
    this.tabsController.applyMiniBarStyle(expanded ? HdsBarStyle.COLLAPSE : HdsBarStyle.EXPAND);
  }

  private handleDockScroll(delta: number, atTop: boolean): void {
    const nextScrolled = !atTop;
    if (nextScrolled !== this.tabScrolled) {
      this.tabScrolled = nextScrolled;
    }
    if (atTop) {
      this.setDockExpanded(true);
    } else if (delta > 2) {
      this.setDockExpanded(false);
    }
  }

  private handlePickComputer(hostId: string | null): void {
    const needsUpdate = this.store.pickComputer(hostId);
    if (needsUpdate) {
      this.store.showToast(projectStrings(this.strings().language).needsKettuUpdate, '', undefined, 'alert');
    }
  }

  private openSettings(subPage: YouSubPage = 'none'): void {
    this.settingsSubPage = subPage;
    this.pushRoute({ id: this.nextRouteId(), kind: 'settings' });
  }

  private openHosts(): void {
    this.hostsRemoteAccessHostId = '';
    this.pushRoute({ id: this.nextRouteId(), kind: 'hosts' });
  }

  private openProject(hostId: string, projectPath: string | null): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: projectPath === null ? 'noProject' : 'project',
      hostId,
      projectPath,
    });
  }

  private openArchived(hostId: string | null, projectPath: string | null = null): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'archived',
      hostId: hostId ?? undefined,
      projectPath,
    });
  }

  private openNewSession(
    hostId?: string,
    projectPath?: string | null,
    workflowId?: string,
    initialPrompt?: string,
  ): void {
    if (this.store.hosts.length === 0) {
      this.store.openPairingSheet();
      return;
    }
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'create',
      hostId,
      projectPath: projectPath ?? undefined,
      noProject: projectPath === null,
      workflowId,
      initialPrompt,
    });
  }

  private openBotsList(): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'bots_list' });
  }

  private openRoutine(hostId: string, routineId: string): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'routine_detail', hostId, routineId });
  }

  private openNewRoutine(template?: RoutineExample, duplicateFrom?: Routine): void {
    if (!this.hasConnectedHost()) {
      this.store.openPairingSheet();
      return;
    }
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'new_routine',
      routineTemplate: template,
      duplicateRoutine: duplicateFrom,
    });
  }

  private openTask(hostId: string, taskId: string): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'task_detail', hostId, taskId });
  }

  private openTaskDocument(
    hostId: string,
    taskId: string,
    artifactId: string,
    version: number,
    title: string,
    reviewRoundId: string = '',
  ): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'task_document',
      hostId,
      taskId,
      artifactId,
      docVersion: version,
      docTitle: title,
      reviewRoundId,
    });
  }

  private openWorkflowLibrary(hostId: string = ''): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'workflow_library', hostId });
  }

  private openWorkflowDetail(hostId: string, workflowId: string): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'workflow_detail', hostId, workflowId });
  }

  private openOverviewDetail(rowId: string, hostId: string): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'overview_detail', overviewRowId: rowId, hostId });
  }

  private openHostView(hostId: string): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'host_view', hostId });
  }

  private openHostManage(hostId: string, dest: HostManageDestination, span?: RecordedSpan): void {
    if (dest === 'archived') {
      this.openArchived(hostId, null);
      return;
    }
    if (dest === 'report') {
      this.pushRoute({
        id: this.nextRouteId(),
        kind: 'host_report',
        hostId,
        recordedFrom: span?.from ?? 0,
        recordedTo: span?.to ?? 0,
      });
      return;
    }
    let kind: NavRouteKind = 'host_general';
    if (dest === 'load') kind = 'host_load';
    else if (dest === 'diagnostics') kind = 'host_diagnostics';
    else if (dest === 'computerUse') kind = 'host_computer_use';
    else if (dest === 'updates') kind = 'host_updates';
    else if (dest === 'memory') kind = 'host_memory';
    else if (dest === 'agents') kind = 'host_agents';
    else if (dest === 'harnesses') kind = 'host_harnesses';
    else if (dest === 'sharing') kind = 'host_sharing';
    else if (dest === 'ownRelay') kind = 'host_own_relay';
    else if (dest === 'plugins') kind = 'host_plugins';
    else if (dest === 'remote') kind = 'host_remote_activity';
    else if (dest === 'notifications') kind = 'host_notifications';
    else if (dest === 'artifactsPermissions') kind = 'host_artifacts_permissions';
    else if (dest === 'mobileDevices') kind = 'host_devices';
    this.pushRoute({ id: this.nextRouteId(), kind, hostId });
  }

  private openMcpServer(hostId: string, serverId: string): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'mcp_server', hostId, mcpServerId: serverId });
  }

  private openMcpManage(hostId: string): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'market',
      hostId,
      marketSpace: 'installed',
      marketCategory: 'mcp',
    });
  }

  private openHostAgentDetail(hostId: string, agentId: string): void {
    this.pushRoute({ id: this.nextRouteId(), kind: 'host_agent_detail', hostId, agentId });
  }

  private openBot(hostId: string, botId: string): void {
    this.activeBotHostId = hostId;
    this.activeBotId = botId;
    if (!this.isSplitLayout()) {
      this.pushRoute({ id: this.nextRouteId(), kind: 'bot_hub', hostId, botId });
    }
  }

  private openBotChat(hostId: string, botId: string, chatId: string = 'main', draftQuote: string = ''): void {
    this.activeBotHostId = hostId;
    this.activeBotId = botId;
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'bot_chat',
      hostId,
      botId,
      chatId,
      draftQuote,
    });
  }

  private openBotPanel(hostId: string, botId: string, panelTab: BotPanelTab): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'bot_panel',
      hostId,
      botId,
      panelTab,
    });
  }

  private openBotWorkRecord(hostId: string, botId: string): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'bot_work_record',
      hostId,
      botId,
    });
  }

  private openBotSettings(hostId: string, botId: string, settingsTab: BotSettingsTab = 'brain'): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'bot_settings',
      hostId,
      botId,
      settingsTab,
    });
  }

  private openBotChannelEntry(hostId: string, botId: string, channelKey: string): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'bot_channel_entry',
      hostId,
      botId,
      channelKey,
    });
  }

  private openBotWebhook(hostId: string, botId: string, webhookId: string): void {
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'bot_webhook',
      hostId,
      botId,
      webhookId,
    });
  }

  private openNewBotPage(hostId: string = '', prefill?: NewBotPrefill): void {
    if (!this.hasConnectedHost()) {
      this.store.openPairingSheet();
      return;
    }
    const targetHostId = hostId.length > 0
      ? hostId
      : (this.store.selectedHostId ?? this.store.hosts.find((h: HostSummary): boolean => this.store.isHostConnected(h.id))?.id ?? '');
    this.pushRoute({
      id: this.nextRouteId(),
      kind: 'new_bot',
      hostId: targetHostId,
      newBotPrefill: prefill,
    });
  }

  private async handleHomeBotAction(hostId: string, botId: string, action: 'new_chat' | 'tasks' | 'settings'): Promise<void> {
    if (action === 'tasks') {
      this.openBotPanel(hostId, botId, 'tasks');
      return;
    }
    if (action === 'settings') {
      this.openBotSettings(hostId, botId, 'brain');
      return;
    }
    if (this.store.isHostConnected(hostId)) {
      try {
        const res = await this.store.newBotChat(hostId, botId);
        this.openBotChat(hostId, botId, res.chatId);
        return;
      } catch { /* fall through to hub */ }
    }
    this.openBot(hostId, botId);
  }

  private openSubSessionPage(sessionId: string, kind: 'subSessions' | 'newSubSession'): void {
    this.pushRoute({ id: this.nextRouteId(), kind, sessionId });
  }

  private openSessionInStack(fullSessionId: string, entryId: string = ''): void {
    if (fullSessionId.length === 0) return;
    void this.store.openSession(fullSessionId);
    if (!this.isSplitLayout() || this.topRoute()?.kind === 'subSessions') {
      this.pushRoute({ id: this.nextRouteId(), kind: 'session', sessionId: fullSessionId, entryId });
    }
  }

  private currentExternalTab(): ExternalNavTab {
    if (this.currentTab === 1) return 'artifacts';
    if (this.currentTab === 2) return 'routines';
    if (this.currentTab === 3) return 'usage';
    return 'sessions';
  }

  private currentExternalStack(): ExternalNavRoute[] {
    const out: ExternalNavRoute[] = [];
    for (let i = 0; i < this.navStack.length; i++) {
      const r = this.navStack[i];
      if (r.kind === 'project') {
        out.push({ kind: 'project', hostId: r.hostId, path: r.projectPath ?? undefined });
      } else if (r.kind === 'noProject') {
        out.push({ kind: 'no_project', hostId: r.hostId });
      } else if (r.kind === 'session') {
        out.push({ kind: 'session', hostId: r.hostId, sessionId: r.sessionId });
      } else if (r.kind === 'bot' || r.kind === 'bot_hub' || r.kind === 'bot_chat') {
        out.push({ kind: 'bot', hostId: r.hostId, botId: r.botId });
      } else {
        out.push({ kind: 'other' });
      }
    }
    return out;
  }

  private applyExternalRoutes(stack: ExternalNavRoute[], fallbackSessionId: string, entryId: string): void {
    const routes: NavRoute[] = [];
    for (let i = 0; i < stack.length; i++) {
      const r = stack[i];
      if (r.kind === 'project') {
        routes.push({ id: this.nextRouteId(), kind: 'project', hostId: r.hostId, projectPath: r.path ?? null });
      } else if (r.kind === 'no_project') {
        routes.push({ id: this.nextRouteId(), kind: 'noProject', hostId: r.hostId, projectPath: null });
      } else if (r.kind === 'bot' && r.hostId !== undefined && r.botId !== undefined) {
        routes.push({ id: this.nextRouteId(), kind: 'bot_hub', hostId: r.hostId, botId: r.botId });
      } else if (r.kind === 'session' || r.kind === 'routine_run') {
        routes.push({ id: this.nextRouteId(), kind: 'session', hostId: r.hostId, sessionId: r.sessionId ?? fallbackSessionId, entryId });
      }
    }
    if (routes.length === 0 && fallbackSessionId.length > 0) {
      routes.push({ id: this.nextRouteId(), kind: 'session', sessionId: fallbackSessionId, entryId });
    }
    this.replaceRoutes(routes);
  }

  /** Uses ExternalNavigationPlan so jumping to a session from Search/Overview/RequestSheet pushes its project below it. */
  private openSessionWithExternalPlan(fullSessionId: string, entryId: string = ''): void {
    const summary = this.store.findSession(fullSessionId);
    void this.store.openSession(fullSessionId);
    if (this.isSplitLayout()) {
      this.navStack = [];
      return;
    }
    const tab = this.currentExternalTab();
    const stacks: Record<string, ExternalNavRoute[]> = {};
    stacks[tab] = this.currentExternalStack();
    const hostId = summary?.hostId ?? fullSessionId.split('/')[0];
    const ctx: ExternalSessionContext | undefined = summary !== undefined ? {
      hostId: summary.hostId,
      sessionId: fullSessionId,
      origin: summary.origin ?? 'user',
      projectPath: summary.projectPath.length > 0 ? summary.projectPath : undefined,
      scratch: summary.scratch === true,
      parentId: summary.parentId,
      botId: summary.bot?.botId,
      projectKnown: summary.projectPath.length > 0 && this.store.projectFor(summary.hostId, summary.projectPath) !== undefined,
      botKnown: summary.bot?.botId !== undefined && this.store.bots.some((b): boolean => b.id === summary.bot?.botId),
    } : undefined;
    const action = planExternalSession(
      tab,
      stacks,
      hostId,
      fullSessionId,
      ctx,
      false,
      this.store.homeProjectStyle,
    );
    // 展开树模式下外部进入普通项目或无项目会话时，自动展开对应项目以便返回首页即可定位。
    if (this.store.homeProjectStyle === 'tree' && summary !== undefined) {
      const origin = summary.origin ?? 'user';
      if (origin === 'user' || origin === 'subagent' || origin === 'task') {
        const targetPath: string | null =
          summary.scratch === true || summary.projectPath.length === 0 ? null : summary.projectPath;
        this.store.ensureHomeProjectExpanded(summary.hostId, targetPath);
      }
    }
    if (action.kind === 'replace') {
      this.applyExternalRoutes(action.stack, fullSessionId, entryId);
    }
  }

  private openNeedItem(item: NeedItem): void {
    if (item.kind === 'bot_work' && item.sessionId !== undefined) {
      this.openSessionWithExternalPlan(item.sessionId);
      return;
    }
    if (item.kind === 'bot_work' && item.botId !== undefined) {
      this.openBot(item.botHomeHostId ?? item.hostId, item.botId);
      return;
    }
    if (item.kind === 'task' && item.task !== undefined) {
      if (this.store.homeProjectStyle === 'tree') {
        const taskPath: string | null = item.task.projectPath.length > 0 ? item.task.projectPath : null;
        this.store.ensureHomeProjectExpanded(item.hostId, taskPath);
      }
      this.openTask(item.hostId, item.task.id);
      return;
    }
    if (item.kind === 'routine_run' && item.sessionId !== undefined) {
      this.openSessionWithExternalPlan(item.sessionId);
      return;
    }
    if (item.sessionId !== undefined) {
      this.openSessionWithExternalPlan(item.sessionId);
    }
  }

  private openProjectPanel(hostId: string, projectPath: string, panel: 'files' | 'changes' | 'artifacts'): void {
    if (panel === 'artifacts') {
      this.clearRoutes();
      this.currentTab = 1;
      this.tabsController.changeIndex(1);
      return;
    }
    // Open the latest session in that project so its Files / Changes panel is right at hand, or open the project page.
    const latest = this.store.sessions
      .filter((s): boolean => s.hostId === hostId && s.projectPath === projectPath && s.archivedAt === undefined)
      .sort((a, b): number => b.updatedAt - a.updatedAt)[0];
    if (latest !== undefined) {
      this.openSessionInStack(latest.id);
    } else {
      this.openProject(hostId, projectPath);
    }
  }

  private switchToUsageForHost(hostId: string): void {
    this.clearRoutes();
    this.store.pickComputer(hostId);
    this.currentTab = 3;
    this.tabsController.changeIndex(3);
  }

  private hasConnectedHost(): boolean {
    return this.store.hosts.some((h: HostSummary) => this.store.isHostConnected(h.id));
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
    return DOCK_HEIGHT + this.bottomInset + 28;
  }

  private requestBarBottomMargin(): number {
    return DOCK_HEIGHT + this.bottomInset + 20;
  }

  private toastBottomOffset(): number {
    const top = this.topRoute();
    if (top?.kind === 'session' || top?.kind === 'bot' || top?.kind === 'bot_chat' || top?.kind === 'bot_hub') {
      return 116 + this.bottomInset;
    }
    if (top === undefined) return 90 + this.store.requestBarHeight + this.bottomInset;
    return 90 + this.bottomInset;
  }

  private accountInitial(): string {
    const profile = this.account.reading?.account;
    return (profile?.name || profile?.email || '').trim().slice(0, 1).toUpperCase();
  }

  private accountAvatarUrl(): string {
    return this.account.reading?.account.avatarUrl ?? '';
  }

  private usageRefreshing(): boolean {
    return this.usageBusy || this.store.usageLimitsBusy || this.store.usage?.syncing === true;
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
    if (this.security.locked) return;
    if (this.pendingPairingLink.length > 0) {
      const link = this.pendingPairingLink;
      this.pendingPairingLink = '';
      this.store.openPairingSheet();
      void this.store.submitPairingLink(link);
    }
  }

  @Builder
  private ActiveNavRoute(route: NavRoute) {
    if (route.kind === 'project' || route.kind === 'noProject') {
      ProjectPage({
        store: this.store,
        hostId: route.hostId ?? '',
        initialPath: route.kind === 'noProject' ? null : (route.projectPath ?? null),
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onSelectSession: (sid: string): void => this.openSessionInStack(sid),
        onNewSession: (hId: string, pPath: string | null): void => this.openNewSession(hId, pPath),
        onOpenPanel: (hId: string, pPath: string, panel: 'files' | 'changes' | 'artifacts'): void =>
          this.openProjectPanel(hId, pPath, panel),
        onOpenWorktreeSettings: (hId: string, pPath: string, pName: string): void => {
          this.pushRoute({
            id: this.nextRouteId(),
            kind: 'worktreeSettings',
            hostId: hId,
            projectPath: pPath,
            projectName: pName,
          });
        },
        onOpenArchived: (hId: string, pPath: string | null): void => this.openArchived(hId, pPath),
        onOpenBot: (hId: string, bId: string): void => this.openBot(hId, bId),
        onOpenTask: (hId: string, tId: string): void => this.openTask(hId, tId),
      });
    } else if (route.kind === 'archived') {
      ArchivedSessionsPage({
        store: this.store,
        initialHostId: route.hostId ?? null,
        initialProjectPath: route.projectPath ?? null,
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (sid: string): void => this.openSessionInStack(sid),
      });
    } else if (route.kind === 'worktreeSettings') {
      WorktreeSettingsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        projectPath: route.projectPath ?? '',
        projectName: route.projectName ?? '',
        palette: this.palette(),
        lang: this.strings().language,
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'search') {
      GlobalSearchPage({
        store: this.store,
        palette: this.palette(),
        strings: this.strings(),
        dark: this.isDark(),
        onCancel: (): void => { this.popRoute(); },
        onSession: (id: string, entryId: string): void => this.openSessionWithExternalPlan(id, entryId),
        onCreate: (): void => this.openNewSession(),
        onMarket: (hostId: string): void => {
          this.pushRoute({ id: this.nextRouteId(), kind: 'market', hostId });
        },
        onSettings: (sub: YouSubPage): void => this.openSettings(sub),
        onOpenRoutine: (hId: string, rId: string): void => this.openRoutine(hId, rId),
      });
    } else if (route.kind === 'market') {
      SearchMarketplace({
        store: this.store,
        palette: this.palette(),
        strings: this.strings(),
        hostId: route.hostId ?? '',
        initialSpace: route.marketSpace ?? 'discover',
        initialCategory: route.marketCategory ?? 'all',
        onBack: (): void => { this.popRoute(); },
        onOpenMcpServer: (hId: string, srvId: string): void => this.openMcpServer(hId, srvId),
        onOpenWorkflow: (hId: string, wfId: string): void => this.openWorkflowDetail(hId, wfId),
        onStartNewSession: (hId: string, prompt: string, projectPath?: string): void => {
          this.openNewSession(hId, projectPath, undefined, prompt);
        },
        onOpenSignIn: (): void => this.openSettings('none'),
      });
    } else if (route.kind === 'mcp_server') {
      McpServerPage({
        store: this.store,
        hostId: route.hostId ?? '',
        serverId: route.mcpServerId ?? '',
        palette: this.palette(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'subSessions') {
      SubSessionsPage({
        store: this.store, sessionId: route.sessionId!, palette: this.palette(),
        strings: this.strings(), isDark: this.isDark(),
        onBack: (): void => { this.popRoute(); },
        onCreate: (): void => this.openSubSessionPage(route.sessionId!, 'newSubSession'),
        onSelectSession: (id: string): void => this.openSessionInStack(id),
      });
    } else if (route.kind === 'newSubSession') {
      NewSubSessionPage({
        store: this.store, parentId: route.sessionId!, palette: this.palette(),
        strings: this.strings(), isDark: this.isDark(), topInset: this.topInset,
        onBack: (): void => { this.popRoute(); },
        onCreated: (id: string): void => {
          this.popRoute();
          this.openSessionInStack(id);
        },
      });
    } else if (route.kind === 'create') {
      NewSessionPage({
        hosts: this.store.hosts,
        store: this.store,
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: this.topInset,
        bottomInset: this.bottomInset,
        initialHostId: route.hostId ?? '',
        initialProjectPath: route.projectPath ?? '',
        initialNoProject: route.noProject === true,
        initialWorkflowId: route.workflowId ?? '',
        initialPrompt: route.initialPrompt ?? '',
        onBack: (): void => { this.popRoute(); },
        onCreated: (id: string): void => {
          // Replace the create route with the newly created session on the stack.
          const trimmed = this.navStack.slice(0, Math.max(0, this.navStack.length - 1));
          this.navStack = trimmed;
          this.openSessionInStack(id);
        },
        onCreatedTask: (hId: string, tId: string): void => {
          const trimmed = this.navStack.slice(0, Math.max(0, this.navStack.length - 1));
          this.navStack = trimmed;
          this.openTask(hId, tId);
        },
        onOpenWorkflowLibrary: (hId: string): void => this.openWorkflowLibrary(hId),
      });
    } else if (route.kind === 'hosts') {
      HostsView({
        isDark: this.isDark(),
        store: this.store,
        palette: this.palette(),
        strings: this.strings(),
        remoteAccessHostId: $hostsRemoteAccessHostId,
        onBack: (): void => {
          this.hostsRemoteAccessHostId = '';
          this.popRoute();
        },
        onOpenHost: (hId: string): void => this.openHostView(hId),
      });
    } else if (route.kind === 'host_view') {
      HostViewPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
        onNavigate: (dest: HostManageDestination, span?: RecordedSpan): void =>
          this.openHostManage(route.hostId ?? '', dest, span),
        onOpenAgent: (agentId: string): void => this.openHostAgentDetail(route.hostId ?? '', agentId),
      });
    } else if (route.kind === 'host_load') {
      HostLoadPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_diagnostics') {
      HostDiagnosticsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
        onOpenReport: (span?: RecordedSpan): void => this.openHostManage(route.hostId ?? '', 'report', span),
      });
    } else if (route.kind === 'host_report') {
      HostReportPage({
        store: this.store,
        hostId: route.hostId ?? '',
        recordedFrom: route.recordedFrom ?? 0,
        recordedTo: route.recordedTo ?? 0,
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_computer_use') {
      ComputerUsePage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_updates') {
      HostUpdatesPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_memory') {
      HostMemoryPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_agents') {
      HostAgentsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
        onOpenAgent: (agentId: string): void => this.openHostAgentDetail(route.hostId ?? '', agentId),
        onOpenHarnesses: (): void => this.openHostManage(route.hostId ?? '', 'harnesses'),
      });
    } else if (route.kind === 'host_agent_detail') {
      HostAgentDetailPage({
        store: this.store,
        hostId: route.hostId ?? '',
        agentId: route.agentId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_harnesses') {
      HostHarnessesPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_general') {
      HostGeneralSettingsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_sharing') {
      HostSharingSettingsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_own_relay') {
      HostOwnRelayPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_plugins') {
      HostPluginsSettingsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_remote_activity') {
      HostRemoteActivityPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
        onOpenOwnRelay: (): void => this.openHostManage(route.hostId ?? '', 'ownRelay'),
      });
    } else if (route.kind === 'host_notifications') {
      HostNotificationsSettingsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        isDark: this.isDark(),
        strings: this.strings(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_artifacts_permissions') {
      HostArtifactsPermissionsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        language: this.strings().language,
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'host_devices') {
      HostDevicesSettingsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        palette: this.palette(),
        language: this.strings().language,
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'overview') {
      OverviewPage({
        store: this.store,
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (sessionId: string): void => this.openSessionInStack(sessionId),
        onOpenTask: (hId: string, tId: string): void => this.openTask(hId, tId),
        onOpenDetail: (rowId: string, hId: string): void => this.openOverviewDetail(rowId, hId),
      });
    } else if (route.kind === 'overview_detail') {
      OverviewDetailPage({
        store: this.store,
        rowId: route.overviewRowId ?? '',
        hostId: route.hostId ?? '',
        topInset: 0,
        bottomInset: this.bottomInset,
        palette: this.palette(),
        lang: this.strings().language,
        isDark: this.isDark(),
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (sessionId: string): void => this.openSessionInStack(sessionId),
        onOpenTask: (hId: string, tId: string): void => this.openTask(hId, tId),
        onOpenDocument: (hId: string, artId: string, title: string): void =>
          this.openTaskDocument(hId, '', artId, 1, title, ''),
        onOpenLink: (url: string): void => { askLinkConfirmation(url); },
      });
    } else if (route.kind === 'bots_list') {
      Column() {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette().ink });
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(this.palette().subtle)
          .onClick((): void => { this.popRoute(); });

          Text(this.strings().tabBots)
            .fontSize(17)
            .fontWeight(600)
            .fontColor(this.palette().ink)
            .layoutWeight(1);

          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'plus', iconSize: 18, tint: this.palette().ink2 });
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(this.palette().subtle)
          .onClick((): void => this.openNewBotPage());
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 10 })
        .backgroundColor(this.palette().app)
        .border({ width: { bottom: 0.5 }, color: this.palette().lineSubtle })
        .alignItems(VerticalAlign.Center);

        BotsTabView({
          store: this.store,
          palette: this.palette(),
          strings: this.strings(),
          isDark: this.isDark(),
          bottomSpace: this.bottomInset + 24,
          createTrigger: this.botCreateTrigger,
          onOpenBot: (hostId: string, botId: string): void => this.openBot(hostId, botId),
          onOpenBotSettings: (hostId: string, botId: string, tab: BotSettingsTab): void =>
            this.openBotSettings(hostId, botId, tab),
          onNewBot: (hostId: string, prefill?: NewBotPrefill): void => this.openNewBotPage(hostId, prefill),
          onOpenSession: (fullSessionId: string): void => this.openSessionInStack(fullSessionId),
          onDockScroll: (): void => {},
        })
        .layoutWeight(1);
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette().app);
    } else if (route.kind === 'routine_detail') {
      RoutinePage({
        store: this.store,
        hostId: route.hostId ?? '',
        routineId: route.routineId ?? '',
        topInset: 0,
        bottomInset: this.bottomInset,
        palette: this.palette(),
        lang: this.strings().language,
        isDark: this.isDark(),
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (sid: string): void => this.openSessionInStack(sid),
        onDuplicate: (rt: Routine): void => this.openNewRoutine(undefined, rt),
      });
    } else if (route.kind === 'new_routine') {
      NewRoutinePage({
        store: this.store,
        template: route.routineTemplate,
        duplicateFrom: route.duplicateRoutine,
        topInset: 0,
        bottomInset: this.bottomInset,
        palette: this.palette(),
        lang: this.strings().language,
        onClose: (): void => { this.popRoute(); },
        onCreated: (rt: Routine): void => {
          const trimmed = this.navStack.slice(0, Math.max(0, this.navStack.length - 1));
          this.navStack = trimmed;
          this.openRoutine(rt.hostId, rt.id);
        },
      });
    } else if (route.kind === 'task_detail') {
      TaskScreen({
        store: this.store,
        hostId: route.hostId ?? '',
        taskId: route.taskId ?? '',
        topInset: 0,
        bottomInset: this.bottomInset,
        palette: this.palette(),
        lang: this.strings().language,
        isDark: this.isDark(),
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (sid: string): void => this.openSessionInStack(sid),
        onOpenDocument: (hId: string, tId: string, artId: string, ver: number, title: string, revId: string): void =>
          this.openTaskDocument(hId, tId, artId, ver, title, revId),
        onOpenLink: (url: string): void => { askLinkConfirmation(url); },
      });
    } else if (route.kind === 'task_document') {
      TaskDocumentScreen({
        store: this.store,
        hostId: route.hostId ?? '',
        taskId: route.taskId ?? '',
        artifactId: route.artifactId ?? '',
        version: route.docVersion ?? 1,
        docTitle: route.docTitle ?? '',
        reviewRoundId: route.reviewRoundId ?? '',
        topInset: 0,
        bottomInset: this.bottomInset,
        textSizeIndex: this.store.textSizeIndex,
        palette: this.palette(),
        lang: this.strings().language,
        isDark: this.isDark(),
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'workflow_library') {
      WorkflowLibraryPage({
        store: this.store,
        initialHostId: route.hostId ?? '',
        topInset: 0,
        bottomInset: this.bottomInset,
        palette: this.palette(),
        lang: this.strings().language,
        onBack: (): void => { this.popRoute(); },
        onOpenWorkflow: (hId: string, wfId: string): void => this.openWorkflowDetail(hId, wfId),
      });
    } else if (route.kind === 'workflow_detail') {
      WorkflowDetailPage({
        store: this.store,
        hostId: route.hostId ?? '',
        workflowId: route.workflowId ?? '',
        topInset: 0,
        bottomInset: this.bottomInset,
        palette: this.palette(),
        lang: this.strings().language,
        isDark: this.isDark(),
        onBack: (): void => { this.popRoute(); },
        onStartTask: (hId: string, wfId: string): void => this.openNewSession(hId, undefined, wfId),
      });
    } else if (route.kind === 'settings') {
      SettingsPage({
        isDark: this.isDark(),
        store: this.store,
        palette: this.palette(),
        strings: this.strings(),
        subPage: $settingsSubPage,
        onBack: (): void => { this.popRoute(); },
        onOpenHosts: (): void => this.openHosts(),
        onOpenHost: (hId: string): void => this.openHostView(hId),
        onAddComputer: (): void => { this.store.openPairingSheet(); },
        onOpenBots: (): void => this.openBotsList(),
        onOpenWorkflows: (): void => this.openWorkflowLibrary(),
      });
    } else if ((route.kind === 'bot' || route.kind === 'bot_hub') && route.botId !== undefined && route.botId.length > 0) {
      BotPage({
        store: this.store,
        hostId: route.hostId ?? '',
        botId: route.botId,
        palette: this.palette(),
        strings: this.strings(),
        showBackButton: true,
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onOpenChat: (hId: string, bId: string, cId: string, quote?: string): void =>
          this.openBotChat(hId, bId, cId, quote ?? ''),
        onOpenPanel: (hId: string, bId: string, tab: BotPanelTab): void => this.openBotPanel(hId, bId, tab),
        onOpenSettings: (hId: string, bId: string, tab: BotSettingsTab): void => this.openBotSettings(hId, bId, tab),
      });
    } else if (route.kind === 'bot_chat' && route.botId !== undefined && route.botId.length > 0) {
      BotChatPage({
        store: this.store,
        hostId: route.hostId ?? '',
        botId: route.botId,
        chatId: route.chatId ?? 'main',
        draftQuote: route.draftQuote ?? '',
        palette: this.palette(),
        strings: this.strings(),
        showBackButton: true,
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (fullSessionId: string): void => this.openSessionInStack(fullSessionId),
        onOpenBot: (hId: string, bId: string): void => this.openBot(hId, bId),
        onOpenBotChat: (hId: string, bId: string, cId: string, quote?: string): void =>
          this.openBotChat(hId, bId, cId, quote ?? ''),
        onOpenPanel: (hId: string, bId: string, tab: BotPanelTab): void => this.openBotPanel(hId, bId, tab),
        onOpenSettings: (hId: string, bId: string, tab: BotSettingsTab): void => this.openBotSettings(hId, bId, tab),
        onOpenNewBot: (hId: string, prefill: NewBotPrefill): void => this.openNewBotPage(hId, prefill),
        onOpenUsage: (hId: string): void => this.switchToUsageForHost(hId),
      });
    } else if (route.kind === 'bot_panel' && route.botId !== undefined && route.botId.length > 0) {
      BotPanelPage({
        store: this.store,
        hostId: route.hostId ?? '',
        botId: route.botId,
        tab: route.panelTab ?? 'tasks',
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (fid: string): void => this.openSessionInStack(fid),
        onOpenChat: (hId: string, bId: string, cId: string): void => this.openBotChat(hId, bId, cId),
        onOpenWorkRecord: (hId: string, bId: string): void => this.openBotWorkRecord(hId, bId),
        onOpenSettings: (hId: string, bId: string, tab: BotSettingsTab): void => this.openBotSettings(hId, bId, tab),
        onOpenHostMemory: (hId: string): void => this.openHostManage(hId, 'memory'),
      });
    } else if (route.kind === 'bot_work_record' && route.botId !== undefined && route.botId.length > 0) {
      BotWorkRecordPage({
        store: this.store,
        hostId: route.hostId ?? '',
        botId: route.botId,
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (fid: string): void => this.openSessionInStack(fid),
      });
    } else if (route.kind === 'bot_settings' && route.botId !== undefined && route.botId.length > 0) {
      BotSettingsPage({
        store: this.store,
        hostId: route.hostId ?? '',
        botId: route.botId,
        initialTab: route.settingsTab ?? 'brain',
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onDeleted: (): void => {
          // Pop back past the deleted Bot's routes
          const bid = route.botId;
          this.navStack = this.navStack.filter((r: NavRoute): boolean => r.botId !== bid);
          if (this.activeBotId === bid) {
            this.activeBotId = '';
            this.activeBotHostId = '';
          }
          this.store.closeSession();
        },
        onOpenChannel: (hId: string, bId: string, cKey: string): void => this.openBotChannelEntry(hId, bId, cKey),
        onOpenWebhook: (hId: string, bId: string, wId: string): void => this.openBotWebhook(hId, bId, wId),
        onOpenPanel: (hId: string, bId: string, tab: BotPanelTab): void => this.openBotPanel(hId, bId, tab),
        onOpenChat: (hId: string, bId: string, cId: string): void => this.openBotChat(hId, bId, cId),
        onOpenSession: (fid: string): void => this.openSessionInStack(fid),
        onOpenRoutine: (hId: string, rId: string): void => this.openRoutine(hId, rId),
      });
    } else if (route.kind === 'bot_channel_entry' && route.botId !== undefined && route.channelKey !== undefined) {
      BotChannelEntryPage({
        store: this.store,
        hostId: route.hostId ?? '',
        botId: route.botId,
        channelKey: route.channelKey,
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'bot_webhook' && route.botId !== undefined && route.webhookId !== undefined) {
      BotWebhookDetailPage({
        store: this.store,
        hostId: route.hostId ?? '',
        botId: route.botId,
        webhookId: route.webhookId,
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
      });
    } else if (route.kind === 'new_bot') {
      NewBotPage({
        store: this.store,
        initialHostId: route.hostId ?? '',
        prefill: route.newBotPrefill ?? null,
        palette: this.palette(),
        strings: this.strings(),
        isDark: this.isDark(),
        topInset: 0,
        onBack: (): void => { this.popRoute(); },
        onCreated: (hId: string, bId: string): void => {
          const trimmed = this.navStack.slice(0, Math.max(0, this.navStack.length - 1));
          this.navStack = trimmed;
          this.openBot(hId, bId);
        },
      });
    } else if (route.kind === 'session' && this.store.activeSessionId !== null) {
      SessionDetailPage({
        onSubSessions: (id: string, page: 'subSessions' | 'newSubSession'): void => this.openSubSessionPage(id, page),
        store: this.store,
        sessionId: this.store.activeSessionId,
        searchEntryId: route.entryId ?? '',
        palette: this.palette(),
        strings: this.strings(),
        showBackButton: true,
        isDark: this.isDark(),
        topInset: this.topInset,
        onBack: (): void => { this.popRoute(); },
        onOpenSession: (fullSessionId: string): void => this.openSessionInStack(fullSessionId),
        onOpenBot: (hId: string, bId: string): void => this.openBot(hId, bId),
        onOpenBotChat: (hId: string, bId: string, cId: string, quote?: string): void =>
          this.openBotChat(hId, bId, cId, quote ?? ''),
        onOpenBotTasks: (hId: string, bId: string): void => this.openBotPanel(hId, bId, 'tasks'),
        onOpenNewBot: (hId: string, prefill: NewBotPrefill): void => this.openNewBotPage(hId, prefill),
        onOpenRoutine: (hId: string, rId: string): void => this.openRoutine(hId, rId),
        onOpenTask: (hId: string, tId: string): void => this.openTask(hId, tId),
        onOpenTaskDocument: (hId: string, artId: string, ver: number, title: string): void =>
          this.openTaskDocument(hId, '', artId, ver, title, ''),
        onOpenUsage: (hId: string): void => this.switchToUsageForHost(hId),
        onOpenMcpServer: (hId: string, srvId: string): void => this.openMcpServer(hId, srvId),
        onManageMcp: (hId: string): void => this.openMcpManage(hId),
      });
    }
  }

  build() {
    // Outer edge-to-edge layer: the launch splash and dust canvas ignore content insets.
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
        } else if (this.topRoute() !== undefined && !this.isSplitLayout()) {
          ForEach(this.navStack.slice(this.navStack.length - 1), (route: NavRoute) => {
            this.ActiveNavRoute(route);
          }, (route: NavRoute): string => `${route.id}:${route.kind}`);
        } else if (this.isSplitLayout() && this.topRoute() !== undefined &&
          this.topRoute()!.kind !== 'session' && this.topRoute()!.kind !== 'bot' && this.topRoute()!.kind !== 'bot_hub') {
          ForEach(this.navStack.slice(this.navStack.length - 1), (route: NavRoute) => {
            this.ActiveNavRoute(route);
          }, (route: NavRoute): string => `${route.id}:${route.kind}`);
        } else if (this.isSplitLayout()) {
          Row() {
            Column() {
              this.MainTabs();
            }
            .width(360)
            .height('100%')
            .border({ width: { right: 1 }, color: this.palette().lineSubtle });

            Column() {
              if (this.activeBotId.length > 0 && this.topRoute()?.kind !== 'session') {
                BotPage({
                  store: this.store,
                  hostId: this.activeBotHostId,
                  botId: this.activeBotId,
                  palette: this.palette(),
                  strings: this.strings(),
                  showBackButton: false,
                  isDark: this.isDark(),
                  topInset: 0,
                  onOpenChat: (hId: string, bId: string, cId: string, quote?: string): void =>
                    this.openBotChat(hId, bId, cId, quote ?? ''),
                  onOpenPanel: (hId: string, bId: string, tab: BotPanelTab): void => this.openBotPanel(hId, bId, tab),
                  onOpenSettings: (hId: string, bId: string, tab: BotSettingsTab): void => this.openBotSettings(hId, bId, tab),
                });
              } else if (this.store.activeSessionId !== null) {
                SessionDetailPage({
                  onSubSessions: (id: string, page: 'subSessions' | 'newSubSession'): void => this.openSubSessionPage(id, page),
                  store: this.store,
                  sessionId: this.store.activeSessionId,
                  searchEntryId: this.topRoute()?.entryId ?? '',
                  palette: this.palette(),
                  strings: this.strings(),
                  showBackButton: this.navStack.length > 0,
                  isDark: this.isDark(),
                  topInset: this.topInset,
                  onBack: (): void => { this.popRoute(); },
                  onOpenSession: (fullSessionId: string): void => this.openSessionInStack(fullSessionId),
                  onOpenBot: (hId: string, bId: string): void => this.openBot(hId, bId),
                  onOpenBotChat: (hId: string, bId: string, cId: string, quote?: string): void =>
                    this.openBotChat(hId, bId, cId, quote ?? ''),
                  onOpenBotTasks: (hId: string, bId: string): void => this.openBotPanel(hId, bId, 'tasks'),
                  onOpenNewBot: (hId: string, prefill: NewBotPrefill): void => this.openNewBotPage(hId, prefill),
                  onOpenRoutine: (hId: string, rId: string): void => this.openRoutine(hId, rId),
                  onOpenTask: (hId: string, tId: string): void => this.openTask(hId, tId),
                  onOpenTaskDocument: (hId: string, artId: string, ver: number, title: string): void =>
                    this.openTaskDocument(hId, '', artId, ver, title, ''),
                  onOpenUsage: (hId: string): void => this.switchToUsageForHost(hId),
                  onOpenMcpServer: (hId: string, srvId: string): void => this.openMcpServer(hId, srvId),
                  onManageMcp: (hId: string): void => this.openMcpManage(hId),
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

        // Computer Picker modal sheet
        if (this.computerPickerOpen) {
          ComputerPickerSheet({
            store: this.store,
            palette: this.palette(),
            lang: this.strings().language,
            textSizeIndex: this.store.textSizeIndex,
            onDismiss: (): void => { this.computerPickerOpen = false; },
            onPickHost: (id: string | null): void => this.handlePickComputer(id),
            onOpenHost: (hId: string): void => this.openHostView(hId),
            onAddComputer: (): void => this.store.openPairingSheet(),
            onManageComputers: (): void => this.openHosts(),
          });
        }

        // Global RequestSheet swipeable pager modal
        if (this.store.requestSheetOpen) {
          RequestSheet({
            store: this.store,
            palette: this.palette(),
            lang: this.strings().language,
            textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark(),
            initialItemId: this.store.requestSheetStartId,
            scopeHostId: this.store.requestSheetScopeHostId,
            inboxFilter: this.store.requestSheetFilter,
            onDismiss: (): void => { this.store.closeRequestSheet(); },
            onOpenItem: (item: NeedItem): void => this.openNeedItem(item),
            onOpenSession: (fullSessionId: string): void => this.openSessionWithExternalPlan(fullSessionId),
          });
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
              bottomInset: this.bottomInset,
            });
          }
          .width('100%')
          .height('100%');
        }

        ToastOverlay({
          palette: this.palette(),
          textSizeIndex: this.store.textSizeIndex,
          bottomOffset: this.toastBottomOffset(),
        });

        LinkConfirmationOverlay({
          palette: this.palette(),
          language: this.strings().language,
          textSizeIndex: this.store.textSizeIndex,
        });
      }
      .width('100%')
      .height('100%')
      .padding(this.store.showsOnboarding ? 0 : { top: this.topInset })
      .backgroundColor(this.palette().app)
      .onAreaChange((_oldArea, newArea) => {
        if (typeof newArea.width === 'number') {
          this.viewportWidth = newArea.width;
        }
      });

      // Full-screen Dust-Dissolve particle canvas overlay (HitTestMode.None)
      RowDustOverlay();

      // 按需挂载的离屏行内 KaTeX 公式渲染宿主（首次出现行内公式时才加载 WebView）
      InlineMathHost();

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
      Stack({ alignContent: Alignment.Top }) {
        Stack({ alignContent: Alignment.Bottom }) {
          HdsTabs({ barPosition: BarPosition.End, index: this.currentTab, controller: this.tabsController }) {
            TabContent() {
              HomeSessionsTab({
                store: this.store,
                palette: this.palette(),
                strings: this.strings(),
                isDark: this.isDark(),
                topSpace: TAB_TOP_BAR_HEIGHT,
                bottomSpace: this.dockSpace(),
                scopeHostId: this.store.selectedHostId ?? '',
                onSelectSession: (sessionId: string): void => this.openSessionInStack(sessionId),
                onOpenTask: (hostId: string, taskId: string): void => this.openTask(hostId, taskId),
                onOpenProject: (hostId: string, projectPath: string | null): void => this.openProject(hostId, projectPath),
                onNewSessionInProject: (hostId: string, projectPath: string | null): void =>
                  this.openNewSession(hostId, projectPath),
                onOpenProjectPanel: (hostId: string, projectPath: string, panel: 'files' | 'changes' | 'artifacts'): void =>
                  this.openProjectPanel(hostId, projectPath, panel),
                onOpenArchived: (hostId: string | null): void => this.openArchived(hostId, null),
                onOpenHost: (hostId: string): void => this.openHostView(hostId),
                onAddComputer: (): void => this.store.openPairingSheet(),
                onOpenBots: (): void => this.openBotsList(),
                onOpenBot: (hostId: string, botId: string): void => this.openBot(hostId, botId),
                onOpenBotAction: (hostId: string, botId: string, action: 'new_chat' | 'tasks' | 'settings'): void => {
                  void this.handleHomeBotAction(hostId, botId, action);
                },
                onCreateBot: (hostId: string): void => this.openNewBotPage(hostId),
                onDockScroll: (delta: number, atTop: boolean): void => this.handleDockScroll(delta, atTop),
                onScrollStateChange: (scrolled: boolean): void => {
                  if (this.currentTab === 0) this.tabScrolled = scrolled;
                },
              });
            }
            .tabBar(this.DockItem(this.dockTabs()[0]))

            TabContent() {
              Column() {
                ArtifactsTabView({
                  dark: this.isDark(),
                  store: this.store,
                  palette: this.palette(),
                  strings: this.strings(),
                  bottomSpace: this.dockSpace() + this.store.requestBarHeight,
                  onDockScroll: (delta: number, atTop: boolean): void => this.handleDockScroll(delta, atTop),
                });
              }
              .width('100%')
              .height('100%')
              .padding({ top: TAB_TOP_BAR_HEIGHT });
            }
            .onWillShow(() => this.store.showArtifactLibrary(true))
            .onWillHide(() => this.store.showArtifactLibrary(false))
            .tabBar(this.DockItem(this.dockTabs()[1]))

            TabContent() {
              RoutinesTabView({
                store: this.store,
                palette: this.palette(),
                lang: this.strings().language,
                topSpace: TAB_TOP_BAR_HEIGHT + 10,
                bottomSpace: this.dockSpace() + this.store.requestBarHeight,
                onDockScroll: (delta: number, atTop: boolean): void => this.handleDockScroll(delta, atTop),
                onOpenRoutine: (rt: Routine): void => this.openRoutine(rt.hostId, rt.id),
                onOpenSession: (sid: string): void => this.openSessionInStack(sid),
                onNewRoutine: (tpl?: RoutineExample): void => this.openNewRoutine(tpl),
              });
            }
            .tabBar(this.DockItem(this.dockTabs()[2]))

            TabContent() {
              if (this.currentTab === 3) {
                Column() {
                  UsageTabView({
                    store: this.store,
                    palette: this.palette(),
                    strings: this.strings(),
                    bottomSpace: this.dockSpace() + this.store.requestBarHeight,
                    refreshRequest: this.usageRefresh,
                    onBusy: (busy: boolean) => { this.usageBusy = busy; },
                    onDockScroll: (delta: number, atTop: boolean): void => this.handleDockScroll(delta, atTop),
                    onOpenAgent: (hostId: string, agentId: string): void => this.openHostAgentDetail(hostId, agentId),
                  });
                }
                .width('100%')
                .height('100%')
                .padding({ top: TAB_TOP_BAR_HEIGHT });
              }
            }
            .tabBar(this.DockItem(this.dockTabs()[3]))
          }
          .barOverlap(true)
          .barHeight(DOCK_HEIGHT)
          .barFloatingStyle({
            barBottomMargin: this.bottomInset + 12,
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
            this.tabScrolled = false;
          })
          .width('100%')
          .height('100%');

          // Global floating Liquid Glass RequestBar directly above the bottom tab bar across every tab root
          Row() {
            RequestBar({
              store: this.store,
              palette: this.palette(),
              lang: this.strings().language,
              textSizeIndex: this.store.textSizeIndex,
              isDark: this.isDark(),
              onOpenSheet: (): void => {
                this.store.openRequestSheet();
              },
            });
          }
          .width('100%')
          .padding({ left: 14, right: 14, bottom: this.requestBarBottomMargin() })
          .hitTestBehavior(HitTestMode.Transparent);
        }
        .width('100%')
        .height('100%');

        // Unified scroll-reactive TabTopBar across all 4 tab roots
        TabTopBar({
          store: this.store,
          currentTab: this.currentTab,
          scrolled: this.tabScrolled,
          accountInitial: this.accountInitial(),
          accountAvatarUrl: this.accountAvatarUrl(),
          overviewCount: this.store.globalNeedItems().length,
          overviewReadyCount: this.store.overviewReadyCount(),
          usageBusy: this.usageRefreshing(),
          topInset: 0,
          palette: this.palette(),
          lang: this.strings().language,
          textSizeIndex: this.store.textSizeIndex,
          isDark: this.isDark(),
          onOpenSettings: (): void => this.openSettings(),
          onOpenComputerSheet: (): void => { this.computerPickerOpen = true; },
          onPickHost: (id: string | null): void => this.handlePickComputer(id),
          onAddComputer: (): void => this.store.openPairingSheet(),
          onManageComputers: (): void => this.openHosts(),
          onOpenOverview: (): void => this.pushRoute({ id: this.nextRouteId(), kind: 'overview' }),
          onOpenSearch: (): void => this.pushRoute({ id: this.nextRouteId(), kind: 'search' }),
          onNewBot: (): void => this.openNewBotPage(),
          onNewRoutine: (): void => this.openNewRoutine(),
          onRefreshUsage: (): void => {
            if (!this.usageRefreshing()) this.usageRefresh++;
          },
        });
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette().app);
    }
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
      this.openNewSession();
    });
  }

  @Builder
  private DockItem(tab: DockTab) {
    // Pending request counts live on the global floating RequestBar rather than bottom tab bar dots.
    Stack({ alignContent: Alignment.Center }) {
      KettuIcon({
        icon: tab.icon,
        iconSize: 23,
        tint: this.currentTab === tab.index ? this.palette().ink : this.palette().ink3,
      });
    }
    .width('100%')
    .height('100%')
    .accessibilityText(tab.label);
  }
}
