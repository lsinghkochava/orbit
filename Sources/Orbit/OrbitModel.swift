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
        case .today: return !todo.done && TimeBucket(todo, now: now, calendar: calendar) <= .today
        case .upcoming: return !todo.done && (TimeBucket.tomorrow ... .later).contains(TimeBucket(todo, now: now, calendar: calendar))
        case .reminders: return !todo.done && todo.hasReminder
        case .done: return todo.done
        }
    }
}

enum ViewMode: String, CaseIterable {
    case list, cards
}

extension TimeBucket {
    var title: String {
        switch self {
        case .overdue: "Overdue"
        case .today: "Today"
        case .tomorrow: "Tomorrow"
        case .week: "Next 7 days"
        case .later: "Later"
        case .anytime: "Anytime"
        }
    }
}

@Observable
final class OrbitModel {
    private(set) var todos: [Todo] = []
    var selection: UUID?
    var errorMessage: String?
    /// Refreshed every minute so overdue states and sections move on without a store change.
    private(set) var now = Date()
    /// Just-completed to-dos keep their place until a pause, so rows don't shift under the pointer mid-run.
    private(set) var lingering: Set<UUID> = []
    private(set) var lastDeleted: Deletion?
    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored private var unsavedText: [UUID: [WritableKeyPath<Todo, String>: String]] = [:]
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var lingerTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var clock: Timer?
    let store: TodoStore
    private let reminders = ReminderScheduler()
    private var watcher: DispatchSourceFileSystemObject?

    init(store: TodoStore = TodoStore()) {
        self.store = store
        reminders.onAction = { [weak self] id, action in
            switch action {
            case ReminderScheduler.doneAction: self?.update(id) { $0.setDone(true) }
            case ReminderScheduler.stopAction: self?.update(id) { $0.stopReminding() }
            default:
                self?.selection = id
                NSApp.activate()
            }
        }
        reload()
        watchStoreDirectory()
        clock = .scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.saveText()
        }
    }

    private func tick() {
        withAnimation(Motion.settle) { now = Date() }
        updateBadge()
    }

    private func includes(_ todo: Todo, in list: SmartList) -> Bool {
        guard lingering.contains(todo.id), list != .done else { return list.includes(todo, now: now) }
        return list.includes(reopened(todo), now: now)
    }

    private func reopened(_ todo: Todo) -> Todo {
        var open = todo
        open.setDone(false)
        return open
    }

    func groups(in list: SmartList) -> [TodoGroup] {
        let items = items(in: list)
        switch list {
        case .reminders:
            return items.isEmpty ? [] : [TodoGroup(title: list.title, items: items)]
        case .done:
            let calendar = Calendar.current
            return TodoGroup.split(items, by: { todo in
                guard let completed = todo.completedAt else { return 2 }
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: completed), to: calendar.startOfDay(for: now)).day ?? 2
                return min(max(days, 0), 2)
            }, title: { ["Today", "Yesterday", "Earlier"][$0] })
        case .inbox, .today, .upcoming:
            return TodoGroup.split(items, by: { todo in
                let bucket = TimeBucket(reopened(todo), now: now)
                return list == .inbox && (.tomorrow ... .later).contains(bucket) ? .later : bucket
            }, title: { list == .inbox && $0 == .later ? "Upcoming" : $0.title })
        }
    }

    func items(in list: SmartList) -> [Todo] {
        let matching = todos.filter { includes($0, in: list) }
        switch list {
        case .done: return matching.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        case .reminders: return matching
        default: return matching.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        }
    }

    func count(_ list: SmartList) -> Int { todos.filter { list.includes($0, now: now) }.count }

    func isOverdue(_ todo: Todo) -> Bool { todo.isOverdue(now: now) }

    func deselect(unlessIn list: SmartList) {
        guard let selected = todo(selection), !includes(selected, in: list) else { return }
        selection = nil
    }

    func todo(_ id: UUID?) -> Todo? { todos.first { $0.id == id } }

    @discardableResult
    func add(title: String, in list: SmartList) -> UUID? {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        var todo = Todo(title: trimmed)
        if list == .today { todo.setDue(DueQuick.today, hasTime: false) }
        if list == .upcoming { todo.setDue(DueQuick.tomorrow, hasTime: false) }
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

    /// Shows the edit at once but batches the write: each save reschedules the to-do's notifications.
    func editText(_ id: UUID, _ keyPath: WritableKeyPath<Todo, String>, _ value: String) {
        guard let index = todos.firstIndex(where: { $0.id == id }), todos[index][keyPath: keyPath] != value else { return }
        todos[index][keyPath: keyPath] = value
        unsavedText[id, default: [:]][keyPath] = value
        saveTask?.cancel()
        saveTask = after(.milliseconds(400)) { $0.saveText() }
    }

    func saveText() {
        guard !unsavedText.isEmpty else { return }
        mutate { _ in }
    }

    private func applyUnsavedText(to todos: inout [Todo]) {
        guard !unsavedText.isEmpty else { return }
        for index in todos.indices {
            for (keyPath, value) in unsavedText[todos[index].id] ?? [:] { todos[index][keyPath: keyPath] = value }
        }
    }

    func toggleDone(_ id: UUID) {
        guard let todo = todo(id) else { return }
        setDone(id, !todo.done)
    }

    private func setDone(_ id: UUID, _ done: Bool, at completed: Date = Date()) {
        guard let before = todo(id), before.done != done else { return }
        if done { linger(id) } else { lingering.remove(id) }
        update(id) { $0.setDone(done, at: completed) }
        registerUndo(done ? "Complete To-do" : "Reopen To-do") { $0.setDone(id, !done, at: before.completedAt ?? Date()) }
    }

    private func linger(_ id: UUID) {
        lingering.insert(id)
        lingerTask?.cancel()
        lingerTask = after(.milliseconds(900)) { model in
            withAnimation(Motion.settle) {
                if let selected = model.selection, model.lingering.contains(selected) { model.selection = nil }
                model.lingering = []
            }
        }
    }

    struct Deletion: Equatable {
        let todo: Todo
        let index: Int
    }

    private static let deleteName = "Delete To-do"

    func delete(_ id: UUID) {
        guard let index = todos.firstIndex(where: { $0.id == id }) else { return }
        let deletion = Deletion(todo: todos[index], index: index)
        if selection == id { withAnimation(Motion.settle) { selection = nil } }
        mutate { $0.removeAll { $0.id == id } }
        withAnimation(Motion.settle) { lastDeleted = deletion }
        noticeTask?.cancel()
        noticeTask = after(.seconds(6)) { $0.dismissNotice() }
        registerUndo(Self.deleteName) { $0.restore(deletion) }
    }

    /// Goes through the undo stack when the delete is still on top, so a later ⌘Z doesn't replay it.
    func undoDelete() {
        guard let lastDeleted else { return }
        if let undoManager, undoManager.canUndo, undoManager.undoActionName == Self.deleteName {
            undoManager.undo()
        } else {
            restore(lastDeleted)
        }
    }

    func dismissNotice() {
        withAnimation(Motion.settle) { lastDeleted = nil }
    }

    private func restore(_ deletion: Deletion) {
        if lastDeleted == deletion { dismissNotice() }
        guard todo(deletion.todo.id) == nil else { return }
        mutate { $0.insert(deletion.todo, at: min(deletion.index, $0.count)) }
        registerUndo(Self.deleteName) { $0.delete(deletion.todo.id) }
    }

    private func registerUndo(_ name: String, _ action: @escaping (OrbitModel) -> Void) {
        undoManager?.registerUndo(withTarget: self, handler: action)
        undoManager?.setActionName(name)
    }

    private func after(_ delay: Duration, _ action: @escaping (OrbitModel) -> Void) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    private func mutate(_ body: (inout [Todo]) -> Void) {
        do {
            try store.mutate { todos in
                applyUnsavedText(to: &todos)
                body(&todos)
            }
            unsavedText = [:]
            saveTask?.cancel()
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reload() {
        do {
            let stored = try store.load()
            var latest = stored
            applyUnsavedText(to: &latest)
            now = Date()
            if latest != todos { withAnimation(Motion.settle) { todos = latest } }
            reminders.reconcile(stored)
            updateBadge()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func updateBadge() {
        let overdue = todos.filter(isOverdue).count
        NSApp?.dockTile.badgeLabel = overdue > 0 ? "\(overdue)" : nil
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

extension Reminder {
    static func date(at minuteOfDay: Int, on day: Date) -> Date {
        Calendar.current.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: day) ?? day
    }
}

extension Todo {
    var dueTimeLabel: String? {
        guard let due, dueHasTime else { return nil }
        return due.formatted(date: .omitted, time: .shortened)
    }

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
