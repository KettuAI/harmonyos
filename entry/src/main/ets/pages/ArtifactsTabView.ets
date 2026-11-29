// Artifacts tab aligned with Kettu for iOS ArtifactsView (ArkWeb sandbox viewer arrives in Batch 3).

import type { ArtifactSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';

@Component
export struct ArtifactsTabView {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;

  build() {
    Column({ space: 0 }) {
      Column({ space: 4 }) {
        Text(this.strings.tabArtifacts)
          .fontSize(scaledFont(20, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink);
        Text(this.strings.artifactsSubtitle)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 14, bottom: 12 });

      Scroll() {
        Column({ space: 10 }) {
          ForEach(this.store.artifacts, (art: ArtifactSummary) => {
            Row({ space: 12 }) {
              Column({ space: 4 }) {
                Text(art.title)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.ink);
                Text(`${art.hostName} · ${art.kind}`)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);

              Text('›')
                .fontSize(18)
                .fontColor(this.palette.faint);
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(14)
            .border({ width: 1, color: this.palette.lineSubtle });
          }, (art: ArtifactSummary) => art.id);
        }
        .padding({ left: 16, right: 16, bottom: 24 });
      }
      .layoutWeight(1)
      .width('100%');
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
