import Foundation
import AVKit
import SwiftUI
import UIKit

struct RoomsView: View {
    @EnvironmentObject private var store: HomeStore
    @State private var path: [HomeRoom] = []

    var body: some View {
        NavigationStack(path: $path) {
            InteractiveRoomsPage { room in
                path.append(room)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoom.self) { room in
                RoomDetailView(room: room)
            }
        }
    }
}

struct RoomDetailView: View {
    @EnvironmentObject private var store: HomeStore
    let room: HomeRoom
    @State private var activeSheet: RoomSheet?
    @State private var confirmsDogFeeder = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var columns: [GridItem] {
        if isPad {
            [GridItem(.adaptive(minimum: 180, maximum: 280), spacing: 13)]
        } else {
            [
                GridItem(.flexible(), spacing: 13),
                GridItem(.flexible(), spacing: 13)
            ]
        }
    }

    var body: some View {
        ZStack {
            AmbientBackground()

            ScrollView {
                VStack(spacing: 24) {
                    RoomDetailHeader(room: room)
                    roomContent
                }
                .frame(maxWidth: isPad ? 1_100 : .infinity, alignment: .leading)
                .padding(.horizontal, isPad ? 28 : 20)
                .padding(.top, isPad ? 18 : 12)
                .padding(.bottom, isPad ? 54 : 70)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle(room.name)
        .navigationBarTitleDisplayMode(.inline)
        .dogFeederConfirmation(isPresented: $confirmsDogFeeder)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .leds:
                LEDControlSheet().environmentObject(store)
            case .tableLEDs:
                LEDControlSheet(target: .tableLEDs).environmentObject(store)
            case .rgbLight(let entityID, let title):
                RGBLightControlSheet(entityID: entityID, title: title).environmentObject(store)
            case .climate(let entityID, let title):
                ACControlSheet(entityID: entityID, title: title).environmentObject(store)
            case .media(let entityID, let title, let showsRemote):
                MediaPlayerSheet(entityID: entityID, title: title, showsRemote: showsRemote)
                    .environmentObject(store)
            case .vacuum:
                VacuumView().environmentObject(store)
            case .bambuPrinter:
                BambuPrinterView().environmentObject(store)
            }
        }
    }

    @ViewBuilder
    private var roomContent: some View {
        switch room {
        case .livingRoom:
            LivingRoomCameraCard(entityID: store.catalog.livingRoomCamera)
            RoomEnvironmentCard(
                title: "Living Room Climate",
                temperatureEntity: store.catalog.livingRoomTemperature,
                humidityEntity: store.catalog.livingRoomHumidity,
                tint: .orbitTeal
            )
            LivingRoomBalconyDoorCard()
            LazyVGrid(columns: columns, spacing: 13) {
                climateTile("Living Room AC", store.catalog.livingRoomAC, .orbitTeal)
                climateTile("Sofa AC", store.catalog.sofaAC, .orbitGold)
                mediaTile("Living Room TV", store.catalog.livingRoomTV, .orbitPurple)
                sceneTile(.cleanLivingRoom)
            }

        case .alexBedroom:
            RoomEnvironmentCard(
                title: "Alex's Room Climate",
                temperatureEntity: store.catalog.bedroomTemperature,
                humidityEntity: store.catalog.bedroomHumidity,
                tint: .orbitIndigo
            )
            AlexRoomStatusCard()
            LazyVGrid(columns: columns, spacing: 13) {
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

                DeviceTile(
                    title: "LEDs",
                    subtitle: store.ledSubtitle,
                    symbol: "lightspectrum.horizontal",
                    tint: .orbitPurple,
                    isActive: store.ledsAreOn,
                    isAvailable: store.ledsAreAvailable,
                    iconAction: { Task { await store.toggleLEDs() } }
                ) {
                    activeSheet = .leds
                }

                entityTile(
                    "Backboard LEDs",
                    store.catalog.alexBackboardLEDs,
                    "lightspectrum.horizontal",
                    .orbitIndigo
                )

                climateTile("Bedroom AC", store.catalog.bedroomAC, .orbitTeal)
                entityTile(
                    "Battery Box Lights",
                    store.catalog.alexBatteryBoxLights,
                    "lightbulb.fill",
                    .orbitGold
                )
                mediaTile("Alex's PC", store.catalog.alexPCMediaPlayer, .orbitPurple, symbol: "desktopcomputer")
                bambuPrinterTile
                DeviceTile(
                    title: "Table LEDs",
                    subtitle: store.ledSubtitle(for: .tableLEDs),
                    symbol: "lightspectrum.horizontal",
                    tint: .orbitPurple,
                    isActive: store.ledSnapshot(for: .tableLEDs).isOn,
                    isAvailable: store.ledSnapshot(for: .tableLEDs).isAvailable,
                    iconAction: { Task { await store.toggleLEDs(.tableLEDs) } }
                ) {
                    activeSheet = .tableLEDs
                }
                if isPad {
                    mediaTile("Apple TV", store.catalog.appleTV, .orbitIndigo, showsRemote: false)
                }
            }

            if !isPad {
                AppleTVSummaryCard {
                    activeSheet = .media(
                        entityID: store.catalog.appleTV,
                        title: "Apple TV",
                        showsRemote: false
                    )
                }
            }

        case .miaBedroom:
            RoomEnvironmentCard(
                title: "Mia's Room Climate",
                temperatureEntity: store.catalog.miaTemperature,
                humidityEntity: store.catalog.miaHumidity,
                tint: .orbitPurple
            )
            LazyVGrid(columns: columns, spacing: 13) {
                DeviceTile(
                    title: "Mia's LEDs",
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
                climateTile("Mia's AC", store.catalog.miaAC, .orbitPurple)
                mediaTile("Mia's TV", store.catalog.miaTV, .orbitIndigo)
                sceneTile(.cleanMiaBedroom)
            }

        case .masterBedroom:
            if store.masterBedroomEnvironmentIsConfigured {
                RoomEnvironmentCard(
                    title: "Master Bedroom Climate",
                    temperatureEntity: store.catalog.masterBedroomTemperature,
                    humidityEntity: store.catalog.masterBedroomHumidity,
                    tint: .orbitTeal
                )
            }
            LazyVGrid(columns: columns, spacing: 13) {
                climateTile("Master Bedroom AC", store.catalog.masterBedroomAC, .orbitTeal)
                mediaTile("Master Bedroom TV", store.catalog.masterBedroomTV, .orbitGold)
                sceneTile(.masterAllOff)
                sceneTile(.momGoodNight)
            }

        case .laundryRoom:
            RoomEnvironmentCard(
                title: "Laundry Room Climate",
                temperatureEntity: store.catalog.laundryTemperature,
                humidityEntity: store.catalog.laundryHumidity,
                tint: .orbitTeal
            )

            LazyVGrid(columns: columns, spacing: 13) {
                entityTile(
                    "Laundry Room Fan",
                    store.catalog.laundryFan,
                    "fan.fill",
                    .orbitTeal
                )
                DeviceTile(
                    title: "Dog Feeder",
                    subtitle: store.dogFeederSubtitle,
                    symbol: "pawprint.fill",
                    tint: .orbitGold,
                    isActive: false,
                    isAvailable: store.dogFeederIsAvailable
                ) {
                    confirmsDogFeeder = true
                }
                vacuumTile
            }

            HStack(spacing: 12) {
                InkLevelCard(
                    title: "Black Ink",
                    level: store.numericValue(for: store.catalog.printerBlackInk),
                    tint: .white
                )
                InkLevelCard(
                    title: "Tri-Color",
                    level: store.numericValue(for: store.catalog.printerTriColorInk),
                    tint: .orbitPurple
                )
            }

            VStack(alignment: .leading, spacing: 10) {
                Label("HP DeskJet 2700 Series", systemImage: "printer.fill")
                    .font(.headline)
                Text("Ink levels update through Home Assistant. Printer jobs and maintenance controls can be added later if the integration exposes them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(18)
            .orbitGlass(cornerRadius: 24, tint: .orbitTeal)

        case .cleaning:
            VacuumSummaryCard {
                activeSheet = .vacuum
            }
            CleaningZonesCard()
        }
    }

    private func climateTile(_ title: String, _ entityID: String, _ tint: Color) -> some View {
        DeviceTile(
            title: title,
            subtitle: store.climateSubtitle(entityID),
            symbol: store.climateIsOn(entityID) ? "snowflake" : "air.conditioner.horizontal",
            tint: tint,
            isActive: store.climateIsOn(entityID),
            isAvailable: store.climateIsAvailable(entityID)
        ) {
            activeSheet = .climate(entityID: entityID, title: title)
        }
    }

    private func mediaTile(
        _ title: String,
        _ entityID: String,
        _ tint: Color,
        symbol: String = "tv.fill",
        showsRemote: Bool = false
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
            activeSheet = .media(entityID: entityID, title: title, showsRemote: showsRemote)
        }
    }

    private func entityTile(
        _ title: String,
        _ entityID: String,
        _ symbol: String,
        _ tint: Color
    ) -> some View {
        DeviceTile(
            title: title,
            subtitle: store.entityIsAvailable(entityID)
                ? (store.entityIsOn(entityID) ? "On" : "Off")
                : "Unavailable",
            symbol: symbol,
            tint: tint,
            isActive: store.entityIsOn(entityID),
            isAvailable: store.entityIsAvailable(entityID)
        ) {
            Task { await store.toggleEntity(entityID, friendlyName: title) }
        }
    }

    private var bambuPrinterTile: some View {
        DeviceTile(
            title: "3D Printer",
            subtitle: bambuPrinterSubtitle,
            symbol: "cube.fill",
            tint: .orbitIndigo,
            isActive: store.bambuPrinterIsPrinting || store.bambuPrinterIsPaused,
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
        return store.bambuPrinterProgress.map { "\($0)% · \(store.bambuPrinterStage)" }
            ?? store.bambuPrinterStage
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
        return store.vacuumBattery.map { "\(state) · \($0)%" } ?? state
    }

    private func sceneTile(_ scene: SceneKind) -> some View {
        DeviceTile(
            title: scene.title,
            subtitle: scene.subtitle,
            symbol: scene.symbol,
            tint: scene.orbitTint,
            isActive: false,
            isAvailable: store.sceneIsReady(scene)
        ) {
            Task { await store.runScene(scene) }
        }
    }

    private func mediaSubtitle(_ entityID: String) -> String {
        if entityID == store.catalog.alexPCMediaPlayer, let override = store.alexPCStatusOverride {
            return override
        }
        guard store.mediaIsAvailable(entityID) else { return "Unavailable" }
        guard store.mediaIsOn(entityID) else { return "Off" }
        return store.mediaTitle(for: entityID, fallback: store.displayState(for: entityID))
    }
}

private enum RoomSheet: Identifiable {
    case leds
    case tableLEDs
    case rgbLight(entityID: String, title: String)
    case climate(entityID: String, title: String)
    case media(entityID: String, title: String, showsRemote: Bool)
    case vacuum
    case bambuPrinter

    var id: String {
        switch self {
        case .leds: "leds"
        case .tableLEDs: "table-leds"
        case .rgbLight(let entityID, _): "rgb-light-\(entityID)"
        case .climate(let entityID, _): "climate-\(entityID)"
        case .media(let entityID, _, _): "media-\(entityID)"
        case .vacuum: "vacuum"
        case .bambuPrinter: "bambu-printer"
        }
    }
}

private struct RoomDetailHeader: View {
    let room: HomeRoom

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: room.symbol)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 50, height: 50)
                .background(Color.orbitIndigo.gradient, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(room.name)
                    .font(.title2.weight(.bold))
                Text("Live controls from Home Assistant")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

private struct RoomEnvironmentCard: View {
    @EnvironmentObject private var store: HomeStore
    let title: String
    let temperatureEntity: String
    let humidityEntity: String
    let tint: Color

    private var columns: [GridItem] {
        if UIDevice.current.userInterfaceIdiom == .pad {
            return [GridItem(.adaptive(minimum: 180, maximum: 320), spacing: 11)]
        }
        return [
            GridItem(.flexible(), spacing: 11),
            GridItem(.flexible(), spacing: 11)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(title)
                .font(.headline)

            LazyVGrid(columns: columns, spacing: 11) {
                MetricChip(
                    symbol: "thermometer.medium",
                    value: store.numericValue(for: temperatureEntity)
                        .map { String(format: "%.1f°", $0) } ?? "—",
                    label: "Temperature",
                    color: tint
                )
                MetricChip(
                    symbol: "humidity.fill",
                    value: store.numericValue(for: humidityEntity)
                        .map { "\(Int($0))%" } ?? "—",
                    label: "Humidity",
                    color: .orbitTeal
                )
            }
        }
        .padding(18)
        .orbitGlass(cornerRadius: 26, tint: tint)
    }
}

private struct AlexRoomStatusCard: View {
    @EnvironmentObject private var store: HomeStore

    private var doorValue: String {
        guard store.balconyDoorIsAvailable else { return "Unavailable" }
        return store.balconyDoorIsOpen ? "Open" : "Closed"
    }

    private var doorSymbol: String {
        guard store.balconyDoorIsAvailable else { return "exclamationmark.triangle.fill" }
        return store.balconyDoorIsOpen ? "door.left.hand.open" : "door.left.hand.closed"
    }

    private var doorTint: Color {
        guard store.balconyDoorIsAvailable else { return .red }
        return store.balconyDoorIsOpen ? .orbitGold : .orbitTeal
    }

    private var presenceValue: String {
        guard store.bedroomPresenceIsAvailable else { return "Unavailable" }
        return store.bedroomPresenceIsDetected ? "Occupied" : "Empty"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoomStatusMetric(
                symbol: "sun.max.fill",
                value: store.illuminance.map { "\(Int($0)) lx" } ?? "—",
                label: "Light level",
                tint: .orbitGold
            )
            RoomStatusMetric(
                symbol: doorSymbol,
                value: doorValue,
                label: "Balcony door",
                tint: doorTint
            )
            RoomStatusMetric(
                symbol: store.bedroomPresenceIsDetected ? "person.fill" : "person.slash.fill",
                value: presenceValue,
                label: "Presence",
                tint: store.bedroomPresenceIsAvailable ? .orbitPurple : .red
            )
        }
        .padding(18)
        .orbitGlass(cornerRadius: 26, tint: .orbitIndigo)
    }
}

private struct RoomStatusMetric: View {
    let symbol: String
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.19), in: Circle())

            Text(value)
                .font(.caption.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.58)

            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.58)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .padding(.horizontal, 4)
        .background(
            Color.white.opacity(0.045),
            in: RoundedRectangle(cornerRadius: 17, style: .continuous)
        )
    }
}

private struct BalconyDoorCard: View {
    @EnvironmentObject private var store: HomeStore

    private var tint: Color {
        guard store.balconyDoorIsAvailable else { return Color.red }
        return store.balconyDoorIsOpen ? Color.orbitGold : Color.orbitTeal
    }

    var body: some View {
        HStack(spacing: 13) {
            Image(
                systemName: !store.balconyDoorIsAvailable
                    ? "exclamationmark.triangle.fill"
                    : (store.balconyDoorIsOpen ? "door.left.hand.open" : "door.left.hand.closed")
            )
            .foregroundStyle(tint)
            .frame(width: 42, height: 42)
            .background(tint.opacity(0.19), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text("Balcony Door").font(.headline)
                Text(
                    !store.balconyDoorIsAvailable
                        ? "Sensor unavailable"
                        : (store.balconyDoorIsOpen ? "Open" : "Closed and secure")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Circle().fill(tint).frame(width: 8, height: 8)
        }
        .padding(17)
        .orbitGlass(cornerRadius: 24, tint: tint)
    }
}

struct LivingRoomBalconyDoorCard: View {
    @EnvironmentObject private var store: HomeStore

    private var tint: Color {
        guard store.livingRoomBalconyDoorIsAvailable else { return .red }
        return store.livingRoomBalconyDoorIsOpen ? .orbitGold : .orbitTeal
    }

    private var symbol: String {
        guard store.livingRoomBalconyDoorIsAvailable else {
            return "exclamationmark.triangle.fill"
        }
        return store.livingRoomBalconyDoorIsOpen
            ? "door.left.hand.open"
            : "door.left.hand.closed"
    }

    private var subtitle: String {
        guard store.livingRoomBalconyDoorIsAvailable else { return "Sensor unavailable" }
        return store.livingRoomBalconyDoorIsOpen ? "Open" : "Closed and secure"
    }

    var body: some View {
        SensorStatusRow(
            title: "Living Room Balcony Door",
            subtitle: subtitle,
            symbol: symbol,
            tint: tint
        )
        .padding(17)
        .orbitGlass(cornerRadius: 24, tint: tint)
    }
}

struct LivingRoomCameraCard: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.orbitDesign) private var design

    let entityID: String

    @State private var player: AVPlayer?
    @State private var playbackPhase = CameraPlaybackPhase.idle
    @State private var userRequestedPlayback = false
    @State private var reloadGeneration = 0

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var isAvailable: Bool {
        store.isDemoMode || store.entityIsAvailable(entityID)
    }

    private var statusText: String {
        if store.isDemoMode { return "Live view appears when Home Assistant is connected" }
        if !isAvailable { return "Camera unavailable" }
        switch playbackPhase {
        case .idle:
            return "Ready to start"
        case .loading:
            return "Starting secure live stream…"
        case .playing:
            return "Live"
        case .failed(let message):
            return message
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "video.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.orbitTeal)
                    .frame(width: 38, height: 38)
                    .background(Color.orbitTeal.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Living Room Camera")
                        .font(.headline)
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(
                            playbackPhase.isFailure
                                ? AnyShapeStyle(Color.red)
                                : AnyShapeStyle(.secondary)
                        )
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if !store.isDemoMode, isAvailable, userRequestedPlayback {
                    Button {
                        stopStream()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.white)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .accessibilityLabel("Stop living room camera stream")
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.black.opacity(0.92), Color.orbitIndigo.opacity(0.30)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                if !store.isDemoMode, isAvailable, let player {
                    VideoPlayer(player: player)
                        .background(Color.black)
                }

                if store.isDemoMode || !isAvailable || !userRequestedPlayback {
                    VStack(spacing: 12) {
                        Image(systemName: isAvailable ? "video.fill" : "video.slash.fill")
                            .font(.system(size: isPad ? 44 : 36, weight: .light))
                            .foregroundStyle(Color.white.opacity(0.78))

                        Text(store.isDemoMode ? "Mi 360 Camera" : (isAvailable ? "Mi 360 Camera" : "Camera unavailable"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.82))

                        if !store.isDemoMode, isAvailable {
                            Button {
                                userRequestedPlayback = true
                                reloadGeneration += 1
                            } label: {
                                Label("Start Live View", systemImage: "play.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 17)
                                    .padding(.vertical, 11)
                                    .background(Color.orbitTeal.opacity(0.92), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.white)
                            .accessibilityHint("Starts the camera only while this screen is open")
                        }
                    }
                }

                if !store.isDemoMode, isAvailable, userRequestedPlayback {
                    switch playbackPhase {
                    case .idle:
                        EmptyView()

                    case .loading:
                        VStack(spacing: 10) {
                            ProgressView()
                                .tint(.white)
                            Text("Starting live view…")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.82))
                        }
                        .padding(16)
                        .background(.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 16))

                    case .failed:
                        Button {
                            reloadGeneration += 1
                        } label: {
                            Label("Try Again", systemImage: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)
                                .background(.black.opacity(0.68), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)

                    case .playing:
                        EmptyView()
                    }
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
            }
            .accessibilityElement(children: .contain)
        }
        .padding(18)
        .frame(maxWidth: isPad && design != .nova ? 760 : .infinity, alignment: .leading)
        .orbitGlass(cornerRadius: 26, tint: .orbitIndigo)
        .task(id: "\(entityID)|\(store.isDemoMode)|\(isAvailable)|\(userRequestedPlayback)|\(reloadGeneration)") {
            await startStream()
        }
        .onDisappear {
            stopStream()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase != .active else { return }
            stopStream()
        }
    }

    @MainActor
    private func startStream() async {
        guard userRequestedPlayback, !store.isDemoMode, isAvailable else { return }
        releasePlayer()
        playbackPhase = .loading

        for attempt in 0..<3 {
            do {
                let url = try await store.cameraStreamURL(entityID: entityID)
                try Task.checkCancellation()

                let item = AVPlayerItem(url: url)
                let streamPlayer = AVPlayer(playerItem: item)
                streamPlayer.isMuted = true
                player = streamPlayer
                streamPlayer.play()

                for _ in 0..<30 {
                    try await Task.sleep(for: .milliseconds(500))
                    switch item.status {
                    case .readyToPlay:
                        playbackPhase = .playing
                        return
                    case .failed:
                        throw item.error ?? HomeCommandError.unexpectedResponse
                    case .unknown:
                        continue
                    @unknown default:
                        continue
                    }
                }
                throw HomeCommandError.unexpectedResponse
            } catch is CancellationError {
                releasePlayer()
                return
            } catch {
                releasePlayer()
                guard attempt < 2 else {
                    playbackPhase = .failed("Live stream couldn't start")
                    return
                }
                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    return
                }
            }
        }
    }

    @MainActor
    private func stopStream() {
        releasePlayer()
        userRequestedPlayback = false
        playbackPhase = .idle
    }

    @MainActor
    private func releasePlayer() {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }
}

private enum CameraPlaybackPhase: Equatable {
    case idle
    case loading
    case playing
    case failed(String)

    var isFailure: Bool {
        if case .failed = self { return true }
        return false
    }
}

struct InkLevelCard: View {
    let title: String
    let level: Double?
    let tint: Color

    private var progress: Double {
        min(max((level ?? 0) / 100, 0), 1)
    }

    var body: some View {
        VStack(spacing: 13) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.07), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(level.map { "\(Int($0))%" } ?? "—")
                    .font(.headline.monospacedDigit())
            }
            .frame(width: 86, height: 86)

            Text(title)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .orbitGlass(cornerRadius: 25, tint: tint)
    }
}

private struct VacuumSummaryCard: View {
    @EnvironmentObject private var store: HomeStore
    let openVacuum: () -> Void

    var body: some View {
        Button {
            OrbitHaptics.tap()
            openVacuum()
        } label: {
            HStack(spacing: 15) {
                Image(systemName: OrbitSymbols.vacuum)
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(Color.orbitIndigo.gradient, in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text("Xiaomi S40 Pro")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(
                        store.vacuumIsAvailable
                            ? "\(store.vacuumState.capitalized) · \(store.vacuumBattery.map { "\($0)%" } ?? "Battery —")"
                            : "Unavailable"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
            }
            .padding(18)
            .orbitGlass(cornerRadius: 26, tint: .orbitIndigo, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
    }
}

private struct CleaningZonesCard: View {
    @EnvironmentObject private var store: HomeStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Quick Cleaning Zones")
                .font(.title3.weight(.bold))

            ForEach(VacuumRoom.all) { room in
                Button {
                    OrbitHaptics.tap()
                    Task { await store.cleanRooms([room]) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: room.symbol)
                            .foregroundStyle(Color.orbitIndigo)
                            .frame(width: 34, height: 34)
                            .background(Color.orbitIndigo.opacity(0.12), in: Circle())
                        Text(room.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "play.circle.fill")
                            .foregroundStyle(Color.orbitTeal)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(OrbitPressStyle())
            }
        }
        .padding(18)
        .orbitGlass(cornerRadius: 27, tint: .orbitIndigo)
    }
}

struct AutomationsView: View {
    @EnvironmentObject private var store: HomeStore
    var wrapsInNavigationStack = true

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var orderedProfiles: [HouseholdProfile] {
        [store.selectedProfile] + HouseholdProfile.allCases.filter { $0 != store.selectedProfile }
    }

    var body: some View {
        Group {
            if wrapsInNavigationStack {
                NavigationStack { scenesContent }
            } else {
                scenesContent
            }
        }
    }

    private var scenesContent: some View {
        ZStack {
            AmbientBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 25) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Scenes")
                                .font(.largeTitle.weight(.bold))
                            Text("Personal routines first, whole-home actions always available")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        if store.selectedProfile == .theo {
                            TimedRoutinesSection()
                        }

                        ForEach(orderedProfiles) { profile in
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text(profile == store.selectedProfile ? "For You" : "For \(profile.displayName)")
                                        .font(.title3.weight(.bold))
                                    Spacer()
                                    if profile == store.selectedProfile {
                                        Text("\(profile.displayName.uppercased()) PROFILE")
                                            .font(.caption2.weight(.bold))
                                            .tracking(1)
                                            .foregroundStyle(Color.orbitTeal)
                                    }
                                }

                                ForEach(SceneKind.quickScenes(for: profile)) { scene in
                                    AutomationRow(scene: scene, isReady: store.sceneIsReady(scene)) {
                                        Task { await store.runScene(scene) }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            Text("Whole Home")
                                .font(.title3.weight(.bold))
                            ForEach(SceneKind.wholeHomeScenes) { scene in
                                AutomationRow(scene: scene, isReady: store.sceneIsReady(scene)) {
                                    Task { await store.runScene(scene) }
                                }
                            }
                        }

                        if store.selectedProfile != .theo {
                            TimedRoutinesSection()
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Label("Built for reliable routines", systemImage: "brain.head.profile.fill")
                                .font(.headline)
                            Text("Direct actions work immediately. Good Night scenes stay optional until you define exactly what each person wants Home Assistant to do.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(18)
                        .orbitGlass(cornerRadius: 24, tint: .orbitPurple)
                }
                .orbitEntrance(enabled: !isPad, distance: 8)
                .frame(maxWidth: isPad ? 980 : .infinity, alignment: .leading)
                .padding(.horizontal, isPad ? 28 : 20)
                .padding(.top, isPad ? 18 : 12)
                .padding(.bottom, isPad ? 54 : 110)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct AutomationRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activationCount = 0

    let scene: SceneKind
    let isReady: Bool
    let action: () -> Void

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        Button {
            activationCount += 1
            OrbitHaptics.tap()
            action()
        } label: {
            HStack(spacing: 15) {
                Image(systemName: scene.symbol)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(scene.orbitTint.gradient, in: Circle())
                    .shadow(color: scene.orbitTint.opacity(0.3), radius: 10, y: 4)
                    .symbolEffect(.bounce, options: .speed(1.2), value: activationCount)

                VStack(alignment: .leading, spacing: 3) {
                    Text(scene.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(scene.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(isReady ? "Ready" : "Needs script")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isReady ? Color.orbitTeal : Color.orbitGold)

                Image(systemName: "play.circle.fill")
                    .font(.title3)
                    .foregroundStyle(scene.orbitTint)
            }
            .padding(17)
            .orbitGlass(cornerRadius: 24, tint: scene.orbitTint, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
        .animation(
            OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
            value: isReady
        )
    }
}
