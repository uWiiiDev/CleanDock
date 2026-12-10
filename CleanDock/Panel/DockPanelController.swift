import AppKit
import Combine
import QuartzCore
import SwiftUI

enum DockLayout {
    static let cornerRadius: CGFloat = 18
    static let bottomMargin: CGFloat = 8
    static let sidePadding: CGFloat = 20
    static let barHorizontalPadding: CGFloat = 12
    static let barVerticalPadding: CGFloat = 8

    static func topHeadroom(for iconSize: CGFloat) -> CGFloat {
        max(36, ceil(iconSize * 0.35) + 26)
    }
}

/// Manages lifecycle, dynamic sizing, bottom-center positioning, and optional auto-hide
/// with bottom-edge mouse reveal for `DockPanel`.
@MainActor
final class DockPanelController {
    private let dockManager: DockManager
    private let panel: DockPanel
    private let hostingView: NSHostingView<DockBarView>
    private var cancellables: Set<AnyCancellable> = []
    private var notificationObservers: [NSObjectProtocol] = []

    // Auto-hide state
    private let bottomEdgeTriggerHeight: CGFloat = 6
    private var visiblePanelFrame: NSRect = .zero
    private var isHiddenByAutoHide = false
    private var hideWorkItem: DispatchWorkItem?
    private var mousePollTimer: Timer?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?

    init(dockManager: DockManager, onOpenSettings: @escaping @MainActor () -> Void) {
        self.dockManager = dockManager

        let rootView = DockBarView(dockManager: dockManager, onOpenSettings: onOpenSettings)
        self.hostingView = NSHostingView(rootView: rootView)
        self.hostingView.translatesAutoresizingMaskIntoConstraints = true
        self.hostingView.autoresizingMask = [.width, .height]

        self.panel = DockPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 108))
        self.panel.contentView = hostingView

        observeChanges()
        updatePanelFrame(animated: false)
        configureAutoHideMonitoring(enabled: dockManager.autoHideCleanDock)
    }

    deinit {
        hideWorkItem?.cancel()
        mousePollTimer?.invalidate()
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
        for observer in notificationObservers {
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    func show() {
        updatePanelFrame(animated: false)
        panel.orderFrontRegardless()
        if dockManager.autoHideCleanDock {
            evaluateMousePosition()
        }
    }

    func hide() {
        panel.orderOut(nil)
    }

    func recenter() {
        updatePanelFrame(animated: true)
        if !isHiddenByAutoHide {
            panel.orderFrontRegardless()
        }
    }

    // MARK: - Observation

    private func observeChanges() {
        Publishers.CombineLatest(dockManager.$pinnedItems, dockManager.$runningOnlyItems)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in
                DispatchQueue.main.async {
                    self?.updatePanelFrame(animated: false)
                }
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3(
            dockManager.$iconSize,
            dockManager.$theme,
            dockManager.$indicatorStyle
        )
        .dropFirst()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.updatePanelFrame(animated: false)
                // Briefly reveal the dock while adjusting appearance so changes are visible live.
                if self.dockManager.autoHideCleanDock {
                    self.revealDock(animated: true)
                    self.scheduleAutoHide()
                }
            }
        }
        .store(in: &cancellables)

        dockManager.$autoHideCleanDock
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                self?.configureAutoHideMonitoring(enabled: enabled)
            }
            .store(in: &cancellables)

        dockManager.$autoHideDelay
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.dockManager.autoHideCleanDock else { return }
                if !self.isHiddenByAutoHide && self.hideWorkItem != nil {
                    self.scheduleAutoHide()
                }
            }
            .store(in: &cancellables)

        let screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updatePanelFrame(animated: false)
            }
        }
        notificationObservers.append(screenObserver)

        let spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updatePanelFrame(animated: false)
                if !self.isHiddenByAutoHide {
                    self.panel.orderFrontRegardless()
                }
            }
        }
        notificationObservers.append(spaceObserver)
    }

    // MARK: - Auto-Hide Logic

    private func configureAutoHideMonitoring(enabled: Bool) {
        stopAutoHideMonitoring()

        guard enabled else {
            revealDock(animated: true)
            return
        }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateMousePosition()
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.evaluateMousePosition()
            }
            return event
        }

        // Lightweight fallback timer ensures bottom-edge reveal works reliably even during
        // Finder drag-and-drop sessions where mouse events may be consumed by the drag server.
        let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateMousePosition()
            }
        }
        timer.tolerance = 0.03
        mousePollTimer = timer

        evaluateMousePosition()
    }

    private func stopAutoHideMonitoring() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        mousePollTimer?.invalidate()
        mousePollTimer = nil

        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
    }

    private func evaluateMousePosition() {
        guard dockManager.autoHideCleanDock else { return }

        let mouse = NSEvent.mouseLocation
        let atBottomEdge = isMouseAtBottomEdge(mouse)
        let insideDock = !isHiddenByAutoHide && isMouseInsideDock(mouse)

        if atBottomEdge {
            cancelScheduledAutoHide()
            if isHiddenByAutoHide {
                revealDock(animated: true)
            }
        } else if insideDock {
            cancelScheduledAutoHide()
        } else if !isHiddenByAutoHide && hideWorkItem == nil {
            scheduleAutoHide()
        }
    }

    private func scheduleAutoHide() {
        cancelScheduledAutoHide()
        guard dockManager.autoHideCleanDock, !isHiddenByAutoHide else { return }

        let delay = dockManager.autoHideDelay
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hideWorkItem = nil
                guard self.dockManager.autoHideCleanDock, !self.isHiddenByAutoHide else { return }

                let mouse = NSEvent.mouseLocation
                if self.isMouseAtBottomEdge(mouse) || self.isMouseInsideDock(mouse) {
                    return
                }
                self.hideDock(animated: true)
            }
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func cancelScheduledAutoHide() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
    }

    private func revealDock(animated: Bool) {
        cancelScheduledAutoHide()
        let wasHidden = isHiddenByAutoHide
        isHiddenByAutoHide = false
        panel.ignoresMouseEvents = false

        let targetFrame = computeVisiblePanelFrame()
        if targetFrame != .zero {
            visiblePanelFrame = targetFrame
        }
        panel.orderFrontRegardless()

        guard animated && (wasHidden || panel.alphaValue < 0.99) else {
            if visiblePanelFrame != .zero {
                panel.setFrame(visiblePanelFrame, display: true)
            }
            panel.alphaValue = 1.0
            return
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.20
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            if visiblePanelFrame != .zero {
                panel.animator().setFrame(visiblePanelFrame, display: true)
            }
            panel.animator().alphaValue = 1.0
        }
    }

    private func hideDock(animated: Bool) {
        cancelScheduledAutoHide()
        isHiddenByAutoHide = true
        panel.ignoresMouseEvents = true

        let targetHiddenFrame = hiddenFrame(for: visiblePanelFrame)

        guard animated else {
            panel.setFrame(targetHiddenFrame, display: true)
            panel.alphaValue = 0.0
            return
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(targetHiddenFrame, display: true)
            panel.animator().alphaValue = 0.0
        }
    }

    // MARK: - Geometry Helpers

    private func targetScreen() -> NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }

    private func isMouseAtBottomEdge(_ mouse: NSPoint) -> Bool {
        guard let screen = targetScreen() else { return false }
        let withinX = mouse.x >= screen.frame.minX && mouse.x <= screen.frame.maxX
        let triggerTopY = max(screen.frame.minY, screen.visibleFrame.minY) + bottomEdgeTriggerHeight
        let withinY = mouse.y >= screen.frame.minY - 2 && mouse.y <= triggerTopY
        return withinX && withinY
    }

    private func isMouseInsideDock(_ mouse: NSPoint) -> Bool {
        guard visiblePanelFrame != .zero else { return false }
        return visiblePanelFrame.insetBy(dx: -8, dy: -8).contains(mouse)
    }

    private func hiddenFrame(for frame: NSRect) -> NSRect {
        NSRect(
            x: frame.origin.x,
            y: frame.origin.y - frame.height - 6,
            width: frame.width,
            height: frame.height
        )
    }

    private func computeVisiblePanelFrame() -> NSRect {
        guard let screen = targetScreen() else { return .zero }
        let visibleFrame = screen.visibleFrame

        hostingView.layoutSubtreeIfNeeded()
        let fittingSize = hostingView.fittingSize

        let maxAllowedWidth = max(220, visibleFrame.width - 16)
        let targetWidth = min(max(fittingSize.width, 180), maxAllowedWidth)
        let targetHeight = max(fittingSize.height, 96)

        // The SwiftUI root view includes `DockLayout.bottomMargin` (8 px) of transparent bottom padding
        // so the glass dock bar visually sits 8 px above `visibleFrame.minY` without clipping its shadow.
        let originX = floor(visibleFrame.midX - targetWidth / 2.0)
        let originY = floor(visibleFrame.minY)

        return NSRect(x: originX, y: originY, width: ceil(targetWidth), height: ceil(targetHeight))
    }

    private func updatePanelFrame(animated: Bool) {
        let newVisibleFrame = computeVisiblePanelFrame()
        guard newVisibleFrame != .zero else { return }
        visiblePanelFrame = newVisibleFrame

        let desiredFrame = isHiddenByAutoHide ? hiddenFrame(for: newVisibleFrame) : newVisibleFrame
        if panel.frame != desiredFrame {
            panel.setFrame(desiredFrame, display: true, animate: animated)
        }
    }
}
