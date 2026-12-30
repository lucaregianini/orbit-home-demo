import SwiftUI
import UIKit

/// Nova's AC page, modelled on Rewise: a calm header with a status pill, a
/// large target dial with ± buttons, the room's own readings, a primary power
/// button, then Mode and Fan speed as quiet rows. Every command goes through
/// the same `HomeStore` helpers as the OG sheet.
struct NovaACControlSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced

    let entityID: String
    let title: String

    @State private var target = 18.0
    @State private var selectedMode = "cool"
    @State private var nudges: [String: Int] = [:]
    @State private var confirmations = 0
    /// Commands in flight — drives Rewise's "Sending your change…" state.
    @State private var pendingCommands = 0
    /// The temperature under the finger while the iPhone dial is dragged; sent on release.
    @State private var dragTarget: Double?
    @GestureState private var isDragging = false

    private var isSending: Bool { pendingCommands > 0 }

    private let range = 16.0...30.0

    private static let allModes: [(id: String, title: String, symbol: String, tint: Color)] = [
        ("cool", "Cool", "snowflake", .orbitTeal),
        ("heat", "Heat", "sun.max.fill", .orbitGold),
        ("fan_only", "Fan", "fan.fill", .orbitPurple),
        ("dry", "Dry", "drop.fill", .orbitIndigo)
    ]

    /// Same filtering as the OG sheet: the entity's reported modes, else the first three.
    private var modes: [(id: String, title: String, symbol: String, tint: Color)] {
        let reported = store.state(for: entityID)?.attributes["hvac_modes"]?.stringArrayValue ?? []
        guard !reported.isEmpty else { return Array(Self.allModes.prefix(3)) }
        let filtered = Self.allModes.filter { reported.contains($0.id) }
        return filtered.isEmpty ? Array(Self.allModes.prefix(3)) : filtered
    }

    private var isOn: Bool { store.climateIsOn(entityID) }
    private var isAvailable: Bool { store.climateIsAvailable(entityID) }
    private var currentMode: String { store.climateMode(entityID) }

    private var accent: Color {
        guard isAvailable else { return .red }
        return Self.allModes.first { $0.id == (isOn ? currentMode : selectedMode) }?.tint ?? .orbitTeal
    }

    private var statusTitle: String {
        guard isAvailable else { return "Unavailable" }
        switch currentMode {
        case "cool": return "Cooling"
        case "heat": return "Heating"
        case "fan_only": return "Fan only"
        case "dry": return "Drying"
        default: return "Off"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                NovaBackground(energy: isOn ? 0.7 : 0.3)

                // Sized to fit one screen; scrolls only at the largest text sizes.
                ScrollView {
                    VStack(alignment: .leading, spacing: Nova.isPad ? 14 : 16) {
                        header
                            .novaAppear(0)
                        dialCard
                            .novaAppear(1)
                        controls
                            .novaAppear(2)
                    }
                    .padding(.horizontal, Nova.gutter)
                    .padding(.bottom, 16)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .animation(Nova.spring(reduced) ?? Nova.fade, value: isOn)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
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
        .sensoryFeedback(.selection, trigger: nudges)
        .onAppear {
            target = store.climateTargetTemperature(entityID) ?? 18
            syncMode(currentMode)
        }
        .onChange(of: store.climateTargetTemperature(entityID)) { _, value in
            guard let value else { return }
            target = value
            confirmations += 1
        }
        .onChange(of: currentMode) { _, mode in
            syncMode(mode)
            confirmations += 1
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.largeTitle.weight(.semibold))
                .tracking(-0.6)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            HStack(spacing: 5) {
                Image(systemName: isAvailable ? (isOn ? modeSymbol(currentMode) : "power") : "exclamationmark.triangle.fill")
                    .contentTransition(.symbolEffect(.replace))
                Text(statusTitle)
                    .contentTransition(.interpolate)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(isOn ? accent : Nova.secondaryText)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background((isOn ? accent : Color.white).opacity(0.12), in: Capsule())
            .fixedSize()
            .animation(Nova.snappy(reduced) ?? Nova.fade, value: statusTitle)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Status: \(statusTitle)")
        }
    }

    // MARK: Dial

    private var dialSize: CGFloat { Nova.isPad ? 214 : 256 }

    private var shownTarget: Double { dragTarget ?? target }

    private var level: Double {
        (min(max(shownTarget, range.lowerBound), range.upperBound) - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    private var dialCard: some View {
        VStack(spacing: 14) {
            if Nova.isPad {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: isOn ? modeSymbol(currentMode) : "power")
                        .contentTransition(.symbolEffect(.replace))
                    Text(isOn ? modeTitle(currentMode) : "Power off")
                        .contentTransition(.interpolate)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? accent : Nova.secondaryText)
                .accessibilityElement(children: .combine)
                Spacer()
                if isSending {
                    ProgressView()
                        .transition(.opacity.combined(with: .scale(scale: 0.6)))
                        .accessibilityLabel("Sending change")
                }
            }
            }

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)
                Circle()
                    .trim(from: 0.12, to: 0.88)
                    .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: Nova.isPad ? 5 : 8, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.12, to: 0.12 + 0.76 * max(level, 0.02))
                    .stroke(accent.opacity(isOn ? 0.9 : 0.3), style: StrokeStyle(lineWidth: Nova.isPad ? 5 : 8, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .animation(Nova.spring(reduced) ?? Nova.fade, value: level)
                if !Nova.isPad { knob }
                if !reduced && !Nova.isPad {
                    // A single ring pulse whenever Home Assistant confirms a change.
                    Circle()
                        .stroke(accent, lineWidth: 2)
                        .phaseAnimator([0.0, 1.0, 2.0], trigger: confirmations) { content, phase in
                            content
                                .scaleEffect(1 + phase * 0.05)
                                .opacity(phase == 1 ? 0.3 : 0)
                        } animation: { _ in .easeOut(duration: 0.3) }
                }
                VStack(spacing: 6) {
                    Text("\(Int(shownTarget))°")
                        .font(.system(size: Nova.isPad ? 76 : 88, weight: .light, design: .rounded))
                        .tracking(-4)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(reduced ? .identity : .numericText())
                    if isSending && !Nova.isPad {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Sending change")
                    } else {
                        Text(Nova.isPad ? "Target temperature · °C" : (isAvailable ? (isOn ? "Target" : "Off") : "Unavailable"))
                            .font(Nova.isPad ? .caption : .subheadline)
                            .foregroundStyle(Nova.secondaryText)
                    }
                }
            }
            .frame(width: dialSize, height: dialSize)
            .overlay { if !Nova.isPad { dragRing } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Target temperature")
            .accessibilityValue("\(Int(target)) degrees Celsius")
            .accessibilityAdjustableAction { direction in
                step(direction == .increment ? 1 : -1)
            }

            HStack(spacing: 24) {
                stepButton("minus", label: "Decrease temperature", delta: -1)
                Text("\(Int(range.lowerBound))–\(Int(range.upperBound)) °C")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Nova.secondaryText)
                stepButton("plus", label: "Increase temperature", delta: 1)
            }

            if Nova.isPad || !isAvailable {
            Text(
                !isAvailable ? "Check the Home Assistant entity"
                    : (isSending ? "Sending your change…"
                        : (isOn ? "Last commanded target" : "Changes apply when the AC is on"))
            )
            .font(.footnote)
            .foregroundStyle(Nova.secondaryText)
            .contentTransition(.interpolate)
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(DialSurface(tint: isOn ? accent : nil))
        .animation(Nova.spring(reduced) ?? Nova.fade, value: isOn)
        .animation(Nova.fade, value: isSending)
        .disabled(!isAvailable)
    }

    // MARK: Dragging (iPhone only)

    private var knob: some View {
        Circle()
            .fill(Color.white)
            .overlay(Circle().strokeBorder(isOn ? accent : Color.gray, lineWidth: 4))
            .shadow(color: .black.opacity(0.3), radius: 4)
            .frame(width: 22, height: 22)
            .scaleEffect(dragTarget == nil ? 1 : 1.25)
            .offset(x: dialSize / 2)
            // Turned, not moved, so it follows the arc instead of cutting across the dial.
            .rotationEffect(.degrees(90 + 360 * (0.12 + 0.76 * max(level, 0.02))))
            .opacity(isAvailable ? 1 : 0)
            .animation(Nova.spring(reduced) ?? Nova.fade, value: level)
            .animation(Nova.spring(reduced) ?? Nova.fade, value: dragTarget == nil)
    }

    /// Only the ring takes the finger, so the middle still scrolls the page.
    private var dragRing: some View {
        Circle()
            .stroke(Color.clear, lineWidth: 1)
            .contentShape(.interaction, Circle().inset(by: 14).stroke(lineWidth: 56))
            .highPriorityGesture(drag)
            .sensoryFeedback(.selection, trigger: dragTarget) { _, new in new != nil }
            .onChange(of: isDragging) { _, active in
                if !active { dragTarget = nil }  // also covers a drag the system cancels
            }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($isDragging) { _, active, _ in active = true }
            .onChanged { value in
                guard isAvailable else { return }
                let dx = value.location.x - dialSize / 2, dy = value.location.y - dialSize / 2
                guard hypot(dx, dy) > dialSize * 0.18 else { return }  // ignore the centre
                var fraction = (atan2(dy, dx) - .pi / 2) / (2 * .pi)
                if fraction < 0 { fraction += 1 }
                // In the gap at the bottom this snaps to whichever end is nearer.
                let position = min(max((fraction - 0.12) / 0.76, 0), 1)
                let next = (range.lowerBound + position * (range.upperBound - range.lowerBound)).rounded()
                if next != dragTarget {
                    withAnimation(Nova.spring(reduced) ?? Nova.fade) { dragTarget = next }
                }
            }
            .onEnded { _ in
                guard let next = dragTarget else { return }
                step(next - target)
                dragTarget = nil
            }
    }

    private func stepButton(_ symbol: String, label: String, delta: Double) -> some View {
        let next = target + delta
        let enabled = range.contains(next) && isAvailable
        return Button {
            nudges[symbol, default: 0] += 1
            step(delta)
        } label: {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .symbolEffect(.bounce, value: nudges[symbol, default: 0])
                .foregroundStyle(enabled ? .white : Nova.tertiaryText)
                .frame(width: 64, height: Nova.isPad ? 52 : 64)
                .modifier(StepSurface())
                .contentShape(Capsule())
        }
        .buttonStyle(NovaPressStyle(scale: 0.9))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func step(_ delta: Double) {
        let next = min(max(target + delta, range.lowerBound), range.upperBound)
        guard next != target else { return }
        target = next
        send { await store.setClimate(entityID: entityID, friendlyName: title, temperature: next) }
    }

    /// Runs a command while showing the sending state, as Rewise does.
    private func send(_ command: @escaping () async -> Void) {
        pendingCommands += 1
        Task {
            await command()
            pendingCommands -= 1
        }
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 12) {
            Button {
                OrbitHaptics.tap()
                let mode = isOn ? "off" : selectedMode
                send { await store.setClimate(entityID: entityID, friendlyName: title, mode: mode) }
            } label: {
                Label(isOn ? "Turn Off" : "Turn On", systemImage: "power")
                    .symbolEffect(.bounce, value: isOn)
                    .contentTransition(.interpolate)
                    .font(.body.weight(.semibold))
                    .modifier(PowerSurface(isOn: isOn))
            }
            .buttonStyle(NovaPressStyle(scale: 0.98))
            .disabled(!isAvailable)

            if store.acHasRemoteScenes(entityID) {
                HStack(spacing: 12) {
                    remoteButton(.turbo, symbol: "bolt.fill", tint: .orbitGold)
                    remoteButton(.light, symbol: "lightbulb.fill", tint: .orbitTeal)
                }
            }

            VStack(spacing: 0) {
                controlRow("Mode", symbol: modeSymbol(selectedMode)) {
                    Picker("Mode", selection: Binding(
                        get: { selectedMode },
                        set: { mode in
                            selectedMode = mode
                            OrbitHaptics.selection()
                            send { await store.setClimate(entityID: entityID, friendlyName: title, mode: mode) }
                        }
                    )) {
                        ForEach(modes, id: \.id) { mode in
                            Text(mode.title).tag(mode.id)
                        }
                    }
                }

                if !store.climateFanModes(entityID).isEmpty {
                    Rectangle()
                        .fill(Nova.hairline)
                        .frame(height: 1)
                        .padding(.leading, 52)
                    controlRow("Fan speed", symbol: "fan") {
                        Picker("Fan speed", selection: Binding(
                            get: { store.climateFanMode(entityID) ?? "" },
                            set: { fan in
                                OrbitHaptics.selection()
                                send { await store.setClimateFanMode(fan, entityID: entityID, friendlyName: title) }
                            }
                        )) {
                            if store.climateFanMode(entityID) == nil {
                                Text("Choose").tag("")
                            }
                            ForEach(store.climateFanModes(entityID), id: \.self) { fan in
                                Text(displayName(fan)).tag(fan)
                            }
                        }
                    }
                }
            }
            .novaSurface(radius: Nova.Radius.control)
            .disabled(!isAvailable)
        }
    }

    /// One-shot remote presses (Turbo, unit display light) run as HA scenes.
    /// They sit between Power and Mode as two equal tiles and only appear on
    /// Alex's bedroom unit.
    private func remoteButton(_ scene: HomeStore.ACRemoteScene, symbol: String, tint: Color) -> some View {
        let enabled = isAvailable && store.acRemoteSceneIsAvailable(scene)
        return Button {
            OrbitHaptics.tap()
            nudges[scene.title, default: 0] += 1
            send { await store.pressACRemoteScene(scene) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .symbolEffect(.bounce, value: nudges[scene.title, default: 0])
                    .foregroundStyle(enabled ? tint : Nova.tertiaryText)
                    .accessibilityHidden(true)
                Text(scene.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(enabled ? .white : Nova.tertiaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(RoundedRectangle(cornerRadius: Nova.Radius.control, style: .continuous))
        }
        .buttonStyle(NovaPressStyle(scale: 0.96))
        .novaSurface(radius: Nova.isPad ? Nova.Radius.control : 28, interactive: !Nova.isPad)
        .disabled(!enabled)
        .accessibilityLabel("AC \(scene.title)")
        .accessibilityHint("Sends the \(scene.title) command to the air conditioner")
    }

    private func controlRow<Control: View>(_ title: String, symbol: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(accent)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title)
                .font(.body.weight(.medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            control()
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(accent)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
    }

    // MARK: Helpers

    private func syncMode(_ mode: String) {
        guard mode != "off", modes.contains(where: { $0.id == mode }) else { return }
        selectedMode = mode
    }

    private func modeTitle(_ mode: String) -> String {
        Self.allModes.first { $0.id == mode }?.title ?? displayName(mode)
    }

    private func modeSymbol(_ mode: String) -> String {
        Self.allModes.first { $0.id == mode }?.symbol ?? "power"
    }

    private func displayName(_ value: String) -> String {
        value.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ").capitalized
    }
}

/// iPhone: the dial sits straight on the canvas. The kiosk keeps its card.
private struct DialSurface: ViewModifier {
    let tint: Color?

    func body(content: Content) -> some View {
        if Nova.isPad {
            content.novaCard(tint: tint, padding: 18)
        } else {
            content.padding(.vertical, 8)
        }
    }
}

/// "Turn Off" is clear glass on iPhone. On the kiosk a running AC uses the
/// system red so the stopping action reads from across the room.
private struct PowerSurface: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if Nova.isPad {
            let shape = RoundedRectangle(cornerRadius: Nova.Radius.control, style: .continuous)
            content
                .frame(maxWidth: .infinity, minHeight: 24)
                .padding(.vertical, 14)
                .foregroundStyle(isOn ? .white : Nova.darkInk)
                .background(isOn ? Color.red : Color.white, in: shape)
                .contentShape(shape)
        } else {
            content.novaCapsule(prominent: !isOn)
        }
    }
}

private struct StepSurface: ViewModifier {
    func body(content: Content) -> some View {
        if Nova.isPad {
            content.background(Color.white.opacity(0.08), in: Capsule())
        } else {
            content.novaSurface(radius: 32, interactive: true)
        }
    }
}
