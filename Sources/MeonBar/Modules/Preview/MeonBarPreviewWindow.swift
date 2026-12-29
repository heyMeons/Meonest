import AppKit
import MeonBarModulesCore
import SwiftUI

private enum PreviewAppearanceOption: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum PreviewBackdropOption: String, CaseIterable, Identifiable {
    case desktop
    case auroraDark
    case auroraLight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .desktop: return "桌面壁纸"
        case .auroraDark: return "极光深空"
        case .auroraLight: return "晨曦浅色"
        }
    }
}

@MainActor
private enum PreviewIconCatalog {
    private static var appCache: [String: NSImage] = [:]
    private static var cachedDownloadsIcon: NSImage?
    private static var cachedDesktopWallpaper: NSImage?
    private static var didProbeDesktopWallpaper = false

    static func appIcon(bundleIDs: [String]) -> NSImage {
        let key = bundleIDs.joined(separator: "|")
        if let hit = appCache[key] { return hit }

        for bid in bundleIDs {
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                let icon = NSWorkspace.shared.icon(forFile: appURL.path)
                appCache[key] = icon
                return icon
            }
        }
        let fallback = NSWorkspace.shared.icon(forFile: "/System/Applications/Utilities/Terminal.app")
        appCache[key] = fallback
        return fallback
    }

    static var downloadsIcon: NSImage {
        if let cachedDownloadsIcon { return cachedDownloadsIcon }
        let path = NSHomeDirectory() + "/Downloads"
        let icon = NSWorkspace.shared.icon(forFile: path)
        cachedDownloadsIcon = icon
        return icon
    }

    static var desktopWallpaper: NSImage? {
        if didProbeDesktopWallpaper { return cachedDesktopWallpaper }
        didProbeDesktopWallpaper = true

        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let url = NSWorkspace.shared.desktopImageURL(for: screen) else {
            return nil
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
            return nil
        }
        let img = NSImage(contentsOf: url)
        cachedDesktopWallpaper = img
        return img
    }
}

@MainActor
private final class PreviewStatusMenuHandler: NSObject {
    private unowned let hub: MeonBarHub

    init(hub: MeonBarHub) {
        self.hub = hub
        super.init()
    }

    @objc func showPreviewWindow(_ sender: Any?) {
        MeonBarPreviewRunner.showInteractivePreview(hub: hub)
    }

    @objc func triggerDemoNewTask(_ sender: Any?) {
        MeonBarPreviewRunner.showInteractivePreview(hub: hub)
        hub.agentActivityStore.triggerDemoBanner(kind: .newTask)
    }

    @objc func triggerDemoApproval(_ sender: Any?) {
        MeonBarPreviewRunner.showInteractivePreview(hub: hub)
        hub.agentActivityStore.triggerDemoBanner(kind: .awaitingConfirmation)
    }

    @objc func triggerDemoCompleted(_ sender: Any?) {
        MeonBarPreviewRunner.showInteractivePreview(hub: hub)
        hub.agentActivityStore.triggerDemoBanner(kind: .completed)
    }

    @objc func quitPreview(_ sender: Any?) {
        NSApp.terminate(nil)
    }
}

@MainActor
enum MeonBarPreviewRunner {
    static var previewWindow: NSWindow?
    static var previewSettingsWindow: NSWindow?
    private static var previewStatusItem: NSStatusItem?
    private static var statusMenuHandler: PreviewStatusMenuHandler?
    private static var cachedSettingsStore: AppSettingsStore?
    private static var cachedLaunchService: (any LaunchAtLoginServicing)?
    private static var cachedDockService: (any NativeDockPreferencesServicing)?
    private static let previewSuiteName = "local.meon.meonbar.preview.\(ProcessInfo.processInfo.processIdentifier)"
    static let isolatedPreviewDefaults: UserDefaults = {
        if let ud = UserDefaults(suiteName: previewSuiteName) {
            ud.removePersistentDomain(forName: previewSuiteName)
            return ud
        }
        return .standard
    }()

    static func makeIsolatedPreviewHub() -> MeonBarHub {
        MeonBarHub(defaults: isolatedPreviewDefaults)
    }

    static func showPreviewSettings(
        hub: MeonBarHub,
        settingsStore: AppSettingsStore? = nil,
        launchAtLoginService: (any LaunchAtLoginServicing)? = nil,
        nativeDockService: (any NativeDockPreferencesServicing)? = nil,
        initialTab: SettingsTab = .meonBar
    ) {
        if let settingsStore { cachedSettingsStore = settingsStore }
        if let launchAtLoginService { cachedLaunchService = launchAtLoginService }
        if let nativeDockService { cachedDockService = nativeDockService }

        if let existing = previewSettingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let resolvedSettings = settingsStore ?? cachedSettingsStore ?? AppSettingsStore()
        let resolvedLaunch = launchAtLoginService ?? cachedLaunchService ?? LaunchAtLoginService()
        let resolvedDock = nativeDockService ?? cachedDockService ?? NativeDockPreferencesService()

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
        let toolbar = NSToolbar(identifier: "MeonBarPreviewSettingsToolbar")
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.isMovableByWindowBackground = true
        window.contentMinSize = NSSize(width: MeonSettingsMetrics.windowWidth, height: MeonSettingsMetrics.minWindowHeight)
        window.contentMaxSize = NSSize(width: MeonSettingsMetrics.windowWidth, height: 960)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false

        let rootView = MeonBarPreviewSettingsView(
            hub: hub,
            settingsStore: resolvedSettings,
            launchAtLoginService: resolvedLaunch,
            nativeDockService: resolvedDock,
            initialTab: initialTab
        ) { [weak window] in
            window?.close()
        }
        window.contentViewController = NSHostingController(rootView: rootView)
        if let cv = window.contentView {
            cv.wantsLayer = true
            cv.layer?.cornerRadius = MeonSettingsMetrics.outerCornerRadius
            cv.layer?.cornerCurve = .continuous
            cv.layer?.masksToBounds = true
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        previewSettingsWindow = window
    }

    static func showInteractivePreview(
        hub: MeonBarHub,
        settingsStore: AppSettingsStore? = nil,
        launchAtLoginService: (any LaunchAtLoginServicing)? = nil,
        nativeDockService: (any NativeDockPreferencesServicing)? = nil
    ) {
        if let settingsStore { cachedSettingsStore = settingsStore }
        if let launchAtLoginService { cachedLaunchService = launchAtLoginService }
        if let nativeDockService { cachedDockService = nativeDockService }

        installPreviewStatusItem(hub: hub)

        if let existing = previewWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        hub.start(forPreview: true)
        let view = MeonBarPreviewGalleryView(hub: hub, initialPopover: nil, snapshotOnly: false)
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Meonest 预览控制台"
        window.minSize = NSSize(width: 980, height: 680)
        window.isReleasedWhenClosed = false
        window.contentViewController = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        previewWindow = window
    }

    private static func installPreviewStatusItem(hub: MeonBarHub) {
        guard previewStatusItem == nil else { return }
        let handler = PreviewStatusMenuHandler(hub: hub)
        statusMenuHandler = handler

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "Meonest 预览控制台") {
            image.isTemplate = true
            item.button?.image = image
        } else {
            item.button?.title = "MB"
        }
        item.button?.toolTip = "Meonest 预览控制台"

        let menu = NSMenu()
        let showItem = NSMenuItem(
            title: "显示 Meonest 预览控制台",
            action: #selector(PreviewStatusMenuHandler.showPreviewWindow(_:)),
            keyEquivalent: ""
        )
        showItem.target = handler
        menu.addItem(showItem)
        menu.addItem(.separator())

        let demoItems: [(String, Selector)] = [
            ("演示：新任务弹出", #selector(PreviewStatusMenuHandler.triggerDemoNewTask(_:))),
            ("演示：待审批弹出", #selector(PreviewStatusMenuHandler.triggerDemoApproval(_:))),
            ("演示：任务完成弹出", #selector(PreviewStatusMenuHandler.triggerDemoCompleted(_:))),
        ]
        for (title, sel) in demoItems {
            let dItem = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            dItem.target = handler
            menu.addItem(dItem)
        }

        menu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: "退出 Meonest 预览",
            action: #selector(PreviewStatusMenuHandler.quitPreview(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = handler
        menu.addItem(quitItem)

        item.menu = menu
        previewStatusItem = item
    }

    static func renderSnapshots(
        to dirPath: String,
        hub: MeonBarHub,
        settingsStore: AppSettingsStore? = nil,
        launchAtLoginService: (any LaunchAtLoginServicing)? = nil,
        nativeDockService: (any NativeDockPreferencesServicing)? = nil
    ) {
        let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        hub.start(forPreview: true)

        RunLoop.current.run(until: Date().addingTimeInterval(0.9))
        hub.systemMonitorStore.seedPreviewTelemetryIfEmpty()
        if hub.aiQuotaStore.primarySnapshot?.primaryFiveHour == nil {
            hub.aiQuotaStore.seedPreviewMultiRunningProviders()
        }

        let resolvedSettings = settingsStore ?? AppSettingsStore()
        let resolvedLaunch = launchAtLoginService ?? LaunchAtLoginService()
        let resolvedDock = nativeDockService ?? NativeDockPreferencesService()

        enum SnapshotTarget {
            case gallery(
                popover: MeonWidgetID?,
                snapshotOnly: Bool,
                demoBanner: AgentActivityBannerKind?,
                activityMode: ActivitySnapshotMode = .showcase,
                sysMonitorTab: MeonSystemMonitorPopoverView.MonitorTab = .system,
                sysMonitorStyle: MeonSysMonVisualStyle = .ring,
                sysMonitorLens: MeonSysMonLens = .memory,
                remoteSuiteTab: MeonRemoteSuitePopoverView.RemoteTab = .connect
            )
            case settings(tab: SettingsTab)
        }

        enum ActivitySnapshotMode {
            case live
            case empty
            case showcase
        }

        struct SnapshotSpec {
            let name: String
            let scheme: ColorScheme
            let size: NSSize
            let target: SnapshotTarget
        }

        let scenarios: [SnapshotSpec] = [
            SnapshotSpec(name: "bar-dark", scheme: .dark, size: NSSize(width: 1320, height: 140), target: .gallery(popover: nil, snapshotOnly: true, demoBanner: nil, activityMode: .empty)),
            SnapshotSpec(name: "bar-light", scheme: .light, size: NSSize(width: 1320, height: 140), target: .gallery(popover: nil, snapshotOnly: true, demoBanner: nil, activityMode: .empty)),
            SnapshotSpec(name: "bar-active-inline-dark", scheme: .dark, size: NSSize(width: 1380, height: 140), target: .gallery(popover: nil, snapshotOnly: true, demoBanner: nil, activityMode: .showcase)),
            SnapshotSpec(name: "bar-active-inline-light", scheme: .light, size: NSSize(width: 1380, height: 140), target: .gallery(popover: nil, snapshotOnly: true, demoBanner: nil, activityMode: .showcase)),
            SnapshotSpec(name: "popover-ai-activity-empty", scheme: .dark, size: NSSize(width: 600, height: 340), target: .gallery(popover: .aiActivity, snapshotOnly: true, demoBanner: nil, activityMode: .empty)),
            SnapshotSpec(name: "popover-ai-activity", scheme: .dark, size: NSSize(width: 600, height: 680), target: .gallery(popover: .aiActivity, snapshotOnly: true, demoBanner: nil, activityMode: .showcase)),
            SnapshotSpec(name: "popover-ai-activity-light", scheme: .light, size: NSSize(width: 600, height: 680), target: .gallery(popover: .aiActivity, snapshotOnly: true, demoBanner: nil, activityMode: .showcase)),
            SnapshotSpec(name: "popover-ai-quota", scheme: .dark, size: NSSize(width: 580, height: 740), target: .gallery(popover: .aiQuota, snapshotOnly: true, demoBanner: nil, activityMode: .live)),
            SnapshotSpec(name: "popover-ai-quota-light", scheme: .light, size: NSSize(width: 580, height: 740), target: .gallery(popover: .aiQuota, snapshotOnly: true, demoBanner: nil, activityMode: .live)),
            SnapshotSpec(name: "popover-sys-monitor", scheme: .dark, size: NSSize(width: 580, height: 784), target: .gallery(popover: .systemMonitor, snapshotOnly: true, demoBanner: nil, activityMode: .live, sysMonitorTab: .system, sysMonitorStyle: .ring, sysMonitorLens: .memory)),
            SnapshotSpec(name: "popover-sys-monitor-light", scheme: .light, size: NSSize(width: 580, height: 784), target: .gallery(popover: .systemMonitor, snapshotOnly: true, demoBanner: nil, activityMode: .live, sysMonitorTab: .system, sysMonitorStyle: .ring, sysMonitorLens: .memory)),
            SnapshotSpec(name: "popover-sys-monitor-tiles", scheme: .dark, size: NSSize(width: 580, height: 784), target: .gallery(popover: .systemMonitor, snapshotOnly: true, demoBanner: nil, activityMode: .live, sysMonitorTab: .memory, sysMonitorStyle: .tiles, sysMonitorLens: .storage)),
            SnapshotSpec(name: "popover-sys-monitor-columns", scheme: .dark, size: NSSize(width: 580, height: 784), target: .gallery(popover: .systemMonitor, snapshotOnly: true, demoBanner: nil, activityMode: .live, sysMonitorTab: .system, sysMonitorStyle: .columns, sysMonitorLens: .storage)),
            SnapshotSpec(name: "popover-sys-monitor-sessions", scheme: .dark, size: NSSize(width: 580, height: 784), target: .gallery(popover: .systemMonitor, snapshotOnly: true, demoBanner: nil, activityMode: .live, sysMonitorTab: .sessions, sysMonitorStyle: .ring, sysMonitorLens: .cpu)),
            SnapshotSpec(name: "popover-remote-suite", scheme: .dark, size: NSSize(width: 580, height: 720), target: .gallery(popover: .remoteSuite, snapshotOnly: true, demoBanner: nil, activityMode: .live, remoteSuiteTab: .connect)),
            SnapshotSpec(name: "popover-remote-suite-light", scheme: .light, size: NSSize(width: 580, height: 720), target: .gallery(popover: .remoteSuite, snapshotOnly: true, demoBanner: nil, activityMode: .live, remoteSuiteTab: .connect)),
            SnapshotSpec(name: "popover-remote-suite-display", scheme: .dark, size: NSSize(width: 580, height: 720), target: .gallery(popover: .remoteSuite, snapshotOnly: true, demoBanner: nil, activityMode: .live, remoteSuiteTab: .display)),
            SnapshotSpec(name: "popover-action-mail", scheme: .dark, size: NSSize(width: 580, height: 740), target: .gallery(popover: .actionMail, snapshotOnly: true, demoBanner: nil, activityMode: .live)),
            SnapshotSpec(name: "popover-action-mail-light", scheme: .light, size: NSSize(width: 580, height: 740), target: .gallery(popover: .actionMail, snapshotOnly: true, demoBanner: nil, activityMode: .live)),
            SnapshotSpec(name: "preview-live-toast", scheme: .dark, size: NSSize(width: 1280, height: 760), target: .gallery(popover: nil, snapshotOnly: false, demoBanner: .awaitingConfirmation, activityMode: .showcase)),
            SnapshotSpec(name: "settings-general", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: MeonSettingsMetrics.windowHeight), target: .settings(tab: .general)),
            SnapshotSpec(name: "settings-appearance", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 1180), target: .settings(tab: .meonBar)),
            SnapshotSpec(name: "settings-appearance-light", scheme: .light, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 1180), target: .settings(tab: .meonBar)),
            SnapshotSpec(name: "settings-dock-layout", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 760), target: .settings(tab: .advanced)),
            SnapshotSpec(name: "settings-dock-layout-light", scheme: .light, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 760), target: .settings(tab: .advanced)),
            SnapshotSpec(name: "settings-agents", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: MeonSettingsMetrics.windowHeight), target: .settings(tab: .aiProviders)),
            SnapshotSpec(name: "settings-remote-control", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 860), target: .settings(tab: .remoteControl)),
            SnapshotSpec(name: "settings-action-mail", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 1040), target: .settings(tab: .actionMail)),
            SnapshotSpec(name: "settings-about", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 1130), target: .settings(tab: .about)),
            SnapshotSpec(name: "settings-about-light", scheme: .light, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: 1130), target: .settings(tab: .about)),
            SnapshotSpec(name: "settings-about-fold-dark", scheme: .dark, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: MeonSettingsMetrics.windowHeight), target: .settings(tab: .about)),
            SnapshotSpec(name: "settings-about-fold-light", scheme: .light, size: NSSize(width: MeonSettingsMetrics.windowWidth, height: MeonSettingsMetrics.windowHeight), target: .settings(tab: .about)),
        ]

        let prevSysStyle = UserDefaults.standard.string(forKey: "meonbar.sysmon.visualStyle")
        let prevSysLens = UserDefaults.standard.string(forKey: "meonbar.sysmon.activeLens")
        defer {
            if let prevSysStyle {
                UserDefaults.standard.set(prevSysStyle, forKey: "meonbar.sysmon.visualStyle")
            } else {
                UserDefaults.standard.removeObject(forKey: "meonbar.sysmon.visualStyle")
            }
            if let prevSysLens {
                UserDefaults.standard.set(prevSysLens, forKey: "meonbar.sysmon.activeLens")
            } else {
                UserDefaults.standard.removeObject(forKey: "meonbar.sysmon.activeLens")
            }
        }

        for item in scenarios {
            let size = item.size
            let root: AnyView

            switch item.target {
            case let .gallery(popover, snapshotOnly, demoBanner, activityMode, sysMonitorTab, sysMonitorStyle, sysMonitorLens, remoteSuiteTab):
                if popover == .aiQuota {
                    hub.aiQuotaStore.seedPreviewMultiRunningProviders()
                }
                if popover == .systemMonitor {
                    hub.systemMonitorStore.seedPreviewTelemetryIfEmpty()
                    UserDefaults.standard.set(sysMonitorStyle.rawValue, forKey: "meonbar.sysmon.visualStyle")
                    UserDefaults.standard.set(sysMonitorLens.rawValue, forKey: "meonbar.sysmon.activeLens")
                }
                switch activityMode {
                case .empty:
                    hub.agentActivityStore.resetForPreviewEmptySnapshot()
                case .showcase:
                    hub.agentActivityStore.seedPreviewShowcaseSessions()
                case .live:
                    break
                }
                if let demoBanner {
                    hub.agentActivityStore.triggerDemoBanner(kind: demoBanner)
                } else {
                    hub.agentActivityStore.dismissBanner()
                }
                let backdrop: PreviewBackdropOption = item.scheme == .dark ? .auroraDark : .auroraLight
                root = AnyView(
                    MeonBarPreviewGalleryView(
                        hub: hub,
                        initialPopover: popover,
                        snapshotOnly: snapshotOnly,
                        initialBackdrop: backdrop,
                        sysMonitorInitialTab: sysMonitorTab,
                        remoteSuiteInitialTab: remoteSuiteTab
                    )
                    .environment(\.colorScheme, item.scheme)
                    .environment(\.meonIsSnapshotRender, true)
                    .frame(width: size.width, height: size.height)
                )
            case let .settings(tab):
                hub.agentActivityStore.dismissBanner()
                root = AnyView(
                    MeonBarPreviewSettingsView(
                        hub: hub,
                        settingsStore: resolvedSettings,
                        launchAtLoginService: resolvedLaunch,
                        nativeDockService: resolvedDock,
                        initialTab: tab,
                        previewHeight: size.height
                    )
                    .environment(\.colorScheme, item.scheme)
                    .environment(\.meonIsSnapshotRender, true)
                    .frame(width: size.width, height: size.height)
                )
            }

            let hosting = NSHostingView(rootView: root)
            hosting.frame = NSRect(origin: .zero, size: size)
            hosting.appearance = NSAppearance(named: item.scheme == .dark ? .darkAqua : .aqua)

            let win = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.isReleasedWhenClosed = false
            win.appearance = hosting.appearance
            win.contentView = hosting
            win.orderBack(nil)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.24))
            hosting.layoutSubtreeIfNeeded()

            let scale: CGFloat = 2.0
            let safeW = size.width.isFinite ? max(1, size.width) : 1
            let safeH = size.height.isFinite ? max(1, size.height) : 1
            let pxW = Int((safeW * scale).rounded())
            let pxH = Int((safeH * scale).rounded())
            if let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pxW,
                pixelsHigh: pxH,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) {
                rep.size = size
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    let outURL = dirURL.appendingPathComponent("\(item.name).png")
                    try? png.write(to: outURL)
                }
            }
            win.orderOut(nil)
            win.contentView = nil
            win.close()
        }
        hub.agentActivityStore.dismissBanner()
    }
}

struct MeonBarPreviewGalleryView: View {
    @ObservedObject var hub: MeonBarHub
    @ObservedObject private var layoutStore: MeonBarLayoutStore
    @ObservedObject private var activityStore: MeonAgentActivityStore
    @State var selectedPopover: MeonWidgetID?
    let snapshotOnly: Bool
    let sysMonitorInitialTab: MeonSystemMonitorPopoverView.MonitorTab
    let remoteSuiteInitialTab: MeonRemoteSuitePopoverView.RemoteTab
    @State private var previewAppearance: PreviewAppearanceOption = .system
    @State private var previewBackdrop: PreviewBackdropOption
    @StateObject private var previewArrow = StackPopupArrowModel()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    private var previewUsesLiquidGlass: Bool {
        guard layoutStore.config.surfaceMaterial == .liquidGlass else { return false }
        if #available(macOS 26.0, *) {
            return !reduceTransparency
        }
        return false
    }

    init(
        hub: MeonBarHub,
        initialPopover: MeonWidgetID?,
        snapshotOnly: Bool = false,
        initialBackdrop: PreviewBackdropOption? = nil,
        sysMonitorInitialTab: MeonSystemMonitorPopoverView.MonitorTab = .system,
        remoteSuiteInitialTab: MeonRemoteSuitePopoverView.RemoteTab = .connect
    ) {
        self.hub = hub
        self.layoutStore = hub.layoutStore
        self.activityStore = hub.agentActivityStore
        self._selectedPopover = State(initialValue: initialPopover)
        self.snapshotOnly = snapshotOnly
        self.sysMonitorInitialTab = sysMonitorInitialTab
        self.remoteSuiteInitialTab = remoteSuiteInitialTab
        self._previewBackdrop = State(initialValue: initialBackdrop ?? (snapshotOnly ? .auroraDark : .desktop))
    }

    var body: some View {
        ZStack {
            wallpaperCanvas
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    if !snapshotOnly {
                        dismissPopover()
                    }
                }

            if snapshotOnly {
                snapshotBody
            } else {
                interactiveBody
            }
        }
        .environment(\.meonSurfacePreferences, MeonSurfacePreferences(config: layoutStore.config))
    }

    @ViewBuilder
    private var wallpaperCanvas: some View {
        switch previewBackdrop {
        case .desktop:
            if let wallpaper = PreviewIconCatalog.desktopWallpaper {
                Image(nsImage: wallpaper)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else if colorScheme == .dark {
                auroraDarkCanvas
            } else {
                auroraLightCanvas
            }
        case .auroraDark:
            auroraDarkCanvas
        case .auroraLight:
            auroraLightCanvas
        }
    }

    private var auroraDarkCanvas: some View {
        ZStack {
            if #available(macOS 15.0, *) {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                        [0.0, 0.48], [0.52, 0.55], [1.0, 0.48],
                        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0],
                    ],
                    colors: [
                        Color(red: 0.05, green: 0.09, blue: 0.22),
                        Color(red: 0.10, green: 0.24, blue: 0.46),
                        Color(red: 0.18, green: 0.12, blue: 0.36),

                        Color(red: 0.04, green: 0.18, blue: 0.32),
                        Color(red: 0.12, green: 0.38, blue: 0.52),
                        Color(red: 0.24, green: 0.16, blue: 0.44),

                        Color(red: 0.04, green: 0.12, blue: 0.20),
                        Color(red: 0.09, green: 0.32, blue: 0.38),
                        Color(red: 0.14, green: 0.14, blue: 0.28),
                    ]
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.12, blue: 0.26),
                        Color(red: 0.11, green: 0.28, blue: 0.44),
                        Color(red: 0.17, green: 0.13, blue: 0.34),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            RadialGradient(
                colors: [Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.22), .clear],
                center: UnitPoint(x: 0.28, y: 0.85),
                startRadius: 20,
                endRadius: 520
            )
            RadialGradient(
                colors: [Color(red: 0.68, green: 0.56, blue: 1.00).opacity(0.20), .clear],
                center: UnitPoint(x: 0.76, y: 0.78),
                startRadius: 20,
                endRadius: 480
            )
        }
    }

    private var auroraLightCanvas: some View {
        ZStack {
            if #available(macOS 15.0, *) {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                        [0.0, 0.5], [0.52, 0.46], [1.0, 0.5],
                        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0],
                    ],
                    colors: [
                        Color(red: 0.68, green: 0.84, blue: 0.98),
                        Color(red: 0.82, green: 0.90, blue: 0.99),
                        Color(red: 0.92, green: 0.84, blue: 0.96),

                        Color(red: 0.76, green: 0.91, blue: 0.94),
                        Color(red: 0.97, green: 0.92, blue: 0.88),
                        Color(red: 0.88, green: 0.84, blue: 0.97),

                        Color(red: 0.64, green: 0.82, blue: 0.92),
                        Color(red: 0.85, green: 0.92, blue: 0.90),
                        Color(red: 0.96, green: 0.84, blue: 0.82),
                    ]
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.72, green: 0.85, blue: 0.98),
                        Color(red: 0.95, green: 0.90, blue: 0.92),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    @ViewBuilder
    private var snapshotBody: some View {
        VStack(spacing: 14) {
            if let pop = selectedPopover {
                MeonWidgetPopoverRouter(
                    widgetID: pop,
                    hub: hub,
                    usesLiquidGlass: previewUsesLiquidGlass,
                    arrow: previewArrow,
                    sysMonitorInitialTab: sysMonitorInitialTab,
                    remoteSuiteInitialTab: remoteSuiteInitialTab,
                    onPanelSizeChange: { _ in }
                )
            } else {
                Spacer(minLength: 0)
                simulatedDockBar
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var interactiveBody: some View {
        ZStack {
            VStack(spacing: 12) {
                topFloatingPillBar

                ZStack(alignment: .bottom) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            dismissPopover()
                        }

                    if let pop = selectedPopover {
                        MeonWidgetPopoverRouter(
                            widgetID: pop,
                            hub: hub,
                            usesLiquidGlass: previewUsesLiquidGlass,
                            arrow: previewArrow,
                            onPanelSizeChange: { _ in }
                        )
                        .id(pop)
                        .environment(\.meonPopoverDismiss) {
                            dismissPopover()
                        }
                        .environment(\.meonPopoverMaxHeightCap, 650)
                        .environment(\.meonPopoverOuterMargin, 8)
                    } else if let banner = activityStore.activeBanner {
                        HStack {
                            MeonAILiveToastBanner(
                                banner: banner,
                                store: activityStore,
                                usesLiquidGlass: previewUsesLiquidGlass,
                                onOpenBoard: {
                                    activityStore.dismissBanner()
                                    selectedPopover = .aiActivity
                                },
                                onDismiss: {
                                    activityStore.dismissBanner()
                                }
                            )
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 8)
                        .padding(.bottom, 4)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        Text("点底栏胶囊展开面板，Esc 收起")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.88) : Color.black.opacity(0.75))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background {
                                if #available(macOS 26.0, *), previewUsesLiquidGlass {
                                    Color.clear.glassEffect(.regular, in: Capsule(style: .continuous))
                                } else {
                                    Capsule(style: .continuous).fill(.ultraThinMaterial)
                                }
                            }
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.45), lineWidth: 0.5)
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: activityStore.activeBanner?.id)

                simulatedDockBar
            }
            .padding(18)

            if selectedPopover != nil || activityStore.activeBanner != nil {
                Button("") {
                    if selectedPopover != nil {
                        dismissPopover()
                    } else {
                        activityStore.dismissBanner()
                    }
                }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            }
        }
        .onChange(of: previewAppearance) { _, next in
            MeonBarPreviewRunner.previewWindow?.appearance = next.nsAppearance
        }
    }

    @ViewBuilder
    private var topFloatingPillBar: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: false
        )
        let pillShape = Capsule(style: .continuous)

        HStack(spacing: 10) {
            HStack(spacing: 7) {
                MeonActivityOrbView(state: activityStore.orbVisualState, size: 18)
                Text("Meonest")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tokens.inkPrimary)
            }

            Rectangle()
                .fill(tokens.hairlineDivider)
                .frame(width: 0.75, height: 16)

            MeonSegmentedPillPicker(
                options: PreviewBackdropOption.allCases.map { ($0, $0.title) },
                selection: $previewBackdrop,
                compact: true
            )

            MeonSegmentedPillPicker(
                options: PreviewAppearanceOption.allCases.map { ($0, $0.title) },
                selection: $previewAppearance,
                compact: true
            )

            Rectangle()
                .fill(tokens.hairlineDivider)
                .frame(width: 0.75, height: 16)

            MeonGlassGroup(spacing: 6, usesLiquidGlass: previewUsesLiquidGlass) {
                HStack(spacing: 6) {
                    Button("新任务") {
                        selectedPopover = nil
                        activityStore.triggerDemoBanner(kind: .newTask)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: previewUsesLiquidGlass, accentTint: MeonAccent.adaptiveBlue(colorScheme)))

                    Button("待审批") {
                        selectedPopover = nil
                        activityStore.triggerDemoBanner(kind: .awaitingConfirmation)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: previewUsesLiquidGlass, accentTint: MeonAccent.adaptiveAmber(colorScheme)))

                    Button("已完成") {
                        selectedPopover = nil
                        activityStore.triggerDemoBanner(kind: .completed)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: previewUsesLiquidGlass, accentTint: MeonAccent.adaptiveEmerald(colorScheme)))
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                if selectedPopover != nil {
                    Button {
                        dismissPopover()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                            Text("收起")
                        }
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: previewUsesLiquidGlass))
                }

                Button {
                    MeonBarPreviewRunner.showPreviewSettings(hub: hub, initialTab: .meonBar)
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .circularIcon, usesLiquidGlass: previewUsesLiquidGlass))
                .help("打开 Meonest 设置")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .background {
            if #available(macOS 26.0, *), previewUsesLiquidGlass {
                Color.clear
                    .glassEffect(.regular, in: pillShape)
                    .background(pillShape.fill(colorScheme == .dark ? Color.black.opacity(0.24) : Color.white.opacity(0.28)))
            } else {
                pillShape.fill(colorScheme == .dark ? Color(red: 0.10, green: 0.13, blue: 0.19).opacity(0.82) : Color.white.opacity(0.68))
            }
        }
        .overlay(
            pillShape.strokeBorder(
                LinearGradient(colors: tokens.windowTopLitStops, startPoint: .top, endPoint: .bottom),
                lineWidth: 0.65
            )
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.10), radius: 12, y: 4)
    }

    private var simulatedDockBar: some View {
        let dockShape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        let rimGradient = LinearGradient(
            colors: colorScheme == .dark
                ? [Color.white.opacity(0.32), Color.white.opacity(0.09), Color.white.opacity(0.16)]
                : [Color.white.opacity(0.88), Color.white.opacity(0.32), Color.black.opacity(0.09)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        return HStack(spacing: 6) {
            // Left Wing: QuotaView AI Hub
            MeonLeftZoneView(
                hub: hub,
                layoutStore: hub.layoutStore,
                dockScale: 1.0,
                usesLiquidGlass: previewUsesLiquidGlass,
                activePopupWidget: selectedPopover,
                onToggleWidgetPopup: { id, _ in
                    activityStore.dismissBanner()
                    selectedPopover = (selectedPopover == id) ? nil : id
                }
            )

            // Center: Native macOS Dock icons + Tungsten Edge window pill
            nativeDockCenterStrip

            // Right Wing: Meon's Tools Personal Suite
            MeonRightZoneView(
                hub: hub,
                layoutStore: hub.layoutStore,
                dockScale: 1.0,
                usesLiquidGlass: previewUsesLiquidGlass,
                activePopupWidget: selectedPopover,
                onToggleWidgetPopup: { id, _ in
                    activityStore.dismissBanner()
                    selectedPopover = (selectedPopover == id) ? nil : id
                }
            )

            MeonZoneDivider(dockScale: 1.0)

            // Far-Right: Authentic Tungsten Edge Native Shelf / Downloads Folder / Trash
            tungstenRightThreeIcons
        }
        .padding(.horizontal, 10)
        .frame(height: 56)
        .background {
            let cfg = layoutStore.config
            let isClassic = cfg.surfaceMaterial == .classic || reduceTransparency
            let degreeNorm = (cfg.glassDegree - 0.2) / 0.6
            let darkFillAlpha = isClassic
                ? 0.94
                : max(0.12, min(0.86, 0.28 - degreeNorm * 0.14 + cfg.glassTint * 0.62))
            let lightFillAlpha = isClassic
                ? 0.92
                : max(0.16, min(0.88, 0.30 - degreeNorm * 0.12 + cfg.glassTint * 0.38))

            ZStack {
                if !isClassic && previewUsesLiquidGlass, #available(macOS 26.0, *) {
                    Color.clear
                        .glassEffect(.clear, in: dockShape)
                    dockShape.fill(
                        colorScheme == .dark
                            ? Color.black.opacity(darkFillAlpha * 0.72)
                            : Color.white.opacity(lightFillAlpha * 0.48)
                    )
                } else {
                    dockShape.fill(
                        colorScheme == .dark
                            ? Color(red: 0.06, green: 0.08, blue: 0.13).opacity(isClassic ? 0.96 : 0.65)
                            : Color(red: 0.95, green: 0.97, blue: 0.99).opacity(isClassic ? 0.96 : 0.56)
                    )
                }
            }
        }
        .overlay(dockShape.strokeBorder(rimGradient, lineWidth: 0.75))
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.38 : 0.16),
            radius: 18,
            x: 0,
            y: 8
        )
    }

    private var nativeDockCenterStrip: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: false
        )
        return HStack(spacing: 4) {
            nativeAppTile(
                icon: PreviewIconCatalog.appIcon(bundleIDs: ["com.apple.finder"]),
                label: "访达",
                running: true,
                frontWindow: false
            )
            nativeAppTile(
                icon: PreviewIconCatalog.appIcon(bundleIDs: ["com.apple.Safari"]),
                label: "Safari",
                running: true,
                frontWindow: false
            )
            nativeAppTile(
                icon: PreviewIconCatalog.appIcon(bundleIDs: ["com.google.antigravity", "com.microsoft.VSCode", "com.apple.dt.Xcode", "com.apple.Terminal"]),
                label: "Antigravity",
                running: true,
                frontWindow: true
            )
            nativeAppTile(
                icon: PreviewIconCatalog.appIcon(bundleIDs: ["com.figma.Desktop", "com.apple.Notes"]),
                label: "Figma",
                running: true,
                frontWindow: false
            )
            nativeAppTile(
                icon: PreviewIconCatalog.appIcon(bundleIDs: ["com.tencent.xinWeChat", "com.apple.MobileSMS"]),
                label: "微信",
                running: true,
                frontWindow: false,
                badgeText: "2"
            )

            tungstenWindowPill(
                icon: PreviewIconCatalog.appIcon(bundleIDs: ["com.apple.Terminal"]),
                title: "Meonest · Glass",
                tokens: tokens
            )
        }
    }

    private func nativeAppTile(
        icon: NSImage,
        label: String,
        running: Bool,
        frontWindow: Bool,
        badgeText: String? = nil
    ) -> some View {
        let dotColor = colorScheme == .dark ? Color.white.opacity(0.86) : Color.black.opacity(0.55)
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            Image(nsImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: ChipPillMetrics.bareIconSlot, height: ChipPillMetrics.bareIconSlot)
            Spacer(minLength: 0)
        }
        .frame(width: ChipPillMetrics.cardWidth, height: ChipPillMetrics.chipHeight)
        .overlay(alignment: .topTrailing) {
            if let badgeText {
                ChipBadgeView(text: badgeText, scale: 1.0)
            }
        }
        .overlay(alignment: .bottom) {
            if running {
                Capsule()
                    .fill(dotColor)
                    .frame(
                        width: frontWindow ? ChipPillMetrics.frontWindowBarWidth : ChipPillMetrics.runningDotSize,
                        height: frontWindow ? ChipPillMetrics.frontWindowBarHeight : ChipPillMetrics.runningDotSize
                    )
                    .padding(.bottom, ChipPillMetrics.runningDotBottomPadding)
            }
        }
        .help(label)
    }

    private func tungstenWindowPill(icon: NSImage, title: String, tokens: MeonSurfaceTokens) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return HStack(spacing: 6) {
            Image(nsImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: ChipPillMetrics.iconSlot, height: ChipPillMetrics.iconSlot)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tokens.inkPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .frame(height: 36)
        .background {
            if #available(macOS 26.0, *), previewUsesLiquidGlass {
                shape
                    .fill(Color.clear)
                    .glassEffect(
                        .regular.tint(colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.32)).interactive(false),
                        in: shape
                    )
            } else {
                shape.fill(tokens.capsuleIdleFill)
            }
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: tokens.capsuleIdleRim, startPoint: .top, endPoint: .bottom),
                lineWidth: 0.5
            )
        )
        .help("Tungsten Edge 多窗分片示例")
    }

    private var tungstenRightThreeIcons: some View {
        let downloadsTile = PreviewIconCatalog.downloadsIcon
        let trashImage = TrashIconArt.image(
            isFull: true,
            ejects: false,
            points: ChipPillMetrics.bareIconSlot,
            displayScale: displayScale,
            allowsRendering: true
        )

        return HStack(spacing: 2) {
            ShelfTrayArt(size: ChipPillMetrics.bareIconVisibleSlot, lifted: false)
                .frame(width: ChipPillMetrics.cardWidth, height: ChipPillMetrics.chipHeight)
                .help("中转格 (Shelf)")

            Image(nsImage: downloadsTile)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: ChipPillMetrics.bareIconSlot, height: ChipPillMetrics.bareIconSlot)
                .frame(width: ChipPillMetrics.cardWidth, height: ChipPillMetrics.chipHeight)
                .help("下载文件夹 (Stacks)")

            Image(nsImage: trashImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: ChipPillMetrics.bareIconSlot, height: ChipPillMetrics.bareIconSlot)
                .frame(width: ChipPillMetrics.cardWidth, height: ChipPillMetrics.chipHeight)
                .help("废纸篓 (Trash)")
        }
    }

    private func dismissPopover() {
        selectedPopover = nil
    }
}
