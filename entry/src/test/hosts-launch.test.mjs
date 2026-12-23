import assert from 'node:assert/strict';
import test from 'node:test';

import { encodeBase64Url, utf8Encode } from '../../../kettu_kit/src/main/ets/index.ts';
import { launchPage, readPairedHosts, removeDamagedRecords } from '../main/ets/state/HostsLaunch.ts';

test('the welcome waits for a read that found no computer', () => {
  assert.equal(launchPage(false, false, 'reading'), 'reading');
  assert.equal(launchPage(true, false, 'reading'), 'reading');
  assert.equal(launchPage(false, false, 'failed'), 'failed');
  assert.equal(launchPage(true, false, 'failed'), 'failed');
  assert.equal(launchPage(false, false, 'ready'), 'welcome');
  assert.equal(launchPage(true, false, 'ready'), 'main');
  for (const read of ['reading', 'failed', 'ready']) assert.equal(launchPage(false, true, read), 'main');
});

test('a damaged record costs its own computer only', () => {
  const key = encodeBase64Url(new Uint8Array(32));
  const good = utf8Encode(JSON.stringify({ id: key, hostKey: key, name: 'Mac', addresses: [] }));
  const bad = utf8Encode('{"id":"x"');
  assert.deepEqual(readPairedHosts([]), { hosts: [], damaged: 0 });
  const read = readPairedHosts([bad, good]);
  assert.deepEqual(read.hosts.map((host) => host.name), ['Mac']);
  assert.equal(read.damaged, 1);
  assert.deepEqual(readPairedHosts([bad, utf8Encode('{}')]), { hosts: [], damaged: 2 });
});

test('only the records that cannot be read are removed, and one that fails does not keep the others', async () => {
  const key = encodeBase64Url(new Uint8Array(32));
  const good = utf8Encode(JSON.stringify({ id: key, hostKey: key, name: 'Mac', addresses: [] }));
  const records = [['a', utf8Encode('{')], ['good', good], ['b', undefined], ['c', utf8Encode('{}')]]
    .map(([alias, data]) => ({ alias: utf8Encode(alias), data }));
  const removed = [];
  const remove = async alias => {
    const name = new TextDecoder().decode(alias);
    if (name === 'b') throw new Error('locked');
    removed.push(name);
  };
  await assert.rejects(removeDamagedRecords(records, remove), /locked/);
  assert.deepEqual(removed, ['a', 'c']);
  removed.length = 0;
  await removeDamagedRecords([records[1]], remove);
  assert.deepEqual(removed, []);
});
