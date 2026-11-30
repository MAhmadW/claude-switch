import SwiftUI

/// The look of every button in the panel: a pill that brightens under the
/// pointer and deepens while pressed, so it is always clear what is clickable.
///
///     Button("Install") { … }.buttonStyle(.pill(.prominent))
struct PillButtonStyle: ButtonStyle {
    enum Kind {
        /// Neutral. The default.
        case normal
        /// Filled with the accent colour, for the one main action on a screen.
        case prominent
        /// Red, for actions that remove something or quit.
        case destructive
    }

    enum Shape {
        /// Fully rounded ends, for compact buttons.
        case capsule
        /// Slightly rounded corners, for full-width rows.
        case rounded
    }

    var kind: Kind = .normal
    var shape: Shape = .capsule

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, shape: shape)
    }

    /// A view of its own, because tracking hover needs state and a button
    /// style cannot hold any.
    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: Kind
        let shape: Shape
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        private var pressed: Bool { configuration.isPressed }

        var body: some View {
            // Fully rounded ends use plain circular corners: the continuous
            // style draws small notches when the radius is half the height.
            let outline = shape == .capsule
                ? RoundedRectangle(cornerRadius: 100, style: .circular)
                : RoundedRectangle(cornerRadius: 8, style: .continuous)
            configuration.label
                .font(.callout.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .foregroundStyle(foreground)
                .background(
                    outline.fill(background)
                        .overlay(outline.fill(tint))
                        .overlay(outline.strokeBorder(border, lineWidth: 1))
                )
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(outline)
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.12), value: hovering)
                .animation(.easeOut(duration: 0.06), value: pressed)
        }

        private var foreground: Color {
            switch kind {
            case .normal: return .primary
            case .prominent: return .white
            case .destructive: return .red
            }
        }

        private var background: Color {
            switch kind {
            case .normal: return Color.primary.opacity(pressed ? 0.22 : (hovering ? 0.13 : 0.07))
            case .prominent: return Color.accentColor
            case .destructive: return Color.red.opacity(pressed ? 0.42 : (hovering ? 0.28 : 0.14))
            }
        }

        /// Laid over the fill. A prominent pill keeps its accent colour and is
        /// lightened on hover and darkened on press; the others change their
        /// fill instead.
        private var tint: Color {
            guard kind == .prominent else { return .clear }
            if pressed { return Color.black.opacity(0.22) }
            if hovering { return Color.white.opacity(0.12) }
            return .clear
        }

        private var border: Color {
            switch kind {
            case .normal: return Color.primary.opacity(hovering ? 0.16 : 0.09)
            case .prominent: return Color.white.opacity(0.10)
            case .destructive: return Color.red.opacity(hovering ? 0.5 : 0.3)
            }
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }

    static func pill(_ kind: PillButtonStyle.Kind, shape: PillButtonStyle.Shape = .capsule) -> PillButtonStyle {
        PillButtonStyle(kind: kind, shape: shape)
    }
}
