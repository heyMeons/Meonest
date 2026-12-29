import AppKit
import MeonBarModulesCore
import SwiftUI

struct MeonDockSingleWidgetSlotView: View {
    let widgetID: MeonWidgetID
    let zone: MeonWidgetZone
    let zoneSiblings: [MeonDockSlotItem]
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let activePopupWidget: MeonWidgetID?
    let hoveredEntryID: String?
    let waveDriver: DockWaveMagnificationDriver?
    var onOpenLayoutSettings: (() -> Void)? = nil
    var onInlineWidthWillChange: (([String: CGFloat]) -> Void)? = nil
    let onToggleWidgetPopup: (MeonWidgetID, CGRect) -> Void

    @State private var widgetScreenRect: CGRect = .zero
    @State private var localHovered = false

    var body: some View {
        let chipKey = "meon-\(widgetID.rawValue)"
        let hovered = (hoveredEntryID == chipKey) || (hoveredEntryID == nil && localHovered)
        let isOpen = activePopupWidget == widgetID
        let tapAction: () -> Void = {
            onToggleWidgetPopup(widgetID, widgetScreenRect)
        }

        let base = chipContent(hovered: hovered, isOpen: isOpen, tapAction: tapAction)
            .nativeContextMenu {
                buildSlotContextMenu()
            }

        Group {
            if let waveDriver {
                base.dockWaveMagnification(
                    itemKey: chipKey,
                    driver: waveDriver,
                    layoutStore: layoutStore,
                    dockScale: dockScale
                )
            } else {
                base
            }
        }
        .background(
            GeometryReader { geo in
                let stripFrame = geo.frame(in: .named("strip"))
                Color.clear
                    .preference(key: MeonWidgetFramePreferenceKey.self, value: [chipKey: stripFrame])
                    .preference(key: StripHoverFramePreferenceKey.self, value: [chipKey: stripFrame])
            }
        )
        .background(ScreenRectReader { rect in
            widgetScreenRect = rect
        })
        .onHover { hovering in
            if !hovering {
                localHovered = false
                return
            }
            guard hoveredEntryID == nil else { return }
            localHovered = true
        }
    }

    @ViewBuilder
    private func chipContent(hovered: Bool, isOpen: Bool, tapAction: @escaping () -> Void) -> some View {
        switch widgetID {
        case .aiActivity:
            MeonAgentActivityChip(
                store: hub.agentActivityStore,
                layoutStore: layoutStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                onInlineWidthWillChange: onInlineWidthWillChange,
                onTap: tapAction
            )
        case .aiQuota:
            MeonAIQuotaChip(
                store: hub.aiQuotaStore,
                layoutStore: layoutStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                onTap: tapAction
            )
        case .actionMail:
            MeonActionMailChip(
                store: hub.actionMailStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                dockIconEffect: layoutStore.config.dockIconEffect,
                onTap: tapAction
            )
        case .systemMonitor:
            MeonSystemMonitorChip(
                store: hub.systemMonitorStore,
                layoutStore: layoutStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                onTap: tapAction
            )
        case .remoteSuite:
            MeonRemoteSuiteChip(
                store: hub.remoteSuiteStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                dockIconEffect: layoutStore.config.dockIconEffect,
                onTap: tapAction
            )
        }
    }

    private func buildSlotContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let slot = MeonDockSlotItem.widget(widgetID)

        let moveOppositeTitle = zone == .left ? "移至右侧" : "移至左侧"
        let moveItem = ClosureMenuItem(moveOppositeTitle) {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                layoutStore.moveSlot(slot, to: zone.opposite)
            }
        }
        moveItem.image = NSImage(
            systemSymbolName: zone == .left ? "arrow.right.to.line" : "arrow.left.to.line",
            accessibilityDescription: nil
        )
        menu.addItem(moveItem)

        if let idx = zoneSiblings.firstIndex(of: slot), zoneSiblings.count > 1 {
            if idx > 0 {
                let prevTarget = zoneSiblings[idx - 1]
                menu.addItem(ClosureMenuItem("向左移一位") {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        layoutStore.reorderSlot(slot, relativeTo: prevTarget, after: false)
                    }
                })
            }
            if idx + 1 < zoneSiblings.count {
                let nextTarget = zoneSiblings[idx + 1]
                menu.addItem(ClosureMenuItem("向右移一位") {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        layoutStore.reorderSlot(slot, relativeTo: nextTarget, after: true)
                    }
                })
            }
        }

        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("从底栏隐藏") {
            layoutStore.setWidget(widgetID, enabled: false)
        })

        if let onOpenLayoutSettings {
            menu.addItem(ClosureMenuItem("底栏布局…", handler: onOpenLayoutSettings))
        }
        return menu
    }
}

struct MeonLeftZoneView: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let activePopupWidget: MeonWidgetID?
    var hoveredEntryID: String? = nil
    var waveDriver: DockWaveMagnificationDriver? = nil
    var onOpenLayoutSettings: (() -> Void)? = nil
    let onToggleWidgetPopup: (MeonWidgetID, CGRect) -> Void
    var includesTrailingDivider: Bool = true

    init(
        hub: MeonBarHub,
        layoutStore: MeonBarLayoutStore,
        dockScale: CGFloat,
        usesLiquidGlass: Bool,
        activePopupWidget: MeonWidgetID?,
        hoveredEntryID: String? = nil,
        waveDriver: DockWaveMagnificationDriver? = nil,
        onOpenLayoutSettings: (() -> Void)? = nil,
        onToggleWidgetPopup: @escaping (MeonWidgetID, CGRect) -> Void,
        includesTrailingDivider: Bool = true
    ) {
        self.hub = hub
        self.layoutStore = layoutStore
        self.dockScale = dockScale
        self.usesLiquidGlass = usesLiquidGlass
        self.activePopupWidget = activePopupWidget
        self.hoveredEntryID = hoveredEntryID
        self.waveDriver = waveDriver
        self.onOpenLayoutSettings = onOpenLayoutSettings
        self.onToggleWidgetPopup = onToggleWidgetPopup
        self.includesTrailingDivider = includesTrailingDivider
    }

    init(
        hub: MeonBarHub,
        layoutStore: MeonBarLayoutStore,
        dockScale: CGFloat,
        usesLiquidGlass: Bool,
        activePopupWidget: MeonWidgetID?,
        hoveredEntryID: String? = nil,
        waveDriver: DockWaveMagnificationDriver? = nil,
        onOpenLayoutSettings: (() -> Void)? = nil,
        includesTrailingDivider: Bool,
        onToggleWidgetPopup: @escaping (MeonWidgetID, CGRect) -> Void
    ) {
        self.hub = hub
        self.layoutStore = layoutStore
        self.dockScale = dockScale
        self.usesLiquidGlass = usesLiquidGlass
        self.activePopupWidget = activePopupWidget
        self.hoveredEntryID = hoveredEntryID
        self.waveDriver = waveDriver
        self.onOpenLayoutSettings = onOpenLayoutSettings
        self.onToggleWidgetPopup = onToggleWidgetPopup
        self.includesTrailingDivider = includesTrailingDivider
    }

    var body: some View {
        MeonDockZoneContainerView(
            zone: .left,
            hub: hub,
            layoutStore: layoutStore,
            dockScale: dockScale,
            usesLiquidGlass: usesLiquidGlass,
            activePopupWidget: activePopupWidget,
            hoveredEntryID: hoveredEntryID,
            waveDriver: waveDriver,
            includesLeadingDivider: false,
            includesTrailingDivider: includesTrailingDivider,
            onOpenLayoutSettings: onOpenLayoutSettings,
            onToggleWidgetPopup: onToggleWidgetPopup
        )
    }
}

struct MeonRightZoneView: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let activePopupWidget: MeonWidgetID?
    var hoveredEntryID: String? = nil
    var waveDriver: DockWaveMagnificationDriver? = nil
    var onOpenLayoutSettings: (() -> Void)? = nil
    let onToggleWidgetPopup: (MeonWidgetID, CGRect) -> Void
    var includesLeadingDivider: Bool = true

    init(
        hub: MeonBarHub,
        layoutStore: MeonBarLayoutStore,
        dockScale: CGFloat,
        usesLiquidGlass: Bool,
        activePopupWidget: MeonWidgetID?,
        hoveredEntryID: String? = nil,
        waveDriver: DockWaveMagnificationDriver? = nil,
        onOpenLayoutSettings: (() -> Void)? = nil,
        onToggleWidgetPopup: @escaping (MeonWidgetID, CGRect) -> Void,
        includesLeadingDivider: Bool = true
    ) {
        self.hub = hub
        self.layoutStore = layoutStore
        self.dockScale = dockScale
        self.usesLiquidGlass = usesLiquidGlass
        self.activePopupWidget = activePopupWidget
        self.hoveredEntryID = hoveredEntryID
        self.waveDriver = waveDriver
        self.onOpenLayoutSettings = onOpenLayoutSettings
        self.onToggleWidgetPopup = onToggleWidgetPopup
        self.includesLeadingDivider = includesLeadingDivider
    }

    init(
        hub: MeonBarHub,
        layoutStore: MeonBarLayoutStore,
        dockScale: CGFloat,
        usesLiquidGlass: Bool,
        activePopupWidget: MeonWidgetID?,
        hoveredEntryID: String? = nil,
        waveDriver: DockWaveMagnificationDriver? = nil,
        onOpenLayoutSettings: (() -> Void)? = nil,
        includesLeadingDivider: Bool,
        onToggleWidgetPopup: @escaping (MeonWidgetID, CGRect) -> Void
    ) {
        self.hub = hub
        self.layoutStore = layoutStore
        self.dockScale = dockScale
        self.usesLiquidGlass = usesLiquidGlass
        self.activePopupWidget = activePopupWidget
        self.hoveredEntryID = hoveredEntryID
        self.waveDriver = waveDriver
        self.onOpenLayoutSettings = onOpenLayoutSettings
        self.onToggleWidgetPopup = onToggleWidgetPopup
        self.includesLeadingDivider = includesLeadingDivider
    }

    var body: some View {
        MeonDockZoneContainerView(
            zone: .right,
            hub: hub,
            layoutStore: layoutStore,
            dockScale: dockScale,
            usesLiquidGlass: usesLiquidGlass,
            activePopupWidget: activePopupWidget,
            hoveredEntryID: hoveredEntryID,
            waveDriver: waveDriver,
            includesLeadingDivider: includesLeadingDivider,
            includesTrailingDivider: false,
            onOpenLayoutSettings: onOpenLayoutSettings,
            onToggleWidgetPopup: onToggleWidgetPopup
        )
    }
}

private struct MeonZoneSlotFrameKey: PreferenceKey {
    static let defaultValue: [MeonWidgetID: CGRect] = [:]
    static func reduce(value: inout [MeonWidgetID: CGRect], nextValue: () -> [MeonWidgetID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

private struct MeonDockZoneContainerView: View {
    let zone: MeonWidgetZone
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let activePopupWidget: MeonWidgetID?
    let hoveredEntryID: String?
    let waveDriver: DockWaveMagnificationDriver?
    let includesLeadingDivider: Bool
    let includesTrailingDivider: Bool
    let onOpenLayoutSettings: (() -> Void)?
    let onToggleWidgetPopup: (MeonWidgetID, CGRect) -> Void

    @State private var widgetScreenFrames: [MeonWidgetID: CGRect] = [:]
    @State private var localSlotFrames: [MeonWidgetID: CGRect] = [:]
    @State private var hoveredWidget: MeonWidgetID?
    @State private var draggingWidget: MeonWidgetID?
    @State private var dragTranslationX: CGFloat = 0
    @State private var suppressTapWidget: MeonWidgetID?

    private var zoneSpaceName: String {
        "meon-zone-\(zone.rawValue)"
    }

    private var visibleWidgets: [MeonWidgetID] {
        zone == .left ? layoutStore.config.leftWidgets : layoutStore.config.rightWidgets
    }

    var body: some View {
        let widgets = visibleWidgets
        if !widgets.isEmpty {
            HStack(spacing: 2 * dockScale) {
                if includesLeadingDivider {
                    MeonZoneDivider(dockScale: dockScale)
                }

                ForEach(widgets) { id in
                    let chipKey = "meon-\(id.rawValue)"
                    let isDraggingThis = draggingWidget == id
                    renderedChip(for: id, chipKey: chipKey, siblings: widgets)
                        .opacity(isDraggingThis ? 0.88 : 1.0)
                        .scaleEffect(isDraggingThis ? 1.07 : 1.0, anchor: .bottom)
                        .zIndex(isDraggingThis ? 10 : 0)
                        .background(
                            GeometryReader { geo in
                                let stripFrame = geo.frame(in: .named("strip"))
                                let zoneFrame = geo.frame(in: .named(zoneSpaceName))
                                Color.clear
                                    .preference(key: MeonWidgetFramePreferenceKey.self, value: [chipKey: stripFrame])
                                    .preference(key: StripHoverFramePreferenceKey.self, value: [chipKey: stripFrame])
                                    .preference(key: MeonZoneSlotFrameKey.self, value: [id: zoneFrame])
                            }
                        )
                        .background(ScreenRectReader { rect in
                            widgetScreenFrames[id] = rect
                        })
                        .onHover { hovering in
                            if !hovering {
                                if hoveredWidget == id { hoveredWidget = nil }
                                return
                            }
                            guard hoveredEntryID == nil else { return }
                            hoveredWidget = id
                        }
                }

                if includesTrailingDivider {
                    MeonZoneDivider(dockScale: dockScale)
                }
            }
            .coordinateSpace(name: zoneSpaceName)
            .onPreferenceChange(MeonZoneSlotFrameKey.self) { next in
                localSlotFrames = next
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.82), value: widgets)
            .simultaneousGesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named(zoneSpaceName))
                    .onChanged { value in
                        handleZoneDragChanged(value, currentWidgets: widgets)
                    }
                    .onEnded { _ in
                        handleZoneDragEnded()
                    }
            )
        }
    }

    @ViewBuilder
    private func renderedChip(
        for id: MeonWidgetID,
        chipKey: String,
        siblings: [MeonWidgetID]
    ) -> some View {
        let base = widgetChip(for: id)
            .nativeContextMenu {
                buildWidgetContextMenu(for: id, siblings: siblings)
            }
        if let waveDriver {
            base.dockWaveMagnification(
                itemKey: chipKey,
                driver: waveDriver,
                layoutStore: layoutStore,
                dockScale: dockScale
            )
        } else {
            base
        }
    }

    @ViewBuilder
    private func widgetChip(for id: MeonWidgetID) -> some View {
        let hovered = (hoveredEntryID == "meon-\(id.rawValue)") || (hoveredEntryID == nil && hoveredWidget == id)
        let isOpen = activePopupWidget == id
        let tapAction: () -> Void = {
            if suppressTapWidget == id { return }
            onToggleWidgetPopup(id, widgetScreenFrames[id] ?? .zero)
        }

        switch id {
        case .aiActivity:
            MeonAgentActivityChip(
                store: hub.agentActivityStore,
                layoutStore: layoutStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                onTap: tapAction
            )
        case .aiQuota:
            MeonAIQuotaChip(
                store: hub.aiQuotaStore,
                layoutStore: layoutStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                onTap: tapAction
            )
        case .actionMail:
            MeonActionMailChip(
                store: hub.actionMailStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                dockIconEffect: layoutStore.config.dockIconEffect,
                onTap: tapAction
            )
        case .systemMonitor:
            MeonSystemMonitorChip(
                store: hub.systemMonitorStore,
                layoutStore: layoutStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                onTap: tapAction
            )
        case .remoteSuite:
            MeonRemoteSuiteChip(
                store: hub.remoteSuiteStore,
                dockScale: dockScale,
                usesLiquidGlass: usesLiquidGlass,
                isHovered: hovered,
                isPopupOpen: isOpen,
                dockIconEffect: layoutStore.config.dockIconEffect,
                onTap: tapAction
            )
        }
    }

    private func handleZoneDragChanged(_ value: DragGesture.Value, currentWidgets: [MeonWidgetID]) {
        guard currentWidgets.count > 1 else { return }
        if draggingWidget == nil {
            guard let startedOn = currentWidgets.first(where: { id in
                guard let rect = localSlotFrames[id] else { return false }
                return value.startLocation.x >= rect.minX - 2 && value.startLocation.x <= rect.maxX + 2
            }) else {
                return
            }
            draggingWidget = startedOn
            suppressTapWidget = startedOn
        }

        guard let active = draggingWidget,
              let activeIndex = currentWidgets.firstIndex(of: active) else {
            return
        }
        dragTranslationX = value.translation.width

        for (targetIndex, targetID) in currentWidgets.enumerated() where targetID != active {
            guard let targetRect = localSlotFrames[targetID] else { continue }
            if activeIndex < targetIndex, value.location.x > targetRect.midX + 2 {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    layoutStore.reorderWidget(active, relativeTo: targetID, after: true)
                }
                break
            } else if activeIndex > targetIndex, value.location.x < targetRect.midX - 2 {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    layoutStore.reorderWidget(active, relativeTo: targetID, after: false)
                }
                break
            }
        }
    }

    private func handleZoneDragEnded() {
        draggingWidget = nil
        dragTranslationX = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            suppressTapWidget = nil
        }
    }

    private func buildWidgetContextMenu(for id: MeonWidgetID, siblings: [MeonWidgetID]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let moveOppositeTitle = zone == .left ? "移动至右侧" : "移动至左侧"
        let moveItem = ClosureMenuItem(moveOppositeTitle) {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                layoutStore.moveWidget(id, to: zone.opposite)
            }
        }
        moveItem.image = NSImage(
            systemSymbolName: zone == .left ? "arrow.right.to.line" : "arrow.left.to.line",
            accessibilityDescription: nil
        )
        menu.addItem(moveItem)

        if let idx = siblings.firstIndex(of: id), siblings.count > 1 {
            if idx > 0 {
                let prevTarget = siblings[idx - 1]
                menu.addItem(ClosureMenuItem("向左移动一位") {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        layoutStore.reorderWidget(id, relativeTo: prevTarget, after: false)
                    }
                })
            }
            if idx + 1 < siblings.count {
                let nextTarget = siblings[idx + 1]
                menu.addItem(ClosureMenuItem("向右移动一位") {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        layoutStore.reorderWidget(id, relativeTo: nextTarget, after: true)
                    }
                })
            }
        }

        menu.addItem(.separator())
        let hideItem = ClosureMenuItem("从底栏隐藏") {
            layoutStore.setWidget(id, enabled: false)
        }
        menu.addItem(hideItem)

        if let onOpenLayoutSettings {
            let settingsItem = ClosureMenuItem("底栏布局…", handler: onOpenLayoutSettings)
            menu.addItem(settingsItem)
        }
        return menu
    }
}

struct MeonWidgetPopoverRouter: View {
    let widgetID: MeonWidgetID
    @ObservedObject var hub: MeonBarHub
    let usesLiquidGlass: Bool
    let arrow: StackPopupArrowModel
    var sysMonitorInitialTab: MeonSystemMonitorPopoverView.MonitorTab = .system
    var remoteSuiteInitialTab: MeonRemoteSuitePopoverView.RemoteTab = .connect
    let onPanelSizeChange: (CGSize) -> Void

    @ObservedObject private var layoutStore: MeonBarLayoutStore

    init(
        widgetID: MeonWidgetID,
        hub: MeonBarHub,
        usesLiquidGlass: Bool,
        arrow: StackPopupArrowModel,
        sysMonitorInitialTab: MeonSystemMonitorPopoverView.MonitorTab = .system,
        remoteSuiteInitialTab: MeonRemoteSuitePopoverView.RemoteTab = .connect,
        onPanelSizeChange: @escaping (CGSize) -> Void
    ) {
        self.widgetID = widgetID
        self.hub = hub
        self.usesLiquidGlass = usesLiquidGlass
        self.arrow = arrow
        self.sysMonitorInitialTab = sysMonitorInitialTab
        self.remoteSuiteInitialTab = remoteSuiteInitialTab
        self.onPanelSizeChange = onPanelSizeChange
        self._layoutStore = ObservedObject(wrappedValue: hub.layoutStore)
    }

    var body: some View {
        let effectiveGlass = usesLiquidGlass && layoutStore.config.surfaceMaterial == .liquidGlass
        let surfacePrefs = MeonSurfacePreferences(config: layoutStore.config)

        Group {
            switch widgetID {
            case .aiActivity:
                MeonAgentActivityPopoverView(
                    store: hub.agentActivityStore,
                    layoutStore: layoutStore,
                    usesLiquidGlass: effectiveGlass,
                    arrow: arrow,
                    onPanelSizeChange: onPanelSizeChange
                )
            case .aiQuota:
                MeonAIQuotaPopoverView(
                    store: hub.aiQuotaStore,
                    usesLiquidGlass: effectiveGlass,
                    arrow: arrow,
                    onPanelSizeChange: onPanelSizeChange
                )
            case .actionMail:
                MeonActionMailPopoverView(
                    store: hub.actionMailStore,
                    usesLiquidGlass: effectiveGlass,
                    arrow: arrow,
                    onPanelSizeChange: onPanelSizeChange
                )
            case .systemMonitor:
                MeonSystemMonitorPopoverView(
                    store: hub.systemMonitorStore,
                    usesLiquidGlass: effectiveGlass,
                    arrow: arrow,
                    initialTab: sysMonitorInitialTab,
                    onPanelSizeChange: onPanelSizeChange
                )
            case .remoteSuite:
                MeonRemoteSuitePopoverView(
                    store: hub.remoteSuiteStore,
                    usesLiquidGlass: effectiveGlass,
                    arrow: arrow,
                    initialTab: remoteSuiteInitialTab,
                    onPanelSizeChange: onPanelSizeChange
                )
            }
        }
        .environment(\.meonSurfacePreferences, surfacePrefs)
    }
}
