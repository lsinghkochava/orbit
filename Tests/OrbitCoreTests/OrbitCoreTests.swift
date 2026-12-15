import XCTest
@testable import OrbitCore

final class OrbitCoreTests: XCTestCase {
    private var store: TodoStore!

    override func setUp() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        store = TodoStore(fileURL: dir.appendingPathComponent("orbit.json"))
    }

    private func decode(_ text: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    func testAddThenUpdateByPrefixClearsDueAndReminder() throws {
        let added = try decode(MCPTools.call("add_todo", ["title": "Review Cade's recording", "due": "2026-12-18", "reminder_minutes": 60], store: store))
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
    }
}
