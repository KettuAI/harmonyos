import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..', '..');

test('#337-4 & #343-1: friendlyErrorWords maps raw link/host tokens to localized EN/ZH sentences', async () => {
  const mod = await import('../main/ets/state/ErrorWords.ts');
  const { friendlyErrorWords } = mod;

  const rawTokens = [
    'offline',
    'Host is offline',
    'host_offline',
    'unreachable',
    'host_restarted',
    'timeout',
    'Request timed out',
    'unavailable',
    'invalid_message',
    'unknown_method',
    'method_not_found',
    'unauthorized',
    'cancelled',
  ];

  for (const token of rawTokens) {
    const en = friendlyErrorWords(new Error(token), 'en');
    const zh = friendlyErrorWords(new Error(token), 'zh-CN');
    assert.ok(en.length > 20, `EN sentence too short for ${token}: ${en}`);
    assert.ok(zh.length > 8, `ZH sentence too short for ${token}: ${zh}`);
    assert.notEqual(en.toLowerCase(), token.toLowerCase(), `EN returned raw token ${token}`);
    assert.ok(!en.includes('_'), `EN contains raw underscore token for ${token}: ${en}`);
    assert.ok(!zh.includes('_'), `ZH contains raw underscore token for ${token}: ${zh}`);
    assert.ok(/[\u4e00-\u9fff]/.test(zh), `ZH not localized for ${token}: ${zh}`);
  }

  // Code property takes precedence when message is empty or generic.
  const coded = Object.assign(new Error('timeout'), { code: 'timeout' });
  assert.match(friendlyErrorWords(coded, 'en'), /try again/i);
  assert.match(friendlyErrorWords(coded, 'zh-CN'), /重试/);

  // Offline specifically states the computer is not connected.
  assert.match(friendlyErrorWords('offline', 'en'), /not connected/i);
  assert.match(friendlyErrorWords('Host is offline', 'zh-CN'), /未连接/);

  // Non-retryable permission / version errors say retrying will not help.
  assert.match(friendlyErrorWords('unknown_method', 'en'), /update|won.t help/i);
  assert.match(friendlyErrorWords('unknown_method', 'zh-CN'), /更新|重试无效/);

  // Human-readable server errors pass through untouched.
  assert.equal(friendlyErrorWords(new Error('Folder does not exist'), 'en'), 'Folder does not exist');
  assert.equal(friendlyErrorWords('目录不存在', 'zh-CN'), '目录不存在');

  // Empty error uses fallback or default sentence.
  assert.equal(friendlyErrorWords('', 'en', 'Custom fallback.'), 'Custom fallback.');
  assert.match(friendlyErrorWords('', 'zh-CN'), /重试/);
});

test('#343-7: formatCount chooses singular and plural templates cleanly', async () => {
  const mod = await import('../main/ets/state/CountWords.ts');
  const { formatCount } = mod;

  assert.equal(formatCount(1, '{n} needs you', '{n} need you'), '1 needs you');
  assert.equal(formatCount(7, '{n} needs you', '{n} need you'), '7 need you');
  assert.equal(formatCount(0, '{n} needs you', '{n} need you'), '0 need you');

  assert.equal(
    formatCount(
      1,
      '1 item changed on two computers at once. Resolve it on the computer.',
      '{n} items changed on two computers at once. Resolve them on the computer.',
    ),
    '1 item changed on two computers at once. Resolve it on the computer.',
  );
  assert.equal(
    formatCount(
      3,
      '1 item changed on two computers at once. Resolve it on the computer.',
      '{n} items changed on two computers at once. Resolve them on the computer.',
    ),
    '3 items changed on two computers at once. Resolve them on the computer.',
  );

  assert.equal(formatCount(1, '{count} needs you', '{count} need you'), '1 needs you');
  assert.equal(formatCount(4, '{count} needs you', '{count} need you'), '4 need you');
  assert.equal(formatCount(1, '%d needs you', '%d need you'), '1 needs you');
  assert.equal(formatCount(7, '%d needs you', '%d need you'), '7 need you');
});

test('#343-7: theme string files have no awkward (s) templates', () => {
  for (const rel of [
    'entry/src/main/ets/theme/ProvidersThemesStrings.ets',
    'entry/src/main/ets/theme/RequestStrings.ets',
  ]) {
    const src = fs.readFileSync(path.join(root, rel), 'utf8');
    assert.ok(!src.includes('(s)'), `${rel} still contains "(s)"`);
  }
});
