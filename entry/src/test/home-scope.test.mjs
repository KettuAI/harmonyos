import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

import { homeScopeFace } from '../main/ets/state/HomeScope.ts';

const mac = { id: 'mac', name: 'Mac', platform: 'darwin', connection: 'direct', signal: 'connected' };
const server = {
  id: 'srv', name: 'Server', platform: 'linux', connection: 'offline', signal: 'unreachable',
  connectionReason: 'update_host',
};

test('the switcher always has a face, also when the choice goes back to all computers', () => {
  assert.equal(homeScopeFace([mac, server], 'srv').name, 'Server');
  assert.equal(homeScopeFace([mac, server], 'srv').needsUpdate, true);
  for (const [hosts, picked] of [[[mac, server], null], [[mac, server], 'gone'], [[], null], [[], 'mac']]) {
    const face = homeScopeFace(hosts, picked);
    assert.deepEqual(face, { hostId: '', name: '', platform: '', signal: 'offline', needsUpdate: false });
  }
  assert.equal(homeScopeFace([mac], null).hostId, 'mac');
});

// The bar draws its chosen computer in a branch the framework may build once more after the choice is
// gone, so nothing there may read a computer that can be missing.
test('the top bar reads the switcher only through its face', () => {
  const source = readFileSync(new URL('../main/ets/components/TabTopBar.ets', import.meta.url), 'utf8');
  assert.match(source, /homeScopeFace\(/);
  assert.doesNotMatch(source, /(?:host|picked|scope)\w*(?:\(\))?!\./i);
});
