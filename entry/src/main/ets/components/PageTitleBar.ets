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

@Component
export struct PageTitleBar {
  @Prop title: string;
  @Prop subtitle: string = '';
  @Prop backLabel: string;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean;
  @Prop textStep: number;
  @Prop menu: HdsNavigationMenuContentOptions | undefined = undefined;
  onBack: () => void = () => {};

  build() {
    WithTheme({ colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
      Stack() {
        HdsNavigation() {}
          .width('100%')
          .height(56)
          .mode(NavigationMode.Stack)
          .titleMode(HdsNavigationTitleMode.MINI)
          .hideBackButton(false)
          .withTheme({ enableThemeColorMode: true })
          .titleBar({
            avoidLayoutSafeArea: false,
            enableComponentSafeArea: false,
            content: {
              backIcon: { icon: $r('sys.symbol.chevron_backward'), label: this.backLabel, action: () => this.onBack() },
              menu: this.menu,
              divider: { showType: DividerShowType.OFF },
            },
            style: { systemMaterialEffect: GLASS_MATERIAL },
          });
        // Keep the app's text-size preference and leave both native buttons reachable.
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
      .width('100%')
      .backgroundColor(this.palette.app);
    }
  }
}
