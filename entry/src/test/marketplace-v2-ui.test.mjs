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
    js + '\nreturn { marketplaceStrings, marketplaceSpaceLabel, marketplaceCategoryLabel, marketplaceKindIcon };',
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

test('MarketplaceStrings 中英文文案完整且所有图标均存在于 KettuIconData', () => {
  const mod = loadMarketplaceStringsModule();
  const validIcons = loadValidKettuIconKeys();

  const en = mod.marketplaceStrings('en');
  const zh = mod.marketplaceStrings('zh-CN');

  const enKeys = Object.keys(en).sort();
  const zhKeys = Object.keys(zh).sort();
  assert.deepEqual(enKeys, zhKeys);

  for (const key of enKeys) {
    assert.equal(typeof en[key], 'string', `en.${key} 应为字符串`);
    assert.equal(typeof zh[key], 'string', `zh.${key} 应为字符串`);
    assert.ok(en[key].trim().length > 0, `en.${key} 不应为空`);
    assert.ok(zh[key].trim().length > 0, `zh.${key} 不应为空`);
  }

  // 验证三空间双语标签
  assert.equal(mod.marketplaceSpaceLabel('discover', en), 'Discover');
  assert.equal(mod.marketplaceSpaceLabel('installed', en), 'Installed');
  assert.equal(mod.marketplaceSpaceLabel('published', en), 'Published');
  assert.equal(mod.marketplaceSpaceLabel('discover', zh), '发现');
  assert.equal(mod.marketplaceSpaceLabel('installed', zh), '已安装');
  assert.equal(mod.marketplaceSpaceLabel('published', zh), '已发布');

  // 验证五大品类胶囊标签
  assert.equal(mod.marketplaceCategoryLabel('all', en), 'All');
  assert.equal(mod.marketplaceCategoryLabel('plugin', en), 'Plugins');
  assert.equal(mod.marketplaceCategoryLabel('skill', en), 'Skills');
  assert.equal(mod.marketplaceCategoryLabel('mcp', en), 'MCP');
  assert.equal(mod.marketplaceCategoryLabel('workflow', en), 'Workflows');
  assert.equal(mod.marketplaceCategoryLabel('all', zh), '全部');
  assert.equal(mod.marketplaceCategoryLabel('plugin', zh), '插件');

  // 验证品类图标键名有效
  for (const kind of ['plugin', 'skill', 'mcp', 'workflow']) {
    const icon = mod.marketplaceKindIcon(kind);
    assert.ok(validIcons.has(icon), `品类 ${kind} 的图标 ${icon} 必须存在于 KettuIconData.ets`);
  }
});

test('SearchMarketplace.ets 遵守 Kettu ArkTS 规范、TurnDots 加载态与三空间架构约定', () => {
  const source = readFileSync(new URL('../main/ets/pages/SearchMarketplace.ets', import.meta.url), 'utf8');
  const validIcons = loadValidKettuIconKeys();

  // 严禁转圈 spinner，必须使用 TurnDots
  assert.equal(/LoadingProgress/.test(source), false, '严禁使用 LoadingProgress');
  assert.equal(/TurnDots/.test(source), true, '必须使用 TurnDots 作为加载指示器');

  // ArkTS 严格类型规范：不含 any / unknown / 对象展开
  assert.equal(/(?::\s*any\b|as\s+any\b|<any>)/.test(source), false, '严禁使用 any');
  assert.equal(/\bunknown\b/.test(source), false, '.ets 页面层严禁使用 unknown');
  assert.equal(/\{\s*\.\.\./.test(source), false, '严禁使用对象展开语法');

  // 校验页面引用的全部 KettuIcon 键名均真实存在
  for (const match of source.matchAll(/icon:\s*'([a-z0-9-]+)'/g)) {
    assert.ok(validIcons.has(match[1]), `SearchMarketplace 引用的图标 '${match[1]}' 不存在`);
  }

  // 校验核心三空间与多主机切换关键结构
  assert.ok(source.includes('MARKETPLACE_SPACES'));
  assert.ok(source.includes('MARKETPLACE_CATEGORIES'));
  assert.ok(source.includes('this.store.hosts.length >= 2'));
  assert.ok(source.includes("'market.community'"));
  assert.ok(source.includes("'market.published'"));
  assert.ok(source.includes("'mcp.status'"));
  assert.ok(source.includes("'plugins.list'"));
  assert.ok(source.includes("'market.skills'"));
  assert.ok(source.includes("'market.communityInstalled'"));
});
