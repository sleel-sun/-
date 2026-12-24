import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile, stat } from 'node:fs/promises';

const read = (path) => readFile(new URL(`../${path}`, import.meta.url), 'utf8');
const exists = async (path) => {
  try {
    await stat(new URL(`../${path}`, import.meta.url));
    return true;
  } catch {
    return false;
  }
};

// 品牌几何的单一事实来源是 brand/ 下的母版；根目录图标必须与它们逐字节一致。
test('root app icons are copies of the brand masters', async () => {
  assert.equal(await read('icon.svg'), await read('brand/shiji-mark.svg'));
  assert.equal(await read('icon-maskable.svg'), await read('brand/shiji-mark-maskable.svg'));
  for (const file of [
    'brand/shiji-mark-round.svg',
    'brand/shiji-mark-mono.svg',
    'brand/shiji-glyph.svg',
    'brand/shiji-logo.svg',
    'brand/shiji-logo-dark.svg',
    'brand/shiji-logo-mono.svg',
    'brand/shiji-logo-stacked.svg',
    'brand/shiji-wordmark.svg',
    'brand/shiji-wordmark-dot.svg',
  ]) {
    assert.ok(await exists(file), `missing brand master ${file}`);
  }
});

test('mark geometry, palette and wordmark dot are fixed in the master', async () => {
  const mark = await read('brand/shiji-mark.svg');
  assert.match(mark, /viewBox="0 0 512 512"/);
  assert.match(mark, /<rect width="512" height="512" rx="168" fill="#1D5648"\/>/);
  assert.match(mark, /stroke="#FDFBF7" stroke-width="38"/);
  assert.match(mark, /<rect x="101" y="134" width="126" height="244" rx="33"\/>/);
  assert.match(mark, /<path d="M101 256h126"\/>/);
  assert.match(mark, /<path d="M279 170h112"\/>/);
  assert.match(mark, /<path d="M335 116v254c0 22-16 34-42 30l-24-4"\/>/);
  assert.match(mark, /<circle cx="397" cy="320" r="34" fill="#E26043"\/>/);

  // 安全区：满版图标把字形缩到 0.85，圆形头像缩到 0.92。
  assert.match(await read('brand/shiji-mark-maskable.svg'), /<rect width="512" height="512" fill="#1D5648"\/>/);
  assert.match(await read('brand/shiji-mark-maskable.svg'), /scale\(0\.85\)/);
  assert.match(await read('brand/shiji-mark-round.svg'), /<circle cx="256" cy="256" r="256" fill="#1D5648"\/>/);
  assert.match(await read('brand/shiji-mark-round.svg'), /scale\(0\.92\)/);

  const logo = await read('brand/shiji-logo.svg');
  assert.match(logo, /viewBox="0 0 540 232"/);
  assert.match(logo, /<circle cx="397" cy="320" r="34" fill="#E26043"\/>/);
  assert.match(await read('brand/shiji-logo-stacked.svg'), /viewBox="0 0 400 400"/);
  assert.match(await read('brand/shiji-wordmark-dot.svg'), /#E26043/);
  assert.ok(!(await read('brand/shiji-wordmark.svg')).includes('#E26043'));
});

test('brand card glyph uses the same 512-grid mark and cinnabar dot', async () => {
  const icons = await read('src/icons.js');
  for (const snippet of [
    'viewBox="0 0 512 512"',
    'stroke-width="38"',
    'M101 256h126',
    'M279 170h112',
    'M335 116v254c0 22-16 34-42 30l-24-4',
    'cx="397" cy="320" r="34"',
    '#e26043',
  ]) {
    assert.ok(icons.includes(snippet), `brandMark()/icons.js missing ${snippet}`);
  }
  const app = await read('src/app.js');
  assert.match(app, /brandMark\(36\)/);
  assert.match(app, /brandMark\(32\)/);
});

test('brand tokens, serif face and mark radius live in styles.css', async () => {
  const css = await read('styles.css');
  assert.match(css, /@font-face\s*\{[^}]*font-family:\s*"Shiji Serif"[^}]*url\("\.\/assets\/fonts\/shiji-serif-600\.woff2"\)[^}]*font-weight:\s*600[^}]*unicode-range:\s*U\+65F6,\s*U\+8FF9/);
  for (const token of [
    '--font-brand: "Shiji Serif", "Noto Serif SC", "Songti SC", serif;',
    '--brand-green: #1d5648;',
    '--brand-green-deep: #17453a;',
    '--brand-paper: #fdfbf7;',
    '--brand-red: #e26043;',
  ]) {
    assert.ok(css.includes(token), `styles.css missing ${token}`);
  }
  const baseBlock = css.match(/^\.brand-mark\s*\{([^}]*)\}/m);
  assert.ok(baseBlock, 'base .brand-mark block missing');
  assert.match(baseBlock[1], /border-radius:\s*33%/);
  assert.match(baseBlock[1], /background:\s*var\(--brand-green\)/);
  assert.match(baseBlock[1], /color:\s*var\(--brand-paper\)/);
  const darkBlock = css.match(/:root\[data-theme="dark"\]\s+\.brand-mark\s*\{([^}]*)\}/);
  assert.ok(darkBlock, 'dark .brand-mark block missing');
  assert.match(darkBlock[1], /background:\s*var\(--brand-green\)/);
  assert.match(darkBlock[1], /color:\s*var\(--brand-paper\)/);
  // 回归守卫：别处不能再出现给 .brand-mark 重新声明圆角的选择器（曾让 33% 被 8px 覆盖）。
  for (const match of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
    const selector = match[1];
    if (!selector.includes('.brand-mark')) continue;
    if (selector.trim() === '.brand-mark' || selector.includes('[data-theme="dark"]')) continue;
    assert.ok(!/border-radius/.test(match[2]), `unexpected .brand-mark radius override in ${selector.trim()}`);
  }
});

test('wordmark font is preloaded, subsetted and precached', async () => {
  assert.ok(await exists('assets/fonts/shiji-serif-600.woff2'));
  assert.ok(await exists('assets/fonts/OFL.txt'));
  const font = await readFile(new URL('../assets/fonts/shiji-serif-600.woff2', import.meta.url));
  assert.equal(font.subarray(0, 4).toString('ascii'), 'wOF2');
  assert.ok(font.length > 500 && font.length < 20000, `unexpected subset size ${font.length}`);
  const html = await read('index.html');
  assert.match(html, /rel="preload" href="\.\/assets\/fonts\/shiji-serif-600\.woff2" as="font" type="font\/woff2" crossorigin/);
  assert.match(html, /<span class="splash-word">时迹<\/span>/);
  assert.match(await read('sw.js'), /'\.\/assets\/fonts\/shiji-serif-600\.woff2'/);
});

test('macOS packaging and sync-server static hosting carry the brand font', async () => {
  assert.match(await read('mac/scripts/prepare-renderer.mjs'), /const ENTRIES = \[[^\]]*'assets'/);
  assert.match(await read('mac/scripts/prepare-renderer.mjs'), /'icon-maskable\.svg'/);
  assert.match(await read('mac/scripts/prepare-renderer.mjs'), /'apple-touch-icon\.png'/);
  assert.ok((await read('mac/scripts/verify.mjs')).includes("'assets/fonts/shiji-serif-600.woff2'"));
  const sync = await read('sync-server.mjs');
  assert.ok(sync.includes("'/assets/fonts/shiji-serif-600.woff2'"));
  assert.ok(sync.includes("'.woff2': 'font/woff2'"));
  assert.ok(sync.includes("'/icon-maskable.svg'"));
  assert.ok(sync.includes("'/apple-touch-icon.png'"));
});

test('generated platform assets exist and use the new brand colours', async () => {
  for (const file of [
    'apple-touch-icon.png',
    'mobile/brand/ios/AppIcon.appiconset/AppIcon-512@2x.png',
    'mobile/brand/android/res/mipmap-xxxhdpi/ic_launcher.png',
    'mobile/brand/android/res/mipmap-xxxhdpi/ic_launcher_foreground.png',
    'mobile/brand/android/res/mipmap-xxxhdpi/ic_launcher_round.png',
    'mobile/brand/android/res/values/ic_launcher_background.xml',
    'mac/assets/icon.icns',
    'mac/assets/icon.png',
    'mac/assets/trayTemplate.png',
    'mac/assets/trayTemplate@2x.png',
    'mac/assets/tray.png',
    'docs/brand/brand-board.png',
    'brand/brand-board.html',
  ]) {
    assert.ok(await exists(file), `missing generated brand asset ${file}`);
  }
  assert.match(await read('mobile/brand/android/res/values/ic_launcher_background.xml'), /#1d5648/i);
  assert.match(await read('mobile/ios/Shiji/Assets.xcassets/LaunchBackground.colorset/Contents.json'), /0\.969/);
  assert.match(await read('mobile/android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml'), /<monochrome android:drawable="@mipmap\/ic_launcher_foreground" \/>/);
});

test('brand board and spec are present', async () => {
  const readme = await read('brand/README.md');
  assert.ok(readme.includes('时印'));
  assert.ok(readme.includes('../docs/brand/brand-board.png'));
  const board = await read('brand/brand-board.html');
  assert.match(board, /<title>时迹 · 品牌识别总览<\/title>/);
  assert.ok(!board.includes('__FONT__'), 'board font placeholder was not replaced');
  assert.match(board, /width:\s*1920px/);
  assert.match(board, /height:\s*1500px/);
});
