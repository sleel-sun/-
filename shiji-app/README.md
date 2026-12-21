# 时迹 SHIJI

把日程、项目和费用放在一起的本地日程管理应用。没有账号，没有云端；打开浏览器就能用，数据留在这台设备上。

![时迹总览](docs/screenshots/overview.png)

## 能做什么

- **总览**：今天要做什么、近 7 天支出、本月预算、分类占比、项目进度，一页看完。
- **日历**：按月 / 按周查看安排，点选日期查看当天日程与支出，点空白处直接在该日新建日程。
- **项目**：为项目设置周期、状态、预算和任务清单；任务可勾选，自动汇总进度；点“查看账目”带着项目筛选跳到账本。
- **账本**：记收入 / 支出，支持分类、关联项目、搜索与按项目筛选；预算超支会变色提醒；右侧是支出构成环图。
- **日程提醒**：每个日程可设提前提醒（准时 / 提前 5、15、30 分钟 / 1 小时 / 1 天 / 不提醒）。到点后弹出应用内提醒，可「稍后提醒 10 分钟」「标记完成」或「编辑日程」；设置里可开启系统通知和提示音，并配置新日程的默认提醒。全天日程以当天 09:00 为提醒基准。
- **提醒中心**：顶栏铃铛显示未来 7 天待触发提醒数量，点开可查看每个提醒的触发时间，并直接跳到对应日程。
- **知识库**：按「栏目」和「标签」整理笔记，支持标题 / 正文 / 标签搜索与「最近更新 / 最近创建 / 标题排序」，可置顶、编辑、删除，还可把笔记关联到项目并按项目筛选。编辑器支持 Markdown（标题、列表、引用、代码块、加粗 / 斜体 / 删除线、行内代码与链接）并带预览；可以给笔记添加照片和文档附件（每篇最多 8 个、单个不超过 10 MB，存于本机 IndexedDB，阅读时可放大图片或下载文件），标题和正文都支持浏览器语音输入（Web Speech API，Chrome / Edge 可用），笔记与附件随备份一起导出导入。
- **AI 助手**：在「设置与数据 → AI 助手」填写兼容 OpenAI Chat Completions 的接口地址、模型和 API Key（默认接口 `https://api.openai.com/v1`、默认模型 `gpt-4o-mini`，Key 可选）后，可在独立页面流式对话：可勾选笔记作为参考，并选择是否带上日程与项目概览；回复可复制或一键存为笔记。笔记编辑器内也可一键生成摘要、润色正文、起标题、生成标签或续写，结果可应用到对应字段。接口地址与 Key 只保存在本机，不随备份导出。
- **天气**：总览页「今天」卡片显示当前天气和未来 5 天（今天起）的天气、最高 / 最低温与降水概率，数据来自 [Open-Meteo](https://open-meteo.com/)（免密钥）。默认城市北京，可在「设置与数据 → 天气」里填写城市（自动地理编码），或点「我的位置」获取定位后使用当前位置；结果本地缓存 30 分钟，断网时保留上一次数据并提示；桌面外壳同步开放定位权限。
- **设置与数据**：调整月预算、新日程默认提醒、系统通知与提示音开关，设置天气城市、AI 接口（可点「测试连接」验证），切换浅色 / 深色外观，导出 JSON 备份，导入备份（带确认，整库替换），恢复示例数据或清空全部数据。
- **快捷操作**：右下角悬浮「+」按钮（手机端在底部导航上方）随点随开快捷新建面板，一键进入新建日程 / 记一笔 / 新建项目 / 新建笔记；`Ctrl + K` / `⌘ + K` 打开命令面板，可跳转页面、搜索日程 / 项目 / 账目 / 笔记，或直接新建日程、项目、账目与笔记。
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

| 知识库 | 阅读笔记 |
| --- | --- |
| ![知识库](docs/screenshots/knowledge.png) | ![阅读笔记](docs/screenshots/knowledge-reader.png) |

| 笔记附件与 AI | AI 助手 |
| --- | --- |
| ![笔记附件与 AI](docs/screenshots/knowledge-editor-ai.png) | ![AI 助手](docs/screenshots/assistant.png) |

| 快捷新建 | 移动端快捷新建 |
| --- | --- |
| ![快捷新建](docs/screenshots/quickadd.png) | ![移动端快捷新建](docs/screenshots/phone-quickadd.png) |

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

- 日程、项目、账目、笔记和设置保存在浏览器 `localStorage`；笔记附件（图片、文档的二进制内容）保存在同一浏览器的 IndexedDB 数据库 `shiji-files` 中。没有埋点，不需要登录。
- 外发请求只有两类：总览页天气会向 Open-Meteo 发送所选城市（或定位坐标）以获取天气，结果另存一份在本地缓存；配置并主动使用 AI 功能时，会把提示词及所选笔记 / 日程项目概览发送到你在设置里填写的 AI 接口。不配置 AI 时不发起任何 AI 请求；不使用天气功能时可把地点保持为北京，应用其余部分可离线使用。
- 语音输入使用浏览器自带的 Web Speech API（Chrome / Edge 通常会把音频交给浏览器厂商的语音服务识别），未内置录音上传；不支持时按钮会提示改用 Chrome / Edge。
- 首次打开会装入一套示例数据，方便直接体验；可以在“设置与数据”里清空或再次载入示例。
- 备份文件是普通 JSON，包含当时的日程、项目、账目、笔记、笔记附件（以 dataURL 内嵌）和设置，但不包含 AI 的 API Key。导入会**替换当前全部数据**，界面会先弹出确认；备份文件上限为 80 MB。
- 清理浏览器站点数据、换浏览器或换设备会看不到原来的数据；需要迁移时请先导出备份。

## 电脑端与手机外壳

同一份渲染层已经接入两套外壳，构建产物与限制分开说明：

| 目标 | 入口 | 产物 / 状态 |
| --- | --- | --- |
| macOS 桌面应用 + 菜单栏插件 | `mac/`（Electron 45.8.2，`com.shiji.app`） | `release/mac/Shiji-macOS-arm64.zip`、`release/mac/Shiji-macOS-x64.zip`，解压后为 `Shiji.app` |
| 手机壳（Capacitor） | `mobile/`（`@capacitor/*` 9.2.0） | 外壳与 `www/` 已生成；APK 与 iOS 模拟器包由 GitHub Actions 远端构建（见下） |

打包与校验：

```bash
cd mac
npm install
npm run package:mac   # 生成 release/mac 下两个架构的 zip
npm run verify
```

macOS 版关闭窗口会隐藏到菜单栏，菜单栏图标左键切换窗口、右键打开菜单（新建日程、记一笔、手机预览、桌面工作台、退出）。详细行为、签名与 Gatekeeper 说明见 [`mac/README.md`](mac/README.md)，安装说明见 [`release/mac/README.md`](release/mac/README.md)。

手机端当前可直接以 PWA 方式安装（HTTPS 部署后在浏览器“添加到主屏幕”）；要出原生安装包，在装有 Android Studio / JDK 21 / SDK 37 或 Xcode 的机器上进入 `mobile/`，先 `npm install && npm run prepare:www`，再执行 `npm run add:android` 或 `npm run add:ios`，并在对应 IDE 中构建、签名。详见 [`mobile/README.md`](mobile/README.md) 与 [`release/mobile/README.md`](release/mobile/README.md)。

### 远端构建（GitHub Actions）

推送到 `main` 或手动触发 `.github/workflows/build-apps.yml`，会在三个独立 job 中构建并把产物上传为 workflow artifact：

| Job | 产物 | 说明 |
| --- | --- | --- |
| Android APK | `shiji-android-debug-apk` → `app-debug.apk` | JDK 21，`sdkmanager` 显式安装 `platforms;android-37.0`、`build-tools;37.0.0`，debug 签名 |
| iOS 模拟器包 | `shiji-ios-simulator` → `shiji-ios-simulator.zip` | Xcode 工程走 Swift Package Manager（无 CocoaPods），`iphonesimulator` 未签名构建 |
| macOS 桌面版 | `shiji-macos-desktop` → `Shiji-macOS-arm64.zip`、`Shiji-macOS-x64.zip` | 与本地 `npm run package:mac` 相同 |

每次运行的结论和 Android 构建日志尾部会提交到 `build-status` 分支的 `build-status/status.json`（run 链接、各 job 结论、产物大小）。注意 `android-actions/setup-android` 默认安装的 `tools` 包已不在 SDK 仓库里，工作流把它限制为 `platform-tools`，其余 SDK 组件由 `sdkmanager` 安装。

三个平台都构建成功时，`publish` job 还会把产物提交到 `build-artifacts` 分支的 `upload/` 目录（`SIZES.txt` 记录原始大小）；超过 95 MB 的文件按 90 MB 切成 `<文件名>.part00`、`.part01`…，可 `git fetch origin build-artifacts` 后在本地合并。

## 测试

```bash
npm test
```

使用 Node 内置测试运行器，覆盖日期与月历计算、周视图日期、示例数据汇总、分类统计、账目校验、存储读写与损坏回退、备份导入校验、项目超支与逾期判断，以及提醒值校验、提醒时间计算、稍后提醒重新触发、未来 7 天提醒列表和提醒日志读写等模型逻辑，并覆盖天气代码映射、预报归一化、5 天窗口、Open-Meteo 请求地址、地点校验、缓存 TTL 与响应解析，笔记校验、标签归一化与去重、栏目 / 标签统计、笔记筛选排序、字数与摘要、旧数据兼容、笔记关联项目与附件元数据、Markdown 渲染与不安全链接过滤，以及 AI 配置归一化、接口地址 / 请求体构造、笔记 AI 动作与标签解析、助手上下文与对话持久化、SSE 流式解析与错误映射、附件校验与 dataURL 往返、语音识别控制器的中间态与终态结果（60 个用例，全部通过）。业务界面另外用真实浏览器（Playwright + Chromium）走通 15 个端到端场景：创建日程、勾选完成、记账校验、项目任务联动、账本筛选、预算设置、备份导出导入、命令面板、主题持久化、刷新保留和移动端布局。动态交互另有脚本覆盖任务时间戳、纸屑、缩放原点、手机预览切换和 JSON 数据导入等；知识库界面用独立脚本走通搜索（含 `#标签`）、栏目 / 标签筛选、排序、新建（含 Markdown 预览）、阅读、编辑置顶、删除、刷新保留、命令面板检索以及桌面 1440px 与手机 393px 布局；新增功能另用脚本（Mock Open-Meteo 与 OpenAI 兼容接口）走通 AI 设置与测试连接、笔记关联项目与项目筛选、添加图片 / 文档附件并在阅读器查看与刷新后保留、笔记 AI 摘要、助手流式对话、保存回复为笔记、引用笔记上下文、对话历史持久化、语音按钮状态，以及桌面与手机 393px 布局（无横向溢出）；弹窗可访问性检查覆盖未命名按钮、重复 ID、未关联标签的输入框与横向溢出（均为 0）。桌面外壳的菜单栏、托盘、命令桥与打包通过 `mac/scripts/verify.mjs` 校验。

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
│  ├─ markdown.js          笔记正文的 Markdown 渲染（先转义、白名单语法）
│  ├─ weather.js           天气接口、归一化与缓存（Open-Meteo）
│  ├─ ai.js                AI 配置、兼容 OpenAI 的流式调用、提示词与对话记录
│  ├─ attachments.js       笔记附件校验、IndexedDB 存取与 dataURL 转换
│  ├─ speech.js            浏览器语音输入（Web Speech API）控制器
│  └─ icons.js             内联 SVG 图标
├─ tests/model.test.mjs     模型单测
├─ tests/weather.test.mjs   天气模块单测
├─ tests/knowledge.test.mjs 笔记模型单测
├─ tests/markdown.test.mjs  Markdown 渲染单测
├─ tests/ai.test.mjs        AI 模块单测
├─ tests/attachments.test.mjs 附件模块单测
├─ tests/speech.test.mjs    语音模块单测
├─ mac/                    Electron macOS 外壳、菜单栏插件与打包脚本
├─ mobile/                 Capacitor 手机壳（www/ 与原生工程配置）
├─ release/mac/            macOS arm64 / x64 安装 zip
├─ release/mobile/         移动端发布说明（未附原生二进制）
└─ docs/screenshots/       README 截图
```

## 设计说明

- 视觉以“宣纸暖白 + 松墨绿 + 朱砂橙”为基调：墨绿负责主操作与进度，橙色只用于提醒和超支，避免整页高饱和。
- 标题用 Noto Serif SC，数字和控件用系统无衬线字体；金额使用等宽数字，账目对齐不跳动。
- 桌面端是固定侧栏 + 宽工作区，移动端底部入口为总览、日历、项目、账本、知识、助手与设置，所有弹窗用原生 `<dialog>`，支持键盘 Esc 关闭、焦点回填与点击遮罩关闭。
- 支持 `prefers-reduced-motion`，对动效敏感的系统设置会自动减少过渡。

## 已知边界

- 单设备、单浏览器使用；没有账号体系、多人协作和云同步。
- 提醒在应用运行时生效（浏览器页面打开，或桌面外壳在菜单栏常驻）；应用完全退出后不会触发，浏览器端需保持页面打开，系统通知需先授权。
- 重复日程、账单导入尚未实现；日程是一次性事件，任务清单只挂在项目上。
- 知识库为单设备本地笔记：栏目是自由填写的文本分组（不是树形目录）；附件（照片 / 文档，每篇最多 8 个、单个不超过 10 MB）只保存在当前浏览器的 IndexedDB，清空站点数据、换浏览器或换设备不会带上它们，需要迁移时用导出备份；Markdown 仅支持说明里列出的常用语法；不支持云同步或多端合并。
- AI 助手需要能访问你填写的接口地址（部分自建接口需允许跨域），是否可用取决于接口与模型本身；笔记 AI 的动作与结果不会自动覆盖原文，需手动点击应用。
- 语音输入依赖浏览器的 Web Speech API：Chrome / Edge 可用，Firefox 与部分移动浏览器不支持；识别准确度与网络由浏览器 / 系统决定。
- 金额按人民币格式显示，记账币种固定为 CNY。
- 天气依赖 Open-Meteo 公共接口，需要联网；离线时只显示缓存（30 分钟内有效，过期后仍保留旧数据并标注失败状态）。「我的位置」在浏览器端需要 https 或 localhost 且用户授权，桌面外壳已在主进程放行本应用定位权限；macOS 上首次定位可能触发系统位置服务授权。
- macOS 产物为 ad-hoc 签名、未公证；未在真实 Mac 上启动验证，首次上机如遇问题查看 Console.app 的 `[shiji]` 日志。Linux 上的 Electron 冒烟测试与打包校验已通过。
- Android / iOS 未生成 APK / IPA，因为当前机器没有对应 SDK 与签名环境；手机端现阶段使用 PWA 安装。
