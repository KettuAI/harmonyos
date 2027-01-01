// Tucked row above a workflow step session's composer when the user holds the step
// (stopped it or spoke into it), just left it out, or when the workflow has been stopped.
// Shares visual styling with ComposerQueue cards, adapts via text measurement between
// single-line, a second line of buttons, and stacked buttons without language checks,
// and guarantees >= 48vp tappable button height and screen-reader accessibility.

import type { StepHoldBarKind } from '@kettu/kit';
import { SYSTEM_FONT_SCALE_KEY } from '../entryability/EntryAbility';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { withStep, workflowRunCopy } from '../theme/WorkflowRunStrings';
import { workflowCopy } from '../theme/WorkflowStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

const TUCK_VP: number = 14;
const ROW_FONT_FP: number = 14;
const MIN_TOUCH_HEIGHT_VP: number = 48;

/** `skipped`: the user left the session's step out a moment ago. */
export type StepRowKind = StepHoldBarKind | 'skipped';

type StepRowActionId = 'skip' | 'go' | 'stop' | 'origin' | 'undo' | 'next';

interface StepHoldActionItem {
  id: StepRowActionId;
  label: string;
  primary: boolean;
  enabled: boolean;
}

@Component
export struct StepHoldRow {
  @Prop kind: StepRowKind = 'stopped';
  @Prop stepName: string = '';
  @Prop canReturnToOrigin: boolean = false;
  /** Whether the held step can be left out. */
  @Prop canSkip: boolean = false;
  /** Whether a step left out can still come back. */
  @Prop canUndo: boolean = false;
  /** The step the workflow went on to; empty when it went to none. */
  @Prop nextStepName: string = '';
  @Prop busy: boolean = false;
  @Prop online: boolean = true;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @StorageProp(SYSTEM_FONT_SCALE_KEY) systemFontScale: number = 1;
  @State private cardWidth: number = 0;

  onKeepGoing: () => void = () => {};
  onStopWorkflow: () => void = () => {};
  onReturnToOrigin: () => void = () => {};
  onSkip: () => void = () => {};
  onUndoSkip: () => void = () => {};
  onOpenNext: () => void = () => {};

  private iconName(): string {
    if (this.kind === 'skipped') return 'arrow-right-double';
    return this.kind === 'workflow_stopped' ? 'stop-circle' : 'pause-circle';
  }

  private promptText(): string {
    const c = workflowCopy(this.lang);
    if (this.kind === 'skipped') return withStep(workflowRunCopy(this.lang).skippedTitle, this.stepName);
    if (this.kind === 'workflow_stopped') return c.holdWorkflowStoppedPrompt;
    if (this.kind === 'talking') return c.holdTalkingPrompt.replace('{step}', this.stepName);
    return c.holdStoppedPrompt;
  }

  private actions(): StepHoldActionItem[] {
    const c = workflowCopy(this.lang);
    const rpcEnabled = this.online && !this.busy;
    const run = workflowRunCopy(this.lang);
    if (this.kind === 'skipped') {
      const next: StepHoldActionItem = {
        id: 'next', primary: true, enabled: true,
        label: this.nextStepName.length > 0 ? withStep(run.seeStep, this.nextStepName) : run.openWorkflow,
      };
      return this.canUndo ? [{ id: 'undo', label: run.undo, primary: false, enabled: rpcEnabled }, next] : [next];
    }
    if (this.kind === 'stopped') {
      const held: StepHoldActionItem[] = [
        { id: 'go', label: c.holdKeepGoing, primary: false, enabled: rpcEnabled },
        { id: 'stop', label: c.cancelTask, primary: true, enabled: rpcEnabled },
      ];
      if (this.canSkip) held.unshift({ id: 'skip', label: run.skipThis, primary: false, enabled: rpcEnabled });
      return held;
    }
    if (this.kind === 'talking') {
      return [
        { id: 'stop', label: c.cancelTask, primary: false, enabled: rpcEnabled },
        { id: 'go', label: c.holdKeepGoing, primary: true, enabled: rpcEnabled },
      ];
    }
    if (!this.canReturnToOrigin) return [];
    return [
      { id: 'origin', label: c.holdBackToOrigin, primary: false, enabled: true },
    ];
  }

  private runAction(id: StepRowActionId): void {
    if (id === 'origin') {
      this.onReturnToOrigin();
    } else if (id === 'next') {
      this.onOpenNext();
    } else if (this.online && !this.busy) {
      if (id === 'go') this.onKeepGoing();
      else if (id === 'stop') this.onStopWorkflow();
      else if (id === 'skip') this.onSkip();
      else this.onUndoSkip();
    }
  }

  private measureTextVp(content: string, weight: FontWeight): number {
    const ui = this.getUIContext();
    const size = ui.getMeasureUtils().measureTextSize({
      textContent: content,
      fontSize: scaledFont(ROW_FONT_FP, this.textSizeIndex),
      fontWeight: weight,
      maxLines: 1,
    });
    return Math.ceil(ui.px2vp(Number(size.width)));
  }

  private fitsSingleLine(): boolean {
    if (this.cardWidth <= 0 || this.systemFontScale <= 0) return false;
    const items = this.actions();
    const promptVp = this.measureTextVp(this.promptText(), FontWeight.Normal);
    let needed = 12 + 16 + 8 + promptVp;
    if (items.length > 0) {
      needed += 8 + 6;
      for (let i = 0; i < items.length; i++) {
        const pad = items[i].primary ? 20 : 18;
        needed += this.measureTextVp(items[i].label, FontWeight.Medium) + pad + 2;
      }
      needed += 2 * Math.max(0, items.length - 1);
    } else {
      needed += 12;
    }
    return needed <= this.cardWidth;
  }

  /**
   * How the buttons share a line of their own: equally where every label fits its share, by the
   * width each needs where they only fit that way. None when they need a line each.
   */
  private buttonShares(): number[] {
    const items = this.actions();
    const equal = items.map((): number => 1);
    if (items.length <= 1 || this.cardWidth <= 0 || this.systemFontScale <= 0) return equal;
    const room = this.cardWidth - 24 - 8 * (items.length - 1);
    const needed = items.map((item: StepHoldActionItem): number =>
      this.measureTextVp(item.label, FontWeight.Medium) + 20 + 2);
    if (needed.every((width: number): boolean => width <= room / items.length)) return equal;
    const sum = needed.reduce((total: number, width: number): number => total + width, 0);
    return sum <= room ? needed : [];
  }

  private actionKey(item: StepHoldActionItem): string {
    return `${item.id}:${item.label}:${item.primary ? 1 : 0}:${item.enabled ? 1 : 0}`;
  }

  @Builder
  private InlineActionButton(item: StepHoldActionItem) {
    Button({ type: ButtonType.Normal }) {
      Row() {
        Text(item.label)
          .fontSize(scaledFont(ROW_FONT_FP, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(item.primary ? this.palette.primaryInk : this.palette.ink2)
          .maxLines(1);
      }
      .constraintSize({ minHeight: 30 })
      .padding({ left: item.primary ? 10 : 9, right: item.primary ? 10 : 9, top: 5, bottom: 5 })
      .borderRadius(9)
      .backgroundColor(item.primary ? this.palette.primaryBg : Color.Transparent)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center);
    }
    .constraintSize({ minHeight: MIN_TOUCH_HEIGHT_VP })
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(9)
    .enabled(item.enabled)
    .opacity(item.enabled ? 1 : 0.45)
    .accessibilityText(item.label)
    .onClick((): void => this.runAction(item.id));
  }

  @Builder
  private BlockActionButton(item: StepHoldActionItem, singleLine: boolean) {
    Button({ type: ButtonType.Normal }) {
      Row() {
        Text(item.label)
          .fontSize(scaledFont(ROW_FONT_FP, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(item.primary ? this.palette.primaryInk : this.palette.ink)
          .textAlign(TextAlign.Center)
          .maxLines(singleLine ? 1 : 3);
      }
      .width('100%')
      .constraintSize({ minHeight: 34 })
      .padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .borderRadius(9)
      .backgroundColor(item.primary ? this.palette.primaryBg : this.palette.card)
      .border(item.primary ? { width: 0 } : { width: 0.5, color: this.palette.line })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .constraintSize({ minHeight: MIN_TOUCH_HEIGHT_VP })
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(9)
    .enabled(item.enabled)
    .opacity(item.enabled ? 1 : 0.45)
    .accessibilityText(item.label)
    .onClick((): void => this.runAction(item.id));
  }

  @Builder
  private SingleLineBody() {
    Row({ space: 8 }) {
      KettuIcon({ icon: this.iconName(), iconSize: 16, tint: this.palette.ink2 })
        .accessibilityLevel('no');
      Text(this.promptText())
        .fontSize(scaledFont(ROW_FONT_FP, this.textSizeIndex))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .layoutWeight(1);
      if (this.actions().length > 0) {
        Row({ space: 2 }) {
          ForEach(
            this.actions(),
            (item: StepHoldActionItem) => {
              this.InlineActionButton(item);
            },
            (item: StepHoldActionItem): string => this.actionKey(item),
          );
        }
        .alignItems(VerticalAlign.Center);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({
      left: 12,
      right: this.actions().length > 0 ? 6 : 12,
    })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private TwoLineBody() {
    Column({ space: this.actions().length > 0 ? 2 : 0 }) {
      Row({ space: 8 }) {
        Column() {
          KettuIcon({ icon: this.iconName(), iconSize: 16, tint: this.palette.ink2 });
        }
        .padding({ top: 2 })
        .accessibilityLevel('no');
        Text(this.promptText())
          .fontSize(scaledFont(ROW_FONT_FP, this.textSizeIndex))
          .lineHeight(scaledFont(20, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Top);

      if (this.actions().length > 0) {
        if (this.buttonShares().length > 0) {
          Row({ space: 8 }) {
            ForEach(
              this.actions(),
              (item: StepHoldActionItem, index: number) => {
                Column() {
                  this.BlockActionButton(item, true);
                }
                .layoutWeight(this.buttonShares()[index] ?? 1);
              },
              (item: StepHoldActionItem): string => this.actionKey(item),
            );
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);
        } else {
          Column() {
            ForEach(
              this.actions(),
              (item: StepHoldActionItem) => {
                this.BlockActionButton(item, false);
              },
              (item: StepHoldActionItem): string => this.actionKey(item),
            );
          }
          .width('100%');
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({
      left: 12,
      right: 12,
      top: 11,
      bottom: this.actions().length > 0 ? 2 : 11,
    });
  }

  build() {
    Column() {
      Column() {
        if (this.fitsSingleLine()) {
          this.SingleLineBody();
        } else {
          this.TwoLineBody();
        }
      }
      .width('100%')
      .padding({ bottom: TUCK_VP })
      .borderRadius({ topLeft: 16, topRight: 16, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor(this.palette.subtle)
      .border({ width: { top: 0.5, left: 0.5, right: 0.5 }, color: this.palette.line })
      .onAreaChange((_old: Area, next: Area): void => {
        const w = Number(next.width);
        if (w > 0 && Math.abs(w - this.cardWidth) >= 1) {
          this.cardWidth = w;
        }
      });
    }
    .width('100%')
    .padding({ left: 14, right: 14 })
    .margin({ bottom: -TUCK_VP });
  }
}
