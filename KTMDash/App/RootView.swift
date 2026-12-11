import SwiftUI

/// Four flat tabs. Nothing is more than one tap deep, which matters most for
/// the Log tab while Phase 1 is being debugged.
struct RootView: View {

    @EnvironmentObject private var env: AppEnvironment

    var body: some View {
        TabView(selection: $env.selectedTab) {
            RideScreen()
                .tabItem { Label("Ride", systemImage: "location.north.circle.fill") }
                .tag(AppEnvironment.Tab.ride)

            SearchScreen()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(AppEnvironment.Tab.search)

            BikeDataScreen()
                .tabItem { Label("Bike", systemImage: "bicycle") }
                .tag(AppEnvironment.Tab.bike)

            LogScreen()
                .tabItem { Label("Log", systemImage: "list.bullet.rectangle") }
                .tag(AppEnvironment.Tab.log)

            SettingsScreen()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppEnvironment.Tab.settings)
        }
        .tint(Theme.accent)
    }
}
