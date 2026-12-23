import assert from 'node:assert/strict';
import test from 'node:test';

import { encodeBase64Url, utf8Encode } from '../../../kettu_kit/src/main/ets/index.ts';
import { launchPage, readPairedHosts } from '../main/ets/state/HostsLaunch.ts';

test('the welcome waits for a read that found no computer', () => {
  assert.equal(launchPage(false, false, 'reading'), 'reading');
  assert.equal(launchPage(true, false, 'reading'), 'reading');
  assert.equal(launchPage(false, false, 'failed'), 'failed');
  assert.equal(launchPage(true, false, 'failed'), 'failed');
  assert.equal(launchPage(false, false, 'ready'), 'welcome');
  assert.equal(launchPage(true, false, 'ready'), 'main');
  for (const read of ['reading', 'failed', 'ready']) assert.equal(launchPage(false, true, read), 'main');
});

test('a damaged record costs its own computer only, and all of them damaged is a failed read', () => {
  const key = encodeBase64Url(new Uint8Array(32));
  const good = utf8Encode(JSON.stringify({ id: key, hostKey: key, name: 'Mac', addresses: [] }));
  const bad = utf8Encode('{"id":"x"');
  assert.deepEqual(readPairedHosts([]), { hosts: [], damaged: 0 });
  const read = readPairedHosts([bad, good]);
  assert.deepEqual(read.hosts.map((host) => host.name), ['Mac']);
  assert.equal(read.damaged, 1);
  assert.throws(() => readPairedHosts([bad, utf8Encode('{}')]));
});
