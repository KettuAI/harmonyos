// Inline permission approval card inside a session thread.

import type { PermissionOption, PermissionRequest } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { DiffBlock } from './DiffBlock';

@Component
export struct ApprovalCard {
  @Prop request: PermissionRequest;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  onRespond: (requestId: string, optionId: string) => void = () => {};

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.request.title)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.request.resolvedOptionId ? this.palette.ink2 : this.palette.att)
          .layoutWeight(1);

        if (this.request.resolvedOptionId) {
          Text(`${this.strings.approvalResolved}: ${this.request.resolvedOptionId}`)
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
        Text(this.request.summary)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%');
      }

      if (this.request.diff) {
        DiffBlock({
          diff: this.request.diff,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
        });
      }

      if (!this.request.resolvedOptionId) {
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
              .padding({ left: 14, right: 14 })
              .margin({ right: 8, bottom: 6 })
              .onClick(() => {
                this.onRespond(this.request.requestId, option.optionId);
              });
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
