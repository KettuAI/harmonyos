// Core domain models mirroring Kettu for iOS (Hosts, Sessions, Threads, Approvals, Questions, Diffs, Usage, Bots).

import type { HostSignal } from '../protocol/HostLink';
import type { BotChangeEntry, BotDispatchEntry, BotHandoffEntry, BotSessionRef } from './BotModels';

export type HostConnectionKind = 'direct' | 'relay' | 'offline';
export type HostPlatform = 'darwin' | 'linux' | 'win32';

export interface HostSummary {
  id: string;
  name: string;
  platform: HostPlatform;
  version: string;
  connection: HostConnectionKind;
  signal?: HostSignal;
  connectionReason?: string;
  restoredAt?: number;
  latencyMs: number | null;
  relayRegion?: string;
  /** The relay origin the current connection goes through, for the connection settings screen. */
  relayOrigin?: string;
  addresses: string[];
  activeSessions: number;
  needsYouCount: number;
  cpuPercent?: number;
  memoryPercent?: number;
  pairedAt: number;
}

export type SessionPhase = 'needs_you' | 'running' | 'idle' | 'error';
export type SessionStatus = 'starting' | 'auth_required' | 'ready' | 'running' | 'awaiting_permission' | 'failed' | 'closed';
export type PermissionMode = 'default' | 'accept_edits' | 'plan' | 'auto';
export type EffortLevel = 'low' | 'medium' | 'high' | 'max';

export interface DiffStat {
  added: number;
  removed: number;
  files: number;
}

export type SessionOrigin = 'user' | 'subagent' | 'routine' | 'task' | 'bot_main' | 'bot_work' | 'unknown';

export interface SessionSummary {
  id: string;
  hostId: string;
  hostName: string;
  title: string;
  projectName: string;
  projectPath: string;
  scratch?: boolean;
  branch?: string;
  agentId: string;
  agentName: string;
  model: string;
  effort: EffortLevel;
  permissionMode: PermissionMode;
  status?: SessionStatus;
  phase: SessionPhase;
  needsYouReason?: string;
  pendingRequestCount: number;
  contextPercent: number;
  cache?: SessionPromptCache;
  diffStat?: DiffStat;
  createdAt?: number;
  updatedAt: number;
  // When the current turn started running; feeds the Overview timeline bars and elapsed time.
  startedAt?: number;
  unread: boolean;
  pinned?: boolean;
  parentId?: string;
  origin?: SessionOrigin;
  description?: string;
  subagentCanCancel?: boolean;
  bot?: BotSessionRef;
  archivedAt?: number;
}

export type DiffLineKind = 'context' | 'add' | 'remove' | 'hunk';

export interface DiffLine {
  kind: DiffLineKind;
  oldLine?: number;
  newLine?: number;
  text: string;
}

export interface DiffFile {
  path: string;
  added: number;
  removed: number;
  lines: DiffLine[];
}

export interface PermissionOption {
  optionId: string;
  label: string;
  kind?: string;
  tone: 'primary' | 'secondary' | 'danger';
  takesNote?: boolean;
}

export interface PermissionRequest {
  requestId: string;
  sessionId: string;
  actionKind: 'execute' | 'edit' | 'review';
  title: string;
  command?: string;
  filePath?: string;
  summary: string;
  diff?: DiffFile;
  options: PermissionOption[];
  resolvedOptionId?: string;
  resultLabel?: string;
}

export interface QuestionChoice {
  id: string;
  label: string;
  description?: string;
}

export interface QuestionPrompt {
  prompt: string;
  multiSelect: boolean;
  choices: QuestionChoice[];
  allowsText?: boolean;
  secret?: boolean;
}

export interface QuestionAnswer {
  question: number;
  choices: number[];
  text?: string;
}

export interface QuestionResult {
  question: string;
  answer?: string;
  answered: boolean;
}

export interface AgentQuestion extends QuestionPrompt {
  requestId: string;
  sessionId: string;
  selectedIds: string[];
  customAnswer?: string;
  submitted: boolean;
  prompts?: QuestionPrompt[];
}

export type ToolStatus = 'running' | 'pending' | 'done' | 'error' | 'cancelled';
export type ToolKind = 'read' | 'edit' | 'delete' | 'move' | 'search' | 'execute' | 'think' | 'fetch' | 'other';

export interface ToolStep {
  id: string;
  name: string;
  summary: string;
  status: ToolStatus;
  category?: ToolKind;
  target?: string;
  rawInput?: string;
  durationMs?: number;
  output?: string;
  diff?: DiffFile;
  diffs?: DiffFile[];
  images?: string[];
}

export type ThreadEntryKind = 'user' | 'assistant' | 'thought' | 'tool' | 'permission' | 'question' | 'plan' |
  'notice' | 'compaction' | 'turn_end' | 'subagent' | 'memory' | 'bot_dispatch' | 'bot_handoff' | 'bot_change' | 'unsupported';

export interface PlanStep {
  title: string;
  status: 'pending' | 'in_progress' | 'done';
}

export interface AttachmentRecord {
  id: string;
  type: string;
  name: string;
  uri?: string | null;
  mimeType?: string | null;
  size?: number | null;
  sent?: string | null;
  thumb?: string | null;
  blob?: string | null;
}

export interface SubagentEntryInfo {
  sessionId: string;
  /** True for `session_started` (started via session tools); false for harness sub-agents. */
  startedSession: boolean;
  title?: string;
}

export interface ThreadEntry {
  id: string;
  renderId?: string;
  kind: ThreadEntryKind;
  createdAt: number;
  text?: string;
  streaming?: boolean;
  steered?: boolean;
  durationMs?: number;
  severity?: 'info' | 'warning' | 'error';
  images?: string[];
  attachments?: AttachmentRecord[];
  stopReason?: string;
  questionResults?: QuestionResult[];
  tool?: ToolStep;
  permission?: PermissionRequest;
  question?: AgentQuestion;
  planSteps?: PlanStep[];
  planApproved?: boolean;
  subagent?: SubagentEntryInfo;
  botDispatch?: BotDispatchEntry;
  botHandoff?: BotHandoffEntry;
  botChange?: BotChangeEntry;
}

export interface QueuedMessage {
  id: string;
  text: string;
  attachments?: AttachmentRecord[];
  textOnly?: boolean;
  sendable?: boolean;
}

export interface ConfigChoice {
  value: string;
  name: string;
  description?: string;
  group?: string;
}

export interface SessionConfig {
  id: string;
  category: string;
  name: string;
  description?: string;
  // 'select' or 'boolean'; absent from hosts before the field, where the value's type decides.
  type?: string;
  value: string | boolean;
  choices: ConfigChoice[];
  idleOnly?: boolean;
}

export interface SessionCommand {
  name: string;
  description: string;
}

export interface SessionTokenTotals {
  input: number;
  output: number;
  cacheRead?: number;
  cacheWrite?: number;
}

export interface SessionCost {
  amount: number;
  currency: string;
}

export interface SessionPromptCache {
  lastRequestAt: number;
  ttl?: number;
}

export interface SessionUsage {
  used: number;
  size: number;
  pending?: boolean;
  cost?: SessionCost;
  tokens?: SessionTokenTotals;
  cache?: SessionPromptCache;
}

export interface OutputSpeedSample {
  tokens: number;
  ms: number;
  approx: boolean;
  firstTokenMs?: number;
}

export interface OutputSpeedReading {
  rate: number;
  approx: boolean;
}

export interface OutputSpeedTotals {
  tokens: number;
  ms: number;
  requests: number;
  approx: number;
  since?: number;
}

export interface OutputSpeed {
  last: OutputSpeedSample;
  recent: OutputSpeedReading[];
  turn: OutputSpeedTotals;
  session: OutputSpeedTotals;
}

export interface LastRequest {
  at: number;
  input?: number;
  cacheRead?: number;
  cacheWrite?: number;
  output?: number;
  ms?: number;
}

export type PromptCacheDropReason = 'model_changed' | 'compacted' | 'expired' | 'other';

export interface PromptCacheDrop {
  at: number;
  baselineShare: number;
  currentShare: number;
  baselineCacheRead: number;
  currentCacheRead: number;
  currentTotalInput: number;
  missedTokens: number;
  reason?: PromptCacheDropReason;
  extraCostUsd?: number;
}

export interface SessionThread {
  sessionId: string;
  entries: ThreadEntry[];
  queuedMessages: QueuedMessage[];
  suggestion?: string;
  status?: SessionStatus;
  heldOutside?: boolean;
  origin?: SessionOrigin;
  parentId?: string;
  subagentCanCancel?: boolean;
  subagentDescription?: string;
  startedAt?: number;
  tokensUsed?: number;
  contextPercent?: number;
  usage?: SessionUsage;
  speed?: OutputSpeed;
  lastRequest?: LastRequest;
  cacheDrop?: PromptCacheDrop;
  mcpChanged?: string[];
  queuePaused?: boolean;
  config?: SessionConfig[];
  commands?: SessionCommand[];
  plan?: PlanStep[];
  older?: number;
  error?: string;
}

export interface UsagePlanLimit {
  id: string;
  agentName: string;
  windowLabel: string;
  usedPercent: number;
  resetsIn: string;
}

export interface BotSummary {
  id: string;
  name: string;
  hostName: string;
  avatar: string;
  role: string;
  status: 'active' | 'idle' | 'needs_you';
  channels: string[];
  lastSummary: string;
  updatedAt: number;
}

export interface ArtifactSummary {
  id: string;
  title: string;
  hostName: string;
  hostId: string;
  kind: 'page' | 'document' | 'slides' | 'canvas';
  version: number;
  project: string;
  sessionId: string;
  writing: boolean;
  updatedAt: number;
}
