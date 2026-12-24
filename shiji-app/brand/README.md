# 时迹品牌识别 · 时印

> 把日子过成自己的样子。

![时迹品牌识别总览](../docs/brand/brand-board.png)

可编辑总览板：[brand-board.html](brand-board.html)（字体已内嵌，直接用浏览器打开；改完后以 1920×1500 截图覆盖 `docs/brand/brand-board.png`，或在 `shiji-app/` 下运行 `npm run brand:board`）。

## 为什么是「时印」

旧标识用“时钟 + 四向刻度”解释产品，清楚，但任何时间管理工具都可以用它。时迹的不同不在“管理时间”，而在“留下自己的痕迹”：一条日程、一次记账、一篇笔记，都是日子落下的印。

新标识从汉字「时」本身生长出来，做成一方印记：**左「日」右「寸」，横平竖直；「寸」的末点换成朱砂，像笔尖落下，也像日历上圈出的那一天。** 它同时装下秩序与记录，16px 仍能认出。

## 标识

### 形与点

- **「日」**：一个窄长、略收的框，中间一横。它既是「时」的左半边，也是日历页、账本栏与项目清单的共同祖先。
- **「寸」**：一横、一竖钩，控制住右半边的重心；竖钩的收笔与右下留白让字形有手写的气口。
- **朱砂点**：`(397, 320)`、半径 `34`。它是「寸」的末点，也是整个品牌唯一允许的动势。位置比字面正中略低、略偏右，故意不端端正正。
- **方印**：圆角矩形（`rx 168`）把字包起来，像一个印面。它不模拟时钟，也不模拟 App 图标底板；它就是这枚标记的外轮廓。

一点朱砂只出现一次。字标里的「迹」旁、开屏、图标、组合都沿用这一点，不额外添红。

### 构形参数

| 项目 | 数值 |
| --- | --- |
| 画布 | `512 × 512` |
| 印面圆角 | `rx 168`（约 33%） |
| 笔宽 | `38`，圆头、圆角连接 |
| 日字框 | `x 101 / y 134 / w 126 / h 244 / rx 33` |
| 日字中横 | `M101 256h126` |
| 寸字横 | `M279 170h112` |
| 寸字竖钩 | `M335 116v254c0 22-16 34-42 30l-24-4` |
| 朱砂点 | `cx 397 / cy 320 / r 34` |

母版是 `shiji-mark.svg`；`icon.svg` 与它逐字节一致。任何修改先改母版，再同步 `icon.svg` / `icon-maskable.svg`。

### 字标

- 中文标准字为「时迹」，**Noto Serif SC SemiBold（600）**，字距约 `+6%`；单独字标在「迹」的右下方缀一颗朱砂点，与图形标识呼应。
- 字标和组合母版（`shiji-wordmark*.svg` / `shiji-logo*.svg`）均已转曲，不依赖本机字体。
- 产品界面只内嵌「时」「迹」两个字的 1.3 KB 子集（`assets/fonts/shiji-serif-600.woff2`）；完整字库只在制作总览板时使用，不随应用发布。

### 组合与留白

| 组合 | 母版 | 说明 |
| --- | --- | --- |
| 横向（亮底） | `shiji-logo.svg` | 首选。方印 172 + 138px 衬线字标，`540 × 232` |
| 横向（暗底） | `shiji-logo-dark.svg` | 方印仍为品牌绿，字标换宣纸白 |
| 单色 | `shiji-logo-mono.svg` | 用当前文字颜色镂空，适合单色印刷与压印 |
| 堆叠 | `shiji-logo-stacked.svg` | 方印在上、字标在下，`400 × 400`，留给开屏、封面与前言 |
| 独立字标 | `shiji-wordmark.svg` / `shiji-wordmark-dot.svg` | 不带图形，可用于正文标题与落款 |
| 独立字形 | `shiji-glyph.svg` | 透明底墨色字形，用于印刷或需要自定底色的场景 |

- 横向组合优先；宽度小于 `160px` 时改用方印，不硬塞字标。
- 堆叠组合最小宽度 `96px`，不放进导航、顶栏或按钮。
- 四周留白不小于方印边长的 `1/8`；16–24px 小尺寸至少留 `2px`，且不要叠加外框。
- 方印最小 `16px`；`16px` 下只保留「日、寸、点」三处识别，不再加字。

## 色彩

| 名称 | 色值 | 角色 | 用法 |
| --- | --- | --- | --- |
| 松墨绿 | `#1D5648` | 主色 · 印面 | 图标底、主操作、进度、品牌字标强调 |
| 松墨绿深 | `#17453A` | 深色阶 | 开屏渐变、悬停与按压的暗部 |
| 宣纸白 | `#FDFBF7` | 反白 · 留白 | 印面字形、深色底上的字标 |
| 朱砂 | `#E26043` | 落点 · 强调 | 标识圆点、提醒、超支、关键小面积提示 |
| 墨 | `#1F1B16` | 字标 · 正文 | 纸白底上的字标与正文 |

- 主色是松墨绿，不是黑；纸白不是纯白。两者构成安静的底。
- 朱砂不参与大面积铺色，不作正文颜色；它在标识里只负责“落下”的那一下。
- 对比度（计算值）：纸白 on 松墨绿 `8.2:1`；朱砂 on 松墨绿 `2.4:1`、on 纸白 `3.4:1`、on 墨 `4.9:1`。因此朱砂只做装饰点和提醒色，不承载需要阅读的文字；正文与按钮文字回到墨或纸白。

## 字体

| 场景 | 字体 | 规格 |
| --- | --- | --- |
| 品牌字标、开屏字标 | Noto Serif SC SemiBold（600） | 字距 `+6%`；大标题可按版面调整到 `+8%` |
| 界面、正文、按钮、数字 | Noto Sans SC / 系统中文字体 | `400 / 500 / 700` |
| 西文与字母标记 | 系统无衬线或等宽 | `SHIJI` 全大写，字距约 `+0.2em` |

衬线只用于品牌名与开屏，其余界面、数字与说明一律回到无衬线。衬线是仪式感，不是日常；不要给任何词都加朱砂点。

## 应用规范

### 网页与桌面网页

- 侧栏品牌：`36px` 方印 + 22px 衬线「时迹」，圆角 `33%`，绿色与纸白固定在亮/暗主题下都不变；`brandMark()` 在 `src/icons.js`，同步用于侧栏和移动顶栏（`32px`）。
- 开屏：`86px` 方印（圆角 28、品牌绿渐变），**方印先至，朱砂点后落**，再出现 18px 衬线「时迹」；`660ms` 后开始淡出（`340ms`）。`prefers-reduced-motion` 下跳过等待。
- 浏览器标签页与 PWA：`icon.svg`（圆角方印）与 `icon-maskable.svg`（满版、字形缩至 85% 以留安全区）；`manifest.webmanifest` 的 `theme_color` 为 `#1d5648`。

### iOS

- AppIcon：`1024 × 1024` 满版方印，**不要自己预切圆角**，由系统蒙版完成；母版 `mobile/brand/ios/AppIcon.appiconset/AppIcon-512@2x.png`，工程内是同一文件的拷贝。
- 启动与过渡：系统 `UILaunchScreen` 只铺 `LaunchBackground` 颜色（亮 `#F7F4EE` / 暗 `#161513`）；`mobile/brand/ios/Splash.imageset/` 保留 2732² 亮/暗带标识的启动图母版，供后续系统启动图使用，当前 Xcode 工程未引用。

### Android

- 自适应图标：`108dp` 前景层只放字形与朱砂点，背景色 `#1d5648`；字形整体按 `0.145` 缩放，保留圆形/水滴形蒙版的安全区。
- 旧版图标与圆形图标：`ic_launcher.png` 为圆角方印，`ic_launcher_round.png` 为圆形容器内缩 `0.92` 的字形。
- Android 13+ 主题图标使用 `monochrome` 层（复用前景字形），在 `mipmap-anydpi-v26/ic_launcher.xml` 与 `ic_launcher_round.xml` 中已声明。
- 启动背景：亮 `#F7F4EE` / 暗 `#161513`，与网页开屏同一组纸色。

### macOS

- 应用图标：`1024` 画布上的 `824` 圆角方印，带柔和投影；`mac/assets/icon.icns` 与 `icon.png` 是打包用的产物。
- 菜单栏：`trayTemplate.png` / `trayTemplate@2x.png` 使用单色黑字形 + 黑点，紧视图 `viewBox="64 80 384 352"` 让 16px 仍读得出「日、寸、点」；`tray.png` 是彩色备用。
- 安装器盘面（时印）：`mac/dmg/background.html` 是 660×420 的窗口模板，宣纸底上放横向时印字标与标语，一条细箭头指向 Applications，右下角一枚 4.5% 墨色的「时」作为水印；渲染成 1x / 2x 两张 PNG 后由 `mac/scripts/dmg.mjs` 写进 DMG，卷图标复用 `icon.icns`。

### 开屏与品牌板

- 开屏的顺序是固定的：方印 → 朱砂点落定 → 字标。不要反过来先出字、或让红点与方印同时出现。
- 品牌总览板 `docs/brand/brand-board.png` 为 1920×1500；它是规范与排版的共同来源。修改 `brand/brand-board.html` 后重新生成，不要手工修图。

## 声音 · 落印

- 品牌提醒音名为「落印」，1.55 秒：0.00 秒印面先落下（D3 闷响），0.10 / 0.29 / 0.49 秒依次浮起 D5「时」、A5「迹」、D6「点」，D–A–D 开放五度没有三度，不站大调或小调；D7 余辉收在朱砂点后。
- 母版是三端共用的 44.1 kHz / 16-bit / mono WAV：`brand/sound/shiji-reminder.wav`（−16 LUFS，峰值 0.62）；网页、iOS、Android 各自引用同一份文件的副本，**不要**在某一端单独换音效。
- 网页用 Web Audio 播放同一份 WAV（`src/reminder-sound.js`），首次手势解锁、到点只响一次；系统通知保持静音，避免与品牌音叠响。iOS 用 `UNNotificationSound(named: "shiji-reminder.wav")`；Android 用独立渠道 `shiji_reminders_chime` + `R.raw.shiji_reminder`，改声音时必须换渠道 id。
- 只用于提醒与设置里的「试听」；不用于成功、完成、点击或开屏。没有第三方采样，全部由 `scripts/build-reminder-sound.mjs` 合成。
- 声音品牌卡 `docs/brand/sound-card.png`（1600×960）与规范全文见 [`brand/sound/README.md`](sound/README.md)；改 `brand/sound.html` 后重新生成，不要手工修图。

## 边界

- 不旋转、不倾斜、不拉伸、不重新排字。
- 不改变朱砂点的位置、大小与颜色，不把点移出印面。
- 不给标识加描边、外发光、投影或渐变底；开屏的柔光只属于开屏容器，不属于标识本身。
- 不把方印压在低对比底图上；深色底用暗底组合，单色场景用 mono 母版。
- 不用朱砂写正文、做按钮底色或大面积铺色。
- 不把标识裁进圆形以外的奇怪形状；圆形头像用 `shiji-mark-round.svg`。
- 不在标识旁边叠加手写体、贴纸、第二颗点或任何“让它更显眼”的装饰。

## 资产清单

| 路径 | 内容 |
| --- | --- |
| `brand/shiji-mark.svg` | 方印主母版（= 根目录 `icon.svg`） |
| `brand/shiji-mark-maskable.svg` | 满版安全区母版（= 根目录 `icon-maskable.svg`） |
| `brand/shiji-mark-round.svg` | 圆形头像母版 |
| `brand/shiji-mark-mono.svg` | 单色方印（当前文字颜色镂空） |
| `brand/shiji-glyph.svg` | 独立字形（透明底） |
| `brand/shiji-logo.svg` / `-dark.svg` / `-mono.svg` / `-stacked.svg` | 四种组合 |
| `brand/shiji-wordmark.svg` / `-dot.svg` | 独立字标 |
| `brand/brand-board.html` | 可编辑品牌总览板（内嵌完整字库子集） |
| `docs/brand/brand-board.png` | 品牌总览板渲染图（1920×1500） |
| `brand/sound/shiji-reminder.wav` | 品牌提醒音「落印」母版（1.55s，44.1kHz/16-bit mono） |
| `brand/sound/shiji-reminder-wave*.svg` | 纸面 / 深绿试听卡用波形图（由声音生成） |
| `brand/sound.html` | 可试听、可编辑的声音品牌卡（1600×960） |
| `docs/brand/sound-card.png` | 声音品牌卡渲染图（1600×960） |
| `brand/sound/README.md` | 声音规范：时间线、参数、三端播放与使用边界 |
| `assets/fonts/shiji-serif-600.woff2` | 界面用「时迹」两字子集；`OFL.txt` 为授权 |
| `assets/sounds/shiji-reminder.wav` | 网页 / 桌面网页播放副本（与母版同字节） |
| `apple-touch-icon.png` | iOS 添加到主屏（180） |
| `mobile/brand/` | iOS AppIcon 与启动图母版、Android mipmap / values / adaptive 资源 |
| `mac/assets/` | macOS `icon.icns`、`icon.png` 与菜单栏托盘图 |
| `mac/dmg/` | 安装器盘面模板 `background.html` 与渲染图 `background.png` / `background@2x.png` |

各平台工程里的图标是 `mobile/brand/` 与 `mac/assets/` 的拷贝；重新生成后要同步回工程（`mobile/ios/Shiji/Assets.xcassets/`、`mobile/android/app/src/main/res/`、`mac/`）。原生启动图母版在 `mobile/brand/ios/Splash.imageset/`，当前 iOS 工程用系统启动背景色，不引用图片。

## 再生成与校验

```bash
cd shiji-app

# 网页/PWA + iOS/Android 图标与开屏图（需要 Playwright 与 Chromium）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:assets

# macOS icns / 菜单栏托盘
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:mac

# 安装器盘面背景（输出 mac/dmg/background.png 与 @2x）
PLAYWRIGHT_MODULE=/path/to/playwright npm run dmg:background

# 品牌总览板 PNG（读取 brand/brand-board.html）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:board

# 声音品牌卡 PNG（读取 brand/sound.html）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:sound

# 重新合成「落印」并同步三端 WAV 副本与波形
npm run sound:build

# 模型与品牌一致性回归
npm test
```

代码入口：`styles.css` 的 `@font-face` 与 `--brand-*` tokens；`src/icons.js` 的 `brandMark()`；`index.html` 的 preload 与 boot-critical 开屏；`sw.js` 预缓存字体与 WAV；`scripts/build-brand-assets.mjs`、`mac/scripts/build-icons.mjs`、`scripts/build-brand-board.mjs`、`scripts/build-reminder-sound.mjs`、`scripts/build-sound-card.mjs`；声音播放见 `src/reminder-sound.js` 与 `src/app.js` 的 `playReminderChime()`。字体文件同时被 macOS 打包白名单（`mac/scripts/prepare-renderer.mjs`）、`mac/scripts/verify.mjs` 与同步服务器静态托管（`sync-server.mjs`）收录；改字体或声音路径时这几处与 `sw.js` 要一起改。

品牌母版只保存在 `brand/` 与 `icon.svg` / `icon-maskable.svg`；不要从原生工程里的 PNG 反推母版，也不要直接在 PNG 上改字。
