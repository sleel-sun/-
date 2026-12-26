import SwiftUI

/// 农历节日 / 节气 / 节假日小标签的配色类型。
private enum AlmanacChipStyle: Equatable {
    case term
    case holiday
    case festival
}

/// 选中日期的农历 / 黄历卡片（对应 Web 版 `.almanac-card`）。
/// 数据由 `LunarEngine.dayFull(_:)` 提供；超出数据范围时显示一行提示。
struct AlmanacCard: View {
    let day: LunarDay
    @State private var showMore: Bool = false

    private let factColumns: [GridItem] = [
        GridItem(.flexible(), spacing: 10, alignment: .leading),
        GridItem(.flexible(), spacing: 10, alignment: .leading)
    ]

    init(day: LunarDay) {
        self.day = day
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let lunar = day.lunar, let almanac = day.almanac {
                headerBlock(lunar)
                festivalChips
                yijiBlock(almanac)
                factsBlock(almanac)
                moreBlock(almanac)
            } else {
                Text("该日期超出农历数据范围（1900–2101）")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .cardStyle(padding: 12)
    }

    // MARK: 标题 + 状态

    private func headerBlock(_ lunar: LunarInfo) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("农历\(lunar.text)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(lunar.yearGanZhi)年 · \(lunar.monthGanZhi)月 · \(lunar.dayGanZhi)日 · 属\(lunar.zodiac)")
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 6)
            statusPill
        }
    }

    private var statusText: String {
        if let holiday = day.holiday {
            return holiday.isWork ? "班" : "休"
        }
        return day.isRest ? "周末" : "工作日"
    }

    private var statusForeground: Color {
        if let holiday = day.holiday {
            return holiday.isWork ? Theme.muted : Theme.accent
        }
        return day.isRest ? Theme.accent : Theme.muted
    }

    private var statusBackground: Color {
        if let holiday = day.holiday {
            return holiday.isWork ? Theme.bgSoft : Theme.accentSoft
        }
        return day.isRest ? Theme.accentSoft : Theme.bgSoft
    }

    private var statusPill: some View {
        PillLabel(text: statusText, fg: statusForeground, bg: statusBackground, size: 10.5)
    }

    // MARK: 节气 / 节日 / 节假日标签

    private var chipItems: [(text: String, style: AlmanacChipStyle)] {
        var items: [(text: String, style: AlmanacChipStyle)] = []
        if !day.term.isEmpty {
            items.append((text: day.term, style: .term))
        }
        if let holiday = day.holiday {
            items.append((text: holiday.name, style: .holiday))
        }
        for festival in day.festivals {
            if festival == day.holiday?.name || festival == day.term { continue }
            items.append((text: festival, style: .festival))
        }
        return items
    }

    @ViewBuilder
    private var festivalChips: some View {
        if !chipItems.isEmpty {
            FlowLayout(spacing: 5, lineSpacing: 5) {
                ForEach(chipItems.indices, id: \.self) { index in
                    chipView(chipItems[index].text, style: chipItems[index].style)
                }
            }
        }
    }

    private func chipForeground(_ style: AlmanacChipStyle) -> Color {
        switch style {
        case .term: return Theme.accent
        case .holiday: return Theme.primary
        case .festival: return Theme.gold
        }
    }

    private func chipBackground(_ style: AlmanacChipStyle) -> Color {
        switch style {
        case .term: return Theme.accentSoft
        case .holiday: return Theme.primarySoft
        case .festival: return Theme.bgSoft
        }
    }

    private func chipView(_ text: String, style: AlmanacChipStyle) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: style == .term ? .semibold : .medium))
            .foregroundColor(chipForeground(style))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(chipBackground(style))
            )
    }

    // MARK: 宜 / 忌

    private func yijiBlock(_ almanac: LunarAlmanac) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            yijiRow(key: "宜", items: almanac.yi, isYi: true)
            yijiRow(key: "忌", items: almanac.ji, isYi: false)
        }
        .padding(.top, 2)
    }

    private func yijiRow(key: String, items: [String], isYi: Bool) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(key)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isYi ? Theme.green : Theme.accent)
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isYi ? Theme.primarySoft : Theme.accentSoft)
                )
            FlowLayout(spacing: 4, lineSpacing: 4) {
                ForEach(items.indices, id: \.self) { index in
                    yijiChip(items[index], isYi: isYi)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func yijiChip(_ text: String, isYi: Bool) -> some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundColor(Theme.inkSoft)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule(style: .continuous)
                    .fill(isYi ? Theme.primarySoft.opacity(0.75) : Theme.accentSoft.opacity(0.75))
            )
    }

    // MARK: 冲煞 / 值神 / 建除 / 纳音 / 星宿 / 节气

    private var termText: String {
        if !day.term.isEmpty {
            return "今日 \(day.term)"
        }
        var parts: [String] = []
        if let prev = day.prevTerm {
            parts.append("\(prev.name) \(prev.days) 天前")
        }
        if let next = day.nextTerm {
            parts.append("\(next.name) \(next.days) 天后")
        }
        return parts.joined(separator: " · ")
    }

    private func chongShaText(_ almanac: LunarAlmanac) -> String {
        return "冲\(almanac.chongShengXiao)（\(almanac.chongGan)\(almanac.chong)）· 煞\(almanac.sha)"
    }

    private func factsBlock(_ almanac: LunarAlmanac) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            LazyVGrid(columns: factColumns, alignment: .leading, spacing: 6) {
                factItem("冲煞", chongShaText(almanac))
                factItem("值神", "\(almanac.tianShen) · \(almanac.tianShenType) · \(almanac.tianShenLuck)")
                factItem("建除", almanac.zhiXing)
                factItem("纳音", almanac.naYin)
                factItem("星宿", "\(almanac.xiu) · \(almanac.xiuLuck)")
                factItem("节气", termText)
            }
        }
        .padding(.top, 1)
    }

    private func factItem(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Theme.muted)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 11.5))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 更多黄历

    private func moreBlock(_ almanac: LunarAlmanac) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                showMore.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showMore ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                    Text("更多黄历")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundColor(Theme.primary)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showMore ? "收起更多黄历" : "展开更多黄历")

            if showMore {
                VStack(alignment: .leading, spacing: 6) {
                    wideFact("胎神", taiShenText(almanac))
                    wideFact("方位", "喜神 \(almanac.xi) · 福神 \(almanac.fu) · 财神 \(almanac.cai)")
                    wideFact("贵人", "阳贵 \(almanac.yangGui) · 阴贵 \(almanac.yinGui)")
                    wideFact("太岁", "日 \(almanac.taiSui) · 月 \(almanac.taiSuiMonth) · 年 \(almanac.taiSuiYear)")
                    wideFact("吉神", almanac.jiShen.joined(separator: " "))
                    wideFact("凶煞", almanac.xiongSha.joined(separator: " "))
                    wideFact("彭祖", "\(almanac.pengZuGan)；\(almanac.pengZuZhi)")
                    wideFact("五行", wuXingText(almanac))
                }
            }
        }
    }

    private func taiShenText(_ almanac: LunarAlmanac) -> String {
        if almanac.monthTai.isEmpty {
            return almanac.tai
        }
        return "\(almanac.tai) · 月胎神 \(almanac.monthTai)"
    }

    private func wuXingText(_ almanac: LunarAlmanac) -> String {
        let chars = Array(almanac.dayGanZhi)
        let dayGan = chars.count > 0 ? String(chars[0]) : ""
        let dayZhi = chars.count > 1 ? String(chars[1]) : ""
        return "日干 \(dayGan)\(almanac.wuXingGan) · 日支 \(dayZhi)\(almanac.wuXingZhi)"
    }

    private func wideFact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Theme.muted)
                .frame(width: 32, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 11.5))
                .foregroundColor(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
