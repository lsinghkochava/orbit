import Foundation

public struct Todo: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    public var done: Bool
    public var createdAt: Date
    public var completedAt: Date?
    /// Date-only dues are stored at local start of day; `dueHasTime` says whether the time part is meaningful.
    public var due: Date?
    public var dueHasTime: Bool
    public var reminderMinutes: Int?
    /// Minutes after local midnight of a daily reminder; never set together with `reminderMinutes`.
    public var reminderTime: Int?

    public init(id: UUID = UUID(), title: String, notes: String = "", done: Bool = false,
                createdAt: Date = Date(), completedAt: Date? = nil, due: Date? = nil, dueHasTime: Bool = false, reminderMinutes: Int? = nil) {
        self.id = id
        self.title = title
        self.notes = notes
        self.done = done
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.due = due
        self.dueHasTime = dueHasTime
        self.reminderMinutes = reminderMinutes
    }

    public var shortId: String { String(id.uuidString.prefix(8)).lowercased() }

    public func isOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due, !done else { return false }
        return dueHasTime ? due < now : due < calendar.startOfDay(for: now)
    }

    /// Date-only dues alert on the morning of their day.
    public static let dateOnlyAlertHour = 9

    public func dueAlertDate(calendar: Calendar = .current) -> Date? {
        guard let due, !done else { return nil }
        return dueHasTime ? due : calendar.date(bySettingHour: Self.dateOnlyAlertHour, minute: 0, second: 0, of: due)
    }

    public mutating func setDue(_ date: Date?, hasTime: Bool, calendar: Calendar = .current) {
        guard let date else {
            due = nil
            dueHasTime = false
            return
        }
        due = hasTime ? date : calendar.startOfDay(for: date)
        dueHasTime = hasTime
    }

    public var hasReminder: Bool { reminderMinutes != nil || reminderTime != nil }

    public mutating func setReminder(every minutes: Int?) {
        reminderMinutes = minutes
        if minutes != nil { reminderTime = nil }
    }

    public mutating func setReminder(dailyAt minuteOfDay: Int?) {
        reminderTime = minuteOfDay
        if minuteOfDay != nil { reminderMinutes = nil }
    }

    public mutating func stopReminding() {
        reminderMinutes = nil
        reminderTime = nil
    }

    public mutating func setDone(_ value: Bool, at now: Date = Date()) {
        done = value
        completedAt = value ? now : nil
    }
}

public enum Reminder {
    public static let presets = [15, 60, 120, 240]
    /// UNTimeIntervalNotificationTrigger rejects repeating intervals under 60 seconds.
    public static let minimumMinutes = 1

    public static func label(_ minutes: Int) -> String {
        "every " + duration(minutes)
    }

    public static let defaultDailyTime = 10 * 60

    public static func dailyLabel(_ minuteOfDay: Int) -> String {
        "daily at " + clock(minuteOfDay)
    }

    public static func clock(_ minuteOfDay: Int) -> String {
        String(format: "%02d:%02d", minuteOfDay / 60, minuteOfDay % 60)
    }

    public static func parseClock(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    /// What a person types into a time field: `14:45`, `9`, `9pm`, `9:30 am`.
    public static func parseTypedTime(_ text: String) -> Int? {
        let lower = text.lowercased().filter { !$0.isWhitespace && $0 != "." }
        let half = ["am", "pm"].first(where: lower.hasSuffix)
        let digits = half == nil ? lower : String(lower.dropLast(2))
        guard let minutes = parseClock(digits.contains(":") ? digits : digits + ":00") else { return nil }
        guard let half else { return minutes }
        guard (60..<13 * 60).contains(minutes) else { return nil }
        return minutes % (12 * 60) + (half == "pm" ? 12 * 60 : 0)
    }

    public static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        switch (hours, rest) {
        case (0, _): return "\(rest) min"
        case (_, 0): return "\(hours) hr"
        default: return "\(hours) hr \(rest) min"
        }
    }
}

public enum DueDate {
    /// Parses YYYY-MM-DD (date only) or a datetime (ISO 8601, or local YYYY-MM-DDTHH:mm).
    public static func parse(_ text: String, calendar: Calendar = .current) -> (date: Date, hasTime: Bool)? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if let date = ISO8601DateFormatter().date(from: trimmed) { return (date, true) }

        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.calendar = calendar
        local.timeZone = calendar.timeZone
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm"] {
            local.dateFormat = format
            if let date = local.date(from: trimmed) { return (date, true) }
        }
        local.dateFormat = "yyyy-MM-dd"
        guard let day = local.date(from: trimmed) else { return nil }
        return (calendar.startOfDay(for: day), false)
    }

    public static func format(_ date: Date, hasTime: Bool, calendar: Calendar = .current) -> String {
        if hasTime {
            let iso = ISO8601DateFormatter()
            iso.timeZone = calendar.timeZone
            return iso.string(from: date)
        }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = calendar.timeZone
        day.dateFormat = "yyyy-MM-dd"
        return day.string(from: date)
    }
}
