import AppKit
import SwiftUI

/// Where the panel is: the home page, a room, or one AC.
enum PanelRoute: Equatable {
    case room(HomeRoom)
    case climate(entityID: String, title: String)
    case printer
    case led(LEDTarget)
}

struct PanelView: View {
    @EnvironmentObject private var store: MacHomeStore
    /// Back stack: the last element is the page on screen, empty = home.
    @State private var path: [PanelRoute]
    @State private var contentHeight: CGFloat = 420

    init(initialRoute: PanelRoute? = nil) {
        _path = State(initialValue: initialRoute.map { [$0] } ?? [])
    }

    /// Setting a route pushes it; setting nil pops one level (the ‹ button).
    private var route: Binding<PanelRoute?> {
        Binding(
            get: { path.last },
            set: { newValue in
                if let newValue {
                    path.append(newValue)
                } else if !path.isEmpty {
                    path.removeLast()
                }
            }
        )
    }

    static let width: CGFloat = 380
    private let maxHeight: CGFloat = 660

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(route: route)
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            ScrollView {
                page
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .frame(height: min(max(contentHeight, 120), maxHeight))

            PanelFooter()
        }
        .frame(width: Self.width)
        .background(OrbitPanelBackground())
        .overlay(alignment: .bottom) { ToastView().padding(.bottom, 44) }
        .preferredColorScheme(.dark)
        .onAppear { Task { await store.refresh() } }
    }

    @ViewBuilder
    private var page: some View {
        Group {
            switch path.last {
            case nil:
                HomePage(route: route)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            case .room(let room):
                RoomPage(room: room, route: route)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .climate(let entityID, let title):
                ClimateCard(entityID: entityID, title: title)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .printer:
                PrinterPage()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .led(let target):
                LEDPage(target: target)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: path)
    }
}

// MARK: - Header / footer

private struct PanelHeader: View {
    @EnvironmentObject private var store: MacHomeStore
    @Binding var route: PanelRoute?

    var body: some View {
        HStack(spacing: 10) {
            if route != nil {
                Button {
                    route = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .orbitCard(cornerRadius: 8)
                }
                .buttonStyle(OrbitPressStyle())
                .keyboardShortcut(.cancelAction)
                .help("Back")
            } else {
                OrbitMark()
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                ConnectionLabel()
            }
            Spacer()
            Button {
                Task { await store.reconnect() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                    .animation(store.isRefreshing ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: store.isRefreshing)
                    .frame(width: 26, height: 26)
                    .orbitCard(cornerRadius: 8)
            }
            .buttonStyle(OrbitPressStyle())
            .help("Refresh")
        }
    }

    private var title: String {
        switch route {
        case nil: "Orbit Home"
        case .room(let room): room.name
        case .climate(_, let title): title
        case .printer: "3D Printer"
        case .led(let target): target.title
        }
    }
}

private struct ConnectionLabel: View {
    @EnvironmentObject private var store: MacHomeStore

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var color: Color {
        switch store.phase {
        case .live: .green
        case .connecting: .orbitGold
        case .needsSetup, .offline: .red
        }
    }

    private var text: String {
        switch store.phase {
        case .live: "Alex · Live"
        case .connecting: "Connecting…"
        case .needsSetup: "Not connected"
        case .offline(let reason): "Offline · \(reason)"
        }
    }
}

private struct PanelFooter: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Button("Settings…") {
                openWindow(id: SettingsView.windowID)
                NSApp.activate()
                dismiss()
            }
            .keyboardShortcut(",")
            Spacer()
            Button("Quit Orbit Home") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.black.opacity(0.18))
    }
}

private struct ToastView: View {
    @EnvironmentObject private var store: MacHomeStore

    var body: some View {
        if let message = store.message {
            Label(message, systemImage: store.messageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(store.messageIsError ? Color.orange : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .glassEffect(.regular, in: .capsule)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.snappy, value: store.message)
        }
    }
}

// MARK: - Home page

private struct HomePage: View {
    @EnvironmentObject private var store: MacHomeStore
    @Binding var route: PanelRoute?

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !store.isConfigured {
                SetupCard()
            } else {
                ConditionsStrip(
                    temperature: store.catalog.bedroomTemperature,
                    humidity: store.catalog.bedroomHumidity,
                    door: store.catalog.balconyDoor
                )

                SectionTitle("Favourites")
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(store.favorites) { favorite in
                        FavoriteTile(favorite: favorite, route: $route)
                    }
                }

                TrackersSection()

                SectionTitle("Rooms")
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(HomeRoom.allCases) { room in
                        Button {
                            route = .room(room)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: room.symbol)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.orbitTeal)
                                    .frame(width: 20)
                                Text(room.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 36)
                            .orbitCard(cornerRadius: 10)
                        }
                        .buttonStyle(OrbitPressStyle())
                    }
                }
            }
        }
    }
}

private struct SetupCard: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect Home Assistant")
                .font(.system(size: 14, weight: .semibold))
            Text("Enter your Home Assistant URL and a long-lived access token once. They're kept in this Mac's Keychain.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Settings…") {
                openWindow(id: SettingsView.windowID)
                NSApp.activate()
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orbitTeal)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .orbitCard()
    }
}

struct SectionTitle<Accessory: View>: View {
    let title: String
    let accessory: Accessory

    init(_ title: String, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.title = title
        self.accessory = accessory()
    }

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            Spacer()
            accessory
        }
        .padding(.bottom, -6)
    }
}

struct ConditionsStrip: View {
    @EnvironmentObject private var store: MacHomeStore
    let temperature: String
    let humidity: String
    var door: String? = nil

    var body: some View {
        HStack(spacing: 0) {
            metric("thermometer.medium", store.temperatureText(temperature), "Temp")
            divider
            metric("humidity.fill", store.percentText(humidity), "Humidity")
            if let door {
                divider
                metric("door.left.hand.open", store.doorText(door), "Balcony")
            }
        }
        .padding(.vertical, 8)
        .orbitCard()
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.08)).frame(width: 1, height: 26)
    }

    private func metric(_ symbol: String, _ value: String, _ label: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(Color.orbitTeal)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Favourite tile

/// Plain switches toggle anywhere on the tile. Devices with their own page
/// (ACs, LEDs) toggle power from the round icon and open the page from the rest.
private struct FavoriteTile: View {
    @EnvironmentObject private var store: MacHomeStore
    let favorite: MacFavorite
    @Binding var route: PanelRoute?
    @State private var confirmShutdown = false

    var body: some View {
        HStack(spacing: 9) {
            if hasPowerIcon {
                Button(action: togglePower) { icon }
                    .buttonStyle(OrbitPressStyle())
                    .help(isActive ? "Turn \(favorite.title) off" : "Turn \(favorite.title) on")
            }
            Button(action: activate) {
                HStack(spacing: 9) {
                    if !hasPowerIcon { icon }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(favorite.title)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Text(status)
                            .font(.system(size: 11))
                            .foregroundStyle(confirmShutdown ? Color.orange : (isActive ? accent : Color.secondary))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                    if opensPage {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(OrbitPressStyle())
            .help(help)
        }
        .padding(.horizontal, 9)
        .frame(height: 50)
        .orbitCard(tint: isActive ? accent : nil, cornerRadius: 12)
        .opacity(isAvailable ? 1 : 0.45)
        .disabled(!isAvailable)
    }

    private var icon: some View {
        Image(systemName: favorite.symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isActive ? Color.black : accent)
            .frame(width: 30, height: 30)
            .background(isActive ? accent : accent.opacity(0.14), in: Circle())
            .contentShape(Circle())
    }

    private var hasPowerIcon: Bool {
        switch favorite.kind {
        case .climate, .led: true
        default: false
        }
    }

    private var opensPage: Bool {
        switch favorite.kind {
        case .climate, .led, .printer: true
        default: false
        }
    }

    private var accent: Color {
        switch favorite.kind {
        case .printer: .orbitGold
        case .pc: .orbitIndigo
        case .led: .orbitPurple
        default: .orbitTeal
        }
    }

    private var isAvailable: Bool {
        guard store.phase == .live else { return false }
        switch favorite.kind {
        case .toggle(let ids): return ids.contains(where: store.isAvailable)
        case .led(let target): return store.ledSnapshot(target).isAvailable
        case .climate(let id): return store.isAvailable(id)
        case .pc: return true
        case .printer: return true  // the page explains an offline printer
        }
    }

    private var isActive: Bool {
        switch favorite.kind {
        case .toggle(let ids): ids.contains(where: store.isOn)
        case .led(let target): store.ledSnapshot(target).isOn
        case .climate(let id): store.climateMode(id) != "off" && store.isAvailable(id)
        case .pc: !store.alexPCIsOff
        case .printer: store.printerIsActive
        }
    }

    private var status: String {
        if confirmShutdown { return "Click again to shut down" }
        switch favorite.kind {
        case .toggle(let ids):
            guard ids.contains(where: store.isAvailable) else { return "Unavailable" }
            return ids.contains(where: store.isOn) ? "On" : "Off"
        case .led(let target): return store.ledSubtitle(target)
        case .climate(let id): return store.climateSubtitle(id)
        case .pc: return store.alexPCIsOff ? "Off" : "On"
        case .printer: return store.printerSummary
        }
    }

    private var help: String {
        switch favorite.kind {
        case .toggle: "Turn \(favorite.title) \(isActive ? "off" : "on")"
        case .climate, .led: "Open \(favorite.title) controls"
        case .pc: store.alexPCIsOff ? "Alex's PC is off" : "Shut down Alex's PC"
        case .printer: "Open 3D printer"
        }
    }

    private func togglePower() {
        switch favorite.kind {
        case .climate(let id):
            Task { await store.toggleClimatePower(id, name: favorite.title) }
        case .led(let target):
            Task { await store.toggle([store.ledEntityID(target)], name: target.shortTitle) }
        default:
            activate()
        }
    }

    private func activate() {
        switch favorite.kind {
        case .toggle(let ids):
            Task { await store.toggle(ids, name: favorite.title) }
        case .led(let target):
            route = .led(target)
        case .climate(let id):
            route = .climate(entityID: id, title: favorite.title)
        case .pc:
            guard !store.alexPCIsOff else {
                store.show("Alex's PC is already off")
                return
            }
            if confirmShutdown {
                confirmShutdown = false
                Task { await store.shutdownPC() }
            } else {
                confirmShutdown = true
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    confirmShutdown = false
                }
            }
        case .printer:
            route = .printer
        }
    }
}

// MARK: - Trackers

private struct TrackersSection: View {
    @EnvironmentObject private var store: MacHomeStore
    @State private var isFetching = false

    var body: some View {
        let trackers = store.trackers
        if !trackers.isEmpty {
            SectionTitle("Trackers") {
                Button {
                    isFetching = true
                    Task {
                        await store.fetchTrackerReports()
                        isFetching = false
                    }
                } label: {
                    Text(isFetching ? "Asking Apple…" : "Update")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.orbitTeal)
                }
                .buttonStyle(.plain)
                .disabled(isFetching)
                .help("Ask Find My for fresh reports")
            }
            VStack(spacing: 0) {
                ForEach(Array(trackers.enumerated()), id: \.element.id) { index, tracker in
                    if index > 0 { Divider().opacity(0.4).padding(.leading, 40) }
                    TrackerRow(tracker: tracker)
                }
            }
            .orbitCard()
        }
    }
}

private struct TrackerRow: View {
    let tracker: FindMyTrackerSnapshot

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: tracker.isHome ? "house.fill" : "location.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tracker.isHome ? Color.orbitTeal : Color.orbitGold)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(tracker.name).font(.system(size: 12, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let battery = tracker.batteryLevel {
                Image(systemName: battery.symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(battery == .critical ? Color.red : (battery == .low ? Color.orange : Color.secondary))
                    .help("Battery \(battery.rawValue)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .opacity(tracker.isAvailable ? 1 : 0.45)
    }

    private var detail: String {
        guard let lastSeen = tracker.lastSeen else { return tracker.zoneLabel }
        return "\(tracker.zoneLabel) · \(lastSeen.formatted(.relative(presentation: .named)))"
    }
}
