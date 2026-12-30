import SwiftUI
import Combine

// MARK: - 导航路由

enum MainTab: String, CaseIterable, Identifiable {
    case overview
    case calendar
    case projects
    case ledger
    case knowledge

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "总览"
        case .calendar: return "日历"
        case .projects: return "项目"
        case .ledger: return "账本"
        case .knowledge: return "知识"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .calendar: return "calendar"
        case .projects: return "folder"
        case .ledger: return "yensign.circle"
        case .knowledge: return "books.vertical"
        }
    }

    var activeSymbol: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .calendar: return "calendar"
        case .projects: return "folder.fill"
        case .ledger: return "yensign.circle.fill"
        case .knowledge: return "books.vertical.fill"
        }
    }
}

enum ShijiSheet: Identifiable {
    case assistant
    case settings
    case eventEditor(String?)
    case transactionEditor(String?)
    case projectEditor(String?)
    case noteEditor(String?)
    case taskEditor(projectId: String, taskId: String)

    var id: String {
        switch self {
        case .assistant: return "assistant"
        case .settings: return "settings"
        case .eventEditor(let id): return "event-\(id ?? "new")"
        case .transactionEditor(let id): return "transaction-\(id ?? "new")"
        case .projectEditor(let id): return "project-\(id ?? "new")"
        case .noteEditor(let id): return "note-\(id ?? "new")"
        case .taskEditor(let projectId, let taskId): return "task-\(projectId)-\(taskId)"
        }
    }
}

/// 页面内共享的路由状态。
@MainActor
final class Router: ObservableObject {
    @Published var tab: MainTab = .overview
    @Published var projectPath: [String] = []
    @Published var sheet: ShijiSheet? = nil
    /// 新建日程时预填的日期（nil 表示默认今天）。
    @Published var draftEventDate: String? = nil
    /// 新建账目时预填的项目（nil 表示不预填）。
    @Published var draftTransactionProjectId: String? = nil
    /// 新建账目时预填的日期（nil 表示默认今天）。
    @Published var draftTransactionDate: String? = nil
    /// 新建笔记时预填的项目（nil 表示不预填）。
    @Published var draftNoteProjectId: String? = nil

    func newEvent(on date: String? = nil) {
        draftEventDate = date
        sheet = .eventEditor(nil)
    }

    func newTransaction(projectId: String? = nil, on date: String? = nil) {
        draftTransactionProjectId = projectId
        draftTransactionDate = date
        sheet = .transactionEditor(nil)
    }

    func newNote(projectId: String? = nil) {
        draftNoteProjectId = projectId
        sheet = .noteEditor(nil)
    }

    func openProject(_ id: String) {
        tab = .projects
        projectPath = [id]
    }

    /// 打开任务编辑：从总览/日历点待办时直接进入任务编辑页。
    func openTask(projectId: String, taskId: String) {
        sheet = .taskEditor(projectId: projectId, taskId: taskId)
    }

    /// 打开一条安排：待办进入任务编辑，事件进入日程详情。
    func openScheduleItem(_ item: ScheduleItem) {
        switch item.kind {
        case .task:
            if let projectId = item.projectId, let taskId = item.taskId {
                openTask(projectId: projectId, taskId: taskId)
            }
        case .event:
            if let eventId = item.eventId {
                sheet = .eventEditor(eventId)
            }
        }
    }

    func resetForDataChange() {
        projectPath = []
        sheet = nil
    }

    /// 关闭当前 sheet 后再打开下一个（用于「清空数据后去设置」之类的跨页跳转）。
    func dismissThenPresent(_ next: ShijiSheet) {
        sheet = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 380_000_000)
            self.sheet = next
        }
    }
}

// MARK: - 主题应用

extension View {
    /// 把 settings.theme 落实为界面外观，并统一 tint。
    /// 外观完全由设置决定（不跟随系统）；`.preferredColorScheme` 会同时驱动
    /// Theme 的动态色、状态栏样式与系统导航栏/弹层的明暗。
    func shijiTheme(_ store: Store) -> some View {
        self
            .preferredColorScheme(Theme.scheme(for: store.state.settings.theme))
            .tint(Theme.primary)
    }
}

// MARK: - 底部导航栏

struct ShijiTabBar: View {
    @EnvironmentObject var router: Router

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { tab in
                let selected = router.tab == tab
                Button {
                    if router.tab != tab {
                        router.tab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: selected ? tab.activeSymbol : tab.symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .frame(height: 22)
                        Text(tab.title)
                            .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                    }
                    .foregroundColor(selected ? Theme.primary : Theme.muted2)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .padding(.bottom, 7)
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(Theme.primary)
                            .frame(width: 18, height: 3)
                            .opacity(selected ? 1 : 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .background(Theme.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Theme.line.frame(height: 0.5)
        }
    }
}

// MARK: - 快捷新建 FAB

struct QuickAddFAB: View {
    @EnvironmentObject var router: Router

    var body: some View {
        Menu {
            Button {
                router.newEvent()
            } label: {
                Label("新建日程", systemImage: "calendar.badge.plus")
            }
            Button {
                router.newTransaction()
            } label: {
                Label("记一笔", systemImage: "yensign.circle")
            }
            Button {
                router.sheet = .projectEditor(nil)
            } label: {
                Label("新建项目", systemImage: "folder.badge.plus")
            }
            Button {
                router.newNote()
            } label: {
                Label("新建笔记", systemImage: "square.and.pencil")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 23, weight: .semibold))
                .foregroundColor(Theme.primaryInk)
                .frame(width: 54, height: 54)
                .background(
                    Circle()
                        .fill(Theme.accent)
                )
                .overlay(
                    Circle()
                        .strokeBorder(Theme.primaryInk.opacity(0.22), lineWidth: 1)
                )
                .shadow(color: Theme.accent.opacity(0.34), radius: 12, x: 0, y: 6)
        }
        .accessibilityLabel("快捷新建")
        .accessibilityHint("新建日程、记一笔、新建项目或笔记")
    }
}

// MARK: - 根视图

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                Group {
                    switch router.tab {
                    case .overview:
                        OverviewView()
                    case .calendar:
                        CalendarView()
                    case .projects:
                        ProjectsView()
                    case .ledger:
                        LedgerView()
                    case .knowledge:
                        KnowledgeView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                ShijiTabBar()
            }
            .overlay(alignment: .bottomTrailing) {
                QuickAddFAB()
                    .padding(.trailing, 18)
                    .padding(.bottom, 64)
            }

            if let toast = store.toast {
                ToastView(message: toast)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 72)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .zIndex(2)
            }
        }
        .animation(.easeOut(duration: 0.22), value: store.toast?.id)
        .shijiTheme(store)
        .onAppear {
            openPendingReminderEvent()
            openPendingShortcut()
        }
        .onReceive(NotificationCenter.default.publisher(for: .shijiShortcut)) { _ in
            openPendingShortcut()
        }
        .onReceive(NotificationCenter.default.publisher(for: .shijiOpenEvent)) { note in
            if let id = note.object as? String {
                ReminderScheduler.pendingOpenEventId = nil
                router.sheet = .eventEditor(id)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .shijiRemindersRead)) { _ in
            store.markRemindersRead()
        }
        .sheet(item: $router.sheet) { sheet in
            sheetContent(sheet)
                .environmentObject(store)
                .environmentObject(router)
                .shijiTheme(store)
        }
    }

    /// 冷启动点通知时，等 RootView 出现后再打开对应日程。
    private func openPendingReminderEvent() {
        guard let id = ReminderScheduler.pendingOpenEventId else { return }
        ReminderScheduler.pendingOpenEventId = nil
        router.sheet = .eventEditor(id)
    }

    /// 长按桌面图标的快捷方式：冷启动记在 ShijiShortcuts.pending，等 RootView 出现后打开对应新建页。
    private func openPendingShortcut() {
        guard let shortcut = ShijiShortcuts.consume() else { return }
        switch shortcut {
        case .newEvent:
            router.newEvent()
        case .newTransaction:
            router.newTransaction()
        case .newProject:
            router.sheet = .projectEditor(nil)
        case .newNote:
            router.newNote()
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: ShijiSheet) -> some View {
        switch sheet {
        case .assistant:
            AssistantView()
        case .settings:
            SettingsView()
        case .eventEditor(let id):
            EventEditorView(eventId: id)
        case .transactionEditor(let id):
            TransactionEditorView(transactionId: id)
        case .projectEditor(let id):
            ProjectEditorView(projectId: id)
        case .noteEditor(let id):
            NoteEditorView(noteId: id)
        case .taskEditor(let projectId, let taskId):
            TaskEditorView(projectId: projectId, taskId: taskId)
        }
    }
}
