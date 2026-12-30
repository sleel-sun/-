// 生成带「时印」品牌版式的 macOS DMG 安装程序（仅 macOS 上可用，依赖 hdiutil / sips / osascript / SetFile）。
//
// 流程：
//   1. hdiutil 把 stage（Shiji.app + Applications 链接）打成可读写 UDRW 镜像并挂载
//   2. 写入 .background/background.png（2x 图按 144 dpi 存放，Retina 上按 660×420 点绘制）与 .VolumeIcon.icns
//   3. Finder AppleScript 设图标视图、窗口 bounds、图标尺寸、背景图与两个图标位置 —— 偶发超时，重试 3 次；
//      无 Finder 自动化（CI）时改用 mac/scripts/write-dsstore.py（ds_store + mac_alias）程序化写 .DS_Store
//   4. hdiutil detach 后 convert 成 UDZO
// Finder 自动化失败时回退为普通 DMG（无背景/无布局，安装仍可用），不阻断发布。

import { execFileSync } from 'node:child_process';
import { mkdtemp, mkdir, copyFile, cp, readdir, readlink, rm, stat, symlink } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const macDir = path.resolve(here, '..');
const assetsDir = path.join(macDir, 'dmg');
const iconPath = path.join(macDir, 'assets', 'icon.icns');
const dsstoreWriter = path.join(macDir, 'scripts', 'write-dsstore.py');

// 版式常量：与 mac/dmg/background.html 里的位置一一对应（图标中心 y=210，左右中心 168 / 492）。
export const DMG_BRAND = {
  volumeName: '时迹',
  appName: 'Shiji.app',
  applicationsName: 'Applications',
  window: { x: 280, y: 180, width: 660, height: 420 },
  iconSize: 128,
  textSize: 13,
  backgroundFolder: '.background',
  backgroundFile: 'background.png',
  volumeIcon: '.VolumeIcon.icns',
  positions: { app: { x: 168, y: 210 }, applications: { x: 492, y: 210 } },
};

// Finder 布局脚本（纯函数，便于单测）。HFS 路径 ".background:background.png" 相对卷根。
export function dmgLayoutScript(brand = DMG_BRAND) {
  const w = brand.window;
  const bounds = `{${w.x}, ${w.y}, ${w.x + w.width}, ${w.y + w.height}}`;
  return `tell application "Finder"
  with timeout of 180 seconds
    tell disk "${brand.volumeName}"
      open
      delay 1
      tell container window
        set current view to icon view
        set toolbar visible to false
        set statusbar visible to false
        set bounds to ${bounds}
      end tell
      set opts to the icon view options of container window
      tell opts
        set icon size to ${brand.iconSize}
        set text size to ${brand.textSize}
        set arrangement to not arranged
        set background picture to file "${brand.backgroundFolder}:${brand.backgroundFile}"
      end tell
      set position of item "${brand.appName}" of container window to {${brand.positions.app.x}, ${brand.positions.app.y}}
      set position of item "${brand.applicationsName}" of container window to {${brand.positions.applications.x}, ${brand.positions.applications.y}}
      update without registering applications
      delay 2
      close
      open
      delay 1
      tell container window
        set bounds to ${bounds}
      end tell
      close
      delay 1
    end tell
  end timeout
end tell`;
}

function runCmd(cmd, args, { capture = false, timeout } = {}) {
  return execFileSync(cmd, args, { stdio: capture ? 'pipe' : 'inherit', timeout });
}

function firstErrorLine(error) {
  const text = String((error && error.stderr) || (error && error.message) || error);
  return text.split('\n').find((line) => line.trim()) || text;
}

// 准备 Finder 背景图：把 2x 图标记为 144 dpi 存成 .background/background.png，Retina 屏上按 660×420 点绘制；
// sips 不可用或失败时退回 1x 图。
async function prepareBackground({ run, log, bg1x, bg2x, dest }) {
  try {
    run('sips', ['-s', 'dpiWidth', '144', '-s', 'dpiHeight', '144', bg2x, '--out', dest], { capture: true });
    return '2x@144dpi';
  } catch {
    await copyFile(bg1x, dest);
    log('[dmg] sips 处理 2x 背景失败，退回 1x 背景');
    return '1x';
  }
}

// 设置卷图标：需要 SetFile（Xcode 命令行工具）；优先 xcrun 定位，失败再试 PATH 里的 SetFile。
function applyVolumeIcon({ run, mountDir }) {
  const iconDest = path.join(mountDir, DMG_BRAND.volumeIcon);
  const tries = [
    ['xcrun', ['SetFile']],
    ['SetFile', []],
  ];
  for (const [cmd, prefix] of tries) {
    try {
      run(cmd, [...prefix, '-c', 'icnC', iconDest], { capture: true });
      run(cmd, [...prefix, '-a', 'C', mountDir], { capture: true });
      return true;
    } catch {
      // try next
    }
  }
  return false;
}

// 列出目录树中的所有绝对路径符号链接（相对链接随 bundle 迁移仍然有效）。
export async function findAbsoluteSymlinks(root) {
  const found = [];
  async function walk(dir) {
    let entries;
    try {
      entries = await readdir(dir, { withFileTypes: true });
    } catch {
      return;
    }
    for (const entry of entries) {
      const p = path.join(dir, entry.name);
      if (entry.isSymbolicLink()) {
        const target = await readlink(p);
        if (path.isAbsolute(target)) found.push(`${path.relative(root, p)} -> ${target}`);
      } else if (entry.isDirectory()) {
        await walk(p);
      }
    }
  }
  await walk(root);
  return found;
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// CI 上连续两次挂载同名卷（「时迹」）时，第二次 detach 常报 Resource busy
// （Spotlight / Finder 仍在读卷）。重试几次，最后再用 -force 兜底；
// 若 hdiutil 明确说卷已经不在（not mounted / No such file），也视为卸载完成。
async function detachVolume({ run, log, mountDir, retryDelayMs = 3000 }) {
  let lastError;
  const alreadyGone = (text) => /not mounted|not currently mounted|no such file|no such device|not mounted/i.test(text);
  for (let attempt = 1; attempt <= 4; attempt += 1) {
    try {
      run('hdiutil', ['detach', mountDir], { capture: true, timeout: 120000 });
      return;
    } catch (error) {
      lastError = error;
      const detail = firstErrorLine(error);
      if (alreadyGone(detail)) {
        log(`[dmg] hdiutil detach 提示卷已不在（${detail}），继续后续步骤`);
        return;
      }
      log(`[dmg] hdiutil detach 第 ${attempt} 次失败（${detail}）${attempt < 4 ? '，稍后重试…' : '，改用 -force 强制卸载'}`);
      if (attempt < 4) await sleep(retryDelayMs * attempt);
    }
  }
  try {
    run('hdiutil', ['detach', mountDir, '-force'], { capture: true, timeout: 120000 });
  } catch (error) {
    const detail = firstErrorLine(error);
    if (alreadyGone(detail)) return;
    throw lastError || error;
  }
}

// hdiutil create -srcfolder 在 CI runner 上偶发 "Resource busy"（Spotlight / diskimages-helper 占用），
// 先重试几次；仍失败就退回「建空白 UDRW 镜像 → attach → ditto 拷入 stage → detach」的等价路径。
async function createReadWriteImage({ run, log, stageDir, rwPath, mountDir, retryDelayMs = 3000 }) {
  let lastError;
  for (let attempt = 1; attempt <= 4; attempt += 1) {
    try {
      await rm(rwPath, { force: true });
      run('hdiutil', ['create', '-volname', DMG_BRAND.volumeName, '-srcfolder', stageDir, '-ov', '-format', 'UDRW', '-fs', 'HFS+', rwPath], {
        capture: true,
        timeout: 300000,
      });
      return 'srcfolder';
    } catch (error) {
      lastError = error;
      log(`[dmg] hdiutil create 第 ${attempt} 次失败（${firstErrorLine(error)}）${attempt < 4 ? '，稍后重试…' : '，改用空白镜像拷贝'}`);
      if (attempt < 4) await sleep(retryDelayMs * attempt);
    }
  }
  await rm(rwPath, { force: true });
  try {
    run('hdiutil', ['create', '-size', '900m', '-fs', 'HFS+', '-volname', DMG_BRAND.volumeName, '-ov', '-format', 'UDRW', rwPath], {
      capture: true,
      timeout: 300000,
    });
    run('hdiutil', ['attach', rwPath, '-mountpoint', mountDir, '-noverify', '-noautoopen'], { capture: true, timeout: 120000 });
    try {
      run('ditto', [stageDir, mountDir], { capture: true, timeout: 300000 });
    } finally {
      run('hdiutil', ['detach', mountDir, '-force'], { capture: true, timeout: 120000 });
    }
  } catch (error) {
    throw lastError || error;
  }
  return 'blank';
}

// 把挂载卷里生成的布局文件复制回 stage，供 convert 失败时用 srcfolder 直接打包。
async function copyLayoutIntoStage({ mountDir, stageDir }) {
  const entries = ['.DS_Store', '.VolumeIcon.icns', DMG_BRAND.backgroundFolder];
  for (const name of entries) {
    const source = path.join(mountDir, name);
    if (!existsSync(source)) continue;
    const target = path.join(stageDir, name);
    await rm(target, { recursive: true, force: true });
    await cp(source, target, { recursive: true });
  }
}

// 在 CI 上 detach 后立刻 convert 偶发 "Resource temporarily unavailable"（卷刚卸载、
// 镜像句柄还没释放）。重试几次；仍失败就退回 hdiutil create -srcfolder（布局文件已复制回 stage）。
async function convertToDmg({ run, log, rwPath, mountDir, stageDir, dmgPath, retryDelayMs = 3000 }) {
  let lastError;
  for (let attempt = 1; attempt <= 4; attempt += 1) {
    try {
      await rm(dmgPath, { force: true });
      run('hdiutil', ['convert', rwPath, '-format', 'UDZO', '-imagekey', 'zlib-level=9', '-ov', '-o', dmgPath], {
        capture: true,
        timeout: 300000,
      });
      return 'convert';
    } catch (error) {
      lastError = error;
      log(`[dmg] hdiutil convert 第 ${attempt} 次失败（${firstErrorLine(error)}）${attempt < 4 ? '，稍后重试…' : '，改用 srcfolder 直接打包'}`);
      if (attempt < 4) {
        try {
          run('hdiutil', ['detach', mountDir, '-force'], { capture: true, timeout: 120000 });
        } catch {
          // ignore
        }
        await sleep(retryDelayMs * attempt);
      }
    }
  }
  await copyLayoutIntoStage({ mountDir, stageDir });
  for (let attempt = 1; attempt <= 4; attempt += 1) {
    try {
      await rm(dmgPath, { force: true });
      run(
        'hdiutil',
        ['create', '-srcfolder', stageDir, '-format', 'UDZO', '-volname', DMG_BRAND.volumeName, '-fs', 'HFS+', '-ov', '-o', dmgPath],
        { capture: true, timeout: 300000 }
      );
      log('[dmg] 已改用 hdiutil create -srcfolder 直接生成压缩 DMG');
      return 'srcfolder';
    } catch (error) {
      lastError = error;
      log(`[dmg] hdiutil create（UDZO）第 ${attempt} 次失败（${firstErrorLine(error)}）${attempt < 4 ? '，稍后重试…' : ''}`);
      if (attempt < 4) await sleep(retryDelayMs * attempt);
    }
  }
  throw lastError;
}

export async function buildDmg({
  appPath,
  dmgPath,
  log = console.log,
  run = runCmd,
  platform = process.platform,
  assetsDir: assets = assetsDir,
  iconPath: icon = iconPath,
  retries = 3,
  python = 'python3',
  createRetryDelayMs = 3000,
  detachRetryDelayMs = 3000,
  convertRetryDelayMs = 3000,
} = {}) {
  if (platform !== 'darwin') throw new Error('DMG 只能在 macOS 上构建（Linux 交叉打包只产出 zip）');
  if (!appPath || !dmgPath) throw new Error('buildDmg 需要 appPath 与 dmgPath');
  const bg1x = path.join(assets, 'background.png');
  const bg2x = path.join(assets, 'background@2x.png');
  if (!existsSync(bg1x) || !existsSync(bg2x)) {
    throw new Error('缺少 mac/dmg/background*.png：请先执行 npm run dmg:background');
  }
  if (!existsSync(icon)) throw new Error('缺少 mac/assets/icon.icns：请先执行 npm run icons');

  const work = await mkdtemp(path.join(os.tmpdir(), 'shiji-dmg-'));
  const stageDir = path.join(work, 'stage');
  const mountDir = path.join(work, 'mnt');
  const rwPath = path.join(work, 'shiji-rw.dmg');
  let mounted = false;
  try {
    await mkdir(stageDir, { recursive: true });
    await mkdir(mountDir, { recursive: true });
    // verbatimSymlinks 必须为 true：Node 的 fs.cp 默认（false）会把符号链接改写成指向源树的绝对路径，
    // 而源树在用户机器上不存在，DMG 里的 Electron Framework 链接就会悬空、启动即 dyld 崩溃。
    await cp(appPath, path.join(stageDir, DMG_BRAND.appName), {
      recursive: true,
      preserveTimestamps: true,
      verbatimSymlinks: true,
    });
    const absoluteLinks = await findAbsoluteSymlinks(path.join(stageDir, DMG_BRAND.appName));
    if (absoluteLinks.length) {
      throw new Error(`stage 中的 app 含绝对符号链接（DMG 内会悬空）：${absoluteLinks.slice(0, 5).join(', ')}`);
    }
    await symlink('/Applications', path.join(stageDir, DMG_BRAND.applicationsName));

    const imageMode = await createReadWriteImage({ run, log, stageDir, rwPath, mountDir, retryDelayMs: createRetryDelayMs });
    if (imageMode === 'blank') log('[dmg] 已用空白镜像 + ditto 拷贝生成可读写镜像');
    run('hdiutil', ['attach', rwPath, '-mountpoint', mountDir, '-noverify', '-noautoopen']);
    mounted = true;

    // 1) 背景图
    const bgDir = path.join(mountDir, DMG_BRAND.backgroundFolder);
    await mkdir(bgDir, { recursive: true });
    const backgroundPath = path.join(bgDir, DMG_BRAND.backgroundFile);
    const background = await prepareBackground({ run, log, bg1x, bg2x, dest: backgroundPath });

    // 2) 卷图标
    await copyFile(icon, path.join(mountDir, DMG_BRAND.volumeIcon));
    const volumeIcon = applyVolumeIcon({ run, mountDir });
    if (!volumeIcon) log('[dmg] 未能设置卷图标标志（SetFile 不可用），继续生成 DMG');

    // 3) Finder 布局：成功判据 = 退出码 0 且 .DS_Store 真的写到卷根。
    //    CI 的 macOS runner 常没有 Finder 自动化权限，osascript 写不出 .DS_Store，
    //    所以失败后走程序化兜底（ds_store + mac_alias，不依赖 Finder）。
    const dsstoreFile = path.join(mountDir, '.DS_Store');
    const script = dmgLayoutScript(DMG_BRAND);
    let layout = false;
    for (let attempt = 1; attempt <= retries && !layout; attempt += 1) {
      try {
        run('osascript', ['-e', script], { capture: true, timeout: 240000 });
        if (existsSync(dsstoreFile)) layout = true;
      } catch (error) {
        if (attempt === retries) log(`[dmg] Finder 自动化不可用（${firstErrorLine(error)}）`);
      }
      if (!layout && attempt < retries) log(`[dmg] Finder 布局第 ${attempt} 次未生效，重试…`);
    }
    if (!layout) {
      const config = {
        mountDir,
        backgroundPath,
        appName: DMG_BRAND.appName,
        applicationsName: DMG_BRAND.applicationsName,
        positions: DMG_BRAND.positions,
        window: DMG_BRAND.window,
        iconSize: DMG_BRAND.iconSize,
        textSize: DMG_BRAND.textSize,
      };
      try {
        run(python, [dsstoreWriter, JSON.stringify(config)], { capture: true, timeout: 60000 });
        if (existsSync(dsstoreFile)) {
          layout = true;
          log('[dmg] 窗口布局改为程序化写入 .DS_Store（不依赖 Finder）');
        }
      } catch (error) {
        log(`[dmg] 程序化写入 .DS_Store 失败（${firstErrorLine(error)}）`);
      }
    }
    if (!layout) log('[dmg] 布局全部未生效：回退为普通 DMG（无窗口背景与图标位置，安装仍可用）');

    await detachVolume({ run, log, mountDir, retryDelayMs: detachRetryDelayMs });
    mounted = false;

    // 4) 压缩
    await convertToDmg({
      run,
      log,
      rwPath,
      mountDir,
      stageDir,
      dmgPath,
      retryDelayMs: convertRetryDelayMs,
    });
    const size = (await stat(dmgPath)).size;
    log(
      `[dmg] ${dmgPath} (${(size / 1024 / 1024).toFixed(1)} MiB) · 背景 ${background} · 卷图标 ${volumeIcon ? '已设' : '未设'} · 窗口布局 ${layout ? '已写入' : '未写入'}`
    );
    return { dmgPath, size, background, volumeIcon, layout };
  } finally {
    if (mounted) {
      try {
        run('hdiutil', ['detach', mountDir, '-force']);
      } catch {
        // ignore
      }
    }
    await rm(work, { recursive: true, force: true });
  }
}
