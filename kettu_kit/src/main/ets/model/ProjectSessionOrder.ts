// Desktop-ordered project session grouping, Home project aggregation, and local Home Bot ordering,
// ported 1:1 from Kettu for iOS ProjectSessionOrder.swift, HomeProjects.swift, and HomeBotsSection.swift.

import type { BotView } from './BotModels';
import type { HostSummary, NoProject, Project, SessionSort, SessionSummary } from './DomainModels';
import type { HomeNode } from './HomeTree';
import {
  homeNodeParentId,
  homeNodeRunningSession,
  homeNodeTitle,
  homeNodeUnseen,
} from './HomeTree';
import type { TaskSummary } from './WorkflowModels';

export type ProjectSessionGroupKind = 'pinned' | 'today' | 'yesterday' | 'this_week' | 'month' | 'all';

export interface ProjectSessionGroup {
  key: string;
  kind: ProjectSessionGroupKind;
  monthYear?: number;
  monthIndex?: number;
  rows: HomeRow[];
}

export type UnlistedOrderPlacement = 'top' | 'bottom';

export interface DateBucketResult {
  kind: 'today' | 'yesterday' | 'this_week' | 'month';
  key: string;
  monthYear?: number;
  monthIndex?: number;
}

/** Computes Today / Yesterday / Earlier this week / Month bucket for an epoch-ms timestamp. */
export function computeDateBucket(ms: number, nowMs: number = Date.now(), weekStartsOn: number = 0): DateBucketResult {
  const date = new Date(ms);
  const now = new Date(nowMs);
  const nowDayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const dateDayStart = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
  if (dateDayStart >= nowDayStart) {
    return { kind: 'today', key: 'today' };
  }
  const yesterdayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1).getTime();
  if (dateDayStart === yesterdayStart) {
    return { kind: 'yesterday', key: 'yesterday' };
  }
  const normalizedWeekStart = ((weekStartsOn % 7) + 7) % 7;
  const daysSinceWeekStart = ((now.getDay() - normalizedWeekStart) + 7) % 7;
  const weekStart = new Date(now.getFullYear(), now.getMonth(), now.getDate() - daysSinceWeekStart).getTime();
  if (dateDayStart >= weekStart) {
    return { kind: 'this_week', key: 'this_week' };
  }
  const year = date.getFullYear();
  const month = date.getMonth();
  return { kind: 'month', key: `month:${year}-${month}`, monthYear: year, monthIndex: month };
}

/** The fewest work sessions of one Bot in a project that fold into one row. */
export const BOT_WORK_FOLDS_FROM: number = 2;

/** A row of a project's list: a session or a task, or the work sessions one Bot has there. */
export interface HomeRow {
  /** The session's or the task's id, or the fold's own, which the computer's custom order names it by too. */
  id: string;
  /** Where a fold keeps whether it is open. */
  foldKey: string;
  /** The Bot whose work sessions these are; absent for a session or a task on its own. */
  botId?: string;
  /** One session or task, or the Bot's sessions, the latest first. Never empty. */
  nodes: HomeNode[];
  title: string;
  updatedAt: number;
  createdAt: number;
  pinnedAt?: number;
}

function singleRow(node: HomeNode): HomeRow {
  const id = homeNodeParentId(node);
  return {
    id,
    foldKey: `${node.hostId}/${id}`,
    nodes: [node],
    title: homeNodeTitle(node),
    updatedAt: node.updatedAt,
    createdAt: node.createdAt,
    pinnedAt: node.pinnedAt,
  };
}

function workBotId(node: HomeNode): string {
  return node.session?.origin === 'bot_work' ? (node.session.bot?.botId ?? '') : '';
}

/**
 * `nodes` as rows, the work sessions of each Bot that has several among them as one, in the first
 * one's place. Without a project nothing folds.
 */
export function homeRows(nodes: ReadonlyArray<HomeNode>, projectPath?: string): HomeRow[] {
  const work = new Map<string, HomeNode[]>();
  if (projectPath !== undefined) {
    for (let i = 0; i < nodes.length; i++) {
      const botId = workBotId(nodes[i]);
      if (botId.length === 0) continue;
      const list = work.get(botId) ?? [];
      list.push(nodes[i]);
      work.set(botId, list);
    }
  }
  const rows: HomeRow[] = [];
  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    const botId = workBotId(node);
    const group = botId.length > 0 ? work.get(botId) : undefined;
    if (group === undefined || group.length < BOT_WORK_FOLDS_FROM) {
      rows.push(singleRow(node));
      continue;
    }
    if (group[0].id !== node.id) continue;
    const latest = group.slice().sort(compareNodeLatestDesc);
    const id = `bot-work:${botId}:${projectPath}`;
    rows.push({
      id,
      foldKey: `${node.hostId}/${id}`,
      botId,
      nodes: latest,
      title: node.session?.bot?.botName ?? botId,
      updatedAt: latest[0].updatedAt,
      createdAt: Math.max(...latest.map((n: HomeNode): number => n.createdAt)),
    });
  }
  return rows;
}

function compareRowIds(a: HomeRow, b: HomeRow): number {
  return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
}

function compareLatest(a: HomeRow, b: HomeRow): number {
  if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
  if (a.createdAt !== b.createdAt) return b.createdAt - a.createdAt;
  return compareRowIds(a, b);
}

function compareNewest(a: HomeRow, b: HomeRow): number {
  if (a.createdAt !== b.createdAt) return b.createdAt - a.createdAt;
  if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
  return compareRowIds(a, b);
}

function comparePinOrder(a: HomeRow, b: HomeRow): number {
  const x = a.pinnedAt ?? 0;
  const y = b.pinnedAt ?? 0;
  if (x !== y) return x - y;
  return compareRowIds(a, b);
}

function compareByName(a: HomeRow, b: HomeRow): number {
  const cmp = a.title.localeCompare(b.title, undefined, { sensitivity: 'base', numeric: true });
  if (cmp !== 0) return cmp;
  if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
  return compareRowIds(a, b);
}

/** Sorts rows according to desktop's SessionSort + optional custom order. */
export function sortHomeRows(
  rows: ReadonlyArray<HomeRow>,
  sort: SessionSort,
  order: ReadonlyArray<string> | undefined,
  unlisted: UnlistedOrderPlacement,
): HomeRow[] {
  const copy = rows.slice();
  if (sort === 'activity') return copy.sort(compareLatest);
  if (sort === 'created') return copy.sort(compareNewest);
  if (sort === 'pin') return copy.sort(comparePinOrder);
  if (sort === 'name') return copy.sort(compareByName);
  // custom order
  const rank = new Map<string, number>();
  if (order !== undefined) {
    for (let i = 0; i < order.length; i++) {
      if (!rank.has(order[i])) {
        rank.set(order[i], i);
      }
    }
  }
  copy.sort((a: HomeRow, b: HomeRow): number => {
    const rx = rank.get(a.id);
    const ry = rank.get(b.id);
    if (rx !== undefined && ry !== undefined) return rx - ry;
    if (rx !== undefined && ry === undefined) return unlisted === 'bottom' ? -1 : 1;
    if (rx === undefined && ry !== undefined) return unlisted === 'top' ? -1 : 1;
    return unlisted === 'top' ? compareNewest(a, b) : comparePinOrder(a, b);
  });
  return copy;
}

/**
 * Groups a project's sessions and tasks in exact desktop sidebar order:
 * pinned rows first (in Pinned group's order), then the rest grouped by day/month for
 * `activity` / `created`, or as a single `all` group for `name` / `custom`. With `projectPath`,
 * the rest has one row for each Bot that has several work sessions there.
 */
export function groupProjectSessions(
  nodes: ReadonlyArray<HomeNode>,
  sort: SessionSort,
  order: ReadonlyArray<string> | undefined,
  pinnedSort: SessionSort,
  pinnedOrder: ReadonlyArray<string> | undefined,
  nowMs: number = Date.now(),
  weekStartsOn: number = 0,
  projectPath?: string,
): ProjectSessionGroup[] {
  const pinned = nodes.filter((n: HomeNode): boolean => n.pinnedAt !== undefined);
  const rest = nodes.filter((n: HomeNode): boolean => n.pinnedAt === undefined);
  const groups: ProjectSessionGroup[] = [];
  if (pinned.length > 0) {
    groups.push({
      key: 'pinned',
      kind: 'pinned',
      rows: sortHomeRows(homeRows(pinned), pinnedSort, pinnedOrder, 'bottom'),
    });
  }
  const ordered = sortHomeRows(homeRows(rest, projectPath), sort, order, 'top');
  if (sort === 'activity' || sort === 'created') {
    for (let i = 0; i < ordered.length; i++) {
      const row = ordered[i];
      const at = sort === 'created' ? row.createdAt : row.updatedAt;
      const bucket = computeDateBucket(at, nowMs, weekStartsOn);
      const last = groups.length > 0 ? groups[groups.length - 1] : undefined;
      if (last !== undefined && last.key === bucket.key) {
        last.rows.push(row);
      } else {
        groups.push({
          key: bucket.key,
          kind: bucket.kind,
          monthYear: bucket.monthYear,
          monthIndex: bucket.monthIndex,
          rows: [row],
        });
      }
    }
  } else if (ordered.length > 0) {
    groups.push({
      key: 'all',
      kind: 'all',
      rows: ordered,
    });
  }
  return groups;
}

/** A project's rows in the order its computer keeps for it, the pinned ones first, as Home lists them. */
export function orderProjectRows(row: HomeProjectRowModel, settings: NoProject | undefined): HomeRow[] {
  const sort: SessionSort = (row.project !== undefined ? row.project.sessionSort : settings?.sessionSort) ?? 'activity';
  const order = row.project !== undefined ? row.project.sessionOrder : settings?.sessionOrder;
  const groups = groupProjectSessions(
    row.nodes, sort, order, settings?.pinnedSessionSort ?? 'pin', settings?.pinnedSessionOrder,
    Date.now(), 0, row.project?.path,
  );
  const out: HomeRow[] = [];
  for (let i = 0; i < groups.length; i++) {
    for (let j = 0; j < groups[i].rows.length; j++) out.push(groups[i].rows[j]);
  }
  return out;
}

/** Returns true when a HomeNode's title, branch, or any child session matches `query`. */
export function homeNodeMatchesQuery(node: HomeNode, query: string): boolean {
  const needle = query.trim().toLowerCase();
  if (needle.length === 0) return true;
  if (homeNodeTitle(node).toLowerCase().includes(needle)) return true;
  if (node.session !== undefined && node.session.branch !== undefined &&
    node.session.branch.toLowerCase().includes(needle)) {
    return true;
  }
  if (node.task !== undefined && node.task.branch !== undefined &&
    node.task.branch.toLowerCase().includes(needle)) {
    return true;
  }
  for (let i = 0; i < node.children.length; i++) {
    const s = node.children[i].session;
    if (s === undefined) continue;
    if (s.title.toLowerCase().includes(needle)) return true;
    if (s.branch !== undefined && s.branch.toLowerCase().includes(needle)) return true;
  }
  return false;
}

// MARK: - Home Projects aggregation & priority line

export type HomeProjectLineKind = 'waiting' | 'running' | 'stopped' | 'unread' | 'latest' | 'empty';

export interface HomeProjectLine {
  kind: HomeProjectLineKind;
  nodes: HomeNode[];
  stoppedSummary?: SessionSummary;
  stoppedKind?: 'limit' | 'failed';
}

export interface HomeProjectRowModel {
  id: string;
  hostId: string;
  hostName: string;
  project?: Project;
  nodes: HomeNode[];
  updatedAt: number;
  line: HomeProjectLine;
  runningSession?: SessionSummary;
  unreadSessions: SessionSummary[];
  unreadTasks: TaskSummary[];
  hasUnread: boolean;
  panelSession?: SessionSummary;
}

/** How a session's last turn stopped, when a plan limit or an error stopped it. */
export function sessionStoppedKind(summary: SessionSummary): 'limit' | 'failed' | undefined {
  const reason = summary.lastTurn?.reason ?? summary.lastTurnReason;
  if (reason === 'limit') return 'limit';
  if (reason === 'failed' || summary.phase === 'error' || summary.status === 'failed') return 'failed';
  return undefined;
}

/** Computes the priority second line of a Home project row: waiting -> running -> stopped -> unread -> latest -> empty. */
export function computeHomeProjectLine(nodes: ReadonlyArray<HomeNode>): HomeProjectLine {
  const waiting: HomeNode[] = [];
  for (let i = 0; i < nodes.length; i++) {
    if (nodes[i].needsYou) waiting.push(nodes[i]);
  }
  if (waiting.length > 0) {
    return { kind: 'waiting', nodes: waiting };
  }
  const running: HomeNode[] = [];
  for (let i = 0; i < nodes.length; i++) {
    if (nodes[i].group === 'running') running.push(nodes[i]);
  }
  if (running.length > 0) {
    return { kind: 'running', nodes: running };
  }
  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    if (node.session === undefined) continue;
    const stopKind = sessionStoppedKind(node.session);
    if (stopKind !== undefined && (i === 0 || (node.session.attention !== undefined && node.session.attention !== 'none') || node.session.unread)) {
      return { kind: 'stopped', nodes: [node], stoppedSummary: node.session, stoppedKind: stopKind };
    }
  }
  for (let i = 0; i < nodes.length; i++) {
    if (homeNodeUnseen(nodes[i])) {
      return { kind: 'unread', nodes: [nodes[i]] };
    }
  }
  if (nodes.length > 0) {
    return { kind: 'latest', nodes: [nodes[0]] };
  }
  return { kind: 'empty', nodes: [] };
}

function compareNodeLatestDesc(a: HomeNode, b: HomeNode): number {
  if (a.updatedAt !== b.updatedAt) return b.updatedAt - a.updatedAt;
  return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
}

export function buildHomeProjectRow(host: HostSummary, project: Project | undefined, nodes: HomeNode[]): HomeProjectRowModel {
  const sortedNodes = nodes.slice().sort(compareNodeLatestDesc);
  const line = computeHomeProjectLine(sortedNodes);
  let runningSession: SessionSummary | undefined = undefined;
  if (line.kind === 'running' && line.nodes.length === 1) {
    runningSession = homeNodeRunningSession(line.nodes[0]);
  }
  const unreadSessions: SessionSummary[] = [];
  const unreadTasks: TaskSummary[] = [];
  let panelSession: SessionSummary | undefined = undefined;
  let fallbackPanelSession: SessionSummary | undefined = undefined;
  for (let i = 0; i < sortedNodes.length; i++) {
    const node = sortedNodes[i];
    if (node.session !== undefined) {
      if (node.session.unread) unreadSessions.push(node.session);
      if (fallbackPanelSession === undefined) fallbackPanelSession = node.session;
      if (panelSession === undefined && node.session.worktree === undefined) panelSession = node.session;
    }
    if (node.task !== undefined && node.task.unread) {
      unreadTasks.push(node.task);
    }
    for (let j = 0; j < node.children.length; j++) {
      const cs = node.children[j].session;
      if (cs !== undefined && cs.unread) unreadSessions.push(cs);
    }
  }
  const updatedAt = sortedNodes.length > 0 ? sortedNodes[0].updatedAt : (project?.lastOpenedAt ?? 0);
  return {
    id: `${host.id}/${project !== undefined ? project.path : ':none'}`,
    hostId: host.id,
    hostName: host.name,
    project,
    nodes: sortedNodes,
    updatedAt,
    line,
    runningSession,
    unreadSessions,
    unreadTasks,
    hasUnread: unreadSessions.length > 0 || unreadTasks.length > 0,
    panelSession: panelSession ?? fallbackPanelSession,
  };
}

export function isProjectRowPinned(row: HomeProjectRowModel): boolean {
  return row.project !== undefined && row.project.pinnedAt !== undefined;
}

interface IndexedProject {
  index: number;
  project: Project;
}

function orderPinnedProjects(
  pinned: ReadonlyArray<Project>,
  pinnedOrder: ReadonlyArray<string> | undefined,
): Project[] {
  if (pinned.length <= 1) return pinned.slice();
  const rank = new Map<string, number>();
  if (pinnedOrder !== undefined) {
    for (let i = 0; i < pinnedOrder.length; i++) {
      if (!rank.has(pinnedOrder[i])) rank.set(pinnedOrder[i], i);
    }
  }
  const indexed: IndexedProject[] = [];
  for (let i = 0; i < pinned.length; i++) {
    indexed.push({ index: i, project: pinned[i] });
  }
  indexed.sort((a: IndexedProject, b: IndexedProject): number => {
    const ra = rank.get(a.project.path);
    const rb = rank.get(b.project.path);
    if (ra !== undefined && rb !== undefined) return ra - rb;
    if (ra !== undefined) return -1;
    if (rb !== undefined) return 1;
    const pa = a.project.pinnedAt ?? 0;
    const pb = b.project.pinnedAt ?? 0;
    if (pa !== pb) return pa - pb;
    return a.index - b.index;
  });
  const out: Project[] = [];
  for (let i = 0; i < indexed.length; i++) {
    out.push(indexed[i].project);
  }
  return out;
}

/**
 * Builds Home project rows for one host: No project first (when scratch sessions exist),
 * then pinned projects in pinnedProjectOrder (or pinnedAt order), then unpinned projects in host order.
 */
export function buildHomeProjectsForHost(
  host: HostSummary,
  hostProjects: ReadonlyArray<Project>,
  hostNodes: ReadonlyArray<HomeNode>,
  pinnedProjectOrder?: ReadonlyArray<string>,
): HomeProjectRowModel[] {
  const byPath = new Map<string, HomeNode[]>();
  const scratch: HomeNode[] = [];
  for (let j = 0; j < hostNodes.length; j++) {
    const node = hostNodes[j];
    if (node.scratch) {
      scratch.push(node);
    } else {
      const bucket = byPath.get(node.projectPath) ?? [];
      bucket.push(node);
      byPath.set(node.projectPath, bucket);
    }
  }
  const out: HomeProjectRowModel[] = [];
  if (scratch.length > 0) {
    out.push(buildHomeProjectRow(host, undefined, scratch));
  }
  const pinned: Project[] = [];
  const unpinned: Project[] = [];
  for (let j = 0; j < hostProjects.length; j++) {
    const project = hostProjects[j];
    if (project.archivedAt !== undefined) continue;
    if (project.pinnedAt !== undefined) {
      pinned.push(project);
    } else {
      unpinned.push(project);
    }
  }
  const orderedPinned = orderPinnedProjects(pinned, pinnedProjectOrder);
  for (let j = 0; j < orderedPinned.length; j++) {
    const project = orderedPinned[j];
    out.push(buildHomeProjectRow(host, project, byPath.get(project.path) ?? []));
  }
  for (let j = 0; j < unpinned.length; j++) {
    const project = unpinned[j];
    out.push(buildHomeProjectRow(host, project, byPath.get(project.path) ?? []));
  }
  return out;
}

/**
 * Builds Home's desktop-ordered Projects rows: No project first (for each host with scratch
 * sessions), then each host's unarchived projects in pinned-then-host order.
 */
export function buildHomeProjects(
  hosts: ReadonlyArray<HostSummary>,
  projectsByHost: Record<string, Project[]>,
  allNodes: ReadonlyArray<HomeNode>,
  noProjectByHost?: Record<string, NoProject>,
): HomeProjectRowModel[] {
  const loose: HomeProjectRowModel[] = [];
  const placed: HomeProjectRowModel[] = [];
  const nodesByHost = new Map<string, HomeNode[]>();
  for (let i = 0; i < allNodes.length; i++) {
    const n = allNodes[i];
    const list = nodesByHost.get(n.hostId) ?? [];
    list.push(n);
    nodesByHost.set(n.hostId, list);
  }
  for (let i = 0; i < hosts.length; i++) {
    const host = hosts[i];
    const rows = buildHomeProjectsForHost(
      host,
      projectsByHost[host.id] ?? [],
      nodesByHost.get(host.id) ?? [],
      noProjectByHost?.[host.id]?.pinnedProjectOrder,
    );
    for (let j = 0; j < rows.length; j++) {
      if (rows[j].project === undefined) {
        loose.push(rows[j]);
      } else {
        placed.push(rows[j]);
      }
    }
  }
  return loose.concat(placed);
}

// MARK: - Local Home Bot ordering (persisted as newline-delimited `hostId/botId`)

export function homeBotOrderId(hostId: string, botId: string): string {
  return `${hostId}/${botId}`;
}

export function orderHomeBots(bots: ReadonlyArray<BotView>, saved: string): BotView[] {
  const ids = saved.split('\n').filter((line: string): boolean => line.length > 0);
  const rank = new Map<string, number>();
  for (let i = 0; i < ids.length; i++) {
    if (!rank.has(ids[i])) rank.set(ids[i], i);
  }
  const copy = bots.slice();
  copy.sort((a: BotView, b: BotView): number => {
    const keyA = homeBotOrderId(a.hostId, a.id);
    const keyB = homeBotOrderId(b.hostId, b.id);
    const rx = rank.get(keyA);
    const ry = rank.get(keyB);
    if (rx !== undefined && ry !== undefined) return rx - ry;
    if (rx !== undefined) return -1;
    if (ry !== undefined) return 1;
    if (a.createdAt !== b.createdAt) return a.createdAt - b.createdAt;
    return keyA < keyB ? -1 : keyA > keyB ? 1 : 0;
  });
  return copy;
}

/**
 * Computes the next persisted order string after moving `movingKey` to `targetKey`'s slot
 * among the currently `shownKeys`, while preserving off-filter computers' Bot positions.
 */
export function moveHomeBotOrder(
  movingKey: string,
  targetKey: string,
  shownKeys: ReadonlyArray<string>,
  saved: string,
): string | undefined {
  const order = shownKeys.slice();
  const from = order.indexOf(movingKey);
  const to = order.indexOf(targetKey);
  if (from < 0 || to < 0 || from === to) return undefined;
  order.splice(from, 1);
  order.splice(to, 0, movingKey);

  const all = saved.split('\n').filter((line: string): boolean => line.length > 0);
  for (let i = 0; i < shownKeys.length; i++) {
    if (!all.includes(shownKeys[i])) all.push(shownKeys[i]);
  }
  const shownSet = new Set<string>(order);
  let nextIdx = 0;
  for (let i = 0; i < all.length; i++) {
    if (shownSet.has(all[i]) && nextIdx < order.length) {
      all[i] = order[nextIdx];
      nextIdx++;
    }
  }
  return all.join('\n');
}
