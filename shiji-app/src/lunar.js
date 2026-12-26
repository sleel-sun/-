/**
 * 农历 / 节气 / 节假日 / 黄历引擎。
 *
 * 只依赖 src/lunar-data.js 的查表数据，不引入任何运行时依赖。
 * 日期统一使用本地日历字符串 YYYY-MM-DD，内部以 UTC 毫秒做日期运算，避免夏令时误差。
 * 覆盖范围与数据表一致：公历 1900–2101，节假日 2001–2027（表外年份仅按周末判断）。
 */
import { LUNAR_DATA as DATA } from './lunar-data.js';

const DAY_MS = 86400000;

const GAN = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
const ZHI = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
const SHENG_XIAO = ['鼠', '牛', '虎', '兔', '龙', '蛇', '马', '羊', '猴', '鸡', '狗', '猪'];
const MONTH_NAMES = ['', '正', '二', '三', '四', '五', '六', '七', '八', '九', '十', '冬', '腊'];
const DAY_NAMES = [
  '', '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
  '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
  '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十',
];
const TERM_NAMES = DATA.termNames;
const WEEKDAY_NAMES = ['日', '一', '二', '三', '四', '五', '六'];

const DATE_RE = /^(\d{4})-(\d{2})-(\d{2})$/;

/** 甲子序号：gan * 12 + zhi -> 0..59。 */
const JIA_ZI_INDEX = new Int8Array(120).fill(-1);
for (let i = 0; i < 60; i += 1) {
  JIA_ZI_INDEX[(i % 10) * 12 + (i % 12)] = i;
}

export const LUNAR_RANGE = {
  minYear: DATA.minYear,
  maxYear: DATA.maxYear,
  holidayMinYear: 2001,
  holidayMaxYear: 2027,
};

function parseDate(dateStr) {
  const match = DATE_RE.exec(String(dateStr || ''));
  if (!match) return null;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  const ms = Date.UTC(year, month - 1, day);
  const check = new Date(ms);
  if (check.getUTCFullYear() !== year || check.getUTCMonth() !== month - 1 || check.getUTCDate() !== day) {
    return null;
  }
  return { year, month, day, ms };
}

function formatDate(year, month, day) {
  return `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

function daysBetween(aMs, bMs) {
  return Math.round((bMs - aMs) / DAY_MS);
}

function pad2(n) {
  return n < 10 ? `0${n}` : String(n);
}

function hex2(n) {
  return n.toString(16).toUpperCase().padStart(2, '0');
}

/** 公历日期的儒略日（正午）。 */
function julianDayNoon(year, month, day) {
  const a = Math.floor((14 - month) / 12);
  const y = year + 4800 - a;
  const m = month + 12 * a - 3;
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

/** 某公历年第 i 个节气（0=小寒 … 23=冬至）的日期值 YYYYMMDD。 */
function termValue(year, index) {
  const row = DATA.terms[year - DATA.lunarMinYear];
  if (!row) return null;
  const v = row[index];
  const month = Math.floor(v / 100);
  const day = v % 100;
  return year * 10000 + month * 100 + day;
}

function termDateParts(year, index) {
  const row = DATA.terms[year - DATA.lunarMinYear];
  if (!row) return null;
  const v = row[index];
  if (v === undefined) return null;
  return { year, month: Math.floor(v / 100), day: v % 100 };
}

function getTermOn(year, month, day) {
  const row = DATA.terms[year - DATA.lunarMinYear];
  if (!row) return '';
  const value = month * 100 + day;
  for (let i = 0; i < row.length; i += 1) {
    if (row[i] === value) return TERM_NAMES[i];
  }
  return '';
}

function getAdjacentTerms(year, month, day) {
  const value = year * 10000 + month * 100 + day;
  let next = null;
  let prev = null;

  for (let i = 0; i < 24; i += 1) {
    const tv = termValue(year, i);
    if (tv !== null && tv > value) {
      const parts = termDateParts(year, i);
      next = { name: TERM_NAMES[i], date: formatDate(parts.year, parts.month, parts.day), days: 0 };
      break;
    }
  }
  for (let i = 23; i >= 0; i -= 1) {
    const tv = termValue(year, i);
    if (tv !== null && tv < value) {
      const parts = termDateParts(year, i);
      prev = { name: TERM_NAMES[i], date: formatDate(parts.year, parts.month, parts.day), days: 0 };
      break;
    }
  }

  if (!next) {
    const nextYear = year + 1;
    const parts =
      nextYear >= DATA.minYear && nextYear <= DATA.maxYear ? termDateParts(nextYear, 0) : null;
    if (parts) next = { name: TERM_NAMES[0], date: formatDate(parts.year, parts.month, parts.day), days: 0 };
  }
  if (!prev) {
    const prevYear = year - 1;
    const parts =
      prevYear >= DATA.minYear && prevYear <= DATA.maxYear ? termDateParts(prevYear, 23) : null;
    if (parts) prev = { name: TERM_NAMES[23], date: formatDate(parts.year, parts.month, parts.day), days: 0 };
  }

  const nowMs = Date.UTC(year, month - 1, day);
  if (next) next.days = daysBetween(nowMs, parseDate(next.date).ms);
  if (prev) prev.days = daysBetween(parseDate(prev.date).ms, nowMs);
  return { next, prev };
}

/** 公历 -> 农历。返回 { year, month, day, isLeap } 或 null（超出数据表）。 */
function solarToLunar(year, month, day) {
  if (year < DATA.minYear || year > DATA.maxYear) return null;
  const dateMs = Date.UTC(year, month - 1, day);

  let lunarYear = year;
  let cny = DATA.cny[lunarYear - DATA.lunarMinYear];
  if (month < cny[0] || (month === cny[0] && day < cny[1])) lunarYear -= 1;
  if (lunarYear < DATA.lunarMinYear || lunarYear > DATA.lunarMaxYear) return null;

  cny = DATA.cny[lunarYear - DATA.lunarMinYear];
  const startMs = Date.UTC(lunarYear, cny[0] - 1, cny[1]);
  let offset = daysBetween(startMs, dateMs);

  const entry = DATA.years[lunarYear - DATA.lunarMinYear];
  if (!entry) return null;
  const leap = entry[0];
  const lengths = entry.slice(1);
  let index = 0;
  while (index < lengths.length && offset >= lengths[index]) {
    offset -= lengths[index];
    index += 1;
  }
  if (index >= lengths.length) return null;

  let lunarMonth;
  let isLeap = false;
  if (leap > 0 && index === leap) {
    lunarMonth = leap;
    isLeap = true;
  } else if (leap > 0 && index > leap) {
    lunarMonth = index;
  } else {
    lunarMonth = index + 1;
  }
  return { year: lunarYear, month: lunarMonth, day: offset + 1, isLeap };
}

function jiaZiIndex(ganIndex, zhiIndex) {
  return JIA_ZI_INDEX[ganIndex * 12 + zhiIndex];
}

function jiaZiIndexFromGanZhi(ganZhi) {
  const gan = GAN.indexOf(ganZhi[0]);
  const zhi = ZHI.indexOf(ganZhi[1]);
  if (gan < 0 || zhi < 0) return 0;
  return jiaZiIndex(gan, zhi);
}

/** 日干支与月干支上下文（月干支按节气、年干支按立春）。 */
function getGanZhiContext(year, month, day) {
  const offset = julianDayNoon(year, month, day) - 11;
  const dayGanIndex = ((offset % 10) + 10) % 10;
  const dayZhiIndex = ((offset % 12) + 12) % 12;

  const value = year * 10000 + month * 100 + day;
  const liChun = termValue(year, 2);
  let gzYear;
  let monthIndex;
  if (value >= liChun) {
    gzYear = year;
    monthIndex = 0;
    for (let i = 4; i <= 22; i += 2) {
      if (value >= termValue(year, i)) monthIndex += 1;
      else break;
    }
  } else {
    gzYear = year - 1;
    monthIndex = value >= termValue(year, 0) ? 11 : 10;
  }

  const yearGanIndexByLiChun = (((gzYear - 4) % 10) + 10) % 10;
  const yearZhiIndexByLiChun = (((gzYear - 4) % 12) + 12) % 12;
  const monthOffset = ((((yearGanIndexByLiChun % 5) + 1) * 2) % 10);
  const monthGanIndex = (monthIndex + monthOffset) % 10;
  const monthZhiIndex = (monthIndex + 2) % 12;

  return {
    dayGanIndex,
    dayZhiIndex,
    monthGanIndex,
    monthZhiIndex,
    yearGanIndexByLiChun,
    yearZhiIndexByLiChun,
    dayGanZhi: GAN[dayGanIndex] + ZHI[dayZhiIndex],
    monthGanZhi: GAN[monthGanIndex] + ZHI[monthZhiIndex],
  };
}

/* ---------- 宜忌 ---------- */
function getDayYi(monthGanZhi, dayGanZhi) {
  const list = [];
  const day = hex2(jiaZiIndexFromGanZhi(dayGanZhi));
  const month = hex2(jiaZiIndexFromGanZhi(monthGanZhi));
  let right = DATA.dayYiJi;
  let index = right.indexOf(`${day}=`);
  while (index > -1) {
    right = right.substring(index + 3);
    let left = right;
    if (left.indexOf('=') > -1) left = left.substring(0, left.indexOf('=') - 2);
    const months = left.substring(0, left.indexOf(':'));
    let matched = false;
    for (let i = 0; i < months.length; i += 2) {
      if (months.substring(i, i + 2) === month) {
        matched = true;
        break;
      }
    }
    if (matched) {
      let ys = left.substring(left.indexOf(':') + 1);
      ys = ys.substring(0, ys.indexOf(','));
      for (let i = 0; i < ys.length; i += 2) {
        list.push(DATA.yiJi[parseInt(ys.substring(i, i + 2), 16)]);
      }
      break;
    }
    index = right.indexOf(`${day}=`);
  }
  if (list.length < 1) list.push(DATA.shenSha[0]);
  return list;
}

function getDayJi(monthGanZhi, dayGanZhi) {
  const list = [];
  const day = hex2(jiaZiIndexFromGanZhi(dayGanZhi));
  const month = hex2(jiaZiIndexFromGanZhi(monthGanZhi));
  let right = DATA.dayYiJi;
  let index = right.indexOf(`${day}=`);
  while (index > -1) {
    right = right.substring(index + 3);
    let left = right;
    if (left.indexOf('=') > -1) left = left.substring(0, left.indexOf('=') - 2);
    const months = left.substring(0, left.indexOf(':'));
    let matched = false;
    for (let i = 0; i < months.length; i += 2) {
      if (months.substring(i, i + 2) === month) {
        matched = true;
        break;
      }
    }
    if (matched) {
      const js = left.substring(left.indexOf(',') + 1);
      for (let i = 0; i < js.length; i += 2) {
        list.push(DATA.yiJi[parseInt(js.substring(i, i + 2), 16)]);
      }
      break;
    }
    index = right.indexOf(`${day}=`);
  }
  if (list.length < 1) list.push(DATA.shenSha[0]);
  return list;
}

/* ---------- 吉神 / 凶煞 ---------- */
function getShenSha(monthZhiIndex, dayGanZhi, good) {
  const list = [];
  let m = monthZhiIndex - 2;
  if (m < 0) m += 12;
  const dayHex = hex2(jiaZiIndexFromGanZhi(dayGanZhi));
  const table = DATA.dayShenSha[m];
  if (table) {
    const matcher = new RegExp(`;${dayHex}(.[^;]*)`).exec(table);
    if (matcher) {
      const data = matcher[1];
      for (let i = 0; i < data.length; i += 2) {
        const n = parseInt(data.substring(i, i + 2), 16);
        if (good ? n < 60 : n >= 60) list.push(DATA.shenSha[n + 1]);
      }
    }
  }
  if (list.length < 1) list.push(DATA.shenSha[0]);
  return list;
}

function positionDesc(key) {
  return DATA.positionDesc[key] || key;
}

function getTaiSui(dayGanZhi, jiaZi, yearZhiIndexByLiChun) {
  // 甲子、丙子、戊子、庚子、壬子五旬的前六日，分别值震、离、中、兑、坎；
  // 其余日按年支取太岁方位。
  const group = Math.floor(jiaZi / 12);
  const within = jiaZi % 12;
  const byDay = ['震', '离', '中', '兑', '坎'];
  if (group < 5 && within <= 5) return byDay[group];
  return DATA.positionTaiSuiYear[yearZhiIndexByLiChun] || '中';
}

/* ---------- 主入口 ---------- */
function buildDay(dateStr, withAlmanac) {
  const parsed = parseDate(dateStr);
  if (!parsed) return null;
  const { year, month, day } = parsed;
  const weekday = new Date(parsed.ms).getUTCDay();

  const lunar = solarToLunar(year, month, day);
  const term = getTermOn(year, month, day);
  const { next: nextTerm, prev: prevTerm } = getAdjacentTerms(year, month, day);

  const solarFestivals = DATA.solarFestivals[`${month}-${day}`]
    ? [DATA.solarFestivals[`${month}-${day}`]]
    : [];
  const lunarFestivals = lunar && !lunar.isLeap
    ? [DATA.lunarFestivals[`${lunar.month}-${lunar.day}`]].filter(Boolean)
    : [];
  const lunarOtherFestivals = lunar && !lunar.isLeap
    ? [...(DATA.lunarOtherFestivals[`${lunar.month}-${lunar.day}`] || [])]
    : [];

  const nextDayMs = parsed.ms + DAY_MS;
  const nextDate = new Date(nextDayMs);
  const nextY = nextDate.getUTCFullYear();
  const nextM = nextDate.getUTCMonth() + 1;
  const nextD = nextDate.getUTCDate();
  const nextLunar = solarToLunar(nextY, nextM, nextD);

  // 除夕：腊月廿九/三十，且次日进入下一农历年。
  if (lunar && lunar.month === 12 && lunar.day >= 29 && nextLunar && nextLunar.year !== lunar.year) {
    lunarFestivals.push('除夕');
  }
  // 寒食节：清明前一日。
  if (getTermOn(nextY, nextM, nextD) === '清明') lunarOtherFestivals.push('寒食节');
  // 春社 / 秋社：立春、立秋后第 40 + (4 - 日干序) 天。
  for (const [termIndex, name] of [[2, '春社'], [14, '秋社']]) {
    const termParts = termDateParts(year, termIndex);
    if (!termParts) continue;
    const termMs = Date.UTC(termParts.year, termParts.month - 1, termParts.day);
    const jdn = julianDayNoon(termParts.year, termParts.month, termParts.day);
    const termGanIndex = (((jdn - 11) % 10) + 10) % 10;
    let offset = 4 - termGanIndex;
    if (offset < 0) offset += 10;
    if (termMs + (offset + 40) * DAY_MS === parsed.ms) lunarOtherFestivals.push(name);
  }

  const holidayEntry = DATA.holidays[dateStr];
  const holiday = holidayEntry
    ? { name: holidayEntry[0], isWork: holidayEntry[1] === 1 }
    : null;
  const isRest = holiday ? !holiday.isWork : weekday === 0 || weekday === 6;
  const isWorkday = !isRest;
  const badge = holiday ? (holiday.isWork ? '班' : '休') : '';

  const ctx = lunar ? getGanZhiContext(year, month, day) : null;
  const lunarInfo = lunar
    ? {
        year: lunar.year,
        month: lunar.month,
        day: lunar.day,
        isLeap: lunar.isLeap,
        yearGanZhi: GAN[(((lunar.year - 4) % 10) + 10) % 10] + ZHI[(((lunar.year - 4) % 12) + 12) % 12],
        zodiac: SHENG_XIAO[(((lunar.year - 4) % 12) + 12) % 12],
        monthGanZhi: ctx.monthGanZhi,
        dayGanZhi: ctx.dayGanZhi,
        monthName: MONTH_NAMES[lunar.month],
        monthLabel: lunar.month === 1 ? '正月' : lunar.month === 11 ? '冬月' : lunar.month === 12 ? '腊月' : `${MONTH_NAMES[lunar.month]}月`,
        dayName: DAY_NAMES[lunar.day],
        text: `${lunar.isLeap ? '闰' : ''}${
          lunar.month === 1 ? '正月' : lunar.month === 11 ? '冬月' : lunar.month === 12 ? '腊月' : `${MONTH_NAMES[lunar.month]}月`
        }${DAY_NAMES[lunar.day]}`,
      }
    : null;

  let shortLabel = '';
  if (term) shortLabel = term;
  else if (holiday) shortLabel = holiday.name;
  else if (solarFestivals.length) shortLabel = solarFestivals[0];
  else if (lunarFestivals.length) shortLabel = lunarFestivals[0];
  else if (lunarOtherFestivals.length) shortLabel = lunarOtherFestivals[0];
  else if (lunarInfo) {
    shortLabel = lunarInfo.day === 1
      ? `${lunar.isLeap ? '闰' : ''}${lunarInfo.monthLabel}`
      : lunarInfo.dayName;
  }

  const result = {
    date: dateStr,
    weekday,
    weekdayName: `星期${WEEKDAY_NAMES[weekday]}`,
    supported: Boolean(lunarInfo),
    lunar: lunarInfo,
    term,
    nextTerm,
    prevTerm,
    solarFestivals,
    lunarFestivals,
    lunarOtherFestivals,
    festivals: [...new Set([...solarFestivals, ...lunarFestivals, ...lunarOtherFestivals])],
    holiday,
    isRest,
    isWorkday,
    badge,
    shortLabel,
  };

  if (withAlmanac && lunar && ctx) {
    const jiaZi = jiaZiIndex(ctx.dayGanIndex, ctx.dayZhiIndex);
    const monthZhi = ZHI[ctx.monthZhiIndex];
    const tianShenOffset = DATA.zhiTianShenOffset[monthZhi] ?? 0;
    const tianShen = DATA.tianShen[((ctx.dayZhiIndex + tianShenOffset) % 12) + 1];
    const tianShenType = DATA.tianShenType[tianShen] || '';
    const tianShenLuck = DATA.tianShenTypeLuck[tianShenType] || '';
    const zhiXing = DATA.zhiXing[((ctx.dayZhiIndex - ctx.monthZhiIndex + 12) % 12) + 1];
    const chongZhi = DATA.chong[ctx.dayZhiIndex];
    const chongShengXiao = SHENG_XIAO[ZHI.indexOf(chongZhi)] || '';
    const dayGanZhi = ctx.dayGanZhi;
    const monthGanZhi = ctx.monthGanZhi;
    const dayGan = GAN[ctx.dayGanIndex];
    const dayZhi = ZHI[ctx.dayZhiIndex];
    const monthTaiSuiIndex = (ctx.monthZhiIndex - 2 + 12) % 12;
    const monthTaiSui = ['艮', DATA.positionGan[ctx.monthGanIndex], '坤', '巽'][monthTaiSuiIndex % 4];

    result.almanac = {
      dayGanZhi,
      monthGanZhi,
      yi: getDayYi(monthGanZhi, dayGanZhi),
      ji: getDayJi(monthGanZhi, dayGanZhi),
      jiShen: getShenSha(ctx.monthZhiIndex, dayGanZhi, true),
      xiongSha: getShenSha(ctx.monthZhiIndex, dayGanZhi, false),
      chong: chongZhi,
      chongGan: DATA.chongGan[ctx.dayGanIndex],
      chongGanTie: DATA.chongGanTie[ctx.dayGanIndex],
      chongShengXiao,
      chongDesc: `(${DATA.chongGan[ctx.dayGanIndex]}${chongZhi})${chongShengXiao}`,
      sha: DATA.sha[dayZhi] || '',
      tianShen,
      tianShenType,
      tianShenLuck,
      zhiXing,
      naYin: DATA.naYin[dayGanZhi] || '',
      pengZuGan: DATA.pengZuGan[ctx.dayGanIndex + 1] || '',
      pengZuZhi: DATA.pengZuZhi[ctx.dayZhiIndex + 1] || '',
      xi: positionDesc(DATA.positionXi[ctx.dayGanIndex + 1]),
      fu: positionDesc(DATA.positionFu2[ctx.dayGanIndex + 1]),
      fuAlt: positionDesc(DATA.positionFu[ctx.dayGanIndex + 1]),
      cai: positionDesc(DATA.positionCai[ctx.dayGanIndex + 1]),
      yangGui: positionDesc(DATA.positionYangGui[ctx.dayGanIndex + 1]),
      yinGui: positionDesc(DATA.positionYinGui[ctx.dayGanIndex + 1]),
      tai: DATA.positionTaiDay[jiaZi] || '',
      monthTai: lunar.isLeap ? '' : DATA.positionTaiMonth[lunar.month - 1] || '',
      taiSui: positionDesc(getTaiSui(dayGanZhi, jiaZi, ctx.yearZhiIndexByLiChun)),
      taiSuiMonth: positionDesc(monthTaiSui),
      taiSuiYear: positionDesc(DATA.positionTaiSuiYear[ctx.yearZhiIndexByLiChun] || '中'),
      xiu: DATA.xiu[`${dayZhi}${weekday}`] || '',
      xiuLuck: '',
      wuXingGan: DATA.wuXingGan[dayGan] || '',
      wuXingZhi: DATA.wuXingZhi[dayZhi] || '',
    };
    result.almanac.xiuLuck = DATA.xiuLuck[result.almanac.xiu] || '';
  }

  return result;
}

/** 日历格使用的轻量信息：农历、节气、节日、节假日、休/班。 */
export function lunarDayBrief(dateStr) {
  return buildDay(dateStr, false);
}

/** 当天详情：在轻量信息基础上附加完整黄历。 */
export function lunarDayFull(dateStr) {
  return buildDay(dateStr, true);
}

/** 仅取农历（无黄历）；超出范围返回 null。 */
export function lunarDate(dateStr) {
  const parsed = parseDate(dateStr);
  if (!parsed) return null;
  return solarToLunar(parsed.year, parsed.month, parsed.day);
}

/** 判断日期是否在农历数据覆盖范围内。 */
export function isLunarSupported(dateStr) {
  const parsed = parseDate(dateStr);
  if (!parsed) return false;
  return parsed.year >= DATA.minYear && parsed.year <= DATA.maxYear;
}

/** 给移动端/测试用的原始数据（只读）。 */
export function lunarData() {
  return DATA;
}

export const LUNAR_MONTH_NAMES = MONTH_NAMES;
export const LUNAR_DAY_NAMES = DAY_NAMES;
export const LUNAR_TERM_NAMES = TERM_NAMES;
export { GAN, ZHI, SHENG_XIAO, pad2 };
