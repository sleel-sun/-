// 示例数据：与 Web 端 src/model.js 的 seedState 对齐（项目 / 日程 / 账目 / 笔记）。
// 所有日期基于调用当天动态计算，首次启动时写入 state.json。

import {
  AppState,
  EventItem,
  Note,
  PROJECT_COLORS,
  Project,
  Settings,
  Task,
  Transaction,
} from './Models';
import { addDays, pad2, todayStr, uid } from './DateUtils';
import { normalizeAiSettings } from './Normalize';
import { ensureSyncState } from './SyncMerge';

const DAY: number = 24 * 60 * 60 * 1000;

interface TaskSeed {
  title: string;
  done: boolean;
  startOffset: number;
  endOffset: number;
}

interface ProjectSeed {
  name: string;
  description: string;
  color: string;
  status: string;
  budget: number;
  startOffset: number;
  endOffset: number;
  tasks: TaskSeed[];
}

interface EventSeed {
  date: string;
  start: string;
  end: string;
  title: string;
  projectId: string | null;
  note: string;
  done: boolean;
  allDay: boolean;
}

interface TransactionSeed {
  type: string;
  amount: number;
  category: string;
  date: string;
  note: string;
  projectId: string | null;
}

interface NoteSeed {
  title: string;
  collection: string;
  tags: string[];
  pinned: boolean;
  content: string;
}

function taskSeed(title: string, done: boolean, startOffset: number, endOffset: number): TaskSeed {
  return { title: title, done: done, startOffset: startOffset, endOffset: endOffset };
}

function eventSeed(
  date: string,
  start: string,
  end: string,
  title: string,
  projectId: string | null,
  note: string,
  done: boolean,
  allDay: boolean = false,
): EventSeed {
  return {
    date: date,
    start: start,
    end: end,
    title: title,
    projectId: projectId,
    note: note,
    done: done,
    allDay: allDay,
  };
}

function transactionSeed(
  type: string,
  amount: number,
  category: string,
  date: string,
  note: string,
  projectId: string | null,
): TransactionSeed {
  return {
    type: type,
    amount: amount,
    category: category,
    date: date,
    note: note,
    projectId: projectId,
  };
}

function noteSeed(title: string, collection: string, tags: string[], pinned: boolean, content: string): NoteSeed {
  return {
    title: title,
    collection: collection,
    tags: tags,
    pinned: pinned,
    content: content,
  };
}

// 生成示例状态（每次调用都会生成新的 uid 与时间戳）
export function seedState(): AppState {
  const now: Date = new Date();
  const today: string = todayStr();
  const year: number = Number(today.slice(0, 4));
  const month: number = Number(today.slice(5, 7));
  const day: number = Number(today.slice(8, 10));
  const daysInMonth: number = new Date(year, month, 0).getDate();
  const currentDay = (target: number): string => {
    const clamped: number = Math.min(daysInMonth, Math.max(1, target));
    return `${year}-${pad2(month)}-${pad2(clamped)}`;
  };
  const back = (days: number): string => currentDay(day - days);
  const base: number = now.getTime();

  /* ---------- 项目 ---------- */
  const projectSeeds: ProjectSeed[] = [
    {
      name: '作品集改版',
      description: '整理案例、重写介绍页，月底前完成新版上线。',
      color: PROJECT_COLORS[0],
      status: 'active',
      budget: 4500,
      startOffset: -8,
      endOffset: 18,
      tasks: [
        taskSeed('梳理个人介绍文案', true, -8, -7),
        taskSeed('收集 3 个代表项目', true, -6, -4),
        taskSeed('重写首页信息结构', false, 2, 5),
        taskSeed('优化项目详情页', false, 6, 10),
        taskSeed('移动端适配与检查', false, 11, 15),
      ],
    },
    {
      name: '冬日京都旅行',
      description: '五天四晚的慢旅行：住宿、签证、路线和预算一次理清。',
      color: PROJECT_COLORS[1],
      status: 'active',
      budget: 12000,
      startOffset: -12,
      endOffset: 30,
      tasks: [
        taskSeed('确定旅行日期与预算', true, -12, -10),
        taskSeed('预订京都住宿', true, -9, -7),
        taskSeed('整理签证申请材料', false, -2, 2),
        taskSeed('购买旅行保险', false, 3, 6),
        taskSeed('制作每日行程清单', false, 10, 14),
      ],
    },
    {
      name: '半程马拉松计划',
      description: '十二周训练周期，目标是在春天完成第一场半马。',
      color: PROJECT_COLORS[2],
      status: 'paused',
      budget: 1600,
      startOffset: -5,
      endOffset: 45,
      tasks: [
        taskSeed('选择训练计划', true, -5, -4),
        taskSeed('购置合适的跑鞋', false, -2, 1),
        taskSeed('完成 12 次轻松跑', false, 2, 25),
        taskSeed('尝试一次 10 公里', false, 26, 32),
      ],
    },
    {
      name: '书房焕新',
      description: '把杂物清出去，留一个能安静阅读和工作的角落。',
      color: PROJECT_COLORS[3],
      status: 'done',
      budget: 3000,
      startOffset: -30,
      endOffset: -3,
      tasks: [
        taskSeed('清空旧书桌', true, -30, -27),
        taskSeed('安装墙面置物架', true, -24, -20),
        taskSeed('整理线材与抽屉', true, -15, -12),
        taskSeed('更换护眼台灯', true, -8, -4),
      ],
    },
  ];

  const projects: Project[] = [];
  for (let i = 0; i < projectSeeds.length; i++) {
    const seed: ProjectSeed = projectSeeds[i];
    const tasks: Task[] = [];
    for (let j = 0; j < seed.tasks.length; j++) {
      const ts: TaskSeed = seed.tasks[j];
      tasks.push({
        id: uid('task'),
        title: ts.title,
        done: ts.done,
        completedAt: null,
        startDate: addDays(today, ts.startOffset),
        endDate: addDays(today, ts.endOffset),
      });
    }
    projects.push({
      id: uid('p'),
      name: seed.name,
      description: seed.description,
      color: seed.color,
      status: seed.status,
      budget: seed.budget,
      startDate: addDays(today, seed.startOffset),
      endDate: addDays(today, seed.endOffset),
      tasks: tasks,
      createdAt: base - (projectSeeds.length - i) * DAY,
      location: null,
    });
  }

  const portfolio: Project = projects[0];
  const trip: Project = projects[1];
  const running: Project = projects[2];
  const study: Project = projects[3];

  /* ---------- 日程 ---------- */
  const eventSeeds: EventSeed[] = [
    eventSeed(today, '09:30', '10:15', '晨间复盘与今日规划', null, '回看本周重点，列出三件要事。', true),
    eventSeed(today, '16:00', '17:00', '作品集首页评审', portfolio.id, '重点确认首屏信息和作品排序。', false),
    eventSeed(today, '19:30', '20:15', '5 公里轻松跑', running.id, '保持轻松配速，跑完记得拉伸。', false),
    eventSeed(addDays(today, 1), '10:00', '11:00', '整理签证申请材料', trip.id, '护照、照片、行程单和在职证明。', false),
    eventSeed(addDays(today, 2), '15:00', '16:00', '机票比价与预订', trip.id, '对比直飞和转机方案，优先看退改政策。', false),
    eventSeed(addDays(today, 3), '09:00', '11:30', '作品集内页排版', portfolio.id, '先完成两个核心项目的详情页。', false),
    eventSeed(addDays(today, 5), '00:00', '23:59', '京都旅行签证递签', trip.id, '出发前检查材料是否齐全。', false, true),
    eventSeed(addDays(today, 7), '19:00', '20:00', '和朋友通电话', null, '聊聊近况，也确认一下春节安排。', false),
    eventSeed(addDays(today, -1), '18:30', '19:30', '超市采购与备餐', study.id, '补充一周的早餐和水果。', true),
    eventSeed(addDays(today, -2), '14:00', '15:00', '旧书桌挂售', study.id, '拍照、量尺寸、写上取货方式。', true),
  ];

  const events: EventItem[] = [];
  for (let i = 0; i < eventSeeds.length; i++) {
    const es: EventSeed = eventSeeds[i];
    events.push({
      id: uid('e'),
      title: es.title,
      date: es.date,
      start: es.start,
      end: es.end,
      allDay: es.allDay,
      reminder: 15,
      projectId: es.projectId,
      note: es.note,
      done: es.done,
      completedAt: null,
      createdAt: base - i * 60000,
    });
  }

  /* ---------- 账目 ---------- */
  const transactionSeeds: TransactionSeed[] = [
    transactionSeed('expense', 32.5, '餐饮', back(0), '午餐 · 牛肉面', null),
    transactionSeed('expense', 6, '交通', back(0), '地铁通勤', null),
    transactionSeed('expense', 268, '购物', back(1), '跑鞋折扣', running.id),
    transactionSeed('expense', 48, '餐饮', back(2), '周末早午餐', null),
    transactionSeed('expense', 89, '学习', back(3), '设计类电子书', portfolio.id),
    transactionSeed('expense', 1800, '居住', back(4), '本月房租', null),
    transactionSeed('expense', 1200, '其他', back(5), '京都住宿定金', trip.id),
    transactionSeed('expense', 42, '交通', back(7), '机场快线', null),
    transactionSeed('expense', 126, '餐饮', back(8), '朋友聚餐', null),
    transactionSeed('expense', 68, '娱乐', back(10), '电影票', null),
    transactionSeed('expense', 45, '购物', back(12), '桌面收纳盒', study.id),
    transactionSeed('expense', 199, '学习', back(14), '作品集模板', portfolio.id),
    transactionSeed('income', 18500, '工资', currentDay(Math.min(day, 5)), '上月工资', null),
    transactionSeed('income', 1200, '兼职', currentDay(Math.max(1, day - 8)), 'Logo 设计尾款', portfolio.id),
    transactionSeed('income', 86.4, '理财', currentDay(Math.max(1, day - 3)), '货币基金收益', null),
  ];

  const transactions: Transaction[] = [];
  for (let i = 0; i < transactionSeeds.length; i++) {
    const ts: TransactionSeed = transactionSeeds[i];
    transactions.push({
      id: uid('t'),
      type: ts.type,
      amount: ts.amount,
      category: ts.category,
      date: ts.date,
      projectId: ts.projectId,
      tags: [],
      note: ts.note,
      attachments: [],
      createdAt: base - i * 60000,
    });
  }

  /* ---------- 笔记 ---------- */
  const noteSeeds: NoteSeed[] = [
    noteSeed('每周复盘模板', '工作方法', ['复盘', '模板'], true, `## 这周做成了什么

- 完成了 3 件原计划里的事
- 记下每件事的产出，而不是忙碌感

## 卡在哪里

> 把「没做完」写清楚：是没时间、没想清楚，还是等别人回复？

## 下周只做三件事

1. 最重要的一件
2. 推进一件长期事项
3. 留一件给自己`),
    noteSeed('界面排版检查清单', '设计笔记', ['设计', '清单'], false, `## 发布前逐条过一遍

- 一屏里只有一个主操作
- 数字用等宽字体，表格列不跳动
- 空状态要有下一步动作，而不只是「暂无数据」
- 标题层级用字号和字重区分，不靠装饰
- 深色模式重新看一遍对比度

## 间距

- 页面外边距 24px 起，卡片内边距 20px
- 同一组控件内间距一致，组与组之间留出明显空档`),
    noteSeed('《设计中的设计》摘录', '读书摘录', ['读书', '设计'], false, `> 设计不是一种技能，而是捕捉事物本质的感觉能力和洞察能力。

几个印象深的点：

1. 把已知的事物陌生化，再重新设计
2. 留白不是空，是让对方参与
3. 技术到位之后，判断力才是分水岭

**下一步**：把书中「日常用品再设计」的思路用到当前的首页改版。`),
    noteSeed('京都四天路线草稿', '生活灵感', ['旅行', '京都'], false, `## 第一天 · 东山

- 上午：清水寺，早去避开人流
- 下午：二年坂、三年坂慢慢走
- 晚上：先斗町附近找一家小店

## 第二天 · 岚山

1. 竹林小径
2. 天龙寺
3. 保津川边坐一会儿

\`\`\`
出发前检查：护照、转换插头、IC 卡、雨伞
\`\`\``),
  ];

  const notes: Note[] = [];
  for (let i = 0; i < noteSeeds.length; i++) {
    const ns: NoteSeed = noteSeeds[i];
    notes.push({
      id: uid('n'),
      title: ns.title,
      content: ns.content,
      collection: ns.collection,
      projectId: '',
      tags: ns.tags.slice(),
      attachments: [],
      pinned: ns.pinned,
      createdAt: base - (i + 2) * DAY - i * 3600000,
      updatedAt: base - i * 21600000,
    });
  }

  const settings: Settings = {
    monthlyBudget: 6500,
    theme: 'light',
    defaultReminder: 15,
    desktopNotify: true,
    reminderSound: true,
    weather: null,
    ai: normalizeAiSettings(null),
  };

  const state: AppState = {
    version: 1,
    settings: settings,
    projects: projects,
    events: events,
    transactions: transactions,
    notes: notes,
    sync: {
      revisions: {},
      tombstones: {},
      settingsUpdatedAt: 0,
    },
  };
  ensureSyncState(state);
  return state;
}
