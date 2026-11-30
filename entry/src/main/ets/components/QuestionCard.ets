import type { AgentQuestion, QuestionAnswer, QuestionChoice, QuestionPrompt } from '@kettu/kit';
import { selectQuestionChoice, writeQuestionText } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';

@Component
export struct QuestionCard {
  @Prop question: AgentQuestion;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = true;
  @State answers: QuestionAnswer[] = [];
  @State submitting: boolean = false;
  onSubmit: (requestId: string, answers: QuestionAnswer[]) => Promise<void> = async () => {};

  private answer(index: number): QuestionAnswer {
    return this.answers.find((answer: QuestionAnswer): boolean => answer.question === index) ??
      { question: index, choices: [] };
  }

  private save(answer: QuestionAnswer): void {
    this.answers = this.answers.filter((item: QuestionAnswer): boolean => item.question !== answer.question).concat([answer]);
  }

  private toggle(prompt: QuestionPrompt, index: number, choice: number): void {
    if (this.question.submitted || this.submitting || !this.online) return;
    this.save(selectQuestionChoice(this.answer(index), choice, prompt.multiSelect));
  }

  private async send(): Promise<void> {
    this.submitting = true;
    try {
      await this.onSubmit(this.question.requestId, this.answers.filter((answer: QuestionAnswer): boolean =>
        answer.choices.length > 0 || (answer.text?.trim().length ?? 0) > 0));
    } finally {
      this.submitting = false;
    }
  }

  @Builder
  private Prompt(prompt: QuestionPrompt, index: number) {
    Column({ space: 6 }) {
      Text(prompt.prompt).fontSize(scaledFont(14, this.textSizeIndex)).fontWeight(600)
        .fontColor(this.palette.ink).width('100%');
      ForEach(prompt.choices, (choice: QuestionChoice, choiceIndex: number) => {
        Column({ space: 3 }) {
          Text(choice.label).fontSize(scaledFont(13.5, this.textSizeIndex)).fontWeight(FontWeight.Medium)
            .fontColor(this.answer(index).choices.includes(choiceIndex) ? this.palette.control : this.palette.ink);
          if (choice.description) {
            Text(choice.description).fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.ink3);
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding(10).borderRadius(10)
          .backgroundColor(this.answer(index).choices.includes(choiceIndex) ? this.palette.controlTint : this.palette.card)
          .border({ width: 1, color: this.answer(index).choices.includes(choiceIndex) ? this.palette.control : this.palette.line })
          .onClick((): void => this.toggle(prompt, index, choiceIndex));
      }, (choice: QuestionChoice): string => choice.id);
      if (prompt.allowsText || prompt.secret || prompt.choices.length === 0) {
        TextInput({ text: this.answer(index).text ?? '', placeholder: sessionStrings(this.strings.language).customAnswer })
          .type(prompt.secret ? InputType.Password : InputType.Normal)
          .fontColor(this.palette.ink).backgroundColor(this.palette.card).enabled(this.online && !this.submitting)
          .onChange((text: string): void => this.save(writeQuestionText(this.answer(index), text, prompt.multiSelect)));
      }
    }.width('100%');
  }

  build() {
    Column({ space: 10 }) {
      if (this.question.submitted) {
        Text(this.question.prompt).fontSize(scaledFont(14, this.textSizeIndex)).fontColor(this.palette.ink2);
        Text(this.strings.questionSubmitted).fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.success);
      } else {
        ForEach(this.question.prompts ?? [this.question], (prompt: QuestionPrompt, index: number) => {
          this.Prompt(prompt, index);
        }, (_prompt: QuestionPrompt, index: number): string => String(index));
        Button(this.answers.some((answer: QuestionAnswer): boolean => answer.choices.length > 0 || !!answer.text?.trim()) ?
          this.strings.questionSubmit : sessionStrings(this.strings.language).skip)
          .width('100%').height(38).fontSize(scaledFont(14, this.textSizeIndex)).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk).backgroundColor(this.palette.primaryBg).borderRadius(10)
          .enabled(this.online && !this.submitting).onClick((): void => { void this.send(); });
      }
    }.width('100%').padding(14).backgroundColor(this.question.submitted ? this.palette.card : this.palette.planPaper)
      .borderRadius(16).border({ width: 1, color: this.question.submitted ? this.palette.line : this.palette.attRing });
  }
}
