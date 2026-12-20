#!/usr/bin/env node
// 从根目录 icon.svg 生成 macOS 应用图标与菜单栏托盘图标。
// 仅构建期使用（依赖 Playwright Chromium 把 SVG 渲染成 PNG），生成结果已提交在 assets/ 下，
// 日常 `npm run package:*` 不需要重新执行本脚本。
//
// 用法：PLAYWRIGHT_MODULE=/path/to/playwright npm run icons
// 默认依次尝试 /tmp/shiji-test/node_modules/playwright 与当前项目的 playwright。

import { createRequire } from 'node:module';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const macDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const rootDir = path.resolve(macDir, '..');
const assetsDir = path.join(macDir, 'assets');

function loadPlaywright() {
  const candidates = [process.env.PLAYWRIGHT_MODULE, '/tmp/shiji-test/node_modules/playwright', 'playwright'];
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

function iconHtml(svg, size) {
  const inner = Math.round(size * 0.8047); // macOS Big Sur 图标网格：824 / 1024
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    html,body{margin:0;padding:0;background:transparent;width:${size}px;height:${size}px;overflow:hidden}
    body{display:flex;align-items:center;justify-content:center}
    img{display:block;width:${inner}px;height:${inner}px;filter:drop-shadow(0 ${(size * 0.016).toFixed(2)}px ${(size * 0.022).toFixed(2)}px rgba(0,0,0,.30))}
  </style></head><body><img src="data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}" alt=""></body></html>`;
}

function trayTemplateHtml(size) {
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    html,body{margin:0;padding:0;background:transparent;width:${size}px;height:${size}px;overflow:hidden}
  </style></head><body>
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" width="${size}" height="${size}">
      <g fill="none" stroke="#000000" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round">
        <circle cx="8" cy="8" r="5.9"/>
        <path d="M8 4.7v3.5l2.3 1.45"/>
      </g>
    </svg>
  </body></html>`;
}

function trayColorHtml(size) {
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    html,body{margin:0;padding:0;background:transparent;width:${size}px;height:${size}px;overflow:hidden}
    svg{display:block}
  </style></head><body>
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="${size}" height="${size}">
      <rect width="512" height="512" rx="118" fill="#146356"/>
      <circle cx="256" cy="256" r="138" fill="none" stroke="#F7F3E8" stroke-width="30"/>
      <path d="M256 164v92l56 36" fill="none" stroke="#F7F3E8" stroke-width="30" stroke-linecap="round" stroke-linejoin="round"/>
    </svg>
  </body></html>`;
}

async function renderPng(browser, html, width, height, deviceScaleFactor) {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor });
  const page = await context.newPage();
  await page.setContent(html, { waitUntil: 'load' });
  const buffer = await page.screenshot({ omitBackground: true, type: 'png' });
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

  const browser = await chromium.launch({ args: ['--no-sandbox'] });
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
    const trayColor = await renderPng(browser, trayColorHtml(64), 64, 64, 1);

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
