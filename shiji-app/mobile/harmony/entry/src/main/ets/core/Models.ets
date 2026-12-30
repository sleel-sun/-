// 核心数据模型与常量。
// 字段与 ARCHITECTURE.md「Models.ets」一节完全一致；常量值对齐 Web 端 src/model.js。

/* ---------- 数据模型 ---------- */

export interface Place {
  name: string;
  latitude: number;
  longitude: number;
  auto: boolean;
}

export interface AiSettings {
  baseUrl: string;
  model: string;
  apiKey: string;
}

export interface Settings {
  monthlyBudget: number;
  theme: string;
  defaultReminder: number | null;
  desktopNotify: boolean;
  reminderSound: boolean;
  weather: Place | null;
  ai: AiSettings;
}

export interface Task {
  id: string;
  title: string;
  done: boolean;
  completedAt: number | null;
  startDate: string | null;
  endDate: string | null;
}

export interface ProjectLocation {
  latitude: number;
  longitude: number;
  address: string;
  capturedAt: number;
}

export interface Project {
  id: string;
  name: string;
  description: string;
  color: string;
  status: string;
  budget: number;
  startDate: string;
  endDate: string;
  tasks: Task[];
  createdAt: number;
  location: ProjectLocation | null;
}

export interface EventItem {
  id: string;
  title: string;
  date: string;
  start: string;
  end: string;
  allDay: boolean;
  reminder: number | null;
  projectId: string | null;
  note: string;
  done: boolean;
  completedAt: number | null;
  createdAt: number;
}

// 日程条目：事件与项目任务合并后的统一视图（只做派生，不落库、不参与同步）
// 字段语义与 Web src/model.js / iOS / Android 的 ScheduleItem 保持一致。
export interface ScheduleItem {
  kind: string; // 'event' | 'task'
  id: string; // event -> event.id；task -> `task:${projectId}:${taskId}`
  date: string; // YYYY-MM-DD，条目所在日
  title: string;
  allDay: boolean; // task 恒为 true
  start: string; // task 恒为 '00:00'
  end: string; // task 恒为 '23:59'
  reminder: number | null; // task 恒为 null
  projectId: string | null;
  note: string; // task 恒为 ''
  done: boolean;
  completedAt: number | null;
  createdAt: number; // event.createdAt；task 用 project.createdAt（无则 0）
  eventId: string | null; // task 为 null
  taskId: string | null; // event 为 null
}

export const SCHEDULE_KIND_EVENT: string = 'event';
export const SCHEDULE_KIND_TASK: string = 'task';

export interface Transaction {
  id: string;
  type: string;
  amount: number;
  category: string;
  date: string;
  projectId: string | null;
  tags: string[];
  note: string;
  attachments: Attachment[];
  createdAt: number;
}

export interface Attachment {
  id: string;
  type: string;
  name: string;
  size: number;
  kind: string;
  createdAt: number;
}

export interface Note {
  id: string;
  title: string;
  content: string;
  collection: string;
  projectId: string;
  tags: string[];
  attachments: Attachment[];
  pinned: boolean;
  createdAt: number;
  updatedAt: number;
}

export interface SyncMeta {
  revisions: Record<string, number>;
  tombstones: Record<string, number>;
  settingsUpdatedAt: number;
}

export interface AppState {
  version: number;
  settings: Settings;
  projects: Project[];
  events: EventItem[];
  transactions: Transaction[];
  notes: Note[];
  sync: SyncMeta;
}

/* ---------- 选项与元信息 ---------- */

export interface ReminderOption {
  value: number | null;
  label: string;
}

export interface StatusOption {
  key: string;
  label: string;
}

export interface CategoryInfo {
  key: string;
  label: string;
  color: string;
  icon: string;
}

/* ---------- 常量 ---------- */

// 项目可选颜色（对齐 model.js PROJECT_COLORS）
export const PROJECT_COLORS: string[] = [
  '#4a7663',
  '#a86045',
  '#4a7288',
  '#4b7f62',
  '#8a6e3a',
  '#776a96',
];

export const PROJECT_STATUS_ACTIVE: string = 'active';
export const PROJECT_STATUS_PAUSED: string = 'paused';
export const PROJECT_STATUS_DONE: string = 'done';

export const PROJECT_STATUS_LIST: StatusOption[] = [
  { key: 'active', label: '进行中' },
  { key: 'paused', label: '已暂停' },
  { key: 'done', label: '已完成' },
];

export const PROJECT_STATUS_LABELS: Record<string, string> = {
  'active': '进行中',
  'paused': '已暂停',
  'done': '已完成',
};

export const PROJECT_LOCATION_MAX_ADDRESS: number = 120;

export const EXPENSE_CATEGORIES: string[] = ['餐饮', '交通', '居住', '购物', '娱乐', '医疗', '学习', '其他'];
export const INCOME_CATEGORIES: string[] = ['工资', '奖金', '理财', '兼职', '其他收入'];

export const NOTE_COLLECTION_FALLBACK: string = '未分类';
export const NOTE_COLLECTION_SUGGESTIONS: string[] = ['工作方法', '设计笔记', '读书摘录', '生活灵感'];
export const NOTE_MAX_TITLE: number = 120;
export const NOTE_MAX_CONTENT: number = 20000;
export const NOTE_TAG_MAX: number = 8;
export const NOTE_ATTACHMENT_MAX: number = 8;
export const TRANSACTION_ATTACHMENT_MAX: number = 8;

// 笔记排序选项（与 model.js NOTE_SORT_OPTIONS 对齐，供知识库页面使用）
export const NOTE_SORT_OPTIONS: StatusOption[] = [
  { key: 'updated', label: '最近更新' },
  { key: 'created', label: '最近创建' },
  { key: 'title', label: '标题排序' },
];

// 账目类别元信息（颜色 + 图标名，对齐 model.js CATEGORY_META）
export const CATEGORY_META: Record<string, CategoryInfo> = {
  '餐饮': { key: '餐饮', label: '餐饮', color: '#a86045', icon: 'utensils' },
  '交通': { key: '交通', label: '交通', color: '#4a7288', icon: 'bus' },
  '居住': { key: '居住', label: '居住', color: '#776a96', icon: 'home' },
  '购物': { key: '购物', label: '购物', color: '#b06f7a', icon: 'shopping-bag' },
  '娱乐': { key: '娱乐', label: '娱乐', color: '#a86045', icon: 'ticket' },
  '医疗': { key: '医疗', label: '医疗', color: '#a95850', icon: 'heart-pulse' },
  '学习': { key: '学习', label: '学习', color: '#3f7d7a', icon: 'book-open' },
  '其他': { key: '其他', label: '其他', color: '#7C857B', icon: 'more-horizontal' },
  '工资': { key: '工资', label: '工资', color: '#4b7f62', icon: 'briefcase' },
  '奖金': { key: '奖金', label: '奖金', color: '#B4853E', icon: 'award' },
  '理财': { key: '理财', label: '理财', color: '#3f7d7a', icon: 'trending-up' },
  '兼职': { key: '兼职', label: '兼职', color: '#5A6FA6', icon: 'clock' },
  '其他收入': { key: '其他收入', label: '其他收入', color: '#7C857B', icon: 'plus-circle' },
};

// 按账目类型返回可选类别列表
export function categoriesFor(type: string): string[] {
  return type === 'income' ? INCOME_CATEGORIES : EXPENSE_CATEGORIES;
}

// 类别元信息；未知类别回退到「其他」
export function categoryMeta(category: string): CategoryInfo {
  const keys = Object.keys(CATEGORY_META);
  if (keys.includes(category)) {
    return CATEGORY_META[category];
  }
  return CATEGORY_META['其他'];
}

// 提醒选项（对齐 model.js REMINDER_OPTIONS）
export const REMINDER_OPTIONS: ReminderOption[] = [
  { value: null, label: '不提醒' },
  { value: 0, label: '准时提醒' },
  { value: 5, label: '提前 5 分钟' },
  { value: 15, label: '提前 15 分钟' },
  { value: 30, label: '提前 30 分钟' },
  { value: 60, label: '提前 1 小时' },
  { value: 180, label: '提前 3 小时' },
  { value: 1440, label: '提前 1 天' },
];

export const ALL_DAY_REMINDER_HOUR: number = 9;
export const REMINDER_MAX_MINUTES: number = 60 * 24 * 7; // 10080 分钟，最长提前 7 天
export const SNOOZE_MINUTES: number = 10;

// 天气默认地点（对齐 weather.js DEFAULT_PLACE）
export const DEFAULT_PLACE: Place = {
  name: '北京',
  latitude: 39.9042,
  longitude: 116.4074,
  auto: false,
};

// AI 默认接口与模型（对齐 ai.js）
export const AI_DEFAULT_BASE_URL: string = 'https://api.openai.com/v1';
export const AI_DEFAULT_MODEL: string = 'gpt-4o-mini';

// 同步墓碑上限（对齐 sync-merge.js MAX_TOMBSTONES）
export const MAX_TOMBSTONES: number = 5000;

// 预算默认上限（对齐 model.js normalizeState 中 monthlyBudget 的 clamp 上限）
export const MONTHLY_BUDGET_MAX: number = 6500;

// 本地存储文件名（context.filesDir 下）
export const STORE_FILE_NAME: string = 'state.json';
