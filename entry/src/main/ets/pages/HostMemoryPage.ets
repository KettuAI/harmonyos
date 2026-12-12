// Host Memory Management Page (1:1 port of Kettu/Hosts/MemoryPage.swift):
// - Enable/disable toggle via memory.setEnabled
// - Scope tabs: Global / Projects / Bots
// - Search filter across current scope
// - Add / Edit entry modal/pushed editor (MemoryEntryPage), Delete, Move to Global
// - Import from local agent files via MemoryImportSheet (memory.importScan & memory.import)

import {
  botMemoryScope,
  globalMemoryScope,
  projectMemoryScope,
} from '@kettu/kit';
import type {
  BotView,
  MemoryEntry,
  MemoryOverview,
  MemoryProject,
  MemoryScope,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { KettuStrings } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from '../components/KettuIcon';
import { MemoryImportSheet } from '../components/MemoryImportSheet';
import { PageTitleBar } from '../components/PageTitleBar';
import { TurnDots } from '../components/TurnDots';
import { MemoryEntryPage } from './MemoryEntryPage';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct HostMemoryPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  @State loading: boolean = true;
  @State overview: MemoryOverview | null = null;
  @State activeTab: 'global' | 'project' | 'bot' = 'global';
  @State selectedProjectPath: string = '';
  @State selectedBotId: string = '';
  @State entries: MemoryEntry[] = [];
  @State searchQuery: string = '';
  @State showImportSheet: boolean = false;
  @State editingEntry: MemoryEntry | null = null;
  @State creatingNew: boolean = false;
  @State errorText: string = '';

  aboutToAppear(): void {
    void this.reloadAll();
  }

  private hostBots(): BotView[] {
    return this.store.bots.filter((b: BotView): boolean => b.hostId === this.hostId);
  }

  private currentScope(): MemoryScope {
    if (this.activeTab === 'project' && this.selectedProjectPath.length > 0) {
      return projectMemoryScope(this.selectedProjectPath);
    }
    if (this.activeTab === 'bot' && this.selectedBotId.length > 0) {
      return botMemoryScope(this.selectedBotId);
    }
    return globalMemoryScope();
  }

  private async reloadAll(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      const ov = await this.store.memoryOverview(this.hostId);
      this.overview = ov;
      if (this.selectedProjectPath.length === 0 && ov.projects.length > 0) {
        this.selectedProjectPath = ov.projects[0].path;
      }
      const bots = this.hostBots();
      if (this.selectedBotId.length === 0 && bots.length > 0) {
        this.selectedBotId = bots[0].id;
      }
      await this.loadScopeEntries();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : hostAdminStrings(this.strings.language).hostOfflineNotice;
    } finally {
      this.loading = false;
    }
  }

  private async loadScopeEntries(): Promise<void> {
    if (this.activeTab === 'global') {
      this.entries = await this.store.listMemory(this.hostId, globalMemoryScope());
      return;
    }
    if (this.activeTab === 'project') {
      if (this.selectedProjectPath.length === 0) {
        this.entries = [];
        return;
      }
      this.entries = await this.store.listMemory(this.hostId, projectMemoryScope(this.selectedProjectPath));
      return;
    }
    if (this.selectedBotId.length === 0) {
      this.entries = [];
      return;
    }
    this.entries = await this.store.listMemory(this.hostId, botMemoryScope(this.selectedBotId));
  }

  private filteredEntries(): MemoryEntry[] {
    const q = this.searchQuery.trim().toLowerCase();
    if (q.length === 0) return this.entries;
    return this.entries.filter((e: MemoryEntry): boolean =>
      e.title.toLowerCase().includes(q) ||
      e.description.toLowerCase().includes(q) ||
      e.body.toLowerCase().includes(q));
  }

  private async toggleEnabled(next: boolean): Promise<void> {
    try {
      await this.store.setMemoryEnabled(this.hostId, next);
      await this.reloadAll();
    } catch {
      // Ignore error.
    }
  }

  @Builder
  private ScopePill(tab: 'global' | 'project' | 'bot', label: string) {
    Button(label)
      .height(32)
      .padding({ left: 12, right: 12 })
      .fontSize(scaledFont(13, this.store.textSizeIndex))
      .fontWeight(this.activeTab === tab ? 600 : FontWeight.Normal)
      .fontColor(this.activeTab === tab ? '#FFFFFF' : this.palette.ink2)
      .backgroundColor(this.activeTab === tab ? this.palette.control : this.palette.subtle)
      .borderRadius(16)
      .onClick((): void => {
        this.activeTab = tab;
        void this.loadScopeEntries();
      });
  }

  @Builder
  private ImportModal() {
    MemoryImportSheet({
      store: this.store,
      hostId: this.hostId,
      palette: this.palette,
      language: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onClose: (): void => { this.showImportSheet = false; },
      onImported: (): void => { void this.reloadAll(); },
    });
  }

  build() {
    if (this.creatingNew || this.editingEntry !== null) {
      MemoryEntryPage({
        store: this.store,
        hostId: this.hostId,
        scope: this.currentScope(),
        initialEntry: this.editingEntry,
        palette: this.palette,
        isDark: this.isDark,
        strings: this.strings,
        onBack: (): void => {
          this.creatingNew = false;
          this.editingEntry = null;
        },
        onSaved: (): void => { void this.reloadAll(); },
      });
    } else {
      Column() {
        PageTitleBar({
          title: hostAdminStrings(this.strings.language).memoryTitle,
          backLabel: hostAdminStrings(this.strings.language).back,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.store.textSizeIndex,
          onBack: (): void => this.onBack(),
        });

        Scroll() {
          Column({ space: 14 }) {
            // Enable switch + Import + Add actions
            Column() {
              Row() {
                Text(hostAdminStrings(this.strings.language).memoryEnabledToggle)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
                Toggle({ type: ToggleType.Switch, isOn: this.overview?.enabled === true })
                  .selectedColor(this.palette.switchOn)
                  .onChange((isOn: boolean): void => {
                    if (this.overview !== null && isOn !== this.overview.enabled) {
                      void this.toggleEnabled(isOn);
                    }
                  });
              }
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .width('100%');
            }
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .width('100%');

            Row({ space: 8 }) {
              this.ScopePill('global', hostAdminStrings(this.strings.language).memoryScopeGlobal);
              this.ScopePill('project', hostAdminStrings(this.strings.language).memoryScopeProjects);
              this.ScopePill('bot', hostAdminStrings(this.strings.language).memoryScopeBots);
              Blank();
              Button(hostAdminStrings(this.strings.language).memoryImportAction)
                .height(32).padding({ left: 10, right: 10 }).borderRadius(16)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.control).backgroundColor(this.palette.controlTint)
                .onClick((): void => { this.showImportSheet = true; });
            }
            .width('100%');

            // Sub-picker for Projects or Bots
            if (this.activeTab === 'project' && (this.overview?.projects.length ?? 0) > 0) {
              Scroll() {
                Row({ space: 6 }) {
                  ForEach(this.overview?.projects ?? [], (proj: MemoryProject) => {
                    Button(`${proj.name} (${proj.count})`)
                      .height(28).padding({ left: 10, right: 10 }).borderRadius(14)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.selectedProjectPath === proj.path ? this.palette.onFill : this.palette.ink2)
                      .backgroundColor(this.selectedProjectPath === proj.path ? this.palette.inkFill : this.palette.subtle)
                      .onClick((): void => {
                        this.selectedProjectPath = proj.path;
                        void this.loadScopeEntries();
                      });
                  }, (proj: MemoryProject): string => proj.path);
                }
              }
              .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%');
            } else if (this.activeTab === 'bot' && this.hostBots().length > 0) {
              Scroll() {
                Row({ space: 6 }) {
                  ForEach(this.hostBots(), (bot: BotView) => {
                    Button(bot.name)
                      .height(28).padding({ left: 10, right: 10 }).borderRadius(14)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.selectedBotId === bot.id ? this.palette.onFill : this.palette.ink2)
                      .backgroundColor(this.selectedBotId === bot.id ? this.palette.inkFill : this.palette.subtle)
                      .onClick((): void => {
                        this.selectedBotId = bot.id;
                        void this.loadScopeEntries();
                      });
                  }, (bot: BotView): string => bot.id);
                }
              }
              .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%');
            }

            // Search + New button row
            Row({ space: 8 }) {
              TextInput({ text: this.searchQuery, placeholder: hostAdminStrings(this.strings.language).memorySearchPlaceholder })
                .height(38).borderRadius(12).backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line })
                .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink)
                .layoutWeight(1)
                .onChange((val: string): void => { this.searchQuery = val; });

              Button(`+ ${hostAdminStrings(this.strings.language).add}`)
                .height(38).padding({ left: 12, right: 12 }).borderRadius(12)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontWeight(600)
                .fontColor('#FFFFFF').backgroundColor(this.palette.control)
                .onClick((): void => { this.creatingNew = true; });
            }
            .width('100%');

            if (this.loading) {
              Row() {
                TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 });
              }
              .padding({ top: 32 }).justifyContent(FlexAlign.Center).width('100%');
            } else if (this.errorText.length > 0) {
              Text(this.errorText).fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.dangerStrong).width('100%');
            } else if (this.filteredEntries().length === 0) {
              Text(hostAdminStrings(this.strings.language).memoryEmpty)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .padding({ top: 24, bottom: 24 })
                .width('100%');
            } else {
              Column() {
                ForEach(this.filteredEntries(), (entry: MemoryEntry, idx: number) => {
                  Column() {
                    if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                    Row({ space: 10 }) {
                      Column({ space: 3 }) {
                        Text(entry.title)
                          .fontSize(scaledFont(15, this.store.textSizeIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.ink)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis });
                        if (entry.description.length > 0) {
                          Text(entry.description)
                            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                            .fontColor(this.palette.ink3)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis });
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1);
                      KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.ink3 });
                    }
                    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
                    .width('100%')
                    .onClick((): void => { this.editingEntry = entry; });
                  }
                }, (entry: MemoryEntry): string => `${entry.id}:${entry.updatedAt}`);
              }
              .borderRadius(14)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .width('100%');
            }

            Text(providersThemesStrings(this.strings.language).memoryCloudSyncFooter)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .padding({ left: 4, right: 4 })
              .width('100%');
          }
          .padding({ left: 16, right: 16, top: 12, bottom: 32 + this.bottomInset })
          .width('100%');
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off);
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk)
      .bindSheet($$this.showImportSheet, this.ImportModal, {
        height: SheetSize.LARGE,
        dragBar: true,
        backgroundColor: this.palette.desk,
      });
    }
  }
}
