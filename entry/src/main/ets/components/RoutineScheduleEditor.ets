// Interactive schedule editor card & next-runs preview.
// 1:1 ArkUI port of Kettu for iOS Routines/ScheduleEditor.swift.

import {
  convertScheduleKind,
  dateFromLocalClock,
  dateFromLocalOnce,
  formatLocalClock,
  formatLocalOnce,
  isDailySchedule,
  nextScheduledRuns,
  SCHEDULE_EVERY_CHOICES,
  scheduleEditorKind,
  scheduleProblem,
} from '@kettu/kit';
import type { Schedule, ScheduleEditorKind } from '@kettu/kit';
import {
  routineClock,
  routineDay,
  routineMinutesText,
  routinePreview,
  routineScheduleProblemText,
  routineWeekdayShort,
} from '../state/RoutineFormat';
import type { ThemePalette } from '../theme/Palette';
import { rFmt, routineStrings } from '../theme/RoutineStrings';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

const EDITOR_KINDS: ScheduleEditorKind[] = ['once', 'daily', 'weekly', 'every', 'cron'];
const WEEKDAY_ORDER_ZH: number[] = [1, 2, 3, 4, 5, 6, 0];
const WEEKDAY_ORDER_EN: number[] = [0, 1, 2, 3, 4, 5, 6];

@Component
export struct RoutineScheduleEditor {
  @Prop schedule: Schedule;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop disabledState: boolean = false;
  @Prop nowTick: number = 0;

  @State cronDraft: string = '';
  private lastSyncedCron: string = '';

  onChange: (next: Schedule) => void = () => {};

  aboutToAppear(): void {
    if (this.schedule.kind === 'cron') {
      this.cronDraft = this.schedule.expression;
      this.lastSyncedCron = this.schedule.expression;
    }
  }

  private kindLabel(kind: ScheduleEditorKind): string {
    const s = routineStrings(this.lang);
    if (kind === 'once') return s.kindOnce;
    if (kind === 'daily') return s.kindDaily;
    if (kind === 'weekly') return s.kindWeekly;
    if (kind === 'every') return s.kindEvery;
    return s.kindCron;
  }

  private currentKind(): ScheduleEditorKind {
    return scheduleEditorKind(this.schedule);
  }

  private selectKind(kind: ScheduleEditorKind): void {
    if (this.disabledState || kind === this.currentKind()) return;
    const next = convertScheduleKind(this.schedule, kind, new Date());
    if (next.kind === 'cron') {
      this.cronDraft = next.expression;
      this.lastSyncedCron = next.expression;
    }
    this.onChange(next);
  }

  private everyChoices(current: number): number[] {
    if (SCHEDULE_EVERY_CHOICES.includes(current)) return SCHEDULE_EVERY_CHOICES;
    return SCHEDULE_EVERY_CHOICES.concat([current]).sort((a: number, b: number): number => a - b);
  }

  private everyMenu(current: number, fromMs: number): MenuElement[] {
    return this.everyChoices(current).map((mins: number): MenuElement => ({
      value: (mins === current ? '✓ ' : '') + routineMinutesText(mins, this.lang),
      action: (): void => {
        if (!this.disabledState) {
          this.onChange({ kind: 'every', minutes: mins, from: fromMs });
        }
      },
    }));
  }

  private toggleWeekday(days: number[], day: number, time: string): void {
    if (this.disabledState) return;
    const set = new Set<number>(days);
    if (set.has(day)) set.delete(day);
    else set.add(day);
    const sorted = Array.from(set).sort((a: number, b: number): number => a - b);
    this.onChange({ kind: 'weekly', days: sorted, time });
  }

  private pickOnceDate(currentAt: string): void {
    if (this.disabledState) return;
    const current = dateFromLocalOnce(currentAt);
    this.getUIContext().showDatePickerDialog({
      start: new Date(),
      end: new Date(new Date().getFullYear() + 5, 11, 31),
      selected: current,
      onDateAccept: (picked: Date): void => {
        const merged = new Date(
          picked.getFullYear(),
          picked.getMonth(),
          picked.getDate(),
          current.getHours(),
          current.getMinutes(),
          0,
          0,
        );
        this.onChange({ kind: 'once', at: formatLocalOnce(merged) });
      },
    });
  }

  private pickOnceTime(currentAt: string): void {
    if (this.disabledState) return;
    const current = dateFromLocalOnce(currentAt);
    this.getUIContext().showTimePickerDialog({
      selected: current,
      useMilitaryTime: true,
      onAccept: (res: TimePickerResult): void => {
        const merged = new Date(
          current.getFullYear(),
          current.getMonth(),
          current.getDate(),
          res.hour,
          res.minute,
          0,
          0,
        );
        this.onChange({ kind: 'once', at: formatLocalOnce(merged) });
      },
    });
  }

  private pickWeeklyTime(days: number[], currentTime: string): void {
    if (this.disabledState) return;
    const current = dateFromLocalClock(currentTime);
    this.getUIContext().showTimePickerDialog({
      selected: current,
      useMilitaryTime: true,
      onAccept: (res: TimePickerResult): void => {
        const d = new Date();
        d.setHours(res.hour, res.minute, 0, 0);
        this.onChange({ kind: 'weekly', days: days.slice(), time: formatLocalClock(d) });
      },
    });
  }

  private pickEveryFrom(minutes: number, fromMs: number): void {
    if (this.disabledState) return;
    const current = new Date(fromMs);
    this.getUIContext().showTimePickerDialog({
      selected: current,
      useMilitaryTime: true,
      onAccept: (res: TimePickerResult): void => {
        const next = new Date(current.getTime());
        next.setHours(res.hour, res.minute, 0, 0);
        this.onChange({ kind: 'every', minutes, from: Math.round(next.getTime()) });
      },
    });
  }

  private previewRuns(): number[] {
    const now = this.nowTick > 0 ? this.nowTick : Date.now();
    if (scheduleProblem(this.schedule, now) !== undefined) return [];
    return nextScheduledRuns(this.schedule, now, 3).map((r) => r.at);
  }

  private weekdayOrder(): number[] {
    return this.lang === 'zh-CN' ? WEEKDAY_ORDER_ZH : WEEKDAY_ORDER_EN;
  }

  private syncCronIfNeeded(): string {
    if (this.schedule.kind === 'cron' && this.schedule.expression !== this.lastSyncedCron) {
      this.lastSyncedCron = this.schedule.expression;
      this.cronDraft = this.schedule.expression;
    }
    return this.cronDraft;
  }

  build() {
    Column({ space: 0 }) {
      // Segmented kind selector (Once | Daily | Weekly | Every… | Cron)
      Row({ space: 2 }) {
        ForEach(EDITOR_KINDS, (kind: ScheduleEditorKind) => {
          Text(this.kindLabel(kind))
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontWeight(this.currentKind() === kind ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.currentKind() === kind ? this.palette.ink : this.palette.ink3)
            .maxLines(1)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(30)
            .borderRadius(8)
            .backgroundColor(this.currentKind() === kind ? this.palette.card : Color.Transparent)
            .onClick((): void => this.selectKind(kind));
        }, (kind: ScheduleEditorKind): string => kind);
      }
      .width('100%')
      .padding(3)
      .borderRadius(10)
      .backgroundColor(this.palette.subtle);

      // Kind-specific fields
      if (this.schedule.kind === 'once') {
        Row({ space: 12 }) {
          KettuIcon({ icon: 'calendar', iconSize: 19, tint: this.palette.iconInk });
          Text(routineStrings(this.lang).dateAndTime)
            .fontSize(scaledFont(15.5, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .layoutWeight(1);
          Row({ space: 6 }) {
            Text(routineDay(dateFromLocalOnce(this.schedule.kind === 'once' ? this.schedule.at : '').getTime(), this.lang))
              .fontSize(scaledFont(14, this.textSizeIndex))
              .fontColor(this.palette.ink)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(8)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => {
                if (this.schedule.kind === 'once') this.pickOnceDate(this.schedule.at);
              });
            Text(routineClock(dateFromLocalOnce(this.schedule.kind === 'once' ? this.schedule.at : '').getTime()))
              .fontSize(scaledFont(14, this.textSizeIndex))
              .fontColor(this.palette.ink)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(8)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => {
                if (this.schedule.kind === 'once') this.pickOnceTime(this.schedule.at);
              });
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 50 })
        .padding({ left: 2, right: 2 })
        .margin({ top: 4 })
        .alignItems(VerticalAlign.Center);
      } else if (this.schedule.kind === 'every') {
        Row({ space: 12 }) {
          KettuIcon({ icon: 'repeat', iconSize: 19, tint: this.palette.iconInk });
          Text(routineStrings(this.lang).everyLabel)
            .fontSize(scaledFont(15.5, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .layoutWeight(1);
          Row({ space: 5 }) {
            Text(routineMinutesText(this.schedule.kind === 'every' ? this.schedule.minutes : 60, this.lang))
              .fontSize(scaledFont(15, this.textSizeIndex))
              .fontColor(this.palette.ink2);
            KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
          }
          .padding({ left: 8, right: 6, top: 6, bottom: 6 })
          .bindMenu(this.schedule.kind === 'every' ? this.everyMenu(this.schedule.minutes, this.schedule.from) : []);
        }
        .width('100%')
        .constraintSize({ minHeight: 50 })
        .padding({ left: 2, right: 2 })
        .margin({ top: 4 })
        .alignItems(VerticalAlign.Center);

        Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 2, right: 2 });

        Row({ space: 12 }) {
          KettuIcon({ icon: 'clock', iconSize: 19, tint: this.palette.iconInk });
          Text(routineStrings(this.lang).countedFrom)
            .fontSize(scaledFont(15.5, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .layoutWeight(1);
          Text(routineClock(this.schedule.kind === 'every' ? this.schedule.from : Date.now()))
            .fontSize(scaledFont(14.5, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(8)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => {
              if (this.schedule.kind === 'every') this.pickEveryFrom(this.schedule.minutes, this.schedule.from);
            });
        }
        .width('100%')
        .constraintSize({ minHeight: 50 })
        .padding({ left: 2, right: 2 })
        .alignItems(VerticalAlign.Center);
      } else if (this.schedule.kind === 'weekly') {
        if (!isDailySchedule(this.schedule)) {
          Row({ space: 4 }) {
            ForEach(this.weekdayOrder(), (day: number) => {
              Text(routineWeekdayShort(day, this.lang))
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.schedule.kind === 'weekly' && this.schedule.days.includes(day)
                  ? this.palette.primaryInk : this.palette.ink3)
                .maxLines(1)
                .textAlign(TextAlign.Center)
                .layoutWeight(1)
                .height(36)
                .borderRadius(10)
                .backgroundColor(this.schedule.kind === 'weekly' && this.schedule.days.includes(day)
                  ? this.palette.controlTint : this.palette.subtle)
                .border(this.schedule.kind === 'weekly' && this.schedule.days.includes(day)
                  ? { width: 1.5, color: this.palette.control }
                  : { width: 0 })
                .onClick((): void => {
                  if (this.schedule.kind === 'weekly') {
                    this.toggleWeekday(this.schedule.days, day, this.schedule.time);
                  }
                });
            }, (day: number): string => `${day}`);
          }
          .width('100%')
          .margin({ top: 12 });
        }
        Row({ space: 12 }) {
          KettuIcon({ icon: 'clock', iconSize: 19, tint: this.palette.iconInk });
          Text(routineStrings(this.lang).timeLabel)
            .fontSize(scaledFont(15.5, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .layoutWeight(1);
          Text(this.schedule.kind === 'weekly' ? this.schedule.time : '09:00')
            .fontSize(scaledFont(14.5, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(8)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => {
              if (this.schedule.kind === 'weekly') {
                this.pickWeeklyTime(this.schedule.days, this.schedule.time);
              }
            });
        }
        .width('100%')
        .constraintSize({ minHeight: 50 })
        .padding({ left: 2, right: 2 })
        .margin({ top: 4 })
        .alignItems(VerticalAlign.Center);
      } else if (this.schedule.kind === 'cron') {
        Column({ space: 6 }) {
          TextInput({
            text: this.syncCronIfNeeded(),
            placeholder: routineStrings(this.lang).cronPlaceholder,
          })
            .fontSize(scaledFont(15, this.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .height(40)
            .padding({ left: 11, right: 11 })
            .enabled(!this.disabledState)
            .onChange((val: string): void => {
              this.cronDraft = val;
              this.lastSyncedCron = val;
              this.onChange({ kind: 'cron', expression: val });
            });
          Text(routineStrings(this.lang).cronHelp)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .padding({ left: 2, right: 2 });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 12, bottom: 6 });
      } else {
        Text(routineStrings(this.lang).unknownSchedule)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .padding({ top: 12, bottom: 12 });
      }

      // Next three runs (or Runs once)
      if (this.previewRuns().length > 0) {
        Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 2, right: 2 });
        RoutineNextRunsRow({
          title: this.schedule.kind === 'once'
            ? routineStrings(this.lang).runsOnce
            : routineStrings(this.lang).nextThreeRuns,
          icon: 'calendar',
          runs: this.previewRuns(),
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          nowTick: this.nowTick,
        });
      } else {
        Column().height(8);
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 0 })
    .opacity(this.disabledState ? 0.6 : 1);
  }
}

@Component
export struct RoutineNextRunsRow {
  @Prop title: string = '';
  @Prop icon: string = 'clock';
  @Prop runs: number[] = [];
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop nowTick: number = 0;

  build() {
    Row({ space: 12 }) {
      KettuIcon({ icon: this.icon, iconSize: 19, tint: this.palette.iconInk })
        .margin({ top: 2 });
      Text(this.title)
        .fontSize(scaledFont(15.5, this.textSizeIndex))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      Column({ space: 4 }) {
        ForEach(this.runs, (at: number) => {
          Text(routinePreview(at, this.lang, this.nowTick > 0 ? this.nowTick : Date.now()))
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(1);
        }, (at: number): string => `${at}`);
      }
      .alignItems(HorizontalAlign.End);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 2, right: 2, top: 11, bottom: 12 });
  }
}

@Component
export struct RoutineScheduleNote {
  @Prop schedule: Schedule;
  @Prop hostName: string = '';
  @Prop more: string = '';
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop nowTick: number = 0;

  private problemText(): string {
    const now = this.nowTick > 0 ? this.nowTick : Date.now();
    const prob = scheduleProblem(this.schedule, now);
    return prob !== undefined ? routineScheduleProblemText(prob, this.lang) : '';
  }

  private infoText(): string {
    const s = routineStrings(this.lang);
    const zone = this.hostName.length > 0 ? rFmt(s.inHostTz, { host: this.hostName }) : s.inLocalTz;
    return this.more.length > 0 ? `${zone} ${this.more}` : zone;
  }

  build() {
    if (this.problemText().length > 0) {
      Text(this.problemText())
        .fontSize(scaledFont(13, this.textSizeIndex))
        .fontColor(this.palette.danger)
        .lineHeight(scaledFont(18, this.textSizeIndex))
        .width('100%');
    } else {
      Text(this.infoText())
        .fontSize(scaledFont(13, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .lineHeight(scaledFont(18, this.textSizeIndex))
        .width('100%');
    }
  }
}
