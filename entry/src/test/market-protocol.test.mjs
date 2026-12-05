import assert from 'node:assert/strict';
import test from 'node:test';
import {
  encodeMarketServer,
  encodeMarketSkill,
  MarketStore,
  parseBundlePlan,
  parseCommunityDirectory,
  parseCommunityListing,
  parseConnectStart,
  parseInstalledPluginList,
  parseMarketCatalog,
  parseMarketConnectionChange,
  parseMarketPublished,
  parseMarketSettings,
  parseMarketSkills,
  parseMcpDiscovery,
  parseMcpStatus,
  parsePluginPlan,
  parseWorkflowEntries,
} from '@kettu/kit';

test('MarketProtocol decodes catalog, skills, kept settings, and re-encodes servers/skills', () => {
  const catalog = parseMarketCatalog({
    sections: [
      {
        id: 'featured',
        items: [
          {
            id: 'github',
            title: 'GitHub',
            publisher: 'github',
            official: true,
            description: 'Manage repos, issues and PRs',
            version: '1.0.0',
            spec: { transport: 'http', url: 'https://api.githubcopilot.com/mcp' },
          },
        ],
      },
    ],
  });
  assert.equal(catalog.sections.length, 1);
  assert.equal(catalog.sections[0].id, 'featured');
  assert.equal(catalog.sections[0].items[0].title, 'GitHub');

  const skills = parseMarketSkills({
    catalog: [{ id: 'anthropics/skills/pdf', name: 'pdf', description: 'Work with PDFs', publisher: 'Anthropic', official: true }],
    builtIn: [{ name: 'kettu-guide', description: 'Guide' }],
    own: [{ agentId: 'claude-code', name: 'review', description: 'Code review', path: '~/.claude/skills/review' }],
  });
  assert.equal(skills.catalog.length, 1);
  assert.equal(skills.builtIn.length, 1);
  assert.equal(skills.own.length, 1);

  const settings = parseMarketSettings({
    marketplace: {
      mcp: [
        {
          id: 'github',
          name: 'github',
          title: 'GitHub',
          spec: { transport: 'http', url: 'https://api.githubcopilot.com/mcp' },
          agents: ['claude-code'],
          enabled: true,
        },
      ],
      skills: [
        {
          id: 'anthropics/skills/pdf',
          name: 'pdf',
          agents: 'all',
          enabled: true,
          source: { kind: 'catalog', id: 'anthropics/skills/pdf' },
        },
      ],
    },
  });
  assert.equal(settings.mcp.length, 1);
  assert.deepEqual(settings.mcp[0].agents, ['claude-code']);
  assert.equal(settings.skills[0].agents, 'all');

  const encodedServer = encodeMarketServer(settings.mcp[0]);
  assert.equal(encodedServer.id, 'github');
  assert.deepEqual(encodedServer.agents, ['claude-code']);
  const encodedSkill = encodeMarketSkill(settings.skills[0]);
  assert.equal(encodedSkill.id, 'anthropics/skills/pdf');
  assert.equal(encodedSkill.agents, 'all');
});

test('MarketProtocol decodes community directory, listing, plugins, MCP discovery, workflows, and published', () => {
  const dir = parseCommunityDirectory({
    signedIn: true,
    items: [
      {
        id: 'abcdefgh23',
        handle: 'kettu',
        slug: 'telegram-bot',
        name: 'Telegram Bot',
        kind: 'agent-plugin',
        description: 'Connect Telegram bots',
        installs: 420,
        version: '1.2.0',
        adds: [{ label: 'skills', items: ['telegram'] }],
      },
    ],
    yours: [],
    next: 'cursor-2',
  });
  assert.equal(dir.signedIn, true);
  assert.equal(dir.items.length, 1);
  assert.equal(dir.next, 'cursor-2');

  const listing = parseCommunityListing({
    state: 'listed',
    listing: {
      id: 'abcdefgh23',
      handle: 'kettu',
      slug: 'telegram-bot',
      name: 'Telegram Bot',
      kind: 'agent-plugin',
      description: 'Connect Telegram bots',
      version: '1.2.0',
      versions: ['1.1.0', '1.2.0'],
      installs: 420,
      updatedAt: '2026-12-01T00:00:00Z',
    },
  });
  assert.equal(listing.state, 'listed');
  assert.equal(listing.listing?.version, '1.2.0');
  assert.equal(listing.listing?.versions.length, 2);

  const bundle = parseBundlePlan({
    name: 'Starter Pack',
    version: '1.0.0',
    type: 'mcp',
    runs: 'node index.js',
    inputs: [{ key: 'TOKEN', title: 'API Token', secret: true, required: true, env: 'API_TOKEN' }],
  });
  assert.equal(bundle.name, 'Starter Pack');
  assert.equal(bundle.inputs[0].secret, true);

  const plugins = parseInstalledPluginList({
    plugins: [
      {
        id: 'p-1',
        enabled: true,
        source: { kind: 'kettu', id: 'abcdefgh23' },
        contents: {
          id: 'p-1',
          name: 'Telegram Bot',
          version: '1.2.0',
          skills: [{ id: 's1', name: 'Telegram' }],
          servers: [],
          commands: [],
          roles: [],
          workflows: [],
          themes: [],
          templates: [],
          permissions: ['network:api.telegram.org'],
        },
        kept: { skills: ['s1'], servers: [], workflows: [] },
      },
    ],
  });
  assert.equal(plugins.length, 1);
  assert.equal(plugins[0].contents.skills.length, 1);

  const plan = parsePluginPlan({
    token: 'tok-1',
    source: { kind: 'kettu', id: 'abcdefgh23' },
    contents: {
      id: 'p-1',
      name: 'Telegram Bot',
      permissions: ['network:api.telegram.org'],
    },
  });
  assert.equal(plan.token, 'tok-1');
  assert.equal(plan.contents.permissions[0], 'network:api.telegram.org');

  const discovery = parseMcpDiscovery({
    servers: [
      {
        id: 'disc-1',
        name: 'linear',
        spec: { transport: 'http', url: 'https://mcp.linear.app/mcp' },
        sources: [{ id: 'src-1', agentId: 'claude-code', path: '~/.claude.json', name: 'Claude Code' }],
      },
    ],
  });
  assert.equal(discovery.servers.length, 1);

  const status = parseMcpStatus({
    servers: [{ id: 'github', name: 'github', state: 'connected', tools: 12 }],
  });
  assert.equal(status.servers.length, 1);

  const workflows = parseWorkflowEntries({
    workflows: [
      {
        id: 'wf-1',
        source: 'official',
        workflow: {
          name: 'Code Review',
          description: 'Review pull requests',
          steps: [{ id: 's1', name: 'Analyze', by: 'agent', youReview: true }],
        },
      },
    ],
  }, 'en');
  assert.equal(workflows.length, 1);
  assert.equal(workflows[0].name, 'Code Review');
  assert.equal(workflows[0].steps[0].youReview, true);

  const published = parseMarketPublished({
    account: { name: 'Alice', email: 'alice@example.test' },
    mine: {
      publisher: { handle: 'alice' },
      listings: [{ id: 'm-1', kind: 'workflow', name: 'My Flow', slug: 'my-flow', versions: [{ version: '1.0.0', status: 'live' }] }],
    },
    drafts: [{ id: 'd-1', path: '~/drafts/skill', manifest: { kind: 'skill', name: 'Draft Skill', slug: 'draft-skill' } }],
  });
  assert.equal(published.account?.email, 'alice@example.test');
  assert.equal(published.listings.length, 1);
  assert.equal(published.drafts.length, 1);

  const start = parseConnectStart({
    kind: 'device',
    loginId: 'login-1',
    verificationUri: 'https://github.com/login/device',
    userCode: 'ABCD-1234',
    expiresAt: 1700000300000,
  });
  assert.equal(start.kind, 'device');
  assert.equal(start.userCode, 'ABCD-1234');
  const change = parseMarketConnectionChange({
    type: 'market.connectionChanged',
    serverId: 'github',
    connection: { state: 'connected', account: 'alice' },
  });
  assert.equal(change?.connection.state, 'connected');
  assert.equal(change?.connection.account, 'alice');
});

test('MarketStore loads catalog via open() and applies live host events', async () => {
  let changes = 0;
  const request = async (_hostId, method) => {
    if (method === 'market.catalog') {
      return {
        sections: [
          {
            id: 'featured',
            items: [
              {
                id: 'github',
                title: 'GitHub',
                publisher: 'github',
                official: true,
                description: 'GitHub MCP',
                version: '1.0.0',
                spec: { transport: 'http', url: 'https://api.githubcopilot.com/mcp' },
              },
            ],
          },
        ],
      };
    }
    if (method === 'market.skills') return { catalog: [], builtIn: [], agentOwn: [] };
    if (method === 'settings.get') return { marketplace: { mcp: [], skills: [] } };
    if (method === 'market.keys') return { keys: {} };
    if (method === 'market.connections') return { connections: {} };
    if (method === 'mcp.status') return { servers: [] };
    if (method === 'plugins.list') return { plugins: [] };
    if (method === 'plugins.agentOwn') return { plugins: [] };
    if (method === 'workflows.list') return { workflows: [] };
    if (method === 'market.community.list') return { signedIn: true, items: [], yours: [] };
    if (method === 'market.community.installed') return { standings: {} };
    if (method === 'market.account') return { account: { name: 'Alice', email: 'alice@example.test' } };
    if (method === 'mcp.discover') return { servers: [], errors: [] };
    if (method === 'mcp.checks') return {};
    return {};
  };

  const store = new MarketStore(
    'h1',
    request,
    { isZh: true, locale: 'zh-CN', hostName: 'DESKTOP', agentName: (id) => id },
    () => { changes++; },
  );

  await store.open();
  assert.equal(store.catalog?.sections.length, 1);
  assert.equal(store.catalog?.sections[0].items[0].id, 'github');
  assert.equal(changes > 0, true);

  store.handleEvent({
    type: 'market.connectionChanged',
    serverId: 'github',
    connection: { state: 'connected', account: 'alice' },
  });
  assert.equal(store.connections['github']?.state, 'connected');
  assert.equal(store.connections['github']?.account, 'alice');

  store.dispose();
});
