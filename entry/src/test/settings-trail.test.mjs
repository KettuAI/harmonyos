import test from 'node:test';
import assert from 'node:assert/strict';

const { SettingsScroll, settingsBack, settingsForward } = await import('../main/ets/state/SettingsTrail.ts');

test('back from a page of You leads to the page it was opened from', () => {
  const fromYou = settingsForward([], 'none');
  assert.deepEqual(settingsBack(fromYou, false), { page: 'none', trail: [] });

  // App icon and Language open from You and from Appearance alike.
  const fromAppearance = settingsForward(fromYou, 'appearance');
  assert.deepEqual(settingsBack(fromAppearance, false), { page: 'appearance', trail: ['none'] });
  assert.deepEqual(fromYou, ['none']);

  // Opened from search, the way back is out of You.
  assert.equal(settingsBack([], false), undefined);
});

test('beside its list, a page of You has a way back only to another page', () => {
  assert.equal(settingsBack([], true), undefined);
  assert.equal(settingsBack(['none'], true), undefined);
  assert.deepEqual(settingsBack(['none', 'appearance'], true), { page: 'appearance', trail: ['none'] });
});

test('a page of You opens at its top, and one gone back to is where it was left', () => {
  const scroll = new SettingsScroll();
  scroll.moved('none', 640);
  scroll.opened('language');
  assert.equal(scroll.offsetOf('language'), 0);
  scroll.moved('language', 120);
  assert.equal(scroll.offsetOf('none'), 640);

  scroll.opened('language');
  assert.equal(scroll.offsetOf('language'), 0);

  scroll.moved('none', -30);
  assert.equal(scroll.offsetOf('none'), 0);
  scroll.moved('none', 200);
  scroll.clear();
  assert.equal(scroll.offsetOf('none'), 0);
});
