import Foundation

/// Snapshot of original macOS Dock appearance settings saved before shrinking,
/// so CleanDock can restore the user's exact previous Dock size & magnification.
struct StandardDockBackup: Codable, Equatable, Sendable {
    let tileSize: Int?
    let magnification: Bool?
}

/// Executes system commands via `/usr/bin/defaults` and `/usr/bin/killall`
/// to hide, shrink, or restore the standard macOS Dock.
/// Requires App Sandbox to be disabled (`com.apple.security.app-sandbox = false`).
enum SystemDockController {
    enum CommandError: LocalizedError {
        case executionFailed(executable: String, arguments: [String], exitCode: Int32, stderr: String)
        case launchFailed(executable: String, underlying: Error)

        var errorDescription: String? {
            switch self {
            case let .executionFailed(executable, arguments, exitCode, stderr):
                let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                let cmd = ([executable] + arguments).joined(separator: " ")
                if detail.isEmpty {
                    return "Befehl fehlgeschlagen (\(exitCode)): \(cmd)"
                }
                return "Befehl fehlgeschlagen (\(exitCode)): \(detail)"
            case let .launchFailed(executable, underlying):
                return "Konnte \(executable) nicht starten: \(underlying.localizedDescription)"
            }
        }
    }

    private static let defaultsPath = "/usr/bin/defaults"
    private static let killallPath = "/usr/bin/killall"

    /// Captures the current `tilesize` and `magnification` of `com.apple.dock`.
    static func readCurrentBackup() -> StandardDockBackup {
        let tileSizeStr = try? runProcess(defaultsPath, arguments: ["read", "com.apple.dock", "tilesize"])
        let magStr = try? runProcess(defaultsPath, arguments: ["read", "com.apple.dock", "magnification"])

        let tileSize: Int? = tileSizeStr.flatMap {
            Int($0.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let magnification: Bool? = magStr.flatMap { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed == "1" || trimmed == "true" { return true }
            if trimmed == "0" || trimmed == "false" { return false }
            return nil
        }

        return StandardDockBackup(tileSize: tileSize, magnification: magnification)
    }

    /// Hides the standard macOS Dock completely by enabling autohide with a 1000-second delay.
    static func hideStandardDock() async throws {
        try await Task.detached(priority: .userInitiated) {
            try runProcess(defaultsPath, arguments: ["write", "com.apple.dock", "autohide", "-bool", "true"])
            try runProcess(defaultsPath, arguments: ["write", "com.apple.dock", "autohide-delay", "-float", "1000"])
            try runProcess(killallPath, arguments: ["Dock"], allowNonZeroExit: true)
        }.value
    }

    /// Resets `autohide-delay` back to the macOS default and restarts the Dock.
    static func resetStandardDockDelay() async throws {
        try await Task.detached(priority: .userInitiated) {
            try runProcess(defaultsPath, arguments: ["delete", "com.apple.dock", "autohide-delay"], allowNonZeroExit: true)
            try runProcess(killallPath, arguments: ["Dock"], allowNonZeroExit: true)
        }.value
    }

    /// Shrinks the standard macOS Dock to its absolute minimum size (`tilesize = 1`, `magnification = false`)
    /// so it is barely visible even when Mission Control temporarily reveals it.
    static func shrinkStandardDock() async throws {
        try await Task.detached(priority: .userInitiated) {
            try runProcess(defaultsPath, arguments: ["write", "com.apple.dock", "tilesize", "-int", "1"])
            try runProcess(defaultsPath, arguments: ["write", "com.apple.dock", "magnification", "-bool", "false"])
            try runProcess(killallPath, arguments: ["Dock"], allowNonZeroExit: true)
        }.value
    }

    /// Restores only the Dock size & magnification from backup.
    static func restoreStandardDockSize(backup: StandardDockBackup?) async throws {
        try await Task.detached(priority: .userInitiated) {
            try restoreSizeInternal(backup: backup)
            try runProcess(killallPath, arguments: ["Dock"], allowNonZeroExit: true)
        }.value
    }

    /// Immediately restores the standard macOS Dock (deletes delay, disables autohide, restores size, restarts Dock).
    static func restoreStandardDockNow(backup: StandardDockBackup?) async throws {
        try await Task.detached(priority: .userInitiated) {
            try restoreStandardDockSynchronouslyInternal(backup: backup)
        }.value
    }

    /// Synchronous variant intended exclusively for `applicationWillTerminate` so macOS
    /// does not terminate the process before the commands complete.
    static func restoreStandardDockSynchronously(backup: StandardDockBackup?) {
        try? restoreStandardDockSynchronouslyInternal(backup: backup)
    }

    /// Checks whether a custom `autohide-delay` value is currently set on `com.apple.dock`.
    static func hasCustomAutohideDelay() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: defaultsPath)
        process.arguments = ["read", "com.apple.dock", "autohide-delay"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func restoreSizeInternal(backup: StandardDockBackup?) throws {
        if let tileSize = backup?.tileSize, tileSize >= 16 {
            try runProcess(defaultsPath, arguments: ["write", "com.apple.dock", "tilesize", "-int", "\(tileSize)"])
        } else {
            try runProcess(defaultsPath, arguments: ["delete", "com.apple.dock", "tilesize"], allowNonZeroExit: true)
        }

        if let magnification = backup?.magnification {
            try runProcess(
                defaultsPath,
                arguments: ["write", "com.apple.dock", "magnification", "-bool", magnification ? "true" : "false"]
            )
        } else {
            try runProcess(defaultsPath, arguments: ["delete", "com.apple.dock", "magnification"], allowNonZeroExit: true)
        }
    }

    private static func restoreStandardDockSynchronouslyInternal(backup: StandardDockBackup?) throws {
        try runProcess(defaultsPath, arguments: ["delete", "com.apple.dock", "autohide-delay"], allowNonZeroExit: true)
        try runProcess(defaultsPath, arguments: ["write", "com.apple.dock", "autohide", "-bool", "false"])
        if backup != nil {
            try restoreSizeInternal(backup: backup)
        } else if let currentTile = readCurrentBackup().tileSize, currentTile < 16 {
            // Safety net in case tilesize was previously shrunk without a backup
            try runProcess(defaultsPath, arguments: ["delete", "com.apple.dock", "tilesize"], allowNonZeroExit: true)
        }
        try runProcess(killallPath, arguments: ["Dock"], allowNonZeroExit: true)
    }

    @discardableResult
    private static func runProcess(
        _ executablePath: String,
        arguments: [String],
        allowNonZeroExit: Bool = false
    ) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
        } catch {
            throw CommandError.launchFailed(executable: executablePath, underlying: error)
        }

        process.waitUntilExit()

        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderr = String(data: stderrData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 && !allowNonZeroExit {
            throw CommandError.executionFailed(
                executable: executablePath,
                arguments: arguments,
                exitCode: process.terminationStatus,
                stderr: stderr
            )
        }

        return stdout
    }
}
