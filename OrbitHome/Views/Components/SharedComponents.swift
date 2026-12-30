import SwiftUI
import UIKit

struct ConnectionPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.orbitDesign) private var design
    let phase: ConnectionPhase

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var color: Color {
        switch phase {
        case .connected: Color.orbitTeal
        case .demo: Color.orbitPurple
        case .connecting, .reconnecting: Color.orbitGold
        case .unavailable: Color.red
        }
    }

    var body: some View {
        if design == .nova {
            NovaConnectionBadge(phase: phase)
        } else {
            ogBody
        }
    }

    private var ogBody: some View {
        HStack(spacing: 6) {
            phaseIcon
                .font(.caption2.weight(.bold))
                .frame(width: 13, height: 13)

            Text(phase.title)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(color.opacity(0.19), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.18), lineWidth: 1))
        .fixedSize(horizontal: true, vertical: true)
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: phase
        )
    }

    @ViewBuilder
    private var phaseIcon: some View {
        if phase == .reconnecting {
            TimelineView(.animation) { context in
                Image(systemName: phase.symbol)
                    .rotationEffect(.degrees(rotation(at: context.date)))
            }
        } else {
            Image(systemName: phase.symbol)
                .contentTransition(.symbolEffect(.replace))
        }
    }

    private func rotation(at date: Date) -> Double {
        let cycle = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2)
        return cycle / 1.2 * 360
    }
}

struct SectionTitle: View {
    @Environment(\.orbitDesign) private var design
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Text(title)
                .font(.title3.weight(.bold))
                .tracking(design == .nova ? -0.3 : 0)
                .foregroundStyle(.white)

            Spacer()

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.orbitTeal)
            }
        }
    }
}

struct MetricChip: View {
    @Environment(\.orbitDesign) private var design
    let symbol: String
    let value: String
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            if design == .nova {
                NovaGlyph(symbol: symbol, tint: color, size: 32)
            } else {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 30, height: 30)
                    .background(color.opacity(0.19), in: Circle())
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.subheadline.weight(.bold))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .orbitInset(
            radius: design == .nova ? Nova.Radius.control : 17,
            padding: 12,
            opacity: design == .nova ? 0.05 : 0.055
        )
    }
}

struct SensorStatusRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.orbitDesign) private var design
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        HStack(spacing: 11) {
            if design == .nova {
                NovaGlyph(symbol: symbol, tint: tint, size: 38)
            } else {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.19), in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.interpolate)
            }

            Spacer()

            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(subtitle)")
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: symbol
        )
        .animation(
            OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
            value: subtitle
        )
    }
}

/// Shared availability indicator with a single, state-driven transition. It
/// never repeats, so live Home Assistant updates cannot create continuous work.
struct OrbitStatusDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tint: Color
    let isActive: Bool
    var isAvailable = true
    var size: CGFloat = 8

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Circle()
            .fill(isAvailable ? (isActive ? tint : Color.white.opacity(0.18)) : Color.red.opacity(0.8))
            .frame(width: size, height: size)
            .scaleEffect(isActive && isAvailable && !reduceMotion ? 1 : 0.88)
            .shadow(
                color: isActive && isAvailable && !isPad ? tint.opacity(0.42) : .clear,
                radius: 5
            )
            .animation(
                OrbitMotion.feedback(reduceMotion: reduceMotion, isPad: isPad),
                value: isActive
            )
            .animation(
                OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
                value: isAvailable
            )
    }
}

struct DeviceTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.orbitDesign) private var design
    @State private var interactionCount = 0

    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    let isActive: Bool
    var isAvailable = true
    var iconAction: (() -> Void)? = nil
    let action: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        if design == .nova {
            NovaTile(
                title: title,
                subtitle: subtitle,
                symbol: symbol,
                tint: tint,
                isActive: isActive,
                isAvailable: isAvailable,
                iconAction: iconAction,
                action: action
            )
        } else {
            ogBody
        }
    }

    private var ogBody: some View {
        ZStack(alignment: .topLeading) {
            Button {
                interactionCount += 1
                OrbitHaptics.tap()
                action()
            } label: {
                VStack(alignment: .leading, spacing: 17) {
                    HStack(alignment: .top) {
                        deviceIcon
                            .opacity(iconAction == nil ? 1 : 0)

                        Spacer()

                        OrbitStatusDot(
                            tint: tint,
                            isActive: isActive,
                            isAvailable: isAvailable
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
                .padding(17)
                .contentShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                .orbitGlass(cornerRadius: 25, tint: isActive ? tint : .white, interactive: true)
            }
            .buttonStyle(OrbitPressStyle())
            .accessibilityLabel("\(title), \(subtitle)")

            if let iconAction {
                Button {
                    interactionCount += 1
                    OrbitHaptics.tap()
                    iconAction()
                } label: {
                    deviceIcon
                }
                .buttonStyle(OrbitPressStyle())
                .padding(17)
                .accessibilityLabel("Toggle \(title)")
            }
        }
        .opacity(isAvailable ? 1 : 0.68)
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: isActive
        )
        .animation(
            OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
            value: subtitle
        )
    }

    private var deviceIcon: some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .foregroundStyle(!isAvailable ? Color.red : (isActive ? Color.white : tint))
            .frame(width: 43, height: 43)
            .background(
                !isAvailable
                    ? Color.red.opacity(0.12).gradient
                    : (isActive ? tint.gradient : Color.white.opacity(0.07).gradient),
                in: Circle()
            )
            .shadow(color: isActive ? tint.opacity(0.36) : .clear, radius: 12, y: 4)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, options: .speed(1.25), value: interactionCount)
            .animation(
                OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
                value: isActive
            )
            .animation(
                OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
                value: isAvailable
            )
    }
}

struct SceneCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.orbitDesign) private var design
    @State private var activationCount = 0

    let scene: SceneKind
    let tint: Color
    var isReady = true
    let action: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Button {
            activationCount += 1
            OrbitHaptics.tap()
            action()
        } label: {
            HStack(spacing: 12) {
                Group {
                    if design == .nova {
                        NovaGlyph(symbol: scene.symbol, tint: tint, size: 38)
                    } else {
                        Image(systemName: scene.symbol)
                            .font(.headline)
                            .foregroundStyle(tint)
                            .frame(width: 37, height: 37)
                            .background(tint.opacity(0.14), in: Circle())
                    }
                }
                .symbolEffect(.bounce, options: .speed(1.2), value: activationCount)

                VStack(alignment: .leading, spacing: 2) {
                    Text(scene.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(isReady ? scene.subtitle : "Set up in Settings")
                        .font(.caption2)
                        .foregroundStyle(isReady ? Color.secondary : Color.orbitGold)
                        .lineLimit(1)
                }

                if isPad { Spacer(minLength: 0) }
            }
            .padding(.horizontal, 15)
            .frame(maxWidth: isPad ? .infinity : nil, alignment: .leading)
            .frame(height: 66)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .orbitGlass(cornerRadius: 22, tint: tint, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
        .animation(
            OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
            value: isReady
        )
    }
}

struct CommandToast: View {
    @Environment(\.orbitDesign) private var design
    let message: String
    let isError: Bool

    private var tint: Color {
        isError ? Color.red : Color.orbitTeal
    }

    var body: some View {
        if design == .nova {
            NovaToast(message: message, isError: isError)
                .transition(NovaToast.transition)
        } else {
            ogBody
        }
    }

    private var ogBody: some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(tint)
            Text(message)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 17)
        .padding(.vertical, 13)
        .orbitGlass(cornerRadius: 22, tint: tint, interactive: false)
        .shadow(color: .black.opacity(0.24), radius: 18, y: 8)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

struct DemoBanner: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundStyle(Color.orbitPurple)

            VStack(alignment: .leading, spacing: 2) {
                Text("Exploring in Demo Mode")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("Use the Settings tab to connect your live home")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
            Image(systemName: "gearshape.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .foregroundStyle(.white)
        .padding(15)
        .orbitGlass(cornerRadius: 21, tint: .orbitPurple)
    }
}

// MARK: - Dog feeder

extension View {
    /// Asks before dispensing so a stray tap while scrolling can't add an
    /// extra portion. Shared by the OG and Nova Laundry Room pages.
    func dogFeederConfirmation(isPresented: Binding<Bool>) -> some View {
        modifier(DogFeederConfirmation(isPresented: isPresented))
    }
}

private struct DogFeederConfirmation: ViewModifier {
    @EnvironmentObject private var store: HomeStore
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Dispense dog food?",
            isPresented: $isPresented,
            titleVisibility: .visible
        ) {
            Button("Dispense") {
                OrbitHaptics.tap()
                Task { await store.dispenseDogFeeder() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(store.dogFeederSubtitle)
        }
    }
}
