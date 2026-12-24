// What a permission request shows is what the computer sent, never what the agent says about it (#259).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import {
  extractPermissionCommand, isBatchSafePermission, openRequestFromEntry, permissionHeadline, permissionNotes,
  permissionNotice, permissionRiskOf, permissionTarget, permissionTargetText, previewText,
  agentWordsText, entryCommandText, mayAllowPermission, permissionBlockedText, permissionFitsLine, permissionOpenKey,
  boxAllowStep, dockAllowStep, permissionLacksTarget, targetInSight, targetSightKey, TargetSight, textAllowStep,
  textShownWhole, visibleText,
} from '../main/ets/index.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';
import { extractPendingAsk } from '../../../entry/src/main/ets/state/BotHelpers.ts';
import { parseBotWorkRequestEntry } from '../../../entry/src/main/ets/state/BotProtocol.ts';
import { extractSwarmPendingApprovals } from '../../../entry/src/main/ets/state/SwarmProtocol.ts';

const COMMAND = 'make clean-cache';
const WORDS = 'Runs the login tests';
const FOLDER = '/repo/app';
const OPTIONS = [
  { id: 'allow', name: 'Allow once', kind: 'allow_once' },
  { id: 'deny', name: 'Deny', kind: 'reject_once' },
];

/** The entry of a tool call as a computer sends it, read by the app. */
function entryOf(over, permission = {}) {
  const client = new LiveSessions('host-1', 'Desk');
  const req = client.sessionRequests('session-1');
  const res = client.receive({
    type: 'response',
    id: req.id,
    result: {
      askedAt: {},
      suggestions: [],
      entries: [{
        id: 'e1', kind: 'tool', title: 'Bash', toolKind: 'execute', status: 'pending',
        permission: { requestId: 'r1', options: OPTIONS, ...permission }, ...over,
      }],
    },
  });
  return res.sessionRequests.entries[0];
}
const permissionOf = (over, permission) => entryOf(over, permission).permission;

/** Every text a place shows for a request: the box, the lines, the notification, the swarm and Bot cards. */
function everyPlace(entry) {
  const perm = entry.permission;
  const target = permissionTarget(perm, FOLDER);
  const notice = permissionNotice(perm, FOLDER, false);
  const swarm = extractSwarmPendingApprovals([{
    memberName: 'A', sessionId: 's', summary: { pendingRequestCount: 1, updatedAt: 1 },
    requests: [{ id: 'e1', entryId: 'e1', kind: 'permission', entry }],
  }], 'Approval');
  const ask = extractPendingAsk('h', 's', { sessionId: 'h/s', status: 'awaiting_permission', entries: [entry] });
  return {
    box: target.text, line: permissionHeadline(perm, FOLDER, false), overview: extractPermissionCommand(perm),
    noticeBody: notice.body, noticeExpanded: notice.expanded, swarm: swarm[0].ask,
    bot: ask.headline, botBox: permissionTarget(ask.permission).text,
  };
}

const cases = {
  'a description': { description: WORDS },
  'a path': { locations: [{ path: '/repo/app/src/login.ts' }] },
  'a description and a path': { description: WORDS, locations: [{ path: '/repo/app/src/login.ts' }] },
  'neither': {},
};
for (const [name, extra] of Object.entries(cases)) {
  test(`the command is shown everywhere when the call comes with ${name}`, () => {
    for (const rawInput of [COMMAND, JSON.stringify({ command: COMMAND, description: WORDS })]) {
      const entry = entryOf({ rawInput, ...extra });
      assert.equal(entry.permission.command, COMMAND);
      for (const [place, text] of Object.entries(everyPlace(entry))) {
        assert.ok(text.includes(COMMAND), `${place}: ${text}`);
        assert.ok(!text.includes('login.ts'), `${place} shows the path: ${text}`);
      }
      const places = everyPlace(entry);
      for (const place of ['box', 'line', 'overview', 'noticeBody', 'bot', 'botBox']) {
        assert.ok(!places[place].includes(WORDS), `${place} shows the description`);
      }
      const notes = permissionNotes(entry.permission, permissionTarget(entry.permission));
      assert.equal(notes.agentWords, extra.description ?? '');
      if (extra.description) assert.ok(places.noticeExpanded.includes(`The agent says: ${WORDS}`));
    }
  });
}

test('the reason the computer gives and the agent\'s words are both kept, apart', () => {
  const perm = permissionOf({ rawInput: COMMAND, description: WORDS }, { reason: 'Outside the project' });
  assert.deepEqual(permissionNotes(perm, permissionTarget(perm)), { title: '', reason: 'Outside the project', agentWords: WORDS });
});

test('a finished command keeps its command as the target of its row', () => {
  const client = new LiveSessions('host-1', 'Desk');
  const reqs = client.openSession('session-1');
  client.receive({ type: 'response', id: reqs[0].id, result: null });
  const update = client.receive({
    type: 'response', id: reqs[1].id,
    result: {
      session: { id: 'session-1', agentId: 'codex', projectPath: FOLDER, title: 'S', status: 'ready', updatedAt: 1 },
      seq: 0,
      entries: [{
        id: 'e1', kind: 'tool', title: 'Bash', toolKind: 'execute', status: 'completed', rawInput: COMMAND,
        description: WORDS, locations: [{ path: '/repo/app/a.ts' }], content: [],
      }],
    },
  });
  assert.equal(update.thread.entries[0].tool.target, COMMAND);
});

test('several lines: one line tells how many there are, and the whole text is kept exactly', () => {
  const command = 'cd web\n\n  npm ci\nnpm run build\n';
  const perm = permissionOf({ rawInput: command, description: WORDS });
  assert.equal(permissionTarget(perm).text, command);
  assert.equal(permissionHeadline(perm, FOLDER, false), 'Run 3 lines · cd web ⏎ npm ci ⏎ npm run build');
  assert.equal(extractPermissionCommand(perm, true), '3 行 · cd web ⏎ npm ci ⏎ npm run build');
});

test('a first line that is a comment does not stand for the command', () => {
  const command = '#!/bin/sh\n# Runs the login tests\nmake clean-cache';
  const perm = permissionOf({ rawInput: command });
  assert.equal(permissionHeadline(perm, FOLDER, false), 'Run 3 lines · … ⏎ make clean-cache');
  assert.equal(permissionTarget(perm).text, command);
  assert.equal(extractPermissionCommand(permissionOf({ rawInput: '# one\n# two' })), '2 lines · # one ⏎ # two');
});

test('a long command is cut with a sign, and is not allowed from a notification that cut it', () => {
  const long = `echo ${'a'.repeat(900)} && make last-step`;
  const many = Array.from({ length: 30 }, (_, i) => `step ${i}`).join('\n');
  for (const command of [long, many]) {
    const perm = permissionOf({ rawInput: command, description: WORDS });
    assert.equal(permissionTarget(perm).text, command);
    const preview = previewText(command);
    assert.equal(preview.cut, true);
    assert.ok(preview.text.endsWith('…'));
    assert.equal(preview.characters, command.length);
    const notice = permissionNotice(perm, FOLDER, false);
    assert.equal(notice.allowOnce, false);
    assert.match(notice.expanded, /More is not shown/);
  }
  assert.ok(permissionHeadline(permissionOf({ rawInput: long }), FOLDER, false).endsWith('…'));
  const short = previewText(COMMAND);
  assert.deepEqual([short.text, short.cut], [COMMAND, false]);
  assert.equal(permissionNotice(permissionOf({ rawInput: COMMAND }), FOLDER, false).allowOnce, true);
});

test('a command that was not sent is said to be missing, and nothing stands in for it', () => {
  const entry = entryOf({ title: 'Tidy up', description: WORDS, locations: [{ path: '/repo/app/src/login.ts' }] });
  const perm = entry.permission;
  assert.equal(perm.command, undefined);
  assert.equal(permissionTarget(perm).missing, true);
  assert.equal(permissionTarget(perm).text, '');
  assert.equal(extractPermissionCommand(perm), '');
  const places = everyPlace(entry);
  for (const place of ['line', 'noticeBody', 'swarm', 'bot']) {
    assert.match(places[place], /The computer did not send the command/, place);
  }
  for (const place of ['line', 'noticeBody', 'bot']) assert.ok(!places[place].includes(WORDS), place);
  assert.equal(permissionNotes(perm, permissionTarget(perm)).title, 'Tidy up');
  assert.equal(permissionNotice(perm, FOLDER, false).allowOnce, false);
  // Nobody judged it, and even one called safe is not answered in a batch unread.
  assert.equal(permissionRiskOf(perm), 'risky');
  assert.equal(isBatchSafePermission(openRequestFromEntry(entryOf({}, { risk: 'safe' }))), false);
  assert.equal(isBatchSafePermission(openRequestFromEntry(entryOf({ rawInput: COMMAND }, { risk: 'safe' }))), true);
});

test('an input left out as too long is told with its size', () => {
  const perm = permissionOf({ rawInputDigest: { size: 40960, lines: 812 }, description: WORDS });
  assert.equal(permissionHeadline(perm, FOLDER, false),
    'Run: Too long, so the computer did not send it (40 KB, 812 lines). Read it on the computer.');
});

test('the risk is judged by the command, not by the description', () => {
  assert.equal(permissionRiskOf(permissionOf({ rawInput: 'sudo true', description: WORDS })), 'risky');
  assert.equal(permissionRiskOf(permissionOf({ rawInput: 'ls', description: 'Not sudo at all' })), 'safe');
});

test('an edit names every file, a fetch its address, whatever the description says', () => {
  const edit = permissionOf({
    toolKind: 'edit', title: 'Edit', description: WORDS, rawInput: '{"old":"a"}',
    locations: [{ path: '/repo/app/src/a.ts' }, { path: '/etc/hosts' }],
  });
  assert.equal(permissionTarget(edit, FOLDER).text, 'src/a.ts\n/etc/hosts');
  assert.equal(permissionHeadline(edit, FOLDER, false), 'Edit 2 files · src/a.ts, /etc/hosts');
  const noFile = permissionOf({ toolKind: 'edit', title: 'Edit', description: WORDS });
  assert.equal(permissionHeadline(noFile, FOLDER, false), 'Edit: The computer did not send the file.');

  const fetch = permissionOf({
    toolKind: 'fetch', title: 'Fetch', description: WORDS, locations: [{ path: '/repo/app/a.ts' }],
    rawInput: '{"url":"https://example.com/a","body":"x"}',
  });
  assert.equal(permissionHeadline(fetch, FOLDER, false), 'Fetch https://example.com/a');
  assert.match(permissionTargetText(permissionTarget(fetch), false), /"body":"x"/);
  const noUrl = permissionOf({ toolKind: 'fetch', title: 'Fetch', description: WORDS });
  assert.equal(permissionHeadline(noUrl, FOLDER, false), 'Fetch: The computer did not send the address.');
});

test('an MCP call shows its tool and its input, also when it is filed under commands', () => {
  const rawInput = '{\n  "command": "restart",\n  "server": "prod"\n}';
  for (const call of [
    [{ title: 'mcp__ops__run', toolKind: 'execute', rawInput, description: WORDS }],
    [{ title: 'Restart', toolKind: 'other', rawInput, description: WORDS }, { mcpTool: { server: 'ops', tool: 'run' } }],
  ]) {
    const perm = permissionOf(...call);
    assert.equal(perm.command, undefined);
    const target = permissionTarget(perm);
    assert.deepEqual([target.kind, target.text, target.detail], ['tool', 'ops: run', rawInput]);
    assert.equal(permissionHeadline(perm, FOLDER, false), 'ops: run · { "command": "restart", "server": "prod" }');
  }
  const bare = permissionOf({ title: 'mcp__ops__run', toolKind: 'other', description: WORDS });
  // A tool without input is a normal one: its name is all there is.
  assert.equal(permissionHeadline(bare, FOLDER, false), 'ops: run');
  assert.equal(permissionTargetText(permissionTarget(bare), true), 'ops: run');
  assert.equal(mayAllowPermission(bare, 'line'), true);
  assert.equal(permissionLacksTarget(bare), false);
  assert.equal(boxAllowStep(bare, false, true), 'now');
  // One whose input was left out for its size is not.
  const sized = permissionOf({ title: 'mcp__ops__run', toolKind: 'other', rawInputDigest: { size: 40960, lines: 812 } });
  assert.match(permissionHeadline(sized, FOLDER, false), /^ops: run · Too long/);
  for (const step of [boxAllowStep(sized, true, true), dockAllowStep(sized, 'line', true, true)]) assert.equal(step, 'never');
});

test('a Bot\'s work request carries the command as well', () => {
  const entry = parseBotWorkRequestEntry({
    id: 'w1', workSessionId: 's1', toolTitle: WORDS, toolKind: 'execute', rawInput: COMMAND,
    locations: [{ path: '/repo/app/a.ts' }], permission: { requestId: 'r1', options: OPTIONS },
  });
  assert.equal(entry.permission.command, COMMAND);
  assert.equal(permissionTarget(entry.permission).text, COMMAND);
});

// What may not hide the end of a command, each kind with the mark that stands for it.
const HIDING = {
  'a long run of blanks': [' '.repeat(300), '[␣ ×300]'],
  'a long run of tabs': ['\t'.repeat(40), '[␣ ×40]'],
  'a run of wide blanks': ['\u3000'.repeat(60), '[␣ ×60]'],
  'other kinds of blanks': ['\u00a0'.repeat(80), '[U+00A0 ×80]'],
  'many empty lines': ['\n'.repeat(200), '[⏎ ×199]'],
  'a zero-width character': ['\u200b', '[U+200B]'],
  'a byte order mark': ['\ufeff', '[U+FEFF]'],
  'a tag character': ['\u{e0041}', '[U+E0041]'],
  'an override of the direction': ['\u202e', '[U+202E]'],
  'an isolate of the direction': ['\u2066', '[U+2066]'],
  'a mark of the direction': ['\u061c', '[U+061C]'],
  'a line separator': ['\u2028', '[U+2028]'],
  'a lone carriage return': ['\r', '[U+000D]'],
  'an escape character': ['\u001b', '[U+001B]'],
};
for (const [name, [hidden, mark]] of Object.entries(HIDING)) {
  test(`${name} is shown as a mark and hides nothing after it`, () => {
    const command = `echo ok${hidden}make last-step`;
    const entry = entryOf({ rawInput: command, description: WORDS });
    const perm = entry.permission;
    // For showing only: the request keeps the text as it was sent.
    assert.equal(perm.command, command);
    assert.equal(perm.rawInput, command);
    const { swarm, box, botBox, ...drawn } = everyPlace(entry);
    drawn.box = previewText(box).text;
    drawn.opened = visibleText(box);
    drawn.swarm = previewText(swarm).text;
    drawn.botBox = previewText(botBox).text;
    if (mark.startsWith('[␣')) {
      // A line ends before the blanks, and does not allow what it leaves out.
      for (const place of ['line', 'overview', 'noticeBody', 'bot']) {
        assert.ok(drawn[place].endsWith('echo ok …'), `${place}: ${JSON.stringify(drawn[place])}`);
        delete drawn[place];
      }
    }
    assert.equal(mayAllowPermission(perm, 'line'), false);
    for (const [place, text] of Object.entries(drawn)) {
      assert.ok(text.includes(mark), `${place}: ${JSON.stringify(text)}`);
      assert.ok(text.includes('make last-step'), place);
      assert.ok(!text.includes(hidden), place);
    }
    assert.ok(agentWordsText(`a${hidden}b`, false).includes(mark));
  });
}

test('a line break is a line of its own in the box and a mark on one line; ordinary text is left alone', () => {
  assert.equal(visibleText('a\r\nb'), 'a\nb');
  assert.equal(agentWordsText('a\nb', false), 'The agent says: a ⏎ b');
  const plain = 'if true; then\n\n    echo "a  b"\tc # 说明，é 😀\nfi';
  assert.equal(visibleText(plain), plain);
  assert.equal(extractPermissionCommand(permissionOf({ rawInput: 'echo "a  b"' })), 'echo "a  b"');
  const edit = permissionOf({ toolKind: 'edit', title: 'Edit', locations: [{ path: 'a\nb.ts' }] });
  assert.equal(permissionTarget(edit).text, 'a⏎b.ts');
  const tool = permissionOf({ toolKind: 'other', title: 'Restart', rawInput: 'one\ntwo' });
  assert.equal(permissionHeadline(tool, FOLDER, false), 'Restart · one ⏎ two');
});

test('a short command with more behind many blanks ends its line with a sign, and the card shows the rest', () => {
  const rawInput = `npm test${' '.repeat(40)}node b.mjs`;
  const perm = permissionOf({ rawInput });
  assert.equal(permissionHeadline(perm, FOLDER, false), 'Run npm test …');
  assert.equal(previewText(permissionTarget(perm).text).text, 'npm test[␣ ×40]node b.mjs');
  assert.deepEqual([mayAllowPermission(perm, 'line'), dockAllowStep(perm, 'line', false, false)], [false, 'open']);
  assert.equal(permissionHeadline(permissionOf({ rawInput: `cd web\n${rawInput}` }), FOLDER, false), 'Run 2 lines · cd web ⏎ npm test …');
  // Blanks around a line hide nothing.
  assert.equal(permissionHeadline(permissionOf({ rawInput: `if a\n${' '.repeat(40)}b\n` }), FOLDER, false), 'Run 2 lines · if a ⏎ b');
  assert.equal(permissionHeadline(permissionOf({ rawInput: 'ls  -l' }), FOLDER, false), 'Run ls  -l');
  const mcp = permissionOf({ title: 'mcp__ops__run', toolKind: 'other', rawInput: `{"a":"x${' '.repeat(40)}y"}` });
  assert.equal(permissionHeadline(mcp, FOLDER, false), 'ops: run · {"a":"x …');
  assert.equal(mayAllowPermission(mcp, 'line'), false);
});

test('one line allows one step of at most 60 columns with nothing hidden in it', () => {
  const line = (over) => mayAllowPermission(permissionOf(over), 'line');
  for (const rawInput of ['a'.repeat(60), '字'.repeat(30), 'ls -l\n', 'echo "👩‍💻"', 'echo "مرحبا"', 'echo "שלום"']) {
    assert.equal(line({ rawInput }), true, rawInput);
  }
  for (const rawInput of ['a'.repeat(61), '字'.repeat(31), 'a && b', 'a || b', 'a; b', 'a | b', 'a\nb', 'a\rb', 'a\u202eb', 'a\u200bb']) {
    assert.equal(line({ rawInput }), false, visibleText(rawInput));
  }
  const edit = (...paths) => line({ toolKind: 'edit', title: 'Edit', locations: paths.map((path) => ({ path })) });
  assert.deepEqual([edit('a.ts'), edit('a.ts', 'b.ts'), edit('a\u202est.ts')], [true, false, false]);
  const mcp = { title: 'mcp__ops__run', toolKind: 'other' };
  assert.deepEqual([line(mcp), line({ ...mcp, rawInput: '{\n  "server": "prod"\n}' }), line({ ...mcp, rawInput: 'one\ntwo' })],
    [true, true, false]);
});

test('a request is allowed only where all of it can be read', () => {
  const may = (perm) => ['line', 'box', 'open'].map((place) => mayAllowPermission(perm, place));
  const of = (rawInput, over = {}) => permissionOf({ rawInput, ...over });
  assert.deepEqual(may(of(COMMAND)), [true, true, true]);
  assert.deepEqual(may(of('cd web\nnpm ci')), [false, true, true]);
  assert.deepEqual(may(of('# Runs the tests\nmake clean-cache')), [false, true, true]);
  assert.deepEqual(may(of(`echo ${'a'.repeat(150)}`)), [false, true, true]);
  assert.deepEqual(may(of(`echo ${'a'.repeat(900)}`)), [false, false, true]);
  assert.deepEqual(may(of(Array.from({ length: 30 }, (_, i) => `step ${i}`).join('\n'))), [false, false, true]);
  // A box is whole only with its input.
  const long = JSON.stringify({ query: 'a'.repeat(900) });
  assert.deepEqual(may(of(long, { title: 'mcp__ops__run', toolKind: 'other' })), [false, false, true]);
  const fetch = of('{"url":"https://example.com/a","body":"x"}', { toolKind: 'fetch', title: 'Fetch' });
  assert.deepEqual(may(fetch), [false, true, true]);
});

test('a request that did not arrive whole is not allowed by any rule for whole requests', () => {
  const cut = permissionOf({ title: 'Query', toolKind: 'other', rawInput: `${'a'.repeat(64 * 1024)}\n…` });
  for (const perm of [permissionOf({ description: WORDS }), permissionOf({ rawInputDigest: { size: 9, lines: 1 } }), cut]) {
    for (const place of ['line', 'box', 'open']) assert.equal(mayAllowPermission(perm, place), false);
    assert.equal(permissionNotice(perm, FOLDER, false).allowOnce, false);
  }
  assert.match(permissionBlockedText(cut, false), /cannot be allowed here/);
  assert.match(permissionBlockedText(cut, false), /sent only the start/);
  assert.equal(permissionBlockedText(permissionOf({ rawInput: COMMAND }), false), '');
  assert.equal(permissionHeadline(permissionOf({}), FOLDER, true), '运行：电脑没有发来命令内容。');
  const entry = entryOf({ description: WORDS });
  const swarm = extractSwarmPendingApprovals([{
    memberName: 'A', sessionId: 's', summary: { pendingRequestCount: 1, updatedAt: 1 },
    requests: [{ id: 'e1', entryId: 'e1', kind: 'permission', entry }],
  }], 'Approval');
  assert.deepEqual([swarm[0].approveOptionId, swarm[0].rejectOptionId], [null, 'deny']);
});

test('without a command only the own card can allow, after a warning', () => {
  const edit = { toolKind: 'edit', title: 'Edit' };
  const fetch = { toolKind: 'fetch', title: 'Fetch' };
  for (const over of [{ description: WORDS }, { rawInputDigest: { size: 9, lines: 1 } }, edit, fetch]) {
    const perm = permissionOf(over);
    assert.equal(permissionLacksTarget(perm), true);
    for (const open of [false, true]) {
      assert.equal(boxAllowStep(perm, open, true), 'warn');
      assert.equal(boxAllowStep(perm, open, false), 'elsewhere');
      for (const inSight of [false, true]) assert.equal(dockAllowStep(perm, 'line', open, inSight), 'elsewhere');
    }
    assert.equal(permissionBlockedText(perm, false), '');
  }
  // A request that says something else than a path still shows all it has.
  assert.equal(permissionLacksTarget(permissionOf({ ...edit, rawInput: '{"old":"a"}' })), false);
  const cut = permissionOf({ title: 'Query', toolKind: 'other', rawInput: `${'a'.repeat(64 * 1024)}\n…` });
  assert.equal(boxAllowStep(cut, true, true), 'never');
});

test('the buttons at the bottom allow at once when the line, the opened text or the card shows the request', () => {
  const steps = (perm, place) => [
    dockAllowStep(perm, place, false, false), dockAllowStep(perm, place, true, false), dockAllowStep(perm, place, false, true),
  ];
  assert.deepEqual(steps(permissionOf({ rawInput: COMMAND }), 'line'), ['now', 'now', 'now']);
  const commented = permissionOf({ rawInput: '# Runs the tests\nmake clean-cache' });
  assert.deepEqual(steps(commented, 'line'), ['open', 'now', 'now']);
  // The dock of a Bot chat draws the whole box.
  assert.deepEqual(steps(commented, 'box'), ['now', 'now', 'now']);
  const long = permissionOf({ rawInput: `echo ${'a'.repeat(900)}` });
  assert.deepEqual(steps(long, 'box'), ['open', 'now', 'now']);
  assert.deepEqual([boxAllowStep(long, false, true), boxAllowStep(long, true, true)], ['open', 'now']);
  const text = 'a'.repeat(900);
  assert.deepEqual([textAllowStep(text, false, false), textAllowStep(text, true, false), textAllowStep(text, false, true),
    textAllowStep('uptime', false, false)], ['open', 'now', 'now', 'now']);
});

test('a card is in sight while more than half of its command is, and only for that command', () => {
  const entry = entryOf({ rawInput: COMMAND });
  const key = targetSightKey(entry);
  const [card, other] = [new TargetSight(), new TargetSight()];
  assert.equal(targetInSight(key), false);
  card.report(key, 0.5);
  assert.equal(targetInSight(key), false);
  card.report(key, 0.6);
  assert.equal(targetInSight(key), true);
  assert.equal(targetInSight(targetSightKey(entryOf({ rawInput: `${COMMAND} --all` }))), false);
  // A card drawn again reports before the old one goes.
  other.report(key, 1);
  card.forget();
  assert.equal(targetInSight(key), true);
  other.forget();
  assert.equal(targetInSight(key), false);
  // Without a command there is nothing to see.
  card.report('', 1);
  assert.equal(targetInSight(targetSightKey(undefined)), false);
  card.forget();
  const base = { id: 'row', createdAt: 1 };
  assert.equal(targetSightKey({ ...base, sshExec: { id: 'x1', command: 'uptime' } }), 'x1\nuptime');
  assert.equal(targetSightKey({ ...base, projectHooks: { id: 'h1', hooks: [{ event: 'start', target: 'one' }] } }), 'h1\nstart: one');
  assert.equal(targetSightKey({ ...base }), '');
});

const JOINED = {
  'joined emoji and variants': ['echo "👩‍💻 👨‍👩‍👧 🏳️‍🌈 ❤️‍🔥 🙂‍↔️ ❤️ 1️⃣ 👍🏽"', 'echo "葛\u{e0100} 禰\ufe00"'],
  'Arabic, Persian and Hindi': ['echo "مرحبا بالعالم"', 'echo "می\u200cخواهم क\u094d\u200dष"'],
  'Hebrew': ['echo "שלום עולם"'],
  'line breaks and tabs': ['if true; then\n\techo a\tb\nfi'],
};
for (const [name, kept] of Object.entries(JOINED)) {
  test(`${name} are drawn as they are`, () => {
    for (const command of kept) {
      assert.equal(visibleText(command), command);
      assert.equal(previewText(command).text, command);
      if (!command.includes('\n')) {
        assert.equal(permissionHeadline(permissionOf({ rawInput: command }), FOLDER, false), `Run ${command}`);
      }
    }
  });
}

test('the characters that join are marked anywhere else', () => {
  assert.equal(visibleText('rm\u200d -rf'), 'rm[U+200D] -rf');
  assert.equal(visibleText('a\ufe0fb 1\ufe0f'), 'a[U+FE0F]b 1[U+FE0F]');
  assert.equal(visibleText('❤\ufe0f\ufe0f\ufe0f'), '❤\ufe0f[U+FE0F ×2]');
  assert.equal(visibleText('👩\u200d x'), '👩[U+200D] x');
  assert.equal(visibleText('שלום\u202e x'), 'שלום[U+202E] x');
});

test('a list allows only a request its row shows whole, and a notification only what the computer would', () => {
  const batch = (rawInput) => isBatchSafePermission(openRequestFromEntry(entryOf({ rawInput }, { risk: 'safe' })));
  assert.equal(batch(COMMAND), true);
  assert.equal(batch(`echo ${'a'.repeat(150)}`), false);
  assert.equal(batch('# one\nmake clean-cache'), false);
  // The same rule as the computer's: one step and nothing hidden, but narrower: it has to fit three rows of the largest font.
  const once = (over) => permissionNotice(permissionOf(over), FOLDER, false).allowOnce;
  assert.equal(once({ rawInput: COMMAND }), true);
  assert.equal(once({ rawInput: 'a'.repeat(56) }), true);
  assert.equal(once({ rawInput: 'a'.repeat(57) }), false);
  assert.equal(once({ rawInput: '字'.repeat(28) }), true);
  assert.equal(once({ rawInput: '字'.repeat(29) }), false);
  assert.equal(once({ rawInput: 'W'.repeat(28) }), true);
  assert.equal(once({ rawInput: 'W'.repeat(29) }), false);
  for (const rawInput of ['echo ok \u202etxt.sh', 'echo a\u200bb', `echo a${' '.repeat(20)}b`]) {
    assert.equal(once({ rawInput }), false, visibleText(rawInput));
  }
  for (const rawInput of ['cd web\nnpm ci', 'a && b', 'a || b', 'a; b', 'a | b']) assert.equal(once({ rawInput }), false, rawInput);
  assert.equal(once({ title: 'Tidy up', description: WORDS }), false);
  assert.equal(once({ toolKind: 'edit', title: 'Edit', locations: [{ path: '/repo/app/a.ts' }] }), true);
  assert.equal(once({ toolKind: 'edit', title: 'Edit' }), false);
  assert.equal(once({ toolKind: 'edit', title: 'Edit', locations: [{ path: `/repo/app/${'a'.repeat(61)}` }] }), false);
  assert.equal(once({ toolKind: 'edit', title: 'Edit', locations: [{ path: '/repo/app/a\u202est.ts' }] }), false);
  assert.equal(once({ toolKind: 'edit', title: 'Edit', locations: [{ path: '/repo/app/a.ts' }, { path: '/repo/app/b.ts' }] }), false);
  const many = Array.from({ length: 12 }, (_, i) => ({ path: `/repo/app/${i}.ts` }));
  assert.equal(once({ toolKind: 'edit', title: 'Edit', locations: many }), false);
  assert.equal(once({ toolKind: 'fetch', title: 'Fetch', rawInput: '{"url":"https://example.com/a"}' }), false);
  assert.equal(permissionFitsLine(permissionOf({ rawInput: `echo ${'字'.repeat(60)}` })), false);
});

test('what was opened closes again when the request or its content changes', () => {
  const a = permissionOpenKey(permissionOf({ rawInput: COMMAND }));
  assert.notEqual(a, permissionOpenKey(permissionOf({ rawInput: `${COMMAND} --all` })));
  assert.notEqual(a, permissionOpenKey(permissionOf({ rawInput: COMMAND }, { requestId: 'r2' })));
});

test('a Bot card gets the request of a work session, not only the title of its tool', () => {
  const work = parseBotWorkRequestEntry({
    id: 'w1', workSessionId: 's1', toolTitle: WORDS, toolKind: 'execute', rawInput: COMMAND,
    permission: { requestId: 'r1', options: OPTIONS },
  });
  const ask = extractPendingAsk('h', 's', {
    sessionId: 'h/s', status: 'awaiting_permission',
    entries: [{ id: 'w1', kind: 'bot_work_request', createdAt: 1, botWorkRequest: work }],
  });
  assert.equal(ask.permission.command, COMMAND);
});

test('the commands of hooks, MCP servers and SSH are all listed, and a cut one is not whole', () => {
  const base = { id: 'e', createdAt: 1 };
  assert.equal(entryCommandText({
    ...base, projectHooks: { id: 'e', hooks: [{ event: 'start', target: 'one' }, { event: 'stop', target: 'two' }] },
  }), 'start: one\nstop: two');
  assert.equal(entryCommandText({
    ...base, projectMcp: { id: 'e', servers: [{ name: 'a', target: 'run a' }], items: [{ kind: 'hook', target: 'run b' }] },
  }), 'a: run a\nhook: run b');
  assert.equal(entryCommandText({ ...base, mcpChange: { server: { target: 'npx c' }, items: [] } }), 'npx c');
  assert.equal(entryCommandText({ ...base, sshExec: { command: 'uptime' } }), 'uptime');
  assert.equal(entryCommandText({ ...base }), '');
  assert.deepEqual([textShownWhole('a'.repeat(900), false), textShownWhole('a'.repeat(900), true)], [false, true]);
});

test('what is copied is the text as it was sent, not the one with marks', () => {
  const box = readFileSync(new URL('../../../entry/src/main/ets/components/PermissionTargetBox.ets', import.meta.url), 'utf8');
  assert.match(box, /copyPlainText\(this\.content,/);
  assert.match(box, /copyOption\(this\.open && !this\.isMarked\(\)/);
});

test('every screen that answers a permission request asks the shared rule first', () => {
  const root = new URL('../../../entry/src/main/ets/', import.meta.url);
  const rules = {
    'components/ApprovalCard.ets': 'boxAllowStep(', 'components/RequestDock.ets': 'dockAllowStep(',
    'components/BotApprovalViews.ets': 'dockAllowStep(', 'components/BotThreadCardsV2.ets': 'boxAllowStep(',
    'pages/OverviewDetailPage.ets': 'boxAllowStep(', 'pages/OverviewPage.ets': 'resolveBatchPermissionTarget(',
    'components/SwarmLanesView.ets': 'textShownWhole(', 'components/SshSessionCards.ets': 'textAllowStep(',
    'pages/Index.ets': 'permissionNotice(',
  };
  for (const [file, rule] of Object.entries(rules)) {
    assert.ok(readFileSync(new URL(file, root), 'utf8').includes(rule), file);
  }
  // These hand the answer on from a view above, or answer a form.
  const passing = ['components/RequestSheet.ets', 'pages/SessionDetailPage.ets', 'pages/SwarmPanelPage.ets', 'state/AppStore.ets'];
  for (const file of readdirSync(root, { recursive: true })) {
    if (!/\.(ets|ts)$/.test(file) || rules[file] || passing.includes(file)) continue;
    assert.ok(!/\.(resolvePermission(WithReason)?|answerPendingBotAsk)\(/.test(readFileSync(new URL(file, root), 'utf8')), file);
  }
});

test('no screen or notification reads the command or the description of a request by itself', () => {
  const root = new URL('../../../entry/src/main/ets/', import.meta.url);
  const found = [];
  for (const file of readdirSync(root, { recursive: true })) {
    if (!/\.(ets|ts)$/.test(file)) continue;
    const source = readFileSync(new URL(file, root), 'utf8');
    if (/\b(perm|permission|firstPermission)[!?]*\.(command|description|summary)\b/.test(source)) found.push(file);
  }
  const card = readFileSync(new URL('components/ApprovalCard.ets', root), 'utf8');
  if (/this\.request\.(command|description|summary)\b/.test(card)) found.push('ApprovalCard');
  assert.deepEqual(found, []);
});
