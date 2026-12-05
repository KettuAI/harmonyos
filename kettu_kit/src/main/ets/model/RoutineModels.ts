// Domain models and pure helpers for Kettu Routines.
// 1:1 ArkTS-strict port of Kettu for iOS KettuKit/RoutineTypes.swift.
// Field names match the host JSON contract; times are milliseconds since 1970.

import type { PermissionScope, PermissionScopeLevel } from './BotModels';
import type { SessionTokenTotals } from './DomainModels';
import type { FromDevice } from './ThreadRequestModels';
import type { Schedule } from './RoutineSchedule';
import { standardSchedule } from './RoutineSchedule';

export type RunTrigger = 'schedule' | 'catch-up' | 'manual' | string;

export type RunStatus =
  | 'queued'
  | 'starting'
  | 'running'
  | 'waiting'
  | 'succeeded'
  | 'failed'
  | 'timed_out'
  | 'cancelled'
  | 'interrupted'
  | 'skipped'
  | string;

export function isRunStatusActive(status: RunStatus): boolean {
  return status === 'queued' || status === 'starting' || status === 'running' || status === 'waiting';
}

export function isRunStatusFailed(status: RunStatus): boolean {
  return status === 'failed' || status === 'timed_out';
}

export interface RoutineOption {
  id: string;
  value: string | boolean;
}

/** The routine run a session is: which routine sent its prompt, and when it was due. */
export interface RoutineRef {
  routineId: string;
  runId: string;
  trigger: RunTrigger;
  /** The scheduled time it stands for; undefined for Run now. */
  scheduledFor?: number;
}

export interface RoutineTrigger {
  kind: string;
  schedule: Schedule;
}

export interface RoutineRunError {
  message: string;
  detail?: string;
}

export interface RoutineRun {
  id: string;
  routineId: string;
  trigger: RunTrigger;
  scheduledFor?: number;
  /** Scheduled times it stands for: more than 1 for a catch-up or merged skips. */
  count: number;
  status: RunStatus;
  /** Why it was skipped: "overlap" or "plan_limit". */
  reason?: string;
  /** undefined for a skip, and once the session is deleted or removed. */
  sessionId?: string;
  startedAt?: number;
  endedAt?: number;
  /** Time working, without the time waiting for approval. */
  workingMs: number;
  stopReason?: string;
  error?: RoutineRunError;
  output?: string;
  usage?: SessionTokenTotals;
  changedFiles: string[];
  seen: boolean;
}

/** When it was due, or when it started for Run now. */
export function routineRunTime(run: RoutineRun): number | undefined {
  return run.trigger === 'manual' ? run.startedAt : (run.scheduledFor ?? run.startedAt);
}

export type RoutineState = 'on' | 'off' | 'done' | 'paused' | string;

export interface RoutinePause {
  agentId: string;
  window: string;
  usedPercent?: number;
  resetsAt?: number;
}

export interface RoutineUnseen {
  failed: number;
  ended: number;
}

export interface Routine {
  id: string;
  hostId: string;
  name: string;
  prompt: string;
  agentId: string;
  /** undefined: the routine's own scratch folder. */
  projectPath?: string;
  botId?: string;
  options: RoutineOption[];
  trigger: RoutineTrigger;
  scope: PermissionScope;
  timeLimitMinutes: number;
  enabled: boolean;
  createdAt: number;
  updatedAt: number;
  checkedThrough: number;
  state: RoutineState;
  nextRunAt?: number;
  pause?: RoutinePause;
  activeRun?: RoutineRun;
  lastRun?: RoutineRun;
  unseen: RoutineUnseen;
  /** Runs that still have a session, for the delete confirmation. */
  sessions: number;
}

export const ROUTINE_TIME_LIMITS: number[] = [15, 30, 60, 120, 240];
export const ROUTINE_KEPT_RUN_SESSIONS: number = 100;
export const ROUTINE_WORKING_RUNS: number = 2;
/** Only these harnesses can be held to a routine's permission scope. */
export const ROUTINE_AGENTS: string[] = ['claude-code', 'codex'];

export function routineHarness(agentId: string): string {
  const lower = agentId.toLowerCase();
  if (lower.startsWith('claude')) return 'claude-code';
  if (lower.startsWith('codex')) return 'codex';
  const slash = agentId.indexOf(':');
  return slash > 0 ? agentId.slice(0, slash) : agentId;
}

export function isRoutineAgentSupported(agentId: string): boolean {
  const h = routineHarness(agentId);
  return ROUTINE_AGENTS.includes(h);
}

export type RoutineActivityKind =
  | 'waiting'
  | 'starting'
  | 'running'
  | 'queued'
  | 'off'
  | 'done'
  | 'paused'
  | 'next'
  | 'on';

export interface RoutineActivity {
  kind: RoutineActivityKind;
  since?: number;
  at?: number;
  pause?: RoutinePause;
}

/** What a routine is doing, by the priority its row and page show: its run first. */
export function routineActivity(routine: Routine): RoutineActivity {
  const run = routine.activeRun;
  if (run !== undefined) {
    if (run.status === 'waiting') {
      const since = run.startedAt !== undefined ? run.startedAt + run.workingMs : undefined;
      return { kind: 'waiting', since };
    }
    if (run.status === 'starting') return { kind: 'starting' };
    if (run.status === 'running') return { kind: 'running', since: run.startedAt };
    if (run.status === 'queued') return { kind: 'queued' };
  }
  if (routine.state === 'off') return { kind: 'off' };
  if (routine.state === 'done') return { kind: 'done' };
  if (routine.state === 'paused') return { kind: 'paused', pause: routine.pause };
  if (routine.nextRunAt !== undefined) return { kind: 'next', at: routine.nextRunAt };
  return { kind: 'on' };
}

export type RoutineRowStatusKind =
  | 'waiting'
  | 'starting'
  | 'queued'
  | 'running'
  | 'failed'
  | 'paused'
  | 'next'
  | 'last';

export interface RoutineRowStatus {
  kind: RoutineRowStatusKind;
  since?: number;
  at?: number;
  reached?: boolean;
}

/** The one thing a routine's row says about it, the most pressing first. */
export function routineRowStatus(routine: Routine): RoutineRowStatus {
  const act = routineActivity(routine);
  if (act.kind === 'waiting') return { kind: 'waiting', since: act.since };
  if (act.kind === 'starting') return { kind: 'starting' };
  if (act.kind === 'queued') return { kind: 'queued' };
  if (act.kind === 'running') return { kind: 'running', since: act.since };
  if (routine.unseen.failed > 0) {
    return { kind: 'failed', at: routine.lastRun !== undefined ? routineRunTime(routine.lastRun) : undefined };
  }
  if (act.kind === 'paused') {
    return { kind: 'paused', reached: act.pause !== undefined && act.pause.usedPercent === undefined };
  }
  if (act.kind === 'next') return { kind: 'next', at: act.at };
  return { kind: 'last', at: routine.lastRun !== undefined ? routineRunTime(routine.lastRun) : undefined };
}

function routineUrgency(routine: Routine): number {
  const st = routine.activeRun?.status;
  if (st === 'waiting') return 0;
  if (st === 'starting' || st === 'running' || st === 'queued') return 1;
  return 2;
}

/** The routine that runs next among these: one that is on, with the soonest next run. */
export function routineNext(routines: Routine[]): Routine | undefined {
  let best: Routine | undefined = undefined;
  for (let i = 0; i < routines.length; i++) {
    const r = routines[i];
    if (!r.enabled || r.state !== 'on' || r.nextRunAt === undefined) continue;
    if (best === undefined) {
      best = r;
      continue;
    }
    const rAt = r.nextRunAt;
    const bAt = best.nextRunAt ?? Number.POSITIVE_INFINITY;
    if (rAt < bAt || (rAt === bAt && r.name < best.name)) {
      best = r;
    }
  }
  return best;
}

/** The routines under On: waiting and working ones first, then by their next run, then name. */
export function routinesOn(routines: Routine[]): Routine[] {
  return routines
    .filter((r: Routine): boolean => r.state !== 'off' && r.state !== 'done')
    .sort((a: Routine, b: Routine): number => {
      const ua = routineUrgency(a);
      const ub = routineUrgency(b);
      if (ua !== ub) return ua - ub;
      const na = a.nextRunAt ?? Number.POSITIVE_INFINITY;
      const nb = b.nextRunAt ?? Number.POSITIVE_INFINITY;
      if (na !== nb) return na - nb;
      return a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: 'base' });
    });
}

/** The routines under Off, by name, with done one-time routines last. */
export function routinesOff(routines: Routine[]): Routine[] {
  return routines
    .filter((r: Routine): boolean => r.state === 'off' || r.state === 'done')
    .sort((a: Routine, b: Routine): number => {
      const da = a.state === 'done' ? 1 : 0;
      const db = b.state === 'done' ? 1 : 0;
      if (da !== db) return da - db;
      return a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: 'base' });
    });
}

export interface RoutineListProblem {
  reason: string;
  backup?: string;
}

export interface RoutineList {
  routines: Routine[];
  problem?: RoutineListProblem;
}

export interface RunPage {
  runs: RoutineRun[];
  older?: number;
}

export interface RoutineDraft {
  name: string;
  prompt: string;
  agentId: string;
  projectPath?: string;
  options: RoutineOption[];
  schedule: Schedule;
  scope: PermissionScope;
  timeLimitMinutes: number;
}

export function createRoutineDraft(): RoutineDraft {
  return {
    name: '',
    prompt: '',
    agentId: 'claude-code',
    projectPath: undefined,
    options: [],
    schedule: standardSchedule(),
    scope: { level: 'read', web: false },
    timeLimitMinutes: 60,
  };
}

export interface RoutineChanges {
  name?: string;
  prompt?: string;
  agentId?: string;
  projectPath?: string | null;
  options?: RoutineOption[];
  schedule?: Schedule;
  scope?: PermissionScope;
  timeLimitMinutes?: number;
  enabled?: boolean;
}

// MARK: Routine change confirmation entries (in-session agent proposals)

export type RoutineChangeAction = 'create' | 'update' | 'delete' | 'run';
export type RoutineChangeDecision = 'confirm' | 'decline';
export type RoutineChangePermissionMode = 'ask' | 'accept-edits' | 'auto' | 'full-access' | string;

export interface RoutineChangeCardFields {
  name: string;
  prompt: string;
  schedule: Schedule;
  projectPath?: string;
  agentId: string;
  model?: string;
  effort?: string;
  scope: PermissionScope;
  permissionMode?: RoutineChangePermissionMode;
  allowSubsessions?: boolean;
  timeLimitMinutes: number;
  enabled: boolean;
}

export type RoutineChangeOutcomeKind = 'done' | 'declined' | 'expired' | 'ended' | 'failed';

export interface RoutineChangeOutcome {
  kind: RoutineChangeOutcomeKind;
  routineId?: string;
  message?: string;
}

export interface RoutineChangeEntry {
  id: string;
  action: RoutineChangeAction;
  routineId?: string;
  routine: RoutineChangeCardFields;
  before?: RoutineChangeCardFields;
  sessions?: number;
  expiresAt: number;
  outcome?: RoutineChangeOutcome;
  device?: FromDevice;
  after?: string;
}

// MARK: RoutineRunRef for opening a run's session with its source banner

export interface RoutineRunRef {
  hostId: string;
  sessionId: string;
  routineId: string;
  routineName: string;
  runTime?: number;
  level: PermissionScopeLevel;
}

// MARK: Empty-state example templates (mirroring RoutinesEmpty.swift)

export interface RoutineExampleDef {
  id: string;
  icon: string;
  schedule: Schedule;
  scope: PermissionScope;
}

export const ROUTINE_EXAMPLE_DEFS: RoutineExampleDef[] = [
  {
    id: 'triage',
    icon: 'sessions',
    schedule: { kind: 'weekly', days: [1, 2, 3, 4, 5], time: '09:00' },
    scope: { level: 'read', web: false },
  },
  {
    id: 'tests',
    icon: 'flask',
    schedule: { kind: 'weekly', days: [0, 1, 2, 3, 4, 5, 6], time: '02:00' },
    scope: { level: 'commands', web: false },
  },
  {
    id: 'dependencies',
    icon: 'package',
    schedule: { kind: 'weekly', days: [1], time: '08:30' },
    scope: { level: 'read', web: true },
  },
  {
    id: 'review',
    icon: 'book',
    schedule: { kind: 'weekly', days: [0], time: '20:00' },
    scope: { level: 'read', web: false },
  },
];
