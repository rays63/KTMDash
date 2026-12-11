import SwiftUI

@main
struct KTMDashApp: App {

    @StateObject private var settings: AppSettings
    @StateObject private var env: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase

    init() {
        ServicesBootstrap.start()
        let settings = AppSettings()
        _settings = StateObject(wrappedValue: settings)
        _env = StateObject(wrappedValue: AppEnvironment(settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(env)
                .environmentObject(settings)
                .environmentObject(env.bike)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
        // Foreground/background transitions are logged so a feed gap in the ride
        // log can be attributed to the app being backgrounded or the screen locked.
        .onChange(of: scenePhase) { _, phase in
            RideLog.shared.log(.app, "scene_phase", ["phase": String(describing: phase)])
        }
    }
}
