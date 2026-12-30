import Foundation
import SwiftUI

extension Color {
    static let watchOrbitTeal = Color(red: 0.25, green: 0.67, blue: 0.66)
    static let watchOrbitGold = Color(red: 0.93, green: 0.68, blue: 0.30)
    static let watchOrbitPurple = Color(red: 0.72, green: 0.43, blue: 0.69)
    static let watchOrbitSurface = Color.white.opacity(0.085)
}

struct WatchRootView: View {
    @EnvironmentObject private var store: WatchHomeStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ZStack {
                WatchAmbientBackground()
                if store.isConfigured {
                    WatchDashboardView()
                } else {
                    WatchSetupView()
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .task { await store.start() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, store.isConfigured else { return }
            Task { await store.refresh() }
        }
    }
}

struct WatchDashboardView: View {
    @EnvironmentObject private var store: WatchHomeStore

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                WatchHeader()
                WatchConnectionPill()

                if let message = store.actionMessage {
                    WatchMessageBanner(message: message, isError: store.actionIsError)
                        .transition(.scale.combined(with: .opacity))
                }

                WatchMetricsCard(metrics: store.dashboardMetrics)

                WatchSectionTitle(title: "Favorites", symbol: "star.fill")
                VStack(spacing: 7) {
                    ForEach(store.favorites) { favorite in
                        WatchFavoriteControl(favorite: favorite)
                    }
                }

                WatchSectionTitle(title: "Explore", symbol: "square.grid.2x2.fill")
                NavigationLink {
                    WatchRoomsView()
                } label: {
                    WatchNavigationCard(
                        title: "Rooms",
                        subtitle: "Every mapped device",
                        symbol: "door.left.hand.open",
                        color: Color.watchOrbitTeal
                    )
                }
                .buttonStyle(.plain)

                NavigationLink {
                    WatchScenesView()
                } label: {
                    WatchNavigationCard(
                        title: "Scenes",
                        subtitle: "One-tap routines",
                        symbol: "sparkles",
                        color: Color.watchOrbitGold
                    )
                }
                .buttonStyle(.plain)

                if let date = store.lastUpdated {
                    Text("Updated \(date, style: .relative) ago")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 12)
        }
        .refreshable { await store.refresh(showFeedback: true) }
    }
}

private struct WatchHeader: View {
    @EnvironmentObject private var store: WatchHomeStore

    var body: some View {
        HStack(spacing: 9) {
            OrbitWatchMark()
            VStack(alignment: .leading, spacing: 0) {
                Text("Orbit Home")
                    .font(.headline)
                Text(store.profile.displayName)
                    .font(.caption2)
                    .foregroundStyle(Color.watchOrbitTeal)
            }
            Spacer(minLength: 0)
            Image(systemName: store.profile.symbol)
                .font(.caption)
                .foregroundStyle(Color.watchOrbitGold)
        }
    }
}

private struct OrbitWatchMark: View {
    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.watchOrbitTeal.opacity(0.35), lineWidth: 2)
                .frame(width: 30, height: 30)
            Circle()
                .stroke(Color.watchOrbitGold.opacity(0.75), lineWidth: 2)
                .frame(width: 20, height: 20)
            Circle()
                .fill(Color.watchOrbitTeal)
                .frame(width: 7, height: 7)
                .offset(x: 12, y: -5)
            Circle()
                .fill(.white)
                .frame(width: 5, height: 5)
        }
        .frame(width: 34, height: 34)
    }
}

private struct WatchConnectionPill: View {
    @EnvironmentObject private var store: WatchHomeStore

    private var color: Color {
        switch store.phase {
        case .live: Color.watchOrbitTeal
        case .loading: Color.watchOrbitGold
        case .needsSetup, .offline: .orange
        }
    }

    var body: some View {
        Button {
            Task { await store.refresh(showFeedback: true) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: store.phase.symbol)
                    .symbolEffect(.rotate, isActive: store.isRefreshing)
                Text(store.phase.title)
                Spacer()
                Image(systemName: "arrow.clockwise")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(.white.opacity(0.055), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(store.isRefreshing)
    }
}

private struct WatchMetricsCard: View {
    let metrics: [WatchMetric]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(metrics) { metric in
                VStack(spacing: 2) {
                    Image(systemName: metric.symbol)
                        .font(.caption2)
                        .foregroundStyle(Color.watchOrbitTeal)
                    Text(metric.value)
                        .font(.caption.weight(.bold))
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                    Text(metric.label)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 4)
        .background(Color.watchOrbitSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 0.5)
        }
    }
}

private struct WatchSectionTitle: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .foregroundStyle(Color.watchOrbitGold)
            Text(title)
                .font(.caption.weight(.semibold))
            Spacer()
        }
        .padding(.top, 3)
    }
}

private struct WatchFavoriteControl: View {
    @EnvironmentObject private var store: WatchHomeStore
    let favorite: WatchFavorite

    var body: some View {
        switch favorite.kind {
        case .climate(let entityID):
            NavigationLink {
                WatchClimateView(title: favorite.title, entityID: entityID)
            } label: {
                favoriteLabel
            }
            .buttonStyle(.plain)
        case .vacuum:
            NavigationLink {
                WatchVacuumView()
            } label: {
                favoriteLabel
            }
            .buttonStyle(.plain)
        case .toggle, .cleanRoom:
            Button {
                Task { await store.activate(favorite) }
            } label: {
                favoriteLabel
            }
            .buttonStyle(.plain)
            .disabled(store.isRunningAction)
        }
    }

    private var favoriteLabel: some View {
        HStack(spacing: 9) {
            Image(systemName: favorite.symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isActive ? Color.black : Color.watchOrbitTeal)
                .frame(width: 32, height: 32)
                .background(isActive ? Color.watchOrbitTeal : Color.watchOrbitTeal.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(favorite.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(status)
                    .font(.caption2)
                    .foregroundStyle(isActive ? Color.watchOrbitTeal : Color.secondary)
            }
            Spacer(minLength: 2)
            Image(systemName: showsChevron ? "chevron.right" : (isActive ? "power.circle.fill" : "power.circle"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(Color.watchOrbitSurface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private var isActive: Bool {
        switch favorite.kind {
        case .toggle(let ids): ids.contains(where: store.isOn)
        case .climate(let id): store.isOn(id)
        case .vacuum: store.state(for: store.catalog.vacuum)?.state.lowercased() == "cleaning"
        case .cleanRoom: false
        }
    }

    private var status: String {
        switch favorite.kind {
        case .toggle(let ids):
            guard let id = ids.first else { return "Unavailable" }
            return ids.contains(where: store.isOn) ? "On" : store.displayState(for: id)
        case .climate(let id): return store.displayState(for: id)
        case .vacuum: return store.displayState(for: store.catalog.vacuum)
        case .cleanRoom: return "Start cleaning"
        }
    }

    private var showsChevron: Bool {
        switch favorite.kind {
        case .climate, .vacuum: true
        case .toggle, .cleanRoom: false
        }
    }
}

private struct WatchNavigationCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 32, height: 32)
                .background(color.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.weight(.semibold))
                Text(subtitle).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(Color.watchOrbitSurface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

struct WatchRoomsView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 7) {
                ForEach(HomeRoom.allCases) { room in
                    NavigationLink {
                        WatchRoomDetailView(room: room)
                    } label: {
                        WatchNavigationCard(
                            title: room.name,
                            subtitle: roomSubtitle(room),
                            symbol: room.symbol,
                            color: room == .cleaning ? Color.watchOrbitGold : Color.watchOrbitTeal
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 10)
        }
        .navigationTitle("Rooms")
    }

    private func roomSubtitle(_ room: HomeRoom) -> String {
        switch room {
        case .livingRoom: "ACs · TV · Conditions"
        case .alexBedroom: "Lights · AC · Media"
        case .miaBedroom: "AC · TV · Conditions"
        case .masterBedroom: "AC · TV"
        case .laundryRoom: "Climate · Fan · S40 Pro"
        case .cleaning: "S40 Pro controls"
        }
    }
}

struct WatchRoomDetailView: View {
    @EnvironmentObject private var store: WatchHomeStore
    let room: HomeRoom

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                roomConditions
                roomControls
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 10)
        }
        .navigationTitle(room.name)
    }

    @ViewBuilder
    private var roomConditions: some View {
        switch room {
        case .livingRoom:
            WatchMetricsCard(metrics: metrics(store.catalog.livingRoomTemperature, store.catalog.livingRoomHumidity, door: store.catalog.livingRoomBalconyDoor))
        case .alexBedroom:
            WatchMetricsCard(metrics: metrics(store.catalog.bedroomTemperature, store.catalog.bedroomHumidity, door: store.catalog.balconyDoor))
            WatchMetricsCard(metrics: alexStatusMetrics)
        case .miaBedroom:
            WatchMetricsCard(metrics: metrics(store.catalog.miaTemperature, store.catalog.miaHumidity, door: nil))
        case .masterBedroom:
            if masterEnvironmentIsConfigured {
                WatchMetricsCard(metrics: metrics(store.catalog.masterBedroomTemperature, store.catalog.masterBedroomHumidity, door: nil))
            }
        case .laundryRoom:
            WatchMetricsCard(metrics: metrics(store.catalog.laundryTemperature, store.catalog.laundryHumidity, door: nil))
        case .cleaning:
            WatchMetricsCard(metrics: cleaningMetrics)
        }
    }

    @ViewBuilder
    private var roomControls: some View {
        switch room {
        case .livingRoom:
            WatchEntityControl(title: "Living AC", symbol: "air.conditioner.horizontal", entityID: store.catalog.livingRoomAC)
            WatchEntityControl(title: "Sofa AC", symbol: "air.conditioner.horizontal", entityID: store.catalog.sofaAC)
            WatchEntityControl(title: "Living TV", symbol: "tv.fill", entityID: store.catalog.livingRoomTV)
        case .alexBedroom:
            WatchGroupControl(title: "Lamps", symbol: "lightbulb.fill", entityIDs: [store.catalog.bulbOne, store.catalog.bulbTwo])
            WatchEntityControl(title: "LEDs", symbol: "lightspectrum.horizontal", entityID: store.catalog.bedroomLEDs)
            WatchEntityControl(title: "Backboard LEDs", symbol: "lightspectrum.horizontal", entityID: store.catalog.alexBackboardLEDs)
            WatchEntityControl(title: "Table LEDs", symbol: "lightspectrum.horizontal", entityID: store.catalog.alexTableLEDs)
            WatchEntityControl(title: "Bedroom AC", symbol: "air.conditioner.horizontal", entityID: store.catalog.bedroomAC)
            WatchEntityControl(title: "Apple TV", symbol: "appletv.fill", entityID: store.catalog.appleTV)
        case .miaBedroom:
            WatchEntityControl(title: "Mia's LEDs", symbol: "lightspectrum.horizontal", entityID: store.catalog.miaLEDs)
            WatchEntityControl(title: "Mia's AC", symbol: "air.conditioner.horizontal", entityID: store.catalog.miaAC)
            WatchEntityControl(title: "Mia's TV", symbol: "tv.fill", entityID: store.catalog.miaTV)
            WatchCleanRoomButton(title: "Clean Room", roomID: 5)
        case .masterBedroom:
            WatchEntityControl(title: "Master AC", symbol: "air.conditioner.horizontal", entityID: store.catalog.masterBedroomAC)
            WatchEntityControl(title: "Master TV", symbol: "tv.fill", entityID: store.catalog.masterBedroomTV)
        case .laundryRoom:
            WatchEntityControl(title: "Laundry Fan", symbol: "fan.fill", entityID: store.catalog.laundryFan)
            NavigationLink {
                WatchVacuumView()
            } label: {
                WatchNavigationCard(title: "S40 Pro", subtitle: store.displayState(for: store.catalog.vacuum), symbol: "robotic.vacuum.fill", color: Color.watchOrbitGold)
            }
            .buttonStyle(.plain)
        case .cleaning:
            NavigationLink {
                WatchVacuumView()
            } label: {
                WatchNavigationCard(title: "S40 Pro", subtitle: store.displayState(for: store.catalog.vacuum), symbol: "robotic.vacuum.fill", color: Color.watchOrbitGold)
            }
            .buttonStyle(.plain)
        }
    }

    private func metrics(_ temperature: String, _ humidity: String, door: String?) -> [WatchMetric] {
        var values = [
            WatchMetric(id: "temp", value: store.number(for: temperature).map { "\(Int($0.rounded()))°" } ?? "—", label: "Temp", symbol: "thermometer.medium"),
            WatchMetric(id: "humidity", value: store.number(for: humidity).map { "\(Int($0.rounded()))%" } ?? "—", label: "Humidity", symbol: "humidity.fill")
        ]
        if let door {
            let value = store.state(for: door)?.state == "on" ? "Open" : store.state(for: door)?.state == "off" ? "Closed" : "—"
            values.append(WatchMetric(id: "door", value: value, label: "Door", symbol: "door.left.hand.open"))
        }
        return values
    }

    private var masterEnvironmentIsConfigured: Bool {
        !store.catalog.masterBedroomTemperature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !store.catalog.masterBedroomHumidity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var alexStatusMetrics: [WatchMetric] {
        let presenceState = store.state(for: store.catalog.bedroomPresence)?.state
        let presence = presenceState == "on" ? "Occupied" : presenceState == "off" ? "Empty" : "—"
        return [
            WatchMetric(
                id: "lux",
                value: store.number(for: store.catalog.bedroomLux).map { "\(Int($0.rounded())) lx" } ?? "—",
                label: "Light",
                symbol: "sun.max.fill"
            ),
            WatchMetric(
                id: "presence",
                value: presence,
                label: "Presence",
                symbol: "person.fill.viewfinder"
            )
        ]
    }

    private var cleaningMetrics: [WatchMetric] {
        [
            WatchMetric(id: "battery", value: store.number(for: store.catalog.vacuumBattery).map { "\(Int($0))%" } ?? "—", label: "Battery", symbol: "battery.75percent"),
            WatchMetric(id: "progress", value: store.number(for: store.catalog.vacuumCleaningProgress).map { "\(Int($0))%" } ?? "—", label: "Progress", symbol: "chart.bar.fill"),
            WatchMetric(id: "area", value: store.number(for: store.catalog.vacuumCleaningArea).map { String(format: "%.0f㎡", $0) } ?? "—", label: "Area", symbol: "square.dashed")
        ]
    }
}

private struct WatchEntityControl: View {
    @EnvironmentObject private var store: WatchHomeStore
    let title: String
    let symbol: String
    let entityID: String

    var body: some View {
        if entityID.hasPrefix("climate.") {
            NavigationLink {
                WatchClimateView(title: title, entityID: entityID)
            } label: {
                label
            }
            .buttonStyle(.plain)
        } else {
            Button {
                Task { await store.toggle(entityIDs: [entityID], name: title) }
            } label: {
                label
            }
            .buttonStyle(.plain)
        }
    }

    private var label: some View {
        WatchNavigationCard(
            title: title,
            subtitle: store.displayState(for: entityID),
            symbol: symbol,
            color: store.isOn(entityID) ? Color.watchOrbitTeal : Color.secondary
        )
    }
}

private struct WatchGroupControl: View {
    @EnvironmentObject private var store: WatchHomeStore
    let title: String
    let symbol: String
    let entityIDs: [String]

    var body: some View {
        Button {
            Task { await store.toggle(entityIDs: entityIDs, name: title) }
        } label: {
            WatchNavigationCard(
                title: title,
                subtitle: entityIDs.contains(where: store.isOn) ? "On" : "Off",
                symbol: symbol,
                color: entityIDs.contains(where: store.isOn) ? Color.watchOrbitTeal : Color.secondary
            )
        }
        .buttonStyle(.plain)
    }
}

private struct WatchCleanRoomButton: View {
    @EnvironmentObject private var store: WatchHomeStore
    let title: String
    let roomID: Int

    var body: some View {
        Button {
            Task { await store.cleanRoom(roomID) }
        } label: {
            WatchNavigationCard(title: title, subtitle: "Start S40 Pro", symbol: "robotic.vacuum.fill", color: Color.watchOrbitGold)
        }
        .buttonStyle(.plain)
    }
}

struct WatchClimateView: View {
    @EnvironmentObject private var store: WatchHomeStore
    let title: String
    let entityID: String
    @State private var temperature = 22.0

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "air.conditioner.horizontal")
                    .font(.title2)
                    .foregroundStyle(store.isOn(entityID) ? Color.watchOrbitTeal : Color.secondary)
                Text(store.displayState(for: entityID))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Stepper(value: $temperature, in: 16...30, step: 1) {
                    VStack(spacing: 0) {
                        Text("\(Int(temperature))°")
                            .font(.title2.bold())
                        Text("Target")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Button("Apply Temperature") {
                    Task { await store.setTemperature(temperature, entityID: entityID, name: title) }
                }
                .tint(Color.watchOrbitTeal)

                HStack {
                    Button {
                        Task { await store.setClimateMode("cool", entityID: entityID, name: title) }
                    } label: {
                        Image(systemName: "snowflake")
                    }
                    .tint(Color.watchOrbitTeal)

                    Button {
                        Task { await store.setClimateMode("heat", entityID: entityID, name: title) }
                    } label: {
                        Image(systemName: "flame.fill")
                    }
                    .tint(.orange)

                    Button {
                        Task { await store.setClimateMode("off", entityID: entityID, name: title) }
                    } label: {
                        Image(systemName: "power")
                    }
                    .tint(.gray)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 7)
        }
        .navigationTitle(title)
        .onAppear { temperature = store.targetTemperature(for: entityID) }
    }
}

struct WatchVacuumView: View {
    @EnvironmentObject private var store: WatchHomeStore

    private var isCleaning: Bool {
        store.state(for: store.catalog.vacuum)?.state.lowercased() == "cleaning"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.08), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: min(max((store.number(for: store.catalog.vacuumCleaningProgress) ?? 0) / 100, 0), 1))
                        .stroke(Color.watchOrbitTeal, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "robotic.vacuum.fill")
                        .font(.title2)
                        .foregroundStyle(Color.watchOrbitGold)
                }
                .frame(width: 72, height: 72)

                Text(store.displayState(for: store.catalog.vacuum))
                    .font(.headline)
                Text("\(Int(store.number(for: store.catalog.vacuumBattery) ?? 0))% battery")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                HStack {
                    Button {
                        Task { await store.vacuumCommand(isCleaning ? "pause" : "start") }
                    } label: {
                        Image(systemName: isCleaning ? "pause.fill" : "play.fill")
                    }
                    .tint(Color.watchOrbitTeal)

                    Button {
                        Task { await store.vacuumCommand("return_to_base") }
                    } label: {
                        Image(systemName: "house.fill")
                    }
                    .tint(Color.watchOrbitGold)
                }
                .buttonStyle(.bordered)

                WatchSectionTitle(title: "Clean a room", symbol: "door.left.hand.open")
                ForEach(VacuumRoom.all) { room in
                    Button {
                        Task { await store.cleanRoom(room.id) }
                    } label: {
                        HStack {
                            Image(systemName: room.symbol)
                            Text(room.name)
                                .font(.caption)
                            Spacer()
                            Image(systemName: "play.fill")
                                .font(.caption2)
                        }
                    }
                    .tint(.white.opacity(0.1))
                }
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 10)
        }
        .navigationTitle("S40 Pro")
    }
}

struct WatchScenesView: View {
    @EnvironmentObject private var store: WatchHomeStore

    var body: some View {
        ScrollView {
            VStack(spacing: 7) {
                ForEach(store.scenes) { scene in
                    Button {
                        Task { await store.runScene(scene) }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: scene.symbol)
                                .foregroundStyle(store.sceneIsReady(scene) ? Color.watchOrbitGold : Color.secondary)
                                .frame(width: 28, height: 28)
                                .background(Color.watchOrbitGold.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(scene.title)
                                    .font(.caption.weight(.semibold))
                                if !store.sceneIsReady(scene) {
                                    Text("Map on iPhone")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "play.fill")
                                .font(.caption2)
                        }
                        .padding(8)
                        .background(Color.watchOrbitSurface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.sceneIsReady(scene) || store.isRunningAction)
                }
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 10)
        }
        .navigationTitle("Scenes")
    }
}

private struct WatchSetupView: View {
    @EnvironmentObject private var store: WatchHomeStore

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                OrbitWatchMark()
                    .scaleEffect(1.5)
                    .padding(.vertical, 10)
                Text("Finish on iPhone")
                    .font(.headline)
                Text("Open Orbit Home on your paired iPhone once. Your saved connection and profile will appear here automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    store.requestConfiguration()
                } label: {
                    Label("Check Again", systemImage: "arrow.clockwise")
                }
                .tint(Color.watchOrbitTeal)
            }
            .padding(.horizontal, 10)
        }
    }
}

private struct WatchMessageBanner: View {
    let message: String
    let isError: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(message)
                .lineLimit(2)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(isError ? Color.orange : Color.watchOrbitTeal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background((isError ? Color.orange : Color.watchOrbitTeal).opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct WatchAmbientBackground: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.025, green: 0.035, blue: 0.065), .black],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Color.watchOrbitTeal.opacity(0.18))
                    .frame(width: proxy.size.width * 0.9)
                    .blur(radius: 42)
                    .offset(x: proxy.size.width * 0.35, y: -proxy.size.height * 0.34)
                Circle()
                    .fill(Color.watchOrbitPurple.opacity(0.11))
                    .frame(width: proxy.size.width * 0.8)
                    .blur(radius: 45)
                    .offset(x: -proxy.size.width * 0.4, y: proxy.size.height * 0.36)
            }
        }
        .ignoresSafeArea()
    }
}
