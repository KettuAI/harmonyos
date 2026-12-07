// Shared top navigation bar across all 4 tab roots (Sessions, Bots, Artifacts, Usage),
// ported 1:1 from Kettu for iOS TabTopBar.swift: Account Avatar, ComputerScopeCapsule,
// tab-specific Liquid Glass round action buttons, and scroll-reactive blur transition.

import { resolveOverviewBadge } from '@kettu/kit';
import type { OverviewBadgeState } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { ComputerScopeCapsule } from './ComputerPicker';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

@Component
export struct TabTopBar {
  @ObjectLink store: AppStore;
  @Prop currentTab: number = 0;
  @Prop scrolled: boolean = false;
  @Prop accountInitial: string = '';
  @Prop accountAvatarUrl: string = '';
  @Prop overviewCount: number = 0;
  @Prop overviewReadyCount: number = 0;
  @Prop usageBusy: boolean = false;
  @Prop topInset: number = 0;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  onOpenSettings: () => void = () => {};
  onOpenComputerSheet: () => void = () => {};
  onPickHost: (hostId: string | null) => void = () => {};
  onAddComputer: () => void = () => {};
  onManageComputers: () => void = () => {};
  onOpenOverview: () => void = () => {};
  onOpenSearch: () => void = () => {};
  onNewBot: () => void = () => {};
  onNewRoutine: () => void = () => {};
  onRefreshUsage: () => void = () => {};

  private glassBorder(): string {
    return this.isDark ? '#30FFFFFF' : this.palette.line;
  }

  private glassShadow(): ShadowOptions {
    return { radius: 8, color: this.isDark ? '#38000000' : '#14000000', offsetY: 2 };
  }

  private overviewBadge(): OverviewBadgeState {
    return resolveOverviewBadge(this.overviewCount, this.overviewReadyCount);
  }

  @Builder
  private RoundGlassButton(
    icon: string,
    badgeLabel: string,
    badgeWaiting: boolean,
    onTap: () => void,
    busy: boolean = false,
  ) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, {
          policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
          colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
          inactiveColor: this.palette.card,
        });

      if (busy) {
        TurnDots({
          phase: 'chase',
          color: this.palette.ink2,
          dotGridSize: 12,
          reduceMotion: this.store.reduceMotion,
        });
      } else {
        KettuIcon({ icon, iconSize: 17, tint: this.palette.ink2 });
      }

      if (badgeLabel.length > 0 && badgeWaiting) {
        Text(badgeLabel)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .padding({ left: 4, right: 4 })
          .height(15)
          .constraintSize({ minWidth: 15 })
          .textAlign(TextAlign.Center)
          .borderRadius(999)
          .backgroundColor(this.palette.attDot)
          .position({ x: 22, y: -2 });
      } else if (badgeLabel.length > 0) {
        Text(badgeLabel)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink2)
          .padding({ left: 4, right: 4 })
          .height(15)
          .constraintSize({ minWidth: 15 })
          .textAlign(TextAlign.Center)
          .borderRadius(999)
          .backgroundColor(this.isDark ? this.palette.raised : this.palette.subtle)
          .border({ width: 0.5, color: this.palette.lineStrong })
          .position({ x: 22, y: -2 });
      }
    }
    .width(36)
    .height(36)
    .borderRadius(18)
    .clip(false)
    .border({ width: 0.5, color: this.glassBorder() })
    .shadow(this.glassShadow())
    .onClick((): void => onTap());
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Scroll-reactive Liquid Glass backdrop (transparent at scroll top, frosted when scrolled)
      if (this.scrolled) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
            policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
            colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
            inactiveColor: this.palette.app,
          })
          .border({ width: { bottom: 0.5 }, color: this.palette.line })
          .animation({ duration: this.store.reduceMotion ? 0 : 180, curve: Curve.EaseOut });
      }

      Row({ space: 9 }) {
        // Account Avatar circle
        Stack({ alignContent: Alignment.Center }) {
          if (this.accountAvatarUrl.length > 0) {
            Image(this.accountAvatarUrl)
              .width(36)
              .height(36)
              .borderRadius(18)
              .objectFit(ImageFit.Cover);
          } else if (this.accountInitial.length > 0) {
            Text(this.accountInitial)
              .fontSize(scaledFont(15, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF');
          } else {
            KettuIcon({ icon: 'user', iconSize: 17, tint: this.palette.ink2 });
          }
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .clip(true)
        .backgroundColor(this.accountInitial.length > 0 ? this.palette.control : this.palette.subtle)
        .border({ width: 0.5, color: this.glassBorder() })
        .shadow(this.glassShadow())
        .onClick((): void => this.onOpenSettings());

        // Computer Scope Capsule beside Account avatar
        ComputerScopeCapsule({
          store: this.store,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenSheet: (): void => this.onOpenComputerSheet(),
          onPickHost: (id: string | null): void => this.onPickHost(id),
          onAddComputer: (): void => this.onAddComputer(),
          onManageComputers: (): void => this.onManageComputers(),
        });

        Blank();

        // Tab-specific trailing glass action buttons (0: Sessions, 1: Artifacts, 2: Routines, 3: Usage)
        if (this.currentTab === 0) {
          this.RoundGlassButton(
            'overview',
            this.overviewBadge().label,
            this.overviewBadge().kind === 'waiting',
            (): void => this.onOpenOverview(),
          );
          this.RoundGlassButton('search', '', false, (): void => this.onOpenSearch());
        } else if (this.currentTab === 1) {
          this.RoundGlassButton('search', '', false, (): void => this.onOpenSearch());
        } else if (this.currentTab === 2) {
          this.RoundGlassButton('plus', '', false, (): void => this.onNewRoutine());
          this.RoundGlassButton('search', '', false, (): void => this.onOpenSearch());
        } else {
          this.RoundGlassButton('refresh', '', false, (): void => this.onRefreshUsage(), this.usageBusy);
          this.RoundGlassButton('search', '', false, (): void => this.onOpenSearch());
        }
      }
      .width('100%')
      .padding({
        left: 16,
        right: 16,
        top: this.topInset + 8,
        bottom: 10,
      })
      .alignItems(VerticalAlign.Center);
    }
    .width('100%');
  }
}
