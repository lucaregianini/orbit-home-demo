import AppKit
import SwiftUI

@main
struct OrbitHomeMacApp: App {
    @StateObject private var store: MacHomeStore

    init() {
        let store = MacHomeStore()
        _store = StateObject(wrappedValue: store)
        #if DEBUG
        DebugSnapshot.runIfRequested(store: store)
        #endif
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView()
                .environmentObject(store)
        } label: {
            Image(nsImage: OrbitMenuBarIcon.image)
                .accessibilityLabel("Orbit Home")
        }
        .menuBarExtraStyle(.window)

        Window("Orbit Home Settings", id: SettingsView.windowID) {
            SettingsView()
                .environmentObject(store)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
    }
}

/// The Orbit mark (ring, orbiting dot, centre) as a template image so macOS
/// tints it like every other menu-bar icon.
enum OrbitMenuBarIcon {
    static let image: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.set()
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 2.5, dy: 2.5))
            ring.lineWidth = 1.6
            ring.stroke()
            NSBezierPath(ovalIn: NSRect(x: 6.5, y: 6.5, width: 5, height: 5)).fill()
            NSBezierPath(ovalIn: NSRect(x: 12.2, y: 11.6, width: 4.6, height: 4.6)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
