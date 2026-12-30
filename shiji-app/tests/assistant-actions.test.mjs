import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  AI_ACTION_MAX,
  AI_ACTION_TYPES,
  actionSummary,
  buildAssistantMessages,
  buildNoteContext,
  normalizeAssistantAction,
  normalizeChatMessage,
  parseAssistantActions,
  stripActionBlocks,
} from '../src/ai.js';
import { executeAssistantActions } from '../src/assistant-actions.js';

const TODAY = '2026-12-24';

function baseState() {
  return {
    events: [],
    projects: [
      {
        id: 'p1',
        name: '发布项目',
        status: 'active',
        tasks: [{ id: 't1', title: '写周报', done: false, completedAt: null, startDate: null, endDate: null }],
      },
      { id: 'p2', name: '暂停项目', status: 'paused', tasks: [] },
    ],
    transactions: [],
    notes: [],
    settings: { theme: 'light' },
  };
}

test('AI_ACTION_TYPES covers the five write actions', () => {
  assert.deepEqual(
    AI_ACTION_TYPES.map((item) => item.action),
    ['create_event', 'create_project', 'add_task', 'complete_task', 'create_transaction'],
  );
});

test('normalizeAssistantAction normalizes event with reminder and project', () => {
  const action = normalizeAssistantAction(
    {
      action: 'create_event',
      title: ' 开会 ',
      date: '2026-12-25',
      start: '15:00',
      end: '16:00',
      reminder: 15,
      project: ' 发布项目 ',
      note: '讨论排期',
    },
    { today: TODAY },
  );
  assert.deepEqual(action, {
    action: 'create_event',
    title: '开会',
    date: '2026-12-25',
    start: '15:00',
    end: '16:00',
    allDay: false,
    reminder: 15,
    project: '发布项目',
    note: '讨论排期',
  });

  const fallbackDate = normalizeAssistantAction({ action: 'create_event', title: '喝水' }, { today: TODAY });
  assert.equal(fallbackDate.date, TODAY);
  assert.equal(fallbackDate.start, '09:00');
  assert.equal(fallbackDate.end, '10:00');
  assert.equal(fallbackDate.reminder, null);

  const allDay = normalizeAssistantAction(
    { action: 'create_event', title: '休息', date: '2026-12-26', allDay: true, start: '09:00', end: '10:00' },
    { today: TODAY },
  );
  assert.equal(allDay.allDay, true);
  assert.equal(allDay.start, '00:00');
  assert.equal(allDay.end, '23:59');

  const reversed = normalizeAssistantAction(
    { action: 'create_event', title: '倒序', date: '2026-12-25', start: '23:00', end: '08:00' },
    { today: TODAY },
  );
  assert.equal(reversed.end, '23:59');

  assert.equal(normalizeAssistantAction({ action: 'create_event', title: '', date: '2026-12-25' }), null);
  assert.equal(normalizeAssistantAction({ action: 'create_event', title: '坏日期', date: '2026-13-40' }), null);
  assert.equal(normalizeAssistantAction({ action: 'unknown', title: 'x' }), null);
  assert.equal(normalizeAssistantAction(null), null);
});

test('normalizeAssistantAction normalizes project, tasks and transaction', () => {
  assert.deepEqual(
    normalizeAssistantAction(
      {
        action: 'create_project',
        name: ' 新项目 ',
        description: ' 描述 ',
        budget: '1200.555',
        status: 'paused',
        endDate: '2026-12-20',
        startDate: '2026-12-25',
      },
      { today: TODAY },
    ),
    {
      action: 'create_project',
      name: '新项目',
      description: '描述',
      status: 'paused',
      budget: 1200.56,
      startDate: '2026-12-25',
      endDate: '2026-12-25',
      color: '',
    },
  );
  const defaultProject = normalizeAssistantAction({ action: 'create_project', name: '默认项目' }, { today: TODAY });
  assert.equal(defaultProject.startDate, TODAY);
  assert.equal(defaultProject.endDate, '2027-01-23');
  assert.equal(defaultProject.status, 'active');
  assert.equal(defaultProject.budget, 0);
  assert.equal(normalizeAssistantAction({ action: 'create_project', name: '' }), null);

  assert.deepEqual(
    normalizeAssistantAction({ action: 'add_task', project: '发布项目', title: ' 补测试 ', startDate: '2026-12-25' }),
    { action: 'add_task', project: '发布项目', title: '补测试', startDate: '2026-12-25', endDate: '2026-12-25' },
  );
  assert.equal(normalizeAssistantAction({ action: 'add_task', project: '', title: 'x' }), null);
  assert.equal(
    normalizeAssistantAction({ action: 'add_task', project: '发布项目', title: 'x', startDate: 'not-date' }),
    null,
  );
  assert.deepEqual(normalizeAssistantAction({ action: 'complete_task', project: '发布项目', task: '写周报' }), {
    action: 'complete_task',
    project: '发布项目',
    task: '写周报',
  });
  assert.equal(normalizeAssistantAction({ action: 'complete_task', project: '发布项目', task: '' }), null);

  assert.deepEqual(
    normalizeAssistantAction(
      {
        action: 'create_transaction',
        type: 'expense',
        amount: '35.555',
        category: '餐饮',
        date: '2026-12-24',
        project: '发布项目',
        note: '午饭',
        tags: ['#午餐', '午餐', '日常'],
      },
      { today: TODAY },
    ),
    {
      action: 'create_transaction',
      type: 'expense',
      amount: 35.56,
      category: '餐饮',
      date: '2026-12-24',
      project: '发布项目',
      note: '午饭',
      tags: ['午餐', '日常'],
    },
  );
  const income = normalizeAssistantAction(
    { action: 'create_transaction', type: 'income', amount: 100, category: '不存在的分类', date: '2026-12-24' },
    { today: TODAY },
  );
  assert.equal(income.type, 'income');
  assert.equal(income.category, '其他收入');
  assert.equal(normalizeAssistantAction({ action: 'create_transaction', amount: 0 }), null);
  assert.equal(normalizeAssistantAction({ action: 'create_transaction', amount: -5 }), null);
  assert.equal(normalizeAssistantAction({ action: 'create_transaction', amount: 10, date: 'bad' }), null);
});

test('parseAssistantActions strips shiji-action blocks and reports problems', () => {
  const reply = [
    '好的，帮你安排明天的会。',
    '',
    '```shiji-action',
    '{"actions":[{"action":"create_event","title":"评审会","date":"2026-12-25","start":"15:00","end":"16:00","reminder":15}]}',
    '```',
  ].join('\n');
  const parsed = parseAssistantActions(reply, { today: TODAY });
  assert.equal(parsed.content, '好的，帮你安排明天的会。');
  assert.equal(parsed.error, '');
  assert.equal(parsed.actions.length, 1);
  assert.equal(parsed.actions[0].title, '评审会');
  assert.equal(parsed.actions[0].reminder, 15);

  const broken = parseAssistantActions('先看看\n```shiji-action\n{不是 JSON}\n```', { today: TODAY });
  assert.equal(broken.actions.length, 0);
  assert.match(broken.content, /^先看看/);
  assert.match(broken.error, /无法解析/);

  const partialInvalid = parseAssistantActions(
    '好\n```shiji-action\n{"actions":[{"action":"create_event","title":"有效"},{"action":"create_event","title":""}]}\n```',
    { today: TODAY },
  );
  assert.equal(partialInvalid.actions.length, 1);
  assert.match(partialInvalid.error, /已忽略 1 个/);

  const tooMany = parseAssistantActions(
    `好\n\`\`\`shiji-action\n${JSON.stringify({
      actions: Array.from({ length: AI_ACTION_MAX + 2 }, (_, index) => ({
        action: 'create_event',
        title: `事项${index}`,
      })),
    })}\n\`\`\``,
    { today: TODAY },
  );
  assert.equal(tooMany.actions.length, AI_ACTION_MAX);
  assert.match(tooMany.error, /最多执行/);

  const plainJson = parseAssistantActions(
    '记一笔\n```json\n{"action":"create_transaction","type":"expense","amount":12,"category":"餐饮","date":"2026-12-24"}\n```',
    { today: TODAY },
  );
  assert.equal(plainJson.content, '记一笔');
  assert.equal(plainJson.actions.length, 1);
  assert.equal(plainJson.actions[0].amount, 12);

  const ordinaryCode = parseAssistantActions(
    '示例：\n```json\n{"name":"不是操作"}\n```\n说明',
    { today: TODAY },
  );
  assert.match(ordinaryCode.content, /示例：/);
  assert.match(ordinaryCode.content, /"name"/);
  assert.equal(ordinaryCode.actions.length, 0);
});

test('stripActionBlocks hides complete and still-streaming action blocks', () => {
  const full = '正文\n```shiji-action\n{"actions":[]}\n```\n结尾';
  assert.equal(stripActionBlocks(full), '正文\n\n结尾');
  const streaming = '正文\n```shiji-action\n{"actions":[{"action":"create_event"';
  assert.equal(stripActionBlocks(streaming, { partial: true }), '正文');
  assert.match(stripActionBlocks(streaming), /shiji-action/);
  assert.equal(stripActionBlocks('普通回答').trimEnd(), '普通回答');
});

test('actionSummary describes every supported action in Chinese', () => {
  assert.match(
    actionSummary({ action: 'create_event', title: '开会', date: '2026-12-25', start: '15:00', end: '16:00', allDay: false, reminder: 15, project: '发布项目' }),
    /新增日程「开会」.*15:00-16:00.*提前 15 分钟.*发布项目/,
  );
  assert.match(
    actionSummary({ action: 'create_project', name: '新项目', startDate: '2026-12-25', endDate: '2027-01-23', budget: 1200 }),
    /新建项目「新项目」.*2026-12-25 至 2027-01-23.*¥1200/,
  );
  assert.match(actionSummary({ action: 'add_task', project: '发布项目', title: '补测试' }), /添加任务「补测试」/);
  assert.match(actionSummary({ action: 'complete_task', project: '发布项目', task: '写周报' }), /完成任务「写周报」|任务「写周报」/);
  assert.match(
    actionSummary({ action: 'create_transaction', type: 'expense', amount: 35, category: '餐饮', date: '2026-12-24', note: '午饭' }),
    /记一笔支出.*¥35.*餐饮.*午饭/,
  );
});

test('executeAssistantActions applies a mixed batch atomically', () => {
  const before = baseState();
  const snapshot = JSON.stringify(before);
  const actions = [
    { action: 'create_event', title: '评审会', date: '2026-12-25', start: '15:00', end: '16:00', reminder: 15, project: '发布项目', note: '带材料' },
    { action: 'create_project', name: '新项目', startDate: '2026-12-24', endDate: '2027-01-10', budget: 500, description: '描述' },
    { action: 'add_task', project: '新项目', title: '拆需求', startDate: '2026-12-24' },
    { action: 'complete_task', project: '发布项目', task: '写周报' },
    { action: 'create_transaction', type: 'expense', amount: 35.5, category: '餐饮', date: '2026-12-24', note: '午饭', project: '发布项目', tags: ['午餐'] },
  ];
  const outcome = executeAssistantActions(before, actions, { now: 1700000000000, today: TODAY });
  assert.equal(outcome.submitted, true);
  assert.equal(outcome.results.length, 5);
  assert.ok(outcome.results.every((item) => item.ok));
  assert.equal(JSON.stringify(before), snapshot, 'input state must not be mutated');

  const next = outcome.state;
  assert.equal(next.events.length, 1);
  assert.equal(next.events[0].title, '评审会');
  assert.equal(next.events[0].reminder, 15);
  assert.equal(next.events[0].projectId, 'p1');
  assert.equal(next.events[0].done, false);
  assert.equal(next.events[0].note, '带材料');

  const created = next.projects.find((project) => project.name === '新项目');
  assert.ok(created);
  assert.equal(created.budget, 500);
  assert.equal(created.description, '描述');
  assert.match(created.id, /^p/);
  assert.match(created.color, /^#[0-9a-f]{6}$/i);
  assert.equal(created.tasks.length, 1);
  assert.equal(created.tasks[0].title, '拆需求');
  assert.equal(created.tasks[0].startDate, '2026-12-24');
  assert.equal(created.tasks[0].endDate, '2026-12-24');

  const doneTask = next.projects.find((project) => project.id === 'p1').tasks[0];
  assert.equal(doneTask.done, true);
  assert.equal(doneTask.completedAt, 1700000000000);

  assert.equal(next.transactions.length, 1);
  assert.equal(next.transactions[0].amount, 35.5);
  assert.equal(next.transactions[0].category, '餐饮');
  assert.equal(next.transactions[0].projectId, 'p1');
  assert.deepEqual(next.transactions[0].tags, ['午餐']);
  assert.match(next.transactions[0].id, /^t/);
});

test('executeAssistantActions rolls back the whole batch when one step fails', () => {
  const before = baseState();
  const outcome = executeAssistantActions(
    before,
    [
      { action: 'create_event', title: '评审会', date: '2026-12-25' },
      { action: 'complete_task', project: '发布项目', task: '不存在的任务' },
    ],
    { today: TODAY },
  );
  assert.equal(outcome.submitted, false);
  assert.equal(outcome.state, null);
  assert.equal(outcome.results.length, 2);
  assert.equal(outcome.results[0].ok, true);
  assert.equal(outcome.results[1].ok, false);
  assert.match(outcome.results[1].text, /找不到未完成任务/);
  assert.equal(before.events.length, 0);
  assert.equal(before.projects[0].tasks[0].done, false);
});

test('executeAssistantActions rejects duplicates and unknown projects safely', () => {
  const before = baseState();
  const duplicate = executeAssistantActions(before, [{ action: 'create_project', name: '发布项目' }], { today: TODAY });
  assert.equal(duplicate.submitted, false);
  assert.match(duplicate.results[0].text, /已存在/);

  const unknownEvent = executeAssistantActions(
    before,
    [{ action: 'create_event', title: '开会', date: '2026-12-25', project: '不存在' }],
    { today: TODAY },
  );
  assert.equal(unknownEvent.submitted, false);
  assert.match(unknownEvent.results[0].text, /找不到项目/);

  const unknownTask = executeAssistantActions(
    before,
    [{ action: 'add_task', project: '不存在', title: '任务' }],
    { today: TODAY },
  );
  assert.equal(unknownTask.submitted, false);
  assert.match(unknownTask.results[0].text, /找不到项目/);

  const duplicateTask = executeAssistantActions(
    before,
    [{ action: 'add_task', project: '发布项目', title: '写周报' }],
    { today: TODAY },
  );
  assert.equal(duplicateTask.submitted, false);
  assert.match(duplicateTask.results[0].text, /已有任务/);

  const doneAgain = executeAssistantActions(
    before,
    [{ action: 'complete_task', project: '发布项目', task: '不存在的任务' }],
    { today: TODAY },
  );
  assert.equal(doneAgain.submitted, false);

  const unknownLedgerProject = executeAssistantActions(
    before,
    [{ action: 'create_transaction', type: 'expense', amount: 10, category: '餐饮', date: '2026-12-24', project: '不存在' }],
    { today: TODAY },
  );
  assert.equal(unknownLedgerProject.submitted, false);
  assert.match(unknownLedgerProject.results[0].text, /找不到项目/);

  const badAmount = executeAssistantActions(before, [{ action: 'create_transaction', type: 'expense', amount: 0 }], {
    today: TODAY,
  });
  assert.equal(badAmount.submitted, false);
  assert.match(badAmount.results[0].text, /格式无效/);
});

test('complete_task refuses an already completed task', () => {
  const before = baseState();
  before.projects[0].tasks.push({ id: 't2', title: '已做完', done: true, completedAt: 1, startDate: null, endDate: null });
  const outcome = executeAssistantActions(
    before,
    [{ action: 'complete_task', project: '发布项目', task: '写周报' }],
    { today: TODAY },
  );
  assert.equal(outcome.submitted, true);
  assert.equal(outcome.state.projects[0].tasks[0].done, true);

  // 同名任务存在已完成和未完成两条时，应优先完成未完成的那条；全是已完成时失败。
  const onlyDone = baseState();
  onlyDone.projects[0].tasks = [
    { id: 't2', title: '写周报', done: true, completedAt: 1, startDate: null, endDate: null },
  ];
  const doneAgain = executeAssistantActions(
    onlyDone,
    [{ action: 'complete_task', project: '发布项目', task: '写周报' }],
    { today: TODAY },
  );
  assert.equal(doneAgain.submitted, false);
  assert.match(doneAgain.results[0].text, /已经是完成状态/);
});

test('executeAssistantActions handles empty or malformed input', () => {
  const empty = executeAssistantActions(baseState(), [], { today: TODAY });
  assert.equal(empty.submitted, false);
  assert.equal(empty.state, null);
  assert.deepEqual(empty.results, []);

  const malformed = executeAssistantActions(baseState(), [null, { action: 'create_event', title: '' }], {
    today: TODAY,
  });
  assert.equal(malformed.submitted, false);
  assert.equal(malformed.state, null);
  assert.equal(malformed.results.length, 1);
  assert.equal(malformed.results[0].ok, false);
});

test('context and history carry project tasks and proposed actions', () => {
  const state = {
    projects: [
      {
        id: 'p1',
        name: '发布项目',
        status: 'active',
        tasks: [
          { id: 't1', title: '写周报', done: false },
          { id: 't2', title: '已做完', done: true },
        ],
      },
      { id: 'p2', name: '暂停项目', status: 'paused', tasks: [{ id: 't3', title: '暂停任务', done: false }] },
    ],
    events: [],
    notes: [],
  };
  state.settings = { defaultReminder: 15 };
  const context = buildNoteContext(state, { includeWorkspace: true, today: TODAY });
  assert.match(context, /项目「发布项目」未完成任务：写周报/);
  assert.match(context, /新日程默认提醒：提前 15 分钟/);
  assert.doesNotMatch(context, /已做完/);
  assert.doesNotMatch(context, /暂停任务/);

  const messages = buildAssistantMessages({
    state,
    history: [
      { role: 'user', content: '明天下午三点提醒我开会' },
      {
        role: 'assistant',
        content: '已为你准备好日程操作，请确认。',
        actions: [{ action: 'create_event', title: '开会', date: '2026-12-25', start: '15:00', end: '16:00' }],
        actionsState: 'applied',
        actionResults: [{ ok: true, text: '已新增日程「开会」。' }],
      },
    ],
    includeWorkspace: true,
    today: TODAY,
  });
  assert.match(messages[0].content, /shiji-action/);
  assert.match(messages[0].content, /create_event/);
  assert.match(messages[0].content, /今天（2026-12-24）/);
  assert.match(messages[2].content, /\[提议的操作（用户已确认并执行）\]/);
  assert.match(messages[2].content, /新增日程「开会」/);
  assert.match(messages[2].content, /\[操作执行结果\]/);
  assert.match(messages[2].content, /成功：已新增日程「开会」。/);
});

test('normalizeChatMessage keeps action metadata from storage', () => {
  const message = normalizeChatMessage({
    id: 'c1',
    role: 'assistant',
    content: '好的',
    status: 'done',
    actions: [{ action: 'create_transaction', type: 'expense', amount: 12, category: '餐饮', date: '2026-12-24' }, { action: 'bad' }],
    actionsState: 'applied',
    actionResults: [{ ok: true, text: '已记录支出' }, { ok: false, text: '失败' }],
  });
  assert.equal(message.actions.length, 1);
  assert.equal(message.actionsState, 'applied');
  assert.deepEqual(message.actionResults, [
    { ok: true, text: '已记录支出' },
    { ok: false, text: '失败' },
  ]);

  const pending = normalizeChatMessage({
    role: 'assistant',
    content: '',
    actions: [{ action: 'create_event', title: '开会', date: '2026-12-25' }],
  });
  assert.ok(pending);
  assert.equal(pending.actionsState, 'pending');

  const badState = normalizeChatMessage({
    role: 'assistant',
    content: 'x',
    actions: [{ action: 'create_event', title: '开会', date: '2026-12-25' }],
    actionsState: 'weird',
  });
  assert.equal(badState.actionsState, 'pending');

  const plain = normalizeChatMessage({ role: 'assistant', content: 'x', actionsState: 'applied' });
  assert.equal(plain.actionsState, '');
  assert.equal(plain.actionsError, '');
});

test('assistant wiring renders a confirmation card and executes on click', async () => {
  const app = await readFile(new URL('../src/app.js', import.meta.url), 'utf8');
  assert.match(app, /import \{ executeAssistantActions \} from '\.\/assistant-actions\.js';/);
  assert.match(app, /parseAssistantActions,/);
  assert.match(app, /stripActionBlocks,/);
  assert.match(app, /function aiActionCardHtml\(message\)/);
  assert.match(app, /data-action="ai-apply-actions"/);
  assert.match(app, /data-action="ai-dismiss-actions"/);
  assert.match(app, /'ai-apply-actions'\(el\)/);
  assert.match(app, /'ai-dismiss-actions'\(el\)/);
  assert.match(app, /executeAssistantActions\(state, message\.actions/);
  assert.match(app, /assistantMessage\.actionsState = parsed\.actions\.length \? 'pending' : ''/);
  assert.match(app, /message\.actionsState = 'applied'/);
  assert.match(app, /message\.actionsState = 'failed'/);
  assert.match(app, /stripActionBlocks\(assistantMessage\.content, \{ partial: true \}\)/);
  assert.match(app, /aiActionCardHtml\(message\)/);

  const sw = await readFile(new URL('../sw.js', import.meta.url), 'utf8');
  assert.match(sw, /\.\/src\/assistant-actions\.js/);
  const css = await readFile(new URL('../styles.css', import.meta.url), 'utf8');
  assert.match(css, /\.ai-action-card/);
  assert.match(css, /\.ai-action-buttons/);
});


test('executeAssistantActions add_task without dates falls back to nextTaskRange', () => {
  const state = baseState();
  state.projects[0].startDate = '2026-12-24';
  state.projects[0].endDate = '2027-01-10';
  const outcome = executeAssistantActions(
    state,
    [{ action: 'add_task', project: '发布项目', title: '拆需求', startDate: null, endDate: null }],
    { now: 1700000000000, today: TODAY },
  );
  assert.equal(outcome.submitted, true);
  assert.equal(outcome.results.length, 1);
  assert.equal(outcome.results[0].ok, true);
  assert.match(outcome.results[0].text, /2026-12-24 至 2026-12-25/);
  const task = outcome.state.projects[0].tasks.find((item) => item.title === '拆需求');
  assert.ok(task);
  assert.equal(task.startDate, '2026-12-24');
  assert.equal(task.endDate, '2026-12-25');
});

test('executeAssistantActions add_task keeps explicit dates and only auto-schedules missing ones', () => {
  const state = baseState();
  state.projects[0].startDate = '2026-12-24';
  state.projects[0].endDate = '2027-01-10';
  const outcome = executeAssistantActions(
    state,
    [
      { action: 'add_task', project: '发布项目', title: '显式日期', startDate: '2026-12-28', endDate: '2026-12-28' },
      { action: 'add_task', project: '发布项目', title: '只给开始', startDate: '2026-12-30', endDate: null },
      { action: 'add_task', project: '发布项目', title: '自动排期', startDate: null, endDate: null },
    ],
    { now: 1700000000000, today: TODAY },
  );
  assert.equal(outcome.submitted, true);
  const byTitle = Object.fromEntries(outcome.state.projects[0].tasks.map((task) => [task.title, task]));
  assert.deepEqual([byTitle['显式日期'].startDate, byTitle['显式日期'].endDate], ['2026-12-28', '2026-12-28']);
  assert.deepEqual([byTitle['只给开始'].startDate, byTitle['只给开始'].endDate], ['2026-12-30', '2026-12-30']);
  // Existing scheduled tasks end on 12-30, so the next range starts 12-31.
  assert.deepEqual([byTitle['自动排期'].startDate, byTitle['自动排期'].endDate], ['2026-12-31', '2027-01-01']);
});
