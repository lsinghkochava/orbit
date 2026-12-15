import OrbitCore
import SwiftUI

struct TodoListPane: View {
    @Environment(OrbitModel.self) private var model
    @State private var addSpin = 0.0
    let list: SmartList
    @Binding var layout: ViewMode
    @State private var draft = ""
    @FocusState private var quickAddFocused: Bool

    var body: some View {
        let items = model.items(in: list)
        VStack(alignment: .leading, spacing: 0) {
            header(count: items.count)
            if list != .done { quickAdd }
            if items.isEmpty {
                emptyState
            } else {
                ScrollView {
                    switch layout {
                    case .list:
                        LazyVStack(spacing: 2) {
                            ForEach(items) { TodoRow(todo: $0) }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 6)
                    case .cards:
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                            ForEach(items) { TodoCard(todo: $0) }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                    }
                }
                .padding(.bottom, 12)
                .animation(.spring(duration: 0.35), value: items.map(\.id))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onReceive(NotificationCenter.default.publisher(for: .orbitFocusQuickAdd)) { _ in quickAddFocused = true }
        .onDeleteCommand {
            if let id = model.selection { model.delete(id); model.selection = nil }
        }
    }

    private func header(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(list.title)
                .font(.system(size: 26, weight: .bold))
                .contentTransition(.interpolate)
                .foregroundStyle(Theme.primaryText)
            Text("\(count)")
                .font(.system(size: 15, weight: .medium).monospacedDigit())
                .contentTransition(.numericText(value: Double(count)))
                .foregroundStyle(Theme.secondaryText)
            Spacer()
            Picker("Layout", selection: $layout.animation(.spring(duration: 0.4))) {
                Image(systemName: "list.bullet").tag(ViewMode.list)
                Image(systemName: "square.grid.2x2").tag(ViewMode.cards)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 84)
            .help("List or cards")
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 14)
    }

    private var quickAdd: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .rotationEffect(.degrees(addSpin))
            TextField("Add a to-do and press Return", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($quickAddFocused)
                .onSubmit {
                    guard model.add(title: draft, in: list) != nil else { return }
                    draft = ""
                    withAnimation(.spring(duration: 0.5, bounce: 0.4)) { addSpin += 90 }
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLarge).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLarge).strokeBorder(quickAddFocused ? Theme.primary.opacity(0.6) : Theme.border))
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            OrbitMark(size: 54)
            Text(list == .done ? "Nothing finished yet" : "Clear skies")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Text(list == .done ? "Completed to-dos land here." : "Nothing in orbit. Add a to-do above.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CheckCircle: View {
    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @State private var checking = false
    @State private var burst = 0

    private var shownDone: Bool { todo.done || checking }

    var body: some View {
        Button(action: toggle) {
            ZStack {
                Circle()
                    .strokeBorder(shownDone ? Theme.success : (todo.isOverdue() ? Theme.error : Theme.borderStrong), lineWidth: 1.75)
                    .background(Circle().fill(shownDone ? Theme.success : .clear))
                    .scaleEffect(checking ? 1.2 : 1)
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(Theme.surfaceLowest)
                    .scaleEffect(shownDone ? 1 : 0.2)
                    .opacity(shownDone ? 1 : 0)
                SparkBurst(trigger: burst)
            }
            .frame(width: 18, height: 18)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(todo.done ? "Mark as open" : "Mark as done")
    }

    /// Completing shows the check and burst first, then lets the row leave the list.
    private func toggle() {
        guard !checking else { return }
        if todo.done {
            withAnimation(.spring(duration: 0.3)) { model.toggleDone(todo.id) }
            return
        }
        withAnimation(.spring(duration: 0.3, bounce: 0.55)) { checking = true }
        burst += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation(.spring(duration: 0.4)) {
                model.toggleDone(todo.id)
                checking = false
            }
        }
    }
}

/// Six sparks that fly out of the check circle and fade, once per trigger change.
struct SparkBurst: View {
    let trigger: Int
    @State private var progress: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                let angle = Double(index) / 6 * 2 * .pi
                Circle()
                    .fill(index.isMultiple(of: 2) ? Theme.success : Theme.primary)
                    .frame(width: 4, height: 4)
                    .offset(x: cos(angle) * 16 * progress, y: sin(angle) * 16 * progress)
                    .opacity(progress < 1 ? 1 - Double(progress) : 0)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) {
            guard !reduceMotion else { return }
            progress = 0
            withAnimation(.easeOut(duration: 0.5)) { progress = 1 }
        }
    }
}

struct Chips: View {
    let todo: Todo

    var body: some View {
        HStack(spacing: 6) {
            if let due = todo.due {
                chip(icon: "calendar", text: todo.dueLabel ?? "",
                     color: todo.isOverdue() ? Theme.error : (Calendar.current.isDateInToday(due) ? Theme.warning : Theme.secondaryText))
            }
            if let minutes = todo.reminderMinutes, !todo.done {
                chip(icon: "bell", text: Reminder.duration(minutes), color: Theme.primary, bounce: minutes)
            }
            if let time = todo.reminderTime, !todo.done {
                chip(icon: "alarm", text: Reminder.clock(time), color: Theme.primary, bounce: time)
            }
        }
    }

    private func chip(icon: String, text: String, color: Color, bounce: Int = 0) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .symbolEffect(.wiggle, value: bounce)
            Text(text)
        }
        .font(.system(size: 11, weight: .medium))
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.16)))
        .contentTransition(.numericText())
        .transition(.scale.combined(with: .opacity))
    }
}

struct TodoRow: View {
    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @State private var hovered = false

    var body: some View {
        let selected = model.selection == todo.id
        HStack(alignment: .top, spacing: 12) {
            CheckCircle(todo: todo).padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(todo.title)
                    .font(.system(size: 14))
                    .strikethrough(todo.done)
                    .foregroundStyle(todo.done ? Theme.secondaryText : Theme.primaryText)
                if let note = todo.notes.split(separator: "\n").first {
                    Text(note)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Chips(todo: todo)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLarge)
            .fill(selected ? Theme.primaryContainer.opacity(0.35) : (hovered ? Theme.selectionBackground : .clear)))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture { model.selection = selected ? nil : todo.id }
        .contextMenu { TodoMenu(todo: todo) }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

struct TodoCard: View {
    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @State private var hovered = false

    var body: some View {
        let selected = model.selection == todo.id
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                CheckCircle(todo: todo).padding(.top, 2)
                Text(todo.title)
                    .font(.system(size: 14, weight: .semibold))
                    .strikethrough(todo.done)
                    .foregroundStyle(todo.done ? Theme.secondaryText : Theme.primaryText)
                    .lineLimit(2)
            }
            if !todo.notes.isEmpty {
                Text(todo.notes)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(3)
            }
            Spacer(minLength: 0)
            Chips(todo: todo)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.radiusXL, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusXL, style: .continuous)
            .strokeBorder(selected ? Theme.primary : (hovered ? Theme.borderStrong : Theme.border), lineWidth: selected ? 1.5 : 1))
        .shadow(color: .black.opacity(hovered ? 0.14 : 0.05), radius: hovered ? 12 : 6, y: hovered ? 5 : 2)
        .scaleEffect(hovered ? 1.015 : 1)
        .contentShape(Rectangle())
        .onHover { hovering in withAnimation(.easeOut(duration: 0.15)) { hovered = hovering } }
        .onTapGesture { model.selection = selected ? nil : todo.id }
        .contextMenu { TodoMenu(todo: todo) }
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }
}

struct TodoMenu: View {
    @Environment(OrbitModel.self) private var model
    let todo: Todo

    var body: some View {
        Button(todo.done ? "Mark as open" : "Mark as done") { model.toggleDone(todo.id) }
        Menu("Due") {
            Button("Today") { model.update(todo.id) { $0.setDue(DueQuick.today, hasTime: false) } }
            Button("Tomorrow") { model.update(todo.id) { $0.setDue(DueQuick.tomorrow, hasTime: false) } }
            Button("Next week") { model.update(todo.id) { $0.setDue(DueQuick.nextWeek, hasTime: false) } }
            if todo.due != nil {
                Divider()
                Button("Remove due date") { model.update(todo.id) { $0.setDue(nil, hasTime: false) } }
            }
        }
        Menu("Remind me") {
            ForEach(Reminder.presets, id: \.self) { minutes in
                Button(Reminder.label(minutes).capitalized) { model.update(todo.id) { $0.setReminder(every: minutes) } }
            }
            Button(Reminder.dailyLabel(todo.reminderTime ?? Reminder.defaultDailyTime).capitalized) {
                model.update(todo.id) { $0.setReminder(dailyAt: $0.reminderTime ?? Reminder.defaultDailyTime) }
            }
            if todo.hasReminder {
                Divider()
                Button("Stop reminding") { model.update(todo.id) { $0.stopReminding() } }
            }
        }
        Divider()
        Button("Delete", role: .destructive) {
            if model.selection == todo.id { model.selection = nil }
            model.delete(todo.id)
        }
    }
}

enum DueQuick {
    private static func day(_ offset: Int) -> Date? {
        Calendar.current.date(byAdding: .day, value: offset, to: Calendar.current.startOfDay(for: Date()))
    }

    static var today: Date? { day(0) }
    static var tomorrow: Date? { day(1) }
    static var nextWeek: Date? { day(7) }
}
