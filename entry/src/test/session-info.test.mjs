import assert from 'node:assert/strict';
import { test } from 'node:test';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';
import {
  usageLimitsForAgent, usageLimitsHolding, usageLimitsTightest,
} from '../main/ets/state/UsageLimitsModel.ts';
import {
  usageLimitsBarName, usageLimitsResetTime, usageLimitsWindowTitle,
} from '../main/ets/state/UsageLimitsFormat.ts';
import {
  CACHE_HOUR_MS, CACHE_MINUTE_MS, cacheInfoWholeMinutes, cacheLifetime, cacheNextTickDelayMs, cachePhase,
  cacheRemainingShare, formatCacheCountdown, isClaudeModel, isGpt55OrLater, resolvePromptCacheSnapshot,
} from '../main/ets/state/PromptCacheModel.ts';
import {
  contextBreakdownBuffer, contextBreakdownList, contextBreakdownSources, contextPieColorKey,
  estimateTokenSum, formatAutoCompactLine, formatMcpTokensPerTurn, formatSessionTokenLine,
  parseAutoCompactSettings, parseContextBreakdown, parseContextEstimates, parseModelRequestsOverview,
  parseSessionMcpServers,
} from '../main/ets/state/SessionInfoModel.ts';

test('LiveSessions parses session usage, speed, lastRequest, cacheDrop, and mcpChanged and updates via patches', () => {
  const wire = new LiveSessions('h1', 'Mac');
  wire.identify('Mac', 'phone', false);
  const [watchReq, openReq] = wire.openSession('s1');
  wire.receive({ type: 'response', id: watchReq.id, result: null });
  const opened = wire.receive({
    type: 'response',
    id: openReq.id,
    result: {
      seq: 1,
      entries: [],
      session: {
        id: 's1',
        agentId: 'codex',
        projectPath: '/repo/app',
        status: 'ready',
        updatedAt: 1000,
        usage: {
          used: 81000,
          size: 258000,
          tokens: { input: 2000, output: 1500, cacheRead: 79000, cacheWrite: 500 },
          cost: { amount: 0.42, currency: 'USD' },
          cache: { lastRequestAt: 10_000, ttl: 1_800_000 },
        },
        speed: {
          last: { tokens: 204, ms: 12400, approx: false, firstTokenMs: 800 },
          recent: [{ rate: 12, approx: false }, { rate: 17, approx: false }],
          turn: { tokens: 204, ms: 12400, requests: 1, approx: 0 },
          session: { tokens: 1500, ms: 88000, requests: 6, approx: 0 },
        },
        lastRequest: { at: 10_000, input: 1000, cacheRead: 9000, output: 204, ms: 12400 },
        cacheDrop: {
          at: 10_000, baselineShare: 0.9, currentShare: 0.2,
          baselineCacheRead: 90000, currentCacheRead: 20000, currentTotalInput: 100000,
          missedTokens: 70000, reason: 'expired', extraCostUsd: 0.12,
        },
        mcpChanged: ['github'],
      },
    },
  });

  const thread = opened.thread;
  assert.equal(thread.usage.used, 81000);
  assert.equal(thread.usage.size, 258000);
  assert.equal(thread.usage.tokens.cacheRead, 79000);
  assert.equal(thread.usage.cache.ttl, 1_800_000);
  assert.equal(thread.speed.last.tokens, 204);
  assert.equal(thread.speed.recent.length, 2);
  assert.equal(thread.lastRequest.cacheRead, 9000);
  assert.equal(thread.cacheDrop.reason, 'expired');
  assert.deepEqual(thread.mcpChanged, ['github']);
  assert.equal(Math.round(thread.contextPercent), 31);

  const patched = wire.receive({
    type: 'event',
    event: {
      type: 'session.patches',
      batch: {
        sessionId: 's1',
        seq: 2,
        patches: [{ op: 'session.update', changes: { usage: { used: 0, size: 258000, pending: true } } }],
      },
    },
  });
  assert.equal(patched.thread.usage.pending, true);
  assert.equal(patched.thread.usage.used, 0);
});

test('plan limits hide unsupported agents, filter per-model windows via holding, and pick newest cross-host reading', () => {
  const now = Date.UTC(2026, 11, 1, 10, 0, 0);
  const hour = 3_600_000;
  const day = 86_400_000;
  const lim = (window, usedPercent, observedAt, extra = {}) => ({
    window, label: window, usedPercent, observedAt, state: 'ok', resetsAt: now + 3 * day, ...extra,
  });

  const hosts = [
    {
      id: 'h1',
      name: 'Mac',
      connected: true,
      agents: [
        {
          id: 'claude-code', name: 'Claude Code',
          account: { kind: 'account', label: 'Claude Max', email: 'me@example.com' },
          limits: [
            lim('five_hour', 25, now - hour),
            lim('seven_day', 40, now - hour),
            lim('seven_day_opus', 92, now - hour, { label: 'Weekly · Opus' }),
            lim('seven_day_sonnet', 15, now - hour, { label: 'Weekly · Sonnet' }),
          ],
        },
        {
          id: 'api-agent', name: 'OpenRouter',
          account: { kind: 'api_key', label: 'API key' },
          limits: [],
        },
      ],
    },
    {
      id: 'h2',
      name: 'Work',
      connected: true,
      agents: [
        {
          id: 'claude-code~work', name: 'Claude Code',
          account: { kind: 'account', label: 'Claude Max', email: 'ME@example.com' },
          limits: [
            lim('five_hour', 30, now),
            lim('seven_day', 55, now),
            lim('seven_day_opus', 92, now, { label: 'Weekly · Opus' }),
            lim('seven_day_sonnet', 18, now, { label: 'Weekly · Sonnet' }),
          ],
        },
      ],
    },
  ];

  // Unsupported agent has no limits -> tightest is null (composer omits the gauge).
  const apiReading = usageLimitsForAgent(hosts, 'h1', 'api-agent');
  assert.equal(usageLimitsTightest(apiReading.limits, now), null);

  // Cross-host subscription reading picks h2's newer snapshot (seven_day 55%, not 40%).
  const claudeReading = usageLimitsForAgent(hosts, 'h1', 'claude-code');
  const modelOption = (value) => ({
    value,
    choices: [
      { value: 'claude-opus-4-6', name: 'Opus 4.6' },
      { value: 'claude-sonnet-4-6', name: 'Sonnet 4.6' },
    ],
  });

  const onOpus = usageLimitsTightest(usageLimitsHolding(claudeReading.limits, modelOption('claude-opus-4-6')), now);
  assert.equal(onOpus.limit.window, 'seven_day_opus');
  assert.equal(onOpus.percent, 92);
  assert.equal(onOpus.level, 'bad');
  assert.equal(usageLimitsBarName(onOpus.limit, 'zh-CN'), 'Opus 7天');
  assert.deepEqual(usageLimitsWindowTitle(onOpus.limit, 'zh-CN'), { name: '7 天', model: 'Opus' });

  // Switching to Sonnet drops the Opus-only window so the 55% whole-plan weekly window wins.
  const onSonnet = usageLimitsTightest(usageLimitsHolding(claudeReading.limits, modelOption('claude-sonnet-4-6')), now);
  assert.equal(onSonnet.limit.window, 'seven_day');
  assert.equal(onSonnet.percent, 55);
  assert.equal(onSonnet.level, 'ok');
  assert.equal(usageLimitsBarName(onSonnet.limit, 'zh-CN'), '7天');
  assert.equal(usageLimitsBarName(onSonnet.limit, 'en'), '7d');

  // Reset formatting within a week includes weekday + HH:mm.
  const resetText = usageLimitsResetTime(now + 3 * day, now, 'zh-CN');
  assert.match(resetText, /^周[日一二三四五六] \d{2}:\d{2}$/);
});

test('PromptCacheModel resolves documented TTLs, hit rates, countdowns, and phases like iOS', () => {
  assert.equal(isGpt55OrLater('gpt-5.5'), true);
  assert.equal(isGpt55OrLater('openai/gpt-6.2'), true);
  assert.equal(isGpt55OrLater('gpt-5.4'), false);
  assert.equal(isClaudeModel('anthropic/claude-opus-4-6'), true);
  assert.equal(isClaudeModel('gemini-3.1-pro'), false);

  const now = 1_700_000_000_000;
  // Codex GPT-5.5+ on ChatGPT account estimates 30 min TTL.
  const snap = resolvePromptCacheSnapshot(
    {
      sessionId: 'h1/s1',
      entries: [],
      queuedMessages: [],
      config: [{ id: 'model', category: 'model', name: 'Model', value: 'gpt-5.6-codex', choices: [] }],
      usage: { used: 81000, size: 258000, cache: { lastRequestAt: now - 60_000 } },
    },
    { id: 'h1/s1', hostId: 'h1', hostName: 'Mac', title: 'T', projectName: 'P', projectPath: '/p',
      agentId: 'codex', agentName: 'Codex', model: 'gpt-5.6-codex', effort: 'medium', permissionMode: 'default',
      phase: 'idle', pendingRequestCount: 0, contextPercent: 31, updatedAt: now, unread: false },
    { kind: 'account', label: 'ChatGPT Prolite' },
  );
  assert.equal(snap.hasAnyData, true);
  assert.equal(snap.expiry.ttl, 30 * CACHE_MINUTE_MS);
  assert.equal(snap.expiry.estimate, true);
  assert.equal(cachePhase(snap.expiry, now), 'warm');
  assert.equal(cacheInfoWholeMinutes(29 * CACHE_MINUTE_MS), 29);
  assert.equal(cacheInfoWholeMinutes(4 * CACHE_MINUTE_MS), null);
  assert.equal(formatCacheCountdown(4 * CACHE_MINUTE_MS + 5000), '4:05');
  assert.equal(formatCacheCountdown(CACHE_HOUR_MS), '1h');
  assert.deepEqual(cacheLifetime(snap.expiry), { count: 30, unit: 'minutes', estimate: true });
  assert.ok(cacheRemainingShare(snap.expiry, now) > 0.95);
  assert.ok(cacheNextTickDelayMs(snap.expiry, now) > 0);
  assert.equal(cachePhase(snap.expiry, now + 31 * CACHE_MINUTE_MS), 'expired');

  // Running lastRequest (output missing) falls back to cumulative session tokens.
  const hitSnap = resolvePromptCacheSnapshot(
    {
      sessionId: 'h1/s2',
      entries: [],
      queuedMessages: [],
      usage: { used: 50000, size: 200000, tokens: { input: 2000, output: 500, cacheRead: 18000 } },
      lastRequest: { at: now, input: 100, cacheRead: 900 },
    },
    { id: 'h1/s2', hostId: 'h1', hostName: 'Mac', title: 'T', projectName: 'P', projectPath: '/p',
      agentId: 'antigravity', agentName: 'Antigravity', model: 'gemini-3.1-pro', effort: 'medium', permissionMode: 'default',
      phase: 'running', pendingRequestCount: 0, contextPercent: 25, updatedAt: now, unread: false },
    null,
  );
  assert.equal(hitSnap.expiry, null);
  assert.equal(hitSnap.hit.source, 'sessionTotals');
  assert.equal(hitSnap.hit.percent, 90);
});

test('SessionInfoModel parses breakdown, estimates, autoCompact, overview, and MCP servers', () => {
  assert.equal(contextPieColorKey(0.31), 'green');
  assert.equal(contextPieColorKey(0.50), 'blue');
  assert.equal(contextPieColorKey(0.80), 'orange');
  assert.equal(contextPieColorKey(0.95), 'red');

  const breakdown = parseContextBreakdown({
    used: 80000,
    size: 200000,
    observedAt: 100,
    categories: [
      { name: 'Skills', tokens: 2000 },
      { name: 'Messages', tokens: 50000 },
      { name: 'MCP tools', tokens: 18000 },
      { name: 'Autocompact buffer', tokens: 30000 },
      { name: 'Free space', tokens: 90000 },
    ],
    lists: [
      { name: 'MCP tools', items: [{ name: 'fastctx.search', detail: 'fastctx', tokens: '~1.2k' }] },
    ],
  });
  assert.deepEqual(contextBreakdownSources(breakdown).map(c => c.name), ['Messages', 'MCP tools', 'Skills']);
  assert.equal(contextBreakdownBuffer(breakdown), 30000);
  assert.equal(contextBreakdownList(breakdown, 'mcp tools').items[0].name, 'fastctx.search');

  const estimates = parseContextEstimates({
    skills: [{ name: 's1', tokens: 8321 }],
    mcpServers: [{ name: 'm1', tokens: 100000 }, { name: 'm2', tokens: 92000 }],
  });
  assert.equal(estimateTokenSum(estimates.skills), 8321);
  assert.equal(estimateTokenSum(estimates.mcpServers), 192000);

  const ac = parseAutoCompactSettings({ unit: 'percent', min: 50, max: 95, all: 80, models: [{ model: 'opus', value: 85 }] });
  assert.equal(formatAutoCompactLine(ac, 'opus', 'zh-CN'), '用到 85% 时自动压缩');
  assert.equal(formatAutoCompactLine(ac, 'sonnet', 'en'), 'Auto-compacts at 80% full');

  const ov = parseModelRequestsOverview({ source: 'codex', requests: 24, costUsd: 1.35 });
  assert.equal(ov.requests, 24);
  assert.equal(ov.costUsd, 1.35);

  const servers = parseSessionMcpServers([
    { serverId: 's1', name: 'fastctx', state: { state: 'running', instances: 1 }, tools: 7, tokens: 3900, routed: true },
    { serverId: 's2', name: 'chrome-devtools', state: { state: 'error', reason: 'The server stopped' }, tools: 33, tokens: 8100, routed: true },
    { serverId: 's3', name: 'proj', state: { state: 'idle' }, project: true, changes: { holds: true, count: 2 } },
  ]);
  assert.equal(servers.length, 3);
  assert.equal(servers[0].state.kind, 'running');
  assert.equal(formatMcpTokensPerTurn(servers[0].tokens), '3.9k');
  assert.equal(servers[1].state.reason, 'The server stopped');
  assert.equal(servers[2].heldChangeCount, 2);

  assert.equal(
    formatSessionTokenLine({ input: 2000, output: 1500, cacheRead: 79000 }, 'zh-CN'),
    '8.1万 输入 · 7.9万 缓存 · 1500 输出',
  );
});
