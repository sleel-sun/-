import test from 'node:test';
import assert from 'node:assert/strict';
import {
  AI_CHAT_KEY,
  AI_CHAT_MAX,
  buildAssistantMessages,
  buildChatBody,
  buildNoteContext,
  chatEndpoint,
  clearAiChat,
  extractDeltaText,
  extractMessageText,
  isAiConfigured,
  loadAiChat,
  normalizeAiSettings,
  normalizeChatMessage,
  noteAiMessages,
  parseTagsFromAi,
  saveAiChat,
  streamChat,
} from '../src/ai.js';

function memoryStorage(initial = {}) {
  const data = new Map(Object.entries(initial));
  return {
    getItem: (key) => (data.has(key) ? data.get(key) : null),
    setItem: (key, value) => data.set(key, String(value)),
    removeItem: (key) => data.delete(key),
  };
}

function sseResponse(chunks, headers = { 'content-type': 'text/event-stream' }) {
  const encoder = new TextEncoder();
  return {
    ok: true,
    status: 200,
    headers: { get: (name) => headers[String(name).toLowerCase()] ?? null },
    body: {
      getReader() {
        let index = 0;
        return {
          async read() {
            if (index >= chunks.length) return { done: true, value: undefined };
            return { done: false, value: encoder.encode(chunks[index++]) };
          },
          releaseLock() {},
        };
      },
    },
  };
}

test('normalizeAiSettings trims values and rejects non-http base urls', () => {
  const settings = normalizeAiSettings({
    baseUrl: '  https://example.com/v1///  ',
    model: '  gpt-test ',
    apiKey: '  sk-123  ',
  });
  assert.deepEqual(settings, {
    baseUrl: 'https://example.com/v1',
    model: 'gpt-test',
    apiKey: 'sk-123',
  });
  assert.equal(normalizeAiSettings({ baseUrl: 'ftp://example.com' }).baseUrl, '');
  assert.equal(normalizeAiSettings(null).baseUrl, '');
});

test('isAiConfigured needs base url and model', () => {
  assert.equal(isAiConfigured({ baseUrl: 'https://a.com/v1', model: 'm' }), true);
  assert.equal(isAiConfigured({ baseUrl: 'https://a.com/v1', model: '' }), false);
  assert.equal(isAiConfigured({ baseUrl: '', model: 'm' }), false);
});

test('chatEndpoint keeps full path and rejects invalid base urls', () => {
  assert.equal(chatEndpoint('https://a.com/v1'), 'https://a.com/v1/chat/completions');
  assert.equal(chatEndpoint('https://a.com/v1/'), 'https://a.com/v1/chat/completions');
  assert.equal(chatEndpoint('https://a.com/v1/chat/completions'), 'https://a.com/v1/chat/completions');
  assert.equal(chatEndpoint('not-a-url'), '');
});

test('buildChatBody filters messages and adds max_tokens when given', () => {
  const body = buildChatBody({
    model: 'm',
    messages: [
      { role: 'system', content: 's' },
      { role: 'tool', content: 'ignored' },
      { role: 'user', content: 123 },
      null,
    ],
    stream: false,
    maxTokens: 12.9,
  });
  assert.deepEqual(body, {
    model: 'm',
    messages: [
      { role: 'system', content: 's' },
      { role: 'user', content: '123' },
    ],
    stream: false,
    max_tokens: 12,
  });
});

test('extractMessageText and extractDeltaText read common payload shapes', () => {
  assert.equal(extractMessageText({ choices: [{ message: { content: ' 你好 ' } }] }), '你好');
  assert.equal(
    extractMessageText({ choices: [{ message: { content: [{ text: '你' }, { text: '好' }] } }] }),
    '你好',
  );
  assert.equal(extractDeltaText({ choices: [{ delta: { content: '片段' } }] }), '片段');
  assert.equal(extractDeltaText({ choices: [{ text: '文本' }] }), '文本');
  assert.equal(extractDeltaText({}), '');
});

test('noteAiMessages includes note, project and supports every action', () => {
  for (const action of ['summary', 'polish', 'title', 'tags', 'continue']) {
    const messages = noteAiMessages(
      action,
      { title: '周会记录', content: '讨论了发布安排', tags: ['工作'], collection: '工作方法' },
      { name: '时迹改版' },
    );
    assert.equal(messages[0].role, 'system');
    assert.equal(messages[1].role, 'user');
    assert.match(messages[1].content, /周会记录/);
    assert.match(messages[1].content, /讨论了发布安排/);
    assert.match(messages[1].content, /所属项目：时迹改版/);
    assert.match(messages[1].content, /栏目：工作方法/);
    assert.match(messages[1].content, /已有标签：工作/);
  }
  assert.throws(() => noteAiMessages('unknown', { title: 'x', content: 'y' }), /不支持的 AI 笔记操作/);
});

test('parseTagsFromAi splits, cleans, dedupes and limits tags', () => {
  const tags = parseTagsFromAi('标签： #工作、设计, 工作；「灵感」\n- 123. 测试 一 二 三 四 五 六 七 八 九');
  assert.equal(tags.length, 8);
  assert.deepEqual(tags.slice(0, 4), ['工作', '设计', '灵感', '测试']);
  assert.equal(new Set(tags).size, tags.length);
});

test('buildNoteContext includes workspace overview and selected notes', () => {
  const state = {
    projects: [
      { id: 'p1', name: '发布项目', status: 'active' },
      { id: 'p2', name: '暂停项目', status: 'paused' },
    ],
    events: [
      { id: 'e2', title: '评审', date: '2026-12-22', start: '10:00', end: '11:00', done: false },
      { id: 'e1', title: '晨会', date: '2026-12-21', start: '09:00', end: '09:30', done: false, allDay: false },
      { id: 'e3', title: '已完成', date: '2026-12-21', start: '08:00', end: '08:30', done: true },
      { id: 'e4', title: '明天全天', date: '2026-12-22', allDay: true, done: false },
    ],
    notes: [
      { id: 'n1', title: '笔记一', content: '正文一', collection: '工作方法', tags: ['清单'] },
      { id: 'n2', title: '笔记二', content: '正文二' },
    ],
  };
  const context = buildNoteContext(state, {
    noteIds: ['n1'],
    includeWorkspace: true,
    today: '2026-12-21',
  });
  assert.match(context, /今天：2026-12-21/);
  assert.match(context, /进行中项目：发布项目/);
  assert.doesNotMatch(context, /暂停项目/);
  assert.match(context, /2026-12-21 09:00-09:30 晨会/);
  assert.match(context, /2026-12-22 全天 明天全天/);
  assert.doesNotMatch(context, /已完成/);
  assert.match(context, /笔记一/);
  assert.doesNotMatch(context, /笔记二/);

  const onlyNotes = buildNoteContext(state, { noteIds: ['n2'], includeWorkspace: false });
  assert.match(onlyNotes, /笔记二/);
  assert.doesNotMatch(onlyNotes, /工作区概览/);
});

test('buildAssistantMessages puts system context first and skips empty history', () => {
  const messages = buildAssistantMessages({
    state: { projects: [], events: [], notes: [{ id: 'n1', title: '笔记', content: '内容' }] },
    history: [
      { role: 'user', content: ' 帮我看一下 ' },
      { role: 'assistant', content: '好的' },
      { role: 'user', content: '   ' },
      { role: 'system', content: '被忽略' },
    ],
    noteIds: ['n1'],
    includeWorkspace: false,
    today: '2026-12-21',
  });
  assert.equal(messages[0].role, 'system');
  assert.match(messages[0].content, /笔记/);
  assert.deepEqual(
    messages.slice(1).map((message) => message.role),
    ['user', 'assistant'],
  );
  assert.equal(messages[1].content, '帮我看一下');
});

test('chat message persistence normalizes and trims to the cap', () => {
  const storage = memoryStorage();
  const list = [];
  for (let index = 0; index < AI_CHAT_MAX + 5; index += 1) {
    list.push({ role: 'user', content: `消息 ${index}` });
  }
  assert.equal(saveAiChat(list, storage), true);
  const loaded = loadAiChat(storage);
  assert.equal(loaded.length, AI_CHAT_MAX);
  assert.equal(loaded[0].content, `消息 5`);
  assert.equal(loaded.at(-1).content, `消息 ${AI_CHAT_MAX + 4}`);
  assert.equal(loaded[0].status, 'done');

  const invalid = normalizeChatMessage({ role: 'tool', content: 'x' });
  assert.equal(invalid, null);
  const errorOnly = normalizeChatMessage({ role: 'assistant', content: '', error: '失败了' });
  assert.equal(errorOnly.status, 'done');
  assert.equal(errorOnly.error, '失败了');

  assert.equal(clearAiChat(storage), true);
  assert.deepEqual(loadAiChat(storage), []);
  assert.equal(storage.getItem(AI_CHAT_KEY), null);
});

test('streamChat parses SSE chunks split across reads', async () => {
  const payload = sseResponse([
    'data: {"choices":[{"delta":{"content":"你"}}]}\n\nda',
    'ta: {"choices":[{"delta":{"content":"好"}}]}\n\n',
    'data: [DONE]\n\n',
  ]);
  const tokens = [];
  let requestBody = null;
  const text = await streamChat({
    baseUrl: 'https://example.com/v1',
    apiKey: 'sk-test',
    model: 'test-model',
    messages: [{ role: 'user', content: '你好' }],
    onToken: (token) => tokens.push(token),
    fetchImpl: async (endpoint, init) => {
      assert.equal(endpoint, 'https://example.com/v1/chat/completions');
      assert.equal(init.headers.Authorization, 'Bearer sk-test');
      requestBody = JSON.parse(init.body);
      return payload;
    },
  });
  assert.equal(text, '你好');
  assert.deepEqual(tokens, ['你', '好']);
  assert.equal(requestBody.model, 'test-model');
  assert.equal(requestBody.stream, true);
});

test('streamChat falls back to JSON responses and reports http errors', async () => {
  const jsonResponse = {
    ok: true,
    status: 200,
    headers: { get: () => 'application/json' },
    json: async () => ({ choices: [{ message: { content: '完整回答' } }] }),
  };
  const received = [];
  const text = await streamChat({
    baseUrl: 'https://example.com/v1',
    model: 'm',
    messages: [{ role: 'user', content: 'hi' }],
    onToken: (token) => received.push(token),
    fetchImpl: async () => jsonResponse,
  });
  assert.equal(text, '完整回答');
  assert.deepEqual(received, ['完整回答']);

  await assert.rejects(
    streamChat({
      baseUrl: 'https://example.com/v1',
      model: 'm',
      messages: [],
      fetchImpl: async () => ({
        ok: false,
        status: 401,
        headers: { get: () => 'application/json' },
        text: async () => JSON.stringify({ error: { message: 'invalid key' } }),
      }),
    }),
    /401/,
  );

  await assert.rejects(streamChat({ baseUrl: '', model: 'm', messages: [] }), /接口地址/);
  await assert.rejects(
    streamChat({ baseUrl: 'https://example.com/v1', model: '', messages: [] }),
    /模型名称/,
  );
});

test('streamChat surfaces aborted requests', async () => {
  const controller = new AbortController();
  controller.abort();
  await assert.rejects(
    streamChat({
      baseUrl: 'https://example.com/v1',
      model: 'm',
      messages: [],
      signal: controller.signal,
      fetchImpl: async () => {
        throw new Error('should not be called');
      },
    }),
    (error) => error.name === 'AbortError',
  );
});
