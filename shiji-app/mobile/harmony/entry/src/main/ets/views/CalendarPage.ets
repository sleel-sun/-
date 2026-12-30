import { Nav, Route, Routes } from '../common/Nav';
import {
  Card,
  EmptyState,
  Icon,
  IconButton,
  Pill,
  SectionTitle,
  Segmented,
} from '../common/Components';
import {
  alpha,
  colors,
  FONT_LG,
  FONT_MD,
  FONT_SM,
  FONT_XS,
  FONT_XXL,
  RADIUS_PILL,
  SPACE_LG,
  SPACE_MD,
  SPACE_SM,
  SPACE_XL,
  SPACE_XS,
  SPACE_XXL,
} from '../common/Theme';
import { Store } from '../core/Store';
import { categoryMeta, Project, ScheduleItem, Transaction } from '../core/Models';
import { scheduleOn, sumTransactions } from '../core/Normalize';
import { Lunar, LunarFestival, LunarInfo } from '../core/Lunar';
import {
  addDays,
  daysInMonth,
  formatMoney,
  fullDateLabel,
  monthCells,
  monthKey,
  monthLabel,
  pad2,
  relativeDayLabel,
  shiftMonth,
  timeRangeText,
  todayStr,
  weekDates,
} from '../core/DateUtils';

const WEEKDAY_LABELS: string[] = ['一', '二', '三', '四', '五', '六', '日'];

// 日历页：月/周视图、农历与节假日标记、当天安排（事件 + 待办）、黄历、当天账目
@Component
export struct CalendarPage {
  @StorageLink('theme') theme: string = 'light';
  @StorageLink('storeVersion') storeVersion: number = 0;
  @State month: string = monthKey(todayStr());
  @State selected: string = todayStr();
  @State mode: string = 'month';

  // ---------- 数据 ----------

  private cells(): string[] {
    if (this.mode === 'week') {
      return weekDates(this.selected);
    }
    return monthCells(`${this.month}-01`);
  }

  private weeks(): string[][] {
    const list: string[] = this.cells();
    const rows: string[][] = [];
    for (let i = 0; i < list.length; i += 7) {
      const row: string[] = [];
      for (let j = 0; j < 7 && i + j < list.length; j++) {
        row.push(list[i + j]);
      }
      rows.push(row);
    }
    return rows;
  }

  private calendarTitle(): string {
    if (this.mode === 'week') {
      const week: string[] = weekDates(this.selected);
      return `${week[0].slice(5, 7)}/${week[0].slice(8, 10)} – ${week[6].slice(5, 7)}/${week[6].slice(8, 10)}`;
    }
    return monthLabel(this.month);
  }

  private calendarSubtitle(): string {
    if (this.mode === 'week') {
      return `本周 ${this.cellEventCount()} 项安排`;
    }
    return `本月 ${this.monthEventCount()} 项安排`;
  }

  // 本月安排数：按日期汇总当天事件与任务（任务在区间内每天计一次）
  private monthEventCount(): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    const total: number = daysInMonth(this.month);
    let count: number = 0;
    for (let day = 1; day <= total; day++) {
      count += scheduleOn(Store.state, `${this.month}-${pad2(day)}`).length;
    }
    return count;
  }

  // 当前视图（月格 42 天 / 周视图 7 天）内的安排数
  private cellEventCount(): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    const days: string[] = this.cells();
    let count: number = 0;
    for (let i = 0; i < days.length; i++) {
      count += scheduleOn(Store.state, days[i]).length;
    }
    return count;
  }

  private itemsOnDate(date: string): ScheduleItem[] {
    if (this.storeVersion < 0) {
      return [];
    }
    return scheduleOn(Store.state, date);
  }

  private selectedItems(): ScheduleItem[] {
    return this.itemsOnDate(this.selected);
  }

  private selectedTx(): Transaction[] {
    if (this.storeVersion < 0) {
      return [];
    }
    const result: Transaction[] = [];
    const all: Transaction[] = Store.state.transactions;
    for (let i = 0; i < all.length; i++) {
      if (all[i].date === this.selected) {
        result.push(all[i]);
      }
    }
    return result;
  }

  private selectedExpense(): number {
    return sumTransactions(this.selectedTx(), 'expense');
  }

  private selectedIncome(): number {
    return sumTransactions(this.selectedTx(), 'income');
  }

  private projectColor(projectId: string | null): string {
    if (projectId === null || this.storeVersion < 0) {
      return '';
    }
    const list: Project[] = Store.state.projects;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === projectId) {
        return list[i].color;
      }
    }
    return '';
  }

  private projectNameOf(projectId: string | null): string {
    if (projectId === null || this.storeVersion < 0) {
      return '';
    }
    const list: Project[] = Store.state.projects;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === projectId) {
        return list[i].name;
      }
    }
    return '';
  }

  // ---------- 农历 ----------

  private lunarOf(date: string): LunarInfo | null {
    return Lunar.info(date);
  }

  private lunarShort(date: string): string {
    const info: LunarInfo | null = this.lunarOf(date);
    if (info === null) {
      return '';
    }
    if (info.solarTerm !== '') {
      return info.solarTerm;
    }
    if (info.holiday !== '') {
      return info.holiday;
    }
    if (info.festivals.length > 0) {
      return info.festivals[0];
    }
    if (info.lunarDay === 1) {
      return `${info.leap ? '闰' : ''}${info.monthName}`;
    }
    return info.dayName;
  }

  private lunarHighlight(date: string): boolean {
    const info: LunarInfo | null = this.lunarOf(date);
    if (info === null) {
      return false;
    }
    return info.solarTerm !== '' || info.holiday !== '' || info.festivals.length > 0;
  }

  private badge(date: string): string {
    const info: LunarInfo | null = this.lunarOf(date);
    if (info === null || info.holiday === '') {
      return '';
    }
    return info.workday ? '班' : '休';
  }

  private selectedLunar(): LunarInfo | null {
    return this.lunarOf(this.selected);
  }

  private almanacTitle(): string {
    const info: LunarInfo | null = this.selectedLunar();
    if (info === null) {
      return '农历数据暂不可用';
    }
    return `农历${info.leap ? '闰' : ''}${info.monthName}${info.dayName}`;
  }

  private almanacSub(): string {
    const info: LunarInfo | null = this.selectedLunar();
    if (info === null) {
      return '';
    }
    return `${info.yearGanZhi}年 · ${info.monthGanZhi}月 · ${info.dayGanZhi}日 · 属${info.zodiac}`;
  }

  private almanacBadge(): string {
    const info: LunarInfo | null = this.selectedLunar();
    if (info === null) {
      return '';
    }
    if (info.holiday !== '') {
      return info.workday ? `${info.holiday} · 班` : `${info.holiday} · 休`;
    }
    return info.workday ? '工作日' : '周末';
  }

  private almanacBadgeTint(): string {
    const info: LunarInfo | null = this.selectedLunar();
    if (info !== null && info.holiday !== '' && !info.workday) {
      return colors(this.theme).accent;
    }
    return colors(this.theme).muted;
  }

  private almanacBadgeBg(): string {
    const info: LunarInfo | null = this.selectedLunar();
    if (info !== null && info.holiday !== '' && !info.workday) {
      return colors(this.theme).accentSoft;
    }
    return colors(this.theme).bgSoft;
  }

  private almanacTags(): string[] {
    const info: LunarInfo | null = this.selectedLunar();
    const tags: string[] = [];
    if (info === null) {
      return tags;
    }
    if (info.solarTerm !== '') {
      tags.push(`节气 · ${info.solarTerm}`);
    }
    if (info.holiday !== '') {
      tags.push(`节假日 · ${info.holiday}`);
    }
    for (let i = 0; i < info.festivals.length; i++) {
      tags.push(info.festivals[i]);
    }
    return tags;
  }

  private almanacYi(): string {
    const info: LunarInfo | null = this.selectedLunar();
    if (info === null || info.yi.length === 0) {
      return '';
    }
    return info.yi.join('  ');
  }

  private almanacJi(): string {
    const info: LunarInfo | null = this.selectedLunar();
    if (info === null || info.ji.length === 0) {
      return '';
    }
    return info.ji.join('  ');
  }

  private nextFestivalText(): string {
    const fest: LunarFestival | null = Lunar.nextFestival(this.selected, 30);
    if (fest === null) {
      return '';
    }
    const when: string = fest.days === 0 ? '今天' : `${fest.days} 天后`;
    return `下一个节日：${fest.name} · ${when}`;
  }

  // ---------- 交互 ----------

  private isSelected(date: string): boolean {
    return date === this.selected;
  }

  private isToday(date: string): boolean {
    return date === todayStr();
  }

  private inMonth(date: string): boolean {
    if (this.mode === 'week') {
      return true;
    }
    return monthKey(date) === this.month;
  }

  private dayColor(date: string): string {
    if (this.isSelected(date)) {
      return colors(this.theme).primaryInk;
    }
    if (!this.inMonth(date)) {
      return alpha(colors(this.theme).muted2, 0.5);
    }
    if (this.isToday(date)) {
      return colors(this.theme).primary;
    }
    return colors(this.theme).ink;
  }

  private lunarColor(date: string): string {
    const base: string = this.lunarHighlight(date) ? colors(this.theme).accent : colors(this.theme).muted;
    return this.inMonth(date) ? base : alpha(base, 0.45);
  }

  private dots(date: string): string[] {
    const list: ScheduleItem[] = this.itemsOnDate(date);
    const result: string[] = [];
    for (let i = 0; i < list.length && result.length < 3; i++) {
      const item: ScheduleItem = list[i];
      if (item.done) {
        result.push(alpha(colors(this.theme).muted2, 0.5));
      } else if (item.projectId !== null && this.projectColor(item.projectId) !== '') {
        result.push(this.projectColor(item.projectId));
      } else {
        result.push(colors(this.theme).accent);
      }
    }
    return result;
  }

  private selectDate(date: string): void {
    this.selected = date;
    if (monthKey(date) !== this.month) {
      this.month = monthKey(date);
    }
  }

  private move(delta: number): void {
    if (this.mode === 'week') {
      const next: string = addDays(this.selected, delta * 7);
      this.selected = next;
      this.month = monthKey(next);
      return;
    }
    const nextMonth: string = shiftMonth(this.month, delta);
    this.month = nextMonth;
    this.selected = nextMonth === monthKey(todayStr()) ? todayStr() : `${nextMonth}-01`;
  }

  private setMode(index: number): void {
    this.mode = index === 0 ? 'month' : 'week';
    this.month = monthKey(this.selected);
  }

  private goToday(): void {
    const today: string = todayStr();
    this.selected = today;
    this.month = monthKey(today);
  }

  private showBackToToday(): boolean {
    return this.selected !== todayStr() || this.month !== monthKey(todayStr());
  }

  private newEvent(): void {
    Nav.push(new Route(Routes.eventEdit, '', this.selected));
  }

  private newTx(): void {
    Nav.push(new Route(Routes.transactionEdit, '', this.selected));
  }

  // 任务条目的时间位显示「待办」，事件仍显示「全天」或起止时间
  private itemTimeText(item: ScheduleItem): string {
    if (item.kind === 'task') {
      return '待办';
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

  // ---------- 构建 ----------

  @Builder
  dayCell(date: string) {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        Text(`${Number(date.slice(8, 10))}`)
          .fontSize(13)
          .fontWeight(this.isSelected(date) || this.isToday(date) ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this.dayColor(date))
          .textAlign(TextAlign.Center)
          .width(32)
          .height(32)
          .borderRadius(16)
          .backgroundColor(this.isSelected(date) ? colors(this.theme).primary : Color.Transparent)
          .border({
            width: this.isToday(date) && !this.isSelected(date) ? 1 : 0,
            color: colors(this.theme).primary,
          })

        Text(this.lunarShort(date))
          .fontSize(8)
          .fontColor(this.lunarColor(date))
          .fontWeight(this.lunarHighlight(date) ? FontWeight.Medium : FontWeight.Normal)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 2 })

        Row() {
          ForEach(
            this.dots(date),
            (dot: string, index: number) => {
              Row()
                .width(4)
                .height(4)
                .borderRadius(2)
                .backgroundColor(dot)
                .margin({ right: 2 })
            },
            (dot: string, index: number) => `dot-${date}-${index}-${dot}`,
          )
        }
        .height(6)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ top: 6 })

      if (this.badge(date) !== '') {
        Text(this.badge(date))
          .fontSize(8)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.badge(date) === '休' ? colors(this.theme).accent : colors(this.theme).muted2)
          .align(Alignment.TopEnd)
          .margin({ top: 2, right: 4 })
      }
    }
    .width('100%')
    .height(64)
    .borderRadius(12)
    .backgroundColor(this.isSelected(date) ? colors(this.theme).primarySoft : Color.Transparent)
    .onClick(() => this.selectDate(date))
  }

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
          if (this.projectNameOf(item.projectId) !== '') {
            Row()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.projectColor(item.projectId))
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

      Icon({ name: 'chevron-right', iconSize: 16, tint: colors(this.theme).muted2 })
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  txRow(tx: Transaction) {
    Row() {
      Stack() {
        Icon({ name: categoryMeta(tx.category).icon, iconSize: 18, tint: categoryMeta(tx.category).color })
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(colors(this.theme).bgSoft)

      Column() {
        Text(categoryMeta(tx.category).label)
          .fontSize(FONT_MD)
          .fontColor(colors(this.theme).ink)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(tx.note !== '' ? tx.note : '无备注')
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: SPACE_SM })

      Text(`${tx.type === 'income' ? '+' : '-'}${formatMoney(tx.amount)}`)
        .fontSize(FONT_MD)
        .fontWeight(FontWeight.Medium)
        .fontColor(tx.type === 'income' ? colors(this.theme).green : colors(this.theme).ink)
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
    .onClick(() => Nav.push(new Route(Routes.transactionEdit, tx.id)))
  }

  @Builder
  calendarCard() {
    Card({ cardPadding: 0 }) {
      Column() {
        Row() {
          Column() {
            Text(this.calendarTitle())
              .fontSize(FONT_LG)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
            Text(this.calendarSubtitle())
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted)
              .margin({ top: 2 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          IconButton({ name: 'chevron-left', iconSize: 18, onTap: () => this.move(-1) })
          IconButton({ name: 'chevron-right', iconSize: 18, onTap: () => this.move(1) })
        }
        .width('100%')
        .padding({ left: SPACE_LG, right: SPACE_MD, top: SPACE_MD })
        .alignItems(VerticalAlign.Center)

        Row() {
          Segmented({
            options: ['月', '周'],
            selected: this.mode === 'month' ? 0 : 1,
            onSelect: (index: number) => this.setMode(index),
          })
          Blank()
          if (this.showBackToToday()) {
            Text('回到今天')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).primary)
              .fontWeight(FontWeight.Medium)
              .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
              .onClick(() => this.goToday())
          }
        }
        .width('100%')
        .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_SM })
        .alignItems(VerticalAlign.Center)

        Row() {
          ForEach(
            WEEKDAY_LABELS,
            (label: string, index: number) => {
              Text(label)
                .fontSize(FONT_XS)
                .fontWeight(FontWeight.Medium)
                .fontColor(index >= 5 ? alpha(colors(this.theme).accent, 0.75) : colors(this.theme).muted)
                .textAlign(TextAlign.Center)
                .layoutWeight(1)
            },
            (label: string, index: number) => `wd-${label}-${index}`,
          )
        }
        .width('100%')
        .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_MD })

        Column() {
          ForEach(
            this.weeks(),
            (week: string[], weekIndex: number) => {
              Row() {
                ForEach(
                  week,
                  (date: string, cellIndex: number) => {
                    this.dayCell(date)
                  },
                  (date: string, cellIndex: number) =>
                    `cell-${date}-${cellIndex}-${this.selected}-${this.mode}-${this.storeVersion}`,
                )
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
            },
            (week: string[], weekIndex: number) =>
              `week-${weekIndex}-${week.length > 0 ? week[0] : ''}-${this.mode}-${this.storeVersion}`,
          )
        }
        .width('100%')
        .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_XS, bottom: SPACE_MD })

        if (this.mode === 'month' && this.monthEventCount() === 0) {
          Text('这个月还没有安排，点选一天开始计划吧。')
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ left: SPACE_LG, right: SPACE_LG, bottom: SPACE_MD })
        }
      }
      .width('100%')
    }
  }

  @Builder
  almanacCard() {
    Card() {
      Column() {
        Row() {
          Column() {
            Text(this.almanacTitle())
              .fontSize(FONT_LG)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
            if (this.almanacSub() !== '') {
              Text(this.almanacSub())
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted)
                .margin({ top: 4 })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (this.almanacBadge() !== '') {
            Pill({
              text: this.almanacBadge(),
              tint: this.almanacBadgeTint(),
              bg: this.almanacBadgeBg(),
            })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.almanacTags().length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(
              this.almanacTags(),
              (tag: string, index: number) => {
                Text(tag)
                  .fontSize(FONT_XS)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(colors(this.theme).primary)
                  .backgroundColor(colors(this.theme).primarySoft)
                  .padding({ left: SPACE_SM, right: SPACE_SM, top: 3, bottom: 3 })
                  .borderRadius(RADIUS_PILL)
                  .margin({ right: SPACE_SM, top: SPACE_SM })
              },
              (tag: string, index: number) => `at-${index}-${tag}`,
            )
          }
          .width('100%')
        }

        if (this.almanacYi() !== '') {
          Row() {
            Text('宜')
              .fontSize(FONT_XS)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).primary)
              .width(22)
            Text(this.almanacYi())
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).inkSoft)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ top: SPACE_MD })
        }

        if (this.almanacJi() !== '') {
          Row() {
            Text('忌')
              .fontSize(FONT_XS)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).accent)
              .width(22)
            Text(this.almanacJi())
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).inkSoft)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ top: SPACE_SM })
        }

        if (this.nextFestivalText() !== '') {
          Text(this.nextFestivalText())
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .margin({ top: SPACE_MD })
        }
      }
      .width('100%')
    }
  }

  build() {
    Scroll() {
      Column() {
        // 标题区
        Row() {
          Column() {
            Text('CALENDAR')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .letterSpacing(1.6)
            Text('日历')
              .fontSize(FONT_XXL)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
              .margin({ top: 4 })
            Text('把要做的事，放进具体的日子里。')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .margin({ top: SPACE_XS })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (this.showBackToToday()) {
            Text('回到今天')
              .fontSize(FONT_SM)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).primary)
              .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
              .onClick(() => this.goToday())
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .margin({ top: SPACE_SM, bottom: SPACE_LG })

        this.calendarCard()

        // 01 当天安排
        Column() {
          SectionTitle({
            text: '当天安排',
            action: '＋ 新建日程',
            onAction: () => this.newEvent(),
          })
          Card({ cardPadding: SPACE_MD }) {
            Row() {
              Text(relativeDayLabel(this.selected, todayStr()))
                .fontSize(FONT_SM)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).accent)
              Text(fullDateLabel(this.selected))
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted)
                .margin({ left: SPACE_SM })
              Blank()
              Text(`${this.selectedItems().length} 项`)
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted2)
            }
            .width('100%')
            .padding({ top: SPACE_XS, bottom: SPACE_XS })
            .alignItems(VerticalAlign.Center)

            if (this.selectedItems().length === 0) {
              EmptyState({
                icon: 'calendar',
                title: '这一天还没有安排',
                hint: '点右上角「＋ 新建日程」，给这天留个念想。',
                actionText: '＋ 新建日程',
                onAction: () => this.newEvent(),
              })
                .padding({ bottom: SPACE_MD })
            } else {
              ForEach(
                this.selectedItems(),
                (ev: ScheduleItem, index: number) => {
                  this.eventRow(ev)
                  if (index < this.selectedItems().length - 1) {
                    Divider().color(colors(this.theme).line).strokeWidth(1)
                  }
                },
                (ev: ScheduleItem, index: number) =>
                  `ce-${ev.id}-${index}-${ev.title}-${ev.done}-${ev.date}-${ev.start}-${this.storeVersion}`,
              )
            }
          }
        }
        .width('100%')
        .padding({ top: SPACE_XL })

        // 02 黄历
        Column() {
          SectionTitle({ text: '黄历' })
          this.almanacCard()
        }
        .width('100%')
        .padding({ top: SPACE_XL })

        // 03 当天账目
        Column() {
          SectionTitle({
            text: '当天账目',
            action: '＋ 记一笔',
            onAction: () => this.newTx(),
          })
          Card({ cardPadding: SPACE_MD }) {
            if (this.selectedTx().length === 0) {
              EmptyState({
                icon: 'wallet',
                title: '当天没有账目',
                hint: '花了什么、赚了什么，记下来就不容易忘。',
                actionText: '＋ 记一笔',
                onAction: () => this.newTx(),
              })
                .padding({ bottom: SPACE_MD })
            } else {
              Row() {
                Text(`支出 ${formatMoney(this.selectedExpense())}`)
                  .fontSize(FONT_SM)
                  .fontColor(colors(this.theme).inkSoft)
                Text(`收入 ${formatMoney(this.selectedIncome())}`)
                  .fontSize(FONT_SM)
                  .fontColor(colors(this.theme).green)
                  .margin({ left: SPACE_MD })
                Blank()
                Text(`${this.selectedTx().length} 笔`)
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted2)
              }
              .width('100%')
              .padding({ top: SPACE_XS, bottom: SPACE_XS })
              .alignItems(VerticalAlign.Center)

              ForEach(
                this.selectedTx(),
                (tx: Transaction, index: number) => {
                  this.txRow(tx)
                  if (index < this.selectedTx().length - 1) {
                    Divider().color(colors(this.theme).line).strokeWidth(1)
                  }
                },
                (tx: Transaction, index: number) =>
                  `ct-${tx.id}-${index}-${tx.amount}-${tx.type}-${tx.category}-${this.storeVersion}`,
              )
            }
          }
        }
        .width('100%')
        .padding({ top: SPACE_XL })
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, bottom: SPACE_XXL })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .align(Alignment.Top)
  }
}
