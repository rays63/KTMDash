import SwiftUI

/// The angular look.
///
/// Ray asked for the app to read like RideConnect: chamfered corners instead of
/// rounded ones, hairline borders, uppercase tracked labels, and orange used as
/// a state signal rather than decoration.
///
/// It is a skin, deliberately. Nothing in here changes a layout, a touch target
/// or a control's behaviour — the safety rules from `Theme` still set the sizes,
/// and a cut corner is cosmetic. Keeping the restyle to its own file means the
/// screens stay readable as screens.

// MARK: - Shape

/// A rectangle with corners cut off at 45° instead of rounded.
///
/// Two opposite corners is the house style: cutting all four reads as an octagon
/// and loses the sense of direction the diagonal gives.
struct AngularShape: Shape {

    enum Corner: Hashable {
        case topLeading, topTrailing, bottomTrailing, bottomLeading
    }

    var cut: CGFloat = Theme.chamfer
    var corners: Set<Corner> = [.topTrailing, .bottomLeading]
    /// Set by `inset(by:)`; `strokeBorder` uses it to keep the line inside the
    /// shape rather than straddling its edge.
    var insetAmount: CGFloat = 0

    func path(in bounds: CGRect) -> Path {
        let rect = bounds.insetBy(dx: insetAmount, dy: insetAmount)
        // Offsetting a 45 degree edge inward by d shortens the cut it makes
        // along each side by d*(2 - sqrt 2), so the diagonal stays parallel.
        let shrunk = cut - insetAmount * (2 - 2.squareRoot())
        // Never let the cut eat more than half the shorter side, or the path
        // self-intersects on small controls like a 44pt pill.
        let c = max(0, min(shrunk, min(rect.width, rect.height) / 2))

        var p = Path()
        let tl = corners.contains(.topLeading) ? c : 0
        let tr = corners.contains(.topTrailing) ? c : 0
        let br = corners.contains(.bottomTrailing) ? c : 0
        let bl = corners.contains(.bottomLeading) ? c : 0

        p.move(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        p.addLine(to: CGPoint(x: rect.minX + tl, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + tr))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        p.addLine(to: CGPoint(x: rect.maxX - br, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - bl))
        p.closeSubpath()
        return p
    }
}

/// Needed for `strokeBorder`, which is what draws a hairline that sits inside
/// the card instead of half outside it.
extension AngularShape: InsettableShape {
    func inset(by amount: CGFloat) -> AngularShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

extension AngularShape {
    /// The default pair, for callers that only want to change the cut size.
    static func standard(_ cut: CGFloat = Theme.chamfer) -> AngularShape {
        AngularShape(cut: cut)
    }
}

// MARK: - Surfaces

extension View {

    /// A panel: chamfered, hairline-bordered, with a gradient that lifts the
    /// top-left corner so cards do not read as flat grey blocks.
    ///
    /// `active` turns the border orange. That is the whole signal vocabulary —
    /// a thing is either live or it is not.
    func angularCard(active: Bool = false,
                     cut: CGFloat = Theme.chamfer,
                     corners: Set<AngularShape.Corner> = [.topTrailing, .bottomLeading]) -> some View {
        let shape = AngularShape(cut: cut, corners: corners)
        return self
            .background {
                shape.fill(
                    LinearGradient(colors: active
                                   ? [Theme.surfaceRaised, Theme.accent.opacity(0.10)]
                                   : [Theme.surfaceRaised, Theme.surface],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            }
            .overlay {
                shape.strokeBorder(active ? Theme.accent.opacity(0.85) : Theme.hairline,
                                   lineWidth: 1)
            }
            .contentShape(shape)
    }

    /// Clip to the house shape without drawing a surface — for maps and artwork,
    /// which bring their own background.
    func angularClip(cut: CGFloat = Theme.chamfer,
                     corners: Set<AngularShape.Corner> = [.topTrailing, .bottomLeading]) -> some View {
        clipShape(AngularShape(cut: cut, corners: corners))
    }
}

// MARK: - Type

extension View {

    /// Uppercase, tracked, small: the caption above every value in this app.
    func captionLabel(_ size: CGFloat = 11) -> some View {
        self.font(.system(size: size, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(Theme.secondaryText)
            .textCase(.uppercase)
    }
}

/// The grey rule that introduces a group of cards — "RIDING STATISTICS".
struct SectionHeader: View {
    let title: String
    var trailing: String?

    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title).captionLabel(12)
            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)
            if let trailing {
                Text(trailing).captionLabel(12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Small parts

/// Caption over value, in a chamfered tile. The unit of every readout row.
struct StatTile: View {
    let label: String
    let value: String
    var tint: Color = Theme.primaryText
    var active: Bool = false

    var body: some View {
        VStack(spacing: 4) {
            Text(label).captionLabel(10)
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .angularCard(active: active, cut: 10)
    }
}

/// Dot plus uppercase word: connection state, at a glance, in one line.
struct StatusPill: View {
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text(text)
                .font(.system(size: 12, weight: .bold))
                .tracking(1.4)
                .textCase(.uppercase)
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background {
            AngularShape(cut: 7).fill(tint.opacity(0.12))
        }
        .overlay {
            AngularShape(cut: 7).strokeBorder(tint.opacity(0.45), lineWidth: 1)
        }
    }
}

/// A square chamfered tile holding one glyph — the icon slot used in headers.
struct GlyphTile<Content: View>: View {
    var size: CGFloat = 44
    var active: Bool = true
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(active ? Theme.accent : Theme.secondaryText)
            .frame(width: size, height: size)
            .background {
                AngularShape(cut: size * 0.24)
                    .fill(active ? Theme.accent.opacity(0.15) : Theme.surfaceRaised)
            }
            .overlay {
                AngularShape(cut: size * 0.24)
                    .strokeBorder(active ? Theme.accent.opacity(0.6) : Theme.hairline, lineWidth: 1)
            }
    }
}

// MARK: - Tab bar

/// The bottom bar, drawn rather than inherited.
///
/// UIKit's tab bar cannot do the orange cap over the selected item, and the
/// stock blurred chrome fights a black app. This is a plain HStack; the TabView
/// behind it still owns selection and tab state.
struct AngularTabBar: View {

    @Binding var selection: AppEnvironment.Tab

    struct Item: Identifiable {
        let tab: AppEnvironment.Tab
        let title: String
        /// Either an SF Symbol or an asset — the Bike tab uses the KTM mark.
        let systemImage: String?
        let assetImage: String?
        var id: AppEnvironment.Tab { tab }
    }

    let items: [Item]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let selected = selection == item.tab
                Button {
                    // Haptic only on an actual change, not on re-tapping the
                    // tab you are already on.
                    if !selected {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        selection = item.tab
                    }
                } label: {
                    VStack(spacing: 6) {
                        // The orange cap over the live tab, RideConnect's tell.
                        Rectangle()
                            .fill(selected ? Theme.accent : .clear)
                            .frame(width: 34, height: 3)

                        glyph(for: item)
                            .frame(height: 24)

                        Text(item.title)
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.9)
                            .textCase(.uppercase)
                            .foregroundStyle(selected ? Theme.accent : Theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .frame(height: 62)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                Theme.background
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(.easeOut(duration: 0.15), value: selection)
    }

    @ViewBuilder
    private func glyph(for item: Item) -> some View {
        let selected = selection == item.tab
        if let asset = item.assetImage {
            Image(asset)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: 17)
                .foregroundStyle(selected ? Theme.accent : Theme.secondaryText)
        } else if let symbol = item.systemImage {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(selected ? Theme.accent : Theme.secondaryText)
        }
    }
}

// MARK: - Segmented control

/// A two-or-three-way switch in the house shape.
///
/// `.pickerStyle(.segmented)` draws a rounded capsule that cannot be reshaped,
/// so the two pickers in Settings were the last round things on screen. This
/// does the same job with the same semantics and larger targets.
struct AngularSegmented<Option: Hashable>: View {

    @Binding var selection: Option
    let options: [Option]
    let title: (Option) -> String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button {
                    if !on { selection = option }
                } label: {
                    Text(title(option))
                        .font(.system(size: 14, weight: .bold))
                        .tracking(0.9)
                        .textCase(.uppercase)
                        .foregroundStyle(on ? Color.black : Theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background { AngularShape(cut: 10).fill(on ? Theme.accent : Theme.surfaceRaised) }
                        .overlay {
                            AngularShape(cut: 10)
                                .strokeBorder(on ? .clear : Theme.hairline, lineWidth: 1)
                        }
                        .contentShape(AngularShape(cut: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
        }
    }
}

// MARK: - Navigation bar

extension View {

    /// Uppercase, tracked navigation titles, to match the rest of the chrome.
    ///
    /// `navigationTitle` alone gives a sentence-case system title, which read
    /// as a different app's bar sitting on top of this one.
    func angularTitle(_ text: String) -> some View {
        self.navigationTitle(text)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(text)
                        .font(.system(size: 15, weight: .heavy))
                        .tracking(2.0)
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.primaryText)
                }
            }
    }
}
