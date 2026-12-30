# 时迹原生移动端规格（iOS SwiftUI / Android Jetpack Compose）

本文件是 iOS 与 Android 两个原生客户端的共同契约。两端必须独立实现，**不复用 Web 渲染层**（不出现 WebView、WKWebView、Capacitor、Web 资源加载），但数据格式、同步协议与 Web 端完全互通。Web 端源码（`shiji-app/src/model.js`、`sync-merge.js`、`sync.js`、`ai.js`、`weather.js`、`app.js`）是字段与行为的参考实现。

## 0. 目录与身份

- iOS：`shiji-app/mobile/ios/` — XcodeGen 工程（`project.yml`），源码目录 `Shiji/`，资源 `Shiji/Assets.xcassets`。工程名 `Shiji`，scheme `Shiji`，target `Shiji`，iOS 16.0+。
- Android：`shiji-app/mobile/android/` — Gradle KTS 工程，module `:app`，包名/namespace/applicationId `com.shiji.app`。minSdk 26，compileSdk 35，targetSdk 35。
- 应用显示名「时迹」，版本 `2.10.0`（iOS MARKETING_VERSION 2.10.0；Android versionName 2.10.0）。
- 品牌：标识为「时印」（清岚绿方印 + 几何「时」+ 陶色落点），主色 `#4a7663`，规范见 `shiji-app/brand/README.md`；iOS 图标取 `shiji-app/mobile/brand/ios/AppIcon.appiconset/AppIcon-512@2x.png`（1024 满版，需写 Contents.json 单尺寸 1024）；Android 图标取 `shiji-app/mobile/brand/android/res/`（mipmap + values/colors.xml + values-night/colors.xml + values/ic_launcher_background.xml，需补 mipmap-anydpi-v26/ic_launcher.xml、ic_launcher_round.xml，并声明 `monochrome` 层复用前景字形）。
- 中文界面。禁止 emoji 充当图标（用 SF Symbols / Material Icons）。

## 1. 数据模型（与 Web 端 JSON 完全一致）

整份状态一个 JSON 对象：

```json
{
  "version": 1,
  "settings": {
    "monthlyBudget": 6500,
    "theme": "light",
    "defaultReminder": 15,
    "desktopNotify": true,
    "reminderSound": true,
    "weather": { "name": "北京", "latitude": 39.9042, "longitude": 116.4074 },
    "ai": { "baseUrl": "https://api.openai.com/v1", "model": "gpt-4o-mini", "apiKey": "" }
  },
  "projects": [
    {
      "id": "p_...", "name": "作品集改版", "description": "", "color": "#3c6353",
      "status": "active", "budget": 4500, "startDate": "2026-12-15", "endDate": "2027-01-10",
      "tasks": [
        { "id": "task_...", "title": "梳理介绍文案", "done": false, "completedAt": null,
          "startDate": "2026-12-15", "endDate": "2026-12-17" }
      ],
      "location": { "latitude": 35.0116, "longitude": 135.7681, "address": "京都站", "capturedAt": 1766500000000 },
      "createdAt": 1766500000000
    }
  ],
  "events": [
    {
      "id": "e_...", "title": "晨间复盘", "date": "2026-12-23", "start": "09:30", "end": "10:15",
      "allDay": false, "reminder": 15, "projectId": null, "note": "", "done": false,
      "completedAt": null, "createdAt": 1766500000000
    }
  ],
  "transactions": [
    {
      "id": "t_...", "type": "expense", "amount": 32.5, "category": "餐饮",
      "projectId": null, "date": "2026-12-23", "note": "午饭", "createdAt": 1766500000000
    }
  ],
  "notes": [
    {
      "id": "n_...", "title": "本周复盘", "content": "## 本周\n- 完成 A\n- 进行 B",
      "collection": "工作方法", "projectId": "", "tags": ["复盘", "周记"],
      "attachments": [], "pinned": false, "createdAt": 1766500000000, "updatedAt": 1766500000000
    }
  ],
  "sync": {
    "revisions": { "p:p_...": 1766500000000 },
    "tombstones": {},
    "settingsUpdatedAt": 0
  }
}
```

字段规则（与 `src/model.js` 一致，写入时截断/校验）：

- `id`：任意非空字符串，≤80 字符，前缀 `p_`/`task_`/`e_`/`t_`/`n_`。
- 日期字符串 `YYYY-MM-DD`（校验是真实日期）；`start`/`end` 为 `HH:MM`；事件 `end <= start` 时改为 `start + 60 分钟`（上限 23:59）；`allDay` 强制 `00:00`–`23:59`。
- `project`：`name` 必填（≤60），`description` ≤300，`color` 为 `#RRGGBB`（否则 `#3c6353`），`status` ∈ `active|paused|done`，`budget` ≥0 两位小数，`startDate`/`endDate` 合法且 `endDate >= startDate`，`tasks` ≤80；任务 `title` 必填 ≤80，`startDate`/`endDate` 可空且若只有一个则对齐，`done` 布尔，`done=true` 时 `completedAt`=毫秒时间戳（取消时 null）。任务不写入 `events`；带起止日期的任务由各端 `scheduleOn` 按日期派生到总览 / 日历，见 6.2。新建任务默认取 `nextTaskRange` 建议的起止日期，仍可清空（清空后不进入日程）。`location` 可空：`{ latitude, longitude, address, capturedAt }`，`latitude` ∈ [-90,90]、`longitude` ∈ [-180,180]（有限数，WGS84），`address` trim 后 ≤120，`capturedAt` 为毫秒时间戳（非法或 ≤0 时为 0）；坐标缺失/非法时整个 `location` 视为 `null`（项目保留），旧数据缺省按 `null` 处理；详见 4.1。
- `event`：`title` 必填 ≤80，`date` 合法；`reminder` 为 null 或 0–10080 的分钟整数（0=准时，1440=提前 1 天）；`projectId` 必须是现存项目 id 否则 null；`note` ≤600；`done` + `completedAt`。
- `transaction`：`type` ∈ `expense|income`，`amount > 0` 两位小数，`category` 必须在对应分类集合内（否则落到最后一个「其他」/「其他收入」），`date` 合法，`projectId` 现存项目或 null，`note` ≤200，`tags` 最多 8 个、每个 ≤24 字符（与笔记标签同规则：空白/逗号/顿号/分号分隔、去前导 #、大小写不敏感去重），缺省 `[]`；`attachments` 最多 8 个、每条保留 `id/name/type/size/kind/createdAt` 元数据（iOS 端支持在记一笔 / 编辑账目页新增、预览与移除附件，附件文件存本机 Application Support 并随同步 `files` 与备份文件互传；Android / HarmonyOS 端暂只透传元数据；Web 端附件二进制存 IndexedDB）。
- `project.status` 中文标签：active=进行中、paused=已暂停、done=已完成。
- 支出分类：餐饮、交通、居住、购物、娱乐、医疗、学习、其他。收入分类：工资、奖金、理财、兼职、其他收入。
- 项目颜色：`#3c6353 #D96A3B #3B6E9A #6C8A5B #B4853E #8C5B7A`。
- `note`：`title` ≤120（空则「未命名笔记」），`content` ≤20000，`collection` ≤40（空显示「未分类」），`tags` 最多 8 个、每个 ≤24 字符、去掉前导 #、去重（大小写不敏感）；`attachments` 原样保留（iOS / Android / HarmonyOS 原生端均不在笔记里增删附件，只透传）；`pinned` 布尔；`updatedAt >= createdAt`。
- `settings`：`monthlyBudget`（默认 6500，≥0），`theme` ∈ `light|dark`，`defaultReminder`（默认 15，null 表示不提醒），`desktopNotify`/`reminderSound` 布尔（默认 true），`weather` 可为 null（null 时界面用默认北京 39.9042,116.4074）。
- `sync`：必须始终存在，见第 3 节。

## 2. 本地持久化与示例数据

- 状态整份 JSON 存入应用私有文件（iOS `Application Support/state.json`；Android `filesDir/state.json`），每次修改后写盘。
- 同步会话（`serverUrl`、`username`、`token`）单独存储（UserDefaults / SharedPreferences），不写进 state 文件，也不上传。
- 首次启动（无存储文件）生成示例数据：4 个项目（作品集改版/active、冬日京都旅行/active、半程马拉松计划/paused、书房焕新/done），每个 3–5 个任务并带相对今天的起止日期；今日 3 条日程（含 1 条带 15 分钟提醒、1 条全天、1 条已完成）+ 未来 2 天各 1 条；本月 6 笔账目（含 2 笔关联项目的支出 + 1 笔工资收入）；2 篇笔记（一篇含 Markdown，一篇带标签与栏目）。所有时间以启动当天为基准。
- 实现一个「当前日期」工具，日期运算按本地时区。

## 3. 同步协议（与 `sync-server.mjs` 互通）

服务器地址由用户填写（形如 `http://192.168.1.10:8787`，规范化：只接受 http/https，去掉尾部 `/`、query、hash；空地址无效）。

接口（JSON，`Authorization: Bearer <token>`）：

| 方法 | 路径 | 请求 | 响应 |
| --- | --- | --- | --- |
| POST | `/api/auth/register` | `{username,password}` | 201 `{token, user:{username,createdAt}}`；409 `user_exists` |
| POST | `/api/auth/login` | `{username,password}` | 200 `{token, user}`；401 `bad_credentials` |
| POST | `/api/auth/logout` | Bearer | `{ok:true}` |
| GET | `/api/auth/me` | Bearer | `{user, version, updatedAt}` |
| GET | `/api/sync` | Bearer | `{version, updatedAt, state|null, files}` |
| POST | `/api/sync` | Bearer `{state, files:{}}` | `{version, updatedAt, state, files}` |

错误响应 `{error, code}`，直接显示 `error` 给用户。用户名 2–24 位中文/字母/数字/下划线/短横线；密码 8–128 位；超时 30 秒。

**客户端同步状态维护**（与 `src/sync-merge.js` 等价）：

- `revisions` 键为 `p:<id>`、`e:<id>`、`t:<id>`、`n:<id>`；值毫秒时间戳。新建/修改记录：该键 = 当前时间。删除记录：移除记录并把 revisions 键删除，`tombstones[key] = 当前时间`。记录修改后若存在同一键的 tombstone 且 tombstone ≤ revision，则删掉 tombstone。
- 读取/导入/合并后执行 ensure：缺少 revision 的记录补 `revision = createdAt`；tombstone ≤ 现有 revision 则移除；tombstones 最多 5000 条（保留时间戳最大的）。
- 设置改动：若「可同步设置子集」发生变化，`settingsUpdatedAt = 当前时间`。可同步设置子集 = `{monthlyBudget, theme, defaultReminder, desktopNotify, reminderSound, ai:{baseUrl, model}}`。
- 变更检测用稳定序列化指纹（键排序、无空格的 JSON 字符串）对比快照；本地编辑后调用 stamp，同步合并应用后重置基线、不 stamp。
- 上传 payload：`state = {projects, events, transactions, notes, settings: 可同步设置子集, sync}`，`files: {}`。服务器会与云端合并后返回合并后的完整 state（同样格式）+ files，客户端应用：
  - `projects/events/transactions/notes/sync` 用返回的；
  - `settings` 取返回的可同步设置子集 + `ai.baseUrl/model`，但保留本机 `ai.apiKey` 与本机 `weather` 位置；
  - 落盘、重置指纹基线。
- 登录/注册成功后立即「推送本地状态并应用返回的合并结果」（登录流程：先 POST `/api/sync` 用本地 state 合并；若返回 state 为空则先 GET 再推送，任一顺序只要最终应用服务器返回结果）。
- 「立即同步」= 同样的 POST；退出登录 = 调用 `/api/auth/logout`（失败也清本地会话）。
- token 失效（401）时提示重新登录并清 token。

## 4. 天气（Open-Meteo，无密钥）

- 当前：`https://api.open-meteo.com/v1/forecast?latitude=LAT&longitude=LON&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=5`
- 地理编码：`https://geocoding-api.open-meteo.com/v1/search?name=城市名&count=1&language=zh&format=json` → 取 `results[0]` 的 `name/latitude/longitude`。
- 天气代码中文描述与图标映射照抄 `src/weather.js` 的 CODE_TABLE：0 晴 / 1 大部晴朗 / 2 多云 / 3 阴 / 45 雾 / 48 冻雾 / 51 小毛毛雨 / 53 毛毛雨 / 55 大毛毛雨 / 56–57 冻毛毛雨 / 61 小雨 / 63 中雨 / 65 大雨 / 66–67 冻雨 / 71 小雪 / 73 中雪 / 75 大雪 / 77 米雪 / 80 小阵雨 / 81 阵雨 / 82 强阵雨 / 85–86 阵雪 / 95 雷阵雨 / 96–99 雷阵雨伴冰雹 / 其他「天气」。
- 显示：当前温度（大号，℃，四舍五入）+ 描述 + 体感/湿度/风速；5 天（今天起）每日：星期、最高/最低温、降水概率、图标。
- 缓存 30 分钟（本地存储，缓存键 `shiji.weather.v1` 语义）；断网/失败时保留上一次数据并在卡片上提示「离线数据」/错误文案。手动刷新按钮。默认位置北京（39.9042,116.4074）。设置中可输入城市名 → 地理编码 → 保存为 `settings.weather`；可恢复默认北京。

## 4.1 项目位置与地图导航（WGS84）

- 入口：Web 在项目编辑弹层内（项目详情点「编辑项目」进入）；iOS / Android 在项目详情页内（「项目位置」区块）。
- 采集：用户点「获取当前位置」（Android 文案「获取当前实时位置」）才读取一次实时定位（高精度、不缓存旧坐标；Web 为 `enableHighAccuracy: true, timeout: 15000, maximumAge: 0`；iOS `kCLLocationAccuracyBest` + 15 秒超时；Android 单次实时定位 + 15 秒超时；无权限先请求，被拒提示）。失败文案：权限被拒「定位权限未开启，请在系统设置里允许时迹使用位置」；超时「定位超时，请稍后重试」；其他「暂时无法获取位置，请检查系统定位服务」。Web 不做反地理编码，位置名称由用户手填或留空；iOS / Android 定位成功先保存坐标与采集时间（名称留空），再用系统 Geocoder / CLGeocoder 异步回填位置名称（仅当坐标未变且名称为空时写入，失败或超时留空，不阻塞定位）。
- 展示与编辑：定位成功后显示位置名称（空则「已记录位置」）/ 6 位小数坐标 / 采集时间（`MM-dd HH:mm`）与位置名称输入（≤120）。名称编辑：原生即时保存；Web 随编辑表单保存。「重新定位」更新坐标与采集时间：Web 保留已填名称；iOS / Android 清空旧名称并尝试用逆地理编码回填。「清除位置」：Web 只改当前草稿、保存才写回；原生立即清除。「选择导航」在已有位置时可用。
- 定位回调防串：页面/弹层关闭或重新进入后，之前未返回的定位回调必须作废，不能写入新草稿或其他项目；定位进行中按钮禁用并显示「正在定位…」。
- 导航链接（点「选择导航」弹出五个提供商；iOS 为 Apple 地图 / 高德 / 百度 / 腾讯 / Google；Android 无 Apple 地图，用「系统地图」`geo:{lat},{lng}?q={lat},{lng}({name})` 替代 Apple；Web 为高德 / 百度 / 腾讯 / Apple / Google。坐标一律 WGS84、保留 6 位小数；`name` 取位置名称，空则「项目位置」，并做 URL 编码，名称中的 `,`、`|`、`&` 等不能破坏参数结构）：
  - 高德：`https://uri.amap.com/navigation?to={lng},{lat},{name}&mode=car&policy=1&coordinate=wgs84&callnative=1&src=shiji`
  - 百度：`https://api.map.baidu.com/direction?destination=latlng:{lat},{lng}%7Cname:{name}&mode=driving&coord_type=wgs84&output=html&src=webapp.shiji`
  - 腾讯：`https://apis.map.qq.com/uri/v1/routeplan?type=drive&to={name}&tocoord={lat},{lng}&coord_type=1&policy=0&referer=shiji`（`coord_type=1` 为 GPS/WGS84）
  - Apple（iOS / Web）：`https://maps.apple.com/?daddr={lat},{lng}&dirflg=d`
  - Google：`https://www.google.com/maps/dir/?api=1&destination={lat},{lng}&travelmode=driving`
- 打开方式：iOS `UIApplication.open`，Android `Intent.ACTION_VIEW`（失败提示「未找到可打开的地图应用」），Web 用新标签打开 https，Electron 外壳经 `windowOpenHandler` 交给系统浏览器。非法坐标不打开链接：Web 提示「暂时无法打开导航，请稍后重试。」，原生静默不打开。
- 参考实现：Web 端 `src/model.js`（`normalizeProjectLocation`）与 `src/navigation.js`（`NAV_PROVIDERS` / `navigationUrl` / `navigationName` / `formatProjectCoords`）；iOS `Models.swift`（`ProjectLocation`）、`ProjectGeo.swift`（`MapProvider` / `ProjectGeo` / `ProjectLocationProvider` / `ProjectReverseGeocoder`）；Android `Data.kt`（`ProjectLocation` / `normalizeProjectLocation`）、`ProjectLocation.kt`（`NaviApp` / `navigationUrl` / `locateCurrentProjectPosition`）。

## 5. AI 助手

- 配置：`ai.baseUrl`（默认 `https://api.openai.com/v1`）、`ai.model`（默认 `gpt-4o-mini`）、`ai.apiKey`（可选，只存本机）。
- 端点：`baseUrl` 若已以 `/chat/completions` 结尾则原样，否则加 `/chat/completions`。请求 `POST`，`Content-Type: application/json`，有 key 时 `Authorization: Bearer <key>`。Body：`{model, messages:[{role,content}], stream:false}`（非流式即可）。解析 `choices[0].message.content`（字符串数组兼容）。
- 系统提示（中文，简洁）：`你是「时迹」里的中文 AI 助手，帮助用户整理笔记、规划日程和项目、管理日常安排。回答简洁、具体、可执行，使用 Markdown。`
- 对话保存在本机（最多 60 条消息），「清除」清空。未配置（baseUrl 或 model 为空）时显示引导去设置。快捷提示：`帮我规划今天剩下的时间`、`总结我选中的笔记，提炼要点`、`把选中的笔记整理成行动清单`。回复可复制、可存为笔记（标题取首行/前 20 字，正文为回复内容）。
- 设置里的「测试连接」：发一条短消息 `ping` 到同一端点，显示成功/失败原因。
- 可执行操作（确认后写入）：`create_event`（新增日程与提醒，默认日期今天、09:00–10:00，可关联项目）、`create_project`（新建项目，自动排期任务）、`add_task`（给项目添加任务；无日期时回退 `nextTaskRange` 自动排期并进入日程）、`complete_task`（完成任务）、`create_transaction`（记一笔账）。任一步失败整批放弃；确认卡片展示操作摘要。

## 6. 日程提醒

- `reminderAt(event) = 事件基准时间 - reminder 分钟`；全天事件基准为当天 09:00，否则为 `start`；`reminder == null` 不提醒。提醒只作用于 `events` 里的日程：任务派生的待办条目 `reminder` 恒为 `null`，不排系统提醒、不计入提醒中心与角标。
- iOS：`UNUserNotificationCenter` 本地通知；Android：`AlarmManager` + `BroadcastReceiver` + `NotificationChannel`（POST_NOTIFICATIONS 运行时权限，API 33+）。每次启动、状态变更后重排全部提醒（先取消旧的再按 upcoming/全部事件排）。权限未授予时设置里开关提示去系统设置；iOS/Android 均用 `desktopNotify` 作为「系统通知」开关、`reminderSound` 控制声音。提醒音默认是品牌音「落印」：iOS 引用 Bundle 内的 `shiji-reminder.wav`，Android 用独立渠道 `shiji_reminders_chime` + `R.raw.shiji_reminder`；`reminderSound=false` 时不播放品牌音，通知仍照常弹出。规范见 `brand/sound/README.md`。

## 6.1 农历、节气、节假日与黄历

- **数据同源**：iOS `Shiji/LunarData.json`（随 target 打包）与 Android `app/src/main/assets/lunar_data.json` 由 `shiji-app/scripts/build-lunar-data.mjs` 生成，内容与网页端 `src/lunar-data.js` 完全一致；`shiji-app/tests/lunar.test.mjs` 会校验三端 JSON 逐字节同源。两端只读这份 JSON，不联网、不引入第三方历法库。
- **覆盖范围**：农历、节气、黄历覆盖 1900-01-01 至 2101-12-31（数据表内部含 1899 年冬至与 2101 年节气用于相邻节气查询）；节假日为 2001–2027 年安排。表外日期 `supported=false`、`lunar=null`、`almanac=null`，仍返回星期、节假日（若有）、节日与相邻节气；界面应显示公历信息并提示「农历数据未覆盖」。
- **入口**：`lunarDayBrief(date)` 返回轻量信息（月历格 / 周视图用）；`lunarDayFull(date)` 在轻量信息上附加 `almanac`（日面板 / 黄历卡用）；`lunarDate(date)` 只取农历；`isLunarSupported(date)` 判断范围。非法日期（空、格式不符、2 月 30 日等）返回 `null`。
- **轻量字段**：`date`、`weekday`(0=周日…6=周六)、`weekdayName`、`supported`、`lunar{year,month,day,isLeap,yearGanZhi,zodiac,monthGanZhi,dayGanZhi,monthName,monthLabel,dayName,text}`、`term`、`prevTerm/nextTerm{name,date,days}`、`solarFestivals`、`lunarFestivals`、`lunarOtherFestivals`、`festivals`（三者去重合并）、`holiday{name,isWork}`、`isRest`、`isWorkday`、`badge`（`休` / `班` / 空）、`shortLabel`。
- **`shortLabel` 优先级**：节气 > 节假日名 > 公历节日 > 农历节日 > 其他农历节日（寒食 / 春社 / 秋社）> 农历初一显示月名（正月 / 二月…冬月 / 腊月，闰月加「闰」）> 农历日名（初一…三十）。`isRest`：有节假日安排时取 `!isWork`，否则周六 / 周日为休息；`badge` 仅在节假日安排表内出现。
- **节日补充**：除夕按「腊月廿九 / 三十且次日进入下一农历年」判定；寒食节为清明前一日；春社 / 秋社为立春 / 立秋后第 `40 + (4 - 当日日干序)` 天（日干序为 0..9，负值加 10）。闰月不套用农历节日表。
- **干支算法**：日干支 `offset = floor(UTC 正午 JDN) - 11`，`dayGan = offset mod 10`，`dayZhi = offset mod 12`（mod 结果归一到 0..9 / 0..11）；年干支以立春（每年第 3 个节气）为界，立春前用上一年；月干支以 12 个「节」（立春、惊蛰、清明、立夏、芒种、小暑、立秋、白露、寒露、立冬、大雪、小寒）为界，立春后为正月（`monthIndex=0`），小寒后、立春前为第 11 月，大雪后、小寒前为第 10 月；`monthGan = (monthIndex + ((yearGan % 5 + 1) * 2) % 10) % 10`，`monthZhi = (monthIndex + 2) % 12`。农历年的 `yearGanZhi` 与生肖按农历年 `(lunarYear - 4)` 取，与月 / 日干支的立春年可能不同。
- **黄历字段**（`almanac`）：`dayGanZhi`、`monthGanZhi`、`yi[]`、`ji[]`、`jiShen[]`、`xiongSha[]`、`chong`（冲支）、`chongGan`、`chongGanTie`、`chongShengXiao`、`chongDesc`（如 `(戊辰)龙`）、`sha`、`tianShen`、`tianShenType`（黄道 / 黑道）、`tianShenLuck`（吉 / 凶）、`zhiXing`（建除十二神）、`naYin`、`pengZuGan`、`pengZuZhi`、`xi`、`fu`、`fuAlt`、`cai`、`yangGui`、`yinGui`、`tai`、`monthTai`（闰月为空）、`taiSui`、`taiSuiMonth`、`taiSuiYear`、`xiu`、`xiuLuck`、`wuXingGan`、`wuXingZhi`。取值与网页端 `src/lunar.js` 逐字段一致，参考用例见 `tests/lunar.test.mjs`（2026-12-26、2026-12-22、2026-10-01、2025-07-25）。
- **显示**：月历格依次为公历日、农历 / 节气 / 节日（`shortLabel`）、休 / 班徽标、日程条目；今日与选中态沿用原样式。日面板在标题下展示黄历卡：农历（含年 / 月 / 日干支与生肖）、节气与相邻节气倒计时、休 / 班状态、宜 / 忌 chips、冲煞 / 值神 / 建除 / 纳音 / 星宿 / 五行 / 彭祖百忌 / 方位 / 胎神 / 太岁，可折叠「更多」。周视图在日期下显示农历，并在周列表下方附当天黄历摘要。所有黄历文案标注「传统民俗参考」。
- **数据表结构**（便于原生实现）：`minYear=1900`、`maxYear=2101`、`years[203]`（每年农历编码）、`cny[203]`、`terms[203]`（每年 24 节气日序，`terms[0]` 为 1899 年）、`holidays`（`yyyy-MM-dd -> [name, isWork]`，894 条）、`solarFestivals`、`lunarFestivals`、`lunarOtherFestivals`、`dayYiJi` / `dayShenSha` 压缩字符串、`yiJi` / `shenSha` 字典、`gan` / `zhi` / `shengXiao` / `chong` / `chongGan` / `chongGanTie` / `sha` / `tianShen` / `tianShenType` / `tianShenTypeLuck` / `zhiTianShenOffset` / `zhiXing` / `naYin` / `pengZuGan` / `pengZuZhi` / `wuXingGan` / `wuXingZhi` / `position*` / `xiu` / `xiuLuck` 等查表。若原生端不方便解析压缩串，可在构建脚本里改为直接输出展开后的映射（但需同步更新网页端读取逻辑）。

## 6.2 待办进入日程（任务派生日程）

- **派生，不落库**：任务仍只存在于 `project.tasks`；总览 / 日历 / 月格 / 周视图 / 日面板展示的「安排」由 `scheduleOn(state, date)` 在渲染时合并当日 `events` 与带日期的任务，不向 `events` 写入任务副本，不修改 `state`，不影响同步、导入导出、备份与提醒。
- **任务日期区间**：`startDate`/`endDate` 只填一端时按单日处理（`start = end`，或 `start = end`）；两端都有且 `end < start` 时收敛为 `start = end = startDate`；两端都空则任务不进入任何一天。
- **`ScheduleItem` 字段**：`kind`（`'event' | 'task'`）、`id`、`date`、`title`、`allDay`、`start`、`end`、`reminder`、`projectId`、`note`、`done`、`completedAt`、`createdAt`、`eventId`、`taskId`。事件条目 `eventId = event.id`、`taskId = null`，其余字段沿用事件；任务条目 `id = "task:${project.id}:${task.id}"`、`eventId = null`、`taskId = task.id`、`allDay = true`、`start = "00:00"`、`end = "23:59"`、`reminder = null`、`projectId = project.id`、`note = ""`、`createdAt = project.createdAt || 0`。
- **排序契约**：组 0 = 全天事件（按 `title` 升序，`title` 再按 `id` 升序）；组 1 = 任务（按 `title` 升序，`title` 再按 `id` 升序）；组 2 = 定时事件（按 `start` 升序，再 `title` 升序，再 `id` 升序）。事件之间的相对顺序保持与旧 `eventsOn` 一致。
- **显示**：任务条目的时间位显示「待办」而非具体时间，附项目色点与项目名；不显示提醒 chip、不显示 note、不带提醒铃铛；`is-task` 样式做克制区分（虚线左边框 / 待办色），不改变事件条目外观。总览标题 / 计数 / 空态、日历「本月 N 项安排」都按合并后的安排统计，任务计入总数。
- **交互**：任务勾选切换任务 `done` 与 `completedAt`（写入项目，完成时间戳与项目详情一致，再次勾选恢复未完成）；点击任务打开该任务的编辑界面（Web 打开项目弹窗并滚动聚焦任务标题；iOS/Android/Harmony 打开对应任务编辑页并带 projectId + taskId）。事件勾选/点击仍走原日程逻辑。
- **AI `add_task`**：项目名称 + 任务标题必填，`startDate`/`endDate` 可选；未给日期时按 `nextTaskRange(tasks, project.startDate || today, project.endDate || today + 30 天)` 自动落期（接在已排期任务之后，避开无日期任务；找不到可用区间时才保持 null）；给日期时按给定值（单端对齐、反向收敛），写入后任务立即出现在日程中。
- **参考实现**：Web `src/model.js` 的 `scheduleOn` / `eventsOn`，`src/assistant-actions.js` 的 `add_task`，`src/app.js` 的 `eventOpenAttrs` / `eventToggleAttrs` / `taskDateText`；Android `Data.kt` 的 `ScheduleItem` / `scheduleOn` / `scheduleUpcoming` / `nextTaskRange` 与 `Cards.kt` 的 `ScheduleRow`；iOS `Models.swift` 的 `ScheduleItem` / `scheduleOn` / `scheduleUpcoming` / `nextTaskRange` 与 `Rows.swift` 的 `ScheduleRow`；Harmony `entry/src/main/ets/core/Models.ets` 的 `ScheduleItem` 与 `core/Normalize.ets` 的 `scheduleOn` / `scheduleUpcoming`。

## 7. 页面与功能

底栏 5 个 tab：**总览、日历、项目、账本、知识**；每个页面顶栏右侧：**助手**（气泡图标）与**设置**（齿轮图标）。底部导航上方悬浮「+」快捷新建 FAB（弹出面板：新建日程 / 记一笔 / 新建项目 / 新建笔记）。

1. **总览**：顶部日期与副标题；天气卡（见 4）；今日安排卡（`scheduleOn` 合并当日日程与项目待办：时间位 / 「待办」、标题、项目色点、完成勾选、点开编辑；计数含任务；空态文案，右上 + 新建）；近 7 天安排 / 即将到来同样使用 `scheduleOn` / `scheduleUpcoming`；本月账目卡（本月支出/收入、预算进度条，超支用 accent 色；支出分类占比最多 5 类 + 条形）；项目进度卡（项目名、状态、进度条、任务 x/y、已花费/预算），点进项目详情。
2. **日历**：月视图，周一起始（表头 一 二 三 四 五 六 日），可切换月份、回到今天；每格显示公历日、农历 / 节气 / 节日与法定节假日「休 / 班」徽标，有安排（日程或待办任务）的日期显示圆点/条目；选中日期下显示当天安排（日程与待办）、当天黄历卡与当天账目；点日期/「+」在该日新建日程；日程可勾选完成、点开编辑/删除，任务可勾选完成、点开任务编辑；月 / 周计数标题用「安排」并包含任务。黄历字段、算法、覆盖范围与显示规则见 6.1。
3. **项目**：列表卡片（名称、状态标签、描述摘要、进度条、任务 x/y、已花/预算，超预算变 accent），右上 + 新建；详情：编辑/删除项目、状态、预算、起止日期、进度、任务清单（勾选、显示「完成于 HH:mm」、添加/编辑/删除任务，任务含起止日期；新建任务默认取 `nextTaskRange` 建议日期，编辑旧任务保留原日期，清空仍允许）、甘特图（横向可滚动：项目条 + 各任务条 + 今天竖线），甘特图区块可「导出甘特图」为 PNG 图片（文件名 `甘特图_{项目名}_{today}.png`，通过系统分享或保存）。新建/编辑表单：名称、描述、状态、颜色 6 选 1、预算、起止日期。项目位置（见 4.1）：Web 在项目编辑表单里提供「项目位置」区；iOS / Android 在项目详情页提供「项目位置」区。均可「获取当前位置」、手填位置名称，定位后「选择导航」/「重新定位」/「清除位置」。
4. **账本**：月份切换；本月支出/收入/预算剩余汇总；搜索框（备注/分类/项目/标签）与项目筛选；按日期分组的账目列表（分类、备注、标签 chip、金额、项目）；+ 记一笔/编辑/删除：类型（支出/收入）、金额、分类、日期、关联项目、备注、标签（iOS 端另有「附件」区：添加照片 / 文件、缩略图、Quick Look 预览、移除，每笔最多 8 个、单个 ≤ 10 MB；Android / HarmonyOS 端当前只有透传的元数据、无附件编辑区），列表行在账目有附件时显示回形针与数量；支出构成环形图（自绘 Canvas / SwiftUI Shape）；「报销明细」：按起止日期与标签筛选支出，实时显示笔数与合计，导出 UTF-8 CSV（列：序号,日期,分类,项目,标签,备注,金额（元）,附件；末行合计；附件列按顿号拼接文件名；文件名 `报销明细表_{from}_{to}[_{tag}].csv`）。
5. **知识**：搜索框；栏目筛选 chips（全部 + 各栏目）；标签 chips；排序（最近更新 / 最近创建 / 标题排序）；置顶优先；列表项（标题、摘要、栏目、标签、日期）；新建/编辑页：标题、栏目（建议列表 + 自定义）、标签（逗号/空格分隔或 chips）、关联项目、正文、Markdown 预览切换、置顶、删除；简单 Markdown 渲染（标题、无序/有序列表、引用、代码块、行内代码、粗体、斜体、删除线、链接、分隔线）。
6. **助手**：见 5。
7. **设置**：分区
   - 日程：月度预算、默认提醒（不提醒/准时/提前 5/15/30 分钟/1/3 小时/1 天）、系统通知开关、提示音开关；
   - 天气：当前城市、输入城市名查询并保存、恢复默认北京；
   - AI 助手：接口地址、模型、API Key（安全输入）、测试连接；
   - 账号与多端同步：服务器地址、用户名、密码、登录、注册、退出、立即同步；显示登录用户、最近同步状态与时间；注明「API Key 与天气位置只留在本机」；
   - 数据：导出 JSON（系统分享）、导入备份（选择 JSON 文件，整库替换，带确认；校验必须有 projects/events/transactions 数组）、恢复示例数据、清空全部数据（确认）。
8. 所有编辑表单都需要「取消 / 保存」；删除需确认；金额输入数字键盘；列表空态给中文说明。

## 8. 视觉

默认「清岚」浅色主题 + 可选「夜岚」深色主题（与 Web 端 `styles.css` 的 `:root` / `:root[data-theme="dark"]` 一一对应，两套色值如下）：
浅色：bg `#f6f9f7`，surface/card `#ffffff`，bg-soft `#ebf1ee`，ink `#25322c`，ink-soft `#4b5b54`，muted `#5e6f67`，muted-2 `#8c9c94`，line `rgba(37,50,44,0.10)`，line-strong `rgba(37,50,44,0.20)`，primary `#4a7663`，primary-soft `#e4efe9`，primary-ink `#ffffff`，accent `#a86045`，accent-strong `#8a4a32`，accent-soft `#f6e9e2`，blue `#4a7288`，blue-soft `#e8f0f4`，green `#4b7f62`，green-soft `#e7f1ea`，gold `#8a6e3a`，gold-soft `#f4eee1`，violet `#776a96`，violet-soft `#efecf6`，red `#a95850`，red-soft `#f7e8e5`，hero `#edf5f1` 底、`#25322c` 字。
深色：bg `#141a17`，surface/card `#1a211e`，bg-soft `#1e2622`，ink `#e7eee9`，ink-soft `#beccc4`，muted `#97a8a0`，muted-2 `#788a81`，line `rgba(231,238,233,0.12)`，line-strong `rgba(231,238,233,0.24)`，primary `#8bc0a8`，primary-soft `#20322a`，primary-ink `#0f211a`，accent `#d89a7f`，accent-strong `#e4b29a`，accent-soft `#33241e`，blue `#90b4ca`，blue-soft `#1d2a32`，green `#8fc2a4`，green-soft `#1e2e25`，gold `#cbb17c`，gold-soft `#2c271c`，violet `#b3a8cc`，violet-soft `#272333`，red `#de9b91`，red-soft `#33211f`，hero `#1d2622` 底、`#e7eee9` 字。
品牌标识（logo 方印）在两套主题下都保持常量：底色 `#4a7663`、字形 `#fffefb`、落点 `#c88061`。

- 卡片圆角 16，内边距 16；间距 8/12/16/20；页面水平边距 16。
- 字体用系统字体，数字用等宽数字（iOS `.monospacedDigit()`；Android `FontFeatureSettings "tnum"`）。标题字号：页面大标题 24–28 bold，卡片标题 15–17 semibold，正文 14–15，辅助 12–13。
- 主按钮 filled primary，次按钮 tonal primary-soft，危险操作 accent/red。
- 动效克制（0.15–0.25s）；不引入第三方动画库。
- 主题由 `settings.theme`（`"light"` / `"dark"`，默认 `"light"`）驱动，不跟随系统；设置页「外观」提供「浅色 · 清岚」（米白纸面、墨绿主色，白天清爽柔和）与「深色 · 夜岚」（低亮墨绿底，夜间专注不刺眼）两个选项，切换即时生效并随设置持久化、同步。主题色板由各端 `Theme` 统一提供（见上）。

## 9. 平台实现注意

**iOS**
- `project.yml`（XcodeGen）：
  - `options: { bundleIdPrefix: com.shiji, deploymentTarget: { iOS: "16.0" } }`
  - target `Shiji` type application platform iOS，sources `Shiji`，`PRODUCT_BUNDLE_IDENTIFIER: com.shiji.app`，`MARKETING_VERSION: 2.10.0`，`CURRENT_PROJECT_VERSION: 15`，`INFOPLIST_FILE: Shiji/Info.plist`，`ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`，`SWIFT_VERSION: 5.0`，`GENERATE_INFOPLIST_FILE: NO`，`TARGETED_DEVICE_FAMILY: "1,2"`。scheme 自动生成。
- `Info.plist`：CFBundleDisplayName 时迹、CFBundleName Shiji、CFBundleShortVersionString 2.10.0、CFBundleVersion 1、CFBundleExecutable $(EXECUTABLE_NAME)、CFBundleIdentifier $(PRODUCT_BUNDLE_IDENTIFIER)、UILaunchScreen `{ UIColorName: LaunchBackground }`、UISupportedInterfaceOrientations（iPhone 竖屏 + iPad 全向）、NSAppTransportSecurity `{ NSAllowsArbitraryLoads: true }`（同步服务器可能是局域网 http）。
- Assets.xcassets：`AppIcon.appiconset`（Contents.json：单尺寸 1024×1024，filename `AppIcon-1024.png`）+ `LaunchBackground.colorset`（light #f6f9f7 / dark #141a17）+ 可选 `AccentColor.colorset`。
- 状态管理：`@MainActor final class AppStore: ObservableObject`，`@Published var state: AppState`，JSON 编解码用 `Codable`（未知字段允许丢弃，但已知字段名严格）。网络 `URLSession` + async/await，所有失败给中文提示。
- 文件结构与命名自定，但代码要能一次通过 `xcodebuild`（Swift 5，避免 Swift 6 并发检查报错：不要给类加奇怪注解、避免 `Sendable` 冲突）。

**Android**
- 依赖：AGP `8.7.3`（Gradle 8.9+），Kotlin `2.0.21` + `org.jetbrains.kotlin.plugin.compose`，Compose BOM `2024.12.01`（`androidx.compose.material3:material3`、`material-icons-extended`、`androidx.activity:activity-compose:1.9.3`、`androidx.lifecycle:lifecycle-runtime-ktx:2.8.7`、`androidx.core:core-ktx:1.15.0`、`androidx.core:core-splashscreen:1.0.1`、`kotlinx-coroutines-android:1.9.0`）。`compileOptions` / `kotlinOptions` 均 Java 17。`gradle.properties`：`android.useAndroidX=true`、`android.nonTransitiveRClass=true`、`org.gradle.jvmargs=-Xmx2g -Dfile.encoding=UTF-8`。**不提交 gradle wrapper**（CI 用 gradle 命令）。
- Manifest：`android.permission.INTERNET`、`android.permission.POST_NOTIFICATIONS`；`android:usesCleartextTraffic="true"`；application `android:name=".ShijiApplication"`（创建通知渠道）；MainActivity exported=true + launcher intent，主题 `Theme.Shiji.Starting`。
- 主题：`values/themes.xml` 定义 `Theme.Shiji.Starting`（parent `Theme.SplashScreen`，`windowSplashScreenBackground=@color/splash_background`、`postSplashScreenTheme=@style/Theme.Shiji`）与 `Theme.Shiji`（parent `android:Theme.Material.Light.NoActionBar`）。MainActivity `installSplashScreen()` 后再 `setContent`。
- JSON：`org.json.JSONObject/JSONArray`（Android 内置）手写解析/序列化；数值统一 `Long`（毫秒时间戳）/`Double`。
- 本地状态用 `StateFlow`/`mutableStateOf` 持有一个不可变 `AppState` data class；写盘 `Dispatchers.IO`。
- 图标：`mipmap-anydpi-v26/ic_launcher.xml` + `ic_launcher_round.xml` 自适应图标引用 `@color/ic_launcher_background` 与 `@mipmap/ic_launcher_foreground`，并用 `monochrome` 层复用前景字形（Android 13+ 主题图标）；亮/暗 `values/colors.xml`、`values-night/colors.xml` 用品牌目录里的文件。
- 需要能通过 `gradle :app:assembleDebug`（无签名配置，debug 默认签名即可）。

## 10. 验收

- 无 WebView/Capacitor/网页资源加载代码。
- state JSON 结构能被 `sync-server.mjs` 的 `normalizeState` 接受；POST `/api/sync` 后返回内容与本地一致。
- 核心流程：新建项目 → 加任务（新建任务默认带 `nextTaskRange` 日期）→ 任务自动出现在总览 / 日历对应日期（显示「待办」与项目色，跨日任务每天出现）→ 在总览或日历勾选任务同步到项目详情并可取消 → 点击任务打开任务编辑（Web 定位到项目弹窗中的任务）→ 清空任务日期后从日程消失 → 新建日程（带提醒）→ 记一笔 → 新建笔记 → 重启数据仍在；日程提醒、搜索、导入导出、同步不受任务派生影响。
- 项目位置：编辑项目 → 获取当前位置（授权/拒绝两种路径都要有中文提示）→ 手填位置名称 → 选择导航能打开对应地图链接 → 保存后重开回显，重启后仍在；旧项目（无 `location`）正常读写。
- 代码写完后自查编译错误（iOS 无本地 Xcode，CI 会编译；Android 本地有 JDK/Gradle 可用于验证）。
