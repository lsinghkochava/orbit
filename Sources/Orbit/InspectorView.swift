import OrbitCore
import SwiftUI

struct InspectorView: View {
    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @FocusState private var notesFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 10) {
                    CheckCircle(todo: todo).padding(.top, 3)
                    TextField("Title", text: binding(\.title), axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                    Button { model.selection = nil } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.secondaryText)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.circle)
                    .keyboardShortcut(.cancelAction)
                    .help("Close (Esc)")
                    .accessibilityLabel("Close details")
                }

                section("Notes") {
                    TextField("Notes", text: binding(\.notes), prompt: Text(""), axis: .vertical)
                        .textFieldStyle(.plain)
                        .placeholder("Add notes", visible: todo.notes.isEmpty)
                        .font(.system(size: 13))
                        .lineSpacing(2)
                        .lineLimit(3...12)
                        .focused($notesFocused)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                            .strokeBorder(notesFocused ? Theme.primary : Theme.border, lineWidth: notesFocused ? 1.5 : 1))
                }

                section("Due") { DuePicker(todo: todo) }
                section("Remind me") { ReminderPicker(todo: todo) }

                Button(role: .destructive) { model.delete(todo.id) } label: {
                    Label("Delete", systemImage: "trash")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.error)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.capsule)
                .padding(.leading, -10)
            }
            .padding(20)
            .padding(.top, 12)
        }
        .background(Theme.mainSurface)
        .id(todo.id)
        .onDisappear { model.saveText() }
    }

    private func binding(_ keyPath: WritableKeyPath<Todo, String>) -> Binding<String> {
        Binding(get: { todo[keyPath: keyPath] }, set: { model.editText(todo.id, keyPath, $0) })
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
            content()
        }
    }
}

/// Off / Every / Daily first, then only the choices that belong to the pick.
struct ReminderPicker: View {
    private enum Mode: String, CaseIterable { case off, every, daily }

    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @State private var showTimes = false
    @State private var showCustom = false

    private static let defaultMinutes = 60

    private var mode: Binding<Mode> {
        Binding(get: {
            if todo.reminderTime != nil { .daily } else { todo.reminderMinutes != nil ? .every : .off }
        }, set: { mode in
            switch mode {
            case .off: model.update(todo.id) { $0.stopReminding() }
            case .every where todo.reminderMinutes == nil: model.update(todo.id) { $0.setReminder(every: Self.defaultMinutes) }
            case .daily where todo.reminderTime == nil: model.update(todo.id) { $0.setReminder(dailyAt: Reminder.defaultDailyTime) }
            default: break
            }
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Segmented(options: Mode.allCases, selection: mode, fills: true, name: \.rawValue.capitalized) { Text($0.rawValue.capitalized) }

            if let minutes = todo.reminderMinutes {
                let isCustom = !Reminder.presets.contains(minutes)
                FlowRow {
                    ForEach(Reminder.presets, id: \.self) { preset in
                        Pill(title: Reminder.duration(preset), selected: minutes == preset) { set(every: preset) }
                    }
                    Pill(title: isCustom ? Reminder.duration(minutes) : "Custom", selected: isCustom) { showCustom = true }
                        .popover(isPresented: $showCustom, arrowEdge: .bottom) {
                            CustomInterval(minutes: minutes) { set(every: $0) }
                        }
                }
                .transition(.opacity)
            }

            if let time = todo.reminderTime {
                PopoverTrigger(icon: "alarm", text: date(at: time).formatted(date: .omitted, time: .shortened)) { showTimes = true }
                    .popover(isPresented: $showTimes, arrowEdge: .bottom) {
                        TimeList(day: model.now, selected: date(at: time), removable: false) { picked in
                            showTimes = false
                            guard let picked else { return }
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: picked)
                            model.update(todo.id) { $0.setReminder(dailyAt: (parts.hour ?? 0) * 60 + (parts.minute ?? 0)) }
                        }
                    }
                    .transition(.opacity)
            }

            if todo.hasReminder, !todo.done {
                Text("Comes back until it's done.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func set(every minutes: Int) {
        showCustom = false
        model.update(todo.id) { $0.setReminder(every: minutes) }
    }

    private func date(at minuteOfDay: Int) -> Date { Reminder.date(at: minuteOfDay, on: model.now) }
}

private struct CustomInterval: View {
    private enum Unit: Int, CaseIterable {
        case minutes = 1, hours = 60
        var name: String { self == .minutes ? "min" : "hr" }
    }

    let onSet: (Int) -> Void
    @State private var text: String
    @State private var unit: Unit
    @FocusState private var focused: Bool

    init(minutes: Int, onSet: @escaping (Int) -> Void) {
        self.onSet = onSet
        let unit: Unit = minutes.isMultiple(of: 60) ? .hours : .minutes
        _unit = State(initialValue: unit)
        _text = State(initialValue: "\(minutes / unit.rawValue)")
    }

    private var minutes: Int? {
        guard let value = Int(text), (1...999).contains(value) else { return nil }
        return value * unit.rawValue
    }

    var body: some View {
        HStack(spacing: 8) {
            Text("Every").font(.system(size: 13)).foregroundStyle(Theme.primaryText)
            TextField("Interval", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .multilineTextAlignment(.center)
                .focused($focused)
                .frame(width: 40, height: 28)
                .background(RoundedRectangle(cornerRadius: Theme.radiusMedium, style: .continuous)
                    .strokeBorder(minutes == nil ? Theme.error : (focused ? Theme.primary : Theme.border), lineWidth: focused ? 1.5 : 1))
                .onSubmit(commit)
            Segmented(options: Unit.allCases, selection: $unit, name: \.name) { Text($0.name).fixedSize().padding(.horizontal, 8) }
            Pill(title: "Set", selected: true, action: commit)
                .disabled(minutes == nil)
                .opacity(minutes == nil ? 0.4 : 1)
        }
        .padding(14)
        .popoverSurface()
        .onAppear { focused = true }
    }

    private func commit() {
        if let minutes { onSet(minutes) }
    }
}

/// Wraps pills onto new lines when the inspector is too narrow for one row.
struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: .unspecified)
                x += size.width + spacing
            }
        }
    }

    private struct Row { var indices: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if rows[rows.count - 1].width + size.width > width, !rows[rows.count - 1].indices.isEmpty {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}
