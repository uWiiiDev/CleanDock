import Foundation
import ServiceManagement

/// Manages launching CleanDock automatically after macOS startup/login.
/// Uses `SMAppService.mainApp` as primary mechanism and falls back to a per-user
/// LaunchAgent plist (`~/Library/LaunchAgents/com.cleandock.app.plist`) if macOS
/// rejects `SMAppService` for an ad-hoc signed build.
enum LoginItemController {
    enum Status: Equatable {
        case enabled
        case requiresApproval
        case disabled
    }

    private static let launchAgentLabel = "com.cleandock.app"

    private static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(launchAgentLabel).plist")
    }

    static func currentStatus() -> Status {
        switch SMAppService.mainApp.status {
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        default:
            if FileManager.default.fileExists(atPath: launchAgentURL.path) {
                return .enabled
            }
            return .disabled
        }
    }

    static func isEnabled() -> Bool {
        currentStatus() != .disabled
    }

    /// Enables or disables launch-at-login and returns the resulting status.
    @discardableResult
    static func setEnabled(_ enabled: Bool) throws -> Status {
        if enabled {
            do {
                try SMAppService.mainApp.register()
                removeLaunchAgentIfPresent()
                let status = currentStatus()
                if status != .disabled {
                    return status
                }
            } catch {
                // Fall back to LaunchAgent for ad-hoc signed or non-/Applications builds.
                try installLaunchAgent()
                return .enabled
            }

            // If SMAppService returned without error but status is still not enabled, install LaunchAgent.
            try installLaunchAgent()
            return .enabled
        } else {
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                try? SMAppService.mainApp.unregister()
            }
            removeLaunchAgentIfPresent()
            return .disabled
        }
    }

    static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private static func installLaunchAgent() throws {
        let agentsDir = launchAgentURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: agentsDir, withIntermediateDirectories: true)

        let appPath = resolvedAppBundlePath()
        let plist: [String: Any] = [
            "Label": launchAgentLabel,
            "ProgramArguments": ["/usr/bin/open", "-a", appPath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]

        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: launchAgentURL, options: .atomic)
    }

    private static func removeLaunchAgentIfPresent() {
        if FileManager.default.fileExists(atPath: launchAgentURL.path) {
            try? FileManager.default.removeItem(at: launchAgentURL)
        }
    }

    private static func resolvedAppBundlePath() -> String {
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        if bundleURL.pathExtension.lowercased() == "app" {
            return bundleURL.path
        }
        return "/Applications/CleanDock.app"
    }
}
