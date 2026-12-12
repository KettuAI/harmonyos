import assert from 'node:assert/strict';
import test from 'node:test';

import {
  activeSshVaultCredentials,
  activeSshVaultServers,
  agentsUsingProvider,
  canTrustSshProbes,
  evaluateRemoteDisconnectGuard,
  filterLiveLoadReadings,
  formatProviderBalance,
  formatProviderCompactPrice,
  formatProviderContextTokens,
  formatProviderMoney,
  hostLoadWindowMs,
  KETTU_THEME_BUILTIN_ID,
  parseThemeColorRgba,
  providerEnabledModelCount,
  resolveThemeColorToken,
  resolveThemeVariantHexMap,
  rgbaToArkHex,
  rgbaWithAlphaToArkHex,
  sshServerEndpoint,
  SYNC_CORE_DOMAIN_KEYS,
  SYNC_OPTIONAL_DOMAIN_KEYS,
  syncActiveHandoff,
  syncFullCommandLine,
  syncPendingApprovals,
  syncPendingAttentionCount,
} from '../main/ets/index.ts';

import {
  encodeHostSettingsPatch,
  parseHostSettings,
} from '../../../entry/src/main/ets/state/HostAdminProtocol.ts';
import {
  applyModelProviderSync,
  createModelProvider,
  listAgentProviderBindings,
  listModelProviders,
  parseDiscoveredConfigProviders,
  parseHostModelProviders,
  parseProviderPresets,
  parseProviderSyncModelsResult,
  parseProviderTestResult,
  testModelProvider,
} from '../../../entry/src/main/ets/state/ProvidersProtocol.ts';
import {
  parseSshAuditRecords,
  parseSshLeases,
  parseSshPortForwards,
  parseSshProbeResults,
  parseSshVaultSnapshot,
  probeSshServers,
  trustSshHostKeys,
  upsertSshServer,
} from '../../../entry/src/main/ets/state/SshVaultProtocol.ts';
import {
  addCustomThemeJson,
  fetchHostThemes,
  fetchThemeCatalog,
  parseThemeInstallResponse,
} from '../../../entry/src/main/ets/state/ThemesProtocol.ts';
import {
  isSyncRpcRestrictedError,
  parseHostConfigSyncState,
  resolveCloudSyncGateItems,
} from '../../../entry/src/main/ets/state/RemoteFilesSyncProtocol.ts';

test('Model Providers parsers, formatters, RPC wrappers, and one-way agent reverse lookup', async () => {
  const providers = parseHostModelProviders({
    providers: [
      {
        id: 'prov-1',
        name: 'Anthropic Direct',
        presetId: 'anthropic',
        category: 'builtin',
        enabled: true,
        apiKeySet: true,
        keyHint: 'sk-ant-•••9a',
        endpoints: {
          anthropic: 'https://api.anthropic.com',
          openai_responses: 'https://api.example.com/v1/responses',
        },
        balance: { remaining: 24.5, currency: 'USD' },
        models: [
          {
            id: 'claude-sonnet-4-6',
            name: 'Claude Sonnet 4.6',
            enabled: true,
            contextWindow: 200000,
            pricing: { input: 3, output: 15, currency: 'USD' },
          },
          {
            id: 'claude-haiku-4-5',
            enabled: false,
            contextWindow: 1000000,
          },
        ],
      },
    ],
  });

  assert.equal(providers.length, 1);
  assert.equal(providers[0].hasKey, true);
  assert.equal(providers[0].endpoints.anthropic, 'https://api.anthropic.com');
  assert.equal(providers[0].endpoints.openaiResponses, 'https://api.example.com/v1/responses');
  assert.equal(providerEnabledModelCount(providers[0]), 1);
  assert.equal(formatProviderContextTokens(200000), '200K');
  assert.equal(formatProviderContextTokens(1000000), '1M');
  assert.equal(formatProviderMoney(24.5, 'USD'), '$24.50');
  assert.equal(formatProviderMoney(8.5, 'CNY'), '¥8.50');
  assert.equal(formatProviderCompactPrice(providers[0].models[0].pricing), '$3.00 / $15.00');
  assert.equal(formatProviderBalance(providers[0].balance), '$24.50');

  const presets = parseProviderPresets({
    presets: [
      { id: 'openrouter', name: 'OpenRouter', category: 'aggregator', baseUrl: 'https://openrouter.ai/api/v1' },
    ],
  });
  assert.equal(presets[0].endpoints.openaiChat, 'https://openrouter.ai/api/v1');

  const discovered = parseDiscoveredConfigProviders([
    { id: 'disc-1', name: 'DeepSeek', source: '~/.codex/config.toml', hasKey: true, models: ['deepseek-reasoner'] },
  ]);
  assert.equal(discovered.length, 1);
  assert.equal(discovered[0].source, '~/.codex/config.toml');

  const testRes = parseProviderTestResult({ ok: true, latencyMs: 128, model: 'claude-sonnet-4-6' });
  assert.equal(testRes.ok, true);
  assert.equal(testRes.latencyMs, 128);

  const syncRes = parseProviderSyncModelsResult({
    added: [{ id: 'gpt-5.2', enabled: true }],
    removed: ['gpt-4-legacy'],
    unchangedCount: 4,
  });
  assert.equal(syncRes.added.length, 1);
  assert.deepEqual(syncRes.removed, ['gpt-4-legacy']);
  assert.equal(syncRes.unchangedCount, 4);

  const calls = [];
  const rpc = async (method, params) => {
    calls.push({ method, params });
    if (method === 'providers.list') return { providers: [{ id: 'p1', name: 'P1', enabled: true, models: [] }] };
    if (method === 'providers.create') return { provider: { id: 'p2', name: 'Custom', enabled: true, models: [] } };
    if (method === 'providers.test') return { ok: true, latencyMs: 85 };
    if (method === 'providers.applyModelSync') return { provider: { id: 'p1', name: 'P1', enabled: true, models: [{ id: 'm1', enabled: true }] } };
    if (method === 'agentProviders.listAll') {
      return {
        agents: {
          claude: { name: 'Claude Code', providerIds: ['prov-1'], defaultProviderId: 'prov-1' },
          codex: { name: 'Codex', providerIds: ['prov-2'] },
        },
      };
    }
    return null;
  };

  const listed = await listModelProviders(rpc);
  assert.equal(listed.length, 1);
  const created = await createModelProvider(rpc, {
    name: 'Custom',
    endpoints: { openaiResponses: 'https://api.custom.dev/v1/responses' },
    models: [{ id: 'm1', enabled: true }],
  });
  assert.equal(created?.id, 'p2');
  const tested = await testModelProvider(rpc, 'p1', 'm1');
  assert.equal(tested.ok, true);
  await applyModelProviderSync(rpc, 'p1', ['m1'], ['old-m']);

  const bindings = await listAgentProviderBindings(rpc);
  const used = agentsUsingProvider('prov-1', bindings);
  assert.equal(used.length, 1);
  assert.equal(used[0].agentId, 'claude');
  assert.equal(calls.map((c) => c.method).join(','),
    'providers.list,providers.create,providers.test,providers.applyModelSync,agentProviders.listAll');
});

test('Managed SSH Vault parsers, endpoint formatting, and SHA256 mismatch confirmation guard', async () => {
  const snapshot = parseSshVaultSnapshot({
    enabled: true,
    mismatchServerIds: ['srv-prod'],
    servers: [
      {
        id: 'srv-prod',
        alias: 'prod-1',
        host: '10.0.1.5',
        port: 2222,
        username: 'deploy',
        tier: 'production',
        hostKey: { algorithm: 'ssh-ed25519', fingerprint: 'SHA256:AAAA', verifiedAt: 1700000000000 },
      },
      {
        id: 'srv-deleted',
        alias: 'old',
        host: '10.0.1.9',
        port: 22,
        username: 'root',
        tier: 'standard',
        deletedAt: 1700000001000,
      },
    ],
    credentials: [
      { id: 'c1', label: 'Prod Key', authType: 'key', hasSecret: true },
      { id: 'c2', label: 'Old Key', authType: 'password', hasSecret: true, deletedAt: 1700000002000 },
    ],
  });

  const activeSrvs = activeSshVaultServers(snapshot.servers);
  assert.equal(activeSrvs.length, 1);
  assert.equal(sshServerEndpoint(activeSrvs[0]), 'deploy@10.0.1.5:2222');
  assert.equal(activeSshVaultCredentials(snapshot.credentials).length, 1);

  const probes = parseSshProbeResults([
    {
      serverId: 'srv-new',
      alias: 'staging',
      endpoint: 'ubuntu@10.0.2.4',
      status: 'unverified',
      receivedAlgorithm: 'ssh-ed25519',
      receivedFingerprint: 'SHA256:NEWKEY',
    },
    {
      serverId: 'srv-prod',
      alias: 'prod-1',
      endpoint: 'deploy@10.0.1.5:2222',
      status: 'mismatch',
      expectedAlgorithm: 'ssh-ed25519',
      expectedFingerprint: 'SHA256:AAAA',
      receivedAlgorithm: 'ssh-ed25519',
      receivedFingerprint: 'SHA256:BBBB',
    },
  ]);

  // Must block trusting while any mismatch lacks explicit confirmation!
  assert.equal(canTrustSshProbes(probes, []), false);
  // Once explicitly confirmed, trusting is permitted.
  assert.equal(canTrustSshProbes(probes, ['srv-prod']), true);
  // Matched-only probe has nothing to trust.
  assert.equal(canTrustSshProbes([{ serverId: 's1', alias: 'a', endpoint: 'x', status: 'matched' }], []), false);

  const audits = parseSshAuditRecords({
    records: [{ id: 'a1', timestamp: 1700000005000, action: 'exec', serverAlias: 'prod-1', command: 'uptime', exitCode: 0 }],
  });
  assert.equal(audits[0].command, 'uptime');

  const forwards = parseSshPortForwards({
    forwards: [{ id: 'f1', serverId: 'srv-prod', serverAlias: 'prod-1', localPort: 5432, remotePort: 5432 }],
  });
  assert.equal(forwards[0].localHost, '127.0.0.1');

  const leases = parseSshLeases({
    leases: [{ id: 'l1', sessionId: 's1', agentName: 'Claude', serverIds: ['srv-prod'], serverAliases: ['prod-1'], tier: 'production', level: 'exec', expiresAt: null }],
  });
  assert.equal(leases[0].level, 'exec');

  const rpcCalls = [];
  const rpc = async (method, params) => {
    rpcCalls.push({ method, params });
    if (method === 'ssh.probeServers') return { results: [] };
    return { enabled: true, servers: [], credentials: [] };
  };
  await upsertSshServer(rpc, { alias: 'dev', host: '10.0.0.1', port: 22, username: 'me', tier: 'standard' });
  await probeSshServers(rpc, ['srv-prod']);
  await trustSshHostKeys(rpc, [{ serverId: 'srv-prod', algorithm: 'ssh-ed25519', fingerprint: 'SHA256:BBBB', replaceExisting: true }]);
  assert.deepEqual(rpcCalls.map((c) => c.method), ['sshVault.upsertServer', 'ssh.probeServers', 'sshVault.trustHostKeys']);
});

test('Dynamic Themes CSS color parser (#hex, rgb, hsl, oklch, oklab), fallback inheritance, and RPC parsing', async () => {
  // Hex formats
  assert.equal(rgbaToArkHex(parseThemeColorRgba('#3c85e9')), '#3C85E9');
  assert.equal(rgbaToArkHex(parseThemeColorRgba('#fff')), '#FFFFFF');
  assert.equal(rgbaToArkHex(parseThemeColorRgba('#0008')), '#88000000');

  // rgb / rgba (comma and modern space/slash syntax)
  assert.equal(rgbaToArkHex(parseThemeColorRgba('rgb(60, 133, 233)')), '#3C85E9');
  assert.equal(rgbaToArkHex(parseThemeColorRgba('rgb(60 133 233 / 50%)')), '#803C85E9');
  assert.equal(rgbaWithAlphaToArkHex(parseThemeColorRgba('#3C85E9'), 0.25), '#403C85E9');

  // hsl / hsla
  const hslBlue = parseThemeColorRgba('hsl(240, 100%, 50%)');
  assert.ok(hslBlue);
  assert.equal(hslBlue.r, 0);
  assert.equal(hslBlue.g, 0);
  assert.equal(hslBlue.b, 255);

  // oklab & oklch
  const whiteOklab = parseThemeColorRgba('oklab(1 0 0)');
  assert.ok(whiteOklab);
  assert.equal(whiteOklab.r, 255);
  assert.equal(whiteOklab.g, 255);
  assert.equal(whiteOklab.b, 255);

  const vividOklch = parseThemeColorRgba('oklch(0.65 0.18 250)');
  assert.ok(vividOklch);
  assert.ok(vividOklch.b > vividOklch.r, 'Hue 250deg in oklch should be predominantly blue');

  // transparent & invalid
  assert.equal(parseThemeColorRgba('transparent')?.a, 0);
  assert.equal(parseThemeColorRgba('not-a-color'), undefined);

  // Fallback token inheritance: switch-on -> control-on -> attention
  const tokens = {
    'bg-surface': '#1B1D24',
    attention: '#F2581B',
  };
  assert.equal(rgbaToArkHex(resolveThemeColorToken(tokens, 'switch-on')), '#F2581B');
  assert.equal(rgbaToArkHex(resolveThemeColorToken(tokens, 'bg-raised')), '#1B1D24');
  const resolvedMap = resolveThemeVariantHexMap(tokens);
  assert.equal(resolvedMap['send'], '#F2581B');
  assert.equal(resolvedMap['primary-foreground'], '#1B1D24');

  // Protocol parsing including conflict token
  const conflict = parseThemeInstallResponse({
    ok: false,
    conflict: true,
    conflictToken: 'tok-99',
    existingName: 'Nordic Ink',
  });
  assert.equal(conflict.conflict, true);
  assert.equal(conflict.conflictToken, 'tok-99');
  assert.equal(conflict.existingName, 'Nordic Ink');

  const rpc = async (method) => {
    if (method === 'themes.get') {
      return {
        activeId: 'nord',
        themes: [
          { id: KETTU_THEME_BUILTIN_ID, name: 'Kettu', builtin: true, light: {}, dark: {} },
          { id: 'nord', name: 'Nord', author: 'Arctic', tokens: { light: { 'bg-app': '#ECEFF4' }, dark: { 'bg-app': '#2E3440' } } },
        ],
      };
    }
    if (method === 'themes.catalog') {
      return { themes: [{ id: 'tokyo', name: 'Tokyo Night', light: { 'bg-app': '#D5D6DB' }, dark: { 'bg-app': '#1A1B26' } }] };
    }
    if (method === 'themes.add') {
      return { ok: true, theme: { id: 'custom-1', name: 'Custom', light: { 'bg-app': '#FFFFFF' }, dark: { 'bg-app': '#111111' } } };
    }
    return null;
  };

  const hostThemes = await fetchHostThemes(rpc);
  assert.equal(hostThemes.themes.length, 2);
  assert.equal(hostThemes.themes[1].theme.dark['bg-app'], '#2E3440');
  const catalog = await fetchThemeCatalog(rpc, true);
  assert.equal(catalog.themes[0].id, 'tokyo');
  const added = await addCustomThemeJson(rpc, 'custom.json', '{}');
  assert.equal(added.ok, true);
});

test('Cloud Sync dual-format sync.status parsing (13 domains including Memory, SAS handoff, executable gate)', async () => {
  assert.equal(SYNC_CORE_DOMAIN_KEYS.length, 10);
  assert.equal(SYNC_OPTIONAL_DOMAIN_KEYS.length, 3);
  assert.ok(SYNC_CORE_DOMAIN_KEYS.includes('memory'));

  const state = parseHostConfigSyncState({
    status: 'synced',
    enabled: true,
    keyInitialized: true,
    keyFingerprint: 'kt-9a8b7c6d',
    backendId: 'kettu-cloud',
    lastSyncAt: 1700001000000,
    usedBytes: 512000,
    quotaBytes: 52428800,
    vaultGeneration: 14,
    objectCount: 88,
    coreDomains: [
      { key: 'settings', enabled: true },
      { key: 'memory', enabled: true },
    ],
    optionalDomains: [
      { key: 'sshVault', enabled: true },
    ],
    pendingGateItems: [
      { id: 'g1', domain: 'mcp', name: 'github-mcp', command: 'npx', args: ['-y', '@modelcontextprotocol/server-github'], sourceDevice: 'MacBook Pro' },
    ],
    conflicts: [
      { id: 'cf1', domain: 'settings', path: 'settings.json' },
    ],
    pendingHandoff: {
      id: 'h1',
      fromDeviceId: 'dev-2',
      fromDeviceName: 'Studio Mac',
      sasCode: '482910',
      requestedAt: 1700001100000,
      status: 'pending',
    },
  });

  assert.equal(state.hasKey, true);
  assert.equal(state.backend, 'kettu-cloud');
  assert.ok(state.domains.includes('memory'));
  assert.ok(state.domains.includes('sshVault'));
  assert.equal(syncPendingApprovals(state).length, 1);
  assert.equal(syncFullCommandLine(syncPendingApprovals(state)[0]), 'npx -y @modelcontextprotocol/server-github');
  assert.equal(syncActiveHandoff(state)?.sasCode, '482910');
  assert.equal(syncPendingAttentionCount(state), 3);
  assert.equal(isSyncRpcRestrictedError('Method not supported: local only'), true);
  assert.equal(isSyncRpcRestrictedError('network timeout'), false);

  let calledMethod = '';
  await resolveCloudSyncGateItems(async (method) => {
    calledMethod = method;
    return { status: 'synced', enabled: true, keyInitialized: true };
  }, ['g1'], []);
  assert.equal(calledMethod, 'sync.resolveGateItems');
});

test('Owner-editable Remote Access D2 disconnect guard, HostSettings round-trip, and HostLoad 5m/15m/1h windows', () => {
  // Always confirm disable_remote, reset_remote, remove_this_device
  assert.equal(evaluateRemoteDisconnectGuard('disable_remote', {
    activeRoute: 'direct', relayEnabled: true, ownRelayEnabled: true, directEnabled: true,
  }).requiresConfirm, true);
  assert.equal(evaluateRemoteDisconnectGuard('reset_remote', {
    activeRoute: 'relay', relayEnabled: true, ownRelayEnabled: false, directEnabled: true,
  }).severe, true);

  // Disabling relay while connected over direct AND direct is enabled -> safe, no confirm
  assert.equal(evaluateRemoteDisconnectGuard('disable_official_relay', {
    activeRoute: 'direct', relayEnabled: true, ownRelayEnabled: false, directEnabled: true,
  }).requiresConfirm, false);

  // Disabling relay while connected over relay -> must confirm!
  const relayGuard = evaluateRemoteDisconnectGuard('disable_official_relay', {
    activeRoute: 'relay', relayEnabled: true, ownRelayEnabled: false, directEnabled: true,
  });
  assert.equal(relayGuard.requiresConfirm, true);
  assert.equal(relayGuard.willDisconnectNow, true);
  assert.equal(relayGuard.reasonKey, 'disable_active_relay');

  // Changing TCP port while on direct -> must confirm; while on relay -> safe
  assert.equal(evaluateRemoteDisconnectGuard('change_direct_port', {
    activeRoute: 'direct', relayEnabled: true, ownRelayEnabled: false, directEnabled: true,
  }).requiresConfirm, true);
  assert.equal(evaluateRemoteDisconnectGuard('change_direct_port', {
    activeRoute: 'relay', relayEnabled: true, ownRelayEnabled: false, directEnabled: true,
  }).requiresConfirm, false);

  // Owner-editable HostSettings parse & encode
  const parsedSettings = parseHostSettings({
    general: { defaultAgent: 'claude', sessionTitles: false },
    remote: { enabled: true, relay: true, direct: true, directPort: 9443, terminal: false, preventSleep: true, discoverable: false },
  });
  assert.equal(parsedSettings?.general.sessionTitles, false);
  assert.equal(parsedSettings?.remote.terminal, false);
  assert.equal(parsedSettings?.remote.preventSleep, true);
  assert.equal(parsedSettings?.remote.directPort, 9443);

  const patch = encodeHostSettingsPatch({
    general: { sessionTitles: true, defaultAgent: 'codex' },
    remote: { terminal: true, preventSleep: false, directPort: 8888, discoverable: true },
  });
  assert.deepEqual(patch, {
    general: { defaultAgent: 'codex', sessionTitles: true },
    remote: { terminal: true, preventSleep: false, discoverable: true, directPort: 8888 },
  });

  // HostLoad 5m / 15m / 1h rolling window filtering
  assert.equal(hostLoadWindowMs('5m'), 300000);
  assert.equal(hostLoadWindowMs('15m'), 900000);
  assert.equal(hostLoadWindowMs('1h'), 3600000);
  const now = 10_000_000;
  const samples = [
    { at: now - 40 * 60 * 1000, received: now, cpu: 10, memory: 40 },
    { at: now - 10 * 60 * 1000, received: now, cpu: 20, memory: 45 },
    { at: now - 2 * 60 * 1000, received: now, cpu: 30, memory: 50 },
    { at: now, received: now, cpu: 35, memory: 52 },
  ];
  assert.equal(filterLiveLoadReadings(samples, '5m', now).length, 2);
  assert.equal(filterLiveLoadReadings(samples, '15m', now).length, 3);
  assert.equal(filterLiveLoadReadings(samples, '1h', now).length, 4);
});
