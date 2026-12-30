import { confirmAction, Nav } from '../common/Nav';
import {
  AppTextArea,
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
import { EventItem, Project, REMINDER_OPTIONS, ReminderOption } from '../core/Models';
import { addDays, dayLabel, isValidDate, isValidTime, timeToMinutes, todayStr, uid } from '../core/DateUtils';

// 新建 / 编辑日程
@Component
export struct EventEditPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop eventId: string = '';
  @Prop defaultDate: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  @State title: string = '';
  @State date: string = todayStr();
  @State start: string = '09:00';
  @State end: string = '10:00';
  @State allDay: boolean = false;
  @State reminder: number | null = null;
  @State projectId: string | null = null;
  @State note: string = '';
  @State done: boolean = false;

  private editing: boolean = false;
  private createdAt: number = 0;
  private completedAt: number | null = null;

  aboutToAppear(): void {
    const existing: EventItem | null = this.findEvent();
    if (existing !== null) {
      this.editing = true;
      this.createdAt = existing.createdAt;
      this.completedAt = existing.completedAt;
      this.title = existing.title;
      this.date = existing.date;
      this.start = existing.start;
      this.end = existing.end;
      this.allDay = existing.allDay;
      this.reminder = existing.reminder;
      this.projectId = existing.projectId;
      this.note = existing.note;
      this.done = existing.done;
      return;
    }
    this.date = isValidDate(this.defaultDate) ? this.defaultDate : todayStr();
    this.reminder = Store.state.settings.defaultReminder;
  }

  private findEvent(): EventItem | null {
    if (this.eventId === '') {
      return null;
    }
    const list: EventItem[] = Store.state.events;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.eventId) {
        return list[i];
      }
    }
    return null;
  }

  private projects(): Project[] {
    if (this.storeVersion < 0) {
      return [];
    }
    return Store.state.projects;
  }

  private reminderIndex(value: number | null): number {
    for (let i = 0; i < REMINDER_OPTIONS.length; i++) {
      if (REMINDER_OPTIONS[i].value === value) {
        return i;
      }
    }
    return 0;
  }

  private datePreview(): string {
    const d: string = this.date.trim();
    if (!isValidDate(d)) {
      return '日期格式：YYYY-MM-DD，例如 2026-03-08';
    }
    return `${dayLabel(d)} · ${d < todayStr() ? '过去日期' : d === todayStr() ? '今天' : '未来日期'}`;
  }

  private datePreviewColor(): string {
    const d: string = this.date.trim();
    if (!isValidDate(d)) {
      return colors(this.theme).accent;
    }
    return colors(this.theme).muted2;
  }

  private pickDate(offset: number): void {
    this.date = addDays(todayStr(), offset);
  }

  private save(): void {
    const title: string = this.title.trim();
    if (title.length === 0) {
      Nav.toast('请填写日程标题');
      return;
    }
    const date: string = this.date.trim();
    if (!isValidDate(date)) {
      Nav.toast('日期格式应为 YYYY-MM-DD');
      return;
    }
    let start: string = '00:00';
    let end: string = '23:59';
    if (!this.allDay) {
      start = this.start.trim();
      end = this.end.trim();
      if (!isValidTime(start) || !isValidTime(end)) {
        Nav.toast('时间格式应为 HH:MM');
        return;
      }
      const endMinutes: number | null = timeToMinutes(end);
      const startMinutes: number | null = timeToMinutes(start);
      if (endMinutes !== null && startMinutes !== null && endMinutes <= startMinutes) {
        Nav.toast('结束时间需要晚于开始时间');
        return;
      }
    }
    const existing: EventItem | null = this.findEvent();
    const now: number = Date.now();
    const existingId: string = existing !== null ? existing.id : '';
    const existingCreatedAt: number = existing !== null ? existing.createdAt : 0;
    const item: EventItem = {
      id: existingId !== '' ? existingId : uid('e'),
      title: title,
      date: date,
      start: start,
      end: end,
      allDay: this.allDay,
      reminder: this.reminder,
      projectId: this.projectId,
      note: this.note.trim(),
      done: this.done,
      completedAt: this.done ? (this.completedAt !== null ? this.completedAt : now) : null,
      createdAt: existingId !== '' ? existingCreatedAt : now,
    };
    Store.upsertEvent(item);
    Nav.toast(this.editing ? '日程已保存' : '日程已创建');
    Nav.back();
  }

  private remove(): void {
    if (!this.editing) {
      return;
    }
    confirmAction('删除日程', '删除后无法恢复，确定删除这条日程吗？', '删除')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        Store.deleteEvent(this.eventId);
        Nav.toast('日程已删除');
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
        title: this.editing ? '编辑日程' : '新建日程',
        subtitle: this.editing ? '调整时间、提醒与关联项目' : '给想做的事，留一个具体的时间',
        rightText: '保存',
        onRight: () => this.save(),
      })

      Scroll() {
        Column() {
          FormField({ label: '标题', hint: '最多 80 个字，建议写成一件能立刻开始的小事' }) {
            AppTextInput({
              value: this.title,
              placeholder: '例如：整理本周项目进度',
              maxLength: 80,
              onChange: (value: string) => {
                this.title = value;
              },
            })
          }

          FormField({ label: '日期', hint: this.datePreview() }) {
            Column() {
              AppTextInput({
                value: this.date,
                placeholder: 'YYYY-MM-DD',
                maxLength: 10,
                onChange: (value: string) => {
                  this.date = value;
                },
              })

              Row() {
                ChoiceChip({
                  text: '今天',
                  active: this.date === todayStr(),
                  activeColor: colors(this.theme).primary,
                  onTap: () => this.pickDate(0),
                })
                ChoiceChip({
                  text: '明天',
                  active: this.date === addDays(todayStr(), 1),
                  activeColor: colors(this.theme).primary,
                  onTap: () => this.pickDate(1),
                })
                ChoiceChip({
                  text: '后天',
                  active: this.date === addDays(todayStr(), 2),
                  activeColor: colors(this.theme).primary,
                  onTap: () => this.pickDate(2),
                })
              }
              .width('100%')
              .margin({ top: SPACE_SM })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          if (!this.allDay) {
            Row() {
              Column() {
                FormField({ label: '开始时间' }) {
                  AppTextInput({
                    value: this.start,
                    placeholder: '09:00',
                    maxLength: 5,
                    onChange: (value: string) => {
                      this.start = value;
                    },
                  })
                }
              }
              .layoutWeight(1)
              .margin({ right: SPACE_SM })

              Column() {
                FormField({ label: '结束时间' }) {
                  AppTextInput({
                    value: this.end,
                    placeholder: '10:00',
                    maxLength: 5,
                    onChange: (value: string) => {
                      this.end = value;
                    },
                  })
                }
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }

          this.switchRow('全天事件', '全天日程按 00:00 – 23:59 记录，提醒默认在当天上午发出。', this.allDay, (on: boolean) => {
            this.allDay = on;
            if (on) {
              this.start = '00:00';
              this.end = '23:59';
            } else if (this.start === '00:00' && this.end === '23:59') {
              this.start = '09:00';
              this.end = '10:00';
            }
          })

          FormField({ label: '提醒', hint: this.reminder === null ? '不提醒，到点也不会打扰你。' : '到点会通过系统提醒通知你。' }) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(
                REMINDER_OPTIONS,
                (opt: ReminderOption, index: number) => {
                  ChoiceChip({
                    text: opt.label,
                    active: this.reminderIndex(this.reminder) === index,
                    activeColor: colors(this.theme).primary,
                    onTap: () => {
                      this.reminder = opt.value;
                    },
                  })
                },
                (opt: ReminderOption, index: number) => `rm-${index}-${opt.label}-${this.reminderIndex(this.reminder)}`,
              )
            }
            .width('100%')
          }

          FormField({
            label: '关联项目',
            hint: this.projects().length === 0 ? '还没有项目，可以先去「项目」页创建一个。' : '关联后，这条日程会出现在项目详情里。',
          }) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ChoiceChip({
                text: '不关联',
                active: this.projectId === null,
                activeColor: colors(this.theme).primary,
                onTap: () => {
                  this.projectId = null;
                },
              })
              ForEach(
                this.projects(),
                (project: Project, index: number) => {
                  ChoiceChip({
                    text: project.name,
                    active: this.projectId === project.id,
                    activeColor: project.color,
                    onTap: () => {
                      this.projectId = project.id;
                    },
                  })
                },
                (project: Project, index: number) =>
                  `pj-${project.id}-${index}-${project.name}-${this.projectId === project.id ? 'on' : 'off'}`,
              )
            }
            .width('100%')
          }

          FormField({ label: '备注', hint: '补充地点、参与人、需要准备的材料等' }) {
            AppTextArea({
              value: this.note,
              placeholder: '写点补充说明，留给自己或之后的自己看…',
              minHeight: 110,
              maxLength: 1000,
              onChange: (value: string) => {
                this.note = value;
              },
            })
          }

          this.switchRow('已完成', '标记为完成后，日程会显示为划掉的状态。', this.done, (on: boolean) => {
            this.done = on;
          })

          PrimaryButton({
            text: this.editing ? '保存修改' : '创建日程',
            onTap: () => this.save(),
          })

          if (this.editing) {
            Column() {
              GhostButton({
                text: '删除日程',
                danger: true,
                onTap: () => this.remove(),
              })
            }
            .width('100%')
            .margin({ top: SPACE_SM })
          }

          Text(this.editing ? '修改会立即同步到日历与首页。' : '保存后会立刻出现在日历里。')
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
