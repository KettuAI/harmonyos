// Pure TypeScript wire decoders & encoders for Kettu Bots RPCs and live events.
// Mirrors KettuKit/BotTypes.swift and KettuKit/HostClient+Bots.swift.

import type {
  BotAuthorizedHost,
  BotAuthorizedProject,
  BotAvatar,
  BotAvatarCrop,
  BotAvatarPalette,
  BotChangeAction,
  BotChangeCardFields,
  BotChangeEntry,
  BotChangeOutcome,
  BotChangeOutcomeKind,
  BotChanges,
  BotChannelBinding,
  BotChannelBindingPatch,
  BotChannelCapabilities,
  BotChannelConfig,
  BotChannelConfigPatch,
  BotChannelConnectionState,
  BotChannelsConfig,
  BotChannelTestResult,
  BotChannelView,
  BotDispatchEntry,
  BotDispatchParams,
  BotDraft,
  BotHandoffEntry,
  BotHandoffStatus,
  BotHostAgent,
  BotHostLoad,
  BotHostProject,
  BotHostProjectMode,
  BotHostTarget,
  BotLimits,
  BotList,
  BotPairingCode,
  BotRequest,
  BotRequestSource,
  BotRequestStatus,
  BotRoutineSummary,
  BotSendMainResult,
  BotSessionRef,
  BotStatus,
  BotTargetRef,
  BotView,
  BotWorkspaceEntry,
  BotWorkspaceFileContent,
  BotWorkspaceList,
  ConfigChoice,
  PermissionScope,
  PermissionScopeLevel,
  SessionConfig,
} from '../../../../../kettu_kit/src/main/ets/index';

function isBotAvatarPalette(value: string): value is BotAvatarPalette {
  return value === 'fox' || value === 'slate' || value === 'sage' || value === 'indigo' ||
    value === 'amber' || value === 'rose' || value === 'cyan' || value === 'plum';
}

function defaultBotAvatar(): BotAvatar {
  return { kind: 'preset', preset: 'fox', palette: 'fox' };
}

function standardBotChannelConfig(): BotChannelConfig {
  return {
    enabled: false,
    defaultBotId: null,
    ownerIds: [],
    allowGroupMention: false,
    allowedChatIds: [],
  };
}

function standardPermissionScope(): PermissionScope {
  return { level: 'read', web: false };
}

function standardBotLimits(): BotLimits {
  return {
    maxConcurrent: 3,
    maxDaily: 50,
    timeLimitMinutes: 60,
    maxUnattendedRounds: 10,
  };
}

type WireObj = Record<string, unknown>;

export interface AgentStartOptions {
  agentId: string;
  config: SessionConfig[];
  levels?: Record<string, SessionConfig>;
  noLevels?: string[];
  remembered?: Record<string, string | boolean>;
  startMode?: string;
}

function asObj(value: unknown): WireObj | undefined {
  return value !== null && typeof value === 'object' && !Array.isArray(value) ? value as WireObj : undefined;
}

function asArr(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function str(value: unknown, fallback: string = ''): string {
  return typeof value === 'string' ? value : fallback;
}

function optStr(value: unknown): string | undefined {
  return typeof value === 'string' ? value : undefined;
}

function num(value: unknown, fallback: number = 0): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
}

function optNum(value: unknown): number | undefined {
  return typeof value === 'number' && Number.isFinite(value) ? value : undefined;
}

function bool(value: unknown, fallback: boolean = false): boolean {
  return typeof value === 'boolean' ? value : fallback;
}

function optBool(value: unknown): boolean | undefined {
  return typeof value === 'boolean' ? value : undefined;
}

function strArray(value: unknown): string[] {
  const out: string[] = [];
  for (const item of asArr(value)) {
    if (typeof item === 'string') out.push(item);
  }
  return out;
}

function strMap(value: unknown): Record<string, string> {
  const raw = asObj(value);
  const out: Record<string, string> = {};
  if (raw === undefined) return out;
  for (const key of Object.keys(raw)) {
    const v = raw[key];
    if (typeof v === 'string') out[key] = v;
  }
  return out;
}

export function parseBotAvatar(value: unknown): BotAvatar {
  const raw = asObj(value);
  if (raw === undefined) return defaultBotAvatar();
  const kind = str(raw.kind, 'preset');
  const rawPal = str(raw.palette, 'fox');
  const palette: BotAvatarPalette = isBotAvatarPalette(rawPal) ? rawPal : 'fox';
  if (kind === 'monogram') {
    return { kind: 'monogram', text: str(raw.text, 'B'), palette };
  }
  if (kind === 'image') {
    const cropRaw = asObj(raw.crop);
    let crop: BotAvatarCrop | undefined;
    if (cropRaw !== undefined) {
      crop = { x: num(cropRaw.x, 0), y: num(cropRaw.y, 0), scale: num(cropRaw.scale, 1) };
    }
    return { kind: 'image', file: str(raw.file, ''), crop };
  }
  return { kind: 'preset', preset: str(raw.preset, 'fox'), palette };
}

export function parsePermissionScope(value: unknown): PermissionScope {
  const raw = asObj(value);
  if (raw === undefined) return standardPermissionScope();
  const rawLevel = str(raw.level, 'read');
  const level: PermissionScopeLevel =
    rawLevel === 'edit' || rawLevel === 'commands' ? rawLevel : 'read';
  return { level, web: bool(raw.web, false) };
}

export function parseBotLimits(value: unknown): BotLimits {
  const raw = asObj(value);
  const def = standardBotLimits();
  if (raw === undefined) return def;
  return {
    maxConcurrent: Math.round(num(raw.maxConcurrent, def.maxConcurrent)),
    maxDaily: Math.round(num(raw.maxDaily, def.maxDaily)),
    timeLimitMinutes: Math.round(num(raw.timeLimitMinutes, def.timeLimitMinutes)),
    maxUnattendedRounds: Math.round(num(raw.maxUnattendedRounds, def.maxUnattendedRounds)),
  };
}

function parseBotStatus(value: unknown, paused: boolean): BotStatus {
  const s = str(value);
  if (s === 'needs_you' || s === 'running' || s === 'paused' || s === 'idle') return s;
  return paused ? 'paused' : 'idle';
}

function parseChannelState(value: unknown): BotChannelConnectionState {
  const s = str(value);
  if (s === 'off' || s === 'connecting' || s === 'connected' || s === 'reconnecting' || s === 'error') {
    return s;
  }
  return 'off';
}

export function parseBotPairingCode(value: unknown): BotPairingCode | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const code = str(raw.code);
  if (code.length === 0) return undefined;
  return { code, expiresAt: num(raw.expiresAt, 0) };
}

function parseBotChannelBinding(value: unknown): BotChannelBinding | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const binding: BotChannelBinding = { enabled: bool(raw.enabled, false) };
  const replyMode = optStr(raw.replyMode);
  if (replyMode !== undefined) binding.replyMode = replyMode;
  if (Array.isArray(raw.scope)) binding.scope = strArray(raw.scope);
  return binding;
}

function parseBotChannelConfig(value: unknown): BotChannelConfig {
  const raw = asObj(value);
  if (raw === undefined) return standardBotChannelConfig();
  return {
    enabled: bool(raw.enabled, false),
    defaultBotId: raw.defaultBotId === null ? null : optStr(raw.defaultBotId) ?? null,
    ownerIds: strArray(raw.ownerIds),
    allowGroupMention: bool(raw.allowGroupMention, false),
    allowedChatIds: strArray(raw.allowedChatIds),
  };
}

function parseBotChannelCapabilities(value: unknown): BotChannelCapabilities {
  const raw = asObj(value);
  if (raw === undefined) return {};
  const caps: BotChannelCapabilities = {};
  const direct = optBool(raw.direct);
  const group = optBool(raw.group);
  const pairing = optBool(raw.pairing);
  const scopes = optBool(raw.scopes);
  if (direct !== undefined) caps.direct = direct;
  if (group !== undefined) caps.group = group;
  if (pairing !== undefined) caps.pairing = pairing;
  if (Array.isArray(raw.replyModes)) caps.replyModes = strArray(raw.replyModes);
  if (scopes !== undefined) caps.scopes = scopes;
  return caps;
}

export function parseBotChannelView(value: unknown, hostId: string): BotChannelView | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const channelKey = str(raw.channelKey);
  if (channelKey.length === 0) return undefined;
  const descRaw = asObj(raw.description);
  const view: BotChannelView = {
    hostId,
    channelKey,
    pluginId: str(raw.pluginId),
    pluginName: str(raw.pluginName),
    pluginTitle: str(raw.pluginTitle),
    pluginIcon: optStr(raw.pluginIcon),
    channelId: str(raw.channelId),
    title: strMap(raw.title),
    description: descRaw !== undefined ? strMap(descRaw) : undefined,
    shortLabel: str(raw.shortLabel),
    capabilities: parseBotChannelCapabilities(raw.capabilities),
    howToAsk: str(raw.howToAsk),
    missingRequiredSettings: strArray(raw.missingRequiredSettings),
    config: parseBotChannelConfig(raw.config),
    state: parseChannelState(raw.state),
    detail: optStr(raw.detail),
    connectedAt: optNum(raw.connectedAt),
    pairingCode: parseBotPairingCode(raw.pairingCode),
  };
  return view;
}

function parseBotTargetRefs(value: unknown): BotTargetRef[] {
  const out: BotTargetRef[] = [];
  for (const item of asArr(value)) {
    const raw = asObj(item);
    if (raw === undefined) continue;
    const projectPath = str(raw.projectPath);
    if (projectPath.length === 0) continue;
    out.push({
      hostId: raw.hostId === null ? null : optStr(raw.hostId),
      projectPath,
      projectName: optStr(raw.projectName),
    });
  }
  return out;
}

function parseBotAuthorizedHosts(value: unknown): BotAuthorizedHost[] | undefined {
  if (!Array.isArray(value)) return undefined;
  const out: BotAuthorizedHost[] = [];
  for (const item of value) {
    const raw = asObj(item);
    if (raw === undefined) continue;
    const rawMode = str(raw.projectMode, 'selected_projects');
    const projectMode: BotHostProjectMode = rawMode === 'all_projects' ? 'all_projects' : 'selected_projects';
    const projects: BotAuthorizedProject[] = [];
    for (const p of asArr(raw.projects)) {
      const po = asObj(p);
      if (po === undefined) continue;
      const path = str(po.path);
      if (path.length === 0) continue;
      projects.push({ path, name: optStr(po.name) });
    }
    out.push({
      hostId: raw.hostId === null ? null : optStr(raw.hostId) ?? null,
      hostName: optStr(raw.hostName),
      projectMode,
      projects,
    });
  }
  return out;
}

export function parseBotView(value: unknown, hostId: string): BotView | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const name = str(raw.name);
  if (id.length === 0 || name.length === 0) return undefined;
  const paused = bool(raw.paused, false);
  let channels: BotChannelsConfig | undefined;
  const rawChannels = asObj(raw.channels);
  if (rawChannels !== undefined) {
    channels = {};
    for (const key of Object.keys(rawChannels)) {
      if (!key.startsWith('plugin:')) continue;
      const binding = parseBotChannelBinding(rawChannels[key]);
      if (binding !== undefined) channels[key] = binding;
    }
  }
  return {
    id,
    hostId,
    name,
    handle: str(raw.handle),
    description: str(raw.description),
    avatar: parseBotAvatar(raw.avatar),
    agentId: str(raw.agentId, 'claude-code'),
    model: optStr(raw.model),
    effort: optStr(raw.effort),
    authorizedHosts: parseBotAuthorizedHosts(raw.authorizedHosts),
    unassignedTargetPolicy: optStr(raw.unassignedTargetPolicy),
    targetMode: optStr(raw.targetMode),
    targets: parseBotTargetRefs(raw.targets),
    scope: parsePermissionScope(raw.scope),
    limits: parseBotLimits(raw.limits),
    channels,
    paused,
    mainSessionId: optStr(raw.mainSessionId),
    createdAt: num(raw.createdAt, 0),
    updatedAt: num(raw.updatedAt, 0),
    roleMarkdown: str(raw.roleMarkdown),
    status: parseBotStatus(raw.status, paused),
    activeCount: Math.round(num(raw.activeCount, 0)),
    needsYouCount: Math.round(num(raw.needsYouCount, 0)),
    pendingHostCount: Math.round(num(raw.pendingHostCount, 0)),
    todayCount: Math.round(num(raw.todayCount, 0)),
    memoryCount: Math.round(num(raw.memoryCount, 0)),
    lastActivityAt: optNum(raw.lastActivityAt),
  };
}

function parseBotRequestSource(value: unknown): BotRequestSource {
  const raw = asObj(value);
  if (raw === undefined) return { kind: 'main' };
  return {
    kind: str(raw.kind, 'main'),
    sessionId: optStr(raw.sessionId),
    hostId: optStr(raw.hostId),
    channelKey: optStr(raw.channelKey),
    channelTitle: optStr(raw.channelTitle),
    channelShortLabel: optStr(raw.channelShortLabel),
    deliveryId: optStr(raw.deliveryId),
    chatId: optStr(raw.chatId),
    threadId: optStr(raw.threadId),
    messageId: optStr(raw.messageId),
    senderLabel: optStr(raw.senderLabel),
    routineId: optStr(raw.routineId),
    runId: optStr(raw.runId),
    externalUrl: optStr(raw.externalUrl),
    repliedAt: optNum(raw.repliedAt),
  };
}

export function parseBotRequest(value: unknown, hostId: string): BotRequest | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const botId = str(raw.botId);
  if (id.length === 0 || botId.length === 0) return undefined;
  return {
    id,
    hostId,
    botId,
    title: str(raw.title),
    prompt: str(raw.prompt),
    source: parseBotRequestSource(raw.source),
    targetHostId: raw.targetHostId === null ? null : optStr(raw.targetHostId),
    targetHostName: str(raw.targetHostName),
    targetPlatform: str(raw.targetPlatform, 'darwin'),
    projectPath: str(raw.projectPath),
    projectName: str(raw.projectName),
    agentId: str(raw.agentId, 'claude-code'),
    model: optStr(raw.model),
    scope: parsePermissionScope(raw.scope),
    worktree: bool(raw.worktree, false),
    branch: optStr(raw.branch),
    sessionId: optStr(raw.sessionId),
    status: str(raw.status, 'queued') as BotRequestStatus,
    summary: optStr(raw.summary),
    error: optStr(raw.error),
    dedupKey: optStr(raw.dedupKey),
    createdAt: num(raw.createdAt, 0),
    updatedAt: num(raw.updatedAt, 0),
    startedAt: optNum(raw.startedAt),
    endedAt: optNum(raw.endedAt),
    archivedAt: optNum(raw.archivedAt),
  };
}

export function parseBotList(value: unknown, hostId: string): BotList {
  const raw = asObj(value);
  if (raw === undefined) return { bots: [], requests: [], channels: [] };
  const bots: BotView[] = [];
  for (const item of asArr(raw.bots)) {
    const parsed = parseBotView(item, hostId);
    if (parsed !== undefined) bots.push(parsed);
  }
  const requests: BotRequest[] = [];
  for (const item of asArr(raw.requests)) {
    const parsed = parseBotRequest(item, hostId);
    if (parsed !== undefined) requests.push(parsed);
  }
  const channels: BotChannelView[] = [];
  for (const item of asArr(raw.channels)) {
    const parsed = parseBotChannelView(item, hostId);
    if (parsed !== undefined) channels.push(parsed);
  }
  return { bots, requests, channels };
}

export function parseBotHostTargets(value: unknown): BotHostTarget[] {
  const raw = asObj(value);
  const list = raw !== undefined && Array.isArray(raw.targets) ? raw.targets : asArr(value);
  const out: BotHostTarget[] = [];
  for (const item of list) {
    const obj = asObj(item);
    if (obj === undefined) continue;
    const hostId = obj.hostId === null ? null : optStr(obj.hostId) ?? null;
    const isSelf = bool(obj.self, hostId === null);
    const projects: BotHostProject[] = [];
    for (const p of asArr(obj.projects)) {
      const po = asObj(p);
      if (po === undefined) continue;
      const path = str(po.path);
      if (path.length === 0) continue;
      projects.push({ path, name: str(po.name) });
    }
    const agents: BotHostAgent[] = [];
    for (const a of asArr(obj.agents)) {
      const ao = asObj(a);
      if (ao === undefined) continue;
      const id = str(ao.id);
      if (id.length === 0) continue;
      agents.push({
        id,
        name: str(ao.name, id),
        ready: bool(ao.ready, false),
        mcp: bool(ao.mcp, false),
      });
    }
    let load: BotHostLoad | undefined;
    const lo = asObj(obj.load);
    if (lo !== undefined) {
      load = {
        cpuPct: optNum(lo.cpuPct),
        memPct: optNum(lo.memPct),
        workingSessions: Math.round(num(lo.workingSessions, 0)),
      };
    }
    out.push({
      hostId,
      name: str(obj.name),
      platform: str(obj.platform, 'darwin'),
      online: bool(obj.online, false),
      isSelf,
      projects,
      agents,
      load,
    });
  }
  return out;
}

export function parseBotWorkspaceList(value: unknown, fallbackBotId: string = ''): BotWorkspaceList {
  const raw = asObj(value);
  if (raw === undefined) {
    return { botId: fallbackBotId, displayPath: '', currentPath: '', totalBytes: 0, entries: [] };
  }
  const entries: BotWorkspaceEntry[] = [];
  for (const item of asArr(raw.entries)) {
    const obj = asObj(item);
    if (obj === undefined) continue;
    const name = str(obj.name);
    const path = str(obj.path);
    if (name.length === 0 || path.length === 0) continue;
    entries.push({
      name,
      path,
      kind: str(obj.kind) === 'folder' ? 'folder' : 'file',
      size: Math.max(0, Math.round(num(obj.size, 0))),
      itemCount: optNum(obj.itemCount) !== undefined ? Math.round(num(obj.itemCount, 0)) : undefined,
      updatedAt: num(obj.updatedAt, 0),
    });
  }
  return {
    botId: str(raw.botId, fallbackBotId),
    displayPath: str(raw.displayPath),
    currentPath: str(raw.currentPath),
    totalBytes: Math.max(0, Math.round(num(raw.totalBytes, 0))),
    entries,
  };
}

export function parseBotWorkspaceFileContent(value: unknown): BotWorkspaceFileContent {
  const raw = asObj(value);
  if (raw === undefined) {
    return { path: '', content: '', truncated: false, size: 0, binary: false };
  }
  return {
    path: str(raw.path),
    content: str(raw.content),
    truncated: bool(raw.truncated, false),
    size: Math.max(0, Math.round(num(raw.size, 0))),
    binary: bool(raw.binary, false),
  };
}

export function parseBotSendMainResult(value: unknown, hostId: string): BotSendMainResult | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const sessionId = str(raw.sessionId);
  const bot = parseBotView(raw.bot, hostId);
  if (sessionId.length === 0 || bot === undefined) return undefined;
  return { sessionId, bot };
}

export function parseBotChannelTestResult(value: unknown): BotChannelTestResult {
  const raw = asObj(value);
  if (raw === undefined) return { ok: false, error: 'Invalid response' };
  return {
    ok: bool(raw.ok, false),
    label: optStr(raw.label),
    error: optStr(raw.error),
  };
}

export function parseBotSessionRef(value: unknown): BotSessionRef | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const botId = str(raw.botId);
  if (botId.length === 0) return undefined;
  return {
    botId,
    role: str(raw.role) === 'main' ? 'main' : 'work',
    requestId: optStr(raw.requestId),
    homeHostId: optStr(raw.homeHostId),
    botName: optStr(raw.botName),
    botHandle: optStr(raw.botHandle),
    sourceKind: optStr(raw.sourceKind),
  };
}

export function parseBotDispatchEntry(raw: WireObj): BotDispatchEntry | undefined {
  const id = str(raw.id);
  const requestId = str(raw.requestId);
  const botId = str(raw.botId);
  if (id.length === 0 || requestId.length === 0 || botId.length === 0) return undefined;
  return {
    id,
    requestId,
    botId,
    title: str(raw.title),
    targetHostId: raw.targetHostId === null ? null : optStr(raw.targetHostId),
    targetHostName: str(raw.targetHostName),
    targetPlatform: str(raw.targetPlatform, 'darwin'),
    projectPath: str(raw.projectPath),
    projectName: str(raw.projectName),
    agentId: str(raw.agentId, 'claude-code'),
    model: optStr(raw.model),
    branch: optStr(raw.branch),
    scope: parsePermissionScope(raw.scope),
    sessionId: optStr(raw.sessionId),
    status: str(raw.status, 'queued') as BotRequestStatus,
    sourceKind: optStr(raw.sourceKind),
    sourceLabel: optStr(raw.sourceLabel),
    repliedAt: optNum(raw.repliedAt),
    summary: optStr(raw.summary),
    error: optStr(raw.error),
    after: optStr(raw.after),
  };
}

export function parseBotHandoffEntry(raw: WireObj): BotHandoffEntry | undefined {
  const id = str(raw.id);
  const botId = str(raw.botId);
  if (id.length === 0 || botId.length === 0) return undefined;
  const rawStatus = str(raw.status, 'sent');
  const status: BotHandoffStatus =
    rawStatus === 'completed' || rawStatus === 'failed' ? rawStatus : 'sent';
  return {
    id,
    botId,
    botName: str(raw.botName),
    botHandle: str(raw.botHandle),
    botSessionId: optStr(raw.botSessionId),
    prompt: str(raw.prompt),
    status,
    summary: optStr(raw.summary),
    after: optStr(raw.after),
  };
}

function parseBotChangeCardFields(value: unknown): BotChangeCardFields {
  const raw = asObj(value);
  if (raw === undefined) {
    return {
      name: '',
      handle: '',
      description: '',
      avatar: defaultBotAvatar(),
      agentId: 'claude-code',
      targets: [],
      scope: standardPermissionScope(),
      limits: standardBotLimits(),
    };
  }
  return {
    name: str(raw.name),
    handle: str(raw.handle),
    description: str(raw.description),
    avatar: parseBotAvatar(raw.avatar),
    agentId: str(raw.agentId, 'claude-code'),
    model: optStr(raw.model),
    effort: optStr(raw.effort),
    targets: parseBotTargetRefs(raw.targets),
    scope: parsePermissionScope(raw.scope),
    limits: parseBotLimits(raw.limits),
    roleMarkdown: optStr(raw.roleMarkdown),
    keepSessions: optBool(raw.keepSessions),
  };
}

export function parseBotChangeEntry(raw: WireObj): BotChangeEntry | undefined {
  const id = str(raw.id);
  const rawAction = str(raw.action);
  if (id.length === 0) return undefined;
  if (rawAction !== 'create' && rawAction !== 'update' && rawAction !== 'delete' && rawAction !== 'role_edit') {
    return undefined;
  }
  const action: BotChangeAction = rawAction;
  const botId = optStr(raw.botId);
  let outcome: BotChangeOutcome | undefined;
  const rawOutcome = asObj(raw.outcome);
  if (rawOutcome !== undefined) {
    const kind = str(rawOutcome.kind);
    if (kind === 'done' || kind === 'declined' || kind === 'expired' || kind === 'ended' || kind === 'failed') {
      outcome = {
        kind: kind as BotChangeOutcomeKind,
        botId: kind === 'done' ? (optStr(rawOutcome.botId) ?? botId ?? '') : undefined,
        message: kind === 'failed' ? str(rawOutcome.message) : undefined,
      };
    }
  }
  const device = asObj(raw.device);
  const beforeObj = asObj(raw.before);
  return {
    id,
    action,
    botId,
    bot: parseBotChangeCardFields(raw.bot),
    before: beforeObj !== undefined ? parseBotChangeCardFields(beforeObj) : undefined,
    sessions: optNum(raw.sessions) !== undefined ? Math.round(num(raw.sessions, 0)) : undefined,
    expiresAt: num(raw.expiresAt, 0),
    outcome,
    deviceName: optStr(device?.name),
    after: optStr(raw.after),
  };
}

function formatScheduleSummary(trigger: unknown): string {
  const trig = asObj(trigger);
  const sched = asObj(trig?.schedule);
  if (sched === undefined) return '';
  const every = str(sched.every);
  const hour = Math.round(num(sched.hour, 0));
  const minute = Math.round(num(sched.minute, 0));
  const hh = hour < 10 ? `0${hour}` : `${hour}`;
  const mm = minute < 10 ? `0${minute}` : `${minute}`;
  if (every === 'hours') {
    const hours = Math.round(num(sched.hours, 1));
    return `Every ${hours}h`;
  }
  if (every === 'day') return `Daily ${hh}:${mm}`;
  if (every === 'weekdays') return `Weekdays ${hh}:${mm}`;
  if (every === 'week') return `Weekly ${hh}:${mm}`;
  if (every === 'month') return `Monthly ${hh}:${mm}`;
  return every;
}

export function parseBotRoutines(value: unknown, hostId: string): BotRoutineSummary[] {
  const raw = asObj(value);
  if (raw === undefined) return [];
  const out: BotRoutineSummary[] = [];
  for (const item of asArr(raw.routines)) {
    const obj = asObj(item);
    if (obj === undefined) continue;
    const id = str(obj.id);
    if (id.length === 0) continue;
    out.push({
      id,
      hostId,
      name: str(obj.name),
      prompt: str(obj.prompt),
      enabled: bool(obj.enabled, false),
      botId: optStr(obj.botId),
      projectPath: optStr(obj.projectPath),
      scheduleSummary: formatScheduleSummary(obj.trigger),
    });
  }
  return out;
}

function parseSingleConfigOption(value: unknown): SessionConfig | undefined {
  const option = asObj(value);
  if (option === undefined) return undefined;
  const id = str(option.id);
  if (id.length === 0) return undefined;
  const choices: ConfigChoice[] = [];
  for (const c of asArr(option.choices)) {
    const item = asObj(c);
    if (item === undefined) continue;
    choices.push({
      value: str(item.value),
      name: str(item.name),
      group: optStr(item.group),
      description: optStr(item.description),
      modelId: optStr(item.modelId),
    });
  }
  return {
    id,
    category: str(option.category),
    name: str(option.name),
    description: optStr(option.description),
    type: optStr(option.type),
    idleOnly: option.idleOnly === true,
    value: typeof option.value === 'boolean' ? option.value : str(option.value),
    choices,
  };
}

export function parseAgentStartOptions(value: unknown): AgentStartOptions[] {
  const out: AgentStartOptions[] = [];
  for (const item of asArr(value)) {
    const obj = asObj(item);
    if (obj === undefined) continue;
    const agentId = str(obj.agentId);
    if (agentId.length === 0) continue;
    const config: SessionConfig[] = [];
    for (const c of asArr(obj.config)) {
      const parsed = parseSingleConfigOption(c);
      if (parsed !== undefined) config.push(parsed);
    }
    let levels: Record<string, SessionConfig> | undefined;
    const rawLevels = asObj(obj.levels);
    if (rawLevels !== undefined) {
      levels = {};
      for (const key of Object.keys(rawLevels)) {
        const parsed = parseSingleConfigOption(rawLevels[key]);
        if (parsed !== undefined) levels[key] = parsed;
      }
    }
    const rawNoLevels = asArr(obj.noLevels)
      .filter((entry: unknown): boolean => typeof entry === 'string' && entry.length > 0)
      .map((entry: unknown): string => entry as string);
    const noLevels: string[] | undefined = rawNoLevels.length > 0 ? rawNoLevels : undefined;
    let remembered: Record<string, string | boolean> | undefined;
    const rawRemembered = asObj(obj.remembered);
    if (rawRemembered !== undefined) {
      remembered = {};
      for (const key of Object.keys(rawRemembered)) {
        const val = rawRemembered[key];
        if (typeof val === 'string' || typeof val === 'boolean') {
          remembered[key] = val;
        }
      }
    }
    const startMode = optStr(obj.startMode);
    out.push({ agentId, config, levels, noLevels, remembered, startMode });
  }
  return out;
}

// MARK: - Encoders matching HostClient+Bots.swift

function encodeAvatar(avatar: BotAvatar): WireObj {
  if (avatar.kind === 'monogram') {
    return {
      kind: 'monogram',
      text: avatar.text ?? 'B',
      palette: avatar.palette ?? 'fox',
    };
  }
  if (avatar.kind === 'image') {
    const obj: WireObj = { kind: 'image', file: avatar.file ?? '' };
    if (avatar.crop !== undefined) {
      obj.crop = { x: avatar.crop.x, y: avatar.crop.y, scale: avatar.crop.scale };
    }
    return obj;
  }
  return {
    kind: 'preset',
    preset: avatar.preset ?? 'architect',
    palette: avatar.palette ?? 'fox',
  };
}

function encodeAuthorizedHosts(hosts: BotAuthorizedHost[]): WireObj[] {
  return hosts.map((h: BotAuthorizedHost): WireObj => {
    const obj: WireObj = {
      hostId: h.hostId,
      projectMode: h.projectMode,
      projects: h.projects.map((p: BotAuthorizedProject): WireObj => {
        const po: WireObj = { path: p.path };
        if (p.name !== undefined) po.name = p.name;
        return po;
      }),
    };
    if (h.hostName !== undefined) obj.hostName = h.hostName;
    return obj;
  });
}

function encodeTargets(targets: BotTargetRef[]): WireObj[] {
  return targets.map((t: BotTargetRef): WireObj => {
    const obj: WireObj = { projectPath: t.projectPath };
    if (t.hostId !== undefined) obj.hostId = t.hostId;
    if (t.projectName !== undefined) obj.projectName = t.projectName;
    return obj;
  });
}

export function encodeBotDraft(draft: BotDraft): WireObj {
  const obj: WireObj = {
    name: draft.name,
    agentId: draft.agentId,
  };
  if (draft.handle !== undefined) obj.handle = draft.handle;
  if (draft.description !== undefined) obj.description = draft.description;
  if (draft.avatar !== undefined) obj.avatar = encodeAvatar(draft.avatar);
  if (draft.model !== undefined) obj.model = draft.model;
  if (draft.effort !== undefined) obj.effort = draft.effort;
  if (draft.authorizedHosts !== undefined) obj.authorizedHosts = encodeAuthorizedHosts(draft.authorizedHosts);
  if (draft.unassignedTargetPolicy !== undefined) obj.unassignedTargetPolicy = draft.unassignedTargetPolicy;
  if (draft.targetMode !== undefined) obj.targetMode = draft.targetMode;
  if (draft.targets !== undefined) obj.targets = encodeTargets(draft.targets);
  if (draft.scope !== undefined) obj.scope = { level: draft.scope.level, web: draft.scope.web };
  if (draft.limits !== undefined) {
    obj.limits = {
      maxConcurrent: draft.limits.maxConcurrent,
      maxDaily: draft.limits.maxDaily,
      timeLimitMinutes: draft.limits.timeLimitMinutes,
      maxUnattendedRounds: draft.limits.maxUnattendedRounds,
    };
  }
  if (draft.channels !== undefined) obj.channels = draft.channels;
  if (draft.roleMarkdown !== undefined) obj.roleMarkdown = draft.roleMarkdown;
  return obj;
}

export function encodeBotChanges(changes: BotChanges): WireObj {
  const obj: WireObj = {};
  if (changes.name !== undefined) obj.name = changes.name;
  if (changes.handle !== undefined) obj.handle = changes.handle;
  if (changes.description !== undefined) obj.description = changes.description;
  if (changes.avatar !== undefined) obj.avatar = encodeAvatar(changes.avatar);
  if (changes.agentId !== undefined) obj.agentId = changes.agentId;
  if (changes.clearModel === true) {
    obj.model = null;
  } else if (changes.model !== undefined) {
    obj.model = changes.model;
  }
  if (changes.clearEffort === true) {
    obj.effort = null;
  } else if (changes.effort !== undefined) {
    obj.effort = changes.effort;
  }
  if (changes.authorizedHosts !== undefined) obj.authorizedHosts = encodeAuthorizedHosts(changes.authorizedHosts);
  if (changes.unassignedTargetPolicy !== undefined) obj.unassignedTargetPolicy = changes.unassignedTargetPolicy;
  if (changes.targetMode !== undefined) obj.targetMode = changes.targetMode;
  if (changes.targets !== undefined) obj.targets = encodeTargets(changes.targets);
  if (changes.scope !== undefined) obj.scope = { level: changes.scope.level, web: changes.scope.web };
  if (changes.limits !== undefined) {
    obj.limits = {
      maxConcurrent: changes.limits.maxConcurrent,
      maxDaily: changes.limits.maxDaily,
      timeLimitMinutes: changes.limits.timeLimitMinutes,
      maxUnattendedRounds: changes.limits.maxUnattendedRounds,
    };
  }
  if (changes.channels !== undefined) obj.channels = changes.channels;
  if (changes.roleMarkdown !== undefined) obj.roleMarkdown = changes.roleMarkdown;
  if (changes.paused !== undefined) obj.paused = changes.paused;
  return obj;
}

export function encodeBotDispatchParams(params: BotDispatchParams): WireObj {
  const obj: WireObj = {
    botId: params.botId,
    targetHostId: params.targetHostId,
    projectPath: params.projectPath,
    title: params.title,
    prompt: params.prompt,
  };
  if (params.agentId !== undefined) obj.agentId = params.agentId;
  if (params.hasModel === true) {
    obj.model = params.model ?? null;
  } else if (params.model !== undefined) {
    obj.model = params.model;
  }
  if (params.worktree !== undefined) obj.worktree = params.worktree;
  if (params.sourceSessionId !== undefined) obj.sourceSessionId = params.sourceSessionId;
  if (params.hasSourceHostId === true) {
    obj.sourceHostId = params.sourceHostId ?? null;
  }
  return obj;
}

export function encodeBotChannelConfigPatch(patch: BotChannelConfigPatch): WireObj {
  const obj: WireObj = {};
  if (patch.enabled !== undefined) obj.enabled = patch.enabled;
  if (patch.hasDefaultBotId === true) {
    obj.defaultBotId = patch.defaultBotId ?? null;
  }
  if (patch.ownerIds !== undefined) obj.ownerIds = patch.ownerIds;
  if (patch.allowGroupMention !== undefined) obj.allowGroupMention = patch.allowGroupMention;
  if (patch.allowedChatIds !== undefined) obj.allowedChatIds = patch.allowedChatIds;
  return obj;
}

export function encodeBotChannelBindingPatch(patch: BotChannelBindingPatch): WireObj {
  const obj: WireObj = {};
  if (patch.enabled !== undefined) obj.enabled = patch.enabled;
  if (patch.replyMode !== undefined) obj.replyMode = patch.replyMode;
  if (patch.scope !== undefined) obj.scope = patch.scope;
  return obj;
}
