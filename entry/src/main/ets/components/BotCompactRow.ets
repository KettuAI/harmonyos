// Compact 66vp flat Bot contact row shared by HomeBotsSection and BotsTabView —
// 1:1 port of Kettu for iOS HomeBotsSection.swift BotCompactRow.

import {
  botActiveChannels,
  botManagedProjectsSummary,
  botSortTimestamp,
  buildPinMenuModel,
} from '@kettu/kit';
import type { BotChannelView, BotStatus, BotView, PinMenuModel } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { botPauseActionKey } from '../state/BotActionFeedback';
import type { ThemePalette } from '../theme/Palette';
import { pinStrings } from '../theme/PinStrings';
import type { KettuStrings } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import { scaledFont } from '../theme/Typography';
import { formatRelativeClock } from '../pages/HomeSessionsTab';
import { BotAvatarView } from './BotAvatarView';
import { BotChannelMicroTag, botContactSubtitle } from './BotBadges';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

@Component
export struct BotCompactRow {
  @ObjectLink store: AppStore;
  @Prop bot: BotView;
  @Prop showFolderIcon: boolean = true;
  @Prop showEditActions: boolean = false;
  @Prop isPinned: boolean = false;
  @Prop showPinAction: boolean = false;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop ownerTab: number = -1;
  onOpen: () => void = () => {};
  onEdit: () => void = () => {};
  onEditProjects: () => void = () => {};
  onTogglePin: () => void = () => {};

  private hostName(): string {
    return this.store.hostById(this.bot.hostId)?.name ?? this.bot.hostId;
  }

  private hostConnected(): boolean {
    return this.store.isHostConnected(this.bot.hostId);
  }

  private activeChannels(): BotChannelView[] {
    return botActiveChannels(this.bot, this.store.botChannels);
  }

  private needsCount(): number {
    return Math.max(this.bot.needsYouCount, this.store.waitingBotWorkCount(this.bot.id));
  }

  private avatarStatus(): BotStatus {
    return this.needsCount() > 0 ? 'needs_you' : this.bot.status;
  }

  private avatarUrl(): string {
    return this.store.botAvatarUrl(this.bot.hostId, this.bot.id);
  }

  private pinMenuModel(): PinMenuModel {
    return buildPinMenuModel({
      kind: 'bot',
      currentScope: this.store.effectiveBotPinScope(this.bot.hostId, this.bot.id),
      showComputerPlace: this.store.showsComputerPinPlace(),
      supportsSidebarPins: this.store.hostSupportsSidebarPins(this.bot.hostId),
      hostName: this.hostName(),
      pinnable: true,
    });
  }

  private pinMenuOpensPlaces(): boolean {
    const m = this.pinMenuModel();
    return !m.singlePlace || (!m.showUnpin && m.options.length === 1 && m.options[0].disabled);
  }

  @Builder
  private ContextMenu() {
    Menu() {
      if (this.showPinAction) {
        if (this.pinMenuOpensPlaces()) {
          MenuItem({
            content: pinStrings(this.strings.language).pinAction,
            labelInfo: '›',
          })
            .onClick((): void => this.onTogglePin());
        } else {
          MenuItem({
            content: this.pinMenuModel().showUnpin
              ? pinStrings(this.strings.language).unpinAction
              : pinStrings(this.strings.language).pinAction,
          })
            .onClick((): void => this.onTogglePin());
        }
      }
      MenuItem({
        content: this.bot.paused
          ? botStrings(this.strings.language).resumeBot
          : botStrings(this.strings.language).pauseBot,
      })
        .enabled(this.hostConnected() && !this.store.isBotActionBusy(botPauseActionKey(this.bot.hostId, this.bot.id)))
        .onClick((): void => {
          void this.store.toggleBotPausedAction(this.bot.hostId, this.bot.id, !this.bot.paused, this.strings.language);
        });
      if (this.showEditActions) {
        MenuItem({ content: botStrings(this.strings.language).managedProjects })
          .enabled(this.hostConnected())
          .onClick((): void => this.onEditProjects());
        MenuItem({ content: botStrings(this.strings.language).editBot })
          .enabled(this.hostConnected())
          .onClick((): void => this.onEdit());
      }
    }
  }

  build() {
    Row({ space: 12 }) {
      BotAvatarView({
        avatar: this.bot.avatar,
        avatarSize: 44,
        status: this.avatarStatus(),
        fallbackName: this.bot.name,
        ground: this.palette.app,
        showReadyDot: this.activeChannels().some((c: BotChannelView): boolean => c.state === 'connected') &&
          !this.bot.paused && this.hostConnected(),
        customImageUrl: this.avatarUrl(),
        palette: this.palette,
        isDark: this.isDark,
        reduceMotion: this.store.reduceMotion,
        ownerTab: this.ownerTab,
      });

      Column({ space: 2.5 }) {
        // Line 1: Name + up to 2 micro channel tags + relative time
        Row({ space: 6 }) {
          Text(this.bot.name)
            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);

          if (this.isPinned) {
            KettuIcon({ icon: 'pin', iconSize: 11, tint: this.palette.faint });
          }

          ForEach(this.activeChannels().slice(0, 2), (ch: BotChannelView) => {
            BotChannelMicroTag({
              channel: ch,
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
            });
          }, (ch: BotChannelView): string => `${ch.hostId}/${ch.channelKey}:${ch.state}`);

          Blank();

          if (botSortTimestamp(this.bot) > 0) {
            Text(formatRelativeClock(botSortTimestamp(this.bot), this.strings))
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.faint)
              .maxLines(1);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        // Line 2: Status subtitle + approval red badge or working indicator
        Row({ space: 8 }) {
          Text() {
            if (botContactSubtitle(this.bot, this.store.requestsForBot(this.bot.hostId, this.bot.id), this.strings.language).prefix !== null) {
              Span(`[${botContactSubtitle(this.bot, this.store.requestsForBot(this.bot.hostId, this.bot.id), this.strings.language).prefix}] `)
                .fontWeight(FontWeight.Medium)
                .fontColor(botContactSubtitle(this.bot, this.store.requestsForBot(this.bot.hostId, this.bot.id), this.strings.language).attention
                  ? this.palette.att : this.palette.ink2);
            }
            Span(botContactSubtitle(this.bot, this.store.requestsForBot(this.bot.hostId, this.bot.id), this.strings.language).text)
              .fontColor(this.palette.ink3);
          }
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

          if (this.needsCount() > 0) {
            Text(`${this.needsCount()}`)
              .fontSize(scaledFont(11.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
              .padding({ left: 6, right: 6 })
              .constraintSize({ minWidth: 20, minHeight: 20 })
              .textAlign(TextAlign.Center)
              .backgroundColor(this.palette.dangerStrong)
              .borderRadius(999);
          } else if (this.bot.activeCount > 0 || this.bot.status === 'running') {
            TurnDots({
              phase: 'chase',
              color: this.palette.fox,
              dotGridSize: 12,
              reduceMotion: this.store.reduceMotion,
            });
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        // Line 3: Host + managed projects scope
        Row({ space: 5 }) {
          Text(this.hostName())
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.faint)
            .maxLines(1);
          Text('·')
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.faint);
          if (this.showFolderIcon &&
              !botManagedProjectsSummary(this.bot, this.hostName(), botStrings(this.strings.language).anyProject).isAny) {
            KettuIcon({ icon: 'folder', iconSize: 11, tint: this.palette.folder });
          }
          Text(botManagedProjectsSummary(this.bot, this.hostName(), botStrings(this.strings.language).anyProject).projectsText)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.faint)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 0.5 });
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .constraintSize({ minHeight: 66 })
    .padding({ left: 20, right: 20, top: 10, bottom: 10 })
    .backgroundColor(this.palette.app)
    .opacity(!this.hostConnected() ? 0.52 : (this.bot.paused ? 0.72 : 1))
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
    })
    .onClick((): void => this.onOpen())
    .bindContextMenu(this.ContextMenu, ResponseType.LongPress);
  }
}
