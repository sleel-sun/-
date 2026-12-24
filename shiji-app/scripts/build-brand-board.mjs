#!/usr/bin/env node
// 把品牌总览板（brand/brand-board.html，1920×1500）渲染成 docs/brand/brand-board.png。
// 总览板字体已内嵌，SVG 以相对路径引用同目录的 brand/shiji-*.svg；只需 Playwright 与 Chromium。
//
// 用法：PLAYWRIGHT_MODULE=/path/to/playwright node scripts/build-brand-board.mjs

import { createRequire } from 'node:module';
import { mkdir } from 'node:fs/promises';
import { existsSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const require = createRequire(import.meta.url);
const rootDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const boardHtml = path.join(rootDir, 'brand', 'brand-board.html');
const outFile = path.join(rootDir, 'docs', 'brand', 'brand-board.png');
const WIDTH = 1920;
const HEIGHT = 1500;

function loadPlaywright() {
  const candidates = [
    process.env.PLAYWRIGHT_MODULE,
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
  throw new Error('找不到 playwright：请设置 PLAYWRIGHT_MODULE');
}

function findChromium() {
  // 与 build-brand-assets.mjs 一致：Playwright revision 对不上时退回缓存里任意已安装的 Chromium。
  const home = process.env.HOME || '';
  if (process.env.CHROME_PATH && existsSync(process.env.CHROME_PATH)) return process.env.CHROME_PATH;
  const roots = [process.env.PLAYWRIGHT_BROWSERS_PATH, path.join(home, '.cache/ms-playwright')].filter(Boolean);
  for (const root of roots) {
    if (!existsSync(root)) continue;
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

if (!existsSync(boardHtml)) throw new Error(`找不到品牌总览板：${boardHtml}`);
const { chromium } = loadPlaywright();
const browser = await chromium.launch({ executablePath: findChromium() });
try {
  const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT }, deviceScaleFactor: 1 });
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  page.on('requestfailed', (request) => errors.push(`失败资源 ${request.url()}`));
  await page.goto(pathToFileURL(boardHtml).href, { waitUntil: 'networkidle' });
  await page.evaluate(() => document.fonts.ready);
  const broken = await page.evaluate(() => [...document.images].filter((img) => !img.complete || !img.naturalWidth).map((img) => img.src));
  if (errors.length || broken.length) {
    throw new Error(`品牌总览板资源加载失败：${[...errors, ...broken].join('；')}`);
  }
  await mkdir(path.dirname(outFile), { recursive: true });
  await page.screenshot({ path: outFile, clip: { x: 0, y: 0, width: WIDTH, height: HEIGHT } });
  console.log(`已生成 ${path.relative(rootDir, outFile)}（${WIDTH}×${HEIGHT}）`);
} finally {
  await browser.close();
}
