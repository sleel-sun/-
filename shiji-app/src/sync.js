// 账号与多端同步的客户端接口：会话存储、输入校验、同步服务 HTTP 调用。
export const SYNC_SESSION_KEY = 'shiji.sync.v1';
export const SYNC_USERNAME_PATTERN = /^[\p{L}\p{N}_-]{2,24}$/u;
export const SYNC_PASSWORD_MIN = 8;
export const SYNC_PASSWORD_MAX = 128;
export const SYNC_REQUEST_TIMEOUT_MS = 30_000;

export class SyncError extends Error {
  constructor(message, info = {}) {
    super(message);
    this.name = 'SyncError';
    this.status = Number(info.status) || 0;
    this.code = String(info.code || '');
  }
}

export function defaultSyncSession() {
  return { serverUrl: '', token: '', username: '', lastSyncAt: 0, version: 0 };
}

export function normalizeSyncSession(raw) {
  const source = raw && typeof raw === 'object' ? raw : {};
  const lastSyncAt = Number(source.lastSyncAt);
  const version = Number(source.version);
  return {
    serverUrl: typeof source.serverUrl === 'string' ? source.serverUrl.slice(0, 300) : '',
    token: typeof source.token === 'string' ? source.token.slice(0, 128) : '',
    username: typeof source.username === 'string' ? source.username.slice(0, 40) : '',
    lastSyncAt: Number.isFinite(lastSyncAt) && lastSyncAt > 0 ? Math.trunc(lastSyncAt) : 0,
    version: Number.isFinite(version) && version > 0 ? Math.trunc(version) : 0,
  };
}

export function loadSyncSession(storage = globalThis.localStorage) {
  try {
    const raw = storage?.getItem(SYNC_SESSION_KEY);
    if (!raw) return defaultSyncSession();
    return normalizeSyncSession(JSON.parse(raw));
  } catch {
    return defaultSyncSession();
  }
}

export function saveSyncSession(session, storage = globalThis.localStorage) {
  try {
    storage?.setItem(SYNC_SESSION_KEY, JSON.stringify(normalizeSyncSession(session)));
    return true;
  } catch {
    return false;
  }
}

export function clearSyncSession(storage = globalThis.localStorage) {
  try {
    storage?.removeItem(SYNC_SESSION_KEY);
    return true;
  } catch {
    return false;
  }
}

// 留空返回 ''；地址不合法返回 null。
export function normalizeServerUrl(input) {
  const raw = String(input ?? '').trim();
  if (!raw) return '';
  let url;
  try {
    url = new URL(raw);
  } catch {
    return null;
  }
  if (url.protocol !== 'http:' && url.protocol !== 'https:') return null;
  if (!url.hostname) return null;
  url.hash = '';
  url.search = '';
  let out = url.toString();
  while (out.endsWith('/')) out = out.slice(0, -1);
  return out;
}

// 浏览器同源部署时可留空服务器地址；桌面端/手机端需要显式填写。
export function resolveSyncBase(configured, location = globalThis.location) {
  const normalized = normalizeServerUrl(configured);
  if (normalized === null) return null;
  if (normalized) return normalized;
  const protocol = String(location?.protocol || '');
  if (protocol === 'http:' || protocol === 'https:') {
    return normalizeServerUrl(location.origin || '') || '';
  }
  return '';
}

export function validateAccountInput(username, password) {
  const name = String(username ?? '').trim();
  if (!SYNC_USERNAME_PATTERN.test(name)) {
    return { ok: false, field: 'username', message: '用户名需为 2–24 位中文、字母、数字、下划线或短横线。' };
  }
  const pass = String(password ?? '');
  if (pass.length < SYNC_PASSWORD_MIN) {
    return { ok: false, field: 'password', message: `密码至少 ${SYNC_PASSWORD_MIN} 位。` };
  }
  if (pass.length > SYNC_PASSWORD_MAX) {
    return { ok: false, field: 'password', message: `密码最多 ${SYNC_PASSWORD_MAX} 位。` };
  }
  return { ok: true, username: name, password: pass };
}

function joinUrl(base, path) {
  return `${String(base || '').replace(/\/+$/, '')}${path}`;
}

async function apiRequest(base, path, options = {}) {
  const {
    method = 'GET',
    token = '',
    body,
    fetchImpl = globalThis.fetch,
    timeoutMs = SYNC_REQUEST_TIMEOUT_MS,
  } = options;
  if (typeof fetchImpl !== 'function') throw new SyncError('当前环境不支持网络请求。');
  const controller = typeof AbortController === 'function' ? new AbortController() : null;
  const timer = controller ? setTimeout(() => controller.abort(), timeoutMs) : null;
  let response;
  try {
    response = await fetchImpl(joinUrl(base, path), {
      method,
      headers: {
        ...(body !== undefined ? { 'content-type': 'application/json' } : {}),
        ...(token ? { authorization: `Bearer ${token}` } : {}),
      },
      body: body !== undefined ? JSON.stringify(body) : undefined,
      cache: 'no-store',
      signal: controller?.signal,
    });
  } catch (error) {
    if (error?.name === 'AbortError') {
      throw new SyncError('连接同步服务器超时，请稍后再试。', { code: 'timeout' });
    }
    throw new SyncError('无法连接同步服务器，请检查地址和网络。', { code: 'network' });
  } finally {
    if (timer) clearTimeout(timer);
  }
  let payload = null;
  const text = await response.text().catch(() => '');
  if (text) {
    try {
      payload = JSON.parse(text);
    } catch {
      payload = null;
    }
  }
  if (!response.ok) {
    const status = Number(response.status) || 0;
    const message =
      (payload && typeof payload.error === 'string' && payload.error) ||
      (status === 401
        ? '登录已失效，请重新登录。'
        : `同步服务返回错误（${status}）。`);
    throw new SyncError(message, { status, code: payload?.code || `http_${status}` });
  }
  return payload;
}

export function registerAccount(base, username, password, options = {}) {
  return apiRequest(base, '/api/auth/register', {
    ...options,
    method: 'POST',
    body: { username: String(username).trim(), password: String(password) },
  });
}

export function loginAccount(base, username, password, options = {}) {
  return apiRequest(base, '/api/auth/login', {
    ...options,
    method: 'POST',
    body: { username: String(username).trim(), password: String(password) },
  });
}

export function logoutAccount(base, token, options = {}) {
  return apiRequest(base, '/api/auth/logout', { ...options, method: 'POST', token });
}

export function fetchCloudState(base, token, options = {}) {
  return apiRequest(base, '/api/sync', { ...options, token });
}

export function pushCloudState(base, token, payload, options = {}) {
  return apiRequest(base, '/api/sync', { ...options, method: 'POST', token, body: payload });
}

export function describeSyncError(error) {
  if (error instanceof SyncError) return error.message;
  if (error && typeof error.message === 'string' && error.message) return error.message;
  return '同步失败，请稍后再试。';
}
