import test from 'node:test';
import assert from 'node:assert/strict';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';
import {
  encodeRoutineChanges,
  encodeRoutineDraft,
  parseRoutineChangeEntry,
  parseRoutineList,
} from '../main/ets/state/RoutineProtocol.ts';

const respond = (wire, req, result) => wire.receive({ type: 'response', id: req.id, result });
const emit = (wire, event) => wire.receive({ type: 'event', event });

const sampleRoutineWire = {
  id: 'r-1',
  name: 'Morning triage',
  prompt: 'Summarize issues and PRs.',
  agentId: 'claude-code',
  projectPath: '/Users/me/repo',
  options: [{ id: 'model', value: 'claude-sonnet-4-6' }],
  trigger: { kind: 'schedule', schedule: { kind: 'weekly', days: [1, 2, 3, 4, 5], time: '09:00' } },
  scope: { level: 'read', web: true },
  timeLimitMinutes: 30,
  enabled: true,
  createdAt: 1000,
  updatedAt: 2000,
  checkedThrough: 2000,
  state: 'on',
  nextRunAt: 3000,
  pause: null,
  activeRun: null,
  lastRun: null,
  unseen: { failed: 0, ended: 0 },
  sessions: 2,
};

const sampleCardFields = {
  name: 'Morning triage',
  prompt: 'Summarize new issues and PRs.',
  schedule: { kind: 'weekly', days: [1, 2, 3, 4, 5], time: '09:00' },
  projectPath: '/Users/me/repo',
  agentId: 'claude-code',
  model: 'Claude Sonnet 4.6',
  effort: 'Medium',
  scope: { level: 'read', web: true },
  permissionMode: 'accept-edits',
  allowSubsessions: true,
  timeLimitMinutes: 30,
  enabled: true,
};

test('RoutineProtocol encodes drafts and updates matching host JSON contract', () => {
  const draft = encodeRoutineDraft({
    name: 'Audit',
    prompt: 'Check deps',
    agentId: 'codex',
    projectPath: undefined,
    options: [{ id: 'model', value: 'o3' }],
    schedule: { kind: 'cron', expression: '0 8 * * 1' },
    scope: { level: 'commands', web: true },
    timeLimitMinutes: 60,
  });
  assert.equal(draft.projectPath, null);
  assert.deepEqual(draft.trigger, { kind: 'schedule', schedule: { kind: 'cron', expression: '0 8 * * 1' } });
  assert.deepEqual(draft.scope, { level: 'commands', web: true });

  const patch = encodeRoutineChanges({
    enabled: false,
    projectPath: null,
    schedule: { kind: 'every', minutes: 120, from: 1_700_000_000_000 },
  });
  assert.equal(patch.enabled, false);
  assert.equal(patch.projectPath, null);
  assert.deepEqual(patch.trigger, { kind: 'schedule', schedule: { kind: 'every', minutes: 120, from: 1_700_000_000_000 } });
});

test('LiveSessions handles all routines.* RPCs and routine.* live events', () => {
  const wire = new LiveSessions('h1', 'Mac');

  const listReq = wire.listRoutines();
  assert.equal(listReq.method, 'routines.list');
  const listRes = respond(wire, listReq, { routines: [sampleRoutineWire], problem: null });
  assert.equal(listRes.routineList.routines.length, 1);
  assert.equal(listRes.routineList.routines[0].hostId, 'h1');
  assert.equal(listRes.routineList.routines[0].sessions, 2);

  const createReq = wire.createRoutine({
    name: 'Morning triage',
    prompt: 'Summarize issues and PRs.',
    agentId: 'claude-code',
    projectPath: '/Users/me/repo',
    options: [],
    schedule: { kind: 'weekly', days: [1, 2, 3, 4, 5], time: '09:00' },
    scope: { level: 'read', web: true },
    timeLimitMinutes: 30,
  });
  assert.equal(createReq.method, 'routines.create');
  const createRes = respond(wire, createReq, sampleRoutineWire);
  assert.equal(createRes.routineChanged.id, 'r-1');

  const runNowReq = wire.runRoutineNow('r-1');
  assert.equal(runNowReq.method, 'routines.runNow');
  const runNowRes = respond(wire, runNowReq, {
    id: 'run-1',
    routineId: 'r-1',
    trigger: 'manual',
    status: 'starting',
    startedAt: 4000,
    workingMs: 0,
  });
  assert.equal(runNowRes.routineRun.id, 'run-1');
  assert.equal(runNowRes.routineRun.status, 'starting');

  const runsReq = wire.listRoutineRuns('r-1', 5000);
  assert.equal(runsReq.method, 'routines.runs');
  assert.equal(runsReq.params.before, 5000);
  const runsRes = respond(wire, runsReq, {
    runs: [{ id: 'run-1', routineId: 'r-1', trigger: 'manual', status: 'succeeded', workingMs: 12000, output: 'All good.' }],
    older: 1000,
  });
  assert.equal(runsRes.routineRunsPage.runs.length, 1);
  assert.equal(runsRes.routineRunsPage.older, 1000);

  const ansReq = wire.answerRoutineChange('s-42', 'e:rc-1', 'confirm');
  assert.equal(ansReq.method, 'routines.answerChange');
  assert.deepEqual(ansReq.params, { sessionId: 's-42', entryId: 'e:rc-1', decision: 'confirm' });

  // Live events
  const evChanged = emit(wire, { type: 'routine.changed', routine: { ...sampleRoutineWire, enabled: false, state: 'off' } });
  assert.equal(evChanged.routineChanged.enabled, false);

  const evRun = emit(wire, {
    type: 'routine.run',
    run: { id: 'run-2', routineId: 'r-1', trigger: 'schedule', status: 'running', startedAt: 6000 },
  });
  assert.equal(evRun.routineRun.id, 'run-2');

  const evRemoved = emit(wire, { type: 'routine.removed', routineId: 'r-1' });
  assert.equal(evRemoved.routineRemovedId, 'r-1');
});

// Mirrors iOS RoutineChangeTests.swift
test('LiveSessions decodes routine_change entries, outcomes, device attribution, and live patches', () => {
  const parsed = parseRoutineChangeEntry({
    kind: 'routine_change',
    id: 'e:rc1',
    action: 'create',
    routineId: null,
    routine: sampleCardFields,
    before: null,
    sessions: null,
    expiresAt: 1_700_000_600_000,
    outcome: null,
    after: 'a:1',
  });
  assert.equal(parsed.action, 'create');
  assert.equal(parsed.routine.permissionMode, 'accept-edits');
  assert.equal(parsed.routine.allowSubsessions, true);
  assert.equal(parsed.outcome, undefined);

  const outcomes = [
    [{ kind: 'done', routineId: 'r-111' }, { kind: 'done', routineId: 'r-111' }],
    [{ kind: 'done' }, { kind: 'done', routineId: 'r-fallback' }],
    [{ kind: 'declined' }, { kind: 'declined' }],
    [{ kind: 'expired' }, { kind: 'expired' }],
    [{ kind: 'ended' }, { kind: 'ended' }],
    [{ kind: 'failed', message: 'Routine is already running.' }, { kind: 'failed', message: 'Routine is already running.' }],
  ];
  for (const [rawOutcome, expected] of outcomes) {
    const out = parseRoutineChangeEntry({
      kind: 'routine_change',
      id: 'e:out',
      action: 'update',
      routineId: 'r-fallback',
      routine: sampleCardFields,
      expiresAt: 1_700_000_900_000,
      outcome: rawOutcome,
      device: { id: 'dev-1', name: "Sam's iPhone" },
    });
    assert.deepEqual(out.outcome, expected);
    assert.deepEqual(out.device, { id: 'dev-1', name: "Sam's iPhone" });
  }

  // Live session snapshot + entry.add + entry.update patches
  const wire = new LiveSessions('h1', 'Mac');
  const openReqs = wire.openSession('s-1');
  respond(wire, openReqs[0], null);
  const openRes = respond(wire, openReqs[1], {
    session: {
      id: 's-1', agentId: 'claude-code', projectPath: '/Users/me/repo', status: 'awaiting_permission',
      title: 'Routine test', config: [], commands: [], usage: null, error: null,
      createdAt: 1, updatedAt: 1, origin: 'routine',
      routine: { routineId: 'r-1', runId: 'run-1', trigger: 'schedule', scheduledFor: 5000 },
    },
    entries: [],
    seq: 0,
  });
  assert.deepEqual(openRes.summary.routine, { routineId: 'r-1', runId: 'run-1', trigger: 'schedule', scheduledFor: 5000 });

  const addUpdate = emit(wire, {
    type: 'session.patches',
    batch: {
      sessionId: 's-1',
      seq: 1,
      patches: [{
        op: 'entry.add',
        entry: {
          kind: 'routine_change',
          id: 'e:rc-live',
          action: 'create',
          routine: sampleCardFields,
          expiresAt: 1_700_000_600_000,
        },
      }],
    },
  });
  assert.equal(addUpdate.thread.entries[0].kind, 'routine_change');
  assert.equal(addUpdate.thread.entries[0].routineChange.outcome, undefined);

  const settleUpdate = emit(wire, {
    type: 'session.patches',
    batch: {
      sessionId: 's-1',
      seq: 2,
      patches: [
        { op: 'entry.update', id: 'e:rc-live', changes: { device: { id: 'dev-2', name: 'iPad' } } },
        { op: 'entry.update', id: 'e:rc-live', changes: { outcome: { kind: 'done', routineId: 'r-222' } } },
      ],
    },
  });
  assert.deepEqual(settleUpdate.thread.entries[0].routineChange.outcome, { kind: 'done', routineId: 'r-222' });
  assert.deepEqual(settleUpdate.thread.entries[0].routineChange.device, { id: 'dev-2', name: 'iPad' });

  const listParsed = parseRoutineList({ routines: [sampleRoutineWire], problem: { reason: 'corrupt', backup: '/tmp/bak' } }, 'h1');
  assert.equal(listParsed.problem.reason, 'corrupt');
  assert.equal(listParsed.problem.backup, '/tmp/bak');
});
