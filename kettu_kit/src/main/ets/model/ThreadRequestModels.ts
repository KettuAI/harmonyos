// Pure ArkTS-strict models for all in-session approval and interactive request cards,
// mirroring Kettu for iOS (ThreadEntry.swift, ThreadRequests.swift, SessionMcp.swift,
// WorkflowSuggestion.swift, GenUiTypes.swift).

export interface FromDevice {
  id: string;
  name: string;
}

export interface PendingPlan {
  markdown: string;
  previous?: string;
}

// MARK: MCP Elicitation

export interface FormChoice {
  value: string;
  label: string;
}

export type ElicitationFormFieldKind = 'text' | 'number' | 'boolean' | 'choice' | 'choices' | 'unsupported';

export interface ElicitationFormField {
  key: string;
  title: string;
  description?: string;
  required: boolean;
  kind: ElicitationFormFieldKind;
  format?: string;
  minLength?: number;
  maxLength?: number;
  defaultText?: string;
  integer?: boolean;
  minimum?: number;
  maximum?: number;
  defaultNumber?: number;
  defaultBoolean?: boolean;
  choices?: FormChoice[];
  defaultChoice?: string;
  minItems?: number;
  maxItems?: number;
  defaultChoices?: string[];
  unsupportedType?: string;
}

export interface PendingElicitation {
  kind: 'form' | 'url' | 'other';
  server: string;
  message: string;
  fields?: ElicitationFormField[];
  url?: string;
}

export interface AskedElicitation {
  server: string;
  kind: string;
  url?: string;
}

export interface AnsweredField {
  title: string;
  value: string;
}

export interface ElicitationFormValue {
  kind: 'text' | 'number' | 'bool' | 'list';
  text?: string;
  number?: number;
  bool?: boolean;
  list?: string[];
}

export interface ElicitationDraftState {
  texts: Record<string, string>;
  booleans: Record<string, boolean>;
  lists: Record<string, string[]>;
  touched: Record<string, boolean>;
}

export function canDrawElicitationForm(fields: ElicitationFormField[] | undefined): boolean {
  if (fields === undefined || fields.length === 0) return false;
  for (let i = 0; i < fields.length; i++) {
    if (fields[i].kind === 'unsupported') return false;
  }
  return true;
}

export function createElicitationDraft(fields: ElicitationFormField[]): ElicitationDraftState {
  const texts: Record<string, string> = {};
  const booleans: Record<string, boolean> = {};
  const lists: Record<string, string[]> = {};
  const touched: Record<string, boolean> = {};
  for (let i = 0; i < fields.length; i++) {
    const f = fields[i];
    if (f.kind === 'text') {
      texts[f.key] = f.defaultText ?? '';
    } else if (f.kind === 'number') {
      texts[f.key] = f.defaultNumber !== undefined ? String(f.defaultNumber) : '';
    } else if (f.kind === 'boolean') {
      booleans[f.key] = f.defaultBoolean === true;
    } else if (f.kind === 'choice') {
      texts[f.key] = f.defaultChoice ?? '';
    } else if (f.kind === 'choices') {
      lists[f.key] = f.defaultChoices !== undefined ? f.defaultChoices.slice() : [];
    }
  }
  return { texts, booleans, lists, touched };
}

export type ElicitationValidationError =
  | 'required'
  | 'min_length'
  | 'max_length'
  | 'invalid_email'
  | 'invalid_uri'
  | 'invalid_number'
  | 'invalid_integer'
  | 'below_min'
  | 'above_max'
  | 'too_few_items'
  | 'too_many_items';

export function validateElicitationField(
  field: ElicitationFormField,
  draft: ElicitationDraftState,
): ElicitationValidationError | undefined {
  if (field.kind === 'text') {
    const raw = (draft.texts[field.key] ?? '').trim();
    if (raw.length === 0) return field.required ? 'required' : undefined;
    if (field.minLength !== undefined && raw.length < field.minLength) return 'min_length';
    if (field.maxLength !== undefined && raw.length > field.maxLength) return 'max_length';
    if (field.format === 'email' && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(raw)) return 'invalid_email';
    if (field.format === 'uri' && !/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/\S+$/.test(raw)) return 'invalid_uri';
    return undefined;
  }
  if (field.kind === 'number') {
    const raw = (draft.texts[field.key] ?? '').trim();
    if (raw.length === 0) return field.required ? 'required' : undefined;
    const num = Number(raw);
    if (!Number.isFinite(num)) return 'invalid_number';
    if (field.integer === true && !Number.isInteger(num)) return 'invalid_integer';
    if (field.minimum !== undefined && num < field.minimum) return 'below_min';
    if (field.maximum !== undefined && num > field.maximum) return 'above_max';
    return undefined;
  }
  if (field.kind === 'choice') {
    const raw = (draft.texts[field.key] ?? '').trim();
    if (raw.length === 0 && field.required) return 'required';
    return undefined;
  }
  if (field.kind === 'choices') {
    const picked = draft.lists[field.key] ?? [];
    if (picked.length === 0 && field.required) return 'required';
    if (picked.length > 0 && field.minItems !== undefined && picked.length < field.minItems) return 'too_few_items';
    if (field.maxItems !== undefined && picked.length > field.maxItems) return 'too_many_items';
    return undefined;
  }
  return undefined;
}

export function canSubmitElicitationForm(fields: ElicitationFormField[], draft: ElicitationDraftState): boolean {
  if (!canDrawElicitationForm(fields)) return false;
  for (let i = 0; i < fields.length; i++) {
    if (validateElicitationField(fields[i], draft) !== undefined) return false;
  }
  return true;
}

export function buildElicitationValues(
  fields: ElicitationFormField[],
  draft: ElicitationDraftState,
): Record<string, ElicitationFormValue> {
  const out: Record<string, ElicitationFormValue> = {};
  for (let i = 0; i < fields.length; i++) {
    const f = fields[i];
    if (f.kind === 'text') {
      const val = draft.texts[f.key] ?? '';
      if (val.length > 0) out[f.key] = { kind: 'text', text: val };
    } else if (f.kind === 'number') {
      const raw = (draft.texts[f.key] ?? '').trim();
      if (raw.length > 0) {
        const num = Number(raw);
        if (Number.isFinite(num)) out[f.key] = { kind: 'number', number: num };
      }
    } else if (f.kind === 'boolean') {
      out[f.key] = { kind: 'bool', bool: draft.booleans[f.key] === true };
    } else if (f.kind === 'choice') {
      const val = draft.texts[f.key] ?? '';
      if (val.length > 0) out[f.key] = { kind: 'text', text: val };
    } else if (f.kind === 'choices') {
      const list = draft.lists[f.key] ?? [];
      if (list.length > 0 || f.required) out[f.key] = { kind: 'list', list: list.slice() };
    }
  }
  return out;
}

// MARK: Device Access

export type DeviceAccessChoice = 'session' | 'always' | 'deny';
export type DeviceAccessAnswer = 'session' | 'always' | 'deny' | 'timeout';

export interface DeviceAccessEntry {
  id: string;
  deviceId: string;
  deviceName: string;
  decision?: DeviceAccessAnswer;
  expiresAt?: number;
  revoked?: boolean;
  device?: FromDevice;
}

// MARK: Project MCP & Project Settings

export type ProjectMcpChoice = 'use' | 'all' | 'skip';
export type ProjectMcpAnswer = 'use' | 'all' | 'skip' | 'timeout';
export type ProjectMcpItemKind = 'hook' | 'plugin' | 'command' | 'env' | 'provider' | 'setting' | 'other';

export interface ProjectMcpServer {
  name: string;
  target: string;
}

export interface ProjectMcpItem {
  kind: ProjectMcpItemKind;
  target: string;
}

export interface ProjectMcpEntry {
  id: string;
  servers: ProjectMcpServer[];
  items?: ProjectMcpItem[];
  files?: string[];
  selfRun?: string[];
  notice?: boolean;
  decision?: ProjectMcpAnswer;
  device?: FromDevice;
}

export function projectMcpWaits(entry: ProjectMcpEntry): boolean {
  return entry.notice !== true && entry.decision === undefined;
}

export function projectMcpIsWhole(entry: ProjectMcpEntry): boolean {
  return entry.files !== undefined;
}

// MARK: Project Hooks

export type ProjectHooksChoice = 'use' | 'all' | 'skip';
export type ProjectHooksAnswer = 'use' | 'all' | 'skip' | 'timeout';

export interface ProjectHookSpec {
  event: string;
  target: string;
}

export interface ProjectHooksEntry {
  id: string;
  hooks: ProjectHookSpec[];
  decision?: ProjectHooksAnswer;
  device?: FromDevice;
}

// MARK: MCP Library Change

export type McpChangeAction = 'add' | 'switch';
export type McpChangeDecision = 'confirm' | 'decline';
export type McpChangeValueState = 'reference' | 'unset' | 'fixed';

export interface McpChangeValue {
  name: string;
  state: McpChangeValueState;
  reference?: string;
}

export interface McpChangeServer {
  serverId: string;
  name: string;
  title: string;
  type: string;
  transport?: string;
  target: string;
  oauth?: boolean;
  values: McpChangeValue[];
  agents?: string[];
}

export interface McpChangeTarget {
  kind: 'server' | 'agent' | 'project' | 'tool';
  agentId?: string;
  path?: string;
  tool?: string;
}

export interface McpChangeSwitch {
  serverId: string;
  title: string;
  target: McpChangeTarget;
  from: boolean;
  to: boolean;
}

export interface McpChangeCheck {
  state: 'connected' | 'needs-sign-in' | 'project-only' | 'error';
  tools?: number;
  reason?: string;
}

export interface McpChangeOutcome {
  kind: 'done' | 'declined' | 'expired' | 'ended' | 'failed';
  check?: McpChangeCheck;
  undone?: boolean;
  stale?: boolean;
  message?: string;
}

export interface McpChangeEntry {
  id: string;
  action: McpChangeAction;
  server?: McpChangeServer;
  items: McpChangeSwitch[];
  undoable: boolean;
  expiresAt: number;
  outcome?: McpChangeOutcome;
  device?: FromDevice;
}

export function mcpChangeTurnsOn(entry: McpChangeEntry): boolean {
  return entry.items.length > 0 && entry.items.every((item: McpChangeSwitch): boolean => item.to);
}

export function canUndoMcpChange(entry: McpChangeEntry): boolean {
  return entry.action === 'switch' && entry.undoable && entry.outcome?.kind === 'done' &&
    entry.outcome.undone !== true && entry.outcome.stale !== true;
}

// MARK: Host Requests (Browser Origin, Computer App, Computer Setup)

export type HostRequestSubjectKind = 'site' | 'app' | 'computer_setup';
export type HostRequestAnswer = 'session' | 'project' | 'always' | 'deny' | 'timeout' | 'ready' | 'declined';
export type SiteAccessChoice = 'session' | 'project' | 'deny';
export type ComputerAppChoice = 'session' | 'always' | 'deny';
export type ComputerSetupStep = 'enable' | 'accessibility' | 'screen-recording';

export interface HostRequestEntry {
  id: string;
  subjectKind: HostRequestSubjectKind;
  origin?: string;
  appName?: string;
  answer?: HostRequestAnswer;
  device?: FromDevice;
  expiresAt?: number;
  steps: ComputerSetupStep[];
  done: ComputerSetupStep[];
}

// MARK: Memory Write & Global Memory Proposal

export type MemoryLayer = 'global' | 'project' | 'bot';
export type MemoryAction = 'remember' | 'update' | 'forget';
export type MemoryStatus = 'written' | 'undone' | 'proposed' | 'accepted' | 'declined';

export interface MemoryDraft {
  title: string;
  description: string;
  body: string;
}

export interface MemoryWriteEntry {
  id: string;
  layer: MemoryLayer;
  action: MemoryAction;
  memoryId?: string;
  title: string;
  status: MemoryStatus;
  undo?: string;
  draft?: MemoryDraft;
  device?: FromDevice;
}

// MARK: Control Ask & Control Note

export type ControlSurface = 'browser' | 'device' | 'terminal' | 'computer';
export type ControlAskStep = 'sign_in' | 'code' | 'check' | 'other';
export type ControlAskOutcome = 'done' | 'skipped' | 'ended';
export type ControlAskAnswer = 'done' | 'skipped';

export interface ControlAskEntry {
  id: string;
  surface: ControlSurface;
  step: ControlAskStep;
  target?: string;
  reason: string;
  outcome?: ControlAskOutcome;
  device?: FromDevice;
}

export interface ControlNoteEntry {
  id: string;
  surface: ControlSurface;
  event: 'handed_back' | 'paused';
  durationMs?: number;
  app?: string;
}

// MARK: Settings Change

export type SettingsChangeDecision = 'change' | 'keep';

export interface SettingsChangeValue {
  text: string;
}

export interface SettingsChangeItem {
  id: string;
  place: string;
  name: string;
  from: SettingsChangeValue;
  to: SettingsChangeValue;
  warning?: string;
  section: string;
  item?: string;
  row: string;
}

export interface SettingsChangeOutcome {
  kind: 'changed' | 'declined' | 'expired' | 'ended' | 'failed';
  undone?: boolean;
  stale?: boolean;
  message?: string;
}

export interface SettingsChangeEntry {
  id: string;
  items: SettingsChangeItem[];
  asked: boolean;
  expiresAt?: number;
  outcome?: SettingsChangeOutcome;
  device?: FromDevice;
}

export function canUndoSettingsChange(entry: SettingsChangeEntry): boolean {
  return entry.outcome?.kind === 'changed' && entry.outcome.undone !== true && entry.outcome.stale !== true;
}

// MARK: Surface Access (User Terminal / Browser Tab)

export type SurfaceAccessKind = 'terminal' | 'browser';
export type SurfaceAccessChoice = 'allow' | 'deny';
export type SurfaceAccessAnswer = 'allow' | 'deny' | 'timeout';

export interface SurfaceAccessEntry {
  id: string;
  surface: SurfaceAccessKind;
  targetId: string;
  targetName: string;
  readOnly?: boolean;
  rename?: string;
  decision?: SurfaceAccessAnswer;
  expiresAt?: number;
  revoked?: boolean;
  device?: FromDevice;
}

// MARK: Problem Report

export interface ProblemReportOutcome {
  kind: 'sent' | 'saved' | 'skipped';
  reportId?: string;
}

export interface ProblemReportEntry {
  id: string;
  title: string;
  details: string;
  error?: string;
  outcome?: ProblemReportOutcome;
  device?: FromDevice;
}

export interface ReportContext {
  sessionId?: string;
  agentId?: string;
  error?: string;
}

export interface BuiltReportResult {
  ref: string;
  size: number;
  fileCount: number;
}

export interface SubmittedReportResult {
  id: string;
  version: string;
  system: string;
}

// MARK: Marketplace Publish

export type MarketPublishAction = 'publish' | 'unlist';
export type MarketPublishVisibility = 'public' | 'private' | 'unlisted';
export type MarketPublishDecision = 'confirm' | 'later';

export interface MarketPublishItem {
  name: string;
  slug: string;
  kind: string;
  harness?: string;
  description: string;
}

export interface MarketPublishAdds {
  label: string;
  items: string[];
}

export interface MarketPublishFile {
  path: string;
  size: number;
}

export interface MarketPublishChange {
  status: string;
  path: string;
  added?: number;
  removed?: number;
}

export interface MarketPublishProblem {
  path?: string;
  message: string;
}

export interface MarketPublishOutcome {
  kind: 'publishing' | 'unlisting' | 'published' | 'held' | 'unlisted' | 'failed' | 'later' | 'expired' | 'ended' | 'interrupted';
  handle?: string;
  version?: string;
  message?: string;
  problems?: MarketPublishProblem[];
}

export interface MarketPublishEntry {
  id: string;
  action: MarketPublishAction;
  item: MarketPublishItem;
  listingId?: string;
  version?: string;
  previous?: string;
  installs: number;
  visibility: MarketPublishVisibility;
  notes?: string;
  adds: MarketPublishAdds[];
  runs: string[];
  manifest?: string;
  folder: string;
  files: MarketPublishFile[];
  bytes: number;
  changes?: MarketPublishChange[];
  suggestedPublisher?: string;
  outcome?: MarketPublishOutcome;
  device?: FromDevice;
}

export function isNewMarketListing(entry: MarketPublishEntry): boolean {
  return entry.action === 'publish' && (entry.listingId === undefined || entry.listingId.length === 0);
}

export function isNewMarketVersion(entry: MarketPublishEntry): boolean {
  return entry.action === 'publish' && entry.listingId !== undefined && entry.listingId.length > 0;
}

export function isValidPublisherHandle(raw: string): boolean {
  const clean = raw.trim().replace(/^@/, '');
  return /^[a-z0-9][a-z0-9-]{1,31}$/.test(clean) && !clean.endsWith('-');
}

// MARK: Plugin Denial

export interface PluginDenialEntry {
  id: string;
  plugin: string;
  request: string;
  reason: string;
}

// MARK: Workflow Suggestion Card

export type WorkflowSuggestionPurpose = 'start' | 'save' | 'unknown';
export type WorkflowSuggestionReply = 'start' | 'decline' | 'another' | 'reconsider' | 'save' | 'not_save';

export interface WorkflowSuggestionSource {
  kind: 'library' | 'marketplace' | 'draft' | 'unknown';
  workflowId?: string;
  listingId?: string;
  version?: string;
  handle?: string;
  slug?: string;
  official?: boolean;
  installs?: number;
  draftId?: string;
}

export interface WorkflowSuggestionTool {
  kind: string;
  ref: string;
  title: string;
  description?: string;
  setup: string;
}

export interface WorkflowSuggestionFacts {
  pastMs?: number;
  runs: number;
  worktree?: boolean;
}

export interface WorkflowSuggestionProgress {
  itemKind: 'connected' | 'add' | 'install' | 'start' | 'unknown';
  title: string;
  detail?: string;
  state: 'waiting' | 'running' | 'done' | 'failed' | 'unknown';
  error?: string;
}

export interface WorkflowSuggestionAnswer {
  kind: 'waiting' | 'starting' | 'failed' | 'started' | 'declined' | 'saved' | 'not_saved' | 'unknown';
  items?: WorkflowSuggestionProgress[];
  taskId?: string;
  workflowId?: string;
}

export interface WorkflowSuggestionStepPreview {
  id: string;
  title: string;
  role?: string;
}

export interface WorkflowSuggestionItem {
  id: string;
  sessionId: string;
  purpose: WorkflowSuggestionPurpose;
  source: WorkflowSuggestionSource;
  workflowName: string;
  workflowDescription?: string;
  steps: WorkflowSuggestionStepPreview[];
  hash: string;
  approves: boolean;
  task: string;
  title?: string;
  pace: string;
  paceReason?: string;
  agentId: string;
  tools: WorkflowSuggestionTool[];
  facts: WorkflowSuggestionFacts;
  answer: WorkflowSuggestionAnswer;
  device?: FromDevice;
  createdAt: number;
}

export function isWorkflowSuggestionWaiting(card: WorkflowSuggestionItem): boolean {
  if (card.purpose === 'unknown') return false;
  return card.answer.kind === 'waiting' || card.answer.kind === 'starting' || card.answer.kind === 'failed';
}

// MARK: Inline GenUI Card

export type GenUiMode = 'spec' | 'html';
export type GenUiInteraction = 'blocking' | 'passive';
export type GenUiStatus = 'waiting' | 'submitted' | 'dismissed' | 'expired' | 'active';
export type GenUiStateScalar = string | number | boolean | null | string[];
export type GenUiStateMap = Record<string, GenUiStateScalar>;

export function parseGenUiStateJson(json: string): GenUiStateMap {
  try {
    const parsed: Object = JSON.parse(json) as Object;
    if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return parsed as GenUiStateMap;
    }
  } catch { /* ignore */ }
  return {};
}

export interface GenUiOption {
  value: string;
  label: string;
  description?: string;
}

export interface GenUiTableColumn {
  key: string;
  label: string;
}

export interface GenUiKvItem {
  label: string;
  value: string;
  mono?: boolean;
}

export interface GenUiTabItem {
  id: string;
  label: string;
  children: GenUiNode[];
}

export interface GenUiNode {
  type: string;
  id?: string;
  bind?: string;
  label?: string;
  text?: string;
  title?: string;
  subtitle?: string;
  description?: string;
  placeholder?: string;
  tone?: string;
  action?: string;
  variant?: string;
  value?: string;
  code?: string;
  language?: string;
  min?: number;
  max?: number;
  step?: number;
  gap?: number;
  columns?: number;
  rows?: number;
  options?: GenUiOption[];
  tableColumns?: GenUiTableColumn[];
  tableRows?: Record<string, string>[];
  kvItems?: GenUiKvItem[];
  tabs?: GenUiTabItem[];
  children?: GenUiNode[];
  disabled?: boolean;
  required?: boolean;
  progress?: number;
}

export interface GenUiFooterAction {
  id?: string;
  action: string;
  label: string;
  variant?: string;
  summary?: string;
}

export interface GenUiSubmission {
  action: string;
  label?: string;
  summary?: string;
  submittedAt?: number;
}

export interface GenUiEntry {
  id: string;
  title: string;
  mode: GenUiMode;
  interaction: GenUiInteraction;
  status: GenUiStatus;
  specSubtitle?: string;
  specBody?: GenUiNode[];
  specFooterHint?: string;
  specFooterActions?: GenUiFooterAction[];
  html?: string;
  fallbackMarkdown?: string;
  stateJson: string;
  initialStateJson: string;
  submission?: GenUiSubmission;
  artifactId?: string;
  device?: FromDevice;
  expiresAt?: number;
  height?: number;
}
