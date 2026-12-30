import Combine
import Foundation
import SwiftUI

struct ActivityView: View, Equatable {
    let store: HomeStore
    let wrapsInNavigationStack: Bool
    @State private var searchText = ""
    @State private var selectedCategory: OrbitActivityCategory?
    @State private var selectedRoom: HomeRoom?
    @State private var selectedEntityID: String?
    @State private var selectedPerson: String?
    @State private var importantOnly = true
    @State private var numberOfDays = 7
    @State private var isLoading = false
    @State private var loadingToken: UUID?
    @State private var events: [OrbitActivityEvent]
    @State private var profile: HouseholdProfile

    @MainActor
    init(store: HomeStore, wrapsInNavigationStack: Bool = true) {
        self.store = store
        self.wrapsInNavigationStack = wrapsInNavigationStack
        _events = State(initialValue: store.activityEvents)
        _profile = State(initialValue: store.selectedProfile)
    }

    static func == (lhs: ActivityView, rhs: ActivityView) -> Bool {
        lhs.store === rhs.store
            && lhs.wrapsInNavigationStack == rhs.wrapsInNavigationStack
    }

    private var filteredEvents: [OrbitActivityEvent] {
        events.filter { event in
            let isProfileVisible = profile == .alex || event.category != .people
            let matchesText = searchText.isEmpty
                || event.title.localizedCaseInsensitiveContains(searchText)
                || event.detail.localizedCaseInsensitiveContains(searchText)
                || event.entityID?.localizedCaseInsensitiveContains(searchText) == true
            let matchesCategory = selectedCategory == nil || event.category == selectedCategory
            let matchesRoom = selectedRoom == nil || event.roomID == selectedRoom?.id
            let matchesEntity = selectedEntityID == nil || event.entityID == selectedEntityID
            let matchesPerson = selectedPerson == nil || event.personName == selectedPerson
            return isProfileVisible && matchesText && matchesCategory && matchesRoom && matchesEntity && matchesPerson
                && (!importantOnly || event.isImportant)
        }
    }

    private var availableEntities: [ActivityEntityOption] {
        let pairs = events.compactMap { event -> (String, String)? in
            guard let id = event.entityID else { return nil }
            return (id, event.title)
        }
        return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
            .map { ActivityEntityOption(id: $0.key, name: $0.value) }
            .sorted { $0.name < $1.name }
    }

    private var availablePeople: [String] {
        guard profile == .alex else { return [] }
        return Array(Set(events.compactMap(\.personName))).sorted()
    }

    var body: some View {
        Group {
            if wrapsInNavigationStack {
                NavigationStack { activityContent }
            } else {
                activityContent
            }
        }
    }

    private var activityContent: some View {
        ZStack {
            AmbientBackground()

            ScrollView {
                LazyVStack(spacing: 17) {
                    let filtered = filteredEvents
                    let finalEventID = filtered.last?.id

                    ActivitySummaryHeader(eventCount: filtered.count)
                    filterBar

                    if isLoading && events.isEmpty {
                        ProgressView("Loading Home Assistant Logbook…")
                            .padding(.vertical, 70)
                    } else if filtered.isEmpty {
                        ContentUnavailableView(
                            "No matching activity",
                            systemImage: "line.3.horizontal.decrease.circle",
                            description: Text("Change a filter or pull down to refresh.")
                        )
                        .padding(.vertical, 55)
                    } else {
                        ForEach(filtered) { event in
                            ActivityTimelineRow(
                                event: event,
                                drawsLine: event.id != finalEventID
                            )
                        }
                    }
                }
                .padding(.horizontal, OrbitSpacing.page)
                .padding(.top, 12)
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
            .refreshable { await refresh() }
        }
        .navigationTitle("Activity")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search activity")
        .task(id: numberOfDays) {
            await refresh()
        }
        .onReceive(store.$activityEvents.removeDuplicates()) { updatedEvents in
            events = updatedEvents
        }
        .onReceive(store.$selectedProfile.removeDuplicates()) { updatedProfile in
            profile = updatedProfile
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 9) {
                Menu {
                    Button("All categories") { selectedCategory = nil }
                    ForEach(OrbitActivityCategory.allCases) { category in
                        Button(category.name) { selectedCategory = category }
                    }
                } label: {
                    ActivityFilterChip(
                        title: selectedCategory?.name ?? "Category",
                        symbol: selectedCategory?.symbol ?? "square.grid.2x2"
                    )
                }

                Menu {
                    Button("All rooms") { selectedRoom = nil }
                    ForEach(HomeRoom.allCases) { room in
                        Button(room.name) { selectedRoom = room }
                    }
                } label: {
                    ActivityFilterChip(title: selectedRoom?.name ?? "Room", symbol: "door.left.hand.closed")
                }

                Menu {
                    Button("All devices") { selectedEntityID = nil }
                    ForEach(availableEntities, id: \.id) { entity in
                        Button(entity.name) { selectedEntityID = entity.id }
                    }
                } label: {
                    ActivityFilterChip(
                        title: selectedEntityID.flatMap { id in availableEntities.first(where: { $0.id == id })?.name } ?? "Device",
                        symbol: "sensor.fill"
                    )
                }

                if !availablePeople.isEmpty {
                    Menu {
                        Button("All people") { selectedPerson = nil }
                        ForEach(availablePeople, id: \.self) { person in
                            Button(person) { selectedPerson = person }
                        }
                    } label: {
                        ActivityFilterChip(title: selectedPerson ?? "Person", symbol: "person.fill")
                    }
                }

                Menu {
                    Button("Today") { numberOfDays = 1 }
                    Button("7 days") { numberOfDays = 7 }
                    Button("30 days") { numberOfDays = 30 }
                } label: {
                    ActivityFilterChip(title: numberOfDays == 1 ? "Today" : "\(numberOfDays) days", symbol: "calendar")
                }

                Button {
                    importantOnly.toggle()
                } label: {
                    ActivityFilterChip(
                        title: importantOnly ? "Important" : "Everything",
                        symbol: importantOnly ? "star.fill" : "star"
                    )
                }
                .buttonStyle(OrbitPressStyle())
            }
        }
        .scrollIndicators(.hidden)
    }

    private func refresh() async {
        let token = UUID()
        loadingToken = token
        isLoading = true
        defer {
            if loadingToken == token {
                isLoading = false
                loadingToken = nil
            }
        }
        await store.refreshActivity(days: numberOfDays)
    }
}

private struct ActivityEntityOption: Identifiable {
    let id: String
    let name: String
}

private struct ActivitySummaryHeader: View {
    let eventCount: Int

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Home timeline")
                    .font(.largeTitle.weight(.bold))
                Text("Meaningful changes from History and Logbook")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(eventCount)")
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.orbitIndigo)
                .frame(minWidth: 46, minHeight: 46)
                .background(Color.orbitIndigo.opacity(0.19), in: Circle())
        }
    }
}

private struct ActivityFilterChip: View {
    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.white.opacity(0.065), in: Capsule())
            .foregroundStyle(.white)
    }
}

private struct ActivityTimelineRow: View {
    let event: OrbitActivityEvent
    let drawsLine: Bool

    private var tint: Color {
        switch event.category {
        case .people, .presence: .orbitTeal
        case .security: .orbitGold
        case .climate: .orbitIndigo
        case .lighting: .orbitGold
        case .media: .orbitPurple
        case .cleaning: .orbitTeal
        case .automation: .orbitPurple
        case .health: event.detail.localizedCaseInsensitiveContains("online") ? .orbitTeal : .red
        case .other: .secondary
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            VStack(spacing: 0) {
                Image(systemName: event.category.symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.14), in: Circle())

                if drawsLine {
                    Rectangle()
                        .fill(Color.white.opacity(0.09))
                        .frame(width: 1, height: 42)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(event.title)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(event.date.formatted(date: .omitted, time: .shortened))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                Text(event.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text(event.category.name)
                    if let roomID = event.roomID,
                       let room = HomeRoom(rawValue: roomID) {
                        Text("·")
                        Text(room.name)
                    }
                    if event.source == "Orbit Home" {
                        Text("· Orbit action")
                            .foregroundStyle(Color.orbitIndigo)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
            .padding(.top, 2)
        }
    }
}

// MARK: - Device Health

struct DeviceHealthView: View {
    @EnvironmentObject private var store: HomeStore
    @State private var selectedHub: OrbitHubDefinition?

    private var hubs: [OrbitHubDefinition] { OrbitHomeRegistry.hubs(catalog: store.catalog) }
    private var needsAttention: [OrbitHubDefinition] { hubs.filter { !isHealthy($0) } }
    private var healthy: [OrbitHubDefinition] { hubs.filter(isHealthy) }

    var body: some View {
        ZStack {
            AmbientBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    healthHeader

                    if !needsAttention.isEmpty {
                        healthSection(title: "Needs Attention", symbol: "exclamationmark.triangle.fill", tint: .red, hubs: needsAttention)
                    }

                    healthSection(title: "Healthy", symbol: "checkmark.shield.fill", tint: .orbitTeal, hubs: healthy)

                    Text("Prepared hubs use a 30-second offline grace period. Normal device states such as off, idle or docked remain healthy; only missing or unavailable connectivity is flagged.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, OrbitSpacing.page)
                .padding(.top, 12)
                .padding(.bottom, 80)
            }
            .scrollIndicators(.hidden)
            .refreshable { await store.refresh() }
        }
        .navigationTitle("Device Health")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedHub) { hub in
            HubHealthDetailView(hub: hub)
                .environmentObject(store)
        }
    }

    private var healthHeader: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Device Health")
                    .font(.largeTitle.weight(.bold))
                Text(needsAttention.isEmpty ? "Everything looks healthy" : "\(needsAttention.count) device group\(needsAttention.count == 1 ? "" : "s") need attention")
                    .font(.subheadline)
                    .foregroundStyle(needsAttention.isEmpty ? Color.orbitTeal : Color.red)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private func healthSection(
        title: String,
        symbol: String,
        tint: Color,
        hubs: [OrbitHubDefinition]
    ) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(tint)

            if hubs.isEmpty {
                Text(title == "Needs Attention" ? "No devices need attention." : "No healthy devices were found.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(17)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .orbitGlass(cornerRadius: 22, tint: tint)
            } else {
                ForEach(hubs) { hub in
                    Button {
                        selectedHub = hub
                    } label: {
                        HubHealthCard(
                            hub: hub,
                            healthy: isHealthy(hub)
                        )
                    }
                    .buttonStyle(OrbitPressStyle())
                }
            }
        }
    }

    private func isHealthy(_ hub: OrbitHubDefinition) -> Bool {
        guard hub.primaryIsHealthy(store.state(for: hub.healthEntityID)?.state) else { return false }
        return hub.monitoredChildIDs.allSatisfy { entityID in
            guard let child = store.state(for: entityID) else { return false }
            return !["unknown", "unavailable"].contains(child.state)
        }
    }
}

private struct HubHealthCard: View {
    @EnvironmentObject private var store: HomeStore
    let hub: OrbitHubDefinition
    let healthy: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: hub.symbol)
                .font(.headline)
                .foregroundStyle(healthy ? Color.orbitTeal : Color.red)
                .frame(width: 45, height: 45)
                .background((healthy ? Color.orbitTeal : Color.red).opacity(0.19), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(hub.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(healthy ? onlineText : offlineText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(reliabilitySummary)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .orbitGlass(cornerRadius: 24, tint: healthy ? .orbitTeal : .red, interactive: true)
    }

    private var offlineText: String {
        if primaryIsHealthy {
            let unavailableCount = hub.monitoredChildIDs.filter { entityID in
                guard let state = store.state(for: entityID) else { return true }
                return ["unknown", "unavailable"].contains(state.state)
            }.count
            return "\(unavailableCount) linked entit\(unavailableCount == 1 ? "y" : "ies") unavailable"
        }
        guard let changed = OrbitDateParser.date(from: store.state(for: hub.healthEntityID)?.lastChanged) else {
            return "Offline"
        }
        return "Offline \(changed.formatted(.relative(presentation: .named)))"
    }

    private var onlineText: String {
        if hub.healthMode == .poweredDevice, !poweredDeviceIsOn {
            return "Off · not monitored while powered down"
        }
        guard !hub.childEntityIDs.isEmpty else { return "Available" }
        return "Online · \(hub.childEntityIDs.count) linked entit\(hub.childEntityIDs.count == 1 ? "y" : "ies")"
    }

    private var primaryIsHealthy: Bool {
        hub.primaryIsHealthy(store.state(for: hub.healthEntityID)?.state)
    }

    private var poweredDeviceIsOn: Bool {
        guard let state = store.state(for: hub.healthEntityID)?.state else { return false }
        return !["off", "unknown", "unavailable"].contains(state)
    }

    private var lastChangeText: String {
        guard let changed = OrbitDateParser.date(from: store.state(for: hub.healthEntityID)?.lastChanged) else {
            return "no last change"
        }
        return "changed \(changed.formatted(.relative(presentation: .named)))"
    }

    private var reliabilitySummary: String {
        "Live status · \(lastChangeText)"
    }
}

private struct HubHealthDetailView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    let hub: OrbitHubDefinition
    @State private var incidents: [HealthIncident] = []
    @State private var selectedEntity: HealthEntitySelection?

    private var isHealthy: Bool {
        guard hub.primaryIsHealthy(store.state(for: hub.healthEntityID)?.state) else {
            return false
        }
        return hub.monitoredChildIDs.allSatisfy { entityID in
            guard let state = store.state(for: entityID) else { return false }
            return !["unknown", "unavailable"].contains(state.state)
        }
    }

    private var displayedEntityIDs: [String] {
        let children = hub.childEntityIDs.filter { !$0.isEmpty }
        return hub.healthMode != .onlineBinary
            ? [hub.healthEntityID] + children
            : children
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(hub.name)
                                .font(.largeTitle.weight(.bold))
                            Text(hub.room.name)
                                .foregroundStyle(.secondary)
                            Label(
                                isHealthy
                                    ? (hub.healthMode == .poweredDevice ? "OK · offline when powered off" : "Online")
                                    : "Needs attention",
                                systemImage: isHealthy ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                            )
                            .foregroundStyle(isHealthy ? Color.orbitTeal : Color.red)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            Text("Linked Entities")
                                .font(.headline)
                            ForEach(displayedEntityIDs, id: \.self) { entityID in
                                let state = store.state(for: entityID)
                                let unavailable = state.map {
                                    ["unknown", "unavailable"].contains($0.state)
                                } ?? true
                                Button {
                                    selectedEntity = HealthEntitySelection(
                                        entityID: entityID,
                                        name: state?.friendlyName ?? entityID
                                    )
                                } label: {
                                    HStack {
                                        Circle()
                                            .fill(
                                                unavailable
                                                    ? (hub.healthMode == .poweredDevice ? Color.secondary : Color.red)
                                                    : Color.orbitTeal
                                            )
                                            .frame(width: 8, height: 8)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(state?.friendlyName ?? entityID)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.white)
                                            Text(unavailable ? (hub.healthMode == .poweredDevice ? "Off" : "Unavailable") : store.displayState(for: entityID))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(12)
                                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(OrbitPressStyle())
                            }
                        }
                        .padding(17)
                        .orbitGlass(cornerRadius: 25, tint: .orbitIndigo)

                        VStack(alignment: .leading, spacing: 12) {
                            Text("Recent Incidents")
                                .font(.headline)
                            if incidents.isEmpty {
                                Text("No offline incidents were recorded in the last seven days.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(incidents) { incident in
                                    HStack {
                                        Image(systemName: "wifi.slash")
                                            .foregroundStyle(Color.red)
                                        Text("Went \(incident.stateDescription)")
                                        Spacer()
                                        Text(incident.timestampDescription)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .font(.caption)
                                }
                            }
                        }
                        .padding(17)
                        .orbitGlass(cornerRadius: 25, tint: .orbitPurple)
                    }
                    .padding(20)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
            .sheet(item: $selectedEntity) { selection in
                EntityHealthActivityView(selection: selection)
                    .environmentObject(store)
            }
        }
        .task { await loadIncidentHistory() }
    }

    /// The overview deliberately does not load recorder data. Some entities
    /// produce many thousands of samples, so this one-entity request starts
    /// only after a user opens its detail screen.
    private func loadIncidentHistory() async {
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -7, to: end) ?? end
        guard let result = try? await store.fetchHistory(
            entityIDs: [hub.healthEntityID],
            start: start,
            end: end
        ), !Task.isCancelled else { return }

        let prepared = await Task.detached(priority: .userInitiated) {
            HealthIncident.prepare(
                points: result[hub.healthEntityID] ?? [],
                mode: hub.healthMode
            )
        }.value
        guard !Task.isCancelled else { return }
        incidents = prepared
    }
}

private struct HealthIncident: Identifiable, Sendable {
    let id: String
    let stateDescription: String
    let timestampDescription: String

    static func prepare(
        points: [HAHistoryState],
        mode: OrbitHealthMode,
        limit: Int = 50
    ) -> [HealthIncident] {
        points.enumerated().compactMap { index, point -> (index: Int, point: HAHistoryState, date: Date)? in
            let isHealthy: Bool
            switch mode {
            case .onlineBinary:
                isHealthy = point.state == "on"
            case .entityAvailability:
                isHealthy = !["unknown", "unavailable"].contains(point.state)
            case .poweredDevice:
                // Powering down is normal for these; never list it as an incident.
                isHealthy = true
            }
            guard !isHealthy else { return nil }
            return (
                index: index,
                point: point,
                date: OrbitDateParser.date(from: point.lastChanged ?? point.lastUpdated) ?? .distantPast
            )
        }
        .sorted { $0.date > $1.date }
        .prefix(limit)
        .map { entry in
            HealthIncident(
                id: "\(entry.index)-\(entry.point.lastChanged ?? entry.point.lastUpdated ?? entry.point.state)",
                stateDescription: entry.point.state.replacingOccurrences(of: "_", with: " "),
                timestampDescription: entry.date == .distantPast
                    ? "Unknown"
                    : entry.date.formatted(date: .abbreviated, time: .shortened)
            )
        }
    }
}

private struct HealthEntitySelection: Identifiable {
    let entityID: String
    let name: String
    var id: String { entityID }
}

private struct EntityHealthActivityView: View {
    /// A bounded timeline keeps a noisy sensor from creating thousands of
    /// SwiftUI rows when its health detail is opened.
    private static let maximumDisplayedRows = 250

    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    let selection: HealthEntitySelection
    @State private var rows: [HealthActivityRow] = []
    @State private var totalPointCount = 0
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(selection.name)
                                .font(.title2.weight(.bold))
                            Text(selection.entityID)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if isLoading {
                            ProgressView("Loading seven-day history…")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 55)
                        } else if rows.isEmpty {
                            ContentUnavailableView(
                                "No recorded changes",
                                systemImage: "clock.badge.questionmark",
                                description: Text("Recorder has no seven-day history for this entity.")
                            )
                        } else {
                            ForEach(rows) { row in
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: row.isUnavailable ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                        .foregroundStyle(row.isUnavailable ? Color.red : Color.orbitTeal)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(row.stateDescription)
                                            .font(.subheadline.weight(.semibold))
                                        Text(row.timestampDescription)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(14)
                                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
                            }

                            if totalPointCount > rows.count {
                                Text("Showing the most recent \(rows.count) of \(totalPointCount) recorded changes.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Entity Activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -7, to: end) ?? end
        let result = try? await store.fetchHistory(
            entityIDs: [selection.entityID],
            start: start,
            end: end
        )
        guard !Task.isCancelled else { return }

        let maximumDisplayedRows = Self.maximumDisplayedRows
        let prepared = await Task.detached(priority: .userInitiated) {
            HealthActivityRow.prepare(
                points: result?[selection.entityID] ?? [],
                limit: maximumDisplayedRows
            )
        }.value
        guard !Task.isCancelled else { return }
        rows = prepared.rows
        totalPointCount = prepared.totalCount
    }
}

private struct HealthActivityRow: Identifiable, Sendable {
    let id: String
    let stateDescription: String
    let timestampDescription: String
    let isUnavailable: Bool

    static func prepare(
        points: [HAHistoryState],
        limit: Int
    ) -> (rows: [HealthActivityRow], totalCount: Int) {
        let ordered = points.enumerated()
            .map { index, point in
                (
                    index: index,
                    point: point,
                    date: OrbitDateParser.date(from: point.lastChanged ?? point.lastUpdated) ?? .distantPast
                )
            }
            .sorted { $0.date > $1.date }

        let rows = ordered.prefix(limit).map { entry in
            let state = entry.point.state
            return HealthActivityRow(
                id: "\(entry.index)-\(entry.point.lastChanged ?? entry.point.lastUpdated ?? state)",
                stateDescription: state.replacingOccurrences(of: "_", with: " ").capitalized,
                timestampDescription: entry.date == .distantPast
                    ? "Unknown time"
                    : entry.date.formatted(date: .abbreviated, time: .shortened),
                isUnavailable: ["unknown", "unavailable"].contains(state)
            )
        }
        return (rows, ordered.count)
    }
}

enum OrbitHistoryMetrics {
    static func activeHours(
        points: [HAHistoryState],
        start: Date,
        end: Date,
        activeStates: Set<String> = ["on"]
    ) -> Double {
        guard end > start else { return 0 }
        let sorted = points.compactMap { point -> (Date, String)? in
            guard let date = OrbitDateParser.date(from: point.lastChanged ?? point.lastUpdated) else { return nil }
            return (date, point.state)
        }.sorted { $0.0 < $1.0 }

        var currentState = sorted.last(where: { $0.0 <= start })?.1 ?? sorted.first?.1 ?? "off"
        var cursor = start
        var activeSeconds: TimeInterval = 0

        for (date, state) in sorted where date > start && date < end {
            if activeStates.contains(currentState) { activeSeconds += date.timeIntervalSince(cursor) }
            cursor = date
            currentState = state
        }
        if activeStates.contains(currentState) { activeSeconds += end.timeIntervalSince(cursor) }
        return max(activeSeconds / 3_600, 0)
    }

    static func activeFraction(points: [HAHistoryState], start: Date, end: Date) -> Double {
        let totalHours = end.timeIntervalSince(start) / 3_600
        guard totalHours > 0 else { return 0 }
        return min(max(activeHours(points: points, start: start, end: end) / totalHours, 0), 1)
    }

    static func availabilityFraction(points: [HAHistoryState], start: Date, end: Date) -> Double {
        let unavailableStates: Set<String> = ["unknown", "unavailable"]
        let totalHours = end.timeIntervalSince(start) / 3_600
        guard totalHours > 0 else { return 0 }

        let sorted = points.compactMap { point -> (Date, String)? in
            guard let date = OrbitDateParser.date(from: point.lastChanged ?? point.lastUpdated) else { return nil }
            return (date, point.state)
        }.sorted { $0.0 < $1.0 }

        var currentState = sorted.last(where: { $0.0 <= start })?.1 ?? sorted.first?.1 ?? "unavailable"
        var cursor = start
        var unavailableSeconds: TimeInterval = 0
        for (date, state) in sorted where date > start && date < end {
            if unavailableStates.contains(currentState) {
                unavailableSeconds += date.timeIntervalSince(cursor)
            }
            cursor = date
            currentState = state
        }
        if unavailableStates.contains(currentState) {
            unavailableSeconds += end.timeIntervalSince(cursor)
        }
        return min(max(1 - unavailableSeconds / end.timeIntervalSince(start), 0), 1)
    }
}
