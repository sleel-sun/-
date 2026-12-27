import SwiftUI

// MARK: - 记一笔 / 编辑账目

struct TransactionEditorView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss

    let transactionId: String?

    @State private var type = "expense"
    @State private var amountText = ""
    @State private var category = "餐饮"
    @State private var projectId = ""
    @State private var date = DateUtils.todayStr()
    private var dateBinding: Binding<Date> {
        Binding(get: { DateUtils.pickerDate(date) }, set: { date = DateUtils.dateStr(from: $0) })
    }
    @State private var note = ""
    @State private var tagsText = ""
    @State private var errorText = ""
    @State private var loaded = false
    @State private var showDeleteConfirm = false
    @FocusState private var amountFocused: Bool

    init(transactionId: String?) {
        self.transactionId = transactionId
    }

    private var isEditing: Bool { transactionId != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    typeSwitch
                    amountCard
                    categoryCard
                    detailCard
                    projectCard
                    if !errorText.isEmpty {
                        NoticeText(text: errorText, isError: true)
                    }
                    if isEditing {
                        deleteButton
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(Theme.bg)
            .navigationTitle(isEditing ? "编辑账目" : "记一笔")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Theme.inkSoft)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.primary)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { amountFocused = false }
                        .foregroundColor(Theme.primary)
                }
            }
            .onAppear(perform: load)
            .confirmationDialog(
                "删除这笔账？",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("删除账目", role: .destructive) { performDelete() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后无法恢复，预算与统计会同步扣除这笔金额。")
            }
        }
        .shijiTheme(store)
    }

    // MARK: 支出 / 收入切换

    private var typeSwitch: some View {
        HStack(spacing: 4) {
            typeButton(value: "expense", title: "支出", symbol: "arrow.up.right")
            typeButton(value: "income", title: "收入", symbol: "arrow.down.left")
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.bgSoft)
        )
    }

    private func typeButton(value: String, title: String, symbol: String) -> some View {
        let selected = type == value
        let fill: Color = value == "expense" ? Theme.accent : Theme.primary
        return Button {
            guard type != value else { return }
            type = value
            if !ShijiConst.categoryList(value).contains(category) {
                category = ShijiConst.categoryList(value).first ?? "其他"
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
            }
            .foregroundColor(selected ? Color.white : Theme.inkSoft)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? fill : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: 金额

    private var amountCard: some View {
        let accent = type == "expense" ? Theme.accent : Theme.primary
        return VStack(alignment: .leading, spacing: 6) {
            Text(isEditing ? "金额（元）" : "金额")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("¥")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(accent)
                TextField("0.00", text: $amountText)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.ink)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .submitLabel(.done)
                    .onSubmit { amountFocused = false }
            }
            Text(type == "expense" ? "这笔钱花在了哪里？" : "这笔钱从哪里来？")
                .font(.system(size: 11))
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

    // MARK: 分类

    private var categoryCard: some View {
        let categories = ShijiConst.categoryList(type)
        return VStack(alignment: .leading, spacing: 10) {
            Text("分类")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(categories, id: \.self) { name in
                    ChipButton(title: name, selected: category == name, dotColor: nil) {
                        category = name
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

    // MARK: 日期与备注

    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("日期")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.inkSoft)
                Spacer(minLength: 6)
                DatePicker("日期", selection: dateBinding, displayedComponents: .date)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            }
            RowDivider(leading: 0)
            VStack(alignment: .leading, spacing: 7) {
                Text("备注")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.inkSoft)
                ShijiTextField(placeholder: "写点备注（可选）", text: $note)
            }
            RowDivider(leading: 0)
            VStack(alignment: .leading, spacing: 7) {
                Text("标签")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.inkSoft)
                ShijiTextField(
                    placeholder: "例如：差旅 报销",
                    text: $tagsText,
                    autocapitalization: .never,
                    disableAutocorrection: true
                )
                Text("空格、逗号或顿号分隔，最多 8 个")
                    .font(.system(size: 11, weight: .regular))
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

    // MARK: 归属项目

    private var projectCard: some View {
        let projects = store.state.projects
        let currentName = projectId.isEmpty ? "不关联" : (store.projectName(projectId) ?? "不关联")
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("归属项目")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Theme.muted)
                Spacer(minLength: 4)
                Text(currentName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Theme.muted2)
                    .lineLimit(1)
            }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ChipButton(title: "不关联", selected: projectId.isEmpty, dotColor: nil) {
                    projectId = ""
                }
                ForEach(projects) { project in
                    ChipButton(
                        title: project.name,
                        selected: projectId == project.id,
                        dotColor: Theme.projectColor(project.color)
                    ) {
                        projectId = project.id
                    }
                }
            }
            if projects.isEmpty {
                Text("还没有项目，可以到「项目」页新建，把账记到项目里。")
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

    private var deleteButton: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Label("删除这笔账", systemImage: "trash")
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(DangerButtonStyle())
    }

    private func performDelete() {
        guard let id = transactionId else { return }
        store.deleteTransaction(id)
        store.showToast("账目已删除", kind: .info)
        dismiss()
    }

    // MARK: 载入与保存

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id = transactionId, let tx = store.state.transactions.first(where: { $0.id == id }) {
            type = tx.type
            amountText = Self.amountText(tx.amount)
            category = tx.category
            projectId = tx.projectId ?? ""
            date = tx.date
            note = tx.note
            tagsText = tx.tags.joined(separator: " ")
        } else {
            type = "expense"
            category = ShijiConst.categoryList("expense").first ?? "餐饮"
            date = router.draftTransactionDate ?? DateUtils.todayStr()
            projectId = router.draftTransactionProjectId ?? ""
        }
    }

    private static func amountText(_ amount: Double) -> String {
        let value = DateUtils.roundMoney(amount)
        if value == value.rounded() {
            return String(Int(value))
        }
        return String(format: "%.2f", value)
    }

    private func save() {
        let normalized = amountText
            .trimmed
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "，", with: ".")
            .replacingOccurrences(of: "。", with: ".")
            .replacingOccurrences(of: " ", with: "")
        guard let raw = Double(normalized), raw.isFinite, raw > 0 else {
            errorText = "请输入大于 0 的金额"
            return
        }
        if raw > 100_000_000 {
            errorText = "金额过大，请检查是否多输入了数字"
            return
        }
        let rounded = DateUtils.roundMoney(raw)
        guard rounded > 0 else {
            errorText = "请输入大于 0 的金额"
            return
        }
        guard DateUtils.isDateStr(date) else {
            errorText = "日期格式不正确，请重新选择"
            return
        }
        let categories = ShijiConst.categoryList(type)
        let categoryValue = categories.contains(category) ? category : (categories.first ?? "其他")
        let projectValue = projectId.isEmpty ? nil : projectId
        let existing = transactionId.flatMap { id in
            store.state.transactions.first { $0.id == id }
        }
        let newId = "t_" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10))
        let item = TransactionItem(
            id: existing?.id ?? newId,
            type: type,
            amount: rounded,
            category: categoryValue,
            projectId: projectValue,
            date: date,
            note: note.trimmed,
            tags: Normalizer.normalizeTags([tagsText]),
            attachments: existing?.attachments ?? [],
            createdAt: existing?.createdAt ?? DateUtils.nowMs()
        )
        store.upsertTransaction(item)
        errorText = ""
        store.showToast(existing == nil ? "已记一笔" : "账目已更新", kind: .success)
        dismiss()
    }
}
