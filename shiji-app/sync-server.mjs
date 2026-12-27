#!/usr/bin/env node
// 时迹同步服务：零依赖 Node 服务，提供静态应用 + 账号注册登录 + 多端数据合并同步。
// 启动：PORT=8787 SYNC_DATA_DIR=./sync-data node sync-server.mjs
// 数据保存在 SYNC_DATA_DIR（默认 ./sync-data）：users.json、sessions.json、cloud/<hash>.json。

import http from 'node:http';
import path from 'node:path';
import { createHash, randomBytes, scrypt as scryptCallback, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { normalizeState } from './src/model.js';
import {
  buildSyncedState,
  mergeSyncFiles,
  mergeSyncStates,
  normalizeSyncFiles,
  stableStringify,
} from './src/sync-merge.js';

const scrypt = promisify(scryptCallback);
const rootDir = path.resolve(fileURLToPath(new URL('.', import.meta.url)));

export const USERNAME_PATTERN = /^[\p{L}\p{N}_-]{2,24}$/u;
export const PASSWORD_MIN = 8;
export const PASSWORD_MAX = 128;
export const TOKEN_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const MAX_SESSIONS_PER_USER = 20;
const SYNC_BODY_LIMIT = 64 * 1024 * 1024;
const JSON_BODY_LIMIT = 1024 * 1024;
const AUTH_WINDOW_MS = 5 * 60 * 1000;
const LOGIN_FAIL_LIMIT = 10;
const SCRYPT_OPTIONS = { N: 16384, r: 8, p: 1 };

const BASE_HEADERS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'content-type, authorization',
  'access-control-allow-methods': 'GET, POST, OPTIONS',
  'access-control-max-age': '600',
};

const STATIC_FILES = new Map([
  ['/index.html', 'index.html'],
  ['/styles.css', 'styles.css'],
  ['/sw.js', 'sw.js'],
  ['/icon.svg', 'icon.svg'],
  ['/icon-maskable.svg', 'icon-maskable.svg'],
  ['/apple-touch-icon.png', 'apple-touch-icon.png'],
  ['/assets/fonts/shiji-serif-600.woff2', 'assets/fonts/shiji-serif-600.woff2'],
  ['/assets/sounds/shiji-reminder.wav', 'assets/sounds/shiji-reminder.wav'],
  ['/manifest.webmanifest', 'manifest.webmanifest'],
]);
const STATIC_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.woff2': 'font/woff2',
  '.wav': 'audio/wav',
};

function hashText(text) {
  return createHash('sha256').update(text).digest('hex');
}

function passwordFail() {
  return Object.assign(new Error('bad request'), { status: 400 });
}

function readJsonBody(req, limit) {
  return new Promise((resolve, reject) => {
    let size = 0;
    let exceeded = false;
    const chunks = [];
    req.on('data', (chunk) => {
      if (exceeded) return;
      size += chunk.length;
      if (size > limit) {
        exceeded = true;
        chunks.length = 0;
        reject(Object.assign(new Error('请求内容过大。'), { status: 413 }));
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (exceeded) return;
      if (!chunks.length) {
        resolve({});
        return;
      }
      try {
        const parsed = JSON.parse(Buffer.concat(chunks).toString('utf8'));
        resolve(parsed && typeof parsed === 'object' ? parsed : {});
      } catch {
        reject(passwordFail());
      }
    });
    req.on('error', (error) => reject(error));
  });
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    ...BASE_HEADERS,
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    'content-length': Buffer.byteLength(body),
  });
  res.end(body);
}

function sendError(res, status, message, code = '') {
  sendJson(res, status, code ? { error: message, code } : { error: message });
}

export function createSyncServer(options = {}) {
  const dataDir = path.resolve(options.dataDir || path.join(rootDir, 'sync-data'));
  const staticRoot = path.resolve(options.rootDir || rootDir);
  const logger = options.logger || console;
  const usersFile = path.join(dataDir, 'users.json');
  const sessionsFile = path.join(dataDir, 'sessions.json');
  const cloudDir = path.join(dataDir, 'cloud');

  const store = {
    loaded: false,
    users: new Map(),
    sessions: new Map(),
    clouds: new Map(),
  };
  let loading = null;
  let lock = Promise.resolve();

  const exclusive = (fn) => {
    const run = lock.then(fn, fn);
    lock = run.then(
      () => undefined,
      () => undefined,
    );
    return run;
  };

  async function readJsonFile(file, fallback) {
    try {
      const raw = await readFile(file, 'utf8');
      const parsed = JSON.parse(raw);
      return parsed && typeof parsed === 'object' ? parsed : fallback;
    } catch (error) {
      if (error?.code !== 'ENOENT') {
        logger?.warn?.(`[sync] 读取 ${path.basename(file)} 失败，按空数据继续：${error.message}`);
      }
      return fallback;
    }
  }

  async function writeJsonFile(file, data) {
    await mkdir(path.dirname(file), { recursive: true });
    const tmp = `${file}.${process.pid}.${Date.now()}.${Math.random().toString(16).slice(2)}.tmp`;
    await writeFile(tmp, JSON.stringify(data));
    await rename(tmp, file);
  }

  async function ensureLoaded() {
    if (store.loaded) return;
    if (!loading) {
      loading = (async () => {
        await mkdir(cloudDir, { recursive: true });
        const users = await readJsonFile(usersFile, {});
        const sessions = await readJsonFile(sessionsFile, {});
        store.users = new Map(Object.entries(users.users || {}));
        store.sessions = new Map(Object.entries(sessions.sessions || {}));
        store.loaded = true;
      })();
    }
    await loading;
  }

  const persistUsers = () =>
    writeJsonFile(usersFile, { users: Object.fromEntries(store.users) });
  const persistSessions = () =>
    writeJsonFile(sessionsFile, { sessions: Object.fromEntries(store.sessions) });

  function cloudFile(lower) {
    return path.join(cloudDir, `${hashText(lower).slice(0, 32)}.json`);
  }

  async function getCloud(lower) {
    if (store.clouds.has(lower)) return store.clouds.get(lower);
    const parsed = await readJsonFile(cloudFile(lower), null);
    const cloud = parsed && parsed.state && typeof parsed.state === 'object' ? parsed : null;
    store.clouds.set(lower, cloud);
    return cloud;
  }

  async function setCloud(lower, cloud) {
    store.clouds.set(lower, cloud);
    await writeJsonFile(cloudFile(lower), cloud);
  }

  async function issueToken(lower) {
    const now = Date.now();
    for (const [key, session] of store.sessions) {
      if (!session || session.expiresAt <= now) store.sessions.delete(key);
    }
    const mine = [...store.sessions.entries()]
      .filter(([, session]) => session.user === lower)
      .sort((a, b) => (a[1].createdAt || 0) - (b[1].createdAt || 0));
    while (mine.length >= MAX_SESSIONS_PER_USER) {
      const [oldestKey] = mine.shift();
      store.sessions.delete(oldestKey);
    }
    const token = randomBytes(32).toString('hex');
    store.sessions.set(hashText(token), {
      user: lower,
      createdAt: now,
      expiresAt: now + TOKEN_TTL_MS,
    });
    await persistSessions();
    return token;
  }

  async function derivePassword(password, saltHex) {
    const derived = await scrypt(password, Buffer.from(saltHex, 'hex'), 64, SCRYPT_OPTIONS);
    return derived;
  }

  async function createUser(username, password) {
    const saltHex = randomBytes(16).toString('hex');
    const derived = await derivePassword(password, saltHex);
    return { username, salt: saltHex, hash: derived.toString('hex'), createdAt: new Date().toISOString() };
  }

  async function verifyPassword(password, user) {
    const saltHex = user?.salt || '00'.repeat(16);
    const expected = Buffer.from(user?.hash || '00'.repeat(64), 'hex');
    try {
      const derived = await scrypt(password, Buffer.from(saltHex, 'hex'), expected.length || 64, SCRYPT_OPTIONS);
      return Boolean(user) && derived.length === expected.length && timingSafeEqual(derived, expected);
    } catch {
      return false;
    }
  }

  const authFails = new Map();

  function failKey(req, lower) {
    return `${req.socket?.remoteAddress || ''}|${lower}`;
  }

  function lockedOut(key) {
    const item = authFails.get(key);
    if (!item) return false;
    if (item.resetAt <= Date.now()) {
      authFails.delete(key);
      return false;
    }
    return item.fails >= LOGIN_FAIL_LIMIT;
  }

  function recordFail(key) {
    const now = Date.now();
    if (authFails.size > 5000) {
      for (const [k, item] of authFails) if (item.resetAt <= now) authFails.delete(k);
    }
    const item = authFails.get(key);
    if (!item || item.resetAt <= now) authFails.set(key, { fails: 1, resetAt: now + AUTH_WINDOW_MS });
    else item.fails += 1;
  }

  async function authenticate(req, res) {
    const header = String(req.headers.authorization || '').trim();
    const match = /^Bearer ([a-fA-F0-9]{64})$/.exec(header);
    if (!match) {
      sendError(res, 401, '请先登录账号。', 'unauthorized');
      return null;
    }
    const tokenHash = hashText(match[1].toLowerCase());
    const session = store.sessions.get(tokenHash);
    if (!session) {
      sendError(res, 401, '登录已失效，请重新登录。', 'unauthorized');
      return null;
    }
    if (session.expiresAt <= Date.now()) {
      store.sessions.delete(tokenHash);
      await persistSessions();
      sendError(res, 401, '登录已失效，请重新登录。', 'unauthorized');
      return null;
    }
    const user = store.users.get(session.user);
    if (!user) {
      sendError(res, 401, '登录已失效，请重新登录。', 'unauthorized');
      return null;
    }
    return { lower: session.user, user, tokenHash };
  }

  async function handleRegister(req, res) {
    const body = await readJsonBody(req, JSON_BODY_LIMIT);
    const username = String(body.username ?? '').trim();
    const password = String(body.password ?? '');
    if (!USERNAME_PATTERN.test(username)) {
      sendError(res, 400, '用户名需为 2–24 位中文、字母、数字、下划线或短横线。', 'invalid_username');
      return;
    }
    if (password.length < PASSWORD_MIN || password.length > PASSWORD_MAX) {
      sendError(res, 400, `密码长度需为 ${PASSWORD_MIN}–${PASSWORD_MAX} 位。`, 'invalid_password');
      return;
    }
    await exclusive(async () => {
      const lower = username.toLowerCase();
      if (store.users.has(lower)) {
        sendError(res, 409, '该用户名已被注册。', 'user_exists');
        return;
      }
      const user = await createUser(username, password);
      store.users.set(lower, user);
      await persistUsers();
      const token = await issueToken(lower);
      sendJson(res, 201, { token, user: { username: user.username, createdAt: user.createdAt } });
    });
  }

  async function handleLogin(req, res) {
    const body = await readJsonBody(req, JSON_BODY_LIMIT);
    const username = String(body.username ?? '').trim();
    const password = String(body.password ?? '');
    const lower = username.toLowerCase();
    const key = failKey(req, lower);
    if (lockedOut(key)) {
      sendError(res, 429, '尝试次数过多，请 5 分钟后再试。', 'too_many_attempts');
      return;
    }
    await exclusive(async () => {
      const user = store.users.get(lower) || null;
      const ok = password.length <= PASSWORD_MAX + 64
        ? await verifyPassword(password, user)
        : false;
      if (!ok) {
        recordFail(key);
        sendError(res, 401, '用户名或密码不正确。', 'bad_credentials');
        return;
      }
      authFails.delete(key);
      const token = await issueToken(lower);
      sendJson(res, 200, { token, user: { username: user.username, createdAt: user.createdAt } });
    });
  }

  async function handleLogout(req, res) {
    await exclusive(async () => {
      const auth = await authenticate(req, res);
      if (!auth) return;
      store.sessions.delete(auth.tokenHash);
      await persistSessions();
      sendJson(res, 200, { ok: true });
    });
  }

  async function handleMe(req, res) {
    await exclusive(async () => {
      const auth = await authenticate(req, res);
      if (!auth) return;
      const cloud = await getCloud(auth.lower);
      sendJson(res, 200, {
        user: { username: auth.user.username, createdAt: auth.user.createdAt },
        version: cloud?.version || 0,
        updatedAt: cloud?.updatedAt || null,
      });
    });
  }

  async function handleSyncGet(req, res) {
    await exclusive(async () => {
      const auth = await authenticate(req, res);
      if (!auth) return;
      const cloud = await getCloud(auth.lower);
      if (!cloud) {
        sendJson(res, 200, { version: 0, updatedAt: null, state: null, files: {} });
        return;
      }
      sendJson(res, 200, {
        version: cloud.version || 0,
        updatedAt: cloud.updatedAt || null,
        state: cloud.state,
        files: cloud.files || {},
      });
    });
  }

  async function handleSyncPush(req, res) {
    const body = await readJsonBody(req, SYNC_BODY_LIMIT);
    await exclusive(async () => {
      const auth = await authenticate(req, res);
      if (!auth) return;
      if (!body.state || typeof body.state !== 'object') {
        sendError(res, 400, '缺少同步数据。', 'invalid_state');
        return;
      }
      let incomingState;
      try {
        incomingState = buildSyncedState(normalizeState(body.state));
      } catch {
        sendError(res, 400, '同步数据格式不正确。', 'invalid_state');
        return;
      }
      const incomingFiles = normalizeSyncFiles(body.files);
      const existing = await getCloud(auth.lower);
      const mergedState = existing?.state
        ? mergeSyncStates(existing.state, incomingState)
        : incomingState;
      const mergedFiles = mergeSyncFiles(
        existing?.files || {},
        incomingFiles,
        mergedState.notes,
        mergedState.transactions,
      );
      const digest = (stateValue, filesValue) =>
        createHash('sha256')
          .update(stableStringify(stateValue))
          .update(stableStringify(filesValue))
          .digest('hex');
      const before = existing ? digest(existing.state || null, existing.files || {}) : '';
      const after = digest(mergedState, mergedFiles);
      const changed = !existing || before !== after;
      let cloud = existing;
      if (changed) {
        cloud = {
          username: auth.lower,
          version: existing ? (existing.version || 0) + 1 : 1,
          updatedAt: new Date().toISOString(),
          state: mergedState,
          files: mergedFiles,
        };
        await setCloud(auth.lower, cloud);
      }
      sendJson(res, 200, {
        version: cloud.version || 0,
        updatedAt: cloud.updatedAt || null,
        state: cloud.state,
        files: cloud.files || {},
      });
    });
  }

  function resolveStatic(pathname) {
    let rel = null;
    if (pathname === '/') rel = 'index.html';
    else if (STATIC_FILES.has(pathname)) rel = STATIC_FILES.get(pathname);
    else {
      const match = /^\/src\/([A-Za-z0-9_.-]+\.js)$/.exec(pathname);
      if (match && !match[1].includes('..')) rel = `src/${match[1]}`;
    }
    if (!rel) return null;
    const file = path.resolve(staticRoot, rel);
    if (!file.startsWith(staticRoot + path.sep)) return null;
    return { file, type: STATIC_TYPES[path.extname(file)] || 'application/octet-stream' };
  }

  async function serveStatic(req, res, pathname) {
    if (req.method !== 'GET' && req.method !== 'HEAD') return false;
    const found = resolveStatic(pathname);
    if (!found) return false;
    let data;
    try {
      data = await readFile(found.file);
    } catch {
      return false;
    }
    res.writeHead(200, {
      ...BASE_HEADERS,
      'content-type': found.type,
      'cache-control': 'no-cache',
      'service-worker-allowed': '/',
      'content-length': data.length,
    });
    res.end(req.method === 'HEAD' ? undefined : data);
    return true;
  }

  const apiRoutes = new Map([
    ['POST /api/auth/register', handleRegister],
    ['POST /api/auth/login', handleLogin],
    ['POST /api/auth/logout', handleLogout],
    ['GET /api/auth/me', handleMe],
    ['GET /api/sync', handleSyncGet],
    ['POST /api/sync', handleSyncPush],
    [
      'GET /api/health',
      (req, res) => sendJson(res, 200, { ok: true, name: 'shiji-sync', version: 1 }),
    ],
  ]);

  async function handleRequest(req, res) {
    try {
      const url = new URL(req.url || '/', 'http://localhost');
      const pathname = url.pathname;
      if (req.method === 'OPTIONS') {
        res.writeHead(204, BASE_HEADERS);
        res.end();
        return;
      }
      if (pathname === '/api' || pathname.startsWith('/api/')) {
        await ensureLoaded();
        const handler = apiRoutes.get(`${req.method} ${pathname}`);
        if (!handler) {
          sendError(res, 404, '接口不存在。', 'not_found');
          return;
        }
        await handler(req, res);
        return;
      }
      if (await serveStatic(req, res, pathname)) return;
      res.writeHead(404, { ...BASE_HEADERS, 'content-type': 'text/plain; charset=utf-8' });
      res.end('Not Found');
    } catch (error) {
      const status = Number(error?.status) || 500;
      if (status === 500) logger?.error?.('[sync] 请求处理失败：', error);
      if (!res.headersSent) {
        sendError(
          res,
          status,
          status === 500 ? '服务器内部错误。' : error?.message || '请求无效。',
          status === 500 ? 'server_error' : 'bad_request',
        );
      } else {
        try {
          res.end();
        } catch {
          // Response already closed.
        }
      }
    }
  }

  const server = http.createServer(handleRequest);

  return {
    server,
    dataDir,
    listen(port = 0, host = '127.0.0.1') {
      return new Promise((resolve, reject) => {
        const onError = (error) => reject(error);
        server.once('error', onError);
        server.listen(port, host, () => {
          server.removeListener('error', onError);
          const address = server.address();
          resolve({
            port: typeof address === 'object' && address ? address.port : port,
            host: typeof address === 'object' && address ? address.address : host,
          });
        });
      });
    },
    close() {
      return new Promise((resolve) => {
        if (!server.listening) {
          resolve();
          return;
        }
        server.close(() => resolve());
        if (typeof server.closeAllConnections === 'function') server.closeAllConnections();
      });
    },
  };
}

const isMain =
  Boolean(process.argv[1]) && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);

if (isMain) {
  const rawPort = process.env.PORT || process.env.SYNC_PORT || '8787';
  const port = Number(rawPort);
  if (!Number.isInteger(port) || port < 0 || port > 65535) {
    console.error(`[shiji-sync] 无效端口：${rawPort}`);
    process.exit(1);
  }
  const host = process.env.HOST || '0.0.0.0';
  const dataDir = process.env.SYNC_DATA_DIR
    ? path.resolve(process.env.SYNC_DATA_DIR)
    : path.join(rootDir, 'sync-data');
  const app = createSyncServer({ dataDir });
  app
    .listen(port, host)
    .then((info) => {
      const shown = info.host === '0.0.0.0' || info.host === '::' ? '127.0.0.1' : info.host;
      console.log(`[shiji-sync] 已启动：http://${shown}:${info.port}（监听 ${info.host}）`);
      console.log(`[shiji-sync] 数据目录：${app.dataDir}`);
    })
    .catch((error) => {
      console.error(`[shiji-sync] 启动失败：${error.message}`);
      process.exitCode = 1;
    });
  const shutdown = () => {
    app.close().then(() => process.exit(0));
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}
