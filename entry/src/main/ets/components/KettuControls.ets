// Shared controls ported from Kettu for Android KettuControls.kt (KettuButton / KettuCard).

import type { ThemePalette } from '../theme/Palette';
import { KettuType, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

export type KettuButtonStyle = 'primary' | 'inkFill' | 'danger' | 'subtle' | 'ghost';

@Component
export struct KettuButton {
  @Prop text: string = '';
  @Prop palette: ThemePalette;
  @Prop buttonStyle: KettuButtonStyle = 'primary';
  @Prop icon: string = '';
  @Prop enabledState: boolean = true;
  @Prop compact: boolean = false;
  @Prop textSizeIndex: number = 2;
  onTap: () => void = () => {};

  private bg(): ResourceColor {
    switch (this.buttonStyle) {
      case 'inkFill':
        return this.palette.inkFill;
      case 'danger':
        return this.palette.dangerTint;
      case 'subtle':
        return this.palette.subtle;
      case 'ghost':
        return Color.Transparent;
      default:
        return this.palette.primaryBg;
    }
  }

  private fg(): string {
    switch (this.buttonStyle) {
      case 'inkFill':
        return this.palette.onFill;
      case 'danger':
        return this.palette.dangerStrong;
      case 'subtle':
        return this.palette.ink;
      case 'ghost':
        return this.palette.ink2;
      default:
        return this.palette.primaryInk;
    }
  }

  build() {
    Row({ space: 6 }) {
      if (this.icon.length > 0) {
        KettuIcon({ icon: this.icon, iconSize: this.compact ? 15 : 18, tint: this.fg() });
      }
      Text(this.text)
        .fontSize(scaledFont(this.compact ? KettuType.buttonSmall.size : KettuType.button.size, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.fg())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .width('100%')
    .constraintSize({ minHeight: this.compact ? 32 : 44 })
    .padding({
      left: this.compact ? 11 : 16,
      right: this.compact ? 11 : 16,
      top: this.compact ? 6 : 10,
      bottom: this.compact ? 6 : 10,
    })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.bg())
    .borderRadius(this.compact ? 8 : 12)
    .border(this.buttonStyle === 'danger' ? { width: 0.5, color: this.palette.dangerBorder } : { width: 0 })
    .opacity(this.enabledState ? 1 : 0.45)
    .enabled(this.enabledState)
    .onClick(() => {
      this.onTap();
    });
  }
}
