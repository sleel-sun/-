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
    func rebuild(events: [EventItem], settings: AppSettings) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard settings.desktopNotify else { return }

        let now = DateUtils.nowMs()
        // 品牌提示音「时印 · 落印」：与网页端、Android 端共用同一份 WAV。
        let sound: UNNotificationSound? = settings.reminderSound
            ? UNNotificationSound(named: UNNotificationSoundName("shiji-reminder.wav"))
            : nil
        var fired = Self.loadFiredLog(now: now)
        var firedChanged = false
        var catchUps: [UNNotificationRequest] = []
        var upcoming: [(fireAt: Int64, request: UNNotificationRequest)] = []

        for event in events {
            guard !event.done else { continue }
            guard let fireAt = DateUtils.reminderAt(
                date: event.date,
                start: event.start,
                allDay: event.allDay,
                reminder: event.reminder
            ) else { continue }
            guard let endAt = Self.eventEndAt(event), now <= endAt else { continue }

            let content = Self.makeContent(event: event, sound: sound)
            let identifier = Self.identifierPrefix + event.id + "@" + String(fireAt)

            // 2 秒内的提醒直接走补发，避免日历触发组件在边界上错过。
            if fireAt - now > 2000 {
                let trigger = UNCalendarNotificationTrigger(
                    dateMatching: Self.calendarComponents(fireAt),
                    repeats: false
                )
                upcoming.append((fireAt, UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)))
                continue
            }

            // 提醒时间已过、日程未结束：补发一次。
            let key = "\(event.id)|\(fireAt)"
            if fired[key] != nil { continue }
            if Self.isAuthorized {
                fired[key] = now
                firedChanged = true
            }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            catchUps.append(
                UNNotificationRequest(identifier: identifier + ".due", content: content, trigger: trigger)
            )
        }

        if firedChanged { Self.saveFiredLog(fired) }

        // 逾期补发优先；iOS 每个 App 最多挂 64 条待发本地通知，其余按时间取最近的一批。
        for request in catchUps {
            center.add(request, withCompletionHandler: nil)
        }
        let room = max(0, Self.maxPendingRequests - catchUps.count)
        for item in upcoming.sorted(by: { $0.fireAt < $1.fireAt }).prefix(room) {
            center.add(item.request, withCompletionHandler: nil)
        }
    }

    // MARK: - 通知内容与时间

    private static func grants(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional
    }

    private static func makeContent(event: EventItem, sound: UNNotificationSound?) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = event.title
        let relative = DateUtils.relativeDayLabel(event.date)
        let dayText = relative.isEmpty ? DateUtils.dayLabel(event.date) : relative
        content.subtitle = "\(dayText) \(DateUtils.timeRangeLabel(start: event.start, end: event.end, allDay: event.allDay))"
        content.body = event.note.isEmpty ? "日程提醒" : event.note
        content.sound = sound
        content.userInfo = ["eventId": event.id]
        content.threadIdentifier = "shiji.reminders"
        return content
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
