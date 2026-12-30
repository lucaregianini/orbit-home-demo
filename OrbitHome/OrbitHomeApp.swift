import SwiftUI

@main
struct OrbitHomeApp: App {
    @StateObject private var store = HomeStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.orbitPalette, store.selectedTheme.palette)
                .environment(\.orbitDesign, store.designMode)
                .preferredColorScheme(.dark)
        }
    }
}
