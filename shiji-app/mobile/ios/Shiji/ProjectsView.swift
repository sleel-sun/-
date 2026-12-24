import SwiftUI

// MARK: - 项目列表

struct ProjectsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    private var grouped: [(status: String, projects: [Project])] {
        let all = store.state.projects
        return ShijiConst.projectStatuses.compactMap { status in
            let list = all.filter { $0.status == status }.sorted { a, b in
                if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
                return a.name < b.name
            }
            return list.isEmpty ? nil : (status, list)
        }
    }

    private var activeCount: Int {
        store.state.projects.filter { $0.status == "active" }.count
    }

    var body: some View {
        NavigationStack(path: $router.projectPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PageTopBar(
                        title: "项目",
                        subtitle: "\(activeCount) 个进行中 · 共 \(store.state.projects.count) 个项目",
                        showsAdd: true,
                        addAccessibilityLabel: "新建项目"
                    ) {
                        router.sheet = .projectEditor(nil)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        if store.state.projects.isEmpty {
                            EmptyHint(
                                symbol: "folder.badge.plus",
                                title: "还没有项目",
                                message: "把正在进行的事情建成一个项目，任务、账目和笔记都能挂进去。",
                                actionTitle: "新建项目"
                            ) {
                                router.sheet = .projectEditor(nil)
                            }
                            .cardStyle(padding: 8)
                        } else {
                            ForEach(grouped, id: \.status) { group in
                                VStack(alignment: .leading, spacing: 10) {
                                    SectionHeader(
                                        title: ShijiConst.statusLabel(group.status),
                                        trailing: "\(group.projects.count) 个"
                                    )
                                    ForEach(group.projects) { project in
                                        ProjectCard(
                                            project: project,
                                            transactions: store.state.transactions
                                        ) {
                                            router.projectPath.append(project.id)
                                        }
                                        .id(project.id)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                    .pageContentPadding(bottom: 112)
                }
            }
            .background(Theme.bg)
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                ProjectDetailView(projectId: id)
                    .environmentObject(store)
                    .environmentObject(router)
            }
        }
    }
}

// MARK: - 甘特图排期

private struct GanttBar: Identifiable {
    let id: String
    let title: String
    let startIndex: Int
    let endIndex: Int
    let done: Bool
}

/// 把项目的起止日期与任务日期换算成「第几天」的索引，供甘特图绘制。
private struct GanttSchedule {
    let start: String
    let end: String
    let dayCount: Int
    let todayIndex: Int?
    let projectStart: Int
    let projectEnd: Int
    let tasks: [GanttBar]
    let skippedTaskCount: Int

    init?(project: Project, today: String) {
        var dates: [String] = []
        if DateUtils.isDateStr(project.startDate) { dates.append(project.startDate) }
        if DateUtils.isDateStr(project.endDate) { dates.append(project.endDate) }
        for task in project.tasks {
            if let s = task.startDate, DateUtils.isDateStr(s) { dates.append(s) }
            if let e = task.endDate, DateUtils.isDateStr(e) { dates.append(e) }
        }
        guard let minDate = dates.min(), let maxDate = dates.max(),
              let span = DateUtils.diffDays(minDate, maxDate), span >= 0 else { return nil }
        // 最多画 180 天，超出部分不展开，避免列数过多。
        let cappedSpan = min(span, 179)
        let count = cappedSpan + 1
        let finalEnd = DateUtils.addDays(minDate, cappedSpan)

        func offset(_ date: String?) -> Int? {
            guard let date = date, DateUtils.isDateStr(date),
                  let value = DateUtils.diffDays(minDate, date) else { return nil }
            if value < 0 || value >= count { return nil }
            return value
        }

        let pStart = offset(project.startDate)
        let pEnd = offset(project.endDate)
        var projStart = pStart ?? pEnd ?? 0
        var projEnd = pEnd ?? pStart ?? (count - 1)
        if projEnd < projStart { swap(&projStart, &projEnd) }

        var bars: [GanttBar] = []
        var skipped = 0
        for task in project.tasks {
            let s = offset(task.startDate)
            let e = offset(task.endDate)
            if s == nil && e == nil {
                skipped += 1
                continue
            }
            var a = s ?? e ?? 0
            var b = e ?? s ?? 0
            if b < a { swap(&a, &b) }
            bars.append(GanttBar(id: task.id, title: task.title, startIndex: a, endIndex: b, done: task.done))
        }
        bars.sort { lhs, rhs in
            if lhs.startIndex != rhs.startIndex { return lhs.startIndex < rhs.startIndex }
            return lhs.endIndex < rhs.endIndex
        }

        let todayOffset = offset(today)
        self.start = minDate
        self.end = finalEnd
        self.dayCount = count
        self.todayIndex = todayOffset
        self.projectStart = projStart
        self.projectEnd = projEnd
        self.tasks = Array(bars.prefix(24))
        self.skippedTaskCount = skipped + max(0, bars.count - 24)
    }
}

// MARK: - 项目详情

struct ProjectDetailView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    let projectId: String
    @State private var taskTarget: TaskEditorTarget?
    @State private var showDeleteConfirm = false

    private var project: Project? { store.project(for: projectId) }

    private var projectTransactions: [TransactionItem] {
        store.state.transactions
            .filter { $0.projectId == projectId }
            .sorted { a, b in
                if a.date != b.date { return a.date > b.date }
                return a.createdAt > b.createdAt
            }
    }

    private var relatedNotes: [NoteItem] {
        store.state.notes
            .filter { $0.projectId == projectId }
            .sorted { a, b in
                if a.pinned != b.pinned { return a.pinned }
                return a.updatedAt > b.updatedAt
            }
    }

    var body: some View {
        Group {
            if let project = project {
                content(project)
            } else {
                missingView
            }
        }
        .background(Theme.bg)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $taskTarget) { target in
            TaskEditorView(projectId: target.projectId, taskId: target.taskId)
                .environmentObject(store)
                .environmentObject(router)
                .shijiTheme(store)
        }
    }

    private var missingView: some View {
        VStack(spacing: 12) {
            EmptyHint(
                symbol: "folder",
                title: "这个项目已经不存在了",
                message: "它可能已被删除。",
                actionTitle: "返回项目列表"
            ) {
                router.projectPath = []
            }
            .cardStyle(padding: 8)
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.top, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func content(_ project: Project) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(project)
                heroCard(project)
                tasksSection(project)
                ganttSection(project)
                ledgerSection(project)
                notesSection(project)
            }
            .padding(.top, 6)
            .pageContentPadding(bottom: 112)
        }
        .background(Theme.bg)
        .confirmationDialog(
            "删除项目",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("删除「\(project.name)」", role: .destructive) {
                store.deleteProject(projectId)
                router.projectPath = []
                store.showToast("项目已删除", kind: .success)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("项目下的任务会一起删除；相关日程与账目会保留，只是不再关联这个项目。")
        }
    }

    private func header(_ project: Project) -> some View {
        HStack(spacing: 8) {
            Button {
                router.projectPath.removeLast()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.surface))
                    .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回项目列表")

            VStack(alignment: .leading, spacing: 2) {
                Text("项目详情")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.muted)
                Text(project.name)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Button {
                router.sheet = .projectEditor(projectId)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .semibold))
                    Text("编辑")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundColor(Theme.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule(style: .continuous).fill(Theme.primarySoft))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("编辑项目")

            Menu {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("删除项目", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.surface))
                    .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
            }
            .accessibilityLabel("更多项目操作")
        }
    }

    // MARK: 概览卡

    private func heroCard(_ project: Project) -> some View {
        let color = Theme.projectColor(project.color)
        let progress = Metrics.projectProgress(project)
        let doneCount = project.tasks.filter { $0.done }.count
        let spent = Metrics.projectSpent(project, transactions: store.state.transactions)
        let statusColors = Theme.statusColors(project.status)

        return VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(color)
                    .frame(width: 4, height: 20)
                PillLabel(text: ShijiConst.statusLabel(project.status), fg: statusColors.fg, bg: statusColors.bg)
                Spacer(minLength: 6)
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.system(size: 10))
                    Text(DateUtils.formatDateRange(project.startDate, project.endDate))
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundColor(Theme.muted)
            }

            if !project.description.trimmed.isEmpty {
                Text(project.description)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.inkSoft)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("任务进度")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Spacer(minLength: 4)
                    NumericText(text: "\(Int((progress * 100).rounded()))%", size: 13, weight: .bold, color: Theme.ink)
                }
                ProgressBar(value: progress, color: color, height: 8)
                Text("已完成 \(doneCount) / \(project.tasks.count) 项任务")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
            }

            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)

            budgetBlock(project: project, spent: spent, color: color)
        }
        .padding(16)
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

    @ViewBuilder
    private func budgetBlock(project: Project, spent: Double, color: Color) -> some View {
        let budget = project.budget
        if budget > 0 {
            let remaining = budget - spent
            let over = remaining < 0
            let ratio = min(1.0, max(0.0, spent / budget))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("项目预算")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Spacer(minLength: 4)
                    NumericText(text: "已花 \(DateUtils.yuan(spent)) / \(DateUtils.yuan(budget))", size: 12, weight: .semibold, color: over ? Theme.red : Theme.inkSoft)
                }
                ProgressBar(value: ratio, color: over ? Theme.red : color, height: 7)
                Text(over ? "已超支 \(DateUtils.yuan(-remaining))" : "剩余 \(DateUtils.yuan(remaining))")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(over ? Theme.red : Theme.muted)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("项目预算")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Spacer(minLength: 4)
                    Text("未设预算")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted2)
                }
                HStack(spacing: 8) {
                    Text("项目支出")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Spacer(minLength: 4)
                    NumericText(text: DateUtils.yuan(spent), size: 12.5, weight: .semibold, color: Theme.inkSoft)
                }
            }
        }
    }

    // MARK: 任务

    private func tasksSection(_ project: Project) -> some View {
        let sorted = project.tasks.sorted { a, b in
            if a.done != b.done { return !a.done }
            if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
            return a.title < b.title
        }
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "任务", trailing: "添加任务") {
                taskTarget = TaskEditorTarget(projectId: projectId, taskId: nil)
            }
            VStack(spacing: 0) {
                if sorted.isEmpty {
                    EmptyHint(
                        symbol: "checklist",
                        title: "还没有任务",
                        message: "把项目拆成几件能勾掉的小事。",
                        actionTitle: "添加任务"
                    ) {
                        taskTarget = TaskEditorTarget(projectId: projectId, taskId: nil)
                    }
                } else {
                    ForEach(sorted.indices, id: \.self) { index in
                        let task = sorted[index]
                        ProjectDetailTaskRow(
                            task: task,
                            onToggle: { store.toggleTask(projectId: projectId, taskId: task.id) },
                            onTap: { taskTarget = TaskEditorTarget(projectId: projectId, taskId: task.id) }
                        )
                        if index < sorted.count - 1 {
                            RowDivider(leading: 38)
                        }
                    }
                }
            }
            .cardStyle(padding: 12)
        }
    }

    // MARK: 账目

    // MARK: 甘特图

    @ViewBuilder
    private func ganttSection(_ project: Project) -> some View {
        if let schedule = GanttSchedule(project: project, today: DateUtils.todayStr()) {
            ganttCard(project, schedule)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("甘特图")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundColor(Theme.ink)
                    Spacer(minLength: 0)
                }
                EmptyHint(
                    symbol: "chart.bar.xaxis",
                    title: "还没有排期",
                    message: "给项目或任务设个起止日期，这里就会画出时间线。",
                    actionTitle: "设置日期"
                ) {
                    router.sheet = .projectEditor(projectId)
                }
                .cardStyle(padding: 10)
            }
        }
    }

    private func ganttCard(_ project: Project, _ schedule: GanttSchedule) -> some View {
        let color = Theme.projectColor(project.color)
        let labelWidth: CGFloat = 88
        let dayWidth: CGFloat = 22
        let rowHeight: CGFloat = 26
        let axisHeight: CGFloat = 18
        let gap: CGFloat = 4
        let totalWidth = CGFloat(schedule.dayCount) * dayWidth
        let rowCount = 1 + schedule.tasks.count
        let contentHeight = axisHeight + gap + CGFloat(rowCount) * (rowHeight + gap)
        let step = max(1, Int(ceil(Double(schedule.dayCount) / 7.0)))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("甘特图")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundColor(Theme.ink)
                Text("\(DateUtils.dayLabel(schedule.start)) – \(DateUtils.dayLabel(schedule.end)) · \(schedule.dayCount) 天")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        axisRow(schedule: schedule, labelWidth: labelWidth, dayWidth: dayWidth, step: step, totalWidth: totalWidth, height: axisHeight)
                        ganttRow(
                            title: "项目",
                            startIndex: schedule.projectStart,
                            endIndex: schedule.projectEnd,
                            color: color,
                            isBold: true,
                            done: false,
                            labelWidth: labelWidth,
                            dayWidth: dayWidth,
                            totalWidth: totalWidth,
                            rowHeight: rowHeight,
                            gap: gap
                        )
                        ForEach(schedule.tasks.indices, id: \.self) { index in
                            let bar = schedule.tasks[index]
                            ganttRow(
                                title: bar.title,
                                startIndex: bar.startIndex,
                                endIndex: bar.endIndex,
                                color: bar.done ? Theme.muted2 : color,
                                isBold: false,
                                done: bar.done,
                                labelWidth: labelWidth,
                                dayWidth: dayWidth,
                                totalWidth: totalWidth,
                                rowHeight: rowHeight,
                                gap: gap
                            )
                        }
                    }
                    if let ti = schedule.todayIndex {
                        Rectangle()
                            .fill(Theme.accent)
                            .frame(width: 1.5, height: contentHeight)
                            .offset(x: labelWidth + CGFloat(ti) * dayWidth + dayWidth / 2 - 0.75, y: 0)
                            .allowsHitTesting(false)
                    }
                }
                .padding(.trailing, 6)
            }
            HStack(spacing: 12) {
                legendItem(color: color, text: "项目 / 任务")
                if schedule.todayIndex != nil {
                    legendItem(color: Theme.accent, text: "今天")
                }
                if schedule.skippedTaskCount > 0 {
                    Text("另有 \(schedule.skippedTaskCount) 项未画入")
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.muted2)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Capsule(style: .continuous)
                .fill(color)
                .frame(width: 12, height: 4)
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Theme.muted)
        }
    }

    private func axisRow(schedule: GanttSchedule, labelWidth: CGFloat, dayWidth: CGFloat, step: Int, totalWidth: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text("时间线")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Theme.muted2)
                .frame(width: labelWidth, alignment: .leading)
            ZStack(alignment: .leading) {
                ForEach(0..<schedule.dayCount, id: \.self) { index in
                    if index % step == 0 {
                        Text(axisLabel(for: schedule.start, offset: index))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(Theme.muted2)
                            .fixedSize()
                            .offset(x: CGFloat(index) * dayWidth)
                    }
                }
            }
            .frame(width: totalWidth, height: height, alignment: .leading)
        }
        .frame(height: height, alignment: .leading)
        .padding(.bottom, 4)
    }

    private func axisLabel(for start: String, offset: Int) -> String {
        let value = DateUtils.addDays(start, offset)
        let parts = value.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]) else { return value }
        if offset == 0 { return "\(month)/\(day)" }
        return "\(day)"
    }

    private func ganttRow(title: String, startIndex: Int, endIndex: Int, color: Color, isBold: Bool, done: Bool, labelWidth: CGFloat, dayWidth: CGFloat, totalWidth: CGFloat, rowHeight: CGFloat, gap: CGFloat) -> some View {
        let barHeight: CGFloat = isBold ? 14 : 10
        let barWidth = max(dayWidth * 0.5, CGFloat(endIndex - startIndex + 1) * dayWidth - 2)
        return HStack(spacing: 0) {
            HStack(spacing: 5) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 11.5, weight: isBold ? .semibold : .medium))
                    .foregroundColor(isBold ? Theme.ink : (done ? Theme.muted : Theme.inkSoft))
                    .strikethrough(done, color: Theme.muted2)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(width: labelWidth - 6, alignment: .leading)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: barHeight / 2, style: .continuous)
                    .fill(color.opacity(isBold ? 0.95 : (done ? 0.45 : 0.8)))
                    .frame(width: barWidth, height: barHeight)
                    .offset(x: CGFloat(startIndex) * dayWidth + 1)
            }
            .frame(width: totalWidth, height: rowHeight, alignment: .leading)
        }
        .frame(height: rowHeight, alignment: .leading)
        .padding(.bottom, gap)
    }

    // MARK: 账目

    private func ledgerSection(_ project: Project) -> some View {
        let list = projectTransactions
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "项目账目", trailing: "记一笔") {
                router.newTransaction(projectId: projectId)
            }
            VStack(spacing: 0) {
                if list.isEmpty {
                    EmptyHint(
                        symbol: "yensign.circle",
                        title: "还没有项目账目",
                        message: "记录的花销会计入项目预算。",
                        actionTitle: "记一笔"
                    ) {
                        router.newTransaction(projectId: projectId)
                    }
                } else {
                    ForEach(list.indices, id: \.self) { index in
                        let tx = list[index]
                        TransactionRow(
                            transaction: tx,
                            showsDate: true,
                            onTap: { router.sheet = .transactionEditor(tx.id) }
                        )
                        if index < list.count - 1 {
                            RowDivider(leading: 38)
                        }
                    }
                    RowDivider(leading: 0)
                    HStack(spacing: 6) {
                        Text("共 \(list.count) 笔")
                        Text("·")
                        Text("支出 \(DateUtils.yuan(list.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }))")
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            }
            .cardStyle(padding: 12)
        }
    }

    // MARK: 相关笔记

    @ViewBuilder
    private func notesSection(_ project: Project) -> some View {
        if !relatedNotes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "相关笔记", trailing: "写笔记") {
                    router.newNote(projectId: projectId)
                }
                VStack(spacing: 0) {
                    ForEach(relatedNotes.indices, id: \.self) { index in
                        let note = relatedNotes[index]
                        Button {
                            router.sheet = .noteEditor(note.id)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "doc.text")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(Theme.primary)
                                    .frame(width: 22, height: 22)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.primarySoft))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(note.title.isEmpty ? "无标题笔记" : note.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(Theme.ink)
                                        .lineLimit(1)
                                    Text(metaLine(note))
                                        .font(.system(size: 11.5))
                                        .foregroundColor(Theme.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                if note.pinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 10))
                                        .foregroundColor(Theme.accent)
                                }
                            }
                            .padding(.vertical, 10)
                            .padding(.horizontal, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if index < relatedNotes.count - 1 {
                            RowDivider(leading: 44)
                        }
                    }
                }
                .cardStyle(padding: 2)
            }
        }
    }

    private func metaLine(_ note: NoteItem) -> String {
        var parts: [String] = []
        if !note.collection.isEmpty { parts.append(note.collection) }
        parts.append("更新于 \(DateUtils.dateStr(ms: note.updatedAt))")
        if !note.tags.isEmpty { parts.append(note.tags.prefix(2).map { "#\($0)" }.joined(separator: " ")) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 项目详情里的任务行

struct ProjectDetailTaskRow: View {
    let task: ProjectTask
    let onToggle: () -> Void
    let onTap: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .strokeBorder(task.done ? Theme.primary : Theme.lineStrong, lineWidth: 1.6)
                        .background(Circle().fill(task.done ? Theme.primary : Color.clear))
                        .frame(width: 21, height: 21)
                    if task.done {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 30, height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.done ? "标记为未完成" : "标记为已完成")

            Button(action: onTap) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundColor(task.done ? Theme.muted : Theme.ink)
                            .strikethrough(task.done, color: Theme.muted2)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if let range = dateRangeText {
                            Text(range)
                                .font(.system(size: 11))
                                .foregroundColor(Theme.muted2)
                        }
                        if let completed = completedText {
                            Text(completed)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Theme.primary)
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.muted2)
                }
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
    }

    private var dateRangeText: String? {
        let s = task.startDate ?? ""
        let e = task.endDate ?? ""
        if s.isEmpty && e.isEmpty { return nil }
        if !s.isEmpty && !e.isEmpty { return DateUtils.formatDateRange(s, e) }
        if !s.isEmpty { return DateUtils.dayLabel(s) }
        return DateUtils.dayLabel(e)
    }

    private var completedText: String? {
        guard task.done, let ms = task.completedAt else { return nil }
        return "完成于 \(DateUtils.timeLabel(ms))"
    }
}

// MARK: - 任务编辑

struct TaskEditorTarget: Identifiable {
    let projectId: String
    let taskId: String?
    var id: String { "\(projectId)-\(taskId ?? "new")" }
}

struct TaskEditorView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let projectId: String
    let taskId: String?

    @State private var loaded = false
    @State private var title = ""
    @State private var done = false
    @State private var hasDates = false
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var errorText: String = ""
    @State private var showDeleteConfirm = false

    private var isEditing: Bool { taskId != nil }
    private var original: ProjectTask? {
        guard let taskId = taskId else { return nil }
        return store.project(for: projectId)?.tasks.first { $0.id == taskId }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !errorText.isEmpty {
                        NoticeText(text: errorText, isError: true)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel("任务名称")
                        ShijiTextField(placeholder: "例如：整理访谈记录", text: $title)
                    }
                    .cardStyle(padding: 14)

                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $done) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("已完成")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.ink)
                                Text("勾选后会记下完成时间")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(Theme.muted)
                            }
                        }
                        .tint(Theme.primary)

                        Rectangle()
                            .fill(Theme.line)
                            .frame(height: 1)

                        Toggle(isOn: $hasDates.animation(.easeInOut(duration: 0.18))) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("安排起止日期")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.ink)
                                Text("可选，不设置则只有完成状态")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(Theme.muted)
                            }
                        }
                        .tint(Theme.primary)

                        if hasDates {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 5) {
                                    FieldLabel("开始")
                                    DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                                        .labelsHidden()
                                        .datePickerStyle(.compact)
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                VStack(alignment: .leading, spacing: 5) {
                                    FieldLabel("结束")
                                    DatePicker("结束日期", selection: $endDate, displayedComponents: .date)
                                        .labelsHidden()
                                        .datePickerStyle(.compact)
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.top, 2)
                        }
                    }
                    .cardStyle(padding: 14)

                    if isEditing {
                        Button {
                            showDeleteConfirm = true
                        } label: {
                            Label("删除任务", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(DangerButtonStyle())
                    }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 14)
                .padding(.bottom, 32)
            }
            .background(Theme.bg)
            .navigationTitle(isEditing ? "编辑任务" : "添加任务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Theme.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.primary)
                }
            }
        }
        .shijiTheme(store)
        .confirmationDialog(
            "删除这个任务？",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("删除任务", role: .destructive) { deleteTask() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复，项目的任务进度会随之变化。")
        }
        .onAppear { loadIfNeeded() }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let task = original else { return }
        title = task.title
        done = task.done
        let s = task.startDate ?? ""
        let e = task.endDate ?? ""
        if !s.isEmpty || !e.isEmpty {
            hasDates = true
            startDate = DateUtils.pickerDate(s.isEmpty ? e : s)
            endDate = DateUtils.pickerDate(e.isEmpty ? s : e)
        }
    }

    private func save() {
        let trimmed = title.trimmed
        guard !trimmed.isEmpty else {
            errorText = "请填写任务名称。"
            return
        }
        var startStr: String? = nil
        var endStr: String? = nil
        if hasDates {
            let s = DateUtils.dateStr(from: startDate)
            let e = DateUtils.dateStr(from: endDate)
            guard e >= s else {
                errorText = "结束日期不能早于开始日期。"
                return
            }
            startStr = s
            endStr = e
        }
        errorText = ""
        let now = DateUtils.nowMs()
        let task = ProjectTask(
            id: taskId ?? UUID().uuidString,
            title: trimmed,
            done: done,
            completedAt: done ? (original?.completedAt ?? now) : nil,
            startDate: startStr,
            endDate: endStr,
            createdAt: original?.createdAt ?? now
        )
        store.upsertTask(projectId: projectId, task: task)
        store.showToast(isEditing ? "任务已保存" : "任务已添加", kind: .success)
        dismiss()
    }

    private func deleteTask() {
        guard let taskId = taskId else { return }
        store.deleteTask(projectId: projectId, taskId: taskId)
        store.showToast("任务已删除", kind: .success)
        dismiss()
    }
}

// MARK: - 项目编辑

struct ProjectEditorView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let projectId: String?

    @State private var loaded = false
    @State private var name = ""
    @State private var summary = ""
    @State private var color = ShijiConst.projectColors[0]
    @State private var status = "active"
    @State private var budgetText = ""
    @State private var hasDates = false
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var errorText = ""

    private let palette: [(hex: String, name: String)] = [
        ("#146356", "松墨"),
        ("#D96A3B", "朱砂"),
        ("#3B6E9A", "黛蓝"),
        ("#6C8A5B", "苔绿"),
        ("#B4853E", "赭金"),
        ("#8C5B7A", "檀紫")
    ]

    private var isEditing: Bool { projectId != nil }
    private var original: Project? { store.project(for: projectId) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !errorText.isEmpty {
                        NoticeText(text: errorText, isError: true)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        FieldLabel("项目名称")
                        ShijiTextField(placeholder: "例如：秋日城市漫步", text: $name)
                        FieldLabel("一句话简介")
                        ShijiTextField(
                            placeholder: "这个项目想做成什么样子",
                            text: $summary,
                            autocapitalization: .never
                        )
                    }
                    .cardStyle(padding: 14)

                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel("项目状态")
                        HStack(spacing: 8) {
                            ForEach(ShijiConst.projectStatuses, id: \.self) { s in
                                ChipButton(
                                    title: ShijiConst.statusLabel(s),
                                    selected: status == s,
                                    dotColor: Theme.statusColors(s).fg
                                ) {
                                    status = s
                                }
                            }
                        }
                        Rectangle()
                            .fill(Theme.line)
                            .frame(height: 1)
                        FieldLabel("识别色")
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3),
                            spacing: 10
                        ) {
                            ForEach(palette, id: \.hex) { item in
                                Button {
                                    color = item.hex
                                } label: {
                                    HStack(spacing: 7) {
                                        Circle()
                                            .fill(Theme.projectColor(item.hex))
                                            .frame(width: 20, height: 20)
                                        Text(item.name)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundColor(color == item.hex ? Theme.ink : Theme.inkSoft)
                                        Spacer(minLength: 0)
                                        if color == item.hex {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 13))
                                                .foregroundColor(Theme.primary)
                                        }
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 9)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(color == item.hex ? Theme.primarySoft : Theme.bgSoft)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(color == item.hex ? Theme.primary.opacity(0.5) : Color.clear, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .cardStyle(padding: 14)

                    VStack(alignment: .leading, spacing: 12) {
                        FieldLabel("项目预算")
                        HStack(spacing: 8) {
                            Text("¥")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.muted)
                            TextField("0 表示不设预算", text: $budgetText)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.ink)
                                .textFieldStyle(.plain)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.bg))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
                        Text("只统计关联到本项目的支出。")
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.muted)

                        Rectangle()
                            .fill(Theme.line)
                            .frame(height: 1)

                        Toggle(isOn: $hasDates.animation(.easeInOut(duration: 0.18))) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("设置项目周期")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.ink)
                                Text("新任务会按项目周期自动排期")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(Theme.muted)
                            }
                        }
                        .tint(Theme.primary)

                        if hasDates {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 5) {
                                    FieldLabel("开始")
                                    DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                                        .labelsHidden()
                                        .datePickerStyle(.compact)
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                VStack(alignment: .leading, spacing: 5) {
                                    FieldLabel("结束")
                                    DatePicker("结束日期", selection: $endDate, displayedComponents: .date)
                                        .labelsHidden()
                                        .datePickerStyle(.compact)
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .cardStyle(padding: 14)
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 14)
                .padding(.bottom, 32)
            }
            .background(Theme.bg)
            .navigationTitle(isEditing ? "编辑项目" : "新建项目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Theme.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.primary)
                }
            }
        }
        .shijiTheme(store)
        .onAppear { loadIfNeeded() }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let project = original else { return }
        name = project.name
        summary = project.description
        color = ShijiConst.colorHex(project.color)
        status = ShijiConst.projectStatuses.contains(project.status) ? project.status : "active"
        budgetText = project.budget > 0 ? Self.budgetString(project.budget) : ""
        if !project.startDate.isEmpty || !project.endDate.isEmpty {
            hasDates = true
            startDate = DateUtils.pickerDate(project.startDate.isEmpty ? project.endDate : project.startDate)
            endDate = DateUtils.pickerDate(project.endDate.isEmpty ? project.startDate : project.endDate)
        }
    }

    private func save() {
        let trimmedName = name.trimmed
        guard !trimmedName.isEmpty else {
            errorText = "请填写项目名称。"
            return
        }
        let trimmedBudget = budgetText.trimmed.replacingOccurrences(of: ",", with: ".")
        var budget: Double = 0
        if !trimmedBudget.isEmpty {
            guard let value = Double(trimmedBudget), value >= 0, value.isFinite else {
                errorText = "预算请填写不小于 0 的数字。"
                return
            }
            budget = DateUtils.roundMoney(value)
        }
        var startStr = ""
        var endStr = ""
        if hasDates {
            let s = DateUtils.dateStr(from: startDate)
            let e = DateUtils.dateStr(from: endDate)
            guard e >= s else {
                errorText = "项目结束日期不能早于开始日期。"
                return
            }
            startStr = s
            endStr = e
        }
        errorText = ""
        let now = DateUtils.nowMs()
        let project = Project(
            id: projectId ?? UUID().uuidString,
            name: trimmedName,
            description: summary.trimmed,
            color: ShijiConst.colorHex(color),
            status: status,
            budget: budget,
            startDate: startStr,
            endDate: endStr,
            tasks: original?.tasks ?? [],
            createdAt: original?.createdAt ?? now
        )
        store.upsertProject(project)
        store.showToast(isEditing ? "项目已保存" : "项目已创建", kind: .success)
        dismiss()
    }

    private static func budgetString(_ value: Double) -> String {
        if value == value.rounded() { return String(format: "%.0f", value) }
        return String(format: "%.2f", value)
    }
}
