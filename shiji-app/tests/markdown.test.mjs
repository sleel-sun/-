import test from 'node:test';
import assert from 'node:assert/strict';
import { renderNoteMarkdown } from '../src/markdown.js';

test('renders headings, paragraphs and hard line breaks', () => {
  const html = renderNoteMarkdown('# 一级\n## 二级\n\n第一行\n第二行\n\n第三段');
  assert.ok(html.includes('<h1>一级</h1>'));
  assert.ok(html.includes('<h2>二级</h2>'));
  assert.ok(html.includes('<p>第一行<br>第二行</p>'));
  assert.ok(html.includes('<p>第三段</p>'));
  assert.equal(renderNoteMarkdown('   \n\n'), '');
});

test('renders unordered, ordered lists and horizontal rules', () => {
  const html = renderNoteMarkdown('- 一\n- 二\n\n1. 甲\n2. 乙\n\n---');
  assert.ok(html.includes('<ul><li>一</li><li>二</li></ul>'));
  assert.ok(html.includes('<ol><li>甲</li><li>乙</li></ol>'));
  assert.ok(html.includes('<hr>'));
  assert.ok(!html.includes('<p>- 一'));
});

test('renders quotes and fenced code blocks without inline formatting', () => {
  const html = renderNoteMarkdown('> 引用 **加粗**\n> 第二行\n\n```js\nconst a = 1 < 2;\n```');
  assert.ok(html.includes('<blockquote><p>引用 <strong>加粗</strong></p><p>第二行</p></blockquote>'));
  assert.ok(html.includes('<pre data-lang="js"><code>const a = 1 &lt; 2;</code></pre>'));
});

test('handles unclosed fences and empty code blocks', () => {
  assert.ok(
    renderNoteMarkdown('```\nline one\nline two').includes('<pre><code>line one\nline two</code></pre>'),
  );
  assert.ok(renderNoteMarkdown('```\n```').includes('<pre><code></code></pre>'));
});

test('inline formatting: bold, italic, strike, code and safe links', () => {
  const html = renderNoteMarkdown(
    '**粗体** 和 *斜体* 和 _斜体_ 和 ~~删除~~ 和 `a < b` 和 [链接](https://example.com/a?b=1&c=2)',
  );
  assert.ok(html.includes('<strong>粗体</strong>'));
  assert.ok(html.includes('<em>斜体</em>'));
  assert.ok(html.includes('<del>删除</del>'));
  assert.ok(html.includes('<code>a &lt; b</code>'));
  assert.ok(
    html.includes(
      '<a href="https://example.com/a?b=1&amp;c=2" target="_blank" rel="noopener noreferrer">链接</a>',
    ),
  );
  assert.equal(html.split('<em>斜体</em>').length - 1, 2);
  assert.ok(!html.includes('_斜体_'));
});

test('drops unsafe links and never renders raw HTML', () => {
  const html = renderNoteMarkdown(
    '[x](javascript:alert(1)) <img src=x onerror=alert(1)> <script>alert(1)</script>',
  );
  assert.ok(!html.includes('<img'));
  assert.ok(!html.includes('<script'));
  assert.ok(!html.includes('href="javascript'));
  assert.ok(html.includes('&lt;img src=x onerror=alert(1)&gt;'));
  assert.ok(html.includes('&lt;script&gt;alert(1)&lt;/script&gt;'));
});

test('code spans keep markdown characters literal and do not break bold', () => {
  const html = renderNoteMarkdown('**a** `*b*` **c**');
  assert.ok(html.includes('<strong>a</strong>'));
  assert.ok(html.includes('<code>*b*</code>'));
  assert.ok(html.includes('<strong>c</strong>'));
  assert.ok(!html.includes('<em>b</em>'));
});
