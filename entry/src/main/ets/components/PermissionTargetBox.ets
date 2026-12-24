// The command, file, address or tool a permission request is about, the same wherever a request is
// shown: cut with a sign and whole on a tap, with the agent's own words marked beside it.

import {
  agentWordsText,
  missingTargetText,
  permissionNotes,
  permissionTarget,
  previewText,
  requestTitleText,
} from '@kettu/kit';
import type { PermissionNotes, PermissionRequest, PermissionTarget } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { requestStrings } from '../theme/RequestStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { RequestReasonBar } from './RequestCardParts';

/** A text the computer sent, cut to a preview until it is tapped. */
@Component
export struct ExpandableCode {
  @Prop @Watch('onContentChanged') content: string = '';
  @Prop startsOpen: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @State open: boolean = false;

  aboutToAppear(): void {
    this.open = this.startsOpen;
  }

  onContentChanged(): void {
    this.open = this.startsOpen;
  }

  private isCut(): boolean {
    return previewText(this.content).cut;
  }

  private toggleLabel(): string {
    const s = requestStrings(this.lang);
    if (this.open) return s.hideDetails;
    const preview = previewText(this.content);
    return s.targetShowAll.replace('{lines}', String(preview.lines)).replace('{n}', String(preview.characters));
  }

  build() {
    Column({ space: 6 }) {
      Text(this.open ? this.content : previewText(this.content).text)
        .fontSize(scaledFont(13, this.textSizeIndex))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink)
        .wordBreak(WordBreak.BREAK_ALL)
        .copyOption(this.open ? CopyOptions.LocalDevice : CopyOptions.None)
        .width('100%');
      if (this.isCut()) {
        Text(this.toggleLabel())
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.control)
          .width('100%')
          .padding({ top: 3, bottom: 3 })
          .onClick((): void => { this.open = !this.open; });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onClick((): void => { if (this.isCut() && !this.open) this.open = true; });
  }
}

@Component
export struct PermissionTargetBox {
  @Prop request: PermissionRequest;
  @Prop folder: string = '';
  /** Opened by a tap on a line that already showed the preview. */
  @Prop startsOpen: boolean = false;
  @Prop showNotes: boolean = true;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;

  private target(): PermissionTarget {
    return permissionTarget(this.request, this.folder);
  }

  private notes(): PermissionNotes {
    return permissionNotes(this.request, this.target());
  }

  private label(): string {
    const s = requestStrings(this.lang);
    const target = this.target();
    switch (target.kind) {
      case 'command': return s.targetCommand;
      case 'path': {
        const files = target.text.split('\n').length;
        return files > 1 ? s.targetFiles.replace('{n}', String(files)) : s.targetFile;
      }
      case 'url': return s.targetAddress;
      default: return s.targetTool;
    }
  }

  private isZh(): boolean {
    return this.lang === 'zh-CN';
  }

  @Builder
  private Label(kind: 'target' | 'input') {
    Text(kind === 'target' ? this.label() : requestStrings(this.lang).targetInput)
      .fontSize(scaledFont(11.5, this.textSizeIndex))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.palette.ink3);
  }

  build() {
    Column({ space: 9 }) {
      Column({ space: 5 }) {
        this.Label('target');
        if (this.target().missing) {
          Text(missingTargetText(this.target(), this.isZh()))
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .width('100%');
        } else {
          ExpandableCode({
            content: this.target().text,
            startsOpen: this.startsOpen,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
        if (this.target().inputMissing) {
          this.Label('input');
          Text(missingTargetText(this.target(), this.isZh()))
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontColor(this.palette.dangerStrong)
            .width('100%');
        } else if (this.target().detail.length > 0) {
          this.Label('input');
          ExpandableCode({
            content: this.target().detail,
            startsOpen: this.startsOpen,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 12, right: 12, top: 9, bottom: 9 })
      .backgroundColor(this.palette.codeBlock)
      .borderRadius(11)
      .border({ width: 0.5, color: this.palette.line });

      if (this.showNotes) {
        if (this.notes().title.length > 0) {
          RequestReasonBar({
            reason: requestTitleText(this.notes().title, this.isZh()),
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
          });
        }
        if (this.notes().reason.length > 0) {
          RequestReasonBar({
            reason: this.notes().reason,
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
          });
        }
        if (this.notes().agentWords.length > 0) {
          RequestReasonBar({
            reason: agentWordsText(this.notes().agentWords, this.isZh()),
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
          });
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }
}
