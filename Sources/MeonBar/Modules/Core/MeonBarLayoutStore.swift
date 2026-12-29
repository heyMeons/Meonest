import Combine
import Foundation
import MeonBarModulesCore

@MainActor
final class MeonBarLayoutStore: ObservableObject {
    @Published var config: MeonBarLayoutConfig {
        didSet {
            if suppressImmediateSave {
                scheduleDebouncedSave()
            } else {
                pendingSaveTask?.cancel()
                pendingSaveTask = nil
                saveNow()
            }
        }
    }

    private let defaults: UserDefaults
    private var pendingSaveTask: Task<Void, Never>?
    private var suppressImmediateSave = false
    private static let key = "meonbar.layoutConfig.v2"
    private static let migratedActionMailKey = "meonbar.layoutConfig.migratedActionMail.v1"
    private static let sliderSaveDebounceNanoseconds: UInt64 = 150_000_000

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           var decoded = try? JSONDecoder().decode(MeonBarLayoutConfig.self, from: data) {
            if !defaults.bool(forKey: Self.migratedActionMailKey) {
                defaults.set(true, forKey: Self.migratedActionMailKey)
                if !decoded.isWidgetEnabled(.actionMail) {
                    decoded.moveWidget(.actionMail, to: .right, at: 0)
                    decoded.setWidget(.actionMail, enabled: true)
                    if let migratedData = try? JSONEncoder().encode(decoded) {
                        defaults.set(migratedData, forKey: Self.key)
                    }
                }
            }
            self.config = decoded
        } else {
            defaults.set(true, forKey: Self.migratedActionMailKey)
            self.config = .default
        }
    }

    func zone(of widget: MeonWidgetID) -> MeonWidgetZone {
        config.zone(of: widget)
    }

    func zone(of slot: MeonDockSlotItem) -> MeonWidgetZone {
        config.zone(of: slot)
    }

    func isWidgetEnabled(_ widget: MeonWidgetID) -> Bool {
        config.isWidgetEnabled(widget)
    }

    func setWidget(_ widget: MeonWidgetID, enabled: Bool) {
        var next = config
        next.setWidget(widget, enabled: enabled)
        config = next
    }

    func moveWidget(_ widget: MeonWidgetID, to targetZone: MeonWidgetZone, at index: Int? = nil) {
        var next = config
        next.moveWidget(widget, to: targetZone, at: index)
        guard next != config else { return }
        config = next
    }

    func reorderWidget(_ widget: MeonWidgetID, relativeTo target: MeonWidgetID, after: Bool) {
        var next = config
        next.reorderWidget(widget, relativeTo: target, after: after)
        guard next != config else { return }
        config = next
    }

    func moveSlot(_ slot: MeonDockSlotItem, to targetZone: MeonWidgetZone, at index: Int? = nil) {
        var next = config
        next.moveSlot(slot, to: targetZone, at: index)
        guard next != config else { return }
        config = next
    }

    func reorderSlot(_ slot: MeonDockSlotItem, relativeTo target: MeonDockSlotItem, after: Bool) {
        var next = config
        next.reorderSlot(slot, relativeTo: target, after: after)
        guard next != config else { return }
        config = next
    }

    func reconcilePinnedFolders(_ folderPaths: [String], trashBeforeFoldersHint: Bool = false) {
        var next = config
        next.reconcilePinnedFolders(folderPaths, trashBeforeFoldersHint: trashBeforeFoldersHint)
        guard next != config else { return }
        config = next
    }

    func resolvedSlots(
        for zone: MeonWidgetZone,
        folderPaths: [String],
        trashBeforeFoldersHint: Bool = false,
        onlyVisible: Bool,
        showShelf: Bool,
        showTrash: Bool
    ) -> [MeonDockSlotItem] {
        var working = config
        working.reconcilePinnedFolders(folderPaths, trashBeforeFoldersHint: trashBeforeFoldersHint)
        let raw = zone == .left ? working.leftSlotOrder : working.rightSlotOrder
        guard onlyVisible else { return raw }
        return raw.filter { slot in
            switch slot {
            case let .widget(w): return working.isWidgetEnabled(w)
            case .shelf: return showShelf
            case .folder: return true
            case .trash: return showTrash
            }
        }
    }

    func setHoverMagnificationEnabled(_ enabled: Bool) {
        guard config.hoverMagnificationEnabled != enabled else { return }
        var next = config
        next.hoverMagnificationEnabled = enabled
        config = next
    }

    func setHoverMaxIconSize(_ value: Double) {
        let clamped = MeonBarLayoutConfig.clampHoverMaxIconSize(value)
        guard abs(clamped - config.hoverMaxIconSize) > 0.25 else { return }
        var next = config
        next.hoverMaxIconSize = clamped
        suppressImmediateSave = true
        config = next
        suppressImmediateSave = false
    }

    func setAutoPopupLiveAlerts(_ enabled: Bool) {
        var next = config
        next.autoPopupLiveAlerts = enabled
        config = next
    }

    func setAutoPopupDurationSeconds(_ seconds: Int) {
        var next = config
        next.autoPopupDurationSeconds = MeonBarLayoutConfig.clampDuration(seconds)
        config = next
    }

    func setRandomizeProgressEffect(_ enabled: Bool) {
        var next = config
        next.randomizeProgressEffect = enabled
        config = next
    }

    func setProgressEffect(_ effect: MeonTaskProgressEffect) {
        var next = config
        next.progressEffect = effect
        config = next
    }

    func setDockIconEffect(_ effect: MeonTaskProgressEffect) {
        var next = config
        next.dockIconEffect = effect
        config = next
    }

    func setSurfaceMaterial(_ material: MeonSurfaceMaterial) {
        var next = config
        next.surfaceMaterial = material
        config = next
    }

    func setGlassDegree(_ value: Double) {
        let clamped = MeonBarLayoutConfig.clampDegree(value)
        guard abs(clamped - config.glassDegree) > 0.0005 else { return }
        var next = config
        next.glassDegree = clamped
        suppressImmediateSave = true
        config = next
        suppressImmediateSave = false
    }

    func setGlassTint(_ value: Double) {
        let clamped = MeonBarLayoutConfig.clampTint(value)
        guard abs(clamped - config.glassTint) > 0.0005 else { return }
        var next = config
        next.glassTint = clamped
        suppressImmediateSave = true
        config = next
        suppressImmediateSave = false
    }

    func isAgentEnabled(_ agent: MeonAgentID) -> Bool {
        config.isAgentEnabled(agent)
    }

    func setAgent(_ agent: MeonAgentID, enabled: Bool) {
        var next = config
        var set = Set(next.enabledAgentIDs)
        if enabled { set.insert(agent.rawValue) } else { set.remove(agent.rawValue) }
        next.enabledAgentIDs = MeonAgentID.allCases.map(\.rawValue).filter { set.contains($0) }
        config = next
    }

    func isInlineApprovalEnabled(_ agent: MeonAgentID) -> Bool {
        config.isInlineApprovalEnabled(agent)
    }

    func setInlineApproval(_ agent: MeonAgentID, enabled: Bool) {
        var next = config
        var set = Set(next.inlineApprovalAgentIDs)
        if enabled { set.insert(agent.rawValue) } else { set.remove(agent.rawValue) }
        next.inlineApprovalAgentIDs = MeonAgentID.allCases.map(\.rawValue).filter { set.contains($0) }
        config = next
    }

    func setHookSocketEnabled(_ enabled: Bool) {
        var next = config
        next.hookSocketEnabled = enabled
        config = next
    }

    func resetToDefault() {
        config = .default
    }

    func resetAppearanceAndEffectsToDefault() {
        let defaults = MeonBarLayoutConfig.default
        var next = config
        next.surfaceMaterial = defaults.surfaceMaterial
        next.glassDegree = defaults.glassDegree
        next.glassTint = defaults.glassTint
        next.hoverMagnificationEnabled = defaults.hoverMagnificationEnabled
        next.hoverMaxIconSize = defaults.hoverMaxIconSize
        next.randomizeProgressEffect = defaults.randomizeProgressEffect
        next.progressEffect = defaults.progressEffect
        next.dockIconEffect = defaults.dockIconEffect
        config = next
    }

    func resetWidgetLayoutToDefault() {
        let defaults = MeonBarLayoutConfig.default
        var next = config
        next.leftWidgets = defaults.leftWidgets
        next.rightWidgets = defaults.rightWidgets
        next.leftZoneOrder = defaults.leftZoneOrder
        next.rightZoneOrder = defaults.rightZoneOrder
        next.leftSlotOrder = defaults.leftSlotOrder
        next.rightSlotOrder = defaults.rightSlotOrder
        config = next
    }

    func flushPendingSave() {
        guard pendingSaveTask != nil else { return }
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        saveNow()
    }

    private func scheduleDebouncedSave() {
        pendingSaveTask?.cancel()
        pendingSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.sliderSaveDebounceNanoseconds)
            guard !Task.isCancelled, let self else { return }
            self.pendingSaveTask = nil
            self.saveNow()
        }
    }

    private func saveNow() {
        if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
