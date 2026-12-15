import Foundation

/// MCP tool definitions and handlers, kept in the core so tests drive them without the stdio loop.
public enum MCPTools {
    public static let definitions: [[String: Any]] = [
        tool("list_todos", "List todos. Ids are 8-character prefixes; any unique prefix works as an id in other tools.",
             ["status": ["type": "string", "enum": ["open", "done", "all"], "description": "Default open"]]),
        tool("add_todo", "Add a todo.",
             ["title": ["type": "string"],
              "notes": ["type": "string"],
              "due": ["type": "string", "description": "YYYY-MM-DD for a date only, or a datetime (ISO 8601 or local YYYY-MM-DDTHH:mm) for a specific time"],
              "reminder_minutes": ["type": "integer", "description": "Repeat a reminder notification every N minutes (15, 60, 120, 240 or custom)"],
              "reminder_time": ["type": "string", "description": "Remind daily at this local time, 24h HH:mm (e.g. 10:00). Replaces reminder_minutes"]],
             required: ["title"]),
        tool("update_todo", "Change a todo. Pass due, reminder_minutes or reminder_time as null to remove them; setting one reminder kind clears the other.",
             ["id": ["type": "string"],
              "title": ["type": "string"],
              "notes": ["type": "string"],
              "done": ["type": "boolean"],
              "due": ["type": ["string", "null"]],
              "reminder_minutes": ["type": ["integer", "null"]],
              "reminder_time": ["type": ["string", "null"]]],
             required: ["id"]),
        tool("delete_todo", "Delete a todo.", ["id": ["type": "string"]], required: ["id"]),
    ]

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any], required: [String] = []) -> [String: Any] {
        ["name": name, "description": description,
         "inputSchema": ["type": "object", "properties": properties, "required": required]]
    }

    public static func call(_ name: String, _ args: [String: Any], store: TodoStore, now: Date = Date()) throws -> String {
        switch name {
        case "list_todos":
            let status = args["status"] as? String ?? "open"
            let todos = try store.load().filter { status == "all" || $0.done == (status == "done") }
            return try json(todos.map(describe))

        case "add_todo":
            guard let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespaces), !title.isEmpty else {
                throw TodoError.invalid("title is required")
            }
            var todo = Todo(title: title, notes: args["notes"] as? String ?? "", createdAt: now)
            if let due = args["due"] as? String { let parsed = try parseDue(due); todo.setDue(parsed.date, hasTime: parsed.hasTime) }
            try applyReminders(args, to: &todo)
            try store.mutate { $0.insert(todo, at: 0) }
            return try json(describe(todo))

        case "update_todo":
            let id = args["id"] as? String ?? ""
            let updated = try store.mutate { todos -> Todo in
                let index = try todos.index(matching: id)
                var todo = todos[index]
                if let title = args["title"] as? String { todo.title = title }
                if let notes = args["notes"] as? String { todo.notes = notes }
                if let done = args["done"] as? Bool, done != todo.done { todo.setDone(done, at: now) }
                if args.keys.contains("due") {
                    let due = args["due"] as? String ?? ""
                    if due.isEmpty {
                        todo.setDue(nil, hasTime: false)
                    } else {
                        let parsed = try parseDue(due)
                        todo.setDue(parsed.date, hasTime: parsed.hasTime)
                    }
                }
                try applyReminders(args, to: &todo)
                todos[index] = todo
                return todo
            }
            return try json(describe(updated))

        case "delete_todo":
            let id = args["id"] as? String ?? ""
            let removed = try store.mutate { todos in todos.remove(at: try todos.index(matching: id)) }
            return "Deleted \(removed.shortId): \(removed.title)"

        default:
            throw TodoError.invalid("Unknown tool \(name)")
        }
    }

    private static func parseDue(_ text: String) throws -> (date: Date, hasTime: Bool) {
        guard let parsed = DueDate.parse(text) else { throw TodoError.invalid("Cannot parse due '\(text)'; use YYYY-MM-DD or ISO 8601") }
        return parsed
    }

    private static func applyReminders(_ args: [String: Any], to todo: inout Todo) throws {
        let minutes = args["reminder_minutes"], time = args["reminder_time"]
        if minutes != nil, time != nil, !(minutes is NSNull), !(time is NSNull) {
            throw TodoError.invalid("pass reminder_minutes or reminder_time, not both")
        }
        if args.keys.contains("reminder_minutes") { todo.setReminder(every: try parseReminder(minutes)) }
        if args.keys.contains("reminder_time") { todo.setReminder(dailyAt: try parseDaily(time)) }
    }

    private static func parseDaily(_ value: Any?) throws -> Int? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        guard let minuteOfDay = Reminder.parseClock(text) else { throw TodoError.invalid("reminder_time must be 24h HH:mm, got '\(text)'") }
        return minuteOfDay
    }

    private static func parseReminder(_ value: Any?) throws -> Int? {
        guard let minutes = value as? Int else { return nil }
        if minutes == 0 { return nil }
        guard minutes >= Reminder.minimumMinutes else { throw TodoError.invalid("reminder_minutes must be at least \(Reminder.minimumMinutes)") }
        return minutes
    }

    private static func describe(_ todo: Todo) -> [String: Any] {
        var out: [String: Any] = ["id": todo.shortId, "title": todo.title, "done": todo.done]
        if !todo.notes.isEmpty { out["notes"] = todo.notes }
        if let due = todo.due {
            out["due"] = DueDate.format(due, hasTime: todo.dueHasTime)
            if todo.isOverdue() { out["overdue"] = true }
        }
        if let minutes = todo.reminderMinutes { out["reminder"] = Reminder.label(minutes) }
        if let time = todo.reminderTime { out["reminder"] = Reminder.dailyLabel(time) }
        return out
    }

    private static func json(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self)
    }
}
