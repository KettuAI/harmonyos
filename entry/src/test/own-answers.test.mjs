// The answers this phone sends are what tells a request answered here from one handled elsewhere.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

import { ANSWER_PAUSE_MS, AnswerPause } from '../../../kettu_kit/src/main/ets/index.ts';
import { HostSessions, ownAnswers } from '../main/ets/state/HostSessions.ts';

const asked = (id) => ({ key: id, answers: [id] });

function computer() {
  const sent = [];
  const host = new HostSessions('mac', 'Mac', async (message) => { sent.push(JSON.parse(message)); }, () => {});
  const answer = (requestId) => host.call(host.wire.respond('s1', requestId, 'allow'));
  return { host, sent, answer };
}

/** A pager as the pages build it: a tap answers the request shown unless the buttons wait. */
function pager(t, answer) {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const pause = new AnswerPause(ownAnswers, () => {});
  let shown = '';
  return {
    pause,
    show: (id) => { shown = id; pause.show(asked(id)); },
    tap: () => (pause.waits ? undefined : answer(shown)),
  };
}

const ids = (sent) => sent.map((it) => it.params.requestId);

test('a tap right after an automatic switch is dropped and never sent later', (t) => {
  const { sent, answer } = computer();
  const page = pager(t, answer);
  page.show('auto-1');
  page.show('auto-2');
  page.tap();
  t.mock.timers.tick(ANSWER_PAUSE_MS);
  assert.deepEqual(ids(sent), []);
  void page.tap().catch(() => {});
  assert.deepEqual(ids(sent), ['auto-2']);
});

test('answers given one after another are all sent at once', (t) => {
  const { sent, answer } = computer();
  const page = pager(t, answer);
  for (const id of ['row-1', 'row-2', 'row-3']) {
    page.show(id);
    void page.tap().catch(() => {});
  }
  assert.deepEqual(ids(sent), ['row-1', 'row-2', 'row-3']);
});

test('an answer counts as given here once it arrived, and not when the computer refused it', async () => {
  const { host, sent, answer } = computer();
  const taken = answer('taken');
  assert.equal(ownAnswers.has(['taken']), true);
  host.receive({ type: 'response', id: sent[0].id, ok: true, result: {} });
  await taken;
  assert.equal(ownAnswers.has(['taken']), true);

  const lost = answer('lost');
  host.close();
  await assert.rejects(lost);
  assert.equal(ownAnswers.has(['lost']), false);
});

test('every place that answers requests drops taps during the pause', () => {
  const read = (path) => readFileSync(new URL(`../main/ets/${path}`, import.meta.url), 'utf8');
  for (const path of ['components/RequestDock.ets', 'components/RequestSheet.ets', 'components/BotApprovalViews.ets',
    'pages/OverviewDetailPage.ets']) {
    const source = read(path);
    assert.match(source, /new AnswerPause\(ownAnswers/, path);
    assert.match(source, /\.enabled\(!this\.answersWait\)/, path);
    assert.match(source, /this\.pause\.choose\(\)/, path);
  }
  assert.match(read('pages/SessionDetailPage.ets'), /this\.cardsPause\.showCards\(/);
  assert.match(read('pages/SessionDetailPage.ets'), /answersWait: this\.cardsWait/);
  assert.match(read('components/ThreadEntryView.ets'), /\.enabled\(!this\.waitsAfterMove\(\)\)/);
});
