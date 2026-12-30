import Foundation

struct HomeAssistantAPI: Sendable {
    let baseURL: URL
    let token: String

    init(baseURL: String, token: String) throws {
        let normalizedURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        guard let url = URL(string: normalizedURL),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil else {
            throw HomeCommandError.invalidURL
        }

        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else {
            throw HomeCommandError.missingCredentials
        }

        self.baseURL = url
        self.token = cleanToken
    }

    func fetchStates() async throws -> [HAEntityState] {
        let request = try makeRequest(path: "api/states", method: "GET")
        let data = try await perform(request)
        return try JSONDecoder().decode([HAEntityState].self, from: data)
    }

    func fetchState(entityID: String) async throws -> HAEntityState {
        let request = try makeRequest(path: "api/states/\(entityID)", method: "GET")
        let data = try await perform(request)
        return try JSONDecoder().decode(HAEntityState.self, from: data)
    }

    func callService(
        domain: String,
        service: String,
        data serviceData: [String: JSONValue]
    ) async throws -> [HAEntityState] {
        let request = try makeRequest(
            path: "api/services/\(domain)/\(service)",
            method: "POST",
            body: serviceData
        )
        let data = try await perform(request)

        guard !data.isEmpty else { return [] }
        return (try? JSONDecoder().decode([HAEntityState].self, from: data)) ?? []
    }

    /// Creates or replaces a script in HA's `scripts.yaml` through the config
    /// API (admin token required). HA reloads scripts on save, so the new
    /// `script.<objectID>` can be started right after this returns.
    func saveScriptConfig(objectID: String, config: [String: JSONValue]) async throws {
        let request = try makeRequest(
            path: "api/config/script/config/\(objectID)",
            method: "POST",
            body: config
        )
        _ = try await perform(request)
    }

    func deleteScriptConfig(objectID: String) async throws {
        let request = try makeRequest(path: "api/config/script/config/\(objectID)", method: "DELETE")
        _ = try await perform(request)
    }

    func fetchAuthenticatedData(pathOrURL: String) async throws -> Data {
        let trimmed = pathOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw HomeCommandError.unexpectedResponse }

        let url: URL
        if let absolute = URL(string: trimmed), absolute.scheme != nil {
            url = absolute
        } else {
            guard let relative = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL else {
                throw HomeCommandError.invalidURL
            }
            url = relative
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await perform(request)
    }

    func fetchHistory(
        entityIDs: [String],
        start: Date,
        end: Date
    ) async throws -> [String: [HAHistoryState]] {
        let uniqueIDs = Array(Set(entityIDs.filter { !$0.isEmpty })).sorted()
        guard !uniqueIDs.isEmpty else { return [:] }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let path = "api/history/period/\(formatter.string(from: start))"
        let url = try URLComponents.orbitURL(
            baseURL: baseURL,
            path: path,
            queryItems: [
                URLQueryItem(name: "filter_entity_id", value: uniqueIDs.joined(separator: ",")),
                URLQueryItem(name: "end_time", value: formatter.string(from: end)),
                URLQueryItem(name: "minimal_response", value: nil),
                URLQueryItem(name: "no_attributes", value: nil),
                URLQueryItem(name: "significant_changes_only", value: nil)
            ]
        )

        let data = try await perform(makeAuthorizedGETRequest(url: url))
        let series = try JSONDecoder().decode([[HAHistoryState]].self, from: data)
        var result: [String: [HAHistoryState]] = [:]

        for rawSeries in series {
            guard let entityID = rawSeries.compactMap(\.entityID).first else { continue }
            result[entityID] = rawSeries.map { point in
                HAHistoryState(
                    entityID: point.entityID ?? entityID,
                    state: point.state,
                    lastChanged: point.lastChanged,
                    lastUpdated: point.lastUpdated
                )
            }
        }
        return result
    }

    func fetchLogbook(start: Date, end: Date) async throws -> [HALogbookEntry] {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let path = "api/logbook/\(formatter.string(from: start))"
        let url = try URLComponents.orbitURL(
            baseURL: baseURL,
            path: path,
            queryItems: [URLQueryItem(name: "end_time", value: formatter.string(from: end))]
        )
        let data = try await perform(makeAuthorizedGETRequest(url: url))
        return try JSONDecoder().decode([HALogbookEntry].self, from: data)
    }

    private func makeRequest(
        path: String,
        method: String,
        body: [String: JSONValue]? = nil
    ) throws -> URLRequest {
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let body {
            request.httpBody = try JSONEncoder().encode(body)
        }

        return request
    }

    private func makeAuthorizedGETRequest(url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Remote access through Nabu Casa terminates TLS on the HA host itself,
    /// so a brief relay or network hiccup surfaces as a TLS handshake failure
    /// ("An SSL error has occurred…") rather than a clean timeout. Those and
    /// similar transient transport errors are retried with a short backoff.
    /// Requests that may already have reached HA (a POST whose connection was
    /// lost mid-flight) are not retried, so a service call never runs twice.
    private func perform(_ request: URLRequest) async throws -> Data {
        let isIdempotent = (request.httpMethod ?? "GET") == "GET"
        let backoff: [Duration] = [.milliseconds(700), .milliseconds(1_800)]
        var attempt = 0

        while true {
            do {
                return try await performOnce(request)
            } catch let error as URLError
                where attempt < backoff.count
                && HomeAssistantAPI.isTransient(error, idempotent: isIdempotent) {
                try await Task.sleep(for: backoff[attempt])
                attempt += 1
            } catch let error as URLError {
                throw HomeAssistantAPI.describe(error)
            }
        }
    }

    private func performOnce(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw HomeCommandError.unexpectedResponse
        }

        if httpResponse.statusCode == 401 {
            throw HomeCommandError.authenticationFailed
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown server response"
            throw HomeCommandError.server(statusCode: httpResponse.statusCode, message: message)
        }

        return data
    }

    /// Errors raised before the request could reach HA are always safe to
    /// retry; mid-flight losses only for reads.
    static func isTransient(_ error: URLError, idempotent: Bool) -> Bool {
        switch error.code {
        case .secureConnectionFailed, .cannotConnectToHost, .cannotFindHost,
             .dnsLookupFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateNotYetValid:
            return true
        case .networkConnectionLost, .timedOut:
            return idempotent
        default:
            return false
        }
    }

    static func isTransient(_ error: Error) -> Bool {
        if let urlError = error as? URLError { return isTransient(urlError, idempotent: true) }
        if case HomeCommandError.connectionFailed = error { return true }
        return false
    }

    /// Replaces URLSession's generic wording with something actionable.
    static func describe(_ error: URLError) -> Error {
        switch error.code {
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot:
            return HomeCommandError.connectionFailed(
                "Secure (TLS) connection to Home Assistant failed. The remote link may be reconnecting — Orbit will keep retrying."
            )
        case .notConnectedToInternet:
            return HomeCommandError.connectionFailed("This device is offline.")
        case .timedOut:
            return HomeCommandError.connectionFailed("Home Assistant didn't answer in time.")
        case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .networkConnectionLost:
            return HomeCommandError.connectionFailed("Couldn't reach Home Assistant.")
        default:
            return error
        }
    }
}

private extension URLComponents {
    static func orbitURL(
        baseURL: URL,
        path: String,
        queryItems: [URLQueryItem]
    ) throws -> URL {
        let pathURL = baseURL.appendingPathComponent(path)
        guard var components = URLComponents(url: pathURL, resolvingAgainstBaseURL: false) else {
            throw HomeCommandError.invalidURL
        }
        components.queryItems = queryItems
        guard let url = components.url else { throw HomeCommandError.invalidURL }
        return url
    }
}
