import ServiceManagement
import SwiftUI

struct SettingsView: View {
    static let windowID = "orbit-settings"

    @EnvironmentObject private var store: MacHomeStore
    @State private var baseURL = ""
    @State private var token = ""
    @State private var isSaving = false
    @State private var error: String?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                OrbitMark(size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Orbit Home").font(.title3.weight(.semibold))
                    Text(statusText).font(.callout).foregroundStyle(.secondary)
                }
            }

            GroupBox("Home Assistant") {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("https://…ui.nabu.casa", text: $baseURL)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.URL)
                    SecureField(store.isConfigured ? "Token saved — paste a new one to replace" : "Long-lived access token", text: $token)
                        .textFieldStyle(.roundedBorder)
                    Text("Create a token in Home Assistant under Profile → Security → Long-lived access tokens. It's stored only in this Mac's Keychain.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        if store.isConfigured {
                            Button("Disconnect", role: .destructive) {
                                Task { await store.forgetConnection() }
                            }
                        }
                        Spacer()
                        if isSaving { ProgressView().controlSize(.small) }
                        Button(store.isConfigured ? "Save & Reconnect" : "Connect") { save() }
                            .keyboardShortcut(.defaultAction)
                            .disabled(isSaving || baseURL.isEmpty || (token.isEmpty && !store.isConfigured))
                    }
                }
                .padding(6)
            }

            GroupBox("General") {
                Toggle("Open Orbit Home at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            baseURL = store.configuredURL ?? ""
            token = ""
            error = nil
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private var statusText: String {
        switch store.phase {
        case .live: "Connected"
        case .connecting: "Connecting…"
        case .needsSetup: "Not connected yet"
        case .offline(let reason): "Offline — \(reason)"
        }
    }

    private func save() {
        isSaving = true
        error = nil
        Task {
            defer { isSaving = false }
            do {
                if token.isEmpty {
                    // URL-only change: reuse the saved token.
                    guard let saved = MacKeychain.loadConnection() else { return }
                    try await store.saveConnection(baseURL: baseURL, token: saved.token)
                } else {
                    try await store.saveConnection(baseURL: baseURL, token: token)
                }
                token = ""
                store.show("Connected to Home Assistant")
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            self.error = "Launch at login: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
