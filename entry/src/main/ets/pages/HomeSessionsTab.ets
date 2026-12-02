// Sessions home ported from Kettu for Android HomeScreen: greeting header, Bots card and the
// Needs you / Running / Recent groups with sticky section headers. Scrolling reports to the shell
// so the floating dock can fold away while reading and come back at the top.

import { groupInboxSessions } from '@kettu/kit';
import type { BotView, HostSummary, SessionSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { AgentBubble } from '../components/AgentMark';
import { BotCompactRow } from '../components/BotCompactRow';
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
  private scroller: ListScroller = new ListScroller();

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
    const grouped = groupInboxSessions(this.store.sessions, this.store.selectedHostId, '', this.store.subSessionIndex());
    if (grouped.needsYou.length + grouped.running.length + grouped.recent.length === 0) {
      return strings.homeNoSessions;
    }
    const parts: string[] = [];
    if (grouped.needsYou.length > 0) {
      parts.push(fmt(strings.homeNeedYou, grouped.needsYou.length));
    }
    if (grouped.running.length > 0) {
      parts.push(fmt(strings.homeRunning, grouped.running.length));
    }
    const ready = grouped.recent.filter((s: SessionSummary) => s.unread).length;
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

  private groupItems(kind: string): SessionSummary[] {
    const inbox = groupInboxSessions(this.store.sessions, this.store.selectedHostId, '', this.store.subSessionIndex());
    return kind === 'needs' ? inbox.needsYou : kind === 'running' ? inbox.running : inbox.recent;
  }

  private activeSubagentCount(sessionId: string): number {
    const stats = this.store.subSessionStats(sessionId);
    return stats !== undefined ? stats.running + stats.waiting : 0;
  }

  private subSessionStateKey(sessionId: string): string {
    const stats = this.store.subSessionStats(sessionId);
    return stats !== undefined ? `${stats.total}:${stats.running}:${stats.waiting}` : '0';
  }

  private groupTitle(kind: string): string {
    return kind === 'needs' ? this.strings.sectionNeedsYou :
      kind === 'running' ? this.strings.sectionRunning : this.strings.sectionRecent;
  }

  @Builder
  private SessionGroup(kind: string) {
    if (this.groupItems(kind).length > 0) {
      ListItemGroup({ header: this.SectionHeader(this.groupTitle(kind), this.groupItems(kind).length, kind) }) {
        ForEach(this.groupItems(kind), (item: SessionSummary) => {
          ListItem() {
            this.SessionRow(item);
          }
        }, (item: SessionSummary) => `${item.id}-${item.updatedAt}-${item.phase}-${item.unread}-${this.subSessionStateKey(item.id)}`);
      }
    }
  }

  @Builder
  private LeadingMark(session: SessionSummary) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (session.phase === 'error') {
        Stack() {
          KettuIcon({ icon: 'alert', iconSize: 15, tint: this.palette.dangerStrong });
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(this.palette.dangerTint);
      } else {
        AgentBubble({
          agentId: session.agentId,
          agentName: session.agentName,
          isDark: this.isDark,
          bubbleColor: this.palette.subtle,
          ink: this.palette.ink,
          bubbleSize: 34,
        });
      }
      if (session.phase === 'needs_you' || session.pendingRequestCount > 0 ||
        (this.store.subSessionStats(session.id)?.waiting ?? 0) > 0) {
        Column()
          .width(10)
          .height(10)
          .borderRadius(10 / 2)
          .backgroundColor(this.palette.attDot)
          .border({ width: 2, color: this.palette.app })
          .offset({ x: 2, y: 2 });
      } else if (session.phase === 'running' || (this.store.subSessionStats(session.id)?.running ?? 0) > 0) {
        // Android TypingDotsCapsule, compact.
        Row({ space: 2 }) {
          Column().width(3).height(3).borderRadius(3 / 2).backgroundColor(this.palette.ink2);
          Column().width(3).height(3).borderRadius(3 / 2).backgroundColor(this.palette.ink2);
          Column().width(3).height(3).borderRadius(3 / 2).backgroundColor(this.palette.ink2);
        }
        .padding({ left: 4, right: 4, top: 3, bottom: 3 })
        .borderRadius(999)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .offset({ x: 5, y: 3 });
      }
    }
  }

  @Builder
  private SessionRow(session: SessionSummary) {
    Row() {
      this.LeadingMark(session);

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(session.title)
            .fontSize(scaledFont(16.5, this.store.textSizeIndex))
            .fontWeight(session.unread ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .wordBreak(WordBreak.BREAK_ALL)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          if (this.activeSubagentCount(session.id) > 0) {
            Row({ space: 3 }) {
              KettuIcon({ icon: 'bot', iconSize: 12, tint: this.palette.ink3 });
              Text(`${this.activeSubagentCount(session.id)}`)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink2);
            }
            .padding({ left: 5, right: 6, top: 2, bottom: 2 })
            .borderRadius(999)
            .backgroundColor(this.palette.subtle);
          }
          if (session.pinned === true) {
            KettuIcon({ icon: 'pin', iconSize: 12, tint: this.palette.faint });
          }
          if (session.unread) {
            Column().width(7).height(7).borderRadius(7 / 2).backgroundColor(this.palette.control);
          }
          Text(formatRelativeClock(session.updatedAt, this.strings))
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1);
        }
        .width('100%');

        if (session.needsYouReason !== undefined && session.needsYouReason.length > 0) {
          Text(session.needsYouReason)
            .fontSize(scaledFont(KettuType.facts.size + 0.5, this.store.textSizeIndex))
            .fontColor(this.palette.att)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        } else {
          Row({ space: 10 }) {
            Row({ space: 4 }) {
              KettuIcon({
                icon: session.projectName.length > 0 ? 'folder' : 'chat',
                iconSize: 13,
                tint: this.palette.ink3,
              });
              Text(session.projectName.length > 0 ? session.projectName : this.strings.homeNoProject)
                .fontSize(scaledFont(KettuType.facts.size + 0.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .flexShrink(1);
            if (session.branch !== undefined && session.branch.length > 0) {
              Row({ space: 3 }) {
                KettuIcon({ icon: 'branch', iconSize: 13, tint: this.palette.ink3 });
                Text(session.branch)
                  .fontSize(scaledFont(KettuType.facts.size + 0.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
              .flexShrink(1);
            }
            if (session.diffStat !== undefined) {
              Row({ space: 3 }) {
                Text(`+${session.diffStat.added}`)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.added);
                Text(`-${session.diffStat.removed}`)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.removed);
              }
            }
          }
          .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 });
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 20, right: 20, top: 11, bottom: 11 })
    .backgroundColor(this.store.activeSessionId === session.id ? this.palette.selected : this.palette.app)
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
    })
    .onClick(() => {
      this.onSelectSession(session.id);
    });
  }
}
