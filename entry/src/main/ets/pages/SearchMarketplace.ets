// Redesigned Marketplace home page for HarmonyOS:
// Two primary spaces (Discover & Installed) backed by HarmonyOS SegmentButton,
// account avatar entry to Your Page, use-based Discover sections, single-trust-signal rows (D2),
// pre-install item page, one-tap skill/workflow installs, and MCP/plugin/bundle install sheets.

import {
  ItemRestriction,
  SegmentButton,
  SegmentButtonOptions,
  SegmentButtonTextItem,
} from '@kit.ArkUI';
import {
  MARKETPLACE_CATEGORIES,
  MARKETPLACE_PRIMARY_SPACES,
  buildDiscoverSections,
  buildInstalledSummary,
  classifyMarketplaceInstallMode,
  computeAvatarInitial,
  computeDiscoverSearchCounts,
  countYourPageNeedsYou,
  filterDiscoverItems,
  filterInstalledItems,
  filterItemsByPublisher,
  formatCompactInstalls,
  formatDiscoverPublisherName,
  formatItemKindFull,
  isDiscoveryRowListedAsFound,
  isMarketplaceHostOnline,
  isVerifiedDiscoverItem,
  marketplaceReviewStatusLabel,
  mergeDiscoverItems,
  parseMarketplaceCommunityDirectory,
  parseMarketplaceMcpCatalog,
  parseMarketplacePublished,
  parseMarketplaceSkillsCatalog,
  resolveDiscoverTrustSignal,
  resolveMarketplaceHostId,
  resolveMarketplaceLocalizedText,
} from '@kettu/kit';
import type {
  DiscoverSearchCounts,
  DiscoverSectionGroup,
  DiscoverSectionId,
  HostSummary,
  MarketplaceCategory,
  MarketplaceDiscoverItem,
  MarketplaceInstalledItem,
  MarketplaceInstalledRawSources,
  MarketplaceInstalledSummary,
  MarketplacePrimarySpace,
  MarketplacePublishedItem,
  MarketplacePublishedResult,
  MarketplaceSpace,
  McpDiscoveryResult,
  McpDiscoveryRowFull,
  McpLibraryServer,
} from '@kettu/kit';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { MarketplaceInstallSheet } from '../components/MarketplaceInstallSheet';
import {
  MarketItemTile,
  MarketRadioDot,
  MarketStatusPill,
  MarketWarnTag,
  VerifiedBadge,
} from '../components/MarketplaceTiles';
import { McpAddSheet, McpConnectSheet, McpImportSheet } from '../components/McpImportSheet';
import { McpToolReviewSheet } from '../components/McpToolReviewSheet';
import { TurnDots } from '../components/TurnDots';
import { MarketplaceItemPage } from './MarketplaceItemPage';
import { accountSession } from '../state/AccountState';
import type { AppStore, HostEventUnsubscribe } from '../state/AppStore';
import type { HostWireEvent } from '../state/LiveSessions';
import { buildCommunityQueryParams } from '../state/MarketplaceProtocol';
import {
  parseMarketWireEvent,
  parseMcpDiscoveryResult,
  parseMcpLibraryServersFromSettings,
} from '../state/McpProtocol';
import {
  MarketplaceStrings,
  discoverSectionSubtitle,
  discoverSectionTitle,
  marketplaceCategoryLabel,
  marketplaceStrings,
} from '../theme/MarketplaceStrings';
import { DARK_PALETTE, ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';

interface MarketplaceRefreshParams {
  refresh?: boolean;
  cached?: boolean;
}

interface MarketplaceSearchParams {
  query: string;
}

interface PublisherViewTarget {
  handle: string;
  displayName: string;
  official: boolean;
}

function emptyInstalledSummary(): MarketplaceInstalledSummary {
  return buildInstalledSummary({});
}

@Component
export struct SearchMarketplace {
  @ObjectLink store: AppStore;
  @Prop @Watch('refreshSegmentOptions') palette: ThemePalette;
  @Prop @Watch('refreshSegmentOptions') strings: KettuStrings;
  hostId: string = '';
  initialSpace: MarketplaceSpace = 'discover';
  initialCategory: MarketplaceCategory = 'all';
  onBack: () => void = () => {};
  onOpenMcpServer: (hostId: string, serverId: string) => void = () => {};
  onOpenWorkflow: (hostId: string, workflowId: string) => void = () => {};
  onStartNewSession: (hostId: string, prompt: string, projectPath?: string) => void = () => {};
  onOpenSignIn: () => void = () => {};

  // Navigation & space state
  @State private activeHostId: string = '';
  @State private primarySpace: MarketplacePrimarySpace = 'discover';
  @State private segSelected: number[] = [0];
  @State private segOptions: SegmentButtonOptions = SegmentButtonOptions.tab({
    buttons: [{ text: 'Discover' }, { text: 'Installed' }] as ItemRestriction<SegmentButtonTextItem>,
  });
  @State private discoverCategory: MarketplaceCategory = 'all';
  @State private installedCategory: MarketplaceCategory = 'all';
  @State private query: string = '';

  // Sub-views (layered cleanly over the main view while keeping scroll & search intact)
  @State private selectedDiscoverItem: MarketplaceDiscoverItem | null = null;
  @State private expandedSectionId: DiscoverSectionId | null = null;
  @State private publisherTarget: PublisherViewTarget | null = null;
  @State private youPageOpen: boolean = false;

  // Discover state
  @State private discoverLoading: boolean = true;
  @State private discoverLoadingMore: boolean = false;
  @State private discoverFailed: boolean = false;
  @State private discoverSignedIn: boolean = true;
  @State private discoverNext: string | null = null;
  @State private communityYours: MarketplaceDiscoverItem[] = [];
  @State private communityItems: MarketplaceDiscoverItem[] = [];
  @State private skillsCatalogItems: MarketplaceDiscoverItem[] = [];
  @State private mcpCatalogItems: MarketplaceDiscoverItem[] = [];
  @State private remoteSearchItems: MarketplaceDiscoverItem[] = [];
  @State private mergedDiscoverItems: MarketplaceDiscoverItem[] = [];
  @State private remoteSearching: boolean = false;
  @State private oneTapInstallingId: string = '';

  // Installed state
  @State private installedLoading: boolean = true;
  @State private installedSummary: MarketplaceInstalledSummary = emptyInstalledSummary();
  @State private mcpLibraryServers: McpLibraryServer[] = [];
  @State private mcpDiscovery: McpDiscoveryResult = { servers: [], errors: [], notice: null };

  // Your Page / Published state
  @State private publishedLoading: boolean = true;
  @State private publishedFailed: boolean = false;
  @State private publishedResult: MarketplacePublishedResult | null = null;

  // Sheet states (each bound on its own zero-size anchor)
  @State private hostSheetOpen: boolean = false;
  @State private quickInstallOpen: boolean = false;
  @State private quickInstallItem: MarketplaceDiscoverItem | null = null;
  @State private addMcpOpen: boolean = false;
  @State private importMcpOpen: boolean = false;
  @State private reviewMcpOpen: boolean = false;
  @State private reviewServerId: string = '';
  @State private reviewServerName: string = '';
  @State private connectMcpOpen: boolean = false;
  @State private connectServerId: string = '';
  @State private connectServerName: string = '';

  private readonly categoryItems: MarketplaceCategory[] = MARKETPLACE_CATEGORIES.slice();
  private readonly primarySpaceItems: MarketplacePrimarySpace[] = MARKETPLACE_PRIMARY_SPACES.slice();
  private hostGeneration: number = 0;
  private discoverGeneration: number = 0;
  private searchGeneration: number = 0;
  private searchTimerId: number = -1;
  private unsubHostEvents: HostEventUnsubscribe | null = null;

  aboutToAppear(): void {
    this.activeHostId = resolveMarketplaceHostId(this.store.hosts, this.hostId);
    if (this.initialSpace === 'installed') {
      this.primarySpace = 'installed';
      this.segSelected = [1];
      this.installedCategory = this.initialCategory;
    } else if (this.initialSpace === 'published') {
      this.primarySpace = 'discover';
      this.segSelected = [0];
      this.youPageOpen = true;
    } else {
      this.primarySpace = 'discover';
      this.segSelected = [0];
      this.discoverCategory = this.initialCategory;
    }
    this.refreshSegmentOptions();

    this.unsubHostEvents = this.store.onHostEvent((hId: string, ev: HostWireEvent): void => {
      if (hId !== this.effectiveHostId()) return;
      const parsed = parseMarketWireEvent(ev.type, ev.raw);
      if (parsed !== null) {
        void this.loadInstalled(this.hostGeneration);
      }
    });
    void this.reloadAllSpaces();
  }

  aboutToDisappear(): void {
    this.hostGeneration++;
    this.discoverGeneration++;
    this.searchGeneration++;
    this.clearSearchTimer();
    if (this.unsubHostEvents !== null) {
      this.unsubHostEvents();
      this.unsubHostEvents = null;
    }
  }

  private clearSearchTimer(): void {
    if (this.searchTimerId >= 0) {
      clearTimeout(this.searchTimerId);
      this.searchTimerId = -1;
    }
  }

  private isDark(): boolean {
    return this.palette.app === DARK_PALETTE.app;
  }

  private ms(): MarketplaceStrings {
    return marketplaceStrings(this.strings.language);
  }

  private refreshSegmentOptions(): void {
    const ms = this.ms();
    const count = this.installedSummary.problemCount;
    const installedLabel = count > 0 ? `${ms.spaceInstalled} (${count})` : ms.spaceInstalled;
    this.segOptions = SegmentButtonOptions.tab({
      buttons: [
        { text: ms.spaceDiscover },
        { text: installedLabel },
      ] as ItemRestriction<SegmentButtonTextItem>,
      backgroundColor: this.palette.subtle,
      selectedBackgroundColor: this.palette.card,
      fontColor: this.palette.ink2,
      selectedFontColor: this.palette.ink,
      fontSize: scaledFont(14, this.store.textSizeIndex),
      selectedFontSize: scaledFont(14, this.store.textSizeIndex),
      fontWeight: FontWeight.Medium,
      selectedFontWeight: FontWeight.Medium,
    });
  }

  private selectPrimarySpace(next: MarketplacePrimarySpace): void {
    if (this.primarySpace === next) return;
    this.primarySpace = next;
    this.segSelected = [next === 'installed' ? 1 : 0];
  }

  private effectiveHostId(): string {
    return resolveMarketplaceHostId(
      this.store.hosts,
      this.activeHostId.length > 0 ? this.activeHostId : this.hostId,
    );
  }

  private currentHost(): HostSummary | undefined {
    const id = this.effectiveHostId();
    for (let i = 0; i < this.store.hosts.length; i++) {
      if (this.store.hosts[i].id === id) return this.store.hosts[i];
    }
    return undefined;
  }

  private currentHostName(): string {
    return this.currentHost()?.name ?? (this.strings.language === 'zh-CN' ? '未配对电脑' : 'No computer');
  }

  private isCurrentHostOnline(): boolean {
    return isMarketplaceHostOnline(this.currentHost());
  }

  private avatarInitial(): string {
    if (!this.discoverSignedIn && this.publishedResult !== null && !this.publishedResult.signedIn) {
      return '';
    }
    const pubHandle = this.publishedResult?.publisherHandle ?? null;
    const profile = accountSession.state.reading?.account;
    return computeAvatarInitial(profile?.name ?? null, pubHandle, profile?.email ?? null);
  }

  private youNeedsAttentionCount(): number {
    return countYourPageNeedsYou(this.publishedResult);
  }

  private foundElsewhereRows(): McpDiscoveryRowFull[] {
    return this.mcpDiscovery.servers.filter((row: McpDiscoveryRowFull): boolean => isDiscoveryRowListedAsFound(row));
  }

  private libraryServerById(serverId: string): McpLibraryServer | undefined {
    for (let i = 0; i < this.mcpLibraryServers.length; i++) {
      if (this.mcpLibraryServers[i].id === serverId) return this.mcpLibraryServers[i];
    }
    return undefined;
  }

  private async safeRequestHost(
    hostId: string,
    method: string,
    params: Object | null = null,
  ): Promise<Object | null> {
    try {
      return await this.store.requestHost(hostId, method, params);
    } catch {
      return null;
    }
  }

  private recomputeDiscoverItems(): void {
    const communityCombined = this.communityItems.concat(this.remoteSearchItems);
    this.mergedDiscoverItems = mergeDiscoverItems(
      this.communityYours,
      communityCombined,
      this.skillsCatalogItems,
      this.mcpCatalogItems,
      this.installedSummary.installedFingerprints,
    );
  }

  private selectHost(newHostId: string): void {
    this.hostSheetOpen = false;
    if (newHostId === this.activeHostId) return;
    this.activeHostId = newHostId;
    this.query = '';
    this.remoteSearchItems = [];
    this.clearSearchTimer();
    void this.reloadAllSpaces();
  }

  private async reloadAllSpaces(): Promise<void> {
    const targetHostId = this.effectiveHostId();
    if (targetHostId !== this.activeHostId) {
      this.activeHostId = targetHostId;
    }
    const gen = ++this.hostGeneration;
    this.discoverGeneration++;
    this.searchGeneration++;
    this.clearSearchTimer();

    this.communityYours = [];
    this.communityItems = [];
    this.skillsCatalogItems = [];
    this.mcpCatalogItems = [];
    this.remoteSearchItems = [];
    this.mergedDiscoverItems = [];
    this.discoverNext = null;
    this.discoverFailed = false;
    this.discoverSignedIn = true;
    this.installedSummary = emptyInstalledSummary();
    this.publishedResult = null;
    this.publishedFailed = false;
    this.refreshSegmentOptions();

    if (targetHostId.length === 0 || !this.isCurrentHostOnline()) {
      this.discoverLoading = false;
      this.installedLoading = false;
      this.publishedLoading = false;
      return;
    }

    await Promise.all([
      this.loadDiscover(null, gen),
      this.loadInstalled(gen),
      this.loadPublished(gen),
    ]);
  }

  private async loadDiscover(
    cursor: string | null = null,
    expectedHostGen: number = this.hostGeneration,
  ): Promise<void> {
    const targetHostId = this.effectiveHostId();
    if (targetHostId.length === 0 || !this.isCurrentHostOnline()) {
      this.discoverLoading = false;
      this.discoverLoadingMore = false;
      return;
    }

    const gen = ++this.discoverGeneration;
    if (cursor === null) {
      this.discoverLoading = true;
      this.discoverFailed = false;
      this.discoverNext = null;
    } else {
      this.discoverLoadingMore = true;
    }

    try {
      const communityParams = cursor === null
        ? buildCommunityQueryParams({ refresh: true })
        : buildCommunityQueryParams({ cursor });
      if (cursor === null) {
        const skillsParams: MarketplaceRefreshParams = { cached: true };
        const catalogParams: MarketplaceRefreshParams = { cached: true };
        const results = await Promise.all([
          this.safeRequestHost(targetHostId, 'market.community', communityParams),
          this.safeRequestHost(targetHostId, 'market.skills', skillsParams),
          this.safeRequestHost(targetHostId, 'market.catalog', catalogParams),
        ]);
        if (gen !== this.discoverGeneration || expectedHostGen !== this.hostGeneration) return;

        const dir = parseMarketplaceCommunityDirectory(results[0], null);
        const catalogSkills = parseMarketplaceSkillsCatalog(results[1]);
        const catalogMcp = parseMarketplaceMcpCatalog(results[2]);

        this.skillsCatalogItems = catalogSkills;
        this.mcpCatalogItems = catalogMcp;

        if (dir !== null) {
          this.communityYours = dir.yours;
          this.communityItems = dir.items;
          this.discoverSignedIn = dir.signedIn;
          this.discoverNext = dir.next;
          const totalLoaded = dir.yours.length + dir.items.length + catalogSkills.length + catalogMcp.length;
          this.discoverFailed = dir.error !== null && totalLoaded === 0;
        } else {
          this.communityYours = [];
          this.communityItems = [];
          this.discoverNext = null;
          this.discoverFailed = catalogSkills.length === 0 && catalogMcp.length === 0;
        }
        this.recomputeDiscoverItems();
      } else {
        const raw = await this.safeRequestHost(targetHostId, 'market.community', communityParams);
        if (gen !== this.discoverGeneration || expectedHostGen !== this.hostGeneration) return;
        const dir = parseMarketplaceCommunityDirectory(raw, cursor);
        if (dir === null) {
          this.discoverFailed = true;
          return;
        }
        const nextItems = this.communityItems.slice();
        for (let i = 0; i < dir.items.length; i++) {
          const item = dir.items[i];
          const exists = nextItems.some((existing: MarketplaceDiscoverItem): boolean => existing.id === item.id);
          if (!exists) nextItems.push(item);
        }
        this.communityItems = nextItems;
        this.discoverSignedIn = dir.signedIn;
        this.discoverNext = dir.next;
        this.discoverFailed = dir.error !== null && nextItems.length === 0;
        this.recomputeDiscoverItems();
      }
    } catch {
      if (gen === this.discoverGeneration && expectedHostGen === this.hostGeneration) {
        this.discoverFailed = true;
      }
    } finally {
      if (gen === this.discoverGeneration && expectedHostGen === this.hostGeneration) {
        this.discoverLoading = false;
        this.discoverLoadingMore = false;
      }
    }
  }

  private scheduleRemoteSearch(rawQuery: string): void {
    this.clearSearchTimer();
    const trimmed = rawQuery.trim();
    if (trimmed.length < 2) {
      this.searchGeneration++;
      this.remoteSearchItems = [];
      this.remoteSearching = false;
      this.recomputeDiscoverItems();
      return;
    }
    const targetHostId = this.effectiveHostId();
    if (targetHostId.length === 0 || !this.isCurrentHostOnline()) return;

    const gen = ++this.searchGeneration;
    const expectedHostGen = this.hostGeneration;
    this.searchTimerId = setTimeout((): void => {
      void this.runRemoteSearch(targetHostId, trimmed, gen, expectedHostGen);
    }, 320);
  }

  private async runRemoteSearch(
    targetHostId: string,
    trimmed: string,
    gen: number,
    expectedHostGen: number,
  ): Promise<void> {
    this.remoteSearching = true;
    try {
      const communityParams = buildCommunityQueryParams({ q: trimmed });
      const searchParams: MarketplaceSearchParams = { query: trimmed };
      const results = await Promise.all([
        this.safeRequestHost(targetHostId, 'market.community', communityParams),
        this.safeRequestHost(targetHostId, 'market.search', searchParams),
      ]);
      if (gen !== this.searchGeneration || expectedHostGen !== this.hostGeneration) return;

      const found: MarketplaceDiscoverItem[] = [];
      const dir = parseMarketplaceCommunityDirectory(results[0], null);
      if (dir !== null) {
        for (let i = 0; i < dir.items.length; i++) found.push(dir.items[i]);
      }
      const mcpResults = parseMarketplaceMcpCatalog(results[1]);
      for (let i = 0; i < mcpResults.length; i++) found.push(mcpResults[i]);
      this.remoteSearchItems = found;
      this.recomputeDiscoverItems();
    } finally {
      if (gen === this.searchGeneration && expectedHostGen === this.hostGeneration) {
        this.remoteSearching = false;
      }
    }
  }

  private async loadInstalled(expectedHostGen: number = this.hostGeneration): Promise<void> {
    const targetHostId = this.effectiveHostId();
    if (targetHostId.length === 0 || !this.isCurrentHostOnline()) {
      this.installedLoading = false;
      return;
    }
    this.installedLoading = true;
    try {
      const skillsParams: MarketplaceRefreshParams = { cached: true };
      const results = await Promise.all([
        this.safeRequestHost(targetHostId, 'settings.get', null),
        this.safeRequestHost(targetHostId, 'mcp.status', null),
        this.safeRequestHost(targetHostId, 'market.checks', null),
        this.safeRequestHost(targetHostId, 'market.connections', null),
        this.safeRequestHost(targetHostId, 'market.toolChanges', null),
        this.safeRequestHost(targetHostId, 'market.discoverMcp', null),
        this.safeRequestHost(targetHostId, 'plugins.list', null),
        this.safeRequestHost(targetHostId, 'market.skills', skillsParams),
        this.safeRequestHost(targetHostId, 'workflows.list', null),
        this.safeRequestHost(targetHostId, 'market.communityInstalled', null),
      ]);
      if (expectedHostGen !== this.hostGeneration) return;

      const sources: MarketplaceInstalledRawSources = {
        settings: results[0],
        mcpStatus: results[1],
        mcpChecks: results[2],
        connections: results[3],
        mcpToolChanges: results[4],
        mcpDiscovery: results[5],
        plugins: results[6],
        skills: results[7],
        workflows: results[8],
        communityInstalled: results[9],
      };
      this.installedSummary = buildInstalledSummary(sources);
      this.mcpLibraryServers = parseMcpLibraryServersFromSettings(results[0]);
      this.mcpDiscovery = parseMcpDiscoveryResult(results[5]);
      this.recomputeDiscoverItems();
      this.refreshSegmentOptions();
    } finally {
      if (expectedHostGen === this.hostGeneration) {
        this.installedLoading = false;
      }
    }
  }

  private async loadPublished(expectedHostGen: number = this.hostGeneration): Promise<void> {
    const targetHostId = this.effectiveHostId();
    if (targetHostId.length === 0 || !this.isCurrentHostOnline()) {
      this.publishedLoading = false;
      return;
    }
    this.publishedLoading = true;
    this.publishedFailed = false;
    try {
      const params: MarketplaceRefreshParams = { refresh: true };
      const raw = await this.safeRequestHost(targetHostId, 'market.published', params);
      if (expectedHostGen !== this.hostGeneration) return;
      const parsed = parseMarketplacePublished(raw);
      if (parsed === null) {
        this.publishedResult = null;
        this.publishedFailed = true;
      } else {
        this.publishedResult = parsed;
        this.publishedFailed = parsed.error !== null && parsed.items.length === 0 && parsed.drafts.length === 0;
      }
    } finally {
      if (expectedHostGen === this.hostGeneration) {
        this.publishedLoading = false;
      }
    }
  }

  private async handleRowQuickInstall(item: MarketplaceDiscoverItem): Promise<void> {
    if (item.installed) {
      this.openMatchingInstalledItem(item);
      return;
    }
    const mode = classifyMarketplaceInstallMode(item, null);
    const hostId = this.effectiveHostId();
    if (hostId.length === 0) return;
    const title = resolveMarketplaceLocalizedText(
      item.name,
      item.description,
      item.locales,
      this.strings.language,
    ).title;

    if (mode === 'one_tap_skill') {
      if (this.oneTapInstallingId.length > 0) return;
      this.oneTapInstallingId = item.id;
      try {
        const srcKind: 'catalog' | 'kettu' = item.source === 'community' ? 'kettu' : 'catalog';
        await this.store.installMarketSkill(hostId, srcKind, item.id, 'all');
        await this.loadInstalled(this.hostGeneration);
        this.store.showToast(
          this.ms().itemToastSkillInstalled
            .replace('{name}', title)
            .replace('{host}', this.currentHostName()),
        );
      } catch (err) {
        this.store.showToast(err instanceof Error ? err.message : String(err), '', undefined, 'alert');
      } finally {
        this.oneTapInstallingId = '';
      }
      return;
    }

    if (mode === 'one_tap_workflow') {
      if (this.oneTapInstallingId.length > 0) return;
      this.oneTapInstallingId = item.id;
      try {
        await this.store.addCommunityWorkflow(hostId, item.id, true);
        await this.loadInstalled(this.hostGeneration);
        this.store.showToast(
          this.ms().itemToastWorkflowInstalled
            .replace('{name}', title)
            .replace('{host}', this.currentHostName()),
        );
      } catch (err) {
        this.store.showToast(err instanceof Error ? err.message : String(err), '', undefined, 'alert');
      } finally {
        this.oneTapInstallingId = '';
      }
      return;
    }

    // MCP server / bundle / plugin opens the install sheet
    this.quickInstallItem = item;
    this.quickInstallOpen = true;
  }

  private openMatchingInstalledItem(item: MarketplaceDiscoverItem): void {
    const hId = this.effectiveHostId();
    if (item.kind === 'mcp') {
      const candidateId = item.source === 'community' ? `kettu:${item.id}` : item.id;
      const existing = this.libraryServerById(candidateId) ?? this.libraryServerById(item.id);
      if (existing !== undefined) {
        this.selectedDiscoverItem = null;
        this.onOpenMcpServer(hId, existing.id);
        return;
      }
    }
    this.selectedDiscoverItem = null;
    this.installedCategory = item.kind;
    this.selectPrimarySpace('installed');
  }

  private async toggleMcpLibraryServer(serverId: string, isOn: boolean): Promise<void> {
    const existing = this.libraryServerById(serverId);
    if (existing === undefined) return;
    const updated: McpLibraryServer = {
      id: existing.id,
      name: existing.name,
      title: existing.title,
      source: existing.source,
      version: existing.version,
      site: existing.site,
      spec: existing.spec,
      agents: existing.agents,
      on: isOn,
      run: existing.run,
      toolsOff: existing.toolsOff,
      projects: existing.projects,
      importedFrom: existing.importedFrom,
      raw: existing.raw,
    };
    try {
      await this.store.putMcpLibraryServers(this.effectiveHostId(), [updated]);
      await this.loadInstalled(this.hostGeneration);
    } catch (err) {
      this.store.showToast(err instanceof Error ? err.message : String(err), '', undefined, 'alert');
    }
  }

  private searchCounts(): DiscoverSearchCounts {
    return computeDiscoverSearchCounts(this.mergedDiscoverItems, this.query, this.strings.language);
  }

  private countForCategory(counts: DiscoverSearchCounts, cat: MarketplaceCategory): number {
    if (cat === 'all') return counts.all;
    if (cat === 'plugin') return counts.plugin;
    if (cat === 'skill') return counts.skill;
    if (cat === 'mcp') return counts.mcp;
    return counts.workflow;
  }

  private visibleSections(): DiscoverSectionGroup[] {
    return buildDiscoverSections(this.mergedDiscoverItems, this.discoverCategory);
  }

  private sectionById(id: DiscoverSectionId): DiscoverSectionGroup | null {
    const sections = this.visibleSections();
    for (let i = 0; i < sections.length; i++) {
      if (sections[i].id === id) return sections[i];
    }
    return null;
  }

  private isSearchActive(): boolean {
    return this.query.trim().length > 0;
  }

  private searchResultItems(): MarketplaceDiscoverItem[] {
    return filterDiscoverItems(
      this.mergedDiscoverItems,
      this.discoverCategory,
      this.query,
      this.strings.language,
    );
  }

  private isDiscoverItemInstalled(item: MarketplaceDiscoverItem): boolean {
    if (item.installed) return true;
    const fps = this.installedSummary.installedFingerprints;
    return fps.indexOf(item.id) >= 0 || fps.indexOf(`kettu:${item.id}`) >= 0;
  }

  private installedStatusLabel(item: MarketplaceInstalledItem): string {
    const ms = this.ms();
    if (item.status === 'ready') return ms.installedStatusReady;
    if (item.status === 'running') return ms.installedStatusRunning;
    if (item.status === 'needs_setup') return ms.installedStatusNeedsSetup;
    if (item.status === 'needs_sign_in') return ms.installedStatusNeedsSignIn;
    if (item.status === 'needs_review') return ms.installedStatusNeedsReview;
    if (item.status === 'update_available') return ms.installedStatusUpdateAvailable;
    if (item.status === 'error') return ms.installedStatusError;
    if (item.status === 'off') return ms.installedStatusOff;
    return ms.installedStatusExternal;
  }

  private installedStatusFg(item: MarketplaceInstalledItem): string {
    if (item.status === 'ready' || item.status === 'running') return this.palette.success;
    if (item.status === 'error') return this.palette.danger;
    if (item.status === 'needs_setup' || item.status === 'needs_sign_in' || item.status === 'needs_review') {
      return this.palette.att;
    }
    if (item.status === 'update_available') return this.palette.control;
    return this.palette.ink3;
  }

  private installedStatusBg(item: MarketplaceInstalledItem): string {
    if (item.status === 'ready' || item.status === 'running') return this.palette.successTint;
    if (item.status === 'error') return this.palette.dangerTint;
    if (item.status === 'needs_setup' || item.status === 'needs_sign_in' || item.status === 'needs_review') {
      return this.palette.attTint;
    }
    if (item.status === 'update_available') return this.palette.controlTint;
    return this.palette.subtle;
  }

  // MARK: - Top Navigation & Menus

  @Builder
  private InstalledAddMenu() {
    Menu() {
      MenuItem({ content: this.ms().installedAddMcp })
        .onClick((): void => {
          this.addMcpOpen = true;
        });
      MenuItem({ content: this.ms().installedAddImport })
        .onClick((): void => {
          this.importMcpOpen = true;
        });
    }
  }

  @Builder
  private TopBar() {
    Row({ space: 8 }) {
      Button({ type: ButtonType.Circle }) {
        KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
      }
      .width(40)
      .height(40)
      .backgroundColor(this.palette.card)
      .onClick((): void => this.onBack());

      Column({ space: 1 }) {
        Text(this.ms().pageTitle)
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);

        Row({ space: 3 }) {
          Text(this.currentHostName())
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          if (this.store.hosts.length >= 2) {
            KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink3 });
          }
        }
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          if (this.store.hosts.length >= 2) {
            this.hostSheetOpen = true;
          }
        });
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center);

      Row({ space: 8 }) {
        if (this.primarySpace === 'installed') {
          Button({ type: ButtonType.Circle }) {
            KettuIcon({ icon: 'plus', iconSize: 18, tint: this.palette.ink });
          }
          .width(40)
          .height(40)
          .backgroundColor(this.palette.card)
          .bindMenu(this.InstalledAddMenu);
        }

        // Account avatar button -> Your Page (with orange dot when Needs You > 0)
        Stack({ alignContent: Alignment.TopEnd }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.avatarInitial().length > 0) {
              Text(this.avatarInitial())
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF');
            } else {
              KettuIcon({ icon: 'user', iconSize: 18, tint: this.palette.ink2 });
            }
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor(this.avatarInitial().length > 0 ? this.palette.control : this.palette.card)
          .onClick((): void => {
            this.youPageOpen = true;
            void this.loadPublished(this.hostGeneration);
          });

          if (this.youNeedsAttentionCount() > 0) {
            Column()
              .width(10)
              .height(10)
              .borderRadius(5)
              .backgroundColor(this.palette.attDot)
              .border({ width: 1.5, color: this.palette.desk });
          }
        }
        .width(40)
        .height(40);
      }
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private SpaceSegmentBar() {
    Row() {
      WithTheme({ colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
        SegmentButton({
          options: this.segOptions,
          selectedIndexes: $segSelected,
          onItemClicked: (index: number): void => {
            const nextSpace = this.primarySpaceItems[index] ?? 'discover';
            this.selectPrimarySpace(nextSpace);
          },
        });
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 10 });
  }

  // MARK: - Unified Discover Row (D2 single trust signal)

  @Builder
  private DiscoverRow(item: MarketplaceDiscoverItem, kindFiltered: boolean) {
    Row({ space: 12 }) {
      MarketItemTile({
        kind: item.kind,
        iconDataUrl: item.iconDataUrl ?? '',
        siteUrl: item.websiteUrl ?? '',
        title: item.name,
        tileSize: 40,
        palette: this.palette,
      });

      Column({ space: 2 }) {
        Text(resolveMarketplaceLocalizedText(item.name, item.description, item.locales, this.strings.language).title)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });

        if (resolveMarketplaceLocalizedText(item.name, item.description, item.locales, this.strings.language).description.length > 0) {
          Text(resolveMarketplaceLocalizedText(item.name, item.description, item.locales, this.strings.language).description)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }

        // Single trust signal meta row (D2)
        Row({ space: 4 }) {
          if (formatDiscoverPublisherName(item).length > 0) {
            Text(formatDiscoverPublisherName(item))
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          if (isVerifiedDiscoverItem(item)) {
            VerifiedBadge({ badgeSize: 12, fillColor: this.palette.control });
          }
          if (!kindFiltered) {
            Text(`· ${formatItemKindFull(item.kind, this.strings.language)}`)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1);
          }
          if (resolveDiscoverTrustSignal(item).kind === 'installs' && item.installs !== null) {
            Text(`· ${formatCompactInstalls(item.installs, this.strings.language)}`)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1);
          }
        }
        .alignItems(VerticalAlign.Center);
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      Button(
        this.oneTapInstallingId === item.id
          ? this.ms().actionInstalling
          : (this.isDiscoverItemInstalled(item) ? `✓ ${this.ms().actionInstalled}` : this.ms().actionInstall),
      )
        .type(ButtonType.Capsule)
        .height(30)
        .padding({ left: 12, right: 12 })
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isDiscoverItemInstalled(item) ? this.palette.ink2 : this.palette.control)
        .backgroundColor(this.isDiscoverItemInstalled(item) ? this.palette.subtle : this.palette.controlTint)
        .enabled(this.oneTapInstallingId.length === 0)
        .onClick((): void => {
          void this.handleRowQuickInstall(item);
        });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      this.selectedDiscoverItem = item;
    });
  }

  // MARK: - Discover Space Body

  @Builder
  private DiscoverCategoryChips() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.categoryItems, (cat: MarketplaceCategory) => {
          Row() {
            Text(this.isSearchActive()
              ? `${marketplaceCategoryLabel(cat, this.ms())} (${this.countForCategory(this.searchCounts(), cat)})`
              : marketplaceCategoryLabel(cat, this.ms()))
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(
                this.discoverCategory === cat
                  ? '#FFFFFF'
                  : (this.isSearchActive() && this.countForCategory(this.searchCounts(), cat) === 0
                    ? this.palette.disabled
                    : this.palette.ink2),
              );
          }
          .height(32)
          .padding({ left: 14, right: 14 })
          .borderRadius(16)
          .backgroundColor(this.discoverCategory === cat ? this.palette.control : this.palette.card)
          .opacity(this.isSearchActive() && cat !== 'all' && this.countForCategory(this.searchCounts(), cat) === 0 ? 0.55 : 1)
          .onClick((): void => {
            if (this.isSearchActive() && cat !== 'all' && this.countForCategory(this.searchCounts(), cat) === 0) {
              return;
            }
            this.discoverCategory = cat;
          });
        }, (cat: MarketplaceCategory): string => cat);
      }
      .padding({ left: 16, right: 16 });
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .margin({ bottom: 12 });
  }

  @Builder
  private DiscoverSectionBlock(section: DiscoverSectionGroup) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(discoverSectionTitle(section.id, this.ms()))
            .fontSize(scaledFont(17, this.store.textSizeIndex))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.ink);
          Text(discoverSectionSubtitle(section.id, this.ms()))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);

        if (section.totalCount > section.previewLimit) {
          Row({ space: 2 }) {
            Text(this.ms().seeAll)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control);
            KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.control });
          }
          .alignItems(VerticalAlign.Center)
          .onClick((): void => {
            this.expandedSectionId = section.id;
          });
        }
      }
      .width('100%')
      .padding({ left: 4, right: 2 });

      Column({ space: 0 }) {
        ForEach(
          section.items.slice(0, section.previewLimit),
          (item: MarketplaceDiscoverItem, idx: number) => {
            if (idx > 0) {
              Column()
                .width('100%')
                .height(0.5)
                .backgroundColor(this.palette.lineSubtle)
                .margin({ left: 66 });
            }
            this.DiscoverRow(item, this.discoverCategory !== 'all');
          },
          (item: MarketplaceDiscoverItem): string => `${section.id}-${item.id}`,
        );
      }
      .width('100%')
      .borderRadius(20)
      .backgroundColor(this.palette.card)
      .clip(true);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private DiscoverSpaceBody() {
    Column({ space: 0 }) {
      // Capsule Search bar (40vp high, 20vp radius)
      Search({ value: this.query, placeholder: this.ms().searchDiscoverPlaceholder })
        .height(40)
        .backgroundColor(this.palette.card)
        .placeholderColor(this.palette.faint)
        .fontColor(this.palette.ink)
        .searchIcon({ color: this.palette.ink3 })
        .margin({ left: 16, right: 16, bottom: 10 })
        .onChange((val: string): void => {
          this.query = val;
          this.scheduleRemoteSearch(val);
        });

      this.DiscoverCategoryChips();

      if (this.discoverLoading && this.mergedDiscoverItems.length === 0) {
        Column({ space: 10 }) {
          TurnDots({ dotColor: this.palette.control });
        }
        .width('100%')
        .padding({ top: 64 })
        .alignItems(HorizontalAlign.Center)
        .layoutWeight(1);
      } else if (this.discoverFailed && this.mergedDiscoverItems.length === 0) {
        Column({ space: 12 }) {
          KettuIcon({ icon: 'alert', iconSize: 28, tint: this.palette.att });
          Text(this.ms().discoverLoadFailed)
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .textAlign(TextAlign.Center);
          Button(this.ms().discoverRetry)
            .type(ButtonType.Capsule)
            .height(36)
            .padding({ left: 18, right: 18 })
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette.control)
            .onClick((): void => {
              void this.loadDiscover(null, this.hostGeneration);
            });
        }
        .width('100%')
        .padding({ left: 28, right: 28, top: 64 })
        .alignItems(HorizontalAlign.Center)
        .layoutWeight(1);
      } else {
        Scroll() {
          Column({ space: 18 }) {
            if (!this.discoverSignedIn) {
              Row({ space: 10 }) {
                KettuIcon({ icon: 'info', iconSize: 16, tint: this.palette.control });
                Text(this.ms().publicReadOnlyBanner)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .layoutWeight(1)
                  .lineHeight(18);
              }
              .width('100%')
              .padding(12)
              .borderRadius(16)
              .backgroundColor(this.palette.card);
            }

            if (this.isSearchActive()) {
              // Search results view (d2-search)
              Row({ space: 8 }) {
                Text(this.searchResultItems().length === 1
                  ? this.ms().searchResultCountOne
                  : this.ms().searchResultCountMany.replace('{n}', String(this.searchResultItems().length)))
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink3)
                  .layoutWeight(1);
                if (this.remoteSearching) {
                  TurnDots({ dotColor: this.palette.control });
                }
              }
              .width('100%')
              .padding({ left: 4, right: 4 });

              if (this.searchResultItems().length === 0) {
                Column({ space: 10 }) {
                  KettuIcon({ icon: 'search', iconSize: 28, tint: this.palette.faint });
                  Text(this.ms().discoverNoMatches)
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink2);
                }
                .width('100%')
                .padding({ top: 36, bottom: 20 })
                .alignItems(HorizontalAlign.Center);
              } else {
                Column({ space: 0 }) {
                  ForEach(
                    this.searchResultItems(),
                    (item: MarketplaceDiscoverItem, idx: number) => {
                      if (idx > 0) {
                        Column()
                          .width('100%')
                          .height(0.5)
                          .backgroundColor(this.palette.lineSubtle)
                          .margin({ left: 66 });
                      }
                      this.DiscoverRow(item, this.discoverCategory !== 'all');
                    },
                    (item: MarketplaceDiscoverItem): string => `search-${item.id}`,
                  );
                }
                .width('100%')
                .borderRadius(20)
                .backgroundColor(this.palette.card)
                .clip(true);
              }

              // "Add manually..." search footer
              Row({ space: 10 }) {
                Text(this.ms().searchFooterPrompt)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .layoutWeight(1);
                Button(this.ms().searchFooterAddManually)
                  .type(ButtonType.Capsule)
                  .height(32)
                  .padding({ left: 14, right: 14 })
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control)
                  .backgroundColor(this.palette.controlTint)
                  .onClick((): void => {
                    this.addMcpOpen = true;
                  });
              }
              .width('100%')
              .padding(14)
              .borderRadius(20)
              .backgroundColor(this.palette.card)
              .alignItems(VerticalAlign.Center);
            } else {
              // Browse mode: optional Workflows explainer + honest use-based sections
              if (this.discoverCategory === 'workflow') {
                Row({ space: 12 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    KettuIcon({ icon: 'branch', iconSize: 18, tint: this.palette.success });
                  }
                  .width(36)
                  .height(36)
                  .borderRadius(10)
                  .backgroundColor(this.palette.successTint);

                  Column({ space: 3 }) {
                    Text(this.ms().workflowsExplainerTitle)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink);
                    Text(this.ms().workflowsExplainerBody)
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink2)
                      .lineHeight(18);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                }
                .width('100%')
                .padding(14)
                .borderRadius(20)
                .backgroundColor(this.palette.card)
                .alignItems(VerticalAlign.Top);
              }

              if (this.visibleSections().length === 0) {
                Column({ space: 10 }) {
                  KettuIcon({ icon: 'marketplace', iconSize: 28, tint: this.palette.faint });
                  Text(this.ms().discoverEmpty)
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink2);
                }
                .width('100%')
                .padding({ top: 48 })
                .alignItems(HorizontalAlign.Center);
              } else {
                ForEach(this.visibleSections(), (section: DiscoverSectionGroup) => {
                  this.DiscoverSectionBlock(section);
                }, (section: DiscoverSectionGroup): string => `${this.discoverCategory}-${section.id}`);

                if (this.discoverNext !== null) {
                  Row() {
                    if (this.discoverLoadingMore) {
                      TurnDots({ dotColor: this.palette.control });
                    } else {
                      Button(this.ms().loadMore)
                        .type(ButtonType.Capsule)
                        .height(36)
                        .padding({ left: 20, right: 20 })
                        .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.control)
                        .backgroundColor(this.palette.card)
                        .onClick((): void => {
                          if (this.discoverNext !== null) {
                            void this.loadDiscover(this.discoverNext, this.hostGeneration);
                          }
                        });
                    }
                  }
                  .width('100%')
                  .justifyContent(FlexAlign.Center)
                  .padding({ top: 4, bottom: 8 });
                }
              }
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 32 });
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off);
      }
    }
    .width('100%')
    .layoutWeight(1);
  }

  // MARK: - Installed Space Body (clean 20vp grouped cards; full rebuild continues in PR 2)

  @Builder
  private InstalledItemRow(item: MarketplaceInstalledItem) {
    Row({ space: 12 }) {
      MarketItemTile({
        kind: item.kind,
        iconDataUrl: item.iconDataUrl ?? '',
        title: item.name,
        builtIn: item.builtIn,
        tileSize: 40,
        palette: this.palette,
      });

      Column({ space: 3 }) {
        Text(item.name)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });

        if (item.isProblem === true) {
          MarketWarnTag({
            text: (item.attentionReason ?? item.statusDetail ?? '').length > 0
              ? (item.attentionReason ?? item.statusDetail ?? '')
              : this.installedStatusLabel(item),
            palette: this.palette,
            textSizeIndex: this.store.textSizeIndex,
          });
        } else {
          Row({ space: 6 }) {
            MarketStatusPill({
              label: this.installedStatusLabel(item),
              fgColor: this.installedStatusFg(item),
              bgColor: this.installedStatusBg(item),
              textSizeIndex: this.store.textSizeIndex,
            });
            if (item.toolCount !== null && item.toolCount > 0) {
              Text(`${item.toolCount} ${this.ms().installedToolsSuffix}`)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            } else if (item.stepCount !== null && item.stepCount > 0) {
              Text(`${item.stepCount} ${this.ms().installedStepsSuffix}`)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
          }
          .alignItems(VerticalAlign.Center);
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      if (item.kind === 'mcp' && !item.builtIn && item.external !== true && this.libraryServerById(item.id) !== undefined) {
        Toggle({ type: ToggleType.Switch, isOn: item.enabled })
          .selectedColor(this.palette.switchOn)
          .onChange((isOn: boolean): void => {
            if (isOn !== item.enabled) {
              void this.toggleMcpLibraryServer(item.id, isOn);
            }
          });
      } else {
        KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.ink3 });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      const hId = this.effectiveHostId();
      if (item.kind === 'mcp' && !item.builtIn && item.external !== true) {
        if (item.status === 'needs_sign_in') {
          this.connectServerId = item.id;
          this.connectServerName = item.name;
          this.connectMcpOpen = true;
        } else if (item.status === 'needs_review') {
          this.reviewServerId = item.id;
          this.reviewServerName = item.name;
          this.reviewMcpOpen = true;
        } else {
          this.onOpenMcpServer(hId, item.id);
        }
      } else if (item.kind === 'workflow') {
        this.onOpenWorkflow(hId, item.id);
      } else if (item.external === true && item.kind === 'mcp') {
        this.importMcpOpen = true;
      }
    });
  }

  @Builder
  private InstalledSpaceBody() {
    Column({ space: 0 }) {
      // Category filter row
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.categoryItems, (cat: MarketplaceCategory) => {
            Row() {
              Text(marketplaceCategoryLabel(cat, this.ms()))
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.installedCategory === cat ? '#FFFFFF' : this.palette.ink2);
            }
            .height(32)
            .padding({ left: 14, right: 14 })
            .borderRadius(16)
            .backgroundColor(this.installedCategory === cat ? this.palette.control : this.palette.card)
            .onClick((): void => {
              this.installedCategory = cat;
            });
          }, (cat: MarketplaceCategory): string => `inst-${cat}`);
        }
        .padding({ left: 16, right: 16 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ bottom: 12 });

      if (this.installedLoading && this.installedSummary.items.length === 0) {
        Column() {
          TurnDots({ dotColor: this.palette.control });
        }
        .width('100%')
        .padding({ top: 64 })
        .alignItems(HorizontalAlign.Center)
        .layoutWeight(1);
      } else {
        Scroll() {
          Column({ space: 16 }) {
            // Needs attention card (no left accent stripe)
            if (this.installedSummary.problemCount > 0) {
              Column({ space: 6 }) {
                Text(this.ms().installedNeedsAttentionTitle)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink3)
                  .padding({ left: 4 });
                Column({ space: 0 }) {
                  ForEach(
                    this.installedSummary.items.filter((it: MarketplaceInstalledItem): boolean => it.isProblem === true),
                    (item: MarketplaceInstalledItem, idx: number) => {
                      if (idx > 0) {
                        Column()
                          .width('100%')
                          .height(0.5)
                          .backgroundColor(this.palette.lineSubtle)
                          .margin({ left: 66 });
                      }
                      this.InstalledItemRow(item);
                    },
                    (item: MarketplaceInstalledItem): string => `prob-${item.kind}-${item.id}`,
                  );
                }
                .width('100%')
                .borderRadius(20)
                .backgroundColor(this.palette.card)
                .clip(true);
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start);
            }

            // Found elsewhere import card
            if (this.foundElsewhereRows().length > 0) {
              Row({ space: 12 }) {
                Column({ space: 2 }) {
                  Text(this.ms().installedMoreInAgentsTitle
                    .replace('{n}', String(this.foundElsewhereRows().length))
                    .replace('{agents}', this.currentHostName()))
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
                Button(this.ms().installedMoreInAgentsReview)
                  .type(ButtonType.Capsule)
                  .height(30)
                  .padding({ left: 14, right: 14 })
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control)
                  .backgroundColor(this.palette.controlTint)
                  .onClick((): void => {
                    this.importMcpOpen = true;
                  });
              }
              .width('100%')
              .padding(14)
              .borderRadius(20)
              .backgroundColor(this.palette.card)
              .alignItems(VerticalAlign.Center);
            }

            // Filtered installed items
            if (filterInstalledItems(this.installedSummary.items, this.installedCategory, '', this.strings.language).length === 0) {
              Column({ space: 12 }) {
                KettuIcon({ icon: 'marketplace', iconSize: 28, tint: this.palette.faint });
                Text(this.installedCategory === 'all'
                  ? this.ms().installedEmptyTitle.replace('{host}', this.currentHostName())
                  : this.ms().installedEmptyCategory)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink2)
                  .textAlign(TextAlign.Center);
                Button(this.ms().installedEmptyBrowseCta)
                  .type(ButtonType.Capsule)
                  .height(38)
                  .padding({ left: 20, right: 20 })
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .backgroundColor(this.palette.control)
                  .onClick((): void => this.selectPrimarySpace('discover'));
              }
              .width('100%')
              .padding({ left: 24, right: 24, top: 44 })
              .alignItems(HorizontalAlign.Center);
            } else {
              Column({ space: 0 }) {
                ForEach(
                  filterInstalledItems(this.installedSummary.items, this.installedCategory, '', this.strings.language),
                  (item: MarketplaceInstalledItem, idx: number) => {
                    if (idx > 0) {
                      Column()
                        .width('100%')
                        .height(0.5)
                        .backgroundColor(this.palette.lineSubtle)
                        .margin({ left: 66 });
                    }
                    this.InstalledItemRow(item);
                  },
                  (item: MarketplaceInstalledItem): string => `inst-${item.kind}-${item.id}`,
                );
              }
              .width('100%')
              .borderRadius(20)
              .backgroundColor(this.palette.card)
              .clip(true);
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 32 });
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off);
      }
    }
    .width('100%')
    .layoutWeight(1);
  }

  // MARK: - Sub-views: Section "See all", Publisher list, and Your Page preview

  @Builder
  private SectionSeeAllView(section: DiscoverSectionGroup) {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
        }
        .width(40)
        .height(40)
        .backgroundColor(this.palette.card)
        .onClick((): void => {
          this.expandedSectionId = null;
        });

        Text(discoverSectionTitle(section.id, this.ms()))
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1);

        Column().width(40).height(40);
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center);

      Scroll() {
        Column({ space: 0 }) {
          ForEach(section.items, (item: MarketplaceDiscoverItem, idx: number) => {
            if (idx > 0) {
              Column()
                .width('100%')
                .height(0.5)
                .backgroundColor(this.palette.lineSubtle)
                .margin({ left: 66 });
            }
            this.DiscoverRow(item, this.discoverCategory !== 'all');
          }, (item: MarketplaceDiscoverItem): string => `all-${section.id}-${item.id}`);
        }
        .width('100%')
        .borderRadius(20)
        .backgroundColor(this.palette.card)
        .clip(true)
        .margin({ left: 16, right: 16, top: 6, bottom: 32 });
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }

  @Builder
  private PublisherListView(target: PublisherViewTarget) {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
        }
        .width(40)
        .height(40)
        .backgroundColor(this.palette.card)
        .onClick((): void => {
          this.publisherTarget = null;
        });

        Row({ space: 5 }) {
          Text(target.displayName)
            .fontSize(scaledFont(17, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1);
          if (target.official) {
            VerifiedBadge({ badgeSize: 14, fillColor: this.palette.control });
          }
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center);

        Column().width(40).height(40);
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center);

      Scroll() {
        Column({ space: 0 }) {
          if (filterItemsByPublisher(this.mergedDiscoverItems, target.handle, this.strings.language).length === 0) {
            Text(this.ms().publisherEmpty)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .padding(24)
              .textAlign(TextAlign.Center)
              .width('100%');
          } else {
            ForEach(
              filterItemsByPublisher(this.mergedDiscoverItems, target.handle, this.strings.language),
              (item: MarketplaceDiscoverItem, idx: number) => {
                if (idx > 0) {
                  Column()
                    .width('100%')
                    .height(0.5)
                    .backgroundColor(this.palette.lineSubtle)
                    .margin({ left: 66 });
                }
                this.DiscoverRow(item, false);
              },
              (item: MarketplaceDiscoverItem): string => `pub-${item.id}`,
            );
          }
        }
        .width('100%')
        .borderRadius(20)
        .backgroundColor(this.palette.card)
        .clip(true)
        .margin({ left: 16, right: 16, top: 6, bottom: 32 });
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }

  @Builder
  private YourPagePreview() {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle }) {
          KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
        }
        .width(40)
        .height(40)
        .backgroundColor(this.palette.card)
        .onClick((): void => {
          this.youPageOpen = false;
        });

        Text(this.ms().youPageTitle)
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .layoutWeight(1)
          .textAlign(TextAlign.Center);

        Column().width(40).height(40);
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center);

      if (this.publishedLoading && this.publishedResult === null) {
        Column() {
          TurnDots({ dotColor: this.palette.control });
        }
        .width('100%')
        .padding({ top: 64 })
        .alignItems(HorizontalAlign.Center)
        .layoutWeight(1);
      } else if (this.publishedResult !== null && !this.publishedResult.signedIn) {
        Scroll() {
          Column({ space: 14 }) {
            Column({ space: 10 }) {
              Text(this.ms().publishedSignInTitle)
                .fontSize(scaledFont(20, this.store.textSizeIndex))
                .fontWeight(FontWeight.Bold)
                .fontColor(this.palette.ink);
              Text(this.ms().publishedSignInBody)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .lineHeight(20);
              Button(this.ms().youSignInAction)
                .type(ButtonType.Capsule)
                .width('100%')
                .height(40)
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .backgroundColor(this.palette.control)
                .onClick((): void => this.onOpenSignIn());
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(18)
            .borderRadius(20)
            .backgroundColor(this.palette.card);

            Column({ space: 10 }) {
              Text(`• ${this.ms().publishedBenefitPublic}`)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2);
              Text(`• ${this.ms().publishedBenefitPrivate}`)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2);
              Text(`• ${this.ms().publishedBenefitReview}`)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2);
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(16)
            .borderRadius(20)
            .backgroundColor(this.palette.card);
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 32 });
        }
        .layoutWeight(1);
      } else {
        Scroll() {
          Column({ space: 14 }) {
            if (this.publishedResult !== null && this.publishedResult.items.length > 0) {
              Column({ space: 0 }) {
                ForEach(this.publishedResult.items, (pub: MarketplacePublishedItem, idx: number) => {
                  if (idx > 0) {
                    Column()
                      .width('100%')
                      .height(0.5)
                      .backgroundColor(this.palette.lineSubtle)
                      .margin({ left: 66 });
                  }
                  Row({ space: 12 }) {
                    MarketItemTile({
                      kind: pub.kind,
                      title: pub.name,
                      tileSize: 40,
                      palette: this.palette,
                    });
                    Column({ space: 3 }) {
                      Text(pub.name)
                        .fontSize(scaledFont(15, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                        .maxLines(1);
                      Text(`${formatItemKindFull(pub.kind, this.strings.language)} · ${marketplaceReviewStatusLabel(pub.reviewStatus, this.strings.language)}`)
                        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3);
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1);
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 12, bottom: 12 });
                }, (pub: MarketplacePublishedItem): string => pub.id);
              }
              .width('100%')
              .borderRadius(20)
              .backgroundColor(this.palette.card)
              .clip(true);
            } else {
              Column({ space: 8 }) {
                Text(this.ms().publishedEmpty)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink2);
                Text(this.ms().publishedEmptyHint)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .textAlign(TextAlign.Center);
              }
              .width('100%')
              .padding({ left: 24, right: 24, top: 48 })
              .alignItems(HorizontalAlign.Center);
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 32 });
        }
        .layoutWeight(1);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }

  // MARK: - Sheet Builders

  @Builder
  private HostSheetBuilder() {
    Column({ space: 0 }) {
      Row() {
        Text(this.ms().chooseHostTitle)
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Button({ type: ButtonType.Circle }) {
          KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink2 });
        }
        .width(34)
        .height(34)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => {
          this.hostSheetOpen = false;
        });
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 16, bottom: 12 });

      Column({ space: 0 }) {
        ForEach(this.store.hosts, (host: HostSummary, idx: number) => {
          if (idx > 0) {
            Column()
              .width('100%')
              .height(0.5)
              .backgroundColor(this.palette.lineSubtle)
              .margin({ left: 16 });
          }
          Row({ space: 12 }) {
            HostIcon({ iconSize: 20, tint: this.palette.ink2 });
            Column({ space: 2 }) {
              Text(host.name)
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              Text(isMarketplaceHostOnline(host) ? this.ms().hostOnline : this.ms().hostOffline)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(isMarketplaceHostOnline(host) ? this.palette.online : this.palette.ink3);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
            MarketRadioDot({ selected: host.id === this.effectiveHostId(), palette: this.palette });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 13, bottom: 13 })
          .onClick((): void => this.selectHost(host.id));
        }, (host: HostSummary): string => host.id);
      }
      .width('100%')
      .borderRadius(20)
      .backgroundColor(this.palette.card)
      .clip(true)
      .margin({ left: 16, right: 16, bottom: 24 });
    }
    .width('100%')
    .backgroundColor(this.palette.desk);
  }

  @Builder
  private QuickInstallSheetBuilder() {
    if (this.quickInstallItem !== null) {
      MarketplaceInstallSheet({
        store: this.store,
        item: this.quickInstallItem,
        detail: null,
        mode: classifyMarketplaceInstallMode(this.quickInstallItem, null),
        initialHostId: this.effectiveHostId(),
        palette: this.palette,
        lang: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        onInstalled: (): void => {
          void this.loadInstalled(this.hostGeneration);
        },
        onTryInSession: (targetHostId: string, prompt: string): void => {
          this.onStartNewSession(targetHostId, prompt);
        },
        onClose: (): void => {
          this.quickInstallOpen = false;
          this.quickInstallItem = null;
        },
      });
    }
  }

  @Builder
  private AddMcpSheetBuilder() {
    McpAddSheet({
      store: this.store,
      hostId: this.effectiveHostId(),
      palette: this.palette,
      lang: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onAdded: (): void => {
        void this.loadInstalled(this.hostGeneration);
      },
      onClose: (): void => {
        this.addMcpOpen = false;
      },
    });
  }

  @Builder
  private ImportMcpSheetBuilder() {
    McpImportSheet({
      store: this.store,
      hostId: this.effectiveHostId(),
      rows: this.foundElsewhereRows(),
      palette: this.palette,
      lang: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onImported: (): void => {
        void this.loadInstalled(this.hostGeneration);
      },
      onClose: (): void => {
        this.importMcpOpen = false;
      },
    });
  }

  @Builder
  private ReviewMcpSheetBuilder() {
    McpToolReviewSheet({
      store: this.store,
      hostId: this.effectiveHostId(),
      serverId: this.reviewServerId,
      serverName: this.reviewServerName,
      palette: this.palette,
      lang: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onAccepted: (): void => {
        void this.loadInstalled(this.hostGeneration);
      },
      onClose: (): void => {
        this.reviewMcpOpen = false;
      },
    });
  }

  @Builder
  private ConnectMcpSheetBuilder() {
    McpConnectSheet({
      store: this.store,
      hostId: this.effectiveHostId(),
      serverId: this.connectServerId,
      serverName: this.connectServerName,
      palette: this.palette,
      lang: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onConnected: (): void => {
        void this.loadInstalled(this.hostGeneration);
      },
      onClose: (): void => {
        this.connectMcpOpen = false;
      },
    });
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.selectedDiscoverItem !== null) {
        MarketplaceItemPage({
          store: this.store,
          item: this.selectedDiscoverItem,
          hostId: this.effectiveHostId(),
          installed: this.isDiscoverItemInstalled(this.selectedDiscoverItem),
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          onBack: (): void => {
            this.selectedDiscoverItem = null;
          },
          onSelectHost: (hId: string): void => this.selectHost(hId),
          onInstalledChanged: (): void => {
            void this.loadInstalled(this.hostGeneration);
          },
          onOpenInstalledItem: (it: MarketplaceDiscoverItem): void => this.openMatchingInstalledItem(it),
          onOpenPublisher: (handle: string, displayName: string, official: boolean): void => {
            this.selectedDiscoverItem = null;
            this.publisherTarget = { handle, displayName, official };
          },
          onTryInSession: (targetHostId: string, prompt: string): void => {
            this.selectedDiscoverItem = null;
            this.onStartNewSession(targetHostId, prompt);
          },
        });
      } else if (this.publisherTarget !== null) {
        this.PublisherListView(this.publisherTarget);
      } else if (this.expandedSectionId !== null && this.sectionById(this.expandedSectionId) !== null) {
        this.SectionSeeAllView(this.sectionById(this.expandedSectionId) as DiscoverSectionGroup);
      } else if (this.youPageOpen) {
        this.YourPagePreview();
      } else {
        Column({ space: 0 }) {
          this.TopBar();

          if (this.store.hosts.length === 0) {
            Column({ space: 12 }) {
              KettuIcon({ icon: 'computer', iconSize: 32, tint: this.palette.faint });
              Text(this.ms().noHostPaired)
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .textAlign(TextAlign.Center);
            }
            .width('100%')
            .padding({ left: 28, right: 28, top: 80 })
            .alignItems(HorizontalAlign.Center)
            .layoutWeight(1);
          } else {
            this.SpaceSegmentBar();
            if (this.primarySpace === 'discover') {
              this.DiscoverSpaceBody();
            } else {
              this.InstalledSpaceBody();
            }
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.desk);
      }

      // Separate zero-size sheet anchors
      Column().width(0).height(0).bindSheet($$this.hostSheetOpen, this.HostSheetBuilder, {
        height: SheetSize.FIT_CONTENT,
        showClose: false,
        backgroundColor: this.palette.desk,
      });
      Column().width(0).height(0).bindSheet($$this.quickInstallOpen, this.QuickInstallSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: false,
        backgroundColor: this.palette.desk,
      });
      Column().width(0).height(0).bindSheet($$this.addMcpOpen, this.AddMcpSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: false,
        backgroundColor: this.palette.desk,
      });
      Column().width(0).height(0).bindSheet($$this.importMcpOpen, this.ImportMcpSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: false,
        backgroundColor: this.palette.desk,
      });
      Column().width(0).height(0).bindSheet($$this.reviewMcpOpen, this.ReviewMcpSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: false,
        backgroundColor: this.palette.desk,
      });
      Column().width(0).height(0).bindSheet($$this.connectMcpOpen, this.ConnectMcpSheetBuilder, {
        height: SheetSize.MEDIUM,
        showClose: false,
        backgroundColor: this.palette.desk,
      });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
