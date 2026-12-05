// Project sessions list page ported 1:1 from Kettu for iOS ProjectPage.swift:
// - Liquid-glass back button (with optional waiting-elsewhere badge), centered two-line project
//   title with in-place project switcher menu, and liquid-glass options button
// - Inline search pill filtering sessions by title or branch
// - Pinned & calendar-grouped (Today / Yesterday / Earlier this week / Month) session tree rows
// - Floating bottom liquid-glass "New session in <Project>" bar displaying the default agent/model

import {
  buildHomeProjects,
  buildHostHomeTree,
  groupProjectSessions,
  homeNodeMatchesQuery,
  resolveProjectStartAgent,
} from '@kettu/kit';
import type {
  HomeNode,
  HomeProjectItem,
  HostProject,
  HostSummary,
  ProjectSessionGroup,
  ProjectStartAgentInfo,
  SessionSummary,
  SimpleAgentChoice,
  SimpleAgentStartOptions,
  TaskSummary,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { sessionStrings } from '../theme/SessionStrings';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { agentMarkMedia } from '../components/AgentMark';
import { HomeSessionNodeCard, HomeTaskNodeCard, homeNodeKey } from '../components/HomeTreeRows';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { ProjectIconMark } from '../components/ProjectIconMark';

function fmt(template: string, n: number): string {
  return template.replace('%d', `${n}`);
}

function fmtStr(template: string, text: string): string {
  return template.replace('%s', text);
}

const ENGLISH_MONTHS: string[] = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

@Component
export struct ProjectSessionsPage {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  /** Initial project path from navigation; empty string represents "No project". */
  @Prop @Watch('onRouteProjectChanged') initialProjectPath: string = '';
  @Prop @Watch('onRouteProjectChanged') initialNoProject: boolean = false;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  onBack: () => void = () => {};
  onSelectSession: (sessionId: string) => void = () => {};
  onNewSession: (hostId: string, projectPath: string | null) => void = () => {};
  @State private activePath: string | null = null;
  @State private query: string = '';
  @State private nowMs: number = Date.now();
  private listScroller: ListScroller = new ListScroller();
  private tickTimer: number = -1;

  aboutToAppear(): void {
    this.activePath = this.initialNoProject ? null : this.initialProjectPath;
    this.tickTimer = setInterval((): void => {
      this.nowMs = Date.now();
    }, 30000);
  }

  aboutToDisappear(): void {
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
  }

  onRouteProjectChanged(): void {
    const nextPath: string | null = this.initialNoProject ? null : this.initialProjectPath;
    if (nextPath !== this.activePath) {
      this.activePath = nextPath;
      this.query = '';
    }
  }

  private host(): HostSummary | undefined {
    return this.store.hosts.find((h: HostSummary): boolean => h.id === this.hostId);
  }

  private hostOnline(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private hostHomeItems(): HomeProjectItem[] {
    const host = this.host();
    if (host === undefined) return [];
    const allSessions = this.store.sessions.concat(this.store.subSessions).concat(this.store.taskSessions);
    const hostSessions: SessionSummary[] = [];
    for (let i = 0; i < allSessions.length; i++) {
      if (allSessions[i].hostId === host.id) hostSessions.push(allSessions[i]);
    }
    const hostTasks: TaskSummary[] = [];
    for (let i = 0; i < this.store.tasks.length; i++) {
      if (this.store.tasks[i].hostId === host.id) hostTasks.push(this.store.tasks[i]);
    }
    const nodes = buildHostHomeTree(host.id, hostSessions, hostTasks);
    return buildHomeProjects([host], this.store.hostProjectsByHost, new Map<string, HomeNode[]>([[host.id, nodes]]));
  }

  private currentItem(items: HomeProjectItem[]): HomeProjectItem | undefined {
    for (let i = 0; i < items.length; i++) {
      const p = items[i].project;
      if (this.activePath === null && p === undefined) return items[i];
      if (this.activePath !== null && p !== undefined && p.path === this.activePath) return items[i];
    }
    return undefined;
  }

  private currentProject(items: HomeProjectItem[]): HostProject | undefined {
    const item = this.currentItem(items);
    if (item?.project !== undefined) return item.project;
    if (this.activePath === null) return undefined;
    const hostProjects = this.store.hostProjectsByHost[this.hostId] ?? [];
    return hostProjects.find((p: HostProject): boolean => p.path === this.activePath);
  }

  private currentNodes(items: HomeProjectItem[]): HomeNode[] {
    return this.currentItem(items)?.nodes ?? [];
  }

  private filteredNodes(nodes: HomeNode[]): HomeNode[] {
    const trimmed = this.query.trim();
    if (trimmed.length === 0) return nodes;
    const out: HomeNode[] = [];
    for (let i = 0; i < nodes.length; i++) {
      if (homeNodeMatchesQuery(nodes[i], trimmed)) out.push(nodes[i]);
    }
    return out;
  }

  private sessionGroups(nodes: HomeNode[], project: HostProject | undefined): ProjectSessionGroup[] {
    return groupProjectSessions(
      nodes,
      project?.sessionSort ?? 'activity',
      project?.sessionOrder,
      'pin',
      undefined,
      this.nowMs
    );
  }

  private groupTitle(group: ProjectSessionGroup, pinnedShown: boolean): string {
    if (group.kind === 'pinned') return this.strings.projGroupPinned;
    if (group.kind === 'today') return this.strings.projGroupToday;
    if (group.kind === 'yesterday') return this.strings.projGroupYesterday;
    if (group.kind === 'thisWeek') return this.strings.projGroupThisWeek;
    if (group.kind === 'all') return pinnedShown ? this.strings.projGroupSessions : '';
    if (group.kind === 'month' && group.year !== undefined && group.month !== undefined) {
      const currentYear = new Date(this.nowMs).getFullYear();
      if (this.strings.language === 'zh-CN') {
        return group.year === currentYear ? `${group.month}月` : `${group.year}年${group.month}月`;
      }
      const monthName = ENGLISH_MONTHS[Math.max(0, Math.min(11, group.month - 1))];
      return group.year === currentYear ? monthName : `${monthName} ${group.year}`;
    }
    return '';
  }

  private sessionCountLabel(count: number): string {
    if (count === 1) return this.strings.projSessionOne;
    return fmt(this.strings.projSessionsCount, count);
  }

  private searchPlaceholder(count: number): string {
    if (count === 1) return this.strings.projSearchSessionOne;
    return fmt(this.strings.projSearchSessions, count);
  }

  private waitingElsewhereCount(nodes: HomeNode[]): number {
    let local = 0;
    for (let i = 0; i < nodes.length; i++) {
      if (nodes[i].needsYou) local += Math.max(1, nodes[i].requests);
    }
    return Math.max(0, this.store.needsYouTotal - local);
  }

  private startAgentInfo(): ProjectStartAgentInfo | undefined {
    const rawAgents = this.store.hostAgentsByHost[this.hostId] ?? [];
    const agents: SimpleAgentChoice[] = [];
    for (let i = 0; i < rawAgents.length; i++) {
      agents.push({ id: rawAgents[i].id, name: rawAgents[i].name });
    }
    const rawOpts = this.store.agentOptionsByHost[this.hostId] ?? [];
    const opts: SimpleAgentStartOptions[] = [];
    for (let i = 0; i < rawOpts.length; i++) {
      opts.push({ agentId: rawOpts[i].agentId, config: rawOpts[i].config });
    }
    const preferred = this.store.lastUsedAgentByHost[this.hostId];
    return resolveProjectStartAgent(agents, opts, preferred);
  }

  private glassBlurOptions(inactiveColor: string): BackgroundBlurStyleOptions {
    return {
      policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
      colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
      adaptiveColor: AdaptiveColor.DEFAULT,
      inactiveColor,
    };
  }

  private glassBorder(): string {
    return this.isDark ? '#30FFFFFF' : this.palette.line;
  }

  private glassShadow(): ShadowOptions {
    return { radius: 10, color: this.isDark ? '#42000000' : '#18000000', offsetY: 2 };
  }

  private switcherMenuItems(items: HomeProjectItem[]): MenuElement[] {
    const menu: MenuElement[] = [];
    for (let i = 0; i < items.length; i++) {
      const choice = items[i];
      const choicePath: string | null = choice.project !== undefined ? choice.project.path : null;
      const selected = choicePath === this.activePath;
      const label = choice.project !== undefined ? choice.project.name : this.strings.homeNoProject;
      menu.push({
        value: `${selected ? '✓ ' : ''}${label} (${choice.nodes.length})`,
        action: () => {
          this.activePath = choicePath;
          this.query = '';
        },
      });
    }
    return menu;
  }

  private optionsMenuItems(item: HomeProjectItem | undefined, project: HostProject | undefined): MenuElement[] {
    const menu: MenuElement[] = [];
    if (this.hostOnline()) {
      menu.push({
        value: this.strings.newSession,
        action: () => {
          this.onNewSession(this.hostId, this.activePath);
        },
      });
    }
    if (item !== undefined && item.hasUnread) {
      menu.push({
        value: this.strings.homeMarkAllRead,
        action: () => {
          void this.store.markProjectRead(item.unreadSessionIds);
        },
      });
    }
    menu.push({
      value: this.strings.projRefresh,
      action: () => {
        void this.store.refreshSessions();
      },
    });
    if (project !== undefined && this.hostOnline()) {
      menu.push({
        value: this.strings.homeRemoveProject,
        action: () => {
          this.confirmRemoveProject(project);
        },
      });
    }
    return menu;
  }

  private confirmRemoveProject(project: HostProject): void {
    this.getUIContext().showAlertDialog({
      title: this.strings.homeRemoveProject,
      message: fmtStr(this.strings.homeRemoveProjectConfirm, project.name),
      primaryButton: {
        value: this.strings.actionCancel,
        action: () => {},
      },
      secondaryButton: {
        value: this.strings.homeRemoveProject,
        fontColor: this.palette.dangerStrong,
        action: () => {
          void this.store.removeProject(this.hostId, project.path).then((ok: boolean): void => {
            if (ok) this.onBack();
          });
        },
      },
    });
  }

  private confirmDeleteSession(summary: SessionSummary): void {
    const copy = sessionStrings(this.strings.language);
    const body = copy.deleteConfirmBody
      .replace('{title}', summary.title)
      .replace('{host}', this.host()?.name ?? summary.hostName);
    this.getUIContext().showAlertDialog({
      title: copy.deleteConfirmTitle,
      message: body,
      primaryButton: {
        value: copy.cancelButton,
        action: () => {},
      },
      secondaryButton: {
        value: copy.deleteButton,
        fontColor: this.palette.dangerStrong,
        action: () => {
          void this.store.deleteSession(summary.id);
        },
      },
    });
  }

  private isSessionPinned(summary: SessionSummary): boolean {
    return summary.pinned === true || summary.pinnedAt !== undefined;
  }

  private isSessionUnread(summary: SessionSummary): boolean {
    return summary.unread || summary.attention === 'unread';
  }

  @Builder
  private SessionSwipeStart(summary: SessionSummary) {
    Row() {
      if (summary.parentId === undefined) {
        Column({ space: 3 }) {
          KettuIcon({
            icon: this.isSessionPinned(summary) ? 'unpin' : 'pin',
            iconSize: 17,
            tint: '#FFFFFF',
          });
          Text(this.isSessionPinned(summary)
            ? sessionStrings(this.strings.language).unpinAction
            : sessionStrings(this.strings.language).pinAction)
            .fontSize(11)
            .fontColor('#FFFFFF')
            .maxLines(1);
        }
        .padding({ left: 16, right: 16 })
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.palette.usageOrange)
        .onClick((): void => {
          this.listScroller.closeAllSwipeActions();
          if (this.hostOnline()) {
            void this.store.pinSession(summary.id, !this.isSessionPinned(summary));
          }
        });
      }

      Column({ space: 3 }) {
        KettuIcon({
          icon: this.isSessionUnread(summary) ? 'check' : 'sessions',
          iconSize: 17,
          tint: '#FFFFFF',
        });
        Text(this.isSessionUnread(summary)
          ? sessionStrings(this.strings.language).markAsRead
          : sessionStrings(this.strings.language).markAsUnread)
          .fontSize(11)
          .fontColor('#FFFFFF')
          .maxLines(1);
      }
      .padding({ left: 14, right: 14 })
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.palette.control)
      .onClick((): void => {
        this.listScroller.closeAllSwipeActions();
        if (this.hostOnline()) {
          void this.store.markSessionUnread(summary.id, !this.isSessionUnread(summary));
        }
      });
    }
    .height('100%');
  }

  @Builder
  private SessionSwipeEnd(summary: SessionSummary) {
    Row() {
      if (summary.parentId === undefined) {
        Column({ space: 3 }) {
          KettuIcon({ icon: 'archive', iconSize: 17, tint: '#FFFFFF' });
          Text(sessionStrings(this.strings.language).archiveAction)
            .fontSize(11)
            .fontColor('#FFFFFF')
            .maxLines(1);
        }
        .padding({ left: 16, right: 16 })
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.palette.violet)
        .onClick((): void => {
          this.listScroller.closeAllSwipeActions();
          if (this.hostOnline()) {
            void this.store.archiveSession(summary.id);
          }
        });
      }

      Column({ space: 3 }) {
        KettuIcon({ icon: 'trash', iconSize: 17, tint: '#FFFFFF' });
        Text(sessionStrings(this.strings.language).deleteButton)
          .fontSize(11)
          .fontColor('#FFFFFF')
          .maxLines(1);
      }
      .padding({ left: 16, right: 16 })
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.palette.dangerStrong)
      .onClick((): void => {
        this.listScroller.closeAllSwipeActions();
        if (this.hostOnline()) {
          this.confirmDeleteSession(summary);
        }
      });
    }
    .height('100%');
  }

  @Builder
  private SessionContextMenu(summary: SessionSummary) {
    Menu() {
      if (summary.parentId === undefined) {
        MenuItem({
          content: this.isSessionPinned(summary)
            ? sessionStrings(this.strings.language).unpinAction
            : sessionStrings(this.strings.language).pinAction,
        })
          .enabled(this.hostOnline())
          .onClick((): void => {
            if (this.hostOnline()) {
              void this.store.pinSession(summary.id, !this.isSessionPinned(summary));
            }
          });
      }

      MenuItem({
        content: this.isSessionUnread(summary)
          ? sessionStrings(this.strings.language).markAsRead
          : sessionStrings(this.strings.language).markAsUnread,
      })
        .enabled(this.hostOnline())
        .onClick((): void => {
          if (this.hostOnline()) {
            void this.store.markSessionUnread(summary.id, !this.isSessionUnread(summary));
          }
        });

      if (summary.parentId === undefined) {
        MenuItem({ content: sessionStrings(this.strings.language).archiveAction })
          .enabled(this.hostOnline())
          .onClick((): void => {
            if (this.hostOnline()) {
              void this.store.archiveSession(summary.id);
            }
          });
      }

      MenuItem({ content: sessionStrings(this.strings.language).deleteAction })
        .contentFontColor(this.palette.dangerStrong)
        .enabled(this.hostOnline())
        .onClick((): void => {
          if (this.hostOnline()) {
            this.confirmDeleteSession(summary);
          }
        });
    }
  }

  build() {
    this.ProjectPageBody(this.hostHomeItems());
  }

  @Builder
  private ProjectPageBody(items: HomeProjectItem[]) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.HeaderBar(items, this.currentItem(items), this.currentProject(items), this.currentNodes(items));
        this.SearchBar(this.currentNodes(items).length);
        this.SessionsList(this.currentNodes(items), this.currentProject(items));
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.app);

      this.FloatingNewSessionBar(this.currentProject(items));
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }

  @Builder
  private HeaderBar(
    items: HomeProjectItem[],
    item: HomeProjectItem | undefined,
    project: HostProject | undefined,
    nodes: HomeNode[]
  ) {
    Row({ space: 8 }) {
      // Liquid-glass circular back button with optional waiting-elsewhere badge
      Stack({ alignContent: Alignment.TopEnd }) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .borderRadius(20)
            .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.glassBlurOptions(this.palette.subtle));
          if (this.isDark) {
            Column().width('100%').height('100%').borderRadius(20).backgroundColor('#14FFFFFF');
          }
          KettuIcon({ icon: 'back', iconSize: 22, tint: this.palette.ink });
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .clip(true)
        .border({ width: 0.5, color: this.glassBorder() });

        if (this.waitingElsewhereCount(nodes) > 0) {
          Text(`${this.waitingElsewhereCount(nodes)}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .padding({ left: 4, right: 4 })
            .borderRadius(8)
            .backgroundColor(this.palette.attDot)
            .offset({ x: 3, y: -3 });
        }
      }
      .width(40)
      .height(40)
      .accessibilityText(this.strings.back)
      .onClick(() => {
        this.onBack();
      });

      // Centered two-line project title & switcher dropdown
      if (items.length > 1) {
        Column() {
          this.HeaderTitleContent(project, nodes.length, true);
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .accessibilityText(this.strings.projSwitchProject)
        .bindMenu(this.switcherMenuItems(items));
      } else {
        Column() {
          this.HeaderTitleContent(project, nodes.length, false);
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .justifyContent(FlexAlign.Center);
      }

      // Liquid-glass circular options button
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(20)
          .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, this.glassBlurOptions(this.palette.subtle));
        if (this.isDark) {
          Column().width('100%').height('100%').borderRadius(20).backgroundColor('#14FFFFFF');
        }
        KettuIcon({ icon: 'more', iconSize: 19, tint: this.palette.ink });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .clip(true)
      .border({ width: 0.5, color: this.glassBorder() })
      .bindMenu(this.optionsMenuItems(item, project));
    }
    .width('100%')
    .height(52)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private HeaderTitleContent(project: HostProject | undefined, sessionCount: number, showsCaret: boolean) {
    Column({ space: 2 }) {
      Row({ space: 6 }) {
        ProjectIconMark({
          project,
          isNoProject: project === undefined,
          iconSize: 17,
          palette: this.palette,
          isDark: this.isDark,
        });
        Text(project !== undefined ? project.name : this.strings.homeNoProject)
          .fontSize(scaledFont(16.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);
        if (showsCaret) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink2 });
          }
          .width(18)
          .height(18)
          .borderRadius(9)
          .backgroundColor(this.palette.selected)
          .flexShrink(0);
        }
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .constraintSize({ maxWidth: '100%' });

      Row({ space: 4 }) {
        if (this.host() !== undefined) {
          HostIcon({
            platform: this.host()!.platform,
            iconSize: 11,
            tint: this.palette.ink3,
          });
        }
        Text(`${this.host()?.name ?? ''} · ${this.sessionCountLabel(sessionCount)}`)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .constraintSize({ maxWidth: '100%' });
    }
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private GroupSectionHeader(title: string, count: number) {
    if (title.length > 0) {
      Row({ space: 6 }) {
        Text(title)
          .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3);
        Text(`${count}`)
          .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
          .fontColor(this.palette.faint);
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 14, bottom: 6 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.palette.app);
    }
  }

  @Builder
  private SearchBar(totalCount: number) {
    Row({ space: 8 }) {
      KettuIcon({ icon: 'search', iconSize: 16, tint: this.palette.ink3 });
      TextInput({ text: this.query, placeholder: this.searchPlaceholder(totalCount) })
        .fontSize(scaledFont(15, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.ink3)
        .backgroundColor(Color.Transparent)
        .padding({ left: 0, right: 0, top: 0, bottom: 0 })
        .height(36)
        .layoutWeight(1)
        .onChange((val: string): void => {
          this.query = val;
        });
      if (this.query.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'close', iconSize: 14, tint: this.palette.ink3 });
        }
        .width(24)
        .height(24)
        .borderRadius(12)
        .onClick(() => {
          this.query = '';
        });
      }
    }
    .height(40)
    .padding({ left: 14, right: 10 })
    .margin({ left: 16, right: 16, top: 6, bottom: 8 })
    .borderRadius(20)
    .backgroundColor(this.palette.subtle)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private SessionsList(allNodes: HomeNode[], project: HostProject | undefined) {
    if (this.filteredNodes(allNodes).length === 0) {
      Column({ space: 8 }) {
        KettuIcon({
          icon: this.query.trim().length > 0 ? 'search' : 'sessions',
          iconSize: 28,
          tint: this.palette.faint,
        });
        Text(this.query.trim().length > 0 ? this.strings.projSearchEmpty : this.strings.homeNoSessions)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink2);
        if (this.query.trim().length === 0 && this.host() !== undefined) {
          Text(
            project === undefined
              ? fmtStr(this.strings.projEmptyNoProject, this.host()!.name)
              : fmtStr(this.strings.projEmptyInProject, project.name)
          )
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .textAlign(TextAlign.Center)
            .padding({ left: 32, right: 32 });
        }
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({ bottom: 80 });
    } else {
      List({ scroller: this.listScroller }) {
        ForEach(
          this.sessionGroups(this.filteredNodes(allNodes), project),
          (group: ProjectSessionGroup) => {
            ListItemGroup({
              header: this.GroupSectionHeader(
                this.groupTitle(group, this.sessionGroups(this.filteredNodes(allNodes), project)[0]?.kind === 'pinned'),
                group.nodes.length
              ),
            }) {
              ForEach(group.nodes, (node: HomeNode) => {
                if (node.kind === 'task') {
                  ListItem() {
                    HomeTaskNodeCard({
                      store: this.store,
                      node,
                      palette: this.palette,
                      strings: this.strings,
                      isDark: this.isDark,
                      nowMs: this.nowMs,
                      inProject: true,
                      onSelectSession: this.onSelectSession,
                    });
                  }
                } else if (node.session !== undefined) {
                  ListItem() {
                    HomeSessionNodeCard({
                      store: this.store,
                      node,
                      palette: this.palette,
                      strings: this.strings,
                      isDark: this.isDark,
                      nowMs: this.nowMs,
                      inProject: true,
                      onSelectSession: this.onSelectSession,
                    })
                      .bindContextMenu(this.SessionContextMenu(node.session), ResponseType.LongPress);
                  }
                  .swipeAction({
                    start: this.hostOnline() ? { builder: (): void => this.SessionSwipeStart(node.session!) } : undefined,
                    end: this.hostOnline() ? { builder: (): void => this.SessionSwipeEnd(node.session!) } : undefined,
                  });
                }
              }, (node: HomeNode) => homeNodeKey(
                node,
                node.task !== undefined ? this.store.taskViews[`${node.hostId}/${node.task.id}`] : undefined
              ));
            }
          },
          (group: ProjectSessionGroup) => `${group.key}:${group.nodes.length}`
        );
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .contentEndOffset(86)
      .backgroundColor(this.palette.app);
    }
  }

  @Builder
  private FloatingNewSessionBar(project: HostProject | undefined) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(27)
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.glassBlurOptions(this.palette.tray));
      if (this.isDark) {
        Column().width('100%').height('100%').borderRadius(27).backgroundColor('#14FFFFFF');
      }

      Row({ space: 6 }) {
        KettuIcon({ icon: 'edit', iconSize: 17, tint: this.palette.ink2 });
        Text(project !== undefined ? fmtStr(this.strings.projNewSessionIn, project.name) : this.strings.newSession)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .wordBreak(WordBreak.BREAK_ALL)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .ellipsisMode(EllipsisMode.CENTER)
          .layoutWeight(1);

        if (this.startAgentInfo() !== undefined) {
          Row({ space: 5 }) {
            if (agentMarkMedia(this.startAgentInfo()!.id, this.isDark) !== null) {
              Image(agentMarkMedia(this.startAgentInfo()!.id, this.isDark) as Resource)
                .width(14)
                .height(14)
                .objectFit(ImageFit.Contain);
            }
            Text(this.startAgentInfo()!.label)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .wordBreak(WordBreak.BREAK_ALL)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 118 });
          }
          .height(34)
          .padding({ left: 9, right: 9 })
          .borderRadius(17)
          .backgroundColor(this.palette.subtle)
          .alignItems(VerticalAlign.Center)
          .flexShrink(0);
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 14, right: 8 })
      .alignItems(VerticalAlign.Center);
    }
    .height(54)
    .margin({ left: 12, right: 12, bottom: 10 })
    .borderRadius(27)
    .clip(true)
    .border({ width: 0.5, color: this.glassBorder() })
    .shadow(this.glassShadow())
    .opacity(this.hostOnline() ? 1 : 0.5)
    .enabled(this.hostOnline())
    .onClick(() => {
      if (this.hostOnline()) {
        this.onNewSession(this.hostId, this.activePath);
      }
    });
  }
}
