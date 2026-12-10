import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

@MainActor
final class DockManager: ObservableObject {
    private enum DefaultsKey {
        static let pinnedApps = "CleanDock.pinnedApps"
        static let hideStandardDock = "CleanDock.hideStandardDock"
        static let restoreStandardDockOnQuit = "CleanDock.restoreStandardDockOnQuit"
        static let iconSize = "CleanDock.iconSize"
        static let autoHideCleanDock = "CleanDock.autoHideCleanDock"
        static let autoHideDelay = "CleanDock.autoHideDelay"
        static let shrinkStandardDock = "CleanDock.shrinkStandardDock"
        static let standardDockBackup = "CleanDock.standardDockBackup"
        static let theme = "CleanDock.theme"
        static let indicatorStyle = "CleanDock.indicatorStyle"
        static let magnificationStyle = "CleanDock.magnificationStyle"
    }

    static let minIconSize: CGFloat = 32
    static let maxIconSize: CGFloat = 72
    static let defaultIconSize: CGFloat = 46

    static let minAutoHideDelay: Double = 0.5
    static let maxAutoHideDelay: Double = 15.0
    static let defaultAutoHideDelay: Double = 2.0

    /// Bundle IDs that are intentionally excluded from CleanDock (Finder & CleanDock itself).
    private static let excludedBundleIdentifiers: Set<String> = {
        var set: Set<String> = ["com.apple.finder"]
        if let selfID = Bundle.main.bundleIdentifier {
            set.insert(selfID)
        }
        return set
    }()

    @Published private(set) var pinnedItems: [DockAppItem] = []
    @Published private(set) var runningOnlyItems: [DockAppItem] = []
    @Published var iconSize: CGFloat {
        didSet {
            let clamped = min(max(iconSize, Self.minIconSize), Self.maxIconSize)
            if clamped != iconSize {
                iconSize = clamped
                return
            }
            userDefaults.set(Double(clamped), forKey: DefaultsKey.iconSize)
        }
    }
    @Published var theme: DockTheme {
        didSet {
            userDefaults.set(theme.rawValue, forKey: DefaultsKey.theme)
        }
    }
    @Published var indicatorStyle: DockIndicatorStyle {
        didSet {
            userDefaults.set(indicatorStyle.rawValue, forKey: DefaultsKey.indicatorStyle)
        }
    }
    @Published var magnificationStyle: DockMagnificationStyle {
        didSet {
            userDefaults.set(magnificationStyle.rawValue, forKey: DefaultsKey.magnificationStyle)
        }
    }
    @Published var autoHideCleanDock: Bool {
        didSet {
            userDefaults.set(autoHideCleanDock, forKey: DefaultsKey.autoHideCleanDock)
        }
    }
    @Published var autoHideDelay: Double {
        didSet {
            let clamped = min(max(autoHideDelay, Self.minAutoHideDelay), Self.maxAutoHideDelay)
            if clamped != autoHideDelay {
                autoHideDelay = clamped
                return
            }
            userDefaults.set(clamped, forKey: DefaultsKey.autoHideDelay)
        }
    }
    @Published var launchAtLogin: Bool
    @Published var launchAtLoginRequiresApproval: Bool = false
    @Published var hideStandardDock: Bool
    @Published var shrinkStandardDock: Bool
    @Published var restoreStandardDockOnQuit: Bool {
        didSet {
            userDefaults.set(restoreStandardDockOnQuit, forKey: DefaultsKey.restoreStandardDockOnQuit)
        }
    }
    @Published var isApplyingSystemDockChange: Bool = false
    @Published var statusMessage: String?
    @Published var lastErrorMessage: String?

    var allItems: [DockAppItem] {
        pinnedItems + runningOnlyItems
    }

    private let userDefaults: UserDefaults
    private var pinnedRecords: [PinnedAppRecord] = []
    private var runningOrder: [String] = []
    private var iconCache: [String: NSImage] = [:]
    private var workspaceObservers: [NSObjectProtocol] = []

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults

        userDefaults.register(defaults: [
            DefaultsKey.hideStandardDock: false,
            DefaultsKey.restoreStandardDockOnQuit: true,
            DefaultsKey.iconSize: Double(Self.defaultIconSize),
            DefaultsKey.autoHideCleanDock: false,
            DefaultsKey.autoHideDelay: Self.defaultAutoHideDelay,
            DefaultsKey.shrinkStandardDock: false,
            DefaultsKey.theme: DockTheme.macosGlass.rawValue,
            DefaultsKey.indicatorStyle: DockIndicatorStyle.dot.rawValue,
            DefaultsKey.magnificationStyle: DockMagnificationStyle.strong.rawValue
        ])

        let savedSize = CGFloat(userDefaults.double(forKey: DefaultsKey.iconSize))
        self.iconSize = min(max(savedSize, Self.minIconSize), Self.maxIconSize)
        self.theme = DockTheme(rawValue: userDefaults.string(forKey: DefaultsKey.theme) ?? "") ?? .macosGlass
        self.indicatorStyle = DockIndicatorStyle(rawValue: userDefaults.string(forKey: DefaultsKey.indicatorStyle) ?? "") ?? .dot
        self.magnificationStyle = DockMagnificationStyle(rawValue: userDefaults.string(forKey: DefaultsKey.magnificationStyle) ?? "") ?? .strong
        self.autoHideCleanDock = userDefaults.bool(forKey: DefaultsKey.autoHideCleanDock)
        let savedDelay = userDefaults.double(forKey: DefaultsKey.autoHideDelay)
        self.autoHideDelay = min(max(savedDelay, Self.minAutoHideDelay), Self.maxAutoHideDelay)
        let loginStatus = LoginItemController.currentStatus()
        self.launchAtLogin = loginStatus != .disabled
        self.launchAtLoginRequiresApproval = loginStatus == .requiresApproval
        self.hideStandardDock = userDefaults.bool(forKey: DefaultsKey.hideStandardDock)
        self.shrinkStandardDock = userDefaults.bool(forKey: DefaultsKey.shrinkStandardDock)
        self.restoreStandardDockOnQuit = userDefaults.bool(forKey: DefaultsKey.restoreStandardDockOnQuit)

        loadPinnedRecords()
        observeWorkspaceNotifications()
        refreshApps()
    }

    deinit {
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
    }

    // MARK: - App Discovery & State Refresh

    func refreshApps() {
        let runningApps = NSWorkspace.shared.runningApplications.filter { app in
            guard app.activationPolicy == .regular else { return false }
            guard !app.isTerminated else { return false }
            if let bundleID = app.bundleIdentifier, Self.excludedBundleIdentifiers.contains(bundleID) {
                return false
            }
            if let url = app.bundleURL, isExcludedAppURL(url) {
                return false
            }
            return true
        }

        // Map running apps by bundle identifier and by standardized path.
        var runningByBundleID: [String: NSRunningApplication] = [:]
        var runningByPath: [String: NSRunningApplication] = [:]
        for app in runningApps {
            if let bundleID = app.bundleIdentifier, !bundleID.isEmpty, runningByBundleID[bundleID] == nil {
                runningByBundleID[bundleID] = app
            }
            if let path = app.bundleURL?.standardizedFileURL.path, runningByPath[path] == nil {
                runningByPath[path] = app
            }
        }

        var matchedPIDs: Set<pid_t> = []
        var newPinnedItems: [DockAppItem] = []

        for record in pinnedRecords {
            let matchingRunningApp: NSRunningApplication? = {
                if let bundleID = record.bundleIdentifier, let app = runningByBundleID[bundleID] {
                    return app
                }
                let normalizedPath = URL(fileURLWithPath: record.path).standardizedFileURL.path
                return runningByPath[normalizedPath]
            }()

            guard let resolvedURL = matchingRunningApp?.bundleURL?.standardizedFileURL ?? record.resolvedURL() else {
                continue
            }

            if isExcludedAppURL(resolvedURL) {
                continue
            }

            if let pid = matchingRunningApp?.processIdentifier {
                matchedPIDs.insert(pid)
            }

            let bundleID = matchingRunningApp?.bundleIdentifier ?? record.bundleIdentifier ?? Bundle(url: resolvedURL)?.bundleIdentifier
            let name = appDisplayName(for: resolvedURL, runningApp: matchingRunningApp)
            let icon = appIcon(for: resolvedURL, runningApp: matchingRunningApp)

            let item = DockAppItem(
                id: record.canonicalKey,
                bundleIdentifier: bundleID,
                name: name,
                bundleURL: resolvedURL,
                icon: icon,
                isPinned: true,
                isRunning: matchingRunningApp != nil,
                isActive: matchingRunningApp?.isActive ?? false,
                processIdentifier: matchingRunningApp?.processIdentifier
            )
            newPinnedItems.append(item)
        }

        // Collect running-only (unpinned) applications while keeping their order stable.
        var unpinnedByKey: [String: DockAppItem] = [:]
        for app in runningApps {
            if matchedPIDs.contains(app.processIdentifier) {
                continue
            }
            guard let bundleURL = app.bundleURL?.standardizedFileURL else {
                continue
            }
            if isExcludedAppURL(bundleURL) {
                continue
            }

            let key = app.bundleIdentifier ?? bundleURL.path
            if unpinnedByKey[key] != nil {
                continue
            }

            let item = DockAppItem(
                id: key,
                bundleIdentifier: app.bundleIdentifier,
                name: appDisplayName(for: bundleURL, runningApp: app),
                bundleURL: bundleURL,
                icon: appIcon(for: bundleURL, runningApp: app),
                isPinned: false,
                isRunning: true,
                isActive: app.isActive,
                processIdentifier: app.processIdentifier
            )
            unpinnedByKey[key] = item
        }

        // Preserve existing order for still-running apps and append newly launched ones.
        runningOrder = runningOrder.filter { unpinnedByKey[$0] != nil }
        let newKeys = unpinnedByKey.keys
            .filter { !runningOrder.contains($0) }
            .sorted { lhs, rhs in
                let lhsName = unpinnedByKey[lhs]?.name ?? lhs
                let rhsName = unpinnedByKey[rhs]?.name ?? rhs
                return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
            }
        runningOrder.append(contentsOf: newKeys)

        let newRunningOnlyItems = runningOrder.compactMap { unpinnedByKey[$0] }

        self.pinnedItems = newPinnedItems
        self.runningOnlyItems = newRunningOnlyItems
    }

    // MARK: - Pinning Management

    @discardableResult
    func pinApp(at rawURL: URL, insertingBefore targetItemID: String? = nil) -> Bool {
        let url = rawURL.resolvingSymlinksInPath().standardizedFileURL
        guard isApplicationBundle(url) else { return false }
        guard !isExcludedAppURL(url) else { return false }

        let bundle = Bundle(url: url)
        let bundleID = bundle?.bundleIdentifier
        if let bundleID, Self.excludedBundleIdentifiers.contains(bundleID) {
            return false
        }

        let record = PinnedAppRecord(bundleIdentifier: bundleID, path: url.path)

        let alreadyPinned = pinnedRecords.contains { existing in
            if let newID = record.bundleIdentifier, let existingID = existing.bundleIdentifier, !newID.isEmpty {
                return existingID == newID
            }
            return URL(fileURLWithPath: existing.path).standardizedFileURL.path == url.path
        }

        guard !alreadyPinned else {
            return false
        }

        if let targetItemID,
           let targetIndex = pinnedRecords.firstIndex(where: { $0.canonicalKey == targetItemID }) {
            pinnedRecords.insert(record, at: targetIndex)
        } else {
            pinnedRecords.append(record)
        }
        savePinnedRecords()
        refreshApps()
        return true
    }

    /// Reorders dock icons during drag-and-drop.
    /// - Pinned -> Pinned: reorders and persists in UserDefaults.
    /// - Running -> Running: reorders in the running section.
    /// - Running -> Pinned: pins the dragged app directly at the target slot.
    /// - Pinned -> Running: moves the pinned app to the end of the pinned section.
    func reorderItem(fromID sourceID: String, toID targetID: String) {
        guard sourceID != targetID else { return }

        let sourcePinnedIndex = pinnedItems.firstIndex(where: { $0.id == sourceID })
        let targetPinnedIndex = pinnedItems.firstIndex(where: { $0.id == targetID })
        let sourceRunningIndex = runningOnlyItems.firstIndex(where: { $0.id == sourceID })
        let targetRunningIndex = runningOnlyItems.firstIndex(where: { $0.id == targetID })

        if let fromIdx = sourcePinnedIndex, let toIdx = targetPinnedIndex {
            // Reorder within pinned apps
            guard let recordFrom = pinnedRecords.firstIndex(where: { $0.canonicalKey == sourceID }),
                  let recordTo = pinnedRecords.firstIndex(where: { $0.canonicalKey == targetID }) else {
                return
            }
            let movedRecord = pinnedRecords.remove(at: recordFrom)
            pinnedRecords.insert(movedRecord, at: recordTo)
            savePinnedRecords()

            let movedItem = pinnedItems.remove(at: fromIdx)
            pinnedItems.insert(movedItem, at: toIdx)
            return
        }

        if let fromIdx = sourceRunningIndex, let toIdx = targetRunningIndex {
            // Reorder within running-only apps
            if let orderFrom = runningOrder.firstIndex(of: sourceID),
               let orderTo = runningOrder.firstIndex(of: targetID) {
                let movedKey = runningOrder.remove(at: orderFrom)
                runningOrder.insert(movedKey, at: orderTo)
            }
            let movedItem = runningOnlyItems.remove(at: fromIdx)
            runningOnlyItems.insert(movedItem, at: toIdx)
            return
        }

        if let fromIdx = sourceRunningIndex, targetPinnedIndex != nil {
            // Dragging a running-only app into the pinned section pins it at that position
            let item = runningOnlyItems[fromIdx]
            pinApp(at: item.bundleURL, insertingBefore: targetID)
            return
        }

        if let fromIdx = sourcePinnedIndex, targetRunningIndex != nil {
            // Keep pinned item pinned, move it to the end of pinned apps
            guard fromIdx != pinnedItems.count - 1,
                  let recordFrom = pinnedRecords.firstIndex(where: { $0.canonicalKey == sourceID }) else {
                return
            }
            let movedRecord = pinnedRecords.remove(at: recordFrom)
            pinnedRecords.append(movedRecord)
            savePinnedRecords()

            let movedItem = pinnedItems.remove(at: fromIdx)
            pinnedItems.append(movedItem)
        }
    }

    func unpinApp(_ item: DockAppItem) {
        pinnedRecords.removeAll { record in
            if let itemID = item.bundleIdentifier, let recordID = record.bundleIdentifier, !itemID.isEmpty {
                return recordID == itemID
            }
            return URL(fileURLWithPath: record.path).standardizedFileURL.path == item.bundleURL.standardizedFileURL.path
        }
        savePinnedRecords()
        refreshApps()
    }

    func togglePin(_ item: DockAppItem) {
        if item.isPinned {
            unpinApp(item)
        } else {
            pinApp(at: item.bundleURL)
        }
    }

    func movePinnedApps(from source: IndexSet, to destination: Int) {
        pinnedRecords.move(fromOffsets: source, toOffset: destination)
        savePinnedRecords()
        refreshApps()
    }

    func isApplicationBundle(_ url: URL) -> Bool {
        let resolved = url.resolvingSymlinksInPath()
        if resolved.pathExtension.lowercased() == "app" {
            return true
        }
        if let values = try? resolved.resourceValues(forKeys: [.contentTypeKey]),
           let contentType = values.contentType {
            return contentType.conforms(to: .applicationBundle)
        }
        return false
    }

    // MARK: - Application Actions

    func openOrActivate(_ item: DockAppItem) {
        if let runningApp = runningApplication(for: item) {
            if runningApp.isHidden {
                runningApp.unhide()
            }
            // Also call openApplication so minimized windows or apps without visible windows reopen cleanly.
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: item.bundleURL, configuration: config) { _, _ in }
            runningApp.activate(options: [.activateIgnoringOtherApps])
            return
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: item.bundleURL, configuration: config) { [weak self] _, error in
            if let error {
                Task { @MainActor [weak self] in
                    self?.lastErrorMessage = "Konnte \(item.name) nicht öffnen: \(error.localizedDescription)"
                }
            }
        }
    }

    func openFiles(_ fileURLs: [URL], with item: DockAppItem) {
        guard !fileURLs.isEmpty else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(fileURLs, withApplicationAt: item.bundleURL, configuration: config) { [weak self] _, error in
            if let error {
                Task { @MainActor [weak self] in
                    self?.lastErrorMessage = "Dateien konnten nicht mit \(item.name) geöffnet werden: \(error.localizedDescription)"
                }
            }
        }
    }

    func terminateApp(_ item: DockAppItem) {
        guard let app = runningApplication(for: item) else { return }
        app.terminate()
    }

    func forceTerminateApp(_ item: DockAppItem) {
        guard let app = runningApplication(for: item) else { return }
        app.forceTerminate()
    }

    func presentAddAppPanel() {
        NSApp.activate(ignoringOtherApps: true)

        let panel = NSOpenPanel()
        panel.title = "App zu CleanDock hinzufügen"
        panel.message = "Wähle eine oder mehrere Apps (.app) aus, die dauerhaft im CleanDock angezeigt werden sollen."
        panel.prompt = "Hinzufügen"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)

        if panel.runModal() == .OK {
            var addedCount = 0
            for url in panel.urls {
                if pinApp(at: url) {
                    addedCount += 1
                }
            }
            if addedCount > 0 {
                statusMessage = addedCount == 1 ? "1 App angepinnt." : "\(addedCount) Apps angepinnt."
            }
        }
    }

    // MARK: - Launch at Login

    func refreshLaunchAtLoginStatus() {
        let status = LoginItemController.currentStatus()
        launchAtLogin = status != .disabled
        launchAtLoginRequiresApproval = status == .requiresApproval
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        lastErrorMessage = nil
        do {
            let status = try LoginItemController.setEnabled(enabled)
            launchAtLogin = status != .disabled
            launchAtLoginRequiresApproval = status == .requiresApproval
            switch status {
            case .enabled:
                statusMessage = "CleanDock startet künftig automatisch nach dem Hochfahren."
            case .requiresApproval:
                statusMessage = "Bitte erlaube CleanDock in den Systemeinstellungen unter Anmeldeobjekte."
            case .disabled:
                statusMessage = "Autostart beim Hochfahren wurde deaktiviert."
            }
        } catch {
            refreshLaunchAtLoginStatus()
            lastErrorMessage = "Autostart konnte nicht geändert werden: \(error.localizedDescription)"
            statusMessage = nil
        }
    }

    // MARK: - Standard macOS Dock Integration

    func setHideStandardDock(_ shouldHide: Bool) {
        hideStandardDock = shouldHide
        userDefaults.set(shouldHide, forKey: DefaultsKey.hideStandardDock)
        lastErrorMessage = nil
        statusMessage = shouldHide
            ? "Verstecke Standard-macOS-Dock…"
            : "Setze Standard-Dock-Verzögerung zurück…"
        isApplyingSystemDockChange = true

        Task {
            do {
                if shouldHide {
                    try await SystemDockController.hideStandardDock()
                    statusMessage = "Standard-macOS-Dock wurde ausgeblendet."
                } else {
                    try await SystemDockController.resetStandardDockDelay()
                    statusMessage = "Standard-Dock-Verzögerung wurde zurückgesetzt."
                }
            } catch {
                lastErrorMessage = error.localizedDescription
                statusMessage = nil
            }
            isApplyingSystemDockChange = false
        }
    }

    func setShrinkStandardDock(_ shouldShrink: Bool) {
        shrinkStandardDock = shouldShrink
        userDefaults.set(shouldShrink, forKey: DefaultsKey.shrinkStandardDock)
        lastErrorMessage = nil
        statusMessage = shouldShrink
            ? "Verkleinere Standard-macOS-Dock auf Minimum…"
            : "Stelle ursprüngliche Standard-Dock-Größe wieder her…"
        isApplyingSystemDockChange = true

        Task {
            do {
                if shouldShrink {
                    if loadStandardDockBackup() == nil {
                        let backup = await Task.detached(priority: .userInitiated) {
                            SystemDockController.readCurrentBackup()
                        }.value
                        saveStandardDockBackup(backup)
                    }
                    try await SystemDockController.shrinkStandardDock()
                    statusMessage = "Standard-macOS-Dock wurde extrem verkleinert."
                } else {
                    let backup = loadStandardDockBackup()
                    try await SystemDockController.restoreStandardDockSize(backup: backup)
                    clearStandardDockBackup()
                    statusMessage = "Ursprüngliche Standard-Dock-Größe wurde wiederhergestellt."
                }
            } catch {
                lastErrorMessage = error.localizedDescription
                statusMessage = nil
            }
            isApplyingSystemDockChange = false
        }
    }

    func restoreStandardDockNow() {
        hideStandardDock = false
        shrinkStandardDock = false
        userDefaults.set(false, forKey: DefaultsKey.hideStandardDock)
        userDefaults.set(false, forKey: DefaultsKey.shrinkStandardDock)
        lastErrorMessage = nil
        statusMessage = "Stelle Standard-macOS-Dock wieder her…"
        isApplyingSystemDockChange = true

        let backup = loadStandardDockBackup()

        Task {
            do {
                try await SystemDockController.restoreStandardDockNow(backup: backup)
                clearStandardDockBackup()
                statusMessage = "Standard-macOS-Dock wurde vollständig wiederhergestellt."
            } catch {
                lastErrorMessage = error.localizedDescription
                statusMessage = nil
            }
            isApplyingSystemDockChange = false
        }
    }

    func handleApplicationWillTerminate() {
        guard restoreStandardDockOnQuit else { return }
        let backup = loadStandardDockBackup()
        if hideStandardDock || shrinkStandardDock || backup != nil || SystemDockController.hasCustomAutohideDelay() {
            userDefaults.set(false, forKey: DefaultsKey.hideStandardDock)
            userDefaults.set(false, forKey: DefaultsKey.shrinkStandardDock)
            SystemDockController.restoreStandardDockSynchronously(backup: backup)
            clearStandardDockBackup()
        }
    }

    private func loadStandardDockBackup() -> StandardDockBackup? {
        guard let data = userDefaults.data(forKey: DefaultsKey.standardDockBackup) else {
            return nil
        }
        return try? JSONDecoder().decode(StandardDockBackup.self, from: data)
    }

    private func saveStandardDockBackup(_ backup: StandardDockBackup) {
        if let data = try? JSONEncoder().encode(backup) {
            userDefaults.set(data, forKey: DefaultsKey.standardDockBackup)
        }
    }

    private func clearStandardDockBackup() {
        userDefaults.removeObject(forKey: DefaultsKey.standardDockBackup)
    }

    // MARK: - Private Helpers

    private func observeWorkspaceNotifications() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]

        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshApps()
                }
            }
            workspaceObservers.append(token)
        }
    }

    private func loadPinnedRecords() {
        guard let data = userDefaults.data(forKey: DefaultsKey.pinnedApps) else {
            pinnedRecords = []
            return
        }
        if let decoded = try? JSONDecoder().decode([PinnedAppRecord].self, from: data) {
            pinnedRecords = decoded.filter { record in
                if let bundleID = record.bundleIdentifier, Self.excludedBundleIdentifiers.contains(bundleID) {
                    return false
                }
                return true
            }
        } else {
            pinnedRecords = []
        }
    }

    private func savePinnedRecords() {
        if let data = try? JSONEncoder().encode(pinnedRecords) {
            userDefaults.set(data, forKey: DefaultsKey.pinnedApps)
        }
    }

    private func runningApplication(for item: DockAppItem) -> NSRunningApplication? {
        if let pid = item.processIdentifier,
           let app = NSRunningApplication(processIdentifier: pid),
           !app.isTerminated {
            return app
        }
        if let bundleID = item.bundleIdentifier {
            return NSWorkspace.shared.runningApplications.first {
                $0.bundleIdentifier == bundleID && !$0.isTerminated
            }
        }
        return NSWorkspace.shared.runningApplications.first {
            $0.bundleURL?.standardizedFileURL == item.bundleURL.standardizedFileURL && !$0.isTerminated
        }
    }

    private func isExcludedAppURL(_ url: URL) -> Bool {
        let normalized = url.standardizedFileURL
        if normalized.lastPathComponent.lowercased() == "finder.app" {
            return true
        }
        if let selfURL = Bundle.main.bundleURL.standardizedFileURL as URL?, normalized == selfURL {
            return true
        }
        if let bundleID = Bundle(url: normalized)?.bundleIdentifier,
           Self.excludedBundleIdentifiers.contains(bundleID) {
            return true
        }
        return false
    }

    private func appDisplayName(for url: URL, runningApp: NSRunningApplication?) -> String {
        if let localized = runningApp?.localizedName, !localized.isEmpty {
            return localized
        }
        if let bundle = Bundle(url: url) {
            if let displayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !displayName.isEmpty {
                return displayName
            }
            if let bundleName = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String, !bundleName.isEmpty {
                return bundleName
            }
        }
        return url.deletingPathExtension().lastPathComponent
    }

    private func appIcon(for url: URL, runningApp: NSRunningApplication?) -> NSImage {
        let key = url.standardizedFileURL.path
        if let cached = iconCache[key] {
            return cached
        }
        let image = runningApp?.icon ?? NSWorkspace.shared.icon(forFile: key)
        image.size = NSSize(width: 128, height: 128)
        iconCache[key] = image
        return image
    }
}
