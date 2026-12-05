import test from 'node:test';
import assert from 'node:assert/strict';
import {
  convertScheduleKind,
  nextScheduledRuns,
  openRequestFromEntry,
  parseCron,
  routineNext,
  routineRowStatus,
  routinesOff,
  routinesOn,
  scheduleProblem,
} from '../main/ets/index.ts';

const NOW = 1_000_000_000;
const MINUTE = 60_000;

function makeRun(status, opts = {}) {
  return {
    id: `run-${status}`,
    routineId: 'r',
    trigger: 'schedule',
    scheduledFor: opts.scheduledFor,
    count: 1,
    status,
    startedAt: opts.startedAt,
    workingMs: opts.workingMs ?? 0,
    changedFiles: [],
    seen: true,
  };
}

function makeRoutine(name = 'r', opts = {}) {
  return {
    id: name,
    hostId: 'h1',
    name,
    prompt: 'p',
    agentId: 'claude-code',
    options: [],
    trigger: { kind: 'schedule', schedule: { kind: 'weekly', days: [1], time: '09:00' } },
    scope: { level: 'read', web: false },
    timeLimitMinutes: 60,
    enabled: opts.enabled ?? true,
    createdAt: 0,
    updatedAt: 0,
    checkedThrough: 0,
    state: opts.state ?? 'on',
    nextRunAt: opts.nextRunAt,
    pause: opts.pause,
    activeRun: opts.activeRun,
    lastRun: opts.lastRun,
    unseen: { failed: opts.failed ?? 0, ended: 0 },
    sessions: 0,
  };
}

// Mirrors iOS RoutineStatusTests.swift
test('Routine rowStatus prioritizes waiting > active > unseen failure > paused > next > last', () => {
  const waiting = makeRun('waiting', { startedAt: NOW - 10 * MINUTE, workingMs: 2 * MINUTE });
  const r1 = makeRoutine('r', { nextRunAt: NOW + MINUTE, activeRun: waiting, failed: 1 });
  assert.deepEqual(routineRowStatus(r1), { kind: 'waiting', since: NOW - 8 * MINUTE });

  const r2 = makeRoutine('r', {
    nextRunAt: NOW + MINUTE,
    activeRun: makeRun('running', { startedAt: NOW - MINUTE }),
    lastRun: makeRun('failed', { scheduledFor: NOW - 60 * MINUTE }),
    failed: 1,
  });
  assert.deepEqual(routineRowStatus(r2), { kind: 'running', since: NOW - MINUTE });
  assert.deepEqual(routineRowStatus(makeRoutine('r', { activeRun: makeRun('queued') })), { kind: 'queued' });

  const nearPause = { agentId: 'claude-code', window: 'five_hour', usedPercent: 93 };
  const reachedPause = { agentId: 'claude-code', window: 'five_hour' };
  const r3 = makeRoutine('r', {
    state: 'paused',
    pause: nearPause,
    lastRun: makeRun('failed', { scheduledFor: NOW - 60 * MINUTE }),
    failed: 1,
  });
  assert.deepEqual(routineRowStatus(r3), { kind: 'failed', at: NOW - 60 * MINUTE });

  assert.deepEqual(routineRowStatus(makeRoutine('r', { state: 'paused', pause: nearPause })), { kind: 'paused', reached: false });
  assert.deepEqual(routineRowStatus(makeRoutine('r', { state: 'paused', pause: reachedPause })), { kind: 'paused', reached: true });

  assert.deepEqual(routineRowStatus(makeRoutine('r', { nextRunAt: NOW + MINUTE })), { kind: 'next', at: NOW + MINUTE });
  const last = makeRun('succeeded', { scheduledFor: NOW - 60 * MINUTE });
  assert.deepEqual(routineRowStatus(makeRoutine('r', { state: 'off', enabled: false, lastRun: last })), { kind: 'last', at: NOW - 60 * MINUTE });
  assert.deepEqual(routineRowStatus(makeRoutine('r', { state: 'off', enabled: false })), { kind: 'last', at: undefined });
});

test('routineNext, routinesOn, and routinesOff select and sort routines accurately', () => {
  const routines = [
    makeRoutine('later', { nextRunAt: NOW + 90 * MINUTE }),
    makeRoutine('soon', { nextRunAt: NOW + 30 * MINUTE }),
    makeRoutine('waiting', { nextRunAt: NOW + 120 * MINUTE, activeRun: makeRun('waiting', { startedAt: NOW }) }),
    makeRoutine('off', { state: 'off', enabled: false }),
    makeRoutine('done', { state: 'done', enabled: false }),
    makeRoutine('paused', { state: 'paused' }),
  ];
  assert.equal(routineNext(routines)?.id, 'soon');
  assert.equal(routineNext([makeRoutine('off', { state: 'off', enabled: false })]), undefined);
  assert.deepEqual(routinesOn(routines).map(r => r.id), ['waiting', 'soon', 'later', 'paused']);
  assert.deepEqual(routinesOff(routines).map(r => r.id), ['off', 'done']);
});

test('Cron parser handles macros, ranges, steps, day/month names, and rejects <5m frequency', () => {
  const daily = parseCron('@daily');
  assert.equal(daily.problem, undefined);
  assert.deepEqual(daily.cron.minutes, [0]);
  assert.deepEqual(daily.cron.hours, [0]);

  const weekdays = parseCron('30 8 * jan-mar mon-fri');
  assert.equal(weekdays.problem, undefined);
  assert.deepEqual(weekdays.cron.months, [1, 2, 3]);
  assert.deepEqual(weekdays.cron.daysOfWeek, [1, 2, 3, 4, 5]);

  const badMacro = parseCron('@bogus');
  assert.equal(badMacro.problem?.field, 'expression');

  const utc = () => 0;
  const base = Date.UTC(2026, 5, 1, 0, 0, 0);
  const tooFast = scheduleProblem({ kind: 'cron', expression: '*/2 * * * *' }, base, utc);
  assert.equal(tooFast?.kind, 'frequent');
  assert.equal(tooFast?.field, 'minute');

  const ok = scheduleProblem({ kind: 'cron', expression: '*/5 * * * *' }, base, utc);
  assert.equal(ok, undefined);
});

test('Schedule nextScheduledRuns and validation cover once, every, weekly, cron, and DST shifts', () => {
  const utc = () => 0;
  const base = Date.UTC(2026, 5, 1, 8, 0, 0); // Monday 08:00 UTC

  const weekly = { kind: 'weekly', days: [1, 3, 5], time: '09:00' };
  const runs = nextScheduledRuns(weekly, base, 3, Number.POSITIVE_INFINITY, utc);
  assert.equal(runs.length, 3);
  assert.equal(runs[0].at, Date.UTC(2026, 5, 1, 9, 0, 0));
  assert.equal(runs[1].at, Date.UTC(2026, 5, 3, 9, 0, 0));
  assert.equal(runs[2].at, Date.UTC(2026, 5, 5, 9, 0, 0));

  const every = { kind: 'every', minutes: 30, from: base };
  const everyRuns = nextScheduledRuns(every, base, 2, Number.POSITIVE_INFINITY, utc);
  assert.deepEqual(everyRuns.map(r => r.at), [base + 30 * MINUTE, base + 60 * MINUTE]);

  assert.equal(scheduleProblem({ kind: 'weekly', days: [], time: '09:00' }, base, utc)?.kind, 'empty');
  assert.equal(scheduleProblem({ kind: 'once', at: '2026-06-01T07:00' }, base, utc)?.kind, 'past');
  assert.equal(scheduleProblem({ kind: 'once', at: '2026-06-01T09:00' }, base, utc), undefined);
  assert.equal(scheduleProblem({ kind: 'every', minutes: 2, from: base }, base, utc)?.kind, 'range');

  // Simulated DST spring-forward gap at 02:00 -> 03:00 on 2026-03-08
  const gapInstant = Date.UTC(2026, 2, 8, 7, 0, 0); // 02:00 EST -> jumps to 03:00 EDT
  const usTz = (ms) => (ms < gapInstant ? -5 * 3_600_000 : -4 * 3_600_000);
  const gapRuns = nextScheduledRuns({ kind: 'once', at: '2026-03-08T02:30' }, Date.UTC(2026, 2, 8, 0, 0, 0), 1, Number.POSITIVE_INFINITY, usTz);
  assert.equal(gapRuns.length, 1);
  assert.equal(gapRuns[0].shift, 'gap');
  assert.equal(gapRuns[0].at, gapInstant);

  // convertScheduleKind preserves time and days
  const toCron = convertScheduleKind({ kind: 'weekly', days: [1, 5], time: '08:30' }, 'cron', new Date(base));
  assert.deepEqual(toCron, { kind: 'cron', expression: '30 8 * * 1,5' });
});

test('openRequestFromEntry extracts waiting routine_change entries and ignores settled ones', () => {
  const waitingEntry = {
    id: 'e:rc1',
    kind: 'routine_change',
    createdAt: 1,
    routineChange: {
      id: 'e:rc1',
      action: 'create',
      routine: {
        name: 'Morning triage',
        prompt: 'Check PRs',
        schedule: { kind: 'weekly', days: [1, 2, 3, 4, 5], time: '09:00' },
        agentId: 'claude-code',
        scope: { level: 'read', web: false },
        timeLimitMinutes: 30,
        enabled: true,
      },
      expiresAt: 1_700_000_600_000,
    },
  };
  const req = openRequestFromEntry(waitingEntry);
  assert.equal(req?.kind, 'routine_change');
  assert.equal(req?.expiresAt, 1_700_000_600_000);
  assert.equal(req?.closesOnExpire, true);

  const settled = {
    ...waitingEntry,
    routineChange: { ...waitingEntry.routineChange, outcome: { kind: 'done', routineId: 'r-1' } },
  };
  assert.equal(openRequestFromEntry(settled), undefined);
});
