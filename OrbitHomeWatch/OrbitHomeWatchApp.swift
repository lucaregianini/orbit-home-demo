import SwiftUI

@main
struct OrbitHomeWatchApp: App {
    @StateObject private var store = WatchHomeStore()

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environmentObject(store)
        }
    }
}
