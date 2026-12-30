import { common } from '@kit.AbilityKit';
import { Nav, Route, Routes } from '../common/Nav';
import { Card, EmptyState, Icon, IconButton, ListRow, Pill, ProgressBar, SectionTitle } from '../common/Components';
import {
  alpha,
  colors,
  Palette,
  SPACE_XS,
  SPACE_SM,
  SPACE_MD,
  SPACE_LG,
  SPACE_XL,
  SPACE_XXL,
  FONT_XS,
  FONT_SM,
  FONT_MD,
  FONT_LG,
  FONT_XXL,
  FONT_HERO
} from '../common/Theme';
import { Store } from '../core/Store';
import { categoryMeta, DEFAULT_PLACE, Note, Place, Project, PROJECT_STATUS_LABELS, ScheduleItem } from '../core/Models';
import {
  BudgetSummary,
  CategoryTotal,
  ProjectStats,
  budgetSummary,
  categoryTotals,
  monthTransactions,
  noteExcerpt,
  projectOrder,
  projectStats,
  scheduleOn,
  scheduleUpcoming,
  sumTransactions
} from '../core/Normalize';
import { Weather, WeatherData, WeatherDay } from '../core/Weather';
import { Lunar, LunarInfo } from '../core/Lunar';
import {
  dayLabel,
  formatMoney,
  fullDateLabel,
  monthKey,
  monthLabel,
  pad2,
  relativeDayLabel,
  timeRangeText,
  toDateStr,
  todayStr,
  weekdayLong
} from '../core/DateUtils';

interface QuickAction {
  icon: string;
  label: string;
  route: Route;
}

interface LunarTag {
  text: string;
  tint: string;
  bg: string;
}

// 概览页：问候与日期、农历黄历、天气、今日日程、待办、本月预算、项目进度、支出构成、笔记入口
@Component
export struct OverviewPage {
  @StorageLink('theme') theme: string = 'light';
  @StorageLink('storeVersion') storeVersion: number = 0;
  @State weather: WeatherData | null = null;
  @State weatherLoading: boolean = false;
  @State weatherError: string = '';
  @State weatherFromCache: boolean = false;

  aboutToAppear(): void {
    this.loadWeather(false);
  }

  // ---------- 基础 ----------

  private today(): string {
    return todayStr();
  }

  private greeting(): string {
    const hour: number = new Date().getHours();
    if (hour >= 5 && hour < 11) {
      return '早上好';
    }
    if (hour >= 11 && hour < 14) {
      return '中午好';
    }
    if (hour >= 14 && hour < 18) {
      return '下午好';
    }
    if (hour >= 18 && hour < 23) {
      return '晚上好';
    }
    return '夜深了';
  }

  private headline(): string {
    if (this.storeVersion < 0) {
      return '';
    }
    const list: ScheduleItem[] = scheduleOn(Store.state, todayStr());
    const greeting: string = this.greeting();
    if (list.length === 0) {
      return `${greeting}，留一点空白。`;
    }
    let done: number = 0;
    for (let i = 0; i < list.length; i++) {
      if (list[i].done) {
        done += 1;
      }
    }
    if (done === list.length) {
      return `${greeting}，今天都完成了。`;
    }
    return `${greeting}，慢慢来。`;
  }

  private summaryLine(): string {
    if (this.storeVersion < 0) {
      return '';
    }
    const today: string = todayStr();
    const list: ScheduleItem[] = scheduleOn(Store.state, today);
    let pending: number = 0;
    for (let i = 0; i < list.length; i++) {
      if (!list[i].done) {
        pending += 1;
      }
    }
    // 今天之后 7 天内的安排：事件逐条，任务按首次出现日去重
    const later: number = scheduleUpcoming(Store.state, today, 7).length;
    return `${list.length} 件安排 · ${pending} 件待完成 · 前方还有 ${later} 项`;
  }

  private quickActions(): QuickAction[] {
    const list: QuickAction[] = [
      { icon: 'calendar-plus', label: '新建日程', route: new Route(Routes.eventEdit, '', todayStr()) },
      { icon: 'wallet', label: '记一笔', route: new Route(Routes.transactionEdit) },
      { icon: 'file-text', label: '写笔记', route: new Route(Routes.noteEdit) },
      { icon: 'folder', label: '新建项目', route: new Route(Routes.projectEdit) }
    ];
    return list;
  }

  // ---------- 本月收支 / 预算 ----------

  private monthKeyValue(): string {
    return monthKey(todayStr());
  }

  private monthIncome(): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    return sumTransactions(monthTransactions(Store.state, monthKey(todayStr())), 'income');
  }

  private monthExpense(): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    return sumTransactions(monthTransactions(Store.state, monthKey(todayStr())), 'expense');
  }

  private monthBalanceText(): string {
    return formatMoney(this.monthIncome() - this.monthExpense());
  }

  private monthBudget(): BudgetSummary {
    if (this.storeVersion < 0) {
      const zero: BudgetSummary = { spent: 0, budget: 0, remaining: 0, ratio: 0 };
      return zero;
    }
    return budgetSummary(Store.state, monthKey(todayStr()));
  }

  private budgetLine(): string {
    const b: BudgetSummary = this.monthBudget();
    if (b.budget <= 0) {
      return `本月支出 ${formatMoney(b.spent)} · 未设预算`;
    }
    if (b.remaining < 0) {
      return `已超支 ${formatMoney(-b.remaining)}`;
    }
    return `预算还剩 ${formatMoney(b.remaining)}`;
  }

  private budgetTint(): string {
    const b: BudgetSummary = this.monthBudget();
    if (b.budget > 0 && b.remaining < 0) {
      return colors(this.theme).accent;
    }
    return colors(this.theme).heroInk;
  }

  private budgetUsedText(): string {
    const b: BudgetSummary = this.monthBudget();
    if (b.budget <= 0) {
      return '预算未设置';
    }
    return `已用 ${Math.round(Math.max(0, b.ratio) * 100)}%`;
  }

  private budgetRatio(): number {
    return this.monthBudget().ratio;
  }

  private monthTitle(): string {
    return monthLabel(monthKey(todayStr()));
  }

  // ---------- 天气 ----------

  private placeName(): string {
    const place: Place | null = Store.state.settings.weather;
    return place !== null ? place.name : DEFAULT_PLACE.name;
  }

  private placeIsDefault(): boolean {
    return Store.state.settings.weather === null;
  }

  private weatherHasData(): boolean {
    return this.weather !== null;
  }

  private weatherIconName(): string {
    const w: WeatherData | null = this.weather;
    return w !== null ? w.now.icon : 'cloud';
  }

  private weatherTemp(): string {
    const w: WeatherData | null = this.weather;
    return w !== null ? `${Math.round(w.now.temp)}°` : '';
  }

  private weatherNowText(): string {
    const w: WeatherData | null = this.weather;
    return w !== null ? w.now.text : '';
  }

  private weatherDetail(): string {
    const w: WeatherData | null = this.weather;
    if (w === null) {
      return '';
    }
    return `湿度 ${w.now.humidity}% · 风 ${Math.round(w.now.wind)} km/h`;
  }

  private weatherUpdatedText(): string {
    const w: WeatherData | null = this.weather;
    if (w === null) {
      return '';
    }
    const date: Date = new Date(w.fetchedAt);
    return `更新于 ${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
  }

  private forecastDays(): WeatherDay[] {
    const w: WeatherData | null = this.weather;
    if (w === null) {
      return [];
    }
    return w.days.slice(0, 5);
  }

  private weatherTintOf(icon: string): string {
    const c: Palette = colors(this.theme);
    if (icon.indexOf('sun') >= 0) {
      return c.gold;
    }
    if (icon.indexOf('rain') >= 0 || icon.indexOf('snow') >= 0 || icon.indexOf('lightning') >= 0) {
      return c.blue;
    }
    if (icon.indexOf('fog') >= 0) {
      return c.muted;
    }
    return c.blue;
  }

  private weatherTint(): string {
    return this.weatherTintOf(this.weatherIconName());
  }

  private loadWeather(force: boolean): void {
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null || this.weatherLoading) {
      return;
    }
    if (!force) {
      const cached: WeatherData | null = Weather.cache(ctx);
      if (cached !== null) {
        this.weather = cached;
        this.weatherFromCache = !Weather.cacheFresh(cached);
      }
    }
    const saved: Place | null = Store.state.settings.weather;
    const target: Place = saved !== null ? saved : DEFAULT_PLACE;
    this.weatherLoading = true;
    this.weatherError = '';
    Weather.load(ctx, target, force).then((data: WeatherData) => {
      this.weather = data;
      this.weatherFromCache = false;
      this.weatherLoading = false;
    }).catch((err: Error) => {
      this.weatherLoading = false;
      const message: string = err.message;
      this.weatherError = message !== undefined && message !== '' ? message : '天气暂时没取到';
    });
  }

  // ---------- 农历 / 黄历 ----------

  private lunarInfo(): LunarInfo | null {
    if (this.storeVersion < 0) {
      return null;
    }
    return Lunar.info(todayStr());
  }

  private lunarTitle(): string {
    const info: LunarInfo | null = this.lunarInfo();
    if (info === null) {
      return '农历数据暂不可用';
    }
    return `农历${info.monthName}${info.dayName}`;
  }

  private lunarSub(): string {
    const info: LunarInfo | null = this.lunarInfo();
    if (info === null) {
      return '';
    }
    return `${info.yearGanZhi}年 · ${info.monthGanZhi}月 · ${info.dayGanZhi}日 · 属${info.zodiac}`;
  }

  private lunarBadge(): string {
    const info: LunarInfo | null = this.lunarInfo();
    if (info === null) {
      return '';
    }
    if (info.holiday !== '') {
      return info.workday ? `${info.holiday} · 班` : `${info.holiday} · 休`;
    }
    const dow: number = this.todayDow();
    return dow === 5 || dow === 6 ? '周末' : '工作日';
  }

  private todayDow(): number {
    const day: number = new Date().getDay();
    return day === 0 ? 6 : day - 1;
  }

  private lunarBadgeTint(): string {
    const info: LunarInfo | null = this.lunarInfo();
    if (info !== null && info.holiday !== '' && !info.workday) {
      return colors(this.theme).accent;
    }
    return colors(this.theme).muted;
  }

  private lunarBadgeBg(): string {
    const info: LunarInfo | null = this.lunarInfo();
    if (info !== null && info.holiday !== '' && !info.workday) {
      return colors(this.theme).accentSoft;
    }
    return colors(this.theme).bgSoft;
  }

  private lunarTags(): LunarTag[] {
    const info: LunarInfo | null = this.lunarInfo();
    const list: LunarTag[] = [];
    if (info === null) {
      return list;
    }
    if (info.solarTerm !== '') {
      const term: LunarTag = { text: info.solarTerm, tint: colors(this.theme).primary, bg: colors(this.theme).primarySoft };
      list.push(term);
    }
    if (info.holiday !== '') {
      const holiday: LunarTag = { text: info.holiday, tint: colors(this.theme).accent, bg: colors(this.theme).accentSoft };
      list.push(holiday);
    }
    for (let i = 0; i < info.festivals.length; i++) {
      const festival: LunarTag = {
        text: info.festivals[i],
        tint: colors(this.theme).gold,
        bg: alpha(colors(this.theme).gold, 0.12)
      };
      list.push(festival);
    }
    return list;
  }

  private lunarYiText(): string {
    const info: LunarInfo | null = this.lunarInfo();
    if (info === null || info.yi.length === 0) {
      return '';
    }
    return info.yi.join('  ');
  }

  private lunarJiText(): string {
    const info: LunarInfo | null = this.lunarInfo();
    if (info === null || info.ji.length === 0) {
      return '';
    }
    return info.ji.join('  ');
  }

  // ---------- 今日日程 / 即将到来 ----------

  private todayItems(): ScheduleItem[] {
    if (this.storeVersion < 0) {
      return [];
    }
    return scheduleOn(Store.state, todayStr());
  }

  // 近 7 天（不含今天）的安排：事件逐条，跨天任务按首次出现日只列一次；最多展示 5 条
  private upcomingItems(): ScheduleItem[] {
    if (this.storeVersion < 0) {
      return [];
    }
    return scheduleUpcoming(Store.state, todayStr(), 7).slice(0, 5);
  }

  private projectColorOf(projectId: string | null): string {
    if (projectId === null || projectId === '') {
      return '';
    }
    const projects: Project[] = Store.state.projects;
    for (let i = 0; i < projects.length; i++) {
      if (projects[i].id === projectId) {
        return projects[i].color;
      }
    }
    return '';
  }

  private projectNameOf(projectId: string | null): string {
    if (projectId === null || projectId === '') {
      return '';
    }
    const projects: Project[] = Store.state.projects;
    for (let i = 0; i < projects.length; i++) {
      if (projects[i].id === projectId) {
        return projects[i].name;
      }
    }
    return '';
  }

  // 任务条目的时间位显示「待办」，事件仍显示「全天」或起止时间
  private itemTimeText(item: ScheduleItem): string {
    if (item.kind === 'task') {
      return '待办';
    }
    return item.allDay ? '全天' : timeRangeText(item.start, item.end);
  }

  // 即将到来行的元信息：任务显示「待办 · 项目名」，事件保持原样
  private upcomingMetaText(item: ScheduleItem): string {
    if (item.kind === 'task') {
      const name: string = this.projectNameOf(item.projectId);
      return name !== '' ? `待办 · ${name}` : '待办';
    }
    return item.allDay ? '全天' : timeRangeText(item.start, item.end);
  }

  // 勾选：任务切换 done/completedAt，事件沿用原逻辑
  private toggleItem(item: ScheduleItem): void {
    if (item.kind === 'task') {
      const projectId: string | null = item.projectId;
      const taskId: string | null = item.taskId;
      if (projectId !== null && taskId !== null) {
        Store.toggleTask(projectId, taskId);
      }
      return;
    }
    if (item.eventId !== null) {
      Store.toggleEventDone(item.eventId);
    }
  }

  // 点击：任务进入任务编辑页（projectId + taskId），事件仍打开事件编辑页
  private openItem(item: ScheduleItem): void {
    if (item.kind === 'task') {
      const projectId: string | null = item.projectId;
      const taskId: string | null = item.taskId;
      if (projectId !== null && taskId !== null) {
        Nav.push(new Route(Routes.taskEdit, projectId, taskId));
      }
      return;
    }
    if (item.eventId !== null) {
      Nav.push(new Route(Routes.eventEdit, item.eventId));
    }
  }

  // ---------- 项目进度 ----------

  private overviewProjects(): Project[] {
    if (this.storeVersion < 0) {
      return [];
    }
    const list: Project[] = Store.state.projects.slice();
    list.sort((a: Project, b: Project) => {
      const order: number = projectOrder(a) - projectOrder(b);
      if (order !== 0) {
        return order;
      }
      return b.createdAt - a.createdAt;
    });
    return list.slice(0, 4);
  }

  private projectCount(): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    return Store.state.projects.length;
  }

  private statusLabel(status: string): string {
    const label: string | undefined = PROJECT_STATUS_LABELS[status];
    return label !== undefined ? label : status;
  }

  private statusTint(status: string): string {
    if (status === 'done') {
      return colors(this.theme).muted;
    }
    if (status === 'paused') {
      return colors(this.theme).gold;
    }
    return colors(this.theme).primary;
  }

  private statusBg(status: string): string {
    if (status === 'done') {
      return colors(this.theme).bgSoft;
    }
    if (status === 'paused') {
      return alpha(colors(this.theme).gold, 0.13);
    }
    return colors(this.theme).primarySoft;
  }

  private statsOf(project: Project): ProjectStats {
    return projectStats(Store.state, project, todayStr());
  }

  private projectSpentText(project: Project): string {
    const stats: ProjectStats = this.statsOf(project);
    if (stats.budget > 0) {
      return `已花 ${formatMoney(stats.spent)} / ${formatMoney(stats.budget)}`;
    }
    return `已花 ${formatMoney(stats.spent)} · 未设预算`;
  }

  private projectSpentTint(project: Project): string {
    const stats: ProjectStats = this.statsOf(project);
    return stats.budget > 0 && stats.spent > stats.budget ? colors(this.theme).accent : colors(this.theme).muted;
  }

  private projectTaskText(project: Project): string {
    const stats: ProjectStats = this.statsOf(project);
    return `任务 ${stats.done}/${stats.tasks}`;
  }

  // ---------- 支出构成 ----------

  private categoryRows(): CategoryTotal[] {
    if (this.storeVersion < 0) {
      return [];
    }
    const items = monthTransactions(Store.state, monthKey(todayStr()));
    return categoryTotals(items, 'expense').slice(0, 4);
  }

  private categoryLabel(category: string): string {
    return categoryMeta(category).label;
  }

  private categoryColor(category: string): string {
    return categoryMeta(category).color;
  }

  private categoryShareText(item: CategoryTotal): string {
    return `${Math.round(item.share * 100)}%`;
  }

  private monthExpenseText(): string {
    return formatMoney(this.monthExpense());
  }

  // ---------- 最近笔记 ----------

  private recentNotes(): Note[] {
    if (this.storeVersion < 0) {
      return [];
    }
    const list: Note[] = Store.state.notes.slice();
    list.sort((a: Note, b: Note) => b.updatedAt - a.updatedAt);
    return list.slice(0, 3);
  }

  private noteDateText(note: Note): string {
    return dayLabel(toDateStr(new Date(note.updatedAt)));
  }

  // ---------- 构建 ----------

  @Builder
  eventRow(item: ScheduleItem) {
    Row() {
      Stack() {
        if (item.done) {
          Icon({ name: 'check-circle', iconSize: 20, tint: colors(this.theme).primary })
        } else {
          Row()
            .width(20)
            .height(20)
            .borderRadius(10)
            .border({ width: 1.5, color: colors(this.theme).lineStrong })
            .backgroundColor(Color.Transparent)
        }
      }
      .width(30)
      .height(30)
      .onClick(() => this.toggleItem(item))

      Column() {
        Row() {
          Text(this.itemTimeText(item))
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
          if (this.projectColorOf(item.projectId) !== '') {
            Row()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.projectColorOf(item.projectId))
              .margin({ left: SPACE_SM })
            Text(this.projectNameOf(item.projectId))
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted)
              .margin({ left: 4 })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .alignItems(VerticalAlign.Center)

        Text(item.title)
          .fontSize(FONT_MD)
          .fontWeight(FontWeight.Medium)
          .fontColor(item.done ? colors(this.theme).muted2 : colors(this.theme).ink)
          .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 2 })

        if (item.note !== '') {
          Text(item.note)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: SPACE_SM })
      .onClick(() => this.openItem(item))
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  upcomingRow(item: ScheduleItem) {
    Row() {
      Column() {
        Text(relativeDayLabel(item.date, todayStr()))
          .fontSize(FONT_SM)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).accent)
        Text(dayLabel(item.date))
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: 2 })
      }
      .width(56)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => this.openItem(item))

      Column() {
        Text(item.title)
          .fontSize(FONT_MD)
          .fontColor(item.done ? colors(this.theme).muted2 : colors(this.theme).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.upcomingMetaText(item))
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: SPACE_SM })
      .onClick(() => this.openItem(item))

      if (item.kind === 'task') {
        Stack() {
          if (item.done) {
            Icon({ name: 'check-circle', iconSize: 20, tint: colors(this.theme).primary })
          } else {
            Row()
              .width(20)
              .height(20)
              .borderRadius(10)
              .border({ width: 1.5, color: colors(this.theme).lineStrong })
              .backgroundColor(Color.Transparent)
          }
        }
        .width(30)
        .height(30)
        .onClick(() => this.toggleItem(item))
      }

      Icon({ name: 'chevron-right', iconSize: 16, tint: colors(this.theme).muted2 })
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  projectProgressRow(project: Project) {
    Column() {
      Row() {
        Row()
          .width(8)
          .height(8)
          .borderRadius(4)
          .backgroundColor(project.color)
        Text(project.name)
          .fontSize(FONT_MD)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: SPACE_SM })
          .layoutWeight(1)
        Pill({
          text: this.statusLabel(project.status),
          tint: this.statusTint(project.status),
          bg: this.statusBg(project.status)
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      ProgressBar({ value: this.statsOf(project).progress, tint: project.color, barHeight: 6 })
        .margin({ top: SPACE_SM })

      Row() {
        Text(this.projectTaskText(project))
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted)
        Blank()
        Text(this.projectSpentText(project))
          .fontSize(FONT_XS)
          .fontColor(this.projectSpentTint(project))
      }
      .width('100%')
      .margin({ top: SPACE_XS })
    }
    .width('100%')
    .padding({ top: SPACE_MD, bottom: SPACE_MD })
    .onClick(() => Nav.push(new Route(Routes.projectDetail, project.id)))
  }

  @Builder
  categoryRow(item: CategoryTotal) {
    Row() {
      Row()
        .width(8)
        .height(8)
        .borderRadius(4)
        .backgroundColor(this.categoryColor(item.category))
      Text(this.categoryLabel(item.category))
        .fontSize(FONT_MD)
        .fontColor(colors(this.theme).ink)
        .margin({ left: SPACE_SM })
        .width(72)
      Text(formatMoney(item.amount))
        .fontSize(FONT_MD)
        .fontWeight(FontWeight.Medium)
        .fontColor(colors(this.theme).ink)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
      Text(this.categoryShareText(item))
        .fontSize(FONT_XS)
        .fontColor(colors(this.theme).muted2)
        .width(44)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .margin({ top: SPACE_SM })

    ProgressBar({ value: item.share, tint: this.categoryColor(item.category), barHeight: 5 })
      .margin({ top: SPACE_XS })
  }

  @Builder
  lunarCard() {
    Card() {
      Column() {
        Row() {
          Column() {
            Text(this.lunarTitle())
              .fontSize(FONT_LG)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
            if (this.lunarSub() !== '') {
              Text(this.lunarSub())
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted)
                .margin({ top: 4 })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (this.lunarBadge() !== '') {
            Pill({ text: this.lunarBadge(), tint: this.lunarBadgeTint(), bg: this.lunarBadgeBg() })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.lunarTags().length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.lunarTags(), (tag: LunarTag, index: number) => {
              Text(tag.text)
                .fontSize(FONT_XS)
                .fontWeight(FontWeight.Medium)
                .fontColor(tag.tint)
                .backgroundColor(tag.bg)
                .padding({ left: SPACE_SM, right: SPACE_SM, top: 3, bottom: 3 })
                .borderRadius(999)
                .margin({ right: SPACE_SM, top: SPACE_SM })
            }, (tag: LunarTag, index: number) => `${index}-${tag.text}`)
          }
          .width('100%')
        }

        if (this.lunarYiText() !== '') {
          Row() {
            Text('宜')
              .fontSize(FONT_XS)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).primary)
              .width(22)
            Text(this.lunarYiText())
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).inkSoft)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ top: SPACE_MD })
        }

        if (this.lunarJiText() !== '') {
          Row() {
            Text('忌')
              .fontSize(FONT_XS)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).accent)
              .width(22)
            Text(this.lunarJiText())
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).inkSoft)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ top: SPACE_SM })
        }
      }
      .width('100%')
    }
  }

  @Builder
  weatherCard() {
    Card() {
      Column() {
        Row() {
          Icon({ name: 'map-pin', iconSize: 14, tint: colors(this.theme).muted })
          Text(this.placeName())
            .fontSize(FONT_SM)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).inkSoft)
            .margin({ left: SPACE_XS })
          if (this.placeIsDefault()) {
            Pill({ text: '默认', tint: colors(this.theme).muted, bg: colors(this.theme).bgSoft })
              .margin({ left: SPACE_SM })
          }
          if (this.weatherFromCache) {
            Pill({ text: '离线数据', tint: colors(this.theme).gold, bg: alpha(colors(this.theme).gold, 0.12) })
              .margin({ left: SPACE_XS })
          }
          Blank()
          if (this.weatherUpdatedText() !== '') {
            Text(this.weatherUpdatedText())
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .margin({ right: SPACE_XS })
          }
          IconButton({ name: 'rotate', iconSize: 18, onTap: () => this.loadWeather(true) })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.weatherHasData()) {
          Row() {
            Icon({ name: this.weatherIconName(), iconSize: 46, tint: this.weatherTint() })
            Text(this.weatherTemp())
              .fontSize(FONT_HERO)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
              .margin({ left: SPACE_MD })
            Column() {
              Text(this.weatherNowText())
                .fontSize(FONT_MD)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).inkSoft)
              Text(this.weatherDetail())
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted)
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .margin({ left: SPACE_MD })
          }
          .width('100%')
          .margin({ top: SPACE_MD })
          .alignItems(VerticalAlign.Center)

          Row() {
            ForEach(this.forecastDays(), (day: WeatherDay, index: number) => {
              Column() {
                Text(relativeDayLabel(day.date, todayStr()))
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted2)
                Icon({ name: day.icon, iconSize: 22, tint: this.weatherTintOf(day.icon) })
                  .margin({ top: SPACE_XS })
                Text(`${Math.round(day.max)}°`)
                  .fontSize(FONT_SM)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(colors(this.theme).ink)
                  .margin({ top: SPACE_XS })
                Text(`${Math.round(day.min)}°`)
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted2)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
            }, (day: WeatherDay, index: number) => `${day.date}-${index}-${this.storeVersion}`)
          }
          .width('100%')
          .margin({ top: SPACE_MD })
        } else if (this.weatherLoading) {
          Text('正在获取天气…')
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
            .margin({ top: SPACE_MD })
        } else {
          Column() {
            Text(this.weatherError !== '' ? this.weatherError : '天气暂时没取到')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .maxLines(2)
            Row() {
              Text('重试')
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).primary)
                .padding({ top: SPACE_XS, bottom: SPACE_XS, right: SPACE_MD })
                .onClick(() => this.loadWeather(true))
              Text('换城市')
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).primary)
                .padding({ top: SPACE_XS, bottom: SPACE_XS })
                .onClick(() => Nav.push(new Route(Routes.settings)))
            }
            .margin({ top: SPACE_XS })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: SPACE_MD })
        }

        if (this.weatherError !== '' && this.weatherHasData()) {
          Text('更新失败，当前显示的是缓存数据')
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).gold)
            .margin({ top: SPACE_SM })
        }
      }
      .width('100%')
    }
  }

  build() {
    Scroll() {
      Column() {
        // 问候与日期
        Column() {
          Text(`${fullDateLabel(todayStr(), true)} · ${weekdayLong(todayStr())}`)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
          Text(this.headline())
            .fontSize(FONT_XXL)
            .fontWeight(FontWeight.Bold)
            .fontColor(colors(this.theme).ink)
            .margin({ top: SPACE_XS })
          Text(this.summaryLine())
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
            .margin({ top: SPACE_XS })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: SPACE_SM, bottom: SPACE_LG })

        // 快速操作
        Card({ cardPadding: SPACE_SM }) {
          Row() {
            ForEach(this.quickActions(), (item: QuickAction, index: number) => {
              Column() {
                Stack() {
                  Icon({ name: item.icon, iconSize: 20, tint: colors(this.theme).primary })
                }
                .width(40)
                .height(40)
                .borderRadius(12)
                .backgroundColor(colors(this.theme).primarySoft)

                Text(item.label)
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).inkSoft)
                  .margin({ top: SPACE_XS })
              }
              .layoutWeight(1)
              .padding({ top: SPACE_SM, bottom: SPACE_SM })
              .onClick(() => Nav.push(item.route))
            }, (item: QuickAction, index: number) => `${index}-${item.label}`)
          }
          .width('100%')
        }

        // 本月结余 + 预算
        Column() {
          Column() {
            Card({ cardPadding: SPACE_LG, bg: colors(this.theme).hero }) {
              Column() {
                Row() {
                  Column() {
                    Text('本月结余')
                      .fontSize(FONT_SM)
                      .fontColor(alpha(colors(this.theme).heroInk, 0.72))
                    Text(this.monthBalanceText())
                      .fontSize(FONT_HERO)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(colors(this.theme).heroInk)
                      .margin({ top: SPACE_XS })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Column() {
                    Text(`收入 ${formatMoney(this.monthIncome())}`)
                      .fontSize(FONT_SM)
                      .fontColor(alpha(colors(this.theme).heroInk, 0.82))
                    Text(`支出 ${formatMoney(this.monthExpense())}`)
                      .fontSize(FONT_SM)
                      .fontColor(alpha(colors(this.theme).heroInk, 0.82))
                      .margin({ top: 4 })
                  }
                  .alignItems(HorizontalAlign.End)
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)

                Row() {
                  Text(this.budgetLine())
                    .fontSize(FONT_XS)
                    .fontColor(this.budgetTint())
                  Blank()
                  Text(this.budgetUsedText())
                    .fontSize(FONT_XS)
                    .fontColor(alpha(colors(this.theme).heroInk, 0.72))
                }
                .width('100%')
                .margin({ top: SPACE_LG })

                ProgressBar({ value: this.budgetRatio(), tint: colors(this.theme).heroInk, barHeight: 6 })
                  .margin({ top: SPACE_SM })

                Row() {
                  Text(`${this.monthTitle()} · 预算与账本`)
                    .fontSize(FONT_XS)
                    .fontColor(alpha(colors(this.theme).heroInk, 0.72))
                  Blank()
                  Text('查看账本 →')
                    .fontSize(FONT_XS)
                    .fontColor(colors(this.theme).heroInk)
                }
                .width('100%')
                .margin({ top: SPACE_MD })
              }
              .width('100%')
            }
          }
          .width('100%')
          .onClick(() => Nav.reset(new Route(Routes.ledger)))
        }
        .width('100%')
        .margin({ top: SPACE_MD })

        // 01 农历与黄历
        Column() {
          SectionTitle({ text: '01 · 今日农历' })
        }
        .width('100%')
        .margin({ top: SPACE_LG })

        this.lunarCard()

        // 02 天气
        Column() {
          SectionTitle({ text: '02 · 天气' })
        }
        .width('100%')
        .margin({ top: SPACE_LG })

        this.weatherCard()

        // 03 今日安排
        Column() {
          SectionTitle({
            text: '03 · 今日安排',
            action: '＋ 新建',
            onAction: () => Nav.push(new Route(Routes.eventEdit, '', todayStr()))
          })
        }
        .width('100%')
        .margin({ top: SPACE_LG })

        Card() {
          Column() {
            if (this.todayItems().length === 0) {
              EmptyState({
                icon: 'calendar',
                title: '今天还没有安排',
                hint: '留一点空白也很好，或者记下一件想做的事。',
                actionText: '＋ 新建日程',
                onAction: () => Nav.push(new Route(Routes.eventEdit, '', todayStr()))
              })
            } else {
              ForEach(this.todayItems(), (ev: ScheduleItem, index: number) => {
                this.eventRow(ev)
              }, (ev: ScheduleItem, index: number) => `${ev.id}-${index}-${this.storeVersion}`)
            }
          }
          .width('100%')
        }

        // 04 即将到来
        if (this.upcomingItems().length > 0) {
          Column() {
            SectionTitle({ text: '04 · 即将到来' })
          }
          .width('100%')
          .margin({ top: SPACE_LG })

          Card() {
            Column() {
              ForEach(this.upcomingItems(), (ev: ScheduleItem, index: number) => {
                this.upcomingRow(ev)
              }, (ev: ScheduleItem, index: number) => `${ev.id}-${index}-${this.storeVersion}`)
            }
            .width('100%')
          }
        }

        // 05 项目进度
        Column() {
          SectionTitle({
            text: '05 · 项目进度',
            action: this.projectCount() > 4 ? `全部 ${this.projectCount()} 个` : '全部项目',
            onAction: () => Nav.reset(new Route(Routes.projects))
          })
        }
        .width('100%')
        .margin({ top: SPACE_LG })

        if (this.overviewProjects().length === 0) {
          Card() {
            EmptyState({
              icon: 'folder',
              title: '还没有项目',
              hint: '把想做成的事，拆成一步一步。',
              actionText: '新建项目',
              onAction: () => Nav.push(new Route(Routes.projectEdit))
            })
          }
        } else {
          Card() {
            Column() {
              ForEach(this.overviewProjects(), (project: Project, index: number) => {
                this.projectProgressRow(project)
              }, (project: Project, index: number) => `${project.id}-${index}-${this.storeVersion}`)
            }
            .width('100%')
          }
        }

        // 06 支出构成
        Column() {
          SectionTitle({
            text: '06 · 支出构成',
            action: '记一笔',
            onAction: () => Nav.push(new Route(Routes.transactionEdit))
          })
        }
        .width('100%')
        .margin({ top: SPACE_LG })

        Card() {
          Column() {
            if (this.categoryRows().length === 0) {
              Text('本月还没有支出记录')
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).muted)
            } else {
              ForEach(this.categoryRows(), (item: CategoryTotal, index: number) => {
                this.categoryRow(item)
              }, (item: CategoryTotal, index: number) => `${item.category}-${index}-${this.storeVersion}`)
            }
            Row() {
              Text(`共 ${this.monthExpenseText()} 支出 · ${this.monthTitle()}`)
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted2)
              Blank()
              Text('记一笔')
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).primary)
                .onClick(() => Nav.push(new Route(Routes.transactionEdit)))
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .margin({ top: SPACE_MD })
          }
          .width('100%')
        }

        // 07 最近笔记
        Column() {
          SectionTitle({
            text: '07 · 最近笔记',
            action: '全部笔记',
            onAction: () => Nav.reset(new Route(Routes.knowledge))
          })
        }
        .width('100%')
        .margin({ top: SPACE_LG })

        Card({ cardPadding: SPACE_SM }) {
          Column() {
            if (this.recentNotes().length === 0) {
              EmptyState({
                icon: 'file-text',
                title: '还没有笔记',
                hint: '把想法写下来，之后会感谢现在的自己。',
                actionText: '写第一篇笔记',
                onAction: () => Nav.push(new Route(Routes.noteEdit))
              })
            } else {
              ForEach(this.recentNotes(), (note: Note, index: number) => {
                ListRow({
                  icon: 'file-text',
                  title: note.title,
                  subtitle: noteExcerpt(note, 42),
                  rightText: this.noteDateText(note),
                  showDivider: index < this.recentNotes().length - 1,
                  onTap: () => Nav.push(new Route(Routes.noteDetail, note.id))
                })
              }, (note: Note, index: number) => `${note.id}-${index}-${this.storeVersion}`)
            }
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({ left: SPACE_XL, right: SPACE_XL, bottom: SPACE_XXL })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }
}
