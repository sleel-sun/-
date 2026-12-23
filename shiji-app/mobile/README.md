# 时迹 · 移动端外壳（Capacitor）

把 `shiji-app` 根目录的静态 Web 应用原样装进 Capacitor 原生壳，产出 iOS / Android 安装包。界面与逻辑只有一份，仍在根目录维护；`mobile/` 只负责复制、同步与原生打包配置。

## 架构

```
shiji-app/                     ← 唯一源码（index.html / styles.css / src/ / icon.svg / manifest.webmanifest / sw.js）
  └─ mobile/
       ├─ scripts/prepare-www.mjs   把根目录静态资源复制到 www
       ├─ www/                      生成物，Capacitor 的 webDir（每次重建，勿手改）
       ├─ capacitor.config.json     appId=com.shiji.app，appName=时迹，webDir=www
       ├─ package.json              脚本 + @capacitor/{core,cli,ios,android} 9.2.0
       └─ ios/  android/            由 npx cap add 生成（已 .gitignore，未随仓库提交）
```

- `prepare:www` 遍历 `shiji-app/` 根目录，复制所有静态资源（核心文件、`src/**`、`icon.svg`、`icon-maskable.svg`、`apple-touch-icon.png`、`manifest.webmanifest`、`sw.js`，以及存在的 `fonts/` 和以后新增的任何资源），跳过 `mac/`、`mobile/`、`release/`、`node_modules/`、`scripts/`、`tests/`、`docs/`、`README.md`、`package*.json`、`server.mjs`、锁文件与 `.git`。缺失的可选路径静默跳过；`index.html`、`styles.css`、`src/app.js` 任一缺失会以非零码退出。
- 每次执行先完整重建 `www/`，再复制；不会删除 `mobile/` 下的配置、脚本、`node_modules` 或已生成的原生工程。

## 环境

- Node.js ≥ 24（本机 24.24.0；`@capacitor/cli@9.2.0` 要求 `>=24.0.0`）
- `mobile/.npmrc` 已将 registry 指向 `https://registry.npmmirror.com`
- 首次使用：`cd shiji-app/mobile && npm install`

## 日常流程（在 `shiji-app/mobile` 下执行）

根目录改动后：

```bash
npm run prepare:www     # 只重建 www（纯 Node 标准库）
npm run sync            # prepare:www + npx cap sync（同步到已添加的 ios / android 工程）
```

根目录新增静态资源无需改脚本，会被自动复制。不要直接改 `www/`，下次 `prepare:www` 会覆盖。

图标与启动图与网页同源：`icon.svg`（圆角）和 `icon-maskable.svg` 是母版，根目录 `npm run brand:assets` 会重新生成 PWA 图标、iOS AppIcon / Splash（亮/暗各三张 2732²）与 Android 各密度 mipmap，输出到受跟踪的 `mobile/brand/`（因为 `ios/`、`android/` 是 `cap add` 现生成、不入库的）。`patch:ios` / `patch:android`（`scripts/patch-brand-assets.mjs`）在每次 `cap add` / `cap sync` 后把 `mobile/brand/` 复制进原生工程：iOS 换 AppIcon 与 Splash.imageset；Android 换 mipmap、写启动底色、把 `AppTheme.NoActionBarLaunch` 改成 `Theme.SplashScreen`（纸色底 + `@mipmap/ic_launcher`）、在 `MainActivity` 里 `SplashScreen.installSplashScreen(this)`、删掉模板默认的蓝色 X 启动位图，并把 `versionName` / `versionCode` 写成根 `package.json` 的版本。iOS 开屏用纸色/暗色环境光 + 居中时钟玻璃方印 + 「时迹」；Android 亮/暗启动底色在 `values/colors.xml` 与 `values-night/colors.xml`。

## iOS（需要 macOS + Xcode）

前置：macOS、Xcode（含 Command Line Tools），如 CLI 要求 CocoaPods 则安装（`brew install cocoapods` 或 `sudo gem install cocoapods`）。Linux 上无法执行 `add:ios` 或编译。

```bash
cd shiji-app/mobile
npm install
npm run add:ios          # = prepare:www + npx cap add ios + patch:ios
npm run build:ios        # = prepare:www + cap sync ios + patch:ios + cap open ios
```

`build:ios` 最后一步会在 Xcode 打开工程，之后在 Xcode 里完成真正的编译：

1. 选择 `App` target → Signing & Capabilities，选择 Team（自动签名）。
2. 选择模拟器或真机（真机需配置开发者证书与设备描述文件）。
3. `Product → Run`（⌘R）；出包用 `Product → Archive` 后在 Organizer 分发。

等价的手动命令：

```bash
npx cap add ios
npm run patch:ios
npx cap sync ios
npx cap open ios
```

`patch:ios`（`scripts/patch-ios-entry.mjs`）把 Capacitor 9 的 SwiftUI 入口换成 UIKit + UIScene 入口：`AppDelegate.swift` 成为 `@main`，`SceneDelegate.swift` 用 `CAPBridgeViewController` 建窗口，`App.swift` / `CapacitorView.swift` 留作空文件。原因是 SwiftUI 入口在当前 iOS SDK 下会硬链接 `SwiftUICore.framework`，而它只在 iOS 18+ 存在——真机 iOS 16 / 17 会在启动瞬间被 dyld 打死（`Library not loaded: SwiftUICore`）。CI 里另有 `otool -L` 检查确认最终二进制不再引用 SwiftUI / SwiftUICore。`add:ios`、`sync`、`build:ios` 都会自动重跑补丁。
脚本同时把 Xcode 工程的 `MARKETING_VERSION` 写成 `mobile/package.json` 的版本号，IPA 里的 `CFBundleShortVersionString` 因此与包版本一致（模板默认写死 1.0）。

## Android（需要 Android Studio + JDK）

前置：Android Studio（支持 SDK Platform 37，按提示安装）、Android SDK Platform 37 / Build-Tools、JDK 21（Gradle 9.8.2）。`minSdkVersion 26`（Android 8.0+），`compileSdkVersion` / `targetSdkVersion` 37。Linux 无 Android SDK 时无法真正编译 APK/AAB，但 `npx cap add android` 可生成工程。

```bash
cd shiji-app/mobile
npm install
npm run add:android      # = prepare:www + npx cap add android + patch:android
npm run build:android    # = prepare:www + cap sync android + patch:android + cap open android
```

`build:android` 最后一步会在 Android Studio 打开工程：

1. 等 Gradle Sync 完成（首次会下载 Gradle 9.8.2 与依赖，联网）。
2. 选择模拟器（AVD）或已开启 USB 调试的真机，点击 Run。
3. 出包：`Build → Build Bundle(s) / APK(s) → Build APK(s)`，调试包输出在 `android/app/build/outputs/apk/debug/app-debug.apk`；发布包需配置签名后再 `Build → Generate Signed Bundle / APK` 或 `cd android && ./gradlew assembleRelease`。

`npm run build:android` 不直接调用 Gradle，编译动作交给 Android Studio。`npm run add:android` 只需执行一次；之后根目录更新走 `npm run sync`（或在 Android Studio 里重新 Build）。

## 已知边界

- **本机（Linux，fnos）没有 Xcode / Android SDK**，所以仓库不包含、也无法现场产出 `.ipa` / `.apk` / `.aab`；本目录交付的是可直接在 macOS / Android Studio 上 `add → sync → open` 的工程配置。
- **iPhone 上的即时方案是 PWA**：把 `shiji-app` 通过 HTTPS 部署到静态主机（带 `manifest.webmanifest` 与 `sw.js`），用 Safari 打开 → 分享 → 「添加到主屏幕」。Android Chrome 菜单里选「安装应用 / 添加到主屏幕」。原生壳是后续用于上架与原生能力的路线。
- **Service Worker**：`src/app.js` 只在 `http(s)` 协议下注册 `sw.js`。iOS 壳用 `capacitor://localhost`，不会注册；Android 壳用 `https://localhost`，会注册，根目录 `sw.js` 的缓存名见文件首行（当前 `shiji-shell-v12`）。如果原生 App 升级后仍看到旧界面，把根目录 `sw.js` 的 `CACHE_NAME` 升一版（或清除应用数据）后重新 `sync`。
- `ios/`、`android/`、`www/`、`node_modules/` 均已忽略，不随仓库提交；`npx cap add <platform>` 每个平台只需执行一次，重复执行会报平台已存在。原生侧的定制（iOS 入口补丁与版本号、两端品牌图标/启动屏、Android 启动主题与版本号）由 `patch:ios` / `patch:android` 在 add/sync 后自动重放，改模板后必须从 `mobile/brand/` 与脚本改起。
- `mobile/brand/` 是唯一被跟踪的品牌资源目录：iOS 的 AppIcon/Splash 与 Android res 覆盖文件都由 `npm run brand:assets` 生成，`patch-brand-assets.mjs` 复制到 `ios/`、`android/`。
- 应用数据仍是本机 `localStorage`，不涉及账号/云同步；更换壳不迁移旧域名下的数据。

## 已验证（本机）

- `npm install`：94 个包，版本均为 Capacitor 9.2.0。
- `npm run prepare:www`：两次执行均成功，`www/` 含 `index.html`、`styles.css`、`src/app.js`、`src/model.js`、`src/icons.js`、`icon.svg`、`manifest.webmanifest`、`sw.js`（共 8 文件）。
- `npx cap sync`（无原生平台）：退出码 0，`copy web / update web` 通过，证明配置与 `webDir` 可解析。
- `npx cap add android`（临时验证后已删除 `android/`）：生成成功；`strings.xml` 中 `app_name=时迹`、`package_name=com.shiji.app`，`build.gradle` 中 `applicationId "com.shiji.app"`，`variables.gradle` 为 `minSdkVersion 26 / compileSdkVersion 37 / targetSdkVersion 37`，Gradle 9.8.2。
- `npx cap add ios` 未验证（需 macOS）。
