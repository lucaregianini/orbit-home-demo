import Foundation
import LocalAuthentication
import Security

enum KeychainVault {
    private static let service = "com.alex.OrbitHome.homeassistant"
    private static let tokenAccount = "access-token"
    private static let baseURLAccount = "base-url"
    private static let profileLockPrefix = "profile-lock-"

    static func saveToken(_ token: String) throws {
        try save(token, account: tokenAccount)
    }

    static func saveBaseURL(_ baseURL: String) throws {
        try save(baseURL, account: baseURLAccount)
    }

    static func loadToken() -> String? {
        load(account: tokenAccount)
    }

    static func loadBaseURL() -> String? {
        load(account: baseURLAccount)
    }

    static func deleteToken() {
        delete(account: tokenAccount)
    }

    static func saveProfilePassword(_ password: String, for profile: HouseholdProfile) throws {
        let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProfileLockError.emptyPassword }
        try save(trimmed, account: profileLockPrefix + profile.rawValue)
    }

    static func hasProfilePassword(for profile: HouseholdProfile) -> Bool {
        load(account: profileLockPrefix + profile.rawValue) != nil
    }

    static func validateProfilePassword(_ password: String, for profile: HouseholdProfile) -> Bool {
        guard let saved = load(account: profileLockPrefix + profile.rawValue) else { return true }
        return Data(saved.utf8) == Data(password.utf8)
    }

    static func deleteProfilePassword(for profile: HouseholdProfile) {
        delete(account: profileLockPrefix + profile.rawValue)
    }

    private static func save(_ value: String, account: String) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        _ = SecItemDelete(query as CFDictionary)

        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    private static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }

        return String(data: data, encoding: .utf8)
    }

    private static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}

enum ProfileLockError: LocalizedError {
    case emptyPassword
    case biometricsUnavailable

    var errorDescription: String? {
        switch self {
        case .emptyPassword: "Enter a password first."
        case .biometricsUnavailable: "Face ID is not available on this device."
        }
    }
}

enum ProfileBiometrics {
    static var displayName: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return "Biometrics"
        }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Biometrics"
        }
    }

    static func authenticate(reason: String) async throws -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Use Password"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw ProfileLockError.biometricsUnavailable
        }

        return try await withCheckedThrowingContinuation { continuation in
            context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: reason
            ) { success, evaluationError in
                if success {
                    continuation.resume(returning: true)
                } else if let evaluationError {
                    continuation.resume(throwing: evaluationError)
                } else {
                    continuation.resume(returning: false)
                }
            }
        }
    }
}
