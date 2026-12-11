import Foundation
import GoogleNavigation

/// The Navigation SDK's terms-and-conditions gate.
///
/// This is not optional and not cosmetic: until the terms are accepted,
/// `GMSNavigationServices.createNavigationSession()` returns nil — the docs say
/// that is "the only reason nil will be returned from this method".
///
/// https://developers.google.com/maps/documentation/navigation/ios-sdk/reference/objc/Classes/GMSNavigationServices
@MainActor
final class TermsGate: ObservableObject {

    enum State: Equatable {
        case unknown
        case accepted
        case declined
    }

    @Published private(set) var state: State = .unknown

    /// Shown in the dialog. Google requires the name of the company releasing
    /// the app — this is a personal build, so it carries the rider's name.
    private let companyName = "KTMDash"

    init() {
        refresh()
    }

    func refresh() {
        // The SDK asserts if queried before it has been given an API key.
        guard ServicesBootstrap.result.isReady else {
            state = .unknown
            return
        }
        state = GMSNavigationServices.areTermsAndConditionsAccepted() ? .accepted : .unknown
    }

    /// Shows the modal dialog if the terms have not been accepted yet.
    /// If they already have, the callback fires immediately with `true` and no
    /// dialog appears.
    func presentIfNeeded(completion: ((Bool) -> Void)? = nil) {
        guard ServicesBootstrap.result.isReady else {
            // Without a valid API key the SDK cannot present anything.
            RideLog.shared.logError("terms_blocked", "SDK not initialised")
            completion?(false)
            return
        }

        let options = GMSNavigationTermsAndConditionsOptions(companyName: companyName)

        GMSNavigationServices.showTermsAndConditionsDialogIfNeeded(with: options) { [weak self] accepted in
            Task { @MainActor in
                self?.state = accepted ? .accepted : .declined
                RideLog.shared.log(.nav, "terms_response", ["accepted": String(accepted)])
                completion?(accepted)
            }
        }
    }

    var explanation: String? {
        switch state {
        case .accepted: return nil
        case .unknown:  return "Google's navigation terms must be accepted before routing can start."
        case .declined: return "You declined Google's navigation terms, so routing cannot start. Tap to review them again."
        }
    }
}
