// 数据规范化与统计查询：逐行对照 Web 端 src/model.js。
// 所有函数只做纯计算，不修改入参（除 ensureSyncState 对传入 state.sync 的就地补全外）。

import {
  AppState,
  Attachment,
  AiSettings,
  EventItem,
  NOTE_ATTACHMENT_MAX,
  NOTE_COLLECTION_FALLBACK,
  NOTE_MAX_CONTENT,
  NOTE_MAX_TITLE,
  NOTE_TAG_MAX,
  Note,
  Place,
  PROJECT_COLORS,
  PROJECT_LOCATION_MAX_ADDRESS,
  PROJECT_STATUS_DONE,
  Project,
  ProjectLocation,
  SCHEDULE_KIND_EVENT,
  SCHEDULE_KIND_TASK,
  ScheduleItem,
  Settings,
  Task,
  TRANSACTION_ATTACHMENT_MAX,
  Transaction,
} from './Models';
import {
  addDays,
  addMinutesToTime,
  diffDays,
  isValidDate,
  isValidTime,
  normalizeReminder,
  roundMoney,
  todayStr,
  uid,
} from './DateUtils';
import {
  arr,
  asBool,
  asNumberOrNaN,
  asRecord,
  asString,
  parseJsonObject,
  rec,
  stringify,
} from './Json';
import { ensureSyncState } from './SyncMerge';
import { DateRange } from './Gantt';

const DAY: number = 24 * 60 * 60 * 1000;
const PROJECT_STATUSES: string[] = ['active', 'paused', 'done'];

/* ---------- 基础小工具 ---------- */

function clampNumber(value: Object | null | undefined, min: number, fallback: number): number {
  const numeric: number = asNumberOrNaN(value);
  if (!Number.isFinite(numeric)) {
    return fallback;
  }
  return Math.max(min, numeric);
}

// 时间戳字段：有限数字且 > 0 才接受，否则 null
function positiveTimeOrNull(value: Object | null | undefined): number | null {
  const numeric: number = asNumberOrNaN(value);
  if (Number.isFinite(numeric) && numeric > 0) {
    return numeric;
  }
  return null;
}

// 时间戳字段：有限数字则取之，否则用 fallback
function finiteOr(value: Object | null | undefined, fallback: number): number {
  const numeric: number = asNumberOrNaN(value);
  return Number.isFinite(numeric) ? numeric : fallback;
}

// 提醒分钟数（允许 null / 空串 / 非法值 → null）
function reminderValue(value: Object | null | undefined): number | null {
  if (value === null || value === undefined) {
    return null;
  }
  if (typeof value === 'string' && (value as string).trim() === '') {
    return null;
  }
  return normalizeReminder(asNumberOrNaN(value));
}

// 校验 #RRGGBB 颜色
function isHexColor(value: string): boolean {
  if (value.length !== 7 || value.charAt(0) !== '#') {
    return false;
  }
  for (let i = 1; i < 7; i++) {
    const code: number = value.charCodeAt(i);
    const isDigit: boolean = code >= 48 && code <= 57;
    const isLower: boolean = code >= 97 && code <= 102;
    const isUpper: boolean = code >= 65 && code <= 70;
    if (!isDigit && !isLower && !isUpper) {
      return false;
    }
  }
  return true;
}

function trimTo(text: string, max: number): string {
  const trimmed: string = text.trim();
  return trimmed.length > max ? trimmed.slice(0, max) : trimmed;
}

/* ---------- 设置子结构 ---------- */

// 天气地点：坐标必须合法；name 为空时回退「当前位置」；auto 仅在显式 true 时为真
export function normalizePlace(raw: Record<string, Object> | null): Place | null {
  if (raw === null) {
    return null;
  }
  const latitude: number = asNumberOrNaN(raw['latitude']);
  const longitude: number = asNumberOrNaN(raw['longitude']);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    return null;
  }
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return null;
  }
  const nameRaw: string = trimTo(asString(raw['name'], ''), 40);
  const name: string = nameRaw.length > 0 ? nameRaw : '当前位置';
  const autoRaw: Object | undefined = raw['auto'];
  const auto: boolean = typeof autoRaw === 'boolean' && (autoRaw as boolean);
  return {
    name: name,
    latitude: latitude,
    longitude: longitude,
    auto: auto,
  };
}

// AI 配置：baseUrl 必须 http(s) 开头，去掉结尾斜杠；空配置回退到占位默认值（Web 语义为空串）
export function normalizeAiSettings(raw: Record<string, Object> | null): AiSettings {
  const source: Record<string, Object> = raw !== null ? raw : {};
  let baseUrl: string = trimTo(asString(source['baseUrl'], ''), 300);
  if (baseUrl.length > 0) {
    const lower: string = baseUrl.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      baseUrl = '';
    }
  }
  while (baseUrl.endsWith('/')) {
    baseUrl = baseUrl.slice(0, baseUrl.length - 1);
  }
  return {
    baseUrl: baseUrl,
    model: trimTo(asString(source['model'], ''), 80),
    apiKey: trimTo(asString(source['apiKey'], ''), 300),
  };
}

/* ---------- 项目 / 任务 ---------- */

// 项目地点：经纬度支持数字或数字字符串；capturedAt 为毫秒时间戳（0 表示未知）
export function normalizeProjectLocation(raw: Record<string, Object> | null): ProjectLocation | null {
  if (raw === null) {
    return null;
  }
  const latitude: number = asNumberOrNaN(raw['latitude']);
  const longitude: number = asNumberOrNaN(raw['longitude']);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    return null;
  }
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return null;
  }
  const capturedRaw: number = asNumberOrNaN(raw['capturedAt']);
  const capturedAt: number = Number.isFinite(capturedRaw) && capturedRaw > 0 ? Math.round(capturedRaw) : 0;
  return {
    latitude: latitude,
    longitude: longitude,
    address: trimTo(asString(raw['address'], ''), PROJECT_LOCATION_MAX_ADDRESS),
    capturedAt: capturedAt,
  };
}

// 任务：标题必填；起止日期成对补齐且 end >= start
export function normalizeTask(raw: Record<string, Object> | null): Task | null {
  if (raw === null) {
    return null;
  }
  const title: string = trimTo(asString(raw['title'], ''), 80);
  if (title.length === 0) {
    return null;
  }
  const startRaw: string = asString(raw['startDate'], '');
  const endRaw: string = asString(raw['endDate'], '');
  let startDate: string | null = isValidDate(startRaw) ? startRaw : null;
  let endDate: string | null = isValidDate(endRaw) ? endRaw : null;
  if (startDate !== null && endDate === null) {
    endDate = startDate;
  }
  if (startDate === null && endDate !== null) {
    startDate = endDate;
  }
  if (startDate !== null && endDate !== null && endDate < startDate) {
    endDate = startDate;
  }
  const idRaw: string = asString(raw['id'], '');
  const id: string = idRaw.length > 0 ? idRaw.slice(0, 80) : uid('task');
  return {
    id: id,
    title: title,
    done: asBool(raw['done'], false),
    completedAt: positiveTimeOrNull(raw['completedAt']),
    startDate: startDate,
    endDate: endDate,
  };
}

// 项目：名称必填；颜色/状态/预算/日期全部兜底；任务最多 80 条
export function normalizeProject(raw: Record<string, Object> | null): Project | null {
  if (raw === null) {
    return null;
  }
  const name: string = trimTo(asString(raw['name'], ''), 60);
  if (name.length === 0) {
    return null;
  }
  const colorRaw: string = asString(raw['color'], '');
  const color: string = isHexColor(colorRaw) ? colorRaw : PROJECT_COLORS[0];
  const statusRaw: string = asString(raw['status'], '');
  const status: string = PROJECT_STATUSES.includes(statusRaw) ? statusRaw : 'active';
  const startRaw: string = asString(raw['startDate'], '');
  const startDate: string = isValidDate(startRaw) ? startRaw : todayStr();
  const endRaw: string = asString(raw['endDate'], '');
  let endDate: string = isValidDate(endRaw) ? endRaw : addDays(startDate, 30);
  if (diffDays(startDate, endDate) < 0) {
    endDate = startDate;
  }
  const tasks: Task[] = [];
  const rawTasks: Object[] = arr(raw, 'tasks');
  for (let i = 0; i < rawTasks.length && tasks.length < 80; i++) {
    const task: Task | null = normalizeTask(asRecord(rawTasks[i]));
    if (task !== null) {
      tasks.push(task);
    }
  }
  const idRaw: string = asString(raw['id'], '');
  const id: string = idRaw.length > 0 ? idRaw.slice(0, 80) : uid('p');
  return {
    id: id,
    name: name,
    description: trimTo(asString(raw['description'], ''), 300),
    color: color,
    status: status,
    budget: roundMoney(clampNumber(raw['budget'], 0, 0)),
    startDate: startDate,
    endDate: endDate,
    tasks: tasks,
    createdAt: finiteOr(raw['createdAt'], Date.now()),
    location: normalizeProjectLocation(rec(raw, 'location')),
  };
}

/* ---------- 日程 ---------- */

// 日程：标题与合法日期必填；全天固定 00:00–23:59；非全天结束不晚于开始时顺延 1 小时
export function normalizeEvent(raw: Record<string, Object> | null, validProjectIds: Set<string>): EventItem | null {
  if (raw === null) {
    return null;
  }
  const title: string = trimTo(asString(raw['title'], ''), 80);
  const dateRaw: string = asString(raw['date'], '');
  if (title.length === 0 || !isValidDate(dateRaw)) {
    return null;
  }
  const allDay: boolean = asBool(raw['allDay'], false);
  const startRaw: string = asString(raw['start'], '');
  const endRaw: string = asString(raw['end'], '');
  let start: string = isValidTime(startRaw) ? startRaw : '09:00';
  let end: string = isValidTime(endRaw) ? endRaw : '10:00';
  if (allDay) {
    start = '00:00';
    end = '23:59';
  } else if (end <= start) {
    end = start === '23:59' ? '23:59' : addMinutesToTime(start, 60);
  }
  const projectRaw: string = asString(raw['projectId'], '');
  const projectId: string | null = projectRaw.length > 0 && validProjectIds.has(projectRaw) ? projectRaw : null;
  const idRaw: string = asString(raw['id'], '');
  const id: string = idRaw.length > 0 ? idRaw.slice(0, 80) : uid('e');
  return {
    id: id,
    title: title,
    date: dateRaw,
    start: start,
    end: end,
    allDay: allDay,
    reminder: reminderValue(raw['reminder']),
    projectId: projectId,
    note: trimTo(asString(raw['note'], ''), 600),
    done: asBool(raw['done'], false),
    completedAt: positiveTimeOrNull(raw['completedAt']),
    createdAt: finiteOr(raw['createdAt'], Date.now()),
  };
}

/* ---------- 账目 ---------- */

// 账目：类型必须 income / expense，金额 > 0，日期合法；分类不在白名单时归入「其他」
export function normalizeTransaction(
  raw: Record<string, Object> | null,
  validProjectIds: Set<string>,
): Transaction | null {
  if (raw === null) {
    return null;
  }
  const typeRaw: string = asString(raw['type'], '');
  let type: string;
  if (typeRaw === 'income') {
    type = 'income';
  } else if (typeRaw === 'expense') {
    type = 'expense';
  } else {
    return null;
  }
  const amount: number = roundMoney(asNumberOrNaN(raw['amount']));
  if (!Number.isFinite(amount) || amount <= 0) {
    return null;
  }
  const dateRaw: string = asString(raw['date'], '');
  if (!isValidDate(dateRaw)) {
    return null;
  }
  const allowed: string[] = type === 'income'
    ? ['工资', '奖金', '理财', '兼职', '其他收入']
    : ['餐饮', '交通', '居住', '购物', '娱乐', '医疗', '学习', '其他'];
  const categoryRaw: string = asString(raw['category'], '');
  const category: string = allowed.includes(categoryRaw) ? categoryRaw : allowed[allowed.length - 1];
  const projectRaw: string = asString(raw['projectId'], '');
  const projectId: string | null = projectRaw.length > 0 && validProjectIds.has(projectRaw) ? projectRaw : null;
  const idRaw: string = asString(raw['id'], '');
  const id: string = idRaw.length > 0 ? idRaw.slice(0, 80) : uid('t');
  const attachments: Attachment[] = [];
  const rawAttachments: Object[] = arr(raw, 'attachments');
  for (let i = 0; i < rawAttachments.length && attachments.length < TRANSACTION_ATTACHMENT_MAX; i++) {
    const attachment: Attachment | null = normalizeAttachment(asRecord(rawAttachments[i]));
    if (attachment !== null) {
      attachments.push(attachment);
    }
  }
  return {
    id: id,
    type: type,
    amount: amount,
    category: category,
    date: dateRaw,
    projectId: projectId,
    tags: normalizeNoteTags(raw['tags']),
    note: trimTo(asString(raw['note'], ''), 200),
    attachments: attachments,
    createdAt: finiteOr(raw['createdAt'], Date.now()),
  };
}

/* ---------- 笔记 ---------- */

// 标签：数组或空白/逗号分隔的字符串；去掉前导 #，去重（忽略大小写），最多 8 个
export function normalizeNoteTags(value: Object | null | undefined): string[] {
  let raw: Object[];
  if (Array.isArray(value)) {
    raw = value as Object[];
  } else {
    const text: string = value === null || value === undefined ? '' : asString(value, '');
    raw = text.split(new RegExp('[\\s,，;；]+'));
  }
  const tags: string[] = [];
  for (let i = 0; i < raw.length; i++) {
    let tag: string = asString(raw[i], '').trim();
    while (tag.startsWith('#')) {
      tag = tag.slice(1);
    }
    tag = tag.trim();
    if (tag.length > 24) {
      tag = tag.slice(0, 24);
    }
    if (tag.length === 0) {
      continue;
    }
    let duplicate: boolean = false;
    for (let j = 0; j < tags.length; j++) {
      if (tags[j].toLowerCase() === tag.toLowerCase()) {
        duplicate = true;
        break;
      }
    }
    if (duplicate) {
      continue;
    }
    tags.push(tag);
    if (tags.length >= NOTE_TAG_MAX) {
      break;
    }
  }
  return tags;
}

// 附件：id 必填；图片按 MIME 判断；大小取整
export function normalizeAttachment(raw: Record<string, Object> | null): Attachment | null {
  if (raw === null) {
    return null;
  }
  const id: string = trimTo(asString(raw['id'], ''), 80);
  if (id.length === 0) {
    return null;
  }
  let type: string = trimTo(asString(raw['type'], ''), 100);
  if (type.length === 0) {
    type = 'application/octet-stream';
  }
  const sizeRaw: number = asNumberOrNaN(raw['size']);
  const size: number = Number.isFinite(sizeRaw) && sizeRaw > 0 ? Math.round(sizeRaw) : 0;
  const nameRaw: string = trimTo(asString(raw['name'], ''), 120);
  const name: string = nameRaw.length > 0 ? nameRaw : '未命名文件';
  return {
    id: id,
    type: type,
    name: name,
    size: size,
    kind: type.toLowerCase().startsWith('image/') ? 'image' : 'file',
    createdAt: finiteOr(raw['createdAt'], Date.now()),
  };
}

// 笔记：标题与正文同时为空则丢弃；标题为空回退「未命名笔记」；正文统一换行
export function normalizeNote(raw: Record<string, Object> | null): Note | null {
  if (raw === null) {
    return null;
  }
  const titleRaw: string = trimTo(asString(raw['title'], ''), NOTE_MAX_TITLE);
  let content: string = asString(raw['content'], '').replace(/\r\n?/g, '\n');
  if (content.length > NOTE_MAX_CONTENT) {
    content = content.slice(0, NOTE_MAX_CONTENT);
  }
  if (titleRaw.length === 0 && content.trim().length === 0) {
    return null;
  }
  const createdAt: number = finiteOr(raw['createdAt'], Date.now());
  const updatedRaw: number = asNumberOrNaN(raw['updatedAt']);
  const updatedAt: number = Number.isFinite(updatedRaw) ? Math.max(updatedRaw, createdAt) : createdAt;
  const idRaw: string = asString(raw['id'], '');
  const id: string = idRaw.length > 0 ? idRaw.slice(0, 80) : uid('n');
  const projectRaw: Object | undefined = raw['projectId'];
  const projectId: string = typeof projectRaw === 'string' ? trimTo(projectRaw as string, 80) : '';
  const attachments: Attachment[] = [];
  const rawAttachments: Object[] = arr(raw, 'attachments');
  for (let i = 0; i < rawAttachments.length && attachments.length < NOTE_ATTACHMENT_MAX; i++) {
    const attachment: Attachment | null = normalizeAttachment(asRecord(rawAttachments[i]));
    if (attachment !== null) {
      attachments.push(attachment);
    }
  }
  return {
    id: id,
    title: titleRaw.length > 0 ? titleRaw : '未命名笔记',
    content: content,
    collection: trimTo(asString(raw['collection'], ''), 40),
    projectId: projectId,
    tags: normalizeNoteTags(raw['tags']),
    attachments: attachments,
    pinned: asBool(raw['pinned'], false),
    createdAt: createdAt,
    updatedAt: updatedAt,
  };
}

/* ---------- 状态整体规范化 ---------- */

// 把 Object 记录转成 时间戳映射（只保留 key 1–160 字符、有限且 >= 0 的整数）
function numberMap(raw: Record<string, Object> | null, allowZero: boolean): Record<string, number> {
  const out: Record<string, number> = {};
  if (raw === null) {
    return out;
  }
  const keys: string[] = Object.keys(raw);
  for (let i = 0; i < keys.length; i++) {
    const key: string = keys[i];
    if (key.length === 0 || key.length > 160) {
      continue;
    }
    const value: number = asNumberOrNaN(raw[key]);
    if (!Number.isFinite(value) || value < 0) {
      continue;
    }
    if (!allowZero && value === 0) {
      continue;
    }
    out[key] = Math.trunc(value);
  }
  return out;
}

// 规范化整个状态：丢弃非法记录、修正关联 projectId、兜底设置默认值、补全同步元数据
export function normalizeState(raw: Record<string, Object> | null): AppState {
  const source: Record<string, Object> = raw !== null ? raw : {};
  const projects: Project[] = [];
  const rawProjects: Object[] = arr(source, 'projects');
  for (let i = 0; i < rawProjects.length; i++) {
    const project: Project | null = normalizeProject(asRecord(rawProjects[i]));
    if (project !== null) {
      projects.push(project);
    }
  }
  const projectIds: Set<string> = new Set<string>();
  for (let i = 0; i < projects.length; i++) {
    projectIds.add(projects[i].id);
  }
  const events: EventItem[] = [];
  const rawEvents: Object[] = arr(source, 'events');
  for (let i = 0; i < rawEvents.length; i++) {
    const event: EventItem | null = normalizeEvent(asRecord(rawEvents[i]), projectIds);
    if (event !== null) {
      events.push(event);
    }
  }
  const transactions: Transaction[] = [];
  const rawTransactions: Object[] = arr(source, 'transactions');
  for (let i = 0; i < rawTransactions.length; i++) {
    const transaction: Transaction | null = normalizeTransaction(asRecord(rawTransactions[i]), projectIds);
    if (transaction !== null) {
      transactions.push(transaction);
    }
  }
  const notes: Note[] = [];
  const rawNotes: Object[] = arr(source, 'notes');
  for (let i = 0; i < rawNotes.length; i++) {
    const note: Note | null = normalizeNote(asRecord(rawNotes[i]));
    if (note !== null) {
      if (note.projectId.length > 0 && !projectIds.has(note.projectId)) {
        note.projectId = '';
      }
      notes.push(note);
    }
  }
  const rawSettings: Record<string, Object> | null = rec(source, 'settings');
  const settingsSource: Record<string, Object> = rawSettings !== null ? rawSettings : {};
  const defaultReminderRaw: Object | undefined = settingsSource['defaultReminder'];
  const defaultReminder: number | null = defaultReminderRaw === undefined
    ? 15
    : reminderValue(defaultReminderRaw);
  const themeRaw: string = asString(settingsSource['theme'], '');
  const settings: Settings = {
    monthlyBudget: roundMoney(clampNumber(settingsSource['monthlyBudget'], 0, 6500)),
    theme: themeRaw === 'dark' ? 'dark' : 'light',
    defaultReminder: defaultReminder,
    desktopNotify: settingsSource['desktopNotify'] !== false,
    reminderSound: settingsSource['reminderSound'] !== false,
    weather: normalizePlace(rec(settingsSource, 'weather')),
    ai: normalizeAiSettings(rec(settingsSource, 'ai')),
  };
  const rawSync: Record<string, Object> | null = rec(source, 'sync');
  const syncSource: Record<string, Object> = rawSync !== null ? rawSync : {};
  const syncUpdated: number = asNumberOrNaN(syncSource['settingsUpdatedAt']);
  const state: AppState = {
    version: 1,
    settings: settings,
    projects: projects,
    events: events,
    transactions: transactions,
    notes: notes,
    sync: {
      revisions: numberMap(rec(syncSource, 'revisions'), true),
      tombstones: numberMap(rec(syncSource, 'tombstones'), false),
      settingsUpdatedAt: Number.isFinite(syncUpdated) ? Math.max(0, Math.trunc(syncUpdated)) : 0,
    },
  };
  ensureSyncState(state);
  return state;
}

// 空状态：可传入初始设置（对齐 model.js emptyState，缺省字段走默认值）；
// 默认预算 0、浅色主题、默认提前 15 分钟提醒、无天气地点、AI 配置为空。
export function emptyState(settings?: Settings | null): AppState {
  const input: Settings | null = settings === undefined ? null : settings;
  let monthlyBudget: number = 0;
  let theme: string = 'light';
  let defaultReminder: number | null = 15;
  let desktopNotify: boolean = true;
  let reminderSound: boolean = true;
  let weather: Place | null = null;
  let ai: AiSettings = normalizeAiSettings(null);
  if (input !== null) {
    monthlyBudget = roundMoney(clampNumber(input.monthlyBudget, 0, 6500));
    theme = input.theme === 'dark' ? 'dark' : 'light';
    defaultReminder = normalizeReminder(input.defaultReminder);
    desktopNotify = input.desktopNotify !== false;
    reminderSound = input.reminderSound !== false;
    // 已有 Place / AiSettings 对象先转成动态记录，再走统一的校验逻辑
    weather = normalizePlace(input.weather === null ? null : parseJsonObject(stringify(input.weather)));
    ai = normalizeAiSettings(parseJsonObject(stringify(input.ai)));
  }
  const state: AppState = {
    version: 1,
    settings: {
      monthlyBudget: monthlyBudget,
      theme: theme,
      defaultReminder: defaultReminder,
      desktopNotify: desktopNotify,
      reminderSound: reminderSound,
      weather: weather,
      ai: ai,
    },
    projects: [],
    events: [],
    transactions: [],
    notes: [],
    sync: {
      revisions: {},
      tombstones: {},
      settingsUpdatedAt: 0,
    },
  };
  ensureSyncState(state);
  return state;
}

/* ---------- 笔记查询 ---------- */

// 笔记所属文集，未设置时归入「未分类」
export function noteCollection(note: Note): string {
  return note.collection.length > 0 ? note.collection : NOTE_COLLECTION_FALLBACK;
}

// 正文字数：去掉所有空白字符后的字符数
export function noteWordCount(note: Note): number {
  let count: number = 0;
  const content: string = note.content;
  for (let i = 0; i < content.length; i++) {
    const ch: string = content.charAt(i);
    if (ch !== ' ' && ch !== '\t' && ch !== '\n' && ch !== '\r' && ch !== '\f' && ch !== '\v' && ch !== '\u00a0' && ch !== '\u3000') {
      count++;
    }
  }
  return count;
}

// 笔记摘要：剥离 Markdown 标记（代码块、图片、链接、标题、列表、引用、强调符号）后截断
export function noteExcerpt(note: Note, max: number = 140): string {
  let text: string = note.content;
  text = text.replace(/```[\s\S]*?```/g, ' ');
  text = text.replace(/!\[[^\]]*\]\([^)]*\)/g, ' ');
  text = text.replace(/\[([^\]]+)\]\([^)]*\)/g, '$1');
  text = text.replace(/^#{1,6}\s+/gm, '');
  text = text.replace(/^\s*(?:[-*+]|\d+\.)\s+/gm, '');
  text = text.replace(/^>\s?/gm, '');
  text = text.replace(/[*_~`]/g, '');
  text = text.replace(/\s+/g, ' ').trim();
  if (text.length > max) {
    return text.slice(0, max).trimEnd() + '…';
  }
  return text;
}

// 计数并按「次数降序、名称升序」排序（对齐 model.js 的 countBy）
class NameCount {
  name: string;
  count: number;

  constructor(name: string, count: number) {
    this.name = name;
    this.count = count;
  }
}

function sortNameCounts(counts: Map<string, number>): NameCount[] {
  const list: NameCount[] = [];
  counts.forEach((count: number, name: string) => {
    list.push(new NameCount(name, count));
  });
  list.sort((a: NameCount, b: NameCount): number => {
    if (b.count !== a.count) {
      return b.count - a.count;
    }
    return a.name.localeCompare(b.name, 'zh');
  });
  return list;
}

// 文集列表：按笔记数降序、名称升序
export function noteCollectionList(notes: Note[]): string[] {
  const counts: Map<string, number> = new Map<string, number>();
  for (let i = 0; i < notes.length; i++) {
    const key: string = noteCollection(notes[i]);
    if (key.length === 0) {
      continue;
    }
    const existing: number | undefined = counts.get(key);
    counts.set(key, (existing === undefined ? 0 : existing) + 1);
  }
  const sorted: NameCount[] = sortNameCounts(counts);
  const out: string[] = [];
  for (let i = 0; i < sorted.length; i++) {
    out.push(sorted[i].name);
  }
  return out;
}

// 标签列表：按使用次数降序、名称升序
export function noteTagList(notes: Note[]): string[] {
  const counts: Map<string, number> = new Map<string, number>();
  for (let i = 0; i < notes.length; i++) {
    const tags: string[] = notes[i].tags;
    for (let j = 0; j < tags.length; j++) {
      const tag: string = tags[j];
      if (tag.length === 0) {
        continue;
      }
      const existing: number | undefined = counts.get(tag);
      counts.set(tag, (existing === undefined ? 0 : existing) + 1);
    }
  }
  const sorted: NameCount[] = sortNameCounts(counts);
  const out: string[] = [];
  for (let i = 0; i < sorted.length; i++) {
    out.push(sorted[i].name);
  }
  return out;
}

export interface NoteStats {
  total: number;
  pinned: number;
  week: number;
}

// 笔记统计：总数、置顶数、最近 7 天更新数
export function noteStats(notes: Note[], now: number = Date.now()): NoteStats {
  const weekAgo: number = now - 7 * DAY;
  let pinned: number = 0;
  let week: number = 0;
  for (let i = 0; i < notes.length; i++) {
    if (notes[i].pinned) {
      pinned++;
    }
    if (notes[i].updatedAt >= weekAgo) {
      week++;
    }
  }
  return {
    total: notes.length,
    pinned: pinned,
    week: week,
  };
}

/* ---------- 日程 / 账目查询 ---------- */

// 某天的日程：全天在前，再按开始时间、标题排序
export function eventsOn(state: AppState, date: string): EventItem[] {
  const list: EventItem[] = [];
  for (let i = 0; i < state.events.length; i++) {
    if (state.events[i].date === date) {
      list.push(state.events[i]);
    }
  }
  list.sort((a: EventItem, b: EventItem): number => {
    if (a.allDay !== b.allDay) {
      return a.allDay ? -1 : 1;
    }
    const time: number = a.start.localeCompare(b.start);
    if (time !== 0) {
      return time;
    }
    return a.title.localeCompare(b.title, 'zh');
  });
  return list;
}

/* ---------- 待办进入日程（派生排期） ---------- */

// 任务的起止范围：两端都无效返回 null；只有一端时按单日处理；结束早于开始时以开始日为准。
function scheduleTaskBounds(task: Task): DateRange | null {
  const start: string = isValidDate(task.startDate) ? (task.startDate as string) : '';
  const end: string = isValidDate(task.endDate) ? (task.endDate as string) : '';
  if (start === '' && end === '') {
    return null;
  }
  const a: string = start !== '' ? start : end;
  const b: string = end !== '' ? end : start;
  const range: DateRange = { start: a, end: b < a ? a : b };
  return range;
}

// 事件 → 日程条目（字段与事件本身一致，不修改原始数据）
function eventToSchedule(ev: EventItem): ScheduleItem {
  return {
    kind: SCHEDULE_KIND_EVENT,
    id: ev.id,
    date: ev.date,
    title: ev.title,
    allDay: ev.allDay,
    start: ev.start,
    end: ev.end,
    reminder: ev.reminder,
    projectId: ev.projectId,
    note: ev.note,
    done: ev.done,
    completedAt: ev.completedAt,
    createdAt: ev.createdAt,
    eventId: ev.id,
    taskId: null,
  };
}

// 任务 → 日程条目（任务恒为全天待办，无提醒；日期取条目所在日）
function taskToSchedule(project: Project, task: Task, date: string): ScheduleItem {
  const createdAt: number = Number.isFinite(project.createdAt) ? project.createdAt : 0;
  return {
    kind: SCHEDULE_KIND_TASK,
    id: `task:${project.id}:${task.id}`,
    date: date,
    title: task.title,
    allDay: true,
    start: '00:00',
    end: '23:59',
    reminder: null,
    projectId: project.id,
    note: '',
    done: task.done,
    completedAt: task.completedAt,
    createdAt: createdAt,
    eventId: null,
    taskId: task.id,
  };
}

// 排序分组：全天事件 0、任务 1、定时事件 2
function scheduleGroupOf(item: ScheduleItem): number {
  if (item.kind === SCHEDULE_KIND_TASK) {
    return 1;
  }
  return item.allDay ? 0 : 2;
}

// 日程排序：先分组；定时事件组内按开始时间，其余（及时间相同的）按标题本地化、再按 id。
function compareScheduleItems(a: ScheduleItem, b: ScheduleItem): number {
  const groupA: number = scheduleGroupOf(a);
  const groupB: number = scheduleGroupOf(b);
  if (groupA !== groupB) {
    return groupA - groupB;
  }
  if (groupA === 2) {
    const time: number = a.start.localeCompare(b.start);
    if (time !== 0) {
      return time;
    }
  }
  const title: number = a.title.localeCompare(b.title, 'zh');
  if (title !== 0) {
    return title;
  }
  return a.id.localeCompare(b.id);
}

// 某天的安排：当天事件 + 当天落在起止区间内的任务（含首尾）。
// 只读派生，不改 state；全天事件在前、任务居中、定时事件在后。
export function scheduleOn(state: AppState, date: string): ScheduleItem[] {
  const list: ScheduleItem[] = [];
  for (let i = 0; i < state.events.length; i++) {
    const ev: EventItem = state.events[i];
    if (ev.date === date) {
      list.push(eventToSchedule(ev));
    }
  }
  for (let i = 0; i < state.projects.length; i++) {
    const project: Project = state.projects[i];
    const tasks: Task[] = project.tasks;
    for (let j = 0; j < tasks.length; j++) {
      const task: Task = tasks[j];
      const bounds: DateRange | null = scheduleTaskBounds(task);
      if (bounds === null || date < bounds.start || date > bounds.end) {
        continue;
      }
      list.push(taskToSchedule(project, task, date));
    }
  }
  list.sort(compareScheduleItems);
  return list;
}

// 今天之后的安排（不含 fromDate）：事件逐条、任务在窗口内按首次出现日只列一次。
// days > 0 时取 (fromDate, fromDate + days] 窗口；days <= 0 时取 fromDate 之后的全部。
// 返回按日期、再按 scheduleOn 的排序结果；不改 state。
export function scheduleUpcoming(state: AppState, fromDate: string, days: number = 7): ScheduleItem[] {
  const list: ScheduleItem[] = [];
  if (!isValidDate(fromDate)) {
    return list;
  }
  const bounded: boolean = days > 0;
  const windowStart: string = addDays(fromDate, 1);
  const windowEnd: string = bounded ? addDays(fromDate, days) : '';

  for (let i = 0; i < state.events.length; i++) {
    const ev: EventItem = state.events[i];
    if (ev.date <= fromDate) {
      continue;
    }
    if (bounded && ev.date > windowEnd) {
      continue;
    }
    list.push(eventToSchedule(ev));
  }
  for (let i = 0; i < state.projects.length; i++) {
    const project: Project = state.projects[i];
    const tasks: Task[] = project.tasks;
    for (let j = 0; j < tasks.length; j++) {
      const task: Task = tasks[j];
      const bounds: DateRange | null = scheduleTaskBounds(task);
      if (bounds === null || bounds.end < windowStart) {
        continue;
      }
      // 首次出现日：项目内区间起点与窗口起点取较晚者
      const first: string = bounds.start > windowStart ? bounds.start : windowStart;
      if (first > bounds.end) {
        continue;
      }
      if (bounded && first > windowEnd) {
        continue;
      }
      list.push(taskToSchedule(project, task, first));
    }
  }
  list.sort((a: ScheduleItem, b: ScheduleItem): number => {
    if (a.date !== b.date) {
      return a.date < b.date ? -1 : 1;
    }
    return compareScheduleItems(a, b);
  });
  return list;
}

// 某天的账目：按创建时间倒序
export function transactionsOn(state: AppState, date: string): Transaction[] {
  const list: Transaction[] = [];
  for (let i = 0; i < state.transactions.length; i++) {
    if (state.transactions[i].date === date) {
      list.push(state.transactions[i]);
    }
  }
  list.sort((a: Transaction, b: Transaction): number => b.createdAt - a.createdAt);
  return list;
}

// 某月（YYYY-MM）的账目
export function monthTransactions(state: AppState, key: string): Transaction[] {
  const list: Transaction[] = [];
  for (let i = 0; i < state.transactions.length; i++) {
    const item: Transaction = state.transactions[i];
    if (item.date.slice(0, 7) === key) {
      list.push(item);
    }
  }
  return list;
}

// 按收支类型汇总金额（四舍五入到分）
export function sumTransactions(items: Transaction[], type: string): number {
  let sum: number = 0;
  for (let i = 0; i < items.length; i++) {
    if (items[i].type === type) {
      sum += items[i].amount;
    }
  }
  return roundMoney(sum);
}

export interface CategoryTotal {
  category: string;
  amount: number;
  share: number;
}

// 分类汇总：按金额降序；share 为占该类型总额的比例（0..1）
export function categoryTotals(items: Transaction[], type: string = 'expense'): CategoryTotal[] {
  const totals: Map<string, number> = new Map<string, number>();
  for (let i = 0; i < items.length; i++) {
    const item: Transaction = items[i];
    if (item.type !== type) {
      continue;
    }
    const existing: number | undefined = totals.get(item.category);
    totals.set(item.category, (existing === undefined ? 0 : existing) + item.amount);
  }
  const list: CategoryTotal[] = [];
  let grand: number = 0;
  totals.forEach((total: number, category: string) => {
    const amount: number = roundMoney(total);
    grand += amount;
    list.push({ category: category, amount: amount, share: 0 });
  });
  for (let i = 0; i < list.length; i++) {
    list[i].share = grand > 0 ? list[i].amount / grand : 0;
  }
  list.sort((a: CategoryTotal, b: CategoryTotal): number => b.amount - a.amount);
  return list;
}

export interface BudgetSummary {
  spent: number;
  budget: number;
  remaining: number;
  ratio: number;
}

// 月度预算：spent 为当月支出；ratio 为已用比例（0..1，未设预算为 0）
export function budgetSummary(state: AppState, key: string): BudgetSummary {
  const transactions: Transaction[] = monthTransactions(state, key);
  const spent: number = sumTransactions(transactions, 'expense');
  const budget: number = roundMoney(state.settings.monthlyBudget > 0 ? state.settings.monthlyBudget : 0);
  const ratio: number = budget > 0 ? spent / budget : 0;
  return {
    spent: spent,
    budget: budget,
    remaining: roundMoney(budget - spent),
    ratio: ratio,
  };
}

/* ---------- 项目统计 ---------- */

// 项目进度（0..1）：已完成状态视为 1；无任务视为 0
export function projectProgress(project: Project): number {
  if (project.status === PROJECT_STATUS_DONE) {
    return 1;
  }
  if (project.tasks.length === 0) {
    return 0;
  }
  let done: number = 0;
  for (let i = 0; i < project.tasks.length; i++) {
    if (project.tasks[i].done) {
      done++;
    }
  }
  return done / project.tasks.length;
}

export interface ProjectStats {
  tasks: number;
  done: number;
  progress: number;
  spent: number;
  budget: number;
  daysLeft: number;
  eventCount: number;
}

// 项目统计：关联支出、任务进度、剩余天数、关联日程数
export function projectStats(state: AppState, project: Project, today: string = todayStr()): ProjectStats {
  const linkedTransactions: Transaction[] = [];
  for (let i = 0; i < state.transactions.length; i++) {
    if (state.transactions[i].projectId === project.id) {
      linkedTransactions.push(state.transactions[i]);
    }
  }
  let eventCount: number = 0;
  for (let i = 0; i < state.events.length; i++) {
    if (state.events[i].projectId === project.id) {
      eventCount++;
    }
  }
  let done: number = 0;
  for (let i = 0; i < project.tasks.length; i++) {
    if (project.tasks[i].done) {
      done++;
    }
  }
  const budget: number = roundMoney(project.budget > 0 ? project.budget : 0);
  return {
    tasks: project.tasks.length,
    done: done,
    progress: projectProgress(project),
    spent: roundMoney(sumTransactions(linkedTransactions, 'expense')),
    budget: budget,
    daysLeft: diffDays(today, project.endDate),
    eventCount: eventCount,
  };
}

// 近 N 天支出合计（含结束日当天，往前推 days-1 天）
export function weeklySpend(state: AppState, endDateStr: string, days: number = 7): number {
  const end: string = endDateStr.length > 0 ? endDateStr : todayStr();
  if (days <= 0) {
    return 0;
  }
  const start: string = addDays(end, -(days - 1));
  let sum: number = 0;
  for (let i = 0; i < state.transactions.length; i++) {
    const item: Transaction = state.transactions[i];
    if (item.type === 'expense' && item.date >= start && item.date <= end) {
      sum += item.amount;
    }
  }
  return roundMoney(sum);
}

// 项目排序权重：进行中 0、暂停 1、已完成 2
export function projectOrder(project: Project): number {
  if (project.status === 'paused') {
    return 1;
  }
  if (project.status === PROJECT_STATUS_DONE) {
    return 2;
  }
  return 0;
}
