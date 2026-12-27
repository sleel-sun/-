// 同步合并算法：逐行对照 Web 端 src/sync-merge.js。
// 记录按字段级（整条记录）合并：修订号大者胜；同修订号时存活记录优先；再相同比稳定指纹。
// 删除用 tombstone 表达；tombstone 上限 5000，按时间保留最新。
// 设置整体合并（settingsUpdatedAt 大者胜），且始终保留本机 weather 与 ai.apiKey。

import {
  AiSettings,
  AppState,
  Attachment,
  EventItem,
  MAX_TOMBSTONES,
  Note,
  Place,
  Project,
  ProjectLocation,
  Settings,
  SyncMeta,
  Task,
  Transaction,
} from './Models';
import { asBool, asNumber, asNumberOrNaN, asRecord, hasKey, str, stringify } from './Json';
import { normalizeReminder } from './DateUtils';

// 参与同步的四类记录
export const SYNC_KINDS: string[] = ['projects', 'events', 'transactions', 'notes'];

// 修订号 / 墓碑 key 的 kind 前缀（对齐 sync-merge.js SYNC_KIND_PREFIX）
export const SYNC_KIND_PREFIX: Record<string, string> = {
  'projects': 'p',
  'events': 'e',
  'transactions': 't',
  'notes': 'n',
};

// 参与同步的设置项（weather 与 ai.apiKey 仅本机保留）
export const SYNC_SETTINGS_KEYS: string[] = ['monthlyBudget', 'theme', 'defaultReminder', 'desktopNotify', 'reminderSound'];

// 修订号 key：kind 前缀 + ':' + 记录 id
export function syncKey(kind: string, id: string): string {
  const prefix: string = hasKey(SYNC_KIND_PREFIX, kind) ? SYNC_KIND_PREFIX[kind] : 'x';
  return `${prefix}:${id}`;
}

/* ---------- 稳定序列化 ---------- */

// 转义 JSON 字符串（不依赖 JSON.stringify 对字符串的重载）
function quoteJsonString(text: string): string {
  let out: string = '"';
  for (let i = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    const code: number = text.charCodeAt(i);
    if (ch === '"') {
      out += '\\"';
    } else if (ch === '\\') {
      out += '\\\\';
    } else if (ch === '\n') {
      out += '\\n';
    } else if (ch === '\r') {
      out += '\\r';
    } else if (ch === '\t') {
      out += '\\t';
    } else if (code === 8) {
      out += '\\b';
    } else if (code === 12) {
      out += '\\f';
    } else if (code < 32) {
      out += '\\u' + code.toString(16).padStart(4, '0');
    } else {
      out += ch;
    }
  }
  return out + '"';
}

// 数字转 JSON 文本：非有限值按 null（与 JSON.stringify 一致）
function numberText(value: number): string {
  if (!Number.isFinite(value)) {
    return 'null';
  }
  return String(value);
}

// 稳定序列化：对象 key 按字典序排列、跳过 undefined；用于跨设备一致的记录指纹。
// 普通对象先经 JSON 往返转成 Record（ArkTS 禁止对 interface 做下标访问），再排序拼接。
export function stableStringify(value: Object | null | undefined): string {
  if (value === null || value === undefined) {
    return 'null';
  }
  if (Array.isArray(value)) {
    const items: Object[] = value as Object[];
    const parts: string[] = [];
    for (let i = 0; i < items.length; i++) {
      const item: Object | undefined = items[i];
      parts.push(item === undefined ? 'null' : stableStringify(item));
    }
    return '[' + parts.join(',') + ']';
  }
  if (typeof value === 'string') {
    return quoteJsonString(value as string);
  }
  if (typeof value === 'number') {
    return numberText(value as number);
  }
  if (typeof value === 'boolean') {
    return (value as boolean) ? 'true' : 'false';
  }
  const record: Record<string, Object> | null = parseRecord(value);
  if (record === null) {
    return 'null';
  }
  const keys: string[] = Object.keys(record);
  keys.sort();
  const parts: string[] = [];
  for (let i = 0; i < keys.length; i++) {
    const key: string = keys[i];
    const child: Object | undefined = record[key];
    if (child === undefined) {
      continue;
    }
    parts.push(quoteJsonString(key) + ':' + stableStringify(child));
  }
  return '{' + parts.join(',') + '}';
}

// 任意对象 → Record（经 JSON 往返，丢弃 undefined 字段）
function parseRecord(value: Object): Record<string, Object> | null {
  const text: string = stringify(value);
  if (text.length === 0) {
    return null;
  }
  const parsed: Object = JSON.parse(text) as Object;
  return asRecord(parsed);
}

/* ---------- 可同步设置 ---------- */

// 可同步设置快照（只含 5 个设置项 + ai 的 baseUrl / model，不含 weather / apiKey）
export function syncSettingsRecord(settings: Settings): Record<string, Object> {
  const ai: Record<string, Object> = {};
  ai['baseUrl'] = settings.ai.baseUrl;
  ai['model'] = settings.ai.model;
  const out: Record<string, Object> = {};
  out['monthlyBudget'] = settings.monthlyBudget;
  out['theme'] = settings.theme;
  // defaultReminder 允许为 null（显式不提醒）；Record<string, Object> 不能存 null，用字符串 'null' 编码
  out['defaultReminder'] = settings.defaultReminder === null ? 'null' : settings.defaultReminder;
  out['desktopNotify'] = settings.desktopNotify;
  out['reminderSound'] = settings.reminderSound;
  out['ai'] = ai;
  return out;
}

// 把可同步设置写进本机设置：保留本机 weather 与 ai.apiKey（对齐 sync-merge.js applySyncSettings）
function applySyncSettings(local: Settings, incoming: Settings): Settings {
  return {
    monthlyBudget: incoming.monthlyBudget,
    theme: incoming.theme === 'dark' ? 'dark' : 'light',
    defaultReminder: normalizeReminder(incoming.defaultReminder),
    desktopNotify: incoming.desktopNotify !== false,
    reminderSound: incoming.reminderSound !== false,
    weather: local.weather,
    ai: {
      baseUrl: incoming.ai.baseUrl,
      model: incoming.ai.model,
      apiKey: local.ai.apiKey,
    },
  };
}

// 从可同步设置 Record 还原完整 Settings：weather / apiKey 沿用本机
function settingsFromSyncRecord(record: Record<string, Object>, local: Settings): Settings {
  const aiRecord: Record<string, Object> | null = asRecord(record['ai']);
  const baseUrl: string = aiRecord !== null ? str(aiRecord, 'baseUrl', local.ai.baseUrl) : local.ai.baseUrl;
  const model: string = aiRecord !== null ? str(aiRecord, 'model', local.ai.model) : local.ai.model;
  const reminderRaw: Object | undefined = record['defaultReminder'];
  let reminder: number | null;
  if (reminderRaw === undefined) {
    reminder = local.defaultReminder;
  } else if (typeof reminderRaw === 'string' && (reminderRaw as string) === 'null') {
    reminder = null;
  } else {
    reminder = normalizeReminder(asNumberOrNaN(reminderRaw));
  }
  const themeRaw: string = str(record, 'theme', local.theme);
  return {
    monthlyBudget: asNumber(record['monthlyBudget'], local.monthlyBudget),
    theme: themeRaw === 'dark' ? 'dark' : 'light',
    defaultReminder: reminder,
    desktopNotify: asBool(record['desktopNotify'], local.desktopNotify),
    reminderSound: asBool(record['reminderSound'], local.reminderSound),
    weather: local.weather,
    ai: {
      baseUrl: baseUrl,
      model: model,
      apiKey: local.ai.apiKey,
    },
  };
}

/* ---------- 元数据规范化 ---------- */

// 规范化时间戳映射（修订号 / 墓碑）：key 1–160 字符，值有限且 >= 0；allowZero=false 时排除 0
export function normalizeTimestampMap(raw: Record<string, number> | null, allowZero: boolean): Record<string, number> {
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
    const value: number | undefined = raw[key];
    if (value === undefined || !Number.isFinite(value) || value < 0) {
      continue;
    }
    if (!allowZero && value === 0) {
      continue;
    }
    out[key] = Math.trunc(value);
  }
  return out;
}

// 墓碑裁剪：超过上限时按时间戳降序（并列按 key 升序）保留最新的 5000 条
function pruneTombstones(tombstones: Record<string, number>): Record<string, number> {
  const keys: string[] = Object.keys(tombstones);
  if (keys.length <= MAX_TOMBSTONES) {
    return tombstones;
  }
  keys.sort((a: string, b: string): number => {
    const diff: number = tombstones[b] - tombstones[a];
    if (diff !== 0) {
      return diff;
    }
    return a < b ? -1 : (a > b ? 1 : 0);
  });
  const out: Record<string, number> = {};
  for (let i = 0; i < MAX_TOMBSTONES; i++) {
    const key: string = keys[i];
    out[key] = tombstones[key];
  }
  return out;
}

// 某类记录的 id → createdAt 映射
function createdAtMap(state: AppState, kind: string): Record<string, number> {
  const out: Record<string, number> = {};
  if (kind === 'projects') {
    for (let i = 0; i < state.projects.length; i++) {
      const record: Project = state.projects[i];
      if (record.id.length > 0) {
        out[record.id] = record.createdAt;
      }
    }
  } else if (kind === 'events') {
    for (let i = 0; i < state.events.length; i++) {
      const record: EventItem = state.events[i];
      if (record.id.length > 0) {
        out[record.id] = record.createdAt;
      }
    }
  } else if (kind === 'transactions') {
    for (let i = 0; i < state.transactions.length; i++) {
      const record: Transaction = state.transactions[i];
      if (record.id.length > 0) {
        out[record.id] = record.createdAt;
      }
    }
  } else if (kind === 'notes') {
    for (let i = 0; i < state.notes.length; i++) {
      const record: Note = state.notes[i];
      if (record.id.length > 0) {
        out[record.id] = record.createdAt;
      }
    }
  }
  return out;
}

// 某类记录的 id → 稳定指纹 映射
function recordFingerprints(state: AppState, kind: string): Record<string, string> {
  const out: Record<string, string> = {};
  if (kind === 'projects') {
    for (let i = 0; i < state.projects.length; i++) {
      const record: Project = state.projects[i];
      if (record.id.length > 0) {
        out[record.id] = stableStringify(record);
      }
    }
  } else if (kind === 'events') {
    for (let i = 0; i < state.events.length; i++) {
      const record: EventItem = state.events[i];
      if (record.id.length > 0) {
        out[record.id] = stableStringify(record);
      }
    }
  } else if (kind === 'transactions') {
    for (let i = 0; i < state.transactions.length; i++) {
      const record: Transaction = state.transactions[i];
      if (record.id.length > 0) {
        out[record.id] = stableStringify(record);
      }
    }
  } else if (kind === 'notes') {
    for (let i = 0; i < state.notes.length; i++) {
      const record: Note = state.notes[i];
      if (record.id.length > 0) {
        out[record.id] = stableStringify(record);
      }
    }
  }
  return out;
}

// 确保同步元数据完整：补齐缺失的修订号（以 createdAt 兜底）、清理被修订号覆盖的墓碑、规范化设置时间戳
export function ensureSyncState(state: AppState): void {
  const sync: SyncMeta = state.sync;
  const revisions: Record<string, number> = normalizeTimestampMap(sync.revisions, true);
  const tombstones: Record<string, number> = normalizeTimestampMap(sync.tombstones, false);
  for (let k = 0; k < SYNC_KINDS.length; k++) {
    const kind: string = SYNC_KINDS[k];
    const stamps: Record<string, number> = createdAtMap(state, kind);
    const ids: string[] = Object.keys(stamps);
    for (let i = 0; i < ids.length; i++) {
      const id: string = ids[i];
      const key: string = syncKey(kind, id);
      const existing: number | undefined = revisions[key];
      if (existing === undefined) {
        const created: number = stamps[id];
        revisions[key] = Math.max(0, Number.isFinite(created) ? Math.trunc(created) : 0);
      }
    }
  }
  // ArkTS 不支持 delete：重建墓碑表，去掉被修订号覆盖的项
  const nextTombstones: Record<string, number> = {};
  const tombKeys: string[] = Object.keys(tombstones);
  for (let i = 0; i < tombKeys.length; i++) {
    const key: string = tombKeys[i];
    const tombstone: number | undefined = tombstones[key];
    if (tombstone === undefined) {
      continue;
    }
    const revision: number | undefined = revisions[key];
    if (revision !== undefined && tombstone <= revision) {
      continue;
    }
    nextTombstones[key] = tombstone;
  }
  const updatedAt: number = Number.isFinite(sync.settingsUpdatedAt)
    ? Math.max(0, Math.trunc(sync.settingsUpdatedAt))
    : 0;
  state.sync = {
    revisions: revisions,
    tombstones: nextTombstones,
    settingsUpdatedAt: updatedAt,
  };
}

/* ---------- 变更打标 ---------- */

// 对比上一份状态快照（previous 必须是修改前的深拷贝），为新增 / 修改 / 删除的记录写入修订号或墓碑。
// 对齐 sync-merge.js stampStateChanges：
// - 新增 / 指纹变化 → revisions[key] = now，并移除同名墓碑；
// - 指纹未变但缺修订号 → 补 now；
// - previous 有而当前没有 → 移除修订号，写入墓碑 now；
// - 可同步设置签名变化 → settingsUpdatedAt = now。
export function stampStateChanges(state: AppState, previous: AppState, now: number = Date.now()): void {
  ensureSyncState(state);
  const stamp: number = Math.max(0, Math.trunc(now));
  // 先复制现有元数据（ArkTS 无 delete，后面按移除集合重建）
  const nextRevisions: Record<string, number> = {};
  const revKeys: string[] = Object.keys(state.sync.revisions);
  for (let i = 0; i < revKeys.length; i++) {
    const key: string = revKeys[i];
    nextRevisions[key] = state.sync.revisions[key];
  }
  const nextTombstones: Record<string, number> = {};
  const tombKeys: string[] = Object.keys(state.sync.tombstones);
  for (let i = 0; i < tombKeys.length; i++) {
    const key: string = tombKeys[i];
    nextTombstones[key] = state.sync.tombstones[key];
  }
  const removedRevisions: Record<string, boolean> = {};
  const removedTombstones: Record<string, boolean> = {};
  for (let k = 0; k < SYNC_KINDS.length; k++) {
    const kind: string = SYNC_KINDS[k];
    const prevFingerprints: Record<string, string> = recordFingerprints(previous, kind);
    const curFingerprints: Record<string, string> = recordFingerprints(state, kind);
    const curIds: string[] = Object.keys(curFingerprints);
    for (let i = 0; i < curIds.length; i++) {
      const id: string = curIds[i];
      const key: string = syncKey(kind, id);
      const before: string | undefined = prevFingerprints[id];
      if (before === undefined || before !== curFingerprints[id]) {
        nextRevisions[key] = stamp;
        removedTombstones[key] = true;
      } else if (!hasKey(nextRevisions, key)) {
        nextRevisions[key] = stamp;
      }
    }
    const prevIds: string[] = Object.keys(prevFingerprints);
    for (let i = 0; i < prevIds.length; i++) {
      const id: string = prevIds[i];
      if (hasKey(curFingerprints, id)) {
        continue;
      }
      const key: string = syncKey(kind, id);
      removedRevisions[key] = true;
      nextTombstones[key] = stamp;
    }
  }
  const revisions: Record<string, number> = {};
  const finalRevKeys: string[] = Object.keys(nextRevisions);
  for (let i = 0; i < finalRevKeys.length; i++) {
    const key: string = finalRevKeys[i];
    if (removedRevisions[key] === true) {
      continue;
    }
    revisions[key] = nextRevisions[key];
  }
  const tombstones: Record<string, number> = {};
  const finalTombKeys: string[] = Object.keys(nextTombstones);
  for (let i = 0; i < finalTombKeys.length; i++) {
    const key: string = finalTombKeys[i];
    if (removedTombstones[key] === true) {
      continue;
    }
    tombstones[key] = nextTombstones[key];
  }
  // 只有可同步设置真的变化时才刷新 settingsUpdatedAt
  const settingsSig: string = stableStringify(syncSettingsRecord(state.settings));
  const previousSig: string = stableStringify(syncSettingsRecord(previous.settings));
  const settingsUpdatedAt: number = previousSig !== settingsSig ? stamp : state.sync.settingsUpdatedAt;
  state.sync = {
    revisions: revisions,
    tombstones: pruneTombstones(tombstones),
    settingsUpdatedAt: settingsUpdatedAt,
  };
}

/* ---------- 合并 ---------- */

// 一侧候选：alive=true 表示存活记录，ts 为生效时间（修订号或墓碑时间）
class Side {
  alive: boolean;
  ts: number;
  sig: string;
  side: number; // 0 = 左（本机），1 = 右（云端）

  constructor(alive: boolean, ts: number, sig: string) {
    this.alive = alive;
    this.ts = ts;
    this.sig = sig;
    this.side = 0;
  }
}

// 生成一侧候选（对齐 sync-merge.js sideCandidate）
function sideCandidate(hasRecord: boolean, revision: number, tombstone: number, signature: string): Side | null {
  if (hasRecord) {
    if (tombstone === 0 || revision >= tombstone) {
      return new Side(true, revision, signature);
    }
    return new Side(false, tombstone, 'del:' + tombstone);
  }
  if (tombstone > 0) {
    return new Side(false, tombstone, 'del:' + tombstone);
  }
  return null;
}

// 选择胜者：ts 大者胜；同 ts 存活优先；再相同比指纹字符串
function pickWinner(left: Side | null, right: Side | null): Side | null {
  if (left === null) {
    return right;
  }
  if (right === null) {
    return left;
  }
  if (left.ts !== right.ts) {
    return left.ts > right.ts ? left : right;
  }
  if (left.alive !== right.alive) {
    return left.alive ? left : right;
  }
  return left.sig >= right.sig ? left : right;
}

// 记录的当前修订号：优先 revisions[key]，缺失时用 max(0, trunc(createdAt))
function recordRevision(sync: SyncMeta, kind: string, id: string, createdAt: number): number {
  const key: string = syncKey(kind, id);
  const value: number | undefined = sync.revisions[key];
  if (value !== undefined) {
    return value;
  }
  return Math.max(0, Number.isFinite(createdAt) ? Math.trunc(createdAt) : 0);
}

// 读取墓碑时间戳（缺失为 0）
function tombstoneOf(sync: SyncMeta, key: string): number {
  const value: number | undefined = sync.tombstones[key];
  return value === undefined ? 0 : value;
}

// 合并一类记录（逐 id 取并集；id 顺序：先左后右，重复取首次出现）
function mergeKind<T extends Object>(
  kind: string,
  leftList: T[],
  rightList: T[],
  leftSync: SyncMeta,
  rightSync: SyncMeta,
  idOf: (item: T) => string,
  createdAtOf: (item: T) => number,
  out: T[],
  revisions: Record<string, number>,
  tombstones: Record<string, number>,
  aliveKeys: Record<string, boolean>,
): void {
  const leftMap: Map<string, T> = new Map<string, T>();
  for (let i = 0; i < leftList.length; i++) {
    const record: T = leftList[i];
    const id: string = idOf(record);
    if (id.length > 0) {
      leftMap.set(id, record);
    }
  }
  const rightMap: Map<string, T> = new Map<string, T>();
  for (let i = 0; i < rightList.length; i++) {
    const record: T = rightList[i];
    const id: string = idOf(record);
    if (id.length > 0) {
      rightMap.set(id, record);
    }
  }
  const seen: Set<string> = new Set<string>();
  const ids: string[] = [];
  for (let i = 0; i < leftList.length; i++) {
    const id: string = idOf(leftList[i]);
    if (id.length > 0 && !seen.has(id)) {
      seen.add(id);
      ids.push(id);
    }
  }
  for (let i = 0; i < rightList.length; i++) {
    const id: string = idOf(rightList[i]);
    if (id.length > 0 && !seen.has(id)) {
      seen.add(id);
      ids.push(id);
    }
  }
  for (let i = 0; i < ids.length; i++) {
    const id: string = ids[i];
    const key: string = syncKey(kind, id);
    const leftRecord: T | undefined = leftMap.get(id);
    const rightRecord: T | undefined = rightMap.get(id);
    const leftRev: number = leftRecord !== undefined ? recordRevision(leftSync, kind, id, createdAtOf(leftRecord)) : -1;
    const rightRev: number = rightRecord !== undefined ? recordRevision(rightSync, kind, id, createdAtOf(rightRecord)) : -1;
    const leftTomb: number = tombstoneOf(leftSync, key);
    const rightTomb: number = tombstoneOf(rightSync, key);
    const leftSide: Side | null = sideCandidate(
      leftRecord !== undefined,
      leftRev,
      leftTomb,
      leftRecord !== undefined ? stableStringify(leftRecord) : '',
    );
    const rightSide: Side | null = sideCandidate(
      rightRecord !== undefined,
      rightRev,
      rightTomb,
      rightRecord !== undefined ? stableStringify(rightRecord) : '',
    );
    if (leftSide !== null) {
      leftSide.side = 0;
    }
    if (rightSide !== null) {
      rightSide.side = 1;
    }
    const winner: Side | null = pickWinner(leftSide, rightSide);
    if (winner === null) {
      continue;
    }
    if (winner.alive) {
      if (winner.side === 0 && leftRecord !== undefined) {
        out.push(leftRecord);
      } else if (winner.side === 1 && rightRecord !== undefined) {
        out.push(rightRecord);
      }
      aliveKeys[key] = true;
      revisions[key] = Math.max(0, leftRev, rightRev);
    } else {
      tombstones[key] = Math.max(leftTomb, rightTomb, winner.ts, 1);
    }
  }
}

// 合并本机状态与云端状态，返回合并后的完整 AppState（保留本机 weather 与 ai.apiKey）。
// 对齐 sync-merge.js mergeSyncStates：base 为本机，incoming 为云端。
export function mergeSyncStates(base: AppState, incoming: AppState): AppState {
  ensureSyncState(base);
  ensureSyncState(incoming);
  const leftSync: SyncMeta = base.sync;
  const rightSync: SyncMeta = incoming.sync;
  const revisions: Record<string, number> = {};
  const tombstones: Record<string, number> = {};
  const aliveKeys: Record<string, boolean> = {};
  const mergedProjects: Project[] = [];
  const mergedEvents: EventItem[] = [];
  const mergedTransactions: Transaction[] = [];
  const mergedNotes: Note[] = [];
  mergeKind<Project>(
    'projects', base.projects, incoming.projects, leftSync, rightSync,
    (item: Project): string => item.id,
    (item: Project): number => item.createdAt,
    mergedProjects, revisions, tombstones, aliveKeys,
  );
  mergeKind<EventItem>(
    'events', base.events, incoming.events, leftSync, rightSync,
    (item: EventItem): string => item.id,
    (item: EventItem): number => item.createdAt,
    mergedEvents, revisions, tombstones, aliveKeys,
  );
  mergeKind<Transaction>(
    'transactions', base.transactions, incoming.transactions, leftSync, rightSync,
    (item: Transaction): string => item.id,
    (item: Transaction): number => item.createdAt,
    mergedTransactions, revisions, tombstones, aliveKeys,
  );
  mergeKind<Note>(
    'notes', base.notes, incoming.notes, leftSync, rightSync,
    (item: Note): string => item.id,
    (item: Note): number => item.createdAt,
    mergedNotes, revisions, tombstones, aliveKeys,
  );
  // 扫两侧墓碑：仍然有效（未被存活记录覆盖、修订号低于墓碑）的保留
  const sources: SyncMeta[] = [leftSync, rightSync];
  for (let s = 0; s < sources.length; s++) {
    const source: SyncMeta = sources[s];
    const keys: string[] = Object.keys(source.tombstones);
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      if (aliveKeys[key] === true) {
        continue;
      }
      const ts: number = source.tombstones[key];
      const revision: number | undefined = revisions[key];
      if (revision !== undefined && revision >= ts) {
        continue;
      }
      const existing: number | undefined = tombstones[key];
      tombstones[key] = Math.max(existing === undefined ? 0 : existing, ts);
    }
  }
  // 设置：settingsUpdatedAt 大者胜；相等时比较稳定指纹
  const leftSettings: Record<string, Object> = syncSettingsRecord(base.settings);
  const rightSettings: Record<string, Object> = syncSettingsRecord(incoming.settings);
  const leftTs: number = leftSync.settingsUpdatedAt > 0 ? leftSync.settingsUpdatedAt : 0;
  const rightTs: number = rightSync.settingsUpdatedAt > 0 ? rightSync.settingsUpdatedAt : 0;
  let chosen: Record<string, Object>;
  if (leftTs > rightTs) {
    chosen = leftSettings;
  } else if (rightTs > leftTs) {
    chosen = rightSettings;
  } else {
    chosen = stableStringify(leftSettings) >= stableStringify(rightSettings) ? leftSettings : rightSettings;
  }
  const settings: Settings = settingsFromSyncRecord(chosen, base.settings);
  return {
    version: 1,
    settings: settings,
    projects: mergedProjects,
    events: mergedEvents,
    transactions: mergedTransactions,
    notes: mergedNotes,
    sync: {
      revisions: revisions,
      tombstones: pruneTombstones(tombstones),
      settingsUpdatedAt: Math.max(0, leftTs, rightTs),
    },
  };
}

/* ---------- 同步载荷与落地 ---------- */

// 构造发给服务端的同步载荷（对齐 sync-merge.js buildSyncedState）
export function buildSyncedState(state: AppState): Record<string, Object> {
  ensureSyncState(state);
  const revisions: Record<string, number> = {};
  const revKeys: string[] = Object.keys(state.sync.revisions);
  for (let i = 0; i < revKeys.length; i++) {
    const key: string = revKeys[i];
    revisions[key] = state.sync.revisions[key];
  }
  const tombstones: Record<string, number> = {};
  const tombKeys: string[] = Object.keys(state.sync.tombstones);
  for (let i = 0; i < tombKeys.length; i++) {
    const key: string = tombKeys[i];
    tombstones[key] = state.sync.tombstones[key];
  }
  const syncRecord: Record<string, Object> = {};
  syncRecord['revisions'] = revisions;
  syncRecord['tombstones'] = tombstones;
  syncRecord['settingsUpdatedAt'] = state.sync.settingsUpdatedAt;
  const out: Record<string, Object> = {};
  out['projects'] = state.projects;
  out['events'] = state.events;
  out['transactions'] = state.transactions;
  out['notes'] = state.notes;
  out['settings'] = syncSettingsRecord(state.settings);
  out['sync'] = syncRecord;
  return out;
}

// 用合并后的云端状态替换本机状态（对齐 sync-merge.js applySyncedState）：
// 可同步设置取云端，weather 与 ai.apiKey 保留本机；记录与同步元数据取云端。
export function applySyncedState(localState: AppState, cloudState: AppState): AppState {
  const next: AppState = {
    version: 1,
    settings: applySyncSettings(localState.settings, cloudState.settings),
    projects: cloudState.projects.slice(),
    events: cloudState.events.slice(),
    transactions: cloudState.transactions.slice(),
    notes: cloudState.notes.slice(),
    sync: copySyncMeta(cloudState.sync),
  };
  ensureSyncState(next);
  return next;
}

/* ---------- 深拷贝（供 Store.update 拍快照与状态复制） ---------- */

function copySyncMeta(sync: SyncMeta): SyncMeta {
  const revisions: Record<string, number> = {};
  const revKeys: string[] = Object.keys(sync.revisions);
  for (let i = 0; i < revKeys.length; i++) {
    revisions[revKeys[i]] = sync.revisions[revKeys[i]];
  }
  const tombstones: Record<string, number> = {};
  const tombKeys: string[] = Object.keys(sync.tombstones);
  for (let i = 0; i < tombKeys.length; i++) {
    tombstones[tombKeys[i]] = sync.tombstones[tombKeys[i]];
  }
  return {
    revisions: revisions,
    tombstones: tombstones,
    settingsUpdatedAt: sync.settingsUpdatedAt,
  };
}

function clonePlace(place: Place | null): Place | null {
  if (place === null) {
    return null;
  }
  return {
    name: place.name,
    latitude: place.latitude,
    longitude: place.longitude,
    auto: place.auto,
  };
}

function cloneAiSettings(ai: AiSettings): AiSettings {
  return {
    baseUrl: ai.baseUrl,
    model: ai.model,
    apiKey: ai.apiKey,
  };
}

function cloneSettings(settings: Settings): Settings {
  return {
    monthlyBudget: settings.monthlyBudget,
    theme: settings.theme,
    defaultReminder: settings.defaultReminder,
    desktopNotify: settings.desktopNotify,
    reminderSound: settings.reminderSound,
    weather: clonePlace(settings.weather),
    ai: cloneAiSettings(settings.ai),
  };
}

function cloneTask(task: Task): Task {
  return {
    id: task.id,
    title: task.title,
    done: task.done,
    completedAt: task.completedAt,
    startDate: task.startDate,
    endDate: task.endDate,
  };
}

function cloneLocation(location: ProjectLocation | null): ProjectLocation | null {
  if (location === null) {
    return null;
  }
  return {
    latitude: location.latitude,
    longitude: location.longitude,
    address: location.address,
    capturedAt: location.capturedAt,
  };
}

function cloneProject(project: Project): Project {
  const tasks: Task[] = [];
  for (let i = 0; i < project.tasks.length; i++) {
    tasks.push(cloneTask(project.tasks[i]));
  }
  return {
    id: project.id,
    name: project.name,
    description: project.description,
    color: project.color,
    status: project.status,
    budget: project.budget,
    startDate: project.startDate,
    endDate: project.endDate,
    tasks: tasks,
    createdAt: project.createdAt,
    location: cloneLocation(project.location),
  };
}

function cloneEvent(event: EventItem): EventItem {
  return {
    id: event.id,
    title: event.title,
    date: event.date,
    start: event.start,
    end: event.end,
    allDay: event.allDay,
    reminder: event.reminder,
    projectId: event.projectId,
    note: event.note,
    done: event.done,
    completedAt: event.completedAt,
    createdAt: event.createdAt,
  };
}

function cloneTransaction(transaction: Transaction): Transaction {
  const attachments: Attachment[] = [];
  const rawAttachments: Attachment[] = transaction.attachments === null || transaction.attachments === undefined
    ? [] : transaction.attachments;
  for (let i = 0; i < rawAttachments.length; i++) {
    attachments.push(cloneAttachment(rawAttachments[i]));
  }
  return {
    id: transaction.id,
    type: transaction.type,
    amount: transaction.amount,
    category: transaction.category,
    date: transaction.date,
    projectId: transaction.projectId,
    tags: transaction.tags.slice(),
    note: transaction.note,
    attachments: attachments,
    createdAt: transaction.createdAt,
  };
}

function cloneAttachment(attachment: Attachment): Attachment {
  return {
    id: attachment.id,
    type: attachment.type,
    name: attachment.name,
    size: attachment.size,
    kind: attachment.kind,
    createdAt: attachment.createdAt,
  };
}

function cloneNote(note: Note): Note {
  const attachments: Attachment[] = [];
  for (let i = 0; i < note.attachments.length; i++) {
    attachments.push(cloneAttachment(note.attachments[i]));
  }
  return {
    id: note.id,
    title: note.title,
    content: note.content,
    collection: note.collection,
    projectId: note.projectId,
    tags: note.tags.slice(),
    attachments: attachments,
    pinned: note.pinned,
    createdAt: note.createdAt,
    updatedAt: note.updatedAt,
  };
}

// 深拷贝整个状态：Store.update 在修改前拍快照，交给 stampStateChanges 做前后对比
export function cloneState(state: AppState): AppState {
  const projects: Project[] = [];
  for (let i = 0; i < state.projects.length; i++) {
    projects.push(cloneProject(state.projects[i]));
  }
  const events: EventItem[] = [];
  for (let i = 0; i < state.events.length; i++) {
    events.push(cloneEvent(state.events[i]));
  }
  const transactions: Transaction[] = [];
  for (let i = 0; i < state.transactions.length; i++) {
    transactions.push(cloneTransaction(state.transactions[i]));
  }
  const notes: Note[] = [];
  for (let i = 0; i < state.notes.length; i++) {
    notes.push(cloneNote(state.notes[i]));
  }
  return {
    version: state.version,
    settings: cloneSettings(state.settings),
    projects: projects,
    events: events,
    transactions: transactions,
    notes: notes,
    sync: copySyncMeta(state.sync),
  };
}
