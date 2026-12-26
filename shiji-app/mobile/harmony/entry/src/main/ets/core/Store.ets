// 全局状态仓库：负责加载 / 保存 state.json、版本号与主题广播、领域写操作。
// 每次写操作都按 sync-merge.js 的规则对比修改前快照，维护 sync.revisions 与 sync.tombstones。

import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  AiSettings,
  AppState,
  EventItem,
  Note,
  Place,
  Project,
  ProjectLocation,
  STORE_FILE_NAME,
  Settings,
  Task,
  Transaction,
} from './Models';
import { normalizeReminder, roundMoney } from './DateUtils';
import { asRecord, parseJsonObject, stringify } from './Json';
import {
  emptyState,
  normalizeEvent,
  normalizeNote,
  normalizeProject,
  normalizeState,
  normalizeTask,
  normalizeTransaction,
} from './Normalize';
import { cloneState, ensureSyncState, stampStateChanges } from './SyncMerge';
import { seedState } from './Seed';

// 设置局部更新补丁：未提供的字段保持不变
export interface SettingsPatch {
  monthlyBudget?: number;
  theme?: string;
  defaultReminder?: number | null;
  desktopNotify?: boolean;
  reminderSound?: boolean;
  weather?: Place | null;
  ai?: AiSettings;
}

const SAVE_DEBOUNCE_MS: number = 300;

export class Store {
  static state: AppState = emptyState();
  static version: number = 0;
  static appContext: common.UIAbilityContext | null = null;
  private static saveTimer: number = -1;

  /* ---------- 初始化与持久化 ---------- */

  // 读取 state.json（不存在或损坏时写入示例数据），并建立 AppStorage 的 storeVersion / isDark 键
  static init(context: common.UIAbilityContext): void {
    Store.appContext = context;
    const path: string = context.filesDir + '/' + STORE_FILE_NAME;
    let loaded: AppState | null = null;
    try {
      const text: string = fileIo.readTextSync(path);
      const record: Record<string, Object> | null = parseJsonObject(text);
      if (record !== null) {
        loaded = normalizeState(record);
      }
    } catch (e) {
      const error: BusinessError = e as BusinessError;
      console.error(`[Store] 读取状态失败，将使用示例数据：${error.code} ${error.message}`);
    }
    if (loaded !== null) {
      Store.state = loaded;
    } else {
      Store.state = seedState();
      Store.saveNow();
    }
    Store.version = 1;
    AppStorage.setOrCreate('storeVersion', Store.version);
    AppStorage.setOrCreate('isDark', Store.state.settings.theme === 'dark');
  }

  // 提交一次变更：版本号 +1、通知界面刷新主题、300ms 防抖落盘
  static commit(): void {
    Store.version = Store.version + 1;
    AppStorage.setOrCreate('storeVersion', Store.version);
    AppStorage.setOrCreate('isDark', Store.state.settings.theme === 'dark');
    Store.scheduleSave();
  }

  // 通用更新：先拍快照，执行 mutator，再打同步修订号 / 墓碑，最后 commit
  static update(mutator: (s: AppState) => void): void {
    const previous: AppState = cloneState(Store.state);
    mutator(Store.state);
    stampStateChanges(Store.state, previous);
    Store.commit();
  }

  // 同步合并后整体替换（不再重新打标），并立即落盘
  static replaceState(next: AppState): void {
    const state: AppState = cloneState(next);
    ensureSyncState(state);
    Store.state = state;
    Store.version = Store.version + 1;
    AppStorage.setOrCreate('storeVersion', Store.version);
    AppStorage.setOrCreate('isDark', Store.state.settings.theme === 'dark');
    Store.saveNow();
  }

  // 立即把当前状态写入 state.json（任何 IO 失败只记录日志，不影响内存状态）
  static saveNow(): void {
    Store.clearTimer();
    const context: common.UIAbilityContext | null = Store.appContext;
    if (context === null) {
      return;
    }
    const path: string = context.filesDir + '/' + STORE_FILE_NAME;
    try {
      const text: string = stringify(Store.state);
      const file: fileIo.File = fileIo.openSync(
        path,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC,
      );
      try {
        fileIo.writeSync(file.fd, text);
      } finally {
        fileIo.closeSync(file);
      }
    } catch (e) {
      const error: BusinessError = e as BusinessError;
      console.error(`[Store] 保存状态失败：${error.code} ${error.message}`);
    }
  }

  // 当前是否深色主题
  static isDark(): boolean {
    return Store.state.settings.theme === 'dark';
  }

  private static scheduleSave(): void {
    Store.clearTimer();
    Store.saveTimer = setTimeout(() => {
      Store.saveTimer = -1;
      Store.saveNow();
    }, SAVE_DEBOUNCE_MS);
  }

  private static clearTimer(): void {
    if (Store.saveTimer !== -1) {
      clearTimeout(Store.saveTimer);
      Store.saveTimer = -1;
    }
  }

  /* ---------- 项目 ---------- */

  // 新增或替换项目（按 id 匹配）
  static upsertProject(input: Project): void {
    const normalized: Project | null = normalizeProject(asRecord(input));
    if (normalized === null) {
      return;
    }
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.projects.length; i++) {
        if (s.projects[i].id === normalized.id) {
          s.projects[i] = normalized;
          return;
        }
      }
      s.projects.push(normalized);
    });
  }

  // 删除项目：关联日程与账目的 projectId 置空（与 Web 端一致，笔记在下次规范化时清理）
  static deleteProject(id: string): void {
    if (!Store.hasProject(id)) {
      return;
    }
    Store.update((s: AppState): void => {
      const nextProjects: Project[] = [];
      for (let i = 0; i < s.projects.length; i++) {
        if (s.projects[i].id !== id) {
          nextProjects.push(s.projects[i]);
        }
      }
      s.projects = nextProjects;
      for (let i = 0; i < s.events.length; i++) {
        if (s.events[i].projectId === id) {
          s.events[i].projectId = null;
        }
      }
      for (let i = 0; i < s.transactions.length; i++) {
        if (s.transactions[i].projectId === id) {
          s.transactions[i].projectId = null;
        }
      }
    });
  }

  // 切换任务完成状态
  static toggleTask(projectId: string, taskId: string): void {
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.projects.length; i++) {
        const project: Project = s.projects[i];
        if (project.id !== projectId) {
          continue;
        }
        for (let j = 0; j < project.tasks.length; j++) {
          const task: Task = project.tasks[j];
          if (task.id === taskId) {
            task.done = !task.done;
            task.completedAt = task.done ? Date.now() : null;
            return;
          }
        }
        return;
      }
    });
  }

  // 新增或替换项目下的任务（按任务 id 匹配）
  static upsertTask(projectId: string, task: Task): void {
    const normalized: Task | null = normalizeTask(asRecord(task));
    if (normalized === null) {
      return;
    }
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.projects.length; i++) {
        const project: Project = s.projects[i];
        if (project.id !== projectId) {
          continue;
        }
        for (let j = 0; j < project.tasks.length; j++) {
          if (project.tasks[j].id === normalized.id) {
            project.tasks[j] = normalized;
            return;
          }
        }
        project.tasks.push(normalized);
        return;
      }
    });
  }

  // 删除项目下的任务
  static deleteTask(projectId: string, taskId: string): void {
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.projects.length; i++) {
        const project: Project = s.projects[i];
        if (project.id !== projectId) {
          continue;
        }
        const nextTasks: Task[] = [];
        for (let j = 0; j < project.tasks.length; j++) {
          if (project.tasks[j].id !== taskId) {
            nextTasks.push(project.tasks[j]);
          }
        }
        project.tasks = nextTasks;
        return;
      }
    });
  }

  // 设置或清除项目地点
  static setProjectLocation(projectId: string, location: ProjectLocation | null): void {
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.projects.length; i++) {
        if (s.projects[i].id === projectId) {
          s.projects[i].location = location;
          return;
        }
      }
    });
  }

  private static hasProject(id: string): boolean {
    for (let i = 0; i < Store.state.projects.length; i++) {
      if (Store.state.projects[i].id === id) {
        return true;
      }
    }
    return false;
  }

  private static projectIdSet(state: AppState): Set<string> {
    const ids: Set<string> = new Set<string>();
    for (let i = 0; i < state.projects.length; i++) {
      ids.add(state.projects[i].id);
    }
    return ids;
  }

  /* ---------- 日程 ---------- */

  // 新增或替换日程（按 id 匹配）
  static upsertEvent(input: EventItem): void {
    Store.update((s: AppState): void => {
      const normalized: EventItem | null = normalizeEvent(asRecord(input), Store.projectIdSet(s));
      if (normalized === null) {
        return;
      }
      for (let i = 0; i < s.events.length; i++) {
        if (s.events[i].id === normalized.id) {
          s.events[i] = normalized;
          return;
        }
      }
      s.events.push(normalized);
    });
  }

  // 删除日程
  static deleteEvent(id: string): void {
    let exists: boolean = false;
    for (let i = 0; i < Store.state.events.length; i++) {
      if (Store.state.events[i].id === id) {
        exists = true;
        break;
      }
    }
    if (!exists) {
      return;
    }
    Store.update((s: AppState): void => {
      const next: EventItem[] = [];
      for (let i = 0; i < s.events.length; i++) {
        if (s.events[i].id !== id) {
          next.push(s.events[i]);
        }
      }
      s.events = next;
    });
  }

  // 切换日程完成状态
  static toggleEventDone(id: string): void {
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.events.length; i++) {
        const event: EventItem = s.events[i];
        if (event.id === id) {
          event.done = !event.done;
          event.completedAt = event.done ? Date.now() : null;
          return;
        }
      }
    });
  }

  /* ---------- 账目 ---------- */

  // 新增或替换账目（按 id 匹配）
  static upsertTransaction(input: Transaction): void {
    Store.update((s: AppState): void => {
      const normalized: Transaction | null = normalizeTransaction(asRecord(input), Store.projectIdSet(s));
      if (normalized === null) {
        return;
      }
      for (let i = 0; i < s.transactions.length; i++) {
        if (s.transactions[i].id === normalized.id) {
          s.transactions[i] = normalized;
          return;
        }
      }
      s.transactions.push(normalized);
    });
  }

  // 删除账目
  static deleteTransaction(id: string): void {
    let exists: boolean = false;
    for (let i = 0; i < Store.state.transactions.length; i++) {
      if (Store.state.transactions[i].id === id) {
        exists = true;
        break;
      }
    }
    if (!exists) {
      return;
    }
    Store.update((s: AppState): void => {
      const next: Transaction[] = [];
      for (let i = 0; i < s.transactions.length; i++) {
        if (s.transactions[i].id !== id) {
          next.push(s.transactions[i]);
        }
      }
      s.transactions = next;
    });
  }

  /* ---------- 笔记 ---------- */

  // 新增或替换笔记（按 id 匹配）
  static upsertNote(input: Note): void {
    const normalized: Note | null = normalizeNote(asRecord(input));
    if (normalized === null) {
      return;
    }
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.notes.length; i++) {
        if (s.notes[i].id === normalized.id) {
          s.notes[i] = normalized;
          return;
        }
      }
      s.notes.push(normalized);
    });
  }

  // 删除笔记
  static deleteNote(id: string): void {
    let exists: boolean = false;
    for (let i = 0; i < Store.state.notes.length; i++) {
      if (Store.state.notes[i].id === id) {
        exists = true;
        break;
      }
    }
    if (!exists) {
      return;
    }
    Store.update((s: AppState): void => {
      const next: Note[] = [];
      for (let i = 0; i < s.notes.length; i++) {
        if (s.notes[i].id !== id) {
          next.push(s.notes[i]);
        }
      }
      s.notes = next;
    });
  }

  // 切换笔记置顶（不修改 updatedAt，与 Web 端一致）
  static toggleNotePin(id: string): void {
    Store.update((s: AppState): void => {
      for (let i = 0; i < s.notes.length; i++) {
        const note: Note = s.notes[i];
        if (note.id === id) {
          note.pinned = !note.pinned;
          return;
        }
      }
    });
  }

  /* ---------- 设置与导入 ---------- */

  // 局部更新设置；theme 只接受 'light' | 'dark'；同时刷新 sync.settingsUpdatedAt
  static updateSettings(patch: SettingsPatch): void {
    Store.update((s: AppState): void => {
      const settings: Settings = s.settings;
      const budget: number | undefined = patch.monthlyBudget;
      if (budget !== undefined) {
        settings.monthlyBudget = roundMoney(Number.isFinite(budget) ? Math.max(0, budget) : 0);
      }
      const theme: string | undefined = patch.theme;
      if (theme !== undefined) {
        if (theme === 'light' || theme === 'dark') {
          settings.theme = theme;
        }
      }
      const reminder: number | null | undefined = patch.defaultReminder;
      if (reminder !== undefined) {
        settings.defaultReminder = reminder === null ? null : normalizeReminder(reminder);
      }
      const notify: boolean | undefined = patch.desktopNotify;
      if (notify !== undefined) {
        settings.desktopNotify = notify;
      }
      const sound: boolean | undefined = patch.reminderSound;
      if (sound !== undefined) {
        settings.reminderSound = sound;
      }
      const weather: Place | null | undefined = patch.weather;
      if (weather !== undefined) {
        settings.weather = weather;
      }
      const ai: AiSettings | undefined = patch.ai;
      if (ai !== undefined) {
        const nextAi: AiSettings = {
          baseUrl: ai.baseUrl,
          model: ai.model,
          apiKey: ai.apiKey,
        };
        settings.ai = nextAi;
      }
      s.sync.settingsUpdatedAt = Date.now();
    });
  }

  // 导入备份：规范化后替换当前状态（保留本机 ai.apiKey），并按快照打删除墓碑
  static importState(next: AppState): void {
    const previous: AppState = cloneState(Store.state);
    const record: Record<string, Object> | null = parseJsonObject(stringify(next));
    if (record === null) {
      return;
    }
    const normalized: AppState = normalizeState(record);
    if (normalized.settings.ai.apiKey.length === 0 && previous.settings.ai.apiKey.length > 0) {
      normalized.settings.ai.apiKey = previous.settings.ai.apiKey;
    }
    Store.state = normalized;
    stampStateChanges(Store.state, previous);
    Store.commit();
  }
}
