import CoreLocation
import Foundation

/// A single routing step, provider-neutral once parsed.
struct RouteStep: Equatable {
    /// OSRM maneuver `type`, e.g. "turn", "roundabout", "arrive".
    var maneuverType: String
    /// OSRM `modifier`, e.g. "left", "slight right". Absent on depart/arrive.
    var modifier: String?
    /// Road name for this step.
    var name: String
    /// Roundabout exit number, or -1 when not a roundabout.
    var exit: Int
    /// "left" or "right"; Nepal is left.
    var drivingSide: String?
    /// Metres and seconds for this step.
    var distanceMeters: Double
    var durationSeconds: Double
    /// Where the maneuver happens.
    var location: CLLocationCoordinate2D
    /// Decoded geometry for this step, used for off-route detection.
    var polyline: [CLLocationCoordinate2D]

    static func == (a: RouteStep, b: RouteStep) -> Bool {
        a.maneuverType == b.maneuverType && a.modifier == b.modifier
            && a.name == b.name && a.exit == b.exit
            && a.distanceMeters == b.distanceMeters
    }

    /// Human instruction, built locally. OSRM does not return prose.
    var instruction: String {
        let road = name.isEmpty ? "" : " onto \(name)"
        switch maneuverType {
        case "depart":   return name.isEmpty ? "Start" : "Head along \(name)"
        case "arrive":   return "Arrive at your destination"
        case "roundabout", "rotary":
            return exit > 0 ? "At the roundabout, take exit \(exit)\(road)" : "Enter the roundabout"
        case "exit roundabout", "exit rotary":
            return "Leave the roundabout\(road)"
        case "merge":    return "Merge\(road)"
        case "fork":     return "Keep \(modifier ?? "straight")\(road)"
        case "on ramp":  return "Take the ramp\(road)"
        case "off ramp": return "Take the exit\(road)"
        case "end of road": return "At the end of the road, turn \(modifier ?? "")\(road)"
        case "continue", "new name": return name.isEmpty ? "Continue" : "Continue on \(name)"
        default:
            guard let modifier, modifier != "straight" else {
                return name.isEmpty ? "Continue" : "Continue on \(name)"
            }
            return "Turn \(modifier)\(road)"
        }
    }
}

struct Route: Equatable {
    var steps: [RouteStep]
    var polyline: [CLLocationCoordinate2D]
    var distanceMeters: Double
    var durationSeconds: Double

    /// CLLocationCoordinate2D is not Equatable, and comparing every point would
    /// be wasteful anyway: the shape is identified well enough by its length,
    /// its step list and its endpoints.
    static func == (a: Route, b: Route) -> Bool {
        a.distanceMeters == b.distanceMeters
            && a.durationSeconds == b.durationSeconds
            && a.steps == b.steps
            && a.polyline.count == b.polyline.count
            && a.polyline.first?.latitude == b.polyline.first?.latitude
            && a.polyline.last?.latitude == b.polyline.last?.latitude
    }
}

/// OSRM routing, used when the OpenStreetMap provider is selected.
///
/// OSRM is stateless: it returns one static route and nothing else. It has no
/// session, no guidance and no re-routing — the demo server's API exposes only
/// `route`, `nearest`, `table`, `match`, `trip` and `tile`. Everything live
/// (step advancement, off-route detection, re-requesting) is done on the phone
/// by `OSMGuidanceEngine`.
///
/// https://project-osrm.org/docs/v5.24.0/api/
/// The FOSSGIS demo server asks for "reasonable, non-commercial use" and
/// "Do not exceed 1 request per second", which a single rider satisfies.
/// https://github.com/Project-OSRM/osrm-backend/wiki/Demo-server
enum OSRMClient {

    enum RouteError: LocalizedError {
        case noRoute
        case network(String)
        case decoding

        var errorDescription: String? {
            switch self {
            case .noRoute:  return "OSRM could not find a road route to that place."
            case .network(let m): return "Routing failed: \(m)"
            case .decoding: return "Routing response could not be read."
            }
        }
    }

    private static let base = "https://router.project-osrm.org/route/v1/driving/"
    private static let userAgent = "KTMDash/0.1 (personal motorcycle nav)"

    static func route(from: CLLocationCoordinate2D,
                      to: CLLocationCoordinate2D) async throws -> Route {
        let coords = String(format: "%.6f,%.6f;%.6f,%.6f",
                            from.longitude, from.latitude, to.longitude, to.latitude)
        var components = URLComponents(string: base + coords)!
        components.queryItems = [
            .init(name: "overview", value: "full"),
            .init(name: "geometries", value: "polyline6"),
            .init(name: "steps", value: "true"),
            .init(name: "annotations", value: "false"),
        ]

        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 25
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data
        do {
            let (d, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw RouteError.network("HTTP \(http.statusCode)")
            }
            data = d
        } catch let e as RouteError {
            throw e
        } catch {
            throw RouteError.network(error.localizedDescription)
        }

        guard let payload = try? JSONDecoder().decode(Response.self, from: data) else {
            throw RouteError.decoding
        }
        guard payload.code == "Ok", let first = payload.routes.first else {
            throw RouteError.noRoute
        }

        var steps: [RouteStep] = []
        for leg in first.legs {
            for s in leg.steps {
                steps.append(RouteStep(
                    maneuverType: s.maneuver.type,
                    modifier: s.maneuver.modifier,
                    name: s.name ?? "",
                    exit: s.maneuver.exit ?? -1,
                    drivingSide: s.driving_side,
                    distanceMeters: s.distance,
                    durationSeconds: s.duration,
                    location: CLLocationCoordinate2D(latitude: s.maneuver.location[1],
                                                     longitude: s.maneuver.location[0]),
                    polyline: Polyline.decode(s.geometry ?? "", precision: 1e6)
                ))
            }
        }
        guard !steps.isEmpty else { throw RouteError.noRoute }

        return Route(steps: steps,
                     polyline: Polyline.decode(first.geometry, precision: 1e6),
                     distanceMeters: first.distance,
                     durationSeconds: first.duration)
    }

    // MARK: Wire format

    private struct Response: Decodable {
        let code: String
        let routes: [R]
        struct R: Decodable {
            let distance: Double
            let duration: Double
            let geometry: String
            let legs: [Leg]
        }
        struct Leg: Decodable { let steps: [Step] }
        struct Step: Decodable {
            let distance: Double
            let duration: Double
            let name: String?
            let geometry: String?
            let driving_side: String?
            let maneuver: Maneuver
        }
        struct Maneuver: Decodable {
            let type: String
            let modifier: String?
            let exit: Int?
            let location: [Double]
        }
    }
}

/// Google's encoded-polyline format, which OSRM also uses.
/// `polyline6` multiplies by 1e6 instead of 1e5.
enum Polyline {
    static func decode(_ encoded: String, precision: Double) -> [CLLocationCoordinate2D] {
        guard !encoded.isEmpty else { return [] }
        var out: [CLLocationCoordinate2D] = []
        var index = encoded.startIndex
        var lat = 0, lng = 0

        while index < encoded.endIndex {
            guard let dLat = nextValue(encoded, &index) else { break }
            lat += dLat
            guard let dLng = nextValue(encoded, &index) else { break }
            lng += dLng
            out.append(CLLocationCoordinate2D(latitude: Double(lat) / precision,
                                              longitude: Double(lng) / precision))
        }
        return out
    }

    private static func nextValue(_ s: String, _ i: inout String.Index) -> Int? {
        var result = 0, shift = 0
        while i < s.endIndex {
            let byte = Int(s[i].asciiValue ?? 0) - 63
            i = s.index(after: i)
            result |= (byte & 0x1F) << shift
            shift += 5
            if byte < 0x20 {
                return (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
            }
        }
        return nil
    }
}
