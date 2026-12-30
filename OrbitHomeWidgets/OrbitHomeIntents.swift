import ActivityKit
import AppIntents
import Foundation
import WidgetKit

enum OrbitIntentRuntime {
    static func apiAndCatalog() throws -> (HomeAssistantAPI, EntityCatalog) {
        let configuration = try OrbitExtensionBridge.loadConfiguration()
        let api = try HomeAssistantAPI(
            baseURL: configuration.baseURL,
            token: configuration.token
        )
        return (api, configuration.catalog)
    }

    static func isClimateOn(_ state: HAEntityState?) -> Bool {
        guard let value = state?.state.lowercased() else { return false }
        return !["off", "unknown", "unavailable"].contains(value)
    }

    static func climateIsOn(entityID: String) async throws -> Bool {
        let (api, _) = try apiAndCatalog()
        let state = try await api.fetchState(entityID: entityID)
        guard !["unknown", "unavailable"].contains(state.state.lowercased()) else {
            throw HomeCommandError.unexpectedResponse
        }
        return isClimateOn(state)
    }

    static func alexLampsAreOn() async throws -> Bool {
        let (api, catalog) = try apiAndCatalog()
        async let first = try? api.fetchState(entityID: catalog.bulbOne)
        async let second = try? api.fetchState(entityID: catalog.bulbTwo)
        let states = await [first, second]
        let available = states.compactMap { $0 }.filter {
            !["unknown", "unavailable"].contains($0.state.lowercased())
        }
        guard !available.isEmpty else { throw HomeCommandError.unexpectedResponse }
        return available.contains(where: { $0.state == "on" })
    }

    static func setAlexLamps(_ isOn: Bool) async throws {
        let (api, catalog) = try apiAndCatalog()
        let ids = [catalog.bulbOne, catalog.bulbTwo].filter { !$0.isEmpty }
        guard !ids.isEmpty else { throw HomeCommandError.missingEntity("bedroom lamps") }
        _ = try await api.callService(
            domain: "switch",
            service: isOn ? "turn_on" : "turn_off",
            data: ["entity_id": .array(ids.map(JSONValue.string))]
        )
        reloadWidgets()
    }

    static func toggleAlexLamps() async throws {
        try await setAlexLamps(!(try await alexLampsAreOn()))
    }

    static func setClimatePower(entityID: String, isOn: Bool) async throws {
        guard !entityID.isEmpty else { throw HomeCommandError.missingEntity("AC") }
        let (api, _) = try apiAndCatalog()
        let currentState = try? await api.fetchState(entityID: entityID)

        do {
            _ = try await api.callService(
                domain: "climate",
                service: isOn ? "turn_on" : "turn_off",
                data: ["entity_id": .string(entityID)]
            )
        } catch {
            if isOn {
                let reportedModes = currentState?.attributes["hvac_modes"]?.stringArrayValue ?? []
                let fallbackMode = reportedModes.contains("cool")
                    ? "cool"
                    : reportedModes.first(where: { $0 != "off" }) ?? "cool"
                _ = try await api.callService(
                    domain: "climate",
                    service: "set_hvac_mode",
                    data: [
                        "entity_id": .string(entityID),
                        "hvac_mode": .string(fallbackMode)
                    ]
                )
            } else {
                _ = try await api.callService(
                    domain: "climate",
                    service: "set_hvac_mode",
                    data: [
                        "entity_id": .string(entityID),
                        "hvac_mode": .string("off")
                    ]
                )
            }
        }
        reloadWidgets()
    }

    static func toggleClimate(entityID: String) async throws {
        let (api, _) = try apiAndCatalog()
        let state = try await api.fetchState(entityID: entityID)
        try await setClimatePower(entityID: entityID, isOn: !isClimateOn(state))
    }

    static func activateSleepCool() async throws {
        let (api, catalog) = try apiAndCatalog()
        let entityID = catalog.sleepCoolScript
        guard !entityID.isEmpty else { throw HomeCommandError.missingEntity("Sleep Cool") }
        let domain = entityID.split(separator: ".").first.map(String.init) ?? "scene"
        _ = try await api.callService(
            domain: domain == "scene" ? "scene" : "script",
            service: "turn_on",
            data: ["entity_id": .string(entityID)]
        )
        reloadWidgets()
    }

    static func alexAllOff() async throws {
        let (api, catalog) = try apiAndCatalog()

        if !catalog.alexAllOffScript.isEmpty {
            let entityID = catalog.alexAllOffScript
            let domain = entityID.hasPrefix("scene.") ? "scene" : "script"
            _ = try await api.callService(
                domain: domain,
                service: "turn_on",
                data: ["entity_id": .string(entityID)]
            )
            reloadWidgets()
            return
        }

        if !catalog.appleTVRemote.isEmpty {
            _ = try? await api.callService(
                domain: "remote",
                service: "send_command",
                data: [
                    "entity_id": .string(catalog.appleTVRemote),
                    "command": .string("suspend")
                ]
            )
        }

        let lampIDs = [catalog.bulbOne, catalog.bulbTwo].filter { !$0.isEmpty }
        if !lampIDs.isEmpty {
            _ = try? await api.callService(
                domain: "switch",
                service: "turn_off",
                data: ["entity_id": .array(lampIDs.map(JSONValue.string))]
            )
        }
        if !catalog.bedroomLEDs.isEmpty {
            _ = try? await api.callService(
                domain: "light",
                service: "turn_off",
                data: ["entity_id": .string(catalog.bedroomLEDs)]
            )
        }
        if !catalog.alexBatteryBoxLights.isEmpty {
            _ = try? await api.callService(
                domain: "light",
                service: "turn_off",
                data: ["entity_id": .string(catalog.alexBatteryBoxLights)]
            )
        }
        if !catalog.alexTableLEDs.isEmpty {
            _ = try? await api.callService(
                domain: "light",
                service: "turn_off",
                data: ["entity_id": .string(catalog.alexTableLEDs)]
            )
        }
        try? await setClimatePower(entityID: catalog.bedroomAC, isOn: false)
        if !catalog.appleTV.isEmpty {
            _ = try? await api.callService(
                domain: "media_player",
                service: "turn_off",
                data: ["entity_id": .string(catalog.appleTV)]
            )
        }
        if !catalog.alexPCShutdown.isEmpty {
            _ = try? await api.callService(
                domain: "button",
                service: "press",
                data: ["entity_id": .string(catalog.alexPCShutdown)]
            )
        }
        reloadWidgets()
    }

    static func startWholeHomeCleaning() async throws {
        let (api, catalog) = try apiAndCatalog()
        _ = try await api.callService(
            domain: "vacuum",
            service: "start",
            data: ["entity_id": .string(catalog.vacuum)]
        )

        let states = (try? await api.fetchStates()) ?? []
        var snapshot = activitySnapshot(
            states: states,
            catalog: catalog,
            scope: "Whole Home",
            status: .cleaning
        )
        snapshot.elapsedSeconds = 0
        snapshot.areaSquareMeters = 0
        snapshot.progressPercent = 0
        await S40ProActivityController.start(with: snapshot)
        reloadWidgets()
    }

    static func toggleVacuumPause() async throws {
        let (api, catalog) = try apiAndCatalog()
        let vacuum = try await api.fetchState(entityID: catalog.vacuum)
        let isPaused = vacuum.state.lowercased() == "paused"
        _ = try await api.callService(
            domain: "vacuum",
            service: isPaused ? "start" : "pause",
            data: ["entity_id": .string(catalog.vacuum)]
        )

        let states = (try? await api.fetchStates()) ?? [vacuum]
        await S40ProActivityController.update(
            with: activitySnapshot(
                states: states,
                catalog: catalog,
                scope: S40ProActivityController.activeScope ?? "Cleaning",
                status: isPaused ? .cleaning : .paused
            )
        )
        reloadWidgets()
    }

    static func dockVacuum() async throws {
        let (api, catalog) = try apiAndCatalog()
        _ = try await api.callService(
            domain: "vacuum",
            service: "return_to_base",
            data: ["entity_id": .string(catalog.vacuum)]
        )
        let states = (try? await api.fetchStates()) ?? []
        await S40ProActivityController.update(
            with: activitySnapshot(
                states: states,
                catalog: catalog,
                scope: S40ProActivityController.activeScope ?? "Cleaning",
                status: .returning
            )
        )
        reloadWidgets()
    }

    static func activitySnapshot(
        states: [HAEntityState],
        catalog: EntityCatalog,
        scope: String,
        status: S40ProActivityStatus
    ) -> S40ProActivitySnapshot {
        let byID = Dictionary(uniqueKeysWithValues: states.map { ($0.entityID, $0) })
        let rawArea = byID[catalog.vacuumCleaningArea]?.numericState ?? 0
        let elapsedSeconds = Int((byID[catalog.vacuumCleaningTime]?.numericState ?? 0).rounded())
        let battery = byID[catalog.vacuumBattery]?.numericState
            ?? byID[catalog.vacuum]?.numberAttribute("battery_level")
            ?? 0
        let progress = byID[catalog.vacuumCleaningProgress]?.numericState
            ?? byID[catalog.vacuum]?.numberAttribute("cleaning_progress")
            ?? byID[catalog.vacuum]?.numberAttribute("cleaning_progress_percent")
            ?? byID.values.first(where: {
                let id = $0.entityID.lowercased()
                return id.contains("cleaning_progress") && id.contains("ov71gl")
            })?.numericState

        return S40ProActivitySnapshot(
            scope: scope,
            status: status,
            elapsedSeconds: max(elapsedSeconds, 0),
            areaSquareMeters: max(rawArea / 100, 0),
            batteryPercent: min(max(Int(battery.rounded()), 0), 100),
            progressPercent: progress.map { min(max(Int($0.rounded()), 0), 100) }
        )
    }

    static func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct ToggleAlexLampsIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Alex's Lamps"
    static let description = IntentDescription("Turn Alex's two bedroom lamps on or off.")

    func perform() async throws -> some IntentResult {
        try await OrbitIntentRuntime.toggleAlexLamps()
        return .result()
    }
}

struct SetAlexLampsIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Set Alex's Lamps"

    @Parameter(title: "On")
    var value: Bool

    func perform() async throws -> some IntentResult {
        try await OrbitIntentRuntime.setAlexLamps(value)
        return .result()
    }
}

struct ToggleAlexACIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Alex's AC"

    func perform() async throws -> some IntentResult {
        let (_, catalog) = try OrbitIntentRuntime.apiAndCatalog()
        try await OrbitIntentRuntime.toggleClimate(entityID: catalog.bedroomAC)
        return .result()
    }
}

struct SetAlexACIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Set Alex's AC"

    @Parameter(title: "On")
    var value: Bool

    func perform() async throws -> some IntentResult {
        let (_, catalog) = try OrbitIntentRuntime.apiAndCatalog()
        try await OrbitIntentRuntime.setClimatePower(entityID: catalog.bedroomAC, isOn: value)
        return .result()
    }
}

struct ToggleLivingRoomACIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Living Room AC"

    func perform() async throws -> some IntentResult {
        let (_, catalog) = try OrbitIntentRuntime.apiAndCatalog()
        try await OrbitIntentRuntime.toggleClimate(entityID: catalog.livingRoomAC)
        return .result()
    }
}

struct ToggleMiaACIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Mia's AC"

    func perform() async throws -> some IntentResult {
        let (_, catalog) = try OrbitIntentRuntime.apiAndCatalog()
        try await OrbitIntentRuntime.toggleClimate(entityID: catalog.miaAC)
        return .result()
    }
}

struct ToggleMasterACIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Master AC"

    func perform() async throws -> some IntentResult {
        let (_, catalog) = try OrbitIntentRuntime.apiAndCatalog()
        try await OrbitIntentRuntime.toggleClimate(entityID: catalog.masterBedroomAC)
        return .result()
    }
}

struct SleepCoolIntent: AppIntent {
    static let title: LocalizedStringResource = "Sleep Cool"
    static let description = IntentDescription("Run Alex's 20° Sleep Cool scene.")

    func perform() async throws -> some IntentResult {
        try await OrbitIntentRuntime.activateSleepCool()
        return .result()
    }
}

struct AlexAllOffIntent: AppIntent {
    static let title: LocalizedStringResource = "Alex's Bedroom All Off"

    func perform() async throws -> some IntentResult {
        try await OrbitIntentRuntime.alexAllOff()
        return .result()
    }
}

struct StartWholeHomeCleaningIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start Whole House Cleanup"
    static let description = IntentDescription("Start the S40 Pro and show its cleaning Live Activity.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await OrbitIntentRuntime.startWholeHomeCleaning()
        return .result()
    }
}

struct ToggleVacuumPauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume S40 Pro"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await OrbitIntentRuntime.toggleVacuumPause()
        return .result()
    }
}

struct DockVacuumIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Dock S40 Pro"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await OrbitIntentRuntime.dockVacuum()
        return .result()
    }
}
