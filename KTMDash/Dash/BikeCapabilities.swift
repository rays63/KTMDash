import CoreBluetooth
import Foundation

/// A single discovered characteristic, for the read-only GATT dump.
struct GattCharacteristic: Identifiable, Equatable {
    let uuid: CBUUID
    let properties: CBCharacteristicProperties

    var id: String { uuid.uuidString }

    /// Compact property string, e.g. "R W N".
    var propertyList: String {
        var parts: [String] = []
        if properties.contains(.read) { parts.append("R") }
        if properties.contains(.write) { parts.append("W") }
        if properties.contains(.writeWithoutResponse) { parts.append("w") }
        if properties.contains(.notify) { parts.append("N") }
        if properties.contains(.indicate) { parts.append("I") }
        if properties.contains(.broadcast) { parts.append("B") }
        if parts.isEmpty { parts.append("—") }
        return parts.joined(separator: " ")
    }

    /// Friendly name where the UUID is known, otherwise nil.
    var knownName: String? { BikeGattNames.name(for: uuid) }
}

/// A discovered service plus its characteristics.
struct GattService: Identifiable, Equatable {
    let uuid: CBUUID
    var characteristics: [GattCharacteristic]

    var id: String { uuid.uuidString }
    var knownName: String? { BikeGattNames.name(for: uuid) }
}

/// What this particular dash can actually do.
///
/// Built purely from the discovered GATT table — it never guesses beyond what
/// the radio reports. Absent services simply become `false`.
///
/// The distinction that matters: the BCCU family has two transports. The legacy
/// per-characteristic ETBT nav service (0700), which is the byte-confirmed
/// guidance path, and the modern protobuf/PRPC service (0600), which carries
/// telemetry. Different model-years expose different subsets.
struct BikeCapabilities: Equatable {
    var advertisedName: String?

    /// Legacy ETBT nav service 0700 — the guidance write path.
    var hasLegacyNav = false
    /// PRPC service 0600 — the telemetry channel.
    var hasPrpcTelemetry = false
    /// Handlebar remote control 0100.
    var hasRemoteControl = false
    /// Base service 0000 — VIN and firmware info.
    var hasBaseService = false
    /// Standard Bluetooth SIG Device Information 0x180A.
    var hasDeviceInfo = false
    /// Undocumented services seen on some dashes; unexplored.
    var hasMystery0200 = false
    var hasMystery0300 = false

    /// Guidance only works over the byte-confirmed legacy path.
    var supportsGuidance: Bool { hasLegacyNav }

    /// Conservative label: describe what is seen rather than invent a name.
    var generationLabel: String {
        switch (hasLegacyNav, hasPrpcTelemetry) {
        case (true, true):   return "BCCU dash (Gen 3-class, nav + PRPC)"
        case (true, false):  return "BCCU dash (legacy nav only)"
        case (false, true):  return "BCCU dash (PRPC only — guidance unconfirmed)"
        case (false, false): return "Unrecognised dash"
        }
    }

    /// Plain summary for the Bike Data screen.
    var telemetryVerdict: String {
        hasPrpcTelemetry
            ? "PRPC service present. The 64-signal schema is known, but no one has got a dash to actually stream it yet — the writes are rejected."
            : "No PRPC service (0600) on this dash, so the documented telemetry channel is not available at all."
    }
}

/// Friendly names for the UUIDs we know about.
enum BikeGattNames {

    private static let table: [String: String] = [
        "0000": "Base (VIN / firmware)",
        "0002": "VIN",
        "0100": "Remote control (handlebar)",
        "0103": "Handlebar buttons",
        "0200": "Undocumented 0200",
        "0300": "Undocumented 0300",
        "0600": "PRPC (telemetry)",
        "0601": "PRPC request",
        "0602": "PRPC response",
        "0603": "PRPC notification",
        "0700": "Navigation (ETBT)",
        "0701": "Auth request",
        "0702": "Auth reply",
        "0703": "Navigation state",
        "0704": "Turn icon",
        "0705": "Turn distance",
        "0706": "Turn info",
        "0707": "Turn road",
        "0708": "ETA",
        "0709": "Remaining distance",
        "070A": "Notification banner",
        "070B": "TBT nav request",
        "070C": "TBT nav response",
        // Bluetooth SIG standard.
        "180A": "Device Information",
        "2A24": "Model number",
        "2A25": "Serial number",
        "2A26": "Firmware revision",
        "2A27": "Hardware revision",
        "2A28": "Software revision",
        "2A29": "Manufacturer",
        "180F": "Battery",
        "2A19": "Battery level",
    ]

    static func name(for uuid: CBUUID) -> String? {
        let full = uuid.uuidString.uppercased()
        // Vendor UUIDs look like 71CED1AC-0700-44F5-9454-806FF70B3E02.
        if full.count == 36 {
            let parts = full.split(separator: "-")
            if parts.count == 5, let short = parts.dropFirst().first {
                return table[String(short)]
            }
        }
        return table[full]
    }
}
