import SwiftUI
import UIKit

struct NovaSettingsView: View {
    @EnvironmentObject private var store: HomeStore
    @State private var showTrackers = false

    var body: some View {
        NavigationStack {
            ZStack {
                NovaBackground(energy: 0.3)

                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        VStack(alignment: .leading, spacing: 4) {
                            if Nova.isPad { NovaEyebrow(text: "Orbit Home") }
                            Text("Settings")
                                .font(.largeTitle.weight(.bold))
                                .tracking(-0.6)
                                .foregroundStyle(.white)
                        }
                        .novaAppear(0)

                        NovaProfileSwitcher()
                            .novaAppear(1)

                        if Nova.isPad {
                            OrbitDesignPicker()
                                .novaAppear(2)
                        }

                        NovaSettingsGroup(title: "Insights") {
                            NavigationLink {
                                EnergyDashboardView(store: store)
                            } label: {
                                NovaSettingsRow(title: "Energy", subtitle: "Runtime, estimated kWh and cost", symbol: "bolt.fill", tint: .orbitGold)
                            }
                            NavigationLink {
                                ActivityView(store: store, wrapsInNavigationStack: false)
                                    .equatable()
                            } label: {
                                NovaSettingsRow(title: "Activity", subtitle: "Filter Home Assistant's timeline", symbol: "clock.arrow.circlepath", tint: .orbitPurple)
                            }
                            NavigationLink {
                                DeviceHealthView()
                            } label: {
                                NovaSettingsRow(title: "Device Health", subtitle: "Hub status, incidents and reliability", symbol: "waveform.path.ecg", tint: .orbitTeal)
                            }
                            // Alex's trackers live on his iPhone Home; the kiosk has no
                            // tracker banner, so reach the same sheet from Settings.
                            if Nova.isPad, !store.alexTrackers.isEmpty {
                                Button {
                                    OrbitHaptics.tap()
                                    showTrackers = true
                                } label: {
                                    NovaSettingsRow(
                                        title: "Trackers",
                                        subtitle: "Alex's Find My trackers · nearest room and map",
                                        symbol: "location.north.circle.fill",
                                        tint: .orbitTeal
                                    )
                                }
                            }
                        }
                        .novaAppear(3)

                        NovaRoomsViewPicker()
                            .novaAppear(3)

                        NovaSettingsGroup(title: "Personalize") {
                            NavigationLink {
                                AutomationSettingsView()
                            } label: {
                                NovaSettingsRow(title: "Automations", subtitle: "Explain, enable and disable Home Assistant routines", symbol: "bolt.badge.automatic.fill", tint: .orbitGold)
                            }
                            NavigationLink {
                                EditHomePageView()
                            } label: {
                                NovaSettingsRow(title: "Edit Home Page", subtitle: "Reorder, remove and add cards", symbol: "square.grid.2x2.fill", tint: .orbitIndigo)
                            }
                            NavigationLink {
                                ThemePickerView()
                            } label: {
                                NovaSettingsRow(title: "Themes", subtitle: "Orbit, Eclipse, Aurora and Daylight", symbol: "paintpalette.fill", tint: .orbitTeal)
                            }
                            NavigationLink {
                                ProfileLockSettingsView()
                            } label: {
                                NovaSettingsRow(title: "Profile Locks", subtitle: "Keychain passwords and optional Face ID", symbol: "lock.shield.fill", tint: .orbitPurple)
                            }
                        }
                        .novaAppear(4)

                        NovaSettingsGroup(title: "Home Assistant") {
                            NavigationLink {
                                NovaConnectionPage()
                            } label: {
                                NovaSettingsRow(
                                    title: "Connection & Entities",
                                    subtitle: store.hasSavedCredentials
                                        ? "\(store.connectionPhase.title) · \(URL(string: store.savedBaseURL)?.host() ?? store.savedBaseURL)"
                                        : "Connect your home · Demo mode",
                                    symbol: "house.and.flag.fill",
                                    tint: .orbitIndigo
                                )
                            }
                        }
                        .novaAppear(5)

                        // Chosen once, so it sits below what people come here for.
                        if !Nova.isPad {
                            OrbitDesignPicker()
                                .novaAppear(6)
                        }

                        SecurityCard()
                            .novaAppear(6)

                        VStack(spacing: 4) {
                            Text(Nova.isPad ? "Orbit Home 0.4.1 · iPad Kiosk Build · Nova" : "Orbit Home 0.4.1 · Performance Build · Nova")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Nova.secondaryText)
                            Text(Nova.isPad ? "iPad · iPadOS 17.7.5 · Home Assistant" : "iPhone · iOS 26 · Home Assistant")
                                .font(.caption2)
                                .foregroundStyle(Nova.tertiaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 20)
                    }
                    .padding(.horizontal, Nova.gutter)
                    .padding(.top, Nova.isPad ? 22 : 8)
                    .padding(.bottom, Nova.isPad ? 48 : 110)
                    .frame(maxWidth: Nova.isPad ? 860 : .infinity)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showTrackers) {
                TrackersSheet()
                    .environmentObject(store)
            }
        }
    }
}

// MARK: - Groups and rows

struct NovaSettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NovaEyebrow(text: title)
                .padding(.leading, 6)
            VStack(spacing: 0) {
                content()
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 14)
            .novaSurface(radius: Nova.Radius.card)
        }
    }
}

struct NovaSettingsRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 13) {
            NovaGlyph(symbol: symbol, tint: tint, size: 36, filled: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Nova.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Nova.tertiaryText)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Rooms view

/// Chooses what the Rooms tab opens on. 3D is the default.
private struct NovaRoomsViewPicker: View {
    @AppStorage("nova.rooms.showsCards") private var showsCards = false

    var body: some View {
        NovaSettingsGroup(title: "Rooms") {
            HStack(spacing: 13) {
                NovaGlyph(symbol: showsCards ? "square.grid.2x2.fill" : "view.3d", tint: .orbitTeal, size: 36, filled: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rooms View")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("What the Rooms tab opens on")
                        .font(.caption)
                        .foregroundStyle(Nova.secondaryText)
                }
                Spacer(minLength: 6)
                Picker("Rooms View", selection: $showsCards) {
                    Text("3D").tag(false)
                    Text("Tiles").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 130)
            }
            .padding(.vertical, 10)
        }
    }
}

// MARK: - Profile switcher

private struct NovaProfileSwitcher: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.orbitPalette) private var palette
    @Namespace private var ring

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if Nova.isPad {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Household Profile")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(Nova.isPad ? "Personalizes insights and scene ordering" : "Personalizes Home · optional device lock")
                            .font(.caption)
                            .foregroundStyle(Nova.secondaryText)
                    }
                    Spacer()
                }
            }

            HStack(spacing: 0) {
                ForEach(HouseholdProfile.allCases) { profile in
                    let isSelected = profile == store.selectedProfile
                    Button {
                        guard !isSelected else { return }
                        OrbitHaptics.selection()
                        withAnimation(Nova.spring(reduced) ?? Nova.fade) {
                            store.beginProfileSelection(profile)
                        }
                    } label: {
                        VStack(spacing: 8) {
                            ZStack {
                                if isSelected {
                                    Circle()
                                        .stroke(palette.accent, lineWidth: 2.5)
                                        .frame(width: 66, height: 66)
                                        .matchedGeometryEffect(id: "ring", in: ring)
                                }
                                Circle()
                                    .fill(
                                        isSelected
                                            ? AnyShapeStyle(LinearGradient(
                                                colors: [palette.accent, palette.secondaryGlow],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ))
                                            : AnyShapeStyle(Color.white.opacity(0.08))
                                    )
                                    .frame(width: 56, height: 56)
                                Image(systemName: profile.symbol)
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(isSelected ? .white : Nova.secondaryText)
                                    .symbolEffect(.bounce, value: isSelected)
                            }
                            .frame(width: 68, height: 68)
                            .overlay(alignment: .bottomTrailing) {
                                if store.profileHasLock(profile) {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 20, height: 20)
                                        .background(Nova.raisedHigh, in: Circle())
                                        .overlay(Circle().stroke(Nova.hairline))
                                }
                            }

                            Text(profile.displayName)
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? .white : Nova.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(NovaPressStyle(scale: 0.92))
                    .accessibilityLabel("\(profile.displayName), \(profile.subtitle)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            if Nova.isPad {
                Text(store.selectedProfile.subtitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.interpolate)
                    .frame(maxWidth: .infinity, alignment: .center)

                Text(
                    Nova.isPad
                        ? "The kiosk Home page always stays household-wide. Profiles only tailor personal insights and the order of scenes elsewhere."
                        : "Every profile can still open every room, device, scene, and setting in the house."
                )
                .font(.caption)
                .foregroundStyle(Nova.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .novaCard(padding: Nova.isPad ? 20 : 12)
        .animation(Nova.spring(reduced) ?? Nova.fade, value: store.selectedProfile)
    }
}

// MARK: - Design picker (shared by OG and Nova Settings)

struct OrbitDesignPicker: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.orbitDesign) private var design

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Interface")
                        .font(design == .nova ? .headline : .title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Choose the whole app's design. Every control works the same in both.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "rectangle.2.swap")
                    .foregroundStyle(Color.orbitTeal)
            }

            HStack(spacing: 12) {
                ForEach(OrbitDesign.allCases) { option in
                    let isSelected = store.designMode == option
                    Button {
                        guard !isSelected else { return }
                        OrbitHaptics.selection()
                        withAnimation(reduced ? nil : .easeInOut(duration: Nova.isPad ? 0.2 : 0.35)) {
                            store.designMode = option
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            DesignPreview(option: option)
                                .frame(height: 92)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(option.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text(option.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? Color.orbitTeal : Color.white.opacity(0.3))
                                    .contentTransition(.symbolEffect(.replace))
                            }
                        }
                        .padding(10)
                        .background(
                            Color.white.opacity(isSelected ? 0.08 : 0.03),
                            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(isSelected ? Color.orbitTeal : Color.white.opacity(0.08), lineWidth: isSelected ? 2 : 1)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                    .buttonStyle(NovaPressStyle(scale: 0.97))
                    .accessibilityLabel("\(option.name) design, \(option.subtitle)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .modifier(DesignPickerCard())
    }
}

/// The options are cards themselves, so Nova on iPhone doesn't box them again.
private struct DesignPickerCard: ViewModifier {
    @Environment(\.orbitDesign) private var design

    func body(content: Content) -> some View {
        if design == .nova, !Nova.isPad {
            content
        } else {
            content
                .padding(design == .nova ? 20 : 19)
                .orbitGlass(cornerRadius: 28, tint: .orbitTeal)
        }
    }
}

/// Miniature of each design so the choice is visual, not just a name.
private struct DesignPreview: View {
    let option: OrbitDesign

    var body: some View {
        switch option {
        case .og:
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.06, green: 0.07, blue: 0.14), Color(red: 0.03, green: 0.035, blue: 0.07)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Color.orbitIndigo.opacity(0.45))
                    .frame(width: 90)
                    .blur(radius: 26)
                    .offset(x: 40, y: -30)
                Ellipse()
                    .stroke(Color.orbitTeal.opacity(0.35), lineWidth: 1)
                    .frame(width: 150, height: 50)
                    .rotationEffect(.degrees(-12))
                HStack(spacing: 8) {
                    ForEach(0..<2, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 8) {
                            Circle()
                                .fill(index == 0 ? Color.orbitGold.gradient : Color.white.opacity(0.1).gradient)
                                .frame(width: 18, height: 18)
                            Capsule().fill(Color.white.opacity(0.7)).frame(width: 32, height: 4)
                            Capsule().fill(Color.white.opacity(0.3)).frame(width: 22, height: 3)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.6))
                    }
                }
                .padding(12)
            }
        case .nova:
            ZStack {
                Nova.canvas
                RadialGradient(
                    colors: [Color.orbitTeal.opacity(0.35), .clear],
                    center: .topLeading,
                    startRadius: 4,
                    endRadius: 120
                )
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.92))
                            .frame(width: 18, height: 18)
                        Capsule().fill(Nova.darkInk.opacity(0.8)).frame(width: 32, height: 4)
                        Capsule().fill(Nova.darkInk.opacity(0.45)).frame(width: 22, height: 3)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orbitTeal.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.orbitPurple.opacity(0.3))
                            .frame(width: 18, height: 18)
                        Capsule().fill(Color.white.opacity(0.7)).frame(width: 32, height: 4)
                        Capsule().fill(Color.white.opacity(0.3)).frame(width: 22, height: 3)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .padding(12)
            }
        }
    }
}

// MARK: - Connection page

/// Home Assistant connection, person mappings and entity mappings — the same
/// cards and connect/disconnect flow as OG Settings, grouped on one page.
struct NovaConnectionPage: View {
    @EnvironmentObject private var store: HomeStore
    @State private var baseURLDraft = ""
    @State private var tokenDraft = ""
    @State private var isConnecting = false
    @State private var connectionError: String?
    @State private var showReplaceConnection = false
    @State private var showDisconnectConfirmation = false

    var body: some View {
        ZStack {
            AmbientBackground()

            ScrollView {
                VStack(spacing: 22) {
                    ConnectionSettingsCard(
                        baseURLDraft: $baseURLDraft,
                        tokenDraft: $tokenDraft,
                        isConnecting: isConnecting,
                        connectionError: connectionError,
                        showFields: !store.hasSavedCredentials || showReplaceConnection,
                        connectAction: connect,
                        replaceAction: {
                            if showReplaceConnection {
                                baseURLDraft = store.savedBaseURL
                                tokenDraft = ""
                            }
                            showReplaceConnection.toggle()
                        },
                        disconnectAction: { showDisconnectConfirmation = true }
                    )
                    MiaPersonMappingCard()
                    TheoPersonMappingCard()
                    EntityMappingsCard()
                }
                .padding(.horizontal, Nova.gutter)
                .padding(.top, 12)
                .padding(.bottom, 60)
                .frame(maxWidth: Nova.isPad ? 860 : .infinity)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Home Assistant")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Disconnect Home Assistant?",
            isPresented: $showDisconnectConfirmation,
            titleVisibility: .visible
        ) {
            Button("Disconnect and Use Demo", role: .destructive) {
                store.disconnectAndUseDemo()
                baseURLDraft = store.savedBaseURL
                tokenDraft = ""
                showReplaceConnection = false
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The token will be removed. Your Home Assistant address stays saved for the next build.")
        }
        .onAppear {
            if baseURLDraft.isEmpty {
                baseURLDraft = store.savedBaseURL
            }
        }
    }

    private func connect() {
        connectionError = nil
        isConnecting = true
        Task {
            do {
                try await store.saveConnection(baseURL: baseURLDraft, token: tokenDraft)
                tokenDraft = ""
                showReplaceConnection = false
                OrbitHaptics.success()
            } catch {
                connectionError = error.localizedDescription
            }
            isConnecting = false
        }
    }
}
