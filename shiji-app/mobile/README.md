# 时迹 · 原生移动端（iOS SwiftUI / Android Jetpack Compose）

手机端不再复用网页渲染层，也不再使用 WebView 或 Capacitor：iOS 与 Android 各有一套原生界面与逻辑，数据格式、同步协议、AI 与天气接口和网页端、桌面端完全互通，登录同一账号即可互相同步。两端功能对齐网页版：总览（问候、天气、今日日程、预算）、日历（月/周）、项目（清单 + 甘特图 + 任务 + 项目账目；项目甘特图可导出 PNG）、账本（收支、预算、分类环形图、每日柱状；账目标签与按标签 / 日期导出报销明细表 CSV）、知识库（栏目、标签、置顶、Markdown 渲染、只读附件元数据）、AI 助手（多轮对话、非流式）、设置（主题、预算、提醒、天气地点、AI、同步账号、JSON 导入导出、恢复示例、清空数据）。

共同契约见 [`NATIVE_SPEC.md`](NATIVE_SPEC.md)（字段、校验、同步合并、颜色 token、页面功能）。

## 目录

```
mobile/
├─ NATIVE_SPEC.md                两端共同契约（字段/同步/页面/视觉）
├─ brand/                        品牌母版（图标、启动图；由根目录 npm run brand:assets 生成）
├─ ios/                          原生 iOS（SwiftUI，XcodeGen 工程）
│  ├─ project.yml                工程定义（Shiji scheme/target，iOS 16.0+，com.shiji.app，2.3.0）
│  └─ Shiji/                     Swift 源码 + Info.plist + Assets.xcassets
│     ├─ Models.swift DateUtils.swift Seed.swift     数据模型、规范化、日期、示例数据
│     ├─ Store.swift SyncClient.swift SyncEngine.swift  状态持久化、同步接口与合并
│     ├─ WeatherService.swift AIClient.swift Reminders.swift
│     ├─ RootView.swift OverviewView.swift CalendarView.swift
│     ├─ ProjectsView.swift LedgerView.swift KnowledgeView.swift
│     ├─ AssistantView.swift SettingsView.swift            助手、设置
│     ├─ EventEditorView.swift TransactionEditorView.swift
│     ├─ ProjectEditorView.swift NoteEditorView.swift     新建/编辑表单
│     ├─ MarkdownView.swift Theme.swift Components.swift Rows.swift FlowLayout.swift
└─ android/                      原生 Android（Kotlin + Jetpack Compose）
   ├─ settings.gradle.kts build.gradle.kts gradle.properties
   └─ app/
      ├─ build.gradle.kts       AGP 8.7.3、Kotlin 2.0.21、Compose BOM 2024.12.01、
      │                         minSdk 26 / compileSdk 35 / targetSdk 35，2.3.0 (10)
      └─ src/main/
         ├─ AndroidManifest.xml 网络权限、明文 HTTP、通知、底栏主题、ReminderReceiver
         ├─ res/                mipmap 图标（含自适应）、values / values-night 主题与颜色
         └─ java/com/shiji/app/
            ├─ Data.kt Seed.kt Store.kt Theme.kt       模型/规范化、示例、状态与持久化
            ├─ SyncClient.kt WeatherService.kt AiClient.kt
            ├─ Reminders.kt ReminderReceiver.kt         AlarmManager + 系统通知
            ├─ MainActivity.kt ShijiApplication.kt
            └─ ui/               OverviewScreen、CalendarScreen、ProjectsScreen、
                                 ProjectDetailScreen、LedgerScreen、KnowledgeScreen、
                                 NoteDetailScreen、AssistantScreen、SettingsScreen、
                                 QuickAddSheet、EventEditor、TransactionEditor、
                                 ProjectEditor、NoteEditor、Components、Forms、Cards、Markdown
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

要真机安装需在 Xcode 里配置 Team（或自签重签）。iOS 端最低 16.0，图标与启动背景来自 `brand/ios/` 与 `Assets.xcassets/LaunchBackground`（浅 #f7f4ee / 深 #161513），启动屏由系统 `UILaunchScreen` 生成。首次运行会在本机生成示例数据，状态保存在应用沙盒的 JSON 文件里。

### Android（需要 JDK 17 + Android SDK + Gradle）

```bash
cd mobile/android
gradle :app:assembleDebug      # 首次会下载 AGP / Kotlin / Compose 依赖（需联网）
# 产物：app/build/outputs/apk/debug/app-debug.apk
```

本机验证用（无 Android Studio）：`JDK 17` + `ANDROID_HOME`（platforms;android-35、build-tools;35.0.0、platform-tools）+ `Gradle 8.11.1`。装到设备：`adb install -r app/build/outputs/apk/debug/app-debug.apk`。应用图标与启动画面来自 `brand/android/` 生成的资源；提醒通过 AlarmManager + 系统通知（Android 13+ 首次会请求通知权限，无精确闹钟权限时自动降级为非精确），默认播放品牌提示音「落印」。状态保存在 `filesDir/state.json`。

### 远端构建（GitHub Actions）

`.github/workflows/build-apps.yml` 在推送 `main` 或 `v*` 标签时构建：Android job（JDK 17，`gradle :app:assembleDebug`，产物 `shiji-android-debug-apk`，另有 `shiji-android-build-log`）与 iOS job（XcodeGen + `xcodebuild` 未签名，打包成 `Shiji-iOS-unsigned.ipa`，产物 `shiji-ios-unsigned-ipa`，另有 `shiji-ios-build-log`），与 macOS job 一起决定是否进入 `publish` / `release`。失败时看 `build-status` 分支的 `status.json` 里的日志尾部。

## 品牌资源

品牌规范、标识几何、配色、字体与组合规则见根目录 [`brand/README.md`](../brand/README.md)，总览板见 [`docs/brand/brand-board.png`](../docs/brand/brand-board.png)。图标与启动图母版在根目录 `brand/`（`shiji-mark.svg` 等）与 `icon.svg` / `icon-maskable.svg`；`npm run brand:assets`（在 `shiji-app/` 下）改写 `mobile/brand/` 与根目录 `apple-touch-icon.png`。

两端工程里的图标文件是 `brand/` 的拷贝：iOS 的 AppIcon 单尺寸 1024 来自 `AppIcon-512@2x.png`（满版方印，系统切圆角）；Android mipmap 由 `brand/android/res/` 复制并带 adaptive icon XML（`monochrome` 层复用前景字形）。iOS 启动背景仍取 `LaunchBackground` 的亮/暗纸色，`brand/ios/Splash.imageset/` 里的 2732² 带标识启动图母版供后续系统启动图使用，当前 Xcode 工程未引用。换图标后需要重新拷入两端工程。

提醒音同样来自品牌母版 `brand/sound/shiji-reminder.wav`：iOS 副本在 `mobile/ios/Shiji/shiji-reminder.wav`（随 Bundle 打包，`UNNotificationSound(named:)` 引用）；Android 副本在 `mobile/android/app/src/main/res/raw/shiji_reminder.wav`（独立通知渠道 `shiji_reminders_chime`）。改声音后运行 `npm run sound:build` 会同时更新三端副本与波形；说明见 [`brand/sound/README.md`](../brand/sound/README.md)。Android 渠道声音创建后不可变，改音时需同步更换渠道 id。

## 已知边界

- 本机（Linux，无 Xcode）只编译验证了 Android（`assembleDebug` 成功、`lintDebug` 0 error）；iOS 代码经过静态审查但未经真实编译与真机/模拟器运行验证。
- 原生端不做笔记附件上传/下载，只保留并透传附件元数据（`files` 恒为 `{}`，与 Web 端的附件内容存储互不影响）。
- AI 为一次性请求（非流式），显示完整回复；不支持的接口会返回中文错误。
- 数据在各端本地存储里各自保存，不共享本地文件；跨端需要在设置里登录同一同步服务器账号。提醒只在应用进程存活时按 AlarmManager / 本地通知调度，无开机广播重排。
- 已删除旧的 Capacitor 外壳（`mobile/scripts/`、`capacitor.config.json`、`www/` 与相关依赖）。
