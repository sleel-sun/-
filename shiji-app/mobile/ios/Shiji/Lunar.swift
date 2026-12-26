import Foundation

// MARK: - 数据模型

/// 节气（含距今天数）。
struct LunarTerm: Equatable {
    let name: String
    let date: String
    let days: Int
}

/// 节假日条目：`isWork == true` 表示调休上班（班），否则休息（休）。
struct LunarHoliday: Equatable {
    let name: String
    let isWork: Bool
}

/// 农历信息。
struct LunarInfo: Equatable {
    let year: Int
    let month: Int
    let day: Int
    let isLeap: Bool
    let yearGanZhi: String
    let zodiac: String
    let monthGanZhi: String
    let dayGanZhi: String
    let monthName: String
    let monthLabel: String
    let dayName: String
    let text: String
}

/// 完整黄历信息（与 Web 版 `almanac` 字段一一对应）。
struct LunarAlmanac: Equatable {
    let dayGanZhi: String
    let monthGanZhi: String
    let yi: [String]
    let ji: [String]
    let jiShen: [String]
    let xiongSha: [String]
    let chong: String
    let chongGan: String
    let chongGanTie: String
    let chongShengXiao: String
    let chongDesc: String
    let sha: String
    let tianShen: String
    let tianShenType: String
    let tianShenLuck: String
    let zhiXing: String
    let naYin: String
    let pengZuGan: String
    let pengZuZhi: String
    let xi: String
    let fu: String
    let fuAlt: String
    let cai: String
    let yangGui: String
    let yinGui: String
    let tai: String
    let monthTai: String
    let taiSui: String
    let taiSuiMonth: String
    let taiSuiYear: String
    let xiu: String
    let xiuLuck: String
    let wuXingGan: String
    let wuXingZhi: String
}

/// 某一天的农历 / 节气 / 节假日 / 黄历汇总。
struct LunarDay: Equatable {
    let date: String
    let weekday: Int
    let weekdayName: String
    let supported: Bool
    let lunar: LunarInfo?
    let term: String
    let nextTerm: LunarTerm?
    let prevTerm: LunarTerm?
    let solarFestivals: [String]
    let lunarFestivals: [String]
    let lunarOtherFestivals: [String]
    let festivals: [String]
    let holiday: LunarHoliday?
    let isRest: Bool
    let isWorkday: Bool
    let badge: String
    let shortLabel: String
    let almanac: LunarAlmanac?
}

// MARK: - 内部类型

private struct LunarCivilDate {
    let year: Int
    let month: Int
    let day: Int
}

private struct LunarDatePart {
    let year: Int
    let month: Int
    let day: Int
    let isLeap: Bool
}

private struct LunarGanZhiContext {
    let dayGanIndex: Int
    let dayZhiIndex: Int
    let monthGanIndex: Int
    let monthZhiIndex: Int
    let yearGanIndexByLiChun: Int
    let yearZhiIndexByLiChun: Int
    let dayGanZhi: String
    let monthGanZhi: String
}

// MARK: - 数据表（只读，进程内加载一次）

private struct LunarData {
    let minYear: Int
    let maxYear: Int
    let lunarMinYear: Int
    let lunarMaxYear: Int

    let years: [[Int]]
    let cny: [[Int]]
    let terms: [[Int]]
    let termNames: [String]

    let holidays: [String: LunarHoliday]
    let solarFestivals: [String: String]
    let lunarFestivals: [String: String]
    let lunarOtherFestivals: [String: [String]]

    let dayYiJi: String
    let dayShenSha: [String]
    let yiJi: [String]
    let shenSha: [String]

    let chong: [String]
    let chongGan: [String]
    let chongGanTie: [String]
    let sha: [String: String]
    let tianShen: [String]
    let tianShenType: [String: String]
    let tianShenTypeLuck: [String: String]
    let zhiTianShenOffset: [String: Int]
    let zhiXing: [String]
    let naYin: [String: String]
    let pengZuGan: [String]
    let pengZuZhi: [String]
    let wuXingGan: [String: String]
    let wuXingZhi: [String: String]
    let positionDesc: [String: String]
    let positionXi: [String]
    let positionYangGui: [String]
    let positionYinGui: [String]
    let positionFu: [String]
    let positionFu2: [String]
    let positionCai: [String]
    let positionGan: [String]
    let positionTaiDay: [String]
    let positionTaiMonth: [String]
    let positionTaiSuiYear: [String]
    let xiu: [String: String]
    let xiuLuck: [String: String]

    init?(dict: [String: Any]) {
        let years = lunarIntArrayArray(dict["years"])
        let terms = lunarIntArrayArray(dict["terms"])
        let cny = lunarIntArrayArray(dict["cny"])
        guard !years.isEmpty, !terms.isEmpty, !cny.isEmpty else { return nil }

        self.minYear = lunarInt(dict["minYear"]) ?? 1900
        self.maxYear = lunarInt(dict["maxYear"]) ?? 2101
        self.lunarMinYear = lunarInt(dict["lunarMinYear"]) ?? 1899
        self.lunarMaxYear = lunarInt(dict["lunarMaxYear"]) ?? 2101

        self.years = years
        self.cny = cny
        self.terms = terms
        self.termNames = lunarStringArray(dict["termNames"])

        var holidays: [String: LunarHoliday] = [:]
        if let raw = dict["holidays"] as? [String: Any] {
            for (key, value) in raw {
                guard let arr = value as? [Any], arr.count >= 2 else { continue }
                let name = lunarString(arr[0])
                let flag = lunarInt(arr[1]) ?? 0
                holidays[key] = LunarHoliday(name: name, isWork: flag == 1)
            }
        }
        self.holidays = holidays
        self.solarFestivals = lunarStringDict(dict["solarFestivals"])
        self.lunarFestivals = lunarStringDict(dict["lunarFestivals"])
        self.lunarOtherFestivals = lunarStringArrayDict(dict["lunarOtherFestivals"])

        self.dayYiJi = lunarString(dict["dayYiJi"])
        self.dayShenSha = lunarStringArray(dict["dayShenSha"])
        self.yiJi = lunarStringArray(dict["yiJi"])
        self.shenSha = lunarStringArray(dict["shenSha"])

        self.chong = lunarStringArray(dict["chong"])
        self.chongGan = lunarStringArray(dict["chongGan"])
        self.chongGanTie = lunarStringArray(dict["chongGanTie"])
        self.sha = lunarStringDict(dict["sha"])
        self.tianShen = lunarStringArray(dict["tianShen"])
        self.tianShenType = lunarStringDict(dict["tianShenType"])
        self.tianShenTypeLuck = lunarStringDict(dict["tianShenTypeLuck"])
        self.zhiTianShenOffset = lunarIntDict(dict["zhiTianShenOffset"])
        self.zhiXing = lunarStringArray(dict["zhiXing"])
        self.naYin = lunarStringDict(dict["naYin"])
        self.pengZuGan = lunarStringArray(dict["pengZuGan"])
        self.pengZuZhi = lunarStringArray(dict["pengZuZhi"])
        self.wuXingGan = lunarStringDict(dict["wuXingGan"])
        self.wuXingZhi = lunarStringDict(dict["wuXingZhi"])
        self.positionDesc = lunarStringDict(dict["positionDesc"])
        self.positionXi = lunarStringArray(dict["positionXi"])
        self.positionYangGui = lunarStringArray(dict["positionYangGui"])
        self.positionYinGui = lunarStringArray(dict["positionYinGui"])
        self.positionFu = lunarStringArray(dict["positionFu"])
        self.positionFu2 = lunarStringArray(dict["positionFu2"])
        self.positionCai = lunarStringArray(dict["positionCai"])
        self.positionGan = lunarStringArray(dict["positionGan"])
        self.positionTaiDay = lunarStringArray(dict["positionTaiDay"])
        self.positionTaiMonth = lunarStringArray(dict["positionTaiMonth"])
        self.positionTaiSuiYear = lunarStringArray(dict["positionTaiSuiYear"])
        self.xiu = lunarStringDict(dict["xiu"])
        self.xiuLuck = lunarStringDict(dict["xiuLuck"])
    }
}

// MARK: - JSON 取值辅助（JSONSerialization 结果是 Any，逐项安全转换）

private func lunarInt(_ value: Any?) -> Int? {
    if let number = value as? NSNumber { return number.intValue }
    if let intValue = value as? Int { return intValue }
    if let text = value as? String { return Int(text) }
    return nil
}

private func lunarString(_ value: Any?) -> String {
    if let text = value as? String { return text }
    if let number = value as? NSNumber { return number.stringValue }
    return ""
}

private func lunarStringArray(_ value: Any?) -> [String] {
    guard let array = value as? [Any] else { return [] }
    return array.map { lunarString($0) }
}

private func lunarIntArray(_ value: Any?) -> [Int] {
    guard let array = value as? [Any] else { return [] }
    return array.compactMap { lunarInt($0) }
}

private func lunarIntArrayArray(_ value: Any?) -> [[Int]] {
    guard let array = value as? [Any] else { return [] }
    return array.map { lunarIntArray($0) }
}

private func lunarStringDict(_ value: Any?) -> [String: String] {
    guard let dict = value as? [String: Any] else { return [:] }
    var result: [String: String] = [:]
    for (key, raw) in dict {
        result[key] = lunarString(raw)
    }
    return result
}

private func lunarIntDict(_ value: Any?) -> [String: Int] {
    guard let dict = value as? [String: Any] else { return [:] }
    var result: [String: Int] = [:]
    for (key, raw) in dict {
        if let n = lunarInt(raw) { result[key] = n }
    }
    return result
}

private func lunarStringArrayDict(_ value: Any?) -> [String: [String]] {
    guard let dict = value as? [String: Any] else { return [:] }
    var result: [String: [String]] = [:]
    for (key, raw) in dict {
        result[key] = lunarStringArray(raw)
    }
    return result
}

// MARK: - 基础工具（与 src/lunar.js 一一对应）

private func lunarAt(_ array: [String], _ index: Int) -> String {
    guard index >= 0, index < array.count else { return "" }
    return array[index]
}

/// 正模：Swift 的 `%` 与 JS 一样可能为负，这里统一成 `((x % m) + m) % m`。
private func lunarPosMod(_ value: Int, _ modulus: Int) -> Int {
    guard modulus > 0 else { return 0 }
    let r = value % modulus
    return r < 0 ? r + modulus : r
}

private func lunarPad(_ value: Int, _ width: Int) -> String {
    let text = String(value)
    if text.count >= width { return text }
    return String(repeating: "0", count: width - text.count) + text
}

private func lunarFormatDate(_ year: Int, _ month: Int, _ day: Int) -> String {
    return "\(lunarPad(year, 4))-\(lunarPad(month, 2))-\(lunarPad(day, 2))"
}

private func lunarFormatDate(_ date: LunarCivilDate) -> String {
    return lunarFormatDate(date.year, date.month, date.day)
}

private func lunarDaysInMonth(_ year: Int, _ month: Int) -> Int {
    switch month {
    case 1, 3, 5, 7, 8, 10, 12:
        return 31
    case 4, 6, 9, 11:
        return 30
    default:
        let leap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
        return leap ? 29 : 28
    }
}

/// 公历日期的儒略日（正午）。所有日期运算都基于它，避免时区 / 夏令时误差。
private func lunarJDN(_ year: Int, _ month: Int, _ day: Int) -> Int {
    let a = (14 - month) / 12
    let y = year + 4800 - a
    let m = month + 12 * a - 3
    return day
        + (153 * m + 2) / 5
        + 365 * y
        + y / 4
        - y / 100
        + y / 400
        - 32045
}

private func lunarJDN(_ date: LunarCivilDate) -> Int {
    return lunarJDN(date.year, date.month, date.day)
}

/// 严格解析 `YYYY-MM-DD`，并校验为真实存在的公历日期。
private func lunarParseDate(_ input: String) -> LunarCivilDate? {
    let chars = Array(input)
    guard chars.count == 10 else { return nil }
    guard chars[4] == "-", chars[7] == "-" else { return nil }
    let digitPositions = [0, 1, 2, 3, 5, 6, 8, 9]
    var digits: [Int] = []
    digits.reserveCapacity(8)
    for position in digitPositions {
        guard let ascii = chars[position].asciiValue, ascii >= 48, ascii <= 57 else { return nil }
        digits.append(Int(ascii - 48))
    }
    let year = digits[0] * 1000 + digits[1] * 100 + digits[2] * 10 + digits[3]
    let month = digits[4] * 10 + digits[5]
    let day = digits[6] * 10 + digits[7]
    // 与 JS 的 Date.UTC 行为保持一致：0–99 年会被映射到 1900–1999 年，导致 JS 校验失败。
    // 这里直接拒绝 0000–0099 年，保证与 web 端 `dayBrief` 的 null 行为一致。
    guard year >= 100 else { return nil }
    guard month >= 1, month <= 12, day >= 1, day <= 31 else { return nil }
    guard day <= lunarDaysInMonth(year, month) else { return nil }
    return LunarCivilDate(year: year, month: month, day: day)
}

private func lunarNextDay(_ date: LunarCivilDate) -> LunarCivilDate {
    if date.day < lunarDaysInMonth(date.year, date.month) {
        return LunarCivilDate(year: date.year, month: date.month, day: date.day + 1)
    }
    if date.month < 12 {
        return LunarCivilDate(year: date.year, month: date.month + 1, day: 1)
    }
    return LunarCivilDate(year: date.year + 1, month: 1, day: 1)
}

// MARK: - NSString 子串辅助（JS 的 substring / indexOf 语义：越界自动夹取，不崩溃）

private func lunarIndexOf(_ text: NSString, _ needle: String, from: Int = 0) -> Int {
    let length = text.length
    let start = max(0, min(from, length))
    let range = text.range(of: needle, options: [], range: NSRange(location: start, length: length - start))
    return range.location == NSNotFound ? -1 : range.location
}

private func lunarSubstring(_ text: NSString, _ start: Int, _ end: Int) -> String {
    let length = text.length
    var a = max(0, min(start, length))
    var b = max(0, min(end, length))
    if a > b { swap(&a, &b) }
    if b <= a { return "" }
    return text.substring(with: NSRange(location: a, length: b - a))
}

private func lunarSubstringFrom(_ text: NSString, _ start: Int) -> String {
    let length = text.length
    let a = max(0, min(start, length))
    if a >= length { return "" }
    return text.substring(with: NSRange(location: a, length: length - a))
}

// MARK: - 农历引擎

/// 农历 / 节气 / 节假日 / 黄历引擎（`src/lunar.js` 的 Swift 移植）。
/// 数据来自 `LunarData.json`；文件缺失或损坏时所有接口安全降级，不崩溃。
enum LunarEngine {
    private static let data: LunarData? = loadData()


    private static let gan: [String] = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    private static let zhi: [String] = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    private static let shengXiao: [String] = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]
    private static let monthNames: [String] = ["", "正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"]
    private static let dayNames: [String] = [
        "", "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]
    private static let weekdayNames: [String] = ["日", "一", "二", "三", "四", "五", "六"]

    /// 甲子序号：gan * 12 + zhi -> 0..59（其余为 -1）。
    private static let jiaZiTable: [Int] = {
        var table = [Int](repeating: -1, count: 120)
        for i in 0..<60 {
            table[(i % 10) * 12 + (i % 12)] = i
        }
        return table
    }()

    // MARK: 公开接口

    /// 日历格使用的轻量信息：农历、节气、节日、节假日、休/班。
    static func dayBrief(_ date: String) -> LunarDay? {
        return buildDay(date, withAlmanac: false)
    }

    /// 当天详情：在轻量信息基础上附加完整黄历。
    static func dayFull(_ date: String) -> LunarDay? {
        return buildDay(date, withAlmanac: true)
    }

    /// 日期是否在农历数据覆盖范围内（公历 1900–2101）。
    static func isSupported(_ date: String) -> Bool {
        guard let data = data, let parsed = lunarParseDate(date) else { return false }
        return parsed.year >= data.minYear && parsed.year <= data.maxYear
    }

    // MARK: 数据加载

    private static func loadData() -> LunarData? {
        guard let url = Bundle.main.url(forResource: "LunarData", withExtension: "json"),
              let raw = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: raw, options: []),
              let dict = object as? [String: Any] else {
            return nil
        }
        return LunarData(dict: dict)
    }

    // MARK: 节气查表

    /// 某公历年第 i 个节气（0=小寒 … 23=冬至）的日期值 YYYYMMDD。
    private static func termValue(_ year: Int, _ index: Int, data: LunarData) -> Int? {
        let rowIndex = year - data.lunarMinYear
        guard rowIndex >= 0, rowIndex < data.terms.count else { return nil }
        let row = data.terms[rowIndex]
        guard index >= 0, index < row.count else { return nil }
        let value = row[index]
        let month = value / 100
        let day = value % 100
        return year * 10000 + month * 100 + day
    }

    private static func termDateParts(_ year: Int, _ index: Int, data: LunarData) -> LunarCivilDate? {
        let rowIndex = year - data.lunarMinYear
        guard rowIndex >= 0, rowIndex < data.terms.count else { return nil }
        let row = data.terms[rowIndex]
        guard index >= 0, index < row.count else { return nil }
        let value = row[index]
        return LunarCivilDate(year: year, month: value / 100, day: value % 100)
    }

    private static func getTermOn(_ date: LunarCivilDate, data: LunarData) -> String {
        let rowIndex = date.year - data.lunarMinYear
        guard rowIndex >= 0, rowIndex < data.terms.count else { return "" }
        let row = data.terms[rowIndex]
        let value = date.month * 100 + date.day
        for index in 0..<row.count {
            if row[index] == value {
                return lunarAt(data.termNames, index)
            }
        }
        return ""
    }

    private static func makeTerm(_ name: String, parts: LunarCivilDate, nowJdn: Int, isNext: Bool) -> LunarTerm {
        let termJdn = lunarJDN(parts)
        let days = isNext ? (termJdn - nowJdn) : (nowJdn - termJdn)
        return LunarTerm(name: name, date: lunarFormatDate(parts), days: days)
    }

    private static func getAdjacentTerms(_ date: LunarCivilDate, data: LunarData) -> (next: LunarTerm?, prev: LunarTerm?) {
        let value = date.year * 10000 + date.month * 100 + date.day
        let nowJdn = lunarJDN(date)
        var next: LunarTerm?
        var prev: LunarTerm?

        for index in 0..<24 {
            // 注意：tv 为空（该年无数据）时不能参与比较。
            guard let tv = termValue(date.year, index, data: data) else { continue }
            if tv > value {
                if let parts = termDateParts(date.year, index, data: data) {
                    next = makeTerm(lunarAt(data.termNames, index), parts: parts, nowJdn: nowJdn, isNext: true)
                }
                break
            }
        }
        for index in stride(from: 23, through: 0, by: -1) {
            guard let tv = termValue(date.year, index, data: data) else { continue }
            if tv < value {
                if let parts = termDateParts(date.year, index, data: data) {
                    prev = makeTerm(lunarAt(data.termNames, index), parts: parts, nowJdn: nowJdn, isNext: false)
                }
                break
            }
        }

        if next == nil {
            let nextYear = date.year + 1
            if nextYear >= data.minYear, nextYear <= data.maxYear,
               let parts = termDateParts(nextYear, 0, data: data) {
                next = makeTerm(lunarAt(data.termNames, 0), parts: parts, nowJdn: nowJdn, isNext: true)
            }
        }
        if prev == nil {
            let prevYear = date.year - 1
            if prevYear >= data.minYear, prevYear <= data.maxYear,
               let parts = termDateParts(prevYear, 23, data: data) {
                prev = makeTerm(lunarAt(data.termNames, 23), parts: parts, nowJdn: nowJdn, isNext: false)
            }
        }
        return (next, prev)
    }

    // MARK: 公历 -> 农历

    private static func solarToLunar(_ date: LunarCivilDate, data: LunarData) -> LunarDatePart? {
        if date.year < data.minYear || date.year > data.maxYear { return nil }
        let dateJdn = lunarJDN(date)

        var lunarYear = date.year
        let firstCnyIndex = lunarYear - data.lunarMinYear
        guard firstCnyIndex >= 0, firstCnyIndex < data.cny.count, data.cny[firstCnyIndex].count >= 2 else { return nil }
        let firstCny = data.cny[firstCnyIndex]
        if date.month < firstCny[0] || (date.month == firstCny[0] && date.day < firstCny[1]) {
            lunarYear -= 1
        }
        if lunarYear < data.lunarMinYear || lunarYear > data.lunarMaxYear { return nil }

        let cnyIndex = lunarYear - data.lunarMinYear
        guard cnyIndex >= 0, cnyIndex < data.cny.count, data.cny[cnyIndex].count >= 2 else { return nil }
        let cny = data.cny[cnyIndex]
        let startJdn = lunarJDN(lunarYear, cny[0], cny[1])
        var offset = dateJdn - startJdn

        let yearIndex = lunarYear - data.lunarMinYear
        guard yearIndex >= 0, yearIndex < data.years.count else { return nil }
        let entry = data.years[yearIndex]
        guard !entry.isEmpty else { return nil }
        let leap = entry[0]
        let lengths = Array(entry.dropFirst())
        var index = 0
        while index < lengths.count && offset >= lengths[index] {
            offset -= lengths[index]
            index += 1
        }
        if index >= lengths.count { return nil }

        let lunarMonth: Int
        var isLeap = false
        if leap > 0 && index == leap {
            lunarMonth = leap
            isLeap = true
        } else if leap > 0 && index > leap {
            lunarMonth = index
        } else {
            lunarMonth = index + 1
        }
        return LunarDatePart(year: lunarYear, month: lunarMonth, day: offset + 1, isLeap: isLeap)
    }

    // MARK: 干支

    private static func jiaZiIndex(_ ganIndex: Int, _ zhiIndex: Int) -> Int {
        let index = ganIndex * 12 + zhiIndex
        guard index >= 0, index < jiaZiTable.count else { return -1 }
        return jiaZiTable[index]
    }

    private static func jiaZiIndexFromGanZhi(_ ganZhi: String) -> Int {
        let chars = Array(ganZhi)
        guard chars.count >= 2 else { return 0 }
        guard let ganIndex = gan.firstIndex(of: String(chars[0])),
              let zhiIndex = zhi.firstIndex(of: String(chars[1])) else { return 0 }
        return jiaZiIndex(ganIndex, zhiIndex)
    }

    private static func hex2(_ value: Int) -> String {
        if value < 0 { return "" }
        let text = String(value, radix: 16, uppercase: true)
        if text.count >= 2 { return text }
        return String(repeating: "0", count: 2 - text.count) + text
    }

    /// 日干支与月干支上下文（月干支按节气、年干支按立春）。
    private static func getGanZhiContext(_ date: LunarCivilDate, data: LunarData) -> LunarGanZhiContext {
        let offset = lunarJDN(date) - 11
        let dayGanIndex = lunarPosMod(offset, 10)
        let dayZhiIndex = lunarPosMod(offset, 12)

        let value = date.year * 10000 + date.month * 100 + date.day
        let liChun = termValue(date.year, 2, data: data) ?? 0
        let gzYear: Int
        let monthIndex: Int
        if value >= liChun {
            gzYear = date.year
            var count = 0
            var i = 4
            while i <= 22 {
                let tv = termValue(date.year, i, data: data) ?? 0
                if value >= tv {
                    count += 1
                } else {
                    break
                }
                i += 2
            }
            monthIndex = count
        } else {
            gzYear = date.year - 1
            let xiaoHan = termValue(date.year, 0, data: data) ?? 0
            monthIndex = value >= xiaoHan ? 11 : 10
        }

        let yearGanIndexByLiChun = lunarPosMod(gzYear - 4, 10)
        let yearZhiIndexByLiChun = lunarPosMod(gzYear - 4, 12)
        let monthOffset = (((yearGanIndexByLiChun % 5) + 1) * 2) % 10
        let monthGanIndex = (monthIndex + monthOffset) % 10
        let monthZhiIndex = (monthIndex + 2) % 12

        return LunarGanZhiContext(
            dayGanIndex: dayGanIndex,
            dayZhiIndex: dayZhiIndex,
            monthGanIndex: monthGanIndex,
            monthZhiIndex: monthZhiIndex,
            yearGanIndexByLiChun: yearGanIndexByLiChun,
            yearZhiIndexByLiChun: yearZhiIndexByLiChun,
            dayGanZhi: lunarAt(gan, dayGanIndex) + lunarAt(zhi, dayZhiIndex),
            monthGanZhi: lunarAt(gan, monthGanIndex) + lunarAt(zhi, monthZhiIndex)
        )
    }

    // MARK: 宜忌（逐字符扫描 dayYiJi，与 JS 完全一致）

    private static func getDayYi(monthGanZhi: String, dayGanZhi: String, data: LunarData) -> [String] {
        var list: [String] = []
        let dayHex = hex2(jiaZiIndexFromGanZhi(dayGanZhi))
        let monthHex = hex2(jiaZiIndexFromGanZhi(monthGanZhi))
        let needle = dayHex + "="
        var right = data.dayYiJi as NSString
        var index = lunarIndexOf(right, needle)
        while index > -1 {
            right = lunarSubstringFrom(right, index + 3) as NSString
            var left = right
            let eq = lunarIndexOf(left, "=")
            if eq > -1 {
                left = lunarSubstring(left, 0, eq - 2) as NSString
            }
            let colon = lunarIndexOf(left, ":")
            let months = lunarSubstring(left, 0, colon) as NSString
            var matched = false
            var i = 0
            while i < months.length {
                if lunarSubstring(months, i, i + 2) == monthHex {
                    matched = true
                    break
                }
                i += 2
            }
            if matched {
                let colonIndex = lunarIndexOf(left, ":")
                var ys = lunarSubstringFrom(left, colonIndex + 1) as NSString
                let comma = lunarIndexOf(ys, ",")
                ys = lunarSubstring(ys, 0, comma) as NSString
                var j = 0
                while j < ys.length {
                    let pair = lunarSubstring(ys, j, j + 2)
                    if let n = Int(pair, radix: 16), n >= 0, n < data.yiJi.count {
                        list.append(data.yiJi[n])
                    }
                    j += 2
                }
                break
            }
            index = lunarIndexOf(right, needle)
        }
        if list.count < 1 {
            list.append(data.shenSha.first ?? "无")
        }
        return list
    }

    private static func getDayJi(monthGanZhi: String, dayGanZhi: String, data: LunarData) -> [String] {
        var list: [String] = []
        let dayHex = hex2(jiaZiIndexFromGanZhi(dayGanZhi))
        let monthHex = hex2(jiaZiIndexFromGanZhi(monthGanZhi))
        let needle = dayHex + "="
        var right = data.dayYiJi as NSString
        var index = lunarIndexOf(right, needle)
        while index > -1 {
            right = lunarSubstringFrom(right, index + 3) as NSString
            var left = right
            let eq = lunarIndexOf(left, "=")
            if eq > -1 {
                left = lunarSubstring(left, 0, eq - 2) as NSString
            }
            let colon = lunarIndexOf(left, ":")
            let months = lunarSubstring(left, 0, colon) as NSString
            var matched = false
            var i = 0
            while i < months.length {
                if lunarSubstring(months, i, i + 2) == monthHex {
                    matched = true
                    break
                }
                i += 2
            }
            if matched {
                let commaIndex = lunarIndexOf(left, ",")
                let js = lunarSubstringFrom(left, commaIndex + 1) as NSString
                var j = 0
                while j < js.length {
                    let pair = lunarSubstring(js, j, j + 2)
                    if let n = Int(pair, radix: 16), n >= 0, n < data.yiJi.count {
                        list.append(data.yiJi[n])
                    }
                    j += 2
                }
                break
            }
            index = lunarIndexOf(right, needle)
        }
        if list.count < 1 {
            list.append(data.shenSha.first ?? "无")
        }
        return list
    }

    // MARK: 吉神 / 凶煞

    private static func getShenSha(monthZhiIndex: Int, dayGanZhi: String, good: Bool, data: LunarData) -> [String] {
        var list: [String] = []
        var m = monthZhiIndex - 2
        if m < 0 { m += 12 }
        let dayHex = hex2(jiaZiIndexFromGanZhi(dayGanZhi))
        if m >= 0, m < data.dayShenSha.count {
            let table = data.dayShenSha[m]
            let pattern = ";\(dayHex)(.[^;]*)"
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let ns = table as NSString
                let fullRange = NSRange(location: 0, length: ns.length)
                if let match = regex.firstMatch(in: table, options: [], range: fullRange) {
                    let capture = match.range(at: 1)
                    if capture.location != NSNotFound, capture.location + capture.length <= ns.length {
                        let payload = ns.substring(with: capture) as NSString
                        var i = 0
                        while i < payload.length {
                            let pair = lunarSubstring(payload, i, i + 2)
                            if let n = Int(pair, radix: 16) {
                                let qualifies: Bool = good ? (n < 60) : (n >= 60)
                                if qualifies {
                                    let target = n + 1
                                    if target >= 0, target < data.shenSha.count {
                                        list.append(data.shenSha[target])
                                    }
                                }
                            }
                            i += 2
                        }
                    }
                }
            }
        }
        if list.count < 1 {
            list.append(data.shenSha.first ?? "无")
        }
        return list
    }

    private static func positionDesc(_ key: String, data: LunarData) -> String {
        if let value = data.positionDesc[key], !value.isEmpty { return value }
        return key
    }

    private static func getTaiSui(jiaZi: Int, yearZhiIndexByLiChun: Int, data: LunarData) -> String {
        // 甲子、丙子、戊子、庚子、壬子五旬的前六日，分别值震、离、中、兑、坎；
        // 其余日按年支取太岁方位。
        let group = jiaZi / 12
        let within = jiaZi % 12
        let byDay = ["震", "离", "中", "兑", "坎"]
        if group >= 0, group < 5, within <= 5 {
            return lunarAt(byDay, group)
        }
        let fallback = lunarAt(data.positionTaiSuiYear, yearZhiIndexByLiChun)
        return fallback.isEmpty ? "中" : fallback
    }

    // MARK: 主入口

    private static func buildDay(_ dateStr: String, withAlmanac: Bool) -> LunarDay? {
        guard let data = data, let parsed = lunarParseDate(dateStr) else { return nil }
        let parsedJdn = lunarJDN(parsed)
        let weekday = lunarPosMod(parsedJdn + 1, 7) // 0 = 周日 … 6 = 周六

        let lunar = solarToLunar(parsed, data: data)
        let term = getTermOn(parsed, data: data)
        let adjacent = getAdjacentTerms(parsed, data: data)
        let nextTerm = adjacent.next
        let prevTerm = adjacent.prev

        // 公历节日（键为 "月-日"，不补零）。
        var solarFestivals: [String] = []
        if let name = data.solarFestivals["\(parsed.month)-\(parsed.day)"], !name.isEmpty {
            solarFestivals = [name]
        }

        // 农历节日（闰月不取）。
        var lunarFestivals: [String] = []
        if let l = lunar, !l.isLeap {
            if let name = data.lunarFestivals["\(l.month)-\(l.day)"], !name.isEmpty {
                lunarFestivals = [name]
            }
        }
        var lunarOtherFestivals: [String] = []
        if let l = lunar, !l.isLeap {
            lunarOtherFestivals = data.lunarOtherFestivals["\(l.month)-\(l.day)"] ?? []
        }

        let nextDate = lunarNextDay(parsed)
        let nextLunar = solarToLunar(nextDate, data: data)

        // 除夕：腊月廿九/三十，且次日进入下一农历年。
        if let l = lunar, l.month == 12, l.day >= 29, let nl = nextLunar, nl.year != l.year {
            lunarFestivals.append("除夕")
        }
        // 寒食节：清明前一日。
        if getTermOn(nextDate, data: data) == "清明" {
            lunarOtherFestivals.append("寒食节")
        }
        // 春社 / 秋社：立春、立秋后第 40 + (4 - 日干序) 天。
        let sheTerms: [(Int, String)] = [(2, "春社"), (14, "秋社")]
        for (termIndex, name) in sheTerms {
            guard let parts = termDateParts(parsed.year, termIndex, data: data) else { continue }
            let termJdn = lunarJDN(parts)
            let termGanIndex = lunarPosMod(termJdn - 11, 10)
            var offset = 4 - termGanIndex
            if offset < 0 { offset += 10 }
            if termJdn + offset + 40 == parsedJdn {
                lunarOtherFestivals.append(name)
            }
        }

        let holiday: LunarHoliday? = data.holidays[dateStr]
        let isRest: Bool
        if let h = holiday {
            isRest = !h.isWork
        } else {
            isRest = (weekday == 0 || weekday == 6)
        }
        let isWorkday = !isRest
        let badge: String
        if let h = holiday {
            badge = h.isWork ? "班" : "休"
        } else {
            badge = ""
        }

        var ctx: LunarGanZhiContext?
        if lunar != nil {
            ctx = getGanZhiContext(parsed, data: data)
        }

        var lunarInfo: LunarInfo?
        if let l = lunar, let c = ctx {
            let yearGanZhi = lunarAt(gan, lunarPosMod(l.year - 4, 10)) + lunarAt(zhi, lunarPosMod(l.year - 4, 12))
            let zodiac = lunarAt(shengXiao, lunarPosMod(l.year - 4, 12))
            let monthName = lunarAt(monthNames, l.month)
            let monthLabel: String
            switch l.month {
            case 1:
                monthLabel = "正月"
            case 11:
                monthLabel = "冬月"
            case 12:
                monthLabel = "腊月"
            default:
                monthLabel = monthName + "月"
            }
            let dayName = lunarAt(dayNames, l.day)
            let text = (l.isLeap ? "闰" : "") + monthLabel + dayName
            lunarInfo = LunarInfo(
                year: l.year,
                month: l.month,
                day: l.day,
                isLeap: l.isLeap,
                yearGanZhi: yearGanZhi,
                zodiac: zodiac,
                monthGanZhi: c.monthGanZhi,
                dayGanZhi: c.dayGanZhi,
                monthName: monthName,
                monthLabel: monthLabel,
                dayName: dayName,
                text: text
            )
        }

        var shortLabel = ""
        if !term.isEmpty {
            shortLabel = term
        } else if let h = holiday {
            shortLabel = h.name
        } else if let first = solarFestivals.first {
            shortLabel = first
        } else if let first = lunarFestivals.first {
            shortLabel = first
        } else if let first = lunarOtherFestivals.first {
            shortLabel = first
        } else if let info = lunarInfo {
            if info.day == 1 {
                shortLabel = ((lunar?.isLeap ?? false) ? "闰" : "") + info.monthLabel
            } else {
                shortLabel = info.dayName
            }
        }

        // 节日去重合并（保持 公历 -> 农历 -> 其他农历 的顺序）。
        var festivals: [String] = []
        var seen = Set<String>()
        for name in solarFestivals + lunarFestivals + lunarOtherFestivals {
            if seen.insert(name).inserted {
                festivals.append(name)
            }
        }

        var almanac: LunarAlmanac?
        if withAlmanac, let l = lunar, let c = ctx {
            almanac = buildAlmanac(weekday: weekday, lunar: l, ctx: c, data: data)
        }

        let weekdayName = "星期" + lunarAt(weekdayNames, weekday)
        return LunarDay(
            date: dateStr,
            weekday: weekday,
            weekdayName: weekdayName,
            supported: lunarInfo != nil,
            lunar: lunarInfo,
            term: term,
            nextTerm: nextTerm,
            prevTerm: prevTerm,
            solarFestivals: solarFestivals,
            lunarFestivals: lunarFestivals,
            lunarOtherFestivals: lunarOtherFestivals,
            festivals: festivals,
            holiday: holiday,
            isRest: isRest,
            isWorkday: isWorkday,
            badge: badge,
            shortLabel: shortLabel,
            almanac: almanac
        )
    }

    private static func buildAlmanac(weekday: Int, lunar: LunarDatePart, ctx: LunarGanZhiContext, data: LunarData) -> LunarAlmanac {
        let jiaZi = jiaZiIndex(ctx.dayGanIndex, ctx.dayZhiIndex)
        let monthZhi = lunarAt(zhi, ctx.monthZhiIndex)
        let tianShenOffset = data.zhiTianShenOffset[monthZhi] ?? 0
        let tianShen = lunarAt(data.tianShen, (ctx.dayZhiIndex + tianShenOffset) % 12 + 1)
        let tianShenType = data.tianShenType[tianShen] ?? ""
        let tianShenLuck = data.tianShenTypeLuck[tianShenType] ?? ""
        let zhiXing = lunarAt(data.zhiXing, lunarPosMod(ctx.dayZhiIndex - ctx.monthZhiIndex + 12, 12) + 1)
        let chongZhi = lunarAt(data.chong, ctx.dayZhiIndex)
        let chongShengXiao: String
        if let zhiIndex = zhi.firstIndex(of: chongZhi) {
            chongShengXiao = lunarAt(shengXiao, zhiIndex)
        } else {
            chongShengXiao = ""
        }
        let dayGanZhi = ctx.dayGanZhi
        let monthGanZhi = ctx.monthGanZhi
        let dayGan = lunarAt(gan, ctx.dayGanIndex)
        let dayZhi = lunarAt(zhi, ctx.dayZhiIndex)
        let monthTaiSuiIndex = lunarPosMod(ctx.monthZhiIndex - 2 + 12, 12)
        let monthTaiSuiOptions = ["艮", lunarAt(data.positionGan, ctx.monthGanIndex), "坤", "巽"]
        let monthTaiSui = lunarAt(monthTaiSuiOptions, monthTaiSuiIndex % 4)
        let chongGan = lunarAt(data.chongGan, ctx.dayGanIndex)
        let chongGanTie = lunarAt(data.chongGanTie, ctx.dayGanIndex)
        let chongDesc = "(" + chongGan + chongZhi + ")" + chongShengXiao
        let sha = data.sha[dayZhi] ?? ""
        let naYin = data.naYin[dayGanZhi] ?? ""
        let pengZuGan = lunarAt(data.pengZuGan, ctx.dayGanIndex + 1)
        let pengZuZhi = lunarAt(data.pengZuZhi, ctx.dayZhiIndex + 1)
        let xi = positionDesc(lunarAt(data.positionXi, ctx.dayGanIndex + 1), data: data)
        let fu = positionDesc(lunarAt(data.positionFu2, ctx.dayGanIndex + 1), data: data)
        let fuAlt = positionDesc(lunarAt(data.positionFu, ctx.dayGanIndex + 1), data: data)
        let cai = positionDesc(lunarAt(data.positionCai, ctx.dayGanIndex + 1), data: data)
        let yangGui = positionDesc(lunarAt(data.positionYangGui, ctx.dayGanIndex + 1), data: data)
        let yinGui = positionDesc(lunarAt(data.positionYinGui, ctx.dayGanIndex + 1), data: data)
        let tai = lunarAt(data.positionTaiDay, jiaZi)
        let monthTai = lunar.isLeap ? "" : lunarAt(data.positionTaiMonth, lunar.month - 1)
        let taiSui = positionDesc(
            getTaiSui(jiaZi: jiaZi, yearZhiIndexByLiChun: ctx.yearZhiIndexByLiChun, data: data),
            data: data
        )
        let taiSuiMonth = positionDesc(monthTaiSui, data: data)
        let taiSuiYearRaw = lunarAt(data.positionTaiSuiYear, ctx.yearZhiIndexByLiChun)
        let taiSuiYear = positionDesc(taiSuiYearRaw.isEmpty ? "中" : taiSuiYearRaw, data: data)
        let xiu = data.xiu["\(dayZhi)\(weekday)"] ?? ""
        let xiuLuck = data.xiuLuck[xiu] ?? ""
        let wuXingGan = data.wuXingGan[dayGan] ?? ""
        let wuXingZhi = data.wuXingZhi[dayZhi] ?? ""

        return LunarAlmanac(
            dayGanZhi: dayGanZhi,
            monthGanZhi: monthGanZhi,
            yi: getDayYi(monthGanZhi: monthGanZhi, dayGanZhi: dayGanZhi, data: data),
            ji: getDayJi(monthGanZhi: monthGanZhi, dayGanZhi: dayGanZhi, data: data),
            jiShen: getShenSha(monthZhiIndex: ctx.monthZhiIndex, dayGanZhi: dayGanZhi, good: true, data: data),
            xiongSha: getShenSha(monthZhiIndex: ctx.monthZhiIndex, dayGanZhi: dayGanZhi, good: false, data: data),
            chong: chongZhi,
            chongGan: chongGan,
            chongGanTie: chongGanTie,
            chongShengXiao: chongShengXiao,
            chongDesc: chongDesc,
            sha: sha,
            tianShen: tianShen,
            tianShenType: tianShenType,
            tianShenLuck: tianShenLuck,
            zhiXing: zhiXing,
            naYin: naYin,
            pengZuGan: pengZuGan,
            pengZuZhi: pengZuZhi,
            xi: xi,
            fu: fu,
            fuAlt: fuAlt,
            cai: cai,
            yangGui: yangGui,
            yinGui: yinGui,
            tai: tai,
            monthTai: monthTai,
            taiSui: taiSui,
            taiSuiMonth: taiSuiMonth,
            taiSuiYear: taiSuiYear,
            xiu: xiu,
            xiuLuck: xiuLuck,
            wuXingGan: wuXingGan,
            wuXingZhi: wuXingZhi
        )
    }
}
