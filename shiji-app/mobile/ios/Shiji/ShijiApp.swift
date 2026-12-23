import SwiftUI

// MARK: - 时迹 · 原生 iOS 应用入口

@main
@MainActor
struct ShijiApp: App {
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
