import SwiftUI

@main
struct KTMDashApp: App {

    @StateObject private var settings: AppSettings
    @StateObject private var env: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase

    init() {
        ServicesBootstrap.start()
        // One log file per app launch. This must not wait for navigation to
        // start: BLE and dash diagnostics are logged too, and a session that
        // never opened a file would keep everything in memory only and lose it
        // when the app is killed.
        RideLog.shared.startSession(reason: "app_launch")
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
            // Flush to disk whenever we leave the foreground, so an iOS kill
            // while the phone is pocketed cannot cost us the tail of the log.
            if phase != .active { RideLog.shared.flush() }
        }
    }
}
