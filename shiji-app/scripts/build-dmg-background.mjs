#!/usr/bin/env node
// 生成 macOS DMG 安装器窗口背景（660×420 版式，输出 1x 与 2x PNG）。
// 版式源文件是 mac/dmg/background.html；字体取自 brand/brand-board.html 内嵌的完整 Noto Serif SC 字体，
// 字标与「时」字水印取自 brand/shiji-logo.svg、brand/shiji-glyph.svg —— 三处都是「时印」母版，不另画一套。
//
// 用法：PLAYWRIGHT_MODULE=/path/to/playwright node scripts/build-dmg-background.mjs
// 生成结果（mac/dmg/background.png、background@2x.png）已提交，日常构建不需要重新执行。

import { createRequire } from 'node:module';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { existsSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const rootDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const outDir = path.join(rootDir, 'mac', 'dmg');

const WIDTH = 660;
const HEIGHT = 420;

function loadPlaywright() {
  const candidates = [
    process.env.PLAYWRIGHT_MODULE,
    '/tmp/shiji-test/node_modules/playwright',
    '/vol1/@appshare/fn-deepseek-harness/项目管理/app/node_modules/playwright',
    'playwright',
  ];
  for (const candidate of candidates) {
    if (!candidate) continue;
    try {
      return require(candidate);
    } catch {
      // try next
    }
  }
  throw new Error('未找到 playwright：请设置 PLAYWRIGHT_MODULE 指向已安装 playwright 的目录');
}

function findChromium() {
  const roots = [];
  if (process.env.PLAYWRIGHT_BROWSERS_PATH) roots.push(process.env.PLAYWRIGHT_BROWSERS_PATH);
  roots.push(path.join(process.env.HOME || '', '.cache', 'ms-playwright'));
  const extra = [
    '/vol1/@appshare/fn-deepseek-harness/.cache/ms-playwright',
    '/root/.cache/ms-playwright',
  ];
  for (const dir of extra) if (existsSync(dir)) roots.push(dir);
  for (const root of roots) {
    if (!root || !existsSync(root)) continue;
    const dirs = readdirSync(root).sort((a, b) => b.localeCompare(a, undefined, { numeric: true }));
    for (const entry of dirs) {
      const rels = entry.startsWith('chromium_headless_shell-')
        ? ['chrome-headless-shell-linux64/chrome-headless-shell']
        : entry.startsWith('chromium-')
          ? ['chrome-linux64/chrome', 'chrome-linux/chrome', 'chrome-mac/Chromium.app/Contents/MacOS/Chromium']
          : [];
      for (const rel of rels) {
        const candidate = path.join(root, entry, rel);
        if (existsSync(candidate)) return candidate;
      }
    }
  }
  return undefined;
}

async function renderPng(browser, html, { width, height, dsf }) {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: dsf });
  const page = await context.newPage();
  await page.setContent(html, { waitUntil: 'load' });
  await page.evaluate(() => document.fonts.ready);
  const buffer = await page.screenshot({ type: 'png' });
  await context.close();
  return buffer;
}

function fontFromBoard(boardHtml) {
  const match = /data:font\/woff2;base64,([A-Za-z0-9+/=]+)/.exec(boardHtml);
  if (!match) throw new Error('brand/brand-board.html 里没有内嵌字体（data:font/woff2;base64）');
  return match[1];
}

const dataUri = (svg) => `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`;

async function main() {
  const template = await readFile(path.join(outDir, 'background.html'), 'utf8');
  const board = await readFile(path.join(rootDir, 'brand', 'brand-board.html'), 'utf8');
  const logo = await readFile(path.join(rootDir, 'brand', 'shiji-logo.svg'), 'utf8');
  const glyph = await readFile(path.join(rootDir, 'brand', 'shiji-glyph.svg'), 'utf8');

  const html = template
    .replace('{{FONT}}', fontFromBoard(board))
    .replace('{{LOGO}}', dataUri(logo))
    .replace('{{GLYPH}}', dataUri(glyph));

  const { chromium } = loadPlaywright();
  const executablePath = findChromium();
  const browser = await chromium.launch({ args: ['--no-sandbox'], ...(executablePath ? { executablePath } : {}) });
  try {
    await mkdir(outDir, { recursive: true });
    await writeFile(path.join(outDir, 'background.png'), await renderPng(browser, html, { width: WIDTH, height: HEIGHT, dsf: 1 }));
    await writeFile(path.join(outDir, 'background@2x.png'), await renderPng(browser, html, { width: WIDTH, height: HEIGHT, dsf: 2 }));
  } finally {
    await browser.close();
  }
  console.log(`[dmg] background.png ${WIDTH}×${HEIGHT}、background@2x.png ${WIDTH * 2}×${HEIGHT * 2} 已生成（时印：松墨绿方印 + 时字 + 朱砂落点）`);
}

main().catch((err) => {
  console.error('[dmg] 失败：', err && err.stack ? err.stack : err);
  process.exit(1);
});
