import SwiftUI
import UIKit

struct NovaScenesView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var otherProfile: HouseholdProfile?

    private var otherProfiles: [HouseholdProfile] {
        HouseholdProfile.allCases.filter { $0 != store.selectedProfile }
    }

    private var shownOtherProfile: HouseholdProfile {
        if let otherProfile, otherProfile != store.selectedProfile { return otherProfile }
        return otherProfiles.first ?? store.selectedProfile
    }

    private var tileColumns: [GridItem] {
        Nova.isPad
            ? [GridItem(.adaptive(minimum: 200, maximum: 280), spacing: Nova.gridSpacing)]
            : [GridItem(.flexible(), spacing: Nova.gridSpacing), GridItem(.flexible(), spacing: Nova.gridSpacing)]
    }

    private var wideColumns: [GridItem] {
        Nova.isPad
            ? [GridItem(.adaptive(minimum: 300, maximum: 460), spacing: Nova.gridSpacing)]
            : [GridItem(.flexible())]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                NovaBackground(energy: 0.45)

                ScrollView {
                    VStack(alignment: .leading, spacing: Nova.sectionSpacing) {
                        VStack(alignment: .leading, spacing: 4) {
                            if Nova.isPad { NovaEyebrow(text: "\(store.selectedProfile.displayName)'s routines") }
                            Text("Scenes")
                                .font(.largeTitle.weight(.bold))
                                .tracking(-0.6)
                                .foregroundStyle(.white)
                            if Nova.isPad {
                                Text("Personal routines first, whole-home actions always available")
                                    .font(.subheadline)
                                    .foregroundStyle(Nova.secondaryText)
                            }
                        }
                        .novaAppear(0)

                        // Timed routines were made for Theo, so they lead his page.
                        if store.selectedProfile == .theo {
                            TimedRoutinesSection()
                                .novaAppear(1)
                        }

                        VStack(alignment: .leading, spacing: 14) {
                            NovaSectionHeader(title: "For You") {
                                if Nova.isPad {
                                    NovaCountBadge(text: store.selectedProfile.displayName.uppercased(), tint: .orbitTeal)
                                }
                            }
                            LazyVGrid(columns: tileColumns, spacing: Nova.gridSpacing) {
                                ForEach(SceneKind.quickScenes(for: store.selectedProfile)) { scene in
                                    NovaSceneTile(scene: scene, isReady: store.sceneIsReady(scene), style: .tall) {
                                        Task { await store.runScene(scene) }
                                    }
                                }
                            }
                        }
                        .novaAppear(1)

                        VStack(alignment: .leading, spacing: 14) {
                            NovaSectionHeader(title: "Whole Home")
                            LazyVGrid(columns: wideColumns, spacing: Nova.gridSpacing) {
                                ForEach(SceneKind.wholeHomeScenes) { scene in
                                    NovaSceneTile(scene: scene, isReady: store.sceneIsReady(scene), style: .wide) {
                                        Task { await store.runScene(scene) }
                                    }
                                }
                            }
                        }
                        .novaAppear(2)

                        if store.selectedProfile != .theo {
                            TimedRoutinesSection()
                                .novaAppear(2)
                        }

                        VStack(alignment: .leading, spacing: 14) {
                            NovaSectionHeader(title: "Everyone Else", detail: Nova.isPad ? "Other household members' routines" : nil)
                            profilePicker
                            LazyVGrid(columns: wideColumns, spacing: 10) {
                                ForEach(SceneKind.quickScenes(for: shownOtherProfile)) { scene in
                                    NovaSceneTile(scene: scene, isReady: store.sceneIsReady(scene), style: .wide) {
                                        Task { await store.runScene(scene) }
                                    }
                                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                                }
                            }
                            .id(shownOtherProfile)
                            .transition(.opacity)
                        }
                        .animation(Nova.spring(reduced) ?? Nova.fade, value: shownOtherProfile)
                        .novaAppear(3)

                        if Nova.isPad {
                        HStack(alignment: .top, spacing: 14) {
                            NovaGlyph(symbol: "brain.head.profile.fill", tint: .orbitPurple, size: 40)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Built for reliable routines")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Text("Direct actions work immediately. Good Night scenes stay optional until you define exactly what each person wants Home Assistant to do.")
                                    .font(.caption)
                                    .foregroundStyle(Nova.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .novaCard(tint: .orbitPurple)
                        .novaAppear(4)
                        }
                    }
                    .padding(.horizontal, Nova.gutter)
                    .padding(.top, Nova.isPad ? 22 : 8)
                    .padding(.bottom, Nova.isPad ? 48 : 110)
                    .frame(maxWidth: Nova.isPad ? 1_100 : .infinity)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var profilePicker: some View {
        HStack(spacing: 8) {
            ForEach(otherProfiles) { profile in
                let isSelected = profile == shownOtherProfile
                Button {
                    OrbitHaptics.selection()
                    otherProfile = profile
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: profile.symbol)
                            .font(.caption.weight(.bold))
                        Text(profile.displayName)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(isSelected ? Nova.darkInk : .white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .frame(minHeight: Nova.isPad ? nil : 44)
                    .background(
                        isSelected ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.white.opacity(0.08)),
                        in: Capsule()
                    )
                }
                .buttonStyle(NovaPressStyle(scale: 0.94))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

// MARK: - Scene tile

struct NovaSceneTile: View {
    enum Style {
        case tall
        case wide
    }

    let scene: SceneKind
    let isReady: Bool
    let style: Style
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var runs = 0

    private var tint: Color { scene.orbitTint }
    private var status: String { isReady ? scene.subtitle : "Set up in Settings" }

    var body: some View {
        Button {
            runs += 1
            OrbitHaptics.tap()
            action()
        } label: {
            label
                .novaSurface(radius: Nova.Radius.tile, tint: tint, tintStrength: 0.2, interactive: true)
                .overlay { ripple }
                .contentShape(RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous))
        }
        .buttonStyle(NovaPressStyle())
        .accessibilityLabel("\(scene.title), \(isReady ? "ready" : "needs script")")
        .accessibilityHint("Runs the scene")
    }

    @ViewBuilder
    private var label: some View {
        switch style {
        case .tall:
            // Same footprint as the small device tiles in Rooms.
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    glyph(size: Nova.isPad ? 42 : 36)
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .opacity(isReady ? 1 : 0.35)
                }
                Spacer(minLength: Nova.isPad ? 16 : 8)
                Text(scene.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(status)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isReady ? Nova.secondaryText : Color.orbitGold)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
            .padding(Nova.isPad ? 16 : 13)
            .frame(maxWidth: .infinity, minHeight: Nova.isPad ? 150 : 104, alignment: .leading)

        case .wide:
            HStack(spacing: 14) {
                glyph(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(scene.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(isReady ? Nova.secondaryText : Color.orbitGold)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                // "Ready" is the normal case; only a missing setup needs saying.
                if Nova.isPad || !isReady {
                    Text(isReady ? "Ready" : "Needs script")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(isReady ? Color.orbitTeal : Color.orbitGold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background((isReady ? Color.orbitTeal : Color.orbitGold).opacity(0.12), in: Capsule())
                }
                Image(systemName: Nova.isPad ? "play.circle.fill" : "play.fill")
                    .font(Nova.isPad ? .title2 : .caption.weight(.bold))
                    .foregroundStyle(tint)
                    .opacity(isReady || Nova.isPad ? 1 : 0.35)
                    .symbolEffect(.bounce, value: runs)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        }
    }

    private func glyph(size: CGFloat) -> some View {
        NovaGlyph(symbol: scene.symbol, tint: tint, size: size, filled: true)
            .symbolEffect(.bounce, options: .speed(1.2), value: runs)
    }

    /// A single ring that expands out of the tile when the scene runs.
    @ViewBuilder
    private var ripple: some View {
        if !reduced && !Nova.isPad {
            RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous)
                .strokeBorder(tint, lineWidth: 2)
                .keyframeAnimator(initialValue: 0.0, trigger: runs) { content, value in
                    content
                        .opacity(value > 0 ? (1 - value) * 0.9 : 0)
                        .scaleEffect(1 + value * 0.08)
                } keyframes: { _ in
                    MoveKeyframe(0.001)
                    LinearKeyframe(1.0, duration: 0.55)
                    MoveKeyframe(0.0)
                }
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Timed routines

private struct NewRoutineSurface: ViewModifier {
    @Environment(\.orbitDesign) private var design

    func body(content: Content) -> some View {
        if design == .nova, !Nova.isPad {
            content.frame(minHeight: 44).novaSurface(radius: 22, interactive: true)
        } else {
            content.background(Color.white.opacity(0.1), in: Capsule())
        }
    }
}

/// Build-your-own AC timelines ("in 30 min turn the master AC on at 24°, an
/// hour later turn it off"). Made for Theo, available to everyone. Each
/// routine is saved to Home Assistant as a script, so HA runs the delays.
struct TimedRoutinesSection: View {
    @EnvironmentObject private var store: HomeStore
    @State private var editing: OrbitRoutine?

    private var defaultAC: String {
        switch store.selectedProfile {
        case .alex: store.catalog.bedroomAC
        case .mia: store.catalog.miaAC
        case .nora, .theo: store.catalog.masterBedroomAC
        }
    }

    private var templates: [OrbitRoutine] {
        let ac = defaultAC
        let name = store.routineClimateName(ac)
        return [
            OrbitRoutine(name: "Cool before bed", steps: [
                OrbitRoutineStep(delayMinutes: 30, climateEntityID: ac, action: .turnOn, hvacMode: "cool", temperature: 24, fanMode: "low")
            ]),
            OrbitRoutine(name: "Sleep timer", steps: [
                OrbitRoutineStep(delayMinutes: 0, climateEntityID: ac, action: .turnOn, hvacMode: "cool", temperature: 23, fanMode: "medium"),
                OrbitRoutineStep(delayMinutes: 30, climateEntityID: ac, action: .adjust, temperature: 25, fanMode: "low"),
                OrbitRoutineStep(delayMinutes: 30, climateEntityID: ac, action: .turnOff)
            ]),
            OrbitRoutine(name: "\(name) off in 1 hour", steps: [
                OrbitRoutineStep(delayMinutes: 60, climateEntityID: ac, action: .turnOff)
            ])
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Timed Routines")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Schedule AC changes now, later, or in steps")
                        .font(.caption)
                        .foregroundStyle(Nova.secondaryText)
                }
                Spacer()
                Button {
                    OrbitHaptics.tap()
                    editing = OrbitRoutine(name: "New routine", steps: [
                        OrbitRoutineStep(climateEntityID: defaultAC)
                    ])
                } label: {
                    Label("New", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .modifier(NewRoutineSurface())
                        .foregroundStyle(.white)
                }
                .buttonStyle(NovaPressStyle(scale: 0.94))
            }

            ForEach(store.routines) { routine in
                TimedRoutineCard(routine: routine) { editing = routine }
            }

            if store.routines.isEmpty {
                Text("Start from an idea")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Nova.tertiaryText)
                ForEach(templates) { template in
                    Button {
                        OrbitHaptics.tap()
                        editing = template
                    } label: {
                        HStack(spacing: 12) {
                            NovaGlyph(symbol: "timer", tint: .orbitTeal, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(template.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text(routineSummary(template, store: store))
                                    .font(.caption)
                                    .foregroundStyle(Nova.secondaryText)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Nova.tertiaryText)
                        }
                        .padding(14)
                        .novaSurface(radius: Nova.Radius.tile, tint: .orbitTeal, tintStrength: 0.12, interactive: true)
                    }
                    .buttonStyle(NovaPressStyle())
                }
            }
        }
        .sheet(item: $editing) { routine in
            TimedRoutineEditor(routine: routine, isSaved: store.routines.contains { $0.id == routine.id })
                .environmentObject(store)
        }
    }
}

private struct TimedRoutineCard: View {
    @EnvironmentObject private var store: HomeStore
    let routine: OrbitRoutine
    let edit: () -> Void
    @State private var confirmsDelete = false

    var body: some View {
        let isPending = store.pendingRoutineIDs.contains(routine.id)
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let endsAt = store.routineRunEndsAt[routine.id].flatMap { $0 > context.date ? $0 : nil }
            HStack(spacing: 13) {
                Button(action: edit) {
                    HStack(spacing: 13) {
                        NovaGlyph(symbol: endsAt == nil ? "timer" : "timer.circle.fill", tint: endsAt == nil ? .orbitTeal : .orbitGold, size: 44, filled: endsAt != nil)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(routine.name)
                                .font(.headline)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(endsAt.map { "Running · done around \($0.formatted(date: .omitted, time: .shortened))" }
                                 ?? routineSummary(routine, store: store))
                                .font(.caption)
                                .foregroundStyle(endsAt == nil ? Nova.secondaryText : Color.orbitGold)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Menu {
                    Button("Edit", systemImage: "pencil", action: edit)
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        confirmsDelete = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Nova.secondaryText)
                        .frame(width: 32, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More options for \(routine.name)")

                if isPending {
                    ProgressView().frame(width: 36)
                } else {
                    Button {
                        OrbitHaptics.tap()
                        Task {
                            if endsAt != nil {
                                await store.stopRoutine(routine)
                            } else {
                                await store.startRoutine(routine)
                            }
                        }
                    } label: {
                        Image(systemName: endsAt == nil ? "play.circle.fill" : "stop.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(endsAt == nil ? Color.orbitTeal : Color.orbitGold)
                    }
                    .buttonStyle(NovaPressStyle(scale: 0.9))
                    .accessibilityLabel(endsAt == nil ? "Start \(routine.name)" : "Stop \(routine.name)")
                }
            }
            .padding(14)
            .novaSurface(radius: Nova.Radius.tile, tint: endsAt == nil ? .orbitTeal : .orbitGold, tintStrength: 0.15, interactive: true)
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Delete", systemImage: "trash", role: .destructive) {
                confirmsDelete = true
            }
        }
        .confirmationDialog("Delete \(routine.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete Routine", role: .destructive) {
                OrbitHaptics.tap()
                Task { await store.deleteRoutine(routine) }
            }
        } message: {
            Text("It stops if it's running and is removed from Home Assistant.")
        }
    }
}

/// "Now: Master AC on · Cool 24° · Low → +30 min: 25° → +30 min: off"
@MainActor
func routineSummary(_ routine: OrbitRoutine, store: HomeStore) -> String {
    let multipleACs = Set(routine.steps.map(\.climateEntityID)).count > 1
    return routine.steps.enumerated().map { index, step in
        let when = step.delayMinutes == 0
            ? (index == 0 ? "Now" : "Then")
            : "+\(routineDuration(step.delayMinutes))"
        let ac = multipleACs || index == 0 ? "\(store.routineClimateName(step.climateEntityID)) " : ""
        var parts: [String] = []
        switch step.action {
        case .turnOn:
            parts.append("\(ac)on · \(store.displayName(step.hvacMode))")
            if let temperature = step.temperature { parts.append("\(Int(temperature))°") }
            if let fan = step.fanMode { parts.append("fan \(store.displayName(fan).lowercased())") }
        case .adjust:
            if let temperature = step.temperature { parts.append("\(ac)\(Int(temperature))°") }
            if let fan = step.fanMode { parts.append("fan \(store.displayName(fan).lowercased())") }
            if parts.isEmpty { parts.append("\(ac)no change") }
        case .turnOff:
            parts.append("\(ac)off")
        }
        return "\(when): \(parts.joined(separator: " · "))"
    }
    .joined(separator: " → ")
}

func routineDuration(_ minutes: Int) -> String {
    if minutes < 60 { return "\(minutes) min" }
    let hours = minutes / 60
    let rest = minutes % 60
    return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
}

private struct TimedRoutineEditor: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var routine: OrbitRoutine
    @State private var confirmsDelete = false
    let isSaved: Bool

    private let delayChoices = [0, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240]

    init(routine: OrbitRoutine, isSaved: Bool) {
        _routine = State(initialValue: routine)
        self.isSaved = isSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Routine name", text: $routine.name)
                } footer: {
                    Text(routine.totalMinutes > 0
                         ? "Runs for about \(routineDuration(routine.totalMinutes)). Home Assistant handles the timing, so it keeps going if your phone is locked or away."
                         : "Runs straight away.")
                }

                ForEach($routine.steps) { $step in
                    let index = routine.steps.firstIndex { $0.id == step.id } ?? 0
                    Section {
                        Picker("When", selection: $step.delayMinutes) {
                            ForEach(delayChoices, id: \.self) { minutes in
                                Text(minutes == 0
                                     ? (index == 0 ? "Right away" : "Straight after")
                                     : "\(routineDuration(minutes)) later")
                                    .tag(minutes)
                            }
                        }

                        Picker("Air conditioner", selection: $step.climateEntityID) {
                            ForEach(store.routineClimateChoices, id: \.entityID) { choice in
                                Text(choice.title).tag(choice.entityID)
                            }
                        }

                        Picker("Action", selection: $step.action) {
                            ForEach(OrbitRoutineStep.Action.allCases) { action in
                                Text(action.label).tag(action)
                            }
                        }
                        .pickerStyle(.segmented)

                        if step.action == .turnOn {
                            Picker("Mode", selection: $step.hvacMode) {
                                ForEach(store.routineHVACModes(step.climateEntityID), id: \.self) { mode in
                                    Text(store.displayName(mode)).tag(mode)
                                }
                            }
                        }

                        if step.action != .turnOff {
                            temperatureRow($step)
                            Picker("Fan", selection: $step.fanMode) {
                                Text("Unchanged").tag(String?.none)
                                ForEach(store.routineFanModes(step.climateEntityID), id: \.self) { fan in
                                    Text(store.displayName(fan)).tag(Optional(fan))
                                }
                            }
                        }

                        if routine.steps.count > 1 {
                            Button("Remove step", role: .destructive) {
                                routine.steps.removeAll { $0.id == step.id }
                            }
                        }
                    } header: {
                        Text("Step \(index + 1)")
                    }
                }

                Section {
                    Button {
                        let last = routine.steps.last
                        routine.steps.append(
                            OrbitRoutineStep(
                                delayMinutes: 30,
                                climateEntityID: last?.climateEntityID ?? store.catalog.masterBedroomAC,
                                action: last?.action == .turnOff ? .turnOn : .adjust,
                                hvacMode: last?.hvacMode ?? "cool",
                                temperature: last?.temperature ?? 24,
                                fanMode: nil
                            )
                        )
                    } label: {
                        Label("Add step", systemImage: "plus.circle.fill")
                    }
                }

                Section {
                    Button {
                        Task {
                            await store.startRoutine(trimmed)
                            dismiss()
                        }
                    } label: {
                        Label("Save & start now", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                            .font(.headline)
                    }
                    .disabled(store.pendingRoutineIDs.contains(routine.id) || routine.steps.isEmpty)
                }

                if isSaved {
                    Section {
                        Button(role: .destructive) {
                            confirmsDelete = true
                        } label: {
                            Label("Delete Routine", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .confirmationDialog("Delete \(routine.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete Routine", role: .destructive) {
                    let saved = routine
                    Task { await store.deleteRoutine(saved) }
                    dismiss()
                }
            } message: {
                Text("It stops if it's running and is removed from Home Assistant.")
            }
            .navigationTitle(isSaved ? "Edit Routine" : "New Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.saveRoutine(trimmed)
                        dismiss()
                    }
                    .disabled(routine.steps.isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }

    private var trimmed: OrbitRoutine {
        var copy = routine
        copy.name = copy.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if copy.name.isEmpty { copy.name = "Routine" }
        return copy
    }

    @ViewBuilder
    private func temperatureRow(_ step: Binding<OrbitRoutineStep>) -> some View {
        let range = store.routineTemperatureRange(step.wrappedValue.climateEntityID)
        Toggle("Set temperature", isOn: Binding(
            get: { step.wrappedValue.temperature != nil },
            set: { step.wrappedValue.temperature = $0 ? min(max(24, range.lowerBound), range.upperBound) : nil }
        ))
        if let temperature = step.wrappedValue.temperature {
            Stepper(
                "\(Int(temperature))°",
                value: Binding(
                    get: { temperature },
                    set: { step.wrappedValue.temperature = $0 }
                ),
                in: range,
                step: 1
            )
        }
    }
}
