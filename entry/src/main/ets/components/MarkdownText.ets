import { common } from '@kit.AbilityKit';
import { tokenizeCodeLine } from '@kettu/kit';
import type { MarkdownBlock, MarkdownSpan, SyntaxToken } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import type { AppLanguage } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';

@Component
struct MarkdownCode {
  @Prop code: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @State expanded: boolean = false;

  private tokenColor(kind: string): string {
    switch (kind) {
      case 'keyword': return this.palette.violet;
      case 'string': return this.palette.added;
      case 'number': return this.palette.att;
      case 'type': return this.palette.control;
      case 'comment': return this.palette.faint;
      default: return this.palette.ink;
    }
  }

  private lines(): string[] {
    const lines = this.code.split('\n');
    return this.expanded || lines.length <= 20 ? lines : lines.slice(0, 9);
  }

  build() {
    Column({ space: 0 }) {
      Scroll() {
        Column({ space: 3 }) {
          ForEach(this.lines(), (line: string, index: number) => {
            Text() {
              ForEach(tokenizeCodeLine(line.length > 0 ? line : ' '), (token: SyntaxToken) => {
                Span(token.text).fontColor(this.tokenColor(token.kind));
              }, (_token: SyntaxToken, tokenIndex: number): string => String(tokenIndex));
            }
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .maxLines(1);
          }, (line: string, index: number): string => `${index}:${line}`);
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%');
      if (this.code.split('\n').length > 20) {
        Button(this.expanded ? sessionStrings(this.language).showLess :
          this.language === 'zh-CN' ? `显示其余 ${this.code.split('\n').length - 9} 行` : `Show ${this.code.split('\n').length - 9} more lines`)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .height(32).fontColor(this.palette.control).backgroundColor(this.palette.codeBlock)
          .onClick((): void => { this.expanded = !this.expanded; });
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%').borderRadius(12).clip(true).backgroundColor(this.palette.codeBlock);
  }
}

@Component
export struct MarkdownText {
  @Prop blocks: MarkdownBlock[] = [];
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop user: boolean = false;

  private openLink(url: string): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined) void context.openLink(url).catch((): void => {});
  }

  @Builder
  private Inline(spans: MarkdownSpan[], font: number, bold: boolean) {
    Text() {
      Repeat<MarkdownSpan>(spans).each((item: RepeatItem<MarkdownSpan>) => {
        if (item.item.style === 'code') {
          Span(`\u2009${item.item.text}\u2009`)
            .fontFamily(MONO_FONT_FAMILY)
            .fontSize(scaledFont(this.user ? 13.5 : 14.5, this.textSizeIndex))
            .textBackgroundStyle({ color: this.palette.codeInlineBg, radius: 4 })
            .fontColor(this.palette.codeInline);
        } else if (item.item.style === 'link') {
          Span(item.item.text)
            .decoration({ type: TextDecorationType.Underline })
            .fontColor(this.palette.control)
            .onClick((): void => this.openLink(item.item.url ?? ''));
        } else {
          Span(item.item.text)
            .fontWeight(bold || item.item.style === 'strong' ? FontWeight.Medium : FontWeight.Normal)
            .fontStyle(item.item.style === 'emphasis' ? FontStyle.Italic : FontStyle.Normal)
            .decoration({ type: item.item.style === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None })
            .fontColor(bold || item.item.style === 'strong' || this.user ? this.palette.ink : this.palette.prose);
        }
      });
    }
    .fontSize(scaledFont(font, this.textSizeIndex))
    .lineHeight(scaledFont(this.user ? 21 : font * 1.65, this.textSizeIndex))
    .copyOption(CopyOptions.LocalDevice);
  }

  @Builder
  private Block(block: MarkdownBlock) {
    if (block.kind === 'code') {
      MarkdownCode({ code: block.code, palette: this.palette, language: this.language, textSizeIndex: this.textSizeIndex });
    } else if (block.kind === 'table' && block.rows !== undefined) {
      Scroll() {
        Column() {
          ForEach(block.rows, (row: MarkdownSpan[][], rowIndex: number) => {
            Row() {
              ForEach(row, (cell: MarkdownSpan[], index: number) => {
                Column() {
                  this.Inline(cell, 13, rowIndex === 0);
                }
                .width(134).alignItems(HorizontalAlign.Start).padding(8)
                .border({ width: { bottom: 0.5, right: 0.5 }, color: this.palette.line });
              }, (_cell: MarkdownSpan[], index: number): string => String(index));
            }
            .backgroundColor(rowIndex === 0 ? this.palette.subtle : this.palette.card);
          }, (_row: MarkdownSpan[][], index: number): string => String(index));
        }
      }.scrollable(ScrollDirection.Horizontal).align(Alignment.Start).width('100%');
    } else if (block.kind === 'list' || block.kind === 'quote') {
      Row({ space: block.kind === 'list' ? 8 : 12 }) {
        if (block.kind === 'list') {
          Text(block.marker).fontColor(this.palette.ink2).fontSize(scaledFont(15, this.textSizeIndex));
        }
        Column() {
          this.Inline(block.spans, 16, false);
        }.layoutWeight(1).alignItems(HorizontalAlign.Start);
      }
      .alignItems(VerticalAlign.Top).width('100%')
      .padding({ left: block.kind === 'list' ? (block.level ?? 0) * 18 : 12 })
      .border({ width: { left: block.kind === 'quote' ? 2 : 0 }, color: this.palette.threadRail });
    } else if (block.kind === 'rule') {
      Divider().color(this.palette.line).width('100%');
    } else {
      this.Inline(block.spans, block.kind === 'heading' && (block.level ?? 0) <= 2 ? 17 : 16, block.kind === 'heading');
    }
  }

  build() {
    Column({ space: 8 }) {
      Repeat<MarkdownBlock>(this.blocks).each((item: RepeatItem<MarkdownBlock>) => {
        this.Block(item.item);
      });
    }
    .alignItems(HorizontalAlign.Start);
  }
}
