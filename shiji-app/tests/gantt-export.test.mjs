import test from 'node:test';
import assert from 'node:assert/strict';
import {
  buildGanttExportSpec,
  ganttExportBarBox,
  ganttExportFilename,
  ganttExportScale,
  ganttExportZoom,
} from '../src/gantt-export.js';
import { seedState } from '../src/model.js';

function project(overrides = {}) {
  return {
    id: 'p-test',
    name: '测试项目',
    color: '#D96A3B',
    status: 'active',
    startDate: '2026-12-10',
    endDate: '2026-12-30',
    tasks: [],
    ...overrides,
  };
}

test('ganttExportFilename sanitizes names and defaults to a dated PNG', () => {
  assert.equal(
    ganttExportFilename({ name: '首页/改版: v2?' }, '2026-12-23'),
    '时迹-首页 改版 v2-甘特图-2026-12-23.png',
  );
  assert.equal(ganttExportFilename({}, '2026-12-23'), '时迹-项目-甘特图-2026-12-23.png');
  const tricky = ganttExportFilename({ name: 'a/b\\c:d*e?f"g<h>i|j' }, '2026-12-23');
  assert.ok(!/[\\/:*?"<>|]/.test(tricky));
  assert.ok(tricky.endsWith('-甘特图-2026-12-23.png'));
  assert.ok(ganttExportFilename({ name: '长'.repeat(80) }, '2026-12-23').length <= 70);
});

test('ganttExportZoom picks day cells for short projects and week cells for long ones', () => {
  assert.equal(ganttExportZoom(project(), '2026-12-23'), 'day');
  assert.equal(
    ganttExportZoom(project({ startDate: '2026-11-01', endDate: '2027-02-28' }), '2026-12-23'),
    'week',
  );
  // Today still counts toward the span, matching buildGanttLayout.
  assert.equal(
    ganttExportZoom(project({ startDate: '2026-10-01', endDate: '2026-11-20' }), '2026-12-23'),
    'week',
  );
  assert.equal(ganttExportZoom(project(), '2027-02-01'), 'week');
});

test('buildGanttExportSpec lays out a project with scheduled tasks', () => {
  const state = seedState(new Date('2026-12-23T12:00:00+08:00'));
  const source = state.projects.find((item) => item.tasks.length > 0);
  const spec = buildGanttExportSpec(source, { today: '2026-12-23' });

  assert.equal(spec.project, source);
  assert.equal(spec.filename, `时迹-${source.name}-甘特图-2026-12-23.png`);
  assert.equal(spec.rows[0].type, 'project');
  assert.equal(spec.rows.filter((row) => row.type === 'task').length, spec.tasks.length);
  assert.equal(spec.rows.some((row) => row.type === 'hint'), false);
  assert.equal(spec.tasks.length, source.tasks.length);
  assert.equal(spec.unscheduled.length, 0);
  assert.equal(spec.doneCount, source.tasks.filter((task) => task.done).length);
  assert.equal(spec.taskTotal, source.tasks.length);
  assert.equal(spec.statusLabel, '进行中');

  // The chart box sits inside the card with equal padding on both sides.
  assert.equal(spec.boxX, spec.cardX + 30);
  assert.equal(spec.boxX + spec.boxW, spec.cardX + spec.cardW - 30);
  assert.equal(spec.width, spec.cardX + spec.cardW + 36);
  assert.equal(spec.boxW, spec.labelW + spec.totalW);
  assert.equal(spec.bodyTop, spec.chartY + spec.headH);
  assert.equal(spec.chartY + spec.chartH, spec.bodyTop + spec.bodyH);
  assert.ok(spec.height > spec.chartY + spec.chartH + 50);
  assert.ok(spec.bodyH > 68);
  // Timeline spans today and the project/task dates.
  assert.ok(spec.layout.start <= spec.projectStart);
  assert.ok(spec.layout.end >= spec.projectEnd);
  assert.ok(spec.layout.todayOffset >= 0);
});

test('buildGanttExportSpec keeps unscheduled tasks off the timeline and shows a hint row', () => {
  const source = project({
    name: '还没排期',
    tasks: [
      { id: 't1', title: '先定日期', done: false, startDate: '', endDate: '' },
      { id: 't2', title: '再定日期', done: true },
    ],
  });
  const spec = buildGanttExportSpec(source, { today: '2026-12-23' });

  assert.equal(spec.tasks.length, 0);
  assert.equal(spec.unscheduled.length, 2);
  assert.deepEqual(
    spec.rows.map((row) => row.type),
    ['project', 'hint'],
  );
  assert.equal(spec.bodyH, 68 + 46);
  assert.equal(spec.doneCount, 1);
  assert.equal(spec.taskTotal, 2);
});

test('buildGanttExportSpec marks overdue tasks and respects a zoom override', () => {
  const source = project({
    tasks: [
      { id: 't1', title: '过期任务', done: false, startDate: '2026-12-01', endDate: '2026-12-10' },
      { id: 't2', title: '完成的任务', done: true, startDate: '2026-12-11', endDate: '2026-12-12' },
      { id: 't3', title: '未来的任务', done: false, startDate: '2026-12-25', endDate: '2026-12-28' },
    ],
  });
  const spec = buildGanttExportSpec(source, { today: '2026-12-23' });
  assert.equal(spec.zoom, 'day');
  assert.equal(spec.tasks[0].id, 't1');
  assert.deepEqual(
    spec.rows.filter((row) => row.type === 'task').map((row) => row.overdue),
    [true, false, false],
  );

  const weekSpec = buildGanttExportSpec(source, { today: '2026-12-23', zoom: 'week' });
  assert.equal(weekSpec.zoom, 'week');
  assert.equal(weekSpec.dayWidth, 12);
  assert.ok(weekSpec.width < spec.width);
});

test('ganttExportBarBox clamps to the timeline, handles reversed dates and keeps a minimum width', () => {
  const layout = { start: '2026-12-01', totalDays: 30 };
  assert.deepEqual(ganttExportBarBox(layout, 30, '2026-12-02', '2026-12-04', 2), {
    left: 32,
    width: 86,
    days: 3,
  });
  assert.deepEqual(ganttExportBarBox(layout, 30, '2026-12-04', '2026-12-02', 2), {
    left: 32,
    width: 86,
    days: 3,
  });
  assert.deepEqual(ganttExportBarBox(layout, 30, '2020-01-01', '2030-01-01', 2), {
    left: 2,
    width: 30 * 30 - 4,
    days: 30,
  });
  assert.deepEqual(ganttExportBarBox(layout, 30, '2026-12-06', '2026-12-06', 3), {
    left: 5 * 30 + 3,
    width: 24,
    days: 1,
  });
  const narrow = ganttExportBarBox({ start: '2026-12-01', totalDays: 1 }, 6, '2026-12-01', '2026-12-01', 2);
  assert.equal(narrow.width, 8);
  assert.equal(narrow.days, 1);
});

test('ganttExportScale caps very long timelines without flattening normal charts', () => {
  const normal = buildGanttExportSpec(project(), { today: '2026-12-23' });
  assert.equal(ganttExportScale(normal), 2);

  const huge = buildGanttExportSpec(
    project({ startDate: '2025-01-01', endDate: '2028-12-31', tasks: [] }),
    { today: '2026-12-23' },
  );
  const scale = ganttExportScale(huge);
  assert.ok(scale > 0 && scale < 1);
  assert.ok(huge.width * scale <= 8000 + 0.001);
  assert.ok(huge.width * huge.height * scale * scale <= 30_000_000 + 0.001);
});
