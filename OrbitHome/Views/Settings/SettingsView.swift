import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    var isPresentedAsSheet = false

    @State private var baseURLDraft = ""
    @State private var tokenDraft = ""
    @State private var isConnecting = false
    @State private var connectionError: String?
    @State private var showReplaceConnection = false
    @State private var showDisconnectConfirmation = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                ScrollView {
                    VStack(spacing: 24) {
                        HouseholdProfileCard()

                        OrbitDesignPicker()

                        SettingsFeaturesCard()

                        ConnectionSettingsCard(
                            baseURLDraft: $baseURLDraft,
                            tokenDraft: $tokenDraft,
                            isConnecting: isConnecting,
                            connectionError: connectionError,
                            showFields: !store.hasSavedCredentials || showReplaceConnection,
                            connectAction: connect,
                            replaceAction: {
                                if showReplaceConnection {
                                    baseURLDraft = store.savedBaseURL
                                    tokenDraft = ""
                                }
                                showReplaceConnection.toggle()
                            },
                            disconnectAction: { showDisconnectConfirmation = true }
                        )

                        MiaPersonMappingCard()
                        TheoPersonMappingCard()

                        EntityMappingsCard()

                        SecurityCard()

                        VStack(spacing: 5) {
                            Text(isPad ? "Orbit Home 0.4.1 · iPad Kiosk Build" : "Orbit Home 0.4.1 · Performance Build")
                                .font(.caption.weight(.semibold))
                            Text(isPad ? "iPad · iPadOS 17.7.5 · Home Assistant" : "iPhone · iOS 26 · Home Assistant")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.bottom, 20)
                    }
                    .frame(maxWidth: isPad ? 980 : .infinity)
                    .padding(.horizontal, isPad ? 28 : 20)
                    .padding(.top, isPad ? 18 : 12)
                    .padding(.bottom, isPad ? 54 : 110)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isPresentedAsSheet {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                            .orbitToolbarButtonStyle()
                    }
                }
            }
            .confirmationDialog(
                "Disconnect Home Assistant?",
                isPresented: $showDisconnectConfirmation,
                titleVisibility: .visible
            ) {
                Button("Disconnect and Use Demo", role: .destructive) {
                    store.disconnectAndUseDemo()
                    baseURLDraft = store.savedBaseURL
                    tokenDraft = ""
                    showReplaceConnection = false
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("The token will be removed. Your Home Assistant address stays saved for the next build.")
            }
        }
        .onAppear {
            if baseURLDraft.isEmpty {
                baseURLDraft = store.savedBaseURL
            }
        }
    }

    private func connect() {
        connectionError = nil
        isConnecting = true

        Task {
            do {
                try await store.saveConnection(baseURL: baseURLDraft, token: tokenDraft)
                tokenDraft = ""
                showReplaceConnection = false
                OrbitHaptics.success()
            } catch {
                connectionError = error.localizedDescription
            }
            isConnecting = false
        }
    }
}

private struct HouseholdProfileCard: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Household Profile")
                        .font(.title3.weight(.bold))
                    Text(isPad ? "Personalizes insights and scene ordering" : "Personalizes Home · optional device lock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "person.3.fill")
                    .foregroundStyle(Color.orbitPurple)
            }

            VStack(spacing: 10) {
                ForEach(HouseholdProfile.allCases) { profile in
                    Button {
                        OrbitHaptics.selection()
                        withAnimation(
                            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad)
                        ) {
                            store.beginProfileSelection(profile)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: profile.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(store.selectedProfile == profile ? Color.white : Color.orbitPurple)
                                .frame(width: 39, height: 39)
                                .background(
                                    store.selectedProfile == profile
                                        ? Color.orbitPurple
                                        : Color.orbitPurple.opacity(0.12),
                                    in: Circle()
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text(profile.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Image(systemName: store.selectedProfile == profile ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(
                                    store.selectedProfile == profile
                                        ? Color.orbitTeal
                                        : Color.secondary
                                )
                        }
                        .padding(12)
                        .background(
                            store.selectedProfile == profile
                                ? Color.orbitPurple.opacity(0.11)
                                : Color.white.opacity(0.03),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                    }
                    .buttonStyle(OrbitPressStyle())
                }
            }

            Text(
                isPad
                    ? "The kiosk Home page always stays household-wide. Profiles only tailor personal insights and the order of scenes elsewhere."
                    : "Every profile can still open every room, device, scene, and setting in the house."
            )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(19)
        .orbitGlass(cornerRadius: 28, tint: .orbitPurple)
    }
}

private struct SettingsFeaturesCard: View {
    @EnvironmentObject private var store: HomeStore
    @State private var showTrackers = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Orbit Features")
                        .font(.title3.weight(.bold))
                    Text("Insights, personalization and security")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .foregroundStyle(Color.orbitIndigo)
            }

            VStack(spacing: 2) {
                NavigationLink {
                    EnergyDashboardView(store: store)
                } label: {
                    SettingsFeatureRow(
                        title: "Energy",
                        subtitle: "Runtime, estimated kWh and cost",
                        symbol: "bolt.fill",
                        tint: .orbitGold
                    )
                }

                NavigationLink {
                    ActivityView(store: store, wrapsInNavigationStack: false)
                        .equatable()
                } label: {
                    SettingsFeatureRow(
                        title: "Activity",
                        subtitle: "Filter Home Assistant's timeline",
                        symbol: "clock.arrow.circlepath",
                        tint: .orbitPurple
                    )
                }

                NavigationLink {
                    DeviceHealthView()
                } label: {
                    SettingsFeatureRow(
                        title: "Device Health",
                        subtitle: "Hub status, incidents and reliability",
                        symbol: "waveform.path.ecg",
                        tint: .orbitTeal
                    )
                }

                // Alex's trackers live on his iPhone Home; the kiosk has no
                // tracker banner, so reach the same sheet from Settings.
                if isPad, !store.alexTrackers.isEmpty {
                    Button {
                        OrbitHaptics.tap()
                        showTrackers = true
                    } label: {
                        SettingsFeatureRow(
                            title: "Trackers",
                            subtitle: "Alex's Find My trackers · nearest room and map",
                            symbol: "location.north.circle.fill",
                            tint: .orbitTeal
                        )
                    }
                    .buttonStyle(.plain)
                }

                NavigationLink {
                    AutomationSettingsView()
                } label: {
                    SettingsFeatureRow(
                        title: "Automations",
                        subtitle: "Explain, enable and disable Home Assistant routines",
                        symbol: "bolt.badge.automatic.fill",
                        tint: .orbitGold
                    )
                }

                NavigationLink {
                    EditHomePageView()
                } label: {
                    SettingsFeatureRow(
                        title: "Edit Home Page",
                        subtitle: "Reorder, remove and add cards",
                        symbol: "square.grid.2x2.fill",
                        tint: .orbitIndigo
                    )
                }

                NavigationLink {
                    ThemePickerView()
                } label: {
                    SettingsFeatureRow(
                        title: "Themes",
                        subtitle: "Orbit, Eclipse, Aurora and Daylight",
                        symbol: "paintpalette.fill",
                        tint: .orbitTeal
                    )
                }

                NavigationLink {
                    ProfileLockSettingsView()
                } label: {
                    SettingsFeatureRow(
                        title: "Profile Locks",
                        subtitle: "Keychain passwords and optional Face ID",
                        symbol: "lock.shield.fill",
                        tint: .orbitPurple
                    )
                }
            }
        }
        .padding(19)
        .orbitGlass(cornerRadius: 28, tint: .orbitIndigo)
        .sheet(isPresented: $showTrackers) {
            TrackersSheet()
        }
    }
}

private struct SettingsFeatureRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 39, height: 39)
                .background(tint.opacity(0.19), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }
}

struct AutomationSettingsView: View {
    @EnvironmentObject private var store: HomeStore
    @State private var pendingEntityIDs: Set<String> = []
    @State private var isLoading = false
    @State private var hasLoaded = false
    @State private var loadError: String?
    @State private var showsSecondary = false

    /// Hand-written explanations for the routines that matter most day to
    /// day, ordered by how much they affect the household.
    private var curated: [OrbitAutomationSetting] {
        [
            .init(
                entityID: store.catalog.homeLastPersonLeft,
                title: "Home Empty — Everything Off",
                summary: "Runs Away Shutdown once everyone has been gone for three minutes.",
                explanation: "When the home has been empty for three minutes, it runs the Away Shutdown script: the Sofa, Mia's, Master and bedroom ACs, every TV, and the bedroom and Mia's lights turn off. The living-room AC and the laundry fan are deliberately left alone.",
                symbol: "house.and.flag.fill",
                tint: .orbitPurple
            ),
            .init(
                entityID: store.catalog.bedroomBalconyDoorACProtection,
                title: "Balcony Door AC Protection",
                summary: "Protects the bedroom AC while the balcony door is open.",
                explanation: "After the door has been open for 10 seconds with the AC running, it pauses the AC and remembers why. When the door closes, it turns the AC back on only if the room is still above 25°C.",
                symbol: "door.left.hand.open",
                tint: .orbitTeal
            ),
            .init(
                entityID: store.catalog.bedroomPresenceACPauseRestore,
                title: "Presence AC Pause & Restore",
                summary: "Pauses bedroom cooling when the room is left empty.",
                explanation: "Between 2:00 PM and 10:00 PM, one minute without presence turns the bedroom AC off. It restores the AC only if this automation was the routine that paused it.",
                symbol: "person.fill.xmark",
                tint: .orbitIndigo
            ),
            .init(
                entityID: store.catalog.livingRoomACSunriseCool,
                title: "Living Room Sunrise Cooling",
                summary: "Starts the living-room AC's morning cooling routine at sunrise.",
                explanation: "It checks whether the AC is online, notifies Alex if it is unavailable, waits for it to return, runs Cool at 18°C with high fan, and confirms completion.",
                symbol: "sunrise.fill",
                tint: .orbitGold
            ),
            .init(
                entityID: store.catalog.bedroomPresenceLighting,
                title: "Presence Lighting",
                summary: "Turns on the lamps and backboard LEDs when someone enters a dark room.",
                explanation: "It reacts to presence when illuminance is below 10 lux and only during its allowed window, currently 2:30 PM to 9:40 PM.",
                symbol: "person.fill.viewfinder",
                tint: .orbitPurple
            ),
            .init(
                entityID: store.catalog.bedroomLightsOffWithoutPresence,
                title: "Lights Off Without Presence",
                summary: "Avoids leaving Alex's bedroom lights on in an empty room.",
                explanation: "When presence clears, it turns off the bedroom lights that were on. When someone returns, it restores exactly those previous light states.",
                symbol: "lightbulb.slash.fill",
                tint: .orbitGold
            ),
            .init(
                entityID: store.catalog.laundryFanTemperatureControl,
                title: "Laundry Fan Temperature Control",
                summary: "Ventilates the laundry room automatically when it gets hot.",
                explanation: "Its current Home Assistant triggers turn the fan on above 27.4°C and off below 25.1°C, while leaving manual fan control available between those temperatures.",
                symbol: "fan.fill",
                tint: .orbitTeal
            )
        ]
    }

    /// HA's live automation IDs; before the first load, fall back to the
    /// tracked curated states so the screen is never empty.
    private var liveIDs: Set<String>? {
        hasLoaded ? Set(store.homeAutomations.map(\.entityID)) : nil
    }

    /// Everything else in HA, most recently triggered first. Each date is
    /// parsed once, not on every comparison; call this once per body.
    private func makeSecondary(curatedIDs: Set<String>) -> [HAEntityState] {
        store.homeAutomations
            .filter { automation in
                let id = automation.entityID
                if curatedIDs.contains(id) { return store.demotedAutomationIDs.contains(id) }
                return !store.promotedAutomationIDs.contains(id)
            }
            .map { ($0, OrbitDateParser.date(from: $0.attribute("last_triggered")) ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    var body: some View {
        let curated = self.curated
        let curatedIDs = Set(curated.map(\.entityID))
        let secondary = makeSecondary(curatedIDs: curatedIDs)
        let liveIDs = self.liveIDs
        let mainCurated = curated.filter { automation in
            !store.demotedAutomationIDs.contains(automation.entityID)
                && (liveIDs?.contains(automation.entityID) ?? true)
        }
        let mainPromoted = store.homeAutomations
            .filter { store.promotedAutomationIDs.contains($0.entityID) && !curatedIDs.contains($0.entityID) }

        return ZStack {
            AmbientBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Home Assistant Automations")
                            .font(.largeTitle.weight(.bold))
                        Text("Your current Home Assistant automations. The main ones are explained; everything else is under Secondary. Long-press any automation to move it between the two. Disabling one stops future triggers; it does not undo actions that already ran.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let loadError {
                        Label(loadError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.orbitGold)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    ForEach(mainCurated) { automation in
                        AutomationSettingCard(
                            automation: automation,
                            isAvailable: isAvailable(automation.entityID),
                            isEnabled: isEnabled(automation.entityID),
                            isPending: pendingEntityIDs.contains(automation.entityID),
                            setEnabled: { setEnabled($0, entityID: automation.entityID, name: automation.title) }
                        )
                        .contextMenu {
                            Button("Move to Secondary", systemImage: "arrow.down.to.line") {
                                store.setAutomationPromoted(false, entityID: automation.entityID, isCurated: true)
                            }
                        }
                    }

                    ForEach(mainPromoted, id: \.entityID) { automation in
                        AutomationSettingCard(
                            automation: generic(automation),
                            isAvailable: isAvailable(automation.entityID),
                            isEnabled: isEnabled(automation.entityID),
                            isPending: pendingEntityIDs.contains(automation.entityID),
                            setEnabled: { setEnabled($0, entityID: automation.entityID, name: automation.friendlyName) }
                        )
                        .contextMenu {
                            Button("Move to Secondary", systemImage: "arrow.down.to.line") {
                                store.setAutomationPromoted(false, entityID: automation.entityID, isCurated: false)
                            }
                        }
                    }

                    if isLoading && !hasLoaded {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Loading automations from Home Assistant…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    } else if !secondary.isEmpty {
                        secondaryBanner(secondary, curatedIDs: curatedIDs)
                    }
                }
                .frame(maxWidth: 820, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 54)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .refreshable { await load() }
        }
        .navigationTitle("Automations")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func secondaryBanner(_ secondary: [HAEntityState], curatedIDs: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                OrbitHaptics.selection()
                withAnimation(.snappy(duration: 0.28)) { showsSecondary.toggle() }
            } label: {
                HStack(spacing: 13) {
                    Image(systemName: "square.stack.3d.down.right.fill")
                        .font(.headline)
                        .foregroundStyle(Color.secondary)
                        .frame(width: 43, height: 43)
                        .background(Color.white.opacity(0.07), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Secondary")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("\(secondary.count) more automation\(secondary.count == 1 ? "" : "s") · \(secondary.filter { $0.state == "on" }.count) enabled")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showsSecondary ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showsSecondary {
                VStack(spacing: 0) {
                    ForEach(secondary, id: \.entityID) { automation in
                        Divider().opacity(0.12)
                        CompactAutomationRow(
                            name: automation.friendlyName,
                            detail: lastTriggeredText(automation),
                            isAvailable: isAvailable(automation.entityID),
                            isEnabled: isEnabled(automation.entityID),
                            isPending: pendingEntityIDs.contains(automation.entityID),
                            setEnabled: { setEnabled($0, entityID: automation.entityID, name: automation.friendlyName) }
                        )
                        .contextMenu {
                            Button("Move to Main", systemImage: "arrow.up.to.line") {
                                store.setAutomationPromoted(
                                    true,
                                    entityID: automation.entityID,
                                    isCurated: curatedIDs.contains(automation.entityID)
                                )
                            }
                        }
                    }
                }
                .padding(.top, 10)
                .transition(.opacity)
            }
        }
        .padding(16)
        .orbitGlass(cornerRadius: 25, tint: .orbitIndigo)
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try await store.loadHomeAutomations()
            hasLoaded = true
            loadError = nil
        } catch {
            loadError = hasLoaded
                ? "Couldn't refresh: \(error.localizedDescription)"
                : "Couldn't load the full list from Home Assistant. Showing the main automations only."
        }
    }

    private func isAvailable(_ entityID: String) -> Bool {
        guard let state = store.automationState(entityID)?.state else { return false }
        return !["unknown", "unavailable"].contains(state)
    }

    private func isEnabled(_ entityID: String) -> Bool {
        store.automationState(entityID)?.state == "on"
    }

    private func setEnabled(_ isEnabled: Bool, entityID: String, name: String) {
        pendingEntityIDs.insert(entityID)
        Task {
            await store.setHomeAutomationEnabled(isEnabled, entityID: entityID, friendlyName: name)
            pendingEntityIDs.remove(entityID)
        }
    }

    private func lastTriggeredText(_ automation: HAEntityState) -> String {
        guard let date = OrbitDateParser.date(from: automation.attribute("last_triggered")) else {
            return "Never triggered"
        }
        return "Last ran \(date.formatted(.relative(presentation: .named)))"
    }

    private func generic(_ automation: HAEntityState) -> OrbitAutomationSetting {
        OrbitAutomationSetting(
            entityID: automation.entityID,
            title: automation.friendlyName,
            summary: lastTriggeredText(automation),
            explanation: automation.attribute("description") ?? "Pinned from Secondary. Long-press to move it back.",
            symbol: "bolt.badge.automatic.fill",
            tint: .orbitIndigo
        )
    }
}

private struct CompactAutomationRow: View {
    let name: String
    let detail: String
    let isAvailable: Bool
    let isEnabled: Bool
    let isPending: Bool
    let setEnabled: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(isAvailable ? detail : "Unavailable")
                    .font(.caption2)
                    .foregroundStyle(isAvailable ? Color.secondary : Color.red)
            }
            Spacer(minLength: 8)
            if isPending {
                ProgressView().frame(width: 51)
            } else {
                Toggle(name, isOn: Binding(get: { isEnabled }, set: setEnabled))
                    .labelsHidden()
                    .tint(.orbitIndigo)
                    .disabled(!isAvailable)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct OrbitAutomationSetting: Identifiable {
    let entityID: String
    let title: String
    let summary: String
    let explanation: String
    let symbol: String
    let tint: Color

    var id: String { entityID }
}

private struct AutomationSettingCard: View {
    let automation: OrbitAutomationSetting
    let isAvailable: Bool
    let isEnabled: Bool
    let isPending: Bool
    let setEnabled: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 13) {
                Image(systemName: automation.symbol)
                    .font(.headline)
                    .foregroundStyle(automation.tint)
                    .frame(width: 43, height: 43)
                    .background(automation.tint.opacity(0.19), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(automation.title)
                        .font(.headline)
                    Text(isAvailable ? (isEnabled ? "Enabled" : "Disabled") : "Unavailable")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(
                            isAvailable
                                ? (isEnabled ? Color.orbitTeal : Color.secondary)
                                : Color.red
                        )
                }

                Spacer(minLength: 8)

                if isPending {
                    ProgressView()
                        .tint(automation.tint)
                        .frame(width: 51)
                } else {
                    Toggle(
                        automation.title,
                        isOn: Binding(get: { isEnabled }, set: setEnabled)
                    )
                    .labelsHidden()
                    .tint(automation.tint)
                    .disabled(!isAvailable)
                }
            }

            Text(automation.summary)
                .font(.subheadline.weight(.semibold))

            Text(automation.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .orbitGlass(cornerRadius: 25, tint: automation.tint)
    }
}

struct ConnectionSettingsCard: View {
    @EnvironmentObject private var store: HomeStore
    @Binding var baseURLDraft: String
    @Binding var tokenDraft: String
    let isConnecting: Bool
    let connectionError: String?
    let showFields: Bool
    let connectAction: () -> Void
    let replaceAction: () -> Void
    let disconnectAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Home Assistant")
                        .font(.title3.weight(.bold))
                    Text(store.hasSavedCredentials ? "Secure connection saved" : "Connect your live home")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
                ConnectionPill(phase: store.connectionPhase)
            }

            if store.hasSavedCredentials && !showFields {
                HStack(spacing: 12) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(Color.orbitTeal)
                        .frame(width: 36, height: 36)
                        .background(Color.orbitTeal.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.savedBaseURL)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Text("Token protected by Keychain")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(13)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 17))

                HStack(spacing: 11) {
                    Button("Test Connection") {
                        Task { await store.refresh() }
                    }
                    .orbitGlassButtonStyle()

                    Button("Change", action: replaceAction)
                        .orbitGlassButtonStyle()

                    Spacer()

                    Button("Disconnect", role: .destructive, action: disconnectAction)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.red)
                }
            } else {
                VStack(alignment: .leading, spacing: 13) {
                    if baseURLDraft.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Home Assistant URL")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            TextField("https://your-id.ui.nabu.casa", text: $baseURLDraft)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.URL)
                                .autocorrectionDisabled()
                                .padding(13)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
                        }
                    } else {
                        HStack(spacing: 11) {
                            Image(systemName: "link.circle.fill")
                                .foregroundStyle(Color.orbitTeal)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Home address saved")
                                    .font(.caption.weight(.semibold))
                                Text(baseURLDraft)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button("Change") { baseURLDraft = "" }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.orbitGold)
                        }
                        .padding(13)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 15))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Long-Lived Access Token")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        SecureField("Paste token", text: $tokenDraft)
                            .textContentType(.password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(13)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
                    }

                    Text("Use your Home Assistant Cloud URL so the same address works on Wi‑Fi and mobile data.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if let connectionError {
                        Label(connectionError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.red)
                    }

                    Button(action: connectAction) {
                        HStack {
                            if isConnecting {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "link")
                            }
                            Text(isConnecting ? "Testing…" : "Test & Save")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                    }
                    .orbitGlassButtonStyle(prominent: true)
                    .tint(Color.orbitTeal)
                    .disabled(baseURLDraft.isEmpty || tokenDraft.isEmpty || isConnecting)

                    if store.hasSavedCredentials {
                        Button("Cancel", action: replaceAction)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(19)
        .orbitGlass(cornerRadius: 28, tint: .orbitTeal)
    }
}

struct EntityMappingsCard: View {
    @EnvironmentObject private var store: HomeStore
    @State private var showVacuumMappings = false
    @State private var showWholeHomeMappings = false
    @State private var showOptionalHelpers = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Entity Mapping")
                        .font(.title3.weight(.bold))
                    Text("The app's single source of truth")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .foregroundStyle(Color.orbitIndigo)
            }

            Text("LINKED")
                .font(.caption2.weight(.bold))
                .tracking(1.1)
                .foregroundStyle(Color.orbitTeal)

            VStack(spacing: 11) {
                EntityField(title: "Bulb One", value: $store.catalog.bulbOne, confirmed: true)
                EntityField(title: "Bulb Two", value: $store.catalog.bulbTwo, confirmed: true)
                EntityField(title: "Temperature", value: $store.catalog.bedroomTemperature, confirmed: true)
                EntityField(title: "Humidity", value: $store.catalog.bedroomHumidity, confirmed: true)
                EntityField(title: "Illuminance / Lux", value: $store.catalog.bedroomLux, confirmed: true)
                EntityField(title: "Balcony Door", value: $store.catalog.balconyDoor, confirmed: true)
                EntityField(
                    title: "Bedroom Presence",
                    value: $store.catalog.bedroomPresence,
                    confirmed: true
                )
                EntityField(title: "Magic Home LEDs", value: $store.catalog.bedroomLEDs, confirmed: true)
                EntityField(
                    title: "Alex's Backboard LEDs",
                    value: $store.catalog.alexBackboardLEDs,
                    confirmed: true
                )
                EntityField(
                    title: "Battery Box Lights",
                    value: $store.catalog.alexBatteryBoxLights,
                    confirmed: true
                )
                EntityField(
                    title: "Alex's Table LEDs",
                    value: $store.catalog.alexTableLEDs,
                    confirmed: true
                )
                EntityField(title: "Apple TV", value: $store.catalog.appleTV, confirmed: true)
                EntityField(title: "Apple TV Remote", value: $store.catalog.appleTVRemote, confirmed: true)
                EntityField(title: "Bedroom AC", value: $store.catalog.bedroomAC, confirmed: true)
                EntityField(title: "Bedroom AC Turbo Scene", value: $store.catalog.bedroomACTurboScene, confirmed: true)
                EntityField(title: "Bedroom AC Light Scene", value: $store.catalog.bedroomACLightScene, confirmed: true)
                EntityField(title: "Xiaomi Vacuum", value: $store.catalog.vacuum, confirmed: true)
                EntityField(title: "Vacuum Battery", value: $store.catalog.vacuumBattery, confirmed: true)
                EntityField(title: "Vacuum Cleaning Area", value: $store.catalog.vacuumCleaningArea, confirmed: true)
                EntityField(title: "Vacuum Cleaning Time", value: $store.catalog.vacuumCleaningTime, confirmed: true)
                EntityField(
                    title: "Vacuum Cleaning Progress",
                    value: $store.catalog.vacuumCleaningProgress,
                    confirmed: false
                )
                EntityField(title: "Weather", value: $store.catalog.weather, confirmed: true)
                EntityField(title: "Sleep Cool Scene", value: $store.catalog.sleepCoolScript, confirmed: true)
                EntityField(title: "Sleep Warm Scene", value: $store.catalog.sleepWarmScript, confirmed: true)
                EntityField(title: "Vacuum Room Script", value: $store.catalog.vacuumRoomScript, confirmed: true)
            }

            DisclosureGroup("Whole-home rooms · Linked", isExpanded: $showWholeHomeMappings) {
                VStack(spacing: 11) {
                    EntityField(title: "Living Room AC", value: $store.catalog.livingRoomAC, confirmed: true)
                    EntityField(title: "Sofa AC", value: $store.catalog.sofaAC, confirmed: true)
                    EntityField(
                        title: "Living Room Balcony Door",
                        value: $store.catalog.livingRoomBalconyDoor,
                        confirmed: true
                    )
                    EntityField(
                        title: "Living Room Temperature",
                        value: $store.catalog.livingRoomTemperature,
                        confirmed: true
                    )
                    EntityField(
                        title: "Living Room Humidity",
                        value: $store.catalog.livingRoomHumidity,
                        confirmed: true
                    )
                    EntityField(title: "Living Room TV", value: $store.catalog.livingRoomTV, confirmed: true)
                    EntityField(
                        title: "Living Room Camera",
                        value: $store.catalog.livingRoomCamera,
                        confirmed: true
                    )
                    EntityField(title: "Alex's PC Media", value: $store.catalog.alexPCMediaPlayer, confirmed: true)
                    EntityField(title: "Alex's PC Shutdown", value: $store.catalog.alexPCShutdown, confirmed: true)
                    EntityField(
                        title: "Alex's Trackers (comma-separated)",
                        value: $store.catalog.alexTrackers,
                        confirmed: true
                    )
                    EntityField(title: "Printer Black Ink", value: $store.catalog.printerBlackInk, confirmed: true)
                    EntityField(
                        title: "Printer Tri-Color Ink",
                        value: $store.catalog.printerTriColorInk,
                        confirmed: true
                    )
                    EntityField(title: "Mia's AC", value: $store.catalog.miaAC, confirmed: true)
                    EntityField(title: "Mia's TV", value: $store.catalog.miaTV, confirmed: true)
                    EntityField(
                        title: "Mia's Temperature",
                        value: $store.catalog.miaTemperature,
                        confirmed: true
                    )
                    EntityField(
                        title: "Mia's Humidity",
                        value: $store.catalog.miaHumidity,
                        confirmed: true
                    )
                    EntityField(
                        title: "Mia's LEDs",
                        value: $store.catalog.miaLEDs,
                        confirmed: true
                    )
                    EntityField(title: "Master Bedroom AC", value: $store.catalog.masterBedroomAC, confirmed: true)
                    EntityField(title: "Master Bedroom TV", value: $store.catalog.masterBedroomTV, confirmed: true)
                    EntityField(
                        title: "Master Bedroom Temperature",
                        value: $store.catalog.masterBedroomTemperature,
                        confirmed: true
                    )
                    EntityField(
                        title: "Master Bedroom Humidity",
                        value: $store.catalog.masterBedroomHumidity,
                        confirmed: true
                    )
                    EntityField(
                        title: "Laundry Room Temperature",
                        value: $store.catalog.laundryTemperature,
                        confirmed: true
                    )
                    EntityField(
                        title: "Laundry Room Humidity",
                        value: $store.catalog.laundryHumidity,
                        confirmed: true
                    )
                    EntityField(
                        title: "Laundry Room Fan",
                        value: $store.catalog.laundryFan,
                        confirmed: true
                    )
                    EntityField(
                        title: "Dog Feeder Dispense",
                        value: $store.catalog.dogFeederDispense,
                        confirmed: true
                    )
                }
                .padding(.top, 13)
            }
            .font(.subheadline.weight(.semibold))
            .tint(Color.orbitTeal)

            DisclosureGroup("Vacuum cleaning controls · Linked", isExpanded: $showVacuumMappings) {
                VStack(spacing: 11) {
                    EntityField(title: "Cleaning Mode", value: $store.catalog.vacuumCleaningMode, confirmed: true)
                    EntityField(title: "Suction", value: $store.catalog.vacuumSuction, confirmed: true)
                    EntityField(title: "Cleaning Passes", value: $store.catalog.vacuumPasses, confirmed: true)
                    EntityField(title: "Route", value: $store.catalog.vacuumRoute, confirmed: true)
                    EntityField(title: "Mop Water", value: $store.catalog.vacuumMopWater, confirmed: true)
                    EntityField(
                        title: "Obstacle Avoidance",
                        value: $store.catalog.vacuumObstacleAvoidance,
                        confirmed: true
                    )
                }
                .padding(.top, 13)
            }
            .font(.subheadline.weight(.semibold))
            .tint(Color.orbitIndigo)

            DisclosureGroup("Optional scene helpers", isExpanded: $showOptionalHelpers) {
                VStack(spacing: 11) {
                    EntityField(title: "Alex All Off Script", value: $store.catalog.alexAllOffScript)
                    EntityField(title: "Nora Good Night Script", value: $store.catalog.momGoodNightScript)
                    EntityField(title: "Whole Home All Off Script", value: $store.catalog.wholeHomeAllOffScript)
                    EntityField(
                        title: "Mia Good Night Script",
                        value: $store.catalog.miaGoodNightScript
                    )
                }
                .padding(.top, 13)

                Text("These scripts are optional; blank fields never replace Orbit Home's working built-in controls.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 9)
            }
            .font(.subheadline.weight(.semibold))
            .tint(Color.orbitPurple)
        }
        .padding(19)
        .orbitGlass(cornerRadius: 28, tint: .orbitIndigo)
    }
}

private struct EntityField: View {
    let title: String
    @Binding var value: String
    var confirmed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if confirmed {
                    Label("Known", systemImage: "checkmark")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.orbitTeal)
                }
            }

            TextField("entity.domain_name", text: $value)
                .font(.caption.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(height: 41)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13))
        }
    }
}

struct SecurityCard: View {
    @Environment(\.orbitDesign) private var design
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Security by Default", systemImage: "lock.shield.fill")
                .font(.headline)
                .foregroundStyle(.white)

            SecurityRow(text: "Your token is stored in the \(isPad ? "iPad" : "iPhone") Keychain")
            SecurityRow(text: "Profile passwords are device-only Keychain items")
            SecurityRow(text: "Face ID is opt-in and never replaces the saved password")
            SecurityRow(text: "The home address is stored separately for future builds")
            SecurityRow(text: "No credentials exist in the source code")
            SecurityRow(text: "Live updates connect directly to your Home Assistant")
            SecurityRow(text: "Disconnecting deletes the saved token")
        }
        // Nova sizes it to the full column like every other card.
        .frame(maxWidth: design == .nova ? .infinity : nil, alignment: .leading)
        .padding(18)
        .orbitGlass(cornerRadius: 25, tint: .orbitPurple)
    }
}

private struct SecurityRow: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.orbitTeal)
                .padding(.top, 2)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
