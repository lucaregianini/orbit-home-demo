import SwiftUI
import UIKit

// MARK: - Design mode

/// The two complete interface designs. OG is the original Orbit look; Nova is
/// the from-scratch redesign. Both drive the same `HomeStore`, so switching
/// never changes what a control does, only how it is presented.
enum OrbitDesign: String, CaseIterable, Identifiable, Sendable {
    case og
    case nova

    var id: String { rawValue }

    var name: String {
        switch self {
        case .og: "OG"
        case .nova: "Nova"
        }
    }

    var subtitle: String {
        switch self {
        case .og: "The original Orbit look"
        case .nova: "Orbit Home, room pages and a wall kiosk"
        }
    }
}

private struct OrbitDesignKey: EnvironmentKey {
    static let defaultValue: OrbitDesign = .og
}

extension EnvironmentValues {
    var orbitDesign: OrbitDesign {
        get { self[OrbitDesignKey.self] }
        set { self[OrbitDesignKey.self] = newValue }
    }
}

// MARK: - Tokens

/// Nova: a calm, deep canvas where devices *light up* when they are on.
/// Motion is tied to state changes (never perpetual), and the iPad kiosk path
/// uses opaque layered surfaces and short eased animations for older hardware.
enum Nova {
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    static let canvas = Color(red: 0.027, green: 0.030, blue: 0.044)
    static let raised = Color(red: 0.082, green: 0.089, blue: 0.116)
    static let raisedHigh = Color(red: 0.118, green: 0.127, blue: 0.162)
    /// Content cards on iPhone: a step above the canvas, never glass.
    static let cardFill = Color(red: 0.105, green: 0.113, blue: 0.145).opacity(0.82)
    static let hairline = Color.white.opacity(0.085)
    static let secondaryText = Color.white.opacity(0.64)
    static var tertiaryText: Color { Color.white.opacity(isPad ? 0.40 : 0.52) }
    static let darkInk = Color(red: 0.055, green: 0.063, blue: 0.086)

    enum Radius {
        static let card: CGFloat = 30
        static let tile: CGFloat = 26
        static let control: CGFloat = 18
        static let chip: CGFloat = 14
        static let icon: CGFloat = 13
    }

    static let classicGutter: CGFloat = 18
    static var gutter: CGFloat { isPad ? 28 : 16 }
    static var sectionSpacing: CGFloat { isPad ? 30 : 32 }
    static var gridSpacing: CGFloat { isPad ? 14 : 12 }

    // MARK: Motion — the Rewise vocabulary, with a cheaper kiosk path.

    /// Default state change: settles without overshoot.
    static func spring(_ reduced: Bool) -> Animation? {
        guard !reduced else { return nil }
        return isPad
            ? .easeOut(duration: 0.22)
            : .spring(response: 0.46, dampingFraction: 0.86)
    }

    /// Direct touch feedback: quick with a light bounce.
    static func snappy(_ reduced: Bool) -> Animation? {
        guard !reduced else { return nil }
        return isPad
            ? .easeOut(duration: 0.14)
            : .spring(response: 0.30, dampingFraction: 0.72)
    }

    /// The light-up fill spreading across a tile when a device turns on.
    static func lightUp(_ reduced: Bool) -> Animation? {
        guard !reduced else { return nil }
        return isPad
            ? .easeOut(duration: 0.26)
            : .spring(response: 0.52, dampingFraction: 0.84)
    }

    /// Cross-fade for copy and status; kept under Reduce Motion because it
    /// does not move anything.
    static let fade: Animation = .easeInOut(duration: 0.25)

    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension Color {
    /// Relative luminance used to pick legible text on a lit tile.
    var novaLuminance: Double {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return 0.2126 * Double(red) + 0.7152 * Double(green) + 0.0722 * Double(blue)
    }

    /// Foreground for content sitting on a solid fill of this color.
    var novaForeground: Color {
        novaLuminance > 0.55 ? Nova.darkInk : .white
    }
}

// MARK: - Background

struct NovaBackground: View {
    @Environment(\.orbitPalette) private var palette

    /// 0...1 — how much of the home is currently on. The glow breathes up
    /// when devices turn on and settles when the home goes quiet.
    var energy: Double = 0.35

    var body: some View {
        if #available(iOS 18.0, *), !Nova.isPad {
            meshBackground
        } else {
            layeredBackground
        }
    }

    /// iPhone: a living mesh whose control points drift toward the light
    /// when the home becomes more active. It only moves on state changes.
    @available(iOS 18.0, *)
    private var meshBackground: some View {
        let lift = Float(energy) * 0.12
        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0, 0], [0.5 + lift, 0], [1, 0],
                [0, 0.42 - lift], [0.58 - lift, 0.38 + lift], [1, 0.5],
                [0, 1], [0.45, 1], [1, 1]
            ],
            colors: [
                palette.primaryGlow.mix(with: Nova.canvas, by: 0.52 - Double(lift)),
                palette.backgroundMiddle.mix(with: Nova.canvas, by: 0.35),
                palette.secondaryGlow.mix(with: Nova.canvas, by: 0.78),
                palette.backgroundTop.mix(with: Nova.canvas, by: 0.3),
                Nova.canvas,
                palette.tertiaryGlow.mix(with: Nova.canvas, by: 0.86),
                Nova.canvas,
                palette.backgroundBottom.mix(with: Nova.canvas, by: 0.4),
                Nova.canvas
            ],
            smoothsColors: true
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// iPadOS 17 kiosk: static layered gradients, no mesh or blur passes.
    private var layeredBackground: some View {
        ZStack {
            LinearGradient(
                colors: [palette.backgroundTop, palette.backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            Nova.canvas.opacity(0.55)

            RadialGradient(
                colors: [palette.primaryGlow.opacity(0.16 + 0.16 * energy), .clear],
                center: UnitPoint(x: 0.12, y: -0.04),
                startRadius: 10,
                endRadius: Nova.isPad ? 760 : 460
            )
            RadialGradient(
                colors: [palette.secondaryGlow.opacity(0.07 + 0.08 * energy), .clear],
                center: UnitPoint(x: 1.05, y: 0.30),
                startRadius: 10,
                endRadius: Nova.isPad ? 620 : 380
            )
            RadialGradient(
                colors: [palette.tertiaryGlow.opacity(0.07), .clear],
                center: UnitPoint(x: 0.35, y: 1.08),
                startRadius: 10,
                endRadius: Nova.isPad ? 700 : 420
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Surfaces

private struct NovaClassicKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// iPhone pages that keep the original Nova look (Home, most rooms, Energy).
    var novaClassic: Bool {
        get { self[NovaClassicKey.self] }
        set { self[NovaClassicKey.self] = newValue }
    }
}

struct NovaSurfaceModifier: ViewModifier {
    @Environment(\.novaClassic) private var classic
    let radius: CGFloat
    var tint: Color? = nil
    var tintStrength: Double = 0.10
    var interactive = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        if #available(iOS 26.0, *), !Nova.isPad {
            if classic {
                content
                    .glassEffect(
                        .regular
                            .tint(tint?.opacity(tintStrength))
                            .interactive(interactive),
                        in: .rect(cornerRadius: radius)
                    )
            } else if interactive {
                // Controls are clear glass: the canvas shows through, with a
                // faint edge so they still read as buttons.
                content
                    .glassEffect(.clear.interactive(), in: .rect(cornerRadius: radius))
                    .overlay { shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5).allowsHitTesting(false) }
            } else {
                // Content sits on a quiet solid card, so glass always means "tap me".
                content
                    .background(Nova.cardFill, in: shape)
                    .overlay { shape.strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5).allowsHitTesting(false) }
            }
        } else if Nova.isPad {
            content
                .background {
                    shape
                        .fill(Nova.raised)
                        .overlay {
                            shape.fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.045),
                                        (tint ?? .clear).opacity(tintStrength),
                                        .clear
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                }
                .overlay { shape.strokeBorder(Nova.hairline, lineWidth: 1) }
        } else {
            content
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            shape.fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.06),
                                        (tint ?? .clear).opacity(tintStrength),
                                        Color.black.opacity(0.10)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), Color.white.opacity(0.03)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
                }
        }
    }
}

extension View {
    func novaSurface(
        radius: CGFloat = Nova.Radius.card,
        tint: Color? = nil,
        tintStrength: Double = 0.10,
        interactive: Bool = false
    ) -> some View {
        modifier(
            NovaSurfaceModifier(
                radius: radius,
                tint: tint,
                tintStrength: tintStrength,
                interactive: interactive
            )
        )
    }

    /// Standard padded Nova card.
    func novaCard(tint: Color? = nil, padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .novaSurface(radius: Nova.Radius.card, tint: tint)
    }
}

// MARK: - Motion modifiers

private struct NovaAppear: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var isVisible = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if Nova.isPad {
            // The iPadOS 17 kiosk skips entrance motion entirely.
            content
        } else {
            animated(content)
        }
    }

    private func animated(_ content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduced ? 0 : 16)
            .scaleEffect(isVisible || reduced || Nova.isPad ? 1 : 0.985, anchor: .top)
            .onAppear {
                guard !isVisible else { return }
                let delay = reduced ? 0 : min(Double(index), 8) * (Nova.isPad ? 0.035 : 0.055)
                let animation: Animation = reduced
                    ? Nova.fade
                    : (Nova.isPad
                        ? .easeOut(duration: 0.28).delay(delay)
                        : .spring(response: 0.55, dampingFraction: 0.86).delay(delay))
                withAnimation(animation) {
                    isVisible = true
                }
            }
    }
}

extension View {
    /// Staggered one-shot entrance for page sections (not for every live cell).
    func novaAppear(_ index: Int = 0) -> some View {
        modifier(NovaAppear(index: index))
    }

    /// Zoom navigation source (iOS 18+); a no-op on the iPadOS 17 kiosk.
    @ViewBuilder
    func novaZoomSource(id: some Hashable, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    @ViewBuilder
    func novaZoomDestination(id: some Hashable, in namespace: Namespace.ID, reduced: Bool) -> some View {
        if #available(iOS 18.0, *), !reduced {
            navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
    }
}

struct NovaPressStyle: ButtonStyle {
    var scale: CGFloat = 0.965
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? (Nova.isPad ? 0.98 : scale) : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(Nova.snappy(reduced) ?? Nova.fade, value: configuration.isPressed)
    }
}

// MARK: - Typography helpers

struct NovaEyebrow: View {
    let text: String
    var tint: Color = Nova.secondaryText

    @Environment(\.novaClassic) private var classic
    private var original: Bool { classic || Nova.isPad }

    var body: some View {
        // Sentence case on iPhone; the kiosk keeps its spaced capitals.
        Text(original ? text.uppercased() : text)
            .font(original ? .caption2.weight(.bold) : .subheadline.weight(.semibold))
            .tracking(original ? 1.4 : 0)
            .foregroundStyle(tint)
            .lineLimit(1)
    }
}

struct NovaSectionHeader<Accessory: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .tracking(-0.3)
                    .foregroundStyle(.white)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Nova.secondaryText)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)
            accessory()
        }
    }
}

extension NovaSectionHeader where Accessory == EmptyView {
    init(title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
        self.accessory = { EmptyView() }
    }
}

/// Small counter capsule, e.g. "3 on".
struct NovaCountBadge: View {
    let text: String
    var tint: Color = .orbitTeal
    @Environment(\.accessibilityReduceMotion) private var reduced

    @Environment(\.novaClassic) private var classic
    private var original: Bool { classic || Nova.isPad }

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold).monospacedDigit())
            .contentTransition(.numericText())
            .foregroundStyle(original ? tint : .white.opacity(0.9))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(original ? 0.14 : 0.24), in: Capsule())
            .animation(Nova.snappy(reduced) ?? Nova.fade, value: text)
    }
}

// MARK: - Icon glyph

/// Squircle icon well — Nova's counterpart to OG's circular icon backgrounds.
struct NovaGlyph: View {
    let symbol: String
    var tint: Color
    var size: CGFloat = 40
    var filled = false
    @Environment(\.novaClassic) private var classic

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(filled ? tint.novaForeground : tint)
            .brightness(filled || Nova.isPad || classic ? 0 : 0.14)
            .frame(width: size, height: size)
            .background(
                filled ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.opacity(0.15)),
                in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
            )
            .contentTransition(.symbolEffect(.replace))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: - Connection badge

struct NovaConnectionBadge: View {
    let phase: ConnectionPhase
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var tint: Color {
        switch phase {
        case .connected: .orbitTeal
        case .demo: .orbitPurple
        case .connecting, .reconnecting: .orbitGold
        case .unavailable: .red
        }
    }

    private var isWorking: Bool {
        phase == .connecting || phase == .reconnecting
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
                .overlay {
                    if !Nova.isPad {
                        Circle()
                            .stroke(tint.opacity(0.5), lineWidth: 5)
                            .opacity(phase == .connected ? 1 : 0)
                            .blur(radius: 2)
                    }
                }
            Text(phase.title)
                .font(.caption.weight(.semibold))
                .contentTransition(.interpolate)
            if isWorking {
                ProgressView()
                    .controlSize(.mini)
                    .tint(tint)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tint.opacity(0.19), in: Capsule())
        .fixedSize()
        .animation(Nova.snappy(reduced) ?? Nova.fade, value: phase)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Home Assistant \(phase.title)")
    }
}

/// Tapping any connection badge (Live / Connecting / Reconnecting /
/// Offline) forces an immediate fresh reconnect instead of waiting for the
/// next automatic retry.
struct ReconnectOnTap: ViewModifier {
    @EnvironmentObject private var store: HomeStore

    func body(content: Content) -> some View {
        Button {
            OrbitHaptics.tap()
            Task { await store.reconnectNow() }
        } label: {
            content.contentShape(Rectangle())
        }
        .buttonStyle(NovaPressStyle(scale: 0.94))
        .accessibilityHint("Reconnects to Home Assistant")
    }
}

extension View {
    func reconnectsOnTap() -> some View { modifier(ReconnectOnTap()) }
}

// MARK: - Round icon button

struct NovaIconButton: View {
    let symbol: String
    var tint: Color = .white
    let label: String
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            OrbitHaptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: taps)
                .frame(width: 42, height: 42)
                .contentShape(Circle())
        }
        .buttonStyle(NovaPressStyle(scale: 0.9))
        .novaSurface(radius: 21, interactive: true)
        .accessibilityLabel(label)
    }
}

// MARK: - Device tile

/// Nova's signature control. When a device turns on, its color spreads out
/// from the icon and fills the tile; when it turns off, the light recedes.
struct NovaTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var taps = 0

    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    let isActive: Bool
    var isAvailable = true
    var opensDetail = false
    var isWide = false
    var detailValue: String? = nil
    var progress: Double? = nil
    var iconAction: (() -> Void)? = nil
    let action: () -> Void

    private var isLit: Bool { isActive && isAvailable }
    private var foreground: Color { isLit ? tint.novaForeground : .white }
    private var minHeight: CGFloat { Nova.isPad ? 150 : 104 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button {
                taps += 1
                OrbitHaptics.tap()
                action()
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        icon
                            .opacity(iconAction == nil ? 1 : 0)
                        Spacer(minLength: 6)
                        if !isAvailable {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.red)
                        } else if opensDetail {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(foreground.opacity(0.55))
                        }
                    }

                    Spacer(minLength: Nova.isPad ? 16 : 8)

                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title)
                                .font(isWide ? .headline : .subheadline.weight(.semibold))
                                .foregroundStyle(foreground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)

                            Text(subtitle)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(isLit ? foreground.opacity(0.78) : Nova.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .contentTransition(.numericText())
                        }
                        if isWide, let detailValue {
                            Spacer(minLength: 4)
                            Text(detailValue)
                                .font(Nova.display(38, weight: .light))
                                .monospacedDigit()
                                .foregroundStyle(foreground)
                                .contentTransition(reduced ? .identity : .numericText())
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }

                    if let progress {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(foreground.opacity(0.18))
                                Capsule()
                                    .fill(isLit ? foreground : tint)
                                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
                            }
                        }
                        .frame(height: 5)
                        .padding(.top, 10)
                        .accessibilityHidden(true)
                    }
                }
                .padding(Nova.isPad ? 16 : 13)
                .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
                .background { lightFill }
                .novaSurface(radius: Nova.Radius.tile, interactive: true)
                .overlay {
                    if !isAvailable {
                        RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous)
                            .strokeBorder(
                                Color.red.opacity(0.45),
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                            )
                    }
                }
                .shadow(
                    color: isLit && !Nova.isPad ? tint.opacity(0.32) : .clear,
                    radius: 18,
                    y: 8
                )
                .contentShape(RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous))
            }
            .buttonStyle(NovaPressStyle())
            .accessibilityLabel("\(title), \(subtitle)")
            .accessibilityHint(opensDetail ? "Opens controls" : "Toggles")

            if let iconAction {
                Button {
                    taps += 1
                    OrbitHaptics.tap()
                    iconAction()
                } label: {
                    icon
                }
                .buttonStyle(NovaPressStyle(scale: 0.88))
                .padding(Nova.isPad ? 16 : 13)
                .accessibilityLabel("Toggle \(title)")
            }
        }
        .opacity(isAvailable ? 1 : 0.72)
        .animation(Nova.lightUp(reduced) ?? Nova.fade, value: isLit)
        .animation(Nova.fade, value: subtitle)
        .animation(Nova.spring(reduced) ?? Nova.fade, value: progress)
    }

    private var icon: some View {
        Image(systemName: isAvailable ? symbol : "wifi.slash")
            .font(.system(size: Nova.isPad ? 18 : 16, weight: .semibold))
            .foregroundStyle(isLit ? tint : (isAvailable ? tint : Color.red))
            .frame(width: Nova.isPad ? 42 : 36, height: Nova.isPad ? 42 : 36)
            .background(
                isLit ? AnyShapeStyle(Color.white.opacity(0.92)) : AnyShapeStyle(tint.opacity(0.15)),
                in: RoundedRectangle(cornerRadius: 13, style: .continuous)
            )
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, options: .speed(1.25), value: taps)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// The tint fill is revealed by a circle growing out of the icon corner.
    private var lightFill: some View {
        let shape = RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous)
        return ZStack {
            tint
            LinearGradient(
                colors: [Color.white.opacity(0.26), .clear, Color.black.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .mask(alignment: .topLeading) {
            Circle()
                .frame(width: 44, height: 44)
                .scaleEffect(isLit ? 30 : 0.001)
                .offset(x: Nova.isPad ? 15 : 9, y: Nova.isPad ? 15 : 9)
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

/// Glass tile for the iPhone's Laundry Room: a wide device is one row, and "on"
/// is brighter glass. Every other page uses `NovaTile`.
struct NovaGlassTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var taps = 0

    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    let isActive: Bool
    var isAvailable = true
    var opensDetail = false
    var isWide = false
    var detailValue: String? = nil
    var progress: Double? = nil
    var iconAction: (() -> Void)? = nil
    let action: () -> Void

    private var isLit: Bool { isActive && isAvailable }
    /// "On" is the same brighter glass for every device and only the
    /// icon carries its color, so a busy home stays calm.
    private var foreground: Color { .white }
    private var minHeight: CGFloat { 104 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button {
                taps += 1
                OrbitHaptics.tap()
                action()
            } label: {
                tileContent
                .padding(padding)
                .frame(maxWidth: .infinity, minHeight: isRow ? 72 : minHeight, alignment: .leading)
                .background { lightFill }
                .novaSurface(radius: Nova.Radius.tile, interactive: true)
                .overlay {
                    if !isAvailable {
                        RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous)
                            .strokeBorder(
                                Color.red.opacity(0.45),
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                            )
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous))
            }
            .buttonStyle(NovaPressStyle())
            .accessibilityLabel("\(title), \(subtitle)")
            .accessibilityHint(opensDetail ? "Opens controls" : "Toggles")

            if let iconAction {
                Button {
                    taps += 1
                    OrbitHaptics.tap()
                    iconAction()
                } label: {
                    icon
                }
                .buttonStyle(NovaPressStyle(scale: 0.88))
                .padding(padding)
                .accessibilityLabel("Toggle \(title)")
            }
        }
        .opacity(isAvailable ? 1 : 0.72)
        .animation(Nova.lightUp(reduced) ?? Nova.fade, value: isLit)
        .animation(Nova.fade, value: subtitle)
        .animation(Nova.spring(reduced) ?? Nova.fade, value: progress)
    }

    /// A wide device is one row, icon, name and state, then its value.
    private var isRow: Bool { isWide }
    private var padding: CGFloat { 12 }

    /// The value already says it, so the caption doesn't repeat it.
    private var caption: String {
        guard isRow, let detailValue else { return subtitle }
        return subtitle.replacingOccurrences(of: " · \(detailValue)", with: "")
    }

    @ViewBuilder
    private var tileContent: some View {
        if isRow {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    icon.opacity(iconAction == nil ? 1 : 0)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(foreground)
                            .lineLimit(2)
                        Text(caption)
                            .font(.subheadline)
                            .foregroundStyle(isLit ? foreground.opacity(0.85) : Nova.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .contentTransition(.numericText())
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let detailValue {
                        Text(detailValue)
                            .font(.title2.weight(.medium))
                            .fontDesign(.rounded)
                            .monospacedDigit()
                            .foregroundStyle(foreground)
                            .contentTransition(reduced ? .identity : .numericText())
                            .lineLimit(1)
                    }
                    trailingMark
                }
                progressBar
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    icon
                        .opacity(iconAction == nil ? 1 : 0)
                    Spacer(minLength: 6)
                    trailingMark
                }

                    Spacer(minLength: 8)

                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title)
                                .font(isWide ? .headline : .subheadline.weight(.semibold))
                                .foregroundStyle(foreground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)

                            Text(subtitle)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(isLit ? foreground.opacity(0.78) : Nova.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .contentTransition(.numericText())
                        }
                        if isWide, let detailValue {
                            Spacer(minLength: 4)
                            Text(detailValue)
                                .font(Nova.display(38, weight: .light))
                                .monospacedDigit()
                                .foregroundStyle(foreground)
                                .contentTransition(reduced ? .identity : .numericText())
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }

                    progressBar
                }
        }
    }

    @ViewBuilder
    private var trailingMark: some View {
        if !isAvailable {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.red)
        } else if opensDetail {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(foreground.opacity(0.55))
        }
    }

    @ViewBuilder
    private var progressBar: some View {
        if let progress {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(foreground.opacity(0.18))
                    Capsule()
                        .fill(tint)
                        .frame(width: proxy.size.width * min(max(progress, 0), 1))
                }
            }
            .frame(height: 5)
            .padding(.top, 10)
            .accessibilityHidden(true)
        }
    }

    private var icon: some View {
        Image(systemName: isAvailable ? symbol : "wifi.slash")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(isLit ? tint.novaForeground : (isAvailable ? tint : Color.red))
            .frame(width: 36, height: 36)
            .background(
                isLit
                    ? AnyShapeStyle(tint)
                    : AnyShapeStyle(tint.opacity(0.15)),
                in: RoundedRectangle(cornerRadius: 13, style: .continuous)
            )
            .brightness(isLit ? 0 : 0.14)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, options: .speed(1.25), value: taps)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// The tint fill is revealed by a circle growing out of the icon corner.
    private var lightFill: some View {
        let shape = RoundedRectangle(cornerRadius: Nova.Radius.tile, style: .continuous)
        return ZStack {
            Color.white.opacity(0.24)
        }
        .mask(alignment: .topLeading) {
            Circle()
                .frame(width: 44, height: 44)
                .scaleEffect(isLit ? 30 : 0.001)
                .offset(x: 9, y: 9)
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

// MARK: - Toast

struct NovaToast: View {
    let message: String
    let isError: Bool

    private var tint: Color { isError ? .red : .orbitTeal }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: message)
            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .novaSurface(radius: 24, tint: tint, tintStrength: 0.16)
        .shadow(color: .black.opacity(0.28), radius: 20, y: 10)
        .accessibilityElement(children: .combine)
    }

    static var transition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .top)
                .combined(with: .opacity)
                .combined(with: .scale(scale: 0.9, anchor: .top)),
            removal: .opacity.combined(with: .scale(scale: 0.94, anchor: .top))
        )
    }
}

// MARK: - Metric

/// A compact reading: value over label, with a tinted glyph.
struct NovaMetric: View {
    let symbol: String
    let value: String
    let label: String
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(Nova.display(20))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(reduced ? .identity : .numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Nova.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.05),
            in: RoundedRectangle(cornerRadius: Nova.Radius.control, style: .continuous)
        )
        .animation(Nova.spring(reduced) ?? Nova.fade, value: value)
        .accessibilityElement(children: .combine)
    }
}

private struct OrbitInset: ViewModifier {
    @Environment(\.orbitDesign) private var design
    let radius: CGFloat
    let padding: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        if design == .nova, !Nova.isPad {
            content.padding(.vertical, 4)
        } else {
            content
                .padding(padding)
                .background(Color.white.opacity(opacity), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

extension View {
    /// A box inside a card. Nova on iPhone groups with space instead.
    func orbitInset(radius: CGFloat, padding: CGFloat, opacity: Double) -> some View {
        modifier(OrbitInset(radius: radius, padding: padding, opacity: opacity))
    }

    /// A toolbar's own glass is enough on iPhone; adding a glass button style
    /// there stacks one glass on another. OG and the kiosk keep theirs.
    func orbitToolbarButtonStyle(original: Bool = false) -> some View {
        modifier(OrbitToolbarButton(original: original))
    }

    /// Clear glass capsule for a full-width action.
    func novaCapsule(prominent: Bool = false) -> some View {
        frame(maxWidth: .infinity, minHeight: 56)
            .modifier(NovaCapsule(prominent: prominent))
            .contentShape(Capsule())
    }
}

private struct OrbitToolbarButton: ViewModifier {
    let original: Bool
    @Environment(\.orbitDesign) private var design

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), design == .nova, !Nova.isPad, !original {
            content.tint(.white)
        } else {
            content.orbitGlassButtonStyle()
        }
    }
}

/// One button for both looks: the white fill, with its own copy of the label, fades over
/// the glass. Switching between two views would rebuild the button and cut its animations.
private struct NovaCapsule: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .novaSurface(radius: 28, interactive: true)
            .overlay {
                content
                    .foregroundStyle(Nova.darkInk)
                    .background(Color.white, in: Capsule())
                    .opacity(prominent ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .animation(Nova.fade, value: prominent)
    }
}

// MARK: - Bento layout

private struct NovaSpanKey: LayoutValueKey {
    static let defaultValue = 1
}

extension View {
    /// How many bento columns a tile occupies.
    func novaSpan(_ span: Int) -> some View {
        layoutValue(key: NovaSpanKey.self, value: span)
    }
}

/// Packs tiles into rows of `columns` units, keeping their order except where a
/// later small tile can fill a gap; any remaining gap is closed by stretching
/// the row's last tile, so the grid never leaves holes.
struct NovaBentoLayout: Layout {
    var minimumColumnWidth: CGFloat
    var maximumColumns: Int
    var spacing: CGFloat

    private func columns(for width: CGFloat) -> Int {
        let fitted = Int((width + spacing) / (minimumColumnWidth + spacing))
        return min(max(fitted, 2), maximumColumns)
    }

    private struct Placement {
        var index: Int
        var column: Int
        var span: Int
    }

    private func rows(_ subviews: Subviews, columns: Int) -> [[Placement]] {
        var remaining = Array(subviews.indices)
        var rows: [[Placement]] = []
        while !remaining.isEmpty {
            var row: [Placement] = []
            var used = 0
            var cursor = 0
            // Fill the row in order, pulling a later tile forward only when the
            // next one would leave a hole (e.g. a single tile before a wide one).
            while used < columns, cursor < remaining.count {
                let index = remaining[cursor]
                let span = min(max(subviews[index][NovaSpanKey.self], 1), columns)
                if used + span <= columns {
                    row.append(Placement(index: index, column: used, span: span))
                    used += span
                    remaining.remove(at: cursor)
                } else if row.isEmpty {
                    break
                } else {
                    cursor += 1
                }
            }
            if row.isEmpty, let index = remaining.first {
                row.append(Placement(index: index, column: 0, span: columns))
                remaining.removeFirst()
                used = columns
            }
            row[row.count - 1].span += columns - used
            rows.append(row)
        }
        return rows
    }

    private func width(span: Int, unit: CGFloat) -> CGFloat {
        unit * CGFloat(span) + spacing * CGFloat(span - 1)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let totalWidth = proposal.width ?? 390
        let count = columns(for: totalWidth)
        let unit = (totalWidth - spacing * CGFloat(count - 1)) / CGFloat(count)
        var height: CGFloat = 0
        for (rowIndex, row) in rows(subviews, columns: count).enumerated() {
            let rowHeight = row.map {
                subviews[$0.index].sizeThatFits(ProposedViewSize(width: width(span: $0.span, unit: unit), height: nil)).height
            }.max() ?? 0
            height += rowHeight + (rowIndex > 0 ? spacing : 0)
        }
        return CGSize(width: totalWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = columns(for: bounds.width)
        let unit = (bounds.width - spacing * CGFloat(count - 1)) / CGFloat(count)
        var y = bounds.minY
        for row in rows(subviews, columns: count) {
            let rowHeight = row.map {
                subviews[$0.index].sizeThatFits(ProposedViewSize(width: width(span: $0.span, unit: unit), height: nil)).height
            }.max() ?? 0
            for placement in row {
                let x = bounds.minX + CGFloat(placement.column) * (unit + spacing)
                subviews[placement.index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: width(span: placement.span, unit: unit), height: rowHeight)
                )
            }
            y += rowHeight + spacing
        }
    }
}
