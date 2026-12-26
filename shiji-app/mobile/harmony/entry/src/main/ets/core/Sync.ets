/**
 * 同步会话与 HTTP 客户端（对齐 Web 端 src/sync.js 与 Android SyncClient.kt）。
 *
 * 服务端接口：
 * - POST /api/auth/register  { username, password } -> { token, user: { username } }
 * - POST /api/auth/login     { username, password } -> { token, user: { username } }
 * - POST /api/auth/logout    （Bearer token）
 * - GET  /api/sync           拉取云端状态
 * - POST /api/sync           推送本地状态
 *
 * 会话（服务器地址 / token / 用户名）持久化到 filesDir/sync-session.json。
 */
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { url } from '@kit.ArkTS';
import { asRecord, asString, parseJsonObject, rec, stringify } from './Json';

/** 同步会话。 */
export interface SyncSession {
  /** 同步服务器地址（已规范化，无尾部斜杠） */
  serverUrl: string;
  /** 登录令牌 */
  token: string;
  /** 登录用户名 */
  username: string;
}

/** 登录 / 注册结果。 */
export interface AuthResult {
  token: string;
  username: string;
}

/** 同步专用错误：带 code 与 HTTP status，便于上层区分处理。 */
export class SyncError extends Error {
  /** 错误码：timeout / network / http_401 / 服务端返回的 code 等 */
  code: string;
  /** HTTP 状态码；非 HTTP 错误为 0 */
  status: number;

  constructor(message: string, code?: string, status?: number) {
    super(message);
    this.name = 'SyncError';
    this.code = code === undefined || code === null ? '' : code;
    this.status = status === undefined || status === null ? 0 : status;
  }
}

const SESSION_FILE: string = 'sync-session.json';
const TIMEOUT_MS: number = 30000;
const USERNAME_RE: RegExp = /^[\p{L}\p{N}_-]{2,24}$/u;
const FALLBACK_ERROR: string = '同步失败，请稍后再试。';
const TIMEOUT_ERROR: string = '连接同步服务器超时，请稍后再试。';
const NETWORK_ERROR: string = '无法连接同步服务器，请检查地址和网络。';
const UNAUTHORIZED_ERROR: string = '登录已失效，请重新登录。';

/** 默认空会话。 */
function emptySession(): SyncSession {
  const session: SyncSession = { serverUrl: '', token: '', username: '' };
  return session;
}

/** 会话文件路径。 */
function sessionPath(context: common.UIAbilityContext): string {
  return `${context.filesDir}/${SESSION_FILE}`;
}

/** 读取文本文件；不存在或失败返回 ''。 */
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

/** 写入文本文件（覆盖）；失败返回 false。 */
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

/** 判断是否超时类错误（HarmonyOS http 超时错误码 2300028，或错误文案含 timeout）。 */
function isTimeoutError(e: Object): boolean {
  const err: BusinessError = e as BusinessError;
  const code: number = err !== null && err !== undefined && typeof err.code === 'number' ? err.code : 0;
  if (code === 2300028) {
    return true;
  }
  const message: string = err !== null && err !== undefined && typeof err.message === 'string' ? err.message : String(e);
  return /timeout|timed out|超时/i.test(message);
}

/** 把 HTTP 响应结果转成 JSON 对象；解析失败返回 null。 */
function parseResponseBody(result: Object): Record<string, Object> | null {
  if (result === null || result === undefined) {
    return null;
  }
  if (typeof result === 'string') {
    return parseJsonObject(result as string);
  }
  return asRecord(result);
}

/** 从错误响应体里取错误文案 / 错误码。 */
function errorInfo(payload: Record<string, Object> | null): SyncErrorInfo {
  const info: SyncErrorInfo = { message: '', code: '' };
  if (payload === null) {
    return info;
  }
  const errorValue: Object | undefined = payload['error'];
  if (typeof errorValue === 'string' && (errorValue as string).trim() !== '') {
    info.message = (errorValue as string).trim();
  } else if (errorValue !== null && errorValue !== undefined && typeof errorValue === 'object') {
    // 兼容 { error: { message, code } } 形式的服务端响应
    const errObj: Record<string, Object> | null = asRecord(errorValue as Object);
    const msg: string = asString(errObj === null ? undefined : errObj['message'], '').trim();
    if (msg !== '') {
      info.message = msg;
    }
    info.code = asString(errObj === null ? undefined : errObj['code'], '').trim();
  }
  const codeValue: Object | undefined = payload['code'];
  if (info.code === '' && codeValue !== undefined && codeValue !== null) {
    info.code = asString(codeValue, '').trim();
  }
  return info;
}

/** 错误响应解析结果。 */
interface SyncErrorInfo {
  message: string;
  code: string;
}

/**
 * 发一次 JSON 请求。
 * @param base 服务器地址
 * @param path 接口路径（以 / 开头）
 * @param method 'GET' | 'POST'
 * @param token Bearer token，空串表示匿名
 * @param body 请求体；GET 或无 body 时传 null
 */
interface AuthCredentials {
  username: string;
  password: string;
}

async function apiRequest(
  base: string,
  path: string,
  method: string,
  token: string,
  body: Object | null
): Promise<Record<string, Object>> {
  const root: string = base.trim().replace(/\/+$/, '');
  const target: string = `${root}${path}`;
  const headers: Record<string, string> = { 'Accept': 'application/json' };
  if (body !== null) {
    headers['Content-Type'] = 'application/json; charset=utf-8';
  }
  if (token !== undefined && token !== null && token !== '') {
    headers['Authorization'] = `Bearer ${token}`;
  }
  const httpMethod: http.RequestMethod = method === 'GET' ? http.RequestMethod.GET : http.RequestMethod.POST;
  const options: http.HttpRequestOptions = {
    method: httpMethod,
    header: headers,
    connectTimeout: TIMEOUT_MS,
    readTimeout: TIMEOUT_MS
  };
  if (body !== null) {
    options.extraData = JSON.stringify(body);
  }

  const request: http.HttpRequest = http.createHttp();
  let response: http.HttpResponse | null = null;
  try {
    response = await request.request(target, options);
  } catch (e) {
    if (e instanceof SyncError) {
      throw e;
    }
    if (isTimeoutError(e as Object)) {
      throw new SyncError(TIMEOUT_ERROR, 'timeout', 0);
    }
    throw new SyncError(NETWORK_ERROR, 'network', 0);
  } finally {
    try {
      request.destroy();
    } catch (e) {
      // 释放失败无需处理
    }
  }
  if (response === null) {
    throw new SyncError(NETWORK_ERROR, 'network', 0);
  }

  const status: number = response.responseCode;
  const payload: Record<string, Object> | null = parseResponseBody(response.result as Object);
  if (status < 200 || status >= 300) {
    const info: SyncErrorInfo = errorInfo(payload);
    let message: string = info.message;
    if (message === '') {
      message = status === 401 ? UNAUTHORIZED_ERROR : `同步服务返回错误（${status}）。`;
    }
    const code: string = info.code !== '' ? info.code : `http_${status}`;
    throw new SyncError(message, code, status);
  }
  if (payload === null) {
    // 204 之类的空响应按空对象处理；有内容但解析失败则提示数据异常
    const raw: Object = response.result as Object;
    if (raw !== null && raw !== undefined && typeof raw === 'string' && (raw as string).trim() !== '') {
      throw new SyncError('同步服务返回了无法解析的数据。', 'invalid_response', status);
    }
    return {};
  }
  return payload;
}

/** 解析登录 / 注册响应：要求 token 非空，用户名优先取服务端返回。 */
function parseAuthResult(payload: Record<string, Object>, fallbackUsername: string): AuthResult {
  const token: string = asString(payload['token'], '').trim();
  if (token === '') {
    throw new SyncError('同步服务没有返回登录凭证，请稍后再试。', 'invalid_response', 0);
  }
  const user: Record<string, Object> | null = rec(payload, 'user');
  let username: string = asString(user === null ? undefined : user['username'], '').trim();
  if (username === '') {
    username = fallbackUsername;
  }
  const result: AuthResult = { token: token, username: username };
  return result;
}

/** 同步会话读写与 HTTP 调用。 */
export class Sync {
  /** 读取本地会话；文件不存在或损坏时返回空会话。 */
  static load(context: common.UIAbilityContext): SyncSession {
    try {
      const text: string = readTextFile(sessionPath(context));
      if (text === '') {
        return emptySession();
      }
      const obj: Record<string, Object> | null = parseJsonObject(text);
      if (obj === null) {
        return emptySession();
      }
      const session: SyncSession = {
        serverUrl: asString(obj['serverUrl'], ''),
        token: asString(obj['token'], ''),
        username: asString(obj['username'], '')
      };
      return session;
    } catch (e) {
      return emptySession();
    }
  }

  /** 保存会话到 filesDir/sync-session.json。 */
  static save(context: common.UIAbilityContext, session: SyncSession): void {
    try {
      const data: SyncSession = {
        serverUrl: session.serverUrl === null || session.serverUrl === undefined ? '' : session.serverUrl,
        token: session.token === null || session.token === undefined ? '' : session.token,
        username: session.username === null || session.username === undefined ? '' : session.username
      };
      const text: string = stringify(data);
      if (text !== '') {
        writeTextFile(sessionPath(context), text);
      }
    } catch (e) {
      // 写入失败不抛错：会话只是便利缓存，内存里的状态仍然可用
    }
  }

  /** 删除本地会话文件。 */
  static clear(context: common.UIAbilityContext): void {
    try {
      const path: string = sessionPath(context);
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (e) {
      // 删除失败无需处理
    }
  }

  /**
   * 规范化服务器地址：去首尾空白、去 query / hash、去尾部斜杠；
   * 空串返回 ''（表示未配置），非法地址返回 null。
   */
  static normalizeServerUrl(input: string): string | null {
    const raw: string = (input === null || input === undefined ? '' : String(input)).trim();
    if (raw === '') {
      return '';
    }
    try {
      const parsed: url.URL = url.URL.parseURL(raw);
      const protocol: string = parsed.protocol.toLowerCase();
      if (protocol !== 'http:' && protocol !== 'https:') {
        return null;
      }
      const hostname: string = parsed.hostname;
      if (hostname === '') {
        return null;
      }
      const port: string = parsed.port;
      const portPart: string = port === '' ? '' : `:${port}`;
      const pathname: string = parsed.pathname.replace(/\/+$/, '');
      return `${protocol}//${hostname}${portPart}${pathname}`;
    } catch (e) {
      return null;
    }
  }

  /** 校验账号输入：返回 '' 表示通过，否则返回错误文案（对齐 Web 端）。 */
  static validateAccountInput(username: string, password: string): string {
    const name: string = (username === null || username === undefined ? '' : String(username)).trim();
    const pwd: string = password === null || password === undefined ? '' : String(password);
    if (!USERNAME_RE.test(name)) {
      return '用户名需为 2–24 位中文、字母、数字、下划线或短横线。';
    }
    if (pwd.length < 8) {
      return '密码至少 8 位。';
    }
    if (pwd.length > 128) {
      return '密码最多 128 位。';
    }
    return '';
  }

  /** 注册并自动登录。 */
  static async register(base: string, username: string, password: string): Promise<AuthResult> {
    const name: string = username.trim();
    const body: AuthCredentials = { username: name, password: password };
    const payload: Record<string, Object> = await apiRequest(base, '/api/auth/register', 'POST', '', body);
    return parseAuthResult(payload, name);
  }

  /** 登录。 */
  static async login(base: string, username: string, password: string): Promise<AuthResult> {
    const name: string = username.trim();
    const body: AuthCredentials = { username: name, password: password };
    const payload: Record<string, Object> = await apiRequest(base, '/api/auth/login', 'POST', '', body);
    return parseAuthResult(payload, name);
  }

  /** 注销当前 token（失败也静默，本地会话由调用方清除）。 */
  static async logout(base: string, token: string): Promise<void> {
    try {
      await apiRequest(base, '/api/auth/logout', 'POST', token, null);
    } catch (e) {
      // 退出登录不因网络问题阻断本地清理
    }
  }

  /** 拉取云端状态。 */
  static async fetchCloudState(base: string, token: string): Promise<Record<string, Object>> {
    return apiRequest(base, '/api/sync', 'GET', token, null);
  }

  /** 推送本地状态，返回服务端合并后的结果。 */
  static async pushCloudState(
    base: string,
    token: string,
    payload: Object
  ): Promise<Record<string, Object>> {
    return apiRequest(base, '/api/sync', 'POST', token, payload);
  }

  /** 把任意错误转成用户可读的中文文案（对齐 Web 端 describeSyncError）。 */
  static describeError(error: Error): string {
    if (error === null || error === undefined) {
      return FALLBACK_ERROR;
    }
    if (error instanceof SyncError) {
      return error.message;
    }
    const message: Object = error.message as Object;
    if (typeof message === 'string' && (message as string).trim() !== '') {
      return (message as string).trim();
    }
    return FALLBACK_ERROR;
  }
}
