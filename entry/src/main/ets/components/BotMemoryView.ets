// Bot Shared Memory & External Memory Proposals view —
// 1:1 port of Kettu for iOS BotMemoryView.swift (PRs #131, #132, #133, #142):
// - Waiting for you: pending external BotMemoryProposal approval cards (Remember / Skip via answerBotMemoryProposal).
// - Raised search bar + Bot shared memory list (listMemory / saveMemory / removeMemory for botMemoryScope).
// - Swipe Edit / Delete + long-press context menu (Edit, Copy Markdown, Delete...).
// - Add / Edit memory modal sheet (respecting title/description/body caps).
// - Precedence footer ("Priority: Project › <Bot> › Global").

import {
  botMemoryScope,
  MEMORY_DRAFT_BODY_CHARS,
  MEMORY_DRAFT_DESCRIPTION_CHARS,
  MEMORY_DRAFT_TITLE_CHARS,
} from '@kettu/kit';
import type {
  BotMemoryProposal,
  BotView,
  MemoryDraft,
  MemoryEntry,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { botV2Strings, relativeTimeText } from '../theme/BotV2Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { scaledFont } from '../theme/Typography';
import { BotDetailEmptyStage, copyPlainText } from './BotV2Parts';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct BotMemoryView {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop bot: BotView;
  @Prop @Watch('onExternalAddTrigger') addTrigger: number = 0;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  onOpenHostMemory: (hostId: string) => void = () => {};

  @State entries: MemoryEntry[] = [];
  @State loading: boolean = false;
  @State loadError: string = '';
  @State searchQuery: string = '';
  @State busyProposalId: string = '';

  // Add / Edit modal sheet state
  @State editorOpen: boolean = false;
  @State editingEntry: MemoryEntry | null = null;
  @State draftTitle: string = '';
  @State draftDescription: string = '';
  @State draftBody: string = '';
  @State saving: boolean = false;
  @State saveError: string = '';

  aboutToAppear(): void {
    void this.reloadAll();
  }

  onExternalAddTrigger(): void {
    if (this.addTrigger > 0) {
      this.openAddEditor();
    }
  }

  private hostOnline(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private proposals(): BotMemoryProposal[] {
    return this.store.botMemoryProposalsFor(this.hostId, this.bot.id);
  }

  private async reloadAll(): Promise<void> {
    if (!this.hostOnline()) return;
    this.loading = true;
    this.loadError = '';
    try {
      const list = await this.store.listMemory(this.hostId, botMemoryScope(this.bot.id));
      this.entries = list.slice().sort((a: MemoryEntry, b: MemoryEntry): number => b.updatedAt - a.updatedAt);
    } catch (error) {
      this.loadError = (error as Error).message;
    } finally {
      this.loading = false;
    }
    try {
      await this.store.botMemoryProposals(this.hostId, this.bot.id);
    } catch { /* ignore */ }
  }

  private filteredEntries(): MemoryEntry[] {
    const q = this.searchQuery.trim().toLowerCase();
    if (q.length === 0) return this.entries;
    return this.entries.filter((e: MemoryEntry): boolean =>
      e.title.toLowerCase().includes(q) ||
      e.description.toLowerCase().includes(q) ||
      e.body.toLowerCase().includes(q));
  }

  private openAddEditor(): void {
    this.editingEntry = null;
    this.draftTitle = '';
    this.draftDescription = '';
    this.draftBody = '';
    this.saveError = '';
    this.editorOpen = true;
  }

  private openEditEditor(entry: MemoryEntry): void {
    this.editingEntry = entry;
    this.draftTitle = entry.title;
    this.draftDescription = entry.description;
    this.draftBody = entry.body;
    this.saveError = '';
    this.editorOpen = true;
  }

  private async saveEditor(): Promise<void> {
    const title = this.draftTitle.trim();
    if (title.length === 0 || !this.hostOnline() || this.saving) return;
    this.saving = true;
    this.saveError = '';
    try {
      const draft: MemoryDraft = {
        title: title.slice(0, MEMORY_DRAFT_TITLE_CHARS),
        description: this.draftDescription.trim().slice(0, MEMORY_DRAFT_DESCRIPTION_CHARS),
        body: this.draftBody.trim().slice(0, MEMORY_DRAFT_BODY_CHARS),
      };
      const saved = await this.store.saveMemory(
        this.hostId,
        botMemoryScope(this.bot.id),
        this.editingEntry !== null ? this.editingEntry.id : null,
        draft,
      );
      const next = this.entries.filter((e: MemoryEntry): boolean => e.id !== saved.id);
      next.unshift(saved);
      this.entries = next;
      this.editorOpen = false;
    } catch (error) {
      this.saveError = (error as Error).message;
    } finally {
      this.saving = false;
    }
  }

  private confirmDelete(entry: MemoryEntry): void {
    const s = botV2Strings(this.lang);
    this.getUIContext().showAlertDialog({
      title: s.deleteMemoryTitle.replace('{title}', entry.title),
      message: s.deleteMemoryBody.replace('{name}', this.bot.name),
      primaryButton: { value: s.cancel, action: (): void => {} },
      secondaryButton: {
        value: s.deletePermanently,
        fontColor: this.palette.dangerStrong,
        action: (): void => { void this.performDelete(entry); },
      },
    });
  }

  private async performDelete(entry: MemoryEntry): Promise<void> {
    if (!this.hostOnline()) return;
    try {
      await this.store.removeMemory(this.hostId, botMemoryScope(this.bot.id), entry.id);
      this.entries = this.entries.filter((e: MemoryEntry): boolean => e.id !== entry.id);
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    }
  }

  private copyEntryMarkdown(entry: MemoryEntry): void {
    const parts: string[] = [`# ${entry.title}`];
    if (entry.description.length > 0) parts.push(entry.description);
    if (entry.body.length > 0) parts.push('', entry.body);
    copyPlainText(parts.join('\n'));
    this.store.showToast(botV2Strings(this.lang).copiedMemory, '', undefined, 'copy');
  }

  private async answerProposal(prop: BotMemoryProposal, remember: boolean): Promise<void> {
    if (!this.hostOnline() || this.busyProposalId.length > 0) return;
    this.busyProposalId = prop.id;
    try {
      await this.store.answerBotMemoryProposal(this.hostId, this.bot.id, prop.sessionId, prop.entryId, remember);
      if (remember) {
        await this.reloadAll();
      }
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    } finally {
      this.busyProposalId = '';
    }
  }

  @Builder
  private EntryContextMenu(entry: MemoryEntry) {
    Menu() {
      MenuItem({ content: botV2Strings(this.lang).editMemory })
        .enabled(this.hostOnline())
        .onClick((): void => this.openEditEditor(entry));
      MenuItem({ content: botV2Strings(this.lang).copyMarkdown })
        .onClick((): void => this.copyEntryMarkdown(entry));
      MenuItem({ content: botV2Strings(this.lang).deleteAction })
        .enabled(this.hostOnline())
        .onClick((): void => this.confirmDelete(entry));
    }
  }

  @Builder
  private EntrySwipeActions(entry: MemoryEntry) {
    Row({ space: 6 }) {
      Button(botV2Strings(this.lang).editAction, { type: ButtonType.Normal })
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.control)
        .borderRadius(12)
        .height('100%')
        .padding({ left: 12, right: 12 })
        .onClick((): void => this.openEditEditor(entry));
      Button(botV2Strings(this.lang).deleteAction, { type: ButtonType.Normal })
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.dangerStrong)
        .borderRadius(12)
        .height('100%')
        .padding({ left: 12, right: 12 })
        .onClick((): void => this.confirmDelete(entry));
    }
    .padding({ left: 8 })
    .height('100%');
  }

  @Builder
  private MemoryEditorModal() {
    if (this.editorOpen) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#55000000')
          .onClick((): void => { if (!this.saving) this.editorOpen = false; });

        Column({ space: 12 }) {
          Column()
            .width(36)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.palette.faint)
            .margin({ top: 10 });

          Row() {
            Text(this.editingEntry !== null
              ? botV2Strings(this.lang).editMemory
              : botV2Strings(this.lang).addMemory)
              .fontSize(scaledFont(16.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'close', iconSize: 14, tint: this.palette.ink2 });
            }
            .width(30)
            .height(30)
            .borderRadius(15)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => { if (!this.saving) this.editorOpen = false; });
          }
          .width('100%')
          .padding({ left: 18, right: 16 });

          Scroll() {
            Column({ space: 10 }) {
              TextInput({
                text: this.draftTitle,
                placeholder: botV2Strings(this.lang).memoryTitlePlaceholder,
              })
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(12)
                .height(42)
                .maxLength(MEMORY_DRAFT_TITLE_CHARS)
                .onChange((v: string): void => { this.draftTitle = v; });

              TextInput({
                text: this.draftDescription,
                placeholder: botV2Strings(this.lang).memoryDescPlaceholder,
              })
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(12)
                .height(40)
                .maxLength(MEMORY_DRAFT_DESCRIPTION_CHARS)
                .onChange((v: string): void => { this.draftDescription = v; });

              TextArea({
                text: this.draftBody,
                placeholder: botV2Strings(this.lang).memoryBodyPlaceholder,
              })
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(12)
                .constraintSize({ minHeight: 130, maxHeight: 240 })
                .maxLength(MEMORY_DRAFT_BODY_CHARS)
                .onChange((v: string): void => { this.draftBody = v; });

              if (this.saveError.length > 0) {
                Text(this.saveError)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.danger)
                  .width('100%');
              }

              Row({ space: 10 }) {
                Button(botV2Strings(this.lang).cancel, { type: ButtonType.Normal })
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .backgroundColor(this.palette.subtle)
                  .borderRadius(12)
                  .enabled(!this.saving)
                  .onClick((): void => { this.editorOpen = false; });

                Button(botV2Strings(this.lang).save, { type: ButtonType.Normal })
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.primaryInk)
                  .backgroundColor(this.palette.primaryBg)
                  .borderRadius(12)
                  .enabled(this.draftTitle.trim().length > 0 && !this.saving && this.hostOnline())
                  .onClick((): void => { void this.saveEditor(); });
              }
              .width('100%')
              .padding({ top: 4 });
            }
            .width('100%')
            .padding({ left: 18, right: 18, bottom: 26 + this.bottomInset });
          }
          .scrollBar(BarState.Off)
          .constraintSize({ maxHeight: 480 });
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
      List({ space: 8 }) {
        // Pending external BotMemoryProposals ("Waiting for you")
        if (this.proposals().length > 0) {
          ListItem() {
            Text(`${botV2Strings(this.lang).waitingForYou} (${this.proposals().length})`)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.att)
              .padding({ left: 4, top: 6, bottom: 2 });
          }

          ForEach(this.proposals(), (prop: BotMemoryProposal) => {
            ListItem() {
              Column({ space: 8 }) {
                Row({ space: 7 }) {
                  KettuIcon({ icon: 'brain', iconSize: 15, tint: this.palette.att });
                  Text(prop.title)
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink)
                    .layoutWeight(1);
                  Text(relativeTimeText(prop.createdAt, this.lang))
                    .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .width('100%');

                if (prop.description.length > 0) {
                  Text(prop.description)
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontColor(this.palette.ink2)
                    .width('100%');
                }

                Row({ space: 8 }) {
                  Button(botV2Strings(this.lang).skipAction, { type: ButtonType.Normal })
                    .layoutWeight(1)
                    .height(36)
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontColor(this.palette.ink2)
                    .backgroundColor(this.palette.subtle)
                    .borderRadius(10)
                    .enabled(this.hostOnline() && this.busyProposalId.length === 0)
                    .onClick((): void => { void this.answerProposal(prop, false); });

                  Button(botV2Strings(this.lang).rememberAction, { type: ButtonType.Normal })
                    .layoutWeight(1)
                    .height(36)
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.primaryInk)
                    .backgroundColor(this.palette.primaryBg)
                    .borderRadius(10)
                    .enabled(this.hostOnline() && this.busyProposalId.length === 0)
                    .onClick((): void => { void this.answerProposal(prop, true); });
                }
                .width('100%');
              }
              .width('100%')
              .padding(12)
              .backgroundColor(this.palette.card)
              .borderRadius(14)
              .border({ width: 1, color: this.palette.attRing });
            }
          }, (prop: BotMemoryProposal): string => `mp-${prop.id}`);

          ListItem() {
            Text(botV2Strings(this.lang).externalProposalFooter.replace('{name}', this.bot.name))
              .fontSize(scaledFont(11.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .padding({ left: 4, right: 4, bottom: 6 });
          }
        }

        // Raised search bar
        if (this.entries.length > 0 || this.searchQuery.length > 0) {
          ListItem() {
            Row({ space: 8 }) {
              KettuIcon({ icon: 'search', iconSize: 15, tint: this.palette.ink3 });
              TextInput({
                text: this.searchQuery,
                placeholder: botV2Strings(this.lang).searchMemory,
              })
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .placeholderColor(this.palette.faint)
                .backgroundColor(Color.Transparent)
                .layoutWeight(1)
                .height(34)
                .padding(0)
                .onChange((val: string): void => { this.searchQuery = val; });
              if (this.searchQuery.length > 0) {
                Stack({ alignContent: Alignment.Center }) {
                  KettuIcon({ icon: 'close', iconSize: 13, tint: this.palette.ink3 });
                }
                .width(24)
                .height(24)
                .onClick((): void => { this.searchQuery = ''; });
              }
            }
            .width('100%')
            .padding({ left: 12, right: 10, top: 4, bottom: 4 })
            .backgroundColor(this.palette.card)
            .borderRadius(12)
            .border({ width: 0.5, color: this.palette.line });
          }
        }

        if (this.loading && this.entries.length === 0) {
          ListItem() {
            Row({ space: 8 }) {
              TurnDots({
                phase: 'chase',
                color: this.palette.control,
                dotGridSize: 16,
                reduceMotion: this.store.reduceMotion,
              });
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 48, bottom: 48 });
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
        } else if (this.filteredEntries().length === 0 && this.proposals().length === 0) {
          ListItem() {
            BotDetailEmptyStage({
              icon: 'brain',
              title: botV2Strings(this.lang).noMemoryYet,
              description: botV2Strings(this.lang).noMemoryYetBody.replace('{name}', this.bot.name),
              actionLabel: this.hostOnline() ? botV2Strings(this.lang).addMemory : '',
              onAction: (): void => this.openAddEditor(),
              palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
        } else {
          if (this.filteredEntries().length > 0) {
            ListItem() {
              Text(`${botV2Strings(this.lang).sharedMemory} (${this.filteredEntries().length})`)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3)
                .padding({ left: 4, top: 6, bottom: 2 });
            }

            ForEach(this.filteredEntries(), (entry: MemoryEntry) => {
              ListItem() {
                Column({ space: 4 }) {
                  Row({ space: 8 }) {
                    Text(entry.title)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1);
                    Text(relativeTimeText(entry.updatedAt, this.lang))
                      .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                  .width('100%');

                  if (entry.description.length > 0) {
                    Text(entry.description)
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontColor(this.palette.ink2)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%');
                  } else if (entry.body.length > 0) {
                    Text(entry.body)
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%');
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding({ left: 13, right: 13, top: 11, bottom: 11 })
                .backgroundColor(this.palette.card)
                .borderRadius(14)
                .border({ width: 0.5, color: this.palette.line })
                .onClick((): void => this.openEditEditor(entry))
                .bindContextMenu((): void => { this.EntryContextMenu(entry); }, ResponseType.LongPress);
              }
              .swipeAction({
                end: { builder: (): void => { this.EntrySwipeActions(entry); } },
              });
            }, (entry: MemoryEntry): string => `me-${entry.id}-${entry.updatedAt}`);
          }
        }

        // Precedence footer + direct link to HostMemoryPage
        ListItem() {
          Column({ space: 10 }) {
            Text(botV2Strings(this.lang).memoryPriorityFooter.replace('{name}', this.bot.name))
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%');
            Row({ space: 6 }) {
              KettuIcon({ icon: 'brain', iconSize: 15, tint: this.palette.control });
              Text(hostAdminStrings(this.lang).memoryViewAllOnHost)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control);
              KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.control });
            }
            .padding({ top: 4, bottom: 4 })
            .onClick((): void => this.onOpenHostMemory(this.hostId));
          }
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 6, right: 6, top: 10, bottom: 28 + this.bottomInset })
          .width('100%');
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 14, right: 14, top: 8 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);

      this.MemoryEditorModal();
    }
    .width('100%')
    .height('100%');
  }
}
