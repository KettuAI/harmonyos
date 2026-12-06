import test from 'node:test';
import assert from 'node:assert/strict';
import {
  CURATED_PROJECT_EMOJIS,
  PROJECT_ICON_CATALOG,
  PROJECT_ICON_COLORS,
  PROJECT_ICON_NAMES,
  applyCustomProjectEmoji,
  encodeProjectIcon,
  extractSingleProjectEmoji,
  filterProjectIcons,
  isValidProjectEmoji,
  parseProjectIcon,
  pickBuiltInProjectIcon,
  pickProjectIconColor,
  projectIconsEqual,
  validateProjectIcon,
} from '../main/ets/index.ts';

test('ProjectIcon catalog exposes all 42 icons, 8 colors, and 48 curated emojis', () => {
  assert.equal(PROJECT_ICON_NAMES.length, 42);
  assert.equal(PROJECT_ICON_CATALOG.length, 42);
  assert.equal(PROJECT_ICON_COLORS.length, 8);
  assert.equal(CURATED_PROJECT_EMOJIS.length, 48);
  for (const emoji of CURATED_PROJECT_EMOJIS) {
    assert.equal(isValidProjectEmoji(emoji), true, `curated emoji should validate: ${emoji}`);
  }
});

test('extractSingleProjectEmoji handles standard, ZWJ, skin-tone, keycap, and regional flag emojis', () => {
  assert.equal(extractSingleProjectEmoji(' 🚀 '), '🚀');
  assert.equal(extractSingleProjectEmoji('🛠️'), '🛠️');
  assert.equal(extractSingleProjectEmoji('🇺🇸'), '🇺🇸');
  assert.equal(extractSingleProjectEmoji('1️⃣'), '1️⃣');
  assert.equal(extractSingleProjectEmoji('👨‍💻'), '👨‍💻');
  assert.equal(extractSingleProjectEmoji('👍🏽'), '👍🏽');
  assert.equal(extractSingleProjectEmoji('🏴󠁧󠁢󠁳󠁣󠁴󠁿'), '🏴󠁧󠁢󠁳󠁣󠁴󠁿');

  // Reject invalid inputs
  assert.equal(extractSingleProjectEmoji(''), undefined);
  assert.equal(extractSingleProjectEmoji('   '), undefined);
  assert.equal(extractSingleProjectEmoji('abc'), undefined);
  assert.equal(extractSingleProjectEmoji('1'), undefined);
  assert.equal(extractSingleProjectEmoji('🚀🔥'), undefined);
  assert.equal(extractSingleProjectEmoji('🚀a'), undefined);
  assert.equal(extractSingleProjectEmoji('🚀\n'), undefined);
  assert.equal(extractSingleProjectEmoji('\t🚀'), undefined);
  assert.equal(extractSingleProjectEmoji('🇺🇸🇬🇧'), undefined);
  assert.equal(extractSingleProjectEmoji('👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦'), undefined);
});

test('validateProjectIcon strictly validates payloads and encodes canonical wire objects', () => {
  const validIcon = validateProjectIcon({ kind: 'icon', value: 'rocket', color: 'orange' });
  assert.equal(validIcon.valid, true);
  if (validIcon.valid) {
    assert.deepEqual(encodeProjectIcon(validIcon.icon), { kind: 'icon', value: 'rocket', color: 'orange' });
  }

  const validNoColor = validateProjectIcon({ kind: 'icon', value: 'git-branch', color: null });
  assert.equal(validNoColor.valid, true);
  if (validNoColor.valid) {
    assert.deepEqual(encodeProjectIcon(validNoColor.icon), { kind: 'icon', value: 'git-branch' });
  }

  const validEmoji = validateProjectIcon({ kind: 'emoji', value: ' 🦊 ' });
  assert.equal(validEmoji.valid, true);
  if (validEmoji.valid) {
    assert.deepEqual(encodeProjectIcon(validEmoji.icon), { kind: 'emoji', value: '🦊' });
  }

  assert.equal(validateProjectIcon(null).valid, false);
  assert.equal(validateProjectIcon('rocket').valid, false);
  assert.equal(validateProjectIcon([]).valid, false);
  assert.equal(validateProjectIcon({ kind: 'unknown', value: 'rocket' }).valid, false);
  assert.equal(validateProjectIcon({ kind: 'icon', value: 'not-real' }).valid, false);
  assert.equal(validateProjectIcon({ kind: 'icon', value: 'rocket', color: 'neon' }).valid, false);
  assert.equal(validateProjectIcon({ kind: 'emoji', value: '🚀', color: 'blue' }).valid, false);
  assert.equal(validateProjectIcon({ kind: 'emoji', value: 'hello' }).valid, false);
});

test('parseProjectIcon leniently drops unknown colors and invalid icons', () => {
  assert.deepEqual(parseProjectIcon({ kind: 'icon', value: 'database', color: 'future-color' }), {
    kind: 'icon',
    value: 'database',
  });
  assert.equal(parseProjectIcon({ kind: 'icon', value: 'future-icon', color: 'blue' }), undefined);
  assert.deepEqual(parseProjectIcon({ kind: 'emoji', value: '🦀' }), { kind: 'emoji', value: '🦀' });
  assert.equal(parseProjectIcon({ kind: 'emoji', value: 'ab' }), undefined);
  assert.equal(parseProjectIcon(42), undefined);
});

test('filterProjectIcons supports bilingual multi-word queries and picker state helpers', () => {
  const cnMatches = filterProjectIcons('数据库');
  assert.ok(cnMatches.some((e) => e.name === 'database'));

  const multiWord = filterProjectIcons('git branch');
  assert.deepEqual(multiWord.map((e) => e.name), ['git-branch']);

  const picked = pickBuiltInProjectIcon('flask', 'purple');
  assert.deepEqual(picked, { kind: 'icon', value: 'flask', color: 'purple' });

  const recolored = pickProjectIconColor('green', picked);
  assert.deepEqual(recolored, { kind: 'icon', value: 'flask', color: 'green' });

  const fromEmoji = pickProjectIconColor('blue', applyCustomProjectEmoji('🦊'));
  assert.deepEqual(fromEmoji, { kind: 'icon', value: 'folder', color: 'blue' });
  assert.equal(projectIconsEqual(recolored, { kind: 'icon', value: 'flask', color: 'green' }), true);
  assert.equal(projectIconsEqual(recolored, picked), false);
});
