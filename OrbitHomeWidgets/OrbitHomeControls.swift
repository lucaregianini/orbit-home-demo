import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct AlexLampsControl: ControlWidget {
    static let kind = "com.alex.OrbitHome.control.alex-lamps"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: Provider()) { isOn in
            ControlWidgetToggle(
                "Alex's Lamps",
                isOn: isOn,
                action: SetAlexLampsIntent(),
                valueLabel: { value in
                    Label(value ? "On" : "Off", systemImage: value ? "lightbulb.fill" : "lightbulb")
                }
            )
        }
        .displayName("Alex's Lamps")
        .description("Turn both of Alex's bedroom lamps on or off.")
    }

    struct Provider: ControlValueProvider {
        let previewValue = false

        func currentValue() async throws -> Bool {
            try await OrbitIntentRuntime.alexLampsAreOn()
        }
    }
}

@available(iOS 18.0, *)
struct AlexACControl: ControlWidget {
    static let kind = "com.alex.OrbitHome.control.alex-ac"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: Provider()) { isOn in
            ControlWidgetToggle(
                "Alex's AC",
                isOn: isOn,
                action: SetAlexACIntent(),
                valueLabel: { value in
                    Label(value ? "On" : "Off", systemImage: "snowflake")
                }
            )
        }
        .displayName("Alex's AC")
        .description("Quickly turn Alex's bedroom AC on or off.")
    }

    struct Provider: ControlValueProvider {
        let previewValue = false

        func currentValue() async throws -> Bool {
            let configuration = try OrbitExtensionBridge.loadConfiguration()
            return try await OrbitIntentRuntime.climateIsOn(entityID: configuration.catalog.bedroomAC)
        }
    }
}

@available(iOS 18.0, *)
struct SleepCoolControl: ControlWidget {
    static let kind = "com.alex.OrbitHome.control.sleep-cool"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: SleepCoolIntent()) {
                Label("Sleep Cool", systemImage: "moon.stars.fill")
            }
        }
        .displayName("Sleep Cool")
        .description("Run Alex's 20° Sleep Cool scene.")
    }
}

@available(iOS 18.0, *)
struct AlexAllOffControl: ControlWidget {
    static let kind = "com.alex.OrbitHome.control.alex-all-off"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: AlexAllOffIntent()) {
                Label("Alex All Off", systemImage: "power")
            }
        }
        .displayName("Alex All Off")
        .description("Turn off Alex's lamps, LEDs, AC, Apple TV, and PC.")
    }
}

@available(iOS 18.0, *)
struct StartWholeHomeCleaningControl: ControlWidget {
    static let kind = "com.alex.OrbitHome.control.clean-home"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: StartWholeHomeCleaningIntent()) {
                Label("Clean Home", systemImage: "robotic.vacuum.fill")
            }
        }
        .displayName("Clean Whole Home")
        .description("Start the S40 Pro and its Orbit Home Live Activity.")
    }
}
