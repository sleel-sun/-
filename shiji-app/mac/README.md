# 时迹 macOS 桌面端

时迹的 Electron 外壳与菜单栏插件（托盘）。与网页版共用同一份渲染层，打包时把根目录的静态文件复制进 `app.asar/renderer/`，完全离线运行。

## 产物

| 文件 | 说明 |
| --- | --- |
| `../release/mac/Shiji-macOS-arm64.zip` | Apple Silicon（M 系列），约 115 MiB（压缩包） |
| `../release/mac/Shiji-macOS-x64.zip` | Intel Mac，约 119 MiB（压缩包） |
| `../release/mac/Shiji-macOS-arm64.dmg` | Apple Silicon 磁盘映像（仅在 macOS 上打包时生成） |
| `../release/mac/Shiji-macOS-x64.dmg` | Intel 磁盘映像（仅在 macOS 上打包时生成） |
| `../release/mac/arm64/Shiji.app` | 未压缩 bundle（arm64） |
| `../release/mac/x64/Shiji.app` | 未压缩 bundle（x64） |

- Electron 45.8.2，ad-hoc 签名（identity `-`），bundle id `com.shiji.app`，版本 2.10.0。
- zip 根目录就是 `Shiji.app`，拖进「应用程序」即可；dmg 内含 `Shiji.app` 与 `Applications` 快捷方式，打开后拖入即可（UDZO 压缩、卷名「时迹」；盘面背景与卷图标按「时印」品牌母版生成，见 `mac/dmg/`）。
- 首次打开：Finder 右键 `Shiji.app` → 打开 → 再点「打开」，或终端执行 `xattr -dr com.apple.quarantine "/Applications/Shiji.app"`。

## 架构

```
shiji-app/
├── index.html / styles.css / src/ / icon.svg   （根渲染层，由另一条线负责，只读使用）
├── mac/
│   ├── main.cjs            主进程：协议、窗口、托盘、菜单、单实例、命令
│   ├── preload.cjs         contextBridge 桥：window.ShijiDesktop
│   ├── scripts/            prepare-renderer / build-icons / package / verify
│   ├── assets/             icon.icns、icon.png、trayTemplate(@2x).png、tray.png
│   ├── renderer/           构建时复制出的渲染层副本（勿手改）
│   └── package.json
└── release/mac/            产物
```

**加载方式**：主进程注册自定义协议 `app://shiji/`（standard + secure + supportFetchAPI），直接从 `app.asar/renderer/` 读文件，不需要任何本地 HTTP 服务器或外网。默认地址是 `app://shiji/index.html?shell=desktop`，手机预览切到 `?shell=phone`。origin 固定，`localStorage` 跨启动持久（数据目录 `~/Library/Application Support/时迹`）。

**窗口**：1280×860，最小 960×680；macOS 使用 `titleBarStyle: hiddenInset`、`trafficLightPosition {18, 20}`、`vibrancy: 'under-window'`（`visualEffectState: 'active'`），背景透明。vibrancy 只在渲染层让页面背景透明时可见；渲染层不透明时就是普通窗口。桌面工作台 1280×860，手机预览固定 393×852 且不可缩放。

**安全**：`contextIsolation: true`、`nodeIntegration: false`、`sandbox: true`；页面只能通过 preload 暴露的 `window.ShijiDesktop` 与主进程通信。打包后默认禁用 DevTools（`SHIJI_DEVTOOLS=1` 可打开）。

**渲染层桥**（`window.ShijiDesktop`）：

- `isDesktop: true`、`platform`（`'darwin'` 等）
- `onCommand(cb)` → `cb('new-event' | 'new-transaction')`，返回取消订阅函数
- `getInfo()` → `Promise<{ shell, version, platform, isPackaged }>`
- 兼容写法：`window.addEventListener('shiji:command', (e) => e.detail.command)`。两种写法二选一，同时用会各收到一次。

**命令链路**：托盘/应用菜单 → 主进程 `sendCommand()` → `webContents.send('shiji:command')` → preload → 渲染层。页面尚未加载完时先入队；切换模式导航时第一条命令走 URL `?command=` 作为回落，其余在 `did-finish-load` 后走 IPC。渲染层对 `new-event`（新建日程）、`new-transaction`（记一笔）的处理属于渲染层约定，见根目录渲染层文档。

## 菜单栏 / 托盘行为

- 托盘图标用模板图（`trayTemplate.png` / `@2x`），自动适配深浅色菜单栏；非 macOS 用 `tray.png`。
- 左键点托盘：显示/隐藏切换。右键菜单：`显示/隐藏窗口`、`新建日程`、`记一笔`、`手机预览 (393×852)`（单选）、`桌面工作台 (1280×860)`（单选）、`退出 时迹`。
- 点窗口关闭按钮**不退出**：隐藏窗口并隐藏 Dock 图标；再从托盘/菜单显示时恢复 Dock。真正退出走托盘「退出 时迹」、`⌘Q` 或应用菜单。
- 「新建日程」「记一笔」：若窗口隐藏会先显示并聚焦（必要时切回桌面工作台），再发命令。
- 单实例锁：重复启动只会唤起已有窗口。
- 应用菜单快捷键：`⌘N` 新建日程、`⇧⌘N` 记一笔、`⌘1` 桌面工作台、`⌘2` 手机预览、`⌘0` 显示主窗口。
- 窗口位置尺寸保存到 `~/Library/Application Support/时迹/window-state.json`（仅桌面模式）。

## 开发

```bash
cd shiji-app/mac
npm install                   # .npmrc 已配 npmmirror 与 electron 镜像
npm run prepare:renderer      # 把根目录渲染层复制到 mac/renderer
npm start                     # electron .，桌面模式
npm run start:phone           # 以 ?shell=phone 启动
npm run smoke                 # 无显示环境（Linux + xvfb）冒烟测试
```

根目录渲染层改动后需要重新 `npm run prepare:renderer`（`package:*` 会自动执行）。
如果 `npm install` 后 `node_modules/electron/dist` 缺失（部分网络/镜像环境会跳过安装脚本）：

```bash
ELECTRON_MIRROR=https://npmmirror.com/mirrors/electron/ node node_modules/electron/install.js
```

重做图标（需要 Playwright + Chromium，本机在 `/tmp/shiji-test` 下）：

```bash
npm run icons
```

## 构建

```bash
npm run package:mac          # arm64 + x64 → ../release/mac/Shiji-macOS-<arch>.zip、Shiji-macOS-<arch>.dmg（仅 macOS 宿主）与 ../release/mac/<arch>/Shiji.app
npm run package:arm64
npm run package:x64
npm run package:mac:host     # 仅 macOS：按本机架构打包
npm run verify               # 校验 renderer 一致性、asar 内容、Info.plist、图标、Mach-O 架构、zip 完整性，以及 macOS 上的 dmg（hdiutil verify）
```

- 在 Linux 上交叉打包可行：`@electron/packager` 从 npmmirror 下载 darwin Electron zip，`--asar` 打包，不签名；但 Linux 没有 `hdiutil`，只会生成 zip，dmg 需在 macOS 上打包（CI 的 `macos-latest` 会生成）。dmg 由 `mac/scripts/dmg.mjs` 生成：`hdiutil create` 先建可读写映像，挂载后写入品牌背景、卷图标与 Finder 图标布局，再 `hdiutil convert` 为 UDZO；支持回退为普通 DMG，不破坏 `Shiji.app`。
- 打包后由 `scripts/package.mjs` 用 `plist` 库校正 `Info.plist`：`CFBundleDisplayName` 为 `时迹`，`CFBundleName` 必须与 packager 的 `name` 一致（`Shiji`，Electron 用它定位 `Shiji Helper.app` 等 helper，写成 `时迹` 会 `LOG(FATAL) Unable to find helper app` 启动崩溃），`CFBundleIdentifier` 为 `com.shiji.app`、`CFBundleIconFile` 为 `icon.icns` 等，并兜底复制 `icon.icns` 到 `Contents/Resources/`；打包与 `verify.mjs` 都会检查 helper 命名一致性。
- `asarIntegrityDigest: false`（仅 macOS 宿主打包时生效），因为打包后改了 Info.plist，避免 asar 完整性摘要不一致。
- 产物中 `app.asar` 只含 `main.cjs`、`preload.cjs`、`package.json`、`renderer/`、`assets/`，不含 `node_modules`（仅 `plist` 是生产依赖，运行时不需要，被有意裁剪）。

## 签名与公证（ad-hoc 签名，无 Developer ID）

产物在 macOS 上打包时、改写过 `Info.plist` 与 `app.asar` 之后会用 `codesign --force --deep --sign -` 重新做一次 ad-hoc 签名（`verify.mjs` 会校验 `Signature=adhoc` 且 `codesign --verify --deep --strict` 通过）。没有 Apple Developer ID，也未公证；从浏览器下载后 Gatekeeper 会提示「无法验证开发者」，走右键「打开」或终端移除隔离属性即可：

```bash
xattr -dr com.apple.quarantine "/Applications/Shiji.app"
open "/Applications/Shiji.app"
```

> 之前 v1.1.0 的产物没有这步重签名，下载后会被 Gatekeeper 判成「已损坏，请移到废纸篓」；v1.1.1 起已修复。遇到旧包同样可以用上面那条 `xattr` 命令打开。

正式分发需要 Developer ID（在 Mac 上执行）：

```bash
codesign --force --deep --options runtime --sign "Developer ID Application: <TEAM>" --timestamp Shiji.app
ditto -c -k --keepParent Shiji.app Shiji-macOS-arm64.zip
xcrun notarytool submit Shiji-macOS-arm64.zip --keychain-profile <PROFILE> --wait
xcrun stapler staple Shiji.app
```

当前未配置 hardened runtime entitlements，也未接入自动公证。

## 已知限制

- 在 Linux 上用 xvfb 对同源代码跑过 Electron 冒烟测试，但**没有在真实 Mac 上启动过**产物；首次上机如遇问题，先看 `Console.app` 里 `[shiji]` 前缀的日志。
- vibrancy 需要渲染层自己让背景透明（例如针对 `?shell=desktop` 或 `window.ShijiDesktop.isDesktop` 设置透明背景）；渲染层目前尚未接入 `shell=phone`、`shell=desktop` 与 `onCommand`（由渲染层那条线补）。
- 自签 / ad-hoc 签名下，系统“定位”“通知”等权限不会持久化，也未启用。
- 未启用自动更新（离线优先，无更新源）。
