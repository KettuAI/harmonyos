import test from 'node:test';
import assert from 'node:assert/strict';

import {
  MARKETPLACE_PRIMARY_SPACES,
  buildBeforeYouInstallFacts,
  buildDiscoverSections,
  buildInstalledSummary,
  classifyMarketplaceInstallMode,
  computeAvatarInitial,
  computeDiscoverSearchCounts,
  computeUniqueMcpServerName,
  countYourPageNeedsYou,
  extractDomainLabel,
  filterItemsByPublisher,
  formatCompactInstalls,
  formatDiscoverMetaLine,
  formatDiscoverPublisherName,
  resolveMarketplaceAvatarDisplayName,
  formatShortMarketDate,
  parseBundlePlan,
  parseCommunityListingDetail,
  parseCommunityWorkflowDetail,
  parseDiscoverMcpInputs,
  parseExternalSkillsFromMarketSkills,
  parseInspectedPluginPlan,
  parseKeptMarketSkillsFromSettings,
  parseMarketplaceMcpCatalog,
  parseMarketplacePublished,
  parsePublishPlan,
  parseSkillFilesResult,
  parseSkillTerminalRows,
  parseSkillUpdatesResult,
  parseVersionFilesResult,
  parseAgentOwnPlugins,
  parseBuiltinSkillsResult,
  buildFixListingPrompt,
  formatRelativeMcpCallTime,
  resolveDiscoverTrustSignal,
} from '../main/ets/index.ts';

import {
  buildAddCommunityWorkflowParams,
  buildCommunityQueryParams,
  buildNewMcpServerEntry,
  buildPluginInspectCommunityParams,
  buildPublishFolderParams,
  buildRawMcpEditPutParams,
  buildSkillEditPutParams,
  buildWorkflowEnabledParams,
  toWirePublishKind,
} from '../../../entry/src/main/ets/state/MarketplaceProtocol.ts';

function makeDiscoverItem(overrides = {}) {
  return {
    id: 'item-1',
    slug: 'item-1',
    name: 'Test Item',
    description: 'Helps agents do work',
    kind: 'mcp',
    source: 'mcp-registry',
    publisher: 'Acme',
    official: false,
    trust: 'community',
    version: '1.0.0',
    installs: null,
    updatedAt: '2026-11-28T10:00:00Z',
    visibility: 'public',
    iconDataUrl: null,
    locales: {},
    websiteUrl: 'https://mcp.figma.com/sse',
    repositoryUrl: null,
    license: 'MIT',
    addsSummary: [],
    platformHint: null,
    actionVerb: 'install',
    steps: [],
    waits: [],
    allowedTools: [],
    runsHint: 'https://mcp.figma.com/sse',
    installed: false,
    ...overrides,
  };
}

test('two primary spaces stay Discover and Installed in order', () => {
  assert.deepEqual(Array.from(MARKETPLACE_PRIMARY_SPACES), ['discover', 'installed']);
});

test('D2 single trust signal: verified badge OR community installs, never both', () => {
  const officialItem = makeDiscoverItem({
    source: 'community',
    publisher: 'kettu-labs',
    official: true,
    trust: 'official',
    installs: 4200,
    kind: 'plugin',
  });
  assert.deepEqual(resolveDiscoverTrustSignal(officialItem), { kind: 'verified', installs: null });
  assert.equal(formatDiscoverPublisherName(officialItem), 'Kettu');
  assert.equal(formatDiscoverMetaLine(officialItem, false, 'en'), 'Kettu · Plugin');
  assert.equal(formatDiscoverMetaLine(officialItem, true, 'en'), 'Kettu');

  const communityItem = makeDiscoverItem({
    source: 'community',
    publisher: 'linus',
    official: false,
    trust: 'community',
    installs: 1240,
    kind: 'skill',
  });
  assert.deepEqual(resolveDiscoverTrustSignal(communityItem), { kind: 'installs', installs: 1240 });
  assert.equal(formatDiscoverPublisherName(communityItem), '@linus');
  assert.equal(formatDiscoverMetaLine(communityItem, false, 'en'), '@linus · Skill · 1.2k installs');
  assert.equal(formatDiscoverMetaLine(communityItem, true, 'en'), '@linus · 1.2k installs');

  const registryMcp = makeDiscoverItem({
    source: 'registry',
    publisher: 'Figma',
    official: false,
    trust: 'community',
    installs: 999,
    kind: 'mcp',
  });
  assert.deepEqual(resolveDiscoverTrustSignal(registryMcp), { kind: 'none', installs: null });
  assert.equal(formatCompactInstalls(640, 'en'), '640 installs');
  assert.equal(formatCompactInstalls(640, 'zh-CN'), '640 次安装');
  assert.equal(extractDomainLabel('https://mcp.figma.com/v1'), 'figma.com');
  assert.equal(formatShortMarketDate('2026-11-28T00:00:00Z', 'en'), 'Nov 28');
  assert.equal(formatShortMarketDate('2026-11-28T00:00:00Z', 'zh-CN'), '11月28日');
});

test('use-based Discover sections group catalog items honestly and split workflows by origin', () => {
  const items = [
    makeDiscoverItem({ id: 'gh', name: 'GitHub', kind: 'mcp', sectionId: 'featured', category: 'development', official: true, trust: 'official' }),
    makeDiscoverItem({ id: 'figma', name: 'Figma', kind: 'mcp', category: 'design', official: true, trust: 'official' }),
    makeDiscoverItem({ id: 'notion', name: 'Notion', kind: 'mcp', category: 'documents', official: true, trust: 'official' }),
    makeDiscoverItem({ id: 'tg', name: 'Telegram Bot', kind: 'plugin', addsGroups: [{ label: 'Channels', items: ['Telegram'] }], official: true, trust: 'official' }),
    makeDiscoverItem({ id: 'wf-official', name: 'Ship PR', kind: 'workflow', source: 'community', official: true, trust: 'official' }),
    makeDiscoverItem({ id: 'wf-comm', name: 'Triage Bugs', kind: 'workflow', source: 'community', publisher: 'ada', official: false, trust: 'community', installs: 310 }),
  ];

  const allSections = buildDiscoverSections(items, 'all');
  const ids = allSections.map((s) => s.id);
  assert.ok(ids.includes('featured'));
  assert.ok(ids.includes('development'));
  assert.ok(ids.includes('design'));
  assert.ok(ids.includes('documents'));
  assert.ok(ids.includes('bots'));
  assert.ok(ids.includes('community'));

  const wfSections = buildDiscoverSections(items, 'workflow');
  assert.deepEqual(wfSections.map((s) => s.id), ['from_kettu', 'community']);
  assert.equal(wfSections[0].items[0].id, 'wf-official');
  assert.equal(wfSections[1].items[0].id, 'wf-comm');

  const counts = computeDiscoverSearchCounts(items, 't', 'en');
  assert.equal(counts.all, counts.plugin + counts.skill + counts.mcp + counts.workflow);

  const byAda = filterItemsByPublisher(items, '@ada', 'en');
  assert.equal(byAda.length, 1);
  assert.equal(byAda[0].id, 'wf-comm');
});

test('install classification, unique MCP server name, and Before you install facts', () => {
  const skill = makeDiscoverItem({ kind: 'skill', allowedTools: [] });
  assert.equal(classifyMarketplaceInstallMode(skill, null), 'one_tap_skill');

  const workflow = makeDiscoverItem({ kind: 'workflow', steps: ['Plan', 'Review'], waits: ['Review'] });
  assert.equal(classifyMarketplaceInstallMode(workflow, null), 'one_tap_workflow');

  const plugin = makeDiscoverItem({ kind: 'plugin', source: 'community' });
  assert.equal(classifyMarketplaceInstallMode(plugin, null), 'plugin_consent');

  const mcpOauth = makeDiscoverItem({
    kind: 'mcp',
    name: 'Figma',
    oauthFlow: 'browser',
    specType: 'http',
    specRaw: {
      type: 'http',
      url: 'https://mcp.figma.com/mcp',
      oauth: { flow: 'browser' },
    },
  });
  assert.equal(classifyMarketplaceInstallMode(mcpOauth, null), 'mcp_sheet');

  const facts = buildBeforeYouInstallFacts(mcpOauth, null, null, null, 'MacBook Pro', 'en');
  assert.equal(facts.length, 2);
  assert.equal(facts[0].id, 'oauth_browser');
  assert.ok(facts[0].title.includes('MacBook Pro'));
  assert.equal(facts[1].id, 'remote');
  assert.ok(facts[1].subtitle.includes('figma.com'));

  // Unique server name avoids reserved `kettu` and duplicates
  assert.equal(computeUniqueMcpServerName('io.github.github/github-mcp-server', []), 'github');
  assert.equal(computeUniqueMcpServerName('io.github.github/github-mcp-server', ['github']), 'github-2');
  assert.equal(computeUniqueMcpServerName('kettu', []), 'kettu-2');

  const inputs = parseDiscoverMcpInputs({
    type: 'stdio',
    command: 'npx',
    env: [
      { name: 'GITHUB_TOKEN', title: 'GitHub token', input: true, secret: true, required: true },
      { name: 'NODE_ENV', value: 'production', input: false },
    ],
  });
  assert.equal(inputs.length, 1);
  assert.equal(inputs[0].name, 'GITHUB_TOKEN');
  assert.equal(inputs[0].secret, true);
  assert.equal(inputs[0].location, 'env');
});

test('wire decoders parse listing detail, workflow, plugin plan, bundle plan, skill files, published, and publish plan', () => {
  const listing = parseCommunityListingDetail({
    state: 'listed',
    icon: 'data:image/png;base64,AAAA',
    listing: {
      id: 'lst-1',
      name: 'Linear Bridge',
      handle: 'kettu-labs',
      slug: 'linear-bridge',
      kind: 'mcp-server',
      description: 'Connect Linear issues',
      about: 'Full issue triage and sync.',
      official: true,
      version: '1.2.0',
      versions: ['1.2.0', '1.1.0'],
      installs: 880,
      updatedAt: '2026-12-01T00:00:00Z',
      adds: [{ label: 'Commands', items: ['triage'] }],
    },
    server: {
      id: 'kettu:lst-1',
      title: 'Linear',
      version: '1.2.0',
      website: 'https://linear.app',
      spec: { type: 'http', url: 'https://mcp.linear.app', oauth: { flow: 'browser' } },
    },
    bundle: { from: 'upload', size: 12345 },
  });
  assert.ok(listing !== null);
  assert.equal(listing.state, 'listed');
  assert.equal(listing.hasBundle, true);
  assert.equal(listing.serverOauthFlow, 'browser');
  assert.equal(classifyMarketplaceInstallMode(makeDiscoverItem({ kind: 'mcp' }), listing), 'mcp_bundle');

  const gone = parseCommunityListingDetail({ state: 'taken-down' });
  assert.equal(gone?.state, 'taken-down');

  const wf = parseCommunityWorkflowDetail({
    version: '1.0.0',
    problem: null,
    workflow: {
      worktree: true,
      steps: [
        { id: 'plan', name: 'Draft plan', by: 'agent', description: 'Outline changes' },
        { id: 'approve', name: 'Review plan', by: 'you', review: true },
      ],
    },
  });
  assert.equal(wf?.worktree, true);
  assert.equal(wf?.steps.length, 2);
  assert.equal(wf?.steps[1].waitsForYou, true);

  const pluginPlan = parseInspectedPluginPlan({
    token: 'tok-99',
    replaces: '1.0.0',
    contents: {
      name: 'ship-kit',
      title: 'Ship Kit',
      commands: [{ name: 'ship', title: 'Ship', description: 'Open PR' }],
      roles: [{ name: 'reviewer', title: 'Reviewer', description: 'Check diffs' }],
      permissions: ['network:api.github.com'],
      script: { entry: 'index.js' },
      warnings: ['Uses network access'],
    },
  });
  assert.equal(pluginPlan?.token, 'tok-99');
  assert.equal(pluginPlan?.commands.length, 1);
  assert.equal(pluginPlan?.roles.length, 1);
  assert.equal(pluginPlan?.hasScript, true);

  const bundle = parseBundlePlan({
    token: 'btok-1',
    name: 'Local DB',
    version: '0.2.0',
    type: 'node',
    runs: 'node server.js',
    inputs: [{ key: 'DB_URL', title: 'Database URL', type: 'string', secret: true, required: true }],
    previous: { DB_URL: 'postgres://localhost/app' },
  });
  assert.equal(bundle?.token, 'btok-1');
  assert.equal(bundle?.inputs.length, 1);
  assert.equal(bundle?.previous.DB_URL, 'postgres://localhost/app');

  const files = parseSkillFilesResult({
    name: 'pr-review',
    description: 'Review PRs',
    skillMd: '# PR Review\nCheck tests.',
    files: [{ path: 'SKILL.md', size: 24 }],
    truncated: false,
  });
  assert.equal(files?.files.length, 1);

  const keptSkills = parseKeptMarketSkillsFromSettings({
    marketplace: {
      skills: [{ id: 's1', name: 'pr-review', description: 'Review PRs', source: 'catalog', origin: 'kettu', on: true, agents: 'all' }],
    },
  });
  assert.equal(keptSkills.length, 1);
  assert.equal(keptSkills[0].agents, 'all');

  const pubPlan = parsePublishPlan({
    ask: {
      item: { name: 'My Skill', slug: 'my-skill', kind: 'skill', description: 'Helpful skill' },
      visibility: 'public',
      folder: '/tmp/my-skill',
      files: ['SKILL.md'],
      bytes: 512,
      publisher: { suggested: 'amigoer' },
    },
    problems: [],
  });
  assert.equal(pubPlan?.hasAsk, true);
  assert.equal(pubPlan?.suggestedHandle, 'amigoer');

  const published = parseMarketplacePublished({
    account: { id: 'acc-1', email: 'a@kettu.sh' },
    mine: {
      publisher: { handle: 'amigoer', since: '2026-01-10' },
      listings: [
        {
          id: 'p1',
          name: 'Rejected Skill',
          slug: 'rejected-skill',
          kind: 'skill',
          visibility: 'public',
          versions: [{ version: '1.0.0', status: 'refused', refusal: { reason: 'Missing description' } }],
          installs: { total: 10, week: 2, days: [0, 1, 2] },
        },
      ],
    },
    drafts: [{ id: 'd1', name: 'Draft Flow', kind: 'workflow', path: '/tmp/wf' }],
  });
  assert.equal(countYourPageNeedsYou(published), 2);
  assert.deepEqual(published?.items[0].installsDays, [0, 1, 2]);
  assert.equal(computeAvatarInitial('Alice', 'alice', 'a@kettu.sh'), 'A');
  assert.equal(computeAvatarInitial(null, '@dev', null), 'D');
  assert.equal(resolveMarketplaceAvatarDisplayName('Amigoer', null, 'a@kettu.sh', null, 'devhandle'), 'Amigoer');
  assert.equal(resolveMarketplaceAvatarDisplayName(null, 'Local User', null, 'u@kettu.sh', 'devhandle'), 'Local User');
  assert.equal(resolveMarketplaceAvatarDisplayName(null, null, 'builder@kettu.sh', null, 'devhandle'), 'builder');
  assert.equal(resolveMarketplaceAvatarDisplayName(null, null, null, null, 'devhandle'), '@devhandle');
  assert.equal(resolveMarketplaceAvatarDisplayName(null, null, null, null, null), '');
});

test('MCP catalog parser preserves oauthFlow, specRaw, and sectionId while installed summary separates problemCount', () => {
  const catalog = parseMarketplaceMcpCatalog({
    sections: [
      {
        id: 'featured',
        items: [
          {
            id: 'figma',
            title: 'Figma',
            description: 'Read designs',
            version: '1.0.0',
            website: 'https://figma.com',
            spec: { type: 'http', url: 'https://mcp.figma.com', oauth: { flow: 'browser' } },
          },
        ],
      },
    ],
  });
  assert.equal(catalog.length, 1);
  assert.equal(catalog[0].sectionId, 'featured');
  assert.equal(catalog[0].oauthFlow, 'browser');
  assert.ok(catalog[0].specRaw !== null);

  const summary = buildInstalledSummary({
    settings: {
      marketplace: {
        mcp: [{ id: 'figma', name: 'figma', title: 'Figma', on: true, agents: 'all', spec: { type: 'http', url: 'https://mcp.figma.com', oauth: { flow: 'browser' } } }],
      },
    },
    connections: {
      figma: { state: 'needs-reconnect', message: 'Token expired' },
    },
    mcpDiscovery: {
      servers: [{ id: 'ext-1', name: 'postgres', spec: { type: 'stdio', command: 'npx' }, sources: [{ id: 's1', imported: false }], existing: [] }],
    },
  });
  assert.equal(summary.problemCount, 1);
  assert.ok(summary.attentionCount >= 1);
});

test('MarketplaceProtocol builders match Kettu origin/dev host RPC parameter names', () => {
  const communityParams = buildCommunityQueryParams({ q: 'figma', kind: 'plugin', publisher: '@kettu-labs', refresh: true });
  assert.equal(communityParams.q, 'figma');
  assert.equal('query' in communityParams, false);
  assert.equal(communityParams.kind, 'agent-plugin');
  assert.equal(communityParams.publisher, 'kettu-labs');
  assert.equal(toWirePublishKind('mcp'), 'mcp-server');

  const wfAdd = buildAddCommunityWorkflowParams('wf-1', true);
  assert.deepEqual(wfAdd, { id: 'wf-1', approve: true });

  const skillPut = buildSkillEditPutParams([
    { id: 's1', name: 'Review', description: 'Check code', source: 'catalog', origin: 'kettu', version: '1.0.0', agents: 'all', on: true },
  ]);
  assert.equal(skillPut.patch.marketplace.skillsEdit.put.length, 1);

  const mcpEntry = buildNewMcpServerEntry('figma', 'figma', 'Figma', 'registry', '1.0.0', { type: 'http' }, 'all');
  const mcpPut = buildRawMcpEditPutParams([mcpEntry]);
  assert.equal(mcpPut.patch.marketplace.mcpEdit.put[0].id, 'figma');

  assert.deepEqual(buildPluginInspectCommunityParams('p1'), { source: { kind: 'kettu', id: 'p1' } });
  assert.deepEqual(buildWorkflowEnabledParams('wf-1', false), { workflowId: 'wf-1', enabled: false });
  assert.deepEqual(buildPublishFolderParams('/tmp/a', 'public', 'Initial', '@alice'), {
    path: '/tmp/a',
    visibility: 'public',
    notes: 'Initial',
    handle: 'alice',
  });
});

test('Marketplace decoders parse skill terminal, built-in skills, external skills, own plugins, updates, version files, and helpers', () => {
  const termRows = parseSkillTerminalRows([
    { agentId: 'claude-code', dir: '/Users/dev/.claude/skills', on: true, syncedCount: 4, conflicts: ['custom'], error: null },
  ]);
  assert.equal(termRows.length, 1);
  assert.equal(termRows[0].syncedCount, 4);
  assert.deepEqual(termRows[0].conflicts, ['custom']);

  const builtins = parseBuiltinSkillsResult({
    skills: [
      { name: 'kettu-artifacts', description: 'Create artifacts', enabled: true, group: 'artifacts', disabledByGroup: false, skillMd: '# Artifacts', files: [{ path: 'SKILL.md', size: 120 }] },
    ],
  });
  assert.equal(builtins.length, 1);
  assert.equal(builtins[0].group, 'artifacts');
  assert.equal(builtins[0].files.length, 1);

  const extSkills = parseExternalSkillsFromMarketSkills(
    {
      own: [
        { name: 'kept-one', path: '/a', agentId: 'codex', description: 'Already kept' },
        { name: 'fresh-one', path: '/b', agentId: 'claude-code', description: 'New external skill' },
      ],
    },
    ['kept-one'],
  );
  assert.equal(extSkills.length, 1);
  assert.equal(extSkills[0].name, 'fresh-one');

  const ownPlugins = parseAgentOwnPlugins({
    plugins: [{ id: 'review@official', harness: 'claude-code', agentId: 'claude-code', version: '1.0.0', scope: 'user', enabled: true, projectPath: null }],
  });
  assert.equal(ownPlugins.length, 1);
  assert.equal(ownPlugins[0].harness, 'claude-code');

  const updates = parseSkillUpdatesResult({
    updates: { s1: { id: 's1', current: '1.0.0', latest: '1.1.0', hasUpdate: true } },
  });
  assert.equal(updates.s1.hasUpdate, true);
  assert.equal(updates.s1.latest, '1.1.0');

  const files = parseVersionFilesResult({
    files: [{ path: 'SKILL.md', size: 320 }, { path: 'manifest.json', bytes: 180 }],
  });
  assert.equal(files.length, 2);
  assert.equal(files[1].size, 180);

  const now = 1_700_000_000_000;
  assert.equal(formatRelativeMcpCallTime(now - 5 * 60 * 1000, now, 'en'), '5m ago');
  assert.equal(formatRelativeMcpCallTime(now - 2 * 3600 * 1000, now, 'zh-CN'), '2 小时前');

  const promptEn = buildFixListingPrompt('My Skill', 'Missing license', '/tmp/my-skill', 'en');
  assert.ok(promptEn.includes('My Skill'));
  assert.ok(promptEn.includes('Missing license'));
  assert.ok(promptEn.includes('/tmp/my-skill'));
});
