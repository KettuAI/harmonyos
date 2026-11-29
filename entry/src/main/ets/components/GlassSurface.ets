// Frosted "liquid glass" material for floating chrome (bottom dock, compose button, top bar pills).
// API 12 has no system glass material (hdsMaterial needs API 23), so the look is built from the
// pieces ArkUI offers: a backdrop blur, a translucent tint with a brighter top sheen, a hairline
// rim, a soft drop shadow and a springy press-in scale.

import { curves } from '@kit.ArkUI';

export interface GlassTone {
  sheen: string;
  tint: string;
  rim: string;
  shadow: string;
}

export function glassTone(isDark: boolean): GlassTone {
  if (isDark) {
    return { sheen: '#D9404045', tint: '#B8242428', rim: '#2EFFFFFF', shadow: '#66000000' };
  }
  return { sheen: '#F2FFFFFF', tint: '#C2FFFFFF', rim: '#1F000000', shadow: '#24000000' };
}

@Component
export struct GlassSurface {
  @Prop isDark: boolean = false;
  @Prop cornerRadius: number = 999;
  // How far the surface sinks while pressed; 1 turns the press feedback off.
  @Prop pressScale: number = 0.94;
  @Prop elevated: boolean = true;
  // Fill the parent instead of hugging the content. A custom component that takes a trailing
  // closure cannot chain size attributes, so callers size a wrapper and set fill.
  @Prop fill: boolean = false;
  @State private pressed: boolean = false;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.content();
    }
    .width(this.fill ? '100%' : undefined)
    .height(this.fill ? '100%' : undefined)
    .backgroundBlurStyle(BlurStyle.COMPONENT_THIN, {
      colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 1,
    })
    .linearGradient({
      angle: 180,
      colors: [[glassTone(this.isDark).sheen, 0], [glassTone(this.isDark).tint, 0.55], [glassTone(this.isDark).tint, 1]],
    })
    .borderRadius(this.cornerRadius)
    .border({ width: 0.5, color: glassTone(this.isDark).rim })
    .clip(true)
    .shadow(this.elevated ? {
      radius: 22,
      color: glassTone(this.isDark).shadow,
      offsetX: 0,
      offsetY: 6,
    } : { radius: 0, color: Color.Transparent })
    .scale({ x: this.pressed ? this.pressScale : 1, y: this.pressed ? this.pressScale : 1 })
    .animation({ curve: curves.springMotion(0.32, 0.62) })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    });
  }
}
