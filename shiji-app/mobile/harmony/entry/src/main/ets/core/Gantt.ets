/**
 * 甘特图布局与任务排期（逐行对照 Web 端 src/model.js 的 buildGanttLayout 一族函数）。
 *
 * 坐标约定：offset = 距离布局 start 的天数，span = 持续天数（含首尾两天）。
 * 布局范围会把项目起止日期与任务起止日期都包进去，并向两侧各留 pad 天。
 */
import { Project, Task } from './Models';
import { addDays, diffDays, isValidDate, todayStr } from './DateUtils';

/** 甘特图缩放档位对应的每日像素宽度。 */
export interface GanttZoomWidths {
  day: number;
  week: number;
}
export const GANTT_ZOOM_DAY_WIDTH: GanttZoomWidths = { day: 34, week: 14 };

/** 日期闭区间（起止都有效且 start <= end）。 */
export interface DateRange {
  start: string;
  end: string;
}

/** 一根任务条。 */
export interface GanttBar {
  /** 任务 id */
  id: string;
  /** 任务标题 */
  title: string;
  /** 任务开始日期 YYYY-MM-DD */
  start: string;
  /** 任务结束日期 YYYY-MM-DD */
  end: string;
  /** 项目颜色（十六进制） */
  color: string;
  /** 是否已完成 */
  done: boolean;
  /** 所属项目 id */
  projectId: string;
  /** 所在行号（rows 下标） */
  row: number;
}

/** 甘特图的一行（一个项目）。 */
export interface GanttRow {
  projectId: string;
  name: string;
  color: string;
  /** 项目起止日期（已合并任务范围） */
  start: string;
  end: string;
  bars: GanttBar[];
}

/** 甘特图整体布局结果。 */
export interface GanttLayout {
  /** 布局起始日期 */
  start: string;
  /** 布局结束日期（含） */
  end: string;
  /** 每一天的日期串，长度 = diffDays(start, end) + 1 */
  days: string[];
  /** 每个项目一行（无有效日期的项目不占行） */
  rows: GanttRow[];
  /** 每日像素宽度 */
  dayWidth: number;
  /** 时间轴总宽度（像素） */
  totalWidth: number;
  /** 今天在 days 里的下标；不在范围内时夹到首尾 */
  todayIndex: number;
}

/** 任务的起止日期；两个日期都无效时返回 null，只有一个有效时另一侧补齐。 */
function taskDateBounds(task: Task): DateRange | null {
  if (task === null || task === undefined) {
    return null;
  }
  const start: string = isValidDate(task.startDate) ? (task.startDate as string) : '';
  const end: string = isValidDate(task.endDate) ? (task.endDate as string) : '';
  if (start === '' && end === '') {
    return null;
  }
  const a: string = start !== '' ? start : end;
  const b: string = end !== '' ? end : start;
  const range: DateRange = { start: a, end: b < a ? a : b };
  return range;
}

/** 项目的起止日期：项目自身起止日期与全部任务日期的并集；都没有时返回 null。 */
export function projectDateRange(project: Project): DateRange | null {
  if (project === null || project === undefined) {
    return null;
  }
  let start: string = isValidDate(project.startDate) ? project.startDate : '';
  let end: string = isValidDate(project.endDate) ? project.endDate : '';
  if (start !== '' && end !== '' && end < start) {
    end = start;
  }
  const tasks: Task[] = project.tasks === null || project.tasks === undefined ? [] : project.tasks;
  for (let i = 0; i < tasks.length; i += 1) {
    const bounds: DateRange | null = taskDateBounds(tasks[i]);
    if (bounds === null) {
      continue;
    }
    if (start === '' || bounds.start < start) {
      start = bounds.start;
    }
    if (end === '' || bounds.end > end) {
      end = bounds.end;
    }
  }
  if (start === '' && end === '') {
    return null;
  }
  const a: string = start !== '' ? start : end;
  const b: string = end !== '' ? end : start;
  const range: DateRange = { start: a, end: b < a ? a : b };
  return range;
}

/**
 * 新任务默认排期：接在项目里已有任务的最晚结束日之后；
 * 若已到项目末尾，则尽量向前借用（至少给 1 天），再不够就落在项目最后一天。
 */
export function nextTaskRange(tasks: Task[], startDate: string, endDate: string): DateRange | null {
  if (!isValidDate(startDate) || !isValidDate(endDate)) {
    return null;
  }
  const list: Task[] = tasks === null || tasks === undefined ? [] : tasks;
  const projectEnd: string = endDate < startDate ? startDate : endDate;
  let cursor: string = startDate;
  for (let i = 0; i < list.length; i += 1) {
    const bounds: DateRange | null = taskDateBounds(list[i]);
    if (bounds === null) {
      continue;
    }
    const next: string = addDays(bounds.end, 1);
    if (next > cursor) {
      cursor = next;
    }
  }
  if (cursor > projectEnd) {
    const tail: string = addDays(projectEnd, -1);
    cursor = tail < startDate ? startDate : tail;
  }
  const twoDaysLater: string = addDays(cursor, 1);
  const range: DateRange = { start: cursor, end: twoDaysLater > projectEnd ? projectEnd : twoDaysLater };
  return range;
}

/**
 * 自动排期：只处理没有日期的任务，把它们均匀铺在「最晚已有任务之后 → 项目结束」的窗口里；
 * 已完成的排前面；窗口放不下时从项目开始日重新铺。返回新数组，不修改入参。
 */
export function autoScheduleTasks(project: Project): Task[] {
  if (project === null || project === undefined) {
    return [];
  }
  const tasks: Task[] = project.tasks === null || project.tasks === undefined ? [] : project.tasks;
  const start: string = project.startDate;
  const end: string = project.endDate;
  // 拷贝一份任务（浅拷贝），保持字段原样，只改日期
  const copied: Task[] = [];
  for (let i = 0; i < tasks.length; i += 1) {
    const t: Task = tasks[i];
    const clone: Task = {
      id: t.id,
      title: t.title,
      done: t.done,
      completedAt: t.completedAt,
      startDate: t.startDate,
      endDate: t.endDate
    };
    copied.push(clone);
  }
  if (!isValidDate(start) || !isValidDate(end) || end < start) {
    return copied;
  }

  // 收集需要排期的任务下标
  const pendingIndexes: number[] = [];
  let latestEnd: string = '';
  for (let i = 0; i < copied.length; i += 1) {
    const bounds: DateRange | null = taskDateBounds(copied[i]);
    if (bounds === null) {
      pendingIndexes.push(i);
    } else if (latestEnd === '' || bounds.end > latestEnd) {
      latestEnd = bounds.end;
    }
  }
  if (pendingIndexes.length === 0) {
    return copied;
  }
  // 已完成的任务优先排，其余保持原顺序
  pendingIndexes.sort((a: number, b: number): number => {
    const da: number = copied[a].done ? 1 : 0;
    const db: number = copied[b].done ? 1 : 0;
    if (db !== da) {
      return db - da;
    }
    return a - b;
  });

  let windowStart: string = start;
  if (latestEnd !== '') {
    const afterLatest: string = addDays(latestEnd, 1);
    if (afterLatest <= end) {
      windowStart = afterLatest;
    }
  }
  let windowDays: number = diffDays(windowStart, end) + 1;
  if (windowDays < pendingIndexes.length) {
    windowStart = start;
    windowDays = diffDays(start, end) + 1;
  }
  const count: number = pendingIndexes.length;
  for (let order = 0; order < count; order += 1) {
    const idx: number = pendingIndexes[order];
    let rangeStart: string = '';
    let rangeEnd: string = '';
    if (windowDays >= count) {
      const offset: number = Math.floor((order * windowDays) / count);
      const nextOffset: number = Math.floor(((order + 1) * windowDays) / count);
      rangeStart = addDays(windowStart, offset);
      rangeEnd = addDays(windowStart, Math.max(offset, nextOffset - 1));
    } else {
      const offset: number = Math.min(windowDays - 1, Math.floor((order * windowDays) / count));
      rangeStart = addDays(windowStart, offset);
      rangeEnd = rangeStart;
    }
    copied[idx].startDate = rangeStart;
    copied[idx].endDate = rangeEnd;
  }
  return copied;
}

/** 把下标夹到 [0, totalDays - 1]。 */
function clampIndex(value: number, totalDays: number): number {
  if (totalDays <= 0) {
    return 0;
  }
  if (value < 0) {
    return 0;
  }
  if (value > totalDays - 1) {
    return totalDays - 1;
  }
  return value;
}

/**
 * 构建甘特图布局。
 * @param projects 项目列表（无有效日期的项目不占行）
 * @param today 今天 YYYY-MM-DD，默认 DateUtils.todayStr()
 * @param zoom 'day' | 'week'，默认 'day'
 */
export function buildGanttLayout(projects: Project[], today?: string, zoom?: string): GanttLayout {
  const list: Project[] = projects === null || projects === undefined ? [] : projects;
  const todayDate: string = today !== undefined && today !== null && isValidDate(today) ? today : todayStr();
  const zoomKey: string = zoom === 'week' ? 'week' : 'day';
  const dayZoom: boolean = zoomKey !== 'week';
  const dayWidth: number = dayZoom ? 34 : 14;
  const pad: number = dayZoom ? 3 : 7;
  const minSpan: number = dayZoom ? 28 : 49;

  // 先算每个项目的范围，顺便得出全局范围
  const ranges: (DateRange | null)[] = [];
  let start: string = '';
  let end: string = '';
  for (let i = 0; i < list.length; i += 1) {
    const range: DateRange | null = projectDateRange(list[i]);
    ranges.push(range);
    if (range === null) {
      continue;
    }
    if (start === '' || range.start < start) {
      start = range.start;
    }
    if (end === '' || range.end > end) {
      end = range.end;
    }
  }
  // 没有任何有效日期时，围绕今天给出一段默认窗口
  if (start === '' || end === '') {
    start = addDays(todayDate, -pad);
    end = addDays(todayDate, 30 + pad);
  }
  start = addDays(start, -pad);
  end = addDays(end, pad);
  if (todayDate < start) {
    start = addDays(todayDate, -pad);
  }
  if (todayDate > end) {
    end = addDays(todayDate, pad);
  }
  if (diffDays(start, end) + 1 < minSpan) {
    end = addDays(start, minSpan - 1);
  }
  const totalDays: number = diffDays(start, end) + 1;

  const days: string[] = [];
  for (let i = 0; i < totalDays; i += 1) {
    days.push(addDays(start, i));
  }

  const rows: GanttRow[] = [];
  for (let i = 0; i < list.length; i += 1) {
    const project: Project = list[i];
    const range: DateRange | null = ranges[i];
    if (range === null) {
      continue;
    }
    const rowIndex: number = rows.length;
    const color: string = project.color === null || project.color === undefined ? '' : project.color;
    const tasks: Task[] = project.tasks === null || project.tasks === undefined ? [] : project.tasks;
    const bars: GanttBar[] = [];
    for (let j = 0; j < tasks.length; j += 1) {
      const bounds: DateRange | null = taskDateBounds(tasks[j]);
      if (bounds === null) {
        continue;
      }
      const bar: GanttBar = {
        id: tasks[j].id,
        title: tasks[j].title,
        start: bounds.start,
        end: bounds.end,
        color: color,
        done: tasks[j].done === true,
        projectId: project.id,
        row: rowIndex
      };
      bars.push(bar);
    }
    const row: GanttRow = {
      projectId: project.id,
      name: project.name,
      color: color,
      start: range.start,
      end: range.end,
      bars: bars
    };
    rows.push(row);
  }

  const layout: GanttLayout = {
    start: start,
    end: end,
    days: days,
    rows: rows,
    dayWidth: dayWidth,
    totalWidth: totalDays * dayWidth,
    todayIndex: clampIndex(diffDays(start, todayDate), totalDays)
  };
  return layout;
}
