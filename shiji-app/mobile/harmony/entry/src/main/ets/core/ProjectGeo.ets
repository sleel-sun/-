/**
 * 项目位置：定位（@kit.LocationKit geoLocationManager，WGS84 高精度）、权限申请、地址展示与导航链接。
 * 文案与 URL 规则对齐 Android ProjectLocation.kt 与 Web 端 src/navigation.js
 * （6 位小数、name = 地址或「项目位置」、encodeURIComponent、百度 destination 里的 `|` 编码为 %7C）。
 *
 * 导航链接 5 家（按 lead 要求）：高德地图 / 百度地图 / 腾讯地图 / 华为地图（系统 geo: 由 Petal Maps 接管）/ 网页版（高德网页导航，callnative=0）。
 */
import { common } from '@kit.AbilityKit';
import { abilityAccessCtrl, bundleManager, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ProjectLocation } from './Models';
import { pad2 } from './DateUtils';

/** 定位超时（毫秒）。 */
export const PROJECT_LOCATION_TIMEOUT_MS: number = 15000;
/** 位置名称 / 地址长度上限。 */
export const PROJECT_LOCATION_NAME_MAX: number = 120;
/** 地址为空时的导航名回退。 */
export const PROJECT_LOCATION_DEFAULT_NAME: string = '项目位置';
/** 地址为空时的界面展示回退。 */
export const PROJECT_LOCATION_RECORDED_LABEL: string = '已记录位置';
/** 定位失败 / 权限提示文案（中文，三端统一）。 */
export const PROJECT_LOCATION_PERMISSION_DENIED: string = '定位权限未开启，请在系统设置里允许时迹使用位置';
export const PROJECT_LOCATION_TIMEOUT: string = '定位超时，请稍后重试';
export const PROJECT_LOCATION_FAILED: string = '暂时无法获取位置，请检查系统定位服务';
export const PROJECT_LOCATION_NO_MAP_APP: string = '未找到可打开的地图应用';

const NAV_COORD_FRACTION_DIGITS: number = 6;
const DEGREE_LAT_MAX: number = 90;
const DEGREE_LNG_MAX: number = 180;

/** 定位坐标（WGS84）。 */
export interface GeoPoint {
  latitude: number;
  longitude: number;
}

/** 一条导航链接。 */
export interface NavLink {
  name: string;
  url: string;
}

/** 定位过程的内部结果。 */
interface LocateOutcome {
  ok: boolean;
  point: GeoPoint | null;
  timedOut: boolean;
}

/** 校验坐标是否合法（有限值且在经纬度范围内）。 */
function validCoords(latitude: number, longitude: number): boolean {
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    return false;
  }
  return latitude >= -DEGREE_LAT_MAX && latitude <= DEGREE_LAT_MAX &&
    longitude >= -DEGREE_LNG_MAX && longitude <= DEGREE_LNG_MAX;
}

/** 位置是否有效（对齐 model.js normalizeProjectLocation 的坐标校验）。 */
function hasValidLocation(location: ProjectLocation): boolean {
  if (location === null || location === undefined) {
    return false;
  }
  return validCoords(location.latitude, location.longitude);
}

/** 导航名：地址（截断到 120 字）或「项目位置」。 */
export function navigationName(location: ProjectLocation): string {
  if (location === null || location === undefined) {
    return PROJECT_LOCATION_DEFAULT_NAME;
  }
  const address: string = location.address === null || location.address === undefined ? '' : location.address.trim();
  const cut: string = address.length > PROJECT_LOCATION_NAME_MAX ? address.slice(0, PROJECT_LOCATION_NAME_MAX) : address;
  return cut === '' ? PROJECT_LOCATION_DEFAULT_NAME : cut;
}

/** URL 编码（'+' 统一转成 %20）。 */
function encodeName(raw: string): string {
  try {
    return encodeURIComponent(raw).replace(/\+/g, '%20');
  } catch (e) {
    return raw;
  }
}

/** 坐标文本：保留 6 位小数。 */
export function formatProjectCoords(location: ProjectLocation): string {
  if (!hasValidLocation(location)) {
    return '';
  }
  return `${location.latitude.toFixed(NAV_COORD_FRACTION_DIGITS)}, ${location.longitude.toFixed(NAV_COORD_FRACTION_DIGITS)}`;
}

/** 定位时间文本：MM-DD HH:mm；capturedAt <= 0 返回空串。 */
export function capturedTimeText(location: ProjectLocation): string {
  if (location === null || location === undefined || location.capturedAt === null || location.capturedAt === undefined) {
    return '';
  }
  if (!(location.capturedAt > 0)) {
    return '';
  }
  const date: Date = new Date(location.capturedAt);
  return `${pad2(date.getMonth() + 1)}-${pad2(date.getDate())} ${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

/** 项目位置服务。 */
export class ProjectGeo {
  /** 是否已获得定位权限（精确或模糊任一个）。 */
  static hasPermission(context: common.UIAbilityContext): boolean {
    try {
      const bundleInfo: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const tokenId: number = bundleInfo.appInfo.accessTokenId;
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const coarse: Permissions = 'ohos.permission.APPROXIMATELY_LOCATION';
      const fine: Permissions = 'ohos.permission.LOCATION';
      const coarseGranted: boolean =
        atManager.checkAccessTokenSync(tokenId, coarse) === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
      const fineGranted: boolean =
        atManager.checkAccessTokenSync(tokenId, fine) === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
      return coarseGranted || fineGranted;
    } catch (e) {
      return false;
    }
  }

  /** 申请定位权限（会弹系统授权框）；已授权直接返回 true。 */
  static async requestPermission(context: common.UIAbilityContext): Promise<boolean> {
    if (ProjectGeo.hasPermission(context)) {
      return true;
    }
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const permissions: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'];
      const result: PermissionRequestResult =
        await atManager.requestPermissionsFromUser(context, permissions);
      const results: number[] = result.authResults;
      for (let i = 0; i < results.length; i += 1) {
        if (results[i] === 0) {
          return true;
        }
      }
      return ProjectGeo.hasPermission(context);
    } catch (e) {
      return false;
    }
  }

  /**
   * 获取一次当前实时位置（WGS84 高精度，15 秒超时，不读缓存位置）。
   * 失败抛出可直接展示的中文 Error（权限 / 超时 / 定位服务不可用）。
   */
  static async locate(context: common.UIAbilityContext): Promise<GeoPoint> {
    if (!ProjectGeo.hasPermission(context)) {
      throw new Error(PROJECT_LOCATION_PERMISSION_DENIED);
    }
    try {
      const enabled: boolean = geoLocationManager.isLocationEnabled();
      if (!enabled) {
        throw new Error(PROJECT_LOCATION_FAILED);
      }
    } catch (e) {
      if (e instanceof Error) {
        throw e;
      }
      throw new Error(PROJECT_LOCATION_FAILED);
    }

    const request: geoLocationManager.CurrentLocationRequest = {
      priority: geoLocationManager.LocationRequestPriority.FIRST_FIX,
      scenario: geoLocationManager.LocationRequestScenario.UNSET,
      timeoutMs: PROJECT_LOCATION_TIMEOUT_MS
    };

    // 手动竞速：定位结果与兜底超时谁先到用谁（不依赖 Promise.race 的 Iterable 重载）
    const outcome: LocateOutcome = await new Promise<LocateOutcome>(
      (resolve: (value: LocateOutcome) => void) => {
        let settled: boolean = false;
        let timerId: number = -1;
        const finish = (value: LocateOutcome): void => {
          if (settled) {
            return;
          }
          settled = true;
          if (timerId >= 0) {
            try {
              clearTimeout(timerId);
            } catch (e) {
              // 忽略
            }
          }
          resolve(value);
        };
        timerId = setTimeout(() => {
          const timeoutOutcome: LocateOutcome = { ok: false, point: null, timedOut: true };
          finish(timeoutOutcome);
        }, PROJECT_LOCATION_TIMEOUT_MS + 500);
        geoLocationManager.getCurrentLocation(request).then((location: geoLocationManager.Location) => {
          const point: GeoPoint = { latitude: location.latitude, longitude: location.longitude };
          if (!validCoords(point.latitude, point.longitude)) {
            const bad: LocateOutcome = { ok: false, point: null, timedOut: false };
            finish(bad);
            return;
          }
          const good: LocateOutcome = { ok: true, point: point, timedOut: false };
          finish(good);
        }).catch((err: BusinessError) => {
          const code: number = err === null || err === undefined ? 0 : err.code;
          const message: string = err === null || err === undefined || err.message === undefined ? '' : String(err.message);
          // 3301100：位置服务开关未开启；3301200 / 含 timeout：定位超时；其余按定位失败处理
          const timedOut: boolean = code === 3301200 || /timeout|timed out|超时/i.test(message);
          const failure: LocateOutcome = { ok: false, point: null, timedOut: timedOut };
          finish(failure);
        });
      });
    if (outcome.ok && outcome.point !== null) {
      return outcome.point;
    }
    if (outcome.timedOut) {
      throw new Error(PROJECT_LOCATION_TIMEOUT);
    }
    throw new Error(PROJECT_LOCATION_FAILED);
  }

  /**
   * 构造 5 家地图的驾车导航链接（起点省略，由地图使用用户当前位置）。
   * 高德 / 百度 / 腾讯 / 华为地图（系统 geo:）/ 网页版（高德网页导航）。
   * 坐标非法时返回空数组。
   */
  static navigationLinks(location: ProjectLocation): NavLink[] {
    const out: NavLink[] = [];
    if (!hasValidLocation(location)) {
      return out;
    }
    const lat: string = location.latitude.toFixed(NAV_COORD_FRACTION_DIGITS);
    const lng: string = location.longitude.toFixed(NAV_COORD_FRACTION_DIGITS);
    const name: string = encodeName(navigationName(location));

    const amap: NavLink = {
      name: '高德地图',
      url: `https://uri.amap.com/navigation?to=${lng},${lat},${name}&mode=car&policy=1&coordinate=wgs84&callnative=1&src=shiji`
    };
    const baidu: NavLink = {
      name: '百度地图',
      url: `https://api.map.baidu.com/direction?destination=latlng:${lat},${lng}%7Cname:${name}&mode=driving&coord_type=wgs84&output=html&src=webapp.shiji`
    };
    const tencent: NavLink = {
      name: '腾讯地图',
      url: `https://apis.map.qq.com/uri/v1/routeplan?type=drive&to=${name}&tocoord=${lat},${lng}&coord_type=1&policy=0&referer=shiji`
    };
    const huawei: NavLink = {
      name: '华为地图',
      url: `geo:${lat},${lng}?q=${lat},${lng}(${name})`
    };
    const web: NavLink = {
      name: '网页版',
      url: `https://uri.amap.com/navigation?to=${lng},${lat},${name}&mode=car&policy=1&coordinate=wgs84&callnative=0&src=shiji`
    };
    out.push(amap);
    out.push(baidu);
    out.push(tencent);
    out.push(huawei);
    out.push(web);
    return out;
  }

  /** 界面展示标题：地址（截断到 120 字）为空时显示「已记录位置」。 */
  static addressLabel(location: ProjectLocation): string {
    if (location === null || location === undefined) {
      return PROJECT_LOCATION_RECORDED_LABEL;
    }
    const address: string = location.address === null || location.address === undefined ? '' : location.address.trim();
    const cut: string = address.length > PROJECT_LOCATION_NAME_MAX ? address.slice(0, PROJECT_LOCATION_NAME_MAX) : address;
    return cut === '' ? PROJECT_LOCATION_RECORDED_LABEL : cut;
  }
}
