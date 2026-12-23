import { backSteps } from '../state/BackSteps';

/**
 * For the `bindContentCover` that holds a dialog of a tab's page: the tabs and the needs-you bar lie over such a page,
 * so a dialog drawn inside it would lie under them.
 */
export function dialogCover(onBack: () => void): ContentCoverOptions {
  return {
    // With another transition the page under it fades out.
    modalTransition: ModalTransition.NONE,
    backgroundColor: '#00000000',
    onWillDismiss: (): void => onBack(),
  };
}

/**
 * What darkens the page under a dialog of its own. The page starts below the status bar, or lower, so the part
 * above the page is drawn out of the page's own top, up to the window's. The system's back does what a tap on it does.
 */
@Component
export struct Scrim {
  @Prop shade: string = '#55000000';
  @State private above: number = 0;
  onTap: () => void = () => {};
  private step: number = 0;

  aboutToAppear(): void {
    this.step = backSteps.open((): void => this.onTap(), true);
  }

  aboutToDisappear(): void {
    backSteps.close(this.step);
  }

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
