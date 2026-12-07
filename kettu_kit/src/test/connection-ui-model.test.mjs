// Unit tests for ConnectionUiModel (Frames 6-9, D2-D4 unified mobile IA):
// - Zero official relay hostname/IP leaks
// - Pure-official region picker filtering & preference normalization
// - Per-host dual-relay capability detection, route preference UI state, and badge formatting
// - Remote access protocol parsing & D3 offline-device disable warning logic

import assert from 'node:assert/strict';
import test from 'node:test';

import {
  deriveHostRelayCapabilities,
  effectiveHostRelayPreference,
  evaluateRelayDisableWarning,
  formatHostRouteDisplay,
  isDualRelayHost,
  isRawOfficialEndpoint,
  officialPreferenceSummary,
  officialRegionsForPicker,
  parseHostRemoteSettings,
  parseRemoteStatus,
  RELAY_URL,
  resolveGlobalOfficialPreference,
  resolveHostDiscoverableStatus,
  safeOfficialRegionName,
  sanitizeOfficialRegionLabel,
} from '../main/ets/index.ts';

function regionRow(id, overrides = {}) {
  return {
    id,
    origin: `https://${id}.relay.kettu.sh`,
    name: overrides.name ?? id.toUpperCase(),
    names: overrides.names ?? {},
    state: overrides.state ?? 'active',
    pinned: overrides.pinned ?? false,
    rtt: overrides.rtt ?? null,
    measured: overrides.measured ?? (overrides.rtt !== undefined && overrides.rtt !== null),
    ...overrides,
  };
}

const routeCopyEn = {
  language: 'en',
  direct: 'Direct',
  officialBadge: 'Official relay',
  officialRegionBadge: 'Official · %s',
  ownBadge: 'Own relay',
  mainRelay: 'Main relay',
  connecting: 'Connecting…',
  reconnecting: 'Reconnecting…',
  offline: 'Offline',
  unreachable: "Can't reach the relay",
  removed: 'Removed',
  updateClient: 'Update app',
  updateHost: 'Update host',
  otherAccount: 'Other account',
  lanHost: 'LAN · %s',
};

test('isRawOfficialEndpoint and safeOfficialRegionName never leak official hostnames or IP addresses', () => {
  for (const raw of [
    'https://relay.kettu.sh',
    'relay.kettu.sh',
    'hk.relay.kettu.sh',
    'https://47.77.214.74:34945',
    '47.77.214.74:34945',
    '203.0.113.55',
    '[2001:db8::1]:443',
    'node1.edge.example',
  ]) {
    assert.equal(isRawOfficialEndpoint(raw), true, `Expected raw endpoint detection for ${raw}`);
  }

  for (const safe of ['Tokyo', '东京', 'Hong Kong', '香港', 'Singapore', '新加坡', 'Main relay', '主中继']) {
    assert.equal(isRawOfficialEndpoint(safe), false, `Expected safe display label for ${safe}`);
  }

  // Main relay always renders its localized fallback instead of relay.kettu.sh.
  assert.equal(
    safeOfficialRegionName('relay.kettu.sh', {}, 'en', RELAY_URL, 'Main relay', 'Official relay'),
    'Main relay',
  );
  assert.equal(
    safeOfficialRegionName('relay.kettu.sh', {}, 'zh-CN', RELAY_URL, '主中继', '官方中继'),
    '主中继',
  );

  // Regional nodes resolve localized display names and sanitize leaked hostnames/IPs.
  assert.equal(
    safeOfficialRegionName('Tokyo', { 'zh-CN': '东京' }, 'zh-CN', 'https://jp.relay.kettu.sh', '主中继', '官方中继'),
    '东京',
  );
  assert.equal(
    safeOfficialRegionName('47.77.214.74:34945', {}, 'en', 'https://47.77.214.74:34945', 'Main relay', 'Official relay'),
    'Official relay',
  );
  assert.equal(
    safeOfficialRegionName('hk.relay.kettu.sh', { 'zh-CN': 'hk.relay.kettu.sh' }, 'zh-CN', 'https://hk.relay.kettu.sh', '主中继', '官方中继'),
    '官方中继',
  );
  assert.equal(sanitizeOfficialRegionLabel('https://hk.relay.kettu.sh', 'Official relay'), 'Official relay');
  assert.equal(sanitizeOfficialRegionLabel('Tokyo', 'Official relay'), 'Tokyo');
});

test('pure-official region picker excludes own relays and probe nodes and maps legacy own preference to auto', () => {
  const rows = [
    regionRow('tokyo', { name: 'Tokyo', names: { 'zh-CN': '东京' }, rtt: 38 }),
    regionRow('hk', { name: 'Hong Kong', names: { 'zh-CN': '香港' }, rtt: 14 }),
    regionRow('probe-1', { name: 'Probe', state: 'probe', rtt: 2 }),
    regionRow('own-corp', { origin: 'https://relay.corp.internal:7443', name: 'relay.corp.internal', state: 'own', rtt: 5 }),
    regionRow('main', { origin: RELAY_URL, name: 'Main relay', state: 'fallback', rtt: 120 }),
  ];

  // Picker contains ONLY official active rows (in-use first, then RTT ascending); own and probe are excluded.
  const picked = officialRegionsForPicker(rows, ['https://tokyo.relay.kettu.sh'], 'Main relay', 'Official relay');
  assert.deepEqual(picked.map((r) => r.id), ['tokyo', 'hk']);
  assert.equal(picked.some((r) => r.state === 'own'), false);
  assert.equal(picked.some((r) => r.state === 'probe'), false);

  // Unknown in-use official origin never leaks raw URL/hostname into row.name.
  const withUnknownUsed = officialRegionsForPicker(
    rows,
    ['https://sg.relay.kettu.sh', 'https://relay.corp.internal:7443'],
    'Main relay',
    'Official relay',
  );
  assert.equal(withUnknownUsed.some((r) => r.origin === 'https://relay.corp.internal:7443'), false);
  const unknownRow = withUnknownUsed.find((r) => r.origin === 'https://sg.relay.kettu.sh');
  assert.ok(unknownRow);
  assert.equal(isRawOfficialEndpoint(unknownRow.name), false);
  assert.equal(unknownRow.name, 'Official relay');

  // Legacy stored `own:<origin>` preference normalizes to `'auto'` for the pure-official selector.
  assert.equal(resolveGlobalOfficialPreference('auto'), 'auto');
  assert.equal(resolveGlobalOfficialPreference('own:https://relay.corp.internal:7443'), 'auto');
  assert.equal(resolveGlobalOfficialPreference('official:hk'), 'official:hk');
  assert.equal(resolveGlobalOfficialPreference('hk'), 'official:hk');

  assert.equal(
    officialPreferenceSummary('own:https://relay.corp.internal:7443', rows, 'en', 'Automatic', 'Main relay', 'Official relay'),
    'Automatic',
  );
  assert.equal(
    officialPreferenceSummary('official:hk', rows, 'zh-CN', '自动', '主中继', '官方中继'),
    '香港',
  );
  assert.equal(
    officialPreferenceSummary('official:main', rows, 'en', 'Automatic', 'Main relay', 'Official relay'),
    'Main relay',
  );
});

test('per-host dual-relay capabilities, route preference UI state, and route display stay clean and leak-free', () => {
  const dualCaps = deriveHostRelayCapabilities(
    { id: 'h1', urls: [RELAY_URL], own: { url: 'https://relay.office.local:7443', pin: 'pin-abc' } },
    null,
  );
  assert.equal(dualCaps.hasOfficial, true);
  assert.equal(dualCaps.hasOwn, true);
  assert.equal(dualCaps.ownPinned, true);
  assert.equal(isDualRelayHost(dualCaps), true);

  const officialOnlyCaps = deriveHostRelayCapabilities({ id: 'h2', urls: [RELAY_URL] }, null);
  assert.equal(officialOnlyCaps.hasOfficial, true);
  assert.equal(officialOnlyCaps.hasOwn, false);
  assert.equal(isDualRelayHost(officialOnlyCaps), false);

  const legacyOwnOnlyCaps = deriveHostRelayCapabilities(
    { id: 'h3', urls: ['https://legacy-own.example:7443'], pin: 'legacy-pin' },
    null,
  );
  assert.equal(legacyOwnOnlyCaps.hasOfficial, false);
  assert.equal(legacyOwnOnlyCaps.hasOwn, true);
  assert.equal(legacyOwnOnlyCaps.ownPinned, true);
  assert.equal(isDualRelayHost(legacyOwnOnlyCaps), false);

  // Per-host route preference normalization.
  assert.equal(effectiveHostRelayPreference(undefined), 'auto');
  assert.equal(effectiveHostRelayPreference('auto'), 'auto');
  assert.equal(effectiveHostRelayPreference('own'), 'own');
  assert.equal(effectiveHostRelayPreference('official'), 'official');

  const officialRows = [regionRow('jp', { name: 'Tokyo', names: { 'zh-CN': '东京' }, rtt: 22 })];
  const ownRows = [regionRow('own', { origin: 'https://relay.office.local:7443', name: 'relay.office.local', state: 'own', rtt: 9 })];
  const baseHost = {
    id: 'h1',
    name: 'Mac Studio',
    version: '0.1.47',
    platform: 'darwin',
    connection: 'relay',
    signal: 'connected',
    latencyMs: 22,
    addresses: ['192.168.1.20'],
    activeSessions: 1,
    needsYouCount: 0,
    pairedAt: 1,
  };

  // Connected through official regional node -> localized region name, zero hostname.
  const officialDisplay = formatHostRouteDisplay(
    { ...baseHost, relayOrigin: 'https://jp.relay.kettu.sh' },
    officialRows,
    ownRows,
    dualCaps,
    routeCopyEn,
  );
  assert.equal(officialDisplay.kind, 'official');
  assert.equal(officialDisplay.badge, 'Official · Tokyo');
  assert.equal(officialDisplay.dualRelay, true);
  assert.equal(officialDisplay.badge.includes('kettu.sh'), false);

  // Connected through own relay -> Own relay badge.
  const ownDisplay = formatHostRouteDisplay(
    { ...baseHost, relayOrigin: 'https://relay.office.local:7443' },
    officialRows,
    ownRows,
    dualCaps,
    routeCopyEn,
  );
  assert.equal(ownDisplay.kind, 'own');
  assert.equal(ownDisplay.badge, 'Own relay');
  assert.equal(ownDisplay.dualRelay, true);

  // Direct LAN route.
  const directDisplay = formatHostRouteDisplay(
    { ...baseHost, connection: 'direct' },
    officialRows,
    ownRows,
    officialOnlyCaps,
    routeCopyEn,
  );
  assert.equal(directDisplay.kind, 'direct');
  assert.equal(directDisplay.badge, 'Direct');

  // Polluted relayRegion carrying an IP literal must never leak.
  const sanitizedFallback = formatHostRouteDisplay(
    { ...baseHost, relayOrigin: 'https://47.77.214.74:34945', relayRegion: '47.77.214.74:34945', relayIsOwn: false },
    officialRows,
    ownRows,
    officialOnlyCaps,
    routeCopyEn,
  );
  assert.equal(sanitizedFallback.kind, 'official');
  assert.equal(sanitizedFallback.badge, 'Official relay');
  assert.equal(sanitizedFallback.badge.includes('47.77'), false);

  // Connection-layer relayIsOwn === false overrides even a matching global ownRows entry so official bare-IP nodes are never misclassified.
  const sharedIpOwnRows = [regionRow('other-own', { origin: 'https://47.77.214.74:34945', name: '47.77.214.74', state: 'own', rtt: 5 })];
  const bareIpOfficial = formatHostRouteDisplay(
    { ...baseHost, relayOrigin: 'https://47.77.214.74:34945', relayIsOwn: false, relayPreference: 'own', relayRegion: 'Shanghai' },
    officialRows,
    sharedIpOwnRows,
    dualCaps,
    routeCopyEn,
  );
  assert.equal(bareIpOfficial.kind, 'official');
  assert.equal(bareIpOfficial.badge, 'Official · Shanghai');

  // Unknown but confirmed official bare-IP in-use origin receives a leak-free placeholder in officialRegionsForPicker,
  // while own bare-IP origins marked state === 'own' remain excluded.
  const pickedWithBareIp = officialRegionsForPicker(
    [
      ...officialRows,
      regionRow('own-ip', { origin: 'https://198.51.100.8:7443', name: '198.51.100.8', state: 'own', rtt: 4 }),
    ],
    ['https://47.77.214.74:34945', 'https://198.51.100.8:7443'],
    'Main relay',
    'Official relay',
  );
  const ipPlaceholder = pickedWithBareIp.find((r) => r.origin === 'https://47.77.214.74:34945');
  assert.ok(ipPlaceholder);
  assert.equal(ipPlaceholder.name, 'Official relay');
  assert.equal(ipPlaceholder.pinned, true);
  assert.equal(isRawOfficialEndpoint(ipPlaceholder.name), false);
  assert.equal(isRawOfficialEndpoint(ipPlaceholder.id), false);
  assert.equal(pickedWithBareIp.some((r) => r.origin === 'https://198.51.100.8:7443'), false);
});

test('parseRemoteStatus and parseHostRemoteSettings sanitize official regions and decode device state', () => {
  const rawStatus = {
    state: 'running',
    hostName: 'Mac Studio',
    systemName: 'macOS',
    service: { kind: 'desktop' },
    direct: { state: 'listening', addresses: [{ host: '192.168.1.20', port: 41990 }] },
    online: ['dev-harmony'],
    ownRelayKeyEnd: '8f3a',
    devices: [
      { id: 'dev-harmony', name: 'Mate 70 Pro', platform: 'HarmonyOS', kind: 'harmonyos' },
      { id: 'dev-ipad', name: 'Work iPad', platform: 'iOS', kind: 'ios' },
    ],
    relay: {
      state: 'connected',
      regions: [
        { id: 'jp-1', name: 'Tokyo', names: { 'zh-CN': '东京' }, url: 'https://jp.relay.kettu.sh', state: 'connected', rtt: 19 },
        { id: 'cn-ip', name: '47.77.214.74:34945', url: 'https://47.77.214.74:34945', state: 'ready', rtt: 28 },
        { id: 'main', name: 'relay.kettu.sh', url: RELAY_URL, state: 'idle', rtt: 110 },
      ],
      own: {
        url: 'https://relay.corp.internal:7443',
        state: 'connected',
        enabled: true,
        pinned: true,
        rtt: 11,
      },
    },
  };

  const parsed = parseRemoteStatus(rawStatus, 'dev-harmony', 'zh-CN', '主中继', '官方中继');
  assert.ok(parsed);
  assert.equal(parsed.hostName, 'Mac Studio');
  assert.equal(parsed.isDaemon, false);
  assert.deepEqual(parsed.directAddresses, ['192.168.1.20:41990']);
  assert.equal(parsed.devices.length, 2);
  assert.equal(parsed.devices[0].online, true);
  assert.equal(parsed.devices[0].isCurrent, true);
  assert.equal(parsed.devices[1].online, false);
  assert.equal(parsed.devices[1].isCurrent, false);

  // Official regions are localized and sanitized (never expose URLs, IPs, or *.kettu.sh hostnames).
  assert.deepEqual(
    parsed.officialRegions.map((r) => [r.id, r.label, r.active, r.rtt]),
    [
      ['jp-1', '东京', true, 19],
      ['cn-ip', '官方中继', true, 28],
      ['main', '主中继', false, 110],
    ],
  );
  for (const r of parsed.officialRegions) {
    assert.equal(isRawOfficialEndpoint(r.label), false);
  }

  assert.equal(parsed.ownRelay.configured, true);
  assert.equal(parsed.ownRelay.enabled, true);
  assert.equal(parsed.ownRelay.pinned, true);
  assert.equal(parsed.ownRelay.keyTail, '8f3a');
  assert.equal(parsed.ownRelay.label, 'relay.corp.internal:7443');

  const settings = parseHostRemoteSettings({
    remote: {
      enabled: true,
      name: 'Mac Studio',
      terminal: true,
      discoverable: true,
      relay: true,
      ownRelayEnabled: true,
      ownRelay: { url: 'https://relay.corp.internal:7443' },
      direct: true,
    },
  });
  assert.ok(settings);
  assert.equal(settings.enabled, true);
  assert.equal(settings.officialRelay, true);
  assert.equal(settings.ownRelayEnabled, true);
  assert.equal(settings.ownRelayConfigured, true);
});

test('evaluateRelayDisableWarning enforces D3 offline-device warning when disabling either relay on dual-relay hosts', () => {
  const onlinePhone = { id: 'd1', name: 'Mate 70 Pro', platform: 'HarmonyOS', kind: 'harmonyos', online: true, isCurrent: true };
  const offlinePad = { id: 'd2', name: 'Work iPad', platform: 'iOS', kind: 'ios', online: false, isCurrent: false };
  const offlineLaptop = { id: 'd3', name: 'Field MacBook', platform: 'darwin', kind: 'desktop', online: false, isCurrent: false };

  // Both relays enabled + offline devices -> turning off official triggers offline_dual_relay warning.
  const warnOfficial = evaluateRelayDisableWarning({
    officialEnabled: true,
    ownEnabled: true,
    target: 'official',
    devices: [onlinePhone, offlinePad, offlineLaptop],
  });
  assert.equal(warnOfficial.kind, 'offline_dual_relay');
  assert.equal(warnOfficial.target, 'official');
  assert.deepEqual(warnOfficial.offlineDevices.map((d) => d.id), ['d2', 'd3']);

  // Both relays enabled + offline devices -> turning off own triggers offline_dual_relay warning.
  const warnOwn = evaluateRelayDisableWarning({
    officialEnabled: true,
    ownEnabled: true,
    target: 'own',
    devices: [onlinePhone, offlinePad],
  });
  assert.equal(warnOwn.kind, 'offline_dual_relay');
  assert.equal(warnOwn.target, 'own');
  assert.deepEqual(warnOwn.offlineDevices.map((d) => d.id), ['d2']);

  // Both relays enabled + ALL paired devices online -> no offline warning needed.
  const allOnline = evaluateRelayDisableWarning({
    officialEnabled: true,
    ownEnabled: true,
    target: 'official',
    devices: [onlinePhone],
  });
  assert.equal(allOnline.kind, 'none');

  // Single relay enabled + paired devices -> turning off the last active relay warns no_relay_left.
  const lastRelay = evaluateRelayDisableWarning({
    officialEnabled: true,
    ownEnabled: false,
    target: 'official',
    devices: [onlinePhone],
  });
  assert.equal(lastRelay.kind, 'no_relay_left');
  assert.equal(lastRelay.deviceCount, 1);

  // Turning off an already-disabled relay or with zero devices produces no warning.
  assert.equal(
    evaluateRelayDisableWarning({ officialEnabled: false, ownEnabled: true, target: 'official', devices: [offlinePad] }).kind,
    'none',
  );
  assert.equal(
    evaluateRelayDisableWarning({ officialEnabled: true, ownEnabled: false, target: 'official', devices: [] }).kind,
    'none',
  );
});

test('parseRemoteStatus decodes desktop relay.available, relay.relays, nested connection.state, and known region fallbacks', () => {
  const knownRegions = [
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
    {
      id: 'sh',
      origin: 'https://sh.relay.kettu.sh',
      name: 'Shanghai',
      names: { 'zh-CN': '上海', en: 'Shanghai' },
      state: 'active',
      pinned: false,
      rtt: 49,
      measured: true,
    },
  ];

  // Desktop payload with relay.state = 'on', relay.available (full region list), and relay.relays (connected subset).
  const desktopStatus = {
    state: 'on',
    hostName: 'DESKTOP-O9J83F7',
    systemName: 'Windows 11',
    service: true,
    account: 'user@example.com',
    direct: { state: 'listening', port: 51760, addresses: [{ host: '192.168.1.10', port: 51760 }] },
    online: ['dev-harmony'],
    devices: [{ id: 'dev-harmony', name: 'Mate 70', platform: 'HarmonyOS', kind: 'harmonyos' }],
    relay: {
      state: 'on',
      relays: [
        { id: 'hz', url: 'https://hz.relay.kettu.sh', connection: { state: 'connected' }, rtt: 28 },
        { id: 'main', url: RELAY_URL, connection: { state: 'connected' }, rtt: 180 },
      ],
      available: [
        { id: 'hz', url: 'https://hz.relay.kettu.sh', connection: { state: 'connected' }, rtt: 28 },
        { id: 'sh', url: 'wss://sh.relay.kettu.sh', connection: { state: 'standby' }, rtt: 49 },
        { id: 'main', url: 'wss://relay.kettu.sh', connection: { state: 'connected' }, rtt: 180 },
        { id: 'ip-leak', url: 'https://47.77.214.74:34945', name: '47.77.214.74:34945', connection: { state: 'retrying', error: 'unreachable' }, rtt: null },
      ],
      own: {
        url: 'https://own.corp:7443',
        pinned: true,
        version: '0.2.0',
        rtt: 12,
        web: false,
        keyEnd: '9a1b',
        connection: { state: 'connected' },
      },
    },
  };

  const parsed = parseRemoteStatus(desktopStatus, 'dev-harmony', 'zh-CN', '主中继', '官方中继', knownRegions);
  assert.ok(parsed);
  assert.equal(parsed.isDaemon, true);
  assert.equal(parsed.accountSignedIn, true);
  assert.equal(parsed.officialState, 'connected');
  assert.deepEqual(
    parsed.officialRegions.map((r) => [r.id, r.label, r.state, r.active, r.rtt]),
    [
      ['hz', '杭州', 'connected', true, 28],
      ['sh', '上海', 'standby', false, 49],
      ['main', '主中继', 'connected', true, 180],
      ['ip-leak', '官方中继', 'retrying', false, null],
    ],
  );
  for (const r of parsed.officialRegions) {
    assert.equal(isRawOfficialEndpoint(r.label), false);
  }
  assert.equal(parsed.ownRelay.state, 'connected');
  assert.equal(parsed.ownRelay.keyTail, '9a1b');

  // Hosts without `available` fall back to `relay.relays` and derive connecting/error summary states cleanly.
  const relaysOnly = parseRemoteStatus({
    state: 'on',
    hostName: 'DESKTOP-O9J83F7',
    account: null,
    relay: {
      state: 'on',
      relays: [
        { id: 'sh', url: 'https://sh.relay.kettu.sh', connection: { state: 'retrying', error: 'no_answer' }, rtt: null },
      ],
    },
  }, 'dev-harmony', 'en', 'Main relay', 'Official relay', knownRegions);
  assert.ok(relaysOnly);
  assert.equal(relaysOnly.accountSignedIn, false);
  assert.equal(relaysOnly.officialState, 'error');
  assert.deepEqual(
    relaysOnly.officialRegions.map((r) => [r.id, r.label, r.state, r.active]),
    [['sh', 'Shanghai', 'retrying', false]],
  );
});

test('resolveHostDiscoverableStatus 按远程访问与官方/自建中继组合准确判定可发现状态', () => {
  // 远程访问关闭 -> 无论中继与 discoverable 如何均为 disabled
  assert.deepEqual(resolveHostDiscoverableStatus(false, true, true, true, true), {
    active: false, enabled: true, mode: 'disabled',
  });
  // 无任何中继启用（含自建开启但未配置）-> disabled
  assert.deepEqual(resolveHostDiscoverableStatus(true, true, false, false, true), {
    active: false, enabled: true, mode: 'disabled',
  });
  assert.deepEqual(resolveHostDiscoverableStatus(true, true, false, true, false), {
    active: false, enabled: true, mode: 'disabled',
  });
  // 中继有效但 discoverable 关闭 -> off
  assert.deepEqual(resolveHostDiscoverableStatus(true, false, false, true, true), {
    active: true, enabled: false, mode: 'off',
  });
  // 仅官方中继开启 -> official
  assert.deepEqual(resolveHostDiscoverableStatus(true, true, true, false, false), {
    active: true, enabled: true, mode: 'official',
  });
  // 仅自建中继配置且开启 -> own（放开自建中继 discoverable 展示）
  assert.deepEqual(resolveHostDiscoverableStatus(true, true, false, true, true), {
    active: true, enabled: true, mode: 'own',
  });
  // 官方与自建中继同时开启 -> both
  assert.deepEqual(resolveHostDiscoverableStatus(true, true, true, true, true), {
    active: true, enabled: true, mode: 'both',
  });
});
