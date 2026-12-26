/**
 * 农历 / 节气 / 节假日 / 黄历引擎（逐行对照 Web 端 src/lunar.js 移植）。
 *
 * 数据来自 rawfile/lunar_data.json（与 Web 端 src/lunar-data.js 同源），
 * 覆盖公历 1900–2101；节假日表 2001–2027，表外年份仅按周末判断。
 * 日期统一用本地日历字符串 YYYY-MM-DD，内部以 UTC 毫秒做日期运算，避免夏令时误差。
 */
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { asArray, asNumber, asString, arr, parseJsonObject, rec, str } from './Json';

/** 某一天的农历 / 节日 / 节假日信息（UI 展示用）。 */
export interface LunarInfo {
  /** 农历年 */
  lunarYear: number;
  /** 农历月 1–12 */
  lunarMonth: number;
  /** 农历日 1–30 */
  lunarDay: number;
  /** 年干支，如「丙午」 */
  yearGanZhi: string;
  /** 月干支（按节气） */
  monthGanZhi: string;
  /** 日干支 */
  dayGanZhi: string;
  /** 生肖 */
  zodiac: string;
  /** 农历月名：正月 / 二月 / … / 冬月 / 腊月 */
  monthName: string;
  /** 农历日名：初一 … 三十 */
  dayName: string;
  /** 节气名，非节气日为空串 */
  solarTerm: string;
  /** 节日列表（公历 + 农历 + 寒食 / 除夕 / 春社 / 秋社） */
  festivals: string[];
  /** 黄历宜 */
  yi: string[];
  /** 黄历忌 */
  ji: string[];
  /** 法定节假日名，非节假日为空串 */
  holiday: string;
  /** 是否工作日（含调休上班） */
  workday: boolean;
  /** 是否闰月 */
  leap: boolean;
}

/** 下一个节日。 */
export interface LunarFestival {
  name: string;
  date: string;
  days: number;
}

/* ---------- 常量表 ---------- */

const DAY_MS: number = 86400000;
const GAN: string[] = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
const ZHI: string[] = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
const SHENG_XIAO: string[] = ['鼠', '牛', '虎', '兔', '龙', '蛇', '马', '羊', '猴', '鸡', '狗', '猪'];
const MONTH_NAMES: string[] = ['', '正', '二', '三', '四', '五', '六', '七', '八', '九', '十', '冬', '腊'];
const DAY_NAMES: string[] = [
  '', '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
  '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
  '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十'
];
const WEEKDAY_NAMES: string[] = ['日', '一', '二', '三', '四', '五', '六'];
const DATE_RE: RegExp = /^(\d{4})-(\d{2})-(\d{2})$/;

/** 甲子序号表：gan * 12 + zhi -> 0..59。 */
const JIA_ZI_INDEX: Int8Array = new Int8Array(120).fill(-1);
for (let i = 0; i < 60; i += 1) {
  JIA_ZI_INDEX[(i % 10) * 12 + (i % 12)] = i;
}

/* ---------- 内部数据结构 ---------- */

/** 解析后的日期。 */
interface Ymd {
  year: number;
  month: number;
  day: number;
  ms: number;
}

/** 农历日期。 */
interface LunarDate {
  year: number;
  month: number;
  day: number;
  isLeap: boolean;
}

/** 节气日期。 */
interface TermParts {
  year: number;
  month: number;
  day: number;
}

/** 干支上下文。 */
interface GanZhiContext {
  dayGanIndex: number;
  dayZhiIndex: number;
  monthGanIndex: number;
  monthZhiIndex: number;
  yearGanIndexByLiChun: number;
  yearZhiIndexByLiChun: number;
  dayGanZhi: string;
  monthGanZhi: string;
}

/** 某一天的基础信息（不含黄历）。 */
class DayCore {
  date: string = '';
  weekday: number = 0;
  lunar: LunarDate | null = null;
  term: string = '';
  festivals: string[] = [];
  holidayName: string = '';
  holidayWork: boolean = false;
  isWorkday: boolean = true;
}

/** lunar_data.json 解析后的数据表。 */
class LunarData {
  minYear: number = 1900;
  maxYear: number = 2101;
  lunarMinYear: number = 1899;
  lunarMaxYear: number = 2101;
  years: number[][] = [];
  cny: number[][] = [];
  terms: number[][] = [];
  termNames: string[] = [];
  holidays: Record<string, Object> = {};
  solarFestivals: Record<string, Object> = {};
  lunarFestivals: Record<string, Object> = {};
  lunarOtherFestivals: Record<string, Object> = {};
  dayYiJi: string = '';
  dayShenSha: string[] = [];
  yiJi: string[] = [];
  shenSha: string[] = [];
}

/** 当前已加载的数据；未 init 或读取失败时为 null。 */
let DATA: LunarData | null = null;

/* ---------- 基础工具 ---------- */

/** 把 JSON 数组转成数字数组。 */
function toNumberArray(value: Object): number[] {
  const items: Object[] = asArray(value);
  const out: number[] = [];
  for (let i = 0; i < items.length; i += 1) {
    out.push(asNumber(items[i], 0));
  }
  return out;
}

/** 把 JSON 数组转成字符串数组。 */
function toStringArray(value: Object): string[] {
  const items: Object[] = asArray(value);
  const out: string[] = [];
  for (let i = 0; i < items.length; i += 1) {
    out.push(asString(items[i], ''));
  }
  return out;
}

/** 解析 YYYY-MM-DD；非法日期（含 2 月 30 日这类）返回 null。 */
function parseDate(dateStr: string): Ymd | null {
  if (typeof dateStr !== 'string') {
    return null;
  }
  const match: RegExpExecArray | null = DATE_RE.exec(dateStr);
  if (match === null) {
    return null;
  }
  const year: number = Number(match[1]);
  const month: number = Number(match[2]);
  const day: number = Number(match[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  const ms: number = Date.UTC(year, month - 1, day);
  const check: Date = new Date(ms);
  if (check.getUTCFullYear() !== year || check.getUTCMonth() !== month - 1 || check.getUTCDate() !== day) {
    return null;
  }
  const parsed: Ymd = { year: year, month: month, day: day, ms: ms };
  return parsed;
}

/** 拼 YYYY-MM-DD。 */
function formatDate(year: number, month: number, day: number): string {
  return `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

/** 两个 UTC 毫秒之间的整天数。 */
function daysBetween(aMs: number, bMs: number): number {
  return Math.round((bMs - aMs) / DAY_MS);
}

/** 两位十六进制（大写）。 */
function hex2(n: number): string {
  return n.toString(16).toUpperCase().padStart(2, '0');
}

/** 公历日期的儒略日（正午）。 */
function julianDayNoon(year: number, month: number, day: number): number {
  const a: number = Math.floor((14 - month) / 12);
  const y: number = year + 4800 - a;
  const m: number = month + 12 * a - 3;
  return (
    day +
    Math.floor((153 * m + 2) / 5) +
    365 * y +
    Math.floor(y / 4) -
    Math.floor(y / 100) +
    Math.floor(y / 400) -
    32045
  );
}

/** 某公历年第 i 个节气（0=小寒 … 23=冬至）的日期值 YYYYMMDD；无数据返回 0。 */
function termValue(data: LunarData, year: number, index: number): number {
  const row: number[] | undefined = data.terms[year - data.lunarMinYear];
  if (row === undefined || index < 0 || index >= row.length) {
    return 0;
  }
  const v: number = row[index];
  const month: number = Math.floor(v / 100);
  const day: number = v % 100;
  return year * 10000 + month * 100 + day;
}

/** 某公历年第 i 个节气的年月日；无数据返回 null。 */
function termDateParts(data: LunarData, year: number, index: number): TermParts | null {
  const row: number[] | undefined = data.terms[year - data.lunarMinYear];
  if (row === undefined || index < 0 || index >= row.length) {
    return null;
  }
  const v: number = row[index];
  const parts: TermParts = { year: year, month: Math.floor(v / 100), day: v % 100 };
  return parts;
}

/** 某天是否为节气日，是则返回节气名。 */
function getTermOn(data: LunarData, year: number, month: number, day: number): string {
  const row: number[] | undefined = data.terms[year - data.lunarMinYear];
  if (row === undefined) {
    return '';
  }
  const value: number = month * 100 + day;
  for (let i = 0; i < row.length; i += 1) {
    if (row[i] === value && i < data.termNames.length) {
      return data.termNames[i];
    }
  }
  return '';
}

/** 公历 -> 农历；超出数据表返回 null。 */
function solarToLunar(data: LunarData, year: number, month: number, day: number): LunarDate | null {
  if (year < data.minYear || year > data.maxYear) {
    return null;
  }
  const dateMs: number = Date.UTC(year, month - 1, day);

  let lunarYear: number = year;
  const cnyFirst: number[] | undefined = data.cny[lunarYear - data.lunarMinYear];
  if (cnyFirst === undefined) {
    return null;
  }
  if (month < cnyFirst[0] || (month === cnyFirst[0] && day < cnyFirst[1])) {
    lunarYear -= 1;
  }
  if (lunarYear < data.lunarMinYear || lunarYear > data.lunarMaxYear) {
    return null;
  }
  const cny: number[] | undefined = data.cny[lunarYear - data.lunarMinYear];
  if (cny === undefined) {
    return null;
  }
  const startMs: number = Date.UTC(lunarYear, cny[0] - 1, cny[1]);
  let offset: number = daysBetween(startMs, dateMs);

  const entry: number[] | undefined = data.years[lunarYear - data.lunarMinYear];
  if (entry === undefined || entry.length < 2) {
    return null;
  }
  const leap: number = entry[0];
  const lengths: number[] = entry.slice(1);
  let index: number = 0;
  while (index < lengths.length && offset >= lengths[index]) {
    offset -= lengths[index];
    index += 1;
  }
  if (index >= lengths.length) {
    return null;
  }

  let lunarMonth: number = 0;
  let isLeap: boolean = false;
  if (leap > 0 && index === leap) {
    lunarMonth = leap;
    isLeap = true;
  } else if (leap > 0 && index > leap) {
    lunarMonth = index;
  } else {
    lunarMonth = index + 1;
  }
  const result: LunarDate = { year: lunarYear, month: lunarMonth, day: offset + 1, isLeap: isLeap };
  return result;
}

/** 甲子序号。 */
function jiaZiIndex(ganIndex: number, zhiIndex: number): number {
  return JIA_ZI_INDEX[ganIndex * 12 + zhiIndex];
}

/** 由干支反查甲子序号。 */
function jiaZiIndexFromGanZhi(ganZhi: string): number {
  const gan: number = GAN.indexOf(ganZhi.substring(0, 1));
  const zhi: number = ZHI.indexOf(ganZhi.substring(1, 2));
  if (gan < 0 || zhi < 0) {
    return 0;
  }
  return jiaZiIndex(gan, zhi);
}

/** 日干支与月干支上下文（月干支按节气、年干支按立春）。 */
function getGanZhiContext(data: LunarData, year: number, month: number, day: number): GanZhiContext {
  const offset: number = julianDayNoon(year, month, day) - 11;
  const dayGanIndex: number = ((offset % 10) + 10) % 10;
  const dayZhiIndex: number = ((offset % 12) + 12) % 12;

  const value: number = year * 10000 + month * 100 + day;
  const liChun: number = termValue(data, year, 2);
  let gzYear: number = year;
  let monthIndex: number = 0;
  if (value >= liChun) {
    gzYear = year;
    monthIndex = 0;
    for (let i = 4; i <= 22; i += 2) {
      if (value >= termValue(data, year, i)) {
        monthIndex += 1;
      } else {
        break;
      }
    }
  } else {
    gzYear = year - 1;
    monthIndex = value >= termValue(data, year, 0) ? 11 : 10;
  }

  const yearGanIndexByLiChun: number = (((gzYear - 4) % 10) + 10) % 10;
  const yearZhiIndexByLiChun: number = (((gzYear - 4) % 12) + 12) % 12;
  const monthOffset: number = ((((yearGanIndexByLiChun % 5) + 1) * 2) % 10);
  const monthGanIndex: number = (monthIndex + monthOffset) % 10;
  const monthZhiIndex: number = (monthIndex + 2) % 12;

  const ctx: GanZhiContext = {
    dayGanIndex: dayGanIndex,
    dayZhiIndex: dayZhiIndex,
    monthGanIndex: monthGanIndex,
    monthZhiIndex: monthZhiIndex,
    yearGanIndexByLiChun: yearGanIndexByLiChun,
    yearZhiIndexByLiChun: yearZhiIndexByLiChun,
    dayGanZhi: GAN[dayGanIndex] + ZHI[dayZhiIndex],
    monthGanZhi: GAN[monthGanIndex] + ZHI[monthZhiIndex]
  };
  return ctx;
}

/* ---------- 宜忌 ---------- */

/** 在 dayYiJi 里按日干支 / 月干支查出对应的六位十六进制片段；找不到返回 ''。 */
function findAlmanacSegment(data: LunarData, monthGanZhi: string, dayGanZhi: string): string {
  const day: string = hex2(jiaZiIndexFromGanZhi(dayGanZhi));
  const month: string = hex2(jiaZiIndexFromGanZhi(monthGanZhi));
  let right: string = data.dayYiJi;
  let index: number = right.indexOf(`${day}=`);
  while (index > -1) {
    right = right.substring(index + 3);
    let left: string = right;
    const eq: number = left.indexOf('=');
    if (eq > -1) {
      left = left.substring(0, eq - 2);
    }
    const colon: number = left.indexOf(':');
    const months: string = colon > -1 ? left.substring(0, colon) : left;
    let matched: boolean = false;
    for (let i = 0; i + 2 <= months.length; i += 2) {
      if (months.substring(i, i + 2) === month) {
        matched = true;
        break;
      }
    }
    if (matched) {
      return left;
    }
    index = right.indexOf(`${day}=`);
  }
  return '';
}

/** 把十六进制片段按两位一组翻译成 yiJi 词条。 */
function decodeAlmanacList(data: LunarData, hex: string): string[] {
  const list: string[] = [];
  for (let i = 0; i + 2 <= hex.length; i += 2) {
    const n: number = parseInt(hex.substring(i, i + 2), 16);
    if (n >= 0 && n < data.yiJi.length) {
      list.push(data.yiJi[n]);
    }
  }
  return list;
}

/** 黄历「宜」。 */
function getDayYi(data: LunarData, monthGanZhi: string, dayGanZhi: string): string[] {
  const left: string = findAlmanacSegment(data, monthGanZhi, dayGanZhi);
  let list: string[] = [];
  if (left !== '') {
    const colon: number = left.indexOf(':');
    let ys: string = left.substring(colon + 1);
    const comma: number = ys.indexOf(',');
    ys = ys.substring(0, comma);
    list = decodeAlmanacList(data, ys);
  }
  if (list.length < 1) {
    list.push(data.shenSha.length > 0 ? data.shenSha[0] : '无');
  }
  return list;
}

/** 黄历「忌」：取片段里逗号之后的部分（下一段起，直到本段末尾）。 */
function getDayJi(data: LunarData, monthGanZhi: string, dayGanZhi: string): string[] {
  const left: string = findAlmanacSegment(data, monthGanZhi, dayGanZhi);
  let list: string[] = [];
  if (left !== '') {
    const comma: number = left.indexOf(',');
    const js: string = left.substring(comma + 1);
    list = decodeAlmanacList(data, js);
  }
  if (list.length < 1) {
    list.push(data.shenSha.length > 0 ? data.shenSha[0] : '无');
  }
  return list;
}

/* ---------- 单日信息 ---------- */

/** 计算某天的农历 / 节气 / 节日 / 节假日 / 休班。 */
function computeDay(data: LunarData, dateStr: string): DayCore | null {
  const parsed: Ymd | null = parseDate(dateStr);
  if (parsed === null) {
    return null;
  }
  const year: number = parsed.year;
  const month: number = parsed.month;
  const day: number = parsed.day;
  const weekday: number = new Date(parsed.ms).getUTCDay();

  const lunar: LunarDate | null = solarToLunar(data, year, month, day);
  const term: string = getTermOn(data, year, month, day);

  const solarFests: string[] = [];
  const sf: Object | undefined = data.solarFestivals[`${month}-${day}`];
  if (sf !== undefined && sf !== null) {
    const name: string = asString(sf, '');
    if (name !== '') {
      solarFests.push(name);
    }
  }
  const lunarFests: string[] = [];
  const otherFests: string[] = [];
  if (lunar !== null && !lunar.isLeap) {
    const lf: Object | undefined = data.lunarFestivals[`${lunar.month}-${lunar.day}`];
    if (lf !== undefined && lf !== null) {
      const name: string = asString(lf, '');
      if (name !== '') {
        lunarFests.push(name);
      }
    }
    const lof: Object | undefined = data.lunarOtherFestivals[`${lunar.month}-${lunar.day}`];
    if (lof !== undefined && lof !== null) {
      const items: string[] = toStringArray(lof);
      for (let i = 0; i < items.length; i += 1) {
        if (items[i] !== '') {
          otherFests.push(items[i]);
        }
      }
    }
  }

  const nextDayMs: number = parsed.ms + DAY_MS;
  const nextDate: Date = new Date(nextDayMs);
  const nextY: number = nextDate.getUTCFullYear();
  const nextM: number = nextDate.getUTCMonth() + 1;
  const nextD: number = nextDate.getUTCDate();
  const nextLunar: LunarDate | null = solarToLunar(data, nextY, nextM, nextD);

  // 除夕：腊月廿九/三十，且次日进入下一农历年
  if (lunar !== null && lunar.month === 12 && lunar.day >= 29 && nextLunar !== null && nextLunar.year !== lunar.year) {
    lunarFests.push('除夕');
  }
  // 寒食节：清明前一日
  if (getTermOn(data, nextY, nextM, nextD) === '清明') {
    otherFests.push('寒食节');
  }
  // 春社 / 秋社：立春、立秋后第 40 + (4 - 日干序) 天
  const sheTermIndexes: number[] = [2, 14];
  const sheNames: string[] = ['春社', '秋社'];
  for (let k = 0; k < sheTermIndexes.length; k += 1) {
    const termParts: TermParts | null = termDateParts(data, year, sheTermIndexes[k]);
    if (termParts === null) {
      continue;
    }
    const termMs: number = Date.UTC(termParts.year, termParts.month - 1, termParts.day);
    const jdn: number = julianDayNoon(termParts.year, termParts.month, termParts.day);
    const termGanIndex: number = (((jdn - 11) % 10) + 10) % 10;
    let offset: number = 4 - termGanIndex;
    if (offset < 0) {
      offset += 10;
    }
    if (termMs + (offset + 40) * DAY_MS === parsed.ms) {
      otherFests.push(sheNames[k]);
    }
  }

  // 合并去重，保持「公历 → 农历 → 其他」顺序
  const festivals: string[] = [];
  for (let i = 0; i < solarFests.length; i += 1) {
    if (festivals.indexOf(solarFests[i]) < 0) {
      festivals.push(solarFests[i]);
    }
  }
  for (let i = 0; i < lunarFests.length; i += 1) {
    if (festivals.indexOf(lunarFests[i]) < 0) {
      festivals.push(lunarFests[i]);
    }
  }
  for (let i = 0; i < otherFests.length; i += 1) {
    if (festivals.indexOf(otherFests[i]) < 0) {
      festivals.push(otherFests[i]);
    }
  }

  // 法定节假日：[名称, 是否调休上班(1/0)]
  let holidayName: string = '';
  let holidayWork: boolean = false;
  const holidayEntry: Object | undefined = data.holidays[dateStr];
  if (holidayEntry !== undefined && holidayEntry !== null) {
    const entry: Object[] = asArray(holidayEntry);
    if (entry.length >= 2) {
      holidayName = asString(entry[0], '');
      holidayWork = asNumber(entry[1], 0) === 1;
    }
  }
  const isRest: boolean = holidayName !== '' ? !holidayWork : (weekday === 0 || weekday === 6);

  const core: DayCore = new DayCore();
  core.date = dateStr;
  core.weekday = weekday;
  core.lunar = lunar;
  core.term = term;
  core.festivals = festivals;
  core.holidayName = holidayName;
  core.holidayWork = holidayWork;
  core.isWorkday = !isRest;
  return core;
}

/** 农历月标签：正月 / 二月 / … / 冬月 / 腊月。 */
function monthLabelOf(month: number): string {
  if (month === 1) {
    return '正月';
  }
  if (month === 11) {
    return '冬月';
  }
  if (month === 12) {
    return '腊月';
  }
  return `${MONTH_NAMES[month]}月`;
}

/** 组装完整的 LunarInfo（含黄历宜忌）。 */
function buildInfo(data: LunarData, dateStr: string): LunarInfo | null {
  const core: DayCore | null = computeDay(data, dateStr);
  if (core === null || core.lunar === null) {
    return null;
  }
  const parsed: Ymd | null = parseDate(dateStr);
  if (parsed === null) {
    return null;
  }
  const lunar: LunarDate = core.lunar;
  const ctx: GanZhiContext = getGanZhiContext(data, parsed.year, parsed.month, parsed.day);
  const yearGanZhi: string =
    GAN[(((lunar.year - 4) % 10) + 10) % 10] + ZHI[(((lunar.year - 4) % 12) + 12) % 12];
  const zodiac: string = SHENG_XIAO[(((lunar.year - 4) % 12) + 12) % 12];

  const info: LunarInfo = {
    lunarYear: lunar.year,
    lunarMonth: lunar.month,
    lunarDay: lunar.day,
    yearGanZhi: yearGanZhi,
    monthGanZhi: ctx.monthGanZhi,
    dayGanZhi: ctx.dayGanZhi,
    zodiac: zodiac,
    monthName: monthLabelOf(lunar.month),
    dayName: lunar.day >= 1 && lunar.day < DAY_NAMES.length ? DAY_NAMES[lunar.day] : '',
    solarTerm: core.term,
    festivals: core.festivals,
    yi: getDayYi(data, ctx.monthGanZhi, ctx.dayGanZhi),
    ji: getDayJi(data, ctx.monthGanZhi, ctx.dayGanZhi),
    holiday: core.holidayName,
    workday: core.isWorkday,
    leap: lunar.isLeap
  };
  return info;
}

/* ---------- 数据加载 ---------- */

/** 把解析后的 JSON 对象读成 LunarData；结构不对时抛错，由 init 统一兜底。 */
function parseLunarData(root: Record<string, Object>): LunarData {
  const data: LunarData = new LunarData();
  data.minYear = asNumber(root['minYear'], 1900);
  data.maxYear = asNumber(root['maxYear'], 2101);
  data.lunarMinYear = asNumber(root['lunarMinYear'], 1899);
  data.lunarMaxYear = asNumber(root['lunarMaxYear'], 2101);

  const rawYears: Object[] = arr(root, 'years');
  for (let i = 0; i < rawYears.length; i += 1) {
    data.years.push(toNumberArray(rawYears[i]));
  }
  const rawCny: Object[] = arr(root, 'cny');
  for (let i = 0; i < rawCny.length; i += 1) {
    data.cny.push(toNumberArray(rawCny[i]));
  }
  const rawTerms: Object[] = arr(root, 'terms');
  for (let i = 0; i < rawTerms.length; i += 1) {
    data.terms.push(toNumberArray(rawTerms[i]));
  }
  data.termNames = toStringArray(root['termNames']);

  const holidays: Record<string, Object> | null = rec(root, 'holidays');
  data.holidays = holidays === null ? {} : holidays;
  const solarFestivals: Record<string, Object> | null = rec(root, 'solarFestivals');
  data.solarFestivals = solarFestivals === null ? {} : solarFestivals;
  const lunarFestivals: Record<string, Object> | null = rec(root, 'lunarFestivals');
  data.lunarFestivals = lunarFestivals === null ? {} : lunarFestivals;
  const lunarOtherFestivals: Record<string, Object> | null = rec(root, 'lunarOtherFestivals');
  data.lunarOtherFestivals = lunarOtherFestivals === null ? {} : lunarOtherFestivals;

  data.dayYiJi = str(root, 'dayYiJi', '');
  data.dayShenSha = toStringArray(root['dayShenSha']);
  data.yiJi = toStringArray(root['yiJi']);
  data.shenSha = toStringArray(root['shenSha']);
  return data;
}

/** 农历 / 节气 / 节假日 / 黄历查询入口。 */
export class Lunar {
  /**
   * 读取 rawfile/lunar_data.json 并初始化数据表。
   * 用同步读取保证 EntryAbility 调完 init 后页面立刻能查到数据；读取失败时 info() 返回 null。
   */
  static init(context: common.UIAbilityContext): void {
    try {
      const bytes: Uint8Array = context.resourceManager.getRawFileContentSync('lunar_data.json');
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeWithStream(bytes);
      const root: Record<string, Object> | null = parseJsonObject(text);
      if (root === null) {
        DATA = null;
        return;
      }
      DATA = parseLunarData(root);
    } catch (e) {
      DATA = null;
    }
  }

  /** 某天的农历 / 节气 / 节日 / 节假日 / 黄历；日期非法或数据不可用返回 null。 */
  static info(dateStr: string): LunarInfo | null {
    const data: LunarData | null = DATA;
    if (data === null) {
      return null;
    }
    try {
      return buildInfo(data, dateStr);
    } catch (e) {
      return null;
    }
  }

  /**
   * 从 dateStr（含当天）起向后找第一个节日，最多找 days 天（默认 30）。
   * 节日口径与 info().festivals 一致（公历节日 + 农历节日 + 除夕 / 寒食 / 春社 / 秋社）。
   */
  static nextFestival(dateStr: string, days?: number): LunarFestival | null {
    const data: LunarData | null = DATA;
    if (data === null) {
      return null;
    }
    const parsed: Ymd | null = parseDate(dateStr);
    if (parsed === null) {
      return null;
    }
    const span: number = days === undefined || days === null ? 30 : Math.max(1, Math.floor(days));
    for (let i = 0; i < span; i += 1) {
      const ms: number = parsed.ms + i * DAY_MS;
      const d: Date = new Date(ms);
      const ds: string = formatDate(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate());
      const core: DayCore | null = computeDay(data, ds);
      if (core !== null && core.festivals.length > 0) {
        const festival: LunarFestival = { name: core.festivals[0], date: ds, days: i };
        return festival;
      }
    }
    return null;
  }

  /** 某天的节气名；非节气日或日期非法返回 ''。 */
  static termOn(dateStr: string): string {
    const data: LunarData | null = DATA;
    const parsed: Ymd | null = parseDate(dateStr);
    if (data === null || parsed === null) {
      return '';
    }
    return getTermOn(data, parsed.year, parsed.month, parsed.day);
  }

  /** 某天的法定节假日名；非节假日返回 ''。 */
  static holidayOn(dateStr: string): string {
    const data: LunarData | null = DATA;
    const parsed: Ymd | null = parseDate(dateStr);
    if (data === null || parsed === null) {
      return '';
    }
    const entry: Object | undefined = data.holidays[dateStr];
    if (entry === undefined || entry === null) {
      return '';
    }
    const items: Object[] = asArray(entry);
    return items.length >= 1 ? asString(items[0], '') : '';
  }

  /** 某天是否工作日（节假日表外按周末判断）；数据不可用时也按周末判断。 */
  static isWorkday(dateStr: string): boolean {
    const parsed: Ymd | null = parseDate(dateStr);
    if (parsed === null) {
      return false;
    }
    const data: LunarData | null = DATA;
    if (data === null) {
      const weekday: number = new Date(parsed.ms).getUTCDay();
      return weekday !== 0 && weekday !== 6;
    }
    const core: DayCore | null = computeDay(data, dateStr);
    if (core === null) {
      const weekday: number = new Date(parsed.ms).getUTCDay();
      return weekday !== 0 && weekday !== 6;
    }
    return core.isWorkday;
  }
}
