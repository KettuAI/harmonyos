import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import * as kit from '../../../kettu_kit/src/main/ets/index.ts';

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
      ...kit, ...answers, AppStorage, hilog, notificationManager: manager, canIUse: () => true,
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
      globalNeedItems: () => items,
      isHostConnected: () => store.online,
      resolvePermission: async (...args) => { done.push(['permission', ...args]); },
      submitQuestion: async (id, requestId, given) => {
        done.push(['question', id, requestId, given[0].text ?? given[0].choices]);
      },
      showToast: (text) => done.push(['says', text]),
      setSessionMuted: async (id, muted) => { if (store.online) done.push(['mute', id, muted]); return store.online; },
      draftText: (id) => drafts.get(id) ?? '', setDraft: (id, text) => drafts.set(id, text),
    };
    const Page = part('pages/Index.ets', '  private qualifyDeepLinkSessionId', '  private stepAdjacentSession', {
      ...kit, ...answers, systemTabletStrings: () => ({ notifChoiceGone: 'gone' }),
    });
    const page = Object.assign(new Page(), {
      store, security: { locked: false }, pendingDeepLink: '', pendingNotificationAction: '',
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

test('a choice answers nothing and says so once its question changed or is gone', async () => {
  const now = [
    [], [asking(['dev', 'main'], {}, 'ask-2')], [asking(['main', 'dev'])], [asking(['main'])],
    [asking(['dev', 'main'], { multiSelect: true })], [asking(['dev', 'main'], { prompts: [{}, {}] })], [permission('ask-1')],
  ];
  for (const items of now) {
    const on = phone();
    const app = on.start([asking(['dev', 'main'])]);
    await app.post(app.items);
    const dev = on.button('dev');
    app.items.splice(0, 1, ...items);
    await app.press(dev);
    assert.deepEqual(app.done, [['says', 'gone'], ['open', 'mac/s1', 'entry-ask-1']]);
  }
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
