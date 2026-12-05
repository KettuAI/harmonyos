// Domain models and pure logic for Kettu Marketplace (MCP servers, Skills, Kettu Plugins,
// Workflows, Kettu Community Marketplace, and Published items).
// 1:1 ArkTS-strict port of Kettu for iOS KettuKit MarketplaceTypes, MarketCommunityTypes,
// PluginTypes, McpTypes, and MarketplaceView/MarketplaceModel helpers.

import type { MarketPublishAdds } from './ThreadRequestModels';

export type MarketTab =
  | 'all'
  | 'plugins'
  | 'skills'
  | 'mcp'
  | 'workflows'
  | 'installed'
  | 'published';

export const ALL_MARKET_TABS: MarketTab[] = [
  'all',
  'plugins',
  'skills',
  'mcp',
  'workflows',
  'installed',
  'published',
];

export type MarketAgents = 'all' | string[];

export function marketAgentsIncludes(agents: MarketAgents, agentId: string): boolean {
  if (agents === 'all') return true;
  return agents.includes(agentId);
}

export function marketAgentTakesSkills(agentId: string): boolean {
  const harness = agentId.split('~')[0].toLowerCase();
  return harness !== 'pi';
}

export function marketAgentsIds(agents: MarketAgents, availableIds: string[], forSkills: boolean = false): string[] {
  const allowed = forSkills ? availableIds.filter((id: string): boolean => marketAgentTakesSkills(id)) : availableIds.slice();
  if (agents === 'all') return allowed;
  return allowed.filter((id: string): boolean => agents.includes(id));
}

export function marketAgentsSetting(
  current: MarketAgents,
  agentId: string,
  on: boolean,
  availableIds: string[],
  forSkills: boolean = false,
): MarketAgents {
  const allowed = forSkills ? availableIds.filter((id: string): boolean => marketAgentTakesSkills(id)) : availableIds.slice();
  const next = new Set<string>(marketAgentsIds(current, availableIds, forSkills));
  if (on) {
    next.add(agentId);
  } else {
    next.delete(agentId);
  }
  const allIncluded = allowed.every((id: string): boolean => next.has(id));
  if (allIncluded) return 'all';
  return allowed.filter((id: string): boolean => next.has(id));
}

export function marketAgentsFromChosen(
  chosenIds: string[],
  availableIds: string[],
  forSkills: boolean = false,
): MarketAgents {
  const allowed = forSkills ? availableIds.filter((id: string): boolean => marketAgentTakesSkills(id)) : availableIds.slice();
  const chosenSet = new Set<string>(chosenIds);
  if (allowed.length > 0 && allowed.every((id: string): boolean => chosenSet.has(id))) {
    return 'all';
  }
  return allowed.filter((id: string): boolean => chosenSet.has(id));
}

export interface McpInput {
  name: string;
  secret: boolean;
  required: boolean;
  description?: string;
  prefix?: string;
}

export interface McpSpec {
  type: string;
  url?: string;
  transport?: string;
  oauthFlow?: string;
  command?: string;
  args?: string[];
  inputs: McpInput[];
  /** Preserved raw JSON object serialized as string so writes never drop unknown host fields. */
  rawJson: string;
}

export function mcpSpecIsRemote(spec: McpSpec): boolean {
  return spec.type === 'http';
}

export function mcpSpecRuns(spec: McpSpec): string {
  if (spec.type === 'http' && spec.url !== undefined && spec.url.length > 0) {
    return spec.url;
  }
  const parts: string[] = [];
  if (spec.command !== undefined && spec.command.length > 0) {
    parts.push(spec.command);
  }
  if (spec.args !== undefined) {
    for (let i = 0; i < spec.args.length; i++) {
      parts.push(spec.args[i]);
    }
  }
  return parts.join(' ');
}

export function mcpSpecHost(spec: McpSpec): string {
  const url = spec.url ?? '';
  const match = /^https?:\/\/([^\/?#]+)/i.exec(url);
  return match ? match[1] : mcpSpecRuns(spec);
}

export function mcpSpecCommandBase(spec: McpSpec): string {
  const cmd = spec.command ?? mcpSpecRuns(spec);
  const parts = cmd.split(/[\\/]/);
  return parts[parts.length - 1] || cmd;
}

export interface MarketConnection {
  state: 'connected' | 'disconnected' | 'needs-reconnect' | 'error';
  account?: string;
  reason?: string;
  message?: string;
}

export interface ConnectStart {
  kind: 'browser' | 'device' | 'open';
  loginId: string;
  url?: string;
  userCode?: string;
  verificationUri?: string;
  expiresAt?: number;
}

export interface MarketConnectionChange {
  serverId: string;
  connection: MarketConnection;
  loginId?: string;
  error?: string;
}

export interface MarketServer {
  id: string;
  name: string;
  title: string;
  source: string;
  version?: string;
  spec: McpSpec;
  agents: MarketAgents;
  on: boolean;
  /** Preserved raw extra fields serialized as JSON string for lossless write-back. */
  restJson?: string;
}

export function marketServerNameForId(id: string, kept: MarketServer[]): string {
  const slashParts = id.split('/');
  const last = slashParts[slashParts.length - 1] || id;
  const plain = (text: string): string => {
    let out = text.toLowerCase().replace(/[^a-z0-9_-]+/g, '-');
    out = out.replace(/-{2,}/g, '-');
    out = out.replace(/^[^a-z0-9]+/, '').replace(/[-_]+$/, '');
    return out;
  };
  const trimmed = last.replace(/^mcp[-_]?(?:server)?[-_]?/i, '').replace(/[-_]?mcp(?:[-_]?server)?$/i, '');
  const shortName = plain(trimmed);
  const base = (shortName.length > 0 ? shortName : plain(last)).slice(0, 40);
  const valid = /^[a-z0-9][a-z0-9_-]{0,47}$/.test(base);
  const taken = new Set<string>(['kettu']);
  for (let i = 0; i < kept.length; i++) {
    taken.add(kept[i].name);
  }
  const start = valid ? base : 'server';
  if (!taken.has(start)) return start;
  let n = 2;
  while (taken.has(`${start}-${n}`)) {
    n++;
  }
  return `${start}-${n}`;
}

export interface CatalogServer {
  id: string;
  title: string;
  publisher: string;
  official: boolean;
  description: string;
  version: string;
  updated?: string;
  repository?: string;
  website?: string;
  brand?: string;
  spec: McpSpec;
}

export interface CatalogSection {
  id: string;
  items: CatalogServer[];
}

export interface MarketCatalog {
  sections: CatalogSection[];
  fetchedAt?: number;
  error?: string;
}

export interface MarketSearch {
  query: string;
  items: CatalogServer[];
  error?: string;
}

export interface MarketSkill {
  id: string;
  name: string;
  description: string;
  source: string;
  origin: string;
  version?: string;
  agents: MarketAgents;
  on: boolean;
}

export interface CatalogSkill {
  id: string;
  name: string;
  description: string;
  publisher: string;
  official: boolean;
  repository: string;
  path: string;
  version?: string;
}

export interface AgentOwnSkill {
  agentId: string;
  name: string;
  description: string;
  path: string;
  enabled: boolean;
  plugin?: string;
}

export interface BuiltInSkill {
  name: string;
  description: string;
}

export interface MarketSkills {
  catalog: CatalogSkill[];
  own: AgentOwnSkill[];
  error?: string;
  builtIn?: BuiltInSkill[];
}

export interface SkillSource {
  kind: 'catalog' | 'github' | 'local' | 'kettu';
  id?: string;
  url?: string;
  path?: string;
}

export interface McpStatusTool {
  name: string;
  description: string;
}

export interface McpStatusServer {
  name: string;
  title: string;
  builtIn: boolean;
  running: boolean;
  error?: string;
  tools: McpStatusTool[];
}

export interface McpStatusPlace {
  agentId: string;
  path: string;
  exists: boolean;
  project: string;
  listCommand?: string;
}

export interface McpStatus {
  servers: McpStatusServer[];
  places: McpStatusPlace[];
}

export interface MarketSettings {
  mcp: MarketServer[];
  skills: MarketSkill[];
}

// ============================================================================
// Kettu Community Marketplace
// ============================================================================

export type ListingVisibility = 'public' | 'private' | 'unlisted' | string;

export interface CommunityItem {
  id: string;
  handle: string;
  slug: string;
  name: string;
  kind: string;
  harness?: string;
  description: string;
  visibility: ListingVisibility;
  version?: string;
  installs?: number;
  updatedAt: string;
  official?: boolean;
  steps?: string[];
  waits?: string[];
  adds?: MarketPublishAdds[];
}

export interface CommunityDirectory {
  signedIn: boolean;
  items: CommunityItem[];
  next?: string;
  yours: CommunityItem[];
  error?: string;
}

export interface MarketListing {
  id: string;
  handle: string;
  slug: string;
  name: string;
  kind: string;
  harness?: string;
  description: string;
  about?: string;
  visibility: ListingVisibility;
  version: string;
  versions: string[];
  adds?: MarketPublishAdds[];
  installs: number;
  updatedAt: string;
  mine: boolean;
  official?: boolean;
}

export interface BundleRef {
  from: 'upload' | 'url';
  size?: number;
  url?: string;
}

export interface CommunityListing {
  state: 'listed' | 'taken-down' | 'gone';
  listing?: MarketListing;
  server?: CatalogServer;
  bundle?: BundleRef;
}

export interface CommunityStanding {
  state: 'listed' | 'unlisted' | 'taken-down' | 'gone' | 'unknown';
  current?: string;
  versions: string[];
  error?: string;
}

export interface CommunityInstalled {
  standings: Record<string, CommunityStanding>;
}

export interface BundleInput {
  key: string;
  title: string;
  description?: string;
  type: string;
  secret: boolean;
  required: boolean;
  multiple: boolean;
  defaultValue?: string;
  min?: number;
  max?: number;
  env?: string;
  args: boolean;
}

export interface BundlePlan {
  token?: string;
  name: string;
  version: string;
  type: string;
  runs: string;
  inputs: BundleInput[];
  blocked?: string;
  previous?: Record<string, string>;
}

export interface BundleSplitValues {
  args: Record<string, string>;
  env: Record<string, string>;
}

export function bundlePlanSplit(plan: BundlePlan, values: Record<string, string>): BundleSplitValues {
  const args: Record<string, string> = {};
  const env: Record<string, string> = {};
  for (let i = 0; i < plan.inputs.length; i++) {
    const input = plan.inputs[i];
    const value = (values[input.key] ?? '').trim();
    if (input.env !== undefined && input.env.length > 0 && value.length > 0) {
      env[input.env] = value;
    }
    if (input.args) {
      args[input.key] = value;
    }
  }
  return { args, env };
}

export function communityKeptId(listingId: string): string {
  return `kettu:${listingId}`;
}

export function communityListingOfId(keptId: string): string | undefined {
  if (!keptId.startsWith('kettu:')) return undefined;
  const rest = keptId.slice(6);
  return /^[a-z2-7]{10}$/.test(rest) ? rest : undefined;
}

export function marketServerSourceOfId(id: string): string {
  return communityListingOfId(id) !== undefined ? 'kettu' : 'registry';
}

interface SemverParts {
  major: number;
  minor: number;
  patch: number;
  pre?: string;
}

function parseSemver(version: string): SemverParts | undefined {
  const match = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$/.exec(version);
  if (!match) return undefined;
  return {
    major: Number(match[1]),
    minor: Number(match[2]),
    patch: Number(match[3]),
    pre: match[4],
  };
}

export function compareMarketVersion(a: string, b: string): number {
  const x = parseSemver(a);
  const y = parseSemver(b);
  if (x === undefined || y === undefined) {
    return a < b ? -1 : a === b ? 0 : 1;
  }
  if (x.major !== y.major) return x.major - y.major;
  if (x.minor !== y.minor) return x.minor - y.minor;
  if (x.patch !== y.patch) return x.patch - y.patch;
  if (x.pre === undefined && y.pre === undefined) return 0;
  if (x.pre === undefined) return 1;
  if (y.pre === undefined) return -1;
  return x.pre.localeCompare(y.pre, undefined, { numeric: true });
}

export function standingUpdateVersion(standing: CommunityStanding | undefined, installed: string | undefined): string | undefined {
  if (standing === undefined || installed === undefined) return undefined;
  if (standing.state !== 'listed' && standing.state !== 'unlisted') return undefined;
  const current = standing.current;
  if (current === undefined || current === installed) return undefined;
  if (compareMarketVersion(current, installed) > 0 || !standing.versions.includes(installed)) {
    return current;
  }
  return undefined;
}

// ============================================================================
// Kettu Plugins
// ============================================================================

export interface PluginSource {
  kind: 'local' | 'github' | 'kettu';
  path?: string;
  url?: string;
  id?: string;
}

export interface PluginItem {
  name: string;
  title?: string;
  description: string;
  path: string;
}

export interface PluginSkill {
  name: string;
  description: string;
  path: string;
}

export interface PluginServer {
  name: string;
  type: string;
  runs: string;
}

export interface PluginSetting {
  key: string;
  type: string;
  title: string;
  description?: string;
  required?: boolean;
}

export interface PluginTool {
  name: string;
  description: string;
}

export interface PluginScript {
  entry: string;
  api: number;
}

export interface PluginContents {
  name: string;
  title: string;
  description: string;
  version?: string;
  author?: string;
  homepage?: string;
  repository?: string;
  license?: string;
  titles: Record<string, string>;
  descriptions: Record<string, string>;
  icon?: string;
  skills: PluginSkill[];
  servers: PluginServer[];
  commands: PluginItem[];
  roles: PluginItem[];
  workflows: PluginItem[];
  themes: PluginItem[];
  templates: PluginItem[];
  script?: PluginScript;
  permissions: string[];
  settings: PluginSetting[];
  tools: PluginTool[];
  hooks: boolean;
  warnings: string[];
}

export type PluginTagKind = 'skill' | 'server' | 'command' | 'role' | 'workflow' | 'theme' | 'template' | 'script';

export interface PluginTag {
  kind: PluginTagKind;
  count: number;
  name?: string;
}

export function pluginPickText(texts: Record<string, string>, fallback: string, locale: string): string {
  const shortLoc = locale.split('-')[0] || locale;
  return texts[locale] ?? texts[shortLoc] ?? texts['en'] ?? fallback;
}

export function pluginItemCount(contents: PluginContents): number {
  return contents.skills.length + contents.servers.length + contents.commands.length +
    contents.roles.length + contents.workflows.length + contents.themes.length + contents.templates.length;
}

export function pluginTagsFromContents(contents: PluginContents): PluginTag[] {
  const tags: PluginTag[] = [];
  if (contents.skills.length > 0) tags.push({ kind: 'skill', count: contents.skills.length });
  if (contents.servers.length > 0) {
    tags.push({
      kind: 'server',
      count: contents.servers.length,
      name: contents.servers.length === 1 ? contents.servers[0].name : undefined,
    });
  }
  if (contents.commands.length > 0) tags.push({ kind: 'command', count: contents.commands.length });
  if (contents.roles.length > 0) tags.push({ kind: 'role', count: contents.roles.length });
  if (contents.workflows.length > 0) tags.push({ kind: 'workflow', count: contents.workflows.length });
  if (contents.themes.length > 0) tags.push({ kind: 'theme', count: contents.themes.length });
  if (contents.templates.length > 0) tags.push({ kind: 'template', count: contents.templates.length });
  if (contents.script !== undefined) tags.push({ kind: 'script', count: 1 });
  return tags;
}

export function pluginTagsFromAdds(adds: MarketPublishAdds[] | undefined): PluginTag[] {
  if (adds === undefined || adds.length === 0) return [];
  const labelKinds: [string, PluginTagKind][] = [
    ['skills', 'skill'],
    ['servers', 'server'],
    ['commands', 'command'],
    ['roles', 'role'],
    ['workflows', 'workflow'],
    ['themes', 'theme'],
    ['templates', 'template'],
  ];
  const tags: PluginTag[] = [];
  for (let i = 0; i < labelKinds.length; i++) {
    const label = labelKinds[i][0];
    const kind = labelKinds[i][1];
    const items: string[] = [];
    for (let j = 0; j < adds.length; j++) {
      if (adds[j].label === label) {
        for (let k = 0; k < adds[j].items.length; k++) items.push(adds[j].items[k]);
      }
    }
    if (items.length > 0) {
      tags.push({ kind, count: items.length, name: kind === 'server' && items.length === 1 ? items[0] : undefined });
    }
  }
  if (adds.some((entry: MarketPublishAdds): boolean => entry.label === 'script')) {
    tags.push({ kind: 'script', count: 1 });
  }
  return tags;
}

export interface PluginHeldUpdate {
  version?: string;
  revision: string;
  script: boolean;
  permissions: string[];
  declared?: string[];
  foundAt: number;
}

export interface InstalledPluginKept {
  skills: string[];
  servers: string[];
  workflows: string[];
}

export interface InstalledPluginPrevious {
  version?: string;
  revision?: string;
}

export interface InstalledKettuPlugin {
  id: string;
  source: PluginSource;
  development: boolean;
  enabled: boolean;
  installedAt: number;
  updatedAt: number;
  revision?: string;
  origin?: string;
  contents: PluginContents;
  kept: InstalledPluginKept;
  previous?: InstalledPluginPrevious;
  held?: PluginHeldUpdate;
  updateError?: string;
  scriptState?: string;
}

export interface PluginPlan {
  token: string;
  source: PluginSource;
  contents: PluginContents;
  replaces?: string;
  blocked?: string;
}

export type PluginRisk = 0 | 1 | 2; // 0 = normal, 1 = caution, 2 = high

export interface PluginPermissionInfo {
  raw: string;
  kind: string;
  domain?: string;
  subdomains: boolean;
  risk: PluginRisk;
}

export function parsePluginPermission(raw: string): PluginPermissionInfo {
  if (raw.startsWith('network:')) {
    let domain = raw.slice('network:'.length);
    const subdomains = domain.startsWith('*.');
    if (subdomains) domain = domain.slice(2);
    return { raw, kind: 'network', domain, subdomains, risk: 0 };
  }
  let risk: PluginRisk = 0;
  if (raw === 'prompt.attach' || raw === 'requests.check') risk = 1;
  else if (raw === 'sessions.content' || raw === 'requests.answer' || raw === 'sessions.start') risk = 2;
  const known = raw === 'sessions.summary' || raw === 'tools' || raw === 'prompt.attach' ||
    raw === 'requests.check' || raw === 'sessions.content' || raw === 'requests.answer' || raw === 'sessions.start';
  return { raw, kind: known ? raw : 'other', subdomains: false, risk };
}

export function listPluginPermissions(raws: string[]): PluginPermissionInfo[] {
  const indexed = raws.map((raw: string, index: number): [PluginPermissionInfo, number] => [parsePluginPermission(raw), index]);
  indexed.sort((a: [PluginPermissionInfo, number], b: [PluginPermissionInfo, number]): number => {
    return a[0].risk !== b[0].risk ? a[0].risk - b[0].risk : a[1] - b[1];
  });
  return indexed.map((pair: [PluginPermissionInfo, number]): PluginPermissionInfo => pair[0]);
}

export interface AgentOwnPlugin {
  id: string;
  harness: string;
  agentId: string;
  version?: string;
  enabled: boolean;
}

export function agentOwnPluginName(id: string): string {
  const at = id.lastIndexOf('@');
  return at > 0 ? id.slice(0, at) : id;
}

export interface AgentOwnPlugins {
  plugins: AgentOwnPlugin[];
}

// ============================================================================
// MCP Discovery & Checks
// ============================================================================

export interface McpDiscoverySource {
  id: string;
  agentId?: string;
  app?: string;
  path: string;
  name: string;
  keys: string[];
  project?: string;
}

export interface McpDiscoveryRow {
  id: string;
  name: string;
  spec: McpSpec;
  sources: McpDiscoverySource[];
  status: string;
  isNew: boolean;
  nameConflict: boolean;
  differentKeys: string[];
}

export interface McpDiscoveryError {
  source: McpDiscoverySource;
  reason: string;
  line?: number;
}

export interface McpDiscovery {
  servers: McpDiscoveryRow[];
  errors: McpDiscoveryError[];
  notice?: string;
}

export interface McpCheck {
  state: 'checking' | 'connected' | 'needs-sign-in' | 'error' | 'off';
  tools?: number;
  reason?: string;
  message?: string;
}

export interface McpTerminalRow {
  target: string;
  kind: string;
  state: string;
  path?: string;
  count?: number;
  driftCount?: number;
}

// ============================================================================
// Workflows Library (for Marketplace Workflows tab)
// ============================================================================

export interface MarketWorkflowStep {
  id: string;
  name: string;
  by: string;
  youReview: boolean;
  prompt?: string;
  mcpTools: string[];
  skillTools: string[];
}

export interface MarketWorkflowEntry {
  id: string;
  source: 'official' | 'github' | 'file' | 'user' | 'agent' | 'community' | string;
  name: string;
  description?: string;
  approval: 'approved' | 'pending' | 'changed' | string;
  originKind?: string;
  originUrl?: string;
  originFileName?: string;
  originAgentId?: string;
  originListingId?: string;
  originVersion?: string;
  originHandle?: string;
  originSlug?: string;
  file?: string;
  problems: string[];
  steps: MarketWorkflowStep[];
}

export function workflowEntryGroup(entry: MarketWorkflowEntry): 'official' | 'added' | 'yours' {
  if (entry.source === 'official') return 'official';
  if (entry.source === 'github' || entry.source === 'file' || entry.originKind === 'github' || entry.originKind === 'file') {
    return 'added';
  }
  return 'yours';
}

export function workflowEntryNeedsApproval(entry: MarketWorkflowEntry): boolean {
  return entry.approval === 'pending' || entry.approval === 'changed';
}

// ============================================================================
// Published (Host's Kettu Account)
// ============================================================================

export interface MarketAccount {
  name?: string;
  email?: string;
}

export interface MineListingVersion {
  version: string;
  status: string;
  notes?: string;
  publishedAt?: string;
}

export interface MineListing {
  id: string;
  handle: string;
  slug: string;
  name: string;
  kind: string;
  description: string;
  visibility: ListingVisibility;
  current?: string;
  totalInstalls: number;
  weekInstalls: number;
  updatedAt: string;
  versions: MineListingVersion[];
}

export interface PublishDraft {
  id: string;
  path: string;
  name: string;
  slug: string;
  kind: string;
  description: string;
  version?: string;
  listingId?: string;
  error?: string;
}

export interface MarketPublished {
  account?: MarketAccount;
  error?: string;
  handle?: string;
  storageBytes?: number;
  storageLimit?: number;
  listings: MineListing[];
  drafts: PublishDraft[];
}

// ============================================================================
// Directory Items, Sections, Formatting & Visual Helpers
// ============================================================================

export type MarketItemKind = 'server' | 'kept' | 'skill' | 'keptSkill';

export interface MarketItem {
  kind: MarketItemKind;
  key: string;
  title: string;
  line: string;
  official: boolean;
  server?: CatalogServer;
  kept?: MarketServer;
  skill?: CatalogSkill;
  keptSkill?: MarketSkill;
}

export function makeServerItem(server: CatalogServer): MarketItem {
  return {
    kind: 'server',
    key: `mcp:${server.id}`,
    title: server.title,
    line: server.description,
    official: server.official,
    server,
  };
}

export function makeKeptServerItem(server: MarketServer): MarketItem {
  return {
    kind: 'kept',
    key: `mcp:${server.id}`,
    title: server.title,
    line: mcpSpecRuns(server.spec),
    official: false,
    kept: server,
  };
}

export function makeSkillItem(skill: CatalogSkill): MarketItem {
  return {
    kind: 'skill',
    key: `skill:${skill.id}`,
    title: marketTitle(skill.name),
    line: skill.description,
    official: skill.official,
    skill,
  };
}

export function makeKeptSkillItem(skill: MarketSkill): MarketItem {
  return {
    kind: 'keptSkill',
    key: `skill:${skill.id}`,
    title: marketTitle(skill.name),
    line: skill.description,
    official: false,
    keptSkill: skill,
  };
}

export interface MarketSection {
  id: string;
  titleKey: string;
  customTitle?: string;
  items: MarketItem[];
  cards: boolean;
}

const CASED_WORDS: Record<string, string> = {
  ai: 'AI',
  api: 'API',
  aws: 'AWS',
  claude: 'Claude',
  codex: 'Codex',
  css: 'CSS',
  docx: 'DOCX',
  github: 'GitHub',
  gitlab: 'GitLab',
  html: 'HTML',
  ios: 'iOS',
  json: 'JSON',
  lsp: 'LSP',
  mcp: 'MCP',
  md: 'MD',
  pdf: 'PDF',
  pptx: 'PPTX',
  pr: 'PR',
  sdk: 'SDK',
  sql: 'SQL',
  ui: 'UI',
  url: 'URL',
  xlsx: 'XLSX',
};

export function marketTitle(name: string): string {
  if (!/^[a-z0-9][a-z0-9._-]*$/.test(name)) return name;
  const words = name.split(/[-_]+/).filter((w: string): boolean => w.length > 0);
  const out: string[] = [];
  for (let i = 0; i < words.length; i++) {
    const word = words[i];
    const special = CASED_WORDS[word];
    if (special !== undefined) {
      out.push(special);
    } else if (i === 0) {
      out.push(word.slice(0, 1).toUpperCase() + word.slice(1));
    } else {
      out.push(word);
    }
  }
  return out.join(' ');
}

const FEATURED_SKILL_ORDER: string[] = ['pdf', 'docx', 'xlsx', 'pptx', 'skill-creator', 'webapp-testing'];

function skillFromAnthropic(skill: CatalogSkill): boolean {
  return skill.publisher.toLowerCase().includes('anthropic') || skill.id.startsWith('anthropics/skills');
}

function interleaveMarketItems(lists: MarketItem[][]): MarketItem[] {
  const out: MarketItem[] = [];
  let index = 0;
  let hasAny = true;
  while (hasAny) {
    hasAny = false;
    for (let i = 0; i < lists.length; i++) {
      if (index < lists[i].length) {
        out.push(lists[i][index]);
        hasAny = true;
      }
    }
    index++;
  }
  return out;
}

export function buildMarketSections(
  catalog: MarketCatalog | undefined,
  skills: MarketSkills | undefined,
  search: MarketSearch | undefined,
  tab: MarketTab,
  query: string,
): MarketSection[] {
  const trimmed = query.trim();
  if (trimmed.length > 0) {
    return buildSearchSections(catalog, skills, search, tab, trimmed);
  }
  if (tab === 'plugins' || tab === 'workflows' || tab === 'installed' || tab === 'published') {
    return [];
  }
  if (tab === 'mcp') {
    return buildMcpSections(catalog, undefined);
  }
  if (tab === 'skills') {
    return buildSkillSections(skills);
  }
  // All tab: Featured (interleaved MCP + Anthropic official skills), From Anthropic, then MCP sections minus featured.
  const catalogSkills = skills?.catalog ?? [];
  const featuredSection = catalog?.sections.find((s: CatalogSection): boolean => s.id === 'featured');
  const featuredMcp = (featuredSection?.items ?? []).map(makeServerItem);
  const rank = (name: string): number => {
    const idx = FEATURED_SKILL_ORDER.indexOf(name);
    return idx >= 0 ? idx : FEATURED_SKILL_ORDER.length;
  };
  const featuredSkills = catalogSkills
    .filter((s: CatalogSkill): boolean => s.official)
    .slice()
    .sort((a: CatalogSkill, b: CatalogSkill): number => rank(a.name) - rank(b.name))
    .slice(0, 3)
    .map(makeSkillItem);
  const featured = interleaveMarketItems([featuredMcp, featuredSkills]);
  const out: MarketSection[] = [];
  if (featured.length > 0) {
    out.push({ id: 'featured', titleKey: 'featured', items: featured, cards: true });
  }
  const anthropicSkills = catalogSkills.filter(skillFromAnthropic).map(makeSkillItem);
  if (anthropicSkills.length > 0) {
    out.push({ id: 'anthropic', titleKey: 'fromAnthropic', items: anthropicSkills, cards: false });
  }
  const mcpRest = buildMcpSections(catalog, 'featured');
  for (let i = 0; i < mcpRest.length; i++) {
    out.push(mcpRest[i]);
  }
  return out;
}

function buildMcpSections(catalog: MarketCatalog | undefined, skipId: string | undefined): MarketSection[] {
  const sections = catalog?.sections ?? [];
  const out: MarketSection[] = [];
  for (let i = 0; i < sections.length; i++) {
    const sec = sections[i];
    if (skipId !== undefined && sec.id === skipId) continue;
    if (sec.items.length === 0) continue;
    out.push({
      id: `mcp-${sec.id}`,
      titleKey: sec.id,
      items: sec.items.map(makeServerItem),
      cards: false,
    });
  }
  return out;
}

function buildSkillSections(skills: MarketSkills | undefined): MarketSection[] {
  const catalogSkills = skills?.catalog ?? [];
  const order: string[] = [];
  const groups: Record<string, CatalogSkill[]> = {};
  for (let i = 0; i < catalogSkills.length; i++) {
    const skill = catalogSkills[i];
    if (groups[skill.publisher] === undefined) {
      order.push(skill.publisher);
      groups[skill.publisher] = [];
    }
    groups[skill.publisher].push(skill);
  }
  const indexed = order.map((publisher: string, idx: number): [string, number] => [publisher, idx]);
  indexed.sort((a: [string, number], b: [string, number]): number => {
    const aOff = groups[a[0]].some((s: CatalogSkill): boolean => s.official);
    const bOff = groups[b[0]].some((s: CatalogSkill): boolean => s.official);
    if (aOff !== bOff) return aOff ? -1 : 1;
    return a[1] - b[1];
  });
  const out: MarketSection[] = [];
  for (let i = 0; i < indexed.length; i++) {
    const publisher = indexed[i][0];
    out.push({
      id: `publisher-${publisher}`,
      titleKey: 'fromPublisher',
      customTitle: publisher,
      items: groups[publisher].map(makeSkillItem),
      cards: false,
    });
  }
  return out;
}

function buildSearchSections(
  catalog: MarketCatalog | undefined,
  skills: MarketSkills | undefined,
  search: MarketSearch | undefined,
  tab: MarketTab,
  query: string,
): MarketSection[] {
  const needle = query.toLowerCase();
  const matches = (parts: (string | undefined)[]): boolean => {
    const joined = parts.filter((p: string | undefined): boolean => p !== undefined && p.length > 0).join(' ').toLowerCase();
    return joined.includes(needle);
  };
  const out: MarketSection[] = [];
  if (tab === 'all' || tab === 'skills') {
    const foundSkills = (skills?.catalog ?? [])
      .filter((s: CatalogSkill): boolean => matches([s.name, marketTitle(s.name), s.description, s.publisher]))
      .map(makeSkillItem);
    if (foundSkills.length > 0) {
      out.push({ id: 'found-skills', titleKey: 'skills', items: foundSkills, cards: false });
    }
  }
  if (tab === 'all' || tab === 'mcp') {
    const seen = new Set<string>();
    const foundServers: MarketItem[] = [];
    const catalogSections = catalog?.sections ?? [];
    for (let i = 0; i < catalogSections.length; i++) {
      const items = catalogSections[i].items;
      for (let j = 0; j < items.length; j++) {
        const s = items[j];
        if (!seen.has(s.id) && matches([s.title, s.id, s.publisher, s.description])) {
          seen.add(s.id);
          foundServers.push(makeServerItem(s));
        }
      }
    }
    const remoteItems = search?.items ?? [];
    for (let i = 0; i < remoteItems.length; i++) {
      const s = remoteItems[i];
      if (!seen.has(s.id)) {
        seen.add(s.id);
        foundServers.push(makeServerItem(s));
      }
    }
    if (foundServers.length > 0) {
      out.push({ id: 'found-mcp', titleKey: 'mcpServers', items: foundServers, cards: false });
    }
  }
  return out;
}

/** Deterministic hue index 0..6 matching iOS MarketHue.of (djb2). */
export function marketHueIndex(key: string): number {
  let hash = 5381;
  for (let i = 0; i < key.length; i++) {
    hash = (((hash * 33) ^ key.charCodeAt(i)) >>> 0);
  }
  return hash % 7;
}

export function shortHomePath(path: string): string {
  return path.replace(/^(\/Users\/[^/]+|\/home\/[^/]+|\/root|[A-Za-z]:\\Users\\[^\\]+)(?=[\\/]|$)/, '~');
}

export function shortUrlDisplay(uri: string): string {
  return uri.replace(/^https?:\/\//i, '').replace(/\/$/, '');
}

export function isGitHubRepoUrl(text: string): boolean {
  const trimmed = text.trim();
  const match = /^https:\/\/github\.com\/([^/\s]+\/[^/\s]+.*)$/i.exec(trimmed);
  return match !== null;
}

export function isWorkflowFileUrl(text: string): boolean {
  const trimmed = text.trim();
  if (!trimmed.startsWith('https://')) return false;
  if (/^https:\/\/[^/]*@/.test(trimmed)) return false;
  const rawMatch = /^https:\/\/raw\.githubusercontent\.com\/([^/\s]+)\/([^/\s]+)\/([^/\s]+)\/(.+)$/.exec(trimmed);
  if (rawMatch !== null) return true;
  const blobMatch = /^https:\/\/github\.com\/([^/\s]+)\/([^/\s]+)\/blob\/([^/\s]+)\/(.+)$/.exec(trimmed);
  return blobMatch !== null;
}

export function githubRepoFromUrl(text: string): string | undefined {
  const match = /^https:\/\/(?:github\.com|raw\.githubusercontent\.com)\/([^/\s]+)\/([^/\s]+)/i.exec(text.trim());
  return match !== null ? `${match[1]}/${match[2]}` : undefined;
}

export function marketTabCommunityKind(tab: MarketTab): string | undefined {
  if (tab === 'plugins') return 'agent-plugin';
  if (tab === 'skills') return 'skill';
  if (tab === 'mcp') return 'mcp-server';
  if (tab === 'workflows') return 'workflow';
  return undefined;
}

export function formatMarketFoldText(names: string[], total: number, hasMore: boolean, isZh: boolean): string {
  if (names.length === 0) return isZh ? '显示更多' : 'Show more';
  if (hasMore) {
    if (isZh) {
      return `${names[0]} 等更多`;
    }
    return names.length >= 2 ? `${names[0]}, ${names[1]} and more` : `${names[0]} and more`;
  }
  if (isZh) {
    if (total <= 1) return names[0];
    return `${names[0]} 等 ${total} 个`;
  }
  if (total === 1) return names[0];
  if (total === 2 && names.length >= 2) return `${names[0]} and ${names[1]}`;
  if (total === 3 && names.length >= 3) return `${names[0]}, ${names[1]} and ${names[2]}`;
  if (names.length >= 2) return `${names[0]}, ${names[1]} and ${total - 2} more`;
  return `${names[0]} and ${total - 1} more`;
}

export function formatCompactInstalls(count: number, isZh: boolean): string {
  if (isZh) {
    if (count >= 10000) {
      const wan = (count / 10000).toFixed(count >= 100000 ? 0 : 1).replace(/\.0$/, '');
      return `${wan}万次安装`;
    }
    if (count >= 1000) {
      const k = (count / 1000).toFixed(1).replace(/\.0$/, '');
      return `${k}K 次安装`;
    }
    return `${count} 次安装`;
  }
  if (count >= 1000000) {
    const m = (count / 1000000).toFixed(1).replace(/\.0$/, '');
    return `${m}M installs`;
  }
  if (count >= 1000) {
    const k = (count / 1000).toFixed(count >= 10000 ? 0 : 1).replace(/\.0$/, '');
    return `${k}K installs`;
  }
  return count === 1 ? '1 install' : `${count} installs`;
}

export function formatMarketDay(iso: string | undefined, isZh: boolean): string {
  if (iso === undefined || iso.length === 0) return '—';
  const parsed = Date.parse(iso);
  if (!Number.isFinite(parsed)) return '—';
  const d = new Date(parsed);
  if (isZh) return `${d.getMonth() + 1}月${d.getDate()}日`;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return `${months[d.getMonth()]} ${d.getDate()}`;
}
