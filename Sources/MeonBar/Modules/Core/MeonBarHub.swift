import AppKit
import Combine
import Darwin
import Foundation
import MeonBarModulesCore

private let meonWatchQuotaRefreshName = "local.meon.meonbar.watch.refresh"
private let meonDisplayLandscapeName = "local.meon.meonbar.display.landscape"
private let meonDisplayPortraitName = "local.meon.meonbar.display.portrait"
private let meonDisplayRestoreName = "local.meon.meonbar.display.restore"
private let meonWatchQuotaRefreshNotification = meonWatchQuotaRefreshName as CFString
private let meonDisplayLandscapeNotification = meonDisplayLandscapeName as CFString
private let meonDisplayPortraitNotification = meonDisplayPortraitName as CFString
private let meonDisplayRestoreNotification = meonDisplayRestoreName as CFString

private func meonWatchDarwinRefreshCallback(
    _ center: CFNotificationCenter?,
    _ observer: UnsafeMutableRawPointer?,
    _ name: CFNotificationName?,
    _ object: UnsafeRawPointer?,
    _ userInfo: CFDictionary?
) {
    guard let observer else { return }
    let box = Unmanaged<MeonBarHub.WatchDarwinObserverBox>.fromOpaque(observer).takeUnretainedValue()
    let notifName = name.map { $0.rawValue as String }
    Task { @MainActor in
        switch notifName {
        case meonDisplayLandscapeName:
            box.hub?.handleRemoteDisplayAction(.landscape)
        case meonDisplayPortraitName:
            box.hub?.handleRemoteDisplayAction(.portrait)
        case meonDisplayRestoreName:
            box.hub?.handleRemoteDisplayAction(.restore)
        default:
            box.hub?.handleWatchRemoteRefreshRequest()
        }
    }
}

@MainActor
final class MeonBarHub: ObservableObject {
    fileprivate final class WatchDarwinObserverBox {
        weak var hub: MeonBarHub?
        init(hub: MeonBarHub) { self.hub = hub }
    }

    let layoutStore: MeonBarLayoutStore
    let aiQuotaStore: MeonAIQuotaStore
    let agentActivityStore: MeonAgentActivityStore
    let actionMailStore: MeonActionMailStore
    let systemMonitorStore: MeonSystemMonitorStore
    let remoteSuiteStore: MeonRemoteSuiteStore

    /// Fires whenever left/right zone content width may have changed (widget toggle, session alert, etc.).
    let layoutRevision = PassthroughSubject<Void, Never>()

    /// Live Dock icon presence for `MeonBar 设置` while the Settings window is open (or minimized).
    @Published private(set) var isSettingsWindowOpen = false
    @Published private(set) var isSettingsWindowKey = false
    @Published private(set) var isSettingsWindowMiniaturized = false
    var onDockSettingsIconTap: (() -> Void)?
    var onDockSettingsIconFocus: (() -> Void)?
    var onDockSettingsIconMinimizeToggle: (() -> Void)?
    var onDockSettingsIconClose: (() -> Void)?

    func updateSettingsWindowPresence(isOpen: Bool, isKey: Bool, isMiniaturized: Bool) {
        let openChanged = (isSettingsWindowOpen != isOpen)
        if isSettingsWindowOpen != isOpen { isSettingsWindowOpen = isOpen }
        if isSettingsWindowKey != isKey { isSettingsWindowKey = isKey }
        if isSettingsWindowMiniaturized != isMiniaturized { isSettingsWindowMiniaturized = isMiniaturized }
        if openChanged {
            layoutRevision.send(())
        }
    }
    private var cancellables: Set<AnyCancellable> = []
    private var watchExportCancellables: Set<AnyCancellable> = []
    private var watchDarwinObserverPtr: UnsafeMutableRawPointer?
    private var started = false
    private var isPreviewSession = false
    private var lastObservedConfig: MeonBarLayoutConfig

    init(defaults: UserDefaults = .standard) {
        let layout = MeonBarLayoutStore(defaults: defaults)
        self.layoutStore = layout
        self.lastObservedConfig = layout.config
        self.aiQuotaStore = MeonAIQuotaStore(defaults: defaults, layoutStore: layout)
        self.agentActivityStore = MeonAgentActivityStore()
        self.actionMailStore = MeonActionMailStore(defaults: defaults)
        self.systemMonitorStore = MeonSystemMonitorStore()
        self.remoteSuiteStore = MeonRemoteSuiteStore(defaults: defaults)

        bindLayoutPublishers()
    }

    private func bindLayoutPublishers() {
        layoutStore.$config
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] cfg in
                guard let self else { return }
                let prev = self.lastObservedConfig
                self.lastObservedConfig = cfg
                guard self.started else { return }

                if cfg.hookSocketEnabled != prev.hookSocketEnabled {
                    self.agentActivityStore.applyHookSocketPreference(
                        cfg.hookSocketEnabled,
                        forPreview: self.isPreviewSession
                    )
                }

                if cfg.enabledAgentIDs != prev.enabledAgentIDs
                    || cfg.inlineApprovalAgentIDs != prev.inlineApprovalAgentIDs {
                    self.agentActivityStore.handleLayoutConfigChanged(cfg)
                    self.aiQuotaStore.handleLayoutConfigChanged()
                }

                let dockAppearanceOrZonesChanged = cfg.leftWidgets != prev.leftWidgets
                    || cfg.rightWidgets != prev.rightWidgets
                    || cfg.leftSlotOrder != prev.leftSlotOrder
                    || cfg.rightSlotOrder != prev.rightSlotOrder
                    || cfg.surfaceMaterial != prev.surfaceMaterial
                    || abs(cfg.glassDegree - prev.glassDegree) >= 0.005
                    || abs(cfg.glassTint - prev.glassTint) >= 0.005
                if dockAppearanceOrZonesChanged {
                    self.layoutRevision.send(())
                }
            }
            .store(in: &cancellables)

        agentActivityStore.$sessions
            .receive(on: DispatchQueue.main)
            .sink { [weak self] sessions in
                guard let self, self.started else { return }
                self.aiQuotaStore.updateLiveSessionUsage(from: sessions)
            }
            .store(in: &cancellables)

        agentActivityStore.$sessions
            .map { sessions in sessions.contains { $0.state.isActive || $0.state.needsAttention } }
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.started else { return }
                self.layoutRevision.send(())
            }
            .store(in: &cancellables)
    }

    private static var watchQuotaExportURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("MeonBar", isDirectory: true)
            .appendingPathComponent("watch-ai-quota.json")
    }

    fileprivate enum RemoteDisplayAction {
        case landscape
        case portrait
        case restore
    }

    fileprivate func handleWatchRemoteRefreshRequest() {
        guard started, !isPreviewSession else { return }
        aiQuotaStore.refresh(forceRemote: true)
    }

    fileprivate func handleRemoteDisplayAction(_ action: RemoteDisplayAction) {
        guard started, !isPreviewSession else { return }
        switch action {
        case .landscape:
            remoteSuiteStore.setMainDisplayOrientation(landscape: true)
        case .portrait:
            remoteSuiteStore.setMainDisplayOrientation(landscape: false)
        case .restore:
            remoteSuiteStore.restoreMainDisplayNow()
        }
    }

    private func startWatchTelemetryExport() {
        guard !isPreviewSession, !CommandLine.arguments.contains("--render-snapshots") else { return }
        watchExportCancellables.removeAll()

        Publishers.MergeMany(
            aiQuotaStore.$snapshots.map { _ in () }.eraseToAnyPublisher(),
            aiQuotaStore.$lastUpdatedAt.map { _ in () }.eraseToAnyPublisher(),
            aiQuotaStore.$runningProviders.map { _ in () }.eraseToAnyPublisher(),
            aiQuotaStore.$primaryProvider.map { _ in () }.eraseToAnyPublisher(),
            agentActivityStore.$sessions.map { _ in () }.eraseToAnyPublisher()
        )
        .debounce(for: .milliseconds(180), scheduler: DispatchQueue.main)
        .sink { [weak self] _ in
            self?.writeWatchQuotaSnapshotNow()
        }
        .store(in: &watchExportCancellables)

        writeWatchQuotaSnapshotNow()

        if watchDarwinObserverPtr == nil {
            let box = WatchDarwinObserverBox(hub: self)
            let ptr = Unmanaged.passRetained(box).toOpaque()
            watchDarwinObserverPtr = ptr
            let center = CFNotificationCenterGetDarwinNotifyCenter()
            for notif in [
                meonWatchQuotaRefreshNotification,
                meonDisplayLandscapeNotification,
                meonDisplayPortraitNotification,
                meonDisplayRestoreNotification,
            ] {
                CFNotificationCenterAddObserver(
                    center,
                    ptr,
                    meonWatchDarwinRefreshCallback,
                    notif,
                    nil,
                    .deliverImmediately
                )
            }
        }
    }

    private func stopWatchTelemetryExport() {
        watchExportCancellables.removeAll()
        if let ptr = watchDarwinObserverPtr {
            let center = CFNotificationCenterGetDarwinNotifyCenter()
            for notif in [
                meonWatchQuotaRefreshNotification,
                meonDisplayLandscapeNotification,
                meonDisplayPortraitNotification,
                meonDisplayRestoreNotification,
            ] {
                CFNotificationCenterRemoveObserver(
                    center,
                    ptr,
                    CFNotificationName(notif),
                    nil
                )
            }
            Unmanaged<WatchDarwinObserverBox>.fromOpaque(ptr).release()
            watchDarwinObserverPtr = nil
        }
    }

    private func writeWatchQuotaSnapshotNow() {
        guard started, !isPreviewSession, !CommandLine.arguments.contains("--render-snapshots") else { return }
        let payload = aiQuotaStore.makeWatchQuotaPayload(sessions: agentActivityStore.sessions)
        let url = Self.watchQuotaExportURL
        Task.detached(priority: .utility) {
            let encoder = JSONEncoder()
            guard let data = try? encoder.encode(payload) else { return }
            let dir = url.deletingLastPathComponent()
            let fm = FileManager.default
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let tmpURL = dir.appendingPathComponent(".watch-ai-quota.\(UUID().uuidString).tmp")
            let fd = Darwin.open(tmpURL.path, O_WRONLY | O_CREAT | O_TRUNC, S_IRUSR | S_IWUSR)
            guard fd >= 0 else { return }
            let wroteAll: Bool = data.withUnsafeBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return true }
                var offset = 0
                while offset < rawBuf.count {
                    let n = Darwin.write(fd, base.advanced(by: offset), rawBuf.count - offset)
                    if n <= 0 { return false }
                    offset += n
                }
                return true
            }
            _ = Darwin.fsync(fd)
            _ = Darwin.close(fd)
            if wroteAll {
                _ = Darwin.rename(tmpURL.path, url.path)
            } else {
                _ = Darwin.unlink(tmpURL.path)
            }
        }
    }

    func start(forPreview: Bool = false) {
        guard !started else { return }
        started = true
        isPreviewSession = forPreview
        lastObservedConfig = layoutStore.config

        aiQuotaStore.start(layoutStore: layoutStore)
        actionMailStore.start(forPreview: forPreview)
        systemMonitorStore.start(spawnDaemon: !forPreview)
        agentActivityStore.start(listenSocket: !forPreview, systemMonitorStore: systemMonitorStore, layoutStore: layoutStore)
        remoteSuiteStore.start(probeOnly: forPreview)
        startWatchTelemetryExport()
    }

    func stop() {
        layoutStore.flushPendingSave()
        guard started else { return }
        started = false
        stopWatchTelemetryExport()
        aiQuotaStore.stop()
        actionMailStore.stop()
        agentActivityStore.stop()
        systemMonitorStore.stop()
        remoteSuiteStore.stop()
    }
}
