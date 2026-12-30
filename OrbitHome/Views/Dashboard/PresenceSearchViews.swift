import Foundation
import MapKit
import SwiftUI

/// Compact occupancy status intentionally matches the balcony-door row in the
/// Alex overview instead of introducing a second dashboard-sized analytics card.
struct AlexPresenceStatusRow: View {
    @EnvironmentObject private var store: HomeStore

    private var tint: Color {
        guard store.bedroomPresenceIsAvailable else { return .red }
        return store.bedroomPresenceIsDetected ? .orbitIndigo : .orbitTeal
    }

    private var symbol: String {
        guard store.bedroomPresenceIsAvailable else { return "exclamationmark.triangle.fill" }
        return store.bedroomPresenceIsDetected ? "person.fill" : "person"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            SensorStatusRow(
                title: "Bedroom Presence",
                subtitle: subtitle(at: context.date),
                symbol: symbol,
                tint: tint
            )
        }
    }

    private func subtitle(at date: Date) -> String {
        guard store.bedroomPresenceIsAvailable else { return "Sensor unavailable" }
        let state = store.bedroomPresenceIsDetected ? "Occupied" : "Empty"
        guard let changed = store.bedroomPresenceLastChanged else { return state }
        return "\(state) • \(relativeAge(from: changed, to: date))"
    }
}

/// Alex-only family information, kept to one compact row immediately beneath
/// occupancy. It acts as a portal to the detailed presence view.
struct FamilyPresenceStatusRow: View {
    @EnvironmentObject private var store: HomeStore

    private var tint: Color {
        store.familyHomeCount == store.familyPersonEntities.count ? .orbitTeal : .orbitGold
    }

    var body: some View {
        NavigationLink {
            FamilyPresenceDetailView()
        } label: {
            SensorStatusRow(
                title: "Family · \(store.familyHomeCount) of \(store.familyPersonEntities.count) home",
                subtitle: "Tap to view locations",
                symbol: "house.and.flag.fill",
                tint: tint
            )
        }
        .buttonStyle(OrbitPressStyle())
    }
}

@MainActor
private func transitionDate(for name: String, entityID: String, in store: HomeStore) -> Date? {
    if name == "Nora" || name == "Mia" || name == "Theo" {
        let state = store.state(for: entityID)?.state
        let isHome = state == "home" || state == "on"
        let timestampID: String
        if name == "Nora" {
            timestampID = isHome
                ? OrbitPreparedEntities.noraLastArrival
                : OrbitPreparedEntities.noraLastDeparture
        } else if name == "Mia" {
            timestampID = isHome
                ? OrbitPreparedEntities.miaLastArrival
                : OrbitPreparedEntities.miaLastDeparture
        } else {
            timestampID = isHome
                ? OrbitPreparedEntities.theoLastArrival
                : OrbitPreparedEntities.theoLastDeparture
        }
        if let prepared = OrbitDateParser.date(from: store.state(for: timestampID)?.state) {
            return prepared
        }
    }
    return OrbitDateParser.date(from: store.state(for: entityID)?.lastChanged)
}

private func relativeAge(from start: Date, to end: Date) -> String {
    let seconds = max(Int(end.timeIntervalSince(start)), 0)
    switch seconds {
    case 0..<60:
        return "just now"
    case 60..<3_600:
        return "\(seconds / 60) min ago"
    case 3_600..<86_400:
        let hours = seconds / 3_600
        return "\(hours) hr\(hours == 1 ? "" : "s") ago"
    default:
        let days = seconds / 86_400
        return "\(days) day\(days == 1 ? "" : "s") ago"
    }
}

struct QuickSearchPanel: View {
    @EnvironmentObject private var store: HomeStore
    let query: String
    let select: (OrbitSearchDestination) -> Void

    private var results: [OrbitSearchItem] {
        Array(
            OrbitHomeRegistry.searchItems(catalog: store.catalog)
                .filter { $0.matches(query) }
                .prefix(10)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(results.isEmpty ? "No Results" : "Quick Search")
                    .font(.headline)
                Spacer()
                Text("\(results.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if results.isEmpty {
                ContentUnavailableView(
                    "Nothing found",
                    systemImage: "magnifyingglass",
                    description: Text("Try a room, device or scene.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            } else {
                ForEach(results) { item in
                    Button {
                        OrbitHaptics.tap()
                        select(item.destination)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.orbitIndigo)
                                .frame(width: 38, height: 38)
                                .background(Color.orbitIndigo.opacity(0.19), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text(item.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(OrbitPressStyle())
                }
            }
        }
        .padding(17)
        .orbitGlass(cornerRadius: 26, tint: .orbitIndigo)
    }
}

// MARK: - Family Presence Detail

struct FamilyPresenceDetailView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.orbitDesign) private var design

    var body: some View {
        if design == .nova {
            NovaFamilyPresenceView()
        } else {
            ogBody
        }
    }

    private var ogBody: some View {
        ZStack {
            AmbientBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Who's Home?")
                            .font(.largeTitle.weight(.bold))
                        Text("Live presence tracking connected through Home Assistant.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 16) {
                        ForEach(store.familyPersonEntities, id: \.entityID) { member in
                            FamilyMemberCard(member: member)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 54)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Family")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Nova's Who's Home: a headline count, everyone at a glance, then the
/// people at home and away with where they are and since when.
private struct NovaFamilyPresenceView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced

    private func isHome(_ entityID: String) -> Bool {
        let state = store.state(for: entityID)?.state
        return state == "home" || state == "on"
    }

    var body: some View {
        let members = store.familyPersonEntities
        let home = members.filter { isHome($0.entityID) }
        let away = members.filter { !isHome($0.entityID) }

        ZStack {
            NovaBackground(energy: members.isEmpty ? 0.3 : Double(home.count) / Double(members.count))

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        NovaEyebrow(text: "Who's home")
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(home.count)")
                                .font(Nova.display(64, weight: .light))
                                .monospacedDigit()
                                .contentTransition(reduced ? .identity : .numericText())
                            Text("of \(members.count) home")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(Nova.secondaryText)
                        }
                        .foregroundStyle(.white)
                        Text(away.isEmpty ? "Everyone is home" : "\(away.count) away right now")
                            .font(.subheadline)
                            .foregroundStyle(away.isEmpty ? Color.orbitTeal : Color.orbitGold)
                    }
                    .novaAppear(0)

                    HStack(spacing: 14) {
                        ForEach(members, id: \.entityID) { member in
                            VStack(spacing: 6) {
                                NovaAvatar(name: member.name, isHome: isHome(member.entityID), size: 58)
                                Text(member.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 16)
                    .novaCard(padding: 12)
                    .novaAppear(1)

                    if !home.isEmpty {
                        section("At home", members: home, index: 2)
                    }
                    if !away.isEmpty {
                        section("Away", members: away, index: 3)
                    }

                    Label("Live presence from Home Assistant", systemImage: "antenna.radiowaves.left.and.right")
                        .font(.footnote)
                        .foregroundStyle(Nova.tertiaryText)
                }
                .padding(.horizontal, Nova.gutter)
                .padding(.top, 8)
                .padding(.bottom, 54)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
                .animation(Nova.spring(reduced) ?? Nova.fade, value: home.map(\.entityID))
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Family")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String, members: [(name: String, entityID: String)], index: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NovaEyebrow(text: title)
            VStack(spacing: 0) {
                ForEach(Array(members.enumerated()), id: \.element.entityID) { offset, member in
                    if offset > 0 {
                        Rectangle().fill(Nova.hairline).frame(height: 1).padding(.leading, 62)
                    }
                    NovaFamilyRow(member: member, isHome: isHome(member.entityID))
                }
            }
            .padding(.horizontal, 14)
            .novaSurface(radius: Nova.Radius.card)
        }
        .novaAppear(index)
    }
}

private struct NovaAvatar: View {
    let name: String
    let isHome: Bool
    var size: CGFloat = 44

    private var tint: Color { isHome ? .orbitTeal : .orbitGold }

    var body: some View {
        Text(String(name.prefix(1)))
            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.opacity(0.28), in: Circle())
            .overlay(Circle().strokeBorder(tint, lineWidth: 2))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: isHome ? "house.fill" : "figure.walk")
                    .font(.system(size: size * 0.2, weight: .bold))
                    .foregroundStyle(Nova.darkInk)
                    .frame(width: size * 0.36, height: size * 0.36)
                    .background(tint, in: Circle())
                    .offset(x: 2, y: 2)
            }
            .accessibilityHidden(true)
    }
}

private struct NovaFamilyRow: View {
    @EnvironmentObject private var store: HomeStore
    let member: (name: String, entityID: String)
    let isHome: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            HStack(spacing: 14) {
                NovaAvatar(name: member.name, isHome: isHome)
                VStack(alignment: .leading, spacing: 2) {
                    Text(member.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(detail(at: context.date))
                        .font(.caption)
                        .foregroundStyle(Nova.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(isHome ? "Home" : "Away")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isHome ? Color.orbitTeal : Color.orbitGold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background((isHome ? Color.orbitTeal : Color.orbitGold).opacity(0.14), in: Capsule())
            }
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
        }
    }

    private func detail(at date: Date) -> String {
        let location = store.personLocationLabel(entityID: member.entityID)
        guard let transition = transitionDate(for: member.name, entityID: member.entityID, in: store) else {
            return location
        }
        let verb = isHome ? "Arrived" : "Left"
        return "\(location) · \(verb) \(relativeAge(from: transition, to: date))"
    }
}

private struct FamilyMemberCard: View {
    @EnvironmentObject private var store: HomeStore
    let member: (name: String, entityID: String)

    private var isHome: Bool {
        let state = store.state(for: member.entityID)?.state
        return state == "home" || state == "on"
    }

    private var tint: Color {
        isHome ? .orbitTeal : .orbitGold
    }

    private var symbol: String {
        isHome ? "house.fill" : "figure.walk"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            HStack(spacing: 15) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .frame(width: 48, height: 48)
                    .background(tint.opacity(0.15), in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(member.name)
                        .font(.headline)
                    Text(locationAndTransition(at: context.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
                
                Image(systemName: isHome ? "checkmark.circle.fill" : "arrow.right.circle.fill")
                    .foregroundStyle(tint)
                    .font(.title3)
            }
            .padding(18)
            .orbitGlass(cornerRadius: 26, tint: tint)
        }
    }

    private func locationAndTransition(at date: Date) -> String {
        let location = store.personLocationLabel(entityID: member.entityID)
        guard let transition = transitionDate(for: member.name, entityID: member.entityID, in: store) else {
            return location
        }
        return "\(location) · \(relativeAge(from: transition, to: date))"
    }
}

// MARK: - Find My trackers (Alex only)

private extension FindMyTrackerSnapshot {
    var tint: Color {
        guard isAvailable else { return .red }
        return isHome ? .orbitTeal : .orbitGold
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    func seenText(at now: Date) -> String {
        guard let lastSeen else { return "No report yet" }
        return "Seen \(relativeAge(from: lastSeen, to: now))"
    }
}

/// Compact portal on Alex's Home, between Favorites and the Apple TV card.
struct TrackersBanner: View {
    @EnvironmentObject private var store: HomeStore
    let open: () -> Void

    var body: some View {
        let trackers = store.alexTrackers

        Button {
            OrbitHaptics.tap()
            open()
        } label: {
            HStack(spacing: 15) {
                Image(systemName: "location.north.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(tint(for: trackers).gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text("TRACKERS")
                            .font(.caption2.weight(.bold))
                            .tracking(1)
                            .foregroundStyle(.secondary)

                        Circle()
                            .fill(tint(for: trackers))
                            .frame(width: 6, height: 6)
                    }

                    Text(headline(for: trackers))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(detail(for: trackers, at: context.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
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
        .padding(18)
        .orbitGlass(cornerRadius: 27, tint: tint(for: trackers), interactive: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Trackers, \(headline(for: trackers))")
        .accessibilityHint("Opens the tracker map")
    }

    private func tint(for trackers: [FindMyTrackerSnapshot]) -> Color {
        if trackers.contains(where: { !$0.isAvailable }) { return .red }
        return trackers.allSatisfy(\.isHome) ? .orbitTeal : .orbitGold
    }

    private func headline(for trackers: [FindMyTrackerSnapshot]) -> String {
        if trackers.count == 1, let tracker = trackers.first {
            return "\(tracker.name) · \(tracker.zoneLabel)"
        }
        let away = trackers.filter { $0.isAvailable && !$0.isHome }.count
        return away == 0 ? "\(trackers.count) trackers · All home" : "\(trackers.count) trackers · \(away) away"
    }

    private func detail(for trackers: [FindMyTrackerSnapshot], at now: Date) -> String {
        if trackers.count == 1, let tracker = trackers.first {
            let battery = tracker.batteryLevel.map { "Battery \($0.rawValue)" }
            return [battery, tracker.seenText(at: now)].compactMap { $0 }.joined(separator: " · ")
        }
        let low = trackers.filter { $0.batteryLevel == .low || $0.batteryLevel == .critical }.count
        let newest = trackers.compactMap(\.lastSeen).max()
        let seen = newest.map { "Latest \(relativeAge(from: $0, to: now))" } ?? "No reports yet"
        return low > 0 ? "\(low) low battery · \(seen)" : seen
    }
}

/// Map and details for Alex's trackers. Apple Maps, not the HA map card, so it
/// stays native, fast and themed with the rest of the app.
struct TrackersSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var position: MapCameraPosition = .automatic
    @State private var isRefreshing = false
    @State private var panelsHeight: CGFloat = 200

    var body: some View {
        let trackers = store.alexTrackers

        NavigationStack {
            ZStack {
                AmbientBackground()

                // The map takes whatever height the tracker panels leave, so the
                // panels sit at the bottom and there is no empty gap.
                GeometryReader { proxy in
                    // 16 spacing + 8 top + 20 bottom padding around the panels
                    let mapHeight = max(proxy.size.height - panelsHeight - 44, 300)

                    ScrollView {
                        VStack(spacing: 16) {
                            mapCard(trackers)
                                .frame(height: mapHeight)

                            VStack(spacing: 16) {
                                ForEach(trackers) { tracker in
                                    trackerRow(tracker)
                                }

                                Label(
                                    "At home, \"Near\" shows the room hub that hears a tracker best. Map locations come from nearby Apple devices through the Find My network, so they can be a few minutes old.",
                                    systemImage: "info.circle"
                                )
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                            }
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelsHeight = $0 }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .navigationTitle("Trackers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        OrbitHaptics.tap()
                        Task {
                            isRefreshing = true
                            await store.fetchTrackerReports()
                            isRefreshing = false
                        }
                    } label: {
                        if isRefreshing {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .orbitGlassButtonStyle()
                    .disabled(isRefreshing)
                    .accessibilityLabel("Fetch latest location from Find My")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
            .onAppear { focusOnTrackers(trackers) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func mapCard(_ trackers: [FindMyTrackerSnapshot]) -> some View {
        let located = trackers.filter(\.hasLocation)

        ZStack {
            if located.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "location.slash")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No location reported yet")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Map(position: $position) {
                    ForEach(located) { tracker in
                        if let coordinate = tracker.coordinate {
                            if let accuracy = tracker.accuracyMeters, accuracy > 0 {
                                MapCircle(center: coordinate, radius: accuracy)
                                    .foregroundStyle(tracker.tint.opacity(0.18))
                                    .stroke(tracker.tint.opacity(0.7), lineWidth: 1)
                            }
                            Annotation(tracker.name, coordinate: coordinate) {
                                Image(systemName: "location.north.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 30, height: 30)
                                    .background(tracker.tint.gradient, in: Circle())
                                    .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 2))
                                    .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                            }
                        }
                    }
                }
                .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
                .mapControls {
                    MapCompass()
                    MapScaleView()
                }
            }
        }
        .frame(maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .orbitGlass(cornerRadius: 25)
    }

    private func trackerRow(_ tracker: FindMyTrackerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: tracker.isHome ? "house.fill" : "location.fill")
                    .font(.headline)
                    .foregroundStyle(tracker.tint)
                    .frame(width: 40, height: 40)
                    .background(tracker.tint.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(tracker.name)
                        .font(.headline)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text("\(tracker.zoneLabel) · \(tracker.seenText(at: context.date))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 0)

                if let level = tracker.batteryLevel {
                    Label(level.rawValue, systemImage: level.symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(level == .low || level == .critical ? Color.orbitGold : .secondary)
                        .labelStyle(.titleAndIcon)
                }
            }

            if let latitude = tracker.latitude, let longitude = tracker.longitude {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(format: "%.5f, %.5f", latitude, longitude))
                            .font(.caption.monospacedDigit())
                        if let accuracy = tracker.accuracyMeters {
                            Text("Accurate to ±\(Int(accuracy.rounded())) m")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 0)

                    Button {
                        OrbitHaptics.tap()
                        withAnimation(.smooth) { focus(on: tracker) }
                    } label: {
                        Image(systemName: "scope")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(tracker.tint.gradient, in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(OrbitPressStyle())
                    .accessibilityLabel("Show \(tracker.name) on the map")

                    Button {
                        OrbitHaptics.tap()
                        if let url = appleMapsURL(for: tracker) { openURL(url) }
                    } label: {
                        Label("Maps", systemImage: "map.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                            .background(tracker.tint.gradient, in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(OrbitPressStyle())
                    .accessibilityLabel("Open \(tracker.name) in Apple Maps")
                }
            }
        }
        .padding(16)
        .orbitGlass(cornerRadius: 22, tint: tracker.tint)
    }

    private func focusOnTrackers(_ trackers: [FindMyTrackerSnapshot]) {
        let located = trackers.filter(\.hasLocation)
        if located.count == 1, let only = located.first {
            focus(on: only)
        } else {
            position = .automatic
        }
    }

    private func focus(on tracker: FindMyTrackerSnapshot) {
        guard let coordinate = tracker.coordinate else { return }
        let span = max((tracker.accuracyMeters ?? 50) * 8, 500)
        position = .region(
            MKCoordinateRegion(center: coordinate, latitudinalMeters: span, longitudinalMeters: span)
        )
    }

    private func appleMapsURL(for tracker: FindMyTrackerSnapshot) -> URL? {
        guard let latitude = tracker.latitude, let longitude = tracker.longitude else { return nil }
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [
            URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"),
            URLQueryItem(name: "q", value: tracker.name)
        ]
        return components?.url
    }
}
