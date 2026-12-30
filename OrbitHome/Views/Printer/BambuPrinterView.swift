import SwiftUI
import UIKit

struct BambuPrinterView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var showsFilamentLights = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private let trayColumns = [
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: OrbitSpacing.section) {
                        BambuPrinterHeroCard()

                        VStack(alignment: .leading, spacing: 13) {
                            SectionTitle(title: "Control")
                            BambuChamberLightControl()
                            BambuPrintCoolingFanControl()
                        }

                        VStack(alignment: .leading, spacing: 13) {
                            SectionTitle(title: "Temperatures")
                            HStack(spacing: 11) {
                                MetricChip(
                                    symbol: "flame.fill",
                                    value: temperaturePair(
                                        current: store.bambuPrinterNozzleTemperature,
                                        target: store.bambuPrinterNozzleTargetTemperature
                                    ),
                                    label: "Nozzle / target",
                                    color: .orbitPurple
                                )

                                MetricChip(
                                    symbol: "rectangle.split.3x1.fill",
                                    value: temperaturePair(
                                        current: store.bambuPrinterBedTemperature,
                                        target: store.bambuPrinterBedTargetTemperature
                                    ),
                                    label: "Bed / target",
                                    color: .orbitGold
                                )
                            }
                            .padding(14)
                            .orbitGlass(cornerRadius: 25, tint: .orbitPurple)
                        }

                        VStack(alignment: .leading, spacing: 13) {
                            SectionTitle(title: "AMS Lite")

                            SensorStatusRow(
                                title: "Active filament",
                                subtitle: store.bambuPrinterActiveTray,
                                symbol: "arrow.down.to.line.compact",
                                tint: .orbitTeal
                            )
                            .padding(17)
                            .orbitGlass(cornerRadius: 24, tint: .orbitTeal)

                            LazyVGrid(columns: trayColumns, spacing: 11) {
                                BambuAMSTrayCard(
                                    number: 1,
                                    filament: store.bambuPrinterTrayName(store.catalog.bambuPrinter.amsTray1)
                                )
                                BambuAMSTrayCard(
                                    number: 2,
                                    filament: store.bambuPrinterTrayName(store.catalog.bambuPrinter.amsTray2)
                                )
                                BambuAMSTrayCard(
                                    number: 3,
                                    filament: store.bambuPrinterTrayName(store.catalog.bambuPrinter.amsTray3)
                                )
                                BambuAMSTrayCard(
                                    number: 4,
                                    filament: store.bambuPrinterTrayName(store.catalog.bambuPrinter.amsTray4)
                                )
                            }
                        }

                        VStack(alignment: .leading, spacing: 13) {
                            SectionTitle(title: "Filament Box")
                            FilamentBoxClimateCard()
                            FilamentBoxLightControl {
                                showsFilamentLights = true
                            }
                        }

                        VStack(alignment: .leading, spacing: 13) {
                            SectionTitle(title: "Print Details")
                            BambuPrintDetailsCard()
                        }
                    }
                    .orbitEntrance(enabled: !isPad, distance: 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, OrbitSpacing.page)
                    .padding(.top, 12)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("3D Printer")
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
        .sheet(isPresented: $showsFilamentLights) {
            RGBLightControlSheet(
                entityID: store.catalog.bambuPrinter.filamentBoxLight,
                title: "Filament Lights",
                symbol: "light.strip.2.fill"
            )
            .environmentObject(store)
        }
    }

    private func temperaturePair(current: Double?, target: Double?) -> String {
        let currentText = current.map { "\(Int($0.rounded()))°" } ?? "—"
        let targetText = target.map { "\(Int($0.rounded()))°" } ?? "—"
        return "\(currentText) / \(targetText)"
    }
}

struct BambuPrinterRoomCard: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let openPrinter: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Button {
            OrbitHaptics.tap()
            openPrinter()
        } label: {
            HStack(spacing: 15) {
                Image(systemName: "cube.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(Color.orbitIndigo.gradient, in: Circle())
                    .shadow(color: Color.orbitIndigo.opacity(0.34), radius: 12, y: 4)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text("3D Printer")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        OrbitStatusDot(
                            tint: statusTint,
                            isActive: store.bambuPrinterIsPrinting || store.bambuPrinterIsPaused,
                            isAvailable: store.bambuPrinterIsAvailable,
                            size: 7
                        )
                    }

                    Text(summaryText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }

                Spacer(minLength: 4)

                if let progress = store.bambuPrinterProgress {
                    Text("\(progress)%")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.orbitTeal)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(18)
            .orbitGlass(cornerRadius: 26, tint: .orbitIndigo, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
        .accessibilityLabel("Bambu Lab 3D Printer, \(summaryText)")
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: store.bambuPrinterStatusTitle
        )
    }

    private var summaryText: String {
        if store.bambuPrinterIsPrinting || store.bambuPrinterIsPaused {
            let progress = store.bambuPrinterProgress.map { "\($0)%" } ?? store.bambuPrinterStatusTitle
            if let minutes = store.bambuPrinterRemainingMinutes {
                return "\(progress) · \(bambuDurationText(minutes)) left"
            }
            return progress
        }
        return store.bambuPrinterStatusTitle
    }

    private var statusTint: Color {
        guard store.bambuPrinterIsAvailable else { return .red }
        if store.bambuPrinterIsPaused { return .orbitGold }
        return store.bambuPrinterIsPrinting ? .orbitTeal : .white.opacity(0.22)
    }
}

private struct BambuPrinterHeroCard: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .top, spacing: 15) {
                BambuPrinterArtwork()

                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) {
                        Image(systemName: statusSymbol)
                            .foregroundStyle(statusTint)
                            .contentTransition(.symbolEffect(.replace))
                        Text(store.bambuPrinterStatusTitle.uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(statusTint)
                    }

                    Text(store.bambuPrinterTaskName)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)

                    Text(store.bambuPrinterStage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            HStack(alignment: .lastTextBaseline) {
                Text(store.bambuPrinterProgress.map { "\($0)%" } ?? "—")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("complete")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if let minutes = store.bambuPrinterRemainingMinutes {
                    Label("\(bambuDurationText(minutes)) left", systemImage: "clock.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.orbitIndigo)
                }
            }

            ProgressView(value: Double(store.bambuPrinterProgress ?? 0), total: 100)
                .tint(statusTint)
                .scaleEffect(y: 1.5)
                .animation(
                    OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
                    value: store.bambuPrinterProgress
                )

            HStack(spacing: 10) {
                MetricChip(
                    symbol: "square.3.layers.3d",
                    value: layerText,
                    label: "Layer",
                    color: .orbitIndigo
                )
                MetricChip(
                    symbol: "arrow.trianglehead.2.clockwise.rotate.90",
                    value: store.bambuPrinterStage,
                    label: "Current stage",
                    color: .orbitTeal
                )
            }
        }
        .padding(19)
        .orbitGlass(cornerRadius: 30, tint: statusTint)
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: statusSymbol
        )
    }

    private var layerText: String {
        let current = store.bambuPrinterCurrentLayer.map(String.init) ?? "—"
        guard let total = store.bambuPrinterTotalLayers, total > 0 else { return current }
        return "\(current) / \(total)"
    }

    private var statusTint: Color {
        guard store.bambuPrinterIsAvailable else { return .red }
        if store.bambuPrinterIsPaused { return .orbitGold }
        return store.bambuPrinterIsPrinting ? .orbitTeal : .orbitIndigo
    }

    private var statusSymbol: String {
        if !store.bambuPrinterIsAvailable { return "exclamationmark.triangle.fill" }
        if store.bambuPrinterIsPaused { return "pause.circle.fill" }
        return store.bambuPrinterIsPrinting ? "waveform.path.ecg" : "checkmark.circle.fill"
    }
}

private struct BambuPrinterArtwork: View {
    @EnvironmentObject private var store: HomeStore
    @State private var artwork: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.orbitIndigo.opacity(0.52), Color.orbitPurple.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Image(systemName: "cube.fill")
                        .font(.system(size: 42, weight: .light))
                        .foregroundStyle(.white)
                    Circle()
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        .frame(width: 76, height: 76)
                }
            }
        }
        .frame(width: 108, height: 108)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .task(id: store.bambuPrinterCoverImagePath) {
            guard let path = store.bambuPrinterCoverImagePath else {
                artwork = nil
                return
            }
            artwork = await store.loadArtwork(path: path)
        }
    }
}

private struct BambuChamberLightControl: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Button {
            OrbitHaptics.tap()
            Task {
                await store.toggleEntity(
                    store.catalog.bambuPrinter.chamberLight,
                    friendlyName: "Printer light"
                )
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: store.bambuPrinterChamberLightIsOn ? "lightbulb.fill" : "lightbulb")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(store.bambuPrinterChamberLightIsOn ? .white : Color.orbitGold)
                    .frame(width: 48, height: 48)
                    .background(
                        store.bambuPrinterChamberLightIsOn
                            ? Color.orbitGold.gradient
                            : Color.white.opacity(0.07).gradient,
                        in: Circle()
                    )
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Chamber Light")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(lightSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(store.bambuPrinterChamberLightIsOn ? "ON" : "OFF")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(
                        store.bambuPrinterChamberLightIsAvailable
                            ? (store.bambuPrinterChamberLightIsOn ? Color.orbitGold : .secondary)
                            : .red
                    )
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: Capsule())
            }
            .padding(17)
            .orbitGlass(
                cornerRadius: 25,
                tint: store.bambuPrinterChamberLightIsOn ? .orbitGold : .white,
                interactive: true
            )
        }
        .buttonStyle(OrbitPressStyle())
        .disabled(!store.bambuPrinterChamberLightIsAvailable)
        .opacity(store.bambuPrinterChamberLightIsAvailable ? 1 : 0.62)
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: store.bambuPrinterChamberLightIsOn
        )
    }

    private var lightSubtitle: String {
        guard store.bambuPrinterChamberLightIsAvailable else { return "Unavailable" }
        return store.bambuPrinterChamberLightIsOn ? "Lighting the print chamber" : "Tap to turn on"
    }
}

private struct BambuPrintCoolingFanControl: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Button {
            OrbitHaptics.tap()
            Task {
                await store.toggleEntity(
                    store.catalog.bambuPrinter.printCoolingFan,
                    friendlyName: "Print cooling fan"
                )
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: store.bambuPrinterCoolingFanIsOn ? "fan.fill" : "fan")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(store.bambuPrinterCoolingFanIsOn ? .white : Color.orbitGold)
                    .frame(width: 48, height: 48)
                    .background(
                        store.bambuPrinterCoolingFanIsOn
                            ? Color.orbitGold.gradient
                            : Color.white.opacity(0.07).gradient,
                        in: Circle()
                    )
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Print Cooling Fan")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(fanSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(store.bambuPrinterCoolingFanIsOn ? "ON" : "OFF")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(
                        store.bambuPrinterCoolingFanIsAvailable
                            ? (store.bambuPrinterCoolingFanIsOn ? Color.orbitGold : .secondary)
                            : .red
                    )
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: Capsule())
            }
            .padding(17)
            .orbitGlass(
                cornerRadius: 25,
                tint: store.bambuPrinterCoolingFanIsOn ? .orbitGold : .white,
                interactive: true
            )
        }
        .buttonStyle(OrbitPressStyle())
        .disabled(!store.bambuPrinterCoolingFanIsAvailable)
        .opacity(store.bambuPrinterCoolingFanIsAvailable ? 1 : 0.62)
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: store.bambuPrinterCoolingFanIsOn
        )
    }

    private var fanSubtitle: String {
        guard store.bambuPrinterCoolingFanIsAvailable else { return "Unavailable" }
        return store.bambuPrinterCoolingFanIsOn ? "Cooling the print" : "Tap to turn on"
    }
}

/// Humidity first: it's what decides whether the spools stay printable.
/// Bands match the cabinet's own HA automation (green under 35%, amber up
/// to 60%, red above), so the app and the lights tell the same story.
private struct FilamentBoxClimateCard: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private enum Dryness {
        case dry, moderate, humid, unknown

        init(_ humidity: Double?) {
            guard let humidity else { self = .unknown; return }
            if humidity < 35 { self = .dry } else if humidity <= 60 { self = .moderate } else { self = .humid }
        }

        var title: String {
            switch self {
            case .dry: "Dry"
            case .moderate: "Moderate"
            case .humid: "Too Humid"
            case .unknown: "Unavailable"
            }
        }

        var detail: String {
            switch self {
            case .dry: "Spools are well protected"
            case .moderate: "Fine for PLA · dry before PETG or TPU"
            case .humid: "Dry the filament before printing"
            case .unknown: "No reading from the sensor"
            }
        }

        var tint: Color {
            switch self {
            case .dry: .green
            case .moderate: .orbitGold
            case .humid: .red
            case .unknown: .secondary
            }
        }

        var symbol: String {
            switch self {
            case .dry: "checkmark.circle.fill"
            case .moderate: "exclamationmark.circle.fill"
            case .humid: "drop.triangle.fill"
            case .unknown: "questionmark.circle"
            }
        }
    }

    var body: some View {
        let humidity = store.filamentBoxHumidity
        let dryness = Dryness(humidity)

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 15) {
                Image(systemName: "humidity.fill")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(dryness == .unknown ? Color.white.opacity(0.08).gradient : dryness.tint.gradient, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(humidity.map { "\(Int($0.rounded()))%" } ?? "—")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Label(dryness.title, systemImage: dryness.symbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(dryness.tint)
                    }
                    Text(dryness.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Filament box humidity \(humidity.map { "\(Int($0.rounded())) percent" } ?? "unavailable"), \(dryness.title)")

            HStack(spacing: 11) {
                MetricChip(
                    symbol: "thermometer.medium",
                    value: store.filamentBoxTemperature.map { "\(Int($0.rounded()))°" } ?? "—",
                    label: "Temperature",
                    color: .orbitGold
                )
                MetricChip(
                    symbol: store.filamentBoxDoorIsOpen ? "door.left.hand.open" : "door.left.hand.closed",
                    value: store.filamentBoxDoorIsAvailable
                        ? (store.filamentBoxDoorIsOpen ? "Open" : "Closed")
                        : "—",
                    label: "Door",
                    color: store.filamentBoxDoorIsOpen ? .orbitGold : .orbitTeal
                )
            }
        }
        .padding(17)
        .orbitGlass(cornerRadius: 25, tint: dryness == .unknown ? .white : dryness.tint)
        .animation(OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad), value: humidity)
        .animation(OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad), value: store.filamentBoxDoorIsOpen)
    }
}

/// Spool lights: the row opens the full light page; the switch is the quick
/// power control.
private struct FilamentBoxLightControl: View {
    @EnvironmentObject private var store: HomeStore
    let openLights: () -> Void

    var body: some View {
        let entityID = store.catalog.bambuPrinter.filamentBoxLight
        let snapshot = store.rgbLightSnapshot(entityID)
        let tint: Color = snapshot.isOn && !snapshot.isWhiteMode
            ? (snapshot.rgb.map(Color.init(ledRGB:)) ?? .orbitGold)
            : .orbitGold

        HStack(spacing: 14) {
            Button {
                OrbitHaptics.tap()
                openLights()
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "light.strip.2.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(snapshot.isOn ? .white : Color.orbitGold)
                        .frame(width: 48, height: 48)
                        .background(
                            snapshot.isOn ? tint.gradient : Color.white.opacity(0.07).gradient,
                            in: Circle()
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Filament Lights")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(store.rgbLightSubtitle(entityID))
                            .font(.caption)
                            .foregroundStyle(snapshot.isAvailable ? Color.secondary : Color.red)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(OrbitPressStyle())
            .accessibilityHint("Opens color, brightness and effects")

            Toggle("Filament lights power", isOn: Binding(
                get: { snapshot.isOn },
                set: { isOn in
                    OrbitHaptics.tap()
                    Task { await store.setRGBLightPower(isOn, entityID: entityID, friendlyName: "Filament lights") }
                }
            ))
            .labelsHidden()
            .tint(tint)
        }
        .padding(17)
        .orbitGlass(cornerRadius: 25, tint: snapshot.isOn ? tint : .white)
        .disabled(!snapshot.isAvailable)
        .opacity(snapshot.isAvailable ? 1 : 0.62)
    }
}

private struct BambuAMSTrayCard: View {
    let number: Int
    let filament: String

    private var isEmpty: Bool {
        ["empty", "unavailable", "unknown"].contains(filament.lowercased())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: isEmpty ? "circle.dashed" : "circle.fill")
                    .foregroundStyle(isEmpty ? Color.secondary : Color.orbitTeal)
                Spacer()
                Text("TRAY \(number)")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
            }

            Text(filament)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .bottomLeading)
        }
        .padding(15)
        .orbitGlass(cornerRadius: 22, tint: isEmpty ? .white : .orbitTeal)
    }
}

private struct BambuPrintDetailsCard: View {
    @EnvironmentObject private var store: HomeStore

    var body: some View {
        VStack(spacing: 0) {
            detailRow("Status", value: store.bambuPrinterStatusTitle, symbol: "waveform.path.ecg")
            Divider().opacity(0.15).padding(.leading, 46)
            detailRow("Stage", value: store.bambuPrinterStage, symbol: "gearshape.2.fill")
            Divider().opacity(0.15).padding(.leading, 46)
            detailRow("Layer", value: layerText, symbol: "square.3.layers.3d")
            Divider().opacity(0.15).padding(.leading, 46)
            detailRow("Remaining", value: remainingText, symbol: "clock.fill")
        }
        .padding(.horizontal, 17)
        .orbitGlass(cornerRadius: 26, tint: .orbitIndigo)
    }

    private func detailRow(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Color.orbitIndigo)
                .frame(width: 34, height: 34)
                .background(Color.orbitIndigo.opacity(0.12), in: Circle())

            Text(title)
                .font(.subheadline.weight(.semibold))

            Spacer()

            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
    }

    private var layerText: String {
        let current = store.bambuPrinterCurrentLayer.map(String.init) ?? "—"
        guard let total = store.bambuPrinterTotalLayers, total > 0 else { return current }
        return "\(current) of \(total)"
    }

    private var remainingText: String {
        guard let minutes = store.bambuPrinterRemainingMinutes else { return "—" }
        return bambuDurationText(minutes)
    }
}

private func bambuDurationText(_ minutes: Int) -> String {
    let safeMinutes = max(minutes, 0)
    let hours = safeMinutes / 60
    let remainder = safeMinutes % 60
    if hours == 0 { return "\(remainder)m" }
    if remainder == 0 { return "\(hours)h" }
    return "\(hours)h \(remainder)m"
}

#Preview {
    BambuPrinterView()
        .environmentObject(HomeStore.preview)
        .preferredColorScheme(.dark)
}
