// Kettu fox brand badge & status indicator primitives.

import type { ThemePalette } from '../theme/Palette';

@Component
export struct FoxBadge {
  @Prop badgeSize: number = 40;
  @Prop palette: ThemePalette;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Rect()
        .width(this.badgeSize)
        .height(this.badgeSize)
        .radius(this.badgeSize * 0.26)
        .fill(this.palette.fox);
      Text('K')
        .fontSize(this.badgeSize * 0.52)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF');
    }
    .width(this.badgeSize)
    .height(this.badgeSize);
  }
}

@Component
export struct StatusDot {
  @Prop colorHex: string = '#FA5615';
  @Prop dotSize: number = 8;

  build() {
    Circle()
      .width(this.dotSize)
      .height(this.dotSize)
      .foregroundColor(this.colorHex);
  }
}
