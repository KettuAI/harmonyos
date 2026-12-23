// Home's list as data, made from the store once for each change of what it reads. The board holds
// what every computer has; the lines are what the list draws of it, one for each row.

import {
  buildBotWorkNodes, buildHomeBoard, buildHomeGroups, homeHostFoldKey, homeNodeEnd, homeProjectEnd, homeProjectFoldKey,
  homeRowEnd, homeTreeProjectMeta, isBotIdleEligible, limitHomeTreeRows, orderProjectRows, resolveHomeTreeOpenStates,
} from '@kettu/kit';
import type {
  BotChannelView, BotChat, BotView, HomeBoard, HomeBoardGroup, HomeBotItem, HomeNode, HomeProjectRowModel, HomeRow,
  HomeRowEnd, HostSummary, Routine, SessionSummary, TaskSummary,
} from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';

export function homeHosts(store: AppStore): HostSummary[] {
  const picked = store.selectedHostId === null ? undefined : store.hostById(store.selectedHostId);
  return picked === undefined ? store.hosts : [picked];
}

/** Every session and task of the computers shown, with the Bots' work that shows in projects. */
function homeNodes(store: AppStore): HomeNode[] {
  const heldSessions = new Set<string>(store.dustHiddenSessionIds);
  const heldTasks = new Set<string>(store.dustHiddenTaskIds);
  const shown = (s: SessionSummary): boolean => !heldSessions.has(s.id);
  const subs = store.subSessions.filter(shown);
  const groups = buildHomeGroups(store.sessions.filter(shown).concat(subs),
    store.tasks.filter((t: TaskSummary): boolean => !heldTasks.has(`${t.hostId}/task/${t.id}`)), store.taskSessions,
    null);
  return groups.needsYou.concat(groups.running).concat(groups.recent)
    .concat(buildBotWorkNodes(store.botSessions.filter(shown), subs, store.shownProjectBotIds()));
}

export class HomeData {
  private read: Object[] = [];
  private readText: string = '';
  private kept: HomeBoard | null = null;
  private foldsRead: Record<string, boolean> | null = null;
  private foldsBoard: HomeBoard | null = null;
  private openKept: Record<string, boolean> = {};

  board(store: AppStore): HomeBoard {
    const now: Object[] = [
      store.hosts, store.hostProjectsByHost, store.noProjectByHost, store.sessions, store.subSessions, store.tasks,
      store.taskSessions, store.botSessions, store.bots, store.botRequests, store.dustHiddenSessionIds,
      store.dustHiddenTaskIds, store.homeFlatProjectOrder,
    ];
    const text = [store.selectedHostId ?? '', store.homeBotOrder, store.homeProjectLayout, store.homeProjectSort,
      store.homeShowEmptyProjects, store.homeOnly].join('\n');
    const kept = this.kept;
    if (kept !== null && this.readText === text &&
      now.every((value: Object, index: number): boolean => value === this.read[index])) return kept;
    const hosts = homeHosts(store);
    const made = buildHomeBoard({
      hosts,
      several: hosts.length > 1,
      nodes: homeNodes(store),
      projectsByHost: store.hostProjectsByHost,
      noProjectByHost: store.noProjectByHost,
      bots: store.bots,
      requests: store.botRequests,
      botSessions: store.botSessions,
      botOrder: store.homeBotOrder,
      layout: store.homeProjectLayout,
      sort: store.homeProjectSort,
      showEmpty: store.homeShowEmptyProjects,
      flatOrder: store.homeFlatProjectOrder,
      only: store.homeOnly,
    });
    this.read = now;
    this.readText = text;
    this.kept = made;
    return made;
  }

  /** Which projects are unfolded, by their fold keys. */
  open(store: AppStore): Record<string, boolean> {
    const board = this.board(store);
    if (this.foldsBoard !== board || this.foldsRead !== store.homeFolds) {
      this.foldsBoard = board;
      this.foldsRead = store.homeFolds;
      this.openKept = resolveHomeTreeOpenStates(allProjects(board).map(homeTreeProjectMeta), store.homeFolds);
    }
    return this.openKept;
  }
}

export function allProjects(board: HomeBoard): HomeProjectRowModel[] {
  if (board.parts) return board.projects;
  let out: HomeProjectRowModel[] = [];
  for (let i = 0; i < board.groups.length; i++) out = out.concat(board.groups[i].projects);
  return out;
}

export function projectFold(item: HomeProjectRowModel): string {
  return homeProjectFoldKey(item.hostId, item.project?.path ?? null);
}

/** Where Home keeps whether a Bot's chats are open under it. */
export function chatsFold(bot: BotView): string {
  return `bot:${bot.hostId}/${bot.id}`;
}

/** A Bot's chats that are not put away, the main one first. */
export function openChats(bot: BotView): BotChat[] {
  const open = (bot.chats ?? []).filter((c: BotChat): boolean => !c.archived);
  const main = bot.defaultChatId ?? open.find((c: BotChat): boolean => c.kind === 'main')?.id;
  return open.filter((c: BotChat): boolean => c.id === main).concat(
    open.filter((c: BotChat): boolean => c.id !== main));
}

/** Every project's and computer's fold with something under it. */
export function foldKeys(store: AppStore, board: HomeBoard): string[] {
  const keys = allProjects(board).filter((p: HomeProjectRowModel): boolean => p.nodes.length > 0).map(projectFold);
  if (board.parts) return keys;
  return keys.concat(board.groups.map((g: HomeBoardGroup): string => homeHostFoldKey(g.host.id)));
}

/** The Bots nothing has asked for in 30 days, which can be cleaned up. */
export function idleBots(store: AppStore): BotView[] {
  const shown = new Set<string>(homeHosts(store).map((h: HostSummary): string => h.id));
  const now = Date.now();
  return store.bots.filter((b: BotView): boolean => shown.has(b.hostId) && store.isHostConnected(b.hostId) &&
    isBotIdleEligible(b, now,
      store.routines.some((r: Routine): boolean => r.hostId === b.hostId && r.botId === b.id && r.enabled),
      store.botChannels.some((c: BotChannelView): boolean =>
        c.hostId === b.hostId && c.config.defaultBotId === b.id)));
}

export type HomeLineKind = 'bot' | 'chat' | 'project' | 'node' | 'work' | 'more' | 'firstBot' | 'firstProject';

/** One row of the list. */
export class HomeLine {
  kind: HomeLineKind;
  /** The same for as long as the row is, whatever it says. */
  id: string;
  hostId: string;
  end: HomeRowEnd = { kind: 'none' };
  /** Where it keeps whether it is open. */
  fold: string = '';
  bot: HomeBotItem | undefined = undefined;
  chat: BotChat | undefined = undefined;
  main: boolean = false;
  /** The chat's session. */
  session: SessionSummary | undefined = undefined;
  project: HomeProjectRowModel | undefined = undefined;
  node: HomeNode | undefined = undefined;
  row: HomeRow | undefined = undefined;
  underBot: boolean = false;
  top: boolean = false;
  count: number = 0;

  constructor(kind: HomeLineKind, id: string, hostId: string) {
    this.kind = kind;
    this.id = id;
    this.hostId = hostId;
  }
}

function chatEnd(chat: BotChat, summary: SessionSummary | undefined): HomeRowEnd {
  if (summary !== undefined) {
    if (summary.phase === 'needs_you' || summary.pendingRequestCount > 0) return { kind: 'waits' };
    if (summary.phase === 'running') return { kind: 'runs' };
    if (summary.unread) return { kind: 'unread' };
  }
  const at = summary?.updatedAt ?? chat.updatedAt;
  return at > 0 ? { kind: 'time', at } : { kind: 'none' };
}

function botEnd(item: HomeBotItem): HomeRowEnd {
  switch (item.line.state) {
    case 'waits': return { kind: 'waits' };
    case 'runs': return { kind: 'runs' };
    case 'done': return { kind: 'unread' };
    default: return item.line.at !== undefined && item.line.at > 0 ? { kind: 'time', at: item.line.at } : { kind: 'none' };
  }
}

export function botLines(store: AppStore, items: HomeBotItem[]): HomeLine[] {
  const out: HomeLine[] = [];
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const chats = openChats(item.bot);
    const line = new HomeLine('bot', `bot:${item.id}`, item.hostId);
    line.bot = item;
    line.end = botEnd(item);
    line.fold = chatsFold(item.bot);
    line.count = chats.length;
    out.push(line);
    if (chats.length < 2 || store.homeFolds[line.fold] !== true) continue;
    for (let j = 0; j < chats.length; j++) {
      const chat = chats[j];
      const row = new HomeLine('chat', `chat:${item.id}/${chat.id}`, item.hostId);
      row.bot = item;
      row.chat = chat;
      row.main = j === 0;
      if (chat.sessionId !== undefined) {
        const id = `${item.hostId}/${chat.sessionId}`;
        row.session = store.botSessions.find((s: SessionSummary): boolean => s.id === id);
      }
      row.end = chatEnd(chat, row.session);
      out.push(row);
    }
  }
  return out;
}

export function nodeLine(node: HomeNode, under: string): HomeLine {
  const line = new HomeLine('node', `${under}/${node.id}`, node.hostId);
  line.node = node;
  line.end = homeNodeEnd(node);
  return line;
}

export function projectLines(
  store: AppStore, items: HomeProjectRowModel[], open: Record<string, boolean>,
): HomeLine[] {
  const out: HomeLine[] = [];
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const line = new HomeLine('project', `project:${item.id}`, item.hostId);
    line.project = item;
    line.fold = projectFold(item);
    line.end = homeProjectEnd(item);
    out.push(line);
    if (open[line.fold] !== true) continue;
    const rows = orderProjectRows(item, store.noProjectByHost[item.hostId]);
    // The first five, and any other that waits for the user or runs.
    const shown = limitHomeTreeRows(rows, (row: HomeRow): boolean =>
      row.nodes.some((n: HomeNode): boolean => n.needsYou || n.group === 'running'));
    let drawn = 0;
    for (let j = 0; j < shown.length; j++) {
      const row = shown[j];
      drawn += row.nodes.length;
      if (row.botId === undefined) {
        out.push(nodeLine(row.nodes[0], item.id));
        continue;
      }
      const work = new HomeLine('work', `work:${row.foldKey}`, item.hostId);
      work.row = row;
      work.fold = row.foldKey;
      work.end = homeRowEnd(row);
      out.push(work);
      if (store.homeFolds[row.foldKey] !== true) continue;
      for (let k = 0; k < row.nodes.length; k++) {
        const node = nodeLine(row.nodes[k], row.foldKey);
        node.underBot = true;
        out.push(node);
      }
    }
    if (item.nodes.length > drawn) {
      const more = new HomeLine('more', `more:${item.id}`, item.hostId);
      more.project = item;
      more.count = item.nodes.length;
      out.push(more);
    }
  }
  return out;
}
