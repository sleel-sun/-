#!/usr/bin/env node
// 使用 @electron/packager 构建 macOS .app（可在 Linux 上交叉打包 darwin arm64 / x64）。
// 产物：
//   shiji-app/release/mac/<arch>/Shiji.app
//   shiji-app/release/mac/Shiji-macOS-<arch>.zip
//   shiji-app/release/mac/Shiji-macOS-<arch>.dmg（仅在 macOS 上构建时生成，时印品牌版式，见 dmg.mjs）
// 用法：node scripts/package.mjs arm64 x64   |   node scripts/package.mjs host

import { packager } from '@electron/packager';
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { cp, mkdir, readFile, rename, rm, stat, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildDmg } from './dmg.mjs';

const require = createRequire(import.meta.url);
const plist = require('plist');

const macDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const rootDir = path.resolve(macDir, '..');
const releaseDir = path.join(rootDir, 'release', 'mac');
const buildDir = path.join(releaseDir, '.build');
const appPkg = JSON.parse(await readFile(path.join(macDir, 'package.json'), 'utf8'));
const electronVersion = String(appPkg.devDependencies.electron).replace(/^[^\d]*/, '');

const APP_NAME = '时迹';
const BUNDLE_ID = 'com.shiji.app';
const EXECUTABLE_NAME = 'Shiji';

if (!process.env.ELECTRON_MIRROR) {
  process.env.ELECTRON_MIRROR = 'https://npmmirror.com/mirrors/electron/';
}

function parseArgs() {
  const raw = process.argv.slice(2);
  if (raw.length === 0) return ['arm64', 'x64'];
  if (raw.includes('host')) {
    if (process.platform !== 'darwin') {
      throw new Error('host 模式仅用于在 macOS 上构建本机架构；Linux 上请直接指定 arm64 / x64。');
    }
    return [process.arch === 'arm64' ? 'arm64' : 'x64'];
  }
  for (const a of raw) {
    if (a !== 'arm64' && a !== 'x64') throw new Error(`未知架构：${a}（支持 arm64 / x64 / host）`);
  }
  return raw;
}

async function patchPlist(appPath) {
  const plistPath = path.join(appPath, 'Contents', 'Info.plist');
  const data = plist.parse(await readFile(plistPath, 'utf8'));
  const before = {
    CFBundleDisplayName: data.CFBundleDisplayName,
    CFBundleName: data.CFBundleName,
    CFBundleIdentifier: data.CFBundleIdentifier,
    CFBundleIconFile: data.CFBundleIconFile,
  };
  const wanted = {
    CFBundleDisplayName: APP_NAME,
    // Electron 用 CFBundleName 拼 helper 路径（<CFBundleName> Helper.app），
    // 而 @electron/packager 的 name 选项（EXECUTABLE_NAME）决定 helper 的实际名字。
    // 两者必须一致，否则启动时 Electron 会 LOG(FATAL) "Unable to find helper app"。
    CFBundleName: EXECUTABLE_NAME,
    CFBundleIdentifier: BUNDLE_ID,
    CFBundleIconFile: 'icon.icns',
    CFBundleShortVersionString: appPkg.version,
    CFBundleVersion: '1',
    LSMinimumSystemVersion: '11.0',
    NSHighResolutionCapable: true,
    NSHumanReadableCopyright: '© 2026 时迹',
    NSRequiresAquaSystemAppearance: false,
    // 天气栏自动定位：macOS 的 CoreLocation 弹权限前必须先在 Info.plist 里声明用途。
    NSLocationUsageDescription: '时迹会读取你的位置，仅用于在天气栏显示当地天气。',
    NSLocationWhenInUseUsageDescription: '时迹会读取你的位置，仅用于在天气栏显示当地天气。',
  };
  let changed = false;
  for (const [key, value] of Object.entries(wanted)) {
    if (data[key] !== value) {
      data[key] = value;
      changed = true;
    }
  }
  if (changed) await writeFile(plistPath, plist.build(data));
  return { before, after: data, changed, plistPath };
}

async function verifyAsar(appPath) {
  const asarPath = path.join(appPath, 'Contents', 'Resources', 'app.asar');
  if (!existsSync(asarPath)) throw new Error(`缺少 app.asar：${asarPath}`);
  let listPackage;
  try {
    ({ listPackage } = require('@electron/asar'));
  } catch {
    const asarModule = await import('@electron/asar');
    listPackage = asarModule.listPackage || asarModule.default?.listPackage;
  }
  const entries = listPackage(asarPath).map((e) => e.replace(/\\/g, '/'));
  const required = ['/main.cjs', '/preload.cjs', '/package.json', '/renderer/index.html', '/renderer/src/app.js', '/renderer/styles.css', '/assets/trayTemplate.png', '/assets/icon.icns'];
  const missing = required.filter((r) => !entries.includes(r));
  if (missing.length) throw new Error(`app.asar 缺少：${missing.join(', ')}`);
  const hasNodeModules = entries.some((e) => e.startsWith('/node_modules'));
  return { asarPath, entries, hasNodeModules, asarSize: (await stat(asarPath)).size };
}

// Electron 启动时用 CFBundleName 拼 helper 路径（<name> Helper[ (X)].app/Contents/MacOS/<name> Helper[ (X)]），
// 名字对不上会直接 LOG(FATAL) "Unable to find helper app"（SIGTRAP 崩溃）。
function verifyHelperNames(appPath, info) {
  const name = info.CFBundleName;
  const frameworksDir = path.join(appPath, 'Contents', 'Frameworks');
  const suffixes = ['', ' (Renderer)', ' (GPU)', ' (Plugin)'];
  for (const suffix of suffixes) {
    const helper = path.join(frameworksDir, `${name} Helper${suffix}.app`, 'Contents', 'MacOS', `${name} Helper${suffix}`);
    if (!existsSync(helper)) {
      throw new Error(`helper 与 CFBundleName 不一致：缺少 ${helper}`);
    }
  }
  return { name, helpers: suffixes.map((s) => `${name} Helper${s}.app`) };
}

async function packageArch(arch) {
  console.log(`\n[package] ==== darwin ${arch} (Electron ${electronVersion}) ====`);
  const out = path.join(buildDir);
  await rm(out, { recursive: true, force: true });

  const appPaths = await packager({
    dir: macDir,
    name: EXECUTABLE_NAME,
    executableName: EXECUTABLE_NAME,
    appBundleId: BUNDLE_ID,
    appVersion: appPkg.version,
    buildVersion: '1',
    platform: 'darwin',
    arch,
    electronVersion,
    out,
    overwrite: true,
    asar: true,
    // 由 Linux 交叉打包时不会嵌入摘要；同时避免后续修改 Info.plist 造成摘要不一致。
    asarIntegrityDigest: false,
    prune: false,
    icon: path.join(macDir, 'assets', 'icon.icns'),
    appCategoryType: 'public.app-category.productivity',
    extendInfo: {
      CFBundleDisplayName: APP_NAME,
      CFBundleName: EXECUTABLE_NAME,
      CFBundleIdentifier: BUNDLE_ID,
      CFBundleShortVersionString: appPkg.version,
      CFBundleVersion: '1',
      LSMinimumSystemVersion: '11.0',
      NSHighResolutionCapable: true,
      NSHumanReadableCopyright: '© 2026 时迹',
      NSRequiresAquaSystemAppearance: false,
      CFBundleIconFile: 'icon.icns',
      NSLocationUsageDescription: '时迹会读取你的位置，仅用于在天气栏显示当地天气。',
      NSLocationWhenInUseUsageDescription: '时迹会读取你的位置，仅用于在天气栏显示当地天气。',
    },
    ignore: [
      /^\/scripts/,
      /^\/README\.md$/,
      /^\/\.npmrc$/,
      /^\/\.gitignore$/,
      /^\/package-lock\.json$/,
      /^\/node_modules/,
      /^\/renderer\/\.DS_Store$/,
    ],
  });
  if (!appPaths || appPaths.length === 0) throw new Error('packager 未返回 .app 路径');
  // @electron/packager 返回的是包含 .app、LICENSE 的父目录。
  const builtApp = path.join(appPaths[0], `${EXECUTABLE_NAME}.app`);
  if (!existsSync(path.join(builtApp, 'Contents', 'Info.plist'))) {
    throw new Error(`未找到 .app：${builtApp}`);
  }
  console.log(`[package] 打包完成：${builtApp}`);

  const plistInfo = await patchPlist(builtApp);
  console.log(
    `[package] Info.plist ${plistInfo.changed ? '已校正' : '已符合要求'}：CFBundleDisplayName=${plistInfo.after.CFBundleDisplayName} CFBundleName=${plistInfo.after.CFBundleName} CFBundleIdentifier=${plistInfo.after.CFBundleIdentifier} CFBundleIconFile=${plistInfo.after.CFBundleIconFile}`
  );
  const helperInfo = verifyHelperNames(builtApp, plistInfo.after);
  console.log(`[package] helper 命名与 CFBundleName 一致：${helperInfo.helpers.join(' / ')}`);

  const iconTarget = path.join(builtApp, 'Contents', 'Resources', 'icon.icns');
  if (!existsSync(iconTarget)) {
    await cp(path.join(macDir, 'assets', 'icon.icns'), iconTarget);
    console.log('[package] 已补齐 Contents/Resources/icon.icns');
  }

  const asarInfo = await verifyAsar(builtApp);
  console.log(
    `[package] app.asar ${(asarInfo.asarSize / 1024).toFixed(1)} KiB，${asarInfo.entries.length} 个条目，node_modules=${asarInfo.hasNodeModules ? '有' : '无'}`
  );
  if (asarInfo.hasNodeModules) throw new Error('app.asar 意外包含 node_modules');

  // 移动到 release/mac/<arch>/Shiji.app 并压缩
  const archDir = path.join(releaseDir, arch);
  await rm(archDir, { recursive: true, force: true });
  await mkdir(archDir, { recursive: true });
  const finalApp = path.join(archDir, `${EXECUTABLE_NAME}.app`);
  await rename(builtApp, finalApp);

  // 打包后改写过 Info.plist 与 app.asar，Electron 原有的签名随之失效；
  // 不重新签名的话，带 quarantine 下载时 Gatekeeper 会直接判「已损坏，请移到废纸篓」。
  // 没有 Developer ID，只能做 ad-hoc 签名（identity '-'），随后再做 ad-hoc 签发证书校验。
  if (process.platform === 'darwin') {
    execFileSync('xattr', ['-cr', finalApp], { stdio: 'inherit' });
    execFileSync('codesign', ['--force', '--deep', '--sign', '-', '--timestamp=none', finalApp], { stdio: 'inherit' });
    execFileSync('codesign', ['--verify', '--deep', '--strict', finalApp], { stdio: 'inherit' });
    console.log(`[package] ${arch}: ad-hoc 签名完成并校验通过`);
  }

  const zipName = `Shiji-macOS-${arch}.zip`;
  const zipPath = path.join(releaseDir, zipName);
  await rm(zipPath, { force: true });
  execFileSync('zip', ['-qry', zipPath, `${EXECUTABLE_NAME}.app`], { cwd: archDir, stdio: 'inherit' });
  const zipSize = (await stat(zipPath)).size;
  console.log(`[package] ${arch}: ${finalApp} | ${zipPath} (${(zipSize / 1024 / 1024).toFixed(1)} MiB)`);

  // macOS 上额外生成带「时印」品牌版式的 DMG（Linux 交叉打包没有 hdiutil，跳过）。
  let dmgPath = null;
  let dmgSize = 0;
  if (process.platform === 'darwin') {
    dmgPath = path.join(releaseDir, `Shiji-macOS-${arch}.dmg`);
    await rm(dmgPath, { force: true });
    const dmg = await buildDmg({ appPath: finalApp, dmgPath });
    dmgSize = dmg.size;
    console.log(`[package] ${arch}: ${dmgPath} (${(dmgSize / 1024 / 1024).toFixed(1)} MiB)`);
  }

  return { arch, finalApp, zipPath, zipSize, dmgPath, dmgSize, asarSize: asarInfo.asarSize, plist: plistInfo.after };
}

async function main() {
  if (!existsSync(path.join(macDir, 'renderer', 'index.html'))) {
    throw new Error('缺少 mac/renderer/index.html：请先执行 npm run prepare:renderer');
  }
  if (!existsSync(path.join(macDir, 'assets', 'icon.icns'))) {
    throw new Error('缺少 mac/assets/icon.icns：请先执行 npm run icons');
  }
  const arches = parseArgs();
  await mkdir(buildDir, { recursive: true });
  const results = [];
  for (const arch of arches) {
    results.push(await packageArch(arch));
  }
  await rm(buildDir, { recursive: true, force: true });
  console.log('\n[package] 全部完成：');
  for (const r of results) {
    console.log(`  ${r.arch}: ${r.zipPath} (${(r.zipSize / 1024 / 1024).toFixed(1)} MiB)`);
    if (r.dmgPath) console.log(`  ${r.arch}: ${r.dmgPath} (${(r.dmgSize / 1024 / 1024).toFixed(1)} MiB)`);
  }
}

main().catch((err) => {
  console.error('[package] 失败：', err && err.stack ? err.stack : err);
  process.exit(1);
});
