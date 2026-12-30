import SwiftUI
import UIKit

private extension HomeCardID {
    var isClimate: Bool {
        switch self {
        case .masterAC, .livingAC, .sofaAC, .bedroomAC, .miaAC: true
        default: false
        }
    }
}

struct NovaHomeView: View {
    @EnvironmentObject private var store: HomeStore
    /// Reports scrolling so the root can tuck the tab bar away only here.
    @Binding var isScrolling: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var sheet: NovaSheet?
    @State private var searchText = ""
    @State private var searchIsPresented = false
    @FocusState private var searchIsFocused: Bool

    private var isPad: Bool { Nova.isPad }

    /// iPhone only — the iPad kiosk uses `NovaKioskView`.
    private var layout: HomeLayout {
        store.homeLayout(for: store.selectedProfile)
    }

    private var devices: NovaDevices { NovaDevices(store: store) { sheet = $0 } }

    /// On Home only the air conditioners are large tiles.
    private var favoriteDevices: [NovaDevice] {
        devices.visibleFavorites(layout.favoriteCards).map { card in
            var device = devices.favorite(card)
            device.isWide = card.isClimate
            return device
        }
    }

    private var activeFavoriteCount: Int {
        favoriteDevices.filter { $0.isActive && $0.isAvailable }.count
    }

    private var homeEnergy: Double {
        guard !favoriteDevices.isEmpty else { return 0.3 }
        return min(Double(activeFavoriteCount) / Double(max(favoriteDevices.count, 1)) * 1.6, 1)
    }

    private var hasQuery: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                NovaBackground(energy: homeEnergy)
                    .animation(reduced ? nil : .easeInOut(duration: 1.2), value: homeEnergy)

                ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            if searchIsPresented {
                                searchBar
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }

                            NovaStage(profile: store.selectedProfile, showsReading: layout.showsOverview) {
                                sheet = $0
                            }
                            .novaAppear(0)

                            if hasQuery {
                                QuickSearchPanel(query: searchText, select: openSearchDestination)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }

                            phoneSections

                            if store.isDemoMode {
                                DemoBanner()
                                    .novaAppear(6)
                            }

                            if let lastUpdated = store.lastUpdated {
                                Label(
                                    "Updated \(lastUpdated.formatted(.relative(presentation: .named)))",
                                    systemImage: "clock"
                                )
                                .font(.caption)
                                .foregroundStyle(Color.white.opacity(0.40))
                                .frame(maxWidth: .infinity)
                                .padding(.bottom, 8)
                            }
                        }
                        .background {
                            GeometryReader { inner in
                                Color.clear.preference(
                                    key: NovaPullOffsetKey.self,
                                    value: inner.frame(in: .named("nova-home-scroll")).minY
                                )
                            }
                        }
                        .padding(.horizontal, Nova.classicGutter)
                        .padding(.top, 0)
                        .padding(.bottom, 110)
                    }
                    .coordinateSpace(name: "nova-home-scroll")
                    .scrollIndicators(.hidden)
                    .modifier(NovaScrollPhaseReporter(isScrolling: $isScrolling))
            }
            .environment(\.novaClassic, true)
            .toolbar(.hidden, for: .navigationBar)
            .onPreferenceChange(NovaPullOffsetKey.self) { offset in
                guard offset > 54, !searchIsPresented else { return }
                OrbitHaptics.selection()
                withAnimation(Nova.spring(reduced) ?? Nova.fade) {
                    searchIsPresented = true
                }
                Task { @MainActor in searchIsFocused = true }
            }
            .animation(Nova.spring(reduced) ?? Nova.fade, value: searchIsPresented)
            .animation(Nova.snappy(reduced) ?? Nova.fade, value: hasQuery)
        }
        .novaSheets($sheet)
    }

    // MARK: iPhone

    @ViewBuilder
    private var phoneSections: some View {
        if !favoriteDevices.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                NovaSectionHeader(title: "Favorites") {
                    NovaCountBadge(
                        text: activeFavoriteCount == 0 ? "All off" : "\(activeFavoriteCount) on",
                        tint: activeFavoriteCount == 0 ? Nova.secondaryText : .orbitTeal
                    )
                }
                NovaTileGrid(devices: favoriteDevices)
            }
            .novaAppear(2)
        }

        // Alex-only: his own DIY Find My trackers (privacy rule).
        if store.selectedProfile == .alex, !store.alexTrackers.isEmpty {
            TrackersBanner { sheet = .trackers }
                .novaAppear(3)
        }

        // Apple TV at the bottom of Home, only while it's on.
        if layout.showsAppleTVPlayer, store.appleTVIsOn {
            NovaNowPlayingCard {
                sheet = .media(entityID: store.catalog.appleTV, title: "Apple TV", showsRemote: false)
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }

    // MARK: Search

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Nova.secondaryText)
            TextField("Search rooms, devices and scenes", text: $searchText)
                .focused($searchIsFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(.white)
            Button {
                closeSearch()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Nova.secondaryText)
            }
            .accessibilityLabel("Close search")
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .novaSurface(radius: 25, tint: .orbitIndigo, interactive: true)
    }

    private func closeSearch() {
        searchText = ""
        searchIsFocused = false
        withAnimation(Nova.spring(reduced) ?? Nova.fade) {
            searchIsPresented = false
        }
    }

    private func openSearchDestination(_ destination: OrbitSearchDestination) {
        closeSearch()
        switch destination {
        case .room(let room): sheet = .room(room)
        case .climate(let entityID, let title): sheet = .climate(entityID: entityID, title: title)
        case .media(let entityID, let title, let showsRemote):
            sheet = .media(entityID: entityID, title: title, showsRemote: showsRemote)
        case .vacuum: sheet = .vacuum
        case .printer: sheet = .printer
        case .bambuPrinter: sheet = .bambuPrinter
        case .lamps: Task { await store.toggleLamps() }
        case .leds: sheet = .leds
        case .tableLEDs: sheet = .tableLEDs
        case .scene(let scene): Task { await store.runScene(scene) }
        case .settings(let destination):
            sheet = destination == .energy ? .energy : .settings(destination)
        }
    }
}

private struct NovaScrollPhaseReporter: ViewModifier {
    @Binding var isScrolling: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, phase in
                let scrolling = phase == .interacting || phase == .decelerating
                if scrolling != isScrolling { isScrolling = scrolling }
            }
        } else {
            content
        }
    }
}

private struct NovaPullOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

func novaGreeting(_ date: Date = .now) -> String {
    switch Calendar.current.component(.hour, from: date) {
    case 5..<12: "Good morning"
    case 12..<18: "Good afternoon"
    default: "Good evening"
    }
}

func novaRelativeAge(from start: Date, to end: Date) -> String {
    let seconds = max(Int(end.timeIntervalSince(start)), 0)
    switch seconds {
    case 0..<60: return "just now"
    case 60..<3_600: return "\(seconds / 60) min ago"
    case 3_600..<86_400:
        let hours = seconds / 3_600
        return "\(hours) hr\(hours == 1 ? "" : "s") ago"
    default:
        let days = seconds / 86_400
        return "\(days) day\(days == 1 ? "" : "s") ago"
    }
}

@MainActor
func novaWeather(_ store: HomeStore) -> (symbol: String, state: String) {
    let raw = store.state(for: store.catalog.weather)?.state
    let symbol: String = switch raw {
    case "sunny": "sun.max.fill"
    case "clear-night": "moon.stars.fill"
    case "rainy", "pouring": "cloud.rain.fill"
    case "cloudy": "cloud.fill"
    case "unknown", "unavailable", nil: "exclamationmark.triangle.fill"
    default: "cloud.sun.fill"
    }
    guard let raw, !["unknown", "unavailable"].contains(raw) else { return (symbol, "Unavailable") }
    return (symbol, raw.replacingOccurrences(of: "-", with: " ").capitalized)
}

// MARK: - iPhone stage

/// Greeting, then one card holding the room reading and every sensor the
/// OG hero card showed, laid out as a tidy two-column list.
private struct NovaStage: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    let profile: HouseholdProfile
    let showsReading: Bool
    let present: (NovaSheet) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                NovaConnectionBadge(phase: store.connectionPhase)
                    .reconnectsOnTap()
                Spacer(minLength: 4)
                NovaIconButton(symbol: "bolt.fill", tint: .orbitGold, label: "Energy dashboard") {
                    present(.energy)
                }
            }

            Text("\(novaGreeting()), \(profile.displayName)")
                .font(.system(size: 28, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            if showsReading {
                card
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    NovaEyebrow(text: eyebrow)
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(temperature.map { String(format: "%.1f", $0) } ?? "—")
                            .font(Nova.display(58, weight: .thin))
                            .monospacedDigit()
                            .contentTransition(reduced ? .identity : .numericText())
                        Text("°")
                            .font(Nova.display(30, weight: .thin))
                            .foregroundStyle(Nova.secondaryText)
                    }
                    .foregroundStyle(.white)
                }
                Spacer(minLength: 8)
                trailingMark
            }
            .accessibilityElement(children: .combine)

            Rectangle()
                .fill(Nova.hairline)
                .frame(height: 1)

            NovaBentoLayout(minimumColumnWidth: 120, maximumColumns: 2, spacing: 8) {
                readings
            }
        }
        .animation(Nova.spring(reduced) ?? Nova.fade, value: temperature)
    }

    private var eyebrow: String {
        switch profile {
        case .alex: "Alex's bedroom"
        case .mia: "Mia's bedroom"
        case .nora: "Living room"
        case .theo: theoUsesMaster ? "Master bedroom" : "Living room"
        }
    }

    /// Theo's day centres on the master bedroom, so its reading leads his
    /// Home whenever the master sensors are mapped.
    private var theoUsesMaster: Bool {
        profile == .theo && store.masterBedroomEnvironmentIsConfigured
    }

    private var temperature: Double? {
        switch profile {
        case .alex: store.temperature
        case .mia: store.numericValue(for: store.catalog.miaTemperature)
        case .nora: store.numericValue(for: store.catalog.livingRoomTemperature)
        case .theo:
            store.numericValue(
                for: theoUsesMaster ? store.catalog.masterBedroomTemperature : store.catalog.livingRoomTemperature
            )
        }
    }

    @ViewBuilder
    private var trailingMark: some View {
        switch profile {
        case .alex:
            let weather = novaWeather(store)
            VStack(alignment: .trailing, spacing: 4) {
                Image(systemName: weather.symbol)
                    .font(.system(size: 34))
                    .symbolRenderingMode(.multicolor)
                    .contentTransition(.symbolEffect(.replace))
                Text(weather.state)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Nova.secondaryText)
            }
        case .mia:
            NovaGlyph(symbol: "bed.double.fill", tint: .orbitPurple, size: 46, filled: true)
        case .nora, .theo:
            NovaGlyph(
                symbol: theoUsesMaster ? "bed.double.fill" : "house.fill",
                tint: .orbitGold,
                size: 46,
                filled: true
            )
        }
    }

    // Readings — the same data as the OG hero cards.

    @ViewBuilder
    private var readings: some View {
        let catalog = store.catalog
        switch profile {
        case .alex:
            NovaReading(symbol: "humidity.fill", value: store.humidity.map { "\(Int($0))%" } ?? "—", label: "Humidity", tint: .orbitTeal)
            NovaReading(symbol: "sun.max.fill", value: store.illuminance.map { "\(Int($0)) lx" } ?? "—", label: "Light", tint: .orbitGold)
            door(label: "Balcony door", isAvailable: store.balconyDoorIsAvailable, isOpen: store.balconyDoorIsOpen)
            TimelineView(.periodic(from: .now, by: 60)) { context in
                NovaReading(
                    symbol: !store.bedroomPresenceIsAvailable
                        ? "exclamationmark.triangle.fill"
                        : (store.bedroomPresenceIsDetected ? "person.fill" : "person"),
                    value: store.bedroomPresenceIsAvailable
                        ? (store.bedroomPresenceIsDetected ? "Occupied" : "Empty")
                        : "Unavailable",
                    label: store.bedroomPresenceLastChanged
                        .map { "Presence · \(novaRelativeAge(from: $0, to: context.date))" } ?? "Presence",
                    tint: store.bedroomPresenceIsAvailable
                        ? (store.bedroomPresenceIsDetected ? .orbitIndigo : .orbitTeal)
                        : .red
                )
            }
            NavigationLink {
                FamilyPresenceDetailView()
            } label: {
                NovaReading(
                    symbol: "house.and.flag.fill",
                    value: "\(store.familyHomeCount) of \(store.familyPersonEntities.count) home",
                    label: "Family · tap to view locations",
                    tint: store.familyHomeCount == store.familyPersonEntities.count ? .orbitTeal : .orbitGold,
                    showsChevron: true
                )
            }
            .buttonStyle(NovaPressStyle(scale: 0.98))
            .novaSpan(2)

        case .mia:
            NovaReading(
                symbol: "humidity.fill",
                value: store.numericValue(for: catalog.miaHumidity).map { "\(Int($0))%" } ?? "—",
                label: "Humidity",
                tint: .orbitTeal
            )
            NovaReading(
                symbol: "tv.fill",
                value: store.mediaIsAvailable(catalog.miaTV)
                    ? (store.mediaIsOn(catalog.miaTV) ? "On" : "Off")
                    : "Unavailable",
                label: "Bedroom TV",
                tint: store.mediaIsOn(catalog.miaTV) ? .orbitPurple : Nova.secondaryText
            )
            NovaReading(
                symbol: "snowflake",
                value: store.climateSubtitle(catalog.miaAC),
                label: "Air conditioning",
                tint: .orbitPurple
            )
            .novaSpan(2)

        case .theo where theoUsesMaster:
            NovaReading(
                symbol: "humidity.fill",
                value: store.numericValue(for: catalog.masterBedroomHumidity).map { "\(Int($0))%" } ?? "—",
                label: "Master humidity",
                tint: .orbitTeal
            )
            NovaReading(
                symbol: "snowflake",
                value: store.climateSubtitle(catalog.masterBedroomAC),
                label: "Master AC",
                tint: .orbitIndigo
            )
            NovaReading(
                symbol: "thermometer.medium",
                value: store.numericValue(for: catalog.livingRoomTemperature)
                    .map { String(format: "%.1f°", $0) } ?? "—",
                label: "Living temperature",
                tint: .orbitGold
            )
            NovaReading(
                symbol: "humidity.fill",
                value: store.numericValue(for: catalog.livingRoomHumidity).map { "\(Int($0))%" } ?? "—",
                label: "Living humidity",
                tint: .orbitTeal
            )
            door(
                label: "Living balcony door",
                isAvailable: store.livingRoomBalconyDoorIsAvailable,
                isOpen: store.livingRoomBalconyDoorIsOpen
            )
            NovaReading(
                symbol: OrbitSymbols.vacuum,
                value: store.vacuumBattery.map { "\($0)%" } ?? "—",
                label: store.vacuumIsAvailable ? "S40 Pro · \(store.vacuumState.capitalized)" : "Vacuum unavailable",
                tint: .orbitIndigo
            )

        case .nora, .theo:
            NovaReading(
                symbol: "humidity.fill",
                value: store.numericValue(for: catalog.livingRoomHumidity).map { "\(Int($0))%" } ?? "—",
                label: "Living humidity",
                tint: .orbitTeal
            )
            door(
                label: "Living balcony door",
                isAvailable: store.livingRoomBalconyDoorIsAvailable,
                isOpen: store.livingRoomBalconyDoorIsOpen
            )
            if store.masterBedroomEnvironmentIsConfigured {
                NovaReading(
                    symbol: "thermometer.medium",
                    value: store.numericValue(for: catalog.masterBedroomTemperature)
                        .map { String(format: "%.1f°", $0) } ?? "—",
                    label: "Master temperature",
                    tint: .orbitGold
                )
                NovaReading(
                    symbol: "humidity.fill",
                    value: store.numericValue(for: catalog.masterBedroomHumidity)
                        .map { "\(Int($0))%" } ?? "—",
                    label: "Master humidity",
                    tint: .orbitTeal
                )
            }
            NovaReading(
                symbol: OrbitSymbols.vacuum,
                value: store.vacuumBattery.map { "\($0)%" } ?? "—",
                label: store.vacuumIsAvailable ? "S40 Pro · \(store.vacuumState.capitalized)" : "Vacuum unavailable",
                tint: .orbitIndigo
            )
            .novaSpan(profile == .nora ? 1 : 2)
            if profile == .nora {
                Button {
                    OrbitHaptics.tap()
                    present(.printer)
                } label: {
                    NovaReading(
                        symbol: "printer.fill",
                        value: printerValue,
                        label: "Printer ink",
                        tint: printerIsAvailable ? .orbitPurple : .red,
                        showsChevron: true
                    )
                }
                .buttonStyle(NovaPressStyle(scale: 0.98))
                .accessibilityHint("Opens printer ink levels")
            }
        }
    }

    private func door(label: String, isAvailable: Bool, isOpen: Bool) -> some View {
        NovaReading(
            symbol: isAvailable
                ? (isOpen ? "door.left.hand.open" : "door.left.hand.closed")
                : "exclamationmark.triangle.fill",
            value: isAvailable ? (isOpen ? "Open" : "Closed") : "Unavailable",
            label: label,
            tint: isAvailable ? (isOpen ? .orbitGold : .orbitTeal) : .red
        )
    }

    private var printerIsAvailable: Bool {
        store.numericValue(for: store.catalog.printerBlackInk) != nil
            || store.numericValue(for: store.catalog.printerTriColorInk) != nil
    }

    private var printerValue: String {
        let black = store.numericValue(for: store.catalog.printerBlackInk).map { "\(Int($0))" }
        let color = store.numericValue(for: store.catalog.printerTriColorInk).map { "\(Int($0))" }
        guard black != nil || color != nil else { return "Unavailable" }
        return "\(black ?? "—") · \(color ?? "—")%"
    }
}

/// One sensor line inside the Home card.
private struct NovaReading: View {
    let symbol: String
    let value: String
    let label: String
    let tint: Color
    var showsChevron = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: 10) {
            NovaGlyph(symbol: symbol, tint: tint, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .contentTransition(reduced ? .identity : .numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Nova.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.white.opacity(0.40))
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(Nova.spring(reduced) ?? Nova.fade, value: value)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Now playing

struct NovaNowPlayingCard: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    let open: () -> Void
    @State private var artwork: UIImage?

    private var statusText: String {
        store.appleTVState.replacingOccurrences(of: "_", with: " ").capitalized
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                OrbitHaptics.tap()
                open()
            } label: {
                HStack(spacing: 14) {
                    artworkView
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            NovaEyebrow(text: "Now playing")
                            Circle()
                                .fill(!store.appleTVIsAvailable ? Color.red : (store.appleTVIsOn ? Color.orbitTeal : Color.white.opacity(0.2)))
                                .frame(width: 6, height: 6)
                        }
                        Text(store.appleTVTitle)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .contentTransition(.interpolate)
                        Text("\(store.appleTVSubtitle) · \(statusText)")
                            .font(.caption)
                            .foregroundStyle(Nova.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Nova.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(NovaPressStyle(scale: 0.98))
            .accessibilityLabel("Apple TV, \(store.appleTVTitle)")
            .accessibilityHint("Opens the player")

            TimelineView(.periodic(from: .now, by: Nova.isPad ? 5 : 1)) { _ in
                if let progress = store.appleTVProgress {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule()
                                .fill(Color.white)
                                .frame(width: proxy.size.width * min(max(progress, 0), 1))
                        }
                    }
                    .frame(height: 4)
                    .animation(.linear(duration: 0.25), value: progress)
                    .accessibilityHidden(true)
                }
            }

            HStack(spacing: 12) {
                NovaTransportButton(symbol: "backward.fill", label: "Previous") {
                    Task { await store.appleTVCommand("media_previous_track") }
                }
                NovaTransportButton(
                    symbol: store.appleTVIsPlaying ? "pause.fill" : "play.fill",
                    label: store.appleTVIsPlaying ? "Pause" : "Play",
                    prominent: true
                ) {
                    Task { await store.appleTVCommand("media_play_pause") }
                }
                NovaTransportButton(symbol: "forward.fill", label: "Next") {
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
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(NovaPressStyle(scale: 0.9))
                .accessibilityLabel(store.appleTVIsOn ? "Turn Apple TV off" : "Turn Apple TV on")
                .disabled(!store.appleTVIsAvailable)
            }
            .disabled(!store.appleTVIsAvailable)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if let artwork, !Nova.isPad {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 40)
                    .opacity(0.45)
                    .overlay(Color.black.opacity(0.35))
                    .clipShape(RoundedRectangle(cornerRadius: Nova.Radius.card, style: .continuous))
                    .transition(.opacity)
            }
        }
        .novaSurface(
            radius: Nova.Radius.card,
            tint: store.appleTVIsPlaying ? .orbitIndigo : nil,
            tintStrength: 0.14,
            interactive: true
        )
        .animation(Nova.fade, value: artwork != nil)
        .task(id: store.mediaArtworkPath(for: store.catalog.appleTV)) {
            guard let path = store.mediaArtworkPath(for: store.catalog.appleTV) else {
                artwork = nil
                return
            }
            artwork = await store.loadArtwork(path: path)
        }
    }

    private var artworkView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), Color.orbitIndigo.opacity(0.35)],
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
        .frame(width: 62, height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
    }
}

private struct NovaTransportButton: View {
    let symbol: String
    let label: String
    var prominent = false
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            OrbitHaptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(prominent ? .title3.weight(.bold) : .subheadline.weight(.semibold))
                .foregroundStyle(prominent ? Nova.darkInk : .white)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: taps)
                .frame(width: prominent ? 50 : 42, height: prominent ? 50 : 42)
                .background(prominent ? Color.white : Color.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(NovaPressStyle(scale: 0.88))
        .accessibilityLabel(label)
    }
}
