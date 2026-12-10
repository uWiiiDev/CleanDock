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

    private var theme: DockTheme {
        dockManager.theme
    }

    private var dockShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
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
        .padding(.horizontal, theme.horizontalPadding)
        .padding(.vertical, DockLayout.barVerticalPadding)
        .background {
            ZStack {
                if theme.usesVisualEffect {
                    VisualEffectView(
                        material: theme.visualEffectMaterial,
                        blendingMode: .behindWindow,
                        state: .active,
                        appearanceName: theme.forcedAppearance
                    )
                }
                theme.backgroundTintGradient
            }
            .clipShape(dockShape)
        }
        .overlay {
            if interaction.isDockDropTargeted {
                dockShape
                    .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 2)
            } else {
                dockShape
                    .strokeBorder(theme.borderGradient, lineWidth: theme.borderLineWidth)
            }
        }
        .shadow(color: theme.shadowColor, radius: theme.shadowRadius, x: 0, y: 6)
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
        .animation(.easeInOut(duration: 0.18), value: theme)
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
                .foregroundStyle(theme == .frostedLight ? Color.black.opacity(0.6) : Color.secondary)
            Text("Apps hierher ziehen")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme == .frostedLight ? Color.black.opacity(0.65) : Color.secondary)
        }
        .padding(.horizontal, 12)
        .frame(height: iconSize + 8)
    }

    private var dividerView: some View {
        RoundedRectangle(cornerRadius: 0.5)
            .fill(theme.dividerColor)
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
            theme: theme,
            indicatorStyle: dockManager.indicatorStyle,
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
        let style = dockManager.magnificationStyle
        let distance = abs(index - hoveredIndex)
        switch distance {
        case 0: return style.primaryScale
        case 1: return style.neighborScale
        default: return 1.0
        }
    }

    private func liftForIcon(at index: Int, hoveredIndex: Int?) -> CGFloat {
        guard let hoveredIndex else { return 0 }
        let style = dockManager.magnificationStyle
        let distance = abs(index - hoveredIndex)
        switch distance {
        case 0: return style.primaryLift
        case 1: return style.neighborLift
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
