#!/usr/bin/env node
// 把 shiji-app 根目录的静态 Web 应用复制到 mobile/www，供 Capacitor 打包。
// 仅使用 Node 标准库；可重复执行，每次完整重建 www，不会删除 mobile 下的源码/配置。

import {
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  readdirSync,
  rmSync,
  statSync,
} from 'node:fs';
import { basename, dirname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const mobileDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const appRoot = resolve(mobileDir, '..');
const wwwDir = join(mobileDir, 'www');

// 根目录下不进入 www 的条目：桌面壳、移动壳自身、发布物、依赖、测试、文档、包管理文件与开发服务器。
const EXCLUDED_TOP = new Set([
  'mac',
  'mobile',
  'release',
  'node_modules',
  'scripts',
  'tests',
  'docs',
  '.git',
  '.github',
  '.DS_Store',
  'README.md',
  'package.json',
  'package-lock.json',
  'pnpm-lock.yaml',
  'yarn.lock',
  'server.mjs',
  'sync-server.mjs',
  'sync-data',
]);

// 递归复制时跳过任意层级的噪声目录/文件。
const EXCLUDED_NESTED = new Set(['node_modules', '.git', '.DS_Store']);

const REQUIRED = ['index.html', 'styles.css', 'src/app.js'];

function assertSafeTarget() {
  if (
    basename(wwwDir) !== 'www' ||
    !wwwDir.startsWith(mobileDir + sep) ||
    wwwDir.split(sep).includes('..')
  ) {
    throw new Error(`refuse to clean unexpected directory: ${wwwDir}`);
  }
}

function shouldSkipNested(srcPath) {
  const name = basename(srcPath);
  return EXCLUDED_NESTED.has(name) || name.endsWith('.test.mjs');
}

function copyPath(src, dest) {
  cpSync(src, dest, {
    recursive: true,
    dereference: true,
    errorOnExist: false,
    force: true,
    filter: (p) => p === src || !shouldSkipNested(p),
  });
}

function walkSize(dir) {
  let bytes = 0;
  let files = 0;
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    const st = lstatSync(p);
    if (st.isDirectory()) {
      const sub = walkSize(p);
      bytes += sub.bytes;
      files += sub.files;
    } else {
      bytes += st.size;
      files += 1;
    }
  }
  return { bytes, files };
}

function main() {
  assertSafeTarget();
  if (!existsSync(appRoot) || !statSync(appRoot).isDirectory()) {
    throw new Error(`app root not found: ${appRoot}`);
  }

  // 重建 www（只清理生成的 www，不触碰 mobile 其它文件）。
  rmSync(wwwDir, { recursive: true, force: true });
  mkdirSync(wwwDir, { recursive: true });

  const copied = [];
  const skipped = [];
  const warnings = [];

  for (const entry of readdirSync(appRoot, { withFileTypes: true })) {
    const name = entry.name;
    const src = join(appRoot, name);
    const dest = join(wwwDir, name);

    if (EXCLUDED_TOP.has(name)) {
      skipped.push(name);
      continue;
    }
    if (name === 'fonts' && !entry.isDirectory()) {
      // fonts 若存在应为目录；异常形态跳过并提示。
      warnings.push(`fonts is not a directory, skipped: ${src}`);
      continue;
    }
    try {
      copyPath(src, dest);
      copied.push(entry.isDirectory() ? `${name}/` : name);
    } catch (err) {
      warnings.push(`copy failed: ${name} (${err.message})`);
    }
  }

  // 可选路径（如 fonts/、docs/screenshots/ 或根应用后续新增的 assets/）不存在时静默跳过：
  // 目录遍历天然只复制当前存在的条目，新增资源下次执行会自动进入 www。

  const missing = REQUIRED.filter((rel) => !existsSync(join(wwwDir, rel)));
  const { files, bytes } = walkSize(wwwDir);

  console.log(`[prepare:www] root: ${appRoot}`);
  console.log(`[prepare:www] out : ${wwwDir}`);
  console.log(`[prepare:www] copied: ${copied.join(', ') || '(none)'}`);
  console.log(`[prepare:www] skipped: ${skipped.join(', ') || '(none)'}`);
  console.log(
    `[prepare:www] total: ${files} files, ${(bytes / 1024).toFixed(1)} KiB`,
  );
  for (const w of warnings) console.warn(`[prepare:www] warn: ${w}`);

  if (missing.length > 0) {
    console.error(`[prepare:www] missing required app files: ${missing.join(', ')}`);
    process.exitCode = 1;
    return;
  }
  console.log('[prepare:www] required files present: index.html, styles.css, src/app.js');
}

try {
  main();
} catch (err) {
  console.error(`[prepare:www] failed: ${err.message}`);
  process.exitCode = 1;
}
