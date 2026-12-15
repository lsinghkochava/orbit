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
            HStack(spacing: 8) {
                trigger(icon: "calendar", text: todo.due.map { $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? "Pick a date",
                        color: todo.isOverdue() ? Theme.error : (todo.due == nil ? Theme.secondaryText : Theme.primaryText)) {
                    showCalendar = true
                }
                .popover(isPresented: $showCalendar, arrowEdge: .bottom) {
                    CalendarPopover(selected: todo.due) { day in
                        setDay(day)
                        showCalendar = false
                    }
                }

                if let due = todo.due {
                    trigger(icon: "clock", text: todo.dueHasTime ? due.formatted(date: .omitted, time: .shortened) : "Add time",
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
                        Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(Theme.secondaryText.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .help("Remove due date")
                }
            }
            if todo.isOverdue() {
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

    private func trigger(icon: String, text: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12))
                Text(text).font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(color)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().strokeBorder(Theme.border))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
                    Button("Clear") { onPick(nil) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.error)
                        .padding(.trailing, 6)
                }
                navButton("chevron.left") { shift(-1) }
                navButton("chevron.right") { shift(1) }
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
        .background(Theme.card)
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
        .buttonStyle(HoverCircleStyle())
    }

    private func shift(_ months: Int) {
        withAnimation(.spring(duration: 0.3)) {
            month = calendar.date(byAdding: .month, value: months, to: month) ?? month
        }
    }

    private func navButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 26, height: 26)
                .contentShape(Circle())
        }
        .buttonStyle(HoverCircleStyle())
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
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct TimeList: View {
    let day: Date
    let selected: Date?
    let onPick: (Date?) -> Void
    private let calendar = Calendar.current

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
                            .buttonStyle(HoverRowStyle())
                            .id(slot)
                        }
                    }
                    .padding(6)
                }
                .onAppear { proxy.scrollTo(anchor, anchor: .center) }
            }
            if selected != nil {
                Divider()
                Button("Remove time") { onPick(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.error)
                    .padding(10)
            }
        }
        .frame(width: 150, height: 260)
        .background(Theme.card)
    }
}

private struct HoverCircleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverWrapper(pressed: configuration.isPressed) { hovered in
            configuration.label.background(Circle().fill(hovered ? Theme.selectionBackground : .clear))
        }
    }
}

private struct HoverRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverWrapper(pressed: configuration.isPressed) { hovered in
            configuration.label.background(RoundedRectangle(cornerRadius: Theme.radiusMedium).fill(hovered ? Theme.selectionBackground : .clear))
        }
    }
}

private struct HoverWrapper<Content: View>: View {
    let pressed: Bool
    @ViewBuilder let content: (Bool) -> Content
    @State private var hovered = false

    var body: some View {
        content(hovered)
            .scaleEffect(pressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .onHover { hovered = $0 }
    }
}
