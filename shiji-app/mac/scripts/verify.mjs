#!/usr/bin/env node
// 校验 mac 产物：renderer 一致性、app.asar 内容、Info.plist、图标、Mach-O 架构、zip 完整性与 DMG（macOS 上必需）。
// 用法：node scripts/verify.mjs

import { createRequire } from 'node:module';
import { execFileSync, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtemp, readFile, rm, stat } from 'node:fs/promises';
import { existsSync, readFileSync, readdirSync, readlinkSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const plist = require('plist');
const asar = require('@electron/asar');

const macDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const rootDir = path.resolve(macDir, '..');
const releaseDir = path.join(rootDir, 'release', 'mac');
const ARCHES = ['arm64', 'x64'];
const macVersion = JSON.parse(readFileSync(path.join(macDir, 'package.json'), 'utf8')).version;
const RENDERER_FILES = ['index.html', 'styles.css', 'icon.svg', 'icon-maskable.svg', 'apple-touch-icon.png', 'manifest.webmanifest', 'sw.js', 'assets/fonts/shiji-serif-600.woff2', 'src/app.js', 'src/lunar.js', 'src/lunar-data.js', 'src/icons.js', 'src/nav.js', 'src/model.js', 'src/weather.js', 'src/markdown.js', 'src/ai.js', 'src/assistant-actions.js', 'src/attachments.js', 'src/speech.js', 'src/sync.js', 'src/sync-merge.js', 'src/gantt-export.js', 'src/reimbursement.js', 'src/reminder-sound.js', 'assets/sounds/shiji-reminder.wav'];

const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');
const rel = (p) => path.relative(rootDir, p);
const checks = [];
function check(name, ok, detail = '') {
  checks.push({ name, ok: !!ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? '  — ' + detail : ''}`);
}

// 找出目录树中悬空的符号链接（链接目标不存在）。DMG 内链接悬空会让 app 启动时 dyld 直接崩溃。
function danglingSymlinks(root) {
  const broken = [];
  const scan = (dir) => {
    let entries;
    try {
      entries = readdirSync(dir, { withFileTypes: true });
    } catch {
      return;
    }
    for (const e of entries) {
      const p = path.join(dir, e.name);
      if (e.isSymbolicLink()) {
        if (!existsSync(p)) broken.push(`${path.relative(root, p)} -> ${readlinkSync(p)}`);
      } else if (e.isDirectory()) {
        scan(p);
      }
    }
  };
  scan(root);
  return broken;
}

console.log('== 渲染层与 App 包 ==');
for (const file of RENDERER_FILES) {
  const rootFile = path.join(rootDir, file);
  const copied = path.join(macDir, 'renderer', file);
  if (!existsSync(rootFile)) {
    check(`renderer 源文件存在 ${file}`, false);
    continue;
  }
  const same = existsSync(copied) && sha256(await readFile(rootFile)) === sha256(await readFile(copied));
  check(`renderer 与根目录一致 ${file}`, same);
}

const iconSha = sha256(await readFile(path.join(macDir, 'assets', 'icon.icns')));

for (const arch of ARCHES) {
  console.log(`\n== darwin ${arch} ==`);
  const appDir = path.join(releaseDir, arch, 'Shiji.app');
  const zipPath = path.join(releaseDir, `Shiji-macOS-${arch}.zip`);
  const dmgPath = path.join(releaseDir, `Shiji-macOS-${arch}.dmg`);
  const asarPath = path.join(appDir, 'Contents', 'Resources', 'app.asar');
  const plistPath = path.join(appDir, 'Contents', 'Info.plist');
  const binaryPath = path.join(appDir, 'Contents', 'MacOS', 'Shiji');
  const frameworkPath = path.join(appDir, 'Contents', 'Frameworks', 'Electron Framework.framework', 'Versions', 'A', 'Electron Framework');

  check('Shiji.app 存在', existsSync(appDir), rel(appDir));
  check('zip 存在', existsSync(zipPath), existsSync(zipPath) ? `${(await stat(zipPath)).size} 字节` : '');
  check('app.asar 存在', existsSync(asarPath), existsSync(asarPath) ? `${(await stat(asarPath)).size} 字节` : '');

  if (existsSync(plistPath)) {
    const info = plist.parse(await readFile(plistPath, 'utf8'));
    check('CFBundleDisplayName = 时迹', info.CFBundleDisplayName === '时迹', String(info.CFBundleDisplayName));
    // Electron 用 CFBundleName 定位 helper（<CFBundleName> Helper.app），必须与 packager 生成的 helper 名一致。
    check('CFBundleName = Shiji（与 helper 名一致）', info.CFBundleName === 'Shiji', String(info.CFBundleName));
    const helperMissing = ['', ' (Renderer)', ' (GPU)', ' (Plugin)'].filter(
      (suffix) => !existsSync(path.join(appDir, 'Contents', 'Frameworks', `${info.CFBundleName} Helper${suffix}.app`, 'Contents', 'MacOS', `${info.CFBundleName} Helper${suffix}`))
    );
    check('Electron 可定位全部 helper app', helperMissing.length === 0, helperMissing.length ? `缺少后缀：${helperMissing.join(' / ') || '(主)'}` : 'Helper / (Renderer) / (GPU) / (Plugin)');
    check('CFBundleIdentifier = com.shiji.app', info.CFBundleIdentifier === 'com.shiji.app', String(info.CFBundleIdentifier));
    check('CFBundleIconFile = icon.icns', info.CFBundleIconFile === 'icon.icns', String(info.CFBundleIconFile));
    check(`CFBundleShortVersionString = ${macVersion}`, info.CFBundleShortVersionString === macVersion, String(info.CFBundleShortVersionString));
    check('LSMinimumSystemVersion = 11.0', info.LSMinimumSystemVersion === '11.0', String(info.LSMinimumSystemVersion));
    check('NSHighResolutionCapable = true', info.NSHighResolutionCapable === true || info.NSHighResolutionCapable === 'true', String(info.NSHighResolutionCapable));
    check(
      'NSLocationUsageDescription 已声明（定位权限弹窗需要）',
      typeof info.NSLocationUsageDescription === 'string' && info.NSLocationUsageDescription.length > 0,
      String(info.NSLocationUsageDescription || '')
    );
    check(
      'NSLocationWhenInUseUsageDescription 已声明',
      typeof info.NSLocationWhenInUseUsageDescription === 'string' && info.NSLocationWhenInUseUsageDescription.length > 0,
      String(info.NSLocationWhenInUseUsageDescription || '')
    );
  }

  const iconPath = path.join(appDir, 'Contents', 'Resources', 'icon.icns');
  check('Resources/icon.icns 与源图标一致', existsSync(iconPath) && sha256(await readFile(iconPath)) === iconSha);

  if (existsSync(asarPath)) {
    const entries = asar.listPackage(asarPath).map((e) => e.replace(/\\/g, '/'));
    check('app.asar 含 main.cjs / preload.cjs / package.json', ['/main.cjs', '/preload.cjs', '/package.json'].every((e) => entries.includes(e)));
    check('app.asar 含 renderer/index.html', entries.includes('/renderer/index.html'));
    check('app.asar 含托盘图标', entries.includes('/assets/trayTemplate.png') && entries.includes('/assets/tray.png'));
    check('app.asar 不含 scripts/ 与 node_modules/', !entries.some((e) => e.startsWith('/scripts') || e.startsWith('/node_modules')), `共 ${entries.length} 个条目`);
    let rendererOk = true;
    for (const file of RENDERER_FILES) {
      const asarData = asar.extractFile(asarPath, `renderer/${file}`);
      const rootData = await readFile(path.join(rootDir, file));
      if (sha256(asarData) !== sha256(rootData)) {
        rendererOk = false;
        check(`app.asar 内 renderer/${file} 与根目录一致`, false);
      }
    }
    check('app.asar 内全部 renderer 文件与根目录一致', rendererOk);
  }

  if (existsSync(binaryPath)) {
    const out = execFileSync('file', ['-b', binaryPath], { encoding: 'utf8' }).trim();
    const want = arch === 'arm64' ? 'arm64' : 'x86_64';
    check(`主可执行文件架构 ${want}`, out.includes('Mach-O') && out.includes(want), out.split(',')[0]);
  }
  if (existsSync(frameworkPath)) {
    const out = execFileSync('file', ['-b', frameworkPath], { encoding: 'utf8' }).trim();
    const want = arch === 'arm64' ? 'arm64' : 'x86_64';
    check(`Electron Framework 架构 ${want}`, out.includes('Mach-O') && out.includes(want), out.split(',')[0]);
  }

  if (existsSync(zipPath)) {
    let testOut = '';
    let testOk = true;
    try {
      testOut = execFileSync('unzip', ['-tq', zipPath], { encoding: 'utf8' }).trim();
    } catch (err) {
      testOk = false;
      testOut = String(err.message || err);
    }
    check('zip 完整性 unzip -tq', testOk && /No errors detected/.test(testOut), testOut.split('\n').pop());
    const listing = execFileSync('unzip', ['-l', zipPath], { encoding: 'utf8' });
    check('zip 根目录为 Shiji.app/', listing.includes('Shiji.app/Contents/Info.plist') && listing.includes('Shiji.app/Contents/Resources/app.asar'));
    const info = execFileSync('zipinfo', ['-l', zipPath], { encoding: 'utf8' });
    const links = info.split('\n').filter((l) => l.startsWith('l')).length;
    check('zip 保留符号链接（Electron Framework）', links >= 10, `${links} 条符号链接`);
  }

  // 签名：macOS 上产物在改写过 Info.plist / app.asar 之后重新做了 ad-hoc 签名。
  if (process.platform === 'darwin') {
    const sigRun = spawnSync('codesign', ['-dv', '--verbose=4', appDir], { encoding: 'utf8' });
    const sigOut = `${sigRun.stdout || ''}\n${sigRun.stderr || ''}`;
    const sigLine = (sigOut.match(/Signature=.*/) || [''])[0].trim();
    check('ad-hoc 签名 Signature=adhoc', /Signature=adhoc/.test(sigOut), sigLine);
    const verRun = spawnSync('codesign', ['--verify', '--deep', '--strict', appDir], { encoding: 'utf8' });
    const verOut = `${verRun.stdout || ''}\n${verRun.stderr || ''}`.trim().split('\n').pop();
    check('codesign 校验通过', verRun.status === 0, verOut || 'valid');
  }

  // 在 macOS 上（CI 的 macos runner）DMG 是必需产物；Linux 交叉打包跳过。
  if (process.platform === 'darwin' || existsSync(dmgPath)) {
    check('dmg 存在', existsSync(dmgPath), existsSync(dmgPath) ? `${(await stat(dmgPath)).size} 字节` : '');
    if (existsSync(dmgPath)) {
      // hdiutil 把「is VALID」写到 stderr，stdout 只有 CRC 行，需要合并两路输出判断。
      const dmgRun = spawnSync('hdiutil', ['verify', dmgPath], { encoding: 'utf8' });
      const dmgOut = `${dmgRun.stdout || ''}\n${dmgRun.stderr || ''}${dmgRun.error ? `\n${dmgRun.error.message}` : ''}`.trim();
      const dmgOk = dmgRun.status === 0 && /is VALID/i.test(dmgOut);
      const dmgDetail = dmgOut.split('\n').filter((line) => /VALID|CRC32/.test(line)).join(' | ') || dmgOut.split('\n').pop();
      check('dmg 完整性 hdiutil verify', dmgOk, dmgDetail);
      // 挂载后检查 DMG 里的品牌安装界面素材（`.DS_Store` 布局 + 背景图 + 卷图标），确保 CI 产物真的有时印版式。
      const mountPoint = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-verify-'));
      const attach = spawnSync('hdiutil', ['attach', dmgPath, '-nobrowse', '-readonly', '-noverify', '-noautoopen', '-mountpoint', mountPoint], { encoding: 'utf8' });
      let mounted = attach.status === 0;
      const attachOut = `${attach.stdout || ''}\n${attach.stderr || ''}`.trim().split('\n').pop();
      check('dmg 可只读挂载', mounted, attachOut);
      try {
        if (mounted) {
          check('dmg 含 Finder 布局 .DS_Store', existsSync(path.join(mountPoint, '.DS_Store')));
          check('dmg 含品牌背景 .background/background.png', existsSync(path.join(mountPoint, '.background', 'background.png')));
          check('dmg 含卷图标 .VolumeIcon.icns', existsSync(path.join(mountPoint, '.VolumeIcon.icns')));
          const appName = `Shiji-macOS-${arch}.app`;
          check('dmg 含 Shiji.app 与 Applications 链接', existsSync(path.join(mountPoint, 'Shiji.app', 'Contents', 'Info.plist')) && existsSync(path.join(mountPoint, 'Applications')));
          const dmgAppDir = path.join(mountPoint, 'Shiji.app');
          const dmgFramework = path.join(dmgAppDir, 'Contents', 'Frameworks', 'Electron Framework.framework', 'Electron Framework');
          check('dmg 内 Electron Framework 可加载（符号链接有效）', existsSync(dmgFramework));
          const dmgPlistPath = path.join(dmgAppDir, 'Contents', 'Info.plist');
          if (existsSync(dmgPlistPath)) {
            const dmgInfo = plist.parse(await readFile(dmgPlistPath, 'utf8'));
            check(
              'dmg 内 Info.plist 含定位用途说明',
              typeof dmgInfo.NSLocationUsageDescription === 'string' && dmgInfo.NSLocationUsageDescription.length > 0
            );
          }
          check(
            'dmg 内 Shiji Helper (Renderer).app 可定位',
            existsSync(path.join(dmgAppDir, 'Contents', 'Frameworks', 'Shiji Helper (Renderer).app', 'Contents', 'MacOS', 'Shiji Helper (Renderer)'))
          );
          const brokenLinks = danglingSymlinks(dmgAppDir);
          check('dmg 内无悬空符号链接', brokenLinks.length === 0, brokenLinks.slice(0, 5).join(', '));
        }
      } finally {
        if (mounted) {
          const detach = spawnSync('hdiutil', ['detach', mountPoint], { encoding: 'utf8' });
          if (detach.status !== 0) spawnSync('hdiutil', ['detach', mountPoint, '-force'], { encoding: 'utf8' });
        }
        await rm(mountPoint, { recursive: true, force: true });
      }
    }
  }
}

const failed = checks.filter((c) => !c.ok);
console.log(`\n== 结果：${checks.length - failed.length}/${checks.length} 通过 ==`);
if (failed.length) {
  for (const f of failed) console.error(`FAIL: ${f.name} ${f.detail}`);
  process.exit(1);
}
