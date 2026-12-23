// Where Home leads, and what is done to its rows. The page that holds Home gives the links; the
// menus and the swipes of the rows share the deeds.

import type { common } from '@kit.AbilityKit';
import type {
  BotSessionRef, HomeNode, HomeProjectRowModel, HomeRow, HostSummary, Project, RunningWork, SessionSort,
  SessionSortGroup, SessionSummary, TaskSummary,
} from '@kettu/kit';
import {
  finishedBotWork, homeNodeTitle, homeRowUnread, rawSessionIdOf, resumeCommandOf,
} from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';
import { fillIn } from '../../theme/HomeWords';
import {
  archiveSessionOnly, copyResumeCommandToClipboard, openPullRequestLink, primaryPullRequestOf, userSubSessionsOf,
} from '../HomeTreeRows';
import { PopEntry, popSections } from '../PopMenu';
import { rowDustCoordinator } from '../RowDustOverlay';
import type { HomeLook } from './HomeLook';
import type { HomeSheets } from './HomeSheets';

export class HomeLinks {
  openSession: (sessionId: string) => void = () => {};
  openTask: (hostId: string, taskId: string) => void = () => {};
  /** A project's page, or the page of the sessions without one. */
  openProject: (hostId: string, path: string | null) => void = () => {};
  newSession: (hostId: string, path: string | null) => void = () => {};
  openPanel: (hostId: string, path: string, panel: 'files' | 'changes') => void = () => {};
  openWorktrees: (hostId: string, path: string, name: string) => void = () => {};
  newSubSession: (sessionId: string) => void = () => {};
  openArchived: (hostId: string | null, path: string | null) => void = () => {};
  openHost: (hostId: string) => void = () => {};
  addComputer: () => void = () => {};
  scan: () => void = () => {};
  /** A Bot's main chat. */
  openBot: (hostId: string, botId: string) => void = () => {};
  openBotChat: (hostId: string, botId: string, chatId: string) => void = () => {};
  newBotChat: (hostId: string, botId: string) => void = () => {};
  openBotTasks: (hostId: string, botId: string) => void = () => {};
  openBotAbout: (hostId: string, botId: string) => void = () => {};
  newBot: (hostId: string) => void = () => {};
}

interface ProjectPinParams {
  path: string;
  pinned: boolean;
}

interface ProjectPathParams {
  path: string;
}

export class HomeDeeds {
  private readonly store: AppStore;
  private readonly ui: UIContext;
  look: HomeLook;
  readonly links: HomeLinks;
  private readonly sheets: HomeSheets;

  constructor(store: AppStore, ui: UIContext, look: HomeLook, links: HomeLinks, sheets: HomeSheets) {
    this.store = store;
    this.ui = ui;
    this.look = look;
    this.links = links;
    this.sheets = sheets;
  }

  /** Asks before something that cannot be taken back. */
  confirm(title: string, message: string, yes: string, act: () => void): void {
    this.ui.showAlertDialog({
      title,
      message,
      autoCancel: true,
      primaryButton: { value: this.look.words.cancel, action: (): void => {} },
      secondaryButton: { value: yes, fontColor: this.look.palette.danger, action: act },
    });
  }

  private hostName(hostId: string): string {
    return this.store.hostById(hostId)?.name ?? '';
  }

  // Sessions and tasks

  archive(summary: SessionSummary): void {
    const kids = userSubSessionsOf(this.store, summary.id);
    if (kids.some((k: SessionSummary): boolean => k.phase === 'running' || k.phase === 'needs_you')) {
      this.sheets.archiving = { hostId: summary.hostId, summary, kids };
      return;
    }
    void this.store.archiveSession(summary.id);
    this.saidArchived(summary);
  }

  archiveAlone(summary: SessionSummary): void {
    void archiveSessionOnly(this.store, summary.id);
    this.saidArchived(summary);
  }

  private saidArchived(summary: SessionSummary): void {
    const words = this.look.words;
    this.store.showToast(
      fillIn(words.archivedToast, summary.untitled !== true && summary.title.length > 0 ? summary.title : words.newSession), words.undo,
      (): void => { void this.store.unarchiveSession(summary.id); });
  }

  /** Archives several sessions at once, with one Undo for all. */
  archiveMany(summaries: SessionSummary[]): void {
    for (let i = 0; i < summaries.length; i++) void this.store.archiveSession(summaries[i].id);
    const words = this.look.words;
    this.store.showToast(fillIn(words.archivedSessionsToast, summaries.length), words.undo, (): void => {
      for (let i = 0; i < summaries.length; i++) void this.store.unarchiveSession(summaries[i].id);
    });
  }

  deleteNode(node: HomeNode, componentId: string): void {
    const words = this.look.words;
    const ground = this.look.palette.app;
    const task = node.task;
    const session = node.session;
    const failed = (): void => { this.store.showToast(words.tryAgain, '', undefined, 'alert'); };
    if (task !== undefined) {
      this.confirm(fillIn(words.deleteTaskTitle, task.title), words.deleteTaskNote, words.delete, (): void => {
        rowDustCoordinator.dissolveTask(this.ui, this.store, node.hostId, task.id, componentId, ground, failed);
      });
    } else if (session !== undefined) {
      const title = homeNodeTitle(node);
      this.confirm(words.deleteSessionTitle,
        fillIn(words.deleteSessionNote, title.length > 0 ? title : words.newSession, this.hostName(node.hostId)),
        words.delete, (): void => {
          rowDustCoordinator.dissolveSession(this.ui, this.store, session.id, componentId, ground, failed);
        });
    }
  }

  /** A task that has not ended is stopped on its own page before it can go. */
  canPutAway(node: HomeNode): boolean {
    return node.task === undefined || node.task.status !== 'running';
  }

  setPinned(node: HomeNode, pinned: boolean): void {
    if (node.task !== undefined) void this.store.updateTask(node.hostId, node.task.id, { pinned });
    else if (node.session !== undefined) void this.store.pinSession(node.session.id, pinned);
  }

  setUnread(node: HomeNode, unread: boolean): void {
    if (node.task !== undefined) void this.store.updateTask(node.hostId, node.task.id, { unread });
    else if (node.session !== undefined) void this.store.markSessionUnread(node.session.id, unread);
  }

  archiveNode(node: HomeNode): void {
    if (node.task !== undefined) void this.store.updateTask(node.hostId, node.task.id, { archived: true });
    else if (node.session !== undefined) this.archive(node.session);
  }

  // Projects

  readProject(item: HomeProjectRowModel): void {
    item.unreadSessions.forEach((s: SessionSummary): void => { void this.store.markSessionUnread(s.id, false); });
    item.unreadTasks.forEach((t: TaskSummary): void => {
      void this.store.updateTask(t.hostId, t.id, { unread: false });
    });
  }

  private pinProject(hostId: string, project: Project): void {
    const params: ProjectPinParams = { path: project.path, pinned: project.pinnedAt === undefined };
    void this.changeProjects(hostId, 'projects.pin', params);
  }

  private async changeProjects(hostId: string, method: string, params: Object): Promise<void> {
    try {
      await this.store.requestHost(hostId, method, params);
      await this.store.refreshHostProjects(hostId);
    } catch {
      this.store.showToast(this.look.words.tryAgain, '', undefined, 'alert');
    }
  }

  private askArchiveProject(hostId: string, project: Project): void {
    const words = this.look.words;
    this.confirm(fillIn(words.archiveProjectTitle, project.name),
      fillIn(words.archiveProjectNote, this.hostName(hostId)), words.archive, (): void => {
        const params: ProjectPathParams = { path: project.path };
        void this.changeProjects(hostId, 'projects.archive', params);
      });
  }

  /** Says what removing a project costs before it goes. */
  async askRemoveProject(hostId: string, project: Project): Promise<void> {
    const words = this.look.words;
    const sessions = this.store.sessions.concat(this.store.archivedSessions).filter((s: SessionSummary): boolean =>
      s.hostId === hostId && s.projectPath === project.path && s.scratch !== true && s.parentId === undefined);
    const live = sessions.filter((s: SessionSummary): boolean => s.phase === 'running' || s.phase === 'needs_you');
    let stopping = live.length;
    if (live.length > 0) {
      const work: RunningWork[] = await this.store.fetchRunningWork(
        hostId, live.map((s: SessionSummary): string => s.id));
      stopping = Math.max(stopping, work.length);
    }
    const parts: string[] = [];
    if (sessions.length > 0) parts.push(fillIn(words.removeProjectSessions, sessions.length));
    if (stopping > 0) parts.push(fillIn(words.removeProjectRunning, stopping));
    const stays = fillIn(words.removeProjectNote, this.hostName(hostId));
    const gap = this.look.lang === 'zh-CN' ? '' : ' ';
    this.confirm(fillIn(words.removeProjectTitle, project.name),
      parts.length > 0 ? `${parts.join(gap)}\n\n${stays}` : stays, words.remove, (): void => {
        void this.store.removeProject(hostId, project.path);
      });
  }

  // A Bot's work sessions in a project

  readRow(row: HomeRow): void {
    homeRowUnread(row).forEach((s: SessionSummary): void => { void this.store.markSessionUnread(s.id, false); });
  }

  /** Takes work sessions out of their project, so they show with the Bot alone; Undo puts them back. */
  private async keepWithBot(ids: string[]): Promise<void> {
    const words = this.look.words;
    const moved = await this.store.setBotWorkVisibility(ids, 'bot_private');
    if (moved.length < ids.length) this.store.showToast(words.moveFailed, '', undefined, 'alert');
    if (moved.length === 0) return;
    this.store.showToast(fillIn(words.movedToast, moved.length), words.undo, (): void => {
      void this.store.setBotWorkVisibility(moved, 'project');
    }, 'lock');
  }

  // Menus

  botMenu(hostId: string, botId: string, lead: () => void): PopEntry[] {
    const words = this.look.words;
    const bot = this.store.botById(hostId, botId);
    if (bot === undefined) return [];
    const live = this.store.isHostConnected(hostId);
    const change: PopEntry[] = [PopEntry.row(words.moveToTop, 'pin', lead)];
    if (bot.unread === true) {
      change.push(PopEntry.row(words.markRead, 'check-double', (): void => this.store.markBotSeen(hostId, botId)));
    }
    change.push(PopEntry.row(bot.paused ? words.resume : words.pause, bot.paused ? 'play' : 'pause', (): void => {
      void this.store.setBotPaused(hostId, botId, !bot.paused).catch((): void => {});
    }).enabled(live));
    return popSections([
      [
        PopEntry.row(words.newChat, 'new-session', (): void => this.links.newBotChat(hostId, botId)).enabled(live),
        PopEntry.row(words.tasks, 'plan', (): void => this.links.openBotTasks(hostId, botId)),
        PopEntry.row(fillIn(words.about, bot.name), 'info', (): void => this.links.openBotAbout(hostId, botId)),
      ],
      change,
    ]);
  }

  hostMenu(host: HostSummary, only: () => void): PopEntry[] {
    const words = this.look.words;
    return [
      PopEntry.row(fillIn(words.showOnly, host.name), 'filter', only),
      PopEntry.row(fillIn(words.open, host.name), 'laptop', (): void => this.links.openHost(host.id)),
    ];
  }

  /** What a computer's plus offers. */
  addMenu(host: HostSummary): PopEntry[] {
    const words = this.look.words;
    return [
      PopEntry.head(fillIn(words.onComputer, host.name)),
      PopEntry.row(words.newBot, 'bot', (): void => this.links.newBot(host.id)),
      PopEntry.row(words.openProjectMore, 'folder-add', (): void => { this.sheets.folderHostId = host.id; }),
    ];
  }

  private setSessionSort(item: HomeProjectRowModel, sort: SessionSort): void {
    const group: SessionSortGroup = item.project !== undefined
      ? { kind: 'project', projectPath: item.project.path } : { kind: 'no_project' };
    void this.store.setProjectSessionSort(item.hostId, sort, group);
  }

  private archivedCount(item: HomeProjectRowModel): number {
    const path = item.project?.path;
    return this.store.archivedSessions.filter((s: SessionSummary): boolean => {
      if (s.hostId !== item.hostId) return false;
      const loose = s.scratch === true || s.projectPath.length === 0;
      return path === undefined ? loose : !loose && s.projectPath === path;
    }).length;
  }

  projectMenu(item: HomeProjectRowModel): PopEntry[] {
    const words = this.look.words;
    const hostId = item.hostId;
    const project = item.project;
    const path = project?.path ?? null;
    const live = this.store.isHostConnected(hostId);
    const sort: SessionSort = (project !== undefined ? project.sessionSort
      : this.store.noProjectByHost[hostId]?.sessionSort) ?? 'activity';
    const sorts: PopEntry[] = [
      PopEntry.row(words.sortRecent, '', (): void => this.setSessionSort(item, 'activity'))
        .checked(sort === 'activity'),
      PopEntry.row(words.sortCreated, '', (): void => this.setSessionSort(item, 'created'))
        .checked(sort === 'created'),
      PopEntry.row(words.sortName, '', (): void => this.setSessionSort(item, 'name')).checked(sort === 'name'),
      PopEntry.row(words.sortCustom, '', (): void => this.setSessionSort(item, 'custom')).checked(sort === 'custom'),
    ];
    const sortName = sort === 'created' ? words.sortCreated : sort === 'name' ? words.sortName
      : sort === 'custom' ? words.sortCustom : sort === 'pin' ? words.sortPin : words.sortRecent;
    const archived = this.archivedCount(item);
    const showArchived = PopEntry.row(
      archived > 0 ? fillIn(words.showArchivedCount, archived) : words.showArchived, 'archive-box',
      (): void => this.links.openArchived(hostId, path));
    const start: PopEntry[] = [
      PopEntry.row(words.openProject, 'folder-open', (): void => this.links.openProject(hostId, path)),
      PopEntry.row(words.newSession, 'new-session', (): void => this.links.newSession(hostId, path))
        .enabled(live && project?.missing !== true),
      PopEntry.row(words.markAllRead, 'check-double', (): void => this.readProject(item)).enabled(item.hasUnread),
    ];
    const sorting = PopEntry.further(words.sortBy, 'sort', sortName, sorts).enabled(live);
    if (project === undefined || path === null) return popSections([start, [sorting, showArchived]]);
    const set: PopEntry[] = [
      PopEntry.row(project.pinnedAt === undefined ? words.pinProject : words.unpinProject,
        project.pinnedAt === undefined ? 'pin' : 'unpin', (): void => this.pinProject(hostId, project)).enabled(live),
      sorting,
      PopEntry.row(words.editProject, 'edit', (): void => { this.sheets.editing = { hostId, project }; }).enabled(live),
    ];
    if (this.store.projectIsRepo(hostId, path)) {
      set.push(PopEntry.row(words.worktreeSettings, 'git-fork',
        (): void => this.links.openWorktrees(hostId, path, project.name))
        .enabled(live && !project.missing));
    }
    set.push(showArchived);
    // A project without a session has no files or changes to show.
    return popSections([
      start,
      set,
      item.panelSession !== undefined ? [
        PopEntry.row(words.files, 'folder', (): void => this.links.openPanel(hostId, path, 'files')),
        PopEntry.row(words.changes, 'git-compare', (): void => this.links.openPanel(hostId, path, 'changes')),
      ] : [],
      [
        PopEntry.row(words.archiveProject, 'archive-box', (): void => this.askArchiveProject(hostId, project))
          .enabled(live),
        PopEntry.row(words.removeProject, 'trash', (): void => { void this.askRemoveProject(hostId, project); })
          .dangerous().enabled(live),
      ],
    ]);
  }

  nodeMenu(node: HomeNode, componentId: string): PopEntry[] {
    const words = this.look.words;
    const pinned = node.pinnedAt !== undefined;
    const pin = PopEntry.row(pinned ? words.unpin : words.pin, pinned ? 'unpin' : 'pin',
      (): void => this.setPinned(node, !pinned));
    const unread = node.task !== undefined ? node.task.unread : node.session?.unread === true;
    const read = PopEntry.row(unread ? words.markRead : words.markUnread, unread ? 'circle' : 'inbox',
      (): void => this.setUnread(node, !unread));
    const erase = PopEntry.row(words.deleteMore, 'trash', (): void => this.deleteNode(node, componentId)).dangerous();
    const summary = node.session;
    if (summary === undefined) {
      return popSections([[pin, read], this.canPutAway(node)
        ? [PopEntry.row(words.archive, 'archive-box', (): void => this.archiveNode(node)), erase] : []]);
    }
    const botWork = summary.origin === 'bot_work';
    const top = summary.parentId === undefined || summary.parentId.length === 0;
    const owner: PopEntry[] = [];
    if (botWork && summary.bot !== undefined) this.addBotChat(owner, summary.bot, node.hostId);
    const stop: PopEntry[] = summary.phase === 'running' || summary.phase === 'needs_you'
      ? [PopEntry.row(words.stop, 'stop', (): void => { void this.store.sessionAction(summary.id, 'cancel'); })] : [];
    const set: PopEntry[] = [];
    if (top && !botWork) set.push(pin);
    set.push(read);
    if (!botWork) set.push(PopEntry.row(words.rename, 'edit', (): void => { this.sheets.renaming = summary; }));
    if (this.store.canMuteHost(node.hostId)) {
      const muted = this.store.isSessionMuted(summary.id);
      set.push(PopEntry.row(muted ? words.unmute : words.mute, muted ? 'bell' : 'bell-off', (): void => {
        void this.store.setSessionMuted(summary.id, !muted);
      }));
    }
    const more: PopEntry[] = [];
    if (this.store.canForkSession(node.hostId, summary.agentId)) {
      more.push(PopEntry.row(words.fork, 'git-fork', (): void => { void this.fork(summary); }));
    }
    if (!botWork) {
      more.push(PopEntry.row(words.newSubSession, 'subsession',
        (): void => this.links.newSubSession(summary.id)));
    }
    const out: PopEntry[] = [];
    const pull = primaryPullRequestOf(summary);
    if (pull !== undefined) {
      out.push(PopEntry.row(fillIn(words.pullRequest, pull.number), 'pr', (): void => {
        openPullRequestLink(this.ui.getHostContext() as common.UIAbilityContext, pull.url);
      }));
    }
    if (resumeCommandOf(summary) !== null) {
      out.push(PopEntry.row(words.copyResume, 'terminal',
        (): void => copyResumeCommandToClipboard(summary, this.store, this.look.lang)));
    }
    const away: PopEntry[] = [];
    if (top) {
      const kids = node.children.length > 0;
      away.push(PopEntry.row(kids ? words.archiveAll : words.archive, 'archive-box', (): void => this.archive(summary)));
      if (kids) away.push(PopEntry.row(words.archiveOnlyThis, 'doc', (): void => this.archiveAlone(summary)));
    }
    away.push(erase);
    return popSections([owner, stop, set, more, out, away]);
  }

  private addBotChat(to: PopEntry[], ref: BotSessionRef, hostId: string): void {
    const bot = this.store.botOfSession(ref, hostId);
    if (bot === undefined) return;
    to.push(PopEntry.row(this.look.words.openBotChat, 'bot', (): void => this.links.openBot(bot.hostId, bot.id)));
  }

  private async fork(summary: SessionSummary): Promise<void> {
    const id = await this.store.forkSession(summary.id);
    if (id !== null) this.links.openSession(id);
  }

  /** The long press of a Bot's folded row: the Bot, then what is done to all its sessions here. */
  workMenu(row: HomeRow): PopEntry[] {
    const words = this.look.words;
    const first = row.nodes[0];
    const live = this.store.isHostConnected(first.hostId);
    const owner: PopEntry[] = [];
    if (first.session?.bot !== undefined) this.addBotChat(owner, first.session.bot, first.hostId);
    const all: PopEntry[] = [
      PopEntry.row(words.markAllRead, 'check-double', (): void => this.readRow(row))
        .enabled(homeRowUnread(row).length > 0),
    ];
    const finished = finishedBotWork(row, this.store.botRequests);
    if (finished.length > 0) {
      all.push(PopEntry.row(fillIn(words.archiveFinished, finished.length), 'archive-box',
        (): void => this.archiveMany(finished)).enabled(live));
    }
    // A computer that does not say where a session shows cannot move it either.
    const shown: string[] = [];
    for (let i = 0; i < row.nodes.length; i++) {
      const session = row.nodes[i].session;
      if (session?.bot?.visibility === 'project') shown.push(session.id);
    }
    const back: PopEntry[] = shown.length === 0 ? [] : [
      PopEntry.row(words.moveBackPrivate, 'lock', (): void => { void this.keepWithBot(shown); }).enabled(live),
    ];
    return popSections([owner, all, back]);
  }
}

/** The component a session's or a task's row is known by, for the way it goes when deleted. */
export function homeNodeComponentId(node: HomeNode): string {
  return `home-node-${node.hostId}-${node.task !== undefined ? node.task.id : rawSessionIdOf(node.session?.id ?? '')}`;
}
