import assert from 'node:assert/strict';
import test from 'node:test';

const {
  ActionInFlightGate,
  botActionFailedLead,
  botPauseActionKey,
  botRestoreChatActionKey,
  botUnarchiveTasksActionKey,
  formatBotActionFailure,
  formatBotBatchFailure,
  idleBotsDeleteBatchLeads,
  idleBotsKeepBatchLeads,
} = await import('../main/ets/state/BotActionFeedback.ts');

const { SwitchHold } = await import('../main/ets/state/SwitchHold.ts');

test('botActionFailedLead explains the real remaining state in English and Chinese', () => {
  const unbindEn = botActionFailedLead('unbind_owner', 'en');
  const unbindZh = botActionFailedLead('unbind_owner', 'zh-CN');
  assert.match(unbindEn, /still paired/i);
  assert.match(unbindZh, /配对/);

  const pauseEn = botActionFailedLead('bot_pause', 'en');
  const pauseZh = botActionFailedLead('bot_pause', 'zh-CN');
  assert.match(pauseEn, /still running/i);
  assert.match(pauseZh, /仍在运行/);

  const resumeEn = botActionFailedLead('bot_resume', 'en');
  const resumeZh = botActionFailedLead('bot_resume', 'zh-CN');
  assert.match(resumeEn, /still paused/i);
  assert.match(resumeZh, /暂停/);

  assert.match(botActionFailedLead('group_remove', 'en'), /still joined/i);
  assert.match(botActionFailedLead('webhook_enable', 'en'), /still off/i);
  assert.match(botActionFailedLead('webhook_disable', 'en'), /still on/i);
  assert.match(botActionFailedLead('channel_enable', 'zh-CN'), /关闭/);
  assert.match(botActionFailedLead('channel_disable', 'zh-CN'), /开启/);
  assert.match(botActionFailedLead('bot_restore_chat', 'en'), /still archived/i);
  assert.equal(botActionFailedLead('bot_unarchive_tasks', 'en', '', 1), 'Task is still dismissed.');
  assert.equal(botActionFailedLead('bot_unarchive_tasks', 'en', '', 3), '3 tasks are still dismissed.');
  assert.equal(botActionFailedLead('bot_unarchive_tasks', 'zh-CN', '', 3), '3 个任务仍处于已忽略状态。');
  assert.equal(botActionFailedLead('bot_reveal_file', 'en', 'Studio Mac'), 'Could not show file on Studio Mac.');
  assert.equal(botActionFailedLead('bot_reveal_file', 'zh-CN', 'Studio Mac'), '无法在 Studio Mac 上显示该文件。');
});

test('formatBotActionFailure maps raw error tokens through friendlyErrorWords without leaking raw codes', () => {
  const tokens = [
    'offline',
    'Host is offline',
    'host_restarted',
    'timeout',
    'unavailable',
    'unknown_method',
    'unauthorized',
    'cancelled',
    'not_found',
    'internal_error',
    'request_failed',
  ];

  for (const token of tokens) {
    const en = formatBotActionFailure(botActionFailedLead('unbind_owner', 'en'), new Error(token), 'en');
    const zh = formatBotActionFailure(botActionFailedLead('unbind_owner', 'zh-CN'), new Error(token), 'zh-CN');
    assert.match(en, /still paired/i);
    assert.ok(!en.includes('_'), `EN leaked raw token for ${token}: ${en}`);
    assert.match(zh, /配对/);
    assert.ok(!zh.includes('_'), `ZH leaked raw token for ${token}: ${zh}`);
    assert.ok(!zh.toLowerCase().includes(token.toLowerCase()), `ZH leaked raw token for ${token}: ${zh}`);
  }

  // Coded error with empty message still maps cleanly.
  const coded = Object.assign(new Error(''), { code: 'host_restarted' });
  const enCoded = formatBotActionFailure(botActionFailedLead('bot_pause', 'en'), coded, 'en');
  assert.match(enCoded, /Bot is still running\..*connection.*broke/i);

  // Human-readable server reason passes through alongside the lead.
  const custom = formatBotActionFailure(
    botActionFailedLead('webhook_delete', 'en'),
    new Error('Webhook is locked by policy'),
    'en',
  );
  assert.equal(custom, 'Webhook was not deleted. Webhook is locked by policy');

  // Empty error produces a clean retry prompt without vague duplication.
  assert.equal(
    formatBotActionFailure(botActionFailedLead('bot_reset_chat', 'en'), new Error(''), 'en'),
    'Default chat was not reset. Try again.',
  );
  assert.equal(
    formatBotActionFailure(botActionFailedLead('bot_reset_chat', 'zh-CN'), new Error(''), 'zh-CN'),
    '默认对话未被重置。请重试。',
  );
});

test('formatBotBatchFailure produces one counted message for partial or full batch failures', () => {
  const [oneEn, manyEn] = idleBotsDeleteBatchLeads('en');
  const [oneZh, manyZh] = idleBotsDeleteBatchLeads('zh-CN');

  assert.equal(formatBotBatchFailure(0, oneEn, manyEn, new Error('timeout'), 'en'), '');
  assert.equal(
    formatBotBatchFailure(1, oneEn, manyEn, new Error('timeout'), 'en'),
    '1 idle Bot could not be deleted. This computer took too long to answer. Try again.',
  );
  assert.equal(
    formatBotBatchFailure(3, oneEn, manyEn, new Error('Host is offline'), 'en'),
    '3 idle Bots could not be deleted. This computer is not connected. Try again once it is back online.',
  );
  assert.equal(
    formatBotBatchFailure(2, oneZh, manyZh, new Error('host_restarted'), 'zh-CN'),
    '2 个闲置 Bot 未能删除。等待回应时与这台电脑的连接中断了，请重试。',
  );

  const [keepOneEn, keepManyEn] = idleBotsKeepBatchLeads('en');
  assert.match(formatBotBatchFailure(2, keepOneEn, keepManyEn, new Error('timeout'), 'en'), /^2 idle Bot reminders could not be dismissed\./);
});

test('ActionInFlightGate blocks duplicate taps while an action is running and releases afterwards', async () => {
  const gate = new ActionInFlightGate();
  const key = botPauseActionKey('host-1', 'bot-1');
  let calls = 0;
  let errors = 0;
  let changes = 0;
  let releaseFirst = () => {};

  const firstPromise = gate.run(
    key,
    async () => {
      calls += 1;
      await new Promise((resolve) => { releaseFirst = resolve; });
      throw new Error('timeout');
    },
    () => { errors += 1; },
    () => { changes += 1; },
  );

  assert.equal(gate.isBusy(key), true);
  assert.equal(changes, 1);

  // Second tap on the same action is ignored while the first is in flight.
  const second = await gate.run(
    key,
    async () => { calls += 1; },
    () => { errors += 1; },
  );
  assert.equal(second.status, 'skipped');
  assert.equal(calls, 1);
  assert.equal(errors, 0);

  // Different key runs independently.
  const other = await gate.run(
    botRestoreChatActionKey('host-1', 'bot-1', 'chat-2'),
    async () => { calls += 1; },
    () => { errors += 1; },
  );
  assert.equal(other.status, 'ok');
  assert.equal(calls, 2);

  // Finish the first call (with failure) and verify gate releases cleanly.
  releaseFirst();
  const first = await firstPromise;
  assert.equal(first.status, 'failed');
  assert.equal(errors, 1);
  assert.equal(gate.isBusy(key), false);
  assert.equal(changes, 2);

  // Retrying after failure is allowed again.
  const retry = await gate.run(
    key,
    async () => { calls += 1; },
    () => { errors += 1; },
  );
  assert.equal(retry.status, 'ok');
  assert.equal(calls, 3);
});

test('ActionInFlightGate.runBatch aggregates partial failures into one counted outcome', async () => {
  const gate = new ActionInFlightGate();
  const bots = [
    { id: 'b1', fail: false },
    { id: 'b2', fail: true, err: new Error('timeout') },
    { id: 'b3', fail: true, err: new Error('offline') },
  ];

  const outcome = await gate.runBatch(
    'idle:delete',
    bots,
    async (b) => {
      if (b.fail) throw b.err;
    },
  );

  assert.equal(outcome.skipped, false);
  assert.equal(outcome.total, 3);
  assert.equal(outcome.succeeded, 1);
  assert.equal(outcome.failed, 2);
  const [oneEn, manyEn] = idleBotsDeleteBatchLeads('en');
  assert.equal(
    formatBotBatchFailure(outcome.failed, oneEn, manyEn, outcome.firstError, 'en'),
    '2 idle Bots could not be deleted. This computer took too long to answer. Try again.',
  );

  // Weighted batch counts bots per host when dismissing idle bots across hosts.
  const hostGroups = [
    { hostId: 'h1', ids: ['a', 'b'], fail: true },
    { hostId: 'h2', ids: ['c'], fail: false },
  ];
  const weighted = await gate.runBatch(
    'idle:keep',
    hostGroups,
    async (g) => {
      if (g.fail) throw new Error('Host is offline');
    },
    (g) => g.ids.length,
  );
  assert.equal(weighted.total, 3);
  assert.equal(weighted.succeeded, 1);
  assert.equal(weighted.failed, 2);
  assert.equal(botUnarchiveTasksActionKey('h1', ['r1', 'r2']), 'bot:unarchiveTasks:h1/r1,r2');
});

test('SwitchHold rolls a failed switch flip back to its old state without triggering a second save', () => {
  const hold = new SwitchHold();
  // Real state is ON (true). User taps to OFF (false).
  const round = hold.flip(false, true);
  assert.ok(round > 0);
  assert.equal(hold.shows(true), false);

  // Save fails -> letGo clears the hold -> switch returns to ON (true).
  hold.over(round);
  assert.equal(hold.shows(true), true);

  // ArkUI fires onChange(true) when moving back -> treated as no flip (0).
  assert.equal(hold.flip(true, true), 0);
});
