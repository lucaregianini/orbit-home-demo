import SwiftUI
import UIKit

// MARK: - Profile locks

struct ProfileUnlockView: View {
    @EnvironmentObject private var store: HomeStore
    let profile: HouseholdProfile
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isAuthenticating = false
    @State private var attemptedAutomaticBiometrics = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        ZStack {
            AmbientBackground()

            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(Color.orbitIndigo)
                    .frame(width: 92, height: 92)
                    .background(Color.orbitIndigo.opacity(0.14), in: Circle())
                    .shadow(color: Color.orbitIndigo.opacity(0.35), radius: 24)

                VStack(spacing: 7) {
                    Text("Unlock \(profile.displayName)")
                        .font(.largeTitle.weight(.bold))
                    Text("This profile is protected on this \(isPad ? "iPad" : "iPhone").")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 14) {
                    SecureField("Profile password", text: $password)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .onSubmit(unlockWithPassword)
                        .padding(15)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 17))

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button(action: unlockWithPassword) {
                        Text("Unlock")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                    }
                    .orbitGlassButtonStyle(prominent: true)
                    .tint(Color.orbitIndigo)
                    .disabled(password.isEmpty)

                    if store.biometricsEnabled(for: profile) {
                        Button {
                            Task { await unlockWithBiometrics() }
                        } label: {
                            HStack {
                                if isAuthenticating { ProgressView().tint(.white) }
                                Image(systemName: "faceid")
                                Text("Use \(ProfileBiometrics.displayName)")
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                        }
                        .orbitGlassButtonStyle()
                        .disabled(isAuthenticating)
                    }

                    if profile != store.selectedProfile {
                        Button("Cancel") { store.cancelProfileUnlock() }
                            .font(.subheadline.weight(.semibold))
                            .padding(.top, 3)
                    }
                }
                .padding(20)
                .orbitGlass(cornerRadius: 29, tint: .orbitIndigo)

                Spacer()
                Spacer()
            }
            .padding(24)
        }
        .task {
            guard store.biometricsEnabled(for: profile), !attemptedAutomaticBiometrics else { return }
            attemptedAutomaticBiometrics = true
            await unlockWithBiometrics()
        }
    }

    private func unlockWithPassword() {
        if store.unlockProfile(profile, password: password) {
            OrbitHaptics.success()
            errorMessage = nil
        } else {
            errorMessage = "That password is incorrect."
            password = ""
        }
    }

    private func unlockWithBiometrics() async {
        isAuthenticating = true
        let success = await store.unlockProfileWithBiometrics(profile)
        isAuthenticating = false
        if success {
            OrbitHaptics.success()
            errorMessage = nil
        }
    }
}

struct ProfileLockSettingsView: View {
    @EnvironmentObject private var store: HomeStore

    var body: some View {
        ZStack {
            AmbientBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Profile Locks")
                            .font(.largeTitle.weight(.bold))
                        Text("Passwords stay in Apple Keychain. Face ID is optional per profile.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    ForEach(HouseholdProfile.allCases) { profile in
                        NavigationLink {
                            ProfileLockEditor(profile: profile)
                        } label: {
                            HStack(spacing: 13) {
                                Image(systemName: profile.symbol)
                                    .font(.headline)
                                    .foregroundStyle(Color.orbitPurple)
                                    .frame(width: 43, height: 43)
                                    .background(Color.orbitPurple.opacity(0.19), in: Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(profile.displayName)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Text(status(for: profile))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: store.profileHasLock(profile) ? "lock.fill" : "lock.open")
                                    .foregroundStyle(store.profileHasLock(profile) ? Color.orbitTeal : Color.secondary)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .orbitGlass(cornerRadius: 24, tint: .orbitPurple, interactive: true)
                        }
                        .buttonStyle(OrbitPressStyle())
                    }

                    Text("No supplied password is embedded in the app or project. Set each lock once on the device where it will be used.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .padding(.bottom, 50)
            }
        }
        .navigationTitle("Profile Locks")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func status(for profile: HouseholdProfile) -> String {
        guard store.profileHasLock(profile) else { return "No password configured" }
        return store.biometricsEnabled(for: profile)
            ? "Password · \(ProfileBiometrics.displayName)"
            : "Password protected"
    }
}

private struct ProfileLockEditor: View {
    @EnvironmentObject private var store: HomeStore
    let profile: HouseholdProfile
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmation = ""
    @State private var useBiometrics = false
    @State private var message: String?
    @State private var isError = false

    private var hasLock: Bool { store.profileHasLock(profile) }

    var body: some View {
        ZStack {
            AmbientBackground()
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        Image(systemName: profile.symbol)
                            .font(.title)
                            .foregroundStyle(Color.orbitPurple)
                            .frame(width: 66, height: 66)
                            .background(Color.orbitPurple.opacity(0.14), in: Circle())
                        Text(profile.displayName)
                            .font(.title2.weight(.bold))
                        Text(hasLock ? "Change the existing profile lock" : "Create a profile lock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 13) {
                        if hasLock {
                            SecureField("Current password", text: $currentPassword)
                                .textContentType(.password)
                                .padding(14)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
                        }
                        SecureField(hasLock ? "New password" : "Password", text: $newPassword)
                            .textContentType(.newPassword)
                            .padding(14)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
                        SecureField("Confirm password", text: $confirmation)
                            .textContentType(.newPassword)
                            .padding(14)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))

                        Toggle("Unlock with \(ProfileBiometrics.displayName)", isOn: $useBiometrics)
                            .disabled(newPassword.isEmpty && !hasLock)

                        if let message {
                            Label(message, systemImage: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(isError ? Color.red : Color.orbitTeal)
                        }

                        Button(hasLock && newPassword.isEmpty ? "Save Face ID Preference" : "Save Profile Lock", action: save)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .orbitGlassButtonStyle(prominent: true)
                            .tint(Color.orbitPurple)
                            .disabled(
                                hasLock
                                    ? currentPassword.isEmpty
                                    : (newPassword.isEmpty || confirmation.isEmpty)
                            )

                        if hasLock {
                            Button("Remove Lock", role: .destructive, action: remove)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.red)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 4)
                        }
                    }
                    .padding(18)
                    .orbitGlass(cornerRadius: 27, tint: .orbitPurple)
                }
                .padding(20)
            }
        }
        .navigationTitle(profile.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { useBiometrics = store.biometricsEnabled(for: profile) }
    }

    private func validateCurrentPassword() -> Bool {
        !hasLock || KeychainVault.validateProfilePassword(currentPassword, for: profile)
    }

    private func save() {
        guard validateCurrentPassword() else {
            setMessage("The current password is incorrect.", error: true)
            return
        }
        if hasLock, newPassword.isEmpty, confirmation.isEmpty {
            store.setBiometricsEnabled(useBiometrics, for: profile)
            currentPassword = ""
            setMessage("Biometric preference updated.", error: false)
            OrbitHaptics.success()
            return
        }
        guard newPassword == confirmation else {
            setMessage("The new passwords do not match.", error: true)
            return
        }
        guard newPassword.count >= 4 else {
            setMessage("Use at least four characters.", error: true)
            return
        }
        do {
            try store.saveProfileLock(newPassword, for: profile)
            store.setBiometricsEnabled(useBiometrics, for: profile)
            currentPassword = ""
            newPassword = ""
            confirmation = ""
            setMessage("Profile lock saved securely.", error: false)
            OrbitHaptics.success()
        } catch {
            setMessage(error.localizedDescription, error: true)
        }
    }

    private func remove() {
        guard validateCurrentPassword() else {
            setMessage("Enter the current password before removing the lock.", error: true)
            return
        }
        store.removeProfileLock(for: profile)
        currentPassword = ""
        useBiometrics = false
        setMessage("Profile lock removed.", error: false)
    }

    private func setMessage(_ text: String, error: Bool) {
        message = text
        isError = error
    }
}

// MARK: - Editable Home page

struct EditHomePageView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft = HomeLayout.defaultLayout(for: .alex)
    @State private var isEditing = false
    @State private var showsCardGallery = false
    @State private var showsSceneGallery = false
    @State private var showResetConfirmation = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var profile: HouseholdProfile { store.selectedProfile }

    var body: some View {
        ZStack {
            AmbientBackground()

            List {
                Section {
                    Toggle("Show overview card", isOn: overviewBinding)
                    Toggle("Show Apple TV player", isOn: appleTVBinding)
                } header: {
                    Text(isPad ? "Household Home" : "\(profile.displayName)'s Home")
                } footer: {
                    Label(
                        isPad
                            ? "This shared kiosk page always controls the whole house, regardless of the selected profile."
                            : "Only the active profile can edit its own Home page.",
                        systemImage: isPad ? "ipad.and.iphone" : "lock.shield.fill"
                    )
                }

                Section {
                    ForEach(Array(draft.favoriteCards.enumerated()), id: \.element.id) { index, card in
                        Label(card.title, systemImage: card.symbol)
                            .rotationEffect(.degrees(isEditing && !isPad ? (index.isMultiple(of: 2) ? 0.45 : -0.45) : 0))
                            .animation(
                                isEditing && !isPad
                                    ? .easeInOut(duration: 0.12).repeatForever(autoreverses: true)
                                    : .default,
                                value: isEditing
                            )
                    }
                    .onMove(perform: moveCards)
                    .onDelete(perform: deleteCards)

                    Button {
                        showsCardGallery = true
                    } label: {
                        Label("Add Card", systemImage: "plus.circle.fill")
                            .foregroundStyle(Color.orbitTeal)
                    }
                } header: {
                    Text("Favorite Cards")
                } footer: {
                    Text("Drag to reorder, swipe to remove, or add a replacement from the gallery.")
                }

                if !isPad {
                    Section {
                        ForEach(Array(draft.quickScenes.enumerated()), id: \.element.id) { index, scene in
                            Label(scene.title, systemImage: scene.symbol)
                                .rotationEffect(.degrees(isEditing ? (index.isMultiple(of: 2) ? -0.45 : 0.45) : 0))
                        }
                        .onMove(perform: moveScenes)
                        .onDelete(perform: deleteScenes)

                        Button {
                            showsSceneGallery = true
                        } label: {
                            Label("Add Scene", systemImage: "plus.circle.fill")
                                .foregroundStyle(Color.orbitPurple)
                        }
                    } header: {
                        Text("Quick Scenes")
                    }
                }

                Section {
                    Button(isPad ? "Reset to Household Default" : "Reset to \(profile.displayName)'s Default", role: .destructive) {
                        showResetConfirmation = true
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(isEditing ? .active : .inactive))
        }
        .navigationTitle("Edit Home Page")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isEditing ? "Done" : "Edit") {
                    withAnimation(
                        OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad)
                    ) {
                        isEditing.toggle()
                    }
                }
                .orbitGlassButtonStyle()
            }
        }
        .onAppear { loadDraft() }
        .onChange(of: store.selectedProfile) { _, _ in
            if !isPad { loadDraft() }
        }
        .sheet(isPresented: $showsCardGallery) {
            HomeCardGallery(
                existing: Set(draft.favoriteCards),
                add: { card in
                    draft.favoriteCards.append(card)
                    persist()
                }
            )
        }
        .sheet(isPresented: $showsSceneGallery) {
            SceneGallery(
                existing: Set(draft.quickScenes),
                add: { scene in
                    draft.quickScenes.append(scene)
                    persist()
                }
            )
        }
        .confirmationDialog("Reset this Home page?", isPresented: $showResetConfirmation) {
            Button("Reset", role: .destructive) {
                if isPad {
                    store.resetHouseholdHomeLayout()
                } else {
                    store.resetHomeLayout(for: profile)
                }
                loadDraft()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(
                isPad
                    ? "This restores the streamlined household favorites. Scenes remain available in the Scenes section."
                    : "This restores the original cards and quick scenes for \(profile.displayName)."
            )
        }
    }

    private var overviewBinding: Binding<Bool> {
        Binding(get: { draft.showsOverview }, set: { draft.showsOverview = $0; persist() })
    }

    private var appleTVBinding: Binding<Bool> {
        Binding(get: { draft.showsAppleTVPlayer }, set: { draft.showsAppleTVPlayer = $0; persist() })
    }

    private func loadDraft() {
        draft = isPad ? store.householdHomeLayout : store.homeLayout(for: profile)
    }

    private func persist() {
        if isPad {
            store.updateHouseholdHomeLayout(draft)
        } else {
            store.updateHomeLayout(draft, for: profile)
        }
    }

    private func moveCards(from source: IndexSet, to destination: Int) {
        draft.favoriteCards.move(fromOffsets: source, toOffset: destination)
        persist()
    }

    private func deleteCards(at offsets: IndexSet) {
        draft.favoriteCards.remove(atOffsets: offsets)
        persist()
    }

    private func moveScenes(from source: IndexSet, to destination: Int) {
        draft.quickScenes.move(fromOffsets: source, toOffset: destination)
        persist()
    }

    private func deleteScenes(at offsets: IndexSet) {
        draft.quickScenes.remove(atOffsets: offsets)
        persist()
    }
}

private struct HomeCardGallery: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Set<HomeCardID>
    let add: (HomeCardID) -> Void

    private var availableCards: [HomeCardID] {
        HomeCardID.allCases.filter { card in
            !existing.contains(card)
                && (UIDevice.current.userInterfaceIdiom != .pad || (card != .printer && card != .alexPC))
        }
    }

    var body: some View {
        NavigationStack {
            List(availableCards) { card in
                Button {
                    add(card)
                    dismiss()
                } label: {
                    Label(card.title, systemImage: card.symbol)
                        .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Add Card")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } }
            }
        }
    }
}

private struct SceneGallery: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Set<SceneKind>
    let add: (SceneKind) -> Void

    var body: some View {
        NavigationStack {
            List(SceneKind.allCases.filter { !existing.contains($0) }) { scene in
                Button {
                    add(scene)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(scene.title, systemImage: scene.symbol)
                        Text(scene.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Add Scene")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } }
            }
        }
    }
}

// MARK: - Themes

struct ThemePickerView: View {
    @EnvironmentObject private var store: HomeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        ZStack {
            AmbientBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Choose a Theme")
                            .font(.largeTitle.weight(.bold))
                        Text("Each option keeps Orbit's glass language while changing its atmosphere.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    ForEach(OrbitThemeOption.allCases) { theme in
                        Button {
                            withAnimation(
                                OrbitMotion.standard(reduceMotion: reduceMotion, isPad: isPad)
                            ) {
                                store.selectedTheme = theme
                            }
                            OrbitHaptics.selection()
                        } label: {
                            ThemePreviewCard(theme: theme, selected: store.selectedTheme == theme)
                        }
                        .buttonStyle(OrbitPressStyle())
                    }
                }
                .padding(20)
                .padding(.bottom, 50)
            }
        }
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ThemePreviewCard: View {
    let theme: OrbitThemeOption
    let selected: Bool

    var body: some View {
        HStack(spacing: 15) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [theme.palette.backgroundTop, theme.palette.backgroundMiddle, theme.palette.backgroundBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .fill(theme.palette.primaryGlow.opacity(0.55))
                    .frame(width: 40, height: 40)
                    .blur(radius: 12)
                    .offset(x: 20, y: -15)
                VStack(spacing: 6) {
                    Capsule().fill(Color.white.opacity(0.38)).frame(width: 52, height: 5)
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 5).fill(theme.palette.secondaryGlow.opacity(0.65))
                        RoundedRectangle(cornerRadius: 5).fill(theme.palette.tertiaryGlow.opacity(0.55))
                    }
                    .frame(height: 25)
                }
                .padding(12)
            }
            .frame(width: 105, height: 78)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(theme.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(theme.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer()
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected ? theme.palette.accent : Color.secondary)
        }
        .padding(15)
        .background(Color.white.opacity(selected ? 0.075 : 0.035), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .stroke(selected ? theme.palette.accent.opacity(0.7) : Color.white.opacity(0.06), lineWidth: 1)
        }
    }
}

// MARK: - Mia presence source

struct MiaPersonMappingCard: View {
    @EnvironmentObject private var store: HomeStore

    private var validation: (text: String, symbol: String, color: Color) {
        let value = store.catalog.miaPerson.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            return ("Not configured · using the confirmed helper after relaunch", "arrow.clockwise.circle.fill", .orbitGold)
        }
        guard value.hasPrefix("person.")
                || value.hasPrefix("device_tracker.")
                || value.hasPrefix("input_boolean.") else {
            return ("Invalid domain · use input_boolean., person., or device_tracker.", "xmark.circle.fill", .red)
        }
        guard let state = store.state(for: value) else {
            return ("Entity not found in Home Assistant", "questionmark.circle.fill", .orbitGold)
        }
        if ["unknown", "unavailable"].contains(state.state) {
            return ("Entity resolves but is currently \(state.state)", "exclamationmark.triangle.fill", .orbitGold)
        }
        return ("Connected · Mia is included as person 3", "checkmark.circle.fill", .orbitTeal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mia Home Presence")
                        .font(.headline)
                    Text("Home Assistant source of truth")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .foregroundStyle(Color.orbitPurple)
            }

            TextField("Home Assistant presence entity", text: $store.catalog.miaPerson)
                .font(.caption.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(13)
                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 15))

            Label(validation.text, systemImage: validation.symbol)
                .font(.caption)
                .foregroundStyle(validation.color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .orbitGlass(cornerRadius: 27, tint: .orbitPurple)
    }
}

// MARK: - Theo presence source

struct TheoPersonMappingCard: View {
    @EnvironmentObject private var store: HomeStore

    private var validation: (text: String, symbol: String, color: Color) {
        let value = store.catalog.theoPerson.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            return ("Not configured · using the confirmed helper after relaunch", "arrow.clockwise.circle.fill", .orbitGold)
        }
        guard value.hasPrefix("person.")
                || value.hasPrefix("device_tracker.")
                || value.hasPrefix("input_boolean.") else {
            return ("Invalid domain · use input_boolean., person., or device_tracker.", "xmark.circle.fill", .red)
        }
        guard let state = store.state(for: value) else {
            return ("Entity not found in Home Assistant", "questionmark.circle.fill", .orbitGold)
        }
        if ["unknown", "unavailable"].contains(state.state) {
            return ("Entity resolves but is currently \(state.state)", "exclamationmark.triangle.fill", .orbitGold)
        }
        return ("Connected · Theo is included as person 4", "checkmark.circle.fill", .orbitTeal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Theo Home Presence")
                        .font(.headline)
                    Text("Home Assistant source of truth")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .foregroundStyle(Color.orbitPurple)
            }

            TextField("Home Assistant presence entity", text: $store.catalog.theoPerson)
                .font(.caption.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(13)
                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 15))

            Label(validation.text, systemImage: validation.symbol)
                .font(.caption)
                .foregroundStyle(validation.color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .orbitGlass(cornerRadius: 27, tint: .orbitPurple)
    }
}
