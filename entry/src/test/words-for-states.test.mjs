// What the computer sends to tell apart states and answers is shown in the app's own words.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';

function load(file, name) {
  const source = stripTypeScriptTypes(readFileSync(new URL(`../main/ets/${file}`, import.meta.url), 'utf8'))
    .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
  return new Function(...Object.keys(kit), `${source}\nreturn ${name};`)(...Object.values(kit));
}
const needsYouWords = load('theme/ProjectStrings.ets', 'needsYouWords');

test('a waiting session says what it waits for, never its raw state', () => {
  assert.equal(needsYouWords('awaiting_permission', 'en'), 'Waiting for your answer');
  assert.equal(needsYouWords('awaiting_permission', 'zh-CN'), '等待你的答复');
  assert.equal(needsYouWords('something_new', 'en'), 'Waiting for you');
  assert.equal(needsYouWords('something_new', 'zh-CN'), '等待你处理');
  const states = ['starting', 'auth_required', 'ready', 'running', 'awaiting_permission', 'failed', 'closed',
    'plan_approval', 'awaiting_question'];
  for (const state of states) {
    for (const lang of ['en', 'zh-CN']) {
      const words = needsYouWords(state, lang);
      assert.ok(words.length > 0 && !words.includes(state), `${state} in ${lang}: ${words}`);
    }
  }
  for (const file of ['components/HomeTreeRows', 'pages/HomeSessionsTab']) {
    const source = readFileSync(new URL(`../main/ets/${file}.ets`, import.meta.url), 'utf8');
    assert.doesNotMatch(source, /Text\([^()]*(\(\))?\.?[^()]*needsYouReason!?\)/, file);
  }
});
