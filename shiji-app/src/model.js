import { normalizeAiSettings } from './ai.js';
import { NOTE_ATTACHMENT_MAX, TRANSACTION_ATTACHMENT_MAX } from './attachments.js';
import { normalizePlace } from './weather.js';
import { captureSyncSnapshot, ensureSyncState, stampStateChanges } from './sync-merge.js';

export const STORE_KEY = 'shiji.app.v1';
let lastSyncSnapshot = null;

export const PROJECT_COLORS = [
  '#4a7663',
  '#a86045',
  '#4a7288',
  '#4b7f62',
  '#8a6e3a',
  '#776a96',
];

export const PROJECT_STATUS = {
  active: '进行中',
  paused: '已暂停',
  done: '已完成',
};

export const PROJECT_LOCATION_MAX_ADDRESS = 120;

export const EXPENSE_CATEGORIES = ['餐饮', '交通', '居住', '购物', '娱乐', '医疗', '学习', '其他'];
export const INCOME_CATEGORIES = ['工资', '奖金', '理财', '兼职', '其他收入'];

export const NOTE_COLLECTION_FALLBACK = '未分类';
export const NOTE_MAX_TITLE = 120;
export const NOTE_MAX_CONTENT = 20000;
export const NOTE_TAG_MAX = 8;
export const NOTE_COLLECTION_SUGGESTIONS = ['工作方法', '设计笔记', '读书摘录', '生活灵感'];
export const NOTE_SORT_OPTIONS = [
  { key: 'updated', label: '最近更新' },
  { key: 'created', label: '最近创建' },
  { key: 'title', label: '标题排序' },
];

export const CATEGORY_META = {
  餐饮: { icon: 'utensils', color: '#a86045' },
  交通: { icon: 'bus', color: '#4a7288' },
  居住: { icon: 'home', color: '#776a96' },
  购物: { icon: 'shopping-bag', color: '#b06f7a' },
  娱乐: { icon: 'ticket', color: '#a86045' },
  医疗: { icon: 'heart-pulse', color: '#a95850' },
  学习: { icon: 'book-open', color: '#3f7d7a' },
  其他: { icon: 'more-horizontal', color: '#7C857B' },
  工资: { icon: 'briefcase', color: '#4b7f62' },
  奖金: { icon: 'award', color: '#8a6e3a' },
  理财: { icon: 'trending-up', color: '#3f7d7a' },
  兼职: { icon: 'clock', color: '#5A6FA6' },
  其他收入: { icon: 'plus-circle', color: '#7C857B' },
};

const DAY = 86_400_000;
const WEEKDAY_SHORT = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const WEEKDAY_LONG = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
const WEEKDAY_NARROW = ['一', '二', '三', '四', '五', '六', '日'];

let idCounter = 0;

export function uid(prefix = 'id') {
  idCounter = (idCounter + 1) % 46656;
  return `${prefix}_${Date.now().toString(36)}_${idCounter.toString(36)}_${Math.random().toString(36).slice(2, 6)}`;
}

export function roundMoney(value) {
  return Math.round((Number(value) + Number.EPSILON) * 100) / 100;
}

export function pad2(value) {
  return String(value).padStart(2, '0');
}

export function toDateStr(date = new Date()) {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

export function todayStr() {
  return toDateStr(new Date());
}

export function isDateStr(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const [year, month, day] = value.split('-').map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  return (
    date.getUTCFullYear() === year &&
    date.getUTCMonth() === month - 1 &&
    date.getUTCDate() === day
  );
}

function utcMs(dateStr) {
  const [year, month, day] = dateStr.split('-').map(Number);
  return Date.UTC(year, month - 1, day);
}

export function addDays(dateStr, amount) {
  const date = new Date(utcMs(dateStr) + amount * DAY);
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}-${pad2(date.getUTCDate())}`;
}

export function diffDays(fromDate, toDate) {
  return Math.round((utcMs(toDate) - utcMs(fromDate)) / DAY);
}

export function dayOfWeek(dateStr) {
  return (new Date(utcMs(dateStr)).getUTCDay() + 6) % 7;
}

export function weekdayShort(dateStr) {
  return WEEKDAY_SHORT[dayOfWeek(dateStr)];
}

export function weekdayLong(dateStr) {
  return WEEKDAY_LONG[dayOfWeek(dateStr)];
}

export function weekdayNarrow(dateStr) {
  return WEEKDAY_NARROW[dayOfWeek(dateStr)];
}

export function monthKey(dateStr) {
  return dateStr.slice(0, 7);
}

export function monthLabel(key) {
  const [year, month] = key.split('-').map(Number);
  return `${year}年${month}月`;
}

export function dayParts(dateStr) {
  const [, month, day] = dateStr.split('-').map(Number);
  return { month, day };
}

export function dayLabel(dateStr) {
  const { month, day } = dayParts(dateStr);
  return `${month}月${day}日`;
}

export function fullDateLabel(dateStr, { withYear = true } = {}) {
  const { month, day } = dayParts(dateStr);
  const year = dateStr.slice(0, 4);
  return `${withYear ? `${year}年` : ''}${month}月${day}日 ${weekdayLong(dateStr)}`;
}

export function relativeDayLabel(dateStr, today = todayStr()) {
  const delta = diffDays(today, dateStr);
  if (delta === 0) return '今天';
  if (delta === 1) return '明天';
  if (delta === 2) return '后天';
  if (delta === -1) return '昨天';
  return `${dayLabel(dateStr)} ${weekdayShort(dateStr)}`;
}

export function shiftMonth(key, delta) {
  const [year, month] = key.split('-').map(Number);
  const date = new Date(Date.UTC(year, month - 1 + delta, 1));
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}`;
}

export function startOfMonth(dateStr) {
  return `${monthKey(dateStr)}-01`;
}

export function endOfMonth(dateStr) {
  const [year, month] = dateStr.split('-').map(Number);
  const days = new Date(Date.UTC(year, month, 0)).getUTCDate();
  return `${year}-${pad2(month)}-${pad2(days)}`;
}

export function startOfWeek(dateStr) {
  return addDays(dateStr, -dayOfWeek(dateStr));
}

export function weekDates(dateStr) {
  const start = startOfWeek(dateStr);
  return Array.from({ length: 7 }, (_, index) => addDays(start, index));
}

export function monthCells(anchorDateStr) {
  const first = startOfMonth(anchorDateStr);
  const offset = dayOfWeek(first);
  const total = new Date(
    Date.UTC(Number(first.slice(0, 4)), Number(first.slice(5, 7)), 0),
  ).getUTCDate();
  const cellCount = Math.ceil((offset + total) / 7) * 7;
  const start = addDays(first, -offset);
  return Array.from({ length: cellCount }, (_, index) => {
    const date = addDays(start, index);
    return { date, inMonth: date.slice(0, 7) === first.slice(0, 7) };
  });
}

export function formatDateRange(start, end) {
  if (!start || !end) return '未设置日期';
  const a = dayParts(start);
  const b = dayParts(end);
  if (start.slice(0, 4) !== end.slice(0, 4)) {
    return `${start.slice(0, 4)}年${a.month}月${a.day}日 – ${end.slice(0, 4)}年${b.month}月${b.day}日`;
  }
  if (a.month === b.month && a.day === b.day) {
    return `${a.month}月${a.day}日`;
  }
  if (a.month === b.month) {
    return `${a.month}月${a.day}日 – ${b.day}日`;
  }
  return `${a.month}月${a.day}日 – ${b.month}月${b.day}日`;
}

/* ---------- Project planning & Gantt ---------- */
export const GANTT_ZOOM_DAY_WIDTH = { day: 34, week: 14 };

function taskDateBounds(task) {
  if (!task || typeof task !== 'object') return null;
  const start = isDateStr(task.startDate) ? task.startDate : null;
  const end = isDateStr(task.endDate) ? task.endDate : null;
  if (!start && !end) return null;
  const a = start || end;
  const b = end || start;
  return { start: a, end: b < a ? a : b };
}

export function projectDateRange(project) {
  if (!project || typeof project !== 'object') return null;
  let start = isDateStr(project.startDate) ? project.startDate : null;
  let end = isDateStr(project.endDate) ? project.endDate : null;
  if (start && end && end < start) end = start;
  for (const task of Array.isArray(project.tasks) ? project.tasks : []) {
    const bounds = taskDateBounds(task);
    if (!bounds) continue;
    if (!start || bounds.start < start) start = bounds.start;
    if (!end || bounds.end > end) end = bounds.end;
  }
  if (!start && !end) return null;
  const a = start || end;
  const b = end || start;
  return { start: a, end: b < a ? a : b };
}

/**
 * Suggest a date span for a newly added task: starts the day after the latest
 * scheduled task, with a two-day default length clamped to the project cycle.
 */
export function nextTaskRange(tasks, startDate, endDate) {
  if (!isDateStr(startDate) || !isDateStr(endDate)) return null;
  const projectEnd = endDate < startDate ? startDate : endDate;
  let cursor = startDate;
  for (const task of Array.isArray(tasks) ? tasks : []) {
    const bounds = taskDateBounds(task);
    if (!bounds) continue;
    const next = addDays(bounds.end, 1);
    if (next > cursor) cursor = next;
  }
  if (cursor > projectEnd) {
    const tail = addDays(projectEnd, -1);
    cursor = tail < startDate ? startDate : tail;
  }
  const twoDaysLater = addDays(cursor, 1);
  return { startDate: cursor, endDate: twoDaysLater > projectEnd ? projectEnd : twoDaysLater };
}

/**
 * Fill undated tasks of one project without touching existing dates.
 * Completed undated tasks are placed first; the remaining ones share the open
 * window (after the last scheduled task, or the whole cycle when needed).
 */
export function autoScheduleTasks(project) {
  if (!project || typeof project !== 'object') return { project, scheduled: 0 };
  const start = isDateStr(project.startDate) ? project.startDate : null;
  const end = isDateStr(project.endDate) ? project.endDate : null;
  const tasks = (Array.isArray(project.tasks) ? project.tasks : []).map((task) => ({ ...task }));
  if (!start || !end || end < start) return { project: { ...project, tasks }, scheduled: 0 };

  const pending = tasks
    .map((task, index) => ({ task, index }))
    .filter(({ task }) => !taskDateBounds(task));
  if (!pending.length) return { project: { ...project, tasks }, scheduled: 0 };
  pending.sort(
    (a, b) =>
      Number(Boolean(b.task.done)) - Number(Boolean(a.task.done)) || a.index - b.index,
  );

  let latestEnd = null;
  for (const task of tasks) {
    const bounds = taskDateBounds(task);
    if (bounds && (!latestEnd || bounds.end > latestEnd)) latestEnd = bounds.end;
  }
  let windowStart = start;
  if (latestEnd) {
    const afterLatest = addDays(latestEnd, 1);
    if (afterLatest <= end) windowStart = afterLatest;
  }
  let windowDays = diffDays(windowStart, end) + 1;
  if (windowDays < pending.length) {
    windowStart = start;
    windowDays = diffDays(start, end) + 1;
  }
  const count = pending.length;
  pending.forEach(({ task, index }, order) => {
    if (windowDays >= count) {
      const offset = Math.floor((order * windowDays) / count);
      const nextOffset = Math.floor(((order + 1) * windowDays) / count);
      tasks[index].startDate = addDays(windowStart, offset);
      tasks[index].endDate = addDays(windowStart, Math.max(offset, nextOffset - 1));
    } else {
      const offset = Math.min(windowDays - 1, Math.floor((order * windowDays) / count));
      tasks[index].startDate = addDays(windowStart, offset);
      tasks[index].endDate = tasks[index].startDate;
    }
  });
  return { project: { ...project, tasks }, scheduled: count };
}

export function buildGanttLayout(projects, today = todayStr(), zoom = 'day') {
  const dayZoom = zoom !== 'week';
  const dayWidth = dayZoom ? GANTT_ZOOM_DAY_WIDTH.day : GANTT_ZOOM_DAY_WIDTH.week;
  const pad = dayZoom ? 3 : 7;
  const minSpan = dayZoom ? 28 : 49;
  let start = null;
  let end = null;
  for (const project of Array.isArray(projects) ? projects : []) {
    const range = projectDateRange(project);
    if (!range) continue;
    if (!start || range.start < start) start = range.start;
    if (!end || range.end > end) end = range.end;
  }
  if (!start || !end) {
    start = addDays(today, -pad);
    end = addDays(today, 30 + pad);
  }
  start = addDays(start, -pad);
  end = addDays(end, pad);
  if (today < start) start = addDays(today, -pad);
  if (today > end) end = addDays(today, pad);
  if (diffDays(start, end) + 1 < minSpan) end = addDays(start, minSpan - 1);

  const totalDays = diffDays(start, end) + 1;
  const days = [];
  const months = [];
  for (let index = 0; index < totalDays; index += 1) {
    const date = addDays(start, index);
    const dow = dayOfWeek(date);
    days.push({
      date,
      index,
      day: Number(date.slice(8, 10)),
      dayOfWeek: dow,
      isWeekend: dow >= 5,
      isToday: date === today,
      isMonthStart: date.endsWith('-01') || index === 0,
    });
    const key = monthKey(date);
    const last = months[months.length - 1];
    if (last && last.key === key) last.days += 1;
    else months.push({ key, label: monthLabel(key), startIndex: index, days: 1 });
  }
  const weeks = [];
  for (const day of days) {
    if (!weeks.length || day.dayOfWeek === 0) {
      weeks.push({ startIndex: day.index, days: 0, date: day.date });
    }
    weeks[weeks.length - 1].days += 1;
  }
  for (const week of weeks) {
    const date = week.date;
    week.label = `${Number(date.slice(5, 7))}/${Number(date.slice(8, 10))}`;
    week.dayLabel = weekdayShort(date);
  }
  const todayOffset = Math.max(0, Math.min(totalDays - 1, diffDays(start, today)));
  return {
    zoom: dayZoom ? 'day' : 'week',
    start,
    end,
    today,
    totalDays,
    dayWidth,
    todayOffset,
    days,
    months,
    weeks,
  };
}

export function categoriesFor(type) {
  return type === 'income' ? INCOME_CATEGORIES : EXPENSE_CATEGORIES;
}

export function categoryMeta(category) {
  return CATEGORY_META[category] || CATEGORY_META['其他'];
}

function clampNumber(value, min, fallback) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, number);
}

export function normalizeProjectLocation(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const coordinate = (value) => {
    if (typeof value === 'number') return value;
    if (typeof value === 'string' && value.trim() !== '') return Number(value);
    return Number.NaN;
  };
  const latitude = coordinate(raw.latitude);
  const longitude = coordinate(raw.longitude);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) return null;
  const capturedRaw = Number(raw.capturedAt);
  const capturedAt = Number.isFinite(capturedRaw) && capturedRaw > 0 ? Math.round(capturedRaw) : 0;
  return {
    latitude,
    longitude,
    address: String(raw.address ?? '').trim().slice(0, PROJECT_LOCATION_MAX_ADDRESS),
    capturedAt,
  };
}

function normalizeTask(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const title = String(raw.title ?? '').trim().slice(0, 80);
  if (!title) return null;
  let startDate = isDateStr(raw.startDate) ? raw.startDate : null;
  let endDate = isDateStr(raw.endDate) ? raw.endDate : null;
  if (startDate && !endDate) endDate = startDate;
  if (!startDate && endDate) startDate = endDate;
  if (startDate && endDate && endDate < startDate) endDate = startDate;
  return {
    id: typeof raw.id === 'string' && raw.id ? raw.id.slice(0, 80) : uid('task'),
    title,
    done: Boolean(raw.done),
    completedAt: Number.isFinite(Number(raw.completedAt)) && Number(raw.completedAt) > 0
      ? Number(raw.completedAt)
      : null,
    startDate,
    endDate,
  };
}

function normalizeProject(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const name = String(raw.name ?? '').trim().slice(0, 60);
  if (!name) return null;
  const color = /^#[0-9a-fA-F]{6}$/.test(raw.color) ? raw.color : PROJECT_COLORS[0];
  const status = Object.hasOwn(PROJECT_STATUS, raw.status) ? raw.status : 'active';
  const startDate = isDateStr(raw.startDate) ? raw.startDate : todayStr();
  let endDate = isDateStr(raw.endDate) ? raw.endDate : addDays(startDate, 30);
  if (diffDays(startDate, endDate) < 0) endDate = startDate;
  return {
    id: typeof raw.id === 'string' && raw.id ? raw.id.slice(0, 80) : uid('p'),
    name,
    description: String(raw.description ?? '').trim().slice(0, 300),
    color,
    status,
    budget: roundMoney(clampNumber(raw.budget, 0, 0)),
    startDate,
    endDate,
    tasks: Array.isArray(raw.tasks) ? raw.tasks.map(normalizeTask).filter(Boolean).slice(0, 80) : [],
    location: normalizeProjectLocation(raw.location),
    createdAt: Number.isFinite(Number(raw.createdAt)) ? Number(raw.createdAt) : Date.now(),
  };
}

function normalizeEvent(raw, validProjectIds) {
  if (!raw || typeof raw !== 'object') return null;
  const title = String(raw.title ?? '').trim().slice(0, 80);
  if (!title || !isDateStr(raw.date)) return null;
  const allDay = Boolean(raw.allDay);
  const timePattern = /^([01]\d|2[0-3]):[0-5]\d$/;
  let start = timePattern.test(raw.start) ? raw.start : '09:00';
  let end = timePattern.test(raw.end) ? raw.end : '10:00';
  if (allDay) {
    start = '00:00';
    end = '23:59';
  } else if (end <= start) {
    end = start === '23:59' ? '23:59' : addMinutesToTime(start, 60);
  }
  const projectId =
    typeof raw.projectId === 'string' && validProjectIds.has(raw.projectId) ? raw.projectId : null;
  return {
    id: typeof raw.id === 'string' && raw.id ? raw.id.slice(0, 80) : uid('e'),
    title,
    date: raw.date,
    start,
    end,
    allDay,
    reminder: normalizeReminder(raw.reminder),
    projectId,
    note: String(raw.note ?? '').trim().slice(0, 600),
    done: Boolean(raw.done),
    completedAt: Number.isFinite(Number(raw.completedAt)) && Number(raw.completedAt) > 0
      ? Number(raw.completedAt)
      : null,
    createdAt: Number.isFinite(Number(raw.createdAt)) ? Number(raw.createdAt) : Date.now(),
  };
}

export function addMinutesToTime(time, minutes) {
  const [hour, minute] = time.split(':').map(Number);
  const total = Math.min(23 * 60 + 59, hour * 60 + minute + minutes);
  return `${pad2(Math.floor(total / 60))}:${pad2(total % 60)}`;
}

export const REMINDER_OPTIONS = [
  { value: null, label: '不提醒' },
  { value: 0, label: '准时提醒' },
  { value: 5, label: '提前 5 分钟' },
  { value: 15, label: '提前 15 分钟' },
  { value: 30, label: '提前 30 分钟' },
  { value: 60, label: '提前 1 小时' },
  { value: 180, label: '提前 3 小时' },
  { value: 1440, label: '提前 1 天' },
];

export const REMINDER_LOG_KEY = 'shiji.app.reminders.v1';
export const SNOOZE_MINUTES = 10;
export const ALL_DAY_REMINDER_HOUR = 9;
const REMINDER_MAX_MINUTES = 60 * 24 * 7;
const TIME_PATTERN = /^([01]\d|2[0-3]):[0-5]\d$/;

export function normalizeReminder(value) {
  if (value === null || value === undefined || value === '') return null;
  const number = Number(value);
  if (!Number.isFinite(number) || number < 0) return null;
  return Math.min(REMINDER_MAX_MINUTES, Math.round(number));
}

export function reminderText(reminder) {
  const minutes = normalizeReminder(reminder);
  if (minutes === null) return '不提醒';
  if (minutes === 0) return '准时提醒';
  if (minutes % 1440 === 0) return `提前 ${minutes / 1440} 天`;
  if (minutes % 60 === 0) return `提前 ${minutes / 60} 小时`;
  return `提前 ${minutes} 分钟`;
}

function localMs(dateStr, time) {
  const [year, month, day] = dateStr.split('-').map(Number);
  const [hour, minute] = time.split(':').map(Number);
  return new Date(year, month - 1, day, hour, minute, 0, 0).getTime();
}

export function eventEndAt(event) {
  if (!event || !isDateStr(event.date)) return null;
  if (event.allDay) return localMs(event.date, '23:59') + 59_999;
  return localMs(event.date, TIME_PATTERN.test(event.end) ? event.end : '23:59');
}

export function reminderAt(event) {
  if (!event || !isDateStr(event.date)) return null;
  const minutes = normalizeReminder(event.reminder);
  if (minutes === null) return null;
  const base = event.allDay
    ? localMs(event.date, `${pad2(ALL_DAY_REMINDER_HOUR)}:00`)
    : localMs(event.date, TIME_PATTERN.test(event.start) ? event.start : '09:00');
  return base - minutes * 60_000;
}

export function reminderKey(event) {
  const at = reminderAt(event);
  return at === null ? null : `${event.id}|${at}`;
}

export function emptyReminderLog() {
  return { version: 1, fired: {}, snooze: {} };
}

export function normalizeReminderLog(raw, now = Date.now()) {
  const source = raw && typeof raw === 'object' ? raw : {};
  const keep = (map) => {
    const out = {};
    if (!map || typeof map !== 'object') return out;
    for (const [key, value] of Object.entries(map)) {
      const stamp = Number(value);
      if (Number.isFinite(stamp) && stamp > now - 30 * DAY) out[key] = stamp;
    }
    return out;
  };
  return { version: 1, fired: keep(source.fired), snooze: keep(source.snooze) };
}

export function loadReminderLog(storage = globalThis.localStorage, now = Date.now()) {
  try {
    const raw = storage?.getItem(REMINDER_LOG_KEY);
    if (raw) return normalizeReminderLog(JSON.parse(raw), now);
  } catch {
    // Ignore unreadable reminder log and start fresh.
  }
  return emptyReminderLog();
}

export function saveReminderLog(log, storage = globalThis.localStorage, now = Date.now()) {
  try {
    storage?.setItem(REMINDER_LOG_KEY, JSON.stringify(normalizeReminderLog(log, now)));
    return true;
  } catch {
    return false;
  }
}

function effectiveReminderAt(event, log, now) {
  const key = reminderKey(event);
  if (key === null) return null;
  const snoozeUntil = Number(log?.snooze?.[key]);
  if (Number.isFinite(snoozeUntil) && snoozeUntil > now) return snoozeUntil;
  const at = reminderAt(event);
  if (Number.isFinite(snoozeUntil) && snoozeUntil > 0 && snoozeUntil > at) return snoozeUntil;
  return at;
}

export function dueReminders(state, now = Date.now(), log = emptyReminderLog()) {
  return (Array.isArray(state?.events) ? state.events : [])
    .filter((event) => {
      if (event.done) return false;
      const key = reminderKey(event);
      if (key === null || log?.fired?.[key]) return false;
      const end = eventEndAt(event);
      if (end === null || now > end) return false;
      const dueAt = effectiveReminderAt(event, log, now);
      return dueAt !== null && now >= dueAt;
    })
    .sort((a, b) => reminderAt(a) - reminderAt(b));
}

export function reminderSchedule(state, now = Date.now(), { withinDays = 7, log = emptyReminderLog() } = {}) {
  const horizon = now + withinDays * DAY;
  return (Array.isArray(state?.events) ? state.events : [])
    .map((event) => {
      if (event.done) return null;
      const key = reminderKey(event);
      if (key === null || log?.fired?.[key]) return null;
      const end = eventEndAt(event);
      if (end === null || now > end) return null;
      const at = effectiveReminderAt(event, log, now);
      if (at === null || at > horizon) return null;
      return { event, at, key };
    })
    .filter(Boolean)
    .sort((a, b) => a.at - b.at);
}

function normalizeTransaction(raw, validProjectIds) {
  if (!raw || typeof raw !== 'object') return null;
  const type = raw.type === 'income' ? 'income' : raw.type === 'expense' ? 'expense' : null;
  if (!type) return null;
  const amount = roundMoney(Number(raw.amount));
  if (!Number.isFinite(amount) || amount <= 0) return null;
  if (!isDateStr(raw.date)) return null;
  const allowed = categoriesFor(type);
  const category = allowed.includes(raw.category) ? raw.category : allowed[allowed.length - 1];
  const projectId =
    typeof raw.projectId === 'string' && validProjectIds.has(raw.projectId) ? raw.projectId : null;
  return {
    id: typeof raw.id === 'string' && raw.id ? raw.id.slice(0, 80) : uid('t'),
    type,
    amount,
    category,
    projectId,
    date: raw.date,
    note: String(raw.note ?? '').trim().slice(0, 200),
    tags: normalizeNoteTags(raw.tags),
    attachments: (Array.isArray(raw.attachments) ? raw.attachments : [])
      .map(normalizeAttachment)
      .filter(Boolean)
      .slice(0, TRANSACTION_ATTACHMENT_MAX),
    createdAt: Number.isFinite(Number(raw.createdAt)) ? Number(raw.createdAt) : Date.now(),
  };
}

/* ---------- Knowledge base ---------- */
export function normalizeNoteTags(value) {
  const raw = Array.isArray(value) ? value : String(value ?? '').split(/[\s,，;；]+/);
  const tags = [];
  for (const item of raw) {
    const tag = String(item ?? '').trim().replace(/^#+/, '').trim().slice(0, 24);
    if (!tag) continue;
    if (tags.some((existing) => existing.toLowerCase() === tag.toLowerCase())) continue;
    tags.push(tag);
    if (tags.length >= NOTE_TAG_MAX) break;
  }
  return tags;
}

export function normalizeNote(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const title = String(raw.title ?? '').trim().slice(0, NOTE_MAX_TITLE);
  const content = String(raw.content ?? '')
    .replace(/\r\n?/g, '\n')
    .slice(0, NOTE_MAX_CONTENT);
  if (!title && !content.trim()) return null;
  const createdAt = Number.isFinite(Number(raw.createdAt)) ? Number(raw.createdAt) : Date.now();
  const updatedAt = Number.isFinite(Number(raw.updatedAt))
    ? Number(raw.updatedAt)
    : createdAt;
  return {
    id: typeof raw.id === 'string' && raw.id ? raw.id.slice(0, 80) : uid('n'),
    title: title || '未命名笔记',
    content,
    collection: String(raw.collection ?? '').trim().slice(0, 40),
    projectId: typeof raw.projectId === 'string' ? raw.projectId.trim().slice(0, 80) : '',
    tags: normalizeNoteTags(raw.tags),
    attachments: (Array.isArray(raw.attachments) ? raw.attachments : [])
      .map(normalizeAttachment)
      .filter(Boolean)
      .slice(0, NOTE_ATTACHMENT_MAX),
    pinned: Boolean(raw.pinned),
    createdAt,
    updatedAt: Math.max(updatedAt, createdAt),
  };
}

export function normalizeAttachment(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const id = typeof raw.id === 'string' ? raw.id.trim().slice(0, 80) : '';
  if (!id) return null;
  const type = String(raw.type ?? '').trim().slice(0, 100) || 'application/octet-stream';
  const size = Number(raw.size);
  return {
    id,
    name: String(raw.name ?? '').trim().slice(0, 120) || '未命名文件',
    type,
    size: Number.isFinite(size) && size > 0 ? Math.round(size) : 0,
    kind: /^image\//i.test(type) ? 'image' : 'file',
    createdAt: Number.isFinite(Number(raw.createdAt)) ? Number(raw.createdAt) : Date.now(),
  };
}

export function noteCollection(note) {
  return note?.collection || NOTE_COLLECTION_FALLBACK;
}

export function noteWordCount(note) {
  return String(note?.content ?? '').replace(/\s+/g, '').length;
}

export function noteExcerpt(note, max = 140) {
  const text = String(note?.content ?? '')
    .replace(/```[\s\S]*?```/g, ' ')
    .replace(/!\[[^\]]*\]\([^)]*\)/g, ' ')
    .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    .replace(/^#{1,6}\s+/gm, '')
    .replace(/^\s*(?:[-*+]|\d+\.)\s+/gm, '')
    .replace(/^>\s?/gm, '')
    .replace(/[*_~`]/g, '')
    .replace(/\s+/g, ' ')
    .trim();
  return text.length > max ? `${text.slice(0, max).trimEnd()}…` : text;
}

function countBy(items, keyOf) {
  const counts = new Map();
  for (const item of items) {
    const key = keyOf(item);
    if (!key) continue;
    counts.set(key, (counts.get(key) || 0) + 1);
  }
  return [...counts.entries()]
    .map(([name, count]) => ({ name, count }))
    .sort((a, b) => b.count - a.count || a.name.localeCompare(b.name, 'zh'));
}

export function noteCollectionList(notes) {
  return countBy(Array.isArray(notes) ? notes : [], noteCollection);
}

export function noteTagList(notes) {
  const all = [];
  for (const note of Array.isArray(notes) ? notes : []) {
    for (const tag of note.tags || []) all.push({ tag });
  }
  return countBy(all, (item) => item.tag);
}

export function filterNotes(
  notes,
  { query = '', collection = 'all', tag = '', sort = 'updated', project = 'all' } = {},
) {
  const q = String(query ?? '').trim().toLowerCase();
  const comparators = {
    updated: (a, b) => b.updatedAt - a.updatedAt || b.createdAt - a.createdAt,
    created: (a, b) => b.createdAt - a.createdAt || b.updatedAt - a.updatedAt,
    title: (a, b) => a.title.localeCompare(b.title, 'zh'),
  };
  const compare = comparators[sort] || comparators.updated;
  return (Array.isArray(notes) ? notes : [])
    .filter((note) => collection === 'all' || noteCollection(note) === collection)
    .filter((note) => project === 'all' || (project === 'none' ? !note.projectId : note.projectId === project))
    .filter((note) => !tag || (note.tags || []).includes(tag))
    .filter((note) => {
      if (!q) return true;
      const haystack = `${note.title}\n${note.content}\n${noteCollection(note)}\n${(
        note.tags || []
      )
        .map((tag) => `#${tag}`)
        .join(' ')}`;
      return haystack.toLowerCase().includes(q);
    })
    .sort((a, b) => (b.pinned ? 1 : 0) - (a.pinned ? 1 : 0) || compare(a, b));
}

export function noteStats(notes, now = Date.now()) {
  const list = Array.isArray(notes) ? notes : [];
  const weekAgo = now - 7 * DAY;
  return {
    total: list.length,
    pinned: list.filter((note) => note.pinned).length,
    collections: noteCollectionList(list).length,
    tags: noteTagList(list).length,
    words: list.reduce((total, note) => total + noteWordCount(note), 0),
    recent: list.filter((note) => note.updatedAt >= weekAgo).length,
  };
}

export function normalizeState(raw) {
  const source = raw && typeof raw === 'object' ? raw : {};
  const projects = (Array.isArray(source.projects) ? source.projects : [])
    .map(normalizeProject)
    .filter(Boolean);
  const projectIds = new Set(projects.map((project) => project.id));
  const events = (Array.isArray(source.events) ? source.events : [])
    .map((event) => normalizeEvent(event, projectIds))
    .filter(Boolean);
  const transactions = (Array.isArray(source.transactions) ? source.transactions : [])
    .map((transaction) => normalizeTransaction(transaction, projectIds))
    .filter(Boolean);
  const notes = (Array.isArray(source.notes) ? source.notes : [])
    .map(normalizeNote)
    .filter(Boolean)
    .map((note) => (note.projectId && !projectIds.has(note.projectId) ? { ...note, projectId: '' } : note));
  const settings = {
    monthlyBudget: roundMoney(clampNumber(source.settings?.monthlyBudget, 0, 6500)),
    theme: source.settings?.theme === 'dark' ? 'dark' : 'light',
    defaultReminder:
      source.settings?.defaultReminder === undefined
        ? 15
        : normalizeReminder(source.settings.defaultReminder),
    desktopNotify: source.settings?.desktopNotify !== false,
    reminderSound: source.settings?.reminderSound !== false,
    weather: normalizePlace(source.settings?.weather),
    ai: normalizeAiSettings(source.settings?.ai),
  };
  return ensureSyncState({
    version: 1,
    settings,
    projects,
    events,
    transactions,
    notes,
    sync: source.sync,
  });
}

export function parseImportedState(raw) {
  if (!raw || typeof raw !== 'object') throw new Error('文件内容不是有效的备份数据。');
  if (!Array.isArray(raw.projects) || !Array.isArray(raw.events) || !Array.isArray(raw.transactions)) {
    throw new Error('备份缺少项目、日程或账目数据。');
  }
  return normalizeState(raw);
}

export function emptyState(settings = {}) {
  return normalizeState({
    settings: {
      monthlyBudget: settings.monthlyBudget ?? 0,
      theme: settings.theme === 'dark' ? 'dark' : 'light',
      defaultReminder: settings.defaultReminder === undefined ? 15 : settings.defaultReminder,
      desktopNotify: settings.desktopNotify !== false,
      reminderSound: settings.reminderSound !== false,
      weather: normalizePlace(settings.weather),
      ai: normalizeAiSettings(settings.ai),
    },
    projects: [],
    events: [],
    transactions: [],
    notes: [],
  });
}

export function loadState(storage = globalThis.localStorage) {
  try {
    const raw = storage?.getItem(STORE_KEY);
    if (raw) {
      const loaded = normalizeState(JSON.parse(raw));
      lastSyncSnapshot = captureSyncSnapshot(loaded);
      return loaded;
    }
  } catch {
    // Fall back to a fresh sample workspace when stored data is unreadable.
  }
  const seeded = seedState(new Date());
  lastSyncSnapshot = captureSyncSnapshot(seeded);
  return seeded;
}

function writeStoredState(state, storage) {
  try {
    storage?.setItem(STORE_KEY, JSON.stringify(state));
    return true;
  } catch {
    return false;
  }
}

// 保存前对比上次快照，自动维护每条记录的修订号与删除墓碑，供多端合并使用。
export function saveState(state, storage = globalThis.localStorage) {
  const snapshot = stampStateChanges(state, lastSyncSnapshot, Date.now());
  const ok = writeStoredState(state, storage);
  if (ok) lastSyncSnapshot = snapshot;
  return ok;
}

// 应用云端合并结果后调用：直接落盘并重置基线，不把云端变更当成本机新改动。
export function adoptState(state, storage = globalThis.localStorage) {
  ensureSyncState(state);
  const ok = writeStoredState(state, storage);
  if (ok) lastSyncSnapshot = captureSyncSnapshot(state);
  return ok;
}

function compareEvents(a, b) {
  if (a.allDay !== b.allDay) return a.allDay ? -1 : 1;
  const time = (a.start || '').localeCompare(b.start || '');
  if (time !== 0) return time;
  return a.title.localeCompare(b.title, 'zh');
}

export function eventsOn(state, date) {
  return state.events.filter((event) => event.date === date).sort(compareEvents);
}

function scheduleItemFromEvent(event) {
  return {
    ...event,
    kind: 'event',
    eventId: event.id,
    taskId: null,
  };
}

function scheduleItemFromTask(project, task, date) {
  const createdAt = Number.isFinite(Number(project.createdAt)) ? Number(project.createdAt) : 0;
  return {
    kind: 'task',
    id: `task:${project.id}:${task.id}`,
    date,
    title: task.title,
    allDay: true,
    start: '00:00',
    end: '23:59',
    reminder: null,
    projectId: project.id,
    note: '',
    done: Boolean(task.done),
    completedAt: Number.isFinite(Number(task.completedAt)) && Number(task.completedAt) > 0
      ? Number(task.completedAt)
      : null,
    createdAt,
    eventId: null,
    taskId: task.id,
  };
}

function scheduleGroup(item) {
  if (item.kind === 'task') return 1;
  return item.allDay ? 0 : 2;
}

function compareScheduleItems(a, b) {
  const group = scheduleGroup(a) - scheduleGroup(b);
  if (group !== 0) return group;
  if (scheduleGroup(a) === 2) {
    const time = (a.start || '').localeCompare(b.start || '');
    if (time !== 0) return time;
    const title = a.title.localeCompare(b.title, 'zh');
    if (title !== 0) return title;
    return (a.id || '').localeCompare(b.id || '');
  }
  const title = a.title.localeCompare(b.title, 'zh');
  if (title !== 0) return title;
  return (a.id || '').localeCompare(b.id || '');
}

/**
 * Derive one day's agenda from events and dated project tasks.
 * Tasks are never copied into state.events: each dated task appears once for
 * every day in its inclusive [startDate, endDate] range, so edits to the task
 * or its project are reflected immediately on every client.
 */
export function scheduleOn(state, date) {
  const events = (Array.isArray(state?.events) ? state.events : [])
    .filter((event) => event?.date === date)
    .map(scheduleItemFromEvent);
  const tasks = [];
  for (const project of Array.isArray(state?.projects) ? state.projects : []) {
    for (const task of Array.isArray(project?.tasks) ? project.tasks : []) {
      const bounds = taskDateBounds(task);
      if (!bounds || date < bounds.start || date > bounds.end) continue;
      tasks.push(scheduleItemFromTask(project, task, date));
    }
  }
  return [...events, ...tasks].sort(compareScheduleItems);
}

export function transactionsOn(state, date) {
  return state.transactions
    .filter((transaction) => transaction.date === date)
    .sort((a, b) => b.createdAt - a.createdAt);
}

export function monthTransactions(state, key) {
  return state.transactions.filter((transaction) => transaction.date.slice(0, 7) === key);
}

export function sumTransactions(transactions, type) {
  return roundMoney(
    transactions
      .filter((transaction) => transaction.type === type)
      .reduce((sum, transaction) => sum + transaction.amount, 0),
  );
}

export function categoryTotals(transactions, type = 'expense') {
  const totals = new Map();
  for (const transaction of transactions) {
    if (transaction.type !== type) continue;
    totals.set(transaction.category, (totals.get(transaction.category) || 0) + transaction.amount);
  }
  return [...totals.entries()]
    .map(([category, total]) => ({ category, total: roundMoney(total) }))
    .sort((a, b) => b.total - a.total);
}

export function budgetSummary(state, key) {
  const transactions = monthTransactions(state, key);
  const income = sumTransactions(transactions, 'income');
  const expense = sumTransactions(transactions, 'expense');
  const budget = roundMoney(state.settings.monthlyBudget || 0);
  const percent = budget > 0 ? (expense / budget) * 100 : 0;
  return {
    income,
    expense,
    balance: roundMoney(income - expense),
    budget,
    percent,
    remaining: roundMoney(budget - expense),
    transactions,
  };
}

export function projectProgress(project) {
  if (project.status === 'done') return 1;
  if (!project.tasks.length) return 0;
  return project.tasks.filter((task) => task.done).length / project.tasks.length;
}

export function projectStats(state, project, today = todayStr()) {
  const linkedEvents = state.events.filter((event) => event.projectId === project.id);
  const linkedTransactions = state.transactions.filter(
    (transaction) => transaction.projectId === project.id,
  );
  const spent = roundMoney(sumTransactions(linkedTransactions, 'expense'));
  const income = roundMoney(sumTransactions(linkedTransactions, 'income'));
  const taskDone = project.tasks.filter((task) => task.done).length;
  const taskTotal = project.tasks.length;
  const progress = projectProgress(project);
  const budget = roundMoney(project.budget || 0);
  const daysLeft = diffDays(today, project.endDate);
  return {
    spent,
    income,
    budget,
    budgetPercent: budget > 0 ? (spent / budget) * 100 : 0,
    overBudget: budget > 0 && spent > budget,
    taskDone,
    taskTotal,
    progress,
    eventsCount: linkedEvents.length,
    txCount: linkedTransactions.length,
    daysLeft,
    overdue: project.status !== 'done' && daysLeft < 0,
  };
}

export function weeklySpend(state, endDateStr, days = 7) {
  const end = endDateStr || todayStr();
  return Array.from({ length: days }, (_, index) => {
    const date = addDays(end, index - (days - 1));
    const total = roundMoney(
      state.transactions
        .filter((transaction) => transaction.type === 'expense' && transaction.date === date)
        .reduce((sum, transaction) => sum + transaction.amount, 0),
    );
    return { date, total };
  });
}

export function projectOrder(project) {
  return { active: 0, paused: 1, done: 2 }[project.status] ?? 0;
}

export function seedState(now = new Date()) {
  const today = toDateStr(now);
  const year = Number(today.slice(0, 4));
  const month = Number(today.slice(5, 7));
  const day = Number(today.slice(8, 10));
  const daysInMonth = new Date(Date.UTC(year, month, 0)).getUTCDate();
  const currentDay = (target) =>
    `${year}-${pad2(month)}-${pad2(Math.min(daysInMonth, Math.max(1, target)))}`;
  const back = (days) => currentDay(day - days);
  const base = now.getTime();

  const projectSeeds = [
    {
      name: '作品集改版',
      description: '整理案例、重写介绍页，月底前完成新版上线。',
      color: PROJECT_COLORS[0],
      status: 'active',
      budget: 4500,
      startDate: addDays(today, -8),
      endDate: addDays(today, 18),
      tasks: [
        ['梳理个人介绍文案', true, -8, -7],
        ['收集 3 个代表项目', true, -6, -4],
        ['重写首页信息结构', false, 2, 5],
        ['优化项目详情页', false, 6, 10],
        ['移动端适配与检查', false, 11, 15],
      ],
    },
    {
      name: '冬日京都旅行',
      description: '五天四晚的慢旅行：住宿、签证、路线和预算一次理清。',
      color: PROJECT_COLORS[1],
      status: 'active',
      budget: 12000,
      startDate: addDays(today, -12),
      endDate: addDays(today, 30),
      tasks: [
        ['确定旅行日期与预算', true, -12, -10],
        ['预订京都住宿', true, -9, -7],
        ['整理签证申请材料', false, -2, 2],
        ['购买旅行保险', false, 3, 6],
        ['制作每日行程清单', false, 10, 14],
      ],
    },
    {
      name: '半程马拉松计划',
      description: '十二周训练周期，目标是在春天完成第一场半马。',
      color: PROJECT_COLORS[2],
      status: 'paused',
      budget: 1600,
      startDate: addDays(today, -5),
      endDate: addDays(today, 45),
      tasks: [
        ['选择训练计划', true, -5, -4],
        ['购置合适的跑鞋', false, -2, 1],
        ['完成 12 次轻松跑', false, 2, 25],
        ['尝试一次 10 公里', false, 26, 32],
      ],
    },
    {
      name: '书房焕新',
      description: '把杂物清出去，留一个能安静阅读和工作的角落。',
      color: PROJECT_COLORS[3],
      status: 'done',
      budget: 3000,
      startDate: addDays(today, -30),
      endDate: addDays(today, -3),
      tasks: [
        ['清空旧书桌', true, -30, -27],
        ['安装墙面置物架', true, -24, -20],
        ['整理线材与抽屉', true, -15, -12],
        ['更换护眼台灯', true, -8, -4],
      ],
    },
  ];

  const projects = projectSeeds.map((seed, index) => ({
    id: uid('p'),
    name: seed.name,
    description: seed.description,
    color: seed.color,
    status: seed.status,
    budget: seed.budget,
    startDate: seed.startDate,
    endDate: seed.endDate,
    tasks: seed.tasks.map(([title, done, startOffset, endOffset]) => ({
      id: uid('task'),
      title,
      done,
      startDate: addDays(today, startOffset),
      endDate: addDays(today, endOffset),
    })),
    createdAt: base - (projectSeeds.length - index) * 86_400_000,
  }));

  const [portfolio, trip, running, study] = projects;
  const eventSeeds = [
    [today, '09:30', '10:15', '晨间复盘与今日规划', null, '回看本周重点，列出三件要事。', true],
    [today, '16:00', '17:00', '作品集首页评审', portfolio.id, '重点确认首屏信息和作品排序。', false],
    [today, '19:30', '20:15', '5 公里轻松跑', running.id, '保持轻松配速，跑完记得拉伸。', false],
    [addDays(today, 1), '10:00', '11:00', '整理签证申请材料', trip.id, '护照、照片、行程单和在职证明。', false],
    [addDays(today, 2), '15:00', '16:00', '机票比价与预订', trip.id, '对比直飞和转机方案，优先看退改政策。', false],
    [addDays(today, 3), '09:00', '11:30', '作品集内页排版', portfolio.id, '先完成两个核心项目的详情页。', false],
    [addDays(today, 5), '00:00', '23:59', '京都旅行签证递签', trip.id, '出发前检查材料是否齐全。', false, true],
    [addDays(today, 7), '19:00', '20:00', '和朋友通电话', null, '聊聊近况，也确认一下春节安排。', false],
    [addDays(today, -1), '18:30', '19:30', '超市采购与备餐', study.id, '补充一周的早餐和水果。', true],
    [addDays(today, -2), '14:00', '15:00', '旧书桌挂售', study.id, '拍照、量尺寸、写上取货方式。', true],
  ];

  const events = eventSeeds.map(([date, start, end, title, projectId, note, done, allDay = false], index) => ({
    id: uid('e'),
    title,
    date,
    start,
    end,
    allDay,
    projectId,
    note,
    done,
    reminder: 15,
    createdAt: base - index * 60_000,
  }));

  const transactionSeeds = [
    ['expense', 32.5, '餐饮', back(0), '午餐 · 牛肉面', null],
    ['expense', 6, '交通', back(0), '地铁通勤', null],
    ['expense', 268, '购物', back(1), '跑鞋折扣', running.id],
    ['expense', 48, '餐饮', back(2), '周末早午餐', null],
    ['expense', 89, '学习', back(3), '设计类电子书', portfolio.id],
    ['expense', 1800, '居住', back(4), '本月房租', null],
    ['expense', 1200, '其他', back(5), '京都住宿定金', trip.id],
    ['expense', 42, '交通', back(7), '机场快线', null],
    ['expense', 126, '餐饮', back(8), '朋友聚餐', null],
    ['expense', 68, '娱乐', back(10), '电影票', null],
    ['expense', 45, '购物', back(12), '桌面收纳盒', study.id],
    ['expense', 199, '学习', back(14), '作品集模板', portfolio.id],
    ['income', 18500, '工资', currentDay(Math.min(day, 5)), '上月工资', null],
    ['income', 1200, '兼职', currentDay(Math.max(1, day - 8)), 'Logo 设计尾款', portfolio.id],
    ['income', 86.4, '理财', currentDay(Math.max(1, day - 3)), '货币基金收益', null],
  ];

  const transactions = transactionSeeds.map(
    ([type, amount, category, date, note, projectId], index) => ({
      id: uid('t'),
      type,
      amount,
      category,
      projectId,
      date,
      note,
      attachments: [],
      createdAt: base - index * 60_000,
    }),
  );

  const noteSeeds = [
    {
      title: '每周复盘模板',
      collection: '工作方法',
      tags: ['复盘', '模板'],
      pinned: true,
      content: `## 这周做成了什么

- 完成了 3 件原计划里的事
- 记下每件事的产出，而不是忙碌感

## 卡在哪里

> 把「没做完」写清楚：是没时间、没想清楚，还是等别人回复？

## 下周只做三件事

1. 最重要的一件
2. 推进一件长期事项
3. 留一件给自己`,
    },
    {
      title: '界面排版检查清单',
      collection: '设计笔记',
      tags: ['设计', '清单'],
      pinned: false,
      content: `## 发布前逐条过一遍

- 一屏里只有一个主操作
- 数字用等宽字体，表格列不跳动
- 空状态要有下一步动作，而不只是「暂无数据」
- 标题层级用字号和字重区分，不靠装饰

## 间距

- 页面外边距 24px 起，卡片内边距 20px
- 同一组控件内间距一致，组与组之间留出明显空档`,
    },
    {
      title: '《设计中的设计》摘录',
      collection: '读书摘录',
      tags: ['读书', '设计'],
      pinned: false,
      content: `> 设计不是一种技能，而是捕捉事物本质的感觉能力和洞察能力。

几个印象深的点：

1. 把已知的事物陌生化，再重新设计
2. 留白不是空，是让对方参与
3. 技术到位之后，判断力才是分水岭

**下一步**：把书中「日常用品再设计」的思路用到当前的首页改版。`,
    },
    {
      title: '京都四天路线草稿',
      collection: '生活灵感',
      tags: ['旅行', '京都'],
      pinned: false,
      content: `## 第一天 · 东山

- 上午：清水寺，早去避开人流
- 下午：二年坂、三年坂慢慢走
- 晚上：先斗町附近找一家小店

## 第二天 · 岚山

1. 竹林小径
2. 天龙寺
3. 保津川边坐一会儿

\`\`\`
出发前检查：护照、转换插头、IC 卡、雨伞
\`\`\``,
    },
  ];

  const notes = noteSeeds.map((seed, index) => ({
    id: uid('n'),
    title: seed.title,
    content: seed.content,
    collection: seed.collection,
    tags: seed.tags,
    projectId: '',
    attachments: [],
    pinned: seed.pinned,
    createdAt: base - (index + 2) * DAY - index * 3_600_000,
    updatedAt: base - index * 21_600_000,
  }));

  return {
    version: 1,
    settings: {
      monthlyBudget: 6500,
      theme: 'light',
      defaultReminder: 15,
      desktopNotify: true,
      reminderSound: true,
      weather: null,
      ai: normalizeAiSettings(null),
    },
    projects,
    events,
    transactions,
    notes,
  };
}
