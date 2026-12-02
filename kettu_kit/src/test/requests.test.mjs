import test from 'node:test';
import assert from 'node:assert/strict';
import {
  buildElicitationValues,
  canDrawElicitationForm,
  canSubmitElicitationForm,
  canUndoMcpChange,
  canUndoSettingsChange,
  ConversationRows,
  createElicitationDraft,
  diffPlanLines,
  dockOpenRequests,
  extractPlanSteps,
  formatCountdown,
  isNewMarketListing,
  isNewMarketVersion,
  isRiskyPermission,
  isValidPublisherHandle,
  mcpChangeTurnsOn,
  permissionSubject,
  planBuildOptions,
  planDiffStats,
  planFeedbackOption,
  preferredPlanOptionId,
  projectMcpIsWhole,
  projectMcpWaits,
  questionHeaderNote,
  questionStepTitle,
  splitRecommendedLabel,
  validateElicitationField,
  waitingOpenRequests,
} from '../main/ets/index.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';

const summary = () => ({
  id: 'session-1',
  agentId: 'claude-code',
  projectPath: '/repo/app',
  title: 'Session',
  status: 'awaiting_permission',
  attention: 'permission',
  updatedAt: 1000,
});

function openEntries(client, entries) {
  const reqs = client.openSession('session-1');
  client.receive({ type: 'response', id: reqs[0].id, result: null });
  return client.receive({
    type: 'response',
    id: reqs[1].id,
    result: { session: summary(), entries, seq: 0 },
  });
}

test('PlanDiff computes LCS line diffs, stats, and extracts plan steps cleanly', () => {
  const prev = '# Plan\n1. Read **files**\n2. Edit `foo.ts`\nDone';
  const curr = '# Plan\n1. Read **files**\n2. Refactor `foo.ts`\n3. Add tests\nDone';
  const lines = diffPlanLines(prev, curr);
  const stats = planDiffStats(lines);
  assert.equal(stats.removed, 1);
  assert.equal(stats.added, 2);
  assert.deepEqual(extractPlanSteps(curr), ['Read files', 'Refactor foo.ts', 'Add tests']);
  assert.deepEqual(extractPlanSteps('- [x] First\n- [ ] Second'), ['First', 'Second']);
});

test('Question helpers split recommended labels and format headers/steps', () => {
  assert.deepEqual(splitRecommendedLabel('SQLite (Recommended)'), { text: 'SQLite', recommended: true });
  assert.deepEqual(splitRecommendedLabel('原生方案（推荐）'), { text: '原生方案', recommended: true });
  assert.deepEqual(splitRecommendedLabel('Postgres'), { text: 'Postgres', recommended: false });
  assert.equal(questionStepTitle({ header: 'Database', prompt: 'Which DB?', multiSelect: false, choices: [] }, 0, false), 'Database');
  assert.equal(questionStepTitle({ prompt: 'Which DB?', multiSelect: false, choices: [] }, 1, true), '问题 2');
  assert.equal(questionHeaderNote({ header: 'Same', prompt: 'Same', multiSelect: false, choices: [] }), undefined);
  assert.equal(questionHeaderNote({ header: 'Scope', prompt: 'Pick a scope', multiSelect: false, choices: [] }), 'Scope');
});

test('Elicitation form draft validates field constraints and encodes integer/number/bool/list values', () => {
  const fields = [
    { key: 'email', title: 'Email', required: true, kind: 'text', format: 'email', defaultText: 'bad' },
    { key: 'port', title: 'Port', required: true, kind: 'number', integer: true, minimum: 1, maximum: 65535, defaultNumber: 8080 },
    { key: 'tls', title: 'TLS', required: false, kind: 'boolean', defaultBoolean: true },
    { key: 'env', title: 'Env', required: true, kind: 'choice', choices: [{ value: 'prod', label: 'Prod' }], defaultChoice: 'prod' },
    { key: 'scopes', title: 'Scopes', required: true, kind: 'choices', minItems: 1, choices: [{ value: 'read', label: 'Read' }], defaultChoices: ['read'] },
  ];
  assert.equal(canDrawElicitationForm(fields), true);
  assert.equal(canDrawElicitationForm([...fields, { key: 'x', title: 'X', required: false, kind: 'unsupported' }]), false);

  const draft = createElicitationDraft(fields);
  assert.equal(validateElicitationField(fields[0], draft), 'invalid_email');
  assert.equal(canSubmitElicitationForm(fields, draft), false);
  draft.texts.email = 'dev@kettu.sh';
  assert.equal(validateElicitationField(fields[0], draft), undefined);
  assert.equal(canSubmitElicitationForm(fields, draft), true);

  const values = buildElicitationValues(fields, draft);
  const client = new LiveSessions('h', 'Desk');
  const req = client.respondWithValues('session-1', 'req-1', values);
  assert.equal(req.method, 'permissions.respond');
  assert.deepEqual(req.params, {
    sessionId: 'session-1',
    requestId: 'req-1',
    values: { email: 'dev@kettu.sh', port: 8080, tls: true, env: 'prod', scopes: ['read'] },
  });
});

test('OpenRequests classifies risky commands, plan modes, inline vs dock, and workflow suggestion suppression', () => {
  assert.equal(isRiskyPermission('execute', 'rm -rf /tmp/build'), true);
  assert.equal(isRiskyPermission('execute', 'git status'), false);
  assert.equal(isRiskyPermission('delete', 'foo.txt'), true);
  assert.equal(formatCountdown(125000, 0), '2:05');

  const planOpts = [
    { optionId: 'auto', label: 'Auto', kind: 'allow_once', tone: 'primary', preferred: true },
    { optionId: 'bypass', label: 'Full access', kind: 'allow_once', tone: 'secondary' },
    { optionId: 'keep', label: 'Keep planning', kind: 'reject_once', tone: 'danger', takesNote: true },
  ];
  assert.deepEqual(planBuildOptions(planOpts).map(o => o.optionId), ['auto']);
  assert.equal(preferredPlanOptionId(planOpts), 'auto');
  assert.equal(planFeedbackOption(planOpts)?.optionId, 'keep');

  assert.equal(
    permissionSubject({ requestId: 'r', sessionId: 's', actionKind: 'edit', title: 'Edit', filePath: '/repo/app/src/a.ts', summary: '', options: [] }, '/repo/app'),
    'src/a.ts',
  );
  assert.equal(isValidPublisherHandle('@kettu-dev'), true);
  assert.equal(isValidPublisherHandle('Bad_Handle'), false);
});

test('LiveSessions decodes all 17 in-session approval and interactive request entry types', () => {
  const client = new LiveSessions('host-1', 'WorkMac');
  const wireEntries = [
    // 1. Plan approval tool
    {
      id: 'e-plan', kind: 'tool', title: 'Approve plan', toolKind: 'other', status: 'in_progress', planVersion: 2,
      permission: {
        requestId: 'req-plan',
        plan: { markdown: '1. Step one\n2. Step two', previous: '1. Step one' },
        options: [
          { id: 'auto', name: 'Auto', kind: 'allow_once', preferred: true },
          { id: 'revise', name: 'Keep planning', kind: 'reject_once', note: true },
        ],
      },
    },
    // 2. MCP elicitation form
    {
      id: 'e-form', kind: 'tool', title: 'Form', toolKind: 'other', status: 'in_progress',
      permission: {
        requestId: 'req-form',
        options: [{ id: 'deny', name: 'Decline', kind: 'reject_once' }],
        elicitation: {
          kind: 'form', server: 'linear', message: 'Pick project',
          fields: [{ key: 'team', title: 'Team', type: 'text', required: true }],
        },
      },
    },
    // 3. MCP elicitation URL
    {
      id: 'e-url', kind: 'tool', title: 'Auth', toolKind: 'other', status: 'in_progress',
      permission: {
        requestId: 'req-url',
        options: [{ id: 'open', name: 'Open', kind: 'allow_once' }, { id: 'deny', name: 'Decline', kind: 'reject_once' }],
        elicitation: { kind: 'url', server: 'github', message: 'Sign in', url: 'https://github.com/login' },
      },
    },
    // 4. Device access
    { id: 'e-dev', kind: 'device_access', deviceId: 'sim-1', deviceName: 'iPhone 16', expiresAt: 5000 },
    // 5. Project MCP (whole project settings, calm)
    { id: 'e-pmcp', kind: 'project_mcp', servers: [{ name: 'db', target: 'npx db-mcp' }], files: ['.mcp.json'], items: [{ kind: 'env', target: 'API_URL' }] },
    // 6. Project hooks
    { id: 'e-hooks', kind: 'project_hooks', hooks: [{ event: 'PreToolUse', target: './lint.sh' }] },
    // 7. MCP change (switch, settled + undoable)
    {
      id: 'e-mcpc', kind: 'mcp_change', action: 'switch',
      items: [{ serverId: 's1', title: 'GitHub', target: { kind: 'server' }, from: false, to: true }],
      restore: [{ serverId: 's1' }], expiresAt: 9000,
      outcome: { kind: 'done', undone: false, stale: false },
    },
    // 8. Browser origin
    { id: 'e-site', kind: 'browser_origin', origin: 'https://docs.kettu.sh', expiresAt: 6000 },
    // 9. Computer app
    { id: 'e-app', kind: 'computer_app', appName: 'Simulator', expiresAt: 7000 },
    // 10. Computer setup
    { id: 'e-setup', kind: 'computer_setup', steps: ['enable', 'accessibility'], done: ['enable'] },
    // 11. Project memory write (should group into WorkLine)
    { id: 'e-mem-proj', kind: 'memory', layer: 'project', action: 'remember', title: 'Use strict mode', status: 'written', undo: 'u1' },
    // 12. Global memory proposal (must NOT group into WorkLine)
    {
      id: 'e-mem-glob', kind: 'memory', layer: 'global', action: 'remember', title: 'Prefer concise diffs', status: 'proposed',
      draft: { title: 'Prefer concise diffs', description: 'Code style', body: 'Keep PRs small.' },
    },
    // 13. Control ask & control note
    { id: 'e-ctrl', kind: 'control_ask', surface: 'browser', step: 'sign_in', target: 'github.com', reason: 'Need 2FA login' },
    { id: 'e-cnote', kind: 'control_note', surface: 'browser', event: 'handed_back', durationMs: 4200 },
    // 14. Settings change (waiting + undo check)
    {
      id: 'e-set', kind: 'settings_change', asked: true, expiresAt: 8000,
      items: [{ id: 'theme', place: 'Appearance', name: 'Theme', from: { text: 'Light' }, to: { text: 'Dark' }, section: 'appearance', row: 'theme' }],
    },
    // 15. Surface access
    { id: 'e-surf', kind: 'surface_access', surface: 'terminal', targetId: 't1', targetName: 'zsh', readOnly: true, expiresAt: 8500 },
    // 16. Problem report
    { id: 'e-rep', kind: 'problem_report', title: 'Relay timeout', details: 'Dropped frame on switch', error: 'ETIMEDOUT' },
    // 17. Market publish
    {
      id: 'e-pub', kind: 'market_publish', action: 'publish',
      item: { name: 'My Skill', slug: 'my-skill', kind: 'skill', description: 'Helpful skill' },
      installs: 0, visibility: 'public', adds: [{ label: 'Skills', items: ['my-skill'] }], runs: [],
      folder: '/repo/skill', files: [{ path: 'SKILL.md', size: 1200 }], bytes: 1200,
      publisher: { suggested: 'alice' },
    },
    // 18. Plugin denial
    { id: 'e-pdeny', kind: 'plugin_denial', plugin: 'policy-guard', request: 'rm -rf /', reason: 'Blocked by policy' },
    // 19. GenUI blocking spec card
    {
      id: 'e-genui', kind: 'genui', title: 'Release checklist', mode: 'spec', interaction: 'blocking', status: 'waiting',
      spec: { subtitle: 'Verify before tagging', body: [{ type: 'toggle', bind: 'tests', label: 'Tests green' }], footer: { actions: [{ action: 'ship', label: 'Ship' }] } },
      state: { tests: true },
    },
    // 20. Workflow suggestion tool call
    {
      id: 'e-wftool', kind: 'tool', title: 'suggest_workflow', toolKind: 'other', status: 'completed',
      structured: { suggestion: { id: 'wfs-abcdef234567' } },
    },
  ];

  const update = openEntries(client, wireEntries);
  const entries = update.thread.entries;
  assert.equal(entries.length, wireEntries.length);

  const byId = Object.fromEntries(entries.map(e => [e.id, e]));
  assert.equal(byId['e-plan'].kind, 'permission');
  assert.equal(byId['e-plan'].permission.planVersion, 2);
  assert.equal(byId['e-form'].kind, 'elicitation');
  assert.equal(byId['e-url'].kind, 'elicitation');
  assert.equal(byId['e-dev'].kind, 'device_access');
  assert.equal(byId['e-pmcp'].kind, 'project_mcp');
  assert.equal(projectMcpIsWhole(byId['e-pmcp'].projectMcp), true);
  assert.equal(projectMcpWaits(byId['e-pmcp'].projectMcp), true);
  assert.equal(byId['e-hooks'].kind, 'project_hooks');
  assert.equal(byId['e-mcpc'].kind, 'mcp_change');
  assert.equal(mcpChangeTurnsOn(byId['e-mcpc'].mcpChange), true);
  assert.equal(canUndoMcpChange(byId['e-mcpc'].mcpChange), true);
  assert.equal(byId['e-site'].hostRequest.subjectKind, 'site');
  assert.equal(byId['e-app'].hostRequest.subjectKind, 'app');
  assert.equal(byId['e-setup'].hostRequest.subjectKind, 'computer_setup');
  assert.equal(byId['e-mem-proj'].memoryWrite.layer, 'project');
  assert.equal(byId['e-mem-glob'].memoryWrite.layer, 'global');
  assert.equal(byId['e-ctrl'].controlAsk.step, 'sign_in');
  assert.equal(byId['e-cnote'].controlNote.event, 'handed_back');
  assert.equal(byId['e-set'].settingsChange.asked, true);
  assert.equal(canUndoSettingsChange(byId['e-set'].settingsChange), false);
  assert.equal(byId['e-surf'].surfaceAccess.readOnly, true);
  assert.equal(byId['e-rep'].problemReport.title, 'Relay timeout');
  assert.equal(isNewMarketListing(byId['e-pub'].marketPublish), true);
  assert.equal(isNewMarketVersion(byId['e-pub'].marketPublish), false);
  assert.equal(byId['e-pub'].marketPublish.suggestedPublisher, 'alice');
  assert.equal(byId['e-pdeny'].pluginDenial.plugin, 'policy-guard');
  assert.equal(byId['e-genui'].genUi.interaction, 'blocking');
  assert.equal(byId['e-wftool'].workflowSuggestionId, 'wfs-abcdef234567');

  // ConversationRows groups project memory into WorkLine, but keeps global memory & workflow tool standalone
  const rows = new ConversationRows().build(entries);
  const workRow = rows.find(r => r.work && r.entries.some(e => e.id === 'e-mem-proj'));
  assert.ok(workRow, 'project memory belongs in a WorkLine row');
  assert.ok(rows.find(r => !r.work && r.id === 'e-mem-glob'), 'global memory proposal stands alone');
  assert.ok(rows.find(r => !r.work && r.id === 'e-wftool'), 'workflow suggestion tool stands alone');

  // Workflow suggestion event decoding + OpenRequests dock filtering
  const sugEvt = client.receive({
    type: 'event',
    event: {
      type: 'workflows.suggestion',
      suggestion: {
        id: 'wfs-abcdef234567', sessionId: 'session-1', purpose: 'start',
        source: { kind: 'library', workflowId: 'wf-1' },
        workflow: { name: 'Release', steps: [{ id: 's1', title: 'Test' }] },
        hash: 'h1', approves: true, task: 'Ship v0.2', pace: 'balanced',
        agentId: 'claude-code', tools: [], facts: { runs: 2 }, answer: { kind: 'waiting' }, createdAt: 100,
      },
    },
  });
  assert.equal(sugEvt.workflowSuggestion.id, 'wfs-abcdef234567');

  const allWaiting = waitingOpenRequests(entries, [sugEvt.workflowSuggestion]);
  const dockList = dockOpenRequests(entries, [sugEvt.workflowSuggestion]);
  // e-form (form elicitation) and e-genui are answeredInline, so they stay out of dockList
  assert.ok(allWaiting.some(r => r.entryId === 'e-form'));
  assert.ok(allWaiting.some(r => r.entryId === 'e-genui'));
  assert.equal(dockList.some(r => r.entryId === 'e-form'), false);
  assert.equal(dockList.some(r => r.entryId === 'e-genui'), false);
  // e-url (url elicitation), e-plan, e-dev, e-pmcp (calm), e-hooks, e-site, e-app, e-setup, e-mem-glob, e-ctrl, e-set, e-surf, e-rep, e-pub, and workflow suggestion are in dockList
  assert.ok(dockList.some(r => r.entryId === 'e-url'));
  assert.ok(dockList.some(r => r.entryId === 'e-plan'));
  assert.equal(dockList.find(r => r.entryId === 'e-pmcp')?.calm, true);
  assert.ok(dockList.some(r => r.kind === 'suggestion' && r.id === 'wfs-abcdef234567'));
  // A user message after the workflow suggestion removes the suggestion from waitingOpenRequests
  const afterUser = waitingOpenRequests([...entries, { id: 'u-after', kind: 'user', createdAt: 2000, text: 'Actually skip' }], [sugEvt.workflowSuggestion]);
  assert.equal(afterUser.some(r => r.kind === 'suggestion'), false);
});

test('LiveSessions builds exact iOS RPC payloads for all request actions', () => {
  const client = new LiveSessions('host-1', 'Desk');
  assert.deepEqual(client.answerDeviceAccess('s1', 'e1', 'session').params, { sessionId: 's1', entryId: 'e1', decision: 'session' });
  assert.equal(client.revokeDeviceAccess('s1', 'd1').method, 'devices.revokeAccess');
  assert.deepEqual(client.answerProjectMcp('s1', 'e2', 'all').params, { sessionId: 's1', entryId: 'e2', decision: 'all' });
  assert.deepEqual(client.answerProjectHooks('s1', 'e3', 'skip').params, { sessionId: 's1', entryId: 'e3', decision: 'skip' });
  assert.equal(client.answerMcpChange('s1', 'e4', 'confirm').method, 'market.answerMcpChange');
  assert.equal(client.undoMcpChange('s1', 'e4').method, 'market.undoMcpChange');
  assert.deepEqual(client.answerMemory('s1', 'e5', true).params, { sessionId: 's1', entryId: 'e5', decision: 'remember' });
  assert.deepEqual(client.answerMemory('s1', 'e5', false).params, { sessionId: 's1', entryId: 'e5', decision: 'skip' });
  assert.equal(client.undoMemory('s1', 'e5').method, 'sessions.undoMemory');
  assert.deepEqual(client.answerControlAsk('s1', 'e6', 'done').params, { sessionId: 's1', entryId: 'e6', outcome: 'done' });
  assert.equal(client.answerComputerApp('s1', 'e7', 'always').method, 'computer.answerApp');
  assert.equal(client.declineComputerSetup('s1', 'e8').method, 'computer.declineSetup');
  assert.equal(client.answerBrowserOrigin('s1', 'e9', 'project').method, 'browser.answerOrigin');
  assert.equal(client.answerSettingsChange('s1', 'e10', 'change').method, 'settings.answerChange');
  assert.equal(client.undoSettingsChange('s1', 'e10').method, 'settings.undoChange');
  assert.equal(client.answerSurfaceAccess('s1', 'e11', 'allow').method, 'surfaces.answerAccess');
  assert.equal(client.revokeTerminalAccess('s1', 't1').method, 'terminals.revokeAccess');
  assert.deepEqual(client.answerReport('s1', 'e12', { kind: 'sent', reportId: 'r-9' }).params, {
    sessionId: 's1', entryId: 'e12', outcome: { kind: 'sent', reportId: 'r-9' },
  });
  assert.deepEqual(client.answerPublish('s1', 'e13', 'confirm', 'unlisted', 'v1.1 notes', 'alice').params, {
    sessionId: 's1', entryId: 'e13', decision: 'confirm', visibility: 'unlisted', notes: 'v1.1 notes', handle: 'alice',
  });
  assert.deepEqual(client.answerPublish('s1', 'e13', 'later', 'public', 'ignored', 'ignored').params, {
    sessionId: 's1', entryId: 'e13', decision: 'later',
  });
  assert.equal(client.listWorkflowSuggestions('s1').method, 'workflows.suggestions');
  assert.deepEqual(client.answerWorkflowSuggestion('wfs-1', 'start', 'claude-code', { model: 'sonnet' }).params, {
    id: 'wfs-1', answer: 'start', agentId: 'claude-code', options: { model: 'sonnet' },
  });
  assert.equal(client.genUiSaveState('s1', 'g1', { a: 1 }).method, 'genui.saveState');
  assert.equal(client.genUiSubmit('s1', 'g1', 'ship', { a: 1 }, 'Ship', 'Ready').method, 'genui.submit');
  assert.equal(client.genUiDismiss('s1', 'g1').method, 'genui.dismiss');
  assert.equal(client.genUiPromote('s1', 'g1').method, 'genui.promote');
});
