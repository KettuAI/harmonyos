import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  refreshUsageLimits, UsageLimitsResetRequest, usageLimitsBalanceOnly, usageLimitsCards,
  usageLimitsFullest, usageLimitsShownPercent, usageLimitsWide, usageLimitsWindows,
} from '../main/ets/state/UsageLimitsModel.ts';
import { usageLimitsFullestLine, usageLimitsYouLine } from '../main/ets/state/UsageLimitsFormat.ts';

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

test('plan limit display mode formats Used vs Left and Settings YouUsage summary line', () => {
  const google = {
    id: 'gemini',
    name: 'Gemini',
    account: { kind: 'account', label: 'Google AI Ultra', email: 'u@example.test' },
    limits: [limit('weekly', 74, now)],
  };
  const { cards } = usageLimitsCards([host('Desktop', [google])]);
  const fullest = usageLimitsFullest(cards, now);
  assert.ok(fullest);
  assert.equal(usageLimitsShownPercent(fullest.window, 'used'), 74);
  assert.equal(usageLimitsShownPercent(fullest.window, 'left'), 26);
  assert.equal(usageLimitsYouLine(fullest, 'zh-CN', 'used'), 'Google AI Ultra 本周已用 74%');
  assert.equal(usageLimitsYouLine(fullest, 'zh-CN', 'left'), 'Google AI Ultra 本周剩余 26%');
  assert.equal(usageLimitsYouLine(fullest, 'en', 'used'), "74% of Google AI Ultra's week");
  assert.equal(usageLimitsYouLine(fullest, 'en', 'left'), "26% left of Google AI Ultra's week");
  assert.equal(usageLimitsFullestLine(fullest, 'en', 'left'), 'Google AI Ultra has 26% left of its week');
});
