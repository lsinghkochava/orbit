import OrbitCore
import SwiftUI

/// The inspector's due row: a date pill opening a themed calendar, and an optional time pill opening a time list.
struct DuePicker: View {
    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @State private var showCalendar = false
    @State private var showTimes = false

    private static let defaultTimeHour = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                PopoverTrigger(icon: "calendar", text: todo.due.map { $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? "Pick a date",
                        color: model.isOverdue(todo) ? Theme.error : (todo.due == nil ? Theme.secondaryText : Theme.primaryText)) {
                    showCalendar = true
                }
                .popover(isPresented: $showCalendar, arrowEdge: .bottom) {
                    CalendarPopover(selected: todo.due) { day in
                        setDay(day)
                        showCalendar = false
                    }
                }

                if let due = todo.due {
                    PopoverTrigger(icon: "clock", text: todo.dueHasTime ? due.formatted(date: .omitted, time: .shortened) : "Add time",
                            color: todo.dueHasTime ? Theme.primaryText : Theme.secondaryText) {
                        showTimes = true
                    }
                    .popover(isPresented: $showTimes, arrowEdge: .bottom) {
                        TimeList(day: due, selected: todo.dueHasTime ? due : nil) { time in
                            model.update(todo.id) { $0.setDue(time, hasTime: time != nil) }
                            showTimes = false
                        }
                    }

                    Spacer(minLength: 0)
                    Button { model.update(todo.id) { $0.setDue(nil, hasTime: false) } } label: {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.secondaryText).frame(width: 24, height: 24)
                    }
                    .buttonStyle(.circle)
                    .help("Remove due date")
                    .accessibilityLabel("Remove due date")
                }
            }
            if model.isOverdue(todo) {
                Label("Overdue", systemImage: "exclamationmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.error)
            }
        }
    }

    private func setDay(_ day: Date?) {
        guard let day else {
            model.update(todo.id) { $0.setDue(nil, hasTime: false) }
            return
        }
        let calendar = Calendar.current
        guard todo.dueHasTime, let old = todo.due else {
            model.update(todo.id) { $0.setDue(day, hasTime: false) }
            return
        }
        let time = calendar.dateComponents([.hour, .minute], from: old)
        let merged = calendar.date(bySettingHour: time.hour ?? Self.defaultTimeHour, minute: time.minute ?? 0, second: 0, of: day)
        model.update(todo.id) { $0.setDue(merged, hasTime: true) }
    }
}

struct CalendarPopover: View {
    let selected: Date?
    let onPick: (Date?) -> Void
    @State private var month: Date
    private let calendar = Calendar.current

    init(selected: Date?, onPick: @escaping (Date?) -> Void) {
        self.selected = selected
        self.onPick = onPick
        let anchor = selected ?? Date()
        _month = State(initialValue: Calendar.current.dateInterval(of: .month, for: anchor)?.start ?? anchor)
    }

    private var days: [Date] {
        let weekday = calendar.component(.weekday, from: month)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        let start = calendar.date(byAdding: .day, value: -lead, to: month) ?? month
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        return Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .contentTransition(.numericText())
                Spacer()
                if selected != nil {
                    Button { onPick(nil) } label: {
                        Text("Clear").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.error).padding(.horizontal, 8).padding(.vertical, 4)
                    }
                    .buttonStyle(.capsule)
                }
                navButton("chevron.left", "Previous month") { shift(-1) }
                navButton("chevron.right", "Next month") { shift(1) }
            }

            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .frame(maxWidth: .infinity)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 2), count: 7), spacing: 2) {
                    ForEach(days, id: \.self) { day in dayCell(day) }
                }
            }

            Divider()

            HStack(spacing: 6) {
                quick("Today", DueQuick.today)
                quick("Tomorrow", DueQuick.tomorrow)
                quick("Next week", DueQuick.nextWeek)
            }
        }
        .padding(16)
        .frame(width: 270)
        .popoverSurface()
    }

    private func dayCell(_ day: Date) -> some View {
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        let isSelected = selected.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        let isToday = calendar.isDateInToday(day)
        let isPast = day < calendar.startOfDay(for: Date())
        return Button { onPick(day) } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(.system(size: 13, weight: isSelected || isToday ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isSelected ? Theme.onPrimary : (isToday ? Theme.primary : Theme.primaryText))
                .opacity(inMonth ? (isPast && !isSelected ? 0.45 : 1) : 0.25)
                .frame(width: 32, height: 32)
                .background(Circle().fill(isSelected ? Theme.primary : .clear))
                .overlay(Circle().strokeBorder(isToday && !isSelected ? Theme.primary.opacity(0.6) : .clear, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.circle)
    }

    private func shift(_ months: Int) {
        withAnimation(Motion.quick) {
            month = calendar.date(byAdding: .month, value: months, to: month) ?? month
        }
    }

    private func navButton(_ icon: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 26, height: 26)
        }
        .buttonStyle(.circle)
        .accessibilityLabel(name)
    }

    private func quick(_ title: String, _ date: Date?) -> some View {
        Button { onPick(date) } label: {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(Theme.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.primary.opacity(0.1)))
        }
        .buttonStyle(.capsule)
    }
}

struct TimeList: View {
    let day: Date
    let selected: Date?
    var removable = true
    let onPick: (Date?) -> Void
    @State private var typed = ""
    @FocusState private var typing: Bool
    private let calendar = Calendar.current

    private var typedTime: Date? {
        Reminder.parseTypedTime(typed).flatMap { calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: day) }
    }

    private var slots: [Date] {
        let start = calendar.startOfDay(for: day)
        return (0..<48).compactMap { calendar.date(byAdding: .minute, value: $0 * 30, to: start) }
    }

    /// The selected time, or 9:00 when none, so the list opens around a sensible spot.
    private var anchor: Date {
        selected.map { slot(nearest: $0) } ?? (calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day)
    }

    private func slot(nearest date: Date) -> Date {
        slots.min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) } ?? date
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Time", text: $typed, prompt: Text(""))
                .textFieldStyle(.plain)
                .placeholder("Type a time, 9:45", visible: typed.isEmpty)
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(typed.isEmpty || typedTime != nil ? Theme.primaryText : Theme.error)
                .focused($typing)
                .onSubmit { if let typedTime { onPick(typedTime) } }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(slots, id: \.self) { slot in
                            let isSelected = selected.map { calendar.isDate($0, equalTo: slot, toGranularity: .minute) } ?? false
                            Button { onPick(slot) } label: {
                                Text(slot.formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular).monospacedDigit())
                                    .foregroundStyle(isSelected ? Theme.onPrimary : Theme.primaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: Theme.radiusMedium).fill(isSelected ? Theme.primary : .clear))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.row(Theme.radiusMedium))
                            .id(slot)
                        }
                    }
                    .padding(6)
                }
                .onAppear {
                    proxy.scrollTo(anchor, anchor: .center)
                    typing = true
                }
            }
            if selected != nil, removable {
                Divider()
                Button { onPick(nil) } label: {
                    Text("Remove time").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.error).padding(.horizontal, 10).padding(.vertical, 4)
                }
                .buttonStyle(.capsule)
                .padding(6)
            }
        }
        .frame(width: 170, height: 280)
        .popoverSurface()
    }
}
