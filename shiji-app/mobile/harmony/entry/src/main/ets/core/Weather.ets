/**
 * 天气：Open-Meteo 免费接口（无需密钥）+ BigDataCloud 逆地理 + 本地缓存。
 * 对齐 Web 端 src/weather.js：城市名清洗、30 分钟缓存、WMO 天气代码 → 中文描述与图标。
 */
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { Place } from './Models';
import { arr, asNumber, asString, asRecord, parseJsonObject, rec, stringify } from './Json';

/** 当前天气。 */
export interface WeatherNow {
  /** 气温（摄氏度） */
  temp: number;
  /** WMO 天气代码 */
  code: number;
  /** 中文描述，如「多云」 */
  text: string;
  /** 图标名（Icons.ets 中的名称） */
  icon: string;
  /** 是否白天 */
  isDay: boolean;
  /** 风速 km/h */
  wind: number;
  /** 相对湿度 % */
  humidity: number;
}

/** 每日预报。 */
export interface WeatherDay {
  /** 日期 YYYY-MM-DD */
  date: string;
  /** WMO 天气代码 */
  code: number;
  /** 中文描述 */
  text: string;
  /** 图标名 */
  icon: string;
  /** 最高温 */
  max: number;
  /** 最低温 */
  min: number;
  /** 降水概率 % */
  precip: number;
}

/** 一次天气加载结果（含缓存元信息）。 */
export interface WeatherData {
  place: Place;
  /** 抓取时间（毫秒时间戳） */
  fetchedAt: number;
  now: WeatherNow;
  days: WeatherDay[];
}

/** WMO 代码对应的描述与图标。 */
interface WeatherCodeInfo {
  text: string;
  icon: string;
}

const CACHE_FILE: string = 'weather-cache.json';
const CACHE_TTL_MS: number = 30 * 60 * 1000;
const FORECAST_DAYS: number = 5;
const REQUEST_TIMEOUT_MS: number = 30000;
const REVERSE_TIMEOUT_MS: number = 30000;
const FORECAST_URL: string = 'https://api.open-meteo.com/v1/forecast';
const GEOCODE_URL: string = 'https://geocoding-api.open-meteo.com/v1/search';
const REVERSE_URL: string = 'https://api.bigdatacloud.net/data/reverse-geocode-client';
const CURRENT_PLACE_NAME: string = '当前位置';
const DATE_ONLY_RE: RegExp = /^\d{4}-\d{2}-\d{2}$/;

/** WMO 天气现象代码 → 中文描述 + 线条图标名（与 weather.js 的 CODE_TABLE 一致）。 */
const CODE_MAP: Map<number, WeatherCodeInfo> = new Map();

/** 往代码表里加一条。 */
function addCode(code: number, text: string, icon: string): void {
  const info: WeatherCodeInfo = { text: text, icon: icon };
  CODE_MAP.set(code, info);
}

addCode(0, '晴', 'sun');
addCode(1, '大部晴朗', 'cloud-sun');
addCode(2, '多云', 'cloud-sun');
addCode(3, '阴', 'cloud');
addCode(45, '雾', 'fog');
addCode(48, '冻雾', 'fog');
addCode(51, '小毛毛雨', 'cloud-rain');
addCode(53, '毛毛雨', 'cloud-rain');
addCode(55, '大毛毛雨', 'cloud-rain');
addCode(56, '冻毛毛雨', 'cloud-rain');
addCode(57, '强冻毛毛雨', 'cloud-rain');
addCode(61, '小雨', 'cloud-rain');
addCode(63, '中雨', 'cloud-rain');
addCode(65, '大雨', 'cloud-rain');
addCode(66, '冻雨', 'cloud-rain');
addCode(67, '强冻雨', 'cloud-rain');
addCode(71, '小雪', 'cloud-snow');
addCode(73, '中雪', 'cloud-snow');
addCode(75, '大雪', 'cloud-snow');
addCode(77, '米雪', 'cloud-snow');
addCode(80, '小阵雨', 'cloud-rain');
addCode(81, '阵雨', 'cloud-rain');
addCode(82, '强阵雨', 'cloud-rain');
addCode(85, '小阵雪', 'cloud-snow');
addCode(86, '强阵雪', 'cloud-snow');
addCode(95, '雷阵雨', 'cloud-lightning');
addCode(96, '雷阵雨伴冰雹', 'cloud-lightning');
addCode(99, '强雷阵雨伴冰雹', 'cloud-lightning');

/* ---------- 文件读写 ---------- */

/** 缓存文件路径。 */
function cachePath(context: common.UIAbilityContext): string {
  return `${context.filesDir}/${CACHE_FILE}`;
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
        // 忽略关闭异常
      }
    }
  }
}

/** 覆盖写入文本文件；失败返回 false。 */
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
        // 忽略关闭异常
      }
    }
  }
}

/* ---------- 地点工具 ---------- */

/** 清洗并校验地点：坐标必须合法，名字去空白并截到 40 字，空名回退「当前位置」。 */
function normalizePlace(raw: Place | null | undefined): Place | null {
  if (raw === null || raw === undefined) {
    return null;
  }
  const latitude: number = Number(raw.latitude);
  const longitude: number = Number(raw.longitude);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    return null;
  }
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return null;
  }
  const rawName: string = raw.name === null || raw.name === undefined ? '' : String(raw.name).trim();
  const name: string = rawName.slice(0, 40) === '' ? CURRENT_PLACE_NAME : rawName.slice(0, 40);
  const place: Place = {
    name: name,
    latitude: latitude,
    longitude: longitude,
    auto: raw.auto === true
  };
  return place;
}

/** 两个地点是否在同一片区域（经纬度差 < 0.01 度）。 */
function samePlace(a: Place | null, b: Place | null): boolean {
  if (a === null || b === null) {
    return false;
  }
  return Math.abs(a.latitude - b.latitude) < 0.01 && Math.abs(a.longitude - b.longitude) < 0.01;
}

/** 把逆地理返回的地名整理成简短城市名：「北京市」→「北京」。 */
function cleanCityName(raw: string): string {
  let name: string = (raw === null || raw === undefined ? '' : String(raw)).replace(/\s+/g, ' ').trim().slice(0, 40);
  if (name === '') {
    return '';
  }
  if (name.length > 2 && name.endsWith('市')) {
    name = name.slice(0, -1);
  }
  return name;
}

/* ---------- 网络请求 ---------- */

/** 发起一次 GET JSON 请求，统一中文错误。 */
async function requestJson(target: string, timeoutMs: number): Promise<Record<string, Object>> {
  const request: http.HttpRequest = http.createHttp();
  try {
    const headers: Record<string, string> = { 'Accept': 'application/json' };
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      header: headers,
      connectTimeout: timeoutMs,
      readTimeout: timeoutMs
    };
    const response: http.HttpResponse = await request.request(target, options);
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(`天气服务返回 ${response.responseCode}`);
    }
    const raw: Object = response.result as Object;
    let obj: Record<string, Object> | null = null;
    if (typeof raw === 'string') {
      obj = parseJsonObject(raw as string);
    } else {
      obj = asRecord(raw);
    }
    if (obj === null) {
      throw new Error('天气数据格式不正确。');
    }
    return obj;
  } catch (e) {
    const code: number = (e as BusinessError).code;
    if (code !== undefined) {
      if (code === 2300028) {
        throw new Error('获取超时');
      }
      throw new Error('网络错误');
    }
    if (e instanceof Error) {
      throw e;
    }
    throw new Error('网络错误');
  } finally {
    try {
      request.destroy();
    } catch (e) {
      // 忽略释放异常
    }
  }
}

/** 组装 Open-Meteo 预报 URL。 */
function buildForecastUrl(place: Place): string {
  const current: string =
    'temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m';
  const daily: string = 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max';
  return `${FORECAST_URL}?latitude=${place.latitude}&longitude=${place.longitude}` +
    `&current=${current}&daily=${daily}&timezone=auto&forecast_days=${FORECAST_DAYS}`;
}

/** 组装 Open-Meteo 地理编码 URL。 */
function buildGeocodeUrl(name: string): string {
  return `${GEOCODE_URL}?name=${encodeURIComponent(name)}&count=1&language=zh&format=json`;
}

/** 组装 BigDataCloud 逆地理 URL。 */
function buildReverseUrl(latitude: number, longitude: number): string {
  return `${REVERSE_URL}?latitude=${latitude}&longitude=${longitude}&localityLanguage=zh`;
}

/** 把 Open-Meteo 的 JSON 收敛成 WeatherData；缺字段按 0 容错。 */
function normalizeForecast(raw: Record<string, Object>, place: Place): WeatherData {
  const daily: Record<string, Object> | null = rec(raw, 'daily');
  const times: Object[] = arr(daily, 'time');
  if (times.length === 0) {
    throw new Error('天气数据缺少每日预报。');
  }
  const codes: Object[] = arr(daily, 'weather_code');
  const maxes: Object[] = arr(daily, 'temperature_2m_max');
  const mins: Object[] = arr(daily, 'temperature_2m_min');
  const precs: Object[] = arr(daily, 'precipitation_probability_max');

  const days: WeatherDay[] = [];
  for (let i = 0; i < times.length; i += 1) {
    const date: string = asString(times[i], '');
    if (!DATE_ONLY_RE.test(date)) {
      continue;
    }
    const code: number = asNumber(codes[i], -1);
    const day: WeatherDay = {
      date: date,
      code: code,
      text: Weather.describe(code),
      icon: Weather.icon(code, true),
      max: asNumber(maxes[i], 0),
      min: asNumber(mins[i], 0),
      precip: asNumber(precs[i], 0)
    };
    days.push(day);
  }
  if (days.length === 0) {
    throw new Error('天气数据格式不正确。');
  }

  const current: Record<string, Object> | null = rec(raw, 'current');
  const currentCode: number = asNumber(current === null ? undefined : current['weather_code'], -1);
  const isDay: boolean = asNumber(current === null ? undefined : current['is_day'], 1) !== 0;
  const now: WeatherNow = {
    temp: asNumber(current === null ? undefined : current['temperature_2m'], 0),
    code: currentCode,
    text: Weather.describe(currentCode),
    icon: Weather.icon(currentCode, isDay),
    isDay: isDay,
    wind: asNumber(current === null ? undefined : current['wind_speed_10m'], 0),
    humidity: asNumber(current === null ? undefined : current['relative_humidity_2m'], 0)
  };
  const data: WeatherData = { place: place, fetchedAt: Date.now(), now: now, days: days };
  return data;
}

/** 拉取并规范化预报。 */
async function fetchForecast(place: Place): Promise<WeatherData> {
  const raw: Record<string, Object> = await requestJson(buildForecastUrl(place), REQUEST_TIMEOUT_MS);
  return normalizeForecast(raw, place);
}

/** 把缓存 JSON 读回 WeatherData；结构不完整返回 null。 */
function parseWeatherData(text: string): WeatherData | null {
  const root: Record<string, Object> | null = parseJsonObject(text);
  if (root === null) {
    return null;
  }
  const placeRaw: Record<string, Object> | null = rec(root, 'place');
  if (placeRaw === null) {
    return null;
  }
  const placeSource: Place = {
    name: asString(placeRaw['name'], ''),
    latitude: asNumber(placeRaw['latitude'], NaN),
    longitude: asNumber(placeRaw['longitude'], NaN),
    auto: placeRaw['auto'] === true
  };
  const place: Place | null = normalizePlace(placeSource);
  if (place === null) {
    return null;
  }
  const fetchedAt: number = asNumber(root['fetchedAt'], NaN);
  if (!Number.isFinite(fetchedAt)) {
    return null;
  }
  const nowRaw: Record<string, Object> | null = rec(root, 'now');
  const daysRaw: Object[] = arr(root, 'days');
  if (nowRaw === null || daysRaw.length === 0) {
    return null;
  }
  const days: WeatherDay[] = [];
  for (let i = 0; i < daysRaw.length; i += 1) {
    const item: Record<string, Object> | null = asRecord(daysRaw[i]);
    if (item === null) {
      continue;
    }
    const day: WeatherDay = {
      date: asString(item['date'], ''),
      code: asNumber(item['code'], -1),
      text: asString(item['text'], ''),
      icon: asString(item['icon'], 'cloud'),
      max: asNumber(item['max'], 0),
      min: asNumber(item['min'], 0),
      precip: asNumber(item['precip'], 0)
    };
    if (DATE_ONLY_RE.test(day.date)) {
      days.push(day);
    }
  }
  if (days.length === 0) {
    return null;
  }
  const now: WeatherNow = {
    temp: asNumber(nowRaw['temp'], 0),
    code: asNumber(nowRaw['code'], -1),
    text: asString(nowRaw['text'], ''),
    icon: asString(nowRaw['icon'], 'cloud'),
    isDay: nowRaw['isDay'] !== false,
    wind: asNumber(nowRaw['wind'], 0),
    humidity: asNumber(nowRaw['humidity'], 0)
  };
  const data: WeatherData = { place: place, fetchedAt: fetchedAt, now: now, days: days };
  return data;
}

/** 天气查询与缓存。 */
export class Weather {
  /** 读取本地缓存；不存在或损坏返回 null。 */
  static cache(context: common.UIAbilityContext): WeatherData | null {
    try {
      const text: string = readTextFile(cachePath(context));
      if (text === '') {
        return null;
      }
      return parseWeatherData(text);
    } catch (e) {
      return null;
    }
  }

  /** 写入本地缓存。 */
  static saveCache(context: common.UIAbilityContext, data: WeatherData): void {
    try {
      if (data === null || data === undefined || data.place === null || data.place === undefined) {
        return;
      }
      const text: string = stringify(data);
      if (text !== '') {
        writeTextFile(cachePath(context), text);
      }
    } catch (e) {
      // 缓存写失败不影响展示
    }
  }

  /** 缓存是否新鲜（30 分钟内，且 fetchedAt 不超前当前时间 1 分钟以上）。 */
  static cacheFresh(data: WeatherData | null, now?: number): boolean {
    if (data === null || data === undefined) {
      return false;
    }
    const fetchedAt: number = Number(data.fetchedAt);
    if (!Number.isFinite(fetchedAt)) {
      return false;
    }
    const current: number = now === undefined || now === null ? Date.now() : now;
    return current - fetchedAt < CACHE_TTL_MS && current >= fetchedAt - 60000;
  }

  /**
   * 加载天气：优先用同地点的新鲜缓存；否则请求 Open-Meteo 并写缓存。
   * 网络失败时回退到旧缓存（若有），否则抛出中文 Error 由页面提示。
   */
  static async load(context: common.UIAbilityContext, place: Place, force?: boolean): Promise<WeatherData> {
    const normalized: Place | null = normalizePlace(place);
    if (normalized === null) {
      throw new Error('地点信息无效。');
    }
    const cached: WeatherData | null = Weather.cache(context);
    const skipCache: boolean = force === true;
    if (!skipCache && cached !== null && Weather.cacheFresh(cached) && samePlace(cached.place, normalized)) {
      return cached;
    }
    try {
      const data: WeatherData = await fetchForecast(normalized);
      Weather.saveCache(context, data);
      return data;
    } catch (e) {
      if (cached !== null) {
        return cached;
      }
      if (e instanceof Error && e.message !== '') {
        throw new Error(e.message);
      }
      throw new Error('获取天气失败。');
    }
  }

  /** 城市名 → 地点（Open-Meteo 地理编码）；找不到时抛出中文 Error。 */
  static async geocode(context: common.UIAbilityContext, name: string): Promise<Place> {
    const query: string = (name === null || name === undefined ? '' : String(name)).trim();
    if (query === '') {
      throw new Error('请输入城市名。');
    }
    const raw: Record<string, Object> = await requestJson(buildGeocodeUrl(query), REQUEST_TIMEOUT_MS);
    const results: Object[] = arr(raw, 'results');
    if (results.length === 0) {
      throw new Error('没有找到这个城市，请换个写法试试。');
    }
    const first: Record<string, Object> | null = asRecord(results[0]);
    if (first === null) {
      throw new Error('没有找到这个城市，请换个写法试试。');
    }
    const lat: number = asNumber(first['latitude'], NaN);
    const lng: number = asNumber(first['longitude'], NaN);
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
      throw new Error('没有找到这个城市，请换个写法试试。');
    }
    const cityName: string = asString(first['name'], query);
    const place: Place = {
      name: cityName === '' ? query : cityName,
      latitude: lat,
      longitude: lng,
      auto: false
    };
    const normalized: Place | null = normalizePlace(place);
    if (normalized === null) {
      throw new Error('没有找到这个城市，请换个写法试试。');
    }
    return normalized;
  }

  /** 经纬度 → 简短城市名；失败返回 ''（调用方保留「当前位置」兜底）。 */
  static async reverseGeocode(
    context: common.UIAbilityContext,
    latitude: number,
    longitude: number
  ): Promise<string> {
    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
      return '';
    }
    try {
      const raw: Record<string, Object> = await requestJson(
        buildReverseUrl(latitude, longitude),
        REVERSE_TIMEOUT_MS
      );
      let name: string = cleanCityName(asString(raw['city'], ''));
      if (name === '') {
        name = cleanCityName(asString(raw['locality'], ''));
      }
      if (name === '') {
        name = cleanCityName(asString(raw['principalSubdivision'], ''));
      }
      return name;
    } catch (e) {
      return '';
    }
  }

  /** WMO 天气代码 → 中文描述；未知代码返回「天气」。 */
  static describe(code: number): string {
    const numeric: number = Number(code);
    const entry: WeatherCodeInfo | undefined = CODE_MAP.get(numeric);
    if (entry !== undefined) {
      return entry.text;
    }
    return '天气';
  }

  /** WMO 天气代码 + 昼夜 → 图标名（夜间把太阳类图标换成月亮类）。 */
  static icon(code: number, isDay?: boolean): string {
    const numeric: number = Number(code);
    const entry: WeatherCodeInfo | undefined = CODE_MAP.get(numeric);
    const base: string = entry === undefined ? 'cloud' : entry.icon;
    const day: boolean = isDay === undefined || isDay === null ? true : isDay;
    if (day) {
      return base;
    }
    if (base === 'sun') {
      return 'moon';
    }
    if (base === 'cloud-sun') {
      return 'cloud-moon';
    }
    return base;
  }
}
