// Reactive controller for one host's Marketplace: catalog, skills, kept settings, keys,
// OAuth connections, MCP discovery/checks, Kettu plugins, Workflows, Community & Published.
// 1:1 port of Kettu for iOS MarketplaceModel.swift, MarketCommunityModel.swift, HostPlugins.swift,
// and McpLibrary.swift.

import type {
  AgentOwnPlugins,
  BundlePlan,
  CatalogServer,
  CatalogSkill,
  CommunityInstalled,
  CommunityItem,
  CommunityListing,
  ConnectStart,
  InstalledKettuPlugin,
  MarketAccount,
  MarketAgents,
  MarketCatalog,
  MarketConnection,
  MarketConnectionChange,
  MarketItem,
  MarketPublished,
  MarketSearch,
  MarketServer,
  MarketSettings,
  MarketSkill,
  MarketSkills,
  MarketTab,
  MarketWorkflowEntry,
  McpCheck,
  McpDiscovery,
  McpDiscoveryRow,
  McpStatus,
  McpTerminalRow,
  PluginPlan,
  PluginSource,
  SkillSource,
} from './MarketModels';
import {
  bundlePlanSplit,
  communityKeptId,
  communityListingOfId,
  marketServerNameForId,
  marketServerSourceOfId,
  marketTabCommunityKind,
  marketTitle,
  pluginPickText,
  standingUpdateVersion,
} from './MarketModels';
import {
  encodeMarketServer,
  encodeMarketSkill,
  encodePluginSource,
  encodeSkillSource,
  parseAgentOwnPlugins,
  parseBundlePlan,
  parseCommunityDirectory,
  parseCommunityInstalled,
  parseCommunityListing,
  parseConnectStart,
  parseInstalledPlugin,
  parseInstalledPluginList,
  parseMarketAccount,
  parseMarketCatalog,
  parseMarketConnectionChange,
  parseMarketConnections,
  parseMarketKeys,
  parseMarketPublished,
  parseMarketSearch,
  parseMarketSettings,
  parseMarketSkill,
  parseMarketSkills,
  parseMcpCheck,
  parseMcpChecks,
  parseMcpDiscovery,
  parseMcpDiscoveryRow,
  parseMcpStatus,
  parseMcpTerminal,
  parsePluginPlan,
  parseWorkflowEntries,
  parseWorkflowEntry,
} from '../protocol/MarketProtocol';

export type MarketRequestFn = (hostId: string, method: string, params: Object | null) => Promise<Object | null>;

export interface CommunityPagesState {
  signedIn: boolean;
  items: CommunityItem[];
  yours: CommunityItem[];
  next?: string;
  loading: boolean;
  read: boolean;
  error?: string;
  moreError?: string;
}

export interface ListingReadState {
  status: 'read' | 'failed';
  listing?: CommunityListing;
  error?: string;
}

export interface ConnectFlowState {
  serverId: string;
  title: string;
  fresh: boolean;
  phase: 'starting' | 'waiting' | 'failed';
  start?: ConnectStart;
  error?: string;
}

export interface MarketToastState {
  id: number;
  text: string;
  ok: boolean;
  waiting?: boolean;
}

export interface BundleStepResult {
  action: 'done' | 'ask' | 'blocked';
  plan?: BundlePlan;
}

export interface MarketStringsLookup {
  isZh: boolean;
  locale: string;
  hostName: string;
  agentName: (agentId: string) => string;
}

function isUnknownMethodError(error: Error): boolean {
  const msg = (error.message || '').toLowerCase();
  return msg.includes('unknown_method') || msg.includes('unknown method') || msg.includes('not found');
}

export class MarketStore {
  hostId: string;
  private readonly request: MarketRequestFn;
  private readonly onChange: () => void;
  private lookup: MarketStringsLookup;
  private generation: number = 0;
  private toastSeq: number = 0;
  private connectTimeoutId: number = -1;
  private searchTimerId: number = -1;
  private communitySearchTimerId: number = -1;

  catalog: MarketCatalog | undefined = undefined;
  catalogError: string | undefined = undefined;
  skills: MarketSkills | undefined = undefined;
  skillsError: string | undefined = undefined;
  kept: MarketSettings | undefined = undefined;
  keys: Record<string, string[]> = {};
  connections: Record<string, MarketConnection> = {};
  status: McpStatus | undefined = undefined;
  search: MarketSearch | undefined = undefined;
  searching: boolean = false;

  // Kettu plugins
  installedPlugins: InstalledKettuPlugin[] = [];
  ownPlugins: AgentOwnPlugins | undefined = undefined;
  pluginsLoaded: boolean = false;
  pluginsSupported: boolean = true;

  // MCP library (discovery, checks, terminal)
  discovery: McpDiscovery | undefined = undefined;
  discoveryFailed: boolean = false;
  mcpChecks: Record<string, McpCheck> = {};
  mcpTerminal: McpTerminalRow[] | undefined = undefined;

  // Workflows library
  workflows: MarketWorkflowEntry[] = [];
  workflowsLoaded: boolean = false;
  workflowsError: string | undefined = undefined;

  // Community & Published
  communityPages: Record<string, CommunityPagesState> = {};
  communityInstalled: CommunityInstalled | undefined = undefined;
  listings: Record<string, ListingReadState> = {};
  account: MarketAccount | undefined = undefined;
  published: MarketPublished | undefined = undefined;
  publishedError: string | undefined = undefined;

  // Interactive UI state
  busy: Set<string> = new Set<string>();
  connecting: ConnectFlowState | undefined = undefined;
  addedForComputer: string[] = [];
  toast: MarketToastState | undefined = undefined;
  query: string = '';
  tab: MarketTab = 'all';

  constructor(hostId: string, request: MarketRequestFn, lookup: MarketStringsLookup, onChange: () => void) {
    this.hostId = hostId;
    this.request = request;
    this.lookup = lookup;
    this.onChange = onChange;
  }

  updateLookup(lookup: MarketStringsLookup): void {
    this.lookup = lookup;
  }

  dispose(): void {
    this.generation++;
    if (this.connectTimeoutId >= 0) {
      clearTimeout(this.connectTimeoutId);
      this.connectTimeoutId = -1;
    }
    if (this.searchTimerId >= 0) {
      clearTimeout(this.searchTimerId);
      this.searchTimerId = -1;
    }
    if (this.communitySearchTimerId >= 0) {
      clearTimeout(this.communitySearchTimerId);
      this.communitySearchTimerId = -1;
    }
  }

  private emit(): void {
    this.onChange();
  }

  private t(zh: string, en: string): string {
    return this.lookup.isZh ? zh : en;
  }

  private async rpc(method: string, params: Object | null = null): Promise<Object | null> {
    return await this.request(this.hostId, method, params);
  }

  showToast(text: string, ok: boolean = true, waiting: boolean = false): void {
    this.toast = { id: ++this.toastSeq, text, ok, waiting };
    this.emit();
  }

  clearToast(): void {
    if (this.toast !== undefined) {
      this.toast = undefined;
      this.emit();
    }
  }

  // ============================================================================
  // Initial load & refresh
  // ============================================================================

  async open(): Promise<void> {
    const gen = ++this.generation;
    await Promise.all([
      this.loadCatalog(false, gen),
      this.loadSkills(false, gen),
      this.loadKept(gen),
      this.loadKeys(gen),
      this.loadConnections(gen),
      this.loadStatus(gen),
      this.loadPlugins(gen),
      this.loadOwnPlugins(false, gen),
      this.loadCommunityInstalled(false, gen),
      this.loadAccount(gen),
      this.loadWorkflows(gen),
      this.loadMcpDiscovery(gen),
      this.loadMcpChecks(gen),
      this.loadMcpTerminal(gen),
      this.loadCommunityForTab(this.tab, false, gen),
    ]);
  }

  async refresh(): Promise<void> {
    const gen = this.generation;
    this.communityPages = {};
    await Promise.all([
      this.loadCatalog(true, gen),
      this.loadSkills(true, gen),
      this.loadKept(gen),
      this.loadConnections(gen),
      this.loadPlugins(gen),
      this.loadOwnPlugins(true, gen),
      this.loadCommunityInstalled(true, gen),
      this.loadAccount(gen),
      this.loadWorkflows(gen),
      this.loadMcpDiscovery(gen),
      this.loadMcpChecks(gen),
      this.loadCommunityForTab(this.tab, true, gen),
    ]);
  }

  async loadCatalog(refresh: boolean = false, gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.catalog', refresh ? { refresh: true } : {});
      if (gen !== this.generation) return;
      this.catalog = parseMarketCatalog(res);
      this.catalogError = undefined;
    } catch (error) {
      if (gen !== this.generation) return;
      this.catalogError = (error as Error).message;
    }
    this.emit();
  }

  async loadSkills(refresh: boolean = false, gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.skills', refresh ? { refresh: true } : {});
      if (gen !== this.generation) return;
      this.skills = parseMarketSkills(res);
      this.skillsError = undefined;
    } catch (error) {
      if (gen !== this.generation) return;
      this.skillsError = (error as Error).message;
    }
    this.emit();
  }

  async loadKept(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('settings.get', null);
      if (gen !== this.generation) return;
      this.kept = parseMarketSettings(res);
      this.emit();
    } catch {
      // Ignore transient settings read failure
    }
  }

  async loadKeys(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.keys', null);
      if (gen !== this.generation) return;
      this.keys = parseMarketKeys(res);
      this.emit();
    } catch {
      // Older hosts may not expose keys
    }
  }

  async loadConnections(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.connections', null);
      if (gen !== this.generation) return;
      this.connections = parseMarketConnections(res);
      this.emit();
    } catch {
      // Ignore
    }
  }

  async loadStatus(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('mcp.status', null);
      if (gen !== this.generation) return;
      this.status = parseMcpStatus(res);
      this.emit();
    } catch {
      // Ignore
    }
  }

  async loadPlugins(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('plugins.list', null);
      if (gen !== this.generation) return;
      this.installedPlugins = parseInstalledPluginList(res);
      this.pluginsSupported = true;
      this.pluginsLoaded = true;
    } catch (error) {
      if (gen !== this.generation) return;
      if (isUnknownMethodError(error as Error)) {
        this.pluginsSupported = false;
        this.installedPlugins = [];
      }
      this.pluginsLoaded = true;
    }
    this.emit();
  }

  async loadOwnPlugins(refresh: boolean = false, gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.ownPlugins', refresh ? { refresh: true } : {});
      if (gen !== this.generation) return;
      this.ownPlugins = parseAgentOwnPlugins(res);
      this.emit();
    } catch {
      // Optional on older hosts
    }
  }

  async loadMcpDiscovery(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.discoverMcp', null);
      if (gen !== this.generation) return;
      this.discovery = parseMcpDiscovery(res);
      this.discoveryFailed = false;
    } catch {
      if (gen !== this.generation) return;
      this.discoveryFailed = true;
    }
    this.emit();
  }

  async loadMcpChecks(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.mcpChecks', null);
      if (gen !== this.generation) return;
      this.mcpChecks = parseMcpChecks(res);
      this.emit();
    } catch {
      // Optional
    }
  }

  async loadMcpTerminal(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.mcpTerminal', null);
      if (gen !== this.generation) return;
      this.mcpTerminal = parseMcpTerminal(res);
      this.emit();
    } catch {
      // Optional
    }
  }

  async loadWorkflows(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('workflows.list', null);
      if (gen !== this.generation) return;
      this.workflows = parseWorkflowEntries(res, this.lookup.locale);
      this.workflowsError = undefined;
      this.workflowsLoaded = true;
    } catch (error) {
      if (gen !== this.generation) return;
      this.workflowsError = (error as Error).message;
      this.workflowsLoaded = true;
    }
    this.emit();
  }

  async loadCommunityInstalled(refresh: boolean = false, gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.communityInstalled', refresh ? { refresh: true } : {});
      if (gen !== this.generation) return;
      this.communityInstalled = parseCommunityInstalled(res);
      this.emit();
    } catch {
      // Optional
    }
  }

  async loadAccount(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.account', null);
      if (gen !== this.generation) return;
      this.account = parseMarketAccount(res);
      if (this.account === undefined) {
        this.published = undefined;
        if (this.tab === 'published') this.tab = 'all';
      } else {
        void this.loadPublished(gen);
      }
      this.emit();
    } catch {
      if (gen !== this.generation) return;
      this.account = undefined;
      this.published = undefined;
      if (this.tab === 'published') this.tab = 'all';
      this.emit();
    }
  }

  async loadPublished(gen: number = this.generation): Promise<void> {
    try {
      const res = await this.rpc('market.published', null);
      if (gen !== this.generation) return;
      this.published = parseMarketPublished(res);
      this.publishedError = undefined;
    } catch (error) {
      if (gen !== this.generation) return;
      this.publishedError = (error as Error).message;
    }
    this.emit();
  }

  // ============================================================================
  // Tabs, Search & Community pagination
  // ============================================================================

  setTab(tab: MarketTab): void {
    if (this.tab === tab) return;
    this.tab = tab;
    this.emit();
    this.scheduleSearch();
    if (tab !== 'installed' && tab !== 'published') {
      void this.loadCommunityForTab(tab, false);
    }
    if (tab === 'published' && this.account !== undefined && this.published === undefined) {
      void this.loadPublished();
    }
  }

  setQuery(next: string): void {
    if (this.query === next) return;
    this.query = next;
    this.emit();
    this.scheduleSearch();
    if (this.tab !== 'installed' && this.tab !== 'published') {
      if (this.communitySearchTimerId >= 0) clearTimeout(this.communitySearchTimerId);
      const targetTab = this.tab;
      this.communitySearchTimerId = setTimeout((): void => {
        this.communitySearchTimerId = -1;
        void this.loadCommunityForTab(targetTab, false);
      }, 350);
    }
  }

  private scheduleSearch(): void {
    if (this.searchTimerId >= 0) {
      clearTimeout(this.searchTimerId);
      this.searchTimerId = -1;
    }
    const text = this.query.trim().slice(0, 100);
    if (text.length < 3 || (this.tab !== 'all' && this.tab !== 'mcp')) {
      if (this.search !== undefined || this.searching) {
        this.search = undefined;
        this.searching = false;
        this.emit();
      }
      return;
    }
    const gen = this.generation;
    this.searchTimerId = setTimeout((): void => {
      this.searchTimerId = -1;
      void this.runRemoteSearch(text, gen);
    }, 300);
  }

  private async runRemoteSearch(text: string, gen: number): Promise<void> {
    this.searching = true;
    this.emit();
    try {
      const res = await this.rpc('market.search', { query: text });
      if (gen !== this.generation || this.query.trim().slice(0, 100) !== text) return;
      this.search = parseMarketSearch(res, text);
    } catch {
      // Ignore search failure
    } finally {
      if (gen === this.generation) {
        this.searching = false;
        this.emit();
      }
    }
  }

  communityScopeKey(tab: MarketTab): string {
    const kind = marketTabCommunityKind(tab) ?? '';
    const q = this.query.trim().slice(0, 100);
    return `${kind}\n${q}`;
  }

  async loadCommunityForTab(tab: MarketTab, refresh: boolean = false, gen: number = this.generation): Promise<void> {
    if (tab === 'installed' || tab === 'published') return;
    const key = this.communityScopeKey(tab);
    const existing = this.communityPages[key];
    if (!refresh && existing !== undefined && (existing.read || existing.loading)) return;
    const kind = marketTabCommunityKind(tab);
    const q = this.query.trim().slice(0, 100);
    this.communityPages[key] = {
      signedIn: existing?.signedIn ?? true,
      items: existing?.items ?? [],
      yours: existing?.yours ?? [],
      next: existing?.next,
      loading: true,
      read: existing?.read ?? false,
    };
    this.emit();
    try {
      const params: Record<string, Object> = {};
      if (q.length > 0) params.q = q;
      if (kind !== undefined) params.kind = kind;
      if (refresh) params.refresh = true;
      const res = await this.rpc('market.community', params);
      if (gen !== this.generation) return;
      const dir = parseCommunityDirectory(res);
      this.communityPages[key] = {
        signedIn: dir.signedIn,
        items: dir.items,
        yours: dir.yours,
        next: dir.next,
        loading: false,
        read: true,
        error: dir.error,
      };
    } catch (error) {
      if (gen !== this.generation) return;
      this.communityPages[key] = {
        signedIn: true,
        items: [],
        yours: [],
        loading: false,
        read: true,
        error: (error as Error).message,
      };
    }
    this.emit();
  }

  async loadMoreCommunity(tab: MarketTab): Promise<void> {
    const key = this.communityScopeKey(tab);
    const pages = this.communityPages[key];
    if (pages === undefined || pages.next === undefined || pages.loading) return;
    const gen = this.generation;
    pages.loading = true;
    pages.moreError = undefined;
    this.emit();
    try {
      const params: Record<string, Object> = { cursor: pages.next };
      const kind = marketTabCommunityKind(tab);
      const q = this.query.trim().slice(0, 100);
      if (q.length > 0) params.q = q;
      if (kind !== undefined) params.kind = kind;
      const res = await this.rpc('market.community', params);
      if (gen !== this.generation) return;
      const page = parseCommunityDirectory(res);
      const seen = new Set<string>(pages.items.map((i: CommunityItem): string => i.id));
      for (let i = 0; i < page.items.length; i++) {
        if (!seen.has(page.items[i].id)) {
          seen.add(page.items[i].id);
          pages.items.push(page.items[i]);
        }
      }
      pages.next = page.next;
    } catch (error) {
      if (gen !== this.generation) return;
      pages.moreError = (error as Error).message;
    }
    pages.loading = false;
    this.emit();
  }

  async loadListing(id: string, fresh: boolean = false): Promise<void> {
    const existing = this.listings[id];
    if (!fresh && existing !== undefined && existing.status === 'read') return;
    const gen = this.generation;
    try {
      const res = await this.rpc('market.communityListing', { id });
      if (gen !== this.generation) return;
      this.listings[id] = { status: 'read', listing: parseCommunityListing(res) };
    } catch (error) {
      if (gen !== this.generation) return;
      this.listings[id] = { status: 'failed', error: (error as Error).message };
    }
    this.emit();
  }

  // ============================================================================
  // Live host events
  // ============================================================================

  handleEvent(event: Record<string, Object>): void {
    const change: MarketConnectionChange | undefined = parseMarketConnectionChange(event);
    if (change !== undefined) {
      this.connections[change.serverId] = change.connection;
      this.finishConnect(change);
      this.emit();
      return;
    }
    const type = typeof event.type === 'string' ? event.type : '';
    if (type === 'market.keysChanged') {
      void this.loadKeys();
    } else if (type === 'market.publishedChanged') {
      void this.loadAccount();
    } else if (type === 'settings.changed') {
      const settings = event.settings as Record<string, Object> | undefined;
      if (settings !== undefined && settings.marketplace !== undefined) {
        this.kept = parseMarketSettings(settings);
        this.emit();
      }
    } else if (type === 'plugins.changed') {
      void this.loadPlugins();
    } else if (type === 'workflows.changed') {
      void this.loadWorkflows();
    } else if (type === 'market.discoveryChanged') {
      void this.loadMcpDiscovery();
      void this.loadMcpTerminal();
    } else if (type === 'market.mcpCheckChanged') {
      const serverId = typeof event.serverId === 'string' ? event.serverId : '';
      if (serverId.length > 0 && event.check !== undefined) {
        this.mcpChecks[serverId] = parseMcpCheck(event.check);
        this.emit();
      }
    }
  }

  // ============================================================================
  // Lookups & helpers
  // ============================================================================

  availableTabs(): MarketTab[] {
    if (this.account !== undefined) {
      return ['all', 'plugins', 'skills', 'mcp', 'workflows', 'installed', 'published'];
    }
    return ['all', 'plugins', 'skills', 'mcp', 'workflows', 'installed'];
  }

  keptServer(id: string): MarketServer | undefined {
    if (this.connecting !== undefined && this.connecting.fresh && this.connecting.serverId === id) {
      return undefined;
    }
    return this.kept?.mcp.find((s: MarketServer): boolean => s.id === id);
  }

  keptSkill(id: string): MarketSkill | undefined {
    return this.kept?.skills.find((s: MarketSkill): boolean => s.id === id);
  }

  pluginById(id: string): InstalledKettuPlugin | undefined {
    return this.installedPlugins.find((p: InstalledKettuPlugin): boolean => p.id === id);
  }

  pluginByListing(listingId: string): InstalledKettuPlugin | undefined {
    return this.installedPlugins.find((p: InstalledKettuPlugin): boolean =>
      p.source.kind === 'kettu' && p.source.id === listingId);
  }

  pluginOfItem(itemId: string): InstalledKettuPlugin | undefined {
    if (!itemId.startsWith('plugin:')) return undefined;
    const rest = itemId.slice(7);
    const colon = rest.indexOf(':');
    if (colon <= 0) return undefined;
    return this.pluginById(rest.slice(0, colon));
  }

  pluginName(plugin: InstalledKettuPlugin): string {
    return pluginPickText(plugin.contents.titles, plugin.contents.title, this.lookup.locale);
  }

  listingWorkflow(listingId: string): MarketWorkflowEntry | undefined {
    return this.workflows.find((w: MarketWorkflowEntry): boolean =>
      w.originKind === 'community' && w.originListingId === listingId);
  }

  communityInstalledHere(listingId: string, kind: string): boolean {
    if (kind === 'skill') return this.keptSkill(communityKeptId(listingId)) !== undefined;
    if (kind === 'workflow') return this.listingWorkflow(listingId) !== undefined;
    if (kind === 'agent-plugin') return this.pluginByListing(listingId) !== undefined;
    return this.keptServer(communityKeptId(listingId)) !== undefined;
  }

  communityUpdateVersion(listingId: string, kind: string): string | undefined {
    let installedVer: string | undefined = undefined;
    if (kind === 'skill') {
      const kept = this.keptSkill(communityKeptId(listingId));
      if (kept === undefined) return undefined;
      installedVer = kept.version;
    } else if (kind === 'workflow') {
      const wf = this.listingWorkflow(listingId);
      if (wf === undefined) return undefined;
      installedVer = wf.originVersion;
    } else if (kind === 'agent-plugin') {
      const plugin = this.pluginByListing(listingId);
      if (plugin === undefined) return undefined;
      installedVer = plugin.contents.version;
    } else {
      const kept = this.keptServer(communityKeptId(listingId));
      if (kept === undefined) return undefined;
      installedVer = kept.version;
    }
    return standingUpdateVersion(this.communityInstalled?.standings[listingId], installedVer);
  }

  updateForKept(id: string, version: string | undefined): string | undefined {
    const listingId = communityListingOfId(id);
    if (listingId === undefined) return undefined;
    return standingUpdateVersion(this.communityInstalled?.standings[listingId], version);
  }

  finishingOnComputer(): string[] {
    return this.addedForComputer.filter((id: string): boolean => {
      if (this.keptServer(id) === undefined) return false;
      const conn = this.connections[id];
      return conn === undefined || conn.state !== 'connected';
    });
  }

  catalogServerById(id: string): CatalogServer | undefined {
    const sections = this.catalog?.sections ?? [];
    for (let i = 0; i < sections.length; i++) {
      const found = sections[i].items.find((s: CatalogServer): boolean => s.id === id);
      if (found !== undefined) return found;
    }
    return this.search?.items.find((s: CatalogServer): boolean => s.id === id);
  }

  catalogSkillById(id: string): CatalogSkill | undefined {
    return this.skills?.catalog.find((s: CatalogSkill): boolean => s.id === id);
  }

  // ============================================================================
  // Mutations: Servers, Keys, OAuth Connect
  // ============================================================================

  private async saveServers(servers: MarketServer[]): Promise<void> {
    const res = await this.rpc('settings.update', {
      patch: { marketplace: { mcp: servers.map(encodeMarketServer) } },
    });
    this.kept = parseMarketSettings(res);
    this.emit();
  }

  private async editServers(put: MarketServer[], remove: string[]): Promise<void> {
    const edit: Record<string, Object> = {};
    if (put.length > 0) edit.put = put.map(encodeMarketServer);
    if (remove.length > 0) edit.remove = remove;
    try {
      const res = await this.rpc('settings.update', {
        patch: { marketplace: { mcpEdit: edit } },
      });
      this.kept = parseMarketSettings(res);
      this.emit();
    } catch (error) {
      const msg = (error as Error).message || '';
      if (msg.includes('marketplace.mcpEdit')) {
        let next = (this.kept?.mcp ?? []).filter((s: MarketServer): boolean => !remove.includes(s.id));
        for (let i = 0; i < put.length; i++) {
          const idx = next.findIndex((s: MarketServer): boolean => s.id === put[i].id);
          if (idx >= 0) next[idx] = put[i];
          else next.push(put[i]);
        }
        await this.saveServers(next);
      } else {
        throw error instanceof Error ? error : new Error(String(error));
      }
    }
  }

  private async saveSkills(skills: MarketSkill[]): Promise<void> {
    const res = await this.rpc('settings.update', {
      patch: { marketplace: { skills: skills.map(encodeMarketSkill) } },
    });
    this.kept = parseMarketSettings(res);
    this.emit();
  }

  private announceReady(name: string, agents: MarketAgents): void {
    if (agents === 'all') {
      this.showToast(this.t(`${name} 已为所有智能体就绪。`, `${name} is ready for every agent.`));
    } else {
      const names = agents.map((id: string): string => this.lookup.agentName(id)).join(this.lookup.isZh ? '、' : ', ');
      this.showToast(this.t(`${name} 已为 ${names} 就绪。`, `${name} is ready for ${names}.`));
    }
  }

  async installServer(
    server: CatalogServer,
    agents: MarketAgents,
    values: Record<string, string>,
    announce: boolean = true,
  ): Promise<boolean> {
    if (this.busy.has(server.id)) return false;
    this.busy.add(server.id);
    this.emit();
    try {
      const others = (this.kept?.mcp ?? []).filter((s: MarketServer): boolean => s.id !== server.id);
      const entry: MarketServer = {
        id: server.id,
        name: marketServerNameForId(server.id, others),
        title: server.title,
        source: marketServerSourceOfId(server.id),
        version: server.version,
        spec: server.spec,
        agents,
        on: true,
      };
      await this.saveServers(others.concat([entry]));
      const filled: Record<string, string> = {};
      let hasFilled = false;
      for (const k of Object.keys(values)) {
        const v = values[k].trim();
        if (v.length > 0) {
          filled[k] = v;
          hasFilled = true;
        }
      }
      if (hasFilled) {
        try {
          const keysRes = await this.rpc('marketplace.setKeys', { patch: { serverId: server.id, values: filled } });
          this.keys = parseMarketKeys(keysRes);
        } catch (keyErr) {
          this.showToast(
            this.t(`已安装 ${server.title}，但密钥未能保存：${(keyErr as Error).message}`,
              `${server.title} is installed, but its keys weren't saved: ${(keyErr as Error).message}`),
            false,
          );
          return true;
        }
      }
      if (announce) this.announceReady(server.title, agents);
      return true;
    } catch (error) {
      this.showToast(
        this.t(`无法安装 ${server.title}：${(error as Error).message}`,
          `Couldn't install ${server.title}: ${(error as Error).message}`),
        false,
      );
      return false;
    } finally {
      this.busy.delete(server.id);
      this.emit();
    }
  }

  async keepForComputer(server: CatalogServer, agents: MarketAgents = 'all'): Promise<void> {
    if (this.keptServer(server.id) === undefined) {
      const ok = await this.installServer(server, agents, {}, false);
      if (!ok) return;
    }
    if (!this.addedForComputer.includes(server.id)) {
      this.addedForComputer = this.addedForComputer.concat([server.id]);
      this.emit();
    }
  }

  async changeKeys(server: MarketServer, values: Record<string, string>): Promise<boolean> {
    const filled: Record<string, string> = {};
    let hasAny = false;
    for (const k of Object.keys(values)) {
      const v = values[k].trim();
      if (v.length > 0) {
        filled[k] = v;
        hasAny = true;
      }
    }
    if (!hasAny || this.busy.has(server.id)) return false;
    this.busy.add(server.id);
    this.emit();
    try {
      const res = await this.rpc('marketplace.setKeys', { patch: { serverId: server.id, values: filled } });
      this.keys = parseMarketKeys(res);
      this.showToast(
        this.t(`已在 ${this.lookup.hostName} 上保存 ${server.title} 的密钥。`,
          `Saved ${server.title}'s keys on ${this.lookup.hostName}.`),
      );
      return true;
    } catch (error) {
      this.showToast(
        this.t(`无法保存 ${server.title} 的密钥：${(error as Error).message}`,
          `Couldn't save ${server.title}'s keys: ${(error as Error).message}`),
        false,
      );
      return false;
    } finally {
      this.busy.delete(server.id);
      this.emit();
    }
  }

  async toggleServerOn(server: MarketServer, on: boolean): Promise<void> {
    const updated: MarketServer = {
      id: server.id, name: server.name, title: server.title, source: server.source,
      version: server.version, spec: server.spec, agents: server.agents, on, restJson: server.restJson,
    };
    try {
      await this.editServers([updated], []);
    } catch (error) {
      this.showToast(this.t(`无法更改 ${server.title}：${(error as Error).message}`,
        `Couldn't change ${server.title}: ${(error as Error).message}`), false);
    }
  }

  async setServerAgents(server: MarketServer, agents: MarketAgents): Promise<void> {
    const updated: MarketServer = {
      id: server.id, name: server.name, title: server.title, source: server.source,
      version: server.version, spec: server.spec, agents, on: server.on, restJson: server.restJson,
    };
    try {
      await this.editServers([updated], []);
    } catch (error) {
      this.showToast(this.t(`无法更改 ${server.title}：${(error as Error).message}`,
        `Couldn't change ${server.title}: ${(error as Error).message}`), false);
    }
  }

  async uninstallServer(server: MarketServer): Promise<void> {
    try {
      await this.editServers([], [server.id]);
      this.showToast(this.t(`已卸载 ${server.title}。`, `${server.title} uninstalled.`));
    } catch (error) {
      this.showToast(this.t(`无法卸载 ${server.title}：${(error as Error).message}`,
        `Couldn't uninstall ${server.title}: ${(error as Error).message}`), false);
    }
  }

  async connectServer(server: CatalogServer | undefined, keptOne: MarketServer | undefined, agents: MarketAgents = 'all'): Promise<void> {
    const id = server?.id ?? keptOne?.id ?? '';
    const title = server?.title ?? keptOne?.title ?? '';
    if (id.length === 0) return;
    if (this.connecting !== undefined && this.connecting.serverId === id && this.connecting.phase === 'starting') return;

    this.connecting = { serverId: id, title, fresh: false, phase: 'starting' };
    this.emit();

    if (server !== undefined && this.keptServer(id) === undefined) {
      this.connecting.fresh = true;
      const others = (this.kept?.mcp ?? []).filter((s: MarketServer): boolean => s.id !== id);
      try {
        await this.saveServers(others.concat([{
          id,
          name: marketServerNameForId(id, others),
          title,
          source: marketServerSourceOfId(id),
          version: server.version,
          spec: server.spec,
          agents,
          on: true,
        }]));
      } catch (error) {
        this.connecting = { serverId: id, title, fresh: false, phase: 'failed', error: (error as Error).message };
        this.emit();
        return;
      }
      if (this.connecting?.serverId !== id) {
        await this.dropFreshServer(id);
        return;
      }
    }

    let start: ConnectStart;
    try {
      const res = await this.rpc('market.connect', { serverId: id });
      start = parseConnectStart(res);
    } catch (error) {
      await this.failConnect(id, (error as Error).message);
      return;
    }

    if (this.connecting === undefined || this.connecting.serverId !== id || this.connecting.phase !== 'starting') {
      void this.rpc('market.cancelConnect', { loginId: start.loginId }).catch((): void => {});
      return;
    }
    this.connecting = {
      serverId: id,
      title,
      fresh: this.connecting.fresh,
      phase: 'waiting',
      start,
    };
    this.emit();

    if (this.connectTimeoutId >= 0) clearTimeout(this.connectTimeoutId);
    const loginId = start.loginId;
    this.connectTimeoutId = setTimeout((): void => {
      this.connectTimeoutId = -1;
      if (this.connecting !== undefined && this.connecting.phase === 'waiting' && this.connecting.start?.loginId === loginId) {
        void this.rpc('market.cancelConnect', { loginId }).catch((): void => {});
        void this.failConnect(id, this.t('登录超时，未完成连接。', 'It timed out before the sign-in finished.'));
      }
    }, 300_000);
  }

  private finishConnect(change: MarketConnectionChange): void {
    const flow = this.connecting;
    if (flow === undefined || flow.phase !== 'waiting' || flow.start?.loginId !== change.loginId) return;
    if (this.connectTimeoutId >= 0) {
      clearTimeout(this.connectTimeoutId);
      this.connectTimeoutId = -1;
    }
    if (change.connection.state === 'connected') {
      this.connecting = undefined;
      const server = this.keptServer(flow.serverId);
      if (server !== undefined && server.agents !== 'all') {
        const names = server.agents.map((aid: string): string => this.lookup.agentName(aid)).join(this.lookup.isZh ? '、' : ', ');
        this.showToast(this.t(`已连接 ${flow.title}。${names} 可以使用它。`, `Connected ${flow.title}. ${names} can use it.`));
      } else {
        this.showToast(this.t(`已连接 ${flow.title}。所有智能体都可以使用它。`, `Connected ${flow.title}. Every agent can use it.`));
      }
    } else {
      const why = change.error ?? change.connection.message ?? change.connection.reason ??
        this.t('登录未完成。', 'The sign-in did not finish.');
      void this.failConnect(flow.serverId, why);
    }
  }

  private async failConnect(id: string, why: string): Promise<void> {
    const flow = this.connecting;
    if (flow === undefined || flow.serverId !== id) return;
    if (flow.fresh) await this.dropFreshServer(id);
    this.connecting = { serverId: id, title: flow.title, fresh: false, phase: 'failed', error: why };
    this.emit();
  }

  private async dropFreshServer(id: string): Promise<void> {
    try {
      await this.saveServers((this.kept?.mcp ?? []).filter((s: MarketServer): boolean => s.id !== id));
    } catch {
      // Ignore cleanup error
    }
  }

  async cancelConnect(): Promise<void> {
    const flow = this.connecting;
    if (flow === undefined) return;
    this.connecting = undefined;
    if (this.connectTimeoutId >= 0) {
      clearTimeout(this.connectTimeoutId);
      this.connectTimeoutId = -1;
    }
    this.emit();
    if (flow.phase === 'waiting' && flow.start !== undefined) {
      void this.rpc('market.cancelConnect', { loginId: flow.start.loginId }).catch((): void => {});
    }
    if (flow.fresh) {
      await this.dropFreshServer(flow.serverId);
    }
  }

  async disconnectServer(server: MarketServer): Promise<void> {
    try {
      await this.rpc('market.disconnect', { serverId: server.id });
      this.connections[server.id] = { state: 'disconnected' };
      this.showToast(this.t(`已断开 ${server.title}。`, `Disconnected from ${server.title}.`));
    } catch (error) {
      this.showToast(this.t(`无法断开 ${server.title}：${(error as Error).message}`,
        `Couldn't disconnect ${server.title}: ${(error as Error).message}`), false);
    }
  }

  // ============================================================================
  // Mutations: Skills
  // ============================================================================

  async installSkill(source: SkillSource, agents: MarketAgents, busyKey: string): Promise<boolean> {
    if (this.busy.has(busyKey)) return false;
    this.busy.add(busyKey);
    this.emit();
    try {
      const res = await this.rpc('market.addSkill', { source: encodeSkillSource(source) });
      const parsed = parseMarketSkill(res);
      if (parsed === undefined) throw new Error('Invalid skill response');
      parsed.agents = agents;
      parsed.on = true;
      const others = (this.kept?.skills ?? []).filter((s: MarketSkill): boolean => s.id !== parsed.id);
      await this.saveSkills(others.concat([parsed]));
      this.announceReady(marketTitle(parsed.name), agents);
      return true;
    } catch (error) {
      this.showToast(this.t(`无法添加 Skill：${(error as Error).message}`,
        `Couldn't add the skill: ${(error as Error).message}`), false);
      return false;
    } finally {
      this.busy.delete(busyKey);
      this.emit();
    }
  }

  async toggleSkillOn(skill: MarketSkill, on: boolean): Promise<void> {
    const next = (this.kept?.skills ?? []).map((s: MarketSkill): MarketSkill =>
      s.id === skill.id ? {
        id: s.id, name: s.name, description: s.description, source: s.source,
        origin: s.origin, version: s.version, agents: s.agents, on,
      } : s);
    try {
      await this.saveSkills(next);
    } catch (error) {
      this.showToast(this.t(`无法更改 ${marketTitle(skill.name)}：${(error as Error).message}`,
        `Couldn't change ${marketTitle(skill.name)}: ${(error as Error).message}`), false);
    }
  }

  async setSkillAgents(skill: MarketSkill, agents: MarketAgents): Promise<void> {
    const next = (this.kept?.skills ?? []).map((s: MarketSkill): MarketSkill =>
      s.id === skill.id ? {
        id: s.id, name: s.name, description: s.description, source: s.source,
        origin: s.origin, version: s.version, agents, on: s.on,
      } : s);
    try {
      await this.saveSkills(next);
    } catch (error) {
      this.showToast(this.t(`无法更改 ${marketTitle(skill.name)}：${(error as Error).message}`,
        `Couldn't change ${marketTitle(skill.name)}: ${(error as Error).message}`), false);
    }
  }

  async removeSkill(skill: MarketSkill): Promise<void> {
    try {
      const next = (this.kept?.skills ?? []).filter((s: MarketSkill): boolean => s.id !== skill.id);
      await this.saveSkills(next);
      this.showToast(this.t(`已移除 ${marketTitle(skill.name)}。`, `${marketTitle(skill.name)} removed.`));
    } catch (error) {
      this.showToast(this.t(`无法移除 ${marketTitle(skill.name)}：${(error as Error).message}`,
        `Couldn't remove ${marketTitle(skill.name)}: ${(error as Error).message}`), false);
    }
  }

  // ============================================================================
  // Mutations: Community Skills, Workflows, Bundles & Reports
  // ============================================================================

  async installCommunitySkill(listingId: string, agents: MarketAgents): Promise<boolean> {
    const ok = await this.installSkill({ kind: 'kettu', id: listingId }, agents, `skill:${communityKeptId(listingId)}`);
    if (ok) void this.loadCommunityInstalled(true);
    return ok;
  }

  async updateCommunitySkill(kept: MarketSkill): Promise<void> {
    const listingId = communityListingOfId(kept.id);
    if (listingId === undefined) return;
    const key = `community:${listingId}`;
    if (this.busy.has(key)) return;
    this.busy.add(key);
    this.emit();
    try {
      const res = await this.rpc('market.addSkill', { source: encodeSkillSource({ kind: 'kettu', id: listingId }) });
      const skill = parseMarketSkill(res);
      if (skill === undefined) throw new Error('Invalid skill response');
      skill.agents = kept.agents;
      skill.on = kept.on;
      const next = (this.kept?.skills ?? []).map((s: MarketSkill): MarketSkill => s.id === kept.id ? skill : s);
      await this.saveSkills(next);
      void this.loadCommunityInstalled(true);
      this.showToast(this.t(`${marketTitle(skill.name)} 已更新至 ${skill.version ?? ''}。`,
        `${marketTitle(skill.name)} updated to ${skill.version ?? ''}.`));
    } catch (error) {
      this.showToast(this.t(`无法更新 ${marketTitle(kept.name)}：${(error as Error).message}`,
        `Couldn't update ${marketTitle(kept.name)}: ${(error as Error).message}`), false);
    } finally {
      this.busy.delete(key);
      this.emit();
    }
  }

  async addCommunityWorkflow(listingId: string, name: string, update: boolean = false): Promise<MarketWorkflowEntry | undefined> {
    const key = `community:${listingId}`;
    if (this.busy.has(key)) return undefined;
    this.busy.add(key);
    this.emit();
    try {
      const res = await this.rpc('market.addCommunityWorkflow', { id: listingId });
      const entry = parseWorkflowEntry(res, this.lookup.locale);
      if (entry !== undefined) {
        this.upsertWorkflow(entry);
      }
      void this.loadCommunityInstalled(true);
      const shown = entry?.name ?? name;
      this.showToast(update
        ? this.t(`${shown} 已更新。批准新版本后即可使用。`, `${shown} updated. Approve the new version to use it.`)
        : this.t(`已添加 ${shown}。批准后即可用于启动任务。`, `Added ${shown}. Approve it to start tasks with it.`));
      return entry;
    } catch (error) {
      this.showToast(
        this.t(`无法${update ? '更新' : '添加'} ${name}：${(error as Error).message}`,
          `Couldn't ${update ? 'update' : 'install'} ${name}: ${(error as Error).message}`),
        false,
      );
      return undefined;
    } finally {
      this.busy.delete(key);
      this.emit();
    }
  }

  async prepareBundle(listingId: string, name: string, kept: MarketServer | undefined): Promise<BundleStepResult> {
    const key = `community:${listingId}`;
    if (this.busy.has(key)) return { action: 'done' };
    this.busy.add(key);
    this.emit();
    try {
      const res = await this.rpc('market.bundlePrepare', { id: listingId });
      const plan = parseBundlePlan(res);
      if (plan.blocked !== undefined) return { action: 'blocked', plan };
      const keptKeys = kept !== undefined ? (this.keys[kept.id] ?? []) : [];
      const prev = plan.previous ?? {};
      const asks = plan.inputs.some((input): boolean => {
        if (input.env !== undefined && input.env.length > 0) return input.required && !keptKeys.includes(input.env);
        return input.required && (prev[input.key] ?? '').trim().length === 0 && input.defaultValue === undefined;
      });
      if (kept !== undefined ? !asks : plan.inputs.length === 0) {
        await this.commitBundle(plan, prev, kept);
        return { action: 'done' };
      }
      return { action: 'ask', plan };
    } catch (error) {
      this.showToast(this.t(`无法安装 ${name}：${(error as Error).message}`,
        `Couldn't install ${name}: ${(error as Error).message}`), false);
      return { action: 'done' };
    } finally {
      this.busy.delete(key);
      this.emit();
    }
  }

  async commitBundle(plan: BundlePlan, values: Record<string, string>, updating: MarketServer | undefined): Promise<boolean> {
    if (plan.token === undefined) return false;
    const split = bundlePlanSplit(plan, values);
    try {
      const res = await this.rpc('market.bundleCommit', { token: plan.token, values: split.args });
      const serverObj = parseMarketCatalog({ sections: [{ id: 'tmp', items: [res] }] }).sections[0]?.items[0];
      if (serverObj === undefined) throw new Error('Invalid bundle commit response');
      if (updating !== undefined) {
        const next = (this.kept?.mcp ?? []).map((s: MarketServer): MarketServer =>
          s.id === updating.id ? {
            id: s.id, name: s.name, title: serverObj.title, source: s.source,
            version: serverObj.version, spec: serverObj.spec, agents: s.agents, on: s.on, restJson: s.restJson,
          } : s);
        await this.saveServers(next);
        if (Object.keys(split.env).length > 0) {
          const keysRes = await this.rpc('marketplace.setKeys', { patch: { serverId: updating.id, values: split.env } });
          this.keys = parseMarketKeys(keysRes);
        }
        void this.loadCommunityInstalled(true);
        this.showToast(this.t(`${serverObj.title} 已更新至 ${serverObj.version}。`, `${serverObj.title} updated to ${serverObj.version}.`));
        return true;
      }
      const ok = await this.installServer(serverObj, 'all', split.env);
      if (ok) void this.loadCommunityInstalled(true);
      return ok;
    } catch (error) {
      this.showToast(this.t(`无法安装 ${plan.name}：${(error as Error).message}`,
        `Couldn't install ${plan.name}: ${(error as Error).message}`), false);
      return false;
    }
  }

  cancelBundle(plan: BundlePlan | undefined): void {
    if (plan?.token === undefined) return;
    void this.rpc('market.bundleCancel', { token: plan.token }).catch((): void => {});
  }

  async reportCommunity(listingId: string, message: string): Promise<void> {
    await this.rpc('market.reportCommunity', { id: listingId, message });
    this.showToast(this.t('已向 Kettu 市场发送举报。', 'Report sent to the Kettu Marketplace.'));
  }

  // ============================================================================
  // Mutations: Kettu Plugins
  // ============================================================================

  async inspectPlugin(source: PluginSource): Promise<PluginPlan> {
    const res = await this.rpc('plugins.inspect', { source: encodePluginSource(source) });
    return parsePluginPlan(res);
  }

  async installPluginPlan(plan: PluginPlan): Promise<InstalledKettuPlugin> {
    const res = await this.rpc('plugins.install', { token: plan.token });
    const plugin = parseInstalledPlugin(res);
    if (plugin === undefined) throw new Error('Invalid plugin response');
    this.upsertPlugin(plugin);
    this.showToast(this.t(`已安装 ${this.pluginName(plugin)}。`, `${this.pluginName(plugin)} installed.`));
    return plugin;
  }

  discardPluginPlan(token: string): void {
    void this.rpc('plugins.discard', { token }).catch((): void => {});
  }

  async setPluginEnabled(plugin: InstalledKettuPlugin, enabled: boolean): Promise<void> {
    try {
      const res = await this.rpc('plugins.setEnabled', { pluginId: plugin.id, enabled });
      const updated = parseInstalledPlugin(res);
      if (updated !== undefined) this.upsertPlugin(updated);
    } catch (error) {
      this.showToast(this.t(`无法更改 ${this.pluginName(plugin)}：${(error as Error).message}`,
        `Couldn't change ${this.pluginName(plugin)}: ${(error as Error).message}`), false);
    }
  }

  async uninstallPlugin(plugin: InstalledKettuPlugin): Promise<void> {
    try {
      await this.rpc('plugins.uninstall', { pluginId: plugin.id });
      this.installedPlugins = this.installedPlugins.filter((p: InstalledKettuPlugin): boolean => p.id !== plugin.id);
      this.showToast(this.t(`已卸载 ${this.pluginName(plugin)}。`, `${this.pluginName(plugin)} uninstalled.`));
    } catch (error) {
      this.showToast(this.t(`无法卸载 ${this.pluginName(plugin)}：${(error as Error).message}`,
        `Couldn't uninstall ${this.pluginName(plugin)}: ${(error as Error).message}`), false);
    }
  }

  async checkPluginUpdate(plugin: InstalledKettuPlugin): Promise<void> {
    const key = `plugin:${plugin.id}`;
    if (this.busy.has(key)) return;
    this.busy.add(key);
    this.emit();
    try {
      const res = await this.rpc('plugins.checkUpdates', { pluginId: plugin.id });
      this.installedPlugins = parseInstalledPluginList(res);
      this.showToast(this.t('已检查更新。', 'Checked for updates.'));
    } catch (error) {
      this.showToast(this.t(`无法检查更新：${(error as Error).message}`,
        `Couldn't check for updates: ${(error as Error).message}`), false);
    } finally {
      this.busy.delete(key);
      this.emit();
    }
  }

  async applyPluginUpdate(pluginId: string): Promise<void> {
    const res = await this.rpc('plugins.applyUpdate', { pluginId });
    const updated = parseInstalledPlugin(res);
    if (updated !== undefined) {
      this.upsertPlugin(updated);
      this.showToast(this.t(`已更新 ${this.pluginName(updated)}。`, `${this.pluginName(updated)} updated.`));
    }
  }

  async declinePluginUpdate(pluginId: string): Promise<void> {
    const res = await this.rpc('plugins.declineUpdate', { pluginId });
    const updated = parseInstalledPlugin(res);
    if (updated !== undefined) this.upsertPlugin(updated);
  }

  async rollBackPlugin(plugin: InstalledKettuPlugin): Promise<void> {
    try {
      const res = await this.rpc('plugins.rollBack', { pluginId: plugin.id });
      const updated = parseInstalledPlugin(res);
      if (updated !== undefined) {
        this.upsertPlugin(updated);
        this.showToast(this.t(`已回退 ${this.pluginName(updated)}。`, `Rolled back ${this.pluginName(updated)}.`));
      }
    } catch (error) {
      this.showToast(this.t(`无法回退：${(error as Error).message}`, `Couldn't roll back: ${(error as Error).message}`), false);
    }
  }

  private upsertPlugin(plugin: InstalledKettuPlugin): void {
    const idx = this.installedPlugins.findIndex((p: InstalledKettuPlugin): boolean => p.id === plugin.id);
    if (idx >= 0) {
      const next = this.installedPlugins.slice();
      next[idx] = plugin;
      this.installedPlugins = next;
    } else {
      this.installedPlugins = this.installedPlugins.concat([plugin]);
    }
    this.emit();
  }

  // ============================================================================
  // Mutations: Workflows & MCP Library
  // ============================================================================

  private upsertWorkflow(entry: MarketWorkflowEntry): void {
    const idx = this.workflows.findIndex((w: MarketWorkflowEntry): boolean => w.id === entry.id);
    if (idx >= 0) {
      const next = this.workflows.slice();
      next[idx] = entry;
      this.workflows = next;
    } else {
      this.workflows = this.workflows.concat([entry]);
    }
    this.emit();
  }

  async addWorkflowUrl(url: string): Promise<MarketWorkflowEntry> {
    const res = await this.rpc('workflows.add', { url });
    const entry = parseWorkflowEntry(res, this.lookup.locale);
    if (entry === undefined) throw new Error('Invalid workflow response');
    this.upsertWorkflow(entry);
    this.showToast(this.t(`已添加 ${entry.name}。批准后即可使用。`, `Added ${entry.name}. Approve it to use it.`));
    return entry;
  }

  async approveWorkflow(id: string): Promise<void> {
    const res = await this.rpc('workflows.approve', { id });
    const entry = parseWorkflowEntry(res, this.lookup.locale);
    if (entry !== undefined) this.upsertWorkflow(entry);
    this.showToast(this.t('已批准工作流。', 'Workflow approved.'));
  }

  async deleteWorkflow(id: string): Promise<void> {
    await this.rpc('workflows.delete', { id });
    this.workflows = this.workflows.filter((w: MarketWorkflowEntry): boolean => w.id !== id);
    this.emit();
    this.showToast(this.t('已删除工作流。', 'Workflow deleted.'));
  }

  async checkMcpServer(serverId: string): Promise<void> {
    this.mcpChecks[serverId] = { state: 'checking' };
    this.emit();
    try {
      await this.rpc('market.checkMcp', { serverId });
    } catch (error) {
      delete this.mcpChecks[serverId];
      this.emit();
      this.showToast(this.t(`无法检查此服务器：${(error as Error).message}`,
        `Could not check this server: ${(error as Error).message}`), false);
    }
  }

  async dismissDiscoveryNotice(): Promise<void> {
    const id = this.discovery?.notice;
    if (id === undefined) return;
    try {
      await this.rpc('market.dismissMcpNotice', { id });
      await this.loadMcpDiscovery();
    } catch {
      // Ignore
    }
  }

  async previewMcpText(text: string): Promise<McpDiscoveryRow[]> {
    const res = await this.rpc('market.previewMcp', { text });
    const list = Array.isArray(res) ? res : [];
    const out: McpDiscoveryRow[] = [];
    for (let i = 0; i < list.length; i++) {
      const parsed = parseMcpDiscoveryRow(list[i]);
      if (parsed !== undefined) out.push(parsed);
    }
    return out;
  }

  async addMcpFromPreview(rows: McpDiscoveryRow[], agents: MarketAgents): Promise<boolean> {
    const choices: Record<string, Object>[] = rows.map((row: McpDiscoveryRow): Record<string, Object> => ({
      id: row.id,
      name: row.name,
      agents: agents === 'all' ? 'all' : agents,
      sourceId: row.sources[0]?.id ?? '',
    }));
    await this.rpc('market.addMcp', { choices });
    await this.loadKept();
    await this.loadMcpDiscovery();
    this.showToast(this.t('已添加 MCP 服务器。', 'MCP server added.'));
    return true;
  }
}
