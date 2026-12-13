import SwiftUI

/// Destination search: Places Autocomplete, recents, and a Google Maps link paste.
///
/// Typing is a parked-only activity. Presented as a sheet over Navigate rather
/// than as its own tab, and choosing a destination begins the ride - so getting
/// somewhere is one action instead of "search here, then press START there".
struct SearchScreen: View {

    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var places = PlacesService()
    @StateObject private var nominatim = NominatimClient()
    @StateObject private var recents = RecentDestinations()

    @State private var query = ""
    @State private var pasteText = ""
    @State private var showPaste = false
    @State private var pasteError: String?
    @State private var resolving = false
    @FocusState private var queryFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Theme.gutter) {
                        searchField

                        if Secrets.state != .present, settings.provider == .google {
                            ErrorBanner(level: .error,
                                        title: "No API key",
                                        message: "Google search needs a Maps Platform key in Config/Secrets.xcconfig. Switch to OpenStreetMap in Settings to search without one.")
                        }

                        results

                        if query.isEmpty, !recents.items.isEmpty {
                            recentsSection
                        }

                        pasteSection
                    }
                    .padding(Theme.gutter)
                }
            }
            .navigationTitle("Where to?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
    }

    // MARK: Field

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.secondaryText)
            TextField("Where to?", text: $query)
                .font(.system(size: 19))
                .foregroundStyle(Theme.primaryText)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($queryFocused)
                .onSubmit { submitOSMSearch() }
                .onChange(of: query) { _, new in
                    // Nominatim's usage policy forbids type-ahead: "Auto-complete
                    // search ... you must not implement such a service on the
                    // client side using the API." So in OSM mode nothing happens
                    // until the rider submits.
                    guard settings.provider == .google else {
                        if new.isEmpty { nominatim.reset() }
                        return
                    }
                    if new.isEmpty {
                        places.endSession()
                    } else {
                        places.search(query: new, near: env.location.currentCoordinate)
                    }
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    places.endSession()
                    nominatim.reset()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 44, height: 44)
                }
            }
        }
        .padding(.horizontal, Theme.gutter)
        .frame(height: Theme.minTouchTarget)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
    }

    // MARK: Results

    @ViewBuilder
    private var results: some View {
        if settings.provider == .osm {
            osmResults
        } else {
            googleResults
        }
    }

    /// OSM mode: an explicit Search button, because type-ahead is forbidden.
    @ViewBuilder
    private var osmResults: some View {
        if !query.isEmpty {
            Button("Search OpenStreetMap") { submitOSMSearch() }
                .buttonStyle(SecondaryButtonStyle())
        }

        switch nominatim.state {
        case .idle:
            EmptyView()
        case .searching:
            HStack(spacing: 10) {
                ProgressView().tint(Theme.accent)
                Text("Searching…").font(.system(size: 15)).foregroundStyle(Theme.secondaryText)
                Spacer()
            }
            .padding(Theme.gutter)
        case .empty:
            ErrorBanner(level: .warning, title: "Nothing found",
                        message: "No OpenStreetMap place matched \"\(query)\" in Nepal. Try a different name, or paste a link or lat,lng below.")
        case .failed(let message):
            ErrorBanner(level: .error, title: "Search failed", message: message)
        case .results(let places):
            VStack(spacing: 8) {
                ForEach(places) { place in
                    Button { chooseOSM(place) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Theme.accent)
                            Text(place.displayName)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.primaryText)
                                .multilineTextAlignment(.leading)
                                .lineLimit(3)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, Theme.gutter)
                        .frame(minHeight: 64)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Text("Search results © OpenStreetMap contributors (ODbL)")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    @ViewBuilder
    private var googleResults: some View {
        switch places.state {
        case .idle:
            EmptyView()

        case .searching:
            HStack(spacing: 10) {
                ProgressView().tint(Theme.accent)
                Text("Searching…")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
            }
            .padding(Theme.gutter)

        case .empty:
            ErrorBanner(level: .warning,
                        title: "Nothing found",
                        message: "No places matched \"\(query)\" near you. Try a shorter name, or paste a Google Maps link below.")

        case .failed(let message):
            ErrorBanner(level: .error, title: "Search failed", message: message)

        case .results(let suggestions):
            VStack(spacing: 8) {
                ForEach(suggestions) { suggestion in
                    Button {
                        choose(suggestion)
                    } label: {
                        SuggestionRow(suggestion: suggestion)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var recentsSection: some View {
        Panel("Recent") {
            VStack(spacing: 8) {
                ForEach(recents.items) { destination in
                    Button {
                        env.choose(destination)
                        recents.add(destination)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: destination.source == .placeID ? "mappin.circle.fill" : "scope")
                                .foregroundStyle(Theme.accent)
                            Text(destination.label)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Theme.primaryText)
                                .lineLimit(1)
                            Spacer()
                        }
                        .frame(minHeight: Theme.minTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Remove", role: .destructive) { recents.remove(destination) }
                    }
                }
            }
        }
    }

    // MARK: Paste fallback

    private var pasteSection: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation { showPaste.toggle() }
                } label: {
                    HStack {
                        Image(systemName: "link")
                        Text("Paste a Maps link or lat,lng")
                            .font(.system(size: 16, weight: .semibold))
                        Spacer()
                        Image(systemName: showPaste ? "chevron.up" : "chevron.down")
                    }
                    .foregroundStyle(Theme.primaryText)
                    .frame(minHeight: Theme.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showPaste {
                    TextField("https://maps.app.goo.gl/…  or  27.7172,85.3240", text: $pasteText, axis: .vertical)
                        .font(Theme.readout(14))
                        .foregroundStyle(Theme.primaryText)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(10)
                        .background(Theme.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                    if let pasteError {
                        Text(pasteError)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.danger)
                    }

                    Button(resolving ? "Resolving…" : "Use this") { resolvePaste() }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(pasteText.isEmpty || resolving)
                }
            }
        }
    }

    // MARK: Actions

    private func submitOSMSearch() {
        guard settings.provider == .osm else { return }
        queryFocused = false
        nominatim.search(query, near: env.location.currentCoordinate)
    }

    /// Stores the rider-facing label plus coordinates. OSM data is ODbL, and
    /// keeping the display name locally for a personal app is within that.
    private func chooseOSM(_ place: NominatimClient.Place) {
        let label = place.displayName.split(separator: ",").first.map(String.init)
            ?? place.displayName
        let destination = Destination.point(place.coordinate, label: label)
        recents.add(destination)
        env.choose(destination)
        nominatim.reset()
        query = ""
        queryFocused = false
    }

    private func choose(_ suggestion: PlacesService.Suggestion) {
        // The label is the rider-facing name; Google's secondary text is not stored.
        let destination = Destination.place(id: suggestion.id, label: suggestion.primary)
        recents.add(destination)
        env.choose(destination)
        places.endSession()      // selection ends the autocomplete session
        query = ""
        queryFocused = false
    }

    private func resolvePaste() {
        pasteError = nil
        let text = pasteText

        if let shortURL = DestinationLinkParser.needsRedirect(text) {
            resolving = true
            Task {
                defer { resolving = false }
                do {
                    let destination = try await DestinationLinkParser.resolve(shortURL)
                    accept(destination)
                } catch {
                    pasteError = "Could not follow that link. Open it in a browser and paste the full URL instead."
                }
            }
            return
        }

        do {
            accept(try DestinationLinkParser.parse(text))
        } catch DestinationLinkParser.ParseError.empty {
            pasteError = "Nothing to read."
        } catch {
            pasteError = "Not a Google Maps link or a \"lat,lng\" pair."
        }
    }

    private func accept(_ destination: Destination) {
        recents.add(destination)
        env.choose(destination)
        pasteText = ""
        showPaste = false
        pasteError = nil
    }
}

/// One autocomplete result. Large target, primary bold, secondary grey.
struct SuggestionRow: View {
    let suggestion: PlacesService.Suggestion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.primary)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                if !suggestion.secondary.isEmpty {
                    Text(suggestion.secondary)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let d = suggestion.distanceMeters {
                Text(Format.distance(d))
                    .font(Theme.readout(13))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .frame(minHeight: 64)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
        .contentShape(Rectangle())
    }
}
