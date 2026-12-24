#!/usr/bin/env node
// 把根目录的静态渲染层复制到 mac/renderer，供 Electron 打包使用。
// 只读根目录文件，不修改它们。
import { cp, mkdir, rm, stat, readdir } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const macDir = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const rootDir = path.resolve(macDir, '..');
const outDir = path.join(macDir, 'renderer');

// 渲染层白名单：根目录里只有这些属于离线渲染器。
const ENTRIES = [
  'index.html',
  'styles.css',
  'icon.svg',
  'icon-maskable.svg',
  'apple-touch-icon.png',
  'manifest.webmanifest',
  'sw.js',
  'src',
  'assets',
];

async function walk(dir) {
  let files = 0;
  let bytes = 0;
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    const p = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      const sub = await walk(p);
      files += sub.files;
      bytes += sub.bytes;
    } else {
      files += 1;
      bytes += (await stat(p)).size;
    }
  }
  return { files, bytes };
}

async function main() {
  for (const entry of ENTRIES) {
    if (!existsSync(path.join(rootDir, entry))) {
      throw new Error(`渲染层缺少入口：${path.join(rootDir, entry)}`);
    }
  }
  await rm(outDir, { recursive: true, force: true });
  await mkdir(outDir, { recursive: true });
  for (const entry of ENTRIES) {
    await cp(path.join(rootDir, entry), path.join(outDir, entry), { recursive: true });
  }
  const { files, bytes } = await walk(outDir);
  console.log(`[prepare:renderer] 已复制 ${ENTRIES.length} 个入口，共 ${files} 个文件 / ${(bytes / 1024).toFixed(1)} KiB -> ${path.relative(rootDir, outDir)}/`);
}

main().catch((err) => {
  console.error('[prepare:renderer] 失败：', err.message);
  process.exit(1);
});
