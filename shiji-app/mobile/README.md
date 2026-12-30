# 时迹 · 原生移动端（iOS SwiftUI / Android Jetpack Compose / HarmonyOS ArkTS）

手机端不再复用网页渲染层，也不再使用 WebView 或 Capacitor：iOS、Android 与 HarmonyOS 各有一套原生界面与逻辑，数据格式、同步协议、AI 与天气接口和网页端、桌面端完全互通，登录同一账号即可互相同步。三端功能对齐网页版：总览（问候、天气、今日安排与即将到来（含项目待办）、预算）、日历（月 / 周；农历、节气、节日、节假日休 / 班徽标与黄历卡；当日安排含项目待办）、项目（清单 + 甘特图 + 任务 + 项目账目；新建任务默认按项目周期建议起止日期，带日期的任务会自动进入总览与日历的当天安排并显示为「待办」，可勾选完成、点开编辑；项目甘特图可导出 PNG）、账本（收支、预算、分类环形图、每日柱状；账目标签与按标签 / 日期导出报销明细表 CSV，报销明细含账目附件文件名列）、知识库（栏目、标签、置顶、Markdown 渲染、只读附件元数据）、AI 助手（多轮对话、操作卡片确认后新增日程 / 项目 / 任务 / 记账、引用笔记、工作区概览、存为笔记）与笔记 AI 动作（摘要 / 润色 / 起标题 / 标签 / 续写，需手动应用）、设置（外观、预算、提醒、天气地点、AI、同步账号、JSON 导入导出、恢复示例、清空数据）。

共同契约见 [`NATIVE_SPEC.md`](NATIVE_SPEC.md)（字段、校验、同步合并、颜色 token、页面功能）；鸿蒙端另有 [`harmony/ARCHITECTURE.md`](harmony/ARCHITECTURE.md) 记录 ArkTS / ArkUI 工程结构与逐页映射。

## 目录

```
mobile/
├─ NATIVE_SPEC.md                两端共同契约（字段/同步/页面/视觉）
├─ brand/                        品牌母版（图标、启动图；由根目录 npm run brand:assets 生成）
├─ harmony/                      HarmonyOS 原生（ArkTS / ArkUI Stage 模型，com.shiji.app 2.10.0）
│  ├─ ARCHITECTURE.md            工程结构、页面映射与构建说明
│  ├─ AppScope/                  app.json5 与全局图标
│  └─ entry/src/main/
│     ├─ module.json5            权限（网络 / 通知 / 定位）与 Ability 声明
│     ├─ resources/rawfile/      lunar_data.json 与 shiji-reminder.wav（与其它端同源）
│     └─ ets/
│        ├─ entryability/        EntryAbility（Stage 入口、窗口与状态栏）
│        ├─ pages/Index.ets      根页面与导航容器
│        ├─ common/              Components.ets（Icon / Card / FormField 等）、Theme.ets、Nav.ets
│        ├─ core/                Models / Store / Seed / Lunar / Weather / AiClient / Sync /
│        │                       Reminders / ProjectGeo / Gantt / 导出与 CSV
│        └─ views/               Overview / Calendar / Projects / ProjectDetail / Ledger /
│                                Reimbursement / Knowledge / NoteDetail / Assistant /
│                                Settings 与各编辑页
├─ ios/                          原生 iOS（SwiftUI，XcodeGen 工程）
│  ├─ project.yml                工程定义（Shiji + ShijiWidget 两个 target，iOS 16.0+，com.shiji.app，2.10.0）
│  ├─ Shared/WidgetSnapshot.swift    App Group 共享快照（组件展示用，App 与扩展都编译）
│  ├─ ShijiWidget/               WidgetKit 桌面组件（ShijiWidget.swift / Info.plist / entitlements）
│  └─ Shiji/                     Swift 源码 + Info.plist + Assets.xcassets
│     ├─ WidgetBridge.swift          状态变更后写快照并刷新组件时间线
│     ├─ Models.swift DateUtils.swift Seed.swift     数据模型、规范化、日期、示例数据
│     ├─ Store.swift SyncClient.swift SyncEngine.swift  状态持久化、同步接口与合并
│     ├─ WeatherService.swift AIClient.swift Reminders.swift
│     ├─ RootView.swift OverviewView.swift CalendarView.swift
│     ├─ ProjectsView.swift LedgerView.swift KnowledgeView.swift
│     ├─ AssistantView.swift SettingsView.swift            助手、设置
│     ├─ EventEditorView.swift TransactionEditorView.swift
│     ├─ ProjectEditorView.swift NoteEditorView.swift     新建/编辑表单
│     ├─ Lunar.swift LunarData.json LunarViews.swift      农历/节气/节假日/黄历引擎与卡片
│     ├─ MarkdownView.swift Theme.swift Components.swift Rows.swift FlowLayout.swift
└─ android/                      原生 Android（Kotlin + Jetpack Compose）
   ├─ settings.gradle.kts build.gradle.kts gradle.properties
   └─ app/
      ├─ build.gradle.kts       AGP 8.7.3、Kotlin 2.0.21、Compose BOM 2024.12.01、
      │                         minSdk 26 / compileSdk 35 / targetSdk 35，2.10.0 (20)
      └─ src/main/
         ├─ AndroidManifest.xml 网络权限、明文 HTTP、通知、底栏主题、ReminderReceiver
         ├─ res/                mipmap 图标（含自适应）、values / values-night 主题与颜色
         └─ java/com/shiji/app/
            ├─ Data.kt Seed.kt Store.kt Theme.kt       模型/规范化、示例、状态与持久化
            ├─ Lunar.kt                                农历/节气/节假日/黄历引擎
            ├─ SyncClient.kt WeatherService.kt AiClient.kt
            ├─ Reminders.kt ReminderReceiver.kt         AlarmManager + 系统通知
            ├─ MainActivity.kt ShijiApplication.kt
            ├─ ShijiWidget.kt                          桌面组件 AppWidgetProvider + 渲染
            └─ ui/               OverviewScreen、CalendarScreen、ProjectsScreen、
                                 ProjectDetailScreen、LedgerScreen、KnowledgeScreen、
                                 NoteDetailScreen、AssistantScreen、SettingsScreen、
                                 QuickAddSheet、EventEditor、TransactionEditor、
                                 ProjectEditor、NoteEditor、Components、Forms、Cards、Markdown、
                                 LunarCard（黄历卡片）
```

## 构建

### iOS（需要 macOS + Xcode）

```bash
cd mobile/ios
brew install xcodegen          # 只需一次
xcodegen generate              # 由 project.yml 生成 Shiji.xcodeproj
open Shiji.xcodeproj           # 选择 Team / 模拟器或真机后运行（⌘R）
```

命令行无签名构建（与 CI 相同）：

```bash
xcodebuild -project Shiji.xcodeproj -scheme Shiji -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

一条命令完成同样流程并打成未签名 IPA（校验 `Shiji.app` 与 `ShijiWidget.appex` 的 bundle id / 可执行文件后 zip `Payload`，默认输出到仓库根 `Shiji-iOS-unsigned.ipa`，可用 `OUT_IPA=...` 改路径）：

```bash
cd mobile/ios
./build-ipa.sh
```

要真机安装需在 Xcode 里配置 Team（或自签重签）。iOS 端最低 16.0，图标与启动背景来自 `brand/ios/` 与 `Assets.xcassets/LaunchBackground`（浅色 #f6f9f7），启动屏由系统 `UILaunchScreen` 生成。首次运行会在本机生成示例数据，状态保存在应用沙盒的 JSON 文件里。

### Android（需要 JDK 17 + Android SDK + Gradle）

```bash
cd mobile/android
gradle :app:assembleDebug      # 首次会下载 AGP / Kotlin / Compose 依赖（需联网）
# 产物：app/build/outputs/apk/debug/app-debug.apk
```

本机验证用（无 Android Studio）：`JDK 17` + `ANDROID_HOME`（platforms;android-35、build-tools;35.0.0、platform-tools）+ `Gradle 8.11.1`。装到设备：`adb install -r app/build/outputs/apk/debug/app-debug.apk`。应用图标与启动画面来自 `brand/android/` 生成的资源；提醒通过 AlarmManager + 系统通知（Android 13+ 首次会请求通知权限，无精确闹钟权限时自动降级为非精确），默认播放品牌提示音「落印」。状态保存在 `filesDir/state.json`。

### HarmonyOS（需要 Command Line Tools 6.1.1.280 + JDK 21）

```bash
cd mobile/harmony
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=release --no-daemon
# 产物：entry/build/default/outputs/default/entry-default-unsigned.hap
```

本机验证（Linux，无 DevEco Studio）：解压 Command Line Tools 后设置 `DEVECO_SDK_HOME` 指向其中的 `sdk` 目录、`DEVECO_NODE_HOME` 指向其自带 `tool/node`，`hvigorw` 在 `command-line-tools/bin/` 下；本项目 `dependencies` 为空，`ohpm install --all` 可跳过。产物为未签名 HAP：真机安装需在 DevEco Studio 里自动签名，或用自有证书经 `hap-sign-tool` 签名后 `hdc install`。应用图标由 `brand/` 母版渲染（`AppScope/resources/base/media/app_icon.png` 与 `entry/src/main/resources/base/media/`），提醒音与农历数据放在 `entry/src/main/resources/rawfile/`（`npm run sound:build` 与农历数据脚本会同步更新）；状态保存在应用沙盒 `filesDir/state.json`，提醒用 `@kit.NotificationKit` 发布通知，仅在应用进程存活（前台）时按 `setTimeout` 准点触发、回到前台时补发，不注册系统后台定时任务。工程结构、页面映射与实现取舍见 [`harmony/ARCHITECTURE.md`](harmony/ARCHITECTURE.md)。

### 远端构建（GitHub Actions）

`.github/workflows/build-apps.yml` 在推送 `main` 或 `v*` 标签时构建：Android job（JDK 17，`gradle :app:assembleDebug`，产物 `shiji-android-debug-apk`，另有 `shiji-android-build-log`）、iOS job（XcodeGen + `xcodebuild` 未签名，打包成 `Shiji-iOS-unsigned.ipa`，产物 `shiji-ios-unsigned-ipa`，另有 `shiji-ios-build-log`）、macOS job 与 HarmonyOS job（JDK 21 + `ErBWs/setup-ohos@v2` version 6.1.1.280，`ohpm install --all` + `hvigorw assembleHap` 未签名，产物 `shiji-harmony-hap` → `Shiji-Harmony-unsigned.hap`，另有 `shiji-harmony-build-log`），四个 job 一起决定是否进入 `publish` / `release`。失败时看 `build-status` 分支的 `status.json` 里的日志尾部。

## 桌面组件（时迹 · 今日）

主屏小组件展示：今日日期与星期、今天未完成日程（时间 + 标题，已完成划线）、本月预算余额与进度条、进行中项目数 / 待办任务数。

- iOS：`ShijiWidget` 扩展（WidgetKit，`kind = "ShijiToday"`），支持 `systemSmall` / `systemMedium` / `systemLarge` 三种尺寸。App 通过 `WidgetBridge.publish(_:)` 把 `WidgetSnapshot` 写入 App Group `group.com.shiji.app`（键 `shiji.widget.snapshot.v1`）并调用 `WidgetCenter.shared.reloadAllTimelines()`；时间线每 30 分钟刷新一次并预排未来 7 天的零点条目。主 App 与扩展都需开启 App Group（`Shiji/Shiji.entitlements`、`ShijiWidget/ShijiWidget.entitlements`）；iOS 16 走旧式 `.background`，iOS 17+ 走 `containerBackground`。
- Android：`ShijiWidgetProvider`（`res/xml/shiji_widget_info.xml`，4×2，可拉高到 4 行日程），数据直接从 `AppStore` 内存状态计算；`AppStore.update` / `applyCloudState` 落盘后与进程启动时调用 `ShijiWidgets.update` 刷新，`onAppWidgetOptionsChanged` 负责尺寸变化的行数切换。布局 `res/layout/widget_shiji.xml`，配色跟随 `values/` 与 `values-night/` 的 `widget_*` token。点击组件打开 `MainActivity`。

## 品牌资源

品牌规范、标识几何、配色、字体与组合规则见根目录 [`brand/README.md`](../brand/README.md)，总览板见 [`docs/brand/brand-board.png`](../docs/brand/brand-board.png)。图标与启动图母版在根目录 `brand/`（`shiji-mark.svg` 等）与 `icon.svg` / `icon-maskable.svg`；`npm run brand:assets`（在 `shiji-app/` 下）改写 `mobile/brand/` 与根目录 `apple-touch-icon.png`。

两端工程里的图标文件是 `brand/` 的拷贝：iOS 的 AppIcon 单尺寸 1024 来自 `AppIcon-512@2x.png`（满版方印，系统切圆角）；Android mipmap 由 `brand/android/res/` 复制并带 adaptive icon XML（`monochrome` 层复用前景字形）。iOS 启动背景仍取 `LaunchBackground` 的亮/暗纸色，`brand/ios/Splash.imageset/` 里的 2732² 带标识启动图母版供后续系统启动图使用，当前 Xcode 工程未引用。换图标后需要重新拷入两端工程。

提醒音同样来自品牌母版 `brand/sound/shiji-reminder.wav`：iOS 副本在 `mobile/ios/Shiji/shiji-reminder.wav`（随 Bundle 打包，`UNNotificationSound(named:)` 引用）；Android 副本在 `mobile/android/app/src/main/res/raw/shiji_reminder.wav`（独立通知渠道 `shiji_reminders_chime`）。改声音后运行 `npm run sound:build` 会同时更新三端副本与波形；说明见 [`brand/sound/README.md`](../brand/sound/README.md)。Android 渠道声音创建后不可变，改音时需同步更换渠道 id；鸿蒙端副本在 `mobile/harmony/entry/src/main/resources/rawfile/shiji-reminder.wav`。

## 已知边界

- 本机（Linux，无 Xcode / JDK）不直接编译移动端；iOS 与 Android 代码由 GitHub Actions 的 Build Apps 工作流编译，桌面组件未在真机 / 模拟器上放置验证（无界面环境）。HarmonyOS 端已在本机用 Command Line Tools 6.1.1.280 实测 `assembleHap` 通过（产物 `entry-default-unsigned.hap`，约 1.6 MB），未在真机 / 模拟器上安装运行。
- 桌面组件需要 iOS 主 App 与 `ShijiWidget` 扩展使用同一签名 Team 并开启 App Group；CI 的未签名构建只编译不签 entitlements。
- iOS 端账目附件：记一笔 / 编辑账目页可「添加照片」（PhotosUI `PhotosPicker`，图片转 JPEG 后保存）或「添加文件」（`fileImporter`，可选与 Web 端 `ATTACHMENT_ACCEPT` 对应的图片 / PDF / Office / 文本等，最多 8 个、单个不超过 10 MB），附件文件按 `<id>/<安全文件名>` 存在 `Application Support/Shiji/attachments/`，支持缩略图与 Quick Look 预览，账本列表显示回形针与数量；保存时清理被移除且不再被引用的文件，取消或未保存退出时清理本次新增文件；同步时先 GET 云端 `files`、再 POST 合并并上传云端缺少的附件，随后下载被引用但本机没有的附件（`files` 字段格式与 Web 端一致，单文件 dataURL 载荷同 Web）；JSON 备份导出 / 导入包含附件文件内容。Android / HarmonyOS 原生端仍只保留并透传账目附件元数据（`files` 恒为 `{}`），笔记附件在原生端同样只透传；从 Web 端或 iOS 同步来的账目附件文件名会出现在各端导出的报销明细 CSV「附件」列。
- AI 为一次性请求（非流式），显示完整回复；不支持的接口会返回中文错误。助手回复中的「可执行操作」会以卡片列出，点「确认执行」才写入，点「忽略」不写入；笔记 AI 结果不会自动覆盖原文，需点「应用」并保存。
- 数据在各端本地存储里各自保存，不共享本地文件；跨端需要在设置里登录同一同步服务器账号。提醒只在应用进程存活时按 AlarmManager / 本地通知调度，无开机广播重排。
- 已删除旧的 Capacitor 外壳（`mobile/scripts/`、`capacitor.config.json`、`www/` 与相关依赖）。
