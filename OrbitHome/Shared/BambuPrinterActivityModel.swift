import ActivityKit
import Foundation

enum BambuPrinterActivityStatus: String, Codable, Hashable, Sendable {
    case printing
    case paused
    case complete
    case failed

    var title: String {
        switch self {
        case .printing: "Printing"
        case .paused: "Print paused"
        case .complete: "Print complete"
        case .failed: "Print stopped"
        }
    }
}

struct BambuPrinterActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var taskName: String
        var stage: String
        var status: BambuPrinterActivityStatus
        var progressPercent: Int
        var estimatedCompletion: Date?
        var currentLayer: Int
        var totalLayers: Int
    }

    let printerName: String
    let startedAt: Date
}

struct BambuPrinterActivitySnapshot: Sendable {
    var taskName: String
    var stage: String
    var status: BambuPrinterActivityStatus
    var progressPercent: Int
    var estimatedCompletion: Date?
    var currentLayer: Int
    var totalLayers: Int

    var contentState: BambuPrinterActivityAttributes.ContentState {
        BambuPrinterActivityAttributes.ContentState(
            taskName: taskName,
            stage: stage,
            status: status,
            progressPercent: min(max(progressPercent, 0), 100),
            estimatedCompletion: estimatedCompletion,
            currentLayer: max(currentLayer, 0),
            totalLayers: max(totalLayers, 0)
        )
    }
}

enum BambuPrinterActivityController {
    static var hasActiveActivity: Bool {
        !Activity<BambuPrinterActivityAttributes>.activities.isEmpty
    }

    static var activeStatus: BambuPrinterActivityStatus? {
        Activity<BambuPrinterActivityAttributes>.activities.first?.content.state.status
    }

    static var activeStartedAt: Date? {
        Activity<BambuPrinterActivityAttributes>.activities.first?.attributes.startedAt
    }

    static func start(with snapshot: BambuPrinterActivitySnapshot) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        if let existing = Activity<BambuPrinterActivityAttributes>.activities.first {
            await existing.update(content(for: snapshot.contentState))
            return
        }

        let attributes = BambuPrinterActivityAttributes(
            printerName: "Bambu Lab",
            startedAt: Date()
        )

        do {
            _ = try Activity.request(
                attributes: attributes,
                content: content(for: snapshot.contentState),
                pushType: nil
            )
        } catch {
            // Printing remains fully functional when iOS cannot create the optional Live Activity.
        }
    }

    static func update(with snapshot: BambuPrinterActivitySnapshot) async {
        let activityContent = content(for: snapshot.contentState)
        for activity in Activity<BambuPrinterActivityAttributes>.activities {
            await activity.update(activityContent)
        }
    }

    static func dismissAll() async {
        for activity in Activity<BambuPrinterActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func finish(
        with snapshot: BambuPrinterActivitySnapshot,
        status: BambuPrinterActivityStatus,
        dismissAfter seconds: TimeInterval = 30
    ) async {
        var finished = snapshot
        finished.status = status
        if status == .complete { finished.progressPercent = 100 }

        let finalContent = ActivityContent(
            state: finished.contentState,
            staleDate: nil
        )

        for activity in Activity<BambuPrinterActivityAttributes>.activities {
            await activity.end(
                finalContent,
                dismissalPolicy: .after(Date().addingTimeInterval(seconds))
            )
        }
    }

    private static func content(
        for state: BambuPrinterActivityAttributes.ContentState
    ) -> ActivityContent<BambuPrinterActivityAttributes.ContentState> {
        ActivityContent(
            state: state,
            staleDate: state.estimatedCompletion?.addingTimeInterval(10 * 60)
        )
    }
}
