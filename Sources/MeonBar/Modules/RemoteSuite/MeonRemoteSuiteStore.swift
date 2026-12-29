import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.ps
import MeonBarModulesCore

struct RCReceivedTextItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let sender: String
    let text: String
    let receivedAt: Date

    init(id: UUID = UUID(), sender: String, text: String, receivedAt: Date = Date()) {
        self.id = id
        self.sender = sender
        self.text = text
        self.receivedAt = receivedAt
    }
}

@MainActor
final class MeonRemoteSuiteStore: ObservableObject {
    @Published var config: RemoteSuiteConfig {
        didSet { persistConfig() }
    }
    @Published var daemonEnabled: Bool {
        didSet { defaults.set(daemonEnabled, forKey: Self.daemonEnabledKey) }
    }

    @Published private(set) var rcSnapshot: RCSnapshot = .init()
    @Published private(set) var fileTransferJobs: [RCFileTransferJob] = []
    @Published private(set) var receivedTextInbox: [RCReceivedTextItem] = []
    @Published private(set) var doctorReport: String?
    @Published private(set) var isRunningDoctor: Bool = false
    @Published private(set) var isIssuingCode: Bool = false
    @Published private(set) var isConnectingCode: Bool = false
    @Published private(set) var isTestingAutoUnlock: Bool = false

    @Published private(set) var activeCount: Int = 0
    @Published private(set) var autoSleepState: String = "disabled" // disabled | monitoring | blanked
    @Published private(set) var virtualDisplayState: String = "inactive" // inactive | creating | active
    @Published private(set) var sleepDisabled: Bool = false
    @Published private(set) var ownedDisableSleep: Bool = false
    @Published var showBatterySleepWarning: Bool = false
    @Published private(set) var onACPower: Bool = true
    @Published private(set) var clamshellClosed: Bool = false
    @Published private(set) var externalConflictMessage: String?
    @Published private(set) var lidPolicyBusy = false
    @Published private(set) var hasSuspendedSnapshot = false
    @Published private(set) var lastNotice: String?
    @Published private(set) var uuSessionActive: Bool = false

    private final class PowerCallbackBox {
        weak var store: MeonRemoteSuiteStore?
        init(store: MeonRemoteSuiteStore) { self.store = store }
    }

    private let defaults: UserDefaults
    private var rcDaemonProcess: Process?
    private var rcRestartTask: Task<Void, Never>?
    private var isStartingDaemon = false
    private var isStopping = false

    private var guardHelper: MeonJSONLHelperProcess?
    private var virtualHelper: MeonJSONLHelperProcess?

    private var systemProbeTimer: Timer?
    private var systemProbeInterval: TimeInterval = 0
    private var rcPollTimer: Timer?
    private var rcPollInterval: TimeInterval = 0
    private var uuPollTimer: Timer?

    private var isProbeOnlyMode = false
    private var isProbingSystem = false
    private var isPollingRC = false
    private var isPollingUU = false
    private var isApplyingUUMainDisplay = false
    private var uuTracker = MeonUURemoteSessionTracker(disconnectDebounceTicks: 2)

    private var isPopoverOpen = false
    private var isSettingsOpen = false
    private var popoverWindowSeq: UInt64 = 1
    private var activeLobbyWindowTag: String?
    private var didRegisterInitialClosedLobby = false
    private var lastSeenRCNoticeSeq: UInt64?

    private var suspendedSnapshot: SuspendedRestrictions?
    private var noticeDismissTask: Task<Void, Never>?
    private var testBlackoutRestoreTask: Task<Void, Never>?
    private var isTestingBlackout = false
    private var powerRunLoopSource: CFRunLoopSource?
    private var powerCallbackBox: PowerCallbackBox?

    private struct SuspendedRestrictions {
        let autoSleep: Bool
        let virtualOnly: Bool
        let sleepDisabled: Bool
    }

    private static let defaultsKey = "meonbar.remoteSuite.config"
    private static let importedFlagKey = "meonbar.remoteSuite.importedFromMeonTools"
    private static let ownedDisableSleepKey = "meonbar.remoteSuite.ownedDisableSleep"
    private static let daemonEnabledKey = "meonbar.remoteControl.daemonEnabled"
    private static let legacyAutoPrivacyKey = "meonbar.remoteControl.autoPrivacyOnConnect"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.removeObject(forKey: Self.legacyAutoPrivacyKey)
        self.ownedDisableSleep = defaults.bool(forKey: Self.ownedDisableSleepKey)
        if let storedDaemon = defaults.object(forKey: Self.daemonEnabledKey) as? Bool {
            self.daemonEnabled = storedDaemon
        } else {
            self.daemonEnabled = true
        }

        if let data = defaults.data(forKey: Self.defaultsKey),
           var decoded = try? JSONDecoder().decode(RemoteSuiteConfig.self, from: data) {
            decoded.blackoutMode = RemoteSuiteConfig.normalizeBlackoutMode(decoded.blackoutMode)
            decoded.autoSleepEnabled = false
            decoded.autoFollowUU = false
            self.config = decoded
            if let sanitized = try? JSONEncoder().encode(decoded) {
                defaults.set(sanitized, forKey: Self.defaultsKey)
            }
        } else {
            let mtSettingsURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".gemini/antigravity/sidecar_data/chat-context-menu/context-menu-daemon/data/settings.json")
            if let data = try? Data(contentsOf: mtSettingsURL),
               var imported = MeonRemoteSuiteLogic.parseMeonToolsSettings(data: data) {
                imported.blackoutMode = RemoteSuiteConfig.normalizeBlackoutMode(imported.blackoutMode)
                imported.autoSleepEnabled = false
                imported.autoFollowUU = false
                self.config = imported
                defaults.set(true, forKey: Self.importedFlagKey)
            } else {
                self.config = RemoteSuiteConfig()
            }
        }
    }

    var hasOwnedActiveDisableSleep: Bool {
        sleepDisabled && ownedDisableSleep
    }

    var activeSessionCount: Int {
        rcSnapshot.activeSessionCount
    }

    var primaryConnectionCode: RCConnectionCode? {
        rcSnapshot.codes.last ?? rcSnapshot.codes.first
    }

    var suiteLevel: RemoteSuiteLevel {
        MeonRemoteSuiteLogic.suiteLevel(activeCount: activeCount)
    }

    // MARK: - Lifecycle

    func start(probeOnly: Bool = false) {
        isStopping = false
        isProbeOnlyMode = probeOnly
        if probeOnly {
            rcSnapshot = .previewShowcase()
            refreshSystemProbe()
            return
        }
        refreshSystemProbe()
        installPowerSourceMonitor()
        reconcileSystemProbeTimer()
        if daemonEnabled {
            ensureRemoteControlDaemon()
        }
        reconcileRCPollTimer()
        startUUSessionMonitoring()
    }

    func stop() {
        isStopping = true
        noticeDismissTask?.cancel()
        noticeDismissTask = nil
        testBlackoutRestoreTask?.cancel()
        testBlackoutRestoreTask = nil
        rcRestartTask?.cancel()
        rcRestartTask = nil
        isTestingBlackout = false

        systemProbeTimer?.invalidate()
        systemProbeTimer = nil
        systemProbeInterval = 0

        rcPollTimer?.invalidate()
        rcPollTimer = nil
        rcPollInterval = 0

        uuPollTimer?.invalidate()
        uuPollTimer = nil
        uuSessionActive = false

        removePowerSourceMonitor()
        guardHelper?.stop()
        guardHelper = nil
        virtualHelper?.stop()
        virtualHelper = nil
        stopRemoteControlDaemon()
    }

    func setPopoverVisible(_ visible: Bool) {
        guard !isProbeOnlyMode else { return }
        if visible {
            if !isPopoverOpen {
                isPopoverOpen = true
                popoverWindowSeq &+= 1
                let pid = ProcessInfo.processInfo.processIdentifier
                activeLobbyWindowTag = "\(pid)-\(popoverWindowSeq)"
            }
            reconcileRCPollTimer()
            refreshRCSnapshot(mintCodeIfNeeded: true)
            refreshSystemProbe()
        } else {
            guard isPopoverOpen else { return }
            isPopoverOpen = false
            let closingTag = activeLobbyWindowTag
            activeLobbyWindowTag = nil
            reconcileRCPollTimer()
            if let closingTag {
                Task.detached(priority: .utility) {
                    _ = RCUnixSocketClient.call("lobby-closed\t\(closingTag)", timeoutMs: 800)
                }
            }
        }
    }

    func setSettingsVisible(_ visible: Bool) {
        guard !isProbeOnlyMode else { return }
        isSettingsOpen = visible
        reconcileRCPollTimer()
        if visible {
            refreshRCSnapshot(mintCodeIfNeeded: false)
            refreshSystemProbe()
        }
    }

    // MARK: - Headless remote-control Daemon Management

    func setDaemonEnabled(_ enabled: Bool) {
        daemonEnabled = enabled
        guard !isProbeOnlyMode else { return }
        if enabled {
            didRegisterInitialClosedLobby = false
            ensureRemoteControlDaemon()
            reconcileRCPollTimer()
        } else {
            stopRemoteControlDaemon()
            var offline = rcSnapshot
            offline.daemonOnline = false
            offline.hosting = nil
            offline.viewing = []
            offline.codes = []
            rcSnapshot = offline
            setNotice("已停止远控后台服务")
        }
    }

    private func ensureRemoteControlDaemon() {
        guard !isProbeOnlyMode, daemonEnabled, !isStopping else { return }
        if let proc = rcDaemonProcess, proc.isRunning {
            return
        }
        guard !isStartingDaemon else { return }
        guard let rcURL = MeonHelperLocator.binaryURL(named: "remote-control") else {
            setNotice("未找到内嵌 remote-control 引擎")
            return
        }

        isStartingDaemon = true
        let myPID = ProcessInfo.processInfo.processIdentifier

        let hasRunningStandaloneApp = !NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.rc.remote-control")
            .filter { !$0.isTerminated && Darwin.kill($0.processIdentifier, 0) == 0 }
            .isEmpty

        Task.detached(priority: .userInitiated) { [weak self] in
            // If an external standalone Remote Control.app node currently answers the shared IPC socket,
            // ask it to hand off cleanly via `prepare-update` before spawning our embedded helper.
            let socketOccupied: Bool = {
                if hasRunningStandaloneApp { return true }
                if case .success = RCUnixSocketClient.call("version", timeoutMs: 250) { return true }
                return false
            }()
            if socketOccupied {
                _ = RCUnixSocketClient.call("prepare-update", timeoutMs: 1500)
                for _ in 0..<12 {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    if case .failure = RCUnixSocketClient.call("version", timeoutMs: 250) {
                        break
                    }
                }
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isStartingDaemon = false
                guard self.daemonEnabled, !self.isStopping, !self.isProbeOnlyMode else { return }
                if let existing = self.rcDaemonProcess, existing.isRunning {
                    return
                }

                let proc = Process()
                proc.executableURL = rcURL
                proc.arguments = ["host", "--parent-pid", "\(myPID)"]
                proc.standardInput = FileHandle.nullDevice
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                proc.terminationHandler = { [weak self] finished in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if self.rcDaemonProcess === finished {
                            self.rcDaemonProcess = nil
                            var offline = self.rcSnapshot
                            offline.daemonOnline = false
                            self.rcSnapshot = offline
                            if self.daemonEnabled && !self.isStopping && !self.isProbeOnlyMode {
                                self.scheduleDaemonRestart()
                            }
                        }
                    }
                }

                do {
                    try proc.run()
                    self.rcDaemonProcess = proc
                    self.didRegisterInitialClosedLobby = false
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        self?.refreshRCSnapshot(mintCodeIfNeeded: self?.isPopoverOpen == true)
                    }
                } catch {
                    self.setNotice("启动远控守护失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func scheduleDaemonRestart() {
        rcRestartTask?.cancel()
        rcRestartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, let self, self.daemonEnabled, !self.isStopping else { return }
            self.ensureRemoteControlDaemon()
        }
    }

    private func stopRemoteControlDaemon() {
        rcRestartTask?.cancel()
        rcRestartTask = nil
        let proc = rcDaemonProcess
        rcDaemonProcess = nil
        guard let proc, proc.isRunning else { return }

        Task.detached(priority: .utility) {
            _ = RCUnixSocketClient.call("prepare-update", timeoutMs: 900)
            try? await Task.sleep(nanoseconds: 250_000_000)
            if proc.isRunning {
                proc.terminate()
            }
        }
    }

    // MARK: - Unix Socket Snapshot & Event Loop

    private func reconcileRCPollTimer() {
        guard !isProbeOnlyMode else { return }
        guard daemonEnabled else {
            rcPollTimer?.invalidate()
            rcPollTimer = nil
            rcPollInterval = 0
            return
        }
        let desired: TimeInterval = (isPopoverOpen || isSettingsOpen) ? 1.5 : 12.0
        guard rcPollTimer == nil || abs(rcPollInterval - desired) > 0.05 else { return }
        rcPollTimer?.invalidate()
        rcPollInterval = desired
        rcPollTimer = Timer.scheduledTimer(withTimeInterval: desired, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshRCSnapshot(mintCodeIfNeeded: self.isPopoverOpen)
            }
        }
    }

    func refreshRCSnapshot(mintCodeIfNeeded: Bool = false) {
        guard !isProbeOnlyMode, daemonEnabled, !isPollingRC else { return }
        isPollingRC = true

        let pid = ProcessInfo.processInfo.processIdentifier
        let popoverOpen = isPopoverOpen
        let lobbyTag = activeLobbyWindowTag ?? "\(pid)-\(popoverWindowSeq)"
        let needBootSync = !didRegisterInitialClosedLobby
        let hadTrackedFileJobs = !fileTransferJobs.isEmpty

        Task.detached(priority: .utility) { [weak self] in
            let cmd = popoverOpen
                ? "snapshot\t\(lobbyTag)\tfile-text"
                : "peek\t\(pid)-0\tfile-text"

            let res = RCUnixSocketClient.call(cmd, timeoutMs: 1500)
            switch res {
            case var .success(raw):
                var parsed = RCProtocolParser.parseSnapshot(raw)
                if needBootSync && parsed.bootOnline {
                    _ = RCUnixSocketClient.call("set\tboot\t0", timeoutMs: 600)
                    parsed.bootOnline = false
                }
                if mintCodeIfNeeded && popoverOpen && parsed.codes.isEmpty {
                    if case .success = RCUnixSocketClient.call("code", timeoutMs: 1200),
                       case let .success(refreshedRaw) = RCUnixSocketClient.call("snapshot\t\(lobbyTag)\tfile-text", timeoutMs: 1200) {
                        raw = refreshedRaw
                        parsed = RCProtocolParser.parseSnapshot(raw)
                    }
                }

                var poppedTexts: [RCReceivedTextItem] = []
                if parsed.hasUnreadText {
                    for _ in 0..<4 {
                        guard case let .success(txtJSON) = RCUnixSocketClient.call("file-text", timeoutMs: 900),
                              let data = txtJSON.data(using: .utf8),
                              let pair = try? JSONSerialization.jsonObject(with: data) as? [String],
                              pair.count == 2 else {
                            break
                        }
                        poppedTexts.append(RCReceivedTextItem(sender: pair[0], text: pair[1]))
                    }
                }

                var jobs: [RCFileTransferJob]?
                if parsed.filesActive || hadTrackedFileJobs {
                    if case let .success(jobsRaw) = RCUnixSocketClient.call("headless-file-jobs", timeoutMs: 1000),
                       let jobsData = jobsRaw.data(using: .utf8) {
                        jobs = RCProtocolParser.parseFileJobsJSON(jobsData)
                    }
                }

                let finalSnap = parsed
                let finalTexts = poppedTexts
                let finalJobs = jobs
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isPollingRC = false
                    if needBootSync {
                        self.didRegisterInitialClosedLobby = true
                    }
                    self.applyRCSnapshot(finalSnap, poppedTexts: finalTexts, jobs: finalJobs)
                }

            case .failure:
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isPollingRC = false
                    var offline = self.rcSnapshot
                    offline.daemonOnline = false
                    self.rcSnapshot = offline
                    if self.daemonEnabled && !self.isStopping {
                        self.ensureRemoteControlDaemon()
                    }
                }
            }
        }
    }

    private func applyRCSnapshot(
        _ snap: RCSnapshot,
        poppedTexts: [RCReceivedTextItem],
        jobs: [RCFileTransferJob]?
    ) {
        let daemonCameOnline = !rcSnapshot.daemonOnline && snap.daemonOnline
        let autoPhoneChanged = rcSnapshot.mainDisplay?.autoPhone != snap.mainDisplay?.autoPhone
        if !snap.isVisuallyEquivalent(to: rcSnapshot) {
            rcSnapshot = snap
        }
        if (daemonCameOnline || autoPhoneChanged) && uuTracker.isConnected {
            reconcileUUSession(probeConnected: true)
        }

        if let jobs, jobs != fileTransferJobs {
            fileTransferJobs = jobs
        }

        if !poppedTexts.isEmpty {
            receivedTextInbox.insert(contentsOf: poppedTexts.reversed(), at: 0)
            if receivedTextInbox.count > 10 {
                receivedTextInbox = Array(receivedTextInbox.prefix(10))
            }
            if let latest = poppedTexts.last {
                setNotice("收到来自 \(latest.sender) 的快捷文本")
            }
        }

        if let seq = snap.noticeSeq, seq != lastSeenRCNoticeSeq {
            lastSeenRCNoticeSeq = seq
            if let text = snap.noticeText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                setNotice(text)
            }
        }
    }

    private func runRCCommand(
        _ request: String,
        timeoutMs: Int = 2500,
        successNotice: String? = nil,
        mintCodeOnRefresh: Bool = false,
        onComplete: (@MainActor (Result<String, RCUnixSocketError>) -> Void)? = nil
    ) {
        guard !isProbeOnlyMode else {
            if let successNotice { setNotice(successNotice) }
            onComplete?(.success(""))
            return
        }
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = RCUnixSocketClient.call(request, timeoutMs: timeoutMs)
            await MainActor.run { [weak self] in
                guard let self else { return }
                switch result {
                case .success:
                    if let successNotice {
                        self.setNotice(successNotice)
                    }
                case let .failure(err):
                    self.setNotice(err.localizedDescription)
                }
                onComplete?(result)
                self.refreshRCSnapshot(mintCodeIfNeeded: mintCodeOnRefresh || self.isPopoverOpen)
            }
        }
    }

    // MARK: - Connection Code, Pairing & Device Actions

    func refreshConnectionCode() {
        guard !isProbeOnlyMode else {
            setNotice("已刷新临时连接码")
            return
        }
        guard !isIssuingCode else { return }
        isIssuingCode = true
        let existingTokens = rcSnapshot.codes.map(\.token)

        Task.detached(priority: .userInitiated) { [weak self] in
            for token in existingTokens {
                _ = RCUnixSocketClient.call("revoke\t\(token)", timeoutMs: 800)
            }
            let res = RCUnixSocketClient.call("code", timeoutMs: 1500)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isIssuingCode = false
                switch res {
                case .success:
                    self.setNotice("已刷新连接码")
                case let .failure(err):
                    self.setNotice(err.localizedDescription)
                }
                self.refreshRCSnapshot(mintCodeIfNeeded: false)
            }
        }
    }

    func copyConnectionCode() {
        guard let code = primaryConnectionCode?.fullCode, !code.isEmpty else {
            refreshConnectionCode()
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        setNotice("已复制本机连接码")
    }

    func connectWithCode(_ rawCode: String) {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            setNotice("请输入或粘贴连接码")
            return
        }
        guard !isConnectingCode else { return }
        isConnectingCode = true
        runRCCommand("paste\t\(trimmed)", timeoutMs: 5000, successNotice: "正在解析并连接远端设备…") { [weak self] result in
            self?.isConnectingCode = false
            // Look up newly added peer ID if returned or trigger viewer once online
            if case let .success(reply) = result {
                let peerID = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                if peerID.count == 64 {
                    self?.runRCCommand("view-open\t\(peerID)", timeoutMs: 3000)
                }
            }
        }
    }

    func connectDesktop(to device: RCDeviceItem) {
        guard device.supportsRemoteHost else {
            setNotice("移动设备仅支持主控与文件互传，无法被桌面端远控")
            return
        }
        let cleanName = device.displayName.replacingOccurrences(of: "\t", with: " ")
        runRCCommand(
            "view-open\t\(device.id)\t\(cleanName)",
            timeoutMs: 3500,
            successNotice: "正在打开 \(device.displayName) 远程桌面…"
        )
    }

    func wakeDevice(_ device: RCDeviceItem) {
        guard device.supportsRemoteHost else {
            setNotice("移动设备不支持远程唤醒")
            return
        }
        runRCCommand(
            "wake\t\(device.id)",
            timeoutMs: 6000,
            successNotice: "已向 \(device.displayName) 发送远程唤醒指令，等待上线…"
        )
    }

    func openRemoteTerminal(to device: RCDeviceItem) {
        guard device.supportsRemoteHost else {
            setNotice("移动设备不支持打开远程终端")
            return
        }
        let cleanName = device.displayName.replacingOccurrences(of: "\t", with: " ")
        runRCCommand(
            "term-open\t\(device.id)\t\(cleanName)",
            timeoutMs: 3500,
            successNotice: "已启动 \(device.displayName) 远程终端"
        )
    }

    func chooseAndSendFiles(to device: RCDeviceItem) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = device.supportsRemoteHost
            ? "发送文件或文件夹至 \(device.displayName)"
            : "发送文件至 \(device.displayName)"
        panel.prompt = "发送"
        panel.canChooseFiles = true
        panel.canChooseDirectories = device.supportsRemoteHost
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let paths = panel.urls.map(\.path)
        guard !paths.isEmpty,
              let jsonData = try? JSONSerialization.data(withJSONObject: paths),
              let jsonStr = String(data: jsonData, encoding: .utf8) else {
            return
        }
        runRCCommand(
            "headless-file-send\t\(device.id)\t\(jsonStr)",
            timeoutMs: 4000,
            successNotice: "已开始向 \(device.displayName) 发送 \(paths.count) 项文件"
        )
    }

    func sendQuickText(_ text: String, to device: RCDeviceItem) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let jsonData = try? JSONSerialization.data(withJSONObject: [trimmed]),
              let arrStr = String(data: jsonData, encoding: .utf8),
              arrStr.count >= 2 else {
            return
        }
        // Extract single JSON-encoded string literal from 1-element JSON array `[ "..." ]`
        let jsonStringLiteral = String(arrStr.dropFirst().dropLast())
        runRCCommand(
            "headless-text-send\t\(device.id)\t\(jsonStringLiteral)",
            timeoutMs: 3000,
            successNotice: "已发送文本至 \(device.displayName)"
        )
    }

    func sendClipboardText(to device: RCDeviceItem) {
        guard let clip = NSPasteboard.general.string(forType: .string),
              !clip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            setNotice("剪贴板中没有可发送的文本")
            return
        }
        sendQuickText(clip, to: device)
    }

    func cancelFileJob(_ job: RCFileTransferJob) {
        runRCCommand(
            "headless-file-cancel\t\(job.peerID)\t\(job.jobID)",
            timeoutMs: 2500,
            successNotice: "已取消传输 \(job.label)"
        )
    }

    func copyReceivedText(_ item: RCReceivedTextItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.text, forType: .string)
        setNotice("已复制来自 \(item.sender) 的文本")
    }

    func dismissReceivedText(_ id: UUID) {
        receivedTextInbox.removeAll { $0.id == id }
    }

    func toggleAutoAccept(for device: RCDeviceItem) {
        let target = device.autoAccept ? "0" : "1"
        let msg = device.autoAccept ? "已关闭 \(device.displayName) 免确认连入" : "已开启 \(device.displayName) 免确认连入"
        runRCCommand("auto\t\(device.id)\t\(target)", successNotice: msg)
    }

    func requestRemember(device: RCDeviceItem) {
        runRCCommand("remember\t\(device.id)", successNotice: "已向 \(device.displayName) 请求加入常用设备")
    }

    func agreeRemember(device: RCDeviceItem) {
        runRCCommand("agree\t\(device.id)", successNotice: "已将 \(device.displayName) 加入我的设备")
    }

    func refuseRemember(device: RCDeviceItem) {
        runRCCommand("refuse\t\(device.id)", successNotice: "已拒绝绑定请求")
    }

    func renameDevice(_ device: RCDeviceItem, newName: String) {
        let cleaned = newName
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        runRCCommand("rename\t\(device.id)\t\(cleaned)", successNotice: "已更新设备备注名")
    }

    func removeDevice(_ device: RCDeviceItem) {
        runRCCommand("remove\t\(device.id)", successNotice: "已移除设备 \(device.displayName)")
    }

    func disconnectActiveHosting() {
        runRCCommand("disconnect", successNotice: "已断开当前远控连接")
    }

    // MARK: - Main Display Resolution, Extended Virtual Screens & Session Privacy

    func setSessionPrivacy(_ active: Bool) {
        let flag = active ? "1" : "0"
        let msg = active ? "已开启防窥黑屏并锁定本地物理键鼠" : "已解除防窥黑屏"
        runRCCommand("privacy-set\t\(flag)", timeoutMs: 3500, successNotice: msg)
    }

    func toggleSessionPrivacy() {
        setSessionPrivacy(!rcSnapshot.privacyActive)
    }

    func setMainDisplayTarget(width: Int, height: Int, hiDPI: Bool, applyImmediatelyIfActive: Bool = true) {
        let clampedW = MeonRemoteSuiteLogic.clampDimension(width, hiDPI: hiDPI)
        let clampedH = MeonRemoteSuiteLogic.clampDimension(height, hiDPI: hiDPI)
        let hidpiFlag = hiDPI ? "1" : "0"
        let shouldAutoApply = applyImmediatelyIfActive && (rcSnapshot.mainDisplay?.canRestore == true)

        guard !isProbeOnlyMode else {
            if let cur = rcSnapshot.mainDisplay {
                rcSnapshot.mainDisplay = RCMainDisplayState(
                    curLogicalW: cur.curLogicalW,
                    curLogicalH: cur.curLogicalH,
                    curPixelW: cur.curPixelW,
                    curPixelH: cur.curPixelH,
                    curHz: cur.curHz,
                    curHiDPI: cur.curHiDPI,
                    targetPixelW: clampedW,
                    targetPixelH: clampedH,
                    targetHiDPI: hiDPI,
                    targetHz: cur.targetHz,
                    autoPhone: cur.autoPhone,
                    autoActive: cur.autoActive,
                    canRestore: cur.canRestore,
                    maxNativePixelW: cur.maxNativePixelW,
                    maxNativePixelH: cur.maxNativePixelH
                )
            }
            return
        }

        Task.detached(priority: .userInitiated) { [weak self] in
            let res = RCUnixSocketClient.call("maindisp-target\t\(clampedW)\t\(clampedH)\t\(hidpiFlag)", timeoutMs: 3000)
            if case .success = res, shouldAutoApply {
                _ = RCUnixSocketClient.call("maindisp-apply", timeoutMs: 6000)
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                if case let .failure(err) = res {
                    self.setNotice(err.localizedDescription)
                } else if shouldAutoApply {
                    self.setNotice("已切换主屏至 \(clampedW)×\(clampedH)\(hiDPI ? " HiDPI" : "")")
                }
                self.refreshRCSnapshot()
            }
        }
    }

    func setMainDisplayAutoPhone(_ enabled: Bool) {
        let flag = enabled ? "1" : "0"
        let msg = enabled ? "已开启手机连入自动切换主屏比例（断开自动还原）" : "已关闭手机连入自动切换"
        runRCCommand("maindisp-auto\t\(flag)", timeoutMs: 3500, successNotice: msg)
    }

    func applyMainDisplayNow() {
        runRCCommand("maindisp-apply", timeoutMs: 6500, successNotice: "已应用目标主屏分辨率")
    }

    func restoreMainDisplayNow() {
        uuTracker.noteManualMainDisplayRestore()
        runRCCommand("maindisp-restore", timeoutMs: 6500, successNotice: "已恢复原始主屏分辨率")
    }

    /// Switches the main display resolution explicitly between landscape (`W > H`) and portrait (`H > W`),
    /// preserving the active preset's scale tier and HiDPI flag.
    func setMainDisplayOrientation(landscape: Bool) {
        guard let md = rcSnapshot.mainDisplay else {
            setNotice("主屏参数尚未就绪")
            return
        }
        let longSide = max(md.targetPixelW, md.targetPixelH)
        let shortSide = min(md.targetPixelW, md.targetPixelH)
        guard longSide != shortSide else { return }

        let nextW = MeonRemoteSuiteLogic.clampDimension(landscape ? longSide : shortSide, hiDPI: md.targetHiDPI)
        let nextH = MeonRemoteSuiteLogic.clampDimension(landscape ? shortSide : longSide, hiDPI: md.targetHiDPI)
        if md.canRestore && md.curPixelW == nextW && md.curPixelH == nextH {
            return
        }

        let hidpiFlag = md.targetHiDPI ? "1" : "0"
        let orientationLabel = landscape ? "横屏" : "竖屏"

        guard !isProbeOnlyMode else {
            setMainDisplayTarget(width: nextW, height: nextH, hiDPI: md.targetHiDPI, applyImmediatelyIfActive: true)
            setNotice("已切换至\(orientationLabel) \(nextW)×\(nextH)")
            return
        }

        Task.detached(priority: .userInitiated) { [weak self] in
            let res = RCUnixSocketClient.call("maindisp-target\t\(nextW)\t\(nextH)\t\(hidpiFlag)", timeoutMs: 3000)
            var applyRes: Result<String, RCUnixSocketError> = res
            if case .success = res {
                applyRes = RCUnixSocketClient.call("maindisp-apply", timeoutMs: 6500)
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                switch applyRes {
                case .success:
                    self.setNotice("已切换至\(orientationLabel) \(nextW)×\(nextH)")
                case let .failure(err):
                    self.setNotice(err.localizedDescription)
                }
                self.refreshRCSnapshot()
            }
        }
    }

    // MARK: - UU Remote Auto-Resolution Monitoring (Reuses Existing Auto-Switch Toggle)

    private func startUUSessionMonitoring() {
        guard !isProbeOnlyMode, !isStopping else { return }
        uuPollTimer?.invalidate()
        uuPollTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollUUSession()
            }
        }
        pollUUSession()
    }

    private func pollUUSession() {
        guard !isProbeOnlyMode, !isStopping, !isPollingUU else { return }
        isPollingUU = true
        Task.detached(priority: .utility) { [weak self] in
            let active = MeonUURemoteSessionProbe.isSessionActive()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isPollingUU = false
                guard !self.isStopping else { return }
                self.reconcileUUSession(probeConnected: active)
            }
        }
    }

    private func reconcileUUSession(probeConnected: Bool) {
        let actions = uuTracker.poll(
            probeConnected: probeConnected,
            autoSwitchEnabled: rcSnapshot.mainDisplay?.autoPhone == true,
            hasExternalConflict: externalConflictMessage != nil,
            rcActiveSessions: rcSnapshot.activeSessionCount,
            mainDisplayCanRestore: rcSnapshot.mainDisplay?.canRestore == true,
            rcDaemonOnline: rcSnapshot.daemonOnline
        )

        if uuSessionActive != uuTracker.isConnected {
            uuSessionActive = uuTracker.isConnected
        }

        guard !actions.isEmpty, !isApplyingUUMainDisplay else { return }
        for action in actions {
            switch action {
            case .applyMainDisplay:
                isApplyingUUMainDisplay = true
                Task.detached(priority: .userInitiated) { [weak self] in
                    let res = RCUnixSocketClient.call("maindisp-apply", timeoutMs: 6500)
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.isApplyingUUMainDisplay = false
                        switch res {
                        case .success:
                            self.setNotice("已识别 UU 远程连接，主屏已自动切换分辨率")
                        case .failure:
                            self.uuTracker.noteMainDisplayApplyFailed()
                        }
                        self.refreshRCSnapshot()
                    }
                }
            case .restoreMainDisplay:
                isApplyingUUMainDisplay = true
                Task.detached(priority: .userInitiated) { [weak self] in
                    let res = RCUnixSocketClient.call("maindisp-restore", timeoutMs: 6500)
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.isApplyingUUMainDisplay = false
                        if case .success = res {
                            self.setNotice("UU 远程已断开，已自动恢复原屏分辨率")
                        }
                        self.refreshRCSnapshot()
                    }
                }
            }
        }
    }

    func addExtendedVirtualDisplay(width: Int, height: Int, hz: Int = 60) {
        let w = max(640, min(7680, width))
        let h = max(480, min(4320, height))
        runRCCommand(
            "vdisplay-add\t\(w)\t\(h)\t\(hz)",
            timeoutMs: 5000,
            successNotice: "已挂载 \(w)×\(h) 扩展虚拟屏"
        )
    }

    func closeExtendedVirtualDisplay(_ item: RCVirtualDisplayItem) {
        runRCCommand(
            "vdisplay-close\t\(item.id)",
            timeoutMs: 4000,
            successNotice: "已卸载扩展虚拟屏 #\(item.slot)"
        )
    }

    // MARK: - Settings, Relays, AI Skills, Permissions & Doctor

    func setHostName(_ name: String) {
        let cleaned = name
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        runRCCommand("set-name\t\(cleaned)", successNotice: "已更新本机显示名称")
    }

    func setPublicRelays(_ enabled: Bool) {
        runRCCommand("set\tpublic\t\(enabled ? "1" : "0")")
    }

    func setLANVisible(_ enabled: Bool) {
        runRCCommand("set\tlan\t\(enabled ? "1" : "0")")
    }

    func setAllowControlWhenLocked(_ enabled: Bool) {
        runRCCommand("set\tlock\t\(enabled ? "1" : "0")")
    }

    func setAutoUnlock(_ enabled: Bool) {
        let msg = enabled ? "已开启本人设备连入或唤醒后自动解锁" : "已关闭自动解锁屏幕"
        runRCCommand("set\tauto-unlock\t\(enabled ? "1" : "0")", successNotice: msg)
    }

    func saveUnlockPassword(_ password: String, onComplete: (@MainActor (Bool) -> Void)? = nil) {
        guard !password.isEmpty else {
            setNotice("请输入本机锁屏密码")
            onComplete?(false)
            return
        }
        guard !isProbeOnlyMode else {
            rcSnapshot.hasUnlockPassword = true
            rcSnapshot.autoUnlockEnabled = true
            rcSnapshot.allowControlWhenLocked = true
            rcSnapshot.unlockPausedFailed = false
            rcSnapshot.unlockNeedsRebind = false
            setNotice("已校验本机登录密码并加密存入系统钥匙串")
            onComplete?(true)
            return
        }
        var pwData = Data(password.utf8)
        let b64 = pwData.base64EncodedString()
        pwData.resetBytes(in: 0..<pwData.count)
        runRCCommand(
            "unlock-pw-set\t\(b64)",
            timeoutMs: 6500,
            successNotice: "已校验本机登录密码并加密存入系统钥匙串"
        ) { result in
            if case .success = result {
                onComplete?(true)
            } else {
                onComplete?(false)
            }
        }
    }

    func clearUnlockPassword() {
        guard !isProbeOnlyMode else {
            rcSnapshot.hasUnlockPassword = false
            rcSnapshot.unlockPausedFailed = false
            rcSnapshot.unlockNeedsRebind = false
            setNotice("已从系统钥匙串清除锁屏密码")
            return
        }
        runRCCommand(
            "unlock-pw-clear",
            timeoutMs: 3500,
            successNotice: "已从系统钥匙串清除锁屏密码"
        )
    }

    func testAutoUnlock(onComplete: (@MainActor (Bool) -> Void)? = nil) {
        guard !isTestingAutoUnlock else { return }
        guard !isProbeOnlyMode else {
            setNotice("自动解锁自检通过（模拟耗时 0.9 秒）")
            onComplete?(true)
            return
        }
        isTestingAutoUnlock = true
        setNotice("正在锁屏并验证钥匙串自动解锁…", durationSeconds: 10.0)
        runRCCommand(
            "unlock-test",
            timeoutMs: 15000
        ) { [weak self] result in
            guard let self else { return }
            self.isTestingAutoUnlock = false
            switch result {
            case let .success(payload):
                let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
                let ms = Int(trimmed) ?? 0
                let summary = ms > 0 ? String(format: "%.1f 秒", Double(ms) / 1000.0) : "完成"
                self.setNotice("自动解锁测试通过（锁屏到解锁耗时 \(summary)）", durationSeconds: 5.0)
                onComplete?(true)
            case let .failure(err):
                self.setNotice(err.localizedDescription, durationSeconds: 6.0)
                onComplete?(false)
            }
        }
    }

    func setStayAwake(_ enabled: Bool) {
        runRCCommand("set\tawake\t\(enabled ? "1" : "0")")
    }

    func setHostOnly(_ enabled: Bool) {
        runRCCommand("set\thost-only\t\(enabled ? "1" : "0")")
    }

    func chooseFileSaveDirectory() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "选择远控接收文件保存目录"
        panel.prompt = "选择"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        runRCCommand("set-file-save-dir\t\(url.path)", successNotice: "已更新接收文件保存目录")
    }

    func openFileSaveDirectory() {
        let path = rcSnapshot.fileSaveDir.isEmpty
            ? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? NSHomeDirectory()
            : rcSnapshot.fileSaveDir
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    func claimRelay(_ rawInput: String) {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            setNotice("请输入自建中转认领码 rcr1…")
            return
        }
        runRCCommand("relay-claim\t\(trimmed)", timeoutMs: 8000, successNotice: "已绑定自建中转服务器")
    }

    func setPrimaryRelay(_ relay: RCRelayItem) {
        runRCCommand("relay-use\t\(relay.primaryURL)", successNotice: "已设为主中转服务器")
    }

    func clearPrimaryRelay() {
        runRCCommand("relay-no-primary", successNotice: "已切换为自动择优中转")
    }

    func removeRelay(_ relay: RCRelayItem) {
        runRCCommand("relay-remove\t\(relay.primaryURL)", successNotice: "已移除中转服务器")
    }

    func probeRelays() {
        runRCCommand("relay-probe", successNotice: "正在重新测速中转节点…")
    }

    func installAISkills() {
        runRCCommand("skill-install", timeoutMs: 5000, successNotice: "已安装 Claude Code / Codex 远控 AI Skill")
    }

    func uninstallAISkills() {
        runRCCommand("skill-uninstall", timeoutMs: 4000, successNotice: "已卸载远控 AI Skill")
    }

    func requestPermission(_ kind: String) {
        runRCCommand("perm-request\t\(kind)", timeoutMs: 6000)
    }

    func openPermissionSettings(_ kind: String) {
        runRCCommand("perm-open\t\(kind)", timeoutMs: 3000)
    }

    func runNetworkDoctor() {
        guard !isRunningDoctor else { return }
        guard let rcURL = MeonHelperLocator.binaryURL(named: "remote-control") else {
            doctorReport = "未找到内嵌 remote-control 可执行文件。"
            return
        }
        isRunningDoctor = true
        doctorReport = nil
        Task.detached(priority: .userInitiated) { [weak self] in
            let data = MeonHelperProcess.runBoundedProbe(url: rcURL, arguments: ["doctor"], timeout: 14.0)
            let output = data.flatMap { String(data: $0, encoding: .utf8) }?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isRunningDoctor = false
                if let output, !output.isEmpty {
                    self.doctorReport = output
                } else {
                    self.doctorReport = "诊断超时或未返回数据，请检查本地网络权限。"
                }
            }
        }
    }

    // MARK: - Hardware Display & Power Safety Guards (display-guard, virtual-display, pmset)

    @MainActor
    func confirmRestoreDisableSleepBeforeQuit() async -> Bool {
        guard hasOwnedActiveDisableSleep else { return true }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "退出前是否恢复合盖自动休眠？"
        alert.informativeText = "Meonest 当前已开启系统合盖防休眠（pmset disablesleep 1）。恢复默认设置后，合上屏幕将正常自动休眠。"
        alert.addButton(withTitle: "恢复默认休眠并退出")
        alert.addButton(withTitle: "保持当前设置并退出")
        alert.addButton(withTitle: "取消")

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            _ = await setDisableSleep(false)
            return true
        case .alertSecondButtonReturn:
            return true
        default:
            return false
        }
    }

    private func setOwnedDisableSleep(_ owned: Bool) {
        if ownedDisableSleep != owned {
            ownedDisableSleep = owned
        }
        defaults.set(owned, forKey: Self.ownedDisableSleepKey)
    }

    private func evaluateBatterySleepWarning() {
        if !sleepDisabled && ownedDisableSleep {
            setOwnedDisableSleep(false)
        }
        let nextWarning = !onACPower && sleepDisabled && ownedDisableSleep
        if showBatterySleepWarning != nextWarning {
            showBatterySleepWarning = nextWarning
        }
    }

    private func installPowerSourceMonitor() {
        guard powerRunLoopSource == nil else { return }
        let box = PowerCallbackBox(store: self)
        self.powerCallbackBox = box
        let context = Unmanaged.passUnretained(box).toOpaque()
        if let unmanaged = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let box = Unmanaged<PowerCallbackBox>.fromOpaque(ctx).takeUnretainedValue()
            Task { @MainActor in
                box.store?.handlePowerSourceChanged()
            }
        }, context) {
            let source = unmanaged.takeRetainedValue()
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerRunLoopSource = source
        }
    }

    private func removePowerSourceMonitor() {
        if let source = powerRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            powerRunLoopSource = nil
        }
        powerCallbackBox = nil
    }

    private func handlePowerSourceChanged() {
        refreshSystemProbe()
    }

    func refreshSystemProbe() {
        guard !isProbingSystem else { return }
        isProbingSystem = true
        defer { isProbingSystem = false }

        if let onAC = Self.readACPowerInProcess(), onACPower != onAC {
            onACPower = onAC
        }
        let sleepDis = Self.readIOPMRootDomainBool("SleepDisabled") ?? false
        if sleepDisabled != sleepDis {
            sleepDisabled = sleepDis
        }
        if !sleepDis && ownedDisableSleep {
            setOwnedDisableSleep(false)
        }
        if let closed = Self.readIOPMRootDomainBool("AppleClamshellState"), clamshellClosed != closed {
            clamshellClosed = closed
        }
        if !rcSnapshot.daemonOnline {
            let screenOK = CGPreflightScreenCaptureAccess()
            let axOK = AXIsProcessTrusted()
            if rcSnapshot.screenRecordingGranted != screenOK || rcSnapshot.accessibilityGranted != axOK {
                var next = rcSnapshot
                next.screenRecordingGranted = screenOK
                next.accessibilityGranted = axOK
                rcSnapshot = next
            }
        }
        let conflicts = detectLightweightConflicts(ignoreOtherMeonBarBundle: isProbeOnlyMode)
        if externalConflictMessage != conflicts {
            externalConflictMessage = conflicts
        }
        evaluateBatterySleepWarning()
        recomputeActiveCount()
    }

    func setIdleMinutes(_ minutes: Int) {
        let clamped = max(1, min(60, minutes))
        guard config.idleMinutes != clamped else { return }
        config.idleMinutes = clamped
        if guardHelper?.isRunning == true, !isTestingBlackout {
            guardHelper?.send([
                "cmd": "configure",
                "idleSeconds": clamped * 60,
                "mode": RemoteSuiteConfig.normalizeBlackoutMode(config.blackoutMode),
                "keepAwake": config.keepAwake,
            ])
        }
    }

    func toggleRemoteSuite() {
        let turningOn = activeCount == 0
        if turningOn {
            if let conflict = externalConflictMessage {
                setNotice("检测到冲突：\(conflict)，请先关闭另一端的守护后再开启")
                return
            }
            setAutoSleep(enabled: true)
            setVirtualDisplay(active: true)
            if onACPower && !sleepDisabled {
                setLidPolicy(enabled: true)
            }
        } else {
            setAutoSleep(enabled: false)
            setVirtualDisplay(active: false)
            if sleepDisabled {
                setLidPolicy(enabled: false)
            }
        }
    }

    func suspendAllRestrictions() {
        suspendedSnapshot = SuspendedRestrictions(
            autoSleep: config.autoSleepEnabled || autoSleepState != "disabled",
            virtualOnly: config.autoFollowUU || virtualDisplayState == "active",
            sleepDisabled: sleepDisabled
        )
        hasSuspendedSnapshot = true
        setAutoSleep(enabled: false)
        setVirtualDisplay(active: false)
        if rcSnapshot.privacyActive {
            setSessionPrivacy(false)
        }
        if sleepDisabled {
            setLidPolicy(enabled: false)
        }
        setNotice("已一键暂停所有硬件守护限制")
    }

    func restoreLastRestrictions() {
        guard let snap = suspendedSnapshot else { return }
        if (snap.autoSleep || snap.virtualOnly), let conflict = externalConflictMessage {
            setNotice("检测到冲突：\(conflict)，请先关闭冲突进程后再恢复")
            return
        }
        if snap.autoSleep { setAutoSleep(enabled: true) }
        if snap.virtualOnly { setVirtualDisplay(active: true) }
        if snap.sleepDisabled && onACPower { setLidPolicy(enabled: true) }
        suspendedSnapshot = nil
        hasSuspendedSnapshot = false
        setNotice("已恢复上次硬件守护限制")
    }

    func setBlackoutMode(_ mode: String) {
        let normalized = RemoteSuiteConfig.normalizeBlackoutMode(mode)
        config.blackoutMode = normalized
        if guardHelper?.isRunning == true, !isTestingBlackout {
            guardHelper?.send([
                "cmd": "configure",
                "idleSeconds": config.idleMinutes * 60,
                "mode": normalized,
                "keepAwake": config.keepAwake,
            ])
        }
    }

    func setAutoSleep(enabled: Bool) {
        testBlackoutRestoreTask?.cancel()
        testBlackoutRestoreTask = nil
        isTestingBlackout = false
        if enabled, let conflict = externalConflictMessage {
            setNotice(conflict)
            return
        }
        config.autoSleepEnabled = enabled
        if enabled {
            guard ensureGuardHelper() else {
                config.autoSleepEnabled = false
                autoSleepState = "disabled"
                setNotice("未找到或无法启动 display-guard 助手")
                recomputeActiveCount()
                return
            }
            guardHelper?.send([
                "cmd": "configure",
                "idleSeconds": config.idleMinutes * 60,
                "mode": RemoteSuiteConfig.normalizeBlackoutMode(config.blackoutMode),
                "keepAwake": config.keepAwake,
            ])
            autoSleepState = "monitoring"
        } else {
            guardHelper?.stop()
            guardHelper = nil
            autoSleepState = "disabled"
        }
        recomputeActiveCount()
    }

    func testBlackoutNow() {
        triggerTestBlackout15s()
    }

    func triggerTestBlackout15s() {
        if let conflict = externalConflictMessage {
            setNotice(conflict)
            return
        }
        let wasEnabled = config.autoSleepEnabled
        let priorMode = RemoteSuiteConfig.normalizeBlackoutMode(config.blackoutMode)
        guard ensureGuardHelper() else {
            setNotice("未找到或无法启动 display-guard 助手")
            return
        }
        testBlackoutRestoreTask?.cancel()
        isTestingBlackout = true
        guardHelper?.send([
            "cmd": "configure",
            "idleSeconds": config.idleMinutes * 60,
            "mode": "blackout",
            "keepAwake": config.keepAwake,
        ])
        guardHelper?.send(["cmd": "sleep-now", "autoWakeSeconds": 15])
        setNotice("将在 0.7 秒后测试安全黑幕（移动鼠标或 15 秒后自动点亮）", durationSeconds: 5.0)

        testBlackoutRestoreTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 16_500_000_000)
            guard !Task.isCancelled, let self else { return }
            self.finishTestBlackout(wasEnabled: wasEnabled, priorMode: priorMode)
        }
    }

    private func finishTestBlackout(wasEnabled: Bool, priorMode: String) {
        testBlackoutRestoreTask?.cancel()
        testBlackoutRestoreTask = nil
        isTestingBlackout = false
        if config.autoSleepEnabled || (wasEnabled && config.autoSleepEnabled) {
            let targetMode = RemoteSuiteConfig.normalizeBlackoutMode(config.blackoutMode.isEmpty ? priorMode : config.blackoutMode)
            guardHelper?.send([
                "cmd": "configure",
                "idleSeconds": config.idleMinutes * 60,
                "mode": targetMode,
                "keepAwake": config.keepAwake,
            ])
            autoSleepState = "monitoring"
        } else {
            guardHelper?.stop()
            guardHelper = nil
            autoSleepState = "disabled"
        }
        recomputeActiveCount()
    }

    /// Hardware physical-display soft power-off (`virtual-only` via SkyLight `CGSConfigureDisplayEnabled` with clamshell safety interlock).
    func setVirtualDisplay(active: Bool, device: VirtualDisplayDevice? = nil) {
        if active, let conflict = externalConflictMessage {
            setNotice(conflict)
            return
        }
        if let device {
            config.selectedDeviceID = device.id
            config.selectedWidth = device.width
            config.selectedHeight = device.height
            config.hiDPI = device.hiDPI
            config.refreshRate = device.refreshRate
        } else if let md = rcSnapshot.mainDisplay {
            config.selectedWidth = md.targetPixelW
            config.selectedHeight = md.targetPixelH
            config.hiDPI = md.targetHiDPI
        }
        config.autoFollowUU = active
        if active {
            guard ensureVirtualHelper() else {
                config.autoFollowUU = false
                virtualDisplayState = "inactive"
                setNotice("未找到或无法启动 virtual-display 助手")
                recomputeActiveCount()
                return
            }
            let mode = config.virtualDisplayMode == "extended" ? "virtual-only" : config.virtualDisplayMode
            virtualHelper?.send([
                "cmd": "create",
                "width": config.selectedWidth,
                "height": config.selectedHeight,
                "hiDPI": config.hiDPI,
                "refreshRate": Double(config.refreshRate),
                "name": "MeonBar Virtual",
                "displayMode": mode,
            ])
            virtualDisplayState = "active"
        } else {
            virtualHelper?.send(["cmd": "destroy"])
            virtualHelper?.stop()
            virtualHelper = nil
            virtualDisplayState = "inactive"
        }
        recomputeActiveCount()
    }

    func updateVirtualDisplayMode(_ mode: String) {
        config.virtualDisplayMode = mode
        if virtualHelper?.isRunning == true {
            virtualHelper?.send(["cmd": "set-mode", "displayMode": mode])
        }
    }

    func setLidPolicy(enabled: Bool) {
        Task { @MainActor [weak self] in
            _ = await self?.setDisableSleep(enabled)
        }
    }

    @discardableResult
    func setDisableSleep(_ enable: Bool) async -> Bool {
        guard !lidPolicyBusy else { return false }
        if enable && !onACPower {
            setNotice("仅接通电源时允许开启系统合盖防休眠")
            return false
        }
        lidPolicyBusy = true
        let targetVal = enable ? "1" : "0"
        let script = "do shell script \"/usr/bin/pmset -a disablesleep \(targetVal)\" with administrator privileges"

        let exitStatus: Int32 = await withCheckedContinuation { continuation in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = ["-e", script]
            proc.standardInput = FileHandle.nullDevice
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            proc.terminationHandler = { finished in
                continuation.resume(returning: finished.terminationStatus)
            }
            do {
                try proc.run()
            } catch {
                continuation.resume(returning: -1)
            }
        }

        let confirmed: Bool? = await Task.detached(priority: .userInitiated) {
            let pmsetURL = URL(fileURLWithPath: "/usr/bin/pmset")
            guard let data = MeonHelperProcess.runBoundedProbe(url: pmsetURL, arguments: ["-g"], timeout: 3.0),
                  let text = String(data: data, encoding: .utf8) else {
                return nil
            }
            return MeonRemoteSuiteLogic.parseSleepDisabledFromPmset(text)
        }.value

        lidPolicyBusy = false
        if let confirmed {
            sleepDisabled = confirmed
        } else if exitStatus == 0 {
            sleepDisabled = enable
        }

        if exitStatus == 0 && sleepDisabled == enable {
            setOwnedDisableSleep(enable)
            setNotice(enable ? "已开启系统合盖防休眠" : "已恢复系统默认合盖休眠")
        } else {
            if !sleepDisabled {
                setOwnedDisableSleep(false)
            }
            setNotice("未授权或未能修改系统合盖策略")
        }
        evaluateBatterySleepWarning()
        recomputeActiveCount()
        return sleepDisabled == enable && exitStatus == 0
    }

    @discardableResult
    private func ensureGuardHelper() -> Bool {
        if let existing = guardHelper, existing.isRunning {
            return true
        }
        guardHelper = nil
        guard let url = MeonHelperLocator.binaryURL(named: "display-guard") else { return false }
        let pid = ProcessInfo.processInfo.processIdentifier
        let proc = MeonJSONLHelperProcess(binaryURL: url, arguments: ["--daemon", "--parent-pid", "\(pid)"])
        proc.onMessage = { [weak self] obj in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let errMsg = ((obj["lastError"] as? String) ?? (obj["error"] as? String))?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let errMsg, !errMsg.isEmpty {
                    self.setNotice(errMsg)
                }
                if (obj["ok"] as? Bool) == false {
                    if self.isTestingBlackout {
                        self.finishTestBlackout(wasEnabled: self.config.autoSleepEnabled, priorMode: self.config.blackoutMode)
                    } else {
                        self.config.autoSleepEnabled = false
                        self.autoSleepState = "disabled"
                        self.guardHelper?.stop()
                        self.guardHelper = nil
                        self.recomputeActiveCount()
                    }
                    return
                }
                if let st = obj["state"] as? String {
                    let prevState = self.autoSleepState
                    self.autoSleepState = st
                    if self.isTestingBlackout && prevState == "blanked" && st != "blanked" {
                        self.finishTestBlackout(wasEnabled: self.config.autoSleepEnabled, priorMode: self.config.blackoutMode)
                        return
                    }
                    self.recomputeActiveCount()
                }
            }
        }
        proc.onTermination = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.guardHelper === proc {
                    self.guardHelper = nil
                    self.isTestingBlackout = false
                    self.testBlackoutRestoreTask?.cancel()
                    self.testBlackoutRestoreTask = nil
                    if self.config.autoSleepEnabled {
                        self.config.autoSleepEnabled = false
                    }
                    self.autoSleepState = "disabled"
                    self.recomputeActiveCount()
                }
            }
        }
        if proc.start() {
            guardHelper = proc
            return true
        }
        return false
    }

    @discardableResult
    private func ensureVirtualHelper() -> Bool {
        if let existing = virtualHelper, existing.isRunning {
            return true
        }
        virtualHelper = nil
        guard let url = MeonHelperLocator.binaryURL(named: "virtual-display") else { return false }
        let pid = ProcessInfo.processInfo.processIdentifier
        let proc = MeonJSONLHelperProcess(binaryURL: url, arguments: ["--daemon", "--parent-pid", "\(pid)"])
        proc.onMessage = { [weak self] obj in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let errMsg = ((obj["lastError"] as? String) ?? (obj["error"] as? String))?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let errMsg, !errMsg.isEmpty {
                    self.setNotice(errMsg)
                }
                let st = obj["state"] as? String
                if (obj["ok"] as? Bool) == false || st == "error" || st == "failed" {
                    self.config.autoFollowUU = false
                    self.virtualDisplayState = "inactive"
                    self.virtualHelper?.stop()
                    self.virtualHelper = nil
                    self.recomputeActiveCount()
                    return
                }
                if let st {
                    self.virtualDisplayState = st
                    self.recomputeActiveCount()
                }
            }
        }
        proc.onTermination = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.virtualHelper === proc {
                    self.virtualHelper = nil
                    if self.config.autoFollowUU {
                        self.config.autoFollowUU = false
                    }
                    self.virtualDisplayState = "inactive"
                    self.recomputeActiveCount()
                }
            }
        }
        if proc.start() {
            virtualHelper = proc
            return true
        }
        return false
    }

    func setNotice(_ message: String, durationSeconds: Double = 3.5) {
        noticeDismissTask?.cancel()
        lastNotice = message
        noticeDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(durationSeconds * 1_000_000_000))
            guard !Task.isCancelled, let self, self.lastNotice == message else { return }
            self.lastNotice = nil
        }
    }

    private func recomputeActiveCount() {
        let effectiveAutoSleep = config.autoSleepEnabled || (!isTestingBlackout && autoSleepState != "disabled")
        let nextCount = MeonRemoteSuiteLogic.activeCount(
            autoSleepEnabled: effectiveAutoSleep,
            virtualActiveOrAutoUU: config.autoFollowUU || virtualDisplayState == "active",
            sleepDisabled: sleepDisabled
        )
        if activeCount != nextCount {
            activeCount = nextCount
        }
        reconcileSystemProbeTimer()
    }

    private func reconcileSystemProbeTimer() {
        guard !isProbeOnlyMode else { return }
        let desired: TimeInterval = activeCount == 0 ? 120 : 45
        guard systemProbeTimer == nil || abs(systemProbeInterval - desired) > 0.5 else { return }
        systemProbeTimer?.invalidate()
        systemProbeInterval = desired
        systemProbeTimer = Timer.scheduledTimer(withTimeInterval: desired, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshSystemProbe()
            }
        }
    }

    private func persistConfig() {
        if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    // MARK: - In-Process Power, IORegistry & Lightweight Conflict Checks

    nonisolated private static func readACPowerInProcess() -> Bool? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sourceType = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String? else {
            return nil
        }
        return sourceType == (kIOPMACPowerKey as String)
    }

    nonisolated private static func readIOPMRootDomainBool(_ key: String) -> Bool? {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(root) }
        guard let prop = IORegistryEntryCreateCFProperty(root, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        if let num = prop as? NSNumber {
            return num.boolValue
        }
        return nil
    }

    private func detectLightweightConflicts(ignoreOtherMeonBarBundle: Bool = false) -> String? {
        let myPID = ProcessInfo.processInfo.processIdentifier
        if !ignoreOtherMeonBarBundle {
            let otherMeonBars = NSRunningApplication.runningApplications(withBundleIdentifier: "local.meon.meonbar")
            for app in otherMeonBars where app.processIdentifier != myPID && !app.isTerminated {
                if Darwin.kill(app.processIdentifier, 0) == 0 {
                    return "另一份 Meonest 远控守护正在运行"
                }
            }
        }
        for app in NSWorkspace.shared.runningApplications where app.processIdentifier != myPID && !app.isTerminated {
            let exeName = app.executableURL?.lastPathComponent ?? ""
            if exeName.caseInsensitiveCompare("UUDisplay") == .orderedSame
                || (app.bundleIdentifier?.localizedCaseInsensitiveContains("uudisplay") == true) {
                if Darwin.kill(app.processIdentifier, 0) == 0 {
                    return "UU伴侣 (UUDisplay) 正在运行"
                }
            }
        }
        return nil
    }
}
