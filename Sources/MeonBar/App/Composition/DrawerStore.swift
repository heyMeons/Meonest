import Foundation
import os

@MainActor
final class DrawerStore: ObservableObject {
    @Published private(set) var bundleIDs: [String] = []
    private let key = "drawerBundleIDs"
    private static let legacyFavoriteKey = "launchFavoriteBundleIDs"
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "local.meon.meonbar", category: "drawer-store")

    /// 2026-12-25 抽屉功能下线：运行中的应用一律直接出现在底栏中段（原生 Dock 式，退出即消失）。
    /// 此前持久化的 `drawerBundleIDs` 会把已登记应用从任务条投影里过滤掉，而抽屉入口又无法点开，
    /// 所以启动时清空并删除旧 key，此后 store 恒为空、`add` 不再写入。
    nonisolated static let isRetired = true

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let legacy = defaults.stringArray(forKey: key) ?? []
        let favorites = defaults.stringArray(forKey: Self.legacyFavoriteKey) ?? []
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: Self.legacyFavoriteKey)
        if !legacy.isEmpty || !favorites.isEmpty {
            logger.info("drawer retired: released \(legacy.count) drawer + \(favorites.count) legacy favorite entries back to the strip")
        }
        bundleIDs = []
    }

    func contains(_ id: String) -> Bool { bundleIDs.contains(id) }

    func add(_ id: String) {
        // Drawer retired: nothing is stashed any more.
        guard !Self.isRetired else { return }
        guard !id.isEmpty, !bundleIDs.contains(id) else { return }
        bundleIDs.append(id)
        persist()
    }

    func remove(_ id: String) {
        bundleIDs.removeAll { $0 == id }
        persist()
    }

    private func persist() {
        defaults.set(bundleIDs, forKey: key)
    }
}
