// 日期 / 时间 / 金额 / 提醒时间工具。
// 行为对齐 Web 端 src/model.js 的同名函数：日期字符串一律 YYYY-MM-DD，时间一律 HH:mm；
// 日期算术用 UTC 毫秒避免夏令时漂移，真正的「今天 / 现在」取本地时区。

import { ALL_DAY_REMINDER_HOUR, EventItem, REMINDER_MAX_MINUTES } from './Models';

const DAY_MS: number = 86400000;
// 与 Number.EPSILON 等值的字面量，用于 roundMoney 的浮点修正
const ROUND_EPSILON: number = 2.220446049250313e-16;

const WEEKDAY_SHORT: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const WEEKDAY_LONG: string[] = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
const WEEKDAY_NARROW: string[] = ['一', '二', '三', '四', '五', '六', '日'];

let idCounter: number = 0;

// 两位补零
export function pad2(value: number): string {
  return Math.floor(Math.abs(value)).toString().padStart(2, '0');
}

// 金额保留两位小数（四舍五入，修正 1.005 这类浮点误差）
export function roundMoney(value: number): number {
  const numeric: number = Number(value);
  if (!Number.isFinite(numeric)) {
    return 0;
  }
  return Math.round((numeric + ROUND_EPSILON) * 100) / 100;
}

// 金额文案：整数显示千分位（¥1,234），带角分显示两位小数（¥12.50）
export function formatMoney(value: number): string {
  const rounded: number = roundMoney(value);
  const negative: boolean = rounded < 0;
  const abs: number = Math.abs(rounded);
  const isInteger: boolean = Math.abs(abs - Math.round(abs)) < 0.005;
  const fixed: string = isInteger ? Math.round(abs).toString() : abs.toFixed(2);
  const dot: number = fixed.indexOf('.');
  const intPart: string = dot >= 0 ? fixed.slice(0, dot) : fixed;
  const fracPart: string = dot >= 0 ? fixed.slice(dot + 1) : '';
  // 手动加千分位，避免依赖 Intl
  let grouped: string = '';
  let rest: string = intPart;
  while (rest.length > 3) {
    grouped = ',' + rest.slice(rest.length - 3) + grouped;
    rest = rest.slice(0, rest.length - 3);
  }
  grouped = rest + grouped;
  const text: string = fracPart.length > 0 ? grouped + '.' + fracPart : grouped;
  return '¥' + (negative ? '-' : '') + text;
}

// 生成唯一 id：prefix + '_' + 12 位（时间戳 base36 + 自增计数 + 随机数）
export function uid(prefix: string = 'id'): string {
  idCounter = (idCounter + 1) % 46656;
  let random: string = '';
  while (random.length < 6) {
    random += Math.random().toString(36).slice(2);
  }
  let tail: string = Date.now().toString(36) + idCounter.toString(36) + random;
  while (tail.length < 12) {
    tail += Math.floor(Math.random() * 36).toString(36);
  }
  return prefix + '_' + tail.slice(0, 12);
}

// Date → YYYY-MM-DD（本地时区）
export function toDateStr(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

// 今天的本地日期 YYYY-MM-DD
export function todayStr(): string {
  return toDateStr(new Date());
}

// 当前本地时间 HH:mm
export function nowTimeStr(): string {
  const now: Date = new Date();
  return `${pad2(now.getHours())}:${pad2(now.getMinutes())}`;
}

// 校验 YYYY-MM-DD（含真实存在的日历日期，如 2026-02-30 非法）
export function isValidDate(value: string | null | undefined): boolean {
  if (value === null || value === undefined) {
    return false;
  }
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }
  const year: number = Number(value.slice(0, 4));
  const month: number = Number(value.slice(5, 7));
  const day: number = Number(value.slice(8, 10));
  const date: Date = new Date(Date.UTC(year, month - 1, day));
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day;
}

// 校验 HH:mm（00:00–23:59）
export function isValidTime(value: string | null | undefined): boolean {
  if (value === null || value === undefined) {
    return false;
  }
  return /^([01]\d|2[0-3]):[0-5]\d$/.test(value);
}

// 日期字符串 → UTC 毫秒（仅用于日期算术，不参与本地展示）
function utcMs(dateStr: string): number {
  const year: number = Number(dateStr.slice(0, 4));
  const month: number = Number(dateStr.slice(5, 7));
  const day: number = Number(dateStr.slice(8, 10));
  return Date.UTC(year, month - 1, day);
}

// UTC 毫秒 → YYYY-MM-DD
function fromUtcMs(ms: number): string {
  const date: Date = new Date(ms);
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}-${pad2(date.getUTCDate())}`;
}

// 日期加减天数；非法日期原样返回
export function addDays(dateStr: string, amount: number): string {
  if (!isValidDate(dateStr)) {
    return dateStr;
  }
  return fromUtcMs(utcMs(dateStr) + Math.round(amount) * DAY_MS);
}

// toDate 相对 fromDate 相差的天数（to - from）；任一非法返回 0
export function diffDays(fromDate: string, toDate: string): number {
  if (!isValidDate(fromDate) || !isValidDate(toDate)) {
    return 0;
  }
  return Math.round((utcMs(toDate) - utcMs(fromDate)) / DAY_MS);
}

// 星期几：周一 = 0 … 周日 = 6；非法日期按 0 处理
export function dayOfWeek(dateStr: string): number {
  if (!isValidDate(dateStr)) {
    return 0;
  }
  return (new Date(utcMs(dateStr)).getUTCDay() + 6) % 7;
}

export function weekdayShort(dateStr: string): string {
  return WEEKDAY_SHORT[dayOfWeek(dateStr)];
}

export function weekdayLong(dateStr: string): string {
  return WEEKDAY_LONG[dayOfWeek(dateStr)];
}

export function weekdayNarrow(dateStr: string): string {
  return WEEKDAY_NARROW[dayOfWeek(dateStr)];
}

// YYYY-MM-DD → YYYY-MM
export function monthKey(dateStr: string): string {
  return dateStr.slice(0, 7);
}

// YYYY-MM → 2026年12月
export function monthLabel(key: string): string {
  const year: number = Number(key.slice(0, 4));
  const month: number = Number(key.slice(5, 7));
  return `${year}年${month}月`;
}

// YYYY-MM-DD → 12月26日
export function dayLabel(dateStr: string): string {
  if (!isValidDate(dateStr)) {
    return dateStr;
  }
  return `${Number(dateStr.slice(5, 7))}月${Number(dateStr.slice(8, 10))}日`;
}

// 完整日期：2026年12月26日 星期六（withYear=false 时省略年份）
export function fullDateLabel(dateStr: string, withYear: boolean = true): string {
  if (!isValidDate(dateStr)) {
    return dateStr;
  }
  const year: string = dateStr.slice(0, 4);
  const month: number = Number(dateStr.slice(5, 7));
  const day: number = Number(dateStr.slice(8, 10));
  return `${withYear ? year + '年' : ''}${month}月${day}日 ${weekdayLong(dateStr)}`;
}

// 相对日期：今天 / 明天 / 后天 / 昨天，其余显示「12月26日 周六」
export function relativeDayLabel(dateStr: string, today: string = todayStr()): string {
  const delta: number = diffDays(today, dateStr);
  if (delta === 0) {
    return '今天';
  }
  if (delta === 1) {
    return '明天';
  }
  if (delta === 2) {
    return '后天';
  }
  if (delta === -1) {
    return '昨天';
  }
  return `${dayLabel(dateStr)} ${weekdayShort(dateStr)}`;
}

// 月份加减：YYYY-MM → YYYY-MM
export function shiftMonth(key: string, delta: number): string {
  const year: number = Number(key.slice(0, 4));
  const month: number = Number(key.slice(5, 7));
  const date: Date = new Date(Date.UTC(year, month - 1 + delta, 1));
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}`;
}

// 某月天数
export function daysInMonth(key: string): number {
  const year: number = Number(key.slice(0, 4));
  const month: number = Number(key.slice(5, 7));
  if (!Number.isFinite(year) || !Number.isFinite(month) || month < 1 || month > 12) {
    return 30;
  }
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

// 当月第一天
export function startOfMonth(dateStr: string): string {
  return `${monthKey(dateStr)}-01`;
}

// 当月最后一天
export function endOfMonth(dateStr: string): string {
  const key: string = monthKey(dateStr);
  return `${key}-${pad2(daysInMonth(key))}`;
}

// 所在周的周一
export function startOfWeek(dateStr: string): string {
  if (!isValidDate(dateStr)) {
    return startOfWeek(todayStr());
  }
  return addDays(dateStr, -dayOfWeek(dateStr));
}

// 所在周的 7 天（周一 → 周日）
export function weekDates(dateStr: string): string[] {
  const monday: string = startOfWeek(dateStr);
  const days: string[] = [];
  for (let i = 0; i < 7; i++) {
    days.push(addDays(monday, i));
  }
  return days;
}

// 月历 42 格：从当月 1 日所在周的周一开始，补齐前后月（周一起始，固定 6 行 × 7 列）
export function monthCells(anchorDateStr: string): string[] {
  const anchor: string = isValidDate(anchorDateStr) ? anchorDateStr : todayStr();
  const first: string = startOfMonth(anchor);
  const start: string = startOfWeek(first);
  const cells: string[] = [];
  for (let i = 0; i < 42; i++) {
    cells.push(addDays(start, i));
  }
  return cells;
}

// 日期区间文案：跨年带年份；同年同月同日只显示一天；同月省略结束月
export function formatDateRange(start: string | null, end: string | null): string {
  if (start === null || start === '' || end === null || end === '' || !isValidDate(start) || !isValidDate(end)) {
    return '未设置日期';
  }
  const sy: string = start.slice(0, 4);
  const ey: string = end.slice(0, 4);
  const sm: number = Number(start.slice(5, 7));
  const sd: number = Number(start.slice(8, 10));
  const em: number = Number(end.slice(5, 7));
  const ed: number = Number(end.slice(8, 10));
  if (sy !== ey) {
    return `${sy}年${sm}月${sd}日 – ${ey}年${em}月${ed}日`;
  }
  if (sm === em && sd === ed) {
    return `${sm}月${sd}日`;
  }
  if (sm === em) {
    return `${sm}月${sd}日 – ${ed}日`;
  }
  return `${sm}月${sd}日 – ${em}月${ed}日`;
}

// HH:mm → 分钟数；非法返回 null
export function timeToMinutes(time: string): number | null {
  if (!isValidTime(time)) {
    return null;
  }
  return Number(time.slice(0, 2)) * 60 + Number(time.slice(3, 5));
}

// 分钟数 → HH:mm（钳制在 00:00–23:59）
export function minutesToTime(minutes: number): string {
  const value: number = Number.isFinite(minutes) ? Math.round(minutes) : 0;
  const clamped: number = Math.min(23 * 60 + 59, Math.max(0, value));
  return `${pad2(Math.floor(clamped / 60))}:${pad2(clamped % 60)}`;
}

// 时间加减分钟；非法起始时间按 09:00 处理
export function addMinutesToTime(time: string, minutes: number): string {
  const base: number | null = timeToMinutes(time);
  return minutesToTime((base === null ? 9 * 60 : base) + minutes);
}

// 时间区间文案：09:00–10:00
export function timeRangeText(start: string, end: string): string {
  return `${start}–${end}`;
}

// 本地时区的日期 + 时间 → 毫秒时间戳；任一非法返回 null
export function localMillis(dateStr: string, time: string): number | null {
  if (!isValidDate(dateStr) || !isValidTime(time)) {
    return null;
  }
  const year: number = Number(dateStr.slice(0, 4));
  const month: number = Number(dateStr.slice(5, 7));
  const day: number = Number(dateStr.slice(8, 10));
  const hour: number = Number(time.slice(0, 2));
  const minute: number = Number(time.slice(3, 5));
  const date: Date = new Date(year, month - 1, day, hour, minute, 0, 0);
  const ms: number = date.getTime();
  return Number.isNaN(ms) ? null : ms;
}

// 规范化提醒提前分钟数：null / 负数 / 非有限值 → null；上限 7 天
export function normalizeReminder(value: number | null | undefined): number | null {
  if (value === null || value === undefined) {
    return null;
  }
  if (!Number.isFinite(value) || value < 0) {
    return null;
  }
  return Math.min(REMINDER_MAX_MINUTES, Math.round(value));
}

// 提醒文案：不提醒 / 准时提醒 / 提前 N 分钟 / 小时 / 天
export function reminderText(reminder: number | null): string {
  const minutes: number | null = normalizeReminder(reminder);
  if (minutes === null) {
    return '不提醒';
  }
  if (minutes === 0) {
    return '准时提醒';
  }
  if (minutes % 1440 === 0) {
    return `提前 ${minutes / 1440} 天`;
  }
  if (minutes % 60 === 0) {
    return `提前 ${minutes / 60} 小时`;
  }
  return `提前 ${minutes} 分钟`;
}

// 事件提醒触发时间（毫秒）：全天事件按当天 09:00 起算；不提醒或日期非法返回 null
export function reminderAt(event: EventItem): number | null {
  if (!isValidDate(event.date)) {
    return null;
  }
  const minutes: number | null = normalizeReminder(event.reminder);
  if (minutes === null) {
    return null;
  }
  const time: string = event.allDay
    ? `${pad2(ALL_DAY_REMINDER_HOUR)}:00`
    : (isValidTime(event.start) ? event.start : '09:00');
  const base: number | null = localMillis(event.date, time);
  if (base === null) {
    return null;
  }
  return base - minutes * 60000;
}
