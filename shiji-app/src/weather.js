// 天气：Open-Meteo 免费接口（无需密钥）+ 本地缓存与城市定位。
// 这个模块只做纯数据与网络请求，不碰 DOM；app.js 负责渲染。

export const WEATHER_CACHE_KEY = 'shiji.weather.v1';
export const WEATHER_TTL_MS = 30 * 60 * 1000;
export const FORECAST_DAYS = 5;

export const DEFAULT_PLACE = {
  name: '北京',
  latitude: 39.9042,
  longitude: 116.4074,
};

// WMO 天气现象代码 → 中文描述 + 线条图标名。
const CODE_TABLE = {
  0: ['晴', 'sun'],
  1: ['大部晴朗', 'cloud-sun'],
  2: ['多云', 'cloud-sun'],
  3: ['阴', 'cloud'],
  45: ['雾', 'fog'],
  48: ['冻雾', 'fog'],
  51: ['小毛毛雨', 'cloud-rain'],
  53: ['毛毛雨', 'cloud-rain'],
  55: ['大毛毛雨', 'cloud-rain'],
  56: ['冻毛毛雨', 'cloud-rain'],
  57: ['强冻毛毛雨', 'cloud-rain'],
  61: ['小雨', 'cloud-rain'],
  63: ['中雨', 'cloud-rain'],
  65: ['大雨', 'cloud-rain'],
  66: ['冻雨', 'cloud-rain'],
  67: ['强冻雨', 'cloud-rain'],
  71: ['小雪', 'cloud-snow'],
  73: ['中雪', 'cloud-snow'],
  75: ['大雪', 'cloud-snow'],
  77: ['米雪', 'cloud-snow'],
  80: ['小阵雨', 'cloud-rain'],
  81: ['阵雨', 'cloud-rain'],
  82: ['强阵雨', 'cloud-rain'],
  85: ['小阵雪', 'cloud-snow'],
  86: ['强阵雪', 'cloud-snow'],
  95: ['雷阵雨', 'cloud-lightning'],
  96: ['雷阵雨伴冰雹', 'cloud-lightning'],
  99: ['强雷阵雨伴冰雹', 'cloud-lightning'],
};

export function describeWeather(code) {
  const numeric = Number(code);
  const entry = CODE_TABLE[numeric];
  if (entry) return { code: numeric, label: entry[0], icon: entry[1] };
  return { code: Number.isFinite(numeric) ? numeric : -1, label: '天气', icon: 'cloud' };
}

export function weatherIcon(code, isDay = true) {
  const { icon } = describeWeather(code);
  if (isDay) return icon;
  if (icon === 'sun') return 'moon';
  if (icon === 'cloud-sun') return 'cloud-moon';
  return icon;
}

export function normalizePlace(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const latitude = Number(raw.latitude);
  const longitude = Number(raw.longitude);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) return null;
  const name = String(raw.name ?? '').trim().slice(0, 40) || '当前位置';
  const place = { name, latitude, longitude };
  // auto=true 表示这个地点跟随设备定位（名字解析成城市后仍要自动跟随）。
  if (raw.auto === true) place.auto = true;
  return place;
}

export function samePlace(a, b) {
  if (!a || !b) return false;
  return Math.abs(a.latitude - b.latitude) < 0.01 && Math.abs(a.longitude - b.longitude) < 0.01;
}

export const CURRENT_PLACE_NAME = '当前位置';

// 浏览器 GeolocationCoordinates → 可保存的地点；坐标无效时返回 null。
export function placeFromCoords(coords) {
  if (!coords || typeof coords !== 'object') return null;
  return normalizePlace({
    name: CURRENT_PLACE_NAME,
    latitude: coords.latitude,
    longitude: coords.longitude,
    auto: true,
  });
}

// GeolocationPositionError.code → 用户能看懂的中文提示。
export function geolocationErrorMessage(error) {
  switch (Number(error?.code)) {
    case 1:
      return '定位权限未开启，请在系统设置里允许时迹使用位置';
    case 2:
      return '暂时无法获取位置，请检查系统定位服务';
    case 3:
      return '定位超时，请稍后重试';
    default:
      return '当前位置不可用，请在设置里填写城市';
  }
}

export function buildForecastUrl(place) {
  const url = new URL('https://api.open-meteo.com/v1/forecast');
  url.searchParams.set('latitude', String(place.latitude));
  url.searchParams.set('longitude', String(place.longitude));
  url.searchParams.set(
    'current',
    'temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m',
  );
  url.searchParams.set(
    'daily',
    'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
  );
  url.searchParams.set('timezone', 'auto');
  url.searchParams.set('forecast_days', String(FORECAST_DAYS));
  return url.toString();
}

export function buildGeocodeUrl(name) {
  const url = new URL('https://geocoding-api.open-meteo.com/v1/search');
  url.searchParams.set('name', name);
  url.searchParams.set('count', '1');
  url.searchParams.set('language', 'zh');
  url.searchParams.set('format', 'json');
  return url.toString();
}

function finiteOrNull(value) {
  if (value === null || value === undefined || value === '') return null;
  const numeric = Number(value);
  return Number.isFinite(numeric) ? numeric : null;
}

// 把 Open-Meteo 的 JSON 收敛成界面需要的形状，缺字段容错成 null。
export function normalizeForecast(raw) {
  const daily = raw && typeof raw === 'object' ? raw.daily : null;
  const times = Array.isArray(daily?.time) ? daily.time : [];
  if (!times.length) throw new Error('天气数据缺少每日预报。');
  const codes = Array.isArray(daily.weather_code) ? daily.weather_code : [];
  const maxes = Array.isArray(daily.temperature_2m_max) ? daily.temperature_2m_max : [];
  const mins = Array.isArray(daily.temperature_2m_min) ? daily.temperature_2m_min : [];
  const precs = Array.isArray(daily.precipitation_probability_max)
    ? daily.precipitation_probability_max
    : [];

  const days = [];
  for (let index = 0; index < times.length; index += 1) {
    const date = String(times[index] || '');
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) continue;
    const desc = describeWeather(codes[index]);
    days.push({
      date,
      code: desc.code,
      label: desc.label,
      icon: desc.icon,
      max: finiteOrNull(maxes[index]),
      min: finiteOrNull(mins[index]),
      precip: finiteOrNull(precs[index]),
    });
  }
  if (!days.length) throw new Error('天气数据格式不正确。');

  const currentRaw = raw.current && typeof raw.current === 'object' ? raw.current : {};
  const currentDesc = describeWeather(currentRaw.weather_code);
  const isDay = currentRaw.is_day !== 0 && currentRaw.is_day !== '0';
  const current = {
    time: typeof currentRaw.time === 'string' ? currentRaw.time : null,
    temp: finiteOrNull(currentRaw.temperature_2m),
    apparent: finiteOrNull(currentRaw.apparent_temperature),
    humidity: finiteOrNull(currentRaw.relative_humidity_2m),
    wind: finiteOrNull(currentRaw.wind_speed_10m),
    code: currentDesc.code,
    label: currentDesc.label,
    icon: weatherIcon(currentRaw.weather_code, isDay),
    isDay,
  };

  return { current, days, timezone: typeof raw.timezone === 'string' ? raw.timezone : '' };
}

// 从今天开始取 count 天（含今天）；早于今天的条目直接跳过。
export function forecastWindow(forecast, today, count = FORECAST_DAYS) {
  const days = Array.isArray(forecast?.days) ? forecast.days : [];
  const start = days.findIndex((day) => typeof day?.date === 'string' && day.date >= today);
  if (start < 0) return [];
  return days.slice(start, start + count);
}

export function weatherCacheFresh(cache, now = Date.now()) {
  if (!cache || !cache.forecast) return false;
  const fetchedAt = Number(cache.fetchedAt);
  if (!Number.isFinite(fetchedAt)) return false;
  return now - fetchedAt < WEATHER_TTL_MS && now >= fetchedAt - 60_000;
}

export function loadWeatherCache(storage = globalThis.localStorage) {
  try {
    const text = storage?.getItem(WEATHER_CACHE_KEY);
    if (!text) return null;
    const parsed = JSON.parse(text);
    const place = normalizePlace(parsed?.place);
    const forecast = parsed?.forecast;
    const fetchedAt = Number(parsed?.fetchedAt);
    if (!place || !forecast || !Array.isArray(forecast.days) || !forecast.days.length) return null;
    if (!Number.isFinite(fetchedAt)) return null;
    return { place, forecast, fetchedAt };
  } catch {
    return null;
  }
}

export function saveWeatherCache(cache, storage = globalThis.localStorage) {
  try {
    const place = normalizePlace(cache?.place);
    const forecast = cache?.forecast;
    const fetchedAt = Number(cache?.fetchedAt);
    if (!place || !forecast || !Array.isArray(forecast.days) || !Number.isFinite(fetchedAt)) return false;
    storage.setItem(WEATHER_CACHE_KEY, JSON.stringify({ place, forecast, fetchedAt }));
    return true;
  } catch {
    return false;
  }
}

async function requestJson(url, { fetchImpl = globalThis.fetch, timeoutMs = 9000 } = {}) {
  if (typeof fetchImpl !== 'function') throw new Error('当前环境不支持联网获取天气。');
  const controller = typeof AbortController === 'function' ? new AbortController() : null;
  const timer = controller ? setTimeout(() => controller.abort(), timeoutMs) : null;
  try {
    const response = await fetchImpl(url, {
      signal: controller?.signal,
      headers: { accept: 'application/json' },
    });
    if (!response || !response.ok) {
      throw new Error(`天气服务返回 ${response ? response.status : '错误'}`);
    }
    return await response.json();
  } catch (error) {
    if (error?.name === 'AbortError') throw new Error('获取超时');
    throw error instanceof Error ? error : new Error('网络错误');
  } finally {
    if (timer) clearTimeout(timer);
  }
}

export async function geocodePlace(name, options = {}) {
  const query = String(name ?? '').trim();
  if (!query) return null;
  const raw = await requestJson(buildGeocodeUrl(query), options);
  const first = Array.isArray(raw?.results) ? raw.results[0] : null;
  if (!first) return null;
  return normalizePlace({
    name: first.name || query,
    latitude: first.latitude,
    longitude: first.longitude,
  });
}

export async function fetchForecast(place, options = {}) {
  const normalized = normalizePlace(place);
  if (!normalized) throw new Error('地点信息无效。');
  const raw = await requestJson(buildForecastUrl(normalized), options);
  return normalizeForecast(raw);
}

export const REVERSE_GEOCODE_URL = 'https://api.bigdatacloud.net/data/reverse-geocode-client';

export function buildReverseGeocodeUrl(place) {
  const url = new URL(REVERSE_GEOCODE_URL);
  url.searchParams.set('latitude', String(place.latitude));
  url.searchParams.set('longitude', String(place.longitude));
  url.searchParams.set('localityLanguage', 'zh');
  return url.toString();
}

// 把逆地理编码返回的地名整理成简短城市名：「北京市」→「北京」。
export function cleanCityName(raw) {
  let name = String(raw ?? '').replace(/\s+/g, ' ').trim().slice(0, 40);
  if (!name) return '';
  if (name.length > 2 && name.endsWith('市')) name = name.slice(0, -1);
  return name;
}

// 经纬度 → 城市名；失败时返回 null，调用方保留「当前位置」兜底。
export async function reverseGeocodeCity(place, options = {}) {
  const normalized = normalizePlace(place);
  if (!normalized) return null;
  try {
    const raw = await requestJson(buildReverseGeocodeUrl(normalized), { timeoutMs: 6000, ...options });
    const name =
      cleanCityName(raw?.city) || cleanCityName(raw?.locality) || cleanCityName(raw?.principalSubdivision);
    return name || null;
  } catch {
    return null;
  }
}
