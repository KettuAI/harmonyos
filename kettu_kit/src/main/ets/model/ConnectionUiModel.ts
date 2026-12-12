// Pure UI & protocol models for Connection & Relay Unification (D2-D4) across HarmonyOS screens:
// - Zero hostname/IP leak sanitization for official relay region labels
// - Pure-official global region picker filtering & summary formatting
// - Per-host dual-relay capability detection & route badge formatting
// - Remote access status/settings parsing & D3 offline-device disable warning logic

import { parseHttpOrigin, RELAY_URL, trustedRelay } from '../protocol/Relay';
import { isIpHost, localizedRegionName, parseRelayPreference } from '../protocol/RelayRegions';
import type { HostSignal } from '../protocol/HostLink';
import type { HostRelay, HostRelayRoutePreference } from '../protocol/ProtocolTypes';
import type { HostSummary } from './DomainModels';

/** Typed remote settings patch payload sent via settings.update. */
export interface RemoteSettingsPatch {
  enabled?: boolean;
  name?: string;
  relay?: boolean;
  ownRelayEnabled?: boolean;
}

const IPV4_LITERAL_RE = /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}(:\d+)?$/;
const IPV6_LITERAL_RE = /^\[[0-9a-fA-F:]+\](:\d+)?$/;
const SCHEME_PREFIX_RE = /^(https?|wss?):\/\//i;
const HOST_PORT_RE = /^[a-z0-9.-]+:\d{2,5}$/i;
const OFFICIAL_DOMAIN_RE = /(^|\.)kettu\.sh$/i;

/** Lightweight region row shape compatible with RelayRegionSnapshot rows. */
export interface OfficialRegionRowLike {
  id: string;
  origin: string;
  name: string;
  names: Record<string, string>;
  state: string;
  pinned: boolean;
  rtt: number | null;
  measured: boolean;
}

/** Per-host relay channel capabilities derived from pairing metadata & live relay messages. */
export interface HostRelayCapabilities {
  hasOfficial: boolean;
  hasOwn: boolean;
  ownPinned: boolean;
  ownOrigin: string | null;
}

export interface HostRouteDisplay {
  kind: 'direct' | 'official' | 'own' | 'connecting' | 'reconnecting' | 'offline' | 'unreachable';
  /** Concise localized badge/route label (never leaks official hostnames or IPs). */
  badge: string;
  /** Localized official region name when connected through an official regional node. */
  regionName: string | null;
  /** True when the host has both official and own relays configured. */
  dualRelay: boolean;
}

export interface HostRouteCopy {
  language: string;
  direct: string;
  officialBadge: string;
  officialRegionBadge: string;
  ownBadge: string;
  mainRelay: string;
  connecting: string;
  reconnecting: string;
  offline: string;
  unreachable: string;
  removed: string;
  updateClient: string;
  updateHost: string;
  otherAccount: string;
  lanHost: string;
}

export interface RemotePairedDevice {
  id: string;
  name: string;
  platform: string;
  kind: string;
  online: boolean;
  isCurrent: boolean;
  addedAt?: number;
  lastSeenAt?: number;
}

export interface RemoteOfficialRegionItem {
  id: string;
  /** Localized display name, sanitized to never expose raw hostnames or IP addresses. */
  label: string;
  state: string;
  rtt: number | null;
  active: boolean;
}

export interface RemoteOwnRelayStatus {
  configured: boolean;
  enabled: boolean;
  state: string;
  pinned: boolean;
  keyTail: string;
  rtt: number | null;
  label: string;
  error?: string;
}

export interface RemoteAccessStatusData {
  state: string;
  hostName: string;
  systemName: string;
  isDaemon: boolean;
  directState: string;
  directAddresses: string[];
  officialState: string;
  officialRegions: RemoteOfficialRegionItem[];
  ownRelay: RemoteOwnRelayStatus;
  devices: RemotePairedDevice[];
  onlineIds: string[];
  accountSignedIn: boolean;
}

export interface RemoteAccessSettingsData {
  enabled: boolean;
  name: string;
  terminal: boolean;
  discoverable: boolean;
  officialRelay: boolean;
  ownRelayEnabled: boolean;
  ownRelayConfigured: boolean;
  direct: boolean;
}

/** 远端主机可发现性展示模式（按官方/自建中继启用组合区分）。 */
export type HostDiscoverableMode = 'disabled' | 'off' | 'both' | 'official' | 'own';

/** 远端主机可发现性只读状态结果。 */
export interface HostDiscoverableStatus {
  /** 远程访问开启且至少开启一个中继通道时为 true。 */
  active: boolean;
  /** 主机 remote.discoverable 配置开关值。 */
  enabled: boolean;
  /** 对应的展示与说明模式。 */
  mode: HostDiscoverableMode;
}

export type RelayDisableTarget = 'official' | 'own';

export interface RelayDisableWarning {
  kind: 'none' | 'offline_dual_relay' | 'no_relay_left';
  target?: RelayDisableTarget;
  offlineDevices: RemotePairedDevice[];
  deviceCount: number;
}

export interface EvaluateRelayDisableInput {
  officialEnabled: boolean;
  ownEnabled: boolean;
  target: RelayDisableTarget;
  devices: ReadonlyArray<RemotePairedDevice>;
}

type JsonLikeValue = Object | string | number | boolean | null | undefined;

function asObject(value: JsonLikeValue): Record<string, JsonLikeValue> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, JsonLikeValue>
    : null;
}

function asString(value: JsonLikeValue): string {
  return typeof value === 'string' ? value.trim() : '';
}

function asFiniteRtt(value: JsonLikeValue): number | null {
  if (typeof value === 'number' && Number.isFinite(value) && value >= 0) {
    return Math.round(value);
  }
  return null;
}

function normalizeLanguageTag(language: string): string {
  const lower = language.trim().toLowerCase();
  if (lower === 'zh-cn' || lower.startsWith('zh')) {
    return 'zh-cn';
  }
  return 'en';
}

/**
 * Returns true when a display string looks like a raw URL, IP literal, host:port,
 * or *.kettu.sh hostname that must never be surfaced for an official relay node.
 */
export function isRawOfficialEndpoint(text: string): boolean {
  const trimmed = text.trim();
  if (trimmed.length === 0) {
    return false;
  }
  if (SCHEME_PREFIX_RE.test(trimmed)) {
    return true;
  }
  if (IPV4_LITERAL_RE.test(trimmed) || IPV6_LITERAL_RE.test(trimmed) || HOST_PORT_RE.test(trimmed)) {
    return true;
  }
  const hostCandidate = trimmed.split('/')[0].toLowerCase();
  if (OFFICIAL_DOMAIN_RE.test(hostCandidate)) {
    return true;
  }
  if (/^[a-z0-9-]+(\.[a-z0-9-]+){2,}$/i.test(hostCandidate)) {
    return true;
  }
  return false;
}

/**
 * Resolves a safe, localized display name for an official relay region.
 * Never returns raw official hostnames, URLs, or IP literals.
 */
export function safeOfficialRegionName(
  name: string,
  names: Record<string, string>,
  language: string,
  origin: string,
  fallbackMain: string,
  fallbackOfficial: string,
): string {
  if (origin === RELAY_URL) {
    return fallbackMain;
  }
  const localized = localizedRegionName(name, names, normalizeLanguageTag(language)).trim();
  if (localized.length > 0 && !isRawOfficialEndpoint(localized)) {
    return localized;
  }
  const plain = name.trim();
  if (plain.length > 0 && !isRawOfficialEndpoint(plain)) {
    return plain;
  }
  return fallbackOfficial;
}

/** Sanitizes an arbitrary official region label string so raw hostnames/IPs never leak. */
export function sanitizeOfficialRegionLabel(
  raw: string | undefined | null,
  fallbackOfficial: string,
): string {
  const trimmed = (raw ?? '').trim();
  if (trimmed.length === 0 || isRawOfficialEndpoint(trimmed)) {
    return fallbackOfficial;
  }
  return trimmed;
}

/**
 * Normalizes the stored global relay preference for the pure-official selector.
 * Any legacy `own:<origin>` preference is treated as `'auto'` so own relays never
 * appear in or control the global official region picker.
 */
export function resolveGlobalOfficialPreference(rawPreference: string | null | undefined): string {
  const parsed = parseRelayPreference(rawPreference);
  if (parsed.kind === 'official') {
    return `official:${parsed.id}`;
  }
  return 'auto';
}

/**
 * Filters and orders rows for the pure-official region selector sheet:
 * - Excludes every own-relay row (`state === 'own'`)
 * - Keeps active official nodes (or main relay fallback when the list has not loaded)
 * - Retains currently used official origins without leaking raw hostnames or IP literals
 * - Orders in-use nodes first, then by measured RTT ascending
 */
export function officialRegionsForPicker(
  rows: ReadonlyArray<OfficialRegionRowLike>,
  inUseOfficialOrigins: ReadonlyArray<string>,
  fallbackMainLabel: string,
  fallbackOfficialLabel: string,
): OfficialRegionRowLike[] {
  const officialOnly: OfficialRegionRowLike[] = [];
  const ownOrigins: Set<string> = new Set();
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (row.state === 'own') {
      ownOrigins.add(row.origin);
      continue;
    }
    officialOnly.push(row);
  }
  const active = officialOnly.filter((row: OfficialRegionRowLike): boolean => row.state === 'active');
  const shown: OfficialRegionRowLike[] = active.length > 0
    ? active.slice()
    : officialOnly.filter((row: OfficialRegionRowLike): boolean => row.origin === RELAY_URL);

  const sortedUsed = inUseOfficialOrigins.slice().sort();
  for (let i = 0; i < sortedUsed.length; i++) {
    const origin = sortedUsed[i];
    if (ownOrigins.has(origin) || shown.some((row: OfficialRegionRowLike): boolean => row.origin === origin)) {
      continue;
    }
    const known = officialOnly.find((row: OfficialRegionRowLike): boolean => row.origin === origin);
    if (known !== undefined) {
      shown.push(known);
      continue;
    }
    const parsed = parseHttpOrigin(origin);
    const isPinnedIp = parsed !== null && parsed.protocol === 'https:' && parsed.port.length > 0 && isIpHost(parsed.hostname);
    if (trustedRelay(origin, RELAY_URL) || isPinnedIp) {
      shown.push({
        id: origin === RELAY_URL ? 'main' : `region-${shown.length + 1}`,
        origin,
        name: origin === RELAY_URL ? fallbackMainLabel : fallbackOfficialLabel,
        names: {},
        state: 'known',
        pinned: isPinnedIp,
        rtt: null,
        measured: false,
      });
    }
  }

  return shown.sort((a: OfficialRegionRowLike, b: OfficialRegionRowLike): number => {
    const aUsed = inUseOfficialOrigins.includes(a.origin);
    const bUsed = inUseOfficialOrigins.includes(b.origin);
    if (aUsed !== bUsed) {
      return aUsed ? -1 : 1;
    }
    const aRtt = a.rtt !== null ? a.rtt : Number.POSITIVE_INFINITY;
    const bRtt = b.rtt !== null ? b.rtt : Number.POSITIVE_INFINITY;
    if (aRtt !== bRtt) {
      return aRtt - bRtt;
    }
    return a.id.localeCompare(b.id);
  });
}

/**
 * Formats the compact summary value shown on Settings > Connection's official region row.
 */
export function officialPreferenceSummary(
  rawPreference: string,
  rows: ReadonlyArray<OfficialRegionRowLike>,
  language: string,
  automaticLabel: string,
  fallbackMain: string,
  fallbackOfficial: string,
): string {
  const normalized = resolveGlobalOfficialPreference(rawPreference);
  if (normalized === 'auto') {
    return automaticLabel;
  }
  const targetId = normalized.slice('official:'.length);
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (row.state === 'own') {
      continue;
    }
    const rowId = row.origin === RELAY_URL ? 'main' : row.id;
    if (rowId === targetId) {
      return safeOfficialRegionName(row.name, row.names, language, row.origin, fallbackMain, fallbackOfficial);
    }
  }
  if (targetId === 'main') {
    return fallbackMain;
  }
  return automaticLabel;
}

export interface HostLiveRelayStatus {
  ownOrigin: string | null;
  usesOfficial: boolean;
}

/** Detects whether a paired host supports official relay, own relay, or both. */
export function deriveHostRelayCapabilities(
  relay: HostRelay | undefined,
  liveStatus: HostLiveRelayStatus | null,
): HostRelayCapabilities {
  let ownOrigin: string | null = liveStatus?.ownOrigin ?? null;
  let ownPinned = false;
  let hasOfficial = liveStatus?.usesOfficial ?? false;

  if (relay !== undefined) {
    if (relay.own !== undefined) {
      if (ownOrigin === null) {
        ownOrigin = relay.own.url;
      }
      if (relay.own.pin !== undefined && relay.own.pin.length > 0) {
        ownPinned = true;
      }
    } else if (relay.urls.length > 0 && !relay.urls.some((u: string): boolean => trustedRelay(u, RELAY_URL))) {
      if (ownOrigin === null) {
        ownOrigin = relay.urls[0];
      }
      if (relay.pin !== undefined && relay.pin.length > 0) {
        ownPinned = true;
      }
    }
    if (!hasOfficial) {
      hasOfficial = relay.urls.some((u: string): boolean => trustedRelay(u, RELAY_URL));
    }
  }

  return {
    hasOfficial,
    hasOwn: ownOrigin !== null && ownOrigin.length > 0,
    ownPinned,
    ownOrigin,
  };
}

export function isDualRelayHost(caps: HostRelayCapabilities): boolean {
  return caps.hasOfficial && caps.hasOwn;
}

export function effectiveHostRelayPreference(pref: HostRelayRoutePreference | undefined): HostRelayRoutePreference {
  if (pref === 'own' || pref === 'official') {
    return pref;
  }
  return 'auto';
}

function resolveSignalOf(host: HostSummary): HostSignal {
  if (host.signal !== undefined) {
    return host.signal;
  }
  return host.connection === 'offline' ? 'offline' : 'connected';
}

/**
 * Formats a host's live connection route cleanly across Computers list, Connection settings,
 * and Computer Detail, guaranteeing zero raw official hostname/IP exposure.
 */
export function formatHostRouteDisplay(
  host: HostSummary,
  officialRows: ReadonlyArray<OfficialRegionRowLike>,
  ownRows: ReadonlyArray<OfficialRegionRowLike>,
  caps: HostRelayCapabilities,
  copy: HostRouteCopy,
): HostRouteDisplay {
  const dualRelay = isDualRelayHost(caps);
  const signal = resolveSignalOf(host);

  if (signal === 'connecting') {
    return { kind: 'connecting', badge: copy.connecting, regionName: null, dualRelay };
  }
  if (signal === 'reconnecting') {
    return { kind: 'reconnecting', badge: copy.reconnecting, regionName: null, dualRelay };
  }
  if (host.connection === 'offline') {
    let reasonLabel = signal === 'unreachable' ? copy.unreachable : copy.offline;
    if (host.connectionReason === 'removed' || host.connectionReason === 'rejected') {
      reasonLabel = copy.removed;
    } else if (host.connectionReason === 'update_client') {
      reasonLabel = copy.updateClient;
    } else if (host.connectionReason === 'update_host') {
      reasonLabel = copy.updateHost;
    } else if (host.connectionReason === 'other_account') {
      reasonLabel = copy.otherAccount;
    }
    return {
      kind: signal === 'unreachable' ? 'unreachable' : 'offline',
      badge: reasonLabel,
      regionName: null,
      dualRelay,
    };
  }
  if (host.connection === 'direct') {
    return { kind: 'direct', badge: copy.direct, regionName: null, dualRelay };
  }
  if (host.connection === 'relay') {
    const origin = host.relayOrigin ?? '';
    // Prefer connection-layer single source of truth (`relayIsOwn`); fall back to host-scoped `ownOrigin` only.
    const isOwn = host.relayIsOwn === true || (
      host.relayIsOwn !== false &&
      origin.length > 0 && (
        (caps.ownOrigin !== null && caps.ownOrigin === origin) ||
        (caps.ownOrigin === null && ownRows.some((row: OfficialRegionRowLike): boolean => row.origin === origin))
      )
    );
    if (isOwn) {
      return { kind: 'own', badge: copy.ownBadge, regionName: null, dualRelay };
    }
    if (origin.length > 0) {
      if (origin === RELAY_URL) {
        return {
          kind: 'official',
          badge: copy.officialRegionBadge.replace('%s', copy.mainRelay),
          regionName: copy.mainRelay,
          dualRelay,
        };
      }
      const matched = officialRows.find((row: OfficialRegionRowLike): boolean =>
        row.state !== 'own' && row.origin === origin);
      if (matched !== undefined) {
        const label = safeOfficialRegionName(
          matched.name,
          matched.names,
          copy.language,
          matched.origin,
          copy.mainRelay,
          copy.officialBadge,
        );
        return {
          kind: 'official',
          badge: label === copy.officialBadge
            ? copy.officialBadge
            : copy.officialRegionBadge.replace('%s', label),
          regionName: label,
          dualRelay,
        };
      }
    }
    const cleanRegion = sanitizeOfficialRegionLabel(host.relayRegion, '');
    if (cleanRegion.length > 0) {
      return {
        kind: 'official',
        badge: copy.officialRegionBadge.replace('%s', cleanRegion),
        regionName: cleanRegion,
        dualRelay,
      };
    }
    return { kind: 'official', badge: copy.officialBadge, regionName: null, dualRelay };
  }
  return { kind: 'offline', badge: copy.offline, regionName: null, dualRelay };
}

/**
 * Returns the unified mobile connection copy (`Local network` / `局域网`,
 * `Official relay · <Region>` / `官方中继 · <地区>`, `Update Kettu to connect` / `更新 Kettu 以连接`).
 */
export function unifiedHostRouteCopy(language: string): HostRouteCopy {
  const zh = normalizeLanguageTag(language) === 'zh-cn';
  if (zh) {
    return {
      language: 'zh-CN',
      direct: '局域网',
      officialBadge: '官方中继',
      officialRegionBadge: '官方中继 · %s',
      ownBadge: '自建中继',
      mainRelay: '主线路',
      connecting: '连接中…',
      reconnecting: '正在重连…',
      offline: '离线',
      unreachable: '无法访问',
      removed: '已移除',
      updateClient: '更新 Kettu 以连接',
      updateHost: '更新 Kettu 以连接',
      otherAccount: '已登录其他账号',
      lanHost: '局域网',
    };
  }
  return {
    language: 'en',
    direct: 'Local network',
    officialBadge: 'Official relay',
    officialRegionBadge: 'Official relay · %s',
    ownBadge: 'Your relay',
    mainRelay: 'Main',
    connecting: 'Connecting…',
    reconnecting: 'Reconnecting…',
    offline: 'Offline',
    unreachable: 'Unreachable',
    removed: 'Removed',
    updateClient: 'Update Kettu to connect',
    updateHost: 'Update Kettu to connect',
    otherAccount: 'Signed into another account',
    lanHost: 'Local network',
  };
}

/** Convenience formatter applying unified mobile connection wording for a paired host. */
export function formatUnifiedHostConnection(
  host: HostSummary,
  officialRows: ReadonlyArray<OfficialRegionRowLike>,
  ownRows: ReadonlyArray<OfficialRegionRowLike>,
  caps: HostRelayCapabilities,
  language: string,
): HostRouteDisplay {
  return formatHostRouteDisplay(host, officialRows, ownRows, caps, unifiedHostRouteCopy(language));
}

function ownRelayDisplayLabel(rawUrl: string): string {
  const parsed = parseHttpOrigin(rawUrl);
  if (parsed !== null) {
    return parsed.port.length > 0 ? `${parsed.hostname}:${parsed.port}` : parsed.hostname;
  }
  return rawUrl.replace(/^https?:\/\//i, '').replace(/\/+$/, '');
}

function normalizeRelayOrigin(rawUrl: string): string {
  if (rawUrl.length === 0) {
    return '';
  }
  const httpUrl = rawUrl.replace(/^wss:\/\//i, 'https://').replace(/^ws:\/\//i, 'http://');
  return parseHttpOrigin(httpUrl)?.origin ?? httpUrl;
}

function summarizeOfficialRelayState(states: ReadonlyArray<string>): string {
  if (states.some((s: string): boolean => s === 'connected' || s === 'ready' || s === 'active')) {
    return 'connected';
  }
  if (states.some((s: string): boolean => s === 'conflict')) {
    return 'conflict';
  }
  if (states.some((s: string): boolean =>
    s === 'retrying' || s === 'refused' || s === 'error' || s === 'unreachable' || s === 'failed')) {
    return 'error';
  }
  return 'connecting';
}

function findKnownOfficialRegion(
  knownRegions: ReadonlyArray<OfficialRegionRowLike> | undefined,
  id: string,
  origin: string,
): OfficialRegionRowLike | undefined {
  if (knownRegions === undefined || knownRegions.length === 0) {
    return undefined;
  }
  if (origin.length > 0) {
    for (let i = 0; i < knownRegions.length; i++) {
      const row = knownRegions[i];
      if (row.state !== 'own' && row.origin === origin) {
        return row;
      }
    }
  }
  if (id.length > 0) {
    for (let i = 0; i < knownRegions.length; i++) {
      const row = knownRegions[i];
      if (row.state !== 'own' && row.id === id) {
        return row;
      }
    }
  }
  return undefined;
}

/**
 * Parses a host's `remote.status` RPC response or `remote.changed` push payload.
 * Official relay regions are immediately sanitized so raw URLs, hostnames, or IPs never leak.
 */
export function parseRemoteStatus(
  raw: Object | null | undefined,
  currentDeviceId: string,
  language: string,
  fallbackMain: string,
  fallbackOfficial: string,
  knownRegions?: ReadonlyArray<OfficialRegionRowLike>,
): RemoteAccessStatusData | null {
  const obj = asObject(raw);
  if (obj === null) {
    return null;
  }
  const state = asString(obj['state']) || 'stopped';
  const hostName = asString(obj['hostName']);
  const systemName = asString(obj['systemName']);
  const service = asObject(obj['service']);
  const isDaemon = obj['service'] === true || (service !== null && asString(service['kind']) === 'daemon');

  const direct = asObject(obj['direct']);
  const directState = asString(direct?.['state']) || 'off';
  const directAddresses: string[] = [];
  if (direct !== null && Array.isArray(direct['addresses'])) {
    const rawAddresses = direct['addresses'] as JsonLikeValue[];
    for (let i = 0; i < rawAddresses.length; i++) {
      const rawEntry: JsonLikeValue = rawAddresses[i];
      if (typeof rawEntry === 'string') {
        const trimmed = rawEntry.trim();
        if (trimmed.length > 0) {
          directAddresses.push(trimmed);
        }
        continue;
      }
      const entry = asObject(rawEntry);
      const host = asString(entry?.['host']);
      const port: JsonLikeValue = entry?.['port'];
      if (host.length > 0) {
        directAddresses.push(typeof port === 'number' && Number.isFinite(port) ? `${host}:${port}` : host);
      }
    }
  }

  const onlineIds: string[] = [];
  if (Array.isArray(obj['online'])) {
    const list = obj['online'] as JsonLikeValue[];
    for (let i = 0; i < list.length; i++) {
      const id = asString(list[i]);
      if (id.length > 0 && !onlineIds.includes(id)) {
        onlineIds.push(id);
      }
    }
  }
  const onlineSet = new Set<string>(onlineIds);

  const devices: RemotePairedDevice[] = [];
  if (Array.isArray(obj['devices'])) {
    const list = obj['devices'] as JsonLikeValue[];
    for (let i = 0; i < list.length; i++) {
      const item = asObject(list[i]);
      if (item === null) {
        continue;
      }
      const id = asString(item['id']);
      if (id.length === 0) {
        continue;
      }
      const device: RemotePairedDevice = {
        id,
        name: asString(item['name']) || id,
        platform: asString(item['platform']),
        kind: asString(item['kind']),
        online: onlineSet.has(id) || item['online'] === true,
        isCurrent: currentDeviceId.length > 0 && id === currentDeviceId,
      };
      const addedAt: JsonLikeValue = item['addedAt'];
      if (typeof addedAt === 'number' && Number.isFinite(addedAt)) {
        device.addedAt = addedAt;
      }
      const lastSeenAt: JsonLikeValue = item['lastSeenAt'];
      if (typeof lastSeenAt === 'number' && Number.isFinite(lastSeenAt)) {
        device.lastSeenAt = lastSeenAt;
      }
      devices.push(device);
    }
  }

  const relayObj = asObject(obj['relay']);
  const rawRelayState = asString(relayObj?.['state']) || 'off';
  const rawAvailable: JsonLikeValue[] = relayObj !== null && Array.isArray(relayObj['available'])
    ? relayObj['available'] as JsonLikeValue[]
    : [];
  const rawRelays: JsonLikeValue[] = relayObj !== null && Array.isArray(relayObj['relays'])
    ? relayObj['relays'] as JsonLikeValue[]
    : [];
  const rawLegacyRegions: JsonLikeValue[] = relayObj !== null && Array.isArray(relayObj['regions'])
    ? relayObj['regions'] as JsonLikeValue[]
    : [];
  const regionList: JsonLikeValue[] = rawAvailable.length > 0
    ? rawAvailable
    : (rawRelays.length > 0 ? rawRelays : rawLegacyRegions);
  const officialRegions: RemoteOfficialRegionItem[] = [];
  for (let i = 0; i < regionList.length; i++) {
    const r = asObject(regionList[i]);
    if (r === null) {
      continue;
    }
    const id = asString(r['id']) || `region-${i + 1}`;
    const rawName = asString(r['name']);
    const rawUrl = asString(r['url']);
    const rawNamesObj = asObject(r['names']);
    const names: Record<string, string> = {};
    if (rawNamesObj !== null) {
      const keys = Object.keys(rawNamesObj);
      for (let k = 0; k < keys.length; k++) {
        const val: JsonLikeValue = rawNamesObj[keys[k]];
        if (typeof val === 'string' && val.trim().length > 0) {
          names[keys[k]] = val.trim();
        }
      }
    }
    const origin = normalizeRelayOrigin(rawUrl);
    let label = '';
    if (id === 'main' || origin === RELAY_URL) {
      label = fallbackMain;
    } else {
      label = safeOfficialRegionName(rawName, names, language, origin, fallbackMain, '');
      if (label.length === 0) {
        const known = findKnownOfficialRegion(knownRegions, id, origin);
        if (known !== undefined) {
          label = safeOfficialRegionName(known.name, known.names, language, known.origin, fallbackMain, '');
        }
      }
      if (label.length === 0) {
        label = fallbackOfficial;
      }
    }
    const connObj = asObject(r['connection']);
    const regionState = asString(connObj?.['state']) || asString(r['state']) || 'idle';
    officialRegions.push({
      id,
      label,
      state: regionState,
      rtt: asFiniteRtt(r['rtt']),
      active: regionState === 'connected' || regionState === 'ready' || regionState === 'active',
    });
  }

  let officialState = rawRelayState;
  if (rawRelayState === 'on') {
    const activeStates: string[] = [];
    if (rawRelays.length > 0) {
      for (let i = 0; i < rawRelays.length; i++) {
        const r = asObject(rawRelays[i]);
        if (r === null) {
          continue;
        }
        const connObj = asObject(r['connection']);
        const st = asString(connObj?.['state']) || asString(r['state']);
        if (st.length > 0) {
          activeStates.push(st);
        }
      }
    } else {
      for (let i = 0; i < officialRegions.length; i++) {
        if (officialRegions[i].state !== 'standby' && officialRegions[i].state !== 'idle') {
          activeStates.push(officialRegions[i].state);
        }
      }
    }
    officialState = summarizeOfficialRelayState(activeStates);
  }

  const ownObj = asObject(relayObj?.['own']) ?? asObject(obj['ownRelay']);
  const ownUrl = asString(ownObj?.['url']);
  const ownConn = asObject(ownObj?.['connection']);
  const ownConnState = asString(ownConn?.['state']);
  const ownRtt = asFiniteRtt(ownObj?.['rtt']);
  const ownState = ownConnState || asString(ownObj?.['state']) ||
    (ownUrl.length > 0 ? (ownRtt !== null ? 'connected' : 'connecting') : 'off');
  const ownKeyTail = asString(obj['ownRelayKeyEnd']) || asString(ownObj?.['keyEnd']);
  const ownRelay: RemoteOwnRelayStatus = {
    configured: ownUrl.length > 0 || ownState !== 'off' || ownObj?.['configured'] === true,
    enabled: ownObj?.['enabled'] === true || (ownState !== 'off' && ownUrl.length > 0),
    state: ownState,
    pinned: ownObj?.['pinned'] === true || (typeof ownObj?.['pin'] === 'string' && (ownObj['pin'] as string).length > 0),
    keyTail: ownKeyTail,
    rtt: ownRtt,
    label: ownUrl.length > 0 ? ownRelayDisplayLabel(ownUrl) : '',
  };
  const ownErr = asString(ownObj?.['error']) || asString(ownConn?.['error']);
  if (ownErr.length > 0) {
    ownRelay.error = ownErr;
  }

  let accountSignedIn = true;
  if (rawRelayState === 'signed_out') {
    accountSignedIn = false;
  } else if (obj['account'] === null) {
    accountSignedIn = false;
  } else if (typeof obj['account'] === 'string') {
    accountSignedIn = (obj['account'] as string).trim().length > 0;
  } else {
    const accountObj = asObject(obj['account']);
    if (accountObj !== null) {
      accountSignedIn = accountObj['signedIn'] !== false && asString(accountObj['status']) !== 'signedOut';
    }
  }

  return {
    state,
    hostName,
    systemName,
    isDaemon,
    directState,
    directAddresses,
    officialState,
    officialRegions,
    ownRelay,
    devices,
    onlineIds,
    accountSignedIn,
  };
}

/** Parses `settings.get` / `settings.changed` remote settings block. */
export function parseHostRemoteSettings(raw: Object | null | undefined): RemoteAccessSettingsData | null {
  const root = asObject(raw);
  if (root === null) {
    return null;
  }
  const remote = asObject(root['remote']) ?? root;
  if (typeof remote['enabled'] !== 'boolean' && typeof remote['relay'] !== 'boolean' &&
      typeof remote['name'] !== 'string' && typeof remote['ownRelayEnabled'] !== 'boolean' &&
      typeof remote['discoverable'] !== 'boolean') {
    return null;
  }
  const ownRelayObj = asObject(remote['ownRelay']);
  const ownUrl = asString(ownRelayObj?.['url']) || asString(remote['ownRelay']);
  const relayChoice = asString(remote['relayChoice']);
  const officialRelay = typeof remote['relay'] === 'boolean'
    ? remote['relay']
    : relayChoice !== 'own' && relayChoice !== 'off';
  const ownRelayConfigured = ownUrl.length > 0;
  const ownRelayEnabled = typeof remote['ownRelayEnabled'] === 'boolean'
    ? remote['ownRelayEnabled']
    : (relayChoice === 'own' || relayChoice === 'both') && ownRelayConfigured;

  return {
    enabled: remote['enabled'] !== false,
    name: asString(remote['name']),
    terminal: remote['terminal'] === true,
    discoverable: remote['discoverable'] !== false,
    officialRelay,
    ownRelayEnabled,
    ownRelayConfigured,
    direct: remote['direct'] !== false,
  };
}

/**
 * Evaluates the D3 offline-device warning when turning off either relay on a host:
 * - When both official and own relays are currently enabled and offline paired devices exist,
 *   turning off either relay warns that offline devices will not receive the update and may
 *   lose remote reachability until they reconnect or re-pair.
 * - When turning off the only remaining active relay while paired devices exist, warns that
 *   remote relay access will stop (LAN/VPN only).
 */
export function evaluateRelayDisableWarning(input: EvaluateRelayDisableInput): RelayDisableWarning {
  if (input.target === 'official' && !input.officialEnabled) {
    return { kind: 'none', offlineDevices: [], deviceCount: input.devices.length };
  }
  if (input.target === 'own' && !input.ownEnabled) {
    return { kind: 'none', offlineDevices: [], deviceCount: input.devices.length };
  }
  if (input.officialEnabled && input.ownEnabled) {
    const offlineDevices: RemotePairedDevice[] = [];
    for (let i = 0; i < input.devices.length; i++) {
      if (!input.devices[i].online) {
        offlineDevices.push(input.devices[i]);
      }
    }
    if (offlineDevices.length > 0) {
      return {
        kind: 'offline_dual_relay',
        target: input.target,
        offlineDevices,
        deviceCount: input.devices.length,
      };
    }
    return { kind: 'none', offlineDevices: [], deviceCount: input.devices.length };
  }
  if (input.devices.length > 0) {
    return {
      kind: 'no_relay_left',
      target: input.target,
      offlineDevices: [],
      deviceCount: input.devices.length,
    };
  }
  return { kind: 'none', offlineDevices: [], deviceCount: 0 };
}

/**
 * 判定远端主机的「可发现性（discoverable）」只读展示状态：
 * 仅当远程访问开启且任一中继开启（官方中继或已配置的自建中继）时可发现开关才生效，
 * 并按当前生效的中继组合返回 `'both' | 'official' | 'own' | 'off' | 'disabled'`。
 */
export function resolveHostDiscoverableStatus(
  remoteEnabled: boolean,
  discoverable: boolean,
  officialEnabled: boolean,
  ownConfigured: boolean,
  ownEnabled: boolean,
): HostDiscoverableStatus {
  const ownActive = ownConfigured && ownEnabled;
  const active = remoteEnabled && (officialEnabled || ownActive);
  if (!active) {
    return { active: false, enabled: discoverable, mode: 'disabled' };
  }
  if (!discoverable) {
    return { active: true, enabled: false, mode: 'off' };
  }
  if (officialEnabled && ownActive) {
    return { active: true, enabled: true, mode: 'both' };
  }
  if (ownActive) {
    return { active: true, enabled: true, mode: 'own' };
  }
  return { active: true, enabled: true, mode: 'official' };
}
