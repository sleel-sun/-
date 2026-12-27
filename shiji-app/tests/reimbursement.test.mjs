import test from 'node:test';
import assert from 'node:assert/strict';
import { normalizeState } from '../src/model.js';
import {
  REIMBURSEMENT_COLUMNS,
  buildReimbursementCsv,
  defaultReimbursementRange,
  filterReimbursements,
  formatExportTime,
  reimbursementFileName,
  reimbursementSummary,
  reimbursementTags,
} from '../src/reimbursement.js';

const base = {
  id: 't1',
  type: 'expense',
  amount: 120.5,
  category: '交通',
  projectId: 'p1',
  date: '2026-12-05',
  note: '高铁票',
  createdAt: 1000,
};

test('normalizeTransaction normalizes and keeps transaction tags', () => {
  const tagsOf = (rawTags) => {
    const state = normalizeState({
      version: 1,
      projects: [],
      events: [],
      transactions: [rawTags === undefined ? base : { ...base, tags: rawTags }],
      notes: [],
    });
    return state.transactions[0].tags;
  };
  assert.deepEqual(tagsOf('#差旅 报销,差旅; 会议 '), ['差旅', '报销', '会议']);
  assert.deepEqual(tagsOf(undefined), []);
  assert.deepEqual(tagsOf(['a', 'A', '#b']), ['a', 'b']);
});

test('filterReimbursements keeps only expenses in the inclusive date range and matches tag', () => {
  const list = [
    { ...base, id: 'a', date: '2026-12-01', tags: ['差旅'], createdAt: 2 },
    { ...base, id: 'b', date: '2026-12-01', tags: ['差旅'], createdAt: 1 },
    { ...base, id: 'c', date: '2026-12-31', tags: ['办公'], createdAt: 3 },
    { ...base, id: 'd', date: '2026-11-30', tags: ['差旅'], createdAt: 4 },
    { ...base, id: 'e', date: '2027-01-01', tags: ['差旅'], createdAt: 5 },
    { ...base, id: 'f', type: 'income', date: '2026-12-10', tags: ['差旅'], createdAt: 6 },
  ];
  assert.deepEqual(
    filterReimbursements(list, { from: '2026-12-01', to: '2026-12-31', tag: '差旅' }).map(
      (item) => item.id,
    ),
    ['b', 'a'],
  );
  assert.deepEqual(
    filterReimbursements(list, { from: '2026-12-01', to: '2026-12-31', tag: '' }).map(
      (item) => item.id,
    ),
    ['b', 'a', 'c'],
  );
  assert.deepEqual(
    filterReimbursements(list, { from: '2026-12-01', to: '2026-12-31', tag: '不存在的标签' }),
    [],
  );
  assert.deepEqual(filterReimbursements(list, { from: '2026-12-31', to: '2026-12-01' }), []);
  assert.deepEqual(filterReimbursements(list, { from: '', to: '' }), []);
});

test('reimbursementTags ranks expense tags by usage, case-insensitively', () => {
  const list = [
    { ...base, tags: ['差旅', '办公'] },
    { ...base, tags: ['差旅'] },
    { ...base, tags: ['差旅'] },
    { ...base, type: 'income', tags: ['收入'] },
    { ...base, tags: ['办公'] },
  ];
  assert.deepEqual(reimbursementTags(list), ['差旅', '办公']);
  assert.deepEqual(reimbursementTags([{ ...base, tags: [] }]), []);
  assert.deepEqual(reimbursementTags(null), []);
});

test('reimbursementSummary counts items and rounds the total', () => {
  const summary = reimbursementSummary([{ ...base, amount: 0.1 }, { ...base, amount: 0.2 }]);
  assert.deepEqual(summary, { count: 2, total: 0.3 });
  assert.deepEqual(reimbursementSummary(null), { count: 0, total: 0 });
});

test('buildReimbursementCsv writes the shared column layout, totals and escaped text', () => {
  const list = [
    {
      ...base,
      id: 'a',
      date: '2026-12-01',
      category: '交通',
      amount: 120.5,
      note: '高铁票, "二等座"',
      tags: ['差旅', '报销'],
      projectId: 'p1',
      attachments: [{ name: '发票.pdf' }, { name: '行程单, 盖章版.png' }],
    },
    {
      ...base,
      id: 'b',
      date: '2026-12-02',
      category: '餐饮',
      amount: 30,
      note: '=SUM(A1)',
      tags: [],
      projectId: null,
    },
  ];
  const csv = buildReimbursementCsv(list, {
    from: '2026-12-01',
    to: '2026-12-31',
    tag: '差旅',
    projectName: (id) => (id === 'p1' ? '出行, 项目' : ''),
    now: new Date(2026, 11, 24, 15, 5),
  });
  const lines = csv.split('\r\n');
  assert.equal(lines[0], '报销明细表');
  assert.equal(lines[1], '统计范围,2026-12-01 至 2026-12-31');
  assert.equal(lines[2], '标签,差旅');
  assert.equal(lines[3], '导出时间,2026-12-24 15:05');
  assert.equal(lines[4], ',');
  assert.equal(lines[5], REIMBURSEMENT_COLUMNS.join(','));
  assert.equal(
    lines[6],
    '1,2026-12-01,交通,"出行, 项目",差旅 报销,"高铁票, ""二等座""",120.50,"发票.pdf、行程单, 盖章版.png"',
  );
  assert.equal(lines[7], "2,2026-12-02,餐饮,未关联项目,,'=SUM(A1),30.00,");
  assert.equal(lines[8], '合计（2 笔）,,,,,,150.50,');
  assert.equal(lines.length, 9);
});

test('buildReimbursementCsv protects formula-like attachment names in the attachment column', () => {
  const csv = buildReimbursementCsv(
    [{ ...base, category: '交通', note: '单据', tags: [], attachments: [{ name: '=1+1' }] }],
    { from: '2026-12-01', to: '2026-12-31', now: new Date(2026, 11, 24, 15, 5) },
  );
  assert.ok(csv.split('\r\n')[6].endsWith(",'=1+1"), csv);
});

test('normalizeTransaction keeps attachment metadata but drops invalid entries', () => {
  const state = normalizeState({
    version: 1,
    projects: [],
    events: [],
    transactions: [
      {
        ...base,
        attachments: [
          { id: 'f1', name: '发票.pdf', type: 'application/pdf', size: 12, createdAt: 123 },
          { name: '没有 id' },
          null,
        ],
      },
    ],
    notes: [],
  });
  assert.deepEqual(state.transactions[0].attachments, [
    {
      id: 'f1',
      name: '发票.pdf',
      type: 'application/pdf',
      size: 12,
      kind: 'file',
      createdAt: 123,
    },
  ]);
});

test('reimbursementFileName makes safe names and export time pads fields', () => {
  assert.equal(
    reimbursementFileName({ from: '2026-12-01', to: '2026-12-31', tag: '差旅/出差' }),
    '报销明细表_2026-12-01_2026-12-31_差旅_出差.csv',
  );
  assert.equal(
    reimbursementFileName({ from: '2026-12-01', to: '2026-12-31', tag: '' }),
    '报销明细表_2026-12-01_2026-12-31.csv',
  );
  assert.equal(formatExportTime(new Date(2026, 0, 2, 3, 4)), '2026-01-02 03:04');
});

test('defaultReimbursementRange covers the ledger month and clamps the current month to today', () => {
  assert.deepEqual(defaultReimbursementRange('2026-12', '2026-12-24'), {
    from: '2026-12-01',
    to: '2026-12-24',
  });
  assert.deepEqual(defaultReimbursementRange('2026-11', '2026-12-24'), {
    from: '2026-11-01',
    to: '2026-11-30',
  });
  assert.deepEqual(defaultReimbursementRange('bad', '2026-12-24'), {
    from: '2026-12-01',
    to: '2026-12-24',
  });
});
