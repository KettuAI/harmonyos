// Pure TypeScript wire decoders and serializers for Kettu Marketplace, Plugins, MCP Library,
// and Workflows RPCs & live events.
// Mirrors KettuKit HostClient+Marketplace.swift, HostClient+Plugins.swift, HostClient+Mcp.swift.

import type {
  AgentOwnPlugin,
  AgentOwnPlugins,
  AgentOwnSkill,
  BuiltInSkill,
  BundleInput,
  BundlePlan,
  BundleRef,
  CatalogSection,
  CatalogServer,
  CatalogSkill,
  CommunityDirectory,
  CommunityInstalled,
  CommunityItem,
  CommunityListing,
  CommunityStanding,
  ConnectStart,
  InstalledKettuPlugin,
  MarketAccount,
  MarketAgents,
  MarketCatalog,
  MarketConnection,
  MarketConnectionChange,
  MarketListing,
  MarketPublished,
  MarketSearch,
  MarketServer,
  MarketSettings,
  MarketSkill,
  MarketSkills,
  MarketWorkflowEntry,
  MarketWorkflowStep,
  McpCheck,
  McpDiscovery,
  McpDiscoveryError,
  McpDiscoveryRow,
  McpDiscoverySource,
  McpInput,
  McpSpec,
  McpStatus,
  McpStatusPlace,
  McpStatusServer,
  McpStatusTool,
  McpTerminalRow,
  MineListing,
  MineListingVersion,
  PluginContents,
  PluginHeldUpdate,
  PluginItem,
  PluginPlan,
  PluginScript,
  PluginServer,
  PluginSetting,
  PluginSkill,
  PluginSource,
  PluginTool,
  PublishDraft,
  SkillSource,
} from '../model/MarketModels';
import type { MarketPublishAdds } from '../model/ThreadRequestModels';

type WireObj = Record<string, unknown>;

function asObj(value: unknown): WireObj | undefined {
  return value !== null && typeof value === 'object' && !Array.isArray(value) ? value as WireObj : undefined;
}

function asArr(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function str(value: unknown, fallback: string = ''): string {
  return typeof value === 'string' ? value : fallback;
}

function optStr(value: unknown): string | undefined {
  return typeof value === 'string' && value.length > 0 ? value : undefined;
}

function num(value: unknown, fallback: number = 0): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
}

function optNum(value: unknown): number | undefined {
  return typeof value === 'number' && Number.isFinite(value) ? value : undefined;
}

function bool(value: unknown, fallback: boolean = false): boolean {
  return typeof value === 'boolean' ? value : fallback;
}

function strArr(value: unknown): string[] {
  const out: string[] = [];
  for (const item of asArr(value)) {
    if (typeof item === 'string') out.push(item);
  }
  return out;
}

function strMap(value: unknown): Record<string, string> {
  const raw = asObj(value);
  const out: Record<string, string> = {};
  if (raw === undefined) return out;
  for (const key of Object.keys(raw)) {
    if (typeof raw[key] === 'string') out[key] = raw[key] as string;
  }
  return out;
}

export function parseMarketAgents(value: unknown): MarketAgents {
  if (Array.isArray(value)) return strArr(value);
  return 'all';
}

export function parseMcpSpec(value: unknown): McpSpec {
  const raw = asObj(value) ?? {};
  const type = str(raw.type, 'stdio');
  const isRemote = type === 'http';
  const inputs: McpInput[] = [];
  const rawInputs = asArr(isRemote ? raw.headers : raw.env);
  for (const entry of rawInputs) {
    const obj = asObj(entry);
    if (obj === undefined || obj.input !== true) continue;
    const name = str(obj.name);
    if (name.length === 0) continue;
    inputs.push({
      name,
      secret: obj.secret === true,
      required: obj.required === true,
      description: optStr(obj.description),
      prefix: optStr(obj.prefix),
    });
  }
  const oauth = asObj(raw.oauth);
  const argsArr = Array.isArray(raw.args) ? strArr(raw.args) : undefined;
  let rawJson = '{}';
  try {
    rawJson = JSON.stringify(raw);
  } catch {
    rawJson = '{}';
  }
  return {
    type,
    url: isRemote ? optStr(raw.url) : undefined,
    transport: optStr(raw.transport),
    oauthFlow: isRemote ? optStr(oauth?.flow) : undefined,
    command: !isRemote ? optStr(raw.command) : undefined,
    args: argsArr,
    inputs,
    rawJson,
  };
}

const MODELED_SERVER_KEYS = new Set<string>(['id', 'name', 'title', 'source', 'version', 'spec', 'agents', 'on']);

export function parseMarketServer(value: unknown): MarketServer | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const name = str(raw.name);
  if (id.length === 0 || name.length === 0) return undefined;
  const rest: WireObj = {};
  let hasRest = false;
  for (const key of Object.keys(raw)) {
    if (!MODELED_SERVER_KEYS.has(key)) {
      rest[key] = raw[key];
      hasRest = true;
    }
  }
  return {
    id,
    name,
    title: str(raw.title, name),
    source: str(raw.source, 'registry'),
    version: optStr(raw.version),
    spec: parseMcpSpec(raw.spec),
    agents: parseMarketAgents(raw.agents),
    on: bool(raw.on, true),
    restJson: hasRest ? JSON.stringify(rest) : undefined,
  };
}

export function encodeMarketServer(server: MarketServer): WireObj {
  let base: WireObj = {};
  if (server.restJson !== undefined && server.restJson.length > 0) {
    try {
      const parsed = asObj(JSON.parse(server.restJson));
      if (parsed !== undefined) base = parsed;
    } catch {
      base = {};
    }
  }
  let specObj: unknown = {};
  try {
    specObj = JSON.parse(server.spec.rawJson);
  } catch {
    specObj = server.spec.type === 'http'
      ? { type: 'http', url: server.spec.url ?? '' }
      : { type: 'stdio', command: server.spec.command ?? '', args: server.spec.args ?? [] };
  }
  base.id = server.id;
  base.name = server.name;
  base.title = server.title;
  base.source = server.source;
  base.version = server.version ?? null;
  base.spec = specObj;
  base.agents = server.agents === 'all' ? 'all' : server.agents.slice();
  base.on = server.on;
  return base;
}

export function parseMarketSkill(value: unknown): MarketSkill | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const name = str(raw.name);
  if (id.length === 0 || name.length === 0) return undefined;
  return {
    id,
    name,
    description: str(raw.description),
    source: str(raw.source, 'catalog'),
    origin: str(raw.origin),
    version: optStr(raw.version),
    agents: parseMarketAgents(raw.agents),
    on: bool(raw.on, true),
  };
}

export function encodeMarketSkill(skill: MarketSkill): WireObj {
  return {
    id: skill.id,
    name: skill.name,
    description: skill.description,
    source: skill.source,
    origin: skill.origin,
    version: skill.version ?? null,
    agents: skill.agents === 'all' ? 'all' : skill.agents.slice(),
    on: skill.on,
  };
}

export function encodeSkillSource(source: SkillSource): WireObj {
  if (source.kind === 'github') return { kind: 'github', url: source.url ?? '' };
  if (source.kind === 'local') return { kind: 'local', path: source.path ?? '' };
  if (source.kind === 'kettu') return { kind: 'kettu', id: source.id ?? '' };
  return { kind: 'catalog', id: source.id ?? '' };
}

export function parseMarketSettings(value: unknown): MarketSettings {
  const root = asObj(value);
  const market = asObj(root?.marketplace) ?? root;
  const mcp: MarketServer[] = [];
  for (const item of asArr(market?.mcp)) {
    const parsed = parseMarketServer(item);
    if (parsed !== undefined) mcp.push(parsed);
  }
  const skills: MarketSkill[] = [];
  for (const item of asArr(market?.skills)) {
    const parsed = parseMarketSkill(item);
    if (parsed !== undefined) skills.push(parsed);
  }
  return { mcp, skills };
}

export function parseCatalogServer(value: unknown): CatalogServer | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  if (id.length === 0) return undefined;
  return {
    id,
    title: str(raw.title, id),
    publisher: str(raw.publisher),
    official: bool(raw.official, false),
    description: str(raw.description),
    version: str(raw.version),
    updated: optStr(raw.updated),
    repository: optStr(raw.repository),
    website: optStr(raw.website),
    brand: optStr(raw.brand),
    spec: parseMcpSpec(raw.spec),
  };
}

export function parseMarketCatalog(value: unknown): MarketCatalog {
  const raw = asObj(value);
  const sections: CatalogSection[] = [];
  for (const entry of asArr(raw?.sections)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const id = str(obj.id);
    if (id.length === 0) continue;
    const items: CatalogServer[] = [];
    for (const item of asArr(obj.items)) {
      const parsed = parseCatalogServer(item);
      if (parsed !== undefined) items.push(parsed);
    }
    sections.push({ id, items });
  }
  return {
    sections,
    fetchedAt: optNum(raw?.fetchedAt),
    error: optStr(raw?.error),
  };
}

export function parseMarketSearch(value: unknown, fallbackQuery: string): MarketSearch {
  const raw = asObj(value);
  const items: CatalogServer[] = [];
  for (const item of asArr(raw?.items)) {
    const parsed = parseCatalogServer(item);
    if (parsed !== undefined) items.push(parsed);
  }
  return {
    query: str(raw?.query, fallbackQuery),
    items,
    error: optStr(raw?.error),
  };
}

export function parseMarketSkills(value: unknown): MarketSkills {
  const raw = asObj(value);
  const catalog: CatalogSkill[] = [];
  for (const entry of asArr(raw?.catalog)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const id = str(obj.id);
    const name = str(obj.name);
    if (id.length === 0 || name.length === 0) continue;
    catalog.push({
      id,
      name,
      description: str(obj.description),
      publisher: str(obj.publisher),
      official: bool(obj.official, false),
      repository: str(obj.repository),
      path: str(obj.path),
      version: optStr(obj.version),
    });
  }
  const own: AgentOwnSkill[] = [];
  for (const entry of asArr(raw?.own)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const name = str(obj.name);
    if (name.length === 0) continue;
    own.push({
      agentId: str(obj.agentId),
      name,
      description: str(obj.description),
      path: str(obj.path),
      enabled: bool(obj.enabled, true),
      plugin: optStr(obj.plugin),
    });
  }
  let builtIn: BuiltInSkill[] | undefined = undefined;
  if (Array.isArray(raw?.builtIn)) {
    builtIn = [];
    for (const entry of raw.builtIn as unknown[]) {
      const obj = asObj(entry);
      if (obj === undefined) continue;
      const name = str(obj.name);
      if (name.length > 0) builtIn.push({ name, description: str(obj.description) });
    }
  }
  return {
    catalog,
    own,
    error: optStr(raw?.error),
    builtIn,
  };
}

export function parseMarketKeys(value: unknown): Record<string, string[]> {
  const raw = asObj(value);
  const out: Record<string, string[]> = {};
  if (raw === undefined) return out;
  for (const key of Object.keys(raw)) {
    out[key] = strArr(raw[key]);
  }
  return out;
}

export function parseMarketConnection(value: unknown): MarketConnection {
  const raw = asObj(value);
  const state = str(raw?.state, 'disconnected');
  if (state === 'connected') {
    return { state: 'connected', account: optStr(raw?.account) };
  }
  if (state === 'needs-reconnect') {
    return { state: 'needs-reconnect', reason: str(raw?.reason) };
  }
  if (state === 'error') {
    return { state: 'error', message: str(raw?.message) };
  }
  return { state: 'disconnected' };
}

export function parseMarketConnections(value: unknown): Record<string, MarketConnection> {
  const raw = asObj(value);
  const out: Record<string, MarketConnection> = {};
  if (raw === undefined) return out;
  for (const key of Object.keys(raw)) {
    out[key] = parseMarketConnection(raw[key]);
  }
  return out;
}

export function parseConnectStart(value: unknown): ConnectStart {
  const raw = asObj(value);
  const kindRaw = str(raw?.kind, 'open');
  const loginId = str(raw?.loginId);
  if (kindRaw === 'browser') {
    return { kind: 'browser', loginId, url: str(raw?.url) };
  }
  if (kindRaw === 'device') {
    return {
      kind: 'device',
      loginId,
      userCode: str(raw?.userCode),
      verificationUri: str(raw?.verificationUri),
      expiresAt: optNum(raw?.expiresAt),
    };
  }
  return { kind: 'open', loginId };
}

export function parseMarketConnectionChange(value: unknown): MarketConnectionChange | undefined {
  const raw = asObj(value);
  if (raw === undefined || raw.type !== 'market.connectionChanged') return undefined;
  const serverId = str(raw.serverId);
  if (serverId.length === 0) return undefined;
  return {
    serverId,
    connection: parseMarketConnection(raw.connection),
    loginId: optStr(raw.loginId),
    error: optStr(raw.error),
  };
}

export function parseMcpStatus(value: unknown): McpStatus {
  const raw = asObj(value);
  const servers: McpStatusServer[] = [];
  for (const entry of asArr(raw?.servers)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const tools: McpStatusTool[] = [];
    for (const tool of asArr(obj.tools)) {
      const tObj = asObj(tool);
      if (tObj !== undefined && typeof tObj.name === 'string') {
        tools.push({ name: tObj.name, description: str(tObj.description) });
      }
    }
    servers.push({
      name: str(obj.name),
      title: str(obj.title, str(obj.name)),
      builtIn: bool(obj.builtIn, false),
      running: bool(obj.running, false),
      error: optStr(obj.error),
      tools,
    });
  }
  const places: McpStatusPlace[] = [];
  for (const entry of asArr(raw?.places)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    places.push({
      agentId: str(obj.agentId),
      path: str(obj.path),
      exists: bool(obj.exists, false),
      project: str(obj.project),
      listCommand: optStr(obj.listCommand),
    });
  }
  return { servers, places };
}

function parseAdds(value: unknown): MarketPublishAdds[] | undefined {
  if (!Array.isArray(value)) return undefined;
  const out: MarketPublishAdds[] = [];
  for (const item of value) {
    const obj = asObj(item);
    if (obj === undefined) continue;
    const label = str(obj.label);
    if (label.length > 0) {
      out.push({ label, items: strArr(obj.items) });
    }
  }
  return out;
}

export function parseCommunityItem(value: unknown): CommunityItem | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const name = str(raw.name);
  if (id.length === 0 || name.length === 0) return undefined;
  return {
    id,
    handle: str(raw.handle),
    slug: str(raw.slug, id),
    name,
    kind: str(raw.kind, 'skill'),
    harness: optStr(raw.harness),
    description: str(raw.description),
    visibility: str(raw.visibility, 'public'),
    version: optStr(raw.version),
    installs: optNum(raw.installs),
    updatedAt: str(raw.updatedAt),
    official: typeof raw.official === 'boolean' ? raw.official : undefined,
    steps: Array.isArray(raw.steps) ? strArr(raw.steps) : undefined,
    waits: Array.isArray(raw.waits) ? strArr(raw.waits) : undefined,
    adds: parseAdds(raw.adds),
  };
}

export function parseCommunityDirectory(value: unknown): CommunityDirectory {
  const raw = asObj(value);
  const items: CommunityItem[] = [];
  for (const entry of asArr(raw?.items)) {
    const parsed = parseCommunityItem(entry);
    if (parsed !== undefined) items.push(parsed);
  }
  const yours: CommunityItem[] = [];
  for (const entry of asArr(raw?.yours)) {
    const parsed = parseCommunityItem(entry);
    if (parsed !== undefined) yours.push(parsed);
  }
  return {
    signedIn: bool(raw?.signedIn, true),
    items,
    next: optStr(raw?.next),
    yours,
    error: optStr(raw?.error),
  };
}

export function parseCommunityListing(value: unknown): CommunityListing {
  const raw = asObj(value);
  const state = str(raw?.state, 'gone');
  if (state === 'taken-down') return { state: 'taken-down' };
  if (state !== 'listed') return { state: 'gone' };
  const lObj = asObj(raw?.listing);
  if (lObj === undefined) return { state: 'gone' };
  const listing: MarketListing = {
    id: str(lObj.id),
    handle: str(lObj.handle),
    slug: str(lObj.slug),
    name: str(lObj.name),
    kind: str(lObj.kind, 'skill'),
    harness: optStr(lObj.harness),
    description: str(lObj.description),
    about: optStr(lObj.about),
    visibility: str(lObj.visibility, 'public'),
    version: str(lObj.version),
    versions: strArr(lObj.versions),
    adds: parseAdds(lObj.adds),
    installs: num(lObj.installs, 0),
    updatedAt: str(lObj.updatedAt),
    mine: bool(lObj.mine, false),
    official: typeof lObj.official === 'boolean' ? lObj.official : undefined,
  };
  const server = parseCatalogServer(raw?.server);
  let bundle: BundleRef | undefined = undefined;
  const bObj = asObj(raw?.bundle);
  if (bObj !== undefined) {
    const from = str(bObj.from, 'upload') === 'url' ? 'url' : 'upload';
    bundle = { from, size: optNum(bObj.size), url: optStr(bObj.url) };
  }
  return { state: 'listed', listing, server, bundle };
}

export function parseCommunityInstalled(value: unknown): CommunityInstalled {
  const raw = asObj(value);
  const rawStandings = asObj(raw?.standings);
  const standings: Record<string, CommunityStanding> = {};
  if (rawStandings !== undefined) {
    for (const id of Object.keys(rawStandings)) {
      const sObj = asObj(rawStandings[id]);
      if (sObj === undefined) continue;
      const stateRaw = str(sObj.state, 'unknown');
      const state = (stateRaw === 'listed' || stateRaw === 'unlisted' || stateRaw === 'taken-down' || stateRaw === 'gone')
        ? stateRaw : 'unknown';
      standings[id] = {
        state,
        current: optStr(sObj.current),
        versions: strArr(sObj.versions),
        error: optStr(sObj.error),
      };
    }
  }
  return { standings };
}

export function parseBundlePlan(value: unknown): BundlePlan {
  const raw = asObj(value) ?? {};
  const inputs: BundleInput[] = [];
  for (const entry of asArr(raw.inputs)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const key = str(obj.key);
    if (key.length === 0) continue;
    inputs.push({
      key,
      title: str(obj.title, key),
      description: optStr(obj.description),
      type: str(obj.type, 'string'),
      secret: bool(obj.secret, false),
      required: bool(obj.required, false),
      multiple: bool(obj.multiple, false),
      defaultValue: optStr(obj['default']),
      min: optNum(obj.min),
      max: optNum(obj.max),
      env: optStr(obj.env),
      args: bool(obj.args, false),
    });
  }
  const prevObj = asObj(raw.previous);
  return {
    token: optStr(raw.token),
    name: str(raw.name),
    version: str(raw.version),
    type: str(raw.type, 'node'),
    runs: str(raw.runs),
    inputs,
    blocked: optStr(raw.blocked),
    previous: prevObj !== undefined ? strMap(prevObj) : undefined,
  };
}

// ============================================================================
// Plugins decoders
// ============================================================================

export function parsePluginSource(value: unknown): PluginSource {
  const raw = asObj(value);
  const kind = str(raw?.kind, 'local');
  if (kind === 'github') return { kind: 'github', url: str(raw?.url) };
  if (kind === 'kettu') return { kind: 'kettu', id: str(raw?.id) };
  return { kind: 'local', path: str(raw?.path) };
}

export function encodePluginSource(source: PluginSource): WireObj {
  if (source.kind === 'github') return { kind: 'github', url: source.url ?? '' };
  if (source.kind === 'kettu') return { kind: 'kettu', id: source.id ?? '' };
  return { kind: 'local', path: source.path ?? '' };
}

function parsePluginItems(value: unknown): PluginItem[] {
  const out: PluginItem[] = [];
  for (const entry of asArr(value)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const name = str(obj.name);
    if (name.length > 0) {
      out.push({ name, title: optStr(obj.title), description: str(obj.description), path: str(obj.path) });
    }
  }
  return out;
}

export function parsePluginContents(value: unknown): PluginContents {
  const raw = asObj(value) ?? {};
  const skills: PluginSkill[] = [];
  for (const entry of asArr(raw.skills)) {
    const obj = asObj(entry);
    if (obj !== undefined && typeof obj.name === 'string') {
      skills.push({ name: obj.name, description: str(obj.description), path: str(obj.path) });
    }
  }
  const servers: PluginServer[] = [];
  for (const entry of asArr(raw.servers)) {
    const obj = asObj(entry);
    if (obj !== undefined && typeof obj.name === 'string') {
      servers.push({ name: obj.name, type: str(obj.type, 'stdio'), runs: str(obj.runs) });
    }
  }
  const settings: PluginSetting[] = [];
  for (const entry of asArr(raw.settings)) {
    const obj = asObj(entry);
    if (obj !== undefined && typeof obj.key === 'string') {
      settings.push({
        key: obj.key,
        type: str(obj.type, 'string'),
        title: str(obj.title, obj.key),
        description: optStr(obj.description),
        required: typeof obj.required === 'boolean' ? obj.required : undefined,
      });
    }
  }
  const tools: PluginTool[] = [];
  for (const entry of asArr(raw.tools)) {
    const obj = asObj(entry);
    if (obj !== undefined && typeof obj.name === 'string') {
      tools.push({ name: obj.name, description: str(obj.description) });
    }
  }
  const scriptObj = asObj(raw.script);
  const script: PluginScript | undefined = scriptObj !== undefined
    ? { entry: str(scriptObj.entry), api: num(scriptObj.api, 1) } : undefined;
  const name = str(raw.name);
  return {
    name,
    title: str(raw.title, name),
    description: str(raw.description),
    version: optStr(raw.version),
    author: optStr(raw.author),
    homepage: optStr(raw.homepage),
    repository: optStr(raw.repository),
    license: optStr(raw.license),
    titles: strMap(raw.titles),
    descriptions: strMap(raw.descriptions),
    icon: optStr(raw.icon),
    skills,
    servers,
    commands: parsePluginItems(raw.commands),
    roles: parsePluginItems(raw.roles),
    workflows: parsePluginItems(raw.workflows),
    themes: parsePluginItems(raw.themes),
    templates: parsePluginItems(raw.templates),
    script,
    permissions: strArr(raw.permissions),
    settings,
    tools,
    hooks: bool(raw.hooks, false),
    warnings: strArr(raw.warnings),
  };
}

export function parseInstalledPlugin(value: unknown): InstalledKettuPlugin | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  if (id.length === 0) return undefined;
  const keptObj = asObj(raw.kept);
  const prevObj = asObj(raw.previous);
  const heldObj = asObj(raw.held);
  const held: PluginHeldUpdate | undefined = heldObj !== undefined ? {
    version: optStr(heldObj.version),
    revision: str(heldObj.revision),
    script: bool(heldObj.script, false),
    permissions: strArr(heldObj.permissions),
    declared: Array.isArray(heldObj.declared) ? strArr(heldObj.declared) : undefined,
    foundAt: num(heldObj.foundAt, 0),
  } : undefined;
  return {
    id,
    source: parsePluginSource(raw.source),
    development: bool(raw.development, false),
    enabled: bool(raw.enabled, true),
    installedAt: num(raw.installedAt, 0),
    updatedAt: num(raw.updatedAt, 0),
    revision: optStr(raw.revision),
    origin: optStr(raw.origin),
    contents: parsePluginContents(raw.contents),
    kept: {
      skills: strArr(keptObj?.skills),
      servers: strArr(keptObj?.servers),
      workflows: strArr(keptObj?.workflows),
    },
    previous: prevObj !== undefined ? { version: optStr(prevObj.version), revision: optStr(prevObj.revision) } : undefined,
    held,
    updateError: optStr(raw.updateError),
    scriptState: optStr(raw.scriptState),
  };
}

export function parseInstalledPluginList(value: unknown): InstalledKettuPlugin[] {
  const raw = asObj(value);
  const list = Array.isArray(value) ? value : asArr(raw?.plugins);
  const out: InstalledKettuPlugin[] = [];
  for (const item of list) {
    const parsed = parseInstalledPlugin(item);
    if (parsed !== undefined) out.push(parsed);
  }
  return out;
}

export function parsePluginPlan(value: unknown): PluginPlan {
  const raw = asObj(value) ?? {};
  return {
    token: str(raw.token),
    source: parsePluginSource(raw.source),
    contents: parsePluginContents(raw.contents),
    replaces: optStr(raw.replaces),
    blocked: optStr(raw.blocked),
  };
}

export function parseAgentOwnPlugins(value: unknown): AgentOwnPlugins {
  const raw = asObj(value);
  const plugins: AgentOwnPlugin[] = [];
  for (const entry of asArr(raw?.plugins)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const id = str(obj.id);
    if (id.length === 0) continue;
    plugins.push({
      id,
      harness: str(obj.harness),
      agentId: str(obj.agentId),
      version: optStr(obj.version),
      enabled: bool(obj.enabled, true),
    });
  }
  return { plugins };
}

// ============================================================================
// MCP Discovery, Checks & Terminal decoders
// ============================================================================

function parseDiscoverySource(value: unknown): McpDiscoverySource {
  const raw = asObj(value) ?? {};
  return {
    id: str(raw.id, str(raw.path)),
    agentId: optStr(raw.agentId),
    app: optStr(raw.app),
    path: str(raw.path),
    name: str(raw.name),
    keys: strArr(raw.keys),
    project: optStr(raw.project),
  };
}

export function parseMcpDiscoveryRow(value: unknown): McpDiscoveryRow | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id, str(raw.name));
  if (id.length === 0) return undefined;
  const sources: McpDiscoverySource[] = [];
  for (const entry of asArr(raw.sources)) {
    sources.push(parseDiscoverySource(entry));
  }
  return {
    id,
    name: str(raw.name, id),
    spec: parseMcpSpec(raw.spec),
    sources,
    status: str(raw.status, 'found'),
    isNew: bool(raw.isNew, false),
    nameConflict: bool(raw.nameConflict, false),
    differentKeys: strArr(raw.differentKeys),
  };
}

export function parseMcpDiscovery(value: unknown): McpDiscovery {
  const raw = asObj(value);
  const servers: McpDiscoveryRow[] = [];
  for (const entry of asArr(raw?.servers)) {
    const parsed = parseMcpDiscoveryRow(entry);
    if (parsed !== undefined) servers.push(parsed);
  }
  const errors: McpDiscoveryError[] = [];
  for (const entry of asArr(raw?.errors)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    errors.push({
      source: parseDiscoverySource(obj.source),
      reason: str(obj.reason),
      line: optNum(obj.line),
    });
  }
  return { servers, errors, notice: optStr(raw?.notice) };
}

export function parseMcpCheck(value: unknown): McpCheck {
  const raw = asObj(value);
  const stateRaw = str(raw?.state, 'off');
  if (stateRaw === 'checking' || stateRaw === 'connected' || stateRaw === 'needs-sign-in' || stateRaw === 'error') {
    return {
      state: stateRaw,
      tools: optNum(raw?.tools),
      reason: optStr(raw?.reason),
      message: optStr(raw?.message),
    };
  }
  return { state: 'off' };
}

export function parseMcpChecks(value: unknown): Record<string, McpCheck> {
  const raw = asObj(value);
  const out: Record<string, McpCheck> = {};
  if (raw === undefined) return out;
  for (const key of Object.keys(raw)) {
    out[key] = parseMcpCheck(raw[key]);
  }
  return out;
}

export function parseMcpTerminal(value: unknown): McpTerminalRow[] {
  const out: McpTerminalRow[] = [];
  for (const entry of asArr(value)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const target = str(obj.target);
    if (target.length === 0) continue;
    out.push({
      target,
      kind: str(obj.kind),
      state: str(obj.state),
      path: optStr(obj.path),
      count: optNum(obj.count),
      driftCount: optNum(obj.driftCount),
    });
  }
  return out;
}

// ============================================================================
// Workflows Library & Published decoders
// ============================================================================

export function parseWorkflowEntry(value: unknown, locale: string): MarketWorkflowEntry | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  if (id.length === 0) return undefined;
  const wf = asObj(raw.workflow);
  const locales = asObj(wf?.locales);
  const shortLoc = locale.split('-')[0] || locale;
  const locObj = asObj(locales?.[locale]) ?? asObj(locales?.[shortLoc]) ?? asObj(locales?.['en']);
  const locSteps = asObj(locObj?.steps);

  const steps: MarketWorkflowStep[] = [];
  for (const entry of asArr(wf?.steps)) {
    const sObj = asObj(entry);
    if (sObj === undefined) continue;
    const stepId = str(sObj.id);
    if (stepId.length === 0) continue;
    const toolsObj = asObj(sObj.tools);
    steps.push({
      id: stepId,
      name: optStr(locSteps?.[stepId]) ?? str(sObj.name, stepId),
      by: str(sObj.by, 'agent'),
      youReview: bool(sObj.youReview, false),
      prompt: optStr(sObj.prompt),
      mcpTools: strArr(toolsObj?.mcp),
      skillTools: strArr(toolsObj?.skills),
    });
  }
  const origin = asObj(raw.origin);
  return {
    id,
    source: str(raw.source, 'user'),
    name: optStr(locObj?.name) ?? optStr(wf?.name) ?? str(raw.name, id),
    description: optStr(locObj?.description) ?? optStr(wf?.description),
    approval: str(raw.approval, 'approved'),
    originKind: optStr(origin?.kind),
    originUrl: optStr(origin?.url),
    originFileName: optStr(origin?.name),
    originAgentId: optStr(origin?.agentId),
    originListingId: optStr(origin?.id),
    originVersion: optStr(origin?.version),
    originHandle: optStr(origin?.handle),
    originSlug: optStr(origin?.slug),
    file: optStr(raw.file),
    problems: strArr(raw.problems),
    steps,
  };
}

export function parseWorkflowEntries(value: unknown, locale: string): MarketWorkflowEntry[] {
  const raw = asObj(value);
  const list = Array.isArray(value) ? value : asArr(raw?.workflows ?? raw?.entries);
  const out: MarketWorkflowEntry[] = [];
  for (const item of list) {
    const parsed = parseWorkflowEntry(item, locale);
    if (parsed !== undefined) out.push(parsed);
  }
  return out;
}

export function parseMarketAccount(value: unknown): MarketAccount | undefined {
  const raw = asObj(value);
  const acc = asObj(raw?.account) ?? raw;
  if (acc === undefined) return undefined;
  const email = optStr(acc.email);
  const name = optStr(acc.name);
  if (email === undefined && name === undefined) return undefined;
  return { name, email };
}

export function parseMarketPublished(value: unknown): MarketPublished {
  const raw = asObj(value);
  const account = parseMarketAccount(raw?.account);
  const mine = asObj(raw?.mine);
  const publisher = asObj(mine?.publisher);
  const storage = asObj(mine?.storage);
  const listings: MineListing[] = [];
  for (const entry of asArr(mine?.listings)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const id = str(obj.id);
    if (id.length === 0) continue;
    const installsObj = asObj(obj.installs);
    const versions: MineListingVersion[] = [];
    for (const v of asArr(obj.versions)) {
      const vObj = asObj(v);
      if (vObj !== undefined && typeof vObj.version === 'string') {
        versions.push({
          version: vObj.version,
          status: str(vObj.status, 'live'),
          notes: optStr(vObj.notes),
          publishedAt: optStr(vObj.publishedAt),
        });
      }
    }
    listings.push({
      id,
      handle: str(obj.handle),
      slug: str(obj.slug),
      name: str(obj.name),
      kind: str(obj.kind, 'skill'),
      description: str(obj.description),
      visibility: str(obj.visibility, 'public'),
      current: optStr(obj.current),
      totalInstalls: num(installsObj?.total, 0),
      weekInstalls: num(installsObj?.week, 0),
      updatedAt: str(obj.updatedAt),
      versions,
    });
  }
  const drafts: PublishDraft[] = [];
  for (const entry of asArr(raw?.drafts)) {
    const obj = asObj(entry);
    if (obj === undefined) continue;
    const id = str(obj.id);
    const manifest = asObj(obj.manifest);
    if (id.length === 0) continue;
    drafts.push({
      id,
      path: str(obj.path),
      name: str(manifest?.name, str(obj.id)),
      slug: str(manifest?.slug),
      kind: str(manifest?.kind, 'skill'),
      description: str(manifest?.description),
      version: optStr(manifest?.version),
      listingId: optStr(obj.listingId),
      error: optStr(obj.error),
    });
  }
  return {
    account,
    error: optStr(raw?.error),
    handle: optStr(publisher?.handle),
    storageBytes: optNum(storage?.bytes),
    storageLimit: optNum(storage?.limit),
    listings,
    drafts,
  };
}
