import SwiftUI

// MARK: - 通用分隔

struct RowDivider: View {
    var leading: CGFloat = 0
    var body: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 0.5)
            .padding(.leading, leading)
    }
}

// MARK: - 日程行

/// 日程列表行：左侧完成圈、时间列、标题与元信息。用于总览、日历与项目详情。
struct EventRow: View {
    let event: EventItem
    var projectName: String? = nil
    var projectColor: Color? = nil
    var showsDate: Bool = false
    var onToggle: () -> Void
    var onTap: () -> Void

    private var accentColor: Color {
        projectColor ?? Theme.primary
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: event.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundColor(event.done ? Theme.primary : Theme.muted2)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(event.done ? "标记为未完成" : "标记为已完成")

            Button(action: onTap) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.allDay ? "全天" : event.start)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(event.done ? Theme.muted2 : accentColor)
                        if !event.allDay {
                            Text(event.end)
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(Theme.muted2)
                        }
                        if showsDate {
                            Text(DateUtils.shortDayLabel(event.date))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Theme.muted2)
                        }
                    }
                    .frame(width: 42, alignment: .leading)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(event.done ? Theme.muted2 : Theme.ink)
                            .strikethrough(event.done, color: Theme.muted2)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            if let projectName = projectName, !projectName.isEmpty {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(accentColor)
                                        .frame(width: 6, height: 6)
                                    Text(projectName)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(Theme.muted)
                                        .lineLimit(1)
                                }
                            }
                            if !event.done, event.reminder != nil {
                                HStack(spacing: 3) {
                                    Image(systemName: "bell.fill")
                                        .font(.system(size: 8.5))
                                    Text(DateUtils.reminderLabel(event.reminder))
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .foregroundColor(Theme.accent)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(event.title)，\(event.allDay ? "全天" : event.start)")
            .accessibilityHint("打开日程详情")
        }
        .padding(.vertical, 8)
    }
}

// MARK: - 统一安排行（事件 / 带日期待办）

/// 总览与日历里的统一行：事件沿用 `EventRow` 的既有外观，待办显示「待办」标签、项目色点与项目名，
/// 不显示提醒；勾选直接切换完成状态，点击进入对应编辑入口。
struct ScheduleRow: View {
    let item: ScheduleItem
    var projectName: String? = nil
    var projectColor: Color? = nil
    var showsDate: Bool = false
    var onToggle: () -> Void
    var onTap: () -> Void

    private var accentColor: Color {
        projectColor ?? Theme.primary
    }

    @ViewBuilder
    var body: some View {
        if item.isTask {
            taskRow
        } else if let event = eventItem {
            EventRow(
                event: event,
                projectName: projectName,
                projectColor: projectColor,
                showsDate: showsDate,
                onToggle: onToggle,
                onTap: onTap
            )
        }
    }

    private var eventItem: EventItem? {
        guard !item.isTask, let eventId = item.eventId else { return nil }
        return EventItem(
            id: eventId,
            title: item.title,
            date: item.date,
            start: item.start,
            end: item.end,
            allDay: item.allDay,
            reminder: item.reminder,
            projectId: item.projectId,
            note: item.note,
            done: item.done,
            completedAt: item.completedAt,
            createdAt: item.createdAt
        )
    }

    private var taskRow: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundColor(item.done ? Theme.primary : Theme.muted2)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.done ? "标记为未完成" : "标记为已完成")

            Button(action: onTap) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("待办")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(item.done ? Theme.muted2 : accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(item.done ? Theme.bgSoft : accentColor.opacity(0.12))
                            )
                        if showsDate {
                            Text(DateUtils.shortDayLabel(item.date))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Theme.muted2)
                        }
                    }
                    .frame(width: 42, alignment: .leading)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(item.done ? Theme.muted2 : Theme.ink)
                            .strikethrough(item.done, color: Theme.muted2)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            if let projectName = projectName, !projectName.isEmpty {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(accentColor)
                                        .frame(width: 6, height: 6)
                                    Text(projectName)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(Theme.muted)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(taskAccessibilityLabel)
            .accessibilityHint("打开任务编辑")
        }
        .padding(.vertical, 8)
    }

    private var taskAccessibilityLabel: String {
        var parts = [item.title, "待办"]
        if let projectName = projectName, !projectName.isEmpty {
            parts.append(projectName)
        }
        return parts.joined(separator: "，")
    }
}

// MARK: - 账目行

struct TransactionRow: View {
    let transaction: TransactionItem
    var projectName: String? = nil
    var showsDate: Bool = false
    var onTap: () -> Void

    private var isIncome: Bool { transaction.type == "income" }

    private var titleText: String {
        transaction.note.trimmed.isEmpty ? transaction.category : transaction.note
    }

    private var metaText: String {
        var parts: [String] = [transaction.category]
        if let projectName = projectName, !projectName.isEmpty { parts.append(projectName) }
        if showsDate { parts.append(DateUtils.shortDayLabel(transaction.date)) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(isIncome ? Theme.primarySoft : Theme.bgSoft)
                        .frame(width: 36, height: 36)
                    Image(systemName: CategoryIcon.symbol(transaction.category))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isIncome ? Theme.primary : Theme.inkSoft)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(metaText)
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.muted)
                            .lineLimit(1)
                        if !transaction.attachments.isEmpty {
                            Image(systemName: "paperclip")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.muted2)
                            Text("\(transaction.attachments.count)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(Theme.muted2)
                        }
                    }
                    if !transaction.tags.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(Array(transaction.tags.prefix(3)), id: \.self) { tag in
                                Text("#\(tag)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(Theme.primary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule(style: .continuous).fill(Theme.primarySoft)
                                    )
                            }
                            if transaction.tags.count > 3 {
                                Text("+\(transaction.tags.count - 3)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(Theme.muted2)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                            }
                        }
                        .padding(.top, 1)
                    }
                }
                Spacer(minLength: 6)
                NumericText(
                    text: DateUtils.signedYuan(isIncome ? transaction.amount : -transaction.amount),
                    size: 15,
                    weight: .bold,
                    color: isIncome ? Theme.green : Theme.ink
                )
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(titleText)，\(DateUtils.signedYuan(isIncome ? transaction.amount : -transaction.amount))")
        .accessibilityHint("打开账目详情")
    }
}

// MARK: - 项目卡片

struct ProjectCard: View {
    let project: Project
    let transactions: [TransactionItem]
    var onTap: () -> Void

    private var progress: Double { Metrics.projectProgress(project) }
    private var doneCount: Int { project.tasks.filter { $0.done }.count }
    private var spent: Double { Metrics.projectSpent(project, transactions: transactions) }
    private var color: Color { Theme.projectColor(project.color) }
    private var statusColors: (fg: Color, bg: Color) { Theme.statusColors(project.status) }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(color)
                        .frame(width: 4, height: 18)
                    Text(project.name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    PillLabel(text: ShijiConst.statusLabel(project.status), fg: statusColors.fg, bg: statusColors.bg, size: 11)
                }

                if !project.description.trimmed.isEmpty {
                    Text(project.description)
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        ProgressBar(value: progress, color: color)
                        NumericText(text: "\(Int((progress * 100).rounded()))%", size: 12, weight: .bold, color: Theme.inkSoft)
                            .frame(width: 38, alignment: .trailing)
                    }
                    HStack(spacing: 6) {
                        Text("\(doneCount)/\(project.tasks.count) 任务")
                        Text("·")
                        Text("已花 \(DateUtils.yuan(spent)) / 预算 \(DateUtils.yuan(project.budget))")
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }

                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.system(size: 10))
                    Text(DateUtils.formatDateRange(project.startDate, project.endDate))
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer(minLength: 0)
                }
                .foregroundColor(Theme.muted2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(padding: 14)
            .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("项目 \(project.name)，进度 \(Int((progress * 100).rounded()))%")
        .accessibilityHint("打开项目详情")
    }
}
