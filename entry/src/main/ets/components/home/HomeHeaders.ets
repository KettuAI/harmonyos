// The headings of Home's list, the lines that stand above it, and Home before a computer is paired.

import type { HostSummary } from '@kettu/kit';
import { HomeSize, TypeSize } from '../../theme/Metrics';
import { fillIn } from '../../theme/HomeWords';
import { ComputerDot, hostNeedsKettuUpdate } from '../HostWay';
import { HostIcon } from '../HostIcon';
import { KettuButton } from '../KettuControls';
import { KettuIcon } from '../KettuIcon';
import { popContextOptions, popMenuOptions, PopMenu } from '../PopMenu';
import type { PopEntry } from '../PopMenu';
import { TurnDots } from '../TurnDots';
import { FoldChevron } from './HomeRows';
import type { HomeLook } from './HomeLook';
import { WaitDot } from './HomeParts';

/** The plus at a heading's end, with a menu, or at once what it does when there is one choice. */
@Component
export struct HeadingPlus {
  look: HomeLook | undefined = undefined;
  label: string = '';
  buttonHeight: number = HomeSize.row;
  entries: () => PopEntry[] = (): PopEntry[] => [];
  /** Taken in place of the menu. */
  only: (() => void) | undefined = undefined;

  @Builder
  private Menu() {
    PopMenu({
      entries: this.entries, palette: this.look!.palette, isDark: this.look!.isDark,
      textSizeIndex: this.look!.textSizeIndex,
    });
  }

  @Builder
  private Plus() {
    Row() {
      KettuIcon({ icon: 'plus', iconSize: 17, tint: this.look!.palette.ink3 });
    }
    .width(44)
    .height(this.buttonHeight)
    .justifyContent(FlexAlign.Center)
    .accessibilityText(this.label)
    .accessibilityRole(AccessibilityRoleType.BUTTON);
  }

  build() {
    Row() {
      if (this.only !== undefined) {
        Row() {
          this.Plus();
        }
        .onClick((): void => this.only!());
      } else {
        Row() {
          this.Plus();
        }
        .bindMenu(this.Menu, popMenuOptions(this.look!.palette, this.look!.isDark));
      }
    }
    .margin({ right: -13 });
  }
}

/**
 * A computer's heading, which stays at the top while its rows scroll. A tap folds the computer
 * away, and then it says what waits and what runs there.
 */
@Component
export struct HomeComputerHeader {
  host: HostSummary | undefined = undefined;
  /** How it is reached, in the fewest words. */
  way: string = '';
  away: boolean = false;
  connected: boolean = false;
  busy: boolean = false;
  first: boolean = false;
  waiting: number = 0;
  running: number = 0;
  look: HomeLook | undefined = undefined;
  @Prop folded: boolean = false;
  onToggle: () => void = () => {};
  add: () => PopEntry[] = (): PopEntry[] => [];
  menu: () => PopEntry[] = (): PopEntry[] => [];

  @Builder
  private Menu() {
    PopMenu({
      entries: this.menu, palette: this.look!.palette, isDark: this.look!.isDark,
      textSizeIndex: this.look!.textSizeIndex,
    });
  }

  @Builder
  private Counts() {
    Row({ space: 5 }) {
      if (this.waiting > 0) {
        WaitDot({ color: this.look!.palette.attDot });
        Text(`${this.waiting}`).fontSize(this.look!.font(TypeSize.detail)).fontColor(this.look!.palette.ink2);
      }
      if (this.running > 0) {
        Row() {
          TurnDots({
            color: this.connected ? this.look!.palette.attDot : this.look!.palette.faint, dotGridSize: 14,
            reduceMotion: this.look!.reduceMotion || !this.connected,
          });
        }
        .width(HomeSize.endMark)
        .justifyContent(FlexAlign.Center)
        .margin({ left: this.waiting > 0 ? 6 : 0 });
        Text(`${this.running}`).fontSize(this.look!.font(TypeSize.detail)).fontColor(this.look!.palette.ink2);
      }
    }
    .margin({ right: 6 })
    .flexShrink(0);
  }

  @Builder
  private Way() {
    Row({ space: 5 }) {
      if (this.busy) {
        LoadingProgress().width(14).height(14).color(this.look!.palette.ink3);
      } else if (!this.away || hostNeedsKettuUpdate(this.host!)) {
        ComputerDot({ host: this.host!, palette: this.look!.palette, dotSize: 6 });
      }
      Text(this.way)
        .fontSize(this.look!.font(TypeSize.detail))
        .fontColor(hostNeedsKettuUpdate(this.host!) ? this.look!.palette.warning : this.look!.palette.ink3)
        .maxLines(1);
    }
    .flexShrink(0);
  }

  build() {
    Column() {
      if (!this.first) {
        Divider()
          .strokeWidth(0.5)
          .color(this.look!.palette.line)
          .margin({ left: HomeSize.edge, right: HomeSize.edge, bottom: 5.5 });
      }
      Row() {
        Row({ space: 10 }) {
          Row() {
            HostIcon({
              platform: this.host!.platform, iconSize: 18,
              tint: this.away ? this.look!.palette.ink3 : this.look!.palette.ink,
            });
          }
          .width(HomeSize.mark)
          .justifyContent(FlexAlign.Center);
          Text(this.host!.name)
            .fontSize(this.look!.font(TypeSize.row))
            .fontWeight(600)
            .fontColor(this.away ? this.look!.palette.ink3 : this.look!.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL)
            .layoutWeight(1);
          if (this.folded) {
            this.Counts();
            FoldChevron({ color: this.look!.palette.faint, reduceMotion: true });
          } else {
            this.Way();
          }
        }
        .layoutWeight(1)
        .constraintSize({ minHeight: HomeSize.row })
        .accessibilityGroup(true)
        .onClick((): void => this.onToggle());
        if (!this.folded && this.connected) {
          HeadingPlus({
            look: this.look, label: fillIn(this.look!.words.addTo, this.host!.name),
            entries: (): PopEntry[] => this.add(),
          });
        }
      }
      .width('100%')
      .padding({ left: HomeSize.edge, right: HomeSize.edge });
    }
    .width('100%')
    .backgroundColor(this.look!.palette.app)
    .bindContextMenu(this.Menu, ResponseType.LongPress, popContextOptions(this.look!.palette, this.look!.isDark));
  }
}

/** The heading of the pinned sessions. */
@Component
export struct HomePinnedHeader {
  look: HomeLook | undefined = undefined;

  build() {
    Row({ space: 10 }) {
      Row() {
        KettuIcon({ icon: 'pin', iconSize: 18, tint: this.look!.palette.ink });
      }
      .width(HomeSize.mark)
      .justifyContent(FlexAlign.Center);
      Text(this.look!.words.pinned)
        .fontSize(this.look!.font(TypeSize.row))
        .fontWeight(600)
        .fontColor(this.look!.palette.ink)
        .maxLines(1);
    }
    .width('100%')
    .constraintSize({ minHeight: HomeSize.row })
    .padding({ left: HomeSize.edge, right: HomeSize.edge })
    .backgroundColor(this.look!.palette.app);
  }
}

/** A part's heading in a list without computer headings, such as Bots or Projects. */
@Component
export struct HomePartHeader {
  title: string = '';
  look: HomeLook | undefined = undefined;
  /** The computers something can be added on. */
  hosts: HostSummary[] = [];
  onAdd: (hostId: string) => void = () => {};
  entries: () => PopEntry[] = (): PopEntry[] => [];

  build() {
    Row({ space: 8 }) {
      Text(this.title)
        .fontSize(this.look!.font(TypeSize.detail))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.look!.palette.ink3)
        .maxLines(1)
        .layoutWeight(1);
      if (this.hosts.length > 0) {
        HeadingPlus({
          look: this.look, label: this.look!.words.add, buttonHeight: HomeSize.part,
          entries: (): PopEntry[] => this.entries(),
          only: this.hosts.length === 1 ? (): void => this.onAdd(this.hosts[0].id) : undefined,
        });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: HomeSize.part })
    .padding({ left: HomeSize.edge, right: HomeSize.edge })
    .backgroundColor(this.look!.palette.app);
  }
}

/** A line above the list that says what is in the way or what the list is narrowed to. */
@Component
export struct HomeNotice {
  icon: string = '';
  text: string = '';
  /** Said quietly at the end, such as when the list was last current. */
  note: string = '';
  button: string = '';
  look: HomeLook | undefined = undefined;
  onButton: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      Row() {
        KettuIcon({ icon: this.icon, iconSize: 18, tint: this.look!.palette.ink2 });
      }
      .width(HomeSize.mark)
      .justifyContent(FlexAlign.Center);
      Text(this.text)
        .fontSize(this.look!.font(TypeSize.detail))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.look!.palette.ink2)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_ALL)
        .layoutWeight(1);
      if (this.note.length > 0) {
        Text(this.note)
          .fontSize(this.look!.font(TypeSize.facts))
          .fontColor(this.look!.palette.ink3)
          .maxLines(1)
          .flexShrink(0);
      }
      if (this.button.length > 0) {
        KettuButton({
          text: this.button, palette: this.look!.palette, buttonStyle: 'raised', compact: true, hugs: true,
          textSizeIndex: this.look!.textSizeIndex, onTap: (): void => this.onButton(),
        });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: HomeSize.row })
    .padding({ left: HomeSize.edge, right: HomeSize.edge });
  }
}

/** Home before any computer is paired: the one thing to do. */
@Component
export struct HomeNoComputer {
  look: HomeLook | undefined = undefined;
  onScan: () => void = () => {};
  onOtherWays: () => void = () => {};

  build() {
    Column() {
      Column() {
        Image($r('app.media.onboarding_fox'))
          .width(60)
          .height(60)
          .objectFit(ImageFit.Contain)
          .draggable(false);
        Text(this.look!.words.connectTitle)
          .fontSize(this.look!.font(20))
          .fontWeight(600)
          .fontColor(this.look!.palette.ink)
          .textAlign(TextAlign.Center)
          .margin({ top: 16 });
        Text(this.look!.words.connectNote)
          .fontSize(this.look!.font(TypeSize.detail))
          .fontColor(this.look!.palette.ink3)
          .textAlign(TextAlign.Center)
          .margin({ top: 4 });
        Column() {
          KettuButton({
            text: this.look!.words.scanCode, icon: 'scan', palette: this.look!.palette,
            textSizeIndex: this.look!.textSizeIndex, onTap: (): void => this.onScan(),
          });
        }
        .width('100%')
        .margin({ top: 20 });
        Text(this.look!.words.otherWays)
          .fontSize(this.look!.font(TypeSize.row))
          .fontColor(this.look!.palette.control)
          .constraintSize({ minHeight: 44 })
          .textAlign(TextAlign.Center)
          .margin({ top: 6 })
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick((): void => this.onOtherWays());
      }
      .width('100%')
      .constraintSize({ maxWidth: 480 })
      .padding({ left: 44, right: 44 });
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.look!.palette.app);
  }
}
