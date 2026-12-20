import test from 'node:test';
import assert from 'node:assert/strict';
import {
  STORE_KEY,
  addDays,
  budgetSummary,
  categoryTotals,
  dayLabel,
  emptyState,
  eventsOn,
  formatDateRange,
  isDateStr,
  loadState,
  monthCells,
  monthKey,
  monthTransactions,
  normalizeState,
  parseImportedState,
  projectStats,
  relativeDayLabel,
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
      { id: 'p1', name: '超支', description: '', color: '#146356', status: 'active', budget: 100, startDate: '2026-12-01', endDate: '2026-12-10', tasks: [], createdAt: 1 },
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
