// Host administration domain models, diagnostics, own-relay validation, sharing,
// plugins, agents/harnesses/providers, and per-host notification choices.
// Ported 1:1 from Kettu for iOS (`HostAdminTypes.swift`, `HarnessTypes.swift`,
// `Sharing.swift`, `PluginTypes.swift`, `HostNotifications.swift`).
// Pure ArkTS-strict TypeScript (no any/unknown, no object spread).

import { decodeBase64Url, encodeBase64Url } from '../crypto/BaseEncoding';
import type { RelayGroup, RelayRoutingMode } from '../protocol/ProtocolTypes';
import { parseHttpOrigin, RELAY_URL, trustedRelay } from '../protocol/Relay';
import { isValidPin, pinnedTarget } from '../protocol/RelayPin';
import type { PluginSetting } from './BotModelsV2';
import type { ComputerUseAllowedApp } from './ComputerUseState';
import type { PluginMemoryBackendDecl } from './MemoryModels';
import type { RemoteInboxSettings } from './RemoteFilesSyncModels';
import type { MemoryLayer } from './ThreadRequestModels';

export type HostKind = 'desktop' | 'daemon' | 'other';

export interface HostAccountInfo {
  email: string;
}

export interface HostDetails {
  name: string;
  system: string;
  arch: string;
  version: string;
  kind: HostKind;
  deviceId: string;
  cloudEnabled?: boolean;
  computerUse?: boolean;
  account?: HostAccountInfo;
  sharing?: boolean;
  remoteDataControl?: boolean;
  configSync?: boolean;
  ownRelay?: boolean;
  dualRelay?: boolean;
  multiRelay?: boolean;
  relayMeasure?: boolean;
}

// ---------------------------------------------------------------------------
// Host Diagnostics & Debug Mode (iOS PR #90)
// ---------------------------------------------------------------------------

export interface ReportRecording {
  startedAt: number;
  sessionId?: string;
}

export interface RecordedSpan {
  from: number;
  to: number;
}

export interface HostDebugStatus {
  cdpKind?: string;
  cdpPort?: number;
  inspectors: number[];
  file?: string;
}

export interface HostDiagnosticsStatus {
  recording?: ReportRecording;
  /** The computer can delete its detailed records, which it does only while it keeps none. */
  canClearVerbose?: boolean;
  logsPath?: string;
  debugMode?: HostDebugStatus;
}

export interface DiagnosticsStopRecordingResult {
  span?: RecordedSpan;
  status: HostDiagnosticsStatus;
}

/** Whether the computer keeps detailed records, which it does until the time in its settings. */
export function isHostVerboseActive(verboseUntil: number | undefined, nowMs: number): boolean {
  return verboseUntil !== undefined && verboseUntil > nowMs;
}

export function hostVerboseHoursLeft(verboseUntil: number | undefined, nowMs: number): number {
  if (verboseUntil === undefined || verboseUntil <= nowMs) return 0;
  return Math.max(1, Math.ceil((verboseUntil - nowMs) / 3600000));
}

export function formatRecordingElapsed(startedAtMs: number, nowMs: number): string {
  const totalSeconds = Math.max(0, Math.floor((nowMs - startedAtMs) / 1000));
  const hours = Math.floor(totalSeconds / 3600);
  const minutes = Math.floor((totalSeconds % 3600) / 60);
  const seconds = totalSeconds % 60;
  const mm = minutes < 10 ? `0${minutes}` : `${minutes}`;
  const ss = seconds < 10 ? `0${seconds}` : `${seconds}`;
  return hours > 0 ? `${hours}:${mm}:${ss}` : `${mm}:${ss}`;
}

export function hostDebugSummaryPorts(debugMode: HostDebugStatus): number[] {
  const out: number[] = [];
  if (debugMode.cdpPort !== undefined) {
    out.push(debugMode.cdpPort);
  }
  for (let i = 0; i < debugMode.inspectors.length; i++) {
    const port = debugMode.inspectors[i];
    if (!out.includes(port)) out.push(port);
  }
  return out;
}

// ---------------------------------------------------------------------------
// Host Problem Reports (`host.report` + `host.submitReport`)
// ---------------------------------------------------------------------------

export type ReportRangeKind = 'hour' | 'today' | 'twoDays' | 'span';

export interface ReportRange {
  kind: ReportRangeKind;
  from?: number;
  to?: number;
}

export type ReportExtraKind = 'titles' | 'messages' | 'verbose' | 'dumps';

export interface ReportExtra {
  titles: boolean;
  messages: boolean;
  verbose: boolean;
  dumps: boolean;
}

export function encodeReportExtrasList(extra: ReportExtra): ReportExtraKind[] {
  const out: ReportExtraKind[] = [];
  if (extra.titles) out.push('titles');
  if (extra.messages) out.push('messages');
  if (extra.verbose) out.push('verbose');
  if (extra.dumps) out.push('dumps');
  return out;
}

export interface DeviceReportFile {
  name: string;
  size: number;
}

export interface DeviceReport {
  files: DeviceReportFile[];
  size: number;
  ref?: string;
  zipBase64?: string;
}

export interface SubmittedReport {
  id: string;
  submittedAt?: string;
}

export interface ReportDraft {
  description: string;
  range: ReportRange;
  extra: ReportExtra;
  sessionId?: string;
  sessionTitle?: string;
}

// ---------------------------------------------------------------------------
// Host Settings (`settings.get` / `settings.update`)
// ---------------------------------------------------------------------------

export interface HostSettingsGeneral {
  locale: string;
  theme: string;
  themeId: string;
  /** Empty when none is chosen. */
  defaultAgent: string;
  /** What new sessions start with then: `ask` or `last`; undefined on computers that only ask. */
  defaultAgentUnset?: string;
  sessionSort: string;
  showAgentInList: boolean;
  promptSuggestions?: boolean;
  sessionTitles?: boolean;
}

export interface HostSettingsHarness {
  disabled: string[];
  disabledProviders: string[];
  binaries: Record<string, string>;
  colors: Record<string, string>;
  names: Record<string, string>;
  args: Record<string, string>;
  env: Record<string, Record<string, string>>;
  modes: Record<string, string>;
  models: Record<string, string>;
  effort: Record<string, string>;
}

export interface HostAddedAgent {
  id: string;
  name: string;
  command: string;
  args: string[];
  env: Record<string, string>;
  color?: string;
}

export interface HostSettingsProxy {
  /** `environment`, `off` or `custom`. */
  mode: string;
  url: string;
  noProxy: string;
  applyToBrowser: boolean;
}

export interface HostSettingsTerminal {
  /** The shell picked for the computer; empty for its own. */
  shellPath: string;
}

export interface HostSettingsGit {
  commitStyle: string;
  prStyle: string;
  /** Where the worktrees of sessions go; empty puts them next to each project. */
  worktreeRoot: string;
}

export interface HostSettingsUpdates {
  /** `download`, `restart`, `notify` or `off`. */
  automatic: string;
  channel: string;
}

export interface OwnRelayConfig {
  id: string;
  name: string | null;
  url: string;
  pin: string | null;
  enabled: boolean;
}

export const DEFAULT_RELAY_ORDER: ReadonlyArray<string> = ['official', 'community'];

/** Normalizes a host's `relayOrder` to include `'official'`, `'community'`, and every saved `own:<id>` once. */
export function normalizeRelayOrder(
  order: ReadonlyArray<string>,
  ownRelays: ReadonlyArray<OwnRelayConfig>,
): string[] {
  const validOwnIds = new Set<string>();
  for (let i = 0; i < ownRelays.length; i++) {
    validOwnIds.add(ownRelays[i].id);
  }
  const seen = new Set<string>();
  const out: string[] = [];
  for (let i = 0; i < order.length; i++) {
    const slot = order[i];
    if (seen.has(slot)) {
      continue;
    }
    if (slot === 'official' || slot === 'community') {
      seen.add(slot);
      out.push(slot);
      continue;
    }
    if (slot.startsWith('own:')) {
      const id = slot.slice('own:'.length);
      if (validOwnIds.has(id)) {
        seen.add(slot);
        out.push(slot);
      }
    }
  }
  if (!seen.has('official')) {
    out.push('official');
  }
  if (!seen.has('community')) {
    out.push('community');
  }
  for (let i = 0; i < ownRelays.length; i++) {
    const slot = `own:${ownRelays[i].id}`;
    if (!seen.has(slot)) {
      seen.add(slot);
      out.push(slot);
    }
  }
  return out;
}

export interface HostSettingsRemote {
  enabled: boolean;
  relay: boolean;
  direct: boolean;
  directAddresses: string[];
  directPort: number;
  lan: boolean;
  /** Whether this host allows paired devices to open remote interactive terminals. */
  terminal?: boolean;
  /** When the computer holds off idle sleep while remote access is on. */
  preventSleep?: 'off' | 'ac' | 'always';
  /** Computer display name advertised to paired devices. */
  name?: string;
  /** 是否允许同账号或持有自建中继密钥的设备发现此主机。 */
  discoverable?: boolean;
  /** 是否启用已配置的自建中继。 */
  ownRelayEnabled?: boolean;
  ownRelay?: string;
  ownRelayPin?: string;
  ownRelayAccessKeySet?: boolean;
  ownRelayInsecure?: boolean;
  /** Multi-relay routing policy (`'priority'` or `'auto'`). */
  relayMode?: RelayRoutingMode;
  /** Paid Official Relay tier enabled. */
  officialRelay?: boolean;
  /** Free Community Sponsored Relay tier enabled. */
  communityRelay?: boolean;
  /** Saved self-hosted relay configurations (0..8). */
  ownRelays?: OwnRelayConfig[];
  /** Unified relay priority order (`'official'`, `'community'`, `'own:<id>'`). */
  relayOrder?: string[];
  /** Selected relay ID for webhook delivery, or null for automatic. */
  webhookRelayId?: string | null;
  allowUserForwards?: boolean;
  allowLanForwards?: boolean;
  inbox?: RemoteInboxSettings;
}

export const IDLE_COMPACT_MIN_PERCENTS: number[] = [30, 40, 50, 60, 70, 80, 90];
export const DEFAULT_IDLE_COMPACT_MIN_PERCENT: number = 50;
export const IDLE_COMPACT_LEAD_MINUTES: number[] = [2, 5, 10, 15];
export const DEFAULT_IDLE_COMPACT_LEAD_MINUTES: number = 5;

export const AGY_AUTO_COMPACT_SINCE: string = '0.1.109';
export const AGY_AUTO_COMPACT_DEFAULT_PERCENT: number = 85;
export const AGY_AUTO_COMPACT_MIN_PERCENT: number = 10;
export const AGY_AUTO_COMPACT_MAX_PERCENT: number = 100;

export type AutoCompactThresholdValue = number | false;
export type AutoCompactThresholdPatch = number | false | null;

export interface HostSettingsAgent {
  /** Antigravity post-turn context threshold (%) or `false` to disable; undefined when unset. */
  autoCompactThreshold?: AutoCompactThresholdValue;
}

export interface HostSettingsIdleSessions {
  /** `auto`, `custom` or `never`. */
  release: string;
  /** Whether idle sessions compact context once before prompt cache expires; undefined on older hosts. */
  compact?: boolean;
  /** Minimum context-window share (%) before idle compaction runs; undefined on older hosts. */
  compactMinPercent?: number;
  /** Minutes before prompt cache expiry when idle compaction triggers; undefined on older hosts. */
  compactLeadMinutes?: number;
  /** Whether idle compaction also applies to 5-minute short prompt caches; undefined on older hosts. */
  compactShortCache?: boolean;
}

export interface HostSettingsWorkflow {
  enabled: boolean;
}

export interface HostSettingsCloud {
  enabled: boolean;
}

export interface HostSettingsComputerUse {
  enabled: boolean;
  pauseOnUse: boolean;
  stopShortcut: string;
  allowedApps: ComputerUseAllowedApp[];
}

export interface HostSettingsDiagnostics {
  verboseUntil?: number;
}

export interface HostSettings {
  general: HostSettingsGeneral;
  harness: HostSettingsHarness;
  agents?: Record<string, HostSettingsAgent>;
  addedAgents: HostAddedAgent[];
  disabledAgents: string[];
  /** The mode new sessions start in, by agent. */
  startModes: Record<string, string>;
  proxy: HostSettingsProxy;
  terminal: HostSettingsTerminal;
  git: HostSettingsGit;
  updates: HostSettingsUpdates;
  remote: HostSettingsRemote;
  idleSessions?: HostSettingsIdleSessions;
  workflow?: HostSettingsWorkflow;
  cloud?: HostSettingsCloud;
  computerUse?: HostSettingsComputerUse;
  diagnostics?: HostSettingsDiagnostics;
}

export interface HostSettingsGeneralPatch {
  locale?: string;
  theme?: string;
  themeId?: string;
  /** Null for none. */
  defaultAgent?: string | null;
  defaultAgentUnset?: string;
  sessionSort?: string;
  showAgentInList?: boolean;
  promptSuggestions?: boolean;
  sessionTitles?: boolean;
}

export interface HostSettingsProxyPatch {
  mode: string;
  /** These three only with `custom`. */
  url?: string;
  noProxy?: string;
  applyToBrowser?: boolean;
}

export interface HostSettingsGitPatch {
  commitStyle?: string;
  prStyle?: string;
  worktreeRoot?: string | null;
}

export interface HostSettingsTerminalPatch {
  /** Only null, for the computer's own shell; another is set by `settings.setShellPath`. */
  shellPath: null;
}

export interface HostSettingsUpdatesPatch {
  automatic?: string;
  channel?: string;
}

/** What a computer lets a paired phone change of its remote access; it refuses the rest. */
export interface HostSettingsRemotePatch {
  name?: string;
  allowUserForwards?: boolean;
  allowLanForwards?: boolean;
  inboxRequireConfirm?: boolean;
}

export interface HostSettingsIdleSessionsPatch {
  release?: string;
  compact?: boolean;
  compactMinPercent?: number;
  compactLeadMinutes?: number;
  compactShortCache?: boolean;
}

export interface HostSettingsWorkflowPatch {
  enabled?: boolean;
}

export interface HostSettingsDiagnosticsPatch {
  /** At most a day from now, by the computer's clock. Null stops the records. */
  verboseUntil?: number | null;
}

export interface HostSettingsAgentPatch {
  uninstalled?: boolean;
  enabled?: boolean;
  autoCompactThreshold?: AutoCompactThresholdPatch;
}

export interface HostSettingsPatch {
  general?: HostSettingsGeneralPatch;
  proxy?: HostSettingsProxyPatch;
  git?: HostSettingsGitPatch;
  terminal?: HostSettingsTerminalPatch;
  updates?: HostSettingsUpdatesPatch;
  remote?: HostSettingsRemotePatch;
  agents?: Record<string, HostSettingsAgentPatch>;
  /** Replaces the whole list. */
  disabledAgents?: string[];
  /** By agent; null goes back to the agent's own. */
  startModes?: Record<string, string | null>;
  idleSessions?: HostSettingsIdleSessionsPatch;
  workflow?: HostSettingsWorkflowPatch;
  diagnostics?: HostSettingsDiagnosticsPatch;
}

// ---------------------------------------------------------------------------
// Own Relay Validation & Link Parsing (`OwnRelayPages.swift`)
// ---------------------------------------------------------------------------

export type OwnRelayProblem =
  | 'address'
  | 'kettu'
  | 'http'
  | 'key'
  | 'unreachable'
  | 'certificate'
  | 'not_kettu'
  | 'protocol'
  | 'no_access_key'
  | 'key_refused'
  | 'duplicate'
  | 'limit_reached'
  | 'not_found'
  | 'invalid_name';

export interface OwnRelayParsedLink {
  url: string;
  pin?: string;
  accessKey?: string;
}

/** 经严格校验的自建中继发现链接（强制包含访问密钥）。 */
export interface OwnRelayDiscoveryLink {
  url: string;
  accessKey: string;
  pin?: string;
}

export type OwnRelayUrlProblem = 'empty' | 'scheme' | 'host' | 'path' | 'credentials';

const LOOPBACK_IPV4_RE = /^127\.(25[0-5]|2[0-4]\d|1?\d?\d)\.(25[0-5]|2[0-4]\d|1?\d?\d)\.(25[0-5]|2[0-4]\d|1?\d?\d)$/;

/** 判断主机名是否为本机回环地址（仅允许 loopback 使用明文 http）。 */
export function isOwnRelayLoopbackHost(hostname: string): boolean {
  const lower = hostname.trim().toLowerCase();
  return lower === 'localhost' || lower === '[::1]' || lower === '::1' || LOOPBACK_IPV4_RE.test(lower);
}

/** 判断地址是否属于官方 Kettu 域名（严禁作为自建中继配置或接收自建访问密钥）。 */
export function isOwnRelayOfficialHost(rawUrl: string): boolean {
  const parsed = parseHttpOrigin(rawUrl);
  if (parsed === null) return false;
  if (trustedRelay(parsed.origin, RELAY_URL)) return true;
  return parsed.hostname === 'kettu.sh' || parsed.hostname.endsWith('.kettu.sh');
}

export function ownRelayUrlProblem(raw: string): OwnRelayUrlProblem | undefined {
  const trimmed = raw.trim();
  if (trimmed.length === 0) return 'empty';
  const match = trimmed.match(/^([A-Za-z][A-Za-z0-9+.-]*):\/\/([^/?#]*)([^?#]*)(\?[^#]*)?(#.*)?$/);
  if (match === null) return 'scheme';
  const scheme = match[1].toLowerCase();
  const authority = match[2];
  const pathPart = match[3];
  if (scheme !== 'https' && scheme !== 'http') return 'scheme';
  if (authority.includes('@')) return 'credentials';
  if (authority.length === 0) return 'host';
  const hostOnly = authority.startsWith('[')
    ? authority.slice(0, authority.indexOf(']') + 1)
    : authority.split(':')[0];
  if (hostOnly.length === 0) return 'host';
  if (pathPart.length > 0 && pathPart !== '/') return 'path';
  return undefined;
}

export function normalizeOwnRelayUrl(raw: string): string {
  const trimmed = raw.trim();
  const parsed = parseHttpOrigin(trimmed);
  if (parsed !== null) return parsed.origin;
  return trimmed.endsWith('/') ? trimmed.slice(0, trimmed.length - 1) : trimmed;
}

/**
 * 校验自建中继访问密钥：
 * - 标准 `krk_` 前缀密钥必须携带严格 32 字节无填充 base64url；
 * - 同时兼容 16~512 字节无空白可打印 ASCII 密钥（与桌面/iOS/Android `isAccessKey` 一致）。
 */
export function isOwnRelayAccessKey(raw: string): boolean {
  const trimmed = raw.trim();
  if (trimmed.length < 16 || trimmed.length > 512) return false;
  for (let i = 0; i < trimmed.length; i++) {
    const code = trimmed.charCodeAt(i);
    if (code < 0x21 || code > 0x7e) return false;
  }
  if (trimmed.startsWith('krk_')) {
    const body = trimmed.slice(4);
    const decoded = decodeBase64Url(body);
    return decoded !== null && decoded.length === 32 && encodeBase64Url(decoded) === body;
  }
  return true;
}

/** 提取访问密钥末尾 4 位，仅用于 UI 脱敏展示（绝不暴露完整密钥）。 */
export function ownRelayKeyTail(accessKey: string): string {
  const trimmed = accessKey.trim();
  return trimmed.length >= 4 ? trimmed.slice(trimmed.length - 4) : '';
}

function safeDecodeUriPart(raw: string): string | null {
  try {
    return decodeURIComponent(raw);
  } catch {
    return null;
  }
}

/**
 * 解析自建中继配置/发现链接：
 * 1. 标准 fragment 链接：`https://host[:port]#key=krk_...[&pin=...]`（或 loopback `http://...#key=...`）
 *    严格校验：禁止 userinfo/path/query、禁止官方 kettu.sh 域名、http 仅限 loopback、
 *    `key` 必合法且不重复、若含 `pin` 必为 https 且符合 32 字节 base64url SPKI 指纹。
 * 2. 兼容旧版 `kettu://relay?url=...&key=...&pin=...`。
 */
export function parseOwnRelayLink(raw: string): OwnRelayParsedLink | undefined {
  const trimmed = raw.trim();
  if (trimmed.length === 0) return undefined;

  if (trimmed.toLowerCase().startsWith('kettu://relay')) {
    const qIndex = trimmed.indexOf('?');
    if (qIndex < 0) return undefined;
    const query = trimmed.slice(qIndex + 1);
    const parts = query.split('&');
    let url = '';
    let pin: string | undefined = undefined;
    let accessKey: string | undefined = undefined;
    for (let i = 0; i < parts.length; i++) {
      const part = parts[i];
      const eq = part.indexOf('=');
      if (eq <= 0) continue;
      const key = safeDecodeUriPart(part.slice(0, eq));
      const val = safeDecodeUriPart(part.slice(eq + 1));
      if (key === null || val === null) return undefined;
      if (key === 'url') url = val;
      else if (key === 'pin' && val.length > 0) pin = val;
      else if ((key === 'key' || key === 'accessKey') && val.length > 0) accessKey = val;
    }
    if (ownRelayUrlProblem(url) !== undefined || isOwnRelayOfficialHost(url)) return undefined;
    return { url: normalizeOwnRelayUrl(url), pin, accessKey };
  }

  // 标准 fragment 链接：https://host[:port][/#]key=...[&pin=...]
  const fragMatch = /^([A-Za-z][A-Za-z0-9+.-]*):\/\/([^/?#]+)([^?#]*)(\?[^#]*)?#(.+)$/.exec(trimmed);
  if (fragMatch === null) return undefined;
  const scheme = fragMatch[1].toLowerCase();
  const authority = fragMatch[2];
  const pathPart = fragMatch[3];
  const queryPart = fragMatch[4];
  const fragment = fragMatch[5];

  if (scheme !== 'https' && scheme !== 'http') return undefined;
  if (authority.includes('@')) return undefined;
  if (pathPart.length > 0 && pathPart !== '/') return undefined;
  if (queryPart !== undefined && queryPart.length > 0) return undefined;

  const parsedOrigin = parseHttpOrigin(`${scheme}://${authority}`);
  if (parsedOrigin === null) return undefined;
  if (isOwnRelayOfficialHost(parsedOrigin.origin)) return undefined;
  if (parsedOrigin.protocol === 'http:' && !isOwnRelayLoopbackHost(parsedOrigin.hostname)) return undefined;

  const fragParts = fragment.split('&');
  let accessKey: string | undefined = undefined;
  let pin: string | undefined = undefined;
  for (let i = 0; i < fragParts.length; i++) {
    const item = fragParts[i];
    if (item.length === 0) continue;
    const eq = item.indexOf('=');
    if (eq <= 0) return undefined;
    const key = safeDecodeUriPart(item.slice(0, eq));
    const val = safeDecodeUriPart(item.slice(eq + 1));
    if (key === null || val === null || val.length === 0) return undefined;
    if (key === 'key' || key === 'accessKey') {
      if (accessKey !== undefined) return undefined;
      accessKey = val;
    } else if (key === 'pin') {
      if (pin !== undefined) return undefined;
      pin = val;
    }
  }

  if (accessKey === undefined || accessKey.trim() !== accessKey || !isOwnRelayAccessKey(accessKey)) {
    return undefined;
  }
  if (pin !== undefined) {
    if (parsedOrigin.protocol !== 'https:' || !isValidPin(pin) || pinnedTarget(parsedOrigin.origin) === null) {
      return undefined;
    }
  }
  return pin !== undefined
    ? { url: parsedOrigin.origin, accessKey, pin }
    : { url: parsedOrigin.origin, accessKey };
}

/**
 * 严格解析用于免账号自建中继发现的链接（同时支持标准 fragment 链接与旧版 kettu://relay），
 * 确保访问密钥必填且合法、非官方域、http 仅限 loopback、带 pin 时必为 https 且符合 SPKI 规范。
 */
export function parseOwnRelayDiscoveryLink(raw: string): OwnRelayDiscoveryLink | undefined {
  const parsed = parseOwnRelayLink(raw);
  if (parsed === undefined || parsed.accessKey === undefined) return undefined;
  const key = parsed.accessKey.trim();
  if (key !== parsed.accessKey || !isOwnRelayAccessKey(key)) return undefined;
  const origin = parseHttpOrigin(parsed.url);
  if (origin === null || isOwnRelayOfficialHost(origin.origin)) return undefined;
  if (origin.protocol === 'http:' && !isOwnRelayLoopbackHost(origin.hostname)) return undefined;
  if (parsed.pin !== undefined) {
    if (origin.protocol !== 'https:' || !isValidPin(parsed.pin) || pinnedTarget(origin.origin) === null) {
      return undefined;
    }
    return { url: origin.origin, accessKey: key, pin: parsed.pin };
  }
  return { url: origin.origin, accessKey: key };
}

export function ownRelayDisplayName(url: string): string {
  const match = url.trim().match(/^https?:\/\/([^/?#]+)/i);
  return match !== null && match[1].length > 0 ? match[1] : url;
}

// ---------------------------------------------------------------------------
// Remote Activity, Pairing & Devices (`RemotePages.swift`)
// ---------------------------------------------------------------------------

/** One thing a paired device did on a computer (`remote.activity`). */
export interface DeviceActivityEntry {
  at: number;
  kind: string;
  deviceId: string;
  deviceName: string;
  /** The session's title then; empty while it had none. */
  title: string;
  projectPath: string;
  from: string;
  to: string;
}

export interface RelayRegionSample {
  id: string;
  label?: string;
  url: string;
  rttMs?: number;
  reachable: boolean;
  selected?: boolean;
  group?: RelayGroup | 'main';
}

// ---------------------------------------------------------------------------
// Idle Release (`sessions.idleRelease`)
// ---------------------------------------------------------------------------

/** What idle sessions follow now, in minutes; null for no limit. */
export interface IdleReleaseRule {
  outOfView: number;
  inView: number;
  limit: number | null;
}

export interface IdleReleaseState {
  /** Undefined when they are never let go. */
  rule?: IdleReleaseRule;
}

// ---------------------------------------------------------------------------
// Agents, Harnesses & Providers (`HarnessTypes.swift`, `AgentsPages.swift`)
// ---------------------------------------------------------------------------

export interface AgentCliInfo {
  found: boolean;
  path?: string;
  version?: string;
  source?: string;
}

export interface AgentPackageInfo {
  installed: boolean;
  version?: string;
}

export interface AgentApiKeyInfo {
  set: boolean;
  env?: string;
  hint?: string;
  source?: string;
}

export interface AgentAccountInfo {
  signedIn: boolean;
  email?: string;
  plan?: string;
  label?: string;
  needsLogin?: boolean;
}

export interface AgentInstallMethod {
  id: string;
  label: string;
  command?: string;
  recommended?: boolean;
}

export interface AgentTaskInfo {
  id: string;
  kind: string;
  status: string;
  message?: string;
  startedAt?: number;
  lines: string[];
}

export interface AgentProviderMethod {
  id: string;
  label: string;
  kind: string;
  url?: string;
  hint?: string;
}

export interface AgentProviderAccount {
  id: string;
  label: string;
  email?: string;
  active: boolean;
}

export interface AgentProviderInfo {
  id: string;
  name: string;
  connected: boolean;
  enabled: boolean;
  /** It signs in with a key. */
  takesKey: boolean;
  apiKey?: AgentApiKeyInfo;
  account?: AgentAccountInfo;
  accounts: AgentProviderAccount[];
  methods: AgentProviderMethod[];
  modelsCount?: number;
  note?: string;
}

export interface RichAgentStatus {
  id: string;
  name: string;
  /** 原始 Harness 展示名（默认智能体改名后用于在详情页副标题区分）。 */
  harnessName?: string;
  kind: string;
  available: boolean;
  enabled: boolean;
  custom: boolean;
  /** Added by the user beside the harness's own agent: only these have a color and can be removed. */
  added: boolean;
  harnessId: string;
  color?: string;
  command?: string;
  /** The program picked for its harness, if one was. */
  binary?: string;
  /** What runs when none is picked; empty when the harness runs no program of its own. */
  program?: string;
  /** False only when the computer says its harness runs no program. */
  takesProgram: boolean;
  cli?: AgentCliInfo;
  pkg?: AgentPackageInfo;
  apiKey?: AgentApiKeyInfo;
  account?: AgentAccountInfo;
  providers: AgentProviderInfo[];
  installMethods: AgentInstallMethod[];
  task?: AgentTaskInfo;
  /** A newer version to show everywhere: found, not skipped, and the computer looks for updates by itself. */
  updateAvailable: boolean;
  /** A newer version to show on the agent's own page, also one that was checked for by hand. */
  updateOnOwnPage: boolean;
  /** What installs it: the program the user installed themselves, or the package Kettu runs. */
  updateRoute?: 'cli' | 'package';
  latestVersion?: string;
  supportsUninstall: boolean;
  supportsApiKey: boolean;
  supportsLogout: boolean;
  error?: string;
}

export interface HostEnvironmentInfo {
  shellPath: string;
  detectedShell?: string;
  nodeVersion?: string;
  npmVersion?: string;
  gitVersion?: string;
  pathEntries: string[];
  updatedAt?: number;
}

export interface HarnessUninstallPlan {
  id: string;
  name: string;
  canUninstall: boolean;
  files: string[];
  warning?: string;
}

export interface LightAgentChoice {
  id: string;
  name: string;
  available: boolean;
  models: string[];
}

export interface AgentDotColor {
  id: string;
  hex: string;
}

/** The dots the computer takes, by the names it takes them by. */
export const AGENT_DOT_COLORS: AgentDotColor[] = [
  { id: 'teal', hex: '#2F8F83' },
  { id: 'violet', hex: '#7A5CC0' },
  { id: 'amber', hex: '#B07A12' },
  { id: 'rose', hex: '#C0466C' },
  { id: 'green', hex: '#4B8A39' },
  { id: 'slate', hex: '#66707E' },
];

/** The values offered for when an agent compacts on its own, within the range its harness takes. */
export function compactSteps(unit: string, min: number, max: number): number[] {
  let steps: number[] = [100000, 200000, 272000, 400000, 500000, 750000, 1000000];
  if (unit === 'percent') steps = [50, 60, 70, 75, 80, 85, 90, 95];
  else if (unit === 'reserve') steps = [8000, 16000, 32000, 64000, 100000];
  return steps.filter((value: number): boolean => value >= min && value <= max);
}

/** `272K`, `1.5M` or `272000` for tokens, `85` or `85%` for a percent; undefined when it is neither. */
export function parseCompactInput(unit: string, text: string): number | undefined {
  const typed = text.trim().replace(/[,_\s]/g, '');
  if (unit === 'percent') {
    const percent = /^(\d+)%?$/.exec(typed);
    return percent === null ? undefined : Number(percent[1]);
  }
  const match = /^(\d+(?:\.\d+)?)([km])?$/i.exec(typed);
  if (match === null) return undefined;
  const suffix = (match[2] ?? '').toLowerCase();
  return Math.round(Number(match[1]) * (suffix === 'k' ? 1000 : suffix === 'm' ? 1000000 : 1));
}

/** 85%, 272K, 1.5M; in full when a tenth of the unit cannot hold it. */
export function compactLabel(unit: string, value: number): string {
  if (unit === 'percent') return `${value}%`;
  if (value >= 1000000 && value % 100000 === 0) return `${value / 1000000}M`;
  if (value >= 1000 && value < 1000000 && value % 100 === 0) return `${value / 1000}K`;
  return `${value}`;
}

/**
 * Context-window share (%) at which Kettu automatically sends `/compact` after a completed
 * Antigravity turn. Returns `null` when explicitly disabled (`false`), or `85` when omitted.
 */
export function antigravityAutoCompactThreshold(settings?: HostSettings): number | null {
  const agents = settings?.agents;
  const raw = agents !== undefined ? agents['antigravity']?.autoCompactThreshold : undefined;
  if (raw === false) return null;
  if (typeof raw === 'number' && Number.isInteger(raw) &&
    raw >= AGY_AUTO_COMPACT_MIN_PERCENT && raw <= AGY_AUTO_COMPACT_MAX_PERCENT) {
    return raw;
  }
  return AGY_AUTO_COMPACT_DEFAULT_PERCENT;
}

/**
 * Whether a host supports configuring Antigravity's post-turn auto-compact threshold:
 * true when `settings.agents['antigravity']?.autoCompactThreshold` is present, when the host
 * reports `0.0.0` (dev build) or an unknown/non-semver version, or when semver >= `0.1.109`.
 */
export function hostSupportsAgyAutoCompact(
  hostVersion: string | undefined,
  settings?: HostSettings,
): boolean {
  const agents = settings?.agents;
  if (agents !== undefined && agents['antigravity']?.autoCompactThreshold !== undefined) {
    return true;
  }
  const trimmed = (hostVersion ?? '').trim().replace(/^[vV]/, '');
  if (trimmed.length === 0) return true;
  if (trimmed === '0.0.0' || trimmed.startsWith('0.0.0-')) return true;
  const match = /^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/.exec(trimmed);
  if (match === null) return true;
  const major = Number(match[1]);
  const minor = Number(match[2]);
  const patch = Number(match[3]);
  if (major !== 0) return major > 0;
  if (minor !== 1) return minor > 1;
  if (patch !== 109) return patch > 109;
  return (match[4] ?? '').length === 0;
}

// ---------------------------------------------------------------------------
// Sharing (`Sharing.swift`)
// ---------------------------------------------------------------------------

export type ShareAccess = 'private' | 'code' | 'public';
export type SharingTarget = 'kettu' | 'cloudflare' | 'other';

export interface PublishedArtifact {
  id: string;
  url: string;
  version: number;
  publishedAt: number;
  target: SharingTarget;
  otherAccount: boolean;
  accountEmail?: string;
  access: ShareAccess;
  code?: string;
  codeLocked: boolean;
}

export function publishedArtifactShortUrl(url: string): string {
  let out = url;
  if (out.startsWith('https://')) out = out.slice(8);
  else if (out.startsWith('http://')) out = out.slice(7);
  if (out.endsWith('/')) out = out.slice(0, out.length - 1);
  return out;
}

export interface SharingKettuStorage {
  used: number;
  limit: number;
}

export interface SharingKettuInfo {
  accountEmail?: string;
  storage?: SharingKettuStorage;
}

export interface SharingCloudflareInfo {
  accountId: string;
  subdomain: string;
  plainText: boolean;
}

export interface SharingAutoBlocked {
  id: string;
  reason: string;
}

export interface SharingAutoInfo {
  enabled: boolean;
  blocked: SharingAutoBlocked[];
}

export interface SharingStatus {
  kettu: SharingKettuInfo;
  cloudflare?: SharingCloudflareInfo;
  published: PublishedArtifact[];
  auto?: SharingAutoInfo;
}

export interface CloudflareAccountChoice {
  id: string;
  name: string;
  subdomain?: string;
}

export interface CloudflareConnectionResult {
  connected?: SharingStatus;
  choices?: CloudflareAccountChoice[];
  failedReason?: string;
  failedMessage?: string;
}

export function isCloudflareToken(token: string): boolean {
  if (token.length < 1 || token.length > 256) return false;
  for (let i = 0; i < token.length; i++) {
    const code = token.charCodeAt(i);
    if (code < 0x21 || code > 0x7e) return false;
  }
  return true;
}

// ---------------------------------------------------------------------------
// Installed Plugins (`PluginTypes.swift`)
// ---------------------------------------------------------------------------

export type PluginSourceKind = 'local' | 'github' | 'kettu';

export interface PluginSource {
  kind: PluginSourceKind;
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

export interface PluginServer {
  name: string;
  type: string;
  runs: string;
}

export type PluginSettingValueKind = 'bool' | 'text';

export interface PluginSettingValue {
  kind: PluginSettingValueKind;
  boolValue?: boolean;
  textValue?: string;
}

export interface PluginScriptDecl {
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
  kettu?: string;
  icon?: string;
  skills: PluginItem[];
  servers: PluginServer[];
  commands: PluginItem[];
  roles: PluginItem[];
  workflows: PluginItem[];
  themes: PluginItem[];
  templates: PluginItem[];
  script?: PluginScriptDecl;
  memoryBackend?: PluginMemoryBackendDecl | null;
  permissions: string[];
  settings: PluginSetting[];
  warnings: string[];
}

export interface PluginHeldUpdate {
  version?: string;
  revision: string;
  script: boolean;
  permissions: string[];
  declared?: string[];
  foundAt: number;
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
  previousVersion?: string;
  previousRevision?: string;
  held?: PluginHeldUpdate;
  updateError?: string;
  values: Record<string, PluginSettingValue>;
  secretsSet: string[];
  scriptState?: string;
  activeMemoryLayers?: MemoryLayer[];
}

export type PluginRisk = 'normal' | 'caution' | 'high';

export interface PluginPermission {
  raw: string;
  kind: string;
  domain?: string;
  subdomains: boolean;
  risk: PluginRisk;
}

export function pickPluginText(texts: Record<string, string> | undefined, own: string, locale: string): string {
  if (texts !== undefined) {
    const exact = texts[locale];
    if (exact !== undefined && exact.length > 0) return exact;
    const dashIdx = locale.indexOf('-');
    const shortTag = dashIdx > 0 ? locale.slice(0, dashIdx) : locale;
    const shortHit = texts[shortTag];
    if (shortHit !== undefined && shortHit.length > 0) return shortHit;
    const enHit = texts['en'];
    if (enHit !== undefined && enHit.length > 0) return enHit;
  }
  return own;
}

export function parsePluginPermission(raw: string): PluginPermission {
  if (raw.startsWith('network:')) {
    let domain = raw.slice('network:'.length);
    const subdomains = domain.startsWith('*.');
    if (subdomains) domain = domain.slice(2);
    return { raw, kind: 'network', domain, subdomains, risk: 'normal' };
  }
  let risk: PluginRisk = 'normal';
  if (raw === 'prompt.attach' || raw === 'requests.check') {
    risk = 'caution';
  } else if (raw === 'sessions.content' || raw === 'requests.answer' || raw === 'sessions.start') {
    risk = 'high';
  }
  return { raw, kind: raw, subdomains: false, risk };
}

function pluginRiskRank(risk: PluginRisk): number {
  if (risk === 'high') return 2;
  if (risk === 'caution') return 1;
  return 0;
}

export function listPluginPermissions(raws: string[]): PluginPermission[] {
  const parsed: PluginPermission[] = [];
  for (let i = 0; i < raws.length; i++) {
    parsed.push(parsePluginPermission(raws[i]));
  }
  parsed.sort((a: PluginPermission, b: PluginPermission) => pluginRiskRank(a.risk) - pluginRiskRank(b.risk));
  return parsed;
}

// ---------------------------------------------------------------------------
// Per-Host Notification Choices (`HostNotifications.swift`)
// ---------------------------------------------------------------------------

export interface HostNotificationChoices {
  permission: boolean;
  turnEnded: boolean;
  errors: boolean;
  routines: boolean;
  onlyAway: boolean;
  details: boolean;
  muted: string[];
  updates?: boolean;
  planLimits?: boolean;
  liveActivityProgress?: boolean;
  tasks?: boolean;
  device?: boolean;
}

export interface HostNotificationsState {
  choices: HostNotificationChoices;
  hasTarget: boolean;
  signedIn: boolean;
  hostId?: string;
}

export interface HostNotificationsPatch {
  permission?: boolean;
  turnEnded?: boolean;
  errors?: boolean;
  routines?: boolean;
  onlyAway?: boolean;
  details?: boolean;
  muted?: string[];
  updates?: boolean;
  planLimits?: boolean;
  liveActivityProgress?: boolean;
  tasks?: boolean;
  device?: boolean;
}

export type NotificationKindKey =
  | 'permission'
  | 'turnEnded'
  | 'errors'
  | 'routines'
  | 'tasks'
  | 'planLimits'
  | 'updates'
  | 'device';

export function offeredNotificationKinds(choices: HostNotificationChoices): NotificationKindKey[] {
  const list: NotificationKindKey[] = ['permission', 'turnEnded', 'errors', 'routines'];
  if (choices.tasks !== undefined) list.push('tasks');
  if (choices.planLimits !== undefined) list.push('planLimits');
  if (choices.updates !== undefined) list.push('updates');
  if (choices.device !== undefined) list.push('device');
  return list;
}

export function isNotificationKindEnabled(choices: HostNotificationChoices, kind: NotificationKindKey): boolean {
  switch (kind) {
    case 'permission': return choices.permission;
    case 'turnEnded': return choices.turnEnded;
    case 'errors': return choices.errors;
    case 'routines': return choices.routines;
    case 'tasks': return choices.tasks === true;
    case 'planLimits': return choices.planLimits === true;
    case 'updates': return choices.updates === true;
    case 'device': return choices.device === true;
    default: return false;
  }
}

export function cloneNotificationChoices(src: HostNotificationChoices): HostNotificationChoices {
  return {
    permission: src.permission,
    turnEnded: src.turnEnded,
    errors: src.errors,
    routines: src.routines,
    onlyAway: src.onlyAway,
    details: src.details,
    muted: src.muted.slice(),
    updates: src.updates,
    planLimits: src.planLimits,
    liveActivityProgress: src.liveActivityProgress,
    tasks: src.tasks,
    device: src.device,
  };
}

// ---------------------------------------------------------------------------
// Owner-Editable Remote Access Disconnect Safety Guard (D2)
// ---------------------------------------------------------------------------

export type RemoteDisconnectAction =
  | 'disable_remote'
  | 'disable_official_relay'
  | 'disable_own_relay'
  | 'disable_direct'
  | 'change_direct_port'
  | 'reset_remote'
  | 'remove_this_device';

export type RemoteDisconnectReasonKey =
  | 'none'
  | 'disable_remote'
  | 'disable_active_relay'
  | 'disable_active_own_relay'
  | 'disable_active_direct'
  | 'change_active_port'
  | 'reset_remote'
  | 'remove_this_device';

export interface RemoteDisconnectContext {
  /** Active transport currently used by this phone: 'direct' | 'relay' | 'own-relay' | 'unknown'. */
  activeRoute: string;
  relayEnabled: boolean;
  ownRelayEnabled: boolean;
  directEnabled: boolean;
}

export interface RemoteDisconnectGuard {
  requiresConfirm: boolean;
  willDisconnectNow: boolean;
  severe: boolean;
  reasonKey: RemoteDisconnectReasonKey;
}

/**
 * Evaluates whether changing a host's remote access configuration from this phone
 * could drop the active connection or lock out this phone until changed at the computer.
 */
export function evaluateRemoteDisconnectGuard(
  action: RemoteDisconnectAction,
  ctx: RemoteDisconnectContext,
): RemoteDisconnectGuard {
  if (action === 'disable_remote') {
    return { requiresConfirm: true, willDisconnectNow: true, severe: true, reasonKey: 'disable_remote' };
  }
  if (action === 'reset_remote') {
    return { requiresConfirm: true, willDisconnectNow: true, severe: true, reasonKey: 'reset_remote' };
  }
  if (action === 'remove_this_device') {
    return { requiresConfirm: true, willDisconnectNow: true, severe: true, reasonKey: 'remove_this_device' };
  }
  if (action === 'disable_official_relay') {
    const active = ctx.activeRoute === 'relay';
    const noFallback = !ctx.directEnabled && !ctx.ownRelayEnabled;
    if (active || noFallback) {
      return {
        requiresConfirm: true,
        willDisconnectNow: active,
        severe: noFallback,
        reasonKey: 'disable_active_relay',
      };
    }
    return { requiresConfirm: false, willDisconnectNow: false, severe: false, reasonKey: 'none' };
  }
  if (action === 'disable_own_relay') {
    const active = ctx.activeRoute === 'own-relay';
    const noFallback = !ctx.directEnabled && !ctx.relayEnabled;
    if (active || noFallback) {
      return {
        requiresConfirm: true,
        willDisconnectNow: active,
        severe: noFallback,
        reasonKey: 'disable_active_own_relay',
      };
    }
    return { requiresConfirm: false, willDisconnectNow: false, severe: false, reasonKey: 'none' };
  }
  if (action === 'disable_direct') {
    const active = ctx.activeRoute === 'direct';
    const noFallback = !ctx.relayEnabled && !ctx.ownRelayEnabled;
    if (active || noFallback) {
      return {
        requiresConfirm: true,
        willDisconnectNow: active,
        severe: noFallback,
        reasonKey: 'disable_active_direct',
      };
    }
    return { requiresConfirm: false, willDisconnectNow: false, severe: false, reasonKey: 'none' };
  }
  if (action === 'change_direct_port') {
    if (ctx.activeRoute === 'direct') {
      return {
        requiresConfirm: true,
        willDisconnectNow: true,
        severe: !ctx.relayEnabled && !ctx.ownRelayEnabled,
        reasonKey: 'change_active_port',
      };
    }
    return { requiresConfirm: false, willDisconnectNow: false, severe: false, reasonKey: 'none' };
  }
  return { requiresConfirm: false, willDisconnectNow: false, severe: false, reasonKey: 'none' };
}

// ---------------------------------------------------------------------------
// Model Providers (`ProviderTypes.swift`, `providers.*`, `agentProviders.listAll`)
// ---------------------------------------------------------------------------

export type ProviderCategory = 'builtin' | 'aggregator' | 'local' | 'custom';

export type ProviderProtocol = 'anthropic' | 'chat' | 'responses' | 'gemini';

export const PROVIDER_PROTOCOLS: ProviderProtocol[] = ['anthropic', 'chat', 'responses', 'gemini'];

export interface ProviderProtocolProbeStatus {
  status: string;
  latencyMs?: number;
  error?: string;
}

export interface ProviderStatusInfo {
  state?: string;
  protocols?: Record<string, ProviderProtocolProbeStatus>;
}

export interface ProviderEndpoints {
  anthropic?: string;
  openaiChat?: string;
  openaiResponses?: string;
  gemini?: string;
}

export interface ProviderPricing {
  input?: number;
  output?: number;
  cacheRead?: number;
  cacheWrite?: number;
  currency?: string;
}

export interface ProviderCapabilities {
  vision?: boolean;
  reasoning?: boolean;
  tools?: boolean;
  caching?: boolean;
}

export interface ProviderModel {
  id: string;
  name?: string;
  enabled: boolean;
  contextWindow?: number;
  /** Codex runs the model with a context length of its own instead. */
  codexKeepsWindow?: boolean;
  maxOutput?: number;
  pricing?: ProviderPricing;
  capabilities?: ProviderCapabilities;
  custom?: boolean;
  protocols?: ProviderProtocol[];
  reasoning?: boolean;
  reasoningLevels?: string[];
  missingUpstream?: boolean;
  /** Where the model comes from: `preset`, `synced` or `custom`. */
  source?: string;
  /** The model as the computer sent it, so that saving one change keeps the rest. */
  wire?: Object;
}

export interface ProviderBalance {
  amount?: number;
  currency?: string;
  total?: number;
  used?: number;
  remaining?: number;
  updatedAt?: number;
  error?: string;
}

export interface ProviderPreset {
  id: string;
  name: string;
  category: ProviderCategory;
  website?: string;
  apiKeyUrl?: string;
  description?: string;
  endpoints: ProviderEndpoints;
  defaultModels: ProviderModel[];
  supportsBalance?: boolean;
  supportsModelSync?: boolean;
  envVars: string[];
  /** The preset as the computer sent it, for what a provider made from it takes over. */
  wire?: Object;
}

export interface HostModelProvider {
  id: string;
  name: string;
  presetId?: string;
  category: ProviderCategory;
  enabled: boolean;
  hasKey: boolean;
  keyHint?: string;
  /** The addresses changed since the key was saved, so the computer does not use it for now. */
  keyUnconfirmed?: boolean;
  endpoints: ProviderEndpoints;
  models: ProviderModel[];
  followPresetUpdates?: boolean;
  balance?: ProviderBalance;
  status?: ProviderStatusInfo;
  createdAt?: number;
  updatedAt?: number;
  note?: string;
}

export interface ProviderTestResult {
  ok: boolean;
  latencyMs?: number;
  error?: string;
  model?: string;
  endpoint?: string;
  statusCode?: number;
}

export interface ProviderSyncModelsResult {
  added: ProviderModel[];
  removed: string[];
  updated: ProviderModel[];
  unchangedCount: number;
  error?: string;
}

export interface DiscoveredConfigProvider {
  id: string;
  name: string;
  source: string;
  endpoint?: string;
  hasKey: boolean;
  keyHint?: string;
  presetId?: string;
  models: string[];
  alreadyImported?: boolean;
  /** The agent whose configuration file names it. */
  agentId?: string;
}

export interface SessionProviderView {
  providerId: string;
  model: string;
  protocol?: ProviderProtocol;
}

export interface PendingSessionProvider {
  provider: SessionProviderView | null;
  sameProtocol: boolean;
}

export interface AgentProviderTerminalConfig {
  enabled: boolean;
  backedUp?: boolean;
}

export interface AgentProviderBindingConfig {
  providerId: string;
  mainModel?: string;
  fastModel?: string | null;
  subagentModel?: string | null;
  contextWindow?: number | null;
  terminal?: AgentProviderTerminalConfig;
  convert?: boolean;
}

export type AgentDefaultProviderChoiceKind = 'official' | 'provider';

export interface AgentDefaultProviderChoice {
  kind: AgentDefaultProviderChoiceKind;
  providerId?: string;
  model?: string | null;
}

export interface AgentProvidersConfig {
  bindings: AgentProviderBindingConfig[];
  defaultSelection?: AgentDefaultProviderChoice | null;
  /** When true, official/native login and models are hidden and sessions never fall back to them. */
  officialDisabled?: boolean;
}

export const PROVIDER_CONTEXT_PRESETS: number[] = [32000, 64000, 128000, 200000, 1000000];

export function formatProviderContextTokens(tokens?: number): string {
  if (tokens === undefined || !Number.isFinite(tokens) || tokens <= 0) return '';
  if (tokens >= 1000000) {
    const m = tokens / 1000000;
    return Math.round(m) === m ? `${Math.round(m)}M` : `${m.toFixed(1)}M`;
  }
  if (tokens >= 1000) {
    const k = Math.round(tokens / 1000);
    return `${k}K`;
  }
  return `${Math.round(tokens)}`;
}

export function formatProviderMoney(amount: number, currency?: string): string {
  if (!Number.isFinite(amount)) return '';
  const code = (currency ?? 'USD').toUpperCase();
  const sym = code === 'CNY' || code === 'RMB' ? '¥' : code === 'EUR' ? '€' : '$';
  const abs = Math.abs(amount);
  const formatted = abs >= 100 ? abs.toFixed(0) : abs >= 10 ? abs.toFixed(2) : abs.toFixed(2);
  return amount < 0 ? `-${sym}${formatted}` : `${sym}${formatted}`;
}

export function formatProviderCompactPrice(pricing?: ProviderPricing): string {
  if (pricing === undefined) return '';
  if (pricing.input === undefined && pricing.output === undefined) return '';
  const cur = pricing.currency;
  const iStr = pricing.input !== undefined ? formatProviderMoney(pricing.input, cur) : '–';
  const oStr = pricing.output !== undefined ? formatProviderMoney(pricing.output, cur) : '–';
  return `${iStr} / ${oStr}`;
}

export function formatProviderBalance(balance?: ProviderBalance): string {
  if (balance === undefined) return '';
  const value = balance.remaining !== undefined ? balance.remaining : balance.amount;
  if (value === undefined || !Number.isFinite(value)) return '';
  return formatProviderMoney(value, balance.currency);
}

export function providerEnabledModelCount(provider: HostModelProvider): number {
  let count = 0;
  for (let i = 0; i < provider.models.length; i++) {
    if (provider.models[i].enabled) count++;
  }
  return count;
}

export function providerEndpointsSummary(endpoints: ProviderEndpoints): string[] {
  const out: string[] = [];
  if (endpoints.anthropic !== undefined && endpoints.anthropic.trim().length > 0) {
    out.push(`Anthropic: ${endpoints.anthropic.trim()}`);
  }
  if (endpoints.openaiChat !== undefined && endpoints.openaiChat.trim().length > 0) {
    out.push(`Chat: ${endpoints.openaiChat.trim()}`);
  }
  if (endpoints.openaiResponses !== undefined && endpoints.openaiResponses.trim().length > 0) {
    out.push(`Responses: ${endpoints.openaiResponses.trim()}`);
  }
  return out;
}

// Theme package models and token resolvers live in ./ThemePackage.ts.
