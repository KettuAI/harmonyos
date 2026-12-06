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

test('planExternalSession / planExternalTask / backfillExternalSession 在 tree 模式下直接落回 Home 而不插入 ProjectPage', () => {
  // 普通项目会话：tree 模式省略 project，drilldown 模式保留 project
  const projTree = planExternalSession(
    'usage',
    {},
    'h1',
    's1',
    { hostId: 'h1', sessionId: 's1', origin: 'user', projectPath: '/p', projectKnown: true },
    false,
    'tree',
  );
  assert.equal(projTree.kind, 'replace');
  if (projTree.kind === 'replace') {
    assert.equal(projTree.tab, 'sessions');
    assert.deepEqual(projTree.stack, [{ kind: 'session', hostId: 'h1', sessionId: 's1' }]);
  }

  // 无项目会话：tree 模式同样省略 no_project
  const scratchTree = planExternalSession(
    'sessions',
    {},
    'h1',
    's2',
    { hostId: 'h1', sessionId: 's2', origin: 'user', scratch: true },
    false,
    'tree',
  );
  assert.equal(scratchTree.kind, 'replace');
  if (scratchTree.kind === 'replace') {
    assert.deepEqual(scratchTree.stack, [{ kind: 'session', hostId: 'h1', sessionId: 's2' }]);
  }

  // Bot 工作会话与例行任务不受 tree 模式影响，仍保留 bot / routine 父栈
  const botWorkTree = planExternalSession(
    'sessions',
    {},
    'h2',
    's3',
    { hostId: 'h2', sessionId: 's3', origin: 'bot_work', botId: 'b1', botHomeHostId: 'h1', botKnown: true },
    false,
    'tree',
  );
  assert.equal(botWorkTree.kind, 'replace');
  if (botWorkTree.kind === 'replace') {
    assert.deepEqual(botWorkTree.stack, [
      { kind: 'bot', hostId: 'h1', botId: 'b1' },
      { kind: 'session', hostId: 'h2', sessionId: 's3' },
    ]);
  }

  // workflow task 在 tree 模式下直接落回 Home，task 步骤会话保留 task 父栈但省略 project
  const taskTree = planExternalTask('sessions', {}, 'h1', 't1', '/dev/a', true, 'tree');
  assert.equal(taskTree.kind, 'replace');
  if (taskTree.kind === 'replace') {
    assert.deepEqual(taskTree.stack, [{ kind: 'task', hostId: 'h1', taskId: 't1' }]);
  }

  const taskStepTree = planExternalSession(
    'sessions',
    {},
    'h1',
    's-step',
    { hostId: 'h1', sessionId: 's-step', origin: 'task', taskId: 't1', projectPath: '/dev/a', projectKnown: true },
    false,
    'tree',
  );
  assert.equal(taskStepTree.kind, 'replace');
  if (taskStepTree.kind === 'replace') {
    assert.deepEqual(taskStepTree.stack, [
      { kind: 'task', hostId: 'h1', taskId: 't1' },
      { kind: 'session', hostId: 'h1', sessionId: 's-step' },
    ]);
  }

  // 冷启动回填：tree 模式下普通项目会话不需要插入 project 父栈（返回 undefined）
  const coldBackfillTree = backfillExternalSession(
    'sessions',
    [{ kind: 'session', hostId: 'h1', sessionId: 's9' }],
    { hostId: 'h1', sessionId: 's9', origin: 'user', projectPath: '/dev/kettu', projectKnown: true },
    'tree',
  );
  assert.equal(coldBackfillTree, undefined);
});
