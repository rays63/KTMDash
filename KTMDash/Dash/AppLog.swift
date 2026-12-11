import Foundation

/// Shim so the vendored KTMNav BLE files can stay byte-identical to upstream.
///
/// KTMNav logs through its own `AppLog`; KTMDash routes those lines into the
/// JSONL ride log under the `ble` category instead, so BLE events share one
/// timeline with the navigation feed.
enum AppLog {
    static func log(_ tag: String, _ message: String) {
        RideLog.shared.log(.ble, tag.lowercased(), ["msg": message])
    }
}
