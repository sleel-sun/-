import SwiftUI
import UIKit

// MARK: - 顶栏

/// 每个 tab 页的顶栏：左侧眉题 + 标题 + 副标题，右侧助手、设置，以及可选的「+」。
struct PageTopBar: View {
    @EnvironmentObject var router: Router
    let title: String
    var subtitle: String? = nil
    var eyebrow: String? = "时迹"
    var showsAdd: Bool = false
    var addAccessibilityLabel: String = "新建"
    var onAdd: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                if let eyebrow = eyebrow {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Theme.accent)
                            .frame(width: 3, height: 10)
                        Text(eyebrow)
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(2)
                            .foregroundColor(Theme.accent)
                    }
                }
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if let subtitle = subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 6)
            HStack(spacing: 8) {
                if showsAdd, let onAdd = onAdd {
                    TopIconButton(symbol: "plus", label: addAccessibilityLabel, action: onAdd)
                }
                TopIconButton(symbol: "bubble.left.and.bubble.right", label: "AI 助手") {
                    router.sheet = .assistant
                }
                TopIconButton(symbol: "gearshape", label: "设置") {
                    router.sheet = .settings
                }
            }
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(Theme.bg)
    }
}

struct TopIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.inkSoft)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Theme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Theme.line, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 卡片右上角的小「+」。
struct MiniAddButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                Text(label)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundColor(Theme.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.primarySoft)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 小组件

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Theme.ink)
            Spacer(minLength: 6)
            if let trailing = trailing, let action = action {
                Button(action: action) {
                    HStack(spacing: 2) {
                        Text(trailing).font(.system(size: 12.5, weight: .semibold))
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(Theme.muted)
                    .padding(.vertical, 4)
                    .padding(.leading, 8)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct PillLabel: View {
    let text: String
    var fg: Color = Theme.primary
    var bg: Color = Theme.primarySoft
    var size: CGFloat = 11

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous).fill(bg)
            )
            .lineLimit(1)
    }
}

struct ChipButton: View {
    let title: String
    var selected: Bool = false
    var dotColor: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let dotColor = dotColor {
                    Circle().fill(dotColor).frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundColor(selected ? Theme.primaryInk : Theme.inkSoft)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(selected ? Theme.primary : Theme.surface)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(selected ? Color.clear : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct ProgressBar: View {
    let value: Double
    var color: Color = Theme.primary
    var track: Color = Theme.bgSoft
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous).fill(track)
                Capsule(style: .continuous)
                    .fill(color)
                    .frame(width: max(0, min(1, value.isFinite ? value : 0)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

struct EmptyHint: View {
    let symbol: String
    let title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundColor(Theme.muted2)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.inkSoft)
            if let message = message, !message.isEmpty {
                Text(message)
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.muted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule(style: .continuous).fill(Theme.primarySoft))
                    .buttonStyle(.plain)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 12)
    }
}

// MARK: - 表单控件

extension View {
    func fieldStyle(multiline: Bool = false) -> some View {
        self
            .font(.system(size: 15))
            .foregroundColor(Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, multiline ? 10 : 11)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.bgSoft)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
    }
}

struct ShijiTextField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var autocapitalization: TextInputAutocapitalization = .sentences
    var disableAutocorrection: Bool = false
    var isSecure: Bool = false
    var submitLabel: SubmitLabel = .done
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        Group {
            if isSecure {
                SecureField("", text: $text, prompt: Text(placeholder).foregroundColor(Theme.muted2))
            } else {
                TextField("", text: $text, prompt: Text(placeholder).foregroundColor(Theme.muted2))
            }
        }
        .keyboardType(keyboard)
        .textInputAutocapitalization(autocapitalization)
        .autocorrectionDisabled(disableAutocorrection)
        .submitLabel(submitLabel)
        .onSubmit { onSubmit?() }
        .fieldStyle()
    }
}

struct FieldLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Theme.muted)
    }
}

/// 下拉选择：显示当前值，点开是系统菜单。
struct MenuField<Content: View>: View {
    let text: String
    var isPlaceholder: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 6) {
                Text(text)
                    .font(.system(size: 15))
                    .foregroundColor(isPlaceholder ? Theme.muted2 : Theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.muted2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.bgSoft)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
    }
}

struct NoticeText: View {
    let text: String
    var isError: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(isError ? Theme.accent : Theme.green)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundColor(isError ? Theme.accent : Theme.inkSoft)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 按钮样式

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Theme.primaryInk)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.primary)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct TonalButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Theme.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.primarySoft)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct DangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Theme.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.accentSoft)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SmallPlainButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(Theme.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.primarySoft)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

// MARK: - Toast

enum ToastKind {
    case info, success, error
}

struct ToastMessage: Equatable, Identifiable {
    let id = UUID()
    let text: String
    var kind: ToastKind = .info
}

struct ToastView: View {
    let message: ToastMessage

    private var symbol: String {
        switch message.kind {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    private var iconColor: Color {
        switch message.kind {
        case .info: return Theme.primaryInk
        case .success: return Theme.primaryInk
        case .error: return Theme.accent
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(iconColor)
            Text(message.text)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(message.kind == .error ? Theme.ink : Theme.primaryInk)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(message.kind == .error ? Theme.surface : Theme.primary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(message.kind == .error ? Theme.line : Color.clear, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 6)
        .padding(.horizontal, 24)
    }
}

// MARK: - 分类图标

enum CategoryIcon {
    static func symbol(_ category: String) -> String {
        switch category {
        case "餐饮": return "fork.knife"
        case "交通": return "tram.fill"
        case "居住": return "house.fill"
        case "购物": return "bag.fill"
        case "娱乐": return "gamecontroller.fill"
        case "医疗": return "cross.case.fill"
        case "学习": return "graduationcap.fill"
        case "工资": return "banknote.fill"
        case "奖金": return "gift.fill"
        case "理财": return "chart.line.uptrend.xyaxis"
        case "兼职": return "briefcase.fill"
        case "其他收入": return "plus.circle.fill"
        default: return "ellipsis.circle.fill"
        }
    }
}

// MARK: - 系统分享（导出备份）

enum SharePresenter {
    /// 在当前可见的最顶层控制器上打开系统分享面板；completion 在用户关闭面板后回调。
    /// 注意：调用方不要在 present 前 dismiss 自己的页面——等切页动画期间顶层控制器被dismiss，
    /// UIKit 会拒绝展示分享面板（表现为「只提示导出成功、分享面板不出现」）。
    @MainActor
    static func present(url: URL, completion: (() -> Void)? = nil) {
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let completion {
            activity.completionWithItemsHandler = { _, _, _, _ in
                DispatchQueue.main.async { completion() }
            }
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: { $0.isKeyWindow }) ?? scene?.windows.first else { return }
        var top = window.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        guard let presenter = top else { return }
        if let popover = activity.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        presenter.present(activity, animated: true)
    }
}
