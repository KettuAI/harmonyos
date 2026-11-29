// Single entry renderer for a Kettu session thread (user bubble, streaming prose, tool step, approval, question).

import type { ThreadEntry } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { ApprovalCard } from './ApprovalCard';
import { DiffBlock } from './DiffBlock';
import { QuestionCard } from './QuestionCard';

@Component
export struct ThreadEntryView {
  @Prop entry: ThreadEntry;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @State toolExpanded: boolean = false;
  onResolvePermission: (requestId: string, optionId: string) => void = () => {};
  onSubmitQuestion: (requestId: string, selectedIds: string[]) => void = () => {};

  build() {
    Column() {
      if (this.entry.kind === 'user') {
        Row() {
          Blank()
          Text(this.entry.text ?? '')
            .fontSize(scaledFont(15, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(this.palette.subtle)
            .borderRadius(16)
            .constraintSize({ maxWidth: '86%' });
        }
        .width('100%');
      } else if (this.entry.kind === 'assistant') {
        Column({ space: 6 }) {
          Text(this.entry.text ?? '')
            .fontSize(scaledFont(15, this.textSizeIndex))
            .lineHeight(scaledFont(22, this.textSizeIndex))
            .fontColor(this.palette.prose)
            .width('100%');
          if (this.entry.streaming) {
            Row({ space: 6 }) {
              Circle().width(6).height(6).foregroundColor(this.palette.fox);
              Text('Streaming…')
                .fontSize(scaledFont(12, this.textSizeIndex))
                .fontColor(this.palette.threadMuted);
            }
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      } else if (this.entry.kind === 'tool' && this.entry.tool) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Circle()
              .width(7)
              .height(7)
              .foregroundColor(
                this.entry.tool.status === 'done'
                  ? this.palette.ok
                  : this.entry.tool.status === 'error'
                    ? this.palette.dangerStrong
                    : this.palette.fox
              );
            Text(this.entry.tool.name)
              .fontSize(scaledFont(13, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink2);
            Text(this.entry.tool.summary)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
            Text(this.toolExpanded ? '▾' : '▸')
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.faint);
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .onClick(() => {
            this.toolExpanded = !this.toolExpanded;
          });

          if (this.toolExpanded && this.entry.tool.diff) {
            DiffBlock({
              diff: this.entry.tool.diff,
              palette: this.palette,
              textSizeIndex: this.textSizeIndex,
            });
          } else if (this.toolExpanded && this.entry.tool.output) {
            Text(this.entry.tool.output)
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink2)
              .width('100%')
              .padding(10)
              .backgroundColor(this.palette.codeBlock)
              .borderRadius(10);
          }
        }
        .width('100%');
      } else if (this.entry.kind === 'permission' && this.entry.permission) {
        ApprovalCard({
          request: this.entry.permission,
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.textSizeIndex,
          onRespond: (requestId: string, optionId: string) => {
            this.onResolvePermission(requestId, optionId);
          },
        });
      } else if (this.entry.kind === 'question' && this.entry.question) {
        QuestionCard({
          question: this.entry.question,
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.textSizeIndex,
          onSubmit: (requestId: string, selectedIds: string[]) => {
            this.onSubmitQuestion(requestId, selectedIds);
          },
        });
      }
    }
    .width('100%');
  }
}
