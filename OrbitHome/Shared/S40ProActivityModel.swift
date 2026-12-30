import ActivityKit
import Foundation

enum S40ProActivityStatus: String, Codable, Hashable, Sendable {
    case cleaning
    case paused
    case returning
    case complete

    var title: String {
        switch self {
        case .cleaning: "Cleaning"
        case .paused: "Paused"
        case .returning: "Returning"
        case .complete: "Cleaning complete"
        }
    }
}

struct S40ProActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var scope: String
        var status: S40ProActivityStatus
        var elapsedSeconds: Int
        var areaSquareMeters: Double
        // Kept for decoding Live Activities created by 0.3.0. The UI no longer
        // presents battery as cleaning progress.
        var batteryPercent: Int
        var progressPercent: Int? = nil
    }

    let cleanerName: String
    let requestedAt: Date
}

struct S40ProActivitySnapshot: Sendable {
    var scope: String
    var status: S40ProActivityStatus
    var elapsedSeconds: Int
    var areaSquareMeters: Double
    var batteryPercent: Int
    var progressPercent: Int? = nil

    var contentState: S40ProActivityAttributes.ContentState {
        S40ProActivityAttributes.ContentState(
            scope: scope,
            status: status,
            elapsedSeconds: max(elapsedSeconds, 0),
            areaSquareMeters: max(areaSquareMeters, 0),
            batteryPercent: min(max(batteryPercent, 0), 100),
            progressPercent: progressPercent.map { min(max($0, 0), 100) }
        )
    }
}

enum S40ProActivityController {
    static var hasActiveActivity: Bool {
        !Activity<S40ProActivityAttributes>.activities.isEmpty
    }

    static var activeScope: String? {
        Activity<S40ProActivityAttributes>.activities.first?.content.state.scope
    }

    static var activeStatus: S40ProActivityStatus? {
        Activity<S40ProActivityAttributes>.activities.first?.content.state.status
    }

    static var activeRequestedAt: Date? {
        Activity<S40ProActivityAttributes>.activities.first?.attributes.requestedAt
    }

    static func start(with snapshot: S40ProActivitySnapshot) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        if let existing = Activity<S40ProActivityAttributes>.activities.first {
            await existing.update(content(for: snapshot.contentState))
            return
        }

        let attributes = S40ProActivityAttributes(
            cleanerName: "S40 Pro",
            requestedAt: Date()
        )

        do {
            _ = try Activity.request(
                attributes: attributes,
                content: content(for: snapshot.contentState),
                pushType: nil
            )
        } catch {
            // A Live Activity is an enhancement; a cleaning command must never fail because it cannot start.
        }
    }

    static func update(with snapshot: S40ProActivitySnapshot) async {
        let content = content(for: snapshot.contentState)
        for activity in Activity<S40ProActivityAttributes>.activities {
            await activity.update(content)
        }
    }

    static func finish(with snapshot: S40ProActivitySnapshot, dismissAfter seconds: TimeInterval = 20) async {
        var finished = snapshot
        finished.status = .complete
        finished.progressPercent = 100
        let finalContent = ActivityContent(
            state: finished.contentState,
            staleDate: nil
        )

        for activity in Activity<S40ProActivityAttributes>.activities {
            await activity.end(
                finalContent,
                dismissalPolicy: .after(Date().addingTimeInterval(seconds))
            )
        }
    }

    private static func content(
        for state: S40ProActivityAttributes.ContentState
    ) -> ActivityContent<S40ProActivityAttributes.ContentState> {
        ActivityContent(
            state: state,
            staleDate: nil
        )
    }
}
