import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class DockBarInteractionState: ObservableObject {
    @Published var hoveredItemID: String?
    @Published var isDockDropTargeted = false
    @Published var draggingItemID: String?
}

@MainActor
private final class DockIconDropState: ObservableObject {
    @Published var isDropTargeted = false
}

struct DockIconView: View {
    let item: DockAppItem
    let iconSize: CGFloat
    let theme: DockTheme
    let indicatorStyle: DockIndicatorStyle
    let scale: CGFloat
    let liftOffset: CGFloat
    let isHovered: Bool
    let isBeingDragged: Bool
    let onHoverChanged: (Bool) -> Void
    let dockManager: DockManager
    let interaction: DockBarInteractionState

    @StateObject private var dropState = DockIconDropState()

    private var isDropTargeted: Bool {
        dropState.isDropTargeted
    }

    private var effectiveScale: CGFloat {
        if isBeingDragged { return 1.0 }
        return isDropTargeted ? max(scale, 1.2) : scale
    }

    private var effectiveLift: CGFloat {
        if isBeingDragged { return 0 }
        return isDropTargeted ? min(liftOffset, -5) : liftOffset
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: max(10, iconSize * 0.28), style: .continuous)
                        .fill(Color.accentColor.opacity(0.26))
                        .overlay(
                            RoundedRectangle(cornerRadius: max(10, iconSize * 0.28), style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.95), lineWidth: 2)
                        )
                        .frame(width: iconSize + 10, height: iconSize + 10)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }

                Image(nsImage: item.icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: iconSize, height: iconSize)
                    .shadow(
                        color: .black.opacity(isHovered || isDropTargeted ? 0.35 : 0.18),
                        radius: isHovered || isDropTargeted ? 6 : 2,
                        y: isHovered || isDropTargeted ? 4 : 1
                    )
            }
            .opacity(isBeingDragged ? 0.35 : 1.0)
            .scaleEffect(effectiveScale, anchor: .bottom)
            .offset(y: effectiveLift)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: effectiveScale)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: isDropTargeted)
            .animation(.easeInOut(duration: 0.14), value: isBeingDragged)

            // Subtle running indicator below the icon
            runningIndicatorView
        }
        .frame(width: iconSize + 8)
        .overlay(alignment: .top) {
            if (isHovered || isDropTargeted) && !isBeingDragged && interaction.draggingItemID == nil {
                Text(isDropTargeted ? "Mit \(item.name) öffnen" : item.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5)
                            )
                    )
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                    .offset(y: -(max(26, iconSize * 0.28 + 15)))
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            if interaction.draggingItemID != nil && NSEvent.pressedMouseButtons == 0 {
                interaction.draggingItemID = nil
            }
            onHoverChanged(hovering)
        }
        .onTapGesture {
            dockManager.openOrActivate(item)
        }
        .onDrag {
            interaction.hoveredItemID = nil
            interaction.draggingItemID = item.id
            return NSItemProvider(object: item.id as NSString)
        }
        .onDrop(
            of: [UTType.fileURL, UTType.plainText],
            delegate: DockIconDropDelegate(
                targetItem: item,
                dockManager: dockManager,
                interaction: interaction,
                dropState: dropState
            )
        )
        .contextMenu {
            Button(item.isPinned ? "Aus dem Dock entfernen" : "Im Dock behalten") {
                dockManager.togglePin(item)
            }

            if item.isRunning {
                Divider()

                Button("Beenden") {
                    dockManager.terminateApp(item)
                }

                Button("Sofort beenden", role: .destructive) {
                    dockManager.forceTerminateApp(item)
                }
            }
        }
    }

    @ViewBuilder
    private var runningIndicatorView: some View {
        let color = theme.indicatorColor(isActive: item.isActive)
        let glow = item.isActive ? theme.indicatorGlowColor : .clear

        switch indicatorStyle {
        case .dot:
            Circle()
                .fill(color)
                .frame(width: 4, height: 4)
                .shadow(color: glow, radius: 2.5)
                .opacity(item.isRunning ? 1 : 0)
        case .pill:
            Capsule(style: .continuous)
                .fill(color)
                .frame(width: item.isActive ? 14 : 8, height: 3.5)
                .shadow(color: glow, radius: 3)
                .opacity(item.isRunning ? 1 : 0)
                .animation(.easeInOut(duration: 0.18), value: item.isActive)
        case .none:
            Color.clear
                .frame(width: 4, height: 2)
        }
    }
}

private struct DockIconDropDelegate: DropDelegate {
    let targetItem: DockAppItem
    let dockManager: DockManager
    let interaction: DockBarInteractionState
    let dropState: DockIconDropState

    func validateDrop(info: DropInfo) -> Bool {
        if interaction.draggingItemID != nil {
            return true
        }
        return info.hasItemsConforming(to: [UTType.fileURL])
    }

    func dropEntered(info: DropInfo) {
        if let draggedID = interaction.draggingItemID {
            guard draggedID != targetItem.id else { return }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                dockManager.reorderItem(fromID: draggedID, toID: targetItem.id)
            }
        } else if info.hasItemsConforming(to: [UTType.fileURL]) {
            dropState.isDropTargeted = true
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        if interaction.draggingItemID != nil {
            return DropProposal(operation: .move)
        }
        if info.hasItemsConforming(to: [UTType.fileURL]) {
            dropState.isDropTargeted = true
            return DropProposal(operation: .copy)
        }
        return DropProposal(operation: .forbidden)
    }

    func dropExited(info: DropInfo) {
        dropState.isDropTargeted = false
    }

    func performDrop(info: DropInfo) -> Bool {
        dropState.isDropTargeted = false

        if interaction.draggingItemID != nil {
            interaction.draggingItemID = nil
            return true
        }

        let providers = info.itemProviders(for: [UTType.fileURL])
        guard !providers.isEmpty else { return false }

        DropURLResolver.extractFileURLs(from: providers) { urls in
            guard !urls.isEmpty else { return }

            let allAreAppBundles = urls.allSatisfy { dockManager.isApplicationBundle($0) }
            if allAreAppBundles {
                for appURL in urls {
                    dockManager.pinApp(
                        at: appURL,
                        insertingBefore: targetItem.isPinned ? targetItem.id : nil
                    )
                }
            } else {
                dockManager.openFiles(urls, with: targetItem)
            }
        }
        return true
    }
}
