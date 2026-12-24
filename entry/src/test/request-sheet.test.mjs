import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import {
  AnswerNotShown, DrawnItem, ReviewDesk, requestAnswerId, requestTakes, sendAnswer,
} from '../../../kettu_kit/src/main/ets/index.ts';

const text = readFileSync(new URL('../main/ets/components/RequestSheet.ets', import.meta.url), 'utf8');

/** The text from `at` to the brace that closes the first one opened after it. */
function block(at, start = '{') {
  let depth = 0;
  for (let i = text.indexOf(start, at); i < text.length; i++) {
    if (text[i] === '{') depth++;
    if (text[i] === '}' && --depth === 0) return text.slice(at, i + 1);
  }
  throw new Error('the block does not end');
}

const need = (session, request, more = {}) => ({
  id: `${session}::${request}`, title: session, sessionId: session, hostId: 'h', hostName: 'Studio', hostOnline: true,
  projectName: 'demo', askedAt: 1,
  request: { id: request, entryId: request, kind: 'permission', entry: { permission: { requestId: request, title: request } } },
  ...more,
});

/** The panel's own methods, run as they are written there, over a computer that notes what it gets. */
function sheet(waiting, initialItemId = '') {
  const names = ['aboutToAppear', 'refreshQueue', 'showDesk', 'revisionOf', 'checkFor', 'answerOnCard', 'canStep', 'step', 'handleAnswered'];
  const methods = names.map((name) => {
    const found = new RegExp(`\\n  (private )?(async )?${name}\\(`).exec(text);
    assert.ok(found, `${name} is gone`);
    return block(found.index);
  }).join('\n');
  const desk = /private desk: ReviewDesk<NeedItem> = (new ReviewDesk<NeedItem>\([\s\S]*?\n  \));/.exec(text)[1];
  const page = new Function('ReviewDesk', 'requestAnswerId', 'requestTakes', 'AnswerNotShown', 'overviewStrings',
    `${stripTypeScriptTypes(`class Sheet { desk = ${desk}; ${methods} }`)}\nreturn new Sheet();`,
  )(ReviewDesk, requestAnswerId, requestTakes, AnswerNotShown, () => ({ detailItemChanged: 'changed' }));
  const state = { waiting, sent: [], toasts: [], dismissed: 0 };
  Object.assign(page, {
    initialItemId, redraws: 0, view: { index: -1, count: 0, gone: false }, drawn: new DrawnItem(), compareDecision: null,
    items: () => state.waiting,
    ensureJustSaidLoaded() {},
    onDismiss() { state.dismissed++; },
    store: {
      refreshPendingAsks() {},
      showToast: (message) => state.toasts.push(message),
      markRequestAnsweredOptimistically(session, request) {
        state.waiting = state.waiting.filter((it) => it.sessionId !== session || it.request.id !== request);
      },
    },
  });
  let title = 0;
  /** ArkUI draws the item the panel shows; the buttons it returns stay those of that item. */
  state.draw = () => {
    const item = page.view.item;
    const before = title;
    title = item === undefined ? 0 : page.drawn.enter(page.desk.idOf(item));
    page.drawn.leave(before);
    if (item === undefined) return undefined;
    const check = page.checkFor(item);
    return {
      name: item.title,
      answer: async (sentTo = item.request.id) => {
        await sendAnswer(sentTo, check, async () => { state.sent.push(`${item.sessionId}/${sentTo}`); });
        page.handleAnswered(item);
      },
      card: (sentTo = item.request.id) => page.answerOnCard(item, (inner) =>
        sendAnswer(sentTo, inner, async () => { state.sent.push(`${item.sessionId}/${sentTo}`); })),
    };
  };
  page.aboutToAppear();
  return { page, state };
}

const three = () => [need('one', 'r1'), need('two', 'r2'), need('three', 'r3')];

test('after paging, the name and the buttons are of the same item, and the answer goes to it', async () => {
  const { page, state } = sheet(three());
  assert.equal(state.draw().name, 'one');
  page.step(1);
  page.step(1);
  const shown = state.draw();
  assert.deepEqual([shown.name, page.view.index], ['three', 2]);
  await shown.answer();
  assert.deepEqual(state.sent, ['three/r3']);
  assert.equal(state.draw().name, 'one');
});

test('buttons left over from another item send nothing and say so', async () => {
  const { page, state } = sheet(three());
  const first = state.draw();
  page.step(2);
  await assert.rejects(first.answer(), AnswerNotShown, 'the panel moved on, the screen did not yet');
  state.draw();
  await assert.rejects(first.answer(), AnswerNotShown);
  await first.card();
  assert.deepEqual(state.sent, []);
  assert.deepEqual([state.toasts.length, page.redraws, state.waiting.length], [3, 3, 3]);
});

test('a second tap right after an answer does not answer the next item', async () => {
  const { page, state } = sheet(three());
  const first = state.draw();
  await first.answer();
  assert.equal(page.view.item.title, 'two');
  await assert.rejects(first.answer(), AnswerNotShown);
  await state.draw().answer();
  assert.deepEqual(state.sent, ['one/r1', 'two/r2']);

  await state.draw().card();
  assert.deepEqual([state.sent.at(-1), state.dismissed, page.view.item], ['three/r3', 1, undefined]);
});

test('an item handled elsewhere is not replaced by the next one, and takes no answer', async () => {
  const { page, state } = sheet(three(), 'two::r2');
  const shown = state.draw();
  assert.equal(shown.name, 'two');
  state.waiting = [three()[0], three()[2]];
  // The tap comes before the panel has read the list again.
  await assert.rejects(shown.answer(), AnswerNotShown);
  assert.deepEqual([page.view.item, page.view.gone, page.view.count], [undefined, true, 2]);
  assert.equal(state.draw(), undefined);
  await assert.rejects(shown.answer(), AnswerNotShown);
  assert.deepEqual(state.sent, []);
  page.step(1);
  assert.equal(state.draw().name, 'three');
});

test('a list that changes at the tap keeps the item, and never sends to another request', async () => {
  const { page, state } = sheet(three(), 'two::r2');
  const shown = state.draw();
  state.waiting = [need('new', 'r0'), ...three()];
  await assert.rejects(shown.answer('r1'), AnswerNotShown);
  await shown.answer();
  assert.deepEqual(state.sent, ['two/r2']);

  const other = sheet(three(), 'two::r2');
  const before = other.state.draw();
  // The same place in the list asks something else now.
  other.state.waiting = [three()[0], need('two', 'r2', { request: { id: 'r2', entry: { permission: { requestId: 'again' } } } })];
  await assert.rejects(before.answer(), AnswerNotShown);
  assert.deepEqual(other.state.sent, []);
  assert.equal(other.page.view.item.request.entry.permission.requestId, 'again');
});

test('a list that grows leaves the item under the finger', () => {
  const { page, state } = sheet(three(), 'two::r2');
  state.waiting = [need('new', 'r0'), ...three()];
  page.refreshQueue();
  assert.deepEqual([page.view.item.title, page.view.index, page.view.count], ['two', 2, 4]);
});

// ArkUI builds the panel once and a builder keeps the values it was first called with, so the item
// may only be handed down inside a ForEach whose key changes with it.
test('the panel draws the name, the request and the buttons of one item together', () => {
  const build = block(text.indexOf('\n  build() {'));
  assert.match(build, /ForEach\(\s*this\.stageItems\(\),\s*\(item: NeedItem\) => \{ this\.Stage\(item\); \},\s*\(item: NeedItem\): string => `\$\{this\.redraws\}\/\$\{this\.revisionOf\(item\)\}`/);
  assert.doesNotMatch(build, /NeedBody|headerSubtitle|jumpLabel|this\.items\(\)/);
  const stage = block(text.indexOf('  private Stage(item: NeedItem)'));
  assert.match(stage, /ReviewItemTitle\(\{\s*title: item\.title,\s*itemId: this\.desk\.idOf\(item\),[\s\S]*?drawn: this\.drawn,/);
  assert.match(stage, /this\.NeedBody\(item\)/);
  assert.doesNotMatch(stage, /this\.view/);
});

test('every way to answer in the panel is checked where it is sent', () => {
  for (const card of ['RequestDock', 'BotChannelReplyCard', 'BotWorkRequestCard', 'BotDeliveryCard']) {
    const at = text.indexOf(`        ${card}({`);
    assert.ok(at > 0 && text.slice(at, text.indexOf('\n        });', at)).includes('check: this.checkFor(item),'), card);
  }
  for (const send of ['submitQuestion', 'submitElicitationForm', 'resolvePermission']) {
    const calls = text.match(new RegExp(`store\\.${send}\\([^;]*?\\)\\)`, 'g'));
    assert.ok(calls.length > 0 && calls.every((call) => /, check\)\)$/.test(call)), send);
  }
  for (const send of ['genUiSubmit', 'genUiDismiss']) {
    assert.match(text, new RegExp(`sendAnswer\\(entryId, check, \\(\\): Promise<void> =>\\s*this\\.store\\.${send}\\(`), send);
  }
  assert.match(text, /check: this\.compareItem === undefined \? undefined : this\.checkFor\(this\.compareItem\),/);
  const cards = readFileSync(new URL('../main/ets/components/BotThreadCardsV2.ets', import.meta.url), 'utf8');
  const delivery = cards.slice(cards.indexOf('export struct BotDeliveryCard'));
  assert.match(delivery, /this\.lang, this\.check\);/);
  assert.match(delivery, /botDeliveryAction\(this\.hostId, this\.entry\.requestId, action, undefined, this\.check\)/);
});

// Other places that go from one request to the next without leaving the page.

const other = (path) => readFileSync(new URL(`../main/ets/${path}`, import.meta.url), 'utf8');

/** The keys a list gives `items`, by the key function that follows `anchor` in the source. */
function keysOf(path, anchor, items, page = {}) {
  const from = other(path);
  const at = from.indexOf(anchor);
  assert.ok(at >= 0, `${anchor} is gone`);
  const key = /\n\s*\}, (\([^()]*\): string =>\s*[^;]*?)\);/.exec(from.slice(at))[1];
  return items.map((item) => new Function(`return ${stripTypeScriptTypes(`(${key})`)}`).call(page)(item, 0));
}

test('the lists of the dock are drawn anew for the next request', () => {
  const lists = [
    ['components/RequestDock.ets', 'ForEach(this.current()!.entry!.fileAccess!.paths', ['/demo/a.txt', '/demo/b.txt']],
    ['components/RequestDock.ets', 'ForEach(this.current()!.entry!.surfaceAccess!.browserUpload!.files', [{ name: 'a.txt' }, { name: 'b.txt' }]],
    ['components/RequestDock.ets', 'ForEach(planBuildOptions(', [{ optionId: 'go', label: 'Build' }, { optionId: 'go', label: 'Build it all' }]],
    ['components/McpChangeCards.ets', 'ForEach(this.entry.items', [{ title: 'one', from: false, to: true }, { title: 'one', from: true, to: false }]],
  ];
  for (const [path, anchor, items] of lists) assert.equal(new Set(keysOf(path, anchor, items)).size, 2, anchor);
});

test('the approval of a swarm member is drawn anew when it asks something else', () => {
  const task = (requestId, ask) => ({ id: 't', status: 'waiting', title: 'Tests', ask, approval: { requestId } });
  const keys = keysOf('components/SwarmLanesView.ets', 'ForEach(this.openedTaskList()',
    [task('r1', 'npm test'), task('r2', 'npm test'), task('r2', 'npm run build')], { askKey: (it) => `${it.id}\n${it.ask}` });
  assert.equal(new Set(keys).size, 3);
});

test('the next device that wants to pair takes the place of the one answered', () => {
  const index = other('pages/Index.ets');
  assert.match(index, /private PairingRequestOverlay\(\) \{/);
  assert.match(index, /request: this\.store\.frontPairingRequest!,/);
});
