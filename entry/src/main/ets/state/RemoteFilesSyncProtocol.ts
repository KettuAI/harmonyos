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
  HostSyncOnlinePeer,
  InboxRecentItem,
  RawFileRead,
  UserForwardsStatus,
} from '../../../../../kettu_kit/src/main/ets/index';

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
  const bytesBase64 = str(o.bytes);
  return {
    name: str(o.name) || 'file',
    size: Math.max(0, Math.round(num(o.size, 0))),
    mimeType: str(o.mimeType) || 'application/octet-stream',
    offset: Math.max(0, Math.round(num(o.offset, 0))),
    length: Math.max(0, Math.round(num(o.length, 0))),
    bytesBase64,
    mtimeMs: optNum(o.mtimeMs),
  };
}

export function parseFileArchiveResult(raw: unknown): FileArchiveResult | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const bytesBase64 = str(o.bytes);
  if (bytesBase64.length === 0) return undefined;
  return {
    filename: str(o.filename) || 'archive.zip',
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
    separator: str(o.separator) || '/',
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
  if (path.length === 0) return undefined;
  return {
    path,
    size: Math.max(0, Math.round(num(o.size, 0))),
    version: optStr(o.version),
  };
}

export function parseUserForwardsStatus(raw: unknown): UserForwardsStatus {
  const o = obj(raw) ?? {};
  const active: ActiveUserForwardTunnel[] = [];
  if (Array.isArray(o.active)) {
    for (let i = 0; i < o.active.length; i++) {
      const t = obj(o.active[i]);
      if (t === undefined) continue;
      const tunnelId = str(t.tunnelId);
      if (tunnelId.length === 0) continue;
      active.push({
        tunnelId,
        peerId: str(t.peerId),
        deviceName: str(t.deviceName),
        targetHost: str(t.targetHost) || '127.0.0.1',
        targetPort: Math.max(0, Math.round(num(t.targetPort, 0))),
        openedAt: num(t.openedAt, 0),
        bytesIn: Math.max(0, Math.round(num(t.bytesIn, 0))),
        bytesOut: Math.max(0, Math.round(num(t.bytesOut, 0))),
      });
    }
  }
  return {
    allowUserForwards: bool(o.allowUserForwards, true),
    allowLanForwards: bool(o.allowLanForwards, false),
    active,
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
    out.push({
      port,
      host: str(p.host) || '127.0.0.1',
      label: optStr(p.label),
    });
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
        name: str(r.name),
        path: str(r.path),
        size: Math.max(0, Math.round(num(r.size, 0))),
        fromDevice: str(r.fromDevice),
        receivedAt: num(r.receivedAt, 0),
      });
    }
  }
  return {
    dir: str(o.dir),
    requireConfirm: bool(o.requireConfirm, false),
    recent,
  };
}

export function parseHostConfigSyncState(raw: unknown): HostConfigSyncState {
  const o = obj(raw) ?? {};
  const backends: HostSyncBackendOption[] = [];
  if (Array.isArray(o.backends)) {
    for (let i = 0; i < o.backends.length; i++) {
      const b = obj(o.backends[i]);
      if (b === undefined) continue;
      const id = str(b.id);
      if (id.length === 0) continue;
      backends.push({
        id,
        label: str(b.label) || id,
        kind: str(b.kind),
        available: bool(b.available, true),
        detail: optStr(b.detail),
      });
    }
  }
  const onlinePeers: HostSyncOnlinePeer[] = [];
  if (Array.isArray(o.onlinePeers)) {
    for (let i = 0; i < o.onlinePeers.length; i++) {
      const p = obj(o.onlinePeers[i]);
      if (p === undefined) continue;
      const deviceId = str(p.deviceId);
      if (deviceId.length === 0) continue;
      onlinePeers.push({
        deviceId,
        name: str(p.name) || deviceId,
        platform: str(p.platform),
      });
    }
  }
  return {
    status: str(o.status) || 'disabled',
    enabled: bool(o.enabled, false),
    hasKey: bool(o.hasKey, false),
    keyFingerprint: optStr(o.keyFingerprint),
    backend: str(o.backend) || 'cloud',
    domains: strArray(o.domains),
    lastSyncedAt: optNum(o.lastSyncedAt),
    pendingChanges: Math.max(0, Math.round(num(o.pendingChanges, 0))),
    usedBytes: Math.max(0, Math.round(num(o.usedBytes, 0))),
    quotaBytes: optNum(o.quotaBytes),
    autoTrustPairedKeyHandoff: bool(o.autoTrustPairedKeyHandoff, true),
    requireExecutableGate: bool(o.requireExecutableGate, false),
    error: optStr(o.error),
    backends,
    onlinePeers,
  };
}
