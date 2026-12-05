// MCP Terminal & Desktop Apps Sync sheet (1:1 port of Kettu for iOS McpTerminal.swift).
// Supports Turn On (plan + file diff preview), Turn Off (restore plan), Drift Resolution, and Backups Restore.

import { terminalTargetDisplayName } from '@kettu/kit';
import type {
  McpTerminalBackup,
  McpTerminalDrift,
  McpTerminalFileChange,
  McpTerminalOffPlan,
  McpTerminalPlan,
  McpTerminalPlanEntry,
  McpTerminalPlanImport,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { mcpStrings, McpStrings } from '../theme/McpStrings';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { TurnDots } from './TurnDots';

export type McpTerminalSheetMode = 'on' | 'off' | 'drift' | 'restore';

interface DriftChoiceItem {
  name: string;
  choice: 'file' | 'kettu';
}

@Component
export struct McpTerminalSheet {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop target: string = '';
  @Prop mode: McpTerminalSheetMode = 'on';
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @State private loading: boolean = true;
  @State private submitting: boolean = false;
  @State private errorText: string = '';
  @State private onPlan: McpTerminalPlan | null = null;
  @State private offPlan: McpTerminalOffPlan | null = null;
  @State private drifts: McpTerminalDrift[] = [];
  @State private driftChoices: DriftChoiceItem[] = [];
  @State private backups: McpTerminalBackup[] = [];
  onChanged: () => void = () => {};
  onClose: () => void = () => {};

  aboutToAppear(): void {
    void this.load();
  }

  private ms(): McpStrings {
    return mcpStrings(this.lang);
  }

  private titleText(): string {
    const name = terminalTargetDisplayName(this.target);
    if (this.mode === 'off') return this.ms().terminalOffTitle.replace('{name}', name);
    if (this.mode === 'drift') return this.ms().terminalDriftTitle.replace('{name}', name);
    if (this.mode === 'restore') return this.ms().terminalRestoreTitle.replace('{name}', name);
    return this.ms().terminalOnTitle.replace('{name}', name);
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      if (this.mode === 'on') {
        this.onPlan = await this.store.fetchMcpTerminalPlan(this.hostId, this.target);
      } else if (this.mode === 'off') {
        this.offPlan = await this.store.fetchMcpTerminalOffPlan(this.hostId, this.target);
      } else if (this.mode === 'drift') {
        const list = await this.store.fetchMcpTerminalDrift(this.hostId, this.target);
        this.drifts = list;
        this.driftChoices = list.map((d: McpTerminalDrift): DriftChoiceItem => ({
          name: d.name,
          choice: 'kettu',
        }));
      } else {
        this.backups = await this.store.fetchMcpTerminalBackups(this.hostId, this.target);
      }
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : String(err);
    } finally {
      this.loading = false;
    }
  }

  private choiceFor(name: string): 'file' | 'kettu' {
    for (let i = 0; i < this.driftChoices.length; i++) {
      if (this.driftChoices[i].name === name) return this.driftChoices[i].choice;
    }
    return 'kettu';
  }

  private setChoice(name: string, choice: 'file' | 'kettu'): void {
    const next = this.driftChoices.map((c: DriftChoiceItem): DriftChoiceItem => ({
      name: c.name,
      choice: c.name === name ? choice : c.choice,
    }));
    this.driftChoices = next;
  }

  private async applyOn(): Promise<void> {
    if (this.submitting || this.onPlan === null) return;
    this.submitting = true;
    this.errorText = '';
    try {
      await this.store.mcpTerminalOn(this.hostId, this.target, this.onPlan.id);
      this.onChanged();
      this.onClose();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : String(err);
    } finally {
      this.submitting = false;
    }
  }

  private async applyOff(): Promise<void> {
    if (this.submitting) return;
    this.submitting = true;
    this.errorText = '';
    try {
      await this.store.mcpTerminalOff(this.hostId, this.target);
      this.onChanged();
      this.onClose();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : String(err);
    } finally {
      this.submitting = false;
    }
  }

  private async applyDrift(): Promise<void> {
    if (this.submitting) return;
    this.submitting = true;
    this.errorText = '';
    try {
      const choices: Record<string, 'file' | 'kettu'> = {};
      for (let i = 0; i < this.driftChoices.length; i++) {
        choices[this.driftChoices[i].name] = this.driftChoices[i].choice;
      }
      await this.store.resolveMcpTerminalDrift(this.hostId, this.target, choices);
      this.onChanged();
      this.onClose();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : String(err);
    } finally {
      this.submitting = false;
    }
  }

  private async restoreBackup(backupId: string): Promise<void> {
    if (this.submitting) return;
    this.submitting = true;
    this.errorText = '';
    try {
      await this.store.restoreMcpTerminalBackup(this.hostId, this.target, backupId);
      this.onChanged();
      this.onClose();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : String(err);
    } finally {
      this.submitting = false;
    }
  }

  private formatTimestamp(ms: number): string {
    const d = new Date(ms);
    const pad = (n: number): string => (n < 10 ? `0${n}` : String(n));
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }

  @Builder
  private OnBody(plan: McpTerminalPlan) {
    Column({ space: 12 }) {
      if (plan.imports.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().terminalImportsHeading)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink3);
          ForEach(plan.imports, (item: McpTerminalPlanImport) => {
            Column({ space: 2 }) {
              Text(item.name)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              Text(item.command)
                .fontSize(scaledFont(11.5, this.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink3)
                .maxLines(2);
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(10)
            .borderRadius(10)
            .backgroundColor(this.palette.card);
          }, (item: McpTerminalPlanImport): string => `${item.name}:${item.command}`);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }

      if (plan.entries.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().terminalEntriesHeading)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink3);
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(plan.entries, (e: McpTerminalPlanEntry) => {
              Text(e.name)
                .fontSize(scaledFont(12, this.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .margin({ right: 6, bottom: 6 })
                .borderRadius(8)
                .backgroundColor(this.palette.subtle);
            }, (e: McpTerminalPlanEntry): string => `${e.name}:${e.replaces}`);
          }
          .width('100%');
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }

      ForEach(plan.files, (file: McpTerminalFileChange) => {
        Column({ space: 6 }) {
          Text(file.path)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          if (file.before.length > 0) {
            Text(`${this.ms().terminalDiffBefore}\n${file.before}`)
              .fontSize(scaledFont(11, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.danger)
              .padding(8)
              .borderRadius(8)
              .backgroundColor(this.palette.dangerTint)
              .width('100%')
              .maxLines(10);
          }
          if (file.after.length > 0) {
            Text(`${this.ms().terminalDiffAfter}\n${file.after}`)
              .fontSize(scaledFont(11, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.success)
              .padding(8)
              .borderRadius(8)
              .backgroundColor(this.palette.successTint)
              .width('100%')
              .maxLines(10);
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(10)
        .borderRadius(10)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line });
      }, (file: McpTerminalFileChange): string => file.path);
    }
    .width('100%');
  }

  @Builder
  private OffBody(plan: McpTerminalOffPlan) {
    Column({ space: 12 }) {
      if (plan.back.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().terminalBackHeading)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink3);
          ForEach(plan.back, (item: McpTerminalPlanImport) => {
            Text(`${item.name} · ${item.command}`)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .padding(10)
              .borderRadius(10)
              .backgroundColor(this.palette.card)
              .width('100%');
          }, (item: McpTerminalPlanImport): string => `${item.name}:${item.command}`);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }

      if (plan.removed.length > 0) {
        Column({ space: 6 }) {
          Text(this.ms().terminalRemovedHeading)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink3);
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(plan.removed, (name: string) => {
              Text(name)
                .fontSize(scaledFont(12, this.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.danger)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .margin({ right: 6, bottom: 6 })
                .borderRadius(8)
                .backgroundColor(this.palette.dangerTint);
            }, (name: string): string => name);
          }
          .width('100%');
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
    }
    .width('100%');
  }

  build() {
    Column({ space: 0 }) {
      Text(this.titleText())
        .fontSize(scaledFont(17, this.textSizeIndex))
        .fontWeight(600)
        .fontColor(this.palette.ink)
        .width('100%')
        .padding({ left: 18, right: 18, top: 16, bottom: 12 });

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.danger)
          .width('100%')
          .padding({ left: 18, right: 18, bottom: 8 });
      }

      if (this.loading) {
        Column() {
          TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 });
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center);
      } else {
        Scroll() {
          Column({ space: 10 }) {
            if (this.mode === 'on' && this.onPlan !== null) {
              this.OnBody(this.onPlan);
            } else if (this.mode === 'off' && this.offPlan !== null) {
              this.OffBody(this.offPlan);
            } else if (this.mode === 'drift') {
              ForEach(this.drifts, (d: McpTerminalDrift) => {
                Column({ space: 8 }) {
                  Row({ space: 8 }) {
                    Text(d.name)
                      .fontSize(scaledFont(14, this.textSizeIndex))
                      .fontWeight(600)
                      .fontColor(this.palette.ink)
                      .layoutWeight(1);
                    Text(d.kind)
                      .fontSize(scaledFont(11, this.textSizeIndex))
                      .fontColor(this.palette.warning)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .borderRadius(6)
                      .backgroundColor(this.palette.warningTint);
                  }
                  .width('100%');

                  if (d.command !== undefined && d.command.length > 0) {
                    Text(d.command)
                      .fontSize(scaledFont(11.5, this.textSizeIndex))
                      .fontFamily(MONO_FONT_FAMILY)
                      .fontColor(this.palette.ink3)
                      .width('100%');
                  }

                  Row({ space: 8 }) {
                    Button(this.ms().terminalDriftKeepFile)
                      .layoutWeight(1)
                      .height(34)
                      .fontSize(scaledFont(12.5, this.textSizeIndex))
                      .fontColor(this.choiceFor(d.name) === 'file' ? this.palette.primaryInk : this.palette.ink)
                      .backgroundColor(this.choiceFor(d.name) === 'file' ? this.palette.primaryBg : this.palette.subtle)
                      .borderRadius(9)
                      .onClick((): void => this.setChoice(d.name, 'file'));
                    Button(this.ms().terminalDriftUseKettu)
                      .layoutWeight(1)
                      .height(34)
                      .fontSize(scaledFont(12.5, this.textSizeIndex))
                      .fontColor(this.choiceFor(d.name) === 'kettu' ? this.palette.primaryInk : this.palette.ink)
                      .backgroundColor(this.choiceFor(d.name) === 'kettu' ? this.palette.primaryBg : this.palette.subtle)
                      .borderRadius(9)
                      .onClick((): void => this.setChoice(d.name, 'kettu'));
                  }
                  .width('100%');
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line });
              }, (d: McpTerminalDrift): string => `${d.name}:${this.choiceFor(d.name)}`);
            } else if (this.mode === 'restore') {
              if (this.backups.length === 0) {
                Text(this.ms().terminalNoBackups)
                  .fontSize(scaledFont(13.5, this.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .padding({ top: 24 })
                  .width('100%')
                  .textAlign(TextAlign.Center);
              } else {
                ForEach(this.backups, (b: McpTerminalBackup) => {
                  Row({ space: 10 }) {
                    Column({ space: 2 }) {
                      Text(this.formatTimestamp(b.at))
                        .fontSize(scaledFont(14, this.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink);
                      Text(`${b.reason} · ${b.servers} servers`)
                        .fontSize(scaledFont(12, this.textSizeIndex))
                        .fontColor(this.palette.ink3);
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1);

                    Button(this.ms().terminalRestoreAction)
                      .height(34)
                      .fontSize(scaledFont(12.5, this.textSizeIndex))
                      .fontColor(this.palette.primaryInk)
                      .backgroundColor(this.palette.primaryBg)
                      .borderRadius(9)
                      .enabled(!this.submitting)
                      .onClick((): void => { void this.restoreBackup(b.id); });
                  }
                  .width('100%')
                  .padding(12)
                  .borderRadius(12)
                  .backgroundColor(this.palette.card)
                  .border({ width: 0.5, color: this.palette.line });
                }, (b: McpTerminalBackup): string => b.id);
              }
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 16 });
        }
        .layoutWeight(1)
        .width('100%');
      }

      Divider().color(this.palette.line).strokeWidth(0.5);
      Row({ space: 10 }) {
        Button(this.ms().close)
          .layoutWeight(1)
          .height(42)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(12)
          .onClick((): void => this.onClose());

        if (this.mode === 'on') {
          Button(this.ms().terminalOnAction)
            .layoutWeight(1)
            .height(42)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(12)
            .enabled(!this.loading && !this.submitting && this.onPlan !== null)
            .onClick((): void => { void this.applyOn(); });
        } else if (this.mode === 'off') {
          Button(this.ms().terminalOffAction)
            .layoutWeight(1)
            .height(42)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .backgroundColor(this.palette.dangerTint)
            .borderRadius(12)
            .enabled(!this.loading && !this.submitting)
            .onClick((): void => { void this.applyOff(); });
        } else if (this.mode === 'drift') {
          Button(this.ms().terminalDriftApply)
            .layoutWeight(1)
            .height(42)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(12)
            .enabled(!this.loading && !this.submitting && this.drifts.length > 0)
            .onClick((): void => { void this.applyDrift(); });
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 18 });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
