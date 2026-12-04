// Sessions home ported from Kettu for Android HomeScreen: greeting header, Bots card and the
// Needs you / Running / Recent groups with sticky section headers. Scrolling reports to the shell
// so the floating dock can fold away while reading and come back at the top.

import { buildHomeGroups } from '@kettu/kit';
import type { BotView, HomeGroups, HomeNode, HostSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { BotCompactRow } from '../components/BotCompactRow';
import { HomeSessionNodeCard, HomeTaskNodeCard, homeNodeKey } from '../components/HomeTreeRows';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';

function fmt(template: string, n: number): string {
  return template.replace('%d', `${n}`);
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

@Component
export struct HomeSessionsTab {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  // Room kept clear below the last row for the floating dock.
  @Prop bottomSpace: number = 96;
  onSelectSession: (sessionId: string) => void = () => {};
  onAddComputer: () => void = () => {};
  onOpenBots: () => void = () => {};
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
    }, 1000);
  }

  aboutToDisappear(): void {
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
  }

  private homeGroups(): HomeGroups {
    return buildHomeGroups(
      this.store.sessions.concat(this.store.subSessions),
      this.store.tasks,
      this.store.taskSessions,
      this.store.selectedHostId
    );
  }

  private filteredHost(): HostSummary | undefined {
    const id = this.store.selectedHostId;
    return id === null ? undefined : this.store.hosts.find((h: HostSummary) => h.id === id);
  }

  private visibleBots(): BotView[] {
    const selectedId = this.store.selectedHostId;
    return selectedId === null ? this.store.bots : this.store.bots.filter((b: BotView) => b.hostId === selectedId);
  }

  private statusLine(): string {
    const strings = this.strings;
    if (this.store.hosts.length === 0) {
      return strings.homeNoComputers;
    }
    const grouped = this.homeGroups();
    if (grouped.needsYou.length + grouped.running.length + grouped.recent.length === 0) {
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

  build() {
    List({ scroller: this.scroller }) {
      ListItem() {
        this.GreetingHeader();
      }

      if (this.store.hostStorageError || (this.store.selectedHostId === null
        ? this.store.failedListHosts.length > 0 : this.store.failedListHosts.includes(this.store.selectedHostId))) {
        ListItem() {
          Row({ space: 8 }) {
            Text(this.store.hostStorageError ? this.strings.hostStorageFailed : this.strings.sessionListFailed)
              .fontColor(this.palette.danger);
            Button(this.strings.retry).onClick(() => { void this.store.refreshSessions(); });
          }.padding(12);
        }
      }

      if (this.store.hosts.length === 0) {
        ListItem() {
          this.NoComputerCard();
        }
      }

      if (this.visibleBots().length > 0) {
        ListItemGroup({ header: this.SectionHeader(this.strings.tabBots, this.visibleBots().length, 'bots') }) {
          ForEach(this.visibleBots().slice(0, 3), (bot: BotView, idx: number) => {
            ListItem() {
              Column() {
                BotCompactRow({
                  store: this.store,
                  bot,
                  showFolderIcon: false,
                  showEditActions: false,
                  palette: this.palette,
                  strings: this.strings,
                  isDark: this.isDark,
                  ownerTab: 0,
                  onOpen: () => {
                    this.onOpenBot(bot.hostId, bot.id);
                  },
                });
                if (idx < Math.min(3, this.visibleBots().length) - 1) {
                  Divider()
                    .color(this.palette.lineSubtle)
                    .strokeWidth(0.5)
                    .margin({ left: 76, right: 20 });
                }
              }
            }
          }, (bot: BotView) => `${bot.hostId}/${bot.id}:${bot.updatedAt}:${bot.status}:${bot.paused}:${bot.needsYouCount}:${bot.activeCount}`);
        }
      }

      this.SessionGroup('needs');
      this.SessionGroup('running');
      this.SessionGroup('recent');
    }
    .width('100%')
    .height('100%')
    .sticky(StickyStyle.Header)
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
      Text(this.filteredHost() !== undefined ? this.filteredHost()!.name : greetingForNow(this.strings))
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
    .padding({ left: 20, right: 20, top: 10, bottom: 14 });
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

  @Builder
  private SectionHeader(title: string, count: number, kind: string) {
    Row({ space: 6 }) {
      Text(title)
        .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3);
      Text(`${count}`)
        .fontSize(scaledFont(KettuType.section.size + 1, this.store.textSizeIndex))
        .fontColor(this.palette.faint);
      Blank();
      if (kind === 'bots') {
        Row({ space: 2 }) {
          Text(fmt(this.strings.homeAllCount, count))
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control);
          KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.control });
        }
        .padding({ left: 8, right: 4, top: 4, bottom: 4 })
        .onClick(() => {
          this.onOpenBots();
        });
      } else if (kind === 'recent') {
        Stack() {
          KettuIcon({ icon: 'filter', iconSize: 18, tint: this.palette.ink2 });
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor(this.store.selectedHostId !== null ? this.palette.subtle : Color.Transparent)
        .bindMenu(this.hostFilterMenu());
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: 20, right: 14 })
    .backgroundColor(this.palette.app);
  }

  private hostFilterMenu(): MenuElement[] {
    const items: MenuElement[] = [{
      value: (this.store.selectedHostId === null ? '✓ ' : '') + this.strings.allComputers,
      action: () => {
        this.store.selectedHostId = null;
      },
    }];
    this.store.hosts.forEach((host: HostSummary) => {
      items.push({
        value: (this.store.selectedHostId === host.id ? '✓ ' : '') + host.name,
        action: () => {
          this.store.selectedHostId = host.id;
        },
      });
    });
    return items;
  }

  private groupNodes(kind: string): HomeNode[] {
    const grouped = this.homeGroups();
    return kind === 'needs' ? grouped.needsYou : kind === 'running' ? grouped.running : grouped.recent;
  }

  private groupTitle(kind: string): string {
    return kind === 'needs' ? this.strings.sectionNeedsYou :
      kind === 'running' ? this.strings.sectionRunning : this.strings.sectionRecent;
  }

  @Builder
  private SessionGroup(kind: string) {
    if (this.groupNodes(kind).length > 0) {
      ListItemGroup({ header: this.SectionHeader(this.groupTitle(kind), this.groupNodes(kind).length, kind) }) {
        ForEach(this.groupNodes(kind), (node: HomeNode) => {
          ListItem() {
            if (node.kind === 'task') {
              HomeTaskNodeCard({
                store: this.store,
                node,
                palette: this.palette,
                strings: this.strings,
                isDark: this.isDark,
                nowMs: this.nowMs,
                onSelectSession: this.onSelectSession,
              });
            } else {
              HomeSessionNodeCard({
                store: this.store,
                node,
                palette: this.palette,
                strings: this.strings,
                isDark: this.isDark,
                nowMs: this.nowMs,
                onSelectSession: this.onSelectSession,
              });
            }
          }
        }, (node: HomeNode) => homeNodeKey(
          node,
          node.task !== undefined ? this.store.taskViews[`${node.hostId}/${node.task.id}`] : undefined
        ));
      }
    }
  }
}
