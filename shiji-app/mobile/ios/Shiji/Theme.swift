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

    /// 动态颜色：按当前 trait 的浅色 / 深色外观取色。
    static func dynamic(light: UInt32, lightAlpha: CGFloat = 1, dark: UInt32, darkAlpha: CGFloat = 1) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        }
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

/// 设计 token：浅色「清岚」（默认）+ 深色「夜岚」，与 Web `styles.css` 的
/// `:root` / `:root[data-theme="dark"]` 一一对应。
///
/// 所有 token 都是 `UIColor` 动态色：按视图所处的 `colorScheme` 实时解析。
/// App 内主题由 `settings.theme` 决定（见 `RootView.shijiTheme(_:)` 的
/// `.preferredColorScheme`），不跟随系统；系统级 UI（状态栏、导航栏、弹层、
/// 浏览器控件等）也会随 `.preferredColorScheme` 同步切换。
enum Theme {
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor.dynamic(light: light, dark: dark))
    }

    private static func dynamicAlpha(light: UInt32, lightAlpha: CGFloat, dark: UInt32, darkAlpha: CGFloat) -> Color {
        Color(UIColor.dynamic(light: light, lightAlpha: lightAlpha, dark: dark, darkAlpha: darkAlpha))
    }

    // MARK: 品牌标识（两套主题下都保持常量，深色不反色 logo 方印）

    static let brandGreen = Color(hex: 0x4A7663)
    static let brandGreenDeep = Color(hex: 0x3C6353)
    static let brandPaper = Color(hex: 0xFFFEFB)
    static let brandRed = Color(hex: 0xC88061)

    // MARK: 基础

    static let bg = dynamic(light: 0xF6F9F7, dark: 0x141A17)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x1A211E)
    static let bgSoft = dynamic(light: 0xEBF1EE, dark: 0x1E2622)
    static let ink = dynamic(light: 0x25322C, dark: 0xE7EEE9)
    static let inkSoft = dynamic(light: 0x4B5B54, dark: 0xBECCC4)
    static let muted = dynamic(light: 0x5E6F67, dark: 0x97A8A0)
    static let muted2 = dynamic(light: 0x8C9C94, dark: 0x788A81)
    static let line = dynamicAlpha(light: 0x25322C, lightAlpha: 0.10, dark: 0xE7EEE9, darkAlpha: 0.12)
    static let lineStrong = dynamicAlpha(light: 0x25322C, lightAlpha: 0.20, dark: 0xE7EEE9, darkAlpha: 0.24)

    // MARK: 主色 / 强调色

    static let primary = dynamic(light: 0x4A7663, dark: 0x8BC0A8)
    static let primarySoft = dynamic(light: 0xE4EFE9, dark: 0x20322A)
    static let primaryInk = dynamic(light: 0xFFFFFF, dark: 0x0F211A)
    static let accent = dynamic(light: 0xA86045, dark: 0xD89A7F)
    static let accentStrong = dynamic(light: 0x8A4A32, dark: 0xE4B29A)
    static let accentSoft = dynamic(light: 0xF6E9E2, dark: 0x33241E)

    // MARK: 语义色

    static let blue = dynamic(light: 0x4A7288, dark: 0x90B4CA)
    static let blueSoft = dynamic(light: 0xE8F0F4, dark: 0x1D2A32)
    static let green = dynamic(light: 0x4B7F62, dark: 0x8FC2A4)
    static let greenSoft = dynamic(light: 0xE7F1EA, dark: 0x1E2E25)
    static let gold = dynamic(light: 0x8A6E3A, dark: 0xCBB17C)
    static let goldSoft = dynamic(light: 0xF4EEE1, dark: 0x2C271C)
    static let violet = dynamic(light: 0x776A96, dark: 0xB3A8CC)
    static let violetSoft = dynamic(light: 0xEFECF6, dark: 0x272333)
    static let red = dynamic(light: 0xA95850, dark: 0xDE9B91)
    static let redSoft = dynamic(light: 0xF7E8E5, dark: 0x33211F)

    // MARK: hero（总览今日卡片）：浅色清岚玻璃 / 深色夜岚玻璃

    static let heroBg = dynamic(light: 0xEDF5F1, dark: 0x1D2622)
    static let heroBgSoft = dynamic(light: 0xE6F0EB, dark: 0x18201D)
    static let heroInk = dynamic(light: 0x25322C, dark: 0xE7EEE9)
    static let heroInkSoft = dynamic(light: 0x5E6F67, dark: 0x97A8A0)
    static let heroLine = dynamicAlpha(light: 0x4A7663, lightAlpha: 0.18, dark: 0x8BC0A8, darkAlpha: 0.20)

    // MARK: 天气 hero（深绿渐变卡：两套主题都保持深绿，保证卡上白字对比）

    static let weatherHeroTop = dynamic(light: 0x1E5A4B, dark: 0x1F4C41)
    static let weatherHeroBottom = dynamic(light: 0x163F35, dark: 0x14332C)
    static let weatherHeroShadow = dynamicAlpha(light: 0x143C34, lightAlpha: 0.26, dark: 0x000000, darkAlpha: 0.45)

    // MARK: 间距

    static let pagePadding: CGFloat = 16
    static let cardRadius: CGFloat = 16

    // MARK: 主题解析

    /// 设置项里的 theme 值 → SwiftUI ColorScheme（不跟随系统）。
    static func scheme(for theme: String) -> ColorScheme {
        theme == "dark" ? .dark : .light
    }

    /// 设置页「外观」卡片里的缩略预览配色：
    /// 固定代表各自主题（浅色预览恒为清岚、深色预览恒为夜岚），不随当前主题变化。
    struct Preview {
        let bg: Color
        let surface: Color
        let ink: Color
        let primary: Color
        let accent: Color
        let line: Color
    }

    static let lightPreview = Preview(
        bg: Color(hex: 0xF6F9F7),
        surface: Color(hex: 0xFFFFFF),
        ink: Color(hex: 0x25322C),
        primary: Color(hex: 0x4A7663),
        accent: Color(hex: 0xA86045),
        line: Color(hex: 0x25322C).opacity(0.10)
    )

    static let darkPreview = Preview(
        bg: Color(hex: 0x141A17),
        surface: Color(hex: 0x1A211E),
        ink: Color(hex: 0xE7EEE9),
        primary: Color(hex: 0x8BC0A8),
        accent: Color(hex: 0xD89A7F),
        line: Color(hex: 0xE7EEE9).opacity(0.12)
    )

    // MARK: 项目 / 状态色

    /// 项目色是用户数据（保存 hex），不随主题变化；缺省用清岚绿。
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
        case "paused": return (gold, goldSoft)
        case "done": return (muted, bgSoft)
        default: return (inkSoft, bgSoft)
        }
    }
}

// MARK: - 常用修饰

extension View {
    /// 卡片：主题表面 + 细描边 + 同心圆角。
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
