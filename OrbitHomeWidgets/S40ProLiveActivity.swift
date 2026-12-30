import ActivityKit
import AppIntents
import Foundation
import SwiftUI
import WidgetKit

struct S40ProLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: S40ProActivityAttributes.self) { context in
            S40ProLockScreenActivityView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.88))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "orbithome://home"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.cleanerName)
                            .font(.headline.weight(.bold))
                        Label(
                            context.state.status.title,
                            systemImage: "robotic.vacuum.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(progressText(context.state.progressPercent))
                            .font(.headline.weight(.bold).monospacedDigit())
                        Text("complete")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        HStack {
                            Text(context.state.scope)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Spacer()
                            S40ElapsedTimeText(state: context.state)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(areaText(context.state.areaSquareMeters))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        if context.state.status != .complete {
                            S40ActivityButtons(isPaused: context.state.status == .paused)
                        }
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: context.state.status == .complete ? "checkmark" : "robotic.vacuum.fill")
                    .font(.caption2.weight(.semibold))
            } compactTrailing: {
                Text(progressText(context.state.progressPercent))
                    .font(.caption2.weight(.bold).monospacedDigit())
            } minimal: {
                Image(systemName: context.state.status == .complete ? "checkmark" : "robotic.vacuum.fill")
                    .font(.caption.weight(.bold))
            }
            .keylineTint(OrbitWidgetPalette.teal)
            .widgetURL(URL(string: "orbithome://home"))
        }
    }
}

private struct S40ProLockScreenActivityView: View {
    let context: ActivityViewContext<S40ProActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(OrbitWidgetPalette.teal.opacity(0.16))
                    Image(systemName: "robotic.vacuum.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OrbitWidgetPalette.teal)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 1) {
                    Text(context.attributes.cleanerName.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(activityTitle)
                        .font(.headline.weight(.semibold))
                        .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 0) {
                    Text(progressText(context.state.progressPercent))
                        .font(.caption.weight(.bold).monospacedDigit())
                    Text("complete")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                MetricCapsule(symbol: "clock", tint: OrbitWidgetPalette.indigo) {
                    S40ElapsedTimeText(state: context.state)
                }
                MetricCapsule(symbol: "square.dashed", tint: OrbitWidgetPalette.teal) {
                    Text(areaText(context.state.areaSquareMeters))
                }
            }

            if context.state.status != .complete {
                S40ActivityButtons(isPaused: context.state.status == .paused)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var activityTitle: String {
        switch context.state.status {
        case .cleaning:
            cleanedScope.isEmpty || cleanedScope.caseInsensitiveCompare("Cleaning") == .orderedSame
                ? "Cleaning"
                : "Cleaning \(cleanedScope)"
        case .paused: "Paused · \(context.state.scope)"
        case .returning: "Returning to dock"
        case .complete: "Cleaning complete"
        }
    }

    private var cleanedScope: String {
        context.state.scope.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct S40ElapsedTimeText: View {
    let state: S40ProActivityAttributes.ContentState

    var body: some View {
        if state.status == .cleaning {
            Text(Date().addingTimeInterval(-Double(state.elapsedSeconds)), style: .timer)
        } else {
            Text(durationText(state.elapsedSeconds))
        }
    }
}

private struct MetricCapsule<Content: View>: View {
    let symbol: String
    let tint: Color
    let content: Content

    init(symbol: String, tint: Color, @ViewBuilder content: () -> Content) {
        self.symbol = symbol
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            content
                .font(.caption.weight(.semibold).monospacedDigit())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.075), in: Capsule())
    }
}

private struct S40ActivityButtons: View {
    let isPaused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Button(intent: ToggleVacuumPauseIntent()) {
                Label(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(OrbitWidgetPalette.teal.opacity(0.20), in: Capsule())
            }
            .buttonStyle(.plain)

            Button(intent: DockVacuumIntent()) {
                Label("Dock", systemImage: "house.fill")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.085), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

private func areaText(_ squareMeters: Double) -> String {
    if squareMeters >= 10 {
        return "\(Int(squareMeters.rounded())) m²"
    }
    return String(format: "%.1f m²", squareMeters)
}

private func durationText(_ seconds: Int) -> String {
    let minutes = max(Int((Double(seconds) / 60).rounded()), 0)
    return "\(minutes) min"
}

private func progressText(_ percent: Int?) -> String {
    percent.map { "\($0)%" } ?? "—"
}
