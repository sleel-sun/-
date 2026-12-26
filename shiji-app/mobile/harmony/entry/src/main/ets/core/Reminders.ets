/**
 * 日程提醒：到期计算（对齐 Web 端 src/model.js 的 dueReminders / reminderSchedule）、
 * 系统通知（@kit.NotificationKit）、品牌提示音（@kit.MediaKit 播放 rawfile/shiji-reminder.wav）
 * 与提醒日志（filesDir/reminder-log.json，用于去重）。
 *
 * 说明：HarmonyOS 的 notificationManager.publish 只能「立即发布」通知，不能像 Android AlarmManager
 * 那样预约未来时刻。因此 refresh() 的做法是：
 *   1. 到点且未提醒过的事件立即发布通知并写入 fired 日志（同 Android 的补发逻辑）；
 *   2. 对接下来 7 天内最近的一条未来提醒挂一个 setTimeout，到点后再次 refresh()，
 *      应用在前台期间能准点弹出；回到前台时 EntryAbility 也会再次调用 refresh() 兜底。
 */
import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { media } from '@kit.MediaKit';
import { resourceManager } from '@kit.LocalizationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AppState, EventItem } from './Models';
import { Store } from './Store';
import { num, parseJsonObject, rec } from './Json';
import { dayLabel, isValidDate, isValidTime, localMillis, reminderAt } from './DateUtils';

const DAY_MS: number = 86400000;
const LOG_KEEP_MS: number = 30 * DAY_MS;
const LOG_MAX_ENTRIES: number = 500;
const LOG_FILE: string = 'reminder-log.json';
const SOUND_FILE: string = 'shiji-reminder.wav';
const SCHEDULE_DAYS: number = 7;
const MAX_TIMER_DELAY_MS: number = 24 * 60 * 60 * 1000;
const REMINDER_NOTE_MAX: number = 160;
const NOTIFICATION_SOUND: string = '';

/** 提醒日志里的一条已触发记录（key = `${eventId}|${提醒时刻毫秒}`，at = 触发时刻毫秒）。 */
export interface ReminderLogEntry {
  at: number;
  key: string;
}

/** 提醒日志（与 Web 端 reminderLog 同构）：fired 记录已触发，snooze 记录稍后提醒。 */
export interface ReminderLogState {
  version: number;
  fired: Record<string, number>;
  snooze: Record<string, number>;
}

/** 未来若干天内会触发的提醒（对应 Web 端 reminderSchedule 的元素）。 */
export interface ReminderScheduleItem {
  event: EventItem;
  at: number;
  key: string;
}

/* ---------- 日志工具 ---------- */

/** 空日志。 */
export function emptyReminderLog(): ReminderLogState {
  const log: ReminderLogState = { version: 1, fired: {}, snooze: {} };
  return log;
}

/** 读取记录表里的时间戳；不存在或非法返回 0（0 表示未记录）。 */
function stampOf(map: Record<string, number>, key: string): number {
  if (map === null || map === undefined) {
    return 0;
  }
  const keys: string[] = Object.keys(map);
  if (!keys.includes(key)) {
    return 0;
  }
  const value: number = map[key];
  return Number.isFinite(value) && value > 0 ? value : 0;
}

/** 返回去掉某个 key 的新记录表（ArkTS 不允许 delete）。 */
function withoutKey(map: Record<string, number>, key: string): Record<string, number> {
  const out: Record<string, number> = {};
  if (map === null || map === undefined) {
    return out;
  }
  const keys: string[] = Object.keys(map);
  for (let i = 0; i < keys.length; i += 1) {
    const k: string = keys[i];
    if (k !== key) {
      out[k] = map[k];
    }
  }
  return out;
}

/** 只保留最新的 max 条记录（按时间戳倒序保留）。 */
function pruneMap(map: Record<string, number>, max: number): Record<string, number> {
  const out: Record<string, number> = {};
  if (map === null || map === undefined) {
    return out;
  }
  const keys: string[] = Object.keys(map);
  if (keys.length <= max) {
    for (let i = 0; i < keys.length; i += 1) {
      out[keys[i]] = map[keys[i]];
    }
    return out;
  }
  const pairs: ReminderLogEntry[] = [];
  for (let i = 0; i < keys.length; i += 1) {
    const entry: ReminderLogEntry = { key: keys[i], at: map[keys[i]] };
    pairs.push(entry);
  }
  pairs.sort((a: ReminderLogEntry, b: ReminderLogEntry): number => b.at - a.at);
  const limit: number = Math.min(max, pairs.length);
  for (let i = 0; i < limit; i += 1) {
    out[pairs[i].key] = pairs[i].at;
  }
  return out;
}

/** 规范化提醒日志：只保留 30 天内的记录（对齐 model.js normalizeReminderLog）。 */
export function normalizeReminderLog(raw: Record<string, Object> | null, now: number): ReminderLogState {
  const log: ReminderLogState = emptyReminderLog();
  if (raw === null || raw === undefined) {
    return log;
  }
  const keep = (source: Record<string, Object> | null, target: Record<string, number>): void => {
    if (source === null) {
      return;
    }
    const keys: string[] = Object.keys(source);
    for (let i = 0; i < keys.length; i += 1) {
      const key: string = keys[i];
      const stamp: number = num(source, key, 0);
      if (Number.isFinite(stamp) && stamp > now - LOG_KEEP_MS) {
        target[key] = stamp;
      }
    }
  };
  keep(rec(raw, 'fired'), log.fired);
  keep(rec(raw, 'snooze'), log.snooze);
  return log;
}

/** 文件路径。 */
function logPath(context: common.UIAbilityContext): string {
  return `${context.filesDir}/${LOG_FILE}`;
}

/** 同步读取文本文件；不存在或失败返回 ''。 */
function readTextFile(path: string): string {
  let file: fs.File | null = null;
  try {
    if (!fs.accessSync(path)) {
      return '';
    }
    const stat: fs.Stat = fs.statSync(path);
    if (stat.size <= 0) {
      return '';
    }
    file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    fs.readSync(file.fd, buffer);
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    return decoder.decodeWithStream(new Uint8Array(buffer));
  } catch (e) {
    return '';
  } finally {
    if (file !== null) {
      try {
        fs.closeSync(file);
      } catch (e) {
        // 关闭失败无需处理
      }
    }
  }
}

/** 同步写入文本文件（覆盖）；失败返回 false。 */
function writeTextFile(path: string, text: string): boolean {
  let file: fs.File | null = null;
  try {
    file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    fs.writeSync(file.fd, text);
    return true;
  } catch (e) {
    return false;
  } finally {
    if (file !== null) {
      try {
        fs.closeSync(file);
      } catch (e) {
        // 关闭失败无需处理
      }
    }
  }
}

/* ---------- 到期计算（对齐 src/model.js） ---------- */

/** 事件结束时刻（毫秒）：全天事件到当天 23:59:59.999；日期非法返回 null。 */
export function eventEndAt(event: EventItem): number | null {
  if (event === null || event === undefined || !isValidDate(event.date)) {
    return null;
  }
  if (event.allDay) {
    const base: number | null = localMillis(event.date, '23:59');
    return base === null ? null : base + 59999;
  }
  const end: string = isValidTime(event.end) ? event.end : '23:59';
  return localMillis(event.date, end);
}

/** 提醒去重键：`${event.id}|${提醒时刻}`；事件不提醒或日期非法返回 null。 */
export function reminderKey(event: EventItem): string | null {
  const at: number | null = reminderAt(event);
  return at === null ? null : `${event.id}|${at}`;
}

/** 实际生效的提醒时刻：有未到期的 snooze 时以 snooze 为准（对齐 model.js effectiveReminderAt）。 */
export function effectiveReminderAt(event: EventItem, log: ReminderLogState, now: number): number | null {
  const key: string | null = reminderKey(event);
  if (key === null) {
    return null;
  }
  const at: number | null = reminderAt(event);
  const snoozeUntil: number = stampOf(log.snooze, key);
  if (snoozeUntil > 0 && snoozeUntil > now) {
    return snoozeUntil;
  }
  if (snoozeUntil > 0 && at !== null && snoozeUntil > at) {
    return snoozeUntil;
  }
  return at;
}

/** 到点且尚未提醒的事件（对齐 model.js dueReminders），按 reminderAt 升序。 */
export function dueRemindersFor(events: EventItem[], now: number, log: ReminderLogState): EventItem[] {
  const source: EventItem[] = events === null || events === undefined ? [] : events;
  const out: EventItem[] = [];
  for (let i = 0; i < source.length; i += 1) {
    const event: EventItem = source[i];
    if (event === null || event === undefined || event.done) {
      continue;
    }
    const key: string | null = reminderKey(event);
    if (key === null || stampOf(log.fired, key) > 0) {
      continue;
    }
    const end: number | null = eventEndAt(event);
    if (end === null || now > end) {
      continue;
    }
    const dueAt: number | null = effectiveReminderAt(event, log, now);
    if (dueAt === null || now < dueAt) {
      continue;
    }
    out.push(event);
  }
  out.sort((a: EventItem, b: EventItem): number => {
    const aAt: number = reminderAt(a) ?? 0;
    const bAt: number = reminderAt(b) ?? 0;
    return aAt - bAt;
  });
  return out;
}

/**
 * 未来 withinDays 天内会触发的提醒（对齐 model.js reminderSchedule），按触发时刻升序。
 * 包含「已经到点但还没提醒过」的事件（at 可能 <= now），与 Web 端一致。
 */
export function reminderSchedule(
  state: AppState,
  now: number,
  withinDays: number,
  log: ReminderLogState
): ReminderScheduleItem[] {
  const out: ReminderScheduleItem[] = [];
  if (state === null || state === undefined) {
    return out;
  }
  const events: EventItem[] = state.events === null || state.events === undefined ? [] : state.events;
  const horizon: number = now + withinDays * DAY_MS;
  for (let i = 0; i < events.length; i += 1) {
    const event: EventItem = events[i];
    if (event === null || event === undefined || event.done) {
      continue;
    }
    const key: string | null = reminderKey(event);
    if (key === null || stampOf(log.fired, key) > 0) {
      continue;
    }
    const end: number | null = eventEndAt(event);
    if (end === null || now > end) {
      continue;
    }
    const at: number | null = effectiveReminderAt(event, log, now);
    if (at === null || at > horizon) {
      continue;
    }
    const item: ReminderScheduleItem = { event: event, at: at, key: key };
    out.push(item);
  }
  out.sort((a: ReminderScheduleItem, b: ReminderScheduleItem): number => a.at - b.at);
  return out;
}

/* ---------- 通知 id ---------- */

/** 由提醒键生成稳定的正整数通知 id（同一提醒重复发布时覆盖同一条通知）。 */
function notificationId(key: string): number {
  let hash: number = 0;
  for (let i = 0; i < key.length; i += 1) {
    hash = (hash * 31 + key.charCodeAt(i)) | 0;
  }
  const positive: number = hash < 0 ? -hash : hash;
  return positive % 100000000 + 1;
}

/* ---------- Reminders 主类 ---------- */

/** 提醒调度与通知服务。 */
export class Reminders {
  private static appContext: common.UIAbilityContext | null = null;
  private static log: ReminderLogState = emptyReminderLog();
  private static logLoaded: boolean = false;
  private static timerId: number = -1;
  private static soundPlayer: media.AVPlayer | null = null;

  /** 初始化：保存上下文并同步读取提醒日志（EntryAbility.onCreate 调用）。 */
  static init(context: common.UIAbilityContext): void {
    Reminders.appContext = context;
    Reminders.clearTimer();
    Reminders.log = emptyReminderLog();
    Reminders.logLoaded = false;
    Reminders.ensureLog(context);
  }

  /** 申请通知权限（会弹系统授权框）：已开启直接返回 true；用户拒绝返回 false。 */
  static async ensurePermission(context: common.UIAbilityContext): Promise<boolean> {
    Reminders.appContext = context;
    try {
      const enabled: boolean = await notificationManager.isNotificationEnabled();
      if (enabled) {
        return true;
      }
    } catch (e) {
      // 查询失败时继续尝试申请
    }
    try {
      await notificationManager.requestEnableNotification(context);
      return true;
    } catch (e) {
      return await Reminders.notificationsEnabled();
    }
  }

  /** 当前是否已开启通知（不弹授权框）。 */
  static async notificationsEnabled(): Promise<boolean> {
    try {
      return await notificationManager.isNotificationEnabled();
    } catch (e) {
      return false;
    }
  }

  /**
   * 重排提醒（EntryAbility.onForeground 与数据变更后调用）：
   * 到点且未提醒的事件立即发布系统通知并写入 fired 日志；返回本次实际发布的通知数量。
   * settings.desktopNotify 关闭时不发通知；settings.reminderSound 关闭时不响铃。
   */
  static async refresh(context: common.UIAbilityContext): Promise<number> {
    Reminders.appContext = context;
    Reminders.clearTimer();
    const state: AppState = Store.state;
    if (state === null || state === undefined) {
      return 0;
    }
    Reminders.ensureLog(context);
    if (!state.settings.desktopNotify) {
      Reminders.cancelAll(context);
      return 0;
    }
    const now: number = Date.now();
    const soundOn: boolean = state.settings.reminderSound !== false;
    const due: EventItem[] = Reminders.dueReminders(now);
    let published: number = 0;
    if (due.length > 0) {
      const enabled: boolean = await Reminders.notificationsEnabled();
      if (enabled) {
        for (let i = 0; i < due.length; i += 1) {
          const event: EventItem = due[i];
          const key: string | null = reminderKey(event);
          if (key === null) {
            continue;
          }
          const ok: boolean = await Reminders.publishFor(event, soundOn);
          if (ok) {
            Reminders.log.fired[key] = now;
            Reminders.log.snooze = withoutKey(Reminders.log.snooze, key);
            published += 1;
          }
        }
        if (published > 0) {
          Reminders.saveLog(context);
        }
      }
    }
    if (soundOn && published > 0) {
      await Reminders.playSoundAsync(context);
    }
    // 桌面图标角标 = 通知栏里仍然存在的提醒通知数（未读提醒数）
    await Reminders.setBadge(await Reminders.activeCount());
    Reminders.armTimer(context);
    return published;
  }

  /** 取消全部提醒：清掉定时器、清除本应用已发布的通知并清零桌面图标角标。 */
  static cancelAll(context: common.UIAbilityContext): void {
    Reminders.appContext = context;
    Reminders.clearTimer();
    Reminders.cancelNotifications();
    Reminders.setBadge(0);
  }

  /**
   * 打开 App 即视为已读：清掉通知栏里的提醒通知并清零桌面图标角标。
   * 回前台时先调用它，再 refresh() 补发到点未提醒的通知。
   */
  static async markAllRead(context: common.UIAbilityContext): Promise<void> {
    Reminders.appContext = context;
    Reminders.clearTimer();
    Reminders.cancelNotifications();
    await Reminders.setBadge(0);
  }

  /** 通知栏里仍然存在的提醒通知数量（未读提醒数）。 */
  static async activeCount(): Promise<number> {
    try {
      const list: notificationManager.NotificationRequest[] = await notificationManager.getActiveNotifications();
      return list.length;
    } catch (e) {
      return 0;
    }
  }

  /** 设置桌面图标角标数量（0 清除；大于 99 显示 99+）。未开启桌面角标或不支持时静默忽略。 */
  static async setBadge(count: number): Promise<void> {
    try {
      await notificationManager.setBadgeNumber(count);
    } catch (e) {
      // 未授予通知权限、未开启桌面角标或设备不支持时忽略
    }
  }

  /** 播放品牌提示音（rawfile/shiji-reminder.wav），同步签名（契约要求）；失败静默忽略。 */
  static playSound(context: common.UIAbilityContext): void {
    Reminders.playSoundAsync(context);
  }

  /** 播放品牌提示音（可等待版本）；失败静默忽略。 */
  static async playSoundAsync(context: common.UIAbilityContext): Promise<void> {
    try {
      await Reminders.releasePlayer();
      const rawFd: resourceManager.RawFileDescriptor = context.resourceManager.getRawFdSync(SOUND_FILE);
      const player: media.AVPlayer = await media.createAVPlayer();
      Reminders.soundPlayer = player;
      player.on('stateChange', (state: media.AVPlayerState, reason: media.StateChangeReason) => {
        if (state === 'initialized') {
          const source: media.AVFileDescriptor = {
            fd: rawFd.fd,
            offset: rawFd.offset,
            length: rawFd.length
          };
          player.fdSrc = source;
        } else if (state === 'prepared') {
          player.play();
        } else if (state === 'completed') {
          Reminders.releasePlayer();
        }
      });
      player.on('error', (err: BusinessError) => {
        Reminders.releasePlayer();
      });
    } catch (e) {
      await Reminders.releasePlayer();
    }
  }

  /** 当前到点且尚未提醒的事件（与 Web 端 dueReminders 对齐）。 */
  static dueReminders(now?: number): EventItem[] {
    const current: number = now === undefined || now === null ? Date.now() : now;
    const state: AppState = Store.state;
    if (state === null || state === undefined) {
      return [];
    }
    Reminders.ensureLogLoadedFromContext();
    return dueRemindersFor(state.events, current, Reminders.log);
  }

  /** 接下来 withinDays 天内会触发的提醒（供「提醒中心」展示），按触发时刻升序。 */
  static upcoming(now?: number, withinDays: number = SCHEDULE_DAYS): ReminderScheduleItem[] {
    const current: number = now === undefined || now === null ? Date.now() : now;
    const state: AppState = Store.state;
    if (state === null || state === undefined) {
      return [];
    }
    Reminders.ensureLogLoadedFromContext();
    return reminderSchedule(state, current, withinDays, Reminders.log);
  }

  /** 已触发的提醒日志（按触发时刻倒序，最多 500 条）。 */
  static firedEntries(): ReminderLogEntry[] {
    const out: ReminderLogEntry[] = [];
    const keys: string[] = Object.keys(Reminders.log.fired);
    for (let i = 0; i < keys.length; i += 1) {
      const entry: ReminderLogEntry = { key: keys[i], at: Reminders.log.fired[keys[i]] };
      out.push(entry);
    }
    out.sort((a: ReminderLogEntry, b: ReminderLogEntry): number => b.at - a.at);
    return out;
  }

  /** 清空提醒日志（重装/恢复示例后调用），同时清掉定时器。 */
  static clearLog(context: common.UIAbilityContext): void {
    Reminders.appContext = context;
    Reminders.log = emptyReminderLog();
    Reminders.logLoaded = true;
    Reminders.saveLog(context);
  }

  /* ---------- 内部实现 ---------- */

  /** 读取提醒日志（只读一次）。 */
  private static ensureLog(context: common.UIAbilityContext): void {
    if (Reminders.logLoaded) {
      return;
    }
    Reminders.logLoaded = true;
    const text: string = readTextFile(logPath(context));
    if (text === '') {
      Reminders.log = emptyReminderLog();
      return;
    }
    const payload: Record<string, Object> | null = parseJsonObject(text);
    Reminders.log = normalizeReminderLog(payload, Date.now());
  }

  /** 未显式 init 时用 appContext 兜底读取日志。 */
  private static ensureLogLoadedFromContext(): void {
    if (Reminders.logLoaded) {
      return;
    }
    const context: common.UIAbilityContext | null = Reminders.appContext;
    if (context !== null) {
      Reminders.ensureLog(context);
    }
  }

  /** 保存提醒日志（fired 与 snooze 各最多保留 500 条）。 */
  private static saveLog(context: common.UIAbilityContext): void {
    const pruned: ReminderLogState = {
      version: 1,
      fired: pruneMap(Reminders.log.fired, LOG_MAX_ENTRIES),
      snooze: pruneMap(Reminders.log.snooze, LOG_MAX_ENTRIES)
    };
    Reminders.log = pruned;
    try {
      writeTextFile(logPath(context), JSON.stringify(pruned));
    } catch (e) {
      // 落盘失败不影响本次提醒
    }
  }

  /** 发布一条到期日程通知。 */
  private static async publishFor(event: EventItem, soundOn: boolean): Promise<boolean> {
    const key: string | null = reminderKey(event);
    if (key === null) {
      return false;
    }
    const dateText: string = isValidDate(event.date) ? dayLabel(event.date) : event.date;
    const timeText: string = event.allDay ? '全天' : `${event.start}–${event.end}`;
    const timeLine: string = dateText.trim() === '' ? timeText : `${dateText} · ${timeText}`;
    const rawNote: string = event.note === null || event.note === undefined ? '' : event.note.trim();
    const note: string = rawNote.length > REMINDER_NOTE_MAX ? rawNote.slice(0, REMINDER_NOTE_MAX) : rawNote;
    const title: string = event.title.trim() === '' ? '日程提醒' : event.title.trim();
    const text: string = note === '' ? timeLine : `${timeLine} · ${note}`;

    const basic: notificationManager.NotificationBasicContent = {
      title: title,
      text: text,
      additionalText: '时迹'
    };
    const content: notificationManager.NotificationContent = {
      notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
      normal: basic
    };
    // 提示音由 AVPlayer 播放（品牌音效），系统通知本身保持静音；关闭提示音时改用内容资讯类型。
    const request: notificationManager.NotificationRequest = {
      id: notificationId(key),
      content: content,
      notificationSlotType: soundOn
        ? notificationManager.SlotType.SOCIAL_COMMUNICATION
        : notificationManager.SlotType.CONTENT_INFORMATION,
      tapDismissed: true,
      label: '时迹',
      sound: NOTIFICATION_SOUND
    };
    try {
      await notificationManager.publish(request);
      return true;
    } catch (e) {
      return false;
    }
  }

  /** 清除本应用已发布的全部通知（异步，失败忽略）。 */
  private static cancelNotifications(): void {
    Reminders.cancelNotificationsAsync();
  }

  private static async cancelNotificationsAsync(): Promise<void> {
    try {
      await notificationManager.cancelAll();
    } catch (e) {
      // 无通知或权限不足时忽略
    }
  }

  /** 为接下来最近的一条未来提醒挂定时器，到点后再次 refresh（应用在前台期间准点提醒）。 */
  private static armTimer(context: common.UIAbilityContext): void {
    Reminders.clearTimer();
    const now: number = Date.now();
    const items: ReminderScheduleItem[] = Reminders.upcoming(now, SCHEDULE_DAYS);
    let nextAt: number = 0;
    for (let i = 0; i < items.length; i += 1) {
      if (items[i].at > now) {
        nextAt = items[i].at;
        break;
      }
    }
    if (nextAt <= 0) {
      return;
    }
    const delay: number = Math.min(Math.max(nextAt - now, 0) + 500, MAX_TIMER_DELAY_MS);
    Reminders.timerId = setTimeout(() => {
      Reminders.timerId = -1;
      Reminders.refresh(context);
    }, delay);
  }

  /** 取消尚未触发的定时器。 */
  private static clearTimer(): void {
    if (Reminders.timerId >= 0) {
      try {
        clearTimeout(Reminders.timerId);
      } catch (e) {
        // 忽略
      }
      Reminders.timerId = -1;
    }
  }

  /** 释放当前提示音播放器。 */
  private static async releasePlayer(): Promise<void> {
    const player: media.AVPlayer | null = Reminders.soundPlayer;
    Reminders.soundPlayer = null;
    if (player === null) {
      return;
    }
    try {
      player.off('stateChange');
      player.off('error');
    } catch (e) {
      // 忽略
    }
    try {
      await player.release();
    } catch (e) {
      // 忽略
    }
  }
}
