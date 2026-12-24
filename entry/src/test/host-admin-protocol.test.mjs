import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';
import { agentsTurnedOff, harnessesToAddTo, parseRichAgentStatus, takesStartMode } from '../main/ets/state/HostAgentsProtocol.ts';
import { encodeHostSettingsPatch, parseHostSettings, parseIdleReleaseState, parseInstalledPlugin, parseRelayRegionSamples } from '../main/ets/state/HostAdminProtocol.ts';
import { parsePluginSetting } from '../main/ets/state/BotProtocol.ts';
import { parsePluginSettingsList } from '../main/ets/state/MarketplaceProtocol.ts';
import {
  AGENT_DOT_COLORS,
  isRawOfficialEndpoint,
  pluginSettingDescription,
  pluginSettingOptionTitle,
  pluginSettingTitle,
  RELAY_URL,
} from '../../../kettu_kit/src/main/ets/index.ts';

test('LiveSessions parses image-refs, decodes sessions.blob base64url, and hydrates tool-digests via sessions.entry', () => {
  const wire = new LiveSessions('h1', 'Mac');
  const [, openReq] = wire.openSession('s1');
  const opened = wire.receive({
    type: 'response',
    id: openReq.id,
    result: {
      session: { id: 's1', agentId: 'claude', status: 'ready', projectPath: '/repo' },
      seq: 3,
      entries: [
        {
          id: 'u1',
          kind: 'user',
          at: 1000,
          content: [
            { type: 'text', text: 'Look at this' },
            { type: 'ref', ref: { kind: 'image', mimeType: 'image/png', blob: 'sha256-img1' } },
          ],
        },
        {
          id: 't1',
          kind: 'tool',
          at: 2000,
          title: 'Edit file',
          toolKind: 'edit',
          status: 'completed',
          rawInputDigest: { size: 4200, lines: 80 },
          content: [
            { type: 'digest', of: 'diff', size: 12000, path: 'src/app.ts', added: 42, removed: 7 },
            { type: 'ref', ref: { kind: 'image', mimeType: 'image/webp', blob: 'sha256-img2' } },
          ],
        },
      ],
    },
  });

  assert.equal(opened.thread.entries.length, 2);
  assert.deepEqual(opened.thread.entries[0].imageBlobs, [{ hash: 'sha256-img1', mimeType: 'image/png' }]);
  const tool = opened.thread.entries[1].tool;
  assert.equal(tool.digested, true);
  assert.deepEqual(tool.rawInputDigest, { size: 4200, lines: 80 });
  assert.equal(tool.contentDigests.length, 1);
  assert.deepEqual(tool.digestedDiffPaths, ['src/app.ts']);
  assert.deepEqual(tool.imageBlobs, [{ hash: 'sha256-img2', mimeType: 'image/webp' }]);

  // Fetch lazy blob (base64url without padding)
  const blobReq = wire.getSessionBlob('s1', 'sha256-img1');
  assert.equal(blobReq.method, 'sessions.blob');
  const blobUpdate = wire.receive({
    type: 'response',
    id: blobReq.id,
    result: { mimeType: 'image/png', bytes: 'SGVsbG8-_A' },
  });
  assert.equal(blobUpdate.sessionBlob.hash, 'sha256-img1');
  assert.equal(blobUpdate.sessionBlob.dataUrl, 'data:image/png;base64,SGVsbG8+/A==');

  // Hydrate digested tool entry via sessions.entry
  const entryReq = wire.getSessionEntry('s1', 't1');
  assert.equal(entryReq.method, 'sessions.entry');
  const hydratedUpdate = wire.receive({
    type: 'response',
    id: entryReq.id,
    result: {
      id: 't1',
      kind: 'tool',
      at: 2000,
      title: 'Edit file',
      toolKind: 'edit',
      status: 'completed',
      rawInput: '{"path":"src/app.ts"}',
      content: [{ type: 'diff', path: 'src/app.ts', oldText: 'old\n', newText: 'new\n' }],
    },
  });
  const hydratedTool = hydratedUpdate.thread.entries[1].tool;
  assert.equal(hydratedTool.digested, undefined);
  assert.equal(hydratedTool.diffs.length, 1);
  assert.equal(hydratedTool.rawInput, '{"path":"src/app.ts"}');
});

test('LiveSessions tracks session-list-delta revisions across listSessions(since) and events', () => {
  const wire = new LiveSessions('h1', 'Mac');
  assert.equal(wire.listRevision, undefined);
  const fullReq = wire.listSessions();
  assert.deepEqual(fullReq.params, {});
  const fullRes = wire.receive({
    type: 'response',
    id: fullReq.id,
    result: {
      revision: 12,
      full: true,
      changed: [{ id: 's1', agentId: 'claude', status: 'ready', updatedAt: 100 }],
      removed: [],
    },
  });
  assert.equal(wire.listRevision, 12);
  assert.equal(fullRes.sessions.length, 1);

  // Event advances revision
  wire.receive({
    type: 'event',
    event: {
      type: 'session.summary',
      rev: 13,
      summary: { id: 's2', agentId: 'codex', status: 'running', updatedAt: 200 },
    },
  });
  assert.equal(wire.listRevision, 13);

  // Incremental delta request carries since: 13
  const deltaReq = wire.listSessions(wire.listRevision);
  assert.deepEqual(deltaReq.params, { since: 13 });
  const deltaRes = wire.receive({
    type: 'response',
    id: deltaReq.id,
    result: {
      revision: 15,
      full: false,
      changed: [],
      removed: ['s1'],
    },
  });
  assert.equal(wire.listRevision, 15);
  assert.deepEqual(deltaRes.sessions.map(s => s.id), ['s2']);

  wire.reset();
  assert.equal(wire.listRevision, undefined);
});

test('LiveSessions decodes diagnostics, report, computer, updates, host.load, sharing, plugins, remote, notifications, agents, and repo folders', () => {
  const wire = new LiveSessions('h1', 'Mac');

  // Diagnostics + recording + debug mode
  const diagReq = wire.diagnosticsStatus();
  const diagRes = wire.receive({
    type: 'response',
    id: diagReq.id,
    result: {
      recording: { startedAt: 1000, sessionId: 's1' },
      canClearVerbose: true,
      logsPath: '/Users/me/Library/Logs/Kettu',
      debugMode: { cdpKind: 'electron', cdpPort: 9222, inspectors: [9229] },
    },
  });
  assert.equal(diagRes.diagnosticsStatus.recording.startedAt, 1000);
  assert.equal(diagRes.diagnosticsStatus.debugMode.cdpPort, 9222);
  assert.equal(diagRes.diagnosticsStatus.canClearVerbose, true);
  // The answer to deleting the detailed records says nothing of the rest.
  assert.equal(wire.receive({ type: 'response', id: wire.diagnosticsClearVerbose().id, result: null }).diagnosticsStatus, undefined);

  // Stop recording returns span + updated status
  const stopReq = wire.diagnosticsStopRecording();
  const stopRes = wire.receive({
    type: 'response',
    id: stopReq.id,
    result: { span: { from: 1000, to: 5000 }, status: { logsPath: '/tmp/logs' } },
  });
  assert.deepEqual(stopRes.diagnosticsStopResult.span, { from: 1000, to: 5000 });

  // Report with recorded span
  const repReq = wire.buildHostReport('Crash repro', { kind: 'span', from: 1000, to: 5000 }, {
    titles: true, messages: false, verbose: true, dumps: true,
  });
  assert.deepEqual(repReq.params.request.range, { kind: 'span', from: 1000, to: 5000 });
  assert.deepEqual(repReq.params.request.extras, ['titles', 'verbose', 'dumps']);
  const repRes = wire.receive({
    type: 'response',
    id: repReq.id,
    result: { ok: true, ref: 'rep-1', size: 2048, files: [{ path: 'main.log', size: 1024 }], zip: 'UEsDBBQ=' },
  });
  assert.equal(repRes.deviceReport.ref, 'rep-1');
  assert.equal(repRes.deviceReport.files[0].name, 'main.log');

  // Computer Use
  const cuaReq = wire.computerStatus();
  const cuaRes = wire.receive({
    type: 'response',
    id: cuaReq.id,
    result: {
      driver: true,
      accessibility: 'granted',
      screenRecording: 'denied',
      sessionType: 'wayland',
      desktop: 'GNOME',
    },
  });
  assert.equal(cuaRes.computerUseStatus.driver, true);
  assert.equal(cuaRes.computerUseStatus.accessibility, 'granted');
  assert.equal(cuaRes.computerUseStatus.screenRecording, 'denied');

  // Updates + event
  const updEvent = wire.receive({
    type: 'event',
    event: {
      type: 'updates.changed',
      status: {
        current: '0.1.50',
        mode: 'install',
        state: { kind: 'ready', version: '0.1.51', notes: { en: ['Fix bug'] } },
      },
    },
  });
  assert.equal(updEvent.updateStatus.stateKind, 'ready');
  assert.equal(updEvent.updateStatus.readyVersion, '0.1.51');
  assert.equal(updEvent.updateStatus.current, '0.1.50');

  // Host load event
  const loadEvent = wire.receive({
    type: 'event',
    event: {
      type: 'host.load',
      load: {
        at: 5000,
        cpu: { percent: 42, cores: 10 },
        memory: { used: 8e9, total: 16e9, state: 'plenty' },
        power: { systemWatts: 14.5 },
      },
    },
  });
  assert.equal(loadEvent.hostLoad.cpu.percent, 42);
  assert.equal(loadEvent.hostLoad.power.systemWatts, 14.5);

  // paths.complete preserves repoChildren
  const folderReq = wire.listFolder('/Users/me/Dev/');
  const folderRes = wire.receive({
    type: 'response',
    id: folderReq.id,
    result: {
      folder: '/Users/me/Dev',
      entries: [
        { kind: 'folder', name: 'Kettu', repo: true },
        { kind: 'folder', name: 'Notes', repo: false },
      ],
    },
  });
  assert.deepEqual(folderRes.folderListing.children, ['Kettu', 'Notes']);
  assert.deepEqual(folderRes.folderListing.repoChildren, ['Kettu']);

  // Notifications full choices
  const notifReq = wire.getNotifications();
  const notifRes = wire.receive({
    type: 'response',
    id: notifReq.id,
    result: {
      signedIn: true,
      target: { apns: true },
      choices: { permission: true, turnEnded: false, errors: true, routines: true, onlyAway: true, details: false, muted: ['s9'], tasks: true },
    },
  });
  assert.equal(notifRes.notificationsState.signedIn, true);
  assert.equal(notifRes.notificationsState.choices.turnEnded, false);
  assert.equal(notifRes.notificationsState.choices.tasks, true);
  assert.deepEqual(notifRes.mutedSessions, ['s9']);

  // Plugins list
  const plugReq = wire.listPlugins();
  const plugRes = wire.receive({
    type: 'response',
    id: plugReq.id,
    result: [{
      id: 'p1',
      source: { kind: 'kettu', id: 'l1' },
      enabled: true,
      contents: { name: 'Linear', title: 'Linear', permissions: ['network:api.linear.app', 'sessions.content'] },
      secretsSet: ['apiKey'],
    }],
  });
  assert.equal(plugRes.installedPlugins.length, 1);
  assert.equal(plugRes.installedPlugins[0].contents.title, 'Linear');
  assert.deepEqual(plugRes.installedPlugins[0].secretsSet, ['apiKey']);

  // Idle release
  const idleReq = wire.idleRelease();
  const idleRes = wire.receive({
    type: 'response',
    id: idleReq.id,
    result: { memory: 'tight', rule: { outOfView: 5, inView: 15, limit: 3, now: false }, fallback: [] },
  });
  assert.deepEqual(idleRes.idleRelease.rule, { outOfView: 5, inView: 15, limit: 3 });
});

test('parseRelayRegionSamples sanitizes bare IPs, URLs, and *.kettu.sh hostnames and never uses raw URL as id', () => {
  const samples = parseRelayRegionSamples({
    regions: [
      { url: 'https://47.77.214.74:34945', name: '47.77.214.74:34945', rttMs: 18 },
      { id: 'https://47.77.214.75:34945', url: 'https://47.77.214.75:34945', label: 'https://47.77.214.75:34945', rtt: 22 },
      { id: 'hk-1', url: 'https://hk.relay.kettu.sh', name: 'Hong Kong', names: { 'zh-CN': '香港' }, rttMs: 11 },
      { id: 'main', url: RELAY_URL, name: 'relay.kettu.sh', rttMs: 95 },
      { url: 'https://sg.relay.kettu.sh', label: 'sg.relay.kettu.sh', reachable: false },
    ],
  }, 'zh-CN', '主中继', '官方中继');

  assert.equal(samples.length, 5);
  assert.equal(samples[0].id, 'region-1');
  assert.equal(samples[0].label, '官方中继');
  assert.equal(samples[1].id, 'region-2');
  assert.equal(samples[1].label, '官方中继');
  assert.equal(samples[2].id, 'hk-1');
  assert.equal(samples[2].label, '香港');
  assert.equal(samples[3].id, 'main');
  assert.equal(samples[3].label, '主中继');
  assert.equal(samples[4].id, 'region-5');
  assert.equal(samples[4].label, '官方中继');

  for (const sample of samples) {
    assert.equal(isRawOfficialEndpoint(sample.id), false, `Sample id leaked raw endpoint: ${sample.id}`);
    assert.equal(isRawOfficialEndpoint(sample.label), false, `Sample label leaked raw endpoint: ${sample.label}`);
  }
});

test('parseHostSettings 正确解析 remote.discoverable 与 remote.ownRelayEnabled', () => {
  const parsed = parseHostSettings({
    remote: {
      enabled: true,
      relay: false,
      direct: true,
      directAddresses: ['192.168.1.5'],
      directPort: 41990,
      lan: true,
      discoverable: true,
      ownRelayEnabled: true,
      ownRelay: { url: 'https://relay.corp.test:7443', pin: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA' },
      ownRelayAccessKeySet: true,
    },
  });
  assert.ok(parsed);
  assert.equal(parsed.remote.discoverable, true);
  assert.equal(parsed.remote.ownRelayEnabled, true);
  assert.equal(parsed.remote.ownRelay, 'https://relay.corp.test:7443');
  assert.equal(parsed.remote.ownRelayPin, 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA');

  const off = parseHostSettings({
    remote: {
      enabled: true,
      relay: true,
      discoverable: false,
      ownRelayEnabled: false,
      ownRelay: 'https://relay.corp.test',
    },
  });
  assert.ok(off);
  assert.equal(off.remote.discoverable, false);
  assert.equal(off.remote.ownRelayEnabled, false);
  assert.equal(off.remote.ownRelay, 'https://relay.corp.test');
});

test('multi-relay host-admin RPCs, HostDetails.multiRelay, and settings fields roundtrip cleanly', () => {
  const wire = new LiveSessions();

  // HostDetails.multiRelay & capabilities
  const infoReq = wire.hostInfo();
  const infoRes = wire.receive({
    type: 'response',
    id: infoReq.id,
    result: {
      name: 'Mac Studio',
      system: 'darwin',
      arch: 'arm64',
      version: '0.1.73',
      kind: 'desktop',
      deviceId: 'dev-1',
      ownRelay: true,
      dualRelay: true,
      multiRelay: true,
      relayMeasure: true,
    },
  });
  assert.equal(infoRes.hostDetails.multiRelay, true);
  assert.equal(infoRes.hostDetails.dualRelay, true);
  assert.equal(infoRes.hostDetails.ownRelay, true);
  assert.equal(infoRes.hostDetails.relayMeasure, true);

  // Settings parsing with multi-relay fields
  const parsed = parseHostSettings({
    remote: {
      enabled: true,
      relay: true,
      relayMode: 'priority',
      officialRelay: true,
      communityRelay: true,
      ownRelays: [
        { id: 'home', name: 'Home NAS', url: 'https://nas.example:7443', pin: null, enabled: true },
        { id: 'corp', name: null, url: 'https://corp.example:8443', pin: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', enabled: false },
      ],
      relayOrder: ['own:home', 'official', 'community', 'own:corp'],
      webhookRelayId: 'home',
    },
  });
  assert.equal(parsed.remote.relayMode, 'priority');
  assert.equal(parsed.remote.officialRelay, true);
  assert.equal(parsed.remote.communityRelay, true);
  assert.equal(parsed.remote.ownRelays.length, 2);
  assert.equal(parsed.remote.ownRelays[0].name, 'Home NAS');
  assert.deepEqual(parsed.remote.relayOrder, ['own:home', 'official', 'community', 'own:corp']);
  assert.equal(parsed.remote.webhookRelayId, 'home');

  // Settings patch encoding for multi-relay fields
  const patchReq = wire.updateHostSettings({
    remote: {
      relayMode: 'auto',
      officialRelay: false,
      communityRelay: true,
      relayOrder: ['official', 'community', 'own:home'],
      webhookRelayId: null,
    },
  });
  assert.deepEqual(patchReq.params.patch.remote, {
    relayMode: 'auto',
    officialRelay: false,
    communityRelay: true,
    relayOrder: ['official', 'community', 'own:home'],
    webhookRelayId: null,
  });

  // Multi-relay RPC wire payloads (exact `key` field name matching desktop host-admin)
  const addReq = wire.remoteAddOwnRelay({
    url: 'https://nas.example:7443',
    key: 'krk_0123456789abcdef0123456789abcdef',
    pin: null,
    name: 'Home NAS',
  });
  assert.equal(addReq.method, 'remote.addOwnRelay');
  assert.deepEqual(addReq.params, {
    url: 'https://nas.example:7443',
    key: 'krk_0123456789abcdef0123456789abcdef',
    pin: null,
    name: 'Home NAS',
  });
  const addRes = wire.receive({
    type: 'response',
    id: addReq.id,
    result: { ok: true, id: 'home', url: 'https://nas.example:7443', pin: null, version: '0.1.9', features: ['web', 'sync'] },
  });
  assert.equal(addRes.ownRelayCheck.ok, true);
  assert.equal(addRes.ownRelayCheck.id, 'home');
  assert.deepEqual(addRes.ownRelayCheck.features, ['web', 'sync']);

  const failAdd = wire.remoteAddOwnRelay({ url: 'https://bad.example', key: null, pin: null });
  const failRes = wire.receive({ type: 'response', id: failAdd.id, result: { ok: false, problem: 'key_refused' } });
  assert.equal(failRes.ownRelayCheck.ok, false);
  assert.equal(failRes.ownRelayCheck.problem, 'key_refused');

  const updReq = wire.remoteUpdateOwnRelay({ id: 'home', name: 'Renamed', enabled: false });
  assert.equal(updReq.method, 'remote.updateOwnRelay');
  assert.deepEqual(updReq.params, { id: 'home', name: 'Renamed', enabled: false });

  const rmReq = wire.remoteRemoveOwnRelay('home');
  assert.equal(rmReq.method, 'remote.removeOwnRelay');
  assert.deepEqual(rmReq.params, { id: 'home' });

  const orderReq = wire.remoteReorderRelays(['official', 'own:home', 'community']);
  assert.equal(orderReq.method, 'remote.reorderRelays');
  assert.deepEqual(orderReq.params, { order: ['official', 'own:home', 'community'] });

  const modeReq = wire.remoteSetRelayMode('priority');
  assert.equal(modeReq.method, 'remote.setRelayMode');
  assert.deepEqual(modeReq.params, { mode: 'priority' });
});

test('Plugin settings parser supports multi-language objects on title, description, and options[].title', () => {
  const rawSettings = [
    {
      key: 'region',
      type: 'select',
      title: { en: 'API Region', 'zh-CN': '接口区域' },
      description: { en: 'Pick the closest endpoint.', 'zh-CN': '选择最近的服务器节点。' },
      default: 'us',
      options: [
        { value: 'us', title: { en: 'United States', 'zh-CN': '美国节点' } },
        { value: 'eu', title: 'Europe', titles: { 'zh-CN': '欧洲节点' } },
      ],
    },
    {
      key: 'autoSync',
      type: 'boolean',
      title: { 'zh-CN': '自动同步', en: 'Auto sync' },
      description: { 'zh-CN': '定时后台刷新。' },
      default: true,
    },
  ];

  const parsedList = parsePluginSettingsList(rawSettings);
  assert.equal(parsedList.length, 2);
  assert.equal(pluginSettingTitle(parsedList[0], 'zh-CN'), '接口区域');
  assert.equal(pluginSettingTitle(parsedList[0], 'en'), 'API Region');
  assert.equal(pluginSettingDescription(parsedList[0], 'zh-CN'), '选择最近的服务器节点。');
  assert.equal(pluginSettingDescription(parsedList[0], 'en'), 'Pick the closest endpoint.');
  assert.equal(pluginSettingOptionTitle(parsedList[0].options[0], 'zh-CN'), '美国节点');
  assert.equal(pluginSettingOptionTitle(parsedList[0].options[0], 'en'), 'United States');
  assert.equal(pluginSettingOptionTitle(parsedList[0].options[1], 'zh-CN'), '欧洲节点');
  assert.equal(pluginSettingDescription(parsedList[1], 'zh-CN'), '定时后台刷新。');

  // Verify HostAdminProtocol (`parseInstalledPlugin`) and BotProtocol (`parsePluginSetting`) share behavior.
  const installed = parseInstalledPlugin({
    id: 'plg-i18n',
    source: { kind: 'marketplace' },
    enabled: true,
    contents: {
      name: 'I18n Plugin',
      settings: rawSettings,
    },
    values: {},
    secretsSet: [],
  });
  assert.equal(pluginSettingTitle(installed.contents.settings[0], 'zh-CN'), '接口区域');
  assert.equal(pluginSettingOptionTitle(installed.contents.settings[0].options[0], 'zh-CN'), '美国节点');

  const botSetting = parsePluginSetting(rawSettings[0]);
  assert.equal(pluginSettingTitle(botSetting, 'zh-CN'), '接口区域');
  assert.equal(pluginSettingDescription(botSetting, 'en'), 'Pick the closest endpoint.');
});

test("a computer's settings are read where it keeps them", () => {
  const settings = parseHostSettings({
    general: { defaultAgent: null, defaultAgentUnset: 'last', sessionTitles: true },
    proxy: { mode: 'custom', url: 'http://127.0.0.1:7890', noProxy: 'localhost', applyToBrowser: true },
    terminal: { shellPath: '/bin/zsh' },
    git: { worktreeRoot: '/work/trees' },
    updates: { automatic: 'notify', channel: 'stable' },
    idleSessions: { release: 'never', outOfView: 5, inView: 15, limit: null },
  });
  assert.deepEqual([settings.general.defaultAgent, settings.general.defaultAgentUnset], ['', 'last']);
  assert.deepEqual(settings.proxy, { mode: 'custom', url: 'http://127.0.0.1:7890', noProxy: 'localhost', applyToBrowser: true });
  assert.deepEqual(
    [settings.terminal.shellPath, settings.git.worktreeRoot, settings.updates.automatic, settings.idleSessions.release],
    ['/bin/zsh', '/work/trees', 'notify', 'never'],
  );
  const bare = parseHostSettings({});
  assert.deepEqual([bare.proxy.mode, bare.general.defaultAgentUnset, bare.git.worktreeRoot], ['environment', undefined, '']);

  const rule = { outOfView: 5, inView: 15, limit: null, now: false };
  assert.deepEqual(parseIdleReleaseState({ memory: 'plenty', rule, fallback: [] }), { rule: { outOfView: 5, inView: 15, limit: null } });
  assert.deepEqual(parseIdleReleaseState({ memory: 'plenty', rule: null, fallback: [] }), {});
});

test("changes to a computer's settings name only what it takes", () => {
  // Anything beside the mode has the whole change refused, except with a proxy of one's own.
  assert.deepEqual(encodeHostSettingsPatch({ proxy: { mode: 'off', url: 'http://127.0.0.1:7890' } }), { proxy: { mode: 'off' } });
  assert.deepEqual(
    encodeHostSettingsPatch({ proxy: { mode: 'custom', url: 'http://127.0.0.1:7890' } }),
    { proxy: { mode: 'custom', url: 'http://127.0.0.1:7890', noProxy: '' } },
  );
  const patch = {
    general: { defaultAgent: null, defaultAgentUnset: 'ask' },
    terminal: { shellPath: null },
    git: { worktreeRoot: null },
    updates: { automatic: 'off' },
    idleSessions: { release: 'auto' },
    diagnostics: { verboseUntil: 1000 },
  };
  assert.deepEqual(encodeHostSettingsPatch(patch), patch);
});

const agentStatus = {
  id: 'claude-code~work', name: 'Work', harnessId: 'claude-code', harnessName: 'Claude Code', isDefault: false,
  state: 'ready', color: 'rose', apiKey: null, canLogout: false, account: { kind: 'account', label: 'Plan', email: null },
  binaryOverride: null, program: { command: 'claude', onPath: true },
  providers: [
    { id: 'one', name: 'One', methods: [{ type: 'key', label: 'API key' }], accounts: [{ id: null, label: 'Key', method: 'key' }] },
    { id: 'two', name: 'Two', methods: [{ type: 'oauth', label: 'Browser' }], accounts: [] },
  ],
};

test('an agent offers only what its computer takes for it', () => {
  const added = parseRichAgentStatus(agentStatus);
  assert.deepEqual([added.added, added.color, added.supportsApiKey, added.supportsLogout], [true, '#C0466C', false, false]);
  assert.deepEqual([added.takesProgram, added.program, added.binary], [true, 'claude', undefined]);
  assert.deepEqual(added.providers.map((p) => [p.takesKey, p.connected]), [[true, true], [false, false]]);

  const own = parseRichAgentStatus({
    ...agentStatus, id: 'codex', harnessId: 'codex', isDefault: true, color: undefined, program: null,
    apiKey: { set: false, providers: false }, canLogout: true,
  });
  assert.deepEqual([own.added, own.color, own.takesProgram, own.supportsApiKey, own.supportsLogout], [false, undefined, false, true, true]);
  // One a plugin brought leaves with the plugin.
  assert.equal(parseRichAgentStatus({ ...agentStatus, plugin: { id: 'p', name: 'P', icon: null } }).added, false);

  const single = parseRichAgentStatus({ ...agentStatus, id: 'gemini', harnessId: 'gemini', isDefault: true });
  assert.deepEqual(harnessesToAddTo([added, own, single]).map((a) => a.id), ['codex']);
});

test('an agent is turned off, and its new sessions get a mode, in the settings the computer keeps', () => {
  const settings = parseHostSettings({ disabledAgents: ['codex'], startModes: { codex: 'plan' } });
  assert.deepEqual([settings.disabledAgents, settings.startModes], [['codex'], { codex: 'plan' }]);
  assert.deepEqual(agentsTurnedOff(['codex'], 'gemini', false), ['codex', 'gemini']);
  assert.deepEqual(agentsTurnedOff(['codex'], 'codex', false), ['codex']);
  assert.deepEqual(agentsTurnedOff(['codex', 'gemini'], 'codex', true), ['gemini']);
  assert.deepEqual(encodeHostSettingsPatch({ disabledAgents: [], startModes: { codex: null } }), { disabledAgents: [], startModes: { codex: null } });
});

test('a mode for new sessions is offered only where the computer takes one', () => {
  assert.deepEqual(['claude-code', 'codex', 'opencode', 'gemini', 'added-by-a-plugin'].map(takesStartMode), [true, true, false, false, false]);
  const page = readFileSync(new URL('../main/ets/pages/HostAgentDetailPage.ets', import.meta.url), 'utf8');
  assert.match(/private modes\(\)[\s\S]*?\n  \}/.exec(page)[0], /if \(!takesStartMode\(/);
});

test('the sheets of the pages for agents bring their own close button, so the system adds none', () => {
  for (const name of ['HostAgentsPage', 'HostAgentDetailPage']) {
    const page = readFileSync(new URL(`../main/ets/pages/${name}.ets`, import.meta.url), 'utf8');
    const sheets = page.match(/\.bindSheet\([\s\S]*?\n\s*\}\);/g);
    assert.ok(sheets.length > 0);
    for (const sheet of sheets) assert.match(sheet, /showClose: false/);
    // Nothing is left to show once the task is over, so its log closes.
    const log = sheets.find((sheet) => sheet.includes('LogSheetModal'));
    if (log !== undefined) assert.match(log, /task !== undefined/);
  }
});

test('changes to an agent have the shape the computer takes', () => {
  const wire = new LiveSessions();
  const sent = (request) => [request.method, request.params];
  assert.deepEqual(sent(wire.addAgent('codex', 'Work', null)), ['settings.addAgent', { harnessId: 'codex', name: 'Work', folder: null }]);
  assert.deepEqual(sent(wire.setAgentBinary('codex', '/opt/codex')), ['settings.setAgentBinary', { harnessId: 'codex', path: '/opt/codex' }]);
  assert.deepEqual(sent(wire.setAgentColor('codex~work', 'teal')), ['settings.setAgentColor', { agentId: 'codex~work', color: 'teal' }]);
  assert.deepEqual(AGENT_DOT_COLORS.map((c) => c.id), ['teal', 'violet', 'amber', 'rose', 'green', 'slate']);
  assert.deepEqual(sent(wire.setAutoCompact('codex', null)), ['agents.setAutoCompact', { agentId: 'codex', change: { model: null, value: null } }]);

  const asked = wire.autoCompactSettings('codex');
  assert.deepEqual(sent(asked), ['agents.autoCompact', { agentId: 'codex' }]);
  const answer = { unit: 'percent', min: 10, max: 100, all: 85, allOther: null, models: null, file: null };
  const { autoCompactSettings } = wire.receive({ type: 'response', id: asked.id, result: answer });
  assert.deepEqual([autoCompactSettings.unit, autoCompactSettings.all], ['percent', 85]);
});

test('detailed records are turned on and off in the settings of the computer', () => {
  assert.deepEqual(encodeHostSettingsPatch({ diagnostics: { verboseUntil: null } }), { diagnostics: { verboseUntil: null } });
  // What the page shows is read from the settings too, as the status says nothing of it.
  const read = path => readFileSync(new URL(`../main/ets/${path}`, import.meta.url), 'utf8');
  const store = read('state/AppStore.ets');
  const from = store.indexOf('async setDiagnosticsVerbose(');
  const set = store.slice(from, store.indexOf('\n  }', from));
  assert.match(set, /verboseUntil: verbose \? .+ : null/);
  assert.doesNotMatch(set, /clearDiagnosticsVerbose/);
  const section = read('components/HostDiagnosticsSection.ets');
  assert.match(section, /hostSettingsByHost\[this\.hostId\]\?\.diagnostics\?\.verboseUntil/);
  assert.match(section, /canClearVerbose === true && !isHostVerboseActive/);
});
