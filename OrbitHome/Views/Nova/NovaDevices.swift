import SwiftUI
import UIKit

// MARK: - Sheets

/// Every destination a Nova screen can present. Content reuses the existing
/// control sheets, so commands keep their optimistic updates, toasts and
/// activity logging exactly as in OG.
enum NovaSheet: Identifiable {
    case leds
    case tableLEDs
    case rgbLight(entityID: String, title: String)
    case climate(entityID: String, title: String)
    case vacuum
    case media(entityID: String, title: String, showsRemote: Bool)
    case printer
    case bambuPrinter
    case energy
    case trackers
    case room(HomeRoom)
    case settings(OrbitSettingsDestination)

    var id: String {
        switch self {
        case .leds: "leds"
        case .tableLEDs: "table-leds"
        case .rgbLight(let entityID, _): "rgb-light-\(entityID)"
        case .climate(let entityID, _): "climate-\(entityID)"
        case .vacuum: "vacuum"
        case .media(let entityID, _, _): "media-\(entityID)"
        case .printer: "printer"
        case .bambuPrinter: "bambu-printer"
        case .energy: "energy"
        case .trackers: "trackers"
        case .room(let room): "room-\(room.id)"
        case .settings(let destination): "settings-\(destination.rawValue)"
        }
    }
}

private struct NovaSheetHost: ViewModifier {
    @EnvironmentObject private var store: HomeStore
    @Binding var sheet: NovaSheet?

    func body(content: Content) -> some View {
        content.sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .leds:
                    LEDControlSheet()
                case .tableLEDs:
                    LEDControlSheet(target: .tableLEDs)
                case .rgbLight(let entityID, let title):
                    RGBLightControlSheet(entityID: entityID, title: title)
                case .climate(let entityID, let title):
                    NovaACControlSheet(entityID: entityID, title: title)
                case .vacuum:
                    VacuumView()
                case .media(let entityID, let title, let showsRemote):
                    MediaPlayerSheet(entityID: entityID, title: title, showsRemote: showsRemote)
                case .printer:
                    PrinterStatusSheet()
                case .bambuPrinter:
                    BambuPrinterView()
                case .energy:
                    NavigationStack {
                        EnergyDashboardView(store: store)
                    }
                case .trackers:
                    TrackersSheet()
                case .room(let room):
                    NavigationStack {
                        NovaRoomDetailView(room: room, showsDoneButton: true)
                    }
                case .settings(let destination):
                    NovaSettingsDestinationSheet(destination: destination)
                }
            }
            .environmentObject(store)
            .environment(\.orbitPalette, store.selectedTheme.palette)
            .environment(\.orbitDesign, store.designMode)
        }
    }
}

extension View {
    func novaSheets(_ sheet: Binding<NovaSheet?>) -> some View {
        modifier(NovaSheetHost(sheet: sheet))
    }
}

/// Settings pages reachable from Home search open in place instead of
/// sending the person to another tab.
struct NovaSettingsDestinationSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    let destination: OrbitSettingsDestination

    var body: some View {
        NavigationStack {
            Group {
                switch destination {
                case .activity:
                    ActivityView(store: store, wrapsInNavigationStack: false)
                        .equatable()
                case .deviceHealth:
                    DeviceHealthView()
                case .energy:
                    EnergyDashboardView(store: store)
                case .editHome:
                    EditHomePageView()
                case .themes:
                    ThemePickerView()
                case .profileLocks:
                    ProfileLockSettingsView()
                case .entityMapping:
                    NovaConnectionPage()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
        }
    }
}

// MARK: - Device model

struct NovaDevice: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    let isActive: Bool
    let isAvailable: Bool
    var opensDetail = false
    var isWide = false
    var detailValue: String? = nil
    var progress: Double? = nil
    var iconAction: (() -> Void)? = nil
    let action: () -> Void
}

extension NovaDevice {
    var tile: NovaTile {
        NovaTile(
            title: title,
            subtitle: subtitle,
            symbol: symbol,
            tint: tint,
            isActive: isActive,
            isAvailable: isAvailable,
            opensDetail: opensDetail,
            isWide: isWide,
            detailValue: detailValue,
            progress: progress,
            iconAction: iconAction,
            action: action
        )
    }

    var glassTile: NovaGlassTile {
        NovaGlassTile(
            title: title,
            subtitle: subtitle,
            symbol: symbol,
            tint: tint,
            isActive: isActive,
            isAvailable: isAvailable,
            opensDetail: opensDetail,
            isWide: isWide,
            detailValue: detailValue,
            progress: progress,
            iconAction: iconAction,
            action: action
        )
    }
}

/// Builds Nova tiles from the same store helpers the OG dashboard and room
/// screens call. Titles, kiosk-only behaviors and actions mirror OG exactly.
@MainActor
struct NovaDevices {
    let store: HomeStore
    let present: (NovaSheet) -> Void
    /// Room pages set this to confirm before dispensing; without it the
    /// feeder tile is left out.
    var confirmDogFeeder: (() -> Void)? = nil

    private var isPad: Bool { Nova.isPad }

    // MARK: Home favorites

    func favorite(_ card: HomeCardID) -> NovaDevice {
        let catalog = store.catalog
        switch card {
        case .masterAC:
            return climate("Master AC", catalog.masterBedroomAC, .orbitTeal, id: card.id)
        case .livingAC:
            return climate("Living AC", catalog.livingRoomAC, .orbitTeal, id: card.id, allowsKioskQuickCool: true)
        case .sofaAC:
            return climate("Sofa AC", catalog.sofaAC, .orbitGold, id: card.id, allowsKioskQuickCool: true)
        case .masterTV:
            return media("Master TV", catalog.masterBedroomTV, .orbitGold, id: card.id)
        case .livingTV:
            return media("Living TV", catalog.livingRoomTV, .orbitPurple, id: card.id)
        case .vacuum:
            return vacuum(id: card.id)
        case .printer:
            return printer(id: card.id)
        case .bambuPrinter:
            return bambuPrinter(id: card.id)
        case .lamps:
            return lamps(id: card.id)
        case .leds:
            return leds(id: card.id)
        case .backboardLEDs:
            return entity("Backboard LEDs", catalog.alexBackboardLEDs, "lightspectrum.horizontal", .orbitIndigo, id: card.id)
        case .alexBatteryBoxLights:
            return entity("Battery Box Lights", catalog.alexBatteryBoxLights, "lightbulb.fill", .orbitGold, id: card.id)
        case .alexTableLEDs:
            return tableLEDs(id: card.id)
        case .bedroomAC:
            return climate("Bedroom AC", catalog.bedroomAC, .orbitTeal, id: card.id)
        case .alexPC:
            return media("Alex's PC", catalog.alexPCMediaPlayer, .orbitPurple, symbol: "desktopcomputer", id: card.id)
        case .miaAC:
            return climate(isPad ? "Mia AC" : "Room AC", catalog.miaAC, .orbitPurple, id: card.id)
        case .miaTV:
            return media(isPad ? "Mia TV" : "Room TV", catalog.miaTV, .orbitIndigo, id: card.id)
        case .miaLEDs:
            return rgbLight(
                isPad ? "Mia LEDs" : "Room LEDs",
                catalog.miaLEDs,
                id: card.id,
                friendlyName: "Mia's LEDs"
            )
        case .cleanMiaBedroom:
            return NovaDevice(
                id: card.id,
                title: "Clean My Room",
                subtitle: "Mia's bedroom",
                symbol: "sparkles",
                tint: .orbitTeal,
                isActive: store.vacuumState == "cleaning",
                isAvailable: store.vacuumIsAvailable
            ) {
                Task { await store.runScene(.cleanMiaBedroom) }
            }
        }
    }

    /// The kiosk hides the personal-only printer and PC cards, as in OG.
    func visibleFavorites(_ cards: [HomeCardID]) -> [HomeCardID] {
        isPad ? cards.filter { $0 != .printer && $0 != .alexPC } : cards
    }

    // MARK: Builders

    func climate(
        _ title: String,
        _ entityID: String,
        _ tint: Color,
        id: String? = nil,
        allowsKioskQuickCool: Bool = false
    ) -> NovaDevice {
        let quickCool = isPad && allowsKioskQuickCool
        let store = store
        return NovaDevice(
            id: id ?? entityID,
            title: title,
            subtitle: store.climateSubtitle(entityID),
            symbol: quickCool || store.climateIsOn(entityID) ? "snowflake" : "air.conditioner.horizontal",
            tint: tint,
            isActive: store.climateIsOn(entityID),
            isAvailable: store.climateIsAvailable(entityID),
            opensDetail: true,
            isWide: true,
            detailValue: store.climateIsOn(entityID)
                ? store.climateTargetTemperature(entityID).map { String(format: "%.0f°", $0) }
                : nil,
            iconAction: quickCool ? {
                Task { await store.activateKioskQuickCool(entityID: entityID, friendlyName: title) }
            } : nil
        ) {
            present(.climate(entityID: entityID, title: title))
        }
    }

    func media(
        _ title: String,
        _ entityID: String,
        _ tint: Color,
        symbol: String = "tv.fill",
        showsRemote: Bool = false,
        id: String? = nil
    ) -> NovaDevice {
        let store = store
        let isAlexPC = entityID == store.catalog.alexPCMediaPlayer
        return NovaDevice(
            id: id ?? entityID,
            title: title,
            subtitle: mediaSubtitle(entityID),
            symbol: symbol,
            tint: tint,
            isActive: store.mediaIsOn(entityID),
            isAvailable: store.mediaDisplayIsAvailable(entityID),
            opensDetail: true,
            isWide: true,
            iconAction: isAlexPC ? nil : {
                Task { await store.toggleMediaPower(entityID: entityID, friendlyName: title) }
            }
        ) {
            present(.media(entityID: entityID, title: title, showsRemote: showsRemote))
        }
    }

    func entity(
        _ title: String,
        _ entityID: String,
        _ symbol: String,
        _ tint: Color,
        id: String? = nil,
        friendlyName: String? = nil
    ) -> NovaDevice {
        let store = store
        let available = store.entityIsAvailable(entityID)
        return NovaDevice(
            id: id ?? entityID,
            title: title,
            subtitle: available ? (store.entityIsOn(entityID) ? "On" : "Off") : "Unavailable",
            symbol: symbol,
            tint: tint,
            isActive: store.entityIsOn(entityID),
            isAvailable: available
        ) {
            Task { await store.toggleEntity(entityID, friendlyName: friendlyName ?? title) }
        }
    }

    /// A colour strip: the icon toggles power, the tile opens the full
    /// light page, and the tile glows in the strip's live colour.
    func rgbLight(
        _ title: String,
        _ entityID: String,
        id: String? = nil,
        friendlyName: String? = nil
    ) -> NovaDevice {
        let store = store
        let snapshot = store.rgbLightSnapshot(entityID)
        let name = friendlyName ?? title
        let tint: Color = snapshot.isOn && !snapshot.isWhiteMode
            ? (snapshot.rgb.map(Color.init(ledRGB:)) ?? .orbitPurple)
            : .orbitPurple
        return NovaDevice(
            id: id ?? entityID,
            title: title,
            subtitle: store.rgbLightSubtitle(entityID),
            symbol: "lightspectrum.horizontal",
            tint: tint,
            isActive: snapshot.isOn,
            isAvailable: snapshot.isAvailable,
            opensDetail: true,
            iconAction: {
                Task { await store.setRGBLightPower(!snapshot.isOn, entityID: entityID, friendlyName: name) }
            }
        ) {
            present(.rgbLight(entityID: entityID, title: name))
        }
    }

    func lamps(id: String = "lamps") -> NovaDevice {
        let store = store
        return NovaDevice(
            id: id,
            title: "Lamps",
            subtitle: store.lampsSubtitle,
            symbol: store.lampsAreOn ? "lightbulb.fill" : "lightbulb",
            tint: .orbitGold,
            isActive: store.lampsAreOn,
            isAvailable: store.lampsAreAvailable
        ) {
            Task { await store.toggleLamps() }
        }
    }

    func leds(id: String = "leds") -> NovaDevice {
        let store = store
        return NovaDevice(
            id: id,
            title: "LEDs",
            subtitle: store.ledSubtitle,
            symbol: "lightspectrum.horizontal",
            tint: ledTint(store.ledSnapshot),
            isActive: store.ledsAreOn,
            isAvailable: store.ledsAreAvailable,
            opensDetail: true,
            iconAction: { Task { await store.toggleLEDs() } }
        ) {
            present(.leds)
        }
    }

    func tableLEDs(id: String = "table-leds") -> NovaDevice {
        let store = store
        let snapshot = store.ledSnapshot(for: .tableLEDs)
        return NovaDevice(
            id: id,
            title: "Table LEDs",
            subtitle: store.ledSubtitle(for: .tableLEDs),
            symbol: "lightspectrum.horizontal",
            tint: ledTint(snapshot),
            isActive: snapshot.isOn,
            isAvailable: snapshot.isAvailable,
            opensDetail: true,
            iconAction: { Task { await store.toggleLEDs(.tableLEDs) } }
        ) {
            present(.tableLEDs)
        }
    }

    func vacuum(id: String = "vacuum") -> NovaDevice {
        NovaDevice(
            id: id,
            title: "S40 Pro",
            subtitle: vacuumSubtitle,
            symbol: OrbitSymbols.vacuum,
            tint: .orbitIndigo,
            isActive: ["cleaning", "returning"].contains(store.vacuumState),
            isAvailable: store.vacuumIsAvailable,
            opensDetail: true,
            isWide: true,
            detailValue: store.vacuumBattery.map { "\($0)%" }
        ) {
            present(.vacuum)
        }
    }

    func bambuPrinter(id: String = "bambu") -> NovaDevice {
        NovaDevice(
            id: id,
            title: "3D Printer",
            subtitle: bambuSubtitle,
            symbol: "cube.fill",
            tint: .orbitIndigo,
            isActive: store.bambuPrinterIsPrinting || store.bambuPrinterIsPaused,
            isAvailable: store.bambuPrinterIsAvailable,
            opensDetail: true,
            isWide: true,
            progress: (store.bambuPrinterIsPrinting || store.bambuPrinterIsPaused)
                ? store.bambuPrinterProgress.map { Double($0) / 100 }
                : nil
        ) {
            present(.bambuPrinter)
        }
    }

    func printer(id: String = "printer") -> NovaDevice {
        NovaDevice(
            id: id,
            title: "Printer",
            subtitle: printerSubtitle,
            symbol: "printer.fill",
            tint: .orbitPurple,
            isActive: false,
            isAvailable: printerIsAvailable,
            opensDetail: true
        ) {
            present(.printer)
        }
    }

    func dogFeeder(confirm: @escaping () -> Void) -> NovaDevice {
        NovaDevice(
            id: "dog-feeder",
            title: "Dog Feeder",
            subtitle: store.dogFeederSubtitle,
            symbol: "pawprint.fill",
            tint: .orbitGold,
            isActive: false,
            isAvailable: store.dogFeederIsAvailable,
            action: confirm
        )
    }

    func scene(_ scene: SceneKind) -> NovaDevice {
        let store = store
        return NovaDevice(
            id: "scene-\(scene.id)",
            title: scene.title,
            subtitle: scene.subtitle,
            symbol: scene.symbol,
            tint: scene.orbitTint,
            isActive: false,
            isAvailable: store.sceneIsReady(scene)
        ) {
            Task { await store.runScene(scene) }
        }
    }

    /// LED tiles glow in the strip's actual color while it's on.
    private func ledTint(_ snapshot: LEDStateSnapshot) -> Color {
        guard snapshot.isOn, let rgb = snapshot.rgb else { return .orbitPurple }
        return Color(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }

    // MARK: Rooms

    /// Every control that belongs to a room, in the same order and with the
    /// same titles as the room screens.
    func roomDevices(_ room: HomeRoom) -> [NovaDevice] {
        let catalog = store.catalog
        switch room {
        case .livingRoom:
            return [
                climate("Living Room AC", catalog.livingRoomAC, .orbitTeal),
                climate("Sofa AC", catalog.sofaAC, .orbitGold),
                media("Living Room TV", catalog.livingRoomTV, .orbitPurple)
            ]
        case .alexBedroom:
            // Lights first, then the AC, the two small desk items, then the
            // printer and Apple TV (its tile keeps power reachable when off).
            var pc = media("Alex's PC", catalog.alexPCMediaPlayer, .orbitPurple, symbol: "desktopcomputer")
            pc.isWide = false
            return [
                lamps(),
                leds(),
                entity("Backboard LEDs", catalog.alexBackboardLEDs, "lightspectrum.horizontal", .orbitIndigo),
                entity("Battery Box Lights", catalog.alexBatteryBoxLights, "lightbulb.fill", .orbitGold),
                climate("Bedroom AC", catalog.bedroomAC, .orbitTeal),
                tableLEDs(),
                pc,
                bambuPrinter(),
                media("Apple TV", catalog.appleTV, .orbitIndigo, symbol: "appletv.fill")
            ]
        case .miaBedroom:
            return [
                rgbLight("Mia's LEDs", catalog.miaLEDs),
                climate("Mia's AC", catalog.miaAC, .orbitPurple),
                media("Mia's TV", catalog.miaTV, .orbitIndigo),
                scene(.cleanMiaBedroom)
            ]
        case .masterBedroom:
            return [
                climate("Master Bedroom AC", catalog.masterBedroomAC, .orbitTeal),
                media("Master Bedroom TV", catalog.masterBedroomTV, .orbitGold),
                scene(.masterAllOff),
                scene(.momGoodNight)
            ]
        case .laundryRoom:
            return [
                entity("Laundry Room Fan", catalog.laundryFan, "fan.fill", .orbitTeal),
                confirmDogFeeder.map { dogFeeder(confirm: $0) },
                vacuum()
            ].compactMap { $0 }
        case .cleaning:
            return [vacuum()]
        }
    }

    // MARK: Subtitles

    var vacuumSubtitle: String {
        guard store.vacuumIsAvailable else { return "Unavailable" }
        let state = store.vacuumState.replacingOccurrences(of: "_", with: " ").capitalized
        guard let battery = store.vacuumBattery else { return state }
        return "\(state) · \(battery)%"
    }

    var bambuSubtitle: String {
        guard store.bambuPrinterIsAvailable else { return "Unavailable" }
        guard store.bambuPrinterIsPrinting || store.bambuPrinterIsPaused else {
            return store.bambuPrinterStatusTitle
        }
        let progress = store.bambuPrinterProgress.map { "\($0)%" } ?? store.bambuPrinterStatusTitle
        guard let minutes = store.bambuPrinterRemainingMinutes else { return progress }
        let hours = minutes / 60
        let remainder = minutes % 60
        let time = hours > 0 ? "\(hours)h \(remainder)m" : "\(remainder)m"
        return "\(progress) · \(time) left"
    }

    var printerSubtitle: String {
        let black = store.numericValue(for: store.catalog.printerBlackInk)
        let color = store.numericValue(for: store.catalog.printerTriColorInk)
        switch (black, color) {
        case let (black?, color?): return "Black \(Int(black))% · Color \(Int(color))%"
        case let (black?, nil): return "Black \(Int(black))%"
        case let (nil, color?): return "Color \(Int(color))%"
        default: return "Unavailable"
        }
    }

    var printerIsAvailable: Bool {
        store.numericValue(for: store.catalog.printerBlackInk) != nil
            || store.numericValue(for: store.catalog.printerTriColorInk) != nil
    }

    func mediaSubtitle(_ entityID: String) -> String {
        if entityID == store.catalog.alexPCMediaPlayer, let override = store.alexPCStatusOverride { return override }
        guard store.mediaIsAvailable(entityID) else { return "Unavailable" }
        guard store.mediaIsOn(entityID) else { return "Off" }
        return store.mediaTitle(for: entityID, fallback: store.displayState(for: entityID))
    }
}

// MARK: - Grid

/// Bento grid: wide tiles (climate, media, printer, vacuum) span two columns.
struct NovaTileGrid: View {
    @Environment(\.novaClassic) private var classic
    let devices: [NovaDevice]

    var body: some View {
        NovaBentoLayout(
            minimumColumnWidth: Nova.isPad ? 180 : 150,
            maximumColumns: Nova.isPad ? 6 : 2,
            spacing: Nova.gridSpacing
        ) {
            ForEach(devices) { device in
                Group {
                    if Nova.isPad || classic {
                        device.tile
                    } else {
                        device.glassTile
                    }
                }
                .novaSpan(device.isWide ? 2 : 1)
            }
        }
    }
}
