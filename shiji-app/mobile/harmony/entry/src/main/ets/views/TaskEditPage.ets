import { confirmAction, Nav } from '../common/Nav';
import {
  AppTextInput,
  ChoiceChip,
  FormField,
  GhostButton,
  PageHeader,
  PrimaryButton,
} from '../common/Components';
import {
  colors,
  FONT_MD,
  FONT_XS,
  RADIUS_MD,
  SPACE_LG,
  SPACE_MD,
  SPACE_SM,
  SPACE_XXL,
} from '../common/Theme';
import { Store } from '../core/Store';
import { Project, Task } from '../core/Models';
import { DateRange, nextTaskRange } from '../core/Gantt';
import { addDays, dayLabel, isValidDate, todayStr, uid } from '../core/DateUtils';

// 新建 / 编辑项目任务
@Component
export struct TaskEditPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop projectId: string = '';
  @Prop taskId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  @State title: string = '';
  @State startDate: string = '';
  @State endDate: string = '';
  @State done: boolean = false;

  private editing: boolean = false;
  private completedAt: number | null = null;

  aboutToAppear(): void {
    const existing: Task | null = this.findTask();
    if (existing === null) {
      // 新建任务默认排期：接在项目已有任务之后，夹在项目周期内
      const project: Project | null = this.findProject();
      if (project !== null) {
        const range: DateRange | null = this.autoRangeForProject(project);
        if (range !== null) {
          this.startDate = range.start;
          this.endDate = range.end;
        }
      }
      return;
    }
    this.editing = true;
    this.completedAt = existing.completedAt;
    this.title = existing.title;
    this.startDate = existing.startDate !== null ? existing.startDate : '';
    this.endDate = existing.endDate !== null ? existing.endDate : '';
    this.done = existing.done;
  }

  private findProject(): Project | null {
    if (this.projectId === '') {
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

  private findTask(): Task | null {
    if (this.taskId === '') {
      return null;
    }
    const project: Project | null = this.findProject();
    if (project === null) {
      return null;
    }
    for (let i = 0; i < project.tasks.length; i++) {
      if (project.tasks[i].id === this.taskId) {
        return project.tasks[i];
      }
    }
    return null;
  }

  private projectName(): string {
    const project: Project | null = this.findProject();
    return project !== null ? project.name : '';
  }

  private dateHint(): string {
    const start: string = this.startDate.trim();
    const end: string = this.endDate.trim();
    if (start === '' && end === '') {
      return '留空表示未排期，不会出现在总览与日历；可点「自动排期」或手动填写日期。';
    }
    if (start !== '' && !isValidDate(start)) {
      return '开始日期格式应为 YYYY-MM-DD';
    }
    if (end !== '' && !isValidDate(end)) {
      return '结束日期格式应为 YYYY-MM-DD';
    }
    if (start === '') {
      return '只填结束日期时，开始日期会与结束日期相同。';
    }
    if (end === '') {
      return '只填开始日期时，任务会安排在这一天。';
    }
    if (end < start) {
      return '结束日期不能早于开始日期';
    }
    if (start === end) {
      return `${dayLabel(start)} 会在总览与日历中显示为待办`;
    }
    return `${dayLabel(start)} 至 ${dayLabel(end)}，每天都会在总览与日历中显示为待办`;
  }

  private dateHintColor(): string {
    const start: string = this.startDate.trim();
    const end: string = this.endDate.trim();
    if ((start !== '' && !isValidDate(start)) || (end !== '' && !isValidDate(end))) {
      return colors(this.theme).accent;
    }
    if (start !== '' && end !== '' && end < start) {
      return colors(this.theme).accent;
    }
    return colors(this.theme).muted2;
  }

  private pickStart(offset: number): void {
    const date: string = addDays(todayStr(), offset);
    this.startDate = date;
    if (this.endDate.trim() === '' || this.endDate.trim() < date) {
      this.endDate = date;
    }
  }

  private pickRange(days: number): void {
    const start: string = this.startDate.trim() !== '' && isValidDate(this.startDate.trim())
      ? this.startDate.trim()
      : todayStr();
    this.startDate = start;
    this.endDate = addDays(start, days);
  }

  // 自动排期：按项目周期与已有任务安排到下一段空档；编辑时排除当前任务本身
  private autoRangeForProject(project: Project): DateRange | null {
    const tasks: Task[] = [];
    const editing: boolean = this.editing;
    const taskId: string = this.taskId;
    for (let i = 0; i < project.tasks.length; i++) {
      if (editing && project.tasks[i].id === taskId) {
        continue;
      }
      tasks.push(project.tasks[i]);
    }
    return nextTaskRange(tasks, project.startDate, project.endDate);
  }

  private applyAutoRange(): void {
    const project: Project | null = this.findProject();
    if (project === null) {
      Nav.toast('所属项目不存在，无法自动排期');
      return;
    }
    const range: DateRange | null = this.autoRangeForProject(project);
    if (range === null) {
      Nav.toast('项目还没有起止日期，请先补全项目周期');
      return;
    }
    this.startDate = range.start;
    this.endDate = range.end;
  }

  private save(): void {
    if (this.findProject() === null) {
      Nav.toast('所属项目不存在，无法保存任务');
      return;
    }
    const title: string = this.title.trim();
    if (title.length === 0) {
      Nav.toast('请填写任务标题');
      return;
    }
    const startRaw: string = this.startDate.trim();
    const endRaw: string = this.endDate.trim();
    if (startRaw !== '' && !isValidDate(startRaw)) {
      Nav.toast('开始日期格式应为 YYYY-MM-DD');
      return;
    }
    if (endRaw !== '' && !isValidDate(endRaw)) {
      Nav.toast('结束日期格式应为 YYYY-MM-DD');
      return;
    }
    let startDate: string | null = startRaw !== '' ? startRaw : null;
    let endDate: string | null = endRaw !== '' ? endRaw : null;
    if (startDate !== null && endDate === null) {
      endDate = startDate;
    }
    if (startDate === null && endDate !== null) {
      startDate = endDate;
    }
    if (startDate !== null && endDate !== null && endDate < startDate) {
      Nav.toast('结束日期不能早于开始日期');
      return;
    }
    const existing: Task | null = this.findTask();
    const now: number = Date.now();
    const task: Task = {
      id: existing !== null ? existing.id : uid('task'),
      title: title,
      done: this.done,
      completedAt: this.done ? (this.completedAt !== null ? this.completedAt : now) : null,
      startDate: startDate,
      endDate: endDate,
    };
    Store.upsertTask(this.projectId, task);
    Nav.toast(this.editing ? '任务已保存' : '任务已添加');
    Nav.back();
  }

  private remove(): void {
    if (!this.editing) {
      return;
    }
    confirmAction('删除任务', '删除后无法恢复，确定删除这个任务吗？', '删除')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        Store.deleteTask(this.projectId, this.taskId);
        Nav.toast('任务已删除');
        Nav.back();
      });
  }

  @Builder
  switchRow(label: string, hint: string, isOn: boolean, onToggle: (on: boolean) => void) {
    Row() {
      Column() {
        Text(label)
          .fontSize(FONT_MD)
          .fontColor(colors(this.theme).ink)
        if (hint !== '') {
          Text(hint)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(colors(this.theme).primary)
        .onChange((on: boolean) => onToggle(on))
    }
    .width('100%')
    .padding(SPACE_MD)
    .backgroundColor(colors(this.theme).surface)
    .borderRadius(RADIUS_MD)
    .border({ width: 1, color: colors(this.theme).line })
    .margin({ bottom: SPACE_LG })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      PageHeader({
        title: this.editing ? '编辑任务' : '新建任务',
        subtitle: this.projectName() !== '' ? `所属项目：${this.projectName()}` : '项目任务',
        rightText: '保存',
        onRight: () => this.save(),
      })

      Scroll() {
        Column() {
          FormField({ label: '任务标题', hint: '最多 80 个字，写成能直接动手的一件事' }) {
            AppTextInput({
              value: this.title,
              placeholder: '例如：整理发布清单',
              maxLength: 80,
              onChange: (value: string) => {
                this.title = value;
              },
            })
          }

          Row() {
            Column() {
              FormField({ label: '开始日期', hint: '可留空（不进日程）' }) {
                AppTextInput({
                  value: this.startDate,
                  placeholder: 'YYYY-MM-DD',
                  maxLength: 10,
                  onChange: (value: string) => {
                    this.startDate = value;
                  },
                })
              }
            }
            .layoutWeight(1)
            .margin({ right: SPACE_SM })

            Column() {
              FormField({ label: '结束日期', hint: '可留空（不进日程）' }) {
                AppTextInput({
                  value: this.endDate,
                  placeholder: 'YYYY-MM-DD',
                  maxLength: 10,
                  onChange: (value: string) => {
                    this.endDate = value;
                  },
                })
              }
            }
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          Flex({ wrap: FlexWrap.Wrap }) {
            ChoiceChip({
              text: '今天',
              active: this.startDate === todayStr(),
              activeColor: colors(this.theme).primary,
              onTap: () => this.pickStart(0),
            })
            ChoiceChip({
              text: '明天',
              active: this.startDate === addDays(todayStr(), 1),
              activeColor: colors(this.theme).primary,
              onTap: () => this.pickStart(1),
            })
            ChoiceChip({
              text: '排 3 天',
              active: false,
              activeColor: colors(this.theme).primary,
              onTap: () => this.pickRange(2),
            })
            ChoiceChip({
              text: '排 1 周',
              active: false,
              activeColor: colors(this.theme).primary,
              onTap: () => this.pickRange(6),
            })
            ChoiceChip({
              text: '自动排期',
              active: false,
              activeColor: colors(this.theme).primary,
              onTap: () => this.applyAutoRange(),
            })
            ChoiceChip({
              text: '清空日期',
              active: false,
              activeColor: colors(this.theme).muted,
              onTap: () => {
                this.startDate = '';
                this.endDate = '';
              },
            })
          }
          .width('100%')
          .margin({ top: -SPACE_SM, bottom: SPACE_SM })

          Text(this.dateHint())
            .fontSize(FONT_XS)
            .fontColor(this.dateHintColor())
            .width('100%')
            .margin({ bottom: SPACE_LG })

          this.switchRow('已完成', '完成后任务会显示为划掉，并在项目进度里计入完成数。', this.done, (on: boolean) => {
            this.done = on;
          })

          PrimaryButton({
            text: this.editing ? '保存修改' : '添加任务',
            onTap: () => this.save(),
          })

          if (this.editing) {
            Column() {
              GhostButton({
                text: '删除任务',
                danger: true,
                onTap: () => this.remove(),
              })
            }
            .width('100%')
            .margin({ top: SPACE_SM })
          }

          Text(this.editing
            ? '修改会立即同步到项目详情、甘特图与总览/日历的待办。'
            : '保存后会出现在项目任务清单中，并按起止日期进入总览与日历的待办。')
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: SPACE_MD })
        }
        .width('100%')
        .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_MD, bottom: SPACE_XXL })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
