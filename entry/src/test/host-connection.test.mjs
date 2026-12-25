import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';
import { HostCallError } from '../main/ets/state/HostSessions.ts';
import { parseDeviceActivityList } from '../main/ets/state/HostAdminProtocol.ts';
import * as drafts from '../main/ets/state/ComposerDrafts.ts';

const read = path => readFileSync(new URL(`../main/ets/${path}`, import.meta.url), 'utf8');
const source = path => stripTypeScriptTypes(read(path).replace(/^@Observed\r?\n/gm, ''))
  .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');

function gate() {
  let resolve;
  let reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}

function discoveryFixture() {
  const storage = new Map();
  const requests = [];
  const pinnedRequests = [];
  const account = {
    state: { status: 'signedIn', reading: { account: { id: 'account-one' } } },
    sessionGeneration: 1,
    async clients() { return []; },
    async relayToken() { return null; },
  };
  const regions = {
    relayOn: true,
    supportsRelayTokens: null,
    discoveryEndpoints: () => [{ url: kit.RELAY_URL }],
    officialPinOf: () => null,
    async mainCredential() { return 'fixture-main-credential'; },
  };
  const f = {
    account, regions, requests, pinnedRequests,
    respond: async () => ({ responseCode: 200, result: '{"hosts":[]}' }),
    pinnedRespond: async () => null,
  };
  const http = {
    RequestMethod: { GET: 'GET' }, HttpDataType: { STRING: 'STRING' },
    createHttp: () => ({
      async request(url, options) { requests.push({ url, options }); return f.respond(url, options); },
      destroy() {},
    }),
  };
  const pinnedHttpGet = async (origin, path, pin, headers, timeoutMs) => {
    pinnedRequests.push({ origin, path, pin, headers, timeoutMs });
    return f.pinnedRespond(origin, path, pin, headers, timeoutMs);
  };
  const factory = new Function(...Object.keys(kit), 'pinnedHttpGet', 'http', 'accountSession', 'relayRegions', 'AppStorage',
    source('state/AccountComputers.ets') + '\nreturn { refreshAccountComputers, fetchHosts, ACCOUNT_COMPUTERS_KEY };');
  const loaded = factory(...Object.values(kit), pinnedHttpGet, http, account, regions, {
    get: key => storage.get(key), setOrCreate: (key, value) => storage.set(key, value),
  });
  return Object.assign(f, {
    refresh: loaded.refreshAccountComputers,
    fetchHosts: loaded.fetchHosts,
    state: () => storage.get(loaded.ACCOUNT_COMPUTERS_KEY),
  });
}

test('account discovery includes known keys, uses only the main origin and disables redirects', async () => {
  const f = discoveryFixture();
  const publicKey = kit.encodeBase64Url(new Uint8Array(32));
  f.respond = async () => ({ responseCode: 200, result: JSON.stringify({ hosts: [{
    id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', key: publicKey, name: 'Renamed', platform: 'linux',
  }] }) });
  await f.refresh([{ id: 'saved', publicKey, name: 'Old name', platform: 'linux' }]);
  assert.equal(f.state().status, 'ready');
  assert.deepEqual(f.state().computers.map(row => [row.name, row.state]), [['Renamed', { kind: 'added', hostId: 'saved' }]]);
  assert.equal(f.requests.length, 1);
  assert.equal(f.requests[0].url, kit.RELAY_URL + '/v1/hosts');
  assert.equal(f.requests[0].options.maxRedirects, 0);
  assert.equal(f.requests[0].options.maxLimit, 64 * 1024);
});

test('main discovery transport rejects every non-main origin before sending credentials', async () => {
  const f = discoveryFixture();
  for (const origin of ['https://owner.example', kit.RELAY_URL + '/other', kit.RELAY_URL + '.invalid']) {
    assert.equal(await f.fetchHosts(origin, 'fixture-main-credential'), null);
  }
  assert.equal(f.requests.length, 0);
  assert.equal((await f.fetchHosts(kit.RELAY_URL, 'fixture-main-credential')).status, 200);
  assert.equal(f.requests[0].url, kit.RELAY_URL + '/v1/hosts');
});

test('failed relay and account reads expose unavailable while disabled relays make no request', async () => {
  const f = discoveryFixture();
  f.respond = async () => ({ responseCode: 503, result: '' });
  await f.refresh([]);
  assert.equal(f.state().status, 'unavailable');
  f.regions.relayOn = false;
  f.regions.mainCredential = async () => { assert.fail('disabled relay must not request credentials'); };
  await f.refresh([]);
  assert.equal(f.requests.length, 1);
  f.regions.relayOn = true;
  f.regions.mainCredential = async () => 'fixture-main-credential';
  f.account.clients = async () => null;
  f.respond = async () => ({ responseCode: 200, result: '{"hosts":[]}' });
  await f.refresh([]);
  assert.equal(f.state().status, 'unavailable');
});

test('latest discovery wins and sign-out cannot be overwritten by an old response', async () => {
  const f = discoveryFixture();
  const held = gate();
  const dispatched = gate();
  f.respond = async () => { dispatched.resolve(); return held.promise; };
  const old = f.refresh([]);
  await dispatched.promise;
  f.respond = async () => ({ responseCode: 503, result: '' });
  await f.refresh([]);
  held.resolve({ responseCode: 200, result: '{"hosts":[]}' });
  await old;
  assert.equal(f.state().status, 'unavailable');
  const late = gate();
  const sent = gate();
  f.respond = async () => { sent.resolve(); return late.promise; };
  const pending = f.refresh([]);
  await sent.promise;
  f.account.state = { status: 'signedOut', reading: null };
  await f.refresh([]);
  late.resolve({ responseCode: 200, result: '{"hosts":[]}' });
  await pending;
  assert.deepEqual(f.state(), { status: 'signedOut', computers: [] });
});

test('an account switch clears previous rows and drops in-flight discovery data', async () => {
  const f = discoveryFixture();
  const known = [{ id: 'saved', publicKey: '', name: 'Private desktop', platform: 'linux', account: 'account-one' }];
  await f.refresh(known);
  assert.equal(f.state().computers.length, 1);
  const held = gate();
  f.account.state.reading.account.id = 'account-two';
  f.account.clients = async () => held.promise;
  const pending = f.refresh(known);
  assert.deepEqual(f.state(), { status: 'loading', computers: [] });
  held.resolve([]);
  await pending;
  assert.deepEqual(f.state().computers, []);
});

test('main discovery delegates credentials and retries a refusal only once', async () => {
  const f = discoveryFixture();
  const credentials = [];
  f.regions.mainCredential = async (refused = '') => {
    credentials.push(refused);
    return refused === '' ? 'first-main-credential' : 'renewed-main-credential';
  };
  f.respond = async (_url, options) => options.header.Authorization === 'Bearer first-main-credential'
    ? { responseCode: 401, result: '' }
    : { responseCode: 200, result: '{"hosts":[]}' };
  await f.refresh([]);
  assert.equal(f.state().status, 'ready');
  assert.deepEqual(credentials, ['', 'first-main-credential']);
  assert.deepEqual(f.requests.map((r) => r.url), [kit.RELAY_URL + '/v1/hosts', kit.RELAY_URL + '/v1/hosts']);
  assert.ok(f.requests.every((r) => r.options.maxRedirects === 0));
});

test('main discovery bounds repeated refusal and never retries unchanged or missing credentials', async () => {
  for (const renewed of [null, 'same-credential', 'new-credential']) {
    const f = discoveryFixture();
    let asked = 0;
    f.regions.mainCredential = async () => ++asked === 1 ? 'same-credential' : renewed;
    f.respond = async () => ({ responseCode: 401, result: '' });
    await f.refresh([]);
    assert.equal(asked, 2);
    assert.equal(f.requests.length, renewed === 'new-credential' ? 2 : 1);
    assert.equal(f.state().status, 'unavailable');
  }
});

test('main discovery never refreshes the next session for a late refusal', async () => {
  const f = discoveryFixture();
  const held = gate();
  const sent = gate();
  let asked = 0;
  f.regions.mainCredential = async () => { asked++; return 'old-credential'; };
  f.respond = async () => { sent.resolve(); return held.promise; };
  const pending = f.refresh([]);
  await sent.promise;
  f.account.sessionGeneration++;
  held.resolve({ responseCode: 401, result: '' });
  await pending;
  assert.equal(asked, 1);
  assert.equal(f.requests.length, 1);
});

test('main discovery drops a credential obtained across same-account re-login', async () => {
  const f = discoveryFixture();
  const held = gate();
  f.regions.mainCredential = async () => held.promise;
  const pending = f.refresh([]);
  f.account.sessionGeneration++;
  held.resolve('old-credential');
  await pending;
  assert.equal(f.requests.length, 0);
});

test('same-account re-login clears discovery rows and drops previous responses', async () => {
  const f = discoveryFixture();
  await f.refresh([{ id: 'saved', publicKey: '', name: 'Desktop', platform: 'linux', account: 'account-one' }]);
  assert.equal(f.state().computers.length, 1);
  const held = gate();
  const sent = gate();
  f.respond = async () => { sent.resolve(); return held.promise; };
  const old = f.refresh([]);
  await sent.promise;
  f.account.sessionGeneration++;
  const clients = gate();
  f.account.clients = async () => clients.promise;
  f.respond = async () => ({ responseCode: 503, result: '' });
  const current = f.refresh([]);
  assert.deepEqual(f.state(), { status: 'loading', computers: [] });
  clients.resolve([]);
  await current;
  held.resolve({ responseCode: 200, result: '{"hosts":[]}' });
  await old;
  assert.equal(f.state().status, 'unavailable');
});

test('main discovery cancels a pending retry after sign-in replacement or relay disable', async () => {
  for (const switchAccount of [false, true]) {
    const f = discoveryFixture();
    const held = gate();
    const retrying = gate();
    f.regions.mainCredential = async (refused = '') => {
      if (refused === '') return 'first-credential';
      retrying.resolve();
      return held.promise;
    };
    f.respond = async () => ({ responseCode: 401, result: '' });
    const pending = f.refresh([]);
    await retrying.promise;
    if (switchAccount) f.account.sessionGeneration++;
    else f.regions.relayOn = false;
    held.resolve('new-credential');
    await pending;
    assert.equal(f.requests.length, 1);
  }
});

function storeFixture() {
  const saved = [];
  const pairings = [];
  const links = [];
  const notices = [];
  const account = {
    state: { status: 'signedIn', reading: { account: { id: 'account-one' } } },
    async relayToken() { return { token: 'fixture-relay-token' }; },
  };
  const regions = {
    relayOn: true, onStateChange: null,
    async mainCredential() { return 'fixture-main-credential'; },
    async token(refused = '') { return this.mainCredential(refused); },
    resolveEndpoints: () => [kit.RELAY_URL],
    resolveTargets: () => [{ origin: kit.RELAY_URL, pin: null, sendsToken: true }],
    officialPinOf: () => null,
    setHostRoutePreference() {},
    regionName: origin => origin === 'https://hk.relay.kettu.sh' ? 'Hong Kong' : null,
    signedList: () => ({ key: 'fixture', payload: 'fixture', signature: 'fixture' }),
    preferredRegions: () => ['main'],
    accountChanged() { notices.push(['accountChanged']); },
    dialed(origin, attempt) { notices.push(['dialed', origin, attempt]); },
    async registerOwnRelays(relays) { notices.push(['own', relays]); },
    async adoptHostOwn(id, raw) { notices.push(['hostOwn', id, raw]); },
    failed(origin) { notices.push(origin === undefined ? ['failed'] : ['failed', origin]); },
    regionPenalty(origin) { return f.penalties?.[origin] ?? 0; },
  };
  const f = { account, regions, saved, pairings, links, notices, LiveHost: null, appVersion: '0.1.7',
    key: async () => ({ publicKey: new Uint8Array(32), privateKey: new Uint8Array(32) }) };
  class Pairing {
    constructor(host, key, hello, connect, onStep, compression) {
      this.onStep = onStep;
      this.key = key;
      this.hello = hello;
      this.connect = connect;
      this.compression = compression;
      pairings.push(this);
    }
    async run() { this.running = true; }
    cancel() { this.cancelled = true; }
    async confirm() { this.onStep({ kind: 'compare', code: '123456', matched: true }); }
  }
  class LiveHost {
    constructor(options, callbacks) { Object.assign(this, { options, callbacks, controls: [], relayUpdates: [], routePrefs: [], retries: 0 }); links.push(this); }
    static async savePairedHost(host, privateKey) { saved.push(host); if (f.save) await f.save(); }
    static async updatePairedHost(host) { saved.push({ updated: host }); }
    static async loadPairedHosts() { return { hosts: [], unreadable: [], copied: [], copyProblem: '' }; }
    static async forgetHost() {}
    setForeground() {}
    networkChanged() {}
    accountChanged() { this.accountChanges = (this.accountChanges ?? 0) + 1; }
    relayChanged() {}
    relayRegionsChanged() { this.regionChanges = (this.regionChanges ?? 0) + 1; }
    relayDrained(origin) { this.drained = (this.drained ?? []).concat(origin); }
    setRelayPreference(pref) { this.routePrefs.push(pref); }
    updateHostRelay(relay, lastRelay) { this.relayUpdates.push({ relay, lastRelay }); }
    retry() { this.retries++; }
    disconnect() {}
    async sendControl(raw) { this.controls.push(JSON.parse(raw)); }
  }
  f.LiveHost = LiveHost;
  class CompressionStub {}
  const deps = { ...kit, ...drafts, PreferencesDraftStorage: class { read() { return ''; } async write() {} },
    HostCallError, parseDeviceActivityList, AccountPairing: Pairing, LiveHost, accountSession: account, relayRegions: regions,
    HarmonyTransportDialer: class {},
    HarmonyChannelCompression: CompressionStub,
    i18n: { System: { getSystemLanguage: () => 'en' } },
    dialAccountHost: async (_target, _dialer, options) => { f.dialOptions = options; return null; },
    dialOwnRelayHost: async (target, dialer) => { f.ownDialCalls = (f.ownDialCalls ?? []).concat([{ target, dialer }]); return null; },
    ownRelayDiscoveryStore: {
      saveLink: async (raw) => { f.savedOwnLinks = (f.savedOwnLinks ?? []).concat([raw]); return { ok: true }; },
      clearLink: async () => { f.clearedOwnLinks = (f.clearedOwnLinks ?? 0) + 1; },
      getSummary: () => ({ configured: false, url: '', label: '', pin: '', pinned: false, keyTail: '' }),
    },
    getAppVersionName: () => f.appVersion,
    deviceKey: () => f.key(), deviceInfo: { marketName: 'Test', osFullName: 'HarmonyOS' },
    refreshAccountComputers: async known => {
      notices.push(['discovery', known]);
      return f.discoveredHosts ? f.discoveredHosts(known) : null;
    },
    refreshOwnRelayComputers: async known => {
      notices.push(['ownDiscovery', known]);
    } };
  const Store = new Function(...Object.keys(deps), source('state/AppStore.ets') + '\nreturn AppStore;')(...Object.values(deps));
  f.store = new Store();
  return f;
}

const computer = { state: { kind: 'connect', host: { relayId: 'aaaaaaaaaaaaaaaaaaaaaaaaaa',
  publicKey: kit.encodeBase64Url(new Uint8Array(32)), name: 'Desktop', platform: 'linux', relays: [kit.RELAY_URL] } } };

test('closing or replacing the pairing sheet during key loading prevents a late pairing', async () => {
  for (const rejected of [false, true]) {
    const f = storeFixture();
    const held = gate();
    f.key = () => held.promise;
    const pending = f.store.pairWithComputer(computer);
    f.store.openPairingSheet();
    if (rejected) held.reject(new Error('key unavailable'));
    else held.resolve({ publicKey: new Uint8Array(32), privateKey: new Uint8Array(32) });
    await pending;
    assert.equal(f.pairings.length, 0);
    assert.equal(f.store.pairing.kind, 'link');
    assert.equal(f.store.pairing.step, 'input');
  }
});

test('account comparison publishes matched and a late save preserves a newer sheet', async () => {
  const f = storeFixture();
  await f.store.pairWithComputer(computer);
  assert.ok(f.pairings[0].compression !== undefined, 'AccountPairing must receive channel compression');
  f.pairings[0].onStep({ kind: 'compare', code: '123456', matched: false });
  f.store.confirmPairing();
  await Promise.resolve();
  assert.equal(f.store.pairing.matched, true);
  const saved = gate();
  f.save = () => saved.promise;
  f.store.reconnect = async () => {};
  const host = { id: 'host', hostKey: 'host', name: 'Desktop', platform: 'linux', version: '1', route: 'relay', addresses: [] };
  const pending = f.store.finishAccountPairing(host, f.pairings[0].key.privateKey, f.store.pairingGeneration);
  f.store.openPairingSheet();
  saved.resolve();
  await pending;
  assert.equal(f.saved.length, 1);
  assert.equal(f.store.hosts.length, 1);
  assert.equal(f.store.pairing.kind, 'link');
  assert.equal(f.store.pairing.step, 'input');
  assert.equal(f.store.pairing.active, true);
});

test('pairing and live host delegate main credentials to the region store', async () => {
  const f = storeFixture();
  const refusedCredentials = [];
  f.regions.mainCredential = async (refused = '') => {
    refusedCredentials.push(refused);
    return refused === 'refused-credential' ? null : 'fixture-main-credential';
  };
  await f.store.pairWithComputer(computer);
  await f.pairings[0].connect();
  const link = f.store.newLink('host');
  assert.equal(f.pairings[0].hello().client.version, '0.1.7');
  assert.equal(link.options.appVersion, '0.1.7');
  f.appVersion = '0.2.0';
  assert.equal(f.pairings[0].hello().client.version, '0.2.0');
  assert.equal(f.store.newLink('host-v2').options.appVersion, '0.2.0');
  assert.equal(await f.dialOptions.getMainRelayToken(''), 'fixture-main-credential');
  assert.equal(await f.dialOptions.getMainRelayToken('refused-credential'), null);
  assert.equal(await link.options.getMainRelayToken(), 'fixture-main-credential');
  assert.equal(await link.options.getMainRelayToken('refused-credential'), null);
  assert.deepEqual(refusedCredentials, ['', 'refused-credential', '', 'refused-credential']);
  assert.equal(await f.dialOptions.getRelayToken(''), 'fixture-relay-token');
  assert.equal(await link.options.getRelayToken(), 'fixture-relay-token');
});

test('store forwards current account and keeps owner relay available while signed out', async () => {
  const f = storeFixture();
  f.store.accountChanged();
  const link = f.store.newLink('host');
  f.store.connections.set('host', link);
  assert.equal(link.options.getAccount(), 'account-one');
  f.account.state = { status: 'signedOut', reading: null };
  f.store.accountChanged();
  assert.equal(link.options.getAccount(), undefined);
  assert.equal(link.accountChanges, 1);
  const relay = { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls: [kit.RELAY_URL] };
  assert.deepEqual(link.options.resolveRelayEndpoints(relay), []);
  relay.own = { url: 'https://owner.example', pin: kit.encodeBase64Url(new Uint8Array(32)) };
  assert.deepEqual(link.options.resolveRelayEndpoints(relay), [relay.own.url]);
});

test('store forwards host relay information and resends preferences on every connection', async () => {
  const f = storeFixture();
  const link = f.store.newLink('host');
  f.store.connections.set('host', link);
  const host = { id: 'host', hostKey: 'host', name: 'Desktop', platform: 'linux', version: '1', route: 'direct',
    addresses: [], relay: { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls: [kit.RELAY_URL] } };
  f.store.savedHosts.set('host', host);
  f.store.clients.set('host', { wire: { identify() {}, listSessions: () => ({ id: 1 }) }, async call() {} });
  link.callbacks.onReceive(JSON.stringify({ type: 'relay.own', own: null }));
  assert.equal(f.notices[0][0], 'hostOwn');
  for (let round = 0; round < 2; round++) {
    f.store.connected(host, true, 'phone');
    await Promise.resolve();
    await Promise.resolve();
  }
  assert.equal(link.controls.length, 2);
  assert.equal(f.notices.some(notice => notice[0] === 'own'), true);
});

function listHost(f, id, answer) {
  const host = { id, name: id, platform: 'linux', version: '1', route: 'direct', addresses: [] };
  const link = f.store.newLink(id);
  f.store.connections.set(id, link);
  let requests = 0;
  const client = { wire: { identify() {}, listSessions: () => ({ id: ++requests }) }, call: answer };
  f.store.clients.set(id, client);
  return { link, client, host, requests: () => requests };
}

test('a cold start repeats a failed list read on the connected link without user input', async () => {
  const f = storeFixture();
  const h = listHost(f, 'one', async request => { if (request.id === 1) throw new Error('invalid_message'); });
  h.link.callbacks.onConnected(h.host, false, 'phone');
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(h.requests(), 2);
  assert.deepEqual(f.store.failedListHosts, []);
  assert.equal(f.store.hosts[0].signal, 'connected');
  h.link.callbacks.onState('reconnecting');
  h.link.callbacks.onConnected(h.host, true, 'phone');
  assert.equal(h.requests(), 2);
});

test('a persistent list failure belongs to its host and clears on foreground recovery', async () => {
  const f = storeFixture();
  let unavailable = true;
  const a = listHost(f, 'one', async () => { if (unavailable) throw new Error('unavailable'); });
  const b = listHost(f, 'two', async () => {});
  a.link.callbacks.onConnected(a.host, false, 'phone');
  b.link.callbacks.onConnected(b.host, false, 'phone');
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(f.store.failedListHosts, ['one']);
  assert.equal(a.requests(), 2);
  unavailable = false;
  f.store.setForeground(false);
  f.store.setForeground(true);
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(f.store.failedListHosts, []);
  assert.equal(a.requests(), 3);
  assert.equal(b.requests(), 1);
});

test('a list lost while offline is fetched on resume and stale failures cannot undo a newer read', async () => {
  const f = storeFixture();
  const first = gate();
  const late = gate();
  const h = listHost(f, 'one', async request => {
    if (request.id === 1) return first.promise;
    if (request.id === 3) return late.promise;
  });
  h.link.callbacks.onConnected(h.host, false, 'phone');
  h.link.callbacks.onState('reconnecting');
  first.reject(new Error('offline'));
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(h.requests(), 1);
  h.link.callbacks.onConnected(h.host, true, 'phone');
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(h.requests(), 2);
  const pending = f.store.loadHostList('one', h.client);
  await f.store.loadHostList('one', h.client);
  late.reject(new Error('host_restarted'));
  await pending;
  assert.equal(h.requests(), 4);
  assert.deepEqual(f.store.failedListHosts, []);
});

test('host region adoption notifies the current connection after completion and ignores a replaced link', async () => {
  const f = storeFixture();
  const link = f.store.newLink('host');
  f.store.connections.set('host', link);
  f.store.savedHosts.set('host', { relay: { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls: [kit.RELAY_URL] } });
  const first = gate();
  f.regions.adoptHostRegions = async () => first.promise;
  link.callbacks.onReceive(JSON.stringify({ type: 'relay.regions' }));
  assert.equal(link.regionChanges, undefined);
  first.resolve();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(link.regionChanges, 1);
  const late = gate();
  f.regions.adoptHostRegions = async () => late.promise;
  link.callbacks.onReceive(JSON.stringify({ type: 'relay.regions' }));
  const replacement = f.store.newLink('host');
  f.store.connections.set('host', replacement);
  late.resolve();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(link.regionChanges, 1);
  assert.equal(replacement.regionChanges, undefined);
});

test('relay drain records its origin and notifies only the live host instance', () => {
  const f = storeFixture();
  const link = f.store.newLink('host');
  f.store.connections.set('host', link);
  const origins = [];
  f.regions.noteDrain = origin => origins.push(origin);
  link.options.onRelayDrain(kit.RELAY_URL);
  assert.deepEqual(link.drained, [kit.RELAY_URL]);
  const replacement = f.store.newLink('host');
  f.store.connections.set('host', replacement);
  link.options.onRelayDrain('https://hk.relay.kettu.sh');
  assert.deepEqual(origins, [kit.RELAY_URL, 'https://hk.relay.kettu.sh']);
  assert.deepEqual(link.drained, [kit.RELAY_URL]);
  assert.equal(replacement.drained, undefined);
});

test('computer UI uses connection states, reasons and account recovery controls', () => {
  const method = read('pages/HostsView.ets').split('  private connectionLabel')[1].split('\n  build()')[0];
  const Factory = new Function('sessionStrings', stripTypeScriptTypes(`class View { connectionLabel${method} }`) + '\nreturn View;');
  const View = Factory(() => ({ connecting: 'connecting', reconnecting: 'reconnecting', otherAccount: 'other-account' }));
  const view = new View();
  view.strings = { language: 'en', connStatusUnreachable: 'unreachable', connectionOffline: 'offline' };
  assert.equal(view.connectionLabel({ connection: 'offline', signal: 'reconnecting' }), 'reconnecting');
  assert.equal(view.connectionLabel({ connection: 'offline', signal: 'unreachable' }), 'unreachable');
  assert.equal(view.connectionLabel({ connection: 'offline', connectionReason: 'other_account' }), 'other-account');
  assert.match(read('pages/Index.ets'), /@Watch\('syncHostAccount'\)/);
  assert.match(read('pages/PairingSheet.ets'), /pairing\.matched === true/);
  assert.match(read('components/AccountComputersSection.ets'), /devices\.status === 'unavailable'/);
  assert.match(read('components/AccountComputersSection.ets'), /Button\(this\.strings\.acctConnect\)/);
});

test('accountChanged wakes relayRegions, empty relay.prefer is suppressed, and relay.own notifies after adoption', async () => {
  const f = storeFixture();
  f.store.accountChanged();
  assert.equal(f.notices.some(notice => notice[0] === 'accountChanged'), true);
  const link = f.store.newLink('host');
  f.store.connections.set('host', link);
  assert.equal(link.options.isOfficialRelayAllowed(), true);
  link.options.onRelayAttempted('https://hk.relay.kettu.sh', 'unreachable');
  assert.deepEqual(f.notices.at(-1), ['dialed', 'https://hk.relay.kettu.sh', 'unreachable']);
  f.penalties = { 'https://hk.relay.kettu.sh': 180 };
  assert.equal(link.options.getRelayPenalty('https://hk.relay.kettu.sh'), 180);
  assert.equal(link.options.getRelayPenalty('https://own.example'), 0);
  link.options.onRelayFailed('https://hk.relay.kettu.sh');
  assert.deepEqual(f.notices.at(-1), ['failed', 'https://hk.relay.kettu.sh']);

  // Empty preferredRegions must not send relay.prefer or poison preferSent cache.
  f.regions.preferredRegions = () => [];
  const host = { id: 'host', hostKey: 'host', name: 'Desktop', platform: 'linux', version: '1', route: 'relay',
    addresses: [], relay: { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls: [kit.RELAY_URL] }, lastRelay: 'https://hk.relay.kettu.sh' };
  f.store.savedHosts.set('host', host);
  f.store.clients.set('host', { wire: { identify() {}, listSessions: () => ({ id: 1 }) }, async call() {} });
  f.store.connected(host, true, 'phone');
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(link.controls.length, 0);
  assert.equal(f.store.hosts[0].relayRegion, 'Hong Kong');

  f.regions.preferredRegions = () => ['hk-1'];
  await f.store.syncRelayPrefer('host');
  assert.equal(link.controls.length, 1);
  assert.deepEqual(link.controls[0].regions, ['hk-1']);

  const ownGate = gate();
  f.regions.adoptHostOwn = async () => ownGate.promise;
  link.callbacks.onReceive(JSON.stringify({ type: 'relay.own', own: { url: 'https://own.example', rtt: 4 } }));
  assert.equal(link.regionChanges, undefined);
  ownGate.resolve();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(link.regionChanges, 1);
});

test('account discovery queries active verified regional IP nodes with SPKI pin, deduplicates by relayId, and survives blocked main', async () => {
  const f = discoveryFixture();
  const cnOrigin = 'https://47.77.214.74:34945';
  const cnPin = kit.encodeBase64Url(new Uint8Array(32).fill(7));
  const hkOrigin = 'https://hk.relay.kettu.sh';
  const pubKey = kit.encodeBase64Url(new Uint8Array(32).fill(2));
  const rowJson = JSON.stringify({
    hosts: [{ id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', key: pubKey, name: 'Studio', platform: 'darwin' }],
  });

  f.account.relayToken = async () => ({ token: 'scoped-discovery-token' });
  f.regions.supportsRelayTokens = true;
  f.regions.discoveryEndpoints = () => [{ url: cnOrigin, pin: cnPin }, { url: hkOrigin }, { url: kit.RELAY_URL }];
  f.regions.officialPinOf = origin => origin === cnOrigin ? cnPin : null;
  f.respond = async url => {
    if (url.startsWith(kit.RELAY_URL)) throw new Error('main relay blocked');
    if (url === hkOrigin + '/v1/hosts') return { responseCode: 200, result: rowJson };
    return { responseCode: 503, result: '' };
  };
  f.pinnedRespond = async (origin, path, pin, headers) => {
    assert.equal(origin, cnOrigin);
    assert.equal(path, '/v1/hosts');
    assert.equal(pin, cnPin);
    assert.equal(headers.Authorization, 'Bearer scoped-discovery-token');
    return { status: 200, body: rowJson, headers: {} };
  };

  const listed = await f.refresh([]);
  assert.equal(f.state().status, 'ready');
  assert.equal(listed.length, 1);
  assert.deepEqual(listed[0].relays, [cnOrigin, hkOrigin]);
  assert.deepEqual(listed[0].relayEndpoints, [{ url: cnOrigin, pin: cnPin }, { url: hkOrigin }]);
  assert.equal(f.pinnedRequests.length, 1);

  // Untrusted origin or mismatched pin is rejected even when allowRegional = true.
  assert.equal(await f.fetchHosts('https://evil.example', 'scoped-discovery-token', true), null);
  assert.equal(await f.fetchHosts(cnOrigin, 'scoped-discovery-token', true, kit.encodeBase64Url(new Uint8Array(32).fill(9))), null);
});

test('same-account offline relay auto-heal updates offline host relay metadata, reconnects, and skips online or rejected hosts', async () => {
  const f = storeFixture();
  const offlineKey = kit.encodeBase64Url(new Uint8Array(32).fill(11));
  const onlineKey = kit.encodeBase64Url(new Uint8Array(32).fill(12));
  const rejectedKey = kit.encodeBase64Url(new Uint8Array(32).fill(13));
  const cnOrigin = 'https://47.77.214.74:34945';

  const offlineHost = { id: offlineKey, hostKey: offlineKey, name: 'OfflineMac', platform: 'darwin', version: '1', route: 'direct', addresses: [] };
  const onlineHost = { id: onlineKey, hostKey: onlineKey, name: 'OnlineMac', platform: 'darwin', version: '1', route: 'relay', addresses: [],
    relay: { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls: [kit.RELAY_URL] } };
  const rejectedHost = { id: rejectedKey, hostKey: rejectedKey, name: 'OtherAcct', platform: 'linux', version: '1', route: 'direct', addresses: [] };

  const offlineLink = f.store.newLink(offlineKey);
  const onlineLink = f.store.newLink(onlineKey);
  const rejectedLink = f.store.newLink(rejectedKey);
  f.store.connections.set(offlineKey, offlineLink);
  f.store.connections.set(onlineKey, onlineLink);
  f.store.connections.set(rejectedKey, rejectedLink);
  f.store.savedHosts.set(offlineKey, offlineHost);
  f.store.savedHosts.set(onlineKey, onlineHost);
  f.store.savedHosts.set(rejectedKey, rejectedHost);
  f.store.showHost(offlineHost, 'unreachable');
  f.store.showHost(onlineHost, 'connected');
  f.store.showHost(rejectedHost, 'unreachable', 'other_account');

  f.discoveredHosts = () => [
    { relayId: 'bbbbbbbbbbbbbbbbbbbbbbbbbb', publicKey: offlineKey, name: 'OfflineMac', platform: 'darwin', relays: [cnOrigin, kit.RELAY_URL] },
    { relayId: 'cccccccccccccccccccccccccc', publicKey: onlineKey, name: 'OnlineMac', platform: 'darwin', relays: [cnOrigin] },
    { relayId: 'dddddddddddddddddddddddddd', publicKey: rejectedKey, name: 'OtherAcct', platform: 'linux', relays: [kit.RELAY_URL] },
  ];

  await f.store.refreshDevices();

  // Offline host healed, persisted, and triggered relay update + reconnect!
  assert.equal(f.store.savedHosts.get(offlineKey).relay.id, 'bbbbbbbbbbbbbbbbbbbbbbbbbb');
  assert.equal(f.store.savedHosts.get(offlineKey).lastRelay, cnOrigin);
  assert.equal(offlineLink.relayUpdates.length, 1);
  assert.equal(offlineLink.relayUpdates[0].lastRelay, cnOrigin);
  assert.equal(f.saved.some(entry => entry.updated?.id === offlineKey), true);

  // Already-online host and other_account host were NOT touched.
  assert.equal(onlineLink.relayUpdates.length, 0);
  assert.equal(f.store.savedHosts.get(onlineKey).relay.id, 'aaaaaaaaaaaaaaaaaaaaaaaaaa');
  assert.equal(rejectedLink.relayUpdates.length, 0);
  assert.equal(f.store.savedHosts.get(rejectedKey).relay, undefined);

  // Per-host route preference updates summary, persists, and notifies link ('follow' is omitted default; 'auto' is explicit).
  f.store.setHostRelayPreference(offlineKey, 'own');
  assert.equal(f.store.savedHosts.get(offlineKey).relayPreference, 'own');
  assert.equal(f.store.hosts.find(h => h.id === offlineKey).relayPreference, 'own');
  assert.deepEqual(offlineLink.routePrefs, ['own']);
  f.store.setHostRelayPreference(offlineKey, 'official');
  assert.equal(f.store.hosts.find(h => h.id === offlineKey).relayPreference, 'official');
  assert.deepEqual(offlineLink.routePrefs, ['own', 'official']);
  f.store.setHostRelayPreference(offlineKey, 'auto');
  assert.equal(f.store.savedHosts.get(offlineKey).relayPreference, 'auto');
  assert.equal(f.store.hosts.find(h => h.id === offlineKey).relayPreference, 'auto');
  assert.deepEqual(offlineLink.routePrefs, ['own', 'official', 'auto']);
  f.store.setHostRelayPreference(offlineKey, 'prefer:own:https://nas.example:7443');
  assert.equal(f.store.savedHosts.get(offlineKey).relayPreference, 'prefer:own:https://nas.example:7443');
  f.store.setHostRelayPreference(offlineKey, 'follow');
  assert.equal(f.store.savedHosts.get(offlineKey).relayPreference, undefined);
  assert.equal(f.store.hosts.find(h => h.id === offlineKey).relayPreference, 'follow');
  assert.deepEqual(offlineLink.routePrefs, ['own', 'official', 'auto', 'prefer:own:https://nas.example:7443', 'follow']);
});

test('Phase 2 connection & remote-access ArkUI pages uphold D2-D4, TurnDots, and zero-leak contracts', () => {
  const hostsView = read('pages/HostsView.ets');
  assert.doesNotMatch(hostsView, /LoadingProgress/);
  assert.match(hostsView, /RouteSegmentButton\(/, 'Dual-relay host detail must expose 3-way route segmented control');
  assert.match(hostsView, /setHostRelayPreference\(hostId, pref\)/);
  assert.match(hostsView, /RemoteAccessPage\(/, 'HostsView must navigate to RemoteAccessPage');
  assert.match(hostsView, /hostOneWayNote/, 'Host detail must state D4 one-way pairing');
  assert.match(hostsView, /reopenPairingRequestSheet\(\)/, 'HostsView top banner must reopen collapsed approval requests');
  assert.doesNotMatch(hostsView, /reversePair|pairBack/i, 'D4 strictly forbids reverse-pair shortcuts');

  const remotePage = read('pages/RemoteAccessPage.ets');
  assert.doesNotMatch(remotePage, /LoadingProgress/, 'RemoteAccessPage must use TurnDots, never LoadingProgress');
  assert.match(remotePage, /TurnDots\(/);
  assert.match(remotePage, /RevokeConfirmDialog\(/);
  assert.match(remotePage, /measureHostRemoteRelays\(/);

  const acctSection = read('components/AccountComputersSection.ets');
  assert.doesNotMatch(acctSection, /LoadingProgress/);
  assert.match(acctSection, /TurnDots\(/);
  assert.match(acctSection, /acctRefresh/);

  const pairingSheet = read('pages/PairingSheet.ets');
  assert.doesNotMatch(pairingSheet, /LoadingProgress/);
  assert.match(pairingSheet, /TurnDots\(/);
  assert.doesNotMatch(pairingSheet, /reversePair|pairBack/i);
});

test('AppStore loads remote access status/settings, receives remote.changed push events, and revokes devices', async () => {
  const f = storeFixture();
  const hostId = 'host-ra';
  const host = {
    id: hostId,
    hostKey: hostId,
    name: 'Mac Studio',
    platform: 'darwin',
    version: '0.1.47',
    route: 'relay',
    addresses: ['192.168.1.20'],
    relay: { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls: [kit.RELAY_URL], own: { url: 'https://own.corp:7443', pin: 'pin-1' } },
  };
  f.store.savedHosts.set(hostId, host);
  f.store.showHost(host, 'connected');
  f.store.hostDeviceIds.set(hostId, 'dev-harmony');

  const calls = [];
  f.store.clients.set(hostId, {
    wire: {
      request(method, params) { return { id: calls.length + 1, method, params }; },
    },
    async call(req) {
      calls.push({ method: req.method, params: req.params });
      if (req.method === 'remote.status') {
        return {
          result: {
            state: 'running',
            hostName: 'Mac Studio',
            online: ['dev-harmony'],
            devices: [
              { id: 'dev-harmony', name: 'Mate 70', platform: 'HarmonyOS', kind: 'harmonyos' },
              { id: 'dev-ipad', name: 'Work iPad', platform: 'iOS', kind: 'ios' },
            ],
            relay: {
              state: 'connected',
              regions: [{ id: 'jp', name: 'Tokyo', url: 'https://jp.relay.kettu.sh', state: 'connected', rtt: 18 }],
              own: { url: 'https://own.corp:7443', state: 'connected', enabled: true, pinned: true, rtt: 9 },
            },
          },
        };
      }
      if (req.method === 'settings.get') {
        return {
          result: { remote: { enabled: true, name: 'Mac Studio', relay: true, ownRelayEnabled: true, ownRelay: { url: 'https://own.corp:7443' } } },
        };
      }
      return { result: { ok: true } };
    },
  });

  await f.store.loadHostRemoteAccess(hostId);
  const status = f.store.remoteStatusForHost(hostId);
  const settings = f.store.remoteSettingsForHost(hostId);
  assert.ok(status);
  assert.ok(settings);
  assert.equal(status.devices.length, 2);
  assert.equal(status.officialRegions[0].label, 'Tokyo');
  assert.equal(settings.officialRelay, true);
  assert.equal(settings.ownRelayEnabled, true);

  // Dual-relay capabilities reflect saved host metadata cleanly.
  const caps = f.store.hostRelayCapabilities(hostId);
  assert.equal(kit.isDualRelayHost(caps), true);
  assert.equal(caps.ownPinned, true);

  // Live push update refreshes cached remote status immediately.
  f.store.receiveUpdate(hostId, {
    remoteChanged: {
      state: 'running',
      hostName: 'Studio Renamed',
      online: ['dev-harmony', 'dev-ipad'],
      devices: status.devices,
      relay: { state: 'connected', regions: [] },
    },
  });
  assert.equal(f.store.remoteStatusForHost(hostId).hostName, 'Studio Renamed');
  assert.equal(f.store.remoteStatusForHost(hostId).devices.every(d => d.online), true);

  // Revoking another device returns removedSelf=false; revoking current device returns removedSelf=true.
  assert.equal(await f.store.removeHostPairedDevice(hostId, 'dev-ipad'), false);
  assert.equal(await f.store.removeHostPairedDevice(hostId, 'dev-harmony'), true);
});

function remoteFixture(answer) {
  const f = storeFixture();
  const calls = [];
  f.store.savedHosts.set('host-a', {});
  f.store.requestHost = async (hostId, method, params) => {
    calls.push({ method, params });
    return answer(method, params);
  };
  f.store.remoteAccessStatusByHost = { 'host-a': { devices: [{ id: 'dev-one', name: 'Phone' }, { id: 'dev-two', name: 'Tablet' }] } };
  return { store: f.store, calls };
}

test('activity is asked for each paired device and listed newest first', async () => {
  const { store, calls } = remoteFixture((method, params) => params.id === 'dev-one'
    ? [{ at: 30, kind: 'connected' }, { at: 10, kind: 'session-created', sessionId: 's1', title: null }]
    : [{ at: 20, kind: 'terminal-opened', projectPath: '/work/site' }]);
  const list = await store.fetchHostDeviceActivity('host-a');
  assert.deepEqual(calls, [
    { method: 'remote.activity', params: { id: 'dev-one' } },
    { method: 'remote.activity', params: { id: 'dev-two' } },
  ]);
  assert.deepEqual(list.map(e => [e.at, e.kind, e.deviceName, e.title, e.projectPath]), [
    [30, 'connected', 'Phone', '', ''],
    [20, 'terminal-opened', 'Tablet', '', '/work/site'],
    [10, 'session-created', 'Phone', '', ''],
  ]);
});

test('activity that cannot be read is not shown as none', async () => {
  const part = remoteFixture((method, params) => {
    if (params.id === 'dev-one') throw new Error('gone');
    return [{ at: 1, kind: 'connected' }];
  });
  assert.equal((await part.store.fetchHostDeviceActivity('host-a')).length, 1);
  const none = remoteFixture(() => { throw new Error('gone'); });
  await assert.rejects(none.store.fetchHostDeviceActivity('host-a'));
});

test('a device the computer did not rename or remove is not taken as done', async () => {
  const { store } = remoteFixture(method => method === 'remote.renameDevice' ? 'not_renamed' : 'not_removed');
  await assert.rejects(store.renameHostPairedDevice('host-a', 'dev-one', 'Desk phone'));
  await assert.rejects(store.removeHostPairedDevice('host-a', 'dev-one'));
});

test('AppStore sets authoritative relayIsOwn, preserves load metrics in refreshHostRelayLabels, hot-updates relay.own, and isolates own drain', async () => {
  const f = storeFixture();
  const bareIp = 'https://47.77.214.74:34945';
  const ownOrigin = 'https://198.51.100.20:7443';
  const drainLog = [];
  f.regions.noteDrain = (origin, official) => drainLog.push([origin, official]);
  let regionLabel = null;
  let originRtt = null;
  f.regions.regionName = origin => origin === bareIp ? regionLabel : null;
  f.regions.rttForOrigin = origin => origin === bareIp ? originRtt : null;

  const link = f.store.newLink('host-ip');
  link.loadSupported = true;
  f.store.connections.set('host-ip', link);
  f.store.clients.set('host-ip', { wire: { identify() {}, listSessions: () => ({ id: 1 }) }, async call() {} });

  // 1) Official bare-IP connection has relayIsOwn === false even without a loaded region name yet.
  const host = {
    id: 'host-ip',
    hostKey: 'host-ip',
    name: 'Studio',
    platform: 'darwin',
    version: '0.1.54',
    route: 'relay',
    addresses: [],
    relay: { id: 'aaaaaaaaaaaaaaaaaaaaaaaaaa', urls: [kit.RELAY_URL] },
    lastRelay: bareIp,
    lastRelayOwn: false,
    relayPreference: 'own',
  };
  f.store.connected(host, false, 'dev-1');
  const initialRow = f.store.hosts.find(h => h.id === 'host-ip');
  assert.equal(initialRow.relayOrigin, bareIp);
  assert.equal(initialRow.relayIsOwn, false);
  assert.equal(initialRow.loadSupported, true);

  // Inject live CPU/memory metrics and verify refreshHostRelayLabels preserves them while hot-updating region & latency.
  initialRow.cpuPercent = 37;
  initialRow.memoryPercent = 64;
  regionLabel = 'Shanghai';
  originRtt = 16;
  const revBefore = f.store.hostAdminRevision;
  f.store.refreshHostRelayLabels();
  const refreshedRow = f.store.hosts.find(h => h.id === 'host-ip');
  assert.equal(refreshedRow.relayRegion, 'Shanghai');
  assert.equal(refreshedRow.relayIsOwn, false);
  assert.equal(refreshedRow.latencyMs, 16);
  assert.equal(refreshedRow.loadSupported, true);
  assert.equal(refreshedRow.cpuPercent, 37);
  assert.equal(refreshedRow.memoryPercent, 64);
  assert.ok(f.store.hostAdminRevision > revBefore);

  // 2) Fallback without lastRelayOwn checks ONLY this host's explicit ownRelayEndpoint, never !trustedRelay.
  const fallbackHost = {
    id: 'host-fallback',
    hostKey: 'host-fallback',
    name: 'Fallback',
    platform: 'linux',
    version: '0.1.54',
    route: 'relay',
    addresses: [],
    relay: { id: 'bbbbbbbbbbbbbbbbbbbbbbbbbb', urls: [kit.RELAY_URL] },
    lastRelay: bareIp,
  };
  f.store.savedHosts.set('host-fallback', fallbackHost);
  f.store.showHost(fallbackHost, 'connected');
  assert.equal(f.store.hosts.find(h => h.id === 'host-fallback').relayIsOwn, false);

  // 3) relay.own push updates savedHosts and triggers hot-refresh of host metadata.
  const revBeforeOwn = f.store.hostAdminRevision;
  link.callbacks.onReceive(JSON.stringify({ type: 'relay.own', own: { url: ownOrigin, rtt: 5 } }));
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(f.store.savedHosts.get('host-ip').relay.own.url, ownOrigin);
  assert.ok(f.store.hostAdminRevision > revBeforeOwn);

  // 4) onRelayDrain forwards official=false for own relays and official=true for official relays.
  link.options.onRelayDrain(ownOrigin, false);
  link.options.onRelayDrain(bareIp, true);
  assert.deepEqual(drainLog, [[ownOrigin, false], [bareIp, true]]);
});

test('UI route labels and ArkUI ForEach keys never misclassify official bare-IP relays as own relays', () => {
  const homeHostGroupsSrc = read('components/HomeHostGroups.ets');
  const computerPickerSrc = read('components/ComputerPicker.ets');
  const hostViewSrc = read('pages/HostViewPage.ets');
  const homeSessionsSrc = read('pages/HomeSessionsTab.ets');
  const hostsViewSrc = read('pages/HostsView.ets');
  const remoteActivitySrc = read('pages/HostRemoteActivityPage.ets');

  // HomeHostGroups must not classify own relays via isOwnRelayOrigin or relayPreference === 'own'.
  assert.doesNotMatch(homeHostGroupsSrc, /isOwnRelayOrigin/);
  assert.doesNotMatch(homeHostGroupsSrc, /relayPreference\s*===\s*'own'/);
  assert.match(homeHostGroupsSrc, /host\.relayIsOwn\s*===\s*true/);

  // ComputerPicker must rely on host.relayIsOwn === true and include relay metadata in ForEach keys.
  assert.doesNotMatch(computerPickerSrc, /relayPreference\s*===\s*'own'/);
  assert.match(computerPickerSrc, /host\.relayIsOwn\s*===\s*true/);
  assert.match(computerPickerSrc, /host\.relayOrigin[\s\S]*host\.relayRegion[\s\S]*host\.relayIsOwn/);

  // HostViewPage distinguishes own vs official relay via relayIsOwn and reacts to RelayRegionStore updates.
  assert.match(hostViewSrc, /h\.relayIsOwn\s*===\s*true/);
  assert.match(hostViewSrc, /RELAY_REGION_STATE_KEY/);
  assert.match(hostViewSrc, /sanitizeOfficialRegionLabel/);

  // HomeSessionsTab and HostsView include relay ownership & origin fields in ForEach keys for live redraws.
  assert.match(homeSessionsSrc, /group\.host\.relayOrigin[\s\S]*group\.host\.relayRegion[\s\S]*group\.host\.relayIsOwn/);
  assert.match(homeSessionsSrc, /host\.relayOrigin[\s\S]*host\.relayRegion[\s\S]*host\.relayIsOwn/);
  assert.match(hostsViewSrc, /host\.relayIsOwn[\s\S]*caps\.ownOrigin/);

  // HostRemoteActivityPage sanitizes relay measure samples and never renders raw sample.url/sample.id directly.
  assert.match(remoteActivitySrc, /sanitizeOfficialRegionLabel/);
  assert.doesNotMatch(remoteActivitySrc, /Text\(sample\.label \?\? sample\.id\)/);

  // Execute compactHeaderConnection and pickerConnectionText directly for official bare-IP vs own relay.
  const compactMatch = homeHostGroupsSrc.match(/export function compactHeaderConnection[\s\S]*?\n}/);
  assert.ok(compactMatch);
  const compactFn = new Function(
    'projectStrings', 'hostNeedsKettuUpdate', 'hostSignalOf', 'formatCompactRelative',
    stripTypeScriptTypes(compactMatch[0].replace(/^export /, '')) + '\nreturn compactHeaderConnection;',
  )(
    () => ({ sameNetwork: 'Same network', yourRelay: 'Your relay', connectingDots: 'Connecting…', reconnectingDots: 'Reconnecting…', cantConnect: "Can't connect", offline: 'Offline' }),
    () => false,
    h => h.signal ?? 'connected',
    () => 'now',
  );
  const stringsEn = { language: 'en', homeUpdateNeeded: 'Update', homeHeaderRelay: 'Relay', homeHeaderOfflineSince: 'Offline {when}' };
  const officialBareIpHost = {
    id: 'h1', connection: 'relay', signal: 'connected',
    relayOrigin: 'https://47.77.214.74:34945', relayIsOwn: false, relayPreference: 'own', relayRegion: 'Shanghai',
  };
  const ownHost = {
    id: 'h2', connection: 'relay', signal: 'connected',
    relayOrigin: 'https://198.51.100.20:7443', relayIsOwn: true, relayPreference: 'auto',
  };
  assert.equal(compactFn(officialBareIpHost, undefined, stringsEn), 'Relay');
  assert.equal(compactFn(ownHost, undefined, stringsEn), 'Your relay');

  const pickerMatch = computerPickerSrc.match(/export function pickerConnectionText[\s\S]*?\n}/);
  assert.ok(pickerMatch);
  const pickerFn = new Function(
    'projectStrings', 'hostNeedsKettuUpdate', 'hostSignalOf', 'formatOfflineDuration',
    stripTypeScriptTypes(pickerMatch[0].replace(/^export /, '')) + '\nreturn pickerConnectionText;',
  )(
    () => ({ sameNetwork: 'Same network', yourRelay: 'Your relay', kettuRelayRegion: 'Kettu relay · {region}', kettuRelay: 'Kettu relay', connectingDots: 'Connecting…', reconnectingDots: 'Reconnecting…', offlineSince: 'Offline {when}', offline: 'Offline', needsKettuUpdate: 'Update' }),
    () => false,
    h => h.signal ?? 'connected',
    () => '',
  );
  assert.equal(pickerFn(officialBareIpHost, undefined, 'en', 0), 'Kettu relay · Shanghai');
  assert.equal(pickerFn(ownHost, undefined, 'en', 0), 'Your relay');
});

test('AppStore decodes desktop remote.status relay.relays / relay.available with local knownRegionRows fallback', async () => {
  const f = storeFixture();
  const hostId = 'host-desktop-relays';
  f.regions.knownRegionRows = () => [
    {
      id: 'hz',
      origin: 'https://hz.relay.kettu.sh',
      name: 'Hangzhou',
      names: { 'zh-CN': '杭州', en: 'Hangzhou' },
      state: 'active',
      pinned: false,
      rtt: 30,
      measured: true,
    },
  ];
  const host = {
    id: hostId,
    hostKey: hostId,
    name: 'DESKTOP-O9J83F7',
    platform: 'win32',
    version: '0.2.5',
    route: 'direct',
    addresses: ['192.168.1.25'],
  };
  f.store.savedHosts.set(hostId, host);
  f.store.showHost(host, 'connected');
  f.store.hostDeviceIds.set(hostId, 'dev-harmony');
  f.store.clients.set(hostId, {
    wire: { request(method, params) { return { id: 1, method, params }; } },
    async call(req) {
      if (req.method === 'remote.status') {
        return {
          result: {
            state: 'on',
            hostName: 'DESKTOP-O9J83F7',
            online: ['dev-harmony'],
            devices: [{ id: 'dev-harmony', name: 'Mate 70', platform: 'HarmonyOS', kind: 'harmonyos' }],
            relay: {
              state: 'on',
              relays: [{ id: 'hz', url: 'https://hz.relay.kettu.sh', connection: { state: 'connected' }, rtt: 30 }],
              available: [
                { id: 'hz', url: 'https://hz.relay.kettu.sh', connection: { state: 'connected' }, rtt: 30 },
                { id: 'main', url: kit.RELAY_URL, connection: { state: 'standby' }, rtt: 190 },
              ],
            },
          },
        };
      }
      if (req.method === 'settings.get') {
        return { result: { remote: { enabled: true, name: 'DESKTOP-O9J83F7', relay: true, ownRelayEnabled: false } } };
      }
      return { result: { ok: true } };
    },
  });

  await f.store.loadHostRemoteAccess(hostId);
  const status = f.store.remoteStatusForHost(hostId);
  assert.ok(status);
  assert.equal(status.officialState, 'connected');
  assert.equal(status.officialRegions.length, 2);
  assert.equal(status.officialRegions[0].id, 'hz');
  assert.equal(status.officialRegions[0].active, true);
  assert.equal(status.officialRegions[0].rtt, 30);
  assert.equal(status.officialRegions[1].id, 'main');
  assert.equal(status.officialRegions[1].active, false);
});

test('AppStore.pairWithComputer 对自建中继来源走无 token 拨号、免账号 account=undefined 且不触碰官方 relayToken/dialed', async () => {
  const f = storeFixture();
  // 模拟未登录官方账号状态
  f.account.state = { status: 'signedOut', error: '' };
  let officialTokenCalls = 0;
  f.account.relayToken = async () => { officialTokenCalls++; return { token: 'should-not-use' }; };
  let officialMainCalls = 0;
  f.regions.mainCredential = async () => { officialMainCalls++; return 'should-not-use'; };

  const ownOrigin = 'https://relay.selfhosted.test:7443';
  const ownPin = kit.encodeBase64Url(new Uint8Array(32).fill(5));
  const ownComputer = {
    id: `own:${ownOrigin}:aaaaaaaaaaaaaaaaaaaaaaaaaa`,
    name: 'HomeServer',
    platform: 'linux',
    client: undefined,
    state: {
      kind: 'connect',
      host: {
        relayId: 'aaaaaaaaaaaaaaaaaaaaaaaaaa',
        publicKey: kit.encodeBase64Url(new Uint8Array(32).fill(2)),
        name: 'HomeServer',
        platform: 'linux',
        relays: [ownOrigin],
        relayEndpoints: [{ url: ownOrigin, pin: ownPin, own: true }],
        own: true,
        ownRelayOrigin: ownOrigin,
      },
    },
  };

  await f.store.pairWithComputer(ownComputer);
  assert.equal(f.pairings.length, 1);
  assert.equal(f.store.pairing.isOwnRelay, true);
  assert.equal(f.store.pairing.ownRelayLabel, 'relay.selfhosted.test:7443');

  // 未登录时 hello.account 必须为 undefined
  const hello = f.pairings[0].hello();
  assert.equal(hello.account, undefined);

  // connect() 走 dialOwnRelayHost，绝不调用官方 dialAccountHost、relayToken 或 relayRegions.dialed
  await f.pairings[0].connect();
  assert.equal(f.ownDialCalls?.length, 1);
  assert.equal(f.ownDialCalls[0].target.own, true);
  assert.equal(f.ownDialCalls[0].dialer.pinOf, undefined);
  assert.equal(f.dialOptions, undefined);
  assert.equal(officialTokenCalls, 0);
  assert.equal(officialMainCalls, 0);
  assert.equal(f.notices.some((n) => n[0] === 'dialed'), false);

  // 保存与清除自建中继发现链接后自动触发自建发现刷新
  const res = await f.store.saveOwnRelayDiscoveryLink(`https://relay.selfhosted.test#key=krk_${kit.encodeBase64Url(new Uint8Array(32).fill(1))}`);
  assert.equal(res.ok, true);
  assert.equal(f.notices.some((n) => n[0] === 'ownDiscovery'), true);
  await f.store.clearOwnRelayDiscoveryLink();
  assert.equal(f.clearedOwnLinks, 1);
});

// Paired computers of which a stored record is damaged, or that are out of reach for a while.

const hostKeyOf = byte => kit.encodeBase64Url(new Uint8Array(32).fill(byte));
const desk = { id: hostKeyOf(0x11), hostKey: hostKeyOf(0x11), name: 'desk-linux', platform: 'linux', addresses: [] };
/** `attic-pc` with addresses that are no list, and a field no version of the app knows. */
const damagedAttic = { id: hostKeyOf(0x22), hostKey: hostKeyOf(0x22), name: 'attic-pc', platform: 'win32', addresses: 'front door', shelf: [1, 2] };
const travel = { id: hostKeyOf(0x33), hostKey: hostKeyOf(0x33), name: 'travel-mac', platform: 'darwin', addresses: [] };

/** The store of the app over the real `LiveHost` storage and a made-up asset store. */
function pairedFixture(...records) {
  const f = storeFixture();
  f.regions.onStateChange = () => {};
  const Tag = { ALIAS: 'alias', DATA_LABEL_NORMAL_1: 'group', DATA_LABEL_NORMAL_2: 'data', SECRET: 'secret',
    ACCESSIBILITY: 'accessibility', SYNC_TYPE: 'sync', CONFLICT_RESOLUTION: 'conflict', RETURN_TYPE: 'return' };
  const NOT_FOUND = 24000002;
  const rows = new Map();
  const missing = () => Object.assign(new Error('not found'), { code: NOT_FOUND });
  const alias = query => kit.utf8Decode(query.get(Tag.ALIAS));
  const asset = {
    Tag, ReturnType: { ATTRIBUTES: 0, ALL: 1 }, ErrorCode: { NOT_FOUND }, Accessibility: {}, SyncType: {}, ConflictResolution: {},
    async query(query) {
      if (f.locked) throw Object.assign(new Error('locked'), { code: 24000005 });
      const group = kit.utf8Decode(query.get(Tag.DATA_LABEL_NORMAL_1));
      const found = [...rows.values()].filter(row => row.has(Tag.DATA_LABEL_NORMAL_1) && kit.utf8Decode(row.get(Tag.DATA_LABEL_NORMAL_1)) === group);
      if (found.length === 0) throw missing();
      return found;
    },
    async add(attributes) {
      if (f.full) throw Object.assign(new Error('no room'), { code: 24000006 });
      rows.set(alias(attributes), new Map(attributes));
    },
    async remove(query) {
      if (f.locked) throw Object.assign(new Error('locked'), { code: 24000005 });
      assert.equal(query.has(Tag.ALIAS), true);
      if (!rows.delete(alias(query))) throw missing();
    },
    async update(query, attributes) { for (const [tag, value] of attributes) rows.get(alias(query)).set(tag, value); },
  };
  const deps = { ...kit, asset, registerHarmonyCrypto() {}, HarmonyTransportDialer: class {}, relayRegions: f.regions };
  const code = source('state/LiveHost.ets').replace(/^\{ LiveHostCallbacks[^\n]*\n/m, '');
  const Real = new Function(...Object.keys(deps), code + '\nreturn LiveHost;')(...Object.values(deps));
  for (const name of ['loadPairedHosts', 'savePairedHost', 'updatePairedHost', 'forgetHost']) f.LiveHost[name] = Real[name];
  f.connected = [];
  f.store.reconnect = async id => { f.connected.push(f.store.savedHosts.get(id).name); };
  f.put = (id, text) => rows.set(`kettu.host.${id}`, new Map([
    [Tag.ALIAS, kit.utf8Encode(`kettu.host.${id}`)], [Tag.DATA_LABEL_NORMAL_1, kit.utf8Encode('kettu.paired-host.v1')],
    [Tag.DATA_LABEL_NORMAL_2, kit.utf8Encode(text)],
  ]));
  f.stored = id => kit.utf8Decode(rows.get(`kettu.host.${id}`)?.get(Tag.DATA_LABEL_NORMAL_2) ?? new Uint8Array(0));
  f.copy = id => rows.get(`kettu.damaged-host.${id}`);
  f.copied = id => kit.utf8Decode(f.copy(id)?.get(Tag.DATA_LABEL_NORMAL_2) ?? new Uint8Array(0));
  f.names = () => f.store.hosts.map(host => host.name);
  for (const record of records) f.put(record.id, JSON.stringify(record));
  return f;
}

test('a damaged pairing hides no other computer and stays as it is stored', async () => {
  for (const bad of [JSON.stringify(damagedAttic), JSON.stringify(damagedAttic).slice(0, 40)]) {
    const f = pairedFixture();
    f.put(damagedAttic.id, bad);
    f.put(desk.id, JSON.stringify(desk));
    await f.store.restoreHosts();
    assert.deepEqual(f.names(), ['desk-linux']);
    assert.deepEqual(f.connected, ['desk-linux']);
    assert.deepEqual(f.store.unreadableHostIds, [damagedAttic.id]);
    assert.equal(f.store.hostsUnread, false);

    // A save of a good record, and a new pairing.
    await f.LiveHost.updatePairedHost({ ...desk, name: 'desk-2' });
    await f.store.finishAccountPairing(travel, new Uint8Array(32), f.store.pairingGeneration);
    await f.store.removeHost(desk.id);
    assert.equal(f.stored(damagedAttic.id), bad);
    assert.deepEqual(f.names(), ['travel-mac']);
    assert.deepEqual(f.store.unreadableHostIds, [damagedAttic.id]);
  }
});

test('pairing the computer again replaces its damaged record', async () => {
  const f = pairedFixture(damagedAttic, desk);
  await f.store.restoreHosts();
  await f.store.finishAccountPairing({ ...damagedAttic, addresses: [] }, new Uint8Array(32), f.store.pairingGeneration);
  assert.deepEqual(f.store.unreadableHostIds, []);
  assert.deepEqual((await f.LiveHost.loadPairedHosts()).hosts.map(host => host.name), ['attic-pc', 'desk-linux']);
});

test('removing takes the damaged records only, and says why when it does not work', async () => {
  const f = pairedFixture(damagedAttic, desk);
  await f.store.restoreHosts();
  f.locked = true;
  assert.equal(await f.store.removeUnreadableHosts(), 'locked');
  assert.deepEqual(f.store.unreadableHostIds, [damagedAttic.id]);
  assert.equal(f.stored(damagedAttic.id), JSON.stringify(damagedAttic));
  f.locked = false;
  assert.equal(await f.store.removeUnreadableHosts(), null);
  assert.deepEqual(f.store.unreadableHostIds, []);
  assert.equal(f.stored(damagedAttic.id), '');
  assert.equal(f.stored(desk.id), JSON.stringify(desk));
  assert.equal(f.copied(damagedAttic.id), JSON.stringify(damagedAttic));
  assert.equal(kit.utf8Decode(f.copy(damagedAttic.id).get('secret')), 'no key');
  // The copy is no paired computer.
  await f.store.restoreHosts();
  assert.deepEqual(f.store.unreadableHostIds, []);
  assert.deepEqual(f.names(), ['desk-linux']);
});

test('a damaged record without a copy cannot be removed, and the reason is there', async () => {
  const f = pairedFixture(damagedAttic, desk);
  f.full = true;
  await f.store.restoreHosts();
  assert.deepEqual(f.store.unreadableHostIds, [damagedAttic.id]);
  assert.deepEqual(f.store.removableHostIds, []);
  assert.equal(f.store.hostCopyProblem, 'no room');
  assert.equal(await f.store.removeUnreadableHosts(), null);
  assert.equal(f.stored(damagedAttic.id), JSON.stringify(damagedAttic));
  // Trying again when there is room makes the copy.
  f.full = false;
  await f.store.restoreHosts();
  assert.deepEqual(f.store.removableHostIds, [damagedAttic.id]);
  assert.equal(f.store.hostCopyProblem, '');
});

test('pairings out of reach at first are read when the app is opened again', async () => {
  const f = pairedFixture(desk);
  f.locked = true;
  await f.store.restoreHosts();
  assert.deepEqual(f.names(), []);
  assert.equal(f.store.hostsUnread, true);
  // Nothing is damaged as far as it can tell, so there is nothing to remove.
  assert.deepEqual(f.store.removableHostIds, []);
  assert.equal(f.store.showsOnboarding, false);
  assert.equal(f.store.nothingPaired, false, 'Home does not say that no computer is paired');
  // A new pairing has a record of its own.
  await f.store.finishAccountPairing(travel, new Uint8Array(32), f.store.pairingGeneration);
  assert.equal(f.stored(desk.id), JSON.stringify(desk));
  f.locked = false;
  f.store.setForeground(false);
  f.store.setForeground(true);
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(f.store.hostsUnread, false);
  assert.deepEqual(f.names().sort(), ['desk-linux', 'travel-mac']);
});

test('the name of a relay gives way to the badge beside it, which stays inside the card', () => {
  const page = readFileSync(new URL('../main/ets/pages/RemoteAccessPage.ets', import.meta.url), 'utf8');
  const row = page.slice(page.indexOf('Text(this.entryDisplayTitle(entry))'), page.indexOf('Text(this.entrySubtitle(entry))'));
  assert.match(row, /\.flexShrink\(1\)/);
  assert.match(row, /\}\s*\.width\('100%'\)\s*\.alignItems\(VerticalAlign\.Center\);\s*$/);
});
