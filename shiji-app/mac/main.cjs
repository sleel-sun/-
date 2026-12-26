'use strict';

// 时迹 macOS 桌面端主进程。
// 渲染层通过自定义协议 app://shiji/ 从随包携带的 renderer/ 目录离线提供。
// 选自定义协议而不是临时端口 HTTP：origin 固定，localStorage 数据不会因端口变化而丢失。

const {
  app,
  BrowserWindow,
  Tray,
  Menu,
  nativeImage,
  protocol,
  ipcMain,
  screen,
  shell,
  dialog,
} = require('electron');
const path = require('node:path');
const fs = require('node:fs');
const fsp = require('node:fs/promises');

const APP_NAME = '时迹';
const APP_SCHEME = 'app';
const APP_HOST = 'shiji';
const APP_ORIGIN = `${APP_SCHEME}://${APP_HOST}`;

const RENDERER_DIR = path.join(__dirname, 'renderer');
const ASSETS_DIR = path.join(__dirname, 'assets');

const DESKTOP_SIZE = { width: 1280, height: 860 };
const MIN_SIZE = { width: 960, height: 680 };
const PHONE_SIZE = { width: 393, height: 852 };
const MAX_SENTINEL = 16384;

const SMOKE = process.env.SHIJI_SMOKE === '1';
const IS_MAC = process.platform === 'darwin';

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.txt': 'text/plain; charset=utf-8',
};

app.setName(APP_NAME);

// 天气栏「自动定位」走 macOS 的 CoreLocation（系统定位），不依赖国内连不上的 Google 网络定位。
// 系统弹窗所需的用途说明见 package.mjs 写入的 Info.plist（NSLocationUsageDescription 等）。
app.commandLine.appendSwitch('enable-features', 'MacCoreLocationBackend');

// 自定义协议必须在 ready 之前声明权限：standard + secure 才能启用 localStorage / ES module。
protocol.registerSchemesAsPrivileged([
  {
    scheme: APP_SCHEME,
    privileges: {
      standard: true,
      secure: true,
      supportFetchAPI: true,
      corsEnabled: true,
      stream: true,
      codeCache: true,
    },
  },
]);

// 冒烟测试使用隔离的 userData，避免污染真实数据。
if (SMOKE) {
  app.setPath('userData', path.join(require('node:os').tmpdir(), `shiji-smoke-${process.pid}`));
}

/** @type {BrowserWindow | null} */
let mainWindow = null;
/** @type {Tray | null} */
let tray = null;
/** @type {'desktop' | 'phone'} */
let shellMode = 'desktop';
let desktopBounds = { ...DESKTOP_SIZE };
let stateFile = '';
let isQuitting = false;
let pageLoaded = false;
let pendingCommands = [];
let smokeStarted = false;
let saveTimer = null;

// ---------------------------------------------------------------- 状态持久化

function loadState() {
  try {
    const raw = fs.readFileSync(stateFile, 'utf8');
    const state = JSON.parse(raw);
    if (state && state.desktop) {
      const b = state.desktop;
      if (
        Number.isFinite(b.width) &&
        Number.isFinite(b.height) &&
        Number.isFinite(b.x) &&
        Number.isFinite(b.y)
      ) {
        desktopBounds = sanitizeBounds(b) || { ...DESKTOP_SIZE };
      }
    }
  } catch {
    // 首次启动或状态文件损坏：使用默认尺寸。
  }
}

function sanitizeBounds(b) {
  if (!b) return null;
  const width = Math.max(MIN_SIZE.width, Math.round(b.width));
  const height = Math.max(MIN_SIZE.height, Math.round(b.height));
  const displays = screen.getAllDisplays();
  const visible = displays.some((d) => {
    const wa = d.workArea;
    return (
      b.x < wa.x + wa.width - 80 &&
      b.x + width > wa.x + 80 &&
      b.y < wa.y + wa.height - 60 &&
      b.y + height > wa.y + 40
    );
  });
  if (!visible) return null;
  return { x: Math.round(b.x), y: Math.round(b.y), width, height };
}

function saveState() {
  try {
    if (!stateFile) return;
    fs.mkdirSync(path.dirname(stateFile), { recursive: true });
    fs.writeFileSync(stateFile, JSON.stringify({ desktop: desktopBounds, shell: shellMode }, null, 2));
  } catch {
    // 持久化失败不影响窗口使用。
  }
}

function captureDesktopBounds() {
  if (!mainWindow || shellMode !== 'desktop' || mainWindow.isDestroyed()) return;
  const b = mainWindow.getBounds();
  if (b.width >= MIN_SIZE.width && b.height >= MIN_SIZE.height) {
    desktopBounds = { x: b.x, y: b.y, width: b.width, height: b.height };
  }
}

function scheduleSave() {
  if (saveTimer) clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    saveTimer = null;
    captureDesktopBounds();
    saveState();
  }, 300);
}

// ---------------------------------------------------------------- 自定义协议

function registerAppProtocol() {
  protocol.handle(APP_SCHEME, async (request) => {
    try {
      const url = new URL(request.url);
      if (url.host !== APP_HOST) {
        return new Response('Not Found', { status: 404, headers: { 'content-type': 'text/plain; charset=utf-8' } });
      }
      if (request.method !== 'GET' && request.method !== 'HEAD') {
        return new Response('Method Not Allowed', { status: 405 });
      }
      let relative = decodeURIComponent(url.pathname);
      if (relative === '' || relative === '/') relative = '/index.html';
      const target = path.resolve(path.join(RENDERER_DIR, relative));
      if (target !== RENDERER_DIR && !target.startsWith(RENDERER_DIR + path.sep)) {
        return new Response('Forbidden', { status: 403, headers: { 'content-type': 'text/plain; charset=utf-8' } });
      }
      let info;
      try {
        info = await fsp.stat(target);
      } catch {
        return new Response('Not Found', { status: 404, headers: { 'content-type': 'text/plain; charset=utf-8' } });
      }
      const filePath = info.isDirectory() ? path.join(target, 'index.html') : target;
      const data = await fsp.readFile(filePath);
      const type = MIME_TYPES[path.extname(filePath).toLowerCase()] || 'application/octet-stream';
      return new Response(request.method === 'HEAD' ? null : new Uint8Array(data), {
        status: 200,
        headers: {
          'content-type': type,
          'cache-control': 'no-store',
          'x-content-type-options': 'nosniff',
        },
      });
    } catch (err) {
      console.error('[shiji] 协议请求失败：', err);
      return new Response('Internal Error', { status: 500, headers: { 'content-type': 'text/plain; charset=utf-8' } });
    }
  });
}

function rendererAvailable() {
  return fs.existsSync(path.join(RENDERER_DIR, 'index.html'));
}

// ---------------------------------------------------------------- 窗口

function buildAppUrl(command) {
  const params = new URLSearchParams({ shell: shellMode });
  if (command) params.set('command', command);
  return `${APP_ORIGIN}/index.html?${params.toString()}`;
}

function navigate() {
  if (!mainWindow) return;
  pageLoaded = false;
  // 查询参数回落：导航时把最早的一条待处理命令带进 URL，其余在 did-finish-load 后走 IPC。
  const queryCommand = pendingCommands.length ? pendingCommands.shift() : undefined;
  mainWindow.loadURL(buildAppUrl(queryCommand));
}

function createWindow() {
  const startSize = shellMode === 'phone' ? PHONE_SIZE : desktopBounds;
  const windowOptions = {
    width: startSize.width,
    height: startSize.height,
    minWidth: shellMode === 'phone' ? PHONE_SIZE.width : MIN_SIZE.width,
    minHeight: shellMode === 'phone' ? PHONE_SIZE.height : MIN_SIZE.height,
    maxWidth: shellMode === 'phone' ? PHONE_SIZE.width : undefined,
    maxHeight: shellMode === 'phone' ? PHONE_SIZE.height : undefined,
    resizable: shellMode !== 'phone',
    show: false,
    title: APP_NAME,
    backgroundColor: IS_MAC ? '#00000000' : '#f4f1ea',
    titleBarStyle: IS_MAC ? 'hiddenInset' : 'default',
    trafficLightPosition: IS_MAC ? { x: 18, y: 20 } : undefined,
    vibrancy: IS_MAC ? 'under-window' : undefined,
    visualEffectState: IS_MAC ? 'active' : undefined,
    webPreferences: {
      preload: path.join(__dirname, 'preload.cjs'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      spellcheck: false,
      // 提醒依赖渲染层计时器；隐藏到菜单栏或窗口失焦时不能被节流。
      backgroundThrottling: false,
      devTools: !app.isPackaged || process.env.SHIJI_DEVTOOLS === '1',
    },
  };
  if (shellMode === 'desktop' && desktopBounds.x !== undefined && desktopBounds.y !== undefined) {
    windowOptions.x = desktopBounds.x;
    windowOptions.y = desktopBounds.y;
  }

  mainWindow = new BrowserWindow(windowOptions);

  mainWindow.once('ready-to-show', () => {
    if (!mainWindow) return;
    if (shellMode === 'desktop') mainWindow.center();
    mainWindow.show();
    mainWindow.focus();
    refreshTrayMenu();
  });

  // 关闭按钮不退出：隐藏到菜单栏（macOS 同时隐藏 Dock 图标，保持纯菜单栏形态）。
  mainWindow.on('close', (event) => {
    if (isQuitting) return;
    event.preventDefault();
    hideWindow();
  });

  mainWindow.on('show', refreshTrayMenu);
  mainWindow.on('hide', refreshTrayMenu);
  mainWindow.on('minimize', refreshTrayMenu);
  mainWindow.on('restore', refreshTrayMenu);
  mainWindow.on('moved', scheduleSave);
  mainWindow.on('resized', scheduleSave);
  mainWindow.on('closed', () => {
    mainWindow = null;
  });

  const wc = mainWindow.webContents;
  wc.on('did-start-loading', () => {
    pageLoaded = false;
  });
  wc.on('did-finish-load', () => {
    pageLoaded = true;
    flushPendingCommands();
    if (SMOKE && !smokeStarted) {
      smokeStarted = true;
      runSmoke();
    }
  });
  wc.on('did-fail-load', (_event, code, description, validatedURL) => {
    console.error(`[shiji] 页面加载失败 ${code} ${description} ${validatedURL}`);
    if (SMOKE && !smokeStarted) {
      smokeStarted = true;
      console.error('[shiji-smoke] ERROR did-fail-load ' + code + ' ' + description);
      isQuitting = true;
      app.exit(1);
    }
  });
  wc.on('render-process-gone', (_event, details) => {
    console.error('[shiji] 渲染进程退出：', details.reason);
  });
  wc.setWindowOpenHandler(({ url }) => {
    if (/^https?:\/\//i.test(url)) shell.openExternal(url).catch(() => {});
    return { action: 'deny' };
  });
  wc.on('will-navigate', (event, url) => {
    if (!url.startsWith(`${APP_ORIGIN}/`)) event.preventDefault();
  });

  // 天气栏「我的位置」需要定位权限：只放行本应用的 geolocation，其余权限保持默认拒绝。
  wc.session.setPermissionCheckHandler((_webContents, permission, requestingOrigin, details) => {
    if (permission !== 'geolocation') return false;
    const origin = details?.securityOrigin || requestingOrigin || '';
    return !origin || origin === APP_ORIGIN || origin.startsWith(`${APP_ORIGIN}/`);
  });
  wc.session.setPermissionRequestHandler((_webContents, permission, callback, details) => {
    if (permission !== 'geolocation') {
      callback(false);
      return;
    }
    const origin = String(details?.requestingUrl || '');
    callback(!origin || origin === APP_ORIGIN || origin.startsWith(`${APP_ORIGIN}/`));
  });

  navigate();
}

function applyShellChrome() {
  if (!mainWindow || mainWindow.isDestroyed()) return;
  if (shellMode === 'phone') {
    if (mainWindow.isVisible()) captureDesktopBounds();
    mainWindow.setResizable(false);
    mainWindow.setMinimumSize(PHONE_SIZE.width, PHONE_SIZE.height);
    mainWindow.setMaximumSize(PHONE_SIZE.width, PHONE_SIZE.height);
    mainWindow.setSize(PHONE_SIZE.width, PHONE_SIZE.height, true);
    mainWindow.center();
  } else {
    mainWindow.setResizable(true);
    mainWindow.setMinimumSize(MIN_SIZE.width, MIN_SIZE.height);
    mainWindow.setMaximumSize(MAX_SENTINEL, MAX_SENTINEL);
    mainWindow.setSize(desktopBounds.width, desktopBounds.height, true);
    if (desktopBounds.x !== undefined && desktopBounds.y !== undefined) {
      mainWindow.setPosition(desktopBounds.x, desktopBounds.y, true);
    } else {
      mainWindow.center();
    }
  }
}

function isWindowVisible() {
  return !!mainWindow && !mainWindow.isDestroyed() && mainWindow.isVisible() && !mainWindow.isMinimized();
}

function showWindowToFront() {
  if (!mainWindow || mainWindow.isDestroyed()) {
    createWindow();
    return;
  }
  if (mainWindow.isMinimized()) mainWindow.restore();
  mainWindow.show();
  mainWindow.focus();
  if (IS_MAC && app.dock) {
    try {
      Promise.resolve(app.dock.show()).catch(() => {});
    } catch {
      // ignore
    }
  }
  refreshTrayMenu();
}

function hideWindow() {
  if (!mainWindow || mainWindow.isDestroyed()) return;
  captureDesktopBounds();
  saveState();
  mainWindow.hide();
  if (IS_MAC && app.dock) {
    try {
      app.dock.hide();
    } catch {
      // ignore
    }
  }
  refreshTrayMenu();
}

function toggleWindow() {
  if (isWindowVisible()) hideWindow();
  else showWindowToFront();
}

/**
 * 切换桌面工作台 / 手机预览。渲染层通过查询参数 shell=phone|desktop 获知形态。
 * @param {'desktop' | 'phone'} mode
 */
function setShell(mode, options = {}) {
  const next = mode === 'phone' ? 'phone' : 'desktop';
  const changed = next !== shellMode;
  shellMode = next;
  if (!mainWindow || mainWindow.isDestroyed()) {
    createWindow();
    refreshTrayMenu();
    return;
  }
  if (options.show !== false) showWindowToFront();
  applyShellChrome();
  if (changed || options.reload) navigate();
  refreshTrayMenu();
}

function flushPendingCommands() {
  if (!mainWindow || mainWindow.isDestroyed()) return;
  if (!pendingCommands.length) return;
  const queued = pendingCommands.splice(0);
  for (const command of queued) {
    mainWindow.webContents.send('shiji:command', command);
  }
}

/**
 * 向渲染层发送命令：new-event / new-transaction。
 * 页面未加载完成时先入队；导航时首条命令走 ?command= 查询参数，其余在加载完成后走 IPC。
 * @param {'new-event' | 'new-transaction'} command
 */
function sendCommand(command) {
  if (!mainWindow || mainWindow.isDestroyed()) {
    pendingCommands.push(command);
    createWindow();
    return;
  }
  showWindowToFront();
  if (!pageLoaded || mainWindow.webContents.isLoading()) {
    pendingCommands.push(command);
    return;
  }
  mainWindow.webContents.send('shiji:command', command);
}

// ---------------------------------------------------------------- 菜单栏 / 托盘

function trayImage() {
  try {
    if (IS_MAC) {
      const template = nativeImage.createFromPath(path.join(ASSETS_DIR, 'trayTemplate.png'));
      if (!template.isEmpty()) {
        template.setTemplateImage(true);
        return template;
      }
    }
    const color = nativeImage.createFromPath(path.join(ASSETS_DIR, 'tray.png'));
    if (!color.isEmpty()) {
      return IS_MAC ? color.resize({ width: 18, height: 18 }) : color.resize({ width: 20, height: 20 });
    }
  } catch (err) {
    console.error('[shiji] 托盘图标加载失败：', err);
  }
  return nativeImage.createEmpty();
}

function buildTrayMenu() {
  const visible = isWindowVisible();
  return Menu.buildFromTemplate([
    {
      label: visible ? '隐藏窗口' : '显示窗口',
      click: () => (isWindowVisible() ? hideWindow() : showWindowToFront()),
    },
    { type: 'separator' },
    { label: '新建日程', click: () => sendCommand('new-event') },
    { label: '记一笔', click: () => sendCommand('new-transaction') },
    { type: 'separator' },
    {
      label: '手机预览 (393×852)',
      type: 'radio',
      checked: shellMode === 'phone',
      click: () => setShell('phone'),
    },
    {
      label: '桌面工作台 (1280×860)',
      type: 'radio',
      checked: shellMode === 'desktop',
      click: () => setShell('desktop'),
    },
    { type: 'separator' },
    { label: '退出 时迹', click: quitApp },
  ]);
}

function refreshTrayMenu() {
  if (!tray) return;
  try {
    tray.setContextMenu(buildTrayMenu());
  } catch (err) {
    console.error('[shiji] 更新托盘菜单失败：', err);
  }
}

function createTray() {
  try {
    tray = new Tray(trayImage());
    tray.setToolTip(APP_NAME);
    if (IS_MAC) {
      // 左键切换窗口，右键弹出菜单（setContextMenu 在 macOS 上由右键/长按触发）。
      tray.setIgnoreDoubleClickEvents(true);
      tray.on('click', () => toggleWindow());
    } else {
      tray.on('click', () => toggleWindow());
      tray.on('double-click', () => showWindowToFront());
    }
    refreshTrayMenu();
  } catch (err) {
    console.error('[shiji] 托盘创建失败（无桌面环境时会忽略）：', err && err.message);
    tray = null;
  }
}

function quitApp() {
  isQuitting = true;
  captureDesktopBounds();
  if (saveTimer) clearTimeout(saveTimer);
  saveState();
  app.quit();
}

function buildAppMenu() {
  const template = [
    ...(IS_MAC
      ? [
          {
            label: APP_NAME,
            submenu: [
              { role: 'about', label: `关于 ${APP_NAME}` },
              { type: 'separator' },
              { label: '显示主窗口', accelerator: 'Cmd+0', click: () => showWindowToFront() },
              { type: 'separator' },
              { role: 'hide', label: `隐藏 ${APP_NAME}` },
              { role: 'hideOthers', label: '隐藏其他' },
              { role: 'unhide', label: '全部显示' },
              { type: 'separator' },
              { label: `退出 ${APP_NAME}`, accelerator: 'Cmd+Q', click: quitApp },
            ],
          },
        ]
      : []),
    {
      label: '编辑',
      submenu: [
        { role: 'undo', label: '撤销' },
        { role: 'redo', label: '重做' },
        { type: 'separator' },
        { role: 'cut', label: '剪切' },
        { role: 'copy', label: '复制' },
        { role: 'paste', label: '粘贴' },
        { role: 'selectAll', label: '全选' },
      ],
    },
    {
      label: '显示',
      submenu: [
        { label: '新建日程', accelerator: 'CmdOrCtrl+N', click: () => sendCommand('new-event') },
        { label: '记一笔', accelerator: 'CmdOrCtrl+Shift+N', click: () => sendCommand('new-transaction') },
        { type: 'separator' },
        { label: '桌面工作台', accelerator: 'CmdOrCtrl+1', click: () => setShell('desktop') },
        { label: '手机预览', accelerator: 'CmdOrCtrl+2', click: () => setShell('phone') },
        { type: 'separator' },
        { role: 'reload', label: '重新载入' },
        { role: 'toggleDevTools', label: '开发者工具' },
        { role: 'togglefullscreen', label: '切换全屏' },
      ],
    },
    {
      label: '窗口',
      submenu: [
        { role: 'minimize', label: '最小化' },
        { role: 'zoom', label: '缩放' },
        { role: 'close', label: '关闭窗口' },
      ],
    },
  ];
  Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

// ---------------------------------------------------------------- 冒烟测试（SHIJI_SMOKE=1）

async function runSmoke() {
  const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
  const results = { ok: false };
  try {
    await sleep(1200);
    const wc = mainWindow.webContents;
    results.desktop = await wc.executeJavaScript(`(() => {
      const b = window.ShijiDesktop;
      let stored = null;
      try { localStorage.setItem('__shiji_smoke', '1'); stored = localStorage.getItem('__shiji_smoke'); localStorage.removeItem('__shiji_smoke'); } catch (e) { stored = 'ERR:' + e.message; }
      return {
        href: location.href,
        origin: location.origin,
        protocol: location.protocol,
        title: document.title,
        bridgeKeys: b ? Object.keys(b) : null,
        isDesktop: !!(b && b.isDesktop),
        localStorage: stored,
        dataShell: document.documentElement.dataset.shell || null,
        viewChildren: document.querySelectorAll('#viewRoot *').length,
        sidebarChildren: document.querySelectorAll('#sidebar *').length,
        size: [window.innerWidth, window.innerHeight],
      };
    })()`);

    await wc.executeJavaScript(
      `window.__shijiSmokeCommands = []; window.ShijiDesktop.onCommand((c) => window.__shijiSmokeCommands.push(c)); true`
    );
    sendCommand('new-event');
    await sleep(300);
    results.desktop.commands = await wc.executeJavaScript(`window.__shijiSmokeCommands.slice()`);

    setShell('phone');
    await sleep(1600);
    results.phone = await wc.executeJavaScript(
      `({ href: location.href, size: [window.innerWidth, window.innerHeight], viewChildren: document.querySelectorAll('#viewRoot *').length })`
    );

    setShell('desktop');
    await sleep(1600);
    results.backDesktop = await wc.executeJavaScript(
      `({ href: location.href, size: [window.innerWidth, window.innerHeight], viewChildren: document.querySelectorAll('#viewRoot *').length })`
    );

    results.info = await wc.executeJavaScript(`window.ShijiDesktop.getInfo()`);

    // 查询参数回落：直接导航到带 ?command= 的 URL，预加载脚本应在渲染层注册时补发并打开对应弹窗。
    const loadedAgain = new Promise((resolve) => wc.once('did-finish-load', resolve));
    mainWindow.loadURL(buildAppUrl('new-transaction'));
    await loadedAgain;
    await sleep(500);
    results.queryFallback = await wc.executeJavaScript(
      `(() => ({ command: 'new-transaction', dialogOpen: !!document.querySelector('dialog.modal[open] form[data-form="transaction"]') }))()`
    );

    hideWindow();
    results.hiddenAfterHide = !mainWindow.isVisible();
    showWindowToFront();
    await sleep(250);
    results.visibleAfterShow = mainWindow.isVisible();
    results.tray = !!tray;
    results.ok = !!(
      results.desktop.isDesktop &&
      results.desktop.viewChildren > 0 &&
      results.desktop.localStorage === '1' &&
      results.desktop.commands.includes('new-event') &&
      results.phone.href.includes('shell=phone') &&
      results.backDesktop.href.includes('shell=desktop') &&
      results.queryFallback &&
      results.queryFallback.command === 'new-transaction' &&
      results.queryFallback.dialogOpen &&
      results.info && results.info.shell === 'desktop' &&
      results.hiddenAfterHide &&
      results.visibleAfterShow
    );
    console.log('[shiji-smoke] ' + JSON.stringify(results));
  } catch (err) {
    console.error('[shiji-smoke] ERROR ' + ((err && err.stack) || err));
    results.ok = false;
  }
  process.exitCode = results.ok ? 0 : 1;
  quitApp();
}

// ---------------------------------------------------------------- 启动

function parseCliShell() {
  const arg = process.argv.find((a) => a === '--shell=phone' || a === '--shell=desktop');
  if (!arg) return null;
  return arg.endsWith('phone') ? 'phone' : 'desktop';
}

async function onReady() {
  stateFile = path.join(app.getPath('userData'), 'window-state.json');
  loadState();
  const cliShell = parseCliShell();
  if (cliShell) shellMode = cliShell;

  if (!rendererAvailable()) {
    dialog.showErrorBox(
      '时迹缺少渲染层',
      `未找到 ${RENDERER_DIR}/index.html。\n请在 shiji-app/mac 下先执行 npm run prepare:renderer。`
    );
    app.exit(1);
    return;
  }

  registerAppProtocol();
  ipcMain.handle('shiji:info', () => ({
    shell: shellMode,
    version: app.getVersion(),
    platform: process.platform,
    isPackaged: app.isPackaged,
  }));
  ipcMain.handle('shiji:show', () => {
    showWindowToFront();
    return true;
  });
  ipcMain.handle('shiji:badge', (_event, count) => {
    const n = Number.isFinite(Number(count)) ? Math.max(0, Math.floor(Number(count))) : 0;
    try {
      // macOS 写 Dock 角标，Windows 写任务栏角标；0 清除。
      app.setBadgeCount(n);
    } catch (err) {
      console.error('[shiji] setBadgeCount 失败：', err);
    }
    return n;
  });
  buildAppMenu();
  createWindow();
  createTray();

  app.on('activate', () => {
    if (!mainWindow) createWindow();
    else showWindowToFront();
  });
}

const gotLock = app.requestSingleInstanceLock();
if (!gotLock) {
  app.quit();
} else {
  app.on('second-instance', () => {
    showWindowToFront();
  });

  app.on('before-quit', () => {
    isQuitting = true;
    captureDesktopBounds();
    if (saveTimer) clearTimeout(saveTimer);
    saveState();
  });

  app.on('window-all-closed', () => {
    if (!IS_MAC && !tray) app.quit();
  });

  app.whenReady().then(onReady).catch((err) => {
    console.error('[shiji] 启动失败：', err);
    dialog.showErrorBox('时迹启动失败', String((err && err.stack) || err));
    app.exit(1);
  });
}
