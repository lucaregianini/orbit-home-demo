#if DEBUG
import AppKit
import SwiftUI

/// Debug-only: `OrbitHomeMac --snapshot <out.png> [--demo] [--route room:<HomeRoom> | climate]`
/// renders the panel into a PNG and quits, so the layout can be checked from the
/// command line without Screen Recording permission. Not compiled into Release.
enum DebugSnapshot {
    @MainActor
    static func runIfRequested(store: MacHomeStore) {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--snapshot"), index + 1 < args.count else { return }
        let output = URL(fileURLWithPath: args[index + 1])
        if args.contains("--demo") { store.loadDemoStates() }

        var route: PanelRoute?
        if let r = args.firstIndex(of: "--route"), r + 1 < args.count {
            let value = args[r + 1]
            if value.hasPrefix("room:"), let room = HomeRoom(rawValue: String(value.dropFirst(5))) {
                route = .room(room)
            } else if value == "leds" {
                route = .led(.bedroomLEDs)
            } else if value == "printer" {
                route = .printer
            } else if value == "climate" {
                route = .climate(entityID: store.catalog.bedroomAC, title: "Bedroom AC")
            }
        }

        Task { @MainActor in
            try? await Task.sleep(for: .seconds(args.contains("--demo") ? 0.8 : 4))
            let host = NSHostingView(rootView: PanelView(initialRoute: route).environmentObject(store))
            let window = NSWindow(contentRect: NSRect(x: -3000, y: 0, width: PanelView.width, height: 700),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            window.backgroundColor = NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.14, alpha: 1)
            window.orderFront(nil)
            try? await Task.sleep(for: .seconds(1.2))
            let size = host.fittingSize
            window.setContentSize(size)
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .seconds(0.6))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(1) }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: output)
            exit(0)
        }
    }
}

extension MacHomeStore {
    /// Fake states for layout checks only (never shown in normal use).
    func loadDemoStates() {
        let c = catalog
        func s(_ id: String, _ state: String, _ attrs: [String: JSONValue] = [:]) -> (String, HAEntityState) {
            (id, HAEntityState(entityID: id, state: state, attributes: attrs, lastChanged: nil, lastUpdated: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-240))))
        }
        let ac: [String: JSONValue] = [
            "temperature": .number(23), "current_temperature": .number(25.5),
            "hvac_modes": .array(["off", "cool", "heat", "dry", "fan_only"].map(JSONValue.string)),
            "min_temp": .number(16), "max_temp": .number(30), "target_temp_step": .number(1)
        ]
        let list = [
            s(c.bulbOne, "on"), s(c.bulbTwo, "on"),
            s(c.bedroomLEDs, "on", ["brightness": .number(178), "rgb_color": .array([.number(183), .number(110), .number(176)])]), s(c.alexBackboardLEDs, "on"),
            s(c.alexTableLEDs, "off"), s(c.alexBatteryBoxLights, "unavailable"),
            s(c.bedroomAC, "cool", ac.merging(["fan_mode": .string("auto"), "fan_modes": .array(["auto", "low", "medium", "high"].map(JSONValue.string))]) { _, b in b }), s(c.livingRoomAC, "off", ac), s(c.sofaAC, "off", ac),
            s(c.alexPCMediaPlayer, "on"), s(c.appleTV, "playing", ["media_title": .string("Severance")]),
            s(c.bambuPrinter.printStatus, "running"), s(c.bambuPrinter.printProgress, "42"),
            s(c.bambuPrinter.taskName, "Tracker case v3"), s(c.bambuPrinter.currentStage, "printing"),
            s(c.bambuPrinter.remainingTime, "73", ["unit_of_measurement": .string("min")]),
            s(c.bambuPrinter.currentLayer, "61"), s(c.bambuPrinter.totalLayerCount, "148"),
            s(c.bambuPrinter.nozzleTemperature, "219.6"), s(c.bambuPrinter.nozzleTargetTemperature, "220"),
            s(c.bambuPrinter.bedTemperature, "55"), s(c.bambuPrinter.bedTargetTemperature, "55"),
            s(c.bambuPrinter.activeTray, "PLA Basic Black"), s(c.bambuPrinter.chamberLight, "on"),
            s(c.bambuPrinter.printCoolingFan, "off"),
            s(c.bambuPrinter.amsTray1, "PLA Basic Black"), s(c.bambuPrinter.amsTray2, "PETG White"),
            s(c.bambuPrinter.amsTray3, "Empty"), s(c.bambuPrinter.amsTray4, "PLA Matte Teal"),
            s(c.vacuumCleaningMode, "sweep_and_mop", ["options": .array(["sweep", "mop", "sweep_and_mop"].map(JSONValue.string))]),
            s(c.vacuumSuction, "standard", ["options": .array(["silent", "standard", "strong", "turbo"].map(JSONValue.string))]),
            s(c.vacuumPasses, "1", ["options": .array(["1", "2"].map(JSONValue.string))]),
            s(c.vacuumRoute, "standard", ["options": .array(["quick", "standard", "deep"].map(JSONValue.string))]),
            s(c.vacuumMopWater, "medium", ["options": .array(["low", "medium", "high"].map(JSONValue.string))]),
            s(c.vacuumObstacleAvoidance, "avoid_all", ["options": .array(["avoid_all", "adaptive"].map(JSONValue.string))]),
            s(c.vacuumCleaningArea, "38"), s(c.vacuumCleaningTime, "41"), s(c.vacuumCleaningProgress, "0"),
            s(c.bedroomTemperature, "24.6"), s(c.bedroomHumidity, "58"), s(c.balconyDoor, "off"),
            s(c.vacuum, "docked"), s(c.vacuumBattery, "100"),
            s("device_tracker.findmy_c3tracker", "home", ["friendly_name": .string("c3tracker"), "battery_level": .number(90)]),
            s("sensor.c3tracker_near", "Laundry", ["source": .string("bluetooth"), "room": .string("Laundry")]),
            s("device_tracker.findmy_backpack", "not_home", ["friendly_name": .string("Backpack"), "battery_level": .number(40)])
        ]
        applyDemo(Dictionary(list, uniquingKeysWith: { _, b in b }))
    }
}
#endif
