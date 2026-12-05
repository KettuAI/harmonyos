// Local schedule definitions, five-field Cron parser, validation, and next-run calculation.
// 1:1 ArkTS-strict port of Kettu for iOS KettuKit/Schedule.swift.
// Times are milliseconds since 1970, matching the host JSON contract.

export type ScheduleKind = 'once' | 'every' | 'weekly' | 'cron' | 'unknown';

export type ScheduleEditorKind = 'once' | 'daily' | 'weekly' | 'every' | 'cron';

export interface ScheduleOnce {
  kind: 'once';
  /** Local date and time, "YYYY-MM-DDTHH:mm". */
  at: string;
}

export interface ScheduleEvery {
  kind: 'every';
  /** Interval in minutes (5..720). */
  minutes: number;
  /** Anchor timestamp (ms since 1970). */
  from: number;
}

export interface ScheduleWeekly {
  kind: 'weekly';
  /** 0 is Sunday .. 6 is Saturday. */
  days: number[];
  /** Local time "HH:mm". */
  time: string;
}

export interface ScheduleCron {
  kind: 'cron';
  /** Five-field cron expression or macro, local time. */
  expression: string;
}

export interface ScheduleUnknown {
  kind: 'unknown';
  rawKind: string;
}

export type Schedule = ScheduleOnce | ScheduleEvery | ScheduleWeekly | ScheduleCron | ScheduleUnknown;

export const SCHEDULE_MINUTE_MS: number = 60_000;
export const SCHEDULE_DAY_MS: number = 24 * 60 * SCHEDULE_MINUTE_MS;
/** The closest two runs of one schedule may be. */
export const SCHEDULE_MIN_GAP_MS: number = 5 * SCHEDULE_MINUTE_MS;
/** How far ahead a recurring schedule is looked at, at most. */
export const SCHEDULE_HORIZON_MS: number = 5 * 366 * SCHEDULE_DAY_MS;
export const SCHEDULE_EVERY_MIN: number = 5;
export const SCHEDULE_EVERY_MAX: number = 720;
export const SCHEDULE_EVERY_CHOICES: number[] = [5, 10, 15, 30, 60, 120, 180, 240, 360, 480, 720];

/** The default for a new routine: weekdays at 09:00. */
export function standardSchedule(): ScheduleWeekly {
  return { kind: 'weekly', days: [1, 2, 3, 4, 5], time: '09:00' };
}

export type ScheduleField =
  | 'date'
  | 'time'
  | 'every'
  | 'days'
  | 'expression'
  | 'minute'
  | 'hour'
  | 'dayOfMonth'
  | 'month'
  | 'dayOfWeek';

export type ScheduleProblemKind = 'format' | 'range' | 'past' | 'never' | 'frequent' | 'empty';

export interface ScheduleProblem {
  kind: ScheduleProblemKind;
  field: ScheduleField;
  detail?: string;
  min?: number;
  max?: number;
}

export type ScheduledRunShift = 'gap' | 'overlap';

export interface ScheduledRun {
  at: number;
  shift?: ScheduledRunShift;
}

interface CivilDate {
  year: number;
  month: number;
  day: number;
}

interface CivilTime {
  civil: CivilDate;
  hour: number;
  minute: number;
}

// MARK: Civil dates (Howard Hinnant's proleptic Gregorian algorithms, matching Schedule.swift)

function dayNumber(civil: CivilDate): number {
  const y = civil.month <= 2 ? civil.year - 1 : civil.year;
  const era = Math.trunc((y >= 0 ? y : y - 399) / 400);
  const yoe = y - era * 400;
  const mp = (civil.month + 9) % 12;
  const doy = Math.trunc((153 * mp + 2) / 5) + civil.day - 1;
  const doe = yoe * 365 + Math.trunc(yoe / 4) - Math.trunc(yoe / 100) + doy;
  return era * 146_097 + doe - 719_468;
}

function civilOfDay(num: number): CivilDate {
  const z = num + 719_468;
  const era = Math.trunc((z >= 0 ? z : z - 146_096) / 146_097);
  const doe = z - era * 146_097;
  const yoe = Math.trunc((doe - Math.trunc(doe / 1460) + Math.trunc(doe / 36_524) - Math.trunc(doe / 146_096)) / 365);
  const doy = doe - (365 * yoe + Math.trunc(yoe / 4) - Math.trunc(yoe / 100));
  const mp = Math.trunc((5 * doy + 2) / 153);
  const day = doy - Math.trunc((153 * mp + 2) / 5) + 1;
  const month = mp < 10 ? mp + 3 : mp - 9;
  return { year: yoe + era * 400 + (month <= 2 ? 1 : 0), month, day };
}

/** 0 is Sunday, as a weekly schedule counts. */
function weekdayOfDay(num: number): number {
  return (((num + 4) % 7) + 7) % 7;
}

function daysInMonth(year: number, month: number): number {
  const next: CivilDate = month === 12
    ? { year: year + 1, month: 1, day: 1 }
    : { year, month: month + 1, day: 1 };
  return dayNumber(next) - dayNumber({ year, month, day: 1 });
}

function utcMillis(time: CivilTime): number {
  return dayNumber(time.civil) * SCHEDULE_DAY_MS + time.hour * 3_600_000 + time.minute * SCHEDULE_MINUTE_MS;
}

function isAsciiDigits(text: string): boolean {
  if (text.length === 0) return false;
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if (c < 48 || c > 57) return false;
  }
  return true;
}

function parseOnceCivil(at: string): CivilTime | undefined {
  if (at.length !== 16) return undefined;
  if (at.charAt(4) !== '-' || at.charAt(7) !== '-' || at.charAt(10) !== 'T' || at.charAt(13) !== ':') {
    return undefined;
  }
  const yStr = at.slice(0, 4);
  const mStr = at.slice(5, 7);
  const dStr = at.slice(8, 10);
  const hStr = at.slice(11, 13);
  const minStr = at.slice(14, 16);
  if (!isAsciiDigits(yStr) || !isAsciiDigits(mStr) || !isAsciiDigits(dStr) ||
      !isAsciiDigits(hStr) || !isAsciiDigits(minStr)) {
    return undefined;
  }
  const year = Number(yStr);
  const month = Number(mStr);
  const day = Number(dStr);
  const hour = Number(hStr);
  const minute = Number(minStr);
  if (month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month) || hour > 23 || minute > 59) {
    return undefined;
  }
  return { civil: { year, month, day }, hour, minute };
}

export interface ClockParts {
  hour: number;
  minute: number;
}

export function parseClockCivil(time: string): ClockParts | undefined {
  if (time.length !== 5 || time.charAt(2) !== ':') return undefined;
  const hStr = time.slice(0, 2);
  const mStr = time.slice(3, 5);
  if (!isAsciiDigits(hStr) || !isAsciiDigits(mStr)) return undefined;
  const hour = Number(hStr);
  const minute = Number(mStr);
  if (hour > 23 || minute > 59) return undefined;
  return { hour, minute };
}

// MARK: Time zones (local time offset helper, optional injectable offsetFn for deterministic tests)

export type TzOffsetMsFn = (instantMs: number) => number;

export function localTzOffsetMs(instantMs: number): number {
  return -new Date(instantMs).getTimezoneOffset() * SCHEDULE_MINUTE_MS;
}

function wallClock(at: number, offsetMs: TzOffsetMsFn): number {
  return Math.floor(at / 1000) * 1000 + offsetMs(at);
}

function localDay(at: number, offsetMs: TzOffsetMsFn): number {
  return Math.floor(wallClock(at, offsetMs) / SCHEDULE_DAY_MS);
}

/**
 * Resolves a local civil time to a UTC millisecond instant.
 * A time in a DST spring-forward gap runs once at the gap's end; a repeated fall-back time runs once
 * at its first occurrence.
 */
function resolveLocalTime(time: CivilTime, offsetMs: TzOffsetMsFn): ScheduledRun {
  const nominal = utcMillis(time);
  const probeHours = [-48, -24, -12, 0, 12, 24, 48];
  const offsetSet = new Set<number>();
  for (let i = 0; i < probeHours.length; i++) {
    offsetSet.add(offsetMs(nominal + probeHours[i] * 3_600_000));
  }
  const offsets: number[] = Array.from(offsetSet);
  const instants: number[] = [];
  for (let i = 0; i < offsets.length; i++) {
    const candidate = nominal - offsets[i];
    if (wallClock(candidate, offsetMs) === nominal) {
      instants.push(candidate);
    }
  }
  if (instants.length > 0) {
    let first = instants[0];
    const unique = new Set<number>();
    for (let i = 0; i < instants.length; i++) {
      unique.add(instants[i]);
      if (instants[i] < first) first = instants[i];
    }
    return unique.size > 1 ? { at: first, shift: 'overlap' } : { at: first };
  }
  const candidates = offsets.map((off: number): number => nominal - off).sort((a: number, b: number): number => a - b);
  let low = candidates[0];
  let high = candidates[candidates.length - 1];
  if (wallClock(low, offsetMs) >= nominal) {
    low = nominal - 48 * 3_600_000;
  }
  let steps = 0;
  while (steps < 40 && high - low > 1) {
    const mid = Math.floor((low + high) / 2);
    if (wallClock(mid, offsetMs) >= nominal) {
      high = mid;
    } else {
      low = mid;
    }
    steps++;
  }
  return { at: high, shift: 'gap' };
}

// MARK: Five-field Cron parser

export interface ParsedCron {
  minutes: number[];
  hours: number[];
  daysOfMonth: number[];
  months: number[];
  daysOfWeek: number[];
  domStar: boolean;
  dowStar: boolean;
}

export interface CronParseResult {
  cron?: ParsedCron;
  problem?: ScheduleProblem;
}

interface CronFieldSpec {
  field: ScheduleField;
  min: number;
  max: number;
  names?: Record<string, number>;
}

const CRON_MACROS: Record<string, string> = {
  '@yearly': '0 0 1 1 *',
  '@annually': '0 0 1 1 *',
  '@monthly': '0 0 1 * *',
  '@weekly': '0 0 * * 0',
  '@daily': '0 0 * * *',
  '@midnight': '0 0 * * *',
  '@hourly': '0 * * * *',
};

const CRON_MONTH_NAMES: Record<string, number> = {
  jan: 1, feb: 2, mar: 3, apr: 4, may: 5, jun: 6,
  jul: 7, aug: 8, sep: 9, oct: 10, nov: 11, dec: 12,
};

const CRON_DAY_NAMES: Record<string, number> = {
  sun: 0, mon: 1, tue: 2, wed: 3, thu: 4, fri: 5, sat: 6,
};

const CRON_SPECS: CronFieldSpec[] = [
  { field: 'minute', min: 0, max: 59 },
  { field: 'hour', min: 0, max: 23 },
  { field: 'dayOfMonth', min: 1, max: 31 },
  { field: 'month', min: 1, max: 12, names: CRON_MONTH_NAMES },
  { field: 'dayOfWeek', min: 0, max: 7, names: CRON_DAY_NAMES },
];

function badCronTerm(term: string, spec: CronFieldSpec): ScheduleProblem {
  return { kind: 'format', field: spec.field, detail: `"${term}" is not a number, name, range or step` };
}

interface CronValueResult {
  value?: number;
  problem?: ScheduleProblem;
}

function parseCronValue(raw: string, spec: CronFieldSpec): CronValueResult {
  if (spec.names !== undefined) {
    const named = spec.names[raw.toLowerCase()];
    if (named !== undefined) return { value: named };
  }
  if (!isAsciiDigits(raw)) {
    return { problem: badCronTerm(raw, spec) };
  }
  const value = Number(raw);
  if (!Number.isInteger(value)) {
    return { problem: badCronTerm(raw, spec) };
  }
  if (value < spec.min || value > spec.max) {
    return { problem: { kind: 'range', field: spec.field, detail: `"${raw}"`, min: spec.min, max: spec.max } };
  }
  return { value };
}

function strideValues(from: number, to: number, step: number): number[] {
  const out: number[] = [];
  if (from > to || step < 1) return out;
  for (let v = from; v <= to; v += step) {
    out.push(v);
  }
  return out;
}

interface CronTermResult {
  values?: number[];
  problem?: ScheduleProblem;
}

function parseCronTerm(term: string, spec: CronFieldSpec): CronTermResult {
  const parts = term.split('/');
  if (parts.length > 2) return { problem: badCronTerm(term, spec) };
  const body = parts[0];
  let step = 1;
  if (parts.length === 2) {
    if (!isAsciiDigits(parts[1])) return { problem: badCronTerm(term, spec) };
    const n = Number(parts[1]);
    if (!Number.isInteger(n) || n < 1) return { problem: badCronTerm(term, spec) };
    step = n;
  }
  if (body === '*') {
    return { values: strideValues(spec.min, spec.max, step) };
  }
  const range = body.split('-');
  if (range.length > 2) return { problem: badCronTerm(term, spec) };
  if (range.length === 2) {
    const fromRes = parseCronValue(range[0], spec);
    if (fromRes.problem !== undefined || fromRes.value === undefined) return { problem: fromRes.problem };
    const toRes = parseCronValue(range[1], spec);
    if (toRes.problem !== undefined || toRes.value === undefined) return { problem: toRes.problem };
    if (fromRes.value > toRes.value) {
      return { problem: { kind: 'format', field: spec.field, detail: `"${term}" ends before it starts` } };
    }
    return { values: strideValues(fromRes.value, toRes.value, step) };
  }
  const singleRes = parseCronValue(body, spec);
  if (singleRes.problem !== undefined || singleRes.value === undefined) return { problem: singleRes.problem };
  return { values: parts.length === 2 ? strideValues(singleRes.value, spec.max, step) : [singleRes.value] };
}

function parseCronField(text: string, spec: CronFieldSpec): CronTermResult {
  const found = new Set<number>();
  const items = text.split(',');
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (item.length === 0) {
      return { problem: { kind: 'format', field: spec.field, detail: `"${text}" has an empty item` } };
    }
    const res = parseCronTerm(item, spec);
    if (res.problem !== undefined || res.values === undefined) return { problem: res.problem };
    for (let j = 0; j < res.values.length; j++) {
      const val = res.values[j];
      found.add(spec.field === 'dayOfWeek' && val === 7 ? 0 : val);
    }
  }
  const sorted = Array.from(found).sort((a: number, b: number): number => a - b);
  return { values: sorted };
}

export function parseCron(expression: string): CronParseResult {
  const trimmed = expression.trim();
  const macro = CRON_MACROS[trimmed.toLowerCase()];
  const expanded = macro !== undefined ? macro : trimmed;
  if (expanded.startsWith('@')) {
    return { problem: { kind: 'format', field: 'expression', detail: `"${trimmed}" is not a cron macro` } };
  }
  const fields = expanded.split(/\s+/).filter((s: string): boolean => s.length > 0);
  if (fields.length !== 5) {
    return { problem: { kind: 'format', field: 'expression', detail: 'use five fields' } };
  }
  const parsed: number[][] = [];
  for (let i = 0; i < CRON_SPECS.length; i++) {
    const res = parseCronField(fields[i], CRON_SPECS[i]);
    if (res.problem !== undefined || res.values === undefined) return { problem: res.problem };
    parsed.push(res.values);
  }
  return {
    cron: {
      minutes: parsed[0],
      hours: parsed[1],
      daysOfMonth: parsed[2],
      months: parsed[3],
      daysOfWeek: parsed[4],
      domStar: fields[2].includes('*'),
      dowStar: fields[4].includes('*'),
    },
  };
}

function cronMatches(cron: ParsedCron, civil: CivilDate, day: number): boolean {
  if (!cron.months.includes(civil.month)) return false;
  const dom = cron.daysOfMonth.includes(civil.day);
  const dow = cron.daysOfWeek.includes(weekdayOfDay(day));
  // With both day fields restricted, either one matches.
  return cron.domStar || cron.dowStar ? (dom && dow) : (dom || dow);
}

function cronFrequentField(cron: ParsedCron): ScheduleField {
  let close = false;
  for (let i = 1; i < cron.minutes.length; i++) {
    if (cron.minutes[i] - cron.minutes[i - 1] < 5) {
      close = true;
      break;
    }
  }
  let consecutive = false;
  for (let i = 1; i < cron.hours.length; i++) {
    if (cron.hours[i] - cron.hours[i - 1] === 1) {
      consecutive = true;
      break;
    }
  }
  if (!consecutive && cron.hours.length > 1 && cron.hours[0] === 0 && cron.hours[cron.hours.length - 1] === 23) {
    consecutive = true;
  }
  const firstMin = cron.minutes.length > 0 ? cron.minutes[0] : 0;
  const lastMin = cron.minutes.length > 0 ? cron.minutes[cron.minutes.length - 1] : 0;
  const across = 60 - lastMin + firstMin;
  return close || (consecutive && across < 5) ? 'minute' : 'expression';
}

// MARK: Next runs & validation

export function nextScheduledRuns(
  schedule: Schedule,
  after: number,
  count: number = 1,
  until: number = Number.POSITIVE_INFINITY,
  offsetMs: TzOffsetMsFn = localTzOffsetMs,
): ScheduledRun[] {
  if (count <= 0 || !Number.isFinite(after) || until <= after) return [];
  if (schedule.kind === 'once') {
    const time = parseOnceCivil(schedule.at);
    if (time === undefined) return [];
    const run = resolveLocalTime(time, offsetMs);
    return run.at > after && run.at <= until ? [run] : [];
  }
  if (schedule.kind === 'every') {
    const step = schedule.minutes * SCHEDULE_MINUTE_MS;
    if (step <= 0 || !Number.isFinite(schedule.from)) return [];
    let index = Math.max(0, Math.floor((after - schedule.from) / step) + 1);
    const runs: ScheduledRun[] = [];
    while (runs.length < count) {
      const at = schedule.from + index * step;
      index++;
      if (at <= after) continue;
      if (at > until) break;
      runs.push({ at });
    }
    return runs;
  }
  if (schedule.kind === 'weekly') {
    const clock = parseClockCivil(schedule.time);
    if (clock === undefined || schedule.days.length === 0) return [];
    const wanted = new Set<number>(schedule.days);
    const start = localDay(after, offsetMs);
    const end = localDay(Math.min(until, after + SCHEDULE_HORIZON_MS), offsetMs);
    const runs: ScheduledRun[] = [];
    let day = start;
    while (day <= end && runs.length < count) {
      if (wanted.has(weekdayOfDay(day))) {
        const run = resolveLocalTime({ civil: civilOfDay(day), hour: clock.hour, minute: clock.minute }, offsetMs);
        if (run.at > after && run.at <= until) {
          runs.push(run);
        }
      }
      day++;
    }
    return runs;
  }
  if (schedule.kind === 'cron') {
    const parsed = parseCron(schedule.expression);
    if (parsed.cron === undefined) return [];
    const cron = parsed.cron;
    const start = localDay(after, offsetMs);
    const end = localDay(Math.min(until, after + SCHEDULE_HORIZON_MS), offsetMs);
    const afterWall = wallClock(after, offsetMs);
    const runs: ScheduledRun[] = [];
    for (let day = start; day <= end; day++) {
      const date = civilOfDay(day);
      if (!cronMatches(cron, date, day)) continue;
      for (let hi = 0; hi < cron.hours.length; hi++) {
        const hour = cron.hours[hi];
        for (let mi = 0; mi < cron.minutes.length; mi++) {
          const minute = cron.minutes[mi];
          const time: CivilTime = { civil: date, hour, minute };
          if (utcMillis(time) < afterWall - 3 * 3_600_000) continue;
          const run = resolveLocalTime(time, offsetMs);
          if (run.at <= after) continue;
          if (run.at > until) return runs;
          runs.push(run);
          if (runs.length >= count) return runs;
        }
      }
    }
    return runs;
  }
  return [];
}

export function scheduleProblem(
  schedule: Schedule,
  now: number,
  offsetMs: TzOffsetMsFn = localTzOffsetMs,
): ScheduleProblem | undefined {
  if (schedule.kind === 'once') {
    const time = parseOnceCivil(schedule.at);
    if (time === undefined) {
      const validDatePart = schedule.at.length > 11 && parseOnceCivil(schedule.at.slice(0, 11) + '00:00') !== undefined;
      return validDatePart
        ? { kind: 'format', field: 'time', detail: 'use HH:mm' }
        : { kind: 'format', field: 'date', detail: 'choose a date' };
    }
    if (resolveLocalTime(time, offsetMs).at > now) return undefined;
    const today = civilOfDay(localDay(now, offsetMs));
    const isToday = today.year === time.civil.year && today.month === time.civil.month && today.day === time.civil.day;
    return { kind: 'past', field: isToday ? 'time' : 'date' };
  }
  if (schedule.kind === 'every') {
    if (!Number.isInteger(schedule.minutes) || schedule.minutes < SCHEDULE_EVERY_MIN || schedule.minutes > SCHEDULE_EVERY_MAX) {
      return {
        kind: 'range',
        field: 'every',
        detail: `${schedule.minutes}`,
        min: SCHEDULE_EVERY_MIN,
        max: SCHEDULE_EVERY_MAX,
      };
    }
    if (!Number.isFinite(schedule.from) || schedule.from < 0) {
      return { kind: 'format', field: 'every', detail: 'a start time' };
    }
    return nextScheduledRuns(schedule, now, 1, now + SCHEDULE_HORIZON_MS, offsetMs).length === 0
      ? { kind: 'never', field: 'every' }
      : undefined;
  }
  if (schedule.kind === 'weekly') {
    if (schedule.days.length === 0) return { kind: 'empty', field: 'days' };
    const seen = new Set<number>();
    for (let i = 0; i < schedule.days.length; i++) {
      const d = schedule.days[i];
      if (seen.has(d)) return { kind: 'format', field: 'days', detail: 'each day once' };
      seen.add(d);
      if (!Number.isInteger(d) || d < 0 || d > 6) {
        return { kind: 'range', field: 'days', detail: `${d}`, min: 0, max: 6 };
      }
    }
    return parseClockCivil(schedule.time) === undefined
      ? { kind: 'format', field: 'time', detail: 'use HH:mm' }
      : undefined;
  }
  if (schedule.kind === 'cron') {
    const res = parseCron(schedule.expression);
    if (res.problem !== undefined || res.cron === undefined) return res.problem;
    const runs = nextScheduledRuns(schedule, now, 200, now + SCHEDULE_HORIZON_MS, offsetMs);
    if (runs.length === 0) return { kind: 'never', field: 'expression' };
    for (let i = 1; i < runs.length; i++) {
      if (runs[i].at - runs[i - 1].at < SCHEDULE_MIN_GAP_MS) {
        return { kind: 'frequent', field: cronFrequentField(res.cron) };
      }
    }
    return undefined;
  }
  return { kind: 'format', field: 'expression', detail: 'an unknown kind of schedule' };
}

// MARK: Editor conversion & formatting helpers (mirroring ScheduleEditor.swift)

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

function pad4(n: number): string {
  if (n < 10) return `000${n}`;
  if (n < 100) return `00${n}`;
  if (n < 1000) return `0${n}`;
  return `${n}`;
}

export function formatLocalClock(date: Date): string {
  return `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

export function formatLocalOnce(date: Date): string {
  return `${pad4(date.getFullYear())}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}T${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

export function dateFromLocalClock(time: string, base: Date = new Date()): Date {
  const parts = parseClockCivil(time);
  const out = new Date(base.getTime());
  if (parts !== undefined) {
    out.setHours(parts.hour, parts.minute, 0, 0);
  }
  return out;
}

export function dateFromLocalOnce(at: string, fallback: Date = new Date()): Date {
  const civil = parseOnceCivil(at);
  if (civil === undefined) return new Date(fallback.getTime());
  return new Date(civil.civil.year, civil.civil.month - 1, civil.civil.day, civil.hour, civil.minute, 0, 0);
}

export function isDailySchedule(schedule: Schedule): boolean {
  if (schedule.kind !== 'weekly') return false;
  return new Set<number>(schedule.days).size === 7;
}

export function scheduleEditorKind(schedule: Schedule): ScheduleEditorKind {
  if (schedule.kind === 'once') return 'once';
  if (schedule.kind === 'every') return 'every';
  if (schedule.kind === 'weekly') return isDailySchedule(schedule) ? 'daily' : 'weekly';
  return 'cron';
}

export function nextWholeHourDate(now: Date = new Date()): Date {
  const next = new Date(now.getTime());
  next.setMinutes(0, 0, 0);
  next.setHours(next.getHours() + 1);
  return next;
}

export function convertScheduleKind(schedule: Schedule, to: ScheduleEditorKind, now: Date = new Date()): Schedule {
  let time = '09:00';
  let days: number[] = [1, 2, 3, 4, 5];
  if (schedule.kind === 'weekly') {
    time = schedule.time;
    if (new Set<number>(schedule.days).size < 7) {
      days = schedule.days.slice();
    }
  }
  const nextHour = nextWholeHourDate(now);
  if (to === 'once') {
    return { kind: 'once', at: formatLocalOnce(nextHour) };
  }
  if (to === 'every') {
    return { kind: 'every', minutes: 60, from: Math.round(nextHour.getTime()) };
  }
  if (to === 'daily') {
    return { kind: 'weekly', days: [0, 1, 2, 3, 4, 5, 6], time };
  }
  if (to === 'weekly') {
    return { kind: 'weekly', days, time };
  }
  const parts = parseClockCivil(time);
  const sorted = days.slice().sort((a: number, b: number): number => a - b);
  return {
    kind: 'cron',
    expression: `${parts?.minute ?? 0} ${parts?.hour ?? 9} * * ${sorted.join(',')}`,
  };
}

export function schedulesEqual(a: Schedule, b: Schedule): boolean {
  if (a.kind !== b.kind) return false;
  if (a.kind === 'once' && b.kind === 'once') return a.at === b.at;
  if (a.kind === 'every' && b.kind === 'every') return a.minutes === b.minutes && a.from === b.from;
  if (a.kind === 'weekly' && b.kind === 'weekly') {
    if (a.time !== b.time || a.days.length !== b.days.length) return false;
    for (let i = 0; i < a.days.length; i++) {
      if (a.days[i] !== b.days[i]) return false;
    }
    return true;
  }
  if (a.kind === 'cron' && b.kind === 'cron') return a.expression === b.expression;
  if (a.kind === 'unknown' && b.kind === 'unknown') return a.rawKind === b.rawKind;
  return false;
}
