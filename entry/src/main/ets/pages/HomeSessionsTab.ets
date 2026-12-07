// 首页（Sessions Tab 根页），1:1 同步自 iOS HomeView.swift、HomeHostGroups.swift、
// HomeProjects.swift 与 HomeBotsSection.swift：
// 问候与状态行、单机离线重试条、顶部跨机 Bots 横排（B3）、按电脑分组（H1）与平铺列表、
// 展示配置菜单（M1）以及双模式原生拖拽排序（Projects | Computers 分段与跨机平铺拖拽）。

import {
  HOME_TREE_ROWS_SHOWN,
  buildHomeGroups,
  buildHomeProjectsForHost,
  buildHomeProjectsSnapshot,
  homeHostFoldKey,
  homeNodeTitle,
  homeNodeUnseen,
  homeProjectFoldKey,
  homeTreeProjectMeta,
  limitHomeTreeRows,
  orderProjectTreeNodes,
  resolveHomeShowBots,
  resolveHomeTreeOpenStates,
  shouldShowHomeBotsSection,
} from '@kettu/kit';
import type {
  HomeHostProjectGroup,
  HomeNode,
  HomeProjectLayout,
  HomeProjectRowModel,
  HomeProjectSort,
  HomeProjectStyle,
  HomeProjectsSnapshot,
  HomeTreeProjectMeta,
  HostSummary,
  Project,
  ProjectIcon,
  RunningWork,
  SessionSort,
  SessionSummary,
  TaskSummary,
} from '@kettu/kit';
import { accountSession } from '../state/AccountState';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { projectStrings } from '../theme/ProjectStrings';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { KettuSegmented } from '../components/ComposerParts';
import { HomeBotsSection } from '../components/HomeBotsSection';
import {
  HomeHostEmptyProjectsNote,
  HomeHostNoProjectsHint,
  HomeHostSectionHeader,
  HomeOrderComputerRow,
  HomeOrderHeading,
  HomeProjectFlatEditRow,
  HomeProjectsSectionBar,
} from '../components/HomeHostGroups';
import type { HomeOrderTab } from '../components/HomeHostGroups';
import { HomeProjectEditRow, HomeProjectRow } from '../components/HomeProjects';
import {
  HomeTreeProjectFooterRow,
  HomeTreeProjectRow,
  HomeTreeSessionRow,
} from '../components/HomeProjectTree';
import { homeNodeKey } from '../components/HomeTreeRows';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';
import { ProjectIconPickerSheet } from '../components/ProjectIconPickerSheet';
import { rowDustCoordinator } from '../components/RowDustOverlay';
import { TurnDots } from '../components/TurnDots';

function fmt(template: string, n: number): string {
  return template.replace('%d', `${n}`);
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

/** 格式化相对时间：刚刚、分钟、今日 HH:mm、本周天数，其余为 M/d。 */
export function formatRelativeClock(epochMs: number, strings: KettuStrings): string {
  if (epochMs <= 0) return '';
  const diffSec = Math.max(0, Math.floor((Date.now() - epochMs) / 1000));
  if (diffSec < 60) return strings.homeNow;
  if (diffSec < 3600) return fmt(strings.homeMinutes, Math.floor(diffSec / 60));
  const d = new Date(epochMs);
  if (diffSec < 86400) return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
  if (diffSec < 7 * 86400) return fmt(strings.homeDays, Math.floor(diffSec / 86400));
  return `${d.getMonth() + 1}/${d.getDate()}`;
}

export function greetingForNow(strings: KettuStrings): string {
  const hour = new Date().getHours();
  if (hour >= 5 && hour <= 11) return strings.greetMorning;
  if (hour >= 12 && hour <= 17) return strings.greetAfternoon;
  if (hour >= 18 && hour <= 22) return strings.greetEvening;
  return strings.greetLate;
}

interface HostEditGroup {
  host: HostSummary;
  noProject?: HomeProjectRowModel;
  movableItems: HomeProjectRowModel[];
  online: boolean;
  movable: boolean;
}

interface IconEditTarget {
  hostId: string;
  projectPath: string;
  projectName: string;
  icon?: ProjectIcon;
  isRepo: boolean;
}

interface RemoveProjectTarget {
  hostId: string;
  projectPath: string;
  projectName: string;
  sessionCount: number;
  runningCount: number;
}

/**
 * 首页快照与展开态单帧引用缓存（参考 AppStore.SubIndexCache），
 * 避免同一轮 build 内重复执行 buildHomeGroups / buildHomeProjectsSnapshot。
 */
class HomeSnapshotCache {
  private hostsRef: HostSummary[] | null = null;
  private projectsRef: Record<string, Project[]> | null = null;
  private sessionsRef: SessionSummary[] | null = null;
  private subSessionsRef: SessionSummary[] | null = null;
  private tasksRef: TaskSummary[] | null = null;
  private taskSessionsRef: SessionSummary[] | null = null;
  private dustSessionsRef: string[] | null = null;
  private dustTasksRef: string[] | null = null;
  private selectedHostId: string | null = null;
  private layout: HomeProjectLayout = 'computer';
  private sort: HomeProjectSort = 'custom';
  private showEmpty: boolean = true;
  private flatOrderRef: string[] | null = null;
  private cachedSnapshot: HomeProjectsSnapshot | null = null;

  private foldsRef: Record<string, boolean> | null = null;
  private openMapSnapRef: HomeProjectsSnapshot | null = null;
  private cachedOpenMap: Record<string, boolean> | null = null;

  getSnapshot(store: AppStore, buildFn: () => HomeProjectsSnapshot): HomeProjectsSnapshot {
    if (
      this.cachedSnapshot !== null &&
      this.hostsRef === store.hosts &&
      this.projectsRef === store.hostProjectsByHost &&
      this.sessionsRef === store.sessions &&
      this.subSessionsRef === store.subSessions &&
      this.tasksRef === store.tasks &&
      this.taskSessionsRef === store.taskSessions &&
      this.dustSessionsRef === store.dustHiddenSessionIds &&
      this.dustTasksRef === store.dustHiddenTaskIds &&
      this.selectedHostId === store.selectedHostId &&
      this.layout === store.homeProjectLayout &&
      this.sort === store.homeProjectSort &&
      this.showEmpty === store.homeShowEmptyProjects &&
      this.flatOrderRef === store.homeFlatProjectOrder
    ) {
      return this.cachedSnapshot;
    }
    const snap = buildFn();
    this.hostsRef = store.hosts;
    this.projectsRef = store.hostProjectsByHost;
    this.sessionsRef = store.sessions;
    this.subSessionsRef = store.subSessions;
    this.tasksRef = store.tasks;
    this.taskSessionsRef = store.taskSessions;
    this.dustSessionsRef = store.dustHiddenSessionIds;
    this.dustTasksRef = store.dustHiddenTaskIds;
    this.selectedHostId = store.selectedHostId;
    this.layout = store.homeProjectLayout;
    this.sort = store.homeProjectSort;
    this.showEmpty = store.homeShowEmptyProjects;
    this.flatOrderRef = store.homeFlatProjectOrder;
    this.cachedSnapshot = snap;
    return snap;
  }

  getOpenMap(
    snap: HomeProjectsSnapshot,
    folds: Record<string, boolean>,
    buildFn: () => Record<string, boolean>,
  ): Record<string, boolean> {
    if (this.cachedOpenMap !== null && this.openMapSnapRef === snap && this.foldsRef === folds) {
      return this.cachedOpenMap;
    }
    const map = buildFn();
    this.openMapSnapRef = snap;
    this.foldsRef = folds;
    this.cachedOpenMap = map;
    return map;
  }
}

@Component
export struct HomeSessionsTab {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topSpace: number = 0;
  @Prop bottomSpace: number = 96;
  /** 顶栏当前选中的电脑作用域 ID（空串表示 All），变更时自动退出编辑排序态。 */
  @Prop @Watch('onScopeChanged') scopeHostId: string = '';
  onSelectSession: (sessionId: string) => void = () => {};
  onOpenTask: (hostId: string, taskId: string) => void = () => {};
  onOpenProject: (hostId: string, projectPath: string | null) => void = () => {};
  onNewSessionInProject: (hostId: string, projectPath: string | null) => void = () => {};
  onOpenProjectPanel: (hostId: string, projectPath: string, panel: 'files' | 'changes' | 'artifacts') => void = () => {};
  onOpenArchived: (hostId: string | null) => void = () => {};
  onOpenHost: (hostId: string) => void = () => {};
  onAddComputer: () => void = () => {};
  onOpenBots: () => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenBotAction: (hostId: string, botId: string, action: 'new_chat' | 'tasks' | 'settings') => void = () => {};
  onCreateBot: (hostId: string) => void = () => {};
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  onScrollStateChange: (scrolled: boolean) => void = () => {};

  @State editingOrder: boolean = false;
  @State orderTab: HomeOrderTab = 'projects';
  @State iconTarget: IconEditTarget | null = null;
  @State removeTarget: RemoveProjectTarget | null = null;
  @State removingProject: boolean = false;
  @State scrolled: boolean = false;
  @State private tick: number = 0;
  private scroller: ListScroller = new ListScroller();
  private tickTimer: number = -1;
  private snapshotCache: HomeSnapshotCache = new HomeSnapshotCache();

  aboutToAppear(): void {
    this.store.refreshPendingAsks();
    this.tickTimer = setInterval((): void => {
      this.tick++;
    }, 30000);
  }

  aboutToDisappear(): void {
    this.editingOrder = false;
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
  }

  onScopeChanged(): void {
    this.editingOrder = false;
    this.orderTab = 'projects';
  }

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private scopedHosts(): HostSummary[] {
    if (this.store.selectedHostId === null) return this.store.hosts;
    return this.store.hosts.filter((h: HostSummary): boolean => h.id === this.store.selectedHostId);
  }

  private scopedHost(): HostSummary | undefined {
    if (this.store.selectedHostId === null) return undefined;
    return this.store.hostById(this.store.selectedHostId);
  }

  /** 是否同时展示多台电脑（已配对超过一台且顶栏范围为 All）。 */
  private isSeveral(): boolean {
    return this.store.selectedHostId === null && this.store.hosts.length > 1;
  }

  /** 当前是否以「按电脑分组」模式展示项目区。 */
  private isGrouped(): boolean {
    return this.isSeveral() && this.store.homeProjectLayout === 'computer';
  }

  /** 当前是否处于展开树浏览态（进入编辑排序时自动临时收起会话并复用原拖拽排序）。 */
  private isTreeMode(): boolean {
    return this.store.homeProjectStyle === 'tree' && !this.editingOrder;
  }

  private projectFoldKeyOf(item: HomeProjectRowModel): string {
    return homeProjectFoldKey(item.hostId, item.project !== undefined ? item.project.path : null);
  }

  private resolveTreeOpenMap(snap: HomeProjectsSnapshot): Record<string, boolean> {
    return this.snapshotCache.getOpenMap(snap, this.store.homeFolds, (): Record<string, boolean> => {
      const metas: HomeTreeProjectMeta[] = [];
      for (let i = 0; i < snap.allDisplayedItems.length; i++) {
        metas.push(homeTreeProjectMeta(snap.allDisplayedItems[i]));
      }
      return resolveHomeTreeOpenStates(metas, this.store.homeFolds);
    });
  }

  private isTreeItemExpanded(item: HomeProjectRowModel): boolean {
    if (item.nodes.length === 0) return false;
    const openMap = this.resolveTreeOpenMap(this.currentSnapshot());
    return openMap[this.projectFoldKeyOf(item)] === true;
  }

  /** 返回展开树模式下当前可见且非空的项目行集合（供菜单一键折叠/展开全部项目使用）。 */
  private visibleExpandableTreeRows(snap: HomeProjectsSnapshot): HomeProjectRowModel[] {
    const out: HomeProjectRowModel[] = [];
    if (this.isGrouped()) {
      for (let i = 0; i < snap.groups.length; i++) {
        const g = snap.groups[i];
        if (!this.isHostGroupOpen(g.host.id)) continue;
        for (let j = 0; j < g.items.length; j++) {
          if (g.items[j].nodes.length > 0) out.push(g.items[j]);
        }
      }
      if (out.length > 0) return out;
    }
    for (let i = 0; i < snap.allDisplayedItems.length; i++) {
      if (snap.allDisplayedItems[i].nodes.length > 0) {
        out.push(snap.allDisplayedItems[i]);
      }
    }
    return out;
  }

  private hasExpandableTreeProjects(): boolean {
    return this.visibleExpandableTreeRows(this.currentSnapshot()).length > 0;
  }

  private allTreeProjectsCollapsed(): boolean {
    const snap = this.currentSnapshot();
    const rows = this.visibleExpandableTreeRows(snap);
    if (rows.length === 0) return false;
    const openMap = this.resolveTreeOpenMap(snap);
    for (let i = 0; i < rows.length; i++) {
      if (openMap[this.projectFoldKeyOf(rows[i])] === true) {
        return false;
      }
    }
    return true;
  }

  private toggleTreeProjectFold(item: HomeProjectRowModel): void {
    if (item.nodes.length === 0) return;
    const key = this.projectFoldKeyOf(item);
    const nextOpen = !this.isTreeItemExpanded(item);
    if (this.store.reduceMotion) {
      this.store.setHomeNodeFold(key, nextOpen);
    } else {
      this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, (): void => {
        this.store.setHomeNodeFold(key, nextOpen);
      });
    }
  }

  private toggleCollapseAllTreeProjects(): void {
    const snap = this.currentSnapshot();
    const rows = this.visibleExpandableTreeRows(snap);
    if (rows.length === 0) return;
    const nextOpen = this.allTreeProjectsCollapsed();
    const keys: string[] = [];
    for (let i = 0; i < rows.length; i++) {
      keys.push(this.projectFoldKeyOf(rows[i]));
    }
    if (this.store.reduceMotion) {
      this.store.setHomeProjectFolds(keys, nextOpen);
    } else {
      this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, (): void => {
        this.store.setHomeProjectFolds(keys, nextOpen);
      });
    }
  }

  /** 按项目自身排序策略 + 5 条截断保活规则计算展开树下显示的根会话列表。 */
  private treeVisibleSessionsForProject(item: HomeProjectRowModel): HomeNode[] {
    if (item.nodes.length === 0) return [];
    const noProj = this.store.noProjectByHost[item.hostId];
    const sort: SessionSort = item.project !== undefined
      ? (item.project.sessionSort ?? 'activity')
      : (noProj?.sessionSort ?? 'activity');
    const order: string[] | undefined = item.project !== undefined
      ? item.project.sessionOrder
      : noProj?.sessionOrder;
    const pinnedSort: SessionSort = noProj?.pinnedSessionSort ?? 'pin';
    const pinnedOrder: string[] | undefined = noProj?.pinnedSessionOrder;
    const ordered = orderProjectTreeNodes(item.nodes, sort, order, pinnedSort, pinnedOrder);
    return limitHomeTreeRows(
      ordered,
      (n: HomeNode): boolean => n.needsYou || n.running,
      HOME_TREE_ROWS_SHOWN,
    );
  }

  private async togglePinNode(node: HomeNode): Promise<void> {
    const pinned = node.pinnedAt !== undefined;
    if (node.kind === 'task' && node.task !== undefined) {
      await this.store.updateTask(node.hostId, node.task.id, { pinned: !pinned });
    } else if (node.session !== undefined) {
      await this.store.pinSession(node.session.id, !pinned);
    }
  }

  private async toggleUnreadNode(node: HomeNode): Promise<void> {
    const unread = homeNodeUnseen(node);
    if (node.kind === 'task' && node.task !== undefined) {
      await this.store.updateTask(node.hostId, node.task.id, { unread: !unread });
    } else if (node.session !== undefined) {
      await this.store.markSessionUnread(node.session.id, !unread);
    }
  }

  private async archiveNode(node: HomeNode): Promise<void> {
    if (node.kind === 'task' && node.task !== undefined) {
      await this.store.updateTask(node.hostId, node.task.id, { archived: true });
    } else if (node.session !== undefined) {
      await this.store.archiveSession(node.session.id);
    }
  }

  private dissolveNode(node: HomeNode): void {
    const compId = `home-tree-node-${node.id}`;
    if (node.kind === 'task' && node.task !== undefined) {
      rowDustCoordinator.dissolveTask(
        this.getUIContext(),
        this.store,
        node.hostId,
        node.task.id,
        compId,
        this.palette.app,
      );
    } else if (node.session !== undefined) {
      rowDustCoordinator.dissolveSession(
        this.getUIContext(),
        this.store,
        node.session.id,
        compId,
        this.palette.app,
      );
    }
  }

  private allHomeNodes(): HomeNode[] {
    const dustSessions = new Set<string>(this.store.dustHiddenSessionIds);
    const dustTasks = new Set<string>(this.store.dustHiddenTaskIds);
    const sessions = this.store.sessions.concat(this.store.subSessions)
      .filter((s: SessionSummary): boolean => !dustSessions.has(s.id));
    const tasks = this.store.tasks.filter((t): boolean => !dustTasks.has(`${t.hostId}/task/${t.id}`));
    const groups = buildHomeGroups(sessions, tasks, this.store.taskSessions, this.store.selectedHostId);
    return groups.needsYou.concat(groups.running).concat(groups.recent);
  }

  private currentSnapshot(): HomeProjectsSnapshot {
    return this.snapshotCache.getSnapshot(this.store, (): HomeProjectsSnapshot => {
      const hosts = this.scopedHosts();
      if (hosts.length === 0) {
        return {
          groups: [],
          flatItems: [],
          allFlatEditableItems: [],
          visibleProjectCount: 0,
          hiddenEmptyCount: 0,
          allDisplayedItems: [],
        };
      }
      return buildHomeProjectsSnapshot(
        hosts,
        this.store.hostProjectsByHost,
        this.allHomeNodes(),
        this.isSeveral(),
        this.store.homeProjectLayout,
        this.store.homeProjectSort,
        this.store.homeShowEmptyProjects,
        this.store.homeFlatProjectOrder,
      );
    });
  }

  private isHostGroupOpen(hostId: string): boolean {
    const choice = this.store.homeFolds[homeHostFoldKey(hostId)];
    return choice !== undefined ? choice : true;
  }

  private allHostsCollapsed(): boolean {
    const hosts = this.scopedHosts();
    if (hosts.length === 0) return false;
    for (let i = 0; i < hosts.length; i++) {
      if (this.isHostGroupOpen(hosts[i].id)) return false;
    }
    return true;
  }

  private toggleHostGroupFold(hostId: string): void {
    const nextOpen = !this.isHostGroupOpen(hostId);
    const key = homeHostFoldKey(hostId);
    if (this.store.reduceMotion) {
      this.store.setHomeNodeFold(key, nextOpen);
    } else {
      this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, (): void => {
        this.store.setHomeNodeFold(key, nextOpen);
      });
    }
  }

  private toggleCollapseAll(): void {
    const nextOpen = this.allHostsCollapsed();
    const hostIds = this.scopedHosts().map((h: HostSummary): string => h.id);
    if (this.store.reduceMotion) {
      this.store.setHomeHostFolds(hostIds, nextOpen);
    } else {
      this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, (): void => {
        this.store.setHomeHostFolds(hostIds, nextOpen);
      });
    }
  }

  /** 进入编辑排序态：若当前排序非自定义则自动切回 `custom`（多机平铺先用当前视觉顺序做种子防止跳变）。 */
  private enterEditOrder(): void {
    if (this.store.homeProjectSort !== 'custom') {
      if (this.isSeveral() && this.store.homeProjectLayout === 'flat') {
        const snap = this.currentSnapshot();
        const visibleIds = snap.flatItems.map((row: HomeProjectRowModel): string => row.id);
        this.store.seedFlatProjectOrder(visibleIds);
      }
      this.store.setHomeProjectSort('custom');
    }
    this.orderTab = 'projects';
    this.editingOrder = true;
  }

  private handleSelectStyle(style: HomeProjectStyle): void {
    this.store.setHomeProjectStyle(style);
    this.editingOrder = false;
    this.orderTab = 'projects';
  }

  private handleSelectLayout(layout: HomeProjectLayout): void {
    this.store.setHomeProjectLayout(layout);
    this.editingOrder = false;
    this.orderTab = 'projects';
  }

  private handleSelectSort(sort: HomeProjectSort): void {
    this.store.setHomeProjectSort(sort);
  }

  private handleToggleShowEmpty(): void {
    this.store.setHomeShowEmptyProjects(!this.store.homeShowEmptyProjects);
  }

  /** 当前电脑视野下是否存在至少一个 Bot（供方案 A1 默认显隐判定）。 */
  private hasVisibleBots(): boolean {
    const scope = this.store.selectedHostId;
    for (let i = 0; i < this.store.bots.length; i++) {
      if (scope === null || this.store.bots[i].hostId === scope) {
        return true;
      }
    }
    return false;
  }

  /** 当前电脑视野下是否存在至少一台在线主机。 */
  private hasOnlineScopedHost(): boolean {
    const hosts = this.scopedHosts();
    for (let i = 0; i < hosts.length; i++) {
      if (this.store.isHostConnected(hosts[i].id)) {
        return true;
      }
    }
    return false;
  }

  /** 首页展示配置菜单中 `Show Bots` 的当前勾选态。 */
  private showBotsInMenu(): boolean {
    return resolveHomeShowBots(this.store.homeShowBots, this.hasVisibleBots());
  }

  /** 首页是否渲染顶部 Bots 区块（隐藏时彻底 0 占位）。 */
  private shouldShowBotsSection(): boolean {
    return shouldShowHomeBotsSection(
      this.store.homeShowBots,
      this.hasVisibleBots(),
      this.hasOnlineScopedHost(),
    );
  }

  private handleToggleShowBots(): void {
    this.store.setHomeShowBots(!this.showBotsInMenu());
  }

  private editGroups(): HostEditGroup[] {
    const hosts = this.scopedHosts();
    const allNodes = this.allHomeNodes();
    const nodesByHost = new Map<string, HomeNode[]>();
    for (let i = 0; i < allNodes.length; i++) {
      const n = allNodes[i];
      const bucket = nodesByHost.get(n.hostId) ?? [];
      bucket.push(n);
      nodesByHost.set(n.hostId, bucket);
    }
    const out: HostEditGroup[] = [];
    for (let i = 0; i < hosts.length; i++) {
      const host = hosts[i];
      const rows = buildHomeProjectsForHost(
        host,
        this.store.hostProjectsByHost[host.id] ?? [],
        nodesByHost.get(host.id) ?? [],
      );
      let noProject: HomeProjectRowModel | undefined = undefined;
      const movableItems: HomeProjectRowModel[] = [];
      for (let j = 0; j < rows.length; j++) {
        if (rows[j].project === undefined) {
          noProject = rows[j];
        } else {
          movableItems.push(rows[j]);
        }
      }
      if (noProject !== undefined || movableItems.length > 0) {
        const online = this.store.isHostConnected(host.id);
        let allMovable = online && movableItems.length > 0;
        for (let j = 0; j < movableItems.length; j++) {
          if (movableItems[j].project?.movable !== true) {
            allMovable = false;
            break;
          }
        }
        out.push({
          host,
          noProject,
          movableItems,
          online,
          movable: allMovable,
        });
      }
    }
    return out;
  }

  private activeProjectCountForHost(hostId: string): number {
    const list: Project[] = this.store.hostProjectsByHost[hostId] ?? [];
    let count = 0;
    for (let i = 0; i < list.length; i++) {
      if (list[i].archivedAt === undefined) count++;
    }
    return count;
  }

  private greetingHeadline(): string {
    const scoped = this.scopedHost();
    if (scoped !== undefined) {
      return projectStrings(this.lang()).onHost.replace('{host}', scoped.name);
    }
    const base = greetingForNow(this.strings);
    const name = (accountSession.state.reading?.account.name ?? '').trim();
    if (name.length > 0) {
      const first = name.split(/\s+/)[0];
      return this.lang() === 'zh-CN' ? `${base}，${first}` : `${base}, ${first}`;
    }
    return base;
  }

  private greetingStatusLine(): string {
    const ps = projectStrings(this.lang());
    const hosts = this.scopedHosts();
    if (hosts.length === 0) return '';
    const connected = hosts.filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
    const connecting = hosts.filter((h: HostSummary): boolean => h.signal === 'connecting' || h.signal === 'reconnecting');
    if (connected.length === 0) {
      if (connecting.length > 0) {
        return connecting.length === 1
          ? ps.connectingToHost.replace('{host}', connecting[0].name)
          : ps.connectingToHosts.replace('{n}', String(connecting.length));
      }
      return hosts.length === 1
        ? ps.hostIsOffline.replace('{host}', hosts[0].name)
        : ps.noneConnected;
    }

    const hostIds = this.store.selectedHostId !== null ? [this.store.selectedHostId] : undefined;
    const needsCount = this.store.globalNeedItems(hostIds).length;
    const projects = this.currentSnapshot().allFlatEditableItems;
    let runningCount = 0;
    let readyCount = 0;
    for (let i = 0; i < projects.length; i++) {
      if (projects[i].line.kind === 'running') runningCount += projects[i].line.nodes.length;
      readyCount += projects[i].unreadSessions.length + projects[i].unreadTasks.length;
    }
    const parts: string[] = [];
    if (needsCount > 0) parts.push(ps.needsYouCount.replace('{n}', String(needsCount)));
    if (runningCount > 0) parts.push(ps.runningCount.replace('{n}', String(runningCount)));
    if (readyCount > 0) parts.push(ps.readyCount.replace('{n}', String(readyCount)));
    if (parts.length > 0) return parts.join(' · ');
    return ps.nothingNeedsYou;
  }

  private showOfflineBanner(): boolean {
    const scoped = this.scopedHost();
    if (scoped === undefined) return false;
    return !this.store.isHostConnected(scoped.id) && scoped.signal !== 'connecting';
  }

  private async markProjectRead(item: HomeProjectRowModel): Promise<void> {
    const calls: Promise<boolean>[] = [];
    for (let i = 0; i < item.unreadSessions.length; i++) {
      calls.push(this.store.markSessionUnread(item.unreadSessions[i].id, false));
    }
    for (let i = 0; i < item.unreadTasks.length; i++) {
      const task = item.unreadTasks[i];
      calls.push(this.store.updateTask(task.hostId, task.id, { unread: false }));
    }
    await Promise.all(calls);
  }

  private async beginRemoveProject(item: HomeProjectRowModel): Promise<void> {
    if (item.project === undefined) return;
    const sessionIds: string[] = [];
    for (let i = 0; i < item.nodes.length; i++) {
      const n = item.nodes[i];
      if (n.session !== undefined) sessionIds.push(n.session.id);
    }
    let runningCount = item.line.kind === 'running' ? item.line.nodes.length : 0;
    if (sessionIds.length > 0 && this.store.isHostConnected(item.hostId)) {
      const work: RunningWork[] = await this.store.fetchRunningWork(item.hostId, sessionIds);
      let activeWork = 0;
      for (let i = 0; i < work.length; i++) {
        const w = work[i];
        if (w.turn || w.waiting > 0 || w.commands.length > 0 || w.tasks.length > 0 || w.subagents.length > 0) {
          activeWork++;
        }
      }
      if (activeWork > runningCount) runningCount = activeWork;
    }
    this.removeTarget = {
      hostId: item.hostId,
      projectPath: item.project.path,
      projectName: item.project.name,
      sessionCount: item.nodes.length,
      runningCount,
    };
  }

  private async confirmRemoveProject(): Promise<void> {
    const target = this.removeTarget;
    if (target === null || this.removingProject) return;
    this.removingProject = true;
    const ok = await this.store.removeProject(target.hostId, target.projectPath);
    this.removingProject = false;
    this.removeTarget = null;
    if (!ok) {
      this.store.showToast(projectStrings(this.lang()).couldNotRemoveProject, '', undefined, 'alert');
    }
  }

  /** 将 `ForEach.onMove(from, to)` 拖拽结果映射为 `moveProject(hostId, path, beforePath)` 并同步桌面端。 */
  private moveHostProjectByIndex(
    hostId: string,
    movableItems: HomeProjectRowModel[],
    from: number,
    to: number,
  ): void {
    if (from < 0 || from >= movableItems.length) return;
    const clampedTo = Math.max(0, Math.min(to, movableItems.length - 1));
    if (from === clampedTo) return;
    const reordered = movableItems.slice();
    const moved = reordered.splice(from, 1)[0];
    if (moved.project === undefined) return;
    const beforePath: string | null = clampedTo < reordered.length
      ? (reordered[clampedTo].project?.path ?? null)
      : null;
    void this.store.moveProject(hostId, moved.project.path, beforePath);
  }

  private projectRowKey(item: HomeProjectRowModel, showHostPill: boolean): string {
    return `${item.id}:${item.updatedAt}:${item.line.kind}:${item.line.nodes.length}:${item.hasUnread ? 1 : 0}:${item.project?.icon?.kind ?? ''}:${item.project?.icon?.value ?? ''}:${showHostPill ? 1 : 0}:${this.tick}`;
  }

  private treeSessionRowKey(node: HomeNode, hostOnline: boolean): string {
    const planSig = node.session?.plan !== undefined
      ? `${node.session.plan.done}/${node.session.plan.total}`
      : '';
    return `tsr:${homeNodeKey(node)}:${homeNodeTitle(node)}:${planSig}:${hostOnline ? 1 : 0}:${this.store.activeSessionId === node.session?.id ? 1 : 0}:${this.tick}`;
  }

  private treeProjectBlockKey(item: HomeProjectRowModel, showHostPill: boolean): string {
    const expanded = this.isTreeItemExpanded(item);
    const hostOnline = this.store.isHostConnected(item.hostId);
    const childSigs: string[] = [];
    if (expanded) {
      const visible = this.treeVisibleSessionsForProject(item);
      for (let i = 0; i < visible.length; i++) {
        childSigs.push(this.treeSessionRowKey(visible[i], hostOnline));
      }
    }
    return `tblk:${item.id}:${expanded ? 1 : 0}:${item.nodes.length}:${item.updatedAt}:${item.line.kind}:${item.hasUnread ? 1 : 0}:${hostOnline ? 1 : 0}:${item.project?.icon?.kind ?? ''}:${item.project?.icon?.value ?? ''}:${showHostPill ? 1 : 0}:${this.tick}|${childSigs.join(';')}`;
  }

  private hostGroupBrowseKey(group: HomeHostProjectGroup, index: number): string {
    const isOpen = this.isHostGroupOpen(group.host.id);
    const treeMode = this.isTreeMode();
    const itemKeys: string[] = [];
    if (isOpen) {
      for (let i = 0; i < group.items.length; i++) {
        itemKeys.push(treeMode
          ? this.treeProjectBlockKey(group.items[i], false)
          : this.projectRowKey(group.items[i], false));
      }
    }
    return `hgrp:${group.host.id}:${index}:${treeMode ? 'tree' : 'drill'}:${isOpen ? 1 : 0}:${group.visibleProjectCount}:${group.hiddenEmptyCount}:${group.waitingCount}:${group.runningCount}:${group.host.signal ?? ''}:${group.host.connection}:${group.host.relayOrigin ?? ''}:${group.host.relayRegion ?? ''}:${group.host.relayIsOwn === true ? 1 : 0}:${group.host.relayPreference ?? 'auto'}:${this.store.homeProjectSort}:${this.store.homeShowEmptyProjects ? 1 : 0}:${this.tick}|${itemKeys.join(';')}`;
  }

  private hostEditGroupKey(group: HostEditGroup): string {
    const ids: string[] = [];
    for (let i = 0; i < group.movableItems.length; i++) {
      ids.push(group.movableItems[i].id);
    }
    return `editgrp:${group.host.id}:${group.online ? 1 : 0}:${group.movable ? 1 : 0}:${group.noProject !== undefined ? 1 : 0}:${ids.join(',')}`;
  }

  @Builder
  private MarkReadSwipe(item: HomeProjectRowModel) {
    Row() {
      Button(projectStrings(this.lang()).markAsRead, { type: ButtonType.Normal })
        .fontSize(scaledFont(13.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.control)
        .borderRadius(14)
        .height('100%')
        .padding({ left: 16, right: 16 })
        .onClick((): void => {
          void this.markProjectRead(item);
        });
    }
    .padding({ left: 8 })
    .height('100%');
  }

  @Builder
  private TreeSessionSwipeStart(node: HomeNode) {
    Row({ space: 6 }) {
      Button(node.pinnedAt !== undefined ? this.strings.homeSessionUnpin : this.strings.homeSessionPin, {
        type: ButtonType.Normal,
      })
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.warning)
        .borderRadius(10)
        .height('100%')
        .padding({ left: 12, right: 12 })
        .onClick((): void => {
          void this.togglePinNode(node);
        });

      Button(homeNodeUnseen(node)
        ? projectStrings(this.lang()).markAsRead
        : this.strings.homeSessionMarkUnread, {
        type: ButtonType.Normal,
      })
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.control)
        .borderRadius(10)
        .height('100%')
        .padding({ left: 12, right: 12 })
        .onClick((): void => {
          void this.toggleUnreadNode(node);
        });
    }
    .padding({ right: 8, top: 2, bottom: 2 })
    .height('100%');
  }

  @Builder
  private TreeSessionSwipeEnd(node: HomeNode) {
    Row({ space: 6 }) {
      Button(this.strings.homeSessionArchive, { type: ButtonType.Normal })
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.ink3)
        .borderRadius(10)
        .height('100%')
        .padding({ left: 12, right: 12 })
        .onClick((): void => {
          void this.archiveNode(node);
        });

      Button(projectStrings(this.lang()).deleteAction, { type: ButtonType.Normal })
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.dangerStrong)
        .borderRadius(10)
        .height('100%')
        .padding({ left: 12, right: 12 })
        .onClick((): void => {
          this.dissolveNode(node);
        });
    }
    .padding({ left: 8, top: 2, bottom: 2 })
    .height('100%');
  }

  @Builder
  private ProjectListItem(item: HomeProjectRowModel, showHostPill: boolean) {
    HomeProjectRow({
      store: this.store,
      item,
      several: this.isSeveral(),
      showHostPill,
      palette: this.palette,
      strings: this.strings,
      isDark: this.isDark,
      onOpen: (): void => this.onOpenProject(item.hostId, item.project !== undefined ? item.project.path : null),
      onNewSession: (): void => this.onNewSessionInProject(item.hostId, item.project !== undefined ? item.project.path : null),
      onMarkAllRead: (): void => { void this.markProjectRead(item); },
      onOpenPanel: (panel: 'files' | 'changes' | 'artifacts'): void => {
        if (item.project !== undefined) this.onOpenProjectPanel(item.hostId, item.project.path, panel);
      },
      onCustomizeIcon: (): void => {
        if (item.project !== undefined) {
          this.iconTarget = {
            hostId: item.hostId,
            projectPath: item.project.path,
            projectName: item.project.name,
            icon: item.project.icon,
            isRepo: item.project.isRepository === true ||
              (item.project.repositories !== undefined && item.project.repositories.length > 0),
          };
        }
      },
      onRemoveProject: (): void => { void this.beginRemoveProject(item); },
    })
      .padding({ left: 16, right: 16 });
  }

  /** 按电脑分组 / 单机编辑态下的 `ListItemGroup` 头部：电脑标题 + 固定首位的 `No project` 行。 */
  @Builder
  private HostOrderGroupHeader(group: HostEditGroup) {
    Column({ space: 6 }) {
      if (this.isSeveral() || !group.movable) {
        HomeOrderHeading({
          host: group.host,
          online: group.online,
          movable: group.movable,
          showSyncNote: this.isSeveral(),
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.store.textSizeIndex,
        });
      }
      if (group.noProject !== undefined) {
        HomeProjectEditRow({
          item: group.noProject,
          hostOnline: group.online,
          palette: this.palette,
          lang: this.lang(),
          textSizeIndex: this.store.textSizeIndex,
        })
          .padding({ left: 16, right: 16 });
      }
    }
    .width('100%')
    .padding({ bottom: group.movableItems.length > 0 ? 8 : 0 });
  }

  @Builder
  private EmptyWorkspace() {
    Column({ space: 12 }) {
      Text(projectStrings(this.lang()).noComputersTitle)
        .fontSize(scaledFont(KettuType.body.size, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink);
      Text(projectStrings(this.lang()).noComputersBody)
        .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
        .fontColor(this.palette.ink3)
        .textAlign(TextAlign.Center)
        .width('86%');
      KettuButton({
        text: this.strings.addComputer,
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        onTap: (): void => this.onAddComputer(),
      });
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 44, bottom: 44 })
    .alignItems(HorizontalAlign.Center);
  }

  @Builder
  private RemoveProjectModal(target: RemoveProjectTarget) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#55000000')
        .onClick((): void => {
          if (!this.removingProject) this.removeTarget = null;
        });

      Column({ space: 12 }) {
        Text(projectStrings(this.lang()).removeProjectTitle.replace('{name}', target.projectName))
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .width('100%');

        Text(projectStrings(this.lang()).removeProjectFolderStays.replace('{host}', this.store.hostById(target.hostId)?.name ?? target.hostId))
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%');

        if (target.runningCount > 0) {
          Row({ space: 8 }) {
            KettuIcon({ icon: 'alert', iconSize: 15, tint: this.palette.dangerStrong });
            Text(projectStrings(this.lang()).removeProjectRunningStop.replace('{n}', String(target.runningCount)))
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.dangerStrong)
              .layoutWeight(1);
          }
          .width('100%')
          .padding(10)
          .borderRadius(11)
          .backgroundColor(this.palette.dangerTint);
        }

        Row({ space: 10 }) {
          Button(projectStrings(this.lang()).cancel, { type: ButtonType.Normal })
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(13)
            .height(42)
            .layoutWeight(1)
            .enabled(!this.removingProject)
            .onClick((): void => { this.removeTarget = null; });

          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              if (this.removingProject) {
                TurnDots({
                  phase: 'chase',
                  color: '#FFFFFF',
                  dotGridSize: 11,
                  reduceMotion: this.store.reduceMotion,
                });
              }
              Text(projectStrings(this.lang()).removeProjectAction)
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF');
            }
          }
          .backgroundColor(this.palette.dangerStrong)
          .borderRadius(13)
          .height(42)
          .layoutWeight(1)
          .enabled(!this.removingProject)
          .onClick((): void => { void this.confirmRemoveProject(); });
        }
        .width('100%')
        .margin({ top: 4 });
      }
      .width('86%')
      .padding(18)
      .borderRadius(20)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 24, color: '#44000000', offsetY: 6 });
    }
    .width('100%')
    .height('100%');
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      List({ space: this.isTreeMode() ? 0 : 8, scroller: this.scroller }) {
        // 问候语与实时状态行
        ListItem() {
          Column({ space: 5 }) {
            Text(this.greetingHeadline())
              .fontSize(scaledFont(26, this.store.textSizeIndex))
              .fontWeight(FontWeight.Bold)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (this.greetingStatusLine().length > 0) {
              Text(this.greetingStatusLine())
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 18, right: 18, top: this.topSpace + 8, bottom: this.isTreeMode() ? 10 : 4 });
        }

        // 单机作用域离线重试横幅
        if (this.showOfflineBanner() && this.scopedHost() !== undefined) {
          ListItem() {
            Row({ space: 10 }) {
              KettuIcon({ icon: 'wifi-off', iconSize: 16, tint: this.palette.warning });
              Text(projectStrings(this.lang()).offlineSyncedBanner)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .layoutWeight(1);
              Button(projectStrings(this.lang()).retry, { type: ButtonType.Normal })
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.card)
                .borderRadius(10)
                .height(30)
                .padding({ left: 12, right: 12 })
                .onClick((): void => {
                  void this.store.reconnect(this.scopedHost()!.id);
                });
            }
            .width('100%')
            .padding({ left: 14, right: 12, top: 10, bottom: 10 })
            .borderRadius(14)
            .backgroundColor(this.palette.subtle)
            .margin({ left: 16, right: 16, bottom: this.isTreeMode() ? 8 : 0 })
            .alignItems(VerticalAlign.Center);
          }
        }

        if (this.store.hosts.length === 0) {
          ListItem() {
            this.EmptyWorkspace();
          }
        } else {
          // 顶部 Bots 横排（B3 方案 + A1 显隐策略；隐藏时彻底 0 占位）
          if (this.shouldShowBotsSection()) {
            ListItem() {
              HomeBotsSection({
                store: this.store,
                editing: this.editingOrder,
                several: this.isSeveral(),
                palette: this.palette,
                lang: this.lang(),
                textSizeIndex: this.store.textSizeIndex,
                isDark: this.isDark,
                onOpenBot: (hostId: string, botId: string): void => this.onOpenBot(hostId, botId),
                onOpenBotAction: (hostId: string, botId: string, action: 'new_chat' | 'tasks' | 'settings'): void =>
                  this.onOpenBotAction(hostId, botId, action),
                onCreateBot: (hostId: string): void => this.onCreateBot(hostId),
                onEditOrder: (): void => this.enterEditOrder(),
                onSeeAllBots: (): void => this.onOpenBots(),
              })
                .margin({ top: 6, bottom: this.isTreeMode() ? 10 : 4 });
            }
          }

          // Projects 标题栏 + 状态胶囊 + M1 原生配置菜单 / Done 按钮
          ListItem() {
            HomeProjectsSectionBar({
              store: this.store,
              count: this.currentSnapshot().visibleProjectCount,
              several: this.isSeveral(),
              grouped: this.isGrouped(),
              editing: this.editingOrder,
              showBots: this.showBotsInMenu(),
              hiddenEmptyCount: this.currentSnapshot().hiddenEmptyCount,
              allCollapsed: this.allHostsCollapsed(),
              hasExpandableProjects: this.hasExpandableTreeProjects(),
              allProjectsCollapsed: this.allTreeProjectsCollapsed(),
              hosts: this.scopedHosts(),
              palette: this.palette,
              strings: this.strings,
              onSelectStyle: (style: HomeProjectStyle): void => this.handleSelectStyle(style),
              onSelectLayout: (layout: HomeProjectLayout): void => this.handleSelectLayout(layout),
              onSelectSort: (sort: HomeProjectSort): void => this.handleSelectSort(sort),
              onToggleShowEmpty: (): void => this.handleToggleShowEmpty(),
              onToggleShowBots: (): void => this.handleToggleShowBots(),
              onToggleCollapseAll: (): void => this.toggleCollapseAll(),
              onToggleCollapseAllProjects: (): void => this.toggleCollapseAllTreeProjects(),
              onEnterEditOrder: (): void => this.enterEditOrder(),
              onDoneEditing: (): void => { this.editingOrder = false; },
              onOpenArchived: (hostId: string | null): void => this.onOpenArchived(hostId),
            })
              .padding({ bottom: this.isTreeMode() ? 4 : 0 });
          }

          // ==================== 编辑排序态 ====================
          if (this.editingOrder) {
            // 多机 + 按电脑分组：顶部提供 Projects | Computers 分段切换
            if (this.store.selectedHostId === null && this.store.hosts.length > 1
              && this.store.homeProjectLayout === 'computer') {
              ListItem() {
                Row() {
                  KettuSegmented({
                    options: ['projects', 'computers'],
                    names: [this.strings.homeOrderTabProjects, this.strings.homeOrderTabComputers],
                    selection: this.orderTab,
                    palette: this.palette,
                    onPick: (value: string): void => {
                      this.orderTab = value === 'computers' ? 'computers' : 'projects';
                    },
                  });
                }
                .width('100%')
                .padding({ left: 18, right: 18, top: 2, bottom: 4 });
              }

              if (this.orderTab === 'computers') {
                // 电脑顺序拖拽列表（离线电脑同样可自由拖动调整顺序）
                ForEach(this.scopedHosts(), (host: HostSummary) => {
                  ListItem() {
                    HomeOrderComputerRow({
                      host,
                      projectCount: this.activeProjectCountForHost(host.id),
                      online: this.store.isHostConnected(host.id),
                      offlineSince: this.store.hostOfflineSince[host.id] ?? 0,
                      nowMs: Date.now(),
                      palette: this.palette,
                      strings: this.strings,
                      textSizeIndex: this.store.textSizeIndex,
                    })
                      .padding({ left: 16, right: 16 });
                  }
                }, (host: HostSummary): string =>
                  `${host.id}:${host.name}:${host.connection}:${host.signal ?? ''}:${host.relayOrigin ?? ''}:${host.relayRegion ?? ''}:${host.relayIsOwn === true ? 1 : 0}:${host.relayPreference ?? 'auto'}`)
                  .onMove((from: number, to: number): void => {
                    this.store.moveHosts(from, to);
                  });

                ListItem() {
                  Text(this.strings.homeComputersOrderNote)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .width('100%')
                    .padding({ left: 20, right: 20, top: 4, bottom: 4 });
                }
              } else {
                // 按电脑分组项目拖拽：每台电脑一个 ListItemGroup，仅在本机内拖拽并同步桌面端
                ForEach(this.editGroups(), (group: HostEditGroup) => {
                  ListItemGroup({ header: this.HostOrderGroupHeader(group), space: 8 }) {
                    if (group.movable) {
                      ForEach(group.movableItems, (item: HomeProjectRowModel) => {
                        ListItem() {
                          HomeProjectEditRow({
                            item,
                            hostOnline: group.online,
                            palette: this.palette,
                            lang: this.lang(),
                            textSizeIndex: this.store.textSizeIndex,
                          })
                            .padding({ left: 16, right: 16 });
                        }
                      }, (item: HomeProjectRowModel): string => item.id)
                        .onMove((from: number, to: number): void => {
                          this.moveHostProjectByIndex(group.host.id, group.movableItems, from, to);
                        });
                    } else {
                      ForEach(group.movableItems, (item: HomeProjectRowModel) => {
                        ListItem() {
                          HomeProjectEditRow({
                            item,
                            hostOnline: group.online,
                            palette: this.palette,
                            lang: this.lang(),
                            textSizeIndex: this.store.textSizeIndex,
                          })
                            .padding({ left: 16, right: 16 });
                        }
                      }, (item: HomeProjectRowModel): string => item.id);
                    }
                  }
                }, (group: HostEditGroup): string => this.hostEditGroupKey(group));
              }
            } else if (this.store.selectedHostId === null && this.store.hosts.length > 1) {
              // 多机平铺：单列表跨电脑自由拖拽（含 No project 与离线项目，仅保存本机顺序）
              ForEach(this.currentSnapshot().allFlatEditableItems, (item: HomeProjectRowModel) => {
                ListItem() {
                  HomeProjectFlatEditRow({
                    item,
                    hostPlatform: this.store.hostById(item.hostId)?.platform ?? 'linux',
                    hostOnline: this.store.isHostConnected(item.hostId),
                    palette: this.palette,
                    strings: this.strings,
                    textSizeIndex: this.store.textSizeIndex,
                  })
                    .padding({ left: 16, right: 16 });
                }
              }, (item: HomeProjectRowModel): string => item.id)
                .onMove((from: number, to: number): void => {
                  const ids = this.currentSnapshot().allFlatEditableItems
                    .map((p: HomeProjectRowModel): string => p.id);
                  this.store.moveFlatProjects(ids, from, to);
                });

              ListItem() {
                Text(this.strings.homeFlatOrderNote)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .width('100%')
                  .padding({ left: 20, right: 20, top: 4, bottom: 4 });
              }
            } else if (this.editGroups().length > 0) {
              // 单机 / 筛选单机：无分段，直接挂在主 List 下拖拽本项目同步桌面端
              if (!this.editGroups()[0].movable) {
                ListItem() {
                  HomeOrderHeading({
                    host: this.editGroups()[0].host,
                    online: this.editGroups()[0].online,
                    movable: this.editGroups()[0].movable,
                    showSyncNote: false,
                    palette: this.palette,
                    strings: this.strings,
                    textSizeIndex: this.store.textSizeIndex,
                  });
                }
              }
              if (this.editGroups()[0].noProject !== undefined) {
                ListItem() {
                  HomeProjectEditRow({
                    item: this.editGroups()[0].noProject!,
                    hostOnline: this.editGroups()[0].online,
                    palette: this.palette,
                    lang: this.lang(),
                    textSizeIndex: this.store.textSizeIndex,
                  })
                    .padding({ left: 16, right: 16 });
                }
              }
              if (this.editGroups()[0].movable) {
                ForEach(this.editGroups()[0].movableItems, (item: HomeProjectRowModel) => {
                  ListItem() {
                    HomeProjectEditRow({
                      item,
                      hostOnline: this.editGroups()[0].online,
                      palette: this.palette,
                      lang: this.lang(),
                      textSizeIndex: this.store.textSizeIndex,
                    })
                      .padding({ left: 16, right: 16 });
                  }
                }, (item: HomeProjectRowModel): string => item.id)
                  .onMove((from: number, to: number): void => {
                    const groups = this.editGroups();
                    if (groups.length > 0) {
                      this.moveHostProjectByIndex(groups[0].host.id, groups[0].movableItems, from, to);
                    }
                  });
              } else {
                ForEach(this.editGroups()[0].movableItems, (item: HomeProjectRowModel) => {
                  ListItem() {
                    HomeProjectEditRow({
                      item,
                      hostOnline: this.editGroups()[0].online,
                      palette: this.palette,
                      lang: this.lang(),
                      textSizeIndex: this.store.textSizeIndex,
                    })
                      .padding({ left: 16, right: 16 });
                  }
                }, (item: HomeProjectRowModel): string => item.id);
              }
            }
          } else if (this.store.selectedHostId === null && this.store.hosts.length > 1
            && this.store.homeProjectLayout === 'computer') {
            // ==================== 正常浏览态：按电脑分组（H1） ====================
            ForEach(this.currentSnapshot().groups, (group: HomeHostProjectGroup, index: number) => {
              ListItem() {
                HomeHostSectionHeader({
                  store: this.store,
                  group,
                  isFirst: index === 0,
                  collapsed: !this.isHostGroupOpen(group.host.id),
                  nowMs: Date.now(),
                  palette: this.palette,
                  strings: this.strings,
                  onToggle: (): void => this.toggleHostGroupFold(group.host.id),
                  onShowOnly: (): void => {
                    this.store.pickComputer(group.host.id);
                  },
                  onEditOrder: (): void => this.enterEditOrder(),
                  onOpenHost: (): void => this.onOpenHost(group.host.id),
                });
              }

              if (this.isHostGroupOpen(group.host.id)) {
                if (group.items.length === 0 && group.hiddenEmptyCount > 0) {
                  ListItem() {
                    HomeHostEmptyProjectsNote({
                      hiddenCount: group.hiddenEmptyCount,
                      palette: this.palette,
                      strings: this.strings,
                      textSizeIndex: this.store.textSizeIndex,
                      onShowAll: (): void => this.store.setHomeShowEmptyProjects(true),
                    });
                  }
                } else if (group.items.length === 0) {
                  ListItem() {
                    HomeHostNoProjectsHint({
                      hostName: group.host.name,
                      online: this.store.isHostConnected(group.host.id),
                      palette: this.palette,
                      strings: this.strings,
                      textSizeIndex: this.store.textSizeIndex,
                    });
                  }
                } else if (this.isTreeMode()) {
                  // 展开树（B2 方案）：紧凑项目头 + 5 条截断保活子会话 + B2 内联脚标
                  ForEach(group.items, (item: HomeProjectRowModel) => {
                    ListItem() {
                      HomeTreeProjectRow({
                        store: this.store,
                        item,
                        expanded: this.isTreeItemExpanded(item),
                        showHostPill: false,
                        palette: this.palette,
                        strings: this.strings,
                        onToggle: (): void => this.toggleTreeProjectFold(item),
                        onOpenProject: (): void =>
                          this.onOpenProject(item.hostId, item.project !== undefined ? item.project.path : null),
                        onNewSession: (): void =>
                          this.onNewSessionInProject(item.hostId, item.project !== undefined ? item.project.path : null),
                        onMarkAllRead: (): void => { void this.markProjectRead(item); },
                        onOpenPanel: (panel: 'files' | 'changes' | 'artifacts'): void => {
                          if (item.project !== undefined) {
                            this.onOpenProjectPanel(item.hostId, item.project.path, panel);
                          }
                        },
                        onCustomizeIcon: (): void => {
                          if (item.project !== undefined) {
                            this.iconTarget = {
                              hostId: item.hostId,
                              projectPath: item.project.path,
                              projectName: item.project.name,
                              icon: item.project.icon,
                              isRepo: item.project.isRepository === true ||
                                (item.project.repositories !== undefined && item.project.repositories.length > 0),
                            };
                          }
                        },
                        onRemoveProject: (): void => { void this.beginRemoveProject(item); },
                      });
                    }

                    if (this.isTreeItemExpanded(item)) {
                      ForEach(this.treeVisibleSessionsForProject(item), (node: HomeNode) => {
                        ListItem() {
                          HomeTreeSessionRow({
                            store: this.store,
                            node,
                            hostOnline: this.store.isHostConnected(item.hostId),
                            nowMs: Date.now(),
                            palette: this.palette,
                            strings: this.strings,
                            isDark: this.isDark,
                            onOpenSession: (sid: string): void => this.onSelectSession(sid),
                            onOpenTask: (hId: string, tId: string): void => this.onOpenTask(hId, tId),
                            onTogglePin: (): void => { void this.togglePinNode(node); },
                            onToggleUnread: (): void => { void this.toggleUnreadNode(node); },
                            onArchive: (): void => { void this.archiveNode(node); },
                            onDelete: (): void => { this.dissolveNode(node); },
                          });
                        }
                        .swipeAction({
                          start: { builder: (): void => this.TreeSessionSwipeStart(node) },
                          end: { builder: (): void => this.TreeSessionSwipeEnd(node) },
                        });
                      }, (node: HomeNode): string =>
                        this.treeSessionRowKey(node, this.store.isHostConnected(item.hostId)));

                      ListItem() {
                        HomeTreeProjectFooterRow({
                          totalCount: item.nodes.length,
                          hostOnline: this.store.isHostConnected(item.hostId),
                          palette: this.palette,
                          strings: this.strings,
                          textSizeIndex: this.store.textSizeIndex,
                          onNewSession: (): void =>
                            this.onNewSessionInProject(
                              item.hostId,
                              item.project !== undefined ? item.project.path : null,
                            ),
                          onOpenProject: (): void =>
                            this.onOpenProject(
                              item.hostId,
                              item.project !== undefined ? item.project.path : null,
                            ),
                        });
                      }
                    }
                  }, (item: HomeProjectRowModel): string => this.treeProjectBlockKey(item, false));
                } else {
                  ForEach(group.items, (item: HomeProjectRowModel) => {
                    ListItem() {
                      this.ProjectListItem(item, false);
                    }
                    .swipeAction({
                      end: item.hasUnread ? { builder: (): void => this.MarkReadSwipe(item) } : undefined,
                    });
                  }, (item: HomeProjectRowModel): string => this.projectRowKey(item, false));
                }
              }
            }, (group: HomeHostProjectGroup, index: number): string => this.hostGroupBrowseKey(group, index));
          } else {
            // ==================== 正常浏览态：平铺多机 / 单机视角 ====================
            if (this.currentSnapshot().flatItems.length === 0 && this.currentSnapshot().hiddenEmptyCount > 0) {
              ListItem() {
                HomeHostEmptyProjectsNote({
                  hiddenCount: this.currentSnapshot().hiddenEmptyCount,
                  palette: this.palette,
                  strings: this.strings,
                  textSizeIndex: this.store.textSizeIndex,
                  onShowAll: (): void => this.store.setHomeShowEmptyProjects(true),
                });
              }
            } else if (this.currentSnapshot().flatItems.length === 0) {
              ListItem() {
                Column({ space: 8 }) {
                  KettuIcon({ icon: 'folder', iconSize: 24, tint: this.palette.faint });
                  Text(this.scopedHost() !== undefined
                    ? (this.store.isHostConnected(this.scopedHost()!.id)
                      ? projectStrings(this.lang()).noProjectsOnHost.replace('{host}', this.scopedHost()!.name)
                      : projectStrings(this.lang()).offlineProjectsWait.replace('{host}', this.scopedHost()!.name))
                    : projectStrings(this.lang()).noSessionsYet)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .textAlign(TextAlign.Center);
                }
                .width('100%')
                .padding({ left: 20, right: 20, top: 32, bottom: 32 })
                .alignItems(HorizontalAlign.Center);
              }
            } else if (this.isTreeMode()) {
              // 展开树（B2 方案）：平铺多机（项目行尾附轻量机器胶囊）或单机纯净桌面树
              ForEach(this.currentSnapshot().flatItems, (item: HomeProjectRowModel) => {
                ListItem() {
                  HomeTreeProjectRow({
                    store: this.store,
                    item,
                    expanded: this.isTreeItemExpanded(item),
                    showHostPill: this.isSeveral(),
                    palette: this.palette,
                    strings: this.strings,
                    onToggle: (): void => this.toggleTreeProjectFold(item),
                    onOpenProject: (): void =>
                      this.onOpenProject(item.hostId, item.project !== undefined ? item.project.path : null),
                    onNewSession: (): void =>
                      this.onNewSessionInProject(item.hostId, item.project !== undefined ? item.project.path : null),
                    onMarkAllRead: (): void => { void this.markProjectRead(item); },
                    onOpenPanel: (panel: 'files' | 'changes' | 'artifacts'): void => {
                      if (item.project !== undefined) {
                        this.onOpenProjectPanel(item.hostId, item.project.path, panel);
                      }
                    },
                    onCustomizeIcon: (): void => {
                      if (item.project !== undefined) {
                        this.iconTarget = {
                          hostId: item.hostId,
                          projectPath: item.project.path,
                          projectName: item.project.name,
                          icon: item.project.icon,
                          isRepo: item.project.isRepository === true ||
                            (item.project.repositories !== undefined && item.project.repositories.length > 0),
                        };
                      }
                    },
                    onRemoveProject: (): void => { void this.beginRemoveProject(item); },
                  });
                }

                if (this.isTreeItemExpanded(item)) {
                  ForEach(this.treeVisibleSessionsForProject(item), (node: HomeNode) => {
                    ListItem() {
                      HomeTreeSessionRow({
                        store: this.store,
                        node,
                        hostOnline: this.store.isHostConnected(item.hostId),
                        nowMs: Date.now(),
                        palette: this.palette,
                        strings: this.strings,
                        isDark: this.isDark,
                        onOpenSession: (sid: string): void => this.onSelectSession(sid),
                        onOpenTask: (hId: string, tId: string): void => this.onOpenTask(hId, tId),
                        onTogglePin: (): void => { void this.togglePinNode(node); },
                        onToggleUnread: (): void => { void this.toggleUnreadNode(node); },
                        onArchive: (): void => { void this.archiveNode(node); },
                        onDelete: (): void => { this.dissolveNode(node); },
                      });
                    }
                    .swipeAction({
                      start: { builder: (): void => this.TreeSessionSwipeStart(node) },
                      end: { builder: (): void => this.TreeSessionSwipeEnd(node) },
                    });
                  }, (node: HomeNode): string =>
                    this.treeSessionRowKey(node, this.store.isHostConnected(item.hostId)));

                  ListItem() {
                    HomeTreeProjectFooterRow({
                      totalCount: item.nodes.length,
                      hostOnline: this.store.isHostConnected(item.hostId),
                      palette: this.palette,
                      strings: this.strings,
                      textSizeIndex: this.store.textSizeIndex,
                      onNewSession: (): void =>
                        this.onNewSessionInProject(
                          item.hostId,
                          item.project !== undefined ? item.project.path : null,
                        ),
                      onOpenProject: (): void =>
                        this.onOpenProject(
                          item.hostId,
                          item.project !== undefined ? item.project.path : null,
                        ),
                    });
                  }
                }
              }, (item: HomeProjectRowModel): string => this.treeProjectBlockKey(item, this.isSeveral()));
            } else {
              ForEach(this.currentSnapshot().flatItems, (item: HomeProjectRowModel) => {
                ListItem() {
                  this.ProjectListItem(item, this.isSeveral());
                }
                .swipeAction({
                  end: item.hasUnread ? { builder: (): void => this.MarkReadSwipe(item) } : undefined,
                });
              }, (item: HomeProjectRowModel): string => this.projectRowKey(item, this.isSeveral()));
            }
          }
        }

        // 底部安全留白（避让 RequestBar 与底部浮动栏）
        ListItem() {
          Column().width('100%').height(this.bottomSpace + this.store.requestBarHeight);
        }
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .onDidScroll((_scrollOffset: number, scrollState: ScrollState): void => {
        const y = this.scroller.currentOffset().yOffset;
        const isScrolled = y > 6;
        if (isScrolled !== this.scrolled) {
          this.scrolled = isScrolled;
          this.onScrollStateChange(isScrolled);
        }
        if (scrollState !== ScrollState.Idle) {
          this.onDockScroll(y > 6 ? 1 : -1, y <= 2);
        }
      });

      if (this.iconTarget !== null) {
        ProjectIconPickerSheet({
          store: this.store,
          hostId: this.iconTarget.hostId,
          projectPath: this.iconTarget.projectPath,
          projectName: this.iconTarget.projectName,
          initialIcon: this.iconTarget.icon,
          isRepo: this.iconTarget.isRepo,
          palette: this.palette,
          lang: this.lang(),
          textSizeIndex: this.store.textSizeIndex,
          onDismiss: (): void => { this.iconTarget = null; },
        });
      }

      if (this.removeTarget !== null) {
        this.RemoveProjectModal(this.removeTarget);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
