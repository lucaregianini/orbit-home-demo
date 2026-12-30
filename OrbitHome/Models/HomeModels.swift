import Foundation
#if os(iOS)
import UIKit
#endif

enum JSONValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()

        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let value): value
        case .number(let value): String(value)
        case .bool(let value): value ? "true" : "false"
        default: nil
        }
    }

    var doubleValue: Double? {
        switch self {
        case .number(let value): value
        case .string(let value): Double(value)
        default: nil
        }
    }

    var intValue: Int? {
        doubleValue.map(Int.init)
    }

    var stringArrayValue: [String]? {
        guard case .array(let values) = self else { return nil }
        return values.compactMap(\.stringValue)
    }

    var doubleArrayValue: [Double]? {
        guard case .array(let values) = self else { return nil }
        let numbers = values.compactMap(\.doubleValue)
        return numbers.count == values.count ? numbers : nil
    }
}

struct LEDRGBColor: Equatable, Sendable {
    let red: Int
    let green: Int
    let blue: Int

    init(red: Int, green: Int, blue: Int) {
        self.red = min(max(red, 0), 255)
        self.green = min(max(green, 0), 255)
        self.blue = min(max(blue, 0), 255)
    }
}

struct LEDPreset: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let rgb: LEDRGBColor

    static let aurora = LEDPreset(
        id: "aurora",
        name: "Aurora",
        rgb: LEDRGBColor(red: 64, green: 182, blue: 176)
    )
    static let violet = LEDPreset(
        id: "violet",
        name: "Violet",
        rgb: LEDRGBColor(red: 183, green: 110, blue: 176)
    )
    static let sunset = LEDPreset(
        id: "sunset",
        name: "Sunset",
        rgb: LEDRGBColor(red: 237, green: 174, blue: 77)
    )
    static let ocean = LEDPreset(
        id: "ocean",
        name: "Ocean",
        rgb: LEDRGBColor(red: 86, green: 97, blue: 212)
    )
    static let white = LEDPreset(
        id: "white",
        name: "White",
        rgb: LEDRGBColor(red: 235, green: 235, blue: 235)
    )

    static let all = [aurora, violet, sunset, ocean, white]

    static func custom(_ rgb: LEDRGBColor) -> LEDPreset {
        LEDPreset(id: "custom-\(rgb.red)-\(rgb.green)-\(rgb.blue)", name: "Custom", rgb: rgb)
    }

    static func closest(to rgb: LEDRGBColor, tolerance: Double = 62) -> LEDPreset? {
        all
            .map { preset in (preset, chromaticDistance(from: preset.rgb, to: rgb)) }
            .filter { $0.1 <= tolerance }
            .min { $0.1 < $1.1 }?
            .0
    }

    private static func chromaticDistance(from lhs: LEDRGBColor, to rhs: LEDRGBColor) -> Double {
        func normalized(_ color: LEDRGBColor) -> (Double, Double, Double) {
            let maximum = Double(max(color.red, max(color.green, color.blue)))
            guard maximum > 0 else { return (0, 0, 0) }
            return (
                Double(color.red) / maximum,
                Double(color.green) / maximum,
                Double(color.blue) / maximum
            )
        }

        let left = normalized(lhs)
        let right = normalized(rhs)
        let redDifference = (left.0 - right.0) * 255
        let greenDifference = (left.1 - right.1) * 255
        let blueDifference = (left.2 - right.2) * 255
        return sqrt(
            redDifference * redDifference
                + greenDifference * greenDifference
                + blueDifference * blueDifference
        )
    }
}

/// Colour-capable light strips that share the full LED control page.
enum LEDTarget: String, Hashable, Sendable {
    case bedroomLEDs
    case tableLEDs

    var title: String {
        switch self {
        case .bedroomLEDs: "Bedroom LEDs"
        case .tableLEDs: "Table LEDs"
        }
    }

    var shortTitle: String {
        switch self {
        case .bedroomLEDs: "LEDs"
        case .tableLEDs: "Table LEDs"
        }
    }
}

struct LEDStateSnapshot: Equatable, Sendable {
    let isAvailable: Bool
    let isOn: Bool
    let brightness: Double?
    let rgb: LEDRGBColor?

    static let unavailable = LEDStateSnapshot(
        isAvailable: false,
        isOn: false,
        brightness: nil,
        rgb: nil
    )
}

/// Everything the full light page needs from a colour light: power,
/// brightness, colour, the optional dedicated white channel, and the
/// effects the integration exposes (Tuya-style names or WLED's catalogue).
struct RGBLightSnapshot: Equatable, Sendable {
    let isAvailable: Bool
    let isOn: Bool
    let brightness: Double?
    let rgb: LEDRGBColor?
    let isWhiteMode: Bool
    let supportsWhite: Bool
    let effect: String?
    let effects: [String]

    /// WLED reports "Solid" when no animation runs.
    var activeEffect: String? {
        guard let effect, !effect.isEmpty, effect.lowercased() != "solid" else { return nil }
        return effect
    }

    static let unavailable = RGBLightSnapshot(
        isAvailable: false,
        isOn: false,
        brightness: nil,
        rgb: nil,
        isWhiteMode: false,
        supportsWhite: false,
        effect: nil,
        effects: []
    )

    /// A plain-language name for any colour, by hue: "Purple", "Warm White".
    static func colorName(for rgb: LEDRGBColor) -> String {
        let r = Double(rgb.red) / 255, g = Double(rgb.green) / 255, b = Double(rgb.blue) / 255
        let maximum = max(r, g, b), minimum = min(r, g, b)
        let delta = maximum - minimum
        guard maximum > 0 else { return "Off" }
        let saturation = delta / maximum
        if saturation < 0.2 { return "White" }

        var hue: Double
        if maximum == r {
            hue = 60 * ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        } else if maximum == g {
            hue = 60 * ((b - r) / delta + 2)
        } else {
            hue = 60 * ((r - g) / delta + 4)
        }
        if hue < 0 { hue += 360 }

        if saturation < 0.55, hue >= 15, hue < 50 { return "Warm White" }
        switch hue {
        case ..<12, 345...: return "Red"
        case ..<40: return "Orange"
        case ..<52: return "Amber"
        case ..<68: return "Yellow"
        case ..<100: return "Lime"
        case ..<145: return "Green"
        case ..<170: return "Mint"
        case ..<195: return "Cyan"
        case ..<220: return "Sky Blue"
        case ..<248: return "Blue"
        case ..<268: return "Indigo"
        case ..<290: return "Purple"
        case ..<320: return "Magenta"
        default: return "Pink"
        }
    }

    /// "blue_fade" -> "Blue Fade"; WLED names are already title case.
    static func displayName(forEffect effect: String) -> String {
        guard effect.contains("_") || effect == effect.lowercased() else { return effect }
        return effect
            .split(separator: "_")
            .map { word in
                let lower = word.lowercased()
                return ["rb", "rg", "gb"].contains(lower) ? lower.uppercased() : lower.capitalized
            }
            .joined(separator: " ")
    }
}

struct HAEntityState: Codable, Equatable, Identifiable, Sendable {
    let entityID: String
    var state: String
    var attributes: [String: JSONValue]
    let lastChanged: String?
    let lastUpdated: String?

    var id: String { entityID }

    enum CodingKeys: String, CodingKey {
        case entityID = "entity_id"
        case state
        case attributes
        case lastChanged = "last_changed"
        case lastUpdated = "last_updated"
    }

    var friendlyName: String {
        attributes["friendly_name"]?.stringValue ?? entityID
    }

    var isOn: Bool {
        ["on", "playing", "cleaning", "heat", "cool", "fan_only", "dry"].contains(state)
    }

    var numericState: Double? {
        Double(state)
    }

    func attribute(_ key: String) -> String? {
        attributes[key]?.stringValue
    }

    func numberAttribute(_ key: String) -> Double? {
        attributes[key]?.doubleValue
    }

    static func preview(
        _ entityID: String,
        state: String,
        name: String,
        attributes: [String: JSONValue] = [:]
    ) -> HAEntityState {
        var mergedAttributes = attributes
        mergedAttributes["friendly_name"] = .string(name)

        return HAEntityState(
            entityID: entityID,
            state: state,
            attributes: mergedAttributes,
            lastChanged: nil,
            lastUpdated: nil
        )
    }
}

/// Compact Recorder history point returned by Home Assistant's history API.
/// This lives in the shared model file because the REST client is also built by
/// the widget extension.
struct HAHistoryState: Codable, Hashable, Sendable {
    let entityID: String?
    let state: String
    let lastChanged: String?
    let lastUpdated: String?

    enum CodingKeys: String, CodingKey {
        case entityID = "entity_id"
        case state
        case lastChanged = "last_changed"
        case lastUpdated = "last_updated"
    }
}

/// Logbook timestamps are numbers in current HA responses, but some versions
/// serialize them as ISO-8601 strings. `JSONValue` safely accepts both.
struct HALogbookEntry: Codable, Sendable {
    let when: JSONValue?
    let entityID: String?
    let name: String?
    let state: String?
    let message: String?
    let domain: String?

    enum CodingKeys: String, CodingKey {
        case when
        case entityID = "entity_id"
        case name
        case state
        case message
        case domain
    }
}

enum ConnectionPhase: Equatable, Sendable {
    case demo
    case connecting
    case connected
    case reconnecting
    case unavailable(String)

    var title: String {
        switch self {
        case .demo: "Demo"
        case .connecting: "Connecting"
        case .connected: "Live"
        case .reconnecting: "Reconnecting"
        case .unavailable: "Offline"
        }
    }

    var symbol: String {
        switch self {
        case .demo: "sparkles"
        case .connecting, .reconnecting: "arrow.trianglehead.2.clockwise.rotate.90"
        case .connected: "checkmark.circle.fill"
        case .unavailable: "exclamationmark.triangle.fill"
        }
    }
}

struct BambuPrinterEntityCatalog: Codable, Equatable, Sendable {
    private static let prefix = "demo_printer"

    var printStatus = "sensor.\(prefix)_print_status"
    var printProgress = "sensor.\(prefix)_print_progress"
    var taskName = "sensor.\(prefix)_task_name"
    var currentStage = "sensor.\(prefix)_current_stage"
    var remainingTime = "sensor.\(prefix)_remaining_time"
    var currentLayer = "sensor.\(prefix)_current_layer"
    var totalLayerCount = "sensor.\(prefix)_total_layer_count"
    var nozzleTemperature = "sensor.\(prefix)_nozzle_temperature"
    var nozzleTargetTemperature = "sensor.\(prefix)_nozzle_target_temperature"
    var bedTemperature = "sensor.\(prefix)_bed_temperature"
    var bedTargetTemperature = "sensor.\(prefix)_bed_target_temperature"
    var activeTray = "sensor.\(prefix)_active_tray"
    var chamberLight = "light.\(prefix)_chamber_light"
    var printCoolingFan = "switch.printer_fan_print_cooling_fan"
    var coverImage = "image.\(prefix)_cover_image"
    var amsTray1 = "sensor.\(prefix)_ams_17_tray_1"
    var amsTray2 = "sensor.\(prefix)_ams_17_tray_2"
    var amsTray3 = "sensor.\(prefix)_ams_17_tray_3"
    var amsTray4 = "sensor.\(prefix)_ams_17_tray_4"

    // Filament drying cabinet next to the printer: an MC-38 reed switch and a
    // DHT11 on the WLED controller that also drives the spool lights.
    var filamentBoxDoor = "binary_sensor.wled_door"
    var filamentBoxHumidity = "sensor.wled_humidity"
    var filamentBoxTemperature = "sensor.wled_temperature"
    var filamentBoxLight = "light.alex_s_bedroom_filaments"

    var filamentBoxEntityIDs: [String] {
        [filamentBoxDoor, filamentBoxHumidity, filamentBoxTemperature, filamentBoxLight]
    }

    var allEntityIDs: [String] {
        [
            printStatus,
            printProgress,
            taskName,
            currentStage,
            remainingTime,
            currentLayer,
            totalLayerCount,
            nozzleTemperature,
            nozzleTargetTemperature,
            bedTemperature,
            bedTargetTemperature,
            activeTray,
            chamberLight,
            printCoolingFan,
            coverImage,
            amsTray1,
            amsTray2,
            amsTray3,
            amsTray4
        ]
    }
}

extension BambuPrinterEntityCatalog {
    enum CodingKeys: String, CodingKey {
        case printStatus, printProgress, taskName, currentStage, remainingTime
        case currentLayer, totalLayerCount, nozzleTemperature, nozzleTargetTemperature
        case bedTemperature, bedTargetTemperature, activeTray, chamberLight, printCoolingFan
        case coverImage, amsTray1, amsTray2, amsTray3, amsTray4
        case filamentBoxDoor, filamentBoxHumidity, filamentBoxTemperature, filamentBoxLight
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self()

        func decoded(_ key: CodingKeys, fallback: String) -> String {
            guard let value = try? container.decode(String.self, forKey: key),
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return fallback
            }
            return value
        }

        printStatus = decoded(.printStatus, fallback: defaults.printStatus)
        printProgress = decoded(.printProgress, fallback: defaults.printProgress)
        taskName = decoded(.taskName, fallback: defaults.taskName)
        currentStage = decoded(.currentStage, fallback: defaults.currentStage)
        remainingTime = decoded(.remainingTime, fallback: defaults.remainingTime)
        currentLayer = decoded(.currentLayer, fallback: defaults.currentLayer)
        totalLayerCount = decoded(.totalLayerCount, fallback: defaults.totalLayerCount)
        nozzleTemperature = decoded(.nozzleTemperature, fallback: defaults.nozzleTemperature)
        nozzleTargetTemperature = decoded(.nozzleTargetTemperature, fallback: defaults.nozzleTargetTemperature)
        bedTemperature = decoded(.bedTemperature, fallback: defaults.bedTemperature)
        bedTargetTemperature = decoded(.bedTargetTemperature, fallback: defaults.bedTargetTemperature)
        activeTray = decoded(.activeTray, fallback: defaults.activeTray)
        chamberLight = decoded(.chamberLight, fallback: defaults.chamberLight)
        printCoolingFan = decoded(.printCoolingFan, fallback: defaults.printCoolingFan)
        coverImage = decoded(.coverImage, fallback: defaults.coverImage)
        amsTray1 = decoded(.amsTray1, fallback: defaults.amsTray1)
        amsTray2 = decoded(.amsTray2, fallback: defaults.amsTray2)
        amsTray3 = decoded(.amsTray3, fallback: defaults.amsTray3)
        amsTray4 = decoded(.amsTray4, fallback: defaults.amsTray4)
        filamentBoxDoor = decoded(.filamentBoxDoor, fallback: defaults.filamentBoxDoor)
        filamentBoxHumidity = decoded(.filamentBoxHumidity, fallback: defaults.filamentBoxHumidity)
        filamentBoxTemperature = decoded(.filamentBoxTemperature, fallback: defaults.filamentBoxTemperature)
        filamentBoxLight = decoded(.filamentBoxLight, fallback: defaults.filamentBoxLight)
    }
}

struct EntityCatalog: Codable, Equatable, Sendable {
    // Confirmed identifiers from Alex's current Home Assistant setup.
    var bulbOne = "switch.bulb_one"
    var bulbTwo = "switch.bulb_two"
    var balconyDoor = "binary_sensor.alex_s_bedroom_bedroom_hub_balcony_door"
    var bedroomPresence = "binary_sensor.alex_s_bedroom_bedroom_hub_bedroom_presence"
    var bedroomTemperature = "sensor.alex_s_bedroom_bedroom_hub_bedroom_temperature_2"
    var bedroomAC = "climate.bedroom_ac"
    var bedroomACTurboScene = "scene.ac_turbo"
    var bedroomACLightScene = "scene.ac_light"
    var vacuum = "vacuum.demo_vacuum"
    var vacuumBattery = "sensor.demo_vacuum_battery_level_p_3_1"
    var vacuumCleaningArea = "sensor.demo_vacuum_cleaning_area_p_2_6"
    var vacuumCleaningTime = "sensor.demo_vacuum_cleaning_time_p_2_7"
    var vacuumCleaningProgress = "sensor.demo_vacuum_cleaning_progress_p_2_89"
    var weather = "weather.forecast_home"
    var bedroomHumidity = "sensor.alex_s_bedroom_bedroom_hub_bedroom_humidity_2"
    var bedroomLux = "sensor.alex_s_bedroom_bedroom_hub_bedroom_illuminance"
    var bedroomLEDs = "light.alex_s_bedroom_leds"
    var alexBackboardLEDs = "switch.backboard_leds"
    var alexBatteryBoxLights = "light.alex_s_bedroom_battery_box_flipper_battery_box_power"
    var alexTableLEDs = "light.alex_s_bedroom_table_lights"
    var appleTV = "media_player.alex_s_bedroom_alex_s_bedroom"
    var sleepCoolScript = "scene.sleep_cool_summer"
    var sleepWarmScript = "scene.sleep_cool_winter"
    var vacuumRoomScript = "script.orbit_home_clean_rooms"

    // Xiaomi Home select entities used by the native cleaning-settings card.
    var vacuumCleaningMode = "select.demo_vacuum_sweep_mop_type_p_2_4"
    var vacuumSuction = "select.demo_vacuum_mode_p_2_9"
    var vacuumPasses = "select.demo_vacuum_clean_times_p_2_8"
    var vacuumRoute = "select.demo_vacuum_sweep_route_p_2_74"
    var vacuumMopWater = "select.demo_vacuum_mop_water_output_level_p_2_10"
    var vacuumObstacleAvoidance = "select.demo_vacuum_obstacle_avoidance_strategy_p_2_75"

    // Whole-home entities.
    var livingRoomAC = "climate.living_room_living_room_ir_hub_living_room_ac"
    var sofaAC = "climate.sofa_hub_sofa_ac"
    var livingRoomBalconyDoor = "binary_sensor.sofa_hub_living_room_balcony_door"
    var livingRoomTemperature = "sensor.living_room_living_room_ir_hub_living_room_temperature"
    var livingRoomHumidity = "sensor.living_room_living_room_ir_hub_living_room_humidity"
    var livingRoomTV = "media_player.living_room_living_room_tv_television"
    var livingRoomCamera = "camera.mi_360_camera"

    var alexPCMediaPlayer = "media_player.desktop_pc"
    var alexPCShutdown = "button.desktop_pc_shutdown"

    var printerBlackInk = "sensor.hp_deskjet_2700_series_black_ink"
    var printerTriColorInk = "sensor.hp_deskjet_2700_series_tri_color_ink"
    var bambuPrinter = BambuPrinterEntityCatalog()

    var miaAC = "climate.mia_s_bedroom_mia_s_room_hub_mia_s_ac"
    var miaTV = "media_player.mia_s_bedroom_mia_s_bedroom_tv_smart_tv"
    var miaTemperature = "sensor.mia_s_bedroom_mia_s_room_hub_mia_s_room_temperature"
    var miaHumidity = "sensor.mia_s_bedroom_mia_s_room_hub_mia_s_room_humidity"
    var miaLEDs = "light.mia_s_bedroom_mia_s_leds"
    // Home Assistant's confirmed presence helper is the source of truth. It
    // combines Wi-Fi and GPS without making Orbit Home reimplement that logic.
    // Kept as a literal because this shared model is also compiled by the Watch target,
    // which intentionally does not include OrbitFeatureModels.swift.
    var miaPerson = "input_boolean.mia_home_confirmed"
    var theoPerson = "input_boolean.theo_home_confirmed"

    var masterBedroomAC = "climate.master_bedroom_hub_master_bedroom_ac"
    var masterBedroomTV = "media_player.master_bedroom_master_bedroom_tv"
    var masterBedroomTemperature = "sensor.master_bedroom_master_bedroom_hub_master_bedroom_temperature"
    var masterBedroomHumidity = "sensor.master_bedroom_master_bedroom_hub_master_bedroom_humidity"

    var laundryTemperature = "sensor.laundry_hub_laundry_room_temperature"
    var laundryHumidity = "sensor.laundry_hub_laundry_room_humidity"
    var laundryFan = "fan.laundry_room_fan"
    var dogFeederDispense = "button.dog_feeder_dispense"

    var bedroomBalconyDoorACProtection = "automation.bedroom_balcony_door_ac_protection"
    var bedroomLightsOffWithoutPresence = "automation.bedroom_lights_off_without_presence"
    var bedroomPresenceACPauseRestore = "automation.bedroom_presence_ac_pause_and_restore"
    var bedroomPresenceLighting = "automation.bedroom_presence_lighting"
    var laundryFanTemperatureControl = "automation.laundry_room_fan_temperature_control"
    var livingRoomACSunriseCool = "automation.living_room_ac_sunrise_cool_19degc_high"
    var homeLastPersonLeft = "automation.home_last_person_left"

    // The Apple TV remote is confirmed. Scene helpers remain optional because
    // Orbit Home has safe built-in fallbacks for the mapped devices.
    var appleTVRemote = "remote.alex_s_bedroom_alex_s_bedroom"
    var alexAllOffScript = ""
    var momGoodNightScript = ""
    var wholeHomeAllOffScript = ""
    var miaGoodNightScript = ""

    // Alex's DIY Find My trackers (ESP32-C3 + hass-FindMy), confirmed in HA.
    // Several trackers can be listed comma-separated.
    var alexTrackers = "device_tracker.findmy_c3tracker, device_tracker.findmy_backpack"

    var alexTrackerIDs: [String] {
        alexTrackers
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Find My Rooms sensor for a tracker: `device_tracker.findmy_<id>` ->
    /// `sensor.<id>_near` (confirmed in HA for c3tracker and backpack).
    static func nearSensorID(forTracker entityID: String) -> String? {
        let prefix = "device_tracker.findmy_"
        guard entityID.hasPrefix(prefix) else { return nil }
        let id = entityID.dropFirst(prefix.count)
        return id.isEmpty ? nil : "sensor.\(id)_near"
    }

    var alexTrackerNearSensorIDs: [String] {
        alexTrackerIDs.compactMap(Self.nearSensorID(forTracker:))
    }

    init() { }

    private enum CodingKeys: String, CodingKey {
        case bulbOne
        case bulbTwo
        case balconyDoor
        case bedroomPresence
        case bedroomTemperature
        case bedroomAC
        case bedroomACTurboScene
        case bedroomACLightScene
        case vacuum
        case vacuumBattery
        case vacuumCleaningArea
        case vacuumCleaningTime
        case vacuumCleaningProgress
        case weather
        case bedroomHumidity
        case bedroomLux
        case bedroomLEDs
        case alexBackboardLEDs
        case alexBatteryBoxLights
        case alexTableLEDs
        case appleTV
        case sleepCoolScript
        case sleepWarmScript
        case vacuumRoomScript
        case vacuumCleaningMode
        case vacuumSuction
        case vacuumPasses
        case vacuumRoute
        case vacuumMopWater
        case vacuumObstacleAvoidance
        case livingRoomAC
        case sofaAC
        case livingRoomBalconyDoor
        case livingRoomTemperature
        case livingRoomHumidity
        case livingRoomTV
        case livingRoomCamera
        case alexPCMediaPlayer
        case alexPCShutdown
        case printerBlackInk
        case printerTriColorInk
        case bambuPrinter
        case miaAC
        case miaTV
        case miaTemperature
        case miaHumidity
        case miaLEDs
        case miaPerson
        case theoPerson
        case masterBedroomAC
        case masterBedroomTV
        case masterBedroomTemperature
        case masterBedroomHumidity
        case laundryTemperature
        case laundryHumidity
        case laundryFan
        case dogFeederDispense
        case bedroomBalconyDoorACProtection
        case bedroomLightsOffWithoutPresence
        case bedroomPresenceACPauseRestore
        case bedroomPresenceLighting
        case laundryFanTemperatureControl
        case livingRoomACSunriseCool
        case homeLastPersonLeft
        case appleTVRemote
        case alexAllOffScript
        case momGoodNightScript
        case wholeHomeAllOffScript
        case miaGoodNightScript
        case alexTrackers
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = EntityCatalog()

        func decoded(_ key: CodingKeys, fallback: String) -> String {
            guard let value = try? container.decode(String.self, forKey: key),
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return fallback
            }
            return value
        }

        bulbOne = decoded(.bulbOne, fallback: defaults.bulbOne)
        bulbTwo = decoded(.bulbTwo, fallback: defaults.bulbTwo)
        balconyDoor = decoded(.balconyDoor, fallback: defaults.balconyDoor)
        bedroomPresence = decoded(.bedroomPresence, fallback: defaults.bedroomPresence)
        bedroomTemperature = decoded(.bedroomTemperature, fallback: defaults.bedroomTemperature)
        bedroomAC = decoded(.bedroomAC, fallback: defaults.bedroomAC)
        bedroomACTurboScene = decoded(.bedroomACTurboScene, fallback: defaults.bedroomACTurboScene)
        bedroomACLightScene = decoded(.bedroomACLightScene, fallback: defaults.bedroomACLightScene)
        vacuum = decoded(.vacuum, fallback: defaults.vacuum)
        vacuumBattery = decoded(.vacuumBattery, fallback: defaults.vacuumBattery)
        vacuumCleaningArea = decoded(.vacuumCleaningArea, fallback: defaults.vacuumCleaningArea)
        vacuumCleaningTime = decoded(.vacuumCleaningTime, fallback: defaults.vacuumCleaningTime)
        vacuumCleaningProgress = decoded(
            .vacuumCleaningProgress,
            fallback: defaults.vacuumCleaningProgress
        )
        weather = decoded(.weather, fallback: defaults.weather)
        bedroomHumidity = decoded(.bedroomHumidity, fallback: defaults.bedroomHumidity)
        bedroomLux = decoded(.bedroomLux, fallback: defaults.bedroomLux)
        bedroomLEDs = decoded(.bedroomLEDs, fallback: defaults.bedroomLEDs)
        alexBackboardLEDs = decoded(.alexBackboardLEDs, fallback: defaults.alexBackboardLEDs)
        alexBatteryBoxLights = decoded(
            .alexBatteryBoxLights,
            fallback: defaults.alexBatteryBoxLights
        )
        alexTableLEDs = decoded(.alexTableLEDs, fallback: defaults.alexTableLEDs)
        appleTV = decoded(.appleTV, fallback: defaults.appleTV)
        sleepCoolScript = decoded(.sleepCoolScript, fallback: defaults.sleepCoolScript)
        sleepWarmScript = decoded(.sleepWarmScript, fallback: defaults.sleepWarmScript)
        vacuumRoomScript = decoded(.vacuumRoomScript, fallback: defaults.vacuumRoomScript)
        vacuumCleaningMode = decoded(.vacuumCleaningMode, fallback: defaults.vacuumCleaningMode)
        vacuumSuction = decoded(.vacuumSuction, fallback: defaults.vacuumSuction)
        vacuumPasses = decoded(.vacuumPasses, fallback: defaults.vacuumPasses)
        vacuumRoute = decoded(.vacuumRoute, fallback: defaults.vacuumRoute)
        vacuumMopWater = decoded(.vacuumMopWater, fallback: defaults.vacuumMopWater)
        vacuumObstacleAvoidance = decoded(
            .vacuumObstacleAvoidance,
            fallback: defaults.vacuumObstacleAvoidance
        )
        livingRoomAC = decoded(.livingRoomAC, fallback: defaults.livingRoomAC)
        sofaAC = decoded(.sofaAC, fallback: defaults.sofaAC)
        livingRoomBalconyDoor = decoded(
            .livingRoomBalconyDoor,
            fallback: defaults.livingRoomBalconyDoor
        )
        livingRoomTemperature = decoded(.livingRoomTemperature, fallback: defaults.livingRoomTemperature)
        livingRoomHumidity = decoded(.livingRoomHumidity, fallback: defaults.livingRoomHumidity)
        livingRoomTV = decoded(.livingRoomTV, fallback: defaults.livingRoomTV)
        livingRoomCamera = decoded(.livingRoomCamera, fallback: defaults.livingRoomCamera)
        alexPCMediaPlayer = decoded(.alexPCMediaPlayer, fallback: defaults.alexPCMediaPlayer)
        alexPCShutdown = decoded(.alexPCShutdown, fallback: defaults.alexPCShutdown)
        printerBlackInk = decoded(.printerBlackInk, fallback: defaults.printerBlackInk)
        printerTriColorInk = decoded(.printerTriColorInk, fallback: defaults.printerTriColorInk)
        bambuPrinter = (try? container.decode(BambuPrinterEntityCatalog.self, forKey: .bambuPrinter))
            ?? defaults.bambuPrinter
        miaAC = decoded(.miaAC, fallback: defaults.miaAC)
        miaTV = decoded(.miaTV, fallback: defaults.miaTV)
        miaTemperature = decoded(.miaTemperature, fallback: defaults.miaTemperature)
        miaHumidity = decoded(.miaHumidity, fallback: defaults.miaHumidity)
        miaLEDs = decoded(.miaLEDs, fallback: defaults.miaLEDs)
        let decodedMiaPerson = decoded(.miaPerson, fallback: defaults.miaPerson)
        miaPerson = decodedMiaPerson.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaults.miaPerson
            : decodedMiaPerson
        let decodedTheoPerson = decoded(.theoPerson, fallback: defaults.theoPerson)
        theoPerson = decodedTheoPerson.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaults.theoPerson
            : decodedTheoPerson
        masterBedroomAC = decoded(.masterBedroomAC, fallback: defaults.masterBedroomAC)
        masterBedroomTV = decoded(.masterBedroomTV, fallback: defaults.masterBedroomTV)
        masterBedroomTemperature = decoded(
            .masterBedroomTemperature,
            fallback: defaults.masterBedroomTemperature
        )
        masterBedroomHumidity = decoded(
            .masterBedroomHumidity,
            fallback: defaults.masterBedroomHumidity
        )
        laundryTemperature = decoded(.laundryTemperature, fallback: defaults.laundryTemperature)
        laundryHumidity = decoded(.laundryHumidity, fallback: defaults.laundryHumidity)
        laundryFan = decoded(.laundryFan, fallback: defaults.laundryFan)
        dogFeederDispense = decoded(.dogFeederDispense, fallback: defaults.dogFeederDispense)
        bedroomBalconyDoorACProtection = decoded(
            .bedroomBalconyDoorACProtection,
            fallback: defaults.bedroomBalconyDoorACProtection
        )
        bedroomLightsOffWithoutPresence = decoded(
            .bedroomLightsOffWithoutPresence,
            fallback: defaults.bedroomLightsOffWithoutPresence
        )
        bedroomPresenceACPauseRestore = decoded(
            .bedroomPresenceACPauseRestore,
            fallback: defaults.bedroomPresenceACPauseRestore
        )
        bedroomPresenceLighting = decoded(
            .bedroomPresenceLighting,
            fallback: defaults.bedroomPresenceLighting
        )
        laundryFanTemperatureControl = decoded(
            .laundryFanTemperatureControl,
            fallback: defaults.laundryFanTemperatureControl
        )
        livingRoomACSunriseCool = decoded(
            .livingRoomACSunriseCool,
            fallback: defaults.livingRoomACSunriseCool
        )
        homeLastPersonLeft = decoded(.homeLastPersonLeft, fallback: defaults.homeLastPersonLeft)
        appleTVRemote = decoded(.appleTVRemote, fallback: defaults.appleTVRemote)
        alexAllOffScript = decoded(.alexAllOffScript, fallback: defaults.alexAllOffScript)
        momGoodNightScript = decoded(.momGoodNightScript, fallback: defaults.momGoodNightScript)
        wholeHomeAllOffScript = decoded(.wholeHomeAllOffScript, fallback: defaults.wholeHomeAllOffScript)
        miaGoodNightScript = decoded(
            .miaGoodNightScript,
            fallback: defaults.miaGoodNightScript
        )
        alexTrackers = decoded(.alexTrackers, fallback: defaults.alexTrackers)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(bulbOne, forKey: .bulbOne)
        try container.encode(bulbTwo, forKey: .bulbTwo)
        try container.encode(balconyDoor, forKey: .balconyDoor)
        try container.encode(bedroomPresence, forKey: .bedroomPresence)
        try container.encode(bedroomTemperature, forKey: .bedroomTemperature)
        try container.encode(bedroomAC, forKey: .bedroomAC)
        try container.encode(bedroomACTurboScene, forKey: .bedroomACTurboScene)
        try container.encode(bedroomACLightScene, forKey: .bedroomACLightScene)
        try container.encode(vacuum, forKey: .vacuum)
        try container.encode(vacuumBattery, forKey: .vacuumBattery)
        try container.encode(vacuumCleaningArea, forKey: .vacuumCleaningArea)
        try container.encode(vacuumCleaningTime, forKey: .vacuumCleaningTime)
        try container.encode(vacuumCleaningProgress, forKey: .vacuumCleaningProgress)
        try container.encode(weather, forKey: .weather)
        try container.encode(bedroomHumidity, forKey: .bedroomHumidity)
        try container.encode(bedroomLux, forKey: .bedroomLux)
        try container.encode(bedroomLEDs, forKey: .bedroomLEDs)
        try container.encode(alexBackboardLEDs, forKey: .alexBackboardLEDs)
        try container.encode(alexBatteryBoxLights, forKey: .alexBatteryBoxLights)
        try container.encode(alexTableLEDs, forKey: .alexTableLEDs)
        try container.encode(appleTV, forKey: .appleTV)
        try container.encode(sleepCoolScript, forKey: .sleepCoolScript)
        try container.encode(sleepWarmScript, forKey: .sleepWarmScript)
        try container.encode(vacuumRoomScript, forKey: .vacuumRoomScript)
        try container.encode(vacuumCleaningMode, forKey: .vacuumCleaningMode)
        try container.encode(vacuumSuction, forKey: .vacuumSuction)
        try container.encode(vacuumPasses, forKey: .vacuumPasses)
        try container.encode(vacuumRoute, forKey: .vacuumRoute)
        try container.encode(vacuumMopWater, forKey: .vacuumMopWater)
        try container.encode(vacuumObstacleAvoidance, forKey: .vacuumObstacleAvoidance)
        try container.encode(livingRoomAC, forKey: .livingRoomAC)
        try container.encode(sofaAC, forKey: .sofaAC)
        try container.encode(livingRoomBalconyDoor, forKey: .livingRoomBalconyDoor)
        try container.encode(livingRoomTemperature, forKey: .livingRoomTemperature)
        try container.encode(livingRoomHumidity, forKey: .livingRoomHumidity)
        try container.encode(livingRoomTV, forKey: .livingRoomTV)
        try container.encode(livingRoomCamera, forKey: .livingRoomCamera)
        try container.encode(alexPCMediaPlayer, forKey: .alexPCMediaPlayer)
        try container.encode(alexPCShutdown, forKey: .alexPCShutdown)
        try container.encode(printerBlackInk, forKey: .printerBlackInk)
        try container.encode(printerTriColorInk, forKey: .printerTriColorInk)
        try container.encode(bambuPrinter, forKey: .bambuPrinter)
        try container.encode(miaAC, forKey: .miaAC)
        try container.encode(miaTV, forKey: .miaTV)
        try container.encode(miaTemperature, forKey: .miaTemperature)
        try container.encode(miaHumidity, forKey: .miaHumidity)
        try container.encode(miaLEDs, forKey: .miaLEDs)
        try container.encode(miaPerson, forKey: .miaPerson)
        try container.encode(theoPerson, forKey: .theoPerson)
        try container.encode(masterBedroomAC, forKey: .masterBedroomAC)
        try container.encode(masterBedroomTV, forKey: .masterBedroomTV)
        try container.encode(masterBedroomTemperature, forKey: .masterBedroomTemperature)
        try container.encode(masterBedroomHumidity, forKey: .masterBedroomHumidity)
        try container.encode(laundryTemperature, forKey: .laundryTemperature)
        try container.encode(laundryHumidity, forKey: .laundryHumidity)
        try container.encode(laundryFan, forKey: .laundryFan)
        try container.encode(dogFeederDispense, forKey: .dogFeederDispense)
        try container.encode(
            bedroomBalconyDoorACProtection,
            forKey: .bedroomBalconyDoorACProtection
        )
        try container.encode(
            bedroomLightsOffWithoutPresence,
            forKey: .bedroomLightsOffWithoutPresence
        )
        try container.encode(
            bedroomPresenceACPauseRestore,
            forKey: .bedroomPresenceACPauseRestore
        )
        try container.encode(bedroomPresenceLighting, forKey: .bedroomPresenceLighting)
        try container.encode(
            laundryFanTemperatureControl,
            forKey: .laundryFanTemperatureControl
        )
        try container.encode(livingRoomACSunriseCool, forKey: .livingRoomACSunriseCool)
        try container.encode(homeLastPersonLeft, forKey: .homeLastPersonLeft)
        try container.encode(appleTVRemote, forKey: .appleTVRemote)
        try container.encode(alexAllOffScript, forKey: .alexAllOffScript)
        try container.encode(momGoodNightScript, forKey: .momGoodNightScript)
        try container.encode(wholeHomeAllOffScript, forKey: .wholeHomeAllOffScript)
        try container.encode(miaGoodNightScript, forKey: .miaGoodNightScript)
        try container.encode(alexTrackers, forKey: .alexTrackers)
    }
}

/// One DIY Find My tracker as reported by hass-FindMy's device_tracker.
/// Location comes from Apple's crowd-sourced network, so it can be minutes old.
struct FindMyTrackerSnapshot: Identifiable, Equatable, Sendable {
    enum BatteryLevel: String, Sendable {
        case full = "Full"
        case medium = "Medium"
        case low = "Low"
        case critical = "Critical"

        /// hass-FindMy reports the 2-bit Find My battery status as 90/65/40/15.
        init?(percent: Double?) {
            guard let percent else { return nil }
            switch percent {
            case 80...: self = .full
            case 50..<80: self = .medium
            case 30..<50: self = .low
            default: self = .critical
            }
        }

        var symbol: String {
            switch self {
            case .full: "battery.100percent"
            case .medium: "battery.75percent"
            case .low: "battery.25percent"
            case .critical: "battery.0percent"
            }
        }
    }

    let entityID: String
    let name: String
    let zoneState: String
    let isAvailable: Bool
    let latitude: Double?
    let longitude: Double?
    let accuracyMeters: Double?
    let batteryPercent: Double?
    let lastSeen: Date?
    /// Room hub currently hearing the tracker over Bluetooth (Find My Rooms
    /// integration), e.g. "Laundry". Nil when no hub has heard it recently.
    var nearRoom: String? = nil

    var id: String { entityID }
    /// A hub hearing it is proof it is home, even if Apple's last report is older.
    var isHome: Bool { zoneState == "home" || nearRoom != nil }
    var batteryLevel: BatteryLevel? { BatteryLevel(percent: batteryPercent) }
    var hasLocation: Bool { latitude != nil && longitude != nil }

    var zoneLabel: String {
        // Big open hallways: say "near" a hub, never "in" a room.
        if let nearRoom { return "Near \(nearRoom)" }
        guard isAvailable else { return "Unavailable" }
        switch zoneState {
        case "home": return "Home"
        case "not_home": return "Away"
        default: return zoneState.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

enum HouseholdProfile: String, Codable, CaseIterable, Identifiable, Sendable {
    case nora
    case alex
    case mia
    case theo

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nora: "Nora"
        case .alex: "Alex"
        case .mia: "Mia"
        case .theo: "Theo"
        }
    }

    var subtitle: String {
        switch self {
        case .nora: "Master bedroom · Home overview"
        case .alex: "Alex's bedroom · Personal controls"
        case .mia: "Mia's bedroom · Shared spaces"
        case .theo: "Master bedroom · Home overview"
        }
    }

    var symbol: String {
        switch self {
        case .nora: "heart.fill"
        case .alex: "sparkles"
        case .mia: "star.fill"
        case .theo: "person.crop.circle.fill"
        }
    }
}

/// The compact setup package sent from Orbit Home on iPhone to Apple Watch.
/// It remains UI-free so both app targets use exactly the same schema.
struct OrbitWatchConfiguration: Codable, Sendable {
    let baseURL: String
    let token: String
    let catalog: EntityCatalog
    let profile: HouseholdProfile
}

enum HomeRoom: String, CaseIterable, Identifiable, Hashable, Sendable {
    case livingRoom
    case alexBedroom
    case miaBedroom
    case masterBedroom
    case laundryRoom
    case cleaning

    var id: String { rawValue }

    var name: String {
        switch self {
        case .livingRoom: "Living Room"
        case .alexBedroom: "Alex's Bedroom"
        case .miaBedroom: "Mia's Bedroom"
        case .masterBedroom: "Master Bedroom"
        case .laundryRoom: "Laundry Room"
        case .cleaning: "Cleaning"
        }
    }

    var symbol: String {
        switch self {
        case .livingRoom: "sofa.fill"
        case .alexBedroom, .miaBedroom, .masterBedroom: "bed.double.fill"
        case .laundryRoom: "washer.fill"
        case .cleaning:
#if os(iOS)
            UIDevice.current.userInterfaceIdiom == .pad ? "fanblades.fill" : "robotic.vacuum.fill"
#else
            "robotic.vacuum.fill"
#endif
        }
    }
}

struct VacuumRoom: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let symbol: String

    static let currentMapID = 1
    static let currentMapName = "Demo map"

    static let all: [VacuumRoom] = [
        VacuumRoom(id: 1, name: "Alex's Bedroom", symbol: "bed.double.fill"),
        VacuumRoom(id: 2, name: "Living Room", symbol: "sofa.fill"),
        VacuumRoom(id: 3, name: "Kitchen", symbol: "fork.knife"),
        VacuumRoom(id: 4, name: "Hallways", symbol: "arrow.left.and.right"),
        VacuumRoom(id: 5, name: "Mia's Bedroom", symbol: "bed.double.fill"),
        VacuumRoom(id: 6, name: "Laundry Room", symbol: "washer.fill"),
        VacuumRoom(id: 7, name: "Hallway Bathroom", symbol: "shower.fill"),
        VacuumRoom(id: 8, name: "Living Room Bathroom", symbol: "bathtub.fill")
    ]
}

enum HomeCommandError: LocalizedError {
    case missingEntity(String)
    case invalidURL
    case missingCredentials
    case unexpectedResponse
    case server(statusCode: Int, message: String)
    case authenticationFailed
    case connectionFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingEntity(let name): "Add the \(name) entity in Settings first."
        case .invalidURL: "Enter a complete Home Assistant URL, including https://."
        case .missingCredentials: "Your Home Assistant URL or token is missing."
        case .unexpectedResponse: "Home Assistant returned an unexpected response."
        case .server(let statusCode, let message): "Home Assistant error \(statusCode): \(message)"
        case .authenticationFailed: "Home Assistant rejected the access token."
        case .connectionFailed(let message): message
        }
    }
}
