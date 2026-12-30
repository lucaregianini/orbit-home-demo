import SwiftUI
import UIKit

// MARK: - iPad kiosk shell

/// The wall kiosk: a compact navigation rail with Home, Rooms (the 3D floor
/// plan and room pages), Scenes and Settings. Home is built to fit one screen
/// so every favorite is a single tap from across the room.
struct NovaKioskView: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var selection: AppTab = .home

    var body: some View {
        HStack(spacing: 0) {
            NovaKioskRail(selection: $selection)
                .frame(width: 92)
                .zIndex(2)

            ZStack {
                switch selection {
                case .home: NovaKioskHome()
                case .rooms: NovaRoomsView()
                case .scenes: NovaScenesView()
                case .settings: NovaSettingsView()
                }
            }
            .id(selection)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: selection)
        .background(Nova.canvas.ignoresSafeArea())
    }
}

private struct NovaKioskRail: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.orbitPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Binding var selection: AppTab
    @Namespace private var highlight

    var body: some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [palette.accent, palette.secondaryGlow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 46, height: 46)
                .overlay {
                    Image(systemName: "house.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.bottom, 18)
                .accessibilityHidden(true)

            ForEach(AppTab.allCases) { tab in
                let isSelected = selection == tab
                Button {
                    guard !isSelected else { return }
                    OrbitHaptics.selection()
                    selection = tab
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .frame(height: 22)
                        Text(tab.title)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(isSelected ? Nova.darkInk : Color.white.opacity(0.62))
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.white)
                                .matchedGeometryEffect(id: "rail", in: highlight)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(NovaPressStyle(scale: 0.95))
                .animation(reduced ? nil : .easeOut(duration: 0.2), value: selection)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Spacer(minLength: 12)

            // Home Assistant connection, sized to read from across the room.
            VStack(spacing: 6) {
                Image(systemName: store.connectionPhase.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(connectionTint)
                    .frame(width: 40, height: 40)
                    .background(connectionTint.opacity(0.16), in: Circle())
                Text(store.connectionPhase.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(connectionTint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("Home Assistant")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Nova.tertiaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let lastUpdated = store.lastUpdated {
                    Text(lastUpdated.formatted(.dateTime.hour().minute()))
                        .font(.system(size: 9, weight: .medium).monospacedDigit())
                        .foregroundStyle(Nova.tertiaryText)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Home Assistant \(store.connectionPhase.title)")
            .reconnectsOnTap()
        }
        .padding(.horizontal, 10)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .frame(maxHeight: .infinity)
        .background(Nova.raised.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle().fill(Nova.hairline).frame(width: 1).ignoresSafeArea()
        }
    }

    private var connectionTint: Color {
        switch store.connectionPhase {
        case .connected: .orbitTeal
        case .demo: .orbitPurple
        case .connecting, .reconnecting: .orbitGold
        case .unavailable: .red
        }
    }
}

// MARK: - Kiosk Home

/// One page: household readings and door security on top, then every
/// favorite as a one-tap control. Pull down to search, as in OG. Built for
/// the iPadOS 17 kiosk: opaque surfaces and no entrance or ambient motion.
private struct NovaKioskHome: View {
    @EnvironmentObject private var store: HomeStore
    @State private var sheet: NovaSheet?
    @State private var searchText = ""
    @State private var searchIsPresented = false
    @FocusState private var searchIsFocused: Bool

    private var layout: HomeLayout { store.householdHomeLayout }
    private var devices: NovaDevices { NovaDevices(store: store) { sheet = $0 } }

    private var favoriteDevices: [NovaDevice] {
        devices.visibleFavorites(layout.favoriteCards).map(devices.favorite)
    }

    private var activeCount: Int {
        favoriteDevices.filter { $0.isActive && $0.isAvailable }.count
    }

    var body: some View {
        GeometryReader { page in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if searchIsPresented {
                    searchBar
                    if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        QuickSearchPanel(query: searchText, select: route)
                    }
                }

                NovaKioskHeader(energy: { sheet = .energy })

                // Always side by side, sharing one height; the climate card
                // gives up width so the doors fit on every kiosk size.
                HStack(alignment: .top, spacing: 12) {
                    NovaKioskReadings()
                    NovaKioskDoors()
                        .frame(width: 290)
                }
                .fixedSize(horizontal: false, vertical: true)

                if store.isDemoMode {
                    DemoBanner()
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        NovaEyebrow(text: "Favorites")
                        Spacer()
                        NovaCountBadge(
                            text: activeCount == 0 ? "All off" : "\(activeCount) on",
                            tint: activeCount == 0 ? Nova.secondaryText : .orbitTeal
                        )
                    }
                    favoritesGrid(width: min(page.size.width, 1_280) - 56)
                }
                // Favorites take whatever height is left, so the page is full.
                .frame(maxHeight: .infinity, alignment: .top)

                // Full-width, and only while the Apple TV is on.
                if layout.showsAppleTVPlayer, store.appleTVIsOn {
                    NovaKioskNowPlaying {
                        sheet = .media(entityID: store.catalog.appleTV, title: "Apple TV", showsRemote: false)
                    }
                }

                if let lastUpdated = store.lastUpdated {
                    Label("Updated \(lastUpdated.formatted(.relative(presentation: .named)))", systemImage: "clock")
                        .font(.caption)
                        .foregroundStyle(Nova.tertiaryText)
                }
            }
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: NovaKioskPullKey.self,
                        value: proxy.frame(in: .named("nova-kiosk-scroll")).minY
                    )
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .padding(.bottom, 22)
            .frame(maxWidth: 1_280)
            .frame(minHeight: page.size.height, alignment: .top)
            .frame(maxWidth: .infinity)
        }
        .coordinateSpace(name: "nova-kiosk-scroll")
        .scrollIndicators(.hidden)
        .onPreferenceChange(NovaKioskPullKey.self) { offset in
            guard offset > 54, !searchIsPresented else { return }
            searchIsPresented = true
            Task { @MainActor in searchIsFocused = true }
        }
        }
        .background { NovaBackground(energy: min(Double(activeCount) / 6, 1)) }
        .novaSheets($sheet)
    }

    /// Rows stretch to share the free height (64–140 pt each).
    private func favoritesGrid(width: CGFloat) -> some View {
        let columns = max(2, min(5, Int((width + 10) / 230)))
        let rows = stride(from: 0, to: favoriteDevices.count, by: columns).map {
            Array(favoriteDevices[$0..<min($0 + columns, favoriteDevices.count)])
        }
        return VStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(spacing: 10) {
                    ForEach(rows[index]) { device in
                        NovaChip(device: device)
                    }
                    ForEach(0..<(columns - rows[index].count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
                .frame(minHeight: 64, maxHeight: 140)
            }
        }
    }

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
        .frame(height: 52)
        .novaSurface(radius: 26, tint: .orbitIndigo)
    }

    private func closeSearch() {
        searchText = ""
        searchIsFocused = false
        searchIsPresented = false
    }

    private func route(_ destination: OrbitSearchDestination) {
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

private struct NovaKioskPullKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct NovaKioskHeader: View {
    @EnvironmentObject private var store: HomeStore
    let energy: () -> Void

    /// Condition plus the outside temperature and humidity HA reports.
    private var weatherLine: some View {
        let weather = novaWeather(store)
        let attributes = store.state(for: store.catalog.weather)?.attributes
        let outside = attributes?["temperature"]?.doubleValue
        let humidity = attributes?["humidity"]?.doubleValue
        return HStack(spacing: 14) {
            Label(weather.state, systemImage: weather.symbol)
                .symbolRenderingMode(.multicolor)
            if let outside {
                Label("\(String(format: "%.0f", outside))° outside", systemImage: "thermometer.medium")
            }
            if let humidity {
                Label("\(Int(humidity))% humidity", systemImage: "humidity")
            }
        }
        .font(.headline)
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    NovaEyebrow(text: context.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(novaGreeting(context.date))
                            .font(.largeTitle.weight(.bold))
                            .tracking(-0.6)
                            .foregroundStyle(.white)
                        Text(context.date.formatted(.dateTime.hour().minute()))
                            .font(.title2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Nova.secondaryText)
                    }
                    weatherLine
                        .padding(.top, 2)
                }
                Spacer(minLength: 12)
                NovaKioskAction(title: "Energy", symbol: "bolt.fill", tint: .orbitGold, action: energy)
            }
        }
    }
}

/// Home climate: every room's temperature and humidity side by side, with
/// how many air conditioners are running.
private struct NovaKioskReadings: View {
    @EnvironmentObject private var store: HomeStore

    private var climateSummary: String {
        let catalog = store.catalog
        let ids = [catalog.livingRoomAC, catalog.sofaAC, catalog.masterBedroomAC, catalog.bedroomAC, catalog.miaAC]
        let available = ids.filter(store.climateIsAvailable)
        return "\(available.filter(store.climateIsOn).count) of \(available.count) ACs on"
    }

    private var rooms: [(name: String, temperature: Double?, humidity: Double?)] {
        let catalog = store.catalog
        var list: [(name: String, temperature: Double?, humidity: Double?)] = [
            ("Living room", store.numericValue(for: catalog.livingRoomTemperature), store.numericValue(for: catalog.livingRoomHumidity)),
            ("Alex's bedroom", store.numericValue(for: catalog.bedroomTemperature), store.numericValue(for: catalog.bedroomHumidity)),
            ("Mia's bedroom", store.numericValue(for: catalog.miaTemperature), store.numericValue(for: catalog.miaHumidity))
        ]
        if store.masterBedroomEnvironmentIsConfigured {
            list.append(("Master bedroom", store.numericValue(for: catalog.masterBedroomTemperature), store.numericValue(for: catalog.masterBedroomHumidity)))
        }
        list.append(("Laundry room", store.numericValue(for: catalog.laundryTemperature), store.numericValue(for: catalog.laundryHumidity)))
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                NovaEyebrow(text: "Home climate")
                Spacer()
                Label(climateSummary, systemImage: "air.conditioner.horizontal")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.orbitTeal)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(rooms.enumerated()), id: \.offset) { index, room in
                    if index > 0 {
                        Rectangle()
                            .fill(Nova.hairline)
                            .frame(width: 1)
                            .padding(.vertical, 4)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(room.temperature.map { String(format: "%.1f°", $0) } ?? "—")
                            .font(Nova.display(30, weight: .light))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Label(room.humidity.map { "\(Int($0))%" } ?? "—", systemImage: "humidity.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.orbitTeal)
                        Text(room.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Nova.secondaryText)
                            .lineLimit(2, reservesSpace: true)
                            .minimumScaleFactor(0.85)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, index == 0 ? 0 : 10)
                    .padding(.trailing, 6)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .novaSurface(radius: Nova.Radius.card, tint: .orbitTeal)
    }
}

/// The balcony doors, separate from the climate readings, as in OG.
private struct NovaKioskDoors: View {
    @EnvironmentObject private var store: HomeStore

    private var doorWarningCount: Int {
        (store.balconyDoorIsOpen ? 1 : 0) + (store.livingRoomBalconyDoorIsOpen ? 1 : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: doorWarningCount == 0 ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(doorWarningCount == 0 ? Color.orbitTeal : Color.orbitGold)
                Text(doorWarningCount == 0
                    ? "All monitored doors are secure"
                    : "\(doorWarningCount) monitored door\(doorWarningCount == 1 ? "" : "s") open")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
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
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .novaSurface(radius: Nova.Radius.card, tint: doorWarningCount == 0 ? .orbitTeal : .orbitGold)
    }
}

/// Apple TV as one full-width bar so it never sits alone in a half-empty row.
private struct NovaKioskNowPlaying: View {
    @EnvironmentObject private var store: HomeStore
    let open: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button {
                OrbitHaptics.tap()
                open()
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "appletv.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(Color.orbitIndigo.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        NovaEyebrow(text: "Now playing · Apple TV")
                        Text(store.appleTVTitle)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(store.appleTVSubtitle)
                            .font(.caption)
                            .foregroundStyle(Nova.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(NovaPressStyle(scale: 0.99))
            .accessibilityHint("Opens the player")

            transport("backward.fill", label: "Previous") {
                Task { await store.appleTVCommand("media_previous_track") }
            }
            transport(store.appleTVIsPlaying ? "pause.fill" : "play.fill", label: store.appleTVIsPlaying ? "Pause" : "Play", prominent: true) {
                Task { await store.appleTVCommand("media_play_pause") }
            }
            transport("forward.fill", label: "Next") {
                Task { await store.appleTVCommand("media_next_track") }
            }
            transport("power", label: "Turn Apple TV off", tint: .red) {
                Task { await store.toggleAppleTVPower() }
            }
        }
        .padding(14)
        .novaSurface(radius: Nova.Radius.card, tint: .orbitIndigo)
        .disabled(!store.appleTVIsAvailable)
    }

    private func transport(
        _ symbol: String,
        label: String,
        prominent: Bool = false,
        tint: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            OrbitHaptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(prominent ? Nova.darkInk : tint)
                .frame(width: 50, height: 50)
                .background(prominent ? Color.white : Color.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(NovaPressStyle(scale: 0.9))
        .accessibilityLabel(label)
    }
}

private struct NovaKioskAction: View {
    let title: String
    let symbol: String
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button {
            OrbitHaptics.tap()
            action()
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Color.white.opacity(0.07), in: Capsule())
                .overlay(Capsule().strokeBorder(Nova.hairline))
                .contentShape(Capsule())
        }
        .buttonStyle(NovaPressStyle(scale: 0.95))
    }
}

/// Compact light-up control: the kiosk's favorites grid.
struct NovaChip: View {
    let device: NovaDevice
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var taps = 0

    private var isLit: Bool { device.isActive && device.isAvailable }
    private var foreground: Color { isLit ? device.tint.novaForeground : .white }

    var body: some View {
        HStack(spacing: 9) {
            Button {
                taps += 1
                OrbitHaptics.tap()
                (device.iconAction ?? device.action)()
            } label: {
                Image(systemName: device.isAvailable ? device.symbol : "wifi.slash")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isLit ? device.tint : (device.isAvailable ? device.tint : .red))
                    .frame(width: 40, height: 40)
                    .background(
                        isLit ? AnyShapeStyle(Color.white.opacity(0.92)) : AnyShapeStyle(device.tint.opacity(0.15)),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .symbolEffect(.bounce, value: taps)
            }
            .buttonStyle(NovaPressStyle(scale: 0.88))
            .accessibilityLabel(device.iconAction == nil ? "\(device.title), \(device.subtitle)" : "Toggle \(device.title)")

            Button {
                taps += 1
                OrbitHaptics.tap()
                device.action()
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(device.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(foreground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(device.subtitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isLit ? foreground.opacity(0.75) : Nova.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(device.title), \(device.subtitle)")
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .leading)
        .background(
            isLit ? AnyShapeStyle(device.tint) : AnyShapeStyle(Color.white.opacity(0.05)),
            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
        )
        .opacity(device.isAvailable ? 1 : 0.6)
        .animation(Nova.lightUp(reduced) ?? Nova.fade, value: isLit)
    }
}

