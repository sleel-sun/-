#!/usr/bin/env node
// 从根目录 icon.svg 生成 macOS 应用图标与菜单栏托盘图标。
// 仅构建期使用（依赖 Playwright Chromium 把 SVG 渲染成 PNG），生成结果已提交在 assets/ 下，
// 日常 `npm run package:*` 不需要重新执行本脚本。
//
// 用法：PLAYWRIGHT_MODULE=/path/to/playwright npm run icons
// 默认依次尝试 /tmp/shiji-test/node_modules/playwright 与当前项目的 playwright。

import { createRequire } from 'node:module';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { existsSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const macDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const rootDir = path.resolve(macDir, '..');
const assetsDir = path.join(macDir, 'assets');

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
  throw new Error('找不到 playwright：请设置 PLAYWRIGHT_MODULE 或先在 /tmp/shiji-test 安装 playwright');
}

function findChromium() {
  // Playwright 所需 Chromium revision 不在缓存时，退回缓存里任意已安装的 Chromium。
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

function iconHtml(svg, size) {
  const inner = Math.round(size * 0.8047); // macOS Big Sur 图标网格：824 / 1024
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    html,body{margin:0;padding:0;background:transparent;width:${size}px;height:${size}px;overflow:hidden}
    body{display:flex;align-items:center;justify-content:center}
    img{display:block;width:${inner}px;height:${inner}px;filter:drop-shadow(0 ${(size * 0.016).toFixed(2)}px ${(size * 0.022).toFixed(2)}px rgba(0,0,0,.30))}
  </style></head><body><img src="data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}" alt=""></body></html>`;
}

function trayTemplateHtml(size) {
  // 与网页 brandMark 同一「时印」几何（几何“时” + 朱砂点），单色模板图由系统着色。
  // 菜单栏用紧视图裁切，16px 下仍保留“日 / 寸 / 点”三处识别特征。
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    html,body{margin:0;padding:0;background:transparent;width:${size}px;height:${size}px;overflow:hidden}
  </style></head><body>
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="64 80 384 352" width="${size}" height="${size}">
      <g fill="none" stroke="#000000" stroke-width="38" stroke-linecap="round" stroke-linejoin="round">
        <rect x="101" y="134" width="126" height="244" rx="33"/>
        <path d="M101 256h126"/>
        <path d="M279 170h112"/>
        <path d="M335 116v254c0 22-16 34-42 30l-24-4"/>
      </g>
      <circle cx="397" cy="320" r="34" fill="#000000"/>
    </svg>
  </body></html>`;
}

function trayColorHtml(svg, size) {
  // 直接使用根目录 icon.svg（与网页 brandMark 同一「时印」几何）。
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    html,body{margin:0;padding:0;background:transparent;width:${size}px;height:${size}px;overflow:hidden}
    img{display:block;width:${size}px;height:${size}px}
  </style></head><body><img src="data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}" alt=""></body></html>`;
}

async function renderPng(browser, html, width, height, deviceScaleFactor) {
  // 本机 Chromium 在视口小于约 50px 时 page.screenshot 会挂起（16/32px 托盘图标曾卡死）。
  // 统一用不小于 128px 的视口渲染，再按目标尺寸 clip 出图。
  const viewport = { width: Math.max(width, 128), height: Math.max(height, 128) };
  const context = await browser.newContext({ viewport, deviceScaleFactor });
  const page = await context.newPage();
  await page.setContent(html, { waitUntil: 'load' });
  const buffer = await page.screenshot({
    omitBackground: true,
    type: 'png',
    clip: { x: 0, y: 0, width, height },
  });
  await context.close();
  return buffer;
}

// ICNS 容器：'icns' + 总长度 + 若干 (4 字节类型 + 4 字节大端长度(含 8 字节头) + PNG 数据)。
function buildIcns(entries) {
  const chunks = entries.map(({ type, data }) => {
    const header = Buffer.alloc(8);
    header.write(type, 0, 4, 'ascii');
    header.writeUInt32BE(data.length + 8, 4);
    return Buffer.concat([header, data]);
  });
  const body = Buffer.concat(chunks);
  const head = Buffer.alloc(8);
  head.write('icns', 0, 4, 'ascii');
  head.writeUInt32BE(body.length + 8, 4);
  return Buffer.concat([head, body]);
}

async function main() {
  const { chromium } = loadPlaywright();
  const svg = await readFile(path.join(rootDir, 'icon.svg'), 'utf8');
  await mkdir(assetsDir, { recursive: true });

  const executablePath = findChromium();
  const browser = await chromium.launch({ args: ['--no-sandbox'], ...(executablePath ? { executablePath } : {}) });
  try {
    const iconPngs = new Map();
    for (const size of [16, 32, 64, 128, 256, 512, 1024]) {
      iconPngs.set(size, await renderPng(browser, iconHtml(svg, size), size, size, 1));
    }

    // 标准 .icns 类型集合（PNG 编码）。
    const icnsEntries = [
      { type: 'icp4', data: iconPngs.get(16) },
      { type: 'icp5', data: iconPngs.get(32) },
      { type: 'icp6', data: iconPngs.get(64) },
      { type: 'ic07', data: iconPngs.get(128) },
      { type: 'ic08', data: iconPngs.get(256) },
      { type: 'ic09', data: iconPngs.get(512) },
      { type: 'ic10', data: iconPngs.get(1024) },
      { type: 'ic11', data: iconPngs.get(32) },
      { type: 'ic12', data: iconPngs.get(64) },
      { type: 'ic13', data: iconPngs.get(256) },
      { type: 'ic14', data: iconPngs.get(512) },
    ];
    const icns = buildIcns(icnsEntries);

    const tray1x = await renderPng(browser, trayTemplateHtml(16), 16, 16, 1);
    const tray2x = await renderPng(browser, trayTemplateHtml(16), 16, 16, 2);
    const trayColor = await renderPng(browser, trayColorHtml(svg, 64), 64, 64, 1);

    await writeFile(path.join(assetsDir, 'icon.icns'), icns);
    await writeFile(path.join(assetsDir, 'icon.png'), iconPngs.get(1024));
    await writeFile(path.join(assetsDir, 'trayTemplate.png'), tray1x);
    await writeFile(path.join(assetsDir, 'trayTemplate@2x.png'), tray2x);
    await writeFile(path.join(assetsDir, 'tray.png'), trayColor);

    console.log(
      `[icons] icon.icns ${(icns.length / 1024).toFixed(1)} KiB（${icnsEntries.length} 个尺寸）; icon.png ${(iconPngs
        .get(1024)
        .length / 1024).toFixed(1)} KiB; trayTemplate ${tray1x.length}/${tray2x.length} B; tray.png ${trayColor.length} B`
    );
  } finally {
    await browser.close();
  }
}

main().catch((err) => {
  console.error('[icons] 失败：', err.message);
  process.exit(1);
});
