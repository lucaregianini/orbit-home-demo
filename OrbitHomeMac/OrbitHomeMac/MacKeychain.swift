import Foundation
import Security

/// Home Assistant URL + token for the Mac app, kept in the login Keychain.
/// Separate service name from the iPhone app; nothing is logged or written to disk.
enum MacKeychain {
    private static let service = "com.example.OrbitHome.mac.homeassistant"
    private static let tokenAccount = "access-token"
    private static let baseURLAccount = "base-url"

    static func loadConnection() -> (baseURL: String, token: String)? {
        guard let url = load(account: baseURLAccount), let token = load(account: tokenAccount) else {
            return nil
        }
        return (url, token)
    }

    static func saveConnection(baseURL: String, token: String) throws {
        try save(baseURL, account: baseURLAccount)
        try save(token, account: tokenAccount)
    }

    static func deleteConnection() {
        delete(account: baseURLAccount)
        delete(account: tokenAccount)
    }

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private static func save(_ value: String, account: String) throws {
        let query = baseQuery(account: account)
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [
                NSLocalizedDescriptionKey: "Could not save to the Keychain (\(status))."
            ])
        }
    }

    private static func load(account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func delete(account: String) {
        SecItemDelete(baseQuery(account: account) as CFDictionary)
    }
}
