import CoreLocation
import Foundation

/// Turn-by-turn guidance computed on the phone, for the OpenStreetMap provider.
///
/// OSRM returns one static route and nothing else: no session, no guidance, no
/// re-routing. Everything live is done here — snapping to the route, advancing
/// steps, detecting that the rider has left the route, and asking for a new
/// one. The output is the same `TurnUpdate` the Google path publishes, so the
/// debug panel, the ride log and the Phase 2 dash bridge do not care which
/// provider is running.
@MainActor
final class OSMGuidanceEngine: ObservableObject {

    enum Phase: Equatable {
        case idle
        case routing
        case guiding
        case rerouting
        case arrived
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var turn: TurnUpdate = .idle()
    @Published private(set) var route: Route?
    @Published private(set) var stepIndex: Int = 0

    /// Feed health, mirroring what the Google path reports.
    @Published private(set) var feedCount = 0
    @Published private(set) var lastFeedAt: Date?
    @Published private(set) var longestGapSec: Double = 0

    private var destination: CLLocationCoordinate2D?
    private var destinationLabel: String = ""
    private var previousFeedAt: Date?
    private var offRouteFixes = 0
    private var rerouteTask: Task<Void, Never>?
    private var lastRerouteAt: Date = .distantPast

    private let settings: AppSettings

    // MARK: Tuning
    //
    // Kathmandu-specific: lanes are narrow and GPS multipath near buildings is
    // common, so the off-route threshold is deliberately generous and requires
    // several consecutive bad fixes before triggering a re-route.
    private let offRouteMeters: CLLocationDistance = 45
    private let offRouteFixesNeeded = 4
    private let advanceMeters: CLLocationDistance = 25
    private let arrivalMeters: CLLocationDistance = 35
    private let minimumRerouteInterval: TimeInterval = 12

    init(settings: AppSettings) {
        self.settings = settings
    }

    var isGuiding: Bool { phase == .guiding || phase == .rerouting }

    // MARK: Lifecycle

    func start(to destination: CLLocationCoordinate2D, label: String, from origin: CLLocationCoordinate2D?) {
        self.destination = destination
        self.destinationLabel = label
        resetFeedStats()
        phase = .routing
        RideLog.shared.log(.nav, "osrm_route_request", ["label": label])

        guard let origin else {
            phase = .failed("No GPS fix yet, so a route cannot be requested.")
            return
        }
        requestRoute(from: origin, isReroute: false)
    }

    func stop() {
        rerouteTask?.cancel()
        rerouteTask = nil
        route = nil
        destination = nil
        stepIndex = 0
        turn = .idle()
        phase = .idle
        RideLog.shared.log(.nav, "osm_guidance_stopped")
        RideLog.shared.flush()
    }

    private func requestRoute(from origin: CLLocationCoordinate2D, isReroute: Bool) {
        guard let destination else { return }
        rerouteTask?.cancel()
        lastRerouteAt = Date()
        rerouteTask = Task { [weak self] in
            guard let self else { return }
            do {
                let r = try await OSRMClient.route(from: origin, to: destination)
                guard !Task.isCancelled else { return }
                self.route = r
                self.stepIndex = 0
                self.offRouteFixes = 0
                self.phase = .guiding
                // Publish the first turn straight away. Waiting for the next GPS
                // fix left the screen showing a drawn route with an empty turn
                // panel and a misleading "STOPPED" badge, which is exactly the
                // moment the rider is looking at it.
                self.publish(stepIndex: 0, from: origin, at: Date(), route: r)
                RideLog.shared.log(.nav, isReroute ? "osrm_rerouted" : "osrm_route_ok", [
                    "steps": String(r.steps.count),
                    "km": String(format: "%.2f", r.distanceMeters / 1000),
                ])
            } catch {
                guard !Task.isCancelled else { return }
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.phase = .failed(message)
                RideLog.shared.logError("osrm_failed", message)
            }
        }
    }

    // MARK: Location

    /// Drives everything. Call for each GPS fix while guiding.
    func update(location: CLLocation) {
        guard let route, isGuiding else { return }
        let here = location.coordinate
        let now = Date()

        // Arrival: measured against the final maneuver, not the raw destination,
        // so a destination set back from the road still completes.
        if let last = route.steps.last,
           Geo.distance(here, last.location) < arrivalMeters {
            phase = .arrived
            publish(stepIndex: route.steps.count - 1, from: here, at: now, route: route)
            RideLog.shared.log(.nav, "osm_arrived", ["label": destinationLabel])
            RideLog.shared.flush()
            return
        }

        // Advance past any maneuvers already passed.
        var index = stepIndex
        while index < route.steps.count - 1,
              Geo.distance(here, route.steps[index].location) < advanceMeters {
            index += 1
        }
        if index != stepIndex {
            stepIndex = index
            RideLog.shared.log(.nav, "osm_step_advance", ["step": String(index)])
        }

        // Off-route detection against the whole route geometry.
        let deviation = Geo.distanceToPolyline(here, route.polyline)
        if deviation > offRouteMeters {
            offRouteFixes += 1
            if offRouteFixes >= offRouteFixesNeeded,
               now.timeIntervalSince(lastRerouteAt) > minimumRerouteInterval {
                offRouteFixes = 0
                phase = .rerouting
                RideLog.shared.log(.nav, "osm_off_route", [
                    "deviation_m": String(Int(deviation)),
                ])
                requestRoute(from: here, isReroute: true)
            }
        } else {
            offRouteFixes = 0
            if phase == .rerouting { phase = .guiding }
        }

        publish(stepIndex: stepIndex, from: here, at: now, route: route)
    }

    // MARK: Publishing

    private func publish(stepIndex index: Int, from here: CLLocationCoordinate2D,
                         at now: Date, route: Route) {
        guard route.steps.indices.contains(index) else { return }
        let step = route.steps[index]

        let toStep = Geo.distance(here, step.location)
        // Remaining distance: what is left of this step plus every later step.
        let laterSteps = route.steps.dropFirst(index + 1)
        let remaining = toStep + laterSteps.reduce(0) { $0 + $1.distanceMeters }
        let remainingTime = laterSteps.reduce(step.durationSeconds) { $0 + $1.durationSeconds }

        let raw = OSRMManeuverMapper.maneuverRaw(type: step.maneuverType,
                                                 modifier: step.modifier,
                                                 leftHandTraffic: settings.leftHandTraffic)

        var update = TurnUpdate.idle(at: now)
        update.state = (phase == .rerouting) ? .rerouting : .enroute
        update.maneuverRaw = raw
        update.maneuverName = ManeuverName.name(for: raw)
        update.roadName = step.name
        update.simpleRoadName = step.name
        update.instruction = step.instruction
        update.roundaboutExit = OSRMManeuverMapper.isRoundabout(type: step.maneuverType) ? step.exit : -1
        update.drivingSide = (step.drivingSide == "left") ? .left
            : (step.drivingSide == "right") ? .right : .none
        update.stepNumber = index
        update.distanceToStepMeters = toStep
        update.timeToStepSec = step.durationSeconds
        update.remainingMeters = remaining
        update.remainingSec = remainingTime
        update.routeChanged = (phase == .rerouting)

        turn = update
        recordFeedTiming(at: now)
        RideLog.shared.logFeed(update)
    }

    private func resetFeedStats() {
        feedCount = 0
        lastFeedAt = nil
        previousFeedAt = nil
        longestGapSec = 0
    }

    private func recordFeedTiming(at now: Date) {
        if let previous = previousFeedAt {
            longestGapSec = max(longestGapSec, now.timeIntervalSince(previous))
        }
        previousFeedAt = now
        lastFeedAt = now
        feedCount += 1
    }

    func secondsSinceLastFeed(now: Date = .now) -> Double? {
        lastFeedAt.map { now.timeIntervalSince($0) }
    }
}

/// Small geodesic helpers. Distances are short enough that an equirectangular
/// approximation is accurate to well under a metre, and it avoids the cost of
/// building a CLLocation for every comparison.
enum Geo {

    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        let earth = 6_371_000.0
        let lat = (a.latitude + b.latitude) / 2 * .pi / 180
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180 * cos(lat)
        return earth * (dLat * dLat + dLon * dLon).squareRoot()
    }

    /// Shortest distance from a point to a polyline, measured against segments
    /// rather than vertices so a long straight stretch does not read as a
    /// deviation.
    static func distanceToPolyline(_ p: CLLocationCoordinate2D,
                                   _ line: [CLLocationCoordinate2D]) -> CLLocationDistance {
        guard line.count > 1 else {
            return line.first.map { distance(p, $0) } ?? .greatestFiniteMagnitude
        }
        var best = CLLocationDistance.greatestFiniteMagnitude
        for i in 0..<(line.count - 1) {
            best = min(best, distanceToSegment(p, line[i], line[i + 1]))
            if best < 1 { break }
        }
        return best
    }

    static func distanceToSegment(_ p: CLLocationCoordinate2D,
                                  _ a: CLLocationCoordinate2D,
                                  _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        // Project into local metres before doing the segment maths.
        let latScale = cos(p.latitude * .pi / 180)
        let px = p.longitude * latScale, py = p.latitude
        let ax = a.longitude * latScale, ay = a.latitude
        let bx = b.longitude * latScale, by = b.latitude

        let dx = bx - ax, dy = by - ay
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return distance(p, a) }

        var t = ((px - ax) * dx + (py - ay) * dy) / lengthSquared
        t = max(0, min(1, t))
        let closest = CLLocationCoordinate2D(latitude: ay + t * dy,
                                             longitude: (ax + t * dx) / latScale)
        return distance(p, closest)
    }
}
