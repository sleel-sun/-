# 时迹 SHIJI

把日程、项目和费用放在一起的本地日程管理应用。没有账号，没有云端；打开浏览器就能用，数据留在这台设备上。

![时迹总览](docs/screenshots/overview.png)

## 能做什么

- **总览**：今天要做什么、近 7 天支出、本月预算、分类占比、项目进度，一页看完。
- **日历**：按月 / 按周查看安排，点选日期查看当天日程与支出，点空白处直接在该日新建日程。
- **项目**：为项目设置周期、状态、预算和任务清单；任务可勾选，自动汇总进度；点“查看账目”带着项目筛选跳到账本。
- **账本**：记收入 / 支出，支持分类、关联项目、搜索与按项目筛选；预算超支会变色提醒；右侧是支出构成环图。
- **设置与数据**：调整月预算，切换浅色 / 深色外观，导出 JSON 备份，导入备份（带确认，整库替换），恢复示例数据或清空全部数据。
- **快捷操作**：`Ctrl + K` / `⌘ + K` 打开命令面板，可跳转页面、搜索项目、打开新建日程 / 记账 / 设置。
- **安装到桌面**：内置 Web App Manifest 与 Service Worker，可作为 PWA 添加到主屏并离线打开。
- **现场仪式感**：完成日程、勾选任务、记账和导出备份时会有克制的纸屑与印章反馈；任务会留下“完成于 HH:mm”时间戳，勾选后可再次取消。
- **桌面外壳联动**：在 Electron 外壳中运行时会暴露 `window.ShijiDesktop`，菜单栏“新建日程 / 记一笔”通过同一事件桥打开对应弹窗；`?shell=phone` 可切换 393×852 手机预览，`?shell=desktop` 为 1280×860 桌面工作台。

| 日历 | 项目 |
| --- | --- |
| ![日历](docs/screenshots/calendar.png) | ![项目](docs/screenshots/projects.png) |

| 账本 | 深色外观 |
| --- | --- |
| ![账本](docs/screenshots/ledger.png) | ![深色账本](docs/screenshots/ledger-dark.png) |

| 记一笔 | 移动端 |
| --- | --- |
| ![记一笔](docs/screenshots/new-transaction.png) | ![移动端账本](docs/screenshots/mobile-ledger.png) |

## 运行

需要 Node.js 18 及以上，没有第三方运行时依赖。

```bash
cd shiji-app
npm start
```

打开 <http://localhost:4173/>。端口被占用时可以改：

```bash
PORT=8080 npm start
```

也可以直接用任意静态服务器托管本目录，不需要构建。页面使用原生 ES Modules，必须通过 HTTP 访问，直接双击 `index.html` 不会加载脚本。

## 数据与隐私

- 所有数据保存在浏览器 `localStorage`，没有网络请求，没有埋点，不需要登录。
- 首次打开会装入一套示例数据，方便直接体验；可以在“设置与数据”里清空或再次载入示例。
- 备份文件是普通 JSON，包含当时的日程、项目、账目和设置。导入会**替换当前全部数据**，界面会先弹出确认。
- 清理浏览器站点数据、换浏览器或换设备会看不到原来的数据；需要迁移时请先导出备份。

## 电脑端与手机外壳

同一份渲染层已经接入两套外壳，构建产物与限制分开说明：

| 目标 | 入口 | 产物 / 状态 |
| --- | --- | --- |
| macOS 桌面应用 + 菜单栏插件 | `mac/`（Electron 45.8.2，`com.shiji.app`） | `release/mac/Shiji-macOS-arm64.zip`、`release/mac/Shiji-macOS-x64.zip`，解压后为 `Shiji.app` |
| 手机壳（Capacitor） | `mobile/`（`@capacitor/*` 9.2.0） | 外壳与 `www/` 已生成；本机无 Android SDK / Xcode，**未产出 APK / IPA** |

打包与校验：

```bash
cd mac
npm install
npm run package:mac   # 生成 release/mac 下两个架构的 zip
npm run verify
```

macOS 版关闭窗口会隐藏到菜单栏，菜单栏图标左键切换窗口、右键打开菜单（新建日程、记一笔、手机预览、桌面工作台、退出）。详细行为、签名与 Gatekeeper 说明见 [`mac/README.md`](mac/README.md)，安装说明见 [`release/mac/README.md`](release/mac/README.md)。

手机端当前可直接以 PWA 方式安装（HTTPS 部署后在浏览器“添加到主屏幕”）；要出原生安装包，在装有 Android Studio / JDK 21 / SDK 37 或 Xcode 的机器上进入 `mobile/`，先 `npm install && npm run prepare:www`，再执行 `npm run add:android` 或 `npm run add:ios`，并在对应 IDE 中构建、签名。详见 [`mobile/README.md`](mobile/README.md) 与 [`release/mobile/README.md`](release/mobile/README.md)。

## 测试

```bash
npm test
```

使用 Node 内置测试运行器，覆盖日期与月历计算、周视图日期、示例数据汇总、分类统计、账目校验、存储读写与损坏回退、备份导入校验、项目超支与逾期判断等模型逻辑（8 个用例，全部通过）。业务界面另外用真实浏览器（Playwright + Chromium）走通 15 个端到端场景：创建日程、勾选完成、记账校验、项目任务联动、账本筛选、预算设置、备份导出导入、命令面板、主题持久化、刷新保留和移动端布局。动态交互另有脚本覆盖任务时间戳、纸屑、缩放原点、手机预览切换和 JSON 数据导入等；弹窗可访问性检查覆盖未命名按钮、重复 ID、未关联标签的输入框与横向溢出（均为 0）。桌面外壳的菜单栏、托盘、命令桥与打包通过 `mac/scripts/verify.mjs` 校验。

## 目录

```text
shiji-app/
├─ index.html              页面骨架与字体引用
├─ server.mjs              零依赖本地静态服务器
├─ manifest.webmanifest    PWA 清单
├─ sw.js                   离线缓存
├─ icon.svg                应用图标
├─ styles.css              设计系统、组件与响应式样式
├─ src/
│  ├─ app.js               状态、渲染、事件与弹窗
│  ├─ model.js             纯数据逻辑与校验
│  └─ icons.js             内联 SVG 图标
├─ tests/model.test.mjs    模型单测
├─ mac/                    Electron macOS 外壳、菜单栏插件与打包脚本
├─ mobile/                 Capacitor 手机壳（www/ 与原生工程配置）
├─ release/mac/            macOS arm64 / x64 安装 zip
├─ release/mobile/         移动端发布说明（未附原生二进制）
└─ docs/screenshots/       README 截图
```

## 设计说明

- 视觉以“宣纸暖白 + 松墨绿 + 朱砂橙”为基调：墨绿负责主操作与进度，橙色只用于提醒和超支，避免整页高饱和。
- 标题用 Noto Serif SC，数字和控件用系统无衬线字体；金额使用等宽数字，账目对齐不跳动。
- 桌面端是固定侧栏 + 宽工作区，移动端底部五个入口，所有弹窗用原生 `<dialog>`，支持键盘 Esc 关闭、焦点回填与点击遮罩关闭。
- 支持 `prefers-reduced-motion`，对动效敏感的系统设置会自动减少过渡。

## 已知边界

- 单设备、单浏览器使用；没有账号体系、多人协作和云同步。
- 重复日程、提醒通知、账单导入尚未实现；日程是一次性事件，任务清单只挂在项目上。
- 金额按人民币格式显示，记账币种固定为 CNY。
- macOS 产物为 ad-hoc 签名、未公证；未在真实 Mac 上启动验证，首次上机如遇问题查看 Console.app 的 `[shiji]` 日志。Linux 上的 Electron 冒烟测试与打包校验已通过。
- Android / iOS 未生成 APK / IPA，因为当前机器没有对应 SDK 与签名环境；手机端现阶段使用 PWA 安装。
