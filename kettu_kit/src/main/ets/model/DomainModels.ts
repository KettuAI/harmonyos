// Core domain models mirroring Kettu for iOS (Hosts, Sessions, Threads, Approvals, Questions, Diffs, Usage, Bots).

export type HostConnectionKind = 'direct' | 'relay' | 'offline';
export type HostPlatform = 'darwin' | 'linux' | 'win32';

export interface HostSummary {
  id: string;
  name: string;
  platform: HostPlatform;
  version: string;
  connection: HostConnectionKind;
  latencyMs: number | null;
  relayRegion?: string;
  addresses: string[];
  activeSessions: number;
  needsYouCount: number;
  cpuPercent?: number;
  memoryPercent?: number;
  pairedAt: number;
}

export type SessionPhase = 'needs_you' | 'running' | 'idle' | 'error';
export type PermissionMode = 'default' | 'accept_edits' | 'plan' | 'auto';
export type EffortLevel = 'low' | 'medium' | 'high' | 'max';

export interface DiffStat {
  added: number;
  removed: number;
  files: number;
}

export interface SessionSummary {
  id: string;
  hostId: string;
  hostName: string;
  title: string;
  projectName: string;
  projectPath: string;
  branch?: string;
  agentId: string;
  agentName: string;
  model: string;
  effort: EffortLevel;
  permissionMode: PermissionMode;
  phase: SessionPhase;
  needsYouReason?: string;
  pendingRequestCount: number;
  contextPercent: number;
  diffStat?: DiffStat;
  updatedAt: number;
  // When the current turn started running; feeds the Overview timeline bars and elapsed time.
  startedAt?: number;
  unread: boolean;
  pinned?: boolean;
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
  tone: 'primary' | 'secondary' | 'danger';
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
}

export interface QuestionChoice {
  id: string;
  label: string;
  description?: string;
}

export interface AgentQuestion {
  requestId: string;
  sessionId: string;
  prompt: string;
  multiSelect: boolean;
  choices: QuestionChoice[];
  selectedIds: string[];
  customAnswer?: string;
  submitted: boolean;
}

export type ToolStatus = 'running' | 'done' | 'error';

export interface ToolStep {
  id: string;
  name: string;
  summary: string;
  status: ToolStatus;
  durationMs?: number;
  output?: string;
  diff?: DiffFile;
}

export type ThreadEntryKind = 'user' | 'assistant' | 'tool' | 'permission' | 'question' | 'plan';

export interface PlanStep {
  title: string;
  status: 'pending' | 'in_progress' | 'done';
}

export interface ThreadEntry {
  id: string;
  kind: ThreadEntryKind;
  createdAt: number;
  text?: string;
  streaming?: boolean;
  tool?: ToolStep;
  permission?: PermissionRequest;
  question?: AgentQuestion;
  planSteps?: PlanStep[];
  planApproved?: boolean;
}

export interface SessionThread {
  sessionId: string;
  entries: ThreadEntry[];
  queuedMessages: string[];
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
  kind: 'page' | 'document' | 'canvas';
  updatedAt: number;
}
