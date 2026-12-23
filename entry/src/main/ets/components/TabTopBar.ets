// A tab root's own top bar: the account at the left, which opens You, the computer switcher beside
// it on Home, and at the right what the tab does and search, all on glass. Once content scrolls
// under it the page's ground fades in behind. A tab other than Home names itself with a `TabTitle`
// at the top of its page.

import type { HostSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { homeScopeFace } from '../state/HomeScope';
import type { HomeScopeFace } from '../state/HomeScope';
import { fillIn, homeWords } from '../theme/HomeWords';
import type { HomeWords } from '../theme/HomeWords';
import { BarSize, Motion, TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import { withAlpha } from '../theme/PullColors';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { AccountAvatar } from './AccountParts';
import type { DrawerAnchor } from './Drawer';
import { glassEdge, GlassGroup, GlassGroupIcon, glassOptions, glassShadow } from './GlassParts';
import { HostIcon } from './HostIcon';
import { SignalDot } from './HostWay';
import { KettuIcon } from './KettuIcon';
import { popContextOptions, PopEntry, PopMenu, popSections } from './PopMenu';

/** What the switcher holds beside a computer's name: the insets, its system, the dot, the arrows and the gaps. */
const SCOPE_MARKS: number = 13 + 11 + 16 + 7 + 14 + 3 * 7;
const SCOPE_ID: string = 'tab-top-bar-scope';

/** A tab's name at the top of its page, with what the tab does most at the end. */
@Component
export struct TabTitle {
  @Prop title: string = '';
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  @BuilderParam trail: () => void = this.Nothing;

  @Builder
  Nothing() {
  }

  build() {
    Row({ space: 10 }) {
      Text(this.title)
        .fontSize(scaledFont(TypeSize.tabTitle, this.textSizeIndex))
        .fontWeight(FontWeight.Bold)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_ALL)
        .layoutWeight(1);
      this.trail();
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 20, right: 20 });
  }
}

@Component
export struct TabTopBar {
  @ObjectLink store: AppStore;
  /** The computer switcher and Usage, which only Home carries. */
  @Prop home: boolean = false;
  @Prop scrolled: boolean = false;
  @Prop accountInitial: string = '';
  @Prop accountAvatarUrl: string = '';
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  /** What the page is drawn on, which fades in behind the bar. */
  @Prop ground: string = '';
  onOpenYou: () => void = () => {};
  /** Where the switcher stands in the window comes along, for the card of a wide window. */
  onOpenComputers: (from: DrawerAnchor) => void = () => {};
  onPick: (hostId: string | null) => void = () => {};
  onAddComputer: () => void = () => {};
  onOpenUsage: () => void = () => {};
  onOpenSearch: () => void = () => {};

  /** The width between the account and Usage. */
  @State private scopeRoom: number = 200;

  private w(): HomeWords {
    return homeWords(this.lang);
  }

  /** Read each time it is drawn, so no part of the switcher holds a computer that is gone. */
  private face(): HomeScopeFace {
    return homeScopeFace(this.store.hosts, this.store.selectedHostId);
  }

  private menu(): PopEntry[] {
    const picked = this.store.selectedHostId;
    const all: PopEntry[] = this.store.hosts.length > 1
      ? [PopEntry.row(this.w().allComputers, 'layers', (): void => this.onPick(null)).checked(picked === null)] : [];
    const hosts = this.store.hosts.map((h: HostSummary): PopEntry => {
      const entry = PopEntry.host(h.name, h.platform, (): void => this.onPick(h.id)).checked(picked === h.id);
      const needs = this.store.globalNeedItems([h.id]).length;
      if (h.signal === 'offline') return entry.says(this.w().offline, false);
      return needs > 0 ? entry.says(fillIn(this.w().needYou, needs), true) : entry;
    });
    return popSections([all, hosts, [PopEntry.row(this.w().addComputerMore, 'plus', this.onAddComputer)]]);
  }

  private openComputers(): void {
    const rect = this.getUIContext().getComponentUtils().getRectangleById(SCOPE_ID);
    const ui = this.getUIContext();
    this.onOpenComputers({
      x: ui.px2vp(rect.windowOffset.x), y: ui.px2vp(rect.windowOffset.y),
      width: ui.px2vp(rect.size.width), height: ui.px2vp(rect.size.height),
    });
  }

  @Builder
  private ScopeMenu() {
    PopMenu({
      entries: (): PopEntry[] => this.menu(), palette: this.palette, isDark: this.isDark,
      textSizeIndex: this.store.textSizeIndex,
    });
  }

  @Builder
  private Scope() {
    Row({ space: 7 }) {
      if (this.face().hostId.length === 0) {
        KettuIcon({ icon: 'layers', iconSize: 18, tint: this.palette.ink });
        Text(this.w().all)
          .fontSize(scaledFont(TypeSize.row, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
      } else {
        Row() {
          HostIcon({ platform: this.face().platform, iconSize: 16, tint: this.palette.ink });
        }
        .flexShrink(0)
        .opacity(this.face().signal === 'offline' ? 0.45 : 1);
        Text(this.face().name)
          .fontSize(scaledFont(TypeSize.row, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .constraintSize({ maxWidth: Math.max(40, this.scopeRoom - SCOPE_MARKS) });
        Row() {
          SignalDot({
            signal: this.face().signal, needsUpdate: this.face().needsUpdate, palette: this.palette, dotSize: 7,
          });
        }
        .flexShrink(0);
      }
      Row() {
        KettuIcon({ icon: 'unfold-more', iconSize: 14, tint: this.palette.ink3 });
      }
      .flexShrink(0);
    }
    .id(SCOPE_ID)
    .height(BarSize.button)
    .padding({ left: 13, right: 11 })
    .borderRadius(BarSize.button / 2)
    .clip(true)
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, glassOptions(this.palette, this.isDark))
    .border(glassEdge(this.palette, this.isDark))
    .shadow(glassShadow(this.isDark))
    .accessibilityText(`${this.w().computers}, ${this.face().hostId.length > 0 ? this.face().name : this.w().allComputers}`)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick((): void => this.openComputers())
    .bindContextMenu(this.ScopeMenu, ResponseType.LongPress, popContextOptions(this.palette, this.isDark));
  }

  @Builder
  private UsageAndSearch() {
    Row() {
      GlassGroupIcon({ icon: 'usage', label: this.w().usage, palette: this.palette });
    }
    .onClick((): void => this.onOpenUsage());
    Row() {
      GlassGroupIcon({ icon: 'search', label: this.w().search, palette: this.palette });
    }
    .onClick((): void => this.onOpenSearch());
  }

  @Builder
  private SearchOnly() {
    Row() {
      GlassGroupIcon({ icon: 'search', label: this.w().search, palette: this.palette });
    }
    .onClick((): void => this.onOpenSearch());
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height(BarSize.top + 16)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            [this.ground, 0], [this.ground, 0.62], [withAlpha(this.ground, 0.92), 0.68],
            [withAlpha(this.ground, 0.7), 0.75], [withAlpha(this.ground, 0.4), 0.82],
            [withAlpha(this.ground, 0.13), 0.91], [withAlpha(this.ground, 0), 1],
          ],
        })
        .opacity(this.scrolled ? 1 : 0)
        .animation({ duration: this.store.reduceMotion ? 0 : Motion.bar, curve: Curve.EaseOut })
        .hitTestBehavior(HitTestMode.None);
      Row({ space: BarSize.gap }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.accountInitial.length > 0 || this.accountAvatarUrl.length > 0) {
            AccountAvatar({ name: this.accountInitial, url: this.accountAvatarUrl, avatarSize: BarSize.avatar });
          } else {
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'user', iconSize: 18, tint: this.palette.ink2 });
            }
            .width(BarSize.avatar)
            .height(BarSize.avatar)
            .borderRadius(BarSize.avatar / 2)
            .backgroundColor(this.palette.subtle);
          }
        }
        .width(BarSize.button)
        .height(BarSize.button)
        .margin({ left: -4, right: -4 })
        .accessibilityText(this.w().you)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => this.onOpenYou());
        Row() {
          if (this.home && this.store.hosts.length > 0) {
            this.Scope();
          }
        }
        .layoutWeight(1)
        .onSizeChange((_before: SizeOptions, size: SizeOptions): void => { this.scopeRoom = size.width as number; })
        .justifyContent(FlexAlign.Start);
        if (this.home) {
          GlassGroup({
            palette: this.palette, isDark: this.isDark, content: (): void => {
              this.UsageAndSearch();
            },
          });
        } else {
          GlassGroup({
            palette: this.palette, isDark: this.isDark, content: (): void => {
              this.SearchOnly();
            },
          });
        }
      }
      .width('100%')
      .height(BarSize.top)
      .padding({ left: BarSize.edge, right: BarSize.edge })
      .hitTestBehavior(HitTestMode.Transparent);
    }
    .width('100%')
    .hitTestBehavior(HitTestMode.Transparent);
  }
}
