import Foundation
import SwiftUI
import UIKit
import WidgetKit

private actor ActivityEventProcessor {
    private static let relevantDomains: Set<String> = [
        "automation", "binary_sensor", "climate", "device_tracker", "fan", "light",
        "media_player", "person", "scene", "script", "switch", "vacuum"
    ]
    private static let connectivityTokens = [
        "unavailable", "unknown", "offline", "became available", "back online"
    ]

    func makeEvents(
        entries: [HALogbookEntry],
        catalog: EntityCatalog
    ) throws -> [OrbitActivityEvent] {
        let metadataIndex = OrbitHomeRegistry.activityMetadataIndex(catalog: catalog)
        var events: [OrbitActivityEvent] = []
        events.reserveCapacity(min(entries.count, 1_200))

        for (index, entry) in entries.enumerated() {
            if index.isMultiple(of: 256) { try Task.checkCancellation() }
            if let event = Self.makeEvent(entry, metadataIndex: metadataIndex) {
                events.append(event)
            }
        }
        return events
    }

    func merged(
        _ first: [OrbitActivityEvent],
        _ second: [OrbitActivityEvent],
        limit: Int = 600
    ) throws -> [OrbitActivityEvent] {
        try Task.checkCancellation()
        var seen = Set<String>()
        return (first + second)
            .sorted { $0.date > $1.date }
            .filter { seen.insert($0.id).inserted }
            .prefix(limit)
            .map { $0 }
    }

    private static func makeEvent(
        _ entry: HALogbookEntry,
        metadataIndex: [String: OrbitEntityMetadata]
    ) -> OrbitActivityEvent? {
        guard let date = OrbitDateParser.date(from: entry.when) else { return nil }
        let entityID = entry.entityID
        let domain = entry.domain
            ?? entityID?.split(separator: ".").first.map(String.init)
            ?? ""
        let metadata = entityID.map {
            metadataIndex[$0] ?? fallbackMetadata(for: $0)
        }
        guard metadata?.category != .other || relevantDomains.contains(domain) else { return nil }

        let rawTitle = metadata?.name ?? entry.name ?? entityID ?? "Home Assistant"
        let stateText = entry.state.map(activityStateText) ?? ""
        let detail = [entry.message, stateText.isEmpty ? nil : stateText]
            .compactMap { $0 }
            .first ?? "Changed"
        let connectivityText = [entry.message, entry.state]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
        let isConnectivityEvent = connectivityTokens.contains {
            connectivityText.contains($0)
        }
        let category: OrbitActivityCategory = isConnectivityEvent
            ? .health
            : (metadata?.category ?? .other)

        return OrbitActivityEvent(
            id: [
                entityID ?? domain,
                entry.when?.stringValue ?? "",
                entry.state ?? "",
                entry.message ?? ""
            ].joined(separator: "|"),
            date: date,
            entityID: entityID,
            title: rawTitle,
            detail: detail,
            category: category,
            roomID: metadata?.room?.id,
            personName: category == .people ? rawTitle : nil,
            isImportant: metadata?.isImportant == true
                || category == .automation
                || isConnectivityEvent,
            source: "Home Assistant"
        )
    }

    private static func fallbackMetadata(for entityID: String) -> OrbitEntityMetadata {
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
        return OrbitEntityMetadata(
            name: entityID,
            room: nil,
            category: category,
            isImportant: false
        )
    }

    private static func activityStateText(_ value: String) -> String {
        switch value.lowercased() {
        case "on": "Turned on"
        case "off": "Turned off"
        case "home": "Arrived home"
        case "not_home": "Left home"
        case "cleaning": "Started cleaning"
        case "docked": "Finished and docked"
        case "unavailable": "Went offline"
        default: value.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

@MainActor
final class HomeStore: ObservableObject {
    @Published private(set) var states: [String: HAEntityState] = [:]
    @Published private(set) var connectionPhase: ConnectionPhase = .demo
    @Published private(set) var isDemoMode = true
    @Published private(set) var startupIsReady = false
    @Published private(set) var savedBaseURL = ""
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var isRefreshing = false
    /// True once a real `/api/states` snapshot has replaced the seeded demo
    /// states. Lets controls that read "unavailable" as "off" (Alex's PC)
    /// trust the last snapshot while the WebSocket is still authenticating or
    /// reconnecting, instead of flashing Unavailable on every launch.
    @Published private(set) var hasLiveStates = false
    @Published private(set) var commandCount = 0
    @Published var commandMessage: String?
    @Published private(set) var commandMessageIsError = false
    @Published private(set) var selectedProfile: HouseholdProfile {
        didSet {
            defaults.set(selectedProfile.rawValue, forKey: "orbit.householdProfile")
            synchronizeWatchConfiguration()
            Task { [weak self] in
                await self?.synchronizeBambuPrinterLiveActivity()
            }
        }
    }
    @Published var catalog: EntityCatalog {
        didSet {
            trackedEntityIDCache = nil
            persistCatalog()
        }
    }
    @Published var selectedTheme: OrbitThemeOption {
        didSet { defaults.set(selectedTheme.rawValue, forKey: "orbit.selectedTheme") }
    }
    /// Presentation-only choice between the OG and Nova interfaces.
    @Published var designMode: OrbitDesign {
        didSet { defaults.set(designMode.rawValue, forKey: "orbit.designMode") }
    }
    @Published var energySettings: EnergySettings {
        didSet { persistEnergySettings() }
    }
    /// Every `automation.*` entity currently in HA, loaded on demand by the
    /// Automations screen (the live socket only tracks the curated few).
    @Published private(set) var homeAutomations: [HAEntityState] = []
    /// Automations the user moved into / out of the main list.
    @Published var promotedAutomationIDs: Set<String> = [] {
        didSet { defaults.set(Array(promotedAutomationIDs), forKey: "orbit.promotedAutomations") }
    }
    @Published var demotedAutomationIDs: Set<String> = [] {
        didSet { defaults.set(Array(demotedAutomationIDs), forKey: "orbit.demotedAutomations") }
    }
    /// Timed routines built in Orbit; each is mirrored to an HA script.
    @Published var routines: [OrbitRoutine] = [] {
        didSet { persistRoutines() }
    }
    /// Local estimate of when each started routine finishes, by routine id.
    @Published private(set) var routineRunEndsAt: [UUID: Date] = [:] {
        didSet { persistRoutineRuns() }
    }
    @Published private(set) var pendingRoutineIDs: Set<UUID> = []
    @Published private(set) var homeLayouts: [String: HomeLayout] {
        didSet { persistHomeLayouts() }
    }
    @Published private(set) var householdHomeLayout: HomeLayout {
        didSet { persistHouseholdHomeLayout() }
    }
    @Published private(set) var lockedProfile: HouseholdProfile?
    @Published private(set) var activityEvents: [OrbitActivityEvent] = []

    private let socket = HomeAssistantSocket()
    private let defaults: UserDefaults
    private var accessToken: String?
    private var reconnectTask: Task<Void, Never>?
    private var reconnectAttempt = 0
    private var messageTask: Task<Void, Never>?
    private var vacuumActivitySyncTask: Task<Void, Never>?
    private var bambuPrinterActivitySyncTask: Task<Void, Never>?
    private var widgetReloadTask: Task<Void, Never>?
    private var liveStateFlushTask: Task<Void, Never>?
    private var pendingLiveStates: [String: HAEntityState] = [:]
    private var trackedEntityIDCache: Set<String>?
    private let activityEventProcessor = ActivityEventProcessor()
    private var activityRefreshGeneration = 0

    private enum DemoID {
        static let humidity = "sensor.orbit_demo_humidity"
        static let lux = "sensor.orbit_demo_lux"
        static let leds = "light.orbit_demo_leds"
        static let appleTV = "media_player.orbit_demo_apple_tv"
        static let appleTVRemote = "remote.orbit_demo_apple_tv"
    }

    init(forceDemo: Bool = false, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.selectedProfile = HouseholdProfile(
            rawValue: defaults.string(forKey: "orbit.householdProfile") ?? ""
        ) ?? .alex
        if let catalogData = defaults.data(forKey: "orbit.entityCatalog"),
           let decodedCatalog = try? JSONDecoder().decode(EntityCatalog.self, from: catalogData) {
            self.catalog = decodedCatalog
        } else {
            self.catalog = EntityCatalog()
        }
        self.selectedTheme = OrbitThemeOption(
            rawValue: defaults.string(forKey: "orbit.selectedTheme") ?? ""
        ) ?? .orbit
        self.designMode = OrbitDesign(
            rawValue: defaults.string(forKey: "orbit.designMode") ?? ""
        ) ?? .og
        if let energyData = defaults.data(forKey: "orbit.energySettings"),
           let decodedEnergy = try? JSONDecoder().decode(EnergySettings.self, from: energyData) {
            var migratedEnergy = EnergySettings()
            migratedEnergy.electricityPricePerKWh = abs(decodedEnergy.electricityPricePerKWh - 0.19) < 0.000_001
                ? 0.20
                : decodedEnergy.electricityPricePerKWh
            migratedEnergy.wattages.merge(decodedEnergy.wattages) { _, saved in saved }
            self.energySettings = migratedEnergy
        } else {
            self.energySettings = EnergySettings()
        }
        self.promotedAutomationIDs = Set(defaults.stringArray(forKey: "orbit.promotedAutomations") ?? [])
        self.demotedAutomationIDs = Set(defaults.stringArray(forKey: "orbit.demotedAutomations") ?? [])
        if let routineData = defaults.data(forKey: "orbit.routines"),
           let decodedRoutines = try? JSONDecoder().decode([OrbitRoutine].self, from: routineData) {
            self.routines = decodedRoutines
        }
        if let runData = defaults.data(forKey: "orbit.routineRuns"),
           let decodedRuns = try? JSONDecoder().decode([UUID: Date].self, from: runData) {
            self.routineRunEndsAt = decodedRuns.filter { $0.value > Date() }
        }
        if let layoutData = defaults.data(forKey: "orbit.homeLayouts"),
           let decodedLayouts = try? JSONDecoder().decode([String: HomeLayout].self, from: layoutData) {
            self.homeLayouts = Self.migratingProfileFavoriteLayouts(decodedLayouts)
        } else {
            self.homeLayouts = Dictionary(
                uniqueKeysWithValues: HouseholdProfile.allCases.map {
                    ($0.rawValue, HomeLayout.defaultLayout(for: $0))
                }
            )
        }
        if let householdLayoutData = defaults.data(forKey: "orbit.householdHomeLayout"),
           let decodedLayout = try? JSONDecoder().decode(HomeLayout.self, from: householdLayoutData) {
            self.householdHomeLayout = UIDevice.current.userInterfaceIdiom == .pad
                ? Self.migratingKioskHomeLayout(decodedLayout)
                : decodedLayout
        } else {
            self.householdHomeLayout = .householdDefault
        }
        self.lockedProfile = nil

        if let cachedActivityData = defaults.data(forKey: "orbit.activityCache"),
           let cachedEvents = try? JSONDecoder().decode([OrbitActivityEvent].self, from: cachedActivityData) {
            self.activityEvents = cachedEvents
        }

        // Persist newly confirmed defaults so older installs migrate once and stay linked.
        if let migratedCatalog = try? JSONEncoder().encode(self.catalog) {
            defaults.set(migratedCatalog, forKey: "orbit.entityCatalog")
        }
        if let migratedEnergy = try? JSONEncoder().encode(self.energySettings) {
            defaults.set(migratedEnergy, forKey: "orbit.energySettings")
        }

        // Keep launch synchronous work limited to inexpensive local defaults.
        // Keychain, shared-extension and Watch access can block after an app
        // reinstall, so they are intentionally deferred until after SwiftUI
        // has rendered the first frame.
        self.savedBaseURL = defaults.string(forKey: "orbit.baseURL") ?? ""
        self.accessToken = nil
        seedDemoStates()

        guard !forceDemo else {
            connectionPhase = .demo
            isDemoMode = true
            startupIsReady = true
            return
        }

        connectionPhase = .demo
        isDemoMode = true
        Task { [weak self] in
            // Yielding here is deliberate: launch UI must never wait for
            // device-only services before it becomes visible and responsive.
            await Task.yield()
            await self?.finishStartupBootstrap()
        }
    }

    static var preview: HomeStore {
        HomeStore(forceDemo: true, defaults: UserDefaults(suiteName: "OrbitHomePreview") ?? .standard)
    }

    private func finishStartupBootstrap() async {
        let defaultsURL = savedBaseURL
        let profile = selectedProfile
        let shouldCheckProfileLock = UIDevice.current.userInterfaceIdiom != .pad

        let bootstrap = await Task.detached(priority: .userInitiated) {
            let baseURL = defaultsURL.isEmpty
                ? (KeychainVault.loadBaseURL() ?? "")
                : defaultsURL
            if !baseURL.isEmpty {
                try? KeychainVault.saveBaseURL(baseURL)
            }
            let token = KeychainVault.loadToken()
            let profileIsLocked = shouldCheckProfileLock
                && KeychainVault.hasProfilePassword(for: profile)
            return (baseURL, token, profileIsLocked)
        }.value

        savedBaseURL = bootstrap.0
        accessToken = bootstrap.1
        if bootstrap.2 { lockedProfile = profile }
        startupIsReady = true

        guard let token = bootstrap.1, !bootstrap.0.isEmpty else {
            connectionPhase = .demo
            isDemoMode = true
            WatchProvisioningService.shared.start()
            return
        }

        isDemoMode = false
        connectionPhase = .connecting

        let catalogSnapshot = catalog
        Task.detached(priority: .utility) {
            try? OrbitExtensionBridge.synchronize(
                baseURL: bootstrap.0,
                token: token,
                catalog: catalogSnapshot
            )
        }

        WatchProvisioningService.shared.start()
        WatchProvisioningService.shared.provision(
            baseURL: bootstrap.0,
            token: token,
            catalog: catalogSnapshot,
            profile: profile
        )

        await connectUsingSavedCredentials()
    }

    var hasSavedCredentials: Bool {
        accessToken != nil && !savedBaseURL.isEmpty
    }

    // MARK: Profile, appearance and dashboard preferences

    func beginProfileSelection(_ profile: HouseholdProfile) {
        guard profile != selectedProfile else { return }
        if KeychainVault.hasProfilePassword(for: profile) {
            lockedProfile = profile
        } else {
            selectedProfile = profile
        }
    }

    func profileHasLock(_ profile: HouseholdProfile) -> Bool {
        KeychainVault.hasProfilePassword(for: profile)
    }

    func saveProfileLock(_ password: String, for profile: HouseholdProfile) throws {
        try KeychainVault.saveProfilePassword(password, for: profile)
    }

    func removeProfileLock(for profile: HouseholdProfile) {
        KeychainVault.deleteProfilePassword(for: profile)
        setBiometricsEnabled(false, for: profile)
        if lockedProfile == profile { lockedProfile = nil }
    }

    func unlockProfile(_ profile: HouseholdProfile, password: String) -> Bool {
        guard KeychainVault.validateProfilePassword(password, for: profile) else { return false }
        completeProfileUnlock(profile)
        return true
    }

    func unlockProfileWithBiometrics(_ profile: HouseholdProfile) async -> Bool {
        guard biometricsEnabled(for: profile), profileHasLock(profile) else { return false }
        do {
            let authenticated = try await ProfileBiometrics.authenticate(
                reason: "Unlock \(profile.displayName)'s Orbit Home profile"
            )
            if authenticated { completeProfileUnlock(profile) }
            return authenticated
        } catch {
            return false
        }
    }

    func cancelProfileUnlock() {
        guard let lockedProfile, lockedProfile != selectedProfile else { return }
        self.lockedProfile = nil
    }

    func biometricsEnabled(for profile: HouseholdProfile) -> Bool {
        defaults.bool(forKey: "orbit.profileBiometrics.\(profile.rawValue)")
    }

    func setBiometricsEnabled(_ enabled: Bool, for profile: HouseholdProfile) {
        defaults.set(enabled, forKey: "orbit.profileBiometrics.\(profile.rawValue)")
    }

    func homeLayout(for profile: HouseholdProfile) -> HomeLayout {
        homeLayouts[profile.rawValue] ?? HomeLayout.defaultLayout(for: profile)
    }

    func updateHomeLayout(_ layout: HomeLayout, for profile: HouseholdProfile) {
        var updated = homeLayouts
        updated[profile.rawValue] = layout
        homeLayouts = updated
    }

    func resetHomeLayout(for profile: HouseholdProfile) {
        updateHomeLayout(.defaultLayout(for: profile), for: profile)
    }

    func updateHouseholdHomeLayout(_ layout: HomeLayout) {
        householdHomeLayout = layout
    }

    func resetHouseholdHomeLayout() {
        householdHomeLayout = .householdDefault
    }

    private static func migratingProfileFavoriteLayouts(
        _ layouts: [String: HomeLayout]
    ) -> [String: HomeLayout] {
        var migrated = layouts
        let alexKey = HouseholdProfile.alex.rawValue
        var alexLayout = migrated[alexKey] ?? HomeLayout.defaultLayout(for: .alex)
        // Table LEDs take the slot previously held by Battery Box Lights; the
        // Living Room AC replaces the S40 Pro as Alex's final favorite.
        let tableLEDsIndex = alexLayout.favoriteCards.firstIndex(of: .alexTableLEDs)
            ?? alexLayout.favoriteCards.firstIndex(of: .alexBatteryBoxLights)
            ?? alexLayout.favoriteCards.firstIndex(of: .alexPC)
            ?? alexLayout.favoriteCards.count

        alexLayout.favoriteCards.removeAll {
            $0 == .livingAC || $0 == .vacuum || $0 == .alexPC
                || $0 == .alexBatteryBoxLights || $0 == .alexTableLEDs
        }
        alexLayout.favoriteCards.insert(
            .alexTableLEDs,
            at: min(tableLEDsIndex, alexLayout.favoriteCards.count)
        )

        if !alexLayout.favoriteCards.contains(.backboardLEDs) {
            let backboardIndex = alexLayout.favoriteCards.firstIndex(of: .bambuPrinter)
                ?? alexLayout.favoriteCards.firstIndex(of: .alexTableLEDs)
                ?? alexLayout.favoriteCards.count
            alexLayout.favoriteCards.insert(.backboardLEDs, at: backboardIndex)
        }

        if !alexLayout.favoriteCards.contains(.bambuPrinter) {
            let printerIndex = alexLayout.favoriteCards.firstIndex(of: .alexTableLEDs)
                ?? alexLayout.favoriteCards.count
            alexLayout.favoriteCards.insert(.bambuPrinter, at: printerIndex)
        }
        alexLayout.favoriteCards.append(contentsOf: [.alexPC, .livingAC])
        migrated[alexKey] = alexLayout

        let miaKey = HouseholdProfile.mia.rawValue
        var miaLayout = migrated[miaKey] ?? HomeLayout.defaultLayout(for: .mia)
        let ledsIndex = miaLayout.favoriteCards.firstIndex(of: .cleanMiaBedroom)
            ?? miaLayout.favoriteCards.firstIndex(of: .miaLEDs)
            ?? miaLayout.favoriteCards.count
        miaLayout.favoriteCards.removeAll {
            $0 == .cleanMiaBedroom || $0 == .miaLEDs
        }
        miaLayout.favoriteCards.insert(
            .miaLEDs,
            at: min(ledsIndex, miaLayout.favoriteCards.count)
        )
        migrated[miaKey] = miaLayout
        return migrated
    }

    private static func migratingKioskHomeLayout(_ layout: HomeLayout) -> HomeLayout {
        var migrated = layout
        migrated.favoriteCards.removeAll { $0 == .printer || $0 == .alexPC }
        migrated.quickScenes.removeAll()
        return migrated
    }

    var resolvedMiaPersonEntityID: String? {
        let candidate = catalog.miaPerson.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty,
              candidate.hasPrefix("person.")
                || candidate.hasPrefix("device_tracker.")
                || candidate.hasPrefix("input_boolean."),
              let value = state(for: candidate),
              !["unknown", "unavailable"].contains(value.state) else {
            return nil
        }
        return candidate
    }

    var resolvedTheoPersonEntityID: String? {
        let candidate = catalog.theoPerson.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty,
              candidate.hasPrefix("person.")
                || candidate.hasPrefix("device_tracker.")
                || candidate.hasPrefix("input_boolean."),
              let value = state(for: candidate),
              !["unknown", "unavailable"].contains(value.state) else {
            return nil
        }
        return candidate
    }

    var familyPersonEntities: [(name: String, entityID: String)] {
        var people = [
            (name: "Alex", entityID: OrbitPreparedEntities.alexPerson),
            (name: "Nora", entityID: OrbitPreparedEntities.noraPerson)
        ]
        if let miaID = resolvedMiaPersonEntityID {
            people.append((name: "Mia", entityID: miaID))
        }
        if let theoID = resolvedTheoPersonEntityID {
            people.append((name: "Theo", entityID: theoID))
        }
        return people
    }

    var familyHomeCount: Int {
        familyPersonEntities.filter {
            guard let state = state(for: $0.entityID)?.state else { return false }
            return state == "home" || state == "on"
        }.count
    }

    private func completeProfileUnlock(_ profile: HouseholdProfile) {
        selectedProfile = profile
        lockedProfile = nil
    }

    func entityIsAvailable(_ entityID: String) -> Bool {
        isAvailable(entityID)
    }

    func entityIsOn(_ entityID: String) -> Bool {
        state(for: entityID)?.isOn == true
    }

    func numericValue(for entityID: String) -> Double? {
        guard isAvailable(entityID) else { return nil }
        return state(for: entityID)?.numericState
    }

    var masterBedroomEnvironmentIsConfigured: Bool {
        !catalog.masterBedroomTemperature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !catalog.masterBedroomHumidity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func displayState(for entityID: String) -> String {
        guard let value = state(for: entityID)?.state,
              !["unknown", "unavailable"].contains(value) else {
            return "Unavailable"
        }
        return displayName(value)
    }

    var temperature: Double? {
        state(for: catalog.bedroomTemperature)?.numericState
    }

    var humidity: Double? {
        state(for: resolved(catalog.bedroomHumidity, demo: DemoID.humidity))?.numericState
    }

    var illuminance: Double? {
        state(for: resolved(catalog.bedroomLux, demo: DemoID.lux))?.numericState
    }

    var balconyDoorIsOpen: Bool {
        state(for: catalog.balconyDoor)?.state == "on"
    }

    var balconyDoorIsAvailable: Bool {
        isAvailable(catalog.balconyDoor)
    }

    var bedroomPresenceIsDetected: Bool {
        state(for: bedroomPresenceEntityID)?.state == "on"
    }

    var bedroomPresenceIsAvailable: Bool {
        isAvailable(bedroomPresenceEntityID)
    }

    var bedroomPresenceEntityID: String {
        states[OrbitPreparedEntities.filteredAlexOccupancy] == nil
            ? catalog.bedroomPresence
            : OrbitPreparedEntities.filteredAlexOccupancy
    }

    var bedroomPresenceLastChanged: Date? {
        if let preparedTimestamp = state(for: OrbitPreparedEntities.alexOccupancyLastChange)?.state,
           let date = OrbitDateParser.date(from: preparedTimestamp) {
            return date
        }
        return OrbitDateParser.date(from: state(for: bedroomPresenceEntityID)?.lastChanged)
    }

    var bedroomOccupiedHoursToday: Double? {
        numericValue(for: OrbitPreparedEntities.alexOccupiedToday)
    }

    var bedroomOccupiedHoursThisWeek: Double? {
        numericValue(for: OrbitPreparedEntities.alexOccupiedThisWeek)
    }

    var bedroomPresenceSessionsToday: Int? {
        numericValue(for: OrbitPreparedEntities.alexSessionsToday).map { Int($0.rounded()) }
    }

    var livingRoomBalconyDoorIsOpen: Bool {
        state(for: catalog.livingRoomBalconyDoor)?.state == "on"
    }

    var livingRoomBalconyDoorIsAvailable: Bool {
        isAvailable(catalog.livingRoomBalconyDoor)
    }

    var lampsAreOn: Bool {
        [catalog.bulbOne, catalog.bulbTwo]
            .compactMap { state(for: $0) }
            .contains(where: \.isOn)
    }

    var lampsAreAvailable: Bool {
        [catalog.bulbOne, catalog.bulbTwo].contains(where: isAvailable)
    }

    var lampsSubtitle: String {
        let entityIDs = [catalog.bulbOne, catalog.bulbTwo].filter { !$0.isEmpty }
        let availableStates = entityIDs.compactMap { entityID -> HAEntityState? in
            guard isAvailable(entityID) else { return nil }
            return state(for: entityID)
        }
        let onCount = availableStates.filter(\.isOn).count

        guard !availableStates.isEmpty else { return "Unavailable" }
        if onCount == 0 { return "Off" }
        if onCount == entityIDs.count { return entityIDs.count == 1 ? "On" : "Both on" }
        return "\(onCount) of \(entityIDs.count) on"
    }

    var ledsAreOn: Bool {
        ledSnapshot.isOn
    }

    var ledSnapshot: LEDStateSnapshot {
        ledSnapshot(for: .bedroomLEDs)
    }

    func ledEntityID(for target: LEDTarget) -> String {
        switch target {
        case .bedroomLEDs: resolved(catalog.bedroomLEDs, demo: DemoID.leds)
        case .tableLEDs: catalog.alexTableLEDs
        }
    }

    func ledSnapshot(for target: LEDTarget) -> LEDStateSnapshot {
        let entityID = ledEntityID(for: target)
        guard let ledState = state(for: entityID),
              !["unavailable", "unknown"].contains(ledState.state) else {
            return .unavailable
        }

        let brightness: Double?
        if let rawBrightness = ledState.numberAttribute("brightness") {
            brightness = min(max(rawBrightness / 255, 0), 1)
        } else if let brightnessPercentage = ledState.numberAttribute("brightness_pct") {
            brightness = min(max(brightnessPercentage / 100, 0), 1)
        } else {
            brightness = nil
        }

        return LEDStateSnapshot(
            isAvailable: true,
            isOn: ledState.isOn,
            brightness: brightness,
            rgb: ledRGB(from: ledState)
        )
    }

    var ledsAreAvailable: Bool {
        ledSnapshot.isAvailable
    }

    var ledSubtitle: String {
        ledSubtitle(for: .bedroomLEDs)
    }

    func ledSubtitle(for target: LEDTarget) -> String {
        let snapshot = ledSnapshot(for: target)
        guard snapshot.isAvailable else { return "Unavailable" }
        guard snapshot.isOn else { return "Off" }

        let colorName = snapshot.rgb.map { LEDPreset.closest(to: $0)?.name ?? "Custom" }
        let brightnessText = snapshot.brightness.map { "\(Int(($0 * 100).rounded()))%" }

        switch (colorName, brightnessText) {
        case let (name?, percentage?): return "\(name) · \(percentage)"
        case let (name?, nil): return name
        case let (nil, percentage?): return "On · \(percentage)"
        case (nil, nil): return "On"
        }
    }

    var acIsOn: Bool {
        guard let state = state(for: catalog.bedroomAC)?.state else { return false }
        return !["off", "unavailable", "unknown"].contains(state)
    }

    var acIsAvailable: Bool {
        isAvailable(catalog.bedroomAC)
    }

    var acTargetTemperature: Double {
        state(for: catalog.bedroomAC)?.numberAttribute("temperature") ?? 18
    }

    var acMode: String {
        state(for: catalog.bedroomAC)?.state ?? "off"
    }

    func climateIsAvailable(_ entityID: String) -> Bool {
        isAvailable(entityID)
    }

    func climateIsOn(_ entityID: String) -> Bool {
        guard let value = state(for: entityID)?.state else { return false }
        return !["off", "unavailable", "unknown"].contains(value)
    }

    func climateMode(_ entityID: String) -> String {
        state(for: entityID)?.state ?? "unavailable"
    }

    func climateTargetTemperature(_ entityID: String) -> Double? {
        guard isAvailable(entityID) else { return nil }
        return state(for: entityID)?.numberAttribute("temperature")
    }

    func climateCurrentTemperature(_ entityID: String) -> Double? {
        guard isAvailable(entityID) else { return nil }
        return state(for: entityID)?.numberAttribute("current_temperature")
    }

    func climateFanMode(_ entityID: String) -> String? {
        state(for: entityID)?.attribute("fan_mode")
    }

    func climateFanModes(_ entityID: String) -> [String] {
        state(for: entityID)?.attributes["fan_modes"]?.stringArrayValue ?? []
    }

    func climateSubtitle(_ entityID: String) -> String {
        guard isAvailable(entityID) else { return "Unavailable" }
        guard climateIsOn(entityID) else { return "Off" }
        let mode = displayName(climateMode(entityID))
        if let target = climateTargetTemperature(entityID) {
            return "\(mode) · \(Int(target.rounded()))°"
        }
        return mode
    }

    var vacuumState: String {
        state(for: catalog.vacuum)?.state ?? "unavailable"
    }

    var vacuumIsAvailable: Bool {
        isAvailable(catalog.vacuum)
    }

    var vacuumBattery: Int? {
        if let battery = state(for: catalog.vacuumBattery)?.numericState {
            return min(max(Int(battery.rounded()), 0), 100)
        }

        guard let battery = state(for: catalog.vacuum)?.attributes["battery_level"]?.intValue else {
            return nil
        }
        return min(max(battery, 0), 100)
    }

    var vacuumCleaningAreaSquareMeters: Double? {
        guard let rawArea = state(for: catalog.vacuumCleaningArea)?.numericState else { return nil }
        return max(rawArea / 100, 0)
    }

    var vacuumCleaningTimeSeconds: Int? {
        guard let rawSeconds = state(for: catalog.vacuumCleaningTime)?.numericState else { return nil }
        return max(Int(rawSeconds.rounded()), 0)
    }

    var vacuumCleaningProgress: Int? {
        let mapped = state(for: catalog.vacuumCleaningProgress)?.numericState
        let vacuumAttribute = state(for: catalog.vacuum)?.numberAttribute("cleaning_progress")
            ?? state(for: catalog.vacuum)?.numberAttribute("cleaning_progress_percent")
        let discovered = states.values.first(where: {
            let id = $0.entityID.lowercased()
            return id.contains("cleaning_progress") && id.contains("ov71gl")
        })?.numericState

        guard let progress = mapped ?? vacuumAttribute ?? discovered else { return nil }
        return min(max(Int(progress.rounded()), 0), 100)
    }

    var bambuPrinterState: String {
        state(for: catalog.bambuPrinter.printStatus)?.state.lowercased() ?? "unavailable"
    }

    var bambuPrinterStatusTitle: String {
        guard bambuPrinterIsAvailable else { return "Unavailable" }
        return displayName(bambuPrinterState)
    }

    var bambuPrinterIsAvailable: Bool {
        isAvailable(catalog.bambuPrinter.printStatus)
    }

    var bambuPrinterIsPrinting: Bool {
        ["running", "printing"].contains(bambuPrinterState)
    }

    var bambuPrinterIsPaused: Bool {
        ["pause", "paused"].contains(bambuPrinterState)
    }

    var bambuPrinterProgress: Int? {
        numericValue(for: catalog.bambuPrinter.printProgress)
            .map { min(max(Int($0.rounded()), 0), 100) }
    }

    var bambuPrinterTaskName: String {
        usefulBambuState(for: catalog.bambuPrinter.taskName) ?? "No active print"
    }

    var bambuPrinterStage: String {
        usefulBambuState(for: catalog.bambuPrinter.currentStage)
            .map(displayName) ?? bambuPrinterStatusTitle
    }

    var bambuPrinterRemainingMinutes: Int? {
        guard let entity = state(for: catalog.bambuPrinter.remainingTime),
              let rawValue = entity.numericState else {
            return nil
        }

        let unit = entity.attribute("unit_of_measurement")?.lowercased() ?? "min"
        let minutes: Double
        if unit.contains("hour") || unit == "h" {
            minutes = rawValue * 60
        } else if unit.contains("second") || unit == "s" {
            minutes = rawValue / 60
        } else {
            minutes = rawValue
        }
        return max(Int(minutes.rounded()), 0)
    }

    var bambuPrinterEstimatedCompletion: Date? {
        bambuPrinterRemainingMinutes.map { Date().addingTimeInterval(Double($0) * 60) }
    }

    var bambuPrinterCurrentLayer: Int? {
        numericValue(for: catalog.bambuPrinter.currentLayer).map { max(Int($0.rounded()), 0) }
    }

    var bambuPrinterTotalLayers: Int? {
        numericValue(for: catalog.bambuPrinter.totalLayerCount).map { max(Int($0.rounded()), 0) }
    }

    var bambuPrinterNozzleTemperature: Double? {
        numericValue(for: catalog.bambuPrinter.nozzleTemperature)
    }

    var bambuPrinterNozzleTargetTemperature: Double? {
        numericValue(for: catalog.bambuPrinter.nozzleTargetTemperature)
    }

    var bambuPrinterBedTemperature: Double? {
        numericValue(for: catalog.bambuPrinter.bedTemperature)
    }

    var bambuPrinterBedTargetTemperature: Double? {
        numericValue(for: catalog.bambuPrinter.bedTargetTemperature)
    }

    var bambuPrinterActiveTray: String {
        usefulBambuState(for: catalog.bambuPrinter.activeTray) ?? "No filament selected"
    }

    var bambuPrinterChamberLightIsOn: Bool {
        state(for: catalog.bambuPrinter.chamberLight)?.isOn == true
    }

    var bambuPrinterChamberLightIsAvailable: Bool {
        isAvailable(catalog.bambuPrinter.chamberLight)
    }

    var bambuPrinterCoolingFanIsOn: Bool {
        state(for: catalog.bambuPrinter.printCoolingFan)?.isOn == true
    }

    var bambuPrinterCoolingFanIsAvailable: Bool {
        isAvailable(catalog.bambuPrinter.printCoolingFan)
    }

    var bambuPrinterCoverImagePath: String? {
        state(for: catalog.bambuPrinter.coverImage)?.attribute("entity_picture")
    }

    func bambuPrinterTrayName(_ entityID: String) -> String {
        usefulBambuState(for: entityID) ?? "Unavailable"
    }

    private func usefulBambuState(for entityID: String) -> String? {
        guard let value = state(for: entityID)?.state,
              !value.isEmpty,
              !["unknown", "unavailable", "none"].contains(value.lowercased()) else {
            return nil
        }
        return value
    }

    // MARK: Find My trackers (Alex only)

    /// Live snapshots of Alex's DIY Find My trackers, in catalog order.
    /// Empty in demo mode: there is no fabricated tracker location.
    var alexTrackers: [FindMyTrackerSnapshot] {
        guard !isDemoMode else { return [] }
        return catalog.alexTrackerIDs.compactMap { entityID in
            guard let tracker = state(for: entityID) else { return nil }
            let reportSeen = OrbitDateParser.date(from: tracker.attribute("detected_at"))
                ?? OrbitDateParser.date(from: tracker.lastUpdated)
            // Room hubs hear the tracker every few seconds; Apple reports lag.
            let near = EntityCatalog.nearSensorID(forTracker: entityID).flatMap { state(for: $0) }
            let nearRoom = near?.attribute("source") == "bluetooth" ? near?.attribute("room") : nil
            let hubSeen = nearRoom == nil ? nil : OrbitDateParser.date(from: near?.attribute("last_seen"))
            let lastSeen = [reportSeen, hubSeen].compactMap { $0 }.max()
            return FindMyTrackerSnapshot(
                entityID: entityID,
                name: trackerDisplayName(tracker.friendlyName),
                zoneState: tracker.state,
                isAvailable: isAvailable(entityID),
                latitude: tracker.numberAttribute("latitude"),
                longitude: tracker.numberAttribute("longitude"),
                accuracyMeters: tracker.numberAttribute("gps_accuracy"),
                batteryPercent: tracker.numberAttribute("battery_level"),
                lastSeen: lastSeen,
                nearRoom: nearRoom
            )
        }
    }

    /// Asks hass-FindMy to fetch fresh reports from Apple right now (it
    /// otherwise polls every 15 minutes per account), then reloads states.
    /// Apple only has a newer report if an Apple device heard the tracker.
    func fetchTrackerReports() async {
        let entityIDs = catalog.alexTrackerIDs
        guard !entityIDs.isEmpty, !isDemoMode else { return }
        let requested = await execute(
            domain: "homeassistant",
            service: "update_entity",
            data: ["entity_id": .array(entityIDs.map { .string($0) })],
            successMessage: nil
        )
        guard requested else { return }
        try? await Task.sleep(for: .seconds(1.5))
        await refresh()
    }

    /// "c3tracker" reads better as "C3 Tracker"; other names are kept as set in HA.
    private func trackerDisplayName(_ friendlyName: String) -> String {
        guard friendlyName.lowercased().hasSuffix("tracker"), !friendlyName.contains(" ") else {
            return friendlyName
        }
        let prefix = friendlyName.dropLast("tracker".count)
        return prefix.isEmpty ? "Tracker" : "\(prefix.uppercased()) Tracker"
    }

    var appleTVState: String {
        state(for: resolved(catalog.appleTV, demo: DemoID.appleTV))?.state ?? "unavailable"
    }

    var appleTVIsAvailable: Bool {
        isAvailable(resolved(catalog.appleTV, demo: DemoID.appleTV))
    }

    var appleTVIsOn: Bool {
        !["off", "standby", "unavailable", "unknown"].contains(appleTVState)
    }

    var appleTVIsPlaying: Bool {
        appleTVState == "playing"
    }

    var appleTVTitle: String {
        let appleTV = state(for: resolved(catalog.appleTV, demo: DemoID.appleTV))
        return appleTV?.attribute("media_title")
            ?? appleTV?.attribute("app_name")
            ?? appleTV?.attribute("source")
            ?? "Apple TV"
    }

    var appleTVSubtitle: String {
        let appleTV = state(for: resolved(catalog.appleTV, demo: DemoID.appleTV))
        return appleTV?.attribute("media_artist")
            ?? appleTV?.attribute("media_album_name")
            ?? appleTV?.attribute("app_name")
            ?? appleTVState.replacingOccurrences(of: "_", with: " ").capitalized
    }

    var appleTVProgress: Double? {
        mediaProgress(for: resolved(catalog.appleTV, demo: DemoID.appleTV))
    }

    var appleTVRemoteEntityID: String? {
        if isDemoMode { return DemoID.appleTVRemote }
        if !catalog.appleTVRemote.isEmpty, isAvailable(catalog.appleTVRemote) {
            return catalog.appleTVRemote
        }

        let mediaID = resolved(catalog.appleTV, demo: DemoID.appleTV)
        guard let separator = mediaID.firstIndex(of: ".") else { return nil }
        let objectID = mediaID[mediaID.index(after: separator)...]
        let candidate = "remote.\(objectID)"
        return isAvailable(candidate) ? candidate : nil
    }

    func mediaIsAvailable(_ entityID: String) -> Bool {
        isAvailable(entityID)
    }

    /// The PC's media player goes `unavailable` whenever the PC is shut
    /// down, so for this one entity unavailable means Off. That reading is
    /// only trusted once a live snapshot exists; before then the tile shows
    /// a neutral "Checking…" rather than a misleading Unavailable/Off.
    var alexPCStateIsKnown: Bool {
        isDemoMode || hasLiveStates
    }

    var alexPCIsOff: Bool {
        guard alexPCStateIsKnown else { return false }
        guard let value = state(for: catalog.alexPCMediaPlayer)?.state else { return true }
        return ["off", "standby", "unavailable", "unknown"].contains(value)
    }

    /// Subtitle that replaces the generic media subtitle for Alex's PC while
    /// it is off or still being checked; nil when the PC is on.
    var alexPCStatusOverride: String? {
        guard alexPCStateIsKnown else { return "Checking…" }
        return alexPCIsOff ? "Off" : nil
    }

    func mediaDisplayIsAvailable(_ entityID: String) -> Bool {
        if entityID == catalog.alexPCMediaPlayer {
            return true
        }
        return mediaIsAvailable(entityID)
    }

    func mediaIsOn(_ entityID: String) -> Bool {
        guard let value = state(for: entityID)?.state else { return false }
        return !["off", "standby", "unavailable", "unknown"].contains(value)
    }

    func mediaIsPlaying(_ entityID: String) -> Bool {
        state(for: entityID)?.state == "playing"
    }

    func mediaTitle(for entityID: String, fallback: String) -> String {
        let media = state(for: entityID)
        return media?.attribute("media_title")
            ?? media?.attribute("app_name")
            ?? media?.attribute("source")
            ?? fallback
    }

    func mediaSubtitle(for entityID: String) -> String {
        if entityID == catalog.alexPCMediaPlayer, let override = alexPCStatusOverride {
            return override
        }
        guard mediaIsAvailable(entityID) else { return "Unavailable" }

        let media = state(for: entityID)
        return media?.attribute("media_artist")
            ?? media?.attribute("media_album_name")
            ?? media?.attribute("app_name")
            ?? displayState(for: entityID)
    }

    func mediaProgress(for entityID: String) -> Double? {
        guard let position = mediaPosition(for: entityID),
              let duration = mediaDuration(for: entityID),
              duration > 0 else {
            return nil
        }
        return min(max(position / duration, 0), 1)
    }

    func mediaPosition(for entityID: String) -> Double? {
        guard let media = state(for: entityID),
              let reportedPosition = media.numberAttribute("media_position") else {
            return nil
        }

        guard mediaIsPlaying(entityID),
              let updatedAt = media.attribute("media_position_updated_at"),
              let updatedDate = iso8601Date(from: updatedAt) else {
            return reportedPosition
        }

        let elapsed = max(Date().timeIntervalSince(updatedDate), 0)
        let estimatedPosition = reportedPosition + elapsed
        if let duration = media.numberAttribute("media_duration") {
            return min(estimatedPosition, duration)
        }
        return estimatedPosition
    }

    func mediaDuration(for entityID: String) -> Double? {
        state(for: entityID)?.numberAttribute("media_duration")
    }

    func mediaVolume(for entityID: String) -> Double? {
        state(for: entityID)?.numberAttribute("volume_level")
    }

    func mediaArtworkPath(for entityID: String) -> String? {
        state(for: entityID)?.attribute("entity_picture")
    }

    func state(for entityID: String) -> HAEntityState? {
        guard !entityID.isEmpty else { return nil }
        return states[entityID]
    }

    func runtimeHours(for device: EnergyDeviceDefinition, period: EnergyPeriod) -> Double? {
        numericValue(for: device.runtimeEntity(for: period))
    }

    func estimatedEnergyKWh(for device: EnergyDeviceDefinition, period: EnergyPeriod) -> Double? {
        if let energyEntity = device.energyEntity(for: period) {
            guard let recordedEnergy = numericValue(for: energyEntity) else { return nil }
            return max(recordedEnergy, 0)
        }
        guard device.supportsEnergyEstimate,
              let hours = runtimeHours(for: device, period: period),
              let watts = energySettings.wattage(for: device.id) else {
            return nil
        }
        return max(hours, 0) * watts / 1_000
    }

    func currentPowerWatts(for device: EnergyDeviceDefinition) -> Double? {
        guard let powerEntityID = device.powerEntityID else { return nil }
        return numericValue(for: powerEntityID).map { max($0, 0) }
    }

    func isUsingRecordedEnergy(for device: EnergyDeviceDefinition, period: EnergyPeriod) -> Bool {
        guard let energyEntity = device.energyEntity(for: period) else { return false }
        return numericValue(for: energyEntity) != nil
    }

    func personLocationLabel(entityID: String) -> String {
        guard let person = state(for: entityID),
              !["unknown", "unavailable"].contains(person.state) else {
            return "Unavailable"
        }
        if person.state == "home" { return "Home" }
        if person.state == "on" { return "Home" }
        if person.state == "not_home" { return "Away" }
        if person.state == "off" { return "Away" }
        let zone = person.state.replacingOccurrences(of: "_", with: " ").capitalized
        return "Away · \(zone)"
    }

    func fetchHistory(
        entityIDs: [String],
        start: Date,
        end: Date = Date()
    ) async throws -> [String: [HAHistoryState]] {
        if isDemoMode {
            return makeDemoHistory(entityIDs: entityIDs, start: start, end: end)
        }
        return try await makeAPI().fetchHistory(entityIDs: entityIDs, start: start, end: end)
    }

    func refreshActivity(days: Int = 7) async {
        activityRefreshGeneration += 1
        let generation = activityRefreshGeneration
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -max(days, 1), to: end) ?? end

        if isDemoMode {
            guard generation == activityRefreshGeneration else { return }
            activityEvents = makeDemoActivityEvents()
            persistActivityCache()
            return
        }

        do {
            let api = try makeAPI()
            let catalogSnapshot = catalog
            let localEvents = activityEvents.filter {
                $0.source == "Orbit Home" && $0.date >= start
            }
            var remoteEvents: [OrbitActivityEvent] = []
            var windowEnd = end

            // HA's Logbook endpoint only filters one entity at a time. Loading
            // newest-first daily windows keeps busy homes bounded and lets us
            // stop as soon as the visible 600-event timeline is full.
            while windowEnd > start && remoteEvents.count < 600 {
                try Task.checkCancellation()
                let proposedStart = Calendar.current.date(
                    byAdding: .day,
                    value: -1,
                    to: windowEnd
                ) ?? start
                let windowStart = max(proposedStart, start)
                let entries = try await api.fetchLogbook(start: windowStart, end: windowEnd)
                let windowEvents = try await activityEventProcessor.makeEvents(
                    entries: entries,
                    catalog: catalogSnapshot
                )
                remoteEvents = try await activityEventProcessor.merged(
                    remoteEvents,
                    windowEvents
                )
                windowEnd = windowStart
            }

            let mergedEvents = try await activityEventProcessor.merged(
                remoteEvents,
                localEvents
            )
            try Task.checkCancellation()
            guard generation == activityRefreshGeneration else { return }
            activityEvents = mergedEvents
            persistActivityCache()
        } catch is CancellationError {
            return
        } catch {
            guard generation == activityRefreshGeneration else { return }
            showMessage("Activity refresh failed: \(error.localizedDescription)", isError: true)
        }
    }

    private func recordOrbitActivity(_ title: String, entityID: String? = nil) {
        let metadata = entityID.map { OrbitHomeRegistry.metadata(for: $0, catalog: catalog) }
        let event = OrbitActivityEvent(
            id: "orbit|\(Date().timeIntervalSince1970)|\(title)",
            date: Date(),
            entityID: entityID,
            title: title,
            detail: "Issued from Orbit Home",
            category: metadata?.category ?? .automation,
            roomID: metadata?.room?.id,
            personName: nil,
            isImportant: true,
            source: "Orbit Home"
        )
        activityEvents.insert(event, at: 0)
        if activityEvents.count > 600 { activityEvents.removeLast(activityEvents.count - 600) }
        persistActivityCache()
    }

    func saveConnection(baseURL: String, token: String) async throws {
        let api = try HomeAssistantAPI(baseURL: baseURL, token: token)
        connectionPhase = .connecting

        do {
            let liveStates = try await api.fetchStates()
            try KeychainVault.saveToken(token.trimmingCharacters(in: .whitespacesAndNewlines))

            savedBaseURL = api.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            defaults.set(savedBaseURL, forKey: "orbit.baseURL")
            try KeychainVault.saveBaseURL(savedBaseURL)
            accessToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
            if let accessToken {
                try? OrbitExtensionBridge.synchronize(
                    baseURL: savedBaseURL,
                    token: accessToken,
                    catalog: catalog
                )
                synchronizeWatchConfiguration()
            }
            isDemoMode = false
            replaceAllStates(liveStates)
            try await openSocket(api: api)
            showMessage("Connected to Home Assistant")
        } catch {
            connectionPhase = .unavailable(error.localizedDescription)
            throw error
        }
    }

    func disconnectAndUseDemo() {
        reconnectTask?.cancel()
        vacuumActivitySyncTask?.cancel()
        bambuPrinterActivitySyncTask?.cancel()
        widgetReloadTask?.cancel()
        liveStateFlushTask?.cancel()
        liveStateFlushTask = nil
        pendingLiveStates.removeAll(keepingCapacity: true)
        KeychainVault.deleteToken()
        OrbitExtensionBridge.deleteSharedToken()
        WatchProvisioningService.shared.clear()
        accessToken = nil
        isDemoMode = true
        connectionPhase = .demo
        seedDemoStates()

        Task {
            await socket.disconnect()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }

        if isDemoMode {
            isRefreshing = true
            try? await Task.sleep(for: .milliseconds(420))
            lastUpdated = Date()
            isRefreshing = false
            showMessage("Demo home refreshed")
            return
        }

        guard let api = try? makeAPI() else {
            connectionPhase = .unavailable("Missing credentials")
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }

        do {
            replaceAllStates(try await api.fetchStates())
            if connectionPhase != .connected {
                try await openSocket(api: api)
            }
        } catch where HomeAssistantAPI.isTransient(error) {
            // Network/TLS blips (common right after unlocking or switching
            // networks) recover on their own; keep retrying quietly.
            connectionPhase = .reconnecting
            scheduleReconnect()
        } catch {
            connectionPhase = .unavailable(error.localizedDescription)
            showMessage("Refresh failed: \(error.localizedDescription)", isError: true)
        }
    }

    /// Triggered by tapping the connection badge: drops any pending retry
    /// and the current socket, then reconnects from scratch immediately.
    func reconnectNow() async {
        guard !isDemoMode else {
            await refresh()
            return
        }
        guard !isRefreshing else { return }
        reconnectTask?.cancel()
        reconnectAttempt = 0
        connectionPhase = .connecting
        await socket.disconnect()

        guard let api = try? makeAPI() else {
            connectionPhase = .unavailable("Missing credentials")
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }
        do {
            replaceAllStates(try await api.fetchStates())
            try await openSocket(api: api)
            showMessage("Reconnecting to Home Assistant…")
        } catch {
            connectionPhase = .unavailable(error.localizedDescription)
            showMessage("Couldn't reconnect: \(error.localizedDescription)", isError: true)
            scheduleReconnect()
        }
    }

    func resumeLiveUpdates() async {
        guard !isDemoMode else { return }
        await refresh()
    }

    func toggleLamps() async {
        let shouldTurnOn = !lampsAreOn
        let ids = [catalog.bulbOne, catalog.bulbTwo].filter { !$0.isEmpty }

        guard !ids.isEmpty else {
            showMessage(HomeCommandError.missingEntity("bedroom lamps").localizedDescription, isError: true)
            return
        }

        for entityID in ids {
            setOptimisticState(entityID, state: shouldTurnOn ? "on" : "off")
        }

        await execute(
            domain: "switch",
            service: shouldTurnOn ? "turn_on" : "turn_off",
            data: ["entity_id": .array(ids.map(JSONValue.string))],
            successMessage: shouldTurnOn ? "Bedroom lamps on" : "Bedroom lamps off"
        )
    }

    func toggleEntity(_ entityID: String, friendlyName: String) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(friendlyName).localizedDescription, isError: true)
            return
        }

        let shouldTurnOn = state(for: entityID)?.isOn != true
        let domain = entityID.split(separator: ".").first.map(String.init) ?? "switch"
        setOptimisticState(entityID, state: shouldTurnOn ? "on" : "off")

        await execute(
            domain: domain,
            service: shouldTurnOn ? "turn_on" : "turn_off",
            data: ["entity_id": .string(entityID)],
            successMessage: "\(friendlyName) \(shouldTurnOn ? "on" : "off")"
        )
    }

    func setAutomationEnabled(
        _ isEnabled: Bool,
        entityID: String,
        friendlyName: String
    ) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(friendlyName).localizedDescription, isError: true)
            return
        }

        setOptimisticState(entityID, state: isEnabled ? "on" : "off")
        await execute(
            domain: "automation",
            service: isEnabled ? "turn_on" : "turn_off",
            data: ["entity_id": .string(entityID)],
            successMessage: "\(friendlyName) \(isEnabled ? "enabled" : "disabled")"
        )
    }

    func toggleLEDs() async {
        await toggleLEDs(.bedroomLEDs)
    }

    func toggleLEDs(_ target: LEDTarget) async {
        await setLEDPower(!ledSnapshot(for: target).isOn, target: target)
    }

    func setLEDPower(_ isOn: Bool) async {
        await setLEDPower(isOn, target: .bedroomLEDs)
    }

    func setLEDPower(_ isOn: Bool, target: LEDTarget) async {
        let entityID = ledEntityID(for: target)
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(target.title).localizedDescription, isError: true)
            return
        }

        setOptimisticState(entityID, state: isOn ? "on" : "off")
        await execute(
            domain: "light",
            service: isOn ? "turn_on" : "turn_off",
            data: ["entity_id": .string(entityID)],
            successMessage: "\(target.shortTitle) \(isOn ? "on" : "off")"
        )
    }

    func setLEDs(brightness: Double, rgb: (Int, Int, Int)) async {
        await setLEDs(brightness: brightness, rgb: rgb, target: .bedroomLEDs)
    }

    func setLEDs(brightness: Double, rgb: (Int, Int, Int), target: LEDTarget) async {
        let entityID = ledEntityID(for: target)
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(target.title).localizedDescription, isError: true)
            return
        }

        let safeBrightness = min(max(brightness, 0.01), 1)
        let safeRGB = (
            min(max(rgb.0, 0), 255),
            min(max(rgb.1, 0), 255),
            min(max(rgb.2, 0), 255)
        )

        setOptimisticState(
            entityID,
            state: "on",
            attributes: [
                "brightness": .number((safeBrightness * 255).rounded()),
                "rgb_color": .array([
                    .number(Double(safeRGB.0)),
                    .number(Double(safeRGB.1)),
                    .number(Double(safeRGB.2))
                ])
            ]
        )

        await execute(
            domain: "light",
            service: "turn_on",
            data: [
                "entity_id": .string(entityID),
                "brightness_pct": .number((safeBrightness * 100).rounded()),
                "rgb_color": .array([
                    .number(Double(safeRGB.0)),
                    .number(Double(safeRGB.1)),
                    .number(Double(safeRGB.2))
                ])
            ],
            successMessage: "LED look applied"
        )
    }

    // MARK: Full colour light page

    func rgbLightSnapshot(_ entityID: String) -> RGBLightSnapshot {
        guard !entityID.isEmpty,
              let lightState = state(for: entityID),
              !["unavailable", "unknown"].contains(lightState.state) else {
            return .unavailable
        }

        let brightness: Double?
        if let raw = lightState.numberAttribute("brightness") {
            brightness = min(max(raw / 255, 0), 1)
        } else {
            brightness = nil
        }

        let modes = lightState.attributes["supported_color_modes"]?.stringArrayValue ?? []
        let effect = lightState.attribute("effect")

        return RGBLightSnapshot(
            isAvailable: true,
            isOn: lightState.isOn,
            brightness: brightness,
            rgb: ledRGB(from: lightState),
            isWhiteMode: lightState.attribute("color_mode") == "white",
            supportsWhite: modes.contains("white"),
            effect: effect == "None" ? nil : effect,
            effects: lightState.attributes["effect_list"]?.stringArrayValue ?? []
        )
    }

    /// Tile subtitle: "Rainbow · 80%", "Purple · 40%", "Off".
    func rgbLightSubtitle(_ entityID: String) -> String {
        let snapshot = rgbLightSnapshot(entityID)
        guard snapshot.isAvailable else { return "Unavailable" }
        guard snapshot.isOn else { return "Off" }

        let look: String?
        if let effect = snapshot.activeEffect {
            look = RGBLightSnapshot.displayName(forEffect: effect)
        } else if snapshot.isWhiteMode {
            look = "White"
        } else {
            look = snapshot.rgb.map(RGBLightSnapshot.colorName(for:))
        }
        let percentage = snapshot.brightness.map { "\(Int(($0 * 100).rounded()))%" }
        return [look, percentage].compactMap { $0 }.joined(separator: " · ")
    }

    func setRGBLightPower(_ isOn: Bool, entityID: String, friendlyName: String) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(friendlyName).localizedDescription, isError: true)
            return
        }
        setOptimisticState(entityID, state: isOn ? "on" : "off")
        await execute(
            domain: "light",
            service: isOn ? "turn_on" : "turn_off",
            data: ["entity_id": .string(entityID)],
            successMessage: "\(friendlyName) \(isOn ? "on" : "off")"
        )
    }

    func setRGBLightBrightness(_ brightness: Double, entityID: String, friendlyName: String) async {
        guard !entityID.isEmpty else { return }
        let safe = min(max(brightness, 0.01), 1)
        setOptimisticState(entityID, state: "on", attributes: ["brightness": .number((safe * 255).rounded())])
        await execute(
            domain: "light",
            service: "turn_on",
            data: [
                "entity_id": .string(entityID),
                "brightness_pct": .number((safe * 100).rounded())
            ],
            successMessage: "\(friendlyName) at \(Int((safe * 100).rounded()))%"
        )
    }

    /// A solid colour. WLED keeps animating an effect in the new colour, so
    /// the page sends "Solid" alongside when a WLED effect is running.
    func setRGBLightColor(
        _ rgb: LEDRGBColor,
        entityID: String,
        friendlyName: String,
        clearingEffect: String? = nil
    ) async {
        guard !entityID.isEmpty else { return }
        let channels: [JSONValue] = [.number(Double(rgb.red)), .number(Double(rgb.green)), .number(Double(rgb.blue))]
        var optimistic: [String: JSONValue] = [
            "rgb_color": .array(channels),
            "color_mode": .string("rgb")
        ]
        var data: [String: JSONValue] = [
            "entity_id": .string(entityID),
            "rgb_color": .array(channels)
        ]
        if let clearingEffect {
            data["effect"] = .string(clearingEffect)
            optimistic["effect"] = .string(clearingEffect)
        } else {
            optimistic["effect"] = .null
        }
        setOptimisticState(entityID, state: "on", attributes: optimistic)
        await execute(domain: "light", service: "turn_on", data: data, successMessage: "\(friendlyName) color set")
    }

    /// Uses the strip's dedicated white channel when it has one; otherwise
    /// full RGB white.
    func setRGBLightWhite(entityID: String, friendlyName: String, brightness: Double) async {
        let snapshot = rgbLightSnapshot(entityID)
        guard snapshot.supportsWhite else {
            await setRGBLightColor(
                LEDRGBColor(red: 255, green: 255, blue: 255),
                entityID: entityID,
                friendlyName: friendlyName,
                clearingEffect: snapshot.effects.contains("Solid") ? "Solid" : nil
            )
            return
        }
        let level = (min(max(brightness, 0.01), 1) * 255).rounded()
        setOptimisticState(
            entityID,
            state: "on",
            attributes: ["color_mode": .string("white"), "brightness": .number(level), "effect": .null]
        )
        await execute(
            domain: "light",
            service: "turn_on",
            data: ["entity_id": .string(entityID), "white": .number(level)],
            successMessage: "\(friendlyName) white"
        )
    }

    func setRGBLightEffect(_ effect: String, entityID: String, friendlyName: String) async {
        guard !entityID.isEmpty else { return }
        setOptimisticState(entityID, state: "on", attributes: ["effect": .string(effect)])
        await execute(
            domain: "light",
            service: "turn_on",
            data: ["entity_id": .string(entityID), "effect": .string(effect)],
            successMessage: "\(friendlyName): \(RGBLightSnapshot.displayName(forEffect: effect))"
        )
    }

    // MARK: Filament box

    var filamentBoxHumidity: Double? {
        numericValue(for: catalog.bambuPrinter.filamentBoxHumidity)
    }

    var filamentBoxTemperature: Double? {
        numericValue(for: catalog.bambuPrinter.filamentBoxTemperature)
    }

    var filamentBoxDoorIsAvailable: Bool {
        isAvailable(catalog.bambuPrinter.filamentBoxDoor)
    }

    var filamentBoxDoorIsOpen: Bool {
        state(for: catalog.bambuPrinter.filamentBoxDoor)?.state == "on"
    }

    func setAC(mode: String? = nil, temperature: Double? = nil) async {
        await setClimate(
            entityID: catalog.bedroomAC,
            friendlyName: "Bedroom AC",
            mode: mode,
            temperature: temperature
        )
    }

    // MARK: Bedroom AC remote scenes

    /// Alex's bedroom AC exposes two IR remote presses (Turbo and the unit's
    /// display light) as Home Assistant scenes. Scenes carry no on/off state,
    /// so only an unmapped or "unavailable" scene is treated as not pressable.
    enum ACRemoteScene {
        case turbo, light

        var title: String {
            switch self {
            case .turbo: "Turbo"
            case .light: "Light"
            }
        }
    }

    func acRemoteSceneEntityID(_ scene: ACRemoteScene) -> String {
        let id = switch scene {
        case .turbo: catalog.bedroomACTurboScene
        case .light: catalog.bedroomACLightScene
        }
        return id.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func acRemoteSceneIsAvailable(_ scene: ACRemoteScene) -> Bool {
        let id = acRemoteSceneEntityID(scene)
        guard !id.isEmpty else { return false }
        return state(for: id)?.state != "unavailable"
    }

    /// The remote scenes belong to Alex's bedroom unit only.
    func acHasRemoteScenes(_ entityID: String) -> Bool {
        !entityID.isEmpty && entityID == catalog.bedroomAC
    }

    func pressACRemoteScene(_ scene: ACRemoteScene) async {
        let entityID = acRemoteSceneEntityID(scene)
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity("AC \(scene.title)").localizedDescription, isError: true)
            return
        }

        await execute(
            domain: "scene",
            service: "turn_on",
            data: ["entity_id": .string(entityID)],
            successMessage: "AC \(scene.title) sent"
        )
    }

    func setClimate(
        entityID: String,
        friendlyName: String,
        mode: String? = nil,
        temperature: Double? = nil
    ) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(friendlyName).localizedDescription, isError: true)
            return
        }

        if let mode {
            setOptimisticState(entityID, state: mode)
            await execute(
                domain: "climate",
                service: "set_hvac_mode",
                data: ["entity_id": .string(entityID), "hvac_mode": .string(mode)],
                successMessage: mode == "off"
                    ? "\(friendlyName) off"
                    : "\(friendlyName) set to \(displayName(mode))"
            )
        }

        if let temperature {
            setOptimisticAttribute(entityID, key: "temperature", value: .number(temperature))
            await execute(
                domain: "climate",
                service: "set_temperature",
                data: ["entity_id": .string(entityID), "temperature": .number(temperature)],
                successMessage: "\(friendlyName) set to \(Int(temperature))°"
            )
        }
    }

    func setClimateFanMode(_ fanMode: String, entityID: String, friendlyName: String) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(friendlyName).localizedDescription, isError: true)
            return
        }

        setOptimisticAttribute(entityID, key: "fan_mode", value: .string(fanMode))
        await execute(
            domain: "climate",
            service: "set_fan_mode",
            data: [
                "entity_id": .string(entityID),
                "fan_mode": .string(fanMode)
            ],
            successMessage: "\(friendlyName) fan set to \(displayName(fanMode))"
        )
    }

    /// One-tap preset exposed only by the iPad kiosk tiles for the two living
    /// room air conditioners. Phone and Watch controls retain their original
    /// behavior.
    func activateKioskQuickCool(entityID: String, friendlyName: String) async {
        guard UIDevice.current.userInterfaceIdiom == .pad,
              entityID == catalog.livingRoomAC || entityID == catalog.sofaAC else {
            return
        }

        let highFanMode = climateFanModes(entityID).first {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "high"
        } ?? climateFanModes(entityID).first {
            $0.lowercased().contains("high")
        } ?? "high"

        setOptimisticState(
            entityID,
            state: "cool",
            attributes: [
                "temperature": .number(18),
                "fan_mode": .string(highFanMode)
            ]
        )

        let temperatureSucceeded = await execute(
            domain: "climate",
            service: "set_temperature",
            data: [
                "entity_id": .string(entityID),
                "temperature": .number(18),
                "hvac_mode": .string("cool")
            ],
            successMessage: nil
        )

        guard temperatureSucceeded else { return }

        let fanSucceeded = await execute(
            domain: "climate",
            service: "set_fan_mode",
            data: [
                "entity_id": .string(entityID),
                "fan_mode": .string(highFanMode)
            ],
            successMessage: nil
        )

        if fanSucceeded {
            let message = "\(friendlyName) cooling at 18° · High fan"
            showMessage(message)
            recordOrbitActivity(message, entityID: entityID)
        }
    }

    func vacuumCommand(_ command: String) async {
        let entityID = catalog.vacuum
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity("vacuum").localizedDescription, isError: true)
            return
        }

        let wasPaused = vacuumState.lowercased() == "paused"
        let optimisticState: String
        let message: String
        switch command {
        case "start":
            optimisticState = "cleaning"
            message = "Cleaning started"
        case "pause":
            optimisticState = "paused"
            message = "Vacuum paused"
        case "return_to_base":
            optimisticState = "returning"
            message = "Returning to dock"
        default:
            optimisticState = vacuumState
            message = "Vacuum command sent"
        }

        setOptimisticState(entityID, state: optimisticState)
        let succeeded = await execute(
            domain: "vacuum",
            service: command,
            data: ["entity_id": .string(entityID)],
            successMessage: message
        )

        guard succeeded, !isDemoMode else { return }
        let scope = S40ProActivityController.activeScope ?? "Whole Home"
        var snapshot = vacuumActivitySnapshot(
            scope: scope,
            status: activityStatus(for: optimisticState)
        )
        if command == "start", !wasPaused {
            snapshot.elapsedSeconds = 0
            snapshot.areaSquareMeters = 0
            snapshot.progressPercent = 0
        }

        switch command {
        case "start":
            await S40ProActivityController.start(with: snapshot)
        case "pause", "return_to_base":
            await S40ProActivityController.update(with: snapshot)
        default:
            break
        }
    }

    func vacuumSettingValue(for entityID: String) -> String {
        state(for: entityID)?.state ?? "Unavailable"
    }
 
    func vacuumSettingOptions(for entityID: String) -> [String] {
        state(for: entityID)?.attributes["options"]?.stringArrayValue ?? []
    }

    func setVacuumOption(_ option: String, entityID: String, name: String) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(name).localizedDescription, isError: true)
            return
        }

        setOptimisticState(entityID, state: option)
        await execute(
            domain: "select",
            service: "select_option",
            data: [
                "entity_id": .string(entityID),
                "option": .string(option)
            ],
            successMessage: "\(name) set to \(displayName(option))"
        )
    }

    func toggleAppleTVPower() async {
        let entityID = resolved(catalog.appleTV, demo: DemoID.appleTV)
        let shouldTurnOn = !mediaIsOn(entityID)

        if let remoteID = appleTVRemoteEntityID {
            _ = await execute(
                domain: "remote",
                service: "send_command",
                data: [
                    "entity_id": .string(remoteID),
                    "command": .string(shouldTurnOn ? "wakeup" : "suspend")
                ],
                successMessage: nil
            )
        }

        await setMediaPower(
            shouldTurnOn,
            entityID: entityID,
            friendlyName: "Apple TV"
        )
    }

    func toggleMediaPower(entityID: String, friendlyName: String) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(friendlyName).localizedDescription, isError: true)
            return
        }

        if entityID == catalog.alexPCMediaPlayer {
            if alexPCIsOff {
                showMessage("Alex's PC is already off")
            } else {
                await shutdownAlexPC()
            }
            return
        }

        await setMediaPower(
            !mediaIsOn(entityID),
            entityID: entityID,
            friendlyName: friendlyName
        )
    }

    private func setMediaPower(_ isOn: Bool, entityID: String, friendlyName: String) async {
        setOptimisticState(entityID, state: isOn ? "paused" : "off")
        await execute(
            domain: "media_player",
            service: isOn ? "turn_on" : "turn_off",
            data: ["entity_id": .string(entityID)],
            successMessage: isOn ? "\(friendlyName) on" : "\(friendlyName) off"
        )
    }

    func shutdownAlexPC() async {
        guard !catalog.alexPCShutdown.isEmpty else {
            showMessage(HomeCommandError.missingEntity("Alex's PC shutdown").localizedDescription, isError: true)
            return
        }

        let succeeded = await execute(
            domain: "button",
            service: "press",
            data: ["entity_id": .string(catalog.alexPCShutdown)],
            successMessage: nil
        )

        guard succeeded else { return }
        setOptimisticState(catalog.alexPCMediaPlayer, state: "off")
        showMessage("Shutdown sent to Alex's PC")
    }

    // MARK: Dog feeder

    /// A `button` entity reads "unknown" until its first press, so only a
    /// missing or "unavailable" feeder is treated as not controllable.
    var dogFeederIsAvailable: Bool {
        guard let feeder = state(for: catalog.dogFeederDispense) else { return false }
        return feeder.state != "unavailable"
    }

    /// Home Assistant stores a button's last press time as its state.
    var dogFeederLastDispensed: Date? {
        OrbitDateParser.date(from: state(for: catalog.dogFeederDispense)?.state)
    }

    var dogFeederSubtitle: String {
        guard dogFeederIsAvailable else { return "Unavailable" }
        guard let lastDispensed = dogFeederLastDispensed else { return "Ready" }
        return "Fed \(lastDispensed.formatted(.relative(presentation: .named)))"
    }

    func dispenseDogFeeder() async {
        let entityID = catalog.dogFeederDispense.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity("Dog feeder").localizedDescription, isError: true)
            return
        }

        let succeeded = await execute(
            domain: "button",
            service: "press",
            data: ["entity_id": .string(entityID)],
            successMessage: "Dog food dispensed"
        )

        guard succeeded else { return }
        setOptimisticState(entityID, state: ISO8601DateFormatter().string(from: .now))
    }

    func appleTVCommand(_ service: String) async {
        await mediaCommand(
            service,
            entityID: resolved(catalog.appleTV, demo: DemoID.appleTV),
            friendlyName: "Apple TV"
        )
    }

    func mediaCommand(_ service: String, entityID: String, friendlyName: String) async {
        guard !entityID.isEmpty else {
            showMessage(HomeCommandError.missingEntity(friendlyName).localizedDescription, isError: true)
            return
        }

        switch service {
        case "media_play_pause":
            setOptimisticState(entityID, state: mediaIsPlaying(entityID) ? "paused" : "playing")
        case "media_stop":
            setOptimisticState(entityID, state: "idle")
        default:
            break
        }

        await execute(
            domain: "media_player",
            service: service,
            data: ["entity_id": .string(entityID)],
            successMessage: "\(friendlyName) command sent"
        )
    }

    func setMediaVolume(_ volume: Double, entityID: String, friendlyName: String) async {
        let safeVolume = min(max(volume, 0), 1)
        setOptimisticAttribute(entityID, key: "volume_level", value: .number(safeVolume))
        await execute(
            domain: "media_player",
            service: "volume_set",
            data: [
                "entity_id": .string(entityID),
                "volume_level": .number(safeVolume)
            ],
            successMessage: "\(friendlyName) volume set"
        )
    }

    func sendAppleTVRemoteCommand(_ command: String) async {
        guard let remoteID = appleTVRemoteEntityID else {
            showMessage("Apple TV remote entity was not found", isError: true)
            return
        }

        await execute(
            domain: "remote",
            service: "send_command",
            data: [
                "entity_id": .string(remoteID),
                "command": .string(command)
            ],
            successMessage: "Remote command sent"
        )
    }

    func loadArtwork(path: String) async -> UIImage? {
        guard !isDemoMode, let api = try? makeAPI() else { return nil }
        guard let data = try? await api.fetchAuthenticatedData(pathOrURL: path) else { return nil }
        return UIImage(data: data)
    }

    func cameraStreamURL(entityID: String) async throws -> URL {
        guard !isDemoMode else { throw HomeCommandError.unexpectedResponse }
        let normalizedID = entityID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty else {
            throw HomeCommandError.missingEntity("living room camera")
        }
        return try await socket.requestCameraStreamURL(entityID: normalizedID)
    }

    func cleanRooms(_ rooms: Set<VacuumRoom>) async {
        guard !rooms.isEmpty else {
            showMessage("Choose at least one room", isError: true)
            return
        }

        if isDemoMode {
            setOptimisticState(catalog.vacuum, state: "cleaning")
            showMessage("Cleaning \(rooms.count) room\(rooms.count == 1 ? "" : "s")")
            return
        }

        guard !catalog.vacuumRoomScript.isEmpty else {
            showMessage("Map a vacuum-room script in Settings first", isError: true)
            return
        }

        let roomIDs = rooms.sorted { $0.id < $1.id }.map { JSONValue.number(Double($0.id)) }
        let succeeded = await runScript(
            catalog.vacuumRoomScript,
            variables: [
                "rooms": .array(roomIDs),
                "map_id": .number(Double(VacuumRoom.currentMapID))
            ],
            successMessage: "Room clean sent"
        )

        guard succeeded else { return }
        let sortedRooms = rooms.sorted { $0.id < $1.id }
        let scope = sortedRooms.count == 1
            ? sortedRooms[0].name
            : "\(sortedRooms.count) rooms"
        var snapshot = vacuumActivitySnapshot(scope: scope, status: .cleaning)
        snapshot.elapsedSeconds = 0
        snapshot.areaSquareMeters = 0
        snapshot.progressPercent = 0
        await S40ProActivityController.start(with: snapshot)
    }

    func runScene(_ kind: SceneKind) async {
        switch kind {
        case .sleepCool:
            await runOptionalScene(
                entityID: catalog.sleepCoolScript,
                demoAction: { [weak self] in
                    self?.setOptimisticState(self?.catalog.bedroomAC ?? "", state: "cool")
                    self?.setOptimisticAttribute(
                        self?.catalog.bedroomAC ?? "",
                        key: "temperature",
                        value: .number(20)
                    )
                },
                name: "Sleep Cool"
            )

        case .sleepWarm:
            await runOptionalScene(
                entityID: catalog.sleepWarmScript,
                demoAction: { [weak self] in
                    self?.setOptimisticState(self?.catalog.bedroomAC ?? "", state: "heat")
                    self?.setOptimisticAttribute(
                        self?.catalog.bedroomAC ?? "",
                        key: "temperature",
                        value: .number(21)
                    )
                },
                name: "Sleep Warm"
            )

        case .allOff:
            if !catalog.alexAllOffScript.isEmpty && !isDemoMode {
                await runOptionalScene(
                    entityID: catalog.alexAllOffScript,
                    demoAction: { },
                    name: "Alex All Off"
                )
            } else {
                await turnOffEntities(
                    [
                        catalog.bulbOne,
                        catalog.bulbTwo,
                        resolved(catalog.bedroomLEDs, demo: DemoID.leds),
                        catalog.alexBackboardLEDs,
                        catalog.alexBatteryBoxLights,
                        catalog.alexTableLEDs,
                        catalog.bedroomAC,
                        resolved(catalog.appleTV, demo: DemoID.appleTV)
                    ],
                    buttonEntityIDs: [catalog.alexPCShutdown],
                    successMessage: "Alex's room is off"
                )
            }

        case .cleanBedroom:
            await cleanRooms([VacuumRoom.all[0]])

        case .cleanLivingRoom:
            if let room = VacuumRoom.all.first(where: { $0.id == 2 }) {
                await cleanRooms([room])
            }

        case .dockVacuum:
            await vacuumCommand("return_to_base")

        case .masterAllOff:
            await turnOffEntities(
                [catalog.masterBedroomAC, catalog.masterBedroomTV],
                successMessage: "Master bedroom is off"
            )

        case .momGoodNight:
            await runOptionalScene(
                entityID: catalog.momGoodNightScript,
                demoAction: { },
                name: "Nora's Good Night"
            )

        case .wholeHomeAllOff:
            if !catalog.wholeHomeAllOffScript.isEmpty && !isDemoMode {
                await runOptionalScene(
                    entityID: catalog.wholeHomeAllOffScript,
                    demoAction: { },
                    name: "Whole Home All Off"
                )
            } else {
                await turnOffEntities(
                    [
                        catalog.bulbOne,
                        catalog.bulbTwo,
                        resolved(catalog.bedroomLEDs, demo: DemoID.leds),
                        catalog.alexBackboardLEDs,
                        catalog.alexBatteryBoxLights,
                        catalog.alexTableLEDs,
                        catalog.bedroomAC,
                        catalog.appleTV,
                        catalog.livingRoomAC,
                        catalog.sofaAC,
                        catalog.livingRoomTV,
                        catalog.miaLEDs,
                        catalog.miaAC,
                        catalog.miaTV,
                        catalog.masterBedroomAC,
                        catalog.masterBedroomTV
                    ],
                    buttonEntityIDs: [catalog.alexPCShutdown],
                    successMessage: "Known home devices are off"
                )
            }

        case .miaCool:
            await setClimate(
                entityID: catalog.miaAC,
                friendlyName: "Mia's AC",
                mode: "cool"
            )

        case .miaAllOff:
            await turnOffEntities(
                [catalog.miaLEDs, catalog.miaAC, catalog.miaTV],
                successMessage: "Mia's room is off"
            )

        case .cleanMiaBedroom:
            if let room = VacuumRoom.all.first(where: { $0.id == 5 }) {
                await cleanRooms([room])
            }

        case .miaGoodNight:
            await runOptionalScene(
                entityID: catalog.miaGoodNightScript,
                demoAction: { },
                name: "Mia's Good Night"
            )
        }
    }

    func sceneIsReady(_ kind: SceneKind) -> Bool {
        if isDemoMode { return true }

        switch kind {
        case .sleepCool:
            return !catalog.sleepCoolScript.isEmpty
        case .sleepWarm:
            return !catalog.sleepWarmScript.isEmpty
        case .momGoodNight:
            return !catalog.momGoodNightScript.isEmpty
        case .miaGoodNight:
            return !catalog.miaGoodNightScript.isEmpty
        case .cleanBedroom, .cleanLivingRoom, .cleanMiaBedroom:
            return !catalog.vacuumRoomScript.isEmpty
        default:
            return true
        }
    }

    func showMessage(_ message: String, isError: Bool = false) {
        messageTask?.cancel()
        let toastAnimation = OrbitMotion.toast(
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            isPad: UIDevice.current.userInterfaceIdiom == .pad
        )
        withAnimation(toastAnimation) {
            commandMessage = message
            commandMessageIsError = isError
        }

        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            withAnimation(toastAnimation) {
                self?.commandMessage = nil
            }
        }
    }

    private func runOptionalScene(
        entityID: String,
        demoAction: @MainActor () -> Void,
        name: String
    ) async {
        if isDemoMode {
            demoAction()
            showMessage("\(name) activated")
            return
        }

        guard !entityID.isEmpty else {
            showMessage("Map the \(name) script in Settings first", isError: true)
            return
        }

        let domain = entityID.split(separator: ".").first.map(String.init)
        if domain == "scene" {
            await execute(
                domain: "scene",
                service: "turn_on",
                data: ["entity_id": .string(entityID)],
                successMessage: "\(name) activated"
            )
        } else {
            await runScript(entityID, variables: [:], successMessage: "\(name) activated")
        }
    }

    @discardableResult
    private func runScript(
        _ entityID: String,
        variables: [String: JSONValue],
        successMessage: String
    ) async -> Bool {
        var data: [String: JSONValue] = ["entity_id": .string(entityID)]
        if !variables.isEmpty {
            data["variables"] = .object(variables)
        }

        return await execute(
            domain: "script",
            service: "turn_on",
            data: data,
            successMessage: successMessage
        )
    }

    private func turnOffEntities(
        _ entityIDs: [String],
        buttonEntityIDs: [String] = [],
        successMessage: String
    ) async {
        let availableIDs = Array(Set(entityIDs.filter { !$0.isEmpty }))
        let buttonsToPress = Array(Set(buttonEntityIDs.filter { !$0.isEmpty }))
        guard !availableIDs.isEmpty || !buttonsToPress.isEmpty else {
            showMessage("No devices are mapped for this scene", isError: true)
            return
        }

        let grouped = Dictionary(grouping: availableIDs) { entityID in
            entityID.split(separator: ".").first.map(String.init) ?? "switch"
        }
        var succeeded = true

        if availableIDs.contains(resolved(catalog.appleTV, demo: DemoID.appleTV)),
           let remoteID = appleTVRemoteEntityID {
            let remoteSucceeded = await execute(
                domain: "remote",
                service: "send_command",
                data: [
                    "entity_id": .string(remoteID),
                    "command": .string("suspend")
                ],
                successMessage: nil
            )
            succeeded = succeeded && remoteSucceeded
        }

        for (domain, ids) in grouped {
            guard ["switch", "light", "climate", "media_player"].contains(domain) else { continue }
            ids.forEach { setOptimisticState($0, state: "off") }
            let result = await execute(
                domain: domain,
                service: "turn_off",
                data: ["entity_id": .array(ids.map(JSONValue.string))],
                successMessage: nil
            )
            succeeded = succeeded && result
        }

        if !buttonsToPress.isEmpty {
            let result = await execute(
                domain: "button",
                service: "press",
                data: ["entity_id": .array(buttonsToPress.map(JSONValue.string))],
                successMessage: nil
            )
            succeeded = succeeded && result
        }

        if succeeded {
            showMessage(successMessage)
        }
    }

    @discardableResult
    private func execute(
        domain: String,
        service: String,
        data: [String: JSONValue],
        successMessage: String?
    ) async -> Bool {
        if isDemoMode {
            commandCount += 1
            try? await Task.sleep(for: .milliseconds(180))
            commandCount = max(0, commandCount - 1)
            if let successMessage {
                showMessage(successMessage)
                recordOrbitActivity(successMessage, entityID: activityEntityID(from: data))
            }
            return true
        }

        guard let api = try? makeAPI() else {
            showMessage(HomeCommandError.missingCredentials.localizedDescription, isError: true)
            return false
        }

        commandCount += 1
        defer { commandCount = max(0, commandCount - 1) }

        do {
            let changedStates = try await api.callService(domain: domain, service: service, data: data)
            apply(changedStates)
            WidgetCenter.shared.reloadAllTimelines()
            if let successMessage {
                showMessage(successMessage)
                recordOrbitActivity(successMessage, entityID: activityEntityID(from: data))
            }
            return true
        } catch {
            showMessage(error.localizedDescription, isError: true)
            await refresh()
            return false
        }
    }

    private func activityEntityID(from data: [String: JSONValue]) -> String? {
        guard let value = data["entity_id"] else { return nil }
        if let single = value.stringValue { return single }
        return value.stringArrayValue?.first
    }

    private func connectUsingSavedCredentials() async {
        guard let api = try? makeAPI() else {
            isDemoMode = true
            connectionPhase = .demo
            return
        }

        do {
            replaceAllStates(try await api.fetchStates())
            try await openSocket(api: api)
        } catch {
            // Short TLS/network blips stay "Reconnecting"; only report
            // Offline once retries have failed for a while.
            connectionPhase = HomeAssistantAPI.isTransient(error) && reconnectAttempt < 4
                ? .reconnecting
                : .unavailable(error.localizedDescription)
            scheduleReconnect()
        }
    }

    private func openSocket(api: HomeAssistantAPI) async throws {
        // Home Assistant can emit dozens of state changes every second from
        // continuously updating sensors. Only decode/publish entities Orbit
        // actually renders; unrelated events previously invalidated the whole
        // SwiftUI tree and were the main source of UI stalls.
        let trackedIDs = trackedEntityIDs
        try await socket.connect(
            baseURL: api.baseURL,
            token: api.token,
            trackedEntityIDs: trackedIDs,
            onConnected: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.reconnectTask?.cancel()
                    self?.reconnectAttempt = 0
                    self?.connectionPhase = .connected
                }
            },
            onState: { [weak self] state in
                guard trackedIDs.contains(state.entityID) else { return }
                Task { @MainActor [weak self] in
                    self?.enqueueLiveState(state)
                }
            },
            onDisconnected: { [weak self] reason in
                Task { @MainActor [weak self] in
                    guard self?.isDemoMode == false else { return }
                    self?.connectionPhase = .reconnecting
                    self?.scheduleReconnect(reason: reason)
                }
            }
        )
    }

    private func scheduleReconnect(reason: String? = nil) {
        reconnectTask?.cancel()
        if let reason, !reason.isEmpty {
            connectionPhase = .reconnecting
        }

        // 2 s, 4 s, 8 s, 15 s, then every 30 s: quick recovery from a blip
        // without hammering a relay that is genuinely down.
        let delays: [Double] = [2, 4, 8, 15, 30]
        let delay = delays[min(reconnectAttempt, delays.count - 1)]
        reconnectAttempt += 1
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.connectUsingSavedCredentials()
        }
    }

    private func makeAPI() throws -> HomeAssistantAPI {
        guard let accessToken else {
            throw HomeCommandError.missingCredentials
        }
        return try HomeAssistantAPI(baseURL: savedBaseURL, token: accessToken)
    }

    private func replaceAllStates(_ newStates: [HAEntityState]) {
        let trackedIDs = trackedEntityIDs
        let relevantStates = newStates.filter { trackedIDs.contains($0.entityID) }
        states = Dictionary(uniqueKeysWithValues: relevantStates.map { ($0.entityID, $0) })
        if !isDemoMode, !hasLiveStates { hasLiveStates = true }
        lastUpdated = Date()
        let changedEntityIDs = Set(relevantStates.map(\.entityID))
        synchronizeVacuumActivityIfNeeded(changedEntityIDs: changedEntityIDs)
        synchronizeBambuPrinterActivityIfNeeded(changedEntityIDs: changedEntityIDs)
        scheduleWidgetReloadIfNeeded(changedEntityIDs: changedEntityIDs)
    }

    private func apply(_ newStates: [HAEntityState]) {
        let trackedIDs = trackedEntityIDs
        let relevantStates = newStates.filter { incoming in
            guard trackedIDs.contains(incoming.entityID) else { return false }
            guard let current = states[incoming.entityID] else { return true }
            return current.state != incoming.state || current.attributes != incoming.attributes
        }
        guard !relevantStates.isEmpty else { return }

        // Assign the dictionary once so one service response produces one
        // ObservableObject invalidation rather than one per changed entity.
        var updatedStates = states
        for state in relevantStates { updatedStates[state.entityID] = state }
        states = updatedStates
        let now = Date()
        if lastUpdated.map({ now.timeIntervalSince($0) > 5 }) ?? true {
            lastUpdated = now
        }
        let changedEntityIDs = Set(relevantStates.map(\.entityID))
        synchronizeVacuumActivityIfNeeded(changedEntityIDs: changedEntityIDs)
        synchronizeBambuPrinterActivityIfNeeded(changedEntityIDs: changedEntityIDs)
        scheduleWidgetReloadIfNeeded(changedEntityIDs: changedEntityIDs)
    }

    private func enqueueLiveState(_ state: HAEntityState) {
        if let pending = pendingLiveStates[state.entityID],
           pending.state == state.state,
           pending.attributes == state.attributes {
            return
        }
        if pendingLiveStates[state.entityID] == nil,
           let current = states[state.entityID],
           current.state == state.state,
           current.attributes == state.attributes {
            return
        }

        pendingLiveStates[state.entityID] = state
        guard liveStateFlushTask == nil else { return }

        liveStateFlushTask = Task { [weak self] in
            let delay = UIDevice.current.userInterfaceIdiom == .pad ? 450 : 100
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled, let self else { return }
            let batch = Array(self.pendingLiveStates.values)
            self.pendingLiveStates.removeAll(keepingCapacity: true)
            self.liveStateFlushTask = nil
            self.apply(batch)
        }
    }

    private var trackedEntityIDs: Set<String> {
        if let trackedEntityIDCache { return trackedEntityIDCache }

        var result = Set(
            Mirror(reflecting: catalog).children.compactMap { child in
                (child.value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        )
        result.formUnion(catalog.bambuPrinter.allEntityIDs)
        result.formUnion(catalog.bambuPrinter.filamentBoxEntityIDs)
        result.formUnion(catalog.alexTrackerIDs)
        result.formUnion(catalog.alexTrackerNearSensorIDs)

        result.formUnion([
            OrbitPreparedEntities.filteredAlexOccupancy,
            OrbitPreparedEntities.alexOccupancyLastChange,
            OrbitPreparedEntities.alexOccupiedToday,
            OrbitPreparedEntities.alexOccupiedThisWeek,
            OrbitPreparedEntities.alexSessionsToday,
            OrbitPreparedEntities.alexPerson,
            OrbitPreparedEntities.noraPerson,
            OrbitPreparedEntities.noraLastArrival,
            OrbitPreparedEntities.noraLastDeparture,
            OrbitPreparedEntities.miaHomeConfirmed,
            OrbitPreparedEntities.miaLastArrival,
            OrbitPreparedEntities.miaLastDeparture,
            OrbitPreparedEntities.theoHomeConfirmed,
            OrbitPreparedEntities.theoLastArrival,
            OrbitPreparedEntities.theoLastDeparture,
            OrbitPreparedEntities.vacuumSessionsThisWeek,
            OrbitPreparedEntities.vacuumSecondsThisWeek,
            OrbitPreparedEntities.alexHubOnline,
            OrbitPreparedEntities.sofaHubOnline,
            OrbitPreparedEntities.miaHubOnline,
            OrbitPreparedEntities.masterHubOnline,
            OrbitPreparedEntities.livingHubOnline
        ])

        for device in EnergyDeviceDefinition.all {
            result.insert(device.activeEntityID)
            if let powerEntityID = device.powerEntityID {
                result.insert(powerEntityID)
            }
            if let energyTotalEntity = device.energyTotalEntity {
                result.insert(energyTotalEntity)
            }
            for period in EnergyPeriod.allCases {
                result.insert(device.runtimeEntity(for: period))
                if let energyEntityID = device.energyEntity(for: period) {
                    result.insert(energyEntityID)
                }
            }
        }

        let trackedIDs = Set(result.filter { !$0.isEmpty })
        trackedEntityIDCache = trackedIDs
        return trackedIDs
    }

    private func scheduleWidgetReloadIfNeeded(changedEntityIDs: Set<String>) {
        guard !isDemoMode else { return }

        let relevantIDs = Set([
            catalog.bulbOne,
            catalog.bulbTwo,
            catalog.bedroomLEDs,
            catalog.alexBatteryBoxLights,
            catalog.alexTableLEDs,
            catalog.bedroomAC,
            catalog.bedroomTemperature,
            catalog.bedroomHumidity,
            catalog.bedroomLux,
            catalog.balconyDoor,
            catalog.livingRoomAC,
            catalog.livingRoomTemperature,
            catalog.miaAC,
            catalog.miaTemperature,
            catalog.masterBedroomAC,
            catalog.vacuum,
            catalog.vacuumBattery
        ].filter { !$0.isEmpty })

        guard !changedEntityIDs.isDisjoint(with: relevantIDs) else { return }

        widgetReloadTask?.cancel()
        widgetReloadTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func setOptimisticState(
        _ entityID: String,
        state: String,
        attributes: [String: JSONValue] = [:]
    ) {
        guard !entityID.isEmpty else { return }

        if var existing = states[entityID] {
            existing.state = state
            existing.attributes.merge(attributes) { _, new in new }
            states[entityID] = existing
        } else {
            states[entityID] = .preview(entityID, state: state, name: entityID, attributes: attributes)
        }
    }

    private func setOptimisticAttribute(_ entityID: String, key: String, value: JSONValue) {
        guard var existing = states[entityID] else { return }
        existing.attributes[key] = value
        states[entityID] = existing
    }

    private func resolved(_ liveID: String, demo demoID: String) -> String {
        if liveID.isEmpty && isDemoMode { return demoID }
        return liveID
    }

    private func isAvailable(_ entityID: String) -> Bool {
        guard let entityState = state(for: entityID) else { return false }
        return !["unavailable", "unknown"].contains(entityState.state)
    }

    private func ledRGB(from state: HAEntityState) -> LEDRGBColor? {
        for key in ["rgb_color", "rgbw_color", "rgbww_color"] {
            if let rgb = state.attributes[key]?.doubleArrayValue, rgb.count >= 3 {
                return LEDRGBColor(
                    red: Int(rgb[0].rounded()),
                    green: Int(rgb[1].rounded()),
                    blue: Int(rgb[2].rounded())
                )
            }
        }

        guard let hs = state.attributes["hs_color"]?.doubleArrayValue, hs.count >= 2 else {
            return nil
        }
        return rgbFromHSV(hue: hs[0], saturation: hs[1] / 100)
    }

    private func rgbFromHSV(hue: Double, saturation: Double) -> LEDRGBColor {
        let normalizedHue = hue.truncatingRemainder(dividingBy: 360) / 60
        let safeHue = normalizedHue < 0 ? normalizedHue + 6 : normalizedHue
        let safeSaturation = min(max(saturation, 0), 1)
        let chroma = safeSaturation
        let intermediate = chroma * (1 - abs(safeHue.truncatingRemainder(dividingBy: 2) - 1))
        let offset = 1 - chroma

        let channels: (Double, Double, Double)
        switch safeHue {
        case 0..<1: channels = (chroma, intermediate, 0)
        case 1..<2: channels = (intermediate, chroma, 0)
        case 2..<3: channels = (0, chroma, intermediate)
        case 3..<4: channels = (0, intermediate, chroma)
        case 4..<5: channels = (intermediate, 0, chroma)
        default: channels = (chroma, 0, intermediate)
        }

        return LEDRGBColor(
            red: Int(((channels.0 + offset) * 255).rounded()),
            green: Int(((channels.1 + offset) * 255).rounded()),
            blue: Int(((channels.2 + offset) * 255).rounded())
        )
    }

    func displayName(_ value: String) -> String {
        value
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .capitalized
    }

    private func iso8601Date(from value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }

    private func persistCatalog() {
        if let data = try? JSONEncoder().encode(catalog) {
            defaults.set(data, forKey: "orbit.entityCatalog")
        }
        try? OrbitExtensionBridge.saveCatalog(catalog)
        synchronizeWatchConfiguration()

        if isDemoMode {
            seedDemoStates()
        }
    }

    private func synchronizeWatchConfiguration() {
        guard let accessToken, !savedBaseURL.isEmpty else { return }
        WatchProvisioningService.shared.provision(
            baseURL: savedBaseURL,
            token: accessToken,
            catalog: catalog,
            profile: selectedProfile
        )
    }

    private func persistHomeLayouts() {
        if let data = try? JSONEncoder().encode(homeLayouts) {
            defaults.set(data, forKey: "orbit.homeLayouts")
        }
    }

    private func persistHouseholdHomeLayout() {
        if let data = try? JSONEncoder().encode(householdHomeLayout) {
            defaults.set(data, forKey: "orbit.householdHomeLayout")
        }
    }

    private func persistEnergySettings() {
        if let data = try? JSONEncoder().encode(energySettings) {
            defaults.set(data, forKey: "orbit.energySettings")
        }
    }

    private func persistActivityCache() {
        if let data = try? JSONEncoder().encode(Array(activityEvents.prefix(600))) {
            defaults.set(data, forKey: "orbit.activityCache")
        }
    }

    private func makeDemoHistory(
        entityIDs: [String],
        start: Date,
        end: Date
    ) -> [String: [HAHistoryState]] {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let calendar = Calendar.current
        var result: [String: [HAHistoryState]] = [:]

        for (entityIndex, entityID) in entityIDs.enumerated() {
            var points: [HAHistoryState] = []
            var cursor = start
            var isOn = false
            var step = 0
            while cursor < end {
                let hourOffset = (entityIndex * 3 + step * 5) % 11
                let transition = calendar.date(byAdding: .hour, value: max(hourOffset, 1), to: cursor) ?? end
                guard transition < end else { break }
                isOn.toggle()
                points.append(
                    HAHistoryState(
                        entityID: entityID,
                        state: isOn ? "on" : "off",
                        lastChanged: formatter.string(from: transition),
                        lastUpdated: formatter.string(from: transition)
                    )
                )
                cursor = calendar.date(byAdding: .hour, value: isOn ? 2 : 5, to: transition) ?? end
                step += 1
            }
            if points.isEmpty {
                points = [
                    HAHistoryState(
                        entityID: entityID,
                        state: "off",
                        lastChanged: formatter.string(from: start),
                        lastUpdated: formatter.string(from: start)
                    )
                ]
            }
            result[entityID] = points
        }
        return result
    }

    private func makeDemoActivityEvents() -> [OrbitActivityEvent] {
        let now = Date()
        return [
            .init(id: "demo-1", date: now.addingTimeInterval(-8 * 60), entityID: OrbitPreparedEntities.filteredAlexOccupancy, title: "Alex's Bedroom", detail: "Occupied", category: .presence, roomID: HomeRoom.alexBedroom.id, personName: nil, isImportant: true, source: "Home Assistant"),
            .init(id: "demo-2", date: now.addingTimeInterval(-21 * 60), entityID: catalog.livingRoomAC, title: "Living Room AC", detail: "Turned on", category: .climate, roomID: HomeRoom.livingRoom.id, personName: nil, isImportant: true, source: "Home Assistant"),
            .init(id: "demo-3", date: now.addingTimeInterval(-33 * 60), entityID: catalog.balconyDoor, title: "Alex's Balcony Door", detail: "Closed", category: .security, roomID: HomeRoom.alexBedroom.id, personName: nil, isImportant: true, source: "Home Assistant"),
            .init(id: "demo-4", date: now.addingTimeInterval(-48 * 60), entityID: catalog.vacuum, title: "Xiaomi S40 Pro", detail: "Finished and docked", category: .cleaning, roomID: HomeRoom.cleaning.id, personName: nil, isImportant: true, source: "Home Assistant"),
            .init(id: "demo-5", date: now.addingTimeInterval(-75 * 60), entityID: OrbitPreparedEntities.alexPerson, title: "Alex", detail: "Arrived home", category: .people, roomID: nil, personName: "Alex", isImportant: true, source: "Home Assistant")
        ]
    }

    private func seedDemoStates() {
        hasLiveStates = false
        let humidityID = resolved(catalog.bedroomHumidity, demo: DemoID.humidity)
        let luxID = resolved(catalog.bedroomLux, demo: DemoID.lux)
        let ledsID = resolved(catalog.bedroomLEDs, demo: DemoID.leds)
        let appleTVID = resolved(catalog.appleTV, demo: DemoID.appleTV)

        states = [
            catalog.bulbOne: .preview(catalog.bulbOne, state: "on", name: "Bulb One"),
            catalog.bulbTwo: .preview(catalog.bulbTwo, state: "on", name: "Bulb Two"),
            catalog.balconyDoor: .preview(catalog.balconyDoor, state: "off", name: "Balcony Door"),
            catalog.bedroomPresence: .preview(
                catalog.bedroomPresence,
                state: "on",
                name: "Bedroom Presence"
            ),
            OrbitPreparedEntities.filteredAlexOccupancy: .preview(
                OrbitPreparedEntities.filteredAlexOccupancy,
                state: "on",
                name: "Orbit Alex Bedroom Occupancy"
            ),
            OrbitPreparedEntities.alexOccupancyLastChange: .preview(
                OrbitPreparedEntities.alexOccupancyLastChange,
                state: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-18 * 60)),
                name: "Alex Occupancy Last Change"
            ),
            OrbitPreparedEntities.alexOccupiedToday: .preview(
                OrbitPreparedEntities.alexOccupiedToday,
                state: "0.8",
                name: "Alex Occupied Today",
                attributes: ["unit_of_measurement": .string("h")]
            ),
            OrbitPreparedEntities.alexOccupiedThisWeek: .preview(
                OrbitPreparedEntities.alexOccupiedThisWeek,
                state: "4.6",
                name: "Alex Occupied This Week",
                attributes: ["unit_of_measurement": .string("h")]
            ),
            OrbitPreparedEntities.alexSessionsToday: .preview(
                OrbitPreparedEntities.alexSessionsToday,
                state: "3",
                name: "Alex Presence Sessions Today"
            ),
            catalog.bedroomTemperature: .preview(
                catalog.bedroomTemperature,
                state: "23.4",
                name: "Bedroom Temperature",
                attributes: ["unit_of_measurement": .string("°C")]
            ),
            catalog.bedroomAC: .preview(
                catalog.bedroomAC,
                state: "cool",
                name: "Bedroom AC",
                attributes: [
                    "temperature": .number(18),
                    "current_temperature": .number(23.4),
                    "hvac_modes": .array([.string("off"), .string("cool"), .string("heat"), .string("fan_only")]),
                    "fan_mode": .string("auto"),
                    "fan_modes": .array([.string("auto"), .string("low"), .string("medium"), .string("high")])
                ]
            ),
            catalog.vacuum: .preview(
                catalog.vacuum,
                state: "docked",
                name: "Xiaomi S40 Pro",
                attributes: ["battery_level": .number(100)]
            ),
            catalog.vacuumBattery: .preview(
                catalog.vacuumBattery,
                state: "100",
                name: "Xiaomi S40 Pro Battery"
            ),
            catalog.vacuumCleaningArea: .preview(
                catalog.vacuumCleaningArea,
                state: "4250",
                name: "Xiaomi S40 Pro Cleaning Area"
            ),
            catalog.vacuumCleaningTime: .preview(
                catalog.vacuumCleaningTime,
                state: "1080",
                name: "Xiaomi S40 Pro Cleaning Time",
                attributes: ["unit_of_measurement": .string("s")]
            ),
            catalog.vacuumCleaningProgress: .preview(
                catalog.vacuumCleaningProgress,
                state: "42",
                name: "Xiaomi S40 Pro Cleaning Progress",
                attributes: ["unit_of_measurement": .string("%")]
            ),
            catalog.weather: .preview(
                catalog.weather,
                state: "sunny",
                name: "Forecast Home",
                attributes: ["temperature": .number(29)]
            ),
            humidityID: .preview(humidityID, state: "54", name: "Bedroom Humidity"),
            luxID: .preview(luxID, state: "18", name: "Bedroom Illuminance"),
            ledsID: .preview(
                ledsID,
                state: "on",
                name: "Bedroom LEDs",
                attributes: [
                    "brightness": .number(174),
                    "rgb_color": .array([.number(74), .number(172), .number(168)])
                ]
            ),
            catalog.alexBackboardLEDs: .preview(
                catalog.alexBackboardLEDs,
                state: "off",
                name: "Alex's Backboard LEDs"
            ),
            catalog.alexBatteryBoxLights: .preview(
                catalog.alexBatteryBoxLights,
                state: "on",
                name: "Battery Box Lights"
            ),
            catalog.alexTableLEDs: .preview(
                catalog.alexTableLEDs,
                state: "on",
                name: "Alex's Table LEDs"
            ),
            appleTVID: .preview(
                appleTVID,
                state: "playing",
                name: "Apple TV",
                attributes: [
                    "media_title": .string("Living Room Ambience"),
                    "app_name": .string("Apple TV"),
                    "media_position": .number(128),
                    "media_duration": .number(360),
                    "media_position_updated_at": .string(ISO8601DateFormatter().string(from: Date()))
                ]
            ),
            DemoID.appleTVRemote: .preview(
                DemoID.appleTVRemote,
                state: "on",
                name: "Apple TV Remote"
            ),
            catalog.livingRoomTemperature: .preview(
                catalog.livingRoomTemperature,
                state: "24.1",
                name: "Living Room Temperature"
            ),
            catalog.livingRoomHumidity: .preview(
                catalog.livingRoomHumidity,
                state: "52",
                name: "Living Room Humidity"
            ),
            catalog.masterBedroomTemperature: .preview(
                catalog.masterBedroomTemperature,
                state: "23.4",
                name: "Master Bedroom Temperature"
            ),
            catalog.masterBedroomHumidity: .preview(
                catalog.masterBedroomHumidity,
                state: "49",
                name: "Master Bedroom Humidity"
            ),
            catalog.laundryTemperature: .preview(
                catalog.laundryTemperature,
                state: "25.3",
                name: "Laundry Room Temperature"
            ),
            catalog.laundryHumidity: .preview(
                catalog.laundryHumidity,
                state: "61",
                name: "Laundry Room Humidity"
            ),
            catalog.laundryFan: .preview(
                catalog.laundryFan,
                state: "off",
                name: "Laundry Room Fan"
            ),
            catalog.dogFeederDispense: .preview(
                catalog.dogFeederDispense,
                state: ISO8601DateFormatter().string(from: .now.addingTimeInterval(-3 * 3_600)),
                name: "Dog Feeder Dispense"
            ),
            catalog.livingRoomAC: .preview(
                catalog.livingRoomAC,
                state: "off",
                name: "Living Room AC",
                attributes: [
                    "temperature": .number(21),
                    "current_temperature": .number(24.1),
                    "hvac_modes": .array([.string("off"), .string("cool"), .string("heat"), .string("fan_only")]),
                    "fan_mode": .string("auto"),
                    "fan_modes": .array([.string("auto"), .string("low"), .string("medium"), .string("high")])
                ]
            ),
            catalog.sofaAC: .preview(
                catalog.sofaAC,
                state: "off",
                name: "Sofa AC",
                attributes: [
                    "temperature": .number(21),
                    "current_temperature": .number(24.1),
                    "hvac_modes": .array([.string("off"), .string("cool"), .string("heat"), .string("fan_only")]),
                    "fan_mode": .string("auto"),
                    "fan_modes": .array([.string("auto"), .string("low"), .string("medium"), .string("high")])
                ]
            ),
            catalog.livingRoomBalconyDoor: .preview(
                catalog.livingRoomBalconyDoor,
                state: "off",
                name: "Living Room Balcony Door"
            ),
            catalog.livingRoomTV: .preview(
                catalog.livingRoomTV,
                state: "off",
                name: "Living Room TV",
                attributes: ["volume_level": .number(0.22)]
            ),
            catalog.livingRoomCamera: .preview(
                catalog.livingRoomCamera,
                state: "idle",
                name: "Mi 360 Camera"
            ),
            catalog.alexPCMediaPlayer: .preview(
                catalog.alexPCMediaPlayer,
                state: "idle",
                name: "Alex's PC",
                attributes: ["volume_level": .number(0.34)]
            ),
            catalog.printerBlackInk: .preview(
                catalog.printerBlackInk,
                state: "72",
                name: "Black Ink"
            ),
            catalog.printerTriColorInk: .preview(
                catalog.printerTriColorInk,
                state: "58",
                name: "Tri-Color Ink"
            ),
            catalog.bambuPrinter.printStatus: .preview(
                catalog.bambuPrinter.printStatus,
                state: "running",
                name: "Bambu Print Status"
            ),
            catalog.bambuPrinter.printProgress: .preview(
                catalog.bambuPrinter.printProgress,
                state: "42",
                name: "Bambu Print Progress",
                attributes: ["unit_of_measurement": .string("%")]
            ),
            catalog.bambuPrinter.taskName: .preview(
                catalog.bambuPrinter.taskName,
                state: "AMS Lite top mount (Update v1.1)",
                name: "Bambu Task Name"
            ),
            catalog.bambuPrinter.currentStage: .preview(
                catalog.bambuPrinter.currentStage,
                state: "printing",
                name: "Bambu Current Stage"
            ),
            catalog.bambuPrinter.remainingTime: .preview(
                catalog.bambuPrinter.remainingTime,
                state: "124",
                name: "Bambu Remaining Time",
                attributes: ["unit_of_measurement": .string("min")]
            ),
            catalog.bambuPrinter.currentLayer: .preview(
                catalog.bambuPrinter.currentLayer,
                state: "80",
                name: "Bambu Current Layer"
            ),
            catalog.bambuPrinter.totalLayerCount: .preview(
                catalog.bambuPrinter.totalLayerCount,
                state: "191",
                name: "Bambu Total Layers"
            ),
            catalog.bambuPrinter.nozzleTemperature: .preview(
                catalog.bambuPrinter.nozzleTemperature,
                state: "220",
                name: "Bambu Nozzle Temperature"
            ),
            catalog.bambuPrinter.nozzleTargetTemperature: .preview(
                catalog.bambuPrinter.nozzleTargetTemperature,
                state: "220",
                name: "Bambu Nozzle Target Temperature"
            ),
            catalog.bambuPrinter.bedTemperature: .preview(
                catalog.bambuPrinter.bedTemperature,
                state: "55",
                name: "Bambu Bed Temperature"
            ),
            catalog.bambuPrinter.bedTargetTemperature: .preview(
                catalog.bambuPrinter.bedTargetTemperature,
                state: "55",
                name: "Bambu Bed Target Temperature"
            ),
            catalog.bambuPrinter.activeTray: .preview(
                catalog.bambuPrinter.activeTray,
                state: "Bambu PLA Basic",
                name: "Bambu Active Tray"
            ),
            catalog.bambuPrinter.chamberLight: .preview(
                catalog.bambuPrinter.chamberLight,
                state: "on",
                name: "Bambu Chamber Light"
            ),
            catalog.bambuPrinter.printCoolingFan: .preview(
                catalog.bambuPrinter.printCoolingFan,
                state: "on",
                name: "Bambu Print Cooling Fan"
            ),
            catalog.bambuPrinter.coverImage: .preview(
                catalog.bambuPrinter.coverImage,
                state: ISO8601DateFormatter().string(from: Date()),
                name: "Bambu Cover Image"
            ),
            catalog.bambuPrinter.amsTray1: .preview(
                catalog.bambuPrinter.amsTray1,
                state: "Empty",
                name: "AMS Tray 1"
            ),
            catalog.bambuPrinter.amsTray2: .preview(
                catalog.bambuPrinter.amsTray2,
                state: "Bambu PLA Basic",
                name: "AMS Tray 2"
            ),
            catalog.bambuPrinter.amsTray3: .preview(
                catalog.bambuPrinter.amsTray3,
                state: "Bambu PLA Basic",
                name: "AMS Tray 3"
            ),
            catalog.bambuPrinter.amsTray4: .preview(
                catalog.bambuPrinter.amsTray4,
                state: "Empty",
                name: "AMS Tray 4"
            ),
            catalog.miaTemperature: .preview(
                catalog.miaTemperature,
                state: "23.7",
                name: "Mia's Room Temperature"
            ),
            catalog.miaHumidity: .preview(
                catalog.miaHumidity,
                state: "49",
                name: "Mia's Room Humidity"
            ),
            catalog.miaLEDs: .preview(
                catalog.miaLEDs,
                state: "on",
                name: "Mia's LEDs",
                attributes: [
                    "brightness": .number(204),
                    "rgb_color": .array([.number(183), .number(110), .number(255)]),
                    "color_mode": .string("rgb"),
                    "supported_color_modes": .array([.string("rgb"), .string("white")]),
                    "effect_list": .array(
                        ["colorloop", "purple_fade", "rb_cross_fade", "white_strobe"].map(JSONValue.string)
                    )
                ]
            ),
            catalog.bambuPrinter.filamentBoxDoor: .preview(
                catalog.bambuPrinter.filamentBoxDoor,
                state: "off",
                name: "Filament Box Door"
            ),
            catalog.bambuPrinter.filamentBoxHumidity: .preview(
                catalog.bambuPrinter.filamentBoxHumidity,
                state: "32",
                name: "Filament Box Humidity"
            ),
            catalog.bambuPrinter.filamentBoxTemperature: .preview(
                catalog.bambuPrinter.filamentBoxTemperature,
                state: "26",
                name: "Filament Box Temperature"
            ),
            catalog.bambuPrinter.filamentBoxLight: .preview(
                catalog.bambuPrinter.filamentBoxLight,
                state: "off",
                name: "Filament Box Lights",
                attributes: [
                    "supported_color_modes": .array([.string("rgb")]),
                    "effect_list": .array(["Solid", "Breathe", "Rainbow", "Aurora"].map(JSONValue.string))
                ]
            ),
            catalog.miaAC: .preview(
                catalog.miaAC,
                state: "cool",
                name: "Mia's AC",
                attributes: [
                    "temperature": .number(21),
                    "current_temperature": .number(23.7),
                    "hvac_modes": .array([.string("off"), .string("cool"), .string("heat"), .string("fan_only")]),
                    "fan_mode": .string("auto"),
                    "fan_modes": .array([.string("auto"), .string("low"), .string("medium"), .string("high")])
                ]
            ),
            catalog.miaTV: .preview(
                catalog.miaTV,
                state: "off",
                name: "Mia's TV",
                attributes: ["volume_level": .number(0.16)]
            ),
            catalog.masterBedroomAC: .preview(
                catalog.masterBedroomAC,
                state: "off",
                name: "Master Bedroom AC",
                attributes: [
                    "temperature": .number(21),
                    "hvac_modes": .array([.string("off"), .string("cool"), .string("heat"), .string("fan_only")]),
                    "fan_mode": .string("auto"),
                    "fan_modes": .array([.string("auto"), .string("low"), .string("medium"), .string("high")])
                ]
            ),
            catalog.masterBedroomTV: .preview(
                catalog.masterBedroomTV,
                state: "off",
                name: "Master Bedroom TV",
                attributes: ["volume_level": .number(0.18)]
            ),
            catalog.bedroomBalconyDoorACProtection: .preview(
                catalog.bedroomBalconyDoorACProtection,
                state: "on",
                name: "Bedroom Balcony Door AC Protection"
            ),
            catalog.bedroomLightsOffWithoutPresence: .preview(
                catalog.bedroomLightsOffWithoutPresence,
                state: "on",
                name: "Bedroom Lights Off Without Presence"
            ),
            catalog.bedroomPresenceACPauseRestore: .preview(
                catalog.bedroomPresenceACPauseRestore,
                state: "on",
                name: "Bedroom Presence AC Pause and Restore"
            ),
            catalog.bedroomPresenceLighting: .preview(
                catalog.bedroomPresenceLighting,
                state: "on",
                name: "Bedroom Presence Lighting"
            ),
            catalog.laundryFanTemperatureControl: .preview(
                catalog.laundryFanTemperatureControl,
                state: "on",
                name: "Laundry Room Fan Temperature Control"
            ),
            catalog.livingRoomACSunriseCool: .preview(
                catalog.livingRoomACSunriseCool,
                state: "on",
                name: "Living Room AC Sunrise Cool"
            ),
            catalog.vacuumCleaningMode: .preview(
                catalog.vacuumCleaningMode,
                state: "Vacuum and mop",
                name: "Cleaning Mode",
                attributes: [
                    "options": .array([.string("Vacuum"), .string("Mop"), .string("Vacuum and mop")])
                ]
            ),
            catalog.vacuumSuction: .preview(
                catalog.vacuumSuction,
                state: "Standard",
                name: "Suction",
                attributes: [
                    "options": .array([.string("Silent"), .string("Standard"), .string("Strong"), .string("Turbo")])
                ]
            ),
            catalog.vacuumPasses: .preview(
                catalog.vacuumPasses,
                state: "1",
                name: "Cleaning Passes",
                attributes: ["options": .array([.string("1"), .string("2")])]
            ),
            catalog.vacuumRoute: .preview(
                catalog.vacuumRoute,
                state: "Standard",
                name: "Route",
                attributes: ["options": .array([.string("Standard"), .string("Deep")])]
            ),
            catalog.vacuumMopWater: .preview(
                catalog.vacuumMopWater,
                state: "Medium",
                name: "Mop Water",
                attributes: [
                    "options": .array([.string("Low"), .string("Medium"), .string("High")])
                ]
            ),
            catalog.vacuumObstacleAvoidance: .preview(
                catalog.vacuumObstacleAvoidance,
                state: "Standard",
                name: "Obstacle Avoidance",
                attributes: [
                    "options": .array([.string("Standard"), .string("Sensitive")])
                ]
            ),
            OrbitPreparedEntities.alexPerson: .preview(
                OrbitPreparedEntities.alexPerson,
                state: "home",
                name: "Alex"
            ),
            OrbitPreparedEntities.noraPerson: .preview(
                OrbitPreparedEntities.noraPerson,
                state: "home",
                name: "Nora"
            ),
            OrbitPreparedEntities.noraLastArrival: .preview(
                OrbitPreparedEntities.noraLastArrival,
                state: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-2.2 * 3_600)),
                name: "Nora Last Arrival"
            ),
            OrbitPreparedEntities.noraLastDeparture: .preview(
                OrbitPreparedEntities.noraLastDeparture,
                state: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-9.4 * 3_600)),
                name: "Nora Last Departure"
            ),
            OrbitPreparedEntities.miaHomeConfirmed: .preview(
                OrbitPreparedEntities.miaHomeConfirmed,
                state: "on",
                name: "Mia Home Confirmed"
            ),
            OrbitPreparedEntities.miaLastArrival: .preview(
                OrbitPreparedEntities.miaLastArrival,
                state: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-45 * 60)),
                name: "Mia Last Arrival"
            ),
            OrbitPreparedEntities.miaLastDeparture: .preview(
                OrbitPreparedEntities.miaLastDeparture,
                state: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-8.1 * 3_600)),
                name: "Mia Last Departure"
            ),
            OrbitPreparedEntities.theoHomeConfirmed: .preview(
                OrbitPreparedEntities.theoHomeConfirmed,
                state: "on",
                name: "Theo Home Confirmed"
            ),
            OrbitPreparedEntities.theoLastArrival: .preview(
                OrbitPreparedEntities.theoLastArrival,
                state: "unknown",
                name: "Theo Last Arrival"
            ),
            OrbitPreparedEntities.theoLastDeparture: .preview(
                OrbitPreparedEntities.theoLastDeparture,
                state: "unknown",
                name: "Theo Last Departure"
            ),
            OrbitPreparedEntities.vacuumSessionsThisWeek: .preview(
                OrbitPreparedEntities.vacuumSessionsThisWeek,
                state: "4",
                name: "Vacuum Completed Sessions This Week"
            ),
            OrbitPreparedEntities.vacuumSecondsThisWeek: .preview(
                OrbitPreparedEntities.vacuumSecondsThisWeek,
                state: "11240",
                name: "Vacuum Cleaning Seconds This Week"
            ),
            OrbitPreparedEntities.alexHubOnline: .preview(OrbitPreparedEntities.alexHubOnline, state: "on", name: "Alex Bedroom Hub Online"),
            OrbitPreparedEntities.sofaHubOnline: .preview(OrbitPreparedEntities.sofaHubOnline, state: "on", name: "Sofa Hub Online"),
            OrbitPreparedEntities.miaHubOnline: .preview(OrbitPreparedEntities.miaHubOnline, state: "on", name: "Mia Bedroom Hub Online"),
            OrbitPreparedEntities.masterHubOnline: .preview(OrbitPreparedEntities.masterHubOnline, state: "on", name: "Master Bedroom Hub Online"),
            OrbitPreparedEntities.livingHubOnline: .preview(OrbitPreparedEntities.livingHubOnline, state: "on", name: "Living Room IR Hub Online")
        ]

        for (index, device) in EnergyDeviceDefinition.all.enumerated() {
            states[device.activeEntityID] = .preview(
                device.activeEntityID,
                state: index.isMultiple(of: 3) ? "on" : "off",
                name: "\(device.name) Active"
            )
            let today = index.isMultiple(of: 3) ? 2.15 : Double(index % 4) * 0.32
            let week = today + Double(index + 1) * 0.84
            let month = week + Double(index + 2) * 1.55
            states[device.runtimeEntity(for: .today)] = .preview(
                device.runtimeEntity(for: .today),
                state: String(format: "%.2f", today),
                name: "\(device.name) Runtime Today",
                attributes: ["unit_of_measurement": .string("h")]
            )
            states[device.runtimeEntity(for: .thisWeek)] = .preview(
                device.runtimeEntity(for: .thisWeek),
                state: String(format: "%.2f", week),
                name: "\(device.name) Runtime This Week",
                attributes: ["unit_of_measurement": .string("h")]
            )
            states[device.runtimeEntity(for: .thisMonth)] = .preview(
                device.runtimeEntity(for: .thisMonth),
                state: String(format: "%.2f", month),
                name: "\(device.name) Runtime This Month",
                attributes: ["unit_of_measurement": .string("h")]
            )
        }
        lastUpdated = Date()
    }

    private func activityStatus(for vacuumState: String) -> S40ProActivityStatus {
        switch vacuumState.lowercased() {
        case "paused": .paused
        case "returning", "returning_home": .returning
        default: .cleaning
        }
    }

    private func vacuumActivitySnapshot(
        scope: String? = nil,
        status: S40ProActivityStatus? = nil
    ) -> S40ProActivitySnapshot {
        S40ProActivitySnapshot(
            scope: scope ?? S40ProActivityController.activeScope ?? "Cleaning",
            status: status ?? activityStatus(for: vacuumState),
            elapsedSeconds: vacuumCleaningTimeSeconds ?? 0,
            areaSquareMeters: vacuumCleaningAreaSquareMeters ?? 0,
            batteryPercent: vacuumBattery ?? 0,
            progressPercent: vacuumCleaningProgress
        )
    }

    private func synchronizeVacuumActivityIfNeeded(changedEntityIDs: Set<String>) {
        let relevantIDs: Set<String> = [
            catalog.vacuum,
            catalog.vacuumBattery,
            catalog.vacuumCleaningArea,
            catalog.vacuumCleaningTime,
            catalog.vacuumCleaningProgress
        ]
        guard !changedEntityIDs.isDisjoint(with: relevantIDs), !isDemoMode else { return }

        vacuumActivitySyncTask?.cancel()
        vacuumActivitySyncTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let self else { return }
            await self.synchronizeVacuumLiveActivity()
        }
    }

    private func synchronizeVacuumLiveActivity() async {
        let currentState = vacuumState.lowercased()
        let hasActivity = S40ProActivityController.hasActiveActivity
        let snapshot = vacuumActivitySnapshot()

        if currentState == "cleaning" {
            if hasActivity {
                await S40ProActivityController.update(with: snapshot)
            } else {
                await S40ProActivityController.start(with: snapshot)
            }
            return
        }

        if ["paused", "returning", "returning_home"].contains(currentState), hasActivity {
            await S40ProActivityController.update(with: snapshot)
            return
        }

        guard ["docked", "idle", "off"].contains(currentState), hasActivity else {
            return
        }

        if S40ProActivityController.activeStatus == .cleaning,
           let requestedAt = S40ProActivityController.activeRequestedAt,
           Date().timeIntervalSince(requestedAt) <= 12 {
            return
        }

        await S40ProActivityController.finish(with: snapshot)
    }

    private func bambuPrinterActivityStatus(
        for printerState: String
    ) -> BambuPrinterActivityStatus {
        switch printerState.lowercased() {
        case "pause", "paused": .paused
        case "failed", "error", "cancelled", "canceled", "stopped": .failed
        case "finish", "finished", "complete", "completed", "idle", "ready": .complete
        default: .printing
        }
    }

    private func bambuPrinterActivitySnapshot() -> BambuPrinterActivitySnapshot {
        BambuPrinterActivitySnapshot(
            taskName: bambuPrinterTaskName,
            stage: bambuPrinterStage,
            status: bambuPrinterActivityStatus(for: bambuPrinterState),
            progressPercent: bambuPrinterProgress ?? 0,
            estimatedCompletion: bambuPrinterEstimatedCompletion,
            currentLayer: bambuPrinterCurrentLayer ?? 0,
            totalLayers: bambuPrinterTotalLayers ?? 0
        )
    }

    private func synchronizeBambuPrinterActivityIfNeeded(
        changedEntityIDs: Set<String>
    ) {
        let relevantIDs = Set([
            catalog.bambuPrinter.printStatus,
            catalog.bambuPrinter.printProgress,
            catalog.bambuPrinter.taskName,
            catalog.bambuPrinter.currentStage,
            catalog.bambuPrinter.remainingTime,
            catalog.bambuPrinter.currentLayer,
            catalog.bambuPrinter.totalLayerCount
        ])
        guard !changedEntityIDs.isDisjoint(with: relevantIDs), !isDemoMode else { return }

        bambuPrinterActivitySyncTask?.cancel()
        bambuPrinterActivitySyncTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let self else { return }
            await self.synchronizeBambuPrinterLiveActivity()
        }
    }

    private func synchronizeBambuPrinterLiveActivity() async {
        let currentState = bambuPrinterState
        let hasActivity = BambuPrinterActivityController.hasActiveActivity
        let snapshot = bambuPrinterActivitySnapshot()

        guard selectedProfile == .alex else {
            if hasActivity {
                await BambuPrinterActivityController.dismissAll()
            }
            return
        }

        if ["running", "printing"].contains(currentState) {
            if hasActivity {
                await BambuPrinterActivityController.update(with: snapshot)
            } else {
                await BambuPrinterActivityController.start(with: snapshot)
            }
            return
        }

        if ["pause", "paused"].contains(currentState) {
            if hasActivity {
                await BambuPrinterActivityController.update(with: snapshot)
            } else {
                await BambuPrinterActivityController.start(with: snapshot)
            }
            return
        }

        let completedStates: Set<String> = [
            "finish", "finished", "complete", "completed", "idle", "ready"
        ]
        let failedStates: Set<String> = [
            "failed", "error", "cancelled", "canceled", "stopped"
        ]
        guard hasActivity,
              completedStates.contains(currentState) || failedStates.contains(currentState) else {
            return
        }

        if BambuPrinterActivityController.activeStatus == .printing,
           let startedAt = BambuPrinterActivityController.activeStartedAt,
           Date().timeIntervalSince(startedAt) <= 12 {
            return
        }

        await BambuPrinterActivityController.finish(
            with: snapshot,
            status: failedStates.contains(currentState) ? .failed : .complete
        )
    }
}

enum SceneKind: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case sleepCool
    case sleepWarm
    case allOff
    case cleanBedroom
    case cleanLivingRoom
    case dockVacuum
    case masterAllOff
    case momGoodNight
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
        case .allOff: "All Off"
        case .cleanBedroom: UIDevice.current.userInterfaceIdiom == .pad ? "Clean Alex's Room" : "Clean Bedroom"
        case .cleanLivingRoom: "Clean Living Room"
        case .dockVacuum: "Return to Dock"
        case .masterAllOff: "Master All Off"
        case .momGoodNight: UIDevice.current.userInterfaceIdiom == .pad ? "Nora Good Night" : "Good Night"
        case .wholeHomeAllOff: "Home All Off"
        case .miaCool: "Cool My Room"
        case .miaAllOff: "Room All Off"
        case .cleanMiaBedroom: UIDevice.current.userInterfaceIdiom == .pad ? "Clean Mia's Room" : "Clean My Room"
        case .miaGoodNight: UIDevice.current.userInterfaceIdiom == .pad ? "Mia Good Night" : "Good Night"
        }
    }

    var subtitle: String {
        switch self {
        case .sleepCool: "20° · Turbo"
        case .sleepWarm: "21° · Cozy"
        case .allOff: "Bedroom"
        case .cleanBedroom: "Alex's room"
        case .cleanLivingRoom: "Living room"
        case .dockVacuum: "S40 Pro"
        case .masterAllOff: "AC · TV"
        case .momGoodNight: "Personal routine"
        case .wholeHomeAllOff: "Known devices"
        case .miaCool: "Keep current target"
        case .miaAllOff: "AC · TV"
        case .cleanMiaBedroom: "Room 4"
        case .miaGoodNight: "Personal routine"
        }
    }

    var symbol: String {
        switch self {
        case .sleepCool: "moon.stars.fill"
        case .sleepWarm: "moon.haze.fill"
        case .allOff: "power"
        case .cleanBedroom: "sparkles"
        case .cleanLivingRoom: "sofa.fill"
        case .dockVacuum: "house.fill"
        case .masterAllOff: "power.circle.fill"
        case .momGoodNight: "moon.stars.fill"
        case .wholeHomeAllOff: "house.slash.fill"
        case .miaCool: "snowflake"
        case .miaAllOff: "power"
        case .cleanMiaBedroom: "sparkles"
        case .miaGoodNight: "moon.stars.fill"
        }
    }

    static func quickScenes(for profile: HouseholdProfile) -> [SceneKind] {
        switch profile {
        case .nora:
            [.cleanLivingRoom, .dockVacuum, .masterAllOff, .momGoodNight]
        case .alex:
            [.sleepCool, .sleepWarm, .allOff, .cleanBedroom]
        case .mia:
            [.miaCool, .miaAllOff, .cleanMiaBedroom, .miaGoodNight]
        case .theo:
            [.masterAllOff, .cleanLivingRoom, .dockVacuum, .wholeHomeAllOff]
        }
    }

    static var wholeHomeScenes: [SceneKind] {
        [.wholeHomeAllOff, .cleanLivingRoom]
    }
}

// MARK: - Automations, monthly energy and timed routines

extension HomeStore {
    // MARK: Automations

    /// Loads every automation in HA so the Automations screen reflects what
    /// is actually configured there now, not a list baked into the app.
    func loadHomeAutomations() async throws {
        if isDemoMode {
            homeAutomations = states.values
                .filter { $0.entityID.hasPrefix("automation.") }
                .sorted { $0.friendlyName < $1.friendlyName }
            return
        }
        let api = try makeAPI()
        let all = try await api.fetchStates()
        homeAutomations = all
            .filter { $0.entityID.hasPrefix("automation.") }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
    }

    func automationState(_ entityID: String) -> HAEntityState? {
        homeAutomations.first { $0.entityID == entityID } ?? state(for: entityID)
    }

    func setHomeAutomationEnabled(_ isEnabled: Bool, entityID: String, friendlyName: String) async {
        if let index = homeAutomations.firstIndex(where: { $0.entityID == entityID }) {
            homeAutomations[index].state = isEnabled ? "on" : "off"
        }
        await setAutomationEnabled(isEnabled, entityID: entityID, friendlyName: friendlyName)
    }

    func setAutomationPromoted(_ promoted: Bool, entityID: String, isCurated: Bool) {
        if promoted {
            demotedAutomationIDs.remove(entityID)
            if !isCurated { promotedAutomationIDs.insert(entityID) }
        } else {
            promotedAutomationIDs.remove(entityID)
            if isCurated { demotedAutomationIDs.insert(entityID) }
        }
    }

    // MARK: Monthly energy

    /// Per-device kWh for each calendar month, newest first, from HA's
    /// long-term statistics (kept indefinitely, unlike the ~10-day state
    /// history). If statistics are unavailable, last month still comes from
    /// the utility meters' `last_period` attribute.
    func fetchMonthlyEnergy(monthsBack: Int = 12) async throws -> [EnergyMonthSummary] {
        let calendar = Calendar.current
        let now = Date()
        guard let currentMonth = calendar.dateInterval(of: .month, for: now)?.start,
              let start = calendar.date(byAdding: .month, value: -monthsBack, to: currentMonth) else {
            return []
        }
        let devices = EnergyDeviceDefinition.all.filter { $0.energyTotalEntity != nil }

        if isDemoMode {
            return (1...3).compactMap { offset -> EnergyMonthSummary? in
                guard let month = calendar.date(byAdding: .month, value: -offset, to: currentMonth) else { return nil }
                var values: [String: Double] = [:]
                for (index, device) in devices.enumerated() {
                    values[device.id] = Double((index + 2) * (5 - offset)) * 3.1
                }
                return EnergyMonthSummary(month: month, deviceKWh: values)
            }
        }

        var byMonth: [Date: [String: Double]] = [:]
        var statisticsError: Error?
        do {
            let entityToDevice = Dictionary(uniqueKeysWithValues: devices.compactMap { device in
                device.energyTotalEntity.map { ($0, device.id) }
            })
            let data = try await socket.requestMonthlyStatistics(
                statisticIDs: Array(entityToDevice.keys).sorted(),
                start: start,
                end: now
            )
            let decoded = try JSONDecoder().decode([String: [HAStatisticPoint]].self, from: data)
            for (entityID, points) in decoded {
                guard let deviceID = entityToDevice[entityID] else { continue }
                for point in points {
                    guard let change = point.change, let startDate = point.startDate,
                          let month = calendar.dateInterval(of: .month, for: startDate)?.start else { continue }
                    byMonth[month, default: [:]][deviceID, default: 0] += max(change, 0)
                }
            }
        } catch {
            statisticsError = error
        }

        // Last month from the utility meters when statistics lack it.
        if let lastMonth = calendar.date(byAdding: .month, value: -1, to: currentMonth) {
            var fallback = byMonth[lastMonth] ?? [:]
            for device in devices where fallback[device.id] == nil {
                guard let entityID = device.energyEntity(for: .thisMonth),
                      let lastPeriod = state(for: entityID)?.numberAttribute("last_period"),
                      lastPeriod > 0 else { continue }
                fallback[device.id] = lastPeriod
            }
            if !fallback.isEmpty { byMonth[lastMonth] = fallback }
        }

        if byMonth.isEmpty, let statisticsError { throw statisticsError }

        return byMonth
            .filter { $0.key < currentMonth }
            .map { EnergyMonthSummary(month: $0.key, deviceKWh: $0.value) }
            .sorted { $0.month > $1.month }
    }

    // MARK: Timed routines

    var routineClimateChoices: [(title: String, entityID: String)] {
        [
            ("Master Bedroom AC", catalog.masterBedroomAC),
            ("Living Room AC", catalog.livingRoomAC),
            ("Sofa AC", catalog.sofaAC),
            ("Alex's AC", catalog.bedroomAC),
            ("Mia's AC", catalog.miaAC)
        ].filter { !$0.1.isEmpty }
    }

    func routineClimateName(_ entityID: String) -> String {
        routineClimateChoices.first { $0.entityID == entityID }?.title
            ?? state(for: entityID)?.friendlyName
            ?? entityID
    }

    func routineHVACModes(_ entityID: String) -> [String] {
        let modes = (state(for: entityID)?.attributes["hvac_modes"]?.stringArrayValue ?? [])
            .filter { $0 != "off" }
        return modes.isEmpty ? ["cool", "heat", "dry", "fan_only", "auto"] : modes
    }

    func routineFanModes(_ entityID: String) -> [String] {
        let modes = climateFanModes(entityID)
        return modes.isEmpty ? ["auto", "low", "medium", "high"] : modes
    }

    func routineTemperatureRange(_ entityID: String) -> ClosedRange<Double> {
        let attributes = state(for: entityID)
        let low = attributes?.numberAttribute("min_temp") ?? 16
        let high = attributes?.numberAttribute("max_temp") ?? 30
        return low < high ? low...high : 16...30
    }

    func routineIsRunning(_ routine: OrbitRoutine) -> Bool {
        guard let end = routineRunEndsAt[routine.id] else { return false }
        return end > Date()
    }

    func saveRoutine(_ routine: OrbitRoutine) {
        if let index = routines.firstIndex(where: { $0.id == routine.id }) {
            routines[index] = routine
        } else {
            routines.insert(routine, at: 0)
        }
    }

    func deleteRoutine(_ routine: OrbitRoutine) async {
        routines.removeAll { $0.id == routine.id }
        routineRunEndsAt[routine.id] = nil
        guard !isDemoMode, let api = try? makeAPI() else { return }
        _ = try? await api.callService(
            domain: "script",
            service: "turn_off",
            data: ["entity_id": .string(routine.scriptEntityID)]
        )
        try? await api.deleteScriptConfig(objectID: routine.scriptObjectID)
    }

    /// Writes the routine to HA as a script and starts it. HA owns the
    /// timing, so the routine continues with the phone locked or offline.
    func startRoutine(_ routine: OrbitRoutine) async {
        guard !routine.steps.isEmpty,
              routine.steps.allSatisfy({ !$0.climateEntityID.isEmpty }) else {
            showMessage("Add at least one step with an AC first", isError: true)
            return
        }
        saveRoutine(routine)
        pendingRoutineIDs.insert(routine.id)
        defer { pendingRoutineIDs.remove(routine.id) }

        let endsAt = Date().addingTimeInterval(Double(routine.totalMinutes) * 60 + 30)

        if isDemoMode {
            try? await Task.sleep(for: .milliseconds(300))
            routineRunEndsAt[routine.id] = endsAt
            showMessage("\(routine.name) started")
            recordOrbitActivity("\(routine.name) started", entityID: nil)
            return
        }

        guard let api = try? makeAPI() else {
            showMessage(HomeCommandError.missingCredentials.localizedDescription, isError: true)
            return
        }

        do {
            try await api.saveScriptConfig(objectID: routine.scriptObjectID, config: routine.scriptConfig)
        } catch HomeCommandError.authenticationFailed {
            showMessage("Home Assistant needs an admin token to create routines", isError: true)
            return
        } catch {
            showMessage("Couldn't save routine: \(error.localizedDescription)", isError: true)
            return
        }

        // HA reloads scripts after saving; give the new entity a moment to
        // register before starting it.
        var started = false
        var lastError: Error?
        for attempt in 0..<4 {
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(800)) }
            do {
                _ = try await api.callService(
                    domain: "script",
                    service: "turn_on",
                    data: ["entity_id": .string(routine.scriptEntityID)]
                )
                started = true
                break
            } catch {
                lastError = error
            }
        }

        if started {
            routineRunEndsAt[routine.id] = endsAt
            let message = routine.totalMinutes > 0
                ? "\(routine.name) started · finishes around \(endsAt.formatted(date: .omitted, time: .shortened))"
                : "\(routine.name) ran"
            showMessage(message)
            recordOrbitActivity("\(routine.name) started", entityID: nil)
        } else {
            showMessage("Couldn't start routine: \(lastError?.localizedDescription ?? "unknown error")", isError: true)
        }
    }

    func stopRoutine(_ routine: OrbitRoutine) async {
        routineRunEndsAt[routine.id] = nil
        if isDemoMode {
            showMessage("\(routine.name) stopped")
            return
        }
        await execute(
            domain: "script",
            service: "turn_off",
            data: ["entity_id": .string(routine.scriptEntityID)],
            successMessage: "\(routine.name) stopped"
        )
    }

    fileprivate func persistRoutines() {
        if let data = try? JSONEncoder().encode(routines) {
            defaults.set(data, forKey: "orbit.routines")
        }
    }

    fileprivate func persistRoutineRuns() {
        if let data = try? JSONEncoder().encode(routineRunEndsAt) {
            defaults.set(data, forKey: "orbit.routineRuns")
        }
    }
}

/// One row of `recorder/statistics_during_period`. `start` is epoch
/// milliseconds on current HA and an ISO string on older releases.
private struct HAStatisticPoint: Decodable {
    let start: JSONValue?
    let change: Double?

    var startDate: Date? {
        switch start {
        case .number(let milliseconds): Date(timeIntervalSince1970: milliseconds / 1_000)
        case .string(let text): OrbitDateParser.date(from: text)
        default: nil
        }
    }
}
