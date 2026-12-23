/**
 * What darkens the page under a dialog of its own. The page starts below the status bar, or lower, so the part
 * above the page is drawn out of the page's own top, up to the window's.
 */
@Component
export struct Scrim {
  @Prop shade: string = '#55000000';
  @State private above: number = 0;
  onTap: () => void = () => {};

  build() {
    Stack() {
      Row()
        .width('100%')
        .height(this.above)
        .position({ x: 0, y: -this.above })
        .backgroundColor(this.shade);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.shade)
    .onAreaChange((_old: Area, next: Area): void => {
      const top = next.globalPosition.y;
      if (typeof top === 'number') this.above = Math.max(0, top);
    })
    .onClick((): void => this.onTap());
  }
}
