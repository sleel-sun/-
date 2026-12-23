import Foundation
import UserNotifications

/// 本地通知：按事件 reminder 重排全部提醒（先取消旧的，再按全部即将到来的事件排）。
final class ReminderScheduler {
    static let identifierPrefix = "shiji.reminder."

    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async { completion(settings.authorizationStatus) }
        }
    }

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    DispatchQueue.main.async { completion(granted) }
                }
            } else {
                let granted = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                DispatchQueue.main.async { completion(granted) }
            }
        }
    }

    /// 重排全部提醒。desktopNotify 关闭时不排任何通知；reminderSound 控制提示音；已完成的日程不提醒。
    func rebuild(events: [EventItem], settings: AppSettings) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard settings.desktopNotify else { return }

        let now = DateUtils.nowMs()
        let sound: UNNotificationSound? = settings.reminderSound ? .default : nil
        for event in events {
            guard !event.done else { continue }
            guard let fireAt = DateUtils.reminderAt(
                date: event.date,
                start: event.start,
                allDay: event.allDay,
                reminder: event.reminder
            ) else { continue }
            guard fireAt > now else { continue }

            let content = UNMutableNotificationContent()
            content.title = event.title
            let relative = DateUtils.relativeDayLabel(event.date)
            let dayText = relative.isEmpty ? DateUtils.dayLabel(event.date) : relative
            content.subtitle = "\(dayText) \(DateUtils.timeRangeLabel(start: event.start, end: event.end, allDay: event.allDay))"
            content.body = event.note.isEmpty ? "日程提醒" : event.note
            content.sound = sound
            content.userInfo = ["eventId": event.id]

            let fireDate = Date(timeIntervalSince1970: Double(fireAt) / 1000)
            let comps = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(
                identifier: Self.identifierPrefix + event.id,
                content: content,
                trigger: trigger
            )
            center.add(request, withCompletionHandler: nil)
        }
    }
}
