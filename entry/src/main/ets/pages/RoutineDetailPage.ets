// Routine detail & in-place auto-saving editor page + Schedule sub-page + Run history.
// 1:1 ArkUI port of Kettu for iOS Routines/RoutinePage.swift.

import {
  isRunStatusActive,
  nextScheduledRuns,
  routineActivity,
  routineRunTime,
  scheduleProblem,
  schedulesEqual,
} from '@kettu/kit';
import type {
  PermissionScope,
  Routine,
  RoutineChanges,
  RoutineOption,
  RoutineRun,
  RoutineRunRef,
  Schedule,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import {
  routineAway,
  routineClock,
  routineDay,
  routineDayDelta,
  routineResume,
  routineRowWhen,
  routineRunWhen,
  routineScheduleWords,
  routineSpent,
  routineWaited,
} from '../state/RoutineFormat';
import type { ThemePalette } from '../theme/Palette';
import { rFmt, routineStrings } from '../theme/RoutineStrings';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { AgentBubble } from '../components/AgentMark';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import {
  routineDefaultOptions,
  RoutineScopeRows,
  RoutineWhereRows,
} from '../components/RoutineFormParts';
import {
  buildWaitingRoutineNeeds,
  RoutineNeedsCard,
  WaitingRoutineNeed,
} from '../components/RoutineRowViews';
import {
  RoutineNextRunsRow,
  RoutineScheduleEditor,
  RoutineScheduleNote,
} from '../components/RoutineScheduleEditor';

@Component
export struct RoutineDetailPage {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop routineId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;

  @State promptDraft: string = '';
  @State promptFocused: boolean = false;
  @State runs: RoutineRun[] = [];
  @State loadingRuns: boolean = false;
  @State editingSchedule: boolean = false;
  @State scheduleDraft: Schedule | undefined = undefined;
  @State renaming: boolean = false;
  @State renameDraft: string = '';
  @State nowTick: number = Date.now();

  onBack: () => void = () => {};
  onOpenRun: (ref: RoutineRunRef) => void = () => {};

  private tickerId: number = -1;
  private lastRunRevision: number = -1;

  aboutToAppear(): void {
    this.lastRunRevision = this.store.routineRunsRevision;
    void this.openRoutine();
    this.tickerId = setInterval((): void => {
      this.nowTick = Date.now();
      if (this.store.routineRunsRevision !== this.lastRunRevision) {
        this.lastRunRevision = this.store.routineRunsRevision;
        if (this.store.lastRoutineRunRoutineId === `${this.hostId}/${this.routineId}`) {
          void this.loadRuns();
        }
      }
    }, 1000);
  }

  aboutToDisappear(): void {
    if (this.tickerId >= 0) {
      clearInterval(this.tickerId);
      this.tickerId = -1;
    }
    this.savePromptIfChanged();
  }

  private routine(): Routine | undefined {
    const _rev = this.store.routinesRevision;
    void _rev;
    return this.store.routineById(this.hostId, this.routineId);
  }

  private readOnly(): boolean {
    return !this.store.isHostConnected(this.hostId);
  }

  private hostName(): string {
    return this.store.hostById(this.hostId)?.name ?? this.hostId;
  }

  private async openRoutine(): Promise<void> {
    if (this.routine() === undefined) {
      await this.store.refreshRoutines(this.hostId);
    }
    const r = this.routine();
    if (r !== undefined) {
      this.promptDraft = r.prompt;
      this.scheduleDraft = r.trigger.schedule;
      if ((r.unseen.ended > 0 || r.unseen.failed > 0) && !this.readOnly()) {
        void this.store.markRoutineSeen(this.hostId, r.id);
      }
      if (r.activeRun?.status === 'waiting') {
        this.store.refreshPendingRoutineAsks([r]);
      }
    }
    await this.loadRuns();
  }

  private async loadRuns(): Promise<void> {
    this.loadingRuns = true;
    try {
      const page = await this.store.listRoutineRuns(this.hostId, this.routineId);
      this.runs = page.runs;
    } finally {
      this.loadingRuns = false;
    }
  }

  private save(changes: RoutineChanges): void {
    void this.store.updateRoutine(this.hostId, this.routineId, changes).catch((): void => {});
  }

  private savePromptIfChanged(): void {
    const r = this.routine();
    if (r === undefined || this.readOnly()) return;
    if (this.promptDraft === r.prompt) return;
    if (this.promptDraft.trim().length === 0) {
      this.promptDraft = r.prompt;
    } else {
      this.save({ prompt: this.promptDraft });
    }
  }

  private triggerRunNow(): void {
    const r = this.routine();
    if (r === undefined || this.readOnly()) return;
    void this.store.runRoutineNow(this.hostId, r).then((): void => {
      setTimeout((): void => {
        void this.loadRuns();
      }, 400);
    }).catch((): void => {});
  }

  private confirmDelete(r: Routine): void {
    const s = routineStrings(this.strings.language);
    this.getUIContext().showAlertDialog({
      title: rFmt(s.deleteConfirmTitle, { name: r.name }),
      message: r.sessions === 0 ? s.deleteNoSessions : rFmt(s.deleteWithSessions, { count: r.sessions }),
      autoCancel: true,
      primaryButton: { value: s.cancelAction, action: (): void => {} },
      secondaryButton: {
        value: s.deleteAction,
        fontColor: this.palette.dangerStrong,
        action: (): void => {
          void this.store.deleteRoutine(this.hostId, r.id).then((): void => {
            this.onBack();
          }).catch((): void => {});
        },
      },
    });
  }

  private stateWord(r: Routine): string {
    const s = routineStrings(this.strings.language);
    if (r.state === 'off') return s.off;
    if (r.state === 'done') return s.done;
    if (r.state === 'paused') return s.paused;
    return s.on;
  }

  private stateColor(r: Routine): string {
    if (r.state === 'paused') return this.palette.warning;
    if (r.state === 'off' || r.state === 'done') return this.palette.ink3;
    return this.palette.success;
  }

  private stateLine(r: Routine): string {
    const s = routineStrings(this.strings.language);
    const act = routineActivity(r);
    if (act.kind === 'waiting') return s.headWaiting;
    if (act.kind === 'running' || act.kind === 'starting' || act.kind === 'queued') return s.headRunning;
    if (act.kind === 'paused') {
      if (act.pause?.resetsAt !== undefined) {
        return rFmt(s.headPausedUntil, { when: routineResume(act.pause.resetsAt, this.strings.language, this.nowTick) });
      }
      return s.headPaused;
    }
    if (act.kind === 'done') return s.headDone;
    if (act.kind === 'off') return s.headOff;
    if (act.kind === 'next' && act.at !== undefined) {
      const delta = routineDayDelta(act.at, this.nowTick);
      const time = routineClock(act.at);
      let when: string;
      if (delta === 0) when = this.strings.language === 'zh-CN' ? `今天 ${time}` : `today, ${time}`;
      else if (delta === 1) when = this.strings.language === 'zh-CN' ? `明天 ${time}` : `tomorrow, ${time}`;
      else when = routineRowWhen(act.at, this.strings.language, this.nowTick);
      return rFmt(s.headNextRun, { when, away: routineAway(act.at, this.strings.language, this.nowTick) });
    }
    return s.headNoRunComing;
  }

  private runNowBlockedReason(r: Routine): string {
    const s = routineStrings(this.strings.language);
    if (this.readOnly()) return rFmt(s.hostOffline, { host: this.hostName() });
    const st = r.activeRun?.status;
    if (st === 'waiting') return s.alreadyRunningWaiting;
    if (st === 'running' || st === 'starting' || st === 'queued') return s.alreadyRunning;
    return '';
  }

  private waitingNeeds(r: Routine): WaitingRoutineNeed[] {
    return buildWaitingRoutineNeeds(this.store, [r]);
  }

  private nextThreeRuns(r: Routine): number[] {
    if (!r.enabled) return [];
    return nextScheduledRuns(r.trigger.schedule, this.nowTick, 3).map((item) => item.at);
  }

  private openRunSession(r: Routine, run: RoutineRun): void {
    if (run.sessionId === undefined || run.sessionId.length === 0) return;
    this.onOpenRun({
      hostId: this.hostId,
      sessionId: run.sessionId,
      routineId: r.id,
      routineName: r.name,
      runTime: routineRunTime(run),
      level: r.scope.level,
    });
  }

  build() {
    if (this.editingSchedule && this.routine() !== undefined) {
      this.ScheduleSubPage(this.routine()!);
    } else {
      this.MainDetailPage();
    }
  }

  @Builder
  private MainDetailPage() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 0 }) {
        PageTitleBar({
          title: routineStrings(this.strings.language).routine,
          backLabel: this.strings.back,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.store.textSizeIndex,
          menu: this.routine() !== undefined && !this.readOnly() ? {
            value: [{
              content: {
                icon: $r('sys.symbol.pencil_line'),
                label: routineStrings(this.strings.language).renameEllipsis,
                action: (): void => {
                  this.renameDraft = this.routine()?.name ?? '';
                  this.renaming = true;
                },
              },
            }, {
              content: {
                icon: $r('sys.symbol.doc_text'),
                label: routineStrings(this.strings.language).duplicate,
                action: (): void => {
                  const r = this.routine();
                  if (r !== undefined) {
                    const copyName = rFmt(routineStrings(this.strings.language).copySuffix, { name: r.name });
                    void this.store.duplicateRoutine(this.hostId, r, copyName).catch((): void => {});
                  }
                },
              },
            }, {
              content: {
                icon: $r('sys.symbol.trash'),
                label: routineStrings(this.strings.language).deleteEllipsis,
                action: (): void => {
                  const r = this.routine();
                  if (r !== undefined) this.confirmDelete(r);
                },
              },
            }],
          } : undefined,
          onBack: (): void => {
            this.savePromptIfChanged();
            this.onBack();
          },
        });

        Scroll() {
          Column({ space: 0 }) {
            if (this.routine() === undefined) {
              Row() {
                LoadingProgress().width(24).height(24).color(this.palette.ink3);
              }
              .width('100%')
              .padding(32)
              .justifyContent(FlexAlign.Center);
            } else {
              this.DetailSections(this.routine()!);
            }
            Column().height(36);
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.app);

      // Rename modal overlay
      if (this.renaming) {
        this.RenameModal();
      }
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private DetailSections(r: Routine) {
    Column({ space: 0 }) {
      // Waiting card
      if (this.waitingNeeds(r).length > 0) {
        Column() {
          RoutineNeedsCard({
            store: this.store,
            items: this.waitingNeeds(r),
            palette: this.palette,
            lang: this.strings.language,
            onOpenRun: (ref: RoutineRunRef): void => this.onOpenRun(ref),
          });
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 2 });
      }

      // Head card
      Column({ space: 0 }) {
        Row({ space: 12 }) {
          AgentBubble({
            agentId: r.agentId,
            agentName: this.store.agentNameFor(this.hostId, r.agentId),
            isDark: this.isDark,
            bubbleColor: this.palette.subtle,
            ink: this.palette.ink,
            bubbleSize: 40,
          });
          Column({ space: 2 }) {
            Text(r.name)
              .fontSize(scaledFont(17, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Row({ space: 5 }) {
              Text(this.stateWord(r))
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.stateColor(r));
              Text('·')
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Text(this.stateLine(r))
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
            }
            .width('100%');
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);

          Toggle({ type: ToggleType.Switch, isOn: r.enabled })
            .selectedColor(this.palette.switchOn)
            .enabled(!this.readOnly())
            .onChange((val: boolean): void => {
              if (!this.readOnly() && val !== r.enabled) {
                this.save({ enabled: val });
              }
            });
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        // Full-width Run now button
        Row({ space: 7 }) {
          KettuIcon({
            icon: 'play',
            iconSize: 16,
            tint: this.runNowBlockedReason(r).length === 0 ? this.palette.primaryInk : this.palette.disabled,
          });
          Text(routineStrings(this.strings.language).runNow)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.runNowBlockedReason(r).length === 0 ? this.palette.primaryInk : this.palette.disabled);
        }
        .width('100%')
        .height(42)
        .margin({ top: 14 })
        .borderRadius(12)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.runNowBlockedReason(r).length === 0 ? this.palette.primaryBg : this.palette.subtle)
        .enabled(this.runNowBlockedReason(r).length === 0)
        .onClick((): void => this.triggerRunNow());

        if (this.runNowBlockedReason(r).length > 0) {
          Text(this.runNowBlockedReason(r))
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .lineHeight(scaledFont(18, this.store.textSizeIndex))
            .margin({ top: 8 })
            .width('100%');
        }
      }
      .width('calc(100% - 32vp)')
      .margin({ left: 16, right: 16, top: 10 })
      .padding(14)
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });

      // Prompt section
      this.SectionHeader(routineStrings(this.strings.language).promptHeader);
      Column() {
        TextArea({
          text: this.promptFocused ? this.promptDraft : r.prompt,
          placeholder: routineStrings(this.strings.language).promptPlaceholder,
        })
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(Color.Transparent)
          .constraintSize({ minHeight: 72 })
          .padding(14)
          .enabled(!this.readOnly())
          .onFocus((): void => {
            this.promptDraft = r.prompt;
            this.promptFocused = true;
          })
          .onBlur((): void => {
            this.promptFocused = false;
            this.savePromptIfChanged();
          })
          .onChange((val: string): void => {
            this.promptDraft = val;
          });
      }
      .width('calc(100% - 32vp)')
      .margin({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });

      this.SectionFooter(routineStrings(this.strings.language).promptFooter);

      // Where section
      this.SectionHeader(routineStrings(this.strings.language).whereHeader);
      Column() {
        RoutineWhereRows({
          store: this.store,
          hostId: this.hostId,
          allowHostPick: false,
          projectPath: r.projectPath ?? '',
          agentId: r.agentId,
          options: r.options,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          disabledState: this.readOnly(),
          onPickProject: (path: string | undefined): void => {
            this.save({ projectPath: path ?? null });
          },
          onPickAgent: (agentId: string): void => {
            this.save({
              agentId,
              options: routineDefaultOptions(this.store, this.hostId, agentId),
            });
          },
          onPickOption: (id: string, value: string): void => {
            const next = r.options.filter((o: RoutineOption): boolean => o.id !== id);
            next.push({ id, value });
            this.save({ options: next });
          },
        });
      }
      .width('calc(100% - 32vp)')
      .margin({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });

      this.SectionFooter(routineStrings(this.strings.language).whereFooter);

      // Schedule section
      this.SectionHeader(routineStrings(this.strings.language).scheduleHeader);
      Column({ space: 0 }) {
        Row({ space: 12 }) {
          KettuIcon({ icon: 'calendar', iconSize: 19, tint: this.palette.iconInk });
          Text(routineScheduleWords(r.trigger.schedule, this.strings.language, false))
            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .padding({ left: 14, right: 14 })
        .enabled(!this.readOnly())
        .onClick((): void => {
          this.scheduleDraft = r.trigger.schedule;
          this.editingSchedule = true;
        });

        if (this.nextThreeRuns(r).length > 0) {
          Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });
          Column() {
            RoutineNextRunsRow({
              title: routineStrings(this.strings.language).nextThreeRuns,
              icon: 'clock',
              runs: this.nextThreeRuns(r),
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              nowTick: this.nowTick,
            });
          }
          .padding({ left: 12, right: 12 });
        }
      }
      .width('calc(100% - 32vp)')
      .margin({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });

      Column() {
        RoutineScheduleNote({
          schedule: r.trigger.schedule,
          hostName: this.hostName(),
          more: routineStrings(this.strings.language).missedSleepNote,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          nowTick: this.nowTick,
        });
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8 });

      // Permissions section
      this.SectionHeader(routineStrings(this.strings.language).permissionsHeader);
      Column() {
        RoutineScopeRows({
          scope: r.scope,
          projectName: r.projectPath !== undefined ? this.store.projectNameFor(this.hostId, r.projectPath) : '',
          timeLimitMinutes: r.timeLimitMinutes,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          disabledState: this.readOnly(),
          onChangeScope: (next: PermissionScope): void => {
            this.save({ scope: next });
          },
          onChangeTimeLimit: (minutes: number): void => {
            this.save({ timeLimitMinutes: minutes });
          },
        });
      }
      .width('calc(100% - 32vp)')
      .margin({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });

      this.SectionFooter(routineStrings(this.strings.language).permissionsFooter);

      // Runs history section
      this.SectionHeader(routineStrings(this.strings.language).runsHeader);
      Column({ space: 0 }) {
        if (r.enabled && r.nextRunAt !== undefined) {
          Row({ space: 12 }) {
            KettuIcon({ icon: 'clock', iconSize: 19, tint: this.palette.iconInk }).margin({ top: 2 });
            Column({ space: 2 }) {
              Text(routineRunWhen(r.nextRunAt, this.strings.language, this.nowTick))
                .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .maxLines(1);
              Text(routineStrings(this.strings.language).nextScheduled)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);
            KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .enabled(!this.readOnly())
          .onClick((): void => {
            this.scheduleDraft = r.trigger.schedule;
            this.editingSchedule = true;
          });
        }

        if (this.runs.length === 0) {
          if (r.enabled && r.nextRunAt !== undefined) {
            Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });
          }
          Text(routineStrings(this.strings.language).noRunsYet)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .padding({ left: 14, right: 14, top: 14, bottom: 14 })
            .width('100%');
        } else {
          ForEach(this.runs, (run: RoutineRun, idx: number) => {
            if (idx > 0 || (r.enabled && r.nextRunAt !== undefined)) {
              Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });
            }
            this.RunHistoryRow(r, run);
          }, (run: RoutineRun): string => `${run.id}/${run.status}/${run.endedAt ?? 0}`);
        }
      }
      .width('calc(100% - 32vp)')
      .margin({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private RunHistoryRow(r: Routine, run: RoutineRun) {
    Row({ space: 12 }) {
      if (run.status === 'queued' || run.status === 'starting' || run.status === 'running') {
        Stack({ alignContent: Alignment.Center }) {
          Column().width(9).height(9).borderRadius(4.5).backgroundColor(this.palette.fox);
        }
        .width(20)
        .height(20)
        .margin({ top: 2 });
      } else {
        KettuIcon({
          icon: this.runIcon(run),
          iconSize: 19,
          tint: this.runColor(run),
        }).margin({ top: 2 });
      }

      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(this.runTitle(r, run))
            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          if (this.runTag(run).length > 0) {
            Text(this.runTag(run))
              .fontSize(scaledFont(11, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink2)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.palette.subtle);
          }
        }
        Text(this.runNote(r, run))
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.runNoteColor(run))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      if (isRunStatusActive(run.status) && !this.readOnly()) {
        Text(routineStrings(this.strings.language).stopAction)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.dangerStrong)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(8)
          .backgroundColor(this.palette.dangerTint)
          .border({ width: 0.5, color: this.palette.dangerBorder })
          .onClick((): void => {
            void this.store.cancelRoutineRun(this.hostId, run.id).catch((): void => {});
          });
      } else if (this.runDuration(run).length > 0) {
        Text(this.runDuration(run))
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .margin({ top: 2 });
      }

      if (run.sessionId !== undefined && run.sessionId.length > 0) {
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint }).margin({ top: 3 });
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .onClick((): void => {
      if (run.sessionId !== undefined && run.sessionId.length > 0) {
        this.openRunSession(r, run);
      }
    });
  }

  private runIcon(run: RoutineRun): string {
    if (run.status === 'waiting') return 'chat-question';
    if (run.status === 'failed' || run.status === 'timed_out') return 'alert-circle';
    if (run.status === 'skipped' || run.status === 'cancelled' || run.status === 'interrupted') return 'minus-circle';
    return 'check-circle';
  }

  private runColor(run: RoutineRun): string {
    if (run.status === 'waiting') return this.palette.attDot;
    if (run.status === 'failed' || run.status === 'timed_out') return this.palette.dangerStrong;
    if (run.status === 'succeeded') return this.palette.ok;
    return this.palette.iconInk;
  }

  private runTitle(r: Routine, run: RoutineRun): string {
    const at = run.trigger === 'catch-up' ? (run.startedAt ?? routineRunTime(run)) : routineRunTime(run);
    if (at === undefined) return '';
    if (run.status === 'skipped' && run.count > 1) {
      const next = nextScheduledRuns(r.trigger.schedule, at - 1, run.count);
      const last = next.length > 0 ? next[next.length - 1].at : undefined;
      if (last !== undefined) {
        return `${routineDay(at, this.strings.language, this.nowTick)} – ${routineDay(last, this.strings.language, this.nowTick)}`;
      }
    }
    return routineRunWhen(at, this.strings.language, this.nowTick);
  }

  private runTag(run: RoutineRun): string {
    const s = routineStrings(this.strings.language);
    if (run.trigger === 'catch-up') return s.catchUp;
    if (run.trigger === 'manual') return s.runNow;
    return '';
  }

  private runDuration(run: RoutineRun): string {
    if (run.startedAt === undefined) return '';
    if (run.endedAt !== undefined) return routineSpent(run.workingMs, this.strings.language);
    if (run.status === 'waiting') {
      return routineWaited(run.startedAt + run.workingMs, this.strings.language, this.nowTick);
    }
    return routineSpent(this.nowTick - run.startedAt, this.strings.language);
  }

  private runNoteColor(run: RoutineRun): string {
    if (run.status === 'waiting') return this.palette.att;
    if (run.status === 'failed' || run.status === 'timed_out') return this.palette.danger;
    return this.palette.ink3;
  }

  private runNote(r: Routine, run: RoutineRun): string {
    const s = routineStrings(this.strings.language);
    if (run.status === 'waiting') {
      if (run.sessionId !== undefined) {
        const ask = this.store.botPendingAsks[`${this.hostId}/${run.sessionId}`];
        if (ask !== undefined && ask.headline.length > 0) {
          return `${s.waitingForYou} · ${ask.headline}`;
        }
      }
      return s.waitingForYou;
    }
    if (run.status === 'failed' || run.status === 'timed_out') {
      const why = run.error?.message ?? (run.status === 'timed_out' ? s.reachedTimeLimit : '');
      return why.length > 0 ? rFmt(s.failedWhy, { why }) : s.failed;
    }
    if (run.status === 'queued') return s.queued;
    if (run.status === 'starting') return s.starting;
    if (run.status === 'running') {
      if (run.startedAt !== undefined) {
        return rFmt(s.runningFor, { elapsed: routineSpent(this.nowTick - run.startedAt, this.strings.language) });
      }
      return s.running;
    }
    if (run.status === 'skipped') {
      const agent = this.store.harnessNameFor(r.agentId);
      const why = run.reason === 'plan_limit' ? rFmt(s.agentNearLimit, { agent }) : s.lastRunStillWorking;
      return run.count > 1 ? rFmt(s.skippedTimes, { count: run.count, why }) : rFmt(s.skippedOnce, { why });
    }
    if (run.status === 'cancelled') return s.cancelled;
    if (run.status === 'interrupted') return s.interrupted;
    if (run.output !== undefined && run.output.trim().length > 0) {
      const nl = run.output.search(/\r?\n/);
      return nl >= 0 ? run.output.slice(0, nl) : run.output;
    }
    return s.finishedNoAnswer;
  }

  // MARK: Schedule sub-page (mirroring SchedulePage in RoutinePage.swift)

  @Builder
  private ScheduleSubPage(r: Routine) {
    Column({ space: 0 }) {
      PageTitleBar({
        title: routineStrings(this.strings.language).scheduleHeader,
        backLabel: this.strings.back,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        onBack: (): void => {
          this.editingSchedule = false;
        },
      });

      Scroll() {
        Column({ space: 0 }) {
          Column() {
            RoutineScheduleEditor({
              schedule: this.scheduleDraft ?? r.trigger.schedule,
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              disabledState: this.readOnly(),
              nowTick: this.nowTick,
              onChange: (next: Schedule): void => {
                this.scheduleDraft = next;
                this.nowTick = Date.now();
                if (!schedulesEqual(next, r.trigger.schedule) && scheduleProblem(next, Date.now()) === undefined) {
                  this.save({ schedule: next });
                }
              },
            });
          }
          .width('calc(100% - 32vp)')
          .margin({ left: 16, right: 16, top: 12 })
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line });

          Column({ space: 6 }) {
            RoutineScheduleNote({
              schedule: this.scheduleDraft ?? r.trigger.schedule,
              hostName: this.hostName(),
              more: r.enabled ? '' : routineStrings(this.strings.language).offNothingRuns,
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              nowTick: this.nowTick,
            });
            if (this.scheduleDraft !== undefined && !schedulesEqual(this.scheduleDraft, r.trigger.schedule) &&
                scheduleProblem(this.scheduleDraft, this.nowTick) !== undefined) {
              Text(rFmt(routineStrings(this.strings.language).notSavedLastValid, {
                schedule: routineScheduleWords(r.trigger.schedule, this.strings.language, false),
              }))
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .lineHeight(scaledFont(18, this.store.textSizeIndex))
                .width('100%');
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 10 });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }

  @Builder
  private RenameModal() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick((): void => { this.renaming = false; });

      Column({ space: 14 }) {
        Text(routineStrings(this.strings.language).renameTitle)
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .width('100%');
        TextInput({
          text: this.renameDraft,
          placeholder: routineStrings(this.strings.language).nameLabel,
        })
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .height(42)
          .padding({ left: 12, right: 12 })
          .onChange((val: string): void => { this.renameDraft = val; });
        Row({ space: 10 }) {
          Button(routineStrings(this.strings.language).cancelAction)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .height(40)
            .layoutWeight(1)
            .onClick((): void => { this.renaming = false; });
          Button(routineStrings(this.strings.language).renameAction)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(10)
            .height(40)
            .layoutWeight(1)
            .enabled(this.renameDraft.trim().length > 0)
            .onClick((): void => {
              const trimmed = this.renameDraft.trim();
              this.renaming = false;
              if (trimmed.length > 0) this.save({ name: trimmed });
            });
        }
        .width('100%');
      }
      .width('84%')
      .constraintSize({ maxWidth: 360 })
      .padding(18)
      .borderRadius(18)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private SectionHeader(title: string) {
    Text(title)
      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.palette.ink3)
      .padding({ left: 20, right: 20, top: 20, bottom: 8 });
  }

  @Builder
  private SectionFooter(text: string) {
    Text(text)
      .fontSize(scaledFont(13, this.store.textSizeIndex))
      .fontColor(this.palette.ink3)
      .lineHeight(scaledFont(18, this.store.textSizeIndex))
      .padding({ left: 20, right: 20, top: 8 });
  }
}
