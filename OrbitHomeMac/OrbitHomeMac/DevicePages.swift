import AppKit
import SwiftUI

// MARK: - 3D printer (mirrors the iPhone's BambuPrinterView)

struct PrinterPage: View {
    @EnvironmentObject private var store: MacHomeStore

    private let trayColumns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        let printer = store.catalog.bambuPrinter
        VStack(alignment: .leading, spacing: 14) {
            PrinterHero()

            SectionTitle("Control")
            VStack(spacing: 0) {
                ToggleRow(title: "Chamber Light", symbol: "lightbulb.fill", entityIDs: [printer.chamberLight])
                RowDivider()
                ToggleRow(title: "Print Cooling Fan", symbol: "fan.fill", entityIDs: [printer.printCoolingFan])
            }
            .orbitCard()

            SectionTitle("Temperatures")
            HStack(spacing: 8) {
                temperatureChip("flame.fill", "Nozzle", printer.nozzleTemperature, printer.nozzleTargetTemperature, .orbitPurple)
                temperatureChip("rectangle.split.3x1.fill", "Bed", printer.bedTemperature, printer.bedTargetTemperature, .orbitGold)
            }

            SectionTitle("AMS Lite")
            HStack(spacing: 9) {
                Image(systemName: "arrow.down.to.line.compact")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.orbitTeal)
                    .frame(width: 26, height: 26)
                    .background(Color.orbitTeal.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("Active filament").font(.system(size: 12, weight: .semibold))
                    Text(store.printerActiveTray).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .orbitCard()
            LazyVGrid(columns: trayColumns, spacing: 8) {
                ForEach(Array([printer.amsTray1, printer.amsTray2, printer.amsTray3, printer.amsTray4].enumerated()), id: \.offset) { index, tray in
                    TrayCard(number: index + 1, filament: store.printerTrayName(tray))
                }
            }

            SectionTitle("Print Details")
            VStack(spacing: 0) {
                detailRow("Status", store.printerStatusTitle, "waveform.path.ecg")
                RowDivider()
                detailRow("Stage", store.printerStage, "gearshape.2.fill")
                RowDivider()
                detailRow("Layer", layerText, "square.3.layers.3d")
                RowDivider()
                detailRow("Remaining", remainingText, "clock.fill")
            }
            .orbitCard()
        }
    }

    private var layerText: String {
        let current = store.printerCurrentLayer.map(String.init) ?? "—"
        guard let total = store.printerTotalLayers, total > 0 else { return current }
        return "\(current) of \(total)"
    }

    private var remainingText: String {
        store.printerRemainingMinutes.map(durationText) ?? "—"
    }

    private func temperatureChip(_ symbol: String, _ label: String, _ current: String, _ target: String, _ color: Color) -> some View {
        let now = store.number(current).map { "\(Int($0.rounded()))°" } ?? "—"
        let goal = store.number(target).map { "\(Int($0.rounded()))°" } ?? "—"
        return HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(now) / \(goal)").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                Text("\(label) / target").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .orbitCard()
    }

    private func detailRow(_ title: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.orbitIndigo)
                .frame(width: 26, height: 26)
                .background(Color.orbitIndigo.opacity(0.14), in: Circle())
            Text(title).font(.system(size: 12, weight: .semibold))
            Spacer()
            Text(value).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

func durationText(_ minutes: Int) -> String {
    let hours = max(minutes, 0) / 60
    let rest = max(minutes, 0) % 60
    if hours == 0 { return "\(rest)m" }
    return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
}

private struct PrinterHero: View {
    @EnvironmentObject private var store: MacHomeStore
    @State private var artwork: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06))
                    if let artwork {
                        Image(nsImage: artwork).resizable().scaledToFit().padding(4)
                    } else {
                        Image(systemName: "printer.fill").font(.system(size: 24)).foregroundStyle(tint)
                    }
                }
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 3) {
                    Label(store.printerStatusTitle.uppercased(), systemImage: statusSymbol)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(tint)
                    Text(store.printerTaskName)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(2)
                    Text(store.printerStage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.printerProgress.map { "\($0)%" } ?? "—")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    if let minutes = store.printerRemainingMinutes, store.printerIsPrinting || store.printerIsPaused {
                        Text("\(durationText(minutes)) left").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
            ProgressView(value: Double(store.printerProgress ?? 0), total: 100)
                .tint(tint)
        }
        .padding(12)
        .orbitCard(tint: store.printerIsPrinting ? tint : nil)
        .opacity(store.printerIsAvailable ? 1 : 0.55)
        .task(id: store.printerCoverImagePath) {
            guard let path = store.printerCoverImagePath else {
                artwork = nil
                return
            }
            artwork = await store.loadArtwork(path: path)
        }
    }

    private var tint: Color {
        guard store.printerIsAvailable else { return .red }
        if store.printerIsPaused { return .orbitGold }
        return store.printerIsPrinting ? .orbitTeal : .orbitIndigo
    }

    private var statusSymbol: String {
        if !store.printerIsAvailable { return "exclamationmark.triangle.fill" }
        if store.printerIsPaused { return "pause.circle.fill" }
        return store.printerIsPrinting ? "waveform.path.ecg" : "checkmark.circle.fill"
    }
}

private struct TrayCard: View {
    let number: Int
    let filament: String

    private var isEmpty: Bool { ["empty", "unavailable", "unknown"].contains(filament.lowercased()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: isEmpty ? "circle.dashed" : "circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(isEmpty ? Color.secondary : Color.orbitTeal)
                Spacer()
                Text("TRAY \(number)").font(.system(size: 9.5, weight: .bold)).tracking(0.6).foregroundStyle(.secondary)
            }
            Text(filament)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .bottomLeading)
        }
        .padding(10)
        .orbitCard(tint: isEmpty ? nil : .orbitTeal)
    }
}

// MARK: - S40 Pro (mirrors the iPhone's VacuumView)

struct VacuumPage: View {
    @EnvironmentObject private var store: MacHomeStore
    @State private var selectedRooms: Set<VacuumRoom> = [VacuumRoom.all[0]]

    private let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

    var body: some View {
        let catalog = store.catalog
        let available = store.phase == .live && store.isAvailable(catalog.vacuum)
        let state = store.state(for: catalog.vacuum)?.state.lowercased() ?? ""
        let cleaning = state == "cleaning"

        VStack(alignment: .leading, spacing: 14) {
            // Status
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.08), lineWidth: 5)
                        Circle()
                            .trim(from: 0, to: min(max((store.number(catalog.vacuumBattery) ?? 0) / 100, 0), 1))
                            .stroke(Color.orbitIndigo, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "robotic.vacuum.fill").font(.system(size: 18)).foregroundStyle(.white)
                    }
                    .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.displayState(catalog.vacuum)).font(.system(size: 15, weight: .semibold))
                        Text("Battery \(store.percentText(catalog.vacuumBattery))").font(.system(size: 11)).foregroundStyle(.secondary)
                        Label("Map \(VacuumRoom.currentMapName)", systemImage: "map.fill")
                            .font(.system(size: 10.5)).foregroundStyle(Color.orbitIndigo)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 0) {
                    stat("chart.bar.fill", store.percentText(catalog.vacuumCleaningProgress), "Progress")
                    stat("square.dashed", store.number(catalog.vacuumCleaningArea).map { String(format: "%.0f m²", $0) } ?? "—", "Area")
                    stat("clock.fill", store.number(catalog.vacuumCleaningTime).map { "\(Int($0)) min" } ?? "—", "Time")
                }
                HStack(spacing: 6) {
                    commandButton("Start", "play.fill", .orbitTeal, "start", highlighted: !cleaning)
                    commandButton("Pause", "pause.fill", .orbitGold, "pause", highlighted: cleaning)
                    commandButton("Dock", "house.fill", .orbitIndigo, "return_to_base", highlighted: false)
                }
            }
            .padding(10)
            .orbitCard(tint: cleaning ? .orbitIndigo : nil)
            .opacity(available ? 1 : 0.45)
            .disabled(!available)

            // Cleaning settings
            SectionTitle("Cleaning Settings") {
                Text("Applied before the next clean").font(.system(size: 10)).foregroundStyle(.tertiary)
            }
            VStack(spacing: 0) {
                ForEach(Array(store.vacuumSettings.enumerated()), id: \.element.id) { index, setting in
                    if index > 0 { RowDivider() }
                    VacuumSettingRow(setting: setting)
                }
            }
            .orbitCard()

            // Rooms
            SectionTitle("Choose Rooms") {
                Text("\(selectedRooms.count) selected").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color.orbitIndigo)
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(VacuumRoom.all) { room in
                    let selected = selectedRooms.contains(room)
                    Button {
                        if selected { selectedRooms.remove(room) } else { selectedRooms.insert(room) }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: room.symbol).font(.system(size: 11))
                                .foregroundStyle(selected ? Color.black : Color.orbitIndigo).frame(width: 16)
                            Text(room.name).font(.system(size: 11.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
                                .foregroundStyle(selected ? Color.black : Color.primary)
                            Spacer(minLength: 0)
                            if selected {
                                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                            }
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 32)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.orbitIndigo.mix(with: .white, by: 0.35))
                            }
                        }
                        .orbitCard(cornerRadius: 9)
                    }
                    .buttonStyle(OrbitPressStyle())
                }
            }
            Button {
                Task { await store.cleanRooms(selectedRooms) }
            } label: {
                Label(selectedRooms.isEmpty ? "Choose Rooms" : "Clean Selected Rooms", systemImage: "sparkles")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background(Color.orbitIndigo, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(OrbitPressStyle())
            .disabled(selectedRooms.isEmpty || !available)
            .opacity(selectedRooms.isEmpty || !available ? 0.5 : 1)
        }
    }

    private func stat(_ symbol: String, _ value: String, _ label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Color.orbitIndigo)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                Text(label).font(.system(size: 9.5)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func commandButton(_ title: String, _ symbol: String, _ tint: Color, _ command: String, highlighted: Bool) -> some View {
        Button {
            Task { await store.vacuumCommand(command) }
        } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(highlighted ? Color.black : Color.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(highlighted ? tint : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(OrbitPressStyle())
        .help(title)
    }
}

private struct VacuumSettingRow: View {
    @EnvironmentObject private var store: MacHomeStore
    let setting: MacHomeStore.VacuumSetting

    var body: some View {
        let options = store.vacuumOptions(setting.entityID)
        let current = store.state(for: setting.entityID)?.state
        let available = store.phase == .live && store.isAvailable(setting.entityID) && !options.isEmpty
        HStack(spacing: 10) {
            Image(systemName: setting.symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(setting.tint)
                .frame(width: 26, height: 26)
                .background(setting.tint.opacity(0.14), in: Circle())
            Text(setting.title).font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 6)
            Menu {
                ForEach(options, id: \.self) { option in
                    Button {
                        Task { await store.setVacuumOption(option, setting: setting) }
                    } label: {
                        if option == current {
                            Label(MacHomeStore.optionName(option), systemImage: "checkmark")
                        } else {
                            Text(MacHomeStore.optionName(option))
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(available ? MacHomeStore.optionName(current ?? "") : "Unavailable")
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(available ? setting.tint : Color.secondary)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Color.white.opacity(0.07), in: Capsule())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(!available)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

// MARK: - LEDs (mirrors the iPhone's LEDControlSheet)

struct LEDPage: View {
    @EnvironmentObject private var store: MacHomeStore
    let target: LEDTarget
    @State private var brightness = 1.0
    @State private var look = LEDPreset.white
    @State private var isEditing = false

    var body: some View {
        let snapshot = store.ledSnapshot(target)
        let available = store.phase == .live && snapshot.isAvailable
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                ToggleRow(title: target.title, symbol: "lightspectrum.horizontal", entityIDs: [store.ledEntityID(target)])
                    .padding(.horizontal, -10)

                Divider().opacity(0.4)

                HStack {
                    Label("Brightness", systemImage: "sun.min.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("\(Int((brightness * 100).rounded()))%")
                        .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                }
                Slider(value: $brightness, in: 0.05...1) { editing in
                    isEditing = editing
                    if !editing {
                        Task { await store.setLEDs(brightness: brightness, rgb: look.rgb, target: target) }
                    }
                }
                .tint(look.swatch)
            }
            .padding(10)
            .orbitCard(tint: snapshot.isOn ? look.swatch : nil)

            SectionTitle("Colour")
            HStack(spacing: 0) {
                ForEach(LEDPreset.all) { preset in
                    Button {
                        look = preset
                        Task { await store.setLEDs(brightness: brightness, rgb: preset.rgb, target: target) }
                    } label: {
                        VStack(spacing: 6) {
                            Circle()
                                .fill(preset.swatch.gradient)
                                .frame(width: 32, height: 32)
                                .overlay {
                                    if preset.id == look.id {
                                        Circle().stroke(.white, lineWidth: 2).padding(-4)
                                    }
                                }
                                .shadow(color: preset.swatch.opacity(0.4), radius: 6)
                            Text(preset.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(preset.id == look.id ? Color.primary : Color.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(OrbitPressStyle())
                    .help("Set \(target.shortTitle) to \(preset.name)")
                }
            }
            .padding(.vertical, 8)
            .orbitCard()
        }
        .opacity(available ? 1 : 0.45)
        .disabled(!available)
        .onAppear { sync(snapshot) }
        .onChange(of: snapshot) { _, new in
            if !isEditing { sync(new) }
        }
    }

    private func sync(_ snapshot: LEDStateSnapshot) {
        guard snapshot.isAvailable else { return }
        if let level = snapshot.brightness { brightness = min(max(level, 0.05), 1) }
        if let rgb = snapshot.rgb { look = LEDPreset.closest(to: rgb) ?? .custom(rgb) }
    }
}

private extension LEDPreset {
    var swatch: Color {
        Color(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }
}
