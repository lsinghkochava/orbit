import OrbitCore
import SwiftUI

struct InspectorView: View {
    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @State private var customValue = 30
    @State private var customUnit = 1
    @State private var showCustom = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    CheckCircle(todo: todo)
                    Spacer()
                    Button { model.selection = nil } label: {
                        Image(systemName: "xmark").foregroundStyle(Theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                }

                TextField("Title", text: binding(\.title), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)

                section("Notes") {
                    TextField("Add notes", text: binding(\.notes), axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .lineLimit(3...12)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: Theme.radiusLarge).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLarge).strokeBorder(Theme.border))
                }

                section("Due") { dueEditor }
                section("Remind me") { reminderEditor }

                Button(role: .destructive) {
                    model.selection = nil
                    model.delete(todo.id)
                } label: {
                    Label("Delete to-do", systemImage: "trash")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.error)
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .background(Theme.mainSurface)
        .id(todo.id)
    }

    private func binding(_ keyPath: WritableKeyPath<Todo, String>) -> Binding<String> {
        Binding(get: { todo[keyPath: keyPath] }, set: { value in model.update(todo.id) { $0[keyPath: keyPath] = value } })
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.secondaryText)
            content()
        }
    }

    private var dueEditor: some View {
        DuePicker(todo: todo)
    }

    private var reminderEditor: some View {
        let current = todo.reminderMinutes
        let isCustom = current.map { !Reminder.presets.contains($0) } ?? false
        return VStack(alignment: .leading, spacing: 10) {
            FlowRow {
                pill("Off", selected: current == nil) { setReminder(nil) }
                ForEach(Reminder.presets, id: \.self) { minutes in
                    pill(Reminder.duration(minutes), selected: current == minutes) { setReminder(minutes) }
                }
                pill(isCustom ? Reminder.duration(current ?? 0) : "Custom", selected: isCustom || showCustom) {
                    withAnimation { showCustom.toggle() }
                }
            }
            if showCustom {
                HStack(spacing: 8) {
                    Text("Every")
                    TextField("", value: $customValue, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 56)
                    Picker("", selection: $customUnit) {
                        Text("min").tag(1)
                        Text("hr").tag(60)
                    }
                    .labelsHidden()
                    .frame(width: 70)
                    Button("Set") {
                        setReminder(max(Reminder.minimumMinutes, customValue * customUnit))
                        showCustom = false
                    }
                }
                .font(.system(size: 12))
            }
            if let current, !todo.done {
                Label("Orbits back \(Reminder.label(current)) until done", systemImage: "bell.badge")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func setReminder(_ minutes: Int?) {
        model.update(todo.id) { $0.reminderMinutes = minutes }
    }

    private func pill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? Theme.onPrimary : Theme.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(selected ? Theme.primary : Theme.surfaceBase))
        }
        .buttonStyle(.plain)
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
