import { currentPlanStep } from '@kettu/kit';
import type { PlanStep } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

@Component
export struct PlanStrip {
  @Prop steps: PlanStep[] = [];
  @Prop palette: ThemePalette;
  @Prop running: boolean = false;
  @Prop label: string = '';
  @Prop textSizeIndex: number = 2;
  @State expanded: boolean = false;

  private completed(): number {
    return this.steps.filter((step: PlanStep): boolean => step.status === 'done').length;
  }

  build() {
    if (this.steps.length > 0 && (this.running || this.completed() < this.steps.length)) {
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Progress({ value: Math.max(this.completed(), this.steps.length * 0.04), total: this.steps.length, type: ProgressType.Ring })
            .width(16).height(16).color(this.palette.control).backgroundColor(this.palette.ringTrack)
            .style({ strokeWidth: 2, enableSmoothEffect: false });
          Text(`${currentPlanStep(this.steps) + 1}/${this.steps.length}`)
            .fontSize(scaledFont(12, this.textSizeIndex)).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink3);
          Text(this.steps[currentPlanStep(this.steps)]?.title ?? '')
            .fontWeight(FontWeight.Medium).fontSize(scaledFont(14, this.textSizeIndex)).fontColor(this.palette.ink)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
          KettuIcon({ icon: this.expanded ? 'chevron-up' : 'chevron-down', iconSize: 14, tint: this.palette.ink3 });
        }
        .width('100%').height(36).padding({ left: 9, right: 10 }).borderRadius(12).backgroundColor(this.palette.subtle)
        .accessibilityDescription(this.label).onClick((): void => { this.expanded = !this.expanded; });
        if (this.expanded) {
          Scroll() {
            Column() {
              ForEach(this.steps, (step: PlanStep) => {
                Row({ space: 10 }) {
                  if (step.status === 'done') {
                    KettuIcon({ icon: 'check-circle', iconSize: 17, tint: this.palette.ok });
                  } else {
                    Column().width(15).height(15).borderRadius(8)
                      .border({ width: 2, color: step.status === 'in_progress' ? this.palette.control : this.palette.lineStrong });
                  }
                  Text(step.title).fontSize(scaledFont(15, this.textSizeIndex)).fontColor(this.palette.ink)
                    .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
                }.width('100%').padding(8);
              }, (step: PlanStep, index: number): string => `${index}:${step.status}:${step.title}`);
            }.width('100%');
          }.width('100%').backgroundColor(this.palette.subtle).borderRadius(12).constraintSize({ maxHeight: 220 });
        }
      }.width('100%').padding({ left: 16, right: 16, bottom: 6 });
    }
  }
}
