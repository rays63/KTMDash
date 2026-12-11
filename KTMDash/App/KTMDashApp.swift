import SwiftUI

@main
struct KTMDashApp: App {

    @StateObject private var settings = AppSettings()

    init() {
        ServicesBootstrap.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}
