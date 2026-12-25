// Waiting request extraction, dock eligibility, calm/inline classification, risky command
// detection, and countdown formatting — ported from Kettu for iOS OpenRequest.swift & RequestChoices.swift.

import type { PermissionOption, PermissionRequest, PermissionRisk, ThreadEntry, ToolKind } from './DomainModels';
import { botDeliveryAwaitsAction, botWorkRequestWaits } from './BotModelsV2';
import { permissionFitsLine, permissionTarget } from './PermissionTarget';
import {
  decisionByEntryId,
  isFileAccessWaiting,
  isWorkflowSuggestionWaiting,
  kettuEventByEntryId,
  normalizeKettuToolName,
  projectMcpWaits,
  stepCheckByEntryId,
  swarmReceiptByEntryId,
  unknownEntryKindByEntryId,
} from './ThreadRequestModels';
import type {
  DecisionEntry,
  FromKettuEvent,
  StepCheckData,
  SwarmReceiptEntry,
  WorkflowSuggestionItem,
} from './ThreadRequestModels';

export function decisionEntryOf(entry: ThreadEntry | undefined): DecisionEntry | undefined {
  if (entry === undefined) return undefined;
  if (entry.decision !== undefined) return entry.decision;
  return decisionByEntryId(entry.id, entry.kind, entry.text);
}

export function swarmReceiptOf(entry: ThreadEntry | undefined): SwarmReceiptEntry | undefined {
  if (entry === undefined) return undefined;
  if (entry.swarmReceipt !== undefined) return entry.swarmReceipt;
  return swarmReceiptByEntryId(entry.id, entry.kind, entry.text);
}

export function kettuEventOf(entry: ThreadEntry | undefined): FromKettuEvent | undefined {
  if (entry === undefined) return undefined;
  if (entry.kettuEvent !== undefined) return entry.kettuEvent;
  return kettuEventByEntryId(entry.id, entry.kind);
}

export function unknownEntryKindOf(entry: ThreadEntry | undefined): string | undefined {
  if (entry === undefined) return undefined;
  return unknownEntryKindByEntryId(entry.id, entry.kind, entry.text);
}

export function stepCheckDataOf(entry: ThreadEntry | undefined): StepCheckData | undefined {
  if (entry === undefined) return undefined;
  return stepCheckByEntryId(entry.id, entry.kind);
}

/** Finds the thread entry id where the Swarm receipt card anchors (latest swarm receipt or swarm tool call). */
export function findSwarmReceiptAnchor(entries: ReadonlyArray<ThreadEntry>): string | undefined {
  let latestReceiptId: string | undefined;
  let latestSwarmToolId: string | undefined;
  for (let i = 0; i < entries.length; i++) {
    const e = entries[i];
    if (swarmReceiptOf(e) !== undefined) {
      latestReceiptId = e.id;
    } else if (e.kind === 'tool' && e.tool !== undefined && e.tool.name.length > 0) {
      const short = normalizeKettuToolName(e.tool.name).toLowerCase();
      if (short === 'swarm' || short.startsWith('swarm_') || short.includes('swarm')) {
        latestSwarmToolId = e.id;
      }
    }
  }
  return latestReceiptId ?? latestSwarmToolId;
}

export type OpenRequestKind =
  | 'permission'
  | 'plan'
  | 'questions'
  | 'mcp_ask'
  | 'settings'
  | 'surface'
  | 'device'
  | 'project_mcp'
  | 'mcp_change'
  | 'bot_change'
  | 'bot_target_access'
  | 'bot_ssh_access'
  | 'bot_channel_reply'
  | 'bot_work_request'
  | 'bot_delivery'
  | 'routine_change'
  | 'ssh_access'
  | 'ssh_exec'
  | 'ssh_rollout'
  | 'project_hooks'
  | 'memory'
  | 'control'
  | 'host_request'
  | 'file_access'
  | 'publish'
  | 'report'
  | 'suggestion'
  | 'genui'
  | 'decision';

export interface OpenRequest {
  id: string;
  kind: OpenRequestKind;
  entryId: string;
  calm: boolean;
  answeredInline: boolean;
  expiresAt?: number;
  closesOnExpire: boolean;
  entry?: ThreadEntry;
  suggestion?: WorkflowSuggestionItem;
}

const RISKY_COMMAND_FRAGMENTS: string[] = [
  'rm -rf',
  'rm -r ',
  'git push --force',
  'git push -f',
  'git reset --hard',
  'sudo ',
  'mkfs',
  'dd if=',
];

export function parsePermissionRisk(value: unknown): PermissionRisk | undefined {
  if (value === 'safe' || value === 'risky' || value === 'destructive') {
    return value;
  }
  return undefined;
}

export function isRiskyPermission(toolKind?: ToolKind, command?: string): boolean {
  if (toolKind === 'delete') return true;
  if (toolKind !== 'execute') return false;
  const lower = (command ?? '').toLowerCase();
  for (let i = 0; i < RISKY_COMMAND_FRAGMENTS.length; i++) {
    if (lower.includes(RISKY_COMMAND_FRAGMENTS[i])) return true;
  }
  return false;
}

// Host risk wins when present; older hosts without risk fall back to risky + local check (never destructive).
export function permissionRiskOf(permission: PermissionRequest): PermissionRisk {
  if (permission.risk !== undefined) {
    return permission.risk;
  }
  if (permission.risky === true) {
    return 'risky';
  }
  if (isRiskyPermission(permission.toolKind, permission.command ?? permission.rawInput)) {
    return 'risky';
  }
  // Nobody can judge a command that did not arrive.
  if (permission.toolKind === 'execute' && permissionTarget(permission).missing) {
    return 'risky';
  }
  return 'safe';
}

export function isDestructivePermission(permission: PermissionRequest): boolean {
  return permission.risk === 'destructive';
}

export function batchAllowOnceOption(permission: PermissionRequest): PermissionOption | undefined {
  return permission.options.find(
    (opt: PermissionOption): boolean => opt.kind === 'allow_once' && opt.takesNote !== true,
  );
}

export function batchDenyOption(permission: PermissionRequest): PermissionOption | undefined {
  const rejectOnce = permission.options.find(
    (opt: PermissionOption): boolean => opt.kind === 'reject_once' && opt.takesNote !== true,
  );
  if (rejectOnce !== undefined) return rejectOnce;
  return permission.options.find(
    (opt: PermissionOption): boolean => !permissionAllows(opt.kind) && opt.takesNote !== true,
  );
}

export function isBatchSafePermission(req: OpenRequest): boolean {
  if (req.kind !== 'permission') return false;
  const perm = req.entry?.permission;
  if (perm === undefined || perm.plan !== undefined || perm.elicitation !== undefined) return false;
  // A row of the list shows one line, so only a request that fits it whole is answered from there.
  if (permissionRiskOf(perm) !== 'safe' || !permissionFitsLine(perm)) return false;
  return batchAllowOnceOption(perm) !== undefined && batchDenyOption(perm) !== undefined;
}

/** From this step of the text size on, a line that wraps needs the room of the button beside it. */
const LARGE_TEXT_INDEX: number = 4;

/** Whether "Reply instead" stands below the buttons of a session rather than beside the line above them. */
export function replyStandsBelow(requests: number, expires: boolean, lineWraps: boolean, textSizeIndex: number): boolean {
  return requests > 1 || expires || (lineWraps && textSizeIndex >= LARGE_TEXT_INDEX);
}

export function relativeDisplayPath(path: string, folder?: string): string {
  const trimmed = path.trim();
  if (trimmed.length === 0) return '';
  if (folder === undefined || folder.length === 0) return trimmed;
  const normFolder = folder.replace(/[\\/]+$/, '');
  if (normFolder.length === 0) return trimmed;
  if (trimmed.startsWith(normFolder + '/') || trimmed.startsWith(normFolder + '\\')) {
    return trimmed.substring(normFolder.length + 1);
  }
  return trimmed;
}

export function permissionAllows(kind?: string): boolean {
  if (kind === undefined) return false;
  return kind === 'allow_once' || kind === 'allow_always';
}

/** How a request ended. An answer of a kind this app does not know is `unknown`, never `allowed`. */
export type RequestVerdict = 'allowed' | 'denied' | 'cancelled' | 'withdrawn' | 'unknown';

/**
 * How an answered request ended, by the kind the computer sends with the answer. It sends no options any
 * more by then; one that is still here is asked only when the answer came without its kind.
 */
export function requestVerdict(request: PermissionRequest): RequestVerdict {
  const kind = request.resultKind ??
    request.options.find((opt: PermissionOption): boolean => opt.optionId === request.resolvedOptionId)?.kind;
  if (permissionAllows(kind)) return 'allowed';
  if (kind === 'reject_once' || kind === 'reject_always') return 'denied';
  if (kind === 'cancelled' || kind === 'withdrawn') return kind;
  return 'unknown';
}

/** The options in the agent's order, except that one that rejects for good never comes before one that rejects once. */
export function rejectOnceFirst(options: PermissionOption[]): PermissionOption[] {
  const rejects = options.filter((opt: PermissionOption): boolean => !permissionAllows(opt.kind));
  const ordered = rejects.filter((opt: PermissionOption): boolean => opt.kind !== 'reject_always')
    .concat(rejects.filter((opt: PermissionOption): boolean => opt.kind === 'reject_always'));
  let next = 0;
  return options.map((opt: PermissionOption): PermissionOption => permissionAllows(opt.kind) ? opt : ordered[next++]);
}

export function isBypassModeOption(option: PermissionOption): boolean {
  const idLower = option.optionId.toLowerCase();
  const labelLower = option.label.toLowerCase();
  return idLower.includes('bypass') || idLower.includes('full_access') || idLower.includes('fullaccess') ||
    labelLower.includes('full access') || labelLower.includes('bypass');
}

export function planBuildOptions(options: PermissionOption[]): PermissionOption[] {
  return options.filter((opt: PermissionOption): boolean =>
    permissionAllows(opt.kind) && opt.takesNote !== true && !isBypassModeOption(opt));
}

export function planFeedbackOption(options: PermissionOption[]): PermissionOption | undefined {
  return options.find((opt: PermissionOption): boolean => opt.takesNote === true) ??
    options.find((opt: PermissionOption): boolean => !permissionAllows(opt.kind));
}

export function preferredPlanOptionId(options: PermissionOption[]): string {
  const buildOpts = planBuildOptions(options);
  const preferred = buildOpts.find((opt: PermissionOption): boolean => opt.preferred === true);
  if (preferred !== undefined) return preferred.optionId;
  return buildOpts[0]?.optionId ?? '';
}

export function isGlobalMemoryEntry(entry: ThreadEntry): boolean {
  return entry.kind === 'memory' && entry.memoryWrite?.layer === 'global';
}

export function isProposedMemoryEntry(entry: ThreadEntry): boolean {
  return entry.kind === 'memory' && entry.memoryWrite !== undefined &&
    (entry.memoryWrite.layer === 'global' || entry.memoryWrite.layer === 'bot') &&
    entry.memoryWrite.status === 'proposed';
}

export function openRequestFromEntry(entry: ThreadEntry): OpenRequest | undefined {
  if (entry.kind === 'permission' && entry.permission !== undefined && entry.permission.resolvedOptionId === undefined) {
    const perm = entry.permission;
    if (perm.elicitation !== undefined) {
      if (perm.elicitation.kind === 'form') {
        return {
          id: entry.id,
          kind: 'mcp_ask',
          entryId: entry.id,
          calm: false,
          answeredInline: true,
          closesOnExpire: false,
          entry,
        };
      }
      if (perm.elicitation.kind === 'url') {
        return {
          id: entry.id,
          kind: 'mcp_ask',
          entryId: entry.id,
          calm: false,
          answeredInline: false,
          closesOnExpire: false,
          entry,
        };
      }
    }
    if (perm.plan !== undefined) {
      return {
        id: entry.id,
        kind: 'plan',
        entryId: entry.id,
        calm: false,
        answeredInline: false,
        closesOnExpire: false,
        entry,
      };
    }
    return {
      id: entry.id,
      kind: 'permission',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'elicitation' && entry.permission !== undefined && entry.permission.resolvedOptionId === undefined) {
    const isForm = entry.permission.elicitation?.kind === 'form';
    return {
      id: entry.id,
      kind: 'mcp_ask',
      entryId: entry.id,
      calm: false,
      answeredInline: isForm,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'question' && entry.question !== undefined && !entry.question.submitted) {
    // Questions are always answered directly inline in the session thread (matching iOS answeredInlineInSession).
    return {
      id: entry.id,
      kind: 'questions',
      entryId: entry.id,
      calm: false,
      answeredInline: true,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'settings_change' && entry.settingsChange !== undefined &&
    entry.settingsChange.asked && entry.settingsChange.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'settings',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.settingsChange.expiresAt,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'surface_access' && entry.surfaceAccess !== undefined && entry.surfaceAccess.decision === undefined) {
    return {
      id: entry.id,
      kind: 'surface',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.surfaceAccess.expiresAt,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'device_access' && entry.deviceAccess !== undefined && entry.deviceAccess.decision === undefined) {
    return {
      id: entry.id,
      kind: 'device',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.deviceAccess.expiresAt,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'project_mcp' && entry.projectMcp !== undefined && projectMcpWaits(entry.projectMcp)) {
    return {
      id: entry.id,
      kind: 'project_mcp',
      entryId: entry.id,
      calm: true,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'mcp_change' && entry.mcpChange !== undefined && entry.mcpChange.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'mcp_change',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.mcpChange.expiresAt > 0 ? entry.mcpChange.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'bot_change' && entry.botChange !== undefined && entry.botChange.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'bot_change',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.botChange.expiresAt > 0 ? entry.botChange.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'bot_target_access' && entry.botTargetAccess !== undefined &&
    entry.botTargetAccess.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'bot_target_access',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.botTargetAccess.expiresAt > 0 ? entry.botTargetAccess.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'bot_ssh_access' && entry.botSshAccess !== undefined &&
    entry.botSshAccess.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'bot_ssh_access',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.botSshAccess.expiresAt > 0 ? entry.botSshAccess.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'bot_channel_reply' && entry.botChannelReply !== undefined &&
    entry.botChannelReply.state === 'waiting') {
    return {
      id: entry.id,
      kind: 'bot_channel_reply',
      entryId: entry.id,
      calm: false,
      answeredInline: true,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'bot_work_request' && entry.botWorkRequest !== undefined &&
    botWorkRequestWaits(entry.botWorkRequest)) {
    return {
      id: entry.id,
      kind: 'bot_work_request',
      entryId: entry.id,
      calm: false,
      answeredInline: true,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'bot_delivery' && entry.botDelivery !== undefined &&
    botDeliveryAwaitsAction(entry.botDelivery.delivery)) {
    return {
      id: entry.id,
      kind: 'bot_delivery',
      entryId: entry.id,
      calm: false,
      answeredInline: true,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'routine_change' && entry.routineChange !== undefined && entry.routineChange.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'routine_change',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.routineChange.expiresAt > 0 ? entry.routineChange.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'ssh_access' && entry.sshAccess !== undefined && entry.sshAccess.outcome === null) {
    return {
      id: entry.id,
      kind: 'ssh_access',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.sshAccess.expiresAt > 0 ? entry.sshAccess.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'ssh_exec' && entry.sshExec !== undefined && entry.sshExec.phase === 'pending_exec') {
    return {
      id: entry.id,
      kind: 'ssh_exec',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.sshExec.expiresAt !== null && entry.sshExec.expiresAt > 0 ? entry.sshExec.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'ssh_exec' && entry.sshExec !== undefined && entry.sshExec.phase === 'pending_rollout') {
    return {
      id: `${entry.id}:rollout`,
      kind: 'ssh_rollout',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.sshExec.expiresAt !== null && entry.sshExec.expiresAt > 0 ? entry.sshExec.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  if (entry.kind === 'project_hooks' && entry.projectHooks !== undefined && entry.projectHooks.decision === undefined) {
    return {
      id: entry.id,
      kind: 'project_hooks',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'memory' && entry.memoryWrite !== undefined &&
    (entry.memoryWrite.layer === 'global' || entry.memoryWrite.layer === 'bot') &&
    entry.memoryWrite.status === 'proposed') {
    return {
      id: entry.id,
      kind: 'memory',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'control_ask' && entry.controlAsk !== undefined && entry.controlAsk.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'control',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'host_request' && entry.hostRequest !== undefined && entry.hostRequest.answer === undefined) {
    return {
      id: entry.id,
      kind: 'host_request',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: entry.hostRequest.expiresAt,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'file_access' && isFileAccessWaiting(entry.fileAccess)) {
    return {
      id: entry.id,
      kind: 'file_access',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'market_publish' && entry.marketPublish !== undefined && entry.marketPublish.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'publish',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'problem_report' && entry.problemReport !== undefined && entry.problemReport.outcome === undefined) {
    return {
      id: entry.id,
      kind: 'report',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      closesOnExpire: false,
      entry,
    };
  }
  if (entry.kind === 'genui' && entry.genUi !== undefined && entry.genUi.status === 'waiting') {
    return {
      id: entry.id,
      kind: 'genui',
      entryId: entry.id,
      calm: false,
      answeredInline: true,
      expiresAt: entry.genUi.expiresAt,
      closesOnExpire: true,
      entry,
    };
  }
  const decision = decisionEntryOf(entry);
  if (decision !== undefined && decision.status === 'waiting' && decision.blocking !== false) {
    return {
      id: entry.id,
      kind: 'decision',
      entryId: entry.id,
      calm: false,
      answeredInline: false,
      expiresAt: decision.expiresAt !== undefined && decision.expiresAt > 0 ? decision.expiresAt : undefined,
      closesOnExpire: true,
      entry,
    };
  }
  return undefined;
}

export function waitingOpenRequests(
  entries: ThreadEntry[],
  suggestions: WorkflowSuggestionItem[] = [],
): OpenRequest[] {
  const byId = new Map<string, WorkflowSuggestionItem>();
  for (let i = 0; i < suggestions.length; i++) {
    const s = suggestions[i];
    if (isWorkflowSuggestionWaiting(s)) byId.set(s.id, s);
  }
  // A user message sent after a workflow suggestion suppresses that suggestion from the dock, matching iOS.
  const activeSuggestionByEntry = new Map<string, WorkflowSuggestionItem>();
  if (byId.size > 0) {
    for (let i = 0; i < entries.length; i++) {
      const entry = entries[i];
      if (entry.kind === 'user') {
        activeSuggestionByEntry.clear();
      } else if (entry.workflowSuggestionId !== undefined) {
        const card = byId.get(entry.workflowSuggestionId);
        if (card !== undefined) activeSuggestionByEntry.set(entry.id, card);
      }
    }
  }
  const out: OpenRequest[] = [];
  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    const suggestion = activeSuggestionByEntry.get(entry.id);
    if (suggestion !== undefined) {
      out.push({
        id: suggestion.id,
        kind: 'suggestion',
        entryId: entry.id,
        calm: suggestion.answer.kind === 'starting',
        answeredInline: false,
        closesOnExpire: false,
        entry,
        suggestion,
      });
      continue;
    }
    const req = openRequestFromEntry(entry);
    if (req !== undefined) out.push(req);
  }
  return out;
}

export function dockOpenRequests(
  entries: ThreadEntry[],
  suggestions: WorkflowSuggestionItem[] = [],
): OpenRequest[] {
  return waitingOpenRequests(entries, suggestions).filter((req: OpenRequest): boolean => !req.answeredInline);
}

export function formatCountdown(expiresAt: number, now: number): string {
  const remainingSec = Math.max(0, Math.ceil((expiresAt - now) / 1000));
  const mins = Math.floor(remainingSec / 60);
  const secs = remainingSec % 60;
  return `${mins}:${secs < 10 ? '0' : ''}${secs}`;
}

/** 判断会话条目中是否存在已授予且未撤销的托管 SSH 访问租约（用于按需拉取活跃租约列表）。 */
export function threadHasGrantedSshLease(entries: ThreadEntry[]): boolean {
  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    if (entry.kind === 'ssh_access' && entry.sshAccess !== undefined) {
      const outcome = entry.sshAccess.outcome;
      if (outcome !== null && outcome.kind === 'granted' && outcome.revoked !== true) {
        return true;
      }
    }
  }
  return false;
}

/** Whether `sentTo`, the id an answer is sent with, belongs to this request. */
export function requestTakes(request: OpenRequest, sentTo: string): boolean {
  if (sentTo.length === 0) return false;
  const entry = request.entry;
  return [
    request.id, request.entryId, entry?.permission?.requestId, entry?.question?.requestId,
    entry?.botChannelReply?.replyId, entry?.botWorkRequest?.permission?.requestId, entry?.botDelivery?.requestId,
  ].includes(sentTo);
}
