import SwiftUI
import UIKit

struct VacuumView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedRooms: Set<VacuumRoom> = [VacuumRoom.all[0]]

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private let columns = [
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                ScrollView {
                    VStack(spacing: 26) {
                        VacuumHero()
                        VacuumControls()
                        VacuumSettingsCard()

                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Choose Rooms")
                                        .font(.title3.weight(.bold))
                                    Text("Map \(VacuumRoom.currentMapName) · ID \(VacuumRoom.currentMapID)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text("\(selectedRooms.count) selected")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.orbitIndigo)
                            }

                            LazyVGrid(columns: columns, spacing: 11) {
                                ForEach(VacuumRoom.all) { room in
                                    RoomSelectionCard(
                                        room: room,
                                        isSelected: selectedRooms.contains(room)
                                    ) {
                                        OrbitHaptics.selection()
                                        if selectedRooms.contains(room) {
                                            selectedRooms.remove(room)
                                        } else {
                                            selectedRooms.insert(room)
                                        }
                                    }
                                }
                            }
                        }

                        Button {
                            OrbitHaptics.success()
                            Task { await store.cleanRooms(selectedRooms) }
                        } label: {
                            Label(
                                selectedRooms.isEmpty ? "Choose Rooms" : "Clean Selected Rooms",
                                systemImage: "sparkles"
                            )
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                        }
                        .orbitGlassButtonStyle(prominent: true)
                        .tint(Color.orbitIndigo)
                        .disabled(selectedRooms.isEmpty)

                        if !store.isDemoMode && store.catalog.vacuumRoomScript.isEmpty {
                            Label(
                                "Standard Start, Pause and Dock already work. Room cleaning will activate after its Home Assistant script is mapped in Settings.",
                                systemImage: "info.circle"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(15)
                            .orbitGlass(cornerRadius: 20, tint: .orbitIndigo)
                        }
                    }
                    .orbitEntrance(enabled: !isPad, distance: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 36)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Xiaomi S40 Pro")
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
    }
}

private struct VacuumHero: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var progress: Double {
        Double(store.vacuumBattery ?? 0) / 100
    }

    var body: some View {
        HStack(spacing: 22) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.orbitIndigo.gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(
                        OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
                        value: progress
                    )
                Image(systemName: OrbitSymbols.vacuum)
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
            }
            .frame(width: 108, height: 108)

            VStack(alignment: .leading, spacing: 8) {
                Text(store.vacuumState.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.title2.weight(.bold))
                    .contentTransition(.numericText())
                Label(
                    store.vacuumBattery.map { "\($0)% battery" } ?? "Battery unavailable",
                    systemImage: "battery.75percent"
                )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Label("Map \(VacuumRoom.currentMapName)", systemImage: "map.fill")
                    .font(.caption)
                    .foregroundStyle(Color.orbitIndigo)
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .orbitGlass(cornerRadius: 29, tint: .orbitIndigo)
    }
}

private struct VacuumControls: View {
    @EnvironmentObject private var store: HomeStore

    var body: some View {
        HStack(spacing: 12) {
            VacuumControlButton(title: "Start", symbol: "play.fill", tint: .orbitTeal) {
                Task { await store.vacuumCommand("start") }
            }

            VacuumControlButton(title: "Pause", symbol: "pause.fill", tint: .orbitGold) {
                Task { await store.vacuumCommand("pause") }
            }

            VacuumControlButton(title: "Dock", symbol: "house.fill", tint: .orbitIndigo) {
                Task { await store.vacuumCommand("return_to_base") }
            }
        }
    }
}

private struct VacuumSettingsCard: View {
    @EnvironmentObject private var store: HomeStore

    private var settings: [VacuumSettingDescriptor] {
        [
            VacuumSettingDescriptor(
                id: "cleaning-mode",
                title: "Cleaning Mode",
                subtitle: "Vacuuming and mopping",
                symbol: "sparkles",
                tint: .orbitTeal,
                entityID: store.catalog.vacuumCleaningMode
            ),
            VacuumSettingDescriptor(
                id: "suction",
                title: "Suction",
                subtitle: "Vacuum power",
                symbol: "wind",
                tint: .orbitPurple,
                entityID: store.catalog.vacuumSuction
            ),
            VacuumSettingDescriptor(
                id: "passes",
                title: "Cleaning Passes",
                subtitle: "Number of passes",
                symbol: "repeat",
                tint: .orbitIndigo,
                entityID: store.catalog.vacuumPasses
            ),
            VacuumSettingDescriptor(
                id: "route",
                title: "Route",
                subtitle: "Cleaning path",
                symbol: "point.topleft.down.to.point.bottomright.curvepath",
                tint: .orbitGold,
                entityID: store.catalog.vacuumRoute
            ),
            VacuumSettingDescriptor(
                id: "mop-water",
                title: "Mop Water",
                subtitle: "Water output",
                symbol: "drop.fill",
                tint: .orbitTeal,
                entityID: store.catalog.vacuumMopWater
            ),
            VacuumSettingDescriptor(
                id: "obstacles",
                title: "Obstacle Avoidance",
                subtitle: "Navigation sensitivity",
                symbol: "sensor.tag.radiowaves.forward.fill",
                tint: .orbitIndigo,
                entityID: store.catalog.vacuumObstacleAvoidance
            )
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cleaning Settings")
                        .font(.title3.weight(.bold))
                    Text("Applied before the next clean")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(Color.orbitIndigo)
            }

            VStack(spacing: 0) {
                ForEach(Array(settings.enumerated()), id: \.element.id) { index, setting in
                    VacuumSettingRow(setting: setting)

                    if index < settings.count - 1 {
                        Divider()
                            .overlay(Color.white.opacity(0.07))
                            .padding(.leading, 52)
                    }
                }
            }
        }
        .padding(18)
        .orbitGlass(cornerRadius: 27, tint: .orbitIndigo)
    }
}

private struct VacuumSettingDescriptor: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    let entityID: String
}

private struct VacuumSettingRow: View {
    @EnvironmentObject private var store: HomeStore
    let setting: VacuumSettingDescriptor
    @Environment(\.orbitDesign) private var design

    /// Nova on iPhone: one accent for every row, and room for the full value.
    private var isNovaPhone: Bool { design == .nova && UIDevice.current.userInterfaceIdiom != .pad }
    private var tint: Color { isNovaPhone ? .white.opacity(0.9) : setting.tint }

    private var options: [String] {
        store.vacuumSettingOptions(for: setting.entityID)
    }

    private var currentValue: String {
        displayName(store.vacuumSettingValue(for: setting.entityID))
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: setting.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background((isNovaPhone ? Color.orbitIndigo : tint).opacity(isNovaPhone ? 0.35 : 0.19), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(setting.title)
                    .font(.subheadline.weight(.semibold))
                if !isNovaPhone {
                    Text(setting.subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            Menu {
                if options.isEmpty {
                    Text("No options reported")
                } else {
                    ForEach(options, id: \.self) { option in
                        Button {
                            OrbitHaptics.selection()
                            Task {
                                await store.setVacuumOption(
                                    option,
                                    entityID: setting.entityID,
                                    name: setting.title
                                )
                            }
                        } label: {
                            if store.vacuumSettingValue(for: setting.entityID) == option {
                                Label(displayName(option), systemImage: "checkmark")
                            } else {
                                Text(displayName(option))
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(currentValue)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(options.isEmpty ? Color.secondary : (isNovaPhone ? .white : tint))
                .padding(.horizontal, isNovaPhone ? 0 : 10)
                .frame(height: isNovaPhone ? nil : 34)
                .frame(minHeight: isNovaPhone ? 44 : nil)
                .background(Color.white.opacity(isNovaPhone ? 0 : 0.055), in: Capsule())
                .contentShape(Rectangle())
            }
            .disabled(options.isEmpty)
        }
        .padding(.vertical, isNovaPhone ? 4 : 10)
    }

    private func displayName(_ value: String) -> String {
        value
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .capitalized
    }
}

private struct VacuumControlButton: View {
    @State private var activationCount = 0
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button {
            activationCount += 1
            OrbitHaptics.tap()
            action()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.headline)
                    .symbolEffect(.bounce, options: .speed(1.25), value: activationCount)
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 72)
            .orbitGlass(cornerRadius: 21, tint: tint, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
    }
}

private struct RoomSelectionCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let room: VacuumRoom
    let isSelected: Bool
    let action: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: room.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.white : Color.orbitIndigo)
                    .frame(width: 34, height: 34)
                    .background(isSelected ? Color.orbitIndigo : Color.orbitIndigo.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(room.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text("Room \(room.id)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.orbitIndigo : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(12)
            .frame(minHeight: 70)
            .background(
                isSelected ? Color.orbitIndigo.opacity(0.12) : Color.white.opacity(0.035),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isSelected ? Color.orbitIndigo.opacity(0.35) : Color.white.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(OrbitPressStyle())
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: isSelected
        )
    }
}
