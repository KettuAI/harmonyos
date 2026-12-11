// Memory entry editor / viewer page (1:1 port of Kettu/Hosts/MemoryEntryPage.swift):
// Supports creating, viewing, editing, saving, deleting, and moving a project memory to Global.

import {
  MEMORY_DRAFT_BODY_CHARS,
  MEMORY_DRAFT_DESCRIPTION_CHARS,
  MEMORY_DRAFT_TITLE_CHARS,
} from '@kettu/kit';
import type { MemoryDraft, MemoryEntry, MemoryScope } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { scaledFont } from '../theme/Typography';
import { PageTitleBar } from '../components/PageTitleBar';
import { showAppToast } from '../components/ToastOverlay';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct MemoryEntryPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop scope: MemoryScope;
  @Prop initialEntry: MemoryEntry | null = null;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};
  onSaved: () => void = () => {};

  @State titleDraft: string = '';
  @State descDraft: string = '';
  @State bodyDraft: string = '';
  @State saving: boolean = false;
  @State confirmDelete: boolean = false;
  @State confirmMoveGlobal: boolean = false;
  @State errorText: string = '';

  aboutToAppear(): void {
    if (this.initialEntry !== null) {
      this.titleDraft = this.initialEntry.title;
      this.descDraft = this.initialEntry.description;
      this.bodyDraft = this.initialEntry.body;
    }
  }

  private canSave(): boolean {
    return this.titleDraft.trim().length > 0 && this.bodyDraft.trim().length > 0 && !this.saving;
  }

  private async saveEntry(): Promise<void> {
    if (!this.canSave()) return;
    this.saving = true;
    this.errorText = '';
    const draft: MemoryDraft = {
      title: this.titleDraft.trim().slice(0, MEMORY_DRAFT_TITLE_CHARS),
      description: this.descDraft.trim().slice(0, MEMORY_DRAFT_DESCRIPTION_CHARS),
      body: this.bodyDraft.trim().slice(0, MEMORY_DRAFT_BODY_CHARS),
    };
    try {
      await this.store.saveMemory(this.hostId, this.scope, this.initialEntry?.id ?? null, draft);
      showAppToast(hostAdminStrings(this.strings.language).save, '', undefined, 'check-circle');
      this.onSaved();
      this.onBack();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : 'Save failed';
    } finally {
      this.saving = false;
    }
  }

  private async deleteEntry(): Promise<void> {
    if (this.initialEntry === null || this.saving) return;
    this.saving = true;
    this.errorText = '';
    try {
      await this.store.removeMemory(this.hostId, this.scope, this.initialEntry.id);
      this.onSaved();
      this.onBack();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : 'Delete failed';
    } finally {
      this.saving = false;
    }
  }

  private async moveToGlobal(): Promise<void> {
    if (this.initialEntry === null || this.scope.layer !== 'project' || this.saving) return;
    this.saving = true;
    this.errorText = '';
    try {
      await this.store.moveMemoryToGlobal(this.hostId, this.scope.project, this.initialEntry.id);
      showAppToast(hostAdminStrings(this.strings.language).memoryMoveToGlobal, '', undefined, 'check-circle');
      this.onSaved();
      this.onBack();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : 'Move failed';
    } finally {
      this.saving = false;
    }
  }

  build() {
    Column() {
      PageTitleBar({
        title: this.initialEntry === null
          ? hostAdminStrings(this.strings.language).memoryAddEntry
          : hostAdminStrings(this.strings.language).memoryEditEntry,
        backLabel: hostAdminStrings(this.strings.language).back,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        onBack: (): void => this.onBack(),
      });

      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 6 }) {
            Text(hostAdminStrings(this.strings.language).memoryEntryTitle)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
              .fontColor(this.palette.ink3).padding({ left: 4 });
            TextInput({ text: this.titleDraft, placeholder: hostAdminStrings(this.strings.language).memoryEntryTitle })
              .height(44).borderRadius(12).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink)
              .maxLength(MEMORY_DRAFT_TITLE_CHARS)
              .onChange((val: string): void => { this.titleDraft = val; });
          }
          .alignItems(HorizontalAlign.Start).width('100%');

          Column({ space: 6 }) {
            Text(hostAdminStrings(this.strings.language).memoryEntryDesc)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
              .fontColor(this.palette.ink3).padding({ left: 4 });
            TextInput({ text: this.descDraft, placeholder: hostAdminStrings(this.strings.language).memoryEntryDesc })
              .height(44).borderRadius(12).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink)
              .maxLength(MEMORY_DRAFT_DESCRIPTION_CHARS)
              .onChange((val: string): void => { this.descDraft = val; });
          }
          .alignItems(HorizontalAlign.Start).width('100%');

          Column({ space: 6 }) {
            Text(hostAdminStrings(this.strings.language).memoryEntryBody)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
              .fontColor(this.palette.ink3).padding({ left: 4 });
            TextArea({ text: this.bodyDraft, placeholder: hostAdminStrings(this.strings.language).memoryEntryBody })
              .height(220).borderRadius(14).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink)
              .padding(12)
              .onChange((val: string): void => { this.bodyDraft = val; });
          }
          .alignItems(HorizontalAlign.Start).width('100%');

          if (this.errorText.length > 0) {
            Text(this.errorText).fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.dangerStrong).width('100%');
          }

          Button(this.saving ? hostAdminStrings(this.strings.language).loading : hostAdminStrings(this.strings.language).save)
            .width('100%').height(46).borderRadius(14)
            .fontSize(scaledFont(15, this.store.textSizeIndex)).fontWeight(600)
            .fontColor('#FFFFFF')
            .backgroundColor(this.canSave() ? this.palette.control : this.palette.disabled)
            .enabled(this.canSave())
            .onClick((): void => { void this.saveEntry(); });

          if (this.initialEntry !== null && this.scope.layer === 'project') {
            if (this.confirmMoveGlobal) {
              Column({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).memoryMoveToGlobalConfirm)
                  .fontSize(scaledFont(13, this.store.textSizeIndex)).fontColor(this.palette.ink2);
                Row({ space: 8 }) {
                  Button(hostAdminStrings(this.strings.language).cancel)
                    .height(36).borderRadius(10).layoutWeight(1)
                    .fontColor(this.palette.ink).backgroundColor(this.palette.subtle)
                    .onClick((): void => { this.confirmMoveGlobal = false; });
                  Button(hostAdminStrings(this.strings.language).memoryMoveToGlobal)
                    .height(36).borderRadius(10).layoutWeight(1)
                    .fontColor('#FFFFFF').backgroundColor(this.palette.control)
                    .onClick((): void => { void this.moveToGlobal(); });
                }
              }
              .padding(12).borderRadius(12).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line }).width('100%');
            } else {
              Button(hostAdminStrings(this.strings.language).memoryMoveToGlobal)
                .width('100%').height(42).borderRadius(12)
                .fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control).backgroundColor(this.palette.controlTint)
                .onClick((): void => { this.confirmMoveGlobal = true; });
            }
          }

          if (this.initialEntry !== null) {
            if (this.confirmDelete) {
              Row({ space: 10 }) {
                Button(hostAdminStrings(this.strings.language).cancel)
                  .height(40).borderRadius(12).layoutWeight(1)
                  .fontColor(this.palette.ink).backgroundColor(this.palette.subtle)
                  .onClick((): void => { this.confirmDelete = false; });
                Button(hostAdminStrings(this.strings.language).delete)
                  .height(40).borderRadius(12).layoutWeight(1)
                  .fontColor('#FFFFFF').backgroundColor(this.palette.dangerStrong)
                  .onClick((): void => { void this.deleteEntry(); });
              }.width('100%');
            } else {
              Button(hostAdminStrings(this.strings.language).delete)
                .width('100%').height(42).borderRadius(12)
                .fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(FontWeight.Medium)
                .fontColor(this.palette.dangerStrong).backgroundColor(this.palette.dangerTint)
                .onClick((): void => { this.confirmDelete = true; });
            }
          }
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 32 + this.bottomInset })
        .width('100%');
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
