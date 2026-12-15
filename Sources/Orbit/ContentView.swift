import OrbitCore
import SwiftUI

struct ContentView: View {
    @Environment(OrbitModel.self) private var model
    @AppStorage("list") private var list: SmartList = .inbox
    @AppStorage("layout") private var layout: ViewMode = .list
    @AppStorage("appearance") private var appearance: Appearance = .system
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let sidebarWidth: CGFloat = 200

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(list: $list)
                .frame(width: Self.sidebarWidth)
            HStack(spacing: 0) {
                TodoListPane(list: list, layout: $layout)
                    .padding(.leading, MainSurface.contentInset)
                if let todo = model.todo(model.selection) {
                    Rectangle().fill(Theme.border).frame(width: 1)
                    InspectorView(todo: todo)
                        .frame(width: 300)
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                }
            }
            .background(MainSurface())
        }
        .animation(Motion.settle, value: model.selection == nil)
        .frame(minWidth: 820, minHeight: 520)
        .background(GlassBackdrop(glowCenterX: Self.sidebarWidth / 2,
                                  starWidth: Self.sidebarWidth + MainSurface.fadeWidth - MainSurface.fadeOverlap))
        .transaction { if reduceMotion, $0.animation != nil { $0.animation = Motion.reduced } }
        .onAppear { appearance.apply() }
        .onChange(of: undoManager, initial: true) { _, value in model.undoManager = value }
        .onChange(of: list) { model.deselect(unlessIn: list) }
        .onChange(of: appearance) { _, value in value.apply() }
        .ignoresSafeArea()
        .alert("Orbit", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

/// The main surface melts into the backdrop on its sidebar side instead of ending at a hard edge.
struct MainSurface: View {
    static let fadeWidth: CGFloat = 140
    /// How far the fade starts under the sidebar, so its faint start has no visible line.
    static let fadeOverlap: CGFloat = 60
    static let contentInset: CGFloat = 16

    var body: some View {
        HStack(spacing: 0) {
            LinearGradient(stops: [0, 0.12, 0.35, 0.62, 0.85, 1].enumerated().map { index, opacity in
                Gradient.Stop(color: Theme.mainSurface.opacity(opacity), location: CGFloat(index) / 5)
            }, startPoint: .leading, endPoint: .trailing)
            .frame(width: Self.fadeWidth)
            Theme.mainSurface
        }
        .padding(.leading, -Self.fadeOverlap)
        .allowsHitTesting(false)
    }
}

struct SidebarView: View {
    @Environment(OrbitModel.self) private var model
    @Binding var list: SmartList
    @Namespace private var selectionSpace

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                OrbitMark(size: 22)
                Text("Orbit")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
            }
            .padding(.leading, 8)
            .padding(.top, 44)
            .padding(.bottom, 18)

            ForEach(SmartList.allCases) { SidebarItem(item: $0, list: $list, selectionSpace: selectionSpace) }
            Spacer()
            AppearanceSwitch()
                .padding(.bottom, 14)
        }
        .padding(.horizontal, 12)
        .animation(Motion.settle, value: list)
    }
}

private struct SidebarItem: View {
    @Environment(OrbitModel.self) private var model
    let item: SmartList
    @Binding var list: SmartList
    let selectionSpace: Namespace.ID

    var body: some View {
        let selected = list == item
        let count = model.count(item)
        let late = item == .today && model.todos.contains(where: model.isOverdue)
        Button { list = item } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .symbolVariant(selected ? .fill : .none)
                    .frame(width: 18)
                    .foregroundStyle(selected ? Theme.primary : Theme.secondaryText)
                Text(item.title)
                    .fontWeight(selected ? .semibold : .regular)
                    .foregroundStyle(Theme.primaryText)
                Spacer()
                if count > 0 && item != .done {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText(value: Double(count)))
                        .foregroundStyle(late ? Theme.error : Theme.secondaryText)
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                        .fill(Theme.selectionBackground)
                        .matchedGeometryEffect(id: "selection", in: selectionSpace)
                }
            }
        }
        .buttonStyle(.row())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The app mark: a planet, a tilted orbit and a check moon that circles it.
struct OrbitMark: View {
    var size: CGFloat
    var period: Double = 9

    var body: some View {
        AmbientTimeline(framesPerSecond: 30) { time in
            let angle = time / period * 2 * .pi - 0.6
            let tilt = -24.0 * .pi / 180
            let x = size / 2 * cos(angle), y = size * 0.19 * sin(angle)
            let offset = CGSize(width: x * cos(tilt) - y * sin(tilt), height: x * sin(tilt) + y * cos(tilt))
            let depth = sin(angle)
            ZStack {
                ring(from: 0.5, to: 1, tilt: tilt)
                if depth < 0 { moon.offset(offset) }
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: "#8AB4F8"), Color(hex: "#0B57D0")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: size * 0.55, height: size * 0.55)
                ring(from: 0, to: 0.5, tilt: tilt)
                if depth >= 0 { moon.offset(offset) }
            }
            .frame(width: size, height: size)
        }
    }

    private func ring(from: CGFloat, to: CGFloat, tilt: Double) -> some View {
        Ellipse()
            .trim(from: from, to: to)
            .stroke(Theme.secondaryText, style: StrokeStyle(lineWidth: max(1, size * 0.06), lineCap: .butt))
            .frame(width: size, height: size * 0.38)
            .rotationEffect(.radians(tilt))
    }

    private var moon: some View {
        Circle()
            .fill(Color(hex: "#5ED9A6"))
            .frame(width: size * 0.26, height: size * 0.26)
    }
}

enum Appearance: String, CaseIterable {
    case system, light, dark

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

struct AppearanceSwitch: View {
    @AppStorage("appearance") private var appearance: Appearance = .system

    var body: some View {
        Segmented(options: Appearance.allCases, selection: $appearance, name: \.rawValue.capitalized) { option in
            Image(systemName: option.icon)
        }
    }
}
