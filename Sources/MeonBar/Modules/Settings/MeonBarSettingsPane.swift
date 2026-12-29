import AppKit
import ApplicationServices
import MeonBarModulesCore
import SwiftUI

// MARK: - Appearance & Dock Modules Page (QuotaView SettingsIslandPage Spec)

struct MeonBarModulesSettingsPage: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore

    var body: some View {
        MeonAppearanceSettingsPage(hub: hub, layoutStore: layoutStore)
    }
}

struct MeonAppearanceSettingsPage: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    @ObservedObject var settingsStore: AppSettingsStore
    @ObservedObject var pinnedFolderStore: PinnedFolderStore
    var windowLabelSection: (() -> AnyView)?
    var menuBarIconStyleControls: (() -> AnyView)?
    @State private var manualPreviewTaskEffect: MeonTaskProgressEffect?
    @State private var manualPreviewExpiresAt: Date = .distantPast

    @MainActor
    init(
        hub: MeonBarHub,
        layoutStore: MeonBarLayoutStore,
        settingsStore: AppSettingsStore? = nil,
        pinnedFolderStore: PinnedFolderStore? = nil,
        windowLabelSection: (() -> AnyView)? = nil,
        menuBarIconStyleControls: (() -> AnyView)? = nil
    ) {
        self.hub = hub
        self.layoutStore = layoutStore
        self.settingsStore = settingsStore ?? AppSettingsStore()
        self.pinnedFolderStore = pinnedFolderStore ?? PinnedFolderStore()
        self.windowLabelSection = windowLabelSection
        self.menuBarIconStyleControls = menuBarIconStyleControls
    }

    private var baseIconPoints: Double {
        Double((settingsStore.dockPanelHeight.points * 40.0 / 54.0).rounded())
    }

    private func applyBaseIconPoints(_ newIconPoints: Double) {
        let clamped = min(max(newIconPoints.rounded(), MeonBarLayoutConfig.minIconSizeRange.lowerBound), MeonBarLayoutConfig.minIconSizeRange.upperBound)
        let targetBarPoints = (clamped * 54.0 / 40.0).rounded()
        settingsStore.setDockPanelHeight(DockPanelHeight(clamping: CGFloat(targetBarPoints)))
        if layoutStore.config.hoverMaxIconSize < clamped {
            layoutStore.setHoverMaxIconSize(clamped)
        }
    }

    var body: some View {
        let cfg = layoutStore.config
        let minIcon = baseIconPoints
        let effectiveMaxIcon = max(minIcon, cfg.hoverMaxIconSize)
        let ratio = minIcon > 0 ? (effectiveMaxIcon / minIcon) : 1.0

        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            MeonAppearanceLivePreviewStage(
                hub: hub,
                layoutStore: layoutStore,
                settingsStore: settingsStore,
                pinnedFolderStore: pinnedFolderStore,
                manualPreviewTaskEffect: manualPreviewTaskEffect,
                manualPreviewExpiresAt: manualPreviewExpiresAt
            )

            MeonSettingsSection(title: "主题与材质") {
                MeonSettingsCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: MeonSettingsMetrics.iconGap) {
                            MeonSettingsBadgeIcon(
                                symbol: "circle.lefthalf.filled",
                                color: Color(nsColor: .systemGray),
                                size: MeonSettingsMetrics.detailIconSize
                            )
                            Text("深浅模式")
                                .font(MeonSettingsMetrics.titleFont)
                        }

                        HStack(spacing: 12) {
                            ForEach(AppearanceMode.allCases, id: \.self) { mode in
                                let selected = settingsStore.appearanceMode == mode
                                Button {
                                    settingsStore.setAppearanceMode(mode)
                                } label: {
                                    VStack(spacing: 5) {
                                        MeonAppearanceThumbnail(modeRawValue: mode.rawValue)
                                            .frame(height: 52)
                                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                            .padding(3)
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.75)
                                            }
                                        Text(mode.displayName)
                                            .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                            .foregroundStyle(selected ? .primary : .secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.leading, MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
                    }
                    .padding(.leading, MeonSettingsMetrics.iconInset)
                    .padding(.trailing, MeonSettingsMetrics.cardInset)
                    .padding(.vertical, 12)

                    MeonSettingsDivider()

                    ForEach(Array(MeonSurfaceMaterial.allCases.enumerated()), id: \.element.id) { index, material in
                        if index > 0 {
                            MeonSettingsDivider()
                        }
                        MeonSettingsRadioRow(
                            title: material.title,
                            subtitle: material.subtitle,
                            selected: cfg.surfaceMaterial == material,
                            symbol: material == .liquidGlass ? "sparkles" : "square.fill",
                            iconColor: material == .liquidGlass ? Color(nsColor: .systemCyan) : Color(nsColor: .systemIndigo)
                        ) {
                            layoutStore.setSurfaceMaterial(material)
                        }
                    }

                    if cfg.surfaceMaterial == .liquidGlass {
                        MeonSettingsDivider()

                        MeonSettingsTickSlider(
                            title: "通透度",
                            symbol: "slider.horizontal.below.rectangle",
                            iconColor: Color(nsColor: .systemBlue),
                            value: Binding(
                                get: { layoutStore.config.glassDegree },
                                set: { layoutStore.setGlassDegree($0) }
                            ),
                            range: MeonBarLayoutConfig.glassDegreeRange,
                            leadingLabel: "柔和",
                            trailingLabel: "通透"
                        )

                        MeonSettingsDivider()

                        MeonSettingsTickSlider(
                            title: "底色浓度",
                            symbol: "drop.halffull",
                            iconColor: Color(nsColor: .systemPurple),
                            value: Binding(
                                get: { layoutStore.config.glassTint },
                                set: { layoutStore.setGlassTint($0) }
                            ),
                            range: MeonBarLayoutConfig.glassTintRange,
                            leadingLabel: "清透",
                            trailingLabel: "深邃"
                        )
                    }
                }
            }

            MeonSettingsSection(title: "动效") {
                MeonSettingsCard {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: MeonSettingsMetrics.iconGap) {
                            MeonSettingsBadgeIcon(
                                symbol: "waveform.path",
                                color: Color(nsColor: .systemCyan),
                                size: MeonSettingsMetrics.detailIconSize
                            )
                            Text("悬停放大")
                                .font(MeonSettingsMetrics.titleFont)
                            Spacer()
                            Text(cfg.hoverMagnificationEnabled ? String(format: "%d pt · %.2f×", Int(effectiveMaxIcon), ratio) : "已关闭")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(cfg.hoverMagnificationEnabled ? .primary : .secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.primary.opacity(0.06), in: Capsule())

                            Toggle("", isOn: Binding(
                                get: { cfg.hoverMagnificationEnabled },
                                set: { layoutStore.setHoverMagnificationEnabled($0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(MeonAccentSwitchStyle())
                        }

                        if cfg.hoverMagnificationEnabled {
                            Slider(
                                value: Binding(
                                    get: { max(minIcon, layoutStore.config.hoverMaxIconSize) },
                                    set: { layoutStore.setHoverMaxIconSize(max(minIcon, $0)) }
                                ),
                                in: minIcon...max(minIcon + 1, MeonBarLayoutConfig.hoverMaxIconSizeRange.upperBound)
                            )
                            .controlSize(.small)
                            .padding(.leading, MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
                        }
                    }
                    .padding(.leading, MeonSettingsMetrics.iconInset)
                    .padding(.trailing, MeonSettingsMetrics.cardInset)
                    .padding(.vertical, 10)

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "悬停显示名称气泡",
                        symbol: "text.bubble.fill",
                        iconColor: Color(nsColor: .systemIndigo)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { settingsStore.hoverStyle == .standard },
                            set: { settingsStore.setHoverStyle($0 ? .standard : .quiet) }
                        ))
                        .labelsHidden()
                        .toggleStyle(MeonAccentSwitchStyle())
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "全屏切换防闪烁",
                        symbol: "arrow.up.left.and.arrow.down.right",
                        iconColor: Color(nsColor: .systemTeal)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { settingsStore.fullscreenIntentEnabled },
                            set: { settingsStore.setFullscreenIntentEnabled($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(MeonAccentSwitchStyle())
                    }

                    MeonSettingsDivider()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: MeonSettingsMetrics.iconGap) {
                            MeonSettingsBadgeIcon(
                                symbol: "wand.and.stars",
                                color: Color(nsColor: .systemBlue),
                                size: MeonSettingsMetrics.detailIconSize
                            )
                            Text("任务进度特效")
                                .font(MeonSettingsMetrics.titleFont)
                            Spacer()
                            Text("随机分配")
                                .font(.system(size: 11.5, weight: cfg.randomizeProgressEffect ? .semibold : .regular))
                                .foregroundStyle(cfg.randomizeProgressEffect ? .primary : .secondary)
                            Toggle("", isOn: Binding(
                                get: { cfg.randomizeProgressEffect },
                                set: { enabled in
                                    layoutStore.setRandomizeProgressEffect(enabled)
                                    if !enabled, let pinned = manualPreviewTaskEffect {
                                        layoutStore.setProgressEffect(pinned)
                                    }
                                    manualPreviewTaskEffect = nil
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(MeonAccentSwitchStyle())
                        }

                        let effectColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
                        LazyVGrid(columns: effectColumns, spacing: 10) {
                            ForEach(MeonTaskProgressEffect.allCases) { eff in
                                let isSelected = cfg.randomizeProgressEffect
                                    ? (manualPreviewTaskEffect == eff)
                                    : (cfg.progressEffect == eff)
                                Button {
                                    layoutStore.setProgressEffect(eff)
                                    if cfg.randomizeProgressEffect {
                                        manualPreviewTaskEffect = eff
                                        manualPreviewExpiresAt = Date().addingTimeInterval(8.0)
                                    }
                                } label: {
                                    Text(eff.title)
                                }
                                .buttonStyle(
                                    MeonTaskEffectCardStyle(
                                        effect: eff,
                                        selected: isSelected,
                                        inRandomPool: cfg.randomizeProgressEffect
                                    )
                                )
                            }
                        }
                        .padding(.leading, MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
                    }
                    .padding(.leading, MeonSettingsMetrics.iconInset)
                    .padding(.trailing, MeonSettingsMetrics.cardInset)
                    .padding(.vertical, 10)

                    MeonSettingsDivider()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: MeonSettingsMetrics.iconGap) {
                            MeonSettingsBadgeIcon(
                                symbol: "sparkles.rectangle.stack",
                                color: Color(nsColor: .systemCyan),
                                size: MeonSettingsMetrics.detailIconSize
                            )
                            Text("底栏图标特效")
                                .font(MeonSettingsMetrics.titleFont)
                        }

                        let dockColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
                        LazyVGrid(columns: dockColumns, spacing: 10) {
                            ForEach(MeonTaskProgressEffect.allCases) { eff in
                                Button {
                                    layoutStore.setDockIconEffect(eff)
                                } label: {
                                    Text(eff.title)
                                }
                                .buttonStyle(
                                    MeonDockIconEffectCardStyle(
                                        effect: eff,
                                        selected: cfg.dockIconEffect == eff
                                    )
                                )
                            }
                        }
                        .padding(.leading, MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
                    }
                    .padding(.leading, MeonSettingsMetrics.iconInset)
                    .padding(.trailing, MeonSettingsMetrics.cardInset)
                    .padding(.vertical, 10)
                }
            }

            MeonSettingsSection(title: "尺寸与样式") {
                MeonSettingsCard {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: MeonSettingsMetrics.iconGap) {
                            MeonSettingsBadgeIcon(
                                symbol: "arrow.down.right.and.arrow.up.left",
                                color: Color(nsColor: .systemBlue),
                                size: MeonSettingsMetrics.detailIconSize
                            )
                            Text("图标尺寸")
                                .font(MeonSettingsMetrics.titleFont)
                            Spacer()
                            Text("\(Int(minIcon)) pt")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }

                        Slider(
                            value: Binding(
                                get: { baseIconPoints },
                                set: { applyBaseIconPoints($0) }
                            ),
                            in: MeonBarLayoutConfig.minIconSizeRange
                        )
                        .controlSize(.small)
                        .padding(.leading, MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
                    }
                    .padding(.leading, MeonSettingsMetrics.iconInset)
                    .padding(.trailing, MeonSettingsMetrics.cardInset)
                    .padding(.vertical, 10)

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "活跃窗口显示长指示条",
                        symbol: "dock.rectangle",
                        iconColor: Color(nsColor: .systemBlue)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { settingsStore.frontWindowBar },
                            set: { settingsStore.setFrontWindowBar($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(MeonAccentSwitchStyle())
                    }

                    if let windowLabelSection {
                        MeonSettingsDivider()
                        windowLabelSection()
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "隐藏菜单栏图标",
                        subtitle: "隐藏后仍可在底栏右键进入设置",
                        symbol: "menubar.rectangle",
                        iconColor: Color(nsColor: .systemTeal)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { settingsStore.hideMenuBarIcon },
                            set: { settingsStore.setHideMenuBarIcon($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(MeonAccentSwitchStyle())
                    }

                    if !settingsStore.hideMenuBarIcon, let menuBarIconStyleControls {
                        MeonSettingsDivider()
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: MeonSettingsMetrics.iconGap) {
                                MeonSettingsBadgeIcon(
                                    symbol: "paintbrush.pointed",
                                    color: Color(nsColor: .systemGray),
                                    size: MeonSettingsMetrics.detailIconSize
                                )
                                Text("菜单栏图标样式")
                                    .font(MeonSettingsMetrics.titleFont)
                            }
                            menuBarIconStyleControls()
                                .padding(.leading, MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
                        }
                        .padding(.leading, MeonSettingsMetrics.iconInset)
                        .padding(.trailing, MeonSettingsMetrics.cardInset)
                        .padding(.vertical, 10)
                    }
                }
            }

            MeonSettingsCard {
                MeonSettingsSymbolRow(
                    title: "恢复默认外观",
                    symbol: "arrow.counterclockwise",
                    iconColor: Color(nsColor: .systemGray)
                ) {
                    Button("恢复默认") {
                        layoutStore.resetAppearanceAndEffectsToDefault()
                        settingsStore.setAppearanceMode(.system)
                        settingsStore.setDockPanelHeight(.native)
                        settingsStore.setHoverStyle(.standard)
                        settingsStore.setFrontWindowBar(true)
                        settingsStore.setFullscreenIntentEnabled(true)
                    }
                }
            }
        }
    }
}

struct MeonDockLayoutSettingsPage: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    @ObservedObject var settingsStore: AppSettingsStore
    @ObservedObject var pinnedFolderStore: PinnedFolderStore
    var onAddFolder: (() -> Void)?

    @MainActor
    init(
        hub: MeonBarHub,
        layoutStore: MeonBarLayoutStore,
        settingsStore: AppSettingsStore,
        pinnedFolderStore: PinnedFolderStore,
        onAddFolder: (() -> Void)? = nil
    ) {
        self.hub = hub
        self.layoutStore = layoutStore
        self.settingsStore = settingsStore
        self.pinnedFolderStore = pinnedFolderStore
        self.onAddFolder = onAddFolder
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            MeonDirectDragDockLayoutStage(
                hub: hub,
                layoutStore: layoutStore,
                settingsStore: settingsStore,
                pinnedFolderStore: pinnedFolderStore
            )

            MeonUnifiedDockItemsSection(
                layoutStore: layoutStore,
                settingsStore: settingsStore,
                pinnedFolderStore: pinnedFolderStore,
                onAddFolder: onAddFolder
            )

            MeonSettingsSection(title: "应用抽屉") {
                MeonSettingsCard {
                    HStack(spacing: 10) {
                        Text("点击抽屉图标直接展开全部应用")
                            .font(MeonSettingsMetrics.titleFont)
                            .foregroundStyle(.primary)
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { settingsStore.drawerCapsuleAlwaysOpensDrawer },
                            set: { settingsStore.setDrawerCapsuleAlwaysOpensDrawer($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(MeonAccentSwitchStyle())
                    }
                    .padding(.horizontal, MeonSettingsMetrics.iconInset)
                    .frame(minHeight: 42)
                }
            }
        }
        .onAppear {
            layoutStore.reconcilePinnedFolders(
                pinnedFolderStore.folderPaths,
                trashBeforeFoldersHint: settingsStore.trashBeforeFolders
            )
        }
        .onChange(of: pinnedFolderStore.folderPaths) { _, paths in
            layoutStore.reconcilePinnedFolders(
                paths,
                trashBeforeFoldersHint: settingsStore.trashBeforeFolders
            )
        }
    }
}

// MARK: - Unified Direct-Drag Dock Bar & Minimal Single-Card List

/// Blocks `NSWindow.isMovableByWindowBackground` across the preview stage card so clicking around
/// the interactive Dock bar never accidentally drags the entire Settings window.
private struct MeonWindowDragBlockerView: NSViewRepresentable {
    func makeNSView(context: Context) -> BlockerNSView { BlockerNSView() }
    func updateNSView(_ nsView: BlockerNSView, context: Context) {}

    final class BlockerNSView: NSView {
        override var mouseDownCanMoveWindow: Bool { false }
    }
}

/// Dedicated AppKit event-capture overlay mounted directly over the preview Dock bar:
/// - Overrides `mouseDownCanMoveWindow = false` so dragging icons NEVER moves the Settings window.
/// - Claims `hitTest` above inner `Button` / `MTKView` subviews and tracks `mouseDown -> mouseDragged -> mouseUp`
///   continuously (even when the pointer drifts vertically outside the 52pt bar mid-drag).
private struct MeonDirectDragCaptureOverlay: NSViewRepresentable {
    var onHoverX: (CGFloat?) -> Bool
    var onDragBegan: (CGFloat) -> Bool
    var onDragMoved: (CGFloat) -> Void
    var onDragEnded: (CGFloat?) -> Void

    func makeNSView(context: Context) -> CaptureNSView {
        let view = CaptureNSView()
        view.onHoverX = onHoverX
        view.onDragBegan = onDragBegan
        view.onDragMoved = onDragMoved
        view.onDragEnded = onDragEnded
        return view
    }

    func updateNSView(_ nsView: CaptureNSView, context: Context) {
        nsView.onHoverX = onHoverX
        nsView.onDragBegan = onDragBegan
        nsView.onDragMoved = onDragMoved
        nsView.onDragEnded = onDragEnded
    }

    final class CaptureNSView: NSView {
        var onHoverX: ((CGFloat?) -> Bool)?
        var onDragBegan: ((CGFloat) -> Bool)?
        var onDragMoved: ((CGFloat) -> Void)?
        var onDragEnded: ((CGFloat?) -> Void)?

        private var trackingArea: NSTrackingArea?
        private var isDraggingSlot = false

        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            frame.contains(point) ? self : nil
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea {
                removeTrackingArea(trackingArea)
            }
            let next = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(next)
            trackingArea = next
        }

        override func mouseEntered(with event: NSEvent) {
            guard !isDraggingSlot else { return }
            let pt = convert(event.locationInWindow, from: nil)
            updateHoverCursor(at: pt)
        }

        override func mouseMoved(with event: NSEvent) {
            guard !isDraggingSlot else { return }
            let pt = convert(event.locationInWindow, from: nil)
            updateHoverCursor(at: pt)
        }

        override func mouseExited(with event: NSEvent) {
            guard !isDraggingSlot else { return }
            _ = onHoverX?(nil)
            NSCursor.arrow.set()
        }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            let startPt = convert(event.locationInWindow, from: nil)
            guard onDragBegan?(startPt.x) == true else {
                // Consume background press on the Dock capsule without letting NSWindow drag the Settings window.
                return
            }
            isDraggingSlot = true
            NSCursor.closedHand.set()

            window.trackEvents(
                matching: [.leftMouseDragged, .leftMouseUp],
                timeout: NSEvent.foreverDuration,
                mode: .eventTracking
            ) { [weak self] trackedEvent, stop in
                guard let self, let trackedEvent else {
                    stop.pointee = true
                    return
                }
                let pt = self.convert(trackedEvent.locationInWindow, from: nil)
                switch trackedEvent.type {
                case .leftMouseDragged:
                    NSCursor.closedHand.set()
                    self.onDragMoved?(pt.x)
                case .leftMouseUp:
                    let inside = self.bounds.contains(pt)
                    self.isDraggingSlot = false
                    self.onDragEnded?(inside ? pt.x : nil)
                    if inside {
                        self.updateHoverCursor(at: pt)
                    } else {
                        _ = self.onHoverX?(nil)
                        NSCursor.arrow.set()
                    }
                    stop.pointee = true
                default:
                    break
                }
            }
        }

        private func updateHoverCursor(at pt: NSPoint) {
            guard bounds.contains(pt) else {
                _ = onHoverX?(nil)
                NSCursor.arrow.set()
                return
            }
            let overTile = onHoverX?(pt.x) ?? false
            if overTile {
                NSCursor.openHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }
}

/// Interactive visual Dock stage styled identically to the live preview Dock bar:
/// a single status bar split by a center vertical line (`|`) where every enabled icon can be
/// dragged directly left or right across slots and across the left/right divider.
private struct MeonDirectDragDockLayoutStage: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    @ObservedObject var settingsStore: AppSettingsStore
    @ObservedObject var pinnedFolderStore: PinnedFolderStore

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    @State private var draggingSlot: MeonDockSlotItem?
    @State private var dragPointerX: CGFloat = 0
    @State private var grabOffsetWithinSlot: CGFloat = 0
    @State private var hoveredSlot: MeonDockSlotItem?

    private static let barHorizontalInset: CGFloat = 12
    private static let barItemSpacing: CGFloat = 4
    private static let tileWidth: CGFloat = 36
    private static let placeholderWidth: CGFloat = 32
    private static let dividerSlotWidth: CGFloat = 18

    private struct BarSlotLayout {
        let slotCenters: [MeonDockSlotItem: CGFloat]
        let dividerCenter: CGFloat
        let totalWidth: CGFloat
    }

    private static func computeBarLayout(
        leftVisible: [MeonDockSlotItem],
        rightVisible: [MeonDockSlotItem]
    ) -> BarSlotLayout {
        var centers: [MeonDockSlotItem: CGFloat] = [:]
        var x = barHorizontalInset
        if leftVisible.isEmpty {
            x += placeholderWidth + barItemSpacing
        } else {
            for slot in leftVisible {
                centers[slot] = x + tileWidth * 0.5
                x += tileWidth + barItemSpacing
            }
        }
        let divMid = x + dividerSlotWidth * 0.5
        x += dividerSlotWidth + barItemSpacing
        if rightVisible.isEmpty {
            x += placeholderWidth
        } else {
            for (idx, slot) in rightVisible.enumerated() {
                centers[slot] = x + tileWidth * 0.5
                x += tileWidth
                if idx < rightVisible.count - 1 {
                    x += barItemSpacing
                }
            }
        }
        x += barHorizontalInset
        return BarSlotLayout(slotCenters: centers, dividerCenter: divMid, totalWidth: x)
    }

    private var isLiveAnimated: Bool {
        !isSnapshotRender && !reduceMotion
    }

    var body: some View {
        let cfg = layoutStore.config
        let stageShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let isClassic = cfg.surfaceMaterial == .classic || reduceTransparency
        let leftVisible = layoutStore.resolvedSlots(
            for: .left,
            folderPaths: pinnedFolderStore.folderPaths,
            trashBeforeFoldersHint: settingsStore.trashBeforeFolders,
            onlyVisible: true,
            showShelf: settingsStore.showShelf,
            showTrash: settingsStore.showTrash
        )
        let rightVisible = layoutStore.resolvedSlots(
            for: .right,
            folderPaths: pinnedFolderStore.folderPaths,
            trashBeforeFoldersHint: settingsStore.trashBeforeFolders,
            onlyVisible: true,
            showShelf: settingsStore.showShelf,
            showTrash: settingsStore.showTrash
        )

        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isLiveAnimated)) { timeline in
            let t = isLiveAnimated ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let phaseA = sin(t * 0.65)
            let phaseB = cos(t * 0.50)

            ZStack {
                if #available(macOS 15.0, *) {
                    MeshGradient(
                        width: 3,
                        height: 3,
                        points: [
                            [0.0, 0.0], [Float(0.50 + 0.07 * phaseB), 0.0], [1.0, 0.0],
                            [0.0, 0.5], [Float(0.50 + 0.12 * phaseA), Float(0.48 + 0.10 * phaseB)], [1.0, 0.5],
                            [0.0, 1.0], [Float(0.50 - 0.07 * phaseB), 1.0], [1.0, 1.0],
                        ],
                        colors: [
                            Color(red: 0.06, green: 0.14, blue: 0.34),
                            Color(red: 0.12, green: 0.36, blue: 0.62),
                            Color(red: 0.26, green: 0.14, blue: 0.44),
                            Color(red: 0.05, green: 0.24, blue: 0.42),
                            Color(red: 0.16, green: 0.50, blue: 0.66),
                            Color(red: 0.32, green: 0.18, blue: 0.54),
                            Color(red: 0.04, green: 0.10, blue: 0.22),
                            Color(red: 0.10, green: 0.28, blue: 0.40),
                            Color(red: 0.18, green: 0.12, blue: 0.30),
                        ]
                    )
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.08, green: 0.20, blue: 0.42),
                            Color(red: 0.16, green: 0.42, blue: 0.62),
                            Color(red: 0.24, green: 0.14, blue: 0.42),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }

                GeometryReader { geo in
                    ZStack {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.30, green: 0.85, blue: 0.98).opacity(0.60),
                                        Color(red: 0.36, green: 0.50, blue: 0.98).opacity(0.28),
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * 0.58, height: 38)
                            .rotationEffect(.degrees(-14 + 6.0 * phaseA))
                            .offset(x: -geo.size.width * 0.14 + CGFloat(phaseB) * 26, y: -16)

                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.98, green: 0.62, blue: 0.30).opacity(0.54),
                                        Color(red: 0.88, green: 0.34, blue: 0.76).opacity(0.32),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: geo.size.width * 0.50, height: 36)
                            .rotationEffect(.degrees(12 - 6.0 * phaseB))
                            .offset(x: geo.size.width * 0.16 - CGFloat(phaseA) * 26, y: 18)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .allowsHitTesting(false)

                MeonWindowDragBlockerView()

                VStack(spacing: 8) {
                    interactiveDockBar(
                        cfg: cfg,
                        isClassic: isClassic,
                        leftVisible: leftVisible,
                        rightVisible: rightVisible
                    )

                    Text(hoveredOrDraggingCaption)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.90))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.24), in: Capsule(style: .continuous))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            }
        }
        .frame(height: 116)
        .clipShape(stageShape)
        .overlay(
            stageShape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.12 : 0.22), lineWidth: 0.6)
        )
        .accessibilityLabel("底栏可视化拖动排布")
    }

    private var hoveredOrDraggingCaption: String {
        if let draggingSlot {
            let side = layoutStore.zone(of: draggingSlot) == .left ? "左侧" : "右侧"
            return "\(draggingSlot.shortTitle) · \(side)"
        }
        if let hoveredSlot {
            let side = layoutStore.zone(of: hoveredSlot) == .left ? "左侧" : "右侧"
            return "\(hoveredSlot.shortTitle) · \(side)（左右拖动换位）"
        }
        return "直接左右拖动图标调整位置，竖线两侧分别对应底栏左、右区域"
    }

    private func interactiveDockBar(
        cfg: MeonBarLayoutConfig,
        isClassic: Bool,
        leftVisible: [MeonDockSlotItem],
        rightVisible: [MeonDockSlotItem]
    ) -> some View {
        let dockShape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        let previewGlass = !isClassic && !isSnapshotRender
        let barLayout = Self.computeBarLayout(leftVisible: leftVisible, rightVisible: rightVisible)

        return HStack(spacing: Self.barItemSpacing) {
            if leftVisible.isEmpty {
                emptyZoneDropPlaceholder
            } else {
                ForEach(leftVisible) { slot in
                    draggableBarTile(slot: slot, cfg: cfg, previewGlass: previewGlass)
                }
            }

            centerSplitLine

            if rightVisible.isEmpty {
                emptyZoneDropPlaceholder
            } else {
                ForEach(rightVisible) { slot in
                    draggableBarTile(slot: slot, cfg: cfg, previewGlass: previewGlass)
                }
            }
        }
        .padding(.horizontal, Self.barHorizontalInset)
        .frame(height: 52)
        .animation(.spring(response: 0.22, dampingFraction: 0.84), value: leftVisible)
        .animation(.spring(response: 0.22, dampingFraction: 0.84), value: rightVisible)
        .background {
            let degreeNorm = max(0.0, min(1.0, (cfg.glassDegree - 0.2) / 0.6))
            let tintNorm = max(0.0, min(1.0, cfg.glassTint / 0.55))
            let tintAlpha = (1.0 - degreeNorm) * 0.18 + tintNorm * 0.24
            if !isClassic && !isSnapshotRender, #available(macOS 26.0, *) {
                let tint = Color(red: 0.04, green: 0.05, blue: 0.075).opacity(tintAlpha)
                dockShape
                    .fill(Color.clear)
                    .glassEffect(tintAlpha > 0.005 ? .clear.tint(tint) : .clear, in: dockShape)
                    .materialActiveAppearance(.active)
                    .environment(\.appearsActive, true)
            } else if !isClassic {
                ZStack {
                    dockShape.fill(Color(red: 0.065, green: 0.08, blue: 0.115).opacity(0.42 + tintAlpha * 0.40))
                    dockShape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), Color.clear, Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            } else {
                dockShape.fill(Color(red: 0.08, green: 0.09, blue: 0.115).opacity(0.94))
            }
        }
        .overlay {
            if !isClassic && !isSnapshotRender, #available(macOS 26.0, *) {
                EmptyView()
            } else if !isClassic {
                MeonLiquidGlassRim(cornerRadius: 17, isDark: true)
            } else {
                dockShape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.65)
            }
        }
        .overlay(alignment: .leading) {
            if let active = draggingSlot {
                let minCenter = Self.barHorizontalInset + Self.tileWidth * 0.5 - 8
                let maxCenter = max(minCenter, barLayout.totalWidth - Self.barHorizontalInset - Self.tileWidth * 0.5 + 8)
                let floatingCenter = min(max(dragPointerX - grabOffsetWithinSlot, minCenter), maxCenter)

                slotArtwork(slot: active, cfg: cfg, previewGlass: previewGlass)
                    .allowsHitTesting(false)
                    .frame(width: Self.tileWidth, height: 46)
                    .scaleEffect(1.14, anchor: .bottom)
                    .shadow(color: Color.black.opacity(0.36), radius: 7, y: 3)
                    .offset(x: floatingCenter - Self.tileWidth * 0.5, y: -3)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            MeonDirectDragCaptureOverlay(
                onHoverX: { x in
                    updateHoveredSlot(atX: x, leftVisible: leftVisible, rightVisible: rightVisible)
                },
                onDragBegan: { startX in
                    beginBarDrag(atX: startX, leftVisible: leftVisible, rightVisible: rightVisible)
                },
                onDragMoved: { currentX in
                    updateBarDrag(atX: currentX, leftVisible: leftVisible, rightVisible: rightVisible)
                },
                onDragEnded: { endX in
                    withAnimation(.spring(response: 0.20, dampingFraction: 0.86)) {
                        draggingSlot = nil
                        grabOffsetWithinSlot = 0
                    }
                    _ = updateHoveredSlot(atX: endX, leftVisible: leftVisible, rightVisible: rightVisible)
                }
            )
        }
        .meonShellShadow(visible: isClassic || isSnapshotRender, color: Color.black.opacity(0.30), radius: 10, y: 4)
    }

    private var centerSplitLine: some View {
        let isDragging = draggingSlot != nil
        return Capsule(style: .continuous)
            .fill(Color.white.opacity(isDragging ? 0.84 : 0.42))
            .frame(width: isDragging ? 2.0 : 1.5, height: 28)
            .frame(width: Self.dividerSlotWidth, height: 28)
            .accessibilityHidden(true)
    }

    private var emptyZoneDropPlaceholder: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(
                Color.white.opacity(draggingSlot != nil ? 0.42 : 0.18),
                style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])
            )
            .frame(width: Self.placeholderWidth, height: 32)
            .padding(.vertical, 6)
    }

    private func draggableBarTile(
        slot: MeonDockSlotItem,
        cfg: MeonBarLayoutConfig,
        previewGlass: Bool
    ) -> some View {
        let isDragging = draggingSlot == slot
        let isHovered = hoveredSlot == slot && draggingSlot == nil

        return ZStack {
            if isDragging {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    )
                    .frame(width: 29, height: 29)
            }

            slotArtwork(slot: slot, cfg: cfg, previewGlass: previewGlass)
                .allowsHitTesting(false)
                .opacity(isDragging ? 0.0 : 1.0)
        }
        .frame(width: Self.tileWidth, height: 46)
        .scaleEffect(isHovered ? 1.07 : 1.0, anchor: .bottom)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    @ViewBuilder
    private func slotArtwork(
        slot: MeonDockSlotItem,
        cfg: MeonBarLayoutConfig,
        previewGlass: Bool
    ) -> some View {
        let animated = isLiveAnimated
        switch slot {
        case let .widget(id):
            switch id {
            case .aiActivity:
                MeonAgentActivityChip(
                    store: hub.agentActivityStore,
                    layoutStore: layoutStore,
                    dockScale: 0.84,
                    usesLiquidGlass: previewGlass,
                    isHovered: false,
                    orbAnimated: animated,
                    allowInlineExpansion: false,
                    previewOrbStateOverride: .working,
                    onTap: {}
                )
            case .aiQuota:
                MeonAIQuotaChip(
                    store: hub.aiQuotaStore,
                    layoutStore: layoutStore,
                    dockScale: 0.84,
                    usesLiquidGlass: previewGlass,
                    isHovered: false,
                    orbAnimated: animated,
                    onTap: {}
                )
            case .actionMail:
                MeonActionMailChip(
                    store: hub.actionMailStore,
                    dockScale: 0.84,
                    usesLiquidGlass: previewGlass,
                    isHovered: false,
                    dockIconEffect: cfg.dockIconEffect,
                    orbAnimated: animated,
                    onTap: {}
                )
            case .systemMonitor:
                MeonSystemMonitorChip(
                    store: hub.systemMonitorStore,
                    layoutStore: layoutStore,
                    dockScale: 0.84,
                    usesLiquidGlass: previewGlass,
                    isHovered: false,
                    orbAnimated: animated,
                    onTap: {}
                )
            case .remoteSuite:
                MeonRemoteSuiteChip(
                    store: hub.remoteSuiteStore,
                    dockScale: 0.84,
                    usesLiquidGlass: previewGlass,
                    isHovered: false,
                    dockIconEffect: cfg.dockIconEffect,
                    orbAnimated: animated,
                    onTap: {}
                )
            }
        case .shelf:
            ShelfTrayArt(size: 28, lifted: false)
        case let .folder(path):
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 31, height: 31)
        case .trash:
            Image(nsImage: TrashIconArt.image(isFull: false, ejects: false, points: 30, displayScale: 2.0, allowsRendering: true))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 30, height: 30)
        }
    }

    @discardableResult
    private func updateHoveredSlot(
        atX x: CGFloat?,
        leftVisible: [MeonDockSlotItem],
        rightVisible: [MeonDockSlotItem]
    ) -> Bool {
        guard let x else {
            if hoveredSlot != nil { hoveredSlot = nil }
            return false
        }
        let barLayout = Self.computeBarLayout(leftVisible: leftVisible, rightVisible: rightVisible)
        let allVisible = leftVisible + rightVisible
        guard let nearest = allVisible.min(by: { a, b in
            let da = barLayout.slotCenters[a].map { abs($0 - x) } ?? .greatestFiniteMagnitude
            let db = barLayout.slotCenters[b].map { abs($0 - x) } ?? .greatestFiniteMagnitude
            return da < db
        }),
        let center = barLayout.slotCenters[nearest],
        abs(center - x) <= Self.tileWidth * 0.56 else {
            if hoveredSlot != nil { hoveredSlot = nil }
            return false
        }
        if hoveredSlot != nearest { hoveredSlot = nearest }
        return true
    }

    private func beginBarDrag(
        atX startX: CGFloat,
        leftVisible: [MeonDockSlotItem],
        rightVisible: [MeonDockSlotItem]
    ) -> Bool {
        let barLayout = Self.computeBarLayout(leftVisible: leftVisible, rightVisible: rightVisible)
        let allVisible = leftVisible + rightVisible
        guard let hit = allVisible.min(by: { a, b in
            let da = barLayout.slotCenters[a].map { abs($0 - startX) } ?? .greatestFiniteMagnitude
            let db = barLayout.slotCenters[b].map { abs($0 - startX) } ?? .greatestFiniteMagnitude
            return da < db
        }),
        let hitCenter = barLayout.slotCenters[hit],
        abs(hitCenter - startX) <= Self.tileWidth * 0.62 else {
            return false
        }
        dragPointerX = startX
        grabOffsetWithinSlot = startX - hitCenter
        hoveredSlot = hit
        draggingSlot = hit
        return true
    }

    private func updateBarDrag(
        atX currentX: CGFloat,
        leftVisible: [MeonDockSlotItem],
        rightVisible: [MeonDockSlotItem]
    ) {
        dragPointerX = currentX
        guard let active = draggingSlot else { return }
        let pointerCenter = currentX - grabOffsetWithinSlot
        let barLayout = Self.computeBarLayout(leftVisible: leftVisible, rightVisible: rightVisible)
        let divMid = barLayout.dividerCenter
        let currentZone = layoutStore.zone(of: active)

        // 1. Crossed the center vertical line `|`?
        if currentZone == .left && pointerCenter > divMid + 5 {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                if let firstRight = rightVisible.first(where: { $0 != active }) {
                    layoutStore.reorderSlot(active, relativeTo: firstRight, after: false)
                } else {
                    layoutStore.moveSlot(active, to: .right, at: 0)
                }
                syncPinnedFolderStoreFromSlots()
            }
            return
        } else if currentZone == .right && pointerCenter < divMid - 5 {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                if let lastLeft = leftVisible.last(where: { $0 != active }) {
                    layoutStore.reorderSlot(active, relativeTo: lastLeft, after: true)
                } else {
                    layoutStore.moveSlot(active, to: .left)
                }
                syncPinnedFolderStoreFromSlots()
            }
            return
        }

        // 2. Reorder within the active side's visible neighbors
        let siblings = currentZone == .left ? leftVisible : rightVisible
        guard let activeIdx = siblings.firstIndex(of: active) else { return }
        for (targetIdx, target) in siblings.enumerated() where target != active {
            guard let targetCenter = barLayout.slotCenters[target] else { continue }
            if activeIdx < targetIdx && pointerCenter > targetCenter + 2 {
                withAnimation(.spring(response: 0.20, dampingFraction: 0.85)) {
                    layoutStore.reorderSlot(active, relativeTo: target, after: true)
                    syncPinnedFolderStoreFromSlots()
                }
                return
            } else if activeIdx > targetIdx && pointerCenter < targetCenter - 2 {
                withAnimation(.spring(response: 0.20, dampingFraction: 0.85)) {
                    layoutStore.reorderSlot(active, relativeTo: target, after: false)
                    syncPinnedFolderStoreFromSlots()
                }
                return
            }
        }
    }

    private func syncPinnedFolderStoreFromSlots() {
        let desiredPaths = layoutStore.config.orderedFolderPaths
        guard desiredPaths.count == pinnedFolderStore.folderPaths.count,
              desiredPaths != pinnedFolderStore.folderPaths else { return }
        for (idx, path) in desiredPaths.enumerated() {
            pinnedFolderStore.insert(path, at: idx)
        }
    }
}

/// Single unified card listing all Dock items (both left and right of the center vertical line `|`)
/// with plain feature names and show/hide switches only — zero redundant drag icons or descriptions.
private struct MeonUnifiedDockItemsSection: View {
    @ObservedObject var layoutStore: MeonBarLayoutStore
    @ObservedObject var settingsStore: AppSettingsStore
    @ObservedObject var pinnedFolderStore: PinnedFolderStore
    let onAddFolder: (() -> Void)?

    private var downloadsURL: URL? {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    private var canPinDownloads: Bool {
        guard let url = downloadsURL else { return false }
        return !pinnedFolderStore.contains(url.path)
    }

    var body: some View {
        let leftAll = layoutStore.resolvedSlots(
            for: .left,
            folderPaths: pinnedFolderStore.folderPaths,
            trashBeforeFoldersHint: settingsStore.trashBeforeFolders,
            onlyVisible: false,
            showShelf: settingsStore.showShelf,
            showTrash: settingsStore.showTrash
        )
        let rightAll = layoutStore.resolvedSlots(
            for: .right,
            folderPaths: pinnedFolderStore.folderPaths,
            trashBeforeFoldersHint: settingsStore.trashBeforeFolders,
            onlyVisible: false,
            showShelf: settingsStore.showShelf,
            showTrash: settingsStore.showTrash
        )

        MeonSettingsSection(
            title: "底栏项目",
            accessory: {
                HStack(spacing: 6) {
                    if canPinDownloads {
                        Button {
                            if let url = downloadsURL {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                    pinnedFolderStore.add(url.path)
                                }
                            }
                        } label: {
                            Text("添加「下载」")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .controlSize(.small)
                    }

                    Button {
                        triggerChooseFolder()
                    } label: {
                        Label("添加文件夹…", systemImage: "plus")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .controlSize(.small)

                    Button("恢复默认") {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                            layoutStore.resetWidgetLayoutToDefault()
                            settingsStore.setShowShelf(true)
                            settingsStore.setShowTrash(true)
                            settingsStore.setTrashBeforeFolders(false)
                            settingsStore.setHideQuickAddFolderTile(false)
                            settingsStore.setDrawerCapsuleAlwaysOpensDrawer(false)
                            layoutStore.reconcilePinnedFolders(pinnedFolderStore.folderPaths, trashBeforeFoldersHint: false)
                        }
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .controlSize(.small)
                }
            }
        ) {
            MeonSettingsCard {
                ForEach(Array(leftAll.enumerated()), id: \.element.id) { index, slot in
                    if index > 0 {
                        MeonSettingsDivider()
                    }
                    unifiedItemRow(slot: slot)
                }

                centerSplitMarkerRow

                ForEach(Array(rightAll.enumerated()), id: \.element.id) { index, slot in
                    if index > 0 {
                        MeonSettingsDivider()
                    }
                    unifiedItemRow(slot: slot)
                }
            }
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: leftAll)
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: rightAll)
        }
    }

    private var centerSplitMarkerRow: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.45))
                .frame(height: 0.5)
            HStack(spacing: 6) {
                Text("左侧")
                Rectangle()
                    .fill(Color.primary.opacity(0.35))
                    .frame(width: 1.5, height: 10)
                Text("右侧")
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .fixedSize()
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.45))
                .frame(height: 0.5)
        }
        .padding(.horizontal, MeonSettingsMetrics.cardInset)
        .frame(height: 26)
        .background(Color.primary.opacity(0.025))
    }

    private func unifiedItemRow(slot: MeonDockSlotItem) -> some View {
        let isEnabled = isSlotEnabled(slot)

        return HStack(spacing: 10) {
            Text(slot.shortTitle)
                .font(MeonSettingsMetrics.titleFont)
                .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            trailingControl(for: slot)
        }
        .padding(.leading, MeonSettingsMetrics.iconInset)
        .padding(.trailing, MeonSettingsMetrics.cardInset)
        .frame(maxWidth: .infinity, minHeight: 38)
    }

    @ViewBuilder
    private func trailingControl(for slot: MeonDockSlotItem) -> some View {
        switch slot {
        case let .widget(widget):
            Toggle("", isOn: Binding(
                get: { layoutStore.isWidgetEnabled(widget) },
                set: { layoutStore.setWidget(widget, enabled: $0) }
            ))
            .labelsHidden()
            .toggleStyle(MeonAccentSwitchStyle())

        case .shelf:
            Toggle("", isOn: Binding(
                get: { settingsStore.showShelf },
                set: { settingsStore.setShowShelf($0) }
            ))
            .labelsHidden()
            .toggleStyle(MeonAccentSwitchStyle())

        case .trash:
            Toggle("", isOn: Binding(
                get: { settingsStore.showTrash },
                set: { settingsStore.setShowTrash($0) }
            ))
            .labelsHidden()
            .toggleStyle(MeonAccentSwitchStyle())

        case let .folder(path):
            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                    pinnedFolderStore.remove(path)
                }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(nsColor: .tertiaryLabelColor))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("移除")
        }
    }

    private func isSlotEnabled(_ slot: MeonDockSlotItem) -> Bool {
        switch slot {
        case let .widget(w): return layoutStore.isWidgetEnabled(w)
        case .shelf: return settingsStore.showShelf
        case .folder: return true
        case .trash: return settingsStore.showTrash
        }
    }

    private func triggerChooseFolder() {
        if let onAddFolder {
            onAddFolder()
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "固定"
        panel.message = "选择要添加到底栏的文件夹"
        if panel.runModal() == .OK {
            for url in panel.urls {
                pinnedFolderStore.add(url.path)
            }
        }
    }
}

private struct MeonAppearanceLivePreviewStage: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    @ObservedObject var settingsStore: AppSettingsStore
    @ObservedObject var pinnedFolderStore: PinnedFolderStore
    var manualPreviewTaskEffect: MeonTaskProgressEffect? = nil
    var manualPreviewExpiresAt: Date = .distantPast

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @State private var previewPointerX: CGFloat?
    @State private var previewItemCenters: [String: CGFloat] = [:]

    private var isLiveAnimated: Bool {
        !isSnapshotRender && !reduceMotion
    }

    var body: some View {
        let cfg = layoutStore.config
        let stageShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let isClassic = cfg.surfaceMaterial == .classic || reduceTransparency
        let degreeNorm = (cfg.glassDegree - 0.2) / 0.6
        let tintOpacity = isClassic
            ? 0.96
            : max(0.30, min(0.92, 0.72 - degreeNorm * 0.30 + cfg.glassTint * 0.55))

        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isLiveAnimated)) { timeline in
            let t = isLiveAnimated ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let phaseA = sin(t * 0.72)
            let phaseB = cos(t * 0.56)
            let phaseC = sin(t * 0.43 + 1.1)

            ZStack {
                // Vivid animated wallpaper gradient backing so curved Liquid Glass refraction
                // continuously bends moving light in real time.
                if #available(macOS 15.0, *) {
                    let cx = Float(0.50 + 0.14 * phaseA)
                    let cy = Float(0.46 + 0.12 * phaseB)
                    MeshGradient(
                        width: 3,
                        height: 3,
                        points: [
                            [0.0, 0.0], [Float(0.50 + 0.08 * phaseB), 0.0], [1.0, 0.0],
                            [0.0, Float(0.50 - 0.08 * phaseA)], [cx, cy], [1.0, Float(0.50 + 0.08 * phaseA)],
                            [0.0, 1.0], [Float(0.50 - 0.08 * phaseB), 1.0], [1.0, 1.0],
                        ],
                        colors: [
                            Color(red: 0.06, green: 0.14, blue: 0.34),
                            Color(red: 0.12, green: 0.36, blue: 0.62),
                            Color(red: 0.26, green: 0.14, blue: 0.44),

                            Color(red: 0.05, green: 0.24, blue: 0.42),
                            Color(red: 0.16, green: 0.52, blue: 0.68),
                            Color(red: 0.32, green: 0.18, blue: 0.54),

                            Color(red: 0.04, green: 0.10, blue: 0.22),
                            Color(red: 0.10, green: 0.28, blue: 0.40),
                            Color(red: 0.18, green: 0.12, blue: 0.30),
                        ]
                    )
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.08, green: 0.20, blue: 0.42),
                            Color(red: 0.16, green: 0.42, blue: 0.62),
                            Color(red: 0.24, green: 0.14, blue: 0.42),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }

                // Drifting Tahoe-style luminous wallpaper forms crossing behind the rounded corners
                // so the Liquid Glass lens continuously refracts moving edges in real time.
                GeometryReader { geo in
                    ZStack {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.30, green: 0.85, blue: 0.98).opacity(0.66),
                                        Color(red: 0.36, green: 0.50, blue: 0.98).opacity(0.30),
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * 0.62, height: 46)
                            .rotationEffect(.degrees(-16 + 7.5 * phaseA))
                            .offset(
                                x: -geo.size.width * 0.14 + CGFloat(phaseB) * 34,
                                y: -32 + CGFloat(phaseC) * 14
                            )

                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.98, green: 0.62, blue: 0.30).opacity(0.58),
                                        Color(red: 0.88, green: 0.34, blue: 0.76).opacity(0.34),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: geo.size.width * 0.54, height: 42)
                            .rotationEffect(.degrees(14 - 8.0 * phaseB))
                            .offset(
                                x: geo.size.width * 0.18 - CGFloat(phaseA) * 36,
                                y: 34 - CGFloat(phaseC) * 13
                            )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .allowsHitTesting(false)

                Color.black.opacity(colorScheme == .dark ? 0.10 : 0.03)

                VStack(spacing: 12) {
                    sampleTaskPopoverCard(
                        cfg: cfg,
                        isClassic: isClassic,
                        tintOpacity: tintOpacity,
                        animTime: t
                    )

                    sampleMiniDockStrip(
                        cfg: cfg,
                        isClassic: isClassic,
                        tintOpacity: tintOpacity
                    )
                }
                .padding(14)
            }
        }
        .frame(height: 224)
        .clipShape(stageShape)
        .overlay(
            stageShape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.12 : 0.22), lineWidth: 0.6)
        )
        .accessibilityLabel("Meonest 实时外观预览")
    }

    private func sampleTaskPopoverCard(
        cfg: MeonBarLayoutConfig,
        isClassic: Bool,
        tintOpacity: Double,
        animTime: TimeInterval
    ) -> some View {
        let shellShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let liveProgress = isLiveAnimated ? (0.62 + 0.11 * sin(animTime * 0.85)) : 0.62
        let liveTokPerSec = isLiveAnimated ? (34 + Int((sin(animTime * 1.4) * 3.0).rounded())) : 34
        let activePreviewEffect: MeonTaskProgressEffect = {
            if cfg.randomizeProgressEffect {
                if let manual = manualPreviewTaskEffect, Date() < manualPreviewExpiresAt {
                    return manual
                }
                if isLiveAnimated {
                    let all = MeonTaskProgressEffect.allCases
                    let slot = Int(floor(animTime / 4.2)) % all.count
                    return all[(slot + all.count) % all.count]
                }
            }
            return cfg.progressEffect
        }()

        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("整理项目资料")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.96))
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    HStack(spacing: 5) {
                        if cfg.randomizeProgressEffect {
                            Text("随机 · \(activePreviewEffect.title)")
                                .foregroundStyle(MeonAccent.cyan.opacity(0.92))
                            Rectangle()
                                .fill(Color.white.opacity(0.22))
                                .frame(width: 1, height: 9)
                        }
                        Text("gemini-2.5-pro")
                            .foregroundStyle(Color.white.opacity(0.60))
                        Rectangle()
                            .fill(Color.white.opacity(0.22))
                            .frame(width: 1, height: 9)
                        Text("2m")
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.55))
                        MeonProviderBrandIcon(provider: .antigravity, size: 14)
                    }
                    .font(.system(size: 10))
                }

                HStack(spacing: 6) {
                    Text("工作中")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(MeonAccent.cyan)
                    Text("·")
                        .foregroundStyle(Color.white.opacity(0.38))
                    Text("汇总文档，准备更新说明")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Image(systemName: "hare.circle")
                            .font(.system(size: 10.5))
                        Text("\(liveTokPerSec) tok/s")
                        Rectangle().fill(Color.white.opacity(0.20)).frame(width: 1, height: 9)
                        Text("128K tok")
                    }
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.60))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background {
                ZStack {
                    cardShape.fill(Color(red: 0.048, green: 0.056, blue: 0.086).opacity(isClassic ? 0.92 : 0.80))
                    MeonTaskProgressBackgroundView(
                        state: .running,
                        effect: activePreviewEffect,
                        progressFraction: liveProgress,
                        animated: isLiveAnimated
                    )
                    .opacity(0.66)
                }
                .clipShape(cardShape)
            }
            .overlay(cardShape.strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
        }
        .padding(8)
        .frame(maxWidth: 440)
        .background {
            let degreeNorm = max(0.0, min(1.0, (cfg.glassDegree - 0.2) / 0.6))
            let tintNorm = max(0.0, min(1.0, cfg.glassTint / 0.55))
            let tintAlpha = (1.0 - degreeNorm) * 0.22 + tintNorm * 0.26
            if !isClassic && !isSnapshotRender, #available(macOS 26.0, *) {
                let tint = Color(red: 0.04, green: 0.05, blue: 0.075).opacity(tintAlpha)
                shellShape
                    .fill(Color.clear)
                    .glassEffect(tintAlpha > 0.005 ? .clear.tint(tint) : .clear, in: shellShape)
                    .materialActiveAppearance(.active)
                    .environment(\.appearsActive, true)
            } else if !isClassic {
                ZStack {
                    shellShape.fill(Color(red: 0.065, green: 0.08, blue: 0.115).opacity(0.42 + tintAlpha * 0.40))
                    shellShape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), Color.clear, Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            } else {
                shellShape.fill(Color(red: 0.08, green: 0.09, blue: 0.115).opacity(0.95))
            }
        }
        .overlay {
            if !isClassic && !isSnapshotRender, #available(macOS 26.0, *) {
                EmptyView()
            } else if !isClassic {
                MeonLiquidGlassRim(cornerRadius: 16, isDark: true)
            } else {
                shellShape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
            }
        }
        .meonShellShadow(visible: isClassic || isSnapshotRender, color: Color.black.opacity(0.32), radius: 12, y: 5)
    }

    @ViewBuilder
    private func previewWidgetChip(_ id: MeonWidgetID, cfg: MeonBarLayoutConfig, previewGlass: Bool) -> some View {
        let animated = isLiveAnimated
        switch id {
        case .aiActivity:
            MeonAgentActivityChip(
                store: hub.agentActivityStore,
                layoutStore: layoutStore,
                dockScale: 0.84,
                usesLiquidGlass: previewGlass,
                isHovered: false,
                orbAnimated: animated,
                allowInlineExpansion: false,
                previewOrbStateOverride: .working,
                onTap: {}
            )
        case .aiQuota:
            MeonAIQuotaChip(
                store: hub.aiQuotaStore,
                layoutStore: layoutStore,
                dockScale: 0.84,
                usesLiquidGlass: previewGlass,
                isHovered: false,
                orbAnimated: animated,
                onTap: {}
            )
        case .actionMail:
            MeonActionMailChip(
                store: hub.actionMailStore,
                dockScale: 0.84,
                usesLiquidGlass: previewGlass,
                isHovered: false,
                dockIconEffect: cfg.dockIconEffect,
                orbAnimated: animated,
                onTap: {}
            )
        case .systemMonitor:
            MeonSystemMonitorChip(
                store: hub.systemMonitorStore,
                layoutStore: layoutStore,
                dockScale: 0.84,
                usesLiquidGlass: previewGlass,
                isHovered: false,
                orbAnimated: animated,
                onTap: {}
            )
        case .remoteSuite:
            MeonRemoteSuiteChip(
                store: hub.remoteSuiteStore,
                dockScale: 0.84,
                usesLiquidGlass: previewGlass,
                isHovered: false,
                dockIconEffect: cfg.dockIconEffect,
                orbAnimated: animated,
                onTap: {}
            )
        }
    }

    private func sampleMiniDockStrip(cfg: MeonBarLayoutConfig, isClassic: Bool, tintOpacity: Double) -> some View {
        let dockShape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        let previewGlass = !isClassic && !isSnapshotRender
        let baseIcon = max(28.0, min(64.0, (settingsStore.dockPanelHeight.points * 40.0 / 54.0).rounded()))
        let previewRatio = cfg.hoverMagnificationEnabled ? max(1.0, CGFloat(cfg.hoverMaxIconSize) / baseIcon) : 1.0
        let previewBase: CGFloat = 33.6
        let previewMax: CGFloat = min(previewBase * 1.65, previewBase * previewRatio)
        let previewFolders = Array(pinnedFolderStore.folderPaths.prefix(2))
        let leftVisible = layoutStore.resolvedSlots(
            for: .left,
            folderPaths: previewFolders,
            trashBeforeFoldersHint: settingsStore.trashBeforeFolders,
            onlyVisible: true,
            showShelf: settingsStore.showShelf,
            showTrash: settingsStore.showTrash
        )
        let rightVisible = layoutStore.resolvedSlots(
            for: .right,
            folderPaths: previewFolders,
            trashBeforeFoldersHint: settingsStore.trashBeforeFolders,
            onlyVisible: true,
            showShelf: settingsStore.showShelf,
            showTrash: settingsStore.showTrash
        )
        let orderedKeys = previewOrderedKeys(leftVisible: leftVisible, rightVisible: rightVisible)
        let centers = orderedKeys.map { previewItemCenters[$0] ?? 0 }
        let exp = DockWaveMagnificationMath.evaluateExpandingStrip(
            pointerX: previewPointerX,
            restCenters: centers,
            baseIconSize: previewBase,
            maxIconSize: previewMax,
            waveStrength: previewPointerX == nil ? 0 : 1
        )
        let poseByKey: [String: DockWaveItemPose] = Dictionary(
            uniqueKeysWithValues: zip(orderedKeys, exp.poses)
        )

        return HStack(spacing: 2) {
            ForEach(leftVisible) { slot in
                previewPeripheralSlot(slot, sidePrefix: "left", cfg: cfg, previewGlass: previewGlass, poseByKey: poseByKey)
            }

            if !leftVisible.isEmpty {
                MeonZoneDivider(dockScale: 0.84)
                    .offset(x: exp.cumulativeOffset(at: (centers.prefix(leftVisible.count).last ?? 0) + 18))
            }

            if let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") {
                previewSlot(key: "center-finder", poseByKey: poseByKey) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: finderURL.path))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 33, height: 33)
                        .frame(width: 33.6, height: 44)
                }
            }
            if let safariURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") {
                previewSlot(key: "center-safari", poseByKey: poseByKey) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: safariURL.path))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 33, height: 33)
                        .frame(width: 33.6, height: 44)
                }
            }

            if !rightVisible.isEmpty {
                MeonZoneDivider(dockScale: 0.84)
                    .offset(x: exp.cumulativeOffset(at: (previewItemCenters["center-safari"] ?? 0) + 18))
            }

            ForEach(rightVisible) { slot in
                previewPeripheralSlot(slot, sidePrefix: "right", cfg: cfg, previewGlass: previewGlass, poseByKey: poseByKey)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 10 + exp.totalExpansion)
        .frame(height: 48)
        .coordinateSpace(name: "preview-mini-dock")
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case let .active(pt):
                previewPointerX = pt.x
            case .ended:
                withAnimation(.spring(response: 0.22, dampingFraction: 0.80)) {
                    previewPointerX = nil
                }
            }
        }
        .background {
            let degreeNorm = max(0.0, min(1.0, (cfg.glassDegree - 0.2) / 0.6))
            let tintNorm = max(0.0, min(1.0, cfg.glassTint / 0.55))
            let tintAlpha = (1.0 - degreeNorm) * 0.18 + tintNorm * 0.24
            if !isClassic && !isSnapshotRender, #available(macOS 26.0, *) {
                let tint = Color(red: 0.04, green: 0.05, blue: 0.075).opacity(tintAlpha)
                dockShape
                    .fill(Color.clear)
                    .glassEffect(tintAlpha > 0.005 ? .clear.tint(tint) : .clear, in: dockShape)
                    .materialActiveAppearance(.active)
                    .environment(\.appearsActive, true)
            } else if !isClassic {
                ZStack {
                    dockShape.fill(Color(red: 0.065, green: 0.08, blue: 0.115).opacity(0.42 + tintAlpha * 0.40))
                    dockShape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), Color.clear, Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            } else {
                dockShape.fill(Color(red: 0.08, green: 0.09, blue: 0.115).opacity(0.94))
            }
        }
        .overlay {
            if !isClassic && !isSnapshotRender, #available(macOS 26.0, *) {
                EmptyView()
            } else if !isClassic {
                MeonLiquidGlassRim(cornerRadius: 17, isDark: true)
            } else {
                dockShape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.65)
            }
        }
        .meonShellShadow(visible: isClassic || isSnapshotRender, color: Color.black.opacity(0.30), radius: 10, y: 4)
        .offset(x: (exp.rightExpansion - exp.leftExpansion) * 0.5)
    }

    @ViewBuilder
    private func previewPeripheralSlot(
        _ slot: MeonDockSlotItem,
        sidePrefix: String,
        cfg: MeonBarLayoutConfig,
        previewGlass: Bool,
        poseByKey: [String: DockWaveItemPose]
    ) -> some View {
        let key = "\(sidePrefix)-\(slot.id)"
        switch slot {
        case let .widget(w):
            previewSlot(key: key, poseByKey: poseByKey) {
                previewWidgetChip(w, cfg: cfg, previewGlass: previewGlass)
            }
        case .shelf:
            previewSlot(key: key, poseByKey: poseByKey) {
                ShelfTrayArt(size: 27, lifted: false)
                    .frame(width: 33.6, height: 44)
            }
        case let .folder(path):
            previewSlot(key: key, poseByKey: poseByKey) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 31, height: 31)
                    .frame(width: 33.6, height: 44)
            }
        case .trash:
            previewSlot(key: key, poseByKey: poseByKey) {
                Image(nsImage: TrashIconArt.image(isFull: false, ejects: false, points: 30, displayScale: 2.0, allowsRendering: true))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 30, height: 30)
                    .frame(width: 33.6, height: 44)
            }
        }
    }

    private func previewOrderedKeys(leftVisible: [MeonDockSlotItem], rightVisible: [MeonDockSlotItem]) -> [String] {
        var keys: [String] = leftVisible.map { "left-\($0.id)" }
        keys.append("center-finder")
        keys.append("center-safari")
        keys.append(contentsOf: rightVisible.map { "right-\($0.id)" })
        return keys
    }

    private func previewSlot<Content: View>(
        key: String,
        poseByKey: [String: DockWaveItemPose],
        @ViewBuilder content: () -> Content
    ) -> some View {
        let pose = poseByKey[key] ?? .identity
        return content()
            .allowsHitTesting(false)
            .scaleEffect(pose.scale, anchor: UnitPoint(x: 0.5, y: 0.86))
            .offset(x: pose.offsetX)
            .zIndex(pose.scale > 1.002 ? Double(pose.scale) : 0)
            .background(
                GeometryReader { geo in
                    let mid = geo.frame(in: .named("preview-mini-dock")).midX
                    Color.clear
                        .onAppear { previewItemCenters[key] = mid }
                        .onChange(of: mid) { _, next in previewItemCenters[key] = next }
                }
            )
    }
}

private struct MeonTaskEffectCardStyle: ButtonStyle {
    let effect: MeonTaskProgressEffect
    let selected: Bool
    var inRandomPool: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    private var previewProgress: Double {
        switch effect {
        case .stateSmoke: return 0.52
        case .diamondFront: return 0.62
        case .quantumNoise: return 0.64
        case .liquidWave: return 0.60
        case .honeycomb: return 0.63
        case .fiberThreads: return 0.65
        case .auroraCurtain: return 0.61
        case .pulseMatrix: return 0.64
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let previewShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let outerShape = RoundedRectangle(cornerRadius: 13, style: .continuous)

        VStack(spacing: 5) {
            ZStack {
                previewShape.fill(Color(red: 0.07, green: 0.08, blue: 0.12))
                MeonTaskProgressBackgroundView(
                    state: .running,
                    effect: effect,
                    progressFraction: previewProgress,
                    animated: false
                )
            }
            .frame(height: 44)
            .clipShape(previewShape)
            .overlay(previewShape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
            .padding(3)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.10 : (hovered ? 0.06 : 0.025)),
                in: outerShape
            )
            .overlay(
                outerShape.strokeBorder(
                    selected
                        ? Color.accentColor
                        : (inRandomPool ? Color.accentColor.opacity(0.32) : .clear),
                    lineWidth: selected ? 2 : 1
                )
            )
            .allowsHitTesting(false)

            configuration.label
                .font(.system(size: 11, weight: (selected || inRandomPool) ? .medium : .regular))
                .foregroundStyle(selected ? .primary : (inRandomPool ? Color.primary.opacity(0.86) : .secondary))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: hovered)
        .onHover { hovered = $0 }
        .onDisappear { hovered = false }
    }
}

private struct MeonDockIconEffectCardStyle: ButtonStyle {
    let effect: MeonTaskProgressEffect
    let selected: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let previewShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let tileShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let outerShape = RoundedRectangle(cornerRadius: 13, style: .continuous)

        let quotaPreview = MeonQuotaTileVisual(
            provider: .antigravity,
            tier: .healthy,
            fillFraction: 0.86,
            primaryText: "86%",
            secondaryText: "3h",
            motionSpeed: 0.62,
            cacheKey: "preview-quota-green"
        )
        let sysMonPreview = MeonTelemetryOrbVisual(
            tier: .moderate,
            temperatureText: "58°",
            cpuPercentText: "44%",
            cpuFraction: 0.44,
            motionSpeed: 0.70,
            cacheKey: "preview-sysmon-blue"
        )

        VStack(spacing: 6) {
            ZStack {
                previewShape.fill(Color(red: 0.06, green: 0.08, blue: 0.12))

                HStack(spacing: 10) {
                    ZStack {
                        tileShape.fill(Color(red: 0.075, green: 0.063, blue: 0.098))
                        MeonTaskProgressBackgroundView(
                            profile: .forQuota(visual: quotaPreview),
                            effect: effect,
                            progressFraction: quotaPreview.fillFraction,
                            verticalFill: true,
                            animated: false
                        )
                        VStack(spacing: -1) {
                            Text("86%")
                                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.96))
                            Text("3h")
                                .font(.system(size: 7.5, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.68))
                        }
                    }
                    .frame(width: 32, height: 32)
                    .clipShape(tileShape)
                    .overlay(tileShape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))

                    ZStack {
                        tileShape.fill(Color(red: 0.075, green: 0.063, blue: 0.098))
                        MeonTaskProgressBackgroundView(
                            profile: .forSystemMonitor(visual: sysMonPreview),
                            effect: effect,
                            progressFraction: sysMonPreview.cpuFraction,
                            verticalFill: true,
                            animated: false
                        )
                        VStack(spacing: -1) {
                            Text("58°")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.96))
                            Text("44%")
                                .font(.system(size: 7.5, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.70))
                        }
                    }
                    .frame(width: 32, height: 32)
                    .clipShape(tileShape)
                    .overlay(tileShape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
                }
            }
            .frame(height: 46)
            .clipShape(previewShape)
            .overlay(previewShape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
            .padding(3)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.10 : (hovered ? 0.06 : 0.025)),
                in: outerShape
            )
            .overlay(
                outerShape.strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
            )
            .allowsHitTesting(false)

            configuration.label
                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? .primary : .secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: hovered)
        .onHover { hovered = $0 }
        .onDisappear { hovered = false }
    }
}

// MARK: - General Page (Appearance, Language, Launch at Login, Auto-Popup, Tungsten Dock Setup Guide)

struct MeonGeneralSettingsPage: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var settingsStore: AppSettingsStore
    var launchAtLoginService: (any LaunchAtLoginServicing)? = nil
    var nativeDockService: (any NativeDockPreferencesServicing)? = nil
    var onShowWelcomeGuide: (() -> Void)? = nil
    var onRequestRestartForLanguage: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    @State private var launchState: LaunchAtLoginState = .off
    @State private var launchStatusMessage: String?
    @State private var dockSelection = WelcomeGuideSelection.recommended
    @State private var dockAutohideState: NativeDockAutohideState?
    @State private var dockActionFeedback: String?
    @State private var languageRefreshTick = 0

    private let stayDurationOptions = [3, 4, 5, 8, 10, 15]

    private var languageBinding: Binding<AppLanguageOption> {
        Binding<AppLanguageOption>(
            get: {
                _ = languageRefreshTick
                return Self.readLanguageOption()
            },
            set: { next in
                let prev = Self.readLanguageOption()
                guard next != prev else { return }
                UserDefaults.standard.set(next.appleLanguagesValue, forKey: "AppleLanguages")
                languageRefreshTick &+= 1
                onRequestRestartForLanguage?()
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            MeonSettingsSection(title: "语言与启动") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(title: "语言", symbol: "globe", iconColor: Color(nsColor: .systemBlue)) {
                        Picker("", selection: languageBinding) {
                            ForEach(AppLanguageOption.allCases, id: \.self) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "开机自动启动",
                        subtitle: launchSubtitle,
                        symbol: "power.circle.fill",
                        iconColor: Color(nsColor: .systemGreen)
                    ) {
                        HStack(spacing: 8) {
                            if launchState == .requiresApproval {
                                Button("打开登录项") {
                                    launchAtLoginService?.openSystemSettings()
                                }
                                .controlSize(.small)
                            }
                            Toggle("", isOn: Binding(
                                get: { launchState == .on },
                                set: { enabled in toggleLaunchAtLogin(enabled) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .disabled(launchState == .unsupported || launchAtLoginService == nil)
                        }
                    }
                }
            }

            MeonSettingsSection(title: "任务提醒") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "任务自动弹出",
                        subtitle: "待确认、完成或异常时自动弹出，不抢输入焦点",
                        symbol: "macwindow.badge.plus",
                        iconColor: Color(nsColor: .systemPurple)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { hub.layoutStore.config.autoPopupLiveAlerts },
                            set: { hub.layoutStore.setAutoPopupLiveAlerts($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "停留时长",
                        symbol: "timer",
                        iconColor: Color(nsColor: .systemOrange)
                    ) {
                        Picker("", selection: Binding(
                            get: { closestStayDuration(hub.layoutStore.config.autoPopupDurationSeconds) },
                            set: { hub.layoutStore.setAutoPopupDurationSeconds($0) }
                        )) {
                            ForEach(stayDurationOptions, id: \.self) { sec in
                                Text("\(sec) 秒").tag(sec)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                        .disabled(!hub.layoutStore.config.autoPopupLiveAlerts)
                    }
                }
            }

            MeonSettingsSection(title: "系统程序坞") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "程序坞状态",
                        subtitle: dockAutohideStatusText,
                        symbol: "dock.rectangle",
                        iconColor: Color(nsColor: .systemIndigo)
                    ) {
                        HStack(spacing: 8) {
                            Text(dockAutohideState?.enabled == true ? "已自动隐藏" : "常驻显示")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(
                                    dockAutohideState?.enabled == true
                                        ? MeonAccent.adaptiveEmerald(colorScheme)
                                        : .secondary
                                )
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    (dockAutohideState?.enabled == true
                                        ? MeonAccent.adaptiveEmerald(colorScheme).opacity(0.14)
                                        : Color.primary.opacity(0.06)),
                                    in: Capsule()
                                )

                            if let onShowWelcomeGuide {
                                Button("打开引导") { onShowWelcomeGuide() }
                                    .controlSize(.small)
                            }
                        }
                    }

                    MeonSettingsDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("隐藏系统程序坞（底边不误触唤醒）", isOn: $dockSelection.hidesDock)
                        Toggle("最小化使用缩放效果", isOn: $dockSelection.usesScaleMinimizeEffect)
                        Toggle("窗口最小化至应用图标", isOn: $dockSelection.minimizesIntoAppIcon)
                        Toggle("关闭程序坞图标弹跳", isOn: $dockSelection.stopsAttentionBounce)
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12.5))
                    .padding(.horizontal, MeonSettingsMetrics.iconInset + 4)
                    .padding(.vertical, 12)

                    MeonSettingsDivider()

                    HStack(spacing: 10) {
                        Text(dockActionFeedback ?? "应用推荐设置时屏幕会短暂刷新一次 Dock。")
                            .font(MeonSettingsMetrics.detailFont)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 8)

                        if let nativeDockService {
                            Button("恢复系统默认") {
                                Task {
                                    do {
                                        try await nativeDockService.restoreAutohideToSystemDefault()
                                        dockAutohideState = await nativeDockService.currentAutohideState()
                                        dockActionFeedback = "已恢复系统 Dock 默认显示"
                                    } catch {
                                        dockActionFeedback = error.localizedDescription
                                    }
                                }
                            }
                            .controlSize(.small)

                            Button("应用推荐设置") {
                                do {
                                    try nativeDockService.apply(recommendations: dockSelection.recommendations(hideDelay: AppSettingsStore.neverWakeDelay))
                                    Task {
                                        dockAutohideState = await nativeDockService.currentAutohideState()
                                    }
                                    dockActionFeedback = "推荐配置已写入并重启系统 Dock"
                                } catch {
                                    dockActionFeedback = error.localizedDescription
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(dockSelection.isEmpty)
                        }
                    }
                    .padding(.horizontal, MeonSettingsMetrics.iconInset + 4)
                    .padding(.vertical, 11)
                }

                // Mandatory recovery hint per Tungsten Edge guide (plain text ⌥⌘D, never a keyEquivalent)
                MeonSettingsNote(text: "随时按 ⌥⌘D 可立即唤回或隐藏系统 Dock；也可右键底栏随时调整。")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard !isSnapshotRender else { return }
            Task {
                await refreshLaunchAndDockState()
            }
        }
        .task {
            guard !isSnapshotRender else { return }
            await refreshLaunchAndDockState()
        }
    }

    private func refreshLaunchAndDockState() async {
        if let launchAtLoginService {
            launchState = await launchAtLoginService.currentState()
        }
        if let nativeDockService {
            dockAutohideState = await nativeDockService.currentAutohideState()
        }
    }

    private var launchSubtitle: String? {
        if let launchStatusMessage { return launchStatusMessage }
        switch launchState {
        case .on, .off: return nil
        case .requiresApproval: return "需在「系统设置 › 通用 › 登录项」中批准"
        case .unsupported: return "当前安装路径不支持写入登录项"
        }
    }

    private var dockAutohideStatusText: String {
        if let state = dockAutohideState {
            if state.enabled {
                if let d = state.delay, d >= 100 {
                    return "已自动隐藏（底边防误触唤醒）"
                }
                return "已开启自动隐藏"
            }
            return "自动隐藏后可避免与底栏重叠"
        }
        return "自动隐藏后可避免与底栏重叠"
    }

    private func closestStayDuration(_ current: Int) -> Int {
        stayDurationOptions.min(by: { abs($0 - current) < abs($1 - current) }) ?? 5
    }

    private func toggleLaunchAtLogin(_ enabled: Bool) {
        guard let launchAtLoginService else { return }
        do {
            try launchAtLoginService.setEnabled(enabled)
            Task {
                launchState = await launchAtLoginService.currentState()
                launchStatusMessage = nil
            }
        } catch {
            launchStatusMessage = error.localizedDescription
        }
    }

    private static func readLanguageOption() -> AppLanguageOption {
        let bundleID = (Bundle.main.bundleIdentifier ?? "") as CFString
        let value = CFPreferencesCopyAppValue("AppleLanguages" as CFString, bundleID) as? [String]
        return AppLanguageOption.current(
            appDomainValue: value,
            effectiveLocalization: Bundle.main.preferredLocalizations.first ?? "en"
        )
    }
}

// MARK: - Agents & Permissions Page (QuotaView AgentIntegrationSettings Spec)

private struct MeonAgentProbeSummary: Sendable {
    var installed: Set<MeonAgentID> = []
    var installedTerminals: [String] = []
}

struct MeonAgentsSettingsPage: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore
    @ObservedObject private var quotaStore: MeonAIQuotaStore

    init(hub: MeonBarHub, layoutStore: MeonBarLayoutStore) {
        self.hub = hub
        self.layoutStore = layoutStore
        self._quotaStore = ObservedObject(wrappedValue: hub.aiQuotaStore)
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    @State private var accessibilityGranted = AXIsProcessTrusted()
    @State private var terminalAutomation: [TerminalApp: TerminalPermission] = [:]
    @State private var probe = MeonAgentProbeSummary()
    @State private var isProbingAgents = false
    @State private var expandedAgent: MeonAgentID?
    @State private var copiedSocket = false

    private enum TerminalApp: String, CaseIterable {
        case terminal = "com.apple.Terminal"
        case iTerm2 = "com.googlecode.iterm2"
        case ghostty = "com.mitchellh.ghostty"
        case warp = "dev.warp.Warp-Stable"

        var name: String {
            switch self {
            case .terminal: return "Terminal"
            case .iTerm2: return "iTerm2"
            case .ghostty: return "Ghostty"
            case .warp: return "Warp"
            }
        }

        var supportsAutomationCheck: Bool { self == .terminal || self == .iTerm2 }
    }

    private enum TerminalPermission {
        case granted, denied, notPrompted, ready
    }

    var body: some View {
        let snapshotsByProvider = Dictionary(
            quotaStore.snapshots.map { ($0.provider, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            MeonSettingsSection(title: "权限与联动") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "辅助功能权限",
                        subtitle: "用于底栏快捷审批与会话窗口跳转",
                        symbol: "accessibility",
                        iconColor: Color(nsColor: .systemBlue)
                    ) {
                        HStack(spacing: 8) {
                            Text(accessibilityGranted ? "已授权" : "未授权")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(accessibilityGranted ? MeonAccent.adaptiveEmerald(colorScheme) : .secondary)

                            Toggle("辅助功能权限", isOn: Binding(
                                get: { accessibilityGranted },
                                set: { _ in openAccessibilityPreferences(prompt: !accessibilityGranted) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                        }
                    }

                    ForEach(installedTerminalApps, id: \.rawValue) { term in
                        MeonSettingsDivider()
                        let perm = terminalAutomation[term] ?? .ready
                        MeonSettingsSymbolRow(
                            title: "\(term.name) 终端跳转",
                            subtitle: "点击会话卡片时聚焦对应标签页",
                            symbol: "terminal.fill",
                            iconColor: Color(nsColor: .systemTeal)
                        ) {
                            Button(terminalButtonLabel(perm, for: term)) {
                                openTerminalAutomationPreferences(term)
                            }
                            .controlSize(.small)
                        }
                    }

                    MeonSettingsDivider()

                    let listening = hub.agentActivityStore.socketListening
                    let rawSocketPath = hub.agentActivityStore.socketPath.isEmpty
                        ? (NSHomeDirectory() + "/.meonbar/agent-activity.sock")
                        : hub.agentActivityStore.socketPath
                    let socketPath = NSString(string: rawSocketPath).expandingTildeInPath

                    MeonSettingsSymbolRow(
                        title: "本地 Hook Socket 通道",
                        subtitle: socketPath,
                        symbol: "cable.connector",
                        iconColor: Color(nsColor: .systemIndigo)
                    ) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(listening ? MeonAccent.adaptiveEmerald(colorScheme) : Color(nsColor: .tertiaryLabelColor))
                                .frame(width: 6, height: 6)

                            Button(copiedSocket ? "已复制" : "复制路径") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(socketPath, forType: .string)
                                copiedSocket = true
                                Task {
                                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                                    copiedSocket = false
                                }
                            }
                            .controlSize(.small)

                            Toggle("", isOn: Binding(
                                get: { layoutStore.config.hookSocketEnabled },
                                set: { layoutStore.setHookSocketEnabled($0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                        }
                    }
                }
            }

            MeonSettingsSection(
                title: "已支持工具",
                accessory: {
                    let busy = isProbingAgents || quotaStore.isRefreshing
                    Button {
                        refreshAllAgentStates(forceRemote: true)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                            Text(busy ? "刷新中" : "刷新")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                    }
                    .controlSize(.small)
                    .disabled(busy)
                    .help("同步登录账号与实时额度")
                }
            ) {
                MeonSettingsCard {
                    ForEach(Array(MeonAgentID.allCases.enumerated()), id: \.element.id) { index, agent in
                        if index > 0 {
                            MeonSettingsDivider()
                        }
                        agentRow(agent, quotaSnapshots: snapshotsByProvider)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard !isSnapshotRender else { return }
            refreshAllAgentStates(forceRemote: false)
        }
        .task {
            let discovered = await Task.detached(priority: .utility) {
                Self.probeLocalAgents()
            }.value
            probe = discovered
            if !isSnapshotRender {
                accessibilityGranted = AXIsProcessTrusted()
                refreshTerminalAutomation()
                quotaStore.refresh(forceRemote: false)
            }
        }
    }

    private func refreshAllAgentStates(forceRemote: Bool) {
        accessibilityGranted = AXIsProcessTrusted()
        refreshTerminalAutomation()
        quotaStore.refresh(forceRemote: forceRemote)
        hub.agentActivityStore.refreshPassiveSessions()
        guard !isProbingAgents else { return }
        isProbingAgents = true
        Task {
            let discovered = await Task.detached(priority: .utility) {
                Self.probeLocalAgents()
            }.value
            probe = discovered
            isProbingAgents = false
        }
    }

    private var installedTerminalApps: [TerminalApp] {
        let installed = TerminalApp.allCases.filter { probe.installedTerminals.contains($0.rawValue) }
        return installed.isEmpty ? [.terminal] : installed
    }

    @ViewBuilder
    private func agentRow(_ agent: MeonAgentID, quotaSnapshots: [AIProviderKind: AIProviderQuotaSnapshot]) -> some View {
        let enabled = layoutStore.isAgentEnabled(agent)
        let quotaSnap = agent.quotaProvider.flatMap { quotaSnapshots[$0] }
        let quotaAvailable = quotaSnap?.isAvailable ?? false
        let installedLocally = probe.installed.contains(agent) || quotaAvailable
        let isExpanded = expandedAgent == agent
        let isPrimaryQuota = enabled && (agent.quotaProvider.map { quotaStore.primaryProvider == $0 } ?? false)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MeonSettingsMetrics.iconGap) {
                Button {
                    withAnimation(MeonMotion.expandSpring) {
                        expandedAgent = isExpanded ? nil : agent
                    }
                } label: {
                    HStack(spacing: MeonSettingsMetrics.iconGap) {
                        MeonAgentBrandIcon(
                            agent: agent,
                            size: MeonSettingsMetrics.agentIconSize,
                            muted: !enabled
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(agent.displayName)
                                    .font(MeonSettingsMetrics.titleFont)
                                    .foregroundStyle(.primary)

                                if isPrimaryQuota {
                                    Text("主显")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(MeonAccent.adaptiveEmerald(colorScheme))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(MeonAccent.adaptiveEmerald(colorScheme).opacity(0.14), in: Capsule())
                                        .help("底栏 AI 用量图标优先展示此工具")
                                }
                            }

                            Text(quotaSnap?.accountLabel ?? agent.capabilitySummary)
                                .font(MeonSettingsMetrics.detailFont)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        HStack(spacing: 5) {
                            Image(systemName: statusSymbol(enabled: enabled, installed: installedLocally))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(statusColor(enabled: enabled, installed: installedLocally))
                            Text(statusText(enabled: enabled, installed: installedLocally))
                                .font(MeonSettingsMetrics.detailFont)
                                .foregroundStyle(.secondary)
                            MeonDisclosureChevron(
                                isExpanded: isExpanded,
                                size: 9.5,
                                color: .secondary.opacity(0.65)
                            )
                        }
                    }
                    .padding(.vertical, MeonSettingsMetrics.rowVerticalInset)
                    .frame(maxWidth: .infinity, minHeight: MeonSettingsMetrics.rowMinHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let qp = agent.quotaProvider, !isPrimaryQuota, enabled {
                    Button("设为主显") {
                        quotaStore.primaryProvider = qp
                    }
                    .controlSize(.small)
                    .help("将此工具设为底栏 AI 用量图标与浮层优先展示对象")
                }

                Toggle("", isOn: Binding(
                    get: { enabled },
                    set: { newValue in
                        layoutStore.setAgent(agent, enabled: newValue)
                        if !newValue, agent.quotaProvider == quotaStore.primaryProvider {
                            let fallback = MeonAgentID.allCases.first { candidate in
                                layoutStore.isAgentEnabled(candidate) && candidate.quotaProvider != nil
                            }?.quotaProvider ?? .antigravity
                            quotaStore.primaryProvider = fallback
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }
            .padding(.leading, MeonSettingsMetrics.iconInset)
            .padding(.trailing, MeonSettingsMetrics.cardInset)

            MeonCollapsibleSection(
                isExpanded: isExpanded,
                bottomSpacing: 12,
                alwaysMounted: false
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    if agent.supportsInlineApproval {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("底栏快捷审批与回复")
                                    .font(.system(size: 12, weight: .medium))
                                if agent == .antigravity && !accessibilityGranted {
                                    Text("需先开启上方辅助功能权限")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { layoutStore.isInlineApprovalEnabled(agent) },
                                set: { layoutStore.setInlineApproval(agent, enabled: $0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                        }
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("配置目录")
                                .font(.system(size: 12, weight: .medium))
                            Text(agent.configPathDisplay)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("打开目录") {
                            let expanded = NSString(string: agent.configPathDisplay).expandingTildeInPath
                            let url = URL(fileURLWithPath: expanded)
                            if FileManager.default.fileExists(atPath: url.path) {
                                NSWorkspace.shared.activateFileViewerSelecting([url])
                            } else {
                                NSWorkspace.shared.activateFileViewerSelecting([url.deletingLastPathComponent()])
                            }
                        }
                        .controlSize(.small)
                    }
                }
                .padding(.leading, MeonSettingsMetrics.iconInset + MeonSettingsMetrics.agentIconSize + MeonSettingsMetrics.iconGap)
                .padding(.trailing, MeonSettingsMetrics.cardInset)
            }
        }
    }

    private func statusSymbol(enabled: Bool, installed: Bool) -> String {
        if !enabled { return "minus.circle" }
        return installed ? "checkmark.circle.fill" : "clock"
    }

    private func statusColor(enabled: Bool, installed: Bool) -> Color {
        if !enabled { return Color(nsColor: .tertiaryLabelColor) }
        return installed ? MeonAccent.adaptiveEmerald(colorScheme) : Color(nsColor: .systemOrange)
    }

    private func statusText(enabled: Bool, installed: Bool) -> String {
        if !enabled { return "已停用" }
        return installed ? "已接入" : "未检测到"
    }

    private func terminalButtonLabel(_ perm: TerminalPermission, for app: TerminalApp) -> String {
        guard app.supportsAutomationCheck else { return "已就绪" }
        switch perm {
        case .granted: return "已授权"
        case .ready: return "已就绪"
        case .denied: return "未授权 · 打开设置"
        case .notPrompted: return "请求授权"
        }
    }

    private func openAccessibilityPreferences(prompt: Bool) {
        if prompt && !AXIsProcessTrusted() {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func openTerminalAutomationPreferences(_ app: TerminalApp) {
        let currentPerm = terminalAutomation[app] ?? .ready
        if app.supportsAutomationCheck && currentPerm == .notPrompted {
            let bundleID = app.rawValue
            Task {
                let updated = await Task.detached(priority: .userInitiated) {
                    Self.queryTerminalAutomationPermission(bundleID: bundleID, askUserIfNeeded: true)
                }.value
                terminalAutomation[app] = updated
                if updated == .denied,
                   let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                    NSWorkspace.shared.open(url)
                }
            }
            return
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    private func refreshTerminalAutomation() {
        let terms = installedTerminalApps
        Task {
            let resolved = await Task.detached(priority: .utility) {
                var next: [TerminalApp: TerminalPermission] = [:]
                for term in terms {
                    guard term.supportsAutomationCheck else {
                        next[term] = .ready
                        continue
                    }
                    next[term] = Self.queryTerminalAutomationPermission(bundleID: term.rawValue, askUserIfNeeded: false)
                }
                return next
            }.value
            terminalAutomation = resolved
        }
    }

    nonisolated private static func queryTerminalAutomationPermission(
        bundleID: String,
        askUserIfNeeded: Bool
    ) -> TerminalPermission {
        guard let data = bundleID.data(using: .utf8) else { return .ready }
        var desc = AEDesc()
        let created = data.withUnsafeBytes { raw -> OSErr in
            guard let ptr = raw.baseAddress else { return OSErr(-50) }
            return AECreateDesc(typeApplicationBundleID, ptr, data.count, &desc)
        }
        guard created == noErr else { return .ready }
        defer { AEDisposeDesc(&desc) }

        let status = AEDeterminePermissionToAutomateTarget(&desc, typeWildCard, typeWildCard, askUserIfNeeded)
        switch status {
        case noErr:
            return .granted
        case OSStatus(procNotFound): // -600: target terminal simply is not open
            return .ready
        case OSStatus(errAEEventWouldRequireUserConsent): // -1744
            return .notPrompted
        case OSStatus(errAEEventNotPermitted): // -1743
            return .denied
        default:
            return .ready
        }
    }

    nonisolated private static func probeLocalAgents() -> MeonAgentProbeSummary {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        var installedAgents: Set<MeonAgentID> = []

        for agent in MeonAgentID.allCases {
            if MeonAIQuotaStore.isAgentInstalledLocally(agent, home: homeURL) {
                installedAgents.insert(agent)
            }
        }

        let terminals = TerminalApp.allCases
            .filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.rawValue) != nil }
            .map(\.rawValue)

        return MeonAgentProbeSummary(installed: installedAgents, installedTerminals: terminals)
    }
}

struct MeonBarSettingsPane: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var layoutStore: MeonBarLayoutStore

    var body: some View {
        MeonAppearanceSettingsPage(hub: hub, layoutStore: layoutStore)
    }
}

// MARK: - Standalone QuotaView-Style Split Settings View for Preview Console & Settings Snapshots

struct MeonBarPreviewSettingsView: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject var settingsStore: AppSettingsStore
    var launchAtLoginService: (any LaunchAtLoginServicing)? = nil
    var nativeDockService: (any NativeDockPreferencesServicing)? = nil
    @StateObject private var tabState: SettingsTabState
    var previewHeight: CGFloat = MeonSettingsMetrics.windowHeight
    var onClose: (() -> Void)? = nil

    @State private var showsQuitConfirmation = false
    @State private var showsLanguageRestartAlert = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        hub: MeonBarHub,
        settingsStore: AppSettingsStore,
        launchAtLoginService: (any LaunchAtLoginServicing)? = nil,
        nativeDockService: (any NativeDockPreferencesServicing)? = nil,
        initialTab: SettingsTab = .meonBar,
        previewHeight: CGFloat = MeonSettingsMetrics.windowHeight,
        onClose: (() -> Void)? = nil
    ) {
        self.hub = hub
        self.settingsStore = settingsStore
        self.launchAtLoginService = launchAtLoginService
        self.nativeDockService = nativeDockService
        self._tabState = StateObject(wrappedValue: SettingsTabState(initial: initialTab))
        self.previewHeight = previewHeight
        self.onClose = onClose
    }

    private static let previewNavigationGroups: [[SettingsTab]] = [
        [.general, .meonBar, .advanced, .aiProviders, .remoteControl, .actionMail],
        [.about],
    ]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MeonSettingsMetrics.outerCornerRadius, style: .continuous)

        HStack(spacing: 0) {
            sidebar
                .frame(width: MeonSettingsMetrics.sidebarWidth)
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor).opacity(contrast == .increased ? 1.0 : 0.45))
                        .frame(width: contrast == .increased ? 1.0 : 0.5)
                        .allowsHitTesting(false)
                }

            ZStack(alignment: .top) {
                Rectangle()
                    .fill(MeonSettingsPalette.canvas)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
                        switch tabState.selected {
                        case .general, .diagnostics:
                            MeonGeneralSettingsPage(
                                hub: hub,
                                settingsStore: settingsStore,
                                launchAtLoginService: launchAtLoginService,
                                nativeDockService: nativeDockService,
                                onRequestRestartForLanguage: { showsLanguageRestartAlert = true }
                            )
                        case .meonBar:
                            MeonAppearanceSettingsPage(
                                hub: hub,
                                layoutStore: hub.layoutStore,
                                settingsStore: settingsStore,
                                pinnedFolderStore: PinnedFolderStore(defaults: MeonBarPreviewRunner.isolatedPreviewDefaults)
                            )
                        case .advanced:
                            MeonDockLayoutSettingsPage(
                                hub: hub,
                                layoutStore: hub.layoutStore,
                                settingsStore: settingsStore,
                                pinnedFolderStore: PinnedFolderStore(defaults: MeonBarPreviewRunner.isolatedPreviewDefaults)
                            )
                        case .aiProviders:
                            MeonAgentsSettingsPage(hub: hub, layoutStore: hub.layoutStore)
                        case .remoteControl:
                            MeonRemoteControlSettingsPage(store: hub.remoteSuiteStore)
                        case .actionMail:
                            MeonActionMailSettingsPage(store: hub.actionMailStore)
                        case .about:
                            MeonAboutSettingsPage()
                        }
                    }
                    .frame(maxWidth: MeonSettingsMetrics.contentMaxWidth, alignment: .topLeading)
                    .padding(.horizontal, MeonSettingsMetrics.contentInset)
                    .padding(.top, MeonSettingsMetrics.headerHeight + MeonSettingsMetrics.pageTopInset)
                    .padding(.bottom, MeonSettingsMetrics.pageBottomInset)
                    .frame(maxWidth: .infinity)
                    .id(tabState.selected)
                    .transition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: tabState.selected)
                }

                detailHeader
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { MeonSettingsSidebarBackdrop() }
        .clipShape(shape)
        .frame(width: MeonSettingsMetrics.windowWidth, height: previewHeight)
        .ignoresSafeArea(.container, edges: .top)
        .alert("退出 Meonest？", isPresented: $showsQuitConfirmation) {
            Button("取消", role: .cancel) {}
            Button("退出", role: .destructive) {
                AppDelegate.requestTermination()
            }
        } message: {
            Text("底栏与后台监控将同步停止。")
        }
        .alert("语言变更需重启生效", isPresented: $showsLanguageRestartAlert) {
            Button("稍后", role: .cancel) {}
            Button("立即重启") {
                let pid = ProcessInfo.processInfo.processIdentifier
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/sh")
                p.arguments = [
                    "-c",
                    "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; /usr/bin/open \"$2\"",
                    "meonbar-relaunch",
                    "\(pid)",
                    Bundle.main.bundleURL.path,
                ]
                try? p.run()
                AppDelegate.requestTermination()
            }
        } message: {
            Text("重启 Meonest 后切换为新语言。")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: MeonSettingsMetrics.headerHeight)
                .accessibilityHidden(true)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 20) {
                    ForEach(Array(Self.previewNavigationGroups.enumerated()), id: \.offset) { _, group in
                        VStack(spacing: 4) {
                            ForEach(group) { tab in
                                sidebarItem(tab)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 12)
                .padding(.bottom, 16)
            }

            Spacer(minLength: 0)

            Button(role: .destructive) {
                showsQuitConfirmation = true
            } label: {
                HStack(spacing: 8) {
                    Text("退出 Meonest")
                        .lineLimit(1)
                    Image(systemName: "power")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 20, height: 20)
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
            }
            .buttonStyle(MeonSettingsDestructiveGlassButtonStyle())
            .padding([.horizontal, .bottom], MeonSettingsMetrics.quitButtonInset)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func sidebarItem(_ tab: SettingsTab) -> some View {
        let selected = tabState.selected == tab
        return Button {
            tabState.visit(tab)
        } label: {
            HStack(spacing: 10) {
                MeonSettingsBadgeIcon(symbol: tab.symbolName, color: color(for: tab), size: 20, style: .sidebar)
                Text(tab.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
        }
        .buttonStyle(MeonSettingsSidebarRowButtonStyle(selected: selected))
    }

    private var detailHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                Button {
                    tabState.goBack()
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!tabState.canGoBack)

                Divider().frame(height: 14)

                Button {
                    tabState.goForward()
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!tabState.canGoForward)
            }
            .modifier(MeonSettingsHistoryCapsule(interactive: tabState.canGoBack || tabState.canGoForward))

            Text(tabState.selected.title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: MeonSettingsMetrics.headerHeight)
        .background {
            ZStack {
                if !reduceTransparency {
                    Rectangle().fill(.regularMaterial)
                }
                Rectangle().fill(MeonSettingsPalette.canvas.opacity(reduceTransparency ? 1 : 0.78))
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.45))
                .frame(height: 0.5)
        }
    }

    private func color(for tab: SettingsTab) -> Color {
        switch tab {
        case .general: return Color(nsColor: .systemTeal)
        case .meonBar: return Color(nsColor: .systemBlue)
        case .aiProviders: return Color(nsColor: .systemGreen)
        case .remoteControl: return Color(nsColor: .systemCyan)
        case .actionMail: return Color(nsColor: .systemMint)
        case .advanced: return Color(nsColor: .systemIndigo)
        case .diagnostics: return Color(nsColor: .systemOrange)
        case .about: return Color(nsColor: .systemGray)
        }
    }
}
