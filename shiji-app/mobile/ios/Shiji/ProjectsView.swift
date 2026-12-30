import SwiftUI
import UIKit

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
    @State private var locatingProject = false
    @State private var geocodingProject = false
    @State private var locationError: String?
    @State private var showNavigationOptions = false
    @State private var locationNameDraft = ""
    @FocusState private var locationNameFocused: Bool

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
                locationSection(project)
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

    // MARK: 项目位置

    @ViewBuilder
    private func locationSection(_ project: Project) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "项目位置")
            VStack(alignment: .leading, spacing: 12) {
                if let location = project.location {
                    locationContent(location, projectId: project.id)
                } else {
                    locationEmptyContent(projectId: project.id)
                }
                if let error = locationError {
                    NoticeText(text: error, isError: true)
                }
            }
            .cardStyle(padding: 14)
        }
    }

    @ViewBuilder
    private func locationEmptyContent(projectId: String) -> some View {
        Text("还没有记录位置。获取当前位置后可以编辑名称，并一键选择地图导航。")
            .font(.system(size: 12.5))
            .foregroundColor(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
        Button {
            locateProject(projectId: projectId)
        } label: {
            locationActionLabel(locatingProject ? "正在定位…" : "获取当前位置", symbol: "location.fill", spinning: locatingProject)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(locatingProject)
        .opacity(locatingProject ? 0.72 : 1)
    }

    private func locationContent(_ location: ProjectLocation, projectId: String) -> some View {
        let name = location.address.trimmed
        let time = ProjectGeo.timeText(capturedAt: location.capturedAt)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.primary)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.primarySoft))
                VStack(alignment: .leading, spacing: 3) {
                    Text(name.isEmpty ? "已记录位置" : name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(ProjectGeo.coordinateText(latitude: location.latitude, longitude: location.longitude))
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.inkSoft)
                    if !time.isEmpty {
                        Text("记录于 \(time)")
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.muted)
                    }
                }
                Spacer(minLength: 4)
            }

            VStack(alignment: .leading, spacing: 6) {
                FieldLabel("位置名称")
                TextField("", text: $locationNameDraft, prompt: Text("例如：项目现场").foregroundColor(Theme.muted2))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.done)
                    .focused($locationNameFocused)
                    .onSubmit { locationNameFocused = false }
                    .fieldStyle()
                    .onChange(of: locationNameDraft) { _ in
                        // 即时保存：每次改名都写回 store，清空即清除名称。
                        commitLocationName(projectId: projectId)
                    }
                Text(geocodingProject ? "正在识别地址…" : "导航时用作目的地名称；留空则显示为「项目位置」。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                locationNameFocused = false
                commitLocationName(projectId: projectId)
                showNavigationOptions = true
            } label: {
                locationActionLabel("选择导航", symbol: "arrow.triangle.turn.up.right.diamond.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(locatingProject)
            .opacity(locatingProject ? 0.72 : 1)

            HStack(spacing: 8) {
                Button {
                    locateProject(projectId: projectId)
                } label: {
                    locationActionLabel(locatingProject ? "正在定位…" : "重新定位", symbol: "location.fill", spinning: locatingProject)
                }
                .buttonStyle(TonalButtonStyle())
                .disabled(locatingProject)
                .opacity(locatingProject ? 0.72 : 1)

                Button {
                    clearProjectLocation(projectId: projectId)
                } label: {
                    locationActionLabel("清除", symbol: "trash")
                }
                .buttonStyle(DangerButtonStyle())
                .disabled(locatingProject)
                .opacity(locatingProject ? 0.72 : 1)
            }
        }
        .onAppear { syncLocationNameDraft(location) }
        .onChange(of: location) { newLocation in
            syncLocationNameDraft(newLocation)
        }
        .confirmationDialog(
            "选择导航",
            isPresented: $showNavigationOptions,
            titleVisibility: .visible
        ) {
            ForEach(MapProvider.allCases) { provider in
                Button(provider.title) {
                    locationNameFocused = false
                    commitLocationName(projectId: projectId)
                    if let latest = store.project(for: projectId)?.location {
                        ProjectGeo.openNavigation(provider: provider, location: latest)
                    }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将用记录的位置打开地图，规划驾车路线。")
        }
    }

    @ViewBuilder
    private func locationActionLabel(_ title: String, symbol: String, spinning: Bool = false) -> some View {
        HStack(spacing: 6) {
            if spinning {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.primaryInk)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
            }
            Text(title)
        }
    }

    /// 高精度取一次实时位置（15 秒超时）；成功后立即保存坐标，再异步用逆地理编码补全地址。
    private func locateProject(projectId: String) {
        guard !locatingProject else { return }
        locatingProject = true
        geocodingProject = false
        locationError = nil
        locationNameFocused = false
        Task { @MainActor in
            let provider = ProjectLocationProvider()
            let result = await provider.requestOnce(timeout: 15)
            switch result {
            case .failure(let failure):
                locatingProject = false
                locationError = ProjectGeo.Message.text(for: failure)
            case .success(let place):
                let coordinate = place.coordinate
                guard ProjectGeo.validCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude) else {
                    locatingProject = false
                    locationError = ProjectGeo.Message.failed
                    return
                }
                let location = ProjectLocation(
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude,
                    address: "",
                    capturedAt: DateUtils.nowMs()
                )
                store.updateProjectLocation(projectId: projectId, location: location)
                locatingProject = false
                locationError = nil
                store.showToast("当前位置已记录", kind: .success)

                // 逆地理编码只用于回填名称：失败 / 超时 / 为空都保留空名称，不影响已经保存的位置。
                geocodingProject = true
                let geocoder = ProjectReverseGeocoder()
                let address = (await geocoder.address(for: place, timeout: 8)).trimmed.truncated(120)
                geocodingProject = false
                guard !address.isEmpty,
                      let current = store.project(for: projectId)?.location,
                      abs(current.latitude - location.latitude) < 0.000_001,
                      abs(current.longitude - location.longitude) < 0.000_001,
                      current.address.trimmed.isEmpty
                else { return }
                // 用户已经自己命名了就保留用户的名称。
                var updated = current
                updated.address = address
                store.updateProjectLocation(projectId: projectId, location: updated)
            }
        }
    }

    private func clearProjectLocation(projectId: String) {
        locationNameFocused = false
        locationNameDraft = ""
        locationError = nil
        showNavigationOptions = false
        store.updateProjectLocation(projectId: projectId, location: nil)
        store.showToast("已清除项目位置", kind: .info)
    }

    /// 把位置名称草稿写回 store（即时保存）；空值即清除名称。
    private func commitLocationName(projectId: String) {
        guard let current = store.project(for: projectId)?.location else { return }
        let name = locationNameDraft.trimmed.truncated(120)
        guard name != current.address else { return }
        var updated = current
        updated.address = name
        store.updateProjectLocation(projectId: projectId, location: updated)
    }

    /// 位置变化（首次出现 / 重新定位 / 逆地理编码 / 同步更新）时同步名称草稿；正在输入时不打断光标与输入法。
    private func syncLocationNameDraft(_ location: ProjectLocation) {
        guard !locationNameFocused else { return }
        if locationNameDraft != location.address { locationNameDraft = location.address }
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
            HStack(alignment: .center, spacing: 8) {
                Text("甘特图")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundColor(Theme.ink)
                Text("\(DateUtils.dayLabel(schedule.start)) – \(DateUtils.dayLabel(schedule.end)) · \(schedule.dayCount) 天")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Button {
                    exportGantt(project)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("导出甘特图")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundColor(Theme.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule(style: .continuous).fill(Theme.primarySoft))
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel("导出甘特图")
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

    /// 把当前项目甘特图渲染成 PNG，写入临时目录后交给系统分享面板。
    private func exportGantt(_ project: Project) {
        let today = DateUtils.todayStr()
        guard GanttExportPlan(project: project, today: today) != nil else {
            store.showToast("项目还没有排期，先填写项目周期或任务日期", kind: .info)
            return
        }
        guard let image = GanttExporter.render(project: project, today: today),
              let data = image.pngData() else {
            store.showToast("甘特图导出失败，请稍后重试。", kind: .error)
            return
        }
        let name = GanttExporter.fileName(project: project, today: today)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            store.showToast("甘特图导出失败，请稍后重试。", kind: .error)
            return
        }
        SharePresenter.present(url: url)
        store.showToast("项目甘特图已导出（PNG）", kind: .success)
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
                            .foregroundColor(Theme.primaryInk)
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
                                Text("开启后按起止日期进入总览与日历，关闭则不进入日程")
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
        if let task = original {
            title = task.title
            done = task.done
            let s = task.startDate ?? ""
            let e = task.endDate ?? ""
            if !s.isEmpty || !e.isEmpty {
                hasDates = true
                startDate = DateUtils.pickerDate(s.isEmpty ? e : s)
                endDate = DateUtils.pickerDate(e.isEmpty ? s : e)
            }
            return
        }
        // 新建任务默认排期：接在项目里最后一个已排期任务之后，保存后直接出现在总览与日历。
        guard taskId == nil, let project = store.project(for: projectId) else { return }
        let range = Metrics.nextTaskRange(project: project)
        hasDates = true
        startDate = DateUtils.pickerDate(range.start)
        endDate = DateUtils.pickerDate(range.end)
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
        ("#4a7663", "清岚"),
        ("#a86045", "陶土"),
        ("#4a7288", "雾蓝"),
        ("#4b7f62", "苔绿"),
        ("#8a6e3a", "赭金"),
        ("#776a96", "檀紫")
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
            createdAt: original?.createdAt ?? now,
            location: original?.location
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


// MARK: - 甘特图 PNG 导出

/// 导出用任务行：保留项目全部可排期任务（界面只画前 24 条，导出不截断到 24）。
private struct GanttExportTask {
    let id: String
    let title: String
    let startIndex: Int
    let endIndex: Int
    let done: Bool
    let overdue: Bool
    let startDate: String
    let endDate: String
}

/// 导出排期计划：与 GanttSchedule 相同的日期窗口（最多 180 天），但任务行不设 24 条上限，
/// 并额外保留逾期状态、项目周期日期与完成度。
private struct GanttExportPlan {
    let start: String
    let end: String
    let dayCount: Int
    let byDay: Bool
    let todayIndex: Int?
    let projectStart: Int
    let projectEnd: Int
    let projectStartDate: String
    let projectEndDate: String
    let tasks: [GanttExportTask]
    let skippedTaskCount: Int
    let doneCount: Int
    let totalTaskCount: Int
    let progress: Double
    let status: String

    init?(project: Project, today: String) {
        var dates: [String] = []
        if DateUtils.isDateStr(project.startDate) { dates.append(project.startDate) }
        if DateUtils.isDateStr(project.endDate) { dates.append(project.endDate) }
        for task in project.tasks {
            if let s = task.startDate, DateUtils.isDateStr(s) { dates.append(s) }
            if let e = task.endDate, DateUtils.isDateStr(e) { dates.append(e) }
        }
        // 项目周期与任务日期都为空时视为没有排期（与 GanttSchedule 一致）。
        guard !dates.isEmpty else { return nil }
        // 与网页导出一致：时间轴包含今天，并按天/按周留出边距与最小跨度。
        if DateUtils.isDateStr(today) { dates.append(today) }
        guard let rawMin = dates.min(), let rawMax = dates.max(),
              let rawSpan = DateUtils.diffDays(rawMin, rawMax), rawSpan >= 0 else { return nil }
        let rawDays = rawSpan + 1
        let useDay = rawDays <= 46
        let pad = useDay ? 3 : 7
        let minSpan = useDay ? 28 : 49
        let minDate = DateUtils.addDays(rawMin, -pad)
        var paddedEnd = DateUtils.addDays(rawMax, pad)
        let paddedSpan = (DateUtils.diffDays(minDate, paddedEnd) ?? 0) + 1
        if paddedSpan < minSpan { paddedEnd = DateUtils.addDays(minDate, minSpan - 1) }
        let totalSpan = DateUtils.diffDays(minDate, paddedEnd) ?? 0
        let cappedSpan = min(max(0, totalSpan), 179)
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

        var items: [(index: Int, task: GanttExportTask)] = []
        var skipped = 0
        for (index, task) in project.tasks.enumerated() {
            let s = offset(task.startDate)
            let e = offset(task.endDate)
            if s == nil && e == nil {
                skipped += 1
                continue
            }
            var a = s ?? e ?? 0
            var b = e ?? s ?? 0
            if b < a { swap(&a, &b) }
            let validStart = task.startDate.flatMap { DateUtils.isDateStr($0) ? $0 : nil }
            let validEnd = task.endDate.flatMap { DateUtils.isDateStr($0) ? $0 : nil }
            let startDate = validStart ?? validEnd ?? minDate
            let endDate = validEnd ?? validStart ?? minDate
            let overdue = !task.done && endDate < today
            items.append((
                index: index,
                task: GanttExportTask(
                    id: task.id,
                    title: task.title,
                    startIndex: a,
                    endIndex: b,
                    done: task.done,
                    overdue: overdue,
                    startDate: startDate,
                    endDate: endDate
                )
            ))
        }
        items.sort { lhs, rhs in
            if lhs.task.startIndex != rhs.task.startIndex { return lhs.task.startIndex < rhs.task.startIndex }
            if lhs.task.endIndex != rhs.task.endIndex { return lhs.task.endIndex < rhs.task.endIndex }
            return lhs.index < rhs.index
        }
        let maxRows = GanttExporter.maxTaskRows
        let visible = items.prefix(maxRows).map { $0.task }
        let truncated = items.count - visible.count

        self.start = minDate
        self.end = finalEnd
        self.dayCount = count
        self.byDay = useDay
        self.todayIndex = offset(today)
        self.projectStart = projStart
        self.projectEnd = projEnd
        self.projectStartDate = DateUtils.isDateStr(project.startDate) ? project.startDate : rawMin
        self.projectEndDate = DateUtils.isDateStr(project.endDate) ? project.endDate : rawMax
        self.tasks = Array(visible)
        self.skippedTaskCount = skipped + truncated
        self.doneCount = project.tasks.filter { $0.done }.count
        self.totalTaskCount = project.tasks.count
        self.progress = Metrics.projectProgress(project)
        self.status = ShijiConst.statusLabel(project.status)
    }
}

/// CoreGraphics 绘制整张甘特图 PNG：宽 1400pt、2x 输出（2800px 宽），
/// 任务多时高度自动增长，最多 172 行（约 8000pt 以内），超出部分在图例说明。
private enum GanttExporter {
    static let maxTaskRows = 172
    static let canvasWidth: CGFloat = 1400

    private enum P {
        // 导出的 PNG 固定用浅色「清岚」配色，与 Theme 浅色 token 对齐。
        static let bg = UIColor(hex: 0xF6F9F7)
        static let card = UIColor(hex: 0xFFFFFF)
        static let ink = UIColor(hex: 0x25322C)
        static let inkSoft = UIColor(hex: 0x4B5B54)
        static let muted = UIColor(hex: 0x5E6F67)
        static let muted2 = UIColor(hex: 0x8C9C94)
        static let accent = UIColor(hex: 0xA86045)
        static let primary = UIColor(hex: 0x4A7663)
        static let chartBg = UIColor(hex: 0xFBFCFB)
        static let headBg = UIColor(hex: 0xEBF1EE)
    }

    static func fileName(project: Project, today: String) -> String {
        let safe = sanitize(project.name)
        let base = safe.isEmpty ? "项目" : safe
        return "甘特图_\(base)_\(today).png"
    }

    private static func sanitize(_ raw: String) -> String {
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
        let trimmed = out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return String(trimmed.prefix(48))
    }

    static func render(project: Project, today: String) -> UIImage? {
        guard let plan = GanttExportPlan(project: project, today: today) else { return nil }
        let color = projectUIColor(project.color)
        let width = canvasWidth
        let margin: CGFloat = 40
        let cardX = margin
        let cardY = margin
        let cardW = width - margin * 2
        let cardPad: CGFloat = 30
        let innerX = cardX + cardPad
        let innerW = cardW - cardPad * 2
        let innerTop = cardY + cardPad
        let labelW: CGFloat = 340
        let timelineX = innerX + labelW
        let timelineW = innerW - labelW
        let dayCount = max(1, plan.dayCount)
        let byDay = plan.byDay
        let dayWidth = timelineW / CGFloat(dayCount)
        let headH: CGFloat = 66
        let projectRowH: CGFloat = 68
        let rowH: CGFloat = 44
        let emptyH: CGFloat = 46
        let chartY = innerTop + 126
        let tasks = plan.tasks
        let chartBodyH = projectRowH + (tasks.isEmpty ? emptyH : CGFloat(tasks.count) * rowH)
        let chartH = headH + chartBodyH
        let bodyTop = chartY + headH
        let bodyBottom = chartY + chartH
        let footerBaseline = bodyBottom + 40
        let cardBottom = footerBaseline + 20
        let height = cardBottom + margin
        let cardH = cardBottom - cardY

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext

            // 纸色背景 + 两处柔光
            cg.setFillColor(P.bg.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: width, height: height))
            drawGlow(cg, center: CGPoint(x: width - 90, y: 60), radius: 560, color: color.withAlphaComponent(0.10))
            drawGlow(cg, center: CGPoint(x: 90, y: height - 80), radius: 620, color: P.primary.withAlphaComponent(0.07))

            // 卡片
            let cardRect = CGRect(x: cardX, y: cardY, width: cardW, height: cardH)
            let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 18)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 14), blur: 38, color: P.ink.withAlphaComponent(0.14).cgColor)
            cg.setFillColor(P.card.cgColor)
            cg.addPath(cardPath.cgPath)
            cg.fillPath()
            cg.restoreGState()

            // 顶部品牌
            let logoRect = CGRect(x: innerX, y: innerTop, width: 26, height: 26)
            fillRounded(cg, rect: logoRect, radius: 8, color: P.primary)
            let clockRect = CGRect(x: logoRect.minX + 5.5, y: logoRect.minY + 5.5, width: 15, height: 15)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.92).cgColor)
            cg.setLineWidth(1.8)
            cg.addPath(UIBezierPath(ovalIn: clockRect).cgPath)
            cg.strokePath()
            cg.setLineCap(.round)
            cg.move(to: CGPoint(x: logoRect.midX, y: logoRect.midY - 4.5))
            cg.addLine(to: CGPoint(x: logoRect.midX, y: logoRect.midY))
            cg.addLine(to: CGPoint(x: logoRect.midX + 3.5, y: logoRect.midY + 2))
            cg.strokePath()
            cg.setLineCap(.butt)
            fillCircle(cg, center: CGPoint(x: logoRect.maxX - 3, y: logoRect.maxY - 3), radius: 3, color: P.accent)

            let brandFont = UIFont.systemFont(ofSize: 14.5, weight: .bold)
            drawText("时迹", x: innerX + 36, baseline: innerTop + 18, font: brandFont, color: P.ink)
            let brandW = textWidth("时迹", font: brandFont)
            drawText(" · 项目甘特图", x: innerX + 36 + brandW, baseline: innerTop + 18,
                     font: UIFont.systemFont(ofSize: 11.5, weight: .medium), color: P.muted)
            drawText("导出日期 \(today)", x: innerX + innerW, baseline: innerTop + 18,
                     font: UIFont.systemFont(ofSize: 10.5, weight: .medium), color: P.muted2, alignment: .right)

            // 项目标题
            let titleY = innerTop + 42
            fillRounded(cg, rect: CGRect(x: innerX, y: titleY + 3, width: 5, height: 28), radius: 2.5, color: color)
            drawText(project.name.isEmpty ? "未命名项目" : project.name,
                     x: innerX + 16, baseline: titleY + 26,
                     font: UIFont.systemFont(ofSize: 30, weight: .bold), color: P.ink, maxWidth: innerW - 16)

            // 状态 + 项目周期 + 任务统计
            let metaTop = innerTop + 88
            let metaBaseline = metaTop + 15
            let pillColors = statusPalette(project.status)
            let statusFont = UIFont.systemFont(ofSize: 11, weight: .medium)
            let statusW = textWidth(plan.status, font: statusFont)
            let pillW = 12 + 6 + 6 + statusW + 12
            fillRounded(cg, rect: CGRect(x: innerX, y: metaTop, width: pillW, height: 22), radius: 11, color: pillColors.bg)
            fillCircle(cg, center: CGPoint(x: innerX + 15, y: metaTop + 11), radius: 3, color: color)
            drawText(plan.status, x: innerX + 24, baseline: metaBaseline, font: statusFont, color: pillColors.fg)

            let metaX = innerX + pillW + 14
            let rangeFont = UIFont.systemFont(ofSize: 11.5, weight: .medium)
            let rangeText = "项目周期 \(plan.projectStartDate) 至 \(plan.projectEndDate)"
            drawText(rangeText, x: metaX, baseline: metaBaseline, font: rangeFont, color: P.inkSoft, maxWidth: 360)
            let rangeW = min(textWidth(rangeText, font: rangeFont), 360)
            let taskInfo = "任务 \(plan.doneCount)/\(plan.totalTaskCount) · 完成 \(Int((plan.progress * 100).rounded()))%"
            drawText(taskInfo, x: metaX + rangeW + 14, baseline: metaBaseline,
                     font: UIFont.systemFont(ofSize: 11, weight: .medium), color: P.muted, maxWidth: 220)

            // 图例（右对齐）
            let legendItems: [(String, Int)] = [("项目周期", 0), ("任务", 1), ("已完成", 2), ("今天", 3)]
            let legendFont = UIFont.systemFont(ofSize: 10.5, weight: .medium)
            var legendW: CGFloat = 0
            for item in legendItems { legendW += 19 + textWidth(item.0, font: legendFont) }
            legendW += CGFloat(legendItems.count - 1) * 16
            var lx = innerX + innerW - legendW
            for (label, kind) in legendItems {
                let swatch = CGRect(x: lx, y: metaTop + 8, width: 14, height: 9)
                switch kind {
                case 0:
                    let path = UIBezierPath(roundedRect: swatch, cornerRadius: 3)
                    fillPath(cg, path: path, color: mix(P.card, color, 0.14))
                    cg.setStrokeColor(color.withAlphaComponent(0.38).cgColor)
                    cg.setLineWidth(1)
                    cg.addPath(path.cgPath)
                    cg.strokePath()
                case 1:
                    fillRounded(cg, rect: swatch, radius: 3, color: color)
                case 2:
                    let path = UIBezierPath(roundedRect: swatch, cornerRadius: 3)
                    fillPath(cg, path: path, color: mix(P.card, color, 0.26))
                    cg.setStrokeColor(color.withAlphaComponent(0.5).cgColor)
                    cg.setLineWidth(1)
                    cg.addPath(path.cgPath)
                    cg.strokePath()
                default:
                    cg.setStrokeColor(P.accent.cgColor)
                    cg.setLineWidth(2.2)
                    cg.setLineCap(.round)
                    cg.move(to: CGPoint(x: lx + 7, y: metaTop + 7))
                    cg.addLine(to: CGPoint(x: lx + 7, y: metaTop + 18))
                    cg.strokePath()
                    cg.setLineCap(.butt)
                    fillCircle(cg, center: CGPoint(x: lx + 7, y: metaTop + 7), radius: 2.6, color: P.accent)
                }
                drawText(label, x: lx + 19, baseline: metaBaseline, font: legendFont, color: P.muted)
                lx += 19 + textWidth(label, font: legendFont) + 16
            }

            // 图表外框
            let chartRect = CGRect(x: innerX, y: chartY, width: innerW, height: chartH)
            let chartPath = UIBezierPath(roundedRect: chartRect, cornerRadius: 12)
            cg.saveGState()
            cg.addPath(chartPath.cgPath)
            cg.clip()
            cg.setFillColor(P.chartBg.cgColor)
            cg.fill(chartRect)
            cg.setFillColor(P.headBg.cgColor)
            cg.fill(CGRect(x: innerX, y: chartY, width: innerW, height: headH))

            // 周末淡色列
            for i in 0..<dayCount {
                let date = DateUtils.addDays(plan.start, i)
                let wd = DateUtils.dayOfWeek(date)
                guard wd == 5 || wd == 6 else { continue }
                let x = timelineX + CGFloat(i) * dayWidth
                cg.setFillColor(P.ink.withAlphaComponent(byDay ? 0.028 : 0.024).cgColor)
                cg.fill(CGRect(x: x, y: bodyTop, width: dayWidth, height: chartBodyH))
            }

            // 网格：时间轴左边界、表头下边界、天/周竖线
            cg.setStrokeColor(P.ink.withAlphaComponent(0.10).cgColor)
            cg.setLineWidth(1)
            cg.move(to: CGPoint(x: timelineX, y: chartY))
            cg.addLine(to: CGPoint(x: timelineX, y: bodyBottom))
            cg.strokePath()
            cg.move(to: CGPoint(x: innerX, y: bodyTop))
            cg.addLine(to: CGPoint(x: innerX + innerW, y: bodyTop))
            cg.strokePath()
            if byDay {
                for i in 1..<max(1, dayCount) {
                    let x = timelineX + CGFloat(i) * dayWidth
                    cg.setStrokeColor(P.ink.withAlphaComponent(0.05).cgColor)
                    cg.move(to: CGPoint(x: x, y: bodyTop))
                    cg.addLine(to: CGPoint(x: x, y: bodyBottom))
                    cg.strokePath()
                }
            } else {
                var weekMark = 7
                while weekMark < dayCount {
                    let x = timelineX + CGFloat(weekMark) * dayWidth
                    cg.setStrokeColor(P.ink.withAlphaComponent(0.07).cgColor)
                    cg.move(to: CGPoint(x: x, y: chartY))
                    cg.addLine(to: CGPoint(x: x, y: bodyBottom))
                    cg.strokePath()
                    weekMark += 7
                }
            }

            // 月份表头 + 月分隔线
            var monthStart = 0
            while monthStart < dayCount {
                let monthDate = DateUtils.addDays(plan.start, monthStart)
                let key = DateUtils.monthKey(monthDate)
                var next = monthStart + 1
                while next < dayCount && DateUtils.monthKey(DateUtils.addDays(plan.start, next)) == key {
                    next += 1
                }
                let x = timelineX + CGFloat(monthStart) * dayWidth
                let w = CGFloat(next - monthStart) * dayWidth
                if monthStart > 0 {
                    cg.setStrokeColor(P.ink.withAlphaComponent(0.12).cgColor)
                    cg.setLineWidth(1)
                    cg.move(to: CGPoint(x: x, y: chartY))
                    cg.addLine(to: CGPoint(x: x, y: bodyBottom))
                    cg.strokePath()
                }
                if w >= 42 {
                    let parts = key.split(separator: "-")
                    let monthLabel = parts.count == 2 ? "\(Int(parts[1]) ?? 0)月" : key
                    drawText(monthLabel, x: x + 8, baseline: chartY + 20,
                             font: UIFont.systemFont(ofSize: 12, weight: .semibold), color: P.inkSoft, maxWidth: w - 12)
                }
                monthStart = next
            }

            // 表头左侧
            drawText("项目 / 任务", x: innerX + 18, baseline: chartY + 28,
                     font: UIFont.systemFont(ofSize: 14, weight: .bold), color: P.inkSoft)
            let sub = "1 个项目 · \(plan.tasks.count) 项已排期" + (plan.skippedTaskCount > 0 ? " · \(plan.skippedTaskCount) 项未排期" : "")
            drawText(sub, x: innerX + 18, baseline: chartY + 49,
                     font: UIFont.systemFont(ofSize: 11, weight: .medium), color: P.muted, maxWidth: labelW - 26)

            // 日期表头
            if byDay {
                for i in 0..<dayCount {
                    let date = DateUtils.addDays(plan.start, i)
                    let wd = DateUtils.dayOfWeek(date)
                    let weekend = wd == 5 || wd == 6
                    let centerX = timelineX + (CGFloat(i) + 0.5) * dayWidth
                    drawText(DateUtils.weekdayNarrow(wd), x: centerX, baseline: chartY + 38,
                             font: UIFont.systemFont(ofSize: 10, weight: .medium),
                             color: weekend ? P.accent.withAlphaComponent(0.75) : P.muted2, alignment: .center)
                    let dayNum = dateParts(date).d
                    if let ti = plan.todayIndex, ti == i {
                        fillCircle(cg, center: CGPoint(x: centerX, y: chartY + 52), radius: 11, color: P.accent)
                        drawText("\(dayNum)", x: centerX, baseline: chartY + 56.5,
                                 font: UIFont.systemFont(ofSize: 11.5, weight: .bold), color: .white, alignment: .center)
                    } else {
                        drawText("\(dayNum)", x: centerX, baseline: chartY + 56.5,
                                 font: UIFont.systemFont(ofSize: 11.5, weight: .semibold),
                                 color: weekend ? P.accent.withAlphaComponent(0.8) : P.muted2, alignment: .center)
                    }
                }
            } else {
                var weekStart = 0
                while weekStart < dayCount {
                    let weekLen = min(7, dayCount - weekStart)
                    let x = timelineX + CGFloat(weekStart) * dayWidth
                    let w = CGFloat(weekLen) * dayWidth
                    let sDate = DateUtils.addDays(plan.start, weekStart)
                    let eDate = DateUtils.addDays(plan.start, weekStart + weekLen - 1)
                    let sp = dateParts(sDate)
                    let ep = dateParts(eDate)
                    let label = (weekLen >= 7 && w >= 66) ? "\(sp.m)/\(sp.d)–\(ep.m)/\(ep.d)" : "\(sp.m)/\(sp.d)"
                    if w >= 30 {
                        drawText(label, x: x + w / 2, baseline: chartY + 46,
                                 font: UIFont.systemFont(ofSize: 10, weight: .medium), color: P.muted,
                                 alignment: .center, maxWidth: w - 6)
                    }
                    weekStart += 7
                }
                if let ti = plan.todayIndex {
                    let x = timelineX + (CGFloat(ti) + 0.5) * dayWidth
                    fillCircle(cg, center: CGPoint(x: x, y: chartY + 56), radius: 4.5, color: P.accent)
                    cg.setStrokeColor(P.headBg.cgColor)
                    cg.setLineWidth(1.6)
                    cg.addPath(UIBezierPath(ovalIn: CGRect(x: x - 4.5, y: chartY + 56 - 4.5, width: 9, height: 9)).cgPath)
                    cg.strokePath()
                }
            }

            // 左侧树线
            let treeX = innerX + 18
            let textX = innerX + 36
            let textMaxW = labelW - 36 - 12
            cg.setStrokeColor(P.ink.withAlphaComponent(0.16).cgColor)
            cg.setLineWidth(1.2)
            cg.move(to: CGPoint(x: treeX, y: bodyTop + 30))
            cg.addLine(to: CGPoint(x: treeX, y: bodyBottom - (tasks.isEmpty ? 14 : 18)))
            cg.strokePath()

            // 项目行
            let rowY = bodyTop
            fillGradient(cg, rect: CGRect(x: innerX, y: rowY, width: innerW, height: projectRowH),
                         colors: [color.withAlphaComponent(0.11), color.withAlphaComponent(0.015)],
                         start: CGPoint(x: innerX, y: rowY),
                         end: CGPoint(x: innerX + innerW, y: rowY))
            fillCircle(cg, center: CGPoint(x: treeX, y: rowY + 34), radius: 8, color: mix(P.card, color, 0.16))
            fillCircle(cg, center: CGPoint(x: treeX, y: rowY + 34), radius: 4.5, color: color)
            fillRounded(cg, rect: CGRect(x: textX, y: rowY + 15, width: 4, height: 20), radius: 2, color: color)
            drawText(project.name.isEmpty ? "未命名项目" : project.name, x: textX + 10, baseline: rowY + 30,
                     font: UIFont.systemFont(ofSize: 15.5, weight: .bold), color: P.ink, maxWidth: textMaxW - 10)
            drawText("\(plan.status) · 项目周期 \(plan.projectStartDate) 至 \(plan.projectEndDate)",
                     x: textX, baseline: rowY + 47,
                     font: UIFont.systemFont(ofSize: 10.5, weight: .medium), color: P.muted, maxWidth: textMaxW)
            let pct = Int((plan.progress * 100).rounded())
            drawText("任务 \(plan.doneCount)/\(plan.totalTaskCount) · 完成 \(pct)%",
                     x: textX, baseline: rowY + 62,
                     font: UIFont.systemFont(ofSize: 10, weight: .medium), color: P.muted2, maxWidth: textMaxW)

            let pBarY = rowY + (projectRowH - 26) / 2
            let pBarX = timelineX + CGFloat(plan.projectStart) * dayWidth + 2
            let pBarW = max(8, CGFloat(plan.projectEnd - plan.projectStart + 1) * dayWidth - 4)
            let pBarRect = CGRect(x: pBarX, y: pBarY, width: pBarW, height: 26)
            let pBarPath = UIBezierPath(roundedRect: pBarRect, cornerRadius: 9)
            fillPath(cg, path: pBarPath, color: mix(P.card, color, 0.14))
            cg.setStrokeColor(color.withAlphaComponent(0.38).cgColor)
            cg.setLineWidth(1.2)
            cg.addPath(pBarPath.cgPath)
            cg.strokePath()
            let prog = max(0, min(1, plan.progress))
            if prog > 0 {
                let pw = min(pBarW, max(4, pBarW * prog))
                cg.saveGState()
                cg.addPath(pBarPath.cgPath)
                cg.clip()
                fillGradient(cg, rect: CGRect(x: pBarX, y: pBarY, width: pw, height: 26),
                             colors: [mix(color, .white, 0.18), color],
                             start: CGPoint(x: pBarX, y: pBarY),
                             end: CGPoint(x: pBarX + pBarW, y: pBarY + 26))
                cg.restoreGState()
            }

            // 任务行
            let firstTaskY = bodyTop + projectRowH
            if tasks.isEmpty {
                drawText("暂无已排期任务", x: textX, baseline: firstTaskY + 28,
                         font: UIFont.systemFont(ofSize: 11.5, weight: .medium), color: P.muted, maxWidth: textMaxW)
                drawText("在项目任务中设置起止日期后重新导出", x: timelineX + 18, baseline: firstTaskY + 28,
                         font: UIFont.systemFont(ofSize: 11, weight: .medium), color: P.muted2, maxWidth: timelineW - 36)
            } else {
                for (index, task) in tasks.enumerated() {
                    let y = firstTaskY + CGFloat(index) * rowH
                    let centerY = y + rowH / 2

                    // 任务状态圆点 / 对勾
                    let circleCenter = CGPoint(x: treeX, y: centerY)
                    if task.done {
                        fillCircle(cg, center: circleCenter, radius: 5.5, color: color)
                        cg.setStrokeColor(UIColor.white.cgColor)
                        cg.setLineWidth(1.6)
                        cg.setLineCap(.round)
                        cg.move(to: CGPoint(x: circleCenter.x - 2.8, y: circleCenter.y + 0.2))
                        cg.addLine(to: CGPoint(x: circleCenter.x - 0.8, y: circleCenter.y + 2.6))
                        cg.addLine(to: CGPoint(x: circleCenter.x + 3.2, y: circleCenter.y - 2.4))
                        cg.strokePath()
                        cg.setLineCap(.butt)
                    } else {
                        fillCircle(cg, center: circleCenter, radius: 5.5, color: P.chartBg)
                        cg.setStrokeColor(color.withAlphaComponent(0.5).cgColor)
                        cg.setLineWidth(1.4)
                        cg.addPath(UIBezierPath(ovalIn: CGRect(x: circleCenter.x - 5.5, y: circleCenter.y - 5.5, width: 11, height: 11)).cgPath)
                        cg.strokePath()
                    }

                    // 任务名（已完成加删除线）
                    let titleFont = UIFont.systemFont(ofSize: 12.5, weight: .medium)
                    let titleText = drawText(task.title, x: textX, baseline: y + 18,
                                             font: titleFont, color: task.done ? P.muted2 : P.inkSoft, maxWidth: textMaxW)
                    if task.done {
                        let tw = textWidth(titleText, font: titleFont)
                        cg.setStrokeColor(P.muted2.withAlphaComponent(0.8).cgColor)
                        cg.setLineWidth(1)
                        cg.move(to: CGPoint(x: textX, y: y + 18 - 4.5))
                        cg.addLine(to: CGPoint(x: textX + tw, y: y + 18 - 4.5))
                        cg.strokePath()
                    }
                    var meta = "\(task.startDate) 至 \(task.endDate)"
                    if task.done {
                        meta += " · 已完成"
                    } else if task.overdue {
                        meta += " · 已逾期"
                    }
                    drawText(meta, x: textX, baseline: y + 34,
                             font: UIFont.systemFont(ofSize: 10, weight: .medium),
                             color: task.overdue ? P.accent : P.muted2, maxWidth: textMaxW)

                    // 任务条
                    let barY = y + (rowH - 14) / 2
                    let barX = timelineX + CGFloat(task.startIndex) * dayWidth + 2
                    let barW = max(8, CGFloat(task.endIndex - task.startIndex + 1) * dayWidth - 4)
                    let barRect = CGRect(x: barX, y: barY, width: barW, height: 14)
                    let barPath = UIBezierPath(roundedRect: barRect, cornerRadius: 5.5)
                    if task.done {
                        fillPath(cg, path: barPath, color: mix(P.chartBg, color, 0.24))
                        cg.setStrokeColor(color.withAlphaComponent(0.5).cgColor)
                        cg.setLineWidth(1)
                        cg.addPath(barPath.cgPath)
                        cg.strokePath()
                        if barW >= 18 {
                            cg.setStrokeColor(P.inkSoft.withAlphaComponent(0.75).cgColor)
                            cg.setLineWidth(1.4)
                            cg.setLineCap(.round)
                            cg.move(to: CGPoint(x: barX + barW / 2 - 3.5, y: barY + 7))
                            cg.addLine(to: CGPoint(x: barX + barW / 2 - 1, y: barY + 9.5))
                            cg.addLine(to: CGPoint(x: barX + barW / 2 + 3.5, y: barY + 4.5))
                            cg.strokePath()
                            cg.setLineCap(.butt)
                        }
                    } else {
                        cg.saveGState()
                        cg.setShadow(offset: CGSize(width: 0, height: 3), blur: 8, color: color.withAlphaComponent(0.22).cgColor)
                        cg.setFillColor(color.cgColor)
                        cg.addPath(barPath.cgPath)
                        cg.fillPath()
                        cg.restoreGState()
                        fillGradient(cg, path: barPath,
                                     colors: [mix(color, .white, 0.22), color],
                                     start: CGPoint(x: barX, y: barY),
                                     end: CGPoint(x: barX + barW, y: barY + 14))
                        if task.overdue {
                            fillCircle(cg, center: CGPoint(x: barX + barW - 2, y: barY + 2), radius: 3.6, color: P.accent)
                            cg.setStrokeColor(P.chartBg.cgColor)
                            cg.setLineWidth(1.8)
                            cg.addPath(UIBezierPath(ovalIn: CGRect(x: barX + barW - 5.6, y: barY - 1.6, width: 7.2, height: 7.2)).cgPath)
                            cg.strokePath()
                        }
                    }
                }
            }

            // 行分隔线
            cg.setStrokeColor(P.ink.withAlphaComponent(0.10).cgColor)
            cg.setLineWidth(1)
            cg.move(to: CGPoint(x: innerX, y: bodyTop + projectRowH))
            cg.addLine(to: CGPoint(x: innerX + innerW, y: bodyTop + projectRowH))
            cg.strokePath()
            if tasks.count > 1 {
                for i in 0..<(tasks.count - 1) {
                    let y = firstTaskY + CGFloat(i + 1) * rowH
                    cg.setStrokeColor(P.ink.withAlphaComponent(0.055).cgColor)
                    cg.move(to: CGPoint(x: innerX, y: y))
                    cg.addLine(to: CGPoint(x: innerX + innerW, y: y))
                    cg.strokePath()
                }
            }

            // 今天竖线（身体区域）
            if let ti = plan.todayIndex {
                let todayX = timelineX + (CGFloat(ti) + 0.5) * dayWidth
                cg.setFillColor(P.accent.withAlphaComponent(0.10).cgColor)
                cg.fill(CGRect(x: todayX - 3, y: bodyTop, width: 6, height: chartBodyH))
                cg.setStrokeColor(P.accent.cgColor)
                cg.setLineWidth(2)
                cg.move(to: CGPoint(x: todayX, y: bodyTop))
                cg.addLine(to: CGPoint(x: todayX, y: bodyBottom))
                cg.strokePath()
            }
            cg.restoreGState()

            // 图表描边
            cg.setStrokeColor(P.ink.withAlphaComponent(0.10).cgColor)
            cg.setLineWidth(1.2)
            cg.addPath(chartPath.cgPath)
            cg.strokePath()

            // 今天标签（图表下方）
            if let ti = plan.todayIndex {
                let todayX = timelineX + (CGFloat(ti) + 0.5) * dayWidth
                let pillW: CGFloat = 38
                let pillH: CGFloat = 17
                let px = min(max(todayX - pillW / 2, innerX), innerX + innerW - pillW)
                fillRounded(cg, rect: CGRect(x: px, y: bodyBottom + 6, width: pillW, height: pillH),
                            radius: pillH / 2, color: P.accent)
                drawText("今天", x: px + pillW / 2, baseline: bodyBottom + 18,
                         font: UIFont.systemFont(ofSize: 9.5, weight: .bold), color: .white, alignment: .center)
            }

            // 页脚
            let footerFont = UIFont.systemFont(ofSize: 10.5, weight: .medium)
            let infoCenter = CGPoint(x: innerX + 6, y: footerBaseline - 4)
            cg.setStrokeColor(P.muted2.withAlphaComponent(0.8).cgColor)
            cg.setLineWidth(1)
            cg.addPath(UIBezierPath(ovalIn: CGRect(x: infoCenter.x - 6, y: infoCenter.y - 6, width: 12, height: 12)).cgPath)
            cg.strokePath()
            drawText("i", x: infoCenter.x, baseline: infoCenter.y + 3,
                     font: UIFont.systemFont(ofSize: 8.5, weight: .bold), color: P.muted2, alignment: .center)
            var footerLeft = "时间轴 \(plan.start) 至 \(plan.end) · \(byDay ? "按天" : "按周")"
            if plan.skippedTaskCount > 0 {
                footerLeft += " · 另有 \(plan.skippedTaskCount) 项任务未画出"
            }
            drawText(footerLeft, x: innerX + 18, baseline: footerBaseline,
                     font: footerFont, color: P.muted2, maxWidth: innerW - 240)
            drawText("由 时迹 导出 · \(today)", x: innerX + innerW, baseline: footerBaseline,
                     font: footerFont, color: P.muted2, alignment: .right)
        }
    }

    // MARK: 颜色与状态

    private static func projectUIColor(_ raw: String) -> UIColor {
        let hex = raw.trimmed
        if ShijiConst.isHexColor(hex) { return UIColor(hexString: hex) }
        return UIColor(hex: 0x4A7663)
    }

    private static func statusPalette(_ status: String) -> (fg: UIColor, bg: UIColor) {
        switch status {
        case "active":
            return (UIColor(hex: 0x4A7663), UIColor(hex: 0xE4EFE9))
        case "paused":
            return (UIColor(hex: 0x8A6E3A), UIColor(hex: 0xF4EEE1))
        case "done":
            return (UIColor(hex: 0x4B7F62), UIColor(hex: 0xE7F1EA))
        default:
            return (UIColor(hex: 0x5E6F67), UIColor(hex: 0xEBF1EE))
        }
    }

    private static func mix(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        _ = a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        _ = b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let k = max(0, min(1, t))
        return UIColor(red: ar + (br - ar) * k,
                       green: ag + (bg - ag) * k,
                       blue: ab + (bb - ab) * k,
                       alpha: aa + (ba - aa) * k)
    }

    // MARK: CoreGraphics 小工具

    private static func drawGlow(_ cg: CGContext, center: CGPoint, radius: CGFloat, color: UIColor) {
        let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        cg.saveGState()
        cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                              endCenter: center, endRadius: radius, options: [])
        cg.restoreGState()
    }

    private static func fillCircle(_ cg: CGContext, center: CGPoint, radius: CGFloat, color: UIColor) {
        cg.setFillColor(color.cgColor)
        cg.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private static func fillRounded(_ cg: CGContext, rect: CGRect, radius: CGFloat, color: UIColor) {
        let path = UIBezierPath(roundedRect: rect, cornerRadius: min(radius, min(rect.width, rect.height) / 2))
        fillPath(cg, path: path, color: color)
    }

    private static func fillPath(_ cg: CGContext, path: UIBezierPath, color: UIColor) {
        cg.setFillColor(color.cgColor)
        cg.addPath(path.cgPath)
        cg.fillPath()
    }

    private static func fillGradient(_ cg: CGContext, rect: CGRect, colors: [UIColor], start: CGPoint, end: CGPoint) {
        fillGradient(cg, path: UIBezierPath(rect: rect), colors: colors, start: start, end: end)
    }

    private static func fillGradient(_ cg: CGContext, path: UIBezierPath, colors: [UIColor], start: CGPoint, end: CGPoint) {
        let cgColors = colors.map { $0.cgColor } as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: [0, 1]) else { return }
        cg.saveGState()
        cg.addPath(path.cgPath)
        cg.clip()
        cg.drawLinearGradient(gradient, start: start, end: end, options: [])
        cg.restoreGState()
    }

    private static func dateParts(_ s: String) -> (y: Int, m: Int, d: Int) {
        let parts = s.split(separator: "-")
        if parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) {
            return (y, m, d)
        }
        return (1970, 1, 1)
    }

    // MARK: 文本

    private static func textWidth(_ text: String, font: UIFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    private static func ellipsize(_ text: String, font: UIFont, maxWidth: CGFloat) -> String {
        guard maxWidth > 0 else { return "" }
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        if (text as NSString).size(withAttributes: attrs).width <= maxWidth { return text }
        let chars = Array(text)
        var low = 0
        var high = chars.count
        var best = "…"
        while low <= high {
            let mid = (low + high) / 2
            let candidate = String(chars.prefix(mid)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
            let w = (candidate as NSString).size(withAttributes: attrs).width
            if w <= maxWidth {
                best = candidate
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return best
    }

    @discardableResult
    private static func drawText(
        _ raw: String,
        x: CGFloat,
        baseline: CGFloat,
        font: UIFont,
        color: UIColor,
        alignment: NSTextAlignment = .left,
        maxWidth: CGFloat? = nil
    ) -> String {
        var text = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        if let maxWidth = maxWidth {
            text = ellipsize(text, font: font, maxWidth: maxWidth)
        }
        let para = NSMutableParagraphStyle()
        para.alignment = alignment
        para.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: para
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        var drawX = x
        switch alignment {
        case .right:
            drawX = x - size.width
        case .center:
            drawX = x - size.width / 2
        default:
            break
        }
        (text as NSString).draw(at: CGPoint(x: drawX, y: baseline - font.ascender), withAttributes: attrs)
        return text
    }
}
