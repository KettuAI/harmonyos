// Human-readable formatting for routines, schedules, durations, and runs.
// 1:1 ArkTS-strict port of Kettu for iOS RoutineFormat.swift.

import { nextScheduledRuns } from '@kettu/kit';
import type {
  PermissionScope,
  PermissionScopeLevel,
  RoutineRun,
  Schedule,
  ScheduleField,
  ScheduleProblem,
} from '@kettu/kit';
import type { AppLanguage } from '../theme/Strings';
import { rFmt, routineStrings } from '../theme/RoutineStrings';

const EN_WEEKDAYS_SHORT: string[] = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const ZH_WEEKDAYS_SHORT: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
const EN_MONTHS_SHORT: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

export function routineWeekdayShort(day: number, lang: AppLanguage): string {
  const idx = ((day % 7) + 7) % 7;
  return lang === 'zh-CN' ? ZH_WEEKDAYS_SHORT[idx] : EN_WEEKDAYS_SHORT[idx];
}

export function routineClock(atMs: number): string {
  const d = new Date(atMs);
  return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

/** Local days from today to `atMs`: 0 today, 1 tomorrow, -1 yesterday. */
export function routineDayDelta(atMs: number, nowMs: number = Date.now()): number {
  const n = new Date(nowMs);
  const t = new Date(atMs);
  const startNow = new Date(n.getFullYear(), n.getMonth(), n.getDate()).getTime();
  const startAt = new Date(t.getFullYear(), t.getMonth(), t.getDate()).getTime();
  return Math.round((startAt - startNow) / 86_400_000);
}

/** "Mon, Nov 2" or "11月2日 周一", with year when not this year. */
export function routineDay(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const d = new Date(atMs);
  const n = new Date(nowMs);
  const wd = routineWeekdayShort(d.getDay(), lang);
  const sameYear = d.getFullYear() === n.getFullYear();
  if (lang === 'zh-CN') {
    const md = `${d.getMonth() + 1}月${d.getDate()}日`;
    return sameYear ? `${md} ${wd}` : `${d.getFullYear()}年${md} ${wd}`;
  }
  const md = `${EN_MONTHS_SHORT[d.getMonth()]} ${d.getDate()}`;
  return sameYear ? `${wd}, ${md}` : `${wd}, ${md}, ${d.getFullYear()}`;
}

function monthDay(atMs: number, lang: AppLanguage): string {
  const d = new Date(atMs);
  if (lang === 'zh-CN') return `${d.getMonth() + 1}月${d.getDate()}日`;
  return `${EN_MONTHS_SHORT[d.getMonth()]} ${d.getDate()}`;
}

export function routineWhen(atMs: number, lang: AppLanguage, nowMs: number = Date.now(), midSentence: boolean = false): string {
  const s = routineStrings(lang);
  const time = routineClock(atMs);
  const delta = routineDayDelta(atMs, nowMs);
  if (delta === 0) return `${midSentence && lang !== 'zh-CN' ? 'today' : s.today} ${time}`;
  if (delta === 1) return `${midSentence && lang !== 'zh-CN' ? 'tomorrow' : s.tomorrow} ${time}`;
  if (delta === -1) return `${midSentence && lang !== 'zh-CN' ? 'yesterday' : s.yesterday} ${time}`;
  return `${routineDay(atMs, lang, nowMs)} ${time}`;
}

export function routineResume(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const days = routineDayDelta(atMs, nowMs);
  const time = routineClock(atMs);
  if (days === 0) return time;
  if (days > 0 && days <= 6) {
    return `${routineWeekdayShort(new Date(atMs).getDay(), lang)} ${time}`;
  }
  return `${monthDay(atMs, lang)} ${time}`;
}

export function routineShort(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const days = routineDayDelta(atMs, nowMs);
  const time = routineClock(atMs);
  if (days === 0) return time;
  if (Math.abs(days) <= 6) {
    return `${routineWeekdayShort(new Date(atMs).getDay(), lang)} ${time}`;
  }
  return monthDay(atMs, lang);
}

export function routineWaited(sinceMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const s = routineStrings(lang);
  const minutes = Math.max(1, Math.floor((nowMs - sinceMs) / 60_000));
  if (minutes < 60) return rFmt(s.minShort, { n: minutes });
  return rFmt(s.hourShort, { n: Math.floor(minutes / 60) });
}

export function routineSpent(ms: number, lang: AppLanguage): string {
  const s = routineStrings(lang);
  const seconds = Math.max(0, Math.floor(ms / 1000));
  if (seconds < 60) return rFmt(s.secShort, { n: seconds });
  const totalMin = Math.floor(seconds / 60);
  const h = Math.floor(totalMin / 60);
  const m = totalMin % 60;
  if (h === 0) return rFmt(s.minShort, { n: m });
  if (m === 0) return rFmt(s.hourShort, { n: h });
  return rFmt(s.hourMinShort, { h, m });
}

export function routineWeekday(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const days = routineDayDelta(atMs, nowMs);
  if (days === 0) return routineClock(atMs);
  if (Math.abs(days) <= 6) return routineWeekdayShort(new Date(atMs).getDay(), lang);
  return monthDay(atMs, lang);
}

export function routineRowWhen(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const s = routineStrings(lang);
  const time = routineClock(atMs);
  const delta = routineDayDelta(atMs, nowMs);
  const sep = lang === 'zh-CN' ? ' ' : ', ';
  if (delta === 0) return `${s.today}${sep}${time}`;
  if (delta === 1) return `${s.tomorrow}${sep}${time}`;
  if (delta === -1) return `${s.yesterday}${sep}${time}`;
  if (Math.abs(delta) <= 6) return `${routineWeekdayShort(new Date(atMs).getDay(), lang)}${sep}${time}`;
  return `${monthDay(atMs, lang)}${sep}${time}`;
}

export function routineAway(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const s = routineStrings(lang);
  const minutes = Math.max(1, Math.ceil((atMs - nowMs) / 60_000));
  if (minutes < 60) return rFmt(s.inMinutes, { n: minutes });
  if (minutes < 24 * 60) return rFmt(s.inHours, { n: Math.floor(minutes / 60) });
  return rFmt(s.inDays, { n: Math.floor(minutes / (24 * 60)) });
}

export function routineAt(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const time = routineClock(atMs);
  const delta = routineDayDelta(atMs, nowMs);
  if (lang === 'zh-CN') {
    if (delta === 0) return `今天 ${time}`;
    if (delta === 1) return `明天 ${time}`;
    if (delta > 1 && delta <= 6) return `${routineWeekdayShort(new Date(atMs).getDay(), lang)} ${time}`;
    return `${monthDay(atMs, lang)} ${time}`;
  }
  if (delta === 0) return `today at ${time}`;
  if (delta === 1) return `tomorrow at ${time}`;
  if (delta > 1 && delta <= 6) return `${routineWeekdayShort(new Date(atMs).getDay(), lang)} at ${time}`;
  return `${monthDay(atMs, lang)} at ${time}`;
}

export function routineRunWhen(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const delta = routineDayDelta(atMs, nowMs);
  if (delta >= -1 && delta <= 1) return routineRowWhen(atMs, lang, nowMs);
  const sep = lang === 'zh-CN' ? ' ' : ', ';
  return `${routineDay(atMs, lang, nowMs)}${sep}${routineClock(atMs)}`;
}

export function routinePreview(atMs: number, lang: AppLanguage, nowMs: number = Date.now()): string {
  const s = routineStrings(lang);
  const time = routineClock(atMs);
  if (routineDayDelta(atMs, nowMs) === 0) return `${s.today} · ${time}`;
  return `${routineDay(atMs, lang, nowMs)} · ${time}`;
}

export function routineScheduleWords(schedule: Schedule, lang: AppLanguage, short: boolean = false): string {
  const s = routineStrings(lang);
  if (schedule.kind === 'once') {
    if (short || schedule.at.length !== 16) return s.kindOnce;
    const first = nextScheduledRuns(schedule, 0, 1)[0];
    if (first === undefined) return s.kindOnce;
    return rFmt(s.dateAtOnce, { day: routineDay(first.at, lang), time: routineClock(first.at) });
  }
  if (schedule.kind === 'every') {
    const every = schedule.minutes % 60 === 0
      ? rFmt(s.everyHours, { n: schedule.minutes / 60 })
      : rFmt(s.everyMinutes, { n: schedule.minutes });
    return short ? every : rFmt(s.countedFromSuffix, { every, time: routineClock(schedule.from) });
  }
  if (schedule.kind === 'weekly') {
    const clock = schedule.time;
    const sorted = Array.from(new Set<number>(schedule.days)).sort((a: number, b: number): number => a - b);
    if (sorted.length === 7) return rFmt(s.everyDayAt, { time: clock });
    if (sorted.length === 5 && sorted[0] === 1 && sorted[1] === 2 && sorted[2] === 3 && sorted[3] === 4 && sorted[4] === 5) {
      return rFmt(s.weekdaysAt, { time: clock });
    }
    if (sorted.length === 1) {
      const d = sorted[0];
      if (d === 0) return rFmt(s.sundayAt, { time: clock });
      if (d === 1) return rFmt(s.mondayAt, { time: clock });
      if (d === 2) return rFmt(s.tuesdayAt, { time: clock });
      if (d === 3) return rFmt(s.wednesdayAt, { time: clock });
      if (d === 4) return rFmt(s.thursdayAt, { time: clock });
      if (d === 5) return rFmt(s.fridayAt, { time: clock });
      return rFmt(s.saturdayAt, { time: clock });
    }
    const sep = lang === 'zh-CN' ? '、' : ', ';
    const names = sorted.map((d: number): string => routineWeekdayShort(d, lang)).join(sep);
    return rFmt(s.listAt, { days: names, time: clock });
  }
  if (schedule.kind === 'cron') {
    return `Cron ${schedule.expression.trim()}`;
  }
  return s.unknownSchedule;
}

export function routineFieldName(field: ScheduleField, lang: AppLanguage): string {
  const s = routineStrings(lang);
  switch (field) {
    case 'date': return s.fieldDate;
    case 'time': return s.fieldTime;
    case 'every': return s.fieldEvery;
    case 'days': return s.fieldDays;
    case 'expression': return s.fieldExpression;
    case 'minute': return s.fieldMinute;
    case 'hour': return s.fieldHour;
    case 'dayOfMonth': return s.fieldDayOfMonth;
    case 'month': return s.fieldMonth;
    case 'dayOfWeek': return s.fieldDayOfWeek;
  }
}

export function routineScheduleProblemText(problem: ScheduleProblem, lang: AppLanguage): string {
  const s = routineStrings(lang);
  const field = routineFieldName(problem.field, lang);
  const colon = lang === 'zh-CN' ? '：' : ': ';
  switch (problem.kind) {
    case 'format': return `${field}${colon}${problem.detail ?? ''}`;
    case 'range': return rFmt(s.probRange, { field, detail: problem.detail ?? '', min: problem.min ?? 0, max: problem.max ?? 0 });
    case 'past': return rFmt(s.probPast, { field });
    case 'never': return rFmt(s.probNever, { field });
    case 'frequent': return rFmt(s.probFrequent, { field });
    case 'empty': return rFmt(s.probEmpty, { field });
  }
}

export function routineLevelName(level: PermissionScopeLevel, lang: AppLanguage): string {
  const s = routineStrings(lang);
  if (level === 'edit') return s.levelEdit;
  if (level === 'commands') return s.levelCommands;
  return s.levelRead;
}

export function routineLevelDetail(level: PermissionScopeLevel, lang: AppLanguage, projectName?: string): string {
  const s = routineStrings(lang);
  if (level === 'edit') {
    return projectName !== undefined && projectName.length > 0
      ? rFmt(s.levelEditProjectDetail, { project: projectName })
      : s.levelEditDetail;
  }
  if (level === 'commands') return s.levelCommandsDetail;
  return s.levelReadDetail;
}

export function routineScopeText(scope: PermissionScope, lang: AppLanguage): string {
  const s = routineStrings(lang);
  const level = routineLevelName(scope.level, lang);
  return scope.web ? rFmt(s.scopeWithWeb, { level }) : level;
}

export function routineMinutesText(minutes: number, lang: AppLanguage): string {
  const s = routineStrings(lang);
  if (minutes === 60) return s.oneHour;
  if (minutes % 60 === 0) return rFmt(s.nHours, { n: minutes / 60 });
  return rFmt(s.nMinutes, { n: minutes });
}

export function routineRunOfText(run: RoutineRun, lang: AppLanguage, nowMs: number = Date.now()): string {
  const s = routineStrings(lang);
  const at = run.trigger === 'manual' ? run.startedAt : (run.scheduledFor ?? run.startedAt);
  if (at === undefined) return s.runNow;
  const shortStr = routineShort(at, lang, nowMs);
  return run.trigger === 'manual'
    ? rFmt(s.runNowTime, { when: shortStr })
    : rFmt(s.runOfTime, { when: shortStr });
}
