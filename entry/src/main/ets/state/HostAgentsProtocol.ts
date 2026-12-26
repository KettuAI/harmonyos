// Wire protocol parsers for Kettu Host Agents, Harnesses, Providers, Environment,
// Light Agents & live events.

import type {
  AgentAccountInfo,
  AgentApiKeyInfo,
  AgentCliInfo,
  AgentDotColor,
  AgentInstallMethod,
  AgentPackageInfo,
  AgentProviderAccount,
  AgentProviderInfo,
  AgentProviderMethod,
  AgentTaskInfo,
  HarnessUninstallPlan,
  HostEnvironmentInfo,
  LightAgentChoice,
  RichAgentStatus,
} from '../../../../../kettu_kit/src/main/ets/index';
import { AGENT_DOT_COLORS } from '../../../../../kettu_kit/src/main/ets/index';

type WireObject = Record<string, unknown>;

function obj(v: unknown): WireObject | undefined {
  return typeof v === 'object' && v !== null && !Array.isArray(v) ? (v as WireObject) : undefined;
}

function str(v: unknown, fallback: string = ''): string {
  return typeof v === 'string' ? v : fallback;
}

function optStr(v: unknown): string | undefined {
  return typeof v === 'string' && v.length > 0 ? v : undefined;
}

function num(v: unknown, fallback: number = 0): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : fallback;
}

function optNum(v: unknown): number | undefined {
  return typeof v === 'number' && Number.isFinite(v) ? v : undefined;
}

function bool(v: unknown, fallback: boolean = false): boolean {
  return typeof v === 'boolean' ? v : fallback;
}

function strArray(v: unknown): string[] {
  if (!Array.isArray(v)) return [];
  const out: string[] = [];
  for (let i = 0; i < v.length; i++) {
    if (typeof v[i] === 'string') out.push(v[i] as string);
  }
  return out;
}

function parseApiKey(v: unknown): AgentApiKeyInfo | undefined {
  const o = obj(v);
  if (o === undefined) return undefined;
  return {
    set: bool(o.set, false) || optStr(o.hint) !== undefined,
    env: optStr(o.env),
    hint: optStr(o.hint) ?? optStr(o.preview),
    source: optStr(o.source),
  };
}

function parseAccount(v: unknown): AgentAccountInfo | undefined {
  const o = obj(v);
  if (o === undefined) return undefined;
  return {
    signedIn: bool(o.signedIn, optStr(o.email) !== undefined || optStr(o.label) !== undefined),
    email: optStr(o.email),
    plan: optStr(o.plan),
    label: optStr(o.label) ?? optStr(o.name),
    needsLogin: typeof o.needsLogin === 'boolean' ? o.needsLogin : undefined,
  };
}

function parseProvider(v: unknown): AgentProviderInfo | undefined {
  const o = obj(v);
  if (o === undefined) return undefined;
  const id = optStr(o.id);
  if (id === undefined) return undefined;
  const accounts: AgentProviderAccount[] = [];
  if (Array.isArray(o.accounts)) {
    for (let i = 0; i < o.accounts.length; i++) {
      const a = obj(o.accounts[i]);
      if (a === undefined) continue;
      const aid = optStr(a.id) ?? optStr(a.email) ?? `acc-${i}`;
      accounts.push({
        id: aid,
        label: str(a.label) || str(a.name) || str(a.email) || aid,
        email: optStr(a.email),
        active: bool(a.active, false),
      });
    }
  }
  const methods: AgentProviderMethod[] = [];
  if (Array.isArray(o.methods)) {
    for (let i = 0; i < o.methods.length; i++) {
      const m = obj(o.methods[i]);
      if (m === undefined) continue;
      const mid = optStr(m.id);
      if (mid === undefined) continue;
      methods.push({
        id: mid,
        label: str(m.label) || mid,
        kind: str(m.kind) || 'action',
        url: optStr(m.url),
        hint: optStr(m.hint),
      });
    }
  }
  return {
    id,
    name: str(o.name) || id,
    connected: bool(o.connected, accounts.length > 0),
    enabled: bool(o.enabled, true),
    takesKey: Array.isArray(o.methods) && o.methods.some((m: unknown): boolean => obj(m)?.type === 'key'),
    apiKey: parseApiKey(o.apiKey),
    account: parseAccount(o.account),
    accounts,
    methods,
    modelsCount: optNum(o.modelsCount),
    note: optStr(o.note),
  };
}

export function parseRichAgentStatus(raw: unknown): RichAgentStatus | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = optStr(o.id);
  if (id === undefined) return undefined;
  const cliObj = obj(o.cli);
  const pkgObj = obj(o.package) ?? obj(o.pkg);
  const taskObj = obj(o.task);
  const stateStr = str(o.state);

  const cli: AgentCliInfo | undefined = cliObj !== undefined ? {
    found: bool(cliObj.found, cliObj.installed !== undefined && cliObj.installed !== null),
    path: optStr(cliObj.path),
    version: optStr(cliObj.version) ?? optStr(obj(cliObj.installed)?.version) ?? optStr(cliObj.installed),
    source: optStr(cliObj.source),
  } : undefined;

  const pkg: AgentPackageInfo | undefined = pkgObj !== undefined ? {
    installed: bool(pkgObj.installed, false),
    version: optStr(pkgObj.version),
  } : undefined;

  const installMethods: AgentInstallMethod[] = [];
  if (Array.isArray(o.installMethods)) {
    for (let i = 0; i < o.installMethods.length; i++) {
      const m = obj(o.installMethods[i]);
      if (m === undefined) continue;
      const mid = optStr(m.id);
      if (mid === undefined) continue;
      installMethods.push({
        id: mid,
        label: str(m.label) || mid,
        command: optStr(m.command),
        recommended: typeof m.recommended === 'boolean' ? m.recommended : undefined,
      });
    }
  }

  const providers: AgentProviderInfo[] = [];
  if (Array.isArray(o.providers)) {
    for (let i = 0; i < o.providers.length; i++) {
      const p = parseProvider(o.providers[i]);
      if (p !== undefined) providers.push(p);
    }
  }

  const task: AgentTaskInfo | undefined = taskObj !== undefined ? {
    id: optStr(taskObj.id) ?? id,
    kind: str(taskObj.kind) || 'install',
    status: str(taskObj.status) || str(taskObj.state) || 'running',
    message: optStr(taskObj.message) ?? optStr(taskObj.error),
    startedAt: optNum(taskObj.startedAt),
    lines: strArray(taskObj.lines ?? taskObj.log ?? taskObj.progress),
  } : undefined;

  const missing = stateStr === 'not-installed' || stateStr === 'node-missing' || stateStr === 'node-outdated';
  const available = typeof o.available === 'boolean'
    ? o.available
    : (!missing && o.registered !== false && (pkg?.installed !== false || cli?.found === true));
  const uninstalled = o.uninstalled === true;
  const binaryOverride = optStr(o.binaryOverride);
  const installedOnDisk = isHarnessInstalledFromWire(o, stateStr, missing, uninstalled, binaryOverride, pkgObj, pkg, cli);

  // The user's own program comes first: updating it brings the package along.
  const cliUpdate = optStr(obj(cliObj?.update)?.version);
  const pkgUpdate = obj(o.release) !== undefined || pkgObj !== undefined ? obj(o.update) : undefined;
  const runs = cliObj !== undefined ? cli?.version : optStr(o.version);
  const carried = optStr(pkgUpdate?.cliVersion);
  // An update that brings no newer agent is named by the version of its package.
  const latestVersion = cliUpdate ??
    (obj(o.release) === undefined && carried !== undefined && carried !== runs ? carried : optStr(pkgUpdate?.adapterVersion));
  const offered = latestVersion !== undefined;
  // With its checks off the computer marks every update as skipped, so that says nothing about this one.
  const checksOff = o.updateChecksOff === true;
  const updateAvailable = offered && !checksOff && o.updateSkipped !== true;

  return {
    id,
    name: str(o.name) || id,
    harnessName: optStr(o.harnessName),
    kind: str(o.kind) || (o.custom === true ? 'custom' : 'builtin'),
    available,
    enabled: o.disabled !== true && o.enabled !== false,
    custom: bool(o.custom, false),
    added: o.isDefault === false && obj(o.plugin) === undefined,
    harnessId: optStr(o.harnessId) ?? id.split('~')[0],
    color: AGENT_DOT_COLORS.find((dot: AgentDotColor): boolean => dot.id === o.color)?.hex,
    command: optStr(o.command),
    binary: optStr(o.binaryOverride),
    program: optStr(obj(o.program)?.command),
    takesProgram: o.program !== null,
    cli,
    pkg,
    apiKey: parseApiKey(o.apiKey),
    account: parseAccount(o.account),
    providers,
    installMethods,
    task,
    updateAvailable,
    updateOnOwnPage: updateAvailable || (offered && checksOff),
    updateRoute: cliUpdate !== undefined ? 'cli' : (offered ? 'package' : undefined),
    latestVersion,
    supportsUninstall: typeof o.supportsUninstall === 'boolean'
      ? o.supportsUninstall
      : (!uninstalled && (o.custom === true || installedOnDisk)),
    supportsApiKey: bool(o.supportsApiKey, obj(o.apiKey) !== undefined),
    supportsLogout: o.canLogout === true,
    error: optStr(o.error) ?? task?.message,
  };
}

export function parseRichAgentList(raw: unknown): RichAgentStatus[] {
  if (!Array.isArray(raw)) return [];
  const out: RichAgentStatus[] = [];
  for (let i = 0; i < raw.length; i++) {
    const parsed = parseRichAgentStatus(raw[i]);
    if (parsed !== undefined) out.push(parsed);
  }
  return out;
}

/** Matches desktop's `isHarnessInstalled` / `programHere` predicate on raw `agents.list` entries. */
function isHarnessInstalledFromWire(
  o: WireObject,
  stateStr: string,
  missing: boolean,
  uninstalled: boolean,
  binaryOverride: string | undefined,
  pkgObj: WireObject | undefined,
  pkg: AgentPackageInfo | undefined,
  cli: AgentCliInfo | undefined,
): boolean {
  if (uninstalled) return false;
  if (binaryOverride !== undefined && binaryOverride.trim().length > 0) return true;
  const awaitsPkg = pkgObj !== undefined && pkg?.installed !== true && stateStr === 'available' &&
    !(pkgObj.isSdk === true && cli?.found === true);
  if (awaitsPkg) return false;
  if (cli?.found === true) return true;

  const reasonObj = obj(o.reason);
  let reasonKind = optStr(reasonObj?.kind);
  if (reasonKind === undefined && missing) {
    reasonKind = stateStr === 'not-installed' ? 'not-installed' : 'needs-node';
  }
  const hasRelease = obj(o.release) !== undefined;

  if (pkgObj !== undefined) {
    if (pkg?.installed !== true) {
      return hasRelease && reasonKind !== 'not-installed' && reasonKind !== 'no-version';
    }
    if (!missing) return true;
    return reasonKind !== undefined && reasonKind !== 'not-installed' && reasonKind !== 'no-version';
  }

  if (!missing) {
    if (optStr(o.binaryCommand) !== undefined && o.binaryPath === null && !hasRelease) return false;
    return true;
  }
  return hasRelease && reasonKind !== undefined && reasonKind !== 'not-installed' && reasonKind !== 'no-version';
}

export interface HostUninstallAgentEntry {
  id: string;
  harnessId?: string;
  registered?: boolean;
}

export interface HostHarnessUninstallOps {
  uninstall: (harnessId: string, removeProgram: boolean) => Promise<string | undefined>;
  removeAgent: (agentId: string) => Promise<void>;
  markUninstalled: (harnessId: string) => Promise<void>;
}

/**
 * Uninstalls a harness on the host in the same 3-step sequence as desktop and iOS:
 * 1. `agents.uninstall` to remove Kettu-managed files (and optionally run the CLI uninstaller).
 * 2. `settings.removeAgent(..., trash: false)` for every registered agent on this harness.
 * 3. `settings.update` with `agents.<harnessId> = { uninstalled: true, enabled: false }`.
 */
export async function runHostHarnessUninstall(
  harnessId: string,
  allAgents: ReadonlyArray<HostUninstallAgentEntry>,
  ops: HostHarnessUninstallOps,
  removeProgram: boolean = false,
): Promise<string | undefined> {
  const uninstallError = await ops.uninstall(harnessId, removeProgram);
  const registeredIds: string[] = [];
  for (let i = 0; i < allAgents.length; i++) {
    const candidate = allAgents[i];
    const candidateHarness = candidate.harnessId ?? candidate.id.split('~')[0];
    if (candidateHarness === harnessId && candidate.registered !== false && !registeredIds.includes(candidate.id)) {
      registeredIds.push(candidate.id);
    }
  }
  for (let i = 0; i < registeredIds.length; i++) {
    await ops.removeAgent(registeredIds[i]);
  }
  await ops.markUninstalled(harnessId);
  return uninstallError;
}

export function parseHostEnvironment(raw: unknown): HostEnvironmentInfo {
  const o = obj(raw) ?? {};
  return {
    shellPath: str(o.shellPath),
    detectedShell: optStr(o.detectedShell) ?? optStr(o.shell),
    nodeVersion: optStr(o.nodeVersion) ?? optStr(o.node),
    npmVersion: optStr(o.npmVersion) ?? optStr(o.npm),
    gitVersion: optStr(o.gitVersion) ?? optStr(o.git),
    pathEntries: strArray(o.pathEntries ?? o.paths),
    updatedAt: optNum(o.updatedAt),
  };
}

export function parseHarnessUninstallPlan(raw: unknown): HarnessUninstallPlan {
  const o = obj(raw) ?? {};
  return {
    id: str(o.id),
    name: str(o.name) || str(o.id),
    canUninstall: bool(o.canUninstall, true),
    files: strArray(o.files ?? o.paths),
    warning: optStr(o.warning),
  };
}

export function parseLightAgents(raw: unknown): LightAgentChoice[] {
  const list = Array.isArray(raw) ? raw : (Array.isArray(obj(raw)?.agents) ? (obj(raw)!.agents as unknown[]) : []);
  const out: LightAgentChoice[] = [];
  for (let i = 0; i < list.length; i++) {
    const item = obj(list[i]);
    if (item === undefined) continue;
    const id = optStr(item.id);
    if (id === undefined) continue;
    out.push({
      id,
      name: str(item.name) || id,
      available: bool(item.available, true),
      models: strArray(item.models),
    });
  }
  return out;
}

/** The harnesses that carry agents besides their own one. */
const HARNESSES_WITH_ADDED_AGENTS: string[] = [
  'claude-code', 'codex', 'deepseek', 'codebuddy', 'antigravity', 'zcode', 'kiro', 'trae',
];

/** The harnesses on the computer an agent can be added to, by their own agents. */
export function harnessesToAddTo(agents: RichAgentStatus[]): RichAgentStatus[] {
  return agents.filter((agent: RichAgentStatus): boolean =>
    !agent.added && agent.available && HARNESSES_WITH_ADDED_AGENTS.includes(agent.harnessId));
}

/** The harnesses whose agents have a mode for new sessions on the computer; it refuses one for any other. */
const START_MODE_HARNESSES: string[] = ['claude-code', 'codex', 'deepseek', 'antigravity', 'grok', 'pi', 'omp'];

export function takesStartMode(harnessId: string): boolean {
  return START_MODE_HARNESSES.includes(harnessId);
}

/** The computer keeps one list of the agents turned off, and takes it whole. */
export function agentsTurnedOff(current: string[], agentId: string, enabled: boolean): string[] {
  const others = current.filter((id: string): boolean => id !== agentId);
  return enabled ? others : [...others, agentId];
}
