import Foundation

/// Zed Next's themes, value for value from its `assets/themes/zed_next/zed_next.json`. Colours are 0xRRGGBBAA.
public struct Palette: Equatable {
    public var background, light, card, surface, border, text, muted, faint, accent, error, success, warning, track, thumb, hover, selected: UInt32
    public var isLight = false

    /// Part of the way from one palette to another, mixed per channel.
    public func mixed(with other: Palette, progress: Double) -> Palette {
        func mix(_ a: UInt32, _ b: UInt32) -> UInt32 {
            [24, 16, 8, 0].reduce(0) { result, shift in
                let from = Double((a >> shift) & 0xFF), to = Double((b >> shift) & 0xFF)
                return result | UInt32((from + (to - from) * progress).rounded()) << shift
            }
        }
        return Palette(background: mix(background, other.background),
                       light: mix(light, other.light),
                       card: mix(card, other.card),
                       surface: mix(surface, other.surface),
                       border: mix(border, other.border),
                       text: mix(text, other.text),
                       muted: mix(muted, other.muted),
                       faint: mix(faint, other.faint),
                       accent: mix(accent, other.accent),
                       error: mix(error, other.error),
                       success: mix(success, other.success),
                       warning: mix(warning, other.warning),
                       track: mix(track, other.track),
                       thumb: mix(thumb, other.thumb),
                       hover: mix(hover, other.hover),
                       selected: mix(selected, other.selected))
    }
}

public enum OrbitTheme: String, CaseIterable, Identifiable {
    case midnight, glacier, cobalt, dark, ember, tide, dusk, steel, light, sky, blueHour

    public var id: String { rawValue }
    public var title: String { self == .blueHour ? "Blue Hour" : rawValue.capitalized }

    /// `minute` is minutes after midnight; only Blue Hour depends on it.
    public func palette(minute: Int) -> Palette {
        switch self {
        case .blueHour:
            let (from, to, progress) = Self.blueHour(at: minute)
            return from.palette(minute: minute).mixed(with: to.palette(minute: minute), progress: progress)
        case .midnight:
            return Palette(background: 0x080A14EB, light: 0x2F41DC2E, card: 0x07091273, surface: 0x191D33FF, border: 0xFFFFFF1A, text: 0xE2E6F6FF,
                    muted: 0xB3BAD6FF, faint: 0x828BACFF, accent: 0x95A7FFFF, error: 0xFF8C9CFF, success: 0x7FDCAEFF, warning: 0xF3C87FFF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .glacier:
            return Palette(background: 0x0A0F18EB, light: 0x5AA9FF30, card: 0x080C1473, surface: 0x19222FFF, border: 0xFFFFFF1A, text: 0xE7F1F7FF,
                    muted: 0xB8C9D3FF, faint: 0x8497A3FF, accent: 0x93DDFFFF, error: 0xFFA0A6FF, success: 0x9BE6C4FF, warning: 0xF1D596FF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .cobalt:
            return Palette(background: 0x06101EEB, light: 0x0A6CFF3A, card: 0x050D1973, surface: 0x12233BFF, border: 0xFFFFFF1A, text: 0xE4EFFDFF,
                    muted: 0xB0C4DCFF, faint: 0x7A91ADFF, accent: 0x57A9FFFF, error: 0xFF8A95FF, success: 0x6FE3ACFF, warning: 0xF9CB74FF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .dark:
            return Palette(background: 0x0B0C0FEB, light: 0x3A58C826, card: 0x0B0C1073, surface: 0x202124FF, border: 0xFFFFFF1A, text: 0xE3E3E3FF,
                    muted: 0xB9BCC0FF, faint: 0x878C94FF, accent: 0x8AB4F8FF, error: 0xFF9B8CFF, success: 0x5ED9A6FF, warning: 0xF5BE6EFF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .ember:
            return Palette(background: 0x110D0AEB, light: 0xE0733226, card: 0x0F0B0973, surface: 0x261F1AFF, border: 0xFFFFFF1A, text: 0xEFE6DDFF,
                    muted: 0xC6B9ADFF, faint: 0x978B80FF, accent: 0xFFB26BFF, error: 0xFF8F7AFF, success: 0x9BD48AFF, warning: 0xF7C46CFF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .tide:
            return Palette(background: 0x081113EB, light: 0x14A5AB2B, card: 0x060E1073, surface: 0x152427FF, border: 0xFFFFFF1A, text: 0xDFECEEFF,
                    muted: 0xAEC3C6FF, faint: 0x7D9498FF, accent: 0x5FD6D8FF, error: 0xFF9488FF, success: 0x7FE0A8FF, warning: 0xF2C97DFF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .dusk:
            return Palette(background: 0x100C17EB, light: 0x8F4FE029, card: 0x0D091373, surface: 0x231B31FF, border: 0xFFFFFF1A, text: 0xE9E3F6FF,
                    muted: 0xBEB4D2FF, faint: 0x8F85A5FF, accent: 0xC6A8FFFF, error: 0xFF8FA0FF, success: 0x86DFB6FF, warning: 0xF5C987FF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .steel:
            return Palette(background: 0x0E1114EB, light: 0x5F82AB2B, card: 0x0B0E1173, surface: 0x1F262DFF, border: 0xFFFFFF1A, text: 0xDFE5ECFF,
                    muted: 0xB5BFCAFF, faint: 0x8793A0FF, accent: 0x93B8E0FF, error: 0xEC979BFF, success: 0x98CFA4FF, warning: 0xDFC184FF,
                    track: 0xFFFFFF14, thumb: 0xFFFFFF2B, hover: 0xFFFFFF0D, selected: 0xFFFFFF1A)
        case .light:
            return Palette(background: 0xF8FAFDEB, light: 0x8AB4F84D, card: 0xFFFFFFA6, surface: 0xFFFFFFFF, border: 0x1428461C, text: 0x1F1F1FFF,
                    muted: 0x4A4E54FF, faint: 0x717A85FF, accent: 0x0B57D0FF, error: 0xB3261EFF, success: 0x079669FF, warning: 0xA35200FF,
                    track: 0x1F1F1F0F, thumb: 0xFFFFFFFF, hover: 0x1F1F1F0A, selected: 0x1F1F1F14, isLight: true)
        case .sky:
            return Palette(background: 0xEDF5FFEB, light: 0x4A9DFF59, card: 0xFFFFFFA6, surface: 0xFFFFFFFF, border: 0x0A3D7A1F, text: 0x14263DFF,
                    muted: 0x3F5068FF, faint: 0x62738AFF, accent: 0x0A62CFFF, error: 0xB3261EFF, success: 0x067A55FF, warning: 0x8F4A00FF,
                    track: 0x0A3D7A12, thumb: 0xFFFFFFFF, hover: 0x0A3D7A0D, selected: 0x0A3D7A1A, isLight: true)
        }
    }

    /// What Blue Hour looks like from which minute of the day. All dark: text can't be read half way to a light theme.
    private static let hours: [(start: Int, theme: OrbitTheme)] = [
        (5 * 60, .midnight), (7 * 60 + 30, .glacier), (13 * 60, .cobalt), (18 * 60 + 30, .dark), (21 * 60 + 30, .midnight),
    ]

    static func blueHour(at minute: Int) -> (from: OrbitTheme, to: OrbitTheme, progress: Double) {
        let day = 24 * 60
        let next = hours.firstIndex { $0.start > minute } ?? 0
        let previous = (next + hours.count - 1) % hours.count
        let since = (minute + day - hours[previous].start) % day
        let length = (hours[next].start + day - hours[previous].start) % day
        return (hours[previous].theme, hours[next].theme, Double(since) / Double(length))
    }
}
