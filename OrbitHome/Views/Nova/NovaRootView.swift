import SwiftUI
import UIKit

struct NovaRootView: View {
    @EnvironmentObject private var store: HomeStore
    @State private var selectedTab: AppTab = .initial
    @State private var homeIsScrolling = false

    var body: some View {
        if Nova.isPad {
            NovaKioskView()
        } else {
            phone
        }
    }

    // MARK: iPhone — native tab bar keeps real Liquid Glass on iOS 26+.

    @ViewBuilder
    private var phone: some View {
        if #available(iOS 26.0, *) {
            // Only Home tucks the tab bar away, and only while it is being
            // scrolled; it returns as soon as scrolling stops.
            phoneTabs
                .tabBarMinimizeBehavior(selectedTab == .home && homeIsScrolling ? .onScrollDown : .never)
        } else {
            phoneTabs
        }
    }

    @ViewBuilder
    private var phoneTabs: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: $selectedTab) {
                Tab("Home", systemImage: "house.fill", value: .home) { NovaHomeView(isScrolling: $homeIsScrolling) }
                Tab("Rooms", systemImage: "square.grid.2x2.fill", value: .rooms) { NovaRoomsView() }
                Tab("Scenes", systemImage: "sparkles", value: .scenes) { NovaScenesView() }
                Tab("Settings", systemImage: "gearshape.fill", value: .settings) { NovaSettingsView() }
            }
            .tint(store.selectedTheme.palette.accent)
        } else {
            TabView(selection: $selectedTab) {
                NovaHomeView(isScrolling: $homeIsScrolling)
                    .tag(AppTab.home)
                    .tabItem { Label("Home", systemImage: "house.fill") }
                NovaRoomsView()
                    .tag(AppTab.rooms)
                    .tabItem { Label("Rooms", systemImage: "square.grid.2x2.fill") }
                NovaScenesView()
                    .tag(AppTab.scenes)
                    .tabItem { Label("Scenes", systemImage: "sparkles") }
                NovaSettingsView()
                    .tag(AppTab.settings)
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }
            }
            .tint(store.selectedTheme.palette.accent)
        }
    }
}

// MARK: - Startup

struct NovaStartupView: View {
    @Environment(\.orbitPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var drawn = false

    var body: some View {
        ZStack {
            NovaBackground(energy: 0.6)

            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .trim(from: 0, to: drawn ? 1 : 0)
                        .stroke(palette.accent.opacity(0.7), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 112, height: 112)
                        .rotationEffect(.degrees(-90))
                    Circle()
                        .trim(from: 0, to: drawn ? 1 : 0)
                        .stroke(palette.secondaryGlow.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .frame(width: 140, height: 140)
                        .rotationEffect(.degrees(90))
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [palette.accent, palette.secondaryGlow],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 72, height: 72)
                        .overlay {
                            Image(systemName: "house.fill")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .scaleEffect(drawn || reduced ? 1 : 0.7)
                        .shadow(color: palette.accent.opacity(0.4), radius: 22, y: 8)
                }

                VStack(spacing: 6) {
                    Text("Orbit Home")
                        .font(.title2.weight(.bold))
                        .tracking(-0.4)
                        .foregroundStyle(.white)
                    Text("Loading your home…")
                        .font(.subheadline)
                        .foregroundStyle(Nova.secondaryText)
                }
                .opacity(drawn || reduced ? 1 : 0)
            }
        }
        .onAppear {
            guard !drawn else { return }
            withAnimation(reduced ? nil : .spring(response: 0.9, dampingFraction: 0.8)) {
                drawn = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Orbit Home is loading")
    }
}
