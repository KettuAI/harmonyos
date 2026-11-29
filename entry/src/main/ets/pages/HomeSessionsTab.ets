// Multi-computer Sessions Inbox matching Kettu for iOS HomeView ("Needs you" first).

import { groupInboxSessions } from '@kettu/kit';
import type { HostSummary, SessionSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { FoxBadge } from '../components/FoxMark';
import { SessionRow } from '../components/SessionRow';

@Component
export struct HomeSessionsTab {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onSelectSession: (sessionId: string) => void = () => {};
  onOpenHosts: () => void = () => {};
  onOpenSettings: () => void = () => {};

  build() {
    Column({ space: 0 }) {
      // Top navigation bar
      Row({ space: 10 }) {
        FoxBadge({ badgeSize: 30, palette: this.palette });
        Text(this.strings.tabSessions)
          .fontSize(scaledFont(20, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .layoutWeight(1);

        Button(this.strings.navHosts)
          .height(32)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .backgroundColor(this.palette.subtle)
          .borderRadius(999)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.onOpenHosts();
          });

        Button(this.strings.navSettings)
          .height(32)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .backgroundColor(this.palette.subtle)
          .borderRadius(999)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.onOpenSettings();
          });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 10 });

      if (this.store.demoMode) {
        Row({ space: 8 }) {
          Circle().width(7).height(7).foregroundColor(this.palette.fox);
          Text(this.strings.demoBanner)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.att);
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        .backgroundColor(this.palette.attTint);
      }

      // Search box
      TextInput({ placeholder: this.strings.searchPlaceholder, text: this.store.searchQuery })
        .height(38)
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(this.palette.subtle)
        .borderRadius(12)
        .margin({ left: 16, right: 16, top: 8, bottom: 8 })
        .padding({ left: 12, right: 12 })
        .onChange((val: string) => {
          this.store.searchQuery = val;
        });

      // Host filter chips
      Scroll() {
        Row({ space: 8 }) {
          Text(this.strings.allComputers)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(this.store.selectedHostId === null ? 600 : FontWeight.Normal)
            .fontColor(this.store.selectedHostId === null ? this.palette.primaryInk : this.palette.ink2)
            .backgroundColor(
              this.store.selectedHostId === null ? this.palette.primaryBg : this.palette.subtle
            )
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(999)
            .onClick(() => {
              this.store.selectedHostId = null;
            });

          ForEach(this.store.hosts, (host: HostSummary) => {
            Row({ space: 6 }) {
              Circle()
                .width(6)
                .height(6)
                .foregroundColor(host.connection === 'offline' ? this.palette.faint : this.palette.online);
              Text(host.name)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(
                  this.store.selectedHostId === host.id ? 600 : FontWeight.Normal
                )
                .fontColor(
                  this.store.selectedHostId === host.id ? this.palette.primaryInk : this.palette.ink2
                );
            }
            .backgroundColor(
              this.store.selectedHostId === host.id ? this.palette.primaryBg : this.palette.subtle
            )
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(999)
            .onClick(() => {
              this.store.selectedHostId = host.id;
            });
          }, (host: HostSummary) => host.id);
        }
        .padding({ left: 16, right: 16, bottom: 8 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%');

      // Grouped session list
      this.InboxList();
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }

  @Builder
  private InboxList() {
    Scroll() {
      Column({ space: 10 }) {
        if (this.store.sessions.length === 0) {
          Column({ space: 8 }) {
            Text(this.strings.emptyInboxTitle)
              .fontSize(scaledFont(16, this.store.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink);
            Text(this.strings.emptyInboxSubtitle)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .padding({ top: 64, left: 24, right: 24 })
          .alignItems(HorizontalAlign.Center);
        } else {
          this.SectionBlock(
            this.strings.sectionNeedsYou,
            groupInboxSessions(this.store.sessions, this.store.selectedHostId, this.store.searchQuery).needsYou,
            this.palette.att
          );
          this.SectionBlock(
            this.strings.sectionRunning,
            groupInboxSessions(this.store.sessions, this.store.selectedHostId, this.store.searchQuery).running,
            this.palette.control
          );
          this.SectionBlock(
            this.strings.sectionRecent,
            groupInboxSessions(this.store.sessions, this.store.selectedHostId, this.store.searchQuery).recent,
            this.palette.ink3
          );
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 4, bottom: 24 });
    }
    .layoutWeight(1)
    .width('100%');
  }

  @Builder
  private SectionBlock(title: string, items: SessionSummary[], titleColor: string) {
    if (items.length > 0) {
      Column({ space: 8 }) {
        Row({ space: 6 }) {
          Text(title)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(600)
            .fontColor(titleColor);
          Text(`${items.length}`)
            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
            .fontColor(this.palette.faint);
        }
        .width('100%')
        .padding({ left: 4, top: 6 });

        ForEach(items, (item: SessionSummary) => {
          SessionRow({
            session: item,
            palette: this.palette,
            textSizeIndex: this.store.textSizeIndex,
            selected: this.store.activeSessionId === item.id,
            onOpen: (sessionId: string) => {
              this.onSelectSession(sessionId);
            },
          });
        }, (item: SessionSummary) => `${item.id}-${item.updatedAt}-${item.pendingRequestCount}`);
      }
      .width('100%');
    }
  }
}
