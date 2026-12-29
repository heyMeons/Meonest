import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate, NSOpenSavePanelDelegate {
    private enum IconPicker {
        case choosing(NSOpenPanel, MenuBarIconTiming)
        case preparing(Task<Void, Never>)
        case ready(() -> Void)
    }

    private let store: AppSettingsStore
    private let pinnedFolderStore: PinnedFolderStore
    private let menuBarIconStore: MenuBarIconStore
    private let coordinator: SettingsCoordinator
    private let licenseStore: LicenseStore
    private let meonHub: MeonBarHub
    private let onAddFolder: () -> Void
    private let onShowWelcomeGuide: () -> Void
    private let onQuitRequested: () -> Void
    private var window: NSWindow?
    private var hostingView: NSHostingView<SettingsWindowView>?
    private var iconPicker: IconPicker?
    private var sessionSubscriptions: Set<AnyCancellable> = []
    private var closedFrame: NSRect?
    private var hasPresented = false
    private let tabState = SettingsTabState()
    private var diagnosticsSession: DiagnosticsSession?
    private let collectDiagnostics: (Bool, @escaping (String) -> Void) -> Void
    var onSessionVisibilityChanged: ((Bool) -> Void)?

    var isSessionOpen: Bool {
        hostingView != nil
    }

    init(
        store: AppSettingsStore,
        pinnedFolderStore: PinnedFolderStore,
        menuBarIconStore: MenuBarIconStore,
        coordinator: SettingsCoordinator,
        licenseStore: LicenseStore,
        meonHub: MeonBarHub,
        onAddFolder: @escaping () -> Void = {},
        collectDiagnostics: @escaping (Bool, @escaping (String) -> Void) -> Void,
        onShowWelcomeGuide: @escaping () -> Void,
        onQuitRequested: (() -> Void)? = nil
    ) {
        self.store = store
        self.pinnedFolderStore = pinnedFolderStore
        self.menuBarIconStore = menuBarIconStore
        self.coordinator = coordinator
        self.licenseStore = licenseStore
        self.meonHub = meonHub
        self.onAddFolder = onAddFolder
        self.collectDiagnostics = collectDiagnostics
        self.onShowWelcomeGuide = onShowWelcomeGuide
        self.onQuitRequested = onQuitRequested ?? { AppDelegate.requestTermination() }
    }

    func present(selecting tab: SettingsTab? = nil) {
        let window = window ?? makeWindow()
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.applicationIconImage = MeonBrandAssets.desktopAppIcon
        onSessionVisibilityChanged?(true)

        if hostingView != nil, (window.isVisible || window.isMiniaturized) {
            if let tab {
                tabState.visit(tab)
            }
            if tabState.selected == .diagnostics {
                diagnosticsSession?.loadIssues()
            }
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            syncHubPresence()
            return
        }
        if let tab {
            tabState.selected = tab
        }
        let diagnostics = diagnosticsSession ?? DiagnosticsSession()
        diagnosticsSession = diagnostics
        if tabState.selected == .diagnostics { diagnostics.loadIssues() }
        if let closedFrame {
            window.setFrame(closedFrame, display: false)
            self.closedFrame = nil
        }

        let host = NSHostingView(
            rootView: SettingsWindowView(
                store: store,
                pinnedFolderStore: pinnedFolderStore,
                menuBarIconStore: menuBarIconStore,
                coordinator: coordinator,
                licenseStore: licenseStore,
                meonHub: meonHub,
                tabState: tabState,
                diagnostics: diagnostics,
                collectDiagnostics: collectDiagnostics,
                onAddFolder: onAddFolder,
                onShowWelcomeGuide: onShowWelcomeGuide,
                iconActions: MenuBarIconSettingsActions(
                    choose: { [weak self] completion in self?.chooseMenuBarIcon(completion: completion) },
                    remove: { [weak self] onFailure in self?.confirmRemoveMenuBarIcon(onFailure: onFailure) }
                ),
                onQuitRequested: onQuitRequested
            )
        )
        window.contentView = host
        hostingView = host
        applyOuterShape(to: window)
        window.title = "Meonest 设置"

        sessionSubscriptions.removeAll()
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.scheduleIconDelivery()
                self?.syncHubPresence()
            }
            .store(in: &sessionSubscriptions)
        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in self?.syncHubPresence() }
            .store(in: &sessionSubscriptions)

        repairPlacement(isFirstPresentation: !hasPresented)
        hasPresented = true
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        syncHubPresence()
    }

    func focusOrRestore() {
        guard hostingView != nil, let window else {
            present()
            return
        }
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.applicationIconImage = MeonBrandAssets.desktopAppIcon
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        syncHubPresence()
    }

    func toggleFromDock() {
        guard hostingView != nil, let window else {
            present()
            return
        }
        if window.isMiniaturized {
            focusOrRestore()
        } else if NSApp.isActive && window.isKeyWindow {
            window.miniaturize(nil)
            syncHubPresence()
        } else {
            focusOrRestore()
        }
    }

    func toggleMinimize() {
        guard hostingView != nil, let window else { return }
        if window.isMiniaturized {
            focusOrRestore()
        } else {
            window.miniaturize(nil)
            syncHubPresence()
        }
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        cancelIconPicker()
        coordinator.endLayoutEditing()
        closedFrame = window.frame
        diagnosticsSession?.close()
        diagnosticsSession = nil
        sessionSubscriptions.removeAll()
        tabState.advancedSettingsExpanded = false
        window.contentView = NSView()
        hostingView = nil
        meonHub.updateSettingsWindowPresence(isOpen: false, isKey: false, isMiniaturized: false)
        onSessionVisibilityChanged?(false)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if case let .choosing(panel, timing) = iconPicker, notification.object as? NSWindow === panel {
            timing.mark("chooser key")
        } else if notification.object as? NSWindow === window {
            scheduleIconDelivery()
            syncHubPresence()
        }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        syncHubPresence()
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        syncHubPresence()
    }

    private func syncHubPresence() {
        guard hostingView != nil, let window else {
            meonHub.updateSettingsWindowPresence(isOpen: false, isKey: false, isMiniaturized: false)
            return
        }
        let isMin = window.isMiniaturized
        let isKey = !isMin && NSApp.isActive && window.isKeyWindow
        meonHub.updateSettingsWindowPresence(isOpen: true, isKey: isKey, isMiniaturized: isMin)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard case let .choosing(panel, timing) = iconPicker,
              notification.object as? NSWindow === panel,
              panel.occlusionState.contains(.visible) else { return }
        timing.mark("chooser AppKit visible")
    }

    private var iconHost: NSWindow? {
        guard hostingView != nil, let window, window.isVisible,
              (tabState.selected == .meonBar || tabState.selected == .advanced),
              window.attachedSheet == nil else { return nil }
        return window
    }

    private func chooseMenuBarIcon(completion: @escaping (Result<MenuBarIconStore.ImportPreview, Error>) -> Void) {
        guard let host = iconHost, NSApp.isActive, !menuBarIconStore.isBusy else { return }
        if case let .choosing(panel, _) = iconPicker {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        guard iconPicker == nil, host.isKeyWindow else { return }
        let timing = MenuBarIconTiming()
        timing.mark("choose action")
        let panel = NSOpenPanel()
        timing.mark("chooser constructed")
        panel.delegate = self
        panel.allowedContentTypes = [.svg, .png]
        panel.resolvesAliases = false
        panel.message = String(localized: "Choose a PNG or a static SVG. A plain background works best.")
        iconPicker = .choosing(panel, timing)
        timing.mark("chooser begin")
        panel.begin { [weak self, weak panel] response in
            guard let panel else { return }
            self?.completeIconChoice(panel, response: response, completion: completion)
        }
        timing.mark("chooser begin returned")
    }

    private func completeIconChoice(_ panel: NSOpenPanel, response: NSApplication.ModalResponse,
                                    completion: @escaping (Result<MenuBarIconStore.ImportPreview, Error>) -> Void) {
        guard case let .choosing(current, _) = iconPicker, current === panel else { return }
        iconPicker = nil
        guard let host = iconHost else { return }
        let url = response == .OK ? panel.url : nil
        let timing = MenuBarIconTiming()
        if NSApp.isActive, !NSApp.windows.contains(where: { $0 !== host && $0 !== panel && $0.isKeyWindow }) {
            host.makeKeyAndOrderFront(nil)
        }
        guard let url else { return }
        timing.mark("file accepted")
        let task = Task { @MainActor [weak self, menuBarIconStore] in
            let result: Result<MenuBarIconStore.ImportPreview, Error>
            do {
                result = .success(try await menuBarIconStore.prepareImport(from: url, timing: timing))
            } catch is CancellationError {
                if !Task.isCancelled { self?.iconPicker = nil }
                return
            } catch {
                result = .failure(error)
            }
            guard !Task.isCancelled, let self else { return }
            self.iconPicker = .ready { completion(result) }
            self.deliverIconChoice()
        }
        iconPicker = .preparing(task)
    }

    private func scheduleIconDelivery() {
        guard case .ready = iconPicker else { return }
        DispatchQueue.main.async { [weak self] in self?.deliverIconChoice() }
    }

    private func deliverIconChoice() {
        guard case let .ready(deliver) = iconPicker, NSApp.isActive, iconHost?.isKeyWindow == true else { return }
        iconPicker = nil
        deliver()
    }

    private func cancelIconPicker() {
        let current = iconPicker
        iconPicker = nil
        switch current {
        case let .choosing(panel, _): panel.cancel(nil)
        case let .preparing(task): task.cancel()
        case .ready, nil: break
        }
    }

    private func confirmRemoveMenuBarIcon(onFailure: @escaping () -> Void) {
        guard iconPicker == nil, !menuBarIconStore.isBusy,
              let host = iconHost, host.isKeyWindow, let hostingView else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Remove Custom Icon?")
        alert.informativeText = String(localized: "Only the copy saved by Meonest will be removed. Your original file will not be deleted.")
        alert.addButton(withTitle: String(localized: "Cancel")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: String(localized: "Remove Icon")).hasDestructiveAction = true
        alert.beginSheetModal(for: host) { [weak self, weak hostingView] response in
            guard response == .alertSecondButtonReturn else { return }
            Task { @MainActor in
                guard let self, let hostingView, self.hostingView === hostingView,
                      self.iconPicker == nil else { return }
                do {
                    try await self.menuBarIconStore.removeCustomIcon()
                } catch is CancellationError {
                    return
                } catch {
                    if self.hostingView === hostingView { onFailure() }
                }
            }
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        coordinator.endLayoutEditing()
        syncHubPresence()
        guard window.firstResponder is HotKeyRecorderNSView else { return }
        window.makeFirstResponder(nil)
    }

    private func makeWindow() -> NSWindow {
        let size = NSSize(width: MeonSettingsMetrics.windowWidth, height: MeonSettingsMetrics.windowHeight)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Meonest 设置"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.toolbarStyle = .unified
        let toolbar = NSToolbar(identifier: "MeonBarSettingsToolbar")
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.isMovableByWindowBackground = true
        window.contentMinSize = NSSize(width: MeonSettingsMetrics.windowWidth, height: MeonSettingsMetrics.minWindowHeight)
        window.contentMaxSize = NSSize(width: MeonSettingsMetrics.windowWidth, height: 960)
        window.collectionBehavior.remove([.fullScreenPrimary, .fullScreenAllowsTiling])
        window.collectionBehavior.insert([.fullScreenNone, .fullScreenDisallowsTiling])
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.level = .normal
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        applyOuterShape(to: window)
        self.window = window
        return window
    }

    private func applyOuterShape(to window: NSWindow) {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        guard let contentView = window.contentView else { return }
        contentView.wantsLayer = true
        contentView.layer?.cornerRadius = MeonSettingsMetrics.outerCornerRadius
        contentView.layer?.cornerCurve = .continuous
        contentView.layer?.masksToBounds = true
        window.invalidateShadow()
    }

    private func repairPlacement(isFirstPresentation: Bool) {
        guard let window else { return }
        let screens = NSScreen.screens
        let visibleFrames = screens.map(\.visibleFrame)
        let preferred = preferredScreen()?.visibleFrame
        let titlebarHeight = max(1, window.frame.height - window.contentLayoutRect.height)
        guard let repaired = AccessoryWindowPresentation.repairedFrame(
            windowFrame: window.frame,
            titlebarHeight: titlebarHeight,
            visibleFrames: visibleFrames,
            preferredVisibleFrame: preferred,
            isFirstPresentation: isFirstPresentation
        ) else { return }
        window.setFrame(repaired, display: false)
    }

    private func preferredScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? window?.screen ?? NSScreen.main
    }
}
