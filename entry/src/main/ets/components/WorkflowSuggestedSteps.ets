// The steps of a suggested workflow, one block after the other. A step that can be left out has a
// quiet mark to do so; once left out it shrinks to a dashed block that brings it back.

import { workflowStepDisplayName } from '@kettu/kit';
import type { WorkflowSuggestionItem, WorkflowSuggestionStepPreview } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { withStep, workflowRunCopy } from '../theme/WorkflowRunStrings';
import { KettuIcon } from './KettuIcon';

const TOUCH_VP: number = 48;
const BLOCK_MAX_VP: number = 340;

@Component
export struct WorkflowSuggestedSteps {
  @Prop card: WorkflowSuggestionItem;
  /** The steps the user left out, by id. */
  @Prop skips: string[] = [];
  /** The steps that can be left out now, by id. */
  @Prop skippable: string[] = [];
  /** Whether what was left out can still come back. */
  @Prop changeable: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  onSkip: (stepId: string, skip: boolean) => void = () => {};

  private nameOf(step: WorkflowSuggestionStepPreview): string {
    const workflow = this.card.workflow;
    return workflow === undefined
      ? step.title : workflowStepDisplayName(workflow, step.id, this.lang === 'zh-CN' ? 'zh-CN' : 'en');
  }

  private numberOf(index: number): string {
    return String(index + 1).padStart(2, '0');
  }

  @Builder
  private Block(step: WorkflowSuggestionStepPreview, index: number) {
    Row({ space: 8 }) {
      Row({ space: 8 }) {
        Text(this.numberOf(index))
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.ink3);
        Text(this.nameOf(step))
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
      }
      .layoutWeight(1)
      .padding({ top: 8, bottom: 8 })
      .accessibilityGroup(true);

      if (this.skippable.includes(step.id)) {
        Button({ type: ButtonType.Normal }) {
          KettuIcon({ icon: 'close', iconSize: 15, tint: this.palette.ink3 });
        }
        .width(TOUCH_VP)
        .height(TOUCH_VP)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(12)
        .accessibilityText(withStep(workflowRunCopy(this.lang).leaveOutStep, this.nameOf(step)))
        .onClick((): void => this.onSkip(step.id, true));
      }
    }
    .width('100%')
    .constraintSize({ minHeight: TOUCH_VP, maxWidth: BLOCK_MAX_VP })
    .padding({ left: 14 })
    .backgroundColor(this.palette.card)
    .borderRadius(13)
    .border({ width: 0.5, color: this.palette.line })
    .transition(TransitionEffect.OPACITY);
  }

  @Builder
  private LeftOut(step: WorkflowSuggestionStepPreview) {
    Row() {
      Row({ space: 8 }) {
        Text(this.nameOf(step))
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .decoration({ type: TextDecorationType.LineThrough, color: this.palette.ink3 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);
        Text(workflowRunCopy(this.lang).leftOut)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink3);
        if (this.changeable) {
          Text(workflowRunCopy(this.lang).bringBack)
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk);
        }
      }
      .constraintSize({ minHeight: 34 })
      .padding({ left: 12, right: 12 })
      .borderRadius(11)
      .border({ width: 1, color: this.palette.lineStrong, style: BorderStyle.Dashed });
    }
    .constraintSize({ minHeight: TOUCH_VP, maxWidth: BLOCK_MAX_VP })
    .justifyContent(FlexAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(`${this.nameOf(step)}, ${workflowRunCopy(this.lang).leftOut}`)
    .accessibilityDescription(this.changeable
      ? withStep(workflowRunCopy(this.lang).bringBackStep, this.nameOf(step)) : '')
    .onClick((): void => {
      if (this.changeable) this.onSkip(step.id, false);
    })
    .transition(TransitionEffect.OPACITY);
  }

  build() {
    Column() {
      ForEach(this.card.steps, (step: WorkflowSuggestionStepPreview, index: number) => {
        if (index > 0) {
          Column() {
            KettuIcon({ icon: 'arrow-down', iconSize: 13, tint: this.palette.ink3 });
          }
          .height(18)
          .justifyContent(FlexAlign.Center)
          .accessibilityLevel('no');
        }
        if (this.skips.includes(step.id)) {
          this.LeftOut(step);
        } else {
          this.Block(step, index);
        }
      }, (step: WorkflowSuggestionStepPreview): string => step.id);
    }
    .width('100%')
    .padding(12)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.palette.subtle)
    .borderRadius(13);
  }
}
