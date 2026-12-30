import Foundation

actor HomeAssistantSocket {
    typealias StateHandler = @Sendable (HAEntityState) -> Void
    typealias StatusHandler = @Sendable () -> Void
    typealias ErrorHandler = @Sendable (String) -> Void

    private var socketTask: URLSessionWebSocketTask?
    private var receiveLoop: Task<Void, Never>?
    private var accessToken = ""
    private var onState: StateHandler?
    private var onConnected: StatusHandler?
    private var onDisconnected: ErrorHandler?
    private var didAuthenticate = false
    private var trackedEntityIDs: Set<String> = []
    private var baseHTTPURL: URL?
    private var nextCommandID = 2
    /// One-shot commands awaiting a `result` frame. The continuation receives
    /// the JSON-encoded `result` payload so callers decode it off the actor.
    private var pendingCommands: [Int: CheckedContinuation<Data, Error>] = [:]
    private var commandTimeouts: [Int: Task<Void, Never>] = [:]

    func connect(
        baseURL: URL,
        token: String,
        trackedEntityIDs: Set<String>,
        onConnected: @escaping StatusHandler,
        onState: @escaping StateHandler,
        onDisconnected: @escaping ErrorHandler
    ) throws {
        disconnect()

        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw HomeCommandError.invalidURL
        }

        components.scheme = components.scheme == "https" ? "wss" : "ws"
        let existingPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = existingPath.isEmpty ? "/api/websocket" : "/\(existingPath)/api/websocket"

        guard let socketURL = components.url else {
            throw HomeCommandError.invalidURL
        }

        self.accessToken = token
        self.baseHTTPURL = baseURL
        self.trackedEntityIDs = trackedEntityIDs
        self.onConnected = onConnected
        self.onState = onState
        self.onDisconnected = onDisconnected
        self.didAuthenticate = false

        let task = URLSession.shared.webSocketTask(with: socketURL)
        socketTask = task
        task.resume()

        receiveLoop = Task { [weak self] in
            await self?.listen()
        }
    }

    var isAuthenticated: Bool { didAuthenticate && socketTask != nil }

    func disconnect() {
        failPendingCommands(HomeAssistantSocketError.disconnected)
        receiveLoop?.cancel()
        receiveLoop = nil
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        didAuthenticate = false
        baseHTTPURL = nil
        trackedEntityIDs.removeAll(keepingCapacity: true)
    }

    func requestCameraStreamURL(entityID: String) async throws -> URL {
        let data: Data
        do {
            data = try await sendCommand(
                ["type": "camera/stream", "entity_id": entityID, "format": "hls"],
                timeout: .seconds(10),
                timeoutError: HomeAssistantSocketError.streamTimedOut
            )
        } catch HomeAssistantSocketError.commandFailed(let message) {
            throw HomeAssistantSocketError.streamUnavailable(message)
        }

        guard let result = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? [String: Any],
              let path = result["url"] as? String,
              let baseHTTPURL,
              let url = URL(string: path, relativeTo: baseHTTPURL)?.absoluteURL else {
            throw HomeAssistantSocketError.streamUnavailable(nil)
        }
        return url
    }

    /// Recorder long-term statistics grouped by calendar month. Long-term
    /// statistics outlive the recorder's short state-history retention, so
    /// this is the only reliable source for previous months' energy totals.
    /// Returns the raw `result` JSON: `{statistic_id: [{start, end, change}]}`.
    func requestMonthlyStatistics(statisticIDs: [String], start: Date, end: Date) async throws -> Data {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return try await sendCommand(
            [
                "type": "recorder/statistics_during_period",
                "statistic_ids": statisticIDs,
                "start_time": formatter.string(from: start),
                "end_time": formatter.string(from: end),
                "period": "month",
                "types": ["change"]
            ],
            timeout: .seconds(20),
            timeoutError: HomeAssistantSocketError.commandTimedOut
        )
    }

    private func sendCommand(
        _ payload: [String: Any],
        timeout: Duration,
        timeoutError: Error
    ) async throws -> Data {
        guard didAuthenticate, socketTask != nil else {
            throw HomeAssistantSocketError.notConnected
        }

        let commandID = nextCommandID
        nextCommandID += 1
        var message = payload
        message["id"] = commandID

        return try await withCheckedThrowingContinuation { continuation in
            pendingCommands[commandID] = continuation
            commandTimeouts[commandID] = Task { [weak self] in
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                await self?.failCommand(commandID, error: timeoutError)
            }

            Task { [weak self] in
                guard let self else { return }
                do {
                    try await self.send(message)
                } catch {
                    await self.failCommand(commandID, error: error)
                }
            }
        }
    }

    private func listen() async {
        guard let socketTask else { return }

        do {
            while !Task.isCancelled {
                let message = try await socketTask.receive()
                try await handle(message)
            }
        } catch is CancellationError {
            return
        } catch {
            failPendingCommands(error)
            onDisconnected?(error.localizedDescription)
        }
    }

    private func handle(_ message: URLSessionWebSocketTask.Message) async throws {
        let data: Data
        switch message {
        case .string(let text): data = Data(text.utf8)
        case .data(let binary): data = binary
        @unknown default: return
        }

        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String else {
            return
        }

        switch type {
        case "auth_required":
            try await send(["type": "auth", "access_token": accessToken])

        case "auth_ok":
            didAuthenticate = true
            onConnected?()
            try await send([
                "id": 1,
                "type": "subscribe_events",
                "event_type": "state_changed"
            ])

        case "auth_invalid":
            onDisconnected?("Home Assistant rejected the access token.")
            socketTask?.cancel(with: .policyViolation, reason: nil)

        case "event":
            guard didAuthenticate,
                  let event = object["event"] as? [String: Any],
                  let eventData = event["data"] as? [String: Any],
                  let entityID = eventData["entity_id"] as? String,
                  trackedEntityIDs.contains(entityID),
                  let newState = eventData["new_state"],
                  !(newState is NSNull) else {
                return
            }

            let stateData = try JSONSerialization.data(withJSONObject: newState)
            let state = try JSONDecoder().decode(HAEntityState.self, from: stateData)
            onState?(state)

        case "result":
            guard let id = object["id"] as? Int,
                  let continuation = pendingCommands.removeValue(forKey: id) else {
                return
            }
            commandTimeouts.removeValue(forKey: id)?.cancel()

            guard object["success"] as? Bool == true else {
                let errorObject = object["error"] as? [String: Any]
                continuation.resume(
                    throwing: HomeAssistantSocketError.commandFailed(errorObject?["message"] as? String)
                )
                return
            }

            let result = object["result"] ?? NSNull()
            do {
                let resultData = try JSONSerialization.data(withJSONObject: result, options: .fragmentsAllowed)
                continuation.resume(returning: resultData)
            } catch {
                continuation.resume(throwing: error)
            }

        case "ping":
            if let id = object["id"] as? Int {
                try await send(["id": id, "type": "pong"])
            }

        default:
            break
        }
    }

    private func send(_ object: [String: Any]) async throws {
        guard let socketTask else { return }
        let data = try JSONSerialization.data(withJSONObject: object)
        guard let text = String(data: data, encoding: .utf8) else { return }
        try await socketTask.send(.string(text))
    }

    private func failCommand(_ id: Int, error: Error) {
        commandTimeouts.removeValue(forKey: id)?.cancel()
        pendingCommands.removeValue(forKey: id)?.resume(throwing: error)
    }

    private func failPendingCommands(_ error: Error) {
        for timeout in commandTimeouts.values { timeout.cancel() }
        commandTimeouts.removeAll()
        let continuations = pendingCommands.values
        pendingCommands.removeAll()
        for continuation in continuations {
            continuation.resume(throwing: error)
        }
    }
}

private enum HomeAssistantSocketError: LocalizedError {
    case notConnected
    case disconnected
    case streamTimedOut
    case streamUnavailable(String?)
    case commandTimedOut
    case commandFailed(String?)

    var errorDescription: String? {
        switch self {
        case .notConnected:
            "Home Assistant is still connecting."
        case .disconnected:
            "The Home Assistant connection closed."
        case .streamTimedOut:
            "Home Assistant took too long to start the camera stream."
        case .streamUnavailable(let message):
            message ?? "Home Assistant could not start the camera stream."
        case .commandTimedOut:
            "Home Assistant took too long to answer."
        case .commandFailed(let message):
            message ?? "Home Assistant rejected the request."
        }
    }
}
