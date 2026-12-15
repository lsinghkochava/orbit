import AppKit
import SwiftUI
import Observation
import OrbitCore

enum SmartList: String, CaseIterable, Identifiable {
    case inbox, today, upcoming, reminders, done
    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .reminders: "Orbiting"
        case .done: "Done"
        }
    }

    var icon: String {
        switch self {
        case .inbox: "tray"
        case .today: "sun.max"
        case .upcoming: "calendar"
        case .reminders: "bell"
        case .done: "checkmark.circle"
        }
    }

    func includes(_ todo: Todo, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        switch self {
        case .inbox: return !todo.done
        case .today: return !todo.done && (todo.isOverdue(now: now) || todo.due.map(calendar.isDateInToday) == true)
        case .upcoming: return !todo.done && todo.due != nil
        case .reminders: return !todo.done && todo.reminderMinutes != nil
        case .done: return todo.done
        }
    }
}

enum ViewMode: String {
    case list, cards
}

@Observable
final class OrbitModel {
    private(set) var todos: [Todo] = []
    var selection: UUID?
    var errorMessage: String?
    let store: TodoStore
    private let reminders = ReminderScheduler()
    private var watcher: DispatchSourceFileSystemObject?

    init(store: TodoStore = TodoStore()) {
        self.store = store
        reminders.onAction = { [weak self] id, action in
            switch action {
            case ReminderScheduler.doneAction: self?.update(id) { $0.setDone(true) }
            case ReminderScheduler.stopAction: self?.update(id) { $0.reminderMinutes = nil }
            default:
                self?.selection = id
                NSApp.activate()
            }
        }
        reload()
        watchStoreDirectory()
    }

    func items(in list: SmartList) -> [Todo] {
        let matching = todos.filter { list.includes($0) }
        switch list {
        case .upcoming: return matching.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        case .done: return matching.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        default: return matching
        }
    }

    func count(_ list: SmartList) -> Int { todos.filter { list.includes($0) }.count }

    func todo(_ id: UUID?) -> Todo? { todos.first { $0.id == id } }

    @discardableResult
    func add(title: String, in list: SmartList) -> UUID? {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        var todo = Todo(title: trimmed)
        if list == .today || list == .upcoming {
            todo.setDue(Date(), hasTime: false)
        }
        if list == .reminders { todo.reminderMinutes = 60 }
        mutate { $0.insert(todo, at: 0) }
        return todo.id
    }

    func update(_ id: UUID, _ change: (inout Todo) -> Void) {
        mutate { todos in
            guard let index = todos.firstIndex(where: { $0.id == id }) else { return }
            change(&todos[index])
        }
    }

    func toggleDone(_ id: UUID) {
        update(id) { $0.setDone(!$0.done) }
    }

    func delete(_ id: UUID) {
        mutate { $0.removeAll { $0.id == id } }
    }

    private func mutate(_ body: (inout [Todo]) -> Void) {
        do {
            try store.mutate(body)
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reload() {
        do {
            let latest = try store.load()
            if latest != todos { withAnimation(.spring(duration: 0.35)) { todos = latest } }
            reminders.reconcile(latest)
            let overdue = latest.filter { $0.isOverdue() }.count
            NSApp?.dockTile.badgeLabel = overdue > 0 ? "\(overdue)" : nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The MCP server writes the same file; atomic writes swap the inode, so watch the directory, not the file.
    private func watchStoreDirectory() {
        let directory = store.fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in self?.reload() }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }
}

extension Todo {
    var dueLabel: String? {
        guard let due else { return nil }
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(due) { day = "Today" }
        else if calendar.isDateInTomorrow(due) { day = "Tomorrow" }
        else if calendar.isDateInYesterday(due) { day = "Yesterday" }
        else if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: due).day, (0..<7).contains(days) {
            day = due.formatted(.dateTime.weekday(.wide))
        } else {
            day = due.formatted(.dateTime.month(.abbreviated).day())
        }
        return dueHasTime ? "\(day) \(due.formatted(date: .omitted, time: .shortened))" : day
    }
}
