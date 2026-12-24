import assert from 'node:assert/strict';
import test from 'node:test';

import {
  ANSWER_PAUSE_MS, AnswerPause, OWN_ANSWER_MS, OwnAnswers, answerNameOf, askedRequestOf, pagerIndex,
} from '../main/ets/index.ts';

const ask = (id, more = {}) => ({ key: id, answers: [id], ...more });

function place(t) {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 1_798_000_000_000 });
  const own = new OwnAnswers();
  const told = [];
  const pause = new AnswerPause(own, (waits) => told.push(waits));
  /** The computer took it as an answer. */
  const answered = (id) => { own.sending(id); own.sent(id); };
  return { own, pause, told, answered, tick: (ms) => t.mock.timers.tick(ms) };
}

test('the pause is the same length as on the other platforms', () => {
  assert.equal(ANSWER_PAUSE_MS, 600);
});

test('a request handled elsewhere makes the buttons of the next one wait, and only for the pause', (t) => {
  const { pause, told, tick } = place(t);
  pause.show(ask('a'));
  assert.equal(pause.waits, false);
  pause.show(ask('b'));
  assert.equal(pause.waits, true, 'already while the next one is drawn');
  tick(ANSWER_PAUSE_MS - 1);
  assert.equal(pause.waits, true);
  tick(1);
  assert.equal(pause.waits, false);
  assert.deepEqual(told, [true, false]);
});

test('drawing the same request again neither starts nor lengthens the pause', (t) => {
  const { pause, tick } = place(t);
  pause.show(ask('a'));
  pause.show(ask('a'));
  assert.equal(pause.waits, false);
  pause.show(ask('b'));
  tick(ANSWER_PAUSE_MS - 100);
  pause.show(ask('b'));
  tick(100);
  assert.equal(pause.waits, false);
});

test('a second automatic switch starts the pause over', (t) => {
  const { pause, told, tick } = place(t);
  pause.show(ask('a'));
  pause.show(ask('b'));
  tick(ANSWER_PAUSE_MS - 100);
  pause.show(ask('c'));
  tick(ANSWER_PAUSE_MS - 1);
  assert.equal(pause.waits, true);
  tick(1);
  assert.equal(pause.waits, false);
  assert.deepEqual(told, [true, false]);
});

test('stepping by hand never waits, and ends a pause that is on', (t) => {
  const { pause, tick } = place(t);
  pause.show(ask('a'));
  pause.choose();
  pause.show(ask('b'));
  assert.equal(pause.waits, false);
  pause.show(ask('c'));
  assert.equal(pause.waits, true);
  pause.choose();
  assert.equal(pause.waits, false);
  pause.show(ask('d'));
  tick(1);
  assert.equal(pause.waits, false);
});

test('answering one request after another never waits', (t) => {
  const { own, pause, told, answered, tick } = place(t);
  pause.show(ask('a'));
  answered('a');
  pause.show(ask('b'));
  tick(50);
  // The list may move on before the computer has said that the answer arrived.
  own.sending('b');
  pause.show(ask('c'));
  own.sent('b');
  tick(50);
  answered('c');
  pause.show(ask('d'));
  assert.deepEqual(told, []);
});

test('an answer that did not count does not explain the switch', (t) => {
  const { own, pause } = place(t);
  pause.show(ask('a'));
  own.sending('a');
  own.failed('a');
  pause.show(ask('b'));
  assert.equal(pause.waits, true);
});

test('an answer explains a switch for a while only', (t) => {
  const { own, answered, tick } = place(t);
  answered('a');
  own.sending('slow');
  tick(OWN_ANSWER_MS);
  assert.equal(own.has(['x', 'a']), true);
  tick(1);
  assert.equal(own.has(['a']), false);
  assert.equal(own.has(['slow']), true, 'still on its way');
});

test('while the next request is being read the pause is kept for the moment it shows', (t) => {
  const { pause, tick } = place(t);
  pause.show(ask('a'));
  pause.show(ask('b?', { loading: true }));
  assert.equal(pause.waits, false);
  tick(3000);
  pause.show(ask('b'));
  assert.equal(pause.waits, true);
});

test('reading the next request does not make an own step or answer wait', (t) => {
  const { pause, told, answered } = place(t);
  pause.show(ask('a'));
  answered('a');
  pause.show(ask('b?', { loading: true }));
  pause.show(ask('b'));
  pause.show(ask('c?', { loading: true }));
  pause.choose();
  pause.show(ask('d?', { loading: true }));
  pause.show(ask('d'));
  assert.deepEqual(told, []);
});

test('the first request, and one that comes after none was left, are answered at once', (t) => {
  const { pause, told } = place(t);
  pause.show(undefined);
  pause.show(ask('a'));
  pause.show(undefined);
  pause.show(ask('b'));
  pause.show(ask('c?', { loading: true }));
  pause.show(undefined);
  pause.show(ask('d'));
  assert.deepEqual(told, []);
});

test('a card that folds because it was handled elsewhere makes the others wait', (t) => {
  const { pause, answered, tick } = place(t);
  pause.showCards([ask('a'), ask('b'), ask('c')]);
  assert.equal(pause.waits, false);
  pause.showCards([ask('b'), ask('c')]);
  assert.equal(pause.waits, true);
  tick(ANSWER_PAUSE_MS);
  assert.equal(pause.waits, false);
  answered('b');
  pause.showCards([ask('c')]);
  assert.equal(pause.waits, false, 'answered here');
  pause.showCards([ask('c'), ask('d')]);
  assert.equal(pause.waits, false, 'a new card');
  pause.choose();
  pause.showCards([ask('other session')]);
  assert.equal(pause.waits, false);
  pause.showCards([]);
  assert.equal(pause.waits, false, 'nothing left to answer');
});

test('a place that is gone is told nothing more', (t) => {
  const { pause, told, tick } = place(t);
  pause.show(ask('a'));
  pause.show(ask('b'));
  pause.dispose();
  tick(ANSWER_PAUSE_MS);
  assert.deepEqual(told, [true]);
});

test('an answer sent to the computer is found again under the request it answers', () => {
  const entry = (over) => ({ id: 'e1', kind: 'permission', createdAt: 0, ...over });
  const request = (over, more = {}) => ({ id: 'e1', kind: 'permission', entryId: 'e1', entry: entry(over), ...more });
  const finds = (method, params, req) => {
    const own = new OwnAnswers();
    own.sending(answerNameOf(method, params));
    return own.has(askedRequestOf('mac/s1', req).answers);
  };
  assert.ok(finds('permissions.respond', { sessionId: 's1', requestId: 'p1' }, request({ permission: { requestId: 'p1' } })));
  assert.ok(finds('permissions.respond', { sessionId: 's1', requestId: 'q1' }, request({ question: { requestId: 'q1' } })));
  assert.ok(finds('bots.deliveryAction', { requestId: 'd1' }, request({ botDelivery: { requestId: 'd1' } })));
  assert.ok(finds('permissions.respond', { requestId: 'w1' }, request({ botWorkRequest: { permission: { requestId: 'w1' } } })));
  assert.ok(finds('bots.channelReplyAnswer', { botId: 'b', replyId: 'r1' }, request({ botChannelReply: { replyId: 'r1' } })));
  assert.ok(finds('workflows.answerSuggestion', { id: 'g1' }, request({}, { suggestion: { id: 'g1' } })));
  for (const method of ['decisions.answer', 'devices.answerAccess', 'sessions.answerSshExec', 'genui.submit',
    'genui.dismiss', 'fileAccess.decline', 'fileAccess.dismissFallback', 'computer.declineSetup']) {
    assert.ok(finds(method, { sessionId: 's1', entryId: 'e1' }, request({})), method);
    assert.ok(!finds(method, { sessionId: 's2', entryId: 'e1' }, request({})), `${method} in another session`);
  }
  assert.equal(answerNameOf('agentInbox.later', { id: 'm1' }), 'm1');
  assert.equal(answerNameOf('genui.saveState', { sessionId: 's1', entryId: 'e1' }), '');
  assert.equal(answerNameOf('sessions.open', { sessionId: 's1' }), '');
  assert.equal(answerNameOf('bots.answerChange', null), '');
});

test('a pager stays on the item shown, and else on the one that took its place', () => {
  assert.equal(pagerIndex(['b', 'c'], 'b', 1), 0, 'one before it is gone');
  assert.equal(pagerIndex(['x', 'a', 'b'], 'a', 0), 1, 'one came before it');
  assert.equal(pagerIndex(['a', 'c'], 'b', 1), 1);
  assert.equal(pagerIndex(['a'], 'b', 1), 0);
  assert.equal(pagerIndex([], 'b', 1), 0);
});
