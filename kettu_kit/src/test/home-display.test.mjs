import test from 'node:test';
import assert from 'node:assert/strict';
import {
  HOME_DISPLAY_STORAGE_KEYS,
  buildHomeGroups,
  buildHomeProjectsSnapshot,
  homeHostFoldKey,
  moveSequence,
  orderedBySequence,
  parseHomeProjectLayout,
  parseHomeProjectSort,
  removeFromSequence,
  removePrefixFromSequence,
  seedSequence,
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
    projectLayout: 'homeProjectLayout',
    projectSort: 'homeProjectSort',
    showEmptyProjects: 'homeShowEmptyProjects',
    flatProjectOrder: 'homeFlatProjectOrder',
  });
  assert.equal(homeHostFoldKey('host-1'), 'host:host-1');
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
