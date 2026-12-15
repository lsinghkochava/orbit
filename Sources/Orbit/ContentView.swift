import OrbitCore
import SwiftUI

struct ContentView: View {
    @Environment(OrbitModel.self) private var model
    @AppStorage("list") private var list: SmartList = .inbox
    @AppStorage("layout") private var layout: ViewMode = .list
    @AppStorage("appearance") private var appearance: Appearance = .system

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(list: $list)
                .frame(width: 200)
            HStack(spacing: 0) {
                TodoListPane(list: list, layout: $layout)
                    .padding(.leading, MainSurface.contentInset)
                if let todo = model.todo(model.selection) {
                    Rectangle().fill(Theme.border).frame(width: 1)
                    InspectorView(todo: todo)
                        .frame(width: 300)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .background(MainSurface())
        }
        .animation(.spring(duration: 0.3), value: model.selection)
        .frame(minWidth: 820, minHeight: 520)
        .background(GlassBackdrop(glowCenterX: 100))
        .onAppear { appearance.apply() }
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

            ForEach(SmartList.allCases) { item in
                Button {
                    withAnimation(.spring(duration: 0.35, bounce: 0.25)) { list = item }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .frame(width: 18)
                            .foregroundStyle(list == item ? Theme.primary : Theme.secondaryText)
                        Text(item.title)
                            .foregroundStyle(Theme.primaryText)
                        Spacer()
                        let count = model.count(item)
                        if count > 0 && item != .done {
                            Text("\(count)")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .contentTransition(.numericText(value: Double(count)))
                                .foregroundStyle(item == .today && model.todos.contains { $0.isOverdue() } ? Theme.error : Theme.secondaryText)
                        }
                    }
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background {
                        if list == item {
                            RoundedRectangle(cornerRadius: Theme.radiusLarge)
                                .fill(Theme.selectionBackground)
                                .matchedGeometryEffect(id: "selection", in: selectionSpace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            AppearanceSwitch()
                .padding(.bottom, 14)
        }
        .padding(.horizontal, 12)
    }
}

/// The app mark: a planet, a tilted orbit and a check moon that circles it (still when Reduce Motion is on).
struct OrbitMark: View {
    var size: CGFloat
    var period: Double = 9
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let angle = reduceMotion ? -0.6 : context.date.timeIntervalSinceReferenceDate / period * 2 * .pi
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
        HStack(spacing: 2) {
            ForEach(Appearance.allCases, id: \.self) { option in
                Button { appearance = option } label: {
                    Image(systemName: option.icon)
                        .font(.system(size: 12))
                        .foregroundStyle(appearance == option ? Theme.primaryText : Theme.secondaryText)
                        .frame(width: 30, height: 24)
                        .background(RoundedRectangle(cornerRadius: Theme.radiusMedium).fill(appearance == option ? Theme.selectionBackground : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option.rawValue.capitalized)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLarge).strokeBorder(Theme.border))
    }
}
