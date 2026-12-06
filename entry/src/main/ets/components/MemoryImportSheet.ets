// Memory Import Sheet (1:1 port of MemoryImportSheet.swift):
// Scans local agent memory files on the host via memory.importScan, lets the user
// pick sources and global candidates, and imports via memory.import.

import type {
  MemoryImportEntry,
  MemoryImportResult,
  MemoryImportScan,
  MemoryImportSource,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { showAppToast } from './ToastOverlay';
import { TurnDots } from './TurnDots';

@Component
export struct MemoryImportSheet {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  onClose: () => void = () => {};
  onImported: () => void = () => {};

  @State scanning: boolean = true;
  @State importing: boolean = false;
  @State scan: MemoryImportScan | null = null;
  @State selectedSourceIds: string[] = [];
  @State selectedGlobalKeys: string[] = [];
  @State errorText: string = '';

  aboutToAppear(): void {
    void this.runScan();
  }

  private async runScan(): Promise<void> {
    this.scanning = true;
    this.errorText = '';
    try {
      const result = await this.store.memoryImportScan(this.hostId);
      this.scan = result;
      const ids: string[] = [];
      const globals: string[] = [];
      for (let i = 0; i < result.sources.length; i++) {
        const src = result.sources[i];
        if (src.entries.length > 0) {
          ids.push(src.id);
          for (let j = 0; j < src.entries.length; j++) {
            const entry = src.entries[j];
            if (entry.aboutUser) globals.push(entry.key);
          }
        }
      }
      this.selectedSourceIds = ids;
      this.selectedGlobalKeys = globals;
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : hostAdminStrings(this.language).hostOfflineNotice;
    } finally {
      this.scanning = false;
    }
  }

  private toggleSource(src: MemoryImportSource): void {
    if (this.selectedSourceIds.includes(src.id)) {
      this.selectedSourceIds = this.selectedSourceIds.filter((k: string): boolean => k !== src.id);
    } else {
      this.selectedSourceIds = this.selectedSourceIds.concat([src.id]);
    }
  }

  private toggleGlobalKey(key: string): void {
    if (this.selectedGlobalKeys.includes(key)) {
      this.selectedGlobalKeys = this.selectedGlobalKeys.filter((k: string): boolean => k !== key);
    } else {
      this.selectedGlobalKeys = this.selectedGlobalKeys.concat([key]);
    }
  }

  private async doImport(): Promise<void> {
    if (this.importing || this.scan === null) return;
    const chosen: MemoryImportSource[] = [];
    for (let i = 0; i < this.scan.sources.length; i++) {
      const src = this.scan.sources[i];
      if (this.selectedSourceIds.includes(src.id)) {
        chosen.push(src);
      }
    }
    if (chosen.length === 0) return;
    this.importing = true;
    this.errorText = '';
    try {
      const res: MemoryImportResult = await this.store.importMemory(this.hostId, chosen, this.selectedGlobalKeys);
      const msg = this.language === 'zh-CN'
        ? `已导入 ${res.imported} 条记忆`
        : `Imported ${res.imported} memor${res.imported === 1 ? 'y' : 'ies'}`;
      showAppToast(msg, '', undefined, 'check-circle');
      this.onImported();
      this.onClose();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : 'Import failed';
    } finally {
      this.importing = false;
    }
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Text(hostAdminStrings(this.language).memoryImportTitle)
          .fontSize(scaledFont(17, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.ink);
        Blank();
        Button(hostAdminStrings(this.language).close)
          .height(32).padding({ left: 12, right: 12 })
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink2).backgroundColor(this.palette.subtle).borderRadius(16)
          .onClick((): void => this.onClose());
      }
      .width('100%');

      if (this.scanning) {
        Column({ space: 10 }) {
          TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 });
          Text(hostAdminStrings(this.language).memoryImportScanning)
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .width('100%')
        .padding({ top: 32, bottom: 32 })
        .alignItems(HorizontalAlign.Center);
      } else if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.dangerStrong)
          .width('100%');
      } else if (this.scan === null || this.scan.sources.length === 0) {
        Text(hostAdminStrings(this.language).memoryImportNone)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .padding({ top: 24, bottom: 24 })
          .width('100%');
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.scan.sources, (src: MemoryImportSource) => {
              Column({ space: 8 }) {
                Row({ space: 10 }) {
                  KettuIcon({
                    icon: this.selectedSourceIds.includes(src.id) ? 'check-circle' : 'circle',
                    iconSize: 18,
                    tint: this.selectedSourceIds.includes(src.id) ? this.palette.control : this.palette.ink3,
                  });
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      Text(src.agentName || src.agentId)
                        .fontSize(scaledFont(14.5, this.textSizeIndex))
                        .fontWeight(600)
                        .fontColor(this.palette.ink);
                      Text(`${src.entries.length}`)
                        .fontSize(scaledFont(11.5, this.textSizeIndex))
                        .fontColor(this.palette.control)
                        .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                        .borderRadius(8)
                        .backgroundColor(this.palette.controlTint);
                    }
                    Text(src.projectName || src.project)
                      .fontSize(scaledFont(11.5, this.textSizeIndex))
                      .fontFamily(MONO_FONT_FAMILY)
                      .fontColor(this.palette.ink3)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                }
                .width('100%')
                .onClick((): void => this.toggleSource(src));

                if (this.selectedSourceIds.includes(src.id)) {
                  ForEach(src.entries.slice(0, 8), (entry: MemoryImportEntry) => {
                    Row({ space: 8 }) {
                      Text(entry.title)
                        .fontSize(scaledFont(12.5, this.textSizeIndex))
                        .fontColor(this.palette.ink2)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1);
                      Button(this.selectedGlobalKeys.includes(entry.key)
                        ? hostAdminStrings(this.language).memoryScopeGlobal
                        : hostAdminStrings(this.language).memoryScopeProjects)
                        .height(24).padding({ left: 8, right: 8 })
                        .fontSize(scaledFont(11, this.textSizeIndex))
                        .fontColor(this.selectedGlobalKeys.includes(entry.key) ? this.palette.primaryInk : this.palette.ink2)
                        .backgroundColor(this.selectedGlobalKeys.includes(entry.key) ? this.palette.control : this.palette.subtle)
                        .borderRadius(12)
                        .onClick((): void => this.toggleGlobalKey(entry.key));
                    }
                    .padding({ left: 28 })
                    .width('100%');
                  }, (entry: MemoryImportEntry): string => entry.key);
                }
              }
              .padding(12)
              .borderRadius(12)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .width('100%');
            }, (src: MemoryImportSource): string => src.id);
          }
          .width('100%');
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off);

        Button(this.importing ? hostAdminStrings(this.language).loading : hostAdminStrings(this.language).memoryImportButton)
          .width('100%')
          .height(44)
          .borderRadius(14)
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.selectedSourceIds.length > 0 ? this.palette.control : this.palette.disabled)
          .enabled(this.selectedSourceIds.length > 0 && !this.importing)
          .onClick((): void => { void this.doImport(); });
      }
    }
    .padding(16)
    .backgroundColor(this.palette.desk)
    .width('100%')
    .height('100%');
  }
}
