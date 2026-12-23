import SwiftUI
import UIKit

// MARK: - 新建 / 编辑日程

struct EventEditorView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss

    let eventId: String?

    @State private var loaded = false
    @State private var title = ""
    @State private var date: Date = Date()
    @State private var allDay = false
    @State private var startTime: Date = Date()
    @State private var endTime: Date = Date()
    @State private var reminder: Int? = 15
    @State private var projectId = ""
    @State private var note = ""
    @State private var done = false
    @State private var errorText = ""
    @State private var showDeleteConfirm = false

    init(eventId: String?) {
        self.eventId = eventId
    }

    private var isEditing: Bool { eventId != nil }

    private var dateString: String { DateUtils.dateStr(from: date) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !errorText.isEmpty {
                        NoticeText(text: errorText, isError: true)
                    }
                    titleCard
                    timeCard
                    reminderCard
                    projectCard
                    noteCard
                    statusCard
                    if isEditing {
                        deleteButton
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle(isEditing ? "编辑日程" : "新建日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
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
                    Button("完成") { dismissKeyboard() }
                        .foregroundColor(Theme.primary)
                }
            }
            .onAppear(perform: load)
            .confirmationDialog(
                "删除这条日程？",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("删除日程", role: .destructive) { performDelete() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后无法恢复；如果只是完成了，可以改用「已完成」开关。")
            }
        }
        .shijiTheme(store)
    }

    // MARK: 标题

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel("标题")
            ShijiTextField(
                placeholder: "例如：晨间跑步 / 项目评审",
                text: $title,
                submitLabel: .done,
                onSubmit: { dismissKeyboard() }
            )
            .onChange(of: title) { newValue in
                if newValue.count > 80 {
                    title = String(newValue.prefix(80))
                }
            }
            Text("必填，最多 80 字。")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
        }
        .cardStyle(padding: 14)
    }

    // MARK: 日期与时间

    private var timeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("日期")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(Theme.ink)
                    Text(dateSummary)
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                DatePicker("日期", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            RowDivider(leading: 0)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("全天")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(Theme.ink)
                    Text(allDay ? "时间按 00:00 – 23:59 处理，提醒以当天 09:00 为基准。" : "关闭时可以指定开始与结束时间。")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                Toggle("", isOn: $allDay)
                    .labelsHidden()
                    .tint(Theme.primary)
            }

            if !allDay {
                RowDivider(leading: 0)
                HStack(spacing: 10) {
                    timeField(label: "开始", selection: $startTime)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Theme.muted2)
                        .padding(.top, 16)
                    timeField(label: "结束", selection: $endTime)
                }
                if endNotAfterStart {
                    NoticeText(text: "结束时间需要晚于开始时间。", isError: true)
                }
            }
        }
        .cardStyle(padding: 14)
    }

    private func timeField(label: String, selection: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            DatePicker(label, selection: selection, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dateSummary: String {
        let relative = DateUtils.relativeDayLabel(dateString)
        let full = DateUtils.fullDateLabel(dateString)
        return relative.isEmpty ? full : "\(relative) · \(full)"
    }

    private var endNotAfterStart: Bool {
        let startHM = DateUtils.hmString(from: startTime)
        let endHM = DateUtils.hmString(from: endTime)
        return DateUtils.isValidTime(startHM) && DateUtils.isValidTime(endHM) && endHM <= startHM
    }

    // MARK: 提醒

    private var reminderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("提醒")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(ShijiConst.reminderOptions.indices, id: \.self) { index in
                    let option = ShijiConst.reminderOptions[index]
                    ChipButton(
                        title: DateUtils.reminderLabel(option),
                        selected: reminder == option,
                        dotColor: nil
                    ) {
                        reminder = option
                    }
                }
            }
            Text("按本地时区计算，到点由系统通知弹出（需在设置里开启「系统通知」并允许通知权限）。")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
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
                Text("还没有项目，可以到「项目」页新建，把日程归到项目里。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    // MARK: 备注

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel("备注")
            ZStack(alignment: .topLeading) {
                if note.isEmpty {
                    Text("补充地点、参与人、要带的东西…")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.muted2)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 15)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $note)
                    .scrollContentBackground(.hidden)
                    .fieldStyle(multiline: true)
                    .frame(minHeight: 96)
                    .onChange(of: note) { newValue in
                        if newValue.count > 600 {
                            note = String(newValue.prefix(600))
                        }
                    }
            }
            Text("\(note.count)/600")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    // MARK: 完成状态

    private var statusCard: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("已完成")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(Theme.ink)
                Text(done ? "保存后会记录完成时间，并在总览显示为已完成。" : "勾选后这条日程会标记为已完成。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: $done)
                .labelsHidden()
                .tint(Theme.primary)
        }
        .cardStyle(padding: 14)
    }

    private var deleteButton: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Label("删除这条日程", systemImage: "trash")
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(DangerButtonStyle())
    }

    // MARK: 载入 / 保存 / 删除

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id = eventId, let event = store.state.events.first(where: { $0.id == id }) {
            title = event.title
            date = DateUtils.pickerDate(event.date)
            allDay = event.allDay
            startTime = Self.timeDate(event.start, fallback: "09:00")
            endTime = Self.timeDate(event.end, fallback: "10:00")
            reminder = event.reminder
            projectId = event.projectId ?? ""
            note = event.note
            done = event.done
        } else {
            let draftDate = router.draftEventDate ?? DateUtils.todayStr()
            date = DateUtils.pickerDate(draftDate)
            allDay = false
            startTime = Self.timeDate("09:00", fallback: "09:00")
            endTime = Self.timeDate("10:00", fallback: "10:00")
            reminder = store.state.settings.defaultReminder
            projectId = ""
            note = ""
            done = false
            title = ""
        }
    }

    private static func timeDate(_ hm: String, fallback: String) -> Date {
        let value = DateUtils.isValidTime(hm) ? hm : fallback
        if let ms = DateUtils.localMs(date: DateUtils.todayStr(), time: value) {
            return Date(timeIntervalSince1970: Double(ms) / 1000)
        }
        return Date()
    }

    private func save() {
        let cleanTitle = title.trimmed
        guard !cleanTitle.isEmpty else {
            errorText = "请填写日程标题"
            return
        }
        guard DateUtils.isDateStr(dateString) else {
            errorText = "日期格式不正确，请重新选择"
            return
        }
        var startHM = DateUtils.hmString(from: startTime)
        var endHM = DateUtils.hmString(from: endTime)
        if allDay {
            startHM = "00:00"
            endHM = "23:59"
        } else {
            guard DateUtils.isValidTime(startHM), DateUtils.isValidTime(endHM) else {
                errorText = "时间格式不正确，请重新选择"
                return
            }
            guard endHM > startHM else {
                errorText = "结束时间需要晚于开始时间"
                return
            }
        }
        let existing = eventId.flatMap { id in
            store.state.events.first { $0.id == id }
        }
        let newId = "e_" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10))
        let projectValue = projectId.isEmpty ? nil : projectId
        let now = DateUtils.nowMs()
        let completedAt: Int64? = done ? (existing?.completedAt ?? now) : nil
        let item = EventItem(
            id: existing?.id ?? newId,
            title: String(cleanTitle.prefix(80)),
            date: dateString,
            start: startHM,
            end: endHM,
            allDay: allDay,
            reminder: reminder,
            projectId: projectValue,
            note: String(note.trimmed.prefix(600)),
            done: done,
            completedAt: completedAt,
            createdAt: existing?.createdAt ?? now
        )
        store.upsertEvent(item)
        errorText = ""
        store.showToast(existing == nil ? "已新建日程" : "日程已更新", kind: .success)
        dismiss()
    }

    private func performDelete() {
        guard let id = eventId else { return }
        store.deleteEvent(id)
        store.showToast("日程已删除", kind: .info)
        dismiss()
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }
}
