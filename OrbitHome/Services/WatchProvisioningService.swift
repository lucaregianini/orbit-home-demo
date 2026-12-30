import Foundation
import WatchConnectivity

/// Sends Orbit Home's existing Home Assistant configuration to the paired watch.
/// WatchConnectivity protects the transfer between paired Apple devices; the
/// receiving app stores the payload in its own device-only Keychain.
final class WatchProvisioningService: NSObject, WCSessionDelegate, @unchecked Sendable {
    static let shared = WatchProvisioningService()

    private let lock = NSLock()
    private var pendingContext: [String: Any] = [:]

    private override init() {
        super.init()
    }

    func start() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func provision(
        baseURL: String,
        token: String,
        catalog: EntityCatalog,
        profile: HouseholdProfile
    ) {
        let payload = OrbitWatchConfiguration(
            baseURL: baseURL,
            token: token,
            catalog: catalog,
            profile: profile
        )
        guard let data = try? JSONEncoder().encode(payload) else { return }
        setContext(["configuration": data, "revision": 1])
    }

    func clear() {
        setContext(["clearConfiguration": true, "revision": 1])
    }

    private func setContext(_ context: [String: Any]) {
        lock.lock()
        pendingContext = context
        lock.unlock()
        pushContextIfPossible()
    }

    private func pushContextIfPossible() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }

        lock.lock()
        let context = pendingContext
        lock.unlock()
        guard !context.isEmpty else { return }
        try? session.updateApplicationContext(context)
    }

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: (any Error)?
    ) {
        guard activationState == .activated, error == nil else { return }
        pushContextIfPossible()
    }

    func sessionDidBecomeInactive(_ session: WCSession) { }

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard message["requestConfiguration"] as? Bool == true else {
            replyHandler([:])
            return
        }

        lock.lock()
        let context = pendingContext
        lock.unlock()
        replyHandler(context)
    }
}
