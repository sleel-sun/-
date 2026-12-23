import {
  PROJECT_STATUS,
  buildGanttLayout,
  diffDays,
  formatDateRange,
  fullDateLabel,
  isDateStr,
  projectDateRange,
  projectProgress,
  todayStr,
  weekdayNarrow,
} from './model.js';

const FONT_STACK =
  '"Noto Sans SC", "Source Han Sans SC", "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", sans-serif';

const PALETTE = {
  bg: '#f4f0e8',
  card: '#fdfbf7',
  ink: '#1f1b16',
  inkSoft: '#4a4238',
  muted: '#5e554a',
  muted2: '#7b7266',
  line: 'rgba(31, 27, 22, 0.12)',
  lineSoft: 'rgba(31, 27, 22, 0.06)',
  accent: '#c2402a',
  primary: '#1d5648',
};

const STATUS_STYLE = {
  active: { bg: '#e3ebe7', fg: '#1d5648' },
  paused: { bg: '#efe7d7', fg: '#86601f' },
  done: { bg: '#e2eae4', fg: '#2f6b4f' },
};

const SAFE_PROJECT_COLOR = '#146356';
const ZOOM_DAY_WIDTH = { day: 30, week: 12 };

const MARGIN = 36;
const CARD_PADDING = 30;
const LABEL_WIDTH = 320;
const HEAD_HEIGHT = 66;
const PROJECT_ROW_HEIGHT = 68;
const TASK_ROW_HEIGHT = 42;
const HINT_ROW_HEIGHT = 46;
/** Distance from the card's inner top edge to the chart frame. */
const CHART_TOP_OFFSET = 124;
const TITLE_TOP_OFFSET = 42;
const META_TOP_OFFSET = 86;
const FOOTER_OFFSET = 34;
const LEGEND_ITEMS = [
  { kind: 'project', label: '项目周期' },
  { kind: 'task', label: '任务' },
  { kind: 'done', label: '已完成' },
  { kind: 'today', label: '今天' },
];

function font(weight, size) {
  return `${weight} ${size}px ${FONT_STACK}`;
}

function clamp(value, min, max) {
  return Math.min(max, Math.max(min, value));
}

function hexToRgb(hex) {
  const raw = String(hex || '').replace('#', '');
  const full =
    raw.length === 3
      ? raw
          .split('')
          .map((char) => char + char)
          .join('')
      : raw;
  if (!/^[0-9a-fA-F]{6}$/.test(full)) {
    return { r: 20, g: 99, b: 86 };
  }
  return {
    r: Number.parseInt(full.slice(0, 2), 16),
    g: Number.parseInt(full.slice(2, 4), 16),
    b: Number.parseInt(full.slice(4, 6), 16),
  };
}

function withAlpha(hex, alpha) {
  const { r, g, b } = hexToRgb(hex);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

function mixHex(from, to, amount) {
  const a = hexToRgb(from);
  const b = hexToRgb(to);
  const t = clamp(amount, 0, 1);
  const channel = (x, y) =>
    Math.round(x + (y - x) * t)
      .toString(16)
      .padStart(2, '0');
  return `#${channel(a.r, b.r)}${channel(a.g, b.g)}${channel(a.b, b.b)}`;
}

function projectColor(project) {
  return /^#[0-9a-fA-F]{6}$/.test(project?.color || '') ? project.color : SAFE_PROJECT_COLOR;
}

function roundRectPath(ctx, x, y, width, height, radius) {
  const r = Math.max(0, Math.min(radius, width / 2, height / 2));
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.lineTo(x + width - r, y);
  ctx.quadraticCurveTo(x + width, y, x + width, y + r);
  ctx.lineTo(x + width, y + height - r);
  ctx.quadraticCurveTo(x + width, y + height, x + width - r, y + height);
  ctx.lineTo(x + r, y + height);
  ctx.quadraticCurveTo(x, y + height, x, y + height - r);
  ctx.lineTo(x, y + r);
  ctx.quadraticCurveTo(x, y, x + r, y);
  ctx.closePath();
}

function fillRoundRect(ctx, x, y, width, height, radius, fill) {
  roundRectPath(ctx, x, y, width, height, radius);
  ctx.fillStyle = fill;
  ctx.fill();
}

function strokeRoundRect(ctx, x, y, width, height, radius, stroke, lineWidth = 1) {
  roundRectPath(ctx, x, y, width, height, radius);
  ctx.strokeStyle = stroke;
  ctx.lineWidth = lineWidth;
  ctx.stroke();
}

function ellipsize(ctx, text, maxWidth) {
  const raw = String(text ?? '');
  if (maxWidth <= 0) return '';
  if (ctx.measureText(raw).width <= maxWidth) return raw;
  let out = raw;
  while (out.length && ctx.measureText(`${out}…`).width > maxWidth) {
    out = out.slice(0, -1);
  }
  return out ? `${out}…` : '';
}

function drawCheck(ctx, cx, cy, size, color, lineWidth = 1.8) {
  ctx.save();
  ctx.strokeStyle = color;
  ctx.lineWidth = lineWidth;
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.beginPath();
  ctx.moveTo(cx - size * 0.36, cy + size * 0.03);
  ctx.lineTo(cx - size * 0.1, cy + size * 0.29);
  ctx.lineTo(cx + size * 0.4, cy - size * 0.3);
  ctx.stroke();
  ctx.restore();
}

function drawBrandLogo(ctx, x, y) {
  fillRoundRect(ctx, x, y, 26, 26, 8, PALETTE.primary);
  ctx.save();
  ctx.strokeStyle = PALETTE.card;
  ctx.lineWidth = 1.8;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.arc(x + 12, y + 12, 6.6, 0, Math.PI * 2);
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(x + 12, y + 12);
  ctx.lineTo(x + 12, y + 8.4);
  ctx.moveTo(x + 12, y + 12);
  ctx.lineTo(x + 15, y + 13.8);
  ctx.stroke();
  ctx.restore();
  ctx.beginPath();
  ctx.arc(x + 21, y + 21, 2.4, 0, Math.PI * 2);
  ctx.fillStyle = PALETTE.accent;
  ctx.fill();
  ctx.strokeStyle = PALETTE.primary;
  ctx.lineWidth = 1.2;
  ctx.stroke();
}

/**
 * Format an exported project Gantt chart as a PNG download. The layout is
 * computed automatically (day cells for short projects, week cells for long
 * ones) so a project can be shared without capturing the page.
 */
export function ganttExportFilename(project, today = todayStr()) {
  const safeName =
    String(project?.name || '项目')
      .replace(/[\\/:*?"<>|]/g, ' ')
      .replace(/\s+/g, ' ')
      .trim()
      .slice(0, 48) || '项目';
  const safeDate = isDateStr(today) ? today : todayStr();
  return `时迹-${safeName}-甘特图-${safeDate}.png`;
}

/**
 * Choose a timeline density for an exported project chart. The exported
 * timeline includes today (like the on-screen Gantt), so past-due projects
 * naturally fall back to week cells.
 */
export function ganttExportZoom(project, today = todayStr()) {
  const range = projectDateRange(project);
  if (!range) return 'day';
  const start = range.start < today ? range.start : today;
  const end = range.end > today ? range.end : today;
  const span = diffDays(start, end) + 1;
  return span > 46 ? 'week' : 'day';
}

/** Compute a task/project bar's box relative to the timeline's left edge. */
export function ganttExportBarBox(layout, dayWidth, start, end, inset = 2) {
  const fromDate = isDateStr(start) ? start : layout.start;
  const endDate = isDateStr(end) ? end : fromDate;
  const rawFrom = clamp(diffDays(layout.start, fromDate), 0, layout.totalDays - 1);
  const rawTo = clamp(diffDays(layout.start, endDate), 0, layout.totalDays - 1);
  const from = Math.min(rawFrom, rawTo);
  const to = Math.max(rawFrom, rawTo, from);
  const days = to - from + 1;
  return {
    left: from * dayWidth + inset,
    width: Math.max(8, days * dayWidth - inset * 2),
    days,
  };
}

function scheduledTasks(project) {
  return (Array.isArray(project.tasks) ? project.tasks : [])
    .filter((task) => isDateStr(task.startDate) && isDateStr(task.endDate))
    .sort(
      (a, b) =>
        a.startDate.localeCompare(b.startDate) ||
        a.endDate.localeCompare(b.endDate) ||
        Number(a.done) - Number(b.done),
    );
}

/**
 * Pure description of an export image: geometry, rows, counts and filename.
 * Contains everything the canvas renderer and the unit tests need, without
 * touching the DOM.
 */
export function buildGanttExportSpec(project, options = {}) {
  if (!project || typeof project !== 'object') {
    throw new TypeError('缺少项目数据');
  }
  const today = isDateStr(options.today) ? options.today : todayStr();
  const zoom =
    options.zoom === 'day' || options.zoom === 'week'
      ? options.zoom
      : ganttExportZoom(project, today);
  const layout = buildGanttLayout([project], today, zoom);
  const dayWidth = ZOOM_DAY_WIDTH[zoom];
  const totalW = layout.totalDays * dayWidth;
  const allTasks = Array.isArray(project.tasks) ? project.tasks : [];
  const tasks = scheduledTasks(project);
  const unscheduled = allTasks.filter(
    (task) => !isDateStr(task.startDate) && !isDateStr(task.endDate),
  );
  const doneCount = allTasks.filter((task) => task.done).length;
  const taskTotal = allTasks.length;
  const progressPct = Math.round(projectProgress(project) * 100);
  const projectStart = isDateStr(project.startDate) ? project.startDate : layout.start;
  const projectEnd =
    isDateStr(project.endDate) && project.endDate >= projectStart ? project.endDate : projectStart;
  const rows = [
    { type: 'project', height: PROJECT_ROW_HEIGHT },
    ...tasks.map((task) => ({
      type: 'task',
      height: TASK_ROW_HEIGHT,
      taskId: task.id,
      overdue: !task.done && task.endDate < today,
    })),
  ];
  if (!tasks.length) rows.push({ type: 'hint', height: HINT_ROW_HEIGHT });

  const bodyH = rows.reduce((total, row) => total + row.height, 0);
  const boxX = MARGIN + CARD_PADDING;
  const boxW = LABEL_WIDTH + totalW;
  const timelineX = boxX + LABEL_WIDTH;
  const width = MARGIN * 2 + CARD_PADDING * 2 + boxW;
  const cardY = MARGIN;
  const innerTop = cardY + CARD_PADDING;
  const titleY = innerTop + TITLE_TOP_OFFSET;
  const metaTop = innerTop + META_TOP_OFFSET;
  const chartY = innerTop + CHART_TOP_OFFSET;
  const bodyTop = chartY + HEAD_HEIGHT;
  const chartH = HEAD_HEIGHT + bodyH;
  const footerBaseline = chartY + chartH + FOOTER_OFFSET;
  const cardBottom = footerBaseline + 22;
  const height = cardBottom + MARGIN;
  const cardX = MARGIN;
  const cardW = width - MARGIN * 2;
  const cardH = height - MARGIN * 2;

  return {
    project,
    today,
    zoom,
    layout,
    dayWidth,
    projectStart,
    projectEnd,
    projectColor: projectColor(project),
    statusLabel: PROJECT_STATUS[project.status] || PROJECT_STATUS.active,
    doneCount,
    taskTotal,
    progressPct,
    tasks,
    unscheduled,
    rows,
    width,
    height,
    cardX,
    cardY,
    cardW,
    cardH,
    innerTop,
    boxX,
    boxW,
    labelW: LABEL_WIDTH,
    timelineX,
    totalW,
    titleY,
    metaTop,
    chartY,
    headH: HEAD_HEIGHT,
    chartH,
    bodyTop,
    bodyH,
    footerBaseline,
    filename: ganttExportFilename(project, today),
  };
}

/** Keep export bitmaps within a reasonable size for very long timelines. */
export function ganttExportScale(spec) {
  const maxWidth = 8000;
  const maxPixels = 30_000_000;
  return Math.min(2, maxWidth / spec.width, Math.sqrt(maxPixels / (spec.width * spec.height)));
}

function measureLegend(ctx) {
  ctx.font = font(500, 10.5);
  return LEGEND_ITEMS.reduce(
    (total, item, index) =>
      total +
      14 +
      5 +
      ctx.measureText(item.label).width +
      (index < LEGEND_ITEMS.length - 1 ? 16 : 0),
    0,
  );
}

function drawLegend(ctx, rightX, baseline, color) {
  const total = measureLegend(ctx);
  let x = rightX - total;
  const swatchY = baseline - 9;
  for (const item of LEGEND_ITEMS) {
    if (item.kind === 'project') {
      fillRoundRect(ctx, x, swatchY, 14, 9, 3, mixHex(PALETTE.card, color, 0.14));
      strokeRoundRect(ctx, x, swatchY, 14, 9, 3, withAlpha(color, 0.38), 1);
    } else if (item.kind === 'task') {
      fillRoundRect(ctx, x, swatchY, 14, 9, 3, color);
    } else if (item.kind === 'done') {
      fillRoundRect(ctx, x, swatchY, 14, 9, 3, mixHex(PALETTE.card, color, 0.26));
      strokeRoundRect(ctx, x, swatchY, 14, 9, 3, withAlpha(color, 0.5), 1);
    } else {
      ctx.save();
      ctx.strokeStyle = PALETTE.accent;
      ctx.lineWidth = 2;
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(x + 7, baseline - 10);
      ctx.lineTo(x + 7, baseline + 2);
      ctx.stroke();
      ctx.restore();
    }
    ctx.font = font(500, 10.5);
    ctx.fillStyle = PALETTE.muted;
    ctx.textAlign = 'left';
    ctx.fillText(item.label, x + 19, baseline);
    x += 14 + 5 + ctx.measureText(item.label).width + 16;
  }
}

function drawBackdrop(ctx, spec) {
  ctx.fillStyle = PALETTE.bg;
  ctx.fillRect(0, 0, spec.width, spec.height);
  const color = spec.projectColor;
  const topGlow = ctx.createRadialGradient(
    spec.width - 90,
    20,
    10,
    spec.width - 90,
    20,
    Math.max(spec.width, spec.height) * 0.62,
  );
  topGlow.addColorStop(0, withAlpha(color, 0.1));
  topGlow.addColorStop(1, withAlpha(color, 0));
  ctx.fillStyle = topGlow;
  ctx.fillRect(0, 0, spec.width, spec.height);
  const bottomGlow = ctx.createRadialGradient(
    0,
    spec.height,
    10,
    0,
    spec.height,
    Math.max(spec.width, spec.height) * 0.55,
  );
  bottomGlow.addColorStop(0, withAlpha(PALETTE.primary, 0.07));
  bottomGlow.addColorStop(1, withAlpha(PALETTE.primary, 0));
  ctx.fillStyle = bottomGlow;
  ctx.fillRect(0, 0, spec.width, spec.height);
}

function drawCard(ctx, spec) {
  ctx.save();
  ctx.shadowColor = 'rgba(31, 27, 22, 0.13)';
  ctx.shadowBlur = 38;
  ctx.shadowOffsetY = 14;
  fillRoundRect(ctx, spec.cardX, spec.cardY, spec.cardW, spec.cardH, 24, PALETTE.card);
  ctx.restore();
  strokeRoundRect(
    ctx,
    spec.cardX,
    spec.cardY,
    spec.cardW,
    spec.cardH,
    24,
    'rgba(31, 27, 22, 0.08)',
    1,
  );
}

function drawHeader(ctx, spec) {
  const color = spec.projectColor;
  const { boxX, boxW, innerTop, titleY, metaTop } = spec;
  ctx.textAlign = 'left';
  ctx.textBaseline = 'alphabetic';

  drawBrandLogo(ctx, boxX, innerTop);
  ctx.font = font(700, 14.5);
  ctx.fillStyle = PALETTE.ink;
  ctx.fillText('时迹', boxX + 36, innerTop + 18);
  const brandWidth = ctx.measureText('时迹').width;
  ctx.font = font(500, 11.5);
  ctx.fillStyle = PALETTE.muted;
  ctx.fillText('· 项目甘特图', boxX + 36 + brandWidth + 6, innerTop + 18);

  ctx.font = font(500, 10.5);
  ctx.fillStyle = PALETTE.muted2;
  ctx.textAlign = 'right';
  const exportText = `导出日期 ${fullDateLabel(spec.today)}`;
  ctx.fillText(exportText, boxX + boxW, innerTop + 18);
  ctx.textAlign = 'left';

  fillRoundRect(ctx, boxX, titleY + 2, 5, 28, 2.5, color);
  ctx.font = font(700, 30);
  ctx.fillStyle = PALETTE.ink;
  const title = ellipsize(ctx, spec.project.name || '未命名项目', boxW - 18);
  ctx.fillText(title, boxX + 16, titleY + 25);

  const statusStyle = STATUS_STYLE[spec.project.status] || STATUS_STYLE.active;
  ctx.font = font(500, 11);
  const pillW = ctx.measureText(spec.statusLabel).width + 32;
  fillRoundRect(ctx, boxX, metaTop, pillW, 22, 11, statusStyle.bg);
  ctx.beginPath();
  ctx.arc(boxX + 13, metaTop + 11, 3, 0, Math.PI * 2);
  ctx.fillStyle = color;
  ctx.fill();
  ctx.fillStyle = statusStyle.fg;
  ctx.fillText(spec.statusLabel, boxX + 21, metaTop + 15);

  let metaX = boxX + pillW + 12;
  ctx.font = font(500, 11.5);
  ctx.fillStyle = PALETTE.inkSoft;
  const rangeText = ellipsize(
    ctx,
    formatDateRange(spec.projectStart, spec.projectEnd),
    boxW * 0.36,
  );
  ctx.fillText(rangeText, metaX, metaTop + 15);
  metaX += ctx.measureText(rangeText).width + 14;

  ctx.font = font(500, 11);
  ctx.fillStyle = PALETTE.muted;
  const taskText = `任务 ${spec.doneCount}/${spec.taskTotal}`;
  ctx.fillText(taskText, metaX, metaTop + 15);
  metaX += ctx.measureText(taskText).width + 14;

  const pctText = `完成 ${spec.progressPct}%`;
  ctx.fillText(pctText, metaX, metaTop + 15);
  metaX += ctx.measureText(pctText).width;

  drawLegend(ctx, boxX + boxW, metaTop + 15, color);
}

function drawChartHeader(ctx, spec, todayX) {
  const { boxX, boxW, chartY, timelineX, zoom, layout, dayWidth, headH } = spec;
  ctx.textAlign = 'left';
  ctx.textBaseline = 'alphabetic';

  for (const month of layout.months) {
    const monthWidth = month.days * dayWidth;
    if (monthWidth < 52) continue;
    const x = timelineX + month.startIndex * dayWidth + 10;
    ctx.font = font(600, 12);
    ctx.fillStyle = PALETTE.inkSoft;
    ctx.fillText(ellipsize(ctx, month.label, monthWidth - 16), x, chartY + 21);
  }

  if (zoom === 'day') {
    ctx.textAlign = 'center';
    for (const day of layout.days) {
      const cx = timelineX + (day.index + 0.5) * dayWidth;
      ctx.font = font(500, 10.5);
      ctx.fillStyle = day.isToday ? PALETTE.accent : day.isWeekend ? PALETTE.muted2 : PALETTE.muted;
      ctx.fillText(weekdayNarrow(day.date), cx, chartY + 38);
      if (day.isToday) {
        ctx.beginPath();
        ctx.arc(cx, chartY + 52, 11, 0, Math.PI * 2);
        ctx.fillStyle = PALETTE.accent;
        ctx.fill();
        ctx.font = font(700, 11.5);
        ctx.fillStyle = '#ffffff';
        ctx.fillText(String(day.day), cx, chartY + 56.5);
      } else {
        ctx.font = font(600, 11.5);
        ctx.fillStyle = day.isWeekend ? PALETTE.muted2 : PALETTE.inkSoft;
        ctx.fillText(String(day.day), cx, chartY + 56.5);
      }
    }
    ctx.textAlign = 'left';
  } else {
    for (const week of layout.weeks.slice(1)) {
      const x = timelineX + week.startIndex * dayWidth;
      ctx.strokeStyle = PALETTE.lineSoft;
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(x, chartY + 28);
      ctx.lineTo(x, chartY + headH - 1);
      ctx.stroke();
    }
    ctx.textAlign = 'center';
    for (const week of layout.weeks) {
      const weekWidth = week.days * dayWidth;
      if (weekWidth < 40) continue;
      const text = weekWidth >= 74 ? `${week.label} ${week.dayLabel}` : week.label;
      ctx.font = font(500, 10.5);
      ctx.fillStyle = PALETTE.muted;
      const label = ellipsize(ctx, text, weekWidth - 8);
      const cx = timelineX + (week.startIndex + week.days / 2) * dayWidth;
      ctx.fillText(label, cx, chartY + 46);
    }
    ctx.textAlign = 'left';
    ctx.beginPath();
    ctx.arc(todayX, chartY + 48, 4.5, 0, Math.PI * 2);
    ctx.fillStyle = PALETTE.accent;
    ctx.fill();
    ctx.strokeStyle = PALETTE.card;
    ctx.lineWidth = 2;
    ctx.stroke();
  }

  ctx.font = font(700, 12.5);
  ctx.fillStyle = PALETTE.inkSoft;
  ctx.fillText('项目 / 任务', boxX + 18, chartY + 25);
  ctx.font = font(500, 10.5);
  ctx.fillStyle = PALETTE.muted;
  const cornerSub = `1 个项目 · ${spec.tasks.length} 项已排期${
    spec.unscheduled.length ? ` · ${spec.unscheduled.length} 项未排期` : ''
  }`;
  ctx.fillText(ellipsize(ctx, cornerSub, spec.labelW - 36), boxX + 18, chartY + 45);

  ctx.strokeStyle = PALETTE.line;
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(timelineX, chartY);
  ctx.lineTo(timelineX, chartY + spec.chartH);
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(boxX, chartY + headH);
  ctx.lineTo(boxX + boxW, chartY + headH);
  ctx.stroke();
}

function drawChart(ctx, spec) {
  const {
    boxX,
    boxW,
    chartY,
    chartH,
    headH,
    bodyTop,
    bodyH,
    timelineX,
    totalW,
    dayWidth,
    zoom,
    layout,
    projectColor: color,
  } = spec;
  const treeX = boxX + 7;
  const todayX = timelineX + (layout.todayOffset + 0.5) * dayWidth;
  const bodyBottom = bodyTop + bodyH;

  ctx.save();
  roundRectPath(ctx, boxX, chartY, boxW, chartH, 14);
  ctx.clip();

  ctx.fillStyle = '#fbf9f4';
  ctx.fillRect(boxX, chartY, boxW, chartH);
  ctx.fillStyle = '#f6f1e9';
  ctx.fillRect(boxX, chartY, boxW, headH);

  const rowTint = ctx.createLinearGradient(boxX, 0, boxX + Math.min(boxW, 760), 0);
  rowTint.addColorStop(0, withAlpha(color, 0.1));
  rowTint.addColorStop(0.55, withAlpha(color, 0.035));
  rowTint.addColorStop(1, withAlpha(color, 0));
  ctx.fillStyle = rowTint;
  ctx.fillRect(boxX, bodyTop, boxW, PROJECT_ROW_HEIGHT);

  ctx.fillStyle = 'rgba(31, 27, 22, 0.03)';
  for (const day of layout.days) {
    if (!day.isWeekend) continue;
    ctx.fillRect(timelineX + day.index * dayWidth, bodyTop, dayWidth, bodyH);
  }

  ctx.lineWidth = 1;
  if (zoom === 'day') {
    ctx.strokeStyle = 'rgba(31, 27, 22, 0.05)';
    for (const day of layout.days.slice(1)) {
      const x = timelineX + day.index * dayWidth + 0.5;
      ctx.beginPath();
      ctx.moveTo(x, bodyTop);
      ctx.lineTo(x, bodyBottom);
      ctx.stroke();
    }
  } else {
    ctx.strokeStyle = 'rgba(31, 27, 22, 0.06)';
    for (const week of layout.weeks.slice(1)) {
      const x = timelineX + week.startIndex * dayWidth + 0.5;
      ctx.beginPath();
      ctx.moveTo(x, bodyTop);
      ctx.lineTo(x, bodyBottom);
      ctx.stroke();
    }
  }

  ctx.strokeStyle = 'rgba(31, 27, 22, 0.12)';
  for (const month of layout.months.slice(1)) {
    const x = timelineX + month.startIndex * dayWidth + 0.5;
    ctx.beginPath();
    ctx.moveTo(x, chartY);
    ctx.lineTo(x, bodyBottom);
    ctx.stroke();
  }

  ctx.strokeStyle = withAlpha(PALETTE.accent, 0.1);
  ctx.lineWidth = 6;
  ctx.beginPath();
  ctx.moveTo(todayX, bodyTop);
  ctx.lineTo(todayX, bodyBottom);
  ctx.stroke();
  ctx.strokeStyle = PALETTE.accent;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(todayX, chartY + (zoom === 'day' ? 42 : 32));
  ctx.lineTo(todayX, bodyBottom);
  ctx.stroke();

  let separatorY = bodyTop;
  spec.rows.slice(0, -1).forEach((row, index) => {
    separatorY += row.height;
    ctx.strokeStyle = index === 0 ? 'rgba(31, 27, 22, 0.1)' : 'rgba(31, 27, 22, 0.055)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(boxX, separatorY + 0.5);
    ctx.lineTo(boxX + boxW, separatorY + 0.5);
    ctx.stroke();
  });

  const taskRowYs = [];
  let cursor = bodyTop + PROJECT_ROW_HEIGHT;
  for (const task of spec.tasks) {
    taskRowYs.push(cursor);
    cursor += TASK_ROW_HEIGHT;
  }
  const treeBottom = taskRowYs.length
    ? taskRowYs[taskRowYs.length - 1] + 13
    : bodyTop + PROJECT_ROW_HEIGHT + 23;
  ctx.strokeStyle = withAlpha(color, 0.28);
  ctx.lineWidth = 1.2;
  ctx.beginPath();
  ctx.moveTo(treeX, bodyTop + 24);
  ctx.lineTo(treeX, treeBottom);
  ctx.stroke();

  drawChartHeader(ctx, spec, todayX);

  // Project row.
  const projectRowY = bodyTop;
  ctx.beginPath();
  ctx.arc(treeX, projectRowY + 24, 8, 0, Math.PI * 2);
  ctx.fillStyle = withAlpha(color, 0.14);
  ctx.fill();
  ctx.beginPath();
  ctx.arc(treeX, projectRowY + 24, 4.5, 0, Math.PI * 2);
  ctx.fillStyle = color;
  ctx.fill();
  ctx.textAlign = 'left';
  ctx.font = font(700, 15);
  ctx.fillStyle = PALETTE.ink;
  ctx.fillText(
    ellipsize(ctx, spec.project.name || '未命名项目', spec.labelW - 34),
    boxX + 24,
    projectRowY + 28,
  );
  const subMain = `${spec.statusLabel} · 任务 ${spec.doneCount}/${spec.taskTotal} · 完成 ${spec.progressPct}%`;
  const subMax = spec.labelW - 34;
  if (spec.unscheduled.length) {
    ctx.font = font(600, 10.5);
    const suffix = ` · ${spec.unscheduled.length} 项未排期`;
    const suffixW = ctx.measureText(suffix).width;
    ctx.font = font(500, 10.5);
    const main = ellipsize(ctx, subMain, Math.max(0, subMax - suffixW));
    const mainW = ctx.measureText(main).width;
    ctx.fillStyle = PALETTE.muted;
    ctx.fillText(main, boxX + 24, projectRowY + 48);
    ctx.font = font(600, 10.5);
    ctx.fillStyle = PALETTE.accent;
    ctx.fillText(suffix, boxX + 24 + mainW, projectRowY + 48);
  } else {
    ctx.font = font(500, 10.5);
    ctx.fillStyle = PALETTE.muted;
    ctx.fillText(ellipsize(ctx, subMain, subMax), boxX + 24, projectRowY + 48);
  }
  const projectBox = ganttExportBarBox(
    layout,
    dayWidth,
    spec.projectStart,
    spec.projectEnd,
    2,
  );
  const projectBarX = timelineX + projectBox.left;
  const projectBarY = projectRowY + (PROJECT_ROW_HEIGHT - 26) / 2;
  const projectBarW = projectBox.width;
  fillRoundRect(
    ctx,
    projectBarX,
    projectBarY,
    projectBarW,
    26,
    9,
    mixHex(PALETTE.card, color, 0.14),
  );
  const filled = projectBarW * clamp(spec.progressPct / 100, 0, 1);
  if (filled > 0.5) {
    ctx.save();
    roundRectPath(ctx, projectBarX, projectBarY, projectBarW, 26, 9);
    ctx.clip();
    const fillGradient = ctx.createLinearGradient(
      projectBarX,
      0,
      projectBarX + projectBarW,
      0,
    );
    fillGradient.addColorStop(0, mixHex(color, '#ffffff', 0.16));
    fillGradient.addColorStop(1, color);
    ctx.fillStyle = fillGradient;
    ctx.fillRect(projectBarX, projectBarY, filled, 26);
    ctx.restore();
  }
  strokeRoundRect(ctx, projectBarX, projectBarY, projectBarW, 26, 9, withAlpha(color, 0.38), 1);

  // Task rows.
  spec.tasks.forEach((task, index) => {
    const rowY = taskRowYs[index];
    const overdue = !task.done && task.endDate < spec.today;
    const checkY = rowY + 13;
    const checkX = treeX;
    if (task.done) {
      ctx.beginPath();
      ctx.arc(checkX, checkY, 5.5, 0, Math.PI * 2);
      ctx.fillStyle = color;
      ctx.fill();
      drawCheck(ctx, checkX, checkY, 7.2, '#ffffff', 1.8);
    } else {
      ctx.beginPath();
      ctx.arc(checkX, checkY, 5.5, 0, Math.PI * 2);
      ctx.fillStyle = '#fbf9f4';
      ctx.fill();
      ctx.strokeStyle = withAlpha(color, 0.5);
      ctx.lineWidth = 1.4;
      ctx.stroke();
    }

    ctx.textAlign = 'left';
    ctx.font = font(500, 12.5);
    ctx.fillStyle = task.done ? PALETTE.muted2 : PALETTE.inkSoft;
    const title = ellipsize(ctx, task.title || '未命名任务', spec.labelW - 34);
    ctx.fillText(title, boxX + 24, rowY + 16);
    if (task.done) {
      const titleW = ctx.measureText(title).width;
      ctx.strokeStyle = withAlpha(PALETTE.muted2, 0.65);
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(boxX + 24, rowY + 11.8);
      ctx.lineTo(boxX + 24 + titleW, rowY + 11.8);
      ctx.stroke();
    }

    const stateText = task.done ? '已完成' : overdue ? '已逾期' : '';
    const metaText = `${formatDateRange(task.startDate, task.endDate)}${
      stateText ? ` · ${stateText}` : ''
    }`;
    ctx.font = font(500, 10.5);
    ctx.fillStyle = overdue ? PALETTE.accent : PALETTE.muted2;
    ctx.fillText(ellipsize(ctx, metaText, spec.labelW - 34), boxX + 24, rowY + 32);

    const box = ganttExportBarBox(layout, dayWidth, task.startDate, task.endDate, 2);
    const barX = timelineX + box.left;
    const barY = rowY + (TASK_ROW_HEIGHT - 14) / 2;
    const barW = box.width;
    if (task.done) {
      fillRoundRect(ctx, barX, barY, barW, 14, 5.5, mixHex('#fbf9f4', color, 0.24));
      strokeRoundRect(ctx, barX, barY, barW, 14, 5.5, withAlpha(color, 0.5), 1);
      if (barW >= 18) drawCheck(ctx, barX + barW / 2, barY + 7, 7.4, PALETTE.inkSoft, 1.7);
    } else {
      ctx.save();
      ctx.shadowColor = withAlpha(color, 0.2);
      ctx.shadowBlur = 8;
      ctx.shadowOffsetY = 3;
      const gradient = ctx.createLinearGradient(0, barY, 0, barY + 14);
      gradient.addColorStop(0, mixHex(color, '#ffffff', 0.22));
      gradient.addColorStop(1, color);
      fillRoundRect(ctx, barX, barY, barW, 14, 5.5, gradient);
      ctx.restore();
    }
    if (overdue) {
      ctx.beginPath();
      ctx.arc(barX + barW - 2, barY + 2, 3.6, 0, Math.PI * 2);
      ctx.fillStyle = PALETTE.accent;
      ctx.fill();
      ctx.strokeStyle = '#fbf9f4';
      ctx.lineWidth = 2;
      ctx.stroke();
    }
  });

  if (!spec.tasks.length) {
    const hintY = bodyTop + PROJECT_ROW_HEIGHT;
    ctx.textAlign = 'left';
    ctx.font = font(500, 11.5);
    ctx.fillStyle = PALETTE.muted;
    ctx.fillText('暂无已排期任务', boxX + 24, hintY + 28);
    ctx.fillStyle = PALETTE.muted2;
    const hint = spec.unscheduled.length
      ? `${spec.unscheduled.length} 项任务等待排期，可在项目中设置日期后重新导出`
      : '在项目编辑中为任务设置起止日期后即可显示';
    ctx.fillText(ellipsize(ctx, hint, totalW - 36), timelineX + 18, hintY + 28);
  }

  ctx.restore();
  strokeRoundRect(ctx, boxX, chartY, boxW, chartH, 14, 'rgba(31, 27, 22, 0.1)', 1);
}

function drawFooter(ctx, spec) {
  const { boxX, boxW, footerBaseline } = spec;
  const infoX = boxX + 7;
  const infoY = footerBaseline - 4;
  ctx.save();
  ctx.strokeStyle = PALETTE.muted2;
  ctx.lineWidth = 1.2;
  ctx.beginPath();
  ctx.arc(infoX, infoY, 6, 0, Math.PI * 2);
  ctx.stroke();
  ctx.fillStyle = PALETTE.muted2;
  ctx.beginPath();
  ctx.arc(infoX, infoY - 2.3, 1, 0, Math.PI * 2);
  ctx.fill();
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(infoX, infoY - 0.5);
  ctx.lineTo(infoX, infoY + 3.2);
  ctx.stroke();
  ctx.restore();

  const rightText = '由 时迹 导出';
  ctx.font = font(500, 10.5);
  ctx.fillStyle = PALETTE.muted2;
  ctx.textAlign = 'right';
  ctx.fillText(rightText, boxX + boxW, footerBaseline);
  const rightW = ctx.measureText(rightText).width;
  let footText = `时间轴 ${formatDateRange(spec.layout.start, spec.layout.end)} · ${
    spec.zoom === 'day' ? '日' : '周'
  }视图`;
  if (spec.unscheduled.length) footText += ` · 未排期任务 ${spec.unscheduled.length} 项`;
  ctx.textAlign = 'left';
  ctx.fillText(
    ellipsize(ctx, footText, boxW - 22 - rightW - 20),
    boxX + 22,
    footerBaseline,
  );
}

/**
 * Paint a complete export spec onto a 2D canvas context. The caller controls
 * the device scale (see `ganttExportScale`).
 */
export function drawGanttExport(ctx, spec) {
  if (!ctx) throw new Error('无法创建画布');
  ctx.save();
  ctx.textBaseline = 'alphabetic';
  ctx.textAlign = 'left';
  drawBackdrop(ctx, spec);
  drawCard(ctx, spec);
  drawHeader(ctx, spec);
  drawChart(ctx, spec);
  drawFooter(ctx, spec);
  ctx.restore();
}

/**
 * Render a project Gantt chart to a PNG and trigger a browser download.
 * Returns the export spec so callers can show details in a toast.
 */
export async function exportProjectGanttPng(project, options = {}) {
  const spec = buildGanttExportSpec(project, options);
  const scale = ganttExportScale(spec);
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(spec.width * scale));
  canvas.height = Math.max(1, Math.round(spec.height * scale));
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('当前浏览器不支持图片导出');
  ctx.scale(scale, scale);
  drawGanttExport(ctx, spec);
  const blob = await new Promise((resolve, reject) => {
    canvas.toBlob(
      (result) => (result ? resolve(result) : reject(new Error('图片生成失败'))),
      'image/png',
    );
  });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = spec.filename;
  anchor.style.display = 'none';
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  return spec;
}
