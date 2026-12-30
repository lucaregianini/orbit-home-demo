import Foundation
import SwiftUI
import UIKit

struct HomeDashboardView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeSheet: DashboardSheet?
    @State private var searchText = ""
    @State private var searchIsPresented = false
    @FocusState private var searchIsFocused: Bool

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var dashboardLayout: HomeLayout {
        isPad ? store.householdHomeLayout : store.homeLayout(for: store.selectedProfile)
    }

    private var columns: [GridItem] {
        if isPad {
            [GridItem(.adaptive(minimum: 178, maximum: 270), spacing: 13)]
        } else {
            [
                GridItem(.flexible(), spacing: 13),
                GridItem(.flexible(), spacing: 13)
            ]
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                ScrollView {
                    LazyVStack(spacing: OrbitSpacing.section) {
                        if searchIsPresented {
                            dashboardSearchBar
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        DashboardHeader(
                            energyAction: { activeSheet = .energy }
                        )
                        .orbitEntrance(enabled: !isPad)

                        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            QuickSearchPanel(query: searchText, select: openSearchDestination)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        if store.isDemoMode {
                            DemoBanner()
                                .orbitEntrance(enabled: !isPad, delay: 0.04)
                        }

                        let layout = dashboardLayout

                        if layout.showsOverview {
                            if isPad {
                                WholeHomeHeroCard()
                            } else {
                                ProfileHeroCard(profile: store.selectedProfile) {
                                    activeSheet = .printer
                                }
                                .orbitEntrance(delay: 0.06)
                            }
                        }

                        if !isPad, !layout.quickScenes.isEmpty {
                            VStack(spacing: 14) {
                                SectionTitle(title: "Quick Scenes")

                                ScrollView(.horizontal) {
                                    HStack(spacing: 11) {
                                        ForEach(layout.quickScenes) { scene in
                                            SceneCard(
                                                scene: scene,
                                                tint: scene.orbitTint,
                                                isReady: store.sceneIsReady(scene)
                                            ) {
                                                Task { await store.runScene(scene) }
                                            }
                                        }
                                    }
                                }
                                .scrollIndicators(.hidden)
                                .contentMargins(.horizontal, 1, for: .scrollContent)
                            }
                            .orbitEntrance(delay: 0.09)
                        }

                        if !layout.favoriteCards.isEmpty {
                            VStack(spacing: 14) {
                                SectionTitle(title: "Favorites")
                                favorites(cards: layout.favoriteCards)
                            }
                            .orbitEntrance(enabled: !isPad, delay: 0.12)
                        }

                        // Alex-only: his own DIY Find My trackers (privacy rule).
                        if !isPad, store.selectedProfile == .alex, !store.alexTrackers.isEmpty {
                            TrackersBanner {
                                activeSheet = .trackers
                            }
                            .orbitEntrance(delay: 0.14)
                        }

                        if layout.showsAppleTVPlayer {
                            AppleTVSummaryCard {
                                activeSheet = .media(
                                    entityID: store.catalog.appleTV,
                                    title: "Apple TV",
                                    showsRemote: false
                                )
                            }
                            .orbitEntrance(enabled: !isPad, delay: 0.15)
                        }

                        if let lastUpdated = store.lastUpdated {
                            Label(
                                "Updated \(lastUpdated.formatted(.relative(presentation: .named)))",
                                systemImage: "clock"
                            )
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.bottom, 8)
                        }
                    }
                    .frame(maxWidth: isPad ? 1_260 : .infinity, alignment: .leading)
                    .background {
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: DashboardPullOffsetKey.self,
                                value: proxy.frame(in: .named("dashboard-scroll")).minY
                            )
                        }
                    }
                    .padding(.horizontal, isPad ? 28 : OrbitSpacing.page)
                    .padding(.top, isPad ? 18 : 0)
                    .padding(.bottom, isPad ? 54 : 110)
                    .frame(maxWidth: .infinity)
                }
                .coordinateSpace(name: "dashboard-scroll")
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onPreferenceChange(DashboardPullOffsetKey.self) { offset in
                guard offset > 54, !searchIsPresented else { return }
                withAnimation(
                    OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad)
                ) {
                    searchIsPresented = true
                }
                Task { @MainActor in searchIsFocused = true }
            }
            .animation(
                OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
                value: searchIsPresented
            )
            .animation(
                OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
                value: searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .leds:
                LEDControlSheet()
                    .environmentObject(store)
            case .tableLEDs:
                LEDControlSheet(target: .tableLEDs)
                    .environmentObject(store)
            case .rgbLight(let entityID, let title):
                RGBLightControlSheet(entityID: entityID, title: title)
                    .environmentObject(store)
            case .climate(let entityID, let title):
                ACControlSheet(entityID: entityID, title: title)
                    .environmentObject(store)
            case .vacuum:
                VacuumView()
                    .environmentObject(store)
            case .media(let entityID, let title, let showsRemote):
                MediaPlayerSheet(entityID: entityID, title: title, showsRemote: showsRemote)
                    .environmentObject(store)
            case .printer:
                PrinterStatusSheet()
                    .environmentObject(store)
            case .bambuPrinter:
                BambuPrinterView()
                    .environmentObject(store)
            case .energy:
                NavigationStack {
                    EnergyDashboardView(store: store)
                }
            case .trackers:
                TrackersSheet()
                    .environmentObject(store)
            case .room(let room):
                NavigationStack {
                    RoomDetailView(room: room)
                        .environmentObject(store)
                }
            }
        }
    }

    private func favorites(cards: [HomeCardID]) -> some View {
        let visibleCards = isPad
            ? cards.filter { $0 != .printer && $0 != .alexPC }
            : cards

        return LazyVGrid(columns: columns, spacing: 13) {
            ForEach(visibleCards) { card in
                favoriteTile(card)
            }
        }
    }

    @ViewBuilder
    private func favoriteTile(_ card: HomeCardID) -> some View {
        switch card {
        case .masterAC:
            climateTile(title: "Master AC", entityID: store.catalog.masterBedroomAC, tint: .orbitTeal)
        case .livingAC:
            climateTile(title: "Living AC", entityID: store.catalog.livingRoomAC, tint: .orbitTeal)
        case .sofaAC:
            climateTile(title: "Sofa AC", entityID: store.catalog.sofaAC, tint: .orbitGold)
        case .masterTV:
            mediaTile(title: "Master TV", entityID: store.catalog.masterBedroomTV, tint: .orbitGold)
        case .livingTV:
            mediaTile(title: "Living TV", entityID: store.catalog.livingRoomTV, tint: .orbitPurple)
        case .vacuum:
            vacuumTile
        case .printer:
            printerTile
        case .bambuPrinter:
            bambuPrinterTile
        case .lamps:
            DeviceTile(
                    title: "Lamps",
                    subtitle: store.lampsSubtitle,
                    symbol: store.lampsAreOn ? "lightbulb.fill" : "lightbulb",
                    tint: .orbitGold,
                    isActive: store.lampsAreOn,
                    isAvailable: store.lampsAreAvailable
                ) {
                    Task { await store.toggleLamps() }
                }

        case .leds:
            DeviceTile(
                    title: "LEDs",
                    subtitle: store.ledSubtitle,
                    symbol: "lightspectrum.horizontal",
                    tint: .orbitPurple,
                    isActive: store.ledsAreOn,
                    isAvailable: store.ledsAreAvailable,
                    iconAction: {
                        Task { await store.toggleLEDs() }
                    }
                ) {
                    activeSheet = .leds
                }

        case .backboardLEDs:
            DeviceTile(
                title: "Backboard LEDs",
                subtitle: store.entityIsAvailable(store.catalog.alexBackboardLEDs)
                    ? (store.entityIsOn(store.catalog.alexBackboardLEDs) ? "On" : "Off")
                    : "Unavailable",
                symbol: "lightspectrum.horizontal",
                tint: .orbitIndigo,
                isActive: store.entityIsOn(store.catalog.alexBackboardLEDs),
                isAvailable: store.entityIsAvailable(store.catalog.alexBackboardLEDs)
            ) {
                Task {
                    await store.toggleEntity(
                        store.catalog.alexBackboardLEDs,
                        friendlyName: "Backboard LEDs"
                    )
                }
            }

        case .alexBatteryBoxLights:
            DeviceTile(
                title: "Battery Box Lights",
                subtitle: store.entityIsAvailable(store.catalog.alexBatteryBoxLights)
                    ? (store.entityIsOn(store.catalog.alexBatteryBoxLights) ? "On" : "Off")
                    : "Unavailable",
                symbol: "lightbulb.fill",
                tint: .orbitGold,
                isActive: store.entityIsOn(store.catalog.alexBatteryBoxLights),
                isAvailable: store.entityIsAvailable(store.catalog.alexBatteryBoxLights)
            ) {
                Task {
                    await store.toggleEntity(
                        store.catalog.alexBatteryBoxLights,
                        friendlyName: "Battery Box Lights"
                    )
                }
            }

        case .alexTableLEDs:
            DeviceTile(
                title: "Table LEDs",
                subtitle: store.ledSubtitle(for: .tableLEDs),
                symbol: "lightspectrum.horizontal",
                tint: .orbitPurple,
                isActive: store.ledSnapshot(for: .tableLEDs).isOn,
                isAvailable: store.ledSnapshot(for: .tableLEDs).isAvailable,
                iconAction: {
                    Task { await store.toggleLEDs(.tableLEDs) }
                }
            ) {
                activeSheet = .tableLEDs
            }

        case .bedroomAC:
            climateTile(title: "Bedroom AC", entityID: store.catalog.bedroomAC, tint: .orbitTeal)
        case .alexPC:
            mediaTile(
                title: "Alex's PC",
                entityID: store.catalog.alexPCMediaPlayer,
                tint: .orbitPurple,
                symbol: "desktopcomputer"
            )
        case .miaAC:
            climateTile(title: isPad ? "Mia AC" : "Room AC", entityID: store.catalog.miaAC, tint: .orbitPurple)
        case .miaTV:
            mediaTile(title: isPad ? "Mia TV" : "Room TV", entityID: store.catalog.miaTV, tint: .orbitIndigo)
        case .miaLEDs:
            DeviceTile(
                title: isPad ? "Mia LEDs" : "Room LEDs",
                subtitle: store.rgbLightSubtitle(store.catalog.miaLEDs),
                symbol: "lightspectrum.horizontal",
                tint: .orbitPurple,
                isActive: store.rgbLightSnapshot(store.catalog.miaLEDs).isOn,
                isAvailable: store.rgbLightSnapshot(store.catalog.miaLEDs).isAvailable,
                iconAction: {
                    Task {
                        await store.setRGBLightPower(
                            !store.rgbLightSnapshot(store.catalog.miaLEDs).isOn,
                            entityID: store.catalog.miaLEDs,
                            friendlyName: "Mia's LEDs"
                        )
                    }
                }
            ) {
                activeSheet = .rgbLight(entityID: store.catalog.miaLEDs, title: "Mia's LEDs")
            }
        case .cleanMiaBedroom:
            DeviceTile(
                    title: "Clean My Room",
                    subtitle: "Mia's bedroom",
                    symbol: "sparkles",
                    tint: .orbitTeal,
                    isActive: store.vacuumState == "cleaning",
                    isAvailable: store.vacuumIsAvailable
                ) {
                    Task { await store.runScene(.cleanMiaBedroom) }
                }
        }
    }

    private func openSearchDestination(_ destination: OrbitSearchDestination) {
        searchText = ""
        searchIsFocused = false
        withAnimation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad)
        ) {
            searchIsPresented = false
        }
        switch destination {
        case .room(let room): activeSheet = .room(room)
        case .climate(let entityID, let title): activeSheet = .climate(entityID: entityID, title: title)
        case .media(let entityID, let title, let showsRemote):
            activeSheet = .media(entityID: entityID, title: title, showsRemote: showsRemote)
        case .vacuum: activeSheet = .vacuum
        case .printer: activeSheet = .printer
        case .bambuPrinter: activeSheet = .bambuPrinter
        case .lamps: Task { await store.toggleLamps() }
        case .leds: activeSheet = .leds
        case .tableLEDs: activeSheet = .tableLEDs
        case .scene(let scene): Task { await store.runScene(scene) }
        case .settings(let destination):
            switch destination {
            case .energy: activeSheet = .energy
            case .activity, .deviceHealth, .editHome, .themes, .profileLocks, .entityMapping:
                store.showMessage("Open Settings from the bottom tab")
            }
        }
    }

    private var dashboardSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search rooms, devices and scenes", text: $searchText)
                .focused($searchIsFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            Button {
                searchText = ""
                searchIsFocused = false
                withAnimation(
                    OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad)
                ) {
                    searchIsPresented = false
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel("Close search")
        }
        .padding(.horizontal, 15)
        .frame(height: 48)
        .orbitGlass(cornerRadius: 18, tint: .orbitIndigo, interactive: true)
    }

    private func climateTile(title: String, entityID: String, tint: Color) -> some View {
        let supportsKioskQuickCool = isPad
            && (entityID == store.catalog.livingRoomAC || entityID == store.catalog.sofaAC)
        let iconAction: (() -> Void)? = supportsKioskQuickCool ? {
            Task {
                await store.activateKioskQuickCool(
                    entityID: entityID,
                    friendlyName: title
                )
            }
        } : nil

        return DeviceTile(
            title: title,
            subtitle: store.climateSubtitle(entityID),
            symbol: supportsKioskQuickCool
                ? "snowflake"
                : (store.climateIsOn(entityID) ? "snowflake" : "air.conditioner.horizontal"),
            tint: tint,
            isActive: store.climateIsOn(entityID),
            isAvailable: store.climateIsAvailable(entityID),
            iconAction: iconAction
        ) {
            activeSheet = .climate(entityID: entityID, title: title)
        }
    }

    private func mediaTile(
        title: String,
        entityID: String,
        tint: Color,
        symbol: String = "tv.fill"
    ) -> some View {
        let isAlexPC = entityID == store.catalog.alexPCMediaPlayer

        return DeviceTile(
            title: title,
            subtitle: mediaSubtitle(entityID),
            symbol: symbol,
            tint: tint,
            isActive: store.mediaIsOn(entityID),
            isAvailable: store.mediaDisplayIsAvailable(entityID),
            iconAction: isAlexPC ? nil : {
                Task { await store.toggleMediaPower(entityID: entityID, friendlyName: title) }
            }
        ) {
            activeSheet = .media(entityID: entityID, title: title, showsRemote: false)
        }
    }

    private var vacuumTile: some View {
        DeviceTile(
            title: "S40 Pro",
            subtitle: vacuumSubtitle,
            symbol: OrbitSymbols.vacuum,
            tint: .orbitIndigo,
            isActive: ["cleaning", "returning"].contains(store.vacuumState),
            isAvailable: store.vacuumIsAvailable
        ) {
            activeSheet = .vacuum
        }
    }

    private var vacuumSubtitle: String {
        guard store.vacuumIsAvailable else { return "Unavailable" }
        let state = store.vacuumState.replacingOccurrences(of: "_", with: " ").capitalized
        guard let battery = store.vacuumBattery else { return state }
        return "\(state) · \(battery)%"
    }

    private var bambuPrinterTile: some View {
        DeviceTile(
            title: "3D Printer",
            subtitle: bambuPrinterSubtitle,
            symbol: "cube.fill",
            tint: .orbitIndigo,
            isActive: store.bambuPrinterIsPrinting,
            isAvailable: store.bambuPrinterIsAvailable
        ) {
            activeSheet = .bambuPrinter
        }
    }

    private var bambuPrinterSubtitle: String {
        guard store.bambuPrinterIsAvailable else { return "Unavailable" }
        guard store.bambuPrinterIsPrinting || store.bambuPrinterIsPaused else {
            return store.bambuPrinterStatusTitle
        }

        let progress = store.bambuPrinterProgress.map { "\($0)%" }
            ?? store.bambuPrinterStatusTitle
        guard let minutes = store.bambuPrinterRemainingMinutes else { return progress }
        let hours = minutes / 60
        let remainder = minutes % 60
        let time = hours > 0 ? "\(hours)h \(remainder)m" : "\(remainder)m"
        return "\(progress) · \(time) left"
    }

    private var printerTile: some View {
        DeviceTile(
            title: "Printer",
            subtitle: printerSubtitle,
            symbol: "printer.fill",
            tint: .orbitPurple,
            isActive: false,
            isAvailable: printerIsAvailable
        ) {
            activeSheet = .printer
        }
    }

    private var printerSubtitle: String {
        let black = store.numericValue(for: store.catalog.printerBlackInk)
        let color = store.numericValue(for: store.catalog.printerTriColorInk)

        switch (black, color) {
        case let (black?, color?):
            return "Black \(Int(black))% · Color \(Int(color))%"
        case let (black?, nil):
            return "Black \(Int(black))%"
        case let (nil, color?):
            return "Color \(Int(color))%"
        default:
            return "Unavailable"
        }
    }

    private var printerIsAvailable: Bool {
        store.numericValue(for: store.catalog.printerBlackInk) != nil
            || store.numericValue(for: store.catalog.printerTriColorInk) != nil
    }

    private func mediaSubtitle(_ entityID: String) -> String {
        if entityID == store.catalog.alexPCMediaPlayer, let override = store.alexPCStatusOverride {
            return override
        }
        guard store.mediaIsAvailable(entityID) else { return "Unavailable" }
        guard store.mediaIsOn(entityID) else { return "Off" }
        let title = store.mediaTitle(for: entityID, fallback: store.displayState(for: entityID))
        return title
    }
}

private enum DashboardSheet: Identifiable {
    case leds
    case tableLEDs
    case rgbLight(entityID: String, title: String)
    case climate(entityID: String, title: String)
    case vacuum
    case media(entityID: String, title: String, showsRemote: Bool)
    case printer
    case bambuPrinter
    case energy
    case trackers
    case room(HomeRoom)

    var id: String {
        switch self {
        case .leds: "leds"
        case .tableLEDs: "table-leds"
        case .rgbLight(let entityID, _): "rgb-light-\(entityID)"
        case .climate(let entityID, _): "climate-\(entityID)"
        case .vacuum: "vacuum"
        case .media(let entityID, _, _): "media-\(entityID)"
        case .printer: "printer"
        case .bambuPrinter: "bambu-printer"
        case .energy: "energy"
        case .trackers: "trackers"
        case .room(let room): "room-\(room.id)"
        }
    }
}

private struct DashboardHeader: View {
    @EnvironmentObject private var store: HomeStore
    let energyAction: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            titleBlock
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

            energyButton
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            ConnectionPill(phase: store.connectionPhase)
                .reconnectsOnTap()
            greetingText
            dateText
        }
    }

    private var greetingText: some View {
        Text(isPad ? greeting : "\(greeting), \(store.selectedProfile.displayName)")
            .font(.title2.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
    }

    private var dateText: some View {
        Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
    }

    private var energyButton: some View {
        Button {
            OrbitHaptics.tap()
            energyAction()
        } label: {
            Image(systemName: "bolt.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.orbitGold)
                .frame(width: 38, height: 38)
        }
        .orbitGlassButtonStyle()
        .accessibilityLabel("Energy dashboard")
    }
}

private struct WholeHomeHeroCard: View {
    @EnvironmentObject private var store: HomeStore

    private let metricColumns = [
        GridItem(.adaptive(minimum: 130, maximum: 230), spacing: 10)
    ]

    private let statusColumns = [
        GridItem(.adaptive(minimum: 260, maximum: 520), spacing: 18)
    ]

    private var climateIDs: [String] {
        [
            store.catalog.livingRoomAC,
            store.catalog.sofaAC,
            store.catalog.masterBedroomAC,
            store.catalog.bedroomAC,
            store.catalog.miaAC
        ]
    }

    private var availableClimateIDs: [String] {
        climateIDs.filter(store.climateIsAvailable)
    }

    private var climateSummary: String {
        "\(availableClimateIDs.filter(store.climateIsOn).count)/\(availableClimateIDs.count) on"
    }

    private var doorWarningCount: Int {
        (store.balconyDoorIsOpen ? 1 : 0) + (store.livingRoomBalconyDoorIsOpen ? 1 : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("DEMO HOME")
                        .font(.caption2.weight(.bold))
                        .tracking(1.5)
                        .foregroundStyle(.secondary)

                    Text("Orbit Home")
                        .font(.title.weight(.bold))
                        .foregroundStyle(.white)

                    Text("Live status and shared household controls")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.orbitIndigo, Color.orbitTeal],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Circle()
                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
                    Image(systemName: "house.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 68, height: 68)
                .shadow(color: Color.orbitTeal.opacity(0.34), radius: 20, y: 8)
            }

            LazyVGrid(columns: metricColumns, spacing: 10) {
                MetricChip(
                    symbol: "air.conditioner.horizontal",
                    value: climateSummary,
                    label: "Climate",
                    color: .orbitTeal
                )
                MetricChip(
                    symbol: "thermometer.medium",
                    value: store.numericValue(for: store.catalog.livingRoomTemperature)
                        .map { String(format: "%.1f°", $0) } ?? "—",
                    label: "Living temperature",
                    color: .orbitGold
                )
                MetricChip(
                    symbol: "humidity.fill",
                    value: store.numericValue(for: store.catalog.livingRoomHumidity)
                        .map { "\(Int($0))%" } ?? "—",
                    label: "Living humidity",
                    color: .orbitTeal
                )
                MetricChip(
                    symbol: "thermometer.medium",
                    value: store.numericValue(for: store.catalog.laundryTemperature)
                        .map { String(format: "%.1f°", $0) } ?? "—",
                    label: "Laundry temperature",
                    color: .orbitPurple
                )
                MetricChip(
                    symbol: "humidity.fill",
                    value: store.numericValue(for: store.catalog.laundryHumidity)
                        .map { "\(Int($0))%" } ?? "—",
                    label: "Laundry humidity",
                    color: .orbitIndigo
                )
            }

            LazyVGrid(columns: statusColumns, alignment: .leading, spacing: 13) {
                SensorStatusRow(
                    title: "Alex's Balcony Door",
                    subtitle: store.balconyDoorIsAvailable
                        ? (store.balconyDoorIsOpen ? "Open" : "Closed and secure")
                        : "Unavailable",
                    symbol: store.balconyDoorIsOpen ? "door.left.hand.open" : "door.left.hand.closed",
                    tint: store.balconyDoorIsAvailable
                        ? (store.balconyDoorIsOpen ? .orbitGold : .orbitTeal)
                        : .red
                )

                SensorStatusRow(
                    title: "Living Room Balcony Door",
                    subtitle: store.livingRoomBalconyDoorIsAvailable
                        ? (store.livingRoomBalconyDoorIsOpen ? "Open" : "Closed and secure")
                        : "Unavailable",
                    symbol: store.livingRoomBalconyDoorIsOpen ? "door.left.hand.open" : "door.left.hand.closed",
                    tint: store.livingRoomBalconyDoorIsAvailable
                        ? (store.livingRoomBalconyDoorIsOpen ? .orbitGold : .orbitTeal)
                        : .red
                )
            }

            HStack(spacing: 8) {
                Image(systemName: doorWarningCount == 0 ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                Text(doorWarningCount == 0 ? "All monitored doors are secure" : "\(doorWarningCount) monitored door\(doorWarningCount == 1 ? "" : "s") open")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(doorWarningCount == 0 ? Color.orbitTeal : Color.orbitGold)
        }
        .padding(24)
        .orbitGlass(cornerRadius: 32, tint: .orbitTeal)
    }
}

private struct ProfileHeroCard: View {
    @EnvironmentObject private var store: HomeStore
    let profile: HouseholdProfile
    let openPrinter: () -> Void

    var body: some View {
        switch profile {
        case .nora:
            NoraHomeHeroCard(showsPrinter: true, openPrinter: openPrinter)
        case .alex:
            AlexEnvironmentHeroCard()
        case .mia:
            BedroomEnvironmentHeroCard(
                roomName: "MIA'S BEDROOM",
                temperatureEntity: store.catalog.miaTemperature,
                humidityEntity: store.catalog.miaHumidity,
                climateEntity: store.catalog.miaAC,
                mediaEntity: store.catalog.miaTV,
                accent: .orbitPurple
            )
        case .theo:
            if store.masterBedroomEnvironmentIsConfigured {
                BedroomEnvironmentHeroCard(
                    roomName: "MASTER BEDROOM",
                    temperatureEntity: store.catalog.masterBedroomTemperature,
                    humidityEntity: store.catalog.masterBedroomHumidity,
                    climateEntity: store.catalog.masterBedroomAC,
                    mediaEntity: store.catalog.masterBedroomTV,
                    accent: .orbitGold
                )
            } else {
                NoraHomeHeroCard(showsPrinter: false, openPrinter: openPrinter)
            }
        }
    }
}

private struct AlexEnvironmentHeroCard: View {
    @EnvironmentObject private var store: HomeStore

    private var balconyDoorTint: Color {
        guard store.balconyDoorIsAvailable else { return .red }
        return store.balconyDoorIsOpen ? .orbitGold : .orbitTeal
    }

    private var balconyDoorSymbol: String {
        guard store.balconyDoorIsAvailable else { return "exclamationmark.triangle.fill" }
        return store.balconyDoorIsOpen ? "door.left.hand.open" : "door.left.hand.closed"
    }

    private var balconyDoorSubtitle: String {
        guard store.balconyDoorIsAvailable else { return "Unavailable" }
        return store.balconyDoorIsOpen ? "Open" : "Closed and secure"
    }

    private var weatherState: String {
        guard let state = store.state(for: store.catalog.weather)?.state,
              !["unknown", "unavailable"].contains(state) else {
            return "Unavailable"
        }
        return state.replacingOccurrences(of: "-", with: " ").capitalized
    }

    private var weatherSymbol: String {
        switch store.state(for: store.catalog.weather)?.state {
        case "sunny": "sun.max.fill"
        case "clear-night": "moon.stars.fill"
        case "rainy", "pouring": "cloud.rain.fill"
        case "cloudy": "cloud.fill"
        case "unknown", "unavailable", nil: "exclamationmark.triangle.fill"
        default: "cloud.sun.fill"
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("ALEX'S BEDROOM")
                        .font(.caption2.weight(.bold))
                        .tracking(1.3)
                        .foregroundStyle(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(store.temperature.map { String(format: "%.1f", $0) } ?? "—")
                            .font(.system(size: 54, weight: .medium, design: .rounded))
                            .contentTransition(.numericText())
                        Text("°")
                            .font(.title.weight(.medium))
                            .foregroundStyle(.secondary)
                    }

                    Text(store.temperature == nil ? "Temperature sensor unavailable" : "Your room right now")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 8) {
                    Image(systemName: weatherSymbol)
                        .font(.system(size: 29))
                        .symbolRenderingMode(.multicolor)

                    Text(weatherState)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                MetricChip(
                    symbol: "humidity.fill",
                    value: store.humidity.map { "\(Int($0))%" } ?? "—",
                    label: "Humidity",
                    color: .orbitTeal
                )

                MetricChip(
                    symbol: "sun.max.fill",
                    value: store.illuminance.map { "\(Int($0)) lx" } ?? "—",
                    label: "Light",
                    color: .orbitGold
                )
            }

            SensorStatusRow(
                title: "Balcony Door",
                subtitle: balconyDoorSubtitle,
                symbol: balconyDoorSymbol,
                tint: balconyDoorTint
            )
            .padding(.horizontal, 2)

            AlexPresenceStatusRow()
                .padding(.horizontal, 2)

            FamilyPresenceStatusRow()
                .padding(.horizontal, 2)

        }
        .padding(20)
        .orbitGlass(cornerRadius: 30, tint: .orbitTeal)
    }
}

private struct DashboardPullOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct BedroomEnvironmentHeroCard: View {
    @EnvironmentObject private var store: HomeStore
    let roomName: String
    let temperatureEntity: String
    let humidityEntity: String
    let climateEntity: String
    let mediaEntity: String
    let accent: Color

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(roomName)
                        .font(.caption2.weight(.bold))
                        .tracking(1.3)
                        .foregroundStyle(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(store.numericValue(for: temperatureEntity).map { String(format: "%.1f", $0) } ?? "—")
                            .font(.system(size: 54, weight: .medium, design: .rounded))
                            .contentTransition(.numericText())
                        Text("°")
                            .font(.title.weight(.medium))
                            .foregroundStyle(.secondary)
                    }

                    Text("Room comfort at a glance")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "bed.double.fill")
                    .font(.title2)
                    .foregroundStyle(accent)
                    .frame(width: 50, height: 50)
                    .background(accent.opacity(0.19), in: Circle())
            }

            HStack(spacing: 10) {
                MetricChip(
                    symbol: "humidity.fill",
                    value: store.numericValue(for: humidityEntity).map { "\(Int($0))%" } ?? "—",
                    label: "Humidity",
                    color: .orbitTeal
                )
                MetricChip(
                    symbol: "snowflake",
                    value: store.climateSubtitle(climateEntity),
                    label: "Air conditioning",
                    color: accent
                )
            }

            HomeStatusRow(
                title: "Bedroom TV",
                subtitle: store.mediaIsAvailable(mediaEntity)
                    ? (store.mediaIsOn(mediaEntity) ? "On" : "Off")
                    : "Unavailable",
                symbol: "tv.fill",
                tint: store.mediaIsOn(mediaEntity) ? accent : .secondary
            )
        }
        .padding(20)
        .orbitGlass(cornerRadius: 30, tint: accent)
    }
}

private struct NoraHomeHeroCard: View {
    @EnvironmentObject private var store: HomeStore
    let showsPrinter: Bool
    let openPrinter: () -> Void

    private var printerStatus: String {
        let black = store.numericValue(for: store.catalog.printerBlackInk)
        let color = store.numericValue(for: store.catalog.printerTriColorInk)

        switch (black, color) {
        case let (black?, color?):
            return "Black \(Int(black))% · Color \(Int(color))%"
        case let (black?, nil):
            return "Black \(Int(black))% · Color unavailable"
        case let (nil, color?):
            return "Black unavailable · Color \(Int(color))%"
        case (nil, nil):
            return "Ink status unavailable"
        }
    }

    private var printerIsAvailable: Bool {
        store.numericValue(for: store.catalog.printerBlackInk) != nil
            || store.numericValue(for: store.catalog.printerTriColorInk) != nil
    }

    private var livingRoomDoorTint: Color {
        guard store.livingRoomBalconyDoorIsAvailable else { return .red }
        return store.livingRoomBalconyDoorIsOpen ? .orbitGold : .orbitTeal
    }

    private var livingRoomDoorSymbol: String {
        guard store.livingRoomBalconyDoorIsAvailable else {
            return "exclamationmark.triangle.fill"
        }
        return store.livingRoomBalconyDoorIsOpen
            ? "door.left.hand.open"
            : "door.left.hand.closed"
    }

    private var livingRoomDoorSubtitle: String {
        guard store.livingRoomBalconyDoorIsAvailable else { return "Unavailable" }
        return store.livingRoomBalconyDoorIsOpen ? "Open" : "Closed and secure"
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("HOME OVERVIEW")
                        .font(.caption2.weight(.bold))
                        .tracking(1.3)
                        .foregroundStyle(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(
                            store.numericValue(for: store.catalog.livingRoomTemperature)
                                .map { String(format: "%.1f", $0) } ?? "—"
                        )
                        .font(.system(size: 54, weight: .medium, design: .rounded))
                        .contentTransition(.numericText())

                        Text("°")
                            .font(.title.weight(.medium))
                            .foregroundStyle(.secondary)
                    }

                    Text("Living room temperature")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "house.fill")
                    .font(.title2)
                    .foregroundStyle(Color.orbitGold)
                    .frame(width: 50, height: 50)
                    .background(Color.orbitGold.opacity(0.19), in: Circle())
            }

            HStack(spacing: 10) {
                MetricChip(
                    symbol: "humidity.fill",
                    value: store.numericValue(for: store.catalog.livingRoomHumidity)
                        .map { "\(Int($0))%" } ?? "—",
                    label: "Living humidity",
                    color: .orbitTeal
                )

                MetricChip(
                    symbol: OrbitSymbols.vacuum,
                    value: store.vacuumBattery.map { "\($0)%" } ?? "—",
                    label: store.vacuumIsAvailable
                        ? store.vacuumState.capitalized
                        : "Vacuum unavailable",
                    color: .orbitIndigo
                )
            }

            if store.masterBedroomEnvironmentIsConfigured {
                HStack(spacing: 10) {
                    MetricChip(
                        symbol: "thermometer.medium",
                        value: store.numericValue(for: store.catalog.masterBedroomTemperature)
                            .map { String(format: "%.1f°", $0) } ?? "—",
                        label: "Master temperature",
                        color: .orbitGold
                    )

                    MetricChip(
                        symbol: "humidity.fill",
                        value: store.numericValue(for: store.catalog.masterBedroomHumidity)
                            .map { "\(Int($0))%" } ?? "—",
                        label: "Master humidity",
                        color: .orbitTeal
                    )
                }
            }

            SensorStatusRow(
                title: "Living Room Balcony Door",
                subtitle: livingRoomDoorSubtitle,
                symbol: livingRoomDoorSymbol,
                tint: livingRoomDoorTint
            )
            .padding(.horizontal, 2)

            if showsPrinter {
                Button {
                    OrbitHaptics.tap()
                    openPrinter()
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "printer.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.orbitPurple)
                            .frame(width: 36, height: 36)
                            .background(Color.orbitPurple.opacity(0.19), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Printer")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Text(printerStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }

                        Spacer(minLength: 4)

                        Circle()
                            .fill(printerIsAvailable ? Color.orbitTeal : Color.red)
                            .frame(width: 8, height: 8)

                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(OrbitPressStyle())
            }

        }
        .padding(20)
        .orbitGlass(cornerRadius: 30, tint: .orbitGold)
    }
}

private struct HomeStatusRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.19), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .layoutPriority(1)
            Spacer()
        }
    }
}

struct PrinterStatusSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                VStack(spacing: 22) {
                    HStack(spacing: 14) {
                        Image(systemName: "printer.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 58, height: 58)
                            .background(Color.orbitPurple.gradient, in: Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text("HP DeskJet 2700 Series")
                                .font(.headline)
                            Text("Live ink levels from Home Assistant")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 12) {
                        PrinterInkLevelCard(
                            title: "Black Ink",
                            level: store.numericValue(for: store.catalog.printerBlackInk),
                            tint: .white
                        )
                        PrinterInkLevelCard(
                            title: "Tri-Color",
                            level: store.numericValue(for: store.catalog.printerTriColorInk),
                            tint: .orbitPurple
                        )
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .navigationTitle("Printer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

private struct PrinterInkLevelCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let level: Double?
    let tint: Color

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var progress: Double {
        min(max((level ?? 0) / 100, 0), 1)
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(
                        OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
                        value: progress
                    )

                Text(level.map { "\(Int($0))%" } ?? "—")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
            }
            .frame(width: 96, height: 96)

            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .orbitGlass(cornerRadius: 25, tint: tint)
    }
}

struct AppleTVSummaryCard: View {
    @EnvironmentObject private var store: HomeStore
    let openPlayer: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var statusText: String {
        store.appleTVState.replacingOccurrences(of: "_", with: " ").capitalized
    }

    var body: some View {
        VStack(spacing: 15) {
            Button {
                OrbitHaptics.tap()
                openPlayer()
            } label: {
                HStack(spacing: 15) {
                    MediaArtworkThumbnail(entityID: store.catalog.appleTV)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text("NOW PLAYING")
                                .font(.caption2.weight(.bold))
                                .tracking(1)
                                .foregroundStyle(.secondary)

                            Circle()
                                .fill(
                                    !store.appleTVIsAvailable
                                        ? Color.red
                                        : (store.appleTVIsOn ? Color.orbitTeal : Color.white.opacity(0.2))
                                )
                                .frame(width: 6, height: 6)
                        }

                        Text(store.appleTVTitle)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text("\(store.appleTVSubtitle) · \(statusText)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.06), in: Circle())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(OrbitPressStyle())

            TimelineView(.periodic(from: .now, by: isPad ? 5 : 1)) { _ in
                if let progress = store.appleTVProgress {
                    ProgressView(value: progress)
                        .tint(.white)
                        .animation(.linear(duration: 0.25), value: progress)
                }
            }

            HStack(spacing: 14) {
                CompactMediaButton(symbol: "backward.end.fill", label: "Previous") {
                    Task { await store.appleTVCommand("media_previous_track") }
                }

                CompactMediaButton(
                    symbol: store.appleTVIsPlaying ? "pause.fill" : "play.fill",
                    label: store.appleTVIsPlaying ? "Pause" : "Play",
                    prominent: true
                ) {
                    Task { await store.appleTVCommand("media_play_pause") }
                }

                CompactMediaButton(symbol: "forward.end.fill", label: "Next") {
                    Task { await store.appleTVCommand("media_next_track") }
                }

                Spacer()

                Button {
                    OrbitHaptics.tap()
                    Task { await store.toggleAppleTVPower() }
                } label: {
                    Image(systemName: "power")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(store.appleTVIsOn ? Color.red : Color.orbitTeal)
                        .frame(width: 40, height: 40)
                }
                .orbitGlassButtonStyle()
                .disabled(!store.appleTVIsAvailable)
            }
            .disabled(!store.appleTVIsAvailable)
        }
        .padding(18)
        .orbitGlass(
            cornerRadius: 27,
            tint: store.appleTVIsPlaying ? .orbitIndigo : .white,
            interactive: true
        )
    }
}

private struct MediaArtworkThumbnail: View {
    @EnvironmentObject private var store: HomeStore
    let entityID: String
    @State private var artwork: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.16), Color.orbitIndigo.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "appletv.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .task(id: store.mediaArtworkPath(for: entityID)) {
            guard let path = store.mediaArtworkPath(for: entityID) else {
                artwork = nil
                return
            }
            artwork = await store.loadArtwork(path: path)
        }
    }
}

struct MediaPlayerSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss

    let entityID: String
    let title: String
    let showsRemote: Bool

    @Environment(\.orbitDesign) private var design
    @State private var volume = 0.5
    @State private var isEditingVolume = false
    @State private var artwork: UIImage?

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var artworkPath: String? {
        store.mediaArtworkPath(for: entityID)
    }

    private var isAlexPC: Bool {
        entityID == store.catalog.alexPCMediaPlayer
    }

    private var displayedSubtitle: String {
        if isAlexPC, let override = store.alexPCStatusOverride {
            return override
        }
        return store.mediaSubtitle(for: entityID)
    }

    private var powerTitle: String {
        if isAlexPC {
            return store.alexPCIsOff ? "Alex's PC is Off" : "Shut Down Alex's PC"
        }
        return store.mediaIsOn(entityID) ? "Turn \(title) Off" : "Turn \(title) On"
    }

    private var usesNovaPhone: Bool { design == .nova && !isPad }
    private var powerIsOn: Bool { isAlexPC ? !store.alexPCIsOff : store.mediaIsOn(entityID) }

    private var powerActionIsEnabled: Bool {
        if isAlexPC {
            return store.alexPCStateIsKnown && !store.alexPCIsOff
        }
        return store.mediaIsAvailable(entityID)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                if let artwork, !isPad {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 72)
                        .opacity(0.28)
                        .scaleEffect(1.35)
                        .ignoresSafeArea()
                        .overlay(Color.black.opacity(0.35).ignoresSafeArea())
                }

                ScrollView {
                    VStack(spacing: 24) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 32, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [.orbitIndigo.opacity(0.45), .orbitPurple.opacity(0.26)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )

                            if let artwork {
                                Image(uiImage: artwork)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Image(
                                    systemName: showsRemote
                                        ? "appletv.fill"
                                        : (isAlexPC ? "desktopcomputer" : "tv.fill")
                                )
                                    .font(.system(size: 64, weight: .light))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 240, height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                        .shadow(color: Color.black.opacity(0.35), radius: 25, y: 14)

                        VStack(spacing: 5) {
                            Text(store.mediaTitle(for: entityID, fallback: title))
                                .font(.title2.weight(.bold))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)

                            Text(displayedSubtitle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        TimelineView(.periodic(from: .now, by: isPad ? 5 : 1)) { _ in
                            VStack(spacing: 8) {
                                ProgressView(value: store.mediaProgress(for: entityID) ?? 0)
                                    .tint(.white)

                                HStack {
                                    Text(formatTime(store.mediaPosition(for: entityID)))
                                    Spacer()
                                    Text(formatTime(store.mediaDuration(for: entityID)))
                                }
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                            }
                        }

                        HStack(spacing: 28) {
                            PlayerButton(symbol: "backward.end.fill", label: "Previous") {
                                Task {
                                    await store.mediaCommand(
                                        "media_previous_track",
                                        entityID: entityID,
                                        friendlyName: title
                                    )
                                }
                            }

                            PlayerButton(
                                symbol: store.mediaIsPlaying(entityID) ? "pause.fill" : "play.fill",
                                label: store.mediaIsPlaying(entityID) ? "Pause" : "Play",
                                prominent: true
                            ) {
                                Task {
                                    await store.mediaCommand(
                                        "media_play_pause",
                                        entityID: entityID,
                                        friendlyName: title
                                    )
                                }
                            }

                            PlayerButton(symbol: "forward.end.fill", label: "Next") {
                                Task {
                                    await store.mediaCommand(
                                        "media_next_track",
                                        entityID: entityID,
                                        friendlyName: title
                                    )
                                }
                            }
                        }
                        .disabled(!store.mediaIsOn(entityID) || !store.mediaIsAvailable(entityID))
                        .opacity(store.mediaIsOn(entityID) && store.mediaIsAvailable(entityID) ? 1 : 0.4)

                        if store.mediaVolume(for: entityID) != nil {
                            HStack(spacing: 13) {
                                Image(systemName: "speaker.fill")
                                    .foregroundStyle(.secondary)

                                Slider(value: $volume, in: 0...1) { editing in
                                    isEditingVolume = editing
                                    if !editing {
                                        Task {
                                            await store.setMediaVolume(
                                                volume,
                                                entityID: entityID,
                                                friendlyName: title
                                            )
                                        }
                                    }
                                }
                                .tint(.white)

                                Image(systemName: "speaker.wave.3.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .padding(16)
                            .orbitGlass(cornerRadius: 23, tint: .white)
                        }

                        Button {
                            OrbitHaptics.tap()
                            Task {
                                if isAlexPC {
                                    await store.shutdownAlexPC()
                                } else {
                                    await store.toggleMediaPower(entityID: entityID, friendlyName: title)
                                }
                            }
                        } label: {
                            Label(powerTitle, systemImage: "power")
                            .font(.headline)
                            .modifier(MediaPowerLabel(isNova: usesNovaPhone, isOn: powerIsOn))
                        }
                        .modifier(MediaPowerButton(isNova: usesNovaPhone, isOn: powerIsOn))
                        .disabled(!powerActionIsEnabled)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 38)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            volume = store.mediaVolume(for: entityID) ?? 0.5
        }
        .onChange(of: store.mediaVolume(for: entityID)) { _, newVolume in
            guard !isEditingVolume, let newVolume else { return }
            volume = newVolume
        }
        .task(id: artworkPath) {
            guard let artworkPath else {
                artwork = nil
                return
            }
            artwork = await store.loadArtwork(path: artworkPath)
        }
    }

    private func formatTime(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "—:—" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Turning off isn't what the player is for, so Nova keeps it as quiet glass
/// instead of a red slab.
private struct MediaPowerLabel: ViewModifier {
    let isNova: Bool
    let isOn: Bool

    func body(content: Content) -> some View {
        if isNova {
            content.novaCapsule(prominent: !isOn)
        } else {
            content.frame(maxWidth: .infinity).frame(height: 54)
        }
    }
}

private struct MediaPowerButton: ViewModifier {
    let isNova: Bool
    let isOn: Bool

    func body(content: Content) -> some View {
        if isNova {
            content.buttonStyle(NovaPressStyle(scale: 0.98))
        } else {
            content
                .orbitGlassButtonStyle(prominent: true)
                .tint(isOn ? Color.red.opacity(0.78) : Color.orbitTeal)
        }
    }
}

private struct PlayerButtonSurface: ViewModifier {
    @Environment(\.orbitDesign) private var design
    let prominent: Bool

    func body(content: Content) -> some View {
        if design == .nova, UIDevice.current.userInterfaceIdiom != .pad {
            content
                .background(Color.white.opacity(prominent ? 0.16 : 0), in: Circle())
                .novaSurface(radius: prominent ? 34 : 25, interactive: true)
        } else {
            content.background(Color.white.opacity(prominent ? 0.17 : 0.055), in: Circle())
        }
    }
}

private struct PlayerButton: View {
    let symbol: String
    let label: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button {
            OrbitHaptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(prominent ? .title2.weight(.bold) : .title3.weight(.semibold))
                .frame(width: prominent ? 68 : 50, height: prominent ? 68 : 50)
                .foregroundStyle(.white)
                .modifier(PlayerButtonSurface(prominent: prominent))
        }
        .buttonStyle(OrbitPressStyle())
        .accessibilityLabel(label)
    }
}

private struct CompactMediaButton: View {
    let symbol: String
    let label: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button {
            OrbitHaptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(prominent ? .headline.weight(.bold) : .subheadline.weight(.semibold))
                .frame(width: prominent ? 45 : 38, height: prominent ? 45 : 38)
                .foregroundStyle(.white)
                .background(prominent ? Color.white.opacity(0.14) : Color.clear, in: Circle())
        }
        .buttonStyle(OrbitPressStyle())
        .accessibilityLabel(label)
    }
}

extension SceneKind {
    var orbitTint: Color {
        switch self {
        case .sleepCool, .dockVacuum, .wholeHomeAllOff:
            Color.orbitIndigo
        case .sleepWarm, .masterAllOff, .momGoodNight:
            Color.orbitGold
        case .allOff, .miaAllOff, .miaGoodNight:
            Color.orbitPurple
        case .cleanBedroom, .cleanLivingRoom, .miaCool, .cleanMiaBedroom:
            Color.orbitTeal
        }
    }
}
