// Offline demo dataset so HarmonyOS developers and reviewers can inspect the full mobile UX immediately.

import type {
  ArtifactSummary,
  BotSummary,
  HostSummary,
  SessionSummary,
  SessionThread,
  UsagePlanLimit,
} from './DomainModels';

export function createDemoHosts(): HostSummary[] {
  const now = Date.now();
  return [
    {
      id: 'host-windows', name: 'DESKTOP-CAT6HGQ', platform: 'win32', version: '0.1.37',
      connection: 'offline', signal: 'reconnecting', latencyMs: null, addresses: [],
      activeSessions: 1, needsYouCount: 0, pairedAt: now - 86_400_000,
    },
    {
      id: 'host-studio',
      name: 'Mac Studio',
      platform: 'darwin',
      version: '0.1.37',
      connection: 'direct',
      latencyMs: 6,
      addresses: ['192.168.1.24:4831'],
      activeSessions: 3,
      needsYouCount: 2,
      cpuPercent: 34,
      memoryPercent: 58,
      pairedAt: now - 86_400_000 * 5,
    },
    {
      id: 'host-linux',
      name: 'Build Server',
      platform: 'linux',
      version: '0.1.37',
      connection: 'relay',
      latencyMs: 28,
      relayRegion: 'sh-1',
      addresses: [],
      activeSessions: 1,
      needsYouCount: 0,
      cpuPercent: 18,
      memoryPercent: 41,
      pairedAt: now - 86_400_000 * 2,
    },
  ];
}

export function createDemoSessions(): SessionSummary[] {
  const now = Date.now();
  return [
    {
      id: 'sess-ios-conversation', hostId: 'host-windows', hostName: 'DESKTOP-CAT6HGQ',
      title: '搜索旁总览界面三标签视图', projectName: 'harmonyos', projectPath: 'E:\\code\\harmonyos',
      branch: 'main', agentId: 'devin', agentName: 'Devin', model: 'SWE-2.1 · Devin Max',
      effort: 'max', permissionMode: 'auto', phase: 'running', pendingRequestCount: 0, contextPercent: 42,
      updatedAt: now, startedAt: now - 110 * 60_000, unread: false, pinned: true,
    },
    {
      id: 'sess-harmony-kit',
      hostId: 'host-studio',
      hostName: 'Mac Studio',
      title: 'Port Noise IKpsk1 & relay vectors to HarmonyOS',
      projectName: 'harmonyos',
      projectPath: '~/DevProjects/KettuAI/harmonyos',
      branch: 'main',
      agentId: 'claude-code',
      agentName: 'Claude Code',
      model: 'Claude Opus 4.6',
      effort: 'high',
      permissionMode: 'default',
      phase: 'needs_you',
      needsYouReason: 'Wants to run npm test --prefix kettu_kit',
      pendingRequestCount: 1,
      contextPercent: 42,
      diffStat: { added: 618, removed: 14, files: 7 },
      updatedAt: now - 45_000,
      unread: true,
      pinned: true,
    },
    {
      id: 'sess-relay-pin',
      hostId: 'host-studio',
      hostName: 'Mac Studio',
      title: 'Certificate pinning fallback for self-hosted relay',
      projectName: 'relay',
      projectPath: '~/DevProjects/KettuAI/relay',
      branch: 'feat/pin-check',
      agentId: 'codex',
      agentName: 'Codex',
      model: 'GPT-5.4',
      effort: 'medium',
      permissionMode: 'plan',
      phase: 'needs_you',
      needsYouReason: 'Waiting for your answer (1 question)',
      pendingRequestCount: 1,
      contextPercent: 27,
      diffStat: { added: 94, removed: 21, files: 3 },
      updatedAt: now - 180_000,
      unread: true,
    },
    {
      id: 'sess-bench',
      hostId: 'host-linux',
      hostName: 'Build Server',
      title: 'Profile 60fps scroll performance on long threads',
      projectName: 'Kettu',
      projectPath: '/srv/kettu/Kettu',
      branch: 'perf/list-recycle',
      agentId: 'opencode',
      agentName: 'OpenCode',
      model: 'Gemini 3.1 Pro',
      effort: 'medium',
      permissionMode: 'accept_edits',
      phase: 'running',
      pendingRequestCount: 0,
      contextPercent: 64,
      diffStat: { added: 142, removed: 68, files: 4 },
      updatedAt: now - 320_000,
      startedAt: now - 25 * 60_000,
      unread: false,
    },
    {
      id: 'sess-l10n',
      hostId: 'host-studio',
      hostName: 'Mac Studio',
      title: 'Sync Simplified Chinese strings across mobile clients',
      projectName: 'ios',
      projectPath: '~/DevProjects/KettuAI/ios',
      branch: 'main',
      agentId: 'claude-code',
      agentName: 'Claude Code',
      model: 'Claude Sonnet 4.6',
      effort: 'low',
      permissionMode: 'default',
      phase: 'idle',
      pendingRequestCount: 0,
      contextPercent: 19,
      diffStat: { added: 48, removed: 12, files: 2 },
      updatedAt: now - 26 * 60_000,
      startedAt: now - 90 * 60_000,
      unread: false,
    },
    {
      id: 'sess-old-docs',
      hostId: 'host-linux',
      hostName: 'Build Server',
      title: 'Refresh relay operator runbook screenshots',
      projectName: 'relay',
      projectPath: '/srv/kettu/relay',
      branch: 'docs/refresh',
      agentId: 'codex',
      agentName: 'Codex',
      model: 'GPT-5.4',
      effort: 'low',
      permissionMode: 'default',
      phase: 'idle',
      pendingRequestCount: 0,
      contextPercent: 11,
      updatedAt: now - 3 * 86_400_000,
      unread: false,
    },
  ];
}

export function createDemoThreads(): Record<string, SessionThread> {
  const now = Date.now();
  return {
    'sess-ios-conversation': {
      sessionId: 'sess-ios-conversation', status: 'running', startedAt: now - 110 * 60_000,
      queuedMessages: [],
      plan: [
        { title: '核对 iOS 会话组件', status: 'done' },
        { title: '移植消息和工具调用', status: 'done' },
        { title: '完善会话输入框', status: 'done' },
        { title: '接入重连和消息排队', status: 'done' },
        { title: '构建并模拟器验证', status: 'done' },
      ],
      config: [
        { id: 'permissionMode', category: 'mode', name: '权限模式', value: 'auto', choices: [
          { value: 'default', name: '默认' }, { value: 'auto', name: '自动' }, { value: 'plan', name: '计划' },
        ] },
        { id: 'model', category: 'model', name: '模型', value: 'swe-2.1', choices: [
          { value: 'swe-2.1', name: 'SWE-2.1 · Devin Max' },
        ] },
      ],
      commands: [{ name: 'compact', description: '压缩上下文' }],
      entries: [
        { id: 'demo-user', kind: 'user', createdAt: now - 110 * 60_000,
          text: '请参考 iOS，把会话里的 Markdown、工具调用和输入框样式移植到 HarmonyOS。' },
        { id: 'demo-answer-1', kind: 'assistant', createdAt: now - 120_000,
          text: '会话流已经接入 `@kettu/kit`。接下来检查消息更新、工具调用的折叠状态，以及断线后的输入框。' },
        { id: 'demo-cmd-1', kind: 'tool', createdAt: now - 115_000,
          tool: { id: 'cmd-1', name: 'exec_command', category: 'execute', target: 'npm test --prefix kettu_kit',
            summary: '协议测试', status: 'done', durationMs: 62000, output: 'Protocol tests passed.' } },
        { id: 'demo-cmd-2', kind: 'tool', createdAt: now - 112_000,
          tool: { id: 'cmd-2', name: 'exec_command', category: 'execute', target: 'hvigorw assembleHap',
            summary: '构建 HAP', status: 'done', durationMs: 30000, output: 'BUILD SUCCESSFUL' } },
        { id: 'demo-cmd-3', kind: 'tool', createdAt: now - 108_000,
          tool: { id: 'cmd-3', name: 'exec_command', category: 'execute', target: 'hdc list targets',
            summary: '检查模拟器', status: 'done', durationMs: 11000, output: '127.0.0.1:5555' } },
        { id: 'demo-answer-2', kind: 'assistant', createdAt: now - 100_000,
          text: '浅色和深色都沿用 iOS 的颜色。行内代码使用等宽字体，`scale` 调整后会同时更新正文和工具摘要的字号。' },
        { id: 'demo-read', kind: 'tool', createdAt: now - 95000,
          tool: { id: 'read-1', name: 'read_file', category: 'read', target: 'entry/src/main/ets/theme/Palette.ets',
            summary: '读取颜色配置', status: 'done', durationMs: 21, output: 'Light and dark palettes loaded.' } },
        { id: 'demo-answer-3', kind: 'assistant', createdAt: now - 90000,
          text: '**已接入重连队列**\n\n消息会在连接恢复后按顺序发送。工具行可以展开查看命令、输出和修改内容。' },
        { id: 'demo-command', kind: 'tool', createdAt: now - 60000,
          tool: { id: 'cmd-4', name: 'exec_command', category: 'execute',
            target: 'D="/e/Program Files/Huawei/DevEco Studio" "$D/tools/hvigor/bin/hvigorw" assembleHap',
            summary: '构建并检查模拟器', status: 'done', durationMs: 11000, output: 'BUILD SUCCESSFUL' } },
        { id: 'demo-thought', kind: 'thought', createdAt: now - 30000, streaming: true,
          text: '检查流式更新后滚动位置，以及恢复连接时待发送消息的顺序。' },
      ],
    },
    'sess-harmony-kit': {
      sessionId: 'sess-harmony-kit',
      status: 'awaiting_permission',
      queuedMessages: [],
      entries: [
        {
          id: 'e-1',
          kind: 'user',
          createdAt: now - 240_000,
          text: 'Port the Noise IK / IKpsk1 handshake and pairing verification code to HarmonyOS kettu_kit and verify against the shared test vectors.',
        },
        {
          id: 'e-2',
          kind: 'tool',
          createdAt: now - 190_000,
          tool: {
            id: 't-1',
            name: 'Edit File',
            summary: 'kettu_kit/src/main/ets/crypto/Noise.ts',
            status: 'done',
            durationMs: 420,
            diff: {
              path: 'kettu_kit/src/main/ets/crypto/Noise.ts',
              added: 12,
              removed: 2,
              lines: [
                { kind: 'hunk', text: '@@ -188,6 +188,16 @@ export class NoiseHandshake {' },
                { kind: 'context', oldLine: 188, newLine: 188, text: '  async split(): Promise<TransportCiphers> {' },
                { kind: 'remove', oldLine: 189, text: '    if (!this.finished) throw new Error("not done");' },
                { kind: 'add', newLine: 189, text: '    if (!this.finished || this.failed) {' },
                { kind: 'add', newLine: 190, text: '      throw new Error("Noise handshake is not finished");' },
                { kind: 'add', newLine: 191, text: '    }' },
                { kind: 'context', oldLine: 190, newLine: 192, text: '    const ciphers = await this.symmetric.split();' },
              ],
            },
          },
        },
        {
          id: 'e-3',
          kind: 'assistant',
          createdAt: now - 110_000,
          text: 'I have implemented `NoiseHandshake`, padded `EncryptedChannel`, v1/v2/v3 `Pairing`, `Relay`, and sealed `Push` envelopes in strict ArkTS-compatible TypeScript. Next, I want to run the shared vector suite to verify byte-for-byte parity with Desktop, iOS, and Android.',
        },
        {
          id: 'e-4',
          kind: 'permission',
          createdAt: now - 45_000,
          permission: {
            requestId: 'req-run-tests',
            sessionId: 'sess-harmony-kit',
            actionKind: 'execute',
            title: 'Run shell command',
            command: 'npm test --prefix kettu_kit',
            summary: 'Runs all 4 shared protocol vector suites (Noise, Relay, Push, Pair Codes).',
            options: [
              { optionId: 'allow', label: 'Allow', tone: 'primary' },
              { optionId: 'allow_session', label: 'Allow for session', tone: 'secondary' },
              { optionId: 'deny', label: 'Deny', tone: 'danger' },
            ],
          },
        },
      ],
    },
    'sess-relay-pin': {
      sessionId: 'sess-relay-pin',
      status: 'awaiting_permission',
      queuedMessages: [],
      entries: [
        {
          id: 'e-r1',
          kind: 'user',
          createdAt: now - 300_000,
          text: 'How should we handle a self-hosted relay whose TLS certificate was rotated?',
        },
        {
          id: 'e-r2',
          kind: 'question',
          createdAt: now - 180_000,
          question: {
            requestId: 'q-pin-policy',
            sessionId: 'sess-relay-pin',
            prompt: 'When a pinned self-hosted relay presents a new SPKI hash, what should Kettu for HarmonyOS do?',
            multiSelect: false,
            choices: [
              {
                id: 'fail_closed',
                label: 'Fail closed and prompt to re-pair (Recommended)',
                description: 'Never trust a changed pin automatically; require scanning a fresh QR code.',
              },
              {
                id: 'lan_fallback',
                label: 'Fallback to direct LAN while blocking relay',
                description: 'Keep direct Wi-Fi/Tailscale working and warn on the relay badge.',
              },
            ],
            selectedIds: [],
            submitted: false,
          },
        },
      ],
    },
    'sess-bench': {
      sessionId: 'sess-bench',
      status: 'running',
      startedAt: now - 25 * 60_000,
      plan: [
        { title: 'Profile recycled rows', status: 'done' },
        { title: 'Memoize syntax tokens', status: 'done' },
        { title: 'Measure cold start', status: 'in_progress' },
      ],
      queuedMessages: [{ id: 'demo-queue-1', text: 'Also measure cold start time on Mate 70 Pro', textOnly: true }],
      entries: [
        {
          id: 'e-b1',
          kind: 'user',
          createdAt: now - 400_000,
          text: 'Audit LazyForEach recycling on 500-entry threads.',
        },
        {
          id: 'e-bp',
          kind: 'plan',
          createdAt: now - 380_000,
          planSteps: [
            { title: 'Profile recycled rows', status: 'done' },
            { title: 'Memoize syntax tokens', status: 'done' },
            { title: 'Measure cold start', status: 'in_progress' },
          ],
        },
        {
          id: 'e-b2',
          kind: 'assistant',
          createdAt: now - 320_000,
          streaming: true,
          text: 'Inspecting `LazyForEach` cachedCount and syntax token memoization across diff cards…',
        },
      ],
    },
    'sess-l10n': {
      sessionId: 'sess-l10n',
      queuedMessages: [],
      entries: [
        {
          id: 'e-l1',
          kind: 'user',
          createdAt: now - 100 * 60_000,
          text: 'Sync the new onboarding and settings strings to Simplified Chinese across all mobile clients.',
        },
        {
          id: 'e-lp',
          kind: 'plan',
          createdAt: now - 95 * 60_000,
          planSteps: [
            { title: 'Diff English source strings', status: 'done' },
            { title: 'Translate Android & iOS tables', status: 'done' },
            { title: 'Verify HarmonyOS parity', status: 'done' },
          ],
        },
        {
          id: 'e-l2',
          kind: 'assistant',
          createdAt: now - 26 * 60_000,
          text: 'Committed to local main: 6f31c2a "Sync Simplified Chinese strings across mobile clients". All three tables verified key-for-key, working tree clean.',
        },
      ],
    },
  };
}

export function createDemoPlanLimits(): UsagePlanLimit[] {
  return [
    {
      id: 'claude-5h',
      agentName: 'Claude Code',
      windowLabel: '5-hour window',
      usedPercent: 38,
      resetsIn: '2h 14m',
    },
    {
      id: 'codex-daily',
      agentName: 'Codex',
      windowLabel: 'Weekly limit',
      usedPercent: 74,
      resetsIn: '3d 6h',
    },
  ];
}

export function createDemoBots(): BotSummary[] {
  const now = Date.now();
  return [
    {
      id: 'bot-release',
      name: 'Release Coordinator',
      hostName: 'Mac Studio',
      avatar: 'fox',
      role: 'Coordinates multi-repo mobile releases & changelog checks',
      status: 'active',
      channels: ['Telegram', 'GitHub'],
      lastSummary: 'Tracking HarmonyOS v0.0.1 initial open-source scaffold',
      updatedAt: now - 120_000,
    },
    {
      id: 'bot-triage',
      name: 'Issue Triage Bot',
      hostName: 'Build Server',
      avatar: 'owl',
      role: 'Classifies incoming GitHub issues and prepares repro branches',
      status: 'idle',
      channels: ['Feishu / Lark', 'GitHub'],
      lastSummary: 'All 4 shared protocol vector checks green',
      updatedAt: now - 900_000,
    },
  ];
}

export function createDemoArtifacts(): ArtifactSummary[] {
  const now = Date.now();
  return [
    {
      id: 'art-harmony-map',
      title: 'HarmonyOS vs iOS Architecture Matrix',
      hostName: 'Mac Studio',
      kind: 'document',
      updatedAt: now - 600_000,
    },
    {
      id: 'art-ui-tokens',
      title: 'Kettu Light & Dark Palette Tokens',
      hostName: 'Mac Studio',
      kind: 'page',
      updatedAt: now - 1_800_000,
    },
  ];
}
