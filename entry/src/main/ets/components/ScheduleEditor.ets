// Schedule editor for Kettu Routines, ported 1:1 from iOS ScheduleEditor.swift.
// Supports Once, Daily, Weekly (weekday chips), Every (interval + unit), and Cron
// with live validation and Next-3-runs preview.

import {
  scheduleProblem,
} from '@kettu/kit';
import type {
  RoutineSchedule,
} from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import {
  formatRoutineDateTime,
  pad2,
  routineCopy,
  routineScheduleProblemText,
  scheduleNextPreviewLabels,
  weekdaySingleLabel,
} from '../theme/RoutineStrings';
import { KettuIcon } from './KettuIcon';

type EditorMode = 'once' | 'daily' | 'weekly' | 'every' | 'cron';
type IntervalUnit = 'minutes' | 'hours' | 'days';

interface ModeTabItem {
  mode: EditorMode;
  label: string;
}

interface PresetCronItem {
  expr: string;
  label: string;
}

function editorModeFor(schedule: RoutineSchedule): EditorMode {
  if (schedule.kind === 'once') return 'once';
  if (schedule.kind === 'every') return 'every';
  if (schedule.kind === 'cron') return 'cron';
  if (schedule.kind === 'weekly') {
    const uniq = Array.from(new Set(schedule.days));
    if (uniq.length === 7) return 'daily';
    return 'weekly';
  }
  return 'daily';
}

function formatCivilOnce(ms: number): string {
  const d = new Date(ms);
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}T${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

function defaultOnceMs(): number {
  const d = new Date(Date.now() + 3600000);
  d.setSeconds(0, 0);
  const mins = d.getMinutes();
  const rounded = Math.ceil(mins / 15) * 15;
  d.setMinutes(rounded);
  return d.getTime();
}

function splitEveryMinutes(totalMinutes: number): [number, IntervalUnit] {
  const m = Math.max(5, Math.round(totalMinutes));
  if (m % 1440 === 0) return [Math.max(1, Math.round(m / 1440)), 'days'];
  if (m % 60 === 0) return [Math.max(1, Math.round(m / 60)), 'hours'];
  return [m, 'minutes'];
}

@Component
export struct ScheduleEditor {
  @Prop @Watch('syncFromProp') schedule: RoutineSchedule;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  onChange?: (next: RoutineSchedule) => void;

  @State mode: EditorMode = 'daily';
  @State onceAtMs: number = Date.now() + 3600000;
  @State clockHour: number = 9;
  @State clockMinute: number = 0;
  @State weekDays: number[] = [1, 2, 3, 4, 5];
  @State everyValue: number = 1;
  @State everyUnit: IntervalUnit = 'hours';
  @State everyFrom: number = Date.now();
  @State cronExpr: string = '0 9 * * 1-5';

  aboutToAppear(): void {
    this.syncFromProp();
  }

  syncFromProp(): void {
    const s = this.schedule;
    this.mode = editorModeFor(s);
    if (s.kind === 'once') {
      const parsed = Date.parse(s.at);
      this.onceAtMs = Number.isFinite(parsed) ? parsed : Date.now() + 3600000;
    } else if (s.kind === 'weekly') {
      const parts = s.time.split(':');
      const h = parts.length === 2 ? Number.parseInt(parts[0], 10) : 9;
      const m = parts.length === 2 ? Number.parseInt(parts[1], 10) : 0;
      this.clockHour = Number.isFinite(h) ? Math.max(0, Math.min(23, h)) : 9;
      this.clockMinute = Number.isFinite(m) ? Math.max(0, Math.min(59, m)) : 0;
      this.weekDays = s.days.length > 0 ? s.days.slice() : [1, 2, 3, 4, 5];
    } else if (s.kind === 'every') {
      const split = splitEveryMinutes(s.minutes);
      this.everyValue = split[0];
      this.everyUnit = split[1];
      this.everyFrom = s.from > 0 ? s.from : Date.now();
    } else if (s.kind === 'cron') {
      this.cronExpr = s.expression;
    }
  }

  private currentSchedule(): RoutineSchedule {
    const hhmm = `${pad2(this.clockHour)}:${pad2(this.clockMinute)}`;
    if (this.mode === 'once') {
      return { kind: 'once', at: formatCivilOnce(this.onceAtMs) };
    }
    if (this.mode === 'daily') {
      return { kind: 'weekly', days: [0, 1, 2, 3, 4, 5, 6], time: hhmm };
    }
    if (this.mode === 'weekly') {
      return { kind: 'weekly', days: this.weekDays.slice().sort((a: number, b: number): number => a - b), time: hhmm };
    }
    if (this.mode === 'every') {
      const mult = this.everyUnit === 'days' ? 1440 : (this.everyUnit === 'hours' ? 60 : 1);
      return { kind: 'every', minutes: Math.max(1, this.everyValue) * mult, from: this.everyFrom };
    }
    return { kind: 'cron', expression: this.cronExpr.trim() };
  }

  private emit(): void {
    if (this.onChange !== undefined) {
      this.onChange(this.currentSchedule());
    }
  }

  private switchMode(nextMode: EditorMode): void {
    this.mode = nextMode;
    if (nextMode === 'once' && this.onceAtMs <= Date.now()) {
      this.onceAtMs = defaultOnceMs();
    }
    if (nextMode === 'weekly' && this.weekDays.length === 7) {
      this.weekDays = [1, 2, 3, 4, 5];
    }
    if (nextMode === 'every' && this.everyFrom <= 0) {
      this.everyFrom = Date.now();
    }
    this.emit();
  }

  private toggleWeekday(day: number): void {
    if (this.weekDays.includes(day)) {
      this.weekDays = this.weekDays.filter((d: number): boolean => d !== day);
    } else {
      this.weekDays = this.weekDays.concat([day]).sort((a: number, b: number): number => a - b);
    }
    this.emit();
  }

  private openTimePicker(): void {
    const base = this.mode === 'once' ? new Date(this.onceAtMs) : new Date(2026, 0, 1, this.clockHour, this.clockMinute);
    TimePickerDialog.show({
      selected: base,
      useMilitaryTime: true,
      onAccept: (res: TimePickerResult): void => {
        const h = res.hour ?? this.clockHour;
        const m = res.minute ?? this.clockMinute;
        if (this.mode === 'once') {
          const dt = new Date(this.onceAtMs);
          dt.setHours(h, m, 0, 0);
          this.onceAtMs = dt.getTime();
        } else {
          this.clockHour = h;
          this.clockMinute = m;
        }
        this.emit();
      },
    });
  }

  private openDatePicker(): void {
    const base = new Date(this.onceAtMs);
    CalendarPickerDialog.show({
      selected: base,
      onAccept: (picked: Date): void => {
        const dt = new Date(this.onceAtMs);
        dt.setFullYear(picked.getFullYear(), picked.getMonth(), picked.getDate());
        this.onceAtMs = dt.getTime();
        this.emit();
      },
    });
  }

  private modeTabs(): ModeTabItem[] {
    const c = routineCopy(this.lang);
    return [
      { mode: 'daily', label: c.schedDaily },
      { mode: 'weekly', label: c.schedWeekly },
      { mode: 'every', label: c.schedEvery },
      { mode: 'once', label: c.schedOnce },
      { mode: 'cron', label: c.schedCron },
    ];
  }

  private cronPresets(): PresetCronItem[] {
    return [
      { expr: '0 9 * * 1-5', label: this.lang === 'zh-CN' ? '工作日 9:00' : 'Weekdays 9:00' },
      { expr: '@daily', label: '@daily' },
      { expr: '@hourly', label: '@hourly' },
      { expr: '@weekly', label: '@weekly' },
    ];
  }

  private bumpInterval(delta: number): void {
    const minVal = this.everyUnit === 'minutes' ? 5 : 1;
    const step = this.everyUnit === 'minutes' ? 5 : 1;
    const next = Math.max(minVal, Math.min(999, this.everyValue + delta * step));
    this.everyValue = next;
    this.emit();
  }

  private setUnit(unit: IntervalUnit): void {
    this.everyUnit = unit;
    if (unit === 'minutes' && this.everyValue < 5) {
      this.everyValue = 15;
    } else if (unit !== 'minutes' && this.everyValue > 24 && unit === 'hours') {
      this.everyValue = 1;
    }
    this.emit();
  }

  build() {
    Column({ space: 12 }) {
      // Segmented mode selector
      Row({ space: 4 }) {
        ForEach(
          this.modeTabs(),
          (tab: ModeTabItem) => {
            Text(tab.label)
              .fontSize(12.5)
              .fontWeight(this.mode === tab.mode ? FontWeight.SemiBold : FontWeight.Medium)
              .fontColor(this.mode === tab.mode ? this.palette.ink : this.palette.ink3)
              .textAlign(TextAlign.Center)
              .padding({ top: 7, bottom: 7, left: 4, right: 4 })
              .borderRadius(9)
              .backgroundColor(this.mode === tab.mode ? this.palette.card : Color.Transparent)
              .layoutWeight(1)
              .onClick((): void => this.switchMode(tab.mode));
          },
          (tab: ModeTabItem): string => tab.mode,
        );
      }
      .width('100%')
      .padding(3)
      .borderRadius(12)
      .backgroundColor(this.palette.subtle);

      // Mode-specific controls
      if (this.mode === 'once') {
        Column({ space: 1 }) {
          Row() {
            Text(routineCopy(this.lang).schedDate)
              .fontSize(14)
              .fontColor(this.palette.ink);
            Column().layoutWeight(1);
            Text(this.onceDateText())
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control);
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .onClick((): void => this.openDatePicker());

          Divider().color(this.palette.lineSubtle).margin({ left: 14 });

          Row() {
            Text(routineCopy(this.lang).schedTime)
              .fontSize(14)
              .fontColor(this.palette.ink);
            Column().layoutWeight(1);
            Text(this.onceTimeText())
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control);
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .onClick((): void => this.openTimePicker());
        }
        .width('100%')
        .borderRadius(12)
        .backgroundColor(this.palette.card)
        .border({ width: 0.75, color: this.palette.lineSubtle });
      } else if (this.mode === 'daily' || this.mode === 'weekly') {
        Column({ space: 10 }) {
          if (this.mode === 'weekly') {
            Column({ space: 8 }) {
              Text(routineCopy(this.lang).schedDays)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              Row({ space: 6 }) {
                ForEach(
                  [0, 1, 2, 3, 4, 5, 6],
                  (day: number) => {
                    Stack({ alignContent: Alignment.Center }) {
                      Text(weekdaySingleLabel(day, this.lang))
                        .fontSize(13)
                        .fontWeight(FontWeight.SemiBold)
                        .fontColor(this.weekDays.includes(day) ? this.palette.primaryInk : this.palette.ink2);
                    }
                    .height(36)
                    .layoutWeight(1)
                    .borderRadius(18)
                    .backgroundColor(this.weekDays.includes(day) ? this.palette.control : this.palette.subtle)
                    .onClick((): void => this.toggleWeekday(day));
                  },
                  (day: number): string => String(day),
                );
              }
              .width('100%');
            }
            .width('100%')
            .padding(14)
            .borderRadius(12)
            .backgroundColor(this.palette.card)
            .border({ width: 0.75, color: this.palette.lineSubtle })
            .alignItems(HorizontalAlign.Start);
          }

          Row() {
            Text(routineCopy(this.lang).schedTime)
              .fontSize(14)
              .fontColor(this.palette.ink);
            Column().layoutWeight(1);
            Text(`${pad2(this.clockHour)}:${pad2(this.clockMinute)}`)
              .fontSize(15)
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.palette.control);
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .borderRadius(12)
          .backgroundColor(this.palette.card)
          .border({ width: 0.75, color: this.palette.lineSubtle })
          .onClick((): void => this.openTimePicker());
        }
        .width('100%');
      } else if (this.mode === 'every') {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Text(routineCopy(this.lang).schedEveryAmount)
              .fontSize(14)
              .fontColor(this.palette.ink);
            Column().layoutWeight(1);
            Row({ space: 8 }) {
              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'minus', iconSize: 15, tint: this.palette.ink });
              }
              .width(32)
              .height(32)
              .borderRadius(16)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.bumpInterval(-1));

              Text(String(this.everyValue))
                .fontSize(16)
                .fontWeight(FontWeight.SemiBold)
                .fontColor(this.palette.ink)
                .width(40)
                .textAlign(TextAlign.Center);

              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'plus', iconSize: 15, tint: this.palette.ink });
              }
              .width(32)
              .height(32)
              .borderRadius(16)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.bumpInterval(1));
            }
            .alignItems(VerticalAlign.Center);
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 });

          Divider().color(this.palette.lineSubtle).margin({ left: 14 });

          Row({ space: 6 }) {
            ForEach(
              ['minutes', 'hours', 'days'],
              (u: string) => {
                Text(this.unitLabel(u as IntervalUnit))
                  .fontSize(13)
                  .fontWeight(this.everyUnit === u ? FontWeight.SemiBold : FontWeight.Medium)
                  .fontColor(this.everyUnit === u ? this.palette.primaryInk : this.palette.ink2)
                  .textAlign(TextAlign.Center)
                  .padding({ top: 7, bottom: 7 })
                  .borderRadius(9)
                  .backgroundColor(this.everyUnit === u ? this.palette.control : this.palette.subtle)
                  .layoutWeight(1)
                  .onClick((): void => this.setUnit(u as IntervalUnit));
              },
              (u: string): string => u,
            );
          }
          .width('100%')
          .padding({ left: 12, right: 12, bottom: 12 });
        }
        .width('100%')
        .borderRadius(12)
        .backgroundColor(this.palette.card)
        .border({ width: 0.75, color: this.palette.lineSubtle });
      } else {
        Column({ space: 8 }) {
          TextInput({ text: this.cronExpr, placeholder: routineCopy(this.lang).schedCronPlaceholder })
            .fontSize(14)
            .fontFamily('monospace')
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.card)
            .borderRadius(10)
            .border({ width: 0.75, color: this.palette.line })
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .onChange((val: string): void => {
              this.cronExpr = val;
              this.emit();
            });

          Text(routineCopy(this.lang).schedCronHelp)
            .fontSize(12)
            .fontColor(this.palette.ink3);

          Row({ space: 6 }) {
            ForEach(
              this.cronPresets(),
              (preset: PresetCronItem) => {
                Text(preset.label)
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.cronExpr.trim() === preset.expr ? this.palette.control : this.palette.ink2)
                  .padding({ left: 8, right: 8, top: 5, bottom: 5 })
                  .borderRadius(8)
                  .backgroundColor(this.cronExpr.trim() === preset.expr ? this.palette.controlTint : this.palette.subtle)
                  .onClick((): void => {
                    this.cronExpr = preset.expr;
                    this.emit();
                  });
              },
              (preset: PresetCronItem): string => preset.expr,
            );
          }
          .width('100%');
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }

      // Validation error or Next 3 runs preview
      if (this.problemText() !== null) {
        Row({ space: 6 }) {
          KettuIcon({ icon: 'alert-circle', iconSize: 14, tint: this.palette.danger });
          Text(this.problemText() ?? '')
            .fontSize(12.5)
            .fontColor(this.palette.danger)
            .layoutWeight(1);
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(10)
        .backgroundColor(this.palette.dangerTint);
      } else {
        Column({ space: 6 }) {
          Text(routineCopy(this.lang).schedNextRuns)
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3);
          ForEach(
            this.previewRuns(),
            (line: string) => {
              Row({ space: 6 }) {
                KettuIcon({ icon: 'clock', iconSize: 12, tint: this.palette.ink3 });
                Text(line)
                  .fontSize(12.5)
                  .fontColor(this.palette.ink2);
              }
              .alignItems(VerticalAlign.Center);
            },
            (line: string): string => line,
          );
        }
        .width('100%')
        .padding(12)
        .borderRadius(11)
        .backgroundColor(this.palette.subtle)
        .alignItems(HorizontalAlign.Start);
      }

      Text(routineCopy(this.lang).schedHostNote)
        .fontSize(11.5)
        .fontColor(this.palette.ink3);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  private onceDateText(): string {
    const dt = new Date(this.onceAtMs);
    return `${dt.getFullYear()}-${pad2(dt.getMonth() + 1)}-${pad2(dt.getDate())}`;
  }

  private onceTimeText(): string {
    const dt = new Date(this.onceAtMs);
    return `${pad2(dt.getHours())}:${pad2(dt.getMinutes())}`;
  }

  private unitLabel(u: IntervalUnit): string {
    const c = routineCopy(this.lang);
    if (u === 'minutes') return c.schedEveryMinutes;
    if (u === 'hours') return c.schedEveryHours;
    return c.schedEveryDays;
  }

  private problemText(): string | null {
    const cur = this.currentSchedule();
    return routineScheduleProblemText(scheduleProblem(cur, Date.now()), this.lang);
  }

  private previewRuns(): string[] {
    const cur = this.currentSchedule();
    const list = scheduleNextPreviewLabels(cur, this.lang);
    if (list.length === 0) return [formatRoutineDateTime(this.onceAtMs, this.lang)];
    return list;
  }
}
