import test from 'node:test';
import assert from 'node:assert/strict';
import {
  CURRENT_PLACE_NAME,
  DEFAULT_PLACE,
  FORECAST_DAYS,
  WEATHER_CACHE_KEY,
  WEATHER_TTL_MS,
  buildForecastUrl,
  buildGeocodeUrl,
  buildReverseGeocodeUrl,
  cleanCityName,
  describeWeather,
  fetchForecast,
  forecastWindow,
  geocodePlace,
  geolocationErrorMessage,
  loadWeatherCache,
  normalizeForecast,
  normalizePlace,
  placeFromCoords,
  reverseGeocodeCity,
  samePlace,
  saveWeatherCache,
  weatherCacheFresh,
  weatherIcon,
} from '../src/weather.js';

function sampleRaw() {
  return {
    timezone: 'Asia/Shanghai',
    current: {
      time: '2026-12-21T14:00',
      temperature_2m: 7.6,
      relative_humidity_2m: 46,
      apparent_temperature: 5.2,
      is_day: 1,
      weather_code: 2,
      wind_speed_10m: 11.4,
    },
    daily: {
      time: ['2026-12-20', '2026-12-21', '2026-12-22', '2026-12-23', '2026-12-24', '2026-12-25'],
      weather_code: [3, 2, 61, 71, 95, 0],
      temperature_2m_max: [6, 9.4, 8.1, 2.5, 5.8, 10],
      temperature_2m_min: [-1, 0.2, 1.5, -3.4, -0.5, 0.1],
      precipitation_probability_max: [10, 20, 80, 65, 90, 0],
    },
  };
}

function fakeStorage(initial = {}) {
  const map = new Map(Object.entries(initial));
  return {
    getItem: (key) => (map.has(key) ? map.get(key) : null),
    setItem: (key, value) => map.set(key, String(value)),
    dump: () => Object.fromEntries(map),
  };
}

function fakeFetch(payload, status = 200) {
  const calls = [];
  const impl = async (url) => {
    calls.push(url);
    return { ok: status >= 200 && status < 300, status, json: async () => payload };
  };
  impl.calls = calls;
  return impl;
}

test('weather codes map to Chinese labels and line icons', () => {
  assert.deepEqual(describeWeather(0), { code: 0, label: '晴', icon: 'sun' });
  assert.equal(describeWeather(3).label, '阴');
  assert.equal(describeWeather(2).icon, 'cloud-sun');
  assert.equal(describeWeather(61).icon, 'cloud-rain');
  assert.equal(describeWeather(71).icon, 'cloud-snow');
  assert.equal(describeWeather(95).icon, 'cloud-lightning');
  assert.equal(describeWeather(45).icon, 'fog');
  assert.equal(describeWeather(999).label, '天气');
  assert.equal(weatherIcon(0, true), 'sun');
  assert.equal(weatherIcon(0, false), 'moon');
  assert.equal(weatherIcon(2, false), 'cloud-moon');
  assert.equal(weatherIcon(61, false), 'cloud-rain');
});

test('forecast normalization keeps current conditions and daily rows', () => {
  const forecast = normalizeForecast(sampleRaw());
  assert.equal(forecast.timezone, 'Asia/Shanghai');
  assert.equal(forecast.current.temp, 7.6);
  assert.equal(forecast.current.apparent, 5.2);
  assert.equal(forecast.current.label, '多云');
  assert.equal(forecast.current.icon, 'cloud-sun');
  assert.equal(forecast.current.isDay, true);
  assert.equal(forecast.days.length, 6);
  assert.deepEqual(forecast.days[2], {
    date: '2026-12-22',
    code: 61,
    label: '小雨',
    icon: 'cloud-rain',
    max: 8.1,
    min: 1.5,
    precip: 80,
  });
  assert.throws(() => normalizeForecast({}), /缺少每日预报/);
  assert.throws(() => normalizeForecast({ daily: { time: ['bad'] } }), /格式不正确/);
});

test('forecast window starts at today and spans five days', () => {
  const forecast = normalizeForecast(sampleRaw());
  const window = forecastWindow(forecast, '2026-12-21', FORECAST_DAYS);
  assert.equal(window.length, 5);
  assert.equal(window[0].date, '2026-12-21');
  assert.equal(window[4].date, '2026-12-25');
  assert.equal(forecastWindow(forecast, '2026-12-26').length, 0);
  assert.equal(forecastWindow(forecast, '2026-12-21', 2).length, 2);
  assert.deepEqual(forecastWindow(null, '2026-12-21'), []);
});

test('request URLs target Open-Meteo forecast and geocoding endpoints', () => {
  const forecastUrl = new URL(buildForecastUrl(DEFAULT_PLACE));
  assert.equal(forecastUrl.origin, 'https://api.open-meteo.com');
  assert.equal(forecastUrl.pathname, '/v1/forecast');
  assert.equal(forecastUrl.searchParams.get('latitude'), '39.9042');
  assert.equal(forecastUrl.searchParams.get('longitude'), '116.4074');
  assert.equal(forecastUrl.searchParams.get('timezone'), 'auto');
  assert.equal(forecastUrl.searchParams.get('forecast_days'), String(FORECAST_DAYS));
  assert.match(forecastUrl.searchParams.get('current'), /temperature_2m/);
  assert.match(forecastUrl.searchParams.get('daily'), /precipitation_probability_max/);

  const geocodeUrl = new URL(buildGeocodeUrl('杭州'));
  assert.equal(geocodeUrl.origin, 'https://geocoding-api.open-meteo.com');
  assert.equal(geocodeUrl.searchParams.get('name'), '杭州');
  assert.equal(geocodeUrl.searchParams.get('count'), '1');
  assert.equal(geocodeUrl.searchParams.get('language'), 'zh');
});

test('place normalization rejects invalid coordinates', () => {
  assert.deepEqual(normalizePlace({ name: ' 杭州 ', latitude: '30.27', longitude: 120.15 }), {
    name: '杭州',
    latitude: 30.27,
    longitude: 120.15,
  });
  assert.deepEqual(normalizePlace({ latitude: 1, longitude: 2 }), {
    name: '当前位置',
    latitude: 1,
    longitude: 2,
  });
  assert.equal(normalizePlace({ latitude: 91, longitude: 0 }), null);
  assert.equal(normalizePlace({ latitude: 0, longitude: -181 }), null);
  assert.equal(normalizePlace({ latitude: 'x', longitude: 0 }), null);
  assert.equal(normalizePlace(null), null);
  assert.equal(samePlace(DEFAULT_PLACE, { ...DEFAULT_PLACE, latitude: 39.905 }), true);
  assert.equal(samePlace(DEFAULT_PLACE, { ...DEFAULT_PLACE, latitude: 31.2 }), false);
});

test('geocode and forecast fetchers parse Open-Meteo responses', async () => {
  const geoFetch = fakeFetch({
    results: [{ name: '杭州市', latitude: 30.29365, longitude: 120.16142, country: '中国' }],
  });
  const place = await geocodePlace('杭州', { fetchImpl: geoFetch });
  assert.deepEqual(place, { name: '杭州市', latitude: 30.29365, longitude: 120.16142 });
  assert.equal(geoFetch.calls.length, 1);

  const emptyFetch = fakeFetch({});
  assert.equal(await geocodePlace('不存在的地方', { fetchImpl: emptyFetch }), null);
  assert.equal(emptyFetch.calls.length, 1);
  assert.equal(await geocodePlace('   ', { fetchImpl: emptyFetch }), null);
  assert.equal(emptyFetch.calls.length, 1);

  const forecastFetch = fakeFetch(sampleRaw());
  const forecast = await fetchForecast(place, { fetchImpl: forecastFetch });
  assert.equal(forecast.days[0].date, '2026-12-20');
  assert.equal(forecast.current.temp, 7.6);
  assert.match(forecastFetch.calls[0], /latitude=30\.29365/);

  const badFetch = fakeFetch({}, 503);
  await assert.rejects(() => fetchForecast(place, { fetchImpl: badFetch }), /503/);
  await assert.rejects(() => fetchForecast(null, { fetchImpl: badFetch }), /地点信息无效/);
});

test('weather cache round-trips and respects the TTL', () => {
  const storage = fakeStorage();
  const forecast = normalizeForecast(sampleRaw());
  const cache = { place: DEFAULT_PLACE, forecast, fetchedAt: 1_000_000 };
  assert.equal(weatherCacheFresh(cache, 1_000_000 + WEATHER_TTL_MS - 1), true);
  assert.equal(weatherCacheFresh(cache, 1_000_000 + WEATHER_TTL_MS + 1), false);
  assert.equal(weatherCacheFresh({ forecast: null, fetchedAt: 1 }, 2), false);

  assert.equal(saveWeatherCache(cache, storage), true);
  const loaded = loadWeatherCache(storage);
  assert.deepEqual(loaded.place, DEFAULT_PLACE);
  assert.equal(loaded.fetchedAt, 1_000_000);
  assert.equal(loaded.forecast.days.length, 6);
  assert.ok(storage.dump()[WEATHER_CACHE_KEY].includes('"fetchedAt"'));
  assert.equal(loadWeatherCache(fakeStorage({ [WEATHER_CACHE_KEY]: '{broken' })), null);
  assert.equal(loadWeatherCache(fakeStorage({ [WEATHER_CACHE_KEY]: '{"place":{}}' })), null);
  assert.equal(saveWeatherCache({ place: null, forecast, fetchedAt: 1 }, storage), false);
});

test('browser coordinates map to the current-location place', () => {
  assert.deepEqual(placeFromCoords({ latitude: 31.2304, longitude: 121.4737 }), {
    name: CURRENT_PLACE_NAME,
    latitude: 31.2304,
    longitude: 121.4737,
    auto: true,
  });
  assert.deepEqual(normalizePlace({ name: '上海', latitude: 31.2, longitude: 121.4, auto: true }), {
    name: '上海',
    latitude: 31.2,
    longitude: 121.4,
    auto: true,
  });
  assert.equal('auto' in normalizePlace({ name: '上海', latitude: 31.2, longitude: 121.4 }), false);
  assert.equal(placeFromCoords({ latitude: 91, longitude: 0 }), null);
  assert.equal(placeFromCoords({ latitude: 'x', longitude: 121.4 }), null);
  assert.equal(placeFromCoords(null), null);
  assert.equal(placeFromCoords(undefined), null);
});

test('geolocation errors explain how to recover', () => {
  assert.match(geolocationErrorMessage({ code: 1 }), /定位权限/);
  assert.match(geolocationErrorMessage({ code: 2 }), /定位服务/);
  assert.match(geolocationErrorMessage({ code: 3 }), /超时/);
  assert.match(geolocationErrorMessage({ code: 0 }), /设置里填写城市/);
  assert.match(geolocationErrorMessage(null), /设置里填写城市/);
});

test('reverse geocoding resolves coordinates to a short city name', async () => {
  assert.equal(cleanCityName(' 北京市 '), '北京');
  assert.equal(cleanCityName('杭州市'), '杭州');
  assert.equal(cleanCityName('香港特别行政区'), '香港特别行政区');
  assert.equal(cleanCityName(''), '');

  const url = new URL(buildReverseGeocodeUrl({ latitude: 30.27, longitude: 120.15 }));
  assert.equal(url.origin, 'https://api.bigdatacloud.net');
  assert.equal(url.searchParams.get('latitude'), '30.27');
  assert.equal(url.searchParams.get('longitude'), '120.15');
  assert.equal(url.searchParams.get('localityLanguage'), 'zh');

  const cityFetch = fakeFetch({ city: '杭州市', locality: '西湖區', principalSubdivision: '浙江省' });
  assert.equal(await reverseGeocodeCity({ latitude: 30.27, longitude: 120.15 }, { fetchImpl: cityFetch }), '杭州');
  assert.equal(cityFetch.calls.length, 1);

  const subdivisionFetch = fakeFetch({ city: '', locality: '', principalSubdivision: '北京市' });
  assert.equal(
    await reverseGeocodeCity({ latitude: 39.9, longitude: 116.4 }, { fetchImpl: subdivisionFetch }),
    '北京',
  );

  const failFetch = fakeFetch({}, 503);
  assert.equal(await reverseGeocodeCity({ latitude: 39.9, longitude: 116.4 }, { fetchImpl: failFetch }), null);
  assert.equal(await reverseGeocodeCity(null, { fetchImpl: failFetch }), null);
  assert.equal(failFetch.calls.length, 1);
});
