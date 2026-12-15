import Foundation

/// Where a to-do sits in time, in the order sections are shown.
public enum TimeBucket: Int, Comparable, Sendable {
    case overdue, today, tomorrow, week, later, anytime

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public init(_ todo: Todo, now: Date = Date(), calendar: Calendar = .current) {
        guard let due = todo.due else { self = .anytime; return }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
        self = if todo.isOverdue(now: now, calendar: calendar) { .overdue } else {
            switch days {
            case ...0: .today
            case 1: .tomorrow
            case 2...7: .week
            default: .later
            }
        }
    }
}

public struct TodoGroup: Identifiable, Equatable, Sendable {
    public let title: String
    public let items: [Todo]
    public var id: String { title }

    public init(title: String, items: [Todo]) {
        self.title = title
        self.items = items
    }

    /// Splits items into titled groups, keeping each group's item order and ordering groups by `key`.
    public static func split<Key: Comparable & Hashable>(_ items: [Todo], by key: (Todo) -> Key, title: (Key) -> String) -> [TodoGroup] {
        Dictionary(grouping: items, by: key)
            .sorted { $0.key < $1.key }
            .map { TodoGroup(title: title($0.key), items: $0.value) }
    }
}
