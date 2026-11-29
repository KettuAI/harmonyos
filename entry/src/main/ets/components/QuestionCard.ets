// Structured single/multi-choice agent question card inside a session thread.

import type { AgentQuestion, QuestionChoice } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';

@Component
export struct QuestionCard {
  @Prop question: AgentQuestion;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @State localSelected: string[] = [];
  onSubmit: (requestId: string, selectedIds: string[]) => void = () => {};

  aboutToAppear(): void {
    this.localSelected = this.question.selectedIds.slice();
  }

  private toggleChoice(id: string): void {
    if (this.question.submitted) {
      return;
    }
    if (this.question.multiSelect) {
      if (this.localSelected.includes(id)) {
        this.localSelected = this.localSelected.filter((item) => item !== id);
      } else {
        this.localSelected = [...this.localSelected, id];
      }
    } else {
      this.localSelected = [id];
    }
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.question.prompt)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.ink)
          .layoutWeight(1);

        if (this.question.submitted) {
          Text(this.strings.questionSubmitted)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontColor(this.palette.success)
            .backgroundColor(this.palette.successTint)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(999);
        }
      }
      .width('100%');

      ForEach(this.question.choices, (choice: QuestionChoice) => {
        Column({ space: 3 }) {
          Text(choice.label)
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.localSelected.includes(choice.id) ? this.palette.control : this.palette.ink);
          if (choice.description && choice.description.length > 0) {
            Text(choice.description)
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(11)
        .backgroundColor(
          this.localSelected.includes(choice.id) ? this.palette.controlTint : this.palette.card
        )
        .borderRadius(12)
        .border({
          width: 1,
          color: this.localSelected.includes(choice.id) ? this.palette.control : this.palette.line,
        })
        .onClick(() => {
          this.toggleChoice(choice.id);
        });
      }, (choice: QuestionChoice) => choice.id);

      if (!this.question.submitted) {
        Button(this.strings.questionSubmit)
          .width('100%')
          .height(38)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.primaryBg)
          .borderRadius(10)
          .enabled(this.localSelected.length > 0)
          .opacity(this.localSelected.length > 0 ? 1 : 0.45)
          .onClick(() => {
            if (this.localSelected.length > 0) {
              this.onSubmit(this.question.requestId, this.localSelected.slice());
            }
          });
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.question.submitted ? this.palette.card : this.palette.planPaper)
    .borderRadius(16)
    .border({
      width: 1,
      color: this.question.submitted ? this.palette.line : this.palette.attRing,
    });
  }
}
