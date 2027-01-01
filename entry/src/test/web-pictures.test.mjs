import test from 'node:test';
import assert from 'node:assert/strict';
import { parseMarkdown } from '../../../kettu_kit/src/main/ets/index.ts';
import { webPictureItem, WebPictures } from '../main/ets/state/WebPictures.ts';

const A = 'https://a.example.com/1.png';
const RISKY = `https://a.example.com/p.png?d=${'ghp_'}${'a1B2'.repeat(9)}`;
const settle = () => new Promise((resolve) => setTimeout(resolve, 0));
const SAVED = { state: 'saved', hash: 'ab', mimeType: 'image/png', width: 4, height: 2 };
const view = () => {};
const failing = (code) => Object.assign(new Error(code), { code });

function rowsOf(addresses, streaming = false, id = 'e') {
  const markdown = parseMarkdown(addresses.map((one) => `![](${one})`).join('\n'), { webPictures: true });
  return [{ id, work: false, entries: [{ id, kind: 'assistant', streaming }], markdown }];
}

/** A computer that answers what `answers` says for `saved` and for `click`. */
function make(answers = {}) {
  const asked = [];
  const pictures = new WebPictures({
    ask: async (address, how) => {
      asked.push(`${how} ${address}`);
      const answer = answers[how] ?? (how === 'saved' ? { state: 'unloaded' } : SAVED);
      if (answer instanceof Error) throw answer;
      return typeof answer === 'function' ? answer(address) : answer;
    },
    cancel: async (address) => { asked.push(`cancel ${address}`); },
    read: async (hash) => {
      if (answers.read instanceof Error) throw answers.read;
      return `data:${hash}`;
    },
  }, () => {});
  return { asked, pictures };
}

test('a picture is got once its reply is written and it is on screen', async () => {
  const { asked, pictures } = make();
  pictures.sync(rowsOf([A], true), true, false);
  pictures.see(view, { address: A, entryId: 'e' });
  await settle();
  assert.deepEqual(asked, []);

  pictures.see(view);
  pictures.sync(rowsOf([A]), true, false);
  await settle();
  assert.deepEqual(asked, [`saved ${A}`]);

  pictures.see(view, { address: A, entryId: 'e' });
  await settle();
  assert.deepEqual(asked, [`saved ${A}`, `click ${A}`]);
  assert.equal(pictures.stateOf(A).kind, 'saved');
  assert.equal(await pictures.copyOf(A), 'data:ab');
  assert.deepEqual(pictures.savedIn('e').map((one) => one.address), [A]);
});

test('one whose address is a risk waits for the user or the switch', async () => {
  const { asked, pictures } = make();
  const rows = rowsOf([RISKY]);
  pictures.sync(rows, true, false);
  pictures.see(view, { address: RISKY, entryId: 'e' });
  await settle();
  assert.deepEqual(asked, [`saved ${RISKY}`]);
  assert.equal(pictures.loadsItself(RISKY), false);

  pictures.sync(rows, true, true);
  await settle();
  assert.deepEqual(asked, [`saved ${RISKY}`, `click ${RISKY}`]);
});

test('those past the first many of a reply wait, over all its parts', async () => {
  const { asked, pictures } = make();
  const many = Array.from({ length: 23 }, (_, index) => `https://a.example.com/${index}.png`);
  const rows = [...rowsOf(many.slice(0, 12)), ...rowsOf(many.slice(12)).map((row) => ({ ...row, id: 'e#2' }))];
  pictures.sync(rows, true, false);
  for (const address of many) pictures.see(() => {}, { address, entryId: 'e' });
  for (let round = 0; round < 12; round++) await settle();
  assert.equal(asked.filter((one) => one.startsWith('click')).length, 20);
  assert.deepEqual(pictures.stateOf(many[22]), { kind: 'idle', wait: 'many' });
  assert.deepEqual(pictures.waitingIn('e'), many.slice(20));

  for (const address of pictures.waitingIn('e')) pictures.load(address);
  await settle();
  assert.deepEqual(pictures.waitingIn('e'), []);
});

test('one the user stopped stays so, also with the switch on', async () => {
  let answer;
  const { asked, pictures } = make({ click: () => new Promise((resolve) => { answer = resolve; }) });
  const rows = rowsOf([A]);
  pictures.sync(rows, true, false);
  pictures.see(view, { address: A, entryId: 'e' });
  await settle();
  pictures.cancel(A);
  answer(SAVED);
  await settle();
  pictures.sync(rows, true, true);
  await settle();
  assert.deepEqual(pictures.stateOf(A), { kind: 'idle', wait: 'user' });
  assert.deepEqual(asked, [`saved ${A}`, `click ${A}`, `cancel ${A}`]);
});

test('a computer that goes away is asked again once it is back', async () => {
  const answers = { click: failing('host_restarted') };
  const { asked, pictures } = make(answers);
  const rows = rowsOf([A]);
  pictures.sync(rows, true, false);
  pictures.see(view, { address: A, entryId: 'e' });
  await settle();
  assert.equal(pictures.stateOf(A), undefined);
  pictures.sync(rows, false, false);
  answers.click = SAVED;
  pictures.sync(rows, true, false);
  await settle();
  await settle();
  assert.equal(pictures.stateOf(A).kind, 'saved');
  assert.deepEqual(asked.map((one) => one.split(' ')[0]), ['saved', 'click', 'saved', 'click']);
});

test('an older Kettu leaves links, a failure its reason, and a lost copy waits for the user', async () => {
  const older = make({ saved: failing('unknown_method') }).pictures;
  older.sync(rowsOf([A]), true, false);
  await settle();
  assert.equal(older.stateOf(A).kind, 'unavailable');

  const failed = make({ click: { state: 'failed', reason: 'status', status: 404 } }).pictures;
  failed.sync(rowsOf([A]), true, false);
  failed.see(view, { address: A, entryId: 'e' });
  await settle();
  assert.deepEqual(failed.stateOf(A), { kind: 'failed', reason: 'status', status: 404 });

  const gone = make({ saved: SAVED, read: failing('not_found') }).pictures;
  gone.sync(rowsOf([A]), true, false);
  await settle();
  assert.equal(await gone.copyOf(A), '');
  assert.deepEqual(gone.stateOf(A), { kind: 'idle', wait: 'user' });
});

test('the viewer names a picture after its file, or what the reply calls it', () => {
  const name = (address, alt, mimeType = 'image/jpeg') =>
    webPictureItem('h/s', { address, alt }, { kind: 'saved', hash: 'ab', mimeType }).name;
  assert.equal(name('https://a.example.com/%E5%A4%96%E6%BB%A9.png?w=2', 'Bund'), '外滩.png');
  assert.equal(name('https://a.example.com/render?id=2', 'Chart'), 'Chart.jpg');
  assert.equal(name('https://a.example.com/', '', 'image/webp'), 'a.example.com.webp');
});
