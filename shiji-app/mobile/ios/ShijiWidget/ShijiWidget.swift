import SwiftUI
import UIKit
import WidgetKit

// MARK: - 色板（与 Theme.swift 的「清岚 / 夜岚」token 对齐；Widget 随系统外观切换）

private func dynamicColor(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
    return Color(UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        let hex = isDark ? dark : light
        let alpha = isDark ? darkAlpha : lightAlpha
        return UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    })
}

private func fixedColor(_ hex: UInt32) -> Color {
    Color(UIColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1
    ))
}

/// 品牌标识常量：两套主题下都不变，深色不反色 logo 方印。
private enum Brand {
    static let green = fixedColor(0x4A7663)
    static let deep = fixedColor(0x3C6353)
    static let paper = fixedColor(0xFFFEFB)
    static let red = fixedColor(0xC88061)
}

private enum WP {
    static let paper = dynamicColor(light: 0xFFFFFF, dark: 0x1A211E)
    static let ink = dynamicColor(light: 0x25322C, dark: 0xE7EEE9)
    static let muted = dynamicColor(light: 0x5E6F67, dark: 0x97A8A0)
    static let primary = dynamicColor(light: 0x4A7663, dark: 0x8BC0A8)
    static let accent = dynamicColor(light: 0xA86045, dark: 0xD89A7F)
    static let line = dynamicColor(light: 0x25322C, dark: 0xE7EEE9, lightAlpha: 0.10, darkAlpha: 0.12)
}

// MARK: - 入口

@main
struct ShijiWidgets: WidgetBundle {
    var body: some Widget {
        ShijiTodayWidget()
    }
}

struct ShijiTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ShijiToday", provider: ShijiWidgetProvider()) { entry in
            ShijiTodayWidgetView(entry: entry)
        }
        .configurationDisplayName("时迹 · 今日")
        .description("今天的安排与本月预算，一眼看完。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - 时间线

struct ShijiWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

extension WidgetSnapshot {
    static var sample: WidgetSnapshot {
        let now = Date()
        let today = WidgetDate.dayString(now)
        let tomorrow = WidgetDate.dayString(now.addingTimeInterval(86_400))
        let events: [WidgetSnapshot.Event] = [
            .init(id: "sample-1", title: "产品评审", date: today, start: "09:30", end: "10:30", allDay: false, done: false),
            .init(id: "sample-2", title: "写周报", date: today, start: "14:00", end: "15:00", allDay: false, done: false),
            .init(id: "sample-3", title: "晚饭后读书", date: tomorrow, start: "20:00", end: "21:00", allDay: false, done: false)
        ]
        return WidgetSnapshot(
            updatedAt: 0,
            today: today,
            monthKey: String(today.prefix(7)),
            monthBudget: 6500,
            monthSpent: 1280.5,
            monthIncome: 8000,
            activeProjects: 2,
            openTasks: 5,
            events: events
        )
    }
}

struct ShijiWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShijiWidgetEntry {
        ShijiWidgetEntry(date: Date(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (ShijiWidgetEntry) -> Void) {
        completion(ShijiWidgetEntry(date: Date(), snapshot: WidgetSnapshotStore.load() ?? .sample))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShijiWidgetEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshotStore.load()
        var entries: [ShijiWidgetEntry] = [ShijiWidgetEntry(date: now, snapshot: snapshot)]
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        for offset in 1...7 {
            if let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) {
                entries.append(ShijiWidgetEntry(date: day.addingTimeInterval(1), snapshot: snapshot))
            }
        }
        let refresh = calendar.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }
}

// MARK: - 视图

struct BrandMark: View {
    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Brand.green)
                Text("时")
                    .font(.system(size: 8, weight: .bold, design: .serif))
                    .foregroundColor(Brand.paper)
            }
            .frame(width: 14, height: 14)
            Text("时迹")
                .font(.system(size: 11, weight: .semibold, design: .serif))
                .foregroundColor(WP.ink)
                .kerning(1)
        }
    }
}

private func eventTimeText(_ event: WidgetSnapshot.Event) -> String {
    event.allDay ? "全天" : event.start
}

struct EventRow: View {
    let event: WidgetSnapshot.Event

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(eventTimeText(event))
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(event.done ? WP.muted.opacity(0.6) : WP.primary)
                .frame(width: 36, alignment: .leading)
                .lineLimit(1)
            Text(event.title)
                .font(.system(size: 12, weight: .medium, design: .serif))
                .foregroundColor(event.done ? WP.muted : WP.ink)
                .strikethrough(event.done, color: WP.muted.opacity(0.5))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
    }
}

struct ShijiTodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShijiWidgetEntry

    private var dayEvents: [WidgetSnapshot.Event] {
        guard let s = entry.snapshot else { return [] }
        let key = WidgetDate.dayString(entry.date)
        return s.events.filter { $0.date == key }.sorted { a, b in
            if a.allDay != b.allDay { return a.allDay }
            if a.start != b.start { return a.start < b.start }
            return a.title < b.title
        }
    }

    private var nextEvent: WidgetSnapshot.Event? {
        dayEvents.first { !$0.done }
    }

    private var hasSnapshot: Bool { entry.snapshot != nil }

    private var remaining: Double {
        (entry.snapshot?.monthBudget ?? 0) - (entry.snapshot?.monthSpent ?? 0)
    }

    private var spentRatio: Double {
        guard let s = entry.snapshot, s.monthBudget > 0 else { return 0 }
        return min(1, max(0, s.monthSpent / s.monthBudget))
    }

    var body: some View {
        Group {
            switch family {
            case .systemLarge:
                largeView
            case .systemMedium:
                mediumView
            default:
                smallView
            }
        }
        .shijiWidgetChrome()
    }

    // MARK: 小

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                BrandMark()
                Spacer(minLength: 4)
                Text(WidgetDate.weekdayLabel(entry.date))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(WP.muted)
            }
            Text(WidgetDate.dayLabel(entry.date))
                .font(.system(size: 26, weight: .bold, design: .serif))
                .foregroundColor(WP.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.top, 6)
            Spacer(minLength: 4)
            if let ev = nextEvent {
                EventRow(event: ev)
            } else {
                Text("今天没有安排")
                    .font(.system(size: 12, weight: .medium, design: .serif))
                    .foregroundColor(WP.muted)
            }
            Spacer(minLength: 4)
            Rectangle().fill(WP.line).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("本月余")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(WP.muted)
                Spacer(minLength: 4)
                Text(hasSnapshot ? WidgetDate.yuan(remaining) : "—")
                    .font(.system(size: 13, weight: .semibold, design: .serif))
                    .foregroundColor(remaining < 0 ? WP.accent : WP.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.top, 6)
        }
    }

    // MARK: 中

    private var mediumView: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                BrandMark()
                Spacer().frame(height: 8)
                Text(WidgetDate.dayLabel(entry.date))
                    .font(.system(size: 22, weight: .bold, design: .serif))
                    .foregroundColor(WP.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(WidgetDate.weekdayLabel(entry.date))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(WP.muted)
                    .padding(.top, 1)
                Spacer(minLength: 6)
                budgetBlock
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle().fill(WP.line).frame(width: 1)

            VStack(alignment: .leading, spacing: 6) {
                Text("今日安排")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(WP.primary)
                    .kerning(1)
                if dayEvents.isEmpty {
                    Text("今天没有安排")
                        .font(.system(size: 12, weight: .medium, design: .serif))
                        .foregroundColor(WP.muted)
                } else {
                    ForEach(Array(dayEvents.prefix(3)), id: \.id) { ev in
                        EventRow(event: ev)
                    }
                    if dayEvents.count > 3 {
                        Text("还有 \(dayEvents.count - 3) 项")
                            .font(.system(size: 10))
                            .foregroundColor(WP.muted)
                    }
                }
                Spacer(minLength: 0)
                if let s = entry.snapshot {
                    Text("\(s.activeProjects) 个进行中 · \(s.openTasks) 件事待办")
                        .font(.system(size: 10))
                        .foregroundColor(WP.muted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 大

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                BrandMark()
                Spacer(minLength: 4)
                Text("\(WidgetDate.dayLabel(entry.date)) \(WidgetDate.weekdayLabel(entry.date))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(WP.muted)
            }
            Spacer().frame(height: 12)
            Rectangle().fill(WP.line).frame(height: 1)
            Spacer().frame(height: 12)
            Text("今日安排")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(WP.primary)
                .kerning(1)
            Spacer().frame(height: 8)
            if dayEvents.isEmpty {
                Text("今天没有安排")
                    .font(.system(size: 13, weight: .medium, design: .serif))
                    .foregroundColor(WP.muted)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(dayEvents.prefix(6)), id: \.id) { ev in
                        EventRow(event: ev)
                    }
                    if dayEvents.count > 6 {
                        Text("还有 \(dayEvents.count - 6) 项")
                            .font(.system(size: 10))
                            .foregroundColor(WP.muted)
                    }
                }
            }
            Spacer(minLength: 8)
            Rectangle().fill(WP.line).frame(height: 1)
            Spacer().frame(height: 10)
            HStack(alignment: .top, spacing: 16) {
                budgetBlock
                Spacer(minLength: 0)
                if let s = entry.snapshot {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(s.activeProjects) 个进行中")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(WP.ink)
                        Text("\(s.openTasks) 件事待办")
                            .font(.system(size: 11))
                            .foregroundColor(WP.muted)
                    }
                }
            }
        }
    }

    private var budgetBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("本月余")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(WP.muted)
            Text(hasSnapshot ? WidgetDate.yuan(remaining) : "—")
                .font(.system(size: 18, weight: .bold, design: .serif))
                .foregroundColor(remaining < 0 ? WP.accent : WP.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(WP.primary.opacity(0.14))
                    Capsule()
                        .fill(remaining < 0 ? WP.accent : WP.primary)
                        .frame(width: max(2, geo.size.width * CGFloat(spentRatio)))
                }
            }
            .frame(height: 4)
            if let s = entry.snapshot {
                Text("已用 \(WidgetDate.yuan(s.monthSpent)) / \(WidgetDate.yuan(s.monthBudget))")
                    .font(.system(size: 9))
                    .foregroundColor(WP.muted)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - 容器背景与边距

extension View {
    @ViewBuilder
    func shijiWidgetChrome() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            self.containerBackground(for: .widget) { WP.paper }
        } else {
            // iOS 16 小组件由系统统一加内容边距，这里只铺底色。
            self.background(WP.paper)
        }
    }
}
