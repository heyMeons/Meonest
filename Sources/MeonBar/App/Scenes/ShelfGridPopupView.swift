import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
private final class ShelfPopupModel: ObservableObject {
    @Published private(set) var entries: [FolderContentsLoader.Entry] = []
    @Published private(set) var didFirstLoad = false

    private var generation = 0
    private static let reloadQueue = DispatchQueue(label: "local.meon.meonbar.shelf-popup-reload",
                                                   qos: .userInitiated)

    func reload(paths: [String]) {
        generation += 1
        let expected = generation
        if paths.isEmpty {
            if !entries.isEmpty { entries = [] }
            if !didFirstLoad { didFirstLoad = true }
            return
        }
        Self.reloadQueue.async { [weak self] in
            let loaded = FolderContentsLoader.entries(forPaths: paths)
            Task { @MainActor [weak self] in
                guard let self, self.generation == expected else { return }
                if loaded != self.entries { self.entries = loaded }
                if !self.didFirstLoad { self.didFirstLoad = true }
            }
        }
    }
}

/// The shelf's popup: the parked files in the same chrome and cells as the folder popup
/// (`StackPopupChrome` / `FolderGridCell`), but with no drill-in, no 「Open in Finder」 tail cell and
/// no directory watcher — the source is `ShelfStore`'s path list (newest first; pruned by the
/// coordinator before the popup shows). Cells drag out as real files; their menu adds
/// 「Remove from Shelf」, and trashing one removes it from the shelf too.
struct ShelfGridPopupView: View {
    @ObservedObject var shelfStore: ShelfStore
    let context: StackPopupContext
    /// Explicit, no default: every panel is its own hosting root (`AGENTS.md` no-default rule).
    let usesLiquidGlass: Bool
    var onClosePopup: () -> Void = {}
    var onContentResize: (CGSize) -> Void = { _ in }
    var onPinFolder: ((URL) -> Void)?
    var isFolderPinned: ((URL) -> Bool)?

    @StateObject private var model = ShelfPopupModel()
    @State private var animatesGridChanges = false

    var body: some View {
        let entries = model.entries
        let pendingInitialLoad = !model.didFirstLoad && !shelfStore.itemPaths.isEmpty
        let note = pendingInitialLoad ? nil : Self.note(for: entries)
        let effectiveCount = pendingInitialLoad ? shelfStore.itemPaths.count : entries.count
        // An empty shelf is the status line alone: no row of blank cells under it.
        let layout = effectiveCount == 0
            ? StackGridLayout.Result(columns: StackGridLayout.noteMinColumns, visibleRows: 0, scrolls: false)
            : StackGridLayout.resolve(cellCount: effectiveCount, limits: context.limits, hasNote: note != nil)

        StackPopupChrome(title: String(localized: "Shelf"),
                         note: note,
                         layout: layout,
                         plate: .stack,
                         usesLiquidGlass: usesLiquidGlass,
                         appearance: .followsAppearance,
                         arrow: context.arrow,
                         onPanelSizeChange: onContentResize,
                         gridAnimation: animatesGridChanges ? .easeInOut(duration: DrawerAnimation.duration) : nil,
                         gridAnimationKey: entries.map(\.url.path)) {
            ForEach(entries, id: \.url) { entry in
                FolderGridCell(iconPath: entry.isAccessible ? entry.url.path : nil,
                               staticIcon: entry.isAccessible ? nil : Self.inaccessibleIcon,
                               label: entry.name,
                               preview: entry.isAccessible && !entry.isDirectory ? .init(stamp: entry.dateModified) : nil,
                               dragURL: entry.isAccessible ? entry.url : nil,
                               contextMenu: { cellMenu(for: entry) }) {
                    // The shelf never drills in: a click opens (a folder opens in Finder).
                    NSWorkspace.shared.open(entry.url)
                    onClosePopup()
                }
            }
        }
        .onAppear {
            model.reload(paths: shelfStore.itemPaths)
            if model.didFirstLoad { animatesGridChanges = true }
        }
        .onChange(of: shelfStore.itemPaths) { paths in
            model.reload(paths: paths)
        }
        .onChange(of: model.didFirstLoad) { loaded in
            guard loaded else { return }
            DispatchQueue.main.async { animatesGridChanges = true }
        }
    }

    private static func note(for entries: [FolderContentsLoader.Entry]) -> String? {
        if entries.isEmpty { return String(localized: "Drag files here to park them") }
        // Kept, not pruned: the file exists but its folder's privacy permission is missing.
        if entries.contains(where: { !$0.isAccessible }) {
            return String(localized: "Some items can’t be accessed. Allow Meonest to access their folder in your Mac’s privacy settings.")
        }
        return nil
    }

    private static let inaccessibleIcon = NSWorkspace.shared.icon(for: .data)

    private func cellMenu(for entry: FolderContentsLoader.Entry) -> NSMenu {
        let canPin = entry.isDirectory && !(isFolderPinned?(entry.url) ?? true)
        let path = entry.url.path
        return FileItemMenuBuilder.menu(for: .init(
            url: entry.url,
            isDirectory: entry.isDirectory,
            closePopup: onClosePopup,
            pinFolder: canPin ? { onPinFolder?(entry.url) } : nil,
            removeFromShelf: { shelfStore.remove(path) },
            onTrashed: { shelfStore.remove(path) }
        ))
    }
}
