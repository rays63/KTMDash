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
import Security

/// Persists the 16-key session pool per bike in the Keychain, so a known dash
/// can reconnect silently (reply GENERATE_KEYS to HELLO) without the
/// "add device" prompt every ignition cycle - same idea as the Android app.
enum KeyStore {
    private static let service = "KTMNav.keypool"

    static func save(pool: [[UInt8]], for bike: UUID) {
        let data = Data(pool.flatMap { $0 })
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: bike.uuidString,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(for bike: UUID) -> [[UInt8]]? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: bike.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data, data.count == 16 * 16 else { return nil }
        let bytes = [UInt8](data)
        return (0..<16).map { Array(bytes[($0 * 16)..<($0 * 16 + 16)]) }
    }

    static func delete(for bike: UUID) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: bike.uuidString,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
