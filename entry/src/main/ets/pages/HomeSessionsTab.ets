// Redesigned Home screen ported 1:1 from Kettu for iOS HomeView.swift, HomeGreeting.swift,
// HomeProjects.swift, and HomeBotsSection.swift: greeting + status line, scoped offline Retry
// banner, horizontal Bots strip, and desktop-ordered Projects list with Edit order mode.

import { buildHomeGroups, buildHomeProjects } from '@kettu/kit';
import type {
  HomeNode,
  HomeProjectRowModel,
  HostSummary,
  ProjectIcon,
  RunningWork,
  SessionSummary,
} from '@kettu/kit';
import { accountSession } from '../state/AccountState';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { projectStrings } from '../theme/ProjectStrings';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { HomeBotsSection } from '../components/HomeBotsSection';
import { HomeProjectEditRow, HomeProjectRow } from '../components/HomeProjects';
import { HostIcon } from '../components/HostIcon';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';
import { ProjectIconPickerSheet } from '../components/ProjectIconPickerSheet';
import { TurnDots } from '../components/TurnDots';

function fmt(template: string, n: number): string {
  return template.replace('%d', `${n}`);
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

/** Formats relative clock: now, minutes, HH:mm today, days this week, then M/d. */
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
  items: HomeProjectRowModel[];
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

@Component
export struct HomeSessionsTab {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topSpace: number = 0;
  @Prop bottomSpace: number = 96;
  onSelectSession: (sessionId: string) => void = () => {};
  onOpenProject: (hostId: string, projectPath: string | null) => void = () => {};
  onNewSessionInProject: (hostId: string, projectPath: string | null) => void = () => {};
  onOpenProjectPanel: (hostId: string, projectPath: string, panel: 'files' | 'changes' | 'artifacts') => void = () => {};
  onOpenArchived: (hostId: string | null) => void = () => {};
  onAddComputer: () => void = () => {};
  onOpenBots: () => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenBotAction: (hostId: string, botId: string, action: 'new_chat' | 'tasks' | 'settings') => void = () => {};
  onCreateBot: () => void = () => {};
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  onScrollStateChange: (scrolled: boolean) => void = () => {};

  @State editingOrder: boolean = false;
  @State iconTarget: IconEditTarget | null = null;
  @State removeTarget: RemoveProjectTarget | null = null;
  @State removingProject: boolean = false;
  @State scrolled: boolean = false;
  @State private tick: number = 0;
  private scroller: ListScroller = new ListScroller();
  private tickTimer: number = -1;

  aboutToAppear(): void {
    this.store.refreshPendingAsks();
    this.tickTimer = setInterval((): void => {
      this.tick++;
    }, 30000);
  }

  aboutToDisappear(): void {
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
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

  private allHomeNodes(): HomeNode[] {
    const dustSessions = new Set<string>(this.store.dustHiddenSessionIds);
    const dustTasks = new Set<string>(this.store.dustHiddenTaskIds);
    const sessions = this.store.sessions.concat(this.store.subSessions)
      .filter((s: SessionSummary): boolean => !dustSessions.has(s.id));
    const tasks = this.store.tasks.filter((t): boolean => !dustTasks.has(`${t.hostId}/task/${t.id}`));
    const groups = buildHomeGroups(sessions, tasks, this.store.taskSessions, this.store.selectedHostId);
    return groups.needsYou.concat(groups.running).concat(groups.recent);
  }

  private homeProjects(): HomeProjectRowModel[] {
    const hosts = this.scopedHosts();
    if (hosts.length === 0) return [];
    return buildHomeProjects(hosts, this.store.hostProjectsByHost, this.allHomeNodes());
  }

  private editGroups(): HostEditGroup[] {
    const all = this.homeProjects();
    const out: HostEditGroup[] = [];
    const hosts = this.scopedHosts();
    for (let i = 0; i < hosts.length; i++) {
      const host = hosts[i];
      const items = all.filter((p: HomeProjectRowModel): boolean => p.hostId === host.id);
      if (items.length > 0) {
        out.push({ host, items });
      }
    }
    return out;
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
    const projects = this.homeProjects();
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

  private moveProjectInHost(hostId: string, movableItems: HomeProjectRowModel[], idx: number, delta: number): void {
    const targetIdx = idx + delta;
    if (targetIdx < 0 || targetIdx >= movableItems.length) return;
    const item = movableItems[idx];
    if (item.project === undefined) return;
    const beforePath: string | null = delta < 0
      ? (movableItems[targetIdx].project?.path ?? null)
      : (targetIdx + 1 < movableItems.length ? (movableItems[targetIdx + 1].project?.path ?? null) : null);
    void this.store.moveProject(hostId, item.project.path, beforePath);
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
  private ProjectsHeaderMenu() {
    Menu() {
      MenuItem({ content: projectStrings(this.lang()).editOrder })
        .onClick((): void => {
          this.editingOrder = !this.editingOrder;
        });

      if (this.store.selectedHostId !== null || this.store.hosts.length <= 1) {
        MenuItem({ content: projectStrings(this.lang()).archivedSessions })
          .onClick((): void => {
            this.onOpenArchived(this.store.selectedHostId ?? (this.store.hosts[0]?.id ?? null));
          });
      } else {
        MenuItemGroup({ header: projectStrings(this.lang()).archivedSessions }) {
          MenuItem({ content: projectStrings(this.lang()).allComputers })
            .onClick((): void => this.onOpenArchived(null));
          ForEach(this.store.hosts, (h: HostSummary) => {
            MenuItem({ content: h.name })
              .onClick((): void => this.onOpenArchived(h.id));
          }, (h: HostSummary): string => h.id);
        }
      }
    }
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
      List({ space: 10, scroller: this.scroller }) {
        // Greeting & live status header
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
          .padding({ left: 18, right: 18, top: this.topSpace + 8, bottom: 4 });
        }

        // Scoped offline Retry banner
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
            .margin({ left: 16, right: 16 })
            .alignItems(VerticalAlign.Center);
          }
        }

        if (this.store.hosts.length === 0) {
          ListItem() {
            this.EmptyWorkspace();
          }
        } else {
          // Horizontal Bots strip
          ListItem() {
            HomeBotsSection({
              store: this.store,
              editing: this.editingOrder,
              palette: this.palette,
              lang: this.lang(),
              textSizeIndex: this.store.textSizeIndex,
              isDark: this.isDark,
              onOpenBot: (hostId: string, botId: string): void => this.onOpenBot(hostId, botId),
              onOpenBotAction: (hostId: string, botId: string, action: 'new_chat' | 'tasks' | 'settings'): void =>
                this.onOpenBotAction(hostId, botId, action),
              onCreateBot: (): void => this.onCreateBot(),
              onSeeAllBots: (): void => this.onOpenBots(),
            })
              .margin({ top: 6, bottom: 6 });
          }

          // Projects section header + Edit order / Archived sessions menu
          ListItem() {
            Row({ space: 8 }) {
              Text(projectStrings(this.lang()).projectsTitle)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);

              if (this.homeProjects().length > 0) {
                Text(String(this.homeProjects().length))
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
              }

              Blank();

              if (this.editingOrder) {
                Button(projectStrings(this.lang()).done, { type: ButtonType.Normal })
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .backgroundColor(this.palette.control)
                  .borderRadius(999)
                  .height(28)
                  .padding({ left: 12, right: 12 })
                  .onClick((): void => {
                    this.editingOrder = false;
                  });
              } else {
                Stack({ alignContent: Alignment.Center }) {
                  KettuIcon({ icon: 'more', iconSize: 16, tint: this.palette.ink2 });
                }
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(this.palette.subtle)
                .bindMenu(this.ProjectsHeaderMenu);
              }
            }
            .width('100%')
            .padding({ left: 18, right: 18, top: 6, bottom: 2 })
            .alignItems(VerticalAlign.Center);
          }

          // Projects list or Edit-order view
          if (this.editingOrder) {
            ForEach(this.editGroups(), (group: HostEditGroup) => {
              if (this.scopedHosts().length > 1) {
                ListItem() {
                  Row({ space: 6 }) {
                    HostIcon({ platform: group.host.platform, iconSize: 12, tint: this.palette.ink3 });
                    Text(group.host.name)
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink3);
                  }
                  .padding({ left: 18, right: 18, top: 8, bottom: 2 });
                }
              }
              ForEach(group.items, (item: HomeProjectRowModel) => {
                ListItem() {
                  HomeProjectEditRow({
                    item,
                    canMoveUp: group.items.filter((p: HomeProjectRowModel): boolean => p.project !== undefined)
                      .findIndex((p: HomeProjectRowModel): boolean => p.id === item.id) > 0,
                    canMoveDown: group.items.filter((p: HomeProjectRowModel): boolean => p.project !== undefined)
                      .findIndex((p: HomeProjectRowModel): boolean => p.id === item.id) <
                      group.items.filter((p: HomeProjectRowModel): boolean => p.project !== undefined).length - 1,
                    hostOnline: this.store.isHostConnected(group.host.id),
                    palette: this.palette,
                    lang: this.lang(),
                    textSizeIndex: this.store.textSizeIndex,
                    onMoveUp: (): void => {
                      const movable = group.items.filter((p: HomeProjectRowModel): boolean => p.project !== undefined);
                      const idx = movable.findIndex((p: HomeProjectRowModel): boolean => p.id === item.id);
                      this.moveProjectInHost(group.host.id, movable, idx, -1);
                    },
                    onMoveDown: (): void => {
                      const movable = group.items.filter((p: HomeProjectRowModel): boolean => p.project !== undefined);
                      const idx = movable.findIndex((p: HomeProjectRowModel): boolean => p.id === item.id);
                      this.moveProjectInHost(group.host.id, movable, idx, 1);
                    },
                  })
                    .padding({ left: 16, right: 16 });
                }
              }, (item: HomeProjectRowModel): string => `edit:${item.id}:${item.project?.name ?? ''}:${item.project?.movable === true ? 1 : 0}`);
            }, (group: HostEditGroup): string => `grp:${group.host.id}`);
          } else if (this.homeProjects().length === 0) {
            ListItem() {
              Column({ space: 8 }) {
                KettuIcon({ icon: 'folder', iconSize: 24, tint: this.palette.faint });
                Text(this.scopedHost() !== undefined
                  ? projectStrings(this.lang()).noProjectsOnHost.replace('{host}', this.scopedHost()!.name)
                  : projectStrings(this.lang()).noSessionsYet)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .width('100%')
              .padding({ top: 32, bottom: 32 })
              .alignItems(HorizontalAlign.Center);
            }
          } else {
            ForEach(this.homeProjects(), (item: HomeProjectRowModel) => {
              ListItem() {
                HomeProjectRow({
                  store: this.store,
                  item,
                  several: this.store.selectedHostId === null && this.store.hosts.length > 1,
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
              .swipeAction({
                end: item.hasUnread ? { builder: (): void => this.MarkReadSwipe(item) } : undefined,
              });
            }, (item: HomeProjectRowModel): string =>
              `${item.id}:${item.updatedAt}:${item.line.kind}:${item.line.nodes.length}:${item.hasUnread ? 1 : 0}:${item.project?.icon?.kind ?? ''}:${item.project?.icon?.value ?? ''}:${this.tick}`);
          }
        }

        // Bottom safe padding for RequestBar + floating dock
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
