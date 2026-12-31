// The parts of a workflow's card in its conversation: a row per step, the field that answers one,
// its buttons, and a time that moves by whole minutes. What they say comes from WorkflowRunCard.
// They take plain values only, so that a change redraws the row it is about and nothing else.

import type { StepLook } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { workflowCopy } from '../theme/WorkflowStrings';
import { runningFor, withStep, workflowRunCopy } from '../theme/WorkflowRunStrings';
import { AgentMark } from './AgentMark';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

/** The smallest height of anything to tap. */
export const RUN_TOUCH_VP: number = 48;
export const RUN_ICON_COLUMN_VP: number = 18;
export const RUN_ICON_GAP_VP: number = 11;
export const RUN_CARD_INSET_VP: number = 16;
const MINUTE_MS: number = 60000;

/** `quiet` is bare text, `line` has an outline, and `primary` is the one thing to press. */
export type RunButtonLook = 'quiet' | 'line' | 'primary';

export const RUN_BUTTON_FONT: number = 14.5;

/** The room at each side of a button's words; bare text needs less, and leaves it to what is beside it. */
export function runButtonPad(look: RunButtonLook): number {
  return look === 'quiet' ? 7 : 11;
}

@Component
export struct RunButton {
  @Prop label: string = '';
  @Prop look: RunButtonLook = 'quiet';
  @Prop usable: boolean = true;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  onPress: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal }) {
      Row() {
        Text(this.label)
          .fontSize(scaledFont(RUN_BUTTON_FONT, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.look === 'primary' ? this.palette.primaryInk
            : (this.look === 'line' ? this.palette.ink : this.palette.ink2))
          .maxLines(1);
      }
      .constraintSize({ minHeight: 34 })
      .padding({ left: runButtonPad(this.look), right: runButtonPad(this.look), top: 5, bottom: 5 })
      .borderRadius(10)
      .backgroundColor(this.look === 'primary' ? this.palette.primaryBg : Color.Transparent)
      .border({ width: this.look === 'line' ? 0.5 : 0, color: this.palette.lineStrong });
    }
    .constraintSize({ minHeight: RUN_TOUCH_VP, minWidth: RUN_TOUCH_VP })
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(10)
    .enabled(this.usable)
    .opacity(this.usable ? 1 : 0.45)
    .accessibilityText(this.label)
    .onClick((): void => this.onPress());
  }
}

/** Words that end in how long something runs, counted by whole minutes from the first on. */
@Component
export struct RunClock {
  @Prop words: string = '';
  /** When it began by this phone's clock; 0 for no time to count. */
  @Prop @Watch('restart') since: number = 0;
  @Prop fontPx: number = 13;
  @Prop color: string = '#6E6E6E';
  @Prop lang: AppLanguage = 'en';
  @Prop lines: number = 1;
  /** The width there is, in vp, or 0 for any: the time goes below the words where both do not fit. */
  @Prop room: number = 0;
  @State private now: number = Date.now();
  private timer: number = -1;

  aboutToAppear(): void {
    this.restart();
  }

  aboutToDisappear(): void {
    clearTimeout(this.timer);
  }

  /** Wakes when the next minute is full, not every second. */
  restart(): void {
    clearTimeout(this.timer);
    this.now = Date.now();
    if (this.since <= 0) return;
    const past = Math.max(0, this.now - this.since) % MINUTE_MS;
    this.timer = setTimeout((): void => this.restart(), MINUTE_MS - past + 50);
  }

  private text(): string {
    const ran = this.since > 0 ? this.now - this.since : 0;
    if (ran < MINUTE_MS) return this.words;
    const time = runningFor(ran, this.lang);
    if (this.words.length === 0) return time;
    const line = `${this.words} · ${time}`;
    return this.room > 0 && this.widthOf(line) > this.room ? `${this.words}\n${time}` : line;
  }

  private widthOf(line: string): number {
    const ui = this.getUIContext();
    const measured = ui.getMeasureUtils().measureTextSize({ textContent: line, fontSize: this.fontPx, maxLines: 1 });
    return ui.px2vp(Number(measured.width));
  }

  build() {
    Text(this.text())
      .fontSize(this.fontPx)
      .fontColor(this.color)
      .maxLines(this.lines)
      .textOverflow({ overflow: TextOverflow.Ellipsis });
  }
}

/** One step: what it did, does or waits for, and at its end who did it, or the button that helps it on. */
@Component
export struct WorkflowRunRow {
  @Prop look: StepLook = 'wait';
  @Prop name: string = '';
  /** The line below the name; empty for a step that has not begun. */
  @Prop text: string = '';
  /** How it stands, for a reader who cannot see its mark. */
  @Prop stateWord: string = '';
  @Prop agentId: string = '';
  @Prop agentName: string = '';
  @Prop since: number = 0;
  @Prop took: string = '';
  @Prop buttonLabel: string = '';
  @Prop buttonUsable: boolean = true;
  @Prop opens: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @Prop reduceMotion: boolean = false;
  onOpen: () => void = () => {};
  onPress: () => void = () => {};

  private quiet(): boolean {
    return this.look === 'wait' || this.look === 'cut';
  }

  private isNow(): boolean {
    return this.look === 'run' || this.look === 'ask' || this.look === 'bad' || this.look === 'held';
  }

  /** One sentence for the whole row. */
  private spoken(): string {
    const parts: string[] = [this.name, this.stateWord];
    if (this.text.length > 0 && this.text !== this.stateWord) parts.push(this.text);
    if (this.agentName.length > 0) parts.push(this.agentName);
    if (this.since > 0) parts.push(runningFor(Math.max(0, Date.now() - this.since), this.lang));
    else if (this.took.length > 0) parts.push(this.took);
    return parts.join(this.lang === 'zh-CN' ? '，' : ', ');
  }

  private textLines(): number {
    if (this.look === 'ask' || this.look === 'bad') return 8;
    return this.look === 'run' ? 1 : 2;
  }

  build() {
    Row({ space: RUN_ICON_GAP_VP }) {
      Column() {
        if (this.look === 'run') {
          TurnDots({ phase: 'chase', color: this.palette.fox, dotGridSize: 13, reduceMotion: this.reduceMotion });
        } else if (this.look === 'ask') {
          Column().width(8).height(8).borderRadius(4).backgroundColor(this.palette.fox);
        } else if (this.look === 'wait') {
          Column().width(7).height(7).borderRadius(3.5).border({ width: 1.4, color: this.palette.faint });
        } else {
          KettuIcon({
            icon: this.look === 'done' ? 'check' : (this.look === 'bad' ? 'alert-circle' : (this.look === 'held' ? 'pause-circle' : 'minus')),
            iconSize: 15,
            tint: this.look === 'bad' ? this.palette.dangerStrong : (this.look === 'held' ? this.palette.ink2 : this.palette.ink3),
          });
        }
      }
      .width(RUN_ICON_COLUMN_VP)
      .height(scaledFont(21, this.textSizeIndex))
      .justifyContent(FlexAlign.Center)
      .accessibilityLevel('no');

      Column({ space: 1 }) {
        Row({ space: 9 }) {
          Text(this.name)
            .fontSize(scaledFont(15, this.textSizeIndex))
            .fontWeight(this.quiet() ? FontWeight.Normal : (this.isNow() ? 600 : FontWeight.Medium))
            .fontColor(this.quiet() ? this.palette.ink3 : this.palette.ink)
            .decoration({
              type: this.look === 'cut' ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: this.palette.ink3,
            })
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .accessibilityText(this.spoken());

          if (this.buttonLabel.length === 0 && this.agentId.length > 0) {
            Row({ space: 9 }) {
              AgentMark({ agentId: this.agentId, agentName: this.agentName, isDark: this.isDark, ink: this.palette.ink3, markSize: 14 });
              Row() {
                RunClock({
                  words: this.since > 0 ? '' : this.took,
                  since: this.since,
                  fontPx: scaledFont(13, this.textSizeIndex),
                  color: this.palette.ink3,
                  lang: this.lang,
                });
              }
              .constraintSize({ minWidth: scaledFont(44, this.textSizeIndex) })
              .justifyContent(FlexAlign.End);
            }
            .accessibilityLevel('no');
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        if (this.text.length > 0) {
          Text(this.text)
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .lineHeight(scaledFont(19, this.textSizeIndex))
            .fontColor(this.quiet() ? this.palette.ink3 : (this.isNow() ? this.palette.ink : this.palette.ink2))
            .maxLines(this.textLines())
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .accessibilityLevel('no');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      if (this.buttonLabel.length > 0) {
        RunButton({
          label: this.buttonLabel,
          look: 'primary',
          usable: this.buttonUsable,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onPress: (): void => this.onPress(),
        });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: RUN_TOUCH_VP })
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .borderRadius(10)
    .alignItems(this.buttonLabel.length > 0 ? VerticalAlign.Center : (this.text.length > 0 ? VerticalAlign.Top : VerticalAlign.Center))
    .stateStyles({
      pressed: { .backgroundColor(this.opens ? this.palette.hover : Color.Transparent) },
      normal: { .backgroundColor(Color.Transparent) },
    })
    .accessibilityGroup(this.buttonLabel.length === 0)
    .accessibilityText(this.buttonLabel.length === 0 ? this.spoken() : '')
    .accessibilityDescription(this.opens ? withStep(workflowRunCopy(this.lang).openStep, this.name) : '')
    .enabled(this.opens || this.buttonLabel.length > 0)
    .onClick((): void => {
      if (this.opens) this.onOpen();
    });
  }
}

/** Rows a long workflow keeps folded, behind one line that says how many. */
@Component
export struct WorkflowRunFoldRow {
  @Prop label: string = '';
  @Prop took: string = '';
  @Prop open: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  onToggle: () => void = () => {};

  build() {
    Row({ space: RUN_ICON_GAP_VP }) {
      Column() {
        KettuIcon({ icon: this.open ? 'chevron-down' : 'chevron-right', iconSize: 13, tint: this.palette.ink3 });
      }
      .width(RUN_ICON_COLUMN_VP)
      .alignItems(HorizontalAlign.Center);
      Text(this.label)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .layoutWeight(1);
      if (this.took.length > 0) {
        Text(this.took)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: RUN_TOUCH_VP })
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .borderRadius(10)
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(`${this.label}, ${this.open ? workflowRunCopy(this.lang).expanded : workflowRunCopy(this.lang).collapsed}`)
    .onClick((): void => this.onToggle());
  }
}

const FOCUS_AGAIN_MS: number = 160;

/** Answers not sent yet, by their field and question: folding the card or leaving keeps them. */
const answerDrafts: Map<string, string> = new Map<string, string>();

/** The field that opens under a step asking something. Its words go to the step's own session. */
@Component
export struct WorkflowRunAnswer {
  /** The question it answers: another question is another field. */
  @Prop asked: string = '';
  @Prop stepName: string = '';
  /** The id the page keeps clear of the keyboard. */
  @Prop fieldId: string = '';
  @Prop usable: boolean = true;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @State private text: string = '';
  @State private sending: boolean = false;
  private focused: boolean = false;
  /** Sends it; true once the computer has it. */
  onSend: (text: string) => Promise<boolean> = async (): Promise<boolean> => false;
  onCancel: () => void = () => {};
  onFieldFocus: (fieldId: string) => void = () => {};
  onFieldBlur: (fieldId: string) => void = () => {};

  aboutToAppear(): void {
    this.text = answerDrafts.get(this.draftKey()) ?? '';
  }

  private draftKey(): string {
    return `${this.fieldId}\n${this.asked}`;
  }

  private inputId(): string {
    return `${this.fieldId}:text`;
  }

  /** Brings the keyboard up. A field still on its way in refuses the focus, so it is asked again. */
  private takeFocus(tries: number): void {
    setTimeout((): void => {
      if (this.focused || tries <= 0) return;
      try { this.getUIContext().getFocusController().requestFocus(this.inputId()); } catch { /* Not there yet. */ }
      this.takeFocus(tries - 1);
    }, FOCUS_AGAIN_MS);
  }

  private write(next: string): void {
    this.text = next;
    if (next.length > 0) answerDrafts.set(this.draftKey(), next);
    else answerDrafts.delete(this.draftKey());
  }

  private async send(): Promise<void> {
    const words = this.text.trim();
    if (words.length === 0 || this.sending) return;
    this.sending = true;
    const draft = this.draftKey();
    try {
      if (await this.onSend(words)) answerDrafts.delete(draft);
    } finally {
      this.sending = false;
    }
  }

  build() {
    Column({ space: 2 }) {
      TextArea({ text: this.text, placeholder: withStep(workflowRunCopy(this.lang).answerField, this.stepName) })
        .id(this.inputId())
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .caretColor(this.palette.control)
        .backgroundColor(this.palette.subtle)
        .borderRadius(12)
        .padding({ left: 12, right: 12, top: 11, bottom: 11 })
        .constraintSize({ minHeight: RUN_TOUCH_VP, maxHeight: 140 })
        .enabled(!this.sending)
        .accessibilityText(withStep(workflowRunCopy(this.lang).answerField, this.stepName))
        .onChange((next: string): void => this.write(next))
        .onFocus((): void => {
          this.focused = true;
          this.onFieldFocus(this.fieldId);
        })
        .onBlur((): void => this.onFieldBlur(this.fieldId))
        .onAppear((): void => this.takeFocus(3))
        .onDisAppear((): void => this.onFieldBlur(this.fieldId));
      Row({ space: 4 }) {
        Blank();
        RunButton({
          label: workflowCopy(this.lang).cancel,
          look: 'quiet',
          usable: !this.sending,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onPress: (): void => this.onCancel(),
        });
        RunButton({
          label: workflowRunCopy(this.lang).send,
          look: 'primary',
          usable: this.usable && !this.sending && this.text.trim().length > 0,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onPress: (): void => { void this.send(); },
        });
      }
      .width('100%');
    }
    .id(this.fieldId)
    .width('100%')
    .padding({ left: 10 + RUN_ICON_COLUMN_VP + RUN_ICON_GAP_VP, right: 10, top: 2, bottom: 4 });
  }
}
