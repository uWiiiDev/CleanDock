import AppKit
import Foundation

/// Persistent representation of a pinned application saved in UserDefaults.
struct PinnedAppRecord: Codable, Equatable, Hashable, Sendable {
    let bundleIdentifier: String?
    let path: String

    var canonicalKey: String {
        if let bundleIdentifier, !bundleIdentifier.isEmpty {
            return bundleIdentifier
        }
        return URL(fileURLWithPath: path).standardizedFileURL.path
    }

    func resolvedURL() -> URL? {
        if FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path).standardizedFileURL
        }
        if let bundleIdentifier, !bundleIdentifier.isEmpty,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return url.standardizedFileURL
        }
        return nil
    }
}

/// View model representing a single application icon displayed in CleanDock.
struct DockAppItem: Identifiable, Equatable {
    let id: String
    let bundleIdentifier: String?
    let name: String
    let bundleURL: URL
    let icon: NSImage
    let isPinned: Bool
    let isRunning: Bool
    let isActive: Bool
    let processIdentifier: pid_t?

    static func == (lhs: DockAppItem, rhs: DockAppItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.bundleIdentifier == rhs.bundleIdentifier &&
        lhs.name == rhs.name &&
        lhs.bundleURL == rhs.bundleURL &&
        lhs.isPinned == rhs.isPinned &&
        lhs.isRunning == rhs.isRunning &&
        lhs.isActive == rhs.isActive &&
        lhs.processIdentifier == rhs.processIdentifier
    }
}
