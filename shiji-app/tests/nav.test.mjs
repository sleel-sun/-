import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { renderMobileNav } from '../src/nav.js';

test('renders six view tabs plus settings button', () => {
  const html = renderMobileNav('overview');
  const views = ['overview', 'calendar', 'projects', 'ledger', 'knowledge', 'assistant'];
  for (const view of views) {
    assert.ok(html.includes(`href="#${view}"`), `missing tab ${view}`);
  }
  assert.ok(html.includes('data-action="open-settings"'));
  assert.equal((html.match(/class="mobile-link/g) || []).length, 7);
});

test('marks only the active view with active + aria-current', () => {
  const html = renderMobileNav('projects');
  assert.ok(html.includes('class="mobile-link active" href="#projects" aria-current="page"'));
  assert.equal((html.match(/aria-current="page"/g) || []).length, 1);
  assert.ok(!html.includes('class="mobile-link active" href="#overview"'));
});

test('partial short label: assistant tab shows 助手', () => {
  const html = renderMobileNav('assistant');
  assert.ok(/href="#assistant" aria-current="page".*?<span>助手<\/span>/.test(html));
});

test('unknown view leaves no tab active', () => {
  const html = renderMobileNav('nope');
  assert.ok(!html.includes('mobile-link active'));
  assert.ok(!html.includes('aria-current'));
});

// 回归守卫：底栏定位只能声明在文件末尾的组件段里——窄屏 fixed，预览 absolute，
// 且任何地方都不能再出现 .mobile-nav { position: relative }（曾因此让真机底栏随页面滚走）。
test('styles.css keeps bottom nav positioning in the single trailing section', async () => {
  const css = await readFile(new URL('../styles.css', import.meta.url), 'utf8');
  assert.ok(!/\.mobile-nav\s*\{\s*position:\s*relative/.test(css));
  const marker = css.indexOf('Mobile bottom navigation');
  assert.ok(marker > 0, 'bottom nav section marker missing');
  const section = css.slice(marker);
  assert.match(section, /\.mobile-nav\s*\{[^}]*\bdisplay:\s*none/);
  assert.match(section, /@media \(max-width: 960px\)\s*\{\s*\.mobile-nav\s*\{[^}]*\bposition:\s*fixed/);
  assert.match(
    section,
    /@media \(min-width: 700px\)\s*\{\s*html\[data-shell="phone"\] \.mobile-nav\s*\{[^}]*\bposition:\s*absolute/,
  );
  // 唯一的 display:grid 只在两个上下文媒体查询里；文件别处不再重声明 .mobile-nav。
  const before = css.slice(0, marker);
  assert.ok(!/\.mobile-nav\s*\{/.test(before));
});
