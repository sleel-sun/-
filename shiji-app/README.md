# 时迹 SHIJI

把日程、项目和费用放在一起的本地日程管理应用。默认打开浏览器就能用，数据留在这台设备上；在「设置与数据 → 账号与多端同步」里登录同一个账号后，可以把数据同步到自己（或团队）部署的同步服务器，在手机、电脑和浏览器之间保持一致。

![时迹总览](docs/screenshots/overview.png)

## 能做什么

- **总览**：今天要做什么（含项目待办）、近 7 天支出、本月预算、分类占比、项目进度，一页看完。
- **日历**：按月 / 按周查看安排，点选日期查看当天日程、项目待办与支出，点空白处直接在该日新建日程。带起止日期的项目任务会自动进入对应日期的月格、周视图与日面板，显示为「待办」。月历每天同时显示农历、节气与节日，法定节假日带「休 / 班」徽标；右侧日面板与周视图附黄历卡，列出宜忌、冲煞、值神（黄道 / 黑道）、建除十二神、纳音、星宿、彭祖百忌、吉神方位、胎神与太岁方位。农历与黄历覆盖 1900–2101 年，节假日按 2001–2027 年安排，超出范围的日期会提示且不影响日程。
- **项目**：为项目设置周期、状态、预算和任务清单；任务可勾选，自动汇总进度；点“查看账目”带着项目筛选跳到账本。任务可设置起止日期，默认按项目周期自动建议日期；已排期的任务会按起止日期自动进入总览与日历的当天安排（显示为「待办」），勾选完成、改期、清空日期或删除任务都会同步更新，留空日期的任务则不进入日程；项目页可在「清单 / 甘特图」之间切换，甘特图按日或按周展示每个项目的周期条、各任务条与“今天”位置，支持按状态筛选、点击名称或色条直接编辑，未排期任务可一键「自动排期」；项目清单卡片和甘特图的每个项目行右侧都有下载按钮，可以把该项目单独导出为一张 PNG 甘特图（自动选用日 / 周刻度，空项目和未排期任务也会如实标注）。项目编辑弹窗里还可以「获取当前位置」记录项目地点（实时高精度定位，不缓存旧坐标），可手填位置名称；定位后点「选择导航」即可用高德 / 百度 / 腾讯 / Apple / Google 地图前往，也可重新定位或清除位置。
- **账本**：记收入 / 支出，支持分类、关联项目、标签、附件、搜索与按项目筛选；预算超支会变色提醒；右侧是支出构成环图。记账时可给账目加标签（空格或逗号分隔，输入时提示已有标签）和附件（照片 / 文档，每笔最多 8 个、单个不超过 10 MB，存于本机 IndexedDB，可预览图片或下载文件），账本列表显示标签与附件数量并可按标签、附件名搜索；账本页的「报销明细」按起止日期与标签筛选支出，实时显示笔数和合计金额，并导出 UTF-8 CSV 明细表（序号、日期、分类、项目、标签、备注、金额、附件与合计行，附件文件名按顿号拼接写入对应明细行，五端一致）。
- **日程提醒**：每个日程可设提前提醒（准时 / 提前 5、15、30 分钟 / 1 小时 / 1 天 / 不提醒）。到点后弹出应用内提醒，可「稍后提醒 10 分钟」「标记完成」或「编辑日程」；设置里可开启系统通知和「落印」品牌提示音（可点「试听提示音」），并配置新日程的默认提醒。全天日程以当天 09:00 为提醒基准；应用图标角标显示未读提醒数，打开应用或点开通知即清零。提醒只作用于日程，项目任务不触发提醒。
- **提醒中心**：顶栏铃铛显示未来 7 天待触发提醒数量，点开可查看每个提醒的触发时间，并直接跳到对应日程。
- **知识库**：按「栏目」和「标签」整理笔记，支持标题 / 正文 / 标签搜索与「最近更新 / 最近创建 / 标题排序」，可置顶、编辑、删除，还可把笔记关联到项目并按项目筛选。编辑器支持 Markdown（标题、列表、引用、代码块、加粗 / 斜体 / 删除线、行内代码与链接）并带预览；可以给笔记添加照片和文档附件（每篇最多 8 个、单个不超过 10 MB，存于本机 IndexedDB，阅读时可放大图片或下载文件），标题和正文都支持浏览器语音输入（Web Speech API，Chrome / Edge 可用），笔记与附件随备份一起导出导入。
- **AI 助手**：在「设置与数据 → AI 助手」填写兼容 OpenAI Chat Completions 的接口地址、模型和 API Key（默认接口 `https://api.openai.com/v1`、默认模型 `gpt-4o-mini`，Key 可选）后，可在独立页面流式对话：可勾选笔记作为参考，并选择是否带上日程与项目概览；回复可复制或一键存为笔记。助手还能在对话里代办写操作：新增日程与提醒、新建项目、给项目添加任务（未给日期时会按项目周期自动排期并进入日程）、完成任务、记一笔账——AI 会先给出「可执行操作」卡片，确认后才写入数据，也可以一键忽略。笔记编辑器内也可一键生成摘要、润色正文、起标题、生成标签或续写，结果可应用到对应字段。接口地址与 Key 只保存在本机，不随备份导出。
- **天气**：总览页「今天」卡片显示当前天气和未来 5 天（今天起）的天气、最高 / 最低温与降水概率，数据来自 [Open-Meteo](https://open-meteo.com/)（免密钥）。默认城市北京，可在「设置与数据 → 天气」里填写城市（自动地理编码），或点「我的位置」获取定位后使用当前位置；结果本地缓存 30 分钟，断网时保留上一次数据并提示；桌面外壳同步开放定位权限。
- **账号与多端同步（可选）**：应用自带一个零依赖的同步服务器 `sync-server.mjs`，可在电脑或任意能长期开机的主机上运行。在「设置与数据 → 账号与多端同步」填写服务器地址（用同步服务器直接打开页面时可留空）、用户名和密码，即可注册 / 登录；之后项目、日程、账目、笔记、笔记与账目附件和可同步设置（月预算、外观、默认提醒、通知与提示音开关、AI 接口地址与模型）会在同一账号的各台设备间自动合并同步：先修改的生效，删除会同步到其他设备，AI API Key 与天气位置只留在本机。登录时先拉取云端并与本机已有数据合并，手动可随时点「立即同步」，切换回页面或恢复联网也会自动同步。
- **设置与数据**：调整月预算、外观（浅色 · 清岚 / 深色 · 夜岚）、新日程默认提醒、系统通知与提示音开关，设置天气城市、AI 接口（可点「测试连接」验证），登录 / 退出同步账号，导出 JSON 备份，导入备份（带确认，整库替换），恢复示例数据或清空全部数据。
- **快捷操作**：右下角悬浮「+」按钮（手机端在底部导航上方）随点随开快捷新建面板，一键进入新建日程 / 记一笔 / 新建项目 / 新建笔记；手机端长按桌面图标也可直达这四项；`Ctrl + K` / `⌘ + K` 打开命令面板，可跳转页面、搜索安排（含待办任务）/ 项目 / 账目 / 笔记（任务结果点击后打开项目弹窗并定位到该任务），或直接新建日程、项目、账目与笔记。
- **安装到桌面**：内置 Web App Manifest 与 Service Worker，可作为 PWA 添加到主屏并离线打开。
- **现场仪式感**：完成日程、勾选任务、记账和导出备份时会有克制的纸屑与印章反馈；任务会留下“完成于 HH:mm”时间戳，勾选后可再次取消。
- **桌面外壳联动**：在 Electron 外壳中运行时会暴露 `window.ShijiDesktop`，菜单栏“新建日程 / 记一笔”通过同一事件桥打开对应弹窗；`?shell=phone` 可切换 393×852 手机预览，`?shell=desktop` 为 1280×860 桌面工作台。

| 日历 | 项目 |
| --- | --- |
| ![日历](docs/screenshots/calendar.png) | ![项目](docs/screenshots/projects.png) |

| 账本 | 笔记 / 知识库 |
| --- | --- |
| ![账本](docs/screenshots/ledger.png) | ![笔记](docs/screenshots/knowledge.png) |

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

| 项目甘特图 | 移动端甘特图 |
| --- | --- |
| ![项目甘特图](docs/screenshots/projects-gantt.png) | ![移动端甘特图](docs/screenshots/mobile-projects-gantt.png) |

| 导出的项目甘特图 |
| --- |
| ![导出的项目甘特图](docs/screenshots/projects-gantt-export.png) |

## 日历与黄历

- 月历单元格自左至右依次为公历日期、农历日 / 节气 / 节日、休班徽标与日程条目；「休」表示法定放假日，「班」表示调休上班日。选中日期的右侧面板显示当天黄历卡，周视图在日期下方显示农历并附当天黄历摘要。
- 农历、节气、干支与黄历算法由 `src/lunar.js` 在本地计算，数据来自 `src/lunar-data.js`（由 `scripts/build-lunar-data.mjs` 从 `lunar-javascript` 1.7.9 抽取的静态表，不依赖网络或运行时第三方库）。覆盖公历 1900-01-01 至 2101-12-31 的农历、节气与黄历；节假日采用 2001–2027 年安排表。
- 年干支按立春切换，月干支按节气切换，日干支按儒略日（JDN）计算；宜忌、神煞、星宿、胎神、方位等均按传统历法表查询。黄历内容仅作传统民俗参考。
- 数据表同时输出到 `mobile/ios/Shiji/LunarData.json`、`mobile/android/app/src/main/assets/lunar_data.json` 与 `mobile/harmony/entry/src/main/resources/rawfile/lunar_data.json`，iOS / Android / HarmonyOS 原生端用各自的 Swift / Kotlin / ArkTS 引擎读取同一份数据，保证五端显示一致；`tests/lunar.test.mjs` 会校验四端数据同源。
- 重新生成数据（需要本地有 `lunar-javascript` 包）：

  ```bash
  LUNAR_JS_PATH=/path/to/lunar-javascript/index.js node scripts/build-lunar-data.mjs
  ```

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

### 启用账号与多端同步

```bash
cd shiji-app
npm run sync            # 等价于 node sync-server.mjs，默认 http://0.0.0.0:8787
```

同步服务器只用 Node 标准库实现，既提供同步接口（`/api/auth/*`、`/api/sync`、`/api/health`），也直接托管本目录的静态页面。启动后：

- 在手机 / 电脑浏览器打开 `http://<服务器地址>:8787/`，到「设置与数据 → 账号与多端同步」注册一个账号，服务器地址留空即可（同源）。
- 从其它来源（如 `npm start` 的 4173 端口、打包后的桌面外壳）使用时，在「同步服务器地址」里填 `http://<服务器地址>:8787` 再登录。
- 账号数据和会话保存在 `SYNC_DATA_DIR`（默认 `shiji-app/sync-data/`，已加入 `.gitignore`），请自行备份该目录；密码用 scrypt 加盐哈希保存。
- 自定义端口 / 数据目录：`PORT=9000 SYNC_DATA_DIR=/var/lib/shiji-sync npm run sync`。`HOST` 默认监听全部网卡，仅供本机使用时设 `HOST=127.0.0.1`。
- 通过公网访问时请放在 HTTPS 反向代理（或 Tailscale 等私有网络）之后，避免密码和同步令牌明文传输。

## 数据与隐私

- 日程、项目、账目、笔记和设置保存在浏览器 `localStorage`；笔记与账目附件（图片、文档的二进制内容）保存在同一浏览器的 IndexedDB 数据库 `shiji-files` 中。没有埋点，不登录也可以完整使用。
- 外发请求有三类：总览页天气会向 Open-Meteo 发送所选城市（或定位坐标）以获取天气，结果另存一份在本地缓存；配置并主动使用 AI 功能时，会把提示词、所选笔记及日程 / 项目与任务概览发送到你在设置里填写的 AI 接口；登录同步账号后，会把上述数据（以及笔记与账目附件、可同步设置）发往你在设置里填写的同步服务器。不配置 AI、不登录同步时不会发起对应请求；不使用天气功能时可把地点保持为北京，应用其余部分可离线使用。项目定位只在点「获取当前位置」时读取一次当前坐标，不依赖反地理编码；点「选择导航」时才会打开你选择的地图服务（高德 / 百度 / 腾讯 / Apple / Google 的 https 链接），把项目坐标与位置名称带入链接，不会由本应用自动上传。
- 同步账号的登录令牌只保存在当前浏览器的 `localStorage`（`shiji.sync.v1`），不随备份导出；AI 的 API Key 与天气位置不参与同步。云端数据保存在你部署的同步服务器的 `SYNC_DATA_DIR` 中。
- 语音输入使用浏览器自带的 Web Speech API（Chrome / Edge 通常会把音频交给浏览器厂商的语音服务识别），未内置录音上传；不支持时按钮会提示改用 Chrome / Edge。
- 首次打开会装入一套示例数据，方便直接体验；可以在“设置与数据”里清空或再次载入示例。
- 备份文件是普通 JSON，包含当时的日程、项目、账目、笔记、笔记与账目附件（以 dataURL 内嵌）和设置，但不包含 AI 的 API Key。导入会**替换当前全部数据**，界面会先弹出确认；备份文件上限为 80 MB。
- 未登录同步账号时，清理浏览器站点数据、换浏览器或换设备会看不到原来的数据；需要迁移时请先导出备份，或登录同一同步账号。
- 登录同步账号后再退出登录，本机数据仍保留在本机，只是不再与云端合并；云端数据需在同步服务器上删除 `SYNC_DATA_DIR` 对应文件（或换账号）才会清除。

## 电脑端与手机端

电脑端继续使用同一份渲染层（Electron 外壳）；手机端是两套独立的原生客户端，不再复用 Web 代码：

| 目标 | 入口 | 产物 / 状态 |
| --- | --- | --- |
| macOS 桌面应用 + 菜单栏插件 | `mac/`（Electron 45.8.2，`com.shiji.app`） | `release/mac/Shiji-macOS-arm64.zip`、`release/mac/Shiji-macOS-x64.zip`，以及 macOS 上生成的 `Shiji-macOS-arm64.dmg`、`Shiji-macOS-x64.dmg`（拖入安装） |
| 手机端（原生） | `mobile/ios/`（SwiftUI，XcodeGen）、`mobile/android/`（Kotlin + Jetpack Compose）、`mobile/harmony/`（ArkTS / ArkUI Stage 模型） | APK、IPA 与 HAP 由 GitHub Actions 远端构建（见下） |

打包与校验：

```bash
cd mac
npm install
npm run package:mac   # 在 macOS 上生成两个架构的 .dmg（同时保留 zip）；在 Linux 上交叉打包只生成 zip
npm run verify
```

macOS 版关闭窗口会隐藏到菜单栏，菜单栏图标左键切换窗口、右键打开菜单（新建日程、记一笔、手机预览、桌面工作台、退出）。详细行为、签名与 Gatekeeper 说明见 [`mac/README.md`](mac/README.md)，安装说明见 [`release/mac/README.md`](release/mac/README.md)。

手机端原生实现与网页端功能对齐：日程、项目（含甘特图）、账本、知识库、AI 助手、天气、提醒与账号同步都用原生代码重写，通过同一套同步接口与网页端、桌面端互相同步。iOS 最低 16.0（XcodeGen 生成 `Shiji.xcodeproj`），Android 最低 8.0（minSdk 26，compileSdk 35），HarmonyOS NEXT（compatibleSdkVersion 5.0.0(12) / targetSdkVersion 6.1.1(24)）。本地构建方式与工程结构见 [`mobile/README.md`](mobile/README.md)，鸿蒙端架构见 [`mobile/harmony/ARCHITECTURE.md`](mobile/harmony/ARCHITECTURE.md)。网页版仍可通过 PWA 方式安装。

### 远端构建（GitHub Actions）

推送到 `main` 或手动触发 `.github/workflows/build-apps.yml`，会在四个独立 job 中构建并把产物上传为 workflow artifact：

| Job | 产物 | 说明 |
| --- | --- | --- |
| Android APK | `shiji-android-debug-apk` → `app-debug.apk` | JDK 17 + Gradle 8.11.1，`gradle :app:assembleDebug --no-daemon`（Android SDK Platform 35、Build-Tools 35.0.0），debug 签名；构建日志在 `shiji-android-build-log` |
| iOS IPA | `shiji-ios-unsigned-ipa` → `Shiji-iOS-unsigned.ipa` | 用 XcodeGen 从 `project.yml` 生成 `Shiji.xcodeproj`，`iphoneos` Release 未签名构建并封装成 `Payload/Shiji.app`；构建日志在 `shiji-ios-build-log`；真机安装前需自行重签 |
| macOS 桌面版 | `shiji-macos-desktop` → `Shiji-macOS-arm64.dmg`、`Shiji-macOS-x64.dmg` | 与本地 `npm run package:mac` 相同（macOS 上由 `mac/scripts/dmg.mjs` 生成 UDZO 磁盘映像，内含 `Shiji.app` 与 `Applications` 链接，盘面带「时印」品牌背景、卷图标与图标布局，失败时回退为普通 DMG） |
| HarmonyOS HAP | `shiji-harmony-hap` → `Shiji-Harmony-unsigned.hap` | JDK 21 + `ErBWs/setup-ohos@v2`（Command Line Tools 6.1.1.280），`ohpm install --all` 后 `hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=release --no-daemon`，未签名；构建日志在 `shiji-harmony-build-log`；真机安装前需用 DevEco Studio 自动签名或自有证书签名后 `hdc install` |

每次运行的结论、产物大小与构建日志尾部会提交到 `build-status` 分支的 `build-status/status.json`（run 链接、各 job 结论、产物大小）。

四个平台都构建成功时，`publish` job 还会把产物提交到 `build-artifacts` 分支的 `upload/` 目录（`SIZES.txt` 记录原始大小）；超过 95 MB 的文件按 90 MB 切成 `<文件名>.part00`、`.part01`…，可 `git fetch origin build-artifacts` 后在本地合并。

推送形如 `v1.1.0` 的标签时，`release` job 会在四个构建都成功后下载 artifact、创建 GitHub Release，把 `shiji-android-debug.apk`、`Shiji-iOS-unsigned.ipa`、`Shiji-macOS-arm64.dmg`、`Shiji-macOS-x64.dmg`、`Shiji-Harmony-unsigned.hap` 作为附件上传（已存在则用 `--clobber` 覆盖并清掉旧附件），并把结果回写到 `release-status` 分支的 `release-status/release.json`。

## 测试

```bash
npm test
```

使用 Node 内置测试运行器，覆盖日期与月历计算、周视图日期、示例数据汇总、分类统计、账目校验、存储读写与损坏回退、备份导入校验、项目超支与逾期判断、任务日期归一化、甘特图布局（日 / 周缩放、月份与周标记、最小跨度并保证今天可见）、新增任务日期建议与自动排期、项目甘特图导出（导出文件名与项目名清理、日 / 周刻度自动选择、画布与卡片尺寸计算、未排期任务与空项目提示行、逾期标记、时间条边界与最小宽度、超长周期缩放上限）、任务派生日程（`scheduleOn` 排序契约、跨日区间含首尾、无日期不显示、不改动事件数据）与 AI 无日期任务自动排期，以及提醒值校验、提醒时间计算、稍后提醒重新触发、未来 7 天提醒列表和提醒日志读写等模型逻辑，并覆盖项目位置坐标归一化（边界 / 非法值 / 旧数据兼容）、位置名称回退与五种地图导航链接（WGS84 参数、特殊字符编码、6 位小数）、天气代码映射、预报归一化、5 天窗口、Open-Meteo 请求地址、地点校验、缓存 TTL 与响应解析，笔记校验、标签归一化与去重、栏目 / 标签统计、笔记筛选排序、字数与摘要、旧数据兼容、笔记关联项目与附件元数据、Markdown 渲染与不安全链接过滤，以及 AI 配置归一化、接口地址 / 请求体构造、笔记 AI 动作与标签解析、助手上下文与对话持久化、SSE 流式解析与错误映射、助手操作块提取 / 流式隐藏 / 格式校验、五类写操作的执行与整批回滚（含 `add_task` 无日期自动排期）、附件校验与 dataURL 往返、语音识别控制器的中间态与终态结果，农历与节气（2026 冬至 / 大雪、相邻节气天数、1900–2101 边界与表外日期、非法日期）、节假日休 / 班与调休、农历节日（除夕、寒食、春社 / 秋社、闰月不套节日表）、黄历字段（宜忌、神煞、冲煞、值神、建除、纳音、星宿、方位、胎神、太岁）与三端数据同源，以及账目标签归一化、报销支出筛选与排序、标签统计、默认报销区间、文件命名与 CSV 布局 / 转义、品牌母版与几何 / 配色 / 字体 / 各端资产与打包托管一致性、「落印」声音规格 / WAV 格式 / 响度与三端副本一致性 / D5→A5→D6 频谱时序 / 播放与回退逻辑 / 声音卡与文档同步、安装器盘面背景尺寸（660×420 / 1320×840）、Finder 布局脚本、DMG 构建流程与失败回退以及账目附件校验 / 归一化、报销附件列与同步附件引用裁剪（165 个用例，全部通过）。业务界面另外用真实浏览器（Playwright + Chromium）走通 15 个端到端场景：创建日程、勾选完成、记账校验、项目任务联动、账本筛选、预算设置、备份导出导入、命令面板、主题持久化、刷新保留和移动端布局；项目甘特图另用脚本验证日 / 周切换、日期编辑与校验、新增任务自动排期、自动排期按钮、状态筛选、弹窗取消与重渲染后的时间轴滚动位置保留，以及 1440px 桌面、390px 手机与深色外观；按项目导出甘特图也用脚本验证了清单卡片与甘特图行内的下载入口、导出的 PNG 尺寸与内容、空项目与长周期自动周视图、手机端按钮尺寸与名称不截断。项目位置另用真实浏览器脚本（mock 定位）验证获取当前位置、位置名称实时回显、高德 / 百度 / 腾讯 / Apple / Google 五个导航链接与 WGS84 参数、保存后重开回显、清除只改草稿与清除保存、定位中状态、弹层关闭后过期定位回调不污染草稿、定位权限被拒的提示，以及手机 390px 布局无横向溢出；动态交互另有脚本覆盖任务时间戳、纸屑、缩放原点、手机预览切换和 JSON 数据导入等；知识库界面用独立脚本走通搜索（含 `#标签`）、栏目 / 标签筛选、排序、新建（含 Markdown 预览）、阅读、编辑置顶、删除、刷新保留、命令面板检索以及桌面 1440px 与手机 393px 布局；新增功能另用脚本（Mock Open-Meteo 与 OpenAI 兼容接口）走通 AI 设置与测试连接、笔记关联项目与项目筛选、添加图片 / 文档附件并在阅读器查看与刷新后保留、笔记 AI 摘要、助手流式对话、保存回复为笔记、引用笔记上下文、对话历史持久化、语音按钮状态、助手操作卡片（流式隐藏操作块、确认执行写入日程 / 项目 / 任务 / 账目、忽略不写入、刷新后保持、失败整批回滚、历史携带操作与执行结果、手机 390px 布局），以及桌面与手机 393px 布局（无横向溢出）；弹窗可访问性检查覆盖未命名按钮、重复 ID、未关联标签的输入框与横向溢出（均为 0）。同步功能另有单测（修订号与墓碑、合并交换律 / 幂等性、墓碑裁剪、本机专属设置保留、附件引用裁剪、账号输入校验与服务器注册 / 登录 / 合并 / 删除 / 退出 / 静态资源，共 69 个用例全部通过）与真实双浏览器上下文 E2E（注册、新设备登录拉取、双端新增、手动同步合并、删除传播、退出登录，无控制台错误）。桌面外壳的菜单栏、托盘、命令桥与打包通过 `mac/scripts/verify.mjs` 校验。

## 目录

```text
shiji-app/
├─ index.html              页面骨架与字体引用
├─ server.mjs              零依赖本地静态服务器
├─ manifest.webmanifest    PWA 清单
├─ sw.js                   离线缓存
├─ icon.svg                应用图标（圆角，网页/PWA/macOS）
├─ icon-maskable.svg       满版方形图标（maskable 用途）
├─ apple-touch-icon.png    iOS 添加到主屏幕图标（180）
├─ assets/fonts/           品牌字标字体子集（「时迹」两字）与 OFL 授权
├─ assets/sounds/          品牌提醒音「落印」网页 / 桌面副本
├─ brand/                  品牌母版：时印标识、字标、组合、品牌规范、声音规范与可编辑总览板 / 声音卡
├─ styles.css              设计系统、组件与响应式样式
├─ scripts/
│  ├─ build-brand-assets.mjs 生成 iOS/Android/PWA 图标与开屏图（Playwright 渲染，写入 mobile/brand/）
│  ├─ build-brand-board.mjs  渲染品牌总览板到 docs/brand/
│  ├─ build-reminder-sound.mjs 合成「落印」WAV、同步三端副本并生成波形 SVG
│  ├─ build-sound-card.mjs   渲染声音品牌卡到 docs/brand/
│  ├─ build-dmg-background.mjs 渲染 macOS 安装器盘面（mac/dmg/background.png 与 @2x）
│  └─ build-lunar-data.mjs   从 lunar-javascript 抽取农历 / 节气 / 节假日 / 黄历静态表并同步移动端
├─ src/
│  ├─ app.js               状态、渲染、事件与弹窗
│  ├─ lunar.js             农历、节气、节假日与黄历计算（零依赖，1900–2101）
│  ├─ lunar-data.js        农历 / 节气 / 节假日 / 黄历静态数据表（生成文件）
│  ├─ model.js             纯数据逻辑与校验
│  ├─ nav.js               手机底栏标签渲染与液珠滑块
│  ├─ navigation.js        项目位置校验与地图导航链接构造
│  ├─ gantt-export.js      项目甘特图 PNG 导出
│  ├─ reimbursement.js    报销支出筛选、汇总与 CSV 生成
│  ├─ reminder-sound.js   「落印」规格、Web Audio 播放与 <audio> 回退
│  ├─ markdown.js          笔记正文的 Markdown 渲染（先转义、白名单语法）
│  ├─ weather.js           天气接口、归一化与缓存（Open-Meteo）
│  ├─ ai.js                AI 配置、兼容 OpenAI 的流式调用、提示词、操作解析与对话记录
│  ├─ assistant-actions.js AI 提议操作的校验与写入（日程 / 项目 / 任务 / 账目）
│  ├─ attachments.js       笔记与账目附件校验、IndexedDB 存取与 dataURL 转换
│  ├─ speech.js            浏览器语音输入（Web Speech API）控制器
│  ├─ sync.js              同步客户端（账号请求、会话存储、错误映射）
│  ├─ sync-merge.js        同步合并纯函数（修订号、墓碑、设置与附件合并）
│  └─ icons.js             内联 SVG 图标
├─ sync-server.mjs         零依赖同步服务器（账号与 /api/sync，兼作静态托管）
├─ tests/model.test.mjs     模型单测
├─ tests/weather.test.mjs   天气模块单测
├─ tests/navigation.test.mjs 项目位置与地图导航链接单测
├─ tests/knowledge.test.mjs 笔记模型单测
├─ tests/markdown.test.mjs  Markdown 渲染单测
├─ tests/ai.test.mjs        AI 模块单测
├─ tests/assistant-actions.test.mjs 助手操作解析、确认执行与整批回滚单测
├─ tests/attachments.test.mjs 附件模块单测
├─ tests/speech.test.mjs    语音模块单测
├─ tests/sync.test.mjs      同步合并与同步服务器单测
├─ tests/gantt-export.test.mjs 甘特图导出布局与排版单测
├─ tests/nav.test.mjs      底栏标签渲染与样式唯一来源回归单测
├─ tests/reimbursement.test.mjs 账目标签与报销导出单测
├─ tests/brand.test.mjs    品牌母版、几何、字体与各端资产一致性回归
├─ tests/sound.test.mjs    提醒音规格、WAV 响度 / 频谱时序、三端副本与声音卡回归
├─ tests/dmg.test.mjs      安装器盘面、Finder 布局脚本与 DMG 构建回退回归
├─ tests/lunar.test.mjs    农历、节气、节假日、黄历与三端数据同源回归
├─ mac/                    Electron macOS 外壳、菜单栏插件与打包脚本
│  ├─ dmg/                 安装器盘面：background.html 模板与 1x / 2x 渲染图
│  └─ scripts/dmg.mjs      品牌化 DMG 构建（UDRW 挂载布局 → UDZO，含回退）
├─ mobile/                 手机端原生工程：ios/（SwiftUI + XcodeGen）、android/（Kotlin + Jetpack Compose）、harmony/（ArkTS / ArkUI Stage 模型）、brand/（图标素材）、NATIVE_SPEC.md（原生端共同契约）、harmony/ARCHITECTURE.md（鸿蒙端架构）
├─ release/mac/            macOS arm64 / x64 安装 zip 与 dmg
├─ release/mobile/         移动端发布说明（未附原生二进制）
└─ docs/                   screenshots/（README 截图）与 brand/（品牌总览板 / 声音品牌卡渲染图）
```

## 设计说明

![时迹品牌识别总览](docs/brand/brand-board.png)

- 品牌标识为「时印」：清岚绿方印里一枚几何「时」，右下朱砂点既是「寸」的末点，也是每一次记录留下的痕迹。网页开屏、PWA、iOS/Android 图标、macOS 应用与菜单栏、原生启动背景、macOS 安装器盘面共用同一几何与配色；设计说明、母版与组合规则见 [`brand/README.md`](brand/README.md)。
- 品牌提醒音为「落印」：一枚低沉的 D3 印面落下，先有极轻的纸面闷响，随后 D5「时」、A5「迹」、D6「点」三个音依次浮起，D7 与高次泛音作余晖淡出，总长 1.55 秒。网页、macOS 与 iOS / Android 共用同一份 44.1kHz / 16-bit 单声道 WAV（−16.0 LUFS，峰值 0.62）；设置里可点「试听提示音」，到点提醒与「测试提醒」各播一次，系统通知本身保持静音以免叠音。试听卡与完整规格见 [`brand/sound/README.md`](brand/sound/README.md)。
- 视觉以“纸白 + 清岚绿 + 陶色”为基调，默认「清岚」浅色主题，另提供「夜岚」深色主题：可在侧栏或「设置与数据 → 外观」一键切换，选择会随设置一起保存并同步到同账号的其他设备。清岚绿负责主操作与进度，陶色只用于落点、提醒和超支，避免整页高饱和；深色主题下改用低亮墨绿底、浅青纸面与柔化后的绿 / 陶强调色，避免夜间刺激。
- 品牌字标与开屏用 Noto Serif SC（应用内嵌「时迹」两字子集）；界面、数字和控件回到系统无衬线字体，金额使用等宽数字，账目对齐不跳动。
- 桌面端是固定侧栏 + 宽工作区，网页版移动端底部入口为总览、日历、项目、账本、知识、助手与设置，所有弹窗用原生 `<dialog>`，支持键盘 Esc 关闭、焦点回填与点击遮罩关闭；原生手机端沿用同一套配色与 5 个底栏入口（总览、日历、项目、账本、知识），助手与设置放在顶栏。
- 支持 `prefers-reduced-motion`，对动效敏感的系统设置会自动减少过渡。
- 改标识时先改 `brand/shiji-*.svg` 母版，再同步根目录 `icon.svg` / `icon-maskable.svg` 并重新生成各端资产；不要从平台 PNG 反推母版。

![落印声音品牌卡](docs/brand/sound-card.png)

```bash
# 网页/PWA + iOS + Android 图标与开屏图（需要 Playwright 与 Chromium）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:assets
# macOS icns / 菜单栏托盘（由 build-icons 生成）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:mac
# 品牌总览板 PNG（读取 brand/brand-board.html）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:board
# 「落印」WAV 母版、三端副本与波形 SVG
npm run sound:build
# 声音品牌卡 PNG（读取 brand/sound.html）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:sound
```

## 已知边界

- 默认是单设备、单浏览器使用。账号与多端同步是可选功能，需要你自己运行 `sync-server.mjs`（或把它放在能访问的主机上）；没有官方托管服务器，也没有找回密码 / 修改密码、邮箱验证或多人协作。
- 同步为整库级别的记录合并：每条记录（项目、日程、账目、笔记）按最后修改时间取较新的一方，同一记录在两台设备同时离线修改时较晚修改的覆盖较早的（不是字段级合并）；删除以墓碑传播。同步设置（月预算、外观、默认提醒、通知与提示音开关、AI 接口地址与模型）采用整体较新一方，AI API Key 与天气位置永不同步。
- 服务器以明文 HTTP 传输密码与令牌（仅适合本机 / 内网 / 私有网络或放在 HTTPS 反向代理之后）；同步服务器没有限流之外的审计、配额与自动备份，重要数据请同时保留导出的 JSON 备份。
- 提醒在应用运行时生效（浏览器页面打开，或桌面外壳在菜单栏常驻）；应用完全退出后不会触发，浏览器端需保持页面打开，系统通知需先授权。
- 提醒音「落印」遵循系统音量、静音与勿扰；浏览器需先有一次用户手势解锁音频（首次点击页面后生效），静音或限制自动播放时会退回系统默认通知声或不响；系统通知的提示音设置关闭时，系统通知本身不发声。Android 通知渠道 `shiji_reminders_chime` 的声音在创建后不可原地修改，之后更换提示音时须改用新的渠道 ID 才能在已安装设备上生效。
- 重复日程、账单导入尚未实现；日程是一次性事件，任务清单挂在项目上，但带起止日期的任务会按日期自动派生到总览和日历中（不写入 `events`，也不产生提醒；改期、清空日期、完成或删除任务后会同步变化）。甘特图只画填了起止日期的任务；没填日期的任务不会出现在时间轴上，可在项目弹窗里补日期，或点甘特图顶部的「自动排期」让它们依次落进项目周期的空档（已排期任务不会被改动）。导出是 PNG 静态图，一次导出一个项目，反映当前已排期任务和进度，不含交互；超长周期会自动换成周刻度并把图片宽度限制在 8000px 以内，字号会相应变小。
- 知识库为单设备本地笔记：栏目是自由填写的文本分组（不是树形目录）；笔记与账目的附件（照片 / 文档，每篇 / 每笔最多 8 个、单个不超过 10 MB）只保存在当前浏览器的 IndexedDB，清空站点数据、换浏览器或换设备不会带上它们，需要迁移时用导出备份或登录同步账号；Markdown 仅支持说明里列出的常用语法。
- 鸿蒙端（`mobile/harmony/`）为 ArkTS / ArkUI Stage 模型原生实现，未签名 HAP 需签名后安装；数据保存在应用沙盒 `filesDir/state.json`，与网页版、桌面版不共享本地数据，需要跨端时登录同一同步账号。
- AI 助手需要能访问你填写的接口地址（部分自建接口需允许跨域），是否可用取决于接口与模型本身；笔记 AI 的动作与结果不会自动覆盖原文，需手动点击应用；助手代办的新增日程 / 项目 / 任务 / 记账也会先显示确认卡片，不会自动写入。手机端原生（iOS / Android）也已支持对话内代办操作与笔记 AI 动作，但回复为一次性完整返回，不支持流式输出与中途停止。
- 语音输入依赖浏览器的 Web Speech API：Chrome / Edge 可用，Firefox 与部分移动浏览器不支持；识别准确度与网络由浏览器 / 系统决定。
- 金额按人民币格式显示，记账币种固定为 CNY。
- 天气依赖 Open-Meteo 公共接口，需要联网；离线时只显示缓存（30 分钟内有效，过期后仍保留旧数据并标注失败状态）。「我的位置」在浏览器端需要 https 或 localhost 且用户授权，桌面外壳已在主进程放行本应用定位权限；macOS 上首次定位可能触发系统位置服务授权。
- macOS 产物为 ad-hoc 签名（打包改完 `Info.plist` / `app.asar` 后用 `codesign --force --deep --sign -` 重签）、未公证；首次打开若提示「无法验证开发者」或「已损坏」，右键「打开」或执行 `xattr -dr com.apple.quarantine /Applications/Shiji.app`。未在真实 Mac 上启动验证，首次上机如遇问题查看 Console.app 的 `[shiji]` 日志。
- Android / iOS 原生端：iOS 最低 16.0，Android 最低 8.0（minSdk 26 / targetSdk 35）；APK 为 debug 签名，IPA 未签名（真机安装需重签）。原生端数据保存在设备本地，与网页版、桌面版不共享本地数据，需要跨端时登录同一同步账号；提醒使用系统本地通知，需要用户授权。
