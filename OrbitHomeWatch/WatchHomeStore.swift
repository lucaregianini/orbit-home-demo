import Foundation
import SwiftUI
import WatchKit

enum WatchConnectionPhase: Equatable {
    case needsSetup
    case loading
    case live
    case offline(String)

    var title: String {
        switch self {
        case .needsSetup: "Setup needed"
        case .loading: "Updating"
        case .live: "Live"
        case .offline: "Offline"
        }
    }

    var symbol: String {
        switch self {
        case .needsSetup: "iphone.and.arrow.forward"
        case .loading: "arrow.trianglehead.2.clockwise.rotate.90"
        case .live: "checkmark.circle.fill"
        case .offline: "wifi.slash"
        }
    }
}

struct WatchMetric: Identifiable {
    let id: String
    let value: String
    let label: String
    let symbol: String
}

struct WatchFavorite: Identifiable {
    enum Kind {
        case toggle([String])
        case climate(String)
        case vacuum
        case cleanRoom(Int)
    }

    let id: String
    let title: String
    let symbol: String
    let kind: Kind
}

enum WatchSceneAction: String, Identifiable, CaseIterable {
    case sleepCool
    case sleepWarm
    case alexAllOff
    case cleanBedroom
    case cleanLivingRoom
    case dockVacuum
    case masterAllOff
    case noraGoodNight
    case wholeHomeAllOff
    case miaCool
    case miaAllOff
    case cleanMiaBedroom
    case miaGoodNight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sleepCool: "Sleep Cool"
        case .sleepWarm: "Sleep Warm"
        case .alexAllOff: "Alex All Off"
        case .cleanBedroom: "Clean Bedroom"
        case .cleanLivingRoom: "Clean Living Room"
        case .dockVacuum: "Return to Dock"
        case .masterAllOff: "Master All Off"
        case .noraGoodNight: "Nora Good Night"
        case .wholeHomeAllOff: "Whole Home Off"
        case .miaCool: "Cool My Room"
        case .miaAllOff: "Room All Off"
        case .cleanMiaBedroom: "Clean My Room"
        case .miaGoodNight: "Mia Good Night"
        }
    }

    var symbol: String {
        switch self {
        case .sleepCool: "snowflake"
        case .sleepWarm: "moon.stars.fill"
        case .alexAllOff, .masterAllOff, .wholeHomeAllOff, .miaAllOff: "power"
        case .cleanBedroom, .cleanLivingRoom, .cleanMiaBedroom: "robotic.vacuum.fill"
        case .dockVacuum: "house.fill"
        case .noraGoodNight, .miaGoodNight: "moon.fill"
        case .miaCool: "air.conditioner.horizontal"
        }
    }
}

@MainActor
final class WatchHomeStore: ObservableObject {
    @Published private(set) var configuration: OrbitWatchConfiguration?
    @Published private(set) var states: [String: HAEntityState] = [:]
    @Published private(set) var phase: WatchConnectionPhase = .needsSetup
    @Published private(set) var isRefreshing = false
    @Published private(set) var isRunningAction = false
    @Published private(set) var lastUpdated: Date?
    @Published var actionMessage: String?
    @Published var actionIsError = false

    private let connectivity = WatchConnectivityService()
    private var messageTask: Task<Void, Never>?
    private var hasStarted = false

    init() {
        configuration = WatchConfigurationVault.load()
        phase = configuration == nil ? .needsSetup : .loading
        connectivity.onConfiguration = { [weak self] configuration in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.configuration = configuration
                self.states = [:]
                self.phase = configuration == nil ? .needsSetup : .loading
                if configuration != nil {
                    await self.refresh()
                }
            }
        }
    }

    var isConfigured: Bool { configuration != nil }
    var profile: HouseholdProfile { configuration?.profile ?? .alex }
    var catalog: EntityCatalog { configuration?.catalog ?? EntityCatalog() }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        connectivity.activate()
        connectivity.requestConfiguration()
        if configuration != nil {
            await refresh()
        }
    }

    func requestConfiguration() {
        connectivity.requestConfiguration()
    }

    func refresh(showFeedback: Bool = false) async {
        guard !isRefreshing, let api = makeAPI() else {
            if configuration == nil { phase = .needsSetup }
            return
        }

        isRefreshing = true
        if states.isEmpty { phase = .loading }
        defer { isRefreshing = false }

        do {
            let liveStates = try await api.fetchStates()
            let tracked = trackedEntityIDs
            states = Dictionary(
                uniqueKeysWithValues: liveStates
                    .filter { tracked.contains($0.entityID) }
                    .map { ($0.entityID, $0) }
            )
            phase = .live
            lastUpdated = Date()
            if showFeedback { showMessage("Home updated") }
        } catch {
            phase = .offline(error.localizedDescription)
            if showFeedback { showMessage(error.localizedDescription, isError: true) }
        }
    }

    func state(for entityID: String) -> HAEntityState? {
        states[entityID]
    }

    func isOn(_ entityID: String) -> Bool {
        state(for: entityID)?.isOn == true
    }

    func displayState(for entityID: String) -> String {
        guard let raw = state(for: entityID)?.state,
              !["unknown", "unavailable"].contains(raw.lowercased()) else {
            return "Unavailable"
        }
        switch raw.lowercased() {
        case "on": return "On"
        case "off": return "Off"
        case "not_home": return "Away"
        case "returning": return "Returning"
        default: return raw.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    func number(for entityID: String) -> Double? {
        state(for: entityID)?.numericState
    }

    func targetTemperature(for entityID: String) -> Double {
        state(for: entityID)?.numberAttribute("temperature") ?? 22
    }

    var dashboardMetrics: [WatchMetric] {
        switch profile {
        case .alex:
            return conditionMetrics(
                temperature: catalog.bedroomTemperature,
                humidity: catalog.bedroomHumidity,
                third: catalog.balconyDoor,
                thirdLabel: "Door"
            )
        case .mia:
            return conditionMetrics(
                temperature: catalog.miaTemperature,
                humidity: catalog.miaHumidity,
                third: catalog.miaAC,
                thirdLabel: "AC"
            )
        case .theo where !catalog.masterBedroomTemperature.isEmpty:
            return conditionMetrics(
                temperature: catalog.masterBedroomTemperature,
                humidity: catalog.masterBedroomHumidity,
                third: catalog.masterBedroomAC,
                thirdLabel: "AC"
            )
        case .nora, .theo:
            return conditionMetrics(
                temperature: catalog.livingRoomTemperature,
                humidity: catalog.livingRoomHumidity,
                third: catalog.livingRoomBalconyDoor,
                thirdLabel: "Door"
            )
        }
    }

    var favorites: [WatchFavorite] {
        switch profile {
        case .nora:
            return [
                favoriteClimate("master", "Master AC", catalog.masterBedroomAC),
                favoriteClimate("living", "Living AC", catalog.livingRoomAC),
                WatchFavorite(id: "vacuum", title: "S40 Pro", symbol: "robotic.vacuum.fill", kind: .vacuum),
                favoriteToggle("living-tv", "Living TV", "tv.fill", [catalog.livingRoomTV])
            ]
        case .alex:
            return [
                favoriteToggle("lamps", "Lamps", "lightbulb.fill", [catalog.bulbOne, catalog.bulbTwo]),
                favoriteToggle("leds", "LEDs", "lightspectrum.horizontal", [catalog.bedroomLEDs]),
                favoriteClimate("bedroom", "Bedroom AC", catalog.bedroomAC),
                favoriteToggle("backboard-leds", "Backboard", "lightspectrum.horizontal", [catalog.alexBackboardLEDs])
            ]
        case .mia:
            return [
                favoriteClimate("mia", "My AC", catalog.miaAC),
                favoriteToggle("mia-tv", "My TV", "tv.fill", [catalog.miaTV]),
                favoriteClimate("living", "Living AC", catalog.livingRoomAC),
                favoriteToggle("mia-leds", "My LEDs", "lightspectrum.horizontal", [catalog.miaLEDs])
            ]
        case .theo:
            return [
                favoriteClimate("master", "Master AC", catalog.masterBedroomAC),
                favoriteClimate("living", "Living AC", catalog.livingRoomAC),
                favoriteClimate("sofa", "Sofa AC", catalog.sofaAC),
                WatchFavorite(id: "vacuum", title: "S40 Pro", symbol: "robotic.vacuum.fill", kind: .vacuum)
            ]
        }
    }

    var scenes: [WatchSceneAction] {
        switch profile {
        case .nora: [.cleanLivingRoom, .dockVacuum, .masterAllOff, .noraGoodNight]
        case .alex: [.sleepCool, .sleepWarm, .alexAllOff, .cleanBedroom]
        case .mia: [.miaCool, .miaAllOff, .cleanMiaBedroom, .miaGoodNight]
        case .theo: [.masterAllOff, .wholeHomeAllOff, .cleanLivingRoom, .dockVacuum]
        }
    }

    func sceneIsReady(_ action: WatchSceneAction) -> Bool {
        switch action {
        case .noraGoodNight: !catalog.momGoodNightScript.isEmpty
        case .miaGoodNight: !catalog.miaGoodNightScript.isEmpty
        case .cleanBedroom, .cleanLivingRoom, .cleanMiaBedroom: !catalog.vacuumRoomScript.isEmpty
        default: true
        }
    }

    func activate(_ favorite: WatchFavorite) async {
        switch favorite.kind {
        case .toggle(let entityIDs):
            await toggle(entityIDs: entityIDs, name: favorite.title)
        case .climate(let entityID):
            await setClimateMode(isOn(entityID) ? "off" : "cool", entityID: entityID, name: favorite.title)
        case .vacuum:
            let state = state(for: catalog.vacuum)?.state.lowercased()
            await vacuumCommand(state == "cleaning" ? "pause" : "start")
        case .cleanRoom(let id):
            await cleanRoom(id)
        }
    }

    func toggle(entityIDs: [String], name: String) async {
        let ids = entityIDs.filter { !$0.isEmpty }
        guard !ids.isEmpty else {
            showMessage("Map (name) on iPhone", isError: true)
            return
        }
        let shouldTurnOn = !ids.contains(where: isOn)
        let grouped = Dictionary(grouping: ids) { $0.split(separator: ".").first.map(String.init) ?? "switch" }
        var succeeded = true
        for (domain, groupedIDs) in grouped {
            let result = await execute(
                domain: domain,
                service: shouldTurnOn ? "turn_on" : "turn_off",
                data: ["entity_id": .array(groupedIDs.map(JSONValue.string))],
                successMessage: nil
            )
            succeeded = succeeded && result
        }
        if succeeded { showMessage("\(name) \(shouldTurnOn ? "on" : "off")") }
    }

    func setClimateMode(_ mode: String, entityID: String, name: String) async {
        guard !entityID.isEmpty else {
            showMessage("Map (name) on iPhone", isError: true)
            return
        }
        _ = await execute(
            domain: "climate",
            service: "set_hvac_mode",
            data: ["entity_id": .string(entityID), "hvac_mode": .string(mode)],
            successMessage: mode == "off" ? "\(name) off" : "\(name) set to \(mode)"
        )
    }

    func setTemperature(_ temperature: Double, entityID: String, name: String) async {
        _ = await execute(
            domain: "climate",
            service: "set_temperature",
            data: ["entity_id": .string(entityID), "temperature": .number(temperature)],
            successMessage: "\(name) set to \(Int(temperature))°"
        )
    }

    func vacuumCommand(_ command: String) async {
        let labels = ["start": "Cleaning started", "pause": "Vacuum paused", "return_to_base": "Returning to dock"]
        _ = await execute(
            domain: "vacuum",
            service: command,
            data: ["entity_id": .string(catalog.vacuum)],
            successMessage: labels[command] ?? "Vacuum updated"
        )
    }

    func cleanRoom(_ roomID: Int) async {
        guard !catalog.vacuumRoomScript.isEmpty else {
            showMessage("Map room cleaning on iPhone", isError: true)
            return
        }
        _ = await execute(
            domain: "script",
            service: "turn_on",
            data: [
                "entity_id": .string(catalog.vacuumRoomScript),
                "variables": .object([
                    "rooms": .array([.number(Double(roomID))]),
                    "map_id": .number(Double(VacuumRoom.currentMapID))
                ])
            ],
            successMessage: "Room clean sent"
        )
    }

    func runScene(_ action: WatchSceneAction) async {
        switch action {
        case .sleepCool:
            await activateSceneEntity(catalog.sleepCoolScript, name: action.title)
        case .sleepWarm:
            await activateSceneEntity(catalog.sleepWarmScript, name: action.title)
        case .alexAllOff:
            if catalog.alexAllOffScript.isEmpty {
                await turnOff(
                    [catalog.bulbOne, catalog.bulbTwo, catalog.bedroomLEDs, catalog.alexBackboardLEDs, catalog.alexBatteryBoxLights, catalog.alexTableLEDs, catalog.bedroomAC, catalog.appleTV],
                    buttons: [catalog.alexPCShutdown],
                    message: "Alex's room is off"
                )
            } else {
                await activateSceneEntity(catalog.alexAllOffScript, name: action.title)
            }
        case .cleanBedroom:
            await cleanRoom(6)
        case .cleanLivingRoom:
            await cleanRoom(3)
        case .dockVacuum:
            await vacuumCommand("return_to_base")
        case .masterAllOff:
            await turnOff([catalog.masterBedroomAC, catalog.masterBedroomTV], message: "Master bedroom is off")
        case .noraGoodNight:
            await activateSceneEntity(catalog.momGoodNightScript, name: action.title)
        case .wholeHomeAllOff:
            if catalog.wholeHomeAllOffScript.isEmpty {
                await turnOff(
                    [
                        catalog.bulbOne, catalog.bulbTwo, catalog.bedroomLEDs, catalog.alexBatteryBoxLights, catalog.alexTableLEDs, catalog.bedroomAC,
                        catalog.appleTV, catalog.livingRoomAC, catalog.sofaAC, catalog.livingRoomTV,
                        catalog.alexBackboardLEDs, catalog.miaLEDs, catalog.miaAC,
                        catalog.miaTV, catalog.masterBedroomAC, catalog.masterBedroomTV
                    ],
                    buttons: [catalog.alexPCShutdown],
                    message: "Known home devices are off"
                )
            } else {
                await activateSceneEntity(catalog.wholeHomeAllOffScript, name: action.title)
            }
        case .miaCool:
            await setClimateMode("cool", entityID: catalog.miaAC, name: "Mia's AC")
        case .miaAllOff:
            await turnOff([catalog.miaLEDs, catalog.miaAC, catalog.miaTV], message: "Mia's room is off")
        case .cleanMiaBedroom:
            await cleanRoom(4)
        case .miaGoodNight:
            await activateSceneEntity(catalog.miaGoodNightScript, name: action.title)
        }
    }

    private func activateSceneEntity(_ entityID: String, name: String) async {
        guard !entityID.isEmpty else {
            showMessage("Map (name) on iPhone", isError: true)
            return
        }
        let domain = entityID.split(separator: ".").first.map(String.init) ?? "scene"
        _ = await execute(
            domain: domain == "scene" ? "scene" : "script",
            service: "turn_on",
            data: ["entity_id": .string(entityID)],
            successMessage: "\(name) activated"
        )
    }

    private func turnOff(_ entityIDs: [String], buttons: [String] = [], message: String) async {
        let ids = entityIDs.filter { !$0.isEmpty }
        let grouped = Dictionary(grouping: ids) { $0.split(separator: ".").first.map(String.init) ?? "switch" }
        var succeeded = true
        for (domain, groupedIDs) in grouped where ["switch", "light", "climate", "media_player"].contains(domain) {
            let result = await execute(
                domain: domain,
                service: "turn_off",
                data: ["entity_id": .array(groupedIDs.map(JSONValue.string))],
                successMessage: nil
            )
            succeeded = succeeded && result
        }
        let buttonIDs = buttons.filter { !$0.isEmpty }
        if !buttonIDs.isEmpty {
            let result = await execute(
                domain: "button",
                service: "press",
                data: ["entity_id": .array(buttonIDs.map(JSONValue.string))],
                successMessage: nil
            )
            succeeded = succeeded && result
        }
        if succeeded { showMessage(message) }
    }

    @discardableResult
    private func execute(
        domain: String,
        service: String,
        data: [String: JSONValue],
        successMessage: String?
    ) async -> Bool {
        guard let api = makeAPI() else {
            showMessage("Open Orbit Home on iPhone", isError: true)
            return false
        }
        isRunningAction = true
        defer { isRunningAction = false }

        do {
            let changed = try await api.callService(domain: domain, service: service, data: data)
            apply(changed)
            if changed.isEmpty { await refresh() }
            if let successMessage { showMessage(successMessage) }
            return true
        } catch {
            phase = .offline(error.localizedDescription)
            showMessage(error.localizedDescription, isError: true)
            return false
        }
    }

    private func apply(_ changed: [HAEntityState]) {
        guard !changed.isEmpty else { return }
        var updated = states
        for state in changed where trackedEntityIDs.contains(state.entityID) {
            updated[state.entityID] = state
        }
        states = updated
        phase = .live
        lastUpdated = Date()
    }

    private func makeAPI() -> HomeAssistantAPI? {
        guard let configuration else { return nil }
        return try? HomeAssistantAPI(baseURL: configuration.baseURL, token: configuration.token)
    }

    private var trackedEntityIDs: Set<String> {
        Set([
            catalog.bulbOne, catalog.bulbTwo, catalog.balconyDoor, catalog.bedroomPresence,
            catalog.bedroomTemperature, catalog.bedroomHumidity, catalog.bedroomLux,
            catalog.bedroomAC, catalog.bedroomLEDs, catalog.alexBackboardLEDs, catalog.alexBatteryBoxLights, catalog.alexTableLEDs, catalog.appleTV,
            catalog.livingRoomAC, catalog.sofaAC, catalog.livingRoomBalconyDoor,
            catalog.livingRoomTemperature, catalog.livingRoomHumidity, catalog.livingRoomTV,
            catalog.miaAC, catalog.miaTV, catalog.miaTemperature,
            catalog.miaHumidity, catalog.miaLEDs, catalog.masterBedroomAC,
            catalog.masterBedroomTV, catalog.masterBedroomTemperature, catalog.masterBedroomHumidity,
            catalog.laundryTemperature, catalog.laundryHumidity, catalog.laundryFan,
            catalog.vacuum, catalog.vacuumBattery, catalog.vacuumCleaningArea,
            catalog.vacuumCleaningTime, catalog.vacuumCleaningProgress,
            catalog.printerBlackInk, catalog.printerTriColorInk,
            catalog.bambuPrinter.printStatus, catalog.bambuPrinter.printProgress
        ].filter { !$0.isEmpty })
    }

    private func conditionMetrics(
        temperature: String,
        humidity: String,
        third: String,
        thirdLabel: String
    ) -> [WatchMetric] {
        let thirdState: String
        if thirdLabel == "Door" {
            switch state(for: third)?.state.lowercased() {
            case "on": thirdState = "Open"
            case "off": thirdState = "Closed"
            default: thirdState = "—"
            }
        } else {
            thirdState = displayState(for: third)
        }
        return [
            WatchMetric(id: "temperature", value: number(for: temperature).map { "\(Int($0.rounded()))°" } ?? "—", label: "Temp", symbol: "thermometer.medium"),
            WatchMetric(id: "humidity", value: number(for: humidity).map { "\(Int($0.rounded()))%" } ?? "—", label: "Humidity", symbol: "humidity.fill"),
            WatchMetric(id: "third", value: thirdState, label: thirdLabel, symbol: thirdLabel == "Door" ? "door.left.hand.open" : "air.conditioner.horizontal")
        ]
    }

    private func favoriteClimate(_ id: String, _ title: String, _ entityID: String) -> WatchFavorite {
        WatchFavorite(id: id, title: title, symbol: "air.conditioner.horizontal", kind: .climate(entityID))
    }

    private func favoriteToggle(_ id: String, _ title: String, _ symbol: String, _ entityIDs: [String]) -> WatchFavorite {
        WatchFavorite(id: id, title: title, symbol: symbol, kind: .toggle(entityIDs))
    }

    private func showMessage(_ message: String, isError: Bool = false) {
        messageTask?.cancel()
        actionMessage = message
        actionIsError = isError
        WKInterfaceDevice.current().play(isError ? .failure : .success)
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            self?.actionMessage = nil
        }
    }
}
