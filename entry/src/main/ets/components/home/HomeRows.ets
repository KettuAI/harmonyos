// The rows of Home's list: a Bot and its chats, a project, the sessions under it, a Bot's folded
// work sessions, and what stands there while there is nothing yet. A row draws plain values and
// is made again through its key; only what moves is watched.

import type { BotChat, BotView, HomeBotItem, HomeNode, HomeProjectRowModel, HomeRowEnd } from '@kettu/kit';
import { homeNodeTitle } from '@kettu/kit';
import { HomeSize, Motion, TypeSize } from '../../theme/Metrics';
import { fillIn } from '../../theme/HomeWords';
import { BotAvatarView } from '../BotAvatarView';
import { KettuIcon } from '../KettuIcon';
import { ProjectIconMark } from '../ProjectIconMark';
import { TaskRing } from '../TaskRing';
import { AgentGlyph, BotWorkMark, HomeRowEndView } from './HomeParts';
import type { HomeLook } from './HomeLook';

/** The computer's name gives way before the title does, down to this much of it. */
const PLACE_LEAST: number = 56;

/**
 * The most a title takes beside a computer's name and `others`, what else stands on the line. A row
 * shares a shortage out over all that may shrink, which would cut a short title for a point or two.
 */
function titleMost(place: string, others: number): string {
  return place.length > 0 ? `calc(100% - ${PLACE_LEAST + others}vp)` : '100%';
}

/** Shortly before the system lifts a row that is held. */
const PRESS_ENDS_MS: number = 300;

/** A row's ground: the wash of the one open beside the list, inset from the edges. */
@Component
export struct HomeRowGround {
  @Prop selected: boolean = false;
  leading: number = HomeSize.edge;
  minHeight: number = HomeSize.row;
  dim: boolean = false;
  look: HomeLook | undefined = undefined;
  /** A long press lifts it with a menu, by which time the press is over and leaves no fill on what is lifted. */
  lifts: boolean = false;
  onTap: () => void = () => {};
  @BuilderParam content: () => void = this.Nothing;
  @State private held: boolean = false;
  private heldTimer: number = -1;

  aboutToDisappear(): void {
    clearTimeout(this.heldTimer);
  }

  private touched(event: TouchEvent): void {
    if (!this.lifts) return;
    if (event.type === TouchType.Down) {
      clearTimeout(this.heldTimer);
      this.held = false;
      this.heldTimer = setTimeout((): void => { this.held = true; }, PRESS_ENDS_MS);
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      clearTimeout(this.heldTimer);
      this.held = false;
    }
  }

  @Builder
  Nothing() {
  }

  build() {
    Row() {
      Row() {
        this.content();
      }
      .width('100%')
      .constraintSize({ minHeight: this.minHeight })
      .padding({ left: this.leading - HomeSize.selectedInset, right: HomeSize.edge - HomeSize.selectedInset })
      .borderRadius(HomeSize.selectedRadius)
      .backgroundColor(this.selected ? this.look!.palette.selected : Color.Transparent)
      .grayscale(this.dim ? 1 : 0)
      .opacity(this.dim ? HomeSize.dimmed : 1);
    }
    .width('100%')
    .padding({ left: HomeSize.selectedInset, right: HomeSize.selectedInset })
    .stateStyles({
      normal: {
        .backgroundColor(Color.Transparent)
      },
      pressed: {
        .backgroundColor(this.held ? Color.Transparent : this.look!.palette.hover)
      },
    })
    .onTouch((event: TouchEvent): void => this.touched(event))
    .onClick((): void => this.onTap());
  }
}

/** The chevron that turns as a row opens. */
@Component
export struct FoldChevron {
  @Prop open: boolean = false;
  chevronSize: number = 13;
  boxWidth: number = HomeSize.endMark;
  color: string = '';
  reduceMotion: boolean = false;

  build() {
    Row() {
      KettuIcon({ icon: 'chevron-right', iconSize: this.chevronSize, tint: this.color });
    }
    .width(this.boxWidth)
    .justifyContent(FlexAlign.Center)
    .rotate({ angle: this.open ? 90 : 0 })
    .animation({ duration: this.reduceMotion ? 0 : Motion.fold, curve: Curve.EaseOut });
  }
}

/** A Bot. A tap opens its main chat; its chats, when it has several, open under it. */
@Component
export struct HomeBotRow {
  item: HomeBotItem | undefined = undefined;
  image: string = '';
  /** In the flat list, the computer it lives on. */
  place: string = '';
  chats: number = 0;
  end: HomeRowEnd = { kind: 'none' };
  endText: string = '';
  live: boolean = true;
  dim: boolean = false;
  look: HomeLook | undefined = undefined;
  @Prop selected: boolean = false;
  @Prop open: boolean = false;
  onTap: () => void = () => {};
  onToggleChats: () => void = () => {};

  private bot(): BotView {
    return this.item!.bot;
  }

  private word(): string {
    const words = this.look!.words;
    switch (this.item!.line.state) {
      case 'waits': return words.needsYou;
      case 'runs': return words.working;
      case 'done': return words.done;
      case 'paused': return words.paused;
      default: return '';
    }
  }

  @Builder
  private Content() {
    Row({ space: 12 }) {
      BotAvatarView({
        avatar: this.bot().avatar,
        avatarSize: HomeSize.face,
        status: this.item!.line.state === 'waits' ? 'needs_you' : this.item!.line.state === 'runs' ? 'running'
          : this.item!.line.state === 'paused' ? 'paused' : 'idle',
        unread: this.bot().unread === true,
        isPrivate: this.bot().collab?.isPrivate === true,
        offline: this.dim,
        showStatus: false,
        fallbackName: this.bot().name,
        ground: this.look!.palette.app,
        customImageUrl: this.image,
        palette: this.look!.palette,
        isDark: this.look!.isDark,
        reduceMotion: this.look!.reduceMotion || !this.live,
        ownerTab: 0,
      });
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Row({ space: 6 }) {
            Text(this.bot().name)
              .fontSize(this.look!.font(TypeSize.title))
              .fontWeight(600)
              .fontColor(this.look!.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .wordBreak(WordBreak.BREAK_ALL)
              .constraintSize({ maxWidth: titleMost(this.place, 27) })
              .flexShrink(this.place.length > 0 ? 0 : 1);
            AgentGlyph({ agentId: this.bot().agentId, glyphSize: 15, look: this.look });
            if (this.place.length > 0) {
              Text(this.place)
                .fontSize(this.look!.font(TypeSize.facts))
                .fontColor(this.look!.palette.faint)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .wordBreak(WordBreak.BREAK_ALL)
                .constraintSize({ minWidth: PLACE_LEAST })
                .flexShrink(1);
            }
          }
          .layoutWeight(1);
          HomeRowEndView({ end: this.end, text: this.endText, live: this.live, look: this.look });
        }
        .width('100%');
        if (this.word().length > 0 || this.item!.line.text.length > 0 || this.chats > 1) {
          Row({ space: 5 }) {
            if (this.word().length > 0) {
              Text(this.word())
                .fontSize(this.look!.font(TypeSize.detail))
                .fontWeight(600)
                .fontColor(this.item!.line.state === 'waits' ? this.look!.palette.att : this.look!.palette.ink)
                .maxLines(1)
                .flexShrink(0);
            }
            Text(this.item!.line.text)
              .fontSize(this.look!.font(TypeSize.detail))
              .fontColor(this.look!.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .wordBreak(WordBreak.BREAK_ALL)
              .layoutWeight(1);
            if (this.chats > 1) {
              // The room the chats' button takes, which stands over the row.
              Row().width(this.look!.font(84)).height(1).flexShrink(0);
            }
          }
          .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%');
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      HomeRowGround({
        lifts: true,
        selected: this.selected, minHeight: HomeSize.bot, dim: this.dim, look: this.look,
        onTap: (): void => this.onTap(),
        content: (): void => {
          this.Content();
        },
      });
      if (this.chats > 1) {
        Row({ space: 1 }) {
          Text(fillIn(this.look!.words.chats, this.chats))
            .fontSize(this.look!.font(TypeSize.detail))
            .fontColor(this.look!.palette.ink3)
            .maxLines(1);
          FoldChevron({
            open: this.open, chevronSize: 12, boxWidth: 16, color: this.look!.palette.ink3,
            reduceMotion: this.look!.reduceMotion,
          });
        }
        .height(38)
        .padding({ left: 12, right: HomeSize.edge })
        .opacity(this.dim ? HomeSize.dimmed : 1)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => this.onToggleChats());
      }
    }
    .width('100%');
  }
}

/** The channel a chat comes from, or a chat. */
function chatIcon(chat: BotChat, main: boolean): string {
  if (main) return 'home';
  if (chat.kind !== 'channel' || chat.channel === undefined) return 'chat';
  const key = chat.channel.channelKey.toLowerCase();
  if (key.includes('telegram')) return 'telegram';
  if (key.includes('discord')) return 'discord';
  if (key.includes('slack')) return 'slack';
  if (key.includes('wechat') || key.includes('weixin')) return 'wechat';
  return 'message';
}

/** One of a Bot's chats, under it. */
@Component
export struct HomeBotChatRow {
  chat: BotChat | undefined = undefined;
  main: boolean = false;
  title: string = '';
  end: HomeRowEnd = { kind: 'none' };
  endText: string = '';
  live: boolean = true;
  dim: boolean = false;
  look: HomeLook | undefined = undefined;
  @Prop selected: boolean = false;
  onTap: () => void = () => {};

  @Builder
  private Content() {
    Row({ space: 9 }) {
      Row() {
        KettuIcon({ icon: chatIcon(this.chat!, this.main), iconSize: 17, tint: this.look!.palette.ink2 });
      }
      .width(20)
      .justifyContent(FlexAlign.Center);
      Text(this.main ? this.look!.words.mainChat : this.title)
        .fontSize(this.look!.font(TypeSize.row))
        .fontColor(this.look!.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_ALL)
        .layoutWeight(1);
      HomeRowEndView({ end: this.end, text: this.endText, live: this.live, look: this.look });
    }
    .width('100%');
  }

  build() {
    HomeRowGround({
      selected: this.selected, leading: HomeSize.chat, dim: this.dim, look: this.look,
      onTap: (): void => this.onTap(),
      content: (): void => {
        this.Content();
      },
    });
  }
}

@Component
export struct HomeProjectMark {
  item: HomeProjectRowModel | undefined = undefined;
  repo: boolean = false;
  look: HomeLook | undefined = undefined;

  build() {
    Row() {
      if (this.item!.project !== undefined) {
        ProjectIconMark({
          icon: this.item!.project!.icon, markSize: 23, fallbackKind: 'folder', repo: this.repo,
          palette: this.look!.palette,
        });
      } else {
        KettuIcon({ icon: 'folder', iconSize: 20, tint: this.look!.palette.ink2 });
      }
    }
    .width(HomeSize.mark)
    .height(HomeSize.mark)
    .justifyContent(FlexAlign.Center);
  }
}

/**
 * A project: its folder, its name, what goes on in it while it is folded, and the chevron. A tap
 * unfolds its sessions; one without any opens its page.
 */
@Component
export struct HomeProjectRow {
  item: HomeProjectRowModel | undefined = undefined;
  repo: boolean = false;
  /** In the flat list, the computer it is on. */
  place: string = '';
  end: HomeRowEnd = { kind: 'none' };
  endText: string = '';
  live: boolean = true;
  dim: boolean = false;
  look: HomeLook | undefined = undefined;
  @Prop open: boolean = false;
  onTap: () => void = () => {};

  @Builder
  private Content() {
    Row({ space: 10 }) {
      HomeProjectMark({ item: this.item, repo: this.repo, look: this.look });
      Row({ space: 10 }) {
        Text(this.item!.project !== undefined ? this.item!.project!.name : this.look!.words.noProject)
          .fontSize(this.look!.font(TypeSize.title))
          .fontColor(this.look!.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .constraintSize({ maxWidth: titleMost(this.place, this.item!.project?.pinnedAt !== undefined ? 32 : 10) })
          .flexShrink(this.place.length > 0 ? 0 : 1);
        if (this.item!.project?.pinnedAt !== undefined) {
          KettuIcon({ icon: 'pin', iconSize: 12, tint: this.look!.palette.faint });
        }
        if (this.place.length > 0) {
          Text(this.place)
            .fontSize(this.look!.font(TypeSize.detail))
            .fontColor(this.look!.palette.faint)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL)
            .constraintSize({ minWidth: PLACE_LEAST })
            .flexShrink(1);
        }
      }
      .layoutWeight(1);
      if (!this.open) {
        HomeRowEndView({ end: this.end, text: this.endText, live: this.live, look: this.look });
      }
      FoldChevron({ open: this.open, color: this.look!.palette.faint, reduceMotion: this.look!.reduceMotion });
    }
    .width('100%');
  }

  build() {
    HomeRowGround({
      lifts: true,
      dim: this.dim, look: this.look, onTap: (): void => this.onTap(),
      content: (): void => {
        this.Content();
      },
    });
  }
}

/** What a session's or a task's row says: its mark, its title and where it stands. */
@Component
export struct HomeNodeLabel {
  node: HomeNode | undefined = undefined;
  /** Stands under nothing, such as in Pinned, so its mark lines up with a project's. */
  top: boolean = false;
  /** Under its Bot's row, where the agent says more than the Bot again. */
  underBot: boolean = false;
  bot: BotView | undefined = undefined;
  botImage: string = '';
  /** In a list of several computers' rows, the one it is on. */
  computer: string = '';
  muted: boolean = false;
  end: HomeRowEnd = { kind: 'none' };
  endText: string = '';
  live: boolean = true;
  look: HomeLook | undefined = undefined;

  private agentSize(): number {
    if (this.top) return 18;
    const id = this.node!.session?.agentId ?? '';
    return id.includes('codex') ? 18 : id.includes('gemini') ? 16 : 17;
  }

  private steps(): string {
    const steps = this.node!.task?.steps ?? [];
    const states: string[] = [];
    for (let i = 0; i < steps.length; i++) states.push(steps[i].state);
    return states.join(',');
  }

  build() {
    Row({ space: this.top ? 10 : 9 }) {
      Row() {
        if (this.node!.task !== undefined) {
          TaskRing({
            statesKey: this.steps(),
            ended: this.node!.task!.status === 'dropped' || this.node!.task!.status === 'cancelled',
            ringSize: 17,
            strokeWidth: 2.2,
            okColor: this.look!.palette.ok,
            foxColor: this.look!.palette.attDot,
            amberColor: this.look!.palette.warning,
            dangerColor: this.look!.palette.dangerStrong,
            trackColor: this.look!.palette.track,
            offColor: this.look!.palette.subtle,
            reduceMotion: this.look!.reduceMotion || !this.live,
          });
        } else if (this.node!.session?.origin === 'bot_work' && !this.underBot) {
          BotWorkMark({ bot: this.bot, image: this.botImage, look: this.look })
            .accessibilityText(fillIn(this.look!.words.fromBot,
              this.node!.session?.bot?.botName ?? this.look!.words.aBot));
        } else {
          AgentGlyph({ agentId: this.node!.session?.agentId ?? '', glyphSize: this.agentSize(), look: this.look });
        }
      }
      .width(this.top ? HomeSize.mark : 18)
      .justifyContent(FlexAlign.Center);
      Row({ space: this.top ? 10 : 9 }) {
        Text(homeNodeTitle(this.node!).length > 0 ? homeNodeTitle(this.node!) : this.look!.words.newSession)
          .fontSize(this.look!.font(TypeSize.row))
          .fontColor(this.look!.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .constraintSize({ maxWidth: titleMost(this.computer, this.muted ? 26 : 7) })
          .flexShrink(this.computer.length > 0 ? 0 : 1);
        if (this.computer.length > 0) {
          Text(this.computer)
            .fontSize(this.look!.font(TypeSize.detail))
            .fontColor(this.look!.palette.faint)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL)
            .constraintSize({ minWidth: PLACE_LEAST })
            .flexShrink(1)
            .margin({ left: -3 });
        }
        if (this.muted) {
          KettuIcon({ icon: 'bell-off', iconSize: 13, tint: this.look!.palette.faint })
            .margin({ left: -3 })
            .accessibilityText(this.look!.words.muted);
        }
      }
      .layoutWeight(1);
      HomeRowEndView({ end: this.end, text: this.endText, live: this.live, look: this.look });
    }
    .width('100%');
  }
}

/**
 * A Bot's work sessions in a project as one row: the Bot, how many there are and, while it is
 * folded, the state that matters most. A tap shows them under it.
 */
@Component
export struct HomeBotWorkRow {
  bot: BotView | undefined = undefined;
  botImage: string = '';
  name: string = '';
  count: number = 0;
  end: HomeRowEnd = { kind: 'none' };
  endText: string = '';
  live: boolean = true;
  dim: boolean = false;
  leading: number = HomeSize.session;
  look: HomeLook | undefined = undefined;
  @Prop selected: boolean = false;
  @Prop open: boolean = false;
  onTap: () => void = () => {};

  @Builder
  private Content() {
    Row({ space: 9 }) {
      Row() {
        BotWorkMark({ bot: this.bot, image: this.botImage, look: this.look });
      }
      .width(18)
      .justifyContent(FlexAlign.Center);
      Row({ space: 9 }) {
        Text(this.name)
          .fontSize(this.look!.font(TypeSize.row))
          .fontColor(this.look!.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .flexShrink(1);
        Text(`${this.count}`)
          .fontSize(this.look!.font(TypeSize.detail))
          .fontColor(this.look!.palette.ink3)
          .margin({ left: -3 })
          .accessibilityText(fillIn(this.look!.words.sessionsCount, this.count));
      }
      .layoutWeight(1);
      if (!this.open) {
        HomeRowEndView({ end: this.end, text: this.endText, live: this.live, look: this.look });
      }
      FoldChevron({ open: this.open, color: this.look!.palette.faint, reduceMotion: this.look!.reduceMotion });
    }
    .width('100%');
  }

  build() {
    HomeRowGround({
      lifts: true,
      selected: this.selected, leading: this.leading, dim: this.dim, look: this.look,
      onTap: (): void => this.onTap(),
      content: (): void => {
        this.Content();
      },
    });
  }
}

/** The way to the sessions a long project leaves out here. */
@Component
export struct HomeMoreRow {
  count: number = 0;
  dim: boolean = false;
  look: HomeLook | undefined = undefined;
  onTap: () => void = () => {};

  @Builder
  private Content() {
    Row({ space: 9 }) {
      Row() {
        KettuIcon({ icon: 'more', iconSize: 17, tint: this.look!.palette.ink3 });
      }
      .width(18)
      .justifyContent(FlexAlign.Center);
      Text(fillIn(this.look!.words.allCount, this.count))
        .fontSize(this.look!.font(TypeSize.row))
        .fontColor(this.look!.palette.ink3)
        .maxLines(1)
        .layoutWeight(1);
      FoldChevron({ color: this.look!.palette.faint, reduceMotion: true });
    }
    .width('100%');
  }

  build() {
    HomeRowGround({
      leading: HomeSize.session, dim: this.dim, look: this.look, onTap: (): void => this.onTap(),
      content: (): void => {
        this.Content();
      },
    });
  }
}

/** Where the first Bot of a computer is made. */
@Component
export struct HomeFirstBotRow {
  look: HomeLook | undefined = undefined;
  onTap: () => void = () => {};

  @Builder
  private Content() {
    Row({ space: 12 }) {
      BotAvatarView({
        avatar: { kind: 'preset', preset: 'fox', palette: 'fox' },
        avatarSize: HomeSize.face,
        showStatus: false,
        ground: this.look!.palette.app,
        palette: this.look!.palette,
        isDark: this.look!.isDark,
        reduceMotion: this.look!.reduceMotion,
        ownerTab: 0,
      });
      Column({ space: 2 }) {
        Text(this.look!.words.firstBot)
          .fontSize(this.look!.font(TypeSize.title))
          .fontWeight(600)
          .fontColor(this.look!.palette.ink)
          .maxLines(1);
        Text(this.look!.words.firstBotNote)
          .fontSize(this.look!.font(TypeSize.detail))
          .fontColor(this.look!.palette.ink2)
          .maxLines(1);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
      KettuIcon({ icon: 'plus', iconSize: 17, tint: this.look!.palette.control });
    }
    .width('100%');
  }

  build() {
    HomeRowGround({
      minHeight: HomeSize.bot, look: this.look, onTap: (): void => this.onTap(),
      content: (): void => {
        this.Content();
      },
    });
  }
}

/** Where the first project of a computer is opened. */
@Component
export struct HomeFirstProjectRow {
  look: HomeLook | undefined = undefined;
  onTap: () => void = () => {};

  @Builder
  private Content() {
    Row({ space: 10 }) {
      Row() {
        KettuIcon({ icon: 'folder-add', iconSize: 20, tint: this.look!.palette.ink2 });
      }
      .width(HomeSize.mark)
      .justifyContent(FlexAlign.Center);
      Text(this.look!.words.firstProject)
        .fontSize(this.look!.font(TypeSize.title))
        .fontColor(this.look!.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_ALL)
        .layoutWeight(1);
      KettuIcon({ icon: 'plus', iconSize: 17, tint: this.look!.palette.control });
    }
    .width('100%');
  }

  build() {
    HomeRowGround({
      look: this.look, onTap: (): void => this.onTap(),
      content: (): void => {
        this.Content();
      },
    });
  }
}

/** The list's shape while a computer sends it the first time. */
@Component
export struct HomeLoading {
  look: HomeLook | undefined = undefined;

  @Builder
  private Bar(barWidth: number) {
    Row().width(barWidth).height(11).borderRadius(5.5).backgroundColor(this.look!.palette.subtle);
  }

  build() {
    Column() {
      ForEach([0, 1], () => {
        Row({ space: 12 }) {
          Row()
            .width(HomeSize.face).height(HomeSize.face).borderRadius(13)
            .backgroundColor(this.look!.palette.subtle);
          Column({ space: 8 }) {
            this.Bar(110);
            this.Bar(210);
          }
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .height(HomeSize.bot)
        .padding({ left: HomeSize.edge, right: HomeSize.edge });
      }, (index: number): string => `bot${index}`);
      ForEach([150, 230, 200, 120, 170], (barWidth: number, index: number) => {
        Row({ space: 10 }) {
          Row().width(20).height(20).borderRadius(6).backgroundColor(this.look!.palette.subtle);
          this.Bar(barWidth);
        }
        .width('100%')
        .height(HomeSize.row)
        .padding({ left: index === 1 || index === 2 ? HomeSize.session : HomeSize.edge, right: HomeSize.edge });
      }, (barWidth: number): string => `bar${barWidth}`);
    }
    .width('100%')
    .accessibilityLevel('no-hide-descendants');
  }
}
