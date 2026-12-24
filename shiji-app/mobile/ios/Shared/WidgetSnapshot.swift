import Foundation

/// 桌面组件与应用之间共享的轻量快照（Codable，只存展示所需的字段）。
/// 写入方：App 的 WidgetBridge；读取方：ShijiWidget 扩展。
struct WidgetSnapshot: Codable {
    struct Event: Codable {
        let id: String
        let title: String
        let date: String
        let start: String
        let end: String
        let allDay: Bool
        let done: Bool
    }

    let updatedAt: Int64
    let today: String
    let monthKey: String
    let monthBudget: Double
    let monthSpent: Double
    let monthIncome: Double
    let activeProjects: Int
    let openTasks: Int
    let events: [Event]
}

/// App Group 共享存储（app 与 widget extension 都链接这份代码）。
enum WidgetSnapshotStore {
    static let appGroup = "group.com.shiji.app"
    static let key = "shiji.widget.snapshot.v1"

    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func save(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults(suiteName: appGroup)?.set(data, forKey: key)
    }
}

enum WidgetDate {
    static let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    static func dayString(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    static func monthKey(_ date: Date) -> String {
        String(dayString(date).prefix(7))
    }

    static func dayLabel(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 1)月\(c.day ?? 1)日"
    }

    static func weekdayLabel(_ date: Date) -> String {
        let idx = Calendar.current.component(.weekday, from: date)
        return weekdayNames[(idx - 1 + 7) % 7]
    }

    static func yuan(_ value: Double) -> String {
        let r = (value * 100).rounded() / 100
        let fractionDigits = abs(r - r.rounded()) < 0.005 ? 0 : 2
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let number = formatter.string(from: NSNumber(value: r)) ?? String(format: "%.\(fractionDigits)f", r)
        return "¥" + number
    }
}
