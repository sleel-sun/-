import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  LUNAR_RANGE,
  isLunarSupported,
  lunarData,
  lunarDate,
  lunarDayBrief,
  lunarDayFull,
} from '../src/lunar.js';

const brief = (date) => lunarDayBrief(date);
const full = (date) => lunarDayFull(date);

test('轻量信息：农历、节气、周末与相邻节气', () => {
  const day = brief('2026-12-26');
  assert.equal(day.date, '2026-12-26');
  assert.equal(day.weekday, 6);
  assert.equal(day.weekdayName, '星期六');
  assert.equal(day.supported, true);
  assert.equal(day.shortLabel, '十八');
  assert.equal(day.term, '');
  assert.equal(day.holiday, null);
  assert.equal(day.isRest, true);
  assert.equal(day.isWorkday, false);
  assert.equal(day.badge, '');
  assert.deepEqual(day.festivals, []);
  assert.deepEqual(day.lunar, {
    year: 2026,
    month: 11,
    day: 18,
    isLeap: false,
    yearGanZhi: '丙午',
    zodiac: '马',
    monthGanZhi: '庚子',
    dayGanZhi: '甲戌',
    monthName: '冬',
    monthLabel: '冬月',
    dayName: '十八',
    text: '冬月十八',
  });
  assert.deepEqual(day.prevTerm, { name: '冬至', date: '2026-12-22', days: 4 });
  assert.deepEqual(day.nextTerm, { name: '小寒', date: '2027-01-05', days: 10 });
});

test('节气：当天命中、相邻节气天数与跨年', () => {
  const winter = brief('2026-12-22');
  assert.equal(winter.term, '冬至');
  assert.equal(winter.shortLabel, '冬至');
  assert.equal(winter.lunar.text, '冬月十四');
  assert.deepEqual(winter.prevTerm, { name: '大雪', date: '2026-12-07', days: 15 });
  assert.deepEqual(winter.nextTerm, { name: '小寒', date: '2027-01-05', days: 14 });

  const snow = brief('2026-12-07');
  assert.equal(snow.term, '大雪');
  assert.equal(snow.shortLabel, '大雪');
  assert.equal(snow.lunar.text, '十月廿九');

  const qingming = brief('2026-04-05');
  assert.equal(qingming.term, '清明');
  assert.equal(qingming.shortLabel, '清明');
  assert.equal(qingming.holiday.name, '清明节');
});

test('节假日：休/班徽标与调休工作日', () => {
  const nationalDay = brief('2026-10-01');
  assert.equal(nationalDay.shortLabel, '国庆节');
  assert.equal(nationalDay.badge, '休');
  assert.equal(nationalDay.isRest, true);
  assert.deepEqual(nationalDay.holiday, { name: '国庆节', isWork: false });
  assert.deepEqual(nationalDay.festivals, ['国庆节']);

  const adjustedWorkday = brief('2026-10-10');
  assert.equal(adjustedWorkday.weekday, 6);
  assert.equal(adjustedWorkday.shortLabel, '国庆节');
  assert.equal(adjustedWorkday.badge, '班');
  assert.equal(adjustedWorkday.isRest, false);
  assert.equal(adjustedWorkday.isWorkday, true);
  assert.deepEqual(adjustedWorkday.holiday, { name: '国庆节', isWork: true });
  assert.deepEqual(adjustedWorkday.festivals, []);

  assert.equal(brief('2027-01-01').badge, '休');
  assert.equal(brief('2026-06-19').shortLabel, '端午节');
  assert.equal(brief('2026-06-19').badge, '休');
});

test('农历节日与除夕、寒食节', () => {
  const newYearEve = brief('2026-02-16');
  assert.equal(newYearEve.shortLabel, '春节');
  assert.equal(newYearEve.lunar.text, '腊月廿九');
  assert.ok(newYearEve.lunarFestivals.includes('除夕'));
  assert.ok(newYearEve.festivals.includes('除夕'));
  assert.equal(newYearEve.badge, '休');

  const springFestival = brief('2026-02-17');
  assert.equal(springFestival.shortLabel, '春节');
  assert.equal(springFestival.lunar.text, '正月初一');
  assert.deepEqual(springFestival.lunarFestivals, ['春节']);

  const coldFood = brief('2026-04-04');
  assert.equal(coldFood.shortLabel, '清明节');
  assert.ok(coldFood.lunarOtherFestivals.includes('寒食节'));
  assert.ok(coldFood.festivals.includes('寒食节'));

  assert.equal(brief('2026-10-18').shortLabel, '重阳节');
  assert.equal(brief('2026-08-19').shortLabel, '七夕节');
  assert.equal(brief('2026-12-24').shortLabel, '平安夜');
  assert.equal(brief('2026-12-25').shortLabel, '圣诞节');
});

test('闰月与每月初一显示月名', () => {
  const leap = brief('2025-07-25');
  assert.equal(leap.lunar.text, '闰六月初一');
  assert.equal(leap.lunar.isLeap, true);
  assert.equal(leap.lunar.month, 6);
  assert.equal(leap.lunar.monthLabel, '六月');
  assert.equal(leap.shortLabel, '闰六月');

  const leapAlmanac = full('2025-07-25').almanac;
  assert.equal(leapAlmanac.monthTai, '');
  assert.equal(leapAlmanac.dayGanZhi, '乙未');

  const winterFirst = brief('2026-12-09');
  assert.equal(winterFirst.lunar.text, '冬月初一');
  assert.equal(winterFirst.lunar.monthLabel, '冬月');
  assert.equal(winterFirst.shortLabel, '冬月');
});

test('黄历：2026-12-26 完整字段', () => {
  const almanac = full('2026-12-26').almanac;
  assert.ok(almanac);
  assert.deepEqual(almanac.yi, [
    '纳采', '订盟', '祭祀', '祈福', '求嗣', '塑绘', '解除', '拆卸',
    '修造', '动土', '竖柱', '上梁', '安门', '置产', '开池', '掘井',
    '纳畜', '安床', '栽种', '造畜稠', '破土', '移柩', '立碑',
  ]);
  assert.deepEqual(almanac.ji, [
    '嫁娶', '开市', '出火', '进人口', '入殓', '赴任', '入宅', '移徙', '出行', '安葬',
  ]);
  assert.deepEqual(almanac.jiShen, ['月恩', '四相', '时阳', '生气']);
  assert.deepEqual(almanac.xiongSha, ['五虚', '八风', '九空', '往亡', '天刑']);
  assert.equal(almanac.chong, '辰');
  assert.equal(almanac.chongGan, '戊');
  assert.equal(almanac.chongGanTie, '己');
  assert.equal(almanac.chongShengXiao, '龙');
  assert.equal(almanac.chongDesc, '(戊辰)龙');
  assert.equal(almanac.sha, '北');
  assert.equal(almanac.tianShen, '天刑');
  assert.equal(almanac.tianShenType, '黑道');
  assert.equal(almanac.tianShenLuck, '凶');
  assert.equal(almanac.zhiXing, '开');
  assert.equal(almanac.naYin, '山头火');
  assert.equal(almanac.pengZuGan, '甲不开仓财物耗散');
  assert.equal(almanac.pengZuZhi, '戌不吃犬作怪上床');
  assert.equal(almanac.xi, '东北');
  assert.equal(almanac.fu, '正北');
  assert.equal(almanac.fuAlt, '东南');
  assert.equal(almanac.cai, '东北');
  assert.equal(almanac.yangGui, '西南');
  assert.equal(almanac.yinGui, '东北');
  assert.equal(almanac.tai, '占门栖 外西南');
  assert.equal(almanac.monthTai, '占灶炉');
  assert.equal(almanac.taiSui, '正南');
  assert.equal(almanac.taiSuiMonth, '西南');
  assert.equal(almanac.taiSuiYear, '正南');
  assert.equal(almanac.xiu, '胃');
  assert.equal(almanac.xiuLuck, '吉');
  assert.equal(almanac.wuXingGan, '木');
  assert.equal(almanac.wuXingZhi, '土');
});

test('黄历：冬至与国庆节取值', () => {
  const winter = full('2026-12-22').almanac;
  assert.deepEqual(winter.yi, ['破屋', '坏垣', '治病', '馀事勿取']);
  assert.deepEqual(winter.ji, ['移徙', '入宅']);
  assert.equal(winter.tianShen, '司命');
  assert.equal(winter.tianShenType, '黄道');
  assert.equal(winter.tianShenLuck, '吉');
  assert.equal(winter.zhiXing, '破');
  assert.equal(winter.naYin, '路旁土');
  assert.equal(winter.xiu, '室');
  assert.equal(winter.xiuLuck, '吉');
  assert.equal(winter.chong, '子');
  assert.equal(winter.chongDesc, '(甲子)鼠');
  assert.equal(winter.sha, '北');

  const nationalDay = full('2026-10-01').almanac;
  assert.deepEqual(nationalDay.yi, ['冠笄', '沐浴', '出行', '修造', '动土', '移徙', '入宅', '破土', '安葬']);
  assert.deepEqual(nationalDay.ji, ['嫁娶', '开市', '祭祀', '祈福', '斋醮', '纳采', '修坟']);
  assert.equal(nationalDay.tianShen, '白虎');
  assert.equal(nationalDay.tianShenType, '黑道');
  assert.equal(nationalDay.tianShenLuck, '凶');
  assert.equal(nationalDay.zhiXing, '闭');
  assert.equal(nationalDay.naYin, '大驿土');
  assert.equal(nationalDay.xiu, '奎');
  assert.equal(nationalDay.xiuLuck, '凶');
  assert.equal(nationalDay.chongDesc, '(壬寅)虎');
  assert.equal(nationalDay.sha, '南');
});

test('数据边界：1900–2101，表外不崩溃', () => {
  const first = brief('1900-01-01');
  assert.equal(first.supported, true);
  assert.equal(first.shortLabel, '元旦节');
  assert.equal(first.lunar.text, '腊月初一');
  assert.equal(first.prevTerm, null);
  assert.deepEqual(first.nextTerm, { name: '小寒', date: '1900-01-06', days: 5 });

  const last = brief('2101-12-31');
  assert.equal(last.supported, true);
  assert.equal(last.shortLabel, '十二');
  assert.equal(last.nextTerm, null);
  assert.deepEqual(last.prevTerm, { name: '冬至', date: '2101-12-22', days: 9 });

  const after = brief('2102-01-01');
  assert.equal(after.supported, false);
  assert.equal(after.shortLabel, '元旦节');
  assert.equal(after.lunar, null);
  assert.equal(after.nextTerm, null);
  assert.deepEqual(after.prevTerm, { name: '冬至', date: '2101-12-22', days: 10 });
  assert.equal(full('2102-01-01').almanac, undefined);

  const before = brief('1899-12-31');
  assert.equal(before.supported, false);
  assert.equal(before.shortLabel, '');
  assert.equal(before.prevTerm.name, '冬至');
  assert.deepEqual(before.nextTerm, { name: '小寒', date: '1900-01-06', days: 6 });

  assert.equal(brief('2103-06-01').prevTerm, null);
  assert.equal(brief('2103-06-01').nextTerm, null);
});

test('非法日期返回 null，支持范围判断', () => {
  for (const bad of ['', '2026-2-3', '2026-02-30', '2026-13-01', '2026-00-10', 'abc', null]) {
    assert.equal(lunarDayBrief(bad), null, `brief ${String(bad)}`);
    assert.equal(lunarDayFull(bad), null, `full ${String(bad)}`);
    assert.equal(lunarDate(bad), null, `lunar ${String(bad)}`);
    assert.equal(isLunarSupported(bad), false, `supported ${String(bad)}`);
  }
  assert.equal(isLunarSupported('1900-01-01'), true);
  assert.equal(isLunarSupported('2101-12-31'), true);
  assert.equal(isLunarSupported('1899-12-31'), false);
  assert.equal(isLunarSupported('2102-01-01'), false);
  assert.deepEqual(lunarDate('2026-12-26'), { year: 2026, month: 11, day: 18, isLeap: false });
  assert.deepEqual(LUNAR_RANGE, { minYear: 1900, maxYear: 2101, holidayMinYear: 2001, holidayMaxYear: 2027 });
});

test('移动端数据与网页端同源', async () => {
  const data = lunarData();
  const targets = [
    new URL('../mobile/ios/Shiji/LunarData.json', import.meta.url),
    new URL('../mobile/android/app/src/main/assets/lunar_data.json', import.meta.url),
    new URL('../mobile/harmony/entry/src/main/resources/rawfile/lunar_data.json', import.meta.url),
  ];
  for (const target of targets) {
    const parsed = JSON.parse(await readFile(target, 'utf8'));
    assert.equal(JSON.stringify(parsed), JSON.stringify(data), `mobile data out of sync: ${target.pathname}`);
  }
});

test('离线缓存与 macOS 渲染层清单包含农历模块', async () => {
  const sw = await readFile(new URL('../sw.js', import.meta.url), 'utf8');
  assert.match(sw, /'\.\/src\/lunar\.js'/);
  assert.match(sw, /'\.\/src\/lunar-data\.js'/);
  const verify = await readFile(new URL('../mac/scripts/verify.mjs', import.meta.url), 'utf8');
  assert.match(verify, /'src\/lunar\.js'/);
  assert.match(verify, /'src\/lunar-data\.js'/);
});
