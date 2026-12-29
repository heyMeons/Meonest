import SwiftUI

extension DockStripView {
    func trashChip(hovered: Bool) -> some View {
        let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        let canPinDownloads: Bool = {
            guard let downloadsURL else { return false }
            return !pinnedFolderStore.contains(downloadsURL.path)
        }()
        let hasPinnedFolders = !pinnedFolderStore.folderPaths.isEmpty
        let swapTitle: String? = hasPinnedFolders
            ? (settingsStore.trashBeforeFolders ? "将废纸篓移至文件夹右侧" : "将废纸篓移至文件夹左侧")
            : nil

        return TrashChip(
            isFull: trashStore.isFull,
            isDropTargeted: externalDropTarget == .trash,
            // While a volume is dragged over the bar the Trash offers to eject it, as on the native Dock.
            showsEject: externalDropHoverActive && StripFileDropDelegate.DragPasteboardInspector.ejectsVolumes(),
            scale: dockScale,
            hoverStyle: hoverStyle,
            isHovered: hovered,
            menuItems: TrashMenuPlan.items(status: trashStore.status, isEmptying: trashStore.isEmptying),
            onTap: { trashChipTapped() },
            onOpen: { TrashStateStore.openTrashWindow(runtime: runtime, store: trashStore) },
            onEmpty: { trashStore.emptyTrash() },
            onPinDownloads: canPinDownloads ? {
                if let downloadsURL {
                    pinnedFolderStore.add(downloadsURL.path)
                }
            } : nil,
            onAddFolder: onAddFolder,
            swapTrashFolderOrderTitle: swapTitle,
            onSwapTrashFolderOrder: hasPinnedFolders ? {
                settingsStore.setTrashBeforeFolders(!settingsStore.trashBeforeFolders)
            } : nil,
            onOpenLayoutSettings: onOpenAppearanceSettings
        )
    }

    /// A click opens the Trash popup — MeonBar's own panel, so no Finder window is opened,
    /// closed or minimized by the click. Same anchoring as the shelf, on `trashFrame`.
    func trashChipTapped() {
        guard trashFrame != .zero, stripRootScreenRect != .zero else { return }
        onTrashPopupToggle(stripFrameToScreen(trashFrame))
    }
}
