import { common, Want } from '@kit.AbilityKit';
import { confirmAction, Nav, Route, Routes } from '../common/Nav';
import {
  Card,
  EmptyState,
  GhostButton,
  Icon,
  IconButton,
  PageHeader,
  PrimaryButton,
  ProgressBar,
  SectionTitle,
  Segmented,
} from '../common/Components';
import {
  alpha,
  colors,
  FONT_HERO,
  FONT_LG,
  FONT_MD,
  FONT_SM,
  FONT_XS,
  RADIUS_PILL,
  RADIUS_XL,
  SPACE_LG,
  SPACE_MD,
  SPACE_SM,
  SPACE_XL,
  SPACE_XS,
  SPACE_XXL,
} from '../common/Theme';
import { Store } from '../core/Store';
import {
  categoryMeta,
  EventItem,
  PROJECT_STATUS_LABELS,
  Project,
  ProjectLocation,
  Task,
  Transaction,
} from '../core/Models';
import { projectStats, ProjectStats, sumTransactions } from '../core/Normalize';
import { autoScheduleTasks, buildGanttLayout, GanttBar, GanttLayout } from '../core/Gantt';
import { NavLink, ProjectGeo } from '../core/ProjectGeo';
import {
  dayLabel,
  dayOfWeek,
  diffDays,
  formatDateRange,
  formatMoney,
  pad2,
  relativeDayLabel,
  timeRangeText,
  toDateStr,
  todayStr,
} from '../core/DateUtils';

const GANTT_LABEL_W: number = 88;
const GANTT_HEADER: number = 26;
const GANTT_PROJECT_ROW: number = 30;
const GANTT_LANE: number = 28;
const GANTT_BAR_H: number = 18;
const GANTT_PAD: number = 8;

@Component
export struct ProjectDetailPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop projectId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;
  @State zoom: string = 'day';
  private scroller: Scroller = new Scroller();

  // ---------- 数据 ----------

  private project(): Project | null {
    if (this.storeVersion < 0) {
      return null;
    }
    const list: Project[] = Store.state.projects;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.projectId) {
        return list[i];
      }
    }
    return null;
  }

  private projectName(): string {
    const p: Project | null = this.project();
    return p !== null ? p.name : '项目';
  }

  private projectColor(): string {
    const p: Project | null = this.project();
    return p !== null ? p.color : colors(this.theme).primary;
  }

  private description(): string {
    const p: Project | null = this.project();
    return p !== null ? p.description : '';
  }

  private statusLabel(): string {
    const p: Project | null = this.project();
    if (p === null) {
      return '';
    }
    return PROJECT_STATUS_LABELS[p.status] !== undefined ? PROJECT_STATUS_LABELS[p.status] : p.status;
  }

  private stats(): ProjectStats | null {
    const p: Project | null = this.project();
    if (p === null) {
      return null;
    }
    if (this.storeVersion < 0) {
      return null;
    }
    return projectStats(Store.state, p, todayStr());
  }

  private progressPercent(): string {
    const s: ProjectStats | null = this.stats();
    return s !== null ? `${Math.round(s.progress * 100)}%` : '0%';
  }

  private progress(): number {
    const s: ProjectStats | null = this.stats();
    return s !== null ? s.progress : 0;
  }

  private taskCount(): number {
    const s: ProjectStats | null = this.stats();
    return s !== null ? s.tasks : 0;
  }

  private doneCount(): number {
    const s: ProjectStats | null = this.stats();
    return s !== null ? s.done : 0;
  }

  private budgetText(): string {
    const s: ProjectStats | null = this.stats();
    if (s === null || s.budget <= 0) {
      return '未设置';
    }
    return formatMoney(s.budget);
  }

  private spentText(): string {
    const s: ProjectStats | null = this.stats();
    return s !== null ? formatMoney(s.spent) : formatMoney(0);
  }

  private overBudget(): boolean {
    const s: ProjectStats | null = this.stats();
    return s !== null && s.budget > 0 && s.spent > s.budget;
  }

  private dateRangeText(): string {
    const p: Project | null = this.project();
    if (p === null) {
      return '未设置';
    }
    return formatDateRange(p.startDate, p.endDate);
  }

  private createdText(): string {
    const p: Project | null = this.project();
    return p !== null ? toDateStr(new Date(p.createdAt)) : '';
  }

  private tasks(): Task[] {
    const p: Project | null = this.project();
    return p !== null ? p.tasks : [];
  }

  private relatedEvents(): EventItem[] {
    if (this.storeVersion < 0) {
      return [];
    }
    const result: EventItem[] = [];
    const all: EventItem[] = Store.state.events;
    for (let i = 0; i < all.length; i++) {
      if (all[i].projectId === this.projectId) {
        result.push(all[i]);
      }
    }
    result.sort((a: EventItem, b: EventItem) => {
      if (a.date !== b.date) {
        return a.date < b.date ? -1 : 1;
      }
      const at: string = a.allDay ? '00:00' : a.start;
      const bt: string = b.allDay ? '00:00' : b.start;
      if (at === bt) {
        return 0;
      }
      return at < bt ? -1 : 1;
    });
    return result;
  }

  private relatedTx(): Transaction[] {
    if (this.storeVersion < 0) {
      return [];
    }
    const result: Transaction[] = [];
    const all: Transaction[] = Store.state.transactions;
    for (let i = 0; i < all.length; i++) {
      if (all[i].projectId === this.projectId) {
        result.push(all[i]);
      }
    }
    result.sort((a: Transaction, b: Transaction) => {
      if (a.date === b.date) {
        return 0;
      }
      return a.date > b.date ? -1 : 1;
    });
    return result;
  }

  private relatedExpense(): number {
    return sumTransactions(this.relatedTx(), 'expense');
  }

  private relatedIncome(): number {
    return sumTransactions(this.relatedTx(), 'income');
  }

  private location(): ProjectLocation | null {
    const p: Project | null = this.project();
    if (p === null) {
      return null;
    }
    return p.location;
  }

  private hasLocation(): boolean {
    return this.location() !== null;
  }

  private locationAddress(): string {
    const loc: ProjectLocation | null = this.location();
    if (loc === null) {
      return '';
    }
    return loc.address !== '' ? loc.address : ProjectGeo.addressLabel(loc);
  }

  private locationCoords(): string {
    const loc: ProjectLocation | null = this.location();
    if (loc === null) {
      return '';
    }
    return `${loc.latitude.toFixed(5)}, ${loc.longitude.toFixed(5)}`;
  }

  private locationTime(): string {
    const loc: ProjectLocation | null = this.location();
    if (loc === null) {
      return '';
    }
    const d: Date = new Date(loc.capturedAt);
    return `${toDateStr(d)} ${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
  }

  private navLinks(): NavLink[] {
    const loc: ProjectLocation | null = this.location();
    if (loc === null) {
      return [];
    }
    return ProjectGeo.navigationLinks(loc);
  }

  // ---------- 甘特图 ----------

  private ganttLayout(): GanttLayout | null {
    const p: Project | null = this.project();
    if (p === null || this.storeVersion < 0) {
      return null;
    }
    return buildGanttLayout([p], todayStr(), this.zoom);
  }

  private ganttDays(): string[] {
    const l: GanttLayout | null = this.ganttLayout();
    return l !== null ? l.days : [];
  }

  private ganttBars(): GanttBar[] {
    const l: GanttLayout | null = this.ganttLayout();
    if (l === null || l.rows.length === 0) {
      return [];
    }
    return l.rows[0].bars;
  }

  private dayWidth(): number {
    const l: GanttLayout | null = this.ganttLayout();
    return l !== null ? l.dayWidth : 34;
  }

  private ganttWidth(): number {
    const l: GanttLayout | null = this.ganttLayout();
    return l !== null ? l.totalWidth : 0;
  }

  private ganttHeight(): number {
    return GANTT_HEADER + GANTT_PROJECT_ROW + this.ganttBars().length * GANTT_LANE + GANTT_PAD;
  }

  private todayIndex(): number {
    const l: GanttLayout | null = this.ganttLayout();
    if (l === null || l.days.length === 0) {
      return 0;
    }
    const idx: number = l.todayIndex;
    if (idx < 0 || idx >= l.days.length) {
      return 0;
    }
    return idx;
  }

  private todayLineX(): number {
    return this.todayIndex() * this.dayWidth() + this.dayWidth() / 2;
  }

  private spanLeft(start: string): number {
    const l: GanttLayout | null = this.ganttLayout();
    if (l === null || l.days.length === 0) {
      return 0;
    }
    const offset: number = diffDays(l.start, start);
    const clamped: number = Math.max(0, Math.min(l.days.length - 1, offset));
    return clamped * l.dayWidth + 2;
  }

  private spanWidth(start: string, end: string): number {
    const l: GanttLayout | null = this.ganttLayout();
    if (l === null || l.days.length === 0) {
      return 10;
    }
    const offset: number = diffDays(l.start, start);
    const clamped: number = Math.max(0, Math.min(l.days.length - 1, offset));
    const span: number = diffDays(start, end) + 1;
    const maxSpan: number = l.days.length - clamped;
    const useSpan: number = Math.max(1, Math.min(span, maxSpan));
    return Math.max(10, useSpan * l.dayWidth - 4);
  }

  private barLeft(bar: GanttBar): number {
    return this.spanLeft(bar.start);
  }

  private barWidth(bar: GanttBar): number {
    return this.spanWidth(bar.start, bar.end);
  }

  private barY(bar: GanttBar): number {
    return GANTT_HEADER + GANTT_PROJECT_ROW + bar.row * GANTT_LANE + (GANTT_LANE - GANTT_BAR_H) / 2;
  }

  private projectBarLeft(): number {
    const l: GanttLayout | null = this.ganttLayout();
    if (l === null || l.rows.length === 0) {
      return 0;
    }
    return this.spanLeft(l.rows[0].start);
  }

  private projectBarWidth(): number {
    const l: GanttLayout | null = this.ganttLayout();
    if (l === null || l.rows.length === 0) {
      return 10;
    }
    return this.spanWidth(l.rows[0].start, l.rows[0].end);
  }

  private dayHeaderText(day: string, index: number): string {
    if (this.zoom === 'day') {
      return day.slice(8, 10);
    }
    if (dayOfWeek(day) === 0) {
      return `${day.slice(5, 7)}/${day.slice(8, 10)}`;
    }
    return '';
  }

  private headerLabelWidth(): number {
    return this.zoom === 'day' ? this.dayWidth() : this.dayWidth() * 2;
  }

  private headerLabelOffset(index: number): number {
    return index * this.dayWidth() - (this.zoom === 'day' ? 0 : this.dayWidth() / 2);
  }

  private scrollToToday(): void {
    setTimeout(() => {
      const x: number = Math.max(0, this.todayIndex() * this.dayWidth() - 120);
      this.scroller.scrollTo({ xOffset: x, yOffset: 0 });
    }, 80);
  }

  private setZoom(index: number): void {
    this.zoom = index === 0 ? 'day' : 'week';
    this.scrollToToday();
  }

  // ---------- 动作 ----------

  private addTask(): void {
    Nav.push(new Route(Routes.taskEdit, this.projectId));
  }

  private runAutoSchedule(): void {
    const p: Project | null = this.project();
    if (p === null) {
      return;
    }
    let pending: number = 0;
    for (let i = 0; i < p.tasks.length; i++) {
      const t: Task = p.tasks[i];
      if (t.startDate === null && t.endDate === null) {
        pending += 1;
      }
    }
    if (pending === 0) {
      Nav.toast('所有任务都已有日期，没有可排期的任务');
      return;
    }
    const next: Task[] = autoScheduleTasks(p);
    const updated: Project = {
      id: p.id,
      name: p.name,
      description: p.description,
      color: p.color,
      status: p.status,
      budget: p.budget,
      startDate: p.startDate,
      endDate: p.endDate,
      tasks: next,
      createdAt: p.createdAt,
      location: p.location,
    };
    Store.upsertProject(updated);
    Nav.toast(`已为 ${pending} 个任务自动排期`);
  }

  private confirmDeleteTask(project: Project, task: Task): void {
    confirmAction('删除任务？', `「${task.title}」会从项目里移除，这一步无法撤销。`, '删除任务').then((ok: boolean) => {
      if (ok) {
        Store.deleteTask(project.id, task.id);
        Nav.toast('任务已删除');
      }
    });
  }

  private confirmDeleteProject(): void {
    const p: Project | null = this.project();
    if (p === null) {
      return;
    }
    const count: number = p.tasks.length;
    confirmAction(
      '删除项目？',
      `「${p.name}」和它下面的 ${count} 个任务会一起删除，相关账目与日程会保留但不再关联项目。这一步无法撤销。`,
      '删除项目',
    ).then((ok: boolean) => {
      if (ok) {
        Store.deleteProject(p.id);
        Nav.toast('项目已删除');
        Nav.back();
      }
    });
  }

  private openNav(name: string, url: string): void {
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      Nav.toast(`请手动打开：${url}`);
      return;
    }
    const want: Want = { action: 'ohos.want.action.viewData', uri: url };
    ctx.startAbility(want).then(() => {
      Nav.toast(`正在打开${name}`);
    }).catch((err: Error) => {
      Nav.toast(`无法打开${name}，链接：${url}`);
    });
  }

  private taskDateText(task: Task): string {
    const range: string = formatDateRange(task.startDate, task.endDate);
    if (range === '未设置') {
      return task.done ? '已完成 · 未设置日期' : '未设置日期';
    }
    return task.done ? `已完成 · ${range}` : range;
  }

  private infoValue(label: string): string {
    if (label === '状态') {
      return this.statusLabel();
    }
    if (label === '起止日期') {
      return this.dateRangeText();
    }
    if (label === '预算') {
      return this.budgetText();
    }
    if (label === '已花费') {
      return this.spentText();
    }
    if (label === '任务进度') {
      return `完成 ${this.doneCount()} / ${this.taskCount()}`;
    }
    if (label === '创建于') {
      return this.createdText();
    }
    return '';
  }

  private infoTint(label: string, highlight: boolean): string {
    if (highlight && label === '已花费' && this.overBudget()) {
      return colors(this.theme).accent;
    }
    return colors(this.theme).ink;
  }

  // ---------- 构建 ----------

  @Builder
  infoRow(label: string, highlight: boolean) {
    Row() {
      Text(label).fontSize(FONT_SM).fontColor(colors(this.theme).muted)
      Blank()
      Text(this.infoValue(label))
        .fontSize(FONT_SM)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.infoTint(label, highlight))
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  heroCard() {
    Card({ bg: colors(this.theme).primary, cardPadding: SPACE_LG, radius: RADIUS_XL }) {
      Column() {
        Row() {
          Text('项目进度')
            .fontSize(FONT_XS)
            .fontColor(alpha(colors(this.theme).primaryInk, 0.72))
            .letterSpacing(1.2)
            .layoutWeight(1)
          Text(this.statusLabel())
            .fontSize(FONT_XS)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).primaryInk)
            .backgroundColor(alpha(colors(this.theme).primaryInk, 0.16))
            .padding({ left: SPACE_SM, right: SPACE_SM, top: 3, bottom: 3 })
            .borderRadius(RADIUS_PILL)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row() {
          Text(this.progressPercent())
            .fontSize(FONT_HERO)
            .fontWeight(FontWeight.Bold)
            .fontColor(colors(this.theme).primaryInk)
          Text(`完成 ${this.doneCount()} / ${this.taskCount()} 个任务`)
            .fontSize(FONT_XS)
            .fontColor(alpha(colors(this.theme).primaryInk, 0.78))
            .margin({ left: SPACE_SM, bottom: 8 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .margin({ top: SPACE_SM })

        ProgressBar({ value: this.progress(), tint: colors(this.theme).primaryInk, barHeight: 7 })
          .margin({ top: SPACE_MD })

        if (this.description() !== '') {
          Text(this.description())
            .fontSize(FONT_SM)
            .fontColor(alpha(colors(this.theme).primaryInk, 0.86))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: SPACE_MD })
        }

        Row() {
          Column() {
            Text('起止日期').fontSize(FONT_XS).fontColor(alpha(colors(this.theme).primaryInk, 0.68))
            Text(this.dateRangeText())
              .fontSize(FONT_SM)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).primaryInk)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Column() {
            Text('预算').fontSize(FONT_XS).fontColor(alpha(colors(this.theme).primaryInk, 0.68))
            Text(this.budgetText())
              .fontSize(FONT_SM)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).primaryInk)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Column() {
            Text('已花费').fontSize(FONT_XS).fontColor(alpha(colors(this.theme).primaryInk, 0.68))
            Text(this.spentText())
              .fontSize(FONT_SM)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.overBudget() ? colors(this.theme).accent : colors(this.theme).primaryInk)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: SPACE_LG })
        .alignItems(VerticalAlign.Top)
      }
      .width('100%')
    }
  }

  @Builder
  taskRow(project: Project, task: Task) {
    Row() {
      Stack() {
        if (task.done) {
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
      .width(32)
      .height(32)
      .onClick(() => Store.toggleTask(project.id, task.id))

      Column() {
        Text(task.title)
          .fontSize(FONT_MD)
          .fontColor(task.done ? colors(this.theme).muted2 : colors(this.theme).ink)
          .fontWeight(FontWeight.Medium)
          .decoration({
            type: task.done ? TextDecorationType.LineThrough : TextDecorationType.None,
            color: colors(this.theme).muted2,
          })
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.taskDateText(task))
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: SPACE_SM })
      .onClick(() => Nav.push(new Route(Routes.taskEdit, project.id, task.id)))

      IconButton({
        name: 'trash',
        iconSize: 18,
        tint: colors(this.theme).muted2,
        onTap: () => this.confirmDeleteTask(project, task),
      })
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM, left: SPACE_SM, right: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  relatedEventRow(ev: EventItem) {
    Row() {
      Column() {
        Text(relativeDayLabel(ev.date, todayStr()))
          .fontSize(FONT_SM)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).accent)
        Text(dayLabel(ev.date))
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: 2 })
      }
      .width(56)
      .alignItems(HorizontalAlign.Start)

      Column() {
        Text(ev.title)
          .fontSize(FONT_MD)
          .fontColor(ev.done ? colors(this.theme).muted2 : colors(this.theme).ink)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(ev.allDay ? '全天' : timeRangeText(ev.start, ev.end))
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: SPACE_SM })

      Icon({ name: 'chevron-right', iconSize: 18, tint: colors(this.theme).muted2 })
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
    .onClick(() => Nav.push(new Route(Routes.eventEdit, ev.id)))
  }

  @Builder
  relatedTxRow(tx: Transaction) {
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
        Text(`${tx.date} · ${tx.note !== '' ? tx.note : '无备注'}`)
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
    .onClick(() => Nav.push(new Route(Routes.transactionEdit, tx.id, this.projectId)))
  }

  @Builder
  ganttCard() {
    Card({ cardPadding: 0 }) {
      Column() {
        Row() {
          Text(`时间线 · ${this.ganttDays().length} 天`)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted)
            .margin({ left: SPACE_LG })
          Blank()
          Segmented({
            options: ['日', '周'],
            selected: this.zoom === 'day' ? 0 : 1,
            onSelect: (index: number) => this.setZoom(index),
          })
            .margin({ right: SPACE_MD })
        }
        .width('100%')
        .padding({ top: SPACE_MD, bottom: SPACE_MD })
        .alignItems(VerticalAlign.Center)

        if (this.ganttBars().length === 0) {
          Column() {
            Text('给任务填上起止日期，就会在时间线上出现。')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .textAlign(TextAlign.Center)
            Text('＋ 添加任务')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).primary)
              .margin({ top: SPACE_SM })
              .padding({ top: SPACE_XS, bottom: SPACE_XS, left: SPACE_SM, right: SPACE_SM })
              .onClick(() => this.addTask())
          }
          .width('100%')
          .padding({ bottom: SPACE_LG })
        } else {
          Row() {
            Column() {
              Text('日期')
                .fontSize(10)
                .fontColor(colors(this.theme).muted2)
                .height(GANTT_HEADER)
                .padding({ left: SPACE_MD })
              Text('项目')
                .fontSize(10)
                .fontColor(colors(this.theme).muted2)
                .height(GANTT_PROJECT_ROW)
                .padding({ left: SPACE_MD })
              ForEach(
                this.ganttBars(),
                (bar: GanttBar, index: number) => {
                  Text(bar.title)
                    .fontSize(FONT_XS)
                    .fontColor(bar.done ? colors(this.theme).muted2 : colors(this.theme).inkSoft)
                    .width('100%')
                    .height(GANTT_LANE)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .padding({ left: SPACE_MD })
                    .onClick(() => Nav.push(new Route(Routes.taskEdit, this.projectId, bar.id)))
                },
                (bar: GanttBar, index: number) => `gl-${bar.id}-${index}-${this.zoom}-${this.storeVersion}`,
              )
            }
            .width(GANTT_LABEL_W)
            .alignItems(HorizontalAlign.Start)

            Scroll(this.scroller) {
              Stack({ alignContent: Alignment.TopStart }) {
                Row()
                  .width(this.dayWidth())
                  .height(this.ganttHeight())
                  .backgroundColor(colors(this.theme).primarySoft)
                  .position({ x: this.todayIndex() * this.dayWidth(), y: 0 })

                ForEach(
                  this.ganttDays(),
                  (day: string, index: number) => {
                    Row()
                      .width(1)
                      .height(this.ganttHeight())
                      .backgroundColor(colors(this.theme).line)
                      .position({ x: index * this.dayWidth(), y: 0 })
                  },
                  (day: string, index: number) => `gg-${day}-${index}-${this.zoom}-${this.storeVersion}`,
                )

                ForEach(
                  this.ganttDays(),
                  (day: string, index: number) => {
                    Text(this.dayHeaderText(day, index))
                      .fontSize(10)
                      .fontColor(index === this.todayIndex() ? colors(this.theme).accent : colors(this.theme).muted2)
                      .fontWeight(FontWeight.Medium)
                      .width(this.headerLabelWidth())
                      .textAlign(TextAlign.Center)
                      .position({ x: this.headerLabelOffset(index), y: 7 })
                  },
                  (day: string, index: number) => `gh-${day}-${index}-${this.zoom}-${this.storeVersion}`,
                )

                Row()
                  .width(this.projectBarWidth())
                  .height(12)
                  .borderRadius(6)
                  .backgroundColor(alpha(this.projectColor(), 0.42))
                  .position({ x: this.projectBarLeft(), y: GANTT_HEADER + 9 })

                ForEach(
                  this.ganttBars(),
                  (bar: GanttBar, index: number) => {
                    Row() {
                      Text(bar.title)
                        .fontSize(10)
                        .fontColor(bar.done ? colors(this.theme).muted : colors(this.theme).primaryInk)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .padding({ left: 6, right: 6 })
                    }
                    .width(this.barWidth(bar))
                    .height(GANTT_BAR_H)
                    .borderRadius(7)
                    .backgroundColor(bar.done ? colors(this.theme).bgSoft : bar.color)
                    .alignItems(VerticalAlign.Center)
                    .position({ x: this.barLeft(bar), y: this.barY(bar) })
                    .onClick(() => Nav.push(new Route(Routes.taskEdit, this.projectId, bar.id)))
                  },
                  (bar: GanttBar, index: number) => `gb-${bar.id}-${index}-${this.zoom}-${this.storeVersion}`,
                )

                Row()
                  .width(1.5)
                  .height(this.ganttHeight())
                  .backgroundColor(colors(this.theme).accent)
                  .position({ x: this.todayLineX(), y: 0 })
              }
              .width(this.ganttWidth())
              .height(this.ganttHeight())
              .onAppear(() => this.scrollToToday())
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .layoutWeight(1)
            .height(this.ganttHeight())
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding({ bottom: SPACE_MD })
        }
      }
      .width('100%')
    }
  }

  @Builder
  body(project: Project) {
    Column() {
      Column() {
        this.heroCard()
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_MD })

      // 01 任务清单
      Column() {
        SectionTitle({
          text: '任务清单',
          action: '＋ 添加任务',
          onAction: () => this.addTask(),
        })
        Card({ cardPadding: SPACE_SM }) {
          if (this.tasks().length === 0) {
            Column() {
              Icon({ name: 'check-circle', iconSize: 28, tint: colors(this.theme).muted2 })
              Text('还没有任务')
                .fontSize(FONT_MD)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).ink)
                .margin({ top: SPACE_SM })
              Text('把项目拆成能动手的小步骤，进度就会自己长出来。')
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).muted)
                .textAlign(TextAlign.Center)
                .margin({ top: SPACE_XS })
              PrimaryButton({ text: '添加第一个任务', onTap: () => this.addTask() })
                .margin({ top: SPACE_MD })
            }
            .width('100%')
            .padding({ top: SPACE_LG, bottom: SPACE_LG })
          } else {
            ForEach(
              this.tasks(),
              (task: Task, index: number) => {
                this.taskRow(project, task)
                if (index < this.tasks().length - 1) {
                  Divider().color(colors(this.theme).line).strokeWidth(1).margin({ left: 44, right: SPACE_SM })
                }
              },
              (task: Task, index: number) =>
                `pt-${task.id}-${index}-${task.done}-${task.title}-${task.startDate}-${task.endDate}-${this.storeVersion}`,
            )
          }
        }
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_XL })

      // 02 甘特图
      Column() {
        SectionTitle({ text: '甘特图', action: '自动排期', onAction: () => this.runAutoSchedule() })
        this.ganttCard()
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_XL })

      // 03 关联日程
      Column() {
        SectionTitle({
          text: '关联日程',
          action: '＋ 新建',
          onAction: () => Nav.push(new Route(Routes.eventEdit, '', todayStr())),
        })
        Card({ cardPadding: SPACE_MD }) {
          if (this.relatedEvents().length === 0) {
            Text('还没有关联的日程，在新建日程时选择这个项目即可。')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .padding({ top: SPACE_SM, bottom: SPACE_SM })
          } else {
            ForEach(
              this.relatedEvents(),
              (ev: EventItem, index: number) => {
                this.relatedEventRow(ev)
                if (index < this.relatedEvents().length - 1) {
                  Divider().color(colors(this.theme).line).strokeWidth(1).margin({ left: SPACE_SM })
                }
              },
              (ev: EventItem, index: number) =>
                `pe-${ev.id}-${index}-${ev.title}-${ev.date}-${ev.done}-${ev.start}-${this.storeVersion}`,
            )
          }
        }
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_XL })

      // 04 关联账目
      Column() {
        SectionTitle({
          text: '关联账目',
          action: '记一笔',
          onAction: () => Nav.push(new Route(Routes.transactionEdit, '', this.projectId)),
        })
        Card({ cardPadding: SPACE_MD }) {
          Row() {
            Column() {
              Text('支出').fontSize(FONT_XS).fontColor(colors(this.theme).muted)
              Text(formatMoney(this.relatedExpense()))
                .fontSize(FONT_LG)
                .fontWeight(FontWeight.Bold)
                .fontColor(colors(this.theme).ink)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Column() {
              Text('收入').fontSize(FONT_XS).fontColor(colors(this.theme).muted)
              Text(formatMoney(this.relatedIncome()))
                .fontSize(FONT_LG)
                .fontWeight(FontWeight.Bold)
                .fontColor(colors(this.theme).green)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ top: SPACE_SM, bottom: SPACE_SM })

          if (this.relatedTx().length > 0) {
            Divider().color(colors(this.theme).line).strokeWidth(1)
            ForEach(
              this.relatedTx(),
              (tx: Transaction, index: number) => {
                this.relatedTxRow(tx)
                if (index < this.relatedTx().length - 1) {
                  Divider().color(colors(this.theme).line).strokeWidth(1).margin({ left: 44 })
                }
              },
              (tx: Transaction, index: number) =>
                `px-${tx.id}-${index}-${tx.amount}-${tx.type}-${tx.category}-${tx.note}-${this.storeVersion}`,
            )
          } else {
            Text('还没有关联的账目。')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .padding({ top: SPACE_SM, bottom: SPACE_SM })
          }

          Divider().color(colors(this.theme).line).strokeWidth(1)
          Row() {
            Text('查看报销明细')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).primary)
              .fontWeight(FontWeight.Medium)
            Blank()
            Icon({ name: 'chevron-right', iconSize: 16, tint: colors(this.theme).muted2 })
          }
          .width('100%')
          .padding({ top: SPACE_SM, bottom: SPACE_SM })
          .alignItems(VerticalAlign.Center)
          .onClick(() => Nav.push(new Route(Routes.reimbursement, this.projectId)))
        }
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_XL })

      // 05 项目信息
      Column() {
        SectionTitle({ text: '项目信息' })
        Card({ cardPadding: SPACE_MD }) {
          Column() {
            this.infoRow('状态', false)
            Divider().color(colors(this.theme).line).strokeWidth(1)
            this.infoRow('起止日期', false)
            Divider().color(colors(this.theme).line).strokeWidth(1)
            this.infoRow('预算', false)
            Divider().color(colors(this.theme).line).strokeWidth(1)
            this.infoRow('已花费', true)
            Divider().color(colors(this.theme).line).strokeWidth(1)
            this.infoRow('任务进度', false)
            Divider().color(colors(this.theme).line).strokeWidth(1)
            this.infoRow('创建于', false)
          }
          .width('100%')

          if (this.description() !== '') {
            Divider().color(colors(this.theme).line).strokeWidth(1).margin({ top: SPACE_SM })
            Text(this.description())
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).inkSoft)
              .lineHeight(22)
              .width('100%')
              .margin({ top: SPACE_MD })
          }
        }
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_XL })

      // 06 项目位置
      Column() {
        SectionTitle({
          text: '项目位置',
          action: this.hasLocation() ? '位置设置' : '记录位置',
          onAction: () => Nav.push(new Route(Routes.projectLocation, this.projectId)),
        })
        Card({ cardPadding: SPACE_MD }) {
          if (this.hasLocation()) {
            Row() {
              Stack() {
                Icon({ name: 'map-pin', iconSize: 18, tint: colors(this.theme).primary })
              }
              .width(36)
              .height(36)
              .borderRadius(12)
              .backgroundColor(colors(this.theme).primarySoft)

              Column() {
                Text(this.locationAddress())
                  .fontSize(FONT_MD)
                  .fontColor(colors(this.theme).ink)
                  .fontWeight(FontWeight.Medium)
                Text(this.locationCoords())
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted2)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .margin({ left: SPACE_SM })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(`记录于 ${this.locationTime()}`)
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .margin({ top: SPACE_SM })

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(
                this.navLinks(),
                (link: NavLink, index: number) => {
                  Text(link.name)
                    .fontSize(FONT_SM)
                    .fontColor(colors(this.theme).primary)
                    .backgroundColor(colors(this.theme).primarySoft)
                    .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_XS + 2, bottom: SPACE_XS + 2 })
                    .borderRadius(RADIUS_PILL)
                    .margin({ right: SPACE_SM, top: SPACE_SM })
                    .onClick(() => this.openNav(link.name, link.url))
                },
                (link: NavLink, index: number) => `nl-${link.name}-${index}-${link.url}`,
              )
            }
            .width('100%')
            .margin({ top: SPACE_XS })
          } else {
            Column() {
              Text('还没有记录项目位置')
                .fontSize(FONT_MD)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).ink)
              Text('记录项目所在地，之后可以直接选择地图应用导航前往。')
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).muted)
                .textAlign(TextAlign.Center)
                .margin({ top: SPACE_XS })
              PrimaryButton({ text: '记录位置', onTap: () => Nav.push(new Route(Routes.projectLocation, this.projectId)) })
                .margin({ top: SPACE_MD })
            }
            .width('100%')
            .padding({ top: SPACE_SM, bottom: SPACE_SM })
          }
        }
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_XL })

      Row() {
        GhostButton({ text: '删除项目', danger: true, onTap: () => this.confirmDeleteProject() })
          .layoutWeight(1)
        PrimaryButton({
          text: '编辑项目',
          onTap: () => Nav.push(new Route(Routes.projectEdit, this.projectId)),
        })
          .layoutWeight(1)
          .margin({ left: SPACE_MD })
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_XL, bottom: SPACE_XXL })
    }
    .width('100%')
  }

  build() {
    Column() {
      if (this.project() !== null) {
        PageHeader({
          title: this.projectName(),
          rightText: '编辑',
          onRight: () => Nav.push(new Route(Routes.projectEdit, this.projectId)),
        })
        Scroll() {
          this.body(this.project() as Project)
        }
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .layoutWeight(1)
        .align(Alignment.Top)
      } else {
        PageHeader({ title: '项目' })
        Scroll() {
          Column() {
            EmptyState({
              icon: 'inbox',
              title: '项目不存在',
              hint: '它可能已经被删除，回到项目列表看看其他事吧。',
              actionText: '返回项目列表',
              onAction: () => Nav.reset(new Route(Routes.projects)),
            })
              .margin({ top: SPACE_XXL })
          }
          .width('100%')
          .padding({ left: SPACE_LG, right: SPACE_LG })
        }
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .align(Alignment.Top)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
