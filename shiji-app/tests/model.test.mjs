import test from 'node:test';
import assert from 'node:assert/strict';
import {
  GANTT_ZOOM_DAY_WIDTH,
  REMINDER_LOG_KEY,
  REMINDER_OPTIONS,
  STORE_KEY,
  addDays,
  autoScheduleTasks,
  budgetSummary,
  categoryTotals,
  dayLabel,
  dueReminders,
  emptyReminderLog,
  emptyState,
  eventEndAt,
  eventsOn,
  scheduleOn,
  formatDateRange,
  buildGanttLayout,
  isDateStr,
  loadReminderLog,
  loadState,
  monthCells,
  monthKey,
  monthTransactions,
  nextTaskRange,
  normalizeReminder,
  normalizeReminderLog,
  normalizeState,
  parseImportedState,
  projectDateRange,
  projectStats,
  relativeDayLabel,
  reminderAt,
  reminderKey,
  reminderSchedule,
  reminderText,
  saveReminderLog,
  saveState,
  seedState,
  shiftMonth,
  sumTransactions,
  todayStr,
  transactionsOn,
  weekDates,
  weeklySpend,
} from '../src/model.js';

test('date helpers handle month and year boundaries', () => {
  assert.equal(isDateStr('2026-12-20'), true);
  assert.equal(isDateStr('2026-02-30'), false);
  assert.equal(isDateStr('2026-13-01'), false);
  assert.equal(addDays('2026-12-31', 1), '2027-01-01');
  assert.equal(addDays('2026-03-01', -1), '2026-02-28');
  assert.equal(shiftMonth('2026-01', -1), '2025-12');
  assert.equal(monthKey('2026-12-20'), '2026-12');
  assert.equal(monthCells('2026-12-10').length % 7, 0);
  assert.ok(monthCells('2026-12-10').some((cell) => cell.date === '2026-12-10'));
  assert.deepEqual(weekDates('2026-12-16'), [
    '2026-12-14',
    '2026-12-15',
    '2026-12-16',
    '2026-12-17',
    '2026-12-18',
    '2026-12-19',
    '2026-12-20',
  ]);
  assert.equal(relativeDayLabel('2026-12-20', '2026-12-20'), '今天');
  assert.equal(relativeDayLabel('2026-12-21', '2026-12-20'), '明天');
  assert.equal(dayLabel('2026-12-20'), '12月20日');
  assert.match(formatDateRange('2026-12-01', '2026-12-20'), /12/);
});

test('seed state is coherent and stats roll up', () => {
  const state = seedState(new Date('2026-12-20T08:00:00+08:00'));
  assert.equal(state.projects.length, 4);
  assert.ok(state.events.length >= 8);
  assert.ok(state.transactions.length >= 10);
  assert.equal(state.settings.theme, 'light');
  assert.ok(state.settings.monthlyBudget > 0);

  const portfolio = state.projects.find((project) => project.name === '作品集改版');
  assert.equal(portfolio.status, 'active');
  const stats = projectStats(state, portfolio, '2026-12-20');
  assert.equal(stats.taskTotal, 5);
  assert.equal(stats.taskDone, 2);
  assert.equal(stats.progress, 0.4);
  assert.ok(stats.eventsCount >= 1);
  assert.ok(stats.txCount >= 1);
  assert.ok(stats.spent > 0);
  assert.equal(stats.overBudget, stats.spent > stats.budget);

  const summary = budgetSummary(state, '2026-12');
  assert.equal(summary.balance, Math.round((summary.income - summary.expense) * 100) / 100);
  assert.equal(summary.remaining, Math.round((summary.budget - summary.expense) * 100) / 100);

  const may = budgetSummary(state, '2026-05');
  assert.equal(may.income, 0);
  assert.equal(may.expense, 0);
});

test('transactions are filtered, summed and grouped by category', () => {
  const state = seedState(new Date('2026-12-20T08:00:00+08:00'));
  const today = '2026-12-20';
  const todays = transactionsOn(state, today);
  assert.ok(todays.length >= 2);
  assert.ok(todays.every((item) => item.date === today));

  const month = monthTransactions(state, '2026-12');
  assert.equal(month.length, state.transactions.length);
  const expenses = sumTransactions(month, 'expense');
  const income = sumTransactions(month, 'income');
  assert.equal(expenses, budgetSummary(state, '2026-12').expense);
  assert.equal(income, budgetSummary(state, '2026-12').income);

  const categories = categoryTotals(month, 'expense');
  assert.ok(categories.length > 0);
  for (let i = 1; i < categories.length; i += 1) {
    assert.ok(categories[i - 1].total >= categories[i].total);
  }
  assert.equal(categories.reduce((sum, item) => sum + item.total, 0).toFixed(2), expenses.toFixed(2));
});

test('weekly spend covers seven days ending on the given date', () => {
  const state = seedState(new Date('2026-12-20T08:00:00+08:00'));
  const series = weeklySpend(state, '2026-12-20', 7);
  assert.equal(series.length, 7);
  assert.equal(series[0].date, '2026-12-14');
  assert.equal(series[6].date, '2026-12-20');
  assert.ok(series[6].total > 0);
});

test('events on a day put all-day events first and sort by start time', () => {
  const state = {
    version: 1,
    settings: { monthlyBudget: 0, theme: 'light' },
    projects: [],
    events: [
      { id: 'a', title: '下午', date: '2026-12-20', start: '15:00', end: '16:00', allDay: false, projectId: null, note: '', done: false, createdAt: 1 },
      { id: 'b', title: '全天', date: '2026-12-20', start: '00:00', end: '23:59', allDay: true, projectId: null, note: '', done: false, createdAt: 2 },
      { id: 'c', title: '上午', date: '2026-12-20', start: '09:00', end: '10:00', allDay: false, projectId: null, note: '', done: false, createdAt: 3 },
    ],
    transactions: [],
  };
  assert.deepEqual(eventsOn(state, '2026-12-20').map((event) => event.title), ['全天', '上午', '下午']);
});

test('normalize and import drop invalid records and clamp unsafe values', () => {
  const raw = {
    settings: { monthlyBudget: 12000, theme: 'dark' },
    projects: [
      { id: 'p1', name: '项目 A', status: 'paused', budget: -20, startDate: '2026-12-10', endDate: '2026-12-01', tasks: [{ title: '任务 1', done: true }, { title: '' }] },
      { id: 'p2', name: '' },
    ],
    events: [
      { id: 'e1', title: '有效', date: '2026-12-20', start: '10:00', end: '09:00', projectId: 'p1', allDay: false },
      { id: 'e2', title: '坏日期', date: '2026-02-30' },
      { id: 'e3', title: '未知项目', date: '2026-12-21', projectId: 'missing' },
    ],
    transactions: [
      { id: 't1', type: 'expense', amount: 12.345, category: '不存在', date: '2026-12-20', projectId: 'p1' },
      { id: 't2', type: 'expense', amount: -5, date: '2026-12-20' },
      { id: 't3', type: 'income', amount: 100, category: '工资', date: '2026-12-20' },
    ],
  };
  const state = normalizeState(raw);
  assert.equal(state.settings.monthlyBudget, 12000);
  assert.equal(state.settings.theme, 'dark');
  assert.equal(state.projects.length, 1);
  assert.equal(state.projects[0].budget, 0);
  assert.equal(state.projects[0].endDate, '2026-12-10');
  assert.equal(state.projects[0].tasks.length, 1);
  assert.equal(state.events.length, 2);
  assert.equal(state.events[0].end, '11:00');
  assert.equal(state.events[1].projectId, null);
  assert.equal(state.transactions.length, 2);
  assert.equal(state.transactions[0].amount, 12.35);
  assert.equal(state.transactions[0].category, '其他');
  assert.equal(state.transactions[0].projectId, 'p1');

  assert.throws(() => parseImportedState(null), /有效的备份/);
  assert.throws(() => parseImportedState({ projects: [] }), /缺少项目/);
  assert.equal(parseImportedState({ projects: [], events: [], transactions: [] }).projects.length, 0);
  assert.equal(emptyState({ monthlyBudget: 900, theme: 'dark' }).settings.theme, 'dark');
});

test('storage save/load round-trips and falls back to seed data on corruption', () => {
  const memory = new Map();
  const storage = {
    getItem: (key) => (memory.has(key) ? memory.get(key) : null),
    setItem: (key, value) => memory.set(key, String(value)),
  };
  const state = seedState(new Date('2026-12-20T08:00:00+08:00'));
  assert.equal(saveState(state, storage), true);
  assert.ok(memory.has(STORE_KEY));
  const loaded = loadState(storage);
  assert.equal(loaded.projects.length, state.projects.length);
  assert.deepEqual(loaded.settings, state.settings);

  memory.set(STORE_KEY, '{broken');
  const fallback = loadState(storage);
  assert.ok(fallback.projects.length > 0);

  const failing = { getItem: () => { throw new Error('denied'); }, setItem: () => { throw new Error('denied'); } };
  assert.equal(saveState(state, failing), false);
  assert.ok(loadState(failing).projects.length > 0);
});

test('project stats identify overdue and over-budget projects', () => {
  const state = {
    version: 1,
    settings: { monthlyBudget: 0, theme: 'light' },
    projects: [
      { id: 'p1', name: '超支', description: '', color: '#3c6353', status: 'active', budget: 100, startDate: '2026-12-01', endDate: '2026-12-10', tasks: [], createdAt: 1 },
    ],
    events: [],
    transactions: [
      { id: 't1', type: 'expense', amount: 120, category: '餐饮', projectId: 'p1', date: '2026-12-02', note: '', createdAt: 1 },
      { id: 't2', type: 'income', amount: 50, category: '兼职', projectId: 'p1', date: '2026-12-03', note: '', createdAt: 2 },
    ],
  };
  const stats = projectStats(state, state.projects[0], '2026-12-20');
  assert.equal(stats.spent, 120);
  assert.equal(stats.income, 50);
  assert.equal(stats.overBudget, true);
  assert.equal(stats.overdue, true);
  assert.equal(stats.daysLeft, -10);
  assert.equal(todayStr().length, 10);
});


test('reminder helpers normalize values, compute reminder times and describe them', () => {
  assert.equal(normalizeReminder(null), null);
  assert.equal(normalizeReminder(undefined), null);
  assert.equal(normalizeReminder(''), null);
  assert.equal(normalizeReminder(-5), null);
  assert.equal(normalizeReminder('abc'), null);
  assert.equal(normalizeReminder('15'), 15);
  assert.equal(normalizeReminder(5.4), 5);
  assert.equal(normalizeReminder(999999), 10080);
  assert.equal(reminderText(null), '不提醒');
  assert.equal(reminderText(0), '准时提醒');
  assert.equal(reminderText(15), '提前 15 分钟');
  assert.equal(reminderText(45), '提前 45 分钟');
  assert.equal(reminderText(60), '提前 1 小时');
  assert.equal(reminderText(1440), '提前 1 天');
  assert.ok(REMINDER_OPTIONS.some((option) => option.value === 15));
  assert.ok(REMINDER_OPTIONS.some((option) => option.value === null));

  const timed = { id: 'e1', content: null, title: '评审', date: '2026-12-20', start: '09:30', end: '10:15', allDay: false, reminder: 15 };
  const allDayEvent = { id: 'e2', title: '全天', date: '2026-12-20', start: '00:00', end: '23:59', allDay: true, reminder: 0 };
  const noReminder = { id: 'e3', title: '无提醒', date: '2026-12-20', start: '09:30', end: '10:15', allDay: false, reminder: null };
  assert.equal(reminderAt(timed), new Date(2026, 11, 20, 9, 15, 0, 0).getTime());
  assert.equal(reminderAt({ ...timed, reminder: 30 }), new Date(2026, 11, 20, 9, 0, 0, 0).getTime());
  assert.equal(reminderAt({ ...timed, reminder: 1440 }), new Date(2026, 11, 19, 9, 30, 0, 0).getTime());
  assert.equal(reminderAt(allDayEvent), new Date(2026, 11, 20, 9, 0, 0, 0).getTime());
  assert.equal(reminderAt({ ...allDayEvent, reminder: 15 }), new Date(2026, 11, 20, 8, 45, 0, 0).getTime());
  assert.equal(reminderAt(noReminder), null);
  assert.equal(eventEndAt(timed), new Date(2026, 11, 20, 10, 15, 0, 0).getTime());
  assert.equal(eventEndAt(allDayEvent), new Date(2026, 11, 20, 23, 59, 0, 0).getTime() + 59_999);
  assert.equal(reminderKey(timed), `e1|${new Date(2026, 11, 20, 9, 15, 0, 0).getTime()}`);
  assert.equal(reminderKey(noReminder), null);

  const state = normalizeState({
    settings: {},
    projects: [],
    events: [
      { ...timed, title: '评审' },
      { ...allDayEvent, title: '全天' },
      { ...timed, id: 'e4', title: '已完成', reminder: 15, done: true },
      { ...noReminder, title: '无提醒' },
    ],
    transactions: [],
  });
  assert.equal(state.events[0].reminder, 15);
  assert.equal(state.events[3].reminder, null);
  const now = new Date(2026, 11, 20, 9, 16, 0, 0).getTime();
  const due = dueReminders(state, now, emptyReminderLog());
  assert.deepEqual(due.map((event) => event.title), ['全天', '评审']);
  const fired = emptyReminderLog();
  fired.fired[reminderKey(state.events[0])] = now;
  assert.deepEqual(dueReminders(state, now, fired).map((event) => event.title), ['全天']);
  assert.deepEqual(dueReminders(state, new Date(2026, 11, 21, 0, 1, 0, 0).getTime(), emptyReminderLog()), []);
});

test('snoozed reminders fire again after the snooze window', () => {
  const state = normalizeState({
    settings: {},
    projects: [],
    events: [{ id: 'e1', title: '周会', date: '2026-12-20', start: '09:30', end: '10:15', reminder: 15 }],
    transactions: [],
  });
  const event = state.events[0];
  const key = reminderKey(event);
  const now = new Date(2026, 11, 20, 9, 16, 0, 0).getTime();
  const log = emptyReminderLog();
  log.snooze[key] = now + 10 * 60_000;
  assert.deepEqual(dueReminders(state, now, log), []);
  assert.deepEqual(dueReminders(state, now + 10 * 60_000, log).map((item) => item.title), ['周会']);
  const logWithoutFired = emptyReminderLog();
  logWithoutFired.snooze[key] = now + 10 * 60_000;
  logWithoutFired.fired[key] = now - 1000;
  assert.deepEqual(dueReminders(state, now + 10 * 60_000, logWithoutFired), []);
});

test('reminder schedule lists upcoming reminders inside the horizon in order', () => {
  const state = normalizeState({
    settings: {},
    projects: [],
    events: [
      { id: 'far', title: '太远', date: '2026-12-28', start: '09:00', end: '10:00', reminder: 0 },
      { id: 'soon', title: '很快', date: '2026-12-21', start: '09:00', end: '10:00', reminder: 15 },
      { id: 'none', title: '无提醒', date: '2026-12-20', start: '09:00', end: '10:00' },
      { id: 'past', title: '已结束', date: '2026-12-19', start: '09:00', end: '10:00', reminder: 15 },
      { id: 'done', title: '已完成', date: '2026-12-20', start: '09:00', end: '10:00', reminder: 15, done: true },
    ],
    transactions: [],
  });
  const now = new Date(2026, 11, 20, 9, 0, 0, 0).getTime();
  const schedule = reminderSchedule(state, now, { withinDays: 7, log: emptyReminderLog() });
  assert.deepEqual(schedule.map((item) => item.event.title), ['很快']);
  assert.equal(schedule[0].at, new Date(2026, 11, 21, 8, 45, 0, 0).getTime());
  const log = emptyReminderLog();
  log.snooze[schedule[0].key] = now + 15 * 60_000;
  const snoozed = reminderSchedule(state, now, { withinDays: 7, log });
  assert.equal(snoozed[0].at, now + 15 * 60_000);
});

test('reminder settings survive normalization and the reminder log round-trips', () => {
  const defaults = normalizeState({}).settings;
  assert.equal(defaults.defaultReminder, 15);
  assert.equal(defaults.desktopNotify, true);
  assert.equal(defaults.reminderSound, true);
  assert.equal(emptyState({}).settings.defaultReminder, 15);
  const custom = normalizeState({ settings: { defaultReminder: null, desktopNotify: false, reminderSound: false } }).settings;
  assert.equal(custom.defaultReminder, null);
  assert.equal(custom.desktopNotify, false);
  assert.equal(custom.reminderSound, false);
  const seeded = seedState(new Date('2026-12-20T08:00:00+08:00'));
  assert.equal(seeded.settings.defaultReminder, 15);
  assert.ok(seeded.events.every((event) => event.reminder === 15));

  const entries = new Map();
  const storage = { getItem: (key) => entries.get(key) ?? null, setItem: (key, value) => entries.set(key, value) };
  const now = Date.now();
  const log = emptyReminderLog();
  log.fired.recent = now - 1000;
  log.fired.old = now - 40 * 86_400_000;
  log.snooze.future = now + 600_000;
  assert.equal(saveReminderLog(log, storage, now), true);
  assert.ok(entries.has(REMINDER_LOG_KEY));
  const loaded = loadReminderLog(storage, now);
  assert.equal(loaded.fired.recent, now - 1000);
  assert.equal(loaded.fired.old, undefined);
  assert.equal(loaded.snooze.future, now + 600_000);
  assert.deepEqual(loadReminderLog({ getItem: () => '{broken' }, now), emptyReminderLog());
  assert.equal(normalizeReminderLog({ fired: { recent: now - 1 } }, now).fired.recent, now - 1);
});


test('task dates normalize safely and survive seed state', () => {
  const state = normalizeState({
    projects: [
      {
        id: 'p1',
        name: '日期项目',
        startDate: '2026-12-10',
        endDate: '2026-12-20',
        tasks: [
          { title: '仅开始', startDate: '2026-12-11' },
          { title: '仅结束', endDate: '2026-12-12' },
          { title: '反向', startDate: '2026-12-15', endDate: '2026-12-14' },
          { title: '无效', startDate: '2026-02-30', endDate: 'oops' },
          { title: '正常', startDate: '2026-12-10', endDate: '2026-12-12' },
        ],
      },
    ],
  });
  const tasks = state.projects[0].tasks;
  assert.deepEqual(
    tasks.map((task) => [task.startDate, task.endDate]),
    [
      ['2026-12-11', '2026-12-11'],
      ['2026-12-12', '2026-12-12'],
      ['2026-12-15', '2026-12-15'],
      [null, null],
      ['2026-12-10', '2026-12-12'],
    ],
  );

  const seeded = seedState(new Date('2026-12-20T08:00:00+08:00'));
  assert.ok(seeded.projects.every((project) => project.tasks.every((task) => isDateStr(task.startDate) && isDateStr(task.endDate))));
  assert.ok(seeded.projects.every((project) => project.tasks.every((task) => task.startDate <= task.endDate)));
});

test('projectDateRange merges project and task bounds', () => {
  assert.equal(projectDateRange(null), null);
  assert.equal(projectDateRange({ tasks: [] }), null);
  const merged = projectDateRange({
    startDate: '2026-12-10',
    endDate: '2026-12-20',
    tasks: [
      { startDate: '2026-12-05', endDate: '2026-12-08' },
      { startDate: '2026-12-18', endDate: '2026-12-25' },
      { startDate: 'bad', endDate: null },
    ],
  });
  assert.deepEqual(merged, { start: '2026-12-05', end: '2026-12-25' });
  assert.deepEqual(projectDateRange({ startDate: '2026-12-20', endDate: '2026-12-10', tasks: [] }), {
    start: '2026-12-20',
    end: '2026-12-20',
  });
  assert.deepEqual(projectDateRange({ tasks: [{ startDate: '2026-12-12', endDate: '2026-12-10' }] }), {
    start: '2026-12-12',
    end: '2026-12-12',
  });
});

test('nextTaskRange follows the latest task and clamps to the project', () => {
  assert.equal(nextTaskRange([], 'bad', '2026-12-20'), null);
  assert.deepEqual(nextTaskRange([], '2026-12-10', '2026-12-20'), {
    startDate: '2026-12-10',
    endDate: '2026-12-11',
  });
  assert.deepEqual(
    nextTaskRange(
      [
        { startDate: '2026-12-10', endDate: '2026-12-12' },
        { startDate: '2026-12-14', endDate: '2026-12-15' },
        { startDate: null, endDate: null },
      ],
      '2026-12-10',
      '2026-12-20',
    ),
    { startDate: '2026-12-16', endDate: '2026-12-17' },
  );
  assert.deepEqual(
    nextTaskRange([{ startDate: '2026-12-19', endDate: '2026-12-20' }], '2026-12-10', '2026-12-20'),
    { startDate: '2026-12-19', endDate: '2026-12-20' },
  );
  assert.deepEqual(nextTaskRange([], '2026-12-20', '2026-12-20'), {
    startDate: '2026-12-20',
    endDate: '2026-12-20',
  });
});

test('autoScheduleTasks fills undated tasks without touching existing dates', () => {
  const project = {
    startDate: '2026-12-10',
    endDate: '2026-12-19',
    tasks: [
      { id: 'done-draft', title: '补录', done: true, startDate: null, endDate: null },
      { id: 'scheduled', title: '已排', startDate: '2026-12-12', endDate: '2026-12-14' },
      { id: 'draft-a', title: '待排一', startDate: null, endDate: null },
      { id: 'draft-b', title: '待排二', done: false, startDate: 'bad', endDate: null },
    ],
  };
  const before = JSON.stringify(project);
  const result = autoScheduleTasks(project);
  assert.equal(result.scheduled, 3);
  assert.equal(JSON.stringify(project), before);
  const byId = Object.fromEntries(result.project.tasks.map((task) => [task.id, task]));
  assert.deepEqual([byId['scheduled'].startDate, byId['scheduled'].endDate], ['2026-12-12', '2026-12-14']);
  assert.deepEqual([byId['done-draft'].startDate, byId['done-draft'].endDate], ['2026-12-15', '2026-12-15']);
  assert.deepEqual([byId['draft-a'].startDate, byId['draft-a'].endDate], ['2026-12-16', '2026-12-17']);
  assert.deepEqual([byId['draft-b'].startDate, byId['draft-b'].endDate], ['2026-12-18', '2026-12-19']);
  assert.equal(autoScheduleTasks(result.project).scheduled, 0);
});

test('autoScheduleTasks shares the whole cycle when the open window is too short', () => {
  const project = {
    startDate: '2026-12-10',
    endDate: '2026-12-11',
    tasks: [
      { id: 'a', title: '一', startDate: null, endDate: null },
      { id: 'b', title: '二', startDate: null, endDate: null },
      { id: 'c', title: '三', startDate: null, endDate: null },
    ],
  };
  const result = autoScheduleTasks(project);
  assert.equal(result.scheduled, 3);
  for (const task of result.project.tasks) {
    assert.ok(task.startDate >= '2026-12-10' && task.startDate <= '2026-12-11');
    assert.equal(task.startDate, task.endDate);
  }
  assert.equal(autoScheduleTasks({ startDate: '2026-12-10', endDate: '2026-12-09', tasks: project.tasks }).scheduled, 0);
});

test('buildGanttLayout pads the timeline and marks days, months and weeks', () => {
  const project = { startDate: '2026-12-11', endDate: '2027-01-22', tasks: [] };
  const day = buildGanttLayout([project], '2026-12-23', 'day');
  assert.equal(day.zoom, 'day');
  assert.equal(day.dayWidth, GANTT_ZOOM_DAY_WIDTH.day);
  assert.equal(day.start, '2026-12-08');
  assert.equal(day.end, '2027-01-25');
  assert.equal(day.totalDays, 49);
  assert.equal(day.days.length, 49);
  assert.equal(day.todayOffset, 15);
  assert.deepEqual(day.months.map((month) => [month.label, month.startIndex, month.days]), [
    ['2026年12月', 0, 24],
    ['2027年1月', 24, 25],
  ]);
  assert.equal(day.days[4].date, '2026-12-12');
  assert.equal(day.days[4].isWeekend, true);
  assert.equal(day.days[15].isToday, true);
  assert.equal(day.days[0].isMonthStart, true);
  assert.equal(day.weeks.length, 8);
  assert.deepEqual(
    [day.weeks[0].startIndex, day.weeks[0].days, day.weeks[0].date, day.weeks[0].label, day.weeks[0].dayLabel],
    [0, 6, '2026-12-08', '12/8', '周二'],
  );

  const week = buildGanttLayout([project], '2026-12-23', 'week');
  assert.equal(week.zoom, 'week');
  assert.equal(week.dayWidth, GANTT_ZOOM_DAY_WIDTH.week);
  assert.equal(week.start, '2026-12-04');
  assert.equal(week.end, '2027-01-29');
  assert.equal(week.totalDays, 57);
  assert.equal(week.todayOffset, 19);
  assert.equal(week.weeks.length, 9);
  assert.deepEqual([week.weeks[0].days, week.weeks[0].date, week.weeks[0].label], [3, '2026-12-04', '12/4']);
  assert.equal(week.days[week.todayOffset].isToday, true);
});

test('buildGanttLayout keeps today visible and enforces a minimum span', () => {
  const empty = buildGanttLayout([], '2026-12-23', 'day');
  assert.equal(empty.days.length, empty.totalDays);
  assert.ok(empty.totalDays >= 28);
  assert.equal(empty.days[empty.todayOffset].isToday, true);

  const past = buildGanttLayout([{ startDate: '2026-11-01', endDate: '2026-11-02', tasks: [] }], '2026-12-23', 'day');
  assert.ok(past.start < '2026-11-01');
  assert.ok(past.end >= '2026-12-23');
  assert.equal(past.days[past.todayOffset].isToday, true);

  const future = buildGanttLayout([{ startDate: '2027-03-01', endDate: '2027-03-02', tasks: [] }], '2026-12-23', 'week');
  assert.ok(future.start <= '2026-12-23');
  assert.ok(future.end >= '2027-03-02');
  assert.ok(future.totalDays >= 49);
  assert.equal(future.days[future.todayOffset].isToday, true);
});


test('scheduleOn merges events and dated tasks with the agreed order and no mutation', () => {
  const state = {
    events: [
      { id: 'e1', title: '晨会', date: '2026-12-25', start: '09:00', end: '10:00', allDay: false, done: false, createdAt: 1 },
      { id: 'e2', title: '元旦', date: '2026-12-25', start: '00:00', end: '23:59', allDay: true, done: false, createdAt: 2 },
      { id: 'e3', title: '午餐', date: '2026-12-25', start: '12:00', end: '13:00', allDay: false, done: false, createdAt: 3 },
    ],
    projects: [
      {
        id: 'p1',
        name: '项目',
        createdAt: 100,
        tasks: [
          { id: 't1', title: '写方案', done: false, completedAt: null, startDate: '2026-12-25', endDate: '2026-12-26' },
          { id: 't2', title: '无日期', done: false, completedAt: null, startDate: null, endDate: null },
        ],
      },
      {
        id: 'p2',
        name: '另一项目',
        createdAt: 200,
        tasks: [
          { id: 't3', title: '买菜', done: true, completedAt: 1700000000000, startDate: '2026-12-26', endDate: null },
        ],
      },
    ],
  };
  const snapshot = JSON.stringify(state);
  const items = scheduleOn(state, '2026-12-25');
  assert.equal(JSON.stringify(state), snapshot, 'scheduleOn must not mutate state');
  assert.deepEqual(
    items.map((item) => [item.kind, item.id, item.title, item.date]),
    [
      ['event', 'e2', '元旦', '2026-12-25'],
      ['task', 'task:p1:t1', '写方案', '2026-12-25'],
      ['event', 'e1', '晨会', '2026-12-25'],
      ['event', 'e3', '午餐', '2026-12-25'],
    ],
  );
  const task = items.find((item) => item.kind === 'task');
  assert.equal(task.allDay, true);
  assert.equal(task.start, '00:00');
  assert.equal(task.end, '23:59');
  assert.equal(task.reminder, null);
  assert.equal(task.projectId, 'p1');
  assert.equal(task.note, '');
  assert.equal(task.eventId, null);
  assert.equal(task.taskId, 't1');
  assert.equal(task.createdAt, 100);
  assert.equal(task.done, false);
  assert.equal(task.completedAt, null);

  // eventsOn keeps its original semantics: only events.
  assert.deepEqual(
    eventsOn(state, '2026-12-25').map((event) => event.id),
    ['e2', 'e1', 'e3'],
  );
});

test('scheduleOn spans multi-day tasks inclusively and skips undated tasks', () => {
  const state = {
    events: [],
    projects: [
      {
        id: 'p1',
        name: '项目',
        createdAt: 100,
        tasks: [
          { id: 't1', title: '跨天任务', done: false, completedAt: null, startDate: '2026-12-25', endDate: '2026-12-27' },
          { id: 't2', title: '单边任务', done: false, completedAt: null, startDate: '2026-12-26', endDate: null },
          { id: 't3', title: '无日期', done: false, completedAt: null, startDate: null, endDate: null },
        ],
      },
    ],
  };
  assert.deepEqual(
    scheduleOn(state, '2026-12-25').map((item) => item.taskId),
    ['t1'],
  );
  assert.deepEqual(
    scheduleOn(state, '2026-12-26').map((item) => item.taskId),
    ['t2', 't1'],
  );
  assert.deepEqual(
    scheduleOn(state, '2026-12-27').map((item) => item.taskId),
    ['t1'],
  );
  assert.deepEqual(scheduleOn(state, '2026-12-24'), []);
  assert.deepEqual(scheduleOn(state, '2026-12-28'), []);
  assert.deepEqual(scheduleOn({ events: [], projects: [] }, '2026-12-26'), []);
  // A completed task stays visible in the schedule, marked done.
  state.projects[0].tasks[0].done = true;
  state.projects[0].tasks[0].completedAt = 1700000000000;
  const doneItem = scheduleOn(state, '2026-12-25').find((item) => item.taskId === 't1');
  assert.equal(doneItem.done, true);
  assert.equal(doneItem.completedAt, 1700000000000);
});
