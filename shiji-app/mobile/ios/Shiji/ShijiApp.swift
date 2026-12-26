import SwiftUI
import UIKit
import UserNotifications

// MARK: - 时迹 · 原生 iOS 应用入口

/// 通知代理：在 App 启动完成前挂上，负责前台弹出横幅和点击通知打开日程。
final class ShijiAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// App 在前台时系统默认吞掉本地通知，这里让横幅、通知中心、角标和声音照常出现。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound, .badge])
    }

    /// 点开通知：记下日程 id 并广播，RootView 收到后打开对应日程。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let eventId = response.notification.request.content.userInfo["eventId"] as? String,
           !eventId.isEmpty {
            ReminderScheduler.pendingOpenEventId = eventId
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .shijiOpenEvent, object: eventId)
            }
        }
        // 点开通知即视为已读：App 已在前台时 scenePhase 不变，这里单独广播一次清角标。
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .shijiRemindersRead, object: nil)
        }
        completionHandler()
    }

    /// SwiftUI App 走场景生命周期，桌面快捷方式由场景代理接收：这里把场景代理换成 ShijiSceneDelegate。
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = ShijiSceneDelegate.self
        return configuration
    }
}

extension Notification.Name {
    static let shijiOpenEvent = Notification.Name("shiji.openEvent")
    static let shijiShortcut = Notification.Name("shiji.shortcut")
    static let shijiRemindersRead = Notification.Name("shiji.remindersRead")
}

// MARK: - 桌面长按快捷方式（Home Screen Quick Actions）

/// 长按桌面图标出现的快捷方式；type 与 Info.plist 的 UIApplicationShortcutItems 一一对应。
enum ShijiShortcut: String {
    case newEvent = "com.shiji.app.shortcut.newEvent"
    case newTransaction = "com.shiji.app.shortcut.newTransaction"
    case newProject = "com.shiji.app.shortcut.newProject"
    case newNote = "com.shiji.app.shortcut.newNote"
}

/// 暂存快捷方式直到 RootView 消费：冷启动由场景代理从 connectionOptions.shortcutItem 记下，
/// 热启动由 windowScene(_:performActionFor:) 记下，两条路都发 .shijiShortcut 通知。
enum ShijiShortcuts {
    nonisolated(unsafe) static var pending: ShijiShortcut?

    static func handle(_ item: UIApplicationShortcutItem) {
        guard let shortcut = ShijiShortcut(rawValue: item.type) else { return }
        pending = shortcut
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .shijiShortcut, object: nil)
        }
    }

    static func consume() -> ShijiShortcut? {
        defer { pending = nil }
        return pending
    }
}

/// SwiftUI App 是场景生命周期：快捷方式不经过 AppDelegate 的 launchOptions / performActionFor，
/// 而是由场景代理送达。这里只接快捷方式，窗口内容仍由 SwiftUI 渲染。
final class ShijiSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let item = connectionOptions.shortcutItem {
            ShijiShortcuts.handle(item)
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        ShijiShortcuts.handle(shortcutItem)
        completionHandler(true)
    }
}

@main
@MainActor
struct ShijiApp: App {
    @UIApplicationDelegateAdaptor(ShijiAppDelegate.self) private var appDelegate
    @StateObject private var store = Store()
    @StateObject private var router = Router()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(router)
                .onChange(of: scenePhase) { phase in
                    switch phase {
                    case .active:
                        // 回到前台：提醒视为已读（角标清零），再重排本地提醒，让通知与当前日程保持一致。
                        Task { @MainActor in
                            store.markRemindersRead()
                        }
                    case .inactive, .background:
                        store.saveNow()
                    @unknown default:
                        break
                    }
                }
        }
    }
}
