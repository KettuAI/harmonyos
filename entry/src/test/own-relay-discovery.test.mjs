// 自建中继免账号发现安全存储与刷新链路单元测试：
// - 验证 OwnRelayDiscoveryStore.ets：accessKey 加密存入 AssetStore，Preferences / AppStorage 绝不明文存储
// - 验证 AccountComputers.ets refreshOwnRelayComputers：免账号发现、pinnedHttpGet 强制锁证、maxRedirects: 0、401/404 分类、不触发官方登出
// - 验证 EntryAbility / AccountComputersSection / RemoteAccessPage / AppStore 关键接线与安全不变量

import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';

const VALID_KEY = `krk_${kit.encodeBase64Url(new Uint8Array(32).fill(6))}`;
const VALID_PIN = kit.encodeBase64Url(new Uint8Array(32).fill(11));
const HOST_RELAY_ID = 'eh7ddx5bksrgcytl7bkai36se4';
const HOST_PUBKEY = kit.encodeBase64Url(new Uint8Array(32).fill(3));

function createStoreHarness() {
  const tags = {
    ALIAS: 1,
    SECRET: 2,
    RETURN_TYPE: 3,
    ACCESSIBILITY: 4,
    SYNC_TYPE: 5,
    CONFLICT_RESOLUTION: 6,
  };
  const assetRecords = new Map();
  let failAdd = false;
  const asset = {
    Tag: tags,
    ReturnType: { ALL: 1 },
    Accessibility: { DEVICE_FIRST_UNLOCKED: 2 },
    SyncType: { NEVER: 0 },
    ConflictResolution: { OVERWRITE: 1 },
    ErrorCode: { NOT_FOUND: 24000002 },
    async add(attrs) {
      if (failAdd) {
        throw Object.assign(new Error('asset store unavailable'), { code: 24000001 });
      }
      const alias = kit.utf8Decode(attrs.get(tags.ALIAS));
      assert.equal(attrs.get(tags.SYNC_TYPE), 0);
      assert.equal(attrs.get(tags.ACCESSIBILITY), 2);
      assert.equal(attrs.get(tags.CONFLICT_RESOLUTION), 1);
      assetRecords.set(alias, attrs.get(tags.SECRET));
    },
    async query(query) {
      const alias = kit.utf8Decode(query.get(tags.ALIAS));
      if (!assetRecords.has(alias)) {
        throw Object.assign(new Error('not found'), { code: 24000002 });
      }
      return [new Map([[tags.SECRET, assetRecords.get(alias)]])];
    },
    async remove(query) {
      const alias = kit.utf8Decode(query.get(tags.ALIAS));
      if (!assetRecords.has(alias)) {
        throw Object.assign(new Error('not found'), { code: 24000002 });
      }
      assetRecords.delete(alias);
    },
  };

  const prefsData = new Map();
  const preferences = {
    getPreferencesSync() {
      return {
        getSync(key, fallback) {
          return prefsData.has(key) ? prefsData.get(key) : fallback;
        },
        putSync(key, value) {
          prefsData.set(key, value);
        },
        async flush() {},
      };
    },
  };

  const appStorageMap = new Map();
  const AppStorage = {
    setOrCreate(key, value) {
      appStorageMap.set(key, value);
    },
    get(key) {
      return appStorageMap.get(key);
    },
  };

  const source = readFileSync(new URL('../main/ets/state/OwnRelayDiscoveryStore.ets', import.meta.url), 'utf8')
    .replace(/^import[\s\S]*?from '[^']+';\r?\n/gm, '')
    .replace(/^export /gm, '');

  const bindings = {
    preferences,
    asset,
    AppStorage,
    isOwnRelayAccessKey: kit.isOwnRelayAccessKey,
    isOwnRelayLoopbackHost: kit.isOwnRelayLoopbackHost,
    isOwnRelayOfficialHost: kit.isOwnRelayOfficialHost,
    isValidPin: kit.isValidPin,
    ownRelayDisplayName: kit.ownRelayDisplayName,
    ownRelayKeyTail: kit.ownRelayKeyTail,
    parseHttpOrigin: kit.parseHttpOrigin,
    parseOwnRelayDiscoveryLink: kit.parseOwnRelayDiscoveryLink,
    pinnedTarget: kit.pinnedTarget,
    utf8Decode: kit.utf8Decode,
    utf8Encode: kit.utf8Encode,
  };

  const factory = new Function(
    ...Object.keys(bindings),
    stripTypeScriptTypes(source) +
      '\nreturn { OWN_RELAY_DISCOVERY_SUMMARY_KEY, OwnRelayDiscoveryStore, ownRelayDiscoveryStore, initializeOwnRelayDiscovery, emptyOwnRelayDiscoverySummary };',
  );
  const mod = factory(...Object.values(bindings));
  return {
    mod,
    assetRecords,
    prefsData,
    appStorageMap,
    setFailAdd(v) { failAdd = v; },
  };
}

test('OwnRelayDiscoveryStore 仅把 accessKey 存入 AssetStore，Preferences 与 AppStorage 零明文泄漏', async () => {
  const h = createStoreHarness();
  const store = h.mod.ownRelayDiscoveryStore;
  store.initialize({});
  assert.equal(store.getSummary().configured, false);

  // 非法链接直接拒绝且不写 AssetStore
  const badOfficial = await store.saveLink(`https://relay.kettu.sh#key=${VALID_KEY}`);
  assert.equal(badOfficial.ok, false);
  assert.equal(badOfficial.error, 'invalid_link');
  assert.equal(h.assetRecords.size, 0);

  // 保存合法带 pin 链接
  const saved = await store.saveLink(`https://relay.example.test:7443#key=${VALID_KEY}&pin=${VALID_PIN}`);
  assert.equal(saved.ok, true);
  assert.equal(saved.summary.configured, true);
  assert.equal(saved.summary.url, 'https://relay.example.test:7443');
  assert.equal(saved.summary.label, 'relay.example.test:7443');
  assert.equal(saved.summary.pinned, true);
  assert.equal(saved.summary.pin, VALID_PIN);
  assert.equal(saved.summary.keyTail, kit.ownRelayKeyTail(VALID_KEY));

  // 核心安全不变量：Preferences 与 AppStorage 绝不含完整 accessKey
  const prefsDump = JSON.stringify(Array.from(h.prefsData.entries()));
  const appStorageDump = JSON.stringify(Array.from(h.appStorageMap.entries()));
  assert.equal(prefsDump.includes(VALID_KEY), false);
  assert.equal(appStorageDump.includes(VALID_KEY), false);
  assert.equal(await store.loadAccessKey(), VALID_KEY);

  // 重启恢复只读 Preferences 非敏感摘要，密钥按需从 AssetStore 加载
  const restarted = new h.mod.OwnRelayDiscoveryStore();
  restarted.initialize({});
  assert.equal(restarted.getSummary().configured, true);
  assert.equal(restarted.getSummary().url, 'https://relay.example.test:7443');
  assert.equal(restarted.getSummary().pinned, true);
  assert.equal(await restarted.loadAccessKey(), VALID_KEY);

  // AssetStore 写入失败时返回 storage 错误，且不覆盖原有元数据
  h.setFailAdd(true);
  const failedWrite = await store.saveLink(`https://other.example.test#key=${VALID_KEY}`);
  assert.equal(failedWrite.ok, false);
  assert.equal(failedWrite.error, 'storage');
  assert.equal(store.getSummary().url, 'https://relay.example.test:7443');
  h.setFailAdd(false);

  // clearLink 同时清理 AssetStore、Preferences 和 AppStorage
  await store.clearLink();
  assert.equal(store.getSummary().configured, false);
  assert.equal(h.assetRecords.size, 0);
  assert.equal(await store.loadAccessKey(), null);
  assert.equal(h.appStorageMap.get(h.mod.OWN_RELAY_DISCOVERY_SUMMARY_KEY).configured, false);

  // Preferences 被篡改为官方域时，启动初始化自动丢弃
  h.prefsData.set('url', 'https://relay.kettu.sh');
  const poisoned = new h.mod.OwnRelayDiscoveryStore();
  poisoned.initialize({});
  assert.equal(poisoned.getSummary().configured, false);
});

function createComputersHarness(options = {}) {
  const appStorageMap = new Map();
  const AppStorage = {
    setOrCreate(key, value) { appStorageMap.set(key, value); },
    get(key) { return appStorageMap.get(key); },
  };
  const httpCalls = [];
  const pinnedCalls = [];
  let accountTouched = 0;

  const http = {
    RequestMethod: { GET: 'GET' },
    HttpDataType: { STRING: 'STRING' },
    createHttp: () => ({
      async request(url, opts) {
        httpCalls.push({ url, opts });
        const resp = options.onHttp ? await options.onHttp(url, opts) : { status: 200, body: '{"hosts":[]}' };
        if (resp === null) throw new Error('network error');
        return { responseCode: resp.status, result: resp.body };
      },
      destroy() {},
    }),
  };

  const pinnedHttpGet = async (origin, path, pin, headers, timeoutMs) => {
    pinnedCalls.push({ origin, path, pin, headers, timeoutMs });
    return options.onPinned ? await options.onPinned(origin, path, pin, headers) : null;
  };

  const accountSession = {
    sessionGeneration: 1,
    state: { status: 'signedOut', error: '' },
    async relayToken() { accountTouched++; return null; },
    async clients() { accountTouched++; return null; },
  };

  const relayRegions = {
    relayOn: true,
    supportsRelayTokens: true,
    discoveryEndpoints: () => [],
    officialPinOf: () => null,
    async mainCredential() { accountTouched++; return null; },
  };

  let currentSummary = options.summary;
  let currentAccessKey = options.accessKey;
  const ownRelayDiscoveryStore = {
    getSummary: () => currentSummary,
    loadAccessKey: async () => currentAccessKey,
  };

  const source = readFileSync(new URL('../main/ets/state/AccountComputers.ets', import.meta.url), 'utf8')
    .replace(/^import[\s\S]*?from '[^']+';\r?\n/gm, '')
    .replace(/^export /gm, '');

  const bindings = {
    http,
    AppStorage,
    accountSession,
    ownRelayDiscoveryStore,
    relayRegions,
    pinnedHttpGet,
    collectAccountHosts: kit.collectAccountHosts,
    collectOwnRelayHosts: kit.collectOwnRelayHosts,
    isOwnRelayLoopbackHost: kit.isOwnRelayLoopbackHost,
    isOwnRelayOfficialHost: kit.isOwnRelayOfficialHost,
    isValidPin: kit.isValidPin,
    mapOwnRelayHostsToComputers: kit.mapOwnRelayHostsToComputers,
    mergeAccountComputers: kit.mergeAccountComputers,
    parseHttpOrigin: kit.parseHttpOrigin,
    pinnedTarget: kit.pinnedTarget,
    RELAY_URL: kit.RELAY_URL,
    trustedRelay: kit.trustedRelay,
  };

  const factory = new Function(
    ...Object.keys(bindings),
    stripTypeScriptTypes(source) +
      '\nreturn { OWN_RELAY_COMPUTERS_KEY, refreshOwnRelayComputers, emptyOwnRelayComputers };',
  );
  const mod = factory(...Object.values(bindings));
  return {
    mod,
    appStorageMap,
    httpCalls,
    pinnedCalls,
    getAccountTouched: () => accountTouched,
    setSummary: (s) => { currentSummary = s; },
    setAccessKey: (k) => { currentAccessKey = k; },
  };
}

test('refreshOwnRelayComputers 免账号支持无 pin（maxRedirects:0）与带 pin（pinnedHttpGet）发现及 401/404 分类', async () => {
  const hostsBody = JSON.stringify({
    hosts: [{ id: HOST_RELAY_ID, key: HOST_PUBKEY, name: 'HomeMac', platform: 'darwin' }],
  });

  // 1) 无 pin：走 http.createHttp 且强制 maxRedirects: 0，不触碰官方账号
  const plain = createComputersHarness({
    summary: {
      configured: true,
      url: 'https://relay.home.test',
      label: 'relay.home.test',
      pin: '',
      pinned: false,
      keyTail: 'BBBB',
    },
    accessKey: VALID_KEY,
    onHttp: async () => ({ status: 200, body: hostsBody }),
  });
  await plain.mod.refreshOwnRelayComputers([]);
  assert.equal(plain.getAccountTouched(), 0);
  assert.equal(plain.pinnedCalls.length, 0);
  assert.equal(plain.httpCalls.length, 1);
  assert.equal(plain.httpCalls[0].url, 'https://relay.home.test/v1/hosts');
  assert.equal(plain.httpCalls[0].opts.header.Authorization, `Bearer ${VALID_KEY}`);
  assert.equal(plain.httpCalls[0].opts.maxRedirects, 0);
  const plainState = plain.appStorageMap.get(plain.mod.OWN_RELAY_COMPUTERS_KEY);
  assert.equal(plainState.status, 'ready');
  assert.equal(plainState.computers.length, 1);
  assert.equal(plainState.computers[0].state.kind, 'connect');
  assert.equal(plainState.computers[0].state.host.own, true);

  // 过滤已配对公钥
  await plain.mod.refreshOwnRelayComputers([{ id: HOST_PUBKEY, publicKey: HOST_PUBKEY, name: 'HomeMac', platform: 'darwin' }]);
  assert.equal(plain.appStorageMap.get(plain.mod.OWN_RELAY_COMPUTERS_KEY).computers.length, 0);

  // 2) 带 SPKI pin：强制走 pinnedHttpGet，绝不走普通 http.createHttp
  let pinnedStatus = 200;
  const pinned = createComputersHarness({
    summary: {
      configured: true,
      url: 'https://198.51.100.20:7443',
      label: '198.51.100.20:7443',
      pin: VALID_PIN,
      pinned: true,
      keyTail: 'BBBB',
    },
    accessKey: VALID_KEY,
    onPinned: async () => ({ status: pinnedStatus, body: hostsBody, headers: {} }),
  });
  await pinned.mod.refreshOwnRelayComputers([]);
  assert.equal(pinned.httpCalls.length, 0);
  assert.equal(pinned.pinnedCalls.length, 1);
  assert.equal(pinned.pinnedCalls[0].origin, 'https://198.51.100.20:7443');
  assert.equal(pinned.pinnedCalls[0].path, '/v1/hosts');
  assert.equal(pinned.pinnedCalls[0].pin, VALID_PIN);
  assert.equal(pinned.pinnedCalls[0].headers.Authorization, `Bearer ${VALID_KEY}`);
  assert.equal(pinned.appStorageMap.get(pinned.mod.OWN_RELAY_COMPUTERS_KEY).status, 'ready');

  // 401 -> keyRefused（且不触发官方账号登出或刷新）
  pinnedStatus = 401;
  await pinned.mod.refreshOwnRelayComputers([]);
  assert.equal(pinned.appStorageMap.get(pinned.mod.OWN_RELAY_COMPUTERS_KEY).status, 'keyRefused');
  assert.equal(pinned.getAccountTouched(), 0);

  // 404 -> unsupported
  pinnedStatus = 404;
  await pinned.mod.refreshOwnRelayComputers([]);
  assert.equal(pinned.appStorageMap.get(pinned.mod.OWN_RELAY_COMPUTERS_KEY).status, 'unsupported');

  // 清除配置 -> idle
  pinned.setSummary({ configured: false, url: '', label: '', pin: '', pinned: false, keyTail: '' });
  await pinned.mod.refreshOwnRelayComputers([]);
  assert.equal(pinned.appStorageMap.get(pinned.mod.OWN_RELAY_COMPUTERS_KEY).status, 'idle');
});

test('入口初始化、UI 解耦 signedIn 门控与 RemoteAccessPage 只读 discoverable 契约校验', () => {
  const readEts = (rel) => readFileSync(new URL(`../main/ets/${rel}`, import.meta.url), 'utf8');

  const ability = readEts('entryability/EntryAbility.ets');
  assert.match(ability, /initializeOwnRelayDiscovery\(this\.context\)/);

  const section = readEts('components/AccountComputersSection.ets');
  assert.match(section, /OWN_RELAY_DISCOVERY_SUMMARY_KEY/);
  assert.match(section, /OWN_RELAY_COMPUTERS_KEY/);
  assert.match(section, /if\s*\(this\.ownSummary\.configured\)/);

  const appStore = readEts('state/AppStore.ets');
  assert.match(appStore, /dialOwnRelayHost\(target,\s*dialer\)/);
  assert.match(appStore, /if\s*\(isOwnRelayDiscoveredHost\(discovered\)\)/);

  const remotePage = readEts('pages/RemoteAccessPage.ets');
  assert.match(remotePage, /resolveHostDiscoverableStatus\(/);
  assert.match(remotePage, /raDiscoverableLabel/);
  // RemoteAccessPage 中 discoverable 严格只读，不可通过 patch 远程修改
  assert.doesNotMatch(remotePage, /discoverable\s*:\s*(true|false|on)/);
});
