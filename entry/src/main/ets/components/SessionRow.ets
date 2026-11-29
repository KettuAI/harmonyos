// Session inbox list item matching Kettu for iOS hierarchy:
// Needs-you orange dot, title, agent/project/host metadata, and +added/-removed diff pill.

import type { SessionSummary } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';
import { StatusDot } from './FoxMark';

@Component
export struct SessionRow {
  @Prop session: SessionSummary;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  @Prop selected: boolean = false;
  onOpen: (sessionId: string) => void = () => {};

  private phaseColor(): string {
    if (this.session.phase === 'needs_you' || this.session.pendingRequestCount > 0) {
      return this.palette.attDot;
    }
    if (this.session.phase === 'running') {
      return this.palette.control;
    }
    if (this.session.phase === 'error') {
      return this.palette.dangerStrong;
    }
    return this.palette.faint;
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        StatusDot({ colorHex: this.phaseColor(), dotSize: 8 })
        Text(this.session.title)
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontWeight(this.session.unread ? 600 : FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

        if (this.session.pendingRequestCount > 0) {
          Text(`${this.session.pendingRequestCount}`)
            .fontSize(scaledFont(11, this.textSizeIndex))
            .fontWeight(600)
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette.attDot)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(999);
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.session.needsYouReason && this.session.needsYouReason.length > 0) {
        Text(this.session.needsYouReason)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.att)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 16 });
      }

      Row({ space: 8 }) {
        Text(`${this.session.hostName} · ${this.session.projectName}`)
          .fontSize(scaledFont(12, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

        Text(this.session.agentName)
          .fontSize(scaledFont(11, this.textSizeIndex))
          .fontColor(this.palette.info)
          .backgroundColor(this.palette.infoTint)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6);

        if (this.session.diffStat) {
          Row({ space: 4 }) {
            Text(`+${this.session.diffStat.added}`)
              .fontSize(scaledFont(11, this.textSizeIndex))
              .fontColor(this.palette.added);
            Text(`-${this.session.diffStat.removed}`)
              .fontSize(scaledFont(11, this.textSizeIndex))
              .fontColor(this.palette.removed);
          }
        }
      }
      .width('100%')
      .padding({ left: 16 })
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.selected ? this.palette.selected : this.palette.card)
    .borderRadius(14)
    .border({
      width: 1,
      color: this.session.phase === 'needs_you' ? this.palette.attRing : this.palette.lineSubtle,
    })
    .onClick(() => {
      this.onOpen(this.session.id);
    });
  }
}
