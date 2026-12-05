import assert from 'node:assert/strict';
import test from 'node:test';
import {
  buildMarketSections,
  bundlePlanSplit,
  communityKeptId,
  communityListingOfId,
  compareMarketVersion,
  formatCompactInstalls,
  formatMarketFoldText,
  isGitHubRepoUrl,
  isWorkflowFileUrl,
  listPluginPermissions,
  marketAgentsFromChosen,
  marketAgentsIds,
  marketAgentsSetting,
  marketServerNameForId,
  marketTitle,
  pluginTagsFromAdds,
  pluginTagsFromContents,
  shortHomePath,
  standingUpdateVersion,
} from '../main/ets/index.ts';

test('marketTitle formats lowercase slugs with acronyms while preserving styled titles', () => {
  assert.equal(marketTitle('pdf'), 'PDF');
  assert.equal(marketTitle('mcp-server-chrome-devtools'), 'MCP server chrome devtools');
  assert.equal(marketTitle('skill-creator'), 'Skill creator');
  assert.equal(marketTitle('Sentry'), 'Sentry');
});

test('marketServerNameForId derives safe unique names avoiding kept collisions', () => {
  const kept = [
    { id: 'github', name: 'github', title: 'GitHub', spec: { transport: 'http', url: 'https://api.githubcopilot.com/mcp' }, agents: 'all', enabled: true },
    { id: 'github-2', name: 'github-2', title: 'GitHub 2', spec: { transport: 'http', url: 'https://api.githubcopilot.com/mcp' }, agents: 'all', enabled: true },
  ];
  assert.equal(marketServerNameForId('com.github/github', kept), 'github-3');
  assert.equal(marketServerNameForId('Sentry.IO/mcp', kept), 'mcp');
});

test('compareMarketVersion and standingUpdateVersion compare semver strings', () => {
  assert.equal(compareMarketVersion('1.2.0', '1.1.9') > 0, true);
  assert.equal(compareMarketVersion('2.0.0', '2.0.0'), 0);
  assert.equal(compareMarketVersion('1.0.0-beta.1', '1.0.0') < 0, true);
  assert.equal(
    standingUpdateVersion({ state: 'listed', current: '1.4.0', versions: ['1.3.2', '1.4.0'] }, '1.3.2'),
    '1.4.0',
  );
  assert.equal(
    standingUpdateVersion({ state: 'listed', current: '1.4.0', versions: ['1.4.0'] }, '1.4.0'),
    undefined,
  );
});

test('marketAgents helpers respect skill-capable agents and collapse full selections to all', () => {
  const allAgents = ['claude-code', 'codex', 'gemini', 'opencode'];
  assert.deepEqual(marketAgentsIds('all', allAgents, false), allAgents);
  const minusCodex = marketAgentsSetting('all', 'codex', false, allAgents, false);
  assert.deepEqual(minusCodex, ['claude-code', 'gemini', 'opencode']);
  const backToAll = marketAgentsSetting(minusCodex, 'codex', true, allAgents, false);
  assert.equal(backToAll, 'all');
  assert.equal(marketAgentsFromChosen(allAgents, allAgents, false), 'all');
});

test('communityKeptId and communityListingOfId round-trip base32 listing IDs', () => {
  const keptId = communityKeptId('abcdefgh23');
  assert.equal(keptId, 'kettu:abcdefgh23');
  assert.equal(communityListingOfId(keptId), 'abcdefgh23');
  assert.equal(communityListingOfId('github'), undefined);
});

test('bundlePlanSplit separates env variables from positional args', () => {
  const plan = {
    name: 'Dev Bundle',
    version: '1.0.0',
    type: 'mcp',
    runs: 'node server.js',
    inputs: [
      { key: 'org', title: 'Org', type: 'string', secret: false, required: true, multiple: false, args: true },
      { key: 'token', title: 'Token', type: 'string', secret: true, required: true, multiple: false, env: 'API_TOKEN', args: false },
    ],
  };
  const split = bundlePlanSplit(plan, { org: 'kettu', token: 'sec_123' });
  assert.deepEqual(split.args, { org: 'kettu' });
  assert.deepEqual(split.env, { API_TOKEN: 'sec_123' });
});

test('plugin tags and permission summaries match plugin contents', () => {
  const tags = pluginTagsFromContents({
    id: 'p1',
    name: 'Dev Pack',
    titles: {},
    descriptions: {},
    skills: [{ id: 's1', name: 'Review' }],
    servers: [{ id: 'm1', name: 'GitHub', spec: { transport: 'http', url: 'https://api.githubcopilot.com/mcp' } }],
    commands: [],
    roles: [],
    workflows: [{ id: 'wf1', name: 'Triage' }],
    themes: [],
    templates: [],
    permissions: ['network:api.github.com', 'fs:read', 'shell'],
    settings: [],
    tools: [],
    hooks: false,
    warnings: [],
  });
  assert.deepEqual(tags.map(t => `${t.kind}:${t.count}`), ['skill:1', 'server:1', 'workflow:1']);

  const addsTags = pluginTagsFromAdds([
    { label: 'skills', items: ['review'] },
    { label: 'servers', items: ['github'] },
  ]);
  assert.deepEqual(addsTags.map(t => t.kind), ['skill', 'server']);

  const perms = listPluginPermissions(['network:api.github.com', 'fs:read', 'shell']);
  assert.equal(perms.length, 3);
  assert.equal(perms[0].raw, 'network:api.github.com');
});

test('buildMarketSections builds featured, category groups, and search results', () => {
  const githubServer = {
    id: 'github',
    title: 'GitHub',
    publisher: 'github',
    official: true,
    description: 'Connect AI assistants to GitHub',
    version: '1.0.0',
    spec: { transport: 'http', url: 'https://api.githubcopilot.com/mcp' },
  };
  const postgresServer = {
    id: 'postgres',
    title: 'Postgres',
    publisher: 'postgres',
    official: false,
    description: 'Query databases',
    version: '1.0.0',
    spec: { transport: 'stdio', command: 'npx', args: ['-y', '@modelcontextprotocol/server-postgres'] },
  };
  const catalog = {
    sections: [
      { id: 'featured', items: [githubServer] },
      { id: 'development', items: [githubServer] },
      { id: 'data', items: [postgresServer] },
    ],
  };
  const skills = {
    catalog: [
      {
        id: 'anthropics/skills/pdf',
        name: 'pdf',
        description: 'Read and create PDFs',
        publisher: 'Anthropic',
        official: true,
        repository: 'https://github.com/anthropics/skills',
        path: 'pdf',
      },
    ],
    builtIn: [],
    agentOwn: [],
  };

  const allSections = buildMarketSections(catalog, skills, undefined, 'all', '');
  assert.equal(allSections[0].id, 'featured');
  assert.equal(allSections[0].items.length, 2);
  assert.equal(allSections.some(s => s.titleKey === 'fromAnthropic'), true);
  assert.equal(allSections.some(s => s.titleKey === 'development'), true);
  assert.equal(allSections.some(s => s.titleKey === 'data'), true);

  const searchSections = buildMarketSections(catalog, skills, undefined, 'all', 'github');
  assert.equal(searchSections.length, 1);
  assert.equal(searchSections[0].items[0].key, 'mcp:github');
  assert.equal(searchSections[0].items[0].server?.id, 'github');
});

test('URL, path, fold text, and compact install formatting helpers', () => {
  assert.equal(isGitHubRepoUrl('https://github.com/KettuAI/Kettu'), true);
  assert.equal(isGitHubRepoUrl('https://example.com/foo/bar'), false);
  assert.equal(isWorkflowFileUrl('https://raw.githubusercontent.com/org/repo/main/workflow.json'), true);
  assert.equal(isWorkflowFileUrl('https://github.com/org/repo'), false);
  assert.equal(shortHomePath('/Users/alice/projects/app'), '~/projects/app');
  assert.equal(formatCompactInstalls(1240, true), '1.2K 次安装');
  assert.equal(formatCompactInstalls(950, false), '950 installs');
  assert.equal(formatMarketFoldText(['Chrome DevTools MCP'], 4, false, true), 'Chrome DevTools MCP 等 4 个');
  assert.equal(formatMarketFoldText(['Chrome DevTools MCP', 'Linear'], 4, false, false), 'Chrome DevTools MCP, Linear and 2 more');
});
