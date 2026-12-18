import Foundation
import Security

/// Eşleştirme bilgisini (adres ve anahtar) telefonun Anahtar Zinciri'nde saklar.
enum PairingStore {
    private static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.kokpit.mobile.pairing",
                                               kSecAttrAccount as String: "mac"] }

    static func load() -> RemotePairing? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return RemotePairing(link: String(decoding: data, as: UTF8.self))
    }

    static func save(_ pairing: RemotePairing) -> Bool {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(pairing.link.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let result = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        guard result == errSecItemNotFound else { return result == errSecSuccess }
        let request = query.merging(attributes) { _, value in value }
        return SecItemAdd(request as CFDictionary, nil) == errSecSuccess
    }

    static func clear() -> Bool {
        let result = SecItemDelete(query as CFDictionary)
        return result == errSecSuccess || result == errSecItemNotFound
    }
}
