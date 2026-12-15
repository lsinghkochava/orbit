import SwiftUI

enum Motion {
    /// Critically damped: nothing overshoots unless a gesture threw it.
    static let settle = Animation.spring(duration: 0.35, bounce: 0)
    static let quick = Animation.spring(duration: 0.25, bounce: 0)
    static let press = Animation.easeOut(duration: 0.1)
    static let reduced = Animation.easeOut(duration: 0.15)
}

/// The app-wide button feel: hover tint, and a press that answers on pointer-down.
struct SurfaceButtonStyle<S: Shape>: ButtonStyle {
    let shape: S
    var pressedScale: CGFloat = 0.96
    var hoverFill: Color = Theme.hover

    func makeBody(configuration: Configuration) -> some View {
        HoverWrapper { hovered in
            configuration.label
                .background(shape.fill(configuration.isPressed ? Theme.selectionBackground : (hovered ? hoverFill : .clear)))
                .contentShape(shape)
                .scaleEffect(configuration.isPressed ? pressedScale : 1)
                .animation(Motion.press, value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == SurfaceButtonStyle<Capsule> {
    static var capsule: Self { .init(shape: Capsule()) }
}

extension ButtonStyle where Self == SurfaceButtonStyle<Circle> {
    static var circle: Self { .init(shape: Circle(), pressedScale: 0.9) }
}

extension ButtonStyle where Self == SurfaceButtonStyle<RoundedRectangle> {
    static func row(_ radius: CGFloat = Theme.radiusLarge) -> Self {
        .init(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), pressedScale: 0.985)
    }
}

struct HoverWrapper<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @State private var hovered = false

    var body: some View {
        content(hovered).onHover { hovered = $0 }
    }
}

/// One themed segmented control for every either/or choice, with a thumb that glides to the pick.
struct Segmented<Option: Hashable, Label: View>: View {
    let options: [Option]
    @Binding var selection: Option
    var fills = false
    let name: (Option) -> String
    @ViewBuilder let label: (Option) -> Label
    @Namespace private var space

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = selection == option
                Button { selection = option } label: {
                    label(option)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(selected ? Theme.primaryText : Theme.secondaryText)
                        .frame(minWidth: 30, maxWidth: fills ? .infinity : nil, minHeight: 24)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: Theme.radiusMedium, style: .continuous)
                                    .fill(Theme.thumb)
                                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 0.5)
                                    .matchedGeometryEffect(id: "thumb", in: space)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(SurfaceButtonStyle(shape: RoundedRectangle(cornerRadius: Theme.radiusMedium, style: .continuous), hoverFill: .clear))
                .help(name(option))
                .accessibilityLabel(name(option))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous).fill(Theme.track))
        .animation(Motion.quick, value: selection)
    }
}

struct Pill: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? Theme.onPrimary : Theme.primaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Capsule().fill(selected ? Theme.primary : Theme.track))
        }
        .buttonStyle(.capsule)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The card-coloured capsule that opens a popover.
struct PopoverTrigger: View {
    let icon: String
    let text: String
    var color = Theme.primaryText
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12))
                Text(text).font(.system(size: 12, weight: .medium)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().strokeBorder(Theme.border))
        }
        .buttonStyle(.capsule)
    }
}

extension View {
    /// Overdraws so the card colour also covers the popover's own rim and arrow.
    func popoverSurface() -> some View { background(Theme.card.padding(-80)) }

    /// The system prompt ignores its colour on macOS and is too faint on white.
    func placeholder(_ text: String, visible: Bool) -> some View {
        overlay(alignment: .topLeading) {
            if visible {
                Text(text)
                    .foregroundStyle(Theme.secondaryText.opacity(0.85))
                    .lineLimit(1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Floats over the list after a delete; not modal, so it never blocks the next action.
struct UndoNotice: View {
    let title: String
    let undo: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 12) {
            Text("Deleted “\(title)”")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
            Button(action: undo) {
                Text("Undo")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.capsule)
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(Capsule().fill(reduceTransparency ? AnyShapeStyle(Theme.card) : AnyShapeStyle(.regularMaterial)))
        .overlay(Capsule().strokeBorder(Theme.border))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
        .frame(maxWidth: 420)
    }
}
