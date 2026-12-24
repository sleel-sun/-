import WidgetKit

/// 本地状态变化后，把展示快照写入 App Group 并让系统刷新全部时间线。
enum WidgetBridge {
    @MainActor
    static func publish(_ state: AppState) {
        let today = DateUtils.todayStr()
        let month = DateUtils.monthKey(today)
        let summary = Metrics.budgetSummary(month: month, transactions: state.transactions, budget: state.settings.monthlyBudget)
        let horizon = DateUtils.addDays(today, 7)

        var events: [WidgetSnapshot.Event] = []
        let upcoming = state.events
            .filter { $0.date >= today && $0.date <= horizon }
            .sorted { a, b in
                if a.date != b.date { return a.date < b.date }
                if a.allDay != b.allDay { return a.allDay }
                if a.start != b.start { return a.start < b.start }
                return a.title < b.title
            }
        for e in upcoming.prefix(40) {
            events.append(
                WidgetSnapshot.Event(
                    id: e.id,
                    title: e.title,
                    date: e.date,
                    start: e.start,
                    end: e.end,
                    allDay: e.allDay,
                    done: e.done
                )
            )
        }

        let activeProjects = state.projects.filter { $0.status == "active" }.count
        let openTasks = state.projects.reduce(0) { $0 + $1.tasks.filter { !$0.done }.count }

        let snapshot = WidgetSnapshot(
            updatedAt: DateUtils.nowMs(),
            today: today,
            monthKey: month,
            monthBudget: state.settings.monthlyBudget,
            monthSpent: summary.expense,
            monthIncome: summary.income,
            activeProjects: activeProjects,
            openTasks: openTasks,
            events: events
        )
        WidgetSnapshotStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
