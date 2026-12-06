// Marketplace v2 主页：与桌面 / iOS / Android 保持 Discover / Installed / Published 三空间信息架构统一。
// 支持多主机切换、公开只读浏览、本地化展示、Installed 多 RPC 优雅降级聚合、Kettu 内置 MCP 置顶以及 Published 审核状态跟踪。

import {
  MARKETPLACE_CATEGORIES,
  MARKETPLACE_SPACES,
  buildInstalledSummary,
  filterDiscoverItems,
  filterInstalledItems,
  filterPublishedItems,
  formatAttentionBannerText,
  formatDiscoverFactLine,
  isDiscoveryRowListedAsFound,
  isMarketplaceHostOnline,
  marketplaceKindLabel,
  marketplaceReviewStatusLabel,
  mcpTerminalSwitchDisabled,
  mergeDiscoverItems,
  parseMarketplaceCommunityDirectory,
  parseMarketplaceMcpCatalog,
  parseMarketplacePublished,
  parseMarketplaceSkillsCatalog,
  resolveMarketplaceHostId,
  resolveMarketplaceLocalizedText,
  terminalTargetDisplayName,
} from '@kettu/kit';
import type {
  HostSummary,
  MarketplaceCategory,
  MarketplaceDiscoverItem,
  MarketplaceInstalledItem,
  MarketplaceInstalledRawSources,
  MarketplaceInstalledStatus,
  MarketplaceInstalledSummary,
  MarketplaceItemKind,
  MarketplaceLocalizedText,
  MarketplacePublishedItem,
  MarketplacePublishedResult,
  MarketplaceReviewStatus,
  MarketplaceSpace,
  McpDiscoveryResult,
  McpDiscoveryRowFull,
  McpLibraryServer,
  McpTerminalRow,
} from '@kettu/kit';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { McpAddSheet, McpConnectSheet, McpImportSheet } from '../components/McpImportSheet';
import { McpTerminalSheet, McpTerminalSheetMode } from '../components/McpTerminalSheet';
import { McpToolReviewSheet } from '../components/McpToolReviewSheet';
import { TurnDots } from '../components/TurnDots';
import type { AppStore, HostEventUnsubscribe } from '../state/AppStore';
import type { HostWireEvent } from '../state/LiveSessions';
import {
  parseMarketWireEvent,
  parseMcpDiscoveryResult,
  parseMcpLibraryServersFromSettings,
  parseMcpTerminalRows,
} from '../state/McpProtocol';
import { mcpStrings, McpStrings } from '../theme/McpStrings';
import {
  MarketplaceStrings,
  marketplaceCategoryLabel,
  marketplaceKindIcon,
  marketplaceSpaceLabel,
  marketplaceStrings,
} from '../theme/MarketplaceStrings';
import { DARK_PALETTE, ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';

/** 社区目录查询参数（支持刷新、分页游标与搜索词） */
interface MarketplaceCommunityParams {
  cursor?: string;
  refresh?: boolean;
  query?: string;
}

/** 目录刷新参数 */
interface MarketplaceRefreshParams {
  refresh?: boolean;
  cached?: boolean;
}

/** MCP Registry 搜索参数 */
interface MarketplaceSearchParams {
  query: string;
}

/** 空的已安装聚合初始状态 */
function emptyInstalledSummary(): MarketplaceInstalledSummary {
  return buildInstalledSummary({});
}

@Component
export struct SearchMarketplace {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  hostId: string = '';
  initialSpace: MarketplaceSpace = 'discover';
  initialCategory: MarketplaceCategory = 'all';
  onBack: () => void = () => {};
  onOpenMcpServer: (hostId: string, serverId: string) => void = () => {};

  /** 当前选中的主机 ID（配对多台主机时允许在顶栏自由切换） */
  @State private activeHostId: string = '';
  /** 当前顶层空间：discover / installed / published */
  @State private space: MarketplaceSpace = 'discover';
  /** Discover 二级品类筛选 */
  @State private discoverCategory: MarketplaceCategory = 'all';
  /** Installed 二级品类筛选 */
  @State private installedCategory: MarketplaceCategory = 'all';
  /** 顶部搜索关键词 */
  @State private query: string = '';
  @State private searchFocused: boolean = false;

  /** Discover 状态 */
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

  /** Installed 状态 */
  @State private installedLoading: boolean = true;
  @State private installedSummary: MarketplaceInstalledSummary = emptyInstalledSummary();
  @State private mcpLibraryServers: McpLibraryServer[] = [];
  @State private mcpDiscovery: McpDiscoveryResult = { servers: [], errors: [], notice: null };
  @State private mcpTerminalRows: McpTerminalRow[] = [];

  /** Published 状态 */
  @State private publishedLoading: boolean = true;
  @State private publishedFailed: boolean = false;
  @State private publishedResult: MarketplacePublishedResult | null = null;

  /** 弹层状态（主机切换与条目详情分离绑定，避免同节点双 bindSheet 冲突） */
  @State private hostSheetOpen: boolean = false;
  @State private detailOpen: boolean = false;
  @State private detailDiscover: MarketplaceDiscoverItem | null = null;
  @State private detailInstalled: MarketplaceInstalledItem | null = null;
  @State private detailPublished: MarketplacePublishedItem | null = null;
  @State private addMcpOpen: boolean = false;
  @State private importMcpOpen: boolean = false;
  @State private reviewMcpOpen: boolean = false;
  @State private reviewServerId: string = '';
  @State private reviewServerName: string = '';
  @State private connectMcpOpen: boolean = false;
  @State private connectServerId: string = '';
  @State private connectServerName: string = '';
  @State private terminalSyncOpen: boolean = false;
  @State private terminalSyncTarget: string = '';
  @State private terminalSyncMode: McpTerminalSheetMode = 'on';

  private readonly searchController: SearchController = new SearchController();
  private readonly spaceItems: MarketplaceSpace[] = MARKETPLACE_SPACES.slice();
  private readonly categoryItems: MarketplaceCategory[] = MARKETPLACE_CATEGORIES.slice();
  private hostGeneration: number = 0;
  private discoverGeneration: number = 0;
  private searchGeneration: number = 0;
  private searchTimerId: number = -1;
  private unsubHostEvents: HostEventUnsubscribe | null = null;

  aboutToAppear(): void {
    this.activeHostId = resolveMarketplaceHostId(this.store.hosts, this.hostId);
    this.space = this.initialSpace;
    if (this.initialSpace === 'installed') {
      this.installedCategory = this.initialCategory;
    } else if (this.initialSpace === 'discover') {
      this.discoverCategory = this.initialCategory;
    }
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

  private mcps(): McpStrings {
    return mcpStrings(this.strings.language);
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
      this.store.showToast(err instanceof Error ? err.message : String(err));
    }
  }

  private async dismissDiscoveryNotice(): Promise<void> {
    const notice = this.mcpDiscovery.notice;
    if (notice === null) return;
    try {
      await this.store.dismissMcpNotice(this.effectiveHostId(), notice);
      this.mcpDiscovery = {
        servers: this.mcpDiscovery.servers,
        errors: this.mcpDiscovery.errors,
        notice: null,
      };
    } catch {
      // Ignore dismiss errors.
    }
  }

  private currentHost(): HostSummary | undefined {
    const resolvedId = this.effectiveHostId();
    for (let i = 0; i < this.store.hosts.length; i++) {
      if (this.store.hosts[i].id === resolvedId) return this.store.hosts[i];
    }
    return undefined;
  }

  private effectiveHostId(): string {
    return resolveMarketplaceHostId(this.store.hosts, this.activeHostId.length > 0 ? this.activeHostId : this.hostId);
  }

  private isCurrentHostOnline(): boolean {
    return isMarketplaceHostOnline(this.currentHost());
  }

  private glassBorder(): string {
    return this.isDark() ? '#30FFFFFF' : this.palette.line;
  }

  private glassShadow(): ShadowOptions {
    return { radius: 8, color: this.isDark() ? '#38000000' : '#14000000', offsetY: 2 };
  }

  private segmentShadow(active: boolean): ShadowOptions {
    if (active) {
      return { radius: 4, color: this.isDark() ? '#28000000' : '#0F000000', offsetY: 1 };
    }
    return { radius: 0, color: Color.Transparent };
  }

  /** 安全发起主机 RPC：老宿主缺某方法或单接口出错时优雅降级返回 null，不抛异常阻断 */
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

  /** 重新计算合并去重后的 Discover 列表，并同步已安装状态标记 */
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

  /** 切换目标主机并刷新三个空间 */
  private selectHost(newHostId: string): void {
    this.hostSheetOpen = false;
    if (newHostId === this.activeHostId) return;
    this.activeHostId = newHostId;
    this.query = '';
    this.remoteSearchItems = [];
    this.clearSearchTimer();
    void this.reloadAllSpaces();
  }

  /** 并发加载当前主机的三个空间数据 */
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

  /** 加载 Discover 空间：并发读取社区公开目录（支持未登录只读）与官方 Skills / MCP 目录 */
  private async loadDiscover(cursor: string | null = null, expectedHostGen: number = this.hostGeneration): Promise<void> {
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
      const communityParams: MarketplaceCommunityParams = cursor === null ? { refresh: true } : { cursor };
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
          // 即使未登录或 community 局部失败，只要有可展示公开条目或仓库条目就不视为整页失败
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

  /** 在 Discover 空间发起远程增量搜索（防抖 + 老宿主优雅降级） */
  private scheduleDiscoverRemoteSearch(text: string): void {
    this.clearSearchTimer();
    const trimmed = text.trim();
    if (this.space !== 'discover' || trimmed.length < 2 || !this.isCurrentHostOnline()) {
      if (this.remoteSearchItems.length > 0) {
        this.remoteSearchItems = [];
        this.recomputeDiscoverItems();
      }
      this.remoteSearching = false;
      return;
    }
    const targetHostId = this.effectiveHostId();
    const hostGen = this.hostGeneration;
    const searchGen = ++this.searchGeneration;
    this.searchTimerId = setTimeout((): void => {
      void this.runDiscoverRemoteSearch(targetHostId, trimmed, hostGen, searchGen);
    }, 350);
  }

  private async runDiscoverRemoteSearch(
    targetHostId: string,
    trimmed: string,
    hostGen: number,
    searchGen: number,
  ): Promise<void> {
    this.remoteSearching = true;
    try {
      const communityParams: MarketplaceCommunityParams = { query: trimmed };
      const mcpParams: MarketplaceSearchParams = { query: trimmed };
      const results = await Promise.all([
        this.safeRequestHost(targetHostId, 'market.community', communityParams),
        this.safeRequestHost(targetHostId, 'market.search', mcpParams),
      ]);
      if (hostGen !== this.hostGeneration || searchGen !== this.searchGeneration) return;

      const found: MarketplaceDiscoverItem[] = [];
      const dir = parseMarketplaceCommunityDirectory(results[0], null);
      if (dir !== null) {
        for (let i = 0; i < dir.yours.length; i++) found.push(dir.yours[i]);
        for (let i = 0; i < dir.items.length; i++) found.push(dir.items[i]);
      }
      const mcpHits = parseMarketplaceMcpCatalog(results[1]);
      for (let i = 0; i < mcpHits.length; i++) found.push(mcpHits[i]);
      this.remoteSearchItems = found;
      this.recomputeDiscoverItems();
    } finally {
      if (hostGen === this.hostGeneration && searchGen === this.searchGeneration) {
        this.remoteSearching = false;
      }
    }
  }

  /** 加载 Installed 空间：并发读取主机已安装能力，任意 RPC 缺失均静默降级 */
  private async loadInstalled(expectedHostGen: number = this.hostGeneration): Promise<void> {
    const targetHostId = this.effectiveHostId();
    if (targetHostId.length === 0 || !this.isCurrentHostOnline()) {
      this.installedLoading = false;
      return;
    }
    this.installedLoading = true;
    try {
      const skillsParams: MarketplaceRefreshParams = { cached: true };
      const installedParams: MarketplaceRefreshParams = { refresh: false };
      const results = await Promise.all([
        this.safeRequestHost(targetHostId, 'mcp.status', null),
        this.safeRequestHost(targetHostId, 'settings.get', null),
        this.safeRequestHost(targetHostId, 'plugins.list', null),
        this.safeRequestHost(targetHostId, 'market.skills', skillsParams),
        this.safeRequestHost(targetHostId, 'workflows.list', null),
        this.safeRequestHost(targetHostId, 'market.communityInstalled', installedParams),
        this.safeRequestHost(targetHostId, 'market.connections', null),
        this.safeRequestHost(targetHostId, 'market.mcpChecks', null),
        this.safeRequestHost(targetHostId, 'market.discoverMcp', null),
        this.safeRequestHost(targetHostId, 'market.mcpToolChanges', null),
        this.safeRequestHost(targetHostId, 'market.mcpTerminal', null),
      ]);
      if (expectedHostGen !== this.hostGeneration) return;

      const rawSources: MarketplaceInstalledRawSources = {
        mcpStatus: results[0],
        settings: results[1],
        plugins: results[2],
        skills: results[3],
        workflows: results[4],
        communityInstalled: results[5],
        connections: results[6],
        mcpChecks: results[7],
        mcpDiscovery: results[8],
        mcpToolChanges: results[9],
      };
      this.installedSummary = buildInstalledSummary(rawSources);
      this.mcpLibraryServers = parseMcpLibraryServersFromSettings(results[1]);
      this.mcpDiscovery = parseMcpDiscoveryResult(results[8]);
      this.mcpTerminalRows = parseMcpTerminalRows(results[10]);
      this.recomputeDiscoverItems();
    } finally {
      if (expectedHostGen === this.hostGeneration) {
        this.installedLoading = false;
      }
    }
  }

  /** 加载 Published 空间：调用 market.published，未登录时展示引导卡而不报错 */
  private async loadPublished(expectedHostGen: number = this.hostGeneration): Promise<void> {
    const targetHostId = this.effectiveHostId();
    if (targetHostId.length === 0 || !this.isCurrentHostOnline()) {
      this.publishedLoading = false;
      return;
    }
    this.publishedLoading = true;
    this.publishedFailed = false;
    try {
      const raw = await this.safeRequestHost(targetHostId, 'market.published', null);
      if (expectedHostGen !== this.hostGeneration) return;
      const parsed = parseMarketplacePublished(raw);
      if (parsed !== null) {
        this.publishedResult = parsed;
        this.publishedFailed = parsed.signedIn && parsed.error !== null && parsed.items.length === 0 && parsed.drafts.length === 0;
      } else {
        // 老宿主不支持 market.published 或返回 null 时，保守回退为未登录引导态
        this.publishedResult = {
          signedIn: false,
          accountName: null,
          accountEmail: null,
          publisherHandle: null,
          publisherSince: null,
          storageBytes: 0,
          storageLimit: 0,
          items: [],
          drafts: [],
          error: null,
        };
      }
    } catch {
      if (expectedHostGen === this.hostGeneration) {
        this.publishedFailed = true;
      }
    } finally {
      if (expectedHostGen === this.hostGeneration) {
        this.publishedLoading = false;
      }
    }
  }

  /** 返回已合并去重后的 Discover 列表并按当前分类与搜索词过滤 */
  private allDiscoverItems(): MarketplaceDiscoverItem[] {
    return this.mergedDiscoverItems;
  }

  private visibleDiscoverItems(): MarketplaceDiscoverItem[] {
    return filterDiscoverItems(
      this.mergedDiscoverItems,
      this.discoverCategory,
      this.query,
      this.strings.language,
    );
  }

  private visibleInstalledItems(): MarketplaceInstalledItem[] {
    return filterInstalledItems(
      this.installedSummary.items,
      this.installedCategory,
      this.query,
      this.strings.language,
    );
  }

  private visiblePublishedItems(): MarketplacePublishedItem[] {
    return filterPublishedItems(this.publishedResult, this.query, this.strings.language);
  }

  private openDiscoverDetail(item: MarketplaceDiscoverItem): void {
    this.detailDiscover = item;
    this.detailInstalled = null;
    this.detailPublished = null;
    this.detailOpen = true;
  }

  private openInstalledDetail(item: MarketplaceInstalledItem): void {
    if (item.kind === 'mcp' && !item.builtIn && !item.external && this.libraryServerById(item.id) !== undefined) {
      const hId = this.effectiveHostId();
      if (hId.length > 0) {
        this.onOpenMcpServer(hId, item.id);
        return;
      }
    }
    if (item.kind === 'mcp' && item.external && this.foundElsewhereRows().length > 0) {
      this.importMcpOpen = true;
      return;
    }
    this.detailDiscover = null;
    this.detailInstalled = item;
    this.detailPublished = null;
    this.detailOpen = true;
  }

  private openPublishedDetail(item: MarketplacePublishedItem): void {
    this.detailDiscover = null;
    this.detailInstalled = null;
    this.detailPublished = item;
    this.detailOpen = true;
  }

  private searchPlaceholder(): string {
    const ms = this.ms();
    if (this.space === 'discover') return ms.searchDiscoverPlaceholder;
    if (this.space === 'installed') return ms.searchInstalledPlaceholder;
    return ms.searchPublishedPlaceholder;
  }

  private kindTileBg(kind: MarketplaceItemKind, builtIn: boolean): string {
    if (builtIn) return this.palette.attTint;
    if (kind === 'plugin') return this.palette.primaryBg;
    if (kind === 'skill') return this.palette.violetTint;
    if (kind === 'mcp') return this.palette.successTint;
    return this.palette.warningTint;
  }

  private kindTileTint(kind: MarketplaceItemKind, builtIn: boolean): string {
    if (builtIn) return this.palette.fox;
    if (kind === 'plugin') return this.palette.primaryInk;
    if (kind === 'skill') return this.palette.violet;
    if (kind === 'mcp') return this.palette.success;
    return this.palette.warning;
  }

  private discoverActionLabel(item: MarketplaceDiscoverItem): string {
    const ms = this.ms();
    if (item.actionVerb === 'connect') return ms.actionConnect;
    if (item.actionVerb === 'setup') return ms.actionSetup;
    return ms.actionInstall;
  }

  private trustLabel(trust: string): string {
    const ms = this.ms();
    if (trust === 'official') return ms.trustOfficial;
    if (trust === 'verified') return ms.trustVerified;
    return ms.trustCommunity;
  }

  private installedStatusLabel(item: MarketplaceInstalledItem): string {
    const ms = this.ms();
    const status: MarketplaceInstalledStatus = item.status;
    if (status === 'running') {
      if (item.toolCount !== null && item.toolCount > 0) {
        return `${ms.installedStatusRunning} · ${item.toolCount} ${ms.installedToolsSuffix}`;
      }
      return ms.installedStatusRunning;
    }
    if (status === 'needs_setup') return ms.installedStatusNeedsSetup;
    if (status === 'needs_sign_in') return ms.installedStatusNeedsSignIn;
    if (status === 'needs_review') return ms.installedStatusNeedsReview;
    if (status === 'update_available') {
      return item.updateVersion !== null
        ? `${ms.installedStatusUpdateAvailable} · v${item.updateVersion}`
        : ms.installedStatusUpdateAvailable;
    }
    if (status === 'error') return item.statusDetail ?? ms.installedStatusError;
    if (status === 'off') return ms.installedStatusOff;
    if (status === 'external') {
      return item.statusDetail !== null && item.statusDetail.length > 0
        ? `${ms.installedStatusExternal} · ${item.statusDetail}`
        : ms.installedStatusExternal;
    }
    if (item.toolCount !== null && item.toolCount > 0) {
      return `${ms.installedStatusReady} · ${item.toolCount} ${ms.installedToolsSuffix}`;
    }
    if (item.stepCount !== null && item.stepCount > 0) {
      return `${ms.installedStatusReady} · ${item.stepCount} ${ms.installedStepsSuffix}`;
    }
    return ms.installedStatusReady;
  }

  private installedStatusDotColor(status: MarketplaceInstalledStatus): string {
    if (status === 'running' || status === 'ready') return this.palette.online;
    if (status === 'needs_setup' || status === 'needs_sign_in' || status === 'needs_review' || status === 'update_available') {
      return this.palette.limitWarn;
    }
    if (status === 'error') return this.palette.dangerStrong;
    return this.palette.faint;
  }

  private reviewBadgeBg(status: MarketplaceReviewStatus): string {
    if (status === 'published') return this.palette.successTint;
    if (status === 'in_review') return this.palette.warningTint;
    if (status === 'not_approved' || status === 'taken_down') return this.palette.dangerTint;
    return this.palette.subtle;
  }

  private reviewBadgeFg(status: MarketplaceReviewStatus): string {
    if (status === 'published') return this.palette.success;
    if (status === 'in_review') return this.palette.warning;
    if (status === 'not_approved' || status === 'taken_down') return this.palette.dangerStrong;
    return this.palette.ink2;
  }

  private installedCountFor(category: MarketplaceCategory): number {
    const c = this.installedSummary.counts;
    if (category === 'all') return c.all;
    if (category === 'plugin') return c.plugin;
    if (category === 'skill') return c.skill;
    if (category === 'mcp') return c.mcp;
    return c.workflow;
  }

  // ============================================================================
  // 顶栏与基础视觉模块
  // ============================================================================

  @Builder
  private TopBar() {
    Row({ space: 10 }) {
      // 圆形 Liquid Glass 返回按钮
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(38)
          .height(38)
          .borderRadius(19)
          .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, {
            policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
            colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
            inactiveColor: this.palette.card,
          });
        KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
      }
      .width(38)
      .height(38)
      .borderRadius(19)
      .border({ width: 0.5, color: this.glassBorder() })
      .shadow(this.glassShadow())
      .accessibilityText(this.strings.back)
      .onClick((): void => this.onBack());

      Text(this.ms().pageTitle)
        .fontSize(scaledFont(19, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);

      // 配对 ≥2 台主机时，顶栏右侧显性提供主机切换胶囊
      if (this.store.hosts.length >= 2) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .borderRadius(999)
            .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, {
              policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
              colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
              inactiveColor: this.palette.card,
            });
          Row({ space: 6 }) {
            HostIcon({
              platform: this.currentHost()?.platform ?? '',
              iconSize: 13,
              tint: this.palette.ink2,
            });
            Text(this.currentHost()?.name ?? this.ms().chooseHostTitle)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 112 });
            Column()
              .width(6.5)
              .height(6.5)
              .borderRadius(3.25)
              .backgroundColor(this.isCurrentHostOnline() ? this.palette.online : this.palette.faint);
            KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink3 });
          }
          .padding({ left: 10, right: 9 })
          .height(34)
          .alignItems(VerticalAlign.Center);
        }
        .height(34)
        .borderRadius(999)
        .clip(true)
        .border({ width: 0.5, color: this.glassBorder() })
        .shadow(this.glassShadow())
        .onClick((): void => { this.hostSheetOpen = true; })
        .bindSheet($$this.hostSheetOpen, this.HostPickerSheet, {
          height: SheetSize.MEDIUM,
          showClose: true,
          backgroundColor: this.palette.card,
        });
      }
      if (this.isCurrentHostOnline()) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(34)
            .height(34)
            .borderRadius(17)
            .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, {
              policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
              colorMode: this.isDark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
              inactiveColor: this.palette.card,
            });
          KettuIcon({ icon: 'plus', iconSize: 16, tint: this.palette.ink });
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .border({ width: 0.5, color: this.glassBorder() })
        .shadow(this.glassShadow())
        .accessibilityText(this.mcps().addServerTitle)
        .onClick((): void => { this.addMcpOpen = true; });
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.palette.app);
  }

  /** 三空间顶层分段控件：Discover / Installed / Published */
  @Builder
  private SpaceSegmentedControl() {
    Row({ space: 3 }) {
      ForEach(this.spaceItems, (sp: MarketplaceSpace) => {
        Row({ space: 5 }) {
          Text(marketplaceSpaceLabel(sp, this.ms()))
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontWeight(this.space === sp ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.space === sp ? this.palette.ink : this.palette.ink2)
            .maxLines(1);
          if (sp === 'installed' && this.installedSummary.attentionCount > 0) {
            Text(this.installedSummary.attentionCount > 99 ? '99+' : String(this.installedSummary.attentionCount))
              .fontSize(scaledFont(10.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.warning)
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(999)
              .backgroundColor(this.palette.warningTint);
          }
        }
        .layoutWeight(1)
        .height(36)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .borderRadius(9)
        .backgroundColor(this.space === sp ? this.palette.card : Color.Transparent)
        .border({ width: this.space === sp ? 0.5 : 0, color: this.palette.lineSubtle })
        .shadow(this.segmentShadow(this.space === sp))
        .accessibilitySelected(this.space === sp)
        .onClick((): void => {
          if (this.space === sp) return;
          this.space = sp;
          if (sp === 'discover') {
            this.scheduleDiscoverRemoteSearch(this.query);
          } else {
            this.clearSearchTimer();
            this.remoteSearching = false;
          }
        });
      }, (sp: MarketplaceSpace): string => sp);
    }
    .width('100%')
    .padding(3)
    .borderRadius(12)
    .backgroundColor(this.palette.subtle);
  }

  /** 顶部搜索输入框 */
  @Builder
  private SearchBox() {
    Search({
      value: this.query,
      placeholder: this.searchPlaceholder(),
      controller: this.searchController,
    })
      .width('100%')
      .height(40)
      .maxLength(120)
      .backgroundColor(this.palette.subtle)
      .fontColor(this.palette.ink)
      .placeholderColor(this.palette.faint)
      .borderRadius(11)
      .enterKeyType(EnterKeyType.Search)
      .border({ width: 1.2, color: this.searchFocused ? this.palette.control : Color.Transparent })
      .onEditChange((editing: boolean): void => {
        this.searchFocused = editing;
      })
      .onChange((val: string): void => {
        this.query = val;
        if (this.space === 'discover') {
          this.scheduleDiscoverRemoteSearch(val);
        }
      })
      .onSubmit((val: string): void => {
        this.query = val;
        if (this.space === 'discover' && val.trim().length >= 2 && this.isCurrentHostOnline()) {
          this.clearSearchTimer();
          const searchGen = ++this.searchGeneration;
          void this.runDiscoverRemoteSearch(this.effectiveHostId(), val.trim(), this.hostGeneration, searchGen);
        }
      });
  }

  /** 二级品类横向胶囊栏：All / Plugins / Skills / MCP / Workflows */
  @Builder
  private CategoryPills(active: MarketplaceCategory, forInstalled: boolean) {
    Scroll() {
      Row({ space: 7 }) {
        ForEach(this.categoryItems, (cat: MarketplaceCategory) => {
          Row({ space: 4 }) {
            Text(marketplaceCategoryLabel(cat, this.ms()))
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(active === cat ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(active === cat ? this.palette.onFill : this.palette.ink2)
              .maxLines(1);
            if (forInstalled && this.installedCountFor(cat) > 0) {
              Text(String(this.installedCountFor(cat)))
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontColor(active === cat ? this.palette.onFill : this.palette.ink3)
                .opacity(active === cat ? 0.8 : 1);
            }
          }
          .height(32)
          .padding({ left: 13, right: 13 })
          .borderRadius(999)
          .backgroundColor(active === cat ? this.palette.inkFill : this.palette.subtle)
          .alignItems(VerticalAlign.Center)
          .accessibilitySelected(active === cat)
          .onClick((): void => {
            if (forInstalled) {
              this.installedCategory = cat;
            } else {
              this.discoverCategory = cat;
            }
          });
        }, (cat: MarketplaceCategory): string => `${cat}:${forInstalled ? this.installedCountFor(cat) : 0}:${active === cat}`);
      }
      .padding({ left: 16, right: 16 });
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off);
  }

  /** 统一 40px 圆角图块：优先渲染校验过的 data:image/ 图标，否则按种类配图标 */
  @Builder
  private ItemTile(iconDataUrl: string | null, kind: MarketplaceItemKind, builtIn: boolean, tileSize: number = 40) {
    Stack({ alignContent: Alignment.Center }) {
      if (iconDataUrl !== null && iconDataUrl.length > 0) {
        Image(iconDataUrl)
          .width(tileSize)
          .height(tileSize)
          .borderRadius(tileSize > 48 ? 14 : 10)
          .objectFit(ImageFit.Cover);
      } else {
        KettuIcon({
          icon: builtIn ? 'marketplace' : marketplaceKindIcon(kind),
          iconSize: tileSize > 48 ? 26 : 19,
          tint: this.kindTileTint(kind, builtIn),
        });
      }
    }
    .width(tileSize)
    .height(tileSize)
    .borderRadius(tileSize > 48 ? 14 : 10)
    .clip(true)
    .backgroundColor(iconDataUrl !== null && iconDataUrl.length > 0 ? this.palette.subtle : this.kindTileBg(kind, builtIn))
    .border({ width: 0.5, color: this.palette.lineSubtle });
  }

  @Builder
  private StatusMessage(message: string) {
    Text(message)
      .fontSize(scaledFont(14, this.store.textSizeIndex))
      .fontColor(this.palette.ink3)
      .textAlign(TextAlign.Center)
      .width('100%')
      .padding({ left: 16, right: 16, top: 24, bottom: 12 });
  }

  private triggerRetry(target: string): void {
    if (target === 'discover') {
      void this.loadDiscover(null);
    } else if (target === 'installed') {
      void this.loadInstalled();
    } else if (target === 'published') {
      void this.loadPublished();
    } else {
      void this.reloadAllSpaces();
    }
  }

  @Builder
  private RetryButton(busy: boolean, target: string) {
    Row() {
      Button(this.strings.retry, { type: ButtonType.Normal })
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.primaryInk)
        .backgroundColor(this.palette.primaryBg)
        .borderRadius(12)
        .constraintSize({ minHeight: 40, minWidth: 112 })
        .padding({ left: 18, right: 18 })
        .enabled(!busy)
        .onClick((): void => this.triggerRetry(target));
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ top: 4, bottom: 16 });
  }

  /** Kettu 规范强制要求使用 3x3 九点阵 TurnDots 作为加载指示器（禁用转圈 spinner） */
  @Builder
  private LoadingIndicator() {
    Row() {
      TurnDots({
        phase: 'search',
        color: this.palette.ink3,
        dotGridSize: 22,
        reduceMotion: this.store.reduceMotion,
      });
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ top: 28, bottom: 28 });
  }

  // ============================================================================
  // Discover 空间列表行与内容
  // ============================================================================

  @Builder
  private DiscoverRow(item: MarketplaceDiscoverItem) {
    Row({ space: 12 }) {
      this.ItemTile(item.iconDataUrl, item.kind, false, 40);

      Column({ space: 3 }) {
        Text(this.discoverLocalized(item).title)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });

        // 一行克制事实：种类 · 发布者 + 官方盾标
        Row({ space: 5 }) {
          Text(formatDiscoverFactLine(item, this.strings.language))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);
          if (item.official) {
            KettuIcon({ icon: 'shield-check', iconSize: 13, tint: this.palette.control });
          }
        }
        .alignItems(VerticalAlign.Center);

        if (this.discoverLocalized(item).description.length > 0) {
          Text(this.discoverLocalized(item).description)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(scaledFont(18.5, this.store.textSizeIndex));
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      // 行末统一动作胶囊：已安装用柔和绿底绿勾，未安装用统一紧凑按钮
      if (item.installed) {
        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'check', iconSize: 14, tint: this.palette.success });
        }
        .width(30)
        .height(30)
        .borderRadius(15)
        .backgroundColor(this.palette.successTint)
        .border({ width: 0.5, color: this.palette.successEdge });
      } else {
        Text(this.discoverActionLabel(item))
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .padding({ left: 11, right: 11, top: 6, bottom: 6 })
          .borderRadius(999)
          .backgroundColor(this.palette.subtle)
          .border({ width: 0.5, color: this.palette.lineSubtle })
          .maxLines(1);
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.palette.card)
    .borderRadius(14)
    .border({ width: 0.5, color: this.palette.lineSubtle })
    .accessibilityGroup(true)
    .onClick((): void => this.openDiscoverDetail(item));
  }

  @Builder
  private DiscoverSpaceContent() {
    Column({ space: 10 }) {
      this.CategoryPills(this.discoverCategory, false);

      List({ space: 8 }) {
        // 未登录但公开目录非空时：放一条克制提示条，完全放行公开只读列表浏览
        if (!this.discoverSignedIn && this.allDiscoverItems().length > 0) {
          ListItem() {
            Row({ space: 8 }) {
              KettuIcon({ icon: 'info', iconSize: 15, tint: this.palette.ink3 });
              Text(this.ms().publicReadOnlyBanner)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .layoutWeight(1)
                .lineHeight(scaledFont(17.5, this.store.textSizeIndex));
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 9, bottom: 9 })
            .borderRadius(11)
            .backgroundColor(this.palette.subtle)
            .border({ width: 0.5, color: this.palette.lineSubtle })
            .alignItems(VerticalAlign.Top);
          }
        }

        if (this.discoverLoading && this.allDiscoverItems().length === 0) {
          ListItem() {
            this.LoadingIndicator();
          }
        } else if (this.discoverFailed && this.allDiscoverItems().length === 0) {
          ListItem() {
            Column() {
              this.StatusMessage(this.ms().discoverLoadFailed);
              this.RetryButton(this.discoverLoading, 'discover');
            }.width('100%');
          }
        } else if (!this.discoverSignedIn && this.allDiscoverItems().length === 0) {
          ListItem() {
            Column() {
              this.StatusMessage(this.ms().discoverSignInRequired);
              this.RetryButton(this.discoverLoading, 'discover');
            }.width('100%');
          }
        } else if (this.visibleDiscoverItems().length === 0) {
          ListItem() {
            this.StatusMessage(this.query.trim().length > 0 || this.discoverCategory !== 'all'
              ? this.ms().discoverNoMatches
              : this.ms().discoverEmpty);
          }
        } else {
          ForEach(this.visibleDiscoverItems(), (item: MarketplaceDiscoverItem) => {
            ListItem() {
              this.DiscoverRow(item);
            }
          }, (item: MarketplaceDiscoverItem): string => `${item.source}:${item.kind}:${item.id}:${item.installed}:${this.strings.language}`);
        }

        if (this.remoteSearching || this.discoverLoadingMore) {
          ListItem() {
            this.LoadingIndicator();
          }
        }

        if (this.discoverNext !== null && this.query.trim().length === 0 && !this.discoverLoading && !this.discoverLoadingMore) {
          ListItem() {
            Row() {
              Button(this.ms().loadMore, { type: ButtonType.Normal })
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(12)
                .constraintSize({ minHeight: 40, minWidth: 120 })
                .padding({ left: 18, right: 18 })
                .onClick((): void => { void this.loadDiscover(this.discoverNext); });
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 6, bottom: 10 });
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, top: 2, bottom: 24 });
    }
    .width('100%')
    .layoutWeight(1);
  }

  // ============================================================================
  // Installed 空间列表行与内容
  // ============================================================================

  @Builder
  private InstalledRow(item: MarketplaceInstalledItem) {
    Row({ space: 12 }) {
      this.ItemTile(item.iconDataUrl, item.kind, item.builtIn, 40);

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(this.installedLocalized(item).title)
            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);
          if (item.builtIn) {
            Text(this.ms().installedBuiltInBadge)
              .fontSize(scaledFont(11, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.att)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.palette.attTint);
          } else if (item.external) {
            Text(this.ms().installedExternalBadge)
              .fontSize(scaledFont(11, this.store.textSizeIndex))
              .fontColor(this.palette.ink2)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.palette.subtle);
          }
        }
        .alignItems(VerticalAlign.Center);

        Row({ space: 6 }) {
          Column()
            .width(6.5)
            .height(6.5)
            .borderRadius(3.25)
            .backgroundColor(this.installedStatusDotColor(item.status));
          Text(this.installedStatusLabel(item))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(item.needsAttention ? this.palette.warning : this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);
          if (item.version !== null && item.version.length > 0) {
            Text(`· v${item.version}`)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.faint)
              .maxLines(1);
          }
        }
        .alignItems(VerticalAlign.Center);
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      if (item.kind === 'mcp' && !item.builtIn && !item.external) {
        if (item.status === 'needs_review') {
          Button(this.mcps().reviewTools)
            .height(28)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(8)
            .onClick((): void => {
              this.reviewServerId = item.id;
              this.reviewServerName = this.installedLocalized(item).title;
              this.reviewMcpOpen = true;
            });
        } else if (item.status === 'needs_sign_in') {
          Button(this.mcps().signIn)
            .height(28)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(8)
            .onClick((): void => {
              this.connectServerId = item.id;
              this.connectServerName = this.installedLocalized(item).title;
              this.connectMcpOpen = true;
            });
        } else if (this.libraryServerById(item.id) !== undefined) {
          Toggle({ type: ToggleType.Switch, isOn: item.enabled })
            .onChange((isOn: boolean): void => { void this.toggleMcpLibraryServer(item.id, isOn); });
        }
      }
      KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.palette.card)
    .borderRadius(14)
    .border({ width: 0.5, color: item.needsAttention ? this.palette.warning : this.palette.lineSubtle })
    .opacity(item.enabled || item.external || item.builtIn ? 1 : 0.68)
    .accessibilityGroup(true)
    .onClick((): void => this.openInstalledDetail(item));
  }

  @Builder
  private InstalledSpaceContent() {
    Column({ space: 10 }) {
      this.CategoryPills(this.installedCategory, true);

      List({ space: 8 }) {
        // MCP Discovery Notice Banner (when other tools' MCP servers were found)
        if ((this.installedCategory === 'all' || this.installedCategory === 'mcp') &&
          this.mcpDiscovery.notice !== null && this.foundElsewhereRows().length > 0) {
          ListItem() {
            Row({ space: 10 }) {
              KettuIcon({ icon: 'info', iconSize: 16, tint: this.palette.control });
              Column({ space: 2 }) {
                Text(this.mcps().discoveryNoticeTitle)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.ink);
                Text(this.mcpDiscovery.notice ?? '')
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .maxLines(2);
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);

              Button(this.mcps().importAction)
                .height(28)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(8)
                .onClick((): void => { this.importMcpOpen = true; });

              Text(this.mcps().dismissNotice)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .onClick((): void => { void this.dismissDiscoveryNotice(); });
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.control })
            .alignItems(VerticalAlign.Center);
          }
        }

        // 有待办事项时，顶栏显示克制的 Needs attention 聚合提示条
        if (this.installedSummary.attentionCount > 0) {
          ListItem() {
            Row({ space: 8 }) {
              KettuIcon({ icon: 'alert', iconSize: 15, tint: this.palette.warning });
              Column({ space: 2 }) {
                Text(this.ms().installedNeedsAttentionTitle)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.warning);
                Text(formatAttentionBannerText(this.installedSummary, this.strings.language))
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .borderRadius(12)
            .backgroundColor(this.palette.warningTint)
            .border({ width: 0.5, color: this.palette.lineSubtle })
            .alignItems(VerticalAlign.Top);
          }
        }

        if (this.installedLoading && this.installedSummary.items.length === 0) {
          ListItem() {
            this.LoadingIndicator();
          }
        } else if (this.visibleInstalledItems().length === 0) {
          ListItem() {
            Column() {
              this.StatusMessage(this.installedSummary.items.length === 0
                ? this.ms().installedEmpty
                : this.ms().installedEmptyCategory);
              if (this.installedSummary.items.length === 0) {
                this.RetryButton(this.installedLoading, 'installed');
              }
            }.width('100%');
          }
        } else {
          ForEach(this.visibleInstalledItems(), (item: MarketplaceInstalledItem) => {
            ListItem() {
              this.InstalledRow(item);
            }
          }, (item: MarketplaceInstalledItem): string => `${item.kind}:${item.id}:${item.status}:${item.enabled}:${this.strings.language}`);

          if ((this.installedCategory === 'all' || this.installedCategory === 'mcp') &&
            this.foundElsewhereRows().length > 0) {
            ListItem() {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(this.mcps().foundElsewhere)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontWeight(600)
                    .fontColor(this.palette.ink);
                  Text(`${this.foundElsewhereRows().length}`)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
                Button(this.mcps().importAction)
                  .height(30)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.primaryInk)
                  .backgroundColor(this.palette.primaryBg)
                  .borderRadius(9)
                  .onClick((): void => { this.importMcpOpen = true; });
              }
              .width('100%')
              .padding(12)
              .borderRadius(14)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.lineSubtle });
            }
          }

          if ((this.installedCategory === 'all' || this.installedCategory === 'mcp') &&
            this.mcpTerminalRows.length > 0) {
            ListItem() {
              Column({ space: 8 }) {
                Column({ space: 2 }) {
                  Text(this.mcps().terminalSyncTitle)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontWeight(600)
                    .fontColor(this.palette.ink);
                  Text(this.mcps().terminalSyncSubtitle)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%');

                ForEach(this.mcpTerminalRows, (row: McpTerminalRow) => {
                  Column({ space: 6 }) {
                    Row({ space: 10 }) {
                      Column({ space: 2 }) {
                        Text(terminalTargetDisplayName(row.target))
                          .fontSize(scaledFont(14, this.store.textSizeIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.ink);
                        Text(row.unsupported !== undefined
                          ? row.unsupported
                          : (row.error !== undefined
                            ? row.error
                            : `${this.mcps().terminalSharedCount.replace('{n}', String(row.shared.length))} · ${this.mcps().terminalOwnCount.replace('{n}', String(row.own))}`))
                          .fontSize(scaledFont(12, this.store.textSizeIndex))
                          .fontColor(row.error !== undefined ? this.palette.danger : this.palette.ink3)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis });
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1);

                      Toggle({ type: ToggleType.Switch, isOn: row.on })
                        .enabled(!mcpTerminalSwitchDisabled(row))
                        .onChange((isOn: boolean): void => {
                          if (isOn === row.on) return;
                          this.terminalSyncTarget = row.target;
                          this.terminalSyncMode = isOn ? 'on' : 'off';
                          this.terminalSyncOpen = true;
                        });
                    }
                    .width('100%');

                    if (row.changed > 0 || row.backedUpAt !== undefined) {
                      Row({ space: 8 }) {
                        if (row.changed > 0) {
                          Text(this.mcps().terminalDriftCount.replace('{n}', String(row.changed)))
                            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                            .fontColor(this.palette.warning)
                            .layoutWeight(1);
                          Button(this.mcps().terminalResolveAction)
                            .height(26)
                            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                            .fontColor(this.palette.warning)
                            .backgroundColor(this.palette.warningTint)
                            .borderRadius(7)
                            .onClick((): void => {
                              this.terminalSyncTarget = row.target;
                              this.terminalSyncMode = 'drift';
                              this.terminalSyncOpen = true;
                            });
                        } else {
                          Blank();
                        }
                        if (row.backedUpAt !== undefined) {
                          Button(this.mcps().terminalBackupsAction)
                            .height(26)
                            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                            .fontColor(this.palette.ink2)
                            .backgroundColor(this.palette.subtle)
                            .borderRadius(7)
                            .onClick((): void => {
                              this.terminalSyncTarget = row.target;
                              this.terminalSyncMode = 'restore';
                              this.terminalSyncOpen = true;
                            });
                        }
                      }
                      .width('100%');
                    }
                  }
                  .width('100%')
                  .padding(10)
                  .borderRadius(11)
                  .backgroundColor(this.palette.subtle);
                }, (row: McpTerminalRow): string => `${row.target}:${row.on}:${row.changed}:${row.shared.length}`);
              }
              .width('100%')
              .padding(12)
              .borderRadius(14)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.lineSubtle });
            }
          }

          ListItem() {
            Text(this.ms().installedManageHint)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%')
              .padding({ left: 4, right: 4, top: 8, bottom: 6 });
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, top: 2, bottom: 24 });
    }
    .width('100%')
    .layoutWeight(1);
  }

  // ============================================================================
  // Published 空间（未登录引导卡 + 已登录审核状态列表）
  // ============================================================================

  @Builder
  private PublishedSignInCard() {
    Column({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        KettuIcon({ icon: 'marketplace', iconSize: 24, tint: this.palette.fox });
      }
      .width(48)
      .height(48)
      .borderRadius(14)
      .backgroundColor(this.palette.attTint);

      Column({ space: 6 }) {
        Text(this.ms().publishedSignInTitle)
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink);
        Text(this.ms().publishedSignInBody)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .lineHeight(scaledFont(19.5, this.store.textSizeIndex));
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%');

      Column({ space: 8 }) {
        this.BenefitLine(this.ms().publishedBenefitPublic);
        this.BenefitLine(this.ms().publishedBenefitPrivate);
        this.BenefitLine(this.ms().publishedBenefitReview);
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor(this.palette.subtle);

      this.RetryButton(this.publishedLoading, 'published');
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(18)
    .borderRadius(16)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.lineSubtle });
  }

  @Builder
  private BenefitLine(text: string) {
    Row({ space: 8 }) {
      KettuIcon({ icon: 'check-circle', iconSize: 15, tint: this.palette.success });
      Text(text)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .layoutWeight(1)
        .lineHeight(scaledFont(18, this.store.textSizeIndex));
    }
    .width('100%')
    .alignItems(VerticalAlign.Top);
  }

  @Builder
  private PublishedSummaryCard(pub: MarketplacePublishedResult) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'user', iconSize: 17, tint: this.palette.primaryInk });
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.palette.primaryBg);

        Column({ space: 2 }) {
          Text(pub.publisherHandle !== null ? `@${pub.publisherHandle}` : (pub.accountName ?? pub.accountEmail ?? 'Kettu'))
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1);
          if (pub.accountEmail !== null && pub.accountEmail.length > 0) {
            Text(pub.accountEmail)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1);
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%');

      Row({ space: 8 }) {
        this.MetricTile(this.ms().publishedCountLabel, String(pub.items.length));
        this.MetricTile(this.ms().publishedTotalInstalls, String(this.publishedTotalInstalls(pub)));
        this.MetricTile(this.ms().publishedWeekInstalls, String(this.publishedWeekInstalls(pub)));
      }
      .width('100%');
    }
    .width('100%')
    .padding(14)
    .borderRadius(14)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.lineSubtle });
  }

  private publishedTotalInstalls(pub: MarketplacePublishedResult): number {
    let total = 0;
    for (let i = 0; i < pub.items.length; i++) {
      total += pub.items[i].installsTotal;
    }
    return total;
  }

  private publishedWeekInstalls(pub: MarketplacePublishedResult): number {
    let total = 0;
    for (let i = 0; i < pub.items.length; i++) {
      total += pub.items[i].installsWeek;
    }
    return total;
  }

  @Builder
  private MetricTile(label: string, value: string) {
    Column({ space: 2 }) {
      Text(value)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink);
      Text(label)
        .fontSize(scaledFont(11.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink3);
    }
    .layoutWeight(1)
    .padding({ top: 8, bottom: 8, left: 8, right: 8 })
    .borderRadius(10)
    .backgroundColor(this.palette.subtle);
  }

  @Builder
  private PublishedRow(item: MarketplacePublishedItem) {
    Column({ space: 8 }) {
      Row({ space: 12 }) {
        this.ItemTile(item.iconDataUrl, item.kind, false, 40);

        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text(this.publishedLocalized(item).title)
              .fontSize(scaledFont(15.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1);
            if (item.isDraft) {
              Text(this.ms().publishedDraftBadge)
                .fontSize(scaledFont(11, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(6)
                .backgroundColor(this.palette.subtle);
            }
          }
          .alignItems(VerticalAlign.Center);

          Text(this.publishedFactLine(item))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);

        // 清晰展示审核状态：Published / In review / Not approved / Only me
        Text(marketplaceReviewStatusLabel(item.reviewStatus, this.strings.language))
          .fontSize(scaledFont(11.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.reviewBadgeFg(item.reviewStatus))
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(999)
          .backgroundColor(this.reviewBadgeBg(item.reviewStatus))
          .maxLines(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (item.reviewDetail !== null && item.reviewDetail.length > 0) {
        Text(item.reviewDetail)
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontColor(this.palette.dangerStrong)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 10, right: 10, top: 7, bottom: 7 })
          .borderRadius(9)
          .backgroundColor(this.palette.dangerTint);
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.palette.card)
    .borderRadius(14)
    .border({ width: 0.5, color: this.palette.lineSubtle })
    .opacity(item.reviewStatus === 'unlisted' ? 0.72 : 1)
    .accessibilityGroup(true)
    .onClick((): void => this.openPublishedDetail(item));
  }

  private publishedFactLine(item: MarketplacePublishedItem): string {
    const parts: string[] = [marketplaceKindLabel(item.kind, this.strings.language)];
    const ver = item.latestVersion ?? item.currentVersion;
    if (ver !== null && ver.length > 0) parts.push(`v${ver}`);
    if (item.visibility === 'private') {
      parts.push(this.ms().publishedPrivateNote);
    } else if (!item.isDraft) {
      parts.push(`${item.installsTotal} ${this.ms().detailInstalls}`);
    }
    return parts.join(' · ');
  }

  @Builder
  private PublishedSpaceContent() {
    List({ space: 10 }) {
      if (this.publishedLoading && this.publishedResult === null) {
        ListItem() {
          this.LoadingIndicator();
        }
      } else if (this.publishedFailed) {
        ListItem() {
          Column() {
            this.StatusMessage(this.ms().publishedLoadFailed);
            this.RetryButton(this.publishedLoading, 'published');
          }.width('100%');
        }
      } else if (this.publishedResult === null || !this.publishedResult.signedIn) {
        ListItem() {
          this.PublishedSignInCard();
        }
      } else {
        ListItem() {
          this.PublishedSummaryCard(this.publishedResult);
        }

        if (this.visiblePublishedItems().length === 0) {
          ListItem() {
            Column({ space: 6 }) {
              this.StatusMessage(this.query.trim().length > 0 ? this.ms().publishedNoMatches : this.ms().publishedEmpty);
              if (this.query.trim().length === 0) {
                Text(this.ms().publishedEmptyHint)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding({ left: 16, right: 16 });
              }
            }.width('100%');
          }
        } else {
          ForEach(this.visiblePublishedItems(), (item: MarketplacePublishedItem) => {
            ListItem() {
              this.PublishedRow(item);
            }
          }, (item: MarketplacePublishedItem): string => `${item.id}:${item.reviewStatus}:${item.latestVersion ?? ''}:${this.strings.language}`);
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 16, right: 16, top: 4, bottom: 24 });
  }

  // ============================================================================
  // 底部弹层：主机切换 Sheet 与 条目详情 Sheet
  // ============================================================================

  @Builder
  private HostPickerSheet() {
    Column({ space: 12 }) {
      Text(this.ms().chooseHostTitle)
        .fontSize(scaledFont(17, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .width('100%')
        .padding({ left: 4, top: 4 });

      List({ space: 8 }) {
        ForEach(this.store.hosts, (host: HostSummary) => {
          ListItem() {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                HostIcon({
                  platform: host.platform,
                  iconSize: 18,
                  tint: isMarketplaceHostOnline(host) ? this.palette.ink : this.palette.ink3,
                });
              }
              .width(38)
              .height(38)
              .borderRadius(10)
              .backgroundColor(this.palette.subtle);

              Column({ space: 2 }) {
                Row({ space: 6 }) {
                  Text(host.name)
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1);
                  Column()
                    .width(7)
                    .height(7)
                    .borderRadius(3.5)
                    .backgroundColor(isMarketplaceHostOnline(host) ? this.palette.online : this.palette.faint);
                }
                Text(isMarketplaceHostOnline(host) ? this.ms().hostOnline : this.ms().hostOffline)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);

              if (host.id === this.effectiveHostId()) {
                KettuIcon({ icon: 'check', iconSize: 16, tint: this.palette.control });
              }
            }
            .width('100%')
            .padding({ left: 12, right: 14, top: 10, bottom: 10 })
            .borderRadius(13)
            .backgroundColor(host.id === this.effectiveHostId() ? this.palette.selected : this.palette.subtle)
            .onClick((): void => this.selectHost(host.id));
          }
        }, (host: HostSummary): string => `${host.id}:${host.signal ?? ''}:${host.connection}`);
      }
      .width('100%')
      .layoutWeight(1);
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 24 })
    .backgroundColor(this.palette.card);
  }

  @Builder
  private FactCell(label: string, value: string) {
    Column({ space: 2 }) {
      Text(label)
        .fontSize(scaledFont(11.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink3);
      Text(value)
        .fontSize(scaledFont(13.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
    .padding(10)
    .borderRadius(10)
    .backgroundColor(this.palette.subtle);
  }

  @Builder
  private GuideCard(body: string) {
    Column({ space: 6 }) {
      Text(this.ms().detailInstallGuideTitle)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink);
      Text(body)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .lineHeight(scaledFont(19, this.store.textSizeIndex));
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .borderRadius(12)
    .backgroundColor(this.palette.subtle)
    .border({ width: 0.5, color: this.palette.lineSubtle });
  }

  @Builder
  private DiscoverDetailBody(item: MarketplaceDiscoverItem) {
    Column({ space: 14 }) {
      Row({ space: 14 }) {
        this.ItemTile(item.iconDataUrl, item.kind, false, 56);
        Column({ space: 4 }) {
          Text(this.discoverLocalized(item).title)
            .fontSize(scaledFont(18, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Row({ space: 6 }) {
            Text(formatDiscoverFactLine(item, this.strings.language))
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .flexShrink(1);
            if (item.official) {
              KettuIcon({ icon: 'shield-check', iconSize: 14, tint: this.palette.control });
            }
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      // 关键元数据两列事实格
      Row({ space: 8 }) {
        this.FactCell(this.ms().detailCategory, marketplaceKindLabel(item.kind, this.strings.language));
        this.FactCell(this.ms().detailAuthor, item.publisher.length > 0 ? item.publisher : '—');
      }.width('100%');

      Row({ space: 8 }) {
        this.FactCell(this.ms().detailVersion, item.version !== null ? `v${item.version}` : '—');
        this.FactCell(this.ms().detailTrust, this.trustLabel(item.trust));
      }.width('100%');

      if (item.installs !== null || item.license !== null) {
        Row({ space: 8 }) {
          if (item.installs !== null) {
            this.FactCell(this.ms().detailInstalls, String(item.installs));
          }
          if (item.license !== null) {
            this.FactCell(this.ms().detailLicense, item.license);
          }
        }.width('100%');
      }

      if (this.discoverLocalized(item).description.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailDescription)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Text(this.discoverLocalized(item).description)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .lineHeight(scaledFont(21, this.store.textSizeIndex));
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      if (item.steps.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailWorkflowSteps)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          ForEach(item.steps, (step: string, idx: number) => {
            Row({ space: 8 }) {
              Text(`${idx + 1}.`)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Text(step)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              if (item.waits.includes(step)) {
                Text(this.ms().detailWaitingStep)
                  .fontSize(scaledFont(11, this.store.textSizeIndex))
                  .fontColor(this.palette.warning)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(this.palette.warningTint);
              }
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .borderRadius(9)
            .backgroundColor(this.palette.subtle);
          }, (step: string, idx: number): string => `${idx}:${step}`);
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      if (item.addsSummary.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailIncludes)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Text(item.addsSummary.join(' · '))
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink2);
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      if (item.allowedTools.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailAllowedTools)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Text(item.allowedTools.join(', '))
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink2);
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      if (item.runsHint !== null && item.runsHint.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailRuns)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Text(item.runsHint)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .width('100%')
            .padding(10)
            .borderRadius(10)
            .backgroundColor(this.palette.codeBlock);
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      this.GuideCard(item.installed ? this.ms().detailInstallGuideInstalled : this.ms().detailInstallGuideDiscover);

      if (item.installed) {
        Button(this.ms().detailSwitchToInstalled, { type: ButtonType.Normal })
          .width('100%')
          .height(44)
          .borderRadius(12)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.primaryBg)
          .onClick((): void => {
            this.detailOpen = false;
            this.space = 'installed';
            this.installedCategory = item.kind;
          });
      }
    }
    .width('100%');
  }

  private discoverLocalized(item: MarketplaceDiscoverItem): MarketplaceLocalizedText {
    return resolveMarketplaceLocalizedText(item.name, item.description, item.locales, this.strings.language);
  }

  private installedLocalized(item: MarketplaceInstalledItem): MarketplaceLocalizedText {
    return resolveMarketplaceLocalizedText(item.name, item.description, item.locales, this.strings.language);
  }

  private publishedLocalized(item: MarketplacePublishedItem): MarketplaceLocalizedText {
    return resolveMarketplaceLocalizedText(item.name, item.description, item.locales, this.strings.language);
  }

  @Builder
  private InstalledDetailBody(item: MarketplaceInstalledItem) {
    Column({ space: 14 }) {
      Row({ space: 14 }) {
        this.ItemTile(item.iconDataUrl, item.kind, item.builtIn, 56);
        Column({ space: 4 }) {
          Text(this.installedLocalized(item).title)
            .fontSize(scaledFont(18, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Row({ space: 6 }) {
            Column()
              .width(7)
              .height(7)
              .borderRadius(3.5)
              .backgroundColor(this.installedStatusDotColor(item.status));
            Text(this.installedStatusLabel(item))
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(item.needsAttention ? this.palette.warning : this.palette.ink3);
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Row({ space: 8 }) {
        this.FactCell(this.ms().detailCategory, marketplaceKindLabel(item.kind, this.strings.language));
        this.FactCell(this.ms().detailSource, item.builtIn ? this.ms().installedBuiltInBadge : item.sourceLabel);
      }.width('100%');

      Row({ space: 8 }) {
        this.FactCell(this.ms().detailVersion, item.version !== null ? `v${item.version}` : '—');
        this.FactCell(this.ms().detailAuthor, item.publisher.length > 0 ? item.publisher : '—');
      }.width('100%');

      if (this.installedLocalized(item).description.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailDescription)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Text(this.installedLocalized(item).description)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .lineHeight(scaledFont(21, this.store.textSizeIndex));
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      if (item.attentionReason !== null && item.attentionReason.length > 0) {
        Text(item.attentionReason)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.warning)
          .width('100%')
          .padding(12)
          .borderRadius(10)
          .backgroundColor(this.palette.warningTint);
      }

      if (item.origin !== null && item.origin.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailRuns)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Text(item.origin)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .width('100%')
            .padding(10)
            .borderRadius(10)
            .backgroundColor(this.palette.codeBlock);
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      this.GuideCard(item.builtIn ? this.ms().detailInstallGuideBuiltIn : this.ms().detailInstallGuideInstalled);
    }
    .width('100%');
  }

  @Builder
  private PublishedDetailBody(item: MarketplacePublishedItem) {
    Column({ space: 14 }) {
      Row({ space: 14 }) {
        this.ItemTile(item.iconDataUrl, item.kind, false, 56);
        Column({ space: 5 }) {
          Text(this.publishedLocalized(item).title)
            .fontSize(scaledFont(18, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text(marketplaceReviewStatusLabel(item.reviewStatus, this.strings.language))
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.reviewBadgeFg(item.reviewStatus))
            .padding({ left: 9, right: 9, top: 3, bottom: 3 })
            .borderRadius(999)
            .backgroundColor(this.reviewBadgeBg(item.reviewStatus));
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Row({ space: 8 }) {
        this.FactCell(this.ms().detailCategory, marketplaceKindLabel(item.kind, this.strings.language));
        this.FactCell(this.ms().detailVersion, (item.latestVersion ?? item.currentVersion) !== null
          ? `v${item.latestVersion ?? item.currentVersion}`
          : '—');
      }.width('100%');

      Row({ space: 8 }) {
        this.FactCell(this.ms().detailAuthor, item.handle.length > 0 ? `@${item.handle}` : '—');
        this.FactCell(this.ms().detailInstalls, item.visibility === 'private'
          ? this.ms().publishedPrivateNote
          : String(item.installsTotal));
      }.width('100%');

      if (item.reviewDetail !== null && item.reviewDetail.length > 0) {
        Column({ space: 4 }) {
          Text(this.ms().detailReviewReason)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong);
          Text(item.reviewDetail)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.danger)
            .lineHeight(scaledFont(19, this.store.textSizeIndex));
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(12)
        .borderRadius(10)
        .backgroundColor(this.palette.dangerTint);
      }

      if (this.publishedLocalized(item).description.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().detailDescription)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          Text(this.publishedLocalized(item).description)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .lineHeight(scaledFont(21, this.store.textSizeIndex));
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%');
      }

      this.GuideCard(this.ms().detailInstallGuidePublished);
    }
    .width('100%');
  }

  @Builder
  private DetailSheet() {
    Scroll() {
      Column() {
        if (this.detailDiscover !== null) {
          this.DiscoverDetailBody(this.detailDiscover);
        } else if (this.detailInstalled !== null) {
          this.InstalledDetailBody(this.detailInstalled);
        } else if (this.detailPublished !== null) {
          this.PublishedDetailBody(this.detailPublished);
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18, bottom: 32 });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app)
    .scrollBar(BarState.Off);
  }

  @Builder
  private AddMcpSheetBuilder() {
    McpAddSheet({
      store: this.store,
      hostId: this.effectiveHostId(),
      palette: this.palette,
      lang: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onAdded: (): void => { void this.loadInstalled(this.hostGeneration); },
      onClose: (): void => { this.addMcpOpen = false; },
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
      onImported: (): void => { void this.loadInstalled(this.hostGeneration); },
      onClose: (): void => { this.importMcpOpen = false; },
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
      onAccepted: (): void => { void this.loadInstalled(this.hostGeneration); },
      onClose: (): void => { this.reviewMcpOpen = false; },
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
      onConnected: (): void => { void this.loadInstalled(this.hostGeneration); },
      onClose: (): void => { this.connectMcpOpen = false; },
    });
  }

  @Builder
  private TerminalSyncSheetBuilder() {
    McpTerminalSheet({
      store: this.store,
      hostId: this.effectiveHostId(),
      target: this.terminalSyncTarget,
      mode: this.terminalSyncMode,
      palette: this.palette,
      lang: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onChanged: (): void => { void this.loadInstalled(this.hostGeneration); },
      onClose: (): void => { this.terminalSyncOpen = false; },
    });
  }

  // ============================================================================
  // 主视图入口
  // ============================================================================

  build() {
    Column() {
      this.TopBar();

      // Separate zero-height sheet anchors (ArkUI forbids multiple bindSheets on one node)
      Row().height(0).bindSheet($$this.addMcpOpen, this.AddMcpSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: true,
        backgroundColor: this.palette.app,
      });
      Row().height(0).bindSheet($$this.importMcpOpen, this.ImportMcpSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: true,
        backgroundColor: this.palette.app,
      });
      Row().height(0).bindSheet($$this.reviewMcpOpen, this.ReviewMcpSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: true,
        backgroundColor: this.palette.app,
      });
      Row().height(0).bindSheet($$this.connectMcpOpen, this.ConnectMcpSheetBuilder, {
        height: SheetSize.MEDIUM,
        showClose: true,
        backgroundColor: this.palette.app,
      });
      Row().height(0).bindSheet($$this.terminalSyncOpen, this.TerminalSyncSheetBuilder, {
        height: SheetSize.LARGE,
        showClose: true,
        backgroundColor: this.palette.app,
      });

      if (this.store.hosts.length === 0) {
        Column() {
          this.StatusMessage(this.ms().noHostPaired);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center);
      } else if (!this.isCurrentHostOnline()) {
        Column({ space: 10 }) {
          Column({ space: 10 }) {
            this.SpaceSegmentedControl();
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 8 });

          Column() {
            this.StatusMessage(this.strings.pfHostOffline);
            this.RetryButton(this.discoverLoading || this.installedLoading || this.publishedLoading, 'all');
          }
          .width('100%')
          .layoutWeight(1);
        }
        .width('100%')
        .layoutWeight(1);
      } else {
        Column({ space: 10 }) {
          this.SpaceSegmentedControl();
          this.SearchBox();
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 10 });

        if (this.space === 'discover') {
          this.DiscoverSpaceContent();
        } else if (this.space === 'installed') {
          this.InstalledSpaceContent();
        } else {
          this.PublishedSpaceContent();
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app)
    .bindSheet($$this.detailOpen, this.DetailSheet, {
      height: SheetSize.LARGE,
      showClose: true,
      backgroundColor: this.palette.app,
    });
  }
}
