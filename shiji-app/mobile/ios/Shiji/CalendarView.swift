import SwiftUI

// MARK: - 日历

enum CalendarMode: String, CaseIterable, Identifiable {
    case month
    case week

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: return "月"
        case .week: return "周"
        }
    }
}

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var mode: CalendarMode = .month
    @State private var anchor: String = DateUtils.todayStr()
    @State private var selectedDate: String = DateUtils.todayStr()

    private var today: String { DateUtils.todayStr() }

    private var eventsByDate: [String: [EventItem]] {
        Dictionary(grouping: store.state.events, by: { $0.date })
    }

    private var selectedEvents: [EventItem] {
        Metrics.sortedEvents(store.state.events, on: selectedDate)
    }

    private var selectedTransactions: [TransactionItem] {
        store.state.transactions
            .filter { $0.date == selectedDate }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private var monthCount: Int {
        let key = DateUtils.monthKey(anchor)
        return store.state.events.filter { DateUtils.monthKey($0.date) == key }.count
    }

    private var weekEventsCount: Int {
        let dates = Set(DateUtils.weekDates(anchor))
        return store.state.events.filter { dates.contains($0.date) }.count
    }

    private var periodTitle: String {
        switch mode {
        case .month:
            return DateUtils.monthLabel(DateUtils.monthKey(anchor))
        case .week:
            let dates = DateUtils.weekDates(anchor)
            guard let first = dates.first, let last = dates.last else { return "" }
            let a = DateUtils.shortDayLabel(first)
            let b = DateUtils.shortDayLabel(last)
            return "\(a) – \(b)"
        }
    }

    private var selectedTitle: String {
        "\(DateUtils.dayLabel(selectedDate)) \(DateUtils.weekdayLong(selectedDate))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTopBar(
                    title: "日历",
                    subtitle: "\(DateUtils.monthLabel(DateUtils.monthKey(today))) · 本月 \(store.state.events.filter { DateUtils.monthKey($0.date) == DateUtils.monthKey(today) }.count) 项日程",
                    showsAdd: true,
                    addAccessibilityLabel: "新建日程"
                ) {
                    router.newEvent(on: selectedDate)
                }

                VStack(alignment: .leading, spacing: 14) {
                    controls
                    if mode == .month {
                        monthGrid
                    } else {
                        weekAgenda
                    }
                    selectedDaySection
                }
                .padding(.top, 6)
                .pageContentPadding(bottom: 112)
            }
        }
        .background(Theme.bg)
    }

    // MARK: 顶部控件

    private var controls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                navButton(symbol: "chevron.left", label: "上一页") { shift(-1) }
                Text(periodTitle)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityAddTraits(.isHeader)
                navButton(symbol: "chevron.right", label: "下一页") { shift(1) }
                Button {
                    let t = DateUtils.todayStr()
                    anchor = t
                    selectedDate = t
                } label: {
                    Text("今天")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Theme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule(style: .continuous).fill(Theme.primarySoft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("回到今天")
            }
            HStack(spacing: 10) {
                Picker("视图", selection: $mode) {
                    ForEach(CalendarMode.allCases) { m in
                        Text(m.title).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 132)
                .onChange(of: mode) { newValue in
                    anchor = selectedDate
                    if newValue == .week {
                        // 保持在所选日期所在周
                        anchor = selectedDate
                    }
                }
                Spacer(minLength: 4)
                Text(summaryText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var summaryText: String {
        mode == .month ? "本月 \(monthCount) 项日程" : "本周 \(weekEventsCount) 项日程"
    }

    private func navButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.inkSoft)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.surface))
                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func shift(_ delta: Int) {
        if mode == .month {
            let next = DateUtils.shiftMonth(anchor, delta)
            anchor = next
            selectedDate = next
        } else {
            let next = DateUtils.addDays(anchor, delta * 7)
            anchor = next
            selectedDate = next
        }
    }

    // MARK: 月视图

    private var monthGrid: some View {
        let cells = DateUtils.monthCells(anchor)
        let grouped = eventsByDate
        return VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { index in
                    Text(DateUtils.weekdayNarrow(index))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(index >= 5 ? Theme.accent.opacity(0.75) : Theme.muted2)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7),
                spacing: 4
            ) {
                ForEach(cells.indices, id: \.self) { index in
                    let cell = cells[index]
                    let dayEvents = grouped[cell.date] ?? []
                    let lunar = LunarEngine.dayBrief(cell.date)
                    CalendarDayCell(
                        dayText: dayNumber(cell.date),
                        inMonth: cell.inMonth,
                        isToday: cell.date == today,
                        isSelected: cell.date == selectedDate,
                        dots: dotColors(for: dayEvents),
                        hasEvents: !dayEvents.isEmpty,
                        lunarLabel: lunar?.shortLabel ?? "",
                        lunarTone: lunarTone(for: lunar),
                        badge: lunar?.badge ?? "",
                        lunarAccessibility: lunarAccessibilityText(lunar)
                    ) {
                        selectedDate = cell.date
                        anchor = cell.date
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func dayNumber(_ date: String) -> String {
        if let p = DateUtils.parseDate(date) { return String(p.d) }
        return "—"
    }

    private func lunarTone(for lunar: LunarDay?) -> LunarCellTone {
        guard let lunar = lunar else { return .lunar }
        if !lunar.term.isEmpty { return .term }
        if lunar.holiday != nil || !lunar.festivals.isEmpty { return .festival }
        return .lunar
    }

    /// 日历格的辅助功能文案：短标签、农历、节气、节日、节假日与休/班。
    private func lunarAccessibilityText(_ lunar: LunarDay?) -> String {
        guard let lunar = lunar else { return "" }
        var parts: [String] = []
        if !lunar.shortLabel.isEmpty { parts.append(lunar.shortLabel) }
        if let info = lunar.lunar, info.text != lunar.shortLabel {
            parts.append("农历\(info.text)")
        }
        if !lunar.term.isEmpty, lunar.term != lunar.shortLabel {
            parts.append("节气\(lunar.term)")
        }
        for festival in lunar.festivals where festival != lunar.shortLabel && festival != lunar.term {
            parts.append(festival)
        }
        if let holiday = lunar.holiday {
            if holiday.name != lunar.shortLabel && !lunar.festivals.contains(holiday.name) {
                parts.append(holiday.name)
            }
            parts.append(holiday.isWork ? "调休上班" : "休息")
        } else if lunar.isRest {
            parts.append("周末")
        }
        return parts.joined(separator: "，")
    }

    private func dotColors(for events: [EventItem]) -> [Color] {
        let sorted = events.sorted { a, b in
            if a.date != b.date { return a.date < b.date }
            return a.createdAt < b.createdAt
        }
        return sorted.prefix(3).map { event in
            if event.done { return Theme.muted2.opacity(0.55) }
            if let project = store.project(event.projectId) {
                return Theme.projectColor(project.color)
            }
            return Theme.primary
        }
    }

    // MARK: 周视图（时间表）

    private var weekAgenda: some View {
        let dates = DateUtils.weekDates(anchor)
        return VStack(spacing: 10) {
            ForEach(dates, id: \.self) { date in
                WeekDayBlock(date: date) {
                    selectedDate = date
                }
            }
        }
    }

    // MARK: 选中日期的日程

    private var selectedDaySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(selectedTitle)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(Theme.ink)
                        if selectedDate == today {
                            PillLabel(text: "今天", fg: Theme.accent, bg: Theme.accentSoft, size: 10.5)
                        }
                    }
                    Text(selectedSummary)
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted)
                }
                Spacer(minLength: 6)
                Button {
                    router.newEvent(on: selectedDate)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                        Text("新建日程")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(Theme.primary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Capsule(style: .continuous).fill(Theme.primarySoft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("在\(DateUtils.dayLabel(selectedDate))新建日程")
            }

            VStack(spacing: 0) {
                if selectedEvents.isEmpty {
                    EmptyHint(
                        symbol: "calendar.badge.plus",
                        title: "这一天没有安排",
                        message: "点「新建日程」，给这一天加一件事。",
                        actionTitle: "新建日程"
                    ) {
                        router.newEvent(on: selectedDate)
                    }
                } else {
                    ForEach(selectedEvents.indices, id: \.self) { index in
                        let event = selectedEvents[index]
                        EventRow(
                            event: event,
                            projectName: store.projectName(event.projectId),
                            projectColor: store.project(event.projectId).map { Theme.projectColor($0.color) },
                            onToggle: { store.toggleEventDone(event.id) },
                            onTap: { router.sheet = .eventEditor(event.id) }
                        )
                        if index < selectedEvents.count - 1 {
                            RowDivider(leading: 38)
                        }
                    }
                }
            }
            .cardStyle(padding: 12)

            if let lunarDay = LunarEngine.dayFull(selectedDate) {
                AlmanacCard(day: lunarDay)
            }

            selectedLedgerCard
        }
    }

    // MARK: 当天账目

    private var selectedLedgerCard: some View {
        let income = selectedTransactions.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
        let expense = selectedTransactions.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text("当天账目")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Theme.ink)
                if !selectedTransactions.isEmpty {
                    Text("收 \(DateUtils.yuan(income)) · 支 \(DateUtils.yuan(expense))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 6)
                Button {
                    router.newTransaction(on: selectedDate)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                        Text("记一笔")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(Theme.primary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Capsule(style: .continuous).fill(Theme.primarySoft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("在\(DateUtils.dayLabel(selectedDate))记一笔")
            }
            .padding(.bottom, 10)

            if selectedTransactions.isEmpty {
                Text("这一天还没有记账。")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 4)
            } else {
                ForEach(selectedTransactions.indices, id: \.self) { index in
                    let tx = selectedTransactions[index]
                    TransactionRow(
                        transaction: tx,
                        projectName: store.projectName(tx.projectId),
                        showsDate: false,
                        onTap: { router.sheet = .transactionEditor(tx.id) }
                    )
                    if index < selectedTransactions.count - 1 {
                        RowDivider(leading: 46)
                    }
                }
            }
        }
        .cardStyle(padding: 12)
    }

    private var selectedSummary: String {
        let doneCount = selectedEvents.filter { $0.done }.count
        if selectedEvents.isEmpty { return "暂无安排" }
        return "\(selectedEvents.count) 项日程 · 已完成 \(doneCount) 项"
    }
}

// MARK: - 月视图日期格

enum LunarCellTone: Equatable {
    case lunar
    case term
    case festival
}

struct CalendarDayCell: View {
    let dayText: String
    let inMonth: Bool
    let isToday: Bool
    let isSelected: Bool
    let dots: [Color]
    let hasEvents: Bool
    let lunarLabel: String
    let lunarTone: LunarCellTone
    let badge: String
    let lunarAccessibility: String
    let action: () -> Void

    private var numberColor: Color {
        if isToday { return Color.white }
        if isSelected { return Theme.primary }
        if inMonth { return Theme.ink }
        return Theme.muted2.opacity(0.55)
    }

    private var lunarLabelColor: Color {
        switch lunarTone {
        case .term: return Theme.accent
        case .festival: return Theme.accent
        case .lunar: return Theme.muted
        }
    }

    private var lunarLabelWeight: Font.Weight {
        switch lunarTone {
        case .term: return .semibold
        case .festival: return .medium
        case .lunar: return .regular
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        if isToday {
                            Circle()
                                .fill(Theme.accent)
                                .frame(width: 26, height: 26)
                        }
                        Text(dayText)
                            .font(.system(size: 14.5, weight: isToday || isSelected ? .bold : .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(numberColor)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    if !badge.isEmpty {
                        Text(badge)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(badge == "休" ? Theme.accent : Theme.muted)
                            .lineLimit(1)
                            .fixedSize()
                            .offset(y: -3)
                    }
                }

                Text(lunarLabel)
                    .font(.system(size: 10.5, weight: lunarLabelWeight))
                    .foregroundColor(lunarLabelColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
                    .frame(height: 13)

                HStack(spacing: 2) {
                    ForEach(dots.indices, id: \.self) { index in
                        Circle()
                            .fill(dots[index])
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 5)
                .opacity(hasEvents ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Theme.primarySoft : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Theme.primary.opacity(0.55) : Color.clear, lineWidth: 1.2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .opacity(inMonth ? 1 : 0.72)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var accessibilityText: String {
        var parts: [String] = []
        parts.append(inMonth ? dayText : "\(dayText)，非本月")
        if isToday { parts.append("今天") }
        if !lunarAccessibility.isEmpty { parts.append(lunarAccessibility) }
        if hasEvents { parts.append("有 \(dots.count) 项或更多日程") }
        return parts.joined(separator: "，")
    }
}

// MARK: - 周视图的每日块

struct WeekDayBlock: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    let date: String
    let onSelect: () -> Void

    private var events: [EventItem] {
        Metrics.sortedEvents(store.state.events, on: date)
    }

    private var isToday: Bool { date == DateUtils.todayStr() }

    private var eventsByKey: [String: [EventItem]] {
        Dictionary(grouping: store.state.events, by: { $0.date })
    }

    var body: some View {
        let list = eventsByKey[date] ?? []
        let sorted = list.sorted { a, b in
            if a.allDay != b.allDay { return a.allDay }
            if a.start != b.start { return a.start < b.start }
            return a.createdAt < b.createdAt
        }
        let lunar = LunarEngine.dayBrief(date)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Text(DateUtils.weekdayShort(date))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isToday ? Theme.accent : Theme.primary)
                Text(DateUtils.shortDayLabel(date))
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.ink)
                if let lunar = lunar, !lunar.shortLabel.isEmpty {
                    Text(lunar.shortLabel)
                        .font(.system(size: 10.5, weight: lunar.term.isEmpty && lunar.holiday == nil && lunar.festivals.isEmpty ? .medium : .semibold))
                        .foregroundColor(lunar.term.isEmpty && lunar.holiday == nil && lunar.festivals.isEmpty ? Theme.muted : Theme.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                if let lunar = lunar, !lunar.badge.isEmpty {
                    Text(lunar.badge)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(lunar.badge == "休" ? Theme.accent : Theme.muted)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            Capsule(style: .continuous)
                                .fill(lunar.badge == "休" ? Theme.accentSoft : Theme.bgSoft)
                        )
                }
                if isToday {
                    PillLabel(text: "今天", fg: Theme.accent, bg: Theme.accentSoft, size: 10)
                }
                Spacer(minLength: 6)
                if sorted.isEmpty {
                    Text("无安排")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted2)
                        .lineLimit(1)
                } else {
                    Text("\(sorted.count) 项")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                }
                Button {
                    router.newEvent(on: date)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Theme.primary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.primarySoft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("在\(DateUtils.dayLabel(date))新建日程")
            }
            .contentShape(Rectangle())
            .onTapGesture { onSelect() }

            if !sorted.isEmpty {
                VStack(spacing: 0) {
                    ForEach(sorted.indices, id: \.self) { index in
                        let event = sorted[index]
                        EventRow(
                            event: event,
                            projectName: store.projectName(event.projectId),
                            projectColor: store.project(event.projectId).map { Theme.projectColor($0.color) },
                            onToggle: { store.toggleEventDone(event.id) },
                            onTap: { router.sheet = .eventEditor(event.id) }
                        )
                        if index < sorted.count - 1 {
                            RowDivider(leading: 38)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isToday ? Theme.accent.opacity(0.45) : Theme.line, lineWidth: 1)
        )
    }
}
