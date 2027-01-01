// A finished workflow's card names the files that are not committed. It reads them once, and once
// more when the connection cut the read off, but does not ask again what the computer refused.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { HostCallError } from '../main/ets/state/HostSessions.ts';

const source = readFileSync(new URL('../main/ets/components/WorkflowRunCard.ets', import.meta.url), 'utf8');

/** The card's `readChanges` on a plain object, with its result open. */
function card(read) {
  const body = source.slice(source.indexOf('  private readChanges(): void {'), source.indexOf('  private nameOf('));
  const Card = new Function('HostCallError', `${stripTypeScriptTypes(`class Card {\n${body}\n}`)}\nreturn Card;`)(HostCallError);
  const status = { changeCount: 1 };
  return Object.assign(new Card(), {
    hostId: 'h1', online: true, changedOf: '', changed: undefined, status, store: { gitChangesDetailed: read },
    isOpen: () => true, stepsOnly: () => false, task: () => undefined, changesFolder: () => '/demo',
    tellsFiles: () => true, gitStatus: () => status,
  });
}

const settled = () => new Promise((resolve) => setTimeout(resolve));

test('a read the connection cut off is made again once it is back, and only once', async () => {
  let reads = 0;
  const one = card(async () => {
    reads++;
    if (reads === 1) throw new Error('host_restarted');
    return ['a.ts'];
  });
  one.readChanges();
  one.online = false;
  await settled();
  one.readChanges();
  assert.equal(reads, 1);
  one.online = true;
  one.readChanges();
  one.readChanges();
  await settled();
  one.readChanges();
  assert.equal(reads, 2);
  assert.deepEqual(one.changed, ['a.ts']);
});

test('what the computer refused is asked again only when the count of changes differs', async () => {
  let reads = 0;
  const one = card(async () => { reads++; throw new HostCallError('not_a_repo', 'Not a repository'); });
  one.readChanges();
  await settled();
  one.readChanges();
  await settled();
  assert.equal(reads, 1);
  one.status.changeCount = 2;
  one.readChanges();
  await settled();
  assert.equal(reads, 2);
  assert.equal(one.changed, undefined);
});
