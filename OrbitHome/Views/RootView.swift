import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedTab: AppTab = .initial

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        ZStack(alignment: .top) {
            if store.startupIsReady {
                if store.designMode == .nova {
                    NovaRootView()
                        .transition(.opacity)
                } else if isPad {
                    kioskLayout
                        .transition(.opacity)
                } else {
                    phoneLayout
                        .transition(.opacity)
                }
            } else if store.designMode == .nova {
                NovaStartupView()
                    .transition(.opacity)
            } else {
                OrbitStartupView()
                    .transition(.opacity)
            }

            if store.startupIsReady, let message = store.commandMessage {
                CommandToast(message: message, isError: store.commandMessageIsError)
                    .padding(.horizontal, isPad ? 24 : 20)
                    .padding(.top, isPad ? 10 : 7)
                    .zIndex(10)
            }
        }
        .animation(
            isPad ? nil : OrbitMotion.standard(reduceMotion: reduceMotion),
            value: store.startupIsReady
        )
        .animation(
            reduceMotion ? nil : .easeInOut(duration: isPad ? 0.2 : 0.35),
            value: store.designMode
        )
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onAppear {
            if isPad { UIApplication.shared.isIdleTimerDisabled = true }
        }
        .onDisappear {
            if isPad { UIApplication.shared.isIdleTimerDisabled = false }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if isPad { UIApplication.shared.isIdleTimerDisabled = newPhase == .active }
            guard newPhase == .active, store.startupIsReady else { return }
            Task { await store.resumeLiveUpdates() }
        }
        .fullScreenCover(
            item: Binding(
                get: { store.lockedProfile },
                set: { value in
                    if value == nil { store.cancelProfileUnlock() }
                }
            )
        ) { profile in
            ProfileUnlockView(profile: profile)
                .environmentObject(store)
                .environment(\.orbitPalette, store.selectedTheme.palette)
                .environment(\.orbitDesign, store.designMode)
                .interactiveDismissDisabled()
        }
    }

    private var kioskLayout: some View {
        HStack(spacing: 0) {
            KioskNavigationRail(selection: $selectedTab)
                .frame(width: 96)
                .zIndex(2)

            selectedContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .background(Color.orbitMidnight)
    }

    @ViewBuilder
    private var phoneLayout: some View {
        if #available(iOS 18.0, *) {
            modernPhoneTabLayout
        } else {
            legacyPhoneTabLayout
        }
    }

    @available(iOS 18.0, *)
    private var modernPhoneTabLayout: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                HomeDashboardView()
            }

            Tab("Rooms", systemImage: "square.grid.2x2.fill", value: .rooms) {
                RoomsView()
            }

            Tab("Scenes", systemImage: "sparkles", value: .scenes) {
                AutomationsView()
            }

            Tab("Settings", systemImage: "gearshape.fill", value: .settings) {
                SettingsView()
            }
        }
        .tint(store.selectedTheme.palette.accent)
    }

    private var legacyPhoneTabLayout: some View {
        TabView(selection: $selectedTab) {
            HomeDashboardView()
                .tag(AppTab.home)
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.symbol) }

            RoomsView()
                .tag(AppTab.rooms)
                .tabItem { Label(AppTab.rooms.title, systemImage: AppTab.rooms.symbol) }

            AutomationsView()
                .tag(AppTab.scenes)
                .tabItem { Label(AppTab.scenes.title, systemImage: AppTab.scenes.symbol) }

            SettingsView()
                .tag(AppTab.settings)
                .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.symbol) }
        }
        .tint(store.selectedTheme.palette.accent)
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .home:
            HomeDashboardView()
        case .rooms:
            RoomsView()
        case .scenes:
            AutomationsView()
        case .settings:
            SettingsView()
        }
    }
}

private struct OrbitStartupView: View {
    @Environment(\.orbitPalette) private var palette

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        ZStack {
            AmbientBackground()

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [palette.accent, palette.secondaryGlow],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Circle()
                        .stroke(Color.white.opacity(0.34), lineWidth: 1)
                    Image(systemName: "house.fill")
                        .font(.system(size: 31, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 70, height: 70)
                .shadow(color: palette.accent.opacity(0.34), radius: 18, y: 7)

                VStack(spacing: 6) {
                    Text("ORBIT HOME")
                        .font(.headline.weight(.black))
                        .tracking(2.2)
                    Text("Loading your home…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ProgressView()
                    .tint(palette.accent)
                    .controlSize(.small)
            }
            .orbitEntrance(enabled: !isPad, distance: 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Orbit Home is loading")
    }
}

private struct KioskNavigationRail: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.orbitPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: AppTab
    @Namespace private var selectedTabHighlight

    var body: some View {
        VStack(spacing: 7) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [palette.accent, palette.secondaryGlow],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Circle()
                        .stroke(Color.white.opacity(0.34), lineWidth: 1)
                    Image(systemName: "house.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)
                .shadow(color: palette.accent.opacity(0.34), radius: 12, y: 5)

                Text("ORBIT")
                    .font(.system(size: 8.5, weight: .black))
                    .tracking(1.15)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 14)

            ForEach(AppTab.allCases) { tab in
                Button {
                    guard selection != tab else { return }
                    OrbitHaptics.selection()
                    withAnimation(
                        OrbitMotion.standard(reduceMotion: reduceMotion, isPad: true)
                    ) {
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 7) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .frame(height: 20)
                        Text(tab.title)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(selection == tab ? Color.white : Color.white.opacity(0.52))
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background {
                        if selection == tab {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color(red: 0.18, green: 0.19, blue: 0.26).opacity(0.98))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(palette.accent.opacity(0.15))
                                }
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                                }
                                .matchedGeometryEffect(
                                    id: "kiosk-selected-tab",
                                    in: selectedTabHighlight
                                )
                        }
                    }
                }
                .buttonStyle(OrbitPressStyle())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }

            Spacer(minLength: 14)

            VStack(spacing: 12) {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    VStack(spacing: 2) {
                        Text(context.date.formatted(.dateTime.hour().minute()))
                            .font(.headline.monospacedDigit())
                        Text(context.date.formatted(.dateTime.weekday(.abbreviated).day()))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(connectionTint)
                        .frame(width: 7, height: 7)
                        .shadow(color: connectionTint.opacity(0.65), radius: 5)
                    Text(store.connectionPhase.title)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)
                .reconnectsOnTap()
            }
            .padding(.vertical, 10)
        }
        .padding(.horizontal, 9)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .frame(maxHeight: .infinity)
        .background {
            ZStack {
                Rectangle().fill(Color(red: 0.095, green: 0.105, blue: 0.145).opacity(0.99))
                LinearGradient(
                    colors: [Color.white.opacity(0.055), palette.accent.opacity(0.075), Color.black.opacity(0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 0.5)
        }
    }

    private var connectionTint: Color {
        switch store.connectionPhase {
        case .connected: .orbitTeal
        case .demo: .orbitPurple
        case .connecting, .reconnecting: .orbitGold
        case .unavailable: .red
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case home
    case rooms
    case scenes
    case settings

    /// Debug builds can open on a tab: `-orbit.initialTab rooms`.
    static var initial: AppTab {
        #if DEBUG
        AppTab(rawValue: UserDefaults.standard.string(forKey: "orbit.initialTab") ?? "") ?? .home
        #else
        .home
        #endif
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .rooms: "Rooms"
        case .scenes: "Scenes"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .rooms: "square.grid.2x2.fill"
        case .scenes: "sparkles"
        case .settings: "gearshape.fill"
        }
    }
}

#Preview {
    RootView()
        .environmentObject(HomeStore.preview)
        .preferredColorScheme(.dark)
}
