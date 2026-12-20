export const STORE_KEY = 'shiji.app.v1';

export const PROJECT_COLORS = [
  '#146356',
  '#D96A3B',
  '#3B6E9A',
  '#6C8A5B',
  '#B4853E',
  '#8C5B7A',
];

export const PROJECT_STATUS = {
  active: '进行中',
  paused: '已暂停',
  done: '已完成',
};

export const EXPENSE_CATEGORIES = ['餐饮', '交通', '居住', '购物', '娱乐', '医疗', '学习', '其他'];
export const INCOME_CATEGORIES = ['工资', '奖金', '理财', '兼职', '其他收入'];

export const CATEGORY_META = {
  餐饮: { icon: 'utensils', color: '#C4772B' },
  交通: { icon: 'bus', color: '#3E7C9B' },
  居住: { icon: 'home', color: '#8069A3' },
  购物: { icon: 'shopping-bag', color: '#C26182' },
  娱乐: { icon: 'ticket', color: '#D96A3B' },
  医疗: { icon: 'heart-pulse', color: '#C94A40' },
  学习: { icon: 'book-open', color: '#2F8C8C' },
  其他: { icon: 'more-horizontal', color: '#7C857B' },
  工资: { icon: 'briefcase', color: '#2E7D55' },
  奖金: { icon: 'award', color: '#B4853E' },
  理财: { icon: 'trending-up', color: '#17847A' },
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

function normalizeTask(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const title = String(raw.title ?? '').trim().slice(0, 80);
  if (!title) return null;
  return {
    id: typeof raw.id === 'string' && raw.id ? raw.id.slice(0, 80) : uid('task'),
    title,
    done: Boolean(raw.done),
    completedAt: Number.isFinite(Number(raw.completedAt)) && Number(raw.completedAt) > 0
      ? Number(raw.completedAt)
      : null,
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
    createdAt: Number.isFinite(Number(raw.createdAt)) ? Number(raw.createdAt) : Date.now(),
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
  const settings = {
    monthlyBudget: roundMoney(clampNumber(source.settings?.monthlyBudget, 0, 6500)),
    theme: source.settings?.theme === 'dark' ? 'dark' : 'light',
  };
  return { version: 1, settings, projects, events, transactions };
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
    },
    projects: [],
    events: [],
    transactions: [],
  });
}

export function loadState(storage = globalThis.localStorage) {
  try {
    const raw = storage?.getItem(STORE_KEY);
    if (raw) return normalizeState(JSON.parse(raw));
  } catch {
    // Fall back to a fresh sample workspace when stored data is unreadable.
  }
  return seedState(new Date());
}

export function saveState(state, storage = globalThis.localStorage) {
  try {
    storage?.setItem(STORE_KEY, JSON.stringify(state));
    return true;
  } catch {
    return false;
  }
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
        ['梳理个人介绍文案', true],
        ['收集 3 个代表项目', true],
        ['重写首页信息结构', false],
        ['优化项目详情页', false],
        ['移动端适配与检查', false],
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
        ['确定旅行日期与预算', true],
        ['预订京都住宿', true],
        ['整理签证申请材料', false],
        ['购买旅行保险', false],
        ['制作每日行程清单', false],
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
        ['选择训练计划', true],
        ['购置合适的跑鞋', false],
        ['完成 12 次轻松跑', false],
        ['尝试一次 10 公里', false],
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
        ['清空旧书桌', true],
        ['安装墙面置物架', true],
        ['整理线材与抽屉', true],
        ['更换护眼台灯', true],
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
    tasks: seed.tasks.map(([title, done]) => ({ id: uid('task'), title, done })),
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
      createdAt: base - index * 60_000,
    }),
  );

  return {
    version: 1,
    settings: { monthlyBudget: 6500, theme: 'light' },
    projects,
    events,
    transactions,
  };
}
