import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  formattedPlanPercent, refreshUsageLimits, resolvePlanLimitDisplayMode, shownPlanPercent, shownPlanShare,
  UsageLimitsResetRequest, usageLimitsBalanceOnly, usageLimitsCards, usageLimitsFullest, usageLimitsHolding,
  usageLimitsMatchingScope, usageLimitsWide, usageLimitsWindows,
} from '../main/ets/state/UsageLimitsModel.ts';
import { usageLimitsFullestLine } from '../main/ets/state/UsageLimitsFormat.ts';

const now = Date.UTC(2026, 11, 1);
const day = 86_400_000;
const limit = (window, usedPercent, observedAt, fields = {}) => ({
  window, label: window, usedPercent, observedAt, state: 'ok', resetsAt: now + day, ...fields,
});
const account = { kind: 'account', label: 'ChatGPT Plus', email: 'user@example.test' };
const codex = (fields = {}) => ({ id: 'codex', name: 'Codex', account, limits: [], ...fields });
const host = (id, agents, fields = {}) => ({ id, name: id, agents, connected: true, ...fields });

test('same subscription uses one whole newest reading and sends resets to the host that read them', async () => {
  const local = host('Home', [codex({ limits: [limit('weekly', 90, now - day), limit('rolling', 99, now - day)],
    resets: { count: 2, each: [{ id: 'old' }], observedAt: now - day } })]);
  const remote = host('Work', [codex({ id: 'codex~work', name: 'Work Codex',
    account: { ...account, email: ' User@EXAMPLE.test ' }, limits: [limit('weekly', 71, now)],
    resets: { count: 2, each: [{ id: 'never' }, { id: 'first', until: now + day }], observedAt: now } })]);
  const { cards } = usageLimitsCards([local, remote]);
  assert.equal(cards.length, 1);
  const [card] = cards;
  assert.equal(card.hostId, 'Home');
  assert.equal(card.readOn, 'Work');
  assert.deepEqual(card.limits.map(window => window.window), ['weekly']);
  assert.deepEqual(card.places.map(place => place.hostId), ['Home', 'Work']);
  assert.deepEqual(card.resets.each.map(credit => credit.id), ['first', 'never']);
  assert.equal(card.resets.hostId, 'Work');
  assert.equal(card.resets.agentId, 'codex~work');
  assert.equal(usageLimitsCards([local], [local, remote]).cards[0].readOn, 'Work');

  const asked = [];
  assert.equal(await refreshUsageLimits(card, async (hostId, agentId) => {
    asked.push([hostId, agentId]);
    if (hostId === 'Home') throw new Error('offline');
  }), true);
  assert.deepEqual(asked, [['Home', 'codex'], ['Work', 'codex~work']]);
});

test('fullest header prefers weekly and reached windows, and expired readings show zero', () => {
  const agent = codex({ limits: [
    limit('rolling', 100, now), limit('weekly', 89.8, now),
    limit('seven_day_fable', 70, now, { label: 'Weekly · Fable 5.2 models', state: 'reached' }),
    limit('five_hour_fable', 20, now, { label: '5-hour · Fable 5.2 models' }),
    limit('annual', 100, now, { state: 'reached', resetsAt: now }),
  ] });
  const { cards } = usageLimitsCards([host('Home', [agent])]);
  assert.equal(usageLimitsFullestLine(usageLimitsFullest(cards, now), 'en'), 'ChatGPT Plus is at 100% of its Fable week');
  assert.equal(usageLimitsWide(cards[0], now), true);
  const [stale] = usageLimitsWindows(agent.limits, now);
  assert.deepEqual([stale.limit.window, stale.percent, stale.reached, stale.level], ['annual', 0, false, 'ok']);
});

test('used agents without readings and provider balance-only cards are distinguished', () => {
  const agents = [
    { id: 'api', name: 'API', account: { kind: 'api_key', label: 'API key' }, capabilities: { reports: true }, limits: [] },
    { id: 'disabled', name: 'Disabled', disabled: true, limits: [limit('weekly', 51, now)] },
    { id: 'opencode', name: 'OpenCode', limits: [], providers: [{ id: 'wallet', name: 'Wallet', usage: {
      state: 'ready', observedAt: now, limits: [], balances: [{ label: 'Wallet', currency: 'USD', amount: 3 }],
    } }] },
    codex({ capabilities: { reports: true } }),
  ];
  const { cards, unreported } = usageLimitsCards([host('Home', agents, { usedAgentIds: ['api', 'disabled', 'codex'] })],
    undefined, new Map([['account:codex\nuser@example.test\nChatGPT Plus\n', 'reading']]));
  assert.deepEqual(unreported.map(agent => agent.id), ['api']);
  assert.deepEqual(cards.map(card => [card.id.split('\n')[0], card.state, usageLimitsBalanceOnly(card)]),
    [['opencode:wallet', 'ready', true], ['account:codex', 'reading', false]]);
});

test('retry after a lost spend response keeps the credit and UUID and prevents duplicate in-flight or successful sends', async () => {
  const request = new UsageLimitsResetRequest();
  const target = { hostId: 'Work', agentId: 'codex~work', connected: true,
    count: 1, each: [{ id: 'credit' }], observedAt: now };
  request.select('credit', () => 'DFA62FD3-2E3C-4E55-BACE-BF83DCEDB7AB');
  const calls = [];
  const first = Promise.withResolvers();
  const pending = request.spend(target, (...args) => { calls.push(args); return first.promise; });
  assert.equal(await request.spend(target, () => assert.fail('duplicate send')), 'pending');
  first.reject(new Error('Disconnected'));
  await assert.rejects(pending, /Disconnected/);
  request.select('different', () => '1248f51a-3f94-429b-b4c0-186bf65cea3e');
  request.select('credit', () => assert.fail('credit already has a request id'));
  assert.equal(await request.spend(target, async (...args) => { calls.push(args); return 'reset'; }), 'reset');
  assert.equal(await request.spend(target, () => assert.fail('second successful send')), 'pending');
  assert.deepEqual(calls, [0, 1].map(() => ['Work', 'codex~work', 'credit', 'dfa62fd3-2e3c-4e55-bace-bf83dcedb7ab']));
});

test('PlanLimitDisplayMode converts used/left percentages and shares cleanly', () => {
  assert.equal(resolvePlanLimitDisplayMode(undefined), 'used');
  assert.equal(resolvePlanLimitDisplayMode('left'), 'left');
  assert.equal(shownPlanPercent(72, 'used'), 72);
  assert.equal(shownPlanPercent(72, 'left'), 28);
  assert.equal(shownPlanPercent(40, 'left', true), 0);
  assert.equal(shownPlanShare(75, 'left'), 0.25);
  assert.equal(formattedPlanPercent(72, 'left'), '28%');
  const agent = codex({ limits: [limit('weekly', 72, now)] });
  const { cards } = usageLimitsCards([host('Home', [agent])]);
  assert.equal(usageLimitsFullestLine(usageLimitsFullest(cards, now), 'en', 'left'), 'ChatGPT Plus has 28% left of its week');
  assert.equal(usageLimitsFullestLine(usageLimitsFullest(cards, now), 'zh-CN', 'left'), 'ChatGPT Plus 剩余每周限额的 28%');
});

test('desktop model-pool matching matches explicit models, orchestrator codenames, and never crosses disjoint families', () => {
  const geminiPool = limit('pool_gemini_five_hour', 25, now, {
    label: '5-hour · Gemini Models',
    models: ['gemini-2.5-pro', 'gemini-3.0-flash'],
  });
  const claudeGptPool = limit('pool_claude_gpt_five_hour', 95, now, {
    label: '5-hour · Claude and GPT Models',
    models: ['claude-sonnet-4', 'gpt-5'],
  });
  assert.equal(usageLimitsMatchingScope(geminiPool), 'Gemini Models');
  assert.equal(usageLimitsMatchingScope(claudeGptPool), 'Claude and GPT Models');
  assert.equal(usageLimitsMatchingScope(limit('five_hour', 10, now, { label: '5-hour' })), null);

  const modelOption = (value, choices) => ({ value, choices });
  const choices = [
    { value: 'gemini-3-flash-high', name: 'Gemini 3.0 Flash (High)', modelId: 'gemini-3.0-flash' },
    { value: 'orchestrator-neon', name: 'Orchestrator Neon' },
    { value: 'claude-opus-4', name: 'Claude Opus 4' },
    { value: 'gpt-5-codex', name: 'GPT-5 Codex' },
  ];

  // Exact model match with version normalization (3.0 -> 3) & effort suffix stripping.
  assert.deepEqual(
    usageLimitsHolding([geminiPool, claudeGptPool], modelOption('gemini-3-flash-high', choices)).map(l => l.window),
    ['pool_gemini_five_hour'],
  );
  // Orchestrator codename maps to Gemini family pool, never Claude/GPT pool.
  assert.deepEqual(
    usageLimitsHolding([geminiPool, claudeGptPool], modelOption('orchestrator-neon', choices)).map(l => l.window),
    ['pool_gemini_five_hour'],
  );
  // Claude Opus matches Claude & GPT family pool and excludes Gemini pool.
  assert.deepEqual(
    usageLimitsHolding([geminiPool, claudeGptPool], modelOption('claude-opus-4', choices)).map(l => l.window),
    ['pool_claude_gpt_five_hour'],
  );
  // Disjoint family never falls back to another family's grouped pool.
  const onlyGemini = [geminiPool];
  assert.deepEqual(
    usageLimitsHolding(onlyGemini, modelOption('claude-opus-4', choices)),
    [],
  );
});
