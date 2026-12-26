import assert from 'node:assert/strict';
import test from 'node:test';
import { decodeBase64Url } from '../main/ets/crypto/BaseEncoding.ts';
import { isDocumentFilePath } from '../main/ets/model/RemoteFilesSyncModels.ts';
import { findStreamPlaceholders, HostDownloads } from '../main/ets/protocol/HostDownloads.ts';
import { parseMediaFileMeta } from '../../../entry/src/main/ets/state/MediaProtocol.ts';
import {
  encodeHostSettingsPatch,
  parseHostDetails,
  parseHostSettings,
} from '../../../entry/src/main/ets/state/HostAdminProtocol.ts';
import {
  parseDiscoveredPorts,
  parseFileArchiveResult,
  parseHostConfigSyncState,
  parseHostFsListDir,
  parseHostFsRoots,
  parseHostFsWrite,
  parseHostInboxStatus,
  parseRawFileRead,
  parseUserForwardsStatus,
} from '../../../entry/src/main/ets/state/RemoteFilesSyncProtocol.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';

test('HostDownloads reassembles unknown-length $stream responses for live file.archive ZIPs', async () => {
  const delivered = [];
  const cancelled = [];
  const downloads = new HostDownloads(
    (raw) => delivered.push(JSON.parse(raw)),
    (stream) => cancelled.push(stream),
  );

  const result = { filename: 'docs.zip', bytes: { $stream: 4 } };
  const placeholders = findStreamPlaceholders(result);
  assert.equal(placeholders.length, 1);
  assert.equal(placeholders[0].stream, 4);
  assert.equal(placeholders[0].size, undefined);

  downloads.beginPlaceholders(9, result, placeholders);
  downloads.append(4, new Uint8Array([0x50, 0x4b]));
  downloads.append(4, new Uint8Array([0x03, 0x04, 0x00]));
  await downloads.end(4, true);

  assert.equal(cancelled.length, 0);
  assert.equal(delivered.length, 1);
  assert.equal(delivered[0].type, 'response');
  assert.equal(delivered[0].id, 9);
  const parsed = parseFileArchiveResult(delivered[0].result);
  assert.ok(parsed);
  assert.equal(parsed.filename, 'docs.zip');
  assert.deepEqual(Array.from(decodeBase64Url(parsed.bytesBase64)), [0x50, 0x4b, 0x03, 0x04, 0x00]);
});

test('MediaProtocol recognizes document kind and isDocumentFilePath matches PDF/Office', () => {
  const meta = parseMediaFileMeta({
    name: 'proposal.pdf',
    kind: 'document',
    mimeType: 'application/pdf',
    size: 4096,
  });
  assert.equal(meta?.kind, 'document');
  assert.equal(isDocumentFilePath('reports/proposal.pdf'), true);
  assert.equal(isDocumentFilePath('slides.pptx'), true);
  assert.equal(isDocumentFilePath('index.ts'), false);
});

test('HostAdminProtocol & RemoteFilesSyncProtocol parse and encode unlocked remote data & sync payloads', () => {
  const details = parseHostDetails({
    name: 'Studio Mac',
    system: 'darwin',
    arch: 'arm64',
    version: '0.1.60',
    kind: 'desktop',
    deviceId: 'dev-1',
    remoteDataControl: true,
    configSync: true,
  });
  assert.equal(details?.remoteDataControl, true);
  assert.equal(details?.configSync, true);

  const settings = parseHostSettings({
    remote: {
      enabled: true,
      relay: true,
      allowUserForwards: true,
      allowLanForwards: false,
      inbox: { dir: '/tmp/inbox', requireConfirm: false },
    },
  });
  assert.equal(settings?.remote.allowUserForwards, true);
  assert.equal(settings?.remote.allowLanForwards, false);
  assert.equal(settings?.remote.inbox?.dir, '/tmp/inbox');

  const patch = encodeHostSettingsPatch({
    remote: { allowUserForwards: true, allowLanForwards: true, inboxRequireConfirm: true },
  });
  assert.deepEqual(patch, {
    remote: {
      allowUserForwards: true,
      allowLanForwards: true,
      inbox: { requireConfirm: true },
    },
  });

  const sync = parseHostConfigSyncState({
    status: 'idle',
    enabled: true,
    hasKey: true,
    backend: 'own-relay',
    domains: ['settings', 'memory', 'secrets'],
    usedBytes: 4096,
    quotaBytes: 1073741824,
    autoTrustPairedKeyHandoff: true,
    requireExecutableGate: false,
  });
  assert.equal(sync.enabled, true);
  assert.equal(sync.backend, 'own-relay');
  assert.equal(sync.autoTrustPairedKeyHandoff, true);
  assert.equal(sync.requireExecutableGate, false);

  const rawRead = parseRawFileRead({ kind: 'granted', name: 'a.bin', size: 3, mimeType: 'application/octet-stream', offset: 0, length: 3, bytes: 'AQID', mtimeMs: 1700000000000 });
  assert.equal(rawRead?.name, 'a.bin');
  assert.equal(parseRawFileRead({ kind: 'not_found' }), undefined);
  assert.equal(parseFileArchiveResult({ kind: 'granted', archiveName: 'bundle.zip', entryCount: 2, bytes: 'UEs=' })?.filename, 'bundle.zip');
  assert.equal(parseFileArchiveResult({ kind: 'forbidden' }), undefined);
  const fsRoots = parseHostFsRoots({ home: 'C:\\Users\\a', sep: '\\', roots: [{ label: 'Home', path: 'C:\\Users\\a', kind: 'home' }] });
  assert.equal(fsRoots.roots.length, 1);
  assert.equal(fsRoots.separator, '\\');
  assert.equal(parseHostFsListDir({ path: '/Users/a', parent: '/Users', entries: [{ name: 'doc.pdf', path: '/Users/a/doc.pdf', kind: 'file', size: 12, mtimeMs: 1, hidden: false }], truncated: false }).entries.length, 1);
  const fsWrite = parseHostFsWrite({ version: 'v2', size: 42 });
  assert.equal(fsWrite?.version, 'v2');
  assert.equal(fsWrite?.size, 42);

  // Desktop wire shapes from user-forwards.ts and inbox.ts.
  const forwards = parseUserForwardsStatus({
    enabled: true,
    activeTunnels: [
      {
        id: 'tun-1',
        deviceId: 'dev-1',
        deviceName: 'Phone',
        host: '127.0.0.1',
        port: 5173,
        via: 'direct',
        relayLabel: null,
        openedAt: 1700000000000,
      },
      {
        id: 'tun-2',
        deviceId: 'dev-2',
        deviceName: 'Tablet',
        host: '::1',
        port: 8080,
        via: 'relay',
        relayLabel: 'Tokyo',
        openedAt: 1700000005000,
      },
    ],
  });
  assert.equal(forwards.enabled, true);
  assert.equal(forwards.activeTunnels.length, 2);
  assert.deepEqual(forwards.activeTunnels[0], {
    id: 'tun-1',
    deviceId: 'dev-1',
    deviceName: 'Phone',
    host: '127.0.0.1',
    port: 5173,
    via: 'direct',
    relayLabel: null,
    openedAt: 1700000000000,
  });
  assert.equal(forwards.activeTunnels[1].via, 'relay');
  assert.equal(forwards.activeTunnels[1].relayLabel, 'Tokyo');

  assert.equal(parseUserForwardsStatus({ enabled: false, activeTunnels: [] }).enabled, false);
  // Missing fields on older hosts must not throw or guess enabled=true.
  const emptyForwards = parseUserForwardsStatus({});
  assert.equal(emptyForwards.enabled, false);
  assert.deepEqual(emptyForwards.activeTunnels, []);
  const minimalTunnel = parseUserForwardsStatus({
    enabled: true,
    activeTunnels: [{ id: 'tun-min', host: '::1', port: 9000 }],
  });
  assert.equal(minimalTunnel.activeTunnels.length, 1);
  assert.equal(minimalTunnel.activeTunnels[0].id, 'tun-min');
  assert.equal(minimalTunnel.activeTunnels[0].via, undefined);

  const ports = parseDiscoveredPorts([
    { host: '127.0.0.1', port: 3000, process: 'node' },
    { host: '::1', port: 8080 },
  ]);
  assert.equal(ports.length, 2);
  assert.equal(ports[0].host, '127.0.0.1');
  assert.equal(ports[0].port, 3000);
  assert.equal(ports[0].process, 'node');
  assert.equal(ports[1].process, undefined);

  const inbox = parseHostInboxStatus({
    resolvedDir: '/Users/demo/Downloads/Kettu',
    defaultDir: '/Users/demo/Downloads/Kettu',
    isCustomDir: false,
    freeBytes: 412000000000,
    requireConfirm: true,
    canAsk: false,
    minFreeBytes: 1000000000,
    activeTransfers: 1,
    recent: [
      {
        transferId: 'tx-1',
        filename: 'report.pdf',
        savedPath: '/Users/demo/Downloads/Kettu/report.pdf',
        sizeBytes: 2048,
        deviceId: 'dev-1',
        deviceName: 'Phone',
        receivedAt: 1700000100000,
        sha256Verified: true,
      },
    ],
  });
  assert.equal(inbox.resolvedDir, '/Users/demo/Downloads/Kettu');
  assert.equal(inbox.defaultDir, '/Users/demo/Downloads/Kettu');
  assert.equal(inbox.isCustomDir, false);
  assert.equal(inbox.freeBytes, 412000000000);
  assert.equal(inbox.requireConfirm, true);
  assert.equal(inbox.canAsk, false);
  assert.equal(inbox.minFreeBytes, 1000000000);
  assert.equal(inbox.activeTransfers, 1);
  assert.deepEqual(inbox.recent, [
    {
      transferId: 'tx-1',
      filename: 'report.pdf',
      savedPath: '/Users/demo/Downloads/Kettu/report.pdf',
      sizeBytes: 2048,
      deviceId: 'dev-1',
      deviceName: 'Phone',
      receivedAt: 1700000100000,
      sha256Verified: true,
    },
  ]);

  const minimalInbox = parseHostInboxStatus({ resolvedDir: '/inbox', freeBytes: null });
  assert.equal(minimalInbox.resolvedDir, '/inbox');
  assert.equal(minimalInbox.freeBytes, null);
  assert.equal(minimalInbox.canAsk, undefined);
  assert.equal(minimalInbox.requireConfirm, false);
  assert.deepEqual(minimalInbox.recent, []);

  // Also check desktop onlinePeers (`hostId`) and backend `disabled` flags in sync state.
  const syncWithPeers = parseHostConfigSyncState({
    status: 'idle',
    enabled: true,
    keyInitialized: true,
    backendId: 'kettu-cloud',
    availableBackends: [
      { id: 'kettu-cloud', name: 'Kettu Cloud', kind: 'official', disabled: true, description: 'Requires plan' },
      { id: 'own', name: 'Own Relay', kind: 'own-relay' },
    ],
    onlinePeers: [{ hostId: 'host-2', name: 'Studio', platform: 'darwin' }],
  });
  assert.equal(syncWithPeers.backends[0].available, false);
  assert.equal(syncWithPeers.backends[0].detail, 'Requires plan');
  assert.equal(syncWithPeers.backends[1].available, true);
  assert.deepEqual(syncWithPeers.onlinePeers, [{ deviceId: 'host-2', name: 'Studio', platform: 'darwin' }]);
});

test('LiveSessions builds exact wire requests for file.read, file.archive, fs.*, forwards.*, and inbox.status', () => {
  const live = new LiveSessions();
  assert.equal(live.readRawFile('a.pdf', '/proj').method, 'file.read');
  assert.equal(live.archiveFiles(['docs'], '/proj', 'docs.zip').method, 'file.archive');
  assert.equal(live.fsRoots().method, 'fs.roots');
  assert.equal(live.fsListDir('/Users/a', true).method, 'fs.listDir');
  assert.equal(live.forwardsStatus().method, 'forwards.status');
  assert.equal(live.inboxStatus().method, 'inbox.status');
});

test('Requests about plugins, agents and the shell use the names the computer reads', () => {
  const live = new LiveSessions();
  const sent = (request) => [request.method, request.params];
  assert.deepEqual(sent(live.setPluginEnabled('p1', false)), ['plugins.setEnabled', { pluginId: 'p1', enabled: false }]);
  assert.deepEqual(sent(live.setPluginSetting('p1', 'k', 'v')), ['plugins.setSetting', { pluginId: 'p1', key: 'k', value: 'v' }]);
  assert.deepEqual(sent(live.setPluginSecret('p1', 'k', null)), ['plugins.setSecret', { pluginId: 'p1', key: 'k', value: null }]);
  assert.deepEqual(sent(live.applyPluginUpdate('p1')), ['plugins.applyUpdate', { pluginId: 'p1' }]);
  assert.deepEqual(sent(live.declinePluginUpdate('p1')), ['plugins.declineUpdate', { pluginId: 'p1' }]);
  assert.deepEqual(sent(live.rollBackPlugin('p1')), ['plugins.rollBack', { pluginId: 'p1' }]);
  assert.deepEqual(sent(live.uninstallPlugin('p1')), ['plugins.uninstall', { pluginId: 'p1' }]);
  assert.deepEqual(sent(live.setShellPath('/bin/zsh')), ['settings.setShellPath', { path: '/bin/zsh' }]);
  assert.deepEqual(sent(live.removeCustomAgent('a1')), ['settings.removeAgent', { agentId: 'a1', trash: false }]);
  assert.deepEqual(sent(live.installAgentMethod('a1', 'npm')), ['agents.install', { agentId: 'a1', method: 'npm' }]);
  assert.deepEqual(live.pinWorkflowStep('w1', 's1', { agentId: 'a1' }).params, {
    workflowId: 'w1', stepId: 's1', pick: { agentId: 'a1', model: null, effort: null },
  });
  assert.deepEqual(sent(live.setAgentApiKey('a1', 'k')), ['agents.setApiKey', { agentId: 'a1', key: 'k' }]);
  // A key for one of the agent's providers must not become the key of the agent itself.
  assert.deepEqual(sent(live.setAgentApiKey('a1', 'k', 'openrouter')), [
    'agents.providerAction', { agentId: 'a1', providerId: 'openrouter', action: 'set-key', key: 'k' },
  ]);
});
