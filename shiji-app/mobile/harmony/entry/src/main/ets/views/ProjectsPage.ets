import { Nav, Route, Routes } from '../common/Nav';
import { AppTextInput, Card, ChoiceChip, EmptyState, Icon, Pill, ProgressBar, SectionTitle, StatTile } from '../common/Components';
import {
  alpha,
  colors,
  SPACE_XS,
  SPACE_SM,
  SPACE_MD,
  SPACE_LG,
  SPACE_XL,
  SPACE_XXL,
  FONT_XS,
  FONT_SM,
  FONT_LG,
  FONT_XXL,
  RADIUS_PILL
} from '../common/Theme';
import { Store } from '../core/Store';
import { Project, PROJECT_STATUS_LABELS, PROJECT_STATUS_LIST, StatusOption } from '../core/Models';
import { ProjectStats, projectOrder, projectStats } from '../core/Normalize';
import { formatDateRange, formatMoney, todayStr } from '../core/DateUtils';

interface FilterOption {
  key: string;
  label: string;
}

// 项目列表：统计、状态筛选、搜索、项目卡、新建入口
@Component
export struct ProjectsPage {
  @StorageLink('theme') theme: string = 'light';
  @StorageLink('storeVersion') storeVersion: number = 0;
  @State query: string = '';
  @State filter: string = 'all';

  // ---------- 数据 ----------

  private allProjects(): Project[] {
    if (this.storeVersion < 0) {
      return [];
    }
    return Store.state.projects.slice();
  }

  private filterOptions(): FilterOption[] {
    const list: FilterOption[] = [];
    const all: FilterOption = { key: 'all', label: '全部' };
    list.push(all);
    for (let i = 0; i < PROJECT_STATUS_LIST.length; i++) {
      const item: StatusOption = PROJECT_STATUS_LIST[i];
      const opt: FilterOption = { key: item.key, label: item.label };
      list.push(opt);
    }
    return list;
  }

  private countOf(key: string): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    const projects: Project[] = Store.state.projects;
    if (key === 'all') {
      return projects.length;
    }
    let count: number = 0;
    for (let i = 0; i < projects.length; i++) {
      if (projects[i].status === key) {
        count += 1;
      }
    }
    return count;
  }

  private activeCount(): number {
    return this.countOf('active');
  }

  private doneCount(): number {
    return this.countOf('done');
  }

  private totalBudget(): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    let total: number = 0;
    const projects: Project[] = Store.state.projects;
    for (let i = 0; i < projects.length; i++) {
      if (projects[i].budget > 0) {
        total += projects[i].budget;
      }
    }
    return total;
  }

  private totalSpent(): number {
    if (this.storeVersion < 0) {
      return 0;
    }
    let total: number = 0;
    const projects: Project[] = Store.state.projects;
    for (let i = 0; i < projects.length; i++) {
      total += projectStats(Store.state, projects[i], todayStr()).spent;
    }
    return total;
  }

  private budgetHint(): string {
    if (this.totalBudget() <= 0) {
      return '未设预算';
    }
    return `已花 ${formatMoney(this.totalSpent())}`;
  }

  private projectCountHint(): string {
    return `共 ${this.allProjects().length} 个项目`;
  }

  private filteredProjects(): Project[] {
    if (this.storeVersion < 0) {
      return [];
    }
    const keyword: string = this.query.trim().toLowerCase();
    const list: Project[] = [];
    const projects: Project[] = Store.state.projects;
    for (let i = 0; i < projects.length; i++) {
      const p: Project = projects[i];
      if (this.filter !== 'all' && p.status !== this.filter) {
        continue;
      }
      if (keyword !== '') {
        const hay: string = `${p.name} ${p.description}`.toLowerCase();
        if (hay.indexOf(keyword) < 0) {
          continue;
        }
      }
      list.push(p);
    }
    list.sort((a: Project, b: Project) => {
      const order: number = projectOrder(a) - projectOrder(b);
      if (order !== 0) {
        return order;
      }
      return b.createdAt - a.createdAt;
    });
    return list;
  }

  private hasFilter(): boolean {
    return this.filter !== 'all' || this.query.trim() !== '';
  }

  private clearFilter(): void {
    this.filter = 'all';
    this.query = '';
  }

  // ---------- 展示辅助 ----------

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

  private progressOf(project: Project): number {
    return this.statsOf(project).progress;
  }

  private progressText(project: Project): string {
    return `${Math.round(this.progressOf(project) * 100)}%`;
  }

  private taskText(project: Project): string {
    const stats: ProjectStats = this.statsOf(project);
    return `任务 ${stats.done}/${stats.tasks}`;
  }

  private budgetText(project: Project): string {
    const stats: ProjectStats = this.statsOf(project);
    if (stats.budget <= 0) {
      return `已花 ${formatMoney(stats.spent)} · 未设预算`;
    }
    return `已花 ${formatMoney(stats.spent)} / ${formatMoney(stats.budget)}`;
  }

  private budgetTint(project: Project): string {
    const stats: ProjectStats = this.statsOf(project);
    return stats.budget > 0 && stats.spent > stats.budget ? colors(this.theme).accent : colors(this.theme).muted;
  }

  private dateText(project: Project): string {
    if (project.startDate === '' && project.endDate === '') {
      return '未设起止日期';
    }
    return formatDateRange(project.startDate, project.endDate);
  }

  private listTitle(): string {
    if (this.filter === 'all' && this.query.trim() === '') {
      return `全部项目 · ${this.allProjects().length}`;
    }
    return `筛选结果 · ${this.filteredProjects().length}`;
  }

  // ---------- 构建 ----------

  @Builder
  projectCard(project: Project) {
    Column() {
      Card() {
        Column() {
          Row() {
            Row()
              .width(10)
              .height(10)
              .borderRadius(5)
              .backgroundColor(project.color)
            Text(project.name)
              .fontSize(FONT_LG)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .margin({ left: SPACE_SM })
            Pill({
              text: this.statusLabel(project.status),
              tint: this.statusTint(project.status),
              bg: this.statusBg(project.status)
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (project.description !== '') {
            Text(project.description)
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: SPACE_SM })
          }

          Row() {
            Text(`进度 ${this.progressText(project)}`)
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).inkSoft)
            Blank()
            Text(this.taskText(project))
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted)
          }
          .width('100%')
          .margin({ top: SPACE_MD })

          ProgressBar({ value: this.progressOf(project), tint: project.color, barHeight: 6 })
            .margin({ top: SPACE_XS })

          Row() {
            Icon({ name: 'calendar', iconSize: 14, tint: colors(this.theme).muted2 })
            Text(this.dateText(project))
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted)
              .margin({ left: SPACE_XS })
            Blank()
            Icon({ name: 'wallet', iconSize: 14, tint: colors(this.theme).muted2 })
            Text(this.budgetText(project))
              .fontSize(FONT_XS)
              .fontColor(this.budgetTint(project))
              .margin({ left: SPACE_XS })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .margin({ top: SPACE_MD })

          Row() {
            Blank()
            Text('查看详情 →')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).primary)
          }
          .width('100%')
          .margin({ top: SPACE_SM })
        }
        .width('100%')
      }
    }
    .width('100%')
    .onClick(() => Nav.push(new Route(Routes.projectDetail, project.id)))
  }

  build() {
    Scroll() {
      Column() {
        // 标题区
        Row() {
          Column() {
            Text('项目')
              .fontSize(FONT_XXL)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
            Text('把想做成的事，拆成一步一步。')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .margin({ top: SPACE_XS })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Text('＋ 新建')
            .fontSize(FONT_SM)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).primaryInk)
            .backgroundColor(colors(this.theme).primary)
            .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
            .borderRadius(RADIUS_PILL)
            .onClick(() => Nav.push(new Route(Routes.projectEdit)))
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: SPACE_SM, bottom: SPACE_LG })

        // 统计
        Row() {
          Column() {
            StatTile({ label: '进行中', value: `${this.activeCount()}`, hint: this.projectCountHint() })
          }
          .layoutWeight(1)

          Column() {
            StatTile({ label: '已完成', value: `${this.doneCount()}`, hint: '做成的每一件' })
          }
          .layoutWeight(1)
          .margin({ left: SPACE_SM })

          Column() {
            StatTile({
              label: '预算',
              value: this.totalBudget() > 0 ? formatMoney(this.totalBudget()) : '未设',
              hint: this.budgetHint(),
              tint: colors(this.theme).blue
            })
          }
          .layoutWeight(1)
          .margin({ left: SPACE_SM })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        // 搜索
        AppTextInput({
          value: this.query,
          placeholder: '搜索项目名称或说明',
          maxLength: 60,
          onChange: (value: string) => {
            this.query = value;
          }
        })
          .margin({ top: SPACE_LG })

        // 状态筛选
        Scroll() {
          Row() {
            ForEach(this.filterOptions(), (opt: FilterOption, index: number) => {
              ChoiceChip({
                text: `${opt.label} ${this.countOf(opt.key)}`,
                active: this.filter === opt.key,
                onTap: () => {
                  this.filter = opt.key;
                }
              })
                .margin({ right: SPACE_SM })
            }, (opt: FilterOption, index: number) => `${opt.key}-${this.filter === opt.key ? '1' : '0'}-${this.countOf(opt.key)}`)
          }
          .height(40)
          .alignItems(VerticalAlign.Center)
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({ top: SPACE_MD })

        // 列表
        Column() {
          SectionTitle({
            text: this.listTitle(),
            action: this.hasFilter() ? '清除筛选' : '',
            onAction: () => this.clearFilter()
          })
        }
        .width('100%')
        .margin({ top: SPACE_LG })

        if (this.allProjects().length === 0) {
          Card() {
            EmptyState({
              icon: 'folder',
              title: '还没有项目',
              hint: '把想做成的事，拆成一步一步。先建一个项目，再往里添任务。',
              actionText: '新建项目',
              onAction: () => Nav.push(new Route(Routes.projectEdit))
            })
          }
        } else if (this.filteredProjects().length === 0) {
          Card() {
            EmptyState({
              icon: 'search',
              title: '没有匹配的项目',
              hint: '换个关键词，或者清除筛选看看全部项目。',
              actionText: '清除筛选',
              onAction: () => this.clearFilter()
            })
          }
        } else {
          ForEach(this.filteredProjects(), (project: Project, index: number) => {
            Column() {
              this.projectCard(project)
            }
            .width('100%')
            .margin({ bottom: SPACE_MD })
          }, (project: Project, index: number) => `${project.id}-${index}-${this.storeVersion}`)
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
