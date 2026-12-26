#!/usr/bin/env node
/**
 * 生成 src/lunar-data.js：农历年表、节气、节假日与黄历查表数据。
 *
 * 数据由 lunar-javascript（MIT，https://github.com/6tail/lunar-javascript）离线计算，
 * 应用运行时不依赖该库。农历/节气/黄历算法为传统历法规则，数据表可直接复用。
 *
 * 用法：
 *   LUNAR_JS_PATH=/path/to/lunar-javascript/index.js node scripts/build-lunar-data.mjs
 *
 * 不设置 LUNAR_JS_PATH 时默认尝试 /tmp/lunar/package/index.js 与 node_modules 中的包。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = path.join(ROOT, 'src', 'lunar-data.js');

const LUNAR_MIN_YEAR = 1899;
const LUNAR_MAX_YEAR = 2101;
const SOLAR_MIN_YEAR = 1900;
const SOLAR_MAX_YEAR = 2101;
const HOLIDAY_MIN_YEAR = 2001;
const HOLIDAY_MAX_YEAR = 2027;

const TERM_NAMES = [
  '小寒', '大寒', '立春', '雨水', '惊蛰', '春分', '清明', '谷雨',
  '立夏', '小满', '芒种', '夏至', '小暑', '大暑', '立秋', '处暑',
  '白露', '秋分', '寒露', '霜降', '立冬', '小雪', '大雪', '冬至',
];

async function loadLunar() {
  const candidates = [
    process.env.LUNAR_JS_PATH,
    '/tmp/lunar/package/index.js',
    path.join(ROOT, 'node_modules', 'lunar-javascript', 'index.js'),
  ].filter(Boolean);
  for (const candidate of candidates) {
    if (!fs.existsSync(candidate)) continue;
    const mod = await import(pathToFileURL(candidate).href);
    return mod.default || mod;
  }
  throw new Error('找不到 lunar-javascript，请设置 LUNAR_JS_PATH');
}

const L = await loadLunar();
const { Solar, Lunar, LunarYear, LunarUtil: U, SolarUtil, HolidayUtil } = L;

/** 只保留已本地化为中文的键，跳过 {dz.zi} 这类模板键。 */
function zhDict(obj) {
  const out = {};
  for (const [key, value] of Object.entries(obj)) {
    if (key.includes('{')) continue;
    if (typeof value === 'string' && value.includes('{')) continue;
    out[key] = value;
  }
  return out;
}

function toMmdD(y, m, d) {
  return m * 100 + d;
}

/* ---------- 农历年表与春节 ---------- */
const years = [];
const cny = [];
for (let y = LUNAR_MIN_YEAR; y <= LUNAR_MAX_YEAR; y += 1) {
  const months = LunarYear.fromYear(y)
    .getMonths()
    .filter((month) => month.getYear() === y);
  const leap = months.find((month) => month.getMonth() < 0)?.getMonth() * -1 || 0;
  years.push([leap, ...months.map((month) => month.getDayCount())]);
  const solar = Lunar.fromYmd(y, 1, 1).getSolar();
  cny.push([solar.getMonth(), solar.getDay()]);
}

/* ---------- 二十四节气（按公历年，小寒…冬至） ---------- */
const terms = [];
for (let y = LUNAR_MIN_YEAR; y <= LUNAR_MAX_YEAR; y += 1) {
  const table = Solar.fromYmd(y, 6, 1).getLunar().getJieQiTable();
  const row = TERM_NAMES.map((name, index) => {
    // getJieQiTable() 的“冬至”是上一年冬至；本年冬至在 DONG_ZHI。
    const solar = index === 23 ? table.DONG_ZHI : table[name];
    if (!solar || solar.getYear() !== y) {
      throw new Error(`节气数据异常：${y} ${name}`);
    }
    return toMmdD(y, solar.getMonth(), solar.getDay());
  });
  terms.push(row);
}

/* ---------- 法定节假日与调休（2001–2027） ---------- */
const holidays = {};
for (let y = HOLIDAY_MIN_YEAR; y <= HOLIDAY_MAX_YEAR; y += 1) {
  for (const holiday of HolidayUtil.getHolidays(y) || []) {
    holidays[holiday.getDay()] = [holiday.getName(), holiday.isWork() ? 1 : 0];
  }
}

/* ---------- 黄历查表 ---------- */
const data = {
  minYear: SOLAR_MIN_YEAR,
  maxYear: SOLAR_MAX_YEAR,
  lunarMinYear: LUNAR_MIN_YEAR,
  lunarMaxYear: LUNAR_MAX_YEAR,
  years,
  cny,
  terms,
  termNames: TERM_NAMES,
  holidays,
  solarFestivals: SolarUtil.FESTIVAL,
  lunarFestivals: U.FESTIVAL,
  lunarOtherFestivals: U.OTHER_FESTIVAL,
  dayYiJi: U.DAY_YI_JI,
  dayShenSha: U.DAY_SHEN_SHA,
  yiJi: U.YI_JI,
  shenSha: U.SHEN_SHA,
  jiaZi: U.JIA_ZI,
  gan: U.GAN,
  zhi: U.ZHI,
  shengXiao: U.SHENGXIAO,
  chong: U.CHONG,
  chongGan: U.CHONG_GAN,
  chongGanTie: U.CHONG_GAN_TIE,
  sha: zhDict(U.SHA),
  tianShen: U.TIAN_SHEN,
  tianShenType: zhDict(U.TIAN_SHEN_TYPE),
  tianShenTypeLuck: zhDict(U.TIAN_SHEN_TYPE_LUCK),
  zhiTianShenOffset: zhDict(U.ZHI_TIAN_SHEN_OFFSET),
  zhiXing: U.ZHI_XING,
  naYin: zhDict(U.NAYIN),
  pengZuGan: U.PENGZU_GAN,
  pengZuZhi: U.PENGZU_ZHI,
  wuXingGan: zhDict(U.WU_XING_GAN),
  wuXingZhi: zhDict(U.WU_XING_ZHI),
  positionDesc: zhDict(U.POSITION_DESC),
  positionXi: U.POSITION_XI,
  positionYangGui: U.POSITION_YANG_GUI,
  positionYinGui: U.POSITION_YIN_GUI,
  positionFu: U.POSITION_FU,
  positionFu2: U.POSITION_FU_2,
  positionCai: U.POSITION_CAI,
  positionGan: U.POSITION_GAN,
  positionTaiDay: U.POSITION_TAI_DAY,
  positionTaiMonth: U.POSITION_TAI_MONTH,
  positionTaiSuiYear: U.POSITION_TAI_SUI_YEAR,
  xiu: zhDict(U.XIU),
  xiuLuck: zhDict(U.XIU_LUCK),
};

const header = `/**
 * 农历 / 节气 / 节假日 / 黄历查表数据。
 * 由 scripts/build-lunar-data.mjs 从 lunar-javascript 离线生成，请勿手改。
 * 覆盖范围：公历 ${SOLAR_MIN_YEAR}–${SOLAR_MAX_YEAR}，农历 ${LUNAR_MIN_YEAR}–${LUNAR_MAX_YEAR}，
 * 节假日 ${HOLIDAY_MIN_YEAR}–${HOLIDAY_MAX_YEAR}。
 */
`;

const body = `export const LUNAR_DATA = ${JSON.stringify(data)};
`;
fs.writeFileSync(OUT, header + body, 'utf8');

// 原生端（iOS / Android / HarmonyOS）直接读取同一份 JSON，保证各端历法结果一致。
const mobileTargets = [
  path.join(ROOT, 'mobile', 'ios', 'Shiji', 'LunarData.json'),
  path.join(ROOT, 'mobile', 'android', 'app', 'src', 'main', 'assets', 'lunar_data.json'),
  path.join(ROOT, 'mobile', 'harmony', 'entry', 'src', 'main', 'resources', 'rawfile', 'lunar_data.json'),
];
const mobileJson = JSON.stringify(data);
for (const target of mobileTargets) {
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.writeFileSync(target, mobileJson, 'utf8');
}

const kb = (Buffer.byteLength(header + body) / 1024).toFixed(1);
console.log(`已生成 ${path.relative(ROOT, OUT)}（${kb} KB）`);
console.log(`已同步原生端数据：${mobileTargets.map((target) => path.relative(ROOT, target)).join('、')}（${(Buffer.byteLength(mobileJson) / 1024).toFixed(1)} KB）`);
console.log(`农历年 ${years.length} 条，节气 ${terms.length} 年，节假日 ${Object.keys(holidays).length} 天`);
