import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const read = (path) => readFileSync(new URL(`../main/ets/${path}`, import.meta.url), 'utf8');

// A button as wide as its row leaves a notice's words no room at all.
test('the button of a notice on Home takes only the room of its own words', () => {
  const notice = read('components/home/HomeHeaders.ets').split('struct HomeNotice')[1];
  const button = notice.match(/KettuButton\(\{[\s\S]*?\}\)/);
  assert.ok(button !== null);
  assert.match(button[0], /hugs: true/);
  assert.match(read('components/KettuControls.ets'), /\.width\(this\.hugs \? undefined : '100%'\)/);
});
