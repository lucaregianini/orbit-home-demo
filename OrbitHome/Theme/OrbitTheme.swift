import SwiftUI
import UIKit

extension Color {
    static let orbitTeal = Color(red: 0.25, green: 0.67, blue: 0.66)
    static let orbitGold = Color(red: 0.93, green: 0.68, blue: 0.30)
    static let orbitPurple = Color(red: 0.72, green: 0.43, blue: 0.69)
    static let orbitIndigo = Color(red: 0.34, green: 0.38, blue: 0.83)
    static let orbitMidnight = Color(red: 0.035, green: 0.043, blue: 0.075)
    static let orbitSurface = Color.white.opacity(0.075)
}

enum OrbitSpacing {
    static let page: CGFloat = 20
    static let section: CGFloat = 26
    static let card: CGFloat = 18
    static let tight: CGFloat = 10
}

/// A single motion vocabulary for Orbit Home. Keeping motion here prevents
/// independently tuned animations from accumulating across the app and makes
/// the older iPad kiosk path deliberately cheaper than the iPhone experience.
enum OrbitMotion {
    static func quick(reduceMotion: Bool, isPad: Bool = false) -> Animation? {
        guard !reduceMotion else { return nil }
        return .easeOut(duration: isPad ? 0.11 : 0.16)
    }

    static func standard(reduceMotion: Bool, isPad: Bool = false) -> Animation? {
        guard !reduceMotion else { return nil }
        return .easeInOut(duration: isPad ? 0.16 : 0.26)
    }

    static func feedback(reduceMotion: Bool, isPad: Bool = false) -> Animation? {
        guard !reduceMotion else { return nil }
        if isPad {
            return .easeOut(duration: 0.14)
        }
        return .spring(response: 0.30, dampingFraction: 0.76, blendDuration: 0.08)
    }

    static func entrance(reduceMotion: Bool, delay: Double = 0) -> Animation? {
        guard !reduceMotion else { return nil }
        return .spring(response: 0.48, dampingFraction: 0.88, blendDuration: 0.10)
            .delay(delay)
    }

    static func toast(reduceMotion: Bool, isPad: Bool = false) -> Animation? {
        guard !reduceMotion else { return nil }
        if isPad {
            return .easeOut(duration: 0.16)
        }
        return .spring(response: 0.38, dampingFraction: 0.82, blendDuration: 0.08)
    }
}

private struct OrbitEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    let enabled: Bool
    let delay: Double
    let distance: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(enabled && !hasAppeared ? 0 : 1)
            .offset(y: enabled && !hasAppeared ? distance : 0)
            .onAppear {
                guard enabled, !hasAppeared else { return }
                guard !reduceMotion else {
                    hasAppeared = true
                    return
                }
                withAnimation(OrbitMotion.entrance(reduceMotion: false, delay: delay)) {
                    hasAppeared = true
                }
            }
    }
}

struct AmbientBackground: View {
    @Environment(\.orbitDesign) private var design

    var body: some View {
        if design == .nova {
            NovaBackground()
        } else {
            OGAmbientBackground()
        }
    }
}

private struct OGAmbientBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.orbitPalette) private var palette
    @State private var isFloating = false
    @State private var orbitRotation = 0.0

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [
                        palette.backgroundTop,
                        palette.backgroundMiddle,
                        palette.backgroundBottom
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if isPad {
                    // Static radial gradients preserve Orbit's depth without the
                    // continuously animated, offscreen blur passes that stall
                    // older kiosk iPads.
                    RadialGradient(
                        colors: [palette.primaryGlow.opacity(0.18), .clear],
                        center: UnitPoint(x: 0.82, y: 0.08),
                        startRadius: 8,
                        endRadius: 390
                    )
                    RadialGradient(
                        colors: [palette.secondaryGlow.opacity(0.19), .clear],
                        center: UnitPoint(x: 0.18, y: 0.82),
                        startRadius: 8,
                        endRadius: 430
                    )

                    Ellipse()
                        .stroke(palette.primaryGlow.opacity(0.10), lineWidth: 1)
                        .frame(width: 620, height: 260)
                        .rotationEffect(.degrees(12))
                        .offset(x: 120, y: -235)
                } else {
                    Circle()
                        .fill(palette.primaryGlow.opacity(0.30))
                        .frame(width: 330, height: 330)
                        .blur(radius: 85)
                        .offset(x: isFloating ? 145 : 75, y: isFloating ? -260 : -190)

                    Circle()
                        .fill(palette.secondaryGlow.opacity(0.22))
                        .frame(width: 300, height: 300)
                        .blur(radius: 90)
                        .offset(x: isFloating ? -150 : -95, y: isFloating ? 285 : 210)

                    Circle()
                        .fill(palette.tertiaryGlow.opacity(0.16))
                        .frame(width: 250, height: 250)
                        .blur(radius: 75)
                        .offset(x: isFloating ? 110 : 155, y: isFloating ? 150 : 95)

                    ZStack {
                        Ellipse()
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.02), palette.primaryGlow.opacity(0.16), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                lineWidth: 1
                            )
                            .frame(width: 520, height: 230)

                        Ellipse()
                            .stroke(palette.secondaryGlow.opacity(0.07), lineWidth: 1)
                            .frame(width: 410, height: 180)
                            .rotationEffect(.degrees(23))

                        Circle()
                            .fill(Color.white.opacity(0.65))
                            .frame(width: 4, height: 4)
                            .shadow(color: palette.secondaryGlow.opacity(0.8), radius: 7)
                            .offset(x: 202)
                    }
                    .rotationEffect(.degrees(orbitRotation))
                    .offset(x: 75, y: -205)
                    .blendMode(.screen)
                }

                ForEach(0..<7, id: \.self) { index in
                    Circle()
                        .fill(Color.white.opacity(index.isMultiple(of: 2) ? 0.20 : 0.10))
                        .frame(width: index.isMultiple(of: 3) ? 2.5 : 1.5)
                        .offset(
                            x: CGFloat((index * 73) % 320) - 160,
                            y: CGFloat((index * 119) % 610) - 305
                        )
                }
            }
            // Decorative artwork must never participate in the app's layout size.
            // The largest orbit is 520 pt wide, while an iPhone 15 is 393 pt wide.
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            guard !isPad, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 10).repeatForever(autoreverses: true)) {
                isFloating = true
            }
            withAnimation(.linear(duration: 44).repeatForever(autoreverses: false)) {
                orbitRotation = 360
            }
        }
    }
}

private struct OrbitGlassModifier: ViewModifier {
    @Environment(\.orbitDesign) private var design
    let cornerRadius: CGFloat
    let tint: Color
    let interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        if design == .nova {
            // Nova re-skins every existing card and sheet through this one
            // modifier, so deep screens match the redesign without forks.
            content.novaSurface(
                radius: cornerRadius + 2,
                tint: tint == .white ? nil : tint,
                tintStrength: interactive ? 0.12 : 0.09,
                interactive: interactive
            )
        } else if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom != .pad {
            content
                .glassEffect(
                    .regular
                        .tint(tint.opacity(0.15))
                        .interactive(interactive),
                    in: .rect(cornerRadius: cornerRadius)
                )
        } else if UIDevice.current.userInterfaceIdiom == .pad {
            // Opaque layered color is dramatically cheaper than sampling a
            // live material behind every tile on iPadOS 17 hardware.
            content
                .background {
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.15, green: 0.17, blue: 0.23).opacity(0.97),
                                tint.opacity(interactive ? 0.16 : 0.11),
                                Color(red: 0.075, green: 0.085, blue: 0.19).opacity(0.98)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
                .overlay {
                    shape.stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.22), tint.opacity(0.18), Color.white.opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
                }
                .shadow(color: Color.black.opacity(0.20), radius: 10, y: 5)
        } else {
            content
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            shape.fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(interactive ? 0.105 : 0.085),
                                        tint.opacity(interactive ? 0.13 : 0.09),
                                        Color.black.opacity(0.08)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                }
                .overlay {
                    shape.stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.28),
                                tint.opacity(0.18),
                                Color.white.opacity(0.035)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
                }
                .shadow(color: tint.opacity(interactive ? 0.13 : 0.08), radius: 22, y: 10)
                .shadow(color: Color.black.opacity(0.22), radius: 18, y: 9)
        }
    }
}

extension View {
    func orbitGlass(
        cornerRadius: CGFloat = 26,
        tint: Color = .white,
        interactive: Bool = false
    ) -> some View {
        modifier(OrbitGlassModifier(cornerRadius: cornerRadius, tint: tint, interactive: interactive))
    }

    /// A one-shot entrance intended for a handful of major sections, never for
    /// every live-updating entity or every cell in a scrolling grid.
    func orbitEntrance(
        enabled: Bool = true,
        delay: Double = 0,
        distance: CGFloat = 10
    ) -> some View {
        modifier(OrbitEntranceModifier(enabled: enabled, delay: delay, distance: distance))
    }
}

struct OrbitPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad

        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? (isPad ? 0.985 : 0.972) : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(
                OrbitMotion.feedback(reduceMotion: reduceMotion, isPad: isPad),
                value: configuration.isPressed
            )
    }
}

/// iPadOS 17 counterpart to the iPhone button style.
struct OrbitGlassButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)

        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .foregroundStyle(.white)
            .background {
                shape.fill(Color(red: 0.14, green: 0.16, blue: 0.22).opacity(0.98))
            }
            .overlay {
                shape
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.24), Color.orbitIndigo.opacity(0.16), Color.white.opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
            .animation(
                OrbitMotion.quick(
                    reduceMotion: reduceMotion,
                    isPad: UIDevice.current.userInterfaceIdiom == .pad
                ),
                value: configuration.isPressed
            )
    }
}

enum OrbitSymbols {
    /// `robotic.vacuum.fill` is unavailable on the kiosk's iPadOS 17 runtime.
    /// Keep the newer glyph everywhere else and use a supported top-view glyph
    /// only on iPad.
    static var vacuum: String {
        UIDevice.current.userInterfaceIdiom == .pad
            ? "fanblades.fill"
            : "robotic.vacuum.fill"
    }
}

extension View {
    /// Preserves native iOS 26 Liquid Glass on iPhone and uses the material
    /// counterpart only on the iPad kiosk compatibility path.
    @ViewBuilder
    func orbitGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom != .pad {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else if prominent {
            self.buttonStyle(.borderedProminent)
        } else {
            self.buttonStyle(OrbitGlassButtonStyle())
        }
    }
}

enum OrbitHaptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
