// Pure TypeScript wire decoders & encoders for Kettu Routines RPCs, live events, and thread cards.
// Mirrors KettuKit/RoutineTypes.swift, Schedule.swift, and HostClient+Routines.swift.

import type {
  PermissionScope,
  Routine,
  RoutineChangeAction,
  RoutineChangeCardFields,
  RoutineChangeEntry,
  RoutineChangeOutcome,
  RoutineChanges,
  RoutineDraft,
  RoutineList,
  RoutineListProblem,
  RoutineOption,
  RoutinePause,
  RoutineRef,
  RoutineRun,
  RoutineRunError,
  RoutineTrigger,
  RoutineUnseen,
  RunPage,
  Schedule,
  SessionTokenTotals,
} from '../../../../../kettu_kit/src/main/ets/index';
function defaultRoutineSchedule(): Schedule {
  return { kind: 'weekly', days: [1, 2, 3, 4, 5], time: '09:00' };
}
import { parsePermissionScope } from './BotProtocol';
import { parseFromDevice } from './RequestProtocol';

type WireObj = Record<string, unknown>;

function asObj(value: unknown): WireObj | undefined {
  return value !== null && typeof value === 'object' && !Array.isArray(value) ? value as WireObj : undefined;
}

function asArr(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function str(value: unknown, fallback: string = ''): string {
  return typeof value === 'string' ? value : fallback;
}

function optStr(value: unknown): string | undefined {
  return typeof value === 'string' ? value : undefined;
}

function num(value: unknown, fallback: number = 0): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
}

function optNum(value: unknown): number | undefined {
  return typeof value === 'number' && Number.isFinite(value) ? value : undefined;
}

function bool(value: unknown, fallback: boolean = false): boolean {
  return typeof value === 'boolean' ? value : fallback;
}

function optBool(value: unknown): boolean | undefined {
  return typeof value === 'boolean' ? value : undefined;
}

function strArray(value: unknown): string[] {
  const out: string[] = [];
  for (const item of asArr(value)) {
    if (typeof item === 'string') out.push(item);
  }
  return out;
}

function numArray(value: unknown): number[] {
  const out: number[] = [];
  for (const item of asArr(value)) {
    if (typeof item === 'number' && Number.isFinite(item)) out.push(Math.trunc(item));
  }
  return out;
}

// MARK: Schedule wire codec

export function parseSchedule(value: unknown): Schedule {
  const raw = asObj(value);
  if (raw === undefined) return defaultRoutineSchedule();
  const kind = str(raw.kind);
  if (kind === 'once') {
    return { kind: 'once', at: str(raw.at) };
  }
  if (kind === 'every') {
    return { kind: 'every', minutes: Math.trunc(num(raw.minutes, 60)), from: num(raw.from, 0) };
  }
  if (kind === 'weekly') {
    return { kind: 'weekly', days: numArray(raw.days), time: str(raw.time, '09:00') };
  }
  if (kind === 'cron') {
    return { kind: 'cron', expression: str(raw.expression) };
  }
  return { kind: 'unknown', rawKind: kind };
}

export function encodeSchedule(schedule: Schedule): WireObj {
  if (schedule.kind === 'once') {
    return { kind: 'once', at: schedule.at };
  }
  if (schedule.kind === 'every') {
    return { kind: 'every', minutes: schedule.minutes, from: schedule.from };
  }
  if (schedule.kind === 'weekly') {
    return { kind: 'weekly', days: schedule.days.slice(), time: schedule.time };
  }
  if (schedule.kind === 'cron') {
    return { kind: 'cron', expression: schedule.expression };
  }
  return { kind: schedule.rawKind };
}

function encodeTrigger(schedule: Schedule): WireObj {
  return { kind: 'schedule', schedule: encodeSchedule(schedule) };
}

function encodeScope(scope: PermissionScope): WireObj {
  return { level: scope.level, web: scope.web };
}

function parseRoutineOptions(value: unknown): RoutineOption[] {
  const out: RoutineOption[] = [];
  for (const item of asArr(value)) {
    const raw = asObj(item);
    if (raw === undefined) continue;
    const id = str(raw.id);
    if (id.length === 0) continue;
    if (typeof raw.value === 'string' || typeof raw.value === 'boolean') {
      out.push({ id, value: raw.value });
    }
  }
  return out;
}

function encodeRoutineOptions(options: RoutineOption[]): WireObj[] {
  return options.map((opt: RoutineOption): WireObj => ({ id: opt.id, value: opt.value }));
}

// MARK: RoutineRef, RoutineRun, Routine, RoutineList, RunPage

export function parseRoutineRef(value: unknown): RoutineRef | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const routineId = str(raw.routineId);
  const runId = str(raw.runId);
  if (routineId.length === 0 || runId.length === 0) return undefined;
  const ref: RoutineRef = {
    routineId,
    runId,
    trigger: str(raw.trigger, 'schedule'),
  };
  const scheduledFor = optNum(raw.scheduledFor);
  if (scheduledFor !== undefined) ref.scheduledFor = scheduledFor;
  return ref;
}

function parseTokenTotals(value: unknown): SessionTokenTotals | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const input = optNum(raw.input);
  const output = optNum(raw.output);
  if (input === undefined || output === undefined) return undefined;
  const out: SessionTokenTotals = { input, output };
  const cacheRead = optNum(raw.cacheRead);
  const cacheWrite = optNum(raw.cacheWrite);
  if (cacheRead !== undefined) out.cacheRead = cacheRead;
  if (cacheWrite !== undefined) out.cacheWrite = cacheWrite;
  return out;
}

export function parseRoutineRun(value: unknown): RoutineRun | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const routineId = str(raw.routineId);
  if (id.length === 0 || routineId.length === 0) return undefined;
  let error: RoutineRunError | undefined;
  const rawErr = asObj(raw.error);
  if (rawErr !== undefined) {
    const msg = str(rawErr.message);
    if (msg.length > 0) {
      error = { message: msg };
      const detail = optStr(rawErr.detail);
      if (detail !== undefined) error.detail = detail;
    }
  }
  const run: RoutineRun = {
    id,
    routineId,
    trigger: str(raw.trigger, 'schedule'),
    count: Math.max(1, Math.trunc(num(raw.count, 1))),
    status: str(raw.status, 'queued'),
    workingMs: num(raw.workingMs, 0),
    changedFiles: strArray(raw.changedFiles),
    seen: bool(raw.seen, true),
  };
  const scheduledFor = optNum(raw.scheduledFor);
  if (scheduledFor !== undefined) run.scheduledFor = scheduledFor;
  const reason = optStr(raw.reason);
  if (reason !== undefined) run.reason = reason;
  const sessionId = optStr(raw.sessionId);
  if (sessionId !== undefined) run.sessionId = sessionId;
  const startedAt = optNum(raw.startedAt);
  if (startedAt !== undefined) run.startedAt = startedAt;
  const endedAt = optNum(raw.endedAt);
  if (endedAt !== undefined) run.endedAt = endedAt;
  const stopReason = optStr(raw.stopReason);
  if (stopReason !== undefined) run.stopReason = stopReason;
  if (error !== undefined) run.error = error;
  const output = optStr(raw.output);
  if (output !== undefined) run.output = output;
  const usage = parseTokenTotals(raw.usage);
  if (usage !== undefined) run.usage = usage;
  return run;
}

function parseRoutinePause(value: unknown): RoutinePause | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const agentId = str(raw.agentId);
  const win = str(raw.window);
  if (agentId.length === 0 && win.length === 0) return undefined;
  const pause: RoutinePause = { agentId, window: win };
  const usedPercent = optNum(raw.usedPercent);
  if (usedPercent !== undefined) pause.usedPercent = usedPercent;
  const resetsAt = optNum(raw.resetsAt);
  if (resetsAt !== undefined) pause.resetsAt = resetsAt;
  return pause;
}

function parseRoutineUnseen(value: unknown): RoutineUnseen {
  const raw = asObj(value);
  if (raw === undefined) return { failed: 0, ended: 0 };
  return {
    failed: Math.max(0, Math.trunc(num(raw.failed, 0))),
    ended: Math.max(0, Math.trunc(num(raw.ended, 0))),
  };
}

export function parseRoutine(value: unknown, hostId: string): Routine | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  if (id.length === 0) return undefined;
  const rawTrigger = asObj(raw.trigger);
  const trigger: RoutineTrigger = {
    kind: str(rawTrigger?.kind, 'schedule'),
    schedule: parseSchedule(rawTrigger?.schedule),
  };
  const routine: Routine = {
    id,
    hostId,
    name: str(raw.name),
    prompt: str(raw.prompt),
    agentId: str(raw.agentId, 'claude-code'),
    options: parseRoutineOptions(raw.options),
    trigger,
    scope: parsePermissionScope(raw.scope),
    timeLimitMinutes: Math.max(1, Math.trunc(num(raw.timeLimitMinutes, 60))),
    enabled: bool(raw.enabled, false),
    createdAt: num(raw.createdAt, 0),
    updatedAt: num(raw.updatedAt, 0),
    checkedThrough: num(raw.checkedThrough, 0),
    state: str(raw.state, bool(raw.enabled, false) ? 'on' : 'off'),
    unseen: parseRoutineUnseen(raw.unseen),
    sessions: Math.max(0, Math.trunc(num(raw.sessions, 0))),
  };
  const projectPath = optStr(raw.projectPath);
  if (projectPath !== undefined && projectPath.length > 0) routine.projectPath = projectPath;
  const botId = optStr(raw.botId);
  if (botId !== undefined && botId.length > 0) routine.botId = botId;
  const nextRunAt = optNum(raw.nextRunAt);
  if (nextRunAt !== undefined) routine.nextRunAt = nextRunAt;
  const pause = parseRoutinePause(raw.pause);
  if (pause !== undefined) routine.pause = pause;
  const activeRun = parseRoutineRun(raw.activeRun);
  if (activeRun !== undefined) routine.activeRun = activeRun;
  const lastRun = parseRoutineRun(raw.lastRun);
  if (lastRun !== undefined) routine.lastRun = lastRun;
  return routine;
}

export function parseRoutineList(value: unknown, hostId: string): RoutineList {
  const raw = asObj(value);
  if (raw === undefined) return { routines: [] };
  const routines: Routine[] = [];
  for (const item of asArr(raw.routines)) {
    const parsed = parseRoutine(item, hostId);
    if (parsed !== undefined) routines.push(parsed);
  }
  let problem: RoutineListProblem | undefined;
  const rawProb = asObj(raw.problem);
  if (rawProb !== undefined) {
    const reason = str(rawProb.reason);
    if (reason.length > 0) {
      problem = { reason };
      const backup = optStr(rawProb.backup);
      if (backup !== undefined) problem.backup = backup;
    }
  }
  return problem !== undefined ? { routines, problem } : { routines };
}

export function parseRunPage(value: unknown): RunPage {
  const raw = asObj(value);
  if (raw === undefined) return { runs: [] };
  const runs: RoutineRun[] = [];
  for (const item of asArr(raw.runs)) {
    const parsed = parseRoutineRun(item);
    if (parsed !== undefined) runs.push(parsed);
  }
  const older = optNum(raw.older);
  return older !== undefined ? { runs, older } : { runs };
}

// MARK: Draft & Changes encoders

export function encodeRoutineDraft(draft: RoutineDraft): WireObj {
  return {
    name: draft.name,
    prompt: draft.prompt,
    agentId: draft.agentId,
    projectPath: draft.projectPath !== undefined && draft.projectPath.length > 0 ? draft.projectPath : null,
    options: encodeRoutineOptions(draft.options),
    trigger: encodeTrigger(draft.schedule),
    scope: encodeScope(draft.scope),
    timeLimitMinutes: draft.timeLimitMinutes,
  };
}

export function encodeRoutineChanges(changes: RoutineChanges): WireObj {
  const out: WireObj = {};
  if (changes.name !== undefined) out.name = changes.name;
  if (changes.prompt !== undefined) out.prompt = changes.prompt;
  if (changes.agentId !== undefined) out.agentId = changes.agentId;
  if (changes.projectPath !== undefined) {
    out.projectPath = changes.projectPath !== null && changes.projectPath.length > 0 ? changes.projectPath : null;
  }
  if (changes.options !== undefined) out.options = encodeRoutineOptions(changes.options);
  if (changes.schedule !== undefined) out.trigger = encodeTrigger(changes.schedule);
  if (changes.scope !== undefined) out.scope = encodeScope(changes.scope);
  if (changes.timeLimitMinutes !== undefined) out.timeLimitMinutes = changes.timeLimitMinutes;
  if (changes.enabled !== undefined) out.enabled = changes.enabled;
  return out;
}

// MARK: routine_change thread entry decoder

function parseRoutineChangeAction(value: unknown): RoutineChangeAction | undefined {
  const s = str(value);
  if (s === 'create' || s === 'update' || s === 'delete' || s === 'run') return s;
  return undefined;
}

function parseCardFields(value: unknown): RoutineChangeCardFields | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const fields: RoutineChangeCardFields = {
    name: str(raw.name),
    prompt: str(raw.prompt),
    schedule: parseSchedule(raw.schedule),
    agentId: str(raw.agentId, 'claude-code'),
    scope: parsePermissionScope(raw.scope),
    timeLimitMinutes: Math.max(1, Math.trunc(num(raw.timeLimitMinutes, 60))),
    enabled: bool(raw.enabled, true),
  };
  const projectPath = optStr(raw.projectPath);
  if (projectPath !== undefined && projectPath.length > 0) fields.projectPath = projectPath;
  const model = optStr(raw.model);
  if (model !== undefined && model.length > 0) fields.model = model;
  const effort = optStr(raw.effort);
  if (effort !== undefined && effort.length > 0) fields.effort = effort;
  const permissionMode = optStr(raw.permissionMode);
  if (permissionMode !== undefined && permissionMode.length > 0) fields.permissionMode = permissionMode;
  const allowSubsessions = optBool(raw.allowSubsessions);
  if (allowSubsessions !== undefined) fields.allowSubsessions = allowSubsessions;
  return fields;
}

function parseRoutineChangeOutcome(value: unknown, fallbackRoutineId?: string): RoutineChangeOutcome | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const kind = str(raw.kind);
  if (kind === 'done') {
    const routineId = optStr(raw.routineId) ?? fallbackRoutineId ?? '';
    return { kind: 'done', routineId };
  }
  if (kind === 'declined' || kind === 'expired' || kind === 'ended') {
    return { kind };
  }
  if (kind === 'failed') {
    return { kind: 'failed', message: str(raw.message) };
  }
  return undefined;
}

export function parseRoutineChangeEntry(value: unknown): RoutineChangeEntry | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const action = parseRoutineChangeAction(raw.action);
  const routine = parseCardFields(raw.routine);
  if (id.length === 0 || action === undefined || routine === undefined) return undefined;
  const routineId = optStr(raw.routineId);
  const entry: RoutineChangeEntry = {
    id,
    action,
    routine,
    expiresAt: num(raw.expiresAt, 0),
  };
  if (routineId !== undefined && routineId.length > 0) entry.routineId = routineId;
  const before = parseCardFields(raw.before);
  if (before !== undefined) entry.before = before;
  const sessions = optNum(raw.sessions);
  if (sessions !== undefined) entry.sessions = Math.max(0, Math.trunc(sessions));
  const outcome = parseRoutineChangeOutcome(raw.outcome, routineId);
  if (outcome !== undefined) entry.outcome = outcome;
  const device = parseFromDevice(raw.device);
  if (device !== undefined) entry.device = device;
  const after = optStr(raw.after);
  if (after !== undefined) entry.after = after;
  return entry;
}
