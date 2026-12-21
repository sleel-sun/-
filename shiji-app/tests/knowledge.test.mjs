import test from 'node:test';
import assert from 'node:assert/strict';
import {
  NOTE_COLLECTION_FALLBACK,
  NOTE_TAG_MAX,
  emptyState,
  filterNotes,
  normalizeNote,
  normalizeNoteTags,
  normalizeState,
  noteCollection,
  noteCollectionList,
  noteExcerpt,
  noteStats,
  noteTagList,
  noteWordCount,
  parseImportedState,
  seedState,
} from '../src/model.js';

const note = (overrides = {}) =>
  normalizeNote({
    id: 'n1',
    title: '示例',
    content: '正文内容',
    collection: '工作方法',
    tags: ['清单'],
    pinned: false,
    createdAt: 1_000,
    updatedAt: 2_000,
    ...overrides,
  });

test('normalizeNote fills defaults and rejects blank notes', () => {
  assert.equal(normalizeNote(null), null);
  assert.equal(normalizeNote({ title: '   ', content: ' \n ' }), null);
  const untitled = normalizeNote({ content: '只有正文', createdAt: 'abc' });
  assert.equal(untitled.title, '未命名笔记');
  assert.equal(untitled.collection, '');
  assert.deepEqual(untitled.tags, []);
  assert.equal(untitled.pinned, false);
  assert.equal(untitled.updatedAt, untitled.createdAt);
  assert.ok(Number.isFinite(untitled.createdAt));
  const kept = note();
  assert.equal(kept.id, 'n1');
  assert.equal(kept.createdAt, 1_000);
  assert.equal(kept.updatedAt, 2_000);
});

test('normalizeNote trims, clamps and normalizes fields', () => {
  const raw = note({
    title: `  ${'长'.repeat(200)}  `,
    content: 'a\r\nb\rc',
    collection: '  ' + '栏'.repeat(60) + '  ',
    tags: '设计, 读书；设计  #设计  旅行\n工作',
    updatedAt: 500,
  });
  assert.equal(raw.title.length, 120);
  assert.equal(raw.content, 'a\nb\nc');
  assert.ok(raw.collection.length <= 40);
  assert.deepEqual(raw.tags, ['设计', '读书', '旅行', '工作']);
  // updatedAt can never be earlier than createdAt.
  assert.equal(raw.updatedAt, 1_000);
});

test('normalizeNoteTags dedupes case-insensitively and caps count', () => {
  assert.deepEqual(normalizeNoteTags('Design, design; DESIGN '), ['Design']);
  assert.deepEqual(normalizeNoteTags('##read #read 书'), ['read', '书']);
  const many = Array.from({ length: NOTE_TAG_MAX + 4 }, (_, i) => `tag${i}`).join(' ');
  assert.equal(normalizeNoteTags(many).length, NOTE_TAG_MAX);
  assert.deepEqual(normalizeNoteTags(undefined), []);
});

test('noteCollection falls back to 未分类', () => {
  assert.equal(noteCollection({ collection: '' }), NOTE_COLLECTION_FALLBACK);
  assert.equal(noteCollection({ collection: '设计笔记' }), '设计笔记');
});

test('noteWordCount ignores whitespace and noteExcerpt strips markdown', () => {
  assert.equal(noteWordCount({ content: '一二 三\n四五' }), 5);
  const excerpt = noteExcerpt(
    {
      content:
        '# 标题\n\n- **重点**内容 [链接](https://example.com)\n\n```js\nconst a = 1;\n```\n> 引用',
    },
    60,
  );
  assert.ok(!excerpt.includes('#'));
  assert.ok(!excerpt.includes('**'));
  assert.ok(!excerpt.includes('const a'));
  assert.ok(excerpt.includes('重点内容 链接'));
  assert.ok(noteExcerpt({ content: 'x'.repeat(200) }, 50).endsWith('…'));
  assert.equal(noteExcerpt({ content: '' }), '');
});

test('collections and tags are counted and sorted', () => {
  const notes = [
    note({ id: 'a', collection: '', tags: ['书', '设计'] }),
    note({ id: 'b', collection: '设计笔记', tags: ['设计', '设计'] }),
    note({ id: 'c', collection: '工作方法', tags: ['书'] }),
  ];
  assert.deepEqual(noteCollectionList(notes), [
    { name: '工作方法', count: 1 },
    { name: '设计笔记', count: 1 },
    { name: '未分类', count: 1 },
  ]);
  assert.deepEqual(noteTagList(notes), [
    { name: '设计', count: 2 },
    { name: '书', count: 2 },
  ]);
});

test('filterNotes matches query, collection and tag, keeping pinned first', () => {
  const notes = [
    note({ id: 'a', title: '旧笔记', collection: '工作方法', tags: ['书'], pinned: false, createdAt: 1, updatedAt: 100 }),
    note({ id: 'b', title: '置顶', collection: '工作方法', tags: ['书'], pinned: true, createdAt: 1, updatedAt: 10 }),
    note({ id: 'c', title: '设计', collection: '设计笔记', tags: ['设计'], createdAt: 1, updatedAt: 300 }),
    note({ id: 'd', content: '正文里藏着 关键词', collection: '生活灵感', createdAt: 1, updatedAt: 200 }),
  ];
  assert.deepEqual(
    filterNotes(notes, { collection: '工作方法' }).map((item) => item.id),
    ['b', 'a'],
  );
  assert.deepEqual(
    filterNotes(notes, { tag: '书' }).map((item) => item.id),
    ['b', 'a'],
  );
  assert.deepEqual(
    filterNotes(notes, { query: '关键词' }).map((item) => item.id),
    ['d'],
  );
  assert.deepEqual(
    filterNotes(notes, { query: '#设计' }).map((item) => item.id),
    ['c'],
  );
  assert.deepEqual(
    filterNotes(notes, { sort: 'updated', collection: 'all', query: '' }).map((item) => item.id),
    ['b', 'c', 'd', 'a'],
  );
  assert.deepEqual(
    filterNotes(
      [
        note({ id: 't1', title: 'Beta', pinned: false }),
        note({ id: 't2', title: 'alpha', pinned: false }),
        note({ id: 't3', title: 'Gamma', pinned: true }),
      ],
      { sort: 'title' },
    ).map((item) => item.id),
    ['t3', 't2', 't1'],
  );
  assert.deepEqual(filterNotes(notes, { sort: 'created' }).map((item) => item.id), [
    'b',
    'c',
    'd',
    'a',
  ]);
  assert.deepEqual(filterNotes(notes, { collection: '不存在' }), []);
});

test('noteStats summarizes counts and recent updates', () => {
  const now = 1_700_000_000_000;
  const notes = [
    note({ id: 'a', updatedAt: now - 100, pinned: true, content: '一二三' }),
    note({ id: 'b', updatedAt: now - 8 * 86_400_000, content: '四' }),
    note({ id: 'c', collection: '生活灵感', tags: ['旅行'] }),
  ];
  const stats = noteStats(notes, now);
  assert.equal(stats.total, 3);
  assert.equal(stats.pinned, 1);
  assert.equal(stats.collections, 2);
  assert.equal(stats.tags, 2);
  assert.equal(stats.words, 3 + 1 + 4);
  assert.equal(stats.recent, 1);
});

test('state round-trips notes and tolerates missing or bad entries', () => {
  const seed = seedState(new Date());
  assert.equal(seed.notes.length, 4);
  assert.ok(seed.notes.every((item) => item.title && item.content && item.tags.length));
  const rehydrated = normalizeState(JSON.parse(JSON.stringify(seed)));
  assert.deepEqual(rehydrated.notes, seed.notes);

  const legacy = normalizeState({
    projects: [],
    events: [],
    transactions: [],
    settings: { monthlyBudget: 0 },
  });
  assert.deepEqual(legacy.notes, []);
  assert.deepEqual(emptyState().notes, []);

  const messy = normalizeState({
    projects: [],
    events: [],
    transactions: [],
    notes: [null, { title: 'ok' }, { title: '' }, 'bad', { title: '  ' }],
  });
  assert.equal(messy.notes.length, 1);
  assert.equal(messy.notes[0].title, 'ok');
});

test('imported backup carries notes through parseImportedState', () => {
  const backup = {
    projects: [],
    events: [],
    transactions: [],
    notes: [{ title: '备份里的笔记', content: '正文', tags: ['备份'], pinned: true }],
  };
  const imported = parseImportedState(backup);
  assert.equal(imported.notes.length, 1);
  assert.equal(imported.notes[0].title, '备份里的笔记');
  assert.equal(imported.notes[0].pinned, true);
  // Backups without a notes array still import, with an empty shelf.
  const legacy = parseImportedState({ projects: [], events: [], transactions: [] });
  assert.deepEqual(legacy.notes, []);
});

test('notes keep attachment metadata, project link and limits', () => {
  const attachments = Array.from({ length: 10 }, (_, index) => ({
    id: `f${index}`,
    name: `文件${index}.png`,
    type: 'image/png',
    size: 100 + index,
    kind: 'image',
    createdAt: 1_000 + index,
  }));
  const stored = normalizeNote({
    title: '带附件的笔记',
    content: '正文',
    projectId: '  p1  ',
    attachments: [null, ...attachments],
  });
  assert.equal(stored.projectId, 'p1');
  assert.equal(stored.attachments.length, 8);
  assert.equal(stored.attachments[0].name, '文件0.png');
  assert.equal(stored.attachments[0].kind, 'image');

  const blank = normalizeNote({ title: '空白项目', content: 'x' });
  assert.equal(blank.projectId, '');
  assert.deepEqual(blank.attachments, []);
});

test('backup import drops project links that no longer exist', () => {
  const imported = parseImportedState({
    projects: [{ id: 'p1', name: '项目一' }],
    events: [],
    transactions: [],
    notes: [
      { id: 'n1', title: '保留', content: 'x', projectId: 'p1' },
      { id: 'n2', title: '失效', content: 'y', projectId: 'p9' },
    ],
  });
  assert.equal(imported.notes[0].projectId, 'p1');
  assert.equal(imported.notes[1].projectId, '');
});
