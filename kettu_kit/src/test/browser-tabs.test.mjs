import test from 'node:test';
import assert from 'node:assert/strict';
import {
  browserTabDisplayName, browserTabMatches, browserTabMentionToken, browserTabShortId,
  browserTabSubtitle, composerControls, extractComposerLinkChips, filterSlashCommands,
  formatBrowserTabAddress, mentionQueryAt, parseSessionBrowserTabs,
  queueCardPlacement, queuedPromptSnippet, replaceMentionQuery, resolveHardwareReturnKey,
} from '../main/ets/index.ts';

test('SessionBrowserTabs parses wire payloads, formats addresses, and builds @page:<shortId> tokens', () => {
  const tabs = parseSessionBrowserTabs([
    { id: 'win1:tab_9abC1234xyz', url: 'https://localhost:5173/app/', title: 'Dev App', active: true, by: 'user', allowed: true },
    { id: 't2', url: 'https://example.com:443/', title: '', active: false, by: 'agent', allowed: true },
    { id: '', url: 'https://invalid.test' },
  ]);
  assert.equal(tabs.length, 2);
  assert.equal(browserTabShortId(tabs[0].id), 'tab9abC1');
  assert.equal(browserTabMentionToken(tabs[0]), '@page:tab9abC1');
  assert.equal(browserTabDisplayName(tabs[0]), 'Dev App');
  assert.equal(browserTabSubtitle(tabs[0]), 'localhost:5173/app/');
  assert.equal(formatBrowserTabAddress('https://example.com:443/'), 'example.com');
  assert.equal(browserTabMatches(tabs[0], 'localhost'), true);
  assert.equal(browserTabMatches(tabs[0], 'unrelated'), false);
});

test('ComposerMentions handles @ queries, full-width ＠, GitHub PR/Issue chips, and / slash filtering', () => {
  const m = mentionQueryAt('Check @src/ind', 14);
  assert.deepEqual(m, { start: 6, query: 'src/ind' });
  assert.deepEqual(replaceMentionQuery('Check @src/ind now', m, 'src/index.ts'), {
    text: 'Check @src/index.ts now',
    caret: 20,
  });
  assert.deepEqual(mentionQueryAt('＠page', 5), { start: 0, query: 'page' });

  const chips = extractComposerLinkChips('See https://github.com/KettuAI/harmonyos/pull/57 and https://github.com/KettuAI/Kettu/issues/123.');
  assert.deepEqual(chips.map((c) => [c.kind, c.label]), [
    ['pr', 'harmonyos#57'],
    ['issue', 'Kettu#123'],
  ]);

  const cmds = filterSlashCommands('/co', [
    { name: 'review' },
    { name: 'compact' },
    { name: 'reconfigure' },
  ]);
  assert.deepEqual(cmds.map((c) => c.name), ['compact', 'reconfigure']);
});

test('ComposerPreferences and ComposerQueueState handle steer mode, hardware Return, and periscope stack placement', () => {
  const steerCtrl = composerControls('running', false, true, true, true, [], false, false, 'steer', true, false);
  assert.equal(steerCtrl.action, 'steer');
  assert.equal(steerCtrl.separateStop, true);

  const fallbackQueue = composerControls('running', false, true, true, true, [], false, false, 'steer', false, false);
  assert.equal(fallbackQueue.action, 'queue');

  assert.equal(resolveHardwareReturnKey(true, true, false, false, false, false, false), 'submit');
  assert.equal(resolveHardwareReturnKey(true, true, false, true, false, false, false), 'insertNewline');
  assert.equal(resolveHardwareReturnKey(false, true, false, false, false, true, false), 'submit');
  assert.equal(resolveHardwareReturnKey(false, true, false, false, false, false, false), 'passthrough');

  assert.equal(queuedPromptSnippet({ id: '1', text: 'Line 1\nLine 2' }).text, 'Line 1 Line 2');
  const folded0 = queueCardPlacement(0, 3, false, 0, 4);
  const folded1 = queueCardPlacement(1, 3, false, 0, 4);
  assert.equal(folded0.isInteractive, true);
  assert.equal(folded1.isInteractive, false);
  assert.equal(folded1.isVisible, true);
  assert.ok(folded1.offsetY < folded0.offsetY);
});
