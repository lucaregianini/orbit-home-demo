import SwiftUI
import UIKit

struct LEDControlSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.orbitDesign) private var design
    @State private var brightness = 1.0
    @State private var selectedLook = LEDPreset.white
    @State private var hasUnsavedChanges = false
    var target: LEDTarget = .bedroomLEDs

    private var snapshot: LEDStateSnapshot { store.ledSnapshot(for: target) }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var isNovaPhone: Bool { design == .nova && !isPad }
    /// Decoration stays small in Nova so the controls start higher.
    private var glowSize: CGFloat { isNovaPhone ? 104 : 170 }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                ScrollView {
                    VStack(spacing: 26) {
                        ZStack {
                            Circle()
                                .fill(selectedLook.color.opacity(0.45))
                                .frame(width: glowSize, height: glowSize)
                                .blur(radius: 34)

                            animatedLEDSymbol
                        }
                        .frame(height: glowSize + 10)

                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(target.title)
                                        .font(.title3.weight(.bold))
                                    Text(
                                        !snapshot.isAvailable
                                            ? "Unavailable"
                                            : (snapshot.isOn ? "On · \(Int(brightness * 100))%" : "Off")
                                    )
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Toggle("\(target.title) power", isOn: Binding(
                                    get: { snapshot.isOn },
                                    set: { isOn in Task { await store.setLEDPower(isOn, target: target) } }
                                ))
                                .labelsHidden()
                                .tint(isNovaPhone ? selectedLook.color : Color.orbitPurple)
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            HStack {
                                Label("Brightness", systemImage: "sun.min.fill")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            Text("\(Int(brightness * 100))%")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .contentTransition(.numericText())
                            }

                            Slider(value: $brightness, in: 0.05...1) { isEditing in
                                if isEditing {
                                    hasUnsavedChanges = true
                                }
                            }
                                .tint(selectedLook.color)
                        }
                        .padding(19)
                        .orbitGlass(cornerRadius: 26, tint: selectedLook.color)

                        VStack(alignment: .leading, spacing: 15) {
                            Text("Color")
                                .font(.headline)

                            HStack(spacing: 0) {
                                ForEach(LEDPreset.all) { look in
                                    Button {
                                        withAnimation(
                                            OrbitMotion.standard(
                                                reduceMotion: reduceMotion,
                                                isPad: isPad
                                            )
                                        ) {
                                            selectedLook = look
                                        }
                                        hasUnsavedChanges = true
                                        OrbitHaptics.selection()
                                    } label: {
                                        VStack(spacing: 8) {
                                            Circle()
                                                .fill(look.color.gradient)
                                                .frame(width: 43, height: 43)
                                                .overlay {
                                                    if selectedLook == look {
                                                        Circle()
                                                            .stroke(.white, lineWidth: 3)
                                                            .padding(-4)
                                                    }
                                                }
                                                .shadow(color: look.color.opacity(0.35), radius: 9)

                                            Text(look.name)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(selectedLook == look ? .white : .secondary)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Button {
                            OrbitHaptics.success()
                            Task {
                                await store.setLEDs(
                                    brightness: brightness,
                                    rgb: (selectedLook.rgb.red, selectedLook.rgb.green, selectedLook.rgb.blue),
                                    target: target
                                )
                                hasUnsavedChanges = false
                                syncFromStore()
                            }
                        } label: {
                            Label("Apply \(selectedLook.name)", systemImage: "sparkles")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                        }
                        .orbitGlassButtonStyle(prominent: true)
                        .tint(selectedLook.color)
                    }
                    .orbitEntrance(enabled: !isPad, distance: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 34)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(target.shortTitle)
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
        .onAppear {
            syncFromStore()
        }
        .onChange(of: snapshot) { _, snapshot in
            guard !hasUnsavedChanges else { return }
            syncFromStore(snapshot)
        }
    }

    @ViewBuilder
    private var animatedLEDSymbol: some View {
        if isPad || reduceMotion {
            Image(systemName: "lightspectrum.horizontal")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.white)
        } else if #available(iOS 18.0, *) {
            Image(systemName: "lightspectrum.horizontal")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.white)
                .symbolEffect(.breathe, options: .repeating, isActive: snapshot.isOn)
        } else {
            Image(systemName: "lightspectrum.horizontal")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.white)
                .symbolEffect(.pulse, options: .repeating, isActive: snapshot.isOn)
        }
    }

    private func syncFromStore(_ snapshot: LEDStateSnapshot? = nil) {
        let current = snapshot ?? self.snapshot
        guard current.isAvailable else { return }

        if let liveBrightness = current.brightness {
            brightness = min(max(liveBrightness, 0.05), 1)
        }

        if let liveRGB = current.rgb {
            selectedLook = LEDPreset.closest(to: liveRGB) ?? .custom(liveRGB)
        }
    }
}

private extension LEDPreset {
    var color: Color {
        Color(
            red: Double(rgb.red) / 255,
            green: Double(rgb.green) / 255,
            blue: Double(rgb.blue) / 255
        )
    }
}

// MARK: - Full colour light page

/// Unrestricted control for a colour light: power, brightness, any colour
/// (quick swatches plus the system colour picker), the dedicated white
/// channel when the strip has one, and every effect the integration
/// exposes. Changes apply live, the way the Home app does, so there is no
/// separate Apply step.
struct RGBLightControlSheet: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let entityID: String
    let title: String
    var symbol = "lightspectrum.horizontal"

    @State private var brightness = 1.0
    @State private var isEditingBrightness = false
    @State private var pickerColor = Color.white
    @State private var pendingCustomColor: LEDRGBColor?
    @State private var showsAllEffects = false

    private var snapshot: RGBLightSnapshot { store.rgbLightSnapshot(entityID) }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var liveColor: Color {
        if snapshot.isWhiteMode { return .white }
        return snapshot.rgb.map(Color.init(ledRGB:)) ?? .white
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: OrbitSpacing.section) {
                        preview
                        powerCard
                        colorSection
                        if !snapshot.effects.isEmpty {
                            effectsSection
                        }
                    }
                    .disabled(!snapshot.isAvailable)
                    .orbitEntrance(enabled: !isPad, distance: 8)
                    .frame(maxWidth: isPad ? 640 : .infinity, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, OrbitSpacing.page)
                    .padding(.top, 10)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .orbitToolbarButtonStyle()
                }
            }
            .navigationDestination(isPresented: $showsAllEffects) {
                RGBLightEffectsList(entityID: entityID, title: title, clearEffect: clearEffect)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { sync(snapshot) }
        .onChange(of: snapshot) { _, newValue in sync(newValue) }
        .task(id: pendingCustomColor) {
            // The system picker reports every drag step; send only once the
            // finger settles so HA isn't flooded.
            guard let color = pendingCustomColor else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            pendingCustomColor = nil
            await store.setRGBLightColor(
                color,
                entityID: entityID,
                friendlyName: title,
                clearingEffect: solidEffectName
            )
        }
    }

    // MARK: Preview

    private var preview: some View {
        VStack(spacing: 18) {
            ZStack {
                Capsule()
                    .fill(previewFill)
                    .frame(height: 64)
                    .blur(radius: 30)
                    .opacity(snapshot.isOn ? 0.55 + brightness * 0.4 : 0)

                Capsule()
                    .fill(snapshot.isOn ? previewFill : AnyShapeStyle(Color.white.opacity(0.08)))
                    .frame(height: 14)
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .opacity(snapshot.isOn ? 0.45 + brightness * 0.55 : 1)
            }
            .padding(.horizontal, 24)
            .frame(height: 96)
            .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text(snapshot.isAvailable ? (snapshot.isOn ? "On" : "Off") : "Unavailable")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(snapshot.isAvailable ? Color.white : Color.red)
                Text(store.rgbLightSubtitle(entityID))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
        .animation(OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad), value: snapshot)
    }

    private var previewFill: AnyShapeStyle {
        if snapshot.activeEffect != nil {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        return AnyShapeStyle(liveColor.gradient)
    }

    // MARK: Power and brightness

    private var powerCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle(isOn: Binding(
                get: { snapshot.isOn },
                set: { isOn in
                    OrbitHaptics.tap()
                    Task { await store.setRGBLightPower(isOn, entityID: entityID, friendlyName: title) }
                }
            )) {
                Label(title, systemImage: symbol)
                    .font(.headline)
            }
            .tint(liveColor == .white ? Color.orbitPurple : liveColor)

            Divider().overlay(Color.white.opacity(0.08))

            HStack {
                Text("Brightness")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int((brightness * 100).rounded()))%")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }

            HStack(spacing: 12) {
                Image(systemName: "sun.min.fill")
                    .foregroundStyle(.secondary)
                Slider(value: $brightness, in: 0.01...1) { editing in
                    isEditingBrightness = editing
                    guard !editing else { return }
                    OrbitHaptics.selection()
                    Task {
                        await store.setRGBLightBrightness(brightness, entityID: entityID, friendlyName: title)
                    }
                }
                .tint(liveColor == .white ? Color.orbitGold : liveColor)
                .accessibilityLabel("Brightness")
                .accessibilityValue("\(Int((brightness * 100).rounded())) percent")
                Image(systemName: "sun.max.fill")
                    .foregroundStyle(.secondary)
            }
            .imageScale(.medium)
        }
        .padding(19)
        .orbitGlass(cornerRadius: 26, tint: liveColor)
    }

    // MARK: Colour

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 13) {
            SectionTitle(title: "Color")

            VStack(spacing: 18) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 54, maximum: 64), spacing: 10)], spacing: 14) {
                    swatchButton(
                        name: "White",
                        color: .white,
                        isSelected: isWhiteSelected
                    ) {
                        Task {
                            await store.setRGBLightWhite(
                                entityID: entityID,
                                friendlyName: title,
                                brightness: brightness
                            )
                        }
                    }

                    ForEach(RGBSwatch.all) { swatch in
                        swatchButton(
                            name: swatch.name,
                            color: Color(ledRGB: swatch.rgb),
                            isSelected: isSelected(swatch)
                        ) {
                            Task {
                                await store.setRGBLightColor(
                                    swatch.rgb,
                                    entityID: entityID,
                                    friendlyName: title,
                                    clearingEffect: solidEffectName
                                )
                            }
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                ColorPicker(
                    selection: Binding(
                        get: { pickerColor },
                        set: { newColor in
                            pickerColor = newColor
                            pendingCustomColor = LEDRGBColor(newColor)
                        }
                    ),
                    supportsOpacity: false
                ) {
                    Label("Custom Color", systemImage: "paintpalette.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .padding(17)
            .orbitGlass(cornerRadius: 26, tint: liveColor)
        }
    }

    private func swatchButton(
        name: String,
        color: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            OrbitHaptics.selection()
            action()
        } label: {
            Circle()
                .fill(color.gradient)
                .frame(width: 44, height: 44)
                .overlay {
                    Circle().stroke(Color.white.opacity(0.18), lineWidth: 1)
                }
                .overlay {
                    if isSelected {
                        Circle()
                            .stroke(Color.white, lineWidth: 2.5)
                            .padding(-5)
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(color.isLight ? Color.black.opacity(0.75) : .white)
                    }
                }
                .frame(width: 54, height: 54)
                .contentShape(Circle())
        }
        .buttonStyle(OrbitPressStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var isWhiteSelected: Bool {
        guard snapshot.isOn, snapshot.activeEffect == nil else { return false }
        if snapshot.isWhiteMode { return true }
        guard let rgb = snapshot.rgb else { return false }
        return min(rgb.red, rgb.green, rgb.blue) >= 235
    }

    private func isSelected(_ swatch: RGBSwatch) -> Bool {
        guard snapshot.isOn,
              snapshot.activeEffect == nil,
              !snapshot.isWhiteMode,
              let rgb = snapshot.rgb,
              !isWhiteSelected else { return false }
        return RGBSwatch.closest(to: rgb)?.id == swatch.id
    }

    // MARK: Effects

    /// WLED's "Solid" doubles as "no effect"; other integrations stop an
    /// effect when a plain colour is sent.
    private var solidEffectName: String? {
        snapshot.activeEffect != nil && snapshot.effects.contains("Solid") ? "Solid" : nil
    }

    private var featuredEffects: [String] {
        let effects = snapshot.effects.filter { $0.lowercased() != "solid" }
        guard effects.count > 24 else { return effects }
        let preferred = [
            "Breathe", "Rainbow", "Colorloop", "Aurora", "Candle", "Fire 2012",
            "Twinkle", "Pacifica", "Lake", "Sunrise", "Fade", "Ripple"
        ]
        var featured = preferred.filter(effects.contains)
        if let active = snapshot.activeEffect, !featured.contains(active) {
            featured.insert(active, at: 0)
        }
        return featured
    }

    private var effectsSection: some View {
        let allCount = snapshot.effects.filter { $0.lowercased() != "solid" }.count
        let showsBrowse = allCount > featuredEffects.count

        return VStack(alignment: .leading, spacing: 13) {
            SectionTitle(
                title: "Effects",
                actionTitle: showsBrowse ? "All \(allCount)" : nil,
                action: showsBrowse ? { showsAllEffects = true } : nil
            )

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
                effectPill(name: "None", symbol: "circle.slash", isSelected: snapshot.isOn && snapshot.activeEffect == nil) {
                    clearEffect()
                }
                ForEach(featuredEffects, id: \.self) { effect in
                    effectPill(
                        name: RGBLightSnapshot.displayName(forEffect: effect),
                        symbol: "sparkles",
                        isSelected: snapshot.isOn && snapshot.activeEffect == effect
                    ) {
                        Task { await store.setRGBLightEffect(effect, entityID: entityID, friendlyName: title) }
                    }
                }
            }
        }
    }

    private func effectPill(
        name: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            OrbitHaptics.selection()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : symbol)
                    .foregroundStyle(isSelected ? Color.orbitTeal : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .orbitGlass(cornerRadius: 16, tint: isSelected ? .orbitTeal : .white, interactive: true)
        }
        .buttonStyle(OrbitPressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func clearEffect() {
        Task {
            if snapshot.effects.contains("Solid") {
                await store.setRGBLightEffect("Solid", entityID: entityID, friendlyName: title)
            } else if snapshot.isWhiteMode {
                await store.setRGBLightWhite(entityID: entityID, friendlyName: title, brightness: brightness)
            } else {
                await store.setRGBLightColor(
                    snapshot.rgb ?? LEDRGBColor(red: 255, green: 255, blue: 255),
                    entityID: entityID,
                    friendlyName: title
                )
            }
        }
    }

    // MARK: Sync

    private func sync(_ snapshot: RGBLightSnapshot) {
        guard snapshot.isAvailable else { return }
        if !isEditingBrightness, let live = snapshot.brightness {
            brightness = min(max(live, 0.01), 1)
        }
        if pendingCustomColor == nil, let rgb = snapshot.rgb {
            pickerColor = Color(ledRGB: rgb)
        }
    }
}

/// The searchable list behind "All effects" for strips with long catalogues
/// such as WLED.
private struct RGBLightEffectsList: View {
    @EnvironmentObject private var store: HomeStore
    let entityID: String
    let title: String
    let clearEffect: () -> Void
    @State private var query = ""

    private var snapshot: RGBLightSnapshot { store.rgbLightSnapshot(entityID) }

    private var effects: [String] {
        let all = snapshot.effects.filter { $0.lowercased() != "solid" }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        return all.filter { RGBLightSnapshot.displayName(forEffect: $0).localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        List {
            if query.isEmpty {
                row("None", isSelected: snapshot.isOn && snapshot.activeEffect == nil) {
                    clearEffect()
                }
            }
            ForEach(effects, id: \.self) { effect in
                row(
                    RGBLightSnapshot.displayName(forEffect: effect),
                    isSelected: snapshot.isOn && snapshot.activeEffect == effect
                ) {
                    Task { await store.setRGBLightEffect(effect, entityID: entityID, friendlyName: title) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AmbientBackground())
        .searchable(text: $query, prompt: "Search effects")
        .navigationTitle("Effects")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ name: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            OrbitHaptics.selection()
            action()
        } label: {
            HStack {
                Text(name)
                    .foregroundStyle(.white)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.orbitTeal)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Quick colours spread around the hue wheel; the system picker covers
/// everything in between.
private struct RGBSwatch: Identifiable {
    let id: String
    let name: String
    let rgb: LEDRGBColor

    init(_ name: String, _ red: Int, _ green: Int, _ blue: Int) {
        id = name
        self.name = name
        rgb = LEDRGBColor(red: red, green: green, blue: blue)
    }

    static let all: [RGBSwatch] = [
        .init("Warm White", 255, 190, 120),
        .init("Red", 255, 0, 0),
        .init("Coral", 255, 80, 60),
        .init("Orange", 255, 120, 0),
        .init("Amber", 255, 175, 0),
        .init("Yellow", 255, 230, 0),
        .init("Lime", 160, 255, 0),
        .init("Green", 0, 255, 40),
        .init("Mint", 0, 255, 150),
        .init("Turquoise", 0, 255, 210),
        .init("Cyan", 0, 230, 255),
        .init("Sky", 0, 140, 255),
        .init("Blue", 0, 40, 255),
        .init("Indigo", 80, 0, 255),
        .init("Purple", 150, 0, 255),
        .init("Lavender", 190, 140, 255),
        .init("Magenta", 255, 0, 220),
        .init("Pink", 255, 60, 140),
        .init("Rose", 255, 0, 90)
    ]

    /// Matches by hue/saturation ratio so a dimmed strip still finds its swatch.
    static func closest(to rgb: LEDRGBColor) -> RGBSwatch? {
        func normalized(_ c: LEDRGBColor) -> (Double, Double, Double) {
            let m = Double(max(c.red, c.green, c.blue))
            guard m > 0 else { return (0, 0, 0) }
            return (Double(c.red) / m, Double(c.green) / m, Double(c.blue) / m)
        }
        let target = normalized(rgb)
        return all
            .map { swatch -> (RGBSwatch, Double) in
                let n = normalized(swatch.rgb)
                let d = pow(n.0 - target.0, 2) + pow(n.1 - target.1, 2) + pow(n.2 - target.2, 2)
                return (swatch, d.squareRoot() * 255)
            }
            .filter { $0.1 <= 40 }
            .min { $0.1 < $1.1 }?
            .0
    }
}

extension Color {
    init(ledRGB rgb: LEDRGBColor) {
        self.init(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }

    /// Picks dark glyphs on pale swatches so the checkmark stays legible.
    var isLight: Bool {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return false }
        return 0.299 * red + 0.587 * green + 0.114 * blue > 0.7
    }
}

extension LEDRGBColor {
    init(_ color: Color) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func channel(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        self.init(red: channel(red), green: channel(green), blue: channel(blue))
    }
}
