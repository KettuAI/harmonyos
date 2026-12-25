// 普通会话托管 SSH（Managed SSH）三类卡片模型、活跃租约、状态辅助函数与 4 个内置 SSH MCP 工具名映射，
// 与桌面端 kettu（src/shared/thread.ts、src/shared/ssh-vault.ts、mcp-tools.ts）保持 100% 协议一致。

import type { FromDevice } from './ThreadRequestModels';

/** 托管 SSH 服务器分级：普通节点或生产环境节点。 */
export type SshServerTier = 'standard' | 'production';

/** 会话级 SSH 访问权限级别：仅只读或只读 + 执行命令。 */
export type SshAccessLevel = 'read' | 'exec';

/** SSH 授权租约时长（分钟）；0 表示仅在本次会话期间有效。 */
export type SshLeaseDurationMinutes = 15 | 30 | 0;

/** 卡片 1（SSH 访问授权）的用户审批决策。 */
export type SshAccessDecision = 'allow' | 'allow_readonly' | 'deny';

/** 卡片 2（SSH 命令执行审批）的用户审批决策。 */
export type SshExecDecision = 'run' | 'deny';

/** 卡片 3（SSH 试跑确认后全量发布）的用户审批决策。 */
export type SshRolloutDecision = 'continue' | 'stop';

/** 会话 SSH 卡片中展示的单台目标服务器摘要。 */
export interface SshEntryTarget {
  id: string;
  alias: string;
  endpoint: string;
  tier: SshServerTier;
  jumpAlias?: string;
}

/** 命令安全策略命中的高危规则条目。 */
export interface SshHighRiskMatch {
  id: string;
  label: string;
}

/** 宿主端推送或查询返回的活跃会话 SSH 访问租约。 */
export interface SshAccessLease {
  id: string;
  sessionId: string;
  agentName: string;
  serverIds: string[];
  serverAliases: string[];
  groupLabel?: string;
  tier: SshServerTier;
  level: SshAccessLevel;
  createdAt: number;
  /** 到期时间戳（毫秒），null 表示持续至本次会话结束或手动撤销。 */
  expiresAt: number | null;
  approvedByDevice: string;
}

/** 卡片 1 审批结果类型。 */
export type SshAccessOutcomeKind = 'granted' | 'denied' | 'expired' | 'ended';

/** 卡片 1 审批结果详情；granted 时包含租约 ID、最终级别、时长及撤销状态。 */
export interface SshAccessOutcome {
  kind: SshAccessOutcomeKind;
  leaseId?: string;
  level?: SshAccessLevel;
  durationMinutes?: SshLeaseDurationMinutes;
  revoked?: boolean;
  closedConnections?: number;
}

/** 卡片 1：普通会话托管 SSH 访问租约申请与已结算摘要条目（kind: 'ssh_access'）。 */
export interface SshAccessEntry {
  id: string;
  targets: SshEntryTarget[];
  groupLabel?: string;
  requestedLevel: SshAccessLevel;
  reason: string;
  defaultDurationMinutes: SshLeaseDurationMinutes;
  expiresAt: number;
  outcome: SshAccessOutcome | null;
  device?: FromDevice;
  after: string | null;
}

/** 卡片 2 & 3（ssh_exec）状态机阶段。 */
export type SshExecPhase =
  | 'pending_exec'
  | 'canary_running'
  | 'pending_rollout'
  | 'rolling'
  | 'settled';

/** 单个 SSH 节点的命令执行状态。 */
export type SshExecNodeStatus = 'ok' | 'failed' | 'timeout' | 'skipped' | 'cancelled';

/** 单个 SSH 节点的命令执行结果明细。 */
export interface SshExecNodeOutcome {
  serverId: string;
  alias: string;
  status: SshExecNodeStatus;
  exitCode: number | null;
  durationMs: number;
  stdout?: string;
  stderr?: string;
  truncated?: boolean;
  error?: string;
}

/** 批量执行阶段（rolling）实时进度。 */
export interface SshExecProgress {
  completed: number;
  total: number;
  currentAlias?: string;
}

/** 卡片 2 & 3 最终结算结果类型。 */
export type SshExecOutcomeKind =
  | 'done'
  | 'stopped_on_error'
  | 'canary_stopped'
  | 'cancelled'
  | 'denied'
  | 'expired'
  | 'ended';

/** 卡片 2 & 3 最终结算结果详情。 */
export interface SshExecOutcome {
  kind: SshExecOutcomeKind;
  nodes?: SshExecNodeOutcome[];
  stoppedAtAlias?: string;
  durationMs?: number;
}

/** 卡片 2 & 3：SSH 命令审批、试跑确认、运行态与执行结果汇总条目（kind: 'ssh_exec'）。 */
export interface SshExecEntry {
  id: string;
  targets: SshEntryTarget[];
  command: string;
  cwd?: string;
  hasProduction: boolean;
  highRiskMatches: SshHighRiskMatch[];
  defaultCanary: boolean;
  canaryTargetAlias: string;
  fullAccessOverride: boolean;
  expiresAt: number | null;
  phase: SshExecPhase;
  canaryResult?: SshExecNodeOutcome;
  progress?: SshExecProgress;
  outcome: SshExecOutcome | null;
  device?: FromDevice;
  after: string | null;
}

/** 卡片 4 安全阻断告警类型。 */
export type SshAlertKind = 'host_key_mismatch' | 'unverified_host';

/** 卡片 4：主机公钥指纹变更或未验证主机的强制安全告警条目（kind: 'ssh_alert'）。 */
export interface SshAlertEntry {
  id: string;
  alertKind: SshAlertKind;
  serverId: string;
  alias: string;
  endpoint: string;
  expectedAlgorithm?: string;
  expectedFingerprint?: string;
  receivedAlgorithm?: string;
  receivedFingerprint?: string;
  after: string | null;
}

/** 节点执行结果统计计数。 */
export interface SshExecNodeCounts {
  succeeded: number;
  failed: number;
  skipped: number;
}

/** 判断 SSH 访问申请中是否包含生产环境服务器。 */
export function sshAccessHasProduction(entry: SshAccessEntry): boolean {
  for (let i = 0; i < entry.targets.length; i++) {
    if (entry.targets[i].tier === 'production') return true;
  }
  return false;
}

/** 判断 SSH 命令执行卡片是否处于执行中状态（试跑中或批量执行中）。 */
export function sshExecIsRunningPhase(phase: SshExecPhase): boolean {
  return phase === 'canary_running' || phase === 'rolling';
}

/** 统计单次 SSH 批量执行各节点的成功、失败（含超时）、跳过（含取消）数量。 */
export function sshExecCountNodes(nodes: SshExecNodeOutcome[] | undefined): SshExecNodeCounts {
  let succeeded = 0;
  let failed = 0;
  let skipped = 0;
  if (nodes === undefined) {
    return { succeeded, failed, skipped };
  }
  for (let i = 0; i < nodes.length; i++) {
    const status = nodes[i].status;
    if (status === 'ok') succeeded += 1;
    else if (status === 'failed' || status === 'timeout') failed += 1;
    else skipped += 1;
  }
  return { succeeded, failed, skipped };
}

/** 拼接单台节点的 stdout / stderr / error 预览文本。 */
export function sshExecNodePreview(node: SshExecNodeOutcome): string {
  const parts: string[] = [];
  if (node.stdout !== undefined && node.stdout.trim().length > 0) parts.push(node.stdout.trim());
  if (node.stderr !== undefined && node.stderr.trim().length > 0) parts.push(node.stderr.trim());
  if (node.error !== undefined && node.error.trim().length > 0) parts.push(node.error.trim());
  return parts.join('\n').trim();
}

/** 计算试跑确认后剩余待执行的服务器台数。 */
export function sshExecRemainingCount(entry: SshExecEntry): number {
  return Math.max(0, entry.targets.length - 1);
}

/** 判断指定租约 ID 是否仍在当前活跃租约列表中。 */
export function sshLeaseIsActive(leases: SshAccessLease[], leaseId: string | undefined): boolean {
  if (leaseId === undefined || leaseId.length === 0) return false;
  for (let i = 0; i < leases.length; i++) {
    if (leases[i].id === leaseId) return true;
  }
  return false;
}

// ============================================================================
// 内置 SSH MCP 工具名映射（与桌面端 mcp-tools.ts / session.json 100% 对齐）
// ============================================================================

/** 4 个 Kettu 内置托管 SSH MCP 工具名。 */
export type SshBuiltInToolName =
  | 'ssh_list_servers'
  | 'ssh_request_access'
  | 'ssh_read_file'
  | 'ssh_exec';

/** 解析后的内置 SSH MCP 工具标识与摘要文本。 */
export interface SshBuiltInToolLabel {
  tool: SshBuiltInToolName;
  summary: string;
}

const CLAUDE_MCP_PATTERN = /^mcp__(\S+?)__(\S+)$/;
const AGY_KETTU_PATTERN = /^mcp_kettu_([a-z0-9_]+)$/;
const COLON_KETTU_PATTERN = /^kettu\s*[:：]\s*([a-z0-9_]+)$/;
const OTHER_KETTU_PATTERN = /^kettu([_./])([a-z0-9_]+)$/;

function asSshBuiltInToolName(name: string): SshBuiltInToolName | null {
  if (
    name === 'ssh_list_servers' ||
    name === 'ssh_request_access' ||
    name === 'ssh_read_file' ||
    name === 'ssh_exec'
  ) {
    return name;
  }
  return null;
}

interface ParsedToolCall {
  server: string;
  tool: string;
  direct: boolean;
}

function parseKettuToolCall(title: string): ParsedToolCall | null {
  const trimmed = title.trim();
  if (trimmed.length === 0) return null;
  const claude = CLAUDE_MCP_PATTERN.exec(trimmed);
  if (claude !== null) {
    return { server: claude[1], tool: claude[2], direct: true };
  }
  const agy = AGY_KETTU_PATTERN.exec(trimmed);
  if (agy !== null) {
    return { server: 'kettu', tool: agy[1], direct: true };
  }
  const colon = COLON_KETTU_PATTERN.exec(trimmed);
  if (colon !== null) {
    return { server: 'kettu', tool: colon[1], direct: true };
  }
  const other = OTHER_KETTU_PATTERN.exec(trimmed);
  if (other !== null) {
    return { server: 'kettu', tool: other[2], direct: other[1] !== '.' };
  }
  const bare = asSshBuiltInToolName(trimmed);
  if (bare !== null) {
    return { server: 'kettu', tool: bare, direct: true };
  }
  if (trimmed === 'call_kettu_tool') {
    return { server: 'kettu', tool: 'call_kettu_tool', direct: true };
  }
  return null;
}

function parseJsonObject(rawInput: string | undefined): Record<string, unknown> | null {
  if (rawInput === undefined) return null;
  const trimmed = rawInput.trim();
  if (!trimmed.startsWith('{')) return null;
  try {
    const parsed: unknown = JSON.parse(trimmed);
    if (typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    // 忽略非 JSON 格式输入。
  }
  return null;
}

function readWord(value: unknown): string {
  if (typeof value === 'string') return value.trim();
  if (typeof value === 'number' && Number.isFinite(value)) return String(value);
  return '';
}

function readWordList(value: unknown, separator: string): string {
  if (!Array.isArray(value)) return '';
  const parts: string[] = [];
  for (let i = 0; i < value.length; i++) {
    const w = readWord(value[i]);
    if (w.length > 0) parts.push(w);
  }
  return parts.join(separator);
}

/**
 * 识别工具条目是否属于 Kettu 内置的 4 个托管 SSH MCP 工具，并提取参数摘要：
 * - `ssh_list_servers`：优先 `group`，其次 `query`
 * - `ssh_request_access`：`servers` 列表按 `, ` 拼接
 * - `ssh_read_file`：优先 `path`，其次 `server`
 * - `ssh_exec`：`command`
 * 支持 `mcp__kettu__*`、`mcp_kettu_*`、`kettu: *`、裸名以及通过 `call_kettu_tool` 网关发起的调用。
 */
export function parseSshBuiltInTool(title: string, rawInput?: string): SshBuiltInToolLabel | null {
  const call = parseKettuToolCall(title);
  if (call === null || call.server !== 'kettu') return null;

  let resolvedTool: string = call.tool;
  let args: Record<string, unknown> | null = call.direct ? parseJsonObject(rawInput) : null;

  if (resolvedTool === 'call_kettu_tool' && args !== null) {
    const innerTool = readWord(args['tool']);
    const innerArgs = args['arguments'];
    if (
      innerTool.length > 0 &&
      typeof innerArgs === 'object' &&
      innerArgs !== null &&
      !Array.isArray(innerArgs)
    ) {
      resolvedTool = innerTool;
      args = innerArgs as Record<string, unknown>;
    }
  }

  const sshTool = asSshBuiltInToolName(resolvedTool);
  if (sshTool === null) return null;

  let summary = '';
  if (args !== null) {
    if (sshTool === 'ssh_list_servers') {
      summary = readWord(args['group']) || readWord(args['query']);
    } else if (sshTool === 'ssh_request_access') {
      summary = readWordList(args['servers'], ', ');
    } else if (sshTool === 'ssh_read_file') {
      summary = readWord(args['path']) || readWord(args['server']);
    } else if (sshTool === 'ssh_exec') {
      summary = readWord(args['command']);
    }
  } else if (sshTool === 'ssh_exec' && call.direct && rawInput !== undefined) {
    const plain = rawInput.trim();
    if (plain.length > 0 && !plain.startsWith('{')) {
      summary = plain;
    }
  }

  return { tool: sshTool, summary };
}

/** 返回 4 个内置 SSH MCP 工具的双语展示名称（与桌面端 session.json kettuTool 对齐）。 */
export function sshBuiltInToolTitle(tool: SshBuiltInToolName, isZh: boolean): string {
  if (isZh) {
    switch (tool) {
      case 'ssh_list_servers': return '列出托管 SSH 服务器';
      case 'ssh_request_access': return '申请 SSH 访问授权';
      case 'ssh_read_file': return '读取远程 SSH 文件';
      case 'ssh_exec': return '执行 SSH 命令';
    }
  }
  switch (tool) {
    case 'ssh_list_servers': return 'List managed SSH servers';
    case 'ssh_request_access': return 'Request SSH access';
    case 'ssh_read_file': return 'Read remote SSH file';
    case 'ssh_exec': return 'Run SSH command';
  }
}

// ============================================================================
// Managed SSH Vault administration models (`SshVaultTypes.swift`, `sshVault.*`, `ssh.*`)
// ============================================================================

export type SshAuthType = 'managed_key' | 'managed_password' | 'key_file' | 'ssh_agent';
export type SshAgentProvider = 'system' | '1password' | 'custom';
export type SshProbeStatus =
  'matched' | 'unverified' | 'mismatch' | 'auth_failed' | 'git_only' | 'unreachable' | 'error';

export interface SshHostKey {
  algorithm: string;
  fingerprint: string;
  verifiedAt: number;
}

export interface SshCredentialMeta {
  id: string;
  name: string;
  authType: SshAuthType;
  keyAlgorithm?: string;
  keyFingerprint?: string;
  hasPassphrase: boolean;
  keyFilePath?: string;
  agentProvider?: SshAgentProvider;
  agentSocketPath?: string;
  agentPublicKey?: string;
  updatedAt: number;
  deletedAt?: number;
}

export interface SshVaultServer {
  id: string;
  /** What agents call the server. One added by its address gets it from the computer. */
  alias: string;
  /** What the user calls it, when that is not the alias. */
  name?: string;
  host: string;
  port: number;
  username: string;
  tier: SshServerTier;
  /** From the computer's SSH config file, whose sign-in it can use. */
  fromSshConfig: boolean;
  signsInBySshConfig: boolean;
  credentialId?: string;
  jumpServerId?: string;
  groups: string[];
  note: string;
  hostKey?: SshHostKey;
  updatedAt: number;
  deletedAt?: number;
}

export interface SshVaultFullSnapshot {
  enabled: boolean;
  servers: SshVaultServer[];
  credentials: SshCredentialMeta[];
  /** Servers whose last check got another host key than the trusted one. */
  mismatchServerIds: string[];
}

/** All that is saved of a server: the computer clears groups and a note that are left out. */
export interface SshServerUpsertInput {
  id?: string;
  name: string;
  host: string;
  port: number;
  username: string;
  tier: SshServerTier;
  /** Empty for none. */
  credentialId: string;
  signsInBySshConfig: boolean;
  groups: string[];
  note: string;
}

/** All that is saved of a credential. An empty secret keeps the one the computer has. */
export interface SshCredentialUpsertInput {
  id?: string;
  name: string;
  authType: SshAuthType;
  privateKey?: string;
  password?: string;
  passphrase?: string;
  keyFilePath?: string;
  agentProvider?: SshAgentProvider;
  agentSocketPath?: string;
  agentPublicKey?: string;
}

export interface SshTrustHostKeyEntry {
  serverId: string;
  algorithm: string;
  fingerprint: string;
  publicKeyBase64?: string;
  hostPattern?: string;
  replace: boolean;
}

export type SshAuditAction =
  'grant' | 'revoke' | 'read_file' | 'exec' | 'list_ports' | 'port_forward' | 'blocked';

export interface SshAuditRecord {
  id: string;
  timestamp: number;
  action: string;
  servers: string[];
  sessionId?: string;
  agentName?: string;
  command?: string;
  path?: string;
  summary: string;
  ok: boolean;
}

export interface SshAuditQuery {
  query?: string;
  action?: SshAuditAction;
  limit?: number;
}

export interface SshProbeResult {
  serverId: string;
  alias: string;
  status: SshProbeStatus;
  expectedAlgorithm?: string;
  expectedFingerprint?: string;
  receivedAlgorithm?: string;
  receivedFingerprint?: string;
  publicKeyBase64?: string;
  hostPattern?: string;
  latencyMs?: number;
  error?: string;
}

export interface SshPortForward {
  id: string;
  serverId: string;
  serverAlias: string;
  localHost: string;
  localPort: number;
  remoteHost: string;
  remotePort: number;
  sessionId?: string;
}

export function sshVaultServerName(server: SshVaultServer): string {
  return server.name !== undefined ? server.name : server.alias;
}

/** The port as typed, 22 when left empty, or undefined when it is no port. */
export function sshPortFrom(typed: string): number | undefined {
  const digits = typed.trim();
  if (digits.length === 0) return 22;
  if (!/^\d{1,5}$/.test(digits)) return undefined;
  const port = Number(digits);
  return port >= 1 && port <= 65535 ? port : undefined;
}

export function sshServerEndpoint(server: SshVaultServer): string {
  const userPrefix = server.username.trim().length > 0 ? `${server.username.trim()}@` : '';
  const portSuffix = server.port > 0 && server.port !== 22 ? `:${server.port}` : '';
  return `${userPrefix}${server.host}${portSuffix}`;
}

export function activeSshVaultServers(servers: SshVaultServer[]): SshVaultServer[] {
  const out: SshVaultServer[] = [];
  for (let i = 0; i < servers.length; i++) {
    if (servers[i].deletedAt === undefined || servers[i].deletedAt === 0) {
      out.push(servers[i]);
    }
  }
  return out;
}

export function activeSshVaultCredentials(credentials: SshCredentialMeta[]): SshCredentialMeta[] {
  const out: SshCredentialMeta[] = [];
  for (let i = 0; i < credentials.length; i++) {
    if (credentials[i].deletedAt === undefined || credentials[i].deletedAt === 0) {
      out.push(credentials[i]);
    }
  }
  return out;
}

/**
 * Security guard for SSH host-key verification:
 * Returns true only when there is at least one trustable probe (`unverified` or `mismatch`)
 * AND every `mismatch` probe has been explicitly acknowledged in `confirmedMismatchIds`.
 */
export function canTrustSshProbes(
  probes: SshProbeResult[],
  confirmedMismatchIds: string[],
): boolean {
  let trustableCount = 0;
  for (let i = 0; i < probes.length; i++) {
    const p = probes[i];
    if (p.status === 'unverified') {
      if (p.receivedFingerprint !== undefined && p.receivedFingerprint.length > 0) {
        trustableCount++;
      }
    } else if (p.status === 'mismatch') {
      if (p.receivedFingerprint === undefined || p.receivedFingerprint.length === 0) {
        return false;
      }
      if (!confirmedMismatchIds.includes(p.serverId)) {
        return false;
      }
      trustableCount++;
    }
  }
  return trustableCount > 0;
}
