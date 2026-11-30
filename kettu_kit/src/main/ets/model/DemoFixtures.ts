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
    'sess-harmony-kit': {
      sessionId: 'sess-harmony-kit',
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
      queuedMessages: ['Also measure cold start time on Mate 70 Pro'],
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
