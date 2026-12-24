import SwiftUI

// MARK: - 账本

enum LedgerFilter: String, CaseIterable, Identifiable {
    case all
    case expense
    case income

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .expense: return "支出"
        case .income: return "收入"
        }
    }
}

struct LedgerView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    @State private var monthKey = DateUtils.monthKey(DateUtils.todayStr())
    @State private var filter: LedgerFilter = .all
    @State private var query = ""
    @State private var selectedDay: String? = nil
    @State private var showReimbursement = false

    private var today: String { DateUtils.todayStr() }
    private var currentMonthKey: String { DateUtils.monthKey(today) }

    private var monthTransactions: [TransactionItem] {
        store.state.transactions
            .filter { DateUtils.monthKey($0.date) == monthKey }
            .sorted { a, b in
                if a.date != b.date { return a.date > b.date }
                return a.createdAt > b.createdAt
            }
    }

    private var expenseTotal: Double {
        DateUtils.roundMoney(monthTransactions.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount })
    }

    private var incomeTotal: Double {
        DateUtils.roundMoney(monthTransactions.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount })
    }

    private var balance: Double {
        DateUtils.roundMoney(incomeTotal - expenseTotal)
    }

    private var filtered: [TransactionItem] {
        let q = query.trimmed.lowercased()
        return monthTransactions.filter { tx in
            switch filter {
            case .all: break
            case .expense: if tx.type != "expense" { return false }
            case .income: if tx.type != "income" { return false }
            }
            if let day = selectedDay, tx.date != day { return false }
            if q.isEmpty { return true }
            let project = store.projectName(tx.projectId) ?? ""
            let tags = tx.tags.joined(separator: " ")
            let haystack = "\(tx.note) \(tx.category) \(project) \(tags)".lowercased()
            return haystack.contains(q)
        }
    }

    private var groupedDates: [String] {
        Array(Set(filtered.map { $0.date })).sorted(by: >)
    }

    private var daysInMonth: Int {
        let first = monthKey + "-01"
        let last = DateUtils.addDays(DateUtils.shiftMonth(first, 1), -1)
        if last.hasPrefix(monthKey), let p = DateUtils.parseDate(last) {
            return max(1, p.d)
        }
        return 30
    }

    private var dailyExpense: [Int: Double] {
        var dict: [Int: Double] = [:]
        for tx in monthTransactions where tx.type == "expense" {
            if let p = DateUtils.parseDate(tx.date) {
                dict[p.d, default: 0] += tx.amount
            }
        }
        return dict
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                PageTopBar(
                    title: "账本",
                    subtitle: "\(DateUtils.monthLabel(monthKey)) · 支出 \(DateUtils.yuan(expenseTotal))",
                    showsAdd: true,
                    addAccessibilityLabel: "记一笔"
                ) {
                    router.newTransaction()
                }

                VStack(alignment: .leading, spacing: 12) {
                    monthNav
                    ledgerActions
                    summaryCard
                    chartCard
                    compositionCard
                    filterBar
                    listSection
                }
                .pageContentPadding(bottom: 112)
            }
        }
        .background(Theme.bg)
        .sheet(isPresented: $showReimbursement) {
            ReimbursementExportView(monthKey: monthKey)
                .environmentObject(store)
                .environmentObject(router)
                .shijiTheme(store)
        }
    }

    // MARK: 月份切换

    private var monthNav: some View {
        HStack(spacing: 6) {
            navButton(symbol: "chevron.left", label: "上个月") { shiftMonth(-1) }
            Text(DateUtils.monthLabel(monthKey))
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(Theme.ink)
                .padding(.horizontal, 4)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            navButton(symbol: "chevron.right", label: "下个月") { shiftMonth(1) }
            Spacer(minLength: 4)
        }
    }

    // MARK: 顶部操作（回到本月 / 报销明细导出）

    private var ledgerActions: some View {
        HStack(spacing: 8) {
            if monthKey != currentMonthKey {
                Button {
                    monthKey = currentMonthKey
                    selectedDay = nil
                } label: {
                    Text("回到本月")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule(style: .continuous).fill(Theme.primarySoft))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("回到本月")
            } else {
                Text("\(monthTransactions.count) 笔账目")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Theme.muted)
            }
            Spacer(minLength: 4)
            Button {
                showReimbursement = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "tablecells")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("报销明细")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(Theme.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule(style: .continuous).fill(Theme.primarySoft))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("导出报销明细")
        }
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

    private func shiftMonth(_ delta: Int) {
        let next = DateUtils.shiftMonth(monthKey + "-01", delta)
        monthKey = DateUtils.monthKey(next)
        selectedDay = nil
    }

    // MARK: 收支结余 + 预算

    private var summaryCard: some View {
        let budget = store.state.settings.monthlyBudget
        let over = budget > 0 && expenseTotal > budget
        let usedPct = budget > 0 ? Int((expenseTotal / budget * 100).rounded()) : 0
        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 8) {
                summaryCell(title: "本月支出", value: DateUtils.yuan(expenseTotal), color: Theme.accent)
                summaryCell(title: "本月收入", value: DateUtils.yuan(incomeTotal), color: Theme.primary)
                summaryCell(
                    title: "本月结余",
                    value: (balance < 0 ? "-" : "") + DateUtils.yuan(abs(balance)),
                    color: balance < 0 ? Theme.red : Theme.ink
                )
            }

            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 7) {
                if budget > 0 {
                    HStack(spacing: 6) {
                        Text("月预算 \(DateUtils.yuan(budget))")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(Theme.muted)
                        Spacer(minLength: 4)
                        Text(over
                             ? "已用 \(usedPct)% · 超支 \(DateUtils.yuan(expenseTotal - budget))"
                             : "已用 \(usedPct)% · 剩余 \(DateUtils.yuan(max(0, budget - expenseTotal)))")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(over ? Theme.red : Theme.inkSoft)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    ProgressBar(
                        value: min(1.0, expenseTotal / max(budget, 1)),
                        color: over ? Theme.red : Theme.primary,
                        height: 7
                    )
                } else {
                    HStack(spacing: 6) {
                        Text("还没有设置月预算")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(Theme.muted)
                        Spacer(minLength: 4)
                        Button {
                            router.sheet = .settings
                        } label: {
                            HStack(spacing: 2) {
                                Text("去设置预算")
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(Theme.primary)
                            .padding(.vertical, 3)
                            .padding(.leading, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func summaryCell(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.muted)
            NumericText(text: value, size: 16.5, weight: .bold, color: color)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 每日支出柱状

    private var chartCard: some View {
        let totals = dailyExpense
        let maxTotal = totals.values.max() ?? 0
        let totalDays = daysInMonth
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("每日支出")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.muted)
                Spacer(minLength: 4)
                Text(selectedDay == nil ? "点柱子查看当天账目" : "再点一次取消选中")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted2)
            }

            if expenseTotal <= 0 {
                Text("这个月还没有支出记录")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.muted2)
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
            } else {
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(1...totalDays, id: \.self) { day in
                        let date = dayDate(day)
                        let total = totals[day] ?? 0
                        let isSelected = selectedDay == date
                        let isToday = date == today
                        let ratio = maxTotal > 0 ? total / maxTotal : 0
                        let barHeight = total > 0 ? max(CGFloat(6), CGFloat(ratio) * 54) : 3
                        let barColor = barFill(total: total, isSelected: isSelected, isToday: isToday)
                        Button {
                            selectedDay = isSelected ? nil : date
                        } label: {
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .fill(barColor)
                                    .frame(height: barHeight)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(barAccessibilityLabel(date: date, total: total, isToday: isToday))
                    }
                }
                HStack(spacing: 0) {
                    Text("1日")
                    Spacer(minLength: 0)
                    Text("\(max(1, totalDays / 2))日")
                    Spacer(minLength: 0)
                    Text("\(totalDays)日")
                }
                .font(.system(size: 10))
                .foregroundColor(Theme.muted2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    // MARK: 支出构成

    private var compositionCard: some View {
        let totals = Metrics.categoryTotals(transactions: monthTransactions, type: "expense", month: monthKey)
        let grand = totals.reduce(0.0) { $0 + $1.total }
        let palette: [Color] = [Theme.accent, Theme.gold, Theme.blue, Theme.green, Theme.violet, Theme.inkSoft]
        let top = Array(totals.prefix(6))
        let topSum = top.reduce(0.0) { $0 + $1.total }
        let rest = max(0.0, grand - topSum)
        var slices: [(name: String, value: Double, color: Color)] = []
        for (index, item) in top.enumerated() {
            slices.append((name: item.category, value: item.total, color: palette[min(index, palette.count - 1)]))
        }
        if rest > 0 {
            slices.append((name: "其他", value: rest, color: Theme.muted2))
        }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("支出构成")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.muted)
                Spacer(minLength: 4)
                Text(DateUtils.monthLabel(monthKey))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted2)
            }
            if grand <= 0 {
                Text("这个月还没有支出记录")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.muted2)
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
            } else {
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        Circle()
                            .stroke(Theme.bgSoft, lineWidth: 13)
                        ForEach(slices.indices, id: \.self) { index in
                            let slice = slices[index]
                            let from = sliceStart(slices, index: index, total: grand)
                            let to = from + CGFloat(slice.value / grand)
                            Circle()
                                .trim(from: from, to: min(1, to))
                                .stroke(slice.color, style: StrokeStyle(lineWidth: 13, lineCap: .butt))
                                .rotationEffect(.degrees(-90))
                        }
                        VStack(spacing: 1) {
                            Text("总支出")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(Theme.muted)
                            NumericText(text: DateUtils.money(grand), size: 15, weight: .bold, color: Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(maxWidth: 78)
                        }
                    }
                    .frame(width: 104, height: 104)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("本月支出合计 \(DateUtils.yuan(grand))")

                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(slices.indices.filter { $0 < 5 }, id: \.self) { index in
                            let slice = slices[index]
                            compositionLegend(name: slice.name, value: slice.value, grand: grand, color: slice.color)
                        }
                        if slices.count > 5 {
                            Text("另有 \(slices.count - 5) 类")
                                .font(.system(size: 10.5))
                                .foregroundColor(Theme.muted2)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func sliceStart(_ slices: [(name: String, value: Double, color: Color)], index: Int, total: Double) -> CGFloat {
        guard total > 0 else { return 0 }
        let before = slices[0..<index].reduce(0.0) { $0 + $1.value }
        return CGFloat(before / total)
    }

    private func compositionLegend(name: String, value: Double, grand: Double, color: Color) -> some View {
        let pct = grand > 0 ? Int((value / grand * 100).rounded()) : 0
        return HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text("\(pct)%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.muted)
                .frame(width: 32, alignment: .trailing)
            NumericText(text: DateUtils.money(value), size: 11, weight: .semibold, color: Theme.ink)
                .frame(minWidth: 42, alignment: .trailing)
        }
    }

    private func dayDate(_ day: Int) -> String {
        let mm = monthKey
        let dd = day < 10 ? "0\(day)" : "\(day)"
        return "\(mm)-\(dd)"
    }

    private func barFill(total: Double, isSelected: Bool, isToday: Bool) -> Color {
        if total <= 0 { return Theme.lineStrong.opacity(0.35) }
        if isSelected { return Theme.accent }
        if isToday { return Theme.accent.opacity(0.8) }
        return Theme.primary.opacity(0.55)
    }

    private func barAccessibilityLabel(date: String, total: Double, isToday: Bool) -> String {
        var parts = [DateUtils.dayLabel(date)]
        if isToday { parts.append("今天") }
        parts.append("支出 \(DateUtils.yuan(total))")
        return parts.joined(separator: "，")
    }

    // MARK: 筛选与搜索

    private var filterBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(LedgerFilter.allCases) { f in
                    ChipButton(
                        title: f.title,
                        selected: filter == f,
                        dotColor: dotColor(for: f)
                    ) {
                        filter = f
                    }
                }
                Spacer(minLength: 0)
            }
            ShijiTextField(
                placeholder: "搜索备注、分类、项目或标签",
                text: $query,
                autocapitalization: .never,
                disableAutocorrection: true,
                submitLabel: .search
            )
        }
    }

    private func dotColor(for f: LedgerFilter) -> Color? {
        switch f {
        case .all: return nil
        case .expense: return Theme.accent
        case .income: return Theme.primary
        }
    }

    // MARK: 账目列表

    private var listSection: some View {
        let dates = groupedDates
        let map = Dictionary(grouping: filtered, by: { $0.date })
        return VStack(alignment: .leading, spacing: 10) {
            if let day = selectedDay {
                selectedDayBar(day)
            }
            if monthTransactions.isEmpty {
                EmptyHint(
                    symbol: "yensign.circle",
                    title: "这个月还没有账目",
                    message: "记下每一笔，月底才知道钱去了哪里。",
                    actionTitle: "记一笔"
                ) {
                    router.newTransaction()
                }
                .cardStyle(padding: 8)
            } else if filtered.isEmpty {
                EmptyHint(
                    symbol: "magnifyingglass",
                    title: "没有符合条件的账目",
                    message: "换个关键字，或者清除筛选看看整个月。",
                    actionTitle: "清除筛选"
                ) {
                    query = ""
                    filter = .all
                    selectedDay = nil
                }
                .cardStyle(padding: 8)
            } else {
                ForEach(dates, id: \.self) { date in
                    dayGroup(date: date, items: map[date] ?? [])
                }
            }
        }
    }

    private func selectedDayBar(_ day: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 12, weight: .semibold))
            Text("只看 \(DateUtils.dayLabel(day)) \(DateUtils.weekdayShort(day)) 的账目")
                .font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 4)
            Button {
                selectedDay = nil
            } label: {
                HStack(spacing: 2) {
                    Text("显示整月")
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.primary)
                .padding(.vertical, 3)
                .padding(.leading, 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("清除日期筛选")
        }
        .foregroundColor(Theme.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.primarySoft)
        )
    }

    private func dayGroup(date: String, items: [TransactionItem]) -> some View {
        let expense = items.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
        let income = items.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("\(DateUtils.dayLabel(date)) \(DateUtils.weekdayShort(date))")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(Theme.ink)
                if date == today {
                    PillLabel(text: "今天", fg: Theme.accent, bg: Theme.accentSoft, size: 10)
                }
                Spacer(minLength: 4)
                if expense > 0 {
                    Text("支 \(DateUtils.yuan(expense))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                }
                if income > 0 {
                    Text("收 \(DateUtils.yuan(income))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.primary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { index in
                    let tx = items[index]
                    TransactionRow(
                        transaction: tx,
                        projectName: store.projectName(tx.projectId),
                        showsDate: false
                    ) {
                        router.sheet = .transactionEditor(tx.id)
                    }
                    if index < items.count - 1 {
                        RowDivider(leading: 38)
                    }
                }
            }
            .cardStyle(padding: 12)
        }
    }
}
