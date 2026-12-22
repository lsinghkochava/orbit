import SwiftUI

/// Korus design tokens, ported from skwad-next's Theme.swift so Orbit looks like a sibling app.
enum Theme {
    private static func dynamic(light: String, dark: String, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1,
                                contrast: (light: String, dark: String)? = nil) -> Color {
        Color(nsColor: NSColor(name: nil, dynamicProvider: { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { [.darkAqua, .vibrantDark].contains($0) } ?? false
            if let contrast, NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
                return NSColor(Color(hex: isDark ? contrast.dark : contrast.light))
            }
            return NSColor(Color(hex: isDark ? dark : light)).withAlphaComponent(isDark ? darkAlpha : lightAlpha)
        }))
    }

    static let primary = dynamic(light: "#0B57D0", dark: "#8AB4F8")
    static let onPrimary = dynamic(light: "#FFFFFF", dark: "#062E6F")
    static let primaryContainer = dynamic(light: "#D3E3FD", dark: "#0842A0")
    static let onPrimaryContainer = dynamic(light: "#041E49", dark: "#D3E3FD")
    static let success = dynamic(light: "#079669", dark: "#5ED9A6")
    static let warning = dynamic(light: "#A35200", dark: "#F5BE6E")
    static let error = dynamic(light: "#B3261E", dark: "#FF9B8C")

    static let surfaceLowest = dynamic(light: "#FFFFFF", dark: "#131314")
    static let surfaceLow = dynamic(light: "#F0F4F9", dark: "#1E1F20")
    static let surfaceBase = dynamic(light: "#E9EEF6", dark: "#282A2C")

    static let primaryText = dynamic(light: "#1F1F1F", dark: "#E3E3E3")
    static let secondaryText = dynamic(light: "#4A4E54", dark: "#B9BCC0", contrast: ("#2A2D31", "#E3E3E3"))
    static let border = dynamic(light: "#D3D9E1", dark: "#36393D", contrast: ("#5C6066", "#9AA3AE"))
    static let borderStrong = dynamic(light: "#9AA3AE", dark: "#5C6066")

    /// The main pane and the cards on it: tinted surface + white cards in light, near-black + lifted grey in dark.
    static let mainSurface = dynamic(light: "#F6F8FB", dark: "#131314")
    static let card = dynamic(light: "#FFFFFF", dark: "#202124")

    static let backdropBase = dynamic(light: "#F8FAFD", dark: "#060708", lightAlpha: 0.65, darkAlpha: 0.97)
    static let backdropGlow = dynamic(light: "#8AB4F8", dark: "#1D2E80", lightAlpha: 0.85, darkAlpha: 0.95)

    static let selectionBackground = dynamic(light: "#1F1F1F", dark: "#FFFFFF", lightAlpha: 0.08, darkAlpha: 0.1)
    static let hover = dynamic(light: "#1F1F1F", dark: "#FFFFFF", lightAlpha: 0.04, darkAlpha: 0.05)
    /// Sunken control background and the raised thumb on it.
    static let track = dynamic(light: "#1F1F1F", dark: "#FFFFFF", lightAlpha: 0.06, darkAlpha: 0.08)
    static let thumb = dynamic(light: "#FFFFFF", dark: "#4A4D52")

    static let radiusSmall: CGFloat = 4
    static let radiusMedium: CGFloat = 6
    static let radiusLarge: CGFloat = 8
    static let radiusXL: CGFloat = 14
}

extension Color {
    init(hex: String) {
        var rgb: UInt64 = 0
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&rgb)
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

/// Window backdrop: near-black with a Gemini-blue glow, over the behind-window blur.
struct GlassBackdrop: View {
    /// Horizontal glow center in points from the leading edge; nil centers it on the window.
    var glowCenterX: CGFloat?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if reduceTransparency { Theme.mainSurface } else { BehindWindowBlur() }
                Theme.backdropBase
                EllipticalGradient(colors: [Theme.backdropGlow, Theme.backdropGlow.opacity(0.35), .clear],
                                   center: UnitPoint(x: glowCenterX.map { $0 / max(geo.size.width, 1) } ?? 0.55, y: 0.55),
                                   startRadiusFraction: 0, endRadiusFraction: 0.7)
            }
        }
        .ignoresSafeArea()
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
