// The bar over the tabs while something waits for the user: whose requests, how many and their
// names. With nothing waiting it says what agents posted to look at.

import type { BotView, ScopedAgentInboxItem, TaskStepSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { NeedItem } from '../state/RequestStore';
import type { ThemePalette } from '../theme/Palette';
import { fillIn, homeWords } from '../theme/HomeWords';
import { TypeSize } from '../theme/Metrics';
import type { AppLanguage } from '../theme/Strings';
import { isLargestText, scaledFont } from '../theme/Typography';
import { AgentBubble } from './AgentMark';
import { BotAvatarView } from './BotAvatarView';
import { glassEdge, glassOptions, glassShadow } from './GlassParts';
import { KettuIcon } from './KettuIcon';
import { AskDot } from './ProjectIconMark';
import { needItemSummary } from './RequestCopy';
import { TaskMark } from './TaskRing';

/** Renders the leading source mark for a NeedItem (Bot origami avatar, TaskMark, or AgentBubble). */
@Component
export struct NeedSourceMark {
  @ObjectLink store: AppStore;
  @Prop item: NeedItem;
  @Prop markSize: number = 30;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop showAskDot: boolean = false;
  @Prop ringColor: string = '';
  /** Without the corner mark, where the words beside it say what waits. */
  @Prop bare: boolean = false;

  private matchedBot(): BotView | undefined {
    if (this.item.botId === undefined) return undefined;
    const homeId = this.item.botHomeHostId ?? this.item.hostId;
    return this.store.botById(homeId, this.item.botId) ??
      this.store.bots.find((b: BotView): boolean => b.id === this.item.botId);
  }

  private taskStatesKey(): string {
    const steps: TaskStepSummary[] = this.item.task?.steps ?? [];
    return steps.map((st: TaskStepSummary): string => st.state).join(',');
  }

  private botAvatarUrl(): string {
    const bot = this.matchedBot();
    if (bot === undefined) return '';
    return this.store.botAvatars[`${bot.hostId}/${bot.id}`] ?? '';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.matchedBot() !== undefined) {
        BotAvatarView({
          avatar: this.matchedBot()!.avatar,
          avatarSize: this.markSize,
          status: 'needs_you',
          fallbackName: this.matchedBot()!.name,
          ground: this.ringColor.length > 0 ? this.ringColor : this.palette.card,
          customImageUrl: this.botAvatarUrl(),
          palette: this.palette,
          isDark: this.isDark,
          quiet: true,
          showStatus: !this.bare,
          reduceMotion: this.store.reduceMotion,
        });
      } else if (this.item.kind === 'task' && this.item.task !== undefined) {
        TaskMark({
          statesKey: this.taskStatesKey(),
          ended: false,
          bubbleSize: this.markSize,
          bubbleColor: this.palette.subtle,
          okColor: this.palette.ok,
          foxColor: this.palette.attDot,
          amberColor: this.palette.warning,
          dangerColor: this.palette.danger,
          trackColor: this.palette.line,
          offColor: this.palette.subtle,
          reduceMotion: this.store.reduceMotion,
        });
      } else if (this.item.kind === 'routine_run') {
        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'routines', iconSize: Math.round(this.markSize * 0.56), tint: this.palette.fox });
        }
        .width(this.markSize)
        .height(this.markSize)
        .borderRadius(this.markSize / 2)
        .backgroundColor(this.palette.attTint);
      } else {
        AgentBubble({
          agentId: this.item.session?.agentId ?? (this.item.agentIds[0] ?? ''),
          agentName: this.item.session?.agentName ?? this.item.title,
          isDark: this.isDark,
          bubbleColor: this.palette.subtle,
          ink: this.palette.ink,
          bubbleSize: this.markSize,
        });
      }

      if (this.showAskDot) {
        AskDot({
          dotSize: 9,
          ringColor: this.ringColor.length > 0 ? this.ringColor : this.palette.card,
          palette: this.palette,
          reduceMotion: this.store.reduceMotion,
        })
          .position({ x: this.markSize - 7, y: -2 });
      }
    }
    .width(this.markSize)
    .height(this.markSize);
  }
}

const FACE: number = 25;
const MARK: number = 17;

@Component
export struct RequestBar {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  onOpenSheet: () => void = () => {};
  onOpenOverview: () => void = () => {};

  aboutToAppear(): void {
    this.store.refreshPendingAsks();
  }

  aboutToDisappear(): void {
    this.store.setRequestBarHeight(0);
  }

  private items(): NeedItem[] {
    return this.store.globalNeedItems();
  }

  private posted(): ScopedAgentInboxItem[] {
    return this.store.openAgentInboxItems().filter((m: ScopedAgentInboxItem): boolean => m.item.unread);
  }

  /** Up to three of those who ask, each once. */
  private faces(): NeedItem[] {
    const seen = new Set<string>();
    const out: NeedItem[] = [];
    const items = this.items();
    for (let i = 0; i < items.length && out.length < 3; i++) {
      const who = items[i].botId ?? items[i].session?.agentId ?? items[i].agentIds[0] ?? items[i].id;
      if (seen.has(who)) continue;
      seen.add(who);
      out.push(items[i]);
    }
    return out;
  }

  private nameOf(item: NeedItem): string {
    return item.botName !== undefined && item.botName.length > 0 ? item.botName : item.title;
  }

  private second(): string {
    const items = this.items();
    const comma = this.lang === 'zh-CN' ? '、' : ', ';
    if (items.length === 0) {
      return this.posted().map((m: ScopedAgentInboxItem): string => m.item.title).join(comma);
    }
    if (items.length > 1) return items.map((i: NeedItem): string => this.nameOf(i)).join(comma);
    const item = items[0];
    const ask = item.sessionId !== undefined ? this.store.pendingAsksBySession[item.sessionId] : undefined;
    const task = item.task !== undefined ? this.store.taskViewFor(item.hostId, item.task.id) : undefined;
    return `${this.nameOf(item)} · ${needItemSummary(item, ask, task, this.lang)}`;
  }

  private count(): string {
    return this.items().length > 0 ? fillIn(homeWords(this.lang).needYou, this.items().length)
      : fillIn(homeWords(this.lang).toLookAt, this.posted().length);
  }

  build() {
    if (this.items().length > 0 || this.posted().length > 0) {
      Row({ space: 10 }) {
        if (this.items().length === 0) {
          KettuIcon({ icon: 'overview', iconSize: 17, tint: this.palette.ink2 });
        } else {
          Row() {
            ForEach(this.faces(), (item: NeedItem, index: number) => {
              Stack({ alignContent: Alignment.Center }) {
                NeedSourceMark({
                  store: this.store, item, markSize: MARK, palette: this.palette, isDark: this.isDark, bare: true,
                });
              }
              .width(FACE)
              .height(FACE)
              .borderRadius(FACE / 2)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .margin({ left: index === 0 ? 0 : -7 });
            }, (item: NeedItem, index: number): string => `${index}/${item.id}`);
          }
        }
        Column() {
          Text(this.count())
            .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.items().length > 0 ? this.palette.att : this.palette.ink)
            .maxLines(1);
          if (!isLargestText(this.textSizeIndex)) {
            Text(this.second())
              .fontSize(scaledFont(TypeSize.small, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
        KettuIcon({
          icon: this.items().length > 0 ? 'chevron-up' : 'chevron-right', iconSize: 13, tint: this.palette.faint,
        });
      }
      .width('100%')
      .constraintSize({ minHeight: 50 })
      .padding({ left: 14, right: 14, top: 4, bottom: 4 })
      .borderRadius(25)
      .clip(true)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, glassOptions(this.palette, this.isDark))
      .border(glassEdge(this.palette, this.isDark))
      .shadow(glassShadow(this.isDark))
      .accessibilityGroup(true)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      // The layer it stands in lets touches through, so without this a long press reaches the row under it.
      .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 24 }))
        .animation({ duration: this.store.reduceMotion ? 0 : 220, curve: Curve.EaseOut }))
      .onAreaChange((_old: Area, next: Area): void => {
        this.store.setRequestBarHeight((typeof next.height === 'number' ? next.height : 0) + 8);
      })
      .onClick((): void => {
        if (this.items().length === 0) {
          this.onOpenOverview();
          return;
        }
        this.store.refreshPendingAsks();
        this.onOpenSheet();
      });
    } else {
      Column()
        .width(0)
        .height(0)
        .onAppear((): void => this.store.setRequestBarHeight(0));
    }
  }
}
