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

/// 设计 token：宣纸暖白 / 松墨绿 / 朱砂橙，颜色随系统外观（由 settings.theme 驱动）自动切换。
enum Theme {
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }

    private static func dynamicAlpha(light: UInt32, lightAlpha: CGFloat, dark: UInt32, darkAlpha: CGFloat) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }

    // 基础
    static let bg = dynamic(light: 0xF7F4EE, dark: 0x161513)
    static let surface = dynamic(light: 0xFDFBF7, dark: 0x1C1A18)
    static let bgSoft = dynamic(light: 0xEFE9DF, dark: 0x242120)
    static let ink = dynamic(light: 0x1F1B16, dark: 0xEFE9DE)
    static let inkSoft = dynamic(light: 0x4A4238, dark: 0xC9C1B4)
    static let muted = dynamic(light: 0x5E554A, dark: 0xAAA398)
    static let muted2 = dynamic(light: 0x7B7266, dark: 0x8A847A)
    static let line = dynamicAlpha(light: 0x1F1B16, lightAlpha: 0.12, dark: 0xEFE9DE, darkAlpha: 0.13)
    static let lineStrong = dynamicAlpha(light: 0x1F1B16, lightAlpha: 0.24, dark: 0xEFE9DE, darkAlpha: 0.26)

    // 主色 / 强调色
    static let primary = dynamic(light: 0x1D5648, dark: 0x6FB3A0)
    static let primarySoft = dynamic(light: 0xE3EBE7, dark: 0x1F2D28)
    static let primaryInk = dynamic(light: 0xFDFBF7, dark: 0x10201B)
    static let accent = dynamic(light: 0xC2402A, dark: 0xE0684F)
    static let accentSoft = dynamic(light: 0xF3E2DC, dark: 0x35211C)

    // 语义色
    static let blue = dynamic(light: 0x355F7D, dark: 0x8FB3CF)
    static let green = dynamic(light: 0x2F6B4F, dark: 0x7FB596)
    static let gold = dynamic(light: 0x86601F, dark: 0xCFA96A)
    static let violet = dynamic(light: 0x5D5476, dark: 0xB3A8CC)
    static let red = dynamic(light: 0xA3352C, dark: 0xE08B80)

    // hero（总览天气卡 / 顶部卡片），深色下略提亮墨绿
    static let heroBg = dynamic(light: 0x1D5648, dark: 0x24473D)
    static let heroInk = Color(hex: 0xF7F4EE)
    static let heroInkSoft = Color(hex: 0xF7F4EE).opacity(0.74)
    static let heroLine = Color(hex: 0xF7F4EE).opacity(0.18)

    // 间距
    static let pagePadding: CGFloat = 16
    static let cardRadius: CGFloat = 16

    static func projectColor(_ hex: String?) -> Color {
        let raw = (hex ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if ShijiConst.isHexColor(raw) {
            // 深色模式里把项目色稍微提亮，避免在深底上发闷
            return Color(UIColor { trait in
                let base = UIColor(hexString: raw)
                if trait.userInterfaceStyle == .dark {
                    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                    base.getRed(&r, green: &g, blue: &b, alpha: &a)
                    let mix: CGFloat = 0.28
                    return UIColor(red: min(1, r + (1 - r) * mix), green: min(1, g + (1 - g) * mix), blue: min(1, b + (1 - b) * mix), alpha: a)
                }
                return base
            })
        }
        return primary
    }

    static func statusColors(_ status: String) -> (fg: Color, bg: Color) {
        switch status {
        case "active": return (primary, primarySoft)
        case "paused": return (gold, dynamicAlpha(light: 0x86601F, lightAlpha: 0.14, dark: 0xCFA96A, darkAlpha: 0.16))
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
