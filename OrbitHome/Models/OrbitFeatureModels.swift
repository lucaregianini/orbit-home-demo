import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Prepared Home Assistant entities

/// Entity identifiers created and verified by the Orbit Home HA preparation pass.
/// Device-control identifiers continue to live in `EntityCatalog` so existing user
/// mappings remain migration-safe and editable.
enum OrbitPreparedEntities {
    static let filteredAlexOccupancy = "binary_sensor.orbit_alex_bedroom_occupancy"
    static let alexOccupancyLastChange = "sensor.orbit_alex_bedroom_occupancy_last_change"
    static let alexOccupiedToday = "sensor.orbit_alex_bedroom_occupied_today"
    static let alexOccupiedThisWeek = "sensor.orbit_alex_bedroom_occupied_this_week"
    static let alexSessionsToday = "sensor.orbit_alex_bedroom_sessions_today"

    static let alexPerson = "person.alex"
    static let noraPerson = "person.nora"
    static let noraLastArrival = "sensor.orbit_nora_last_arrival"
    static let noraLastDeparture = "sensor.orbit_nora_last_departure"
    static let miaHomeConfirmed = "input_boolean.mia_home_confirmed"
    static let miaLastArrival = "sensor.orbit_mia_last_arrival"
    static let miaLastDeparture = "sensor.orbit_mia_last_departure"
    static let theoHomeConfirmed = "input_boolean.theo_home_confirmed"
    static let theoLastArrival = "sensor.orbit_theo_last_arrival"
    static let theoLastDeparture = "sensor.orbit_theo_last_departure"

    static let vacuumSessionsThisWeek = "counter.orbit_vacuum_completed_sessions_this_week"
    static let vacuumSecondsThisWeek = "input_number.orbit_vacuum_cleaning_seconds_this_week"

    static let alexHubOnline = "binary_sensor.orbit_alex_bedroom_hub_online"
    static let sofaHubOnline = "binary_sensor.orbit_sofa_hub_online"
    static let miaHubOnline = "binary_sensor.orbit_mia_bedroom_hub_online"
    static let masterHubOnline = "binary_sensor.orbit_master_bedroom_hub_online"
    static let livingHubOnline = "binary_sensor.orbit_living_room_ir_hub_online"
}

// MARK: - Theme

enum OrbitThemeOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case orbit
    case eclipse
    case aurora
    case daylight

    var id: String { rawValue }

    var name: String {
        switch self {
        case .orbit: "Orbit"
        case .eclipse: "Eclipse"
        case .aurora: "Aurora"
        case .daylight: "Daylight"
        }
    }

    var subtitle: String {
        switch self {
        case .orbit: "Indigo, teal and midnight"
        case .eclipse: "Deep black with electric violet"
        case .aurora: "Northern greens and soft magenta"
        case .daylight: "Cool sky with warm sunlight"
        }
    }

    var palette: OrbitPalette {
        switch self {
        case .orbit:
            OrbitPalette(
                backgroundTop: Color(red: 0.035, green: 0.043, blue: 0.075),
                backgroundMiddle: Color(red: 0.055, green: 0.07, blue: 0.19),
                backgroundBottom: Color(red: 0.025, green: 0.03, blue: 0.06),
                primaryGlow: .orbitIndigo,
                secondaryGlow: .orbitTeal,
                tertiaryGlow: .orbitPurple,
                accent: .orbitIndigo
            )
        case .eclipse:
            OrbitPalette(
                backgroundTop: Color(red: 0.012, green: 0.012, blue: 0.022),
                backgroundMiddle: Color(red: 0.035, green: 0.025, blue: 0.075),
                backgroundBottom: .black,
                primaryGlow: Color(red: 0.57, green: 0.32, blue: 0.96),
                secondaryGlow: Color(red: 0.15, green: 0.68, blue: 0.92),
                tertiaryGlow: Color(red: 0.88, green: 0.26, blue: 0.64),
                accent: Color(red: 0.63, green: 0.42, blue: 0.98)
            )
        case .aurora:
            OrbitPalette(
                backgroundTop: Color(red: 0.025, green: 0.055, blue: 0.075),
                backgroundMiddle: Color(red: 0.035, green: 0.10, blue: 0.12),
                backgroundBottom: Color(red: 0.018, green: 0.035, blue: 0.06),
                primaryGlow: Color(red: 0.24, green: 0.88, blue: 0.58),
                secondaryGlow: Color(red: 0.22, green: 0.72, blue: 0.88),
                tertiaryGlow: Color(red: 0.89, green: 0.38, blue: 0.74),
                accent: Color(red: 0.27, green: 0.84, blue: 0.63)
            )
        case .daylight:
            OrbitPalette(
                backgroundTop: Color(red: 0.075, green: 0.12, blue: 0.20),
                backgroundMiddle: Color(red: 0.11, green: 0.18, blue: 0.29),
                backgroundBottom: Color(red: 0.035, green: 0.075, blue: 0.14),
                primaryGlow: Color(red: 0.34, green: 0.70, blue: 1.0),
                secondaryGlow: Color(red: 0.96, green: 0.73, blue: 0.30),
                tertiaryGlow: Color(red: 0.43, green: 0.83, blue: 0.77),
                accent: Color(red: 0.36, green: 0.68, blue: 0.98)
            )
        }
    }
}

struct OrbitPalette {
    let backgroundTop: Color
    let backgroundMiddle: Color
    let backgroundBottom: Color
    let primaryGlow: Color
    let secondaryGlow: Color
    let tertiaryGlow: Color
    let accent: Color
}

private struct OrbitPaletteKey: EnvironmentKey {
    static let defaultValue = OrbitThemeOption.orbit.palette
}

extension EnvironmentValues {
    var orbitPalette: OrbitPalette {
        get { self[OrbitPaletteKey.self] }
        set { self[OrbitPaletteKey.self] = newValue }
    }
}

// MARK: - Editable Home layouts

enum HomeCardID: String, Codable, CaseIterable, Identifiable, Sendable {
    case masterAC
    case livingAC
    case sofaAC
    case masterTV
    case livingTV
    case vacuum
    case printer
    case bambuPrinter
    case lamps
    case leds
    case backboardLEDs
    case alexBatteryBoxLights
    case alexTableLEDs
    case bedroomAC
    case alexPC
    case miaAC
    case miaTV
    case miaLEDs
    case cleanMiaBedroom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .masterAC: "Master AC"
        case .livingAC: "Living AC"
        case .sofaAC: "Sofa AC"
        case .masterTV: "Master TV"
        case .livingTV: "Living TV"
        case .vacuum: "S40 Pro"
        case .printer: "Printer"
        case .bambuPrinter: "3D Printer"
        case .lamps: "Lamps"
        case .leds: "LEDs"
        case .backboardLEDs: "Backboard LEDs"
        case .alexBatteryBoxLights: "Battery Box Lights"
        case .alexTableLEDs: "Table LEDs"
        case .bedroomAC: "Bedroom AC"
        case .alexPC: "Alex's PC"
        case .miaAC: "Mia's AC"
        case .miaTV: "Mia's TV"
        case .miaLEDs: "Mia's LEDs"
        case .cleanMiaBedroom: "Clean My Room"
        }
    }

    var symbol: String {
        switch self {
        case .masterAC, .livingAC, .sofaAC, .bedroomAC, .miaAC: "air.conditioner.horizontal"
        case .masterTV, .livingTV, .miaTV: "tv.fill"
        case .vacuum, .cleanMiaBedroom: OrbitSymbols.vacuum
        case .printer: "printer.fill"
        case .bambuPrinter: "cube.fill"
        case .lamps, .alexBatteryBoxLights: "lightbulb.fill"
        case .leds, .backboardLEDs, .alexTableLEDs, .miaLEDs: "lightspectrum.horizontal"
        case .alexPC: "desktopcomputer"
        }
    }
}

struct HomeLayout: Codable, Equatable, Sendable {
    var showsOverview: Bool
    var favoriteCards: [HomeCardID]
    var quickScenes: [SceneKind]
    var showsAppleTVPlayer: Bool

    /// The kiosk Home page is deliberately household-wide. Personal profiles
    /// still tailor insights and scene ordering elsewhere in the app.
    static let householdDefault = HomeLayout(
        showsOverview: true,
        favoriteCards: [
            .livingAC, .sofaAC, .masterAC, .bedroomAC, .miaAC,
            .livingTV, .masterTV, .miaTV, .lamps, .leds,
            .vacuum, .bambuPrinter
        ],
        quickScenes: [],
        showsAppleTVPlayer: true
    )

    static func defaultLayout(for profile: HouseholdProfile) -> HomeLayout {
        switch profile {
        case .nora:
            HomeLayout(
                showsOverview: true,
                favoriteCards: [.masterAC, .livingAC, .vacuum, .livingTV],
                quickScenes: [.cleanLivingRoom, .dockVacuum, .masterAllOff, .momGoodNight],
                showsAppleTVPlayer: false
            )
        case .alex:
            HomeLayout(
                showsOverview: true,
                favoriteCards: [
                    .lamps, .leds, .bedroomAC, .backboardLEDs,
                    .bambuPrinter, .alexTableLEDs, .alexPC, .livingAC
                ],
                quickScenes: [.sleepCool, .sleepWarm, .allOff, .cleanBedroom],
                showsAppleTVPlayer: true
            )
        case .mia:
            HomeLayout(
                showsOverview: true,
                favoriteCards: [.miaAC, .miaTV, .livingAC, .miaLEDs],
                quickScenes: [.miaCool, .miaAllOff, .cleanMiaBedroom, .miaGoodNight],
                showsAppleTVPlayer: false
            )
        case .theo:
            HomeLayout(
                showsOverview: true,
                favoriteCards: [.masterAC, .livingAC, .sofaAC, .masterTV, .livingTV, .vacuum],
                quickScenes: [.masterAllOff, .cleanLivingRoom, .dockVacuum, .wholeHomeAllOff],
                showsAppleTVPlayer: false
            )
        }
    }
}

// MARK: - Energy

enum EnergyPeriod: String, CaseIterable, Identifiable, Sendable {
    case today
    case thisWeek
    case thisMonth

    var id: String { rawValue }

    var suffix: String {
        switch self {
        case .today: "runtime_today"
        case .thisWeek: "runtime_this_week"
        case .thisMonth: "runtime_this_month"
        }
    }

    var label: String {
        switch self {
        case .today: "Today"
        case .thisWeek: "This Week"
        case .thisMonth: "This Month"
        }
    }
}

struct EnergySettings: Codable, Equatable, Sendable {
    var electricityPricePerKWh: Double = 0.20
    var wattages: [String: Double] = [
        "alex-bedroom-ac": 1_000,
        "mia-bedroom-ac": 2_500,
        "sofa-ac": 2_500,
        "living-room-ac": 2_500,
        "master-bedroom-ac": 2_500,
        "alex-bedroom-lamps": 24,
        "alex-pc": 200,
        "alex-apple-tv": 120,
        "living-room-tv": 80,
        "master-bedroom-tv": 55,
        "mia-bedroom-tv": 38
    ]

    func wattage(for deviceID: String) -> Double? {
        guard let value = wattages[deviceID], value > 0 else { return nil }
        return value
    }
}

enum EnergyMeasurementKind: String, Sendable {
    case measured
    case estimated
    case untracked

    var label: String {
        switch self {
        case .measured: "Measured"
        case .estimated: "Estimated"
        case .untracked: "Untracked"
        }
    }
}

struct EnergyDeviceDefinition: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let shortName: String
    let room: HomeRoom
    let symbol: String
    let activeEntityID: String
    let runtimePrefix: String
    let supportsEnergyEstimate: Bool
    let measurementKind: EnergyMeasurementKind
    let powerEntityID: String?
    let energyPrefix: String?

    func runtimeEntity(for period: EnergyPeriod) -> String {
        "sensor.\(runtimePrefix)_\(period.suffix)"
    }

    func energyEntity(for period: EnergyPeriod) -> String? {
        guard let energyPrefix else { return nil }
        let suffix: String
        switch period {
        case .today: suffix = "today"
        case .thisWeek: suffix = "this_week"
        case .thisMonth: suffix = "this_month"
        }
        return "sensor.\(energyPrefix)_\(suffix)"
    }

    var energyTotalEntity: String? {
        energyPrefix.map { "sensor.\($0)_total" }
    }

    static let all: [EnergyDeviceDefinition] = [
        .init(id: "alex-bedroom-ac", name: "Alex's Bedroom AC", shortName: "Alex AC", room: .alexBedroom, symbol: "snowflake", activeEntityID: "binary_sensor.orbit_alex_bedroom_ac_active_fallback", runtimePrefix: "orbit_alex_bedroom_ac", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_alex_bedroom_ac_estimated_power", energyPrefix: "orbit_alex_bedroom_ac_estimated_energy"),
        .init(id: "mia-bedroom-ac", name: "Mia's Bedroom AC", shortName: "Mia AC", room: .miaBedroom, symbol: "snowflake", activeEntityID: "binary_sensor.orbit_mia_bedroom_ac_active_fallback", runtimePrefix: "orbit_mia_bedroom_ac", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_mia_bedroom_ac_estimated_power", energyPrefix: "orbit_mia_bedroom_ac_estimated_energy"),
        .init(id: "sofa-ac", name: "Sofa AC", shortName: "Sofa AC", room: .livingRoom, symbol: "air.conditioner.horizontal", activeEntityID: "binary_sensor.orbit_sofa_ac_active_fallback", runtimePrefix: "orbit_sofa_ac", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_sofa_ac_estimated_power", energyPrefix: "orbit_sofa_ac_estimated_energy"),
        .init(id: "living-room-ac", name: "Living Room AC", shortName: "Living AC", room: .livingRoom, symbol: "air.conditioner.horizontal", activeEntityID: "binary_sensor.orbit_living_room_ac_active_fallback", runtimePrefix: "orbit_living_room_ac", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_living_room_ac_estimated_power", energyPrefix: "orbit_living_room_ac_estimated_energy"),
        .init(id: "master-bedroom-ac", name: "Master Bedroom AC", shortName: "Master AC", room: .masterBedroom, symbol: "snowflake", activeEntityID: "binary_sensor.orbit_master_bedroom_ac_active_fallback", runtimePrefix: "orbit_master_bedroom_ac", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_master_bedroom_ac_estimated_power", energyPrefix: "orbit_master_bedroom_ac_estimated_energy"),
        .init(id: "alex-bedroom-lamps", name: "Alex's Bedroom Lamps", shortName: "Lamps", room: .alexBedroom, symbol: "lightbulb.fill", activeEntityID: "binary_sensor.orbit_alex_bedroom_lamps_active", runtimePrefix: "orbit_alex_bedroom_lamps", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_alex_bedroom_lamps_estimated_power", energyPrefix: "orbit_alex_bedroom_lamps_estimated_energy"),
        .init(id: "backboard-leds", name: "Alex's Backboard LEDs", shortName: "Backboard LEDs", room: .alexBedroom, symbol: "lightspectrum.horizontal", activeEntityID: "switch.backboard_leds", runtimePrefix: "orbit_backboard_leds", supportsEnergyEstimate: false, measurementKind: .measured, powerEntityID: "sensor.backboard_leds_current_consumption", energyPrefix: "orbit_backboard_leds_energy"),
        .init(id: "alex-pc", name: "Alex's PC", shortName: "Alex PC", room: .alexBedroom, symbol: "desktopcomputer", activeEntityID: "binary_sensor.orbit_alex_pc_active", runtimePrefix: "orbit_alex_pc", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_alex_pc_estimated_power", energyPrefix: "orbit_alex_pc_estimated_energy"),
        .init(id: "alex-apple-tv", name: "Alex's Apple TV", shortName: "Apple TV", room: .alexBedroom, symbol: "appletv.fill", activeEntityID: "binary_sensor.orbit_alex_apple_tv_active", runtimePrefix: "orbit_alex_apple_tv", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_alex_apple_tv_estimated_power", energyPrefix: "orbit_alex_apple_tv_estimated_energy"),
        .init(id: "living-room-tv", name: "Living Room TV", shortName: "Living TV", room: .livingRoom, symbol: "tv.fill", activeEntityID: "binary_sensor.orbit_living_room_tv_active", runtimePrefix: "orbit_living_room_tv", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_living_room_tv_estimated_power", energyPrefix: "orbit_living_room_tv_estimated_energy"),
        .init(id: "master-bedroom-tv", name: "Master TV", shortName: "Master TV", room: .masterBedroom, symbol: "tv.fill", activeEntityID: "binary_sensor.orbit_master_bedroom_tv_active", runtimePrefix: "orbit_master_bedroom_tv", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_master_bedroom_tv_estimated_power", energyPrefix: "orbit_master_bedroom_tv_estimated_energy"),
        .init(id: "mia-bedroom-tv", name: "Mia's Bedroom TV", shortName: "Mia TV", room: .miaBedroom, symbol: "tv.fill", activeEntityID: "binary_sensor.orbit_mia_bedroom_tv_active", runtimePrefix: "orbit_mia_bedroom_tv", supportsEnergyEstimate: true, measurementKind: .estimated, powerEntityID: "sensor.orbit_mia_bedroom_tv_estimated_power", energyPrefix: "orbit_mia_bedroom_tv_estimated_energy"),
        .init(id: "vacuum", name: "Xiaomi S40 Pro", shortName: "S40 Pro", room: .cleaning, symbol: OrbitSymbols.vacuum, activeEntityID: "binary_sensor.orbit_vacuum_cleaning", runtimePrefix: "orbit_vacuum_cleaning", supportsEnergyEstimate: false, measurementKind: .untracked, powerEntityID: nil, energyPrefix: nil)
    ]
}

struct EnergyDaySample: Identifiable, Hashable, Sendable {
    let date: Date
    let runtimeHours: Double
    let estimatedKWh: Double

    var id: Date { date }
}

/// One calendar month of recorded energy, from HA long-term statistics of
/// each device's `*_energy_total` sensor (the same sensors the live cards use).
struct EnergyMonthSummary: Identifiable, Hashable, Sendable {
    let month: Date
    /// kWh by `EnergyDeviceDefinition.id`; devices without data are absent.
    let deviceKWh: [String: Double]

    var id: Date { month }
    var totalKWh: Double { deviceKWh.values.reduce(0, +) }
    var hasData: Bool { !deviceKWh.isEmpty }
}

// MARK: - Timed routines

/// A step in a timed routine built in Orbit and run by Home Assistant as a
/// script, so delays keep running when the phone is locked or offline.
struct OrbitRoutineStep: Codable, Equatable, Identifiable, Sendable {
    enum Action: String, Codable, CaseIterable, Identifiable, Sendable {
        case turnOn
        case adjust
        case turnOff

        var id: String { rawValue }

        var label: String {
            switch self {
            case .turnOn: "Turn on"
            case .adjust: "Change settings"
            case .turnOff: "Turn off"
            }
        }

        var symbol: String {
            switch self {
            case .turnOn: "power"
            case .adjust: "slider.horizontal.3"
            case .turnOff: "power.circle"
            }
        }
    }

    var id = UUID()
    /// Minutes to wait after the previous step (0 = straight away).
    var delayMinutes = 0
    var climateEntityID: String
    var action: Action = .turnOn
    var hvacMode = "cool"
    /// nil leaves the current target temperature unchanged.
    var temperature: Double? = 24
    /// nil leaves the current fan speed unchanged.
    var fanMode: String?

    init(
        delayMinutes: Int = 0,
        climateEntityID: String,
        action: Action = .turnOn,
        hvacMode: String = "cool",
        temperature: Double? = 24,
        fanMode: String? = nil
    ) {
        self.delayMinutes = delayMinutes
        self.climateEntityID = climateEntityID
        self.action = action
        self.hvacMode = hvacMode
        self.temperature = temperature
        self.fanMode = fanMode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        delayMinutes = try container.decodeIfPresent(Int.self, forKey: .delayMinutes) ?? 0
        climateEntityID = try container.decodeIfPresent(String.self, forKey: .climateEntityID) ?? ""
        action = try container.decodeIfPresent(Action.self, forKey: .action) ?? .turnOn
        hvacMode = try container.decodeIfPresent(String.self, forKey: .hvacMode) ?? "cool"
        temperature = try container.decodeIfPresent(Double.self, forKey: .temperature)
        fanMode = try container.decodeIfPresent(String.self, forKey: .fanMode)
    }

    /// HA script actions for this step. Each action continues on error so one
    /// missed IR command doesn't cancel the rest of the routine.
    var scriptActions: [JSONValue] {
        var actions: [JSONValue] = []
        if delayMinutes > 0 {
            actions.append(.object(["delay": .object(["minutes": .number(Double(delayMinutes))])]))
        }
        func call(_ service: String, _ data: [String: JSONValue]) -> JSONValue {
            .object([
                "action": .string("climate.\(service)"),
                "target": .object(["entity_id": .string(climateEntityID)]),
                "data": .object(data),
                "continue_on_error": .bool(true)
            ])
        }
        switch action {
        case .turnOn:
            actions.append(call("set_hvac_mode", ["hvac_mode": .string(hvacMode)]))
            if let temperature { actions.append(call("set_temperature", ["temperature": .number(temperature)])) }
            if let fanMode { actions.append(call("set_fan_mode", ["fan_mode": .string(fanMode)])) }
        case .adjust:
            if let temperature { actions.append(call("set_temperature", ["temperature": .number(temperature)])) }
            if let fanMode { actions.append(call("set_fan_mode", ["fan_mode": .string(fanMode)])) }
        case .turnOff:
            actions.append(call("set_hvac_mode", ["hvac_mode": .string("off")]))
        }
        return actions
    }
}

struct OrbitRoutine: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var steps: [OrbitRoutineStep]

    init(name: String, steps: [OrbitRoutineStep]) {
        self.name = name
        self.steps = steps
    }

    /// Stable HA script object id derived from the routine id.
    var scriptObjectID: String {
        "orbit_routine_" + id.uuidString.prefix(8).lowercased()
    }

    var scriptEntityID: String { "script.\(scriptObjectID)" }

    var totalMinutes: Int { steps.reduce(0) { $0 + max($1.delayMinutes, 0) } }

    var scriptConfig: [String: JSONValue] {
        [
            "alias": .string("Orbit · \(name)"),
            "description": .string("Timed routine created in Orbit Home. Edit it in the app; changes here are overwritten."),
            "icon": .string("mdi:timer-outline"),
            "mode": .string("restart"),
            "sequence": .array(steps.flatMap(\.scriptActions))
        ]
    }
}

// MARK: - Home Assistant history and activity

enum OrbitActivityCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case people
    case presence
    case security
    case climate
    case lighting
    case media
    case cleaning
    case automation
    case health
    case other

    var id: String { rawValue }

    var name: String {
        switch self {
        case .people: "People"
        case .presence: "Presence"
        case .security: "Doors"
        case .climate: "Climate"
        case .lighting: "Lights"
        case .media: "Media"
        case .cleaning: "Cleaning"
        case .automation: "Automations"
        case .health: "Device Health"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .people: "person.2.fill"
        case .presence: "person.fill.viewfinder"
        case .security: "door.left.hand.open"
        case .climate: "thermometer.medium"
        case .lighting: "lightbulb.fill"
        case .media: "play.tv.fill"
        case .cleaning: OrbitSymbols.vacuum
        case .automation: "wand.and.stars"
        case .health: "waveform.path.ecg"
        case .other: "clock.arrow.circlepath"
        }
    }
}

struct OrbitActivityEvent: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let date: Date
    let entityID: String?
    let title: String
    let detail: String
    let category: OrbitActivityCategory
    let roomID: String?
    let personName: String?
    let isImportant: Bool
    let source: String
}

// MARK: - Central home registry

enum OrbitSearchDestination: Hashable, Sendable {
    case room(HomeRoom)
    case climate(entityID: String, title: String)
    case media(entityID: String, title: String, showsRemote: Bool)
    case vacuum
    case printer
    case bambuPrinter
    case lamps
    case leds
    case tableLEDs
    case scene(SceneKind)
    case settings(OrbitSettingsDestination)
}

enum OrbitSettingsDestination: String, Hashable, Sendable {
    case activity
    case deviceHealth
    case energy
    case editHome
    case themes
    case profileLocks
    case entityMapping
}

struct OrbitSearchItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let keywords: [String]
    let destination: OrbitSearchDestination

    func matches(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return false }
        var terms = [title, subtitle] + keywords
        switch destination {
        case .climate(let entityID, _), .media(let entityID, _, _):
            terms.append(entityID)
        default:
            break
        }
        return terms.contains { $0.lowercased().contains(needle) }
    }
}

struct OrbitEntityMetadata: Hashable, Sendable {
    let name: String
    let room: HomeRoom?
    let category: OrbitActivityCategory
    let isImportant: Bool
}

struct OrbitHubDefinition: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let room: HomeRoom
    let healthEntityID: String
    let healthMode: OrbitHealthMode
    let symbol: String
    let childEntityIDs: [String]

    /// Children that count toward health. Powered devices drop off the
    /// network as a whole when switched off, so their children are shown in
    /// the detail sheet but never flagged.
    var monitoredChildIDs: [String] {
        healthMode == .poweredDevice ? [] : childEntityIDs.filter { !$0.isEmpty }
    }

    func primaryIsHealthy(_ state: String?) -> Bool {
        switch healthMode {
        case .onlineBinary: return state == "on"
        case .entityAvailability: return state.map { !["unknown", "unavailable"].contains($0) } ?? false
        case .poweredDevice: return true
        }
    }
}

enum OrbitHealthMode: String, Hashable, Sendable {
    /// Prepared `binary_sensor.orbit_*_hub_online` entities: on means online.
    case onlineBinary
    /// Normal on/off/idle device states are all healthy; only missing,
    /// unknown or unavailable represents a connectivity failure.
    case entityAvailability
    /// Devices that are routinely powered off at the wall or shut down (Alex's
    /// PC, the Bambu printer). Unavailable just means "off", so they never
    /// raise a Needs Attention warning.
    case poweredDevice
}

enum OrbitHomeRegistry {
    static func searchItems(catalog: EntityCatalog) -> [OrbitSearchItem] {
        var items: [OrbitSearchItem] = HomeRoom.allCases.map { room in
            OrbitSearchItem(
                id: "room-\(room.id)",
                title: room.name,
                subtitle: "Room",
                symbol: room.symbol,
                keywords: ["space", "devices", "controls"],
                destination: .room(room)
            )
        }

        items += [
            .init(id: "alex-ac", title: "Alex's Bedroom AC", subtitle: "Alex's Bedroom", symbol: "snowflake", keywords: ["air conditioner", "cooling", "turbo", "ac light", catalog.bedroomACTurboScene, catalog.bedroomACLightScene], destination: .climate(entityID: catalog.bedroomAC, title: "Bedroom AC")),
            .init(id: "living-ac", title: "Living Room AC", subtitle: "Living Room", symbol: "air.conditioner.horizontal", keywords: ["air conditioner", "cooling"], destination: .climate(entityID: catalog.livingRoomAC, title: "Living Room AC")),
            .init(id: "sofa-ac", title: "Sofa AC", subtitle: "Living Room", symbol: "air.conditioner.horizontal", keywords: ["air conditioner", "cooling"], destination: .climate(entityID: catalog.sofaAC, title: "Sofa AC")),
            .init(id: "mia-ac", title: "Mia's AC", subtitle: "Mia's Bedroom", symbol: "snowflake", keywords: ["air conditioner", "cooling"], destination: .climate(entityID: catalog.miaAC, title: "Mia's AC")),
            .init(id: "master-ac", title: "Master Bedroom AC", subtitle: "Master Bedroom", symbol: "snowflake", keywords: ["air conditioner", "cooling"], destination: .climate(entityID: catalog.masterBedroomAC, title: "Master Bedroom AC")),
            .init(id: "living-tv", title: "Living Room TV", subtitle: "Living Room", symbol: "tv.fill", keywords: ["television", "media"], destination: .media(entityID: catalog.livingRoomTV, title: "Living Room TV", showsRemote: false)),
            .init(id: "master-tv", title: "Master Bedroom TV", subtitle: "Master Bedroom", symbol: "tv.fill", keywords: ["television", "media"], destination: .media(entityID: catalog.masterBedroomTV, title: "Master Bedroom TV", showsRemote: false)),
            .init(id: "mia-tv", title: "Mia's TV", subtitle: "Mia's Bedroom", symbol: "tv.fill", keywords: ["television", "media"], destination: .media(entityID: catalog.miaTV, title: "Mia's TV", showsRemote: false)),
            .init(id: "apple-tv", title: "Apple TV", subtitle: "Alex's Bedroom", symbol: "appletv.fill", keywords: ["media", "player"], destination: .media(entityID: catalog.appleTV, title: "Apple TV", showsRemote: false)),
            .init(id: "alex-pc", title: "Alex's PC", subtitle: "Alex's Bedroom", symbol: "desktopcomputer", keywords: ["computer", "media"], destination: .media(entityID: catalog.alexPCMediaPlayer, title: "Alex's PC", showsRemote: false)),
            .init(id: "vacuum", title: "Xiaomi S40 Pro", subtitle: "Cleaning", symbol: OrbitSymbols.vacuum, keywords: [catalog.vacuum, "robot", "clean", "mop"], destination: .vacuum),
            .init(id: "printer", title: "HP DeskJet Printer", subtitle: "Laundry Room", symbol: "printer.fill", keywords: [catalog.printerBlackInk, catalog.printerTriColorInk, "ink", "black", "tri-color"], destination: .printer),
            .init(id: "bambu-printer", title: "Bambu Lab 3D Printer", subtitle: "Alex's Bedroom", symbol: "cube.fill", keywords: catalog.bambuPrinter.allEntityIDs + ["bambu", "3d print", "ams", "filament"], destination: .bambuPrinter),
            .init(id: "filament-box", title: "Filament Box", subtitle: "3D Printer · humidity, door, lights", symbol: "humidity.fill", keywords: catalog.bambuPrinter.filamentBoxEntityIDs + ["filament", "dry box", "dryer", "spools", "cabinet", "humidity"], destination: .bambuPrinter),
            .init(id: "lamps", title: "Alex's Bedroom Lamps", subtitle: "Alex's Bedroom", symbol: "lightbulb.fill", keywords: [catalog.bulbOne, catalog.bulbTwo, "bulbs", "lights"], destination: .lamps),
            .init(id: "leds", title: "Alex's Bedroom LEDs", subtitle: "Alex's Bedroom", symbol: "lightspectrum.horizontal", keywords: [catalog.bedroomLEDs, "light strip", "color"], destination: .leds),
            .init(id: "backboard-leds", title: "Alex's Backboard LEDs", subtitle: "Alex's Bedroom", symbol: "lightspectrum.horizontal", keywords: [catalog.alexBackboardLEDs, "backboard", "lights"], destination: .room(.alexBedroom)),
            .init(id: "table-leds", title: "Alex's Table LEDs", subtitle: "Alex's Bedroom", symbol: "lightspectrum.horizontal", keywords: [catalog.alexTableLEDs, "table", "desk", "light strip", "color"], destination: .tableLEDs),
            .init(id: "battery-box-lights", title: "Battery Box Lights", subtitle: "Alex's Bedroom", symbol: "lightbulb.fill", keywords: [catalog.alexBatteryBoxLights, "battery box", "flipper", "lights"], destination: .room(.alexBedroom)),
            .init(id: "mia-leds", title: "Mia's LEDs", subtitle: "Mia's Bedroom", symbol: "lightspectrum.horizontal", keywords: [catalog.miaLEDs, "light strip", "lights"], destination: .room(.miaBedroom)),
            .init(id: "laundry-fan", title: "Laundry Room Fan", subtitle: "Laundry Room", symbol: "fan.fill", keywords: [catalog.laundryFan, "ventilation", "temperature"], destination: .room(.laundryRoom)),
            .init(id: "dog-feeder", title: "Dog Feeder", subtitle: "Laundry Room", symbol: "pawprint.fill", keywords: [catalog.dogFeederDispense, "dog", "food", "feed", "dispense", "pet"], destination: .room(.laundryRoom)),
            .init(id: "alex-door", title: "Alex's Balcony Door", subtitle: "Alex's Bedroom", symbol: "door.left.hand.open", keywords: [catalog.balconyDoor, "open", "closed"], destination: .room(.alexBedroom)),
            .init(id: "living-door", title: "Living Room Balcony Door", subtitle: "Living Room", symbol: "door.left.hand.open", keywords: [catalog.livingRoomBalconyDoor, "open", "closed"], destination: .room(.livingRoom)),
            .init(id: "alex-presence", title: "Alex's Bedroom Presence", subtitle: "Occupied or empty", symbol: "person.fill.viewfinder", keywords: [OrbitPreparedEntities.filteredAlexOccupancy, catalog.bedroomPresence, "occupancy", "ld2410"], destination: .room(.alexBedroom)),
            .init(id: "energy", title: "Energy", subtitle: "Estimated runtime and cost", symbol: "bolt.fill", keywords: ["electricity", "power", "cost", "kwh"], destination: .settings(.energy))
        ]

        items += SceneKind.allCases.map { scene in
            .init(
                id: "scene-\(scene.id)",
                title: scene.title,
                subtitle: "Scene",
                symbol: scene.symbol,
                keywords: [scene.subtitle, "automation", "script"],
                destination: .scene(scene)
            )
        }
        return items
    }

    static func hubs(catalog: EntityCatalog) -> [OrbitHubDefinition] {
        [
            .init(id: "alex-hub", name: "Alex Bedroom Hub", room: .alexBedroom, healthEntityID: OrbitPreparedEntities.alexHubOnline, healthMode: .onlineBinary, symbol: "sensor.fill", childEntityIDs: [catalog.balconyDoor, catalog.bedroomPresence, catalog.bedroomTemperature, catalog.bedroomHumidity, catalog.bedroomLux, catalog.bedroomAC]),
            .init(id: "sofa-hub", name: "Sofa Hub", room: .livingRoom, healthEntityID: OrbitPreparedEntities.sofaHubOnline, healthMode: .onlineBinary, symbol: "sensor.fill", childEntityIDs: [catalog.sofaAC, catalog.livingRoomBalconyDoor]),
            .init(id: "mia-hub", name: "Mia Bedroom Hub", room: .miaBedroom, healthEntityID: OrbitPreparedEntities.miaHubOnline, healthMode: .onlineBinary, symbol: "sensor.fill", childEntityIDs: [catalog.miaAC, catalog.miaTemperature, catalog.miaHumidity]),
            .init(id: "master-hub", name: "Master Bedroom Hub", room: .masterBedroom, healthEntityID: OrbitPreparedEntities.masterHubOnline, healthMode: .onlineBinary, symbol: "sensor.fill", childEntityIDs: [catalog.masterBedroomAC, catalog.masterBedroomTemperature, catalog.masterBedroomHumidity]),
            .init(id: "living-hub", name: "Living Room IR Hub", room: .livingRoom, healthEntityID: OrbitPreparedEntities.livingHubOnline, healthMode: .onlineBinary, symbol: "sensor.fill", childEntityIDs: [catalog.livingRoomAC, catalog.livingRoomTemperature, catalog.livingRoomHumidity]),
            .init(id: "alex-lights", name: "Alex Bedroom Lights", room: .alexBedroom, healthEntityID: catalog.bulbOne, healthMode: .entityAvailability, symbol: "lightbulb.fill", childEntityIDs: [catalog.bulbTwo, catalog.bedroomLEDs, catalog.alexBackboardLEDs, catalog.alexBatteryBoxLights, catalog.alexTableLEDs]),
            .init(id: "laundry-climate", name: "Laundry Room Climate", room: .laundryRoom, healthEntityID: catalog.laundryTemperature, healthMode: .entityAvailability, symbol: "fan.fill", childEntityIDs: [catalog.laundryHumidity, catalog.laundryFan]),
            .init(id: "alex-pc", name: "Alex's PC", room: .alexBedroom, healthEntityID: catalog.alexPCMediaPlayer, healthMode: .poweredDevice, symbol: "desktopcomputer", childEntityIDs: []),
            .init(id: "apple-tv", name: "Alex's Apple TV", room: .alexBedroom, healthEntityID: catalog.appleTV, healthMode: .entityAvailability, symbol: "appletv.fill", childEntityIDs: [catalog.appleTVRemote]),
            .init(id: "living-tv", name: "Living Room TV", room: .livingRoom, healthEntityID: catalog.livingRoomTV, healthMode: .entityAvailability, symbol: "tv.fill", childEntityIDs: []),
            .init(id: "master-tv", name: "Master Bedroom TV", room: .masterBedroom, healthEntityID: catalog.masterBedroomTV, healthMode: .entityAvailability, symbol: "tv.fill", childEntityIDs: []),
            .init(id: "mia-tv", name: "Mia Bedroom TV", room: .miaBedroom, healthEntityID: catalog.miaTV, healthMode: .entityAvailability, symbol: "tv.fill", childEntityIDs: []),
            .init(id: "vacuum", name: "Xiaomi S40 Pro", room: .cleaning, healthEntityID: catalog.vacuum, healthMode: .entityAvailability, symbol: OrbitSymbols.vacuum, childEntityIDs: [catalog.vacuumBattery]),
            .init(id: "printer", name: "HP DeskJet Printer", room: .laundryRoom, healthEntityID: catalog.printerBlackInk, healthMode: .entityAvailability, symbol: "printer.fill", childEntityIDs: [catalog.printerTriColorInk]),
            .init(id: "bambu-printer", name: "Bambu Lab 3D Printer", room: .alexBedroom, healthEntityID: catalog.bambuPrinter.printStatus, healthMode: .poweredDevice, symbol: "cube.fill", childEntityIDs: catalog.bambuPrinter.allEntityIDs.filter { $0 != catalog.bambuPrinter.printStatus })
        ]
    }

    static func activityMetadataIndex(catalog: EntityCatalog) -> [String: OrbitEntityMetadata] {
        var index: [String: OrbitEntityMetadata] = [
            OrbitPreparedEntities.filteredAlexOccupancy: .init(name: "Alex's Bedroom", room: .alexBedroom, category: .presence, isImportant: true),
            OrbitPreparedEntities.alexPerson: .init(name: "Alex", room: nil, category: .people, isImportant: true),
            OrbitPreparedEntities.noraPerson: .init(name: "Nora", room: nil, category: .people, isImportant: true),
            catalog.balconyDoor: .init(name: "Alex's Balcony Door", room: .alexBedroom, category: .security, isImportant: true),
            catalog.livingRoomBalconyDoor: .init(name: "Living Room Balcony Door", room: .livingRoom, category: .security, isImportant: true),
            catalog.bedroomAC: .init(name: "Alex's Bedroom AC", room: .alexBedroom, category: .climate, isImportant: true),
            catalog.livingRoomAC: .init(name: "Living Room AC", room: .livingRoom, category: .climate, isImportant: true),
            catalog.sofaAC: .init(name: "Sofa AC", room: .livingRoom, category: .climate, isImportant: true),
            catalog.miaAC: .init(name: "Mia's AC", room: .miaBedroom, category: .climate, isImportant: true),
            catalog.masterBedroomAC: .init(name: "Master Bedroom AC", room: .masterBedroom, category: .climate, isImportant: true),
            catalog.bulbOne: .init(name: "Alex's Lamp 1", room: .alexBedroom, category: .lighting, isImportant: true),
            catalog.bulbTwo: .init(name: "Alex's Lamp 2", room: .alexBedroom, category: .lighting, isImportant: true),
            catalog.bedroomLEDs: .init(name: "Alex's LEDs", room: .alexBedroom, category: .lighting, isImportant: true),
            catalog.alexBackboardLEDs: .init(name: "Alex's Backboard LEDs", room: .alexBedroom, category: .lighting, isImportant: true),
            catalog.alexBatteryBoxLights: .init(name: "Battery Box Lights", room: .alexBedroom, category: .lighting, isImportant: true),
            catalog.alexTableLEDs: .init(name: "Alex's Table LEDs", room: .alexBedroom, category: .lighting, isImportant: true),
            catalog.miaLEDs: .init(name: "Mia's LEDs", room: .miaBedroom, category: .lighting, isImportant: true),
            catalog.laundryFan: .init(name: "Laundry Room Fan", room: .laundryRoom, category: .climate, isImportant: true),
            catalog.appleTV: .init(name: "Apple TV", room: .alexBedroom, category: .media, isImportant: false),
            catalog.alexPCMediaPlayer: .init(name: "Alex's PC", room: .alexBedroom, category: .media, isImportant: true),
            catalog.livingRoomTV: .init(name: "Living Room TV", room: .livingRoom, category: .media, isImportant: false),
            catalog.masterBedroomTV: .init(name: "Master Bedroom TV", room: .masterBedroom, category: .media, isImportant: false),
            catalog.miaTV: .init(name: "Mia's TV", room: .miaBedroom, category: .media, isImportant: false),
            catalog.vacuum: .init(name: "Xiaomi S40 Pro", room: .cleaning, category: .cleaning, isImportant: true),
            catalog.bambuPrinter.printStatus: .init(name: "Bambu Lab 3D Printer", room: .alexBedroom, category: .automation, isImportant: true)
        ]

        for hub in hubs(catalog: catalog) where index[hub.healthEntityID] == nil {
            index[hub.healthEntityID] = .init(
                name: hub.name,
                room: hub.room,
                category: .health,
                isImportant: true
            )
        }
        return index
    }

    static func metadata(for entityID: String, catalog: EntityCatalog) -> OrbitEntityMetadata {
        if let known = activityMetadataIndex(catalog: catalog)[entityID] { return known }

        let domain = entityID.split(separator: ".").first.map(String.init) ?? ""
        let category: OrbitActivityCategory
        switch domain {
        case "automation", "scene", "script": category = .automation
        case "climate", "fan": category = .climate
        case "light", "switch": category = .lighting
        case "media_player", "remote": category = .media
        case "person", "device_tracker": category = .people
        case "vacuum": category = .cleaning
        default: category = .other
        }
        return .init(name: entityID, room: nil, category: category, isImportant: false)
    }
}

// MARK: - Architectural floor plan

struct FloorPlanPoint: Hashable, Sendable {
    let x: Double
    let y: Double
}

struct FloorPlanRegion: Identifiable, Hashable, Sendable {
    let id: String
    let room: HomeRoom?
    let name: String
    let colorRole: FloorPlanColorRole
    let polygons: [[FloorPlanPoint]]
    let labelPoint: FloorPlanPoint
}

enum FloorPlanColorRole: String, Hashable, Sendable {
    case living
    case alex
    case mia
    case master
    case laundry
    case neutral
}

struct FloorPlanWall: Hashable, Sendable {
    let start: FloorPlanPoint
    let end: FloorPlanPoint
    let style: FloorPlanWallStyle

    init(
        _ start: FloorPlanPoint,
        _ end: FloorPlanPoint,
        style: FloorPlanWallStyle = .interior
    ) {
        self.start = start
        self.end = end
        self.style = style
    }
}

enum FloorPlanWallStyle: Hashable, Sendable {
    case exterior
    case interior
}

struct FloorPlanFixture: Identifiable, Hashable, Sendable {
    let id: String
    let polygon: [FloorPlanPoint]
}

enum FloorPlanFurnitureKind: Hashable, Sendable {
    case bed
    case sofa
    case island
}

struct FloorPlanFurniture: Identifiable, Hashable, Sendable {
    let id: String
    let kind: FloorPlanFurnitureKind
    let center: FloorPlanPoint
    let width: Double
    let depth: Double
    let rotation: Double
}

/// A fictional floor plan, drawn for this public demo. It is not a real home.
/// Coordinates are arbitrary units on a simple rectangular grid.
enum OrbitFloorPlanGeometry {
    static let regions: [FloorPlanRegion] = [
        .init(
            id: "living",
            room: .livingRoom,
            name: "Living Room",
            colorRole: .living,
            polygons: [[
                .init(x: -11.00, y: -7.00),
                .init(x: 0.00, y: -7.00),
                .init(x: 0.00, y: 1.00),
                .init(x: -11.00, y: 1.00)
            ]],
            labelPoint: .init(x: -5.60, y: -1.20)
        ),
        .init(
            id: "alex",
            room: .alexBedroom,
            name: "Alex's Room",
            colorRole: .alex,
            polygons: [[
                .init(x: 0.00, y: -7.00),
                .init(x: 5.50, y: -7.00),
                .init(x: 5.50, y: 1.00),
                .init(x: 0.00, y: 1.00)
            ]],
            labelPoint: .init(x: 2.75, y: -1.00)
        ),
        .init(
            id: "mia",
            room: .miaBedroom,
            name: "Mia",
            colorRole: .mia,
            polygons: [[
                .init(x: 5.50, y: -7.00),
                .init(x: 11.00, y: -7.00),
                .init(x: 11.00, y: 1.00),
                .init(x: 5.50, y: 1.00)
            ]],
            labelPoint: .init(x: 8.25, y: -1.00)
        ),
        .init(
            id: "laundry",
            room: .laundryRoom,
            name: "Laundry",
            colorRole: .laundry,
            polygons: [[
                .init(x: -11.00, y: 1.00),
                .init(x: -6.00, y: 1.00),
                .init(x: -6.00, y: 7.00),
                .init(x: -11.00, y: 7.00)
            ]],
            labelPoint: .init(x: -8.50, y: 4.00)
        ),
        .init(
            id: "master",
            room: .masterBedroom,
            name: "Master",
            colorRole: .master,
            polygons: [[
                .init(x: -2.00, y: 3.00),
                .init(x: 7.00, y: 3.00),
                .init(x: 7.00, y: 7.00),
                .init(x: -2.00, y: 7.00)
            ]],
            labelPoint: .init(x: 0.60, y: 5.00)
        ),
        .init(
            id: "hallways",
            room: nil,
            name: "Hallways",
            colorRole: .neutral,
            polygons: [[
                .init(x: -6.00, y: 1.00),
                .init(x: 11.00, y: 1.00),
                .init(x: 11.00, y: 3.00),
                .init(x: -6.00, y: 3.00)
            ]],
            labelPoint: .init(x: 2.00, y: 2.00)
        ),
        .init(
            id: "hall-bathroom",
            room: nil,
            name: "Bathroom",
            colorRole: .neutral,
            polygons: [[
                .init(x: -6.00, y: 3.00),
                .init(x: -2.00, y: 3.00),
                .init(x: -2.00, y: 7.00),
                .init(x: -6.00, y: 7.00)
            ]],
            labelPoint: .init(x: -4.00, y: 5.00)
        ),
        .init(
            id: "service-bathroom",
            room: nil,
            name: "Bathroom",
            colorRole: .neutral,
            polygons: [[
                .init(x: 7.00, y: 3.00),
                .init(x: 11.00, y: 3.00),
                .init(x: 11.00, y: 7.00),
                .init(x: 7.00, y: 7.00)
            ]],
            labelPoint: .init(x: 9.00, y: 5.00)
        )
    ]

    static let interactiveRegions = regions.filter { $0.room != nil }

    /// One exterior outline, drawn separately from the room fills. This avoids
    /// seams and doubled shadows where two rooms share a wall.
    static let footprint: [FloorPlanPoint] = [
        .init(x: -11.00, y: -7.00),
        .init(x: 11.00, y: -7.00),
        .init(x: 11.00, y: 7.00),
        .init(x: -11.00, y: 7.00)
    ]

    static let footprintPolygons = [footprint]
    static let allPoints = footprint

    static let zoneLabels: [(name: String, point: FloorPlanPoint)] = []

    static let fixtures: [FloorPlanFixture] = [
        .init(
            id: "living-column",
            polygon: [
                .init(x: -6.30, y: -0.10),
                .init(x: -5.70, y: -0.10),
                .init(x: -5.70, y: 0.50),
                .init(x: -6.30, y: 0.50)
            ]
        )
    ]

    static let furniture: [FloorPlanFurniture] = [
        .init(
            id: "living-sofa-north", kind: .sofa,
            center: .init(x: -7.40, y: -5.60),
            width: 3.60, depth: 1.30, rotation: 0
        ),
        .init(
            id: "living-sofa-west", kind: .sofa,
            center: .init(x: -9.80, y: -3.00),
            width: 1.30, depth: 3.00, rotation: 0
        ),
        .init(
            id: "living-island", kind: .island,
            center: .init(x: -2.20, y: -3.60),
            width: 1.20, depth: 3.40, rotation: 0
        ),
        .init(
            id: "alex-bed", kind: .bed,
            center: .init(x: 2.75, y: -4.60),
            width: 2.30, depth: 2.70, rotation: 0
        ),
        .init(
            id: "mia-bed", kind: .bed,
            center: .init(x: 8.25, y: -4.60),
            width: 2.30, depth: 2.70, rotation: 0
        ),
        .init(
            id: "master-bed", kind: .bed,
            center: .init(x: 4.60, y: 5.10),
            width: 2.50, depth: 2.80, rotation: 90
        )
    ]

    /// Interior walls are listed explicitly so doorways and open areas stay open.
    static let walls: [FloorPlanWall] = exteriorWalls + interiorWalls

    private static let exteriorWalls: [FloorPlanWall] = footprint.indices.map { index in
        FloorPlanWall(
            footprint[index],
            footprint[(index + 1) % footprint.count],
            style: .exterior
        )
    }

    private static let interiorWalls: [FloorPlanWall] = [
        // Living room, open to the hallway.
        .init(.init(x: 0.00, y: -7.00), .init(x: 0.00, y: 1.00)),
        .init(.init(x: -11.00, y: 1.00), .init(x: -5.00, y: 1.00)),
        .init(.init(x: -2.40, y: 1.00), .init(x: 0.00, y: 1.00)),

        // The two bedrooms, each with a door onto the hallway.
        .init(.init(x: 0.00, y: 1.00), .init(x: 2.10, y: 1.00)),
        .init(.init(x: 3.30, y: 1.00), .init(x: 5.50, y: 1.00)),
        .init(.init(x: 5.50, y: -7.00), .init(x: 5.50, y: 1.00)),
        .init(.init(x: 5.50, y: 1.00), .init(x: 7.60, y: 1.00)),
        .init(.init(x: 8.80, y: 1.00), .init(x: 11.00, y: 1.00)),

        // Laundry.
        .init(.init(x: -6.00, y: 1.00), .init(x: -6.00, y: 1.50)),
        .init(.init(x: -6.00, y: 2.60), .init(x: -6.00, y: 7.00)),

        // Hall bathroom, main bedroom and second bathroom.
        .init(.init(x: -6.00, y: 3.00), .init(x: -4.60, y: 3.00)),
        .init(.init(x: -3.50, y: 3.00), .init(x: -2.00, y: 3.00)),
        .init(.init(x: -2.00, y: 3.00), .init(x: -2.00, y: 7.00)),
        .init(.init(x: -2.00, y: 3.00), .init(x: 1.40, y: 3.00)),
        .init(.init(x: 2.60, y: 3.00), .init(x: 7.00, y: 3.00)),
        .init(.init(x: 7.00, y: 3.00), .init(x: 7.00, y: 7.00)),
        .init(.init(x: 7.00, y: 3.00), .init(x: 8.40, y: 3.00)),
        .init(.init(x: 9.50, y: 3.00), .init(x: 11.00, y: 3.00)),
    ]
}

// MARK: - Date helpers

enum OrbitDateParser {
    static func date(from value: JSONValue?) -> Date? {
        guard let value else { return nil }
        switch value {
        case .number(let timestamp):
            return Date(timeIntervalSince1970: timestamp)
        case .string(let text):
            return date(from: text)
        default:
            return nil
        }
    }

    // Creating an ISO8601DateFormatter is expensive and this runs inside
    // sorts and view bodies, so keep one of each. Parsing is thread-safe.
    private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let wholeSecondFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func date(from value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        return fractionalFormatter.date(from: value) ?? wholeSecondFormatter.date(from: value)
    }
}
