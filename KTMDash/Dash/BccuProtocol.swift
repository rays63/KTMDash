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

/// GATT layout and wire formats for the Gen-3 KTM / Husqvarna dash (BCCU).
/// Ported byte-for-byte from the Android reference app
/// (github.com/Pavanayi1/KTM-Nav-GEN3, `ble/BccuProtocol.kt`).
enum BccuProtocol {

    private static func uuid(_ suffix: String) -> CBUUID {
        CBUUID(string: "71CED1AC-\(suffix)-44F5-9454-806FF70B3E02")
    }

    // MARK: Services / characteristics

    static let mainService = uuid("0700")
    static let authRequest = uuid("0701")      // bike -> phone (indicate)
    static let authReply = uuid("0702")        // phone -> bike (write)
    static let navigationState = uuid("0703")
    static let turnIcon = uuid("0704")
    static let turnDistance = uuid("0705")
    static let turnInfo = uuid("0706")
    static let turnRoad = uuid("0707")
    static let eta = uuid("0708")
    static let remainingDistance = uuid("0709")
    static let notification = uuid("070A")
    static let tbtNavRequest = uuid("070B")
    static let tbtNavResponse = uuid("070C")

    static let rcmService = uuid("0100")
    static let rcmRemoteControl = uuid("0103")

    static let prpcService = uuid("0600")
    static let baseService = uuid("0000")
    // KTMDash: VIN characteristic, from the Android reference app's BASE_VIN.
    static let baseVin = uuid("0002")

    // KTMDash: PRPC telemetry channel, from the Android reference app. Declared
    // for discovery and reporting only - KTMDash never writes to these.
    // Telemetry streaming is unsolved: the dash rejects the configure writes.
    static let prpcRequest = uuid("0601")
    static let prpcResponse = uuid("0602")
    static let prpcNotification = uuid("0603")

    // MARK: Handshake command codes (byte[2] of a decrypted control message)

    static let cmdHello: UInt8 = 0
    static let cmdGenerateKeys: UInt8 = 1
    static let cmdKeysGenerated: UInt8 = 2
    static let cmdKeyAckBase: UInt8 = 16   // 16 | keyIndex (0-15)

    // MARK: Enums

    enum TurnIcon: UInt8, CaseIterable {
        case unknown = 0, undefined = 1, goStraight = 2, uturnRight = 3, uturnLeft = 4
        case keepRight = 5, lightRight = 6, quiteRight = 7, heavyRight = 8, keepMiddle = 9
        case keepLeft = 10, lightLeft = 11, quiteLeft = 12, heavyLeft = 13
        case enterHighwayRightLane = 14, enterHighwayLeftLane = 15
        case leaveHighwayRightLane = 16, leaveHighwayLeftLane = 17
        case highwayKeepRight = 18, highwayKeepLeft = 19
        case start = 20, end = 21, ferry = 22, passStation = 23, headTo = 24, changeLine = 25
        // Roundabout sectors 1...16, right-hand traffic = 26...41, left-hand traffic = 42...57.
        // Represented by raw values; use `roundabout(exit:leftHandTraffic:)`.

        static func roundabout(exit: Int, leftHandTraffic: Bool) -> UInt8 {
            let idx = UInt8(min(max(exit, 1), 16))
            return (leftHandTraffic ? 41 : 25) + idx
        }
    }

    enum NotificationIcon: UInt8 {
        case unknown = 0, rerouting = 1, waypoint = 2, targetReached = 3
        case gpsLost = 4, warning = 5, information = 6, speed = 7
    }

    /// NOT a boolean - values from the official app's `Visibility.binary()`.
    enum Visibility: UInt8 {
        case off = 1, half = 2, full = 3
    }

    enum HandlebarButton: Int, CaseIterable {
        case set = 0, back = 1, down = 2, up = 3
    }

    // MARK: Slot widths (characters) from the official app's label classes

    static let turnDistanceMax = 8
    static let turnInfoMax = 16
    static let turnRoadMax = 32
    static let etaMax = 8
    static let remainingDistanceMax = 8
    static let notificationMax = 16

    // MARK: Payload builders (plaintext - encrypt with BccuCrypto.encryptData before writing)

    /// [visibility][icon]
    static func turnIconPayload(_ icon: UInt8, visibility: Visibility = .full) -> [UInt8] {
        [visibility.rawValue, icon]
    }

    /// [visibility][icon][UTF-8 text, max 16 chars]
    static func notificationPayload(_ icon: NotificationIcon, text: String, visibility: Visibility = .full) -> [UInt8] {
        let t = String(text.prefix(notificationMax))
        return [visibility.rawValue, icon.rawValue] + Array(t.utf8)
    }

    /// [bit0 = guidanceOn | bit1 = gpsIconOn][volume 0-100, 255 = unset]
    static func navigationStatePayload(guidanceOn: Bool, gpsIconOn: Bool, volume: UInt8 = 255) -> [UInt8] {
        let flags: UInt8 = (guidanceOn ? 1 : 0) | ((gpsIconOn ? 1 : 0) << 1)
        return [flags, volume]
    }

    /// Shared [visibility][UTF-8 text] shape for 0705/0706/0707/0708/0709.
    static func labelPayload(_ text: String, maxLen: Int, visibility: Visibility = .full) -> [UInt8] {
        [visibility.rawValue] + Array(elipse(text, maxLen).utf8)
    }

    /// Official-app truncation: fits -> unchanged, else cut to maxLen-3 and append "...".
    ///
    /// KTMDash: the slot limits are a byte budget on the wire, not a character
    /// count. The official app only ever sends Latin text, where the two are the
    /// same, so it can get away with counting characters. We cannot: a Kathmandu
    /// road name in Devanagari is three UTF-8 bytes per character, and counting
    /// characters produced a 64-byte frame for a 32-byte slot. The dash rejected
    /// those writes outright with "The value's length is invalid".
    static func elipse(_ text: String, _ maxLen: Int) -> String {
        if text.count <= maxLen && text.utf8.count <= maxLen { return text }
        if maxLen <= 3 { return String(text.prefix(maxLen)) }
        // Trim by characters until the UTF-8 length fits too, so a multi-byte
        // character is never cut in half.
        var out = String(text.prefix(maxLen - 3))
        while out.utf8.count > maxLen - 3, !out.isEmpty { out.removeLast() }
        return out + "..."
    }

    /// Render text in something the dash can actually draw.
    ///
    /// KTMDash: the dash font has no Devanagari glyphs. Confirmed on Ray's Duke
    /// 200 on 12 Dec 2026 - the road slot (0707) accepted a 64-byte Devanagari
    /// write and returned `write ok`, and the dash displayed nothing. So a road
    /// name has to be romanised before it is sent, not merely filtered: the old
    /// behaviour mapped every non-ASCII scalar to a space, which turned
    /// "लाजिम्पाट सडक" into an empty slot.
    ///
    /// ICU's Any-Latin transform handles Devanagari, and stripping the
    /// diacritics it emits leaves plain ASCII: लाजिम्पाट सडक -> "lajimpata sadaka".
    /// Foundation only, no new dependency.
    static func asciiClean(_ s: String) -> String {
        var text = s
        var romanised = false
        if text.unicodeScalars.contains(where: { $0.value > 127 }) {
            if let latin = text.applyingTransform(.toLatin, reverse: false) {
                text = latin
                romanised = true
            }
        }
        if romanised { text = expandDigraphs(text) }
        let folded = text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
        let mapped = String(folded.unicodeScalars.map { (32...126).contains($0.value) ? Character($0) : " " })
        let words = mapped.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard romanised else { return words.joined(separator: " ") }
        return words.map { titleCased(dropFinalSchwa($0)) }.joined(separator: " ")
    }

    /// Nepali and Hindi drop the inherent "a" at the end of a word; ICU's
    /// transliteration keeps it. Without this, ठमेल reaches the dash as
    /// "thamela" rather than "Thamel" and कान्तिपथ as "kantipatha".
    ///
    /// Only the final schwa is handled. Word-internal schwa deletion needs real
    /// linguistic rules, so महाराजगञ्ज still comes out "Maharajaganj" rather than
    /// the signposted "Maharajgunj" - readable, not authentic. Applied only to
    /// text we romanised ourselves, so genuine English names are left alone.
    private static func dropFinalSchwa(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("a") else { return word }
        let withoutA = String(word.dropLast())
        // Keep the "a" when it follows a vowel: dropping it there would damage
        // a real diphthong rather than remove an inherent vowel.
        guard let last = withoutA.last, !"aeiou".contains(last) else { return word }
        return withoutA
    }

    /// Two ICU letters whose sound is a digraph in English. Stripping their
    /// diacritics instead loses the sound: रिङ रोड becomes "Rin Rod" rather than
    /// "Ring Rod", and Ring Road is the road Ray will see most often.
    ///
    /// Deliberately only these. The obvious next candidate, n-tilde for ञ, is
    /// wrong in the conjunct that actually occurs: महाराजगञ्ज is "…ganj", not
    /// "…ganyj", so mapping it would make a common name worse.
    private static func expandDigraphs(_ s: String) -> String {
        var out = s
        for (from, to) in [("\u{1E45}", "ng"), ("\u{1E44}", "Ng"),
                           ("\u{015B}", "sh"), ("\u{015A}", "Sh"),
                           ("\u{1E63}", "sh"), ("\u{1E62}", "Sh")] {
            out = out.replacingOccurrences(of: from, with: to)
        }
        return out
    }

    private static func titleCased(_ word: String) -> String {
        guard let first = word.first else { return word }
        return String(first).uppercased() + word.dropFirst()
    }

    /// Decrypted+unframed RCM payload: byte16 == 0xFF -> active, byte17 = pressed bitmask.
    static func parseRcm(_ v: [UInt8]) -> (active: Bool, pressed: Set<HandlebarButton>) {
        let active = v.count > 16 && v[16] == 0xFF
        let mask = v.count > 17 ? Int(v[17]) : 0
        let pressed = Set(HandlebarButton.allCases.filter { (mask >> $0.rawValue) & 1 == 1 })
        return (active, pressed)
    }
}
