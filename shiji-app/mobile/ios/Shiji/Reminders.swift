import Foundation
import UserNotifications

/// 本地通知：按事件 reminder 重排全部提醒（先取消旧的，再按全部即将到来的事件排）。
/// - 提醒时间已经过去、但日程还没结束：立即补发一次（和网页端一致，逾期不丢）。
/// - 每个提醒只补发一次：已触发标记落到 UserDefaults，30 天后自动清理。
final class ReminderScheduler {
    static let identifierPrefix = "shiji.reminder."
    private static let firedLogKey = "shiji.reminder.fired.v1"
    private static let maxPendingRequests = 60
    private static let firedKeepMs: Int64 = 30 * 24 * 60 * 60 * 1000

    /// 点开通知后待打开的日程 id：通知代理先写入，RootView 出现时消费。
    nonisolated(unsafe) static var pendingOpenEventId: String?
    /// 最近一次查到的系统通知授权状态，用来决定逾期补发要不要记入已触发。
    nonisolated(unsafe) static var isAuthorized = false

    /// 排程代次（只在主线程读写）：多次 rebuild 的异步回调交错时，只有最后一次生效。
    nonisolated(unsafe) private static var generation = 0

    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                ReminderScheduler.isAuthorized = Self.grants(settings.authorizationStatus)
                completion(settings.authorizationStatus)
            }
        }
    }

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    DispatchQueue.main.async {
                        ReminderScheduler.isAuthorized = granted
                        completion(granted)
                    }
                }
            } else {
                let granted = Self.grants(settings.authorizationStatus)
                DispatchQueue.main.async {
                    ReminderScheduler.isAuthorized = granted
                    completion(granted)
                }
            }
        }
    }

    /// 重排全部提醒。desktopNotify 关闭时不排任何通知；reminderSound 控制提示音；已完成的日程不提醒。
    /// 角标：已送达的提醒数 + 之后每条提醒按触发顺序累加（本地通知的 badge 在排程时写死）。
    func rebuild(events: [EventItem], settings: AppSettings) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        Self.generation += 1
        let current = Self.generation
        guard settings.desktopNotify else {
            Self.markAllRead()
            return
        }
        // 先读通知中心里已送达的提醒：它们是当前未读数，也要记入已触发，否则打开 App 后会重复补发。
        center.getDeliveredNotifications { delivered in
            DispatchQueue.main.async {
                guard Self.generation == current else { return }
                Self.schedule(events: events, settings: settings, delivered: delivered)
            }
        }
    }

    /// 打开 App 即视为已读：已送达的提醒先记入已触发（避免随后重排时重复补发），
    /// 再从通知中心移除并清零图标角标。
    static func markAllRead(completion: (() -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.getDeliveredNotifications { delivered in
            DispatchQueue.main.async {
                let now = DateUtils.nowMs()
                var fired = Self.loadFiredLog(now: now)
                var changed = false
                for item in delivered where item.request.identifier.hasPrefix(Self.identifierPrefix) {
                    if let key = Self.firedKey(for: item.request.identifier), fired[key] == nil {
                        fired[key] = now
                        changed = true
                    }
                }
                if changed { Self.saveFiredLog(fired) }
                center.removeAllDeliveredNotifications()
                center.setBadgeCount(0, withCompletionHandler: nil)
                completion?()
            }
        }
    }

    /// 按当前事件排程；delivered 是通知中心里已送达的提醒。
    private static func schedule(events: [EventItem], settings: AppSettings, delivered: [UNNotification]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let now = DateUtils.nowMs()
        // 品牌提示音「时印 · 落印」：与网页端、Android 端共用同一份 WAV。
        let sound: UNNotificationSound? = settings.reminderSound
            ? UNNotificationSound(named: UNNotificationSoundName("shiji-reminder.wav"))
            : nil
        var fired = Self.loadFiredLog(now: now)
        var firedChanged = false

        // 已送达的提醒 = 当前未读数；同步角标，并把它们的键记入已触发。
        var unread = 0
        for item in delivered where item.request.identifier.hasPrefix(Self.identifierPrefix) {
            unread += 1
            if let key = Self.firedKey(for: item.request.identifier), fired[key] == nil {
                fired[key] = now
                firedChanged = true
            }
        }
        center.setBadgeCount(unread, withCompletionHandler: nil)

        var catchUps: [(fireAt: Int64, event: EventItem)] = []
        var upcoming: [(fireAt: Int64, event: EventItem)] = []

        for event in events {
            guard !event.done else { continue }
            guard let fireAt = DateUtils.reminderAt(
                date: event.date,
                start: event.start,
                allDay: event.allDay,
                reminder: event.reminder
            ) else { continue }
            guard let endAt = Self.eventEndAt(event), now <= endAt else { continue }

            // 2 秒内的提醒直接走补发，避免日历触发组件在边界上错过。
            if fireAt - now > 2000 {
                upcoming.append((fireAt, event))
                continue
            }

            // 提醒时间已过、日程未结束：补发一次。
            let key = "\(event.id)|\(fireAt)"
            if fired[key] != nil { continue }
            if Self.isAuthorized {
                fired[key] = now
                firedChanged = true
            }
            catchUps.append((fireAt, event))
        }

        if firedChanged { Self.saveFiredLog(fired) }

        // 逾期补发优先；iOS 每个 App 最多挂 64 条待发本地通知，其余按时间取最近的一批。
        // 角标按触发顺序累加：通知送达时系统用排程时写死的值覆盖图标角标。
        var badge = unread
        for item in catchUps {
            badge += 1
            let identifier = Self.identifierPrefix + item.event.id + "@" + String(item.fireAt) + ".due"
            let request = UNNotificationRequest(
                identifier: identifier,
                content: Self.makeContent(event: item.event, sound: sound, badge: badge),
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            )
            center.add(request, withCompletionHandler: nil)
        }
        let room = max(0, Self.maxPendingRequests - catchUps.count)
        for item in upcoming.sorted(by: { $0.fireAt < $1.fireAt }).prefix(room) {
            badge += 1
            let identifier = Self.identifierPrefix + item.event.id + "@" + String(item.fireAt)
            let request = UNNotificationRequest(
                identifier: identifier,
                content: Self.makeContent(event: item.event, sound: sound, badge: badge),
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: Self.calendarComponents(item.fireAt),
                    repeats: false
                )
            )
            center.add(request, withCompletionHandler: nil)
        }
    }

    // MARK: - 通知内容与时间

    private static func grants(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional
    }

    private static func makeContent(event: EventItem, sound: UNNotificationSound?, badge: Int) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = event.title
        let relative = DateUtils.relativeDayLabel(event.date)
        let dayText = relative.isEmpty ? DateUtils.dayLabel(event.date) : relative
        content.subtitle = "\(dayText) \(DateUtils.timeRangeLabel(start: event.start, end: event.end, allDay: event.allDay))"
        content.body = event.note.isEmpty ? "日程提醒" : event.note
        content.sound = sound
        // 送达时图标角标显示的未读提醒数（打开 App 视为已读后清零）。
        content.badge = NSNumber(value: max(0, badge))
        content.userInfo = ["eventId": event.id]
        content.threadIdentifier = "shiji.reminders"
        return content
    }

    /// 把通知 identifier（shiji.reminder.<eventId>@<fireAt>[.due]）还原成已触发记录键 "<eventId>|<fireAt>"。
    private static func firedKey(for identifier: String) -> String? {
        guard identifier.hasPrefix(identifierPrefix) else { return nil }
        var body = String(identifier.dropFirst(identifierPrefix.count))
        if body.hasSuffix(".due") { body.removeLast(4) }
        guard let at = body.lastIndex(of: "@") else { return nil }
        let eventId = String(body[body.startIndex..<at])
        let fireAt = String(body[body.index(after: at)...])
        guard !eventId.isEmpty, !fireAt.isEmpty else { return nil }
        return "\(eventId)|\(fireAt)"
    }

    private static func calendarComponents(_ fireAt: Int64) -> DateComponents {
        let fireDate = Date(timeIntervalSince1970: Double(fireAt) / 1000)
        return Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: fireDate
        )
    }

    /// 日程结束时间（全天到当天 23:59:59.999；否则取 end，缺失时按 23:59）。
    private static func eventEndAt(_ event: EventItem) -> Int64? {
        if event.allDay {
            guard let base = DateUtils.localMs(date: event.date, time: "23:59") else { return nil }
            return base + 59_999
        }
        let end = DateUtils.isValidTime(event.end) ? event.end : "23:59"
        return DateUtils.localMs(date: event.date, time: end)
    }

    // MARK: - 已补发记录

    private static func loadFiredLog(now: Int64) -> [String: Int64] {
        let raw = UserDefaults.standard.dictionary(forKey: firedLogKey) ?? [:]
        let cutoff = now - firedKeepMs
        var kept: [String: Int64] = [:]
        for (key, value) in raw {
            let stamp = (value as? NSNumber)?.int64Value ?? 0
            if stamp > cutoff { kept[key] = stamp }
        }
        return kept
    }

    private static func saveFiredLog(_ log: [String: Int64]) {
        UserDefaults.standard.set(log, forKey: firedLogKey)
    }
}
