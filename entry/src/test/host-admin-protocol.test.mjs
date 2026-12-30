import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { LiveSessions } from '../main/ets/state/LiveSessions.ts';
import { agentsTurnedOff, harnessesToAddTo, parseRichAgentStatus, runHostHarnessUninstall, takesStartMode } from '../main/ets/state/HostAgentsProtocol.ts';
import { encodeHostSettingsPatch, hostSupportsAgyAutoCompact, parseHostSettings, parseIdleReleaseState, parseInstalledPlugin, parseRelayRegionSamples } from '../main/ets/state/HostAdminProtocol.ts';
import { parsePluginSetting } from '../main/ets/state/BotProtocol.ts';
import { parsePluginSettingsList } from '../main/ets/state/MarketplaceProtocol.ts';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';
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
});

test('remote settings are read in the shape a computer keeps them', () => {
  const read = remote => parseHostSettings({ remote: { enabled: true, ...remote } }).remote;
  const set = read({
    direct: { enabled: false, web: true, port: 41990, addresses: ['192.0.2.5'], listen: null },
    preventSleep: 'ac',
  });
  assert.equal(set.direct, false);
  assert.equal(set.lan, true);
  assert.equal(set.directPort, 41990);
  assert.deepEqual(set.directAddresses, ['192.0.2.5']);
  assert.equal(set.preventSleep, 'ac');

  const plain = read({ direct: { enabled: true, web: false, port: null, addresses: [], listen: null }, preventSleep: 'always' });
  assert.equal(plain.direct, true);
  assert.equal(plain.lan, false);
  assert.equal(plain.directPort, 0);
  assert.equal(plain.preventSleep, 'always');
  assert.equal(read({ preventSleep: 'off' }).preventSleep, 'off');
});

test('a remote settings change holds only what a computer takes from a phone', () => {
  const wire = new LiveSessions();
  const request = wire.updateHostSettings({
    remote: { name: 'Studio', allowUserForwards: false, allowLanForwards: true, inboxRequireConfirm: true },
  });
  assert.deepEqual(request.params.patch, {
    remote: { name: 'Studio', allowUserForwards: false, allowLanForwards: true, inbox: { requireConfirm: true } },
  });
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

test('harness uninstall encodes agents patch, respects install state, and writes uninstalled setting', async () => {
  assert.deepEqual(
    encodeHostSettingsPatch({ agents: { antigravity: { uninstalled: true, enabled: false } } }),
    { agents: { antigravity: { uninstalled: true, enabled: false } } },
  );

  // Not-installed and already-uninstalled default harnesses must not advertise supportsUninstall.
  const notInstalled = parseRichAgentStatus({
    id: 'antigravity',
    name: 'Google Antigravity',
    harnessId: 'antigravity',
    isDefault: true,
    registered: true,
    uninstalled: false,
    state: 'not-installed',
    cli: { command: 'agy', installed: null },
    package: null,
    release: null,
    binaryOverride: null,
  });
  assert.equal(notInstalled.supportsUninstall, false);

  const alreadyUninstalled = parseRichAgentStatus({
    id: 'codex',
    name: 'Codex',
    harnessId: 'codex',
    isDefault: true,
    registered: false,
    uninstalled: true,
    state: 'ready',
    cli: { command: 'codex', installed: { path: '/usr/local/bin/codex', version: '1.0.0' } },
  });
  assert.equal(alreadyUninstalled.supportsUninstall, false);

  const installedCli = parseRichAgentStatus({
    id: 'codex',
    name: 'Codex',
    harnessId: 'codex',
    isDefault: true,
    registered: true,
    uninstalled: false,
    state: 'ready',
    cli: { command: 'codex', installed: { path: '/usr/local/bin/codex', version: '1.0.0' } },
  });
  assert.equal(installedCli.supportsUninstall, true);

  // LiveSessions.uninstallAgent sends removeProgram and parses program-uninstall errors.
  const wire = new LiveSessions();
  const req = wire.uninstallAgent('antigravity');
  assert.deepEqual([req.method, req.params], ['agents.uninstall', { agentId: 'antigravity', removeProgram: false }]);
  const resp = wire.receive({ type: 'response', id: req.id, result: { command: 'brew uninstall agy', error: 'cli busy' } });
  assert.equal(resp.agentUninstallError, 'cli busy');

  // Uninstall sequence calls agents.uninstall -> settings.removeAgent for registered agents -> settings.update uninstalled.
  const steps = [];
  const allAgents = [
    { id: 'codex', harnessId: 'codex', registered: true },
    { id: 'codex~work', harnessId: 'codex', registered: true },
    { id: 'codex~off', harnessId: 'codex', registered: false },
    { id: 'claude-code', harnessId: 'claude-code', registered: true },
  ];
  const err = await runHostHarnessUninstall('codex', allAgents, {
    uninstall: async (id, removeProgram) => { steps.push(['uninstall', id, removeProgram]); return 'cli failed'; },
    removeAgent: async (id) => { steps.push(['removeAgent', id]); },
    markUninstalled: async (id) => { steps.push(['markUninstalled', id]); },
  }, false);
  assert.equal(err, 'cli failed');
  assert.deepEqual(steps, [
    ['uninstall', 'codex', false],
    ['removeAgent', 'codex'],
    ['removeAgent', 'codex~work'],
    ['markUninstalled', 'codex'],
  ]);

  // Failing settings.update surfaces the error instead of succeeding silently.
  await assert.rejects(
    () => runHostHarnessUninstall('codex', allAgents, {
      uninstall: async () => undefined,
      removeAgent: async () => {},
      markUninstalled: async () => { throw new Error('settings refused'); },
    }, false),
    /settings refused/,
  );

  // Verify AppStore.uninstallHostAgent and HostAgentDetailPage wire the flow and surface failures.
  const read = path => readFileSync(new URL(`../main/ets/${path}`, import.meta.url), 'utf8');
  const store = read('state/AppStore.ets');
  const fnStart = store.indexOf('async uninstallHostAgent(');
  const fnBody = store.slice(fnStart, store.indexOf('\n  }', fnStart));
  assert.match(fnBody, /runHostHarnessUninstall/);
  assert.match(fnBody, /uninstalled:\s*true/);
  const page = read('pages/HostAgentDetailPage.ets');
  assert.match(page, /this\.change\([\s\S]*?uninstallHostAgent/);
});

test('idleSessions.compact* and agents.antigravity.autoCompactThreshold parse and encode cleanly', () => {
  // Older host omits compact* fields and agents.antigravity.autoCompactThreshold: keep undefined so UI gates hide them.
  const older = parseHostSettings({
    idleSessions: { release: 'auto', outOfView: 5, inView: 30, limit: null },
    agents: { antigravity: { name: 'Agy' } },
  });
  assert.equal(older.idleSessions.release, 'auto');
  assert.equal(older.idleSessions.compact, undefined);
  assert.equal(older.idleSessions.compactMinPercent, undefined);
  assert.equal(older.idleSessions.compactLeadMinutes, undefined);
  assert.equal(older.idleSessions.compactShortCache, undefined);
  assert.equal(older.agents, undefined);
  assert.equal(hostSupportsAgyAutoCompact('0.1.108', older), false);

  // Newer host sends idle compact policy fields and Antigravity numeric threshold.
  const newer = parseHostSettings({
    idleSessions: {
      release: 'auto',
      compact: true,
      compactMinPercent: 60,
      compactLeadMinutes: 10,
      compactShortCache: true,
    },
    agents: {
      antigravity: { autoCompactThreshold: 75 },
      codex: { autoCompactThreshold: 5 }, // out of range ignored
    },
  });
  assert.deepEqual(newer.idleSessions, {
    release: 'auto',
    compact: true,
    compactMinPercent: 60,
    compactLeadMinutes: 10,
    compactShortCache: true,
  });
  assert.deepEqual(newer.agents, { antigravity: { autoCompactThreshold: 75 } });
  assert.equal(hostSupportsAgyAutoCompact('0.1.108', newer), true);

  // Explicit false disables Antigravity threshold compaction and still signals field presence.
  const disabledAgy = parseHostSettings({
    agents: { antigravity: { autoCompactThreshold: false } },
  });
  assert.deepEqual(disabledAgy.agents, { antigravity: { autoCompactThreshold: false } });
  assert.equal(hostSupportsAgyAutoCompact('0.1.108', disabledAgy), true);

  // Partial idleSessions patches omit undefined keys so older hosts never reject unknown fields.
  assert.deepEqual(encodeHostSettingsPatch({ idleSessions: { compact: true } }), { idleSessions: { compact: true } });
  assert.deepEqual(
    encodeHostSettingsPatch({ idleSessions: { compactMinPercent: 70, compactLeadMinutes: 5, compactShortCache: false } }),
    { idleSessions: { compactMinPercent: 70, compactLeadMinutes: 5, compactShortCache: false } },
  );
  assert.deepEqual(
    encodeHostSettingsPatch({ agents: { antigravity: { autoCompactThreshold: false } } }),
    { agents: { antigravity: { autoCompactThreshold: false } } },
  );
  assert.deepEqual(
    encodeHostSettingsPatch({ agents: { antigravity: { autoCompactThreshold: 80 } } }),
    { agents: { antigravity: { autoCompactThreshold: 80 } } },
  );
  assert.deepEqual(
    encodeHostSettingsPatch({ agents: { antigravity: { autoCompactThreshold: null } } }),
    { agents: { antigravity: { autoCompactThreshold: null } } },
  );
  assert.deepEqual(
    encodeHostSettingsPatch({ agents: { antigravity: { enabled: true } } }),
    { agents: { antigravity: { enabled: true } } },
  );
});

test('LiveSessions parses compaction entry status & trigger and SessionStrings formats bilingual labels', () => {
  const wire = new LiveSessions('h1', 'Mac');
  const [, openReq] = wire.openSession('s1');
  const opened = wire.receive({
    type: 'response',
    id: openReq.id,
    result: {
      session: { id: 's1', agentId: 'antigravity', status: 'ready', projectPath: '/repo' },
      seq: 4,
      entries: [
        { id: 'c1', kind: 'compaction', at: 1000, status: 'in_progress', summary: '', trigger: 'threshold' },
        { id: 'c2', kind: 'compaction', at: 2000, status: 'completed', summary: 'Kept key state', trigger: 'idle' },
        { id: 'c3', kind: 'compaction', at: 3000, status: 'completed', summary: '', trigger: 'user' },
        { id: 'c4', kind: 'compaction', at: 4000, status: 'failed', summary: '' },
      ],
    },
  });
  const [c1, c2, c3, c4] = opened.thread.entries;
  assert.deepEqual(c1.compaction, { status: 'in_progress', trigger: 'threshold' });
  assert.equal(c1.streaming, true);
  assert.deepEqual(c2.compaction, { status: 'completed', trigger: 'idle' });
  assert.equal(c2.streaming, false);
  assert.equal(c2.text, 'Kept key state');
  assert.deepEqual(c3.compaction, { status: 'completed', trigger: 'user' });
  assert.deepEqual(c4.compaction, { status: 'failed' });

  // Live entry.update transitions compaction status while preserving trigger.
  const patched = wire.receive({
    type: 'event',
    event: {
      type: 'session.patches',
      batch: {
        sessionId: 's1',
        seq: 5,
        patches: [
          { op: 'entry.update', id: 'c1', changes: { status: 'completed', summary: 'Done' } },
        ],
      },
    },
  });
  const updated = patched.thread.entries.find((e) => e.id === 'c1');
  assert.deepEqual(updated.compaction, { status: 'completed', trigger: 'threshold' });
  assert.equal(updated.streaming, false);
  assert.equal(updated.text, 'Done');

  // Verify bilingual compactionLabel copy in SessionStrings.ets across triggers and statuses.
  const stringsSource = stripTypeScriptTypes(
    readFileSync(new URL('../main/ets/theme/SessionStrings.ets', import.meta.url), 'utf8'),
  ).replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
  const compactionLabel = new Function(...Object.keys(kit), `${stringsSource}\nreturn compactionLabel;`)(...Object.values(kit));

  assert.equal(compactionLabel('in_progress', 'idle', 'en'), 'Compacting context automatically while idle…');
  assert.equal(compactionLabel('completed', 'idle', 'zh-CN'), '空闲时已自动压缩上下文');
  assert.equal(compactionLabel('failed', 'idle', 'en'), "Couldn't compact the context automatically while idle");
  assert.equal(compactionLabel('cancelled', 'idle', 'zh-CN'), '已取消空闲时的自动压缩');
  assert.equal(compactionLabel('in_progress', 'threshold', 'en'), 'Context reached threshold, compacting automatically…');
  assert.equal(compactionLabel('completed', 'threshold', 'zh-CN'), '上下文已达阈值，已自动压缩');
  assert.equal(compactionLabel('failed', 'threshold', 'en'), "Couldn't compact the context automatically at threshold");
  assert.equal(compactionLabel('cancelled', 'threshold', 'zh-CN'), '已取消达阈值自动压缩');
  assert.equal(compactionLabel('completed', 'user', 'en'), 'Context compacted at your request');
  assert.equal(compactionLabel('completed', 'user', 'zh-CN'), '已按你的要求压缩上下文');
  assert.equal(compactionLabel('completed', undefined, 'en'), 'Context compacted');
  assert.equal(compactionLabel('completed', 'unknown_future', 'zh-CN'), '上下文已压缩');
  assert.equal(compactionLabel('failed', undefined, 'en'), "Couldn't compact the context");
  assert.equal(compactionLabel('cancelled', undefined, 'zh-CN'), '已取消压缩');
});

test('SessionUsage and LiveSessions apply autoCompactWindow as the effective context cap', () => {
  assert.equal(kit.effectiveContextSize({ used: 467_000, size: 1_000_000, autoCompactWindow: 500_000 }), 500_000);
  assert.equal(kit.effectiveContextSize({ used: 467_000, size: 1_000_000 }), 1_000_000);
  assert.equal(kit.effectiveContextSize({ used: 100_000, size: 200_000, autoCompactWindow: 500_000 }), 200_000);
  assert.equal(kit.effectiveContextSize(undefined), 0);

  const wire = new LiveSessions('h1', 'Mac');
  const [, openReq] = wire.openSession('s-compact');
  const opened = wire.receive({
    type: 'response',
    id: openReq.id,
    result: {
      session: {
        id: 's-compact',
        agentId: 'claude-code',
        status: 'ready',
        projectPath: '/repo',
        usage: { used: 467_000, size: 1_000_000, autoCompactWindow: 500_000 },
      },
      seq: 1,
      entries: [],
    },
  });
  assert.equal(opened.thread.usage.size, 1_000_000);
  assert.equal(opened.thread.usage.autoCompactWindow, 500_000);
  assert.equal(Math.round(opened.thread.contextPercent), 93);

  const summaryRes = wire.receive({
    type: 'event',
    event: {
      type: 'session.summary',
      summary: {
        id: 's-compact',
        agentId: 'claude-code',
        status: 'ready',
        updatedAt: 2000,
        usage: { used: 467_000, size: 1_000_000, autoCompactWindow: 500_000 },
      },
    },
  });
  assert.equal(Math.round(summaryRes.sessions[0].contextPercent), 93);
});
