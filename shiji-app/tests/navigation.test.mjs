import test from 'node:test';
import assert from 'node:assert/strict';
import { PROJECT_LOCATION_MAX_ADDRESS, normalizeProjectLocation, normalizeState } from '../src/model.js';
import {
  NAV_PROVIDERS,
  formatProjectCoords,
  navigationName,
  navigationUrl,
  openNavigation,
  projectLocationErrorMessage,
} from '../src/navigation.js';

const LOCATION = {
  latitude: 31.230416,
  longitude: 121.473701,
  address: '上海外滩',
  capturedAt: 1790000000000,
};

function parsed(url) {
  return new URL(url);
}

test('normalizeProjectLocation keeps valid WGS84 points and drops invalid ones', () => {
  assert.deepEqual(normalizeProjectLocation({ latitude: 31.230416, longitude: 121.473701, address: ' 上海外滩 ', capturedAt: 1790000000000 }), {
    latitude: 31.230416,
    longitude: 121.473701,
    address: '上海外滩',
    capturedAt: 1790000000000,
  });
  // 赤道与零度经线是合法坐标
  assert.deepEqual(normalizeProjectLocation({ latitude: 0, longitude: 0 }), {
    latitude: 0,
    longitude: 0,
    address: '',
    capturedAt: 0,
  });
  // 边界值
  assert.ok(normalizeProjectLocation({ latitude: 90, longitude: -180 }));
  assert.equal(normalizeProjectLocation({ latitude: 90.0001, longitude: 0 }), null);
  assert.equal(normalizeProjectLocation({ latitude: 0, longitude: -180.0001 }), null);
  assert.equal(normalizeProjectLocation({ latitude: Number.NaN, longitude: 120 }), null);
  assert.equal(normalizeProjectLocation({ latitude: 'abc', longitude: 120 }), null);
  assert.equal(normalizeProjectLocation({ latitude: null, longitude: null }), null);
  assert.equal(normalizeProjectLocation(null), null);
  assert.equal(normalizeProjectLocation('31,121'), null);
  // 地址裁剪与非法时间
  const long = normalizeProjectLocation({
    latitude: 1,
    longitude: 2,
    address: `  ${'位'.repeat(200)}  `,
    capturedAt: -5,
  });
  assert.equal(long.address.length, PROJECT_LOCATION_MAX_ADDRESS);
  assert.equal(long.capturedAt, 0);
});

test('normalizeState keeps project location and tolerates old projects without it', () => {
  const state = normalizeState({
    projects: [
      { id: 'p1', name: '带位置', location: { latitude: 30.5, longitude: 114.3, address: '武汉', capturedAt: 1700000000000 } },
      { id: 'p2', name: '旧项目' },
      { id: 'p3', name: '坏位置', location: { latitude: 999, longitude: 0 } },
    ],
  });
  assert.deepEqual(state.projects[0].location, {
    latitude: 30.5,
    longitude: 114.3,
    address: '武汉',
    capturedAt: 1700000000000,
  });
  assert.equal(state.projects[1].location, null);
  assert.equal(state.projects[2].location, null);
});

test('navigationName falls back to 项目位置 and formatProjectCoords keeps 6 decimals', () => {
  assert.equal(navigationName(LOCATION), '上海外滩');
  assert.equal(navigationName({ ...LOCATION, address: '   ' }), '项目位置');
  assert.equal(navigationName({ ...LOCATION, address: '名'.repeat(200) }).length, PROJECT_LOCATION_MAX_ADDRESS);
  assert.equal(navigationName(null), '项目位置');
  assert.equal(formatProjectCoords(LOCATION), '31.230416, 121.473701');
  assert.equal(formatProjectCoords({ latitude: 31.2, longitude: -0.5 }), '31.200000, -0.500000');
  assert.equal(formatProjectCoords(null), '');
});

test('navigationUrl builds WGS84 driving links for every provider', () => {
  const ids = NAV_PROVIDERS.map((item) => item.id);
  assert.deepEqual(ids, ['amap', 'baidu', 'tencent', 'apple', 'google']);
  for (const id of ids) {
    const url = navigationUrl(id, LOCATION);
    assert.match(url, /^https:\/\//, `${id} should use https`);
    assert.ok(parsed(url).href.includes('31.230416'));
    assert.ok(parsed(url).href.includes('121.473701'));
  }
  assert.equal(navigationUrl('unknown', LOCATION), '');
  assert.equal(navigationUrl('amap', null), '');
  assert.equal(navigationUrl('amap', { latitude: 200, longitude: 0 }), '');

  // 高德：to=经度,纬度,名称 & WGS84 坐标 + 唤起 App
  const amap = parsed(navigationUrl('amap', LOCATION));
  assert.equal(amap.host, 'uri.amap.com');
  assert.equal(amap.pathname, '/navigation');
  assert.equal(amap.searchParams.get('to'), '121.473701,31.230416,上海外滩');
  assert.equal(amap.searchParams.get('mode'), 'car');
  assert.equal(amap.searchParams.get('policy'), '1');
  assert.equal(amap.searchParams.get('coordinate'), 'wgs84');
  assert.equal(amap.searchParams.get('callnative'), '1');
  assert.equal(amap.searchParams.get('src'), 'shiji');

  // 百度：destination=latlng:纬度,经度|name:名称 & coord_type=wgs84
  const baiduRaw = navigationUrl('baidu', LOCATION);
  assert.ok(baiduRaw.includes('%7Cname:'), 'baidu | should be percent-encoded');
  const baidu = parsed(baiduRaw);
  assert.equal(baidu.host, 'api.map.baidu.com');
  assert.equal(baidu.pathname, '/direction');
  assert.equal(baidu.searchParams.get('destination'), 'latlng:31.230416,121.473701|name:上海外滩');
  assert.equal(baidu.searchParams.get('mode'), 'driving');
  assert.equal(baidu.searchParams.get('coord_type'), 'wgs84');
  assert.equal(baidu.searchParams.get('output'), 'html');
  assert.equal(baidu.searchParams.get('src'), 'webapp.shiji');

  // 腾讯：to=名称 & tocoord=纬度,经度 & coord_type=1 (GPS)
  const tencent = parsed(navigationUrl('tencent', LOCATION));
  assert.equal(tencent.host, 'apis.map.qq.com');
  assert.equal(tencent.pathname, '/uri/v1/routeplan');
  assert.equal(tencent.searchParams.get('type'), 'drive');
  assert.equal(tencent.searchParams.get('to'), '上海外滩');
  assert.equal(tencent.searchParams.get('tocoord'), '31.230416,121.473701');
  assert.equal(tencent.searchParams.get('coord_type'), '1');
  assert.equal(tencent.searchParams.get('policy'), '0');
  assert.equal(tencent.searchParams.get('referer'), 'shiji');

  // Apple：daddr=纬度,经度 & 驾车
  const apple = parsed(navigationUrl('apple', LOCATION));
  assert.equal(apple.host, 'maps.apple.com');
  assert.equal(apple.searchParams.get('daddr'), '31.230416,121.473701');
  assert.equal(apple.searchParams.get('dirflg'), 'd');

  // Google：destination=纬度,经度 & driving
  const google = parsed(navigationUrl('google', LOCATION));
  assert.equal(google.host, 'www.google.com');
  assert.equal(google.pathname, '/maps/dir/');
  assert.equal(google.searchParams.get('api'), '1');
  assert.equal(google.searchParams.get('destination'), '31.230416,121.473701');
  assert.equal(google.searchParams.get('travelmode'), 'driving');
});

test('navigationUrl URL-encodes user-provided names and falls back when empty', () => {
  const tricky = { ...LOCATION, address: 'A&B, 100% 咖啡' };
  const amap = parsed(navigationUrl('amap', tricky));
  assert.equal(amap.searchParams.get('to'), '121.473701,31.230416,A&B, 100% 咖啡');
  const baidu = parsed(navigationUrl('baidu', tricky));
  assert.equal(baidu.searchParams.get('destination'), 'latlng:31.230416,121.473701|name:A&B, 100% 咖啡');
  const tencent = parsed(navigationUrl('tencent', tricky));
  assert.equal(tencent.searchParams.get('to'), 'A&B, 100% 咖啡');

  const nameless = { latitude: 22.543096, longitude: 114.057865, address: '' };
  assert.equal(parsed(navigationUrl('amap', nameless)).searchParams.get('to'), '114.057865,22.543096,项目位置');
  assert.equal(parsed(navigationUrl('baidu', nameless)).searchParams.get('destination'), 'latlng:22.543096,114.057865|name:项目位置');
  assert.equal(parsed(navigationUrl('tencent', nameless)).searchParams.get('to'), '项目位置');
  // 名称中的逗号/竖线不能破坏参数结构
  const separators = { ...LOCATION, address: '甲,乙|丙' };
  assert.equal(parsed(navigationUrl('amap', separators)).searchParams.get('to'), '121.473701,31.230416,甲,乙|丙');
  assert.equal(parsed(navigationUrl('baidu', separators)).searchParams.get('destination'), 'latlng:31.230416,121.473701|name:甲,乙|丙');
});

test('navigationUrl rounds coordinates to 6 decimals', () => {
  const loc = { latitude: 31.23041649, longitude: 121.47370149, address: '外滩' };
  assert.equal(parsed(navigationUrl('apple', loc)).searchParams.get('daddr'), '31.230416,121.473701');
});

test('openNavigation opens the provider url through the injected opener', () => {
  const opened = [];
  const url = openNavigation('amap', LOCATION, (target) => opened.push(target));
  assert.equal(opened.length, 1);
  assert.equal(opened[0], url);
  assert.equal(opened[0], navigationUrl('amap', LOCATION));
  // 无效提供商或坐标不触发打开
  assert.equal(openNavigation('unknown', LOCATION, (target) => opened.push(target)), '');
  assert.equal(openNavigation('amap', { latitude: 0, longitude: 999 }, (target) => opened.push(target)), '');
  assert.equal(opened.length, 1);
});

test('projectLocationErrorMessage maps geolocation errors to friendly copy', () => {
  assert.match(projectLocationErrorMessage({ code: 1 }), /权限未开启/);
  assert.match(projectLocationErrorMessage({ code: 2 }), /暂时无法获取位置/);
  assert.match(projectLocationErrorMessage({ code: 3 }), /定位超时/);
  assert.match(projectLocationErrorMessage(null), /暂时无法获取位置/);
  assert.match(projectLocationErrorMessage({ code: 0 }), /暂时无法获取位置/);
});
