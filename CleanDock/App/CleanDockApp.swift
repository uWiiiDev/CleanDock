import AppKit
import SwiftUI

@main
struct CleanDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("CleanDock", systemImage: "dock.rectangle") {
            Button("Einstellungen") {
                appDelegate.showSettingsWindow()
            }
            .keyboardShortcut(",", modifiers: .command)

            Button("App hinzufügen") {
                appDelegate.dockManager.presentAddAppPanel()
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])

            Divider()

            Button("Beenden") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .menuBarExtraStyle(.menu)
    }
}
