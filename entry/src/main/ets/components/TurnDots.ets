// Kettu native 3x3 dot-matrix activity indicator (TurnDots).
// Used in place of generic circular spinners across loading and submission states.

@Component
export struct TurnDots {
  @Prop @Watch('redraw') color: string = '#0060E2';
  @Prop @Watch('redraw') dotGridSize: number = 14;
  @Prop @Watch('onMotionChanged') reduceMotion: boolean = false;
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private timer: number = -1;
  private ready: boolean = false;

  private draw(staticFrame: boolean): void {
    if (!this.ready) {
      return;
    }
    const size = Math.max(8, this.dotGridSize);
    const step = size / 3;
    const radius = Math.max(1, size * 0.095);
    const now = staticFrame ? 1.6 : Date.now() / 160;
    this.context.clearRect(0, 0, size, size);
    this.context.fillStyle = this.color;
    for (let index = 0; index < 9; index++) {
      const col = index % 3;
      const row = Math.floor(index / 3);
      const wave = Math.max(0, Math.sin(now - (col + row) * 0.8));
      this.context.globalAlpha = staticFrame ? (0.32 + 0.55 * wave) : (0.18 + 0.82 * wave);
      this.context.beginPath();
      this.context.arc(step * (col + 0.5), step * (row + 0.5), radius, 0, Math.PI * 2);
      this.context.fill();
    }
    this.context.globalAlpha = 1;
  }

  redraw(): void {
    this.draw(this.reduceMotion);
  }

  onMotionChanged(): void {
    clearInterval(this.timer);
    this.timer = -1;
    if (!this.ready) {
      return;
    }
    this.draw(this.reduceMotion);
    if (!this.reduceMotion) {
      this.timer = setInterval((): void => this.draw(false), 50);
    }
  }

  aboutToDisappear(): void {
    clearInterval(this.timer);
    this.timer = -1;
  }

  build() {
    Canvas(this.context)
      .width(this.dotGridSize)
      .height(this.dotGridSize)
      .onReady((): void => {
        this.ready = true;
        this.onMotionChanged();
      })
      .accessibilityLevel('no');
  }
}
