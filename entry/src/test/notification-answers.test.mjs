import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';
import { PublishedNotices } from '../main/ets/state/PublishedNotices.ts';
import * as lockRules from '../main/ets/state/SecurityLockModel.ts';

const at = (path) => new URL(`../main/ets/${path}`, import.meta.url);
const read = (path) => readFileSync(at(path), 'utf8');
const answers = existsSync(at('state/NotificationAnswers.ts')) ? await import(at('state/NotificationAnswers.ts')) : {};
const strip = (source) => stripTypeScriptTypes(source.replace(/^@Observed\r?\n/gm, ''))
  .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
const run = (source, names, result) =>
  new Function(...Object.keys(names), `${source}\nreturn ${result};`)(...Object.values(names));

/** The code of `path` from the line that holds `from` up to the one that holds `to`, as a class. */
function part(path, from, to, names) {
  const source = read(path);
  const start = source.indexOf(from);
  const end = source.indexOf(to, start);
  assert.ok(start > 0 && end > start, `${from} is where the test looks for it`);
  return run(strip(`class Part {\n${source.slice(start, end)}\n}`), names, 'Part');
}

const PERMISSION = {
  requestId: 'req-1', title: 'npm test', toolKind: 'execute', rawInput: 'npm test',
  options: [
    { optionId: 'yes', label: 'Allow', kind: 'allow_once' }, { optionId: 'no', label: 'Deny', kind: 'reject_once' },
  ],
};
const need = (session, kind, entry, more = {}) => ({
  id: `mac/${session}::${entry.requestId}`, kind: 'session', hostId: 'mac', hostName: 'Mac', hostPlatform: 'darwin',
  hostOnline: true, askedAt: 1, title: session, sessionId: `mac/${session}`, folder: '/work', projectName: '',
  agentIds: [],
  request: {
    id: entry.requestId, kind, entryId: `entry-${entry.requestId}`,
    entry: kind === 'permission' ? { permission: entry } : { question: entry },
  },
  ...more,
});
const permission = (requestId = 'req-1', session = 's1', more = {}) =>
  need(session, 'permission', { ...PERMISSION, requestId }, more);
const question = (requestId = 'ask-1', session = 's1', more = {}) =>
  need(session, 'questions', { requestId, prompt: 'Which branch?', choices: [{ label: 'dev' }], multiSelect: false }, more);

/** A phone with the app on it: its shade and its storage stay when the app is closed. */
function phone() {
  const shade = new Map();
  const stored = new Map();
  const logged = [];
  const manager = {
    SlotType: {}, ContentType: {},
    isNotificationEnabledSync: () => true, addSlot: async () => {}, setBadgeNumber: async () => {},
    publish: async (request) => { shade.set(request.id, request); },
    cancel: async (id) => { shade.delete(id); },
    cancelAll: async () => shade.clear(),
    getActiveNotifications: async () => [...shade.values()],
  };
  const start = (waiting = []) => {
    const pending = new Map();
    const AppStorage = { setOrCreate: (key, value) => pending.set(key, value) };
    const hilog = { info: (...args) => logged.push(args), warn: (...args) => logged.push(args) };
    const controller = run(strip(read('state/NotificationController.ets')), {
      ...kit, ...answers, PublishedNotices, AppStorage, hilog, notificationManager: manager, canIUse: () => true,
      util: { generateRandomUUID: () => randomUUID() },
      preferences: { getPreferencesSync: () => ({
        getSync: (key, fallback) => stored.get(key) ?? fallback,
        putSync: (key, value) => stored.set(key, value), flush: async () => {},
      }) },
      wantAgent: { getWantAgent: async (info) => info.wants[0], OperationType: {}, WantAgentFlags: {} },
      systemTabletStrings: () => new Proxy({}, { get: (_t, name) => String(name) }),
      themeSoundPlayer: { playScenario() {} },
    }, 'notificationController');
    controller.initialize({});

    const keys = { PENDING_PAIRING_LINK_KEY: 'pairing', PENDING_DEEP_LINK_KEY: 'page', PENDING_NOTIFICATION_ACTION_KEY: 'press' };
    const Ability = part('entryability/EntryAbility.ets', '  private extractWantStringParams', '  private captureDemoLaunch', {
      NOTIFICATION_INLINE_REPLY_KEY: 'kettuReplyText',
    });
    const Incoming = part('entryability/EntryAbility.ets', '  private captureIncomingWant', '\n}\n', {
      ...kit, ...keys, AppStorage, notificationController: controller,
    });
    const ability = Object.assign(new Incoming(), { deepLinkSeq: 0 });
    ability.extractWantStringParams = Ability.prototype.extractWantStringParams;

    const done = [];
    const drafts = new Map();
    const items = [...waiting];
    const store = {
      online: true,
      known: false,
      waitsKnown: () => store.known,
      showToast: (text) => done.push(['toast', text]),
      globalNeedItems: () => items,
      isHostConnected: () => store.online,
      resolvePermission: async (...args) => { done.push(['permission', ...args]); },
      submitNoticeAnswer: async (id, requestId, given) => { done.push(['question', id, requestId, given[0].choices]); return store.taken; },
      taken: true,
      submitTypedReply: async (id, requestId, text) => { done.push(['question', id, requestId, text]); return store.taken; },
      toggleSessionMutedAction: async (id, muted, lang) => {
        if (!store.online) return false;
        if (!store.taken) {
          done.push(['toast', `mute failed (${lang})`]);
          return false;
        }
        done.push(['mute', id, muted]);
        return true;
      },
      draftText: (id) => drafts.get(id) ?? '', setDraft: (id, text) => drafts.set(id, text),
    };
    const Page = part('pages/Index.ets', '  private qualifyDeepLinkSessionId', '  private stepAdjacentSession', {
      ...kit, ...answers, NOTICE_ANSWER_MS: 60000, resolveLanguage: () => 'en',
      systemTabletStrings: () => ({ notifRequestGone: 'gone', notifChoiceChanged: 'changed' }),
    });
    const page = Object.assign(new Page(), {
      store, security: { locked: false }, pendingDeepLink: '', pendingNotificationAction: '',
      noticeSessionId: '', noticeRequestId: '', noticeAt: 0,
      strings: () => ({ language: 'en' }), nextRouteId: () => 1, pushRoute: (route) => done.push(['page', route.kind]),
      openSessionWithExternalPlan: (id, entry) => done.push(['open', id, entry]),
    });
    const deliver = async () => {
      page.pendingDeepLink = pending.get('page') ?? '';
      page.pendingNotificationAction = pending.get('press') ?? '';
      pending.clear();
      page.consumeDeepLink();
      page.consumeNotificationAction();
      await new Promise((rest) => setTimeout(rest, 0));
    };
    /** The system starts the app with what a button carries, and with the reply typed into it: its name and its text. */
    const press = async (want, typed) => {
      ability.captureIncomingWant(typed === undefined ? want
        : { ...want, parameters: { ...want.parameters, key: 'kettuReplyText', data: typed } });
      await deliver();
    };
    const post = (list) => controller.syncWaitingItems(list, 0, false, 'en');
    return { controller, ability, page, store, items, done, drafts, press, post, deliver, pending };
  };
  const button = (title) => {
    for (const shown of shade.values()) {
      const found = shown.actionButtons?.find((it) => it.title === title);
      if (found) return found.wantAgent;
    }
    return undefined;
  };
  return { shade, stored, logged, start, button };
}

/** A button without the key of its notification, as earlier versions of the app posted them. */
function keyless(want) {
  const plain = ['kettuHostId', 'kettuSessionId', 'kettuEntryId', 'kettuRequestId', 'kettuNotifAction', 'kettuNotifId', 'kettuOptionIndex'];
  const kept = Object.entries(want.parameters).filter(([key]) => plain.includes(key));
  return { ...want, parameters: Object.fromEntries(kept) };
}

test('the buttons of a notification answer the request it shows', async () => {
  for (const [title, option] of [['notifActionAllowOnce', 'yes'], ['notifActionDeny', 'no']]) {
    const on = phone();
    const app = on.start([permission()]);
    await app.post(app.items);
    await app.press(on.button(title));
    assert.deepEqual(app.done, [['permission', 'mac/s1', 'req-1', option]]);
    assert.equal(waitingIn(on), 0, 'and it leaves the shade');
  }
  const on = phone();
  const app = on.start([question()]);
  await app.post(app.items);
  await app.press(on.button('notifActionReply'), 'the dev branch');
  assert.deepEqual(app.done, [['question', 'mac/s1', 'ask-1', 'the dev branch']]);
});
const waitingIn = (on) => [...on.shade.keys()].filter((id) => id !== 900001).length;

test('a reply goes to no other question of the session, and its words are kept', async () => {
  const on = phone();
  const app = on.start([question('ask-1')]);
  await app.post(app.items);
  const reply = on.button('notifActionReply');
  app.items.splice(0, 1, question('ask-2'));
  app.drafts.set('mac/s1', 'Half a message');
  await app.press(reply, 'the dev branch');
  assert.deepEqual(app.done, [['open', 'mac/s1', 'entry-ask-1']]);
  assert.equal(app.drafts.get('mac/s1'), 'Half a message\nthe dev branch');
});

test('a button whose request is gone says so once that is known', async () => {
  const on = phone();
  const app = on.start([permission()]);
  await app.post(app.items);
  app.items.length = 0;
  await app.press(on.button('notifActionAllowOnce'));
  assert.deepEqual(app.done, [['open', 'mac/s1', 'entry-req-1']], 'nothing has been read yet');
  app.store.known = true;
  app.page.tellGoneRequest();
  app.page.tellGoneRequest();
  assert.deepEqual(app.done.slice(1), [['toast', 'gone']]);
});

test('a reply the computer did not take opens the session with its words', async () => {
  const on = phone();
  const app = on.start([question()]);
  app.store.taken = false;
  await app.post(app.items);
  app.drafts.set('mac/s1', 'Half a message');
  await app.press(on.button('notifActionReply'), 'the dev branch');
  assert.deepEqual(app.done, [['question', 'mac/s1', 'ask-1', 'the dev branch'], ['open', 'mac/s1', 'entry-ask-1']]);
  assert.equal(app.drafts.get('mac/s1'), 'Half a message\nthe dev branch');
});

test('a reply is read under the name its field was given', async () => {
  for (const [given, sent] of [
    [{ key: 'kettuReplyText', data: ' On dev ' }, [['question', 'mac/s1', 'ask-1', 'On dev']]],
    [{ kettuReplyText: 'On dev' }, [['question', 'mac/s1', 'ask-1', 'On dev']]],
    [{ key: 'other', data: 'On dev' }, [['open', 'mac/s1', 'entry-ask-1']]],
    [{ data: 'On dev' }, [['open', 'mac/s1', 'entry-ask-1']]],
  ]) {
    const on = phone();
    const app = on.start([question()]);
    await app.post(app.items);
    const want = on.button('notifActionReply');
    await app.press({ ...want, parameters: { ...want.parameters, ...given } });
    assert.deepEqual(app.done, sent, JSON.stringify(given));
    assert.equal(app.drafts.size, 0);
  }
});

test('Allow and Deny answer no other request, in the session or elsewhere', async () => {
  const others = [
    permission('req-2'), permission('req-1', 's2'), question('req-1'),
    need('s1', 'permission', { ...PERMISSION, requestId: 'req-2' }, { request: {
      id: 'req-1', kind: 'permission', entryId: 'e', entry: { permission: { ...PERMISSION, requestId: 'req-2' } } } }),
  ];
  for (const title of ['notifActionAllowOnce', 'notifActionDeny']) {
    for (const other of others) {
      const on = phone();
      const app = on.start([permission()]);
      await app.post(app.items);
      const pressed = on.button(title);
      app.items.splice(0, 1, other);
      await app.press(pressed);
      assert.deepEqual(app.done, [['open', 'mac/s1', 'entry-req-1']]);
    }
  }
});

test('a button acts once', async () => {
  const on = phone();
  const app = on.start([permission()]);
  await app.post(app.items);
  const allow = on.button('notifActionAllowOnce');
  const deny = on.button('notifActionDeny');
  await app.press(allow);
  app.done.length = 0;
  await app.press(allow);
  await app.press(deny);
  assert.deepEqual(app.done, [['open', 'mac/s1', 'entry-req-1'], ['open', 'mac/s1', 'entry-req-1']]);
});

test('a button whose notification is not known opens the session', async () => {
  const cases = [
    [permission(), 'notifActionAllowOnce'], [permission(), 'notifActionDeny'], [question(), 'notifActionReply'],
  ];
  for (const [item, title] of cases) {
    const on = phone();
    const app = on.start([item]);
    await app.post(app.items);
    const before = waitingIn(on);
    await app.press(keyless(on.button(title)), title === 'notifActionReply' ? 'yes' : undefined);
    assert.deepEqual(app.done.map((it) => it.slice(0, 2)), [['open', 'mac/s1']], title);
    assert.equal(waitingIn(on), before, 'its notification stays');
    assert.equal(app.drafts.size, 0);
    // One that is known still works afterwards.
    app.done.length = 0;
    await app.press(on.button(title), title === 'notifActionReply' ? 'yes' : undefined);
    assert.notEqual(app.done[0][0], 'open');
  }
});

test('a button answers what its own notification shows and offers', async () => {
  const on = phone();
  const risky = permission('req-9', 's9');
  risky.request.entry.permission = { ...PERMISSION, requestId: 'req-9', rawInput: 'rm -rf /', risk: 'destructive' };
  const app = on.start([risky, permission()]);
  await app.post([risky]);
  assert.equal(on.button('notifActionAllowOnce'), undefined, 'this one offers no Allow');
  const deny = on.button('notifActionDeny');
  await app.press({ ...deny, parameters: { ...deny.parameters, kettuNotifAction: 'allow' } });
  assert.deepEqual(app.done, [['open', 'mac/s9', 'entry-req-9']]);

  const careful = phone();
  const asking = careful.start([permission()]);
  asking.controller.setRequireAuthBeforeAllow(true);
  await asking.post(asking.items);
  const only = careful.button('notifActionDeny');
  await asking.press({ ...only, parameters: { ...only.parameters, kettuNotifAction: 'allow' } });
  assert.deepEqual(asking.done, [['open', 'mac/s1', 'entry-req-1']], 'it offered no Allow either');

  const other = phone();
  const second = other.start([permission(), permission('req-2', 's2')]);
  await second.post([second.items[0]]);
  const mine = other.button('notifActionDeny');
  await second.press({ ...mine, parameters: { ...mine.parameters, kettuSessionId: 'mac/s2', kettuRequestId: 'req-2', kettuNotifId: '1' } });
  assert.deepEqual(second.done, [['permission', 'mac/s1', 'req-1', 'no']], 'the request that was shown');
});

test('Mute of a finished turn mutes that session, once, and opens it while its computer is away', async () => {
  const turn = { hostId: 'mac', hostName: 'Mac', sessionId: 'mac/s1', sessionTitle: 'Fix', summaryText: 'Done', isError: false };
  const on = phone();
  const app = on.start();
  await app.controller.publishTurnEvent(turn, 'en');
  const mute = on.button('notifActionMute');
  await app.press(keyless(mute));
  assert.deepEqual(app.done.map((it) => it.slice(0, 2)), [['open', 'mac/s1']]);
  app.done.length = 0;
  await app.press(mute);
  assert.deepEqual(app.done, [['mute', 'mac/s1', true]]);
  await app.controller.publishTurnEvent(turn, 'en');
  app.done.length = 0;
  app.store.online = false;
  await app.press(on.button('notifActionMute'));
  assert.deepEqual(app.done.map((it) => it.slice(0, 2)), [['open', 'mac/s1']]);

  await app.controller.publishTurnEvent(turn, 'en');
  app.done.length = 0;
  app.store.online = true;
  app.store.taken = false;
  await app.press(on.button('notifActionMute'));
  assert.deepEqual(app.done.map((it) => it.slice(0, 2)), [['toast', 'mute failed (en)'], ['open', 'mac/s1']]);
});

test('after a restart the buttons still work, or open the session while nothing has been read yet', async () => {
  const on = phone();
  await on.start([permission()]).post([permission()]);
  const allow = on.button('notifActionAllowOnce');
  const early = on.start([]);
  await early.press(allow);
  assert.deepEqual(early.done, [['open', 'mac/s1', 'entry-req-1']]);

  await early.post([question()]);
  const later = on.start([question()]);
  await later.press(on.button('notifActionReply'), 'dev');
  assert.deepEqual(later.done, [['question', 'mac/s1', 'ask-1', 'dev']]);

  await later.post([question('ask-3')]);
  const cold = on.start([question('ask-3', 's1', { hostOnline: false })]);
  await cold.press(on.button('notifActionReply'), 'dev');
  assert.deepEqual(cold.done, [['open', 'mac/s1', 'entry-ask-3']], 'its computer is not connected');
  assert.equal(cold.drafts.get('mac/s1'), 'dev');

  for (const [key, value] of on.stored) if (typeof value === 'string') on.stored.set(key, '{broken');
  const broken = on.start([permission()]);
  await broken.post([permission()]);
  await broken.press(on.button('notifActionDeny'));
  assert.equal(broken.done[0][0], 'permission', 'a store that cannot be read is begun anew');
});

test('a notification posted again keeps its buttons working, also the ones drawn before', async () => {
  const on = phone();
  await on.start([permission()]).post([permission()]);
  const drawn = on.button('notifActionDeny');
  const app = on.start([permission()]);
  await app.post(app.items);
  await app.press(drawn);
  assert.deepEqual(app.done, [['permission', 'mac/s1', 'req-1', 'no']]);
});

test('while the app is locked a button waits, and acts once it is unlocked', async () => {
  const on = phone();
  const app = on.start([permission()]);
  await app.post(app.items);
  app.page.security.locked = true;
  await app.press(on.button('notifActionDeny'));
  assert.deepEqual(app.done, []);
  app.page.security.locked = false;
  app.page.consumeNotificationAction();
  await new Promise((rest) => setTimeout(rest, 0));
  assert.deepEqual(app.done, [['permission', 'mac/s1', 'req-1', 'no']]);
});

test('each notification has a key of its own, which stays with it', async () => {
  const on = phone();
  const app = on.start([permission(), permission('req-2', 's2')]);
  await app.post(app.items);
  const values = [...on.shade.values()].flatMap((it) => (it.actionButtons ?? []).map((b) => b.wantAgent))
    .map((want) => Object.keys(want.parameters).filter((key) => !(key in keyless(want).parameters)).map((key) => want.parameters[key]))
    .filter((keys) => keys.length > 0);
  assert.ok(values.length >= 4 && values.every((keys) => keys.length === 1 && keys[0].length >= 32));
  assert.equal(new Set(values.flat()).size, 2, 'one for each notification');
  for (const shown of on.shade.values()) {
    for (const want of [shown.wantAgent, ...(shown.actionButtons ?? []).map((b) => b.wantAgent)]) {
      for (const key of values.flat()) assert.ok(!(want?.uri ?? '').includes(key));
    }
  }
  app.ability.captureIncomingWant(on.button('notifActionDeny'));
  const seen = JSON.stringify([...app.pending.entries(), on.logged]);
  for (const key of values.flat()) assert.ok(!seen.includes(key));
});

test('Allow opens a request that has become a destructive one since', async () => {
  const on = phone();
  const app = on.start([permission()]);
  await app.post(app.items);
  app.items[0] = permission();
  app.items[0].request.entry.permission = { ...PERMISSION, risk: 'destructive' };
  await app.press(on.button('notifActionAllowOnce'));
  assert.deepEqual(app.done, [['open', 'mac/s1', 'entry-req-1']]);
});

test('once all notifications are taken away, a button of one opens the session', async () => {
  const on = phone();
  const app = on.start([permission()]);
  await app.post(app.items);
  const deny = on.button('notifActionDeny');
  await app.controller.cancelAll();
  await app.press(deny);
  assert.deepEqual(app.done, [['open', 'mac/s1', 'entry-req-1']]);
});

test('what notifications show is kept by key, for the latest of them', () => {
  let saved = '';
  let made = 0;
  const open = () => new answers.NoticeSubjects((text) => { saved = text; }, () => `key-${made++}`);
  const of = (id, requestId = 'r', sessionId = 'mac/s') => ({ id, sessionId, requestId, entryId: '', actions: ['deny'] });
  const kept = open();
  const first = kept.keep(of(1));
  assert.equal(kept.keep(of(1)), first, 'posted again');
  const next = kept.keep(of(1, 'another'));
  assert.notEqual(next, first, 'the same place in the shade, another request');
  assert.notEqual(kept.keep(of(1, 'another', 'mac/t')), next, 'another session');
  assert.equal(kept.take(first, 'deny'), null);

  assert.equal(kept.take(kept.keep(of(2)), 'allow'), null, 'not offered');
  assert.equal(kept.take(kept.keep(of(2)), undefined), null);
  assert.deepEqual(kept.take(kept.keep(of(2)), 'deny'), of(2));

  const keys = Array.from({ length: 201 }, (_, n) => kept.keep(of(100 + n)));
  assert.equal(JSON.parse(saved).length, 200);
  assert.equal(kept.take(keys[0], 'deny'), null);
  assert.deepEqual(kept.take(keys[200], 'deny'), of(300));

  const again = open();
  again.restore(JSON.stringify([null, {}, { key: 'a' }, { key: 'b', subject: { id: 1 } }, { key: 'c', subject: of(3) }]));
  assert.equal(again.take('b', 'deny'), null, 'one that is not whole is left out');
  assert.deepEqual(again.take('c', 'deny'), of(3));
  again.keep(of(4));
  again.restore('{broken');
  again.keep(of(5));
  assert.equal(JSON.parse(saved).length, 1);
  assert.doesNotThrow(() => again.restore('{"no": "list"}'));
});

test('a request without an id is no request of a notification', () => {
  const nameless = permission('');
  assert.equal(answers.noticedRequest([nameless], 'mac/s1', ''), undefined);
  assert.equal(answers.noticedRequest([permission()], 'mac/s1', 'req-1')?.sessionId, 'mac/s1');
});

const asking = (labels, more = {}, requestId = 'ask-1', item = {}) => need('s1', 'questions', {
  requestId, prompt: 'Which branch?', choices: labels.map((label) => ({ label })), multiSelect: false, ...more,
}, item);

test('a choice on the notification of a question gives that answer', async () => {
  for (const [title, index] of [['dev', 0], ['main', 1]]) {
    const on = phone();
    const app = on.start([asking([' dev ', 'main', 'next'])]);
    await app.post(app.items);
    await app.press(on.button(title));
    assert.deepEqual(app.done, [['question', 'mac/s1', 'ask-1', [index]]]);
    assert.equal(waitingIn(on), 0, 'and it leaves the shade');
    app.items.length = 0;
    app.done.length = 0;
    await app.press(on.button(title) ?? { parameters: {} });
    assert.ok(app.done.every((it) => it[0] !== 'question'), 'once');
  }
});

test('a choice answers nothing and says once why, when its question is gone or has other choices', async () => {
  const now = [
    ['gone', []], ['gone', [asking(['dev', 'main'], {}, 'ask-2')]],
    ['changed', [asking(['main', 'dev'])]], ['changed', [asking(['main'])]],
    ['changed', [asking(['dev', 'main'], { multiSelect: true })]],
    ['changed', [asking(['dev', 'main'], { prompts: [{}, {}] })]], ['changed', [permission('ask-1')]],
  ];
  for (const [why, items] of now) {
    const on = phone();
    const app = on.start([asking(['dev', 'main'])]);
    app.store.known = true;
    await app.post(app.items);
    const dev = on.button('dev');
    app.items.splice(0, 1, ...items);
    await app.press(dev);
    assert.deepEqual(app.done, [['toast', why], ['open', 'mac/s1', 'entry-ask-1']]);
  }
});

test('a choice the computer did not take opens the session', async () => {
  const on = phone();
  const app = on.start([asking(['dev', 'main'])]);
  app.store.taken = false;
  await app.post(app.items);
  await app.press(on.button('main'));
  assert.deepEqual(app.done, [['question', 'mac/s1', 'ask-1', [1]], ['open', 'mac/s1', 'entry-ask-1']]);
});

test('a choice drawn before the choices changed does not give the one that took its place', async () => {
  const on = phone();
  await on.start().post([asking(['dev', 'main'])]);
  const drawn = on.button('dev');
  const app = on.start([asking(['main', 'dev'])]);
  await app.post(app.items);
  await app.press(drawn);
  assert.ok(app.done.every((it) => it[0] !== 'question'));
  app.done.length = 0;
  await app.press(on.button('dev'));
  assert.deepEqual(app.done, [['question', 'mac/s1', 'ask-1', [1]]]);
});

test('a choice opens the session while its computer is away, without saying the question is gone', async () => {
  const on = phone();
  const app = on.start([asking(['dev', 'main'], {}, 'ask-1', { hostOnline: false })]);
  await app.post(app.items);
  app.store.online = false;
  await app.press(on.button('dev'));
  assert.deepEqual(app.done, [['open', 'mac/s1', 'entry-ask-1']]);
});

const MINUTE = 60_000;
const ANSWER = [['permission', 'mac/s1', 'req-1', 'no']];

/**
 * The app with its lock on, moved by the calls the system makes: whatever is stored for the page reaches
 * it at once, and the prompt that asks who is there ends as the test says.
 */
async function lockable(timeoutMs, { waiting = permission(), enabled = true } = {}) {
  const on = phone();
  const app = on.start([waiting]);
  await app.post(app.items);
  const clock = { now: 1_000 };
  const prefs = { lockEnabled: enabled, lockTimeoutMs: timeoutMs };
  const prompt = { result: lockRules.USER_AUTH_SUCCESS, shown: 0 };
  const { ability, page } = app;
  const watched = {
    kettu_security_lock_state: (value) => { page.security = value; page.onSecurityChange(); },
    pairing: (value) => { page.pendingPairingLink = value; page.consumePairingLink(); },
    page: (value) => { page.pendingDeepLink = value; page.consumeDeepLink(); },
    press: (value) => { page.pendingNotificationAction = value; page.consumeNotificationAction(); },
  };
  const AppStorage = { setOrCreate: (key, value) => watched[key]?.(value) };
  const names = {
    ...kit, ...lockRules, AppStorage, hilog: { info() {}, warn() {} },
    preferences: { getPreferencesSync: () => ({ getSync: (key, fallback) => prefs[key] ?? fallback }) },
    systemDateTime: { getUptime: () => clock.now, TimeType: {} },
    cryptoFramework: { createRandom: () => ({ generateRandomSync: () => ({ data: new Uint8Array(16) }) }) },
    userAuth: {
      AuthTrustLevel: { ATL1: 10_000, ATL2: 20_000 }, UserAuthType: { PIN: 1, FACE: 2, FINGERPRINT: 4 },
      getAvailableStatus: () => {},
      getUserAuthInstance: () => {
        let told;
        return {
          on: (_type, callback) => { told = callback; }, off: () => {},
          start: () => { prompt.shown += 1; told.onResult({ result: prompt.result }); },
        };
      },
    },
  };
  const lock = run(strip(read('state/SecurityLockStore.ets').replace(/^export \{.*\};$/gm, '')), names, 'securityLock');
  const Page = part('pages/Index.ets', '  onSecurityChange', '  private lastDemoSeq', {});
  const Pairing = part('pages/Index.ets', '  consumePairingLink', '  private qualifyDeepLinkSessionId', {});
  Object.assign(page, {
    pendingPairingLink: '', syncActiveMainTab() {},
    onSecurityChange: Page.prototype.onSecurityChange, consumePairingLink: Pairing.prototype.consumePairingLink,
  });
  app.store.openPairingSheet = () => {};
  app.store.submitPairingLink = async (link) => { app.done.push(['pair', link]); };

  const Life = part('entryability/EntryAbility.ets', '  onNewWant(', '  onDestroy(', {
    ...names, securityLock: lock, accountSession: { completeSignIn: async () => false },
    notificationController: app.controller, refreshAccount: async () => {}, relayRegions: { setForeground() {} },
    inlineMathStore: { retryRetainedFailures() {} }, HOST_FOREGROUND_KEY: 'front', APP_INACTIVE_PRIVACY_KEY: 'veil',
  });
  const Incoming = part('entryability/EntryAbility.ets', '  private captureIncomingWant', '\n}\n', {
    ...kit, AppStorage, notificationController: app.controller,
    PENDING_PAIRING_LINK_KEY: 'pairing', PENDING_DEEP_LINK_KEY: 'page', PENDING_NOTIFICATION_ACTION_KEY: 'press',
  });
  for (const name of ['onNewWant', 'completeSignInFrom', 'onForeground', 'onBackground']) ability[name] = Life.prototype[name];
  ability.captureIncomingWant = Incoming.prototype.captureIncomingWant;
  Object.assign(ability, { captureDemoLaunch() {}, syncNetwork() {} });

  const settle = () => new Promise((rest) => setTimeout(rest, 0));
  return {
    ...app, on, lock, clock, prompt, settle,
    launch: async (want) => { lock.initialize({}); ability.captureIncomingWant(want ?? {}); ability.onForeground(); await settle(); },
    /** Leaves for `away`, and is brought back by `want`; `seen` is what was done before the app is in front. */
    back: async (away, want) => {
      ability.onBackground();
      clock.now += away;
      ability.onNewWant(want, {});
      await settle();
      const seen = [...app.done];
      ability.onForeground();
      await settle();
      return seen;
    },
    unlock: async (result = lockRules.USER_AUTH_SUCCESS) => { prompt.result = result; const outcome = await lock.unlock('Kettu'); await settle(); return outcome; },
  };
}

/** The app in use, after its owner has unlocked it. */
async function inUse(timeoutMs, more) {
  const app = await lockable(timeoutMs, more);
  await app.launch();
  await app.unlock();
  assert.equal(app.page.security.locked, false);
  return app;
}

const typed = (want, text) => ({ ...want, parameters: { ...want.parameters, key: 'kettuReplyText', data: text } });
const PAIRING = 'https://kettu.sh/pair#v=3&k=abc';
const INCOMING = [
  ['Allow', permission, (app) => app.on.button('notifActionAllowOnce'), [['permission', 'mac/s1', 'req-1', 'yes']]],
  ['Deny', permission, (app) => app.on.button('notifActionDeny'), ANSWER],
  ['a reply', question, (app) => typed(app.on.button('notifActionReply'), 'On dev'), [['question', 'mac/s1', 'ask-1', 'On dev']]],
  ['a link to a session', permission, () => ({ uri: kit.buildNotificationDeepLinkUri({ kind: 'session', hostId: 'mac', sessionId: 's1' }) }), [['open', 'mac/s1', '']]],
  ['a pairing link', permission, () => ({ uri: PAIRING }), [['pair', PAIRING]]],
];

for (const [name, waiting, wantOf, done] of INCOMING) {
  test(`${name}: the app asks for its lock first, and goes on once it is unlocked`, async () => {
    for (const [timeoutMs, away] of [[0, 0], [0, 5_000], [MINUTE, MINUTE], [MINUTE, 5 * MINUTE]]) {
      const app = await inUse(timeoutMs, { waiting: waiting() });
      assert.deepEqual(await app.back(away, wantOf(app)), [], `away for ${away}, locks after ${timeoutMs}`);
      assert.equal(app.page.security.locked, true);
      assert.deepEqual(app.done, []);
      assert.equal(await app.unlock(), 'success');
      assert.deepEqual(app.done, done);
    }
  });

  test(`${name}: nothing is done while the app stays locked`, async () => {
    for (const result of [lockRules.USER_AUTH_CANCELED, lockRules.USER_AUTH_FAIL, lockRules.USER_AUTH_LOCKED]) {
      const app = await inUse(0, { waiting: waiting() });
      await app.back(5_000, wantOf(app));
      assert.notEqual(await app.unlock(result), 'success');
      assert.equal(app.page.security.locked, true);
      assert.deepEqual(app.done, []);
      assert.equal(app.items.length, 1, 'the request still waits');
      await app.unlock();
      assert.deepEqual(app.done, done);
    }
  });

  test(`${name}: back before the time is up, it is done at once`, async () => {
    const app = await inUse(MINUTE, { waiting: waiting() });
    const shown = app.prompt.shown;
    assert.deepEqual(await app.back(MINUTE - 1, wantOf(app)), done);
    assert.equal(app.page.security.locked, false);
    assert.equal(app.prompt.shown, shown);

    const off = await lockable(0, { waiting: waiting(), enabled: false });
    await off.launch();
    assert.deepEqual(await off.back(5 * MINUTE, wantOf(off)), done, 'without a lock');
  });

  test(`${name}: an app that starts, or is locked already, waits for its unlock`, async () => {
    const cold = await lockable(MINUTE, { waiting: waiting() });
    await cold.launch(wantOf(cold));
    assert.deepEqual(cold.done, []);
    await cold.unlock();
    assert.deepEqual(cold.done, done);

    const locked = await lockable(MINUTE, { waiting: waiting() });
    await locked.launch();
    assert.deepEqual(await locked.back(1, wantOf(locked)), []);
    assert.deepEqual(locked.done, []);
    await locked.unlock();
    assert.deepEqual(locked.done, done);
  });
}

test('the app in front is not locked by what comes in', async () => {
  const app = await inUse(0);
  app.clock.now += 5 * MINUTE;
  app.ability.onNewWant(app.on.button('notifActionDeny'), {});
  await app.settle();
  assert.equal(app.page.security.locked, false);
  assert.deepEqual(app.done, ANSWER);
});

test('the time away counts on until the app is in front', async () => {
  const app = await inUse(MINUTE);
  app.ability.onBackground();
  app.clock.now += MINUTE - 1;
  app.ability.onNewWant({}, {});
  assert.equal(app.page.security.locked, false);
  app.clock.now += 1;
  app.ability.onForeground();
  assert.equal(app.page.security.locked, true);
});
