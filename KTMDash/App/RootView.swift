import SwiftUI

/// Three tabs: Navigate, Bike, Settings.
///
/// Search used to be its own tab, which made choosing a destination a two-tab
/// job: search here, then go there to press START. It is now a sheet over the
/// Navigate screen that starts the ride on selection.
///
/// The ride log moved under Settings. It is how a problem gets diagnosed, not
/// something to reach for mid-ride, so it does not deserve a tab.
struct RootView: View {

    @EnvironmentObject private var env: AppEnvironment

    var body: some View {
        TabView(selection: $env.selectedTab) {
            RideScreen()
                .tabItem { Label("Navigate", systemImage: "location.north.circle.fill") }
                .tag(AppEnvironment.Tab.ride)

            BikeDataScreen()
                .tabItem { Label("Bike", systemImage: "bicycle") }
                .tag(AppEnvironment.Tab.bike)

            SettingsScreen()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppEnvironment.Tab.settings)
        }
        .tint(Theme.accent)
    }
}
