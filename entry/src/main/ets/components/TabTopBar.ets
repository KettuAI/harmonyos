// A tab root's own top bar: the account at the left, which opens You, the computer switcher beside
// it on Home, and at the right what the tab does and search, all on glass. Once content scrolls
// under it the page's ground fades in behind. A tab other than Home names itself with a `TabTitle`
// at the top of its page.

import type { HostSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { UsageLimitsCard, UsageLimitsWindow } from '../state/UsageLimitsModel';
import { usageLimitsTightest } from '../state/UsageLimitsModel';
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
import { ComputerDot } from './HostWay';
import { KettuIcon } from './KettuIcon';
import { popContextOptions, PopEntry, PopMenu, popSections } from './PopMenu';

const SCOPE_ID: string = 'tab-top-bar-scope';
const RING: number = 15;
const RING_STROKE: number = 3;

/** How full the tightest plan window is, amber from 70 % and red from 90 %, with its number. */
@Component
struct UsageRing {
  @Prop percent: number = -1;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;

  private color(): string {
    return this.percent >= 90 ? this.palette.limitBad : this.percent >= 70 ? this.palette.limitWarn
      : this.palette.limitOk;
  }

  build() {
    Row({ space: 5 }) {
      if (this.percent < 0) {
        KettuIcon({ icon: 'usage', iconSize: 19, tint: this.palette.ink });
      } else {
        Progress({ value: Math.min(100, Math.max(2, this.percent)), total: 100, type: ProgressType.Ring })
          .width(RING + RING_STROKE)
          .height(RING + RING_STROKE)
          .color(this.color())
          .backgroundColor(this.palette.ringTrack)
          .style({ strokeWidth: RING_STROKE });
        Text(`${this.percent}%`)
          .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
      }
    }
    .height(BarSize.button)
    .constraintSize({ minWidth: BarSize.button })
    .justifyContent(FlexAlign.Center)
    .padding({ left: 14, right: 6 });
  }
}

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
  /** The computer switcher and the usage ring, which only Home carries. */
  @Prop @Watch('readRing') home: boolean = false;
  @Prop scrolled: boolean = false;
  @Prop accountInitial: string = '';
  @Prop accountAvatarUrl: string = '';
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  /** What the page is drawn on, which fades in behind the bar. */
  @Prop ground: string = '';
  /** Changes when the ring is worth reading again: another computer picked, or one connected. */
  @Prop @Watch('readRing') ringKey: string = '';
  onOpenYou: () => void = () => {};
  /** Where the switcher stands in the window comes along, for the card of a wide window. */
  onOpenComputers: (from: DrawerAnchor) => void = () => {};
  onPick: (hostId: string | null) => void = () => {};
  onAddComputer: () => void = () => {};
  onOpenUsage: () => void = () => {};
  onOpenSearch: () => void = () => {};

  aboutToAppear(): void {
    this.readRing();
  }

  /** After the build that asked for it, since reading changes the store at once. */
  readRing(): void {
    setTimeout((): void => {
      if (this.home) this.store.readRingLimits();
    }, 0);
  }

  private w(): HomeWords {
    return homeWords(this.lang);
  }

  private host(): HostSummary | undefined {
    if (this.store.selectedHostId !== null) return this.store.hostById(this.store.selectedHostId);
    return this.store.hosts.length === 1 ? this.store.hosts[0] : undefined;
  }

  private away(host: HostSummary): boolean {
    return !this.store.isHostConnected(host.id) && host.signal !== 'connecting' && host.signal !== 'reconnecting';
  }

  private percent(): number {
    let limits: UsageLimitsWindow[] = [];
    this.store.usageLimits.cards.forEach((card: UsageLimitsCard): void => { limits = limits.concat(card.limits); });
    return Math.round(usageLimitsTightest(limits, Date.now())?.percent ?? -1);
  }

  private menu(): PopEntry[] {
    const picked = this.store.selectedHostId;
    const all: PopEntry[] = this.store.hosts.length > 1
      ? [PopEntry.row(this.w().allComputers, 'layers', (): void => this.onPick(null)).checked(picked === null)] : [];
    const hosts = this.store.hosts.map((h: HostSummary): PopEntry => {
      const entry = PopEntry.host(h.name, h.platform, (): void => this.onPick(h.id)).checked(picked === h.id);
      const needs = this.store.globalNeedItems([h.id]).length;
      if (this.away(h)) return entry.says(this.w().offline, false);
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
      if (this.host() === undefined) {
        KettuIcon({ icon: 'layers', iconSize: 18, tint: this.palette.ink });
        Text(this.w().all)
          .fontSize(scaledFont(TypeSize.row, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
      } else {
        Row() {
          HostIcon({ platform: this.host()!.platform, iconSize: 16, tint: this.palette.ink });
        }
        .opacity(this.away(this.host()!) ? 0.45 : 1);
        Text(this.host()!.name)
          .fontSize(scaledFont(TypeSize.row, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .flexShrink(1);
        ComputerDot({ host: this.host()!, palette: this.palette, dotSize: 7 });
      }
      KettuIcon({ icon: 'unfold-more', iconSize: 14, tint: this.palette.ink3 });
    }
    .id(SCOPE_ID)
    .height(BarSize.button)
    .padding({ left: 13, right: 11 })
    .borderRadius(BarSize.button / 2)
    .clip(true)
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, glassOptions(this.palette, this.isDark))
    .border(glassEdge(this.palette, this.isDark))
    .shadow(glassShadow(this.isDark))
    .accessibilityText(`${this.w().computers}, ${this.host()?.name ?? this.w().allComputers}`)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick((): void => this.openComputers())
    .bindContextMenu(this.ScopeMenu, ResponseType.LongPress, popContextOptions(this.palette, this.isDark));
  }

  @Builder
  private UsageAndSearch() {
    Row() {
      UsageRing({ percent: this.percent(), palette: this.palette, textSizeIndex: this.store.textSizeIndex });
    }
    .accessibilityText(this.percent() < 0 ? this.w().usage : `${this.w().usage}, ${this.percent()}%`)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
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
