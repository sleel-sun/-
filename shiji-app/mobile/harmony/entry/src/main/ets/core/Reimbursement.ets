/**
 * 报销明细：筛选、行模型与 CSV 导出（对齐 Web 端 src/reimbursement.js / Android Reimbursement.kt）。
 *
 * 导出文件带 UTF-8 BOM + CRLF 换行，Excel / WPS 直接双击即可正确显示中文。
 */
import { AppState, Attachment, Project, Transaction } from './Models';
import { endOfMonth, isValidDate, monthKey, pad2, roundMoney, todayStr } from './DateUtils';

/** 报销明细表的列顺序（与 Web / iOS / Android 保持一致）。 */
export const REIMBURSEMENT_COLUMNS: string[] = ['序号', '日期', '分类', '项目', '标签', '备注', '金额（元）', '附件'];

/** 一行报销明细（页面表格与 CSV 共用同一份数据）。 */
export interface ReimbursementRow {
  /** 序号，从 1 开始 */
  index: number;
  /** 账目日期 YYYY-MM-DD */
  date: string;
  /** 分类 */
  category: string;
  /** 项目名称；未关联项目时为空串（CSV 里显示「未关联项目」） */
  project: string;
  /** 项目 id；未关联为 null */
  projectId: string | null;
  /** 标签 */
  tags: string[];
  /** 备注 */
  note: string;
  /** 附件文件名（写入 CSV「附件」列） */
  attachments: string[];
  /** 金额（元，正数） */
  amount: number;
}

/** 报销统计区间（闭区间）。 */
export interface ReimbursementRange {
  from: string;
  to: string;
}

/** 报销汇总。 */
export interface ReimbursementSummary {
  count: number;
  total: number;
}

/** 账本月份校验：YYYY-MM 且该月 1 日是合法日期。 */
function isMonthKey(value: string): boolean {
  if (!/^\d{4}-\d{2}$/.test(value)) {
    return false;
  }
  return isValidDate(`${value}-01`);
}

/**
 * 默认报销区间：账本月份的第一天到该月最后一天；若为本月则到今天为止。
 * month 为 null 或格式非法时回退到 today 所在月份。
 */
export function defaultReimbursementRange(month: string | null, today?: string): ReimbursementRange {
  const safeToday: string = today !== undefined && today !== null && isValidDate(today) ? today : todayStr();
  const rawMonth: string = month === null || month === undefined ? '' : month;
  const key: string = isMonthKey(rawMonth) ? rawMonth : monthKey(safeToday);
  const from: string = `${key}-01`;
  const to: string = key === monthKey(safeToday) ? safeToday : endOfMonth(from);
  const range: ReimbursementRange = { from: from, to: to };
  return range;
}

/** 汇总所有支出账目里出现过的标签，按使用次数降序（页面筛选用）。 */
export function reimbursementTags(transactions: Transaction[]): string[] {
  const counts: Map<string, string> = new Map<string, string>();
  const order: string[] = [];
  const countMap: Map<string, number> = new Map<string, number>();
  const list: Transaction[] = transactions === null || transactions === undefined ? [] : transactions;
  for (let i = 0; i < list.length; i += 1) {
    const item: Transaction = list[i];
    if (item === null || item === undefined || item.type !== 'expense') {
      continue;
    }
    const tags: string[] = item.tags === null || item.tags === undefined ? [] : item.tags;
    for (let j = 0; j < tags.length; j += 1) {
      const name: string = String(tags[j] === null || tags[j] === undefined ? '' : tags[j]).trim();
      if (name === '') {
        continue;
      }
      const key: string = name.toLowerCase();
      const existing: number | undefined = countMap.get(key);
      if (existing === undefined) {
        countMap.set(key, 1);
        counts.set(key, name);
        order.push(key);
      } else {
        countMap.set(key, existing + 1);
      }
    }
  }
  // 先按使用次数降序，再按名称升序，保证结果稳定
  order.sort((a: string, b: string): number => {
    const ca: number = countMap.get(a) === undefined ? 0 : (countMap.get(a) as number);
    const cb: number = countMap.get(b) === undefined ? 0 : (countMap.get(b) as number);
    if (cb !== ca) {
      return cb - ca;
    }
    const na: string = counts.get(a) === undefined ? a : (counts.get(a) as string);
    const nb: string = counts.get(b) === undefined ? b : (counts.get(b) as string);
    return na.localeCompare(nb, 'zh');
  });
  const result: string[] = [];
  for (let i = 0; i < order.length; i += 1) {
    const name: string | undefined = counts.get(order[i]);
    result.push(name === undefined ? order[i] : name);
  }
  return result;
}

/** 汇总条数与金额。 */
export function reimbursementSummary(rows: ReimbursementRow[]): ReimbursementSummary {
  let total: number = 0;
  for (let i = 0; i < rows.length; i += 1) {
    total += Number(rows[i].amount) || 0;
  }
  const summary: ReimbursementSummary = { count: rows.length, total: roundMoney(total) };
  return summary;
}

/**
 * 报销筛选：只取支出账目，日期闭区间；projectId 非空时只看该项目，month 为空或非法时看当前月。
 * 结果按日期、录入时间升序排列。
 */
export function reimbursementRows(
  state: AppState,
  projectId: string | null,
  month: string | null
): ReimbursementRow[] {
  const range: ReimbursementRange = defaultReimbursementRange(month);
  const wantedProject: string = projectId === null || projectId === undefined ? '' : projectId;
  const projects: Project[] = state === null || state === undefined || state.projects === null ? [] : state.projects;
  const transactions: Transaction[] =
    state === null || state === undefined || state.transactions === null ? [] : state.transactions;

  const picked: Transaction[] = [];
  for (let i = 0; i < transactions.length; i += 1) {
    const item: Transaction = transactions[i];
    if (item === null || item === undefined || item.type !== 'expense') {
      continue;
    }
    if (!isValidDate(item.date) || item.date < range.from || item.date > range.to) {
      continue;
    }
    if (wantedProject !== '' && item.projectId !== wantedProject) {
      continue;
    }
    picked.push(item);
  }
  // 复制后排序，避免改动 Store 里的原数组
  picked.sort((a: Transaction, b: Transaction): number => {
    if (a.date !== b.date) {
      return a.date < b.date ? -1 : 1;
    }
    return (Number(a.createdAt) || 0) - (Number(b.createdAt) || 0);
  });

  const rows: ReimbursementRow[] = [];
  for (let i = 0; i < picked.length; i += 1) {
    const item: Transaction = picked[i];
    let projectName: string = '';
    if (item.projectId !== null && item.projectId !== undefined && item.projectId !== '') {
      for (let j = 0; j < projects.length; j += 1) {
        if (projects[j].id === item.projectId) {
          projectName = projects[j].name;
          break;
        }
      }
    }
    const tags: string[] = [];
    const rawTags: string[] = item.tags === null || item.tags === undefined ? [] : item.tags;
    for (let j = 0; j < rawTags.length; j += 1) {
      tags.push(String(rawTags[j] === null || rawTags[j] === undefined ? '' : rawTags[j]));
    }
    const row: ReimbursementRow = {
      index: i + 1,
      date: item.date,
      category: item.category === null || item.category === undefined ? '' : item.category,
      project: projectName,
      projectId: item.projectId === null || item.projectId === undefined || item.projectId === '' ? null : item.projectId,
      tags: tags,
      note: item.note === null || item.note === undefined ? '' : item.note,
      attachments: (item.attachments === null || item.attachments === undefined ? [] : item.attachments)
        .map((attachment: Attachment): string => attachment === null || attachment === undefined ? '' :
          String(attachment.name === null || attachment.name === undefined ? '' : attachment.name).trim())
        .filter((name: string): boolean => name !== ''),
      amount: roundMoney(Number(item.amount) || 0)
    };
    rows.push(row);
  }
  return rows;
}

/** CSV 单元格：含逗号、引号、换行或首尾空白时用双引号包裹，引号翻倍；可选防公式注入前缀。 */
function csvCell(value: string, protectFormula: boolean): string {
  let text: string = value === null || value === undefined ? '' : String(value);
  if (protectFormula && /^[=+\-@\t\r]/.test(text)) {
    text = `'${text}`;
  }
  if (/[",\r\n]/.test(text) || /^\s|\s$/.test(text)) {
    return `"${text.replace(/"/g, '""')}"`;
  }
  return text;
}

/** 导出时间：本地时间 YYYY-MM-DD HH:mm。 */
function formatExportTime(now: Date): string {
  const d: Date = now instanceof Date ? now : new Date();
  if (!isFinite(d.getTime())) {
    return '';
  }
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())} ${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

/** 导出文件名：报销明细表_开始_结束[_项目名].csv，去掉文件名非法字符。 */
export function reimbursementFileName(from: string, to: string, projectName?: string): string {
  const raw: string = projectName === undefined || projectName === null ? '' : projectName;
  const safe: string = raw.trim().replace(/[\\/:*?"<>|\s]+/g, '_').replace(/^_+|_+$/g, '');
  return `报销明细表_${from}_${to}${safe !== '' ? `_${safe}` : ''}.csv`;
}

/**
 * 生成报销明细表 CSV 文本（已带 UTF-8 BOM 与 CRLF 换行）。
 * 列与 Web 端一致；第 3 行用「项目」标注筛选范围（本端按项目筛选，Web 端按标签筛选）。
 */
export function reimbursementCsv(state: AppState, projectId: string | null, month: string | null): string {
  const rows: ReimbursementRow[] = reimbursementRows(state, projectId, month);
  const range: ReimbursementRange = defaultReimbursementRange(month);
  const wantedProject: string = projectId === null || projectId === undefined ? '' : projectId;
  let projectLabel: string = '全部项目';
  if (wantedProject !== '') {
    const projects: Project[] = state === null || state === undefined || state.projects === null ? [] : state.projects;
    for (let i = 0; i < projects.length; i += 1) {
      if (projects[i].id === wantedProject) {
        projectLabel = projects[i].name;
        break;
      }
    }
  }

  const lines: string[] = [];
  lines.push('报销明细表');
  lines.push(`统计范围,${csvCell(range.from, false)} 至 ${csvCell(range.to, false)}`);
  lines.push(`项目,${csvCell(projectLabel, true)}`);
  lines.push(`导出时间,${csvCell(formatExportTime(new Date()), false)}`);
  lines.push(',');
  lines.push(REIMBURSEMENT_COLUMNS.join(','));
  for (let i = 0; i < rows.length; i += 1) {
    const row: ReimbursementRow = rows[i];
    const cells: string[] = [
      csvCell(String(row.index), false),
      csvCell(row.date, false),
      csvCell(row.category, true),
      csvCell(row.project !== '' ? row.project : '未关联项目', true),
      csvCell(row.tags.join(' '), true),
      csvCell(row.note, true),
      (Number(row.amount) || 0).toFixed(2),
      csvCell(row.attachments.join('、'), true)
    ];
    lines.push(cells.join(','));
  }
  const summary: ReimbursementSummary = reimbursementSummary(rows);
  lines.push(`合计（${summary.count} 笔）,,,,,,${summary.total.toFixed(2)},`);
  // 带 BOM，Excel 打开时按 UTF-8 识别中文
  return `\uFEFF${lines.join('\r\n')}`;
}
