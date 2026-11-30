// Inline permission approval card inside a session thread.

import { parseMarkdown } from '@kettu/kit';
import type { PermissionOption, PermissionRequest } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { DiffBlock } from './DiffBlock';
import { MarkdownText } from './MarkdownText';
import { sessionStrings } from '../theme/SessionStrings';

@Component
export struct ApprovalCard {
  @Prop request: PermissionRequest;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = true;
  @State note: string = '';
  @State submitting: boolean = false;
  onRespond: (requestId: string, optionId: string, note?: string) => Promise<void> = async () => {};

  private async respond(option: PermissionOption): Promise<void> {
    this.submitting = true;
    try {
      await this.onRespond(this.request.requestId, option.optionId, option.takesNote ? this.note : undefined);
    } finally {
      this.submitting = false;
    }
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.request.title)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.request.resolvedOptionId ? this.palette.ink2 : this.palette.att)
          .layoutWeight(1);

        if (this.request.resolvedOptionId) {
          Text(this.request.resultLabel || this.strings.approvalResolved)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontColor(this.palette.success)
            .backgroundColor(this.palette.successTint)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(999);
        }
      }
      .width('100%');

      if (this.request.command && this.request.command.length > 0) {
        Text(`$ ${this.request.command}`)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontFamily(MONO_FONT_FAMILY)
          .fontColor(this.palette.ink)
          .width('100%')
          .padding(10)
          .backgroundColor(this.palette.codeBlock)
          .borderRadius(10);
      }

      if (this.request.summary.length > 0) {
        MarkdownText({ blocks: parseMarkdown(this.request.summary), palette: this.palette,
          language: this.strings.language, textSizeIndex: this.textSizeIndex });
      }

      if (this.request.diff) {
        DiffBlock({
          diff: this.request.diff,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
        });
      }

      if (!this.request.resolvedOptionId) {
        if (this.request.options.some((option: PermissionOption): boolean => option.takesNote === true)) {
          TextArea({ text: this.note, placeholder: sessionStrings(this.strings.language).note })
            .constraintSize({ minHeight: 40, maxHeight: 95 }).fontColor(this.palette.ink).backgroundColor(this.palette.card)
            .enabled(this.online && !this.submitting).onChange((text: string): void => { this.note = text; });
        }
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
          ForEach(this.request.options, (option: PermissionOption) => {
            Button(option.label)
              .fontSize(scaledFont(13, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(
                option.tone === 'primary'
                  ? this.palette.primaryInk
                  : option.tone === 'danger'
                    ? this.palette.danger
                    : this.palette.ink
              )
              .backgroundColor(
                option.tone === 'primary'
                  ? this.palette.primaryBg
                  : option.tone === 'danger'
                    ? this.palette.dangerTint
                    : this.palette.subtle
              )
              .borderRadius(10)
              .height(36)
              .enabled(this.online && !this.submitting)
              .padding({ left: 14, right: 14 })
              .margin({ right: 8, bottom: 6 })
              .onClick((): void => { void this.respond(option); });
          }, (option: PermissionOption) => option.optionId);
        }
        .width('100%');
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.request.resolvedOptionId ? this.palette.card : this.palette.attTint)
    .borderRadius(16)
    .border({
      width: 1,
      color: this.request.resolvedOptionId ? this.palette.line : this.palette.attRing,
    });
  }
}
