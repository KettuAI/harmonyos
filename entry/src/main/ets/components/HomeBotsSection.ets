// Horizontal scrolling Bots strip for Home screen, ported 1:1 from Kettu for iOS HomeBotsSection.swift:
// 54vp origami BotAvatarView tiles in locally saved drag order, corner overlays (AskDot, RunningCornerBadge,
// unread green check, waiting-host OS icon), long-press context menu, Edit-order controls, and + New Bot tile.

import {
  botTotalWaitingCount,
  homeBotOrderId,
  isBotIdleEligible,
  isBotPrivate,
  orderHomeBots,
} from '@kettu/kit';
import type { BotChannelView, BotView, Routine } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { botV2Strings } from '../theme/BotV2Strings';
import { projectStrings } from '../theme/ProjectStrings';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { BotAvatarView } from './BotAvatarView';
import { HostIcon } from './HostIcon';
import { IdleBotsCleanupSheet } from './IdleBotsCleanupSheet';
import { KettuIcon } from './KettuIcon';
import { AskDot, RunningCornerBadge } from './ProjectIconMark';

@Component
export struct HomeBotsSection {
  @ObjectLink store: AppStore;
  @Prop editing: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State idleSheetOpen: boolean = false;
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenBotAction: (hostId: string, botId: string, action: 'new_chat' | 'tasks' | 'settings') => void = () => {};
  onCreateBot: () => void = () => {};
  onSeeAllBots: () => void = () => {};

  private scopedBots(): BotView[] {
    const scope = this.store.selectedHostId;
    const filtered = scope === null
      ? this.store.bots
      : this.store.bots.filter((b: BotView): boolean => b.hostId === scope);
    return orderHomeBots(filtered, this.store.homeBotOrder);
  }

  private visibleKeys(): string[] {
    return this.scopedBots().map((b: BotView): string => homeBotOrderId(b.hostId, b.id));
  }

  private botWaitingCount(bot: BotView): number {
    return Math.max(botTotalWaitingCount(bot), this.store.waitingBotWorkCount(bot.id));
  }

  private idleEligibleBots(): BotView[] {
    const now = Date.now();
    return this.scopedBots().filter((b: BotView): boolean => {
      if (!this.store.isHostConnected(b.hostId)) return false;
      const hasRoutine = this.store.routines.some((r: Routine): boolean =>
        r.hostId === b.hostId && r.botId === b.id && r.enabled);
      const isDefaultCh = this.store.botChannels.some((c: BotChannelView): boolean =>
        c.hostId === b.hostId && c.config.defaultBotId === b.id);
      return isBotIdleEligible(b, now, hasRoutine, isDefaultCh);
    });
  }

  @Builder
  private IdleCleanupSheetBuilder() {
    IdleBotsCleanupSheet({
      store: this.store,
      idleBots: this.idleEligibleBots(),
      palette: this.palette,
      lang: this.lang,
      isDark: this.isDark,
      onDismiss: (): void => { this.idleSheetOpen = false; },
      onOpenBot: (hId: string, bId: string): void => this.onOpenBot(hId, bId),
    });
  }

  private botWaitingHostPlatform(bot: BotView): string {
    const items = this.store.waitingBotWorkItems([bot]);
    if (items.length === 0) return '';
    const targetId = items[0].targetHostId;
    if (targetId === bot.hostId) return '';
    return this.store.hostById(targetId)?.platform ?? '';
  }

  private botAvatarUrl(bot: BotView): string {
    return this.store.botAvatars[`${bot.hostId}/${bot.id}`] ?? '';
  }

  private botIsOfflineOrPaused(bot: BotView): boolean {
    return bot.paused || !this.store.isHostConnected(bot.hostId);
  }

  private async togglePause(bot: BotView): Promise<void> {
    try {
      await this.store.setBotPaused(bot.hostId, bot.id, !bot.paused);
    } catch {
      // Errors surface via host connectivity or store status.
    }
  }

  @Builder
  private BotContextMenu(bot: BotView) {
    Menu() {
      MenuItem({ content: projectStrings(this.lang).openBot })
        .onClick((): void => this.onOpenBot(bot.hostId, bot.id));
      MenuItem({ content: projectStrings(this.lang).newChat })
        .onClick((): void => this.onOpenBotAction(bot.hostId, bot.id, 'new_chat'));
      MenuItem({ content: projectStrings(this.lang).tasks })
        .onClick((): void => this.onOpenBotAction(bot.hostId, bot.id, 'tasks'));
      MenuItem({ content: bot.paused ? projectStrings(this.lang).resume : projectStrings(this.lang).pause })
        .onClick((): void => { void this.togglePause(bot); });
      MenuItem({ content: projectStrings(this.lang).botSettings })
        .onClick((): void => this.onOpenBotAction(bot.hostId, bot.id, 'settings'));
    }
  }

  @Builder
  private BotTile(bot: BotView, index: number, total: number) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        BotAvatarView({
          avatar: bot.avatar,
          avatarSize: 54,
          status: bot.paused ? 'paused' : bot.status,
          fallbackName: bot.name,
          ground: this.palette.app,
          customImageUrl: this.botAvatarUrl(bot),
          palette: this.palette,
          isDark: this.isDark,
          quiet: true,
          reduceMotion: this.store.reduceMotion,
          ownerTab: 0,
        })
          .opacity(this.botIsOfflineOrPaused(bot) ? 0.5 : 1);

        // Top-trailing AskDot when waiting, or unread dot when unread
        if (this.botWaitingCount(bot) > 0) {
          AskDot({
            dotSize: 12,
            ringColor: this.palette.app,
            palette: this.palette,
            reduceMotion: this.store.reduceMotion,
          })
            .position({ x: 44, y: -2 });
        } else if (bot.unread === true) {
          Column()
            .width(10)
            .height(10)
            .borderRadius(5)
            .backgroundColor(this.palette.control)
            .border({ width: 1.5, color: this.palette.app })
            .position({ x: 45, y: -1 });
        }

        // Top-leading private lock micro-badge when Bot is private
        if (isBotPrivate(bot)) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'lock', iconSize: 9, tint: this.palette.ink2 });
          }
          .width(16)
          .height(16)
          .borderRadius(8)
          .backgroundColor(this.palette.raised)
          .border({ width: 1.2, color: this.palette.app })
          .position({ x: -2, y: -2 });
        }

        // Bottom-trailing corner overlay: waiting-host OS badge, running TurnDots, or ready green check
        if (this.botWaitingHostPlatform(bot).length > 0) {
          Stack({ alignContent: Alignment.Center }) {
            HostIcon({
              platform: this.botWaitingHostPlatform(bot),
              iconSize: 10,
              tint: this.palette.ink,
            });
          }
          .width(18)
          .height(18)
          .borderRadius(9)
          .backgroundColor(this.palette.raised)
          .border({ width: 1.5, color: this.palette.app })
          .position({ x: 38, y: 38 });
        } else if (bot.status === 'running' && !bot.paused) {
          RunningCornerBadge({
            palette: this.palette,
            ringColor: this.palette.app,
            reduceMotion: this.store.reduceMotion,
          })
            .position({ x: 38, y: 40 });
        } else if (bot.activeCount > 0 && !bot.paused && this.botWaitingCount(bot) === 0) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'check', iconSize: 9, tint: '#FFFFFF' });
          }
          .width(16)
          .height(16)
          .borderRadius(8)
          .backgroundColor(this.palette.ok)
          .border({ width: 1.5, color: this.palette.app })
          .position({ x: 40, y: 40 });
        }
      }
      .width(54)
      .height(54);

      Text(bot.name)
        .fontSize(scaledFont(12, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.botIsOfflineOrPaused(bot) ? this.palette.ink3 : this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .width(66);

      if (this.editing && total > 1) {
        Row({ space: 6 }) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'chevron-left', iconSize: 11, tint: index > 0 ? this.palette.ink2 : this.palette.faint });
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(this.palette.subtle)
          .enabled(index > 0)
          .onClick((): void => {
            this.store.moveHomeBot(homeBotOrderId(bot.hostId, bot.id), -1, this.visibleKeys());
          });

          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'chevron-right', iconSize: 11, tint: index < total - 1 ? this.palette.ink2 : this.palette.faint });
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(this.palette.subtle)
          .enabled(index < total - 1)
          .onClick((): void => {
            this.store.moveHomeBot(homeBotOrderId(bot.hostId, bot.id), 1, this.visibleKeys());
          });
        }
      }
    }
    .width(68)
    .alignItems(HorizontalAlign.Center)
    .onClick((): void => {
      if (!this.editing) this.onOpenBot(bot.hostId, bot.id);
    })
    .bindContextMenu((): void => { this.BotContextMenu(bot); }, ResponseType.LongPress);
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
      .border({ width: 1.2, style: BorderStyle.Dashed, color: this.palette.lineStrong });

      Text(projectStrings(this.lang).newBot)
        .fontSize(scaledFont(12, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .maxLines(1)
        .textAlign(TextAlign.Center)
        .width(66);
    }
    .width(68)
    .alignItems(HorizontalAlign.Center)
    .onClick((): void => this.onCreateBot());
  }

  build() {
    Column({ space: 10 }) {
      // Section header
      Row({ space: 8 }) {
        Text(projectStrings(this.lang).botsTitle)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3);

        if (this.scopedBots().length > 0) {
          Text(String(this.scopedBots().length))
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontColor(this.palette.faint);
        }

        Blank();

        if (!this.editing && this.store.hosts.length > 0) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'plus', iconSize: 14, tint: this.palette.ink2 });
          }
          .width(26)
          .height(26)
          .borderRadius(13)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => this.onCreateBot());
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18 })
      .alignItems(VerticalAlign.Center);

      // Horizontal scrolling tiles
      Scroll() {
        Row({ space: 10 }) {
          ForEach(this.scopedBots(), (bot: BotView, idx: number) => {
            this.BotTile(bot, idx, this.scopedBots().length);
          }, (bot: BotView): string => `${homeBotOrderId(bot.hostId, bot.id)}:${bot.status}:${bot.paused ? 1 : 0}:${bot.needsYouCount}:${bot.activeCount}:${this.editing ? 1 : 0}`);

          if (!this.editing && this.store.hosts.length > 0) {
            this.NewBotTile();
          }
        }
        .padding({ left: 16, right: 16, top: 4, bottom: 4 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%');

      // 30-day idle Bots cleanup banner
      if (!this.editing && this.idleEligibleBots().length > 0) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'clock', iconSize: 14, tint: this.palette.ink2 });
          Text(this.idleEligibleBots().length === 1
            ? botV2Strings(this.lang).idleBannerOne.replace('{name}', this.idleEligibleBots()[0].name)
            : botV2Strings(this.lang).idleBannerMany.replace('{n}', String(this.idleEligibleBots().length)))
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Text(botV2Strings(this.lang).reviewAction)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control);
        }
        .width('100%')
        .padding({ left: 13, right: 13, top: 9, bottom: 9 })
        .margin({ left: 16, right: 16 })
        .backgroundColor(this.palette.card)
        .borderRadius(12)
        .border({ width: 0.5, color: this.palette.line })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => { this.idleSheetOpen = true; });
      }
    }
    .width('100%')
    .bindSheet($$this.idleSheetOpen, this.IdleCleanupSheetBuilder, {
      height: SheetSize.MEDIUM,
      dragBar: true,
      showClose: false,
      backgroundColor: this.palette.card,
    });
  }
}
