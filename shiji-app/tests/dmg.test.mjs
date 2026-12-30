import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, writeFile, rm, stat } from 'node:fs/promises';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { DMG_BRAND, buildDmg, dmgLayoutScript } from '../mac/scripts/dmg.mjs';

const root = path.resolve(fileURLToPath(new URL('..', import.meta.url)));

function pngSize(buf) {
  assert.equal(buf.toString('ascii', 1, 4), 'PNG', 'not a PNG');
  return { width: buf.readUInt32BE(16), height: buf.readUInt32BE(20) };
}

// 安装器窗口背景是 660×420 点版式：1x 与 2x 两张 PNG 必须同时存在且尺寸对应。
test('DMG background PNGs are 660×420 and 1320×840', async () => {
  const one = pngSize(await readFile(path.join(root, 'mac/dmg/background.png')));
  const two = pngSize(await readFile(path.join(root, 'mac/dmg/background@2x.png')));
  assert.deepEqual(one, { width: 660, height: 420 });
  assert.deepEqual(two, { width: 1320, height: 840 });
  assert.equal(DMG_BRAND.window.width, one.width);
  assert.equal(DMG_BRAND.window.height, one.height);
});

// 背景模板与 Finder 布局常量必须对得上：图标中心 y=210 对应背景箭头 top:201px（箭头高 18，中心 210）。
test('background template angles the drag arrow at the icon row', async () => {
  const html = await readFile(path.join(root, 'mac/dmg/background.html'), 'utf8');
  assert.ok(html.includes('width: 660px; height: 420px'), 'background canvas size changed');
  assert.ok(html.includes('top: 201px'), 'arrow row must sit on the icon centre row (y=210)');
  assert.ok(html.includes('把日子过成自己的样子。'), 'brand tagline missing');
  assert.ok(html.includes('{{FONT}}') && html.includes('{{LOGO}}') && html.includes('{{GLYPH}}'), 'template placeholders missing');
  for (const [name, pos] of Object.entries(DMG_BRAND.positions)) {
    assert.ok(pos.y === 210, `icon ${name} must sit on the arrow row`);
  }
  assert.equal(DMG_BRAND.appName, 'Shiji.app');
  assert.equal(DMG_BRAND.volumeName, '时迹');
});

test('dmgLayoutScript writes icon view options, window bounds and icon positions', () => {
  const script = dmgLayoutScript();
  assert.ok(script.includes('tell application "Finder"'));
  assert.ok(script.includes('with timeout of 180 seconds'));
  assert.ok(script.includes('set current view to icon view'));
  assert.ok(script.includes('set toolbar visible to false'));
  assert.ok(script.includes('set bounds to {280, 180, 940, 600}'));
  assert.ok(script.includes('set icon size to 128'));
  assert.ok(script.includes('set text size to 13'));
  assert.ok(script.includes('set background picture to file ".background:background.png"'));
  assert.ok(script.includes('set position of item "Shiji.app" of container window to {168, 210}'));
  assert.ok(script.includes('set position of item "Applications" of container window to {492, 210}'));
  assert.ok(script.includes('set arrangement to not arranged'));
});

test('package.mjs generates the DMG through the branded builder', async () => {
  const src = await readFile(path.join(root, 'mac/scripts/package.mjs'), 'utf8');
  assert.ok(src.includes("import { buildDmg } from './dmg.mjs'"));
  assert.ok(src.includes('const dmg = await buildDmg({ appPath: finalApp, dmgPath });'));
  assert.ok(!src.includes("execFileSync('ln'"), 'legacy inline DMG staging should be gone');
});

test('buildDmg refuses non-macOS hosts', async () => {
  await assert.rejects(
    buildDmg({ appPath: '/nonexistent/Shiji.app', dmgPath: '/nonexistent/out.dmg', platform: 'linux', run: () => {} }),
    /macOS/
  );
});

test('buildDmg (fake run): UDRW → background → volume icon → Finder layout → UDZO', async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-test-'));
  try {
    const appPath = path.join(tmp, 'Shiji.app');
    await mkdir(appPath);
    await writeFile(path.join(appPath, 'Info.plist'), 'plist');
    const dmgPath = path.join(tmp, 'Shiji-macOS-arm64.dmg');
    const calls = [];
    let mountDir = null;
    const fakeRun = (cmd, args) => {
      calls.push([cmd, ...args]);
      if (cmd === 'hdiutil' && args[0] === 'attach') mountDir = args[args.indexOf('-mountpoint') + 1];
      if (cmd === 'osascript') writeFileSync(path.join(mountDir, '.DS_Store'), 'ds-store');
      if (cmd === 'hdiutil' && args[0] === 'convert') writeFileSync(args[args.indexOf('-o') + 1], 'dmg-bytes');
    };
    const result = await buildDmg({
      appPath,
      dmgPath,
      platform: 'darwin',
      run: fakeRun,
      log: () => {},
    });
    assert.equal(result.layout, true);
    assert.equal(result.volumeIcon, true);
    assert.equal(result.background, '2x@144dpi');
    assert.equal((await stat(dmgPath)).size, 9);

    const list = calls.map((c) => c.join(' '));
    assert.ok(list.some((c) => c.startsWith('hdiutil create') && c.includes('-format UDRW') && c.includes('-srcfolder')));
    assert.ok(list.some((c) => c.startsWith('sips') && c.includes('dpiWidth 144') && c.includes('background@2x.png')));
    assert.ok(list.some((c) => c.startsWith('xcrun SetFile -c icnC')));
    assert.ok(list.some((c) => c.startsWith('xcrun SetFile -a C')));
    assert.ok(list.some((c) => c.startsWith('osascript -e')));
    assert.ok(list.some((c) => c.startsWith('hdiutil detach')));
    assert.ok(list.some((c) => c.startsWith('hdiutil convert') && c.includes('-format UDZO')));
    assert.ok(existsSync(path.join(appPath, 'Info.plist')), 'source app must be untouched');
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test('buildDmg falls back gracefully when Finder layout, sips and python writer all fail', async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-test-'));
  try {
    const appPath = path.join(tmp, 'Shiji.app');
    await mkdir(appPath);
    await writeFile(path.join(appPath, 'Info.plist'), 'plist');
    const dmgPath = path.join(tmp, 'out.dmg');
    let osascriptCalls = 0;
    const fakeRun = (cmd, args) => {
      if (cmd === 'hdiutil' && args[0] === 'convert') writeFileSync(args[args.indexOf('-o') + 1], 'dmg');
      if (cmd === 'sips') throw new Error('sips failed');
      if (cmd === 'osascript') {
        osascriptCalls += 1;
        throw new Error('AppleScript failed (-1712)');
      }
      if (cmd === 'python3') throw new Error("ModuleNotFoundError: No module named 'ds_store'");
    };
    const logs = [];
    const result = await buildDmg({
      appPath,
      dmgPath,
      platform: 'darwin',
      run: fakeRun,
      log: (m) => logs.push(m),
    });
    assert.equal(result.layout, false);
    assert.equal(result.background, '1x');
    assert.equal(osascriptCalls, 3);
    assert.ok(logs.some((m) => m.includes('程序化写入 .DS_Store 失败')));
    assert.ok(logs.some((m) => m.includes('回退为普通 DMG')));
    assert.ok(existsSync(dmgPath));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

// CI 的 macOS runner 没有 Finder 自动化权限：osascript 失败后改由 python3 + write-dsstore.py
// （ds_store + mac_alias）程序化写 .DS_Store，布局照样能写进 DMG。
test('buildDmg falls back to the python .DS_Store writer when Finder automation fails', async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-test-'));
  try {
    const appPath = path.join(tmp, 'Shiji.app');
    await mkdir(appPath);
    await writeFile(path.join(appPath, 'Info.plist'), 'plist');
    const dmgPath = path.join(tmp, 'out.dmg');
    const calls = [];
    let pythonConfig = null;
    const fakeRun = (cmd, args) => {
      calls.push([cmd, ...args]);
      if (cmd === 'hdiutil' && args[0] === 'convert') writeFileSync(args[args.indexOf('-o') + 1], 'dmg');
      if (cmd === 'osascript') throw new Error('Not authorized to send Apple events to Finder (-1743)');
      if (cmd === 'python3') {
        pythonConfig = JSON.parse(args[1]);
        writeFileSync(path.join(pythonConfig.mountDir, '.DS_Store'), 'ds-store');
      }
    };
    const logs = [];
    const result = await buildDmg({
      appPath,
      dmgPath,
      platform: 'darwin',
      run: fakeRun,
      log: (m) => logs.push(m),
    });
    assert.equal(result.layout, true);
    assert.ok(pythonConfig, 'python writer must be invoked with a JSON config');
    assert.ok(pythonConfig.mountDir.endsWith(path.sep + 'mnt'));
    assert.equal(pythonConfig.appName, 'Shiji.app');
    assert.equal(pythonConfig.applicationsName, 'Applications');
    assert.deepEqual(pythonConfig.positions, { app: { x: 168, y: 210 }, applications: { x: 492, y: 210 } });
    assert.deepEqual(pythonConfig.window, { x: 280, y: 180, width: 660, height: 420 });
    assert.equal(pythonConfig.iconSize, 128);
    assert.equal(pythonConfig.textSize, 13);
    assert.ok(pythonConfig.backgroundPath.endsWith(path.join('.background', 'background.png')));
    assert.ok(calls.some((c) => c[0] === 'python3' && c[1].endsWith('write-dsstore.py')));
    assert.ok(logs.some((m) => m.includes('程序化写入 .DS_Store')));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test('write-dsstore.py turns the JSON config into Finder layout options', () => {
  const script = path.join(root, 'mac/scripts/write-dsstore.py');
  const cfg = {
    mountDir: '/Volumes/sample-mnt',
    backgroundPath: '/Volumes/sample-mnt/.background/background.png',
    appName: 'Shiji.app',
    applicationsName: 'Applications',
    positions: { app: { x: 168, y: 210 }, applications: { x: 492, y: 210 } },
    window: { x: 280, y: 180, width: 660, height: 420 },
    iconSize: 128,
    textSize: 13,
  };
  const probe = [
    'import importlib.util, json, sys',
    `spec = importlib.util.spec_from_file_location('write_dsstore', ${JSON.stringify(script)})`,
    'mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)',
    `cfg = json.loads(${JSON.stringify(JSON.stringify(cfg))})`,
    'opts = mod.build_options(cfg)',
    'print(json.dumps({',
    "  'dsstore': opts['dsstore'], 'background': opts['background'],",
    "  'icon_locations': opts['icon_locations'], 'window_rect': opts['window_rect'],",
    "  'icon_size': opts['icon_size'], 'text_size': opts['text_size'],",
    '}))',
  ].join('\n');
  const out = execFileSync('python3', ['-c', probe], { encoding: 'utf8' });
  const opts = JSON.parse(out);
  assert.equal(opts.dsstore, '/Volumes/sample-mnt/.DS_Store');
  assert.equal(opts.background, '/Volumes/sample-mnt/.background/background.png');
  assert.deepEqual(opts.icon_locations, { 'Shiji.app': [168, 210], Applications: [492, 210] });
  assert.deepEqual(opts.window_rect, [280, 180, 660, 420]);
  assert.equal(opts.icon_size, 128);
  assert.equal(opts.text_size, 13);
});

test('buildDmg retries hdiutil create after transient Resource busy', async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-retry-'));
  try {
    const appPath = path.join(tmp, 'Shiji.app');
    await mkdir(appPath);
    await writeFile(path.join(appPath, 'Info.plist'), 'plist');
    const dmgPath = path.join(tmp, 'Shiji-macOS-x64.dmg');
    const createCalls = [];
    let mountDir = null;
    const fakeRun = (cmd, args) => {
      if (cmd === 'hdiutil' && args[0] === 'create') {
        createCalls.push(args);
        if (createCalls.length === 1) throw new Error('hdiutil: create failed - Resource busy');
      }
      if (cmd === 'hdiutil' && args[0] === 'attach') mountDir = args[args.indexOf('-mountpoint') + 1];
      if (cmd === 'osascript') writeFileSync(path.join(mountDir, '.DS_Store'), 'ds-store');
      if (cmd === 'hdiutil' && args[0] === 'convert') writeFileSync(args[args.indexOf('-o') + 1], 'dmg-bytes');
    };
    const result = await buildDmg({
      appPath,
      dmgPath,
      platform: 'darwin',
      run: fakeRun,
      log: () => {},
      createRetryDelayMs: 1,
    });
    assert.equal(result.layout, true);
    assert.equal(createCalls.length, 2);
    assert.ok(createCalls[1].includes('-srcfolder'));
    assert.equal((await stat(dmgPath)).size, 9);
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test('buildDmg retries hdiutil detach after transient Resource busy and falls back to -force', async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-detach-'));
  try {
    const appPath = path.join(tmp, 'Shiji.app');
    await mkdir(appPath);
    await writeFile(path.join(appPath, 'Info.plist'), 'plist');
    const dmgPath = path.join(tmp, 'Shiji-macOS-x64.dmg');
    let mountDir = null;
    const detachCalls = [];
    let alwaysBusy = false;
    let mountCount = 0;
    const fakeRun = (cmd, args) => {
      if (cmd === 'hdiutil' && args[0] === 'attach') {
        mountDir = args[args.indexOf('-mountpoint') + 1];
        mountCount += 1;
      }
      if (cmd === 'osascript') writeFileSync(path.join(mountDir, '.DS_Store'), 'ds-store');
      if (cmd === 'hdiutil' && args[0] === 'detach') {
        detachCalls.push(args);
        if (args.includes('-force')) return;
        if (alwaysBusy || (mountCount === 1 && detachCalls.length === 1)) {
          throw new Error('hdiutil: detach failed - Resource busy');
        }
      }
      if (cmd === 'hdiutil' && args[0] === 'convert') writeFileSync(args[args.indexOf('-o') + 1], 'dmg-bytes');
    };
    await buildDmg({
      appPath,
      dmgPath,
      platform: 'darwin',
      run: fakeRun,
      log: () => {},
      detachRetryDelayMs: 1,
    });
    assert.equal(detachCalls.length, 2, 'first detach should fail once then retry');
    assert.ok(detachCalls.every((a) => !a.includes('-force')));

    // 持续 Resource busy：重试用尽后必须用 -force 完成卸载
    const dmg2 = path.join(tmp, 'Shiji-macOS-arm64.dmg');
    alwaysBusy = true;
    detachCalls.length = 0;
    await buildDmg({
      appPath,
      dmgPath: dmg2,
      platform: 'darwin',
      run: fakeRun,
      log: () => {},
      detachRetryDelayMs: 1,
    });
    const nonForce = detachCalls.filter((a) => !a.includes('-force'));
    assert.ok(nonForce.length >= 2);
    assert.ok(detachCalls.some((a) => a.includes('-force')));
    assert.equal((await stat(dmg2)).size, 9);
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test('buildDmg retries hdiutil convert and falls back to srcfolder create when the image stays busy', async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-convert-'));
  try {
    const appPath = path.join(tmp, 'Shiji.app');
    await mkdir(appPath);
    await writeFile(path.join(appPath, 'Info.plist'), 'plist');
    const dmgPath = path.join(tmp, 'Shiji-macOS-x64.dmg');
    let mountDir = null;
    let convertFailures = 1;
    const convertCalls = [];
    const createCalls = [];
    const fakeRun = (cmd, args) => {
      if (cmd === 'hdiutil' && args[0] === 'attach') mountDir = args[args.indexOf('-mountpoint') + 1];
      if (cmd === 'osascript') writeFileSync(path.join(mountDir, '.DS_Store'), 'ds-store');
      if (cmd === 'hdiutil' && args[0] === 'convert') {
        convertCalls.push(args);
        if (convertCalls.length <= convertFailures) throw new Error('hdiutil: convert failed - Resource temporarily unavailable');
        writeFileSync(args[args.indexOf('-o') + 1], 'dmg-bytes');
      }
      if (cmd === 'hdiutil' && args[0] === 'create') {
        createCalls.push(args);
        if (args.join(' ').includes('-format UDZO')) writeFileSync(args[args.indexOf('-o') + 1], 'dmg-bytes');
      }
    };
    await buildDmg({
      appPath,
      dmgPath,
      platform: 'darwin',
      run: fakeRun,
      log: () => {},
      convertRetryDelayMs: 1,
    });
    assert.equal(convertCalls.length, 2, 'transient convert failure should be retried');
    assert.equal((await stat(dmgPath)).size, 9);

    // 持续失败：必须退回 srcfolder 方式且仍产出 DMG
    const dmg2 = path.join(tmp, 'Shiji-macOS-arm64.dmg');
    convertFailures = Number.MAX_SAFE_INTEGER;
    convertCalls.length = 0;
    createCalls.length = 0;
    await buildDmg({
      appPath,
      dmgPath: dmg2,
      platform: 'darwin',
      run: fakeRun,
      log: () => {},
      convertRetryDelayMs: 1,
    });
    const udzo = createCalls.find((args) => args.join(' ').includes('-format UDZO'));
    assert.ok(udzo, 'fallback should call hdiutil create -format UDZO');
    assert.ok(udzo.join(' ').includes('-srcfolder'));
    assert.equal((await stat(dmg2)).size, 9);
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});
