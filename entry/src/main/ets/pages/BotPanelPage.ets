// Unified deskForm BotPanelPage — 1:1 port of Kettu for iOS BotPanelView.swift (PRs #139, #142):
// Single focused section per pushed route ('tasks' | 'memory' | 'space') with NO redundant top
// segmented switcher, unified palette.desk ground, contextual trailing action + Settings gear,
// and store.botAppear / store.botDisappear visibility sync.

import type { BotView } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import { botV2Strings } from '../theme/BotV2Strings';
import type { BotPanelTab, BotSettingsTab } from '../theme/BotV2Strings';
import { scaledFont } from '../theme/Typography';
import { BotMemoryView } from '../components/BotMemoryView';
import { BotSpaceView } from '../components/BotSpaceView';
import { BotTasksView } from '../components/BotTasksView';
import { KettuIcon } from '../components/KettuIcon';

let botPanelScreenSeq: number = 0;

@Component
export struct BotPanelPage {
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop botId: string;
  @Prop tab: BotPanelTab = 'tasks';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;

  onBack: () => void = () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onOpenChat: (hostId: string, botId: string, chatId: string) => void = () => {};
  onOpenWorkRecord: (hostId: string, botId: string) => void = () => {};
  onOpenSettings: (hostId: string, botId: string, tab: BotSettingsTab) => void = () => {};
  onOpenHostMemory: (hostId: string) => void = () => {};

  @State memoryAddTrigger: number = 0;
  @State spaceUploadTrigger: number = 0;
  private screenId: string = '';

  aboutToAppear(): void {
    botPanelScreenSeq += 1;
    this.screenId = `bot-panel-${botPanelScreenSeq}`;
    this.store.botAppear(this.hostId, this.screenId, this.botId);
  }

  aboutToDisappear(): void {
    if (this.screenId.length > 0) {
      this.store.botDisappear(this.hostId, this.screenId);
    }
  }

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private liveBot(): BotView | undefined {
    return this.store.botById(this.hostId, this.botId);
  }

  private sectionTitle(): string {
    const s = botV2Strings(this.lang());
    if (this.tab === 'memory') return s.memory;
    if (this.tab === 'space') return s.space;
    return s.tasks;
  }

  build() {
    Column({ space: 0 }) {
      // Single focused top bar (NO redundant segmented switcher!)
      Row({ space: 10 }) {
        Button() {
          KettuIcon({ icon: 'back', iconSize: 19, tint: this.palette.ink });
        }
        .type(ButtonType.Circle)
        .width(38)
        .height(38)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .onClick((): void => this.onBack());

        Column({ space: 1 }) {
          Text(this.sectionTitle())
            .fontSize(scaledFont(16.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1);
          if (this.liveBot() !== undefined) {
            Text(this.liveBot()!.name)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1);
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);

        // Contextual trailing action
        if (this.liveBot() !== undefined) {
          if (this.tab === 'tasks') {
            Button() {
              KettuIcon({ icon: 'doc', iconSize: 17, tint: this.palette.ink });
            }
            .type(ButtonType.Circle)
            .width(36)
            .height(36)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .onClick((): void => this.onOpenWorkRecord(this.hostId, this.botId));
          } else if (this.tab === 'memory') {
            Button() {
              KettuIcon({ icon: 'plus', iconSize: 18, tint: this.palette.ink });
            }
            .type(ButtonType.Circle)
            .width(36)
            .height(36)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .enabled(this.store.isHostConnected(this.hostId))
            .onClick((): void => { this.memoryAddTrigger += 1; });
          } else if (this.tab === 'space') {
            Button() {
              KettuIcon({ icon: 'upload', iconSize: 16, tint: this.palette.ink });
            }
            .type(ButtonType.Circle)
            .width(36)
            .height(36)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .enabled(this.store.isHostConnected(this.hostId))
            .onClick((): void => { this.spaceUploadTrigger += 1; });
          }

          Button() {
            KettuIcon({ icon: 'settings', iconSize: 17, tint: this.palette.ink });
          }
          .type(ButtonType.Circle)
          .width(36)
          .height(36)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .onClick((): void => this.onOpenSettings(this.hostId, this.botId, 'brain'));
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: Math.max(10, this.topInset + 6), bottom: 8 })
      .alignItems(VerticalAlign.Center);

      if (this.liveBot() === undefined) {
        Column({ space: 8 }) {
          KettuIcon({ icon: 'bot', iconSize: 36, tint: this.palette.ink3 });
          Text(botStrings(this.lang()).botNotFound)
            .fontSize(scaledFont(17, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center);
      } else if (this.tab === 'tasks') {
        Column() {
          BotTasksView({
            store: this.store,
            hostId: this.hostId,
            bot: this.liveBot()!,
            palette: this.palette,
            lang: this.lang(),
            isDark: this.isDark,
            onOpenSession: (fid: string): void => this.onOpenSession(fid),
            onOpenChat: (hId: string, bId: string, cId: string): void => this.onOpenChat(hId, bId, cId),
            onOpenWorkRecord: (hId: string, bId: string): void => this.onOpenWorkRecord(hId, bId),
          });
        }
        .layoutWeight(1)
        .width('100%');
      } else if (this.tab === 'memory') {
        Column() {
          BotMemoryView({
            store: this.store,
            hostId: this.hostId,
            bot: this.liveBot()!,
            addTrigger: this.memoryAddTrigger,
            palette: this.palette,
            lang: this.lang(),
            isDark: this.isDark,
            onOpenHostMemory: (hId: string): void => this.onOpenHostMemory(hId),
          });
        }
        .layoutWeight(1)
        .width('100%');
      } else {
        Column() {
          BotSpaceView({
            store: this.store,
            hostId: this.hostId,
            bot: this.liveBot()!,
            uploadTrigger: this.spaceUploadTrigger,
            palette: this.palette,
            lang: this.lang(),
            isDark: this.isDark,
          });
        }
        .layoutWeight(1)
        .width('100%');
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
