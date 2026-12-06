import test from 'node:test';
import assert from 'node:assert/strict';
import {
  MARKETPLACE_CATEGORIES,
  MARKETPLACE_SPACES,
  buildInstalledSummary,
  compareMarketplaceVersions,
  filterDiscoverItems,
  filterInstalledItems,
  filterPublishedItems,
  formatAttentionBannerText,
  formatDiscoverFactLine,
  formatMarketplaceDisplayTitle,
  isMarketplaceHostOnline,
  marketplaceKindLabel,
  marketplaceReviewStatusLabel,
  mergeDiscoverItems,
  normalizeMarketplaceKind,
  parseMarketplaceCommunityDirectory,
  parseMarketplaceLocales,
  parseMarketplaceMcpCatalog,
  parseMarketplacePublished,
  parseMarketplaceSkillsCatalog,
  resolveMarketplaceHostId,
  resolveMarketplaceLocalizedText,
} from '../main/ets/index.ts';

test('Marketplace v2 常量与品类归一化对齐三空间与四大品类', () => {
  assert.deepEqual(MARKETPLACE_SPACES, ['discover', 'installed', 'published']);
  assert.deepEqual(MARKETPLACE_CATEGORIES, ['all', 'plugin', 'skill', 'mcp', 'workflow']);
  assert.equal(normalizeMarketplaceKind('agent-plugin'), 'plugin');
  assert.equal(normalizeMarketplaceKind('plugin'), 'plugin');
  assert.equal(normalizeMarketplaceKind('skill'), 'skill');
  assert.equal(normalizeMarketplaceKind('mcp-server'), 'mcp');
  assert.equal(normalizeMarketplaceKind('workflow'), 'workflow');
  assert.equal(formatMarketplaceDisplayTitle('pdf'), 'PDF');
  assert.equal(formatMarketplaceDisplayTitle('code-review'), 'Code review');
  assert.equal(formatMarketplaceDisplayTitle('Feishu Bot'), 'Feishu Bot');
});

test('Discover 支持未登录公开只读浏览、locales 本地化与游标/图标安全防御', () => {
  const dir = parseMarketplaceCommunityDirectory({
    signedIn: false,
    items: [
      {
        id: 'feishu1234',
        handle: 'kettu-labs',
        slug: 'feishu-bot',
        name: 'Feishu Bot',
        kind: 'agent-plugin',
        description: 'Connect Kettu bots to Feishu.',
        visibility: 'public',
        official: true,
        version: '1.1.0',
        installs: 320,
        updatedAt: '2026-12-05T00:00:00Z',
        icon: 'data:image/png;base64,iVBORw0KGgo=',
        locales: {
          'zh-CN': { name: '飞书机器人', description: '将 Kettu Bot 接入飞书群聊与私聊。' },
          en: { name: 'Feishu Bot', description: 'Connect Kettu bots to Feishu.' },
        },
        adds: [{ label: 'channels', items: ['feishu'] }],
      },
      {
        id: 'wf00000001',
        handle: 'kettu-labs',
        slug: 'feature-dev',
        name: 'Feature development',
        kind: 'workflow',
        description: 'Plan, build, and review a feature.',
        visibility: 'public',
        official: true,
        version: '1.0.0',
        installs: 128,
        updatedAt: '2026-12-04T00:00:00Z',
        icon: 'https://evil.example.com/icon.png',
        steps: ['Plan', 'Build', 'Review', 'Verify', 'Docs', 'Ship'],
        waits: ['Plan', 'Review'],
        nameZh: '功能开发流',
        descriptionZh: '规划、实现、评审与验证一体化工作流。',
      },
      // 畸形条目应被静默跳过而不导致整页报错
      { id: '', name: 'Broken' },
      null,
    ],
    next: 'cursor-page-2',
    error: null,
  });

  assert.ok(dir !== null);
  assert.equal(dir.signedIn, false);
  assert.equal(dir.items.length, 2);
  assert.equal(dir.yours.length, 0);
  assert.equal(dir.next, 'cursor-page-2');
  assert.equal(dir.error, null);

  // 校验图标安全：仅接受 data:image/，拒绝远程 http URL
  assert.equal(dir.items[0].iconDataUrl, 'data:image/png;base64,iVBORw0KGgo=');
  assert.equal(dir.items[1].iconDataUrl, null);

  // 校验 locales 优先与双语兜底
  const zhPlugin = resolveMarketplaceLocalizedText(
    dir.items[0].name,
    dir.items[0].description,
    dir.items[0].locales,
    'zh-CN',
  );
  assert.equal(zhPlugin.title, '飞书机器人');
  assert.equal(zhPlugin.description, '将 Kettu Bot 接入飞书群聊与私聊。');

  const enPlugin = resolveMarketplaceLocalizedText(
    dir.items[0].name,
    dir.items[0].description,
    dir.items[0].locales,
    'en',
  );
  assert.equal(enPlugin.title, 'Feishu Bot');

  const zhWf = resolveMarketplaceLocalizedText(
    dir.items[1].name,
    dir.items[1].description,
    dir.items[1].locales,
    'zh-CN',
  );
  assert.equal(zhWf.title, '功能开发流');
  assert.equal(formatDiscoverFactLine(dir.items[1], 'zh-CN'), 'Workflow · kettu-labs · 6 步');
  assert.equal(formatDiscoverFactLine(dir.items[1], 'en'), 'Workflow · kettu-labs · 6 steps');

  // 重复游标应归一化为 null，防止死循环加载
  const sameCursor = parseMarketplaceCommunityDirectory({ signedIn: false, items: [], yours: [], next: 'c1', error: null }, 'c1');
  assert.ok(sameCursor !== null);
  assert.equal(sameCursor.next, null);
});

test('Discover 合并多来源目录、识别 OAuth/密钥动作并按品类与本地化关键词过滤', () => {
  const skills = parseMarketplaceSkillsCatalog({
    catalog: [
      {
        id: 'anthropics/skills:pdf',
        name: 'pdf',
        description: 'Extract and edit PDF documents.',
        publisher: 'Anthropic',
        official: true,
        repository: 'https://github.com/anthropics/skills',
        path: 'skills/pdf',
        license: 'MIT',
        allowedTools: ['Read', 'Bash'],
      },
    ],
  });
  const mcp = parseMarketplaceMcpCatalog({
    sections: [
      {
        id: 'featured',
        items: [
          {
            id: 'io.github.github/github-mcp-server',
            title: 'GitHub',
            publisher: 'github',
            official: true,
            description: 'Issues, PRs, and code search.',
            version: '1.2.0',
            spec: { type: 'http', transport: 'streamable-http', url: 'https://api.githubcopilot.com/mcp/', headers: [], oauth: { flow: 'device' } },
          },
          {
            id: 'com.stripe/mcp',
            title: 'Stripe',
            publisher: 'stripe',
            official: true,
            description: 'Payments and billing tools.',
            version: '1.0.0',
            spec: {
              type: 'stdio',
              command: 'npx',
              args: ['-y', '@stripe/mcp'],
              env: [{ name: 'STRIPE_API_KEY', input: true, secret: true, required: true }],
            },
          },
        ],
      },
    ],
  });

  const merged = mergeDiscoverItems(
    [],
    [],
    skills,
    mcp,
    ['https://api.githubcopilot.com/mcp'],
  );

  assert.equal(merged.length, 3);
  const githubItem = merged.find((item) => item.id === 'io.github.github/github-mcp-server');
  const stripeItem = merged.find((item) => item.id === 'com.stripe/mcp');
  const pdfItem = merged.find((item) => item.id === 'anthropics/skills:pdf');

  assert.ok(githubItem !== undefined);
  assert.equal(githubItem.installed, true);
  assert.equal(githubItem.actionVerb, 'installed');

  assert.ok(stripeItem !== undefined);
  assert.equal(stripeItem.installed, false);
  assert.equal(stripeItem.actionVerb, 'setup');
  assert.equal(stripeItem.runsHint, 'npx -y @stripe/mcp');

  assert.ok(pdfItem !== undefined);
  assert.equal(pdfItem.name, 'PDF');
  assert.equal(pdfItem.trust, 'official');

  assert.equal(filterDiscoverItems(merged, 'mcp', '', 'en').length, 2);
  assert.equal(filterDiscoverItems(merged, 'skill', 'anthropic pdf', 'en').length, 1);
  assert.equal(filterDiscoverItems(merged, 'plugin', '', 'en').length, 0);
});

test('Installed 空间聚合多 RPC、MCP 分组置顶 Kettu 内置 MCP 并生成克制 Needs attention 提示', () => {
  const summary = buildInstalledSummary({
    mcpStatus: {
      servers: [
        {
          name: 'kettu',
          title: 'Kettu',
          builtIn: true,
          running: true,
          error: null,
          tools: [{ name: 'sessions' }, { name: 'artifacts' }, { name: 'browser' }],
        },
      ],
    },
    settings: {
      marketplace: {
        mcp: [
          {
            id: 'io.github.github/github-mcp-server',
            name: 'github',
            title: 'GitHub',
            source: 'registry',
            version: '1.0.0',
            on: true,
            spec: { type: 'http', transport: 'streamable-http', url: 'https://api.githubcopilot.com/mcp/', headers: [] },
          },
          {
            id: 'kettu:mcp1234567',
            name: 'custom-mcp',
            title: 'Custom MCP',
            source: 'kettu',
            version: '1.0.0',
            on: true,
            spec: { type: 'stdio', command: 'uvx', args: ['custom-mcp'], env: [] },
          },
        ],
        skills: [
          {
            id: 'kettu:skl1234567',
            name: 'pdf',
            description: 'PDF skill',
            source: 'kettu',
            origin: '@kettu-labs/pdf',
            version: '1.0.0',
            on: true,
          },
        ],
      },
    },
    connections: {
      'io.github.github/github-mcp-server': { state: 'needs-reconnect', reason: 'Token expired' },
    },
    mcpDiscovery: {
      servers: [
        {
          id: 'disc-1',
          name: 'postgres',
          existing: [],
          sources: [{ path: '~/.claude.json', agentId: 'claude-code' }],
        },
      ],
    },
    plugins: {
      plugins: [
        {
          id: 'p1234567890ab',
          name: 'linear',
          title: 'Linear',
          description: 'Linear issue bridge',
          version: '1.1.0',
          enabled: true,
          origin: '@kettu-labs/linear',
          contents: {
            settings: [{ key: 'apiKey', type: 'secret', required: true }],
          },
          secretsSet: [],
        },
      ],
    },
    skills: {
      builtIn: [{ name: 'kettu-guide', description: 'Built-in Kettu guide' }],
      own: [{ agentId: 'claude-code', name: 'my-local-skill', description: 'Local skill', path: '~/.claude/skills/my-local-skill', enabled: true }],
    },
    workflows: {
      workflows: [
        {
          id: 'wf-1',
          name: 'Release check',
          description: 'Verify build before release.',
          approved: false,
          enabled: true,
          steps: [{ id: 's1', name: 'Test' }, { id: 's2', name: 'Tag' }],
        },
      ],
    },
    communityInstalled: {
      plugins: [],
      standings: {
        skl1234567: { state: 'listed', current: '1.2.0', versions: ['1.0.0', '1.2.0'] },
      },
    },
  });

  // 校验 MCP 分组中 Kettu 内置 MCP 永远排在第一行（即使 GitHub 需要重连且 needsAttention=true）
  const mcpRows = filterInstalledItems(summary.items, 'mcp', '', 'zh-CN');
  assert.equal(mcpRows.length, 4);
  assert.equal(mcpRows[0].builtIn, true);
  assert.equal(mcpRows[0].id, 'builtin:kettu-mcp');
  assert.equal(mcpRows[0].toolCount, 3);
  assert.equal(mcpRows[1].id, 'io.github.github/github-mcp-server');
  assert.equal(mcpRows[1].status, 'needs_sign_in');

  // 校验待办统计与聚合横幅文案
  assert.equal(summary.counts.plugin, 1);
  assert.equal(summary.counts.skill, 3);
  assert.equal(summary.counts.mcp, 4);
  assert.equal(summary.counts.workflow, 1);
  assert.ok(summary.attentionCount >= 5);

  const zhBanner = formatAttentionBannerText(summary, 'zh-CN');
  const enBanner = formatAttentionBannerText(summary, 'en');
  assert.ok(zhBanner.includes('1 个插件待配置'));
  assert.ok(enBanner.includes('1 plugin needs setup'));

  // 老宿主完全缺失 RPC（全传 null）时优雅降级不报错
  const emptySummary = buildInstalledSummary({
    mcpStatus: null,
    settings: null,
    plugins: null,
    skills: null,
    workflows: null,
    communityInstalled: null,
  });
  assert.equal(emptySummary.items.length, 0);
  assert.equal(emptySummary.attentionCount, 0);
  assert.equal(formatAttentionBannerText(emptySummary, 'en'), '');
});

test('Published 空间正确处理未登录态、四类审核状态与旧拒绝版本被覆盖逻辑', () => {
  const signedOut = parseMarketplacePublished({
    account: null,
    mine: null,
    error: null,
    drafts: [],
    origins: {},
  });
  assert.ok(signedOut !== null);
  assert.equal(signedOut.signedIn, false);
  assert.equal(signedOut.items.length, 0);

  const signedIn = parseMarketplacePublished({
    account: { name: 'Amigoer', email: 'amigoer@kettu.sh' },
    mine: {
      publisher: { handle: 'amigoer', since: '2026-11' },
      storage: { bytes: 1024, limit: 1024 * 1024 },
      listings: [
        {
          id: 'pub0000001',
          handle: 'amigoer',
          slug: 'live-tool',
          name: 'Live Tool',
          kind: 'skill',
          description: 'Already live.',
          visibility: 'public',
          official: false,
          current: '1.1.0',
          versions: [
            { version: '1.0.0', status: 'refused', refusal: { reason: 'Old issue', at: '2026-12-01' } },
            { version: '1.1.0', status: 'live' },
          ],
          installs: { total: 42, week: 9, days: [] },
          takenDown: null,
          updatedAt: '2026-12-05T01:00:00Z',
        },
        {
          id: 'rev0000002',
          handle: 'amigoer',
          slug: 'pending-plugin',
          name: 'Pending Plugin',
          kind: 'agent-plugin',
          description: 'Waiting for review.',
          visibility: 'public',
          official: false,
          current: null,
          versions: [{ version: '1.0.0', status: 'held' }],
          installs: { total: 0, week: 0, days: [] },
          takenDown: null,
          updatedAt: '2026-12-05T02:00:00Z',
        },
        {
          id: 'ref0000003',
          handle: 'amigoer',
          slug: 'bad-skill',
          name: 'Needs Fix Skill',
          kind: 'skill',
          description: 'Needs changes.',
          visibility: 'public',
          official: false,
          current: null,
          versions: [{ version: '1.0.0', status: 'refused', refusal: { reason: 'Reads secret env var.', at: '2026-12-05' } }],
          installs: { total: 0, week: 0, days: [] },
          takenDown: null,
          updatedAt: '2026-12-05T03:00:00Z',
        },
        {
          id: 'prv0000004',
          handle: 'amigoer',
          slug: 'my-sync',
          name: 'Personal Workflow',
          kind: 'workflow',
          description: 'Private sync workflow.',
          visibility: 'private',
          official: false,
          current: '1.0.0',
          versions: [{ version: '1.0.0', status: 'live' }],
          installs: { total: 0, week: 0, days: [] },
          takenDown: null,
          updatedAt: '2026-12-05T04:00:00Z',
        },
      ],
    },
    drafts: [],
    error: null,
  });

  assert.ok(signedIn !== null);
  assert.equal(signedIn.signedIn, true);
  assert.equal(signedIn.publisherHandle, 'amigoer');
  assert.equal(signedIn.items.length, 4);

  // 排序：Not approved 优先 -> In review -> Published -> Only me
  assert.equal(signedIn.items[0].id, 'ref0000003');
  assert.equal(signedIn.items[0].reviewStatus, 'not_approved');
  assert.equal(signedIn.items[0].reviewDetail, 'Reads secret env var.');

  assert.equal(signedIn.items[1].id, 'rev0000002');
  assert.equal(signedIn.items[1].reviewStatus, 'in_review');

  // 旧的 1.0.0 refused 被 1.1.0 live 覆盖，状态应为 published
  assert.equal(signedIn.items[2].id, 'pub0000001');
  assert.equal(signedIn.items[2].reviewStatus, 'published');

  assert.equal(signedIn.items[3].id, 'prv0000004');
  assert.equal(signedIn.items[3].reviewStatus, 'only_me');

  // 双语状态标签核对
  assert.equal(marketplaceReviewStatusLabel('published', 'en'), 'Published');
  assert.equal(marketplaceReviewStatusLabel('in_review', 'en'), 'In review');
  assert.equal(marketplaceReviewStatusLabel('not_approved', 'en'), 'Not approved');
  assert.equal(marketplaceReviewStatusLabel('only_me', 'en'), 'Only me');
  assert.equal(marketplaceReviewStatusLabel('in_review', 'zh-CN'), '审核中');
  assert.equal(marketplaceReviewStatusLabel('not_approved', 'zh-CN'), '未通过');

  // 关键词过滤（支持匹配错误原因与双语审核状态标签）
  assert.equal(filterPublishedItems(signedIn, 'secret', 'en').length, 1);
  assert.equal(filterPublishedItems(signedIn, 'nonexistent-token', 'en').length, 0);
  assert.equal(filterPublishedItems(signedIn, 'only me', 'en').length, 1);
  assert.equal(filterPublishedItems(signedIn, '审核中', 'zh-CN').length, 1);
  assert.equal(filterPublishedItems(signedIn, '未通过', 'zh-CN').length, 1);
});

test('多主机选择解析、版本号比较与本地化解析边界', () => {
  const hosts = [
    { id: 'h-off', name: 'Office Mac', platform: 'darwin', version: '0.1.51', connection: 'offline', signal: 'offline', latencyMs: 0, addresses: [], activeSessions: 0, needsYouCount: 0, pairedAt: 1 },
    { id: 'h-on', name: 'Studio Mac', platform: 'darwin', version: '0.1.51', connection: 'direct', signal: 'connected', latencyMs: 5, addresses: [], activeSessions: 1, needsYouCount: 0, pairedAt: 2 },
  ];
  assert.equal(isMarketplaceHostOnline(hosts[0]), false);
  assert.equal(isMarketplaceHostOnline(hosts[1]), true);
  assert.equal(resolveMarketplaceHostId(hosts, ''), 'h-on');
  assert.equal(resolveMarketplaceHostId(hosts, 'h-off'), 'h-off');
  assert.equal(resolveMarketplaceHostId(hosts, 'missing'), 'h-on');
  assert.equal(resolveMarketplaceHostId([], ''), '');

  assert.ok(compareMarketplaceVersions('1.2.0', '1.1.9') > 0);
  assert.ok(compareMarketplaceVersions('1.0.0', '1.0.0-beta.1') > 0);
  assert.equal(marketplaceKindLabel('plugin', 'zh-CN'), '插件');
  assert.equal(marketplaceKindLabel('mcp', 'zh-CN'), 'MCP');

  const locales = parseMarketplaceLocales({
    locales: { 'zh-Hans': { title: '简中标题', summary: '简中描述' } },
  });
  const picked = resolveMarketplaceLocalizedText('Fallback', 'Fallback desc', locales, 'zh-CN');
  assert.equal(picked.title, '简中标题');
  assert.equal(picked.description, '简中描述');
});

test('老宿主仅返回 name=kettu 的 mcp.status 时仍置顶内置 MCP，并兼容草稿与下架条目', () => {
  const legacyInstalled = buildInstalledSummary({
    mcpStatus: {
      servers: [
        { name: 'kettu', title: 'Kettu', running: true, error: null, tools: [{ name: 't1' }] },
      ],
    },
    settings: {
      marketplace: {
        mcp: [
          {
            id: 'a-first-alpha',
            name: 'alpha',
            title: 'Alpha Server',
            source: 'manual',
            version: null,
            on: true,
            spec: { type: 'stdio', command: 'npx', args: ['alpha'], env: [] },
          },
        ],
        skills: [],
      },
    },
  });
  const mcpOnly = filterInstalledItems(legacyInstalled.items, 'mcp', '', 'en');
  assert.equal(mcpOnly.length, 2);
  assert.equal(mcpOnly[0].builtIn, true);
  assert.equal(mcpOnly[0].id, 'builtin:kettu-mcp');
  assert.equal(mcpOnly[1].id, 'a-first-alpha');

  const withDraftAndTakenDown = parseMarketplacePublished({
    account: { name: 'Dev', email: 'dev@kettu.sh' },
    mine: {
      publisher: { handle: 'dev', since: '2026-12' },
      storage: { bytes: 0, limit: 1000 },
      listings: [
        {
          id: 'td00000001',
          handle: 'dev',
          slug: 'removed-item',
          name: 'Removed Item',
          kind: 'plugin',
          description: 'Taken down item.',
          visibility: 'public',
          official: false,
          current: null,
          versions: [],
          installs: { total: 5, week: 0, days: [] },
          takenDown: { reason: 'Policy violation', at: '2026-12-05' },
          updatedAt: '2026-12-05T00:00:00Z',
        },
      ],
    },
    drafts: [
      {
        id: 'd-1',
        path: '/tmp/my-skill',
        manifest: { slug: 'draft-skill', name: 'Draft Skill', kind: 'skill', description: 'In progress', version: '1.0.0', visibility: 'public' },
        error: 'Missing license header',
      },
    ],
    error: null,
  });

  assert.ok(withDraftAndTakenDown !== null);
  assert.equal(withDraftAndTakenDown.drafts.length, 1);
  assert.equal(withDraftAndTakenDown.drafts[0].isDraft, true);
  assert.equal(withDraftAndTakenDown.drafts[0].reviewStatus, 'not_approved');
  assert.equal(withDraftAndTakenDown.drafts[0].reviewDetail, 'Missing license header');
  assert.equal(withDraftAndTakenDown.items[0].reviewStatus, 'taken_down');
  assert.equal(withDraftAndTakenDown.items[0].reviewDetail, 'Policy violation');
  assert.equal(filterPublishedItems(withDraftAndTakenDown, '', 'en').length, 2);
});
