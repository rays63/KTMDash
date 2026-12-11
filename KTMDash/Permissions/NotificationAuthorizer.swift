import Foundation
import UserNotifications

/// Alert-notification permission.
///
/// Not required to route, but it is how the SDK surfaces guidance while the app
/// is backgrounded — `GMSNavigator.sendsBackgroundNotifications` "determines
/// whether UILocalNotifications containing guidance information will be
/// presented when the app is in the background", and it defaults to YES.
///
/// The official sample requests exactly this, commenting: "Request authorization
/// for alert notifications which deliver guidance instructions in the background."
/// https://github.com/googlemaps-samples/ios-navigation-sdk-samples
///
/// That matters here because the phone rides locked in a pocket.
@MainActor
final class NotificationAuthorizer: ObservableObject {

    enum Status: Equatable {
        case notDetermined, granted, denied
    }

    @Published private(set) var status: Status = .notDetermined

    func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:              status = .notDetermined
        case .denied:                     status = .denied
        case .authorized, .provisional, .ephemeral:
                                          status = .granted
        @unknown default:                 status = .notDetermined
        }
    }

    func request() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { [weak self] granted, error in
            Task { @MainActor in
                self?.status = granted ? .granted : .denied
                if let error {
                    RideLog.shared.logError("notification_auth_failed", error.localizedDescription)
                } else {
                    RideLog.shared.log(.app, "notification_auth", ["granted": String(granted)])
                }
            }
        }
    }

    /// Non-blocking: guidance still works, the rider just won't see turn
    /// notifications on the lock screen.
    var explanation: String? {
        status == .denied
            ? "Notifications are off, so turn instructions won't appear on your lock screen. Guidance still runs."
            : nil
    }
}
