import OrbitCore
import SwiftUI

struct TodoListPane: View {
    enum Field: Hashable { case quickAdd, list }

    @Environment(OrbitModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let list: SmartList
    @Binding var layout: ViewMode
    @State private var draft = ""
    @State private var addSpin = 0.0
    @State private var scrollTarget: UUID?
    @FocusState private var focus: Field?

    private static let gutter: CGFloat = 20
    private static let scrollFade: CGFloat = 14

    var body: some View {
        let groups = model.groups(in: list)
        VStack(alignment: .leading, spacing: 0) {
            header(count: groups.reduce(0) { $0 + $1.items.count })
            if list != .done { quickAdd }
            if groups.isEmpty { emptyState } else { content(groups) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) {
            if let deletion = model.lastDeleted {
                UndoNotice(title: deletion.todo.title, undo: model.undoDelete)
                    .padding(.horizontal, Self.gutter)
                    .padding(.bottom, 18)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitFocusQuickAdd)) { _ in focus = .quickAdd }
    }

    private func content(_ groups: [TodoGroup]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { group in
                        if groups.count > 1 || group.title == TimeBucket.overdue.title { groupHeader(group) }
                        switch layout {
                        case .list:
                            ForEach(group.items) { todo in
                                TodoRow(todo: todo, group: group.title) { select(todo.id) }.padding(.bottom, 2)
                            }
                        case .cards:
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                                ForEach(group.items) { todo in TodoCard(todo: todo, group: group.title) { select(todo.id) } }
                            }
                            .padding(.bottom, 8)
                        }
                    }
                }
                .padding(.horizontal, Self.gutter)
                .padding(.top, Self.scrollFade)
                .padding(.bottom, 24)
                .animation(Motion.settle, value: groups.map { $0.items.map(\.id) })
            }
            .id(list)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Self.scrollFade)
                    Color.black
                }
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: .list)
            .onMoveCommand { move($0, through: groups.flatMap(\.items)) }
            .onKeyPress(.space) {
                guard let id = model.selection else { return .ignored }
                let next = model.todo(id)?.done == false ? neighbour(of: id) : nil
                model.toggleDone(id)
                if let next { model.selection = next }
                return .handled
            }
            .onDeleteCommand(perform: deleteSelected)
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                proxy.scrollTo(target)
                scrollTarget = nil
            }
        }
    }

    private func select(_ id: UUID) {
        focus = .list
        model.selection = model.selection == id ? nil : id
    }

    private func move(_ direction: MoveCommandDirection, through items: [Todo]) {
        let step = switch direction {
        case .up, .left: -1
        default: 1
        }
        let next = items.firstIndex { $0.id == model.selection }.map { min(max($0 + step, 0), items.count - 1) } ?? 0
        guard items.indices.contains(next) else { return }
        model.selection = items[next].id
        scrollTarget = items[next].id
    }

    private func deleteSelected() {
        guard let id = model.selection else { return }
        let next = neighbour(of: id)
        model.delete(id)
        model.selection = next
    }

    private func neighbour(of id: UUID) -> UUID? {
        let items = model.groups(in: list).flatMap(\.items)
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        let open = { (item: Todo) in item.id != id && !model.lingering.contains(item.id) }
        return (items[index...].first(where: open) ?? items[..<index].last(where: open))?.id
    }

    private func header(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(list.title)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Theme.primaryText)
            Group {
                if list == .today {
                    Text(model.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                } else {
                    Text("\(count)").monospacedDigit().contentTransition(.numericText(value: Double(count)))
                }
            }
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.secondaryText)
            Spacer()
            Segmented(options: ViewMode.allCases, selection: $layout, name: \.rawValue.capitalized) { mode in
                Image(systemName: mode == .list ? "list.bullet" : "square.grid.2x2")
            }
        }
        .padding(.horizontal, Self.gutter)
        .padding(.top, 34)
        .padding(.bottom, 14)
    }

    private func groupHeader(_ group: TodoGroup) -> some View {
        HStack(spacing: 6) {
            Text(group.title)
                .foregroundStyle(group.title == TimeBucket.overdue.title ? Theme.error : Theme.primaryText)
            Text("\(group.items.count)")
                .monospacedDigit()
                .foregroundStyle(Theme.secondaryText)
                .contentTransition(.numericText(value: Double(group.items.count)))
        }
        .font(.system(size: 12, weight: .semibold))
        .padding(.leading, layout == .list ? TodoRow.inset : 2)
        .padding(.top, 14)
        .padding(.bottom, layout == .list ? 4 : 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var quickAddPrompt: String {
        switch list {
        case .today: "Add a to-do for today"
        case .upcoming: "Add a to-do for tomorrow"
        case .reminders: "Add a to-do that comes back every hour"
        case .inbox, .done: "Add a to-do"
        }
    }

    private var quickAdd: some View {
        HStack(spacing: TodoRow.inset) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .rotationEffect(.degrees(addSpin))
                .frame(width: CheckCircle.size)
            TextField(quickAddPrompt, text: $draft, prompt: Text(""))
                .textFieldStyle(.plain)
                .placeholder(quickAddPrompt, visible: draft.isEmpty)
                .font(.system(size: 14))
                .focused($focus, equals: .quickAdd)
                .onSubmit(addDraft)
                .onKeyPress(.downArrow) {
                    guard !model.items(in: list).isEmpty else { return .ignored }
                    focus = .list
                    if model.selection == nil { move(.down, through: model.groups(in: list).flatMap(\.items)) }
                    return .handled
                }
            if !draft.isEmpty {
                Image(systemName: "return")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, TodoRow.inset)
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous).fill(Theme.card))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                .strokeBorder(focus == .quickAdd ? Theme.primary : Theme.border, lineWidth: focus == .quickAdd ? 1.5 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { focus = .quickAdd }
        .animation(Motion.press, value: focus)
        .animation(Motion.press, value: draft.isEmpty)
        .padding(.horizontal, Self.gutter)
    }

    private func addDraft() {
        guard let id = model.add(title: draft, in: list) else { return }
        draft = ""
        scrollTarget = id
        focus = .quickAdd
        guard !reduceMotion else { return }
        withAnimation(Motion.settle) { addSpin += 90 }
    }

    private var emptyMessage: (title: String, detail: String) {
        switch list {
        case .inbox: ("Clear skies", "Nothing in orbit. Add a to-do above.")
        case .today: ("Clear skies", "Nothing is due today.")
        case .upcoming: ("Clear skies", "Nothing is due after today.")
        case .reminders: ("Nothing orbiting", "To-dos with a repeating reminder show up here.")
        case .done: ("Nothing finished yet", "Completed to-dos land here.")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            OrbitMark(size: 54).padding(.bottom, 10)
            Text(emptyMessage.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Text(emptyMessage.detail)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CheckCircle: View {
    static let size: CGFloat = 18
    private static let hitPadding: CGFloat = 7

    @Environment(OrbitModel.self) private var model
    let todo: Todo
    @State private var burst = 0
    @State private var hovered = false

    var body: some View {
        Button {
            if !todo.done { burst += 1 }
            model.toggleDone(todo.id)
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(todo.done ? Theme.success : (model.isOverdue(todo) ? Theme.error : Theme.borderStrong), lineWidth: 1.75)
                    .background(Circle().fill(todo.done ? Theme.success : .clear))
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(todo.done ? Theme.surfaceLowest : Theme.secondaryText)
                    .scaleEffect(todo.done || hovered ? 1 : 0.2)
                    .opacity(todo.done ? 1 : (hovered ? 0.6 : 0))
                SparkBurst(trigger: burst)
            }
            .frame(width: Self.size, height: Self.size)
            .padding(Self.hitPadding)
            .contentShape(Circle())
        }
        .buttonStyle(SurfaceButtonStyle(shape: Circle(), pressedScale: 0.85, hoverFill: .clear))
        .padding(-Self.hitPadding)
        .onHover { hovered = $0 }
        .animation(.spring(duration: 0.3, bounce: 0.4), value: todo.done)
        .animation(Motion.press, value: hovered)
        .help(todo.done ? "Mark as open" : "Mark as done")
        .accessibilityLabel(todo.done ? "Mark \(todo.title) as open" : "Mark \(todo.title) as done")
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
    @Environment(OrbitModel.self) private var model
    let todo: Todo
    let group: String

    /// A day the section title already says is not repeated on every row.
    private var dueText: String? {
        [TimeBucket.today.title, TimeBucket.tomorrow.title].contains(group) ? todo.dueTimeLabel : todo.dueLabel
    }

    private var isToday: Bool { todo.due.map { Calendar.current.isDate($0, inSameDayAs: model.now) } ?? false }

    var body: some View {
        HStack(spacing: 6) {
            if let dueText {
                chip(icon: "calendar", text: dueText,
                     color: model.isOverdue(todo) ? Theme.error : (isToday && !todo.done ? Theme.warning : Theme.secondaryText),
                     truncates: true)
                    .help(dueText)
            }
            if let minutes = todo.reminderMinutes, !todo.done {
                chip(icon: "bell", text: Reminder.duration(minutes), color: Theme.primary, bounce: minutes)
            }
            if let time = todo.reminderTime, !todo.done {
                chip(icon: "alarm", text: Reminder.date(at: time, on: model.now).formatted(date: .omitted, time: .shortened), color: Theme.primary, bounce: time)
            }
        }
    }

    private func chip(icon: String, text: String, color: Color, bounce: Int = 0, truncates: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .symbolEffect(.wiggle, value: bounce)
            Text(text)
        }
        .font(.system(size: 11, weight: .medium))
        .lineLimit(1)
        .fixedSize(horizontal: !truncates, vertical: true)
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color == Theme.secondaryText ? Theme.track : color.opacity(0.12)))
        .contentTransition(.numericText())
        .transition(.opacity)
    }
}

struct TodoTitle: View {
    let todo: Todo
    var weight: Font.Weight = .regular

    var body: some View {
        Text(todo.title.isEmpty ? "Untitled" : todo.title)
            .font(.system(size: 14, weight: weight))
            .strikethrough(todo.done)
            .foregroundStyle(todo.done || todo.title.isEmpty ? Theme.secondaryText : Theme.primaryText)
    }
}

struct TodoRow: View {
    static let inset: CGFloat = 12

    @Environment(OrbitModel.self) private var model
    let todo: Todo
    let group: String
    let select: () -> Void

    var body: some View {
        let selected = model.selection == todo.id
        Button(action: select) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Self.inset) {
                    VStack(alignment: .leading, spacing: 4) {
                        TodoTitle(todo: todo).lineLimit(1)
                        note
                    }
                    Spacer(minLength: 8)
                    Chips(todo: todo, group: group).layoutPriority(1)
                }
                VStack(alignment: .leading, spacing: 4) {
                    TodoTitle(todo: todo).multilineTextAlignment(.leading)
                    note
                    Chips(todo: todo, group: group).padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 21, alignment: .top)
            .padding(.leading, Self.inset + CheckCircle.size + Self.inset)
            .padding(.trailing, Self.inset)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                .fill(selected ? Theme.primary.opacity(0.14) : .clear))
        }
        .buttonStyle(.row())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .overlay(alignment: .topLeading) {
            CheckCircle(todo: todo).padding(.leading, Self.inset).padding(.top, 10)
        }
        .contextMenu { TodoMenu(todo: todo) }
        .transition(.opacity)
    }

    @ViewBuilder private var note: some View {
        if let line = todo.notes.split(separator: "\n").first {
            Text(line)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct TodoCard: View {
    private static let inset: CGFloat = 14

    @Environment(OrbitModel.self) private var model
    let todo: Todo
    let group: String
    let select: () -> Void
    @State private var hovered = false

    var body: some View {
        let selected = model.selection == todo.id
        let shape = RoundedRectangle(cornerRadius: Theme.radiusXL, style: .continuous)
        Button(action: select) {
            VStack(alignment: .leading, spacing: 8) {
                TodoTitle(todo: todo, weight: .semibold)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.leading, CheckCircle.size + 10)
                if !todo.notes.isEmpty {
                    Text(todo.notes)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .padding(.leading, CheckCircle.size + 10)
                }
                Spacer(minLength: 0)
                Chips(todo: todo, group: group).padding(.leading, CheckCircle.size + 10)
            }
            .padding(Self.inset)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .background(shape.fill(Theme.card))
            .overlay(shape.strokeBorder(selected ? Theme.primary : (hovered ? Theme.borderStrong : Theme.border), lineWidth: selected ? 1.5 : 1))
            .shadow(color: .black.opacity(hovered ? 0.1 : 0.04), radius: hovered ? 8 : 4, y: hovered ? 3 : 1)
        }
        .buttonStyle(SurfaceButtonStyle(shape: shape, pressedScale: 0.985, hoverFill: .clear))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .overlay(alignment: .topLeading) { CheckCircle(todo: todo).padding(Self.inset) }
        .onHover { hovered = $0 }
        .animation(Motion.press, value: hovered)
        .contextMenu { TodoMenu(todo: todo) }
        .transition(.opacity)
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
        Button("Delete", role: .destructive) { model.delete(todo.id) }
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
