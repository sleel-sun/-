import { confirmAction, Nav } from '../common/Nav';
import {
  AppTextArea,
  AppTextInput,
  ChoiceChip,
  FormField,
  GhostButton,
  Icon,
  IconButton,
  PageHeader,
  PrimaryButton,
} from '../common/Components';
import {
  colors,
  FONT_MD,
  FONT_SM,
  FONT_XS,
  RADIUS_MD,
  SPACE_LG,
  SPACE_MD,
  SPACE_SM,
  SPACE_XS,
  SPACE_XXL,
} from '../common/Theme';
import { Store } from '../core/Store';
import {
  PROJECT_COLORS,
  PROJECT_STATUS_ACTIVE,
  PROJECT_STATUS_LIST,
  Project,
  StatusOption,
  Task,
} from '../core/Models';
import { addDays, dayLabel, diffDays, isValidDate, todayStr, uid } from '../core/DateUtils';

// 新建 / 编辑项目
@Component
export struct ProjectEditPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop projectId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  @State name: string = '';
  @State description: string = '';
  @State color: string = PROJECT_COLORS[0];
  @State status: string = PROJECT_STATUS_ACTIVE;
  @State budget: string = '';
  @State startDate: string = todayStr();
  @State endDate: string = addDays(todayStr(), 30);
  @State draftTasks: string[] = [];
  @State newTask: string = '';

  private editing: boolean = false;
  private createdAt: number = 0;

  aboutToAppear(): void {
    const existing: Project | null = this.findProject();
    if (existing === null) {
      return;
    }
    this.editing = true;
    this.createdAt = existing.createdAt;
    this.name = existing.name;
    this.description = existing.description;
    this.color = existing.color;
    this.status = existing.status;
    this.budget = existing.budget > 0 ? `${existing.budget}` : '';
    this.startDate = existing.startDate;
    this.endDate = existing.endDate;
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

  private existingTaskCount(): number {
    const existing: Project | null = this.findProject();
    return existing !== null ? existing.tasks.length : 0;
  }

  private durationDays(): number {
    const start: string = this.startDate.trim();
    const end: string = this.endDate.trim();
    if (!isValidDate(start) || !isValidDate(end)) {
      return 0;
    }
    return diffDays(start, end) + 1;
  }

  private dateHint(): string {
    const start: string = this.startDate.trim();
    const end: string = this.endDate.trim();
    if (!isValidDate(start) || !isValidDate(end)) {
      return '日期格式：YYYY-MM-DD';
    }
    if (end < start) {
      return '结束日期不能早于开始日期';
    }
    return `共 ${this.durationDays()} 天 · ${dayLabel(start)} 至 ${dayLabel(end)}`;
  }

  private dateHintColor(): string {
    const start: string = this.startDate.trim();
    const end: string = this.endDate.trim();
    if (!isValidDate(start) || !isValidDate(end) || end < start) {
      return colors(this.theme).accent;
    }
    return colors(this.theme).muted2;
  }

  private addDraftTask(): void {
    const title: string = this.newTask.trim();
    if (title.length === 0) {
      Nav.toast('请填写任务标题');
      return;
    }
    if (this.draftTasks.length >= 80) {
      Nav.toast('任务最多 80 条');
      return;
    }
    this.draftTasks.push(title);
    this.newTask = '';
  }

  private removeDraftTask(index: number): void {
    const next: string[] = [];
    for (let i = 0; i < this.draftTasks.length; i++) {
      if (i !== index) {
        next.push(this.draftTasks[i]);
      }
    }
    this.draftTasks = next;
  }

  private buildTasks(): Task[] {
    const existing: Project | null = this.findProject();
    if (existing !== null) {
      return existing.tasks;
    }
    const tasks: Task[] = [];
    for (let i = 0; i < this.draftTasks.length; i++) {
      const task: Task = {
        id: uid('task'),
        title: this.draftTasks[i],
        done: false,
        completedAt: null,
        startDate: null,
        endDate: null,
      };
      tasks.push(task);
    }
    return tasks;
  }

  private save(): void {
    const name: string = this.name.trim();
    if (name.length === 0) {
      Nav.toast('请填写项目名称');
      return;
    }
    const startDate: string = this.startDate.trim();
    const endDate: string = this.endDate.trim();
    if (!isValidDate(startDate)) {
      Nav.toast('开始日期格式应为 YYYY-MM-DD');
      return;
    }
    if (!isValidDate(endDate)) {
      Nav.toast('结束日期格式应为 YYYY-MM-DD');
      return;
    }
    if (endDate < startDate) {
      Nav.toast('结束日期不能早于开始日期');
      return;
    }
    const budgetText: string = this.budget.trim();
    const budget: number = budgetText === '' ? 0 : Number(budgetText);
    if (!Number.isFinite(budget) || budget < 0) {
      Nav.toast('预算请填写不小于 0 的数字');
      return;
    }
    const existing: Project | null = this.findProject();
    const project: Project = {
      id: existing !== null ? existing.id : uid('p'),
      name: name,
      description: this.description.trim(),
      color: this.color,
      status: this.status,
      budget: budget,
      startDate: startDate,
      endDate: endDate,
      tasks: this.buildTasks(),
      createdAt: existing !== null ? existing.createdAt : Date.now(),
      location: existing !== null ? existing.location : null,
    };
    Store.upsertProject(project);
    Nav.toast(this.editing ? '项目已保存' : '项目已创建');
    Nav.back();
  }

  private remove(): void {
    if (!this.editing) {
      return;
    }
    confirmAction('删除项目', '项目下的任务、关联日程与位置会一并移除，账目会保留。确定删除吗？', '删除')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        Store.deleteProject(this.projectId);
        Nav.toast('项目已删除');
        Nav.back();
      });
  }

  @Builder
  colorSwatch(item: string, index: number) {
    Stack() {
      if (this.color === item) {
        Icon({ name: 'check', iconSize: 16, tint: colors(this.theme).primaryInk })
      }
    }
    .width(38)
    .height(38)
    .borderRadius(19)
    .backgroundColor(item)
    .border({ width: this.color === item ? 2 : 0, color: colors(this.theme).ink })
    .margin({ right: SPACE_SM, bottom: SPACE_SM })
    .onClick(() => {
      this.color = item;
    })
  }

  build() {
    Column() {
      PageHeader({
        title: this.editing ? '编辑项目' : '新建项目',
        subtitle: this.editing ? '调整名称、颜色、状态与周期' : '把想做成的事，拆成一个项目',
        rightText: '保存',
        onRight: () => this.save(),
      })

      Scroll() {
        Column() {
          FormField({ label: '项目名称', hint: '最多 60 个字，尽量写成一件具体的目标' }) {
            AppTextInput({
              value: this.name,
              placeholder: '例如：时迹 2.7 发布准备',
              maxLength: 60,
              onChange: (value: string) => {
                this.name = value;
              },
            })
          }

          FormField({ label: '项目描述', hint: '这个项目想达成什么、边界在哪里' }) {
            AppTextArea({
              value: this.description,
              placeholder: '写清楚项目目标与范围，之后回看更容易接上进度…',
              minHeight: 100,
              maxLength: 300,
              onChange: (value: string) => {
                this.description = value;
              },
            })
          }

          FormField({ label: '项目颜色', hint: '颜色会用在进度条、甘特图与日程圆点上' }) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(
                PROJECT_COLORS,
                (item: string, index: number) => {
                  this.colorSwatch(item, index)
                },
                (item: string, index: number) => `pc-${item}-${index}-${this.color === item ? 'on' : 'off'}`,
              )
            }
            .width('100%')
          }

          FormField({ label: '项目状态' }) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(
                PROJECT_STATUS_LIST,
                (option: StatusOption, index: number) => {
                  ChoiceChip({
                    text: option.label,
                    active: this.status === option.key,
                    activeColor: colors(this.theme).primary,
                    onTap: () => {
                      this.status = option.key;
                    },
                  })
                },
                (option: StatusOption, index: number) =>
                  `ps-${option.key}-${index}-${this.status === option.key ? 'on' : 'off'}`,
              )
            }
            .width('100%')
          }

          FormField({ label: '项目预算', hint: '留空或填 0 表示不设预算；预算会用于统计与超支提醒' }) {
            AppTextInput({
              value: this.budget,
              placeholder: '0.00',
              maxLength: 12,
              onChange: (value: string) => {
                this.budget = value;
              },
            })
          }

          Row() {
            Column() {
              FormField({ label: '开始日期' }) {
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
              FormField({ label: '结束日期' }) {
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

          Text(this.dateHint())
            .fontSize(FONT_XS)
            .fontColor(this.dateHintColor())
            .width('100%')
            .margin({ top: -SPACE_SM, bottom: SPACE_LG })

          if (this.editing) {
            FormField({ label: '项目任务', hint: '已有任务在项目详情页中勾选、编辑与排期，这里不会改动它们。' }) {
              Column() {
                Text(`当前共 ${this.existingTaskCount()} 个任务`)
                  .fontSize(FONT_MD)
                  .fontColor(colors(this.theme).ink)
                Text('需要新增任务？保存后进入项目详情，点「＋ 添加任务」。')
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted2)
                  .margin({ top: 4 })
              }
              .width('100%')
              .padding(SPACE_MD)
              .backgroundColor(colors(this.theme).bgSoft)
              .borderRadius(RADIUS_MD)
              .alignItems(HorizontalAlign.Start)
            }
          } else {
            FormField({ label: '初始任务', hint: '可以先列几件要做的事，之后在项目详情里继续补充、排期。' }) {
              Column() {
                if (this.draftTasks.length === 0) {
                  Text('还没有初始任务，也可以留空，创建后再补。')
                    .fontSize(FONT_XS)
                    .fontColor(colors(this.theme).muted2)
                    .width('100%')
                    .margin({ bottom: SPACE_SM })
                } else {
                  ForEach(
                    this.draftTasks,
                    (item: string, index: number) => {
                      Row() {
                        Text(`${index + 1}. ${item}`)
                          .fontSize(FONT_SM)
                          .fontColor(colors(this.theme).ink)
                          .layoutWeight(1)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        IconButton({
                          name: 'trash',
                          iconSize: 16,
                          onTap: () => this.removeDraftTask(index),
                        })
                      }
                      .width('100%')
                      .padding({ left: SPACE_MD, right: SPACE_XS, top: SPACE_XS, bottom: SPACE_XS })
                      .backgroundColor(colors(this.theme).surface)
                      .borderRadius(RADIUS_MD)
                      .border({ width: 1, color: colors(this.theme).line })
                      .margin({ bottom: SPACE_SM })
                      .alignItems(VerticalAlign.Center)
                    },
                    (item: string, index: number) => `dt-${index}-${item}`,
                  )
                }

                Row() {
                  Column() {
                    AppTextInput({
                      value: this.newTask,
                      placeholder: '输入任务标题，如：整理发布清单',
                      maxLength: 80,
                      onChange: (value: string) => {
                        this.newTask = value;
                      },
                    })
                  }
                  .layoutWeight(1)

                  Text('添加')
                    .fontSize(FONT_MD)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(colors(this.theme).primary)
                    .padding({ left: SPACE_MD, right: SPACE_SM, top: SPACE_SM, bottom: SPACE_SM })
                    .onClick(() => this.addDraftTask())
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }
          }

          PrimaryButton({
            text: this.editing ? '保存修改' : '创建项目',
            onTap: () => this.save(),
          })

          if (this.editing) {
            Column() {
              GhostButton({
                text: '删除项目',
                danger: true,
                onTap: () => this.remove(),
              })
            }
            .width('100%')
            .margin({ top: SPACE_SM })
          }

          Text(this.editing ? '修改会立即同步到项目列表与详情页。' : '创建后可以继续添加任务、排期、关联账目与位置。')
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
