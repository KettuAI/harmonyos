// Shared pushed-page title bar using HDS adaptive Liquid Glass chrome on API 23+,
// with single-applied safe-area discipline (avoidLayoutSafeArea: false, enableComponentSafeArea: false)
// so status/navigation insets are never double-counted across phones, foldables, and tablets.

import {
  DividerShowType, HdsNavigation, HdsNavigationMenuContentOptions, HdsNavigationTitleMode,
  SystemMaterialParams, hdsMaterial,
} from '@kit.UIDesignKit';
import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';

export const GLASS_MATERIAL: SystemMaterialParams = {
  materialType: hdsMaterial.MaterialType.ADAPTIVE,
  materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE,
};

export type PageTitleLeadingKind = 'back' | 'close' | 'sidebar';

@Component
export struct PageTitleBar {
  @Prop title: string;
  @Prop subtitle: string = '';
  @Prop backLabel: string;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean;
  @Prop textStep: number;
  @Prop menu: HdsNavigationMenuContentOptions | undefined = undefined;
  @Prop showBackButton: boolean = true;
  @Prop leadingIcon: PageTitleLeadingKind = 'back';
  @Prop showDivider: boolean = false;
  /** Optional top safe-area inset when mounted outside an already top-padded root container. */
  @Prop topInset: number = 0;
  onBack: () => void = () => {};

  private resolvedBackSymbol(): Resource {
    if (this.leadingIcon === 'close') {
      return $r('sys.symbol.xmark');
    }
    if (this.leadingIcon === 'sidebar') {
      return $r('sys.symbol.rectangle_split_2x1');
    }
    return $r('sys.symbol.chevron_backward');
  }

  build() {
    WithTheme({ colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
      Column() {
        Stack() {
          HdsNavigation() {}
            .width('100%')
            .height(54)
            .mode(NavigationMode.Stack)
            .titleMode(HdsNavigationTitleMode.MINI)
            .hideBackButton(!this.showBackButton)
            .withTheme({ enableThemeColorMode: true })
            .titleBar({
              avoidLayoutSafeArea: false,
              enableComponentSafeArea: false,
              content: {
                backIcon: this.showBackButton
                  ? { icon: this.resolvedBackSymbol(), label: this.backLabel, action: () => this.onBack() }
                  : undefined,
                menu: this.menu,
                divider: { showType: this.showDivider ? DividerShowType.ON : DividerShowType.OFF },
              },
              style: { systemMaterialEffect: GLASS_MATERIAL },
            });
          // Keep the app's text-size preference and leave both native glass buttons reachable.
          Column() {
            Text(this.title)
              .fontSize(scaledFont(17, this.textStep))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (this.subtitle.length > 0) {
              Text(this.subtitle)
                .fontSize(scaledFont(12, this.textStep))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          }
          .margin({ left: 64, right: 64 })
          .hitTestBehavior(HitTestMode.None);
        }
        .width('100%');
      }
      .width('100%')
      .padding({ top: Math.max(0, this.topInset) })
      .backgroundColor(this.palette.app)
      .border({ width: { bottom: this.showDivider ? 0.5 : 0 }, color: this.palette.line });
    }
  }
}
