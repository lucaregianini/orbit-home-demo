import SwiftUI

// A few constants copied from OrbitHome/Theme/OrbitTheme.swift (which is iOS-only).
extension Color {
    static let orbitTeal = Color(red: 0.25, green: 0.67, blue: 0.66)
    static let orbitGold = Color(red: 0.93, green: 0.68, blue: 0.30)
    static let orbitPurple = Color(red: 0.72, green: 0.43, blue: 0.69)
    static let orbitIndigo = Color(red: 0.34, green: 0.38, blue: 0.83)
    static let orbitMidnight = Color(red: 0.035, green: 0.043, blue: 0.075)
}

struct OrbitPanelBackground: View {
    var body: some View {
        ZStack {
            Color.orbitMidnight.opacity(0.9)
            RadialGradient(colors: [Color.orbitIndigo.opacity(0.28), .clear], center: .topLeading, startRadius: 0, endRadius: 320)
            RadialGradient(colors: [Color.orbitTeal.opacity(0.18), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 300)
        }
        .ignoresSafeArea()
    }
}

/// Compact rounded "card" surface used by tiles and rows.
struct OrbitCard: ViewModifier {
    var tint: Color? = nil
    var cornerRadius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill((tint ?? .white).opacity(tint == nil ? 0.06 : 0.16))
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder((tint ?? .white).opacity(tint == nil ? 0.08 : 0.35), lineWidth: 0.8)
            }
    }
}

extension View {
    func orbitCard(tint: Color? = nil, cornerRadius: CGFloat = 14) -> some View {
        modifier(OrbitCard(tint: tint, cornerRadius: cornerRadius))
    }
}

/// Subtle press feedback for custom tiles.
struct OrbitPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct OrbitMark: View {
    var size: CGFloat = 26

    var body: some View {
        ZStack {
            Circle().stroke(Color.orbitTeal.opacity(0.4), lineWidth: 1.6)
            Circle().stroke(Color.orbitGold.opacity(0.75), lineWidth: 1.6).padding(size * 0.17)
            Circle().fill(Color.orbitTeal).frame(width: size * 0.22).offset(x: size * 0.36, y: -size * 0.16)
            Circle().fill(.white).frame(width: size * 0.15)
        }
        .frame(width: size, height: size)
    }
}
