/**
 * 把 AI 助手提议的操作真正写入项目数据。
 * 输入是 ai.js 里 normalizeAssistantAction 归一化后的操作；
 * 执行前整体复制数据，全部成功才一起提交，避免做到一半留下脏数据。
 */

import { normalizeAssistantAction } from './ai.js';
import {
  PROJECT_COLORS,
  addDays,
  categoriesFor,
  isDateStr,
  nextTaskRange,
  roundMoney,
  todayStr,
  uid,
} from './model.js';

const MAX_TASK_TITLE = 80;
const MAX_PROJECT_NAME = 60;
const MAX_ACTION_AMOUNT = 99999999.99;

function cloneState(state) {
  if (typeof structuredClone === 'function') {
    try {
      return structuredClone(state);
    } catch {
      /* 退化为 JSON 复制 */
    }
  }
  return JSON.parse(JSON.stringify(state));
}

function findProject(projects, name) {
  const target = String(name ?? '').trim().toLowerCase();
  if (!target) return null;
  return (
    projects.find((project) => String(project?.name ?? '').trim().toLowerCase() === target) || null
  );
}

function findTask(project, title) {
  const target = String(title ?? '').trim().toLowerCase();
  if (!target) return null;
  const tasks = Array.isArray(project.tasks) ? project.tasks : [];
  return (
    tasks.find((task) => !task.done && String(task?.title ?? '').trim().toLowerCase() === target) ||
    tasks.find((task) => String(task?.title ?? '').trim().toLowerCase() === target) ||
    null
  );
}

function applyOne(next, action, now) {
  const projects = next.projects;
  const name = action?.action;

  if (name === 'create_event') {
    const title = String(action.title ?? '').trim().slice(0, MAX_TASK_TITLE);
    if (!title) return { ok: false, text: '日程缺少标题，未新增。' };
    if (!isDateStr(action.date)) return { ok: false, text: `日程「${title}」的日期无效，未新增。` };
    let projectId = null;
    if (action.project) {
      const project = findProject(projects, action.project);
      if (!project) return { ok: false, text: `找不到项目「${action.project}」，日程「${title}」未新增。` };
      projectId = project.id;
    }
    next.events.push({
      id: uid('e'),
      title,
      date: action.date,
      start: action.start,
      end: action.end,
      allDay: Boolean(action.allDay),
      reminder: action.reminder ?? null,
      projectId,
      note: action.note ?? '',
      done: false,
      completedAt: null,
      createdAt: now,
    });
    return { ok: true, text: `已新增日程「${title}」（${action.date}）。` };
  }

  if (name === 'create_project') {
    const projectName = String(action.name ?? '').trim().slice(0, MAX_PROJECT_NAME);
    if (!projectName) return { ok: false, text: '项目缺少名称，未新建。' };
    if (findProject(projects, projectName)) {
      return { ok: false, text: `项目「${projectName}」已存在，未重复新建。` };
    }
    if (!isDateStr(action.startDate) || !isDateStr(action.endDate)) {
      return { ok: false, text: `项目「${projectName}」的日期无效，未新建。` };
    }
    const startDate = action.startDate;
    const endDate = action.endDate < startDate ? startDate : action.endDate;
    const budgetNumber = Number(action.budget);
    next.projects.push({
      id: uid('p'),
      name: projectName,
      description: action.description ?? '',
      color: /^#[0-9a-fA-F]{6}$/.test(action.color || '')
        ? action.color
        : PROJECT_COLORS[next.projects.length % PROJECT_COLORS.length],
      status: ['active', 'paused', 'done'].includes(action.status) ? action.status : 'active',
      budget:
        Number.isFinite(budgetNumber) && budgetNumber > 0
          ? roundMoney(Math.min(budgetNumber, MAX_ACTION_AMOUNT))
          : 0,
      startDate,
      endDate,
      tasks: [],
      createdAt: now,
    });
    return { ok: true, text: `已新建项目「${projectName}」（${startDate} 至 ${endDate}）。` };
  }

  if (name === 'add_task') {
    const project = findProject(projects, action.project);
    if (!project) return { ok: false, text: `找不到项目「${action.project}」，任务未添加。` };
    const title = String(action.title ?? '').trim().slice(0, MAX_TASK_TITLE);
    if (!title) return { ok: false, text: '任务缺少标题，未添加。' };
    const tasks = Array.isArray(project.tasks) ? project.tasks : [];
    if (tasks.some((task) => String(task?.title ?? '').trim().toLowerCase() === title.toLowerCase())) {
      return { ok: false, text: `项目「${project.name}」里已有任务「${title}」，未重复添加。` };
    }
    let startDate = isDateStr(action.startDate) ? action.startDate : null;
    let endDate = isDateStr(action.endDate) ? action.endDate : null;
    if (startDate && !endDate) endDate = startDate;
    if (!startDate && endDate) startDate = endDate;
    if (startDate && endDate && endDate < startDate) endDate = startDate;
    if (!startDate) {
      const suggested =
        nextTaskRange(
          tasks,
          isDateStr(project.startDate) ? project.startDate : todayStr(),
          isDateStr(project.endDate) ? project.endDate : addDays(todayStr(), 30),
        ) || null;
      if (suggested) {
        startDate = suggested.startDate;
        endDate = suggested.endDate;
      }
    }
    project.tasks = tasks;
    project.tasks.push({ id: uid('task'), title, done: false, completedAt: null, startDate, endDate });
    return {
      ok: true,
      text: `已给项目「${project.name}」添加任务「${title}」${
        startDate && endDate ? `（${startDate}${endDate !== startDate ? ` 至 ${endDate}` : ''}）` : ''
      }，已排入日程。`,
    };
  }

  if (name === 'complete_task') {
    const project = findProject(projects, action.project);
    if (!project) return { ok: false, text: `找不到项目「${action.project}」，任务未完成。` };
    const task = findTask(project, action.task);
    if (!task) return { ok: false, text: `项目「${project.name}」里找不到未完成任务「${action.task}」。` };
    if (task.done) return { ok: false, text: `任务「${task.title}」已经是完成状态。` };
    task.done = true;
    task.completedAt = now;
    return { ok: true, text: `已完成项目「${project.name}」的任务「${task.title}」。` };
  }

  if (name === 'create_transaction') {
    const type = action.type === 'income' ? 'income' : 'expense';
    const amountNumber = Number(action.amount);
    if (!Number.isFinite(amountNumber) || amountNumber <= 0 || amountNumber > MAX_ACTION_AMOUNT) {
      return { ok: false, text: '记账金额无效，未记录。' };
    }
    if (!isDateStr(action.date)) return { ok: false, text: '记账日期无效，未记录。' };
    let projectId = null;
    if (action.project) {
      const project = findProject(projects, action.project);
      if (!project) return { ok: false, text: `找不到项目「${action.project}」，这笔账未记录。` };
      projectId = project.id;
    }
    const allowed = categoriesFor(type);
    const category = allowed.includes(action.category) ? action.category : allowed[allowed.length - 1];
    const tags = Array.isArray(action.tags)
      ? Array.from(
          new Set(
            action.tags
              .map((tag) => String(tag ?? '').trim().replace(/^#/, ''))
              .filter(Boolean)
              .slice(0, 8),
          ),
        )
      : [];
    next.transactions.push({
      id: uid('t'),
      type,
      amount: roundMoney(amountNumber),
      category,
      projectId,
      date: action.date,
      note: String(action.note ?? '').slice(0, 200),
      tags,
      attachments: [],
      createdAt: now,
    });
    return {
      ok: true,
      text: `${type === 'income' ? '已记录收入' : '已记录支出'} ¥${roundMoney(amountNumber)}（${category}，${action.date}）。`,
    };
  }

  return { ok: false, text: '不支持的操作类型，已忽略。' };
}

/**
 * 执行一批 AI 操作。只返回新 state，不修改传入的 state。
 * 全部成功返回 state 与 submitted=true；任一项失败则 state 返回 null（整体不写入），
 * 但 results 会给出每一项的成功/失败说明，调用方可以据此决定后续处理。
 * 结果里的状态是全新创建的对象，便于调用方安全处理。
 */
export function executeAssistantActions(state, actions, { now = Date.now(), today = '' } = {}) {
  const list = Array.isArray(actions) ? actions : [];
  if (!list.length) return { state: null, results: [], submitted: false };
  const workingToday = isDateStr(today) ? today : todayStr();
  const next = cloneState(state || {});
  next.events = Array.isArray(next.events) ? next.events : [];
  next.projects = Array.isArray(next.projects) ? next.projects : [];
  next.transactions = Array.isArray(next.transactions) ? next.transactions : [];
  const results = [];
  for (const action of list) {
    const normalized = normalizeAssistantAction(action, { today: workingToday });
    if (!normalized) {
      results.push({ ok: false, text: '有一个操作格式无效，已忽略。' });
      // 格式无效同样视为本批失败，整体不写入。
      return { state: null, results, submitted: false };
    }
    const result = applyOne(next, normalized, now);
    results.push(result);
    if (!result.ok) {
      // 任一步失败就整体放弃，不修改任何数据。
      return { state: null, results, submitted: false };
    }
  }
  return { state: next, results, submitted: results.every((item) => item.ok) };
}
