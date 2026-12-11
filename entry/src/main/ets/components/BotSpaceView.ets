// Bot Space view + BotSpaceFilePreview —
// 1:1 port of Kettu for iOS BotSpaceView in BotSpaceAndRecordViews.swift (PRs #130, #142):
// - Compact path & total size summary card + Reveal on host computer button.
// - 3 non-empty sections: Notes, From you (with system file picker upload -> bots.spaceAdd),
//   and Temp (with Clean action -> bots.workspaceClean).
// - Read-only file preview modal (bots.workspaceRead) + copy & reveal.

import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { botSpaceTotalFileCount, emptyBotSpaceList } from '@kettu/kit';
import type {
  BotSpaceList,
  BotView,
  BotWorkspaceEntry,
  BotWorkspaceFileContent,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { attachmentName, pickAttachments } from '../state/AttachmentPicker';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { botV2Strings, byteSizeText, relativeTimeText } from '../theme/BotV2Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { BotDetailEmptyStage, copyPlainText } from './BotV2Parts';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct BotSpaceView {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop bot: BotView;
  @Prop @Watch('onExternalUploadTrigger') uploadTrigger: number = 0;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;

  @State space: BotSpaceList = emptyBotSpaceList('');
  @State loading: boolean = false;
  @State loadError: string = '';
  @State uploading: boolean = false;
  @State cleaning: boolean = false;

  // Read-only preview modal
  @State previewEntry: BotWorkspaceEntry | null = null;
  @State previewContent: BotWorkspaceFileContent | null = null;
  @State previewLoading: boolean = false;
  @State previewError: string = '';

  aboutToAppear(): void {
    void this.reloadSpace();
  }

  onExternalUploadTrigger(): void {
    if (this.uploadTrigger > 0) {
      void this.uploadFile();
    }
  }

  private hostOnline(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private async reloadSpace(): Promise<void> {
    if (!this.hostOnline()) return;
    this.loading = true;
    this.loadError = '';
    try {
      this.space = await this.store.botSpaceList(this.hostId, this.bot.id);
    } catch (error) {
      this.loadError = (error as Error).message;
    } finally {
      this.loading = false;
    }
  }

  private async openPreview(entry: BotWorkspaceEntry): Promise<void> {
    if (entry.kind === 'folder' || !this.hostOnline()) return;
    this.previewEntry = entry;
    this.previewContent = null;
    this.previewError = '';
    this.previewLoading = true;
    try {
      this.previewContent = await this.store.botWorkspaceRead(this.hostId, this.bot.id, entry.path);
    } catch (error) {
      this.previewError = (error as Error).message;
    } finally {
      this.previewLoading = false;
    }
  }

  private async uploadFile(): Promise<void> {
    if (!this.hostOnline() || this.uploading) return;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const uris = await pickAttachments('files', 1, ctx);
      if (uris.length === 0) return;
      const uri = uris[0];
      const name = attachmentName(uri);
      this.uploading = true;
      const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      let bytes = new Uint8Array(0);
      try {
        const stat = fileIo.statSync(file.fd);
        const cap = Math.min(stat.size, 8 * 1024 * 1024);
        const buf = new ArrayBuffer(cap);
        const readLen = fileIo.readSync(file.fd, buf);
        bytes = new Uint8Array(buf, 0, readLen);
      } finally {
        fileIo.closeSync(file);
      }
      await this.store.botSpaceAdd(this.hostId, this.bot.id, name, bytes);
      this.store.showToast(botV2Strings(this.lang).uploadedFileToast.replace('{name}', name), '', undefined, 'upload');
      await this.reloadSpace();
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    } finally {
      this.uploading = false;
    }
  }

  private async cleanTemp(): Promise<void> {
    if (!this.hostOnline() || this.cleaning) return;
    this.cleaning = true;
    try {
      const removed = await this.store.botWorkspaceClean(this.hostId, this.bot.id, 'tmp');
      this.store.showToast(botV2Strings(this.lang).cleanedTempToast.replace('{n}', String(removed)), '', undefined, 'trash');
      await this.reloadSpace();
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    } finally {
      this.cleaning = false;
    }
  }

  private async revealPath(path?: string): Promise<void> {
    if (!this.hostOnline()) return;
    try {
      await this.store.botWorkspaceReveal(this.hostId, this.bot.id, path);
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    }
  }

  @Builder
  private FileRow(entry: BotWorkspaceEntry) {
    Row({ space: 10 }) {
      KettuIcon({
        icon: entry.kind === 'folder' ? 'folder' : 'file',
        iconSize: 16,
        tint: entry.kind === 'folder' ? this.palette.folder : this.palette.ink2,
      });
      Column({ space: 2 }) {
        Text(entry.name)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Text(`${byteSizeText(entry.size)} · ${relativeTimeText(entry.updatedAt, this.lang)}`)
          .fontSize(scaledFont(11.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      if (entry.kind === 'file') {
        KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.faint });
      }
    }
    .width('100%')
    .padding({ left: 13, right: 13, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => { void this.openPreview(entry); });
  }

  @Builder
  private SectionGroup(title: string, entries: BotWorkspaceEntry[], actionLabel: string, onAction: () => void) {
    Column({ space: 4 }) {
      Row() {
        Text(`${title} (${entries.length})`)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3)
          .layoutWeight(1);
        if (actionLabel.length > 0 && this.hostOnline()) {
          Text(actionLabel)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control)
            .onClick((): void => onAction());
        }
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 8, bottom: 2 });

      if (entries.length > 0) {
        Column({ space: 0 }) {
          ForEach(entries, (entry: BotWorkspaceEntry, idx: number) => {
            if (idx > 0) {
              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 39 });
            }
            this.FileRow(entry);
          }, (entry: BotWorkspaceEntry): string => `sf-${entry.path}-${entry.updatedAt}`);
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius(14)
        .border({ width: 0.5, color: this.palette.line });
      }
    }
    .width('100%');
  }

  @Builder
  private PreviewModal() {
    if (this.previewEntry !== null) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#55000000')
          .onClick((): void => { this.previewEntry = null; });

        Column({ space: 10 }) {
          Column()
            .width(36)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.palette.faint)
            .margin({ top: 10 });

          Row({ space: 8 }) {
            Column({ space: 1 }) {
              Text(this.previewEntry.name)
                .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Text(`${byteSizeText(this.previewEntry.size)} · ${this.previewEntry.path}`)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);

            if (this.previewContent !== null && !this.previewContent.binary) {
              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'copy', iconSize: 14, tint: this.palette.ink2 });
              }
              .width(30)
              .height(30)
              .borderRadius(15)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => {
                copyPlainText(this.previewContent!.content);
                this.store.showToast(botV2Strings(this.lang).copiedAction, '', undefined, 'copy');
              });
            }

            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'close', iconSize: 14, tint: this.palette.ink2 });
            }
            .width(30)
            .height(30)
            .borderRadius(15)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => { this.previewEntry = null; });
          }
          .width('100%')
          .padding({ left: 18, right: 16 });

          Scroll() {
            Column({ space: 8 }) {
              if (this.previewLoading) {
                Row() {
                  TurnDots({
                    phase: 'chase',
                    color: this.palette.control,
                    dotGridSize: 16,
                    reduceMotion: this.store.reduceMotion,
                  });
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .padding({ top: 36, bottom: 36 });
              } else if (this.previewError.length > 0) {
                Text(this.previewError)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.danger)
                  .width('100%');
              } else if (this.previewContent !== null) {
                if (this.previewContent.binary) {
                  Text(botV2Strings(this.lang).binaryFileNote)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .width('100%')
                    .padding({ top: 20, bottom: 20 })
                    .textAlign(TextAlign.Center);
                } else {
                  Text(this.previewContent.content)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink)
                    .width('100%');
                  if (this.previewContent.truncated) {
                    Text(botV2Strings(this.lang).fileTruncatedNote)
                      .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .width('100%');
                  }
                }
              }
            }
            .width('100%')
            .padding({ left: 18, right: 18, bottom: 26 + this.bottomInset });
          }
          .scrollBar(BarState.Off)
          .constraintSize({ maxHeight: 460 });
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

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      List({ space: 10 }) {
        // Summary card: displayPath + total size + Reveal button
        ListItem() {
          Row({ space: 10 }) {
            KettuIcon({ icon: 'folder-open', iconSize: 18, tint: this.palette.folder });
            Column({ space: 2 }) {
              Text(this.space.displayPath.length > 0 ? this.space.displayPath : botV2Strings(this.lang).botSpace)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Text(`${botSpaceTotalFileCount(this.space)} · ${byteSizeText(this.space.totalBytes)}`)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);

            if (this.hostOnline()) {
              Text(botV2Strings(this.lang).revealOnHost)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control)
                .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                .backgroundColor(this.palette.controlTint)
                .borderRadius(9)
                .onClick((): void => { void this.revealPath(); });
            }
          }
          .width('100%')
          .padding(13)
          .backgroundColor(this.palette.card)
          .borderRadius(14)
          .border({ width: 0.5, color: this.palette.line })
          .alignItems(VerticalAlign.Center);
        }

        if (this.loading && botSpaceTotalFileCount(this.space) === 0) {
          ListItem() {
            Row() {
              TurnDots({
                phase: 'chase',
                color: this.palette.control,
                dotGridSize: 16,
                reduceMotion: this.store.reduceMotion,
              });
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 44, bottom: 44 });
          }
        } else if (this.loadError.length > 0) {
          ListItem() {
            Text(this.loadError)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.danger)
              .padding(12)
              .width('100%')
              .backgroundColor(this.palette.dangerTint)
              .borderRadius(12);
          }
        } else if (botSpaceTotalFileCount(this.space) === 0) {
          ListItem() {
            BotDetailEmptyStage({
              icon: 'folder',
              title: botV2Strings(this.lang).botSpaceEmpty,
              description: botV2Strings(this.lang).botSpaceEmptyBody.replace('{name}', this.bot.name),
              actionLabel: this.hostOnline() ? botV2Strings(this.lang).addFile : '',
              onAction: (): void => { void this.uploadFile(); },
              palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
        } else {
          if (this.space.notes.length > 0) {
            ListItem() {
              this.SectionGroup(botV2Strings(this.lang).spaceNotes, this.space.notes, '', (): void => {});
            }
          }

          if (this.space.inbox.length > 0 || this.hostOnline()) {
            ListItem() {
              this.SectionGroup(
                botV2Strings(this.lang).spaceFromYou,
                this.space.inbox,
                this.uploading ? botV2Strings(this.lang).uploading : botV2Strings(this.lang).addFile,
                (): void => { void this.uploadFile(); },
              );
            }
          }

          if (this.space.temp.length > 0) {
            ListItem() {
              this.SectionGroup(
                botV2Strings(this.lang).spaceTemp,
                this.space.temp,
                this.cleaning ? botV2Strings(this.lang).cleaning : botV2Strings(this.lang).cleanAction,
                (): void => { void this.cleanTemp(); },
              );
            }
          }
        }

        ListItem() {
          Column().height(28 + this.bottomInset);
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 14, right: 14, top: 8 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);

      this.PreviewModal();
    }
    .width('100%')
    .height('100%');
  }
}
