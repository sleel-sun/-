import {
  PROJECT_COLORS,
  PROJECT_STATUS,
  addDays,
  budgetSummary,
  categoriesFor,
  categoryMeta,
  categoryTotals,
  dayLabel,
  diffDays,
  emptyState,
  eventsOn,
  formatDateRange,
  fullDateLabel,
  isDateStr,
  loadState,
  monthCells,
  monthKey,
  monthLabel,
  monthTransactions,
  parseImportedState,
  projectOrder,
  projectProgress,
  projectStats,
  relativeDayLabel,
  roundMoney,
  saveState,
  seedState,
  shiftMonth,
  sumTransactions,
  todayStr,
  transactionsOn,
  uid,
  weekDates,
  weekdayLong,
  weekdayNarrow,
  weekdayShort,
  weeklySpend,
} from './model.js';
import { icon, brandMark } from './icons.js';

const ROUTES = ['overview', 'calendar', 'projects', 'ledger'];
const ROUTE_TITLES = {
  overview: '总览',
  calendar: '日历',
  projects: '项目',
  ledger: '账本',
};
const WEEKDAYS = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const MOD_LABEL = /Mac|iPhone|iPad/i.test(globalThis.navigator?.platform || '') ? '⌘ K' : 'Ctrl K';

let state = loadState();
let ui = {
  view: routeFromHash(),
  calendarMode: 'month',
  calendarAnchor: todayStr(),
  selectedDate: todayStr(),
  projectFilter: 'all',
  ledgerMonth: monthKey(todayStr()),
  ledgerType: 'all',
  ledgerProject: 'all',
  ledgerQuery: '',
  paletteQuery: '',
};
let projectDraft = null;
let pendingConfirm = null;
let toastTimer = null;
let lastRenderedView = null;

const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };

function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (char) => ESC[char]);
}

function routeFromHash() {
  const hash = (globalThis.location?.hash || '').replace(/^#\/?/, '');
  return ROUTES.includes(hash) ? hash : 'overview';
}

function projectById(id) {
  return state.projects.find((project) => project.id === id) || null;
}

function tint(hex, alpha = 0.14) {
  const match = /^#([0-9a-f]{6})$/i.exec(String(hex || ''));
  if (!match) return `rgba(20, 99, 86, ${alpha})`;
  const number = Number.parseInt(match[1], 16);
  return `rgba(${(number >> 16) & 255}, ${(number >> 8) & 255}, ${number & 255}, ${alpha})`;
}

function moneySmart(value) {
  const number = roundMoney(Number(value) || 0);
  return `¥${number.toLocaleString('zh-CN', {
    minimumFractionDigits: Number.isInteger(number) ? 0 : 2,
    maximumFractionDigits: 2,
  })}`;
}

function moneyWhole(value) {
  return `¥${Math.round(Number(value) || 0).toLocaleString('zh-CN')}`;
}

function signedMoney(value) {
  const number = roundMoney(Number(value) || 0);
  const sign = number < 0 ? '-' : number > 0 ? '+' : '';
  return `${sign}${moneySmart(Math.abs(number))}`;
}

function balanceMoney(value) {
  const number = roundMoney(Number(value) || 0);
  return `${number < 0 ? '-' : ''}${moneySmart(Math.abs(number))}`;
}

function eventVars(event) {
  const project = event.projectId ? projectById(event.projectId) : null;
  return project ? `--ev-color:${project.color};--ev-soft:${tint(project.color)};` : '';
}

function eventShortTime(event) {
  return event.allDay ? '全天' : event.start;
}

function eventTimeText(event) {
  return event.allDay ? '全天' : `${event.start} – ${event.end}`;
}

function projectOptions(selectedId = '', noneLabel = '不关联项目') {
  const projects = [...state.projects].sort(
    (a, b) => projectOrder(a) - projectOrder(b) || a.name.localeCompare(b.name, 'zh'),
  );
  const options = projects
    .map(
      (project) =>
        `<option value="${esc(project.id)}" ${project.id === selectedId ? 'selected' : ''}>${esc(
          project.name,
        )}</option>`,
    )
    .join('');
  return `<option value="" ${selectedId ? '' : 'selected'}>${esc(noneLabel)}</option>${options}`;
}

function statusPill(status) {
  return `<span class="pill status-${status}">${PROJECT_STATUS[status] || '进行中'}</span>`;
}

function categoryOptionsHtml(type, selected) {
  const allowed = categoriesFor(type);
  const value = allowed.includes(selected) ? selected : allowed[0];
  return allowed
    .map(
      (category) =>
        `<option value="${esc(category)}" ${category === value ? 'selected' : ''}>${esc(
          category,
        )}</option>`,
    )
    .join('');
}

function categoryBreakdown(transactions, type = 'expense', max = 5) {
  const totals = categoryTotals(transactions, type);
  const items = totals.map((entry) => {
    const meta = categoryMeta(entry.category);
    return { name: entry.category, total: entry.total, color: meta.color, icon: meta.icon };
  });
  if (items.length <= max) return items;
  const top = items.slice(0, max - 1);
  const rest = items.slice(max - 1);
  top.push({
    name: `其余 ${rest.length} 类`,
    total: roundMoney(rest.reduce((sum, item) => sum + item.total, 0)),
    color: '#7C857B',
    icon: 'more-horizontal',
  });
  return top;
}

function renderDonut(items, total, centerLabel) {
  let running = 0;
  const stops = items.map((item) => {
    const start = running;
    running = Math.min(100, running + (total > 0 ? (item.total / total) * 100 : 0));
    return `${item.color} ${start.toFixed(2)}% ${running.toFixed(2)}%`;
  });
  const legend = items
    .map(
      (item) => `<div class="legend-item" style="--cat-color:${item.color}">
        <span class="legend-dot"></span>
        <span class="legend-name">${esc(item.name)}</span>
        <span class="legend-value">${moneySmart(item.total)}</span>
        <span class="legend-pct">${total > 0 ? Math.round((item.total / total) * 100) : 0}%</span>
      </div>`,
    )
    .join('');
  return `<div class="donut-layout">
    <div class="donut" role="img" aria-label="${esc(centerLabel)}合计 ${moneySmart(
      total,
    )}" style="background: conic-gradient(${stops.join(', ')})">
      <div class="donut-center"><span>${esc(centerLabel)}</span><strong>${moneySmart(total)}</strong></div>
    </div>
    <div class="legend">${legend}</div>
  </div>`;
}

function statCard({ tone, label, iconName, value, unit = '', sub, bar = 0, fx = '' }) {
  const width = Math.max(0, Math.min(100, Number(bar) || 0));
  return `<article class="stat-card tone-${tone}"${fx ? ` data-fx="${esc(fx)}"` : ''}>
    <div class="stat-top"><span class="stat-label">${esc(label)}</span><span class="stat-icon">${icon(
      iconName,
      17,
    )}</span></div>
    <div class="stat-value-row"><strong class="stat-value">${value}</strong>${
      unit ? `<span class="stat-unit">${esc(unit)}</span>` : ''
    }</div>
    <p class="stat-sub">${sub}</p>
    <div class="stat-bar" aria-hidden="true"><span style="width:${width.toFixed(1)}%"></span></div>
  </article>`;
}

/* ---------- Rendering: chrome ---------- */
function applyTheme(theme) {
  const resolved = theme === 'dark' ? 'dark' : 'light';
  document.documentElement.dataset.theme = resolved;
  document.documentElement.style.colorScheme = resolved;
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', resolved === 'dark' ? '#101815' : '#f3f0e7');
}

function renderChrome() {
  const today = todayStr();
  const dark = state.settings.theme === 'dark';
  const todayCount = eventsOn(state, today).length;
  const activeProjects = state.projects.filter((project) => project.status === 'active').length;
  const navItems = [
    { view: 'overview', label: '总览', iconName: 'dashboard', badge: todayCount },
    { view: 'calendar', label: '日历', iconName: 'calendar', badge: 0 },
    { view: 'projects', label: '项目', iconName: 'folder', badge: activeProjects },
    { view: 'ledger', label: '账本', iconName: 'wallet', badge: 0 },
  ];
  const sidebar = document.querySelector('#sidebar');
  if (sidebar) {
    sidebar.innerHTML = `
      <a class="brand" href="#overview" aria-label="时迹 · 返回总览">
        ${brandMark(36)}
        <span class="brand-text"><strong>时迹</strong><small>SHIJI · 日程与账本</small></span>
      </a>
      <nav class="side-nav" aria-label="主导航">
        ${navItems
          .map(
            (item) => `<a class="side-link ${item.view === ui.view ? 'active' : ''}" href="#${
              item.view
            }" ${item.view === ui.view ? 'aria-current="page"' : ''}>
              <span class="side-link-icon">${icon(item.iconName, 19)}</span>
              <span>${item.label}</span>
              ${item.badge ? `<span class="side-badge">${item.badge}</span>` : ''}
            </a>`,
          )
          .join('')}
      </nav>
      <div class="side-spacer"></div>
      <div class="side-note">
        <span class="side-note-dot" aria-hidden="true"></span>
        <div><strong>本地保存已开启</strong>数据只保存在这台设备上。</div>
      </div>
      <div class="side-utilities">
        <button class="side-utility" type="button" data-action="toggle-theme" aria-label="${
          dark ? '切换到浅色外观' : '切换到深色外观'
        }">
          ${icon(dark ? 'sun' : 'moon', 18)}<span>${dark ? '切换为浅色外观' : '切换为深色外观'}</span>
        </button>
        <button class="side-utility" type="button" data-action="open-settings">
          ${icon('sliders', 18)}<span>设置与数据</span>
        </button>
      </div>`;
  }

  const mobileNav = document.querySelector('#mobileNav');
  if (mobileNav) {
    mobileNav.innerHTML = `${navItems
      .map(
        (item) => `<a class="mobile-link ${item.view === ui.view ? 'active' : ''}" href="#${
          item.view
        }" ${item.view === ui.view ? 'aria-current="page"' : ''}>
          ${icon(item.iconName, 20)}<span>${item.label}</span>
        </a>`,
      )
      .join('')}
      <button class="mobile-link" type="button" data-action="open-settings">
        ${icon('sliders', 20)}<span>设置</span>
      </button>`;
  }

  const mark = document.querySelector('#topbarMark');
  if (mark) mark.innerHTML = brandMark(32);

  const searchTrigger = document.querySelector('#searchTrigger');
  if (searchTrigger) {
    searchTrigger.innerHTML = `${icon('search', 18)}<span class="search-trigger-label">搜索</span><kbd>${MOD_LABEL}</kbd>`;
    searchTrigger.setAttribute('aria-label', `搜索日程、项目和账目（${MOD_LABEL}）`);
  }

  const current = routeFromHash();
  const activeCount = state.projects.filter((project) => project.status === 'active').length;
  const pausedCount = state.projects.filter((project) => project.status === 'paused').length;
  const meta = {
    overview: { title: '总览', subtitle: fullDateLabel(today) },
    calendar: {
      title: '日历',
      subtitle: ui.calendarMode === 'month' ? '按月查看安排' : '按周查看安排',
    },
    projects: {
      title: '项目',
      subtitle: state.projects.length
        ? `${activeCount} 个进行中 · ${pausedCount} 个已暂停`
        : '把计划拆成可追踪的任务',
    },
    ledger: { title: '账本', subtitle: `${monthLabel(ui.ledgerMonth)} · 记录每一笔` },
  }[current];
  const pageTitle = document.querySelector('#pageTitle');
  const pageSubtitle = document.querySelector('#pageSubtitle');
  if (pageTitle) pageTitle.textContent = meta.title;
  if (pageSubtitle) pageSubtitle.textContent = meta.subtitle;

  const primaryAction = document.querySelector('#primaryAction');
  if (primaryAction) {
    const primary = {
      overview: { action: 'new-event', label: '新建日程' },
      calendar: { action: 'new-event', label: '新建日程' },
      projects: { action: 'new-project', label: '新建项目' },
      ledger: { action: 'new-transaction', label: '记一笔' },
    }[current];
    primaryAction.dataset.action = primary.action;
    primaryAction.dataset.date = '';
    primaryAction.innerHTML = `${icon('plus', 18)}<span>${primary.label}</span>`;
  }
  document.title = `${ROUTE_TITLES[current]} · 时迹`;
}

function renderApp() {
  state = state || loadState();
  applyTheme(state.settings.theme);
  renderChrome();
  const root = document.querySelector('#viewRoot');
  if (!root) return;
  const animate = lastRenderedView !== ui.view;
  lastRenderedView = ui.view;
  let body = '';
  if (ui.view === 'overview') body = renderOverview();
  else if (ui.view === 'calendar') body = renderCalendar();
  else if (ui.view === 'projects') body = renderProjects();
  else body = renderLedger();
  root.innerHTML = `<div class="${animate ? 'view-enter' : ''}">${body}</div>`;
  root.setAttribute('aria-label', `${ROUTE_TITLES[ui.view]}视图`);
}

/* ---------- Overview ---------- */
function renderOverview() {
  const today = todayStr();
  const todayEvents = eventsOn(state, today);
  const allDay = todayEvents.filter((event) => event.allDay).length;
  const eventDone = todayEvents.filter((event) => event.done).length;
  const nextEvent = todayEvents.find((event) => !event.done);
  const week = weeklySpend(state, today, 7);
  const weekTotal = roundMoney(week.reduce((sum, day) => sum + day.total, 0));
  const maxWeek = Math.max(1, ...week.map((day) => day.total));
  const budget = budgetSummary(state, monthKey(today));
  const expenseTotal = sumTransactions(budget.transactions, 'expense');
  const incomeTotal = budget.income;
  const projects = [...state.projects].sort(
    (a, b) => projectOrder(a) - projectOrder(b) || diffDays(b.startDate, a.startDate),
  );
  const activeCount = state.projects.filter((project) => project.status === 'active').length;
  const pausedCount = state.projects.filter((project) => project.status === 'paused').length;
  const projectsDone = state.projects.filter((project) => project.status === 'done').length;
  const eventDoneRatio = todayEvents.length ? (eventDone / todayEvents.length) * 100 : 0;
  const budgetPct = budget.budget > 0 ? Math.min(100, budget.percent) : 0;
  const balanceRatio =
    incomeTotal + expenseTotal > 0 ? (incomeTotal / (incomeTotal + expenseTotal)) * 100 : 0;
  const heroTitle = todayEvents.length
    ? `今天有 ${todayEvents.length} 件安排，一件一件来。`
    : '今天没有安排，慢慢来。';
  const heroLine = nextEvent
    ? `下一项 · ${nextEvent.allDay ? '全天' : nextEvent.start} ${esc(nextEvent.title)}`
    : todayEvents.length
      ? '今天的安排都完成了，给自己留一点空白。'
      : '今天还没有安排，可以安排一件想做的事。';

  const agendaRows = todayEvents
    .map((event) => {
      const project = event.projectId ? projectById(event.projectId) : null;
      const time = event.allDay
        ? '<strong>全天</strong><span>All day</span>'
        : `<strong>${esc(event.start)}</strong><span>${esc(event.end)}</span>`;
      const metaParts = [
        project
          ? `<span class="project-inline"><i class="dot" style="background:${project.color}"></i>${esc(
              project.name,
            )}</span>`
          : '个人安排',
        event.note ? esc(event.note) : null,
      ].filter(Boolean);
      return `<div class="agenda-row ${event.done ? 'is-done' : ''}">
        <button class="check-btn" type="button" data-action="toggle-event" data-id="${esc(
          event.id,
        )}" aria-pressed="${event.done}" aria-label="${
          event.done ? '标记为未完成' : '标记为已完成'
        }：${esc(event.title)}">${icon('check', 13)}</button>
        <div class="agenda-time">${time}</div>
        <button class="agenda-main" type="button" data-action="edit-event" data-id="${esc(
          event.id,
        )}">
          <span class="agenda-title">${esc(event.title)}</span>
          <span class="agenda-meta">${metaParts.join(' · ')}</span>
          ${event.done ? doneStamp(event.completedAt) : ''}
        </button>
      </div>`;
    })
    .join('');

  const agendaEmpty = `<div class="empty-state compact">
    <span class="empty-icon">${icon('calendar-plus', 22)}</span>
    <h4>今天还没有安排</h4>
    <p>留一点空白也很好，或者安排一件期待的事。</p>
    <div class="empty-actions"><button class="btn subtle small" type="button" data-action="new-event">${icon(
      'plus',
      15,
    )} 新建日程</button></div>
  </div>`;

  const bars = week
    .map((day) => {
      const height = day.total > 0 ? Math.max(10, (day.total / maxWeek) * 100) : 4;
      const isToday = day.date === today;
      return `<div class="bar-col ${isToday ? 'is-today' : ''}" title="${dayLabel(day.date)} · ${moneySmart(
        day.total,
      )}">
        <div class="bar-track"><span class="bar-fill" style="height:${height.toFixed(1)}%"></span></div>
        <span class="bar-label">${isToday ? '今' : weekdayNarrow(day.date)}</span>
      </div>`;
    })
    .join('');

  const overviewProjects = projects.slice(0, 4);
  const projectRows = overviewProjects
    .map((project) => {
      const stats = projectStats(state, project, today);
      const pct = Math.round(projectProgress(project) * 100);
      return `<button class="project-mini" type="button" data-action="edit-project" data-id="${esc(
        project.id,
      )}">
        <i class="project-color" style="--project-color:${project.color}"></i>
        <span class="project-mini-body">
          <span class="project-mini-head">
            <span class="project-mini-title">${esc(project.name)}</span>
            ${statusPill(project.status)}
          </span>
          <span class="project-mini-meta">
            <span>进度 ${pct}% · 任务 ${stats.taskDone}/${stats.taskTotal}</span>
            <span>${
              stats.budget > 0
                ? `${moneySmart(stats.spent)} / ${moneySmart(stats.budget)}`
                : `支出 ${moneySmart(stats.spent)}`
            }</span>
          </span>
          <span class="progress" aria-hidden="true"><span style="width:${pct}%"></span></span>
        </span>
      </button>`;
    })
    .join('');

  const catItems = categoryBreakdown(budget.transactions, 'expense', 5);
  const catHtml =
    expenseTotal > 0
      ? renderDonut(catItems, expenseTotal, '本月支出')
      : `<div class="empty-state compact">
          <span class="empty-icon">${icon('wallet', 22)}</span>
          <h4>本月还没有支出</h4>
          <p>记下第一笔，支出构成会出现在这里。</p>
          <div class="empty-actions"><button class="btn subtle small" type="button" data-action="new-transaction">记一笔</button></div>
        </div>`;

  const projectsPanelEmpty = `<div class="empty-state compact">
    <span class="empty-icon">${icon('folder', 22)}</span>
    <h4>还没有项目</h4>
    <p>把正在做的事建成项目，关联日程和费用。</p>
    <div class="empty-actions"><button class="btn subtle small" type="button" data-action="new-project">${icon(
      'plus',
      15,
    )} 新建项目</button></div>
  </div>`;

  const todayDate = new Date(`${today}T00:00:00`);
  return `<div class="overview">
    <section class="hero-grid" aria-label="今日概览">
      <article class="hero-card">
        <div class="hero-copy">
          <p class="hero-eyebrow">${fullDateLabel(today)}</p>
          <h2>${heroTitle}</h2>
          <p class="hero-next">${heroLine}</p>
          <div class="hero-cta">
            <button class="hero-btn solid" type="button" data-action="new-event">${icon('plus', 16)} 新建日程</button>
            <button class="hero-btn ghost" type="button" data-action="new-transaction">${icon('wallet', 16)} 记一笔</button>
          </div>
        </div>
        <div class="hero-date-art" aria-hidden="true">
          <span class="hero-ring"></span>
          <span class="hero-month">${todayDate.getMonth() + 1}月</span>
          <span class="hero-day">${todayDate.getDate()}</span>
          <span class="hero-week">${weekdayLong(today)}</span>
        </div>
      </article>
      <div class="stat-grid">
        ${statCard({
          tone: 'teal',
          label: '今日安排',
          iconName: 'calendar',
          value: String(todayEvents.length),
          unit: '件',
          sub: todayEvents.length
            ? `已完成 ${eventDone} 件 · 待办 ${todayEvents.length - eventDone} 件${
                allDay ? ` · 全天 ${allDay} 件` : ''
              }`
            : '今天还没有安排',
          bar: eventDoneRatio,
          fx: 'event',
        })}
        ${statCard({
          tone: 'blue',
          label: '进行中项目',
          iconName: 'folder',
          value: String(activeCount),
          unit: '个',
          sub: state.projects.length
            ? `${pausedCount} 个已暂停 · ${projectsDone} 个已完成`
            : '还没有项目，从一个小计划开始',
          bar: state.projects.length ? (activeCount / state.projects.length) * 100 : 0,
        })}
        ${statCard({
          tone: budget.budget > 0 && budget.expense > budget.budget ? 'red' : 'amber',
          label: '本月支出',
          iconName: 'wallet',
          value: moneyWhole(budget.expense),
          sub: budget.budget > 0
            ? `预算 ${moneyWhole(budget.budget)} · 已用 ${Math.round(budget.percent)}%${
                budget.expense > budget.budget ? '，已超支' : ''
              }`
            : '尚未设置月预算',
          bar: budgetPct,
          fx: 'expense',
        })}
        ${statCard({
          tone: budget.balance >= 0 ? 'green' : 'red',
          label: '本月结余',
          iconName: budget.balance >= 0 ? 'trending-up' : 'trending-down',
          value: signedMoney(budget.balance),
          sub: `收入 ${moneyWhole(incomeTotal)} · 支出 ${moneyWhole(expenseTotal)}`,
          bar: balanceRatio,
        })}
      </div>
    </section>

    <div class="overview-grid">
      <section class="panel" aria-labelledby="overviewAgendaTitle">
        <div class="panel-head">
          <div>
            <p class="panel-kicker">TODAY</p>
            <h3 id="overviewAgendaTitle">今日安排 <span class="count-badge">${todayEvents.length}</span></h3>
          </div>
          <a class="text-link" href="#calendar">查看日历 ${icon('arrow-right', 14)}</a>
        </div>
        ${todayEvents.length ? `<div class="agenda-list">${agendaRows}</div>` : agendaEmpty}
      </section>

      <section class="panel" aria-labelledby="overviewWeekTitle">
        <div class="panel-head">
          <div>
            <p class="panel-kicker">LAST 7 DAYS</p>
            <h3 id="overviewWeekTitle">近 7 天支出</h3>
          </div>
          <a class="text-link" href="#ledger">明细 ${icon('arrow-right', 14)}</a>
        </div>
        <div class="week-spend-total"><strong>${moneySmart(weekTotal)}</strong><span>近 7 天累计支出</span></div>
        <div class="mini-bars" role="img" aria-label="近 7 天每日支出柱状图">${bars}</div>
      </section>

      <section class="panel overview-projects" aria-labelledby="overviewProjectsTitle">
        <div class="panel-head">
          <div>
            <p class="panel-kicker">PROJECTS</p>
            <h3 id="overviewProjectsTitle">项目进度</h3>
          </div>
          <a class="text-link" href="#projects">全部项目 ${icon('arrow-right', 14)}</a>
        </div>
        ${projects.length ? `<div class="project-list">${projectRows}</div>` : projectsPanelEmpty}
      </section>

      <section class="panel overview-categories" aria-labelledby="overviewCategoriesTitle">
        <div class="panel-head">
          <div>
            <p class="panel-kicker">CATEGORIES</p>
            <h3 id="overviewCategoriesTitle">本月支出构成</h3>
          </div>
          <span class="panel-note">${monthLabel(monthKey(today))}</span>
        </div>
        ${catHtml}
      </section>
    </div>
  </div>`;
}

/* ---------- Calendar ---------- */
function renderCalendar() {
  const today = todayStr();
  const mode = ui.calendarMode;
  const anchor = ui.calendarAnchor || today;
  const selected = ui.selectedDate || today;
  const week = weekDates(anchor);
  const title = mode === 'month' ? monthLabel(monthKey(anchor)) : formatDateRange(week[0], week[6]);
  const controls = `<div class="view-actions">
    <div class="period-nav">
      <button class="icon-btn" type="button" data-action="calendar-prev" aria-label="${
        mode === 'month' ? '上个月' : '上一周'
      }">${icon('chevron-left', 20)}</button>
      <button class="icon-btn" type="button" data-action="calendar-next" aria-label="${
        mode === 'month' ? '下个月' : '下一周'
      }">${icon('chevron-right', 20)}</button>
      <button class="btn subtle small" type="button" data-action="calendar-today">回到今天</button>
    </div>
    <div class="segmented" role="group" aria-label="日历视图">
      <button type="button" class="${mode === 'month' ? 'active' : ''}" data-action="set-calendar-mode" data-mode="month" aria-pressed="${
        mode === 'month'
      }">月</button>
      <button type="button" class="${mode === 'week' ? 'active' : ''}" data-action="set-calendar-mode" data-mode="week" aria-pressed="${
        mode === 'week'
      }">周</button>
    </div>
  </div>`;

  if (mode === 'week') {
    const dayColumns = week
      .map((date) => {
        const events = eventsOn(state, date);
        const eventHtml = events
          .map((event) => {
            const project = event.projectId ? projectById(event.projectId) : null;
            return `<button class="week-event ${event.done ? 'is-done' : ''}" type="button" style="${eventVars(
              event,
            )}" data-action="edit-event" data-id="${esc(event.id)}" aria-label="编辑日程：${esc(
              event.title,
            )}">
              <span class="week-event-body">
                <span class="week-event-time">${esc(eventShortTime(event))}</span>
                <span class="week-event-title">${esc(event.title)}</span>
                <span class="week-event-project">${
                  project
                    ? `<i class="dot" style="background:${project.color}"></i>${esc(project.name)}`
                    : '个人安排'
                }</span>
              </span>
            </button>`;
          })
          .join('');
        return `<div class="week-day ${date === selected ? 'is-selected' : ''} ${
          date === today ? 'is-today' : ''
        }">
          <div class="week-day-head">
            <button class="week-day-datebtn" type="button" data-action="select-day" data-date="${date}" aria-label="查看 ${fullDateLabel(
              date,
            )} 的安排">
              <span class="week-day-week">${weekdayShort(date)}</span>
              <span class="week-day-date">${Number(date.slice(8, 10))}</span>
            </button>
            <button class="icon-btn small" type="button" data-action="new-event-date" data-date="${date}" aria-label="在 ${dayLabel(
              date,
            )} 新建日程">${icon('plus', 16)}</button>
          </div>
          <div class="week-day-events">${
            eventHtml || '<p class="week-day-empty">暂无安排</p>'
          }</div>
        </div>`;
      })
      .join('');
    return `<div class="view-stack">
      <div class="view-head">
        <div>
          <p class="eyebrow">CALENDAR</p>
          <h2>${esc(title)}</h2>
          <p class="view-sub">一周安排一览，点日期定位当天，点日程可编辑。</p>
        </div>
        ${controls}
      </div>
      <div class="week-scroll"><div class="week-grid">${dayColumns}</div></div>
    </div>`;
  }

  const cells = monthCells(anchor);
  const grid = cells
    .map((cell) => {
      const events = eventsOn(state, cell.date);
      const shown = events.slice(0, 3);
      const extra = events.length - shown.length;
      const pills = shown
        .map(
          (event) => `<button class="event-pill ${event.done ? 'is-done' : ''}" type="button" style="${eventVars(
            event,
          )}" data-action="edit-event" data-id="${esc(event.id)}" title="${esc(
            `${eventShortTime(event)} ${event.title}`,
          )}">
            <span class="ev-time">${esc(eventShortTime(event))}</span>
            <span class="ev-title">${esc(event.title)}</span>
          </button>`,
        )
        .join('');
      const cellClass = [
        'day-cell',
        cell.inMonth ? '' : 'is-outside',
        cell.date === selected ? 'is-selected' : '',
        cell.date === today ? 'is-today' : '',
      ]
        .filter(Boolean)
        .join(' ');
      const ariaDate = `${fullDateLabel(cell.date)}${events.length ? `，${events.length} 项安排` : ''}`;
      return `<div class="${cellClass}" data-action="select-day" data-date="${cell.date}">
        <button class="day-num" type="button" data-action="select-day" data-date="${
          cell.date
        }" aria-label="${ariaDate}" aria-pressed="${cell.date === selected}" ${
          cell.date === today ? 'aria-current="date"' : ''
        }><time datetime="${cell.date}">${Number(cell.date.slice(8, 10))}</time></button>
        <div class="cell-events">${pills}${
          extra > 0
            ? `<button class="more-events" type="button" data-action="select-day" data-date="${cell.date}" aria-label="查看 ${dayLabel(
                cell.date,
              )} 的另外 ${extra} 项安排">+${extra} 项</button>`
            : ''
        }</div>
      </div>`;
    })
    .join('');

  const selectedEvents = eventsOn(state, selected);
  const dayExpense = sumTransactions(transactionsOn(state, selected), 'expense');
  const dayEventsHtml = selectedEvents
    .map((event) => {
      const project = event.projectId ? projectById(event.projectId) : null;
      return `<div class="day-event ${event.done ? 'is-done' : ''}" style="${eventVars(event)}">
        <button class="check-btn" type="button" data-action="toggle-event" data-id="${esc(
          event.id,
        )}" aria-pressed="${event.done}" aria-label="${
          event.done ? '标记为未完成' : '标记为已完成'
        }：${esc(event.title)}">${icon('check', 13)}</button>
        <button class="day-event-main" type="button" data-action="edit-event" data-id="${esc(
          event.id,
        )}">
          <span class="day-event-title">${esc(event.title)}</span>
          <span class="day-event-meta">${esc(eventTimeText(event))}${
            project
              ? ` · <span class="project-inline"><i class="dot" style="background:${project.color}"></i>${esc(
                  project.name,
                )}</span>`
              : ' · 个人安排'
          }</span>
          ${event.note ? `<span class="day-event-note">${esc(event.note)}</span>` : ''}
          ${event.done ? doneStamp(event.completedAt) : ''}
        </button>
      </div>`;
    })
    .join('');

  const dayListHtml = selectedEvents.length
    ? `<div class="day-panel-list">${dayEventsHtml}</div>`
    : `<div class="day-panel-list"><div class="empty-state compact">
        <span class="empty-icon">${icon('calendar-plus', 22)}</span>
        <h4>这一天还没有安排</h4>
        <p>点右上角的加号，为这一天留个位置。</p>
        <div class="empty-actions"><button class="btn subtle small" type="button" data-action="new-event-date" data-date="${selected}">${icon(
          'plus',
          15,
        )} 新建日程</button></div>
      </div></div>`;

  return `<div class="view-stack">
    <div class="view-head">
      <div>
        <p class="eyebrow">CALENDAR</p>
        <h2>${esc(title)}</h2>
        <p class="view-sub">点日期查看当天安排，点日程可编辑。</p>
      </div>
      ${controls}
    </div>
    <div class="calendar-layout">
      <section class="calendar-panel" data-fx="event" aria-label="${monthLabel(monthKey(anchor))} 月历">
        <div class="weekday-row" aria-hidden="true">
          ${WEEKDAYS.map(
            (day, index) => `<span class="weekday ${index >= 5 ? 'is-weekend' : ''}">${day}</span>`,
          ).join('')}
        </div>
        <div class="calendar-grid">${grid}</div>
      </section>
      <aside class="day-panel" aria-label="${dayLabel(selected)} 的当天安排">
        <div class="day-panel-head">
          <div>
            <p class="eyebrow">${relativeDayLabel(selected, today)}</p>
            <h3>${dayLabel(selected)}</h3>
            <p class="day-week">${weekdayLong(selected)}</p>
          </div>
          <button class="icon-btn" type="button" data-action="new-event-date" data-date="${selected}" aria-label="在 ${dayLabel(
            selected,
          )} 新建日程">${icon('plus', 19)}</button>
        </div>
        ${dayListHtml}
        <div class="day-expense">
          <span>${icon('wallet', 15)} 当日支出</span>
          <span><strong>${moneySmart(dayExpense)}</strong>
            <button class="text-link" type="button" data-action="new-transaction-date" data-date="${selected}">记一笔</button>
          </span>
        </div>
      </aside>
    </div>
  </div>`;
}

/* ---------- Projects ---------- */
function renderProjects() {
  const today = todayStr();
  const filters = [
    { key: 'all', label: '全部', count: state.projects.length },
    {
      key: 'active',
      label: PROJECT_STATUS.active,
      count: state.projects.filter((project) => project.status === 'active').length,
    },
    {
      key: 'paused',
      label: PROJECT_STATUS.paused,
      count: state.projects.filter((project) => project.status === 'paused').length,
    },
    {
      key: 'done',
      label: PROJECT_STATUS.done,
      count: state.projects.filter((project) => project.status === 'done').length,
    },
  ];
  if (!filters.some((filter) => filter.key === ui.projectFilter)) ui.projectFilter = 'all';
  const sorted = [...state.projects].sort(
    (a, b) => projectOrder(a) - projectOrder(b) || diffDays(b.startDate, a.startDate),
  );
  const visible =
    ui.projectFilter === 'all'
      ? sorted
      : sorted.filter((project) => project.status === ui.projectFilter);

  const cards = visible
    .map((project) => {
      const stats = projectStats(state, project, today);
      const pct = Math.round(projectProgress(project) * 100);
      let timing = '';
      if (project.status === 'done') timing = ' · 已完成';
      else if (stats.overdue) timing = ` · <span class="overdue-text">已逾期 ${Math.abs(stats.daysLeft)} 天</span>`;
      else if (stats.daysLeft === 0) timing = ' · 今天截止';
      else timing = ` · 还剩 ${stats.daysLeft} 天`;
      const budgetText =
        stats.budget > 0
          ? `${moneySmart(stats.spent)} / ${moneySmart(stats.budget)}`
          : `已支出 ${moneySmart(stats.spent)}`;
      const budgetLabel = stats.budget > 0 ? `预算使用 ${Math.round(stats.budgetPercent)}%` : '未设置预算';
      return `<article class="project-card" style="--project-color:${project.color}">
        <div class="project-top">
          <span class="project-status status-${project.status}"><i class="status-dot"></i>${
            PROJECT_STATUS[project.status]
          }</span>
          <div class="project-card-actions">
            <button class="icon-btn small" type="button" data-action="edit-project" data-id="${esc(
              project.id,
            )}" aria-label="编辑项目：${esc(project.name)}">${icon('pencil', 16)}</button>
            <button class="icon-btn small danger-ghost" type="button" data-action="delete-project" data-id="${esc(
              project.id,
            )}" aria-label="删除项目：${esc(project.name)}">${icon('trash', 16)}</button>
          </div>
        </div>
        <div class="project-heading">
          <button class="project-title-btn" type="button" data-action="edit-project" data-id="${esc(
            project.id,
          )}">${esc(project.name)}</button>
          <p class="project-desc">${esc(project.description || '未填写项目说明')}</p>
        </div>
        <div class="project-date">${icon('calendar', 14)} <span>${formatDateRange(
          project.startDate,
          project.endDate,
        )}${timing}</span></div>
        <div class="project-metrics">
          <div class="metric">
            <div class="metric-row"><span class="metric-label">任务进度</span><span class="metric-value">${stats.taskDone}/${
              stats.taskTotal
            }</span></div>
            <div class="progress" role="img" aria-label="任务完成 ${pct}%"><span style="width:${pct}%"></span></div>
          </div>
          <div class="metric">
            <div class="metric-row"><span class="metric-label">项目预算</span><span class="metric-value ${
              stats.overBudget ? 'over' : ''
            }">${budgetText}</span></div>
            <div class="progress budget ${stats.overBudget ? 'over' : ''}" role="img" aria-label="${budgetLabel}"><span style="width:${
              stats.budget > 0 ? Math.min(100, stats.budgetPercent).toFixed(1) : 0
            }%"></span></div>
          </div>
        </div>
        <div class="project-foot">
          <span>${icon('calendar', 14)} ${stats.eventsCount} 项日程</span>
          <span>${icon('wallet', 14)} ${stats.txCount} 笔账目</span>
          <button class="text-link" type="button" data-action="view-project-ledger" data-id="${esc(
            project.id,
          )}">查看账目 ${icon('arrow-right', 13)}</button>
        </div>
      </article>`;
    })
    .join('');

  const empty = !state.projects.length
    ? `<div class="panel"><div class="empty-state">
        <span class="empty-icon">${icon('folder', 22)}</span>
        <h4>还没有项目</h4>
        <p>把正在做的事建成项目，关联日程和费用，进度和预算就清楚了。</p>
        <div class="empty-actions"><button class="btn primary small" type="button" data-action="new-project">${icon(
          'plus',
          16,
        )} 新建项目</button></div>
      </div></div>`
    : `<div class="panel"><div class="empty-state">
        <span class="empty-icon">${icon('inbox', 22)}</span>
        <h4>这个状态下没有项目</h4>
        <p>换一个筛选条件，或者新建一个项目。</p>
        <div class="empty-actions">
          <button class="btn subtle small" type="button" data-action="filter-projects" data-filter="all">查看全部项目</button>
          <button class="btn primary small" type="button" data-action="new-project">${icon('plus', 16)} 新建项目</button>
        </div>
      </div></div>`;

  return `<div class="view-stack">
    <div class="view-head">
      <div>
        <p class="eyebrow">PROJECTS</p>
        <h2>项目清单</h2>
        <p class="view-sub">用任务进度和预算，追踪每一个正在推进的计划。</p>
      </div>
    </div>
    <div class="view-toolbar">
      <div class="filter-chips" role="group" aria-label="按状态筛选项目">
        ${filters
          .map(
            (filter) => `<button class="chip ${ui.projectFilter === filter.key ? 'active' : ''}" type="button" data-action="filter-projects" data-filter="${
              filter.key
            }" aria-pressed="${ui.projectFilter === filter.key}">${filter.label}<span>${filter.count}</span></button>`,
          )
          .join('')}
      </div>
      <span class="toolbar-note">共 ${visible.length} 个项目</span>
    </div>
    ${visible.length ? `<div class="project-grid">${cards}</div>` : empty}
  </div>`;
}

/* ---------- Ledger ---------- */
function ledgerHasNarrowing() {
  return ui.ledgerType !== 'all' || ui.ledgerProject !== 'all' || ui.ledgerQuery.trim() !== '';
}

function projectFiltered(list) {
  if (ui.ledgerProject === 'all') return list;
  if (ui.ledgerProject === 'none') return list.filter((item) => !item.projectId);
  return list.filter((item) => item.projectId === ui.ledgerProject);
}

function ledgerFiltered() {
  let list = projectFiltered(monthTransactions(state, ui.ledgerMonth));
  if (ui.ledgerType !== 'all') list = list.filter((transaction) => transaction.type === ui.ledgerType);
  const query = ui.ledgerQuery.trim().toLowerCase();
  if (query) {
    list = list.filter((transaction) => {
      const project = transaction.projectId ? projectById(transaction.projectId) : null;
      return `${transaction.note} ${transaction.category} ${project?.name || ''} ${transaction.amount}`
        .toLowerCase()
        .includes(query);
    });
  }
  return list.sort(
    (a, b) => b.date.localeCompare(a.date) || b.createdAt - a.createdAt,
  );
}

function ledgerGroupLabel(date, today) {
  if (date === today) return `今天 · ${dayLabel(date)}`;
  if (date === addDays(today, -1)) return `昨天 · ${dayLabel(date)}`;
  const yearPrefix = date.slice(0, 4) === today.slice(0, 4) ? '' : `${date.slice(0, 4)}年`;
  return `${yearPrefix}${dayLabel(date)} ${weekdayShort(date)}`;
}

function ledgerRowHtml(transaction) {
  const meta = categoryMeta(transaction.category);
  const project = transaction.projectId ? projectById(transaction.projectId) : null;
  const title = transaction.note || transaction.category;
  const metaText = [transaction.note ? transaction.category : null, project ? project.name : '未关联项目']
    .filter(Boolean)
    .join(' · ');
  const sign = transaction.type === 'income' ? '+' : '-';
  return `<div class="tx-row">
    <span class="cat-icon" style="--cat-color:${meta.color}">${icon(meta.icon, 18)}</span>
    <button class="tx-main" type="button" data-action="edit-transaction" data-id="${esc(
      transaction.id,
    )}" aria-label="编辑账目：${esc(title)}">
      <span class="tx-title">${esc(title)}</span>
      <span class="tx-meta">${esc(metaText)}</span>
    </button>
    <span class="tx-amount ${transaction.type}">${sign}${moneySmart(transaction.amount)}</span>
    <button class="icon-btn small danger-ghost tx-delete" type="button" data-action="delete-transaction" data-id="${esc(
      transaction.id,
    )}" aria-label="删除账目：${esc(title)}">${icon('trash', 16)}</button>
  </div>`;
}

function emptyLedgerHtml(hasNarrowing) {
  if (hasNarrowing) {
    return `<div class="empty-state compact">
      <span class="empty-icon">${icon('search', 22)}</span>
      <h4>没有匹配的账目</h4>
      <p>换个关键词，或清除类型、项目筛选后再看看。</p>
      <div class="empty-actions"><button class="btn subtle small" type="button" data-action="clear-ledger-filters">清除筛选</button></div>
    </div>`;
  }
  return `<div class="empty-state">
    <span class="empty-icon">${icon('wallet', 22)}</span>
    <h4>这个月还没有账目</h4>
    <p>把每一笔记下来，预算和分类支出会随更新。</p>
    <div class="empty-actions"><button class="btn primary small" type="button" data-action="new-transaction">${icon(
      'plus',
      16,
    )} 记一笔</button></div>
  </div>`;
}

function ledgerListHtml(list) {
  if (!list.length) return emptyLedgerHtml(ledgerHasNarrowing());
  const today = todayStr();
  const groups = new Map();
  for (const transaction of list) {
    if (!groups.has(transaction.date)) groups.set(transaction.date, []);
    groups.get(transaction.date).push(transaction);
  }
  const html = [...groups.entries()]
    .map(([date, items]) => {
      const expense = sumTransactions(items, 'expense');
      const income = sumTransactions(items, 'income');
      const parts = [];
      if (ui.ledgerType !== 'income' && expense > 0) parts.push(`支出 ${moneySmart(expense)}`);
      if (ui.ledgerType !== 'expense' && income > 0) parts.push(`收入 ${moneySmart(income)}`);
      return `<section class="tx-day-group" aria-label="${esc(ledgerGroupLabel(date, today))}">
        <div class="tx-day-head"><strong>${esc(ledgerGroupLabel(date, today))}</strong><span class="tx-day-total">${parts.join(
          ' · ',
        )}</span></div>
        ${items.map(ledgerRowHtml).join('')}
      </section>`;
    })
    .join('');
  return `<div class="tx-list">${html}</div>`;
}

function refreshLedgerList() {
  const listEl = document.querySelector('#txList');
  if (!listEl) return;
  const list = ledgerFiltered();
  listEl.innerHTML = ledgerListHtml(list);
  const count = document.querySelector('#txCount');
  if (count) count.textContent = String(list.length);
  const clearButton = document.querySelector('.search-clear');
  if (clearButton) clearButton.hidden = !ui.ledgerQuery;
}

function renderLedger() {
  if (
    ui.ledgerProject !== 'all' &&
    ui.ledgerProject !== 'none' &&
    !projectById(ui.ledgerProject)
  ) {
    ui.ledgerProject = 'all';
  }
  const today = todayStr();
  const currentMonth = monthKey(today);
  const budget = budgetSummary(state, ui.ledgerMonth);
  const over = budget.budget > 0 && budget.expense > budget.budget;
  const progressWidth = budget.budget > 0 ? Math.min(100, budget.percent) : 0;
  const list = ledgerFiltered();
  const monthList = projectFiltered(monthTransactions(state, ui.ledgerMonth));
  const expenseTotal = sumTransactions(monthList, 'expense');
  const catItems = categoryBreakdown(monthList, 'expense', 5);
  const categoryHtml =
    expenseTotal > 0
      ? renderDonut(catItems, expenseTotal, '筛选支出')
      : `<div class="empty-state compact">
          <span class="empty-icon">${icon('wallet', 22)}</span>
          <h4>还没有支出</h4>
          <p>记一笔支出后，这里会按分类显示占比。</p>
        </div>`;
  let budgetCopy = '';
  if (budget.budget > 0) {
    budgetCopy = over
      ? `<span class="over-text">已超出预算 ${moneySmart(budget.expense - budget.budget)}</span> · 已用 ${Math.round(
          budget.percent,
        )}%`
      : `还剩 <strong>${moneySmart(budget.remaining)}</strong> 可用 · 已用 ${Math.round(
          budget.percent,
        )}%`;
  } else {
    budgetCopy = `花钱有数，先设置一个月度预算。 <button class="text-link" type="button" data-action="open-settings">去设置</button>`;
  }
  const projectFilterOptions = `<option value="all" ${ui.ledgerProject === 'all' ? 'selected' : ''}>全部项目</option>
    <option value="none" ${ui.ledgerProject === 'none' ? 'selected' : ''}>未关联项目</option>
    ${[...state.projects]
      .sort((a, b) => projectOrder(a) - projectOrder(b) || a.name.localeCompare(b.name, 'zh'))
      .map(
        (project) =>
          `<option value="${esc(project.id)}" ${
            ui.ledgerProject === project.id ? 'selected' : ''
          }>${esc(project.name)}</option>`,
      )
      .join('')}`;
  const typeButtons = [
    { key: 'all', label: '全部' },
    { key: 'expense', label: '支出' },
    { key: 'income', label: '收入' },
  ]
    .map(
      (type) => `<button type="button" class="${ui.ledgerType === type.key ? 'active' : ''}" data-action="set-ledger-type" data-type="${
        type.key
      }" aria-pressed="${ui.ledgerType === type.key}">${type.label}</button>`,
    )
    .join('');

  return `<div class="view-stack">
    <div class="view-head">
      <div>
        <p class="eyebrow">LEDGER</p>
        <h2>${monthLabel(ui.ledgerMonth)}</h2>
        <p class="view-sub">收入、支出和预算，都记在同一个地方。</p>
      </div>
      <div class="view-actions">
        <div class="period-nav">
          <button class="icon-btn" type="button" data-action="ledger-prev" aria-label="上个月">${icon(
            'chevron-left',
            20,
          )}</button>
          <button class="icon-btn" type="button" data-action="ledger-next" aria-label="下个月">${icon(
            'chevron-right',
            20,
          )}</button>
          ${ui.ledgerMonth !== currentMonth ? `<button class="btn subtle small" type="button" data-action="ledger-today">回到本月</button>` : ''}
        </div>
      </div>
    </div>
    <div class="ledger-layout">
      <section class="panel tx-panel" aria-labelledby="ledgerListTitle">
        <div class="panel-head">
          <div>
            <p class="panel-kicker">TRANSACTIONS</p>
            <h3 id="ledgerListTitle">收支明细 <span class="count-badge" id="txCount">${list.length}</span></h3>
          </div>
        </div>
        <div class="tx-toolbar">
          <div class="segmented" role="group" aria-label="账目类型">${typeButtons}</div>
          <select id="txProject" class="select-sm" aria-label="按项目筛选">${projectFilterOptions}</select>
          <div class="search-field">
            ${icon('search', 16)}
            <input id="txSearch" type="search" placeholder="搜索备注、分类、项目" aria-label="搜索账目" autocomplete="off" value="${esc(
              ui.ledgerQuery,
            )}">
            <button class="icon-btn small search-clear" type="button" data-action="clear-ledger-search" aria-label="清除搜索" ${
              ui.ledgerQuery ? '' : 'hidden'
            }>${icon('x', 15)}</button>
          </div>
        </div>
        <div id="txList">${ledgerListHtml(list)}</div>
      </section>
      <aside class="ledger-aside" aria-label="预算与支出构成">
        <section class="panel budget-panel" data-fx="expense" aria-labelledby="budgetTitle">
          <div class="panel-head">
            <div>
              <p class="panel-kicker">BUDGET</p>
              <h3 id="budgetTitle">本月预算</h3>
            </div>
            <button class="icon-btn small" type="button" data-action="open-settings" aria-label="设置月预算">${icon(
              'sliders',
              17,
            )}</button>
          </div>
          <div class="ledger-summary">
            <div class="summary-item"><span>收入</span><strong class="income">${moneySmart(
              budget.income,
            )}</strong></div>
            <div class="summary-item"><span>支出</span><strong>${moneySmart(budget.expense)}</strong></div>
            <div class="summary-item"><span>结余</span><strong class="${
              budget.balance < 0 ? 'negative' : ''
            }">${balanceMoney(budget.balance)}</strong></div>
          </div>
          <div class="budget-numbers">
            <strong>${moneySmart(budget.expense)}</strong>
            <span>${budget.budget > 0 ? `/ ${moneySmart(budget.budget)} 预算` : '本月未设预算'}</span>
          </div>
          <div class="budget-progress ${over ? 'over' : ''}" role="img" aria-label="${
            budget.budget > 0 ? `预算使用 ${Math.round(budget.percent)}%` : '尚未设置预算'
          }"><span style="width:${progressWidth.toFixed(1)}%"></span></div>
          <p class="budget-copy">${budgetCopy}</p>
        </section>
        <section class="panel category-panel" aria-labelledby="ledgerCategoryTitle">
          <div class="panel-head">
            <div>
              <p class="panel-kicker">CATEGORIES</p>
              <h3 id="ledgerCategoryTitle">支出构成</h3>
            </div>
            <span class="panel-note">${
              ui.ledgerProject === 'all' ? '本月' : ui.ledgerProject === 'none' ? '未关联项目' : '当前项目'
            }</span>
          </div>
          ${categoryHtml}
        </section>
      </aside>
    </div>
  </div>`;
}

/* ---------- Dialogs ---------- */
function syncModalOpenClass() {
  const open = document.querySelector('dialog.modal[open]');
  document.documentElement.classList.toggle('modal-open', Boolean(open));
}

function openDialog(html, size = 'md') {
  const root = document.querySelector('#modalRoot');
  if (!root) return null;
  const dialog = document.createElement('dialog');
  dialog.className = 'modal';
  dialog.dataset.size = size;
  const originEl = document.activeElement instanceof HTMLElement ? document.activeElement : null;
  if (originEl && originEl !== document.body) {
    const originRect = originEl.getBoundingClientRect();
    const originX = ((originRect.left + originRect.width / 2) / Math.max(1, globalThis.innerWidth)) * 100;
    const originY = ((originRect.top + originRect.height / 2) / Math.max(1, globalThis.innerHeight)) * 100;
    dialog.style.setProperty('--zoom-origin', `${originX.toFixed(1)}% ${originY.toFixed(1)}%`);
  }
  dialog.innerHTML = html;
  dialog.addEventListener('click', (event) => {
    if (event.target === dialog) closeDialog(dialog);
  });
  dialog.addEventListener('close', () => {
    dialog.remove();
    syncModalOpenClass();
  });
  root.appendChild(dialog);
  dialog.showModal();
  document.documentElement.classList.add('modal-open');
  return dialog;
}

function closeDialog(dialog) {
  if (dialog && dialog.open) dialog.close();
}

function closeAllDialogs() {
  pendingConfirm = null;
  document.querySelectorAll('dialog.modal[open]').forEach((dialog) => dialog.close());
}

function openConfirm({ title, message, confirmLabel = '确定', danger = false, onConfirm }) {
  pendingConfirm = onConfirm;
  const dialog = openDialog(
    `<div class="modal-card">
      <div class="modal-head">
        <div><p class="eyebrow">CONFIRM</p><h2>${esc(title)}</h2></div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body"><p class="confirm-copy">${message}</p></div>
      <div class="modal-foot">
        <div class="modal-foot-left"></div>
        <div class="modal-foot-right">
          <button class="btn subtle" type="button" data-action="close-modal">取消</button>
          <button class="btn ${danger ? 'danger' : 'primary'}" type="button" data-action="confirm-accept" autofocus>${esc(
            confirmLabel,
          )}</button>
        </div>
      </div>
    </div>`,
    'sm',
  );
  if (dialog) {
    dialog.addEventListener(
      'close',
      () => {
        pendingConfirm = null;
      },
      { once: true },
    );
  }
}

function clearFormErrors(form) {
  form.querySelectorAll('.field.has-error').forEach((field) => field.classList.remove('has-error'));
  form.querySelectorAll('[data-error-for]').forEach((error) => {
    error.hidden = true;
    error.innerHTML = '';
    const field = error.closest('[data-field]');
    field?.querySelectorAll('[aria-invalid]').forEach((input) => input.removeAttribute('aria-invalid'));
  });
}

function showFieldError(form, name, message) {
  const field = form.querySelector(`[data-field="${name}"]`);
  const error = form.querySelector(`[data-error-for="${name}"]`);
  if (field) field.classList.add('has-error');
  if (error) {
    error.hidden = false;
    error.innerHTML = `${icon('alert-triangle', 13)}<span>${esc(message)}</span>`;
  }
  const input = field?.querySelector('input:not([type="hidden"]), select, textarea');
  if (input) input.setAttribute('aria-invalid', 'true');
  return field || null;
}

function focusInvalidField(field) {
  const input = field?.querySelector('input:not([type="hidden"]), select, textarea');
  input?.focus();
}

/* ---------- Event dialog ---------- */
function openEventModal(id, options = {}) {
  const event = id ? state.events.find((item) => item.id === id) : null;
  if (id && !event) {
    toast('日程不存在，可能已经被删除。', 'danger');
    return;
  }
  const date = event?.date || (isDateStr(options.date) ? options.date : todayStr());
  const allDay = Boolean(event?.allDay);
  const start = event && !allDay ? event.start : '09:00';
  const end = event && !allDay ? event.end : '10:00';
  const dialog = openDialog(
    `<form data-form="event" data-id="${event ? esc(event.id) : ''}" novalidate>
      <div class="modal-card">
        <div class="modal-head">
          <div>
            <p class="eyebrow">SCHEDULE</p>
            <h2>${event ? '编辑日程' : '新建日程'}</h2>
          </div>
          <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
            'x',
            19,
          )}</button>
        </div>
        <div class="modal-body">
          <div class="field" data-field="title">
            <label for="eventTitle">标题 <span class="req">*</span></label>
            <input class="input" id="eventTitle" name="title" type="text" maxlength="80" required autocomplete="off" placeholder="例如：项目周会" value="${esc(
              event?.title || '',
            )}" autofocus>
            <p class="field-error" data-error-for="title" hidden></p>
          </div>
          <div class="field-row">
            <div class="field" data-field="date">
              <label for="eventDate">日期 <span class="req">*</span></label>
              <input class="input" id="eventDate" name="date" type="date" required value="${date}">
              <p class="field-error" data-error-for="date" hidden></p>
            </div>
            <div class="field" data-field="project">
              <label for="eventProject">关联项目</label>
              <select class="select" id="eventProject" name="projectId">${projectOptions(
                event?.projectId || '',
              )}</select>
            </div>
          </div>
          <div class="field" data-field="allDay">
            <label class="checkbox-line"><input type="checkbox" name="allDay" ${
              allDay ? 'checked' : ''
            }> 全天安排</label>
          </div>
          <div class="field-row time-row ${allDay ? 'is-hidden' : ''}" data-time-row>
            <div class="field" data-field="start">
              <label for="eventStart">开始时间</label>
              <input class="input" id="eventStart" name="start" type="time" value="${esc(start)}">
              <p class="field-error" data-error-for="start" hidden></p>
            </div>
            <div class="field" data-field="end">
              <label for="eventEnd">结束时间</label>
              <input class="input" id="eventEnd" name="end" type="time" value="${esc(end)}">
              <p class="field-error" data-error-for="end" hidden></p>
            </div>
          </div>
          <div class="field" data-field="note">
            <label for="eventNote">备注</label>
            <textarea class="textarea" id="eventNote" name="note" rows="3" maxlength="600" placeholder="补充地点、准备事项或想法…">${esc(
              event?.note || '',
            )}</textarea>
          </div>
          <label class="checkbox-line"><input type="checkbox" name="done" ${
            event?.done ? 'checked' : ''
          }> 已完成</label>
        </div>
        <div class="modal-foot">
          <div class="modal-foot-left">${
            event
              ? `<button class="btn ghost small" type="button" data-action="delete-event" data-id="${esc(
                  event.id,
                )}">${icon('trash', 15)} 删除日程</button>`
              : ''
          }</div>
          <div class="modal-foot-right">
            <button class="btn subtle" type="button" data-action="close-modal">取消</button>
            <button class="btn primary" type="submit">${event ? '保存修改' : '创建日程'}</button>
          </div>
        </div>
      </div>
    </form>`,
  );
  if (dialog) {
    dialog.addEventListener('close', () => syncModalOpenClass());
  }
}

function submitEventForm(form) {
  clearFormErrors(form);
  const data = new FormData(form);
  const fromRect = form.querySelector('button[type="submit"]')?.getBoundingClientRect();
  const editingId = form.dataset.id || '';
  const title = String(data.get('title') || '').trim();
  const date = String(data.get('date') || '');
  const allDay = data.get('allDay') === 'on';
  const start = allDay ? '00:00' : String(data.get('start') || '');
  const end = allDay ? '23:59' : String(data.get('end') || '');
  const projectValue = String(data.get('projectId') || '');
  const projectId = projectValue && projectById(projectValue) ? projectValue : null;
  const note = String(data.get('note') || '').trim().slice(0, 600);
  const done = data.get('done') === 'on';
  let firstInvalid = null;
  const addError = (name, message) => {
    const field = showFieldError(form, name, message);
    if (field && !firstInvalid) firstInvalid = field;
  };

  if (!title) addError('title', '给日程起一个标题。');
  if (!isDateStr(date)) addError('date', '请选择有效日期。');
  if (!allDay) {
    const timePattern = /^([01]\d|2[0-3]):[0-5]\d$/;
    if (!timePattern.test(start)) addError('start', '请选择开始时间。');
    if (!timePattern.test(end)) addError('end', '请选择结束时间。');
    if (timePattern.test(start) && timePattern.test(end) && end <= start) {
      addError('end', '结束时间需晚于开始时间。');
    }
  }
  if (firstInvalid) {
    focusInvalidField(firstInvalid);
    return;
  }

  const index = editingId ? state.events.findIndex((item) => item.id === editingId) : -1;
  const existing = index >= 0 ? state.events[index] : null;
  const record = {
    id: existing?.id || editingId || uid('e'),
    title,
    date,
    start,
    end,
    allDay,
    projectId,
    note,
    done,
    completedAt: done ? existing?.completedAt || Date.now() : null,
    createdAt: existing?.createdAt ?? Date.now(),
  };
  if (index >= 0) state.events[index] = record;
  else state.events.push(record);
  if (ui.view === 'calendar') {
    ui.selectedDate = date;
    ui.calendarAnchor = date;
  }
  closeDialog(form.closest('dialog'));
  commit(existing ? '日程已更新' : '日程已创建');
  launchDroplet(fromRect, '[data-fx="event"]');
}

/* ---------- Project dialog ---------- */
function renderProjectTaskRows() {
  const list = document.querySelector('#draftTaskList');
  const count = document.querySelector('#taskCount');
  if (!list || !projectDraft) return;
  if (count) count.textContent = `${projectDraft.tasks.length} 项`;
  if (!projectDraft.tasks.length) {
    list.innerHTML = '<p class="task-empty">还没有任务。把项目拆成几个可完成的小步骤。</p>';
    return;
  }
  list.innerHTML = projectDraft.tasks
    .map(
      (task) => `<div class="task-row ${task.done ? 'is-done' : ''}" data-task-id="${esc(task.id)}">
        <label class="task-check">
          <input type="checkbox" data-task-toggle ${task.done ? 'checked' : ''} aria-label="标记任务完成：${esc(
            task.title,
          )}">
          <span class="check-box">${icon('check', 13)}</span>
        </label>
        <div class="task-main">
          <input class="task-title-input" type="text" maxlength="80" value="${esc(
            task.title,
          )}" data-task-title aria-label="任务标题">
          ${task.done ? doneStamp(task.completedAt) : ''}
        </div>
        <button class="icon-btn small danger-ghost" type="button" data-action="remove-draft-task" data-task-id="${esc(
          task.id,
        )}" aria-label="移除任务：${esc(task.title)}">${icon('trash', 15)}</button>
      </div>`,
    )
    .join('');
}

function addDraftTask() {
  const input = document.querySelector('#newTaskInput');
  if (!input || !projectDraft) return;
  const title = input.value.trim().slice(0, 80);
  if (!title) {
    input.focus();
    return;
  }
  projectDraft.tasks.push({ id: uid('task'), title, done: false });
  input.value = '';
  renderProjectTaskRows();
  input.focus();
}

function openProjectModal(id) {
  const project = id ? projectById(id) : null;
  if (id && !project) {
    toast('项目不存在，可能已经被删除。', 'danger');
    return;
  }
  const startDate = project?.startDate || todayStr();
  const endDate = project?.endDate || addDays(startDate, 30);
  projectDraft = {
    tasks: project ? project.tasks.map((task) => ({ ...task })) : [],
    color: project?.color || PROJECT_COLORS[0],
  };
  const colorSwatches = PROJECT_COLORS.map(
    (color) => `<label class="swatch" title="${color}">
      <input type="radio" name="color" value="${color}" ${
        color === projectDraft.color ? 'checked' : ''
      } aria-label="项目颜色 ${color}">
      <span class="swatch-dot" style="--swatch:${color}"><span class="swatch-check">${icon('check', 16)}</span></span>
    </label>`,
  ).join('');
  const statusOptions = Object.entries(PROJECT_STATUS)
    .map(
      ([key, label]) =>
        `<option value="${key}" ${project?.status === key ? 'selected' : ''}>${label}</option>`,
    )
    .join('');
  const dialog = openDialog(
    `<form data-form="project" data-id="${project ? esc(project.id) : ''}" novalidate>
      <div class="modal-card">
        <div class="modal-head">
          <div>
            <p class="eyebrow">PROJECT</p>
            <h2>${project ? '编辑项目' : '新建项目'}</h2>
          </div>
          <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
            'x',
            19,
          )}</button>
        </div>
        <div class="modal-body">
          <div class="field" data-field="name">
            <label for="projectName">项目名称 <span class="req">*</span></label>
            <input class="input" id="projectName" name="name" type="text" maxlength="60" required autocomplete="off" placeholder="例如：作品集改版" value="${esc(
              project?.name || '',
            )}" autofocus>
            <p class="field-error" data-error-for="name" hidden></p>
          </div>
          <div class="field" data-field="description">
            <label for="projectDescription">项目说明</label>
            <textarea class="textarea" id="projectDescription" name="description" rows="2" maxlength="300" placeholder="这个项目想达成什么？">${esc(
              project?.description || '',
            )}</textarea>
          </div>
          <div class="field-row">
            <div class="field" data-field="status">
              <label for="projectStatus">状态</label>
              <select class="select" id="projectStatus" name="status">${statusOptions}</select>
            </div>
            <div class="field" data-field="budget">
              <label for="projectBudget">项目预算</label>
              <div class="input-affix">
                <span>¥</span>
                <input class="input" id="projectBudget" name="budget" type="number" min="0" step="0.01" inputmode="decimal" placeholder="0" value="${
                  project?.budget ? project.budget : ''
                }">
              </div>
              <p class="field-error" data-error-for="budget" hidden></p>
            </div>
          </div>
          <div class="field-row">
            <div class="field" data-field="startDate">
              <label for="projectStart">开始日期 <span class="req">*</span></label>
              <input class="input" id="projectStart" name="startDate" type="date" required value="${startDate}">
              <p class="field-error" data-error-for="startDate" hidden></p>
            </div>
            <div class="field" data-field="endDate">
              <label for="projectEnd">结束日期 <span class="req">*</span></label>
              <input class="input" id="projectEnd" name="endDate" type="date" required value="${endDate}">
              <p class="field-error" data-error-for="endDate" hidden></p>
            </div>
          </div>
          <div class="field" data-field="color">
            <span class="field-label" id="colorLabel">项目颜色</span>
            <div class="swatch-grid" role="radiogroup" aria-labelledby="colorLabel">${colorSwatches}</div>
          </div>
          <div class="task-editor">
            <div class="task-editor-head">
              <span class="field-label">任务清单</span>
              <span class="task-count" id="taskCount">0 项</span>
            </div>
            <div class="task-list" id="draftTaskList"></div>
            <div class="task-add">
              <input class="input" id="newTaskInput" type="text" maxlength="80" placeholder="添加一个任务，按回车确认" aria-label="新任务标题" autocomplete="off">
              <button class="btn subtle small" type="button" data-action="add-draft-task">添加</button>
            </div>
          </div>
        </div>
        <div class="modal-foot">
          <div class="modal-foot-left">${
            project
              ? `<button class="btn ghost small" type="button" data-action="delete-project" data-id="${esc(
                  project.id,
                )}">${icon('trash', 15)} 删除项目</button>`
              : ''
          }</div>
          <div class="modal-foot-right">
            <button class="btn subtle" type="button" data-action="close-modal">取消</button>
            <button class="btn primary" type="submit">${project ? '保存修改' : '创建项目'}</button>
          </div>
        </div>
      </div>
    </form>`,
    'lg',
  );
  if (dialog) {
    renderProjectTaskRows();
    dialog.addEventListener('close', () => syncModalOpenClass());
  }
}

function submitProjectForm(form) {
  clearFormErrors(form);
  const data = new FormData(form);
  const editingId = form.dataset.id || '';
  const name = String(data.get('name') || '').trim();
  const description = String(data.get('description') || '').trim().slice(0, 300);
  const status = String(data.get('status') || 'active');
  const budgetRaw = String(data.get('budget') || '').trim();
  const budget = budgetRaw === '' ? 0 : roundMoney(Number(budgetRaw));
  const startDate = String(data.get('startDate') || '');
  const endDate = String(data.get('endDate') || '');
  const color = String(data.get('color') || '');
  let firstInvalid = null;
  const addError = (nameKey, message) => {
    const field = showFieldError(form, nameKey, message);
    if (field && !firstInvalid) firstInvalid = field;
  };

  if (!name) addError('name', '给项目起一个名称。');
  if (!Number.isFinite(budget) || budget < 0) addError('budget', '预算需为不小于 0 的数字。');
  if (!isDateStr(startDate)) addError('startDate', '请选择有效的开始日期。');
  if (!isDateStr(endDate)) addError('endDate', '请选择有效的结束日期。');
  if (isDateStr(startDate) && isDateStr(endDate) && endDate < startDate) {
    addError('endDate', '结束日期不能早于开始日期。');
  }
  if (!Object.hasOwn(PROJECT_STATUS, status)) addError('status', '请选择有效的项目状态。');
  if (firstInvalid) {
    focusInvalidField(firstInvalid);
    return;
  }

  const tasks = (projectDraft?.tasks || [])
    .map((task) => ({
      id: task.id || uid('task'),
      title: String(task.title || '').trim().slice(0, 80),
      done: Boolean(task.done),
      completedAt: task.done && Number.isFinite(Number(task.completedAt)) ? Number(task.completedAt) : null,
    }))
    .filter((task) => task.title);
  const pendingInput = document.querySelector('#newTaskInput');
  const pendingTitle = pendingInput ? pendingInput.value.trim().slice(0, 80) : '';
  if (pendingTitle) tasks.push({ id: uid('task'), title: pendingTitle, done: false });

  const index = editingId ? state.projects.findIndex((item) => item.id === editingId) : -1;
  const existing = index >= 0 ? state.projects[index] : null;
  const record = {
    id: existing?.id || editingId || uid('p'),
    name,
    description,
    color: PROJECT_COLORS.includes(color) ? color : PROJECT_COLORS[0],
    status,
    budget,
    startDate,
    endDate,
    tasks,
    createdAt: existing?.createdAt ?? Date.now(),
  };
  if (index >= 0) state.projects[index] = record;
  else {
    state.projects.push(record);
    ui.projectFilter = 'all';
  }
  projectDraft = null;
  closeDialog(form.closest('dialog'));
  commit(existing ? '项目已更新' : '项目已创建');
}

function deleteDraftTask(taskId) {
  if (!projectDraft) return;
  projectDraft.tasks = projectDraft.tasks.filter((task) => task.id !== taskId);
  renderProjectTaskRows();
  document.querySelector('#newTaskInput')?.focus();
}

/* ---------- Transaction dialog ---------- */
function openTransactionModal(id, options = {}) {
  const transaction = id ? state.transactions.find((item) => item.id === id) : null;
  if (id && !transaction) {
    toast('账目不存在，可能已经被删除。', 'danger');
    return;
  }
  const today = todayStr();
  const type =
    transaction?.type ||
    (ui.view === 'ledger' && ['expense', 'income'].includes(ui.ledgerType)
      ? ui.ledgerType
      : 'expense');
  const categories = categoriesFor(type);
  const category = transaction && categories.includes(transaction.category) ? transaction.category : categories[0];
  let date = transaction?.date;
  if (!date && isDateStr(options.date)) date = options.date;
  if (!date && ui.view === 'ledger' && monthKey(today) !== ui.ledgerMonth) date = `${ui.ledgerMonth}-01`;
  if (!date) date = today;
  const filteredProject =
    !transaction && ui.view === 'ledger' && projectById(ui.ledgerProject) ? ui.ledgerProject : '';
  const selectedProject = transaction?.projectId || filteredProject;
  const typeOptions = [
    { key: 'expense', label: '支出', iconName: 'trending-down', extra: '' },
    { key: 'income', label: '收入', iconName: 'trending-up', extra: 'income' },
  ]
    .map(
      (option) => `<label class="type-option ${option.extra}">
        <input type="radio" name="type" value="${option.key}" ${option.key === type ? 'checked' : ''}>
        <span>${icon(option.iconName, 16)} ${option.label}</span>
      </label>`,
    )
    .join('');
  const dialog = openDialog(
    `<form data-form="transaction" data-id="${transaction ? esc(transaction.id) : ''}" novalidate>
      <div class="modal-card">
        <div class="modal-head">
          <div>
            <p class="eyebrow">LEDGER</p>
            <h2>${transaction ? '编辑账目' : '记一笔'}</h2>
          </div>
          <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
            'x',
            19,
          )}</button>
        </div>
        <div class="modal-body">
          <div class="type-switch" role="radiogroup" aria-label="账目类型">${typeOptions}</div>
          <div class="field" data-field="amount">
            <label for="txAmount">金额 <span class="req">*</span></label>
            <div class="money-field">
              <span class="currency">¥</span>
              <input id="txAmount" name="amount" type="text" inputmode="decimal" autocomplete="off" placeholder="0.00" value="${
                transaction ? esc(String(transaction.amount)) : ''
              }" autofocus>
            </div>
            <p class="field-error" data-error-for="amount" hidden></p>
          </div>
          <div class="field-row">
            <div class="field" data-field="category">
              <label for="txCategory">分类 <span class="req">*</span></label>
              <select class="select" id="txCategory" name="category" required>${categoryOptionsHtml(
                type,
                category,
              )}</select>
              <p class="field-error" data-error-for="category" hidden></p>
            </div>
            <div class="field" data-field="date">
              <label for="txDate">日期 <span class="req">*</span></label>
              <input class="input" id="txDate" name="date" type="date" required value="${date}">
              <p class="field-error" data-error-for="date" hidden></p>
            </div>
          </div>
          <div class="field" data-field="project">
            <label for="txProjectField">关联项目</label>
            <select class="select" id="txProjectField" name="projectId">${projectOptions(
              selectedProject || '',
            )}</select>
          </div>
          <div class="field" data-field="note">
            <label for="txNote">备注</label>
            <input class="input" id="txNote" name="note" type="text" maxlength="200" autocomplete="off" placeholder="例如：周末超市采购" value="${esc(
              transaction?.note || '',
            )}">
          </div>
        </div>
        <div class="modal-foot">
          <div class="modal-foot-left">${
            transaction
              ? `<button class="btn ghost small" type="button" data-action="delete-transaction" data-id="${esc(
                  transaction.id,
                )}">${icon('trash', 15)} 删除账目</button>`
              : ''
          }</div>
          <div class="modal-foot-right">
            <button class="btn subtle" type="button" data-action="close-modal">取消</button>
            <button class="btn primary" type="submit">${transaction ? '保存修改' : '保存账目'}</button>
          </div>
        </div>
      </div>
    </form>`,
  );
  if (dialog) dialog.addEventListener('close', () => syncModalOpenClass());
}

function fillCategoryOptions(form, type) {
  const select = form.querySelector('select[name="category"]');
  if (!select) return;
  const current = select.value;
  select.innerHTML = categoryOptionsHtml(type, current);
}

function ensureLedgerTransactionVisible(transaction) {
  if (ui.view !== 'ledger') return;
  ui.ledgerMonth = monthKey(transaction.date);
  ui.ledgerQuery = '';
  if (ui.ledgerType !== 'all' && ui.ledgerType !== transaction.type) ui.ledgerType = 'all';
  if (ui.ledgerProject === 'none' && transaction.projectId) ui.ledgerProject = 'all';
  else if (
    ui.ledgerProject !== 'all' &&
    ui.ledgerProject !== 'none' &&
    ui.ledgerProject !== transaction.projectId
  ) {
    ui.ledgerProject = 'all';
  }
}

function submitTransactionForm(form) {
  clearFormErrors(form);
  const data = new FormData(form);
  const fromRect = form.querySelector('button[type="submit"]')?.getBoundingClientRect();
  const editingId = form.dataset.id || '';
  const type = data.get('type') === 'income' ? 'income' : 'expense';
  const amountRaw = String(data.get('amount') || '').trim().replace(/,/g, '.');
  const amount = roundMoney(Number(amountRaw));
  const category = String(data.get('category') || '');
  const date = String(data.get('date') || '');
  const projectValue = String(data.get('projectId') || '');
  const projectId = projectValue && projectById(projectValue) ? projectValue : null;
  const note = String(data.get('note') || '').trim().slice(0, 200);
  const allowed = categoriesFor(type);
  let firstInvalid = null;
  const addError = (nameKey, message) => {
    const field = showFieldError(form, nameKey, message);
    if (field && !firstInvalid) firstInvalid = field;
  };

  if (!Number.isFinite(amount) || amount <= 0 || amount > 99_999_999.99) {
    addError('amount', '请输入大于 0 且不超过 99,999,999.99 的金额。');
  }
  if (!allowed.includes(category)) addError('category', '请选择有效的分类。');
  if (!isDateStr(date)) addError('date', '请选择有效日期。');
  if (firstInvalid) {
    focusInvalidField(firstInvalid);
    return;
  }

  const index = editingId ? state.transactions.findIndex((item) => item.id === editingId) : -1;
  const existing = index >= 0 ? state.transactions[index] : null;
  const record = {
    id: existing?.id || editingId || uid('t'),
    type,
    amount,
    category,
    projectId,
    date,
    note,
    createdAt: existing?.createdAt ?? Date.now(),
  };
  if (index >= 0) state.transactions[index] = record;
  else state.transactions.push(record);
  ensureLedgerTransactionVisible(record);
  closeDialog(form.closest('dialog'));
  commit(existing ? '账目已更新' : type === 'income' ? '收入已记录' : '支出已记录');
  launchDroplet(fromRect, '[data-fx="expense"]');
}

/* ---------- Settings, import/export ---------- */
function setSettingsMessage(text, isError = false) {
  const message = document.querySelector('#settingsMessage');
  if (!message) return;
  message.hidden = false;
  message.classList.toggle('error', isError);
  message.textContent = text;
}

function updateThemeControls() {
  const dark = state.settings.theme === 'dark';
  const label = dark ? '切换为浅色外观' : '切换为深色外观';
  document.querySelectorAll('[data-theme-toggle]').forEach((button) => {
    button.innerHTML = `${icon(dark ? 'sun' : 'moon', 17)}<span data-theme-toggle-label>${label}</span>`;
    button.setAttribute('aria-label', label);
  });
}

function openSettingsModal() {
  const dark = state.settings.theme === 'dark';
  openDialog(
    `<div class="modal-card">
      <div class="modal-head">
        <div>
          <p class="eyebrow">SETTINGS</p>
          <h2>设置与数据</h2>
          <p class="modal-sub">数据自动保存在当前浏览器，不会上传。</p>
        </div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body">
        <form id="settingsForm" data-form="settings" novalidate>
          <section class="settings-section">
            <h3 class="settings-heading">${icon('target', 17)} 月度预算</h3>
            <p class="settings-desc">用于总览和账本的预算进度。设置为 0 表示暂不启用预算。</p>
            <div class="field" data-field="monthlyBudget">
              <label for="budgetInput">每月支出预算</label>
              <div class="input-affix">
                <span>¥</span>
                <input class="input" id="budgetInput" name="monthlyBudget" type="number" min="0" step="0.01" inputmode="decimal" placeholder="0" value="${
                  state.settings.monthlyBudget ? state.settings.monthlyBudget : ''
                }">
              </div>
              <p class="field-hint">例如 6500。只用于预算对比，不会限制记账。</p>
              <p class="field-error" data-error-for="monthlyBudget" hidden></p>
            </div>
          </section>
          <section class="settings-section">
            <h3 class="settings-heading">${icon(dark ? 'sun' : 'moon', 17)} 外观</h3>
            <p class="settings-desc">浅色适合白天，深色在晚上更柔和。选择会立即应用并记住。</p>
            <button class="btn subtle" type="button" data-action="toggle-theme" data-theme-toggle>${
              icon(dark ? 'sun' : 'moon', 17)
            }<span data-theme-toggle-label>${dark ? '切换为浅色外观' : '切换为深色外观'}</span></button>
          </section>
          <section class="settings-section">
            <h3 class="settings-heading">${icon('download', 17)} 数据备份</h3>
            <p class="settings-desc">导出为 JSON 文件保存，或从备份文件恢复。导入会替换当前所有数据。</p>
            <div class="data-actions">
              <button class="btn subtle" type="button" data-action="export-data">${icon(
                'download',
                16,
              )} 导出备份</button>
              <button class="btn subtle" type="button" data-action="import-data">${icon(
                'upload',
                16,
              )} 导入备份</button>
              <button class="btn subtle" type="button" data-action="load-sample">${icon(
                'rotate',
                16,
              )} 载入示例数据</button>
            </div>
            <input id="importFile" type="file" accept="application/json,.json" hidden>
            <div class="status-message" id="settingsMessage" role="status" aria-live="polite" hidden></div>
          </section>
          <section class="settings-section">
            <h3 class="settings-heading">危险操作</h3>
            <p class="settings-desc">清空会删除全部项目、日程和账目，操作无法撤销。建议先导出备份。</p>
            <div class="danger-zone">
              <button class="btn ghost small" type="button" data-action="clear-all">${icon(
                'trash',
                16,
              )} 清空所有数据</button>
            </div>
          </section>
        </form>
      </div>
      <div class="modal-foot">
        <div class="modal-foot-left"><span class="field-hint">本地数据 · 无云端同步</span></div>
        <div class="modal-foot-right">
          <button class="btn subtle" type="button" data-action="close-modal">关闭</button>
          <button class="btn primary" type="submit" form="settingsForm">保存预算</button>
        </div>
      </div>
    </div>`,
    'md',
  );
}

function submitSettingsForm(form) {
  clearFormErrors(form);
  const data = new FormData(form);
  const raw = String(data.get('monthlyBudget') || '').trim();
  const value = raw === '' ? 0 : Number(raw);
  if (!Number.isFinite(value) || value < 0 || value > 999_999_999.99) {
    const field = showFieldError(form, 'monthlyBudget', '预算需为 0 到 999,999,999.99 之间的数字。');
    focusInvalidField(field);
    return;
  }
  state.settings.monthlyBudget = roundMoney(value);
  const ok = saveState(state);
  renderApp();
  setSettingsMessage(
    ok ? '月预算已保存，总览和账本会立即按新预算计算。' : '已更新，但浏览器存储不可用，刷新后可能丢失。',
    !ok,
  );
  toast(ok ? '预算已保存' : '浏览器存储不可用，刷新后修改会丢失。', ok ? '' : 'danger');
}

function exportData() {
  const payload = { ...state, exportedAt: new Date().toISOString() };
  const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = `shiji-backup-${todayStr()}.json`;
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  setSettingsMessage('备份文件已生成，请在下载列表查看。');
  toast('备份已导出');
}

function resetUiForData() {
  const today = todayStr();
  ui.calendarMode = 'month';
  ui.calendarAnchor = today;
  ui.selectedDate = today;
  ui.projectFilter = 'all';
  ui.ledgerMonth = monthKey(today);
  ui.ledgerType = 'all';
  ui.ledgerProject = 'all';
  ui.ledgerQuery = '';
  ui.paletteQuery = '';
}

async function handleImportFile(input) {
  const file = input.files?.[0];
  input.value = '';
  if (!file) return;
  if (file.size > 5 * 1024 * 1024) {
    setSettingsMessage('备份文件过大，请选择小于 5 MB 的 JSON 文件。', true);
    toast('备份文件过大', 'danger');
    return;
  }
  try {
    const imported = parseImportedState(JSON.parse(await file.text()));
    openConfirm({
      title: '导入备份？',
      message: `将用备份中的 <strong>${imported.projects.length} 个项目、${imported.events.length} 项日程、${imported.transactions.length} 笔账目</strong>替换当前数据。当前内容不会保留。`,
      confirmLabel: '导入并替换',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        state = imported;
        resetUiForData();
        const ok = saveState(state);
        applyTheme(state.settings.theme);
        renderApp();
        toast(ok ? '备份已导入' : '备份已导入，但浏览器存储不可用，刷新后可能丢失。', ok ? '' : 'danger');
      },
    });
  } catch (error) {
    setSettingsMessage(`导入失败：${error?.message || '文件不是有效的 JSON 备份。'}`, true);
    toast('备份导入失败', 'danger');
  }
}

/* ---------- Global search ---------- */
function paletteItem({ action, kind = '', id = '', target = '', iconName, title, meta, side = '' }) {
  return `<button class="palette-item" type="button" data-action="${action}" ${
    kind ? `data-kind="${kind}"` : ''
  } ${id ? `data-id="${esc(id)}"` : ''} ${target ? `data-target="${target}"` : ''}>
    <span class="palette-item-icon">${icon(iconName, 16)}</span>
    <span class="palette-item-body"><span class="palette-item-title">${esc(
      title,
    )}</span><span class="palette-item-meta">${esc(meta)}</span></span>
    ${side ? `<span class="palette-item-side">${side}</span>` : ''}
  </button>`;
}

function renderPaletteResults() {
  const container = document.querySelector('#paletteResults');
  if (!container) return;
  const query = ui.paletteQuery.trim().toLowerCase();
  const groups = [];
  const today = todayStr();
  if (!query) {
    groups.push({
      title: '快捷操作',
      items: [
        paletteItem({
          action: 'palette-action',
          target: 'new-event',
          iconName: 'calendar-plus',
          title: '新建日程',
          meta: '安排一件事',
        }),
        paletteItem({
          action: 'palette-action',
          target: 'new-project',
          iconName: 'folder',
          title: '新建项目',
          meta: '开始一个计划',
        }),
        paletteItem({
          action: 'palette-action',
          target: 'new-transaction',
          iconName: 'wallet',
          title: '记一笔',
          meta: '记录支出或收入',
        }),
        paletteItem({
          action: 'palette-action',
          target: 'open-settings',
          iconName: 'sliders',
          title: '设置与数据',
          meta: '预算、外观、备份',
        }),
      ],
    });
    const upcoming = state.events
      .filter((event) => !event.done && event.date >= today)
      .sort((a, b) => a.date.localeCompare(b.date) || a.start.localeCompare(b.start))
      .slice(0, 5);
    if (upcoming.length) {
      groups.push({
        title: '近期日程',
        items: upcoming.map((event) =>
          paletteItem({
            action: 'palette-open',
            kind: 'event',
            id: event.id,
            iconName: 'calendar',
            title: event.title,
            meta: `${fullDateLabel(event.date)} · ${eventTimeText(event)}`,
          }),
        ),
      });
    }
    const recent = [...state.transactions]
      .sort((a, b) => b.date.localeCompare(a.date) || b.createdAt - a.createdAt)
      .slice(0, 5);
    if (recent.length) {
      groups.push({
        title: '最近账目',
        items: recent.map((transaction) => {
          const meta = categoryMeta(transaction.category);
          return paletteItem({
            action: 'palette-open',
            kind: 'transaction',
            id: transaction.id,
            iconName: meta.icon,
            title: transaction.note || transaction.category,
            meta: `${dayLabel(transaction.date)} · ${transaction.category}`,
            side: `${transaction.type === 'income' ? '+' : '-'}${moneySmart(transaction.amount)}`,
          });
        }),
      });
    }
  } else {
    const projects = state.projects
      .filter((project) => `${project.name} ${project.description}`.toLowerCase().includes(query))
      .slice(0, 5);
    if (projects.length) {
      groups.push({
        title: '项目',
        items: projects.map((project) =>
          paletteItem({
            action: 'palette-open',
            kind: 'project',
            id: project.id,
            iconName: 'folder',
            title: project.name,
            meta: project.description || formatDateRange(project.startDate, project.endDate),
            side: PROJECT_STATUS[project.status],
          }),
        ),
      });
    }
    const events = state.events
      .filter((event) => `${event.title} ${event.note}`.toLowerCase().includes(query))
      .sort((a, b) => b.date.localeCompare(a.date) || a.start.localeCompare(b.start))
      .slice(0, 5);
    if (events.length) {
      groups.push({
        title: '日程',
        items: events.map((event) => {
          const project = event.projectId ? projectById(event.projectId) : null;
          return paletteItem({
            action: 'palette-open',
            kind: 'event',
            id: event.id,
            iconName: 'calendar',
            title: event.title,
            meta: `${fullDateLabel(event.date)} · ${eventTimeText(event)}${
              project ? ` · ${project.name}` : ''
            }`,
          });
        }),
      });
    }
    const transactions = state.transactions
      .filter((transaction) => {
        const project = transaction.projectId ? projectById(transaction.projectId) : null;
        return `${transaction.note} ${transaction.category} ${project?.name || ''} ${
          transaction.amount
        }`
          .toLowerCase()
          .includes(query);
      })
      .sort((a, b) => b.date.localeCompare(a.date) || b.createdAt - a.createdAt)
      .slice(0, 5);
    if (transactions.length) {
      groups.push({
        title: '账目',
        items: transactions.map((transaction) => {
          const meta = categoryMeta(transaction.category);
          const project = transaction.projectId ? projectById(transaction.projectId) : null;
          return paletteItem({
            action: 'palette-open',
            kind: 'transaction',
            id: transaction.id,
            iconName: meta.icon,
            title: transaction.note || transaction.category,
            meta: `${dayLabel(transaction.date)} · ${transaction.category}${
              project ? ` · ${project.name}` : ''
            }`,
            side: `${transaction.type === 'income' ? '+' : '-'}${moneySmart(transaction.amount)}`,
          });
        }),
      });
    }
  }
  container.innerHTML = groups.length
    ? groups
        .map(
          (group) =>
            `<div class="palette-group-title">${esc(group.title)}</div>${group.items.join('')}`,
        )
        .join('')
    : `<div class="palette-empty">没有找到匹配的内容，换个关键词试试。</div>`;
}

function openPalette() {
  if (document.querySelector('dialog.modal[open]')) return;
  ui.paletteQuery = '';
  openDialog(
    `<div class="modal-card">
      <div class="modal-head">
        <div><p class="eyebrow">QUICK FIND</p><h2>搜索与跳转</h2></div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body palette-body">
        <div class="palette-input">
          ${icon('search', 18)}
          <input id="paletteSearch" type="search" placeholder="搜索日程、项目、账目，或输入操作…" aria-label="全局搜索" autocomplete="off" autofocus>
        </div>
        <div class="palette-results" id="paletteResults"></div>
        <p class="palette-tip">点击结果打开 · 按 Enter 打开第一项 · 按 Esc 关闭</p>
      </div>
    </div>`,
  );
  renderPaletteResults();
}

/* ---------- Actions ---------- */
function navigate(view) {
  if (!ROUTES.includes(view)) return;
  ui.view = view;
  if (routeFromHash() !== view) {
    globalThis.location.hash = view;
  } else {
    renderApp();
  }
}

function toggleTheme() {
  state.settings.theme = state.settings.theme === 'dark' ? 'light' : 'dark';
  const ok = saveState(state);
  applyTheme(state.settings.theme);
  renderApp();
  updateThemeControls();
  toast(
    ok
      ? state.settings.theme === 'dark'
        ? '已切换到深色外观'
        : '已切换到浅色外观'
      : '外观已切换，但浏览器存储不可用，刷新后可能恢复。',
    ok ? '' : 'danger',
  );
}

const actions = {
  'close-modal'(el) {
    closeDialog(el.closest('dialog'));
  },
  'confirm-accept'(el) {
    const dialog = el.closest('dialog');
    const callback = pendingConfirm;
    pendingConfirm = null;
    closeDialog(dialog);
    if (callback) callback();
  },
  'toggle-theme'() {
    toggleTheme();
  },
  'open-settings'() {
    openSettingsModal();
  },
  'open-palette'() {
    openPalette();
  },
  'new-event'(el) {
    const date = el?.dataset?.date || (ui.view === 'calendar' ? ui.selectedDate : todayStr());
    openEventModal(null, { date });
  },
  'new-event-date'(el) {
    openEventModal(null, { date: el.dataset.date });
  },
  'edit-event'(el) {
    openEventModal(el.dataset.id);
  },
  'toggle-event'(el) {
    const event = state.events.find((item) => item.id === el.dataset.id);
    if (!event) return;
    event.done = !event.done;
    event.completedAt = event.done ? Date.now() : null;
    if (event.done) burstSparkles(el);
    commit();
  },
  'delete-event'(el) {
    const event = state.events.find((item) => item.id === el.dataset.id);
    if (!event) return;
    openConfirm({
      title: '删除日程？',
      message: `「<strong>${esc(event.title)}</strong>」将被永久删除，操作无法撤销。`,
      confirmLabel: '删除日程',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        state.events = state.events.filter((item) => item.id !== event.id);
        commit('日程已删除');
      },
    });
  },
  'new-project'() {
    openProjectModal(null);
  },
  'edit-project'(el) {
    openProjectModal(el.dataset.id);
  },
  'delete-project'(el) {
    const project = projectById(el.dataset.id);
    if (!project) return;
    const linkedEvents = state.events.filter((event) => event.projectId === project.id).length;
    const linkedTransactions = state.transactions.filter(
      (transaction) => transaction.projectId === project.id,
    ).length;
    const linkText =
      linkedEvents || linkedTransactions
        ? ` <strong>${linkedEvents}</strong> 项关联日程和 <strong>${linkedTransactions}</strong> 笔关联账目会保留，但不再属于任何项目。`
        : '这个项目没有关联的日程或账目。';
    openConfirm({
      title: '删除项目？',
      message: `「<strong>${esc(project.name)}</strong>」及其任务清单将被永久删除。${linkText}`,
      confirmLabel: '删除项目',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        state.projects = state.projects.filter((item) => item.id !== project.id);
        state.events = state.events.map((event) =>
          event.projectId === project.id ? { ...event, projectId: null } : event,
        );
        state.transactions = state.transactions.map((transaction) =>
          transaction.projectId === project.id ? { ...transaction, projectId: null } : transaction,
        );
        if (ui.ledgerProject === project.id) ui.ledgerProject = 'all';
        projectDraft = null;
        commit('项目已删除');
      },
    });
  },
  'filter-projects'(el) {
    ui.projectFilter = el.dataset.filter;
    renderApp();
  },
  'view-project-ledger'(el) {
    ui.ledgerProject = el.dataset.id;
    ui.ledgerType = 'all';
    ui.ledgerQuery = '';
    ui.ledgerMonth = monthKey(todayStr());
    navigate('ledger');
  },
  'add-draft-task'() {
    addDraftTask();
  },
  'remove-draft-task'(el) {
    deleteDraftTask(el.dataset.taskId);
  },
  'new-transaction'(el) {
    let date = el?.dataset?.date;
    if (!date && ui.view === 'ledger') {
      date = monthKey(todayStr()) === ui.ledgerMonth ? todayStr() : `${ui.ledgerMonth}-01`;
    }
    if (!date) date = todayStr();
    openTransactionModal(null, { date });
  },
  'new-transaction-date'(el) {
    openTransactionModal(null, { date: el.dataset.date });
  },
  'edit-transaction'(el) {
    openTransactionModal(el.dataset.id);
  },
  'delete-transaction'(el) {
    const transaction = state.transactions.find((item) => item.id === el.dataset.id);
    if (!transaction) return;
    const title = transaction.note || transaction.category;
    openConfirm({
      title: '删除账目？',
      message: `「<strong>${esc(title)}</strong>」<strong>${moneySmart(
        transaction.amount,
      )}</strong> 将被永久删除，操作无法撤销。`,
      confirmLabel: '删除账目',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        state.transactions = state.transactions.filter((item) => item.id !== transaction.id);
        commit('账目已删除');
      },
    });
  },
  'select-day'(el) {
    if (!isDateStr(el.dataset.date)) return;
    ui.selectedDate = el.dataset.date;
    ui.calendarAnchor = el.dataset.date;
    renderApp();
  },
  'set-calendar-mode'(el) {
    const mode = el.dataset.mode === 'week' ? 'week' : 'month';
    ui.calendarMode = mode;
    if (ui.selectedDate) ui.calendarAnchor = ui.selectedDate;
    renderApp();
  },
  'calendar-prev'() {
    shiftCalendar(-1);
  },
  'calendar-next'() {
    shiftCalendar(1);
  },
  'calendar-today'() {
    const today = todayStr();
    ui.selectedDate = today;
    ui.calendarAnchor = today;
    renderApp();
  },
  'set-ledger-type'(el) {
    ui.ledgerType = ['all', 'expense', 'income'].includes(el.dataset.type)
      ? el.dataset.type
      : 'all';
    renderApp();
  },
  'ledger-prev'() {
    ui.ledgerMonth = shiftMonth(ui.ledgerMonth, -1);
    ui.ledgerQuery = '';
    renderApp();
  },
  'ledger-next'() {
    ui.ledgerMonth = shiftMonth(ui.ledgerMonth, 1);
    ui.ledgerQuery = '';
    renderApp();
  },
  'ledger-today'() {
    ui.ledgerMonth = monthKey(todayStr());
    ui.ledgerQuery = '';
    renderApp();
  },
  'clear-ledger-search'() {
    ui.ledgerQuery = '';
    const input = document.querySelector('#txSearch');
    if (input) input.value = '';
    refreshLedgerList();
    input?.focus();
  },
  'clear-ledger-filters'() {
    ui.ledgerType = 'all';
    ui.ledgerProject = 'all';
    ui.ledgerQuery = '';
    renderApp();
  },
  'palette-open'(el) {
    const dialog = el.closest('dialog');
    closeDialog(dialog);
    const { kind, id } = el.dataset;
    if (kind === 'event') openEventModal(id);
    else if (kind === 'project') openProjectModal(id);
    else if (kind === 'transaction') openTransactionModal(id);
  },
  'palette-action'(el) {
    const dialog = el.closest('dialog');
    closeDialog(dialog);
    const target = el.dataset.target;
    const handler = actions[target];
    if (handler) handler({ dataset: {} }, null);
  },
  'export-data'() {
    exportData();
  },
  'import-data'() {
    document.querySelector('#importFile')?.click();
  },
  'load-sample'() {
    const sample = seedState(new Date());
    const theme = state.settings.theme;
    openConfirm({
      title: '载入示例数据？',
      message: `将用示例中的 <strong>${sample.projects.length} 个项目、${sample.events.length} 项日程、${sample.transactions.length} 笔账目</strong>替换当前数据。当前内容不会保留。`,
      confirmLabel: '载入示例',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        sample.settings.theme = theme;
        state = sample;
        resetUiForData();
        const ok = saveState(state);
        applyTheme(state.settings.theme);
        renderApp();
        toast(ok ? '示例数据已载入' : '示例已载入，但浏览器存储不可用，刷新后可能丢失。', ok ? '' : 'danger');
      },
    });
  },
  'clear-all'() {
    const theme = state.settings.theme;
    openConfirm({
      title: '清空所有数据？',
      message:
        '全部项目、日程和账目，以及月度预算设置将被清除。操作无法撤销，建议先导出备份。',
      confirmLabel: '清空全部',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        state = emptyState({ monthlyBudget: 0, theme });
        resetUiForData();
        const ok = saveState(state);
        applyTheme(state.settings.theme);
        renderApp();
        toast(ok ? '所有数据已清空' : '数据已清空，但浏览器存储不可用。', ok ? '' : 'danger');
      },
    });
  },
};

function shiftCalendar(delta) {
  if (ui.calendarMode === 'week') {
    const base = ui.selectedDate || ui.calendarAnchor || todayStr();
    ui.selectedDate = addDays(base, delta * 7);
    ui.calendarAnchor = ui.selectedDate;
  } else {
    const base = ui.calendarAnchor || todayStr();
    const firstDay = `${shiftMonth(monthKey(base), delta)}-01`;
    const today = todayStr();
    if (monthKey(firstDay) === monthKey(today)) {
      ui.selectedDate = today;
      ui.calendarAnchor = today;
    } else {
      ui.selectedDate = firstDay;
      ui.calendarAnchor = firstDay;
    }
  }
  renderApp();
}

/* ---------- Completion craft & physical feedback ---------- */
function padClock(value) {
  return String(value).padStart(2, '0');
}

function completedClock(timestamp) {
  const date = new Date(Number(timestamp));
  if (!Number.isFinite(date.getTime())) return '';
  return `${padClock(date.getHours())}:${padClock(date.getMinutes())}`;
}

function doneStamp(timestamp) {
  const clock = completedClock(timestamp);
  return `<span class="done-stamp">${clock ? `完成于 ${clock}` : '已完成'}</span>`;
}

function ensureFxLayer() {
  let layer = document.querySelector('.fx-layer');
  if (!layer) {
    layer = document.createElement('div');
    layer.className = 'fx-layer';
    layer.setAttribute('aria-hidden', 'true');
    document.body.appendChild(layer);
  }
  return layer;
}

function prefersReducedMotion() {
  return globalThis.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
}

function pulseTarget(target) {
  if (!(target instanceof HTMLElement) || prefersReducedMotion()) return;
  target.animate(
    [
      { transform: 'scale(1)' },
      { transform: 'scale(1.024)', offset: 0.42 },
      { transform: 'scale(1)' },
    ],
    { duration: 380, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' },
  );
}

function burstSparkles(anchor) {
  if (!(anchor instanceof HTMLElement) || prefersReducedMotion()) return;
  const rect = anchor.getBoundingClientRect();
  const cx = rect.left + rect.width / 2;
  const cy = rect.top + rect.height / 2;
  const layer = ensureFxLayer();
  const ring = document.createElement('span');
  ring.className = 'fx-ring';
  ring.style.left = `${cx - 14}px`;
  ring.style.top = `${cy - 14}px`;
  ring.style.width = '28px';
  ring.style.height = '28px';
  layer.appendChild(ring);
  globalThis.setTimeout(() => ring.remove(), 520);
  for (let index = 0; index < 9; index += 1) {
    const spark = document.createElement('span');
    spark.className = 'fx-spark';
    const angle = (Math.PI * 2 * index) / 9 + 0.35;
    const distance = 22 + (index % 3) * 7;
    spark.style.left = `${cx}px`;
    spark.style.top = `${cy}px`;
    spark.style.setProperty('--dx', `${Math.cos(angle) * distance}px`);
    spark.style.setProperty('--dy', `${Math.sin(angle) * distance}px`);
    spark.style.animationDelay = `${index * 12}ms`;
    layer.appendChild(spark);
    globalThis.setTimeout(() => spark.remove(), 700);
  }
}

function launchDroplet(fromRect, targetSelector) {
  const target = document.querySelector(targetSelector);
  if (!(target instanceof HTMLElement)) return;
  const toRect = target.getBoundingClientRect();
  if (prefersReducedMotion()) {
    pulseTarget(target);
    return;
  }
  if (!fromRect || !fromRect.width) {
    pulseTarget(target);
    return;
  }
  const layer = ensureFxLayer();
  const drop = document.createElement('span');
  drop.className = 'fx-droplet';
  const startX = fromRect.left + fromRect.width / 2 - 8;
  const startY = fromRect.top + fromRect.height / 2 - 10;
  drop.style.left = `${startX}px`;
  drop.style.top = `${startY}px`;
  layer.appendChild(drop);
  const dx = toRect.left + toRect.width / 2 - (startX + 8);
  const dy = toRect.top + toRect.height / 2 - (startY + 10);
  const trip = Math.min(Math.abs(dy) * 0.22, 96) + 34;
  const animation = drop.animate(
    [
      { transform: 'translate3d(0, 0, 0) scale(0.58) rotate(-8deg)', opacity: 0 },
      {
        transform: `translate3d(${dx * 0.32}px, ${-trip}px, 0) scale(1.08) rotate(6deg)`,
        opacity: 1,
        offset: 0.32,
      },
      {
        transform: `translate3d(${dx * 0.66}px, ${dy * 0.46 - trip * 0.3}px, 0) scale(0.96) rotate(-3deg)`,
        opacity: 1,
        offset: 0.68,
      },
      { transform: `translate3d(${dx}px, ${dy}px, 0) scale(0.26) rotate(8deg)`, opacity: 0.18 },
    ],
    { duration: 620, easing: 'cubic-bezier(0.22, 0.82, 0.3, 1)' },
  );
  animation.onfinish = () => {
    drop.remove();
    pulseTarget(target);
    if (target instanceof HTMLElement && typeof target.animate === 'function') {
      // 目标卡片的短暂呼吸由 pulseTarget 统一负责。
    }
  };
  animation.oncancel = () => drop.remove();
}

/* ---------- Toasts, persistence, events ---------- */
function toast(message, tone = '') {
  const root = document.querySelector('#toastRoot');
  if (!root) return;
  root.innerHTML = `<div class="toast ${tone === 'danger' ? 'danger' : ''}">${icon(
    tone === 'danger' ? 'alert-triangle' : 'check-circle',
    16,
  )}<span>${esc(message)}</span></div>`;
  root.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => root.classList.remove('show'), 2800);
}

function commit(message = '') {
  const ok = saveState(state);
  applyTheme(state.settings.theme);
  renderApp();
  if (message) {
    toast(
      ok ? message : '修改已生效，但浏览器存储不可用，刷新后会丢失。',
      ok ? '' : 'danger',
    );
  } else if (!ok) {
    toast('浏览器存储不可用，本次修改刷新后会丢失。', 'danger');
  }
  return ok;
}

function handleClick(event) {
  const target = event.target.closest?.('[data-action]');
  if (!target) return;
  const action = target.dataset.action;
  if (!Object.hasOwn(actions, action)) return;
  if (target.tagName === 'A') event.preventDefault();
  actions[action](target, event);
}

function handleSubmit(event) {
  const form = event.target.closest?.('form[data-form]');
  if (!form) return;
  event.preventDefault();
  const kind = form.dataset.form;
  if (kind === 'event') submitEventForm(form);
  else if (kind === 'project') submitProjectForm(form);
  else if (kind === 'transaction') submitTransactionForm(form);
  else if (kind === 'settings') submitSettingsForm(form);
}

function handleInput(event) {
  const target = event.target;
  if (!(target instanceof HTMLElement)) return;
  if (target.id === 'txSearch') {
    ui.ledgerQuery = target.value;
    refreshLedgerList();
    return;
  }
  if (target.id === 'paletteSearch') {
    ui.paletteQuery = target.value;
    renderPaletteResults();
    return;
  }
  if (target.matches('.task-title-input') && projectDraft) {
    const row = target.closest('[data-task-id]');
    const task = projectDraft.tasks.find((item) => item.id === row?.dataset.taskId);
    if (task) task.title = target.value;
  }
  const invalidField = target.closest('.field.has-error');
  if (invalidField) {
    invalidField.classList.remove('has-error');
    const error = invalidField.querySelector('[data-error-for]');
    if (error) {
      error.hidden = true;
      error.innerHTML = '';
    }
    const input = invalidField.querySelector('[aria-invalid]');
    if (input) input.removeAttribute('aria-invalid');
  }
}

function handleChange(event) {
  const target = event.target;
  if (!(target instanceof HTMLElement)) return;
  const form = target.closest('form[data-form]');
  if (form?.dataset.form === 'event' && target.name === 'allDay') {
    const row = form.querySelector('[data-time-row]');
    if (row) row.classList.toggle('is-hidden', target.checked);
    return;
  }
  if (form?.dataset.form === 'transaction' && target.name === 'type') {
    fillCategoryOptions(form, target.value);
    return;
  }
  if (target.matches('[data-task-toggle]') && projectDraft) {
    const row = target.closest('[data-task-id]');
    const task = projectDraft.tasks.find((item) => item.id === row?.dataset.taskId);
    if (task) {
      task.done = target.checked;
      task.completedAt = task.done ? Date.now() : null;
      if (task.done) burstSparkles(target.closest('.task-check') || target);
      renderProjectTaskRows();
    }
    return;
  }
  if (target.id === 'txProject') {
    ui.ledgerProject = target.value;
    renderApp();
    return;
  }
  if (target.id === 'importFile') {
    handleImportFile(target);
  }
}

function handleKeydown(event) {
  const target = event.target;
  const key = String(event.key || '').toLowerCase();
  if ((event.metaKey || event.ctrlKey) && key === 'k') {
    event.preventDefault();
    const paletteInput = document.querySelector('#paletteSearch');
    if (paletteInput) {
      paletteInput.focus();
      paletteInput.select();
    } else {
      openPalette();
    }
    return;
  }
  if (event.key === 'Enter' && target instanceof HTMLElement) {
    if (target.id === 'newTaskInput') {
      event.preventDefault();
      addDraftTask();
      return;
    }
    if (target.matches('.task-title-input')) {
      event.preventDefault();
      target.blur();
      return;
    }
    if (target.id === 'paletteSearch') {
      event.preventDefault();
      document.querySelector('#paletteResults .palette-item')?.click();
    }
  }
}

function runDesktopCommand(payload) {
  const command = typeof payload === 'string' ? payload : payload?.command;
  if (command !== 'new-event' && command !== 'new-transaction') return;
  closeAllDialogs();
  if (command === 'new-event') {
    openEventModal(null, { date: ui.view === 'calendar' ? ui.selectedDate : todayStr() });
  } else {
    openTransactionModal(null);
  }
}

function initDesktopShell() {
  const api = globalThis.ShijiDesktop;
  const params = new URLSearchParams(globalThis.location?.search || '');
  const shell = params.get('shell');
  if (shell === 'phone' || shell === 'desktop') {
    document.documentElement.dataset.shell = shell;
  } else if (api) {
    document.documentElement.dataset.shell = 'desktop';
  }
  if (!api) {
    const initialCommand = params.get('command');
    if (initialCommand) {
      globalThis.setTimeout(() => runDesktopCommand(initialCommand), 80);
    }
    return;
  }
  document.documentElement.classList.add('is-desktop-shell');
  if (typeof api.onCommand === 'function') {
    api.onCommand(runDesktopCommand);
  } else {
    globalThis.addEventListener('shiji:command', (event) => {
      runDesktopCommand(event.detail?.command ?? event.detail);
    });
  }
}

function init() {
  applyTheme(state.settings.theme);
  renderApp();
  initDesktopShell();
  document.addEventListener('click', handleClick);
  document.addEventListener('submit', handleSubmit);
  document.addEventListener('input', handleInput);
  document.addEventListener('change', handleChange);
  document.addEventListener('keydown', handleKeydown);
  globalThis.addEventListener('hashchange', () => {
    ui.view = routeFromHash();
    closeAllDialogs();
    renderApp();
    document.querySelector('#viewRoot')?.focus({ preventScroll: true });
    globalThis.scrollTo({ top: 0, behavior: 'auto' });
  });
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible' && !document.querySelector('dialog.modal[open]')) {
      renderApp();
    }
  });
  if ('serviceWorker' in navigator && globalThis.location?.protocol.startsWith('http')) {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  }
}

init();
