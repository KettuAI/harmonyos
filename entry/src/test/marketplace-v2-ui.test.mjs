import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

function loadMarketplaceStringsModule() {
  const source = readFileSync(new URL('../main/ets/theme/MarketplaceStrings.ets', import.meta.url), 'utf8');
  const js = stripTypeScriptTypes(source)
    .replace(/^import[\s\S]*?;\r?\n/gm, '')
    .replace(/^export /gm, '');
  const factory = new Function(
    js +
      '\nreturn { marketplaceStrings, marketplaceSpaceLabel, marketplaceCategoryLabel, discoverSectionTitle, discoverSectionSubtitle, marketplaceKindIcon };',
  );
  return factory();
}

function loadValidKettuIconKeys() {
  const source = readFileSync(new URL('../main/ets/theme/KettuIconData.ets', import.meta.url), 'utf8');
  const keys = new Set();
  for (const match of source.matchAll(/\['([a-z0-9-]+)',/g)) {
    keys.add(match[1]);
  }
  return keys;
}

test('MarketplaceStrings bilingual keys stay symmetric and icons exist in KettuIconData', () => {
  const mod = loadMarketplaceStringsModule();
  const validIcons = loadValidKettuIconKeys();

  const en = mod.marketplaceStrings('en');
  const zh = mod.marketplaceStrings('zh-CN');

  const enKeys = Object.keys(en).sort();
  const zhKeys = Object.keys(zh).sort();
  assert.deepEqual(enKeys, zhKeys);

  for (const key of enKeys) {
    assert.equal(typeof en[key], 'string', `en.${key} must be a string`);
    assert.equal(typeof zh[key], 'string', `zh.${key} must be a string`);
    assert.ok(en[key].trim().length > 0, `en.${key} must not be empty`);
    assert.ok(zh[key].trim().length > 0, `zh.${key} must not be empty`);
  }

  assert.equal(mod.marketplaceSpaceLabel('discover', en), 'Discover');
  assert.equal(mod.marketplaceSpaceLabel('installed', en), 'Installed');
  assert.equal(mod.marketplaceSpaceLabel('published', en), 'Published');
  assert.equal(mod.marketplaceSpaceLabel('discover', zh), '发现');
  assert.equal(mod.marketplaceSpaceLabel('installed', zh), '已安装');
  assert.equal(mod.marketplaceSpaceLabel('published', zh), '已发布');

  assert.equal(mod.marketplaceCategoryLabel('all', en), 'All');
  assert.equal(mod.marketplaceCategoryLabel('plugin', en), 'Plugins');
  assert.equal(mod.marketplaceCategoryLabel('skill', en), 'Skills');
  assert.equal(mod.marketplaceCategoryLabel('mcp', en), 'MCP servers');
  assert.equal(mod.marketplaceCategoryLabel('workflow', en), 'Workflows');
  assert.equal(mod.marketplaceCategoryLabel('all', zh), '全部');
  assert.equal(mod.marketplaceCategoryLabel('plugin', zh), '插件');

  for (const kind of ['plugin', 'skill', 'mcp', 'workflow']) {
    const icon = mod.marketplaceKindIcon(kind);
    assert.ok(validIcons.has(icon), `Icon '${icon}' for kind ${kind} must exist in KettuIconData.ets`);
  }

  for (const sec of ['featured', 'development', 'design', 'documents', 'bots', 'from_kettu', 'community', 'more']) {
    assert.ok(mod.discoverSectionTitle(sec, en).length > 0);
    assert.ok(mod.discoverSectionSubtitle(sec, zh).length > 0);
  }
});

test('All redesigned Marketplace HarmonyOS UI files follow strict ArkTS rules, TurnDots, SegmentButton, and KettuIcon validity', () => {
  const validIcons = loadValidKettuIconKeys();
  const newUiFiles = [
    '../main/ets/pages/SearchMarketplace.ets',
    '../main/ets/pages/MarketplaceItemPage.ets',
    '../main/ets/components/MarketplaceInstallSheet.ets',
    '../main/ets/components/MarketplaceTiles.ets',
    '../main/ets/components/MarketplaceAddSheets.ets',
    '../main/ets/pages/MarketplacePluginPage.ets',
    '../main/ets/pages/MarketplaceSkillPage.ets',
    '../main/ets/pages/MarketplaceYouPage.ets',
    '../main/ets/pages/MarketplaceListingManagePage.ets',
    '../main/ets/components/MarketplacePublishSheet.ets',
    '../main/ets/pages/MarketplacePublisherPage.ets',
  ];

  for (const rel of newUiFiles) {
    const source = readFileSync(new URL(rel, import.meta.url), 'utf8');
    assert.equal(/LoadingProgress/.test(source), false, `${rel} must not use LoadingProgress`);
    assert.equal(/\bdotColor\s*:/.test(source), false, `${rel} must pass color (not dotColor) to TurnDots`);
    assert.equal(/\.bindSheet\([^,]+,\s*this\.[A-Za-z0-9_]+\(\)/.test(source), false, `${rel} bindSheet builder must not be invoked with ()`);
    assert.equal(/(?::\s*any\b|as\s+any\b|<any>)/.test(source), false, `${rel} must not use any`);
    assert.equal(/\bunknown\b/.test(source), false, `${rel} must not use unknown`);
    assert.equal(/\{\s*\.\.\./.test(source), false, `${rel} must not use object spread`);

    for (const match of source.matchAll(/icon:\s*'([a-z0-9-]+)'/g)) {
      assert.ok(validIcons.has(match[1]), `${rel} references missing KettuIcon '${match[1]}'`);
    }
  }

  const home = readFileSync(new URL('../main/ets/pages/SearchMarketplace.ets', import.meta.url), 'utf8');
  assert.equal(/TurnDots/.test(home), true, 'SearchMarketplace must use TurnDots');
  assert.ok(home.includes('SegmentButton'));
  assert.ok(home.includes('MARKETPLACE_PRIMARY_SPACES'));
  assert.ok(home.includes('MARKETPLACE_CATEGORIES'));
  assert.ok(home.includes('.selectedColor(this.palette.switchOn)'));
  assert.ok(home.includes('this.store.hosts.length >= 2'));
  assert.ok(home.includes("'market.community'"));
  assert.ok(home.includes("'market.published'"));
  assert.ok(home.includes("'mcp.status'"));
  assert.ok(home.includes("'plugins.list'"));
  assert.ok(home.includes("'market.skills'"));
  assert.ok(home.includes("'market.communityInstalled'"));
  assert.ok(home.includes('MarketplacePluginPage'));
  assert.ok(home.includes('MarketplaceSkillPage'));
  assert.ok(home.includes('MarketplaceYouPage'));
  assert.ok(home.includes('MarketplacePublisherPage'));
  assert.ok(home.includes('MarketplaceImportAllSheet'));
  assert.ok(home.includes('MarketplaceAddGitHubSheet'));
  assert.ok(home.includes('MarketplaceAddFolderSheet'));
  assert.ok(home.includes('MarketplaceBuiltInSheet'));
});
