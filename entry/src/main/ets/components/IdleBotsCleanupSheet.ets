// The Bots nobody has used for a month: delete some, or keep them all.

import { botLastWorkTimestamp } from '@kettu/kit';
import type { BotView } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { relativeTimeText } from '../theme/BotV2Strings';
import { fillIn, homeWords } from '../theme/HomeWords';
import type { HomeWords } from '../theme/HomeWords';
import { DrawerSize, Motion, TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { BotAvatarView } from './BotAvatarView';
import { Drawer, DrawerBar } from './Drawer';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

@Component
export struct IdleBotsCleanupSheet {
  @ObjectLink store: AppStore;
  /** The Bots that were idle when it opened; one deleted meanwhile leaves the list by itself. */
  idleBots: BotView[] = [];
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  onDismiss: () => void = () => {};
  @State private open: boolean = true;
  @State private pulledUp: boolean = false;
  @State private chosen: string[] = [];
  @State private working: boolean = false;

  aboutToAppear(): void {
    this.chosen = this.idleBots.map((b: BotView): string => this.botKey(b));
  }

  private botKey(bot: BotView): string {
    return `${bot.hostId}/${bot.id}`;
  }

  private words(): HomeWords {
    return homeWords(this.lang);
  }

  private bots(): BotView[] {
    return this.idleBots.filter((b: BotView): boolean => this.store.botById(b.hostId, b.id) !== undefined);
  }

  private picked(): BotView[] {
    return this.bots().filter((b: BotView): boolean => this.chosen.includes(this.botKey(b)));
  }

  private toggle(bot: BotView): void {
    if (this.working) return;
    const key = this.botKey(bot);
    this.chosen = this.chosen.includes(key)
      ? this.chosen.filter((id: string): boolean => id !== key) : this.chosen.concat([key]);
  }

  private facts(bot: BotView): string {
    const last = botLastWorkTimestamp(bot);
    const active = last === undefined ? this.words().neverActive
      : fillIn(this.words().lastActive, relativeTimeText(last, this.lang));
    return `${this.store.hostById(bot.hostId)?.name ?? ''} · ${active}`;
  }

  private putAway(): void {
    if (!this.open) return;
    this.open = false;
    setTimeout((): void => this.onDismiss(), this.store.reduceMotion ? Motion.reduced : Motion.drawerClose);
  }

  private failed(error: Error): void {
    this.getUIContext().showAlertDialog({
      title: this.words().cleanFailed,
      message: error.message,
      confirm: { value: this.words().close, action: (): void => {} },
    });
  }

  private async deletePicked(): Promise<void> {
    const targets = this.picked();
    if (this.working || targets.length === 0) return;
    this.working = true;
    try {
      for (let i = 0; i < targets.length; i++) await this.store.deleteBot(targets[i].hostId, targets[i].id, true);
      this.putAway();
    } catch (err) {
      this.failed(err as Error);
    }
    this.working = false;
  }

  private async keepAll(): Promise<void> {
    if (this.working) return;
    this.working = true;
    const bots = this.bots();
    const hosts = Array.from(new Set<string>(bots.map((b: BotView): string => b.hostId)));
    try {
      for (let i = 0; i < hosts.length; i++) {
        await this.store.dismissIdleBots(hosts[i],
          bots.filter((b: BotView): boolean => b.hostId === hosts[i]).map((b: BotView): string => b.id));
      }
      this.putAway();
    } catch (err) {
      this.failed(err as Error);
    }
    this.working = false;
  }

  @Builder
  private Bot(bot: BotView, index: number) {
    Column() {
      if (index > 0) Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 47 });
      Row({ space: 12 }) {
        KettuIcon({
          icon: this.chosen.includes(this.botKey(bot)) ? 'check-circle' : 'circle', iconSize: 19,
          tint: this.chosen.includes(this.botKey(bot)) ? this.palette.danger : this.palette.ink3,
        });
        BotAvatarView({
          avatar: bot.avatar,
          avatarSize: 36,
          isPrivate: bot.collab?.isPrivate === true,
          fallbackName: bot.name,
          ground: this.palette.card,
          customImageUrl: this.store.botAvatars[this.botKey(bot)] ?? '',
          palette: this.palette,
          isDark: this.isDark,
          quiet: true,
          reduceMotion: this.store.reduceMotion,
        });
        Column({ space: 2 }) {
          Text(bot.name)
            .fontSize(scaledFont(TypeSize.detail, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL);
          Text(this.facts(bot))
            .fontSize(scaledFont(TypeSize.facts, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .padding({ left: 16, right: 16, top: 8, bottom: 8 });
    }
    .width('100%')
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.CHECKBOX)
    .accessibilityChecked(this.chosen.includes(this.botKey(bot)))
    .onClick((): void => this.toggle(bot));
  }

  @Builder
  private Note(text: string) {
    Text(text)
      .fontSize(scaledFont(TypeSize.facts, this.store.textSizeIndex))
      .fontColor(this.palette.ink3)
      .width('100%')
      .padding({ left: 32, right: 32, top: 8, bottom: 8 });
  }

  @Builder
  private Body() {
    Column() {
      DrawerBar({
        title: this.words().cleanIdle, closeLabel: this.words().close, palette: this.palette, isDark: this.isDark,
        textSizeIndex: this.store.textSizeIndex, onClose: (): void => this.putAway(),
      });
      this.Note(this.words().idleHead);
      Column() {
        ForEach(this.bots(), (bot: BotView, index: number) => {
          this.Bot(bot, index);
        }, (bot: BotView, index: number): string => `${index}/${this.botKey(bot)}/${this.isDark}`);
      }
      .borderRadius(DrawerSize.groupRadius)
      .clip(true)
      .backgroundColor(this.palette.card)
      .margin({ left: 16, right: 16 });
      this.Note(this.words().idleNote);

      Column() {
        Row() {
          if (this.working) {
            TurnDots({
              phase: 'chase', color: this.palette.danger, dotGridSize: 14, reduceMotion: this.store.reduceMotion,
            });
          } else {
            Text(this.picked().length === 1 ? this.words().deleteIdleOne
              : fillIn(this.words().deleteIdle, this.picked().length))
              .fontSize(scaledFont(TypeSize.row, this.store.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.danger)
              .maxLines(1);
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 50 })
        .justifyContent(FlexAlign.Center)
        .opacity(this.picked().length === 0 ? 0.4 : 1)
        .enabled(this.picked().length > 0 && !this.working)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => { void this.deletePicked(); });
        Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 16 });
        Row() {
          Text(this.words().keepAllIdle)
            .fontSize(scaledFont(TypeSize.row, this.store.textSizeIndex))
            .fontColor(this.palette.control)
            .maxLines(1);
        }
        .width('100%')
        .constraintSize({ minHeight: 50 })
        .justifyContent(FlexAlign.Center)
        .enabled(!this.working)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => { void this.keepAll(); });
      }
      .borderRadius(DrawerSize.groupRadius)
      .clip(true)
      .backgroundColor(this.palette.card)
      .margin({ left: 16, right: 16, top: 12, bottom: 16 });
    }
    .width('100%');
  }

  build() {
    Drawer({
      open: this.open, pulledUp: this.pulledUp, palette: this.palette, isDark: this.isDark,
      reduceMotion: this.store.reduceMotion, closeLabel: this.words().close,
      onPutAway: (): void => this.putAway(),
      content: (): void => {
        this.Body();
      },
    });
  }
}
