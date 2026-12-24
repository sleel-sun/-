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

    /// App 在前台时系统默认吞掉本地通知，这里让横幅、通知中心和声音照常出现。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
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
        completionHandler()
    }
}

extension Notification.Name {
    static let shijiOpenEvent = Notification.Name("shiji.openEvent")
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
                        // 回到前台：重排本地提醒，让通知与当前日程保持一致。
                        Task { @MainActor in
                            store.refreshReminders()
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
