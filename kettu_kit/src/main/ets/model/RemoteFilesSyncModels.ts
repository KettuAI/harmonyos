// Pure ArkTS-strict models for remote file transfer (`file.read`, `file.archive`),
// host-wide file browsing (`fs.*`), port tunnels (`forwards.*`), file inbox (`inbox.status`),
// and remote E2EE Cloud Sync management (`sync.*`).

export interface RemoteInboxSettings {
  dir?: string;
  requireConfirm: boolean;
}

export interface ActiveUserForwardTunnel {
  tunnelId: string;
  peerId: string;
  deviceName: string;
  targetHost: string;
  targetPort: number;
  openedAt: number;
  bytesIn: number;
  bytesOut: number;
}

export interface DiscoveredLoopbackPort {
  port: number;
  host: string;
  label?: string;
}

export interface UserForwardsStatus {
  allowUserForwards: boolean;
  allowLanForwards: boolean;
  active: ActiveUserForwardTunnel[];
}

export interface InboxRecentItem {
  name: string;
  path: string;
  size: number;
  fromDevice: string;
  receivedAt: number;
}

export interface HostInboxStatus {
  dir: string;
  requireConfirm: boolean;
  recent: InboxRecentItem[];
}

export interface HostSyncBackendOption {
  id: string;
  label: string;
  kind: string;
  available: boolean;
  detail?: string;
}

export interface HostSyncOnlinePeer {
  deviceId: string;
  name: string;
  platform: string;
}

export interface HostConfigSyncState {
  status: string;
  enabled: boolean;
  hasKey: boolean;
  keyFingerprint?: string;
  backend: string;
  domains: string[];
  lastSyncedAt?: number;
  pendingChanges: number;
  usedBytes: number;
  quotaBytes?: number;
  autoTrustPairedKeyHandoff: boolean;
  requireExecutableGate: boolean;
  error?: string;
  backends: HostSyncBackendOption[];
  onlinePeers: HostSyncOnlinePeer[];
}

export interface RawFileRead {
  name: string;
  size: number;
  mimeType: string;
  offset: number;
  length: number;
  bytesBase64: string;
  mtimeMs?: number;
}

export interface FileArchiveResult {
  filename: string;
  bytesBase64: string;
}

export interface HostFsRoot {
  id: string;
  label: string;
  path: string;
  kind: string;
}

export interface HostFsRootsResult {
  roots: HostFsRoot[];
  platform: string;
  separator: string;
}

export interface HostFsEntry {
  name: string;
  path: string;
  kind: string;
  size: number;
  mtimeMs: number;
  hidden: boolean;
}

export interface HostFsListDirResult {
  path: string;
  parent?: string;
  entries: HostFsEntry[];
  truncated: boolean;
}

export interface HostFsWriteResult {
  path: string;
  size: number;
  version?: string;
}

const DOCUMENT_EXTENSIONS: string[] = [
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'rtf', 'pages', 'numbers', 'key', 'epub',
];

export function isDocumentFilePath(path: string): boolean {
  const normalized = path.replace(/\\/g, '/');
  const slash = normalized.lastIndexOf('/');
  const name = slash >= 0 ? normalized.substring(slash + 1) : normalized;
  const dot = name.lastIndexOf('.');
  if (dot <= 0 || dot === name.length - 1) return false;
  const ext = name.substring(dot + 1).toLowerCase();
  return DOCUMENT_EXTENSIONS.includes(ext);
}
