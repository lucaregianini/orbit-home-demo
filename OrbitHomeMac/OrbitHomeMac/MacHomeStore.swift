import AppKit
import Foundation
import SwiftUI

enum MacConnectionPhase: Equatable {
    case needsSetup
    case connecting
    case live
    case offline(String)

    var title: String {
        switch self {
        case .needsSetup: "Setup needed"
        case .connecting: "Connecting"
        case .live: "Live"
        case .offline: "Offline"
        }
    }
}

/// One favourite tile in the panel, mirroring Alex's iPhone favourites.
struct MacFavorite: Identifiable {
    enum Kind {
        case toggle([String])
        case led(LEDTarget)
        case climate(String)
        case pc
        case printer
    }

    let id: String
    let title: String
    let symbol: String
    let kind: Kind
}

/// Live Home Assistant state for the Mac menu-bar panel. Modelled on the Watch's
/// `WatchHomeStore`: talks to HA directly, tracked entities only, optimistic
/// updates with refresh-on-failure, and coalesced WebSocket batches.
@MainActor
final class MacHomeStore: ObservableObject {
    @Published private(set) var states: [String: HAEntityState] = [:]
    @Published private(set) var phase: MacConnectionPhase = .needsSetup
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var configuredURL: String?
    @Published var message: String?
    @Published var messageIsError = false

    let catalog = EntityCatalog()

    private var token: String?
    private let socket = HomeAssistantSocket()
    private var pendingStates: [String: HAEntityState] = [:]
    private var flushTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var reconnectAttempt = 0
    private var messageTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    /// Debug layout snapshots only; keeps the network out of the way.
    private var isDemo = false

    init() {
        if let saved = MacKeychain.loadConnection() {
            configuredURL = saved.baseURL
            token = saved.token
            phase = .connecting
        }
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.reconnect() }
        })
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.suspend() }
        })
        Task { await reconnect() }
    }

    var isConfigured: Bool { configuredURL != nil && token != nil }

    // MARK: - Connection

    /// Checks the URL + token against HA before saving them to the Keychain.
    func saveConnection(baseURL: String, token newToken: String) async throws {
        let api = try HomeAssistantAPI(baseURL: baseURL, token: newToken)
        _ = try await api.fetchStates()
        try MacKeychain.saveConnection(baseURL: api.baseURL.absoluteString, token: api.token)
        configuredURL = api.baseURL.absoluteString
        token = api.token
        states = [:]
        await reconnect()
    }

    func forgetConnection() async {
        await suspend()
        MacKeychain.deleteConnection()
        configuredURL = nil
        token = nil
        states = [:]
        phase = .needsSetup
    }

    func reconnect() async {
        reconnectTask?.cancel()
        guard !isDemo else { return }
        guard let api = makeAPI() else {
            phase = .needsSetup
            return
        }
        if phase != .live { phase = .connecting }
        await refresh()
        guard case .live = phase else {
            scheduleReconnect()
            return
        }
        do {
            try await socket.connect(
                baseURL: api.baseURL,
                token: api.token,
                trackedEntityIDs: trackedEntityIDs,
                onConnected: { [weak self] in
                    Task { @MainActor [weak self] in self?.socketConnected() }
                },
                onState: { [weak self] state in
                    Task { @MainActor [weak self] in self?.enqueue(state) }
                },
                onDisconnected: { [weak self] reason in
                    Task { @MainActor [weak self] in self?.socketDropped(reason) }
                }
            )
        } catch {
            phase = .offline(error.localizedDescription)
            scheduleReconnect()
        }
    }

    private func suspend() async {
        reconnectTask?.cancel()
        await socket.disconnect()
    }

    private func socketConnected() {
        reconnectAttempt = 0
        phase = .live
        // Catch anything that changed between the REST snapshot and the subscription.
        Task { await refresh() }
    }

    private func socketDropped(_ reason: String) {
        phase = .offline(reason)
        scheduleReconnect()
    }

    private func scheduleReconnect() {
        reconnectTask?.cancel()
        let delays: [Double] = [2, 5, 10, 30, 60]
        let delay = delays[min(reconnectAttempt, delays.count - 1)]
        reconnectAttempt += 1
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.reconnect()
        }
    }

    func refresh() async {
        guard !isDemo, !isRefreshing, let api = makeAPI() else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let tracked = trackedEntityIDs
            let live = try await api.fetchStates().filter { tracked.contains($0.entityID) }
            states = Dictionary(live.map { ($0.entityID, $0) }, uniquingKeysWith: { _, new in new })
            phase = .live
            lastUpdated = Date()
        } catch {
            phase = .offline(error.localizedDescription)
        }
    }

    /// WebSocket events are merged into one published assignment per short window,
    /// never one SwiftUI invalidation per event.
    private func enqueue(_ state: HAEntityState) {
        pendingStates[state.entityID] = state
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            self?.flushPending()
        }
    }

    private func flushPending() {
        flushTask = nil
        guard !pendingStates.isEmpty else { return }
        var updated = states
        for (id, state) in pendingStates { updated[id] = state }
        pendingStates.removeAll(keepingCapacity: true)
        states = updated
        lastUpdated = Date()
    }

    private func makeAPI() -> HomeAssistantAPI? {
        guard let configuredURL, let token else { return nil }
        return try? HomeAssistantAPI(baseURL: configuredURL, token: token)
    }

    // MARK: - State helpers

    func state(for entityID: String) -> HAEntityState? { states[entityID] }

    func isAvailable(_ entityID: String) -> Bool {
        guard !entityID.isEmpty, let value = state(for: entityID)?.state else { return false }
        return !["unavailable", "unknown"].contains(value)
    }

    func isOn(_ entityID: String) -> Bool {
        guard let value = state(for: entityID)?.state else { return false }
        if entityID.hasPrefix("media_player.") {
            return !["off", "standby", "unavailable", "unknown"].contains(value)
        }
        return state(for: entityID)?.isOn == true
    }

    func number(_ entityID: String) -> Double? { state(for: entityID)?.numericState }

    func displayState(_ entityID: String) -> String {
        guard isAvailable(entityID), let raw = state(for: entityID)?.state else { return "Unavailable" }
        return Self.displayName(raw)
    }

    static func displayName(_ raw: String) -> String {
        switch raw.lowercased() {
        case "on": "On"
        case "off": "Off"
        case "fan_only": "Fan"
        case "heat_cool": "Auto"
        case "not_home": "Away"
        default: raw.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    func temperatureText(_ entityID: String) -> String {
        number(entityID).map { String(format: "%.1f°", $0) } ?? "—"
    }

    func percentText(_ entityID: String) -> String {
        number(entityID).map { "\(Int($0.rounded()))%" } ?? "—"
    }

    func doorText(_ entityID: String) -> String {
        guard isAvailable(entityID) else { return "—" }
        return state(for: entityID)?.state == "on" ? "Open" : "Closed"
    }

    // MARK: Climate

    func climateMode(_ entityID: String) -> String { state(for: entityID)?.state ?? "off" }

    func climateModes(_ entityID: String) -> [String] {
        let modes = state(for: entityID)?.attributes["hvac_modes"]?.stringArrayValue ?? []
        return modes.isEmpty ? ["off", "cool", "heat", "dry", "fan_only"] : modes
    }

    func climateTarget(_ entityID: String) -> Double? {
        state(for: entityID)?.numberAttribute("temperature")
    }

    func climateCurrent(_ entityID: String) -> Double? {
        state(for: entityID)?.numberAttribute("current_temperature")
    }

    func climateStep(_ entityID: String) -> Double {
        state(for: entityID)?.numberAttribute("target_temp_step") ?? 1
    }

    func climateRange(_ entityID: String) -> ClosedRange<Double> {
        let low = state(for: entityID)?.numberAttribute("min_temp") ?? 16
        let high = state(for: entityID)?.numberAttribute("max_temp") ?? 30
        return low...max(low, high)
    }

    func climateSubtitle(_ entityID: String) -> String {
        guard isAvailable(entityID) else { return "Unavailable" }
        let mode = climateMode(entityID)
        guard mode != "off" else { return "Off" }
        if let target = climateTarget(entityID) {
            return "\(Self.displayName(mode)) · \(Int(target.rounded()))°"
        }
        return Self.displayName(mode)
    }

    func climateFanMode(_ entityID: String) -> String? {
        state(for: entityID)?.attribute("fan_mode")
    }

    func climateFanModes(_ entityID: String) -> [String] {
        state(for: entityID)?.attributes["fan_modes"]?.stringArrayValue ?? []
    }

    // MARK: LEDs (same semantics as HomeStore's ledSnapshot / setLEDs)

    func ledEntityID(_ target: LEDTarget) -> String {
        switch target {
        case .bedroomLEDs: catalog.bedroomLEDs
        case .tableLEDs: catalog.alexTableLEDs
        }
    }

    func ledSnapshot(_ target: LEDTarget) -> LEDStateSnapshot {
        let entityID = ledEntityID(target)
        guard isAvailable(entityID), let led = state(for: entityID) else { return .unavailable }
        let brightness: Double?
        if let raw = led.numberAttribute("brightness") {
            brightness = min(max(raw / 255, 0), 1)
        } else if let pct = led.numberAttribute("brightness_pct") {
            brightness = min(max(pct / 100, 0), 1)
        } else {
            brightness = nil
        }
        return LEDStateSnapshot(isAvailable: true, isOn: led.isOn, brightness: brightness, rgb: Self.ledRGB(led))
    }

    func ledSubtitle(_ target: LEDTarget) -> String {
        let snapshot = ledSnapshot(target)
        guard snapshot.isAvailable else { return "Unavailable" }
        guard snapshot.isOn else { return "Off" }
        let color = snapshot.rgb.map { LEDPreset.closest(to: $0)?.name ?? "Custom" }
        let level = snapshot.brightness.map { "\(Int(($0 * 100).rounded()))%" }
        return [color, level].compactMap { $0 }.joined(separator: " · ").nilIfEmpty ?? "On"
    }

    func setLEDs(brightness: Double, rgb: LEDRGBColor, target: LEDTarget) async {
        let entityID = ledEntityID(target)
        guard isAvailable(entityID) else { return }
        let level = min(max(brightness, 0.01), 1)
        let color: JSONValue = .array([.number(Double(rgb.red)), .number(Double(rgb.green)), .number(Double(rgb.blue))])
        setOptimistic(entityID, state: "on")
        setOptimistic(entityID, attribute: "brightness", value: .number((level * 255).rounded()))
        setOptimistic(entityID, attribute: "rgb_color", value: color)
        if await execute("light", "turn_on", [
            "entity_id": .string(entityID),
            "brightness_pct": .number((level * 100).rounded()),
            "rgb_color": color
        ]) {
            show("\(target.shortTitle) updated")
        }
    }

    private static func ledRGB(_ state: HAEntityState) -> LEDRGBColor? {
        for key in ["rgb_color", "rgbw_color", "rgbww_color"] {
            if let rgb = state.attributes[key]?.doubleArrayValue, rgb.count >= 3 {
                return LEDRGBColor(red: Int(rgb[0].rounded()), green: Int(rgb[1].rounded()), blue: Int(rgb[2].rounded()))
            }
        }
        guard let hs = state.attributes["hs_color"]?.doubleArrayValue, hs.count >= 2 else { return nil }
        let hue = (hs[0].truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let chroma = min(max(hs[1] / 100, 0), 1)
        let x = chroma * (1 - abs(hue.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Double, Double, Double)
        switch hue {
        case 0..<1: (r, g, b) = (chroma, x, 0)
        case 1..<2: (r, g, b) = (x, chroma, 0)
        case 2..<3: (r, g, b) = (0, chroma, x)
        case 3..<4: (r, g, b) = (0, x, chroma)
        case 4..<5: (r, g, b) = (x, 0, chroma)
        default: (r, g, b) = (chroma, 0, x)
        }
        let m = 1 - chroma
        return LEDRGBColor(red: Int(((r + m) * 255).rounded()), green: Int(((g + m) * 255).rounded()), blue: Int(((b + m) * 255).rounded()))
    }

    // MARK: PC and printer

    var alexPCIsOff: Bool {
        guard phase == .live else { return false }
        guard let value = state(for: catalog.alexPCMediaPlayer)?.state else { return true }
        return ["off", "standby", "unavailable", "unknown"].contains(value)
    }

    var printerSummary: String {
        let printer = catalog.bambuPrinter
        guard isAvailable(printer.printStatus) else { return "Unavailable" }
        let status = displayState(printer.printStatus)
        if let progress = number(printer.printProgress),
           ["running", "printing", "pause", "paused"].contains(state(for: printer.printStatus)?.state.lowercased() ?? "") {
            return "\(status) · \(Int(progress))%"
        }
        return status
    }

    var printerIsActive: Bool {
        ["running", "printing", "prepare"].contains(state(for: catalog.bambuPrinter.printStatus)?.state.lowercased() ?? "")
    }

    // MARK: 3D printer (same semantics as HomeStore's bambuPrinter* accessors)

    var printerState: String {
        state(for: catalog.bambuPrinter.printStatus)?.state.lowercased() ?? "unavailable"
    }
    var printerIsAvailable: Bool { isAvailable(catalog.bambuPrinter.printStatus) }
    var printerIsPrinting: Bool { ["running", "printing"].contains(printerState) }
    var printerIsPaused: Bool { ["pause", "paused"].contains(printerState) }
    var printerStatusTitle: String { printerIsAvailable ? Self.displayName(printerState) : "Unavailable" }

    var printerProgress: Int? {
        number(catalog.bambuPrinter.printProgress).map { min(max(Int($0.rounded()), 0), 100) }
    }
    var printerTaskName: String { usefulState(catalog.bambuPrinter.taskName) ?? "No active print" }
    var printerStage: String { usefulState(catalog.bambuPrinter.currentStage).map(Self.displayName) ?? printerStatusTitle }
    var printerActiveTray: String { usefulState(catalog.bambuPrinter.activeTray) ?? "No filament selected" }
    var printerCurrentLayer: Int? { number(catalog.bambuPrinter.currentLayer).map { max(Int($0.rounded()), 0) } }
    var printerTotalLayers: Int? { number(catalog.bambuPrinter.totalLayerCount).map { max(Int($0.rounded()), 0) } }
    var printerCoverImagePath: String? { state(for: catalog.bambuPrinter.coverImage)?.attribute("entity_picture") }

    var printerRemainingMinutes: Int? {
        guard let entity = state(for: catalog.bambuPrinter.remainingTime), let raw = entity.numericState else { return nil }
        let unit = entity.attribute("unit_of_measurement")?.lowercased() ?? "min"
        let minutes: Double
        if unit.contains("hour") || unit == "h" {
            minutes = raw * 60
        } else if unit.contains("second") || unit == "s" {
            minutes = raw / 60
        } else {
            minutes = raw
        }
        return max(Int(minutes.rounded()), 0)
    }

    func printerTrayName(_ entityID: String) -> String { usefulState(entityID) ?? "Unavailable" }

    private func usefulState(_ entityID: String) -> String? {
        guard let value = state(for: entityID)?.state, !value.isEmpty,
              !["unknown", "unavailable", "none"].contains(value.lowercased()) else { return nil }
        return value
    }

    /// Cover image of the current print, fetched with the HA token.
    func loadArtwork(path: String) async -> NSImage? {
        guard !isDemo, let api = makeAPI(),
              let data = try? await api.fetchAuthenticatedData(pathOrURL: path) else { return nil }
        return NSImage(data: data)
    }

    // MARK: S40 Pro (Xiaomi Home select entities, same set as the iPhone's Cleaning Settings)

    struct VacuumSetting: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let tint: Color
        let entityID: String
    }

    var vacuumSettings: [VacuumSetting] {
        [
            VacuumSetting(id: "mode", title: "Cleaning Mode", symbol: "sparkles", tint: .orbitTeal, entityID: catalog.vacuumCleaningMode),
            VacuumSetting(id: "suction", title: "Suction", symbol: "wind", tint: .orbitPurple, entityID: catalog.vacuumSuction),
            VacuumSetting(id: "passes", title: "Cleaning Passes", symbol: "repeat", tint: .orbitIndigo, entityID: catalog.vacuumPasses),
            VacuumSetting(id: "route", title: "Route", symbol: "point.topleft.down.to.point.bottomright.curvepath", tint: .orbitGold, entityID: catalog.vacuumRoute),
            VacuumSetting(id: "mop", title: "Mop Water", symbol: "drop.fill", tint: .orbitTeal, entityID: catalog.vacuumMopWater),
            VacuumSetting(id: "obstacles", title: "Obstacle Avoidance", symbol: "sensor.tag.radiowaves.forward.fill", tint: .orbitIndigo, entityID: catalog.vacuumObstacleAvoidance)
        ]
    }

    func vacuumOptions(_ entityID: String) -> [String] {
        state(for: entityID)?.attributes["options"]?.stringArrayValue ?? []
    }

    func setVacuumOption(_ option: String, setting: VacuumSetting) async {
        guard isAvailable(setting.entityID) else { return }
        setOptimistic(setting.entityID, state: option)
        if await execute("select", "select_option", ["entity_id": .string(setting.entityID), "option": .string(option)]) {
            show("\(setting.title) set to \(Self.optionName(option))")
        }
    }

    static func optionName(_ value: String) -> String {
        value.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ").capitalized
    }

    // MARK: Trackers

    var trackers: [FindMyTrackerSnapshot] {
        catalog.alexTrackerIDs.compactMap { entityID in
            guard let tracker = state(for: entityID) else { return nil }
            let reportSeen = Self.date(tracker.attribute("detected_at")) ?? Self.date(tracker.lastUpdated)
            let near = EntityCatalog.nearSensorID(forTracker: entityID).flatMap { state(for: $0) }
            let nearRoom = near?.attribute("source") == "bluetooth" ? near?.attribute("room") : nil
            let hubSeen = nearRoom == nil ? nil : Self.date(near?.attribute("last_seen"))
            return FindMyTrackerSnapshot(
                entityID: entityID,
                name: Self.trackerDisplayName(tracker.friendlyName),
                zoneState: tracker.state,
                isAvailable: isAvailable(entityID),
                latitude: tracker.numberAttribute("latitude"),
                longitude: tracker.numberAttribute("longitude"),
                accuracyMeters: tracker.numberAttribute("gps_accuracy"),
                batteryPercent: tracker.numberAttribute("battery_level"),
                lastSeen: [reportSeen, hubSeen].compactMap { $0 }.max(),
                nearRoom: nearRoom
            )
        }
    }

    /// Asks hass-FindMy for fresh reports from Apple, then reloads.
    func fetchTrackerReports() async {
        let ids = catalog.alexTrackerIDs
        guard !ids.isEmpty else { return }
        guard await execute("homeassistant", "update_entity", ["entity_id": .array(ids.map(JSONValue.string))]) else { return }
        try? await Task.sleep(for: .seconds(1.5))
        await refresh()
        show("Trackers updated")
    }

    private static func trackerDisplayName(_ name: String) -> String {
        guard name.lowercased().hasSuffix("tracker"), !name.contains(" ") else { return name }
        let prefix = name.dropLast("tracker".count)
        return "\(prefix.uppercased()) Tracker"
    }

    private static func date(_ value: String?) -> Date? {
        guard let value else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: value) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: value)
    }

    // MARK: - Favourites (Alex's iPhone favourites)

    var favorites: [MacFavorite] {
        [
            MacFavorite(id: "lamps", title: "Lamps", symbol: "lightbulb.fill", kind: .toggle([catalog.bulbOne, catalog.bulbTwo])),
            MacFavorite(id: "leds", title: "LEDs", symbol: "lightspectrum.horizontal", kind: .led(.bedroomLEDs)),
            MacFavorite(id: "bedroom-ac", title: "Bedroom AC", symbol: "air.conditioner.horizontal", kind: .climate(catalog.bedroomAC)),
            MacFavorite(id: "backboard", title: "Backboard LEDs", symbol: "lightspectrum.horizontal", kind: .toggle([catalog.alexBackboardLEDs])),
            MacFavorite(id: "printer", title: "3D Printer", symbol: "printer.fill", kind: .printer),
            MacFavorite(id: "table-leds", title: "Table LEDs", symbol: "lightspectrum.horizontal", kind: .led(.tableLEDs)),
            MacFavorite(id: "pc", title: "Alex's PC", symbol: "desktopcomputer", kind: .pc),
            MacFavorite(id: "living-ac", title: "Living AC", symbol: "air.conditioner.horizontal", kind: .climate(catalog.livingRoomAC))
        ]
    }

    // MARK: - Commands

    func toggle(_ entityIDs: [String], name: String) async {
        let ids = entityIDs.filter(isAvailable)
        guard !ids.isEmpty else {
            show("\(name) is unavailable", isError: true)
            return
        }
        let turnOn = !ids.contains(where: isOn)
        for id in ids { setOptimistic(id, state: turnOn ? "on" : "off") }
        let grouped = Dictionary(grouping: ids) { $0.split(separator: ".").first.map(String.init) ?? "switch" }
        var ok = true
        for (domain, groupIDs) in grouped {
            let result = await execute(domain, turnOn ? "turn_on" : "turn_off", ["entity_id": .array(groupIDs.map(JSONValue.string))])
            ok = ok && result
        }
        if ok { show("\(name) \(turnOn ? "on" : "off")") }
    }

    func setClimateMode(_ mode: String, entityID: String, name: String) async {
        guard isAvailable(entityID) else { return }
        setOptimistic(entityID, state: mode)
        if await execute("climate", "set_hvac_mode", ["entity_id": .string(entityID), "hvac_mode": .string(mode)]) {
            show(mode == "off" ? "\(name) off" : "\(name) set to \(Self.displayName(mode))")
        }
    }

    /// Icon click on an AC: off -> cool (same default as the Watch), anything else -> off.
    func toggleClimatePower(_ entityID: String, name: String) async {
        guard isAvailable(entityID) else { return }
        await setClimateMode(climateMode(entityID) == "off" ? "cool" : "off", entityID: entityID, name: name)
    }

    func setFanMode(_ fanMode: String, entityID: String, name: String) async {
        guard isAvailable(entityID) else { return }
        setOptimistic(entityID, attribute: "fan_mode", value: .string(fanMode))
        if await execute("climate", "set_fan_mode", ["entity_id": .string(entityID), "fan_mode": .string(fanMode)]) {
            show("\(name) fan set to \(Self.displayName(fanMode))")
        }
    }

    func setTemperature(_ temperature: Double, entityID: String, name: String) async {
        guard isAvailable(entityID) else { return }
        setOptimistic(entityID, attribute: "temperature", value: .number(temperature))
        if await execute("climate", "set_temperature", ["entity_id": .string(entityID), "temperature": .number(temperature)]) {
            show("\(name) set to \(Self.formatTemperature(temperature))")
        }
    }

    static func formatTemperature(_ value: Double) -> String {
        value.rounded() == value ? "\(Int(value))°" : String(format: "%.1f°", value)
    }

    func toggleMedia(_ entityID: String, name: String) async {
        guard isAvailable(entityID) else { return }
        let turnOn = !isOn(entityID)
        setOptimistic(entityID, state: turnOn ? "on" : "off")
        if await execute("media_player", turnOn ? "turn_on" : "turn_off", ["entity_id": .string(entityID)]) {
            show("\(name) \(turnOn ? "on" : "off")")
        }
    }

    func mediaPlayPause(_ entityID: String) async {
        guard isAvailable(entityID) else { return }
        _ = await execute("media_player", "media_play_pause", ["entity_id": .string(entityID)])
    }

    func shutdownPC() async {
        guard !catalog.alexPCShutdown.isEmpty else { return }
        if await execute("button", "press", ["entity_id": .string(catalog.alexPCShutdown)]) {
            setOptimistic(catalog.alexPCMediaPlayer, state: "off")
            show("Shutdown sent to Alex's PC")
        }
    }

    func vacuumCommand(_ command: String) async {
        let labels = ["start": "Cleaning started", "pause": "Vacuum paused", "return_to_base": "Returning to dock"]
        if await execute("vacuum", command, ["entity_id": .string(catalog.vacuum)]) {
            show(labels[command] ?? "Vacuum updated")
        }
    }

    func cleanRoom(_ room: VacuumRoom) async {
        await cleanRooms([room])
    }

    func cleanRooms(_ rooms: Set<VacuumRoom>) async {
        guard !rooms.isEmpty else {
            show("Choose at least one room", isError: true)
            return
        }
        guard !catalog.vacuumRoomScript.isEmpty else { return }
        let ids = rooms.sorted { $0.id < $1.id }.map { JSONValue.number(Double($0.id)) }
        let data: [String: JSONValue] = [
            "entity_id": .string(catalog.vacuumRoomScript),
            "variables": .object([
                "rooms": .array(ids),
                "map_id": .number(Double(VacuumRoom.currentMapID))
            ])
        ]
        if await execute("script", "turn_on", data) {
            show(rooms.count == 1 ? "Cleaning \(rooms.first!.name)" : "Cleaning \(rooms.count) rooms")
        }
    }

    /// Every service call goes through here: on failure the optimistic state is
    /// replaced by a fresh snapshot from HA.
    @discardableResult
    private func execute(_ domain: String, _ service: String, _ data: [String: JSONValue]) async -> Bool {
        guard let api = makeAPI() else {
            show("Connect Home Assistant in Settings", isError: true)
            return false
        }
        do {
            let changed = try await api.callService(domain: domain, service: service, data: data)
            let tracked = trackedEntityIDs
            if !changed.isEmpty {
                var updated = states
                for state in changed where tracked.contains(state.entityID) { updated[state.entityID] = state }
                states = updated
            }
            return true
        } catch {
            show(error.localizedDescription, isError: true)
            await refresh()
            return false
        }
    }

    private func setOptimistic(_ entityID: String, state newState: String) {
        guard var current = states[entityID] else { return }
        current.state = newState
        states[entityID] = current
    }

    private func setOptimistic(_ entityID: String, attribute key: String, value: JSONValue) {
        guard var current = states[entityID] else { return }
        current.attributes[key] = value
        states[entityID] = current
    }

    func show(_ text: String, isError: Bool = false) {
        messageTask?.cancel()
        message = text
        messageIsError = isError
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    #if DEBUG
    func applyDemo(_ demoStates: [String: HAEntityState]) {
        isDemo = true
        states = demoStates
        configuredURL = "https://demo.invalid"
        token = "demo"
        phase = .live
    }
    #endif

    private var trackedEntityIDs: Set<String> {
        var ids: Set<String> = [
            catalog.bulbOne, catalog.bulbTwo, catalog.balconyDoor, catalog.bedroomPresence,
            catalog.bedroomTemperature, catalog.bedroomHumidity, catalog.bedroomLux,
            catalog.bedroomAC, catalog.bedroomLEDs, catalog.alexBackboardLEDs, catalog.alexBatteryBoxLights,
            catalog.alexTableLEDs, catalog.appleTV, catalog.alexPCMediaPlayer,
            catalog.livingRoomAC, catalog.sofaAC, catalog.livingRoomBalconyDoor,
            catalog.livingRoomTemperature, catalog.livingRoomHumidity, catalog.livingRoomTV,
            catalog.miaAC, catalog.miaTV, catalog.miaTemperature,
            catalog.miaHumidity, catalog.miaLEDs, catalog.masterBedroomAC,
            catalog.masterBedroomTV, catalog.masterBedroomTemperature, catalog.masterBedroomHumidity,
            catalog.laundryTemperature, catalog.laundryHumidity, catalog.laundryFan,
            catalog.vacuum, catalog.vacuumBattery, catalog.vacuumCleaningProgress,
            catalog.vacuumCleaningArea, catalog.vacuumCleaningTime
        ]
        ids.formUnion(vacuumSettings.map(\.entityID))
        ids.formUnion(catalog.bambuPrinter.allEntityIDs)
        ids.formUnion(catalog.alexTrackerIDs)
        ids.formUnion(catalog.alexTrackerNearSensorIDs)
        ids.remove("")
        return ids
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
