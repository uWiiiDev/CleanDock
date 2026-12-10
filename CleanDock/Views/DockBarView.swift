import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DockBarView: View {
    @ObservedObject var dockManager: DockManager
    let onOpenSettings: @MainActor () -> Void

    @StateObject private var interaction = DockBarInteractionState()

    private var allItems: [DockAppItem] {
        dockManager.allItems
    }

    private var iconSize: CGFloat {
        dockManager.iconSize
    }

    var body: some View {
        HStack(spacing: 6) {
            if allItems.isEmpty {
                emptyPlaceholder
            } else {
                ForEach(dockManager.pinnedItems) { item in
                    iconView(for: item)
                }

                if !dockManager.pinnedItems.isEmpty && !dockManager.runningOnlyItems.isEmpty {
                    dividerView
                }

                ForEach(dockManager.runningOnlyItems) { item in
                    iconView(for: item)
                }
            }
        }
        .padding(.horizontal, DockLayout.barHorizontalPadding)
        .padding(.vertical, DockLayout.barVerticalPadding)
        .background {
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                .clipShape(RoundedRectangle(cornerRadius: DockLayout.cornerRadius, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: DockLayout.cornerRadius, style: .continuous)
                .strokeBorder(
                    interaction.isDockDropTargeted ? Color.accentColor.opacity(0.85) : Color.white.opacity(0.22),
                    lineWidth: interaction.isDockDropTargeted ? 2 : 0.75
                )
        }
        .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 6)
        .contextMenu {
            Button("CleanDock-Einstellungen…") {
                onOpenSettings()
            }
            Button("App hinzufügen…") {
                dockManager.presentAddAppPanel()
            }
            Divider()
            Button("CleanDock beenden") {
                NSApplication.shared.terminate(nil)
            }
        }
        .onDrop(
            of: [UTType.fileURL, UTType.plainText],
            delegate: DockBarDropDelegate(dockManager: dockManager, interaction: interaction)
        )
        .onHover { _ in
            if interaction.draggingItemID != nil && NSEvent.pressedMouseButtons == 0 {
                interaction.draggingItemID = nil
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: allItems.map(\.id))
        .animation(.easeInOut(duration: 0.16), value: interaction.isDockDropTargeted)
        .padding(.top, DockLayout.topHeadroom(for: iconSize))
        .padding(.horizontal, DockLayout.sidePadding)
        .padding(.bottom, DockLayout.bottomMargin)
        .fixedSize()
    }

    private var emptyPlaceholder: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.app")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
            Text("Apps hierher ziehen")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .frame(height: iconSize + 8)
    }

    private var dividerView: some View {
        RoundedRectangle(cornerRadius: 0.5)
            .fill(Color.primary.opacity(0.22))
            .frame(width: 1, height: max(24, iconSize * 0.72))
            .padding(.horizontal, 5)
            .padding(.bottom, 6)
    }

    @ViewBuilder
    private func iconView(for item: DockAppItem) -> some View {
        let index = allItems.firstIndex(where: { $0.id == item.id }) ?? 0
        let hoveredIndex = interaction.draggingItemID == nil
            ? interaction.hoveredItemID.flatMap { id in allItems.firstIndex(where: { $0.id == id }) }
            : nil

        let scale = scaleForIcon(at: index, hoveredIndex: hoveredIndex)
        let lift = liftForIcon(at: index, hoveredIndex: hoveredIndex)

        DockIconView(
            item: item,
            iconSize: iconSize,
            scale: scale,
            liftOffset: lift,
            isHovered: interaction.hoveredItemID == item.id,
            isBeingDragged: interaction.draggingItemID == item.id,
            onHoverChanged: { hovering in
                withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                    if hovering {
                        interaction.hoveredItemID = item.id
                    } else if interaction.hoveredItemID == item.id {
                        interaction.hoveredItemID = nil
                    }
                }
            },
            dockManager: dockManager,
            interaction: interaction
        )
        .zIndex(interaction.hoveredItemID == item.id ? 10 : 1)
    }

    private func scaleForIcon(at index: Int, hoveredIndex: Int?) -> CGFloat {
        guard let hoveredIndex else { return 1.0 }
        let distance = abs(index - hoveredIndex)
        switch distance {
        case 0: return 1.28
        case 1: return 1.12
        default: return 1.0
        }
    }

    private func liftForIcon(at index: Int, hoveredIndex: Int?) -> CGFloat {
        guard let hoveredIndex else { return 0 }
        let distance = abs(index - hoveredIndex)
        switch distance {
        case 0: return -6
        case 1: return -2
        default: return 0
        }
    }
}

private struct DockBarDropDelegate: DropDelegate {
    let dockManager: DockManager
    let interaction: DockBarInteractionState

    func validateDrop(info: DropInfo) -> Bool {
        if interaction.draggingItemID != nil {
            return true
        }
        return info.hasItemsConforming(to: [UTType.fileURL])
    }

    func dropEntered(info: DropInfo) {
        if interaction.draggingItemID == nil && info.hasItemsConforming(to: [UTType.fileURL]) {
            interaction.isDockDropTargeted = true
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        if interaction.draggingItemID != nil {
            return DropProposal(operation: .move)
        }
        if info.hasItemsConforming(to: [UTType.fileURL]) {
            interaction.isDockDropTargeted = true
            return DropProposal(operation: .copy)
        }
        return DropProposal(operation: .forbidden)
    }

    func dropExited(info: DropInfo) {
        interaction.isDockDropTargeted = false
    }

    func performDrop(info: DropInfo) -> Bool {
        interaction.isDockDropTargeted = false

        if interaction.draggingItemID != nil {
            interaction.draggingItemID = nil
            return true
        }

        let providers = info.itemProviders(for: [UTType.fileURL])
        guard !providers.isEmpty else { return false }

        DropURLResolver.extractFileURLs(from: providers) { urls in
            for url in urls where dockManager.isApplicationBundle(url) {
                dockManager.pinApp(at: url)
            }
        }
        return true
    }
}
