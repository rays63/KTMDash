//
//  Vendored from KTMNav (https://github.com/vxnu20/KTMNav), MIT licensed.
//  KTMNav's BLE folder is itself ported from Navigator Gen3 / KTM-Nav-GEN3
//  (https://github.com/Pavanayi1/KTM-Nav-GEN3), also MIT.
//
//  MIT License
//
//  Copyright (c) 2026 KTM Nav iOS contributors
//  Copyright (c) 2026 OpenDash contributors
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in all
//  copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
//  SOFTWARE.
//
//  Changes for KTMDash are marked with "KTMDash:" comments.
//
import Foundation
import CoreBluetooth

/// What the dash's centre guidance view should show. Strings are already
/// formatted for the dash slots (see `DashFormatter`).
struct DashGuidance: Equatable {
    var icon: UInt8
    var distance: String
    var road: String
    var eta: String
    var remaining: String
}

/// Owns the BLE link to the bike's BCCU: scanning, connecting, the crypto
/// handshake, and every encrypted write. iOS port of the Android app's
/// `BccuConnectionService` (core path only).
final class BikeConnection: NSObject, ObservableObject {

    enum State: Equatable {
        case bluetoothOff
        case unauthorized
        case idle
        case scanning
        case connecting
        case handshaking
        case authenticated
    }

    struct Discovered: Identifiable, Equatable {
        let id: UUID
        let name: String
        var rssi: Int
        var looksLikeBike: Bool
    }

    // MARK: Published state

    @Published private(set) var state: State = .idle
    @Published private(set) var discovered: [Discovered] = []
    /// Name the dash advertises over Bluetooth (e.g. "KTM3638").
    @Published private(set) var bikeName: String?
    /// Rider-chosen name for the saved bike (e.g. "My Duke"); nil = use the Bluetooth name.
    @Published private(set) var nickname: String? = UserDefaults.standard.string(forKey: "bikeNickname")

    /// What to call the bike everywhere in the UI.
    var displayName: String? { nickname ?? bikeName }

    func setNickname(_ name: String?) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        nickname = (trimmed?.isEmpty ?? true) ? nil : trimmed
        UserDefaults.standard.set(nickname, forKey: "bikeNickname")
    }
    @Published private(set) var lastButtons: Set<BccuProtocol.HandlebarButton> = []

    // KTMDash additions: read-only diagnostics for the Bike Data screen.
    /// Full discovered GATT table, sorted by service UUID.
    @Published private(set) var gattTable: [GattService] = []
    /// What this dash can do, derived only from what the radio reported.
    @Published private(set) var capabilities = BikeCapabilities()
    /// Bluetooth SIG Device Information strings (model, firmware, …).
    @Published private(set) var deviceInfo: [String: String] = [:]
    /// Vehicle identification number, if the base service exposes it.
    @Published private(set) var vin: String?

    @Published var leftHandTraffic: Bool = UserDefaults.standard.bool(forKey: "leftHandTraffic") {
        didSet { UserDefaults.standard.set(leftHandTraffic, forKey: "leftHandTraffic") }
    }

    var savedBikeID: UUID? {
        get { UserDefaults.standard.string(forKey: "savedBikeID").flatMap(UUID.init(uuidString:)) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "savedBikeID") }
    }

    var isAuthenticated: Bool { state == .authenticated }

    // MARK: Timing (from the reference app's field-tuned constants)

    private let handshakeTimeoutKnown: TimeInterval = 25
    private let handshakeTimeoutFirstPair: TimeInterval = 75
    private let retryCooldownFirst: TimeInterval = 15
    private let retryCooldownLater: TimeInterval = 45
    private let greetingDuration: TimeInterval = 6

    // MARK: BLE objects

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var characteristics: [CBUUID: CBCharacteristic] = [:]
    private var userWantsConnection = false

    // MARK: Session crypto

    /// KTMDash: write mode for GATT writes. The dash advertises both types on
    /// its writable characteristics; which one it actually honours is unproven.
    @Published var useWriteWithoutResponse: Bool = UserDefaults.standard.bool(forKey: "useWriteWithoutResponse") {
        didSet { UserDefaults.standard.set(useWriteWithoutResponse, forKey: "useWriteWithoutResponse") }
    }

    /// KTMDash: milliseconds to wait before answering the dash's nonce.
    @Published var authReplyDelayMs: Int = UserDefaults.standard.integer(forKey: "authReplyDelayMs") {
        didSet { UserDefaults.standard.set(authReplyDelayMs, forKey: "authReplyDelayMs") }
    }

    /// KTMDash: discover every service rather than only the two upstream asks
    /// for. Useful for the Bike Data screen, but it is extra GATT traffic
    /// during the handshake window, so it defaults to off.
    @Published var fullGattScan: Bool = UserDefaults.standard.bool(forKey: "fullGattScan") {
        didSet { UserDefaults.standard.set(fullGattScan, forKey: "fullGattScan") }
    }

    /// KTMDash: diagnostic reads deferred until after authentication.
    private var pendingDiagnosticReads: [CBCharacteristic] = []

    /// KTMDash: the first auth frame of this connection, to detect nonce repeats.
    private var firstAuthFrame: [UInt8]?
    // KTMDash: handshake-race diagnostics. Another app on this phone that also
    // subscribes to 0701 receives the same m1 and can answer it first, which
    // would leave our derivation wrong with no other outward sign.
    private var authSubscribeAt: Date?
    private var m1Count = 0
    private var tempIv: [UInt8]?
    private var tempSecret: [UInt8]?
    private var sessionKeys: [[UInt8]]?
    private var activeKey: [UInt8]?
    private var handshakeRecoveries = 0
    private var handshakeTimer: DispatchWorkItem?
    private var retryTimer: DispatchWorkItem?

    // MARK: Dash state

    private var currentGuidance: DashGuidance?
    private var sentGuidance: DashGuidance?
    private var greetingTimer: DispatchWorkItem?
    private var bannerClearTimer: DispatchWorkItem?

    // MARK: GATT op queue (one in flight, coalescing repeated writes to the same slot)

    private enum Op {
        case write(CBUUID, [UInt8], coalesce: Bool)
        case subscribe(CBUUID)
    }
    private var queue: [Op] = []
    private var opInFlight = false

    override init() {
        super.init()
        // KTMDash: the handshake experiments default to upstream behaviour.
        // A toggle left on from an earlier session silently changed how every
        // later attempt behaved, which cost real debugging time at the bike.
        if useWriteWithoutResponse {
            useWriteWithoutResponse = false
            AppLog.log("BLE", "reset write-without-response to upstream default")
        }
        central = CBCentralManager(
            delegate: self,
            queue: nil,
            options: [CBCentralManagerOptionRestoreIdentifierKey: "KTMNav.central"]
        )
    }

    // MARK: - Public API

    func startScan() {
        guard central.state == .poweredOn else { return }
        discovered.removeAll()
        if central.isScanning { central.stopScan() }
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        if peripheral == nil { state = .scanning }
        AppLog.log("BLE", "Scanning for KTM / Husqvarna dashes")

        // KTMDash: a dash that iOS has already connected - for example after
        // pairing it in Settings - stops advertising, so scanning alone can
        // never find it. Ask CoreBluetooth for already-connected peripherals
        // offering the dash's services and list those too.
        let connected = central.retrieveConnectedPeripherals(
            withServices: [BccuProtocol.mainService, BccuProtocol.rcmService, BccuProtocol.baseService])
        for p in connected {
            let name = p.name ?? "Connected dash"
            let entry = Discovered(id: p.identifier, name: name, rssi: 0, looksLikeBike: true)
            if let i = discovered.firstIndex(where: { $0.id == entry.id }) {
                discovered[i] = entry
            } else {
                discovered.append(entry)
            }
            AppLog.log("BLE", "already connected to iOS: \(name)")
        }
    }

    func stopScan() {
        if central.isScanning { central.stopScan() }
        if state == .scanning { state = .idle }
    }

    /// Pair with a dash picked from the scan list (remembered for auto-reconnect).
    func connect(to id: UUID) {
        stopScan()
        if savedBikeID != id {
            if let old = savedBikeID { KeyStore.delete(for: old) }
            savedBikeID = id
            setNickname(nil)
        }
        guard let p = central.retrievePeripherals(withIdentifiers: [id]).first else {
            AppLog.log("BLE", "!! Peripheral \(id) not known to iOS - scan again")
            return
        }
        userWantsConnection = true
        handshakeRecoveries = 0
        connect(p)
    }

    /// Re-connect to the remembered dash. iOS keeps the request pending until the bike
    /// advertises, so this also covers ignition-off / ignition-on cycles.
    func reconnectSaved() {
        guard central.state == .poweredOn, let id = savedBikeID, peripheral == nil else { return }
        guard let p = central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        userWantsConnection = true
        connect(p)
    }

    func disconnect() {
        userWantsConnection = false
        retryTimer?.cancel()
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        resetSession()
        peripheral = nil
        state = .idle
    }

    func forgetBike() {
        disconnect()
        if let id = savedBikeID { KeyStore.delete(for: id) }
        savedBikeID = nil
        bikeName = nil
        setNickname(nil)
    }

    /// Show guidance on the dash centre view (nil = navigation ended, blank it).
    func show(_ guidance: DashGuidance?) {
        currentGuidance = guidance
        guard isAuthenticated else { return }
        greetingTimer?.cancel()
        guard let g = guidance else {
            clearGuidance()
            return
        }
        let last = sentGuidance
        if last == nil { sendNavigationState(guidanceOn: true) }
        if last?.icon != g.icon { writeData(BccuProtocol.turnIcon, BccuProtocol.turnIconPayload(g.icon)) }
        if last?.distance != g.distance { writeLabel(BccuProtocol.turnDistance, g.distance, BccuProtocol.turnDistanceMax) }
        if last?.road != g.road { writeLabel(BccuProtocol.turnRoad, g.road, BccuProtocol.turnRoadMax) }
        if last?.eta != g.eta { writeLabel(BccuProtocol.eta, g.eta, BccuProtocol.etaMax) }
        if last?.remaining != g.remaining { writeLabel(BccuProtocol.remainingDistance, g.remaining, BccuProtocol.remainingDistanceMax) }
        sentGuidance = g
    }

    /// Bottom-banner message on the dash (max 16 chars, ~13 visible), auto-cleared.
    func showBanner(_ text: String, icon: BccuProtocol.NotificationIcon = .information, seconds: TimeInterval = 5) {
        guard isAuthenticated else { return }
        bannerClearTimer?.cancel()
        let clean = BccuProtocol.asciiClean(text)
        writeData(BccuProtocol.notification, BccuProtocol.notificationPayload(icon, text: clean))
        let work = DispatchWorkItem { [weak self] in
            // Clear the way BikeConnect does: keep a valid icon, visibility OFF.
            self?.writeData(BccuProtocol.notification, BccuProtocol.notificationPayload(icon, text: "", visibility: .off))
        }
        bannerClearTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Developer helper: put one raw icon + texts on the dash.
    func sendTest(icon: UInt8, distance: String, road: String) {
        guard isAuthenticated else { return }
        greetingTimer?.cancel()
        sendNavigationState(guidanceOn: true)
        writeData(BccuProtocol.turnIcon, BccuProtocol.turnIconPayload(icon))
        writeLabel(BccuProtocol.turnDistance, distance, BccuProtocol.turnDistanceMax)
        writeLabel(BccuProtocol.turnRoad, road, BccuProtocol.turnRoadMax)
        sentGuidance = nil
    }

    func clearDash() {
        guard isAuthenticated else { return }
        clearGuidance()
    }

    // KTMDash: parked-only dash test helpers. These exist so the physical
    // behaviour of the centre view can be established on the bike — which slot
    // sits where, which icon numbers the dash actually has artwork for, and
    // what the font does with non-ASCII. Nothing here runs during guidance.

    /// Drive every centre-view slot at once, so each characteristic can be
    /// matched to the area of the dash it owns.
    ///
    /// `ascii == false` sends the text unfiltered. That is the only way to find
    /// out whether the dash font can render anything beyond ASCII — our normal
    /// `writeLabel` folds non-ASCII to spaces before it ever reaches the bike,
    /// which would make a working font look broken.
    func sendSlotTest(icon: UInt8, distance: String, info: String, road: String,
                      eta: String, remaining: String, ascii: Bool = true) {
        guard isAuthenticated else { return }
        greetingTimer?.cancel()
        sendNavigationState(guidanceOn: true)
        writeData(BccuProtocol.turnIcon, BccuProtocol.turnIconPayload(icon))
        let slots: [(CBUUID, String, Int)] = [
            (BccuProtocol.turnDistance, distance, BccuProtocol.turnDistanceMax),
            (BccuProtocol.turnInfo, info, BccuProtocol.turnInfoMax),
            (BccuProtocol.turnRoad, road, BccuProtocol.turnRoadMax),
            (BccuProtocol.eta, eta, BccuProtocol.etaMax),
            (BccuProtocol.remainingDistance, remaining, BccuProtocol.remainingDistanceMax),
        ]
        for (uuid, text, max) in slots {
            if ascii {
                writeLabel(uuid, text, max)
            } else {
                AppLog.log("Dash", "raw (non-ASCII) write to \(shortCode(uuid)): \(text.unicodeScalars.count) scalars")
                writeData(uuid, BccuProtocol.labelPayload(text, maxLen: max))
            }
        }
        sentGuidance = nil
    }

    /// Show one icon with its own number and name beside it.
    func sendIconProbe(_ icon: UInt8, name: String) {
        AppLog.log("Dash", "icon probe \(icon) (\(name))")
        sendSlotTest(icon: icon, distance: "#\(icon)", info: name,
                     road: name, eta: "--:--", remaining: "0.0 km")
    }

    /// The greeting's "Hi <name>!" prefix.
    var riderName: String {
        get { UserDefaults.standard.string(forKey: "riderName") ?? "" }
        set {
            UserDefaults.standard.set(newValue, forKey: "riderName")
            objectWillChange.send()
        }
    }

    // MARK: - Connection internals

    private func connect(_ p: CBPeripheral) {
        retryTimer?.cancel()
        peripheral = p
        p.delegate = self
        bikeName = p.name ?? bikeName
        state = .connecting
        // KTMDash: a peripheral already in .connected means some other app on
        // this phone is holding the link open before we have asked for it.
        AppLog.log("BLE", "Connecting to \(p.name ?? p.identifier.uuidString) [link \(Self.stateName(p.state))]")
        central.connect(p, options: nil)
    }

    private func resetSession() {
        handshakeTimer?.cancel(); handshakeTimer = nil
        greetingTimer?.cancel(); bannerClearTimer?.cancel()
        tempIv = nil; tempSecret = nil; sessionKeys = nil; activeKey = nil
        firstAuthFrame = nil  // KTMDash
        authSubscribeAt = nil; m1Count = 0  // KTMDash
        pendingDiagnosticReads.removeAll()  // KTMDash
        characteristics.removeAll()
        queue.removeAll(); opInFlight = false
        sentGuidance = nil
    }

    private var isKnownBike: Bool {
        guard let id = peripheral?.identifier else { return false }
        return KeyStore.load(for: id) != nil
    }

    private func startHandshakeTimeout() {
        handshakeTimer?.cancel()
        let budget = isKnownBike ? handshakeTimeoutKnown : handshakeTimeoutFirstPair
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state != .authenticated, let p = self.peripheral else { return }
            self.handshakeRecoveries += 1
            let cooldown = self.handshakeRecoveries <= 1 ? self.retryCooldownFirst : self.retryCooldownLater
            AppLog.log("Auth", "Handshake didn't complete in \(Int(budget))s - dropping link, retry in \(Int(cooldown))s (attempt \(self.handshakeRecoveries))")
            self.central.cancelPeripheralConnection(p)
            self.scheduleRetry(after: cooldown)
        }
        handshakeTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + budget, execute: work)
    }

    private func scheduleRetry(after delay: TimeInterval) {
        retryTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.retryTimer = nil
            guard self.userWantsConnection, let p = self.peripheral, p.state == .disconnected else { return }
            self.connect(p)
        }
        retryTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Handshake

    /// KTMDash: hex helper for the handshake diagnostics.
    // KTMDash: readable CBPeripheralState, for the connect-time link log.
    static func stateName(_ s: CBPeripheralState) -> String {
        switch s {
        case .disconnected:  return "disconnected"
        case .connecting:    return "connecting"
        case .connected:     return "ALREADY CONNECTED"
        case .disconnecting: return "disconnecting"
        @unknown default:    return "unknown"
        }
    }

    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    private func handleAuth(_ value: [UInt8]) {
        if firstAuthFrame == nil { firstAuthFrame = value }
        // KTMDash: raw-frame diagnostics. The handshake is the one step that has
        // never run against a real dash, and the decrypted command byte alone is
        // not enough to tell a wrong key from the dash simply re-sending its
        // nonce. Hex of the frames is the only way to tell those apart.
        let sinceSub = authSubscribeAt.map { String(format: "%.0fms", Date().timeIntervalSince($0) * 1000) } ?? "?"
        AppLog.log("AuthHex", "rx \(value.count)B +\(sinceSub) \(Self.hex(value))")

        guard let iv = tempIv, let secret = tempSecret else {
            // Step 1: bike nonce m1 -> reply with our nonce m2, derive temp IV/secret.
            guard value.count >= 16 else { return }
            m1Count += 1
            AppLog.log("Auth", "Received m1 (bike nonce) #\(m1Count) at +\(sinceSub)")
            if m1Count > 1 {
                AppLog.log("Auth", "!! This is m1 number \(m1Count) - the dash restarted the handshake")
            }
            let m1 = Array(value.prefix(16))
            let m2 = BccuCrypto.randomBytes(16)
            let t = BccuCrypto.tempIvAndSecret(m1: m1, m2: m2)
            tempIv = t.iv
            tempSecret = t.secret
            AppLog.log("AuthHex", "m1 \(Self.hex(m1))")
            AppLog.log("AuthHex", "m2 \(Self.hex(m2))")
            // KTMDash: optional delay before replying. We answer m1 within a
            // millisecond, far faster than the Android app ever does; if the
            // dash is still settling its indication when the reply lands, it
            // may discard it. Configurable so it can be tried at the bike.
            if authReplyDelayMs > 0 {
                let delay = Double(authReplyDelayMs) / 1000.0
                AppLog.log("Auth", "replying m2 after \(authReplyDelayMs)ms delay")
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self, self.tempIv != nil else { return }
                    self.enqueue(.write(BccuProtocol.authReply, m2, coalesce: false))
                }
            } else {
                enqueue(.write(BccuProtocol.authReply, m2, coalesce: false))
            }
            return
        }

        // KTMDash: if the dash is simply repeating its nonce because our reply
        // never landed, the raw frame will equal the m1 we already saw. Flag that
        // explicitly rather than reporting it as an unknown command.
        if let first = firstAuthFrame, first == value {
            AppLog.log("Auth", "!! Dash re-sent the SAME frame as m1 - our m2 reply was not accepted")
        }

        guard let decrypted = try? BccuCrypto.aes(value, key: secret, iv: iv, encrypt: false), decrypted.count >= 3 else {
            AppLog.log("Auth", "!! Could not decrypt control message (\(value.count) bytes)")
            return
        }
        AppLog.log("AuthHex", "dec \(Self.hex(decrypted))")
        let cmd = decrypted[2]

        switch cmd {
        case BccuProtocol.cmdHello:
            let pool = peripheral.flatMap { KeyStore.load(for: $0.identifier) }
            if let pool, handshakeRecoveries == 0 {
                sessionKeys = pool
                AppLog.log("Auth", "HELLO from known bike - using stored key pool (silent reconnect)")
                replyControl(BccuProtocol.cmdGenerateKeys)
            } else {
                AppLog.log("Auth", "HELLO - echoing HELLO; confirm 'add device' on the dash if asked")
                replyControl(BccuProtocol.cmdHello)
            }

        case BccuProtocol.cmdGenerateKeys:
            AppLog.log("Auth", "GENERATE_KEYS - deriving session keys")
            let keys = BccuCrypto.deriveSessionKeys(
                challenge: decrypted,
                mirrored: BccuCrypto.mirrored(decrypted),
                tempIv: iv,
                tempSecret: secret
            )
            sessionKeys = keys
            if let id = peripheral?.identifier { KeyStore.save(pool: keys, for: id) }
            replyControl(BccuProtocol.cmdKeysGenerated)

        case 16...31:
            let idx = Int(cmd & 0x0F)
            guard let keys = sessionKeys, idx < keys.count else {
                AppLog.log("Auth", "!! Bike selected key \(idx) but there is no key pool")
                return
            }
            activeKey = keys[idx]
            replyControl(BccuProtocol.cmdKeyAckBase | UInt8(idx))
            if state != .authenticated { didAuthenticate(keyIndex: idx) }

        default:
            AppLog.log("Auth", "Unhandled control cmd \(cmd)")
        }
    }

    private func replyControl(_ command: UInt8) {
        guard let iv = tempIv, let secret = tempSecret,
              let enc = try? BccuCrypto.aes(BccuCrypto.controlMessage(command), key: secret, iv: iv, encrypt: true)
        else { return }
        enqueue(.write(BccuProtocol.authReply, enc, coalesce: false))
    }

    private func didAuthenticate(keyIndex: Int) {
        AppLog.log("Auth", ">>> AUTHENTICATED <<< (key index \(keyIndex))")
        handshakeTimer?.cancel(); handshakeTimer = nil
        handshakeRecoveries = 0
        state = .authenticated
        if characteristics[BccuProtocol.rcmRemoteControl] != nil { enqueue(.subscribe(BccuProtocol.rcmRemoteControl)) }

        // KTMDash: safe to gather diagnostics now that the session is up.
        let reads = pendingDiagnosticReads
        pendingDiagnosticReads.removeAll()
        if let p = peripheral, !reads.isEmpty {
            AppLog.log("BLE", "running \(reads.count) deferred diagnostic reads")
            for c in reads { p.readValue(for: c) }
        }

        if let g = currentGuidance {
            sentGuidance = nil
            show(g)
        } else {
            sendNavigationState(guidanceOn: true)
            sendGreeting()
        }
    }

    // MARK: - Dash writes

    private func sendNavigationState(guidanceOn: Bool) {
        writeData(BccuProtocol.navigationState,
                  BccuProtocol.navigationStatePayload(guidanceOn: guidanceOn, gpsIconOn: true),
                  coalesce: false)
    }

    private func sendGreeting() {
        // Text only: keep the turn icon hidden.
        writeData(BccuProtocol.turnIcon, BccuProtocol.turnIconPayload(BccuProtocol.TurnIcon.undefined.rawValue, visibility: .off))
        let name = (UserDefaults.standard.string(forKey: "riderName") ?? "").trimmingCharacters(in: .whitespaces)
        let greeting = name.isEmpty ? "Ready to Race?" : "Hi \(name)! Ready to Race?"
        AppLog.log("Dash", "Greeting: \"\(greeting)\"")
        writeLabel(BccuProtocol.turnRoad, greeting, BccuProtocol.turnRoadMax)
        writeData(BccuProtocol.turnDistance, BccuProtocol.labelPayload("", maxLen: BccuProtocol.turnDistanceMax, visibility: .off))
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.currentGuidance == nil else { return }
            self.clearGuidance()
        }
        greetingTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + greetingDuration, execute: work)
    }

    /// Blank the centre view the way the official app does: every label empty + OFF,
    /// turn icon UNDEFINED + OFF.
    private func clearGuidance() {
        AppLog.log("Dash", "Clearing centre guidance")
        writeData(BccuProtocol.turnIcon, BccuProtocol.turnIconPayload(BccuProtocol.TurnIcon.undefined.rawValue, visibility: .off))
        for (uuid, max) in [(BccuProtocol.turnDistance, BccuProtocol.turnDistanceMax),
                            (BccuProtocol.turnInfo, BccuProtocol.turnInfoMax),
                            (BccuProtocol.turnRoad, BccuProtocol.turnRoadMax),
                            (BccuProtocol.eta, BccuProtocol.etaMax),
                            (BccuProtocol.remainingDistance, BccuProtocol.remainingDistanceMax)] {
            // KTMDash: a single space, not "". Confirmed on the bike: every
            // write of an empty payload returned `write ok` and the dash kept
            // showing the previous text, so "Clear the dash" did nothing. The
            // same fact is noted in writeLabel below; this path never had it.
            writeData(uuid, BccuProtocol.labelPayload(" ", maxLen: max, visibility: .off))
        }
        sentGuidance = nil
    }

    private func writeLabel(_ uuid: CBUUID, _ text: String, _ maxLen: Int) {
        // A truly empty string doesn't blank a slot on the dash - a single space does.
        var clean = BccuProtocol.asciiClean(text)
        if clean.isEmpty { clean = " " }
        writeData(uuid, BccuProtocol.labelPayload(clean, maxLen: maxLen))
    }

    private func writeData(_ uuid: CBUUID, _ payload: [UInt8], coalesce: Bool = true) {
        guard let key = activeKey, let iv = tempIv,
              let enc = try? BccuCrypto.encryptData(payload, key: key, iv: iv) else { return }
        enqueue(.write(uuid, enc, coalesce: coalesce))
    }

    // MARK: - GATT queue

    private func enqueue(_ op: Op) {
        if case let .write(uuid, data, true) = op,
           let i = queue.firstIndex(where: { if case let .write(u, _, true) = $0 { return u == uuid } else { return false } }) {
            queue[i] = .write(uuid, data, coalesce: true) // newer value replaces the stale one
        } else {
            queue.append(op)
        }
        pump()
    }

    private func pump() {
        guard !opInFlight, !queue.isEmpty, let p = peripheral, p.state == .connected else { return }
        let op = queue.removeFirst()
        switch op {
        case let .write(uuid, data, _):
            guard let c = characteristics[uuid] else {
                AppLog.log("BLE", "!! Characteristic \(uuid) missing, write skipped")
                pump(); return
            }
            // KTMDash: honour the characteristic's own capability. The auth reply
            // goes to 0702, which advertises both write types; preferring
            // without-response matches what the dash appears to expect and, if
            // the dash never acknowledges, avoids stalling the queue forever.
            // KTMDash: the auth reply always goes with-response, matching the
            // Android reference app (WRITE_TYPE_DEFAULT) regardless of the
            // toggle. The toggle stays available for the data-plane writes.
            let forceWithResponse = (uuid == BccuProtocol.authReply)
            if !forceWithResponse, useWriteWithoutResponse, c.properties.contains(.writeWithoutResponse) {
                AppLog.log("BLE", "write \(shortCode(uuid)) \(data.count)B (no response)")
                p.writeValue(Data(data), for: c, type: .withoutResponse)
                // No completion callback is delivered for this write type.
                DispatchQueue.main.async { [weak self] in self?.opFinished() }
            } else {
                AppLog.log("BLE", "write \(shortCode(uuid)) \(data.count)B (with response)")
                opInFlight = true
                p.writeValue(Data(data), for: c, type: .withResponse)
            }
        case let .subscribe(uuid):
            guard let c = characteristics[uuid] else {
                AppLog.log("BLE", "!! Characteristic \(uuid) missing, cannot subscribe")
                pump(); return
            }
            opInFlight = true
            p.setNotifyValue(true, for: c)
        }
    }

    private func opFinished() {
        opInFlight = false
        pump()
    }

    // MARK: - KTMDash: read-only discovery

    /// Standard Bluetooth SIG Device Information service and its string fields.
    private static let deviceInfoService = CBUUID(string: "180A")
    private static let deviceInfoFields: [CBUUID] = [
        CBUUID(string: "2A24"), // model number
        CBUUID(string: "2A25"), // serial number
        CBUUID(string: "2A26"), // firmware revision
        CBUUID(string: "2A27"), // hardware revision
        CBUUID(string: "2A28"), // software revision
        CBUUID(string: "2A29"), // manufacturer
    ]

    private func shortCode(_ uuid: CBUUID) -> String {
        let full = uuid.uuidString.uppercased()
        let parts = full.split(separator: "-")
        if parts.count == 5, let short = parts.dropFirst().first { return String(short) }
        return full
    }

    private func recordCapabilities(from services: [CBService], peripheral: CBPeripheral) {
        var caps = BikeCapabilities()
        caps.advertisedName = peripheral.name
        for s in services {
            switch shortCode(s.uuid) {
            case "0700": caps.hasLegacyNav = true
            case "0600": caps.hasPrpcTelemetry = true
            case "0100": caps.hasRemoteControl = true
            case "0000": caps.hasBaseService = true
            case "0200": caps.hasMystery0200 = true
            case "0300": caps.hasMystery0300 = true
            case "180A": caps.hasDeviceInfo = true
            default: break
            }
        }
        capabilities = caps
        gattTable = services.map { GattService(uuid: $0.uuid, characteristics: []) }
            .sorted { shortCode($0.uuid) < shortCode($1.uuid) }
        AppLog.log("BLE", "Capabilities: \(caps.generationLabel)")
    }

    private func recordCharacteristics(of service: CBService, peripheral: CBPeripheral) {
        let chars = (service.characteristics ?? []).map {
            GattCharacteristic(uuid: $0.uuid, properties: $0.properties)
        }
        if let i = gattTable.firstIndex(where: { $0.uuid == service.uuid }) {
            gattTable[i].characteristics = chars.sorted { shortCode($0.uuid) < shortCode($1.uuid) }
        } else {
            gattTable.append(GattService(uuid: service.uuid, characteristics: chars))
        }

        AppLog.log("BLE", "\(shortCode(service.uuid)): " +
                   chars.map { "\(shortCode($0.uuid))[\($0.propertyList)]" }.joined(separator: " "))

        // KTMDash: queue the diagnostic reads, do NOT issue them yet.
        //
        // The Android reference app reads nothing before the handshake: it goes
        // discover -> MTU -> subscribe to 0701 -> auth. Issuing reads in that
        // window is a deviation we introduced, and it is the kind of thing a
        // dash can object to. They now run only once authenticated.
        for c in service.characteristics ?? [] where c.properties.contains(.read) {
            if (service.uuid == Self.deviceInfoService && Self.deviceInfoFields.contains(c.uuid))
                || c.uuid == BccuProtocol.baseVin {
                pendingDiagnosticReads.append(c)
            }
        }
    }

    /// Handles plaintext reads from Device Information and the base service.
    /// Returns true when the value was consumed here.
    private func handleDiagnosticRead(_ characteristic: CBCharacteristic) -> Bool {
        guard let data = characteristic.value else { return false }

        if Self.deviceInfoFields.contains(characteristic.uuid) {
            let text = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "(not text)"
            let label = BikeGattNames.name(for: characteristic.uuid) ?? shortCode(characteristic.uuid)
            deviceInfo[label] = text
            AppLog.log("BLE", "\(label): \(text)")
            return true
        }

        if characteristic.uuid == BccuProtocol.baseVin {
            let text = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // The VIN may be plaintext or session-encrypted depending on firmware.
            if let text, !text.isEmpty, text.allSatisfy({ $0.isLetter || $0.isNumber }) {
                vin = text
                AppLog.log("BLE", "VIN read (\(text.count) chars)")
            } else {
                AppLog.log("BLE", "VIN characteristic returned \(data.count) non-text bytes")
            }
            return true
        }

        return false
    }

    private func handleRcm(_ value: [UInt8]) {
        guard let key = activeKey, let iv = tempIv,
              let plain = try? BccuCrypto.decryptData(value, key: key, iv: iv) else { return }
        let rcm = BccuProtocol.parseRcm(plain)
        lastButtons = rcm.pressed
    }
}

// MARK: - CBCentralManagerDelegate

extension BikeConnection: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if state == .bluetoothOff || state == .unauthorized { state = .idle }
            if let p = peripheral, p.state != .disconnected, state != .authenticated {
                // Restored after a background relaunch mid-session: the session keys are
                // gone, so drop the link and let a fresh connect redo the handshake.
                central.cancelPeripheralConnection(p)
            } else {
                reconnectSaved()
            }
        case .unauthorized:
            state = .unauthorized
        default:
            resetSession()
            peripheral = nil
            state = .bluetoothOff
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        // App relaunched in the background by iOS for a pending BLE event.
        if let restored = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first,
           restored.identifier == savedBikeID {
            peripheral = restored
            restored.delegate = self
            userWantsConnection = true
            AppLog.log("BLE", "Restored peripheral from background relaunch")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        guard let name, !name.isEmpty else { return }
        let lower = name.lowercased()
        let bike = lower.contains("ktm") || lower.contains("hqv") || lower.contains("husqvarna")
            || peripheral.identifier == savedBikeID
        let entry = Discovered(id: peripheral.identifier, name: name, rssi: RSSI.intValue, looksLikeBike: bike)
        if let i = discovered.firstIndex(where: { $0.id == entry.id }) {
            discovered[i] = entry
        } else {
            discovered.append(entry)
        }
        discovered.sort { ($0.looksLikeBike ? 1 : 0, $0.rssi) > ($1.looksLikeBike ? 1 : 0, $1.rssi) }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        // KTMDash: clear any session state carried over from a previous link
        // before touching this one. The upstream code only reset on disconnect,
        // which is not enough: connecting to a peripheral iOS already holds
        // open (the retrieveConnectedPeripherals path) produces a didConnect
        // with no preceding didDisconnect. Stale tempIv/tempSecret then make
        // the dash's fresh nonce decrypt as if it were an encrypted command,
        // and the handshake can never start.
        resetSession()

        AppLog.log("BLE", "Connected - discovering services")
        state = .handshaking
        bikeName = peripheral.name ?? bikeName
        startHandshakeTimeout()
        // KTMDash: default to exactly what upstream KTMNav asks for. Widening
        // this to discoverServices(nil) is a behavioural change against a dash
        // that is known to work with the narrow list, so the full GATT dump is
        // opt-in rather than the default.
        if fullGattScan {
            AppLog.log("BLE", "discovering ALL services (full GATT scan enabled)")
            peripheral.discoverServices(nil)
        } else {
            peripheral.discoverServices([BccuProtocol.mainService, BccuProtocol.rcmService])
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        AppLog.log("BLE", "!! Failed to connect: \(error?.localizedDescription ?? "unknown")")
        resetSession()
        state = .connecting
        scheduleRetry(after: 3)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        AppLog.log("BLE", "Disconnected \(error.map { "(\($0.localizedDescription))" } ?? "")")
        if state == .authenticated { handshakeRecoveries = 0 }
        resetSession()
        guard userWantsConnection, peripheral.identifier == savedBikeID else {
            state = .idle
            return
        }
        state = .connecting
        // If a handshake-timeout retry is already scheduled, let its cooldown run.
        if retryTimer == nil || retryTimer?.isCancelled == true {
            // Pending connect: iOS links up the moment the dash advertises again.
            central.connect(peripheral, options: nil)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BikeConnection: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let services = peripheral.services ?? []
        AppLog.log("BLE", "Services: \(services.map { $0.uuid.uuidString }.joined(separator: ", "))")

        // KTMDash: record what this dash exposes before deciding anything, so the
        // Bike Data screen can report an unsupported dash instead of the old
        // behaviour of bailing silently and leaving the rider on "handshaking".
        recordCapabilities(from: services, peripheral: peripheral)

        if !services.contains(where: { $0.uuid == BccuProtocol.mainService }) {
            AppLog.log("BLE", "!! Navigation service (0700) not found - unsupported dash, or the nav feature isn't active")
        }
        // Discover characteristics on every service regardless: the GATT dump is
        // the whole point of the read-only Bike Data screen.
        for s in services { peripheral.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] { characteristics[c.uuid] = c }

        // KTMDash: record the table, and read the standard Device Information
        // strings plus the VIN. Reads only — nothing is written here.
        recordCharacteristics(of: service, peripheral: peripheral)

        if service.uuid == BccuProtocol.mainService {
            AppLog.log("BLE", "Max write length: \(peripheral.maximumWriteValueLength(for: .withResponse)) bytes")
            // Subscribing to AUTH_REQUEST starts the handshake (bike sends m1).
            // On first use iOS shows its pairing prompt and the dash asks to "add device".
            authSubscribeAt = Date()  // KTMDash
            enqueue(.subscribe(BccuProtocol.authRequest))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            AppLog.log("BLE", "!! Subscribe \(characteristic.uuid) failed: \(error.localizedDescription)")
        } else {
            AppLog.log("BLE", "Subscribed to \(characteristic.uuid)")
        }
        opFinished()
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        // KTMDash: log success as well as failure. A write that never completes
        // stalls the one-in-flight queue, and a write that completes but is
        // ignored by the dash looks identical from the outside without this.
        if let error {
            AppLog.log("BLE", "!! Write \(shortCode(characteristic.uuid)) failed: \(error.localizedDescription)")
        } else {
            AppLog.log("BLE", "write ok \(shortCode(characteristic.uuid))")
        }
        opFinished()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        let bytes = [UInt8](data)
        switch characteristic.uuid {
        case BccuProtocol.authRequest: handleAuth(bytes)
        case BccuProtocol.rcmRemoteControl: handleRcm(bytes)
        // KTMDash: plaintext diagnostic reads (Device Information, VIN).
        default: _ = handleDiagnosticRead(characteristic)
        }
    }
}
