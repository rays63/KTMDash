import Foundation

/// Headline specifications for the rider's bike.
///
/// Figures are from KTM's own pages, read 13 Dec 2026. Two of them are not
/// clean, and the card says so rather than presenting a tidy number KTM itself
/// does not agree on:
///
/// - Torque: KTM India gives 19.3 Nm @ 8000 rpm; KTM International gives
///   19.5 Nm with no rpm. The India figure is used, being the market Ray's bike
///   was sold into, and it is the one with an rpm attached.
/// - Weight: KTM India's FAQ says 159 kg without saying what it measures.
///   KTM International lists 140 kg as "Weight (without fuel)". The 19 kg gap
///   is roughly a full tank plus fluids, so the India number is almost
///   certainly kerb — but "almost certainly" is not stated by either page, so
///   the card labels it as KTM India gives it and claims nothing more.
///
/// Sources:
/// https://www.ktm.com/en-in/models/naked-bike/ktm-200-duke.html
/// https://www.ktm.com/en-int/models/naked-bike/2026-ktm-200-duke/technical-specifications.html
struct BikeProfile {

    let modelName: String
    let engine: String
    let power: String
    let torque: String
    let weight: String
    let tank: String
    let seatHeight: String

    /// Ray's bike.
    static let duke200 = BikeProfile(
        modelName: "KTM 200 Duke",
        engine: "199.5 cc",
        power: "25 PS",
        torque: "19.3 Nm",
        weight: "159 kg",
        tank: "13.5 L",
        seatHeight: "815 mm"
    )

    /// The four shown on the card, in the order they read best.
    var headline: [(String, String)] {
        [("ENGINE", engine), ("POWER", power), ("TORQUE", torque), ("WEIGHT", weight)]
    }
}
