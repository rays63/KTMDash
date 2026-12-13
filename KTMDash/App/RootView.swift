import SwiftUI

/// Three tabs: Navigate, Bike, Settings.
///
/// Search used to be its own tab, which made choosing a destination a two-tab
/// job: search here, then go there to press START. It is now a sheet over the
/// Navigate screen that starts the ride on selection.
///
/// The ride log moved under Settings. It is how a problem gets diagnosed, not
/// something to reach for mid-ride, so it does not deserve a tab.
///
/// The bar itself is drawn by `AngularTabBar` rather than UIKit: the orange cap
/// over the live tab is not something `UITabBar` can do, and its blurred chrome
/// reads grey against a black app. `TabView` is still underneath and still owns
/// selection and per-tab state — only its bar is hidden.
struct RootView: View {

    @EnvironmentObject private var env: AppEnvironment

    private let tabs: [AngularTabBar.Item] = [
        .init(tab: .ride, title: "Navigate",
              systemImage: "location.north.fill", assetImage: nil),
        // The KTM mark, not a bicycle. It is the only tab that is about this
        // specific machine, so it gets the machine's badge.
        .init(tab: .bike, title: "Bike",
              systemImage: nil, assetImage: "KTMMark"),
        .init(tab: .settings, title: "Settings",
              systemImage: "gearshape.fill", assetImage: nil),
    ]

    var body: some View {
        TabView(selection: $env.selectedTab) {
            chrome(RideScreen())
                .tag(AppEnvironment.Tab.ride)

            chrome(BikeDataScreen())
                .tag(AppEnvironment.Tab.bike)

            chrome(SettingsScreen())
                .tag(AppEnvironment.Tab.settings)
        }
        .tint(Theme.accent)
    }

    /// Hide UIKit's bar and inset the screen for ours.
    ///
    /// The inset goes on each screen rather than once on the `TabView`: put it
    /// outside and SwiftUI does not carry it through to the tab contents, so
    /// the Ride screen's START bar ended up behind the tab bar. The bar itself
    /// holds no state, so building one per tab costs nothing.
    private func chrome<Screen: View>(_ screen: Screen) -> some View {
        screen
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                AngularTabBar(selection: $env.selectedTab, items: tabs)
            }
    }
}
