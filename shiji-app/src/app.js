import {
  ALL_DAY_REMINDER_HOUR,
  NOTE_COLLECTION_FALLBACK,
  NOTE_COLLECTION_SUGGESTIONS,
  NOTE_MAX_CONTENT,
  NOTE_MAX_TITLE,
  NOTE_SORT_OPTIONS,
  NOTE_TAG_MAX,
  PROJECT_COLORS,
  PROJECT_LOCATION_MAX_ADDRESS,
  PROJECT_STATUS,
  REMINDER_OPTIONS,
  SNOOZE_MINUTES,
  STORE_KEY,
  addMinutesToTime,
  addDays,
  adoptState,
  autoScheduleTasks,
  budgetSummary,
  buildGanttLayout,
  categoriesFor,
  categoryMeta,
  categoryTotals,
  dayLabel,
  diffDays,
  emptyState,
  dueReminders,
  formatDateRange,
  fullDateLabel,
  isDateStr,
  loadReminderLog,
  loadState,
  monthCells,
  monthKey,
  monthLabel,
  monthTransactions,
  filterNotes,
  noteCollection,
  noteCollectionList,
  noteExcerpt,
  noteStats,
  noteTagList,
  noteWordCount,
  normalizeNote,
  normalizeNoteTags,
  normalizeProjectLocation,
  normalizeReminder,
  normalizeState,
  nextTaskRange,
  pad2,
  parseImportedState,
  projectOrder,
  projectProgress,
  projectStats,
  reminderAt,
  reminderKey,
  reminderSchedule,
  reminderText,
  relativeDayLabel,
  roundMoney,
  saveReminderLog,
  scheduleOn,
  saveState,
  seedState,
  shiftMonth,
  sumTransactions,
  toDateStr,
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
import { renderNoteMarkdown } from './markdown.js';
import { LUNAR_RANGE, lunarDayBrief, lunarDayFull } from './lunar.js';
import {
  AI_DEFAULT_BASE_URL,
  AI_DEFAULT_MODEL,
  AI_NOTE_ACTION_LIST,
  AI_QUICK_PROMPTS,
  actionSummary,
  buildAssistantMessages,
  isAiConfigured,
  loadAiChat,
  noteAiMessages,
  normalizeAiSettings,
  parseAssistantActions,
  parseTagsFromAi,
  saveAiChat,
  streamChat,
  stripActionBlocks,
} from './ai.js';
import { executeAssistantActions } from './assistant-actions.js';
import {
  ATTACHMENT_ACCEPT,
  NOTE_ATTACHMENT_MAX,
  NOTE_ATTACHMENT_MAX_BYTES,
  TRANSACTION_ATTACHMENT_MAX,
  TRANSACTION_ATTACHMENT_MAX_BYTES,
  blobToDataUrl,
  clearAttachmentBlobs,
  dataUrlToBlob,
  deleteAttachmentBlobs,
  fileSizeLabel,
  getAttachmentBlob,
  putAttachmentBlob,
  validateAttachmentFile,
} from './attachments.js';
import { createSpeechController, isSpeechSupported } from './speech.js';
import { exportProjectGanttPng } from './gantt-export.js';
import {
  buildReimbursementCsv,
  defaultReimbursementRange,
  filterReimbursements,
  reimbursementFileName,
  reimbursementSummary,
  reimbursementTags,
} from './reimbursement.js';
import { renderMobileNav, syncNavDroplet } from './nav.js';
import {
  NAV_PROVIDERS,
  formatProjectCoords,
  navigationName,
  openNavigation,
  projectLocationErrorMessage,
} from './navigation.js';
import { createReminderChime } from './reminder-sound.js';
import {
  CURRENT_PLACE_NAME,
  DEFAULT_PLACE,
  fetchForecast,
  forecastWindow,
  geolocationErrorMessage,
  geocodePlace,
  loadWeatherCache,
  normalizePlace,
  placeFromCoords,
  reverseGeocodeCity,
  samePlace,
  saveWeatherCache,
  weatherCacheFresh,
} from './weather.js';
import {
  applySyncedState,
  buildSyncedState,
  mergeSyncStates,
  referencedAttachmentIds,
  stableStringify,
} from './sync-merge.js';
import {
  clearSyncSession,
  defaultSyncSession,
  describeSyncError,
  fetchCloudState,
  loadSyncSession,
  loginAccount,
  logoutAccount,
  normalizeServerUrl,
  normalizeSyncSession,
  pushCloudState,
  registerAccount,
  resolveSyncBase,
  saveSyncSession,
  validateAccountInput,
} from './sync.js';

const ROUTES = ['overview', 'calendar', 'projects', 'ledger', 'knowledge', 'assistant'];
const ROUTE_TITLES = {
  overview: '总览',
  calendar: '日历',
  projects: '项目',
  ledger: '账本',
  knowledge: '知识库',
  assistant: 'AI 助手',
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
  projectsMode: 'list',
  ganttZoom: 'day',
  ledgerMonth: monthKey(todayStr()),
  ledgerType: 'all',
  ledgerProject: 'all',
  ledgerQuery: '',
  paletteQuery: '',
  kbCollection: 'all',
  kbTag: '',
  kbQuery: '',
  kbSort: 'updated',
  kbProject: 'all',
  aiNoteIds: [],
  aiNoteQuery: '',
  aiIncludeWorkspace: true,
};
let projectDraft = null;
let projectLocating = false;
let projectLocationToken = 0;
let ganttScrollLeft = null;
let ganttResetScroll = false;
let pendingConfirm = null;
let toastTimer = null;
let lastRenderedView = null;
let reminderLog = loadReminderLog();
let reminderQueue = [];
let reminderTimer = null;
let reminderChime = null;

const weather = {
  status: 'idle',
  place: null,
  forecast: null,
  fetchedAt: 0,
  error: '',
};
let weatherRequestId = 0;
let weatherRenderedHtml = '';
let weatherNodeCache = null;
let weatherNodeCacheHtml = '';
let weatherTimer = null;

let syncSession = loadSyncSession();
let syncBusy = false;
let syncTimer = null;
let syncStatus = { state: 'idle', message: '' };

let aiChat = loadAiChat();
let aiStreaming = false;
let aiAbort = null;
let aiStreamingMessageId = '';
let voiceSession = null;
let lastActionEl = null;
let closingDialog = null;
const odometerMemory = new Map();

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
  if (!match) return `rgba(107, 68, 42, ${alpha})`;
  const number = Number.parseInt(match[1], 16);
  return `rgba(${(number >> 16) & 255}, ${(number >> 8) & 255}, ${number & 255}, ${alpha})`;
}

function moneySmart(value) {
  const number = roundMoney(Number(value) || 0);
  return `¥${number.toLocaleString('zh-CN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`;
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
  if (event.kind === 'task') return '待办';
  return event.allDay ? '全天' : event.start;
}

function eventTimeText(event) {
  if (event.kind === 'task') return '待办';
  return event.allDay ? '全天' : `${event.start} – ${event.end}`;
}

function taskDateText(task) {
  const start = isDateStr(task?.startDate) ? task.startDate : isDateStr(task?.endDate) ? task.endDate : '';
  const end = isDateStr(task?.endDate) ? task.endDate : start;
  if (!start) return '未排期';
  if (start === end) return fullDateLabel(start, { withYear: false });
  return formatDateRange(start, end);
}

function eventOpenAttrs(event) {
  if (event.kind === 'task') {
    return `data-action="edit-task" data-project-id="${esc(event.projectId || '')}" data-task-id="${esc(
      event.taskId,
    )}"`;
  }
  return `data-action="edit-event" data-id="${esc(event.id)}"`;
}

function eventToggleAttrs(event) {
  if (event.kind === 'task') {
    return `data-action="toggle-task" data-project-id="${esc(event.projectId || '')}" data-task-id="${esc(
      event.taskId,
    )}"`;
  }
  return `data-action="toggle-event" data-id="${esc(event.id)}"`;
}

function reminderOptionsHtml(selected) {
  const value = normalizeReminder(selected);
  const current = value === null ? '' : String(value);
  const options = [...REMINDER_OPTIONS];
  if (value !== null && !options.some((option) => option.value === value)) {
    options.splice(1, 0, { value, label: reminderText(value) });
  }
  return options
    .map((option) => {
      const optionValue = option.value === null ? '' : String(option.value);
      return `<option value="${optionValue}" ${
        optionValue === current ? 'selected' : ''
      }>${esc(option.label)}</option>`;
    })
    .join('');
}

function eventReminderChip(event) {
  if (event?.kind === 'task' || event?.reminder === null || event?.reminder === undefined) return '';
  return `<span class="reminder-chip">${icon('bell', 12)}${esc(reminderText(event.reminder))}</span>`;
}

function reminderWhen(at, now = Date.now()) {
  const diff = at - now;
  if (diff <= 0) return '待提醒';
  const minutes = Math.round(diff / 60_000);
  if (minutes < 1) return '即将提醒';
  if (minutes < 60) return `${minutes} 分钟后`;
  const date = new Date(at);
  const day = relativeDayLabel(toDateStr(date), todayStr());
  return `${day} ${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

function notifyButtonLabel() {
  if (typeof Notification === 'undefined') return '当前环境不支持系统通知';
  if (Notification.permission === 'granted') return '系统通知已允许';
  if (Notification.permission === 'denied') return '系统通知已被浏览器禁止';
  return '允许系统通知';
}

function refreshNotifyControl() {
  const label = document.querySelector('#notifyPermissionLabel');
  const button = label?.closest('button');
  const permission = typeof Notification === 'undefined' ? 'unsupported' : Notification.permission;
  if (label) label.textContent = notifyButtonLabel();
  if (button) button.disabled = permission === 'granted' || permission === 'unsupported';
  if (permission === 'granted') {
    const checkbox = document.querySelector('#desktopNotify');
    if (checkbox) checkbox.checked = true;
  }
}

function ensureReminderChime() {
  if (!reminderChime) reminderChime = createReminderChime();
  return reminderChime;
}

function unlockReminderAudio() {
  try {
    ensureReminderChime().unlock();
  } catch {
    // Audio is an optional enhancement.
  }
}

function playReminderChime(force = false) {
  if (!force && state.settings.reminderSound === false) return;
  try {
    ensureReminderChime()
      .play()
      .catch(() => {});
  } catch {
    // Ignore audio failures (autoplay policy, missing output device).
  }
}

function sendSystemNotification(event) {
  if (state.settings.desktopNotify === false) return;
  if (typeof Notification === 'undefined' || Notification.permission !== 'granted') return;
  try {
    const project = event.projectId ? projectById(event.projectId) : null;
    const note = new Notification('时迹 · 日程提醒', {
      body: `${event.title}\n${eventTimeText(event)}${project ? ` · ${project.name}` : ''}`,
      tag: `shiji-${event.id}`,
      icon: './icon.svg',
      silent: true,
    });
    note.onclick = () => {
      try {
        globalThis.ShijiDesktop?.showWindow?.();
      } catch {
        // 浏览器环境或不支持时忽略，仅依赖 window.focus。
      }
      globalThis.focus?.();
      note.close();
      if (document.querySelector('dialog.modal[open]')) closeAllDialogs();
      openEventModal(event.id);
    };
  } catch {
    // Some shells do not allow constructing notifications; the in-app dialog still works.
  }
}

function presentReminder(event) {
  playReminderChime();
  sendSystemNotification(event);
  const project = event.projectId ? projectById(event.projectId) : null;
  const at = reminderAt(event);
  const dialog = openDialog(
    `<div class="modal-card reminder-card">
      <div class="modal-head">
        <div>
          ${at === null ? '' : `<p class="eyebrow">${esc(reminderWhen(at))}</p>`}
          <h2>${icon('bell', 20)} 日程提醒</h2>
        </div>
        <button class="icon-btn modal-close" type="button" data-action="reminder-dismiss" data-id="${esc(
          event.id,
        )}" aria-label="关闭提醒">${icon('x', 19)}</button>
      </div>
      <div class="modal-body">
        <div class="reminder-event" style="${eventVars(event)}">
          <span class="reminder-event-time">${esc(dayLabel(event.date))} · ${esc(
            eventTimeText(event),
          )}</span>
          <strong class="reminder-event-title">${esc(event.title)}</strong>
          <span class="reminder-event-meta">${
            project
              ? `<span class="project-inline"><i class="dot" style="background:${project.color}"></i>${esc(
                  project.name,
                )}</span>`
              : '个人安排'
          } · ${esc(reminderText(event.reminder))}</span>
          ${event.note ? `<p class="reminder-event-note">${esc(event.note)}</p>` : ''}
        </div>
      </div>
      <div class="modal-foot">
        <div class="modal-foot-left">
          <button class="btn subtle small" type="button" data-action="reminder-snooze" data-id="${esc(
            event.id,
          )}">${icon('clock', 15)} ${SNOOZE_MINUTES} 分钟后再提醒</button>
        </div>
        <div class="modal-foot-right">
          <button class="btn ghost small" type="button" data-action="reminder-complete" data-id="${esc(
            event.id,
          )}">${icon('check', 15)} 标记完成</button>
          <button class="btn primary" type="button" data-action="reminder-dismiss" data-id="${esc(
            event.id,
          )}">知道了</button>
        </div>
      </div>
    </div>`,
    'sm',
  );
  if (dialog) dialog.dataset.reminder = '1';
  syncReminderBadge();
}

/**
 * 桌面 / PWA 图标角标：已到点但还没处理的提醒数（队列里待弹出的 + 正在弹出的提醒弹窗）。
 * 浏览器里 setAppBadge 只在安装为 PWA 时生效；Electron 里走 ShijiDesktop.setBadge 写 Dock 角标。
 */
function syncReminderBadge() {
  const open = document.querySelectorAll('dialog.modal[data-reminder]').length;
  const count = reminderQueue.length + open;
  try {
    const nav = globalThis.navigator;
    const task = count > 0 ? nav?.setAppBadge?.(count) : nav?.clearAppBadge?.();
    task?.catch?.(() => {});
  } catch {
    // 不支持 App Badging API（未安装为 PWA 或非安全上下文）时忽略。
  }
  try {
    globalThis.ShijiDesktop?.setBadge?.(count);
  } catch {
    // 浏览器环境忽略。
  }
}

function showNextReminder() {
  if (document.querySelector('dialog.modal[open]')) return;
  while (reminderQueue.length) {
    const id = reminderQueue.shift();
    const event = state.events.find((item) => item.id === id && !item.done);
    if (!event) continue;
    presentReminder(event);
    return;
  }
}

function checkReminders() {
  if (!state) return;
  const now = Date.now();
  const due = dueReminders(state, now, reminderLog);
  if (due.length) {
    for (const event of due) {
      const key = reminderKey(event);
      if (!key) continue;
      reminderLog.fired[key] = now;
      delete reminderLog.snooze[key];
      if (!reminderQueue.includes(event.id)) reminderQueue.push(event.id);
    }
    saveReminderLog(reminderLog, undefined, now);
    renderChrome();
  }
  showNextReminder();
  syncReminderBadge();
}

function openReminderCenter() {
  const now = Date.now();
  const items = reminderSchedule(state, now, { withinDays: 7, log: reminderLog });
  const rows = items
    .map(({ event, at }) => {
      const project = event.projectId ? projectById(event.projectId) : null;
      return `<button class="reminder-row" type="button" data-action="reminder-edit" data-id="${esc(
        event.id,
      )}">
        <span class="reminder-row-icon">${icon('bell', 16)}</span>
        <span class="reminder-row-body">
          <span class="reminder-row-title">${esc(event.title)}</span>
          <span class="reminder-row-meta">${esc(dayLabel(event.date))} · ${esc(
            eventTimeText(event),
          )}${project ? ` · ${esc(project.name)}` : ''} · ${esc(reminderText(event.reminder))}</span>
        </span>
        <span class="reminder-row-when">${esc(reminderWhen(at, now))}</span>
      </button>`;
    })
    .join('');
  const enabled = state.settings.desktopNotify !== false;
  const permission = typeof Notification === 'undefined' ? 'unsupported' : Notification.permission;
  const hint =
    enabled && permission === 'granted'
      ? '到点时会弹出应用内提醒，并发送系统通知。'
      : '到点时会弹出应用内提醒。在「设置与数据 → 日程提醒」中可开启系统通知与提示音。';
  openDialog(
    `<div class="modal-card reminder-center">
      <div class="modal-head">
        <div>
          <h2>提醒中心</h2>
          <p class="modal-sub">接下来 7 天会触发的日程提醒。</p>
        </div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body">
        ${
          items.length
            ? `<div class="reminder-list">${rows}</div>`
            : `<div class="empty-state compact">
                <span class="empty-icon">${icon('bell', 22)}</span>
                <h4>接下来 7 天没有提醒</h4>
                <p>在日程里选择「提醒」时间，到点后会在这里和系统通知里提示你。</p>
              </div>`
        }
        <p class="field-hint reminder-hint">${icon('info', 14)}<span>${esc(hint)}</span></p>
      </div>
      <div class="modal-foot">
        <div class="modal-foot-left"><span class="field-hint">提醒在应用运行时生效</span></div>
        <div class="modal-foot-right">
          <button class="btn subtle" type="button" data-action="reminder-settings">${icon(
            'sliders',
            16,
          )} 提醒设置</button>
          <button class="btn primary" type="button" data-action="close-modal">关闭</button>
        </div>
      </div>
    </div>`,
    'md',
  );
}

async function requestNotifyPermission() {
  if (typeof Notification === 'undefined') {
    toast('当前环境不支持系统通知', 'danger');
    return;
  }
  try {
    const permission = await Notification.requestPermission();
    state.settings.desktopNotify = permission === 'granted';
    if (saveState(state)) scheduleSyncPush();
    refreshNotifyControl();
    if (permission === 'granted') {
      toast('系统通知已开启');
    } else if (permission === 'denied') {
      toast('浏览器已禁止系统通知，可在站点设置中重新允许。', 'danger');
    }
  } catch {
    toast('无法请求系统通知权限', 'danger');
  }
}

function sendTestReminder() {
  const now = new Date();
  const start = `${pad2(now.getHours())}:${pad2(now.getMinutes())}`;
  presentReminder({
    id: `test-${now.getTime()}`,
    title: '测试提醒：时迹提醒功能运行正常',
    date: todayStr(),
    start,
    end: addMinutesToTime(start, 30),
    allDay: false,
    reminder: 0,
    projectId: null,
    note: '看到这条提醒，说明应用内提醒已经可用；开启系统通知后还会收到桌面通知。',
    done: false,
    completedAt: null,
    createdAt: Date.now(),
  });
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

function renderCategoryRank(items, total) {
  const max = Math.max(1, ...items.map((item) => item.total));
  const rows = items
    .map((item) => {
      const share = total > 0 ? Math.round((item.total / total) * 100) : 0;
      const width = Math.max(4, (item.total / max) * 100);
      return `<div class="rank-row" style="--cat-color:${item.color}">
        <span class="rank-name">${esc(item.name)}</span>
        <span class="rank-track" aria-hidden="true"><span class="rank-fill" style="width:${width.toFixed(
          1,
        )}%"></span></span>
        <span class="rank-amount">${moneySmart(item.total)}<span class="rank-pct">${share}%</span></span>
      </div>`;
    })
    .join('');
  return `<div class="rank-list">${rows}</div>`;
}

function figureCard({ label, value, unit = '', sub = '', alert = false }) {
  return `<div class="figure${alert ? ' is-alert' : ''}">
    <span class="figure-label">${esc(label)}</span>
    <span class="figure-value kpi-odometer" data-odo="${esc(label)}">${value}${
      unit ? `<small>${esc(unit)}</small>` : ''
    }</span>
    <span class="figure-sub">${sub}</span>
  </div>`;
}

/* ---------- Rendering: chrome ---------- */
const THEME_META_COLOR = { light: '#f6f9f7', dark: '#141a17' };
function currentTheme() {
  return document.documentElement.dataset.theme === 'dark' ? 'dark' : 'light';
}
function applyTheme(theme = state.settings.theme) {
  const next = theme === 'dark' ? 'dark' : 'light';
  document.documentElement.dataset.theme = next;
  document.documentElement.style.colorScheme = next;
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', THEME_META_COLOR[next]);
  updateThemeControls();
}
function updateThemeControls() {
  if (!state || !state.settings) return;
  const theme = currentTheme();
  const dark = theme === 'dark';
  const label = dark ? '切换为浅色外观' : '切换为深色外观';
  document.querySelectorAll('[data-theme-toggle]').forEach((button) => {
    button.setAttribute('aria-label', label);
    button.innerHTML = `${icon(dark ? 'sun' : 'moon', 18)}<span data-theme-toggle-label>${label}</span>`;
  });
  document.querySelectorAll('[data-theme-choice]').forEach((button) => {
    const active = button.dataset.themeChoice === theme;
    button.classList.toggle('is-active', active);
    button.setAttribute('aria-pressed', active ? 'true' : 'false');
  });
}
function setTheme(theme) {
  const next = theme === 'dark' ? 'dark' : 'light';
  if (state.settings.theme === next && currentTheme() === next) {
    updateThemeControls();
    return;
  }
  state.settings.theme = next;
  const ok = saveState(state);
  if (ok) scheduleSyncPush();
  applyTheme(next);
  renderApp();
  updateThemeControls();
  if (ok) toast(next === 'dark' ? '已切换到深色外观' : '已切换到浅色外观');
  else toast('外观已切换，但浏览器存储不可用，刷新后可能恢复。', 'danger');
}
function toggleTheme() {
  setTheme(currentTheme() === 'dark' ? 'light' : 'dark');
}

function renderChrome() {
  const today = todayStr();
  const todayCount = scheduleOn(state, today).length;
  const activeProjects = state.projects.filter((project) => project.status === 'active').length;
  const navItems = [
    { view: 'overview', label: '总览', iconName: 'dashboard', badge: todayCount },
    { view: 'calendar', label: '日历', iconName: 'calendar', badge: 0 },
    { view: 'projects', label: '项目', iconName: 'folder', badge: activeProjects },
    { view: 'ledger', label: '账本', iconName: 'wallet', badge: 0 },
    { view: 'knowledge', label: '知识', iconName: 'book-open', badge: state.notes.length },
    { view: 'assistant', label: 'AI 助手', shortLabel: '助手', iconName: 'sparkles', badge: 0 },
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
        <div><strong>${syncEnabled() ? '本地与云端同步已开启' : '本地保存已开启'}</strong>${syncEnabled() ? `已登录 ${esc(syncSession.username)}，数据会同步到账号。` : '数据只保存在这台设备上。'}</div>
      </div>
      <div class="side-utilities">
        <button class="side-utility" type="button" data-action="toggle-theme" data-theme-toggle aria-label="${
          state.settings.theme === 'dark' ? '切换为浅色外观' : '切换为深色外观'
        }">
          ${icon(state.settings.theme === 'dark' ? 'sun' : 'moon', 18)}<span data-theme-toggle-label>${
            state.settings.theme === 'dark' ? '切换为浅色外观' : '切换为深色外观'
          }</span>
        </button>
        <button class="side-utility" type="button" data-action="open-settings">
          ${icon('sliders', 18)}<span>设置与数据</span>
        </button>
      </div>`;
  }

  const mobileNav = document.querySelector('#mobileNav');
  if (mobileNav) {
    mobileNav.innerHTML = renderMobileNav(ui.view);
    syncNavDroplet(true);
  }

  const mark = document.querySelector('#topbarMark');
  if (mark) mark.innerHTML = brandMark(32);

  const fabIcon = document.querySelector('#quickAddFabIcon');
  if (fabIcon && !fabIcon.firstChild) fabIcon.innerHTML = icon('plus', 26);

  const searchTrigger = document.querySelector('#searchTrigger');
  if (searchTrigger) {
    searchTrigger.innerHTML = `${icon('search', 18)}<span class="search-trigger-label">搜索</span><kbd>${MOD_LABEL}</kbd>`;
    searchTrigger.setAttribute('aria-label', `搜索日程、项目、账目和笔记（${MOD_LABEL}）`);
  }

  const reminderTrigger = document.querySelector('#reminderTrigger');
  if (reminderTrigger) {
    const upcoming = reminderSchedule(state, Date.now(), { withinDays: 7, log: reminderLog });
    reminderTrigger.innerHTML = `${icon('bell', 18)}<span class="search-trigger-label">提醒</span>${
      upcoming.length
        ? `<span class="reminder-count" aria-hidden="true">${upcoming.length}</span>`
        : ''
    }`;
    reminderTrigger.setAttribute(
      'aria-label',
      upcoming.length ? `提醒中心，接下来 7 天有 ${upcoming.length} 条提醒` : '提醒中心',
    );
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
    knowledge: {
      title: '知识库',
      subtitle: state.notes.length
        ? `${state.notes.length} 篇笔记 · 最近更新 ${noteTimeLabel(
            Math.max(...state.notes.map((note) => note.updatedAt)),
          )}`
        : '把读到的、想到的，收进自己的栏目',
    },
    assistant: {
      title: 'AI 助手',
      subtitle: isAiConfigured(state.settings.ai)
        ? `${state.settings.ai.model} · 对话与笔记整理`
        : '配置好接口后，在对话和笔记里使用 AI',
    },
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
      knowledge: { action: 'new-note', label: '新建笔记' },
      assistant: { action: 'ai-new-chat', label: '新对话' },
    }[current];
    primaryAction.dataset.action = primary.action;
    primaryAction.dataset.date = '';
    primaryAction.innerHTML = `${icon('plus', 18)}<span>${primary.label}</span>`;
  }
  document.title = `${ROUTE_TITLES[current]} · 时迹`;
}

function animateOdometer() {
  const reduce = prefersReducedMotion();
  document.querySelectorAll('.kpi-odometer[data-odo]').forEach((node) => {
    const key = node.dataset.odo;
    const now = (node.textContent || '').trim();
    const prev = odometerMemory.get(key);
    odometerMemory.set(key, now);
    if (reduce || prev === undefined || prev === now) return;
    node.classList.remove('is-rolling');
    void node.offsetWidth;
    node.classList.add('is-rolling');
    globalThis.setTimeout(() => node.classList.remove('is-rolling'), 480);
  });
}

function renderApp() {
  state = state || loadState();
  applyTheme();
  renderChrome();
  const root = document.querySelector('#viewRoot');
  if (!root) return;
  const animate = lastRenderedView !== ui.view;
  lastRenderedView = ui.view;
  let body = '';
  if (ui.view === 'overview') body = renderOverview();
  else if (ui.view === 'calendar') body = renderCalendar();
  else if (ui.view === 'projects') body = renderProjects();
  else if (ui.view === 'ledger') body = renderLedger();
  else if (ui.view === 'knowledge') body = renderKnowledge();
  else body = renderAssistant();
  const previousGantt = root.querySelector('.gantt-scroll');
  if (previousGantt) {
    ganttScrollLeft = ganttResetScroll ? null : previousGantt.scrollLeft;
  }
  ganttResetScroll = false;
  const previousWeatherHtml = weatherRenderedHtml;
  const previousWeather = root.querySelector('.weather');
  if (previousWeather) {
    weatherNodeCache = previousWeather;
    weatherNodeCacheHtml = previousWeatherHtml;
  }
  root.innerHTML = `<div class="${animate ? 'view-enter' : ''}">${body}</div>`;
  if (ui.view === 'overview' && weatherNodeCache && weatherNodeCacheHtml === weatherRenderedHtml) {
    const freshWeather = root.querySelector('.weather');
    if (freshWeather) freshWeather.replaceWith(weatherNodeCache);
  }
  animateOdometer();
  root.setAttribute('aria-label', `${ROUTE_TITLES[ui.view]}视图`);
  if (ui.view === 'projects' && ui.projectsMode === 'gantt') restoreGanttScroll();
  if (ui.view === 'assistant') {
    const box = document.querySelector('#aiMessages');
    if (box) box.scrollTop = box.scrollHeight;
  }
}

/* ---------- Weather ---------- */
function weatherPlace() {
  return normalizePlace(state?.settings?.weather) || DEFAULT_PLACE;
}

function weatherStale() {
  return !weatherCacheFresh({ forecast: weather.forecast, fetchedAt: weather.fetchedAt }, Date.now());
}

function temperatureText(value) {
  if (value === null || value === undefined) return '—';
  const numeric = Number(value);
  return Number.isFinite(numeric) ? `${Math.round(numeric)}°` : '—';
}

function weatherCityInputValue() {
  const saved = normalizePlace(state.settings.weather);
  return saved && saved.name !== '当前位置' ? saved.name : '';
}

async function refreshWeather() {
  const place = weatherPlace();
  const requestId = ++weatherRequestId;
  weather.place = place;
  weather.error = '';
  const showLoading = !weather.forecast || weather.status === 'error' || weather.status === 'idle';
  if (showLoading) {
    weather.status = weather.forecast ? weather.status : 'loading';
    patchWeatherCard();
  }
  try {
    const forecast = await fetchForecast(place);
    if (requestId !== weatherRequestId) return;
    weather.forecast = forecast;
    weather.fetchedAt = Date.now();
    weather.status = 'ready';
    saveWeatherCache({ place, forecast, fetchedAt: weather.fetchedAt });
  } catch (error) {
    if (requestId !== weatherRequestId) return;
    weather.error = error?.message || '网络错误';
    weather.status = weather.forecast ? 'stale' : 'error';
  }
  patchWeatherCard();
}

// 只替换总览里的天气卡片节点，不重建整个视图：切回总览或后台更新时卡片不闪、不丢滚动。
function patchWeatherCard() {
  if (ui.view !== 'overview') return;
  const current = document.querySelector('#viewRoot .weather');
  if (!current) return;
  const previous = weatherRenderedHtml;
  const html = renderWeather();
  if (previous === html && current.isConnected) return;
  const holder = document.createElement('div');
  holder.innerHTML = html;
  const next = holder.firstElementChild;
  if (!next) return;
  current.replaceWith(next);
}

// 定位坐标 → 城市名。只更新地点名称并重绘天气卡片，保留已有天气数据。
async function resolveWeatherPlaceName(place) {
  const name = await reverseGeocodeCity(place);
  if (!name) return '';
  const saved = normalizePlace(state?.settings?.weather);
  if (saved && samePlace(saved, place)) {
    state.settings.weather = { ...saved, name };
    saveState(state);
  }
  if (weather.place && samePlace(weather.place, place)) {
    weather.place = { ...weather.place, name };
    if (weather.forecast) {
      saveWeatherCache({ place: weather.place, forecast: weather.forecast, fetchedAt: weather.fetchedAt });
    }
  }
  patchWeatherCard();
  return name;
}

function applyWeatherPlace() {
  weatherRequestId += 1;
  weather.place = weatherPlace();
  weather.forecast = null;
  weather.fetchedAt = 0;
  weather.status = 'idle';
  weather.error = '';
  weatherRenderedHtml = '';
  refreshWeather();
}

function initWeather() {
  const cached = loadWeatherCache();
  const place = weatherPlace();
  weather.place = place;
  if (cached && samePlace(cached.place, place)) {
    weather.forecast = cached.forecast;
    weather.fetchedAt = cached.fetchedAt;
    weather.status = 'ready';
  }
  if (weatherStale()) refreshWeather();
  if (place.name === CURRENT_PLACE_NAME) void resolveWeatherPlaceName(place);
  weatherTimer = globalThis.setInterval(() => {
    if (weatherStale()) refreshWeather();
  }, 10 * 60 * 1000);
  void autoLocateWeather();
}

const WEATHER_AUTO_ASKED_KEY = 'shiji.weather.auto.v1';
let weatherAutoLocateAttempted = false;

function weatherAutoAsked() {
  try {
    return globalThis.localStorage?.getItem(WEATHER_AUTO_ASKED_KEY) === '1';
  } catch {
    return true;
  }
}

function markWeatherAutoAsked() {
  try {
    globalThis.localStorage?.setItem(WEATHER_AUTO_ASKED_KEY, '1');
  } catch {
    /* 存不下就最多再问一次 */
  }
}

function currentPosition(geolocation) {
  return new Promise((resolve, reject) => {
    geolocation.getCurrentPosition(
      (position) => {
        const place = placeFromCoords(position?.coords);
        if (place) resolve(place);
        else reject(Object.assign(new Error('invalid position'), { code: 0 }));
      },
      (error) => reject(error || Object.assign(new Error('position unavailable'), { code: 0 })),
      { enableHighAccuracy: false, timeout: 9000, maximumAge: 10 * 60 * 1000 },
    );
  });
}

async function locateWeather({ silent = false, announce = true } = {}) {
  const geolocation = globalThis.navigator?.geolocation;
  if (!geolocation?.getCurrentPosition) {
    if (!silent) toast('当前环境无法定位，请在设置里填写城市', 'danger');
    return false;
  }
  try {
    const located = await currentPosition(geolocation);
    const saved = normalizePlace(state?.settings?.weather);
    const savedSame = !!saved && samePlace(saved, located);
    const shownSame = !!weather.place && samePlace(weather.place, located);
    const displayName =
      savedSame && saved.name !== CURRENT_PLACE_NAME
        ? saved.name
        : shownSame && weather.place.name !== CURRENT_PLACE_NAME
          ? weather.place.name
          : CURRENT_PLACE_NAME;
    const place = { ...located, name: displayName };
    state.settings.weather = place;
    saveState(state);
    if (shownSame && weather.forecast) {
      // 坐标没变：保留当前卡片，只在后台静默更新。
      weatherRequestId += 1;
      weather.place = place;
      if (weatherStale()) refreshWeather();
      else patchWeatherCard();
    } else {
      const cached = loadWeatherCache();
      if (cached && samePlace(cached.place, located)) {
        weatherRequestId += 1;
        weather.place = place;
        weather.forecast = cached.forecast;
        weather.fetchedAt = cached.fetchedAt;
        weather.status = 'ready';
        weather.error = '';
        patchWeatherCard();
        if (weatherStale()) refreshWeather();
      } else {
        applyWeatherPlace();
      }
    }
    const knownCity = savedSame && saved.name !== CURRENT_PLACE_NAME;
    const city = knownCity ? displayName : await resolveWeatherPlaceName(place);
    if (announce) toast(city ? `已定位到${city}` : '已切换到当前位置');
    return true;
  } catch (error) {
    if (!silent) toast(geolocationErrorMessage(error), 'danger');
    return false;
  }
}

// 首次打开（还没保存城市）或一直跟随「当前位置」时，自动用定位显示当地天气。
// 系统里已经拒绝定位就不再自动询问；浏览器里只自动弹一次权限请求。
async function autoLocateWeather() {
  if (weatherAutoLocateAttempted) return;
  weatherAutoLocateAttempted = true;
  const geolocation = globalThis.navigator?.geolocation;
  if (!geolocation?.getCurrentPosition) return;
  const saved = normalizePlace(state?.settings?.weather);
  if (saved && saved.name !== CURRENT_PLACE_NAME && !saved.auto) return;

  let permission = 'prompt';
  try {
    if (globalThis.navigator?.permissions?.query) {
      permission = (await globalThis.navigator.permissions.query({ name: 'geolocation' })).state;
    }
  } catch {
    /* 没有 permissions API 时按 prompt 处理 */
  }
  if (permission === 'denied') return;
  if (permission === 'prompt' && weatherAutoAsked()) return;
  markWeatherAutoAsked();
  await locateWeather({ silent: true, announce: false });
}

function renderWeather() {
  const place = weather.place || weatherPlace();
  const head = `<div class="weather-head">
    <span class="weather-place">${icon('map-pin', 13)}${esc(place.name)}</span>
    <span class="weather-updated">${
      weather.forecast && weather.fetchedAt
        ? `${completedClock(weather.fetchedAt)} 更新${weather.status === 'stale' ? ' · 本次更新失败' : ''}`
        : ''
    }</span>
    <span class="weather-actions">
      <button class="text-link" type="button" data-action="weather-locate">我的位置</button>
      <button class="text-link" type="button" data-action="weather-refresh">刷新</button>
    </span>
  </div>`;
  const forecast = weather.forecast;
  if (!forecast) {
    const text = weather.status === 'error'
      ? '天气暂时取不到，检查网络后再试。'
      : '正在获取天气…';
    weatherRenderedHtml = `<section class="weather" aria-label="天气">
      ${head}
      <p class="weather-empty">${text}</p>
    </section>`;
    return weatherRenderedHtml;
  }

  const today = todayStr();
  const days = forecastWindow(forecast, today, 5);
  const todayInfo = days.find((day) => day.date === today) || null;
  const now = forecast.current || {};
  const subParts = [
    todayInfo ? `最高 ${temperatureText(todayInfo.max)} · 最低 ${temperatureText(todayInfo.min)}` : '',
    now.apparent !== null && now.apparent !== undefined ? `体感 ${temperatureText(now.apparent)}` : '',
  ].filter(Boolean);
  const detailParts = [
    todayInfo && todayInfo.precip !== null ? `降水 ${Math.round(todayInfo.precip)}%` : '',
    now.humidity !== null && now.humidity !== undefined ? `湿度 ${Math.round(now.humidity)}%` : '',
    now.wind !== null && now.wind !== undefined ? `风 ${Math.round(now.wind)} km/h` : '',
  ].filter(Boolean);
  const nowHtml = `<div class="weather-now">
    <span class="weather-now-icon" aria-hidden="true">${icon(now.icon || 'cloud', 34)}</span>
    <span class="weather-now-temp">${temperatureText(now.temp)}</span>
    <span class="weather-now-copy">
      <span class="weather-now-cond">${esc(now.label || '天气')}</span>
      ${subParts.length ? `<span class="weather-now-sub">${subParts.join(' · ')}</span>` : ''}
      ${detailParts.length ? `<span class="weather-now-detail">${detailParts.join(' · ')}</span>` : ''}
    </span>
  </div>`;
  const dayHtml = days
    .map((day) => {
      const name = day.date === today ? '今天' : day.date === addDays(today, 1) ? '明天' : weekdayShort(day.date);
      const precipText = day.precip !== null && day.precip !== undefined ? `${Math.round(day.precip)}%` : '—';
      return `<div class="weather-day ${day.date === today ? 'is-today' : ''}" role="listitem" aria-label="${esc(
        name,
      )} ${esc(day.label)}，最高 ${temperatureText(day.max)}，最低 ${temperatureText(day.min)}，降水概率 ${precipText}">
        <span class="weather-day-name">${name}</span>
        <span class="weather-day-icon" aria-hidden="true">${icon(day.icon || 'cloud', 18)}</span>
        <span class="weather-day-temp"><strong>${temperatureText(day.max)}</strong><span>${temperatureText(day.min)}</span></span>
        <span class="weather-day-rain">${precipText}</span>
      </div>`;
    })
    .join('');
  weatherRenderedHtml = `<section class="weather" aria-label="天气">
    ${head}
    <div class="weather-body">
      ${nowHtml}
      ${days.length > 1 ? `<div class="weather-days" role="list" aria-label="今天起未来几天天气">${dayHtml}</div>` : ''}
    </div>
  </section>`;
  return weatherRenderedHtml;
}

/* ---------- Overview ---------- */
function renderOverview() {
  const today = todayStr();
  const todayEvents = scheduleOn(state, today);
  const allDay = todayEvents.filter((event) => event.kind !== 'task' && event.allDay).length;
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
  const overBudget = budget.budget > 0 && budget.expense > budget.budget;

  const todayDate = new Date(`${today}T00:00:00`);
  const heroTitle = todayEvents.length ? `今天有 ${todayEvents.length} 件安排` : '今天没有安排';
  const heroLine = nextEvent
    ? `下一项 ${nextEvent.kind === 'task' ? '待办' : nextEvent.allDay ? '全天' : nextEvent.start} · ${esc(
        nextEvent.title,
      )}`
    : todayEvents.length
      ? '今天的安排都完成了。'
      : '留一点空白，或者安排一件想做的事。';

  const shownEvents = todayEvents.slice(0, 3);
  const moreCount = todayEvents.length - shownEvents.length;
  const agendaRows = shownEvents
    .map((event) => {
      const isTask = event.kind === 'task';
      const project = event.projectId ? projectById(event.projectId) : null;
      const time = isTask
        ? '<strong>待办</strong>'
        : event.allDay
          ? '<strong>全天</strong>'
          : `<strong>${esc(event.start)}</strong><span>${esc(event.end)}</span>`;
      const metaParts = [
        project
          ? `<span class="project-inline"><i class="dot" style="background:${project.color}"></i>${esc(
              project.name,
            )}</span>`
          : isTask
            ? '待办'
            : '个人安排',
        isTask ? null : eventReminderChip(event) || null,
        isTask ? null : event.note ? esc(event.note) : null,
      ].filter(Boolean);
      return `<div class="agenda-row ${isTask ? 'is-task ' : ''}${event.done ? 'is-done' : ''}" style="${eventVars(event)}">
        <button class="check-btn" type="button" ${eventToggleAttrs(event)} aria-pressed="${
          event.done
        }" aria-label="${event.done ? '标记为未完成' : '标记为已完成'}：${esc(event.title)}">${icon(
          'check',
          13,
        )}</button>
        <div class="agenda-time">${time}</div>
        <button class="agenda-main" type="button" ${eventOpenAttrs(event)}>
          <span class="agenda-title">${esc(event.title)}</span>
          <span class="agenda-meta">${metaParts.join(' · ')}</span>
          ${event.done ? doneStamp(event.completedAt) : ''}
        </button>
      </div>`;
    })
    .join('');

  const todayBody = todayEvents.length
    ? `<div class="today-list">${agendaRows}</div>`
    : `<div class="today-empty"><span>今天没有安排</span><button class="text-link" type="button" data-action="new-event">新建一件</button></div>`;
  const moreLine = moreCount
    ? `<div class="today-more"><span>还有 ${moreCount} 件安排</span><a class="text-link" href="#calendar">查看日历 ${icon(
        'arrow-right',
        14,
      )}</a></div>`
    : '';

  const bars = week
    .map((day) => {
      const height = day.total > 0 ? Math.max(8, (day.total / maxWeek) * 100) : 2;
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
      ? renderCategoryRank(catItems, expenseTotal)
      : `<div class="empty-state compact">
          <h4>本月还没有支出</h4>
          <p>记下第一笔，支出分类会排在这里。</p>
          <div class="empty-actions"><button class="btn subtle small" type="button" data-action="new-transaction">记一笔</button></div>
        </div>`;

  const projectsPanelEmpty = `<div class="empty-state compact">
    <h4>还没有项目</h4>
    <p>把正在做的事建成项目，关联日程和费用。</p>
    <div class="empty-actions"><button class="btn subtle small" type="button" data-action="new-project">${icon(
      'plus',
      15,
    )} 新建项目</button></div>
  </div>`;

  return `<div class="overview">
    <section class="today-sheet" aria-label="今日概览">
      <div class="today-head">
        <div class="today-date">
          <span class="today-seal" aria-hidden="true">
            <span class="seal-month">${todayDate.getMonth() + 1}月</span>
            <span class="seal-day">${todayDate.getDate()}</span>
          </span>
          <div class="today-copy">
            <p class="today-meta">${fullDateLabel(today, { withYear: false })}</p>
            <h2>${heroTitle}</h2>
            <p class="today-next">${heroLine}</p>
          </div>
        </div>
        <div class="today-actions">
          <button class="hero-btn solid" type="button" data-action="new-event">${icon('plus', 16)} 新建日程</button>
          <button class="hero-btn ghost" type="button" data-action="new-transaction">${icon('wallet', 16)} 记一笔</button>
        </div>
      </div>
      ${renderWeather()}
      ${todayBody}
      ${moreLine}
    </section>

    <section class="figures" aria-label="本月数字">
      ${figureCard({
        label: '今日安排',
        value: String(todayEvents.length),
        unit: '件',
        sub: todayEvents.length
          ? `已完成 ${eventDone} 件 · 待办 ${todayEvents.length - eventDone} 件${
              allDay ? ` · 全天 ${allDay} 件` : ''
            }`
          : '今天还没有安排',
      })}
      ${figureCard({
        label: '进行中项目',
        value: String(activeCount),
        unit: '个',
        sub: state.projects.length
          ? `${pausedCount} 个已暂停 · ${projectsDone} 个已完成`
          : '还没有项目',
      })}
      ${figureCard({
        label: '本月支出',
        value: moneySmart(budget.expense),
        sub: budget.budget > 0
          ? `预算 ${moneySmart(budget.budget)} · 已用 ${Math.round(budget.percent)}%${
              overBudget ? '，已超支' : ''
            }`
          : '尚未设置月预算',
        alert: overBudget,
      })}
      ${figureCard({
        label: '本月结余',
        value: balanceMoney(budget.balance),
        sub: `收入 ${moneySmart(incomeTotal)} · 支出 ${moneySmart(expenseTotal)}`,
      })}
    </section>

    <div class="overview-grid">
      <section class="panel" aria-labelledby="overviewWeekTitle">
        <div class="panel-head">
          <h3 id="overviewWeekTitle">近 7 天支出</h3>
          <a class="text-link" href="#ledger">明细 ${icon('arrow-right', 14)}</a>
        </div>
        <div class="week-spend-total"><strong>${moneySmart(weekTotal)}</strong><span>近 7 天累计支出</span></div>
        <div class="mini-bars" role="img" aria-label="近 7 天每日支出柱状图">${bars}</div>
      </section>

      <section class="panel" aria-labelledby="overviewCategoriesTitle">
        <div class="panel-head">
          <h3 id="overviewCategoriesTitle">本月支出构成</h3>
          <span class="panel-note">${monthLabel(monthKey(today))}</span>
        </div>
        ${catHtml}
      </section>

      <section class="panel overview-projects" aria-labelledby="overviewProjectsTitle">
        <div class="panel-head">
          <h3 id="overviewProjectsTitle">项目进度</h3>
          <a class="text-link" href="#projects">全部项目 ${icon('arrow-right', 14)}</a>
        </div>
        ${projects.length ? `<div class="project-list">${projectRows}</div>` : projectsPanelEmpty}
      </section>
    </div>
  </div>`;
}

/* ---------- Calendar ---------- */
function almanacHtml(dateStr) {
  const info = lunarDayFull(dateStr);
  if (!info || !info.lunar || !info.almanac) {
    return `<section class="almanac-card" aria-label="农历与黄历">
      <p class="almanac-empty">该日期超出农历数据范围（${LUNAR_RANGE.minYear}–${LUNAR_RANGE.maxYear} 年）。</p>
    </section>`;
  }
  const a = info.almanac;
  const lunar = info.lunar;
  const status = info.holiday
    ? `<span class="almanac-status ${info.holiday.isWork ? 'is-work' : 'is-rest'}">${
        info.holiday.isWork ? '班' : '休'
      }</span>`
    : `<span class="almanac-status ${info.isRest ? 'is-rest' : ''}">${info.isRest ? '周末' : '工作日'}</span>`;
  const chipNames = [];
  if (info.term) chipNames.push({ text: info.term, cls: 'is-term' });
  if (info.holiday) chipNames.push({ text: info.holiday.name, cls: 'is-holiday' });
  for (const festival of info.festivals) {
    if (festival === info.holiday?.name || festival === info.term) continue;
    chipNames.push({ text: festival, cls: 'is-festival' });
  }
  const chips = chipNames.length
    ? `<div class="almanac-chips">${chipNames
        .map((chip) => `<span class="almanac-chip ${chip.cls}">${esc(chip.text)}</span>`)
        .join('')}</div>`
    : '';
  const termText = info.term
    ? `今日 ${info.term}`
    : [
        info.prevTerm ? `${info.prevTerm.name} ${info.prevTerm.days} 天前` : '',
        info.nextTerm ? `${info.nextTerm.name} ${info.nextTerm.days} 天后` : '',
      ]
        .filter(Boolean)
        .join(' · ');
  const yi = a.yi.map((value) => `<span class="yiji-chip is-yi">${esc(value)}</span>`).join('');
  const ji = a.ji.map((value) => `<span class="yiji-chip is-ji">${esc(value)}</span>`).join('');
  const dayGan = a.dayGanZhi[0];
  const dayZhi = a.dayGanZhi[1];
  return `<section class="almanac-card" aria-label="农历${esc(lunar.text)}，黄历">
    <div class="almanac-head">
      <div class="almanac-title">
        <p class="almanac-lunar">农历${esc(lunar.text)}</p>
        <p class="almanac-gz">${esc(lunar.yearGanZhi)}年 · ${esc(lunar.monthGanZhi)}月 · ${esc(
          lunar.dayGanZhi,
        )}日 · 属${esc(lunar.zodiac)}</p>
      </div>
      ${status}
    </div>
    ${chips}
    <div class="almanac-yiji">
      <div class="almanac-yiji-row">
        <span class="yiji-key is-yi">宜</span>
        <div class="yiji-values">${yi}</div>
      </div>
      <div class="almanac-yiji-row">
        <span class="yiji-key is-ji">忌</span>
        <div class="yiji-values">${ji}</div>
      </div>
    </div>
    <dl class="almanac-facts">
      <div><dt>冲煞</dt><dd>冲${esc(a.chongShengXiao)}（${esc(a.chongGan)}${esc(a.chong)}）· 煞${esc(a.sha)}</dd></div>
      <div><dt>值神</dt><dd>${esc(a.tianShen)} · ${esc(a.tianShenType)} · ${esc(a.tianShenLuck)}</dd></div>
      <div><dt>建除</dt><dd>${esc(a.zhiXing)}</dd></div>
      <div><dt>纳音</dt><dd>${esc(a.naYin)}</dd></div>
      <div><dt>星宿</dt><dd>${esc(a.xiu)} · ${esc(a.xiuLuck)}</dd></div>
      <div><dt>节气</dt><dd>${esc(termText)}</dd></div>
    </dl>
    <details class="almanac-more">
      <summary>更多黄历</summary>
      <dl class="almanac-facts">
        <div class="is-wide"><dt>胎神</dt><dd>${esc(a.tai)}${a.monthTai ? ` · 月胎神 ${esc(a.monthTai)}` : ''}</dd></div>
        <div class="is-wide"><dt>方位</dt><dd>喜神 ${esc(a.xi)} · 福神 ${esc(a.fu)} · 财神 ${esc(a.cai)}</dd></div>
        <div class="is-wide"><dt>贵人</dt><dd>阳贵 ${esc(a.yangGui)} · 阴贵 ${esc(a.yinGui)}</dd></div>
        <div class="is-wide"><dt>太岁</dt><dd>日 ${esc(a.taiSui)} · 月 ${esc(a.taiSuiMonth)} · 年 ${esc(a.taiSuiYear)}</dd></div>
        <div class="is-wide"><dt>吉神</dt><dd>${esc(a.jiShen.join(' '))}</dd></div>
        <div class="is-wide"><dt>凶煞</dt><dd>${esc(a.xiongSha.join(' '))}</dd></div>
        <div class="is-wide"><dt>彭祖</dt><dd>${esc(a.pengZuGan)}；${esc(a.pengZuZhi)}</dd></div>
        <div><dt>五行</dt><dd>日干 ${esc(dayGan + a.wuXingGan)} · 日支 ${esc(dayZhi + a.wuXingZhi)}</dd></div>
      </dl>
    </details>
  </section>`;
}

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
        const events = scheduleOn(state, date);
        const info = lunarDayBrief(date);
        const lunarClass = info?.term
          ? 'is-term'
          : info?.holiday || info?.festivals?.length
            ? 'is-festival'
            : '';
        const eventHtml = events
          .map((event) => {
            const isTask = event.kind === 'task';
            const project = event.projectId ? projectById(event.projectId) : null;
            return `<button class="week-event ${isTask ? 'is-task ' : ''}${
              event.done ? 'is-done' : ''
            }" type="button" style="${eventVars(event)}" ${eventOpenAttrs(event)} aria-label="${
              isTask ? '编辑任务' : '编辑日程'
            }：${esc(event.title)}">
              <span class="week-event-body">
                <span class="week-event-time">${esc(eventShortTime(event))}</span>
                <span class="week-event-title">${esc(event.title)}</span>
                <span class="week-event-project">${
                  project
                    ? `<i class="dot" style="background:${project.color}"></i>${esc(project.name)}`
                    : isTask
                      ? '待办'
                      : '个人安排'
                }${
                  !isTask && event.reminder !== null && event.reminder !== undefined
                    ? ` · ${icon('bell', 11)}${esc(reminderText(event.reminder))}`
                    : ''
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
            )}${info?.lunar ? `（农历${info.lunar.text}）` : ''} 的安排">
              <span class="week-day-week">${weekdayShort(date)}</span>
              <span class="week-day-date">${Number(date.slice(8, 10))}</span>
            </button>
            <button class="icon-btn small" type="button" data-action="new-event-date" data-date="${date}" aria-label="在 ${dayLabel(
              date,
            )} 新建日程">${icon('plus', 16)}</button>
          </div>
          <div class="week-day-lunar">
            <span class="week-day-lunar-text ${lunarClass}">${esc(info?.shortLabel || '')}</span>
            ${
              info?.badge
                ? `<span class="day-badge ${info.badge === '休' ? 'is-rest' : 'is-work'}" aria-label="${
                    info.badge === '休' ? '休息日' : '调休上班'
                  }">${info.badge}</span>`
                : ''
            }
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
          <h2>${esc(title)}</h2>
          <p class="view-sub">一周安排一览，点日期定位当天，点日程可编辑。</p>
        </div>
        ${controls}
      </div>
      <div class="week-scroll"><div class="week-grid">${dayColumns}</div></div>
      <div class="week-almanac">${almanacHtml(selected)}</div>
    </div>`;
  }

  const cells = monthCells(anchor);
  const grid = cells
    .map((cell) => {
      const events = scheduleOn(state, cell.date);
      const info = lunarDayBrief(cell.date);
      const lunarClass = info?.term
        ? 'is-term'
        : info?.holiday || info?.festivals?.length
          ? 'is-festival'
          : '';
      const shown = events.slice(0, 3);
      const extra = events.length - shown.length;
      const pills = shown
        .map((event) => {
          const isTask = event.kind === 'task';
          return `<button class="event-pill ${isTask ? 'is-task ' : ''}${
            event.done ? 'is-done' : ''
          }" type="button" style="${eventVars(event)}" ${eventOpenAttrs(event)} title="${esc(
            `${eventShortTime(event)} ${event.title}${
              !isTask && event.reminder !== null && event.reminder !== undefined
                ? ` · ${reminderText(event.reminder)}`
                : ''
            }`,
          )}">
            <span class="ev-time">${esc(eventShortTime(event))}</span>
            <span class="ev-title">${esc(event.title)}</span>
          </button>`;
        })
        .join('');
      const cellClass = [
        'day-cell',
        cell.inMonth ? '' : 'is-outside',
        cell.date === selected ? 'is-selected' : '',
        cell.date === today ? 'is-today' : '',
      ]
        .filter(Boolean)
        .join(' ');
      const ariaDate = `${fullDateLabel(cell.date)}${
        info?.lunar ? `，农历${info.lunar.text}` : ''
      }${info?.term ? `，${info.term}` : ''}${
        info?.festivals?.length ? `，${info.festivals.join('、')}` : ''
      }${info?.holiday ? `，${info.holiday.name}${info.holiday.isWork ? '调休上班' : '放假'}` : ''}${
        events.length ? `，${events.length} 项安排` : ''
      }`;
      return `<div class="${cellClass}" data-action="select-day" data-date="${cell.date}">
        <div class="day-cell-head">
          <button class="day-num" type="button" data-action="select-day" data-date="${
            cell.date
          }" aria-label="${ariaDate}" aria-pressed="${cell.date === selected}" ${
            cell.date === today ? 'aria-current="date"' : ''
          }><time datetime="${cell.date}">${Number(cell.date.slice(8, 10))}</time></button>
          ${
            info?.shortLabel
              ? `<span class="day-lunar ${lunarClass}" title="${esc(
                  `${info.lunar?.text || ''}${info.term ? ` · ${info.term}` : ''}${
                    info.festivals?.length ? ` · ${info.festivals.join('、')}` : ''
                  }`,
                )}">${esc(info.shortLabel)}</span>`
              : ''
          }
          ${
            info?.badge
              ? `<span class="day-badge ${info.badge === '休' ? 'is-rest' : 'is-work'}" aria-label="${
                  info.badge === '休' ? '休息日' : '调休上班'
                }">${info.badge}</span>`
              : ''
          }
        </div>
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

  const selectedEvents = scheduleOn(state, selected);
  const dayExpense = sumTransactions(transactionsOn(state, selected), 'expense');
  const dayEventsHtml = selectedEvents
    .map((event) => {
      const isTask = event.kind === 'task';
      const project = event.projectId ? projectById(event.projectId) : null;
      return `<div class="day-event ${isTask ? 'is-task ' : ''}${
        event.done ? 'is-done' : ''
      }" style="${eventVars(event)}">
        <button class="check-btn" type="button" ${eventToggleAttrs(event)} aria-pressed="${
          event.done
        }" aria-label="${event.done ? '标记为未完成' : '标记为已完成'}：${esc(event.title)}">${icon(
          'check',
          13,
        )}</button>
        <button class="day-event-main" type="button" ${eventOpenAttrs(event)}>
          <span class="day-event-title">${esc(event.title)}</span>
          <span class="day-event-meta">${esc(eventTimeText(event))}${
            project
              ? ` · <span class="project-inline"><i class="dot" style="background:${project.color}"></i>${esc(
                  project.name,
                )}</span>`
              : isTask
                ? ''
                : ' · 个人安排'
          }${eventReminderChip(event) ? ` · ${eventReminderChip(event)}` : ''}</span>
          ${!isTask && event.note ? `<span class="day-event-note">${esc(event.note)}</span>` : ''}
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
            <p class="day-relative">${relativeDayLabel(selected, today)}</p>
            <h3>${
              selected === today
                ? `<span class="today-seal seal-sm" aria-hidden="true"><span class="seal-day">${Number(
                    selected.slice(8, 10),
                  )}</span></span> `
                : ''
            }${dayLabel(selected)}</h3>
            <p class="day-week">${weekdayLong(selected)}</p>
          </div>
          <button class="icon-btn" type="button" data-action="new-event-date" data-date="${selected}" aria-label="在 ${dayLabel(
            selected,
          )} 新建日程">${icon('plus', 19)}</button>
        </div>
        ${almanacHtml(selected)}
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
function filteredProjects() {
  if (!['all', ...Object.keys(PROJECT_STATUS)].includes(ui.projectFilter)) ui.projectFilter = 'all';
  const sorted = [...state.projects].sort(
    (a, b) => projectOrder(a) - projectOrder(b) || diffDays(b.startDate, a.startDate),
  );
  return ui.projectFilter === 'all'
    ? sorted
    : sorted.filter((project) => project.status === ui.projectFilter);
}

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
  const visible = filteredProjects();
  const ganttMode = ui.projectsMode === 'gantt';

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
            <button class="icon-btn small" type="button" data-action="export-project-gantt" data-id="${esc(
              project.id,
            )}" title="导出项目甘特图" aria-label="导出项目甘特图：${esc(
              project.name,
            )}">${icon('download', 16)}</button>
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
        <h2>${ganttMode ? '项目甘特图' : '项目清单'}</h2>
        <p class="view-sub">${
          ganttMode
            ? '把任务放进时间轴，看清每个项目的起止、排期与今天的位置。'
            : '用任务进度和预算，追踪每一个正在推进的计划。'
        }</p>
      </div>
      <div class="view-actions projects-view-actions">
        <div class="segmented view-switch" role="group" aria-label="项目视图切换">
          <button type="button" class="${ganttMode ? '' : 'active'}" data-action="set-projects-mode" data-mode="list" aria-pressed="${!ganttMode}">${icon(
            'list',
            15,
          )}<span>清单</span></button>
          <button type="button" class="${ganttMode ? 'active' : ''}" data-action="set-projects-mode" data-mode="gantt" aria-pressed="${ganttMode}">${icon(
            'bar-chart',
            15,
          )}<span>甘特图</span></button>
        </div>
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
    ${
      visible.length
        ? ganttMode
          ? renderGantt(visible, today)
          : `<div class="project-grid">${cards}</div>`
        : empty
    }
  </div>`;
}

/* ---------- Project Gantt ---------- */
function scheduledTasks(project) {
  return project.tasks
    .filter((task) => isDateStr(task.startDate) && isDateStr(task.endDate))
    .sort(
      (a, b) =>
        a.startDate.localeCompare(b.startDate) ||
        a.endDate.localeCompare(b.endDate) ||
        Number(a.done) - Number(b.done),
    );
}

function ganttBarGeometry(layout, start, end, inset) {
  const from = Math.max(0, Math.min(layout.totalDays - 1, diffDays(layout.start, start)));
  const to = Math.max(from, Math.min(layout.totalDays - 1, diffDays(layout.start, end)));
  const left = from * layout.dayWidth + inset;
  const width = Math.max(8, (to - from + 1) * layout.dayWidth - inset * 2);
  return `left:${left}px;width:${width}px`;
}

function renderGantt(projects, today) {
  const zoom = ui.ganttZoom === 'week' ? 'week' : 'day';
  const layout = buildGanttLayout(projects, today, zoom);
  const { dayWidth, totalDays, todayOffset, days, months, weeks } = layout;
  const totalW = totalDays * dayWidth;
  const zoomButtons = [
    { key: 'day', label: '日' },
    { key: 'week', label: '周' },
  ]
    .map(
      (option) => `<button type="button" class="${zoom === option.key ? 'active' : ''}" data-action="set-gantt-zoom" data-zoom="${
        option.key
      }" aria-pressed="${zoom === option.key}">${option.label}</button>`,
    )
    .join('');

  const datedCount = projects.reduce((count, project) => count + scheduledTasks(project).length, 0);
  const unscheduledCount = projects.reduce(
    (count, project) =>
      count + project.tasks.filter((task) => !isDateStr(task.startDate) && !isDateStr(task.endDate)).length,
    0,
  );

  const monthsHtml = months
    .map(
      (month) =>
        `<span class="gantt-month" style="width:${month.days * dayWidth}px"><span class="gantt-month-label">${esc(
          month.label,
        )}</span></span>`,
    )
    .join('');
  const daysHtml = days
    .map(
      (day) =>
        `<span class="gantt-day ${day.isWeekend ? 'is-weekend' : ''} ${
          day.isToday ? 'is-today' : ''
        }" style="width:${dayWidth}px"><span class="gantt-dow">${weekdayNarrow(
          day.date,
        )}</span><span class="gantt-dom">${day.day}</span></span>`,
    )
    .join('');
  const weeksHtml = weeks
    .map((week) => {
      const width = week.days * dayWidth;
      const label = width >= 56 ? `${week.label} ${week.dayLabel}` : week.label;
      return `<span class="gantt-week" style="width:${width}px"><span class="gantt-week-label">${esc(
        label,
      )}</span></span>`;
    })
    .join('');

  const overlay = [];
  for (const day of days) {
    if (day.isWeekend) {
      overlay.push(
        `<span class="gantt-weekend" style="left:${day.index * dayWidth}px;width:${dayWidth}px"></span>`,
      );
    }
  }
  if (zoom === 'day') {
    for (const day of days) {
      overlay.push(
        `<span class="gantt-gridline ${day.isMonthStart ? 'is-month' : ''}" style="left:${
          day.index * dayWidth
        }px"></span>`,
      );
    }
  } else {
    for (const week of weeks) {
      overlay.push(`<span class="gantt-gridline" style="left:${week.startIndex * dayWidth}px"></span>`);
    }
    for (const month of months.slice(1)) {
      overlay.push(
        `<span class="gantt-gridline is-month" style="left:${month.startIndex * dayWidth}px"></span>`,
      );
    }
  }
  overlay.push(
    `<span class="gantt-today-line" style="left:${(todayOffset + 0.5) * dayWidth}px"></span>`,
  );

  const rows = [];
  for (const project of projects) {
    const stats = projectStats(state, project, today);
    const pct = Math.round(projectProgress(project) * 100);
    const pStart = isDateStr(project.startDate) ? project.startDate : layout.start;
    const pEnd =
      isDateStr(project.endDate) && project.endDate >= pStart ? project.endDate : pStart;
    const tasks = scheduledTasks(project);
    const undated = project.tasks.filter(
      (task) => !isDateStr(task.startDate) && !isDateStr(task.endDate),
    ).length;
    const projectSub = `${esc(PROJECT_STATUS[project.status] || '')} · 任务 ${stats.taskDone}/${
      stats.taskTotal
    }${undated ? ` · <span class="gantt-unscheduled">${undated} 项未排期</span>` : ''}`;
    rows.push(`<div class="gantt-row gantt-row-project" style="--project-color:${
      project.color
    }" data-project-id="${esc(project.id)}">
      <div class="gantt-label gantt-label-project">
        <div class="gantt-project-head">
          <button class="gantt-project-btn" type="button" data-action="edit-project" data-id="${esc(
            project.id,
          )}" title="编辑项目：${esc(project.name)}">
            <span class="gantt-project-dot" aria-hidden="true"></span>
            <span class="gantt-project-name">${esc(project.name)}</span>
          </button>
          <button class="gantt-export-btn" type="button" data-action="export-project-gantt" data-id="${esc(
            project.id,
          )}" title="导出项目甘特图" aria-label="导出项目甘特图：${esc(
            project.name,
          )}">${icon('download', 14)}</button>
        </div>
        <span class="gantt-project-sub">${projectSub}</span>
      </div>
      <div class="gantt-track">
        <button class="gantt-project-bar" type="button" data-action="edit-project" data-id="${esc(
          project.id,
        )}" style="${ganttBarGeometry(layout, pStart, pEnd, 2)}" title="项目周期：${esc(
          formatDateRange(pStart, pEnd),
        )}，任务完成 ${pct}%" aria-label="编辑项目：${esc(project.name)}，周期 ${esc(
          formatDateRange(pStart, pEnd),
        )}，任务完成 ${pct}%">
          <span class="gantt-project-fill" style="width:${pct}%"></span>
        </button>
      </div>
    </div>`);
    for (const task of tasks) {
      const overdue = !task.done && task.endDate < today;
      const rangeText = formatDateRange(task.startDate, task.endDate);
      const stateText = task.done ? '已完成' : overdue ? '已逾期' : '';
      rows.push(`<div class="gantt-row gantt-row-task ${
        task.done ? 'is-done' : ''
      }" style="--project-color:${project.color}" data-project-id="${esc(project.id)}" data-task-id="${esc(
        task.id,
      )}">
        <div class="gantt-label gantt-label-task">
          <button class="gantt-task-btn ${task.done ? 'is-done' : ''}" type="button" data-action="edit-project" data-id="${esc(
            project.id,
          )}" title="编辑任务：${esc(task.title)}（${esc(project.name)}）">
            <span class="gantt-task-check" aria-hidden="true">${
              task.done ? icon('check', 11) : ''
            }</span>
            <span class="gantt-task-title">${esc(task.title)}</span>
          </button>
          <span class="gantt-task-meta${overdue ? ' is-overdue' : ''}">${esc(rangeText)}${
            stateText ? ` <span class="gantt-task-state">· ${esc(stateText)}</span>` : ''
          }</span>
        </div>
        <div class="gantt-track">
          <button class="gantt-task-bar ${task.done ? 'is-done' : ''} ${
            overdue ? 'is-overdue' : ''
          }" type="button" data-action="edit-project" data-id="${esc(
            project.id,
          )}" style="${ganttBarGeometry(layout, task.startDate, task.endDate, 3)}" title="${esc(
            task.title,
          )}：${esc(rangeText)}${stateText ? `，${stateText}` : ''}" aria-label="编辑任务：${esc(
            task.title,
          )}，${esc(rangeText)}${stateText ? `，${stateText}` : ''}">${
            task.done ? `<span class="gantt-task-done" aria-hidden="true">${icon('check', 10)}</span>` : ''
          }</button>
        </div>
      </div>`);
    }
    if (!tasks.length) {
      rows.push(`<div class="gantt-row gantt-row-task gantt-row-hint" style="--project-color:${
        project.color
      }">
        <div class="gantt-label gantt-label-task"><span class="gantt-hint-label">暂无已排期任务</span></div>
        <div class="gantt-track"><span class="gantt-hint-text">${
          undated ? `${undated} 项任务等待排期，点上方“自动排期”安排日期` : '点击项目名称或色条编辑排期'
        }</span></div>
      </div>`);
    }
  }

  return `<section class="gantt-panel" aria-label="项目甘特图">
    <div class="gantt-toolbar">
      <div class="gantt-legend" aria-hidden="true">
        <span class="gantt-legend-item"><i class="gantt-legend-swatch project"></i>项目周期</span>
        <span class="gantt-legend-item"><i class="gantt-legend-swatch task"></i>任务</span>
        <span class="gantt-legend-item"><i class="gantt-legend-swatch task done"></i>已完成</span>
        <span class="gantt-legend-item"><i class="gantt-legend-line"></i>今天</span>
      </div>
      <div class="gantt-controls">
        ${
          unscheduledCount
            ? `<button class="btn subtle small gantt-auto-btn" type="button" data-action="auto-schedule-tasks">${icon(
                'calendar-plus',
                15,
              )}<span>自动排期 ${unscheduledCount} 项</span></button>`
            : `<span class="gantt-all-scheduled">${icon('check-circle', 14)} 任务均已排期</span>`
        }
        <div class="segmented gantt-zoom" role="group" aria-label="甘特图时间刻度">${zoomButtons}</div>
      </div>
    </div>
    <div class="gantt-scroll" tabindex="0" role="region" aria-label="项目甘特图时间轴，可横向和纵向滚动">
      <div class="gantt-chart" style="--gantt-w:${totalW}px;--day-w:${dayWidth}px" data-today-offset="${todayOffset}">
        <div class="gantt-header">
          <div class="gantt-corner">
            <span class="gantt-corner-title">项目 / 任务</span>
            <span class="gantt-corner-sub">${projects.length} 个项目 · ${datedCount} 项已排期</span>
          </div>
          <div class="gantt-timeline">
            <div class="gantt-months">${monthsHtml}</div>
            ${zoom === 'day' ? `<div class="gantt-days">${daysHtml}</div>` : `<div class="gantt-weeks">${weeksHtml}</div>`}
          </div>
        </div>
        <div class="gantt-body">
          <div class="gantt-overlay" aria-hidden="true">${overlay.join('')}</div>
          ${rows.join('')}
        </div>
      </div>
    </div>
    <div class="gantt-foot">
      <span>${icon('info', 13)} 点击色条或任务名称可编辑排期；点项目右侧的下载按钮可导出该项目甘特图。</span>
      <span class="gantt-foot-tip">时间轴覆盖 ${esc(formatDateRange(layout.start, layout.end))}</span>
    </div>
  </section>`;
}

function restoreGanttScroll() {
  const scroller = document.querySelector('.gantt-scroll');
  if (!scroller) return;
  if (ganttScrollLeft !== null) {
    scroller.scrollLeft = ganttScrollLeft;
    return;
  }
  const chart = scroller.querySelector('.gantt-chart');
  const corner = scroller.querySelector('.gantt-corner');
  if (!chart || !corner) return;
  const dayWidth = Number.parseFloat(getComputedStyle(chart).getPropertyValue('--day-w')) || 34;
  const offset = Number(chart.dataset.todayOffset) || 0;
  const labelWidth = corner.getBoundingClientRect().width || 0;
  const viewport = Math.max(0, scroller.clientWidth - labelWidth);
  const todayX = (offset + 0.5) * dayWidth;
  const max = Math.max(0, scroller.scrollWidth - scroller.clientWidth);
  scroller.scrollLeft = Math.max(0, Math.min(max, Math.round(todayX - viewport * 0.32)));
}

async function exportProjectGantt(projectId) {
  const project = state.projects.find((item) => item.id === projectId);
  if (!project) {
    toast('项目不存在，可能已经被删除。', 'danger');
    return;
  }
  try {
    await exportProjectGanttPng(project);
    toast('项目甘特图已导出（PNG）');
  } catch (error) {
    console.warn('Gantt export failed', error);
    toast('甘特图导出失败，请稍后重试。', 'danger');
  }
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
      const attachmentNames = (transaction.attachments || [])
        .map((attachment) => attachment?.name || '')
        .filter(Boolean)
        .join(' ');
      return `${transaction.note} ${transaction.category} ${project?.name || ''} ${transaction.amount} ${(
        transaction.tags || []
      ).join(' ')} ${attachmentNames}`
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
  const tags = (transaction.tags || [])
    .map((tag) => `<span class="tx-tag">#${esc(tag)}</span>`)
    .join('');
  const attachments = Array.isArray(transaction.attachments) ? transaction.attachments : [];
  const attachmentNames = attachments.map((attachment) => attachment?.name || '').filter(Boolean).join('、');
  const attachmentBadge = attachments.length
    ? `<span class="tx-attach-count" title="附件：${esc(attachmentNames)}" aria-label="附件：${esc(
        attachmentNames,
      )}">${icon('paperclip', 12)} ${attachments.length}</span>`
    : '';
  const sign = transaction.type === 'income' ? '+' : '-';
  return `<div class="tx-row">
    <span class="cat-icon" style="--cat-color:${meta.color}">${icon(meta.icon, 18)}</span>
    <button class="tx-main" type="button" data-action="edit-transaction" data-id="${esc(
      transaction.id,
    )}" aria-label="编辑账目：${esc(title)}">
      <span class="tx-title">${esc(title)}</span>
      <span class="tx-meta"><span class="tx-meta-text">${esc(metaText)}</span>${attachmentBadge}</span>
      ${tags ? `<span class="tx-tags">${tags}</span>` : ''}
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
      ? renderCategoryRank(catItems, expenseTotal)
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
            <h3 id="ledgerListTitle">收支明细 <span class="count-badge" id="txCount">${list.length}</span></h3>
          </div>
          <button class="btn subtle small" type="button" data-action="open-reimbursement">${icon(
            'download',
            15,
          )} 报销明细</button>
        </div>
        <div class="tx-toolbar">
          <div class="segmented" role="group" aria-label="账目类型">${typeButtons}</div>
          <select id="txProject" class="select-sm" aria-label="按项目筛选">${projectFilterOptions}</select>
          <div class="search-field">
            ${icon('search', 16)}
            <input id="txSearch" type="search" placeholder="搜索备注、分类、项目、标签、附件" aria-label="搜索账目" autocomplete="off" value="${esc(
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

/* ---------- Rendering: knowledge base ---------- */
function noteTimeLabel(timestamp) {
  const date = new Date(Number(timestamp));
  if (!Number.isFinite(date.getTime())) return '';
  const today = todayStr();
  const day = `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
  const clock = `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
  if (day === today) return `今天 ${clock}`;
  if (day === addDays(today, -1)) return `昨天 ${clock}`;
  const month = Number(day.slice(5, 7));
  const dateNumber = Number(day.slice(8, 10));
  if (day.slice(0, 4) === today.slice(0, 4)) return `${month}月${dateNumber}日`;
  return `${day.slice(0, 4)}年${month}月${dateNumber}日`;
}

function kbHasNarrowing() {
  return (
    ui.kbCollection !== 'all' ||
    ui.kbTag !== '' ||
    ui.kbQuery.trim() !== '' ||
    ui.kbProject !== 'all'
  );
}

function kbFiltered() {
  return filterNotes(state.notes, {
    query: ui.kbQuery,
    collection: ui.kbCollection,
    tag: ui.kbTag,
    sort: ui.kbSort,
    project: ui.kbProject,
  });
}

function noteCardHtml(note) {
  const project = note.projectId ? projectById(note.projectId) : null;
  const attachmentCount = (note.attachments || []).length;
  const tags = (note.tags || [])
    .map(
      (tag) =>
        `<button class="chip kb-tag-chip" type="button" data-action="select-kb-tag" data-tag="${esc(
          tag,
        )}" aria-label="查看标签 ${esc(tag)} 下的笔记">#${esc(tag)}</button>`,
    )
    .join('');
  const excerpt = noteExcerpt(note, 120);
  return `<article class="kb-card${note.pinned ? ' is-pinned' : ''}">
    <button class="kb-card-main" type="button" data-action="open-note" data-id="${esc(
      note.id,
    )}" aria-label="阅读笔记：${esc(note.title)}">
      <span class="kb-card-top">
        <span class="kb-card-labels">
          <span class="kb-collection-name">${esc(noteCollection(note))}</span>
          ${
            project
              ? `<span class="kb-card-project" style="--project-tint:${tint(project.color)}"><span class="kb-project-dot" style="--project-color:${esc(
                  project.color,
                )}"></span>${esc(project.name)}</span>`
              : ''
          }
        </span>
        ${note.pinned ? `<span class="kb-pin-mark">${icon('pin', 12)} 置顶</span>` : ''}
      </span>
      <span class="kb-card-title">${esc(note.title)}</span>
      <span class="kb-card-excerpt">${excerpt ? esc(excerpt) : '还没有正文'}</span>
      <span class="kb-card-meta">${noteWordCount(note)} 字${
        attachmentCount ? ` · ${icon('paperclip', 12)} ${attachmentCount} 个附件` : ''
      } · 更新于 ${noteTimeLabel(note.updatedAt)}</span>
    </button>
    ${tags ? `<div class="kb-card-tags">${tags}</div>` : ''}
    <div class="kb-card-actions">
      <button class="icon-btn small${note.pinned ? ' is-on' : ''}" type="button" data-action="toggle-note-pin" data-id="${esc(
        note.id,
      )}" aria-label="${note.pinned ? '取消置顶' : '置顶'}：${esc(note.title)}" aria-pressed="${
        note.pinned
      }">${icon('pin', 15)}</button>
      <button class="icon-btn small" type="button" data-action="edit-note" data-id="${esc(
        note.id,
      )}" aria-label="编辑笔记：${esc(note.title)}">${icon('pencil', 15)}</button>
      <button class="icon-btn small danger-ghost" type="button" data-action="delete-note" data-id="${esc(
        note.id,
      )}" aria-label="删除笔记：${esc(note.title)}">${icon('trash', 15)}</button>
    </div>
  </article>`;
}

function emptyKbHtml() {
  if (!state.notes.length) {
    return `<div class="empty-state">
      <span class="empty-icon">${icon('book-open', 22)}</span>
      <h4>知识库还是空的</h4>
      <p>先写一篇笔记：可以是一个想法、一段摘录，或者一份清单。</p>
      <div class="empty-actions"><button class="btn primary small" type="button" data-action="new-note">${icon(
        'plus',
        16,
      )} 新建笔记</button></div>
    </div>`;
  }
  if (ui.kbQuery.trim()) {
    return `<div class="empty-state compact">
      <span class="empty-icon">${icon('search', 22)}</span>
      <h4>没有匹配的笔记</h4>
      <p>换个关键词，或清除栏目、标签、项目筛选后再看看。</p>
      <div class="empty-actions"><button class="btn subtle small" type="button" data-action="clear-kb-filters">清除筛选</button></div>
    </div>`;
  }
  if (kbHasNarrowing()) {
    return `<div class="empty-state compact">
      <span class="empty-icon">${icon('book-open', 22)}</span>
      <h4>这里还没有笔记</h4>
      <p>换一个栏目、标签或项目，也可以为这个视角新建一篇。</p>
      <div class="empty-actions">
        <button class="btn subtle small" type="button" data-action="clear-kb-filters">清除筛选</button>
        <button class="btn primary small" type="button" data-action="new-note">${icon('plus', 16)} 新建笔记</button>
      </div>
    </div>`;
  }
  return '';
}

function kbListHtml(list) {
  if (!list.length) return emptyKbHtml();
  return `<div class="kb-grid">${list.map(noteCardHtml).join('')}</div>`;
}

function refreshKbList() {
  const listEl = document.querySelector('#kbList');
  if (!listEl) return;
  const list = kbFiltered();
  listEl.innerHTML = kbListHtml(list);
  const count = document.querySelector('#kbCount');
  if (count) count.textContent = String(list.length);
  const clearButton = document.querySelector('#kbSearchClear');
  if (clearButton) clearButton.hidden = !ui.kbQuery;
  const filtersButton = document.querySelector('#kbClearFilters');
  if (filtersButton) filtersButton.hidden = !kbHasNarrowing();
  const projectSelect = document.querySelector('#kbProject');
  if (projectSelect && projectSelect.value !== ui.kbProject) projectSelect.value = ui.kbProject;
}

function renderKnowledge() {
  const collections = noteCollectionList(state.notes);
  const tags = noteTagList(state.notes);
  if (ui.kbCollection !== 'all' && !collections.some((item) => item.name === ui.kbCollection)) {
    ui.kbCollection = 'all';
  }
  if (ui.kbTag && !tags.some((item) => item.name === ui.kbTag)) {
    ui.kbTag = '';
  }
  if (
    ui.kbProject !== 'all' &&
    ui.kbProject !== 'none' &&
    !state.projects.some((project) => project.id === ui.kbProject)
  ) {
    ui.kbProject = 'all';
  }
  if (!NOTE_SORT_OPTIONS.some((option) => option.key === ui.kbSort)) {
    ui.kbSort = 'updated';
  }
  const list = kbFiltered();
  const stats = noteStats(state.notes);
  const collectionButtons = [
    `<button class="chip${ui.kbCollection === 'all' ? ' active' : ''}" type="button" data-action="select-kb-collection" data-collection="all" aria-pressed="${
      ui.kbCollection === 'all'
    }">全部 <span>${state.notes.length}</span></button>`,
    ...collections.map(
      (item) =>
        `<button class="chip${ui.kbCollection === item.name ? ' active' : ''}" type="button" data-action="select-kb-collection" data-collection="${esc(
          item.name,
        )}" aria-pressed="${ui.kbCollection === item.name}">${esc(item.name)} <span>${
          item.count
        }</span></button>`,
    ),
  ].join('');
  const tagButtons = tags.length
    ? tags
        .map(
          (item) =>
            `<button class="chip kb-tag-chip${
              ui.kbTag === item.name ? ' active' : ''
            }" type="button" data-action="select-kb-tag" data-tag="${esc(
              item.name,
            )}" aria-pressed="${ui.kbTag === item.name}">#${esc(item.name)} <span>${
              item.count
            }</span></button>`,
        )
        .join('')
    : `<p class="field-hint">还没有标签。编辑笔记时在「标签」里添加，用空格或逗号分隔。</p>`;
  const sortOptions = NOTE_SORT_OPTIONS.map(
    (option) =>
      `<option value="${option.key}" ${option.key === ui.kbSort ? 'selected' : ''}>${
        option.label
      }</option>`,
  ).join('');

  return `<div class="view-stack">
    <div class="view-head">
      <div>
        <h2>全部笔记</h2>
        <p class="view-sub">${stats.total} 篇笔记 · ${stats.collections} 个栏目 · ${stats.tags} 个标签 · ${stats.words} 字${
          stats.recent ? ` · 近 7 天更新 ${stats.recent} 篇` : ''
        }</p>
      </div>
      <div class="view-actions">
        <div class="search-field kb-search">
          ${icon('search', 16)}
          <input id="kbSearch" type="search" placeholder="搜索标题、正文、标签" aria-label="搜索笔记" autocomplete="off" value="${esc(
            ui.kbQuery,
          )}">
          <button class="icon-btn small search-clear" id="kbSearchClear" type="button" data-action="clear-kb-search" aria-label="清除搜索" ${
            ui.kbQuery ? '' : 'hidden'
          }>${icon('x', 15)}</button>
        </div>
      </div>
    </div>
    <div class="kb-layout">
      <aside class="kb-aside" aria-label="栏目与标签">
        <section class="panel kb-nav" aria-labelledby="kbCollectionsTitle">
          <div class="panel-head">
            <div><h3 id="kbCollectionsTitle">栏目</h3></div>
            <span class="panel-note">${collections.length} 个</span>
          </div>
          <div class="filter-chips">${collectionButtons}</div>
        </section>
        <section class="panel kb-nav" aria-labelledby="kbTagsTitle">
          <div class="panel-head">
            <div><h3 id="kbTagsTitle">标签</h3></div>
            <span class="panel-note">${tags.length} 个</span>
          </div>
          <div class="filter-chips">${tagButtons}</div>
        </section>
      </aside>
      <section class="panel kb-main" aria-labelledby="kbListTitle">
        <div class="panel-head">
          <div>
            <h3 id="kbListTitle">笔记 <span class="count-badge" id="kbCount">${list.length}</span></h3>
          </div>
          <div class="kb-tools">
            <button class="btn ghost small" id="kbClearFilters" type="button" data-action="clear-kb-filters" ${
              kbHasNarrowing() ? '' : 'hidden'
            }>清除筛选</button>
            <select id="kbProject" class="select-sm" aria-label="按项目筛选笔记">
              <option value="all" ${ui.kbProject === 'all' ? 'selected' : ''}>全部项目</option>
              ${state.projects
                .map(
                  (project) =>
                    `<option value="${esc(project.id)}" ${ui.kbProject === project.id ? 'selected' : ''}>${esc(
                      project.name,
                    )}</option>`,
                )
                .join('')}
              <option value="none" ${ui.kbProject === 'none' ? 'selected' : ''}>未关联项目</option>
            </select>
            <select id="kbSort" class="select-sm" aria-label="笔记排序">${sortOptions}</select>
          </div>
        </div>
        <div id="kbList">${kbListHtml(list)}</div>
      </section>
    </div>
  </div>`;
}

/* ---------- Dialogs ---------- */
function syncModalOpenClass() {
  const open = document.querySelector('dialog.modal[open]');
  document.documentElement.classList.toggle('modal-open', Boolean(open));
}

function openDialog(html, size = 'md', extraClass = '') {
  const root = document.querySelector('#modalRoot');
  if (!root) return null;
  flushClosingDialogs();
  const dialog = document.createElement('dialog');
  dialog.className = extraClass ? `modal ${extraClass}` : 'modal';
  dialog.dataset.size = size;
  const originEl =
    (lastActionEl instanceof HTMLElement ? lastActionEl : null) ||
    (document.activeElement instanceof HTMLElement ? document.activeElement : null);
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
    cleanupDialogSession(dialog);
    dialog.remove();
    syncModalOpenClass();
    globalThis.setTimeout(() => checkReminders(), 40);
  });
  root.appendChild(dialog);
  dialog.showModal();
  document.documentElement.classList.add('modal-open');
  return dialog;
}

function closeDialog(dialog) {
  if (!dialog || !dialog.open) return;
  if (prefersReducedMotion() || dialog.classList.contains('is-closing')) {
    if (!dialog.classList.contains('is-closing')) dialog.close();
    return;
  }
  dialog.classList.add('is-closing');
  closingDialog = dialog;
  globalThis.setTimeout(() => {
    if (closingDialog === dialog) closingDialog = null;
    if (dialog.open) dialog.close();
  }, 170);
}

function flushClosingDialogs() {
  document.querySelectorAll('dialog.modal.is-closing').forEach((item) => {
    if (item.open) item.close();
  });
  closingDialog = null;
}

function closeAllDialogs() {
  pendingConfirm = null;
  document.querySelectorAll('dialog.modal[open]').forEach((dialog) => dialog.close());
  closingDialog = null;
}

function openConfirm({ title, message, confirmLabel = '确定', danger = false, onConfirm }) {
  pendingConfirm = onConfirm;
  const dialog = openDialog(
    `<div class="modal-card">
      <div class="modal-head">
        <div><h2>${esc(title)}</h2></div>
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

/* ---------- Dialog sessions: blob URLs, voice, note AI ---------- */
const dialogBlobUrls = new WeakMap();

function blobUrlFor(dialog, key, blob) {
  if (!dialog) return URL.createObjectURL(blob);
  let map = dialogBlobUrls.get(dialog);
  if (!map) {
    map = new Map();
    dialogBlobUrls.set(dialog, map);
  }
  if (map.has(key)) return map.get(key);
  const url = URL.createObjectURL(blob);
  map.set(key, url);
  return url;
}

function revokeDialogBlobUrls(dialog) {
  const map = dialogBlobUrls.get(dialog);
  if (!map) return;
  for (const url of map.values()) {
    try {
      URL.revokeObjectURL(url);
    } catch {
      // ignore
    }
  }
  dialogBlobUrls.delete(dialog);
}

async function openAttachmentImage(id, meta) {
  let record = null;
  try {
    record = await getAttachmentBlob(id);
  } catch {
    record = null;
  }
  if (!record?.blob) {
    toast('图片文件缺失，可能没有随备份导入。', 'danger');
    return;
  }
  const url = URL.createObjectURL(record.blob);
  const title = meta?.name || '附件图片';
  const dialog = openDialog(
    `<div class="modal-card kb-lightbox-card">
      <div class="modal-head">
        <div><p class="modal-sub">附件图片</p><h2>${esc(title)}</h2></div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body kb-lightbox-body"><img src="${url}" alt="${esc(title)}"></div>
    </div>`,
    'lg',
  );
  if (dialog) dialog.addEventListener('close', () => URL.revokeObjectURL(url), { once: true });
}

async function downloadAttachmentBlob(id, name = '') {
  let record = null;
  try {
    record = await getAttachmentBlob(id);
  } catch {
    record = null;
  }
  if (!record?.blob) {
    toast('附件文件缺失，可能没有随备份导入。', 'danger');
    return;
  }
  const url = URL.createObjectURL(record.blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = name || record.name || '附件';
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function cleanupDialogSession(dialog) {
  if (voiceSession && (voiceSession.dialog === dialog || dialog.contains(voiceSession.target))) {
    stopVoice();
  }
  const noteForm = dialog.querySelector('form[data-form="note"]');
  if (noteForm) abortNoteAi(noteForm);
  revokeDialogBlobUrls(dialog);
}

/* ---------- Voice input ---------- */
function findVoiceTarget(button) {
  const id = button.dataset.target || '';
  if (!id) return null;
  const scope = button.closest('form') || document;
  return scope.querySelector(`#${id}`) || document.getElementById(id);
}

function insertTextAtCursor(input, text) {
  if (!input || !text) return;
  const value = String(input.value || '');
  const start = typeof input.selectionStart === 'number' ? input.selectionStart : value.length;
  const end = typeof input.selectionEnd === 'number' ? input.selectionEnd : value.length;
  const before = value.slice(0, start);
  const after = value.slice(end);
  input.value = `${before}${text}${after}`;
  const caret = before.length + text.length;
  try {
    input.setSelectionRange(caret, caret);
  } catch {
    // ignore
  }
  input.dispatchEvent(new Event('input', { bubbles: true }));
}

function setVoiceButtonState(button, active) {
  if (!button) return;
  if (!button.dataset.voiceIdleHtml) button.dataset.voiceIdleHtml = button.innerHTML;
  button.classList.toggle('is-recording', active);
  button.setAttribute('aria-pressed', String(active));
  button.innerHTML = active
    ? `${icon('stop', 14)}<span>停止</span>`
    : button.dataset.voiceIdleHtml;
}

function updateVoiceHint(hint, text) {
  if (!hint) return;
  hint.hidden = !text;
  hint.textContent = text || '';
}

function stopVoice() {
  const session = voiceSession;
  if (!session) return;
  voiceSession = null;
  try {
    session.controller?.abort();
  } catch {
    // ignore
  }
  setVoiceButtonState(session.button, false);
  updateVoiceHint(session.hint, '');
}

function toggleVoice(button) {
  const target = findVoiceTarget(button);
  if (!target) return;
  if (voiceSession && voiceSession.target === target) {
    stopVoice();
    return;
  }
  stopVoice();
  if (!isSpeechSupported()) {
    toast('当前浏览器不支持语音输入，可以换用 Chrome 或 Edge 试试。', 'danger');
    return;
  }
  const form = button.closest('form');
  const hint =
    form?.querySelector(`[data-voice-target="${target.id}"][data-voice-hint]`) || null;
  const dialog = button.closest('dialog');
  const controller = createSpeechController({
    onFinal: (text) => {
      if (text) insertTextAtCursor(target, text);
      updateVoiceHint(hint, '');
    },
    onInterim: (text) => updateVoiceHint(hint, text ? `正在听：${text}` : '正在听…'),
    onState: (active) => {
      if (!active && voiceSession && voiceSession.controller === controller) {
        voiceSession = null;
        setVoiceButtonState(button, false);
        updateVoiceHint(hint, '');
      }
    },
    onError: ({ message }) => {
      toast(message, 'danger');
      const session = voiceSession;
      if (session && session.controller === controller) {
        voiceSession = null;
        setVoiceButtonState(button, false);
        updateVoiceHint(hint, message);
      }
    },
  });
  voiceSession = { controller, target, button, hint, dialog };
  const started = controller.start();
  if (started) {
    setVoiceButtonState(button, true);
    updateVoiceHint(hint, '正在听…');
  } else {
    voiceSession = null;
  }
}

async function copyText(text, okMessage = '已复制') {
  const value = String(text ?? '');
  if (!value) {
    toast('没有可复制的内容', 'danger');
    return;
  }
  try {
    await navigator.clipboard.writeText(value);
    toast(okMessage);
    return;
  } catch {
    // Fall back to a temporary textarea below.
  }
  const textarea = document.createElement('textarea');
  textarea.value = value;
  textarea.setAttribute('readonly', '');
  textarea.style.position = 'fixed';
  textarea.style.opacity = '0';
  document.body.appendChild(textarea);
  textarea.select();
  let ok = false;
  try {
    ok = document.execCommand('copy');
  } catch {
    ok = false;
  }
  textarea.remove();
  toast(ok ? okMessage : '复制失败，请手动选择文本', ok ? '' : 'danger');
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
          <div class="field" data-field="reminder">
            <label for="eventReminder">提醒</label>
            <select class="select" id="eventReminder" name="reminder">${reminderOptionsHtml(
              event ? event.reminder : state.settings.defaultReminder,
            )}</select>
            <p class="field-hint">到点会弹出应用内提醒；全天日程以当天 ${ALL_DAY_REMINDER_HOUR}:00 为基准时间。</p>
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
  const reminder = normalizeReminder(String(data.get('reminder') ?? ''));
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
    reminder,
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
function draftProjectRange() {
  const form = document.querySelector('form[data-form="project"]');
  const startField = form?.querySelector('#projectStart')?.value;
  const endField = form?.querySelector('#projectEnd')?.value;
  const start = isDateStr(startField)
    ? startField
    : isDateStr(projectDraft?.startDate)
      ? projectDraft.startDate
      : todayStr();
  const end = isDateStr(endField)
    ? endField
    : isDateStr(projectDraft?.endDate)
      ? projectDraft.endDate
      : addDays(start, 30);
  return { startDate: start, endDate: end < start ? start : end };
}

function normalizeDraftTaskDates(task) {
  const start = isDateStr(task?.startDate)
    ? task.startDate
    : isDateStr(task?.endDate)
      ? task.endDate
      : null;
  if (!start) return { startDate: null, endDate: null };
  const end = isDateStr(task?.endDate) && task.endDate >= start ? task.endDate : start;
  return { startDate: start, endDate: end };
}

function updateDraftTaskDateInput(target) {
  if (!projectDraft || !target.matches('.task-date-input')) return false;
  const row = target.closest('[data-task-id]');
  const task = projectDraft.tasks.find((item) => item.id === row?.dataset.taskId);
  if (!task) return true;
  const startInput = row.querySelector('[data-task-start]');
  const endInput = row.querySelector('[data-task-end]');
  const value = isDateStr(target.value) ? target.value : '';
  if (!value) {
    task.startDate = null;
    task.endDate = null;
    if (startInput) startInput.value = '';
    if (endInput) endInput.value = '';
    return true;
  }
  if (target.hasAttribute('data-task-start')) {
    task.startDate = value;
    if (!isDateStr(task.endDate) || task.endDate < value) {
      task.endDate = value;
      if (endInput) endInput.value = value;
    }
  } else {
    task.endDate = value;
    if (!isDateStr(task.startDate) || task.startDate > value) {
      task.startDate = value;
      if (startInput) startInput.value = value;
    }
  }
  return true;
}

function renderProjectTaskRows() {
  const list = document.querySelector('#draftTaskList');
  const count = document.querySelector('#taskCount');
  if (!list || !projectDraft) return;
  if (count) count.textContent = `${projectDraft.tasks.length} 项`;
  if (!projectDraft.tasks.length) {
    list.innerHTML = '<p class="task-empty">还没有任务。把项目拆成几个可完成的小步骤，并给它们排上日期。</p>';
    return;
  }
  list.innerHTML = projectDraft.tasks
    .map((task) => {
      const dates = normalizeDraftTaskDates(task);
      return `<div class="task-row ${task.done ? 'is-done' : ''}" data-task-id="${esc(task.id)}">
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
          <div class="task-dates">
            <label class="task-date-field">
              <span class="task-date-label">开始</span>
              <input class="input task-date-input" type="date" value="${esc(
                dates.startDate || '',
              )}" data-task-start aria-label="任务开始日期：${esc(task.title)}">
            </label>
            <span class="task-date-sep" aria-hidden="true">–</span>
            <label class="task-date-field">
              <span class="task-date-label">结束</span>
              <input class="input task-date-input" type="date" value="${esc(
                dates.endDate || '',
              )}" data-task-end aria-label="任务结束日期：${esc(task.title)}">
            </label>
          </div>
          ${task.done ? doneStamp(task.completedAt) : ''}
        </div>
        <button class="icon-btn small danger-ghost" type="button" data-action="remove-draft-task" data-task-id="${esc(
          task.id,
        )}" aria-label="移除任务：${esc(task.title)}">${icon('trash', 15)}</button>
      </div>`;
    })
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
  const range = draftProjectRange();
  const suggested = nextTaskRange(projectDraft.tasks, range.startDate, range.endDate) || {
    startDate: range.startDate,
    endDate: range.startDate,
  };
  projectDraft.tasks.push({
    id: uid('task'),
    title,
    done: false,
    completedAt: null,
    startDate: suggested.startDate,
    endDate: suggested.endDate,
  });
  input.value = '';
  renderProjectTaskRows();
  input.focus();
}

function projectLocationTime(timestamp) {
  const date = new Date(Number(timestamp));
  if (!Number.isFinite(date.getTime())) return '';
  return `${pad2(date.getMonth() + 1)}-${pad2(date.getDate())} ${completedClock(timestamp)}`;
}

function renderProjectLocationField() {
  const location = normalizeProjectLocation(projectDraft?.location);
  if (!location) {
    return `<div class="project-location-empty">
      <p class="project-location-hint">记录项目所在地点，之后可以直接选择地图导航过去。</p>
      <button class="btn subtle small" type="button" data-action="project-locate" ${
        projectLocating ? 'disabled' : ''
      }>${icon('target', 14)}<span>${projectLocating ? '正在定位…' : '获取当前位置'}</span></button>
    </div>`;
  }
  const metaParts = [formatProjectCoords(location)];
  const time = location.capturedAt ? projectLocationTime(location.capturedAt) : '';
  if (time) metaParts.push(time);
  return `<div class="project-location-set">
    <div class="project-location-current">
      <span class="project-location-pin" aria-hidden="true">${icon('map-pin', 16)}</span>
      <div class="project-location-copy">
        <div class="project-location-address" id="projectLocationAddress">${esc(
          location.address || '已记录位置',
        )}</div>
        <div class="project-location-meta">${esc(metaParts.join(' · '))}</div>
      </div>
    </div>
    <div class="project-location-name">
      <label for="projectLocationName">位置名称</label>
      <input class="input" id="projectLocationName" name="locationName" type="text" maxlength="${PROJECT_LOCATION_MAX_ADDRESS}" placeholder="例如：客户公司、活动现场" autocomplete="off" value="${esc(
        location.address,
      )}">
    </div>
    <div class="project-location-actions">
      <button class="btn subtle small" type="button" data-action="project-navigate">${icon(
        'map-pin',
        14,
      )}<span>选择导航</span></button>
      <button class="btn ghost small" type="button" data-action="project-locate" ${
        projectLocating ? 'disabled' : ''
      }>${icon('target', 14)}<span>${projectLocating ? '正在定位…' : '重新定位'}</span></button>
      <button class="btn ghost small" type="button" data-action="project-location-clear">${icon(
        'x',
        14,
      )}<span>清除位置</span></button>
    </div>
  </div>`;
}

function refreshProjectLocationField() {
  const box = document.querySelector('#projectLocation');
  if (box) box.innerHTML = renderProjectLocationField();
}

function locateProjectDraft() {
  if (!projectDraft || projectLocating) return;
  const geolocation = globalThis.navigator?.geolocation;
  if (!geolocation?.getCurrentPosition) {
    toast(projectLocationErrorMessage({ code: 2 }), 'danger');
    return;
  }
  const token = ++projectLocationToken;
  projectLocating = true;
  refreshProjectLocationField();
  const isStale = () =>
    token !== projectLocationToken || !projectDraft || !document.querySelector('#projectLocation');
  try {
    geolocation.getCurrentPosition(
      (position) => {
        if (isStale()) return;
        projectLocating = false;
        const previous = normalizeProjectLocation(projectDraft.location);
        const location = normalizeProjectLocation({
          latitude: position?.coords?.latitude,
          longitude: position?.coords?.longitude,
          address: previous?.address || '',
          capturedAt: Date.now(),
        });
        if (!location) {
          refreshProjectLocationField();
          toast(projectLocationErrorMessage({ code: 2 }), 'danger');
          return;
        }
        projectDraft.location = location;
        refreshProjectLocationField();
        toast('已获取当前位置');
      },
      (error) => {
        if (isStale()) return;
        projectLocating = false;
        refreshProjectLocationField();
        toast(projectLocationErrorMessage(error), 'danger');
      },
      // 实时位置：高精度、不缓存旧坐标、15 秒超时。
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    );
  } catch {
    projectLocating = false;
    refreshProjectLocationField();
    toast(projectLocationErrorMessage({ code: 2 }), 'danger');
  }
}

function openProjectNavigationPicker() {
  const location = normalizeProjectLocation(projectDraft?.location);
  if (!location) {
    toast('先获取当前位置，再选择导航。', 'danger');
    return;
  }
  const providers = NAV_PROVIDERS.map(
    (item) => `<button class="nav-provider" type="button" data-action="project-navigate" data-provider="${
      item.id
    }">
      <span class="nav-provider-icon" aria-hidden="true">${icon('map-pin', 17)}</span>
      <span class="nav-provider-label">${esc(item.label)}</span>
      <span class="nav-provider-arrow" aria-hidden="true">${icon('arrow-up-right', 15)}</span>
    </button>`,
  ).join('');
  openDialog(
    `<div class="modal-card">
      <div class="modal-head">
        <div>
          <h2>选择导航</h2>
          <p class="modal-sub">用所选地图前往「${esc(navigationName(location))}」</p>
        </div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body">
        <div class="nav-provider-list">${providers}</div>
      </div>
      <div class="modal-foot">
        <div class="modal-foot-left"></div>
        <div class="modal-foot-right">
          <button class="btn subtle" type="button" data-action="close-modal">取消</button>
        </div>
      </div>
    </div>`,
    'sm',
  );
}

function openProjectModal(id, options = {}) {
  const taskId = options?.taskId || '';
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
    startDate,
    endDate,
    location: normalizeProjectLocation(project?.location),
  };
  projectLocating = false;
  projectLocationToken += 1;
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
            )}" ${taskId ? '' : 'autofocus'}>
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
          <div class="field project-location" data-field="location">
            <span class="field-label">项目位置</span>
            <div class="project-location-box" id="projectLocation">${renderProjectLocationField()}</div>
          </div>
          <div class="task-editor">
            <div class="task-editor-head">
              <div class="task-editor-title">
                <span class="field-label">任务清单</span>
                <span class="task-count" id="taskCount">0 项</span>
              </div>
              <button class="btn subtle small task-auto-btn" type="button" data-action="fill-draft-task-dates">${icon(
                'calendar-plus',
                14,
              )}<span>自动排期</span></button>
            </div>
            <p class="task-editor-hint">给任务设置起止日期，任务会按日期进入总览与日历的当天安排（显示为「待办」）；留空则暂不进入日程。</p>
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
    if (taskId) {
      const row = [...dialog.querySelectorAll('.task-row')].find(
        (item) => item.dataset.taskId === taskId,
      );
      if (!row) {
        toast('任务不存在，可能已经被删除。', 'danger');
      } else {
        row.classList.add('is-target');
        if (typeof row.scrollIntoView === 'function') {
          row.scrollIntoView({ block: 'center', behavior: 'smooth' });
        }
        const titleInput = row.querySelector('.task-title-input');
        if (titleInput) titleInput.focus({ preventScroll: true });
      }
    }
    dialog.addEventListener('close', () => {
      projectLocationToken += 1;
      projectLocating = false;
      syncModalOpenClass();
    });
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
    .map((task) => {
      const dates = normalizeDraftTaskDates(task);
      return {
        id: task.id || uid('task'),
        title: String(task.title || '').trim().slice(0, 80),
        done: Boolean(task.done),
        completedAt:
          task.done && Number.isFinite(Number(task.completedAt)) ? Number(task.completedAt) : null,
        startDate: dates.startDate,
        endDate: dates.endDate,
      };
    })
    .filter((task) => task.title);
  const pendingInput = document.querySelector('#newTaskInput');
  const pendingTitle = pendingInput ? pendingInput.value.trim().slice(0, 80) : '';
  if (pendingTitle) {
    const pendingDates = normalizeDraftTaskDates(
      nextTaskRange(tasks, startDate, endDate) || { startDate, endDate },
    );
    tasks.push({
      id: uid('task'),
      title: pendingTitle,
      done: false,
      completedAt: null,
      ...pendingDates,
    });
  }

  const index = editingId ? state.projects.findIndex((item) => item.id === editingId) : -1;
  const existing = index >= 0 ? state.projects[index] : null;
  const draftLocation = normalizeProjectLocation(projectDraft?.location);
  const location = draftLocation
    ? normalizeProjectLocation({
        ...draftLocation,
        address: String(data.get('locationName') ?? draftLocation.address ?? ''),
      })
    : null;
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
    location,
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
          <div class="field" data-field="tags">
            <label for="txTags">标签</label>
            <input class="input" id="txTags" name="tags" type="text" maxlength="160" autocomplete="off" placeholder="例如：差旅 报销（空格或逗号分隔）" list="txTagSuggestions" value="${esc(
              (transaction?.tags || []).join(' '),
            )}">
            <datalist id="txTagSuggestions">${reimbursementTags(state.transactions)
              .map((tag) => `<option value="${esc(tag)}"></option>`)
              .join('')}</datalist>
            <p class="field-hint">给账目加标签后，可以在账本页按标签生成报销明细表。</p>
          </div>
          <div class="field" data-field="attachments">
            <div class="kb-editor-bar">
              <span class="kb-field-label">附件</span>
              <button class="btn ghost small" type="button" data-action="pick-transaction-attachments">${icon(
                'paperclip',
                14,
              )}<span>添加照片或文档</span></button>
            </div>
            <input id="txAttachmentInput" type="file" multiple accept="${ATTACHMENT_ACCEPT}" hidden>
            <div class="kb-attach-editor" id="txAttachmentList"></div>
            <p class="field-hint">单个文件不超过 ${fileSizeLabel(
              TRANSACTION_ATTACHMENT_MAX_BYTES,
            )}，最多 ${TRANSACTION_ATTACHMENT_MAX} 个，只保存在本机；导出报销明细时会写入对应明细行的「附件」列。</p>
            <p class="field-error" data-error-for="attachments" hidden></p>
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
  if (dialog) {
    dialog.addEventListener('close', () => syncModalOpenClass());
    initTransactionEditorExtras(dialog, transaction);
  }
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

async function submitTransactionForm(form) {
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
  const tags = normalizeNoteTags(data.get('tags') || '');
  const tx = form._tx || { existing: [], pending: [], removed: new Set() };
  const keptAttachments = (tx.existing || []).filter((item) => !tx.removed.has(item.id));
  const pendingAttachments = tx.pending || [];
  const attachments = [...keptAttachments, ...pendingAttachments.map((item) => item.meta)];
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
  if (attachments.length > TRANSACTION_ATTACHMENT_MAX) {
    addError('attachments', `每笔账目最多 ${TRANSACTION_ATTACHMENT_MAX} 个附件。`);
  }
  if (firstInvalid) {
    focusInvalidField(firstInvalid);
    return;
  }

  for (const item of pendingAttachments) {
    try {
      await putAttachmentBlob({
        id: item.meta.id,
        name: item.meta.name,
        type: item.meta.type,
        size: item.meta.size,
        blob: item.file,
        createdAt: item.meta.createdAt,
      });
    } catch (error) {
      addError(
        'attachments',
        `附件写入本机失败：${error?.message || '存储不可用'}。请重试，或移除附件后再保存。`,
      );
      if (firstInvalid) focusInvalidField(firstInvalid);
      return;
    }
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
    tags,
    attachments,
    createdAt: existing?.createdAt ?? Date.now(),
  };
  if (index >= 0) state.transactions[index] = record;
  else state.transactions.push(record);
  ensureLedgerTransactionVisible(record);
  closeDialog(form.closest('dialog'));
  commit(existing ? '账目已更新' : type === 'income' ? '收入已记录' : '支出已记录');
  if (tx.removed.size) deleteAttachmentBlobs([...tx.removed]).catch(() => {});
  launchDroplet(fromRect, '[data-fx="expense"]');
}

/* ---------- Reimbursement statement ---------- */
function downloadTextFile(filename, text, mime = 'text/plain;charset=utf-8') {
  const blob = new Blob([text], { type: mime });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = filename;
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function reimbursementPreviewText(list, from, to) {
  if (!isDateStr(from) || !isDateStr(to)) return '请填写有效的起止日期。';
  if (from > to) return '结束日期不能早于开始日期。';
  const { count, total } = reimbursementSummary(list);
  if (!count) return '所选范围内没有符合条件的支出。';
  const attachmentCount = list.reduce(
    (sum, item) => sum + (Array.isArray(item.attachments) ? item.attachments.length : 0),
    0,
  );
  return `符合条件的支出：${count} 笔${
    attachmentCount ? `（含 ${attachmentCount} 个附件）` : ''
  } · 合计 ${moneySmart(total)}`;
}

function openReimbursementModal() {
  const today = todayStr();
  const range = defaultReimbursementRange(ui.ledgerMonth, today);
  const tags = reimbursementTags(state.transactions);
  const tagOptions = `<option value="">全部支出</option>${tags
    .map((tag) => `<option value="${esc(tag)}">#${esc(tag)}</option>`)
    .join('')}`;
  const list = filterReimbursements(state.transactions, { ...range, tag: '' });
  const message = reimbursementPreviewText(list, range.from, range.to);
  const dialog = openDialog(
    `<form data-form="reimbursement" novalidate>
      <div class="modal-card">
        <div class="modal-head">
          <div>
            <h2>报销明细表</h2>
            <p class="modal-sub">按起止日期和标签筛选支出，导出为 CSV 表格；每笔账目的附件文件名会写入对应明细行。</p>
          </div>
          <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
            'x',
            19,
          )}</button>
        </div>
        <div class="modal-body">
          <div class="field-row">
            <div class="field" data-field="from">
              <label for="reimbFrom">开始日期 <span class="req">*</span></label>
              <input class="input" id="reimbFrom" name="from" type="date" required value="${range.from}">
              <p class="field-error" data-error-for="from" hidden></p>
            </div>
            <div class="field" data-field="to">
              <label for="reimbTo">结束日期 <span class="req">*</span></label>
              <input class="input" id="reimbTo" name="to" type="date" required value="${range.to}">
              <p class="field-error" data-error-for="to" hidden></p>
            </div>
          </div>
          <div class="field" data-field="tag">
            <label for="reimbTag">标签</label>
            <select class="select" id="reimbTag" name="tag">${tagOptions}</select>
            <p class="field-hint">${
              tags.length
                ? '选择要报销的标签；不选标签则包含所选日期内的全部支出。'
                : '还没有带标签的支出。先在记一笔时填写标签（如「差旅」），再回来导出。'
            }</p>
            <p class="field-error" data-error-for="tag" hidden></p>
          </div>
          <p class="reimb-summary" id="reimbSummary">${esc(message)}</p>
        </div>
        <div class="modal-foot">
          <div class="modal-foot-left"></div>
          <div class="modal-foot-right">
            <button class="btn subtle" type="button" data-action="close-modal">取消</button>
            <button class="btn primary" type="submit">${icon('download', 15)} 导出 CSV</button>
          </div>
        </div>
      </div>
    </form>`,
  );
  if (dialog) dialog.addEventListener('close', () => syncModalOpenClass());
}

function updateReimbursementPreview(form) {
  const from = String(form.querySelector('[name="from"]')?.value || '');
  const to = String(form.querySelector('[name="to"]')?.value || '');
  const tag = String(form.querySelector('[name="tag"]')?.value || '');
  const list = filterReimbursements(state.transactions, { from, to, tag });
  const summary = form.querySelector('#reimbSummary');
  if (summary) summary.textContent = reimbursementPreviewText(list, from, to);
}

function submitReimbursementForm(form) {
  clearFormErrors(form);
  const data = new FormData(form);
  const from = String(data.get('from') || '');
  const to = String(data.get('to') || '');
  const tag = String(data.get('tag') || '');
  let firstInvalid = null;
  const addError = (nameKey, message) => {
    const field = showFieldError(form, nameKey, message);
    if (field && !firstInvalid) firstInvalid = field;
  };
  if (!isDateStr(from)) addError('from', '请选择有效的开始日期。');
  if (!isDateStr(to)) addError('to', '请选择有效的结束日期。');
  if (!firstInvalid && from > to) addError('to', '结束日期不能早于开始日期。');
  if (firstInvalid) {
    focusInvalidField(firstInvalid);
    return;
  }
  const list = filterReimbursements(state.transactions, { from, to, tag });
  if (!list.length) {
    if (tag) addError('tag', '所选日期内没有带这个标签的支出。');
    else addError('from', '所选日期内没有支出。');
    const field = form.querySelector('.has-error');
    if (field) focusInvalidField(field);
    return;
  }
  const csv = buildReimbursementCsv(list, {
    from,
    to,
    tag,
    projectName: (id) => projectById(id)?.name || '',
    now: new Date(),
  });
  downloadTextFile(reimbursementFileName({ from, to, tag }), `\uFEFF${csv}`, 'text/csv;charset=utf-8');
  const { total } = reimbursementSummary(list);
  const attachmentCount = list.reduce(
    (sum, item) => sum + (Array.isArray(item.attachments) ? item.attachments.length : 0),
    0,
  );
  closeDialog(form.closest('dialog'));
  toast(
    `报销明细表已导出，共 ${list.length} 笔支出${total ? ` · ${moneySmart(total)}` : ''}${
      attachmentCount ? ` · 含 ${attachmentCount} 个附件` : ''
    }`,
  );
}

/* ---------- Knowledge base dialogs ---------- */
function noteCollectionOptionsHtml(selected) {
  const names = new Set(
    [...NOTE_COLLECTION_SUGGESTIONS, ...noteCollectionList(state.notes).map((item) => item.name)].filter(
      (name) => name && name !== NOTE_COLLECTION_FALLBACK,
    ),
  );
  if (selected) names.add(selected);
  return [...names].map((name) => `<option value="${esc(name)}"></option>`).join('');
}

function noteAttachmentListHtml(note) {
  const attachments = note.attachments || [];
  if (!attachments.length) return '';
  const images = attachments.filter((item) => item.kind === 'image');
  const files = attachments.filter((item) => item.kind !== 'image');
  const imageHtml = images
    .map(
      (item) => `<button class="kb-att-thumb" type="button" data-action="preview-note-image" data-id="${esc(
        item.id,
      )}" data-note="${esc(note.id)}" aria-label="查看图片：${esc(item.name)}"><span class="kb-att-thumb-frame" data-attachment-thumb="${esc(
        item.id,
      )}">${icon('image', 20)}<img alt="${esc(item.name)}" hidden></span><span class="kb-att-thumb-name">${esc(
        item.name,
      )}</span></button>`,
    )
    .join('');
  const fileHtml = files
    .map(
      (item) => `<div class="kb-att-file" data-attachment-file="${esc(item.id)}"><span class="kb-att-file-icon">${icon(
        'file-text',
        18,
      )}</span><span class="kb-att-file-body"><span class="kb-att-file-name">${esc(
        item.name,
      )}</span><span class="kb-att-file-meta">${fileSizeLabel(item.size)}</span></span><button class="btn ghost small" type="button" data-action="download-note-attachment" data-id="${esc(
        item.id,
      )}" data-name="${esc(item.name)}" aria-label="下载附件：${esc(item.name)}">${icon('download', 15)}<span>下载</span></button></div>`,
    )
    .join('');
  return `<section class="kb-reader-attachments" aria-label="附件">
      <div class="kb-attachments-head"><span>附件</span><span class="kb-attachments-note">${
        attachments.length
      } 个 · 保存在本机</span></div>
      ${imageHtml ? `<div class="kb-attachment-grid">${imageHtml}</div>` : ''}
      ${fileHtml ? `<div class="kb-attachment-files">${fileHtml}</div>` : ''}
    </section>`;
}

async function hydrateReaderAttachments(note, dialog) {
  if (!dialog) return;
  for (const item of note.attachments || []) {
    if (item.kind === 'image') {
      const frame = dialog.querySelector(`[data-attachment-thumb="${item.id}"]`);
      if (!frame) continue;
      try {
        const record = await getAttachmentBlob(item.id);
        if (!dialog.isConnected || !frame.isConnected) return;
        if (!record?.blob) {
          frame.classList.add('is-missing');
          continue;
        }
        const url = blobUrlFor(dialog, `thumb:${item.id}`, record.blob);
        const img = frame.querySelector('img');
        if (img) {
          img.src = url;
          img.hidden = false;
        }
        frame.querySelector('svg')?.remove();
        frame.classList.add('is-loaded');
      } catch {
        if (frame.isConnected) frame.classList.add('is-missing');
      }
    } else {
      const row = dialog.querySelector(`[data-attachment-file="${item.id}"]`);
      if (!row) continue;
      getAttachmentBlob(item.id)
        .then((record) => {
          if (!dialog.isConnected || !row.isConnected) return;
          if (!record?.blob) row.classList.add('is-missing');
        })
        .catch(() => {
          if (row.isConnected) row.classList.add('is-missing');
        });
    }
  }
}

function openNoteModal(id) {
  const note = state.notes.find((item) => item.id === id);
  if (!note) {
    toast('笔记不存在，可能已经被删除。', 'danger');
    return;
  }
  const project = note.projectId ? projectById(note.projectId) : null;
  const tags = (note.tags || [])
    .map((tag) => `<span class="kb-reader-tag">#${esc(tag)}</span>`)
    .join('');
  const dialog = openDialog(
    `<div class="modal-card kb-reader-card">
      <div class="modal-head">
        <div>
          <p class="modal-sub">${esc(noteCollection(note))}${project ? ` · ${esc(project.name)}` : ''}${
            note.pinned ? ' · 置顶' : ''
          }</p>
          <h2>${esc(note.title)}</h2>
        </div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body kb-reader-body">
        <div class="kb-reader-meta">
          <span>${noteWordCount(note)} 字</span>
          <span>创建于 ${noteTimeLabel(note.createdAt)}</span>
          <span>更新于 ${noteTimeLabel(note.updatedAt)}</span>
        </div>
        ${tags ? `<div class="kb-reader-tags">${tags}</div>` : ''}
        ${noteAttachmentListHtml(note)}
        ${
          note.content.trim()
            ? `<article class="md-body">${renderNoteMarkdown(note.content)}</article>`
            : `<p class="kb-reader-empty">这篇笔记还没有正文。</p>`
        }
      </div>
      <div class="modal-foot">
        <div class="modal-foot-left">
          <button class="btn ghost small" type="button" data-action="delete-note" data-id="${esc(
            note.id,
          )}">${icon('trash', 15)} 删除笔记</button>
        </div>
        <div class="modal-foot-right">
          <button class="btn subtle" type="button" data-action="close-modal">关闭</button>
          <button class="btn primary" type="button" data-action="edit-note" data-id="${esc(
            note.id,
          )}">${icon('pencil', 15)} 编辑笔记</button>
        </div>
      </div>
    </div>`,
    'lg',
  );
  if (dialog) {
    dialog.addEventListener('close', () => syncModalOpenClass());
    hydrateReaderAttachments(note, dialog);
  }
}

const NOTE_AI_BUTTON_META = {
  summary: { icon: 'list', label: '生成摘要' },
  polish: { icon: 'sparkles', label: '润色正文' },
  title: { icon: 'pencil', label: '起标题' },
  tags: { icon: 'tag', label: '生成标签' },
  continue: { icon: 'arrow-right', label: '续写' },
};

function openNoteEditor(id, options = {}) {
  const note = id ? state.notes.find((item) => item.id === id) : null;
  if (id && !note) {
    toast('笔记不存在，可能已经被删除。', 'danger');
    return;
  }
  const presetCollection =
    note !== null
      ? note.collection || ''
      : ui.kbCollection !== 'all'
        ? ui.kbCollection
        : options.collection || '';
  const presetTag = note ? (note.tags || []).join(' ') : ui.kbTag || '';
  const presetProject =
    note !== null
      ? note.projectId || ''
      : options.projectId ||
        (ui.kbProject !== 'all' && ui.kbProject !== 'none' ? ui.kbProject : '');
  const aiConfigured = isAiConfigured(state.settings.ai);
  const aiButtons = AI_NOTE_ACTION_LIST.map((item) => {
    const meta = NOTE_AI_BUTTON_META[item.key] || { icon: 'sparkles', label: item.label };
    return `<button class="btn ghost small" type="button" data-action="note-ai-action" data-kind="${esc(
      item.key,
    )}">${icon(meta.icon, 14)}<span>${esc(item.label)}</span></button>`;
  }).join('');
  const dialog = openDialog(
    `<form data-form="note" data-id="${note ? esc(note.id) : ''}" novalidate>
      <div class="modal-card kb-editor-card">
        <div class="modal-head">
          <div><h2>${note ? '编辑笔记' : '新建笔记'}</h2></div>
          <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
            'x',
            19,
          )}</button>
        </div>
        <div class="modal-body">
          <div class="field" data-field="title">
            <div class="kb-field-head">
              <label for="noteTitle">标题 <span class="req">*</span></label>
              <button class="btn ghost small kb-voice-btn" type="button" data-action="voice-toggle" data-target="noteTitle" aria-pressed="false" aria-label="语音输入标题">${icon(
                'mic',
                14,
              )}<span>语音</span></button>
            </div>
            <input class="input" id="noteTitle" name="title" type="text" maxlength="${NOTE_MAX_TITLE}" autocomplete="off" placeholder="给这篇笔记起个名字" value="${esc(
              note?.title || '',
            )}" autofocus>
            <p class="field-error" data-error-for="title" hidden></p>
          </div>
          <div class="field-row">
            <div class="field" data-field="collection">
              <label for="noteCollection">栏目</label>
              <input class="input" id="noteCollection" name="collection" type="text" maxlength="40" list="kbCollectionList" autocomplete="off" placeholder="未分类" value="${esc(
                presetCollection,
              )}">
              <datalist id="kbCollectionList">${noteCollectionOptionsHtml(presetCollection)}</datalist>
              <p class="field-hint">沿用已有栏目，或直接输入一个新栏目。</p>
            </div>
            <div class="field" data-field="tags">
              <label for="noteTags">标签</label>
              <input class="input" id="noteTags" name="tags" type="text" maxlength="160" autocomplete="off" placeholder="例如：设计 读书" value="${esc(
                presetTag,
              )}">
              <p class="field-hint">用空格或逗号分隔，最多 ${NOTE_TAG_MAX} 个。</p>
            </div>
          </div>
          <div class="field" data-field="project">
            <label for="noteProject">关联项目</label>
            <select class="select" id="noteProject" name="projectId">${projectOptions(presetProject)}</select>
            <p class="field-hint">可以把这篇笔记挂到一个项目下，知识库支持按项目筛选。</p>
          </div>
          <div class="field kb-editor-field" data-field="content">
            <div class="kb-editor-bar">
              <label for="noteContent">正文</label>
              <div class="kb-editor-tools">
                <button class="btn ghost small kb-voice-btn" type="button" data-action="voice-toggle" data-target="noteContent" aria-pressed="false" aria-label="语音输入正文">${icon(
                  'mic',
                  14,
                )}<span>语音输入</span></button>
                <div class="segmented" role="group" aria-label="正文视图">
                  <button type="button" class="active" data-action="toggle-note-preview" data-mode="edit" aria-pressed="true">编辑</button>
                  <button type="button" data-action="toggle-note-preview" data-mode="preview" aria-pressed="false">预览</button>
                </div>
              </div>
            </div>
            <p class="kb-voice-hint" data-voice-hint data-voice-target="noteContent" hidden></p>
            <textarea class="textarea kb-editor-textarea" id="noteContent" name="content" rows="12" placeholder="# 小标题&#10;- 一条要点&#10;> 一段引用&#10;&#10;支持标题、列表、引用、代码块、加粗、斜体、行内代码和链接。">${esc(
              note?.content || '',
            )}</textarea>
            <div class="md-body kb-editor-preview" id="notePreview" hidden></div>
            <p class="field-hint">正文上限 ${NOTE_MAX_CONTENT} 字；切到「预览」可以看排版效果。</p>
            <p class="field-error" data-error-for="content" hidden></p>
          </div>
          <div class="field" data-field="attachments">
            <div class="kb-editor-bar">
              <span class="kb-field-label">附件</span>
              <button class="btn ghost small" type="button" data-action="pick-note-attachments">${icon(
                'paperclip',
                14,
              )}<span>添加照片或文档</span></button>
            </div>
            <input id="noteAttachmentInput" type="file" multiple accept="${ATTACHMENT_ACCEPT}" hidden>
            <div class="kb-attach-editor" id="noteAttachmentList"></div>
            <p class="field-hint">照片可在阅读时放大查看，文档可下载；也可以直接把截图粘贴到正文里。单个文件不超过 10 MB，最多 ${NOTE_ATTACHMENT_MAX} 个，只保存在本机。</p>
            <p class="field-error" data-error-for="attachments" hidden></p>
          </div>
          <div class="kb-ai-panel" data-ai-panel>
            <div class="kb-ai-panel-head">
              <span class="kb-ai-panel-title">${icon('sparkles', 16)}<span>AI 助手</span></span>
              <span class="panel-note">${
                aiConfigured
                  ? `使用 ${esc(state.settings.ai.model)}`
                  : '尚未配置 AI 接口'
              }</span>
            </div>
            <div class="kb-ai-actions">${aiButtons}</div>
            <p class="kb-ai-hint">${
              aiConfigured
                ? 'AI 结果会显示在这里，可一键应用到标题、标签或正文。当前笔记内容会发送到你在设置里填写的接口。'
                : '还没有配置 AI 接口，请先到「设置与数据 → AI 助手」填写接口地址与模型。'
            }</p>
            <div class="kb-ai-result" id="noteAiResult" hidden></div>
          </div>
          <label class="kb-pin-toggle">
            <input type="checkbox" name="pinned" ${note?.pinned ? 'checked' : ''}>
            <span>置顶这篇笔记</span>
          </label>
        </div>
        <div class="modal-foot">
          <div class="modal-foot-left">${
            note
              ? `<button class="btn ghost small" type="button" data-action="delete-note" data-id="${esc(
                  note.id,
                )}">${icon('trash', 15)} 删除笔记</button>`
              : ''
          }</div>
          <div class="modal-foot-right">
            <button class="btn subtle" type="button" data-action="close-modal">取消</button>
            <button class="btn primary" type="submit">${note ? '保存修改' : '保存笔记'}</button>
          </div>
        </div>
      </div>
    </form>`,
    'lg',
  );
  if (dialog) {
    dialog.addEventListener('close', () => syncModalOpenClass());
    initNoteEditorExtras(dialog, note);
  }
}

function noteDraftFromForm(form) {
  const data = new FormData(form);
  const projectId = String(data.get('projectId') || '');
  return {
    title: String(data.get('title') || '').trim(),
    content: String(data.get('content') || '').replace(/\r\n?/g, '\n'),
    collection: String(data.get('collection') || '').trim(),
    tags: normalizeNoteTags(data.get('tags') || ''),
    project: projectId && projectById(projectId) ? projectById(projectId).name : '',
  };
}

async function submitNoteForm(form) {
  clearFormErrors(form);
  const data = new FormData(form);
  const editingId = form.dataset.id || '';
  const title = String(data.get('title') || '').trim();
  const content = String(data.get('content') || '').replace(/\r\n?/g, '\n');
  const collection = String(data.get('collection') || '').trim().slice(0, 40);
  const tags = normalizeNoteTags(data.get('tags') || '');
  const pinned = data.get('pinned') === 'on';
  const projectRaw = String(data.get('projectId') || '');
  const projectId = projectRaw && projectById(projectRaw) ? projectRaw : '';
  const kb = form._kb || { existing: [], pending: [], removed: new Set() };
  const keptAttachments = (kb.existing || []).filter((item) => !kb.removed.has(item.id));
  const pendingAttachments = kb.pending || [];
  const attachments = [...keptAttachments, ...pendingAttachments.map((item) => item.meta)];
  let firstInvalid = null;
  const addError = (nameKey, message) => {
    const field = showFieldError(form, nameKey, message);
    if (field && !firstInvalid) firstInvalid = field;
  };
  if (!title) addError('title', '请填写笔记标题。');
  else if (title.length > NOTE_MAX_TITLE) {
    addError('title', `标题最多 ${NOTE_MAX_TITLE} 个字。`);
  }
  if (content.length > NOTE_MAX_CONTENT) {
    addError('content', `正文最多 ${NOTE_MAX_CONTENT} 个字，当前 ${content.length} 字。`);
  }
  if (attachments.length > NOTE_ATTACHMENT_MAX) {
    addError('attachments', `每篇笔记最多 ${NOTE_ATTACHMENT_MAX} 个附件。`);
  }
  if (firstInvalid) {
    focusInvalidField(firstInvalid);
    return;
  }
  const dropRemoved = () => {
    if (kb.removed.size) deleteAttachmentBlobs([...kb.removed]).catch(() => {});
  };
  for (const item of pendingAttachments) {
    try {
      await putAttachmentBlob({
        id: item.meta.id,
        name: item.meta.name,
        type: item.meta.type,
        size: item.meta.size,
        blob: item.file,
        createdAt: item.meta.createdAt,
      });
    } catch (error) {
      addError(
        'attachments',
        `附件写入本机失败：${error?.message || '存储不可用'}。请重试，或移除附件后再保存。`,
      );
      if (firstInvalid) focusInvalidField(firstInvalid);
      return;
    }
  }
  if (editingId) {
    const index = state.notes.findIndex((item) => item.id === editingId);
    if (index < 0) {
      dropRemoved();
      closeDialog(form.closest('dialog'));
      toast('笔记不存在，可能已经被删除。', 'danger');
      return;
    }
    const existing = state.notes[index];
    const changed =
      existing.title !== title ||
      existing.content !== content ||
      (existing.collection || '') !== collection ||
      (existing.projectId || '') !== projectId ||
      (existing.tags || []).join('\u0000') !== tags.join('\u0000') ||
      (existing.attachments || []).map((item) => item.id).join('\u0000') !==
        attachments.map((item) => item.id).join('\u0000') ||
      Boolean(existing.pinned) !== pinned;
    const record = normalizeNote({
      ...existing,
      title,
      content,
      collection,
      projectId,
      tags,
      attachments,
      pinned,
      updatedAt: changed ? Date.now() : existing.updatedAt,
    });
    if (!record) {
      addError('title', '请填写笔记标题。');
      if (firstInvalid) focusInvalidField(firstInvalid);
      return;
    }
    state.notes[index] = record;
    dropRemoved();
    closeDialog(form.closest('dialog'));
    commit(changed ? '笔记已更新' : '没有改动');
    return;
  }
  const now = Date.now();
  const record = normalizeNote({
    id: uid('n'),
    title,
    content,
    collection,
    projectId,
    tags,
    attachments,
    pinned,
    createdAt: now,
    updatedAt: now,
  });
  if (!record) {
    addError('title', '请填写笔记标题。');
    if (firstInvalid) focusInvalidField(firstInvalid);
    return;
  }
  state.notes.push(record);
  ui.kbQuery = '';
  if (ui.kbCollection !== 'all' && ui.kbCollection !== noteCollection(record)) {
    ui.kbCollection = 'all';
  }
  if (ui.kbTag && !record.tags.includes(ui.kbTag)) ui.kbTag = '';
  if (ui.kbProject !== 'all' && ui.kbProject !== 'none' && ui.kbProject !== projectId) {
    ui.kbProject = 'all';
  }
  closeDialog(form.closest('dialog'));
  commit('笔记已保存');
}

/* ---------- Attachments in the editor (notes & transactions) ---------- */
const ATTACHMENT_EDITOR_CONFIG = {
  note: {
    stateKey: '_kb',
    listId: 'noteAttachmentList',
    removeAction: 'remove-note-attachment',
    pendingHint: '保存笔记后写入',
    maxCount: NOTE_ATTACHMENT_MAX,
    maxBytes: NOTE_ATTACHMENT_MAX_BYTES,
    label: '篇笔记',
    existingActions: false,
  },
  transaction: {
    stateKey: '_tx',
    listId: 'txAttachmentList',
    removeAction: 'remove-transaction-attachment',
    pendingHint: '保存账目后写入',
    maxCount: TRANSACTION_ATTACHMENT_MAX,
    maxBytes: TRANSACTION_ATTACHMENT_MAX_BYTES,
    label: '笔账目',
    existingActions: true,
  },
};

function attachmentEditorConfig(form) {
  return form?.dataset?.form === 'transaction'
    ? ATTACHMENT_EDITOR_CONFIG.transaction
    : ATTACHMENT_EDITOR_CONFIG.note;
}

function attachmentEditorState(form) {
  const config = attachmentEditorConfig(form);
  return form?.[config.stateKey] || null;
}

function initNoteEditorExtras(dialog, note) {
  const form = dialog?.querySelector('form[data-form="note"]');
  if (!form) return;
  form._kb = {
    existing: (note?.attachments || []).map((item) => ({ ...item })),
    pending: [],
    removed: new Set(),
  };
  renderFormAttachments(form);
}

function initTransactionEditorExtras(dialog, transaction) {
  const form = dialog?.querySelector('form[data-form="transaction"]');
  if (!form) return;
  form._tx = {
    existing: (transaction?.attachments || []).map((item) => ({ ...item })),
    pending: [],
    removed: new Set(),
  };
  renderFormAttachments(form);
}

function attachmentEditorRow(meta, dialog, pending, config = ATTACHMENT_EDITOR_CONFIG.note) {
  const thumb =
    meta.kind === 'image'
      ? `<span class="kb-att-item-thumb" data-thumb-for="${esc(meta.id)}">${icon('image', 16)}<img alt="" hidden></span>`
      : `<span class="kb-att-item-icon">${icon('file-text', 18)}</span>`;
  const actions = [];
  if (!pending && config.existingActions) {
    if (meta.kind === 'image') {
      actions.push(`<button class="icon-btn small" type="button" data-action="preview-transaction-image" data-id="${esc(
        meta.id,
      )}" aria-label="查看图片：${esc(meta.name)}">${icon('eye', 15)}</button>`);
    }
    actions.push(`<button class="icon-btn small" type="button" data-action="download-transaction-attachment" data-id="${esc(
      meta.id,
    )}" data-name="${esc(meta.name)}" aria-label="下载附件：${esc(meta.name)}">${icon(
      'download',
      15,
    )}</button>`);
  }
  actions.push(`<button class="icon-btn small danger-ghost" type="button" data-action="${
    config.removeAction
  }" data-id="${esc(meta.id)}" aria-label="移除附件：${esc(meta.name)}">${icon('x', 15)}</button>`);
  return `<div class="kb-att-item${pending ? ' is-pending' : ''}" data-att-item="${esc(meta.id)}">
    ${thumb}
    <span class="kb-att-item-body"><span class="kb-att-item-name">${esc(
      meta.name,
    )}</span><span class="kb-att-item-meta">${fileSizeLabel(meta.size)}${
      pending ? ` · ${config.pendingHint}` : ''
    }</span></span>
    <span class="kb-att-item-actions">${actions.join('')}</span>
  </div>`;
}

function renderFormAttachments(form) {
  const config = attachmentEditorConfig(form);
  const listEl = form.querySelector(`#${config.listId}`);
  const state = attachmentEditorState(form);
  if (!listEl || !state) return;
  const dialog = form.closest('dialog');
  const existing = state.existing.filter((item) => !state.removed.has(item.id));
  if (!existing.length && !state.pending.length) {
    listEl.innerHTML = `<p class="kb-attach-empty">还没有附件。</p>`;
    return;
  }
  listEl.innerHTML = [
    ...existing.map((item) => attachmentEditorRow(item, dialog, false, config)),
    ...state.pending.map((item) => attachmentEditorRow(item.meta, dialog, true, config)),
  ].join('');
  requestAnimationFrame(() => hydrateEditorThumbs(form));
}

async function hydrateEditorThumbs(form) {
  const kb = attachmentEditorState(form);
  const dialog = form.closest('dialog');
  if (!kb || !dialog) return;
  for (const item of kb.pending) {
    if (item.meta.kind !== 'image') continue;
    const frame = form.querySelector(`[data-thumb-for="${item.meta.id}"]`);
    if (!frame || frame.dataset.loaded) continue;
    const url = blobUrlFor(dialog, `pending:${item.meta.id}`, item.file);
    const img = frame.querySelector('img');
    if (img) {
      img.src = url;
      img.hidden = false;
    }
    frame.querySelector('svg')?.remove();
    frame.dataset.loaded = '1';
  }
  for (const meta of kb.existing) {
    if (kb.removed.has(meta.id) || meta.kind !== 'image') continue;
    const frame = form.querySelector(`[data-thumb-for="${meta.id}"]`);
    if (!frame || frame.dataset.loaded === '1') continue;
    try {
      const record = await getAttachmentBlob(meta.id);
      if (!frame.isConnected) return;
      if (!record?.blob) {
        frame.classList.add('is-missing');
        frame.dataset.loaded = '1';
        continue;
      }
      const url = blobUrlFor(dialog, `thumb:${meta.id}`, record.blob);
      const img = frame.querySelector('img');
      if (img) {
        img.src = url;
        img.hidden = false;
      }
      frame.querySelector('svg')?.remove();
      frame.dataset.loaded = '1';
    } catch {
      frame.classList.add('is-missing');
      frame.dataset.loaded = '1';
    }
  }
}

function addAttachmentsToForm(form, files) {
  const config = attachmentEditorConfig(form);
  const kb = attachmentEditorState(form);
  if (!kb || !files.length) return;
  const kept = kb.existing.filter((item) => !kb.removed.has(item.id)).length;
  let firstError = '';
  for (const file of files) {
    const result = validateAttachmentFile(file, {
      existingCount: kept + kb.pending.length,
      maxCount: config.maxCount,
      maxBytes: config.maxBytes,
      label: config.label,
    });
    if (!result.ok) {
      if (!firstError) firstError = result.error;
      continue;
    }
    kb.pending.push({ meta: result.attachment, file });
  }
  if (firstError) {
    const field = showFieldError(form, 'attachments', firstError);
    if (field) focusInvalidField(field);
    toast(firstError, 'danger');
  } else {
    const field = form.querySelector('[data-field="attachments"]');
    if (field) {
      field.classList.remove('has-error');
      const err = field.querySelector('[data-error-for="attachments"]');
      if (err) {
        err.hidden = true;
        err.innerHTML = '';
      }
    }
  }
  renderFormAttachments(form);
}

function handlePaste(event) {
  const target = event.target;
  if (!(target instanceof HTMLElement) || target.id !== 'noteContent') return;
  const files = Array.from(event.clipboardData?.files || []).filter((file) => file && file.type);
  if (!files.length) return;
  const form = target.closest('form[data-form="note"]');
  if (!form?._kb) return;
  event.preventDefault();
  addAttachmentsToForm(form, files);
  const field = form.querySelector('[data-field="attachments"]');
  if (field && !field.classList.contains('has-error')) {
    toast(`已添加 ${files.length} 个附件，保存笔记后写入本机`);
  }
}

/* ---------- Note AI actions ---------- */
function abortNoteAi(form) {
  const controller = form?._aiAbort;
  if (controller) {
    try {
      controller.abort();
    } catch {
      // ignore
    }
  }
  form._aiAbort = null;
  form._aiAction = '';
  form._aiResult = '';
}

function renderNoteAiResult(form, { label = '', status = '', text = '', showApply = false, ifText = false } = {}) {
  const box = form.querySelector('#noteAiResult');
  if (!box) return;
  const action = form._aiAction || '';
  const applyLabel =
    {
      summary: '插入到正文',
      polish: '替换正文',
      title: '用作标题',
      tags: '应用标签',
      continue: '追加到正文',
    }[action] || '';
  box.hidden = false;
  box.innerHTML = `<div class="kb-ai-result-head">
      <strong>${esc(label || 'AI 结果')}</strong>
      <span class="kb-ai-status" id="noteAiStatus">${esc(status)}</span>
      <div class="kb-ai-result-actions">
        ${
          showApply && applyLabel
            ? `<button class="btn primary small" type="button" data-action="note-ai-apply">${esc(applyLabel)}</button>`
            : ''
        }
        ${
          showApply
            ? `<button class="btn ghost small" type="button" data-action="note-ai-copy">${icon('copy', 14)}<span>复制</span></button>`
            : ''
        }
        <button class="btn ghost small" type="button" data-action="note-ai-close">关闭</button>
      </div>
    </div>
    <div class="kb-ai-output${ifText ? ' is-plain' : ' md-body'}" id="noteAiOutput">${
      ifText ? esc(text) : renderNoteMarkdown(text)
    }</div>`;
}

async function runNoteAiAction(form, kind) {
  const action = AI_NOTE_ACTION_LIST.find((item) => item.key === kind);
  if (!action) return;
  clearFormErrors(form);
  const draft = noteDraftFromForm(form);
  if (!draft.title && !draft.content.trim()) {
    const field = showFieldError(form, 'title', '先写一点标题或正文，再让 AI 帮忙。');
    if (field) focusInvalidField(field);
    return;
  }
  if (!isAiConfigured(state.settings.ai)) {
    showFieldError(form, 'title', '还没有配置 AI 接口，请到「设置与数据 → AI 助手」填写。');
    toast('请先在「设置与数据」里配置 AI 接口和模型', 'danger');
    return;
  }
  const ifText = kind === 'title' || kind === 'tags';
  const inputText = {
    summary: draft.content,
    polish: draft.content,
    title: draft.title,
    tags: draft.content,
    continue: draft.content,
  }[kind] || draft.content;
  if (!inputText.trim()) {
    const field = showFieldError(form, 'content', '这篇笔记还没有正文，先写几句再试。');
    if (field) focusInvalidField(field);
    return;
  }
  abortNoteAi(form);
  form._aiAction = kind;
  const controller = new AbortController();
  form._aiAbort = controller;
  renderNoteAiResult(form, {
    label: `AI · ${action.label}`,
    status: '生成中…',
    text: '',
    ifText,
  });
  let text = '';
  let lastPaint = 0;
  let paintTimer = 0;
  const paint = () => {
    const output = form.querySelector('#noteAiOutput');
    if (!output) return;
    if (ifText) output.textContent = text;
    else output.innerHTML = renderNoteMarkdown(text);
  };
  const schedulePaint = () => {
    const nowMs = Date.now();
    if (nowMs - lastPaint > 70) {
      lastPaint = nowMs;
      paint();
    } else if (!paintTimer) {
      paintTimer = globalThis.setTimeout(() => {
        paintTimer = 0;
        lastPaint = Date.now();
        paint();
      }, 90);
    }
  };
  try {
    const reply = await streamChat({
      ...state.settings.ai,
      messages: noteAiMessages(kind, draft, draft.project),
      signal: controller.signal,
      onToken: (token) => {
        if (form._aiAbort !== controller) return;
        text += token;
        schedulePaint();
      },
    });
    if (paintTimer) {
      globalThis.clearTimeout(paintTimer);
      paintTimer = 0;
    }
    if (form._aiAbort !== controller) return;
    const normalized =
      kind === 'title'
        ? reply
            .split('\n')
            .map((line) => line.replace(/^#+\s*/, '').replace(/^["'“”\s]+|["'“”\s]+$/g, '').trim())
            .find(Boolean)
            ?.slice(0, NOTE_MAX_TITLE) || ''
        : kind === 'tags'
          ? parseTagsFromAi(reply).join(' ')
          : reply.trim();
    form._aiResult = normalized;
    form._aiAbort = null;
    if (!normalized) {
      form._aiResult = '';
      renderNoteAiResult(form, {
        label: `AI · ${action.label}`,
        status: '返回为空',
        text: 'AI 没有返回可用的内容，可以再试一次。',
        ifText: true,
      });
      return;
    }
    renderNoteAiResult(form, {
      label: `AI · ${action.label}`,
      status: '已完成，可应用到笔记',
      text: normalized,
      showApply: true,
      ifText,
    });
    toast(`AI 已完成${action.label}`);
  } catch (error) {
    if (paintTimer) {
      globalThis.clearTimeout(paintTimer);
      paintTimer = 0;
    }
    if (form._aiAbort !== controller) return;
    form._aiAbort = null;
    if (error?.name === 'AbortError') {
      form._aiResult = '';
      renderNoteAiResult(form, {
        label: `AI · ${action.label}`,
        status: '已取消',
        text: text || '生成已取消。',
        ifText,
      });
    } else {
      form._aiResult = '';
      const box = form.querySelector('#noteAiResult');
      if (box) {
        box.hidden = false;
        box.innerHTML = `<div class="kb-ai-result-head"><strong>AI · ${esc(
          action.label,
        )}</strong><span class="kb-ai-status is-error">生成失败</span><div class="kb-ai-result-actions"><button class="btn ghost small" type="button" data-action="note-ai-close">关闭</button></div></div><p class="kb-ai-error">${esc(
          error?.message || '请求失败',
        )}</p>`;
      }
      toast(error?.message || 'AI 请求失败', 'danger');
    }
  }
}

/* ---------- AI assistant view ---------- */
function resetAiRuntime() {
  if (aiAbort) {
    try {
      aiAbort.abort();
    } catch {
      // ignore
    }
  }
  aiAbort = null;
  aiStreaming = false;
  aiStreamingMessageId = '';
}

function aiMessageTime(timestamp) {
  const date = new Date(Number(timestamp));
  if (!Number.isFinite(date.getTime())) return '';
  return `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

function aiActionCardHtml(message) {
  const list = Array.isArray(message.actions) ? message.actions : [];
  const stateName = message.actionsState || '';
  const results = Array.isArray(message.actionResults) ? message.actionResults : [];
  if (!list.length && !message.actionsError) return '';
  const statusLabel =
    stateName === 'pending'
      ? '待确认'
      : stateName === 'applied'
        ? '已执行'
        : stateName === 'dismissed'
          ? '已忽略'
          : stateName === 'failed'
            ? '执行失败'
            : '';
  const rows = list
    .map((action, index) => {
      const result = results[index];
      const resultHtml = result
        ? `<span class="ai-action-result ${result.ok ? 'is-ok' : 'is-fail'}">${icon(
            result.ok ? 'check-circle' : 'alert-triangle',
            13,
          )}<span>${esc(result.text)}</span></span>`
        : '';
      return `<li class="ai-action-item">${icon('sparkles', 14)}<div class="ai-action-body"><span class="ai-action-text">${esc(
        actionSummary(action),
      )}</span>${resultHtml}</div></li>`;
    })
    .join('');
  const buttons =
    stateName === 'pending' && list.length
      ? `<div class="ai-action-buttons"><button class="btn primary small" type="button" data-action="ai-apply-actions" data-id="${esc(
          message.id,
        )}">${icon('check', 14)}<span>确认执行</span></button><button class="btn ghost small" type="button" data-action="ai-dismiss-actions" data-id="${esc(
          message.id,
        )}">${icon('x', 14)}<span>忽略</span></button></div>`
      : '';
  const error = message.actionsError
    ? `<p class="ai-action-error">${icon('alert-triangle', 13)}<span>${esc(message.actionsError)}</span></p>`
    : '';
  return `<div class="ai-action-card${stateName === 'pending' ? ' is-pending' : ''}">
      <div class="ai-action-head"><span class="ai-action-title">${icon(
        'sparkles',
        14,
      )}<span>可执行操作</span></span>${
        statusLabel ? `<span class="ai-action-tag">${statusLabel}</span>` : ''
      }</div>
      ${rows ? `<ul class="ai-action-list">${rows}</ul>` : ''}
      ${error}
      ${buttons}
    </div>`;
}

function aiMessagesHtml() {
  if (!aiChat.length) {
    const configured = isAiConfigured(state.settings.ai);
    return `<div class="ai-empty">
      <span class="empty-icon">${icon('sparkles', 22)}</span>
      <h4>开始一次对话</h4>
      <p>${
        configured
          ? '可以直接提问，或在左侧勾选几篇笔记作为参考；也可以让助手帮你新增日程和提醒、新建项目、添加或完成任务、记一笔账，确认后才写入。'
          : '先在「设置与数据」里配置 AI 接口（接口地址、模型和 API Key），再回来提问。'
      }</p>
      ${
        configured
          ? ''
          : `<div class="empty-actions"><button class="btn primary small" type="button" data-action="open-settings">${icon(
              'sliders',
              15,
            )}<span>去配置</span></button></div>`
      }
    </div>`;
  }
  return aiChat
    .map((message) => {
      const own = message.role === 'user';
      const streaming = message.status === 'streaming';
      const error = message.status === 'error';
      const displayContent = own
        ? message.content
        : streaming
          ? stripActionBlocks(message.content, { partial: true })
          : stripActionBlocks(message.content);
      const body = own
        ? `<div class="ai-msg-text">${esc(message.content)}</div>`
        : streaming
          ? `<div class="ai-msg-body md-body" data-ai-stream="${esc(message.id)}">${
              displayContent
                ? renderNoteMarkdown(displayContent)
                : `<span class="ai-typing" aria-label="正在生成">…</span>`
            }</div>`
          : error
            ? `<div class="ai-msg-error">${icon('alert-triangle', 15)}<span>${esc(
                message.error || '请求失败',
              )}</span></div>${
                message.content
                  ? `<div class="ai-msg-body md-body">${renderNoteMarkdown(displayContent)}</div>`
                  : ''
              }`
            : `<div class="ai-msg-body md-body">${renderNoteMarkdown(displayContent)}</div>`;
      const actionCard = own || streaming ? '' : aiActionCardHtml(message);
      const actions =
        !own && !streaming && !error && message.content
          ? `<div class="ai-msg-actions"><button class="btn ghost small" type="button" data-action="ai-save-note" data-id="${esc(
              message.id,
            )}">${icon('plus', 14)}<span>存为笔记</span></button><button class="btn ghost small" type="button" data-action="ai-copy" data-id="${esc(
              message.id,
            )}">${icon('copy', 14)}<span>复制</span></button></div>`
          : '';
      const isStreamingThis = streaming && message.id === aiStreamingMessageId;
      return `<article class="ai-msg ${own ? 'is-user' : 'is-assistant'}${error ? ' is-error' : ''}${
        isStreamingThis ? ' is-live' : ''
      }" data-msg="${esc(message.id)}">
      <div class="ai-msg-head"><span class="ai-msg-role">${
        own ? '你' : `${icon('sparkles', 13)}<span>AI 助手</span>`
      }</span><span class="ai-msg-time">${aiMessageTime(message.createdAt)}</span></div>
      ${body}
      ${actionCard}
      ${actions}
    </article>`;
    })
    .join('');
}

function aiNoteListHtml() {
  const query = ui.aiNoteQuery.trim().toLowerCase();
  const list = [...state.notes]
    .filter(
      (note) =>
        !query ||
        `${note.title}\n${note.content}\n${note.collection}\n${(note.tags || []).join(' ')}`
          .toLowerCase()
          .includes(query),
    )
    .sort((a, b) => b.updatedAt - a.updatedAt)
    .slice(0, 30);
  if (!list.length) {
    return `<p class="field-hint">${state.notes.length ? '没有匹配的笔记。' : '知识库还没有笔记。'}</p>`;
  }
  return list
    .map((note) => {
      const checked = ui.aiNoteIds.includes(note.id);
      return `<label class="ai-note-option"><input type="checkbox" data-ai-note value="${esc(
        note.id,
      )}" ${checked ? 'checked' : ''}><span class="ai-note-option-body"><span class="ai-note-option-title">${esc(
        note.title,
      )}</span><span class="ai-note-option-meta">${esc(noteCollection(note))} · ${noteWordCount(
        note,
      )} 字</span></span></label>`;
    })
    .join('');
}

function refreshAiNoteList() {
  const listEl = document.querySelector('#aiNoteList');
  if (listEl) listEl.innerHTML = aiNoteListHtml();
  const count = document.querySelector('#aiContextCount');
  if (count) count.textContent = `${ui.aiNoteIds.length} 篇`;
}

function updateAiComposer() {
  const send = document.querySelector('#aiSend');
  const stop = document.querySelector('#aiStop');
  if (send) {
    send.disabled = aiStreaming;
    send.hidden = aiStreaming;
  }
  if (stop) stop.hidden = !aiStreaming;
}

function refreshAiMessages() {
  const box = document.querySelector('#aiMessages');
  if (!box) return;
  box.innerHTML = aiMessagesHtml();
  updateAiComposer();
  box.scrollTop = box.scrollHeight;
}

function renderAssistant() {
  ui.aiNoteIds = ui.aiNoteIds.filter((id) => state.notes.some((note) => note.id === id));
  const configured = isAiConfigured(state.settings.ai);
  const prompts = AI_QUICK_PROMPTS.map(
    (prompt) =>
      `<button class="chip" type="button" data-action="ai-quick-prompt" data-prompt="${esc(
        prompt,
      )}">${esc(prompt)}</button>`,
  ).join('');
  return `<div class="view-stack assistant-view">
    <div class="view-head">
      <div>
        <h2>对话与整理</h2>
        <p class="view-sub">${
          configured ? `${esc(state.settings.ai.model)} · 已连接接口` : '尚未配置 AI 接口'
        }${ui.aiNoteIds.length ? ` · 引用 ${ui.aiNoteIds.length} 篇笔记` : ''}</p>
      </div>
      <div class="view-actions">
        <button class="btn ghost small" type="button" data-action="ai-new-chat">${icon(
          'rotate',
          15,
        )}<span>新对话</span></button>
      </div>
    </div>
    ${
      configured
        ? ''
        : `<div class="panel ai-notice">${icon('info', 17)}<div><strong>还没有配置 AI 接口</strong><p>到「设置与数据 → AI 助手」填写兼容 OpenAI 的接口地址、模型和 API Key 后即可对话。接口地址和 Key 只保存在本机。</p></div><button class="btn primary small" type="button" data-action="open-settings">去配置</button></div>`
    }
    <div class="assistant-layout">
      <aside class="panel assistant-context" aria-label="参考内容">
        <div class="panel-head"><div><h3>参考内容</h3></div><span class="panel-note" id="aiContextCount">${
          ui.aiNoteIds.length
        } 篇</span></div>
        <label class="checkbox-line ai-context-check"><input type="checkbox" id="aiIncludeWorkspace" ${
          ui.aiIncludeWorkspace ? 'checked' : ''
        }> 带上日程与项目概览</label>
        <div class="search-field ai-note-search">${icon(
          'search',
          15,
        )}<input id="aiNoteSearch" type="search" placeholder="筛选可引用的笔记" aria-label="筛选笔记" autocomplete="off" value="${esc(
          ui.aiNoteQuery,
        )}"></div>
        <div class="ai-note-list" id="aiNoteList">${aiNoteListHtml()}</div>
        <div class="ai-prompts"><h4>试试这样问</h4><div class="filter-chips">${prompts}</div></div>
      </aside>
      <section class="panel assistant-chat" aria-label="对话">
        <div class="ai-messages" id="aiMessages" aria-live="polite">${aiMessagesHtml()}</div>
        <form class="ai-composer" data-form="assistant" novalidate>
          <label class="sr-only" for="aiInput">输入消息</label>
          <textarea class="textarea ai-input" id="aiInput" name="message" rows="2" placeholder="问点什么，或让助手帮你加日程、建项目、记一笔账…（Enter 发送，Shift+Enter 换行）"></textarea>
          <p class="kb-voice-hint" data-voice-hint data-voice-target="aiInput" hidden></p>
          <div class="ai-composer-bar">
            <button class="btn ghost small kb-voice-btn" type="button" data-action="voice-toggle" data-target="aiInput" aria-pressed="false" aria-label="语音输入消息">${icon(
              'mic',
              15,
            )}<span>语音</span></button>
            <span class="ai-composer-note">内容会发送到「设置」里填写的接口</span>
            <button class="btn primary" type="submit" id="aiSend">${icon(
              'send',
              16,
            )}<span>发送</span></button>
            <button class="btn subtle" type="button" id="aiStop" data-action="ai-stop" hidden>${icon(
              'stop',
              16,
            )}<span>停止</span></button>
          </div>
        </form>
      </section>
    </div>
  </div>`;
}

function submitAssistantForm(form) {
  const input = form.querySelector('#aiInput');
  const text = String(input?.value || '').trim();
  if (!text) {
    input?.focus();
    return;
  }
  input.value = '';
  sendAiMessage(text);
}

async function sendAiMessage(text) {
  const content = String(text || '').trim();
  if (!content || aiStreaming) return;
  if (!isAiConfigured(state.settings.ai)) {
    toast('请先在「设置与数据」里配置 AI 接口和模型', 'danger');
    return;
  }
  const now = Date.now();
  const userMessage = { id: uid('c'), role: 'user', content, status: 'done', error: '', createdAt: now };
  const assistantMessage = {
    id: uid('c'),
    role: 'assistant',
    content: '',
    status: 'streaming',
    error: '',
    actions: [],
    actionsState: '',
    actionsError: '',
    actionResults: [],
    createdAt: now,
  };
  const history = [...aiChat, userMessage];
  aiChat.push(userMessage, assistantMessage);
  saveAiChat(aiChat);
  aiStreaming = true;
  aiStreamingMessageId = assistantMessage.id;
  const controller = new AbortController();
  aiAbort = controller;
  refreshAiMessages();
  const today = todayStr();
  const messages = buildAssistantMessages({
    state,
    history,
    noteIds: ui.aiNoteIds,
    includeWorkspace: ui.aiIncludeWorkspace,
    today,
  });
  let lastPaint = 0;
  let paintTimer = 0;
  const paint = () => {
    const node = document.querySelector(`[data-ai-stream="${assistantMessage.id}"]`);
    if (!node) return;
    const visible = stripActionBlocks(assistantMessage.content, { partial: true });
    if (visible) node.innerHTML = renderNoteMarkdown(visible);
    const box = document.querySelector('#aiMessages');
    if (box) box.scrollTop = box.scrollHeight;
  };
  const schedulePaint = () => {
    const nowMs = Date.now();
    if (nowMs - lastPaint > 70) {
      lastPaint = nowMs;
      paint();
    } else if (!paintTimer) {
      paintTimer = globalThis.setTimeout(() => {
        paintTimer = 0;
        lastPaint = Date.now();
        paint();
      }, 90);
    }
  };
  try {
    const reply = await streamChat({
      ...state.settings.ai,
      messages,
      signal: controller.signal,
      onToken: (token) => {
        if (aiAbort !== controller) return;
        assistantMessage.content += token;
        schedulePaint();
      },
    });
    if (paintTimer) {
      globalThis.clearTimeout(paintTimer);
      paintTimer = 0;
    }
    if (aiAbort !== controller) return;
    const parsed = parseAssistantActions(reply, { today });
    assistantMessage.content =
      parsed.content || (parsed.actions.length ? '（已生成以下操作，请在下方确认）' : '');
    assistantMessage.actions = parsed.actions;
    assistantMessage.actionsError = parsed.error;
    assistantMessage.actionsState = parsed.actions.length ? 'pending' : '';
    assistantMessage.status = 'done';
  } catch (error) {
    if (paintTimer) {
      globalThis.clearTimeout(paintTimer);
      paintTimer = 0;
    }
    if (aiAbort !== controller) return;
    if (error?.name === 'AbortError') {
      assistantMessage.status = 'done';
      const visible = stripActionBlocks(assistantMessage.content, { partial: true });
      assistantMessage.content = visible.trim() ? visible : '（已停止生成）';
    } else {
      assistantMessage.status = 'error';
      assistantMessage.error = error?.message || '请求失败';
    }
  }
  if (aiAbort === controller) {
    aiAbort = null;
    aiStreaming = false;
    aiStreamingMessageId = '';
  }
  saveAiChat(aiChat);
  refreshAiMessages();
}

/* ---------- Settings, import/export ---------- */
function setSettingsMessage(text, isError = false) {
  const message = document.querySelector('#settingsMessage');
  if (!message) return;
  message.hidden = false;
  message.classList.toggle('error', isError);
  message.textContent = text;
}

/* ---------- 账号与多端同步 ---------- */

function syncEnabled() {
  return Boolean(syncSession.token && syncSession.username);
}

function syncBase() {
  return resolveSyncBase(syncSession.serverUrl, globalThis.location);
}

function hasPersistedLocalState() {
  try {
    return Boolean(globalThis.localStorage?.getItem(STORE_KEY));
  } catch {
    return false;
  }
}

function syncTimeLabel(ts) {
  const date = new Date(Number(ts));
  if (!Number.isFinite(date.getTime())) return '';
  const now = new Date();
  const time = `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
  if (date.toDateString() === now.toDateString()) return `今天 ${time}`;
  return `${date.getMonth() + 1}月${date.getDate()}日 ${time}`;
}

function syncStatusText() {
  if (syncStatus.message) return syncStatus.message;
  if (!syncEnabled()) return '登录后可在多台设备间同步数据。';
  if (syncSession.lastSyncAt) return `上次同步：${syncTimeLabel(syncSession.lastSyncAt)}`;
  return '已登录，尚未同步。';
}

function syncFootNoteText() {
  if (!syncEnabled()) return '本地数据 · 未开启云同步';
  const stateText = syncBusy
    ? '正在同步…'
    : syncSession.lastSyncAt
      ? syncTimeLabel(syncSession.lastSyncAt)
      : '等待首次同步';
  return `已登录 ${syncSession.username} · ${stateText}`;
}

function syncAccountPanelHtml() {
  const disabled = syncBusy ? ' disabled' : '';
  if (syncEnabled()) {
    return `
      <div class="sync-account-card">
        <p class="settings-desc">当前账号：<strong>${esc(syncSession.username)}</strong> · 服务器：${esc(
          syncBase() || '未配置服务器地址',
        )}</p>
        <div class="data-actions">
          <button class="btn subtle" type="button" data-action="sync-now"${disabled}>${icon(
            'rotate',
            16,
          )} 立即同步</button>
          <button class="btn subtle" type="button" data-action="sync-logout"${disabled}>${icon(
            'arrow-right',
            16,
          )} 退出登录</button>
        </div>
        <p class="status-message" id="syncStatusLine" role="status" aria-live="polite">${esc(
          syncStatusText(),
        )}</p>
      </div>`;
  }
  return `
    <div class="field" data-field="syncServerUrl">
      <label for="syncServerUrl">同步服务器地址</label>
      <input class="input" id="syncServerUrl" type="url" inputmode="url" autocomplete="off" spellcheck="false" placeholder="留空使用当前网址，或填 http://192.168.1.10:8787" value="${esc(
        syncSession.serverUrl,
      )}">
      <p class="field-hint">运行 sync-server.mjs 后得到的地址；用同一个服务打开本页面时可留空。</p>
      <p class="field-error" data-error-for="syncServerUrl" hidden></p>
    </div>
    <div class="field-row">
      <div class="field" data-field="syncUsername">
        <label for="syncUsername">用户名</label>
        <input class="input" id="syncUsername" type="text" maxlength="24" autocomplete="username" spellcheck="false" placeholder="用户名">
        <p class="field-error" data-error-for="syncUsername" hidden></p>
      </div>
      <div class="field" data-field="syncPassword">
        <label for="syncPassword">密码</label>
        <input class="input" id="syncPassword" type="password" maxlength="128" autocomplete="current-password">
        <p class="field-error" data-error-for="syncPassword" hidden></p>
      </div>
    </div>
    <div class="data-actions">
      <button class="btn primary" type="button" data-action="sync-login"${disabled}>${icon(
        'cloud',
        16,
      )} 登录并同步</button>
      <button class="btn subtle" type="button" data-action="sync-register"${disabled}>${icon(
        'plus',
        16,
      )} 注册新账号</button>
    </div>
    <p class="status-message" id="syncStatusLine" role="status" aria-live="polite">${esc(
      syncStatusText(),
    )}</p>`;
}

function refreshSyncUi() {
  const panel = document.querySelector('#syncAccountPanel');
  if (panel) {
    const mode = syncEnabled() ? 'account' : 'login';
    if (panel.dataset.mode !== mode) {
      panel.dataset.mode = mode;
      panel.innerHTML = syncAccountPanelHtml();
    }
    const status = panel.querySelector('#syncStatusLine');
    if (status) status.textContent = syncStatusText();
    panel.querySelectorAll('button[data-action]').forEach((button) => {
      button.disabled = syncBusy;
    });
  }
  const foot = document.querySelector('#settingsFootNote');
  if (foot) foot.textContent = syncFootNoteText();
}

function setSyncStatus(state, message = '') {
  syncStatus = { state, message };
  refreshSyncUi();
}

function scheduleSyncPush(delay = 1200) {
  if (!syncEnabled()) return;
  if (syncTimer) globalThis.clearTimeout(syncTimer);
  syncTimer = globalThis.setTimeout(() => {
    syncTimer = null;
    syncNow('auto').catch(() => {});
  }, delay);
}

function syncFieldError(form, fieldKey, message) {
  const field = showFieldError(form, fieldKey, message);
  focusInvalidField(field);
}

async function syncAccountAction(kind) {
  if (syncBusy) return;
  const form = document.querySelector('#settingsForm');
  if (!form) return;
  clearFormErrors(form);
  const serverRaw = String(form.querySelector('#syncServerUrl')?.value || '').trim();
  const username = String(form.querySelector('#syncUsername')?.value || '').trim();
  const passwordInput = form.querySelector('#syncPassword');
  const password = String(passwordInput?.value || '');
  const serverUrl = normalizeServerUrl(serverRaw);
  if (serverUrl === null) {
    syncFieldError(form, 'syncServerUrl', '服务器地址需以 http:// 或 https:// 开头。');
    return;
  }
  const base = resolveSyncBase(serverUrl, globalThis.location);
  if (!base) {
    syncFieldError(form, 'syncServerUrl', '请填写同步服务器地址，例如 http://192.168.1.10:8787。');
    return;
  }
  const check = validateAccountInput(username, password);
  if (!check.ok) {
    syncFieldError(
      form,
      check.field === 'username' ? 'syncUsername' : 'syncPassword',
      check.message,
    );
    return;
  }
  syncBusy = true;
  setSyncStatus('syncing', kind === 'register' ? '正在注册账号…' : '正在登录…');
  try {
    const result =
      kind === 'register'
        ? await registerAccount(base, check.username, check.password)
        : await loginAccount(base, check.username, check.password);
    syncSession = normalizeSyncSession({
      serverUrl,
      token: result?.token,
      username: result?.user?.username || check.username,
      lastSyncAt: 0,
      version: 0,
    });
    if (!saveSyncSession(syncSession)) {
      syncBusy = false;
      setSyncStatus('error', '浏览器存储不可用，登录状态无法保存。');
      toast('浏览器存储不可用，无法保持登录', 'danger');
      return;
    }
    if (passwordInput) passwordInput.value = '';
    syncBusy = false;
    setSyncStatus('idle', '');
    refreshSyncUi();
    toast(kind === 'register' ? '账号已创建，正在同步…' : '登录成功，正在同步…');
    await syncNow('login');
  } catch (error) {
    syncBusy = false;
    const message = describeSyncError(error);
    setSyncStatus('error', message);
    toast(message, 'danger');
  } finally {
    syncBusy = false;
    refreshSyncUi();
  }
}

async function syncLogout() {
  if (syncBusy) return;
  const base = syncBase();
  const token = syncSession.token;
  syncBusy = true;
  refreshSyncUi();
  try {
    if (base && token) await logoutAccount(base, token);
  } catch {
    // 服务器不可达时仍在本机退出登录。
  }
  const serverUrl = syncSession.serverUrl;
  syncSession = normalizeSyncSession({ ...defaultSyncSession(), serverUrl });
  clearSyncSession();
  syncBusy = false;
  setSyncStatus('idle', '');
  toast('已退出同步账号');
}

async function pullSyncFiles(files, notes, transactions = []) {
  if (!files || typeof files !== 'object') return 0;
  const referenced = referencedAttachmentIds(notes, transactions);
  let pulled = 0;
  for (const id of referenced) {
    const file = files[id];
    if (!file || typeof file.data !== 'string' || !file.data.startsWith('data:')) continue;
    try {
      const existing = await getAttachmentBlob(id);
      if (existing?.blob) continue;
      const blob = dataUrlToBlob(file.data);
      await putAttachmentBlob({
        id,
        name: String(file.name || '未命名文件').slice(0, 120),
        type: file.type || blob.type || 'application/octet-stream',
        size: Number(file.size) || blob.size,
        createdAt: Date.now(),
        blob,
      });
      pulled += 1;
    } catch {
      // 单个附件失败不影响其余数据同步。
    }
  }
  return pulled;
}

async function syncNow(reason = 'manual') {
  if (syncBusy) return { ok: false, skipped: true };
  if (!syncEnabled()) return { ok: false, skipped: true };
  const base = syncBase();
  if (!base) {
    setSyncStatus('error', '请先填写同步服务器地址。');
    if (reason === 'manual') toast('请先填写同步服务器地址', 'danger');
    return { ok: false };
  }
  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    setSyncStatus('offline', '当前离线，联网后会自动同步。');
    return { ok: false, offline: true };
  }
  syncBusy = true;
  setSyncStatus('syncing', '正在同步…');
  try {
    const cloud = await fetchCloudState(base, syncSession.token);
    const cloudFiles = cloud?.files && typeof cloud.files === 'object' ? cloud.files : {};
    const cloudState =
      cloud?.state && typeof cloud.state === 'object' ? normalizeState(cloud.state) : null;
    const localHasData = hasPersistedLocalState();
    let mergedSynced = null;
    if (cloudState) {
      mergedSynced = localHasData
        ? mergeSyncStates(buildSyncedState(state), cloudState)
        : buildSyncedState(cloudState);
    } else if (localHasData) {
      mergedSynced = buildSyncedState(state);
    }
    const uploadFiles = {};
    if (mergedSynced) {
      for (const id of referencedAttachmentIds(mergedSynced.notes, mergedSynced.transactions)) {
        if (cloudFiles[id]) continue;
        try {
          const record = await getAttachmentBlob(id);
          if (!record?.blob) continue;
          uploadFiles[id] = {
            id,
            name: String(record.name || '未命名文件').slice(0, 120),
            type: record.type || record.blob.type || 'application/octet-stream',
            size: Number(record.size) || record.blob.size || 0,
            data: await blobToDataUrl(record.blob),
          };
        } catch {
          // 本地附件读不到时只同步笔记本身。
        }
      }
    }
    let saved = null;
    if (mergedSynced) {
      saved = await pushCloudState(base, syncSession.token, {
        state: mergedSynced,
        files: uploadFiles,
      });
    }
    let changed = false;
    const finalCloud =
      saved?.state && typeof saved.state === 'object' ? normalizeState(saved.state) : cloudState;
    if (finalCloud) {
      const next = applySyncedState(state, finalCloud);
      const before = stableStringify(buildSyncedState(state));
      const after = stableStringify(buildSyncedState(next));
      if (before !== after) {
        state = next;
        adoptState(state);
        resetAiRuntime();
        aiChat = loadAiChat();
        applyTheme();
        renderApp();
        checkReminders();
        changed = true;
      }
      const finalFiles = saved?.files && typeof saved.files === 'object' ? saved.files : cloudFiles;
      await pullSyncFiles(finalFiles, state.notes, state.transactions);
    }
    syncSession = normalizeSyncSession({
      ...syncSession,
      lastSyncAt: Date.now(),
      version: Number(saved?.version ?? cloud?.version) || 0,
    });
    saveSyncSession(syncSession);
    syncBusy = false;
    setSyncStatus('idle', '');
    if (reason === 'manual') toast(changed ? '已同步，并更新了本机数据' : '已同步');
    return { ok: true, changed };
  } catch (error) {
    syncBusy = false;
    if (error?.status === 401) {
      syncSession = normalizeSyncSession({ ...syncSession, token: '' });
      saveSyncSession(syncSession);
      setSyncStatus('unauthorized', '登录已失效，请重新登录。');
    } else {
      setSyncStatus('error', describeSyncError(error));
    }
    if (reason === 'manual' || reason === 'login') toast(syncStatus.message, 'danger');
    return { ok: false, error };
  } finally {
    syncBusy = false;
    refreshSyncUi();
  }
}

function openSettingsModal() {
  openDialog(
    `<div class="modal-card">
      <div class="modal-head">
        <div>
          <h2>设置与数据</h2>
          <p class="modal-sub">${syncEnabled() ? `数据保存在当前浏览器，并同步到账号 ${esc(syncSession.username)}` : '数据保存在当前浏览器'}；天气、AI 与云同步会按你的设置访问外部接口。</p>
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
            <h3 class="settings-heading">${icon(state.settings.theme === 'dark' ? 'moon' : 'sun', 17)} 外观</h3>
            <p class="settings-desc">浅色适合白天，深色在晚上更柔和。选择会立即应用并记住。</p>
            <div class="theme-options" role="group" aria-label="外观主题">
              <button class="theme-option${state.settings.theme === 'dark' ? '' : ' is-active'}" type="button" data-action="set-theme" data-theme-choice="light" aria-pressed="${state.settings.theme === 'dark' ? 'false' : 'true'}">
                <span class="theme-option-preview theme-preview-light" aria-hidden="true"><i></i><i></i><i></i></span>
                <span class="theme-option-copy"><strong>浅色 · 清岚</strong><small>米白纸面、墨绿主色，白天清爽柔和</small></span>
              </button>
              <button class="theme-option${state.settings.theme === 'dark' ? ' is-active' : ''}" type="button" data-action="set-theme" data-theme-choice="dark" aria-pressed="${state.settings.theme === 'dark' ? 'true' : 'false'}">
                <span class="theme-option-preview theme-preview-dark" aria-hidden="true"><i></i><i></i><i></i></span>
                <span class="theme-option-copy"><strong>深色 · 夜岚</strong><small>低亮墨绿底，夜间专注不刺眼</small></span>
              </button>
            </div>
          </section>
          <section class="settings-section">
            <h3 class="settings-heading">${icon('cloud-sun', 17)} 天气</h3>
            <p class="settings-desc">总览显示今天和未来几天的天气，数据来自 Open-Meteo。城市留空时默认显示北京；首次打开且未设置城市时会先尝试按当前位置显示当地天气。</p>
            <div class="field" data-field="weatherCity">
              <label for="weatherCity">城市</label>
              <input class="input" id="weatherCity" name="weatherCity" type="text" maxlength="40" autocomplete="off" placeholder="例如：杭州" value="${esc(
                weatherCityInputValue(),
              )}">
              <p class="field-hint">保存后会按城市名查询位置并刷新天气；也可以在总览的天气栏点「我的位置」使用当前定位。留空保存即恢复默认北京。</p>
              <p class="field-error" data-error-for="weatherCity" hidden></p>
            </div>
          </section>
          <section class="settings-section">
            <h3 class="settings-heading">${icon('sparkles', 17)} AI 助手</h3>
            <p class="settings-desc">填写兼容 OpenAI Chat Completions 的接口地址、模型和 API Key 后，可以在笔记里用 AI 生成摘要、润色、起标题、生成标签、续写，也可以在「AI 助手」里对话。接口地址、模型和 Key 只保存在本机；API Key 不会随备份导出，对话时笔记内容会发送到你填写的接口。</p>
            <div class="field-row">
              <div class="field" data-field="aiBaseUrl">
                <label for="aiBaseUrl">接口地址</label>
                <input class="input" id="aiBaseUrl" name="aiBaseUrl" type="url" inputmode="url" autocomplete="off" placeholder="${AI_DEFAULT_BASE_URL}" value="${esc(
                  state.settings.ai.baseUrl,
                )}">
                <p class="field-hint">例如 OpenAI 的 ${AI_DEFAULT_BASE_URL}，或 DeepSeek 的 https://api.deepseek.com/v1。</p>
                <p class="field-error" data-error-for="aiBaseUrl" hidden></p>
              </div>
              <div class="field" data-field="aiModel">
                <label for="aiModel">模型</label>
                <input class="input" id="aiModel" name="aiModel" type="text" maxlength="80" autocomplete="off" placeholder="${AI_DEFAULT_MODEL}" value="${esc(
                  state.settings.ai.model,
                )}">
                <p class="field-hint">常见如 ${AI_DEFAULT_MODEL}、deepseek-chat。</p>
                <p class="field-error" data-error-for="aiModel" hidden></p>
              </div>
            </div>
            <div class="field" data-field="aiApiKey">
              <label for="aiApiKey">API Key</label>
              <input class="input" id="aiApiKey" name="aiApiKey" type="password" autocomplete="off" spellcheck="false" placeholder="sk-..." value="${esc(
                state.settings.ai.apiKey,
              )}">
              <p class="field-hint">只保存在当前浏览器，不会随备份导出；不填 Key 也可以用于无需鉴权的本地接口。</p>
              <p class="field-error" data-error-for="aiApiKey" hidden></p>
            </div>
            <div class="data-actions">
              <button class="btn subtle" type="button" data-action="test-ai" id="aiTestButton">${icon(
                'sparkles',
                16,
              )} 测试连接</button>
              <span class="field-hint" id="aiTestResult" role="status" aria-live="polite"></span>
            </div>
          </section>
          <section class="settings-section">
            <h3 class="settings-heading">${icon('bell', 17)} 日程提醒</h3>
            <p class="settings-desc">到点后弹出应用内提醒，并可按设置发送系统通知、播放品牌提示音「落印」。提醒在应用运行时生效。</p>
            <div class="field" data-field="defaultReminder">
              <label for="defaultReminder">新日程默认提醒</label>
              <select class="select" id="defaultReminder" name="defaultReminder">${reminderOptionsHtml(
                state.settings.defaultReminder,
              )}</select>
              <p class="field-hint">新建日程时会自动带入，可在单个日程里单独修改。全天日程以当天 ${ALL_DAY_REMINDER_HOUR}:00 为基准。</p>
            </div>
            <div class="settings-checks">
              <label class="checkbox-line"><input type="checkbox" id="desktopNotify" name="desktopNotify" ${
                state.settings.desktopNotify !== false ? 'checked' : ''
              }> 发送系统通知</label>
              <label class="checkbox-line"><input type="checkbox" id="reminderSound" name="reminderSound" ${
                state.settings.reminderSound !== false ? 'checked' : ''
              }> 播放「落印」提示音</label>
            </div>
            <div class="data-actions">
              <button class="btn subtle" type="button" data-action="request-notify">${icon(
                'bell',
                16,
              )}<span id="notifyPermissionLabel">${notifyButtonLabel()}</span></button>
              <button class="btn subtle" type="button" data-action="test-reminder">${icon(
                'play',
                16,
              )} 测试提醒</button>
              <button class="btn subtle" type="button" data-action="test-chime">${icon(
                'play',
                16,
              )} 试听提示音</button>
            </div>
          </section>
          <section class="settings-section">
            <h3 class="settings-heading">${icon('cloud', 17)} 账号与多端同步</h3>
            <p class="settings-desc">登录同一个账号后，项目、日程、账目、笔记和附件会在不同设备间合并同步；先修改的生效，删除也会同步。API Key 与天气位置只留在本机，不参与同步。</p>
            <div id="syncAccountPanel" data-mode="${syncEnabled() ? 'account' : 'login'}">${syncAccountPanelHtml()}</div>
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
            <p class="settings-desc">清空会删除全部项目、日程、账目和笔记，操作无法撤销。建议先导出备份。</p>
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
        <div class="modal-foot-left"><span class="field-hint" id="settingsFootNote">${esc(syncFootNoteText())}</span></div>
        <div class="modal-foot-right">
          <button class="btn subtle" type="button" data-action="close-modal">关闭</button>
          <button class="btn primary" type="submit" form="settingsForm">保存设置</button>
        </div>
      </div>
    </div>`,
    'md',
  );
  refreshNotifyControl();
  refreshSyncUi();
}

async function submitSettingsForm(form) {
  clearFormErrors(form);
  const data = new FormData(form);
  const raw = String(data.get('monthlyBudget') || '').trim();
  const value = raw === '' ? 0 : Number(raw);
  if (!Number.isFinite(value) || value < 0 || value > 999_999_999.99) {
    const field = showFieldError(form, 'monthlyBudget', '预算需为 0 到 999,999,999.99 之间的数字。');
    focusInvalidField(field);
    return;
  }

  const aiRaw = {
    baseUrl: String(data.get('aiBaseUrl') || '').trim(),
    model: String(data.get('aiModel') || '').trim(),
    apiKey: String(data.get('aiApiKey') || '').trim(),
  };
  let firstAiInvalid = null;
  const addAiError = (nameKey, message) => {
    const field = showFieldError(form, nameKey, message);
    if (field && !firstAiInvalid) firstAiInvalid = field;
  };
  if (aiRaw.baseUrl && !/^https?:\/\//i.test(aiRaw.baseUrl)) {
    addAiError('aiBaseUrl', '接口地址需要以 http:// 或 https:// 开头。');
  } else if (aiRaw.baseUrl.length > 300) {
    addAiError('aiBaseUrl', '接口地址最多 300 个字符。');
  } else if (aiRaw.apiKey && !aiRaw.baseUrl) {
    addAiError('aiBaseUrl', '填写 API Key 时也需要填写接口地址。');
  }
  if (aiRaw.model.length > 80) {
    addAiError('aiModel', '模型名称最多 80 个字符。');
  } else if (aiRaw.baseUrl && !aiRaw.model) {
    addAiError('aiModel', '请填写模型名称。');
  } else if (!aiRaw.baseUrl && aiRaw.model) {
    addAiError('aiBaseUrl', '填写模型时也需要填写接口地址。');
  }
  if (firstAiInvalid) {
    focusInvalidField(firstAiInvalid);
    return;
  }

  const cityRaw = String(data.get('weatherCity') || '').trim();
  const savedPlace = normalizePlace(state.settings.weather);
  const savedCity = savedPlace && savedPlace.name !== '当前位置' ? savedPlace.name : '';
  let nextWeather = savedPlace;
  let weatherChanged = false;
  if (cityRaw !== savedCity) {
    if (!cityRaw) {
      nextWeather = null;
      weatherChanged = true;
    } else if (cityRaw.length > 40) {
      const field = showFieldError(form, 'weatherCity', '城市名称最多 40 个字。');
      focusInvalidField(field);
      return;
    } else {
      try {
        const place = await geocodePlace(cityRaw);
        if (!form.isConnected) return;
        if (!place) {
          const field = showFieldError(form, 'weatherCity', '没有找到这个城市，请换个名称试试（例如：北京）。');
          focusInvalidField(field);
          return;
        }
        nextWeather = place;
        weatherChanged = true;
      } catch {
        if (!form.isConnected) return;
        const field = showFieldError(form, 'weatherCity', '暂时无法查询城市位置，请检查网络后再试。');
        focusInvalidField(field);
        return;
      }
    }
  }

  state.settings.monthlyBudget = roundMoney(value);
  state.settings.defaultReminder = normalizeReminder(String(data.get('defaultReminder') ?? ''));
  state.settings.desktopNotify = data.get('desktopNotify') === 'on';
  state.settings.reminderSound = data.get('reminderSound') === 'on';
  state.settings.weather = nextWeather;
  state.settings.ai = normalizeAiSettings(aiRaw);
  reminderLog = reminderLog || loadReminderLog();
  const ok = saveState(state);
  if (ok) scheduleSyncPush(400);
  if (weatherChanged) applyWeatherPlace();
  renderApp();
  refreshNotifyControl();
  setSettingsMessage(
    ok ? '设置已保存，天气和 AI 助手会按新设置生效。' : '已更新，但浏览器存储不可用，刷新后可能丢失。',
    !ok,
  );
  toast(ok ? '设置已保存' : '浏览器存储不可用，刷新后修改会丢失。', ok ? '' : 'danger');
}

async function exportData() {
  setSettingsMessage('正在生成备份…');
  const files = [];
  const attachments = new Map();
  for (const note of state.notes) {
    for (const attachment of note.attachments || []) {
      if (attachment?.id) attachments.set(attachment.id, attachment);
    }
  }
  for (const transaction of state.transactions) {
    for (const attachment of transaction.attachments || []) {
      if (attachment?.id) attachments.set(attachment.id, attachment);
    }
  }
  for (const attachment of attachments.values()) {
    try {
      const record = await getAttachmentBlob(attachment.id);
      if (!record?.blob) continue;
      files.push({
        id: attachment.id,
        name: attachment.name,
        type: attachment.type,
        size: attachment.size,
        data: await blobToDataUrl(record.blob),
      });
    } catch {
      // Skip attachments whose stored blob is missing.
    }
  }
  const exportState = {
    ...state,
    settings: { ...state.settings, ai: { ...state.settings.ai, apiKey: '' } },
  };
  const payload = { ...exportState, exportedAt: new Date().toISOString(), files };
  const blob = new Blob([JSON.stringify(payload)], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = `shiji-backup-${todayStr()}.json`;
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  setSettingsMessage(
    files.length
      ? `备份文件已生成（含 ${files.length} 个附件），请在下载列表查看。`
      : '备份文件已生成，请在下载列表查看。',
  );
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
  ui.kbCollection = 'all';
  ui.kbTag = '';
  ui.kbQuery = '';
  ui.kbSort = 'updated';
  ui.kbProject = 'all';
  ui.aiNoteIds = [];
  ui.aiNoteQuery = '';
  ui.aiIncludeWorkspace = true;
}

async function handleImportFile(input) {
  const file = input.files?.[0];
  input.value = '';
  if (!file) return;
  if (file.size > 80 * 1024 * 1024) {
    setSettingsMessage('备份文件过大，请选择小于 80 MB 的 JSON 文件。', true);
    toast('备份文件过大', 'danger');
    return;
  }
  try {
    const raw = JSON.parse(await file.text());
    const imported = parseImportedState(raw);
    const files = (Array.isArray(raw?.files) ? raw.files : []).filter(
      (item) => item && typeof item.id === 'string' && typeof item.data === 'string',
    );
    if (!imported.settings.ai.apiKey && state.settings.ai.apiKey) {
      imported.settings.ai.apiKey = state.settings.ai.apiKey;
    }
    openConfirm({
      title: '导入备份？',
      message: `将用备份中的 <strong>${imported.projects.length} 个项目、${imported.events.length} 项日程、${
        imported.transactions.length
      } 笔账目、${imported.notes.length} 篇笔记${
        files.length ? `、${files.length} 个附件` : ''
      }</strong>替换当前数据。当前内容不会保留。`,
      confirmLabel: '导入并替换',
      danger: true,
      onConfirm: async () => {
        closeAllDialogs();
        try {
          await clearAttachmentBlobs();
          for (const item of files) {
            try {
              const blob = dataUrlToBlob(item.data);
              await putAttachmentBlob({
                id: item.id,
                name: String(item.name || '').slice(0, 120) || '未命名文件',
                type: blob.type || 'application/octet-stream',
                size: blob.size,
                blob,
              });
            } catch {
              // Skip broken attachment entries.
            }
          }
        } catch {
          // IndexedDB unavailable; notes still import without files.
        }
        state = imported;
        resetUiForData();
        resetAiRuntime();
        aiChat = loadAiChat();
        const ok = saveState(state);
        if (ok) scheduleSyncPush(400);
        applyTheme();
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
function paletteItem({
  action,
  kind = '',
  id = '',
  target = '',
  projectId = '',
  iconName,
  title,
  meta,
  side = '',
}) {
  return `<button class="palette-item" type="button" data-action="${action}" ${
    kind ? `data-kind="${kind}"` : ''
  } ${id ? `data-id="${esc(id)}"` : ''} ${projectId ? `data-project-id="${esc(projectId)}"` : ''} ${
    target ? `data-target="${target}"` : ''
  }>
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
          target: 'new-note',
          iconName: 'book-open',
          title: '新建笔记',
          meta: '写一篇知识库笔记',
        }),
        paletteItem({
          action: 'palette-action',
          target: 'open-assistant',
          iconName: 'sparkles',
          title: 'AI 助手',
          meta: '对话、整理笔记',
        }),
        paletteItem({
          action: 'palette-action',
          target: 'open-settings',
          iconName: 'sliders',
          title: '设置与数据',
          meta: '预算、外观、天气、AI、备份',
        }),
      ],
    });
    const upcomingEvents = state.events
      .filter((event) => !event.done && event.date >= today)
      .map((event) => ({
        kind: 'event',
        date: event.date,
        event,
      }));
    const upcomingTasks = state.projects.flatMap((project) =>
      (project.tasks || [])
        .filter((task) => !task.done && (task.endDate || task.startDate || '') >= today)
        .map((task) => ({
          kind: 'task',
          date: task.startDate || task.endDate,
          project,
          task,
        })),
    );
    const upcoming = [...upcomingEvents, ...upcomingTasks]
      .sort((a, b) => a.date.localeCompare(b.date))
      .slice(0, 5);
    if (upcoming.length) {
      groups.push({
        title: '近期日程',
        items: upcoming.map((entry) => {
          if (entry.kind === 'task') {
            const { task, project } = entry;
            return paletteItem({
              action: 'palette-open',
              kind: 'task',
              id: task.id,
              projectId: project.id,
              iconName: 'check-circle',
              title: task.title,
              meta: `待办 · ${project.name} · ${taskDateText(task)}`,
            });
          }
          const event = entry.event;
          return paletteItem({
            action: 'palette-open',
            kind: 'event',
            id: event.id,
            iconName: 'calendar',
            title: event.title,
            meta: `${fullDateLabel(event.date)} · ${eventTimeText(event)}`,
          });
        }),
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
    const recentNotes = [...state.notes]
      .sort((a, b) => b.updatedAt - a.updatedAt)
      .slice(0, 3);
    if (recentNotes.length) {
      groups.push({
        title: '最近笔记',
        items: recentNotes.map((note) =>
          paletteItem({
            action: 'palette-open',
            kind: 'note',
            id: note.id,
            iconName: 'book-open',
            title: note.title,
            meta: `${noteCollection(note)} · 更新于 ${noteTimeLabel(note.updatedAt)}`,
          }),
        ),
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
    const eventMatches = state.events
      .filter((event) => `${event.title} ${event.note}`.toLowerCase().includes(query))
      .map((event) => ({
        kind: 'event',
        date: event.date,
        event,
      }));
    const taskMatches = state.projects.flatMap((project) =>
      (project.tasks || [])
        .filter((task) => String(task.title || '').toLowerCase().includes(query))
        .map((task) => ({
          kind: 'task',
          date: task.startDate || task.endDate || '',
          project,
          task,
        })),
    );
    const scheduleMatches = [...eventMatches, ...taskMatches]
      .sort((a, b) => b.date.localeCompare(a.date))
      .slice(0, 5);
    if (scheduleMatches.length) {
      groups.push({
        title: '日程',
        items: scheduleMatches.map((entry) => {
          if (entry.kind === 'task') {
            const { task, project } = entry;
            return paletteItem({
              action: 'palette-open',
              kind: 'task',
              id: task.id,
              projectId: project.id,
              iconName: 'check-circle',
              title: task.title,
              meta: `待办 · ${project.name} · ${taskDateText(task)}`,
            });
          }
          const event = entry.event;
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
    const notes = filterNotes(state.notes, { query, sort: 'updated' }).slice(0, 5);
    if (notes.length) {
      groups.push({
        title: '笔记',
        items: notes.map((note) =>
          paletteItem({
            action: 'palette-open',
            kind: 'note',
            id: note.id,
            iconName: 'book-open',
            title: note.title,
            meta: `${noteCollection(note)} · ${noteWordCount(note)} 字`,
          }),
        ),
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
        <div><h2>搜索与跳转</h2></div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="modal-body palette-body">
        <div class="palette-input">
          ${icon('search', 18)}
          <input id="paletteSearch" type="search" placeholder="搜索日程、项目、账目、笔记，或输入操作…" aria-label="全局搜索" autocomplete="off" autofocus>
        </div>
        <div class="palette-results" id="paletteResults"></div>
        <p class="palette-tip">点击结果打开 · 按 Enter 打开第一项 · 按 Esc 关闭</p>
      </div>
    </div>`,
  );
  renderPaletteResults();
}

const QUICK_ADD_ITEMS = [
  { target: 'new-event', iconName: 'calendar-plus', title: '新建日程', meta: '安排一件事，可设提醒' },
  { target: 'new-transaction', iconName: 'wallet', title: '记一笔', meta: '记录支出或收入' },
  { target: 'new-project', iconName: 'folder', title: '新建项目', meta: '开始一个计划' },
  { target: 'new-note', iconName: 'book-open', title: '新建笔记', meta: '写一篇知识库笔记' },
];

function openQuickAdd() {
  if (document.querySelector('dialog.modal.quick-add-modal[open]')) return;
  openDialog(
    `<div class="modal-card quick-add-card">
      <div class="quick-add-head">
        <div>
          <h2>快捷新建</h2>
          <p class="quick-add-sub">想记什么，直接开始。</p>
        </div>
        <button class="icon-btn modal-close" type="button" data-action="close-modal" aria-label="关闭">${icon(
          'x',
          19,
        )}</button>
      </div>
      <div class="quick-add-grid" role="group" aria-label="新建类型">
        ${QUICK_ADD_ITEMS.map(
          (item) => `<button class="quick-add-item" type="button" data-action="quick-add-action" data-target="${
            item.target
          }">
            <span class="quick-add-item-icon" aria-hidden="true">${icon(item.iconName, 19)}</span>
            <span class="quick-add-item-body">
              <span class="quick-add-item-title">${esc(item.title)}</span>
              <span class="quick-add-item-meta">${esc(item.meta)}</span>
            </span>
          </button>`,
        ).join('')}
      </div>
    </div>`,
    'sm',
    'quick-add-modal',
  );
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
  'open-settings'() {
    openSettingsModal();
  },
  'toggle-theme'() {
    toggleTheme();
  },
  'set-theme'(el) {
    setTheme(el.dataset.themeChoice);
  },
  'sync-login'() {
    syncAccountAction('login');
  },
  'sync-register'() {
    syncAccountAction('register');
  },
  'sync-now'() {
    syncNow('manual');
  },
  'sync-logout'() {
    syncLogout();
  },
  'open-reminders'() {
    openReminderCenter();
  },
  'reminder-edit'(el) {
    const id = el.dataset.id;
    closeAllDialogs();
    openEventModal(id);
  },
  'reminder-settings'() {
    closeAllDialogs();
    openSettingsModal();
  },
  'reminder-dismiss'(el) {
    closeDialog(el.closest('dialog'));
    renderChrome();
    globalThis.setTimeout(() => checkReminders(), 40);
  },
  'reminder-snooze'(el) {
    const event = state.events.find((item) => item.id === el.dataset.id);
    if (event) {
      const key = reminderKey(event);
      if (key) {
        delete reminderLog.fired[key];
        reminderLog.snooze[key] = Date.now() + SNOOZE_MINUTES * 60_000;
        saveReminderLog(reminderLog);
      }
    }
    closeDialog(el.closest('dialog'));
    renderChrome();
    toast(`${SNOOZE_MINUTES} 分钟后再次提醒`);
    globalThis.setTimeout(() => checkReminders(), 40);
  },
  'reminder-complete'(el) {
    const event = state.events.find((item) => item.id === el.dataset.id);
    const dialog = el.closest('dialog');
    closeDialog(dialog);
    if (event) {
      event.done = true;
      event.completedAt = Date.now();
      commit('日程已完成');
    }
    renderChrome();
    globalThis.setTimeout(() => checkReminders(), 40);
  },
  'request-notify'() {
    requestNotifyPermission();
  },
  'test-reminder'() {
    sendTestReminder();
  },
  'test-chime'() {
    playReminderChime(true);
  },
  'open-palette'() {
    openPalette();
  },
  'open-quick-add'() {
    openQuickAdd();
  },
  'quick-add-action'(el) {
    const target = el?.dataset?.target;
    if (!QUICK_ADD_ITEMS.some((item) => item.target === target)) return;
    closeAllDialogs();
    const handler = actions[target];
    if (handler) handler({ dataset: {} }, null);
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
  'edit-task'(el) {
    const projectId = el.dataset.projectId || '';
    const project = projectById(projectId);
    if (!project) {
      toast('项目不存在，可能已经被删除。', 'danger');
      return;
    }
    openProjectModal(projectId, { taskId: el.dataset.taskId || '' });
  },
  'toggle-task'(el) {
    const project = projectById(el.dataset.projectId);
    const task = project?.tasks?.find((item) => item.id === el.dataset.taskId);
    if (!task) return;
    task.done = !task.done;
    task.completedAt = task.done ? Date.now() : null;
    if (task.done) burstSparkles(el);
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
  'project-locate'() {
    locateProjectDraft();
  },
  'project-navigate'(el) {
    if (!projectDraft) return;
    const provider = el?.dataset?.provider;
    if (!provider) {
      openProjectNavigationPicker();
      return;
    }
    const url = openNavigation(provider, projectDraft.location);
    if (!url) {
      toast('暂时无法打开导航，请稍后重试。', 'danger');
      return;
    }
    const picker = el.closest('dialog.modal');
    if (picker) closeDialog(picker);
  },
  'project-location-clear'() {
    if (!projectDraft || !projectDraft.location) return;
    projectDraft.location = null;
    refreshProjectLocationField();
    toast('已清除项目位置');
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
  'set-projects-mode'(el) {
    const mode = el.dataset.mode === 'gantt' ? 'gantt' : 'list';
    if (ui.projectsMode === mode) return;
    ui.projectsMode = mode;
    if (mode === 'gantt') ganttResetScroll = true;
    renderApp();
  },
  'set-gantt-zoom'(el) {
    const zoom = el.dataset.zoom === 'week' ? 'week' : 'day';
    if (ui.ganttZoom === zoom) return;
    ui.ganttZoom = zoom;
    ganttResetScroll = true;
    renderApp();
  },
  'auto-schedule-tasks'() {
    const projects = filteredProjects();
    let scheduled = 0;
    for (const project of projects) {
      const result = autoScheduleTasks(project);
      if (!result.scheduled) continue;
      state.projects = state.projects.map((item) =>
        item.id === project.id ? result.project : item,
      );
      scheduled += result.scheduled;
    }
    if (!scheduled) {
      toast('这些项目的任务都已经排好日期了');
      return;
    }
    commit(`${scheduled} 项任务已自动排期`);
  },
  'export-project-gantt'(el) {
    exportProjectGantt(el.dataset.id);
  },
  'fill-draft-task-dates'() {
    if (!projectDraft) return;
    const range = draftProjectRange();
    const result = autoScheduleTasks({
      startDate: range.startDate,
      endDate: range.endDate,
      tasks: projectDraft.tasks,
    });
    if (!result.scheduled) {
      toast('任务都已经有排期了');
      return;
    }
    projectDraft.tasks = result.project.tasks;
    renderProjectTaskRows();
    toast(`${result.scheduled} 项任务已排期`);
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
  'open-reimbursement'() {
    openReimbursementModal();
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
        deleteAttachmentBlobs((transaction.attachments || []).map((item) => item.id)).catch(() => {});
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
  'weather-refresh'() {
    refreshWeather();
  },
  'weather-locate'() {
    locateWeather();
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
  'new-note'() {
    openNoteEditor(null);
  },
  'open-note'(el) {
    openNoteModal(el.dataset.id);
  },
  'edit-note'(el) {
    const id = el.dataset.id;
    closeAllDialogs();
    openNoteEditor(id);
  },
  'delete-note'(el) {
    const note = state.notes.find((item) => item.id === el.dataset.id);
    if (!note) return;
    openConfirm({
      title: '删除笔记？',
      message: `「<strong>${esc(note.title)}</strong>」将被永久删除，操作无法撤销。`,
      confirmLabel: '删除笔记',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        state.notes = state.notes.filter((item) => item.id !== note.id);
        ui.aiNoteIds = ui.aiNoteIds.filter((id) => id !== note.id);
        deleteAttachmentBlobs((note.attachments || []).map((item) => item.id)).catch(() => {});
        commit('笔记已删除');
      },
    });
  },
  'toggle-note-pin'(el) {
    const note = state.notes.find((item) => item.id === el.dataset.id);
    if (!note) return;
    note.pinned = !note.pinned;
    commit(note.pinned ? `已置顶「${note.title}」` : `已取消置顶「${note.title}」`);
  },
  'select-kb-collection'(el) {
    const next = el.dataset.collection || 'all';
    ui.kbCollection = next === 'all' ? 'all' : next;
    ui.kbTag = '';
    renderApp();
  },
  'select-kb-tag'(el) {
    const tag = el.dataset.tag || '';
    if (tag && el.closest?.('.kb-card')) ui.kbCollection = 'all';
    ui.kbTag = ui.kbTag === tag ? '' : tag;
    renderApp();
  },
  'clear-kb-search'() {
    ui.kbQuery = '';
    const input = document.querySelector('#kbSearch');
    if (input) input.value = '';
    refreshKbList();
    input?.focus();
  },
  'clear-kb-filters'() {
    ui.kbCollection = 'all';
    ui.kbTag = '';
    ui.kbQuery = '';
    ui.kbProject = 'all';
    renderApp();
  },
  'toggle-note-preview'(el) {
    const form = el.closest('form[data-form="note"]');
    if (!form) return;
    const mode = el.dataset.mode === 'preview' ? 'preview' : 'edit';
    const textarea = form.querySelector('#noteContent');
    const preview = form.querySelector('#notePreview');
    if (!textarea || !preview) return;
    form.querySelectorAll('[data-action="toggle-note-preview"]').forEach((button) => {
      const on = button.dataset.mode === mode;
      button.classList.toggle('active', on);
      button.setAttribute('aria-pressed', String(on));
    });
    if (mode === 'preview') {
      preview.innerHTML = renderNoteMarkdown(textarea.value);
      preview.hidden = false;
      textarea.hidden = true;
    } else {
      preview.hidden = true;
      textarea.hidden = false;
      textarea.focus();
    }
  },
  'palette-open'(el) {
    const dialog = el.closest('dialog');
    closeDialog(dialog);
    const { kind, id } = el.dataset;
    if (kind === 'event') openEventModal(id);
    else if (kind === 'project') openProjectModal(id);
    else if (kind === 'task') openProjectModal(el.dataset.projectId, { taskId: id });
    else if (kind === 'transaction') openTransactionModal(id);
    else if (kind === 'note') openNoteModal(id);
  },
  'palette-action'(el) {
    const dialog = el.closest('dialog');
    closeDialog(dialog);
    const target = el.dataset.target;
    const handler = actions[target];
    if (handler) handler({ dataset: {} }, null);
  },
  'voice-toggle'(el) {
    toggleVoice(el);
  },
  'pick-note-attachments'(el) {
    el.closest('form[data-form="note"]')?.querySelector('#noteAttachmentInput')?.click();
  },
  'pick-transaction-attachments'(el) {
    el.closest('form[data-form="transaction"]')?.querySelector('#txAttachmentInput')?.click();
  },
  'remove-note-attachment'(el) {
    const form = el.closest('form[data-form="note"]');
    const kb = form?._kb;
    if (!form || !kb) return;
    const id = el.dataset.id || '';
    const pendingIndex = kb.pending.findIndex((item) => item.meta.id === id);
    if (pendingIndex >= 0) kb.pending.splice(pendingIndex, 1);
    else if (kb.existing.some((item) => item.id === id)) kb.removed.add(id);
    renderFormAttachments(form);
  },
  'remove-transaction-attachment'(el) {
    const form = el.closest('form[data-form="transaction"]');
    const tx = form?._tx;
    if (!form || !tx) return;
    const id = el.dataset.id || '';
    const pendingIndex = tx.pending.findIndex((item) => item.meta.id === id);
    if (pendingIndex >= 0) tx.pending.splice(pendingIndex, 1);
    else if (tx.existing.some((item) => item.id === id)) tx.removed.add(id);
    renderFormAttachments(form);
  },
  async 'preview-note-image'(el) {
    const id = el.dataset.id || '';
    const note = state.notes.find((item) => item.id === el.dataset.note);
    const meta = note?.attachments?.find((item) => item.id === id);
    await openAttachmentImage(id, meta);
  },
  async 'preview-transaction-image'(el) {
    const id = el.dataset.id || '';
    let meta = null;
    for (const transaction of state.transactions) {
      const found = (transaction.attachments || []).find((item) => item.id === id);
      if (found) {
        meta = found;
        break;
      }
    }
    await openAttachmentImage(id, meta);
  },
  async 'download-note-attachment'(el) {
    await downloadAttachmentBlob(el.dataset.id || '', el.dataset.name || '');
  },
  async 'download-transaction-attachment'(el) {
    await downloadAttachmentBlob(el.dataset.id || '', el.dataset.name || '');
  },
  'note-ai-action'(el) {
    const form = el.closest('form[data-form="note"]');
    if (!form) return;
    runNoteAiAction(form, el.dataset.kind || '');
  },
  'note-ai-apply'(el) {
    const form = el.closest('form[data-form="note"]');
    if (!form?._aiResult) return;
    const text = form._aiResult;
    const kind = form._aiAction;
    const setValue = (selector, value) => {
      const field = form.querySelector(selector);
      if (!field) return;
      field.value = value;
      field.dispatchEvent(new Event('input', { bubbles: true }));
    };
    if (kind === 'title') {
      setValue('#noteTitle', text);
      toast('已应用为标题，保存笔记后生效');
    } else if (kind === 'tags') {
      const field = form.querySelector('#noteTags');
      const merged = normalizeNoteTags([...(field?.value || ''), ...text]);
      setValue('#noteTags', merged.join(' '));
      toast('标签已应用，保存笔记后生效');
    } else if (kind === 'summary') {
      const field = form.querySelector('#noteContent');
      const base = String(field?.value || '').trimEnd();
      const next = `${base}${base ? '\n\n' : ''}> 摘要：${text.replace(/\r?\n+/g, ' ')}`;
      if (next.length > NOTE_MAX_CONTENT) {
        toast('应用后超过正文上限，请手动精简', 'danger');
        return;
      }
      setValue('#noteContent', next);
      toast('摘要已插入正文末尾，保存笔记后生效');
    } else if (kind === 'polish') {
      const field = form.querySelector('#noteContent');
      if (text.length > NOTE_MAX_CONTENT) {
        toast('润色结果超过正文上限，请改用复制', 'danger');
        return;
      }
      setValue('#noteContent', text);
      toast('正文已替换为润色结果，保存笔记后生效');
    } else if (kind === 'continue') {
      const field = form.querySelector('#noteContent');
      const base = String(field?.value || '').trimEnd();
      const next = `${base}${base ? '\n\n' : ''}${text}`;
      if (next.length > NOTE_MAX_CONTENT) {
        toast('续写后超过正文上限，请手动精简', 'danger');
        return;
      }
      setValue('#noteContent', next);
      toast('续写已追加到正文，保存笔记后生效');
    }
  },
  'note-ai-copy'(el) {
    const form = el.closest('form[data-form="note"]');
    copyText(form?._aiResult || '', 'AI 结果已复制');
  },
  'note-ai-close'(el) {
    const form = el.closest('form[data-form="note"]');
    if (form) abortNoteAi(form);
    const box = el.closest('#noteAiResult');
    if (box) {
      box.hidden = true;
      box.innerHTML = '';
    }
  },
  async 'test-ai'(el) {
    const form = el.closest('form[data-form="settings"]') || document.querySelector('#settingsForm');
    const result = document.querySelector('#aiTestResult');
    if (!form) return;
    clearFormErrors(form);
    const data = new FormData(form);
    const ai = {
      baseUrl: String(data.get('aiBaseUrl') || '').trim(),
      model: String(data.get('aiModel') || '').trim(),
      apiKey: String(data.get('aiApiKey') || '').trim(),
    };
    let invalid = null;
    if (!ai.baseUrl) invalid = showFieldError(form, 'aiBaseUrl', '请先填写接口地址。');
    else if (!/^https?:\/\//i.test(ai.baseUrl))
      invalid = showFieldError(form, 'aiBaseUrl', '接口地址需要以 http:// 或 https:// 开头。');
    else if (!ai.model) invalid = showFieldError(form, 'aiModel', '请填写模型名称。');
    if (invalid) {
      focusInvalidField(invalid);
      return;
    }
    const original = el.innerHTML;
    el.disabled = true;
    el.innerHTML = `${icon('sparkles', 16)}<span>正在测试…</span>`;
    if (result) {
      result.classList.remove('is-error');
      result.textContent = '';
    }
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 25000);
    try {
      const reply = await streamChat({
        ...ai,
        messages: [{ role: 'user', content: '请只回复：连接成功' }],
        maxTokens: 16,
        signal: controller.signal,
      });
      if (!document.contains(el)) return;
      if (result) result.textContent = `连接成功：${reply.replace(/\s+/g, ' ').slice(0, 40) || '（空回复）'}`;
      toast('AI 接口连接成功');
    } catch (error) {
      if (!document.contains(el)) return;
      const message =
        error?.name === 'AbortError'
          ? '测试超时（25 秒），请检查接口地址或网络。'
          : error?.message || '连接失败';
      if (result) {
        result.textContent = `测试失败：${message}`;
        result.classList.add('is-error');
      }
      toast(message, 'danger');
    } finally {
      clearTimeout(timer);
      if (document.contains(el)) {
        el.disabled = false;
        el.innerHTML = original;
      }
    }
  },
  'open-assistant'() {
    closeAllDialogs();
    if (ui.view === 'assistant') {
      renderApp();
      return;
    }
    globalThis.location.hash = '#assistant';
  },
  'ai-new-chat'() {
    const reset = () => {
      resetAiRuntime();
      aiChat = [];
      saveAiChat(aiChat);
      if (ui.view === 'assistant') renderApp();
      toast('已开始新对话');
    };
    if (!aiChat.length) {
      reset();
      return;
    }
    openConfirm({
      title: '开始新对话？',
      message: '当前对话记录会被清空，引用笔记的选择会保留。',
      confirmLabel: '新对话',
      danger: false,
      onConfirm: () => {
        closeAllDialogs();
        reset();
      },
    });
  },
  'ai-stop'() {
    if (aiAbort) {
      try {
        aiAbort.abort();
      } catch {
        // ignore
      }
    }
  },
  'ai-quick-prompt'(el) {
    const input = document.querySelector('#aiInput');
    if (!input) return;
    input.value = el.dataset.prompt || '';
    input.focus();
    try {
      input.setSelectionRange(input.value.length, input.value.length);
    } catch {
      // ignore
    }
  },
  'ai-save-note'(el) {
    const message = aiChat.find((item) => item.id === el.dataset.id);
    if (!message?.content?.trim()) return;
    const firstLine = message.content
      .trim()
      .split('\n')[0]
      .replace(/^#+\s*/, '')
      .slice(0, 40);
    const now = Date.now();
    const record = normalizeNote({
      id: uid('n'),
      title: firstLine || 'AI 回答',
      content: message.content,
      collection: 'AI 助手',
      projectId: '',
      tags: [],
      attachments: [],
      pinned: false,
      createdAt: now,
      updatedAt: now,
    });
    if (!record) return;
    state.notes.push(record);
    commit('已存为笔记');
  },
  'ai-copy'(el) {
    const message = aiChat.find((item) => item.id === el.dataset.id);
    copyText(message?.content || '', '已复制回答');
  },
  'ai-apply-actions'(el) {
    const message = aiChat.find((item) => item.id === el.dataset.id);
    if (!message || message.actionsState !== 'pending' || !Array.isArray(message.actions)) return;
    if (!message.actions.length) return;
    if (aiStreaming) {
      toast('正在生成回复，请稍后再执行操作', 'danger');
      return;
    }
    const outcome = executeAssistantActions(state, message.actions, { today: todayStr() });
    message.actionResults = outcome.results;
    if (!outcome.submitted || !outcome.state) {
      message.actionsState = 'failed';
      saveAiChat(aiChat);
      refreshAiMessages();
      const failed = outcome.results.find((item) => !item.ok);
      toast(failed?.text || '操作没有执行成功，数据未变更', 'danger');
      return;
    }
    message.actionsState = 'applied';
    state = outcome.state;
    saveAiChat(aiChat);
    commit(`已执行 ${message.actions.length} 项操作`);
  },
  'ai-dismiss-actions'(el) {
    const message = aiChat.find((item) => item.id === el.dataset.id);
    if (!message || message.actionsState !== 'pending') return;
    message.actionsState = 'dismissed';
    saveAiChat(aiChat);
    refreshAiMessages();
    toast('已忽略这些操作');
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
      message: `将用示例中的 <strong>${sample.projects.length} 个项目、${sample.events.length} 项日程、${sample.transactions.length} 笔账目、${sample.notes.length} 篇笔记</strong>替换当前数据。当前内容不会保留。`,
      confirmLabel: '载入示例',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        clearAttachmentBlobs().catch(() => {});
        sample.settings.theme = theme;
        state = sample;
        resetUiForData();
        const ok = saveState(state);
        if (ok) scheduleSyncPush(400);
        applyTheme();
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
        '全部项目、日程、账目和笔记，以及月度预算设置将被清除。操作无法撤销，建议先导出备份。',
      confirmLabel: '清空全部',
      danger: true,
      onConfirm: () => {
        closeAllDialogs();
        clearAttachmentBlobs().catch(() => {});
        resetAiRuntime();
        aiChat = [];
        saveAiChat(aiChat);
        state = emptyState({ monthlyBudget: 0, theme });
        resetUiForData();
        const ok = saveState(state);
        if (ok) scheduleSyncPush(400);
        applyTheme();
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
  if (ok) scheduleSyncPush();
  applyTheme();
  renderApp();
  checkReminders();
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
  lastActionEl = target instanceof HTMLElement ? target : null;
  try {
    actions[action](target, event);
  } finally {
    lastActionEl = null;
  }
}

function handleSubmit(event) {
  const form = event.target.closest?.('form[data-form]');
  if (!form) return;
  event.preventDefault();
  const kind = form.dataset.form;
  if (kind === 'event') submitEventForm(form);
  else if (kind === 'note') submitNoteForm(form);
  else if (kind === 'project') submitProjectForm(form);
  else if (kind === 'transaction') submitTransactionForm(form);
  else if (kind === 'reimbursement') submitReimbursementForm(form);
  else if (kind === 'settings') submitSettingsForm(form);
  else if (kind === 'assistant') submitAssistantForm(form);
}

function handleInput(event) {
  const target = event.target;
  if (!(target instanceof HTMLElement)) return;
  const reimbForm = target.closest?.('form[data-form="reimbursement"]');
  if (reimbForm) {
    updateReimbursementPreview(reimbForm);
    return;
  }
  if (target.id === 'txSearch') {
    ui.ledgerQuery = target.value;
    refreshLedgerList();
    return;
  }
  if (target.id === 'kbSearch') {
    ui.kbQuery = target.value;
    refreshKbList();
    return;
  }
  if (target.id === 'aiNoteSearch') {
    ui.aiNoteQuery = target.value;
    refreshAiNoteList();
    return;
  }
  if (target.id === 'noteContent') {
    const preview = target.closest('form[data-form="note"]')?.querySelector('#notePreview');
    if (preview) preview.innerHTML = renderNoteMarkdown(target.value);
  }
  if (target.id === 'paletteSearch') {
    ui.paletteQuery = target.value;
    renderPaletteResults();
    return;
  }
  if (target.id === 'projectLocationName' && projectDraft?.location) {
    const value = target.value.slice(0, PROJECT_LOCATION_MAX_ADDRESS);
    projectDraft.location = { ...projectDraft.location, address: value };
    const title = document.querySelector('#projectLocationAddress');
    if (title) title.textContent = value.trim() || '已记录位置';
  }
  if (target.matches('.task-title-input') && projectDraft) {
    const row = target.closest('[data-task-id]');
    const task = projectDraft.tasks.find((item) => item.id === row?.dataset.taskId);
    if (task) task.title = target.value;
  }
  if (updateDraftTaskDateInput(target)) return;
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
  if (form?.dataset.form === 'reimbursement') {
    updateReimbursementPreview(form);
    return;
  }
  if (target.id === 'kbSort') {
    ui.kbSort = target.value;
    refreshKbList();
    return;
  }
  if (target.id === 'kbProject') {
    ui.kbProject = target.value;
    refreshKbList();
    return;
  }
  if (target.matches('[data-ai-note]')) {
    const id = target.value;
    if (target.checked) {
      if (!ui.aiNoteIds.includes(id)) ui.aiNoteIds.push(id);
    } else {
      ui.aiNoteIds = ui.aiNoteIds.filter((item) => item !== id);
    }
    const count = document.querySelector('#aiContextCount');
    if (count) count.textContent = `${ui.aiNoteIds.length} 篇`;
    return;
  }
  if (target.id === 'aiIncludeWorkspace') {
    ui.aiIncludeWorkspace = target.checked;
    return;
  }
  if (target.id === 'noteAttachmentInput') {
    const form = target.closest('form[data-form="note"]');
    if (form) addAttachmentsToForm(form, Array.from(target.files || []));
    target.value = '';
    return;
  }
  if (target.id === 'txAttachmentInput') {
    const form = target.closest('form[data-form="transaction"]');
    if (form) addAttachmentsToForm(form, Array.from(target.files || []));
    target.value = '';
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
  if (updateDraftTaskDateInput(target)) return;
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
  if (event.key === 'Escape') {
    // A search input consumes Escape to clear its own text first, so close the
    // top-most dialog explicitly and make Esc behave the same everywhere.
    if (document.querySelector('dialog.modal[open]')) {
      event.preventDefault();
      closeAllDialogs();
      return;
    }
  }
  if (event.key === 'Enter' && target instanceof HTMLElement) {
    if (
      target.id === 'syncPassword' ||
      target.id === 'syncUsername' ||
      target.id === 'syncServerUrl'
    ) {
      event.preventDefault();
      document.querySelector('#syncAccountPanel [data-action="sync-login"]')?.click();
      return;
    }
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
    if (target.matches('.task-date-input')) {
      event.preventDefault();
      target.blur();
      return;
    }
    if (target.id === 'aiInput') {
      if (!event.shiftKey && !event.isComposing) {
        event.preventDefault();
        target.closest('form')?.requestSubmit?.();
      }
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
  applyTheme();
  initWeather();
  if (syncEnabled()) scheduleSyncPush(600);
  renderApp();
  checkReminders();
  reminderTimer = globalThis.setInterval(checkReminders, 20_000);
  document.addEventListener('pointerdown', unlockReminderAudio, { once: true });
  document.addEventListener('keydown', unlockReminderAudio, { once: true });
  initDesktopShell();
  document.addEventListener('click', handleClick);
  document.addEventListener('submit', handleSubmit);
  document.addEventListener('input', handleInput);
  document.addEventListener('change', handleChange);
  document.addEventListener('keydown', handleKeydown);
  document.addEventListener('paste', handlePaste);
  globalThis.addEventListener('resize', () => syncNavDroplet(false));
  globalThis.addEventListener('hashchange', () => {
    ui.view = routeFromHash();
    stopVoice();
    closeAllDialogs();
    renderApp();
    document.querySelector('#viewRoot')?.focus({ preventScroll: true });
    globalThis.scrollTo({ top: 0, behavior: 'auto' });
  });
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState !== 'visible') return;
    if (syncEnabled()) syncNow('visible').catch(() => {});
    checkReminders();
    if (weatherStale()) refreshWeather();
    if (!document.querySelector('dialog.modal[open]')) renderApp();
  });
  globalThis.addEventListener('online', () => {
    if (syncEnabled()) syncNow('online').catch(() => {});
  });
  if ('serviceWorker' in navigator && globalThis.location?.protocol.startsWith('http')) {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  }
}

init();
