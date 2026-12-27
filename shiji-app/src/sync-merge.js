// 多端同步的合并规则：记录级修订号 + 墓碑（删除标记），纯函数，浏览器与 Node 共用。
// 合并结果只依赖两侧数据，输入顺序不影响同一时间戳的裁决（按稳定序列化结果比较）。

export const SYNC_KINDS = ['projects', 'events', 'transactions', 'notes'];
export const SYNC_KIND_PREFIX = { projects: 'p', events: 'e', transactions: 't', notes: 'n' };
export const SYNC_SETTINGS_KEYS = [
  'monthlyBudget',
  'theme',
  'defaultReminder',
  'desktopNotify',
  'reminderSound',
];
const MAX_TOMBSTONES = 5000;
const MAX_FILES = 500;

export function stableStringify(value) {
  if (value === null || value === undefined) return 'null';
  if (typeof value !== 'object') {
    const json = JSON.stringify(value);
    return json === undefined ? 'null' : json;
  }
  if (Array.isArray(value)) {
    return `[${value.map((item) => (item === undefined ? 'null' : stableStringify(item))).join(',')}]`;
  }
  const keys = Object.keys(value)
    .filter((key) => value[key] !== undefined)
    .sort();
  return `{${keys.map((key) => `${JSON.stringify(key)}:${stableStringify(value[key])}`).join(',')}}`;
}

export function syncKey(kind, id) {
  return `${SYNC_KIND_PREFIX[kind]}:${id}`;
}

export function syncSettings(settings) {
  const source = settings && typeof settings === 'object' ? settings : {};
  const ai = source.ai && typeof source.ai === 'object' ? source.ai : {};
  const out = {};
  for (const key of SYNC_SETTINGS_KEYS) out[key] = source[key];
  out.ai = {
    baseUrl: typeof ai.baseUrl === 'string' ? ai.baseUrl : '',
    model: typeof ai.model === 'string' ? ai.model : '',
  };
  return out;
}

// 只覆盖可同步的设置；API Key 与天气位置始终保留本机设置。
export function applySyncSettings(localSettings, syncedSettings) {
  const local = localSettings && typeof localSettings === 'object' ? localSettings : {};
  const incoming = syncedSettings && typeof syncedSettings === 'object' ? syncedSettings : {};
  const next = { ...local };
  for (const key of SYNC_SETTINGS_KEYS) {
    if (incoming[key] !== undefined) next[key] = incoming[key];
  }
  if (incoming.ai && typeof incoming.ai === 'object') {
    const localAi = local.ai && typeof local.ai === 'object' ? local.ai : {};
    next.ai = {
      ...localAi,
      baseUrl: typeof incoming.ai.baseUrl === 'string' ? incoming.ai.baseUrl : localAi.baseUrl || '',
      model: typeof incoming.ai.model === 'string' ? incoming.ai.model : localAi.model || '',
      apiKey: typeof localAi.apiKey === 'string' ? localAi.apiKey : '',
    };
  }
  return next;
}

function normalizeTimestampMap(raw, { allowZero = false } = {}) {
  const out = {};
  if (!raw || typeof raw !== 'object') return out;
  for (const [key, value] of Object.entries(raw)) {
    if (typeof key !== 'string' || !key || key.length > 160) continue;
    const number = Number(value);
    if (!Number.isFinite(number) || number < 0 || (!allowZero && number === 0)) continue;
    out[key] = Math.trunc(number);
  }
  return out;
}

export function pruneTombstones(tombstones) {
  const entries = Object.entries(tombstones);
  if (entries.length <= MAX_TOMBSTONES) return tombstones;
  entries.sort((a, b) => b[1] - a[1]);
  return Object.fromEntries(entries.slice(0, MAX_TOMBSTONES));
}

// 给 state 补齐 sync 元数据：缺失的需求修订号用记录 createdAt 兜底，
// 这样两台设备各自导入同一份旧备份时能得到一致的初始修订号。
export function ensureSyncState(state) {
  if (!state || typeof state !== 'object') return state;
  const raw = state.sync && typeof state.sync === 'object' ? state.sync : {};
  const revisions = normalizeTimestampMap(raw.revisions, { allowZero: true });
  let tombstones = normalizeTimestampMap(raw.tombstones);
  for (const kind of SYNC_KINDS) {
    const list = Array.isArray(state[kind]) ? state[kind] : [];
    for (const record of list) {
      if (!record || typeof record.id !== 'string' || !record.id) continue;
      const key = syncKey(kind, record.id);
      if (!Object.hasOwn(revisions, key)) {
        revisions[key] = Math.max(0, Math.trunc(Number(record.createdAt) || 0));
      }
      if (Object.hasOwn(tombstones, key) && tombstones[key] <= revisions[key]) delete tombstones[key];
    }
  }
  tombstones = pruneTombstones(tombstones);
  const settingsUpdatedAt = Math.max(0, Math.trunc(Number(raw.settingsUpdatedAt) || 0));
  state.sync = { revisions, tombstones, settingsUpdatedAt };
  return state;
}

export function recordsFingerprints(state) {
  const out = {};
  for (const kind of SYNC_KINDS) {
    const map = {};
    const list = Array.isArray(state?.[kind]) ? state[kind] : [];
    for (const record of list) {
      if (!record || typeof record.id !== 'string' || !record.id) continue;
      map[record.id] = stableStringify(record);
    }
    out[kind] = map;
  }
  return out;
}

export function captureSyncSnapshot(state) {
  return {
    records: recordsFingerprints(state),
    settings: stableStringify(syncSettings(state?.settings)),
  };
}

// 对比上一次快照：新增/修改的记录刷新修订号，删除的记录写入墓碑，设置变化刷新设置时间。
export function stampStateChanges(state, previous, now = Date.now()) {
  ensureSyncState(state);
  const sync = state.sync;
  const current = recordsFingerprints(state);
  const prevRecords = previous?.records || null;
  for (const kind of SYNC_KINDS) {
    const prefix = SYNC_KIND_PREFIX[kind];
    const prev = prevRecords?.[kind] || null;
    const cur = current[kind];
    for (const id of Object.keys(cur)) {
      const key = `${prefix}:${id}`;
      if (!prev || !Object.hasOwn(prev, id) || prev[id] !== cur[id]) {
        sync.revisions[key] = now;
        if (Object.hasOwn(sync.tombstones, key)) delete sync.tombstones[key];
      } else if (!Object.hasOwn(sync.revisions, key)) {
        sync.revisions[key] = now;
      }
    }
    if (prev) {
      for (const id of Object.keys(prev)) {
        if (Object.hasOwn(cur, id)) continue;
        const key = `${prefix}:${id}`;
        delete sync.revisions[key];
        sync.tombstones[key] = now;
      }
    }
  }
  const settingsSig = stableStringify(syncSettings(state.settings));
  if (previous && previous.settings !== settingsSig) sync.settingsUpdatedAt = now;
  sync.tombstones = pruneTombstones(sync.tombstones);
  return { records: current, settings: settingsSig };
}

function recordRevision(sync, kind, record) {
  const key = syncKey(kind, record.id);
  if (Object.hasOwn(sync.revisions, key)) return sync.revisions[key];
  return Math.max(0, Math.trunc(Number(record.createdAt) || 0));
}

function sideCandidate(record, revision, tombstone) {
  if (record) {
    if (!tombstone || revision >= tombstone) {
      return { alive: true, ts: revision, sig: stableStringify(record), record };
    }
    return { alive: false, ts: tombstone, sig: `del:${tombstone}` };
  }
  if (tombstone) return { alive: false, ts: tombstone, sig: `del:${tombstone}` };
  return null;
}

function pickWinner(left, right) {
  if (!left) return right;
  if (!right) return left;
  if (left.ts !== right.ts) return left.ts > right.ts ? left : right;
  // 同一时间戳：优先保留存活记录；两侧同为存活记录时按稳定序列化结果裁决，保证两端收敛一致。
  if (left.alive !== right.alive) return left.alive ? left : right;
  return left.sig >= right.sig ? left : right;
}

// 合并两份同步状态（云端与客户端），返回同步格式的状态（settings 只含可同步字段）。
export function mergeSyncStates(base, incoming) {
  const left = ensureSyncState(base && typeof base === 'object' ? base : {});
  const right = ensureSyncState(incoming && typeof incoming === 'object' ? incoming : {});
  const merged = { projects: [], events: [], transactions: [], notes: [] };
  const revisions = {};
  const tombstones = {};
  const aliveKeys = new Set();

  for (const kind of SYNC_KINDS) {
    const leftMap = new Map();
    for (const record of Array.isArray(left[kind]) ? left[kind] : []) {
      if (record && typeof record.id === 'string' && record.id) leftMap.set(record.id, record);
    }
    const rightMap = new Map();
    for (const record of Array.isArray(right[kind]) ? right[kind] : []) {
      if (record && typeof record.id === 'string' && record.id) rightMap.set(record.id, record);
    }
    const ids = new Set([...leftMap.keys(), ...rightMap.keys()]);
    for (const id of ids) {
      const key = syncKey(kind, id);
      const lRec = leftMap.get(id) || null;
      const rRec = rightMap.get(id) || null;
      const lRev = lRec ? recordRevision(left.sync, kind, lRec) : -1;
      const rRev = rRec ? recordRevision(right.sync, kind, rRec) : -1;
      const lTomb = left.sync.tombstones[key] || 0;
      const rTomb = right.sync.tombstones[key] || 0;
      const winner = pickWinner(
        sideCandidate(lRec, lRev, lTomb),
        sideCandidate(rRec, rRev, rTomb),
      );
      if (!winner) continue;
      if (winner.alive) {
        merged[kind].push(winner.record);
        aliveKeys.add(key);
        revisions[key] = Math.max(0, lRev, rRev);
      } else {
        tombstones[key] = Math.max(lTomb, rTomb, winner.ts, 1);
      }
    }
  }

  for (const source of [left, right]) {
    for (const [key, ts] of Object.entries(source.sync.tombstones)) {
      if (aliveKeys.has(key)) continue;
      if (revisions[key] !== undefined && revisions[key] >= ts) continue;
      tombstones[key] = Math.max(tombstones[key] || 0, ts);
    }
  }

  const leftSettings = syncSettings(left.settings);
  const rightSettings = syncSettings(right.settings);
  const leftTs = left.sync.settingsUpdatedAt || 0;
  const rightTs = right.sync.settingsUpdatedAt || 0;
  let chosenSettings;
  if (leftTs > rightTs) chosenSettings = leftSettings;
  else if (rightTs > leftTs) chosenSettings = rightSettings;
  else {
    chosenSettings =
      stableStringify(leftSettings) >= stableStringify(rightSettings)
        ? leftSettings
        : rightSettings;
  }

  return {
    projects: merged.projects,
    events: merged.events,
    transactions: merged.transactions,
    notes: merged.notes,
    settings: chosenSettings,
    sync: {
      revisions,
      tombstones: pruneTombstones(tombstones),
      settingsUpdatedAt: Math.max(leftTs, rightTs),
    },
  };
}

function collectAttachmentIds(items, ids) {
  for (const item of Array.isArray(items) ? items : []) {
    for (const attachment of Array.isArray(item?.attachments) ? item.attachments : []) {
      if (attachment && typeof attachment.id === 'string' && attachment.id) {
        ids.add(attachment.id);
      }
    }
  }
}

/** 收集笔记与账目引用的附件 id；也兼容直接传入同步状态对象 { notes, transactions }。 */
export function referencedAttachmentIds(notes, transactions = []) {
  const ids = new Set();
  if (notes && !Array.isArray(notes) && typeof notes === 'object') {
    collectAttachmentIds(notes.notes, ids);
    collectAttachmentIds(notes.transactions, ids);
  } else {
    collectAttachmentIds(notes, ids);
    collectAttachmentIds(transactions, ids);
  }
  return ids;
}

function sanitizeSyncFile(item) {
  if (!item || typeof item !== 'object') return null;
  const id = typeof item.id === 'string' ? item.id.slice(0, 80) : '';
  const data = typeof item.data === 'string' ? item.data : '';
  if (!id || !data || !data.startsWith('data:')) return null;
  return {
    id,
    name: String(item.name ?? '').slice(0, 120) || '未命名文件',
    type: String(item.type ?? 'application/octet-stream').slice(0, 120),
    size: Math.max(0, Math.trunc(Number(item.size) || 0)),
    data,
  };
}

export function normalizeSyncFiles(raw) {
  const out = {};
  if (!raw || typeof raw !== 'object') return out;
  for (const [id, item] of Object.entries(raw)) {
    if (Object.keys(out).length >= MAX_FILES) break;
    const file = sanitizeSyncFile(item && typeof item === 'object' ? { ...item, id: item.id || id } : null);
    if (file) out[file.id] = file;
  }
  return out;
}

// 附件按 id 合并（新推送覆盖旧数据），并裁掉不再被任何笔记或账目引用的附件。
export function mergeSyncFiles(current, incoming, notes, transactions = []) {
  const refs = referencedAttachmentIds(notes, transactions);
  const out = {};
  for (const source of [current, incoming]) {
    if (!source || typeof source !== 'object') continue;
    for (const [id, item] of Object.entries(source)) {
      if (!refs.has(id)) continue;
      const file = sanitizeSyncFile(item && typeof item === 'object' ? { ...item, id: item.id || id } : null);
      if (file) out[id] = file;
    }
  }
  return out;
}

// 客户端上传前构造同步格式状态：去掉 API Key 与天气位置等本机字段。
export function buildSyncedState(state) {
  ensureSyncState(state);
  return {
    projects: Array.isArray(state.projects) ? state.projects : [],
    events: Array.isArray(state.events) ? state.events : [],
    transactions: Array.isArray(state.transactions) ? state.transactions : [],
    notes: Array.isArray(state.notes) ? state.notes : [],
    settings: syncSettings(state.settings),
    sync: {
      revisions: { ...state.sync.revisions },
      tombstones: { ...state.sync.tombstones },
      settingsUpdatedAt: state.sync.settingsUpdatedAt,
    },
  };
}

// 把云端合并结果应用到本机状态：保留本机 API Key、天气位置等本机设置。
export function applySyncedState(localState, cloudState) {
  const cloud = cloudState && typeof cloudState === 'object' ? cloudState : {};
  const local = localState && typeof localState === 'object' ? localState : {};
  const next = {
    version: 1,
    settings: applySyncSettings(local.settings, cloud.settings),
    projects: Array.isArray(cloud.projects) ? cloud.projects : [],
    events: Array.isArray(cloud.events) ? cloud.events : [],
    transactions: Array.isArray(cloud.transactions) ? cloud.transactions : [],
    notes: Array.isArray(cloud.notes) ? cloud.notes : [],
    sync: cloud.sync,
  };
  return ensureSyncState(next);
}
