import SwiftUI

/// In-app ride-log viewer with category filters and share-sheet export.
///
/// The filters exist so the background-feed question can be answered on the spot:
/// show `feed` + `app` together and the gaps line up with backgrounding.
struct LogScreen: View {

    /// True when pushed from Settings rather than shown as a tab. A second
    /// NavigationStack inside the first breaks the back button and the title,
    /// so the wrapper is skipped in that case.
    var isPushed = false

    @State private var enabled: Set<RideLog.Category> = Set(RideLog.Category.allCases)
    @State private var entries: [RideLog.Entry] = []
    @State private var files: [URL] = []

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        if isPushed {
            content
        } else {
            NavigationStack { content }
        }
    }

    private var content: some View {
        ZStack {
                Theme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    filterBar

                    if entries.isEmpty {
                        emptyState
                    } else {
                        List {
                            ForEach(filtered.reversed()) { entry in
                                LogRow(entry: entry)
                                    .listRowBackground(Theme.background)
                                    .listRowSeparatorTint(Theme.separator)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .angularTitle("Ride log")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let url = files.first {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
            .onReceive(tick) { _ in refresh() }
            .onAppear { refresh() }
    }

    private var filtered: [RideLog.Entry] {
        entries.filter { enabled.contains($0.category) }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(RideLog.Category.allCases, id: \.self) { category in
                    let on = enabled.contains(category)
                    Button {
                        if on { enabled.remove(category) } else { enabled.insert(category) }
                    } label: {
                        Text(category.rawValue.uppercased())
                            .font(.system(size: 12, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(on ? .black : Theme.secondaryText)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background { AngularShape(cut: 8).fill(on ? Theme.accent : Theme.surfaceRaised) }
                            .overlay { AngularShape(cut: 8).strokeBorder(on ? .clear : Theme.hairline, lineWidth: 1) }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 10)
        }
        .background(Theme.surface)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 40))
                .foregroundStyle(Theme.secondaryText)
            Text("No log entries yet")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Text("Start navigation and the feed will appear here.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func refresh() {
        entries = RideLog.shared.recent
        files = RideLog.allLogs()
    }
}

struct LogRow: View {
    let entry: RideLog.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(Format.logTime(entry.t))
                    .font(Theme.readout(12))
                    .foregroundStyle(Theme.secondaryText)
                Text(entry.category.rawValue.uppercased())
                    .font(Theme.label(10))
                    .foregroundStyle(tint)
                Text(entry.appState)
                    .font(Theme.label(10))
                    .foregroundStyle(entry.appState == "background" ? Theme.warn : Theme.secondaryText)
                Spacer()
            }
            Text(entry.event)
                .font(Theme.readout(14))
                .foregroundStyle(Theme.primaryText)

            if let turn = entry.turn {
                Text("\(turn.state.label) · \(turn.maneuverName) · \(Format.distance(turn.distanceToStepMeters)) · \(turn.roadName)")
                    .font(Theme.readout(12))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(2)
            }

            if let detail = entry.detail, !detail.isEmpty {
                Text(detail.sorted(by: { $0.key < $1.key })
                        .map { "\($0.key)=\($0.value)" }
                        .joined(separator: "  "))
                    .font(Theme.readout(11))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, 4)
    }

    private var tint: Color {
        switch entry.category {
        case .feed:  return Theme.ok
        case .nav:   return Theme.accent
        case .app:   return Theme.secondaryText
        case .gps:   return Theme.warn
        case .ble:   return Theme.accent
        case .error: return Theme.danger
        }
    }
}
