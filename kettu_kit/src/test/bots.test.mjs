import test from 'node:test';
import assert from 'node:assert/strict';
import {
  authorizedBotTargets,
  BOT_AVATAR_PALETTES,
  BOT_AVATAR_PRESETS,
  botActiveChannels,
  botAvatarAnimalName,
  botAvatarPreset,
  botChannelBadgeLabel,
  botChannelDescription,
  botChannelTitle,
  botHomePriority,
  botManagedProjectsSummary,
  botPermissionCapInfo,
  botProjectBasename,
  botSortTimestamp,
  derivedBotTaskTitle,
  formatBotHowToAsk,
  hostBotsShowOrigamiSupport,
  hostSupportsOrigamiBotAvatars,
  isBotSessionDetachEligible,
  isInvalidBotAvatarError,
  LEGACY_COMPATIBLE_BOT_AVATAR_PRESETS,
  normalizeBotProjectPath,
  resolveBotAvatarPreset,
  sanitizeBotHandleInput,
  slugifyBotHandle,
  sortBotsHomeOrder,
  standardBotLimits,
  standardPermissionScope,
  toLegacyBotAvatarPreset,
  wireBotAvatarForHost,
} from '../main/ets/model/BotModels.ts';
import {
  botFigureBeatRangeMs,
  botFigureColors,
  botFigureFrameBox,
  botFigureOneShotDurationMs,
  botFigureSpec,
  botStatusToFigureState,
  botTurnDotChaseOpacity,
  evaluateBotFigureFrame,
  mixSrgbHex,
} from '../main/ets/model/BotFigures.ts';

const makeBot = (overrides = {}) => ({
  hostId: 'h1',
  id: 'bot-1',
  name: 'Atlas',
  handle: 'atlas',
  description: 'Release bot',
  avatar: { kind: 'preset', preset: 'fox', palette: 'amber' },
  agentId: 'codex',
  targets: [],
  scope: standardPermissionScope(),
  limits: standardBotLimits(),
  channels: {},
  paused: false,
  status: 'idle',
  activeCount: 0,
  needsYouCount: 0,
  todayCount: 0,
  createdAt: 1000,
  updatedAt: 2000,
  ...overrides,
});

test('sortBotsHomeOrder ranks needs_you before active before quiet, and idle paused last', () => {
  const quiet = makeBot({ id: 'quiet', name: 'Quiet', updatedAt: 5000 });
  const running = makeBot({ id: 'running', name: 'Running', status: 'running', activeCount: 1, updatedAt: 3000 });
  const needs = makeBot({ id: 'needs', name: 'Needs', status: 'needs_you', needsYouCount: 2, updatedAt: 1000 });
  const paused = makeBot({ id: 'paused', name: 'Paused', paused: true, status: 'idle', needsYouCount: 0, activeCount: 0, updatedAt: 9999 });
  const ordered = sortBotsHomeOrder([quiet, paused, running, needs]);
  assert.deepEqual(ordered.map(b => b.id), ['needs', 'running', 'quiet', 'paused']);
  assert.equal(botHomePriority(needs), 0);
  assert.equal(botHomePriority(running), 1);
  assert.equal(botHomePriority(quiet), 2);
  assert.equal(botHomePriority(paused), 3);
  assert.equal(botSortTimestamp(makeBot({ updatedAt: 2000, lastActivityAt: 8000 })), 8000);
});

test('channel localization, active channel matching, and how-to-ask formatting', () => {
  const feishu = {
    hostId: 'h1',
    channelKey: 'feishu',
    pluginId: 'feishu',
    pluginTitle: 'Feishu',
    channelId: 'feishu',
    title: { en: 'Feishu', zh: '飞书' },
    description: { en: 'Team chat', zh: '团队聊天' },
    shortLabel: 'FS',
    howToAsk: '@{handle} <message>',
    status: 'connected',
    configured: true,
    enabled: true,
    config: { enabled: true, ownerIds: [], allowGroupMention: true, allowedChatIds: [], defaultBotId: 'bot-a' },
  };
  const telegram = {
    hostId: 'h1',
    channelKey: 'telegram',
    pluginId: 'telegram',
    pluginTitle: 'Telegram',
    channelId: 'telegram',
    shortLabel: 'TG',
    status: 'disconnected',
    configured: true,
    enabled: false,
    config: { enabled: false, ownerIds: [], allowGroupMention: false, allowedChatIds: [], defaultBotId: 'bot-a' },
  };
  const slack = {
    hostId: 'h1',
    channelKey: 'slack',
    pluginId: 'slack',
    pluginTitle: 'Slack',
    channelId: 'slack',
    shortLabel: 'Slack',
    status: 'connected',
    configured: true,
    enabled: true,
    config: { enabled: true, ownerIds: [], allowGroupMention: true, allowedChatIds: [], defaultBotId: 'bot-b' },
  };

  assert.equal(botChannelTitle(feishu, 'zh-CN'), '飞书');
  assert.equal(botChannelTitle(feishu, 'en'), 'Feishu');
  assert.equal(botChannelDescription(feishu, 'zh-CN'), '团队聊天');
  assert.equal(botChannelBadgeLabel(feishu, 'en'), 'FS');
  assert.equal(formatBotHowToAsk('@{{handle}} <message>', 'atlas'), '@atlas <message>');

  const bot = makeBot({
    id: 'bot-a',
    handle: 'atlas',
    channels: {
      feishu: { enabled: true, replyMode: 'reply' },
      telegram: { enabled: false, replyMode: 'reply' },
    },
  });
  const active = botActiveChannels(bot, [feishu, telegram, slack]);
  assert.deepEqual(active.map(c => c.channelKey), ['feishu']);
});

test('path normalization handles Windows backslashes, drive casing, and POSIX paths', () => {
  assert.equal(normalizeBotProjectPath('E:\\Code\\Kettu\\', 'win32'), 'e:\\code\\kettu');
  assert.equal(normalizeBotProjectPath('e:/code/kettu/', 'win32'), 'e:\\code\\kettu');
  assert.equal(normalizeBotProjectPath('/Users/alice/app///', 'darwin'), '/Users/alice/app');
  assert.equal(normalizeBotProjectPath('/', 'linux'), '/');
  assert.equal(botProjectBasename('E:\\code\\kettu\\', 'win32'), 'kettu');
  assert.equal(botProjectBasename('/Users/alice/my-repo', 'darwin'), 'my-repo');
});

test('authorizedBotTargets restricts to authorized hosts/projects and falls back when unrestricted', () => {
  const discovered = [
    {
      hostId: null,
      name: 'Workstation',
      platform: 'win32',
      online: true,
      isSelf: true,
      projects: [
        { name: 'Kettu', path: 'E:\\code\\kettu' },
        { name: 'Docs', path: 'E:\\code\\docs' },
      ],
      agents: [{ id: 'codex', name: 'Codex', ready: true, mcp: true }],
    },
    {
      hostId: 'remote-1',
      name: 'Mac Mini',
      platform: 'darwin',
      online: false,
      isSelf: false,
      projects: [{ name: 'iOS', path: '/Users/dev/ios' }],
      agents: [{ id: 'claude', name: 'Claude', ready: true, mcp: true }],
    },
  ];

  // Unrestricted bot => all projects across all discovered hosts
  const openBot = makeBot({ targets: [] });
  const openTargets = authorizedBotTargets(openBot, discovered, 'h1');
  assert.equal(openTargets.length, 2);
  assert.equal(openTargets[0].projects.length, 2);
  assert.equal(openTargets[1].projects.length, 1);

  // Scoped authorizedHosts => only matching host/path pairs, normalizing Windows separators & case
  const scopedBot = makeBot({
    authorizedHosts: [
      { hostId: null, projectMode: 'selected_projects', projects: [{ path: 'e:/code/kettu/', name: 'Kettu' }] },
    ],
  });
  const scopedTargets = authorizedBotTargets(scopedBot, discovered, 'h1');
  assert.equal(scopedTargets.length, 1);
  assert.equal(scopedTargets[0].isSelf, true);
  assert.deepEqual(scopedTargets[0].projects.map(p => p.name), ['Kettu']);
});

test('derivedBotTaskTitle, permission cap info, detach eligibility, handle slugging, and managed summary', () => {
  assert.equal(derivedBotTaskTitle('', '   \n  Fix login redirect\nMore details here'), 'Fix login redirect');
  assert.equal(derivedBotTaskTitle('Explicit title', 'Ignored prompt'), 'Explicit title');
  const clipped = derivedBotTaskTitle('', 'A'.repeat(90), 60);
  assert.ok(clipped.length <= 60 && clipped.endsWith('...'));

  // 默认限额四项均为 null（无限制），高派发量也不阻断派发
  assert.deepEqual(standardBotLimits(), {
    maxConcurrent: null,
    maxDaily: null,
    timeLimitMinutes: null,
    maxUnattendedRounds: null,
  });

  const readCap = botPermissionCapInfo(makeBot({ scope: { level: 'read', web: false }, todayCount: 999 }));
  assert.equal(readCap.canEditFiles, false);
  assert.equal(readCap.canRunCommands, false);
  assert.equal(readCap.maxConcurrent, null);
  assert.equal(readCap.maxDaily, null);
  assert.equal(readCap.timeLimitMinutes, null);
  assert.equal(readCap.remainingDailyDispatches, null);
  assert.equal(readCap.isDailyLimitReached, false);
  assert.equal(readCap.dispatchBlocker, null);
  assert.equal(readCap.canDispatch, true);

  const pausedCap = botPermissionCapInfo(makeBot({ paused: true }));
  assert.equal(pausedCap.canDispatch, false);
  assert.equal(pausedCap.dispatchBlocker?.kind, 'paused');

  const limitCap = botPermissionCapInfo(makeBot({ todayCount: 20, limits: { ...standardBotLimits(), maxDaily: 20 } }));
  assert.equal(limitCap.isDailyLimitReached, true);
  assert.equal(limitCap.remainingDailyDispatches, 0);
  assert.equal(limitCap.canDispatch, false);
  assert.equal(limitCap.dispatchBlocker?.kind, 'daily_limit_reached');
  assert.equal(limitCap.dispatchBlocker?.limit, 20);

  const underCap = botPermissionCapInfo(makeBot({ todayCount: 5, limits: { ...standardBotLimits(), maxDaily: 20 } }));
  assert.equal(underCap.isDailyLimitReached, false);
  assert.equal(underCap.remainingDailyDispatches, 15);
  assert.equal(underCap.canDispatch, true);

  assert.equal(isBotSessionDetachEligible('s1', null, 'h1', { origin: 'bot_work' }), true);
  assert.equal(isBotSessionDetachEligible('s1', 'remote-2', 'h1', { origin: 'bot_work' }), false);
  assert.equal(isBotSessionDetachEligible('s1', 'h1', 'h1', { origin: 'bot_main' }), false);
  assert.equal(isBotSessionDetachEligible('s1', 'h1', 'h1', undefined, 12345), false);
  assert.equal(isBotSessionDetachEligible('s1', 'h1', 'h1', undefined, undefined), true);

  assert.equal(slugifyBotHandle('Release Bot #1!'), 'release-bot-1');
  assert.equal(sanitizeBotHandleInput('@My_Bot!! 2'), 'my_bot2');

  assert.equal(botManagedProjectsSummary(makeBot(), 'Desk', 'All projects').projectsText, 'All projects');
  assert.equal(
    botManagedProjectsSummary(
      makeBot({
        targets: [
          { projectPath: '/a/one', projectName: 'One' },
          { projectPath: '/a/two', projectName: 'Two' },
          { projectPath: '/a/three', projectName: 'Three' },
          { projectPath: '/a/four', projectName: 'Four' },
        ],
      }),
      'Desk',
      'All projects',
    ).projectsText,
    'One, Two, Three +1',
  );
});

test('origami Bot avatar presets map legacy ids, detect host support, and wire legacy fallbacks', () => {
  assert.deepEqual(BOT_AVATAR_PRESETS, [
    'whale', 'fox', 'elephant', 'penguin', 'rabbit', 'bear',
    'owl', 'lion', 'turtle', 'snail', 'bat', 'lamb',
  ]);
  assert.equal(LEGACY_COMPATIBLE_BOT_AVATAR_PRESETS.length, 8);

  // Legacy -> new mapping from KettuAI/Kettu#3913
  const legacyPairs = [
    ['architect', 'fox'],
    ['sentinel', 'penguin'],
    ['scribe', 'bear'],
    ['courier', 'rabbit'],
    ['compass', 'lion'],
    ['anvil', 'elephant'],
    ['spark', 'whale'],
    ['owl', 'owl'],
  ];
  for (const [legacy, animal] of legacyPairs) {
    assert.equal(botAvatarPreset(legacy), animal);
    assert.equal(botAvatarAnimalName(legacy), animal);
    assert.equal(botAvatarPreset(animal), animal);
    assert.equal(toLegacyBotAvatarPreset(animal), legacy);
    assert.equal(toLegacyBotAvatarPreset(legacy), legacy);
  }
  assert.equal(botAvatarPreset('unknown'), null);
  assert.equal(resolveBotAvatarPreset('unknown'), 'fox');
  assert.equal(toLegacyBotAvatarPreset('turtle'), 'architect');

  // Host capability detection
  assert.equal(hostSupportsOrigamiBotAvatars('0.1.46', []), false);
  assert.equal(hostSupportsOrigamiBotAvatars('v0.1.46', []), false);
  assert.equal(hostSupportsOrigamiBotAvatars('0.1.47', []), true);
  assert.equal(hostSupportsOrigamiBotAvatars('v0.1.48', []), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.2.0', []), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.0.0', []), true);
  assert.equal(hostSupportsOrigamiBotAvatars('', []), false);
  // Observed bots override version heuristics (independent of bot ordering)
  const legacyBot = makeBot({ id: 'b-legacy', avatar: { kind: 'preset', preset: 'architect', palette: 'fox' } });
  const origamiBot = makeBot({ id: 'b-turtle', avatar: { kind: 'preset', preset: 'turtle', palette: 'sage' } });
  const whaleBot = makeBot({ id: 'b-whale', avatar: { kind: 'preset', preset: 'whale', palette: 'cyan' } });
  const owlBot = makeBot({ id: 'b-owl', avatar: { kind: 'preset', preset: 'owl', palette: 'indigo' } });
  assert.equal(hostBotsShowOrigamiSupport([legacyBot, owlBot]), false);
  assert.equal(hostBotsShowOrigamiSupport([legacyBot, origamiBot]), true);
  assert.equal(hostBotsShowOrigamiSupport([origamiBot, legacyBot]), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.0.0', [legacyBot]), false);
  assert.equal(hostSupportsOrigamiBotAvatars('0.1.46', [whaleBot]), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.1.47', [legacyBot, origamiBot]), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.1.47', [origamiBot, legacyBot]), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.0.0', [legacyBot, origamiBot]), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.0.0', [origamiBot, legacyBot]), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.1.46', [legacyBot, whaleBot]), true);
  assert.equal(hostSupportsOrigamiBotAvatars('0.1.47', [legacyBot]), true);

  // Wire avatar conversion for legacy vs origami hosts
  assert.deepEqual(
    wireBotAvatarForHost({ kind: 'preset', preset: 'penguin', palette: 'amber' }, false),
    { kind: 'preset', preset: 'sentinel', palette: 'amber' },
  );
  assert.deepEqual(
    wireBotAvatarForHost({ kind: 'preset', preset: 'sentinel', palette: 'amber' }, true),
    { kind: 'preset', preset: 'penguin', palette: 'amber' },
  );
  assert.deepEqual(
    wireBotAvatarForHost({ kind: 'preset', preset: 'turtle', palette: 'sage' }, true),
    { kind: 'preset', preset: 'turtle', palette: 'sage' },
  );
  assert.equal(isInvalidBotAvatarError('Invalid params: avatar is invalid'), true);
  assert.equal(isInvalidBotAvatarError('Invalid Bot avatar.'), true);
  assert.equal(isInvalidBotAvatarError('Network timeout'), false);
});

test('all twelve origami figures have valid geometry, sRGB palette mixing, and state motion frames', () => {
  // Exact color-mix check for fox paper (#FA5615)
  assert.equal(mixSrgbHex('#FA5615', 66, '#FFFFFF'), '#FC8F65');
  for (const pal of BOT_AVATAR_PALETTES) {
    const light = botFigureColors(pal, false);
    const dark = botFigureColors(pal, true);
    assert.match(light.bg, /^#[0-9A-F]{6}$/i);
    assert.match(dark.bg, /^#[0-9A-F]{6}$/i);
    assert.equal(light.paper, dark.paper);
    assert.match(light.l, /^#[0-9A-F]{6}$/i);
    assert.match(light.dd, /^#[0-9A-F]{6}$/i);
  }

  const states = ['idle', 'working', 'needs', 'paused', 'done'];
  for (const preset of BOT_AVATAR_PRESETS) {
    const spec = botFigureSpec(preset);
    assert.ok(spec.nodes.length > 0, `${preset} has nodes`);
    const largeBox = botFigureFrameBox(spec, false);
    const smallBox = botFigureFrameBox(spec, true);
    assert.ok(smallBox.fit >= largeBox.fit);

    const checkNodes = (nodes) => {
      for (const node of nodes) {
        if (node.k === 'poly') {
          assert.ok(node.points.length >= 6 && node.points.length % 2 === 0);
          for (const v of node.points) assert.ok(Number.isFinite(v));
        } else if (node.k === 'line') {
          assert.ok(node.cmds.length >= 2);
        } else if (node.k === 'eyes') {
          assert.equal(node.at.length, 2);
          assert.ok(node.r > 0);
        } else if (node.k === 'part') {
          assert.ok(node.kids.length > 0);
          checkNodes(node.kids);
        }
      }
    };
    checkNodes(spec.nodes);

    for (const st of states) {
      const f = evaluateBotFigureFrame(preset, st, st, 600, 350, 'infinite');
      assert.ok(Number.isFinite(f.glowOpacity));
      assert.ok(Number.isFinite(f.eyeScaleX) && Number.isFinite(f.eyeScaleY));
      assert.ok(botFigureOneShotDurationMs(preset, st) >= 550);
    }
  }

  // Spot-check key state behaviors
  assert.equal(botStatusToFigureState('running'), 'working');
  assert.equal(botStatusToFigureState('needs_you'), 'needs');
  assert.equal(botStatusToFigureState('paused'), 'paused');
  assert.equal(botStatusToFigureState('idle'), 'idle');
  assert.deepEqual(botFigureBeatRangeMs('idle'), [12000, 18000]);
  assert.deepEqual(botFigureBeatRangeMs('needs'), [4000, 6000]);
  assert.equal(botFigureBeatRangeMs('working'), null);

  // Whale spout is hidden in idle/paused and visible in working/needs/done
  assert.equal(evaluateBotFigureFrame('whale', 'idle', 'idle', 600, 0, 'still').parts.get('spout')?.opacity, 0);
  assert.equal(evaluateBotFigureFrame('whale', 'working', 'working', 600, 200, 'infinite').parts.get('spout')?.opacity, 1);
  assert.equal(evaluateBotFigureFrame('whale', 'done', 'done', 600, 200, 'once').parts.get('spout')?.opacity, 1);

  // Working squints eyes & glows; needs widens eyes; paused closes eyes; done shows happy arcs
  const workFox = evaluateBotFigureFrame('fox', 'working', 'working', 600, 500, 'infinite');
  assert.ok(workFox.glowOpacity >= 0.16 && workFox.glowOpacity <= 0.36);
  assert.equal(workFox.eyeScaleY, 0.7);

  const needsFox = evaluateBotFigureFrame('fox', 'needs', 'needs', 600, 200, 'infinite');
  assert.equal(needsFox.eyeScaleX, 1.3);
  assert.equal(needsFox.parts.get('head')?.pose.rotDeg, -8);

  const pausedFox = evaluateBotFigureFrame('fox', 'paused', 'paused', 800, 200, 'still');
  assert.equal(pausedFox.dotOpacity, 0);
  assert.equal(pausedFox.closedOpacity, 1);
  assert.equal(pausedFox.parts.get('earL')?.pose.scaleY, 0.45);

  const doneFox = evaluateBotFigureFrame('fox', 'done', 'done', 600, 200, 'once');
  assert.equal(doneFox.dotOpacity, 0);
  assert.equal(doneFox.happyOpacity, 1);

  // Working 3x3 corner mark center dot stays at 0.22 while ring chases
  assert.equal(botTurnDotChaseOpacity(4, 300, false), 0.22);
  assert.equal(botTurnDotChaseOpacity(0, 0, false), 1);
});
