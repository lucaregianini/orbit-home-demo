import SwiftUI
import UIKit

struct ACControlSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var targetTemperature = 18.0
    @State private var selectedMode = "cool"
    @State private var isEditingTemperature = false

    var entityID: String? = nil
    var title = "Bedroom AC"

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var targetEntityID: String {
        entityID ?? store.catalog.bedroomAC
    }

    private let modes = [
        ACModeOption(id: "cool", title: "Cool", symbol: "snowflake", tint: .orbitTeal),
        ACModeOption(id: "heat", title: "Heat", symbol: "sun.max.fill", tint: .orbitGold),
        ACModeOption(id: "fan_only", title: "Fan", symbol: "fan.fill", tint: .orbitPurple),
        ACModeOption(id: "dry", title: "Dry", symbol: "drop.fill", tint: .orbitIndigo)
    ]

    private var supportedModes: [ACModeOption] {
        let reported = store.state(for: targetEntityID)?
            .attributes["hvac_modes"]?
            .stringArrayValue ?? []
        guard !reported.isEmpty else { return Array(modes.prefix(3)) }
        let filtered = modes.filter { reported.contains($0.id) }
        return filtered.isEmpty ? Array(modes.prefix(3)) : filtered
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                VStack(spacing: 12) {
                    ACStatusHeader(entityID: targetEntityID, friendlyName: title)

                    TemperatureDial(
                        temperature: targetTemperature,
                        isOn: store.climateIsOn(targetEntityID)
                    )

                    VStack(spacing: 9) {
                        HStack {
                            Text("Target Temperature")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(Int(targetTemperature))°C")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(Color.orbitTeal)
                        }

                        HStack(spacing: 11) {
                            TemperatureStepButton(symbol: "minus") {
                                targetTemperature = max(16, targetTemperature - 1)
                                Task {
                                    await store.setClimate(
                                        entityID: targetEntityID,
                                        friendlyName: title,
                                        temperature: targetTemperature
                                    )
                                }
                            }

                            Slider(value: $targetTemperature, in: 16...30, step: 1) { editing in
                                isEditingTemperature = editing
                                if !editing {
                                    OrbitHaptics.selection()
                                    Task {
                                        await store.setClimate(
                                            entityID: targetEntityID,
                                            friendlyName: title,
                                            temperature: targetTemperature
                                        )
                                    }
                                }
                            }
                            .tint(Color.orbitTeal)

                            TemperatureStepButton(symbol: "plus") {
                                targetTemperature = min(30, targetTemperature + 1)
                                Task {
                                    await store.setClimate(
                                        entityID: targetEntityID,
                                        friendlyName: title,
                                        temperature: targetTemperature
                                    )
                                }
                            }
                        }
                    }
                    .padding(13)
                    .orbitGlass(cornerRadius: 22, tint: .orbitTeal)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Mode")
                            .font(.subheadline.weight(.semibold))

                        HStack(spacing: 8) {
                            ForEach(supportedModes) { mode in
                                ModeButton(
                                    title: mode.title,
                                    symbol: mode.symbol,
                                    tint: mode.tint,
                                    isSelected: selectedMode == mode.id
                                ) {
                                    withAnimation(
                                        OrbitMotion.standard(
                                            reduceMotion: reduceMotion,
                                            isPad: isPad
                                        )
                                    ) {
                                        selectedMode = mode.id
                                    }
                                    OrbitHaptics.selection()
                                    Task {
                                        await store.setClimate(
                                            entityID: targetEntityID,
                                            friendlyName: title,
                                            mode: mode.id
                                        )
                                    }
                                }
                            }
                        }
                    }

                    if !store.climateFanModes(targetEntityID).isEmpty {
                        HStack(spacing: 11) {
                            Image(systemName: "fan.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.orbitPurple)
                                .frame(width: 36, height: 36)
                                .background(Color.orbitPurple.opacity(0.19), in: Circle())

                            Text("Fan Speed")
                                .font(.subheadline.weight(.semibold))

                            Spacer()

                            Menu {
                                ForEach(store.climateFanModes(targetEntityID), id: \.self) { fanMode in
                                    Button {
                                        OrbitHaptics.selection()
                                        Task {
                                            await store.setClimateFanMode(
                                                fanMode,
                                                entityID: targetEntityID,
                                                friendlyName: title
                                            )
                                        }
                                    } label: {
                                        if store.climateFanMode(targetEntityID) == fanMode {
                                            Label(displayName(fanMode), systemImage: "checkmark")
                                        } else {
                                            Text(displayName(fanMode))
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(displayName(store.climateFanMode(targetEntityID) ?? "Choose"))
                                        .font(.caption.weight(.semibold))
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2.weight(.bold))
                                }
                                .foregroundStyle(Color.orbitPurple)
                                .padding(.horizontal, 11)
                                .frame(height: 34)
                                .background(Color.white.opacity(0.055), in: Capsule())
                            }
                        }
                        .padding(12)
                        .orbitGlass(cornerRadius: 22, tint: .orbitPurple)
                    }

                    if store.acHasRemoteScenes(targetEntityID) {
                        HStack(spacing: 8) {
                            ACRemoteButton(scene: .turbo, symbol: "bolt.fill", tint: .orbitGold)
                            ACRemoteButton(scene: .light, symbol: "lightbulb.fill", tint: .orbitTeal)
                        }
                    }

                    Button {
                        OrbitHaptics.tap()
                        Task {
                            await store.setClimate(
                                entityID: targetEntityID,
                                friendlyName: title,
                                mode: store.climateIsOn(targetEntityID) ? "off" : selectedMode
                            )
                        }
                    } label: {
                        Label(
                            store.climateIsOn(targetEntityID) ? "Turn AC Off" : "Turn AC On",
                            systemImage: "power"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                    }
                    .orbitGlassButtonStyle(prominent: true)
                    .tint(
                        store.climateIsOn(targetEntityID)
                            ? Color.red.opacity(0.78)
                            : Color.orbitTeal
                    )
                }
                .orbitEntrance(enabled: !isPad, distance: 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 12)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            targetTemperature = store.climateTargetTemperature(targetEntityID) ?? 18
            syncMode(store.climateMode(targetEntityID))
        }
        .onChange(of: store.climateTargetTemperature(targetEntityID)) { _, temperature in
            guard !isEditingTemperature, let temperature else { return }
            targetTemperature = temperature
        }
        .onChange(of: store.climateMode(targetEntityID)) { _, mode in
            syncMode(mode)
        }
    }

    private func syncMode(_ mode: String) {
        guard mode != "off", supportedModes.contains(where: { $0.id == mode }) else { return }
        selectedMode = mode
    }

    private func displayName(_ value: String) -> String {
        value
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .capitalized
    }
}

private struct ACModeOption: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let tint: Color
}

private struct ACStatusHeader: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entityID: String
    let friendlyName: String

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var title: String {
        guard store.climateIsAvailable(entityID) else { return "AC unavailable" }
        switch store.climateMode(entityID) {
        case "cool": return "Cooling the room"
        case "heat": return "Heating the room"
        case "fan_only": return "Fan is running"
        case "dry": return "Drying the room"
        default: return "AC is off"
        }
    }

    private var subtitle: String {
        guard store.climateIsAvailable(entityID) else { return "Check the Home Assistant entity" }
        return store.climateIsOn(entityID)
            ? "\(friendlyName) is reporting live"
            : "Tap power when you're ready"
    }

    private var symbol: String {
        guard store.climateIsAvailable(entityID) else { return "exclamationmark.triangle.fill" }
        switch store.climateMode(entityID) {
        case "cool": return "snowflake"
        case "heat": return "sun.max.fill"
        case "fan_only": return "fan.fill"
        case "dry": return "drop.fill"
        default: return "power"
        }
    }

    private var tint: Color {
        guard store.climateIsAvailable(entityID) else { return Color.red }
        switch store.climateMode(entityID) {
        case "heat": return Color.orbitGold
        case "fan_only": return Color.orbitPurple
        default: return store.climateIsOn(entityID) ? Color.orbitTeal : Color.secondary
        }
    }

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.06), in: Circle())
                .contentTransition(.symbolEffect(.replace))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            OrbitStatusDot(
                tint: tint,
                isActive: store.climateIsOn(entityID),
                isAvailable: store.climateIsAvailable(entityID),
                size: 9
            )
        }
        .padding(12)
        .orbitGlass(cornerRadius: 21, tint: .orbitTeal)
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: store.climateMode(entityID)
        )
    }
}

private struct TemperatureDial: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let temperature: Double
    let isOn: Bool

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var progress: Double {
        (temperature - 16) / 14
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: 10, lineCap: .round))

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(colors: [.orbitIndigo, .orbitTeal, .orbitGold], center: .center),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: Color.orbitTeal.opacity(isOn ? 0.34 : 0), radius: 15)
                .animation(
                    OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
                    value: temperature
                )

            VStack(spacing: 3) {
                Text("\(Int(temperature))°")
                    .font(.system(size: 47, weight: .medium, design: .rounded))
                    .contentTransition(.numericText())
                Text("TARGET")
                    .font(.caption2.weight(.bold))
                    .tracking(1.6)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 154, height: 154)
        .padding(8)
        .orbitGlass(cornerRadius: 130, tint: .orbitTeal)
    }
}

private struct TemperatureStepButton: View {
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button {
            OrbitHaptics.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .frame(width: 34, height: 34)
        }
        .orbitGlassButtonStyle()
    }
}

/// Turbo / display-light remote presses for Alex's bedroom AC, run as HA scenes.
private struct ACRemoteButton: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: HomeStore.ACRemoteScene
    let symbol: String
    let tint: Color
    @State private var presses = 0

    private var isEnabled: Bool { store.acRemoteSceneIsAvailable(scene) }

    var body: some View {
        Button {
            OrbitHaptics.tap()
            presses += 1
            Task { await store.pressACRemoteScene(scene) }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isEnabled ? tint : .secondary)
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : presses)
                Text(scene.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isEnabled ? .white : .secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .contentShape(RoundedRectangle(cornerRadius: 18))
            .orbitGlass(cornerRadius: 18, tint: isEnabled ? tint : .white, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
        .disabled(!isEnabled)
        .accessibilityLabel("AC \(scene.title)")
        .accessibilityHint("Sends the \(scene.title) command to the air conditioner")
    }
}

private struct ModeButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let symbol: String
    let tint: Color
    let isSelected: Bool
    let action: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .foregroundStyle(isSelected ? .white : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(isSelected ? tint.opacity(0.24) : Color.clear, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
            .orbitGlass(cornerRadius: 18, tint: isSelected ? tint : .white, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: isSelected
        )
    }
}
