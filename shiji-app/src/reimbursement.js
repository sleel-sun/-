import { endOfMonth, isDateStr, monthKey, pad2, roundMoney } from './model.js';

/** 报销明细表的列顺序（与 iOS / Android 原生端保持一致）。 */
export const REIMBURSEMENT_COLUMNS = [
  '序号',
  '日期',
  '分类',
  '项目',
  '标签',
  '备注',
  '金额（元）',
  '附件',
];

/** 汇总所有支出账目里出现过的标签，按使用次数降序，用于报销筛选下拉。 */
export function reimbursementTags(transactions) {
  const counts = new Map();
  for (const item of Array.isArray(transactions) ? transactions : []) {
    if (!item || item.type !== 'expense') continue;
    for (const raw of item.tags || []) {
      const name = String(raw ?? '').trim();
      if (!name) continue;
      const key = name.toLowerCase();
      const existing = counts.get(key);
      if (existing) existing.count += 1;
      else counts.set(key, { name, count: 1 });
    }
  }
  return [...counts.values()]
    .sort((a, b) => b.count - a.count || a.name.localeCompare(b.name, 'zh'))
    .map((item) => item.name);
}

/** 默认报销区间：当前账本月份的第一天到该月最后一天；若为本月则到今天是止。 */
export function defaultReimbursementRange(month, today) {
  const key = /^\d{4}-\d{2}$/.test(String(month || '')) ? month : monthKey(today);
  const from = `${key}-01`;
  const to = key === monthKey(today) ? today : endOfMonth(from);
  return { from, to };
}

/** 报销筛选：只取支出，日期闭区间，标签为空表示全部支出；按日期、录入时间升序。 */
export function filterReimbursements(transactions, { from = '', to = '', tag = '' } = {}) {
  if (!isDateStr(from) || !isDateStr(to) || from > to) return [];
  const wanted = String(tag || '').trim().toLowerCase();
  return (Array.isArray(transactions) ? transactions : [])
    .filter(
      (item) =>
        item &&
        item.type === 'expense' &&
        isDateStr(item.date) &&
        item.date >= from &&
        item.date <= to,
    )
    .filter(
      (item) =>
        !wanted ||
        (item.tags || []).some((value) => String(value ?? '').trim().toLowerCase() === wanted),
    )
    .slice()
    .sort(
      (a, b) =>
        a.date.localeCompare(b.date) || (Number(a.createdAt) || 0) - (Number(b.createdAt) || 0),
    );
}

export function reimbursementSummary(list) {
  const items = Array.isArray(list) ? list : [];
  const total = items.reduce((sum, item) => sum + (Number(item.amount) || 0), 0);
  return { count: items.length, total: roundMoney(total) };
}

/** 明细行附件列：文件名列表，多个附件用顿号分隔；没有附件时为空。 */
export function reimbursementAttachmentNames(item) {
  return (Array.isArray(item?.attachments) ? item.attachments : [])
    .map((attachment) => String(attachment?.name ?? '').trim())
    .filter(Boolean)
    .join('、');
}

function csvCell(value, protectFormula = false) {
  let text = String(value ?? '');
  if (protectFormula && /^[=+\-@\t\r]/.test(text)) text = `'${text}`;
  if (/[",\r\n]/.test(text) || /^\s|\s$/.test(text)) return `"${text.replace(/"/g, '""')}"`;
  return text;
}

export function formatExportTime(date = new Date()) {
  const d = date instanceof Date ? date : new Date(date);
  if (!Number.isFinite(d.getTime())) return '';
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())} ${pad2(d.getHours())}:${pad2(
    d.getMinutes(),
  )}`;
}

export function reimbursementFileName({ from = '', to = '', tag = '' } = {}) {
  const safeTag = String(tag || '')
    .trim()
    .replace(/[\\/:*?"<>|\s]+/g, '_')
    .replace(/^_+|_+$/g, '');
  return `报销明细表_${from}_${to}${safeTag ? `_${safeTag}` : ''}.csv`;
}

/** 生成报销明细表 CSV 文本（不含 BOM，下载时由调用方补 \uFEFF）。 */
export function buildReimbursementCsv(list, { from = '', to = '', tag = '', projectName, now = new Date() } = {}) {
  const items = Array.isArray(list) ? list : [];
  const lookup = typeof projectName === 'function' ? projectName : () => '';
  const lines = [];
  lines.push('报销明细表');
  lines.push(`统计范围,${csvCell(from)} 至 ${csvCell(to)}`);
  lines.push(`标签,${csvCell(tag || '全部支出', true)}`);
  lines.push(`导出时间,${csvCell(formatExportTime(now))}`);
  lines.push(',');
  lines.push(REIMBURSEMENT_COLUMNS.join(','));
  items.forEach((item, index) => {
    const project = item.projectId ? String(lookup(item.projectId) || '') : '';
    lines.push(
      [
        csvCell(index + 1),
        csvCell(item.date),
        csvCell(item.category, true),
        csvCell(project || '未关联项目', true),
        csvCell((item.tags || []).join(' '), true),
        csvCell(item.note, true),
        csvCell((Number(item.amount) || 0).toFixed(2)),
        csvCell(reimbursementAttachmentNames(item), true),
      ].join(','),
    );
  });
  const { count, total } = reimbursementSummary(items);
  lines.push(`合计（${count} 笔）,,,,,,${total.toFixed(2)},`);
  return lines.join('\r\n');
}
