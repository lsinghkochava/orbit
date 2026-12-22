import OrbitCore
import SwiftUI

struct ThemePicker: View {
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 8) {
                Circle().fill(Theme.primary).frame(width: 10, height: 10)
                Text(ThemeStore.shared.theme.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous).fill(Theme.track))
        }
        .buttonStyle(.row())
        .help("Change the theme")
        .accessibilityLabel("Theme: \(ThemeStore.shared.theme.title)")
        .popover(isPresented: $open, arrowEdge: .top) { ThemeGrid() }
    }
}

struct ThemeGrid: View {
    private static let columns = Array(repeating: GridItem(.fixed(92), spacing: 10), count: 3)

    var body: some View {
        LazyVGrid(columns: Self.columns, spacing: 10) {
            ForEach(OrbitTheme.allCases) { ThemeSwatch(theme: $0) }
        }
        .padding(16)
        .popoverSurface()
    }
}

/// A small window in the theme's own colours.
private struct ThemeSwatch: View {
    let theme: OrbitTheme

    var body: some View {
        let selected = ThemeStore.shared.theme == theme
        let palette = theme.palette(minute: ThemeStore.minuteOfDay)
        let shape = RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
        Button { ThemeStore.shared.theme = theme } label: {
            VStack(spacing: 5) {
                ThemeLight(palette: palette, solid: true)
                    .overlay(alignment: .topLeading) { preview(palette) }
                    .frame(height: 56)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(selected ? Theme.primary : Theme.border, lineWidth: selected ? 2 : 1))
                Text(theme.title)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Theme.primaryText : Theme.secondaryText)
            }
        }
        .buttonStyle(SurfaceButtonStyle(shape: shape, hoverFill: .clear))
        .help(theme == .blueHour ? "Drifts through the dark blues with the time of day" : theme.title)
        .accessibilityLabel(theme.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func preview(_ palette: Palette) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Group {
                if theme == .blueHour {
                    Image(systemName: "clock").font(.system(size: 9, weight: .bold)).foregroundStyle(Color(rgba: palette.accent))
                } else {
                    Circle().fill(Color(rgba: palette.accent)).padding(1)
                }
            }
            .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(Color(rgba: palette.text)).frame(width: 34, height: 3)
                Capsule().fill(Color(rgba: palette.muted)).frame(width: 22, height: 3)
            }
            .padding(.top, 3)
        }
        .padding(9)
    }
}
