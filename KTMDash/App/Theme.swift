import SwiftUI

/// Dark-first visual language. Large targets, high contrast, no decoration.
/// Safety rule: nothing here should need a careful tap.
///
/// The shapes are angular — corners cut at 45° rather than rounded — to match
/// the RideConnect look Ray asked for. `Angular.swift` holds the shape and the
/// components built on it; this file holds the tokens and the controls.
enum Theme {

    // MARK: Colour

    /// KTM orange, used sparingly for the primary action only.
    static let accent = Color(red: 1.00, green: 0.42, blue: 0.00)
    static let background = Color(red: 0.04, green: 0.04, blue: 0.05)
    static let surface = Color(red: 0.09, green: 0.09, blue: 0.10)
    static let surfaceRaised = Color(red: 0.14, green: 0.14, blue: 0.16)
    static let primaryText = Color.white
    static let secondaryText = Color(white: 0.62)
    static let separator = Color(white: 0.22)
    /// The 1pt border every card carries. Dimmer than `separator`: a card edge
    /// should describe the shape, not draw attention to it.
    static let hairline = Color(white: 0.19)

    static let ok = Color(red: 0.20, green: 0.80, blue: 0.45)
    static let warn = Color(red: 1.00, green: 0.72, blue: 0.10)
    static let danger = Color(red: 0.95, green: 0.27, blue: 0.24)

    // MARK: Metrics

    /// Apple's minimum is 44pt. Gloved hands on a bike get more.
    static let minTouchTarget: CGFloat = 56
    static let primaryButtonHeight: CGFloat = 72
    /// How far the 45° cut travels along each edge.
    static let chamfer: CGFloat = 14
    /// Kept for the few places that still want a true radius.
    static let corner: CGFloat = 14
    static let gutter: CGFloat = 16

    // MARK: Type

    /// Debug readouts are monospaced so digits don't jitter as values change.
    static func readout(_ size: CGFloat = 17) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }

    static func label(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .semibold, design: .default)
    }
}

// MARK: - Shared building blocks

/// The one primary action on a screen. Full width, unmissable.
///
/// Solid orange, not the outlined treatment RideConnect uses: this is the
/// button pressed with a glove on at a kerb, and fill beats outline for that.
struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, tint: tint)
    }

    /// A nested view so the style can read `isEnabled`, which `makeBody` cannot
    /// see directly. Without it a disabled START stayed orange at reduced
    /// opacity and still read as "press me".
    private struct StyledLabel: View {
        let configuration: Configuration
        let tint: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 22, weight: .heavy))
                .tracking(1.5)
                .textCase(.uppercase)
                .foregroundStyle(isEnabled ? Color.black : Theme.secondaryText)
                .frame(maxWidth: .infinity)
                .frame(height: Theme.primaryButtonHeight)
                .background {
                    AngularShape(cut: Theme.chamfer).fill(
                        isEnabled
                        ? AnyShapeStyle(LinearGradient(
                            colors: [tint, tint.opacity(0.82)],
                            startPoint: .top, endPoint: .bottom))
                        : AnyShapeStyle(Theme.surfaceRaised))
                }
                .overlay {
                    AngularShape(cut: Theme.chamfer)
                        .strokeBorder(isEnabled ? .clear : Theme.hairline, lineWidth: 1)
                }
                .opacity(configuration.isPressed ? 0.72 : 1)
                .contentShape(AngularShape(cut: Theme.chamfer))
        }
    }
}

/// Secondary actions: outlined, still large.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .tracking(1.1)
            .textCase(.uppercase)
            .foregroundStyle(Theme.primaryText)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.minTouchTarget)
            .background {
                AngularShape(cut: 10).fill(Theme.surfaceRaised)
            }
            .overlay {
                AngularShape(cut: 10).strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.65 : 1)
            .contentShape(AngularShape(cut: 10))
    }
}

/// Orange outline on dark — RideConnect's CONNECT NOW.
///
/// Used inside a card that already has its own fill, where a solid orange slab
/// would take over the card instead of sitting in it.
struct GhostButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .heavy))
            .tracking(1.8)
            .textCase(.uppercase)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.minTouchTarget)
            .background {
                AngularShape(cut: 12).fill(tint.opacity(configuration.isPressed ? 0.28 : 0.12))
            }
            .overlay {
                AngularShape(cut: 12).strokeBorder(tint, lineWidth: 1.5)
            }
            .contentShape(AngularShape(cut: 12))
    }
}

/// A titled panel used across the debug, search and settings screens.
struct Panel<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                SectionHeader(title)
            }
            content
        }
        .padding(Theme.gutter)
        .frame(maxWidth: .infinity, alignment: .leading)
        .angularCard()
    }
}
