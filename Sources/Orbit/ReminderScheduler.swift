import Foundation
import OrbitCore
import UserNotifications

/// Mirrors the store as system notifications (repeating reminders + one due alert per todo), so they fire while Orbit is closed.
final class ReminderScheduler: NSObject, UNUserNotificationCenterDelegate {
    static let reminderCategory = "ORBIT_TODO"
    static let dueCategory = "ORBIT_DUE"
    static let doneAction = "ORBIT_DONE"
    static let stopAction = "ORBIT_STOP"
    private static let prefix = "orbit."

    var onAction: ((UUID, String) -> Void)?

    /// UNUserNotificationCenter crashes in a process without a bundle (plain `swift run`).
    private let center: UNUserNotificationCenter? = Bundle.main.bundleIdentifier == nil ? nil : .current()

    override init() {
        super.init()
        guard let center else { return }
        center.delegate = self
        let done = UNNotificationAction(identifier: Self.doneAction, title: "Mark done")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.reminderCategory,
                                   actions: [done, UNNotificationAction(identifier: Self.stopAction, title: "Stop reminding")],
                                   intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.dueCategory, actions: [done], intentIdentifiers: []),
        ])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private struct Wanted {
        let request: UNNotificationRequest
        let signature: String
    }

    func reconcile(_ todos: [Todo], now: Date = Date()) {
        guard let center else { return }
        var wanted: [String: Wanted] = [:]
        for todo in todos where !todo.done {
            if let reminder = Self.reminderRequest(todo) { wanted[reminder.request.identifier] = reminder }
            if let due = Self.dueRequest(todo, now: now) { wanted[due.request.identifier] = due }
        }
        center.getPendingNotificationRequests { pending in
            var kept = Set<String>()
            var stale: [String] = []
            for request in pending where request.identifier.hasPrefix(Self.prefix) {
                if let match = wanted[request.identifier], request.content.userInfo["signature"] as? String == match.signature {
                    kept.insert(request.identifier)
                } else {
                    stale.append(request.identifier)
                }
            }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            let live = Set(todos.filter { !$0.done }.map(\.id.uuidString))
            center.getDeliveredNotifications { delivered in
                let gone = delivered.map(\.request).filter { request in
                    request.identifier.hasPrefix(Self.prefix) && !live.contains(request.content.userInfo["id"] as? String ?? "")
                }
                center.removeDeliveredNotifications(withIdentifiers: gone.map(\.identifier))
            }
            for (identifier, item) in wanted where !kept.contains(identifier) {
                center.add(item.request)
            }
        }
    }

    private static func reminderId(_ todo: Todo) -> String { prefix + "remind." + todo.id.uuidString }
    private static func dueId(_ todo: Todo) -> String { prefix + "due." + todo.id.uuidString }

    /// Kept requests stay untouched so a repeating reminder keeps its phase across relaunches.
    private static func reminderRequest(_ todo: Todo) -> Wanted? {
        let kind: String, label: String, trigger: UNNotificationTrigger
        if let time = todo.reminderTime {
            (kind, label) = ("daily|\(time)", Reminder.dailyLabel(time))
            trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: time / 60, minute: time % 60), repeats: true)
        } else if let minutes = todo.reminderMinutes {
            (kind, label) = ("remind|\(minutes)", Reminder.label(minutes))
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(minutes, Reminder.minimumMinutes) * 60), repeats: true)
        } else {
            return nil
        }
        let signature = "\(kind)|\(todo.title)|\(todo.dueLabel ?? "")"
        let content = content(todo, signature: signature, category: reminderCategory,
                              body: todo.dueLabel.map { "Due \($0)" } ?? "Orbiting back, \(label)")
        return Wanted(request: UNNotificationRequest(identifier: reminderId(todo), content: content, trigger: trigger), signature: signature)
    }

    private static func dueRequest(_ todo: Todo, now: Date) -> Wanted? {
        guard let fire = todo.dueAlertDate(), fire > now else { return nil }
        let signature = "due|\(fire.timeIntervalSince1970)|\(todo.title)"
        let content = content(todo, signature: signature, category: dueCategory,
                              body: todo.dueHasTime ? "Due now" : "Due today")
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        return Wanted(request: UNNotificationRequest(identifier: dueId(todo), content: content, trigger: trigger), signature: signature)
    }

    private static func content(_ todo: Todo, signature: String, category: String, body: String) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = todo.title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = ["id": todo.id.uuidString, "signature": signature]
        return content
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let raw = response.notification.request.content.userInfo["id"] as? String, let id = UUID(uuidString: raw) else { return }
        let action = response.actionIdentifier
        await MainActor.run { onAction?(id, action) }
    }
}
