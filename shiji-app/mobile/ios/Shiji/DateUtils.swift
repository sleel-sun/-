import Foundation

/// 与 Web 版 model.js 对齐的日期 / 时间 / 数值工具。
/// 约定：日期字符串（yyyy-MM-dd）的加减与星期计算按「民用日」处理（UTC 日历），
/// 本地时区只用于「某天某时刻」换算成毫秒时间戳（提醒、完成时间）。
enum DateUtils {
    static let dayMs: Int64 = 86_400_000

    private static let utcCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()

    private static let localCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        c.locale = Locale(identifier: "zh_CN")
        return c
    }()

    private static let weekdayShortNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    private static let weekdayLongNames = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
    private static let weekdayNarrowNames = ["一", "二", "三", "四", "五", "六", "日"]

    static func pad(_ value: Int, _ width: Int) -> String {
        let s = String(value)
        if s.count >= width { return s }
        return String(repeating: "0", count: width - s.count) + s
    }

    static func nowMs() -> Int64 {
        Int64((Date().timeIntervalSince1970 * 1000).rounded())
    }

    // MARK: - 日期字符串

    static func dateStr(from date: Date) -> String {
        let c = localCalendar.dateComponents([.year, .month, .day], from: date)
        return "\(pad(c.year ?? 1970, 4))-\(pad(c.month ?? 1, 2))-\(pad(c.day ?? 1, 2))"
    }

    static func todayStr() -> String { dateStr(from: Date()) }

    /// 解析 yyyy-MM-dd，必须是真实存在的日期。
    static func parseDate(_ s: String) -> (y: Int, m: Int, d: Int)? {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        guard let date = utcDate(y: y, m: m, d: d) else { return nil }
        let c = utcCalendar.dateComponents([.year, .month, .day], from: date)
        guard c.year == y, c.month == m, c.day == d else { return nil }
        return (y, m, d)
    }

    static func isDateStr(_ s: String) -> Bool { parseDate(s) != nil }

    static func utcDate(y: Int, m: Int, d: Int) -> Date? {
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        return utcCalendar.date(from: comps)
    }

    static func utcMs(_ s: String) -> Int64? {
        guard let p = parseDate(s), let date = utcDate(y: p.y, m: p.m, d: p.d) else { return nil }
        return Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    static func dateStr(fromUtcMs ms: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        let c = utcCalendar.dateComponents([.year, .month, .day], from: date)
        return "\(pad(c.year ?? 1970, 4))-\(pad(c.month ?? 1, 2))-\(pad(c.day ?? 1, 2))"
    }

    static func addDays(_ s: String, _ n: Int) -> String {
        guard let ms = utcMs(s) else { return s }
        return dateStr(fromUtcMs: ms + Int64(n) * dayMs)
    }

    static func diffDays(_ from: String, _ to: String) -> Int? {
        guard let a = utcMs(from), let b = utcMs(to) else { return nil }
        return Int((b - a) / dayMs)
    }

    /// 周一 = 0 … 周日 = 6
    static func dayOfWeek(_ s: String) -> Int {
        guard let ms = utcMs(s) else { return 0 }
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        let wd = utcCalendar.component(.weekday, from: date) // 1 = 周日 … 7 = 周六
        return (wd + 5) % 7
    }

    static func weekdayShort(_ s: String) -> String {
        let i = dayOfWeek(s)
        return (i >= 0 && i < 7) ? weekdayShortNames[i] : ""
    }

    static func weekdayLong(_ s: String) -> String {
        let i = dayOfWeek(s)
        return (i >= 0 && i < 7) ? weekdayLongNames[i] : ""
    }

    static func weekdayNarrow(_ index: Int) -> String {
        (index >= 0 && index < 7) ? weekdayNarrowNames[index] : ""
    }

    static func weekdayShort(at index: Int) -> String {
        (index >= 0 && index < 7) ? weekdayShortNames[index] : ""
    }

    // MARK: - 月份 / 周

    static func monthKey(_ s: String) -> String { String(s.prefix(7)) }

    static func monthLabel(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count >= 2, let y = Int(parts[0]), let m = Int(parts[1]) else { return key }
        return "\(y)年\(m)月"
    }

    static func shiftMonth(_ anchor: String, _ delta: Int) -> String {
        guard let p = parseDate(anchor), let first = utcDate(y: p.y, m: p.m, d: 1) else { return anchor }
        var comps = DateComponents()
        comps.month = delta
        guard let shifted = utcCalendar.date(byAdding: comps, to: first) else { return anchor }
        let c = utcCalendar.dateComponents([.year, .month], from: shifted)
        return "\(pad(c.year ?? p.y, 4))-\(pad(c.month ?? p.m, 2))-01"
    }

    static func startOfMonth(_ anchor: String) -> String { monthKey(anchor) + "-01" }

    static func endOfMonth(_ anchor: String) -> String {
        guard let p = parseDate(anchor), let first = utcDate(y: p.y, m: p.m, d: 1) else { return anchor }
        var comps = DateComponents()
        comps.month = 1
        comps.day = -1
        guard let end = utcCalendar.date(byAdding: comps, to: first) else { return anchor }
        let c = utcCalendar.dateComponents([.year, .month, .day], from: end)
        return "\(pad(c.year ?? p.y, 4))-\(pad(c.month ?? p.m, 2))-\(pad(c.day ?? 28, 2))"
    }

    static func startOfWeek(_ s: String) -> String { addDays(s, -dayOfWeek(s)) }

    static func weekDates(_ anchor: String) -> [String] {
        let start = startOfWeek(anchor)
        return (0..<7).map { addDays(start, $0) }
    }

    /// 月视图格子（周一起始，补齐整周）。
    static func monthCells(_ anchor: String) -> [(date: String, inMonth: Bool)] {
        let first = startOfMonth(anchor)
        let last = endOfMonth(anchor)
        let gridStart = startOfWeek(first)
        let gridEnd = addDays(startOfWeek(last), 6)
        guard let a = utcMs(gridStart), let b = utcMs(gridEnd), b >= a else { return [] }
        var out: [(date: String, inMonth: Bool)] = []
        var ms = a
        let key = monthKey(anchor)
        while ms <= b {
            let ds = dateStr(fromUtcMs: ms)
            out.append((date: ds, inMonth: monthKey(ds) == key))
            ms += dayMs
        }
        return out
    }

    // MARK: - 展示文案

    static func dayLabel(_ s: String) -> String {
        guard let p = parseDate(s) else { return s }
        return "\(p.m)月\(p.d)日"
    }

    static func fullDateLabel(_ s: String) -> String {
        guard let p = parseDate(s) else { return s }
        return "\(p.y)年\(p.m)月\(p.d)日 \(weekdayLong(s))"
    }

    static func relativeDayLabel(_ s: String) -> String {
        let d = diffDays(todayStr(), s) ?? 0
        switch d {
        case 0: return "今天"
        case 1: return "明天"
        case 2: return "后天"
        case -1: return "昨天"
        default: return ""
        }
    }

    static func formatDateRange(_ start: String, _ end: String) -> String {
        if start == end { return dayLabel(start) }
        return "\(dayLabel(start)) – \(dayLabel(end))"
    }

    static func shortDayLabel(_ s: String) -> String {
        guard let p = parseDate(s) else { return s }
        return "\(p.m)/\(p.d)"
    }

    static func dateStr(ms: Int64) -> String {
        dateStr(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    /// 日期选择器用：取该民用日中午，避免时区 / 夏令时边界把日期挪到前后一天。
    static func pickerDate(_ s: String) -> Date {
        if let ms = localMs(date: s, time: "12:00") { return Date(timeIntervalSince1970: Double(ms) / 1000) }
        return Date()
    }

    static func hmString(from date: Date) -> String {
        let c = localCalendar.dateComponents([.hour, .minute], from: date)
        return "\(pad(c.hour ?? 0, 2)):\(pad(c.minute ?? 0, 2))"
    }

    // MARK: - 时刻

    static func isValidTime(_ s: String) -> Bool {
        let parts = s.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
              let h = Int(parts[0]), let m = Int(parts[1]) else { return false }
        return h >= 0 && h <= 23 && m >= 0 && m <= 59
    }

    static func addMinutesToTime(_ time: String, _ minutes: Int) -> String {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return time }
        let total = min(23 * 60 + 59, max(0, h * 60 + m + minutes))
        return "\(pad(total / 60, 2)):\(pad(total % 60, 2))"
    }

    /// 本地时区下某天某时刻的毫秒时间戳。
    static func localMs(date: String, time: String) -> Int64? {
        guard let p = parseDate(date), isValidTime(time) else { return nil }
        let t = time.split(separator: ":")
        guard t.count == 2, let h = Int(t[0]), let m = Int(t[1]) else { return nil }
        var comps = DateComponents()
        comps.year = p.y
        comps.month = p.m
        comps.day = p.d
        comps.hour = h
        comps.minute = m
        comps.second = 0
        guard let d = localCalendar.date(from: comps) else { return nil }
        return Int64((d.timeIntervalSince1970 * 1000).rounded())
    }

    /// 事件提醒时间：全天事件以当天 09:00 为基准，其余以开始时间为基准。
    static func reminderAt(date: String, start: String, allDay: Bool, reminder: Int?) -> Int64? {
        guard let r = reminder, let base = localMs(date: date, time: allDay ? "09:00" : start) else { return nil }
        return base - Int64(r) * 60_000
    }

    static func reminderLabel(_ reminder: Int?) -> String {
        guard let r = reminder else { return "不提醒" }
        if r == 0 { return "准时提醒" }
        if r % 1440 == 0 { return "提前 \(r / 1440) 天" }
        if r % 60 == 0 { return "提前 \(r / 60) 小时" }
        return "提前 \(r) 分钟"
    }

    static func timeRangeLabel(start: String, end: String, allDay: Bool) -> String {
        if allDay { return "全天" }
        return "\(start) – \(end)"
    }

    static func timeLabel(_ ms: Int64) -> String {
        let d = Date(timeIntervalSince1970: Double(ms) / 1000)
        let c = localCalendar.dateComponents([.hour, .minute], from: d)
        return "\(pad(c.hour ?? 0, 2)):\(pad(c.minute ?? 0, 2))"
    }

    static func dateTimeLabel(_ ms: Int64) -> String {
        let d = Date(timeIntervalSince1970: Double(ms) / 1000)
        let c = localCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        return "\(pad(c.year ?? 0, 4))-\(pad(c.month ?? 1, 2))-\(pad(c.day ?? 1, 2)) \(pad(c.hour ?? 0, 2)):\(pad(c.minute ?? 0, 2))"
    }

    // MARK: - 金额

    static func roundMoney(_ value: Double) -> Double {
        let v = value.isFinite ? value : 0
        return ((v + 1e-9) * 100).rounded() / 100
    }

    static func money(_ value: Double) -> String {
        let v = roundMoney(value)
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.groupingSize = 3
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f", v)
    }

    static func yuan(_ value: Double) -> String { "¥" + money(value) }

    static func signedYuan(_ value: Double) -> String {
        (value < 0 ? "-" : "+") + "¥" + money(abs(value))
    }
}

/// 生成本地唯一 ID：前缀_时间戳36进制_序号_随机。与 Web 版前缀约定保持一致。
enum IDGen {
    private static var counter: Int = 0
    private static let lock = NSLock()

    static func uid(_ prefix: String) -> String {
        lock.lock()
        counter = (counter + 1) % 46_656
        let c = counter
        lock.unlock()
        let ts = String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36)
        let cs = String(c, radix: 36)
        let r = UInt32.random(in: 0..<1_679_616) // 36^4
        let rs = String(r, radix: 36)
        let padded = String(repeating: "0", count: max(0, 4 - rs.count)) + rs
        return "\(prefix)_\(ts)_\(cs)_\(padded)"
    }
}
