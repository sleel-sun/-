# 时迹 SHIJI

把日程、项目、账目、笔记、知识库与 AI 助手放在一起的本地优先日程应用。默认打开浏览器就能用，数据留在本机；在「设置与数据 → 账号与多端同步」里登录自托管的同步服务器后，可以在手机、电脑和浏览器之间保持一致。

五端同源：**Web / PWA**、**macOS 桌面应用**（Electron）、**iOS**（SwiftUI）、**Android**（Kotlin + Jetpack Compose）、**HarmonyOS**（ArkTS / ArkUI Stage 模型）。

![时迹总览](shiji-app/docs/screenshots/overview.png)

| 项目与甘特图 | 账本 |
| --- | --- |
| ![项目甘特图](shiji-app/docs/screenshots/projects-gantt.png) | ![账本](shiji-app/docs/screenshots/ledger.png) |

| 知识库 | AI 助手 |
| --- | --- |
| ![知识库](shiji-app/docs/screenshots/knowledge.png) | ![AI 助手](shiji-app/docs/screenshots/assistant.png) |

| 移动端总览 | 移动端甘特图 |
| --- | --- |
| ![移动端总览](shiji-app/docs/screenshots/mobile-overview.png) | ![移动端甘特图](shiji-app/docs/screenshots/mobile-projects-gantt.png) |

## 能做什么

- **总览**：今天要做什么、近 7 天支出、本月预算、分类占比、项目进度，一页看完；顶部显示当前天气与未来 5 天预报（Open-Meteo）。
- **日历**：按月 / 按周查看安排，点选日期查看当天日程与支出，点空白处直接在该日新建日程；月历与周视图显示农历、节气、节日和法定节假日「休 / 班」徽标，日面板附黄历卡（宜忌、冲煞、值神、建除、纳音、星宿、彭祖百忌、方位与胎神），五端一致。
- **项目**：周期、状态、预算、任务清单，进度自动汇总；任务可设起止日期，可在「清单 / 甘特图」之间切换，甘特图支持日 / 周刻度、状态筛选、自动排期和单项目 PNG 导出。
- **账本**：收支、分类、关联项目、标签、附件（照片 / 文档，每笔最多 8 个）、搜索与筛选，预算超支变色提醒，右侧支出构成环图；「报销明细」按日期与标签筛选并导出 UTF-8 CSV（含附件列，五端一致）。
- **日程提醒**：准时 / 提前 5、15、30 分钟 / 1 小时 / 1 天提醒；应用内弹窗（稍后提醒、标记完成、编辑）、系统通知与「落印」品牌提示音；顶栏铃铛显示未来 7 天待触发提醒；应用图标角标显示未读提醒数（Android / iOS / HarmonyOS / Web PWA / macOS Dock）。
- **知识库**：栏目与标签、搜索排序、置顶、关联项目；Markdown 编辑与预览；照片 / 文档附件存在本机 IndexedDB；标题和正文支持浏览器语音输入。
- **AI 助手**：兼容 OpenAI Chat Completions 接口，流式对话（网页 / 桌面）、引用笔记、保存回复为笔记；对话内可代办新增日程、新建项目、添加任务、完成任务、记一笔账——先给「可执行操作」卡片，确认后才写入，可整批回滚；笔记编辑器内可一键摘要、润色、起标题、生成标签、续写。接口地址与 Key 只保存在本机。
- **账号与多端同步（可选）**：自带零依赖同步服务器 `sync-server.mjs`（`/api/auth/*`、`/api/sync`、`/api/health`，兼作静态托管）。项目、日程、账目、笔记、附件与可同步设置在设备间按最后修改时间合并，删除以墓碑传播；AI API Key 与天气位置永不同步。
- **快捷操作**：悬浮「+」新建面板；`Ctrl/⌘ + K` 命令面板跳转、搜索与新建；手机端长按桌面图标快捷新建日程 / 记一笔 / 新建项目 / 新建笔记；网页版内置 PWA 可离线打开。
- **品牌与仪式感**：「时印」清岚绿方印标识贯穿网页、桌面、移动端与安装器；完成日程、勾选任务、记账时有克制的纸屑与印章反馈；「落印」提示音为 D–A–D 开放五度三音（1.55 秒），五端共用同一份 WAV。

更多细节、隐私说明、测试范围见 [`shiji-app/README.md`](shiji-app/README.md)。

## 下载

最新版本见 [Releases](https://github.com/sleel-sun/-/releases/latest)（当前 v2.10.0）：

| 文件 | 说明 |
| --- | --- |
| `shiji-android-debug.apk` | Android 原生应用（Jetpack Compose），debug 签名，versionCode 20 / 2.10.0 |
| `Shiji-iOS-unsigned.ipa` | iOS 原生应用（SwiftUI），未签名 IPA，2.10.0（build 15），真机需用 AltStore / Sideloadly / TrollStore 重签 |
| `Shiji-macOS-arm64.dmg` | macOS Apple Silicon 磁盘映像（ad-hoc 签名，「时印」品牌安装器） |
| `Shiji-macOS-x64.dmg` | macOS Intel 磁盘映像 |
| `Shiji-macOS-arm64.zip` / `Shiji-macOS-x64.zip` | macOS 直接解压版 |
| `Shiji-Harmony-unsigned.hap` | 鸿蒙原生应用（ArkTS / ArkUI Stage 模型），未签名 HAP，2.10.0（versionCode 2100000），真机安装需用 DevEco Studio 自动签名或自有证书签名后 `hdc install` |

macOS 包为 ad-hoc 签名、未公证：首次打开请右键「打开」；若提示「无法验证开发者」或「已损坏」，执行 `xattr -dr com.apple.quarantine /Applications/Shiji.app`。iOS 16.0+，Android 8.0+（minSdk 26）。

## 快速开始

需要 Node.js 18 及以上；网页版与同步服务器没有第三方运行时依赖。

```bash
git clone https://github.com/sleel-sun/-.git shiji
cd shiji/shiji-app
npm start            # 打开 http://localhost:4173/
npm test             # Node 内置测试运行器
npm run sync         # 可选：同步服务器，默认 http://0.0.0.0:8787
```

页面使用原生 ES Modules，必须通过 HTTP 访问（直接双击 `index.html` 不会加载脚本）；也可以由任意静态服务器托管 `shiji-app/`。

启用同步时，用同步服务器直接打开页面（`http://<服务器地址>:8787/`）注册账号即可同源使用；`PORT` / `SYNC_DATA_DIR` / `HOST` 可配置。通过公网访问请放在 HTTPS 反向代理或私有网络之后。数据保存位置：浏览器 `localStorage`（日程、项目、账目、笔记、设置）+ IndexedDB `shiji-files`（附件）；没有埋点。

## 平台与构建

| 平台 | 入口 | 技术 | 构建 |
| --- | --- | --- | --- |
| Web / PWA | `shiji-app/` | 原生 ES Modules、零依赖 Node 静态服务器 | `npm start` |
| macOS 桌面 + 菜单栏 | `shiji-app/mac/` | Electron 45.8.2（`com.shiji.app`） | `cd mac && npm install && npm run package:mac`（Linux 交叉打包只出 zip）；`npm run verify` |
| iOS | `shiji-app/mobile/ios/` | SwiftUI + XcodeGen（iOS 16.0+） | `xcodegen generate` 后 Xcode 构建；widget 扩展 `ShijiWidget`（`com.shiji.app.widget`） |
| Android | `shiji-app/mobile/android/` | Kotlin 2.0 + Jetpack Compose（minSdk 26 / compileSdk 35） | `gradle :app:assembleDebug`（JDK 17 + Android SDK 35），含 4×2 桌面组件 `ShijiWidgetProvider` |
| HarmonyOS | `shiji-app/mobile/harmony/` | ArkTS / ArkUI Stage 模型（HarmonyOS NEXT，compatibleSdkVersion 5.0.0(12) / targetSdkVersion 6.1.1(24)） | `hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=release --no-daemon`（Command Line Tools 6.1.1.280 + JDK 21），产物 `entry-default-unsigned.hap` |

远端构建由 [`.github/workflows/build-apps.yml`](.github/workflows/build-apps.yml) 负责：推送到 `main` 或 tag `v*` 时构建四端产物（Android / iOS / macOS / HarmonyOS），tag 构建成功后创建 GitHub Release 并上传 APK / IPA / DMG / HAP，结论写入 `build-status`、`release-status` 分支；产物也同步到 `build-artifacts` 分支。手机端是独立原生客户端，通过同一套同步接口与网页端、桌面端互通。

## 目录

```text
.
├─ shiji-app/                  应用主体
│  ├─ src/                     前端源码（状态、模型、AI、同步、天气、导出……）
│  ├─ tests/                   单测（模型、同步、AI、品牌、声音、DMG 等）
│  ├─ brand/                   「时印」品牌母版、字标、声音规范与总览板
│  ├─ docs/                    截图、品牌渲染图
│  ├─ mac/                     Electron 外壳、菜单栏插件、DMG 打包脚本
│  ├─ mobile/                  iOS（SwiftUI）、Android（Compose）与 HarmonyOS（ArkTS）原生工程
│  ├─ scripts/                 品牌资产、提示音、DMG 盘面生成脚本
│  ├─ sync-server.mjs          零依赖同步服务器
│  └─ release/                 macOS 打包产物与发布说明
├─ .github/workflows/          四端构建、发布与状态报告
└─ README.md
```

## 文档

- [功能全览、同步、隐私、测试清单、目录与已知边界](shiji-app/README.md)
- [原生移动端构建与工程结构](shiji-app/mobile/README.md)、[移动端共同契约 NATIVE_SPEC](shiji-app/mobile/NATIVE_SPEC.md)、[鸿蒙端架构](shiji-app/mobile/harmony/ARCHITECTURE.md)
- [macOS 外壳、菜单栏、签名与 Gatekeeper](shiji-app/mac/README.md)
- [品牌规范「时印」](shiji-app/brand/README.md)、[提示音「落印」](shiji-app/brand/sound/README.md)

## 已知边界

- 同步是可选自托管功能：没有官方托管服务器，没有找回密码 / 修改密码、邮箱验证或多人协作；合并是整库记录级（同一条记录按最后修改时间取较新一方，删除以墓碑传播），不是字段级合并。
- 提醒在应用运行时生效（网页需保持页面打开，桌面外壳菜单栏常驻）；应用完全退出后不会触发。
- 重复日程、账单导入尚未实现；任务清单只挂在项目上。
- 知识库附件只存在当前浏览器的 IndexedDB，换浏览器 / 设备需用导出备份迁移。
- AI 助手需要能访问你填写的接口地址；原生手机端为一次性完整返回，不支持流式输出与中途停止。
- 金额按人民币格式显示（CNY）；天气来自 Open-Meteo 公共接口，断网时只显示缓存。
- 手机端数据保存在设备本地，与网页版、桌面版不共享本地数据，需要跨端时登录同一同步账号。

## 许可证

[MIT](LICENSE) © 2026 sleel-sun
