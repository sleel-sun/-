import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { emptyState, normalizeState } from '../src/model.js';
import {
  applySyncSettings,
  applySyncedState,
  buildSyncedState,
  captureSyncSnapshot,
  mergeSyncFiles,
  mergeSyncStates,
  pruneTombstones,
  referencedAttachmentIds,
  stableStringify,
  stampStateChanges,
  syncSettings,
} from '../src/sync-merge.js';
import {
  SyncError,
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
} from '../src/sync.js';
import { createSyncServer } from '../sync-server.mjs';

const appRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function memoryStorage() {
  const data = new Map();
  return {
    getItem: (key) => (data.has(key) ? data.get(key) : null),
    setItem: (key, value) => data.set(key, String(value)),
    removeItem: (key) => data.delete(key),
  };
}

function record(id, extra = {}) {
  return { id, title: `条目 ${id}`, createdAt: 1, updatedAt: 1, ...extra };
}

function syncedState(overrides = {}) {
  return {
    projects: [],
    events: [],
    transactions: [],
    notes: [],
    settings: {
      monthlyBudget: 5000,
      theme: 'light',
      defaultReminder: '15m',
      desktopNotify: false,
      reminderSound: true,
    },
    sync: { revisions: {}, tombstones: {}, settingsUpdatedAt: 0 },
    ...overrides,
  };
}

test('同步设置只包含可同步字段，本机 AI 与天气设置被保留', () => {
  const local = {
    monthlyBudget: 5000,
    theme: 'dark',
    defaultReminder: '15m',
    desktopNotify: true,
    reminderSound: false,
    ai: { baseUrl: 'https://api.example.com', model: 'demo', apiKey: 'sk-local-secret' },
    weather: { name: '杭州市', latitude: 30.27, longitude: 120.15 },
  };
  const synced = syncSettings(local);
  assert.deepEqual(Object.keys(synced).sort(), [
    'ai',
    'defaultReminder',
    'desktopNotify',
    'monthlyBudget',
    'reminderSound',
    'theme',
  ]);
  assert.deepEqual(synced.ai, { baseUrl: 'https://api.example.com', model: 'demo' });
  assert.equal(JSON.stringify(synced).includes('sk-local-secret'), false);
  assert.equal(synced.weather, undefined);

  const merged = applySyncSettings(local, { ...synced, theme: 'light', monthlyBudget: 8888 });
  assert.equal(merged.theme, 'light');
  assert.equal(merged.monthlyBudget, 8888);
  assert.equal(merged.ai.apiKey, 'sk-local-secret');
  assert.equal(merged.ai.model, 'demo');
  assert.equal(merged.weather.name, '杭州市');
});

test('stampStateChanges 为新增与修改打修订号，为删除写墓碑', () => {
  const state = emptyState({ monthlyBudget: 1000, theme: 'light' });
  state.events = [record('a', { updatedAt: 1 }), record('b', { updatedAt: 1 })];
  ensureSync(state);
  let snapshot = captureSyncSnapshot(state);
  stampStateChanges(state, snapshot, 1000);
  snapshot = captureSyncSnapshot(state);

  state.events = [record('a', { updatedAt: 2 }), record('c', { updatedAt: 2 })];
  stampStateChanges(state, snapshot, 2000);

  assert.equal(state.sync.revisions['e:a'], 2000, '修改后修订号更新');
  assert.equal(state.sync.revisions['e:c'], 2000, '新增记录写入修订号');
  assert.equal(state.sync.revisions['e:b'], undefined, '删除记录移除修订号');
  assert.equal(state.sync.tombstones['e:b'], 2000, '删除写入墓碑');

  const before = state.sync.settingsUpdatedAt;
  const beforeBudget = captureSyncSnapshot(state);
  state.settings.monthlyBudget = 2000;
  stampStateChanges(state, beforeBudget, 3000);
  assert.equal(state.sync.settingsUpdatedAt, 3000);
  assert.ok(state.sync.settingsUpdatedAt > before);
});

test('mergeSyncStates 合并两端记录、保留较新修改、同步删除且保持交换律', () => {
  const a = syncedState({
    events: [record('shared', { updatedAt: 5 }), record('only-a')],
    sync: { revisions: { 'e:shared': 500, 'e:only-a': 500 }, tombstones: {}, settingsUpdatedAt: 100 },
  });
  const b = syncedState({
    events: [record('shared', { updatedAt: 9 }), record('only-b')],
    sync: { revisions: { 'e:shared': 900, 'e:only-b': 900 }, tombstones: {}, settingsUpdatedAt: 200 },
  });
  const ab = mergeSyncStates(a, b);
  const ba = mergeSyncStates(b, a);
  const canonical = (state) => {
    const out = { ...state, events: [...state.events].sort((x, y) => (x.id < y.id ? -1 : 1)) };
    return stableStringify(out);
  };
  assert.equal(canonical(ab), canonical(ba), '两端合并结果一致');
  const ids = ab.events.map((item) => item.id).sort();
  assert.deepEqual(ids, ['only-a', 'only-b', 'shared']);
  assert.equal(ab.events.find((item) => item.id === 'shared').updatedAt, 9);
  assert.equal(ab.settings.monthlyBudget, 5000);
  assert.equal(ab.sync.settingsUpdatedAt, 200);

  // 一端删除较旧记录后，墓碑应阻止另一端的旧副本复活，其余记录保留。
  const bDeleted = syncedState({
    events: [record('shared', { updatedAt: 9 }), record('only-b')],
    sync: {
      revisions: { 'e:shared': 900, 'e:only-b': 900 },
      tombstones: { 'e:only-a': 1500 },
      settingsUpdatedAt: 200,
    },
  });
  const merged = mergeSyncStates(a, bDeleted);
  assert.deepEqual(
    merged.events.map((item) => item.id).sort(),
    ['only-b', 'shared'],
  );
  assert.deepEqual(merged.sync.tombstones, { 'e:only-a': 1500 });
});

test('合并是幂等的，且删除后的记录不会在再次合并时复活', () => {
  const a = syncedState({
    notes: [record('n1'), record('n2')],
    sync: { revisions: { 'n:n1': 400, 'n:n2': 400 }, tombstones: {}, settingsUpdatedAt: 0 },
  });
  const b = syncedState({
    notes: [record('n1')],
    sync: { revisions: { 'n:n1': 900 }, tombstones: { 'n:n2': 900 }, settingsUpdatedAt: 0 },
  });
  const once = mergeSyncStates(a, b);
  const twice = mergeSyncStates(once, b);
  assert.equal(stableStringify(once), stableStringify(twice));
  assert.deepEqual(once.notes.map((item) => item.id), ['n1']);
  assert.equal(once.sync.tombstones['n:n2'], 900);
});

test('pruneTombstones 只保留最新 5000 条墓碑', () => {
  const tombstones = {};
  for (let i = 0; i < 5005; i += 1) tombstones[`e:${i}`] = i + 1;
  const pruned = pruneTombstones(tombstones);
  assert.equal(Object.keys(pruned).length, 5000);
  assert.equal(pruned['e:0'], undefined);
  assert.equal(pruned['e:5004'], 5005);
});

test('buildSyncedState 与 applySyncedState 保留本机密钥并去掉本机专属设置', () => {
  const local = normalizeState({
    settings: {
      monthlyBudget: 4000,
      theme: 'dark',
      defaultReminder: '30m',
      desktopNotify: true,
      reminderSound: false,
      ai: { baseUrl: 'http://127.0.0.1:11434/v1', model: 'qwen', apiKey: 'sk-local' },
      weather: { name: '北京市', latitude: 39.9, longitude: 116.4 },
    },
    projects: [],
    events: [],
    transactions: [],
    notes: [],
  });
  const built = buildSyncedState(local);
  assert.equal(built.ai, undefined);
  assert.equal(built.weather, undefined);
  assert.equal(JSON.stringify(built).includes('sk-local'), false);

  const cloud = {
    ...built,
    settings: { ...built.settings, theme: 'light', monthlyBudget: 6666 },
  };
  const applied = applySyncedState(local, cloud);
  assert.equal(applied.settings.theme, 'light');
  assert.equal(applied.settings.monthlyBudget, 6666);
  assert.equal(applied.settings.ai.apiKey, 'sk-local');
  assert.equal(applied.settings.weather.name, '北京市');
});

test('附件合并按笔记引用裁剪并保留缺失记录', () => {
  const notes = [
    {
      id: 'n1',
      attachments: [
        { id: 'att-1', name: 'a.png' },
        { id: 'att-missing', name: 'b.png' },
      ],
    },
  ];
  assert.deepEqual([...referencedAttachmentIds(notes)].sort(), ['att-1', 'att-missing']);
  const file = (id, data) => ({ id, name: `${id}.bin`, type: 'application/octet-stream', size: data.length, data });
  const merged = mergeSyncFiles(
    { 'att-1': file('att-1', 'data:image/png;base64,AAA'), stale: file('stale', 'data:text/plain;base64,QQ==') },
    { 'att-1': file('att-1', 'data:image/png;base64,BBB'), 'att-new': file('att-new', 'data:text/plain;base64,Qg==') },
    [{ id: 'n1', attachments: [{ id: 'att-new' }] }, { id: 'n2', attachments: [{ id: 'att-1' }] }],
  );
  assert.equal(merged['att-1'].data, 'data:image/png;base64,BBB');
  assert.equal(merged['att-new'].data, 'data:text/plain;base64,Qg==');
  assert.equal(merged.stale, undefined);
});

test('附件引用同时包含账目附件，并兼容状态对象参数', () => {
  const notes = [{ id: 'n1', attachments: [{ id: 'att-note' }] }];
  const transactions = [{ id: 't1', attachments: [{ id: 'att-tx' }] }];
  assert.deepEqual([...referencedAttachmentIds(notes, transactions)].sort(), ['att-note', 'att-tx']);
  assert.deepEqual([...referencedAttachmentIds({ notes, transactions })].sort(), ['att-note', 'att-tx']);

  const file = (id, data) => ({ id, name: `${id}.bin`, type: 'application/octet-stream', size: data.length, data });
  const merged = mergeSyncFiles(
    { orphan: file('orphan', 'data:text/plain;base64,QQ==') },
    {
      'att-tx': file('att-tx', 'data:application/pdf;base64,AAA'),
      'att-note': file('att-note', 'data:image/png;base64,BBB'),
    },
    notes,
    transactions,
  );
  assert.deepEqual(Object.keys(merged).sort(), ['att-note', 'att-tx']);
  assert.equal(merged.orphan, undefined);
});

test('账号输入校验与本机会话存取', () => {
  assert.equal(validateAccountInput('a', '12345678').ok, false);
  assert.equal(validateAccountInput('小码酱', '12345678').ok, true);
  assert.equal(validateAccountInput('小码酱', '1234').ok, false);
  assert.equal(normalizeServerUrl(''), '');
  assert.equal(normalizeServerUrl('http://192.168.1.8:8787/'), 'http://192.168.1.8:8787');
  assert.equal(normalizeServerUrl('ftp://x'), null);
  assert.equal(resolveSyncBase('', { protocol: 'http:', origin: 'http://127.0.0.1:4198' }), 'http://127.0.0.1:4198');
  assert.equal(resolveSyncBase('', { protocol: 'file:', origin: 'null' }), '');
  assert.equal(resolveSyncBase('https://sync.example.com', { protocol: 'http:', origin: 'http://127.0.0.1' }), 'https://sync.example.com');
  assert.equal(resolveSyncBase('ftp://x', { protocol: 'http:', origin: 'http://127.0.0.1' }), null);

  const storage = memoryStorage();
  assert.deepEqual(loadSyncSession(storage), defaultSyncSession());
  saveSyncSession({ ...defaultSyncSession(), serverUrl: 'http://127.0.0.1:1', token: 't', username: '用户' }, storage);
  assert.equal(loadSyncSession(storage).username, '用户');
  clearSyncSession(storage);
  assert.equal(loadSyncSession(storage).token, '');
  assert.deepEqual(normalizeSyncSession({ token: 'x', username: '用户', version: 3 }).version, 3);
});

test('同步服务：注册、登录、合并、删除、退出与静态资源', async (t) => {
  const dataDir = await mkdtemp(path.join(tmpdir(), 'shiji-sync-test-'));
  const server = createSyncServer({ dataDir, rootDir: appRoot });
  const { port } = await server.listen(0, '127.0.0.1');
  const base = `http://127.0.0.1:${port}`;
  t.after(async () => {
    await server.close();
    await rm(dataDir, { recursive: true, force: true });
  });

  const rejected = async (promise) => {
    try {
      await promise;
    } catch (error) {
      return error;
    }
    assert.fail('请求应当失败');
  };

  const bad = await rejected(loginAccount(base, 'nobody', 'wrong-password'));
  assert.ok(bad instanceof SyncError);
  assert.equal(bad.status, 401);
  assert.equal(bad.message, '用户名或密码不正确。');

  const registered = await registerAccount(base, '小码酱', 'password-123');
  assert.equal(registered.user.username, '小码酱');
  assert.ok(registered.token);

  const dup = await rejected(registerAccount(base, '小码酱', 'password-456'));
  assert.equal(dup.status, 409);
  assert.equal(dup.code, 'user_exists');

  const loggedIn = await loginAccount(base, '小码酱', 'password-123');
  assert.ok(loggedIn.token);

  const empty = await fetchCloudState(base, loggedIn.token);
  assert.equal(empty.version, 0);
  assert.equal(empty.state, null);

  const event = (id, title) => ({ id, title, date: '2026-12-21', start: '09:00', end: '10:00' });
  const validState = (state) => normalizeState(state);
  const clientA = buildSyncedState(
    validState({
      events: [event('a1', '日程 A1'), event('a2', '日程 A2')],
      sync: { revisions: { 'e:a1': 1000, 'e:a2': 1000 }, tombstones: {}, settingsUpdatedAt: 1000 },
    }),
  );
  const first = await pushCloudState(base, loggedIn.token, { state: clientA, files: {} });
  assert.equal(first.version, 1);
  assert.deepEqual(first.state.events.map((item) => item.id).sort(), ['a1', 'a2']);

  // 另一台设备删除 a2 并新增 b1，合并结果应保留 a1、b1 且带上 a2 的墓碑。
  const clientB = buildSyncedState(
    validState({
      events: [event('a1', '日程 A1'), event('b1', '日程 B1')],
      sync: {
        revisions: { 'e:a1': 1000, 'e:b1': 2000 },
        tombstones: { 'e:a2': 2000 },
        settingsUpdatedAt: 1000,
      },
    }),
  );
  const merged = mergeSyncStates(first, clientB);
  const second = await pushCloudState(base, loggedIn.token, { state: merged, files: {} });
  assert.equal(second.version, 2);
  assert.deepEqual(second.state.events.map((item) => item.id).sort(), ['a1', 'b1']);
  assert.equal(second.state.sync.tombstones['e:a2'], 2000);

  const fetched = await fetchCloudState(base, loggedIn.token);
  assert.equal(fetched.version, 2);
  assert.deepEqual(fetched.state.events.map((item) => item.id).sort(), ['a1', 'b1']);

  // 附件文件随状态存取，且只保留被笔记引用的文件。
  const withFile = buildSyncedState(
    validState({
      notes: [
        {
          id: 'n1',
          title: '笔记',
          content: '含附件',
          attachments: [{ id: 'att-1', name: 'a.png', type: 'image/png', size: 12 }],
        },
      ],
      transactions: [
        {
          id: 't1',
          type: 'expense',
          amount: 12,
          category: '交通',
          date: '2026-12-01',
          note: '打车',
          attachments: [{ id: 'att-tx', name: '发票.pdf', type: 'application/pdf', size: 10 }],
        },
      ],
      sync: { revisions: { 'n:n1': 3000 }, tombstones: {}, settingsUpdatedAt: 1000 },
    }),
  );
  const syncFile = (id, data) => ({ id, name: `${id}.bin`, type: 'application/octet-stream', size: data.length, data });
  const third = await pushCloudState(base, loggedIn.token, {
    state: withFile,
    files: {
      'att-1': syncFile('att-1', 'data:image/png;base64,AAA'),
      'att-tx': syncFile('att-tx', 'data:application/pdf;base64,AAA'),
      orphan: syncFile('orphan', 'data:text/plain;base64,Qg=='),
    },
  });
  assert.equal(third.version, 3);
  assert.equal(third.files['att-1'].data, 'data:image/png;base64,AAA');
  assert.equal(third.files['att-tx'].data, 'data:application/pdf;base64,AAA');
  assert.equal(third.files.orphan, undefined);
  assert.equal(third.state.notes.length, 1);

  // 无变化推送不增加版本号。
  const same = await pushCloudState(base, loggedIn.token, { state: third.state, files: third.files });
  assert.equal(same.version, 3);

  await logoutAccount(base, loggedIn.token);
  const revoked = await rejected(fetchCloudState(base, loggedIn.token));
  assert.equal(revoked.status, 401);
  assert.equal(describeSyncError(new SyncError('会话已失效。')), '会话已失效。');

  const page = await fetch(`${base}/index.html`);
  assert.equal(page.status, 200);
  assert.ok((await page.text()).includes('<!doctype html>'));
  const brandFont = await fetch(`${base}/assets/fonts/shiji-serif-600.woff2`);
  assert.equal(brandFont.status, 200);
  assert.equal(brandFont.headers.get('content-type'), 'font/woff2');
  const maskable = await fetch(`${base}/icon-maskable.svg`);
  assert.equal(maskable.status, 200);
  assert.equal(maskable.headers.get('content-type'), 'image/svg+xml');
  const touchIcon = await fetch(`${base}/apple-touch-icon.png`);
  assert.equal(touchIcon.status, 200);
  assert.equal(touchIcon.headers.get('content-type'), 'image/png');
  const traversal = await fetch(`${base}/src/..%2F..%2Fpackage.json`);
  assert.ok(traversal.status === 404 || traversal.status === 400);
  const unknownApi = await fetch(`${base}/api/nope`);
  assert.equal(unknownApi.status, 404);
  const health = await fetch(`${base}/api/health`);
  assert.equal(health.status, 200);
  const healthBody = await health.json();
  assert.equal(healthBody.ok, true);
  assert.equal(healthBody.name, 'shiji-sync');
});

function ensureSync(state) {
  if (!state.sync) state.sync = { revisions: {}, tombstones: {}, settingsUpdatedAt: 0 };
  return state;
}
