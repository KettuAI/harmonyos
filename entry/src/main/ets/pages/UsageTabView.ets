// Usage & Plan Limits tab aligned with Kettu for iOS UsageView.

import type { UsagePlanLimit } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';

@Component
export struct UsageTabView {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  // Room kept clear below the last card for the floating dock.
  @Prop bottomSpace: number = 96;
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  private scroller: Scroller = new Scroller();

  private limitColor(percent: number): string {
    if (percent >= 90) {
      return this.palette.limitBad;
    }
    if (percent >= 70) {
      return this.palette.limitWarn;
    }
    return this.palette.limitOk;
  }

  build() {
    Column({ space: 0 }) {
      Column({ space: 4 }) {
        Text(this.strings.tabUsage)
          .fontSize(scaledFont(20, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink);
        Text(this.strings.usageSubtitle)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 14, bottom: 12 });

      Scroll(this.scroller) {
        Column({ space: 12 }) {
          Text(this.strings.planLimitsHeader)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink3)
            .width('100%')
            .padding({ left: 4 });

          ForEach(this.store.planLimits, (limit: UsagePlanLimit) => {
            Column({ space: 10 }) {
              Row() {
                Column({ space: 2 }) {
                  Text(limit.agentName)
                    .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                    .fontWeight(600)
                    .fontColor(this.palette.ink);
                  Text(`${limit.windowLabel} · ${this.strings.resetsInPrefix}${limit.resetsIn}`)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);

                Text(`${limit.usedPercent}%`)
                  .fontSize(scaledFont(16, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.limitColor(limit.usedPercent));
              }
              .width('100%');

              Progress({ value: limit.usedPercent, total: 100, type: ProgressType.Linear })
                .width('100%')
                .height(8)
                .color(this.limitColor(limit.usedPercent))
                .backgroundColor(this.palette.ringTrack);
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(16)
            .border({ width: 1, color: this.palette.lineSubtle });
          }, (limit: UsagePlanLimit) => limit.id);
        }
        .padding({ left: 16, right: 16, bottom: this.bottomSpace });
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .onDidScroll((_x: number, y: number) => {
        this.onDockScroll(y, this.scroller.currentOffset().yOffset <= 1);
      })
      .width('100%');
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
