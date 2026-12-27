import SwiftUI

// MARK: - 报销明细表导出

/// 从账本页进入：按日期范围与标签筛选支出，实时预览后导出 UTF-8（带 BOM）CSV，
/// 写入临时目录并交给系统分享面板。
struct ReimbursementExportView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    let monthKey: String

    @State private var fromDate: Date
    @State private var toDate: Date
    @State private var selectedTag = ""
    @State private var errorText = ""

    init(monthKey: String) {
        self.monthKey = monthKey
        let today = DateUtils.todayStr()
        let currentKey = DateUtils.monthKey(today)
        let key = monthKey.count == 7 ? monthKey : currentKey
        let from = key + "-01"
        let to = key == currentKey ? today : DateUtils.endOfMonth(from)
        _fromDate = State(initialValue: DateUtils.pickerDate(from))
        _toDate = State(initialValue: DateUtils.pickerDate(to))
    }

    private var fromStr: String { DateUtils.dateStr(from: fromDate) }
    private var toStr: String { DateUtils.dateStr(from: toDate) }

    private var dateRangeError: String? {
        guard DateUtils.isDateStr(fromStr) else { return "请选择有效的开始日期。" }
        guard DateUtils.isDateStr(toStr) else { return "请选择有效的结束日期。" }
        guard fromStr <= toStr else { return "结束日期不能早于开始日期。" }
        return nil
    }

    /// 支出标签：按使用次数降序，同次数按中文名称升序；大小写不敏感去重。
    private var tagOptions: [String] {
        var counts: [String: (name: String, count: Int)] = [:]
        for tx in store.state.transactions where tx.type == "expense" {
            for raw in tx.tags {
                let name = raw.trimmed
                guard !name.isEmpty else { continue }
                let key = name.lowercased()
                if var existing = counts[key] {
                    existing.count += 1
                    counts[key] = existing
                } else {
                    counts[key] = (name: name, count: 1)
                }
            }
        }
        return counts.values.sorted { a, b in
            if a.count != b.count { return a.count > b.count }
            let cmp = a.name.localizedCompare(b.name)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return a.name < b.name
        }.map { $0.name }
    }

    /// 筛选规则与网页端一致：expense、from ≤ date ≤ to（含边界）、标签精确匹配（忽略大小写）、
    /// 按 date 升序再按 createdAt 升序。
    private var matches: [TransactionItem] {
        guard dateRangeError == nil else { return [] }
        let from = fromStr
        let to = toStr
        let wanted = selectedTag.trimmed.lowercased()
        let list = store.state.transactions.filter { tx in
            guard tx.type == "expense" else { return false }
            guard DateUtils.isDateStr(tx.date) else { return false }
            guard tx.date >= from && tx.date <= to else { return false }
            if wanted.isEmpty { return true }
            return tx.tags.contains { $0.trimmed.lowercased() == wanted }
        }
        return list.sorted { a, b in
            if a.date != b.date { return a.date < b.date }
            if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
            return a.id < b.id
        }
    }

    private var previewText: String {
        if let error = dateRangeError { return error }
        let list = matches
        if list.isEmpty { return "所选范围内没有符合条件的支出" }
        let total = DateUtils.roundMoney(list.reduce(0) { $0 + $1.amount })
        return "符合条件的支出：\(list.count) 笔 · 合计 \(Self.yuanPlain(total))"
    }

    private var previewColor: Color {
        if dateRangeError != nil { return Theme.accent }
        return matches.isEmpty ? Theme.muted : Theme.ink
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !errorText.isEmpty {
                        NoticeText(text: errorText, isError: true)
                    }
                    filterCard
                    previewCard
                    Button {
                        export()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .semibold))
                            Text("导出 CSV")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Text("导出后会打开系统分享，可存到文件或直接发给同事。")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted2)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(Theme.bg)
            .navigationTitle("报销明细")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Theme.inkSoft)
                }
            }
        }
        .shijiTheme(store)
    }

    // MARK: 表单

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                dateField(title: "开始日期", selection: $fromDate)
                dateField(title: "结束日期", selection: $toDate)
            }
            RowDivider(leading: 0)
            VStack(alignment: .leading, spacing: 7) {
                Text("标签")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.inkSoft)
                MenuField(
                    text: selectedTag.isEmpty ? "全部支出" : "#\(selectedTag)",
                    isPlaceholder: selectedTag.isEmpty
                ) {
                    Button("全部支出") { selectedTag = "" }
                    ForEach(tagOptions, id: \.self) { tag in
                        Button("#\(tag)") { selectedTag = tag }
                    }
                }
                Text(tagOptions.isEmpty
                     ? "还没有带标签的支出。先在记一笔时填写标签（如「差旅」），再回来导出。"
                     : "不选标签时导出所选日期内的全部支出；标签按使用次数排序。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted2)
                    .fixedSize(horizontal: false, vertical: true)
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

    private func dateField(title: String, selection: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(Theme.inkSoft)
            DatePicker(title, selection: selection, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("筛选结果")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            Text(previewText)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(previewColor)
                .fixedSize(horizontal: false, vertical: true)
            Text("范围 \(fromStr) 至 \(toStr) · \(selectedTag.isEmpty ? "全部支出" : "#\(selectedTag)")")
                .font(.system(size: 11.5))
                .foregroundColor(Theme.muted2)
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

    // MARK: 导出

    private func export() {
        if let error = dateRangeError {
            errorText = error
            return
        }
        let list = matches
        guard !list.isEmpty else {
            errorText = "所选范围内没有符合条件的支出"
            return
        }
        errorText = ""
        let from = fromStr
        let to = toStr
        let tag = selectedTag
        let csv = buildCSV(list, from: from, to: to, tag: tag, now: Date())
        guard let data = ("\u{FEFF}" + csv).data(using: .utf8) else {
            errorText = "导出失败，请稍后重试。"
            return
        }
        let name = Self.fileName(from: from, to: to, tag: tag)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            errorText = "导出失败，请稍后重试。"
            return
        }
        // 不要在分享前先 dismiss 本页：SwiftUI 的关页动画还没结束就 present 会静默失败。
        // 直接在当前 sheet 之上弹出系统分享，关闭分享面板后再收起本页。
        SharePresenter.present(url: url) { dismiss() }
        store.showToast("报销明细表已导出，共 \(list.count) 笔支出", kind: .success)
    }

    /// CSV 列：序号,日期,分类,项目,标签,备注,金额（元）,附件。
    private func buildCSV(
        _ list: [TransactionItem],
        from: String,
        to: String,
        tag: String,
        now: Date
    ) -> String {
        let exportTime = "\(DateUtils.dateStr(from: now)) \(DateUtils.hmString(from: now))"
        var lines: [String] = []
        lines.append("报销明细表")
        lines.append("统计范围,\(Self.csvCell("\(from) 至 \(to)"))")
        lines.append("标签,\(Self.csvCell(tag.isEmpty ? "全部支出" : tag, protectFormula: true))")
        lines.append("导出时间,\(Self.csvCell(exportTime))")
        lines.append(",")
        lines.append("序号,日期,分类,项目,标签,备注,金额（元）,附件")
        for (index, tx) in list.enumerated() {
            var project = "未关联项目"
            if let name = store.projectName(tx.projectId), !name.isEmpty {
                project = name
            }
            let columns = [
                String(index + 1),
                Self.csvCell(tx.date),
                Self.csvCell(tx.category, protectFormula: true),
                Self.csvCell(project, protectFormula: true),
                Self.csvCell(tx.tags.joined(separator: " "), protectFormula: true),
                Self.csvCell(tx.note, protectFormula: true),
                Self.money2(tx.amount),
                Self.csvCell(tx.attachmentNames.joined(separator: "、"), protectFormula: true)
            ]
            lines.append(columns.joined(separator: ","))
        }
        let total = DateUtils.roundMoney(list.reduce(0) { $0 + $1.amount })
        lines.append("合计（\(list.count) 笔）,,,,,,\(Self.money2(total)),")
        return lines.joined(separator: "\r\n")
    }

    // MARK: CSV 与文件名工具

    /// 含逗号 / 引号 / 换行 / 首尾空白的字段加双引号并转义引号；
    /// 文本字段若以 = + - @ 或制表符 / 回车开头，前置单引号防止公式注入（与网页端一致）。
    private static func csvCell(_ raw: String, protectFormula: Bool = false) -> String {
        var text = raw
        if protectFormula, let first = text.first, "=+-@\t\r".contains(first) {
            text = "'" + text
        }
        let needsQuotes = text.contains(",")
            || text.contains("\"")
            || text.contains("\n")
            || text.contains("\r")
            || text.first?.isWhitespace == true
            || text.last?.isWhitespace == true
        if needsQuotes {
            return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return text
    }

    private static func money2(_ value: Double) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func yuanPlain(_ value: Double) -> String {
        "¥" + money2(value)
    }

    private static func fileName(from: String, to: String, tag: String) -> String {
        let safeTag = sanitizeFilePart(tag)
        return "报销明细表_\(from)_\(to)\(safeTag.isEmpty ? "" : "_\(safeTag)").csv"
    }

    /// 把 `\ / : * ? " < > |` 与空白折叠成 `_`，并去掉首尾 `_`。
    private static func sanitizeFilePart(_ raw: String) -> String {
        var out = ""
        var lastWasUnderscore = false
        for ch in raw.trimmed {
            let illegal = ch == "\\" || ch == "/" || ch == ":" || ch == "*"
                || ch == "?" || ch == "\"" || ch == "<" || ch == ">"
                || ch == "|" || ch.isWhitespace
            if illegal {
                if !lastWasUnderscore {
                    out.append("_")
                    lastWasUnderscore = true
                }
            } else {
                out.append(ch)
                lastWasUnderscore = false
            }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
}
