import SwiftUI

// MARK: - 总览

struct OverviewView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var upcomingDate: String = DateUtils.todayStr()

    private var today: String { DateUtils.todayStr() }
    private var todayItems: [ScheduleItem] { Metrics.scheduleOn(store.state, on: today) }
    private var todayDoneCount: Int { todayItems.filter { $0.done }.count }
    private var todayCaption: String {
        if todayItems.isEmpty { return "尚未开始" }
        let pending = todayItems.count - todayDoneCount
        if pending == 0 { return "已完成 \(todayDoneCount) 项" }
        if todayDoneCount > 0 { return "已完成 \(todayDoneCount) 项 · 待完成 \(pending) 项" }
        return "待完成 \(pending) 项"
    }
    private var upcomingDays: [String] { (0..<7).map { DateUtils.addDays(today, $0) } }
    private var activeProjects: [Project] {
        Metrics.sortedProjects(store.state.projects).filter { $0.status == "active" }
    }
    private var recentTransactions: [TransactionItem] {
        Array(
            store.state.transactions.sorted { a, b in
                if a.date != b.date { return a.date > b.date }
                return a.createdAt > b.createdAt
            }.prefix(3)
        )
    }
    private var budgetSummary: (expense: Double, income: Double, remaining: Double, ratio: Double) {
        Metrics.budgetSummary(
            month: DateUtils.monthKey(today),
            transactions: store.state.transactions,
            budget: store.state.settings.monthlyBudget
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTopBar(
                title: "总览",
                subtitle: DateUtils.fullDateLabel(today),
                showsAdd: true,
                addAccessibilityLabel: "新建日程"
            ) {
                router.newEvent()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    WeatherHeroCard()
                    statsGrid
                    quickActions
                    todaySection
                    upcomingSection
                    activeProjectsSection
                    recentTransactionsSection
                }
                .pageContentPadding()
            }
            .refreshable {
                await store.refreshWeatherIfNeeded(force: true)
            }
        }
        .background(Theme.bg)
        .task {
            await store.autoLocateWeatherIfNeeded()
            await store.refreshWeatherIfNeeded()
        }
    }

    // MARK: 统计卡

    private var statsGrid: some View {
        let activeCount = store.state.projects.filter { $0.status == "active" }.count
        let b = budgetSummary
        let overBudget = b.remaining < 0
        return LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            OverviewStatCard(
                eyebrow: "今日安排",
                value: "\(todayItems.count)",
                unit: "项",
                caption: todayCaption,
                symbol: "calendar",
                tint: Theme.primary
            ) {
                router.tab = .calendar
            }
            OverviewStatCard(
                eyebrow: "进行中项目",
                value: "\(activeCount)",
                unit: "个",
                caption: "共 \(store.state.projects.count) 个项目",
                symbol: "folder.fill",
                tint: Theme.blue
            ) {
                router.tab = .projects
            }
            OverviewStatCard(
                eyebrow: "本月支出",
                value: DateUtils.money(b.expense),
                unit: "元",
                caption: "收入 \(DateUtils.yuan(b.income))",
                symbol: "arrow.up.right.circle.fill",
                tint: Theme.accent
            ) {
                router.tab = .ledger
            }
            OverviewStatCard(
                eyebrow: overBudget ? "本月超支" : "预算剩余",
                value: DateUtils.money(abs(b.remaining)),
                unit: "元",
                caption: "月预算 \(DateUtils.yuan(store.state.settings.monthlyBudget))",
                symbol: "chart.pie.fill",
                tint: overBudget ? Theme.red : Theme.green
            ) {
                router.tab = .ledger
            }
        }
    }

    // MARK: 快捷操作

    private var quickActions: some View {
        HStack(spacing: 8) {
            OverviewQuickAction(symbol: "calendar.badge.plus", title: "新建日程", tint: Theme.primary) {
                router.newEvent()
            }
            OverviewQuickAction(symbol: "yensign.circle.fill", title: "记一笔", tint: Theme.accent) {
                router.sheet = .transactionEditor(nil)
            }
            OverviewQuickAction(symbol: "folder.badge.plus", title: "新建项目", tint: Theme.blue) {
                router.sheet = .projectEditor(nil)
            }
            OverviewQuickAction(symbol: "square.and.pencil", title: "写笔记", tint: Theme.violet) {
                router.sheet = .noteEditor(nil)
            }
        }
    }

    // MARK: 今日安排

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "今日安排", trailing: "打开日历") {
                router.tab = .calendar
            }
            VStack(spacing: 0) {
                if todayItems.isEmpty {
                    EmptyHint(
                        symbol: "calendar.badge.plus",
                        title: "今天还没有安排",
                        message: "留白也是一种安排，或者现在记下一件事。",
                        actionTitle: "新建日程"
                    ) {
                        router.newEvent()
                    }
                } else {
                    ForEach(todayItems.indices, id: \.self) { index in
                        let item = todayItems[index]
                        ScheduleRow(
                            item: item,
                            projectName: store.projectName(item.projectId),
                            projectColor: store.project(item.projectId).map { Theme.projectColor($0.color) },
                            onToggle: { store.toggleScheduleItem(item) },
                            onTap: { router.openScheduleItem(item) }
                        )
                        if index < todayItems.count - 1 {
                            RowDivider(leading: 38)
                        }
                    }
                }
            }
            .cardStyle(padding: 12)
        }
    }

    // MARK: 近 7 天

    private var upcomingSection: some View {
        let items = Metrics.scheduleOn(store.state, on: upcomingDate)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "近 7 天", trailing: "打开日历") {
                router.tab = .calendar
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(upcomingDays, id: \.self) { date in
                        OverviewDayChip(
                            date: date,
                            isSelected: upcomingDate == date,
                            count: Metrics.scheduleOn(store.state, on: date).count
                        ) {
                            upcomingDate = date
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            VStack(spacing: 0) {
                if items.isEmpty {
                    EmptyHint(
                        symbol: "calendar",
                        title: "\(dayTitle(upcomingDate))没有安排",
                        actionTitle: "新建日程"
                    ) {
                        router.newEvent(on: upcomingDate)
                    }
                } else {
                    ForEach(items.indices, id: \.self) { index in
                        let item = items[index]
                        ScheduleRow(
                            item: item,
                            projectName: store.projectName(item.projectId),
                            projectColor: store.project(item.projectId).map { Theme.projectColor($0.color) },
                            onToggle: { store.toggleScheduleItem(item) },
                            onTap: { router.openScheduleItem(item) }
                        )
                        if index < items.count - 1 {
                            RowDivider(leading: 38)
                        }
                    }
                }
            }
            .cardStyle(padding: 12)
        }
    }

    private func dayTitle(_ date: String) -> String {
        let rel = DateUtils.relativeDayLabel(date)
        if !rel.isEmpty { return rel }
        return "\(DateUtils.shortDayLabel(date)) \(DateUtils.weekdayShort(date)) "
    }

    // MARK: 进行中项目

    private var activeProjectsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "进行中项目", trailing: "全部项目") {
                router.tab = .projects
            }
            if activeProjects.isEmpty {
                EmptyHint(
                    symbol: "folder",
                    title: "暂无进行中的项目",
                    message: "把想推进的事立成项目，拆成任务，进度一目了然。",
                    actionTitle: "新建项目"
                ) {
                    router.sheet = .projectEditor(nil)
                }
                .cardStyle(padding: 14)
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(activeProjects.prefix(2)), id: \.id) { project in
                        ProjectCard(project: project, transactions: store.state.transactions) {
                            router.openProject(project.id)
                        }
                    }
                }
            }
        }
    }

    // MARK: 最近账目

    private var recentTransactionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "最近账目", trailing: "查看账本") {
                router.tab = .ledger
            }
            VStack(spacing: 0) {
                if recentTransactions.isEmpty {
                    EmptyHint(
                        symbol: "yensign.circle",
                        title: "还没有账目",
                        message: "记下第一笔，月底才知道钱都去了哪里。",
                        actionTitle: "记一笔"
                    ) {
                        router.sheet = .transactionEditor(nil)
                    }
                } else {
                    ForEach(recentTransactions.indices, id: \.self) { index in
                        let transaction = recentTransactions[index]
                        TransactionRow(
                            transaction: transaction,
                            projectName: store.projectName(transaction.projectId),
                            showsDate: true
                        ) {
                            router.sheet = .transactionEditor(transaction.id)
                        }
                        if index < recentTransactions.count - 1 {
                            RowDivider(leading: 46)
                        }
                    }
                }
            }
            .cardStyle(padding: 12)
        }
    }
}

// MARK: - 总览卡片：统计

struct OverviewStatCard: View {
    let eyebrow: String
    let value: String
    let unit: String
    let caption: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(eyebrow)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    ZStack {
                        Circle()
                            .fill(tint.opacity(0.13))
                            .frame(width: 26, height: 26)
                        Image(systemName: symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(tint)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    NumericText(text: value, size: 22, weight: .bold, color: Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    Text(unit)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Theme.muted)
                }
                Text(caption)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(padding: 12)
            .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(eyebrow) \(value) \(unit)，\(caption)")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - 总览卡片：快捷操作

struct OverviewQuickAction: View {
    let symbol: String
    let title: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(tint.opacity(0.13))
                        .frame(width: 38, height: 38)
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(tint)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

// MARK: - 总览卡片：日期胶囊

struct OverviewDayChip: View {
    let date: String
    let isSelected: Bool
    let count: Int
    let action: () -> Void

    private var topText: String {
        let rel = DateUtils.relativeDayLabel(date)
        if !rel.isEmpty { return rel }
        return DateUtils.weekdayShort(date)
    }

    private var dayNumber: String {
        if let p = DateUtils.parseDate(date) { return String(p.d) }
        return "—"
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(topText)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(isSelected ? Theme.primaryInk.opacity(0.82) : Theme.muted)
                Text(dayNumber)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(isSelected ? Theme.primaryInk : Theme.ink)
                Circle()
                    .fill(isSelected ? Theme.primaryInk : Theme.accent)
                    .frame(width: 4, height: 4)
                    .opacity(count > 0 ? 1 : 0.001)
            }
            .frame(width: 46)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Theme.primary : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? Color.clear : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(DateUtils.dayLabel(date))，\(count) 项安排")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - 天气卡（深绿 hero）

struct WeatherHeroCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    private var place: Place { store.state.settings.weather ?? ShijiConst.defaultWeatherPlace }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.weatherHeroTop, Theme.weatherHeroBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Circle()
                .fill(Color.white.opacity(0.055))
                .frame(width: 170, height: 170)
                .offset(x: 240, y: -86)
            Circle()
                .fill(Color.white.opacity(0.04))
                .frame(width: 120, height: 120)
                .offset(x: -46, y: 140)

            VStack(alignment: .leading, spacing: 12) {
                header
                if let forecast = store.forecast {
                    loaded(forecast)
                } else if store.weatherLoading {
                    loading
                } else if let error = store.weatherError {
                    errorView(error)
                } else {
                    idle
                }
            }
            .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Theme.weatherHeroShadow, radius: 16, x: 0, y: 10)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color.white.opacity(0.8))
            Text(place.name)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundColor(Color.white)
                .lineLimit(1)
            if let forecast = store.forecast {
                Text("更新于 \(DateUtils.timeLabel(forecast.fetchedAt))")
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button {
                router.sheet = .settings
            } label: {
                Text("更换城市")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.75))
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.plain)
            Button {
                Task { await store.refreshWeatherIfNeeded(force: true) }
            } label: {
                if store.weatherLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color.white))
                        .scaleEffect(0.72)
                        .frame(width: 26, height: 26)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.88))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
            }
            .buttonStyle(.plain)
            .disabled(store.weatherLoading)
            .accessibilityLabel("刷新天气")
        }
    }

    private func loaded(_ forecast: WeatherForecast) -> some View {
        let today = DateUtils.todayStr()
        let firstDay = forecast.days.first
        let forecastDays = Array(forecast.days.prefix(5))
        return VStack(alignment: .leading, spacing: 12) {
            if let firstDay = firstDay, firstDay.date != today {
                Text("显示的是 \(DateUtils.dayLabel(firstDay.date)) 的天气")
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.55))
            }
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(forecast.current.temperature)")
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Color.white)
                        Text("°C")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.65))
                    }
                    Text("\(forecast.current.description) · 体感 \(forecast.current.feelsLike)°")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.88))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 6) {
                    Image(systemName: forecast.current.symbol)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 40))
                        .foregroundColor(Color.white)
                    if let firstDay = firstDay {
                        Text("最高 \(firstDay.max)°  最低 \(firstDay.min)°")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.75))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            HStack(spacing: 6) {
                smallMetric(symbol: "drop.fill", text: "湿度 \(forecast.current.humidity)%")
                smallMetric(symbol: "wind", text: "风速 \(String(format: "%.0f", forecast.current.windSpeed)) km/h")
                if let firstDay = firstDay {
                    smallMetric(symbol: "umbrella.fill", text: "降水 \(firstDay.precip)%")
                }
            }
            if forecast.days.count > 1 {
                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(height: 0.5)
                HStack(spacing: 0) {
                    ForEach(forecastDays.indices, id: \.self) { index in
                        let day = forecastDays[index]
                        VStack(spacing: 4) {
                            Text(index == 0 && day.date == today ? "今天" : day.weekday)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.62))
                            Image(systemName: day.symbol)
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 17))
                                .foregroundColor(Color.white.opacity(0.92))
                            Text("\(day.max)°")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundColor(Color.white)
                            Text("\(day.min)°")
                                .font(.system(size: 10.5))
                                .monospacedDigit()
                                .foregroundColor(Color.white.opacity(0.55))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            if let error = store.weatherError {
                Text("刷新失败：\(error)")
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.7))
                    .lineLimit(2)
            }
        }
    }

    private func smallMetric(symbol: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundColor(Color.white.opacity(0.84))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.10)))
    }

    private var loading: some View {
        HStack(spacing: 10) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: Color.white))
            Text("正在获取天气…")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(Color.white.opacity(0.85))
            Spacer(minLength: 0)
        }
        .frame(minHeight: 56, alignment: .leading)
    }

    private func errorView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.9))
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.85))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                Task { await store.refreshWeatherIfNeeded(force: true) }
            } label: {
                Text("重试")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.brandGreenDeep)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.92)))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var idle: some View {
        HStack(spacing: 10) {
            Image(systemName: "cloud.sun")
                .font(.system(size: 20))
                .foregroundColor(Color.white.opacity(0.8))
            Text("还没有天气数据，点右上角刷新试试。")
                .font(.system(size: 12.5))
                .foregroundColor(Color.white.opacity(0.78))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44, alignment: .leading)
    }
}
