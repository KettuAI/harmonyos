// Project-grouped Home rows and per-project session grouping, ported 1:1 from Kettu for iOS
// (HomeProjects.swift, ProjectSessionOrder.swift, and ProjectIcon.swift).

import type { HostSummary, SessionConfig, SessionSummary } from './DomainModels';
import type { HomeChild, HomeNode } from './HomeTree';
import type { TaskSummary } from './WorkflowModels';

export type ProjectIconKind = 'icon' | 'emoji';

export type ProjectIconColor =
  'red' | 'orange' | 'yellow' | 'green' | 'blue' | 'purple' | 'pink' | 'slate';

export interface ProjectIcon {
  kind: ProjectIconKind;
  value: string;
  color?: ProjectIconColor;
}

export type ProjectSessionSort = 'activity' | 'created' | 'name' | 'custom' | 'pin';

export interface HostProject {
  path: string;
  name: string;
  customName?: boolean;
  icon?: ProjectIcon;
  missing?: boolean;
  lastOpenedAt?: number;
  pinnedAt?: number;
  archivedAt?: number;
  order?: number;
  movable?: boolean;
  sessionSort?: ProjectSessionSort;
  sessionOrder?: string[];
  isRepository?: boolean;
}

export type HomeProjectLineKind = 'waiting' | 'running' | 'stopped' | 'unread' | 'latest' | 'empty';

export interface HomeProjectLine {
  kind: HomeProjectLineKind;
  nodes: HomeNode[];
  node?: HomeNode;
  session?: SessionSummary;
  waitingCount: number;
}

export interface HomeProjectItem {
  id: string;
  hostId: string;
  hostName: string;
  hostPlatform: string;
  hostConnected: boolean;
  hostConnecting: boolean;
  hostOffline: boolean;
  /** Undefined for the "No project" group of scratch sessions on this host. */
  project?: HostProject;
  nodes: HomeNode[];
  updatedAt: number;
  line: HomeProjectLine;
  hasUnread: boolean;
  unreadSessionIds: string[];
}

export type ProjectSessionGroupKind = 'pinned' | 'today' | 'yesterday' | 'thisWeek' | 'month' | 'all';

export interface ProjectSessionGroup {
  key: string;
  kind: ProjectSessionGroupKind;
  year?: number;
  month?: number;
  nodes: HomeNode[];
}

export interface ProjectStartAgentInfo {
  id: string;
  label: string;
}

export interface SimpleAgentChoice {
  id: string;
  name: string;
}

export interface SimpleAgentStartOptions {
  agentId: string;
  config: SessionConfig[];
}

const VALID_ICON_COLORS: Set<string> = new Set([
  'red', 'orange', 'yellow', 'green', 'blue', 'purple', 'pink', 'slate',
]);

const VALID_SESSION_SORTS: Set<string> = new Set([
  'activity', 'created', 'name', 'custom', 'pin',
]);

export function parseProjectIcon(raw: unknown): ProjectIcon | undefined {
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
    return undefined;
  }
  const obj = raw as Record<string, unknown>;
  const kind = obj.kind;
  const value = typeof obj.value === 'string' ? obj.value.trim() : '';
  if (value.length === 0) {
    return undefined;
  }
  if (kind === 'icon') {
    const rawColor = typeof obj.color === 'string' ? obj.color : '';
    const icon: ProjectIcon = { kind: 'icon', value };
    if (VALID_ICON_COLORS.has(rawColor)) {
      icon.color = rawColor as ProjectIconColor;
    }
    return icon;
  }
  if (kind === 'emoji') {
    return { kind: 'emoji', value };
  }
  return undefined;
}

export function parseProjectSessionSort(raw: unknown): ProjectSessionSort | undefined {
  if (typeof raw !== 'string') return undefined;
  return VALID_SESSION_SORTS.has(raw) ? raw as ProjectSessionSort : undefined;
}

export function projectPathBasename(path: string): string {
  const trimmed = path.replace(/[\\/]+$/, '');
  if (trimmed.length === 0) return path;
  const parts = trimmed.split(/[\\/]/);
  const last = parts[parts.length - 1];
  return last.length > 0 ? last : trimmed;
}

export function homeNodeTitle(node: HomeNode): string {
  if (node.session !== undefined) return node.session.title;
  if (node.task !== undefined) return node.task.title;
  return '';
}

export function homeNodeIsUnread(node: HomeNode): boolean {
  if (node.session !== undefined && (node.session.unread || node.session.attention === 'unread')) {
    return true;
  }
  if (node.task !== undefined && node.task.unread) {
    return true;
  }
  return false;
}

export function homeNodeWaitingTitle(node: HomeNode): string {
  if (node.session !== undefined && (node.session.phase === 'needs_you' || node.session.pendingRequestCount > 0)) {
    return node.session.title;
  }
  for (let i = 0; i < node.children.length; i++) {
    const child = node.children[i];
    if (child.waits && child.session !== undefined) {
      return child.session.title;
    }
  }
  return homeNodeTitle(node);
}

export function homeNodeRunningSession(node: HomeNode): SessionSummary | undefined {
  if (node.session !== undefined && node.session.phase === 'running') {
    return node.session;
  }
  for (let i = 0; i < node.children.length; i++) {
    const child = node.children[i];
    if (child.running && child.session !== undefined) {
      return child.session;
    }
  }
  return node.session;
}

export function homeNodeMatchesQuery(node: HomeNode, rawQuery: string): boolean {
  const needle = rawQuery.trim().toLowerCase();
  if (needle.length === 0) return true;
  if (homeNodeTitle(node).toLowerCase().includes(needle)) return true;
  if (node.session !== undefined) {
    if (node.session.branch !== undefined && node.session.branch.toLowerCase().includes(needle)) return true;
    if (node.session.agentName.toLowerCase().includes(needle)) return true;
  }
  if (node.task !== undefined) {
    if (node.task.branch !== undefined && node.task.branch.toLowerCase().includes(needle)) return true;
  }
  for (let i = 0; i < node.children.length; i++) {
    const c = node.children[i];
    if (c.session !== undefined) {
      if (c.session.title.toLowerCase().includes(needle)) return true;
      if (c.session.branch !== undefined && c.session.branch.toLowerCase().includes(needle)) return true;
    }
  }
  return false;
}

function isStoppedSummary(summary: SessionSummary): boolean {
  return summary.phase === 'error' ||
    summary.lastTurnReason === 'limit' ||
    summary.lastTurnReason === 'failed' ||
    summary.status === 'failed';
}

export function resolveHomeProjectLine(nodes: ReadonlyArray<HomeNode>): HomeProjectLine {
  const waiting: HomeNode[] = [];
  for (let i = 0; i < nodes.length; i++) {
    if (nodes[i].needsYou) waiting.push(nodes[i]);
  }
  if (waiting.length > 0) {
    let waitingCount = 0;
    for (let i = 0; i < waiting.length; i++) {
      const n = waiting[i];
      waitingCount += Math.max(1, n.requests, n.session?.pendingRequestCount ?? 0);
    }
    return { kind: 'waiting', nodes: waiting, node: waiting[0], waitingCount };
  }

  const running: HomeNode[] = [];
  for (let i = 0; i < nodes.length; i++) {
    if (nodes[i].group === 'running') running.push(nodes[i]);
  }
  if (running.length > 0) {
    return { kind: 'running', nodes: running, node: running[0], waitingCount: 0 };
  }

  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    const summary = node.session;
    if (summary === undefined) continue;
    if (isStoppedSummary(summary) && (i === 0 || summary.unread || summary.attention === 'unread')) {
      return { kind: 'stopped', nodes: [node], node, session: summary, waitingCount: 0 };
    }
  }

  for (let i = 0; i < nodes.length; i++) {
    if (homeNodeIsUnread(nodes[i])) {
      return { kind: 'unread', nodes: [nodes[i]], node: nodes[i], waitingCount: 0 };
    }
  }

  if (nodes.length > 0) {
    return { kind: 'latest', nodes: [nodes[0]], node: nodes[0], waitingCount: 0 };
  }

  return { kind: 'empty', nodes: [], waitingCount: 0 };
}

function latestNodeFirst(a: HomeNode, b: HomeNode): number {
  if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
  return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
}

function collectUnreadSessionIds(nodes: ReadonlyArray<HomeNode>): string[] {
  const ids: string[] = [];
  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    if (node.session !== undefined && (node.session.unread || node.session.attention === 'unread')) {
      ids.push(node.session.id);
    }
    for (let j = 0; j < node.children.length; j++) {
      const child: HomeChild = node.children[j];
      if (child.session !== undefined && (child.session.unread || child.session.attention === 'unread')) {
        ids.push(child.session.id);
      }
    }
  }
  return ids;
}

function hasUnreadTask(nodes: ReadonlyArray<HomeNode>): boolean {
  for (let i = 0; i < nodes.length; i++) {
    const task: TaskSummary | undefined = nodes[i].task;
    if (task !== undefined && task.unread) return true;
  }
  return false;
}

function makeHomeProjectItem(
  host: HostSummary,
  project: HostProject | undefined,
  nodes: HomeNode[]
): HomeProjectItem {
  const connected = host.signal === 'connected' || (host.signal === undefined && host.connection !== 'offline');
  const connecting = host.signal === 'connecting' || host.signal === 'reconnecting';
  const offline = !connected && !connecting;
  const unreadSessionIds = collectUnreadSessionIds(nodes);
  const updatedAt = nodes.length > 0 ? nodes[0].updatedAt : (project?.lastOpenedAt ?? 0);
  return {
    id: `${host.id}/${project !== undefined ? project.path : ':none'}`,
    hostId: host.id,
    hostName: host.name,
    hostPlatform: host.platform,
    hostConnected: connected,
    hostConnecting: connecting,
    hostOffline: offline,
    project,
    nodes,
    updatedAt,
    line: resolveHomeProjectLine(nodes),
    hasUnread: unreadSessionIds.length > 0 || hasUnreadTask(nodes),
    unreadSessionIds,
  };
}

/**
 * Builds Home's project rows matching iOS `HomeProject.rows(hosts)`:
 * 1. "No project" rows first (one per host that has scratch sessions).
 * 2. Each host's non-archived projects in host sidebar order.
 * 3. Fallback projects synthesized from session paths not yet in `projectsByHost` (for offline
 *    cache or pre-`projects.list` hosts), sorted by most recent activity.
 */
export function buildHomeProjects(
  hosts: ReadonlyArray<HostSummary>,
  projectsByHost: Record<string, HostProject[]>,
  nodesByHost: Map<string, HomeNode[]>
): HomeProjectItem[] {
  const loose: HomeProjectItem[] = [];
  const placed: HomeProjectItem[] = [];

  for (let h = 0; h < hosts.length; h++) {
    const host = hosts[h];
    const hostNodes = nodesByHost.get(host.id) ?? [];
    const byPath: Map<string, HomeNode[]> = new Map();
    const scratch: HomeNode[] = [];

    for (let i = 0; i < hostNodes.length; i++) {
      const node = hostNodes[i];
      if (node.scratch || node.projectPath.length === 0) {
        scratch.push(node);
      } else {
        const list = byPath.get(node.projectPath) ?? [];
        list.push(node);
        byPath.set(node.projectPath, list);
      }
    }

    if (scratch.length > 0) {
      scratch.sort(latestNodeFirst);
      loose.push(makeHomeProjectItem(host, undefined, scratch));
    }

    const hostProjects = projectsByHost[host.id] ?? [];
    const seenPaths: Set<string> = new Set();

    for (let i = 0; i < hostProjects.length; i++) {
      const project = hostProjects[i];
      if (project.archivedAt !== undefined) continue;
      if (seenPaths.has(project.path)) continue;
      seenPaths.add(project.path);
      const nodes = (byPath.get(project.path) ?? []).slice().sort(latestNodeFirst);
      placed.push(makeHomeProjectItem(host, project, nodes));
    }

    // Fallback for sessions whose projectPath isn't in hostProjects (e.g. cold cache / older host).
    const fallbackItems: HomeProjectItem[] = [];
    byPath.forEach((groupNodes: HomeNode[], path: string): void => {
      if (seenPaths.has(path)) return;
      const sorted = groupNodes.slice().sort(latestNodeFirst);
      const first = sorted[0];
      const fallbackName =
        (first?.session !== undefined && first.session.projectName.length > 0 ? first.session.projectName : '') ||
        (first?.task !== undefined && first.task.projectName.length > 0 ? first.task.projectName : '') ||
        projectPathBasename(path);
      const hasBranch = sorted.some((n: HomeNode): boolean =>
        (n.session?.branch !== undefined && n.session.branch.length > 0) ||
        (n.task?.branch !== undefined && n.task.branch.length > 0)
      );
      const synthetic: HostProject = {
        path,
        name: fallbackName,
        lastOpenedAt: first?.updatedAt ?? 0,
        isRepository: hasBranch,
      };
      fallbackItems.push(makeHomeProjectItem(host, synthetic, sorted));
    });
    fallbackItems.sort((a: HomeProjectItem, b: HomeProjectItem): number => {
      if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
      return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
    });
    for (let i = 0; i < fallbackItems.length; i++) {
      placed.push(fallbackItems[i]);
    }
  }

  return loose.concat(placed);
}

// MARK: Per-project session grouping (iOS ProjectSessionOrder.swift)

function parentRawId(node: HomeNode): string {
  if (node.kind === 'task' && node.task !== undefined) {
    return node.task.id;
  }
  if (node.session !== undefined) {
    const prefix = node.hostId + '/';
    return node.session.id.startsWith(prefix) ? node.session.id.substring(prefix.length) : node.session.id;
  }
  return node.id;
}

function compareLatest(a: HomeNode, b: HomeNode): number {
  if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
  if (a.createdAt !== b.createdAt) return b.createdAt - a.createdAt;
  const ap = parentRawId(a);
  const bp = parentRawId(b);
  return ap < bp ? -1 : ap > bp ? 1 : 0;
}

function compareNewest(a: HomeNode, b: HomeNode): number {
  if (a.createdAt !== b.createdAt) return b.createdAt - a.createdAt;
  if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
  const ap = parentRawId(a);
  const bp = parentRawId(b);
  return ap < bp ? -1 : ap > bp ? 1 : 0;
}

function comparePinOrder(a: HomeNode, b: HomeNode): number {
  const x = a.pinnedAt ?? 0;
  const y = b.pinnedAt ?? 0;
  if (x !== y) return x - y;
  const ap = parentRawId(a);
  const bp = parentRawId(b);
  return ap < bp ? -1 : ap > bp ? 1 : 0;
}

export function sortProjectNodes(
  nodes: ReadonlyArray<HomeNode>,
  sort: ProjectSessionSort,
  order: ReadonlyArray<string> | undefined,
  unlisted: 'top' | 'bottom'
): HomeNode[] {
  const copy = nodes.slice();
  if (sort === 'activity') return copy.sort(compareLatest);
  if (sort === 'created') return copy.sort(compareNewest);
  if (sort === 'pin') return copy.sort(comparePinOrder);
  if (sort === 'name') {
    return copy.sort((a: HomeNode, b: HomeNode): number => {
      const cmp = homeNodeTitle(a).localeCompare(homeNodeTitle(b), undefined, { numeric: true, sensitivity: 'base' });
      if (cmp !== 0) return cmp;
      return compareLatest(a, b);
    });
  }
  // custom
  const rank: Map<string, number> = new Map();
  if (order !== undefined) {
    for (let i = 0; i < order.length; i++) {
      if (!rank.has(order[i])) rank.set(order[i], i);
    }
  }
  return copy.sort((a: HomeNode, b: HomeNode): number => {
    const rx = rank.get(parentRawId(a));
    const ry = rank.get(parentRawId(b));
    if (rx !== undefined && ry !== undefined) return rx - ry;
    if (rx !== undefined) return unlisted === 'bottom' ? -1 : 1;
    if (ry !== undefined) return unlisted === 'top' ? -1 : 1;
    return unlisted === 'top' ? compareNewest(a, b) : comparePinOrder(a, b);
  });
}

export interface DayBucketDescriptor {
  key: string;
  kind: ProjectSessionGroupKind;
  year?: number;
  month?: number;
}

/** Local-time day/week/month bucket matching iOS `ProjectSessionOrder.day`. */
export function projectSessionDayBucket(epochMs: number, nowMs: number): DayBucketDescriptor {
  const now = new Date(nowMs);
  const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  if (epochMs >= startOfToday) {
    return { key: 'today', kind: 'today' };
  }
  const startOfYesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1).getTime();
  if (epochMs >= startOfYesterday) {
    return { key: 'yesterday', kind: 'yesterday' };
  }
  // Start of current week (Sunday = 0, matching default calendar week start)
  const startOfWeek = new Date(now.getFullYear(), now.getMonth(), now.getDate() - now.getDay()).getTime();
  if (epochMs >= startOfWeek) {
    return { key: 'thisWeek', kind: 'thisWeek' };
  }
  const d = new Date(epochMs);
  const year = d.getFullYear();
  const month = d.getMonth() + 1;
  return { key: `month:${year}-${month}`, kind: 'month', year, month };
}

export function groupProjectSessions(
  nodes: ReadonlyArray<HomeNode>,
  sort: ProjectSessionSort = 'activity',
  order: ReadonlyArray<string> | undefined = undefined,
  pinnedSort: ProjectSessionSort = 'pin',
  pinnedOrder: ReadonlyArray<string> | undefined = undefined,
  nowMs: number = Date.now()
): ProjectSessionGroup[] {
  const pinned: HomeNode[] = [];
  const rest: HomeNode[] = [];
  for (let i = 0; i < nodes.length; i++) {
    if (nodes[i].pinnedAt !== undefined) {
      pinned.push(nodes[i]);
    } else {
      rest.push(nodes[i]);
    }
  }

  const groups: ProjectSessionGroup[] = [];
  if (pinned.length > 0) {
    groups.push({
      key: 'pinned',
      kind: 'pinned',
      nodes: sortProjectNodes(pinned, pinnedSort, pinnedOrder, 'bottom'),
    });
  }

  const ordered = sortProjectNodes(rest, sort, order, 'top');
  if (sort === 'activity' || sort === 'created') {
    for (let i = 0; i < ordered.length; i++) {
      const node = ordered[i];
      const at = sort === 'created' ? node.createdAt : node.updatedAt;
      const bucket = projectSessionDayBucket(at, nowMs);
      const last = groups.length > 0 ? groups[groups.length - 1] : undefined;
      if (last !== undefined && last.key === bucket.key) {
        last.nodes.push(node);
      } else {
        groups.push({
          key: bucket.key,
          kind: bucket.kind,
          year: bucket.year,
          month: bucket.month,
          nodes: [node],
        });
      }
    }
  } else if (ordered.length > 0) {
    groups.push({ key: 'all', kind: 'all', nodes: ordered });
  }

  return groups;
}

/**
 * Resolves the agent & model badge shown on the right of `ProjectNewSessionBar`
 * (matching iOS `ProjectPage.startAgent`).
 */
export function resolveProjectStartAgent(
  agents: ReadonlyArray<SimpleAgentChoice>,
  agentOptions: ReadonlyArray<SimpleAgentStartOptions>,
  preferredAgentId?: string
): ProjectStartAgentInfo | undefined {
  if (agents.length === 0) return undefined;
  const wanted = preferredAgentId !== undefined && preferredAgentId.length > 0 ? preferredAgentId : 'claude-code';
  let chosen = agents.find((a: SimpleAgentChoice): boolean => a.id === wanted);
  if (chosen === undefined) chosen = agents[0];
  if (chosen === undefined) return undefined;

  const opts = agentOptions.find((o: SimpleAgentStartOptions): boolean => o.agentId === chosen!.id);
  if (opts !== undefined) {
    for (let i = 0; i < opts.config.length; i++) {
      const cfg = opts.config[i];
      if (cfg.category === 'model' && cfg.type !== 'boolean') {
        const val = typeof cfg.value === 'string' ? cfg.value : '';
        const choice = cfg.choices?.find((c): boolean => c.value === val);
        const label = choice?.name ?? val;
        if (label.length > 0) {
          return { id: chosen.id, label };
        }
      }
    }
  }
  return { id: chosen.id, label: chosen.name };
}
