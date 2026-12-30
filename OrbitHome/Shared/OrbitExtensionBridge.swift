import Foundation
import Security

enum OrbitExtensionBridgeError: LocalizedError {
    case sharedKeychainUnavailable
    case missingCredentials

    var errorDescription: String? {
        switch self {
        case .sharedKeychainUnavailable:
            "Orbit Home's shared Keychain is unavailable. Open the main app once after installing this update."
        case .missingCredentials:
            "Open Orbit Home once so its Home Assistant connection can be shared with widgets."
        }
    }
}

/// Secure bridge used by the app, widgets, controls, and Live Activity intents.
/// The Home Assistant token never goes into UserDefaults or the widget timeline.
enum OrbitExtensionBridge {
    private static let service = "com.alex.OrbitHome.shared.homeassistant"
    private static let accessGroupInfoKey = "OrbitSharedKeychainAccessGroup"

    private enum Account: String {
        case token = "access-token"
        case baseURL = "base-url"
        case entityCatalog = "entity-catalog"
    }

    struct Configuration: Sendable {
        let baseURL: String
        let token: String
        let catalog: EntityCatalog
    }

    static func synchronize(baseURL: String, token: String, catalog: EntityCatalog) throws {
        try save(Data(baseURL.utf8), account: .baseURL)
        try save(Data(token.utf8), account: .token)
        try save(try JSONEncoder().encode(catalog), account: .entityCatalog)
    }

    static func saveCatalog(_ catalog: EntityCatalog) throws {
        try save(try JSONEncoder().encode(catalog), account: .entityCatalog)
    }

    static func loadConfiguration() throws -> Configuration {
        guard let baseURLData = load(account: .baseURL),
              let tokenData = load(account: .token),
              let baseURL = String(data: baseURLData, encoding: .utf8),
              let token = String(data: tokenData, encoding: .utf8),
              !baseURL.isEmpty,
              !token.isEmpty else {
            throw OrbitExtensionBridgeError.missingCredentials
        }

        let catalog = load(account: .entityCatalog)
            .flatMap { try? JSONDecoder().decode(EntityCatalog.self, from: $0) }
            ?? EntityCatalog()

        return Configuration(baseURL: baseURL, token: token, catalog: catalog)
    }

    static func deleteSharedToken() {
        guard let query = query(account: .token) else { return }
        SecItemDelete(query as CFDictionary)
    }

    private static var accessGroup: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: accessGroupInfoKey) as? String,
              !value.isEmpty,
              !value.contains("$(") else {
            return nil
        }
        return value
    }

    private static func query(account: Account) -> [String: Any]? {
        guard let accessGroup else { return nil }
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
            kSecAttrAccessGroup as String: accessGroup
        ]
    }

    private static func save(_ data: Data, account: Account) throws {
        guard let baseQuery = query(account: account) else {
            throw OrbitExtensionBridgeError.sharedKeychainUnavailable
        }

        SecItemDelete(baseQuery as CFDictionary)

        var item = baseQuery
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    private static func load(account: Account) -> Data? {
        guard var request = query(account: account) else { return nil }
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess else {
            return nil
        }
        return result as? Data
    }
}
