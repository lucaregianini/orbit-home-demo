import Foundation
import Security
import WatchConnectivity

enum WatchConfigurationVault {
    private static let service = "com.alex.OrbitHome.watch.homeassistant"
    private static let account = "configuration"

    static func save(_ configuration: OrbitWatchConfiguration) throws {
        let data = try JSONEncoder().encode(configuration)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var item = baseQuery
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func load() -> OrbitWatchConfiguration? {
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
        return try? JSONDecoder().decode(OrbitWatchConfiguration.self, from: data)
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

final class WatchConnectivityService: NSObject, WCSessionDelegate, @unchecked Sendable {
    var onConfiguration: ((OrbitWatchConfiguration?) -> Void)?

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func requestConfiguration() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        if !session.receivedApplicationContext.isEmpty {
            accept(session.receivedApplicationContext)
        }
        guard session.isReachable else { return }

        session.sendMessage(
            ["requestConfiguration": true],
            replyHandler: { [weak self] reply in self?.accept(reply) },
            errorHandler: nil
        )
    }

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: (any Error)?
    ) {
        guard activationState == .activated, error == nil else { return }
        requestConfiguration()
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        accept(applicationContext)
    }

    private func accept(_ context: [String: Any]) {
        if context["clearConfiguration"] as? Bool == true {
            WatchConfigurationVault.clear()
            onConfiguration?(nil)
            return
        }
        guard let data = context["configuration"] as? Data,
              let configuration = try? JSONDecoder().decode(OrbitWatchConfiguration.self, from: data) else {
            return
        }
        try? WatchConfigurationVault.save(configuration)
        onConfiguration?(configuration)
    }
}
