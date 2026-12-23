import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

import * as kit from '../../../kettu_kit/src/main/ets/index.ts';
import { localNotificationKinds, NoticeGate, WaitingLedger } from '../main/ets/state/LocalNotices.ts';

const source = path => stripTypeScriptTypes(readFileSync(new URL(`../main/ets/${path}`, import.meta.url), 'utf8'))
  .replace(/^import[\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');

const choices = (changes = {}) => ({
  permission: true, turnEnded: true, errors: true, routines: true, onlyAway: true, details: true, muted: [], ...changes,
});
const states = (changes, host = 'mac') => ({ [host]: { choices: choices(changes), hasTarget: false, signedIn: false } });
const gateOf = (changes, bots) => new NoticeGate(states(changes), new Set(['mac']), bots);
const need = (id, more = {}) => ({
  id: `mac/${id}`, kind: 'session', hostId: 'mac', hostName: 'Mac', hostPlatform: 'darwin', hostOnline: true, askedAt: 1,
  title: id, sessionId: `mac/${id.split('::')[0]}`, folder: '', projectName: '', agentIds: [], ...more,
});

function controllerFixture() {
  const shown = new Map();
  const published = [];
  const f = { shown, published, badge: 0, granted: true };
  const deps = {
    ...kit, WaitingLedger,
    canIUse: () => true,
    preferences: { getPreferencesSync: () => ({ getSync: (_key, fallback) => fallback, putSync() {}, async flush() {} }) },
    hilog: { info() {}, warn() {} },
    AppStorage: { setOrCreate() {} },
    themeSoundPlayer: { async playScenario(scenario) { f.sound = scenario; return true; } },
    wantAgent: { getWantAgent: async info => info, OperationType: {}, WantAgentFlags: {} },
    notificationManager: {
      SlotType: {}, ContentType: {}, async isNotificationEnabled() { return f.granted; }, async addSlot() {},
      // The system adds what a notification counts for to the app's number, and takes it off again with it.
      async publish(request) {
        await this.cancel(request.id);
        shown.set(request.id, request);
        published.push(request);
        f.badge += request.badgeNumber ?? 0;
      },
      async cancel(id) {
        f.badge -= shown.get(id)?.badgeNumber ?? 0;
        shown.delete(id);
      },
      async setBadgeNumber(count) { f.badge = count; },
    },
    systemTabletStrings: new Function(source('theme/SystemTabletStrings.ets') + '\nreturn systemTabletStrings;')(),
  };
  f.controller = new Function(...Object.keys(deps),
    source('state/NotificationController.ets') + '\nreturn notificationController;')(...Object.values(deps));
  f.controller.initialize({});
  f.controller.enabled = true;
  f.sync = (items, gate, foreground = false) => f.controller.syncWaitingItems(items, gate, 0, foreground, 'en');
  f.titles = () => [...shown.values()].map(one => (one.content.normal ?? one.content.longText).title).sort();
  f.summary = () => shown.get(900001)?.content.normal;
  return f;
}

test('a muted session sends nothing of any kind, by its id with or without the computer', () => {
  const gate = gateOf({ muted: ['one'] });
  for (const kind of ['permission', 'turnEnded', 'errors', 'routines', 'tasks']) {
    assert.equal(gate.verdict('mac', kind, 'mac/one'), 'quiet');
    assert.equal(gate.verdict('mac', kind, 'one'), 'quiet');
    assert.equal(gate.verdict('mac', kind, 'mac/two'), 'send');
  }
  assert.equal(gate.verdict('linux', 'permission', 'linux/one'), 'unknown');
  assert.equal(new NoticeGate({}, new Set(['old'])).verdict('old', 'permission', 'old/one'), 'send');
});

test('a kind turned off for a computer is quiet, and one an older computer leaves out is not', () => {
  const gate = gateOf({ turnEnded: false, tasks: false });
  assert.equal(gate.verdict('mac', 'turnEnded'), 'quiet');
  assert.equal(gate.verdict('mac', 'errors'), 'send');
  assert.equal(gate.verdict('mac', 'device'), 'send');
  assert.equal(gate.forNeed(need('t', { kind: 'task', sessionId: undefined })), 'quiet');
  assert.deepEqual(localNotificationKinds(choices({ planLimits: true, updates: true, device: true })),
    ['permission', 'turnEnded', 'errors', 'routines', 'device']);
});

test("a Bot's own switches keep its chats and its work on another computer quiet", () => {
  const gate = gateOf({}, [{ id: 'fox', hostId: 'home', notify: { waiting: false, done: true, failed: false } }]);
  assert.equal(gate.forNeed(need('work', { kind: 'bot_work', botId: 'fox', botHomeHostId: 'home' })), 'quiet');
  assert.equal(gate.forNeed(need('chat', { session: { bot: { botId: 'fox', role: 'main', homeHostId: 'home' } } })), 'quiet');
  assert.equal(gate.forNeed(need('other', { kind: 'bot_work', botId: 'owl', botHomeHostId: 'home' })), 'send');
  const ref = { botId: 'fox', role: 'work', homeHostId: 'home' };
  assert.deepEqual(['waiting', 'done', 'failed'].map(moment => gate.botQuiet('mac', ref, moment)), [true, false, true]);
});

test('a session passed over stays so while its item turns into its requests and back', () => {
  const ledger = new WaitingLedger();
  const muted = gateOf({ muted: ['one'] });
  const open = gateOf({});
  const passed = items => ledger.sort(items, open).filter(item => ledger.isPassed(item)).map(item => item.id);
  assert.deepEqual(ledger.sort([need('one')], muted), []);
  assert.deepEqual(passed([need('one::a')]), ['mac/one::a']);
  assert.deepEqual(passed([need('one::a'), need('one::b')]), ['mac/one::a']);
  assert.deepEqual(passed([need('one')]), ['mac/one']);
  assert.deepEqual(passed([need('one::a'), need('one::b')]), ['mac/one::a']);
  // Answered: what is asked after that is new.
  assert.deepEqual(passed([]), []);
  assert.deepEqual(passed([need('one')]), []);
});

test('muted sessions neither notify nor count nor give the summary its name', async () => {
  const f = controllerFixture();
  await f.sync([need('muted'), need('loud')], gateOf({ muted: ['muted'] }));
  assert.deepEqual(f.titles(), ['1 need you', 'loud']);
  assert.equal(f.badge, 1);
  assert.match(f.summary().text, /^loud/);
  await f.sync([need('muted')], gateOf({ muted: ['muted'] }));
  assert.deepEqual([f.titles(), f.badge], [[], 0]);
});

test('unmuting sends nothing old, and the next request notifies', async () => {
  const f = controllerFixture();
  await f.sync([need('one::a')], gateOf({ muted: ['one'] }));
  await f.sync([need('one::a')], gateOf({}));
  assert.deepEqual(f.titles(), ['1 need you']);
  await f.sync([need('one::a'), need('one::b')], gateOf({}));
  assert.deepEqual(f.titles(), ['2 need you', 'one::b']);
});

test('muting a session takes back what it had sent', async () => {
  const f = controllerFixture();
  await f.sync([need('one')], gateOf({}));
  assert.deepEqual(f.titles(), ['1 need you', 'one']);
  await f.sync([need('one')], gateOf({ muted: ['one'] }));
  assert.deepEqual(f.titles(), []);
});

test("turning this device's switch on again sends nothing old", async () => {
  const f = controllerFixture();
  f.controller.setRequestsEnabled(false);
  await f.sync([need('one')], gateOf({}), true);
  f.controller.setRequestsEnabled(true);
  await f.sync([need('one')], gateOf({}), true);
  assert.deepEqual(f.titles(), []);
  await f.sync([need('one'), need('two')], gateOf({}), true);
  assert.deepEqual(f.titles(), ['two']);
});

test('what waits on a computer that has not said its choices is held, not dropped', async () => {
  const f = controllerFixture();
  await f.sync([need('one')], new NoticeGate({}, new Set()));
  assert.deepEqual(f.titles(), []);
  await f.sync([need('one')], gateOf({}));
  assert.deepEqual(f.titles(), ['1 need you', 'one']);
});

test('a computer that keeps details out has its titles and text left out', async () => {
  const f = controllerFixture();
  await f.sync([need('secret plan')], gateOf({ details: false }));
  await f.controller.publishTurnEvent({ hostId: 'mac', hostName: 'Mac', sessionId: 'mac/s', sessionTitle: 'secret title',
    summaryText: 'secret text', isError: false, details: false }, 'en');
  assert.equal(f.published.length, 3);
  assert.doesNotMatch(JSON.stringify(f.published.map(one => one.content)), /secret/);
  // An ended turn does not wait for an answer.
  assert.match(f.published[2].content.normal.text, /^Turn finished/);
});

test('the number on the icon is what waits, whatever is shown, muted, opened or answered', async () => {
  const f = controllerFixture();
  await f.sync([need('one'), need('two')], gateOf({}));
  assert.equal(f.badge, 2);
  await f.sync([need('one'), need('two')], gateOf({}));
  assert.equal(f.badge, 2);
  await f.sync([need('one'), need('two')], gateOf({ muted: ['two'] }));
  assert.equal(f.badge, 1);
  // Opened: its notification goes, and it still waits.
  await f.controller.cancelForSession('mac/one');
  assert.equal(f.badge, 1);
  await f.sync([], gateOf({}));
  assert.equal(f.badge, 0);
});

test('launching does not wait for the system to say whether Kettu may notify', async () => {
  const f = controllerFixture();
  f.controller.enabled = false;
  await f.sync([need('one')], gateOf({}));
  assert.deepEqual(f.titles(), []);
  await f.controller.refreshPermission();
  await new Promise(resolve => setTimeout(resolve, 5));
  assert.deepEqual(f.titles(), ['1 need you', 'one']);
});

test("a Bot's own switches keep the sounds of its sessions quiet", () => {
  const f = controllerFixture();
  const gate = gateOf({}, [{ id: 'fox', hostId: 'mac', notify: { waiting: false, done: true, failed: false } }]);
  const heard = (scenario, bot) => f.controller.handleHostSoundEvent('host:sound', { scenario, sessionId: 'one' }, 'mac', gate, bot);
  const fox = { botId: 'fox', role: 'main' };
  assert.deepEqual(['approval', 'bot', 'turnEnded', 'error'].map(scenario => heard(scenario, fox)), [false, true, true, false]);
  assert.deepEqual(['approval', 'error'].map(scenario => heard(scenario, undefined)), [true, true]);
});

test('sounds a computer asks for follow the same choices', () => {
  const f = controllerFixture();
  const event = { type: 'host:attention', kind: 'permission', sessionId: 'one' };
  assert.equal(f.controller.handleHostSoundEvent('host:attention', event, 'mac', gateOf({ muted: ['one'] })), false);
  assert.equal(f.controller.handleHostSoundEvent('host:attention', event, 'mac', gateOf({ permission: false })), false);
  assert.equal(f.sound, undefined);
  assert.equal(f.controller.handleHostSoundEvent('host:attention', event, 'mac', gateOf({})), true);
  assert.equal(f.sound, 'approval');
});
