import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let dockManager = DockManager()
    private var dockPanelController: DockPanelController?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure no Dock icon or main menu bar appears (matches LSUIElement = true in Info.plist).
        NSApp.setActivationPolicy(.accessory)

        let controller = DockPanelController(dockManager: dockManager) { [weak self] in
            self?.showSettingsWindow()
        }
        self.dockPanelController = controller
        controller.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        dockManager.handleApplicationWillTerminate()
    }

    func showSettingsWindow() {
        if let existing = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hostingController = NSHostingController(rootView: SettingsView(dockManager: dockManager))
        let window = NSWindow(contentViewController: hostingController)
        window.title = "CleanDock – Einstellungen"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()

        self.settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func recenterDock() {
        dockPanelController?.recenter()
    }
}
