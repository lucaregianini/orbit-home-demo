import SwiftUI

// MARK: - Room page

struct RoomPage: View {
    @EnvironmentObject private var store: MacHomeStore
    let room: HomeRoom
    @Binding var route: PanelRoute?

    var body: some View {
        let catalog = store.catalog
        VStack(alignment: .leading, spacing: 10) {
            switch room {
            case .livingRoom:
                ConditionsStrip(temperature: catalog.livingRoomTemperature, humidity: catalog.livingRoomHumidity, door: catalog.livingRoomBalconyDoor)
                ClimateCard(entityID: catalog.livingRoomAC, title: "Living AC")
                ClimateCard(entityID: catalog.sofaAC, title: "Sofa AC")
                MediaRow(title: "Living TV", symbol: "tv.fill", entityID: catalog.livingRoomTV)
                CleanRoomRow(roomID: 2)

            case .alexBedroom:
                ConditionsStrip(temperature: catalog.bedroomTemperature, humidity: catalog.bedroomHumidity, door: catalog.balconyDoor)
                VStack(spacing: 0) {
                    ToggleRow(title: "Lamps", symbol: "lightbulb.fill", entityIDs: [catalog.bulbOne, catalog.bulbTwo])
                    RowDivider()
                    ToggleRow(title: "LEDs", symbol: "lightspectrum.horizontal", entityIDs: [catalog.bedroomLEDs], ledTarget: .bedroomLEDs, route: $route)
                    RowDivider()
                    ToggleRow(title: "Backboard LEDs", symbol: "lightspectrum.horizontal", entityIDs: [catalog.alexBackboardLEDs])
                    RowDivider()
                    ToggleRow(title: "Table LEDs", symbol: "lightspectrum.horizontal", entityIDs: [catalog.alexTableLEDs], ledTarget: .tableLEDs, route: $route)
                    RowDivider()
                    ToggleRow(title: "Battery Box Lights", symbol: "battery.100percent.bolt", entityIDs: [catalog.alexBatteryBoxLights])
                }
                .orbitCard()
                ClimateCard(entityID: catalog.bedroomAC, title: "Bedroom AC")
                MediaRow(title: "Apple TV", symbol: "appletv.fill", entityID: catalog.appleTV, showsPlayPause: true)
                CleanRoomRow(roomID: 1)

            case .miaBedroom:
                ConditionsStrip(temperature: catalog.miaTemperature, humidity: catalog.miaHumidity)
                ToggleRow(title: "Mia's LEDs", symbol: "lightspectrum.horizontal", entityIDs: [catalog.miaLEDs])
                    .orbitCard()
                ClimateCard(entityID: catalog.miaAC, title: "Mia's AC")
                MediaRow(title: "Mia's TV", symbol: "tv.fill", entityID: catalog.miaTV)
                CleanRoomRow(roomID: 5)

            case .masterBedroom:
                if !catalog.masterBedroomTemperature.isEmpty {
                    ConditionsStrip(temperature: catalog.masterBedroomTemperature, humidity: catalog.masterBedroomHumidity)
                }
                ClimateCard(entityID: catalog.masterBedroomAC, title: "Master AC")
                MediaRow(title: "Master TV", symbol: "tv.fill", entityID: catalog.masterBedroomTV)

            case .laundryRoom:
                ConditionsStrip(temperature: catalog.laundryTemperature, humidity: catalog.laundryHumidity)
                ToggleRow(title: "Laundry Fan", symbol: "fan.fill", entityIDs: [catalog.laundryFan])
                    .orbitCard()
                CleanRoomRow(roomID: 6)

            case .cleaning:
                VacuumPage()
            }
        }
    }
}

struct RowDivider: View {
    var body: some View {
        Divider().opacity(0.4).padding(.leading, 42)
    }
}

// MARK: - Rows

private struct RowIcon: View {
    let symbol: String
    let isActive: Bool
    var color: Color = .orbitTeal

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isActive ? Color.black : color)
            .frame(width: 26, height: 26)
            .background(isActive ? color : color.opacity(0.14), in: Circle())
    }
}

/// Plain rows toggle from anywhere. Rows with their own page (LED strips)
/// open it from the row and toggle from the icon or the switch.
struct ToggleRow: View {
    @EnvironmentObject private var store: MacHomeStore
    let title: String
    let symbol: String
    let entityIDs: [String]
    var ledTarget: LEDTarget? = nil
    var route: Binding<PanelRoute?>? = nil

    var body: some View {
        let available = store.phase == .live && entityIDs.contains(where: store.isAvailable)
        let isOn = entityIDs.contains(where: store.isOn)
        HStack(spacing: 8) {
            if let ledTarget, let route {
                // Rows with a page: icon toggles, the rest of the row opens the page.
                Button(action: toggle) {
                    RowIcon(symbol: symbol, isActive: isOn && available)
                        .contentShape(Circle())
                }
                .buttonStyle(OrbitPressStyle())
                .help("Turn \(title) \(isOn ? "off" : "on")")
                .padding(.trailing, 2)  // match the 10 pt icon-to-title gap of plain rows

                Button {
                    route.wrappedValue = .led(ledTarget)
                } label: {
                    HStack(spacing: 10) {
                        label(available: available, isOn: isOn)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(OrbitPressStyle())
                .help("Open \(title): brightness and colour")
            } else {
                Button(action: toggle) {
                    HStack(spacing: 10) {
                        RowIcon(symbol: symbol, isActive: isOn && available)
                        label(available: available, isOn: isOn)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(OrbitPressStyle())
                .help("Turn \(title) \(isOn ? "off" : "on")")
            }

            Button(action: toggle) {
                Toggle("", isOn: .constant(isOn))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(.orbitTeal)
                    .labelsHidden()
                    .allowsHitTesting(false)
                    .contentShape(Rectangle())
            }
            .buttonStyle(OrbitPressStyle())
            .help("Turn \(title) \(isOn ? "off" : "on")")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .opacity(available ? 1 : 0.45)
        .disabled(!available)
    }

    private func toggle() {
        Task { await store.toggle(entityIDs, name: title) }
    }

    private func label(available: Bool, isOn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Text(subtitle(available: available, isOn: isOn))
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func subtitle(available: Bool, isOn: Bool) -> String {
        guard available else { return "Unavailable" }
        if let ledTarget { return store.ledSubtitle(ledTarget) }
        return isOn ? "On" : "Off"
    }
}

struct MediaRow: View {
    @EnvironmentObject private var store: MacHomeStore
    let title: String
    let symbol: String
    let entityID: String
    var showsPlayPause = false

    var body: some View {
        let available = store.phase == .live && store.isAvailable(entityID)
        let isOn = store.isOn(entityID)
        HStack(spacing: 10) {
            RowIcon(symbol: symbol, isActive: isOn && available, color: .orbitIndigo)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if showsPlayPause && isOn {
                Button {
                    Task { await store.mediaPlayPause(entityID) }
                } label: {
                    Image(systemName: store.state(for: entityID)?.state == "playing" ? "pause.fill" : "play.fill")
                        .frame(width: 26, height: 26)
                        .orbitCard(cornerRadius: 8)
                }
                .buttonStyle(OrbitPressStyle())
                .help("Play / pause")
            }
            PowerButton(isOn: isOn) {
                Task { await store.toggleMedia(entityID, name: title) }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .orbitCard()
        .opacity(available ? 1 : 0.45)
        .disabled(!available)
    }

    private var subtitle: String {
        guard store.isAvailable(entityID) else { return "Unavailable" }
        let media = store.state(for: entityID)
        if store.isOn(entityID), let title = media?.attribute("media_title") ?? media?.attribute("app_name") {
            return title
        }
        return store.displayState(entityID)
    }
}

struct PowerButton: View {
    let isOn: Bool
    var tint: Color = .orbitTeal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "power")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(isOn ? Color.black : Color.primary)
                .frame(width: 28, height: 28)
                .background(isOn ? tint : Color.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(OrbitPressStyle())
        .help(isOn ? "Turn off" : "Turn on")
    }
}

private struct CleanRoomRow: View {
    @EnvironmentObject private var store: MacHomeStore
    let roomID: Int

    var body: some View {
        if let room = VacuumRoom.all.first(where: { $0.id == roomID }) {
            let available = store.phase == .live && store.isAvailable(store.catalog.vacuum)
            Button {
                Task { await store.cleanRoom(room) }
            } label: {
                HStack(spacing: 10) {
                    RowIcon(symbol: "robotic.vacuum.fill", isActive: false, color: .orbitGold)
                    Text("Clean this room").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("S40 Pro · \(store.displayState(store.catalog.vacuum))")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .orbitCard()
            }
            .buttonStyle(OrbitPressStyle())
            .opacity(available ? 1 : 0.45)
            .disabled(!available)
        }
    }
}

// MARK: - Climate

struct ClimateCard: View {
    @EnvironmentObject private var store: MacHomeStore
    let entityID: String
    let title: String

    var body: some View {
        let available = store.phase == .live && store.isAvailable(entityID)
        let mode = store.climateMode(entityID)
        let isOn = available && mode != "off"
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    Task { await store.toggleClimatePower(entityID, name: title) }
                } label: {
                    RowIcon(symbol: "air.conditioner.horizontal", isActive: isOn)
                        .contentShape(Circle())
                }
                .buttonStyle(OrbitPressStyle())
                .help(isOn ? "Turn \(title) off" : "Turn \(title) on")
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12, weight: .semibold))
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                PowerButton(isOn: isOn) {
                    Task { await store.setClimateMode(isOn ? "off" : "cool", entityID: entityID, name: title) }
                }
            }

            HStack(spacing: 8) {
                stepButton("minus", delta: -1)
                Text(store.climateTarget(entityID).map(MacHomeStore.formatTemperature) ?? "—")
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: store.climateTarget(entityID))
                stepButton("plus", delta: 1)
            }
            .opacity(isOn ? 1 : 0.5)

            HStack(spacing: 6) {
                ForEach(store.climateModes(entityID).filter { $0 != "off" }, id: \.self) { option in
                    let selected = option == mode
                    Button {
                        Task { await store.setClimateMode(option, entityID: entityID, name: title) }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: Self.symbol(for: option)).font(.system(size: 12, weight: .semibold))
                            Text(MacHomeStore.displayName(option)).font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(selected ? Color.black : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(selected ? Self.color(for: option) : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(OrbitPressStyle())
                    .help("Set to \(MacHomeStore.displayName(option))")
                }
            }

            let fanModes = store.climateFanModes(entityID)
            if !fanModes.isEmpty {
                let currentFan = store.climateFanMode(entityID)
                HStack(spacing: 6) {
                    Image(systemName: "fan.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.orbitPurple)
                        .help("Fan speed")
                    ForEach(fanModes, id: \.self) { fan in
                        let selected = fan == currentFan
                        Button {
                            Task { await store.setFanMode(fan, entityID: entityID, name: title) }
                        } label: {
                            Text(MacHomeStore.displayName(fan))
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .foregroundStyle(selected ? Color.black : Color.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(selected ? Color.orbitPurple : Color.white.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(OrbitPressStyle())
                        .help("Fan \(MacHomeStore.displayName(fan))")
                    }
                }
                .opacity(isOn ? 1 : 0.5)
            }
        }
        .padding(10)
        .orbitCard(tint: isOn ? .orbitTeal : nil)
        .opacity(available ? 1 : 0.45)
        .disabled(!available)
    }

    private var subtitle: String {
        var text = store.climateSubtitle(entityID)
        if let current = store.climateCurrent(entityID) {
            text += " · Room \(MacHomeStore.formatTemperature(current))"
        }
        return text
    }

    private func stepButton(_ symbol: String, delta: Double) -> some View {
        Button {
            guard let target = store.climateTarget(entityID) else { return }
            let step = store.climateStep(entityID)
            let range = store.climateRange(entityID)
            let next = min(max(target + delta * step, range.lowerBound), range.upperBound)
            guard next != target else { return }
            Task { await store.setTemperature(next, entityID: entityID, name: title) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 36, height: 30)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(OrbitPressStyle())
        .help(delta > 0 ? "Warmer" : "Cooler")
    }

    static func symbol(for mode: String) -> String {
        switch mode {
        case "cool": "snowflake"
        case "heat": "sun.max.fill"
        case "dry": "drop.fill"
        case "fan_only": "fan.fill"
        case "auto", "heat_cool": "arrow.triangle.2.circlepath"
        default: "circle"
        }
    }

    static func color(for mode: String) -> Color {
        switch mode {
        case "cool": .orbitTeal
        case "heat": .orbitGold
        case "dry": .orbitIndigo
        default: .orbitPurple
        }
    }
}
