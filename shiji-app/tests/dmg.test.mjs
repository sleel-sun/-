import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, writeFile, rm, stat } from 'node:fs/promises';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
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

test('buildDmg falls back gracefully when Finder layout and sips fail', async () => {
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
    assert.ok(logs.some((m) => m.includes('回退为普通 DMG')));
    assert.ok(existsSync(dmgPath));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});
