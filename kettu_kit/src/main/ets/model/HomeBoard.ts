// What Home draws, apart from how: the pinned sessions, then the Bots and the projects of every
// computer, and the one state each row says at its end.

import type { BotRequest, BotView } from './BotModels';
import { isBotRequestTerminal } from './BotModels';
import type { HostSummary, NoProject, Project, SessionSummary } from './DomainModels';
import type { HomeProjectLayout, HomeProjectSort } from './HomeDisplay';
import { buildHomeProjectsSnapshot } from './HomeDisplay';
import type { HomeNode } from './HomeTree';
import { ownSessionTitle } from './SessionTitles';
import { homeNodeUnseen } from './HomeTree';
import type { HomeProjectRowModel, HomeRow } from './ProjectSessionOrder';
import { buildHomeProjectRow, homeBotOrderId, orderHomeBots, sessionStoppedKind } from './ProjectSessionOrder';

/** What Home's list is narrowed to. */
export type HomeOnly = 'all' | 'waiting' | 'running' | 'unread';

export type HomeRowEndKind = 'none' | 'waits' | 'runs' | 'failed' | 'limit' | 'unread' | 'time' | 'pull';

/** The one mark at a row's end. */
export interface HomeRowEnd {
  kind: HomeRowEndKind;
  /** Which step it is at, such as `2/5`; in place of the time for a workflow task. */
  step?: string;
  /** When it was last active, epoch ms. */
  at?: number;
  pullNumber?: number;
  pullState?: string;
  /** The user has not seen the session behind the pull request. */
  unread?: boolean;
}

export type HomeBotLineState = 'waits' | 'runs' | 'done' | 'paused' | 'quiet';

/** What a Bot does now, as its row says it. */
export interface HomeBotLine {
  state: HomeBotLineState;
  text: string;
  at?: number;
}

export interface HomeBotItem {
  id: string;
  hostId: string;
  hostName: string;
  bot: BotView;
  line: HomeBotLine;
}

export interface HomeBoardGroup {
  host: HostSummary;
  bots: HomeBotItem[];
  projects: HomeProjectRowModel[];
  waiting: number;
  running: number;
}

export interface HomeBoard {
  pinned: HomeNode[];
  /** One for each computer, with its projects while the list is grouped by computer. */
  groups: HomeBoardGroup[];
  /** Drawn as one list of Bots and one of projects: a single computer, or the flat list of all. */
  parts: boolean;
  bots: HomeBotItem[];
  /** The projects while it is drawn as parts. */
  projects: HomeProjectRowModel[];
  empty: boolean;
}

export interface HomeBoardInput {
  /** The computers shown, in the user's order. */
  hosts: ReadonlyArray<HostSummary>;
  /** Several computers are paired and shown. */
  several: boolean;
  nodes: ReadonlyArray<HomeNode>;
  projectsByHost: Record<string, Project[]>;
  noProjectByHost: Record<string, NoProject>;
  bots: ReadonlyArray<BotView>;
  requests: ReadonlyArray<BotRequest>;
  botSessions: ReadonlyArray<SessionSummary>;
  botOrder: string;
  layout: HomeProjectLayout;
  sort: HomeProjectSort;
  showEmpty: boolean;
  flatOrder: ReadonlyArray<string>;
  only: HomeOnly;
  /** Leaves the pinned sessions in their projects, for a list to choose from. */
  pinnedInPlace?: boolean;
}

/** A node's end mark: what waits, runs or failed first, then its pull request, unread, or its time. */
export function homeNodeEnd(node: HomeNode): HomeRowEnd {
  if (node.needsYou) return { kind: 'waits' };
  const task = node.task;
  if (task !== undefined && task.status === 'running') {
    if (task.error) return { kind: 'failed' };
    // A task about to start stands at no step yet.
    return task.at === undefined ? { kind: 'none' } : { kind: 'time', step: `${task.at}/${task.steps.length}` };
  }
  if (node.group === 'running') {
    const plan = node.session?.plan;
    return {
      kind: 'runs',
      step: plan !== undefined && plan.total > 0 ? `${Math.min(plan.done + 1, plan.total)}/${plan.total}` : undefined,
    };
  }
  const session = node.session;
  if (session !== undefined) {
    const stopped = sessionStoppedKind(session);
    if (stopped !== undefined) return { kind: stopped };
    if (session.pr !== undefined) {
      return {
        kind: 'pull', pullNumber: session.pr.number, pullState: session.pr.state, unread: homeNodeUnseen(node),
      };
    }
  }
  if (homeNodeUnseen(node)) return { kind: 'unread' };
  return node.updatedAt > 0 ? { kind: 'time', at: node.updatedAt } : { kind: 'none' };
}

/** The sessions of a row the user has not seen. */
export function homeRowUnread(row: HomeRow): SessionSummary[] {
  const out: SessionSummary[] = [];
  for (let i = 0; i < row.nodes.length; i++) {
    const session = row.nodes[i].session;
    if (session !== undefined && session.unread) out.push(session);
  }
  return out;
}

/** The one state that matters most of a Bot's folded sessions, else when the last was active. */
export function homeRowEnd(row: HomeRow): HomeRowEnd {
  if (row.nodes.some((n: HomeNode): boolean => n.needsYou)) return { kind: 'waits' };
  // A failure the user has seen stays on its own row, unless nothing came after it.
  for (let i = 0; i < row.nodes.length; i++) {
    const session = row.nodes[i].session;
    if (session === undefined) continue;
    const seen = !session.unread && (session.attention === undefined || session.attention === 'none');
    if (i > 0 && seen) continue;
    if (row.nodes[i].group === 'running') continue;
    const stopped = sessionStoppedKind(session);
    if (stopped !== undefined) return { kind: stopped };
  }
  if (row.nodes.some((n: HomeNode): boolean => n.group === 'running')) return { kind: 'runs' };
  if (homeRowUnread(row).length > 0) return { kind: 'unread' };
  return row.updatedAt > 0 ? { kind: 'time', at: row.updatedAt } : { kind: 'none' };
}

/** The most pressing thing under a project while it is folded. */
export function homeProjectEnd(row: HomeProjectRowModel): HomeRowEnd {
  if (row.nodes.some((n: HomeNode): boolean => n.needsYou)) return { kind: 'waits' };
  if (row.nodes.some((n: HomeNode): boolean => n.group === 'running')) return { kind: 'runs' };
  if (row.hasUnread) return { kind: 'unread' };
  return row.nodes.length === 0 || row.updatedAt === 0 ? { kind: 'none' } : { kind: 'time', at: row.updatedAt };
}

/**
 * The sessions of a Bot's folded row that are done, which can be archived together: none that
 * runs, waits or left something running, and none whose Bot still holds the work open.
 */
export function finishedBotWork(row: HomeRow, requests: ReadonlyArray<BotRequest>): SessionSummary[] {
  const out: SessionSummary[] = [];
  for (let i = 0; i < row.nodes.length; i++) {
    const node = row.nodes[i];
    const session = node.session;
    if (session === undefined || node.pinnedAt !== undefined || node.needsYou || node.running) continue;
    if (session.parentId !== undefined && session.parentId.length > 0) continue;
    let under: SessionSummary[] = [session].concat(node.subagents);
    for (let j = 0; j < node.children.length; j++) {
      const child = node.children[j].session;
      if (child !== undefined) under.push(child);
      under = under.concat(node.children[j].subagents);
    }
    if (under.some((s: SessionSummary): boolean => s.backgroundWork === true)) continue;
    const prefix = `${session.hostId}/`;
    const rawId = session.id.startsWith(prefix) ? session.id.substring(prefix.length) : session.id;
    const request = requests.find((r: BotRequest): boolean => r.sessionId === rawId);
    if (request === undefined || isBotRequestTerminal(request.status)) out.push(session);
  }
  return out;
}

function firstLine(text: string): string {
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].replace(/^[\s#>*-]+/, '').replace(/[*_`]+/g, '').trim();
    if (line.length > 0) return line;
  }
  return '';
}

function said(request: BotRequest | undefined): string | undefined {
  if (request === undefined) return undefined;
  const summary = firstLine(request.summary ?? '');
  return summary.length > 0 ? summary : request.title;
}

export function homeBotLine(
  bot: BotView,
  requests: ReadonlyArray<BotRequest>,
  botSessions: ReadonlyArray<SessionSummary>,
): HomeBotLine {
  let latest: BotRequest | undefined = undefined;
  let waiting: BotRequest | undefined = undefined;
  let running: BotRequest | undefined = undefined;
  for (let i = 0; i < requests.length; i++) {
    const r = requests[i];
    if (r.hostId !== bot.hostId || r.botId !== bot.id || r.archivedAt !== undefined) continue;
    if (r.endedAt !== undefined && (latest === undefined || r.endedAt > (latest.endedAt ?? 0))) latest = r;
    if (waiting === undefined && r.status === 'waiting_user') waiting = r;
    if (running === undefined && r.status === 'running') running = r;
  }
  let workWaits = false;
  let chatTitle: string | undefined = undefined;
  for (let i = 0; i < botSessions.length; i++) {
    const s = botSessions[i];
    if (s.hostId !== bot.hostId && s.bot?.homeHostId !== bot.hostId) continue;
    if (s.origin === 'bot_work' && s.archivedAt === undefined && s.bot?.botId === bot.id &&
      (s.phase === 'needs_you' || s.pendingRequestCount > 0)) workWaits = true;
    if (bot.mainSessionId !== undefined && s.id === `${bot.hostId}/${bot.mainSessionId}` &&
      ownSessionTitle(s).length > 0) {
      chatTitle = ownSessionTitle(s);
    }
  }
  const at = bot.lastActivityAt ?? latest?.endedAt;
  if (bot.needsYouCount > 0 || bot.status === 'needs_you' || workWaits) {
    return { state: 'waits', text: waiting?.title ?? chatTitle ?? bot.description, at };
  }
  if (bot.paused) return { state: 'paused', text: bot.description, at };
  if (bot.activeCount > 0 || bot.status === 'running') {
    return { state: 'runs', text: running?.title ?? chatTitle ?? bot.description, at };
  }
  if (bot.unread === true) return { state: 'done', text: said(latest) ?? chatTitle ?? bot.description, at };
  return { state: 'quiet', text: said(latest) ?? bot.description, at };
}

function onlyHoldsNode(only: HomeOnly, node: HomeNode): boolean {
  switch (only) {
    case 'waiting': return node.needsYou;
    case 'running': return node.group === 'running';
    case 'unread': return homeNodeUnseen(node);
    default: return true;
  }
}

function onlyHoldsBot(only: HomeOnly, item: HomeBotItem): boolean {
  switch (only) {
    case 'waiting': return item.line.state === 'waits';
    case 'running': return item.line.state === 'runs';
    case 'unread': return item.bot.unread === true;
    default: return true;
  }
}

export function buildHomeBoard(input: HomeBoardInput): HomeBoard {
  const only = input.only;
  const snapshot = buildHomeProjectsSnapshot(
    input.hosts, input.projectsByHost, input.nodes, input.several, input.layout, input.sort,
    input.showEmpty && only === 'all', input.flatOrder, input.noProjectByHost,
  );
  const hostNames = new Map<string, HostSummary>();
  for (let i = 0; i < input.hosts.length; i++) hostNames.set(input.hosts[i].id, input.hosts[i]);

  const bots: HomeBotItem[] = [];
  const ordered = orderHomeBots(
    input.bots.filter((b: BotView): boolean => hostNames.has(b.hostId)), input.botOrder,
  );
  for (let i = 0; i < ordered.length; i++) {
    const bot = ordered[i];
    const item: HomeBotItem = {
      id: homeBotOrderId(bot.hostId, bot.id),
      hostId: bot.hostId,
      hostName: hostNames.get(bot.hostId)?.name ?? '',
      bot,
      line: homeBotLine(bot, input.requests, input.botSessions),
    };
    if (onlyHoldsBot(only, item)) bots.push(item);
  }

  // The pinned sessions stand in a part of their own, and No project comes last.
  const inPlace = input.pinnedInPlace === true;
  const rowsOf = (items: ReadonlyArray<HomeProjectRowModel>): HomeProjectRowModel[] => {
    const named: HomeProjectRowModel[] = [];
    const loose: HomeProjectRowModel[] = [];
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const nodes = item.nodes.filter(
        (n: HomeNode): boolean => (inPlace || n.pinnedAt === undefined) && onlyHoldsNode(only, n),
      );
      if (nodes.length === 0 && (item.project === undefined || only !== 'all')) continue;
      const host = hostNames.get(item.hostId);
      if (host === undefined) continue;
      (item.project === undefined ? loose : named).push(buildHomeProjectRow(host, item.project, nodes));
    }
    return named.concat(loose);
  };

  const pinned: HomeNode[] = [];
  for (let i = 0; i < snapshot.allFlatEditableItems.length; i++) {
    const nodes = snapshot.allFlatEditableItems[i].nodes;
    for (let j = 0; j < nodes.length; j++) {
      if (!inPlace && nodes[j].pinnedAt !== undefined && onlyHoldsNode(only, nodes[j])) pinned.push(nodes[j]);
    }
  }
  pinned.sort((a: HomeNode, b: HomeNode): number => {
    const x = a.pinnedAt ?? 0;
    const y = b.pinnedAt ?? 0;
    return x !== y ? x - y : a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
  });

  const parts = !(input.several && input.layout === 'computer');
  const makeGroup = (host: HostSummary, projects: HomeProjectRowModel[]): HomeBoardGroup => {
    const own = bots.filter((b: HomeBotItem): boolean => b.hostId === host.id);
    let waiting = own.filter((b: HomeBotItem): boolean => b.line.state === 'waits').length;
    let running = own.filter((b: HomeBotItem): boolean => b.line.state === 'runs').length;
    for (let i = 0; i < projects.length; i++) {
      for (let j = 0; j < projects[i].nodes.length; j++) {
        const node = projects[i].nodes[j];
        if (node.needsYou) waiting += Math.max(1, node.requests);
        else if (node.group === 'running') running += 1;
      }
    }
    return { host, bots: own, projects, waiting, running };
  };
  const projects = parts ? rowsOf(snapshot.flatItems) : [];
  const groups = parts
    ? input.hosts.map((h: HostSummary): HomeBoardGroup => makeGroup(h, []))
    : snapshot.groups.map((g): HomeBoardGroup => makeGroup(g.host, rowsOf(g.items)))
      .filter((g: HomeBoardGroup): boolean => only === 'all' || g.bots.length > 0 || g.projects.length > 0);

  return {
    pinned,
    groups,
    parts,
    bots,
    projects,
    empty: pinned.length === 0 && bots.length === 0 && projects.length === 0 &&
      groups.every((g: HomeBoardGroup): boolean => g.projects.length === 0),
  };
}
