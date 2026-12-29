import AppKit
import ApplicationServices
import Combine
import MeonBarModulesCore
import QuartzCore
import SwiftUI
import os

// PanelCoordinator · folder / shelf / Trash / Meon widget popups: one live session at a time, each in its own
// window (the old one shrinks back while the new one opens), elastic spring open/close & resize animation, click-away.

/// Ensures buttons inside non-activating floating panels receive the very first mouse click
/// without requiring a prior focus-activating click.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Hosts popover content inside a fixed-height transparent stage so bottom-anchored MeonWidget cards
/// can expand and contract smoothly inside SwiftUI without resizing the `NSPanel` (which otherwise
/// causes `NSHostingView` vertical re-centering / "sliding card" artifacts). Transparent pixels above
/// `activeVisibleHeight` return `nil` from `hitTest` so hovers and clicks pass straight through.
private final class PopupStageContainerView: NSView {
    var activeVisibleHeight: CGFloat?

    override func hitTest(_ point: NSPoint) -> NSView? {
        if let visibleH = activeVisibleHeight {
            let m = StackPopupMetrics.panelMargin
            let activeRect = NSRect(
                x: bounds.minX + m,
                y: bounds.minY + m,
                width: max(0, bounds.width - 2 * m),
                height: max(0, visibleH)
            )
            guard activeRect.contains(point) else { return nil }
        }
        return super.hitTest(point)
    }
}

extension PanelCoordinator {
    // MARK: - Entry points

    /// Chip / gesture entry: the same content again closes it; anything else opens a new session
    /// (the live one shrinks back meanwhile). `anchorVisibleRect` is the chip's rect on screen.
    func toggleFolderPopup(path: String, anchorVisibleRect: CGRect, origin: FolderPopupOrigin) {
        if openPopupContent == .folder(path: path) {
            closeFolderPopup()
        } else if allowsPopupOpening(.folder(path: path)) {
            openFolderPopup(path: path, anchorVisibleRect: anchorVisibleRect, origin: origin)
        }
    }

    func toggleShelfPopup(anchorVisibleRect: CGRect) {
        if openPopupContent == .shelf {
            closeFolderPopup()
        } else if allowsPopupOpening(.shelf) {
            openShelfPopup(anchorVisibleRect: anchorVisibleRect)
        }
    }

    func toggleTrashPopup(anchorVisibleRect: CGRect) {
        if openPopupContent == .trash {
            closeFolderPopup()
        } else if allowsPopupOpening(.trash) {
            openTrashPopup(anchorVisibleRect: anchorVisibleRect)
        }
    }

    func toggleMeonWidgetPopup(_ widgetID: MeonWidgetID, anchorVisibleRect: CGRect) {
        let content = PopupContent.meonWidget(widgetID)
        if openPopupContent == content {
            closeFolderPopup()
        } else if allowsPopupOpening(content) {
            openMeonWidgetPopup(widgetID, anchorVisibleRect: anchorVisibleRect, isAmbientAutoPopup: false)
        }
    }

    func hasActiveAmbientAutoPopup(for widgetID: MeonWidgetID) -> Bool {
        guard let session = activePopupSession else { return false }
        return session.isAmbientAutoPopup && session.content == .meonWidget(widgetID)
    }

    /// Ambient notification entry: never steals key window / keyboard / Voice Input focus, and
    /// automatically retracts after `autoDismissAfter` seconds unless hovered or clicked.
    func autoOpenMeonWidgetPopup(_ widgetID: MeonWidgetID, autoDismissAfter: TimeInterval = 4.0) {
        let dwell = min(max(autoDismissAfter, 2.5), 15.0)
        if let existing = activePopupSession,
           existing.isAmbientAutoPopup,
           existing.content == .meonWidget(widgetID) {
            scheduleAmbientPopupAutoDismiss(sessionID: existing.id, delay: dwell)
            return
        }
        guard panelsAreVisible, activePopupSession == nil, let dock = dockPanel else { return }
        let scale = settingsStore.dockPanelHeight.scale
        let anchor = meonWidgetScreenFrames[widgetID] ?? NSRect(
            x: dock.frame.minX + Self.dockHorizontalPadding + 42 * scale,
            y: dock.frame.minY + Self.shadowPadding,
            width: 64 * scale,
            height: layoutMetrics.panelHeight
        )
        if allowsPopupOpening(.meonWidget(widgetID)) {
            openMeonWidgetPopup(
                widgetID,
                anchorVisibleRect: anchor,
                isAmbientAutoPopup: true,
                autoDismissAfter: dwell
            )
        }
    }

    /// Triggered when `activeBanner` expires; respects pointer hover so an attended popup isn't yanked away.
    func dismissAmbientAutoPopupIfUnattended() {
        guard let session = activePopupSession, session.isAmbientAutoPopup else { return }
        if popupMenuTrackingDepth > 0 || folderPopupContains(NSEvent.mouseLocation) {
            scheduleAmbientPopupAutoDismiss(sessionID: session.id, delay: 1.5)
            return
        }
        closeFolderPopup()
    }

    private static func cooldownKey(_ content: PopupContent) -> String {
        switch content {
        case let .folder(path): return path
        case .shelf: return "\u{0}shelf"
        case .trash: return "\u{0}trash"
        case let .meonWidget(id): return "\u{0}meon-\(id.rawValue)"
        }
    }

    private func allowsPopupOpening(_ content: PopupContent) -> Bool {
        popupReopenCooldown.allowsOpening(path: Self.cooldownKey(content), at: CACurrentMediaTime())
    }

    /// How this opening of a folder shows. Only a pinned folder's chip reads its view mode; the
    /// count comes from the preload, and without one the grid opens (it takes late content, a
    /// fan's first frame must be whole).
    private func folderPresentation(path: String, origin: FolderPopupOrigin,
                                    entries: [FolderContentsLoader.Entry]?) -> FolderPopupView {
        guard origin == .pinnedFolder else { return .grid }
        let mode = pinnedFolderStore.viewMode(for: path)
        if mode == .list { return .list }
        guard let entries, let dock = dockPanel else { return .grid }
        let screen = Self.screenGeometry(panelCurrentScreen(panel: dock))
        let stage = StackStage.height(
            screenHeightBelowMenuBar: screen.topUsableY - screen.frame.minY,
            barOccupiedHeight: layoutMetrics.bottomGap + layoutMetrics.panelHeight)
        return FolderViewResolution.resolve(mode: mode, fileCount: entries.count, stageHeight: stage)
    }

    private func openFolderPopup(path: String, anchorVisibleRect: CGRect, origin: FolderPopupOrigin) {
        let rootURL = URL(fileURLWithPath: path)
        let sortOrder = pinnedFolderStore.sortOrder(for: path)
        // First open of a folder we pinned ourselves (Downloads on a fresh install): only now may
        // it be read, so the system's access prompt follows the user's own click.
        if pinnedFolderStore.noteOpened(path) {
            folderCoverStore.sync(paths: pinnedFolderStore.folderPaths)
        }
        // 混合兜底：先查热缓存（0ms，且校验了排序一致性），Miss 则回退到短时 preload（最多阻塞 150ms），确保首帧完整。
        let preloadedEntries = folderCoverStore.cachedEntries(for: path, order: sortOrder)
            ?? FolderContentsLoader.preload(url: rootURL, timeout: 0.15, order: sortOrder)

        switch folderPresentation(path: path, origin: origin, entries: preloadedEntries) {
        case .list:
            presentListPopup(path: path, entries: preloadedEntries, anchorVisibleRect: anchorVisibleRect)
        case let .fan(fileItems, hiddenCount):
            presentFanPopup(path: path, entries: Array((preloadedEntries ?? []).prefix(fileItems)),
                            hiddenCount: hiddenCount, anchorVisibleRect: anchorVisibleRect)
        case .grid:
            // 首帧完整**包含图标**：预热首批可见格的图标缓存,否则格子先出、图标按解析顺序从左上角逐个浮现。
            if let entries = preloadedEntries {
                FolderIconResolver.warm(paths: entries.prefix(Self.popupWarmCount).map(\.url.path), timeout: 0.1)
            }
            let session = beginPopupSession(content: .folder(path: path), origin: origin,
                                            presentation: .grid, anchor: anchorVisibleRect)
            presentGridPopup(session) { [weak self] context in
                self?.makeFolderGridHosting(session: session, rootURL: rootURL, entries: preloadedEntries,
                                            sortOrder: sortOrder, context: context) ?? NSView()
            }
        }
    }

    private func makeFolderGridHosting(session: FolderPopupSession, rootURL: URL,
                                       entries: [FolderContentsLoader.Entry]?, sortOrder: FolderSortOrder,
                                       context: StackPopupContext) -> NSView {
        let id = session.id
        return FirstMouseHostingView(rootView: FolderGridPopupView(
            rootURL: rootURL,
            initialEntries: entries,
            sortOrder: sortOrder,
            context: context,
            usesLiquidGlass: effectiveUsesLiquidGlass,
            onFileOpened: { [weak self] in self?.closeFolderPopup(sessionID: id) },
            onContentResize: { [weak self] size in self?.repositionFolderPopup(sessionID: id, animated: true, contentSize: size) },
            onPinFolder: { [weak self] url in self?.pinnedFolderStore.add(url.path) },
            isFolderPinned: { [weak self] url in self?.pinnedFolderStore.contains(url.path) ?? true }
        ))
    }

    private func openShelfPopup(anchorVisibleRect: CGRect) {
        shelfStore.prune()   // 打开即剔除已失效的引用（文件被移走/删除）
        // 同 openFolderPopup：首帧图标全亮,不逐个浮现。
        FolderIconResolver.warm(paths: Array(shelfStore.itemPaths.prefix(Self.popupWarmCount)), timeout: 0.1)
        let session = beginPopupSession(content: .shelf, origin: .pinnedFolder,
                                        presentation: .grid, anchor: anchorVisibleRect)
        let id = session.id
        presentGridPopup(session) { [weak self, shelfStore] context in
            FirstMouseHostingView(rootView: ShelfGridPopupView(
                shelfStore: shelfStore,
                context: context,
                usesLiquidGlass: self?.effectiveUsesLiquidGlass ?? false,
                onClosePopup: { [weak self] in self?.closeFolderPopup(sessionID: id) },
                onContentResize: { [weak self] size in self?.repositionFolderPopup(sessionID: id, animated: true, contentSize: size) },
                onPinFolder: { [weak self] url in self?.pinnedFolderStore.add(url.path) },
                isFolderPinned: { [weak self] url in self?.pinnedFolderStore.contains(url.path) ?? true }
            ))
        }
    }

    /// Opens on whatever listing the store still holds and refreshes from Finder behind it: a loaded
    /// Finder answers the listing in ~1s, far too long to hold the first frame for.
    private func openTrashPopup(anchorVisibleRect: CGRect) {
        let store = TrashStateStore.shared
        let session = beginPopupSession(content: .trash, origin: .pinnedFolder,
                                        presentation: .grid, anchor: anchorVisibleRect)
        let id = session.id
        presentGridPopup(session) { [weak self, runtime] context in
            FirstMouseHostingView(rootView: TrashGridPopupView(
                trashStore: store,
                context: context,
                usesLiquidGlass: self?.effectiveUsesLiquidGlass ?? false,
                onClosePopup: { [weak self] in self?.closeFolderPopup(sessionID: id) },
                onContentResize: { [weak self] size in self?.repositionFolderPopup(sessionID: id, animated: true, contentSize: size) },
                onOpenInFinder: { [weak self] in
                    self?.closeFolderPopup(sessionID: id)
                    TrashStateStore.openTrashWindow(runtime: runtime, store: store)
                }
            ))
        }
        // After presenting: the session that just went away cleared the listing when it closed.
        store.loadItems()
    }

    private func openMeonWidgetPopup(
        _ widgetID: MeonWidgetID,
        anchorVisibleRect: CGRect,
        isAmbientAutoPopup: Bool = false,
        autoDismissAfter: TimeInterval? = nil
    ) {
        dismissWindowTitleTooltip(suppressCurrentUntilExit: true)
        let session = beginPopupSession(content: .meonWidget(widgetID), origin: .pinnedFolder,
                                        presentation: .grid, anchor: anchorVisibleRect)
        session.usesFixedBottomStage = true
        session.isAmbientAutoPopup = isAmbientAutoPopup
        let id = session.id
        presentGridPopup(session) { [weak self, weak session] context in
            guard let self else { return NSView() }
            let stageHeightCap: CGFloat? = self.dockPanel.map { dock in
                let screenGeom = Self.screenGeometry(self.panelCurrentScreen(panel: dock))
                return max(240, floor(PanelGeometry.stackPopupAvailablePlateHeight(
                    anchorVisibleRect: anchorVisibleRect,
                    on: screenGeom
                )))
            }
            return FirstMouseHostingView(rootView: MeonWidgetPopoverRouter(
                widgetID: widgetID,
                hub: self.meonHub,
                usesLiquidGlass: self.effectiveUsesLiquidGlass,
                arrow: context.arrow,
                onPanelSizeChange: { [weak self] visiblePanelSize in
                    self?.updateFixedStageVisibleSize(sessionID: id, visiblePanelSize: visiblePanelSize)
                }
            )
            .environment(\.meonPopoverMaxHeightCap, stageHeightCap)
            .environment(\.meonPopoverUsesFixedBottomStage, true)
            .environment(\.meonPopoverDismiss) { [weak self, weak session] in
                guard let self else { return }
                if self.activePopupSession?.id == id {
                    self.closeFolderPopup()
                } else if let session {
                    self.endPopupWindow(of: session)
                }
            })
        }
        if isAmbientAutoPopup {
            scheduleAmbientPopupAutoDismiss(sessionID: id, delay: autoDismissAfter ?? 4.0)
        }
    }

    private func scheduleAmbientPopupAutoDismiss(sessionID: Int, delay: TimeInterval) {
        cancelAmbientPopupAutoDismiss()
        let timer = Timer(timeInterval: max(0.5, delay), repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleAmbientPopupAutoDismissFired(sessionID: sessionID)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ambientPopupAutoDismissTimer = timer
    }

    private func cancelAmbientPopupAutoDismiss() {
        ambientPopupAutoDismissTimer?.invalidate()
        ambientPopupAutoDismissTimer = nil
    }

    private func handleAmbientPopupAutoDismissFired(sessionID: Int) {
        ambientPopupAutoDismissTimer = nil
        guard let session = activePopupSession,
              session.id == sessionID,
              session.isAmbientAutoPopup else { return }
        if popupMenuTrackingDepth > 0 || folderPopupContains(NSEvent.mouseLocation) {
            scheduleAmbientPopupAutoDismiss(sessionID: sessionID, delay: 1.5)
            return
        }
        closeFolderPopup()
    }

    /// Promotes a passive ambient auto-popup to an interactive user-owned session only when the user
    /// intentionally clicks inside the visible popup card (`becomesKeyOnlyIfNeeded = true` so button
    /// clicks still avoid yanking key focus unless a `TextField` is clicked).
    private func promoteAmbientPopupToInteractive(_ session: FolderPopupSession) {
        guard session.isAmbientAutoPopup else { return }
        session.isAmbientAutoPopup = false
        cancelAmbientPopupAutoDismiss()
        if let nonConstraining = session.panel as? NonConstrainingPanel {
            nonConstraining.allowsKeyFocus = true
            nonConstraining.becomesKeyOnlyIfNeeded = true
        }
    }

    private func updateFixedStageVisibleSize(sessionID: Int, visiblePanelSize: CGSize) {
        guard let session = activePopupSession, session.id == sessionID else { return }
        let visibleH = max(80, visiblePanelSize.height - 2 * StackPopupMetrics.panelMargin)
        session.liveVisiblePlateHeight = visibleH
        if let stageContainer = session.panel?.contentView as? PopupStageContainerView {
            stageContainer.activeVisibleHeight = visibleH
        }
    }

    /// Type icons warmed before the popup shows: one screenful on a large display.
    private static let popupWarmCount = 60

    // MARK: - Sessions

    /// Starts a new live session. The old live one, if any, closes the way any outside click
    /// closes it — animated, in its own window — so the two overlap as on the native Dock.
    private func beginPopupSession(content: PopupContent, origin: FolderPopupOrigin,
                                   presentation: FolderPopupSession.Presentation,
                                   anchor: CGRect) -> FolderPopupSession {
        onAccessoryWillOpen?(self, .popup)
        closeDrawer()   // the other units close through `onAccessoryWillOpen`; this one is ours
        if activePopupSession != nil { closeFolderPopup() }
        popupSessionCounter += 1
        let session = FolderPopupSession(id: popupSessionCounter, content: content, origin: origin,
                                         presentation: presentation, anchor: anchor)
        activePopupSession = session
        if case let .meonWidget(widgetID) = content {
            meonPopupPresence.activeWidget = widgetID
        } else if meonPopupPresence.activeWidget != nil {
            meonPopupPresence.activeWidget = nil
        }
        setAutoHideInhibitor(.folderPopupOpen, active: true)
        if origin == .pinnedFolder, case let .folder(path) = content {
            if presentation == .list {
                folderPopupPresence.show(path: path, style: .dimmedOnly, sessionID: session.id)
                folderPopupWillShow(path: path)
            } else {
                folderPopupPresence.show(path: path, style: .opening, sessionID: session.id)
            }
        }
        return session
    }

    /// A pinned folder's fan or grid shows on the same frame as its chip's square + arrow, as on
    /// the native Dock. A new popup window reaches the screen 40–100ms after the bar's own update,
    /// so it goes on screen transparent first and `reveal` runs — window shown, open animation,
    /// chip swapped, in one turn — once Core Animation reports it has the window's layers. Any
    /// other popup reveals at once. The timer covers a report that never comes.
    private func revealWhenRendered(_ session: FolderPopupSession, panel: NSPanel,
                                    reveal: @escaping () -> Void) {
        guard session.origin == .pinnedFolder, case .folder = session.content,
              let layer = panel.contentView?.layer else {
            reveal()
            return
        }
        panel.alphaValue = 0
        var revealed = false
        let revealOnce = { [weak self, weak session, weak panel] in
            guard !revealed, let self, let session, let panel, self.activePopupSession === session else { return }
            revealed = true
            panel.alphaValue = 1
            reveal()
            self.showOpenChip(for: session)
        }
        let probe = CABasicAnimation(keyPath: "opacity")
        probe.fromValue = 1
        probe.toValue = 1
        probe.duration = 1.0 / 60
        probe.delegate = AnimationStartSignal(revealOnce)
        layer.add(probe, forKey: "renderProbe")
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.revealFallbackDelay, execute: revealOnce)
    }

    private static let revealFallbackDelay: TimeInterval = 0.15

    private func showOpenChip(for session: FolderPopupSession) {
        guard activePopupSession === session, session.origin == .pinnedFolder,
              case let .folder(path) = session.content else { return }
        folderPopupPresence.show(path: path, style: .pileArrow, sessionID: session.id)
        folderPopupWillShow(path: path)
    }

    /// A fresh window per session. A borderless transparent window lets clicks through its clear
    /// pixels only while `ignoresMouseEvents` was never set; once set (an exiting popup takes no
    /// clicks) it can't go back, and its 40pt border would swallow clicks meant for the chips
    /// under it. Windows are cheap; the session's ends with it.
    private func makePopupPanel() -> NSPanel {
        let panel = sparePopupPanel ?? newPopupPanel()
        sparePopupPanel = nil
        folderPopupPanels.append(panel)
        DispatchQueue.main.async { [weak self] in self?.prepareSparePopupPanel() }
        return panel
    }

    /// A window already on screen (1 × 1, empty, clicks pass through its clear pixels): a popup
    /// in a window ordered in at the click showed ~75ms later than one handed a window already
    /// on screen.
    func prepareSparePopupPanel() {
        guard !isSuspendedForPermissionLoss, sparePopupPanel == nil, let dock = dockPanel else { return }
        let panel = newPopupPanel()
        let currentScreen = panelCurrentScreen(panel: dock)
        let screen = currentScreen.frame
        panel.contentView = NSView()
        panel.setFrame(CGRect(x: screen.minX, y: screen.maxY - 1, width: 1, height: 1), display: false)
        panel.orderFrontRegardless()
        pinOverlappingPanelIfNeeded(panel)
        sparePopupPanel = panel
        sparePopupScreenUUID = DisplayIdentity.uuidString(for: currentScreen)
    }

    func resetSparePopupPanel() {
        if let spare = sparePopupPanel {
            spare.orderOut(nil)
            spare.close()
            sparePopupPanel = nil
        }
        sparePopupScreenUUID = nil
        prepareSparePopupPanel()
    }

    private func newPopupPanel() -> NSPanel {
        let panel = makeFloatingPanel(contentRect: NSRect(origin: .zero, size: lastPopupSize),
                                      usesLiquidGlass: usesLiquidGlass)
        configurePanel(panel, backgroundColor: NSColor(white: 1.0, alpha: 0.0), appliesLevelOverride: false)
        panel.isReleasedWhenClosed = false
        return panel
    }

    private func presentGridPopup(_ session: FolderPopupSession, makeHosting: (StackPopupContext) -> NSView) {
        guard let mainPanel = dockPanel else { return }
        let panel = makePopupPanel()
        session.panel = panel

        let screenGeometry = Self.screenGeometry(panelCurrentScreen(panel: mainPanel))
        let arrow = StackPopupArrowModel()
        session.arrow = arrow
        let context = StackPopupContext(
            limits: StackGridLayout.limits(
                screenSize: screenGeometry.frame.size,
                availablePlateHeight: PanelGeometry.stackPopupAvailablePlateHeight(
                    anchorVisibleRect: session.anchor, on: screenGeometry)),
            arrow: arrow)

        let hosting = makeHosting(context)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.0).cgColor

        // 同抽屉：普通 NSView 容器 + hosting 钉入,防 NSHostingView 当 contentView 时顶边锚定向下撑（AGENTS 护栏）。
        let container = PopupStageContainerView(frame: NSRect(origin: .zero, size: lastPopupSize))
        container.wantsLayer = true
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container
        session.contentHost = hosting

        // 首帧就位：orderFront **前**执行两轮同步布局以消费 SwiftUI GeometryReader / PreferenceKey 首测回写，
        // 确保首帧即精确最终大小，避免入场缩放动画中途 setFrame 导致弹窗顶部标题与底部工具栏抖动。
        panel.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
        panel.layoutIfNeeded()
        let sync = hosting.fittingSize
        let resolvedInitialSize: CGSize
        if sync.width >= 160, sync.height >= 100 {
            resolvedInitialSize = sync
            if session.usesFixedBottomStage {
                session.explicitContentSize = sync
            } else {
                lastPopupSize = sync
            }
        } else {
            resolvedInitialSize = lastPopupSize
        }
        if let visibleH = session.liveVisiblePlateHeight {
            container.activeVisibleHeight = visibleH
        }
        let initialFrame = PanelGeometry.folderPopupTargetFrame(
            anchorVisibleRect: session.anchor, size: resolvedInitialSize, on: screenGeometry, metrics: layoutMetrics)
        lastPopupTargetFrame = initialFrame
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            setFolderPopupFrame(initialFrame, session: session, display: false)
        }
        // The arrow's position was only known with the frame: lay it out before the first show.
        hosting.layoutSubtreeIfNeeded()
        let isPinnedFolderGrid = (session.origin == .pinnedFolder) && ({
            if case .folder = session.content { return true }
            return false
        }())
        if isPinnedFolderGrid {
            revealWhenRendered(session, panel: panel) { [weak self] in self?.playGridOpen(session) }
            panel.orderFrontRegardless()
            pinOverlappingPanelIfNeeded(panel)
        } else {
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                panel.alphaValue = 0
            }
            panel.orderFrontRegardless()
            pinOverlappingPanelIfNeeded(panel)
            playGridOpen(session)
        }
        if let nonConstraining = panel as? NonConstrainingPanel {
            if session.isAmbientAutoPopup {
                // 无感弹框：绝不调用 makeKey() 抢占用户当前打字、输入法或语音输入的焦点。
                nonConstraining.allowsKeyFocus = false
                nonConstraining.becomesKeyOnlyIfNeeded = true
            } else {
                nonConstraining.allowsKeyFocus = true
                nonConstraining.becomesKeyOnlyIfNeeded = false
                nonConstraining.makeKey()
            }
        }
        session.openedAt = Date()

        // 弹出后复测 fittingSize（双重 defer 等 SwiftUI 布局完成）——同步量偏差时的兜底校正,瞬时。
        let id = session.id
        DispatchQueue.main.async { [weak self] in
            DispatchQueue.main.async { [weak self] in
                self?.repositionFolderPopup(sessionID: id, animated: false)
            }
        }
        installPopupMonitors()
    }

    /// Sort changed with the grid open: the content is rebuilt in the same window and the frame
    /// slides to the new size; nothing closes.
    private func reloadGridInPlace(_ session: FolderPopupSession, makeHosting: (StackPopupContext) -> NSView) {
        guard let panel = session.panel, let container = panel.contentView, let dock = dockPanel else { return }
        let screenGeometry = Self.screenGeometry(panelCurrentScreen(panel: dock))
        let arrow = session.arrow ?? StackPopupArrowModel()
        session.arrow = arrow
        let context = StackPopupContext(
            limits: StackGridLayout.limits(
                screenSize: screenGeometry.frame.size,
                availablePlateHeight: PanelGeometry.stackPopupAvailablePlateHeight(
                    anchorVisibleRect: session.anchor, on: screenGeometry)),
            arrow: arrow)
        let hosting = makeHosting(context)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.0).cgColor
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        session.contentHost?.removeFromSuperview()
        container.addSubview(hosting)
        session.contentHost = hosting
        panel.layoutIfNeeded()
        let sync = hosting.fittingSize
        if sync.width >= 160, sync.height >= 100 { lastPopupSize = sync }
        let target = PanelGeometry.folderPopupTargetFrame(
            anchorVisibleRect: session.anchor, size: lastPopupSize, on: screenGeometry, metrics: layoutMetrics)
        lastPopupTargetFrame = target
        animateFolderPopupFrame(session: session, to: target,
                                duration: PopoverAnimation.openDuration, timingFunction: PopoverAnimation.curve())
    }

    /// Ends the live session if it is still `sessionID` (content callbacks of a session that has
    /// already been replaced must not close the new one).
    func closeFolderPopup(sessionID: Int) {
        guard activePopupSession?.id == sessionID else { return }
        closeFolderPopup()
    }

    /// The single way a popup closes (every outside path — screen change, layout, fullscreen,
    /// hide, another unit's accessory — calls this). Animated: the live session turns into the
    /// exiting one and plays its close in its own window. `immediately` also ends an exiting one.
    func closeFolderPopup(immediately: Bool = false) {
        if immediately { finishExitingPopupSession() }
        guard let session = activePopupSession else { return }
        activePopupSession = nil
        if meonPopupPresence.activeWidget != nil {
            meonPopupPresence.activeWidget = nil
        }
        (session.panel as? NonConstrainingPanel)?.allowsKeyFocus = false
        session.panel?.becomesKeyOnlyIfNeeded = false
        popupMenuTrackingDepth = 0
        popupReopenCooldown.noteClosed(path: Self.cooldownKey(session.content), at: CACurrentMediaTime())
        if session.content == .trash { TrashStateStore.shared.clearListing() }
        setAutoHideInhibitor(.folderPopupOpen, active: false)
        cancelAmbientPopupAutoDismiss()
        removePopupMonitors()
        cancelFolderPopupFrameTween()   // 关闭时任何在飞的 tween 都要停,免得 orderOut 之后还偷偷挪 frame
        folderPopupPresence.clear(sessionID: session.id)

        switch session.presentation {
        case .list:
            session.listMenu?.cancelTracking()
        case .grid, .fan:
            guard let panel = session.panel else { return }
            // Not revealed yet: nothing on screen to fly back, and the chip still looks closed.
            let userClose = !immediately && panel.isVisible && panel.alphaValue > 0
            if !userClose || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                endPopupWindow(of: session)
                if userClose, session.origin == .pinnedFolder, case let .folder(path) = session.content {
                    folderPopupWillClose(path: path)
                }
                return
            }
            finishExitingPopupSession()
            exitingPopupSession = session
            // A popup on its way out takes no clicks: they land on whatever the user aimed at.
            panel.ignoresMouseEvents = true
            // It shrinks or flies back into the chip over the bar's glass, as on the native Dock.
            // Same level as the bar is not enough: the click on the chip that closes it orders the
            // bar's windows above it.
            let barLevel = ([dockPanel?.level, dockGlassBackgroundPanel?.level].compactMap { $0 } + [.floating])
                .map(\.rawValue).max() ?? NSWindow.Level.floating.rawValue
            panel.level = NSWindow.Level(rawValue: barLevel + 1)
            if session.presentation == .fan {
                playFanClose(session)
            } else {
                playGridClose(session)
            }
            // Both closes end the window from an animation callback. Should one never come, the
            // window would stay on screen ignoring clicks until the next popup opens.
            let id = session.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, self.exitingPopupSession?.id == id else { return }
                self.finishExitingPopupSession()
            }
            if session.origin == .pinnedFolder, case let .folder(path) = session.content {
                folderPopupWillClose(path: path)
            }
        }
    }

    /// Takes the exiting session's window off screen now (another session needs it, or an
    /// immediate close).
    private func finishExitingPopupSession() {
        guard let exiting = exitingPopupSession else { return }
        exitingPopupSession = nil
        endPopupWindow(of: exiting)
    }

    /// Off screen and gone: dropping the content stops its directory watcher.
    private func endPopupWindow(of session: FolderPopupSession) {
        folderPopupPresence.endLanding(sessionID: session.id)
        for panel in [session.panel, session.clickCatcher].compactMap({ $0 }) {
            (panel as? NonConstrainingPanel)?.allowsKeyFocus = false
            panel.contentView?.layer?.removeAllAnimations()
            panel.orderOut(nil)
            panel.contentView = NSView()
            panel.close()
            folderPopupPanels.removeAll { $0 === panel }
        }
        session.panel = nil
        session.clickCatcher = nil
        session.contentHost = nil
    }

    // MARK: - Grid open / close (native: the whole plate grows out of the chip and shrinks back)

    /// Where the grid scales from, in the container's coordinates: the chip's centre, held at the
    /// window's bottom edge when the chip sits lower (only on bars taller than 74pt).
    private func gridScalePivot(_ session: FolderPopupSession, panel: NSPanel) -> CGPoint {
        let frame = panel.frame
        return CGPoint(x: session.anchor.midX - frame.minX,
                       y: max(0, session.anchor.midY - frame.minY))
    }

    /// A transform scaling by `scale` about `pivot`. AppKit keeps a layer-backed view's anchor
    /// point at its origin and may reset it on resize, so the pivot lives in the transform.
    static func scaleTransform(_ scale: CGFloat, about pivot: CGPoint) -> CATransform3D {
        var t = CATransform3DMakeTranslation(pivot.x, pivot.y, 0)
        t = CATransform3DScale(t, scale, scale, 1)
        return CATransform3DTranslate(t, -pivot.x, -pivot.y, 0)
    }

    private func playGridOpen(_ session: FolderPopupSession) {
        guard let panel = session.panel, let layer = panel.contentView?.layer else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = 1
            layer.transform = CATransform3DIdentity
            return
        }
        let pivot = gridScalePivot(session, panel: panel)
        let startTransform = Self.scaleTransform(PopoverAnimation.expandStartScale, about: pivot)
        layer.removeAnimation(forKey: "stackClose")
        layer.transform = CATransform3DIdentity

        let spring = PopoverAnimation.makeExpandSpring(keyPath: "transform")
        spring.fromValue = NSValue(caTransform3D: startTransform)
        spring.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        layer.add(spring, forKey: "stackOpen")

        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = PopoverAnimation.openFadeDuration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    private func playGridClose(_ session: FolderPopupSession) {
        guard let panel = session.panel, let layer = panel.contentView?.layer else {
            endPopupWindow(of: session)
            return
        }
        // From wherever the open animation is now, back into the chip with synchronized window alpha dissolution.
        let presentation = layer.presentation()
        let fromTransform = presentation?.transform ?? CATransform3DIdentity
        layer.removeAnimation(forKey: "stackOpen")

        let pivot = gridScalePivot(session, panel: panel)
        let targetTransform = Self.scaleTransform(PopoverAnimation.retractEndScale, about: pivot)
        let spring = PopoverAnimation.makeRetractSpring(keyPath: "transform")
        spring.fromValue = NSValue(caTransform3D: fromTransform)
        spring.toValue = NSValue(caTransform3D: targetTransform)
        spring.fillMode = .forwards
        spring.isRemovedOnCompletion = false

        let id = session.id
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.exitingPopupSession?.id == id else { return }
                self.finishExitingPopupSession()
            }
        }
        layer.add(spring, forKey: "stackClose")
        CATransaction.commit()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = PopoverAnimation.closeFadeDuration
            ctx.timingFunction = PopoverAnimation.retractFadeCurve()
            panel.animator().alphaValue = 0
        }
    }

    // MARK: - Click-away

    private func installPopupMonitors() {
        removePopupMonitors()
        let localMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
        popupLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: localMask) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53,
                   self.popupMenuTrackingDepth == 0,
                   self.activePopupSession?.isAmbientAutoPopup != true {
                    self.closeFolderPopup()
                    return nil
                }
                return event
            }
            if let session = self.activePopupSession,
               session.isAmbientAutoPopup,
               self.folderPopupContains(NSEvent.mouseLocation) {
                self.promoteAmbientPopupToInteractive(session)
                return event
            }
            self.dismissFolderPopupIfOutside(isSecondaryClick: Self.isSecondaryClick(event))
            return event
        }
        let globalMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        popupGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: globalMask) { [weak self] event in
            self?.dismissFolderPopupIfOutside(isSecondaryClick: Self.isSecondaryClick(event))
        }

        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        var observers: [NSObjectProtocol] = []

        if let panel = activePopupSession?.panel {
            observers.append(nc.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: panel,
                queue: .main
            ) { [weak self, weak panel] _ in
                DispatchQueue.main.async { [weak self, weak panel] in
                    guard let self,
                          let panel,
                          let session = self.activePopupSession,
                          session.panel === panel,
                          self.popupMenuTrackingDepth == 0,
                          !panel.isKeyWindow else { return }
                    let mouse = NSEvent.mouseLocation
                    if NSEvent.pressedMouseButtons & 1 != 0,
                       session.anchor.insetBy(dx: -4, dy: -4).contains(mouse) {
                        return
                    }
                    let hasVisibleMenuWindow = NSApp.windows.contains {
                        $0.isVisible && NSStringFromClass(type(of: $0)).contains("Menu")
                    }
                    if !hasVisibleMenuWindow {
                        self.closeFolderPopup()
                    }
                }
            })
        }

        observers.append(nc.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.activePopupSession != nil else { return }
                self.popupMenuTrackingDepth += 1
            }
        })

        observers.append(nc.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.popupMenuTrackingDepth = max(0, self.popupMenuTrackingDepth - 1)
                guard self.popupMenuTrackingDepth == 0 else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self,
                          let panel = self.activePopupSession?.panel,
                          panel.isVisible,
                          (panel as? NonConstrainingPanel)?.allowsKeyFocus == true else { return }
                    panel.makeKey()
                }
            }
        })

        observers.append(wnc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let activated = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let isSelf = activated?.processIdentifier == ProcessInfo.processInfo.processIdentifier
            Task { @MainActor [weak self] in
                guard let self, !isSelf, self.popupMenuTrackingDepth == 0 else { return }
                // 无感弹框由后台任务触发，不随用户的外部窗口切换被瞬杀，交由停留计时器或点击外部自然收起。
                if self.activePopupSession?.isAmbientAutoPopup == true { return }
                self.closeFolderPopup()
            }
        })

        observers.append(wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closeFolderPopup()
            }
        })

        observers.append(nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.popupMenuTrackingDepth == 0 else { return }
                if self.activePopupSession?.isAmbientAutoPopup == true { return }
                self.closeFolderPopup()
            }
        })

        popupNotificationObservers = observers
    }

    private func removePopupMonitors() {
        if let m = popupLocalMonitor  { NSEvent.removeMonitor(m); popupLocalMonitor  = nil }
        if let m = popupGlobalMonitor { NSEvent.removeMonitor(m); popupGlobalMonitor = nil }
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter
        for token in popupNotificationObservers {
            nc.removeObserver(token)
            wnc.removeObserver(token)
        }
        popupNotificationObservers.removeAll()
        popupMenuTrackingDepth = 0
    }

    /// Whether a screen point is on the live popup — what the user sees, never the window's
    /// transparent border. Grid: the plate. List: never (the menu tracks itself).
    func folderPopupContains(_ point: CGPoint) -> Bool {
        guard let session = activePopupSession, let panel = session.panel else { return false }
        switch session.presentation {
        case .grid:
            var plate = PanelGeometry.folderPopupPlateFrame(panelFrame: panel.frame)
            if session.usesFixedBottomStage, let visibleH = session.liveVisiblePlateHeight {
                plate.size.height = min(plate.size.height, max(0, visibleH))
            }
            return plate.contains(point)
        case .fan:
            return session.fanView?.layout.itemIndex(at: point) != nil
        case .list:
            return false
        }
    }

    /// click-away：弹窗内不关；左键时**锚点 chip（+4pt 容差）内也不关**——监视器在 mouseDown 关、chip 的
    /// onTapGesture 在 mouseUp 又开,不排除锚点则同 chip 点击永远开↔关抖动（评审确认的竞态,勿删）。
    /// A right click (or Control-click: it opens the chip's menu) anywhere off the popup closes it,
    /// the anchor chip included, as on the native Dock.
    private func dismissFolderPopupIfOutside(isSecondaryClick: Bool) {
        guard let session = activePopupSession else { return }
        if popupMenuTrackingDepth > 0 { return }
        let mouse = NSEvent.mouseLocation
        // Allow interactions with native macOS Picker (.menu) popup windows spawned inside our popovers
        let clickedNativeMenuWindow = NSApp.windows.contains { win in
            win !== session.panel
                && win.isVisible
                && NSStringFromClass(type(of: win)).contains("Menu")
                && win.frame.contains(mouse)
        }
        if clickedNativeMenuWindow { return }
        guard !folderPopupContains(mouse) else { return }
        if !isSecondaryClick, session.anchor.insetBy(dx: -4, dy: -4).contains(mouse) { return }
        closeFolderPopup()
    }

    // MARK: - Frame

    /// Every frame the popup window gets goes through here: the arrow has to follow the chip
    /// whenever the plate is clamped off-centre, mid-tween included.
    private func setFolderPopupFrame(_ frame: NSRect, session: FolderPopupSession, display: Bool) {
        guard let panel = session.panel else { return }
        panel.setFrame(frame, display: display)
        let offset = session.anchor.midX - frame.midX
        if session.arrow?.offsetFromCenter != offset { session.arrow?.offsetFromCenter = offset }
    }

    /// 内容尺寸变化（首测/下钻/实时刷新）→ 按锚点重算目标帧。宽高都由内容推导（列数确定宽）。
    /// `contentSize` is the window size the content derived from its layout; nil measures it,
    /// which is only valid outside a SwiftUI update (`fittingSize` reads zero inside one).
    func repositionFolderPopup(sessionID: Int, animated: Bool, contentSize: CGSize? = nil) {
        guard let session = activePopupSession, session.id == sessionID, session.presentation == .grid,
              session.panel != nil,
              let hosting = session.contentHost,
              let dock = dockPanel else { return }
        // 入场窗口期内一律瞬时校正,不与入场动画叠加出晃动。
        let animated = animated && Date().timeIntervalSince(session.openedAt) > PopoverAnimation.openGraceDuration
        let size: CGSize
        if let contentSize {
            session.explicitContentSize = contentSize
            size = contentSize
        } else if let explicit = session.explicitContentSize {
            size = explicit
        } else {
            // Smaller than any plate = not laid out yet, never a size: keep the last good one.
            let fitting = hosting.fittingSize
            size = fitting.width >= 160 && fitting.height >= 100 ? fitting : lastPopupSize
        }
        lastPopupSize = size
        let screen = panelCurrentScreen(panel: dock)
        let target = PanelGeometry.folderPopupTargetFrame(
            anchorVisibleRect: session.anchor, size: size, on: Self.screenGeometry(screen), metrics: layoutMetrics)
        lastPopupTargetFrame = target
        if let current = session.panel?.frame,
           abs(current.width - target.width) < 1,
           abs(current.height - target.height) < 1,
           abs(current.minX - target.minX) < 1,
           abs(current.minY - target.minY) < 1 {
            return
        }

        if folderPopupFrameTimer != nil {
            // 正有一个手搓 tween 在飞（多半是刚触发的切换动画）——双重 defer 的兜底校正不能瞬时打断它,
            // 只把它的终点纠正到最新测量值,继续飞。
            animateFolderPopupFrame(session: session, to: target,
                                    duration: PopoverAnimation.openDuration, timingFunction: PopoverAnimation.curve())
        } else if animated {
            animateFolderPopupFrame(session: session, to: target,
                                    duration: Self.layoutAnimationDuration,
                                    timingFunction: CAMediaTimingFunction(name: .easeInEaseOut))
        } else {
            setFolderPopupFrame(target, session: session, display: true)
        }
    }

    /// 弹窗切换/重定位 tween 的统一取消入口：invalidate 挡不住"已经 fire、Task 还没跑到"的那一次
    /// 回调,靠 token 递增让过期的排队任务在 tick 里自己变成 no-op。
    private func cancelFolderPopupFrameTween() {
        folderPopupFrameTimer?.invalidate()
        folderPopupFrameTimer = nil
        folderPopupTweenTarget = nil
        folderPopupTweenToken &+= 1
    }

    /// 弹窗重定位 tween 的每帧 frame 计算：插值"期望中心点"（未钳位的锚点中心）+ 宽高，每帧重新走一遍
    /// 居中+钳位公式，与 `PanelGeometry.folderPopupTargetFrame` 同一套规则，保证任何中间尺寸都表现得
    /// 像"用这个尺寸真的锚定在这个 chip 上"。首帧起点用 `start` 自己的中心反推,p=0 时不瞬移；
    /// 终点用锚点配合插值到 target 的宽度,p=1 精确落回 target。
    private func animateFolderPopupFrame(
        session: FolderPopupSession, to target: NSRect, duration: TimeInterval, timingFunction: CAMediaTimingFunction
    ) {
        // 已经在飞向同一目标 → 别重启,让它按原时钟走完。
        if folderPopupFrameTimer != nil, folderPopupTweenTarget == target { return }
        cancelFolderPopupFrameTween()
        let token = folderPopupTweenToken
        guard let panel = session.panel else { return }

        let start = panel.frame
        guard start != target, duration > 0, let dock = dockPanel else {
            setFolderPopupFrame(target, session: session, display: true)
            return
        }
        let screen = Self.screenGeometry(panelCurrentScreen(panel: dock))

        let _ = timingFunction
        let springSolver = MeonSpringSolver(
            from: 0.0,
            to: 1.0,
            parameters: .popoverResize,
            positionEpsilon: 0.0018,
            velocityEpsilon: 0.015
        )
        let (w0, w1) = (start.width, target.width)
        let (h0, h1) = (start.height, target.height)
        let anchor = session.anchor
        let startCenterX = start.midX
        let endCenterX = anchor.midX
        let startBottomY = start.minY
        let endBottomY = PanelGeometry.folderPopupDesiredBottomY(anchorVisibleRect: anchor)
        // The screen margins are a tweened quantity too: starting from the ones the current frame
        // holds keeps p=0 on that frame; ending on the anchor's lands p=1 on the target.
        let startMargins = PanelGeometry.folderPopupScreenMargins(holding: start, on: screen)
        let endMargins = PanelGeometry.folderPopupScreenMargins(anchorCenterX: anchor.midX, on: screen)
        let clockStart = CACurrentMediaTime()
        let sessionID = session.id

        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] t in
            Task { @MainActor [weak self] in
                guard let self, self.folderPopupTweenToken == token,
                      let session = self.activePopupSession, session.id == sessionID else {
                    t.invalidate()
                    return
                }
                let elapsed = max(0, CACurrentMediaTime() - clockStart)
                let springState = springSolver.evaluate(at: elapsed)
                if springState.isSettled {
                    self.setFolderPopupFrame(target, session: session, display: true)
                    self.folderPopupFrameTimer = nil
                    self.folderPopupTweenTarget = nil
                    t.invalidate()
                } else {
                    let p = CGFloat(springState.value)
                    let clampedMarginP = min(max(p, 0), 1)
                    let width = max(120, w0 + (w1 - w0) * p)
                    let height = max(80, h0 + (h1 - h0) * p)
                    let origin = PanelGeometry.folderPopupClampedOrigin(
                        desiredCenterX: startCenterX + (endCenterX - startCenterX) * p,
                        desiredBottomY: startBottomY + (endBottomY - startBottomY) * p,
                        size: CGSize(width: width, height: height),
                        margins: startMargins.interpolated(to: endMargins, progress: clampedMarginP),
                        on: screen)
                    self.setFolderPopupFrame(NSRect(origin: origin, size: CGSize(width: width, height: height)),
                                             session: session, display: true)
                }
            }
        }
        folderPopupFrameTimer = timer
        folderPopupTweenTarget = target
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: - Fan

    private func presentFanPopup(path: String, entries: [FolderContentsLoader.Entry], hiddenCount: Int,
                                 anchorVisibleRect anchor: CGRect) {
        guard let dock = dockPanel else { return }
        let session = beginPopupSession(content: .folder(path: path), origin: .pinnedFolder,
                                        presentation: .fan, anchor: anchor)
        let id = session.id
        let folderURL = URL(fileURLWithPath: path)
        // The first frame is whole: a fan holds at most a screenful of items, warm them all.
        FolderIconResolver.warm(paths: entries.map(\.url.path), timeout: 0.1)

        var items = entries.map { StackFanItem(kind: .entry($0), title: $0.name) }
        items.append(StackFanItem(kind: .openInFinder,
                                  title: hiddenCount > 0
                                      ? FolderViewResolution.moreInFinderTitle(hiddenCount: hiddenCount)
                                      : String(localized: "Open in Finder")))
        let font = NSFont.systemFont(ofSize: StackFanLayout.labelFontSize)
        let labelSizes = items.map { item in
            StackFanLayout.labelSize(textSize: (item.title as NSString).size(withAttributes: [.font: font]))
        }
        let scale = settingsStore.dockPanelHeight.scale
        let tileCenter = CGPoint(x: anchor.midX, y: anchor.midY)
        let layout = StackFanLayout(tileCenter: tileCenter,
                                    squareSide: ChipPillMetrics.bareIconVisibleSlot * scale,
                                    labelSizes: labelSizes)
        // Items fly out of the cover the chip showed: its pile's layers, or the whole slot when
        // it showed the folder's own icon.
        let slot = ChipPillMetrics.bareIconSlot * scale
        let showsPile = pinnedFolderStore.displayMode(for: path) == .stack
            && !(folderCoverStore.covers[path]?.layers.isEmpty ?? true)
        let slotRect = CGRect(x: tileCenter.x - slot / 2, y: tileCenter.y - slot / 2, width: slot, height: slot)
        let pileRects = items.indices.map { index in
            showsPile ? FolderCoverPile.layerRect(index, slotCenter: tileCenter, slot: slot) : slotRect
        }
        let flightFrame = pileRects.reduce(layout.boundingBox.union(slotRect)) { $0.union($1) }
            .insetBy(dx: -2, dy: -2).integral
        var restFrame = flightFrame
        restFrame.origin.y = max(flightFrame.minY, anchor.maxY)
        restFrame.size.height = flightFrame.maxY - restFrame.minY
        session.fanFlightFrame = flightFrame
        session.fanRestFrame = restFrame

        let panel = makePopupPanel()
        session.panel = panel
        let reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let fan = StackPopupFanView(
            items: items, layout: layout, pileRects: pileRects, windowFrame: flightFrame,
            actions: .init(
                activate: { [weak self] index in
                    guard let self, self.activePopupSession?.id == id else { return }
                    if index < entries.count {
                        NSWorkspace.shared.open(entries[index].url)
                    } else {
                        NSWorkspace.shared.open(folderURL)
                    }
                    self.closeFolderPopup(sessionID: id)
                },
                dismiss: { [weak self] in self?.closeFolderPopup(sessionID: id) },
                menu: { [weak self] index in
                    guard index < entries.count else { return nil }
                    let entry = entries[index]
                    let canPin = entry.isDirectory && !(self?.pinnedFolderStore.contains(entry.url.path) ?? true)
                    return FileItemMenuBuilder.menu(for: .init(
                        url: entry.url,
                        isDirectory: entry.isDirectory,
                        closePopup: { [weak self] in self?.closeFolderPopup(sessionID: id) },
                        pinFolder: canPin ? { [weak self] in self?.pinnedFolderStore.add(entry.url.path) } : nil))
                }))
        session.fanView = fan
        session.contentHost = fan
        panel.contentView = fan
        panel.setFrame(reducedMotion ? restFrame : flightFrame, display: false)
        fan.windowWillTake(panel.frame)
        if reducedMotion {
            panel.ignoresMouseEvents = false
            fan.isInteractive = true
        } else {
            // While items fly the fan reaches down over the bar: it lets the bar have its clicks,
            // and a transparent panel above the bar's top takes the rest as clicks outside.
            panel.ignoresMouseEvents = true
            let barTop = dock.frame.maxY - Self.shadowPadding
            let catcherFrame = CGRect(x: flightFrame.minX, y: max(flightFrame.minY, barTop),
                                      width: flightFrame.width, height: flightFrame.maxY - max(flightFrame.minY, barTop))
            if catcherFrame.height > 0 {
                let catcher = makePopupPanel()
                catcher.contentView = StackPopupClickCatcher { [weak self] in self?.closeFolderPopup(sessionID: id) }
                catcher.setFrame(catcherFrame, display: false)
                catcher.ignoresMouseEvents = false
                session.clickCatcher = catcher
            }
        }
        panel.orderFrontRegardless()
        pinOverlappingPanelIfNeeded(panel)
        if let catcher = session.clickCatcher {
            catcher.orderFrontRegardless()
            pinOverlappingPanelIfNeeded(catcher)
        }
        fan.loadThumbnails(scale: dock.backingScaleFactor)
        session.openedAt = Date()
        installPopupMonitors()
        revealWhenRendered(session, panel: panel) {
            fan.playOpen(reducedMotion: reducedMotion) { [weak self] in
                Task { @MainActor [weak self] in self?.fanDidLand(sessionID: id) }
            }
        }
    }

    /// The flight is over: the catcher goes, the window stops at the chip's top and takes every
    /// click in it (a capsule or a gap is a click outside).
    private func fanDidLand(sessionID: Int) {
        guard let session = activePopupSession, session.id == sessionID,
              let panel = session.panel, let fan = session.fanView else { return }
        session.clickCatcher?.orderOut(nil)
        if let catcher = session.clickCatcher {
            catcher.close()
            folderPopupPanels.removeAll { $0 === catcher }
        }
        session.clickCatcher = nil
        panel.disableScreenUpdatesUntilFlush()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.setFrame(session.fanRestFrame, display: true)
        fan.windowWillTake(session.fanRestFrame)
        CATransaction.commit()
        panel.ignoresMouseEvents = false
        fan.isInteractive = true
    }

    private func playFanClose(_ session: FolderPopupSession) {
        guard let panel = session.panel, let fan = session.fanView, case let .folder(path) = session.content else {
            endPopupWindow(of: session)
            return
        }
        session.clickCatcher?.orderOut(nil)
        // Back down over the chip: the items fly into it.
        panel.disableScreenUpdatesUntilFlush()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.setFrame(session.fanFlightFrame, display: true)
        fan.windowWillTake(session.fanFlightFrame)
        CATransaction.commit()
        let stackShown = pinnedFolderStore.displayMode(for: path) == .stack
            && !(folderCoverStore.covers[path]?.layers.isEmpty ?? true)
        let id = session.id
        if stackShown { folderPopupPresence.beginLanding(path: path, sessionID: id) }
        fan.playClose(stackShown: stackShown) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.exitingPopupSession?.id == id else { return }
                self.finishExitingPopupSession()
            }
        }
    }

    // MARK: - List (a real system menu with the Dock's tipped bubble)

    private func presentListPopup(path: String, entries: [FolderContentsLoader.Entry]?, anchorVisibleRect: CGRect) {
        let session = beginPopupSession(content: .folder(path: path), origin: .pinnedFolder,
                                        presentation: .list, anchor: anchorVisibleRect)
        let id = session.id
        let store = pinnedFolderStore
        let menu = StackPopupListMenu(
            rootURL: URL(fileURLWithPath: path),
            entries: entries,
            sortOrder: store.sortOrder(for: path),
            displayMode: store.displayMode(for: path),
            viewMode: store.viewMode(for: path),
            actions: .init(
                setSortOrder: { store.setSortOrder($0, for: path) },
                setDisplayMode: { store.setDisplayMode($0, for: path) },
                setViewMode: { store.setViewMode($0, for: path) }))
        session.listMenu = menu
        // Next turn: the chip's tap gesture finishes first. The menu tracks modally from there.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.activePopupSession?.id == id,
                  let view = self.dockPanel?.contentView, let window = view.window else { return }
            let tipRect = StackPopupListMenu.tipRect(forChip: anchorVisibleRect, scale: self.settingsStore.dockPanelHeight.scale)
            let rect = view.convert(window.convertFromScreen(tipRect), from: nil)
            menu.popUp(relativeTo: rect, in: view)
            // Back from tracking: the menu is closed, whichever way.
            self.closeFolderPopup(sessionID: id)
        }
    }

    // MARK: - Store subscriptions

    /// 固定文件夹名单变化：同步封面 watcher、被移除文件夹的弹窗要关、任务条宽度重排。
    func subscribePinnedFolderStore() {
        pinnedFolderStoreSubscription = pinnedFolderStore.$folderPaths
            .receive(on: DispatchQueue.main)
            .sink { [weak self] paths in
                guard let self else { return }
                self.folderCoverStore.sync(paths: paths)
                if let openPath = self.openPopupPath, !paths.contains(openPath) {
                    self.closeFolderPopup()
                }
                DispatchQueue.main.async { [weak self] in self?.relayout(animated: true) }
            }
        // 某文件夹排序方式变化：封面要换成新排序的第一个文件;该文件夹的网格开着 → 原地换内容
        //（面板不灭,内容瞬换;下钻状态重置,原生 Stacks 同款）。
        pinnedFolderSortSubscription = pinnedFolderStore.$sortOrders
            .receive(on: DispatchQueue.main)
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self else { return }
                self.folderCoverStore.sync(paths: self.pinnedFolderStore.folderPaths)
                self.reloadOpenFolderPopup()
            }
        pinnedFolderViewModeSubscription = pinnedFolderStore.$viewModes
            .receive(on: DispatchQueue.main)
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] _ in self?.reloadOpenFolderPopup() }
    }

    /// The open folder's sort or view mode changed. Same grid → content swapped in place; any
    /// other change of view → closed at once and opened again as the new one.
    private func reloadOpenFolderPopup() {
        guard let session = activePopupSession, case let .folder(path) = session.content,
              session.presentation != .list else { return }
        let rootURL = URL(fileURLWithPath: path)
        let sortOrder = pinnedFolderStore.sortOrder(for: path)
        let entries = folderCoverStore.cachedEntries(for: path, order: sortOrder)
            ?? FolderContentsLoader.preload(url: rootURL, timeout: 0.15, order: sortOrder)
        let next = folderPresentation(path: path, origin: session.origin, entries: entries)
        if session.presentation == .grid, next == .grid {
            if let entries {
                FolderIconResolver.warm(paths: entries.prefix(Self.popupWarmCount).map(\.url.path), timeout: 0.1)
            }
            reloadGridInPlace(session) { [weak self] context in
                self?.makeFolderGridHosting(session: session, rootURL: rootURL, entries: entries,
                                            sortOrder: sortOrder, context: context) ?? NSView()
            }
        } else {
            closeFolderPopup(immediately: true)
            openFolderPopup(path: path, anchorVisibleRect: session.anchor, origin: session.origin)
        }
    }
}
