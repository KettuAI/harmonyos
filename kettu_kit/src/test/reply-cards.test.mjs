import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { ReplyCard } from '../main/ets/model/ReplyCard.ts';
import { parseCodeFence } from '../main/ets/model/MarkdownLinks.ts';
import { parseMarkdown } from '../main/ets/model/Markdown.ts';
import { ConversationRows } from '../main/ets/model/Conversation.ts';
import {
  buildConversationExportJson,
  buildConversationExportMarkdown,
  buildDelegateCarriedContext,
  findInLoadedEntries,
} from '../main/ets/model/SessionMenuModel.ts';
import { extractLastAgentMessage } from '../main/ets/model/OverviewInboxModel.ts';
import { summarizeSessionReply } from '../main/ets/model/SessionSanitizer.ts';

const samples = JSON.parse(
  readFileSync(new URL('./vectors/reply-cards.json', import.meta.url), 'utf8'),
);

test('reads each card as the desktop does, whole and while it is written (210 samples)', () => {
  assert.equal(samples.cards.length, 210);
  for (let i = 0; i < samples.cards.length; i++) {
    const card = samples.cards[i];
    const read = ReplyCard.parse(ReplyCard.nameOf(card.name), card.source, card.done);
    assert.equal(
      read.markdown(),
      card.plain,
      `card[${i}] ${card.name}, done=${card.done}:\n${card.source}`,
    );
  }
});

test('takes the cards out of a reply and leaves other fences alone (28 replies)', () => {
  assert.equal(samples.replies.length, 28);
  for (let i = 0; i < samples.replies.length; i++) {
    const reply = samples.replies[i];
    assert.equal(
      ReplyCard.plain(reply.markdown),
      reply.plain,
      `reply[${i}]:\n${reply.markdown}`,
    );
  }
});

test('parseCodeFence extracts card name only for ui fences', () => {
  assert.equal(parseCodeFence('ui chart').card, 'chart');
  assert.equal(parseCodeFence('UI someone/gantt').card, 'someone/gantt');
  assert.equal(parseCodeFence('ui').card, 'table');
  assert.equal(parseCodeFence('ts title="a.ts"').card, undefined);
  assert.equal(parseCodeFence('uikit').card, undefined);
});

test('parseMarkdown treats a ui block inside an outer code fence as code', () => {
  const md = [
    '````markdown',
    '```ui chart',
    'title: Nested',
    '| A | B |',
    '|---|---|',
    '| 1 | 2 |',
    '```',
    '````',
  ].join('\n');
  const blocks = parseMarkdown(md);
  assert.equal(blocks.length, 1);
  assert.equal(blocks[0].kind, 'code');
  assert.equal(blocks[0].language, 'markdown');
  assert.ok(blocks[0].code?.includes('```ui chart'));
});

test('parseMarkdown renders chart, code, draft, app, task-list, single-col, and unknown cards without ui source', () => {
  // Chart with settings and note
  const chartBlocks = parseMarkdown([
    '```ui chart',
    'title: Requests per day',
    'kind: bar',
    'unit: k',
    '| Day | Requests |',
    '|---|---|',
    '| Mon | 12 |',
    '| Tue | 18 |',
    'note: Last seven days',
    '```',
  ].join('\n'));
  assert.deepEqual(chartBlocks.map((b) => b.kind), ['paragraph', 'table', 'card_note']);
  assert.equal(chartBlocks[0].spans[0].text, 'Requests per day');
  assert.equal(chartBlocks[0].spans[0].style, 'strong');
  assert.equal(chartBlocks[1].rows?.length, 3);
  assert.equal(chartBlocks[2].spans[0].text, 'Last seven days');

  // App card shows title + card_on_computer (and no HTML source)
  const appBlocks = parseMarkdown([
    '```ui app',
    'title: Token bucket',
    '<button>Send</button>',
    '```',
  ].join('\n'));
  assert.deepEqual(appBlocks.map((b) => b.kind), ['paragraph', 'card_on_computer']);
  assert.equal(appBlocks[0].spans[0].text, 'Token bucket');

  // Code card shows title, file, highlighted code block, and numbered notes
  const codeBlocks = parseMarkdown([
    '```ui code',
    'title: Debounce',
    'file: src/debounce.ts',
    'lang: ts',
    '',
    'const x = 1',
    '| Mark | Note |',
    '|---|---|',
    '| 1 | Keeps timer |',
    '```',
  ].join('\n'));
  assert.deepEqual(codeBlocks.map((b) => b.kind), ['paragraph', 'paragraph', 'code', 'list']);
  assert.equal(codeBlocks[1].spans[0].text, 'src/debounce.ts');
  assert.equal(codeBlocks[2].language, 'ts');
  assert.equal(codeBlocks[2].code, 'const x = 1');

  // Code card with lang: ui does not recurse infinitely
  const uiCodeBlocks = parseMarkdown([
    '```ui code',
    'title: Card syntax',
    'lang: ui',
    '',
    'title: Example',
    '```',
  ].join('\n'));
  assert.deepEqual(uiCodeBlocks.map((b) => b.kind), ['paragraph', 'code']);
  assert.equal(uiCodeBlocks[1].language, 'ui');

  // Draft card shows To/Subject + body
  const draftBlocks = parseMarkdown([
    '```ui draft',
    'title: Customer note',
    'to: team@example.com',
    'cc: ops@example.com',
    'subject: Status update',
    '---',
    'Everything is back online.',
    '```',
  ].join('\n'));
  assert.deepEqual(draftBlocks.map((b) => b.kind), ['paragraph', 'paragraph', 'paragraph']);
  assert.ok(draftBlocks[1].spans[0].text.includes('To: team@example.com'));
  assert.ok(draftBlocks[1].spans[0].text.includes('Cc: ops@example.com'));
  assert.ok(draftBlocks[1].spans[0].text.includes('Subject: Status update'));

  // Task list card without table renders as done and open list items
  const todoBlocks = parseMarkdown([
    '```ui todo',
    'title: Release checklist',
    '- [x] Run checks',
    '- [ ] Publish',
    '```',
  ].join('\n'));
  assert.deepEqual(todoBlocks.map((b) => b.kind), ['paragraph', 'list', 'list']);
  assert.equal(todoBlocks[1].task, true);
  assert.equal(todoBlocks[2].task, false);

  // Unknown marketplace card renders identically as title + table
  const marketBlocks = parseMarkdown([
    '```ui someone/gantt',
    'title: Launch plan',
    'today: 12-25',
    '| Task | Status |',
    '|---|---|',
    '| Ship | done |',
    '```',
  ].join('\n'));
  assert.deepEqual(marketBlocks.map((b) => b.kind), ['paragraph', 'table']);
  assert.equal(marketBlocks[1].rows?.length, 2);

  // Single-column card table parses as table, not raw pipe paragraph
  const singleColBlocks = parseMarkdown([
    '```ui table',
    '| Way |',
    '|---|',
    '| Keep |',
    '| Move |',
    '```',
  ].join('\n'));
  assert.deepEqual(singleColBlocks.map((b) => b.kind), ['table']);
  assert.equal(singleColBlocks[0].rows?.length, 3);
});

test('streaming hides partial settings and rows, and ConversationRows settles when streaming stops', () => {
  const half = [
    '```ui chart',
    'title: Speed',
    'kind: ba',
  ].join('\n');
  const halfBlocks = parseMarkdown(half, { streaming: true });
  assert.deepEqual(halfBlocks.map((b) => b.kind), ['paragraph']);
  assert.equal(halfBlocks[0].spans[0].text, 'Speed');

  const partialRow = [
    '```ui chart',
    'title: Speed',
    '| Page | ms |',
    '|---|---|',
    '| Search | 180 |',
    '| Cart | 41',
  ].join('\n');
  const streamingBlocks = parseMarkdown(partialRow, { streaming: true });
  assert.equal(streamingBlocks.length, 2);
  assert.equal(streamingBlocks[1].kind, 'table');
  assert.equal(streamingBlocks[1].rows?.length, 2); // header + Search only

  // Unclosed fence when streaming stops must settle to done=true even if text is unchanged.
  const rows = new ConversationRows();
  const baseEntry = {
    id: 'a1',
    kind: 'assistant',
    createdAt: 1,
    text: partialRow,
    streaming: true,
  };
  const liveRows = rows.build([baseEntry], 'running');
  assert.equal(liveRows[0].markdown?.[1].rows?.length, 2);

  const settledEntry = { ...baseEntry, streaming: false };
  const settledRows = rows.build([settledEntry], 'idle');
  assert.equal(settledRows[0].markdown?.[1].rows?.length, 3); // header + Search + Cart
});

test('copy, export, find, and previews strip ui fences and settings', () => {
  const replyText = [
    'Summary below.',
    '',
    '```ui chart',
    'title: Requests per day',
    'unit: k',
    'kind: bar',
    '| Day | Requests |',
    '|---|---|',
    '| Mon | 12 |',
    'note: Sampled hourly',
    '```',
  ].join('\n');

  const entries = [
    { id: 'u1', kind: 'user', createdAt: 1, text: 'Show traffic' },
    { id: 'a1', kind: 'assistant', createdAt: 2, text: replyText },
    { id: 't1', kind: 'turn_end', createdAt: 3, durationMs: 1200 },
  ];

  // Turn copy (replyMarkdown)
  const conv = new ConversationRows().build(entries, 'idle');
  const footer = conv.find((r) => r.entries[0]?.kind === 'turn_end');
  assert.ok(footer?.replyMarkdown?.includes('**Requests per day**'));
  assert.ok(footer?.replyMarkdown?.includes('| Mon | 12 |'));
  assert.ok(!footer?.replyMarkdown?.includes('```ui'));
  assert.ok(!footer?.replyMarkdown?.includes('unit: k'));

  // Markdown & JSON export
  const mdExport = buildConversationExportMarkdown('Traffic', 'Claude', 'Mac', 'App', entries, 'en');
  assert.ok(mdExport.content.includes('**Requests per day**'));
  assert.ok(!mdExport.content.includes('```ui'));
  assert.ok(!mdExport.content.includes('unit: k'));

  const jsonExport = buildConversationExportJson('s1', 'Traffic', 'Claude', 'Mac', 'App', entries, 100);
  assert.ok(jsonExport.content.includes('Requests per day'));
  assert.ok(!jsonExport.content.includes('```ui'));
  assert.ok(!jsonExport.content.includes('unit: k'));

  // Carried context for delegation
  const carried = buildDelegateCarriedContext(entries);
  assert.ok(carried.includes('Requests per day'));
  assert.ok(!carried.includes('```ui'));

  // Find in session matches title/cells/note, not hidden fence or settings
  assert.deepEqual(findInLoadedEntries(entries, 'Requests per day'), ['a1']);
  assert.deepEqual(findInLoadedEntries(entries, 'Sampled hourly'), ['a1']);
  assert.deepEqual(findInLoadedEntries(entries, '```ui'), []);
  assert.deepEqual(findInLoadedEntries(entries, 'unit: k'), []);

  // Overview / summary previews never leak ```ui
  const cardOnly = [
    '```ui chart',
    'title: Requests per day',
    '| Day | Requests |',
    '|---|---|',
    '| Mon | 12 |',
    '```',
  ].join('\n');
  assert.equal(summarizeSessionReply(cardOnly), '**Requests per day**');
  const lastMsg = extractLastAgentMessage([{ id: 'a2', kind: 'assistant', createdAt: 4, text: cardOnly }]);
  assert.ok(lastMsg.includes('Requests per day'));
  assert.ok(!lastMsg.includes('```ui'));
});
