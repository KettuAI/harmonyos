// Theme Library Page (`g12-you`) — 1:1 parity with mobile hi-fi & iOS PR #222:
// - Searchable catalog fetched from a connected Kettu computer (`themes.catalog`, `themes.get`)
// - Diagonal Light/Dark swatches, dual Light/Dark phone preview sheet, live Apply & Reset to default
// - Custom `.json` theme import (paste JSON or pick `.json` file) with conflict replacement confirmation
// - Uses native 3x3 TurnDots for loading states and Liquid Glass floating controls.

import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import type { CatalogTheme, InstalledTheme } from '@kettu/kit';
import { KETTU_THEME_BUILTIN_ID, KETTU_THEME_MAX_BYTES } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { attachmentName, pickAttachments } from '../state/AttachmentPicker';
import {
  THEME_REVISION_KEY,
  THEME_SELECTED_ID_KEY,
  themeStore,
} from '../state/ThemeStore';
import type { ThemePalette, ThemePreviewColors } from '../theme/Palette';
import {
  kettuThemePreview,
  resolveCatalogThemePreview,
  resolveInstalledThemePreview,
  resolvePalette,
} from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY, TOP_INSET_KEY } from '../entryability/EntryAbility';

interface PreviewTarget {
  id: string;
  name: string;
  author?: string;
  description?: string;
  version?: string;
  light: ThemePreviewColors;
  dark: ThemePreviewColors;
  installed: boolean;
  updateAvailable: boolean;
  builtin: boolean;
}

@Component
export struct ThemeLibraryPage {
  @StorageProp(TOP_INSET_KEY) topInset: number = 0;
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @StorageLink(THEME_REVISION_KEY) themeRev: number = 0;
  @StorageLink(THEME_SELECTED_ID_KEY) selectedThemeId: string = KETTU_THEME_BUILTIN_ID;

  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop textScaleIndex: number = 2;
  onBack: () => void = () => {};
  onThemeChanged?: () => void;

  @State query: string = '';
  @State loading: boolean = false;
  @State busyId: string = '';
  @State installedList: InstalledTheme[] = [];
  @State catalogList: CatalogTheme[] = [];
  @State sourceHostName: string = '';
  @State sourcePlatform: string = 'darwin';
  @State offline: boolean = false;
  @State loadError: string = '';

  // Preview modal
  @State previewTarget: PreviewTarget | null = null;
  @State previewSheetOpen: boolean = false;

  // Import JSON modal
  @State importSheetOpen: boolean = false;
  @State importFileName: string = 'custom-theme.json';
  @State importJsonText: string = '';
  @State importBusy: boolean = false;
  @State importError: string = '';

  // Conflict replacement confirmation
  @State conflictToken: string = '';
  @State conflictExistingName: string = '';
  @State conflictDialogOpen: boolean = false;

  aboutToAppear(): void {
    themeStore.initialize();
    this.syncLocalMirror();
    void this.reloadAll(false);
  }

  private activePalette(): ThemePalette {
    // Re-evaluate palette whenever themeRev changes so picking a theme applies live immediately.
    if (this.themeRev >= 0) {
      return resolvePalette(this.isDark);
    }
    return this.palette;
  }

  private syncLocalMirror(): void {
    this.installedList = themeStore.installed.slice();
    this.catalogList = themeStore.catalog.slice();
    const connected = themeStore.pickConnectedHost(this.store, themeStore.sourceHostId);
    this.offline = connected === undefined;
    this.sourceHostName = connected !== undefined ? connected.name : themeStore.sourceHostName;
    this.sourcePlatform = connected !== undefined ? connected.platform : 'darwin';
  }

  private async reloadAll(forceCatalog: boolean): Promise<void> {
    const connected = themeStore.pickConnectedHost(this.store, themeStore.sourceHostId);
    if (connected === undefined) {
      this.offline = true;
      this.syncLocalMirror();
      return;
    }
    this.loading = true;
    this.loadError = '';
    this.offline = false;
    try {
      await themeStore.refresh(this.store, connected.id);
      await themeStore.loadCatalog(this.store, forceCatalog);
      this.loadError = themeStore.error;
    } catch (err) {
      this.loadError = (err as Error).message;
    } finally {
      this.loading = false;
      this.syncLocalMirror();
    }
  }

  private applyTheme(id: string): void {
    themeStore.selectTheme(id);
    this.syncLocalMirror();
    if (this.onThemeChanged !== undefined) {
      this.onThemeChanged();
    }
  }

  private resetDefault(): void {
    themeStore.resetToDefault();
    this.syncLocalMirror();
    if (this.onThemeChanged !== undefined) {
      this.onThemeChanged();
    }
    this.store.showToast(providersThemesStrings(this.lang).themeResetDone, '', undefined, 'check');
  }

  private async installCatalogItem(item: CatalogTheme): Promise<void> {
    if (this.busyId.length > 0) return;
    this.busyId = item.id;
    try {
      const res = await themeStore.installFromCatalog(this.store, item.id, true);
      if (!res.ok && res.error !== undefined) {
        this.store.showToast(res.error, '', undefined, 'alert');
      } else {
        if (this.onThemeChanged !== undefined) this.onThemeChanged();
      }
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.busyId = '';
      this.syncLocalMirror();
    }
  }

  private async removeThemeItem(id: string): Promise<void> {
    if (this.busyId.length > 0) return;
    this.busyId = id;
    try {
      await themeStore.removeTheme(this.store, id);
      this.previewSheetOpen = false;
      if (this.onThemeChanged !== undefined) this.onThemeChanged();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.busyId = '';
      this.syncLocalMirror();
    }
  }

  private async pickJsonFile(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const uris = await pickAttachments('files', 1, ctx);
      if (uris.length === 0) return;
      const uri = uris[0];
      const name = attachmentName(uri);
      const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      let text = '';
      try {
        const stat = fileIo.statSync(file.fd);
        if (stat.size > KETTU_THEME_MAX_BYTES) {
          this.importError = 'Theme file exceeds 128 KB limit.';
          return;
        }
        const buf = new ArrayBuffer(stat.size);
        const len = fileIo.readSync(file.fd, buf);
        const decoder = util.TextDecoder.create('utf-8');
        text = decoder.decodeToString(new Uint8Array(buf, 0, len));
      } finally {
        fileIo.closeSync(file);
      }
      this.importFileName = name.length > 0 ? name : 'theme.json';
      this.importJsonText = text;
      this.importError = '';
    } catch (err) {
      this.importError = (err as Error).message;
    }
  }

  private async submitImportJson(): Promise<void> {
    if (this.importBusy) return;
    this.importBusy = true;
    this.importError = '';
    try {
      const res = await themeStore.importCustomJson(this.store, this.importFileName, this.importJsonText, true);
      if (res.conflict && res.conflictToken !== undefined) {
        this.conflictToken = res.conflictToken;
        this.conflictExistingName = res.existingName ?? this.importFileName;
        this.importSheetOpen = false;
        this.conflictDialogOpen = true;
      } else if (!res.ok) {
        this.importError = res.error ?? 'Failed to install theme.';
      } else {
        this.importSheetOpen = false;
        this.importJsonText = '';
        if (this.onThemeChanged !== undefined) this.onThemeChanged();
      }
    } catch (err) {
      this.importError = (err as Error).message;
    } finally {
      this.importBusy = false;
      this.syncLocalMirror();
    }
  }

  private async confirmReplace(): Promise<void> {
    if (this.conflictToken.length === 0) return;
    const token = this.conflictToken;
    this.conflictDialogOpen = false;
    this.busyId = '__replace__';
    try {
      const res = await themeStore.confirmReplaceConflict(this.store, token, true);
      if (!res.ok && res.error !== undefined) {
        this.store.showToast(res.error, '', undefined, 'alert');
      } else if (this.onThemeChanged !== undefined) {
        this.onThemeChanged();
      }
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.busyId = '';
      this.conflictToken = '';
      this.syncLocalMirror();
    }
  }

  private filteredCatalog(): CatalogTheme[] {
    const q = this.query.trim().toLowerCase();
    if (q.length === 0) return this.catalogList;
    const out: CatalogTheme[] = [];
    for (let i = 0; i < this.catalogList.length; i++) {
      const item = this.catalogList[i];
      const hay = `${item.name} ${item.author ?? ''} ${item.description ?? ''} ${item.tags.join(' ')}`.toLowerCase();
      if (hay.includes(q)) out.push(item);
    }
    return out;
  }

  private openInstalledPreview(item: InstalledTheme): void {
    this.previewTarget = {
      id: item.id,
      name: item.name,
      author: item.author,
      description: item.description,
      version: item.version,
      light: resolveInstalledThemePreview(item, false),
      dark: resolveInstalledThemePreview(item, true),
      installed: true,
      updateAvailable: item.updateAvailable === true,
      builtin: item.builtin || item.id === KETTU_THEME_BUILTIN_ID,
    };
    this.previewSheetOpen = true;
  }

  private openCatalogPreview(item: CatalogTheme): void {
    this.previewTarget = {
      id: item.id,
      name: item.name,
      author: item.author,
      description: item.description,
      version: item.version,
      light: resolveCatalogThemePreview(item, false),
      dark: resolveCatalogThemePreview(item, true),
      installed: item.installed === true,
      updateAvailable: item.updateAvailable === true,
      builtin: false,
    };
    this.previewSheetOpen = true;
  }

  @Builder
  private DiagonalSwatch(light: ThemePreviewColors, dark: ThemePreviewColors, size: number) {
    Stack() {
      // Light half (top-left)
      Row() {
        Column()
          .width('50%')
          .height('100%')
          .backgroundColor(light.app)
        Column()
          .width('50%')
          .height('100%')
          .backgroundColor(dark.app)
      }
      .width(size)
      .height(size)
      .borderRadius(size * 0.28)
      .clip(true)

      // Accent dots (light left, dark right)
      Row({ space: 4 }) {
        Column()
          .width(size * 0.24)
          .height(size * 0.24)
          .borderRadius(size * 0.12)
          .backgroundColor(light.accent)
        Column()
          .width(size * 0.24)
          .height(size * 0.24)
          .borderRadius(size * 0.12)
          .backgroundColor(dark.fox)
      }
    }
    .width(size)
    .height(size)
    .borderRadius(size * 0.28)
    .border({ width: 1, color: this.activePalette().line })
  }

  @Builder
  private MiniPhonePreview(label: string, colors: ThemePreviewColors) {
    Column({ space: 6 }) {
      Column({ space: 6 }) {
        // Fake top bar
        Row() {
          Column()
            .width(26)
            .height(5)
            .borderRadius(3)
            .backgroundColor(colors.ink)
            .opacity(0.8)
          Blank()
          Column()
            .width(10)
            .height(10)
            .borderRadius(5)
            .backgroundColor(colors.fox)
        }
        .width('100%')

        // Fake card 1
        Column({ space: 4 }) {
          Column().width('70%').height(5).borderRadius(2.5).backgroundColor(colors.ink)
          Column().width('48%').height(4).borderRadius(2).backgroundColor(colors.ink2).opacity(0.65)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(7)
        .borderRadius(8)
        .backgroundColor(colors.card)
        .border({ width: 0.5, color: colors.line })

        // Fake card 2 with primary accent action
        Row({ space: 6 }) {
          Column().layoutWeight(1).height(5).borderRadius(2.5).backgroundColor(colors.ink2).opacity(0.6)
          Column().width(24).height(10).borderRadius(5).backgroundColor(colors.accent)
        }
        .width('100%')
        .padding(7)
        .borderRadius(8)
        .backgroundColor(colors.card)
        .border({ width: 0.5, color: colors.line })
      }
      .width('100%')
      .padding(10)
      .borderRadius(16)
      .backgroundColor(colors.app)
      .border({ width: 1, color: colors.line })

      Text(label)
        .fontSize(scaledFont(12, this.textScaleIndex))
        .fontColor(this.activePalette().ink2)
    }
    .layoutWeight(1)
  }

  @Builder
  private PreviewSheet() {
    Column({ space: 16 }) {
      if (this.previewTarget !== null) {
        Row() {
          Column({ space: 3 }) {
            Text(this.previewTarget.name)
              .fontSize(scaledFont(18, this.textScaleIndex))
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.activePalette().ink)
            if (this.previewTarget.author !== undefined || this.previewTarget.version !== undefined) {
              Text([this.previewTarget.author ?? '', this.previewTarget.version !== undefined ? `v${this.previewTarget.version}` : '']
                .filter((s: string) => s.length > 0).join(' · '))
                .fontSize(scaledFont(12.5, this.textScaleIndex))
                .fontColor(this.activePalette().ink3)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            KettuIcon({ icon: 'close', iconSize: 16, tint: this.activePalette().ink2 })
          }
          .width(32)
          .height(32)
          .backgroundColor(this.activePalette().subtle)
          .onClick(() => { this.previewSheetOpen = false; })
        }
        .width('100%')

        if (this.previewTarget.description !== undefined && this.previewTarget.description.length > 0) {
          Text(this.previewTarget.description)
            .fontSize(scaledFont(13.5, this.textScaleIndex))
            .fontColor(this.activePalette().ink2)
            .width('100%')
        }

        Row({ space: 12 }) {
          this.MiniPhonePreview(providersThemesStrings(this.lang).themeLightLabel, this.previewTarget.light)
          this.MiniPhonePreview(providersThemesStrings(this.lang).themeDarkLabel, this.previewTarget.dark)
        }
        .width('100%')

        Row({ space: 10 }) {
          if (this.previewTarget.installed && !this.previewTarget.builtin) {
            Button(providersThemesStrings(this.lang).remove)
              .fontSize(scaledFont(14, this.textScaleIndex))
              .fontColor(this.activePalette().danger)
              .backgroundColor(this.activePalette().dangerTint)
              .borderRadius(12)
              .height(44)
              .padding({ left: 16, right: 16 })
              .onClick(() => {
                if (this.previewTarget !== null) {
                  void this.removeThemeItem(this.previewTarget.id);
                }
              })
          }

          Button() {
            if (this.busyId === this.previewTarget.id) {
              TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 14 })
            } else {
              Text(this.selectedThemeId === this.previewTarget.id
                ? providersThemesStrings(this.lang).themeActiveBadge
                : this.previewTarget.installed && !this.previewTarget.updateAvailable
                  ? providersThemesStrings(this.lang).themeUse
                  : this.previewTarget.updateAvailable
                    ? providersThemesStrings(this.lang).themeUpdate
                    : providersThemesStrings(this.lang).themeInstall)
                .fontSize(scaledFont(15, this.textScaleIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
            }
          }
          .layoutWeight(1)
          .height(44)
          .borderRadius(12)
          .backgroundColor(this.activePalette().control)
          .enabled(this.selectedThemeId !== this.previewTarget.id && this.busyId.length === 0)
          .onClick(() => {
            if (this.previewTarget === null) return;
            if (this.previewTarget.installed && !this.previewTarget.updateAvailable) {
              this.applyTheme(this.previewTarget.id);
              this.previewSheetOpen = false;
            } else {
              const targetId = this.previewTarget.id;
              for (let i = 0; i < this.catalogList.length; i++) {
                if (this.catalogList[i].id === targetId) {
                  void this.installCatalogItem(this.catalogList[i]).then(() => {
                    this.previewSheetOpen = false;
                  });
                  break;
                }
              }
            }
          })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.bottomInset + 16) })
    .backgroundColor(this.activePalette().card)
  }

  @Builder
  private ImportJsonSheet() {
    Column({ space: 14 }) {
      Row() {
        Text(providersThemesStrings(this.lang).themeImportTitle)
          .fontSize(scaledFont(17, this.textScaleIndex))
          .fontWeight(FontWeight.SemiBold)
          .fontColor(this.activePalette().ink)
          .layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          KettuIcon({ icon: 'close', iconSize: 16, tint: this.activePalette().ink2 })
        }
        .width(32)
        .height(32)
        .backgroundColor(this.activePalette().subtle)
        .onClick(() => { this.importSheetOpen = false; })
      }
      .width('100%')

      Row({ space: 10 }) {
        Button() {
          Row({ space: 6 }) {
            KettuIcon({ icon: 'doc', iconSize: 15, tint: this.activePalette().control })
            Text(providersThemesStrings(this.lang).themeImportFileBtn)
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.activePalette().control)
          }
        }
        .height(36)
        .padding({ left: 12, right: 12 })
        .borderRadius(10)
        .backgroundColor(this.activePalette().primaryBg)
        .onClick(() => { void this.pickJsonFile(); })

        Text(this.importFileName)
          .fontSize(scaledFont(12.5, this.textScaleIndex))
          .fontColor(this.activePalette().ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')

      TextArea({
        text: this.importJsonText,
        placeholder: providersThemesStrings(this.lang).themeImportPastePlaceholder,
      })
        .height(170)
        .fontSize(scaledFont(12.5, this.textScaleIndex))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.activePalette().ink)
        .placeholderColor(this.activePalette().faint)
        .backgroundColor(this.activePalette().subtle)
        .borderRadius(12)
        .padding(10)
        .onChange((v: string) => {
          this.importJsonText = v;
          this.importError = '';
        })

      if (this.importError.length > 0) {
        Text(this.importError)
          .fontSize(scaledFont(12.5, this.textScaleIndex))
          .fontColor(this.activePalette().danger)
          .width('100%')
      }

      Button() {
        if (this.importBusy) {
          TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 14 })
        } else {
          Text(providersThemesStrings(this.lang).themeImportSubmit)
            .fontSize(scaledFont(15, this.textScaleIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
      }
      .width('100%')
      .height(44)
      .borderRadius(12)
      .backgroundColor(this.activePalette().control)
      .enabled(!this.importBusy && this.importJsonText.trim().length > 0)
      .onClick(() => { void this.submitImportJson(); })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.bottomInset + 16) })
    .backgroundColor(this.activePalette().card)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        // Header bar
        Row({ space: 10 }) {
          Button({ type: ButtonType.Circle }) {
            KettuIcon({ icon: 'chevron-left', iconSize: 18, tint: this.activePalette().ink })
          }
          .width(36)
          .height(36)
          .backgroundColor(this.activePalette().card)
          .border({ width: 0.5, color: this.activePalette().line })
          .onClick(() => this.onBack())

          Text(providersThemesStrings(this.lang).themeLibraryTitle)
            .fontSize(scaledFont(17, this.textScaleIndex))
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.activePalette().ink)
            .layoutWeight(1)

          if (!this.offline) {
            Button() {
              Text(providersThemesStrings(this.lang).themeImportJson)
                .fontSize(scaledFont(13, this.textScaleIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.activePalette().control)
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(17)
            .backgroundColor(this.activePalette().primaryBg)
            .onClick(() => {
              this.importError = '';
              this.importSheetOpen = true;
            })

            Button({ type: ButtonType.Circle }) {
              if (this.loading) {
                TurnDots({ phase: 'fetch', color: this.activePalette().control, dotGridSize: 13 })
              } else {
                KettuIcon({ icon: 'refresh', iconSize: 16, tint: this.activePalette().ink2 })
              }
            }
            .width(34)
            .height(34)
            .backgroundColor(this.activePalette().card)
            .border({ width: 0.5, color: this.activePalette().line })
            .onClick(() => { void this.reloadAll(true); })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: Math.max(12, this.topInset + 8), bottom: 10 })

        Scroll() {
          Column({ space: 14 }) {
            // Source computer pill + Reset to default pill
            Row({ space: 8 }) {
              if (!this.offline && this.sourceHostName.length > 0) {
                Row({ space: 6 }) {
                  HostIcon({ platform: this.sourcePlatform, iconSize: 14, tint: this.activePalette().ink2 })
                  Text(providersThemesStrings(this.lang).themeSourceComputer.replace('{host}', this.sourceHostName))
                    .fontSize(scaledFont(12.5, this.textScaleIndex))
                    .fontColor(this.activePalette().ink2)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .borderRadius(999)
                .backgroundColor(this.activePalette().card)
                .border({ width: 0.5, color: this.activePalette().line })
              }

              Blank()

              if (this.selectedThemeId !== KETTU_THEME_BUILTIN_ID) {
                Button() {
                  Text(providersThemesStrings(this.lang).themeResetDefault)
                    .fontSize(scaledFont(12.5, this.textScaleIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.activePalette().control)
                }
                .height(30)
                .padding({ left: 12, right: 12 })
                .borderRadius(999)
                .backgroundColor(this.activePalette().primaryBg)
                .onClick(() => this.resetDefault())
              }
            }
            .width('100%')

            // Search box
            Row({ space: 8 }) {
              KettuIcon({ icon: 'search', iconSize: 16, tint: this.activePalette().ink3 })
              TextInput({
                text: this.query,
                placeholder: providersThemesStrings(this.lang).themeSearchPlaceholder,
              })
                .layoutWeight(1)
                .backgroundColor(Color.Transparent)
                .fontSize(scaledFont(14, this.textScaleIndex))
                .fontColor(this.activePalette().ink)
                .placeholderColor(this.activePalette().faint)
                .padding(0)
                .onChange((v: string) => { this.query = v; })
              if (this.query.length > 0) {
                Button({ type: ButtonType.Circle }) {
                  KettuIcon({ icon: 'close', iconSize: 12, tint: this.activePalette().ink3 })
                }
                .width(22)
                .height(22)
                .backgroundColor(this.activePalette().subtle)
                .onClick(() => { this.query = ''; })
              }
            }
            .width('100%')
            .height(40)
            .padding({ left: 12, right: 10 })
            .borderRadius(12)
            .backgroundColor(this.activePalette().card)
            .border({ width: 0.5, color: this.activePalette().line })

            // Offline state
            if (this.offline) {
              Column({ space: 10 }) {
                KettuIcon({ icon: 'paint', iconSize: 28, tint: this.activePalette().ink3 })
                Text(providersThemesStrings(this.lang).themeOfflineTitle)
                  .fontSize(scaledFont(15.5, this.textScaleIndex))
                  .fontWeight(FontWeight.SemiBold)
                  .fontColor(this.activePalette().ink)
                Text(providersThemesStrings(this.lang).themeOfflineBody)
                  .fontSize(scaledFont(13.5, this.textScaleIndex))
                  .fontColor(this.activePalette().ink2)
                  .textAlign(TextAlign.Center)
                Button(providersThemesStrings(this.lang).retry)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontColor('#FFFFFF')
                  .backgroundColor(this.activePalette().control)
                  .borderRadius(10)
                  .height(38)
                  .padding({ left: 18, right: 18 })
                  .onClick(() => { void this.reloadAll(true); })
              }
              .width('100%')
              .padding(24)
              .borderRadius(16)
              .backgroundColor(this.activePalette().card)
              .border({ width: 0.5, color: this.activePalette().line })
            } else {
              if (this.loadError.length > 0) {
                Row({ space: 8 }) {
                  KettuIcon({ icon: 'alert', iconSize: 16, tint: this.activePalette().danger })
                  Text(this.loadError)
                    .fontSize(scaledFont(13, this.textScaleIndex))
                    .fontColor(this.activePalette().danger)
                    .layoutWeight(1)
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor(this.activePalette().dangerTint)
              }

              // Built-in + installed quick row
              Column({ space: 8 }) {
                Row({ space: 12 }) {
                  this.DiagonalSwatch(kettuThemePreview(false), kettuThemePreview(true), 42)
                  Column({ space: 2 }) {
                    Text(providersThemesStrings(this.lang).themeBuiltinName)
                      .fontSize(scaledFont(15, this.textScaleIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.activePalette().ink)
                    Text(providersThemesStrings(this.lang).defaultLabel)
                      .fontSize(scaledFont(12.5, this.textScaleIndex))
                      .fontColor(this.activePalette().ink3)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  if (this.selectedThemeId === KETTU_THEME_BUILTIN_ID) {
                    Text(providersThemesStrings(this.lang).themeActiveBadge)
                      .fontSize(scaledFont(12, this.textScaleIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.activePalette().control)
                      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                      .borderRadius(999)
                      .backgroundColor(this.activePalette().primaryBg)
                  } else {
                    Button(providersThemesStrings(this.lang).themeUse)
                      .fontSize(scaledFont(13, this.textScaleIndex))
                      .fontColor(this.activePalette().control)
                      .backgroundColor(this.activePalette().primaryBg)
                      .borderRadius(999)
                      .height(30)
                      .padding({ left: 14, right: 14 })
                      .onClick(() => this.resetDefault())
                  }
                }
                .width('100%')
                .padding(12)

                ForEach(this.installedList, (inst: InstalledTheme) => {
                  Divider().color(this.activePalette().lineSubtle).margin({ left: 66 })
                  Row({ space: 12 }) {
                    this.DiagonalSwatch(
                      resolveInstalledThemePreview(inst, false),
                      resolveInstalledThemePreview(inst, true),
                      42,
                    )
                    Column({ space: 2 }) {
                      Text(inst.name)
                        .fontSize(scaledFont(15, this.textScaleIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.activePalette().ink)
                      Text(inst.author ?? inst.source)
                        .fontSize(scaledFont(12.5, this.textScaleIndex))
                        .fontColor(this.activePalette().ink3)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    if (this.selectedThemeId === inst.id) {
                      Text(providersThemesStrings(this.lang).themeActiveBadge)
                        .fontSize(scaledFont(12, this.textScaleIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.activePalette().control)
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .borderRadius(999)
                        .backgroundColor(this.activePalette().primaryBg)
                    } else {
                      Button(providersThemesStrings(this.lang).themeUse)
                        .fontSize(scaledFont(13, this.textScaleIndex))
                        .fontColor(this.activePalette().control)
                        .backgroundColor(this.activePalette().primaryBg)
                        .borderRadius(999)
                        .height(30)
                        .padding({ left: 14, right: 14 })
                        .onClick(() => this.applyTheme(inst.id))
                    }
                  }
                  .width('100%')
                  .padding(12)
                  .onClick(() => this.openInstalledPreview(inst))
                }, (inst: InstalledTheme) => inst.id)
              }
              .width('100%')
              .borderRadius(16)
              .backgroundColor(this.activePalette().card)
              .border({ width: 0.5, color: this.activePalette().line })

              // Catalog list
              if (this.loading && this.catalogList.length === 0) {
                Row({ space: 10 }) {
                  TurnDots({ phase: 'fetch', color: this.activePalette().fox, dotGridSize: 14 })
                  Text(providersThemesStrings(this.lang).loading)
                    .fontSize(scaledFont(14, this.textScaleIndex))
                    .fontColor(this.activePalette().ink2)
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .padding(28)
              } else if (this.filteredCatalog().length === 0) {
                Text(providersThemesStrings(this.lang).themeEmptyCatalog)
                  .fontSize(scaledFont(13.5, this.textScaleIndex))
                  .fontColor(this.activePalette().ink3)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .padding(24)
              } else {
                Column() {
                  ForEach(this.filteredCatalog(), (item: CatalogTheme, idx: number) => {
                    if (idx > 0) {
                      Divider().color(this.activePalette().lineSubtle).margin({ left: 66 })
                    }
                    Row({ space: 12 }) {
                      this.DiagonalSwatch(
                        resolveCatalogThemePreview(item, false),
                        resolveCatalogThemePreview(item, true),
                        44,
                      )
                      Column({ space: 3 }) {
                        Text(item.name)
                          .fontSize(scaledFont(15, this.textScaleIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.activePalette().ink)
                        if (item.description !== undefined && item.description.length > 0) {
                          Text(item.description)
                            .fontSize(scaledFont(12.5, this.textScaleIndex))
                            .fontColor(this.activePalette().ink2)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        } else if (item.author !== undefined) {
                          Text(item.author)
                            .fontSize(scaledFont(12.5, this.textScaleIndex))
                            .fontColor(this.activePalette().ink3)
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      if (this.selectedThemeId === item.id) {
                        Text(providersThemesStrings(this.lang).themeActiveBadge)
                          .fontSize(scaledFont(12, this.textScaleIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.activePalette().control)
                          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                          .borderRadius(999)
                          .backgroundColor(this.activePalette().primaryBg)
                      } else {
                        Button() {
                          if (this.busyId === item.id) {
                            TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 13 })
                          } else {
                            Text(item.installed === true && item.updateAvailable !== true
                              ? providersThemesStrings(this.lang).themeUse
                              : item.updateAvailable === true
                                ? providersThemesStrings(this.lang).themeUpdate
                                : providersThemesStrings(this.lang).themeInstall)
                              .fontSize(scaledFont(13, this.textScaleIndex))
                              .fontWeight(FontWeight.Medium)
                              .fontColor(item.installed === true && item.updateAvailable !== true
                                ? this.activePalette().control
                                : '#FFFFFF')
                          }
                        }
                        .height(30)
                        .padding({ left: 14, right: 14 })
                        .borderRadius(999)
                        .backgroundColor(item.installed === true && item.updateAvailable !== true
                          ? this.activePalette().primaryBg
                          : this.activePalette().control)
                        .onClick(() => {
                          if (item.installed === true && item.updateAvailable !== true) {
                            this.applyTheme(item.id);
                          } else {
                            void this.installCatalogItem(item);
                          }
                        })
                      }
                    }
                    .width('100%')
                    .padding(12)
                    .onClick(() => this.openCatalogPreview(item))
                  }, (item: CatalogTheme) => item.id)
                }
                .width('100%')
                .borderRadius(16)
                .backgroundColor(this.activePalette().card)
                .border({ width: 0.5, color: this.activePalette().line })
              }
            }
          }
          .padding({ left: 16, right: 16, top: 4, bottom: Math.max(28, this.bottomInset + 20) })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.activePalette().desk)

      Column().width(0).height(0).bindSheet($$this.previewSheetOpen, this.PreviewSheet, {
        height: SheetSize.MEDIUM,
        dragBar: true,
        backgroundColor: this.activePalette().card,
        showClose: false,
      })
      Column().width(0).height(0).bindSheet($$this.importSheetOpen, this.ImportJsonSheet, {
        height: SheetSize.MEDIUM,
        dragBar: true,
        backgroundColor: this.activePalette().card,
        showClose: false,
      })

      // Conflict replacement modal overlay
      if (this.conflictDialogOpen) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.activePalette().scrim)
          .onClick(() => { this.conflictDialogOpen = false; })

        Column({ space: 14 }) {
          Text(providersThemesStrings(this.lang).themeConflictTitle)
            .fontSize(scaledFont(16.5, this.textScaleIndex))
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.activePalette().ink)
          Text(providersThemesStrings(this.lang).themeConflictBody.replace('{name}', this.conflictExistingName))
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.activePalette().ink2)
          Row({ space: 10 }) {
            Button(providersThemesStrings(this.lang).cancel)
              .layoutWeight(1)
              .height(40)
              .borderRadius(10)
              .fontColor(this.activePalette().ink)
              .backgroundColor(this.activePalette().subtle)
              .onClick(() => { this.conflictDialogOpen = false; })
            Button(providersThemesStrings(this.lang).themeConflictReplace)
              .layoutWeight(1)
              .height(40)
              .borderRadius(10)
              .fontColor('#FFFFFF')
              .backgroundColor(this.activePalette().danger)
              .onClick(() => { void this.confirmReplace(); })
          }
          .width('100%')
        }
        .width('86%')
        .padding(20)
        .borderRadius(18)
        .backgroundColor(this.activePalette().card)
        .border({ width: 0.5, color: this.activePalette().line })
      }
    }
    .width('100%')
    .height('100%')
  }
}
