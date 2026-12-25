// Wire protocol parsers & parameter builders for remote file downloads (`file.read`, `file.archive`),
// host-wide filesystem (`fs.*`), port tunnels (`forwards.*`), file inbox (`inbox.status`),
// and remote E2EE Cloud Sync management (`sync.*`).

import type {
  ActiveUserForwardTunnel,
  DiscoveredLoopbackPort,
  FileArchiveResult,
  HostConfigSyncState,
  HostFsEntry,
  HostFsListDirResult,
  HostFsRoot,
  HostFsRootsResult,
  HostFsWriteResult,
  HostInboxStatus,
  HostSyncBackendOption,
  HostSyncConflict,
  HostSyncDomainInfo,
  HostSyncKeyHandoffRequest,
  HostSyncOnlinePeer,
  HostSyncPendingApproval,
  InboxRecentItem,
  RawFileRead,
  UserForwardsStatus,
  UserForwardVia,
} from '../../../../../kettu_kit/src/main/ets/index';

export type SyncRpcCaller = (method: string, params: Object | null) => Promise<Object | null>;

type WireObject = Record<string, unknown>;

function obj(v: unknown): WireObject | undefined {
  return typeof v === 'object' && v !== null && !Array.isArray(v) ? (v as WireObject) : undefined;
}

function str(v: unknown, fallback: string = ''): string {
  return typeof v === 'string' ? v : fallback;
}

function optStr(v: unknown): string | undefined {
  return typeof v === 'string' && v.length > 0 ? v : undefined;
}

function num(v: unknown, fallback: number = 0): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : fallback;
}

function optNum(v: unknown): number | undefined {
  return typeof v === 'number' && Number.isFinite(v) ? v : undefined;
}

function bool(v: unknown, fallback: boolean = false): boolean {
  return typeof v === 'boolean' ? v : fallback;
}

function strArray(v: unknown): string[] {
  if (!Array.isArray(v)) return [];
  const out: string[] = [];
  for (let i = 0; i < v.length; i++) {
    if (typeof v[i] === 'string') out.push(v[i] as string);
  }
  return out;
}

export function parseRawFileRead(raw: unknown): RawFileRead | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  if (typeof o.kind === 'string' && o.kind !== 'granted') return undefined;
  if (typeof o.bytes !== 'string') return undefined;
  return {
    name: str(o.name) || 'file',
    size: Math.max(0, Math.round(num(o.size, 0))),
    mimeType: str(o.mimeType) || 'application/octet-stream',
    offset: Math.max(0, Math.round(num(o.offset, 0))),
    length: Math.max(0, Math.round(num(o.length, 0))),
    bytesBase64: o.bytes,
    mtimeMs: optNum(o.mtimeMs),
  };
}

export function parseFileArchiveResult(raw: unknown): FileArchiveResult | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  if (typeof o.kind === 'string' && o.kind !== 'granted') return undefined;
  const bytesBase64 = str(o.bytes);
  if (bytesBase64.length === 0) return undefined;
  return {
    filename: str(o.archiveName) || str(o.filename) || 'archive.zip',
    bytesBase64,
  };
}

export function parseHostFsRoots(raw: unknown): HostFsRootsResult {
  const o = obj(raw) ?? {};
  const roots: HostFsRoot[] = [];
  if (Array.isArray(o.roots)) {
    for (let i = 0; i < o.roots.length; i++) {
      const r = obj(o.roots[i]);
      if (r === undefined) continue;
      const path = str(r.path);
      if (path.length === 0) continue;
      roots.push({
        id: str(r.id) || path,
        label: str(r.label) || path,
        path,
        kind: str(r.kind) || 'folder',
      });
    }
  }
  return {
    roots,
    platform: str(o.platform),
    separator: str(o.sep) || str(o.separator) || '/',
  };
}

export function parseHostFsListDir(raw: unknown): HostFsListDirResult {
  const o = obj(raw) ?? {};
  const entries: HostFsEntry[] = [];
  if (Array.isArray(o.entries)) {
    for (let i = 0; i < o.entries.length; i++) {
      const e = obj(o.entries[i]);
      if (e === undefined) continue;
      const path = str(e.path);
      if (path.length === 0) continue;
      entries.push({
        name: str(e.name) || path,
        path,
        kind: str(e.kind) || 'file',
        size: Math.max(0, Math.round(num(e.size, 0))),
        mtimeMs: num(e.mtimeMs, 0),
        hidden: bool(e.hidden, false),
      });
    }
  }
  return {
    path: str(o.path),
    parent: optStr(o.parent),
    entries,
    truncated: bool(o.truncated, false),
  };
}

export function parseHostFsWrite(raw: unknown): HostFsWriteResult | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const path = str(o.path);
  const version = optStr(o.version);
  if (path.length === 0 && version === undefined) return undefined;
  return {
    path,
    size: Math.max(0, Math.round(num(o.size, 0))),
    version,
  };
}

export function parseUserForwardsStatus(raw: unknown): UserForwardsStatus {
  const o = obj(raw) ?? {};
  const activeTunnels: ActiveUserForwardTunnel[] = [];
  if (Array.isArray(o.activeTunnels)) {
    for (let i = 0; i < o.activeTunnels.length; i++) {
      const t = obj(o.activeTunnels[i]);
      if (t === undefined) continue;
      const id = str(t.id);
      if (id.length === 0) continue;
      const rawVia = optStr(t.via);
      const via: UserForwardVia | undefined =
        rawVia === 'direct' || rawVia === 'relay' ? rawVia : undefined;
      const tunnel: ActiveUserForwardTunnel = {
        id,
        deviceId: str(t.deviceId),
        deviceName: str(t.deviceName),
        host: str(t.host) || '127.0.0.1',
        port: Math.max(0, Math.round(num(t.port, 0))),
        openedAt: num(t.openedAt, 0),
      };
      if (via !== undefined) tunnel.via = via;
      if (t.relayLabel === null) {
        tunnel.relayLabel = null;
      } else {
        const relayLabel = optStr(t.relayLabel);
        if (relayLabel !== undefined) tunnel.relayLabel = relayLabel;
      }
      activeTunnels.push(tunnel);
    }
  }
  return {
    enabled: bool(o.enabled, false),
    activeTunnels,
  };
}

export function parseDiscoveredPorts(raw: unknown): DiscoveredLoopbackPort[] {
  const arr = Array.isArray(raw) ? raw : obj(raw)?.ports;
  if (!Array.isArray(arr)) return [];
  const out: DiscoveredLoopbackPort[] = [];
  for (let i = 0; i < arr.length; i++) {
    const p = obj(arr[i]);
    if (p === undefined) continue;
    const port = Math.round(num(p.port, 0));
    if (port <= 0) continue;
    const entry: DiscoveredLoopbackPort = {
      host: str(p.host) || '127.0.0.1',
      port,
    };
    const processName = optStr(p.process);
    if (processName !== undefined) entry.process = processName;
    out.push(entry);
  }
  return out;
}

export function parseHostInboxStatus(raw: unknown): HostInboxStatus {
  const o = obj(raw) ?? {};
  const recent: InboxRecentItem[] = [];
  if (Array.isArray(o.recent)) {
    for (let i = 0; i < o.recent.length; i++) {
      const r = obj(o.recent[i]);
      if (r === undefined) continue;
      recent.push({
        transferId: str(r.transferId),
        filename: str(r.filename),
        savedPath: str(r.savedPath),
        sizeBytes: Math.max(0, Math.round(num(r.sizeBytes, 0))),
        deviceId: str(r.deviceId),
        deviceName: str(r.deviceName),
        receivedAt: num(r.receivedAt, 0),
        sha256Verified: bool(r.sha256Verified, false),
      });
    }
  }
  const freeRaw = optNum(o.freeBytes);
  const freeBytes: number | null = o.freeBytes === null || freeRaw === undefined
    ? null
    : Math.max(0, Math.round(freeRaw));
  const status: HostInboxStatus = {
    resolvedDir: str(o.resolvedDir),
    defaultDir: str(o.defaultDir),
    isCustomDir: bool(o.isCustomDir, false),
    freeBytes,
    requireConfirm: bool(o.requireConfirm, false),
    minFreeBytes: Math.max(0, Math.round(num(o.minFreeBytes, 0))),
    activeTransfers: Math.max(0, Math.round(num(o.activeTransfers, 0))),
    recent,
  };
  if (typeof o.canAsk === 'boolean') status.canAsk = o.canAsk;
  return status;
}

function parseSyncDomainsList(raw: unknown, core: boolean): HostSyncDomainInfo[] {
  const out: HostSyncDomainInfo[] = [];
  // The computer says which are on by name.
  const byName = obj(raw);
  if (byName !== undefined) {
    const keys = Object.keys(byName);
    for (let i = 0; i < keys.length; i++) out.push({ key: keys[i], enabled: byName[keys[i]] === true, core });
    return out;
  }
  if (!Array.isArray(raw)) return out;
  for (let i = 0; i < raw.length; i++) {
    const item = raw[i];
    if (typeof item === 'string' && item.length > 0) {
      out.push({ key: item, enabled: true, core });
      continue;
    }
    const d = obj(item);
    if (d === undefined) continue;
    const key = str(d.key) || str(d.id) || str(d.domain);
    if (key.length === 0) continue;
    out.push({
      key,
      enabled: bool(d.enabled, true),
      core,
      count: optNum(d.count) ?? optNum(d.objectCount),
      bytes: optNum(d.bytes) ?? optNum(d.sizeBytes),
      lastSyncedAt: optNum(d.lastSyncedAt) ?? optNum(d.lastSyncAt),
    });
  }
  return out;
}

function parseSyncPendingApprovals(raw: unknown): HostSyncPendingApproval[] {
  if (!Array.isArray(raw)) return [];
  const out: HostSyncPendingApproval[] = [];
  for (let i = 0; i < raw.length; i++) {
    const item = obj(raw[i]);
    if (item === undefined) continue;
    const status = str(item.status);
    if (status === 'approved' || status === 'rejected') continue;
    const id = str(item.id) || `gate-${i}`;
    const name = str(item.itemId) || id;
    out.push({
      id,
      domain: str(item.domain) || 'mcp',
      kind: str(item.kind) || 'command',
      name,
      summary: optStr(item.summary) ?? optStr(item.description),
      command: optStr(item.command) ?? optStr(item.binary),
      args: Array.isArray(item.args) ? strArray(item.args) : undefined,
      sourceDevice: optStr(item.sourceDevice) ?? optStr(item.deviceName),
      updatedAt: optNum(item.updatedAt) ?? optNum(item.createdAt),
    });
  }
  return out;
}

function parseSyncConflicts(raw: unknown): HostSyncConflict[] {
  if (!Array.isArray(raw)) return [];
  const out: HostSyncConflict[] = [];
  for (let i = 0; i < raw.length; i++) {
    const item = obj(raw[i]);
    if (item === undefined) continue;
    const id = str(item.id) || `conflict-${i}`;
    out.push({ id, domain: str(item.domain), title: str(item.title) || id });
  }
  return out;
}

function parseSyncHandoff(raw: unknown): HostSyncKeyHandoffRequest | undefined {
  const h = obj(raw);
  if (h === undefined) return undefined;
  const id = str(h.requestId);
  if (id.length === 0) return undefined;
  return {
    id,
    incoming: str(h.direction) === 'incoming',
    deviceName: str(h.peerDeviceName),
    sasCode: str(h.sasCode),
    status: str(h.status),
    error: optStr(h.error),
  };
}

export function parseHostConfigSyncState(raw: unknown): HostConfigSyncState {
  const o = obj(raw) ?? {};
  const backends: HostSyncBackendOption[] = [];
  const rawBackends = Array.isArray(o.backends)
    ? o.backends
    : Array.isArray(o.availableBackends)
      ? o.availableBackends
      : [];
  for (let i = 0; i < rawBackends.length; i++) {
    const b = obj(rawBackends[i]);
    if (b === undefined) continue;
    const id = str(b.id);
    if (id.length === 0) continue;
    backends.push({
      id,
      label: str(b.name) || str(b.label) || id,
      kind: str(b.kind),
      available: typeof b.disabled === 'boolean' ? !b.disabled : bool(b.available, true),
      detail: optStr(b.detail) ?? optStr(b.description),
    });
  }
  const onlinePeers: HostSyncOnlinePeer[] = [];
  if (Array.isArray(o.onlinePeers)) {
    for (let i = 0; i < o.onlinePeers.length; i++) {
      const p = obj(o.onlinePeers[i]);
      if (p === undefined) continue;
      const deviceId = str(p.hostId) || str(p.deviceId);
      if (deviceId.length === 0) continue;
      onlinePeers.push({
        deviceId,
        name: str(p.name) || deviceId,
        platform: str(p.platform),
      });
    }
  }
  const coreDomains = parseSyncDomainsList(o.coreDomains, true);
  const optionalDomains = parseSyncDomainsList(o.optionalDomains, false);
  let domains = strArray(o.domains);
  if (domains.length === 0 && (coreDomains.length > 0 || optionalDomains.length > 0)) {
    const derived: string[] = [];
    for (let i = 0; i < coreDomains.length; i++) {
      if (coreDomains[i].enabled) derived.push(coreDomains[i].key);
    }
    for (let i = 0; i < optionalDomains.length; i++) {
      if (optionalDomains[i].enabled) derived.push(optionalDomains[i].key);
    }
    domains = derived;
  }
  const hasKey = typeof o.hasKey === 'boolean'
    ? o.hasKey
    : bool(o.keyInitialized, false);
  const backend = str(o.backend) || str(o.backendId) || 'cloud';
  const lastSyncedAt = optNum(o.lastSyncedAt) ?? optNum(o.lastSyncAt);
  const pendingApprovals = parseSyncPendingApprovals(
    o.pendingApprovals ?? o.pendingGateItems ?? o.gateItems,
  );
  const conflicts = parseSyncConflicts(o.conflicts);
  const handoff = parseSyncHandoff(o.handoff);
  const syncedDomainCount = optNum(o.syncedDomainCount) ?? (domains.length > 0 ? domains.length : undefined);

  return {
    status: str(o.status) || 'disabled',
    enabled: bool(o.enabled, false),
    hasKey,
    keyInitialized: hasKey,
    keyFingerprint: optStr(o.keyFingerprint) ?? optStr(o.fingerprint),
    backend,
    domains,
    lastSyncedAt,
    pendingChanges: Math.max(0, Math.round(num(o.pendingChanges, 0))),
    usedBytes: Math.max(0, Math.round(num(o.usedBytes, num(o.storageBytes, 0)))),
    quotaBytes: optNum(o.quotaBytes) ?? optNum(o.storageLimitBytes),
    autoTrustPairedKeyHandoff: bool(o.autoTrustPairedKeyHandoff, true),
    requireExecutableGate: bool(o.requireExecutableGate, false),
    error: optStr(o.error),
    backends,
    onlinePeers,
    vaultGeneration: optNum(o.vaultGeneration),
    objectCount: optNum(o.objectCount),
    syncedDomainCount,
    relayPushEnabled: typeof o.relayPushEnabled === 'boolean' ? o.relayPushEnabled : undefined,
    plan: optStr(o.plan),
    cloudOff: typeof o.cloudOff === 'boolean' ? o.cloudOff : undefined,
    coreDomains: coreDomains.length > 0 ? coreDomains : undefined,
    optionalDomains: optionalDomains.length > 0 ? optionalDomains : undefined,
    pendingApprovals: pendingApprovals.length > 0 ? pendingApprovals : undefined,
    conflicts: conflicts.length > 0 ? conflicts : undefined,
    handoff,
  };
}

export async function fetchCloudSyncStatus(rpc: SyncRpcCaller): Promise<HostConfigSyncState> {
  const res = await rpc('sync.status', null);
  return parseHostConfigSyncState(res);
}

export async function triggerCloudSyncNow(rpc: SyncRpcCaller): Promise<HostConfigSyncState> {
  const res = await rpc('sync.now', null);
  return parseHostConfigSyncState(res);
}

export async function setCloudSyncEnabled(rpc: SyncRpcCaller, enabled: boolean): Promise<HostConfigSyncState> {
  const params: WireObject = { enabled };
  const res = await rpc('sync.setEnabled', params as Object);
  return parseHostConfigSyncState(res);
}

export async function setCloudSyncDomain(
  rpc: SyncRpcCaller,
  domain: string,
  enabled: boolean,
): Promise<HostConfigSyncState> {
  const params: WireObject = { domain, enabled };
  const res = await rpc('sync.setDomain', params as Object);
  return parseHostConfigSyncState(res);
}

export async function setCloudSyncAutoTrust(rpc: SyncRpcCaller, enabled: boolean): Promise<HostConfigSyncState> {
  const params: WireObject = { enabled };
  const res = await rpc('sync.setAutoTrustHandoff', params as Object);
  return parseHostConfigSyncState(res);
}

export async function setCloudSyncBackend(rpc: SyncRpcCaller, backendId: string): Promise<HostConfigSyncState> {
  const params: WireObject = { backendId };
  const res = await rpc('sync.setBackend', params as Object);
  return parseHostConfigSyncState(res);
}

export async function requestCloudSyncHandoff(
  rpc: SyncRpcCaller,
  targetHostId?: string,
): Promise<HostConfigSyncState> {
  const params: WireObject = {};
  if (targetHostId !== undefined && targetHostId.length > 0) {
    params.targetHostId = targetHostId;
  }
  const res = await rpc('sync.handoff', params as Object);
  return parseHostConfigSyncState(res);
}

export function isSyncRpcRestrictedError(message: string): boolean {
  const lower = message.toLowerCase();
  return lower.includes('unknown method')
    || lower.includes('not supported')
    || lower.includes('local only')
    || lower.includes('forbidden')
    || lower.includes('method_not_found');
}
