import Foundation
import SwiftUI
import UIKit

/// An interactive 3D dollhouse view of the home, drawn from simple polygons.
/// This public edition uses a fictional floor plan.
struct InteractiveRoomsPage: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let openRoom: (HomeRoom) -> Void

    @State private var selectedRoom: HomeRoom?
    @State private var camera = FloorPlanCamera.canonical
    @State private var navigationTask: Task<Void, Never>?
    @State private var resetTask: Task<Void, Never>?

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        ZStack {
            RoomsDollhouseBackground()

            VStack(alignment: .leading, spacing: 0) {
                Text("Rooms")
                    .font(.largeTitle.weight(.bold))
                    .padding(.horizontal, OrbitSpacing.page)
                    .padding(.top, 12)

                GeometryReader { proxy in
                    let projection = FloorPlanProjection(size: proxy.size, camera: camera)

                    ZStack {
                        FloorPlanCanvas(
                            projection: projection,
                            selectedRoom: selectedRoom,
                            activeRoomIDs: activeRoomIDs
                        )

                        FloorPlanLabelsLayer(
                            projection: projection,
                            selectedRoom: selectedRoom,
                            activeRoomIDs: activeRoomIDs
                        )

                        FloorPlanGestureSurface(
                            camera: $camera,
                            onInteractionBegan: beginInteraction,
                            onTap: { location in
                                guard let room = hitRegion(
                                    at: location,
                                    projection: FloorPlanProjection(
                                        size: proxy.size,
                                        camera: camera
                                    )
                                )?.room else { return }
                                select(room, animated: true)
                            }
                        )
                    }
                    .contentShape(Rectangle())
                    .accessibilityRepresentation {
                        roomAccessibilityElements
                    }
                }
                .padding(.horizontal, 5)

                cameraControls
                    .padding(.horizontal, 22)
                    .padding(.bottom, 10)
            }
        }
        .onAppear {
            selectedRoom = nil
        }
        .onDisappear {
            navigationTask?.cancel()
            navigationTask = nil
            resetTask?.cancel()
            resetTask = nil
        }
    }

    private var cameraControls: some View {
        Group {
            if camera.isCanonical {
                HStack(spacing: 11) {
                    Label("Orbit", systemImage: "rotate.3d")
                    Divider().frame(height: 16)
                    Label("Zoom", systemImage: "arrow.up.left.and.arrow.down.right")
                    Divider().frame(height: 16)
                    Label("Move", systemImage: "hand.draw")
                }
                .transition(.opacity)
            } else {
                Button {
                    OrbitHaptics.tap()
                    resetCamera()
                } label: {
                    Label("Reset view", systemImage: "viewfinder.circle")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: 330, minHeight: 45)
        .padding(.horizontal, 17)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
        .frame(maxWidth: .infinity)
        .animation(
            OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad),
            value: camera.isCanonical
        )
    }

    private var activeRoomIDs: Set<String> {
        Set(HomeRoom.allCases.filter(roomIsActive).map(\.id))
    }

    private var roomAccessibilityElements: some View {
        VStack {
            ForEach(OrbitFloorPlanGeometry.regions) { region in
                if let room = region.room {
                    Button(room.name) {
                        select(room, animated: false)
                    }
                    .accessibilityLabel(room.name)
                    .accessibilityValue(roomSummary(room))
                    .accessibilityHint("Opens room controls")
                } else {
                    Text(accessibilityName(for: region))
                }
            }
        }
    }

    private func accessibilityName(for region: FloorPlanRegion) -> String {
        switch region.id {
        case "hallways": "Hallways"
        case "hall-bathroom": "Hall bathroom"
        case "service-bathroom": "Service bathroom"
        default: region.name
        }
    }

    private func beginInteraction() {
        navigationTask?.cancel()
        navigationTask = nil
        resetTask?.cancel()
        resetTask = nil
    }

    private func select(_ room: HomeRoom, animated: Bool) {
        navigationTask?.cancel()
        selectedRoom = room
        OrbitHaptics.selection()

        guard animated && !reduceMotion else {
            openRoom(room)
            return
        }

        navigationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(115))
            guard !Task.isCancelled else { return }
            openRoom(room)
            navigationTask = nil
        }
    }

    private func resetCamera() {
        resetTask?.cancel()
        if reduceMotion {
            camera = .canonical
        } else {
            let start = camera
            let target = FloorPlanCamera.canonical
            let rotationDelta = FloorPlanCamera.shortestRotationDelta(
                from: start.rotation,
                to: target.rotation
            )

            resetTask = Task { @MainActor in
                // The kiosk uses fewer interpolation steps to reduce main-thread
                // invalidations while preserving a visually smooth reset.
                let frameCount = isPad ? 22 : 36
                for frame in 1...frameCount {
                    guard !Task.isCancelled else { return }
                    let progress = CGFloat(frame) / CGFloat(frameCount)
                    let eased = progress * progress * progress
                        * (progress * (progress * 6 - 15) + 10)
                    camera = FloorPlanCamera(
                        rotation: start.rotation + rotationDelta * Double(eased),
                        tilt: start.tilt + (target.tilt - start.tilt) * eased,
                        zoom: start.zoom + (target.zoom - start.zoom) * eased,
                        offset: CGSize(
                            width: start.offset.width
                                + (target.offset.width - start.offset.width) * eased,
                            height: start.offset.height
                                + (target.offset.height - start.offset.height) * eased
                        )
                    )
                    do {
                        try await Task.sleep(for: .milliseconds(isPad ? 20 : 16))
                    } catch {
                        return
                    }
                }
                guard !Task.isCancelled else { return }
                camera = target
                resetTask = nil
            }
        }
    }

    private func hitRegion(
        at location: CGPoint,
        projection: FloorPlanProjection
    ) -> FloorPlanRegion? {
        let worldPoint = projection.unproject(location)
        let isNeutralSpace = OrbitFloorPlanGeometry.regions
            .filter { $0.room == nil }
            .contains { region in
                region.polygons.contains { polygon in
                    polygonContains(worldPoint, polygon: polygon)
                }
            }
        if isNeutralSpace { return nil }

        if let exact = OrbitFloorPlanGeometry.interactiveRegions.first(where: { region in
            region.polygons.contains { polygon in
                polygonContains(worldPoint, polygon: polygon)
            }
        }) {
            return exact
        }

        // Labels remain comfortable 44-point targets at shallow camera angles.
        return OrbitFloorPlanGeometry.interactiveRegions
            .map { region in
                (region, hypot(
                    projection.project(region.labelPoint).x - location.x,
                    projection.project(region.labelPoint).y - location.y
                ))
            }
            .filter { $0.1 <= 24 }
            .min { $0.1 < $1.1 }?
            .0
    }

    private func polygonContains(
        _ point: FloorPlanPoint,
        polygon: [FloorPlanPoint]
    ) -> Bool {
        guard polygon.count > 2 else { return false }
        var inside = false
        var previous = polygon.count - 1

        for current in polygon.indices {
            let a = polygon[current]
            let b = polygon[previous]
            let denominator = (b.y - a.y) == 0 ? 0.000_001 : (b.y - a.y)
            let crosses = ((a.y > point.y) != (b.y > point.y))
                && (point.x < (b.x - a.x) * (point.y - a.y) / denominator + a.x)
            if crosses { inside.toggle() }
            previous = current
        }
        return inside
    }

    private func roomIsActive(_ room: HomeRoom) -> Bool {
        switch room {
        case .livingRoom:
            store.climateIsOn(store.catalog.livingRoomAC)
                || store.climateIsOn(store.catalog.sofaAC)
                || store.mediaIsOn(store.catalog.livingRoomTV)
        case .alexBedroom:
            store.lampsAreOn
                || store.ledsAreOn
                || store.entityIsOn(store.catalog.alexBackboardLEDs)
                || store.entityIsOn(store.catalog.alexBatteryBoxLights)
                || store.entityIsOn(store.catalog.alexTableLEDs)
                || store.acIsOn
                || store.appleTVIsOn
        case .miaBedroom:
            store.climateIsOn(store.catalog.miaAC)
                || store.mediaIsOn(store.catalog.miaTV)
                || store.entityIsOn(store.catalog.miaLEDs)
        case .masterBedroom:
            store.climateIsOn(store.catalog.masterBedroomAC)
                || store.mediaIsOn(store.catalog.masterBedroomTV)
        case .laundryRoom:
            store.entityIsOn(store.catalog.laundryFan)
        case .cleaning:
            false
        }
    }

    private func roomSummary(_ room: HomeRoom) -> String {
        switch room {
        case .livingRoom:
            let temperature = store.numericValue(for: store.catalog.livingRoomTemperature)
                .map { "\(Int($0.rounded())) degrees" } ?? "Temperature unavailable"
            let devicesOn = [
                store.climateIsOn(store.catalog.livingRoomAC),
                store.climateIsOn(store.catalog.sofaAC),
                store.mediaIsOn(store.catalog.livingRoomTV)
            ].filter { $0 }.count
            return "\(temperature), \(devicesOn) active devices"
        case .alexBedroom:
            let temperature = store.temperature
                .map { "\(Int($0.rounded())) degrees" } ?? "Temperature unavailable"
            let occupancy = store.bedroomPresenceIsAvailable
                ? (store.bedroomPresenceIsDetected ? "Occupied" : "Empty")
                : "Presence unavailable"
            return "\(temperature), \(occupancy)"
        case .miaBedroom:
            let temperature = store.numericValue(for: store.catalog.miaTemperature)
                .map { "\(Int($0.rounded())) degrees" } ?? "Temperature unavailable"
            return "\(temperature), AC \(store.climateIsOn(store.catalog.miaAC) ? "on" : "off")"
        case .masterBedroom:
            let ac = store.climateIsOn(store.catalog.masterBedroomAC) ? "AC on" : "AC off"
            let tv = store.mediaIsOn(store.catalog.masterBedroomTV) ? "TV on" : "TV off"
            return "\(ac), \(tv)"
        case .laundryRoom:
            let temperature = store.numericValue(for: store.catalog.laundryTemperature)
                .map { "\(Int($0.rounded())) degrees" } ?? "Temperature unavailable"
            let fan = store.entityIsOn(store.catalog.laundryFan) ? "fan on" : "fan off"
            return "\(temperature), \(fan)"
        case .cleaning:
            return "Cleaning controls"
        }
    }
}

private struct RoomsDollhouseBackground: View {
    var body: some View {
        ZStack {
            Color(red: 0.005, green: 0.009, blue: 0.020)
            LinearGradient(
                colors: [
                    Color(red: 0.025, green: 0.045, blue: 0.095),
                    Color(red: 0.008, green: 0.012, blue: 0.028),
                    Color.black.opacity(0.98)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color.orbitIndigo.opacity(0.15), .clear],
                center: UnitPoint(x: 0.66, y: 0.38),
                startRadius: 10,
                endRadius: 330
            )
        }
        .ignoresSafeArea()
    }
}

/// A direct-manipulation surface tailored to the dollhouse: one finger orbits,
/// while two fingers pan and pinch around the point beneath them. Keeping this
/// in one recognizer avoids the jumps caused by competing SwiftUI gestures.
private struct FloorPlanGestureSurface: UIViewRepresentable {
    @Binding var camera: FloorPlanCamera
    let onInteractionBegan: () -> Void
    let onTap: (CGPoint) -> Void

    func makeUIView(context: Context) -> FloorPlanTouchView {
        let view = FloorPlanTouchView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isMultipleTouchEnabled = true
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: FloorPlanTouchView, context: Context) {
        if !view.isInteracting {
            view.camera = camera
        }
        view.onInteractionBegan = onInteractionBegan
        view.onTap = onTap
        view.onCameraChange = { updatedCamera in
            camera = updatedCamera
        }
    }
}

private final class FloorPlanTouchView: UIView {
    var camera = FloorPlanCamera.canonical
    var onInteractionBegan: (() -> Void)?
    var onCameraChange: ((FloorPlanCamera) -> Void)?
    var onTap: ((CGPoint) -> Void)?

    private var startCamera = FloorPlanCamera.canonical
    private var touchOrigins: [ObjectIdentifier: CGPoint] = [:]
    private var pinchAnchor: FloorPlanPoint?
    private var gestureStartTime: TimeInterval = 0
    private var maximumMovement: CGFloat = 0
    private var usedMultipleTouches = false

    var isInteracting: Bool { !touchOrigins.isEmpty }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if touchOrigins.isEmpty {
            onInteractionBegan?()
            gestureStartTime = event?.timestamp ?? 0
            maximumMovement = 0
            usedMultipleTouches = false
        }
        resetOrigins(with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let active = activeTouches(in: event)
        guard !active.isEmpty else { return }

        if active.count == 1, let touch = active.first {
            guard !usedMultipleTouches else { return }
            let key = ObjectIdentifier(touch)
            guard let origin = touchOrigins[key] else {
                resetOrigins(with: event)
                return
            }
            let location = touch.location(in: self)
            let translation = CGSize(
                width: location.x - origin.x,
                height: location.y - origin.y
            )
            maximumMovement = max(
                maximumMovement,
                hypot(translation.width, translation.height)
            )

            var updated = startCamera
            let zoomDamping = max(startCamera.zoom, 0.01).squareRoot()
            updated.rotation = FloorPlanCamera.normalizedRotation(
                startCamera.rotation - Double(translation.width * 0.20 / zoomDamping)
            )
            updated.tilt = FloorPlanCamera.clamp(
                startCamera.tilt + translation.height / (460 * zoomDamping),
                to: 0.50...1.08
            )
            publish(updated)
            return
        }

        usedMultipleTouches = true
        let touches = Array(active.prefix(2))
        guard touches.count == 2,
              let firstOrigin = touchOrigins[ObjectIdentifier(touches[0])],
              let secondOrigin = touchOrigins[ObjectIdentifier(touches[1])],
              let anchor = pinchAnchor else {
            resetOrigins(with: event)
            return
        }

        let first = touches[0].location(in: self)
        let second = touches[1].location(in: self)
        let startDistance = max(hypot(
            secondOrigin.x - firstOrigin.x,
            secondOrigin.y - firstOrigin.y
        ), 1)
        let currentDistance = max(hypot(second.x - first.x, second.y - first.y), 1)
        let centroid = CGPoint(
            x: (first.x + second.x) / 2,
            y: (first.y + second.y) / 2
        )

        var updated = startCamera
        updated.zoom = FloorPlanCamera.clamp(
            startCamera.zoom * (currentDistance / startDistance),
            to: 0.62...3.20
        )

        let anchorPosition = FloorPlanProjection(size: bounds.size, camera: updated)
            .project(anchor)
        updated.offset.width += centroid.x - anchorPosition.x
        updated.offset.height += centroid.y - anchorPosition.y
        updated.offset.width = FloorPlanCamera.clamp(
            updated.offset.width,
            to: -(bounds.width * 1.35)...(bounds.width * 1.35)
        )
        updated.offset.height = FloorPlanCamera.clamp(
            updated.offset.height,
            to: -(bounds.height * 1.15)...(bounds.height * 1.15)
        )
        publish(updated)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let active = activeTouches(in: event)
        if active.isEmpty {
            let elapsed = (event?.timestamp ?? gestureStartTime) - gestureStartTime
            if !usedMultipleTouches,
               maximumMovement < 8,
               elapsed < 0.45,
               let touch = touches.first {
                onTap?(touch.location(in: self))
            }
            clearGesture()
        } else {
            usedMultipleTouches = true
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if activeTouches(in: event).isEmpty {
            clearGesture()
        } else {
            usedMultipleTouches = true
        }
    }

    private func resetOrigins(with event: UIEvent?) {
        let active = activeTouches(in: event)
        startCamera = camera
        touchOrigins = Dictionary(
            uniqueKeysWithValues: active.map {
                (ObjectIdentifier($0), $0.location(in: self))
            }
        )

        guard active.count >= 2 else {
            pinchAnchor = nil
            return
        }
        usedMultipleTouches = true
        let touches = Array(active.prefix(2))
        let centroid = CGPoint(
            x: (touches[0].location(in: self).x + touches[1].location(in: self).x) / 2,
            y: (touches[0].location(in: self).y + touches[1].location(in: self).y) / 2
        )
        pinchAnchor = FloorPlanProjection(size: bounds.size, camera: startCamera)
            .unproject(centroid)
    }

    private func activeTouches(in event: UIEvent?) -> [UITouch] {
        (event?.touches(for: self) ?? [])
            .filter { touch in
                touch.phase == .began || touch.phase == .moved || touch.phase == .stationary
            }
            .sorted { ObjectIdentifier($0).hashValue < ObjectIdentifier($1).hashValue }
    }

    private func publish(_ updated: FloorPlanCamera) {
        camera = updated
        onCameraChange?(updated)
    }

    private func clearGesture() {
        touchOrigins.removeAll()
        pinchAnchor = nil
        maximumMovement = 0
        usedMultipleTouches = false
    }
}

private struct FloorPlanCamera: Equatable {
    var rotation: Double
    var tilt: CGFloat
    var zoom: CGFloat
    var offset: CGSize

    static let canonical = FloorPlanCamera(
        rotation: 43,
        tilt: 0.86,
        zoom: 1.0,
        offset: CGSize(width: 0, height: -4)
    )

    var isCanonical: Bool {
        abs(Self.shortestRotationDelta(from: rotation, to: Self.canonical.rotation)) < 0.30
            && abs(tilt - Self.canonical.tilt) < 0.006
            && abs(zoom - Self.canonical.zoom) < 0.006
            && hypot(
                offset.width - Self.canonical.offset.width,
                offset.height - Self.canonical.offset.height
            ) < 0.75
    }

    static func clamp<T: Comparable>(_ value: T, to range: ClosedRange<T>) -> T {
        min(max(value, range.lowerBound), range.upperBound)
    }

    static func normalizedRotation(_ rotation: Double) -> Double {
        let value = rotation.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }

    static func shortestRotationDelta(from start: Double, to target: Double) -> Double {
        var delta = normalizedRotation(target) - normalizedRotation(start)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        return delta
    }
}

private struct FloorPlanProjection: Equatable {
    let size: CGSize
    let camera: FloorPlanCamera
    private let cosine: CGFloat
    private let sine: CGFloat
    private let scale: CGFloat
    private let projectedCenter: CGPoint

    private static let worldCenter: FloorPlanPoint = {
        let points = OrbitFloorPlanGeometry.allPoints
        let minimumX = points.map(\.x).min() ?? 0
        let maximumX = points.map(\.x).max() ?? 0
        let minimumY = points.map(\.y).min() ?? 0
        let maximumY = points.map(\.y).max() ?? 0
        return FloorPlanPoint(
            x: (minimumX + maximumX) / 2,
            y: (minimumY + maximumY) / 2
        )
    }()

    private static let canonicalProjectedCenter: CGPoint = {
        let radians = FloorPlanCamera.canonical.rotation * .pi / 180
        let cosine = CGFloat(cos(radians))
        let sine = CGFloat(sin(radians))
        let points = OrbitFloorPlanGeometry.allPoints.map {
            projectedUnitPoint(
                $0,
                cosine: cosine,
                sine: sine,
                tilt: FloorPlanCamera.canonical.tilt
            )
        }
        let xValues = points.map(\.x)
        let yValues = points.map(\.y)
        return CGPoint(
            x: ((xValues.min() ?? 0) + (xValues.max() ?? 0)) / 2,
            y: ((yValues.min() ?? 0) + (yValues.max() ?? 0)) / 2
        )
    }()

    init(size: CGSize, camera: FloorPlanCamera) {
        self.size = size
        self.camera = camera

        let radians = camera.rotation * .pi / 180
        let cosine = CGFloat(cos(radians))
        let sine = CGFloat(sin(radians))
        self.cosine = cosine
        self.sine = sine

        self.projectedCenter = Self.canonicalProjectedCenter

        let canonicalRadians = FloorPlanCamera.canonical.rotation * .pi / 180
        let canonicalCosine = CGFloat(cos(canonicalRadians))
        let canonicalSine = CGFloat(sin(canonicalRadians))
        let reference = OrbitFloorPlanGeometry.allPoints.map {
            Self.projectedUnitPoint(
                $0,
                cosine: canonicalCosine,
                sine: canonicalSine,
                tilt: FloorPlanCamera.canonical.tilt
            )
        }
        let xValues = reference.map(\.x)
        let yValues = reference.map(\.y)
        let width = max((xValues.max() ?? 1) - (xValues.min() ?? 0), 1)
        let height = max((yValues.max() ?? 1) - (yValues.min() ?? 0), 1)
        let horizontal = max((size.width - 38) / width, 1)
        let vertical = max((size.height - 66) / height, 1)
        self.scale = min(horizontal, vertical) * camera.zoom
    }

    func project(_ point: FloorPlanPoint, elevation: CGFloat = 0) -> CGPoint {
        let projected = Self.projectedUnitPoint(
            point,
            cosine: cosine,
            sine: sine,
            tilt: camera.tilt
        )
        return CGPoint(
            x: size.width / 2 + camera.offset.width + (projected.x - projectedCenter.x) * scale,
            y: size.height / 2 + camera.offset.height + (projected.y - projectedCenter.y) * scale - elevation
        )
    }

    func unproject(_ point: CGPoint) -> FloorPlanPoint {
        let projectedX = (point.x - size.width / 2 - camera.offset.width) / scale
            + projectedCenter.x
        let projectedY = (point.y - size.height / 2 - camera.offset.height) / scale
            + projectedCenter.y
        let rotatedX = projectedX
        let rotatedY = projectedY / camera.tilt
        let x = rotatedX * cosine + rotatedY * sine
        let y = -rotatedX * sine + rotatedY * cosine
        return FloorPlanPoint(
            x: Double(x) + Self.worldCenter.x,
            y: Double(y) + Self.worldCenter.y
        )
    }

    private static func projectedUnitPoint(
        _ point: FloorPlanPoint,
        cosine: CGFloat,
        sine: CGFloat,
        tilt: CGFloat
    ) -> CGPoint {
        let x = CGFloat(point.x - worldCenter.x)
        let y = CGFloat(point.y - worldCenter.y)
        return CGPoint(
            x: x * cosine - y * sine,
            y: (x * sine + y * cosine) * tilt
        )
    }
}

private struct FloorPlanCanvas: View, Equatable {
    let projection: FloorPlanProjection
    let selectedRoom: HomeRoom?
    let activeRoomIDs: Set<String>

    var body: some View {
        Canvas(
            opaque: false,
            colorMode: .nonLinear,
            rendersAsynchronously: UIDevice.current.userInterfaceIdiom == .pad
        ) { context, size in
            drawModel(in: &context, size: size)
        }
        .accessibilityHidden(true)
    }

    private func drawModel(in context: inout GraphicsContext, size: CGSize) {
        drawSlab(in: &context)
        drawRoomFloors(in: &context, size: size)
        drawFixtures(in: &context)
        drawFurniture(in: &context)
        drawWalls(in: &context)
    }

    private func drawSlab(in context: inout GraphicsContext) {
        let lowerFootprint = compoundPath(
            polygons: OrbitFloorPlanGeometry.footprintPolygons,
            elevation: -11
        )
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.86), radius: 22, x: 0, y: 20))
            layer.fill(lowerFootprint, with: .color(Color(red: 0.010, green: 0.015, blue: 0.030)))
        }

        let exterior = OrbitFloorPlanGeometry.walls
            .filter { $0.style == .exterior }
            .sorted { wallDepth($0) < wallDepth($1) }
        for wall in exterior {
            let face = facePath(for: wall, lowerElevation: -11, upperElevation: 0)
            context.fill(
                face,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.060, green: 0.073, blue: 0.115),
                        Color(red: 0.012, green: 0.018, blue: 0.035)
                    ]),
                    startPoint: projection.project(wall.start),
                    endPoint: projection.project(wall.start, elevation: -11)
                )
            )
        }

        context.fill(
            compoundPath(polygons: OrbitFloorPlanGeometry.footprintPolygons),
            with: .color(Color(red: 0.045, green: 0.055, blue: 0.090))
        )
    }

    private func drawRoomFloors(in context: inout GraphicsContext, size: CGSize) {
        for region in OrbitFloorPlanGeometry.regions {
            let color = region.colorRole.color
            let selected = region.room.map { $0 == selectedRoom } == true
            let active = region.room.map { activeRoomIDs.contains($0.id) } == true
            let isInteractive = region.room != nil

            for polygon in region.polygons {
                let regionPath = path(for: polygon)
                context.drawLayer { layer in
                    if isInteractive {
                        layer.addFilter(
                            .shadow(
                                color: color.opacity(
                                    selected ? 0.90 : (active ? 0.66 : 0.42)
                                ),
                                radius: selected ? 18 : (active ? 13 : 9)
                            )
                        )
                    }
                    layer.fill(
                        regionPath,
                        with: .linearGradient(
                            Gradient(colors: [
                                color.opacity(
                                    isInteractive
                                        ? (selected ? 0.72 : (active ? 0.62 : 0.52))
                                        : 0.31
                                ),
                                color.opacity(
                                    isInteractive
                                        ? (selected ? 0.46 : (active ? 0.38 : 0.30))
                                        : 0.19
                                ),
                                Color(red: 0.035, green: 0.045, blue: 0.080).opacity(0.98)
                            ]),
                            startPoint: CGPoint(x: size.width * 0.18, y: size.height * 0.12),
                            endPoint: CGPoint(x: size.width * 0.82, y: size.height * 0.88)
                        )
                    )
                    layer.stroke(
                        regionPath,
                        with: .color(
                            color.opacity(
                                isInteractive ? (selected ? 1.0 : 0.88) : 0.42
                            )
                        ),
                        lineWidth: selected ? 2.1 : (isInteractive ? 1.35 : 0.8)
                    )
                }
            }
        }
    }

    private func drawFixtures(in context: inout GraphicsContext) {
        for fixture in OrbitFloorPlanGeometry.fixtures {
            let lower = path(for: fixture.polygon, elevation: -4)
            let upper = path(for: fixture.polygon)
            context.fill(lower, with: .color(.black.opacity(0.86)))
            context.fill(upper, with: .color(Color(red: 0.006, green: 0.010, blue: 0.020)))
            context.stroke(
                upper,
                with: .color(Color.orbitIndigo.opacity(0.45)),
                style: StrokeStyle(lineWidth: 1.2, lineJoin: .miter)
            )
        }
    }

    private func drawFurniture(in context: inout GraphicsContext) {
        let furniture = OrbitFloorPlanGeometry.furniture.sorted {
            projection.project($0.center).y < projection.project($1.center).y
        }

        for item in furniture {
            let accent = furnitureAccent(for: item)
            let footprint = furnitureRectangle(for: item)
            let lower = path(for: footprint, elevation: 0)
            let top = path(for: footprint, elevation: 4)

            context.fill(lower, with: .color(Color.black.opacity(0.82)))
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(0.72), radius: 5, x: 0, y: 4))
                layer.fill(
                    top,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.105, green: 0.115, blue: 0.145),
                            Color(red: 0.040, green: 0.045, blue: 0.060)
                        ]),
                        startPoint: projection.project(footprint[0], elevation: 4),
                        endPoint: projection.project(footprint[2], elevation: 4)
                    )
                )
                layer.stroke(top, with: .color(accent.opacity(0.48)), lineWidth: 1.0)
            }

            switch item.kind {
            case .bed:
                drawBedDetails(item, accent: accent, in: &context)
            case .sofa:
                drawSofaDetails(item, accent: accent, in: &context)
            case .island:
                drawIslandDetails(item, accent: accent, in: &context)
            }
        }
    }

    private func drawBedDetails(
        _ item: FloorPlanFurniture,
        accent: Color,
        in context: inout GraphicsContext
    ) {
        let headboard = furnitureRectangle(
            for: item,
            widthScale: 0.90,
            depthScale: 0.13,
            localOffset: .init(x: 0, y: -item.depth * 0.40)
        )
        context.fill(
            path(for: headboard, elevation: 5),
            with: .color(Color.black.opacity(0.62))
        )

        for side in [-1.0, 1.0] {
            let pillow = furnitureRectangle(
                for: item,
                widthScale: 0.32,
                depthScale: 0.20,
                localOffset: .init(
                    x: side * item.width * 0.20,
                    y: -item.depth * 0.22
                )
            )
            context.fill(
                path(for: pillow, elevation: 5),
                with: .color(Color.white.opacity(0.12))
            )
        }

        let blanket = furnitureRectangle(
            for: item,
            widthScale: 0.88,
            depthScale: 0.42,
            localOffset: .init(x: 0, y: item.depth * 0.20)
        )
        context.fill(
            path(for: blanket, elevation: 5),
            with: .color(accent.opacity(0.19))
        )
    }

    private func drawSofaDetails(
        _ item: FloorPlanFurniture,
        accent: Color,
        in context: inout GraphicsContext
    ) {
        let horizontal = item.width >= item.depth
        let back = furnitureRectangle(
            for: item,
            widthScale: horizontal ? 0.90 : 0.20,
            depthScale: horizontal ? 0.20 : 0.90,
            localOffset: .init(
                x: horizontal ? 0 : -item.width * 0.34,
                y: horizontal ? -item.depth * 0.34 : 0
            )
        )
        let seat = furnitureRectangle(
            for: item,
            widthScale: horizontal ? 0.78 : 0.48,
            depthScale: horizontal ? 0.48 : 0.78,
            localOffset: .init(
                x: horizontal ? 0 : item.width * 0.10,
                y: horizontal ? item.depth * 0.09 : 0
            )
        )
        context.fill(
            path(for: back, elevation: 5),
            with: .color(Color.black.opacity(0.60))
        )
        context.fill(
            path(for: seat, elevation: 5),
            with: .color(accent.opacity(0.12))
        )
    }

    private func drawIslandDetails(
        _ item: FloorPlanFurniture,
        accent: Color,
        in context: inout GraphicsContext
    ) {
        let inset = furnitureRectangle(
            for: item,
            widthScale: 0.70,
            depthScale: 0.88
        )
        context.fill(
            path(for: inset, elevation: 5),
            with: .color(accent.opacity(0.12))
        )

        for position in [-0.28, 0.0, 0.28] {
            let point = furniturePoint(
                for: item,
                localOffset: .init(
                    x: item.width * 0.70,
                    y: item.depth * position
                )
            )
            let center = projection.project(point, elevation: 4)
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - 2.5, y: center.y - 1.8, width: 5, height: 3.6)),
                with: .color(Color(red: 0.09, green: 0.10, blue: 0.19))
            )
        }
    }

    private func furnitureAccent(for item: FloorPlanFurniture) -> Color {
        if item.id.hasPrefix("master") { return FloorPlanColorRole.master.color }
        if item.id.hasPrefix("mia") { return FloorPlanColorRole.mia.color }
        if item.id.hasPrefix("alex") { return FloorPlanColorRole.alex.color }
        return FloorPlanColorRole.living.color
    }

    private func furnitureRectangle(
        for item: FloorPlanFurniture,
        widthScale: Double = 1,
        depthScale: Double = 1,
        localOffset: FloorPlanPoint = .init(x: 0, y: 0)
    ) -> [FloorPlanPoint] {
        let halfWidth = item.width * widthScale / 2
        let halfDepth = item.depth * depthScale / 2
        let corners: [FloorPlanPoint] = [
            FloorPlanPoint(x: -halfWidth, y: -halfDepth),
            FloorPlanPoint(x: halfWidth, y: -halfDepth),
            FloorPlanPoint(x: halfWidth, y: halfDepth),
            FloorPlanPoint(x: -halfWidth, y: halfDepth)
        ]
        var result: [FloorPlanPoint] = []
        result.reserveCapacity(corners.count)
        for corner in corners {
            let offset = FloorPlanPoint(
                x: corner.x + localOffset.x,
                y: corner.y + localOffset.y
            )
            result.append(furniturePoint(
                for: item,
                localOffset: offset
            ))
        }
        return result
    }

    private func furniturePoint(
        for item: FloorPlanFurniture,
        localOffset: FloorPlanPoint
    ) -> FloorPlanPoint {
        let radians = item.rotation * .pi / 180
        let cosine = cos(radians)
        let sine = sin(radians)
        return FloorPlanPoint(
            x: item.center.x + localOffset.x * cosine - localOffset.y * sine,
            y: item.center.y + localOffset.x * sine + localOffset.y * cosine
        )
    }

    private func drawWalls(in context: inout GraphicsContext) {
        let walls = OrbitFloorPlanGeometry.walls.sorted { wallDepth($0) < wallDepth($1) }

        for wall in walls {
            let topElevation: CGFloat = wall.style == .exterior ? 14 : 12
            let face = facePath(for: wall, lowerElevation: 0, upperElevation: topElevation)
            context.fill(
                face,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.085, green: 0.095, blue: 0.135),
                        Color(red: 0.030, green: 0.035, blue: 0.055)
                    ]),
                    startPoint: projection.project(wall.start, elevation: topElevation),
                    endPoint: projection.project(wall.start)
                )
            )
        }

        var exteriorTop = Path()
        if let first = OrbitFloorPlanGeometry.footprint.first {
            exteriorTop.move(to: projection.project(first, elevation: 14))
            for point in OrbitFloorPlanGeometry.footprint.dropFirst() {
                exteriorTop.addLine(to: projection.project(point, elevation: 14))
            }
            exteriorTop.closeSubpath()
        }
        context.stroke(
            exteriorTop,
            with: .color(Color(red: 0.075, green: 0.085, blue: 0.125)),
            style: StrokeStyle(lineWidth: 6.6, lineCap: .round, lineJoin: .round)
        )

        var interiorTop = Path()
        for wall in OrbitFloorPlanGeometry.walls where wall.style == .interior {
            interiorTop.move(to: projection.project(wall.start, elevation: 12))
            interiorTop.addLine(to: projection.project(wall.end, elevation: 12))
        }
        context.stroke(
            interiorTop,
            with: .color(Color(red: 0.070, green: 0.080, blue: 0.115)),
            style: StrokeStyle(lineWidth: 5.2, lineCap: .round, lineJoin: .round)
        )
    }

    private func wallDepth(_ wall: FloorPlanWall) -> CGFloat {
        let start = projection.project(wall.start)
        let end = projection.project(wall.end)
        return (start.y + end.y) / 2
    }

    private func facePath(
        for wall: FloorPlanWall,
        lowerElevation: CGFloat,
        upperElevation: CGFloat
    ) -> Path {
        var face = Path()
        face.move(to: projection.project(wall.start, elevation: upperElevation))
        face.addLine(to: projection.project(wall.end, elevation: upperElevation))
        face.addLine(to: projection.project(wall.end, elevation: lowerElevation))
        face.addLine(to: projection.project(wall.start, elevation: lowerElevation))
        face.closeSubpath()
        return face
    }

    private func compoundPath(
        polygons: [[FloorPlanPoint]],
        elevation: CGFloat = 0
    ) -> Path {
        var result = Path()
        for polygon in polygons {
            result.addPath(path(for: polygon, elevation: elevation))
        }
        return result
    }

    private func path(
        for points: [FloorPlanPoint],
        elevation: CGFloat = 0
    ) -> Path {
        var result = Path()
        guard let first = points.first else { return result }
        result.move(to: projection.project(first, elevation: elevation))
        for point in points.dropFirst() {
            result.addLine(to: projection.project(point, elevation: elevation))
        }
        result.closeSubpath()
        return result
    }
}

private struct FloorPlanLabelsLayer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var roomLabelSize: CGFloat = 10.5
    @ScaledMetric(relativeTo: .caption2) private var neutralLabelSize: CGFloat = 8.4

    let projection: FloorPlanProjection
    let selectedRoom: HomeRoom?
    let activeRoomIDs: Set<String>

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        ZStack {
            ForEach(OrbitFloorPlanGeometry.regions) { region in
                let selected = region.room.map { $0 == selectedRoom } == true
                let active = region.room.map { activeRoomIDs.contains($0.id) } == true
                let color = region.colorRole.color

                HStack(spacing: 4) {
                    if active {
                        Circle()
                            .fill(color)
                            .frame(width: 4.5, height: 4.5)
                            .shadow(color: color, radius: 4)
                    }
                    Text(region.name)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .font(
                    .system(
                        size: region.room == nil
                            ? min(neutralLabelSize, 11.0)
                            : min(roomLabelSize, 13.0),
                        weight: region.room == nil ? .medium : .semibold,
                        design: .rounded
                    )
                )
                .foregroundStyle(region.room == nil ? Color.white.opacity(0.68) : .white)
                .padding(.horizontal, selected ? 7 : 2)
                .padding(.vertical, selected ? 4 : 2)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(selected ? 0.48 : 0))
                        .overlay(
                            Capsule()
                                .stroke(color.opacity(selected ? 0.75 : 0), lineWidth: 1)
                        )
                )
                .shadow(color: .black.opacity(0.88), radius: 3, x: 0, y: 1)
                .position(projection.project(region.labelPoint, elevation: 3))
            }

            ForEach(Array(OrbitFloorPlanGeometry.zoneLabels.enumerated()), id: \.offset) { _, label in
                Text(label.name)
                    .font(
                        .system(
                            size: min(neutralLabelSize, 11.0),
                            weight: .medium,
                            design: .rounded
                        )
                    )
                    .foregroundStyle(Color.white.opacity(0.70))
                    .shadow(color: .black.opacity(0.9), radius: 3, x: 0, y: 1)
                    .position(projection.project(label.point, elevation: 3))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(
            OrbitMotion.quick(reduceMotion: reduceMotion, isPad: isPad),
            value: selectedRoom
        )
    }
}

private extension FloorPlanColorRole {
    var color: Color {
        switch self {
        case .living: Color(red: 0.10, green: 0.40, blue: 1.00)
        case .alex: Color(red: 0.34, green: 0.78, blue: 0.20)
        case .mia: Color(red: 1.00, green: 0.22, blue: 0.70)
        case .master: Color(red: 1.00, green: 0.80, blue: 0.10)
        case .laundry: Color(red: 1.00, green: 0.20, blue: 0.14)
        case .neutral: Color(red: 0.27, green: 0.29, blue: 0.34)
        }
    }
}
