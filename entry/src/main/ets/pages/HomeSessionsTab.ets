// Sessions home ported 1:1 from Kettu for iOS HomeView.swift, HomeBotsSection.swift, and
// HomeProjects.swift: time-based greeting & status line, horizontal Bots avatar rail at the top,
// and project-grouped conversation rows (No project first, then each computer's projects in order).

import {
  buildHomeGroups,
  buildHomeProjects,
  buildHostHomeTree,
  homeNodeRunningSession,
  homeNodeTitle,
  homeNodeWaitingTitle,
} from '@kettu/kit';
import type {
  BotView,
  HomeGroups,
  HomeNode,
  HomeProjectItem,
  HostSummary,
  SessionSummary,
  TaskSummary,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { agentMarkMedia } from '../components/AgentMark';
import { BotAvatarView } from '../components/BotAvatarView';
import { formatClockTime } from '../components/HomeTreeRows';
import { HostIcon } from '../components/HostIcon';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';
import { ProjectTile } from '../components/ProjectIconMark';
import { TaskMark } from '../components/TaskRing';

function fmt(template: string, n: number): string {
  return template.replace('%d', `${n}`);
}

function fmtStr(template: string, text: string): string {
  return template.replace('%s', text);
}

function fmtNumStr(template: string, n: number, text: string): string {
  return template.replace('%d', `${n}`).replace('%s', text);
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

/** Android formatRelativeClock: now, minutes, HH:mm today, days this week, then M/d. */
export function formatRelativeClock(epochMs: number, strings: KettuStrings): string {
  if (epochMs <= 0) {
    return '';
  }
  const diffSec = Math.max(0, Math.floor((Date.now() - epochMs) / 1000));
  if (diffSec < 60) {
    return strings.homeNow;
  }
  if (diffSec < 3600) {
    return fmt(strings.homeMinutes, Math.floor(diffSec / 60));
  }
  const d = new Date(epochMs);
  if (diffSec < 86400) {
    return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
  }
  if (diffSec < 7 * 86400) {
    return fmt(strings.homeDays, Math.floor(diffSec / 86400));
  }
  return `${d.getMonth() + 1}/${d.getDate()}`;
}

export function greetingForNow(strings: KettuStrings): string {
  const hour = new Date().getHours();
  if (hour >= 5 && hour <= 11) {
    return strings.greetMorning;
  }
  if (hour >= 12 && hour <= 17) {
    return strings.greetAfternoon;
  }
  if (hour >= 18 && hour <= 22) {
    return strings.greetEvening;
  }
  return strings.greetLate;
}

function formatShortRelative(epochMs: number, nowMs: number, strings: KettuStrings): string {
  const diffSec = Math.max(0, Math.floor((nowMs - epochMs) / 1000));
  if (diffSec < 60) return strings.homeNow;
  if (diffSec < 3600) return fmt(strings.homeMinutes, Math.floor(diffSec / 60));
  if (diffSec < 86400) return fmt(strings.homeHoursAgo, Math.floor(diffSec / 3600));
  return fmt(strings.homeDays, Math.floor(diffSec / 86400));
}

function projectRowKey(item: HomeProjectItem): string {
  const firstNode = item.line.node;
  const firstTitle = firstNode !== undefined ? homeNodeTitle(firstNode) : '';
  const iconKey = item.project?.icon !== undefined
    ? `${item.project.icon.kind}:${item.project.icon.value}:${item.project.icon.color ?? ''}`
    : '';
  return `${item.id}|${item.project?.name ?? ''}|${item.project?.isRepository ? 1 : 0}|${iconKey}|${item.updatedAt}|${item.nodes.length}|${item.line.kind}|${item.line.waitingCount}|${firstTitle}|${item.hasUnread ? 1 : 0}|${item.hostConnected ? 1 : 0}|${item.hostConnecting ? 1 : 0}`;
}

function taskStatesKey(task: TaskSummary): string {
  const parts: string[] = [];
  for (let i = 0; i < task.steps.length; i++) {
    parts.push(task.steps[i].state);
  }
  return parts.join(',');
}

@Component
struct HomeProjectRowView {
  @Prop item: HomeProjectItem;
  @Prop several: boolean = false;
  @Prop nowMs: number = 0;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop textSizeIndex: number = 2;
  onOpen: () => void = () => {};

  private projectTitle(): string {
    return this.item.project !== undefined ? this.item.project.name : this.strings.homeNoProject;
  }

  private timeText(): string {
    const at = this.item.updatedAt;
    if (at <= 0) return '';
    if ((this.item.line.kind === 'waiting' || this.item.line.kind === 'running') && this.item.hostConnected) {
      return formatShortRelative(at, this.nowMs, this.strings);
    }
    return formatClockTime(at, this.strings);
  }

  private singleNode(): HomeNode | undefined {
    return this.item.line.node;
  }

  private singleAgentSession(): SessionSummary | undefined {
    const node = this.singleNode();
    if (node === undefined) return undefined;
    if (this.item.line.kind === 'running') {
      return homeNodeRunningSession(node);
    }
    return node.session;
  }

  private secondLineText(): string {
    if (this.item.hostConnecting) {
      return fmtStr(this.strings.homeConnectingHost, this.item.hostName);
    }
    if (this.several && this.item.hostOffline) {
      return fmtStr(this.strings.homeOfflineHost, this.item.hostName);
    }
    const line = this.item.line;
    if (line.kind === 'waiting') {
      const title = line.node !== undefined ? homeNodeWaitingTitle(line.node) : '';
      return line.waitingCount <= 1
        ? fmtStr(this.strings.homeWaitingOne, title)
        : fmtNumStr(this.strings.homeWaitingMany, line.waitingCount, title);
    }
    if (line.kind === 'running') {
      if (line.nodes.length === 1 && line.node !== undefined) {
        const s = homeNodeRunningSession(line.node);
        return s !== undefined ? s.title : homeNodeTitle(line.node);
      }
      const titles: string[] = [];
      for (let i = 0; i < line.nodes.length; i++) {
        const n = line.nodes[i];
        const s = homeNodeRunningSession(n);
        titles.push(s !== undefined ? s.title : homeNodeTitle(n));
      }
      return fmtNumStr(this.strings.homeRunningMany, line.nodes.length, titles.join(', '));
    }
    if (line.kind === 'stopped') {
      const title = line.session !== undefined ? line.session.title : (line.node !== undefined ? homeNodeTitle(line.node) : '');
      return fmtStr(this.strings.homeFailedLine, title);
    }
    if (line.kind === 'unread' || line.kind === 'latest') {
      return line.node !== undefined ? homeNodeTitle(line.node) : '';
    }
    return this.strings.homeNoSessions;
  }

  private secondLineColor(): string {
    if (this.item.hostConnecting || (this.several && this.item.hostOffline)) {
      return this.palette.ink3;
    }
    const kind = this.item.line.kind;
    if (kind === 'waiting') return this.palette.att;
    if (kind === 'stopped') return this.palette.danger;
    if (kind === 'running' || kind === 'unread') return this.palette.ink2;
    if (kind === 'empty') return this.palette.faint;
    return this.palette.ink3;
  }

  private showsLeadingMark(): boolean {
    if (this.item.hostConnecting || (this.several && this.item.hostOffline)) return false;
    const kind = this.item.line.kind;
    if (kind === 'stopped') return true;
    if (kind === 'running') return this.item.line.nodes.length === 1;
    return kind === 'unread' || kind === 'latest';
  }

  build() {
    Row({ space: 12 }) {
      ProjectTile({
        project: this.item.project,
        isNoProject: this.item.project === undefined,
        palette: this.palette,
        isDark: this.isDark,
        waiting: this.item.line.kind === 'waiting',
        running: this.item.line.kind === 'running',
        tileSize: 34,
      });

      Column({ space: 4 }) {
        // Row 1: Project name + optional unread dot + clock/relative timestamp
        Row({ space: 6 }) {
          Text(this.projectTitle())
            .fontSize(scaledFont(16.5, this.textSizeIndex))
            .fontWeight(this.item.line.kind === 'unread' ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .wordBreak(WordBreak.BREAK_ALL)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);

          if (this.item.line.kind === 'unread') {
            Column()
              .width(7)
              .height(7)
              .borderRadius(3.5)
              .backgroundColor(this.palette.control);
          }

          if (this.timeText().length > 0) {
            Text(this.timeText())
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .flexShrink(0);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        // Row 2: Priority status / latest session summary + optional host pill
        Row({ space: 8 }) {
          Row({ space: 5 }) {
            if (this.showsLeadingMark()) {
              if (this.item.line.kind === 'stopped') {
                KettuIcon({ icon: 'alert', iconSize: 13, tint: this.palette.danger });
              } else if (this.singleNode()?.kind === 'task' && this.singleNode()?.task !== undefined) {
                TaskMark({
                  statesKey: taskStatesKey(this.singleNode()!.task!),
                  ended: this.singleNode()!.task!.status === 'dropped' || this.singleNode()!.task!.status === 'cancelled',
                  bubbleSize: 14,
                  bubbleColor: '#00000000',
                  okColor: this.palette.ok,
                  foxColor: this.palette.fox,
                  amberColor: this.palette.limitWarn,
                  dangerColor: this.palette.dangerStrong,
                  trackColor: this.palette.ringTrack,
                  offColor: this.palette.lineSubtle,
                  reduceMotion: true,
                });
              } else if (this.singleAgentSession() !== undefined) {
                if (agentMarkMedia(this.singleAgentSession()!.agentId, this.isDark) !== null) {
                  Image(agentMarkMedia(this.singleAgentSession()!.agentId, this.isDark) as Resource)
                    .width(14)
                    .height(14)
                    .objectFit(ImageFit.Contain)
                    .flexShrink(0);
                } else {
                  KettuIcon({ icon: 'chat', iconSize: 13, tint: this.palette.ink3 });
                }
              }
            }

            Text(this.secondLineText())
              .fontSize(scaledFont(KettuType.facts.size + 0.5, this.textSizeIndex))
              .fontColor(this.secondLineColor())
              .maxLines(1)
              .wordBreak(WordBreak.BREAK_ALL)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center);

          if (this.several) {
            Row({ space: 3 }) {
              HostIcon({
                platform: this.item.hostPlatform,
                iconSize: 10.5,
                tint: this.palette.ink3,
              });
              Text(this.item.hostName)
                .fontSize(scaledFont(11.5, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .wordBreak(WordBreak.BREAK_ALL)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 108 });
            }
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(999)
            .backgroundColor(this.palette.subtle)
            .alignItems(VerticalAlign.Center)
            .flexShrink(0);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .opacity(this.item.hostOffline ? 0.45 : 1)
    .backgroundColor(this.palette.app)
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
    })
    .onClick(() => {
      this.onOpen();
    });
  }
}

@Component
export struct HomeSessionsTab {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop accountName: string = '';
  // Room kept clear below the last row for the floating dock.
  @Prop bottomSpace: number = 96;
  onSelectSession: (sessionId: string) => void = () => {};
  onOpenProject: (hostId: string, projectPath: string | null) => void = () => {};
  onNewSessionInProject: (hostId: string, projectPath: string | null) => void = () => {};
  onAddComputer: () => void = () => {};
  onOpenBots: () => void = () => {};
  onCreateBot: () => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  // delta > 0 scrolls toward later rows; atTop is true once the list is back at its start.
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  @State private nowMs: number = Date.now();
  private scroller: ListScroller = new ListScroller();
  private tickTimer: number = -1;

  aboutToAppear(): void {
    this.tickTimer = setInterval((): void => {
      const grouped = this.homeGroups();
      if (grouped.running.length > 0 || grouped.needsYou.length > 0) {
        this.nowMs = Date.now();
      }
    }, 30000);
  }

  aboutToDisappear(): void {
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
  }

  private filteredHost(): HostSummary | undefined {
    const id = this.store.selectedHostId;
    return id === null ? undefined : this.store.hosts.find((h: HostSummary) => h.id === id);
  }

  private visibleHosts(): HostSummary[] {
    const chosen = this.filteredHost();
    return chosen !== undefined ? [chosen] : this.store.hosts;
  }

  private severalHosts(): boolean {
    return this.store.hosts.length > 1 && this.store.selectedHostId === null;
  }

  private hasConnectedVisibleHost(): boolean {
    return this.visibleHosts().some((h: HostSummary): boolean => this.store.isHostConnected(h.id));
  }

  private homeGroups(): HomeGroups {
    return buildHomeGroups(
      this.store.sessions.concat(this.store.subSessions),
      this.store.tasks,
      this.store.taskSessions,
      this.store.selectedHostId
    );
  }

  private visibleBots(): BotView[] {
    const selectedId = this.store.selectedHostId;
    return selectedId === null ? this.store.bots : this.store.bots.filter((b: BotView) => b.hostId === selectedId);
  }

  private projectRows(): HomeProjectItem[] {
    const hosts = this.visibleHosts();
    const allSessions = this.store.sessions.concat(this.store.subSessions).concat(this.store.taskSessions);
    const sessionsByHost: Map<string, SessionSummary[]> = new Map();
    const tasksByHost: Map<string, TaskSummary[]> = new Map();

    for (let i = 0; i < allSessions.length; i++) {
      const s = allSessions[i];
      const list = sessionsByHost.get(s.hostId) ?? [];
      list.push(s);
      sessionsByHost.set(s.hostId, list);
    }
    for (let i = 0; i < this.store.tasks.length; i++) {
      const t = this.store.tasks[i];
      const list = tasksByHost.get(t.hostId) ?? [];
      list.push(t);
      tasksByHost.set(t.hostId, list);
    }

    const nodesByHost: Map<string, HomeNode[]> = new Map();
    for (let i = 0; i < hosts.length; i++) {
      const h = hosts[i];
      nodesByHost.set(h.id, buildHostHomeTree(h.id, sessionsByHost.get(h.id) ?? [], tasksByHost.get(h.id) ?? []));
    }
    return buildHomeProjects(hosts, this.store.hostProjectsByHost, nodesByHost);
  }

  private realProjectCount(items: HomeProjectItem[]): number {
    let count = 0;
    for (let i = 0; i < items.length; i++) {
      if (items[i].project !== undefined) count += 1;
    }
    return count;
  }

  private greetingTitle(): string {
    const chosen = this.filteredHost();
    if (chosen !== undefined) {
      return chosen.name;
    }
    const base = greetingForNow(this.strings);
    const trimmed = this.accountName.trim();
    if (trimmed.length === 0) return base;
    return this.strings.language === 'zh-CN' ? `${base}，${trimmed}` : `${base}, ${trimmed}`;
  }

  private statusLine(): string {
    const strings = this.strings;
    if (this.store.hosts.length === 0) {
      return strings.homeNoComputers;
    }
    const grouped = this.homeGroups();
    if (grouped.needsYou.length + grouped.running.length + grouped.recent.length === 0 &&
      this.projectRows().length === 0) {
      return strings.homeNoSessions;
    }
    const parts: string[] = [];
    if (grouped.needsYou.length > 0) {
      parts.push(fmt(strings.homeNeedYou, grouped.totalNeedsYou));
    }
    if (grouped.running.length > 0) {
      parts.push(fmt(strings.homeRunning, grouped.running.length));
    }
    let ready = 0;
    for (let i = 0; i < grouped.recent.length; i++) {
      const n = grouped.recent[i];
      if ((n.session !== undefined && n.session.unread) || (n.task !== undefined && n.task.unread)) {
        ready += 1;
      }
    }
    if (ready > 0) {
      parts.push(fmt(strings.homeReady, ready));
    }
    return parts.length > 0 ? parts.join(' · ') : strings.homeNothing;
  }

  private projectsHeaderMenu(): MenuElement[] {
    const items: MenuElement[] = [{
      value: this.strings.projRefresh,
      action: () => {
        void this.store.refreshSessions();
      },
    }];
    if (this.store.hosts.length > 1) {
      items.push({
        value: (this.store.selectedHostId === null ? '✓ ' : '') + this.strings.allComputers,
        action: () => {
          this.store.selectedHostId = null;
        },
      });
      this.store.hosts.forEach((host: HostSummary) => {
        items.push({
          value: (this.store.selectedHostId === host.id ? '✓ ' : '') + host.name,
          action: () => {
            this.store.selectedHostId = host.id;
          },
        });
      });
    }
    return items;
  }

  @Builder
  private SwipeMarkReadAction(item: HomeProjectItem) {
    if (item.hasUnread) {
      Row() {
        Column({ space: 3 }) {
          KettuIcon({ icon: 'check', iconSize: 18, tint: '#FFFFFF' });
          Text(this.strings.homeMarkAllRead)
            .fontSize(11)
            .fontColor('#FFFFFF')
            .maxLines(1);
        }
        .padding({ left: 16, right: 16 })
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.palette.control)
        .onClick(() => {
          void this.store.markProjectRead(item.unreadSessionIds);
        });
      }
      .height('100%');
    }
  }

  build() {
    List({ scroller: this.scroller }) {
      // Time-based greeting & status summary
      ListItem() {
        this.GreetingHeader();
      }

      if (this.store.hostStorageError || (this.store.selectedHostId === null
        ? this.store.failedListHosts.length > 0 : this.store.failedListHosts.includes(this.store.selectedHostId))) {
        ListItem() {
          Row({ space: 8 }) {
            Text(this.store.hostStorageError ? this.strings.hostStorageFailed : this.strings.sessionListFailed)
              .fontColor(this.palette.danger)
              .layoutWeight(1);
            Button(this.strings.retry).onClick(() => { void this.store.refreshSessions(); });
          }
          .padding({ left: 20, right: 20, top: 6, bottom: 6 });
        }
      }

      if (this.store.hosts.length === 0) {
        ListItem() {
          this.NoComputerCard();
        }
      }

      // Top Bots horizontal avatar rail (matching iOS HomeBotsSection)
      if (this.visibleBots().length > 0 || this.hasConnectedVisibleHost()) {
        ListItem() {
          this.BotsHorizontalSection();
        }
      }

      // Projects section header + project rows (matching iOS HomeView + HomeProjects)
      if (this.store.hosts.length > 0) {
        ListItem() {
          this.ProjectsSectionHeader(this.realProjectCount(this.projectRows()));
        }

        if (this.projectRows().length === 0 && this.filteredHost() !== undefined) {
          ListItem() {
            Text(
              this.store.isHostConnected(this.filteredHost()!.id)
                ? fmtStr(this.strings.homeProjectsEmptyHost, this.filteredHost()!.name)
                : fmtStr(this.strings.homeProjectsOfflineHost, this.filteredHost()!.name)
            )
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .padding({ left: 20, right: 20, top: 6, bottom: 12 });
          }
        } else {
          ForEach(this.projectRows(), (item: HomeProjectItem) => {
            ListItem() {
              HomeProjectRowView({
                item,
                several: this.severalHosts(),
                nowMs: this.nowMs,
                palette: this.palette,
                strings: this.strings,
                isDark: this.isDark,
                textSizeIndex: this.store.textSizeIndex,
                onOpen: () => {
                  this.onOpenProject(item.hostId, item.project !== undefined ? item.project.path : null);
                },
              });
            }
            .swipeAction({
              end: item.hasUnread ? { builder: () => { this.SwipeMarkReadAction(item); } } : undefined,
            });
          }, (item: HomeProjectItem) => projectRowKey(item));
        }
      }
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    .contentEndOffset(this.bottomSpace)
    .backgroundColor(this.palette.app)
    .onDidScroll((scrollOffset: number) => {
      this.onDockScroll(scrollOffset, this.scroller.currentOffset().yOffset <= 1);
    })
    .onReachStart(() => {
      this.onDockScroll(0, true);
    });
  }

  @Builder
  private GreetingHeader() {
    Column({ space: 4 }) {
      Text(this.greetingTitle())
        .fontSize(scaledFont(30, this.store.textSizeIndex))
        .fontWeight(FontWeight.Bold)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
      Text(this.statusLine())
        .fontSize(scaledFont(15, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 20, right: 20, top: 10, bottom: 10 });
  }

  @Builder
  private BotsHorizontalSection() {
    Column({ space: 0 }) {
      // Section title: "Bots 1" + right "+" button
      Row({ space: 6 }) {
        Text(this.strings.tabBots)
          .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3);
        if (this.visibleBots().length > 0) {
          Text(`${this.visibleBots().length}`)
            .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
            .fontColor(this.palette.faint);
        }
        Blank();
        if (this.visibleBots().length > 0 && this.hasConnectedVisibleHost()) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'plus', iconSize: 16, tint: this.palette.ink3 });
          }
          .width(34)
          .height(28)
          .borderRadius(8)
          .onClick(() => {
            this.onCreateBot();
          });
        }
      }
      .width('100%')
      .padding({ left: 20, right: 14, top: 8, bottom: 8 })
      .alignItems(VerticalAlign.Center);

      // Horizontal scrollable Bot avatar tiles
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.visibleBots(), (bot: BotView) => {
            this.BotTile(bot);
          }, (bot: BotView) => `${bot.hostId}/${bot.id}:${bot.updatedAt}:${bot.status}:${bot.paused ? 1 : 0}:${bot.needsYouCount}:${bot.activeCount}:${bot.pendingHostCount}:${this.store.botAvatars[`${bot.hostId}/${bot.id}`] ?? ''}`);

          if (this.visibleBots().length === 0 && this.hasConnectedVisibleHost()) {
            this.NewBotTile();
          }
        }
        .padding({ left: 16, right: 16, top: 2, bottom: 6 })
        .alignItems(VerticalAlign.Top);
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%');
    }
    .width('100%');
  }

  @Builder
  private BotTile(bot: BotView) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        BotAvatarView({
          avatar: bot.avatar,
          avatarSize: 54,
          status: bot.status,
          fallbackName: bot.name,
          ground: this.palette.app,
          customImageUrl: this.store.botAvatars[`${bot.hostId}/${bot.id}`] ?? '',
          palette: this.palette,
          isDark: this.isDark,
          quiet: false,
          reduceMotion: this.store.reduceMotion,
          ownerTab: 0,
        })
          .opacity((bot.paused || !this.store.isHostConnected(bot.hostId)) ? 0.5 : 1);

        if (bot.needsYouCount > 0 || bot.status === 'needs_you') {
          Column()
            .width(12)
            .height(12)
            .borderRadius(6)
            .backgroundColor(this.palette.attDot)
            .border({ width: 2, color: this.palette.app })
            .position({ x: 46, y: -4 });
        } else if (bot.pendingHostCount > 0 && bot.activeCount === 0 && bot.status !== 'running') {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'computer', iconSize: 11, tint: this.palette.ink2 });
          }
          .width(20)
          .height(20)
          .borderRadius(10)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .position({ x: 39, y: 39 });
        }
      }
      .width(54)
      .height(54);

      Text(bot.name)
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .maxLines(1)
        .wordBreak(WordBreak.BREAK_ALL)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 68 });
    }
    .width(70)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.onOpenBot(bot.hostId, bot.id);
    });
  }

  @Builder
  private NewBotTile() {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        KettuIcon({ icon: 'plus', iconSize: 20, tint: this.palette.ink3 });
      }
      .width(54)
      .height(54)
      .borderRadius(15)
      .border({ width: 1, color: this.palette.line, style: BorderStyle.Dashed });

      Text(this.strings.homeNewBot)
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 68 });
    }
    .width(70)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.onCreateBot();
    });
  }

  @Builder
  private ProjectsSectionHeader(count: number) {
    Row({ space: 6 }) {
      Text(this.strings.homeProjects)
        .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3);
      Text(`${count}`)
        .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
        .fontColor(this.palette.faint);
      Blank();
      Stack({ alignContent: Alignment.Center }) {
        KettuIcon({ icon: 'more', iconSize: 17, tint: this.palette.ink3 });
      }
      .width(34)
      .height(28)
      .borderRadius(8)
      .bindMenu(this.projectsHeaderMenu());
    }
    .width('100%')
    .padding({ left: 20, right: 14, top: 14, bottom: 6 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private NoComputerCard() {
    Column({ space: 14 }) {
      Row({ space: 12 }) {
        Stack() {
          KettuIcon({ icon: 'computer', iconSize: 20, tint: this.palette.ink2 });
        }
        .width(40)
        .height(40)
        .borderRadius(11)
        .backgroundColor(this.palette.subtle);
        Column({ space: 2 }) {
          Text(this.strings.homeConnectFirst)
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text(this.strings.homeConnectFirstBody)
            .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%');

      KettuButton({
        text: this.strings.addComputer,
        icon: 'plus',
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        onTap: () => {
          this.onAddComputer();
        },
      });
    }
    .padding(14)
    .margin({ left: 16, right: 16, top: 4, bottom: 12 })
    .borderRadius(16)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line });
  }
}
