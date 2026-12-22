import XCTest
@testable import OrbitCore

final class OrbitCoreTests: XCTestCase {
    private var store: TodoStore!
    private var dir: URL!

    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        store = TodoStore(fileURL: dir.appendingPathComponent("orbit.json"))
    }

    private func decode(_ text: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    func testAddThenUpdateByPrefixClearsDueAndReminder() throws {
        let added = try decode(MCPTools.call("add_todo", ["title": "Review the design doc", "due": "2026-12-18", "reminder_minutes": 60], store: store))
        let id = try XCTUnwrap(added["id"] as? String)
        XCTAssertEqual(added["reminder"] as? String, "every 1 hr")

        let stored = try XCTUnwrap(store.load().first)
        XCTAssertFalse(stored.dueHasTime)
        XCTAssertEqual(added["due"] as? String, "2026-12-18")

        let timed = try decode(MCPTools.call("update_todo", ["id": id, "due": "2026-12-18T14:30"], store: store))
        XCTAssertTrue(try XCTUnwrap(store.load().first).dueHasTime)
        XCTAssertTrue((timed["due"] as? String)?.contains("T14:30:00") == true)

        _ = try MCPTools.call("update_todo", ["id": String(id.prefix(4)), "due": NSNull(), "reminder_minutes": NSNull(), "done": true], store: store)
        let updated = try XCTUnwrap(store.load().first)
        XCTAssertNil(updated.due)
        XCTAssertNil(updated.reminderMinutes)
        XCTAssertTrue(updated.done)
        XCTAssertNotNil(updated.completedAt)
    }

    func testListFiltersByStatus() throws {
        try store.mutate { todos in
            todos = [Todo(title: "open one"), Todo(title: "done one", done: true)]
        }
        let open = try JSONSerialization.jsonObject(with: Data(MCPTools.call("list_todos", [:], store: store).utf8)) as? [[String: Any]]
        XCTAssertEqual(open?.map { $0["title"] as? String }, ["open one"])
        let all = try JSONSerialization.jsonObject(with: Data(MCPTools.call("list_todos", ["status": "all"], store: store).utf8)) as? [[String: Any]]
        XCTAssertEqual(all?.count, 2)
    }

    func testAmbiguousAndMissingIdsAreRejected() throws {
        let a = Todo(id: UUID(uuidString: "AAAA0000-0000-0000-0000-000000000001")!, title: "a")
        let b = Todo(id: UUID(uuidString: "AAAA0000-0000-0000-0000-000000000002")!, title: "b")
        try store.mutate { $0 = [a, b] }
        XCTAssertThrowsError(try MCPTools.call("delete_todo", ["id": "aaaa"], store: store)) { XCTAssertEqual($0 as? TodoError, .ambiguous("aaaa")) }
        XCTAssertThrowsError(try MCPTools.call("delete_todo", ["id": "ffff"], store: store)) { XCTAssertEqual($0 as? TodoError, .notFound("ffff")) }
        _ = try MCPTools.call("delete_todo", ["id": "aaaa0000-0000-0000-0000-000000000002"], store: store)
        XCTAssertEqual(try store.load().map(\.title), ["a"])
    }

    func testDateOnlyDueIsOverdueOnlyAfterItsDay() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var todo = Todo(title: "x")
        todo.setDue(today, hasTime: false)
        XCTAssertFalse(todo.isOverdue())
        todo.setDue(calendar.date(byAdding: .day, value: -1, to: today), hasTime: false)
        XCTAssertTrue(todo.isOverdue())
        todo.setDue(Date().addingTimeInterval(-60), hasTime: true)
        XCTAssertTrue(todo.isOverdue())
    }

    func testDueAlertFiresAtTimeOrMorningOfDay() throws {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date())
        var todo = Todo(title: "x")
        XCTAssertNil(todo.dueAlertDate())
        todo.setDue(day, hasTime: false)
        XCTAssertEqual(todo.dueAlertDate(), calendar.date(bySettingHour: Todo.dateOnlyAlertHour, minute: 0, second: 0, of: day))
        let timed = day.addingTimeInterval(14 * 3600 + 30 * 60)
        todo.setDue(timed, hasTime: true)
        XCTAssertEqual(todo.dueAlertDate(), timed)
        todo.setDone(true)
        XCTAssertNil(todo.dueAlertDate())
    }

    func testReminderLabels() {
        XCTAssertEqual(Reminder.label(15), "every 15 min")
        XCTAssertEqual(Reminder.label(240), "every 4 hr")
        XCTAssertEqual(Reminder.label(90), "every 1 hr 30 min")
        XCTAssertEqual(Reminder.dailyLabel(600), "daily at 10:00")
        XCTAssertEqual(Reminder.dailyLabel(9 * 60 + 5), "daily at 09:05")
    }

    func testStoreWrittenBeforeDailyRemindersLoadsWithoutOne() throws {
        let legacy = #"{"version":1,"todos":[{"id":"AAAA0000-0000-0000-0000-000000000001","title":"old","notes":"","done":false,"createdAt":"2026-12-15T11:14:57Z","dueHasTime":false,"reminderMinutes":120}]}"#
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(legacy.utf8).write(to: dir.appendingPathComponent("orbit.json"))
        let todo = try XCTUnwrap(store.load().first)
        XCTAssertEqual(todo.reminderMinutes, 120)
        XCTAssertNil(todo.reminderTime)
    }

    func testDailyAndIntervalRemindersReplaceEachOther() throws {
        let added = try decode(MCPTools.call("add_todo", ["title": "Catch up on todos", "reminder_time": "10:00"], store: store))
        let id = try XCTUnwrap(added["id"] as? String)
        XCTAssertEqual(added["reminder"] as? String, "daily at 10:00")
        XCTAssertEqual(try store.load().first?.reminderTime, 600)

        let interval = try decode(MCPTools.call("update_todo", ["id": id, "reminder_minutes": 60], store: store))
        XCTAssertEqual(interval["reminder"] as? String, "every 1 hr")
        XCTAssertNil(try store.load().first?.reminderTime)

        _ = try MCPTools.call("update_todo", ["id": id, "reminder_time": "17:30"], store: store)
        var stored = try XCTUnwrap(store.load().first)
        XCTAssertEqual(stored.reminderTime, 17 * 60 + 30)
        XCTAssertNil(stored.reminderMinutes)

        _ = try MCPTools.call("update_todo", ["id": id, "reminder_time": NSNull()], store: store)
        stored = try XCTUnwrap(store.load().first)
        XCTAssertNil(stored.reminderTime)

        XCTAssertThrowsError(try MCPTools.call("update_todo", ["id": id, "reminder_time": "25:00"], store: store))
        XCTAssertThrowsError(try MCPTools.call("add_todo", ["title": "x", "reminder_time": "10:00", "reminder_minutes": 60], store: store))
    }

    func testTimeBucketBoundaries() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let now = try XCTUnwrap(DueDate.parse("2026-12-15T12:00", calendar: calendar)).date

        func bucket(_ due: String?) throws -> TimeBucket {
            var todo = Todo(title: "t")
            if let due {
                let parsed = try XCTUnwrap(DueDate.parse(due, calendar: calendar))
                todo.setDue(parsed.date, hasTime: parsed.hasTime, calendar: calendar)
            }
            return TimeBucket(todo, now: now, calendar: calendar)
        }

        XCTAssertEqual(try bucket("2026-12-14"), .overdue)
        XCTAssertEqual(try bucket("2026-12-15T11:59"), .overdue)
        XCTAssertEqual(try bucket("2026-12-15"), .today)
        XCTAssertEqual(try bucket("2026-12-15T23:30"), .today)
        XCTAssertEqual(try bucket("2026-12-16T00:00"), .tomorrow)
        XCTAssertEqual(try bucket("2026-12-22"), .week)
        XCTAssertEqual(try bucket("2026-12-23"), .later)
        XCTAssertEqual(try bucket(nil), .anytime)
    }

    func testSplitOrdersGroupsAndKeepsItemOrder() {
        let todos = [Todo(title: "b"), Todo(title: "a", done: true), Todo(title: "c")]
        let groups = TodoGroup.split(todos, by: { $0.done ? 0 : 1 }, title: { $0 == 0 ? "Done" : "Open" })
        XCTAssertEqual(groups.map(\.title), ["Done", "Open"])
        XCTAssertEqual(groups.map { $0.items.map(\.title) }, [["a"], ["b", "c"]])
    }

    func testParseTypedTime() {
        let cases: [(String, Int?)] = [("14:45", 885), ("9", 540), ("9pm", 1260), ("9:30 am", 570), ("12am", 0), ("12:15 p.m.", 735),
                                       ("13pm", nil), ("0am", nil), ("25:00", nil), ("noon", nil), ("", nil)]
        for (text, minutes) in cases { XCTAssertEqual(Reminder.parseTypedTime(text), minutes, text) }
    }

    func testBlueHourFollowsTheClockAroundMidnight() {
        let steps: [(minute: Int, from: OrbitTheme, to: OrbitTheme, progress: Double)] = [
            (13 * 60, .cobalt, .dark, 0), (6 * 60 + 15, .midnight, .glacier, 0.5), (75, .midnight, .midnight, 0.5),
        ]
        for step in steps {
            let hour = OrbitTheme.blueHour(at: step.minute)
            XCTAssertEqual(hour.from, step.from)
            XCTAssertEqual(hour.to, step.to)
            XCTAssertEqual(hour.progress, step.progress, accuracy: 0.001)
        }
        XCTAssertEqual(OrbitTheme.blueHour.palette(minute: 13 * 60), OrbitTheme.cobalt.palette(minute: 0))
        XCTAssertEqual(OrbitTheme.blueHour.palette(minute: 6 * 60 + 15).accent, 0x94C2FFFF)
    }
}
