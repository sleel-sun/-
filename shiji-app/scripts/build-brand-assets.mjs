#!/usr/bin/env node
// 统一品牌资产：按「时印」标识（松墨绿方印 + 几何“时” + 朱砂落点）生成各平台图标与开屏图。
// - Web/PWA：apple-touch-icon.png（icon-maskable.svg 已随仓库提交，manifest 引用）
// - iOS：mobile/brand/ios 下 AppIcon-512@2x.png（1024 满版，系统自己切圆角）、Splash.imageset 三张 2732²
// - Android：mobile/brand/android/res 下 legacy ic_launcher / ic_launcher_round、adaptive 前景 ic_launcher_foreground
// - macOS：见 mac/scripts/build-icons.mjs（读取根目录 icon.svg）
//
// 用法：PLAYWRIGHT_MODULE=/path/to/playwright node scripts/build-brand-assets.mjs
// 生成结果已提交，日常构建不需要重新执行。

import { createRequire } from 'node:module';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { existsSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const rootDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
// 品牌资产输出到受跟踪的 mobile/brand/；原生工程里的 ios/ 与 android/ 由 `npx cap add` 生成，
// 重新生成原生工程后需要把 mobile/brand/ 下的图标资源重新拷入对应原生目录。
const iosAssets = path.join(rootDir, 'mobile/brand/ios');
const androidRes = path.join(rootDir, 'mobile/brand/android/res');

const BRAND = {
  green: '#1d5648',
  greenLift: '#236454',
  greenDeep: '#17453a',
  paper: '#fdfbf7',
  red: '#e26043',
};

// 512 网格上的「时」字形 + 朱砂点；与 icon.svg、index.html 开屏、src/icons.js 同几何。
function brandGlyph(stroke = BRAND.paper) {
  return `<g fill="none" stroke="${stroke}" stroke-width="38" stroke-linecap="round" stroke-linejoin="round"><rect x="101" y="134" width="126" height="244" rx="33"/><path d="M101 256h126"/><path d="M279 170h112"/><path d="M335 116v254c0 22-16 34-42 30l-24-4"/></g><circle cx="397" cy="320" r="34" fill="${BRAND.red}"/>`;
}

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
  throw new Error('找不到 playwright：请设置 PLAYWRIGHT_MODULE');
}

function findChromium() {
  // Playwright 版本与本地缓存 revision 对不上时，退回到缓存里任意已安装的 Chromium。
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

function pageHtml(cssSize, body, extraCss = '') {
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    html,body{margin:0;padding:0;width:${cssSize.w}px;height:${cssSize.h}px;overflow:hidden;background:transparent}
    ${extraCss}
  </style></head><body>${body}</body></html>`;
}

async function renderPng(browser, html, { width, height, dsf = 1 }) {
  const context = await browser.newContext({
    viewport: { width, height },
    deviceScaleFactor: dsf,
  });
  const page = await context.newPage();
  await page.setContent(html, { waitUntil: 'load' });
  await page.evaluate(() => document.fonts.ready);
  const buffer = await page.screenshot({ omitBackground: true, type: 'png' });
  await context.close();
  return buffer;
}

const svgUri = (svg) => `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`;

function fullBleedHtml(svg, size) {
  return pageHtml(
    { w: size, h: size },
    `<img src="${svgUri(svg)}" alt="" style="display:block;width:${size}px;height:${size}px">`,
  );
}

// iOS 开屏是 2732² 方图、全屏 aspectFill：可见区是居中的 393×852 手机画面（占方图 46% 宽）。
// 环境光直接画在整张方图上，光斑位置/半径按「方图内的手机条带」换算，避免拼贴接缝。
// 亮/暗两套与网页 #boot-critical 的 :root / :root[data-theme="dark"] 数值一致。
const SPLASH_THEMES = {
  light: {
    word: '#1f1b16',
    bg: `
        radial-gradient(26.8% 62% at 33.3% 16%, rgba(232,176,122,.32) 0%, transparent 62%),
        radial-gradient(24.9% 58% at 66.6% 18%, rgba(127,174,154,.28) 0%, transparent 62%),
        radial-gradient(27.7% 62% at 50% 92%, rgba(143,177,201,.26) 0%, transparent 64%),
        radial-gradient(20.3% 50% at 68.4% 80%, rgba(180,155,189,.16) 0%, transparent 58%),
        linear-gradient(180deg,#f5efe3,#f1eadc)`,
  },
  dark: {
    word: '#efe9de',
    bg: `
        radial-gradient(25.8% 62% at 34.3% 18%, rgba(111,179,160,.16) 0%, transparent 64%),
        radial-gradient(24.0% 58% at 65.6% 20%, rgba(224,104,79,.12) 0%, transparent 62%),
        radial-gradient(26.8% 60% at 50% 90%, rgba(143,177,201,.12) 0%, transparent 64%),
        linear-gradient(180deg,#161513,#161513)`,
  },
};

function iosSplashHtml(theme, fontData) {
  const t = SPLASH_THEMES[theme];
  return pageHtml(
    { w: 852, h: 852 },
    `<div class="inner">
      <div class="tile">
        <svg viewBox="0 0 512 512" width="86" height="86">${brandGlyph()}</svg>
      </div>
      <span class="word">时迹</span>
    </div>`,
    `
    @font-face{
      font-family:"Shiji Serif";
      src:url(data:font/woff2;base64,${fontData}) format("woff2");
      font-weight:600;font-style:normal;
    }
    body{
      display:flex;align-items:center;justify-content:center;
      background:${t.bg};
    }
    .inner{display:flex;flex-direction:column;align-items:center;gap:18px;transform:translateY(-6px)}
    .tile{
      position:relative;display:grid;place-items:center;width:86px;height:86px;border-radius:28px;overflow:hidden;
      border:1px solid rgba(255,255,255,.16);
      background:linear-gradient(154deg, ${BRAND.greenLift} 0%, ${BRAND.green} 55%, ${BRAND.greenDeep} 100%);
      box-shadow:
        inset 0 1.5px 0 rgba(255,255,255,.22),
        0 20px 40px -20px rgba(23,69,58,.58),
        0 6px 14px -10px rgba(31,27,22,.35);
    }
    .tile::after{
      content:"";position:absolute;inset:0;border-radius:inherit;
      background:radial-gradient(120% 85% at 16% 0%, rgba(255,255,255,.2), transparent 56%);
    }
    .tile svg{position:relative;z-index:2;display:block}
    .word{color:${t.word};font-size:18px;font-weight:600;line-height:1.2;letter-spacing:.14em;padding-left:.14em;font-family:"Shiji Serif","Noto Serif SC","Songti SC",serif}
    `,
  );
}

function roundIconSvg() {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"><circle cx="256" cy="256" r="256" fill="${BRAND.green}"/><g transform="translate(256 256) scale(0.92) translate(-256 -256)">${brandGlyph()}</g></svg>`;
}

// Android adaptive 前景（108dp 画布）：只画字形 + 朱砂点，落在自适应图标的安全圆内。
function adaptiveForegroundSvg() {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108"><g transform="translate(54 54) scale(0.145) translate(-256 -256)">${brandGlyph()}</g></svg>`;
}

async function main() {
  const { chromium } = loadPlaywright();
  const iconRounded = await readFile(path.join(rootDir, 'icon.svg'), 'utf8');
  const iconSquare = await readFile(path.join(rootDir, 'icon-maskable.svg'), 'utf8');
  const brandFont = (await readFile(path.join(rootDir, 'assets/fonts/shiji-serif-600.woff2'))).toString('base64');

  const executablePath = findChromium();
  const browser = await chromium.launch({ args: ['--no-sandbox'], ...(executablePath ? { executablePath } : {}) });
  try {
    // Web：Apple touch icon（iOS 自行加圆角遮罩，这里用满版方图）。
    await writeFile(
      path.join(rootDir, 'apple-touch-icon.png'),
      await renderPng(browser, fullBleedHtml(iconSquare, 180), { width: 180, height: 180 }),
    );

    // iOS：AppIcon 1024 满版；Splash 2732²，三份文件名共用同一内容（1x/2x/3x）。
    const appIcon = await renderPng(browser, fullBleedHtml(iconSquare, 1024), { width: 1024, height: 1024 });
    await mkdir(path.join(iosAssets, 'AppIcon.appiconset'), { recursive: true });
    await writeFile(path.join(iosAssets, 'AppIcon.appiconset', 'AppIcon-512@2x.png'), appIcon);

    const splashDir = path.join(iosAssets, 'Splash.imageset');
    await mkdir(splashDir, { recursive: true });
    const splashNames = {
      light: ['splash-2732x2732.png', 'splash-2732x2732-1.png', 'splash-2732x2732-2.png'],
      dark: ['splash-2732x2732-dark.png', 'splash-2732x2732-1-dark.png', 'splash-2732x2732-2-dark.png'],
    };
    for (const theme of ['light', 'dark']) {
      const png = await renderPng(browser, iosSplashHtml(theme, brandFont), { width: 852, height: 852, dsf: 2732 / 852 });
      for (const name of splashNames[theme]) {
        await writeFile(path.join(splashDir, name), png);
      }
    }
    // 暗色外观：在 Contents.json 中为每个 scale 增加 dark appearance 条目。
    await writeFile(
      path.join(splashDir, 'Contents.json'),
      `${JSON.stringify(
        {
          images: [
            { idiom: 'universal', filename: 'splash-2732x2732-2.png', scale: '1x' },
            { idiom: 'universal', filename: 'splash-2732x2732-1.png', scale: '2x' },
            { idiom: 'universal', filename: 'splash-2732x2732.png', scale: '3x' },
            {
              appearances: [{ appearance: 'luminosity', value: 'dark' }],
              idiom: 'universal',
              filename: 'splash-2732x2732-2-dark.png',
              scale: '1x',
            },
            {
              appearances: [{ appearance: 'luminosity', value: 'dark' }],
              idiom: 'universal',
              filename: 'splash-2732x2732-1-dark.png',
              scale: '2x',
            },
            {
              appearances: [{ appearance: 'luminosity', value: 'dark' }],
              idiom: 'universal',
              filename: 'splash-2732x2732-dark.png',
              scale: '3x',
            },
          ],
          info: { version: 1, author: 'xcode' },
        },
        null,
        2,
      )}\n`,
    );

    // Android：adaptive 前景 + legacy 方/圆图标。
    const mipmaps = [
      ['mdpi', 48, 108],
      ['hdpi', 72, 162],
      ['xhdpi', 96, 216],
      ['xxhdpi', 144, 324],
      ['xxxhdpi', 192, 432],
    ];
    for (const [density, iconSize, fgSize] of mipmaps) {
      const dir = path.join(androidRes, `mipmap-${density}`);
      await mkdir(dir, { recursive: true });
      await writeFile(
        path.join(dir, 'ic_launcher.png'),
        await renderPng(browser, fullBleedHtml(iconRounded, iconSize), { width: iconSize, height: iconSize }),
      );
      await writeFile(
        path.join(dir, 'ic_launcher_round.png'),
        await renderPng(browser, fullBleedHtml(roundIconSvg(), iconSize), { width: iconSize, height: iconSize }),
      );
      await writeFile(
        path.join(dir, 'ic_launcher_foreground.png'),
        await renderPng(browser, fullBleedHtml(adaptiveForegroundSvg(), fgSize), { width: fgSize, height: fgSize }),
      );
    }

    // Android 资源覆盖文件：启动底色（亮/暗）与 adaptive 图标背景色。
    await mkdir(path.join(androidRes, 'values'), { recursive: true });
    await mkdir(path.join(androidRes, 'values-night'), { recursive: true });
    await writeFile(
      path.join(androidRes, 'values', 'ic_launcher_background.xml'),
      `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">${BRAND.green}</color>\n</resources>\n`,
    );
    await writeFile(
      path.join(androidRes, 'values', 'colors.xml'),
      `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <!-- 与网页背景色 / 主色对齐 -->\n    <color name="splash_background">#f7f4ee</color>\n</resources>\n`,
    );
    await writeFile(
      path.join(androidRes, 'values-night', 'colors.xml'),
      `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="splash_background">#161513</color>\n</resources>\n`,
    );

    console.log(
      `[brand] apple-touch-icon 180; iOS AppIcon 1024 + Splash 2732×3（亮/暗）; Android ${mipmaps.length} 组 mipmap 已更新（${BRAND.green} / ${BRAND.paper} / ${BRAND.red}）`,
    );
  } finally {
    await browser.close();
  }
}

main().catch((err) => {
  console.error('[brand] 失败：', err.message);
  process.exit(1);
});
