import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

import {
  NO_BOT_ROOT, botRootAfterChat, botRootAfterDelete, botRootAfterPage, hasBotRoot,
} from '../main/ets/state/BotRoot.ts';

test('a Bot opened and left on a phone leaves nothing to show once the screen is unfolded', () => {
  let root = botRootAfterPage(false, 'h', 'ops');
  assert.equal(hasBotRoot(root), false);
  root = botRootAfterChat(root, false, 'h', 'ops');
  assert.equal(hasBotRoot(root), false);
});

test('a Bot page opened beside the list stays under its own chat and no other', () => {
  const root = botRootAfterPage(true, 'h', 'ops');
  assert.deepEqual(root, { hostId: 'h', botId: 'ops' });
  assert.equal(botRootAfterChat(root, true, 'h', 'ops'), root);
  assert.equal(botRootAfterChat(root, true, 'h', 'docs'), NO_BOT_ROOT);
  assert.equal(botRootAfterChat(root, true, 'other', 'ops'), NO_BOT_ROOT);
  assert.equal(botRootAfterChat(NO_BOT_ROOT, true, 'h', 'ops'), NO_BOT_ROOT);
});

test('deleting a Bot takes only its own page away', () => {
  const root = botRootAfterPage(true, 'h', 'ops');
  assert.equal(botRootAfterDelete(root, 'h', 'ops'), NO_BOT_ROOT);
  assert.equal(botRootAfterDelete(root, 'h', 'docs'), root);
});

// Closing a page must never choose the root: that is how a Bot left on the phone came back.
test('the app sets the root only through these rules', () => {
  const index = readFileSync(new URL('../main/ets/pages/Index.ets', import.meta.url), 'utf8');
  const set = index.match(/this\.botRoot = [^;]+;/g) ?? [];
  assert.ok(set.length > 0);
  for (const line of set) assert.match(line, /= (?:botRootAfter\w+\(|NO_BOT_ROOT;)/);
  const pop = index.match(/private popRoute\(\)[\s\S]*?\n  \}\n/);
  assert.ok(pop !== null);
  assert.doesNotMatch(pop[0], /this\.botRoot = botRootAfter/);
});
