import SwiftUI
import UIKit

// MARK: - Room summary

/// Live, presentation-only summary of a room built from existing store
/// accessors. It mirrors the floor plan's notion of an "active" room.
@MainActor
struct NovaRoomInfo {
    let room: HomeRoom
    let store: HomeStore

    struct Indicator: Identifiable {
        let id: String
        let symbol: String
        let isOn: Bool
    }

    var tint: Color {
        switch room {
        case .livingRoom: .orbitTeal
        case .alexBedroom: .orbitIndigo
        case .miaBedroom: .orbitPurple
        case .masterBedroom: .orbitGold
        case .laundryRoom: Color(red: 0.36, green: 0.62, blue: 1.0)
        case .cleaning: .orbitIndigo
        }
    }

    var temperature: Double? {
        let catalog = store.catalog
        switch room {
        case .livingRoom: return store.numericValue(for: catalog.livingRoomTemperature)
        case .alexBedroom: return store.numericValue(for: catalog.bedroomTemperature)
        case .miaBedroom: return store.numericValue(for: catalog.miaTemperature)
        case .masterBedroom:
            return store.masterBedroomEnvironmentIsConfigured
                ? store.numericValue(for: catalog.masterBedroomTemperature)
                : nil
        case .laundryRoom: return store.numericValue(for: catalog.laundryTemperature)
        case .cleaning: return nil
        }
    }

    var humidity: Double? {
        let catalog = store.catalog
        switch room {
        case .livingRoom: return store.numericValue(for: catalog.livingRoomHumidity)
        case .alexBedroom: return store.numericValue(for: catalog.bedroomHumidity)
        case .miaBedroom: return store.numericValue(for: catalog.miaHumidity)
        case .masterBedroom:
            return store.masterBedroomEnvironmentIsConfigured
                ? store.numericValue(for: catalog.masterBedroomHumidity)
                : nil
        case .laundryRoom: return store.numericValue(for: catalog.laundryHumidity)
        case .cleaning: return nil
        }
    }

    var indicators: [Indicator] {
        let catalog = store.catalog
        switch room {
        case .livingRoom:
            return [
                .init(id: "ac", symbol: "air.conditioner.horizontal", isOn: store.climateIsOn(catalog.livingRoomAC)),
                .init(id: "sofa", symbol: "sofa.fill", isOn: store.climateIsOn(catalog.sofaAC)),
                .init(id: "tv", symbol: "tv.fill", isOn: store.mediaIsOn(catalog.livingRoomTV))
            ]
        case .alexBedroom:
            return [
                .init(id: "lamps", symbol: "lightbulb.fill", isOn: store.lampsAreOn),
                .init(id: "leds", symbol: "lightspectrum.horizontal", isOn: store.ledsAreOn),
                .init(id: "backboard", symbol: "rectangle.split.3x1.fill", isOn: store.entityIsOn(catalog.alexBackboardLEDs)),
                .init(id: "battery", symbol: "battery.100percent", isOn: store.entityIsOn(catalog.alexBatteryBoxLights)),
                .init(id: "table", symbol: "table.furniture.fill", isOn: store.entityIsOn(catalog.alexTableLEDs)),
                .init(id: "ac", symbol: "air.conditioner.horizontal", isOn: store.acIsOn),
                .init(id: "appletv", symbol: "appletv.fill", isOn: store.appleTVIsOn)
            ]
        case .miaBedroom:
            return [
                .init(id: "ac", symbol: "air.conditioner.horizontal", isOn: store.climateIsOn(catalog.miaAC)),
                .init(id: "tv", symbol: "tv.fill", isOn: store.mediaIsOn(catalog.miaTV)),
                .init(id: "leds", symbol: "lightspectrum.horizontal", isOn: store.entityIsOn(catalog.miaLEDs))
            ]
        case .masterBedroom:
            return [
                .init(id: "ac", symbol: "air.conditioner.horizontal", isOn: store.climateIsOn(catalog.masterBedroomAC)),
                .init(id: "tv", symbol: "tv.fill", isOn: store.mediaIsOn(catalog.masterBedroomTV))
            ]
        case .laundryRoom:
            return [
                .init(id: "fan", symbol: "fan.fill", isOn: store.entityIsOn(catalog.laundryFan))
            ]
        case .cleaning:
            return [
                .init(
                    id: "vacuum",
                    symbol: OrbitSymbols.vacuum,
                    isOn: ["cleaning", "returning"].contains(store.vacuumState)
                )
            ]
        }
    }

    var activeCount: Int { indicators.filter(\.isOn).count }

    var summary: String {
        if room == .cleaning {
            guard store.vacuumIsAvailable else { return "Vacuum unavailable" }
            let state = store.vacuumState.replacingOccurrences(of: "_", with: " ").capitalized
            return store.vacuumBattery.map { "\(state) · \($0)%" } ?? state
        }
        let count = activeCount
        return count == 0 ? "All off" : "\(count) on"
    }

    var temperatureText: String {
        temperature.map { String(format: "%.1f°", $0) } ?? "—"
    }
}

// MARK: - Rooms tab

/// Rooms shows the 3D floor plan or the room cards, whichever is chosen in
/// Settings > Rooms View (3D by default). Tapping a room pushes its page,
/// with the usual back button returning to where you were.
struct NovaRoomsView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("nova.rooms.showsCards") private var showsCards = false
    @State private var path: [HomeRoom] = []
    @Namespace private var zoom

    private var columns: [GridItem] {
        Nova.isPad
            ? [GridItem(.adaptive(minimum: 300, maximum: 460), spacing: Nova.gridSpacing)]
            : [GridItem(.flexible())]
    }

    private var devicesOn: Int {
        HomeRoom.allCases
            .filter { $0 != .cleaning }
            .map { NovaRoomInfo(room: $0, store: store).activeCount }
            .reduce(0, +)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .topTrailing) {
                if showsCards {
                    ZStack {
                        NovaBackground(energy: 0.4)
                        VStack(alignment: .leading, spacing: 0) {
                            header
                                .padding(.horizontal, Nova.gutter)
                                .padding(.top, Nova.isPad ? 22 : 8)
                                .padding(.bottom, 8)
                            cards
                        }
                    }
                    .transition(.opacity)
                } else {
                    // The OG floor plan, embedded exactly as it is.
                    InteractiveRoomsPage { room in
                        path.append(room)
                    }
                    .transition(.opacity)
                }
            }
            .environment(\.novaClassic, true)
            .animation(Nova.isPad || reduced ? nil : Nova.fade, value: showsCards)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoom.self) { room in
                NovaRoomDetailView(room: room)
                    .novaZoomDestination(id: room, in: zoom, reduced: reduced || Nova.isPad || !showsCards)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                NovaEyebrow(text: "\(HomeRoom.allCases.count) spaces")
                Text("Rooms")
                    .font(.largeTitle.weight(.bold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
                Text(devicesOn == 0 ? "Everything is off" : "\(devicesOn) device\(devicesOn == 1 ? "" : "s") on around the home")
                    .font(.subheadline)
                    .foregroundStyle(Nova.secondaryText)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 8)
        }
    }

    private var cards: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: Nova.gridSpacing) {
                ForEach(Array(HomeRoom.allCases.enumerated()), id: \.element) { index, room in
                    NavigationLink(value: room) {
                        NovaRoomCard(info: NovaRoomInfo(room: room, store: store))
                    }
                    .buttonStyle(NovaPressStyle(scale: 0.975))
                    .novaZoomSource(id: room, in: zoom)
                    .novaAppear(index)
                }
            }
            .padding(.horizontal, Nova.gutter)
            .padding(.top, 10)
            .padding(.bottom, Nova.isPad ? 48 : 110)
            .frame(maxWidth: Nova.isPad ? 1_240 : .infinity)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }
}

struct NovaRoomCard: View {
    let info: NovaRoomInfo
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                NovaGlyph(
                    symbol: info.room.symbol,
                    tint: info.tint,
                    size: 46,
                    filled: info.activeCount > 0
                )
                Spacer(minLength: 16)
                Text(info.room.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(info.summary)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(info.activeCount > 0 ? info.tint : Nova.secondaryText)
                    .contentTransition(.numericText())
                    .padding(.top, 2)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                if info.room == .cleaning {
                    Image(systemName: "sparkles")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(info.tint)
                } else {
                    Text(info.temperatureText)
                        .font(Nova.display(36, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(reduced ? .identity : .numericText())
                    if let humidity = info.humidity {
                        Label("\(Int(humidity))%", systemImage: "humidity.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Nova.secondaryText)
                            .contentTransition(.numericText())
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 5) {
                    ForEach(info.indicators) { indicator in
                        Image(systemName: indicator.symbol)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(indicator.isOn ? info.tint.novaForeground : Nova.tertiaryText)
                            .frame(width: 22, height: 22)
                            .background(
                                indicator.isOn ? AnyShapeStyle(info.tint) : AnyShapeStyle(Color.white.opacity(0.06)),
                                in: Circle()
                            )
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityHidden(true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
        .novaSurface(
            radius: Nova.Radius.card,
            tint: info.activeCount > 0 ? info.tint : nil,
            tintStrength: 0.12,
            interactive: true
        )
        .animation(Nova.spring(reduced) ?? Nova.fade, value: info.activeCount)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(info.room.name), \(info.temperature == nil ? "" : info.temperatureText + ", ")\(info.summary)")
        .accessibilityHint("Opens the room")
    }
}

// MARK: - Room page

extension HomeRoom {
    /// Laundry and Cleaning have the redesigned page on iPhone; every other
    /// room, and the whole iPad kiosk, keeps the original one.
    var usesClassicNova: Bool {
        Nova.isPad || (self != .laundryRoom && self != .cleaning)
    }
}

/// One room's full page — used by the iPhone pager and by room sheets.
struct NovaRoomPage: View {
    @EnvironmentObject private var store: HomeStore
    let room: HomeRoom
    /// The iPhone pager already names the room in its header.
    var showsName = true
    let present: (NovaSheet) -> Void
    @State private var confirmsDogFeeder = false

    private var info: NovaRoomInfo { NovaRoomInfo(room: room, store: store) }
    private var devices: NovaDevices {
        NovaDevices(store: store, present: present) { confirmsDogFeeder = true }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                NovaRoomHero(info: info, showsName: showsName)
                content
            }
            .padding(.horizontal, room.usesClassicNova && !Nova.isPad ? Nova.classicGutter : Nova.gutter)
            .padding(.top, 8)
            .padding(.bottom, Nova.isPad ? 48 : 120)
            .frame(maxWidth: Nova.isPad ? 1_120 : .infinity)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .environment(\.novaClassic, room.usesClassicNova)
        .dogFeederConfirmation(isPresented: $confirmsDogFeeder)
    }

    /// Controls come first — the reason you opened the room — then the
    /// room's readings, camera and extras.
    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch room {
            case .cleaning:
                NovaVacuumCard { present(.vacuum) }
                NovaCleaningZones()
            default:
                NovaTileGrid(devices: devices.roomDevices(room))
            }

            switch room {
            case .livingRoom:
                LivingRoomCameraCard(entityID: store.catalog.livingRoomCamera)
            case .alexBedroom:
                if !Nova.isPad && store.appleTVIsOn {
                    NovaNowPlayingCard {
                        present(.media(entityID: store.catalog.appleTV, title: "Apple TV", showsRemote: false))
                    }
                }
            case .laundryRoom:
                NovaInkCard()
            default:
                EmptyView()
            }
        }
    }
}

/// A room presented on its own (from search or the kiosk board).
struct NovaRoomDetailView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    let room: HomeRoom
    var showsDoneButton = false
    @State private var sheet: NovaSheet?

    var body: some View {
        let info = NovaRoomInfo(room: room, store: store)
        ZStack {
            NovaBackground(energy: info.activeCount > 0 ? 0.7 : 0.25)
            RadialGradient(
                colors: [info.tint.opacity(0.26), .clear],
                center: UnitPoint(x: 0.5, y: -0.1),
                startRadius: 10,
                endRadius: 520
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            NovaRoomPage(room: room) { sheet = $0 }
        }
        // The redesigned pages already open with the room's name.
        .navigationTitle(room.usesClassicNova ? room.name : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The hero already names the room.
            ToolbarItem(placement: .principal) { EmptyView() }
            if showsDoneButton {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle(original: room.usesClassicNova)
                }
            }
        }
        .novaSheets($sheet)
    }
}

private struct NovaRoomHero: View {
    let info: NovaRoomInfo
    var showsName = true
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var store: HomeStore { info.store }

    private var humidityText: String {
        info.humidity.map { "\(Int($0))%" } ?? "—"
    }

    @ViewBuilder
    private var readings: some View {
        switch info.room {
        case .livingRoom:
            VStack(alignment: .leading, spacing: 8) {
                door(isAvailable: store.livingRoomBalconyDoorIsAvailable, isOpen: store.livingRoomBalconyDoorIsOpen, label: "Balcony door")
                NovaHeroReading(symbol: "humidity.fill", text: "\(humidityText) humidity", tint: .orbitTeal)
            }
        case .alexBedroom:
            // Temperature, humidity, light, balcony door and presence together.
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    NovaHeroReading(symbol: "humidity.fill", text: humidityText, tint: .orbitTeal)
                        .accessibilityLabel("Humidity \(humidityText)")
                    NovaHeroReading(
                        symbol: "sun.max.fill",
                        text: store.illuminance.map { "\(Int($0)) lx" } ?? "—",
                        tint: .orbitGold
                    )
                    .accessibilityLabel("Light level")
                }
                GridRow {
                    door(isAvailable: store.balconyDoorIsAvailable, isOpen: store.balconyDoorIsOpen, label: nil)
                        .accessibilityLabel("Balcony door")
                    NovaHeroReading(
                        symbol: store.bedroomPresenceIsAvailable
                            ? (store.bedroomPresenceIsDetected ? "person.fill" : "person")
                            : "exclamationmark.triangle.fill",
                        text: store.bedroomPresenceIsAvailable
                            ? (store.bedroomPresenceIsDetected ? "Occupied" : "Empty")
                            : "Unavailable",
                        tint: store.bedroomPresenceIsAvailable ? .orbitPurple : .red
                    )
                    .accessibilityLabel("Presence")
                }
            }
        default:
            if info.humidity != nil {
                NovaHeroReading(symbol: "humidity.fill", text: "\(humidityText) humidity", tint: .orbitTeal)
            }
        }
    }

    private func door(isAvailable: Bool, isOpen: Bool, label: String?) -> some View {
        let state = isAvailable ? (isOpen ? "Open" : "Closed") : "Unavailable"
        return NovaHeroReading(
            symbol: isAvailable ? (isOpen ? "door.left.hand.open" : "door.left.hand.closed") : "exclamationmark.triangle.fill",
            text: label.map { "\($0) \(state.lowercased())" } ?? state,
            tint: isAvailable ? (isOpen ? .orbitGold : .orbitTeal) : .red
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsName {
                HStack(alignment: .center, spacing: 14) {
                    NovaGlyph(symbol: info.room.symbol, tint: info.tint, size: 58, filled: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(info.room.name)
                            .font(.title.weight(.bold))
                            .tracking(-0.5)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        // The vacuum card right below says the same thing.
                        if Nova.isPad || info.room != .cleaning {
                            NovaCountBadge(
                                text: info.summary,
                                tint: info.activeCount > 0 ? info.tint : Nova.secondaryText
                            )
                        }
                    }
                    Spacer(minLength: 0)
                }
            }

            if info.room != .cleaning, info.temperature != nil || info.humidity != nil {
                // Readings sit beside the temperature, centred on it.
                HStack(alignment: .center, spacing: 20) {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(info.temperature.map { String(format: "%.1f", $0) } ?? "—")
                            .font(Nova.display(Nova.isPad ? 72 : 60, weight: .light))
                            .monospacedDigit()
                            .contentTransition(reduced ? .identity : .numericText())
                        Text("°")
                            .font(Nova.display(34, weight: .light))
                            .foregroundStyle(Nova.secondaryText)
                    }
                    .foregroundStyle(.white)
                    .fixedSize()

                    readings
                    Spacer(minLength: 0)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .scrollTransition(.animated) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.4)
                .scaleEffect(phase.isIdentity || Nova.isPad ? 1 : 0.96, anchor: .top)
        }
    }
}

/// One compact reading beside a room's temperature.
private struct NovaHeroReading: View {
    let symbol: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 20)
                .contentTransition(.symbolEffect(.replace))
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())
        }
    }
}

// MARK: - Room-specific cards

private struct NovaInkCard: View {
    @EnvironmentObject private var store: HomeStore

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                NovaGlyph(symbol: "printer.fill", tint: .orbitPurple, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("HP DeskJet 2700 Series")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(Nova.isPad
                        ? "Ink levels update through Home Assistant. Printer jobs and maintenance controls can be added later if the integration exposes them."
                        : "Ink levels")
                        .font(.caption)
                        .foregroundStyle(Nova.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: Nova.isPad ? 12 : 24) {
                NovaInkGauge(
                    title: "Black Ink",
                    level: store.numericValue(for: store.catalog.printerBlackInk),
                    tint: .white
                )
                NovaInkGauge(
                    title: "Tri-Color",
                    level: store.numericValue(for: store.catalog.printerTriColorInk),
                    tint: .orbitPurple
                )
            }
        }
        .novaCard(tint: .orbitPurple)
    }
}

struct NovaInkGauge: View {
    let title: String
    let level: Double?
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var progress: Double { min(max((level ?? 0) / 100, 0), 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text(level.map { "\(Int($0))%" } ?? "—")
                    .font(Nova.display(18))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(tint.gradient)
                        .frame(width: max(proxy.size.width * progress, level == nil ? 0 : 8))
                }
            }
            .frame(height: 10)
        }
        .frame(maxWidth: .infinity)
        .orbitInset(radius: Nova.Radius.control, padding: 14, opacity: 0.05)
        .animation(Nova.spring(reduced) ?? Nova.fade, value: progress)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(level.map { "\(Int($0)) percent" } ?? "unavailable")")
    }
}

struct NovaVacuumCard: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    let open: () -> Void

    private var battery: Double { Double(store.vacuumBattery ?? 0) / 100 }
    private var isWorking: Bool { ["cleaning", "returning"].contains(store.vacuumState) }

    var body: some View {
        Button {
            OrbitHaptics.tap()
            open()
        } label: {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: store.vacuumBattery == nil ? 0 : battery)
                        .stroke(
                            (battery < 0.2 ? Color.red : Color.orbitTeal).gradient,
                            style: StrokeStyle(lineWidth: 7, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Image(systemName: OrbitSymbols.vacuum)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.white)
                        .symbolEffect(.pulse, isActive: isWorking && !reduced && !Nova.isPad)
                }
                .frame(width: 78, height: 78)

                VStack(alignment: .leading, spacing: 4) {
                    NovaEyebrow(text: "Xiaomi S40 Pro")
                    Text(store.vacuumIsAvailable
                        ? store.vacuumState.replacingOccurrences(of: "_", with: " ").capitalized
                        : "Unavailable")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .contentTransition(.interpolate)
                    Text(store.vacuumBattery.map { "Battery \($0)%" } ?? "Battery —")
                        .font(.subheadline)
                        .foregroundStyle(Nova.secondaryText)
                        .contentTransition(.numericText())
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Nova.tertiaryText)
            }
            .novaCard(tint: .orbitIndigo, padding: 20)
            .contentShape(RoundedRectangle(cornerRadius: Nova.Radius.card, style: .continuous))
        }
        .buttonStyle(NovaPressStyle(scale: 0.98))
        .animation(Nova.spring(reduced) ?? Nova.fade, value: battery)
        .accessibilityLabel("Xiaomi S40 Pro, \(store.vacuumState), battery \(store.vacuumBattery.map { "\($0) percent" } ?? "unknown")")
        .accessibilityHint("Opens vacuum controls")
    }
}

struct NovaCleaningZones: View {
    @EnvironmentObject private var store: HomeStore

    private var columns: [GridItem] {
        Nova.isPad
            ? [GridItem(.adaptive(minimum: 200), spacing: 10)]
            : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NovaSectionHeader(title: Nova.isPad ? "Quick Cleaning Zones" : "Clean a Room", detail: Nova.isPad ? "Tap a zone to send the S40 Pro there" : nil)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(VacuumRoom.all) { room in
                    NovaZoneButton(room: room) {
                        Task { await store.cleanRooms([room]) }
                    }
                }
            }
        }
    }
}

private struct NovaZoneButton: View {
    let room: VacuumRoom
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            OrbitHaptics.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                NovaGlyph(symbol: room.symbol, tint: .orbitIndigo, size: 34)
                Text(room.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 2)
                Image(systemName: "play.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.orbitTeal)
                    .symbolEffect(.bounce, value: taps)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .novaSurface(radius: Nova.Radius.control, interactive: true)
            .contentShape(RoundedRectangle(cornerRadius: Nova.Radius.control, style: .continuous))
        }
        .buttonStyle(NovaPressStyle())
        .accessibilityLabel("Clean \(room.name)")
    }
}
