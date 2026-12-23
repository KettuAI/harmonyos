import assert from 'node:assert/strict';
import test from 'node:test';

import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';
import {
  archivedFilterAll, filterArchivedSessions, homeBotLine, namedSessions, ownSessionTitle, setUntitledSessionName,
} from '../main/ets/index.ts';

const mapped = (raw) => new LiveSessions('h', 'Mac').mapSummary({
  id: 's', agentId: 'claude-code', projectPath: '/work/app', status: 'ready', origin: 'user', ...raw,
});

test('a session without a title goes by the app word, never by its project or its agent', (t) => {
  t.after(() => setUntitledSessionName('New session'));
  setUntitledSessionName('新建会话');
  for (const raw of [{}, { title: null }, { title: '  ' }, { projectPath: '', scratch: true }]) {
    assert.equal(mapped(raw).title, '新建会话');
    assert.equal(ownSessionTitle(mapped(raw)), '');
  }
  // One that is really called like its project keeps its title.
  assert.equal(mapped({ title: 'app' }).title, 'app');
  assert.equal(ownSessionTitle(mapped({ title: 'app' })), 'app');
  assert.equal(ownSessionTitle(undefined), '');
});

test('lists saved earlier, and a change of language, get the word of the moment', (t) => {
  t.after(() => setUntitledSessionName('New session'));
  const saved = { id: 'h/a', origin: 'user', title: 'app', projectName: 'app', agentId: 'codex' };
  const list = [saved, { ...saved, id: 'h/b', rawTitle: 'app' }, { ...saved, id: 'h/c', origin: 'subagent' }];
  const english = namedSessions(list);
  assert.deepEqual(english.map((s) => s.title), ['New session', 'app', 'app']);
  assert.equal(namedSessions(english), english);
  assert.equal(setUntitledSessionName('新建会话'), true);
  assert.equal(setUntitledSessionName('新建会话'), false);
  assert.deepEqual(namedSessions(english).map((s) => s.title), ['新建会话', 'app', 'app']);
});

test('the app word is no title to search archived sessions by, nor what a Bot is doing', () => {
  const untitled = mapped({ archivedAt: 1, origin: 'bot_main', bot: { botId: 'b' } });
  const find = (query) => filterArchivedSessions([untitled], archivedFilterAll(), undefined, query,
    () => 'app', () => 'Claude').length;
  assert.equal(find('new session'), 0);
  assert.equal(find('app'), 1);
  const bot = { id: 'b', hostId: 'h', mainSessionId: 's', description: 'Watches CI', needsYouCount: 0, activeCount: 1 };
  assert.equal(homeBotLine(bot, [], [{ ...untitled, id: 'h/s' }]).text, 'Watches CI');
});
