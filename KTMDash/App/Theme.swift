import SwiftUI

/// Dark-first visual language. Large targets, high contrast, no decoration.
/// Safety rule: nothing here should need a careful tap.
enum Theme {

    // MARK: Colour

    /// KTM orange, used sparingly for the primary action only.
    static let accent = Color(red: 1.00, green: 0.42, blue: 0.00)
    static let background = Color(red: 0.05, green: 0.05, blue: 0.06)
    static let surface = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let surfaceRaised = Color(red: 0.16, green: 0.16, blue: 0.19)
    static let primaryText = Color.white
    static let secondaryText = Color(white: 0.62)
    static let separator = Color(white: 0.22)

    static let ok = Color(red: 0.20, green: 0.80, blue: 0.45)
    static let warn = Color(red: 1.00, green: 0.72, blue: 0.10)
    static let danger = Color(red: 0.95, green: 0.27, blue: 0.24)

    // MARK: Metrics

    /// Apple's minimum is 44pt. Gloved hands on a bike get more.
    static let minTouchTarget: CGFloat = 56
    static let primaryButtonHeight: CGFloat = 72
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
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(isEnabled ? Color.black : Theme.secondaryText)
                .frame(maxWidth: .infinity)
                .frame(height: Theme.primaryButtonHeight)
                .background(isEnabled
                            ? tint.opacity(configuration.isPressed ? 0.75 : 1)
                            : Theme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
                .contentShape(Rectangle())
        }
    }
}

/// Secondary actions: outlined, still large.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.primaryText)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.minTouchTarget)
            .background(Theme.surfaceRaised.opacity(configuration.isPressed ? 0.6 : 1))
            .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
            .contentShape(Rectangle())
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
                Text(title.uppercased())
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.secondaryText)
                    .tracking(0.8)
            }
            content
        }
        .padding(Theme.gutter)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
    }
}
