// Wire protocol parsers, encoders & RPC wrappers for Managed SSH Vault
// (`sshVault.*` & `ssh.*`), aligned 1:1 with desktop host-admin & iOS PR #222.

import type {
  SshAccessLease,
  SshAccessLevel,
  SshAgentProvider,
  SshAuditQuery,
  SshAuditRecord,
  SshAuthType,
  SshCredentialMeta,
  SshCredentialUpsertInput,
  SshHostKey,
  SshPortForward,
  SshProbeResult,
  SshProbeStatus,
  SshServerTier,
  SshServerUpsertInput,
  SshTrustHostKeyEntry,
  SshVaultFullSnapshot,
  SshVaultServer,
} from '../../../../../kettu_kit/src/main/ets/index';

export type SshVaultRpcCaller = (method: string, params: Object | null) => Promise<Object | null>;

type WireObject = Record<string, unknown>;

function obj(v: unknown): WireObject | undefined {
  return typeof v === 'object' && v !== null && !Array.isArray(v) ? (v as WireObject) : undefined;
}

function str(v: unknown, fallback: string = ''): string {
  return typeof v === 'string' ? v : fallback;
}

function optStr(v: unknown): string | undefined {
  return typeof v === 'string' && v.trim().length > 0 ? v.trim() : undefined;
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
    if (typeof v[i] === 'string' && (v[i] as string).length > 0) {
      out.push(v[i] as string);
    }
  }
  return out;
}

function parseTier(v: unknown): SshServerTier {
  return str(v).toLowerCase() === 'production' ? 'production' : 'standard';
}

function parseAuthType(v: unknown): SshAuthType {
  const s = str(v);
  if (s === 'managed_password' || s === 'key_file' || s === 'ssh_agent') return s;
  return 'managed_key';
}

function parseAgentProvider(v: unknown): SshAgentProvider | undefined {
  const s = str(v);
  return s === 'system' || s === '1password' || s === 'custom' ? s : undefined;
}

function parseHostKey(raw: unknown): SshHostKey | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const fingerprint = str(o.fingerprint);
  if (fingerprint.length === 0) return undefined;
  return { algorithm: str(o.algorithm), fingerprint, verifiedAt: num(o.verifiedAt, 0) };
}

export function parseSshVaultServer(raw: unknown): SshVaultServer | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = str(o.id);
  if (id.length === 0) return undefined;
  const host = str(o.host);
  const signsInBySshConfig = str(o.signIn) === 'ssh_config';
  return {
    id,
    alias: str(o.alias) || host || id,
    name: optStr(o.name),
    host,
    port: Math.max(1, Math.round(num(o.port, 22))),
    username: str(o.username),
    tier: parseTier(o.tier),
    fromSshConfig: signsInBySshConfig || str(o.source) === 'ssh_config',
    signsInBySshConfig,
    credentialId: optStr(o.credentialId),
    jumpServerId: optStr(o.jumpServerId),
    groups: strArray(o.groups),
    note: str(o.note),
    hostKey: parseHostKey(o.hostKey),
    updatedAt: num(o.updatedAt, 0),
    deletedAt: optNum(o.deletedAt),
  };
}

export function parseSshCredentialMeta(raw: unknown): SshCredentialMeta | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = str(o.id);
  if (id.length === 0) return undefined;
  return {
    id,
    name: str(o.name) || id,
    authType: parseAuthType(o.authType),
    keyAlgorithm: optStr(o.keyAlgorithm),
    keyFingerprint: optStr(o.keyFingerprint),
    hasPassphrase: bool(o.hasPassphrase, false),
    keyFilePath: optStr(o.keyFilePath),
    agentProvider: parseAgentProvider(o.agentProvider),
    agentSocketPath: optStr(o.agentSocketPath),
    agentPublicKey: optStr(o.agentPublicKey),
    updatedAt: num(o.updatedAt, 0),
    deletedAt: optNum(o.deletedAt),
  };
}

export function parseSshVaultSnapshot(raw: unknown): SshVaultFullSnapshot {
  const o = obj(raw);
  if (o === undefined) throw new Error('Invalid SSH servers response');
  const servers: SshVaultServer[] = [];
  const mismatchServerIds: string[] = [];
  if (Array.isArray(o.servers)) {
    for (let i = 0; i < o.servers.length; i++) {
      const s = parseSshVaultServer(o.servers[i]);
      if (s === undefined) continue;
      servers.push(s);
      const check = obj((o.servers[i] as WireObject).lastCheck);
      if (s.deletedAt === undefined && str(check?.status) === 'host_key_changed') mismatchServerIds.push(s.id);
    }
  }
  const credentials: SshCredentialMeta[] = [];
  if (Array.isArray(o.credentials)) {
    for (let i = 0; i < o.credentials.length; i++) {
      const c = parseSshCredentialMeta(o.credentials[i]);
      if (c !== undefined) credentials.push(c);
    }
  }
  return { enabled: bool(o.enabled, false), servers, credentials, mismatchServerIds };
}

function parseProbeStatus(v: unknown): SshProbeStatus {
  const s = str(v);
  if (s === 'verified') return 'matched';
  if (s === 'new_fingerprint') return 'unverified';
  if (s === 'mismatch' || s === 'auth_failed' || s === 'git_only' || s === 'unreachable') return s;
  return 'error';
}

export function parseSshProbeResults(raw: unknown): SshProbeResult[] {
  const arr = raw;
  if (!Array.isArray(arr)) return [];
  const out: SshProbeResult[] = [];
  for (let i = 0; i < arr.length; i++) {
    const o = obj(arr[i]);
    if (o === undefined) continue;
    const serverId = str(o.serverId);
    if (serverId.length === 0) continue;
    out.push({
      serverId,
      alias: str(o.alias) || serverId,
      status: parseProbeStatus(o.status),
      expectedAlgorithm: optStr(o.expectedAlgorithm),
      expectedFingerprint: optStr(o.expectedFingerprint),
      receivedAlgorithm: optStr(o.algorithm),
      receivedFingerprint: optStr(o.fingerprint),
      publicKeyBase64: optStr(o.publicKeyBase64),
      hostPattern: optStr(o.hostPattern),
      latencyMs: optNum(o.latencyMs),
      error: optStr(o.error),
    });
  }
  return out;
}

export function parseSshAuditRecords(raw: unknown): SshAuditRecord[] {
  if (!Array.isArray(raw)) return [];
  const out: SshAuditRecord[] = [];
  for (let i = 0; i < raw.length; i++) {
    const o = obj(raw[i]);
    if (o === undefined) continue;
    out.push({
      id: str(o.id) || `audit-${i}`,
      timestamp: num(o.timestamp, 0),
      action: str(o.action),
      servers: strArray(o.servers),
      sessionId: optStr(o.sessionId),
      agentName: optStr(o.agentName),
      command: optStr(o.command),
      path: optStr(o.path),
      summary: str(o.summary),
      ok: bool(o.ok, true),
    });
  }
  return out;
}

export function parseSshPortForwards(raw: unknown): SshPortForward[] {
  const arr = Array.isArray(raw) ? raw : obj(raw)?.forwards;
  if (!Array.isArray(arr)) return [];
  const out: SshPortForward[] = [];
  for (let i = 0; i < arr.length; i++) {
    const o = obj(arr[i]);
    if (o === undefined) continue;
    const id = str(o.id);
    if (id.length === 0) continue;
    out.push({
      id,
      serverId: str(o.serverId),
      serverAlias: str(o.serverAlias) || str(o.alias) || str(o.serverId),
      localHost: str(o.localHost) || '127.0.0.1',
      localPort: Math.max(0, Math.round(num(o.localPort, 0))),
      remoteHost: str(o.remoteHost) || '127.0.0.1',
      remotePort: Math.max(0, Math.round(num(o.remotePort, 0))),
      sessionId: optStr(o.sessionId),
    });
  }
  return out;
}

export function parseSshLeases(raw: unknown): SshAccessLease[] {
  const arr = Array.isArray(raw) ? raw : obj(raw)?.leases;
  if (!Array.isArray(arr)) return [];
  const out: SshAccessLease[] = [];
  for (let i = 0; i < arr.length; i++) {
    const o = obj(arr[i]);
    if (o === undefined) continue;
    const id = str(o.id);
    if (id.length === 0) continue;
    const level: SshAccessLevel = str(o.level) === 'exec' ? 'exec' : 'read';
    out.push({
      id,
      sessionId: str(o.sessionId),
      agentName: str(o.agentName),
      serverIds: strArray(o.serverIds),
      serverAliases: strArray(o.serverAliases),
      groupLabel: optStr(o.groupLabel),
      tier: parseTier(o.tier),
      level,
      createdAt: num(o.createdAt, 0),
      expiresAt: o.expiresAt === null ? null : optNum(o.expiresAt) ?? null,
      approvedByDevice: str(o.approvedByDevice),
    });
  }
  return out;
}

export function encodeSshServerUpsertInput(input: SshServerUpsertInput): WireObject {
  const name = input.name.trim();
  const credentialId = input.signsInBySshConfig ? '' : input.credentialId;
  const out: WireObject = {
    name: name.length > 0 ? name : null,
    host: input.host.trim(),
    port: input.port,
    username: input.username.trim(),
    tier: input.tier,
    groups: input.groups,
    note: input.note,
    signIn: input.signsInBySshConfig ? 'ssh_config' : 'credential',
    credentialId: credentialId.length > 0 ? credentialId : null,
  };
  if (input.id !== undefined) out.id = input.id;
  return out;
}

export function encodeSshCredentialUpsertInput(input: SshCredentialUpsertInput): WireObject {
  const out: WireObject = { name: input.name.trim(), authType: input.authType };
  if (input.id !== undefined) out.id = input.id;
  const put = (key: string, value: string | undefined): void => {
    if (value !== undefined && value.length > 0) out[key] = value;
  };
  if (input.authType === 'managed_key') {
    put('privateKey', input.privateKey);
    put('passphrase', input.passphrase);
  } else if (input.authType === 'managed_password') {
    put('password', input.password);
  } else if (input.authType === 'key_file') {
    put('keyFilePath', input.keyFilePath?.trim());
    put('passphrase', input.passphrase);
  } else {
    put('agentProvider', input.agentProvider);
    put('agentSocketPath', input.agentSocketPath?.trim());
    put('agentPublicKey', input.agentPublicKey);
  }
  return out;
}

export async function fetchSshVault(rpc: SshVaultRpcCaller): Promise<SshVaultFullSnapshot> {
  return parseSshVaultSnapshot(await rpc('sshVault.get', null));
}

export async function setSshVaultEnabled(rpc: SshVaultRpcCaller, enabled: boolean): Promise<SshVaultFullSnapshot> {
  const params: WireObject = { enabled };
  return parseSshVaultSnapshot(await rpc('sshVault.setEnabled', params as Object));
}

/** Saves a server. The computer answers with that server alone, so the list has to be read again. */
export async function upsertSshServer(
  rpc: SshVaultRpcCaller,
  input: SshServerUpsertInput,
): Promise<void> {
  const params: WireObject = { input: encodeSshServerUpsertInput(input) };
  await rpc('sshVault.upsertServer', params as Object);
}

export async function deleteSshServers(
  rpc: SshVaultRpcCaller,
  ids: string[],
): Promise<SshVaultFullSnapshot> {
  const params: WireObject = { ids };
  return parseSshVaultSnapshot(await rpc('sshVault.deleteServers', params as Object));
}

export async function trustSshHostKeys(
  rpc: SshVaultRpcCaller,
  entries: SshTrustHostKeyEntry[],
): Promise<SshVaultFullSnapshot> {
  const encoded: WireObject[] = [];
  for (let i = 0; i < entries.length; i++) {
    const e = entries[i];
    const item: WireObject = {
      serverId: e.serverId,
      algorithm: e.algorithm,
      fingerprint: e.fingerprint,
      replace: e.replace,
    };
    if (e.publicKeyBase64 !== undefined) item.publicKeyBase64 = e.publicKeyBase64;
    if (e.hostPattern !== undefined) item.hostPattern = e.hostPattern;
    encoded.push(item);
  }
  const params: WireObject = { entries: encoded };
  return parseSshVaultSnapshot(await rpc('sshVault.trustHostKeys', params as Object));
}

export async function upsertSshCredential(
  rpc: SshVaultRpcCaller,
  input: SshCredentialUpsertInput,
): Promise<void> {
  const params: WireObject = { input: encodeSshCredentialUpsertInput(input) };
  await rpc('sshVault.upsertCredential', params as Object);
}

export async function deleteSshCredential(
  rpc: SshVaultRpcCaller,
  id: string,
): Promise<SshVaultFullSnapshot> {
  const params: WireObject = { id };
  return parseSshVaultSnapshot(await rpc('sshVault.deleteCredential', params as Object));
}

export async function querySshAudit(
  rpc: SshVaultRpcCaller,
  query: SshAuditQuery,
): Promise<SshAuditRecord[]> {
  const q: WireObject = {};
  if (query.query !== undefined && query.query.trim().length > 0) q.query = query.query.trim();
  if (query.action !== undefined) q.action = query.action;
  if (query.limit !== undefined) q.limit = query.limit;
  const params: WireObject = { query: q };
  return parseSshAuditRecords(await rpc('sshVault.queryAudit', params as Object));
}

/** The whole log, one record a line: the computer takes no filter here. */
export async function exportSshAuditJsonl(rpc: SshVaultRpcCaller): Promise<string> {
  const res: unknown = await rpc('sshVault.exportAudit', null);
  if (typeof res !== 'string') throw new Error('Invalid SSH audit export response');
  return res;
}

export async function probeSshServers(
  rpc: SshVaultRpcCaller,
  serverIds: string[],
): Promise<SshProbeResult[]> {
  const params: WireObject = { serverIds };
  return parseSshProbeResults(await rpc('ssh.probeServers', params as Object));
}

export async function listSshForwards(rpc: SshVaultRpcCaller): Promise<SshPortForward[]> {
  return parseSshPortForwards(await rpc('ssh.listForwards', {} as Object));
}

export async function stopSshForward(rpc: SshVaultRpcCaller, id: string): Promise<void> {
  const params: WireObject = { id };
  await rpc('ssh.stopForward', params as Object);
}

export async function listSshLeases(rpc: SshVaultRpcCaller): Promise<SshAccessLease[]> {
  return parseSshLeases(await rpc('ssh.listLeases', {} as Object));
}

export async function revokeAllSshLeases(rpc: SshVaultRpcCaller): Promise<void> {
  const params: WireObject = { all: true };
  await rpc('ssh.revokeLease', params as Object);
}

export async function revokeSshLease(rpc: SshVaultRpcCaller, leaseId: string): Promise<void> {
  const params: WireObject = { leaseId };
  await rpc('ssh.revokeLease', params as Object);
}
