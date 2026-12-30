import ActivityKit
import SwiftUI
import WidgetKit

struct BambuPrinterLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BambuPrinterActivityAttributes.self) { context in
            BambuPrinterLockScreenActivityView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.90))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "orbithome://home"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 7) {
                        Image(systemName: activitySymbol(context.state.status))
                            .foregroundStyle(printerTint(context.state.status))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(context.attributes.printerName)
                                .font(.headline.weight(.bold))
                            Text(context.state.status.title)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(context.state.progressPercent)%")
                            .font(.title3.weight(.bold).monospacedDigit())
                        Text("complete")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(context.state.taskName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)

                        ProgressView(value: Double(context.state.progressPercent), total: 100)
                            .tint(printerTint(context.state.status))

                        HStack {
                            Label(layerText(context.state), systemImage: "square.3.layers.3d")
                            Spacer()
                            Label {
                                PrinterRemainingTimeText(state: context.state)
                            } icon: {
                                Image(systemName: "clock")
                            }
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: activitySymbol(context.state.status))
                    .foregroundStyle(printerTint(context.state.status))
            } compactTrailing: {
                Text("\(context.state.progressPercent)%")
                    .font(.caption2.weight(.bold).monospacedDigit())
            } minimal: {
                Image(systemName: activitySymbol(context.state.status))
                    .foregroundStyle(printerTint(context.state.status))
            }
            .keylineTint(OrbitWidgetPalette.indigo)
            .widgetURL(URL(string: "orbithome://home"))
        }
    }
}

private struct BambuPrinterLockScreenActivityView: View {
    let context: ActivityViewContext<BambuPrinterActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: activitySymbol(context.state.status))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(printerTint(context.state.status))
                    .frame(width: 32, height: 32)
                    .background(printerTint(context.state.status).opacity(0.16), in: Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(context.attributes.printerName.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(context.state.taskName)
                        .font(.headline.weight(.semibold))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(context.state.progressPercent)%")
                        .font(.headline.weight(.bold).monospacedDigit())
                    Text(context.state.status.title)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            ProgressView(value: Double(context.state.progressPercent), total: 100)
                .tint(printerTint(context.state.status))

            HStack(spacing: 8) {
                PrinterMetricCapsule(symbol: "square.3.layers.3d") {
                    Text(layerText(context.state))
                }
                PrinterMetricCapsule(symbol: "clock") {
                    PrinterRemainingTimeText(state: context.state)
                }
                Spacer(minLength: 0)
                Text(context.state.stage)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct PrinterRemainingTimeText: View {
    let state: BambuPrinterActivityAttributes.ContentState

    var body: some View {
        if state.status == .complete {
            Text("Done")
        } else if state.status == .failed {
            Text("Stopped")
        } else if let completion = state.estimatedCompletion {
            Text(completion, style: .timer)
        } else {
            Text("—")
        }
    }
}

private struct PrinterMetricCapsule<Content: View>: View {
    let symbol: String
    let content: Content

    init(symbol: String, @ViewBuilder content: () -> Content) {
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(OrbitWidgetPalette.indigo)
            content
                .font(.caption.weight(.semibold).monospacedDigit())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.075), in: Capsule())
    }
}

private func layerText(_ state: BambuPrinterActivityAttributes.ContentState) -> String {
    guard state.totalLayers > 0 else { return "Layer \(state.currentLayer)" }
    return "\(state.currentLayer)/\(state.totalLayers)"
}

private func activitySymbol(_ status: BambuPrinterActivityStatus) -> String {
    switch status {
    case .printing: "cube.fill"
    case .paused: "pause.fill"
    case .complete: "checkmark"
    case .failed: "exclamationmark.triangle.fill"
    }
}

private func printerTint(_ status: BambuPrinterActivityStatus) -> Color {
    switch status {
    case .printing: OrbitWidgetPalette.indigo
    case .paused: OrbitWidgetPalette.gold
    case .complete: OrbitWidgetPalette.teal
    case .failed: OrbitWidgetPalette.red
    }
}
