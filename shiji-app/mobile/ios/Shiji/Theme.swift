import SwiftUI
import UIKit

// MARK: - 颜色工具

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }

    convenience init(hexString: String, alpha: CGFloat = 1) {
        let s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = s.hasPrefix("#") ? String(s.dropFirst()) : s
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = CGFloat((value >> 16) & 0xFF) / 255
        let g = CGFloat((value >> 8) & 0xFF) / 255
        let b = CGFloat(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(UIColor(hex: hex, alpha: CGFloat(alpha)))
    }

    init(hexString: String, alpha: Double = 1) {
        self.init(UIColor(hexString: hexString, alpha: CGFloat(alpha)))
    }
}

/// 设计 token：奶油底 / 咖啡棕 / 焦糖橙（统一浅色风格）。
enum Theme {
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor(hex: light))
    }

    private static func dynamicAlpha(light: UInt32, lightAlpha: CGFloat, dark: UInt32, darkAlpha: CGFloat) -> Color {
        Color(UIColor(hex: light, alpha: lightAlpha))
    }

    // 基础
    static let bg = dynamic(light: 0xF6F1EA, dark: 0xF6F1EA)
    static let surface = dynamic(light: 0xFFFDF9, dark: 0xFFFDF9)
    static let bgSoft = dynamic(light: 0xEBE2D6, dark: 0xEBE2D6)
    static let ink = dynamic(light: 0x2E231A, dark: 0x2E231A)
    static let inkSoft = dynamic(light: 0x56483B, dark: 0x56483B)
    static let muted = dynamic(light: 0x6E5E50, dark: 0x6E5E50)
    static let muted2 = dynamic(light: 0x8D7C6E, dark: 0x8D7C6E)
    static let line = dynamicAlpha(light: 0x2E231A, lightAlpha: 0.12, dark: 0x2E231A, darkAlpha: 0.12)
    static let lineStrong = dynamicAlpha(light: 0x2E231A, lightAlpha: 0.24, dark: 0x2E231A, darkAlpha: 0.24)

    // 主色 / 强调色
    static let primary = dynamic(light: 0x6B442A, dark: 0x6B442A)
    static let primarySoft = dynamic(light: 0xF0E7DC, dark: 0xF0E7DC)
    static let primaryInk = dynamic(light: 0xFFFDF9, dark: 0xFFFDF9)
    static let accent = dynamic(light: 0xB56235, dark: 0xB56235)
    static let accentSoft = dynamic(light: 0xF5E6D8, dark: 0xF5E6D8)

    // 语义色
    static let blue = dynamic(light: 0x4A708A, dark: 0x4A708A)
    static let green = dynamic(light: 0x4E7A5A, dark: 0x4E7A5A)
    static let gold = dynamic(light: 0x9A6F2E, dark: 0x9A6F2E)
    static let violet = dynamic(light: 0x7A667C, dark: 0x7A667C)
    static let red = dynamic(light: 0xA95833, dark: 0xA95833)

    // hero（总览今日卡片）：浅色奶油玻璃
    static let heroBg = dynamic(light: 0xF8F2E9, dark: 0xF8F2E9)
    static let heroInk = Color(hex: 0x2E231A)
    static let heroInkSoft = Color(hex: 0x6E5E50)
    static let heroLine = Color(hex: 0x6B442A).opacity(0.18)

    // 间距
    static let pagePadding: CGFloat = 16
    static let cardRadius: CGFloat = 16

    static func projectColor(_ hex: String?) -> Color {
        let raw = (hex ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if ShijiConst.isHexColor(raw) {
            return Color(UIColor(hexString: raw))
        }
        return primary
    }

    static func statusColors(_ status: String) -> (fg: Color, bg: Color) {
        switch status {
        case "active": return (primary, primarySoft)
        case "paused": return (gold, dynamicAlpha(light: 0x9A6F2E, lightAlpha: 0.14, dark: 0x9A6F2E, darkAlpha: 0.14))
        case "done": return (muted, bgSoft)
        default: return (inkSoft, bgSoft)
        }
    }
}

// MARK: - 常用修饰

extension View {
    /// 卡片：宣纸面 + 细描边 + 同心圆角。
    func cardStyle(padding: CGFloat = 16, radius: CGFloat = Theme.cardRadius) -> some View {
        self.padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
    }

    /// 页面水平留白与底部空间（让内容能滚出悬浮 FAB 与底栏）。
    func pageContentPadding(bottom: CGFloat = 104) -> some View {
        self.padding(.horizontal, Theme.pagePadding)
            .padding(.top, 4)
            .padding(.bottom, bottom)
    }
}

/// 带等宽数字的金额 / 温度文字样式。
struct NumericText: View {
    let text: String
    var size: CGFloat = 15
    var weight: Font.Weight = .semibold
    var color: Color = Theme.ink

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: weight, design: .rounded))
            .monospacedDigit()
            .foregroundColor(color)
    }
}
