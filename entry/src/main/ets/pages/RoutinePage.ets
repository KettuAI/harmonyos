// Routine detail screen, schedule editor modal, paginated run history, and
// RoutineRunBanner (liquid-glass top banner shown when inspecting a routine run
// inside SessionDetailPage).
// Ported 1:1 from Kettu for iOS RoutinePage.swift.

import {
  isRoutineRunActive,
  routineRowStatus,
  scheduleProblem,
} from '@kettu/kit';
import type {
  PermissionScope,
  Routine,
  RoutineOption,
  RoutineRef,
  RoutineRun,
  RoutineSchedule,
  RoutineUpdatePatch,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import {
  formatRoutineDateTime,
  formatRoutineSchedule,
  routineCopy,
  routineRowStatusLabel,
  routineRunDurationText,
  routineRunStatusLabel,
} from '../theme/RoutineStrings';
import { KettuIcon } from '../components/KettuIcon';
import { RoutineScopeRows, RoutineTimeLimitRow, RoutineWhereRows } from '../components/RoutineForm';
import type { RoutineWhereSelection } from '../components/RoutineForm';
import { ScheduleEditor } from '../components/ScheduleEditor';
import { TurnDots } from '../components/TurnDots';

/** Liquid-glass banner shown at the top of SessionDetailPage when viewing a routine run. */
@Component
export struct RoutineRunBanner {
  @Prop routineRef: RoutineRef;
  @Prop routineName: string = '';
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  onOpenRoutine?: () => void;

  private subtitle(): string {
    const c = routineCopy(this.lang);
    const kind = this.routineRef.trigger === 'manual' ? c.runBannerManual : c.runBannerScheduled;
    if (this.routineRef.scheduledFor !== undefined && this.routineRef.scheduledFor > 0) {
      return `${kind} · ${formatRoutineDateTime(this.routineRef.scheduledFor, this.lang)}`;
    }
    return kind;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(14)
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
          policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
          colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
          inactiveColor: this.palette.card,
        });

      Row({ space: 10 }) {
        KettuIcon({ icon: 'routines', iconSize: 16, tint: this.palette.fox });
        Column({ space: 1 }) {
          Text(this.routineName.length > 0 ? this.routineName : this.routineRef.routineId)
            .fontSize(13.5)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(this.subtitle())
            .fontSize(11.5)
            .fontColor(this.palette.ink3)
            .maxLines(1);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);

        if (this.onOpenRoutine !== undefined) {
          Text(routineCopy(this.lang).openRoutine)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(9)
            .backgroundColor(this.palette.controlTint)
            .onClick((): void => {
              if (this.onOpenRoutine !== undefined) this.onOpenRoutine();
            });
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .borderRadius(14)
    .border({ width: 0.5, color: this.isDark ? '#30FFFFFF' : this.palette.line })
    .clip(true);
  }
}

@Component
export struct RoutinePage {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop routineId: string = '';
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  onBack: () => void = () => {};
  onOpenSession: (sessionId: string) => void = () => {};
  onDuplicate: (routine: Routine) => void = () => {};

  @State editingName: string = '';
  @State editingPrompt: string = '';
  @State nameDirty: boolean = false;
  @State promptDirty: boolean = false;
  @State showScheduleModal: boolean = false;
  @State draftSchedule: RoutineSchedule = { kind: 'weekly', days: [0, 1, 2, 3, 4, 5, 6], time: '09:00' };
  @State runs: RoutineRun[] = [];
  @State olderCursor: number | undefined = undefined;
  @State loadingRuns: boolean = false;
  @State runningNow: boolean = false;
  @State cancellingRunId: string = '';
  @State confirmDelete: boolean = false;
  @State deleting: boolean = false;
  @State errorText: string = '';

  aboutToAppear(): void {
    const rt = this.routine();
    if (rt !== undefined) {
      this.editingName = rt.name;
      this.editingPrompt = rt.prompt;
      this.draftSchedule = rt.trigger.schedule;
      if (rt.unseen.failed > 0 || rt.unseen.ended > 0) {
        void this.store.markRoutineSeen(rt.hostId, rt.id);
      }
    }
    void this.loadRuns(true);
  }

  private routine(): Routine | undefined {
    return this.store.routineFor(this.hostId, this.routineId);
  }

  private hostOnline(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private async loadRuns(reset: boolean): Promise<void> {
    if (this.loadingRuns) return;
    this.loadingRuns = true;
    try {
      const page = await this.store.loadRoutineRuns(this.hostId, this.routineId, reset ? undefined : this.olderCursor);
      if (reset) {
        this.runs = page.runs;
      } else {
        const seen = new Set<string>(this.runs.map((r: RoutineRun): string => r.id));
        const merged = this.runs.slice();
        for (let i = 0; i < page.runs.length; i++) {
          if (!seen.has(page.runs[i].id)) merged.push(page.runs[i]);
        }
        this.runs = merged;
      }
      this.olderCursor = page.older;
    } finally {
      this.loadingRuns = false;
    }
  }

  private async patchRoutine(patch: RoutineUpdatePatch): Promise<void> {
    if (!this.hostOnline()) return;
    this.errorText = '';
    try {
      await this.store.updateRoutine(this.hostId, this.routineId, patch);
    } catch (e) {
      this.errorText = (e as Error).message;
    }
  }

  private async saveNameAndPrompt(): Promise<void> {
    const rt = this.routine();
    if (rt === undefined) return;
    const patch: RoutineUpdatePatch = {};
    const trimmedName = this.editingName.trim();
    if (this.nameDirty && trimmedName.length > 0 && trimmedName !== rt.name) {
      patch.name = trimmedName;
    }
    const trimmedPrompt = this.editingPrompt.trim();
    if (this.promptDirty && trimmedPrompt.length > 0 && trimmedPrompt !== rt.prompt) {
      patch.prompt = trimmedPrompt;
    }
    this.nameDirty = false;
    this.promptDirty = false;
    if (patch.name !== undefined || patch.prompt !== undefined) {
      await this.patchRoutine(patch);
    }
  }

  private async handleRunNow(): Promise<void> {
    if (this.runningNow || !this.hostOnline()) return;
    this.runningNow = true;
    this.errorText = '';
    try {
      const run = await this.store.runRoutineNow(this.hostId, this.routineId);
      if (run !== undefined) {
        this.runs = [run].concat(this.runs.filter((r: RoutineRun): boolean => r.id !== run.id));
        if (run.sessionId !== undefined && run.sessionId.length > 0) {
          const fullId = run.sessionId.includes('/') ? run.sessionId : `${this.hostId}/${run.sessionId}`;
          this.onOpenSession(fullId);
        }
      }
    } catch (e) {
      this.errorText = (e as Error).message;
    } finally {
      this.runningNow = false;
    }
  }

  private async handleCancelRun(runId: string): Promise<void> {
    if (this.cancellingRunId.length > 0 || !this.hostOnline()) return;
    this.cancellingRunId = runId;
    this.errorText = '';
    try {
      await this.store.cancelRoutineRun(this.hostId, runId);
      await this.loadRuns(true);
    } catch (e) {
      this.errorText = (e as Error).message;
    } finally {
      this.cancellingRunId = '';
    }
  }

  private async handleDelete(): Promise<void> {
    if (this.deleting) return;
    this.deleting = true;
    try {
      await this.store.deleteRoutine(this.hostId, this.routineId);
      this.confirmDelete = false;
      this.onBack();
    } catch (e) {
      this.errorText = (e as Error).message;
      this.deleting = false;
    }
  }

  private runStatusColor(status: string): string {
    if (status === 'running' || status === 'starting' || status === 'queued' || status === 'waiting') {
      return this.palette.fox;
    }
    if (status === 'done') return this.palette.ok;
    if (status === 'failed') return this.palette.danger;
    return this.palette.ink3;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        // Navigation header
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => this.onBack());

          Text(this.routine()?.name ?? routineCopy(this.lang).routinesTitle)
            .fontSize(17)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);

          if (this.routine() !== undefined) {
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'more', iconSize: 18, tint: this.palette.ink2 });
            }
            .width(36)
            .height(36)
            .borderRadius(18)
            .backgroundColor(this.palette.subtle)
            .bindMenu(this.OverflowMenu());
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.topInset + 8, bottom: 10 })
        .backgroundColor(this.palette.app)
        .border({ width: { bottom: 0.5 }, color: this.palette.lineSubtle })
        .alignItems(VerticalAlign.Center);

        if (this.routine() === undefined) {
          Column({ space: 10 }) {
            KettuIcon({ icon: 'routines', iconSize: 28, tint: this.palette.faint });
            Text(routineCopy(this.lang).rcSettledDeleted)
              .fontSize(14)
              .fontColor(this.palette.ink3);
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center);
        } else {
          this.DetailBody(this.routine()!);
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk);

      // Schedule edit modal overlay
      if (this.showScheduleModal) {
        this.ScheduleModal();
      }

      // Delete confirmation modal
      if (this.confirmDelete) {
        this.DeleteConfirmModal();
      }
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private OverflowMenu() {
    Menu() {
      if (this.routine() !== undefined) {
        MenuItem({ content: routineCopy(this.lang).duplicate })
          .onClick((): void => {
            const rt = this.routine();
            if (rt !== undefined) this.onDuplicate(rt);
          });
      }
      if (this.hostOnline()) {
        MenuItem({ content: routineCopy(this.lang).delete })
          .contentFontColor(this.palette.danger)
          .onClick((): void => {
            this.confirmDelete = true;
          });
      }
    }
  }

  @Builder
  private DetailBody(rt: Routine) {
    Scroll() {
      Column({ space: 16 }) {
        if (!this.hostOnline()) {
          Row({ space: 8 }) {
            KettuIcon({ icon: 'wifi-off', iconSize: 15, tint: this.palette.warning });
            Text(routineCopy(this.lang).offlineNote)
              .fontSize(12.5)
              .fontColor(this.palette.warning)
              .layoutWeight(1);
          }
          .width('100%')
          .padding(11)
          .borderRadius(12)
          .backgroundColor(this.palette.warningTint);
        }

        if (this.errorText.length > 0) {
          Text(this.errorText)
            .fontSize(12.5)
            .fontColor(this.palette.danger)
            .padding(10)
            .width('100%')
            .borderRadius(10)
            .backgroundColor(this.palette.dangerTint);
        }

        // Status + Enable + Run Now card
        Column({ space: 12 }) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(routineRowStatusLabel(rt, this.lang))
                .fontSize(14.5)
                .fontWeight(FontWeight.SemiBold)
                .fontColor(routineRowStatus(rt).kind === 'waiting' ? this.palette.fox : this.palette.ink);
              Text(formatRoutineSchedule(rt.trigger.schedule, this.lang))
                .fontSize(12.5)
                .fontColor(this.palette.ink3);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);

            Toggle({ type: ToggleType.Switch, isOn: rt.enabled })
              .selectedColor(this.palette.switchOn)
              .enabled(this.hostOnline())
              .onChange((isOn: boolean): void => {
                if (isOn !== rt.enabled) {
                  void this.patchRoutine({ enabled: isOn });
                }
              });
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Row({ space: 8 }) {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                if (this.runningNow) {
                  TurnDots({ phase: 'chase', color: this.palette.primaryInk, dotGridSize: 12 });
                } else {
                  KettuIcon({ icon: 'play', iconSize: 14, tint: this.palette.primaryInk });
                }
                Text(this.runningNow ? routineCopy(this.lang).starting : routineCopy(this.lang).runNow)
                  .fontSize(13.5)
                  .fontWeight(FontWeight.SemiBold)
                  .fontColor(this.palette.primaryInk);
              }
            }
            .height(38)
            .layoutWeight(1)
            .borderRadius(11)
            .backgroundColor(this.hostOnline() ? this.palette.control : this.palette.disabled)
            .enabled(this.hostOnline() && !this.runningNow)
            .onClick((): void => { void this.handleRunNow(); });

            if (rt.activeRun !== undefined && isRoutineRunActive(rt.activeRun.status)) {
              if (rt.activeRun.sessionId !== undefined && rt.activeRun.sessionId.length > 0) {
                Button({ type: ButtonType.Normal }) {
                  Text(routineCopy(this.lang).openRun)
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.fox);
                }
                .height(38)
                .padding({ left: 14, right: 14 })
                .borderRadius(11)
                .backgroundColor(this.palette.attTint)
                .onClick((): void => {
                  const sid = rt.activeRun!.sessionId!;
                  this.onOpenSession(sid.includes('/') ? sid : `${this.hostId}/${sid}`);
                });
              }

              Button({ type: ButtonType.Normal }) {
                KettuIcon({ icon: 'stop', iconSize: 14, tint: this.palette.danger });
              }
              .width(38)
              .height(38)
              .borderRadius(11)
              .backgroundColor(this.palette.dangerTint)
              .enabled(this.hostOnline() && this.cancellingRunId.length === 0)
              .onClick((): void => {
                if (rt.activeRun !== undefined) {
                  void this.handleCancelRun(rt.activeRun.id);
                }
              });
            }
          }
          .width('100%');
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.palette.card)
        .border({ width: 0.75, color: this.palette.lineSubtle });

        // Name & Prompt (editable with explicit save button when dirty)
        Column({ space: 8 }) {
          Row() {
            Text(routineCopy(this.lang).sectionBasics)
              .fontSize(12.5)
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.palette.ink3);
            Column().layoutWeight(1);
            if (this.nameDirty || this.promptDirty) {
              Text(routineCopy(this.lang).save)
                .fontSize(13)
                .fontWeight(FontWeight.SemiBold)
                .fontColor(this.palette.control)
                .onClick((): void => { void this.saveNameAndPrompt(); });
            }
          }
          .width('100%')
          .padding({ left: 4, right: 4 });

          Column({ space: 0 }) {
            TextInput({ text: this.editingName, placeholder: routineCopy(this.lang).fieldNamePlaceholder })
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(Color.Transparent)
              .enabled(this.hostOnline())
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .onChange((val: string): void => {
                this.editingName = val;
                this.nameDirty = val.trim() !== rt.name;
              });

            Divider().color(this.palette.lineSubtle).margin({ left: 14 });

            TextArea({ text: this.editingPrompt, placeholder: routineCopy(this.lang).fieldPromptPlaceholder })
              .fontSize(14)
              .lineHeight(20)
              .fontColor(this.palette.prose)
              .placeholderColor(this.palette.faint)
              .backgroundColor(Color.Transparent)
              .enabled(this.hostOnline())
              .constraintSize({ minHeight: 88 })
              .padding({ left: 14, right: 14, top: 10, bottom: 12 })
              .onChange((val: string): void => {
                this.editingPrompt = val;
                this.promptDirty = val.trim() !== rt.prompt;
              });
          }
          .width('100%')
          .borderRadius(14)
          .backgroundColor(this.palette.card)
          .border({ width: 0.75, color: this.palette.lineSubtle });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        // Schedule row (tap opens ScheduleModal)
        Column({ space: 8 }) {
          Text(routineCopy(this.lang).sectionSchedule)
            .fontSize(12.5)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink3)
            .padding({ left: 4 });

          Row({ space: 10 }) {
            KettuIcon({ icon: 'calendar', iconSize: 16, tint: this.palette.control });
            Text(formatRoutineSchedule(rt.trigger.schedule, this.lang))
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 13, bottom: 13 })
          .borderRadius(14)
          .backgroundColor(this.palette.card)
          .border({ width: 0.75, color: this.palette.lineSubtle })
          .onClick((): void => {
            if (!this.hostOnline()) return;
            this.draftSchedule = rt.trigger.schedule;
            this.showScheduleModal = true;
          });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        // Where it runs
        Column({ space: 8 }) {
          Text(routineCopy(this.lang).sectionWhere)
            .fontSize(12.5)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink3)
            .padding({ left: 4 });

          RoutineWhereRows({
            store: this.store,
            hostId: rt.hostId,
            allowHostChange: false,
            projectPath: rt.projectPath ?? null,
            agentId: rt.agentId,
            options: rt.options,
            disabled: !this.hostOnline(),
            palette: this.palette,
            lang: this.lang,
            onChange: (sel: RoutineWhereSelection): void => {
              void this.patchRoutine({
                projectPathSet: true,
                projectPath: sel.projectPath,
                agentId: sel.agentId,
                options: sel.options,
              });
            },
          });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        // Permissions
        Column({ space: 8 }) {
          Text(routineCopy(this.lang).sectionPermissions)
            .fontSize(12.5)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink3)
            .padding({ left: 4 });

          RoutineScopeRows({
            scope: rt.scope,
            disabled: !this.hostOnline(),
            palette: this.palette,
            lang: this.lang,
            onChange: (nextScope: PermissionScope): void => {
              void this.patchRoutine({ scope: nextScope });
            },
          });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        // Time limit
        Column({ space: 8 }) {
          Text(routineCopy(this.lang).sectionLimits)
            .fontSize(12.5)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink3)
            .padding({ left: 4 });

          RoutineTimeLimitRow({
            minutes: rt.timeLimitMinutes,
            disabled: !this.hostOnline(),
            palette: this.palette,
            lang: this.lang,
            onChange: (mins: number): void => {
              void this.patchRoutine({ timeLimitMinutes: mins });
            },
          });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        // Recent runs history
        Column({ space: 8 }) {
          Row() {
            Text(routineCopy(this.lang).sectionRuns)
              .fontSize(12.5)
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.palette.ink3);
            Column().layoutWeight(1);
            if (this.loadingRuns) {
              TurnDots({ phase: 'chase', color: this.palette.ink3, dotGridSize: 12 });
            }
          }
          .width('100%')
          .padding({ left: 4, right: 4 });

          if (this.runs.length === 0 && !this.loadingRuns) {
            Text(routineCopy(this.lang).runsEmpty)
              .fontSize(13)
              .fontColor(this.palette.ink3)
              .padding(14)
              .width('100%')
              .borderRadius(14)
              .backgroundColor(this.palette.card)
              .border({ width: 0.75, color: this.palette.lineSubtle });
          } else {
            Column({ space: 0 }) {
              ForEach(
                this.runs,
                (run: RoutineRun, idx: number) => {
                  Column() {
                    if (idx > 0) {
                      Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                    }
                    Row({ space: 10 }) {
                      Column({ space: 2 }) {
                        Row({ space: 6 }) {
                          Text(routineRunStatusLabel(run.status, this.lang))
                            .fontSize(13.5)
                            .fontWeight(FontWeight.SemiBold)
                            .fontColor(this.runStatusColor(run.status));
                          Text(run.trigger === 'manual'
                            ? routineCopy(this.lang).runTriggerManual
                            : routineCopy(this.lang).runTriggerSchedule)
                            .fontSize(11.5)
                            .fontColor(this.palette.ink3)
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(6)
                            .backgroundColor(this.palette.subtle);
                        }
                        .alignItems(VerticalAlign.Center);

                        Text(this.runMetaLine(run))
                          .fontSize(12)
                          .fontColor(this.palette.ink3)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis });

                        if (run.error !== undefined && run.error.message.length > 0) {
                          Text(run.error.message)
                            .fontSize(12)
                            .fontColor(this.palette.danger)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis });
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1);

                      if (isRoutineRunActive(run.status) && this.hostOnline()) {
                        Text(routineCopy(this.lang).stopRun)
                          .fontSize(12)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.danger)
                          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
                          .borderRadius(8)
                          .backgroundColor(this.palette.dangerTint)
                          .onClick((): void => { void this.handleCancelRun(run.id); });
                      }

                      if (run.sessionId !== undefined && run.sessionId.length > 0) {
                        KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
                      }
                    }
                    .width('100%')
                    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
                    .alignItems(VerticalAlign.Center)
                    .onClick((): void => {
                      if (run.sessionId !== undefined && run.sessionId.length > 0) {
                        const fullId = run.sessionId.includes('/') ? run.sessionId : `${this.hostId}/${run.sessionId}`;
                        this.onOpenSession(fullId);
                      }
                    });
                  }
                  .width('100%');
                },
                (run: RoutineRun): string => `${run.id}:${run.status}:${run.endedAt ?? 0}`,
              );

              if (this.olderCursor !== undefined) {
                Divider().color(this.palette.lineSubtle);
                Text(routineCopy(this.lang).runsLoadOlder)
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding({ top: 12, bottom: 12 })
                  .onClick((): void => { void this.loadRuns(false); });
              }
            }
            .width('100%')
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.75, color: this.palette.lineSubtle })
            .clip(true);
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: this.bottomInset + 32 })
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  private runMetaLine(run: RoutineRun): string {
    const parts: string[] = [];
    const when = run.startedAt ?? run.scheduledFor;
    if (when !== undefined && when > 0) {
      parts.push(formatRoutineDateTime(when, this.lang));
    }
    const dur = routineRunDurationText(run, this.lang);
    if (dur.length > 0) parts.push(dur);
    if (run.changedFiles.length > 0) {
      parts.push(this.lang === 'zh-CN' ? `${run.changedFiles.length} 个文件` : `${run.changedFiles.length} files`);
    }
    return parts.join(' · ');
  }

  @Builder
  private ScheduleModal() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick((): void => { this.showScheduleModal = false; });

      Column({ space: 14 }) {
        Row() {
          Text(routineCopy(this.lang).cancel)
            .fontSize(14.5)
            .fontColor(this.palette.ink2)
            .onClick((): void => { this.showScheduleModal = false; });
          Column().layoutWeight(1);
          Text(routineCopy(this.lang).schedEditTitle)
            .fontSize(16)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink);
          Column().layoutWeight(1);
          Text(routineCopy(this.lang).save)
            .fontSize(14.5)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(scheduleProblem(this.draftSchedule, Date.now()) === undefined ? this.palette.control : this.palette.disabled)
            .onClick((): void => {
              if (scheduleProblem(this.draftSchedule, Date.now()) !== undefined) return;
              this.showScheduleModal = false;
              void this.patchRoutine({ schedule: this.draftSchedule });
            });
        }
        .width('100%');

        Scroll() {
          ScheduleEditor({
            schedule: this.draftSchedule,
            palette: this.palette,
            lang: this.lang,
            onChange: (next: RoutineSchedule): void => {
              this.draftSchedule = next;
            },
          });
        }
        .constraintSize({ maxHeight: 460 })
        .scrollBar(BarState.Off);
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: this.bottomInset + 16 })
      .borderRadius({ topLeft: 22, topRight: 22 })
      .backgroundColor(this.palette.desk);
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private DeleteConfirmModal() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick((): void => { this.confirmDelete = false; });

      Column({ space: 12 }) {
        Text(routineCopy(this.lang).deleteConfirmTitle)
          .fontSize(16)
          .fontWeight(FontWeight.SemiBold)
          .fontColor(this.palette.ink);
        Text(routineCopy(this.lang).deleteConfirmBody)
          .fontSize(13.5)
          .lineHeight(19)
          .fontColor(this.palette.ink2);
        Row({ space: 10 }) {
          Button({ type: ButtonType.Normal }) {
            Text(routineCopy(this.lang).cancel)
              .fontSize(14)
              .fontColor(this.palette.ink);
          }
          .height(38)
          .layoutWeight(1)
          .borderRadius(10)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => { this.confirmDelete = false; });

          Button({ type: ButtonType.Normal }) {
            Text(this.deleting ? routineCopy(this.lang).deleting : routineCopy(this.lang).delete)
              .fontSize(14)
              .fontWeight(FontWeight.SemiBold)
              .fontColor('#FFFFFF');
          }
          .height(38)
          .layoutWeight(1)
          .borderRadius(10)
          .backgroundColor(this.palette.danger)
          .enabled(!this.deleting)
          .onClick((): void => { void this.handleDelete(); });
        }
        .width('100%')
        .margin({ top: 4 });
      }
      .width('86%')
      .padding(18)
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .height('100%');
  }
}
