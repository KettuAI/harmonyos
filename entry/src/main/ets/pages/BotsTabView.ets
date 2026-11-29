// Bots tab aligned with Kettu for iOS BotsListView.

import type { BotSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';

@Component
export struct BotsTabView {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  // Room kept clear below the last card for the floating dock.
  @Prop bottomSpace: number = 96;
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  private scroller: Scroller = new Scroller();

  build() {
    Column({ space: 0 }) {
      Column({ space: 4 }) {
        Text(this.strings.tabBots)
          .fontSize(scaledFont(20, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink);
        Text(this.strings.botsSubtitle)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 14, bottom: 12 });

      Scroll(this.scroller) {
        Column({ space: 10 }) {
          ForEach(this.store.bots, (bot: BotSummary) => {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Circle()
                  .width(8)
                  .height(8)
                  .foregroundColor(bot.status === 'active' ? this.palette.online : this.palette.faint);
                Text(bot.name)
                  .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
                Text(bot.hostName)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .width('100%');

              Text(bot.role)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .width('100%');

              Text(bot.lastSummary)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .width('100%');

              Row({ space: 6 }) {
                ForEach(bot.channels, (ch: string) => {
                  Text(ch)
                    .fontSize(scaledFont(11, this.store.textSizeIndex))
                    .fontColor(this.palette.info)
                    .backgroundColor(this.palette.infoTint)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(6);
                }, (ch: string) => `${bot.id}-${ch}`);
              }
              .width('100%');
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(16)
            .border({ width: 1, color: this.palette.lineSubtle });
          }, (bot: BotSummary) => bot.id);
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
