import test from 'node:test';
import assert from 'node:assert/strict';
import {
  backfillExternalSession,
  needsHostScopedPush,
  planExternalSession,
  planExternalTask,
  waitingPermissionCountElsewhere,
} from '../main/ets/index.ts';

test('planExternalSession keeps current stack when already viewing the same session', () => {
  const action = planExternalSession(
    'sessions',
    { sessions: [{ kind: 'project', hostId: 'h1', path: '/p' }, { kind: 'session', hostId: 'h1', sessionId: 's1' }] },
    'h1',
    's1',
    { hostId: 'h1', sessionId: 's1', origin: 'user', projectPath: '/p', projectKnown: true },
  );
  assert.equal(action.kind, 'keep_current');
});

test('planExternalSession synthesizes contextual parents for project, scratch, bot_work, and task sessions', () => {
  const proj = planExternalSession(
    'usage',
    {},
    'h1',
    's1',
    { hostId: 'h1', sessionId: 's1', origin: 'user', projectPath: '/p', projectKnown: true },
  );
  assert.equal(proj.kind, 'replace');
  if (proj.kind === 'replace') {
    assert.equal(proj.tab, 'sessions');
    assert.deepEqual(proj.stack, [
      { kind: 'project', hostId: 'h1', path: '/p' },
      { kind: 'session', hostId: 'h1', sessionId: 's1' },
    ]);
  }

  const scratch = planExternalSession(
    'sessions',
    {},
    'h1',
    's2',
    { hostId: 'h1', sessionId: 's2', origin: 'user', scratch: true },
  );
  assert.equal(scratch.kind, 'replace');
  if (scratch.kind === 'replace') {
    assert.deepEqual(scratch.stack, [
      { kind: 'no_project', hostId: 'h1' },
      { kind: 'session', hostId: 'h1', sessionId: 's2' },
    ]);
  }

  const botWork = planExternalSession(
    'sessions',
    {},
    'h2',
    's3',
    { hostId: 'h2', sessionId: 's3', origin: 'bot_work', botId: 'b1', botHomeHostId: 'h1', botKnown: true },
  );
  assert.equal(botWork.kind, 'replace');
  if (botWork.kind === 'replace') {
    assert.deepEqual(botWork.stack, [
      { kind: 'bot', hostId: 'h1', botId: 'b1' },
      { kind: 'session', hostId: 'h2', sessionId: 's3' },
    ]);
  }

  const cold = planExternalSession('sessions', {}, 'h1', 's9', undefined);
  assert.equal(cold.kind, 'replace');
  if (cold.kind === 'replace') {
    assert.equal(cold.needsBackfill, true);
    assert.deepEqual(cold.stack, [{ kind: 'session', hostId: 'h1', sessionId: 's9' }]);
    const filled = backfillExternalSession('sessions', cold.stack, {
      hostId: 'h1', sessionId: 's9', origin: 'user', projectPath: '/dev/kettu', projectKnown: true,
    });
    assert.deepEqual(filled, [
      { kind: 'project', hostId: 'h1', path: '/dev/kettu' },
      { kind: 'session', hostId: 'h1', sessionId: 's9' },
    ]);
  }
});

test('planExternalSession preserves parent session when opening sub-session on top of it', () => {
  const action = planExternalSession(
    'sessions',
    { sessions: [{ kind: 'project', hostId: 'h1', path: '/p' }, { kind: 'session', hostId: 'h1', sessionId: 'parent' }] },
    'h1',
    'child',
    { hostId: 'h1', sessionId: 'child', origin: 'subagent', parentId: 'parent', projectPath: '/p', projectKnown: true },
  );
  assert.equal(action.kind, 'replace');
  if (action.kind === 'replace') {
    assert.deepEqual(action.stack, [
      { kind: 'project', hostId: 'h1', path: '/p' },
      { kind: 'session', hostId: 'h1', sessionId: 'parent' },
      { kind: 'session', hostId: 'h1', sessionId: 'child' },
    ]);
  }
});

test('planExternalTask, needsHostScopedPush, and waitingPermissionCountElsewhere behave accurately', () => {
  const taskAct = planExternalTask('sessions', {}, 'h1', 't1', '/dev/a', true);
  assert.equal(taskAct.kind, 'replace');
  if (taskAct.kind === 'replace') {
    assert.deepEqual(taskAct.stack, [
      { kind: 'project', hostId: 'h1', path: '/dev/a' },
      { kind: 'task', hostId: 'h1', taskId: 't1' },
    ]);
  }

  assert.equal(needsHostScopedPush('h1', null), false);
  assert.equal(needsHostScopedPush('h1', 'h1'), false);
  assert.equal(needsHostScopedPush('h1', 'h2'), true);

  assert.equal(waitingPermissionCountElsewhere(5, 2), 3);
  assert.equal(waitingPermissionCountElsewhere(1, 3), 0);
  assert.equal(waitingPermissionCountElsewhere(4, -1), 4);
});
