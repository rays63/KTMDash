import Foundation
import UIKit

/// Append-only JSONL ride log.
///
/// Phase 1's main purpose: prove empirically whether the nav-info feed keeps its
/// cadence while the phone is locked in a pocket. Every record is timestamped
/// and carries `appState`, so a gap in the feed is visible as a time delta and
/// can be attributed to backgrounding.
///
/// Writes happen on a serial queue and are flushed per line, so a crash or a
/// forced termination mid-ride still leaves a readable log.
final class RideLog {

    static let shared = RideLog()

    // MARK: Record

    enum Category: String, Codable, CaseIterable {
        case feed      // didUpdateNavInfo
        case nav       // route set, guidance on/off, arrival
        case app       // foreground / background / terminate
        case gps       // location authorisation and accuracy
        case ble       // Phase 2
        case error
    }

    struct Entry: Codable, Identifiable {
        var id: UUID = UUID()
        let t: Date
        let category: Category
        let event: String
        /// Free-form details. Never put secrets in here.
        let detail: [String: String]?
        /// "active", "inactive" or "background" at the moment of writing.
        let appState: String
        /// Present on feed records only.
        let turn: TurnUpdate?
    }

    // MARK: State

    private let queue = DispatchQueue(label: "np.com.maharjanraymond.ktmdash.ridelog", qos: .utility)
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    private var handle: FileHandle?
    private(set) var fileURL: URL?

    /// Most recent entries, for the in-app viewer. Capped so a long ride
    /// cannot grow memory without bound — the file on disk keeps everything.
    @MainActor private(set) var recent: [Entry] = []
    private static let recentCap = 500

    private init() {}

    // MARK: Session lifecycle

    /// Starts a new log file. Safe to call repeatedly; each call opens a new file.
    func startSession(reason: String) {
        queue.async { [self] in
            closeFile()

            let stamp = Self.fileStamp.string(from: Date())
            let dir = Self.directory
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("ride-\(stamp).jsonl")

            FileManager.default.createFile(atPath: url.path, contents: nil)
            handle = try? FileHandle(forWritingTo: url)
            fileURL = url
        }
        log(.app, "session_start", ["reason": reason,
                                    "navSDK": ServicesBootstrap.result.isReady ? ServicesBootstrap.navSDKVersion : "n/a",
                                    "device": UIDevice.current.systemVersion])
    }

    func endSession(reason: String) {
        log(.app, "session_end", ["reason": reason])
        queue.async { [self] in closeFile() }
    }

    private func closeFile() {
        try? handle?.close()
        handle = nil
    }

    // MARK: Writing

    /// Forces buffered bytes out to disk. Cheap, and worth calling whenever the
    /// app is about to lose the foreground.
    func flush() {
        queue.async { [self] in
            try? handle?.synchronize()
        }
    }

    func log(_ category: Category, _ event: String, _ detail: [String: String]? = nil) {
        write(category: category, event: event, detail: detail, turn: nil)
    }

    func logFeed(_ turn: TurnUpdate) {
        write(category: .feed, event: "nav_info", detail: nil, turn: turn)
    }

    func logError(_ event: String, _ message: String) {
        write(category: .error, event: event, detail: ["message": message], turn: nil)
    }

    private func write(category: Category, event: String, detail: [String: String]?, turn: TurnUpdate?) {
        let entry = Entry(t: Date(), category: category, event: event,
                          detail: detail, appState: Self.appState.current, turn: turn)

        #if DEBUG
        // Mirror to stdout so a tethered debug session can watch the BLE
        // handshake live, instead of waiting for a log export after the fact.
        // Feed records are skipped: they would drown the console.
        if category != .feed {
            let bits = (detail?.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" } ?? []).joined(separator: " ")
            print("[KTMDash] \(Format.logTime(entry.t)) \(category.rawValue) \(event) \(bits)")
        }
        #endif

        queue.async { [self] in
            guard let data = try? encoder.encode(entry) else { return }
            handle?.write(data)
            handle?.write(Data("\n".utf8))
        }

        Task { @MainActor in
            recent.append(entry)
            if recent.count > Self.recentCap { recent.removeFirst(recent.count - Self.recentCap) }
        }
    }

    /// Tracks foreground/background without touching `UIApplication` off the main
    /// thread. Reading it from the logger must never block: `RideLog.log` can be
    /// called from any queue, and a `DispatchQueue.main.sync` here would risk a
    /// deadlock during a ride.
    final class AppStateTracker: @unchecked Sendable {
        private let lock = NSLock()
        private var value = "active"

        var current: String {
            lock.lock(); defer { lock.unlock() }
            return value
        }

        init() {
            let center = NotificationCenter.default
            observe(center, UIApplication.didBecomeActiveNotification, "active")
            observe(center, UIApplication.willResignActiveNotification, "inactive")
            observe(center, UIApplication.didEnterBackgroundNotification, "background")
            observe(center, UIApplication.willEnterForegroundNotification, "inactive")
        }

        private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ state: String) {
            center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.value = state
                self.lock.unlock()
            }
        }
    }

    static let appState = AppStateTracker()

    // MARK: Files

    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RideLogs", isDirectory: true)
    }

    /// Newest first.
    static func allLogs() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls
            .filter { $0.pathExtension == "jsonl" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
    }

    private static let fileStamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
}
