// Home: the Bots and the projects of every computer in one list, grouped by computer when there
// are several. A Bot opens its main chat, a project unfolds its sessions, and the bar over the
// list picks the computer and leads to usage and search.

import { computeHomeProjectReorder, homeBotOrderId, homeHostFoldKey, homeNodeTitle, homeRowUnread } from '@kettu/kit';
import type {
  BotView, HomeBoard, HomeBoardGroup, HomeBotItem, HomeNode, HomeProjectRowModel, HostSummary,
} from '@kettu/kit';
import { compactHeaderConnection, hostNeedsKettuUpdate, pickerConnectionText } from '../components/HostWay';
import {
  HomeComputerHeader, HomeNoComputer, HomeNotice, HomePartHeader, HomePinnedHeader,
} from '../components/home/HomeHeaders';
import {
  botLines, homeHosts, HomeData, HomeLine, nodeLine, projectLines,
} from '../components/home/HomeData';
import { HomeDeeds, homeNodeComponentId } from '../components/home/HomeLinks';
import type { HomeLinks } from '../components/home/HomeLinks';
import { endKey, endText, hostIsAway, HomeLook } from '../components/home/HomeLook';
import {
  HomeBotChatRow, HomeBotRow, HomeBotWorkRow, HomeFirstBotRow, HomeFirstProjectRow, HomeLoading, HomeMoreRow,
  HomeNodeLabel, HomeProjectRow, HomeRowGround,
} from '../components/home/HomeRows';
import type { HomeSheets } from '../components/home/HomeSheets';
import { KettuIcon } from '../components/KettuIcon';
import { popContextOptions, PopEntry, PopMenu } from '../components/PopMenu';
import { SwarmSidebarMemberRows } from '../components/SwarmMarks';
import { HOST_NETWORK_KEY } from '../entryability/EntryAbility';
import type { AppStore } from '../state/AppStore';
import { asOfTime } from '../state/HostTimes';
import type { SwarmSidebarMember } from '../state/SwarmProtocol';
import { fillIn } from '../theme/HomeWords';
import { BarSize, HomeSize, Motion, TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import { withAlpha } from '../theme/PullColors';
import type { KettuStrings } from '../theme/Strings';

interface ProjectPinnedOrderParams {
  order: string[];
}

/** How much further than its buttons a row is swiped before letting go acts. */
const FULL_SWIPE: number = 72;

/** Where the list stood when a page covered it. */
let homeOffset: number = 0;

@Component
export struct HomeTab {
  @ObjectLink store: AppStore;
  @Prop @Watch('onLook') palette: ThemePalette;
  @Prop @Watch('onLook') strings: KettuStrings;
  @Prop @Watch('onLook') isDark: boolean = false;
  @Prop bottomSpace: number = 96;
  /** On a tablet, for the words that name the device. */
  @Prop wide: boolean = false;
  /** What is open beside the list: `session:`, `task:`, `bot:` or `chat:` and its id. */
  @Prop openKey: string = '';
  /** Goes up when the Home tab is tapped while it shows, which brings the list back to its top. */
  @Prop @Watch('toTop') topTick: number = 0;
  links: HomeLinks | undefined = undefined;
  sheets: HomeSheets | undefined = undefined;
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  @StorageProp(HOST_NETWORK_KEY) private network: string = 'unknown';
  @State private look: HomeLook | null = null;
  @State private nowMs: number = Date.now();
  @State private dragging: string = '';
  private data: HomeData = new HomeData();
  private deeds: HomeDeeds | null = null;
  private scroller: ListScroller = new ListScroller();
  private timer: number = -1;

  aboutToAppear(): void {
    this.onLook();
    this.store.refreshPendingAsks();
    this.timer = setInterval((): void => { this.nowMs = Date.now(); }, 30000);
  }

  aboutToDisappear(): void {
    clearInterval(this.timer);
  }

  toTop(): void {
    this.scroller.closeAllSwipeActions();
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: !this.store.reduceMotion });
  }

  onLook(): void {
    this.look = this.freshLook();
  }

  private freshLook(): HomeLook {
    return new HomeLook(this.palette, this.isDark, this.strings.language, this.store.textSizeIndex,
      this.store.reduceMotion);
  }

  /** The look the rows are drawn with, made again once the text size or the motion changed. */
  private l(): HomeLook {
    const kept = this.look;
    if (kept !== null && kept.textSizeIndex === this.store.textSizeIndex &&
      kept.reduceMotion === this.store.reduceMotion) return kept;
    return this.freshLook();
  }

  private d(): HomeDeeds {
    if (this.deeds === null) {
      this.deeds = new HomeDeeds(this.store, this.getUIContext(), this.l(), this.links!, this.sheets!);
    }
    this.deeds.look = this.l();
    return this.deeds;
  }

  private board(): HomeBoard {
    return this.data.board(this.store);
  }

  private hosts(): HostSummary[] {
    return homeHosts(this.store);
  }

  private online(): HostSummary[] {
    return this.hosts().filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
  }

  /** The rows of a flat list, or of one computer among several, say which computer they are on. */
  private placeOf(hostId: string): string {
    const flat = this.hosts().length > 1 && this.store.homeProjectLayout === 'flat';
    return flat ? this.store.hostById(hostId)?.name ?? '' : '';
  }

  private animate(change: () => void): void {
    if (this.store.reduceMotion) {
      change();
      return;
    }
    this.getUIContext().animateTo({ duration: Motion.fold, curve: Curve.EaseOut }, change);
  }

  // What the list is made of

  private loading(): boolean {
    const hosts = this.hosts();
    return hosts.length > 0 && hosts.every((h: HostSummary): boolean =>
      this.store.projectsLoadedHosts[h.id] !== true && this.store.hostProjectsByHost[h.id] === undefined &&
        !hostIsAway(this.store, h));
  }

  private fresh(): boolean {
    return this.board().empty && this.store.homeOnly === 'all';
  }

  /** Nothing to show, since nothing is connected and nothing of it is saved here. */
  private allAway(): string {
    const hosts = this.hosts();
    if (!this.fresh() || !hosts.every((h: HostSummary): boolean => hostIsAway(this.store, h))) return '';
    const words = this.l().words;
    if (this.network === '') return words.noNetwork;
    if (hosts.every(hostNeedsKettuUpdate)) return words.allOld;
    return hosts.length === 1 ? fillIn(words.oneAway, hosts[0].name) : words.allAway;
  }

  private pinnedLines(): HomeLine[] {
    return this.board().pinned.map((n: HomeNode): HomeLine => {
      const line = nodeLine(n, 'pinned');
      line.top = true;
      return line;
    });
  }

  private group(hostId: string): HomeBoardGroup | undefined {
    return this.board().groups.find((g: HomeBoardGroup): boolean => g.host.id === hostId);
  }

  private hostOpen(hostId: string): boolean {
    return this.store.homeFolds[homeHostFoldKey(hostId)] !== false;
  }

  private groupLines(hostId: string): HomeLine[] {
    const group = this.group(hostId);
    if (group === undefined || !this.hostOpen(hostId)) return [];
    const lines = botLines(this.store, group.bots)
      .concat(projectLines(this.store, group.projects, this.data.open(this.store)));
    if (lines.length === 0 && this.store.isHostConnected(hostId)) {
      lines.push(new HomeLine('firstProject', `first:${hostId}`, hostId));
    }
    return lines;
  }

  private partBots(): HomeLine[] {
    const lines = botLines(this.store, this.board().bots);
    const online = this.online();
    if (lines.length === 0 && online.length > 0) {
      lines.push(new HomeLine('firstBot', `firstBot:${online[0].id}`, online[0].id));
    }
    return lines;
  }

  private partProjects(): HomeLine[] {
    const lines = projectLines(this.store, this.board().projects, this.data.open(this.store));
    const online = this.online();
    if (lines.length === 0 && online.length > 0) {
      lines.push(new HomeLine('firstProject', `first:${online[0].id}`, online[0].id));
    }
    return lines;
  }

  private showsPart(count: number): boolean {
    return count > 0 || (this.store.homeOnly === 'all' && this.online().length > 0);
  }

  // A row's key: its id and everything it draws or offers

  private lineKey(line: HomeLine): string {
    const parts: string[] = [
      line.id, this.l().id, endKey(line.end, this.nowMs, this.l()), hostIsAway(this.store,
        this.store.hostById(line.hostId)) ? 'away' : '', this.store.isHostConnected(line.hostId) ? 'on' : '',
      this.placeOf(line.hostId),
    ];
    if (line.bot !== undefined) {
      const bot = line.bot.bot;
      parts.push(bot.name, bot.agentId, line.bot.line.state, line.bot.line.text, `${line.count}`,
        bot.unread === true ? 'u' : '', this.image(bot), bot.avatar.kind, bot.avatar.preset ?? '',
        bot.avatar.palette ?? '', bot.avatar.text ?? '', bot.collab?.isPrivate === true ? 'p' : '');
    }
    if (line.chat !== undefined) parts.push(line.chat.title, line.session?.title ?? '');
    if (line.project !== undefined) {
      const project = line.project.project;
      parts.push(project?.name ?? '', `${project?.pinnedAt ?? 0}`,
        project?.icon === undefined ? '' : JSON.stringify(project.icon), `${line.count}`, `${line.project.nodes.length > 0}`,
        line.project.hasUnread ? 'u' : '', this.movable(line.project) ? 'm' : '',
        project !== undefined && this.store.projectIsRepo(line.hostId, project.path) ? 'r' : '');
    }
    if (line.node !== undefined) parts.push(this.nodeKey(line.node));
    if (line.row !== undefined) {
      const ref = line.row.nodes[0].session?.bot;
      const bot = ref === undefined ? undefined : this.store.botOfSession(ref, line.hostId);
      parts.push(`${line.row.nodes.length}`, `${homeRowUnread(line.row).length}`, bot?.name ?? ref?.botName ?? '',
        bot === undefined ? '' : this.image(bot));
    }
    return parts.join('\u0001');
  }

  private nodeKey(node: HomeNode): string {
    const session = node.session;
    const parts: string[] = [homeNodeTitle(node), `${node.pinnedAt ?? 0}`];
    if (session !== undefined) {
      parts.push(session.agentId, session.unread ? 'u' : '', this.store.isSessionMuted(session.id) ? 'q' : '');
      if (session.bot !== undefined) {
        const bot = this.store.botOfSession(session.bot, node.hostId);
        parts.push(bot === undefined ? session.bot.botName ?? '' : bot.name + this.image(bot));
      }
      const members = this.members(session.id);
      for (let i = 0; i < members.length; i++) {
        parts.push(`${members[i].name}/${members[i].working ? 1 : 0}${members[i].needsYou ? 1 : 0}`);
      }
    }
    if (node.task !== undefined) {
      parts.push(node.task.status, node.task.unread ? 'u' : '');
      for (let i = 0; i < node.task.steps.length; i++) parts.push(node.task.steps[i].state);
    }
    return parts.join('\u0002');
  }

  private members(sessionId: string): SwarmSidebarMember[] {
    return this.store.swarmSidebarMembersFor(sessionId);
  }

  private image(bot: BotView): string {
    return this.store.botAvatars[`${bot.hostId}/${bot.id}`] ?? '';
  }

  // What a row does

  private lineOpen(line: HomeLine): boolean {
    if (line.kind === 'project') return this.data.open(this.store)[line.fold] === true;
    return this.store.homeFolds[line.fold] === true;
  }

  private toggle(line: HomeLine): void {
    const next = !this.lineOpen(line);
    this.animate((): void => this.store.setHomeNodeFold(line.fold, next));
  }

  private tap(line: HomeLine): void {
    const links = this.links!;
    switch (line.kind) {
      case 'bot':
        links.openBot(line.hostId, line.bot!.bot.id);
        break;
      case 'chat':
        if (line.main) links.openBot(line.hostId, line.bot!.bot.id);
        else links.openBotChat(line.hostId, line.bot!.bot.id, line.chat!.id);
        break;
      case 'project':
        if (line.project!.nodes.length === 0) links.openProject(line.hostId, line.project!.project?.path ?? null);
        else this.toggle(line);
        break;
      case 'node':
        if (line.node!.task !== undefined) links.openTask(line.hostId, line.node!.task!.id);
        else if (line.node!.session !== undefined) links.openSession(line.node!.session!.id);
        break;
      case 'work':
        this.toggle(line);
        break;
      case 'more':
        links.openProject(line.hostId, line.project!.project?.path ?? null);
        break;
      case 'firstBot':
        links.newBot(line.hostId);
        break;
      default:
        this.sheets!.folderHostId = line.hostId;
    }
  }

  private menu(line: HomeLine): PopEntry[] {
    if (line.kind === 'bot') {
      return this.d().botMenu(line.hostId, line.bot!.bot.id, (): void => this.leadBot(line.bot!));
    }
    if (line.kind === 'project') return this.d().projectMenu(line.project!);
    if (line.kind === 'node') return this.d().nodeMenu(line.node!, homeNodeComponentId(line.node!));
    if (line.kind === 'work') return this.d().workMenu(line.row!);
    return [];
  }

  private selected(line: HomeLine): boolean {
    if (this.openKey.length === 0) return false;
    if (line.kind === 'node') return this.nodeSelected(line.node!);
    if (line.kind === 'work') {
      return !this.lineOpen(line) && line.row!.nodes.some((n: HomeNode): boolean => this.nodeSelected(n));
    }
    if (line.kind === 'bot') return this.openKey === `bot:${line.hostId}/${line.bot!.bot.id}`;
    if (line.kind === 'chat') return this.openKey === `chat:${line.hostId}/${line.bot!.bot.id}/${line.chat!.id}`;
    return false;
  }

  private nodeSelected(node: HomeNode): boolean {
    return node.task !== undefined ? this.openKey === `task:${node.hostId}/${node.task.id}`
      : this.openKey === `session:${node.session?.id}`;
  }

  private openMember(coordinatorId: string, member: SwarmSidebarMember): void {
    if (member.sessionId !== null && member.sessionId.indexOf('/') > 0) {
      this.links!.openSession(member.sessionId);
      return;
    }
    this.store.setSwarmFocus(coordinatorId, member.name);
    this.links!.openSession(coordinatorId);
  }

  // The user's own order

  private botKeys(): string[] {
    return this.board().bots.map((b: HomeBotItem): string => b.id);
  }

  private leadBot(item: HomeBotItem): void {
    const keys = this.botKeys();
    const own = this.board().parts ? keys
      : keys.filter((k: string): boolean => k.startsWith(homeBotOrderId(item.hostId, '')));
    const from = keys.indexOf(item.id);
    const to = own.length > 0 ? keys.indexOf(own[0]) : 0;
    this.animate((): void => this.store.moveHomeBotByIndex(from, to, keys));
  }

  private movable(item: HomeProjectRowModel): boolean {
    if (this.store.homeProjectSort !== 'custom' || this.store.homeOnly !== 'all' || item.project === undefined) {
      return false;
    }
    return this.placeOf(item.hostId).length > 0 || this.store.isHostConnected(item.hostId);
  }

  private canDrag(line: HomeLine): boolean {
    return line.kind === 'bot' || (line.kind === 'project' && this.movable(line.project!));
  }

  /** The held row passes this one: it takes its place at once. */
  private pass(target: HomeLine): void {
    if (this.dragging.length === 0 || this.dragging === target.id) return;
    if (target.kind === 'bot' && this.dragging.startsWith('bot:')) {
      const keys = this.botKeys();
      const from = keys.indexOf(this.dragging.substring(4));
      const source = this.board().bots[from];
      if (source === undefined || (!this.board().parts && source.hostId !== target.hostId)) return;
      this.animate((): void => this.store.moveHomeBotByIndex(from, keys.indexOf(target.bot!.id), keys));
    } else if (target.kind === 'project' && this.dragging.startsWith('project:')) {
      const flat = this.placeOf(target.hostId).length > 0;
      const items = this.board().parts ? this.board().projects : this.group(target.hostId)?.projects ?? [];
      const sourceId = this.dragging.substring(8);
      const from = items.findIndex((p: HomeProjectRowModel): boolean => p.id === sourceId);
      const to = items.findIndex((p: HomeProjectRowModel): boolean => p.id === target.project!.id);
      if (from >= 0 && to >= 0) this.moveProject(items, from, to, !flat);
    }
  }

  /**
   * Moves a project to another's place: pinned ones among pinned ones, the others among
   * themselves. A computer keeps the order of its own projects; the flat list's is kept here.
   */
  private moveProject(items: HomeProjectRowModel[], from: number, to: number, onHost: boolean): void {
    const action = computeHomeProjectReorder(items, from, to, onHost, this.store.homeFlatProjectOrder);
    if (action.kind === 'pinned_order') {
      const params: ProjectPinnedOrderParams = { order: action.order };
      void this.store.requestHost(action.hostId, 'projects.setPinnedOrder', params)
        .then((): Promise<void> => this.store.refreshHostProjects(action.hostId))
        .catch((): void => {});
    } else if (action.kind === 'host_move') {
      this.animate((): void => {
        void this.store.moveProject(action.hostId, action.projectPath, action.beforePath);
      });
    } else if (action.kind === 'flat_move') {
      const pinned = items[from].project?.pinnedAt !== undefined;
      if ((items[to].project?.pinnedAt !== undefined) !== pinned || items[to].project === undefined) return;
      this.animate((): void => this.store.moveFlatProjects(
        items.map((p: HomeProjectRowModel): string => p.id), from, to));
    }
  }

  // Rows

  @Builder
  private RowMenu(line: HomeLine) {
    PopMenu({
      entries: (): PopEntry[] => this.menu(line), palette: this.palette, isDark: this.isDark,
      textSizeIndex: this.store.textSizeIndex,
    });
  }

  /** A swipe action as a round light button: the color's tint with the icon in the color. */
  @Builder
  private SwipeButton(icon: string, color: string, label: string, act: () => void) {
    Row() {
      KettuIcon({ icon, iconSize: 19, tint: color });
    }
    .width(44)
    .height(44)
    .borderRadius(22)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(withAlpha(color, this.isDark ? 0.22 : 0.13))
    .margin({ left: 5, right: 5 })
    .accessibilityText(label)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick((): void => {
      this.scroller.closeAllSwipeActions();
      act();
    });
  }

  private isTopSession(node: HomeNode): boolean {
    return node.session === undefined || node.session.parentId === undefined || node.session.parentId.length === 0;
  }

  private nodeUnread(node: HomeNode): boolean {
    return node.task !== undefined ? node.task.unread : node.session?.unread === true;
  }

  @Builder
  private Leading(line: HomeLine) {
    Row() {
      if (line.kind === 'bot') {
        this.SwipeButton('check-double', this.palette.control, this.l().words.markRead,
          (): void => this.store.markBotSeen(line.hostId, line.bot!.bot.id));
      } else if (line.kind === 'project') {
        this.SwipeButton('check-double', this.palette.control, this.l().words.markRead,
          (): void => this.d().readProject(line.project!));
      } else if (line.kind === 'work') {
        this.SwipeButton('check-double', this.palette.control, this.l().words.markRead,
          (): void => this.d().readRow(line.row!));
      } else if (line.kind === 'node') {
        if (this.pins(line.node!)) {
          this.SwipeButton(line.node!.pinnedAt !== undefined ? 'unpin' : 'pin', this.palette.usageOrange,
            line.node!.pinnedAt !== undefined ? this.l().words.unpin : this.l().words.pin,
            (): void => this.d().setPinned(line.node!, line.node!.pinnedAt === undefined));
        }
        this.SwipeButton(this.nodeUnread(line.node!) ? 'circle' : 'inbox', this.palette.control,
          this.nodeUnread(line.node!) ? this.l().words.markRead : this.l().words.markUnread,
          (): void => this.d().setUnread(line.node!, !this.nodeUnread(line.node!)));
      }
    }
    // Beside the row itself when sub-agents stand under it.
    .height('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 8, right: 2 });
  }

  /** Swiped all the way, a row does what its outermost button does. */
  private swipedIn(line: HomeLine): void {
    this.scroller.closeAllSwipeActions();
    const node = line.node;
    if (line.kind === 'bot') this.store.markBotSeen(line.hostId, line.bot!.bot.id);
    else if (line.kind === 'project') this.d().readProject(line.project!);
    else if (line.kind === 'work') this.d().readRow(line.row!);
    else if (node !== undefined && this.pins(node)) this.d().setPinned(node, node.pinnedAt === undefined);
    else if (node !== undefined) this.d().setUnread(node, !this.nodeUnread(node));
  }

  /** The computer pins only top-level sessions the user started, and tasks. */
  private pins(node: HomeNode): boolean {
    return this.isTopSession(node) && node.session?.origin !== 'bot_work';
  }

  @Builder
  private Trailing(line: HomeLine) {
    Row() {
      if (this.isTopSession(line.node!)) {
        this.SwipeButton('archive-box', this.palette.violet, this.l().words.archive,
          (): void => this.d().archiveNode(line.node!));
      }
      this.SwipeButton('trash', this.palette.dangerStrong, this.l().words.delete,
        (): void => this.d().deleteNode(line.node!, homeNodeComponentId(line.node!)));
    }
    // Beside the row itself when sub-agents stand under it.
    .height('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 2, right: 8 });
  }

  private swipes(line: HomeLine): SwipeActionOptions {
    const reads = (line.kind === 'bot' && line.bot!.bot.unread === true) ||
      (line.kind === 'project' && line.project!.hasUnread) ||
      (line.kind === 'work' && homeRowUnread(line.row!).length > 0);
    if (line.kind !== 'node' && !reads) return {};
    const options: SwipeActionOptions = {
      start: {
        builder: (): void => this.Leading(line),
        actionAreaDistance: FULL_SWIPE,
        onAction: (): void => this.swipedIn(line),
      },
      edgeEffect: SwipeEdgeEffect.Spring,
    };
    if (line.kind === 'node' && this.d().canPutAway(line.node!)) {
      options.end = {
        builder: (): void => this.Trailing(line),
        actionAreaDistance: FULL_SWIPE,
        onAction: (): void => {
          this.scroller.closeAllSwipeActions();
          this.d().deleteNode(line.node!, homeNodeComponentId(line.node!));
        },
      };
    }
    return options;
  }

  private nodeBot(node: HomeNode): BotView | undefined {
    const ref = node.session?.bot;
    return ref === undefined ? undefined : this.store.botOfSession(ref, node.hostId);
  }

  @Builder
  private NodeContent(line: HomeLine) {
    HomeNodeLabel({
      node: line.node!,
      top: line.top,
      underBot: line.underBot,
      bot: this.nodeBot(line.node!),
      botImage: this.nodeBot(line.node!) !== undefined ? this.image(this.nodeBot(line.node!)!) : '',
      computer: line.top && this.hosts().length > 1 ? this.store.hostById(line.hostId)?.name ?? '' : '',
      muted: line.node!.session !== undefined && this.store.isSessionMuted(line.node!.session!.id),
      end: line.end,
      endText: endText(line.end, this.nowMs, this.l()),
      live: this.store.isHostConnected(line.hostId),
      look: this.l(),
    });
  }

  @Builder
  private RowOf(line: HomeLine) {
    if (line.kind === 'bot') {
      HomeBotRow({
        item: line.bot!,
        image: this.image(line.bot!.bot),
        place: this.placeOf(line.hostId),
        chats: line.count,
        end: line.end,
        endText: endText(line.end, this.nowMs, this.l()),
        live: this.store.isHostConnected(line.hostId),
        dim: hostIsAway(this.store, this.store.hostById(line.hostId)),
        look: this.l(),
        selected: this.selected(line),
        open: this.lineOpen(line),
        onTap: (): void => this.tap(line),
        onToggleChats: (): void => this.toggle(line),
      });
    } else if (line.kind === 'chat') {
      HomeBotChatRow({
        chat: line.chat!,
        main: line.main,
        title: line.chat!.title.length > 0 ? line.chat!.title : line.session?.title ?? this.l().words.newChat,
        end: line.end,
        endText: endText(line.end, this.nowMs, this.l()),
        live: this.store.isHostConnected(line.hostId),
        dim: hostIsAway(this.store, this.store.hostById(line.hostId)),
        look: this.l(),
        selected: this.selected(line),
        onTap: (): void => this.tap(line),
      });
    } else if (line.kind === 'project') {
      HomeProjectRow({
        item: line.project!,
        repo: line.project!.project !== undefined &&
          this.store.projectIsRepo(line.hostId, line.project!.project!.path),
        place: this.placeOf(line.hostId),
        end: line.end,
        endText: endText(line.end, this.nowMs, this.l()),
        live: this.store.isHostConnected(line.hostId),
        dim: hostIsAway(this.store, this.store.hostById(line.hostId)),
        look: this.l(),
        open: this.lineOpen(line),
        onTap: (): void => this.tap(line),
      });
    } else if (line.kind === 'node') {
      Column() {
        Column() {
          HomeRowGround({
            lifts: true,
            selected: this.selected(line),
            leading: line.top ? HomeSize.edge : line.underBot ? HomeSize.work : HomeSize.session,
            dim: hostIsAway(this.store, this.store.hostById(line.hostId)),
            look: this.l(),
            onTap: (): void => this.tap(line),
            content: (): void => {
              this.NodeContent(line);
            },
          });
        }
        if (line.node!.session !== undefined && this.members(line.node!.session!.id).length > 0) {
          SwarmSidebarMemberRows({
            members: this.members(line.node!.session!.id),
            indentLeft: line.top ? HomeSize.session : HomeSize.work,
            palette: this.palette,
            textSizeIndex: this.store.textSizeIndex,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion || !this.store.isHostConnected(line.hostId),
            activeSessionId: this.openKey.startsWith('session:') ? this.openKey.substring(8) : '',
            onTapMember: (member: SwarmSidebarMember): void => this.openMember(line.node!.session!.id, member),
          });
        }
      }
      .width('100%')
      .id(homeNodeComponentId(line.node!));
    } else if (line.kind === 'work') {
      HomeBotWorkRow({
        bot: this.nodeBot(line.row!.nodes[0]),
        botImage: this.nodeBot(line.row!.nodes[0]) !== undefined
          ? this.image(this.nodeBot(line.row!.nodes[0])!) : '',
        name: this.nodeBot(line.row!.nodes[0])?.name ?? line.row!.nodes[0].session?.bot?.botName ?? 'Bot',
        count: line.row!.nodes.length,
        end: line.end,
        endText: endText(line.end, this.nowMs, this.l()),
        live: this.store.isHostConnected(line.hostId),
        dim: hostIsAway(this.store, this.store.hostById(line.hostId)),
        look: this.l(),
        selected: this.selected(line),
        open: this.lineOpen(line),
        onTap: (): void => this.tap(line),
      });
    } else if (line.kind === 'more') {
      HomeMoreRow({
        count: line.count,
        dim: hostIsAway(this.store, this.store.hostById(line.hostId)),
        look: this.l(),
        onTap: (): void => this.tap(line),
      });
    } else if (line.kind === 'firstBot') {
      HomeFirstBotRow({ look: this.l(), onTap: (): void => this.tap(line) });
    } else {
      HomeFirstProjectRow({ look: this.l(), onTap: (): void => this.tap(line) });
    }
  }

  /** The row's dust shows in its place. */
  private veiled(line: HomeLine): boolean {
    return line.node !== undefined && this.store.dustVeil.indexOf(homeNodeComponentId(line.node)) >= 0;
  }

  @Builder
  private Line(line: HomeLine) {
    if (line.kind === 'bot' || line.kind === 'project' || line.kind === 'node' || line.kind === 'work') {
      ListItem() {
        this.RowOf(line);
      }
      // The page's own ground, so a row lifted by a long press can be read over what is behind it.
      .backgroundColor(this.palette.app)
      .borderRadius(HomeSize.selectedRadius)
      .opacity(this.veiled(line) ? 0 : this.dragging === line.id ? 0.6 : 1)
      .swipeAction(this.swipes(line))
      .bindContextMenu(this.RowMenu(line), ResponseType.LongPress, popContextOptions(this.palette, this.isDark))
      .draggable(this.canDrag(line))
      .onDragStart((): void => { this.dragging = line.id; })
      .onDragEnter((): void => this.pass(line))
      .onDrop((): void => { this.dragging = ''; })
      .onDragEnd((): void => { this.dragging = ''; });
    } else {
      ListItem() {
        this.RowOf(line);
      }
    }
  }

  // Headings

  private headerKey(group: HomeBoardGroup): string {
    const h = group.host;
    return [h.id, this.l().id, h.name, h.platform, h.signal ?? '', this.way(h), group.waiting, group.running,
      this.first(h.id) ? 'first' : '', h.connectionReason ?? ''].join('\u0001');
  }

  private first(hostId: string): boolean {
    return this.board().pinned.length === 0 && this.board().groups[0]?.host.id === hostId;
  }

  private way(host: HostSummary): string {
    return compactHeaderConnection(host, this.store.hostOfflineSince[host.id], this.strings, this.nowMs,
      this.store.isHostRestartingForUpdate(host.id));
  }

  @Builder
  private ComputerHeader(hostId: string) {
    Column() {
      ForEach(this.board().groups.filter((g: HomeBoardGroup): boolean => g.host.id === hostId),
        (group: HomeBoardGroup) => {
          HomeComputerHeader({
            host: group.host,
            way: this.way(group.host),
            away: hostIsAway(this.store, group.host),
            connected: this.store.isHostConnected(group.host.id),
            busy: group.host.signal === 'connecting' || group.host.signal === 'reconnecting' ||
              this.store.isHostRestartingForUpdate(group.host.id),
            first: this.first(group.host.id),
            waiting: group.waiting,
            running: group.running,
            look: this.l(),
            folded: !this.hostOpen(group.host.id),
            onToggle: (): void => {
              const next = !this.hostOpen(group.host.id);
              this.animate((): void => this.store.setHomeNodeFold(homeHostFoldKey(group.host.id), next));
            },
            add: (): PopEntry[] => this.d().addMenu(group.host),
            menu: (): PopEntry[] => this.d().hostMenu(group.host, (): void => { this.pick(group.host.id); }),
          });
        }, (group: HomeBoardGroup): string => this.headerKey(group));
    }
    .width('100%');
  }

  private pick(hostId: string): void {
    if (this.store.pickComputer(hostId)) this.links!.openHost(hostId);
  }

  private hostEntries(act: (hostId: string) => void): PopEntry[] {
    return this.online().map((h: HostSummary): PopEntry =>
      PopEntry.host(h.name, h.platform, (): void => act(h.id)));
  }

  @Builder
  private PartHeader(bots: boolean) {
    Column() {
      ForEach([`${this.l().id}/${this.online().map((h: HostSummary): string => h.id + h.name).join(',')}`], () => {
        HomePartHeader({
          title: bots ? this.l().words.bots : this.l().words.projects,
          look: this.l(),
          hosts: this.online(),
          onAdd: (hostId: string): void => this.add(bots, hostId),
          entries: (): PopEntry[] => this.hostEntries((hostId: string): void => this.add(bots, hostId)),
        });
      }, (key: string): string => key);
    }
    .width('100%');
  }

  private add(bot: boolean, hostId: string): void {
    if (bot) this.links!.newBot(hostId);
    else this.sheets!.folderHostId = hostId;
  }

  @Builder
  private PinnedHeader() {
    Column() {
      ForEach([this.l().id], () => {
        HomePinnedHeader({ look: this.l() });
      }, (key: string): string => key);
    }
    .width('100%');
  }

  // What stands above the list

  private noticeKeys(): string[] {
    const out: string[] = [];
    if (this.store.frontPairingRequest !== null && this.store.pairingRequestDismissed) out.push('pairing');
    if (this.network === '') out.push('network');
    else {
      const picked = this.hosts().length === 1 ? this.hosts()[0] : undefined;
      if (picked !== undefined && (hostIsAway(this.store, picked) || hostNeedsKettuUpdate(picked))) out.push('away');
    }
    if (this.store.homeOnly !== 'all') out.push(`only:${this.store.homeOnly}`);
    return out;
  }

  /** When the lists shown were last current. */
  private asOf(): string {
    let at = 0;
    this.hosts().forEach((h: HostSummary): void => {
      if (!this.store.isHostConnected(h.id)) at = Math.max(at, this.store.hostOfflineSince[h.id] ?? 0);
    });
    return at === 0 ? '' : fillIn(this.l().words.asOf, asOfTime(at, this.nowMs, this.strings.language === 'zh-CN'));
  }

  private onlyName(): string {
    const words = this.l().words;
    return this.store.homeOnly === 'waiting' ? words.needsYou
      : this.store.homeOnly === 'running' ? words.running : words.unread;
  }

  @Builder
  private Notice(key: string) {
    if (key === 'pairing') {
      HomeNotice({
        icon: 'phone', text: this.l().words.pairingWaits, button: this.l().words.review, look: this.l(),
        onButton: (): void => this.store.reopenPairingRequestSheet(),
      });
    } else if (key === 'network') {
      HomeNotice({
        icon: 'wifi-off', look: this.l(),
        text: fillIn(this.l().words.deviceOffline, this.wide ? this.l().words.tablet : this.l().words.phone),
        note: this.asOf(),
      });
    } else if (key === 'away') {
      HomeNotice({
        icon: 'wifi-off', look: this.l(), button: this.l().words.retry,
        text: pickerConnectionText(this.hosts()[0], this.store.hostOfflineSince[this.hosts()[0].id],
          this.strings.language, this.nowMs, this.store.isHostRestartingForUpdate(this.hosts()[0].id)),
        onButton: (): void => { void this.store.reconnect(this.hosts()[0].id); },
      });
    } else {
      HomeNotice({
        icon: 'filter', text: fillIn(this.l().words.filter, this.onlyName()), button: this.l().words.clear,
        look: this.l(), onButton: (): void => this.animate((): void => { this.store.homeOnly = 'all'; }),
      });
    }
  }

  build() {
    if (this.store.hosts.length === 0) {
      HomeNoComputer({
        look: this.l(),
        onScan: (): void => this.links!.scan(),
        onOtherWays: (): void => this.links!.addComputer(),
      });
    } else {
      List({ scroller: this.scroller }) {
        ForEach(this.noticeKeys(), (key: string) => {
          ListItem() {
            this.Notice(key);
          }
        }, (key: string): string => `${key}/${this.l().id}/${key.startsWith('only') ? 0 : this.nowMs}`);

        if (this.loading()) {
          ListItem() {
            HomeLoading({ look: this.l() });
          }
        } else {
          if (this.board().empty && !this.fresh()) {
            ListItem() {
              Text(this.l().words.nothingHere)
                .fontSize(this.l().font(16))
                .fontColor(this.palette.ink3)
                .width('100%')
                .constraintSize({ minHeight: HomeSize.row })
                .padding({ left: HomeSize.edge, right: HomeSize.edge });
            }
          }
          if (this.board().pinned.length > 0) {
            ListItemGroup({ header: this.PinnedHeader() }) {
              ForEach(this.pinnedLines(), (line: HomeLine) => {
                this.Line(line);
              }, (line: HomeLine): string => this.lineKey(line));
            }
          }
          if (this.board().parts || (this.fresh() && this.online().length > 0)) {
            if (this.showsPart(this.board().bots.length)) {
              ListItemGroup({ header: this.PartHeader(true) }) {
                ForEach(this.partBots(), (line: HomeLine) => {
                  this.Line(line);
                }, (line: HomeLine): string => this.lineKey(line));
              }
            }
            if (this.showsPart(this.board().projects.length)) {
              ListItemGroup({ header: this.PartHeader(false) }) {
                ForEach(this.partProjects(), (line: HomeLine) => {
                  this.Line(line);
                }, (line: HomeLine): string => this.lineKey(line));
              }
            }
          } else {
            ForEach(this.board().groups, (group: HomeBoardGroup) => {
              ListItemGroup({ header: this.ComputerHeader(group.host.id) }) {
                ForEach(this.groupLines(group.host.id), (line: HomeLine) => {
                  this.Line(line);
                }, (line: HomeLine): string => this.lineKey(line));
              }
            }, (group: HomeBoardGroup): string => group.host.id);
          }
          if (this.allAway().length > 0) {
            ListItem() {
              Text(this.allAway())
                .fontSize(this.l().font(TypeSize.detail))
                .fontColor(this.palette.ink3)
                .width('100%')
                .padding({ left: HomeSize.edge, right: HomeSize.edge, top: 14, bottom: 14 });
            }
          }
        }
      }
      .width('100%')
      .height('100%')
      .padding({ top: BarSize.top })
      .contentEndOffset(this.bottomSpace)
      .sticky(StickyStyle.Header)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .cachedCount(6)
      .onDrop((): void => { this.dragging = ''; })
      .onDidScroll((delta: number): void => {
        homeOffset = this.scroller.currentOffset().yOffset;
        this.onDockScroll(delta, homeOffset <= 4);
      })
      .onAppear((): void => {
        // Back from a page, the list stands where it was left.
        if (homeOffset > 0) {
          setTimeout((): void => this.scroller.scrollTo({ xOffset: 0, yOffset: homeOffset, animation: false }), 0);
        }
      })
      .backgroundColor(this.palette.app);
    }
  }
}
