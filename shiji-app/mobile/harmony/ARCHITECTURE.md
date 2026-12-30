# 时迹鸿蒙端架构（ArkTS / ArkUI Stage 模型）

本目录是「时迹」的 HarmonyOS 原生客户端。它不复用 Web 渲染层，数据格式、同步协议、
AI 与天气接口和 Web / macOS / iOS / Android 端完全互通（见 `../NATIVE_SPEC.md`）。

- 包名 `com.shiji.app`，显示名「时迹」，版本 2.10.0（versionCode 2100000）。
- 入口 `entry` 模块，UIAbility `EntryAbility`，单页 `pages/Index`（自绘顶栏 / 底栏 / 路由栈）。
- 最低 API 12（`5.0.0(12)`），目标 API 24（`6.1.1(24)`），工具链 DevEco / CLI Tools 6.1.1.280。
- 持久化：`context.filesDir/state.json`（与 Web 端 `shiji.app.v1` 结构一致），同步会话单独存
  `sync-session.json`，天气缓存存 `weather-cache.json`，提醒日志存 `reminder-log.json`。

## 目录

```
mobile/harmony/
  AppScope/                         应用级配置与图标
  build-profile.json5  oh-package.json5  hvigorfile.ts  hvigor/hvigor-config.json5
  entry/
    build-profile.json5  oh-package.json5  hvigorfile.ts
    src/main/module.json5
    src/main/ets/
      entryability/EntryAbility.ets  生命周期：初始化 Store、加载页面、前后台保存
      pages/Index.ets                根组件：顶栏、底栏、FAB、路由栈、页面分发
      core/                          纯逻辑（无 UI）：
        Models.ets                   领域模型接口 + 常量
        DateUtils.ets                日期 / 时间 / 金额 / 提醒时间工具
        Json.ets                     动态 JSON 读取助手（Record<string, Object>）
        Normalize.ets                规范化、空状态、统计与查询
        Seed.ets                     首次启动示例数据
        Store.ets                    持久化 + 响应式版本号 + 所有写操作
        Lunar.ets                    农历 / 节气 / 节假日 / 黄历（数据在 rawfile/lunar_data.json）
        SyncMerge.ets                同步合并算法（对应 src/sync-merge.js）
        Sync.ets                     同步会话与 HTTP 客户端（/api/auth/*、/api/sync）
        Weather.ets                  Open-Meteo 天气、地理编码、逆地理编码、缓存
        AiClient.ets                 OpenAI 兼容 Chat Completions（非流式）
        Reminders.ets                提醒调度、通知、品牌提示音、提醒日志
        Gantt.ets                    甘特图布局（buildGanttLayout / autoScheduleTasks / projectDateRange）
        ProjectGeo.ets               项目位置（定位、逆地理、导航链接）
        Reimbursement.ets            报销明细 CSV 导出
        Markdown.ets                 Markdown → 轻量块模型（标题 / 列表 / 引用 / 代码 / 段落）
      common/
        Theme.ets                    颜色 token（浅 / 深色）与字体常量
        Icons.ets                    图标路径数据（由 src/icons.js 生成）
        Components.ets               共享组件：Icon / PageHeader / Card / SectionTitle / Pill / EmptyState / PrimaryButton / GhostButton / ListRow / Divider
        Nav.ets                      Route / Routes / Nav（push / back / toast）与 confirmAction
      views/                         各页面组件（见下方「路由与页面」）
    src/main/resources/
      base/element/*.json  base/media/*  base/profile/main_pages.json
      rawfile/lunar_data.json  rawfile/shiji-reminder.wav
```

## ArkTS 约束（必须遵守）

1. 只用 `.ets` 文件。禁止 `any` / `unknown` / `var` / 对象展开 `{...obj}` / `delete` / `for...in` /
   结构化类型 / 对象字面量无类型（先声明 interface 或 class，再写 `const x: T = { ... }`）。
2. 动态 JSON 一律用 `core/Json.ets` 的 `asRecord / str / num / bool / rec / arr` 读取，禁止下标访问
   普通 interface。`JSON.parse(text) as Object` 之后走助手函数。
3. `catch (e)` 后用 `(e as BusinessError)` 或 `String(e)`，不要写类型注解。
4. 数组方法 `map / filter / find / some / every / reduce / sort / slice / includes / join` 可用；
   不要用 `at()`、`findLast()`、`toSorted()`、`structuredClone`、`Object.fromEntries`。
5. `Record<string, T>` 可用；`Map` 可用。不要用索引签名 `[k: string]: T`。
6. UI：`@Component struct` + `build()`；`@State`、`@Prop`、`@Link`、`@Builder`、`@BuilderParam`、
   `@StorageLink` 可用；不要用 `@Observed` / `@ObjectLink`。
7. 所有颜色写十六进制字符串（如 `'#4a7663'`），从 `Theme.ets` 的 `colors()` 取；禁止写死品牌色。
8. 字符串里的中文标点直接用；注意 `$r('app.media.xxx')` 仅用于真实存在的资源。
9. 导出的函数 / 类 / 接口都要写显式类型；禁止隐式 `any` 参数。
10. 注释用中文，简洁说明「为什么」。

## 响应式状态约定

`Store.state` 是唯一的应用状态单例（`AppState`）。`Store.commit()` 会：

- `Store.version += 1` 并写入 `AppStorage` 的 `'storeVersion'`；
- 防抖 300ms 落盘到 `filesDir/state.json`。

每个页面（以及需要随状态重绘的组件）声明：

```ts
@StorageLink('storeVersion') storeVersion: number = 0
```

`build()` 中直接读 `Store.state.xxx`；写操作调用 `Store` 的方法（内部已 commit）。页面不持有
`AppState` 副本，避免状态不同步。

默认「清岚」浅色外观、可选「夜岚」深色外观（由 `settings.theme` 驱动，不跟随系统），主题色板由 `Theme.ets` 统一提供。

## core 模块 API（其他文件只依赖这些签名）

### Models.ets

```ts
export interface Place { name: string; latitude: number; longitude: number; auto: boolean }
export interface AiSettings { baseUrl: string; model: string; apiKey: string }
export interface Settings {
  monthlyBudget: number; theme: string; defaultReminder: number | null;
  desktopNotify: boolean; reminderSound: boolean; weather: Place | null; ai: AiSettings;
}
export interface Task { id: string; title: string; done: boolean; completedAt: number | null; startDate: string | null; endDate: string | null }
export interface ProjectLocation { latitude: number; longitude: number; address: string; capturedAt: number }
export interface Project {
  id: string; name: string; description: string; color: string; status: string; budget: number;
  startDate: string; endDate: string; tasks: Task[]; createdAt: number; location: ProjectLocation | null;
}
export interface EventItem {
  id: string; title: string; date: string; start: string; end: string; allDay: boolean;
  reminder: number | null; projectId: string | null; note: string; done: boolean;
  completedAt: number | null; createdAt: number;
}
export interface Transaction {
  id: string; type: string; amount: number; category: string; date: string;
  projectId: string | null; tags: string[]; note: string; attachments: Attachment[]; createdAt: number;
}
export interface Attachment { id: string; type: string; name: string; size: number; kind: string; createdAt: number }
export interface Note {
  id: string; title: string; content: string; collection: string; projectId: string;
  tags: string[]; attachments: Attachment[]; pinned: boolean; createdAt: number; updatedAt: number;
}
export interface SyncMeta { revisions: Record<string, number>; tombstones: Record<string, number>; settingsUpdatedAt: number }
export interface AppState {
  version: number; settings: Settings; projects: Project[]; events: EventItem[];
  transactions: Transaction[]; notes: Note[]; sync: SyncMeta;
}
export interface ReminderOption { value: number | null; label: string }
export interface StatusOption { key: string; label: string }
export interface CategoryInfo { key: string; label: string; color: string; icon: string }

export const PROJECT_COLORS: string[];            // 6 色，与 Web 一致
export const PROJECT_STATUS_LIST: StatusOption[];  // active/paused/done + 中文
export const PROJECT_STATUS_LABELS: Record<string, string>;
export const EXPENSE_CATEGORIES: string[];
export const INCOME_CATEGORIES: string[];
export const NOTE_COLLECTION_SUGGESTIONS: string[];
export const NOTE_COLLECTION_FALLBACK: string;     // '未分类'
export const REMINDER_OPTIONS: ReminderOption[];
export const DEFAULT_PLACE: Place;                 // 北京 39.9042/116.4074
export const AI_DEFAULT_BASE_URL: string;          // https://api.openai.com/v1
export const AI_DEFAULT_MODEL: string;             // gpt-4o-mini
export const NOTE_MAX_TITLE = 120;
export const NOTE_MAX_CONTENT = 20000;
export const NOTE_TAG_MAX = 8;
export const NOTE_ATTACHMENT_MAX = 8;
export const PROJECT_LOCATION_MAX_ADDRESS = 120;
export const REMINDER_MAX_MINUTES = 10080;
export const ALL_DAY_REMINDER_HOUR = 9;
export const MAX_TOMBSTONES = 5000;
export function categoriesFor(type: string): string[];   // 'income' | 'expense'
export function categoryMeta(category: string): CategoryInfo;
```

### DateUtils.ets

```ts
export function pad2(value: number): string
export function roundMoney(value: number): number
export function formatMoney(value: number): string            // ¥1,234 / ¥12.50
export function uid(prefix?: string): string                  // prefix + '_' + 12 位
export function toDateStr(date: Date): string                 // YYYY-MM-DD（本地）
export function todayStr(): string
export function nowTimeStr(): string                          // HH:mm
export function isValidDate(value: string | null | undefined): boolean
export function isValidTime(value: string | null | undefined): boolean
export function addDays(dateStr: string, amount: number): string
export function diffDays(fromDate: string, toDate: string): number
export function dayOfWeek(dateStr: string): number            // 周一 = 0
export function weekdayShort(dateStr: string): string         // 周一
export function weekdayLong(dateStr: string): string          // 星期一
export function weekdayNarrow(dateStr: string): string        // 一
export function monthKey(dateStr: string): string             // YYYY-MM
export function monthLabel(key: string): string               // 2026年12月
export function dayLabel(dateStr: string): string             // 12月26日
export function fullDateLabel(dateStr: string, withYear?: boolean): string
export function relativeDayLabel(dateStr: string, today?: string): string
export function shiftMonth(key: string, delta: number): string
export function daysInMonth(key: string): number
export function startOfMonth(dateStr: string): string
export function endOfMonth(dateStr: string): string
export function startOfWeek(dateStr: string): string          // 周一
export function weekDates(dateStr: string): string[]          // 7 天
export function monthCells(anchorDateStr: string): string[]   // 42 格（周一起始，含前后月补齐）
export function formatDateRange(start: string | null, end: string | null): string
export function timeToMinutes(time: string): number | null
export function minutesToTime(minutes: number): string
export function addMinutesToTime(time: string, minutes: number): string
export function timeRangeText(start: string, end: string): string
export function localMillis(dateStr: string, time: string): number | null
export function normalizeReminder(value: number | null | undefined): number | null
export function reminderText(reminder: number | null): string
export function reminderAt(event: EventItem): number | null
```

### Json.ets

```ts
export function asRecord(value: Object | null | undefined): Record<string, Object> | null
export function asArray(value: Object | null | undefined): Object[]
export function asString(value: Object | null | undefined, fallback?: string): string
export function asNumber(value: Object | null | undefined, fallback?: number): number
export function asBool(value: Object | null | undefined, fallback?: boolean): boolean
export function rec(source: Record<string, Object> | null, key: string): Record<string, Object> | null
export function arr(source: Record<string, Object> | null, key: string): Object[]
export function str(source: Record<string, Object> | null, key: string, fallback?: string): string
export function num(source: Record<string, Object> | null, key: string, fallback?: number): number
export function bool(source: Record<string, Object> | null, key: string, fallback?: boolean): boolean
export function parseJsonObject(text: string): Record<string, Object> | null
export function stringify(value: Object): string
```

### Normalize.ets

```ts
export function emptyState(settings?: Settings | null): AppState
export function normalizeState(raw: Record<string, Object> | null): AppState
export function normalizePlace(raw: Record<string, Object> | null): Place | null
export function normalizeAiSettings(raw: Record<string, Object> | null): AiSettings
export function normalizeProjectLocation(raw: Record<string, Object> | null): ProjectLocation | null
export function normalizeNoteTags(value: Object | null | undefined): string[]
export function noteCollection(note: Note): string
export function noteWordCount(note: Note): number
export function noteExcerpt(note: Note, max?: number): string
export function noteCollectionList(notes: Note[]): string[]
export function noteTagList(notes: Note[]): string[]
export function noteStats(notes: Note[], now?: number): NoteStats
export interface NoteStats { total: number; pinned: number; week: number }
export function eventsOn(state: AppState, date: string): EventItem[]        // 仅日程（提醒仍走它）
export function scheduleOn(state: AppState, date: string): ScheduleItem[]    // 当日日程 + 按起止日期派生的任务待办（只读，不写 state）
export function scheduleUpcoming(state: AppState, fromDate: string, days?: number): ScheduleItem[]  // 明天起 N 天（默认 7），任务按首次出现日
export function transactionsOn(state: AppState, date: string): Transaction[]
export function monthTransactions(state: AppState, key: string): Transaction[]
export function sumTransactions(items: Transaction[], type: string): number
export function categoryTotals(items: Transaction[], type: string): CategoryTotal[]
export interface CategoryTotal { category: string; amount: number; share: number }
export interface BudgetSummary { spent: number; budget: number; remaining: number; ratio: number }
export function budgetSummary(state: AppState, key: string): BudgetSummary
export function projectProgress(project: Project): number       // 0..1
export interface ProjectStats { tasks: number; done: number; progress: number; spent: number; budget: number; daysLeft: number; eventCount: number }
export function projectStats(state: AppState, project: Project, today?: string): ProjectStats
export function weeklySpend(state: AppState, endDateStr: string, days?: number): number
export function projectOrder(project: Project): number
```

### Seed.ets

```ts
export function seedState(): AppState   // 与 Web seedState 对齐的示例数据（项目 / 事件 / 账目 / 笔记）
```

### Store.ets

```ts
export class Store {
  static state: AppState
  static version: number
  static appContext: common.UIAbilityContext | null
  static init(context: common.UIAbilityContext): void   // 读取 state.json 或写入 seedState；AppStorage 建键
  static commit(): void                                 // 版本号 +1、AppStorage 更新、防抖落盘
  static update(mutator: (s: AppState) => void): void   // 修改后 commit
  static replaceState(next: AppState): void             // 同步合并后整体替换并落盘
  static saveNow(): void
  // 领域写操作（内部会维护 sync.revisions / tombstones，与 Web sync-merge 对齐）：
  static upsertProject(input: Project): void
  static deleteProject(id: string): void
  static toggleTask(projectId: string, taskId: string): void
  static upsertTask(projectId: string, task: Task): void
  static deleteTask(projectId: string, taskId: string): void
  static setProjectLocation(projectId: string, location: ProjectLocation | null): void
  static upsertEvent(input: EventItem): void
  static deleteEvent(id: string): void
  static toggleEventDone(id: string): void
  static upsertTransaction(input: Transaction): void
  static deleteTransaction(id: string): void
  static upsertNote(input: Note): void
  static deleteNote(id: string): void
  static toggleNotePin(id: string): void
  static updateSettings(patch: SettingsPatch): void      // 局部更新 + settingsUpdatedAt
  static importState(next: AppState): void               // 导入备份
}
export interface SettingsPatch {
  monthlyBudget?: number; theme?: string; defaultReminder?: number | null;
  desktopNotify?: boolean; reminderSound?: boolean; weather?: Place | null; ai?: AiSettings;
}
```

写操作的同步元数据规则以 `src/sync-merge.js` 的 `stampStateChanges` 为准：新增 / 修改的记录写入
`sync.revisions['p:' + id] = now` 等，删除写入 `sync.tombstones`（上限 5000，按时间保留最新）。
`Store.updateSettings` 更新 `sync.settingsUpdatedAt = Date.now()`。

### Lunar.ets

```ts
export interface LunarInfo {
  lunarYear: number; lunarMonth: number; lunarDay: number;
  yearGanZhi: string; monthGanZhi: string; dayGanZhi: string; zodiac: string;
  monthName: string; dayName: string;          // 正月 / 初一
  solarTerm: string;                           // '' 或节气名
  festivals: string[];                         // 节日（农历 + 公历 + 节气）
  yi: string[]; ji: string[];                  // 黄历宜 / 忌
  holiday: string; workday: boolean;           // 法定节假日名 / 是否调休上班
  leap: boolean;
}
export class Lunar {
  static init(context: common.UIAbilityContext): void   // 读取 rawfile/lunar_data.json
  static info(dateStr: string): LunarInfo | null
  static nextFestival(dateStr: string, days?: number): LunarFestival | null
  static termOn(dateStr: string): string
  static holidayOn(dateStr: string): string
  static isWorkday(dateStr: string): boolean
}
export interface LunarFestival { name: string; date: string; days: number }
```

数据与算法必须与 `src/lunar.js` + `rawfile/lunar_data.json` 同源（农历 1900–2100、24 节气、节假日、
黄历宜忌）。UI 由 CalendarPage / OverviewPage 调用 `Lunar.info` 展示。

### SyncMerge.ets

```ts
export const SYNC_KINDS: string[];              // ['projects','events','transactions','notes']
export function syncKey(kind: string, id: string): string
export function ensureSyncState(state: AppState): void
export function stampStateChanges(state: AppState, previous: AppState, now?: number): void
export function mergeSyncStates(base: AppState, incoming: AppState): AppState
export function buildSyncedState(state: AppState): Record<string, Object>
export function applySyncedState(localState: AppState, cloudState: AppState): AppState
```

与 `src/sync-merge.js` 等价（字段级合并、tombstone、设置合并、保留本机 ai.apiKey 与 weather）。

### Sync.ets

```ts
export interface SyncSession { serverUrl: string; token: string; username: string }
export class SyncError extends Error { code: string; status: number; constructor(message: string, code?: string, status?: number) }
export class Sync {
  static load(context: common.UIAbilityContext): SyncSession     // 读取 sync-session.json，无则默认空会话
  static save(context: common.UIAbilityContext, session: SyncSession): void
  static clear(context: common.UIAbilityContext): void
  static normalizeServerUrl(input: string): string | null
  static validateAccountInput(username: string, password: string): string   // '' 表示通过，否则错误文案
  static register(base: string, username: string, password: string): Promise<AuthResult>
  static login(base: string, username: string, password: string): Promise<AuthResult>
  static logout(base: string, token: string): Promise<void>
  static fetchCloudState(base: string, token: string): Promise<Record<string, Object>>
  static pushCloudState(base: string, token: string, payload: Record<string, Object>): Promise<Record<string, Object>>
  static describeError(error: Error): string
}
export interface AuthResult { token: string; username: string }
```

HTTP 用 `@kit.NetworkKit` 的 `http`，30s 超时；`/api/auth/register`、`/api/auth/login`、`/api/auth/logout`、
`/api/auth/me`、`/api/sync`（GET / POST），Bearer token。错误文案与 Web 端 `describeSyncError` 对齐。

### Weather.ets

```ts
export interface WeatherNow { temp: number; code: number; text: string; icon: string; isDay: boolean; wind: number; humidity: number }
export interface WeatherDay { date: string; code: number; text: string; icon: string; max: number; min: number; precip: number }
export interface WeatherData { place: Place; fetchedAt: number; now: WeatherNow; days: WeatherDay[] }
export class Weather {
  static cache(context: common.UIAbilityContext): WeatherData | null
  static saveCache(context: common.UIAbilityContext, data: WeatherData): void
  static cacheFresh(data: WeatherData | null, now?: number): boolean       // 30 分钟
  static load(context: common.UIAbilityContext, place: Place, force?: boolean): Promise<WeatherData>
  static geocode(context: common.UIAbilityContext, name: string): Promise<Place>
  static reverseGeocode(context: common.UIAbilityContext, latitude: number, longitude: number): Promise<string>
  static describe(code: number): string
  static icon(code: number, isDay?: boolean): string
}
```

Open-Meteo（forecast / geocoding）+ BigDataCloud 逆地理；城市名清洗与缓存 key 与 `src/weather.js` 对齐。
网络失败时返回旧缓存（若有）或抛出 `Error`，由页面提示。

### AiClient.ets

```ts
export interface AiMessage { role: string; content: string }   // 'system' | 'user' | 'assistant'
export interface AiChatResult { content: string }
export class AiClient {
  static endpoint(baseUrl: string): string                     // 兼容 base 带 /v1 或直接给完整 chat/completions
  static complete(baseUrl: string, apiKey: string, model: string, messages: AiMessage[]): Promise<string>
  static testConnection(settings: AiSettings): Promise<string> // 返回模型回复片段
  static systemPrompt(state: AppState, today?: string): string // 与 Web / iOS / Android 一致的中文系统提示
  static contextSummary(state: AppState): string
}
```

非流式 Chat Completions，60s 超时；错误转成可读中文（与 Android `AiClient` 对齐）。

### Reminders.ets

```ts
export interface ReminderLogEntry { at: number; key: string }
export class Reminders {
  static init(context: common.UIAbilityContext): void           // 初始化通知与音频
  static ensurePermission(context: common.UIAbilityContext): Promise<boolean>  // 通知授权
  static refresh(context: common.UIAbilityContext): Promise<number>            // 计算未来 7 天提醒并登记系统通知
  static cancelAll(context: common.UIAbilityContext): void
  static playSound(context: common.UIAbilityContext): void      // 播放 rawfile/shiji-reminder.wav
  static dueReminders(now?: number): EventItem[]                // 与 Web dueReminders 对齐
}
```

系统通知用 `@kit.NotificationKit`（`notificationManager.publish`），音效用 `@kit.MediaKit`（AVPlayer 播放 rawfile）。
应用在前台时由 EntryAbility 调 `refresh`；`settings.desktopNotify` 关闭时不发通知，`settings.reminderSound` 关闭时不响铃。

### Gantt.ets

```ts
export const GANTT_ZOOM_DAY_WIDTH: Record<string, number>;   // { day: 34, week: 14 }
export interface GanttBar { id: string; title: string; start: string; end: string; color: string; done: boolean; projectId: string; row: number }
export interface GanttRow { projectId: string; name: string; color: string; start: string; end: string; bars: GanttBar[] }
export interface GanttLayout { start: string; end: string; days: string[]; rows: GanttRow[]; dayWidth: number; totalWidth: number; todayIndex: number }
export function projectDateRange(project: Project): DateRange
export function autoScheduleTasks(project: Project): Task[]
export function nextTaskRange(tasks: Task[], startDate: string, endDate: string): DateRange
export function buildGanttLayout(projects: Project[], today?: string, zoom?: string): GanttLayout
```

与 `src/model.js` 的 `buildGanttLayout` 等价。新建任务时 `TaskEditPage` 默认用 `nextTaskRange` 填入起止日期（编辑旧任务保留原值，仍可清空）。

### 待办进入日程（`core/Models.ets` + `core/Normalize.ets`）

- `Models.ets` 定义 `ScheduleItem` 接口与 `SCHEDULE_KIND_EVENT` / `SCHEDULE_KIND_TASK` 常量；字段与排序契约见 `../NATIVE_SPEC.md` 6.2。
- `Normalize.ets` 的 `scheduleOn(state, date)` 只读地合并当日事件与跨日任务（任务 `id = "task:${project.id}:${task.id}"`，`allDay=true`、`00:00–23:59`、`reminder=null`），不修改 `state` / `events`，不写入持久化；`eventsOn` 保持原语义供提醒与旧逻辑使用。
- `OverviewPage` 的今日 / 近 7 天列表与计数、`CalendarPage` 的月格 / 周 / 日面板与「本周 / 本月 N 项安排」标题都改为 `scheduleOn` / `scheduleUpcoming`：任务时间位显示「待办」、带项目名，勾选走 `Store.toggleTask`，点击 `Nav.push(new Route(Routes.taskEdit, projectId, taskId))`；事件交互与外观不变。
- `AssistantPage` 当前只有对话（未实现确认执行操作卡片），没有可挂载 `add_task` 执行器的位置，因此 Harmony 端「刚加的待办立刻进日程」由新建任务入口默认排期保证；若后续补齐操作执行器，`add_task` 无有效日期时应回退 `nextTaskRange(project.tasks, project.startDate, project.endDate)`。

### ProjectGeo.ets

```ts
export interface GeoPoint { latitude: number; longitude: number }
export class ProjectGeo {
  static hasPermission(context: common.UIAbilityContext): boolean
  static requestPermission(context: common.UIAbilityContext): Promise<boolean>
  static locate(context: common.UIAbilityContext): Promise<GeoPoint>      // 高精度定位（WGS84）
  static navigationLinks(location: ProjectLocation): NavLink[]            // 5 家地图 App 的 URL
  static addressLabel(location: ProjectLocation): string
}
export interface NavLink { name: string; url: string }
```

定位用 `@kit.LocationKit` 的 `geoLocationManager`；导航链接与 `NATIVE_SPEC §4.1` 一致
（高德 / 百度 / 腾讯 / 华为地图 / Apple 地图？以 Web 与 Android 的 `ProjectLocation.kt` 为准）。

### Reimbursement.ets

```ts
export function reimbursementCsv(state: AppState, projectId: string | null, month: string | null): string
export function reimbursementRows(state: AppState, projectId: string | null, month: string | null): ReimbursementRow[]
```

与 `src/reimbursement.js` / Android `Reimbursement.kt` 对齐（BOM + CRLF CSV，可被 Excel 打开）。

### Markdown.ets

```ts
export interface MdBlock { kind: string; text: string; level: number; ordered: boolean; items: string[]; lang: string }
export function parseMarkdown(content: string): MdBlock[]
export function inlineText(text: string): string
```

支持标题、无序 / 有序列表、引用、代码块、分隔线、段落与行内粗体 / 斜体 / 行内代码 / 链接 / 删除线
（与 `src/markdown.js` 能力对齐；UI 用 `Text` 的 Span 渲染行内样式）。

## 路由与页面（common/Nav.ets + views/）

```ts
export class Route { name: string; id: string; extra: string; constructor(name: string, id?: string, extra?: string) }
export class Routes {
  static readonly overview = 'overview'; static readonly calendar = 'calendar';
  static readonly projects = 'projects'; static readonly ledger = 'ledger';
  static readonly knowledge = 'knowledge'; static readonly assistant = 'assistant';
  static readonly settings = 'settings';
  static readonly projectDetail = 'projectDetail';   // id = projectId
  static readonly projectEdit = 'projectEdit';       // id = projectId 或 ''（新建）
  static readonly taskEdit = 'taskEdit';             // id = projectId, extra = taskId 或 ''
  static readonly projectLocation = 'projectLocation'; // id = projectId
  static readonly eventEdit = 'eventEdit';           // id = eventId 或 '', extra = date（新建时默认日期）
  static readonly transactionEdit = 'transactionEdit'; // id = txId 或 '', extra = projectId（可空）
  static readonly noteDetail = 'noteDetail';         // id = noteId
  static readonly noteEdit = 'noteEdit';             // id = noteId 或 ''
  static readonly reimbursement = 'reimbursement';   // id = projectId 或 ''（全部）
}
export class Nav {
  static push(route: Route): void;
  static back(): void;
  static toast(message: string): void;
}
export async function confirmAction(title: string, message: string, confirmText?: string): Promise<boolean>
```

页面组件（均 `export struct`，通过 `Nav.push` 跳转，通过 `Nav.back` 返回）：

| 文件 | 组件 | props |
|---|---|---|
| views/OverviewPage.ets | OverviewPage | — |
| views/CalendarPage.ets | CalendarPage | — |
| views/ProjectsPage.ets | ProjectsPage | — |
| views/LedgerPage.ets | LedgerPage | — |
| views/KnowledgePage.ets | KnowledgePage | — |
| views/AssistantPage.ets | AssistantPage | — |
| views/SettingsPage.ets | SettingsPage | — |
| views/ProjectDetailPage.ets | ProjectDetailPage | `projectId: string` |
| views/ProjectEditPage.ets | ProjectEditPage | `projectId: string` |
| views/TaskEditPage.ets | TaskEditPage | `projectId: string`, `taskId: string` |
| views/ProjectLocationPage.ets | ProjectLocationPage | `projectId: string` |
| views/EventEditPage.ets | EventEditPage | `eventId: string`, `defaultDate: string` |
| views/TransactionEditPage.ets | TransactionEditPage | `transactionId: string`, `projectId: string` |
| views/NoteDetailPage.ets | NoteDetailPage | `noteId: string` |
| views/NoteEditPage.ets | NoteEditPage | `noteId: string` |
| views/ReimbursementPage.ets | ReimbursementPage | `projectId: string` |

约定：

- 根页面（5 个 tab）只负责内容区，顶栏 / 底栏 / FAB 由 `Index.ets` 提供；根页面通过 `@StorageLink('storeVersion')`
  重绘，内容区需要可滚动（`Scroll` 或 `List`）。
- 二级页面自带 `PageHeader`（返回 + 标题 + 右侧操作），内部同样可滚动。
- 编辑页表单状态用 `@State` 本地副本，点「保存」才写 `Store`；「取消」直接 `Nav.back()`；删除先
  `confirmAction` 再调用 `Store.deleteXxx` 并返回。
- 空态、加载态、错误提示用共享组件；错误提示用 `Nav.toast`。
- 动效克制：按压态用 `.stateStyles({ pressed: {...} })` 或 `.opacity`，不要复杂动画。
- 视觉 token 全部取自 `Theme.ets` 的 `colors()`；圆角 16、卡片内边距 16、间距 8/12/16/20。
- 所有文案中文；金额用 `formatMoney`；日期用 `DateUtils` 的标签函数。

## 构建

```bash
# 本地（需 DevEco Studio 或命令行工具 6.1.1.280，JDK 21，Node 18+）
cd shiji-app/mobile/harmony
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=release --no-daemon
# 产物：entry/build/default/outputs/default/entry-default-unsigned.hap
```

CI：`.github/workflows/build-apps.yml` 的 `harmony` job（ubuntu-24.04，`ErBWs/setup-ohos@v2` version 6.1.1.280，
JDK 21），产物上传为 artifact `shiji-harmony-hap`（`Shiji-Harmony-unsigned.hap`，日志 `shiji-harmony-build-log`），
并随四端构建一起归档到 `build-artifacts` 分支的 `upload/Shiji-Harmony-unsigned.hap`（`SIZES.txt` 记录大小），
打 `v*` 标签时作为 GitHub Release 附件上传。未签名 HAP 需用 DevEco Studio 自动签名或 `hap-sign-tool` 签名后安装（见 README）。

## 验收

- 不依赖 WebView；`state.json` 能被 `sync-server.mjs` 的 `normalizeState` 接受。
- 核心流程可用：新建事件 / 项目 / 记账 / 笔记，日历农历与黄历，项目甘特与位置导航，账本统计与报销 CSV，
  知识库 Markdown 预览，AI 助手对话，设置与同步（注册 / 登录 / 拉取 / 推送）。
- 待办进入日程：新建项目任务默认带 `nextTaskRange` 日期，任务按起止日期出现在总览今日 / 近 7 天与日历月格 / 周 / 日面板（「待办」+ 项目名），勾选与项目详情同步、点击打开任务编辑；日程提醒、搜索、同步与导入导出不受影响。
- `hvigorw assembleHap` 在 CI 与本地产出 HAP。
