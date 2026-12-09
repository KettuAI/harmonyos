// Dual-section BotDeleteSheet — 1:1 port of Kettu for iOS BotDeleteSheet.swift:
// Clearly separates "Will be deleted" vs "Will stay", offers keepSessions toggle,
// one-tap .zip export first (store.exportBot + saveBotExportZip), and Delete <Bot> confirmation.

import { common } from '@kit.AbilityKit';
import type { BotView } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { botV2Strings } from '../theme/BotV2Strings';
import { scaledFont } from '../theme/Typography';
import { saveBotExportZip } from './BotV2Parts';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct BotDeleteSheet {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop bot: BotView;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';

  @State keepSessions: boolean = true;
  @State exporting: boolean = false;
  @State deleting: boolean = false;
  @State errorMsg: string = '';

  onDismiss: () => void = () => {};
  onDeleted: () => void = () => {};

  private async exportFirst(): Promise<void> {
    if (this.exporting || this.deleting) return;
    this.exporting = true;
    this.errorMsg = '';
    try {
      const res = await this.store.exportBot(this.hostId, this.bot.id);
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const saved = await saveBotExportZip(ctx, res);
      if (saved.length > 0) {
        this.store.showToast(botV2Strings(this.lang).exportedZipToast.replace('{file}', res.fileName), '', undefined, 'download');
      }
    } catch (error) {
      this.errorMsg = (error as Error).message;
    } finally {
      this.exporting = false;
    }
  }

  private async performDelete(): Promise<void> {
    if (this.deleting) return;
    this.deleting = true;
    this.errorMsg = '';
    try {
      await this.store.deleteBot(this.hostId, this.bot.id, this.keepSessions);
      this.onDismiss();
      this.onDeleted();
    } catch (error) {
      this.errorMsg = (error as Error).message;
    } finally {
      this.deleting = false;
    }
  }

  @Builder
  private BulletRow(icon: string, tint: string, text: string) {
    Row({ space: 9 }) {
      KettuIcon({ icon, iconSize: 14, tint });
      Text(text)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .layoutWeight(1);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#55000000')
        .onClick((): void => { if (!this.deleting) this.onDismiss(); });

      Column({ space: 12 }) {
        Column()
          .width(36)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.palette.faint)
          .margin({ top: 10 });

        Row() {
          Text(botV2Strings(this.lang).deleteBotTitle.replace('{name}', this.bot.name))
            .fontSize(scaledFont(17, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .layoutWeight(1);
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'close', iconSize: 14, tint: this.palette.ink2 });
          }
          .width(30)
          .height(30)
          .borderRadius(15)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => { if (!this.deleting) this.onDismiss(); });
        }
        .width('100%')
        .padding({ left: 18, right: 16 });

        Scroll() {
          Column({ space: 12 }) {
            // Will be deleted
            Column({ space: 8 }) {
              Text(botV2Strings(this.lang).willBeDeletedHeader)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.dangerStrong);
              this.BulletRow('trash', this.palette.dangerStrong, botV2Strings(this.lang).deleteItemProfileAndRole);
              this.BulletRow('brain', this.palette.dangerStrong, botV2Strings(this.lang).deleteItemMemoryAndSpace);
              this.BulletRow('plug', this.palette.dangerStrong, botV2Strings(this.lang).deleteItemEntriesAndWebhooks);
              if (!this.keepSessions) {
                this.BulletRow('chat', this.palette.dangerStrong, botV2Strings(this.lang).deleteItemChatsAndWork);
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(13)
            .backgroundColor(this.palette.dangerTint)
            .borderRadius(14);

            // Will stay
            Column({ space: 8 }) {
              Text(botV2Strings(this.lang).willStayHeader)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ok);
              this.BulletRow('folder', this.palette.ok, botV2Strings(this.lang).stayItemProjectFiles);
              if (this.keepSessions) {
                this.BulletRow('chat', this.palette.ok, botV2Strings(this.lang).stayItemHistorySessions);
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(13)
            .backgroundColor(this.palette.subtle)
            .borderRadius(14);

            // Keep sessions toggle
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(botV2Strings(this.lang).keepHistoricalSessionsLabel)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                Text(botV2Strings(this.lang).keepHistoricalSessionsBody)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);

              Toggle({ type: ToggleType.Switch, isOn: this.keepSessions })
                .selectedColor(this.palette.control)
                .onChange((v: boolean): void => { this.keepSessions = v; });
            }
            .width('100%')
            .padding(13)
            .backgroundColor(this.palette.subtle)
            .borderRadius(14);

            if (this.errorMsg.length > 0) {
              Text(this.errorMsg)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.danger)
                .width('100%');
            }

            // Export first button
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                if (this.exporting) {
                  TurnDots({ phase: 'chase', color: this.palette.ink, dotGridSize: 12, reduceMotion: this.store.reduceMotion });
                } else {
                  KettuIcon({ icon: 'download', iconSize: 15, tint: this.palette.ink });
                }
                Text(botV2Strings(this.lang).exportZipFirst)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
              }
            }
            .width('100%')
            .height(42)
            .backgroundColor(this.palette.subtle)
            .borderRadius(12)
            .enabled(!this.exporting && !this.deleting)
            .onClick((): void => { void this.exportFirst(); });

            // Destructive delete button
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                if (this.deleting) {
                  TurnDots({ phase: 'chase', color: '#FFFFFF', dotGridSize: 12, reduceMotion: this.store.reduceMotion });
                }
                Text(botV2Strings(this.lang).deleteNamedBotAction.replace('{name}', this.bot.name))
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF');
              }
            }
            .width('100%')
            .height(44)
            .backgroundColor(this.palette.dangerStrong)
            .borderRadius(13)
            .enabled(!this.deleting && !this.exporting)
            .onClick((): void => { void this.performDelete(); });
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 26 + this.bottomInset });
        }
        .scrollBar(BarState.Off)
        .constraintSize({ maxHeight: 500 });
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius({ topLeft: 24, topRight: 24 })
      .border({ width: { top: 0.5 }, color: this.palette.line });
    }
    .width('100%')
    .height('100%');
  }
}
