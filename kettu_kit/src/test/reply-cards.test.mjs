import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { ReplyCard } from '../main/ets/model/ReplyCard.ts';
import { parseCodeFence } from '../main/ets/model/MarkdownLinks.ts';
import { parseMarkdown } from '../main/ets/model/Markdown.ts';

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
  assert.equal(blocks[0].card, undefined);
  assert.ok(blocks[0].code?.includes('```ui chart'));
});
