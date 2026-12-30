import { window } from '@kit.ArkUI';
import { Nav, Route, Routes } from '../common/Nav';
import { colors, Palette, FONT_XS, FONT_SM, FONT_MD, FONT_LG, FONT_XL, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, RADIUS_XL, RADIUS_PILL } from '../common/Theme';
import { BrandMark, Icon, IconButton } from '../common/Components';
import { applySystemBarProperties } from '../common/SystemBars';
import { Shortcuts } from '../common/Shortcuts';
import { todayStr, fullDateLabel, weekdayLong } from '../core/DateUtils';
import { OverviewPage } from '../views/OverviewPage';
import { CalendarPage } from '../views/CalendarPage';
import { ProjectsPage } from '../views/ProjectsPage';
import { LedgerPage } from '../views/LedgerPage';
import { KnowledgePage } from '../views/KnowledgePage';
import { AssistantPage } from '../views/AssistantPage';
import { SettingsPage } from '../views/SettingsPage';
import { ProjectDetailPage } from '../views/ProjectDetailPage';
import { ProjectEditPage } from '../views/ProjectEditPage';
import { TaskEditPage } from '../views/TaskEditPage';
import { ProjectLocationPage } from '../views/ProjectLocationPage';
import { EventEditPage } from '../views/EventEditPage';
import { TransactionEditPage } from '../views/TransactionEditPage';
import { NoteDetailPage } from '../views/NoteDetailPage';
import { NoteEditPage } from '../views/NoteEditPage';
import { ReimbursementPage } from '../views/ReimbursementPage';

@Entry
@Component
struct Index {
  @State routes: Route[] = [new Route(Routes.overview)];
  @State showQuickAdd: boolean = false;
  @StorageLink('storeVersion') storeVersion: number = 0;
  @StorageLink('theme') @Watch('onThemeChanged') theme: string = 'light';
  @StorageLink('shijiShortcut') @Watch('onShortcutChanged') shortcut: string = '';

  aboutToAppear(): void {
    Nav.bind(() => {
      this.routes = Nav.snapshot();
    });
    this.routes = Nav.snapshot();
    this.consumeShortcut();
  }

  onShortcutChanged(): void {
    this.consumeShortcut();
  }

  // 主题切换：状态栏 / 导航栏随当前主题刷新（启动时由 EntryAbility 先设置一次）
  onThemeChanged(): void {
    window.getLastWindow(getContext(this)).then((win: window.Window) => {
      applySystemBarProperties(win);
    }).catch((e: Error) => {
      console.warn(`[Index] getLastWindow failed: ${e.message}`);
    });
  }

  // 桌面长按快捷方式：先回到总览，再推入对应新建页（返回键回总览）
  private consumeShortcut(): void {
    const kind: string = this.shortcut;
    if (kind === '') {
      return;
    }
    this.shortcut = '';
    let route: Route | null = null;
    if (kind === Shortcuts.EVENT) {
      route = new Route(Routes.eventEdit, '', todayStr());
    } else if (kind === Shortcuts.TX) {
      route = new Route(Routes.transactionEdit);
    } else if (kind === Shortcuts.PROJECT) {
      route = new Route(Routes.projectEdit);
    } else if (kind === Shortcuts.NOTE) {
      route = new Route(Routes.noteEdit);
    }
    if (route === null) {
      return;
    }
    this.showQuickAdd = false;
    Nav.reset(new Route(Routes.overview));
    Nav.push(route);
  }

  private currentName(): string {
    return this.routes[this.routes.length - 1].name;
  }

  private currentId(): string {
    return this.routes[this.routes.length - 1].id;
  }

  private currentExtra(): string {
    return this.routes[this.routes.length - 1].extra;
  }

  private isTabRoot(): boolean {
    const name: string = this.currentName();
    return name === Routes.overview || name === Routes.calendar || name === Routes.projects ||
      name === Routes.ledger || name === Routes.knowledge;
  }

  // 概览 / 日历 / 项目 / 账本 / 知识 五个 tab 的顶栏：品牌 + 今日日期 + 助手 / 设置入口
  @Builder
  topBar() {
    Row() {
      BrandMark({ markSize: 38 })
      Column() {
        Text('时迹')
          .fontSize(FONT_XL)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
        Text(`${fullDateLabel(todayStr(), true)} · ${weekdayLong(todayStr())}`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: SPACE_MD })

      IconButton({ name: 'bot', iconSize: 22, onTap: () => Nav.push(new Route(Routes.assistant)) })
      IconButton({ name: 'sliders', iconSize: 22, onTap: () => Nav.push(new Route(Routes.settings)) })
    }
    .width('100%')
    .padding({ left: SPACE_XL, right: SPACE_SM, top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  // 助手 / 设置是推入的全屏页，但没有 PageHeader，这里补一个返回栏
  @Builder
  pushHeader(title: string) {
    Row() {
      IconButton({ name: 'chevron-left', iconSize: 24, onTap: () => Nav.back() })
      Text(title)
        .fontSize(FONT_XL)
        .fontWeight(FontWeight.Bold)
        .fontColor(colors(this.theme).ink)
        .margin({ left: SPACE_SM })
      Blank()
    }
    .width('100%')
    .height(56)
    .padding({ left: SPACE_SM, right: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  bottomBar() {
    Row() {
      this.tabItem(Routes.overview, '总览', 'dashboard')
      this.tabItem(Routes.calendar, '日历', 'calendar')
      this.tabItem(Routes.projects, '项目', 'folder')
      this.tabItem(Routes.ledger, '账本', 'wallet')
      this.tabItem(Routes.knowledge, '知识', 'book-open')
    }
    .width('100%')
    .height(60)
    .backgroundColor(colors(this.theme).surface)
    .border({ width: { top: 1 }, color: colors(this.theme).line })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  tabItem(name: string, label: string, icon: string) {
    Column() {
      Icon({
        name: icon,
        iconSize: 22,
        tint: this.currentName() === name ? colors(this.theme).primary : colors(this.theme).muted2
      })
      Text(label)
        .fontSize(FONT_XS)
        .fontWeight(this.currentName() === name ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.currentName() === name ? colors(this.theme).primary : colors(this.theme).muted2)
        .margin({ top: 3 })
    }
    .layoutWeight(1)
    .height(60)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      if (this.currentName() !== name) {
        Nav.reset(new Route(name));
      }
    })
  }

  // 底部快捷新建 FAB
  @Builder
  fab() {
    Stack() {
      Icon({ name: 'plus', iconSize: 26, tint: colors(this.theme).primaryInk, weight: 2 })
    }
    .width(54)
    .height(54)
    .borderRadius(27)
    .backgroundColor(colors(this.theme).primary)
    .shadow({ radius: 18, color: colors(this.theme).shadow, offsetX: 0, offsetY: 6 })
    .position({ right: SPACE_XL, bottom: 76 })
    .onClick(() => {
      this.showQuickAdd = true;
    })
  }

  @Builder
  quickOption(icon: string, label: string, route: Route) {
    Column() {
      Stack() {
        Icon({ name: icon, iconSize: 22, tint: colors(this.theme).primary })
      }
      .width(48)
      .height(48)
      .borderRadius(16)
      .backgroundColor(colors(this.theme).primarySoft)

      Text(label)
        .fontSize(FONT_MD)
        .fontColor(colors(this.theme).ink)
        .margin({ top: SPACE_SM })
    }
    .layoutWeight(1)
    .padding({ top: SPACE_LG, bottom: SPACE_LG })
    .onClick(() => {
      this.showQuickAdd = false;
      Nav.push(route);
    })
  }

  @Builder
  quickAddSheet() {
    Column() {
      // 遮罩：点击关闭
      Column()
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(colors(this.theme).scrim)
        .onClick(() => {
          this.showQuickAdd = false;
        })

      Column() {
        Text('快速新建')
          .fontSize(FONT_LG)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
          .margin({ bottom: SPACE_MD })

        Row() {
          this.quickOption('calendar-plus', '新建事件', new Route(Routes.eventEdit, '', todayStr()))
          this.quickOption('folder', '新建项目', new Route(Routes.projectEdit))
        }
        .width('100%')

        Row() {
          this.quickOption('wallet', '记一笔', new Route(Routes.transactionEdit))
          this.quickOption('file-text', '写笔记', new Route(Routes.noteEdit))
        }
        .width('100%')

        Text('取消')
          .fontSize(FONT_MD)
          .fontColor(colors(this.theme).muted)
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(48)
          .margin({ top: SPACE_SM })
          .onClick(() => {
            this.showQuickAdd = false;
          })
      }
      .width('100%')
      .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_XL, bottom: SPACE_XL })
      .backgroundColor(colors(this.theme).surface)
      .borderRadius({ topLeft: RADIUS_XL, topRight: RADIUS_XL })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  pageFor(name: string, id: string, extra: string) {
    if (name === Routes.overview) {
      OverviewPage()
    } else if (name === Routes.calendar) {
      CalendarPage()
    } else if (name === Routes.projects) {
      ProjectsPage()
    } else if (name === Routes.ledger) {
      LedgerPage()
    } else if (name === Routes.knowledge) {
      KnowledgePage()
    } else if (name === Routes.assistant) {
      AssistantPage()
    } else if (name === Routes.settings) {
      SettingsPage()
    } else if (name === Routes.projectDetail) {
      ProjectDetailPage({ projectId: id })
    } else if (name === Routes.projectEdit) {
      ProjectEditPage({ projectId: id })
    } else if (name === Routes.taskEdit) {
      TaskEditPage({ projectId: id, taskId: extra })
    } else if (name === Routes.projectLocation) {
      ProjectLocationPage({ projectId: id })
    } else if (name === Routes.eventEdit) {
      EventEditPage({ eventId: id, defaultDate: extra })
    } else if (name === Routes.transactionEdit) {
      TransactionEditPage({ transactionId: id, projectId: extra })
    } else if (name === Routes.noteDetail) {
      NoteDetailPage({ noteId: id })
    } else if (name === Routes.noteEdit) {
      NoteEditPage({ noteId: id })
    } else if (name === Routes.reimbursement) {
      ReimbursementPage({ projectId: id })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        if (this.isTabRoot()) {
          this.topBar()
        } else if (this.currentName() === Routes.assistant) {
          this.pushHeader('AI 助手')
        } else if (this.currentName() === Routes.settings) {
          this.pushHeader('设置')
        }

        Column() {
          this.pageFor(this.currentName(), this.currentId(), this.currentExtra())
        }
        .width('100%')
        .layoutWeight(1)

        if (this.isTabRoot()) {
          this.bottomBar()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(colors(this.theme).bg)

      if (this.isTabRoot()) {
        this.fab()
      }

      if (this.showQuickAdd) {
        this.quickAddSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
