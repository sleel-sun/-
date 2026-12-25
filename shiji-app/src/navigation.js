import {
  PROJECT_LOCATION_MAX_ADDRESS,
  normalizeProjectLocation,
} from './model.js';

export const NAV_PROVIDERS = [
  { id: 'amap', label: '高德地图' },
  { id: 'baidu', label: '百度地图' },
  { id: 'tencent', label: '腾讯地图' },
  { id: 'apple', label: 'Apple 地图' },
  { id: 'google', label: 'Google 地图' },
];

const NAV_FALLBACK_NAME = '项目位置';
const NAV_COORD_FRACTION_DIGITS = 6;

export function navigationName(location) {
  const address = String(location?.address ?? '').trim().slice(0, PROJECT_LOCATION_MAX_ADDRESS);
  return address || NAV_FALLBACK_NAME;
}

export function formatProjectCoords(location) {
  const loc = normalizeProjectLocation(location);
  if (!loc) return '';
  return `${loc.latitude.toFixed(NAV_COORD_FRACTION_DIGITS)}, ${loc.longitude.toFixed(NAV_COORD_FRACTION_DIGITS)}`;
}

/**
 * 用 WGS84 坐标构造各大地图的「驾车前往」链接，起点均省略（由地图 App 使用用户当前位置）。
 * 目的地名称取项目位置名称，为空时回退为「项目位置」。
 */
export function navigationUrl(providerId, location) {
  const loc = normalizeProjectLocation(location);
  if (!loc) return '';
  const name = encodeURIComponent(navigationName(loc));
  const lat = loc.latitude.toFixed(NAV_COORD_FRACTION_DIGITS);
  const lng = loc.longitude.toFixed(NAV_COORD_FRACTION_DIGITS);
  switch (providerId) {
    case 'amap':
      return `https://uri.amap.com/navigation?to=${lng},${lat},${name}&mode=car&policy=1&coordinate=wgs84&callnative=1&src=shiji`;
    case 'baidu':
      return `https://api.map.baidu.com/direction?destination=latlng:${lat},${lng}%7Cname:${name}&mode=driving&coord_type=wgs84&output=html&src=webapp.shiji`;
    case 'tencent':
      return `https://apis.map.qq.com/uri/v1/routeplan?type=drive&to=${name}&tocoord=${lat},${lng}&coord_type=1&policy=0&referer=shiji`;
    case 'apple':
      return `https://maps.apple.com/?daddr=${lat},${lng}&dirflg=d`;
    case 'google':
      return `https://www.google.com/maps/dir/?api=1&destination=${lat},${lng}&travelmode=driving`;
    default:
      return '';
  }
}

/**
 * 打开导航链接。默认用隐藏 <a target="_blank"> 触发新窗口：
 * 浏览器里打开新标签页，Electron 里交给系统浏览器/地图 App；
 * 传入 open 回调便于测试或宿主自定义打开方式。
 */
export function openNavigation(providerId, location, open) {
  const url = navigationUrl(providerId, location);
  if (!url) return '';
  if (new URL(url).protocol !== 'https:') return '';
  if (typeof open === 'function') {
    open(url);
    return url;
  }
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.target = '_blank';
  anchor.rel = 'noopener noreferrer';
  anchor.style.display = 'none';
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  return url;
}

export function projectLocationErrorMessage(error) {
  const code = Number(error?.code);
  if (code === 1) return '定位权限未开启，请在系统设置里允许时迹使用位置';
  if (code === 3) return '定位超时，请稍后重试';
  return '暂时无法获取位置，请检查系统定位服务';
}
