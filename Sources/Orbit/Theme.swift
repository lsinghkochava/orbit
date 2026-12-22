import OrbitCore
import SwiftUI

/// The picked theme and its colours. Views that read a `Theme` token redraw when it changes.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    private static let key = "theme"
    private static let blueHourStep: TimeInterval = 120

    var theme: OrbitTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Self.key)
            refresh()
        }
    }
    private(set) var palette: Palette

    static var minuteOfDay: Int {
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (now.hour ?? 0) * 60 + (now.minute ?? 0)
    }

    private init() {
        let defaults = UserDefaults.standard
        let first: OrbitTheme = defaults.string(forKey: "appearance") == "light" ? .light : .midnight
        let theme = defaults.string(forKey: Self.key).flatMap(OrbitTheme.init) ?? first
        self.theme = theme
        palette = theme.palette(minute: Self.minuteOfDay)
        Timer.scheduledTimer(withTimeInterval: Self.blueHourStep, repeats: true) { [weak self] _ in
            if self?.theme == .blueHour { self?.refresh() }
        }
    }

    func refresh() {
        palette = theme.palette(minute: Self.minuteOfDay)
        NSApp.appearance = NSAppearance(named: palette.isLight ? .aqua : .darkAqua)
    }
}

enum Theme {
    private static var palette: Palette { ThemeStore.shared.palette }
    private static var moreContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }

    static var primary: Color { Color(rgba: palette.accent) }
    static var onPrimary: Color { palette.isLight ? .white : Color(rgba: palette.background | 0xFF) }
    static var success: Color { Color(rgba: palette.success) }
    static var warning: Color { Color(rgba: palette.warning) }
    static var error: Color { Color(rgba: palette.error) }

    static var primaryText: Color { Color(rgba: palette.text) }
    static var secondaryText: Color { Color(rgba: moreContrast ? palette.text : palette.muted) }
    static var border: Color { Color(rgba: moreContrast ? palette.faint : palette.border) }
    static var borderStrong: Color { Color(rgba: palette.faint) }

    /// Cards let the window's light through; a surface is solid, for what floats over other content.
    static var card: Color { Color(rgba: palette.card) }
    static var surface: Color { Color(rgba: palette.surface) }

    static var selectionBackground: Color { Color(rgba: palette.selected) }
    static var hover: Color { Color(rgba: palette.hover) }
    /// Sunken control background and the raised thumb on it.
    static var track: Color { Color(rgba: palette.track) }
    static var thumb: Color { Color(rgba: palette.thumb) }

    static let radiusSmall: CGFloat = 4
    static let radiusMedium: CGFloat = 6
    static let radiusLarge: CGFloat = 8
    static let radiusXL: CGFloat = 14
}

extension Color {
    /// 0xRRGGBBAA
    init(rgba: UInt32) {
        let channel = { (shift: UInt32) in Double((rgba >> shift) & 0xFF) / 255 }
        self.init(.sRGB, red: channel(24), green: channel(16), blue: channel(8), opacity: channel(0))
    }
}

/// The window colour lit by the theme's light: from the left to half way, and faintly from the bottom.
struct ThemeLight: View {
    let palette: Palette
    let solid: Bool

    var body: some View {
        let light = Color(rgba: palette.light)
        GeometryReader { geo in
            Color(rgba: solid ? palette.background | 0xFF : palette.background)
            LinearGradient(colors: [light, light.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.5)
            LinearGradient(colors: [light.opacity(0.3), light.opacity(0)], startPoint: .bottom, endPoint: .top)
                .frame(height: geo.size.height * 0.6)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// Window backdrop. In full screen nothing is behind the window, so it turns solid there.
struct ThemeBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var fullScreen = false

    var body: some View {
        let solid = reduceTransparency || fullScreen
        ZStack {
            if !solid { BehindWindowBlur() }
            ThemeLight(palette: ThemeStore.shared.palette, solid: solid)
        }
        .ignoresSafeArea()
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in fullScreen = true }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { _ in fullScreen = false }
    }
}

/// Drives decorative motion. It holds still under Reduce Motion and while another app is in front, then resumes where it stopped.
struct AmbientTimeline<Content: View>: View {
    let framesPerSecond: Double
    @ViewBuilder let content: (TimeInterval) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive
    @State private var clock = Clock()

    private final class Clock {
        private var last: Date?
        private var elapsed: TimeInterval = 0

        func advance(to date: Date) -> TimeInterval {
            if let last { elapsed += min(max(date.timeIntervalSince(last), 0), 0.1) }
            last = date
            return elapsed
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / framesPerSecond, paused: reduceMotion || !appearsActive)) { context in
            content(clock.advance(to: context.date))
        }
    }
}

private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .underWindowBackground
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
