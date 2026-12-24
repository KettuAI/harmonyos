import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const text = readFileSync(new URL('../main/ets/pages/SessionDetailPage.ets', import.meta.url), 'utf8');
const ScrollState = { Idle: 0, Scroll: 1, Fling: 2 };

/** The text from `start` to the brace that closes the first one opened after it. */
function block(start) {
  const from = text.indexOf(start);
  assert.ok(from >= 0, `${start} is gone`);
  let depth = 0;
  for (let i = text.indexOf('{', from); i < text.length; i++) {
    if (text[i] === '{') depth++;
    if (text[i] === '}' && --depth === 0) return text.slice(from, i + 1);
  }
  throw new Error(`${start} does not end`);
}

/** The page's own methods, run as they are written there, over a list `height` tall in a window `view` tall. */
function conversation() {
  const names = ['cancelSearch', 'toBottom', 'followToEnd', 'didScroll', 'compactNow', 'handleSwitchAgentSend']
    .filter((name) => text.includes(`private ${name}(`) || text.includes(`private async ${name}(`));
  const methods = names.map((name) => block(text.includes(`private ${name}(`) ? `private ${name}(` : `private async ${name}(`));
  const onSend = /onSend: ([\s\S]*?),\n\s*onSwitchAgentSend/.exec(text)[1];
  const page = new Function('ScrollState', 'Edge',
    `${stripTypeScriptTypes(`class Page { ${methods.join('\n')}\n composerSend() { return ${onSend}; } }`)}\nreturn new Page();`,
  )(ScrollState, { Bottom: 'bottom' });
  const list = { height: 2000, view: 400, y: 1600 };
  const end = () => list.height - list.view;
  Object.assign(page, {
    list, sessionId: 's1', searching: false, searchRowId: '', scrollGeneration: 0, scrollTimer: -1, searchTimer: -1,
    followReplies: true, hasNewBelow: false, switchingToAgentId: 'codex', switchSummarize: false, sent: [],
    chooseSwitchAgent() {},
    scroller: { isAtEnd: () => list.y >= end(), scrollEdge: () => { list.y = end(); } },
  });
  page.store = {
    sendMessage: async (_id, message) => { page.sent.push(message); return true; },
    switchSessionAgent: async (_id, _agent, message) => { page.sent.push(message); return true; },
  };
  page.scrollBy = (dy, state) => {
    const to = Math.max(0, Math.min(end(), list.y + dy));
    const moved = to - list.y;
    list.y = to;
    page.didScroll(moved, state);
  };
  page.resize = (view) => { list.view = view; page.scrollBy(0, ScrollState.Idle); };
  page.reply = async (more) => {
    list.height += more;
    if (more > 0 && page.followReplies) page.toBottom();
    await new Promise((done) => setTimeout(done, 30));
    return end() - list.y;
  };
  return page;
}

test('the keyboard closing does not stop following the reply', async () => {
  const page = conversation();
  page.resize(700);
  assert.equal(page.list.y, 1300);
  assert.equal(page.followReplies, true);
  assert.equal(await page.reply(500), 0);
});

test('the user scrolling up stops following, and coming back to the end starts it again', async () => {
  for (const state of [ScrollState.Scroll, ScrollState.Fling]) {
    const page = conversation();
    page.scrollBy(-300, state);
    assert.equal(page.followReplies, false);
    assert.equal(await page.reply(500), 800);
    page.scrollBy(100, state);
    assert.equal(page.followReplies, false);
    page.scrollBy(5000, state);
    assert.equal(page.followReplies, true);
    assert.equal(await page.reply(500), 0);
  }
});

test('a reply that grows while the user scrolls down does not stop following', async () => {
  const page = conversation();
  page.list.height += 200;
  page.toBottom();
  page.scrollBy(10, ScrollState.Fling);
  assert.equal(await page.reply(0), 0);
  assert.equal(await page.reply(500), 0);
});

test('sending goes to the end and follows the reply', async () => {
  const ways = [
    (page) => page.composerSend()('hello', 'send', []),
    (page) => page.handleSwitchAgentSend('hello', []),
    (page) => page.compactNow(),
  ];
  for (const send of ways) {
    const page = conversation();
    page.scrollBy(-900, ScrollState.Scroll);
    page.hasNewBelow = true;
    await send(page);
    assert.equal(page.sent.length, 1);
    assert.deepEqual([page.followReplies, page.hasNewBelow], [true, false]);
    page.resize(700);
    assert.equal(await page.reply(500), 0);
  }
});
