import SwiftUI
import WidgetKit

struct OrbitHomeSnapshot: Sendable {
    var isOnline: Bool
    var acOnCount: Int
    var acTotal: Int
    var lightsOnCount: Int
    var lightsTotal: Int
    var alexACOn: Bool
    var livingACOn: Bool
    var miaACOn: Bool
    var masterACOn: Bool
    var lampsOn: Bool
    var livingTemperature: Double?
    var alexTemperature: Double?
    var alexHumidity: Double?
    var alexLux: Double?
    var miaTemperature: Double?
    var balconyDoorOpen: Bool?
    var vacuumState: String
    var vacuumBattery: Int?
    var vacuumArea: Double?
    var vacuumTimeSeconds: Int?

    static let placeholder = OrbitHomeSnapshot(
        isOnline: true,
        acOnCount: 2,
        acTotal: 4,
        lightsOnCount: 2,
        lightsTotal: 3,
        alexACOn: true,
        livingACOn: true,
        miaACOn: false,
        masterACOn: false,
        lampsOn: true,
        livingTemperature: 24.1,
        alexTemperature: 23.4,
        alexHumidity: 54,
        alexLux: 18,
        miaTemperature: 23.7,
        balconyDoorOpen: false,
        vacuumState: "docked",
        vacuumBattery: 71,
        vacuumArea: 5.05,
        vacuumTimeSeconds: 300
    )

    static let offline = OrbitHomeSnapshot(
        isOnline: false,
        acOnCount: 0,
        acTotal: 4,
        lightsOnCount: 0,
        lightsTotal: 3,
        alexACOn: false,
        livingACOn: false,
        miaACOn: false,
        masterACOn: false,
        lampsOn: false,
        livingTemperature: nil,
        alexTemperature: nil,
        alexHumidity: nil,
        alexLux: nil,
        miaTemperature: nil,
        balconyDoorOpen: nil,
        vacuumState: "unavailable",
        vacuumBattery: nil,
        vacuumArea: nil,
        vacuumTimeSeconds: nil
    )
}

struct OrbitWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: OrbitHomeSnapshot
}

struct OrbitWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> OrbitWidgetEntry {
        OrbitWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (OrbitWidgetEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }

        Task {
            completion(await WidgetSnapshotLoader.load())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OrbitWidgetEntry>) -> Void) {
        Task {
            let entry = await WidgetSnapshotLoader.load()
            // Five minutes is WidgetKit's practical lower bound for planned
            // timeline entries. iOS may still coalesce requests to protect
            // its per-widget refresh budget.
            let refresh = Date().addingTimeInterval(5 * 60)
            completion(Timeline(entries: [entry], policy: .after(refresh)))
        }
    }
}

struct OrbitLaunchProvider: TimelineProvider {
    func placeholder(in context: Context) -> OrbitWidgetEntry {
        OrbitWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (OrbitWidgetEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OrbitWidgetEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

enum WidgetSnapshotLoader {
    static func load() async -> OrbitWidgetEntry {
        do {
            let configuration = try OrbitExtensionBridge.loadConfiguration()
            let api = try HomeAssistantAPI(
                baseURL: configuration.baseURL,
                token: configuration.token
            )
            let states = try await api.fetchStates()
            return OrbitWidgetEntry(
                date: Date(),
                snapshot: makeSnapshot(states: states, catalog: configuration.catalog)
            )
        } catch {
            return OrbitWidgetEntry(date: Date(), snapshot: .offline)
        }
    }

    private static func makeSnapshot(
        states: [HAEntityState],
        catalog: EntityCatalog
    ) -> OrbitHomeSnapshot {
        let byID = Dictionary(uniqueKeysWithValues: states.map { ($0.entityID, $0) })
        let climateIDs = [
            catalog.bedroomAC,
            catalog.livingRoomAC,
            catalog.miaAC,
            catalog.masterBedroomAC
        ].filter { !$0.isEmpty }
        let lightIDs = [
            catalog.bulbOne,
            catalog.bulbTwo,
            catalog.bedroomLEDs,
            catalog.alexBatteryBoxLights,
            catalog.alexTableLEDs
        ]
            .filter { !$0.isEmpty }

        let availableClimateIDs = climateIDs.filter {
            guard let state = byID[$0]?.state.lowercased() else { return false }
            return !["unknown", "unavailable"].contains(state)
        }
        let availableLightIDs = lightIDs.filter {
            guard let state = byID[$0]?.state.lowercased() else { return false }
            return !["unknown", "unavailable"].contains(state)
        }

        func climateOn(_ id: String) -> Bool {
            OrbitIntentRuntime.isClimateOn(byID[id])
        }

        func regularEntityOn(_ id: String) -> Bool {
            guard let value = byID[id]?.state.lowercased() else { return false }
            return ["on", "playing"].contains(value)
        }

        let discoveredVacuumBattery = states.first(where: {
            let id = $0.entityID.lowercased()
            return id.contains("ov71gl")
                && id.contains("battery")
                && $0.numericState != nil
        })?.numericState
        let vacuumBattery = byID[catalog.vacuumBattery]?.numericState
            ?? byID[catalog.vacuum]?.numberAttribute("battery_level")
            ?? byID[catalog.vacuum]?.numberAttribute("battery")
            ?? discoveredVacuumBattery
        let rawArea = byID[catalog.vacuumCleaningArea]?.numericState
        let rawTime = byID[catalog.vacuumCleaningTime]?.numericState
        let balconyState = byID[catalog.balconyDoor]?.state.lowercased()
        let balconyDoorOpen: Bool?
        switch balconyState {
        case "on": balconyDoorOpen = true
        case "off": balconyDoorOpen = false
        default: balconyDoorOpen = nil
        }

        return OrbitHomeSnapshot(
            isOnline: true,
            acOnCount: availableClimateIDs.filter(climateOn).count,
            acTotal: availableClimateIDs.count,
            lightsOnCount: availableLightIDs.filter(regularEntityOn).count,
            lightsTotal: availableLightIDs.count,
            alexACOn: climateOn(catalog.bedroomAC),
            livingACOn: climateOn(catalog.livingRoomAC),
            miaACOn: climateOn(catalog.miaAC),
            masterACOn: climateOn(catalog.masterBedroomAC),
            lampsOn: [catalog.bulbOne, catalog.bulbTwo].contains(where: regularEntityOn),
            livingTemperature: byID[catalog.livingRoomTemperature]?.numericState,
            alexTemperature: byID[catalog.bedroomTemperature]?.numericState,
            alexHumidity: byID[catalog.bedroomHumidity]?.numericState,
            alexLux: byID[catalog.bedroomLux]?.numericState,
            miaTemperature: byID[catalog.miaTemperature]?.numericState,
            balconyDoorOpen: balconyDoorOpen,
            vacuumState: byID[catalog.vacuum]?.state ?? "unavailable",
            vacuumBattery: vacuumBattery.map { min(max(Int($0.rounded()), 0), 100) },
            vacuumArea: rawArea.map { max($0 / 100, 0) },
            vacuumTimeSeconds: rawTime.map { max(Int($0.rounded()), 0) }
        )
    }
}

enum OrbitWidgetPalette {
    static let teal = Color(red: 0.28, green: 0.78, blue: 0.73)
    static let indigo = Color(red: 0.47, green: 0.45, blue: 0.92)
    static let gold = Color(red: 0.94, green: 0.69, blue: 0.31)
    static let red = Color(red: 0.94, green: 0.35, blue: 0.38)
}

private struct OrbitWidgetBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.035, green: 0.045, blue: 0.075),
                    Color(red: 0.018, green: 0.022, blue: 0.04)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [OrbitWidgetPalette.teal.opacity(0.20), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 150
            )
        }
    }
}

struct OrbitLockSummaryWidget: Widget {
    let kind = "com.alex.OrbitHome.lock-summary"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: OrbitWidgetProvider()) { entry in
            OrbitLockSummaryView(entry: entry)
        }
        .configurationDisplayName("Alex's Room at a Glance")
        .description("Alex's AC, bedroom lights, temperature, humidity, and balcony door at a glance.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

private struct OrbitLockSummaryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OrbitWidgetEntry

    var body: some View {
        Group {
            if family == .accessoryInline {
                Label(inlineText, systemImage: "bed.double.fill")
            } else if entry.snapshot.isOnline {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Image(systemName: "bed.double.fill")
                            .font(.caption.weight(.semibold))
                        Text("Alex's Room")
                            .font(.caption.weight(.semibold))
                        Spacer(minLength: 2)
                    }

                    Text(statusLine)
                        .font(.headline.weight(.semibold))
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)

                    Text(detailLine)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Alex's Room", systemImage: "bed.double.fill")
                        .font(.caption.weight(.semibold))
                    Text("Open app to connect")
                        .font(.headline.weight(.semibold))
                    Text("Room status will sync here")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .containerBackground(Color.clear, for: .widget)
        .widgetURL(URL(string: "orbithome://home"))
    }

    private var statusLine: String {
        let s = entry.snapshot
        if !s.alexACOn && s.lightsOnCount == 0 {
            return "Room is all off"
        }
        let ac = s.alexACOn ? "AC on" : "AC off"
        let lights = s.lightsOnCount == 0
            ? "lights off"
            : "\(s.lightsOnCount) light\(s.lightsOnCount == 1 ? "" : "s") on"
        return "\(ac) · \(lights)"
    }

    private var detailLine: String {
        let s = entry.snapshot
        let temperature = s.alexTemperature.map { "\(Int($0.rounded()))°" } ?? "—°"
        let humidity = s.alexHumidity.map { "\(Int($0.rounded()))%" } ?? "—%"
        let door: String
        switch s.balconyDoorOpen {
        case true: door = "Balcony open"
        case false: door = "Balcony closed"
        case nil: door = "Balcony —"
        }
        return "\(temperature) · \(humidity) · \(door)"
    }

    private var inlineText: String {
        let s = entry.snapshot
        guard s.isOnline else { return "Room · Offline" }
        let temperature = s.alexTemperature.map { "\(Int($0.rounded()))°" } ?? "—°"
        let ac = s.alexACOn ? "AC On" : "AC Off"
        return "\(temperature) · \(ac) · \(s.lightsOnCount) light\(s.lightsOnCount == 1 ? "" : "s")"
    }
}

struct OrbitLaunchWidget: Widget {
    let kind = "com.alex.OrbitHome.launch"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: OrbitLaunchProvider()) { _ in
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.45), lineWidth: 2)
                Image(systemName: "house.fill")
                    .font(.title3.weight(.semibold))
            }
            .padding(5)
            .containerBackground(Color.clear, for: .widget)
            .widgetURL(URL(string: "orbithome://home"))
            .accessibilityLabel("Open Orbit Home")
        }
        .configurationDisplayName("Open Orbit Home")
        .description("One tap from the Lock Screen opens Orbit Home.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct OrbitAlexConditionsWidget: Widget {
    let kind = "com.alex.OrbitHome.alex-conditions"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: OrbitWidgetProvider()) { entry in
            AlexConditionsLockView(entry: entry)
                .containerBackground(Color.clear, for: .widget)
                .widgetURL(URL(string: "orbithome://home"))
        }
        .configurationDisplayName("Alex's Room Conditions")
        .description("Temperature, humidity, light level, and balcony door for Alex's room.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular])
    }
}

private struct AlexConditionsLockView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OrbitWidgetEntry

    var body: some View {
        if entry.snapshot.isOnline {
            if family == .accessoryCircular {
                VStack(spacing: 0) {
                    Text(entry.snapshot.alexTemperature.map { "\(Int($0.rounded()))°" } ?? "—°")
                        .font(.headline.weight(.bold).monospacedDigit())
                    HStack(spacing: 2) {
                        Image(systemName: "humidity.fill")
                            .font(.system(size: 8, weight: .semibold))
                        Text(entry.snapshot.alexHumidity.map { "\(Int($0.rounded()))%" } ?? "—%")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Image(systemName: "bed.double.fill")
                        Text("Alex's Room")
                            .font(.caption.weight(.semibold))
                        Spacer(minLength: 2)
                        Text(doorText)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 9) {
                        LockCondition(
                            symbol: "thermometer.medium",
                            value: entry.snapshot.alexTemperature.map { "\(Int($0.rounded()))°" } ?? "—°"
                        )
                        LockCondition(
                            symbol: "humidity.fill",
                            value: entry.snapshot.alexHumidity.map { "\(Int($0.rounded()))%" } ?? "—%"
                        )
                        LockCondition(
                            symbol: "sun.max.fill",
                            value: entry.snapshot.alexLux.map { "\(Int($0.rounded())) lx" } ?? "— lx"
                        )
                    }
                }
            }
        } else {
            Label("Open Orbit Home to sync", systemImage: "arrow.clockwise")
                .font(.caption.weight(.semibold))
        }
    }

    private var doorText: String {
        switch entry.snapshot.balconyDoorOpen {
        case true: "Door open"
        case false: "Door closed"
        case nil: "Door —"
        }
    }
}

private struct LockCondition: View {
    let symbol: String
    let value: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.caption2.weight(.semibold))
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
    }
}

struct OrbitHomeSummaryWidget: Widget {
    let kind = "com.alex.OrbitHome.home-summary"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: OrbitWidgetProvider()) { entry in
            OrbitHomeSummaryView(entry: entry)
                .containerBackground(for: .widget) { OrbitWidgetBackground() }
                .widgetURL(URL(string: "orbithome://home"))
        }
        .configurationDisplayName("Home Summary")
        .description("A clean whole-home status view with climate, lights, and S40 Pro.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct OrbitHomeSummaryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OrbitWidgetEntry

    var body: some View {
        if entry.snapshot.isOnline {
            if family == .systemMedium {
                mediumSummary
            } else {
                smallSummary
            }
        } else {
            VStack(alignment: .leading, spacing: 7) {
                Label("Home", systemImage: "house.fill")
                    .font(.headline)
                Spacer()
                Text("Offline")
                    .font(.title2.bold())
                Text("Open Orbit Home once to sync your connection.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var smallSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Home", systemImage: "house.fill")
                    .font(.headline.weight(.bold))
                Spacer()
                Circle()
                    .fill(OrbitWidgetPalette.teal)
                    .frame(width: 6, height: 6)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                SummaryMetric(value: "\(entry.snapshot.acOnCount)/\(entry.snapshot.acTotal)", label: "ACs on", symbol: "snowflake", tint: OrbitWidgetPalette.teal)
                SummaryMetric(value: "\(entry.snapshot.lightsOnCount)/\(entry.snapshot.lightsTotal)", label: "Lights on", symbol: "lightbulb.fill", tint: OrbitWidgetPalette.gold)
                SummaryMetric(value: temperatureText(entry.snapshot.alexTemperature), label: "Alex", symbol: "thermometer.medium", tint: OrbitWidgetPalette.indigo)
                SummaryMetric(value: vacuumSmallValue, label: "S40 Pro", symbol: "robotic.vacuum.fill", tint: OrbitWidgetPalette.teal)
            }
        }
        .padding(.vertical, 1)
    }

    private var mediumSummary: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Label("Orbit Home", systemImage: "house.fill")
                    .font(.headline.weight(.bold))
                Spacer()
                Text(entry.snapshot.vacuumState.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Circle()
                    .fill(OrbitWidgetPalette.teal)
                    .frame(width: 6, height: 6)
            }

            HStack(spacing: 8) {
                WideMetric(value: "\(entry.snapshot.acOnCount)/\(entry.snapshot.acTotal)", label: "ACs on", symbol: "snowflake", tint: OrbitWidgetPalette.teal)
                WideMetric(value: "\(entry.snapshot.lightsOnCount)/\(entry.snapshot.lightsTotal)", label: "Lights on", symbol: "lightbulb.fill", tint: OrbitWidgetPalette.gold)
                WideMetric(value: doorText, label: "Balcony", symbol: "door.left.hand.open", tint: entry.snapshot.balconyDoorOpen == true ? OrbitWidgetPalette.red : OrbitWidgetPalette.indigo)
                WideMetric(value: entry.snapshot.vacuumBattery.map { "\($0)%" } ?? "—", label: "S40 Pro", symbol: "robotic.vacuum.fill", tint: OrbitWidgetPalette.teal)
            }

            HStack(spacing: 7) {
                TemperaturePill(name: "Alex", value: entry.snapshot.alexTemperature)
                TemperaturePill(name: "Living", value: entry.snapshot.livingTemperature)
                TemperaturePill(name: "Mia", value: entry.snapshot.miaTemperature)
            }
        }
    }

    private var vacuumSmallValue: String {
        return entry.snapshot.vacuumBattery.map { "\($0)%" } ?? "—"
    }

    private var doorText: String {
        guard let open = entry.snapshot.balconyDoorOpen else { return "—" }
        return open ? "Open" : "Closed"
    }

    private func temperatureText(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))°" } ?? "—"
    }
}

private struct SummaryMetric: View {
    let value: String
    let label: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                Spacer(minLength: 2)
                Text(value)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .background(Color.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

private struct WideMetric: View {
    let value: String
    let label: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                Text(label)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
        .padding(.horizontal, 7)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct TemperaturePill: View {
    let name: String
    let value: Double?

    var body: some View {
        HStack(spacing: 4) {
            Text(name)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Text(value.map { "\(Int($0.rounded()))°" } ?? "—")
                .font(.caption.weight(.bold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.055), in: Capsule())
        .frame(maxWidth: .infinity)
    }
}
