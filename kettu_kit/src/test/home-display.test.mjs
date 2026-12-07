import test from 'node:test';
import assert from 'node:assert/strict';
import {
  HOME_DISPLAY_STORAGE_KEYS,
  HOME_TREE_DEFAULT_OPEN_IDLE_COUNT,
  HOME_TREE_ROWS_SHOWN,
  buildHomeGroups,
  buildHomeProjectsSnapshot,
  homeHostFoldKey,
  homeProjectFoldKey,
  homeTreeProjectMeta,
  limitHomeTreeRows,
  moveSequence,
  orderProjectTreeNodes,
  orderedBySequence,
  parseHomeProjectLayout,
  parseHomeProjectSort,
  parseHomeProjectStyle,
  removeFromSequence,
  removePrefixFromSequence,
  resolveHomeShowBots,
  resolveHomeTreeOpenStates,
  seedSequence,
  shouldShowHomeBotsSection,
  sortHomeHosts,
  sortHomeProjects,
} from '../main/ets/index.ts';

function makeHost(id, name, platform = 'darwin') {
  return {
    id,
    name,
    platform,
    version: '0.1.52',
    connection: 'direct',
    signal: 'connected',
    latencyMs: 5,
    addresses: [],
    activeSessions: 0,
    needsYouCount: 0,
    pairedAt: 1,
  };
}

function makeProject(path, name, lastOpenedAt = 10, overrides = {}) {
  return {
    path,
    name,
    missing: false,
    lastOpenedAt,
    movable: true,
    isRepository: true,
    ...overrides,
  };
}

function makeSession(overrides) {
  return {
    id: overrides.id,
    hostId: overrides.hostId ?? 'h1',
    hostName: overrides.hostName ?? 'Mac',
    title: overrides.title ?? overrides.id,
    projectName: overrides.scratch ? '' : (overrides.projectName ?? 'app'),
    projectPath: overrides.scratch ? '' : (overrides.projectPath ?? '/work/app'),
    scratch: overrides.scratch ?? false,
    branch: overrides.branch,
    agentId: overrides.agentId ?? 'claude-code',
    agentName: overrides.agentName ?? 'Claude Code',
    model: 'sonnet',
    effort: 'medium',
    permissionMode: 'default',
    phase: overrides.phase ?? 'idle',
    status: overrides.status ?? 'ready',
    attention: overrides.attention ?? 'none',
    pendingRequestCount: overrides.pendingRequestCount ?? 0,
    contextPercent: 10,
    createdAt: overrides.createdAt ?? overrides.updatedAt ?? 1000,
    updatedAt: overrides.updatedAt ?? 1000,
    unread: overrides.unread ?? false,
    pinned: overrides.pinnedAt !== undefined,
    pinnedAt: overrides.pinnedAt,
    origin: 'user',
  };
}

test('HOME_DISPLAY_STORAGE_KEYS 与三端约定保持 1:1 一致，且解析函数安全兜底', () => {
  assert.deepEqual(HOME_DISPLAY_STORAGE_KEYS, {
    hostOrder: 'homeHostOrder',
    projectStyle: 'homeProjectStyle',
    projectLayout: 'homeProjectLayout',
    projectSort: 'homeProjectSort',
    showEmptyProjects: 'homeShowEmptyProjects',
    showBots: 'homeShowBots',
    flatProjectOrder: 'homeFlatProjectOrder',
  });
  assert.equal(HOME_TREE_DEFAULT_OPEN_IDLE_COUNT, 2);
  assert.equal(HOME_TREE_ROWS_SHOWN, 5);
  assert.equal(homeHostFoldKey('host-1'), 'host:host-1');
  assert.equal(homeProjectFoldKey('host-1', '/work/kettu'), 'project:host-1//work/kettu');
  assert.equal(homeProjectFoldKey('host-1', null), 'project:host-1/:none');
  assert.equal(parseHomeProjectStyle('tree'), 'tree');
  assert.equal(parseHomeProjectStyle('drilldown'), 'drilldown');
  assert.equal(parseHomeProjectStyle('invalid'), 'drilldown');
  assert.equal(parseHomeProjectLayout('flat'), 'flat');
  assert.equal(parseHomeProjectLayout('computer'), 'computer');
  assert.equal(parseHomeProjectLayout('unknown'), 'computer');
  assert.equal(parseHomeProjectSort('recent'), 'recent');
  assert.equal(parseHomeProjectSort('name'), 'name');
  assert.equal(parseHomeProjectSort('custom'), 'custom');
  assert.equal(parseHomeProjectSort('other'), 'custom');
});

test('orderedBySequence 保留已保存顺序并将未记录项按原序追加到末尾', () => {
  const items = ['h1', 'h2', 'h3', 'h4'];
  const ordered = orderedBySequence(items, ['h3', 'h1', 'h3', 'deleted'], (x) => x);
  assert.deepEqual(ordered, ['h3', 'h1', 'h2', 'h4']);

  // 空顺序或单元素保持原样
  assert.deepEqual(orderedBySequence(items, [], (x) => x), ['h1', 'h2', 'h3', 'h4']);
  assert.deepEqual(orderedBySequence(['only'], ['x'], (x) => x), ['only']);
});

test('moveSequence 仅重排可见项并保留隐藏/其他账号主机槽位', () => {
  const saved = ['otherAccount', 'mason', 'friendMac', 'buildBox'];
  const shown = ['mason', 'friendMac', 'buildBox'];
  // 将 buildBox（index 2）移动到首位（index 0）
  const movedUp = moveSequence(2, 0, shown, saved);
  assert.deepEqual(movedUp, ['otherAccount', 'buildBox', 'mason', 'friendMac']);

  // 将 index 0 向下拖到 index 2
  const shownFour = ['a', 'b', 'c', 'd'];
  const movedDown = moveSequence(0, 2, shownFour, shownFour);
  assert.deepEqual(movedDown, ['b', 'c', 'a', 'd']);

  // 拖到末尾与越界钳位
  assert.deepEqual(moveSequence(0, 99, shownFour, shownFour), ['b', 'c', 'd', 'a']);
  assert.deepEqual(moveSequence(3, -5, shownFour, shownFour), ['d', 'a', 'b', 'c']);

  // 非法索引或原地不动保持不变
  assert.deepEqual(moveSequence(-1, 1, shownFour, saved), saved);
  assert.deepEqual(moveSequence(1, 1, shownFour, saved), saved);
  assert.deepEqual(moveSequence(0, 1, [], saved), saved);
});

test('seedSequence 捕获当前视觉顺序同时保留隐藏条目，remove/removePrefix 准确清理', () => {
  const saved = ['hiddenHost/p1', 'mason/a', 'mason/b'];
  const shown = ['mason/b', 'friend/x', 'mason/a'];
  const seeded = seedSequence(shown, saved);
  assert.deepEqual(seeded, ['hiddenHost/p1', 'mason/b', 'friend/x', 'mason/a']);

  assert.deepEqual(removeFromSequence('mason', ['other', 'mason', 'build']), ['other', 'build']);
  assert.deepEqual(
    removePrefixFromSequence('mason/', ['hiddenHost/p1', 'mason/b', 'friend/x', 'mason/a', 'mason2/z']),
    ['hiddenHost/p1', 'friend/x', 'mason2/z'],
  );
});

test('sortHomeProjects 准确支持 custom（分组与平铺）、recent 与 name 排序', () => {
  const samples = [
    { id: 'm/kettu', isNoProject: false, name: 'KettuAI', updatedAt: 500 },
    { id: 'm/:none', isNoProject: true, name: 'No project', updatedAt: 200 },
    { id: 'm/alpha', isNoProject: false, name: 'alpha', updatedAt: 100 },
  ];

  const groupedCustom = sortHomeProjects(samples, 'custom', true, (x) => x);
  assert.deepEqual(groupedCustom.map((x) => x.id), ['m/:none', 'm/kettu', 'm/alpha']);

  const flatCustom = sortHomeProjects(samples, 'custom', false, (x) => x);
  assert.deepEqual(flatCustom.map((x) => x.id), ['m/kettu', 'm/:none', 'm/alpha']);

  const recent = sortHomeProjects(samples, 'recent', true, (x) => x);
  assert.deepEqual(recent.map((x) => x.id), ['m/kettu', 'm/:none', 'm/alpha']);

  const byName = sortHomeProjects(samples, 'name', true, (x) => x);
  assert.deepEqual(byName.map((x) => x.id), ['m/:none', 'm/alpha', 'm/kettu']);
});

test('sortHomeHosts 准确支持 custom、recent 与 name 排序', () => {
  const hosts = [
    { id: '1', name: 'Mason', latest: 100 },
    { id: '2', name: 'build-box', latest: 900 },
    { id: '3', name: 'friendMac', latest: 400 },
  ];

  assert.deepEqual(
    sortHomeHosts(hosts, 'custom', (h) => h.name, (h) => h.latest).map((h) => h.id),
    ['1', '2', '3'],
  );
  assert.deepEqual(
    sortHomeHosts(hosts, 'recent', (h) => h.name, (h) => h.latest).map((h) => h.id),
    ['2', '3', '1'],
  );
  assert.deepEqual(
    sortHomeHosts(hosts, 'name', (h) => h.name, (h) => h.latest).map((h) => h.id),
    ['2', '3', '1'],
  );
});

test('buildHomeProjectsSnapshot 准确构建多机分组、空项目过滤、折叠态计数聚合与平铺自定义顺序', () => {
  const h1 = makeHost('h1', 'Mason Studio', 'darwin');
  const h2 = makeHost('h2', 'Build Box', 'linux');
  const projectsByHost = {
    h1: [
      makeProject('/p/empty', 'EmptyProj', 50),
      makeProject('/p/kettu', 'Kettu', 300),
    ],
    h2: [
      makeProject('/srv/api', 'API', 800),
      makeProject('/srv/archived', 'Old', 900, { archivedAt: 999 }),
    ],
  };
  const sessions = [
    makeSession({ id: 'h1/s0', hostId: 'h1', hostName: 'Mason Studio', scratch: true, updatedAt: 400 }),
    makeSession({
      id: 'h1/s1', hostId: 'h1', hostName: 'Mason Studio',
      projectPath: '/p/kettu', projectName: 'Kettu',
      phase: 'needs_you', pendingRequestCount: 1, updatedAt: 600,
    }),
    makeSession({
      id: 'h1/s1b', hostId: 'h1', hostName: 'Mason Studio',
      projectPath: '/p/kettu', projectName: 'Kettu',
      phase: 'needs_you', pendingRequestCount: 1, updatedAt: 550,
    }),
    makeSession({
      id: 'h2/s2', hostId: 'h2', hostName: 'Build Box',
      projectPath: '/srv/api', projectName: 'API',
      phase: 'running', updatedAt: 900,
    }),
  ];
  const hg = buildHomeGroups(sessions, [], [], null);
  const nodes = hg.needsYou.concat(hg.running, hg.recent);

  // 多机按电脑分组 + 隐藏空项目 + custom 排序
  const groupedSnap = buildHomeProjectsSnapshot(
    [h1, h2], projectsByHost, nodes, true, 'computer', 'custom', false, [],
  );
  assert.equal(groupedSnap.groups.length, 2);
  // h1 内 No project 在首位，EmptyProj 被隐藏
  assert.deepEqual(groupedSnap.groups[0].items.map((r) => r.id), ['h1/:none', 'h1//p/kettu']);
  assert.equal(groupedSnap.groups[0].hiddenEmptyCount, 1);
  assert.equal(groupedSnap.groups[0].visibleProjectCount, 1);
  assert.equal(groupedSnap.groups[0].waitingCount, 2);
  assert.equal(groupedSnap.groups[0].runningCount, 0);
  // h2 折叠聚合运行中计数为 1，归档项目不计入
  assert.deepEqual(groupedSnap.groups[1].items.map((r) => r.id), ['h2//srv/api']);
  assert.equal(groupedSnap.groups[1].runningCount, 1);
  assert.equal(groupedSnap.visibleProjectCount, 2);
  assert.equal(groupedSnap.hiddenEmptyCount, 1);

  // 按 recent 排序时，最新活跃的 h2 分组排在 h1 前面
  const recentSnap = buildHomeProjectsSnapshot(
    [h1, h2], projectsByHost, nodes, true, 'computer', 'recent', true, [],
  );
  assert.deepEqual(recentSnap.groups.map((g) => g.host.id), ['h2', 'h1']);

  // 多机平铺 + 本机自定义顺序（允许 No project 与任意主机项目自由混排）
  const flatSnap = buildHomeProjectsSnapshot(
    [h1, h2], projectsByHost, nodes, true, 'flat', 'custom', true,
    ['h2//srv/api', 'h1//p/kettu', 'h1/:none', 'h1//p/empty'],
  );
  assert.deepEqual(
    flatSnap.flatItems.map((r) => r.id),
    ['h2//srv/api', 'h1//p/kettu', 'h1/:none', 'h1//p/empty'],
  );
  assert.equal(flatSnap.visibleProjectCount, 3);
  assert.equal(flatSnap.allFlatEditableItems.length, 4);
});

test('resolveHomeTreeOpenStates 准确落实空项目恒折叠、用户显式值优先、活跃优先与空闲前 2 项展开规则', () => {
  // 场景 1：全局无活跃项，空项目跳过计数，默认展开前 2 个非空项目
  const idleProjects = [
    { id: 'project:h1//empty1', isEmpty: true, hasActiveAttention: false },
    { id: 'project:h1//a', isEmpty: false, hasActiveAttention: false },
    { id: 'project:h1//empty2', isEmpty: true, hasActiveAttention: false },
    { id: 'project:h1//b', isEmpty: false, hasActiveAttention: false },
    { id: 'project:h1//c', isEmpty: false, hasActiveAttention: false },
  ];
  assert.deepEqual(resolveHomeTreeOpenStates(idleProjects, {}), {
    'project:h1//empty1': false,
    'project:h1//a': true,
    'project:h1//empty2': false,
    'project:h1//b': true,
    'project:h1//c': false,
  });

  // 场景 2：存在任意非空项目有活跃态（waiting 或 running），仅默认展开活跃项目
  const mixedProjects = [
    { id: 'project:h1//a', isEmpty: false, hasActiveAttention: false },
    { id: 'project:h1//b', isEmpty: false, hasActiveAttention: true },
    { id: 'project:h1//c', isEmpty: false, hasActiveAttention: false },
    { id: 'project:h1//d', isEmpty: false, hasActiveAttention: true },
  ];
  assert.deepEqual(resolveHomeTreeOpenStates(mixedProjects, {}), {
    'project:h1//a': false,
    'project:h1//b': true,
    'project:h1//c': false,
    'project:h1//d': true,
  });

  // 场景 3：已保存折叠字典显式值优先，但空项目即使被保存为 true 仍恒为 false
  const saved = {
    'project:h1//empty1': true,
    'project:h1//a': false,
    'project:h1//c': true,
  };
  assert.deepEqual(resolveHomeTreeOpenStates(idleProjects, saved), {
    'project:h1//empty1': false,
    'project:h1//a': false,
    'project:h1//empty2': false,
    'project:h1//b': true,
    'project:h1//c': true,
  });

  // 场景 4：通过 homeTreeProjectMeta 从 HomeProjectRowModel 提取元数据
  const h1 = makeHost('h1', 'Mac', 'darwin');
  const projectsByHost = {
    h1: [makeProject('/p/empty', 'Empty', 10), makeProject('/p/live', 'Live', 20)],
  };
  const sessions = [
    makeSession({ id: 'h1/s0', hostId: 'h1', scratch: true, updatedAt: 100 }),
    makeSession({ id: 'h1/s1', hostId: 'h1', projectPath: '/p/live', projectName: 'Live', phase: 'running', updatedAt: 200 }),
  ];
  const hg = buildHomeGroups(sessions, [], [], null);
  const snap = buildHomeProjectsSnapshot(
    [h1],
    projectsByHost,
    hg.needsYou.concat(hg.running, hg.recent),
    false,
    'computer',
    'custom',
    true,
    [],
  );
  const metas = snap.flatItems.map((row) => homeTreeProjectMeta(row));
  assert.deepEqual(metas, [
    { id: 'project:h1/:none', isEmpty: false, hasActiveAttention: false },
    { id: 'project:h1//p/empty', isEmpty: true, hasActiveAttention: false },
    { id: 'project:h1//p/live', isEmpty: false, hasActiveAttention: true },
  ]);
  assert.deepEqual(resolveHomeTreeOpenStates(metas, {}), {
    'project:h1/:none': false,
    'project:h1//p/empty': false,
    'project:h1//p/live': true,
  });
});

test('limitHomeTreeRows 实现 5 条截断与活跃项保活，且与 orderProjectTreeNodes 配合保持原序', () => {
  // 总数 <= 5 返回全部浅拷贝
  const shortList = [
    { id: '1', active: false },
    { id: '2', active: false },
    { id: '3', active: true },
  ];
  const shortOut = limitHomeTreeRows(shortList, (x) => x.active);
  assert.deepEqual(shortOut, shortList);
  assert.notEqual(shortOut, shortList);

  // 总数 > 5 保留前 5 条以及 5 条之外的活跃项，并保持原序
  const longList = [
    { id: '0', active: false },
    { id: '1', active: false },
    { id: '2', active: true },
    { id: '3', active: false },
    { id: '4', active: false },
    { id: '5', active: false },
    { id: '6', active: true },
    { id: '7', active: false },
    { id: '8', active: true },
  ];
  const limited = limitHomeTreeRows(longList, (x) => x.active, 5);
  assert.deepEqual(
    limited.map((x) => x.id),
    ['0', '1', '2', '3', '4', '6', '8'],
  );

  // 配合 orderProjectTreeNodes：置顶项排最前，其余按最近活跃降序，再截断保活
  const sessions = [
    makeSession({ id: 'h1/s1', updatedAt: 100, phase: 'needs_you', pendingRequestCount: 1 }),
    makeSession({ id: 'h1/s2', updatedAt: 200 }),
    makeSession({ id: 'h1/s3', updatedAt: 300 }),
    makeSession({ id: 'h1/s4', updatedAt: 400 }),
    makeSession({ id: 'h1/s5', updatedAt: 500 }),
    makeSession({ id: 'h1/s6', updatedAt: 600 }),
    makeSession({ id: 'h1/s7', updatedAt: 50, pinnedAt: 1 }),
  ];
  const hg = buildHomeGroups(sessions, [], [], null);
  const allNodes = hg.needsYou.concat(hg.running, hg.recent);
  const ordered = orderProjectTreeNodes(allNodes, 'activity', undefined);
  assert.deepEqual(
    ordered.map((n) => n.id),
    ['h1/s7', 'h1/s6', 'h1/s5', 'h1/s4', 'h1/s3', 'h1/s2', 'h1/s1'],
  );
  const shown = limitHomeTreeRows(ordered, (n) => n.needsYou || n.running, 5);
  // 前 5 条为 s7, s6, s5, s4, s3；排在第 7 位的 s1 处于 needsYou 仍被保活
  assert.deepEqual(
    shown.map((n) => n.id),
    ['h1/s7', 'h1/s6', 'h1/s5', 'h1/s4', 'h1/s3', 'h1/s1'],
  );
});

test('resolveHomeShowBots 与 shouldShowHomeBotsSection 严格遵守方案 A1 规则', () => {
  // 默认自动态（未手动切换）：0 个 Bot 时不占位，有 Bot 时默认显示
  assert.equal(resolveHomeShowBots(null, false), false);
  assert.equal(shouldShowHomeBotsSection(null, false, true), false);
  assert.equal(resolveHomeShowBots(null, true), true);
  assert.equal(shouldShowHomeBotsSection(null, true, false), true);
  assert.equal(shouldShowHomeBotsSection(null, true, true), true);

  // 显式关闭：无论是否有 Bot 或在线主机，首页一律彻底隐藏
  assert.equal(resolveHomeShowBots(false, true), false);
  assert.equal(shouldShowHomeBotsSection(false, true, true), false);

  // 显式开启：有在线主机时允许 0 个 Bot 展示新建入口，全离线且无 Bot 时不画空壳
  assert.equal(resolveHomeShowBots(true, false), true);
  assert.equal(shouldShowHomeBotsSection(true, false, true), true);
  assert.equal(shouldShowHomeBotsSection(true, false, false), false);
});
