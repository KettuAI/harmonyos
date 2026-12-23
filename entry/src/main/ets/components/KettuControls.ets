// Shared controls ported from Kettu for Android KettuControls.kt (KettuButton / KettuCard).

import type { ThemePalette } from '../theme/Palette';
import { KettuType, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

export type KettuButtonStyle = 'primary' | 'raised' | 'inkFill' | 'danger' | 'subtle' | 'ghost';

@Component
export struct KettuButton {
  @Prop text: string = '';
  @Prop palette: ThemePalette;
  @Prop buttonStyle: KettuButtonStyle = 'primary';
  @Prop icon: string = '';
  @Prop enabledState: boolean = true;
  @Prop compact: boolean = false;
  /** As wide as its words, for a button that shares its row; otherwise it takes the width it is given. */
  @Prop hugs: boolean = false;
  @Prop textSizeIndex: number = 2;
  onTap: () => void = () => {};

  private bg(): ResourceColor {
    switch (this.buttonStyle) {
      case 'raised':
        return this.palette.raised;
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
      case 'raised':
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
    .width(this.hugs ? undefined : '100%')
    .flexShrink(this.hugs ? 0 : undefined)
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
    .border(this.buttonStyle === 'danger' ? { width: 0.5, color: this.palette.dangerBorder }
      : this.buttonStyle === 'raised' ? { width: 0.5, color: this.palette.lineStrong } : { width: 0 })
    // A finger still finds a small one.
    .responseRegion(this.compact ? { x: 0, y: -6, width: '100%', height: 44 } : { x: 0, y: 0, width: '100%', height: '100%' })
    .opacity(this.enabledState ? 1 : 0.45)
    .enabled(this.enabledState)
    .onClick(() => {
      this.onTap();
    });
  }
}
