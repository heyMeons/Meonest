import AppKit
import Combine
import Darwin
import Foundation
import MeonBarModulesCore
import SQLite3

@MainActor
final class MeonAgentActivityStore: ObservableObject {
    nonisolated static var defaultSocketPath: String {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("MeonBar", isDirectory: true)
            .appendingPathComponent("agent-activity.sock")
            .path
    }

    @Published private(set) var sessions: [AgentSessionItem] = [] {
        didSet {
            reconcileTaskProgressEffects()
        }
    }
    @Published private(set) var assignedEffectsBySessionID: [String: MeonTaskProgressEffect] = [:]
    private var effectAssigner = MeonTaskEffectAssigner()

    private func reconcileTaskProgressEffects() {
        let activeIDs = sessions
            .filter { $0.state.isActive || $0.state.needsAttention }
            .map(\.id)
        effectAssigner.reconcile(activeSessionIDs: activeIDs)
        if assignedEffectsBySessionID != effectAssigner.activeAssignments {
            assignedEffectsBySessionID = effectAssigner.activeAssignments
        }
    }

    func resolvedProgressEffect(
        for sessionID: String,
        config: MeonBarLayoutConfig
    ) -> MeonTaskProgressEffect {
        effectAssigner.resolvedEffect(forSessionID: sessionID, config: config)
    }
    @Published private(set) var socketPath: String = MeonAgentActivityStore.defaultSocketPath
    @Published private(set) var socketListening = false
    @Published private(set) var lastNotice: String?
    @Published private(set) var activeBanner: AgentActivityBanner?
    @Published private(set) var orbVisualState: MeonOrbVisualState = .standby
    @Published private(set) var recentCompletedAt: Date?

    private struct TranscriptCacheEntry {
        let byteCount: UInt64
        let modifiedAt: Date?
        let isRunningHint: Bool
        let recentlyModified: Bool
        let metrics: AntigravityTranscriptMetrics
    }

    private struct CodexIndexCacheEntry {
        let byteCount: UInt64
        let modifiedAt: Date?
        let items: [AgentSessionItem]
    }

    private final class PassiveParseCache: @unchecked Sendable {
        private let lock = NSLock()
        private var transcripts: [String: TranscriptCacheEntry] = [:]
        private var codexIndex: CodexIndexCacheEntry?

        func cachedTranscript(
            path: String,
            byteCount: UInt64,
            modifiedAt: Date?,
            isRunningHint: Bool,
            recentlyModified: Bool
        ) -> AntigravityTranscriptMetrics? {
            lock.lock()
            defer { lock.unlock() }
            guard let entry = transcripts[path],
                  entry.byteCount == byteCount,
                  entry.modifiedAt == modifiedAt,
                  entry.isRunningHint == isRunningHint,
                  entry.recentlyModified == recentlyModified
            else {
                return nil
            }
            return entry.metrics
        }

        func storeTranscript(
            path: String,
            byteCount: UInt64,
            modifiedAt: Date?,
            isRunningHint: Bool,
            recentlyModified: Bool,
            metrics: AntigravityTranscriptMetrics
        ) {
            lock.lock()
            defer { lock.unlock() }
            if transcripts.count > 64 {
                transcripts.removeAll(keepingCapacity: true)
            }
            transcripts[path] = TranscriptCacheEntry(
                byteCount: byteCount,
                modifiedAt: modifiedAt,
                isRunningHint: isRunningHint,
                recentlyModified: recentlyModified,
                metrics: metrics
            )
        }

        func cachedCodexIndex(byteCount: UInt64, modifiedAt: Date?) -> [AgentSessionItem]? {
            lock.lock()
            defer { lock.unlock() }
            guard let entry = codexIndex,
                  entry.byteCount == byteCount,
                  entry.modifiedAt == modifiedAt
            else {
                return nil
            }
            return entry.items
        }

        func storeCodexIndex(byteCount: UInt64, modifiedAt: Date?, items: [AgentSessionItem]) {
            lock.lock()
            defer { lock.unlock() }
            codexIndex = CodexIndexCacheEntry(byteCount: byteCount, modifiedAt: modifiedAt, items: items)
        }
    }

    nonisolated private static let passiveParseCache = PassiveParseCache()

    private var timer: Timer?
    private var pollIntervalSeconds: TimeInterval = 0
    private var bannerDismissTask: Task<Void, Never>?
    private var completedExpireTask: Task<Void, Never>?
    private var serverFD: Int32 = -1
    private var serverSocketInode: ino_t = 0
    private var acceptSource: DispatchSourceRead?
    private var pendingClientFDs: [String: Int32] = [:]
    private weak var systemMonitorStore: MeonSystemMonitorStore?
    private weak var layoutStore: MeonBarLayoutStore?
    private var socketSessions: [String: AgentSessionItem] = [:]
    private var socketSubagentsByParent: [String: [String: AgentSubagentItem]] = [:]
    private var previousStatesByID: [String: AgentSessionState] = [:]
    private var hasSeededInitialState = false
    private var admissionTracker = MeonSessionAdmissionTracker()
    private var latestObservedWatermarks: [String: MeonSessionAdmissionTracker.BaselineSnapshot] = [:]
    private var isShowcaseMode = false

    var thinkingCount: Int {
        sessions.filter { $0.state == .thinking }.count
    }

    var workingCount: Int {
        sessions.filter { $0.state == .running || $0.state == .compacting }.count
    }

    var runningCount: Int {
        sessions.filter { $0.state.isActive }.count
    }

    var completedCount: Int {
        sessions.filter { $0.state == .completed }.count
    }

    var clearableCount: Int {
        sessions.filter { $0.state == .completed || $0.state == .idle }.count
    }

    var confirmationCount: Int {
        sessions.filter { $0.state == .waitingApproval || $0.state == .waitingQuestion }.count
    }

    var errorCount: Int {
        sessions.filter { $0.state == .error }.count
    }

    var attentionCount: Int {
        sessions.filter { $0.state.needsAttention }.count
    }

    var activeSessions: [AgentSessionItem] {
        sessions.filter { $0.state.isActive || $0.state.needsAttention }
    }

    var hasActiveInlineCard: Bool {
        !activeSessions.isEmpty
    }

    var primaryActiveSession: AgentSessionItem? {
        sessions.first(where: { $0.state.needsAttention })
            ?? sessions.first(where: { $0.state.isActive })
            ?? sessions.first
    }

    func start(listenSocket: Bool = true, systemMonitorStore: MeonSystemMonitorStore?, layoutStore: MeonBarLayoutStore? = nil) {
        self.systemMonitorStore = systemMonitorStore
        self.layoutStore = layoutStore
        if listenSocket && (layoutStore?.config.hookSocketEnabled ?? true) {
            startUnixSocketServer()
        }
        refreshPassiveSessions()
        reconcilePollTimer()
    }

    private func reconcilePollTimer() {
        let desiredInterval: TimeInterval = hasActiveInlineCard ? 5.0 : 10.0
        guard abs(pollIntervalSeconds - desiredInterval) > 0.1 || timer == nil else { return }
        pollIntervalSeconds = desiredInterval
        timer?.invalidate()
        let nextTimer = Timer.scheduledTimer(withTimeInterval: desiredInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshPassiveSessions()
            }
        }
        nextTimer.tolerance = desiredInterval * 0.2
        timer = nextTimer
    }

    func applyHookSocketPreference(_ enabled: Bool, forPreview: Bool) {
        guard !forPreview else { return }
        if enabled {
            if !socketListening { startUnixSocketServer() }
        } else if socketListening {
            stopUnixSocketServer()
        }
    }

    func handleLayoutConfigChanged(_ config: MeonBarLayoutConfig) {
        guard !isShowcaseMode else { return }
        var removedAnySocketSession = false
        for (id, var item) in socketSessions {
            let agent = item.resolvedAgentID
            if !config.isAgentEnabled(id: agent.rawValue) {
                clearPendingRequest(on: &item, sendPassthrough: true)
                socketSessions.removeValue(forKey: id)
                socketSubagentsByParent.removeValue(forKey: id)
                removedAnySocketSession = true
            } else if var req = item.pendingRequest,
                      req.canInlineRespond,
                      !config.isInlineApprovalEnabled(id: agent.rawValue) {
                closePendingClientFD(forRequestID: req.id, sendPassthrough: true)
                req = AgentInteractionRequest(
                    id: req.id,
                    kind: req.kind,
                    summary: req.summary,
                    detail: req.detail,
                    toolName: req.toolName,
                    options: req.options,
                    canInlineRespond: false
                )
                item.pendingRequest = req
                socketSessions[id] = item
                removedAnySocketSession = true
            }
        }
        let filteredExisting = sessions.filter { config.isAgentEnabled(id: $0.resolvedAgentID.rawValue) }
        if filteredExisting != sessions || removedAnySocketSession {
            sessions = filteredExisting
            previousStatesByID = Dictionary(filteredExisting.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
            if let banner = activeBanner,
               !config.isAgentEnabled(provider: banner.provider) {
                dismissBanner()
            } else {
                recomputeOrbState()
            }
        }
        refreshPassiveSessions()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        bannerDismissTask?.cancel()
        bannerDismissTask = nil
        completedExpireTask?.cancel()
        completedExpireTask = nil
        stopUnixSocketServer()
    }

    func dismissBanner() {
        bannerDismissTask?.cancel()
        bannerDismissTask = nil
        activeBanner = nil
        recomputeOrbState()
    }

    func triggerDemoBanner(kind: AgentActivityBannerKind) {
        let req: AgentInteractionRequest? = {
            guard kind == .awaitingConfirmation else { return nil }
            return AgentInteractionRequest(
                id: "demo-req-\(UUID().uuidString.prefix(6))",
                kind: .approval,
                summary: "执行构建校验",
                detail: "./Scripts/build_and_run.sh --verify",
                toolName: "Bash",
                options: [],
                canInlineRespond: true
            )
        }()

        let title: String
        let detail: String
        let provider: AIProviderKind = .codex

        switch kind {
        case .newTask:
            title = "Meonest · 液态光球"
            detail = "正在编译 Metal 着色器"
        case .awaitingConfirmation:
            title = "Meonest · 验证构建"
            detail = "Bash 请求执行构建校验"
        case .completed:
            title = "Meonest · 构建校验"
            detail = "6 项核心测试全部通过"
            markRecentCompletion()
        case .error:
            title = "Codex · 构建失败"
            detail = "签名校验未通过"
        }

        presentBanner(
            AgentActivityBanner(
                kind: kind,
                sessionID: "demo-\(kind.rawValue)",
                provider: provider,
                title: title,
                detail: detail,
                request: req
            ),
            autoDismissAfter: kind == .awaitingConfirmation ? nil : 5.0
        )
    }

    func refreshPassiveSessions() {
        guard !isShowcaseMode else { return }
        let admitted = admissionTracker.admittedIDs
        let baseline = admissionTracker.baselineByID
        let launch = admissionTracker.launchDate
        let cfg = layoutStore?.config ?? .default
        Task.detached(priority: .utility) {
            let discovered = Self.discoverPassiveSessions(
                admittedIDs: admitted,
                baselineWatermarks: baseline,
                launchDate: launch,
                config: cfg
            )
            await MainActor.run { [weak self] in
                self?.mergeSessions(discovered: discovered)
            }
        }
    }

    func clearCompleted() {
        clearCompletedSessions()
    }

    func clearCompletedSessions() {
        let removableIDs = Set(sessions.filter { $0.state == .completed || $0.state == .idle }.map(\.id))
        guard !removableIDs.isEmpty else { return }
        admissionTracker.dismiss(ids: removableIDs, latestSnapshots: latestObservedWatermarks)
        for id in removableIDs {
            if var sockItem = socketSessions.removeValue(forKey: id) {
                clearPendingRequest(on: &sockItem, sendPassthrough: false)
            }
            socketSubagentsByParent.removeValue(forKey: id)
        }
        let remaining = sessions.filter { !removableIDs.contains($0.id) }
        previousStatesByID = Dictionary(remaining.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
        sessions = remaining
        recentCompletedAt = nil
        recomputeOrbState()
    }

    func resetForPreviewEmptySnapshot() {
        isShowcaseMode = true
        sessions = []
        recentCompletedAt = nil
        recomputeOrbState()
    }

    func seedPreviewShowcaseSessions() {
        isShowcaseMode = true
        let now = Date()
        sessions = [
            AgentSessionItem(
                id: "preview-active-main",
                provider: .antigravity,
                title: "定制码头应用程序规划与评估",
                model: "gemini-2.5-pro",
                state: .thinking,
                updatedAt: now,
                tokensThisTurn: 33_500_000,
                detail: "Inspecting popups, sys-monitor AI processes, and QuotaView logic",
                startedAt: now.addingTimeInterval(-240),
                outputRateTokPerSec: 119,
                totalTokens: 33_500_000
            ),
            AgentSessionItem(
                id: "preview-active-sub",
                provider: .antigravity,
                title: "审查 OpenCode 项目修改",
                model: "claude-sonnet-4",
                state: .thinking,
                updatedAt: now.addingTimeInterval(-18),
                tokensThisTurn: 6_300_000,
                detail: "Running live smoke verification on preview environment",
                startedAt: now.addingTimeInterval(-660),
                outputRateTokPerSec: 9,
                totalTokens: 6_300_000,
                subagents: [
                    AgentSubagentItem(
                        id: "preview-sub-browser",
                        parentID: "preview-active-sub",
                        provider: .antigravity,
                        name: "browser",
                        model: "claude-sonnet-4",
                        state: .running,
                        detail: "Inspecting preview route",
                        startedAt: now.addingTimeInterval(-25),
                        updatedAt: now
                    )
                ]
            ),
            AgentSessionItem(
                id: "preview-completed",
                provider: .antigravity,
                title: "梳理跨端通信协议与单测",
                model: "gemini-2.5-pro",
                state: .completed,
                updatedAt: now.addingTimeInterval(-45),
                tokensThisTurn: 1_400_000,
                detail: "已完成核心状态机与 24 项协议边界单测的整理与回归验证",
                startedAt: now.addingTimeInterval(-40),
                outputRateTokPerSec: 101,
                totalTokens: 1_400_000
            ),
        ]
        recomputeOrbState()
    }

    private struct PassiveDiscoveryResult: Sendable {
        let candidates: [MeonObservedSessionCandidate]
        let antigravityReadFailed: Bool
    }

    private func mergeSessions(discovered: PassiveDiscoveryResult) {
        guard !isShowcaseMode else { return }
        let now = Date()
        let cfg = layoutStore?.config ?? .default

        for c in discovered.candidates {
            latestObservedWatermarks[c.item.id] = MeonSessionAdmissionTracker.BaselineSnapshot(
                activityWatermark: c.activityWatermark,
                transcriptByteCount: c.transcriptByteCount
            )
        }

        let passiveIDs = Set(discovered.candidates.map(\.item.id))

        // Expire stale socket-only active sessions after 15 minutes without updates & drop disabled agents
        for (id, var sockItem) in socketSessions {
            if !cfg.isAgentEnabled(id: sockItem.resolvedAgentID.rawValue) {
                clearPendingRequest(on: &sockItem, sendPassthrough: true)
                socketSessions.removeValue(forKey: id)
                previousStatesByID.removeValue(forKey: id)
                continue
            }
            if !passiveIDs.contains(id),
               sockItem.state.isActive,
               now.timeIntervalSince(sockItem.updatedAt) > MeonSessionAdmissionTracker.staleSocketActiveTimeoutSeconds {
                clearPendingRequest(on: &sockItem, sendPassthrough: false)
                socketSessions.removeValue(forKey: id)
                previousStatesByID.removeValue(forKey: id)
            }
        }

        for (parentKey, var subsByID) in socketSubagentsByParent {
            subsByID = subsByID.filter { _, sub in
                let enabled = cfg.isAgentEnabled(provider: sub.provider)
                let stale = sub.state.isActive && now.timeIntervalSince(sub.updatedAt) > MeonSessionAdmissionTracker.staleSocketActiveTimeoutSeconds
                return enabled && !stale
            }
            if subsByID.isEmpty {
                socketSubagentsByParent.removeValue(forKey: parentKey)
            } else {
                socketSubagentsByParent[parentKey] = subsByID
            }
        }

        // If the very first Antigravity SQLite read failed transiently, defer seeding baseline so we don't miss historical rows
        if discovered.antigravityReadFailed && !admissionTracker.hasSeededBaseline {
            let liveOnly = Array(socketSessions.values).sorted { lhs, rhs in
                let p0 = sortPriority(lhs.state)
                let p1 = sortPriority(rhs.state)
                if p0 != p1 { return p0 < p1 }
                return lhs.updatedAt > rhs.updatedAt
            }
            if liveOnly != sessions {
                sessions = liveOnly
            }
            recomputeOrbState()
            return
        }

        let sockSubMap = socketSubagentsByParent.mapValues { Array($0.values) }
        var nextSessions = admissionTracker.reconcile(
            candidates: discovered.candidates,
            liveSocketSessions: socketSessions,
            liveSocketSubagentsByParent: sockSubMap,
            now: now
        ).filter { cfg.isAgentEnabled(id: $0.resolvedAgentID.rawValue) }

        // On transient SQLite open/busy failure, preserve previously admitted passive Antigravity sessions & states intact
        if discovered.antigravityReadFailed && cfg.isAgentEnabled(.antigravity) {
            let existingIDs = Set(nextSessions.map(\.id))
            let preserved = sessions.filter { item in
                item.provider == .antigravity
                    && !existingIDs.contains(item.id)
                    && admissionTracker.admittedIDs.contains(item.id)
            }
            if !preserved.isEmpty {
                nextSessions.append(contentsOf: preserved)
                nextSessions.sort { lhs, rhs in
                    let p0 = sortPriority(lhs.state)
                    let p1 = sortPriority(rhs.state)
                    if p0 != p1 { return p0 < p1 }
                    return lhs.updatedAt > rhs.updatedAt
                }
            }
        }

        if hasSeededInitialState {
            detectTransitionsAndEmitBanner(nextSessions: nextSessions)
        } else {
            hasSeededInitialState = true
        }

        previousStatesByID = Dictionary(nextSessions.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
        if nextSessions != sessions {
            sessions = nextSessions
        }
        recomputeOrbState()
    }

    private func sortPriority(_ state: AgentSessionState) -> Int {
        if state.needsAttention { return 0 }
        if state.isActive { return 1 }
        if state == .completed { return 2 }
        return 3
    }

    private func detectTransitionsAndEmitBanner(nextSessions: [AgentSessionItem]) {
        let allowAutoPopup = layoutStore?.config.autoPopupLiveAlerts ?? true
        let configuredDuration = TimeInterval(layoutStore?.config.autoPopupDurationSeconds ?? 5)

        // Priority 1: Waiting approval / question
        if let urgent = nextSessions.first(where: { item in
            let prev = previousStatesByID[item.id]
            return item.state.needsAttention && prev != item.state
        }) {
            guard allowAutoPopup else { return }
            let kind: AgentActivityBannerKind = urgent.state == .error ? .error : .awaitingConfirmation
            presentBanner(
                AgentActivityBanner(
                    kind: kind,
                    sessionID: urgent.id,
                    provider: urgent.provider,
                    title: urgent.title,
                    detail: urgent.pendingRequest?.summary ?? urgent.state.label,
                    request: urgent.pendingRequest
                ),
                autoDismissAfter: configuredDuration
            )
            return
        }

        // Priority 2: Completed (active -> idle/completed)
        if let finished = nextSessions.first(where: { item in
            let prev = previousStatesByID[item.id]
            return prev?.isActive == true && (item.state == .idle || item.state == .completed)
        }) {
            markRecentCompletion()
            guard allowAutoPopup else { return }
            presentBanner(
                AgentActivityBanner(
                    kind: .completed,
                    sessionID: finished.id,
                    provider: finished.provider,
                    title: finished.title,
                    detail: "任务已完成"
                ),
                autoDismissAfter: configuredDuration
            )
            return
        }

        // Priority 3: Newly started active task
        if let started = nextSessions.first(where: { item in
            let prev = previousStatesByID[item.id]
            return item.state.isActive && (prev == nil || !prev!.isActive)
        }) {
            guard allowAutoPopup else { return }
            presentBanner(
                AgentActivityBanner(
                    kind: .newTask,
                    sessionID: started.id,
                    provider: started.provider,
                    title: started.title,
                    detail: started.model ?? "开始执行"
                ),
                autoDismissAfter: configuredDuration
            )
        }
    }

    private func presentBanner(_ banner: AgentActivityBanner, autoDismissAfter: TimeInterval?) {
        bannerDismissTask?.cancel()
        bannerDismissTask = nil
        activeBanner = banner
        recomputeOrbState()

        if let delay = autoDismissAfter {
            bannerDismissTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard !Task.isCancelled, let self else { return }
                if self.activeBanner?.id == banner.id {
                    self.activeBanner = nil
                    self.recomputeOrbState()
                }
            }
        }
    }

    private func markRecentCompletion() {
        completedExpireTask?.cancel()
        recentCompletedAt = Date()
        recomputeOrbState()
        completedExpireTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.recentCompletedAt = nil
            self.recomputeOrbState()
        }
    }

    private func recomputeOrbState() {
        if confirmationCount > 0 || activeBanner?.kind == .awaitingConfirmation {
            orbVisualState = .awaitingConfirmation
        } else if errorCount > 0 || activeBanner?.kind == .error {
            orbVisualState = .error
        } else if sessions.contains(where: { $0.state == .compacting }) {
            orbVisualState = .compactingContext
        } else if workingCount > 0 {
            orbVisualState = .working
        } else if thinkingCount > 0 || activeBanner?.kind == .newTask {
            orbVisualState = .thinking
        } else if recentCompletedAt != nil || activeBanner?.kind == .completed || completedCount > 0 {
            orbVisualState = .completed
        } else {
            orbVisualState = .standby
        }
        if !isShowcaseMode {
            reconcilePollTimer()
        }
    }

    private func closePendingClientFD(forRequestID requestID: String?, sendPassthrough: Bool = false) {
        guard let requestID, let fd = pendingClientFDs.removeValue(forKey: requestID) else { return }
        if sendPassthrough {
            Self.writePassthroughAndClose(fd: fd, requestID: requestID)
        } else {
            Darwin.close(fd)
        }
    }

    private func clearPendingRequest(on item: inout AgentSessionItem, sendPassthrough: Bool = false) {
        if let oldReqID = item.pendingRequest?.id {
            closePendingClientFD(forRequestID: oldReqID, sendPassthrough: sendPassthrough)
        }
        item.pendingRequest = nil
    }

    nonisolated private static func writePassthroughAndClose(fd: Int32, requestID: String?) {
        var payload: [String: Any] = [
            "ok": false,
            "outcome": "passthrough",
        ]
        if let requestID {
            payload["eventID"] = requestID
        }
        if var line = try? JSONSerialization.data(withJSONObject: payload) {
            line.append(0x0A)
            line.withUnsafeBytes { raw in
                if let base = raw.baseAddress {
                    _ = Darwin.write(fd, base, raw.count)
                }
            }
        }
        Darwin.close(fd)
    }

    func respondToRequest(sessionID: String, requestID: String, outcome: String, answerText: String? = nil) {
        if sessionID.hasPrefix("demo-") {
            if activeBanner?.sessionID == sessionID {
                dismissBanner()
            }
            let verdict = outcome == "deny" ? "已拒绝" : "已允许"
            setNotice(verdict)
            return
        }

        var payload: [String: Any] = [
            "ok": true,
            "eventID": requestID,
            "outcome": outcome,
        ]
        if let answerText, !answerText.isEmpty {
            payload["answer"] = answerText
        }
        if let fd = pendingClientFDs.removeValue(forKey: requestID),
           let data = try? JSONSerialization.data(withJSONObject: payload) {
            var line = data
            line.append(0x0A)
            line.withUnsafeBytes { raw in
                if let base = raw.baseAddress {
                    _ = Darwin.write(fd, base, raw.count)
                }
            }
            Darwin.close(fd)
        }
        if var item = socketSessions[sessionID] {
            item.pendingRequest = nil
            item.state = outcome == "deny" ? .idle : .running
            item.updatedAt = Date()
            socketSessions[sessionID] = item
            refreshPassiveSessions()
        }
        if activeBanner?.sessionID == sessionID {
            dismissBanner()
        }
        setNotice(outcome == "deny" ? "已拒绝" : (outcome == "answer" ? "已回复" : "已允许"))
    }

    private func setNotice(_ message: String) {
        lastNotice = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if self?.lastNotice == message {
                self?.lastNotice = nil
            }
        }
    }

    func jumpToSession(_ item: AgentSessionItem) {
        let bundleID = item.jumpBundleID ?? Self.defaultBundleID(for: item.provider)
        jumpToProvider(provider: item.provider, bundleID: bundleID)
    }

    func jumpToProvider(provider: AIProviderKind, bundleID: String? = nil) {
        let target = bundleID ?? Self.defaultBundleID(for: provider)
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: target).first {
            app.activate(options: [.activateAllWindows])
            return
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private static func defaultBundleID(for provider: AIProviderKind) -> String {
        let candidates = MeonAgentID.from(provider: provider).detectAppBundleIDs
        for bid in candidates {
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) != nil {
                return bid
            }
        }
        return candidates.first ?? "com.apple.Terminal"
    }

    // MARK: - Antigravity SQLite + Transcript Telemetry Discovery (Read-Only)

    nonisolated private static func isSafeConversationID(_ cid: String) -> Bool {
        !cid.isEmpty && !cid.contains("/") && !cid.contains("\\") && !cid.contains("..") && !cid.contains("\0")
    }

    nonisolated private static func discoverPassiveSessions(
        admittedIDs: Set<String>,
        baselineWatermarks: [String: MeonSessionAdmissionTracker.BaselineSnapshot],
        launchDate: Date,
        config: MeonBarLayoutConfig
    ) -> PassiveDiscoveryResult {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let now = Date()
        var candidates: [MeonObservedSessionCandidate] = []
        var seenIDs = Set<String>()
        var antigravityReadFailed = false

        // 1. Read real conversation titles + states + subagent rows from Antigravity SQLite DB
        if config.isAgentEnabled(.antigravity) {
            let dbURL = home.appendingPathComponent(".gemini/antigravity/conversation_summaries.db")
            let brainDir = home.appendingPathComponent(".gemini/antigravity/brain")

            let dbRowsOpt = readAntigravitySQLiteSummaries(dbURL: dbURL, limit: 24)
            let subagentRowsOpt = readAntigravitySQLiteSubagents(dbURL: dbURL, limit: 48)
            if dbRowsOpt == nil {
                antigravityReadFailed = true
            }
            let dbRows = dbRowsOpt ?? []
            let subagentRows = subagentRowsOpt ?? []
            var subagentsByParent = Dictionary(grouping: subagentRows) { $0.parentConversationID.lowercased() }

            for row in dbRows {
                guard isSafeConversationID(row.conversationID) else { continue }
                let key = "agy:\(row.conversationID)"
                seenIDs.insert(key)
                let isDBRunning = row.status.contains("RUNNING") || (row.notFullyIdle && now.timeIntervalSince(row.modifiedAt) < 180)
                let parentSubsRaw = subagentsByParent.removeValue(forKey: row.conversationID.lowercased()) ?? []
                let latestSubModified = parentSubsRaw.map(\.modifiedAt).max() ?? Date.distantPast
                let anySubRunning = parentSubsRaw.contains {
                    $0.status.contains("RUNNING") || ($0.notFullyIdle && now.timeIntervalSince($0.modifiedAt) < 180)
                }

                let transcriptURL = brainDir
                    .appendingPathComponent(row.conversationID)
                    .appendingPathComponent(".system_generated/logs/transcript.jsonl")
                let transcriptAttrs = try? fm.attributesOfItem(atPath: transcriptURL.path)
                let transcriptByteCount = (transcriptAttrs?[.size] as? NSNumber)?.uint64Value ?? 0
                let transcriptModifiedAt = transcriptAttrs?[.modificationDate] as? Date

                let activityWatermark = max(row.modifiedAt, latestSubModified)
                let baseSnap = baselineWatermarks[key]
                let isAdmitted = admittedIDs.contains(key)
                let isNewAfterLaunch = baseSnap == nil && activityWatermark >= launchDate.addingTimeInterval(-5.0)
                let changedSinceBaseline = baseSnap.map {
                    activityWatermark > $0.activityWatermark.addingTimeInterval(1.0) || transcriptByteCount > $0.transcriptByteCount
                } ?? false

                let shouldReadTranscript = isDBRunning || anySubRunning || isAdmitted || isNewAfterLaunch || changedSinceBaseline
                let metrics: AntigravityTranscriptMetrics? = {
                    guard shouldReadTranscript else { return nil }
                    if let cached = passiveParseCache.cachedTranscript(
                        path: transcriptURL.path,
                        byteCount: transcriptByteCount,
                        modifiedAt: transcriptModifiedAt,
                        isRunningHint: isDBRunning,
                        recentlyModified: false
                    ) {
                        return cached
                    }
                    guard let tailText = readTailText(url: transcriptURL, maxBytes: 512 * 1024) else {
                        return nil
                    }
                    let parsed = MeonAgentActivityParser.parseAntigravityTranscriptTail(
                        jsonlText: tailText,
                        isRunningHint: isDBRunning,
                        recentlyModified: false,
                        transcriptModifiedAt: transcriptModifiedAt
                    )
                    passiveParseCache.storeTranscript(
                        path: transcriptURL.path,
                        byteCount: transcriptByteCount,
                        modifiedAt: transcriptModifiedAt,
                        isRunningHint: isDBRunning,
                        recentlyModified: false,
                        metrics: parsed
                    )
                    return parsed
                }()

                let state: AgentSessionState = {
                    if isDBRunning {
                        return metrics?.inferredState ?? .thinking
                    }
                    return .idle
                }()

                let subWindowAnchor = max(
                    launchDate.addingTimeInterval(-5.0),
                    (metrics?.turnStartedAt ?? row.modifiedAt).addingTimeInterval(-180.0)
                )

                var attachedSubagents: [AgentSubagentItem] = []
                for sub in parentSubsRaw {
                    guard isSafeConversationID(sub.conversationID) else { continue }
                    let subIsRunning = sub.status.contains("RUNNING") || (sub.notFullyIdle && now.timeIntervalSince(sub.modifiedAt) < 180)
                    let belongsToActiveSession = isDBRunning || isAdmitted || changedSinceBaseline || isNewAfterLaunch
                    guard subIsRunning || (belongsToActiveSession && sub.modifiedAt >= subWindowAnchor) else { continue }

                    let subTranscriptURL = brainDir
                        .appendingPathComponent(sub.conversationID)
                        .appendingPathComponent(".system_generated/logs/transcript.jsonl")
                    let subAttrs = try? fm.attributesOfItem(atPath: subTranscriptURL.path)
                    let subByteCount = (subAttrs?[.size] as? NSNumber)?.uint64Value ?? 0
                    let subModifiedAt = (subAttrs?[.modificationDate] as? Date) ?? sub.modifiedAt
                    let subMetrics: AntigravityTranscriptMetrics? = {
                        if let cached = passiveParseCache.cachedTranscript(
                            path: subTranscriptURL.path,
                            byteCount: subByteCount,
                            modifiedAt: subModifiedAt,
                            isRunningHint: subIsRunning,
                            recentlyModified: !subIsRunning
                        ) {
                            return cached
                        }
                        guard let tailText = readTailText(url: subTranscriptURL, maxBytes: 128 * 1024) else {
                            return nil
                        }
                        let parsed = MeonAgentActivityParser.parseAntigravityTranscriptTail(
                            jsonlText: tailText,
                            isRunningHint: subIsRunning,
                            recentlyModified: !subIsRunning,
                            transcriptModifiedAt: subModifiedAt
                        )
                        passiveParseCache.storeTranscript(
                            path: subTranscriptURL.path,
                            byteCount: subByteCount,
                            modifiedAt: subModifiedAt,
                            isRunningHint: subIsRunning,
                            recentlyModified: !subIsRunning,
                            metrics: parsed
                        )
                        return parsed
                    }()
                    let subState: AgentSessionState = {
                        if subIsRunning {
                            return subMetrics?.inferredState ?? .running
                        }
                        return .completed
                    }()
                    let subName: String = {
                        if !sub.agentName.isEmpty { return sub.agentName }
                        if !sub.title.isEmpty { return sub.title }
                        return "子 Agent"
                    }()
                    attachedSubagents.append(AgentSubagentItem(
                        id: "agy-sub:\(sub.conversationID)",
                        parentID: key,
                        provider: .antigravity,
                        name: subName,
                        model: subMetrics?.model,
                        state: subState,
                        detail: subMetrics?.detail,
                        startedAt: subMetrics?.turnStartedAt ?? sub.modifiedAt,
                        updatedAt: sub.modifiedAt
                    ))
                }
                attachedSubagents.sort { lhs, rhs in
                    if lhs.state.isActive != rhs.state.isActive { return lhs.state.isActive }
                    return lhs.updatedAt > rhs.updatedAt
                }
                if attachedSubagents.count > 4 {
                    attachedSubagents = Array(attachedSubagents.prefix(4))
                }

                let title = row.title.isEmpty ? "Antigravity 会话" : row.title
                let detailFallback = (state == .idle && !row.preview.isEmpty) ? row.preview : nil

                let item = AgentSessionItem(
                    id: key,
                    provider: .antigravity,
                    title: title,
                    model: metrics?.model,
                    state: state,
                    updatedAt: activityWatermark,
                    tokensThisTurn: metrics?.totalTokens,
                    detail: metrics?.detail ?? detailFallback,
                    startedAt: metrics?.turnStartedAt ?? row.modifiedAt,
                    outputRateTokPerSec: metrics?.outputRateTokPerSec,
                    totalTokens: metrics?.totalTokens,
                    jumpBundleID: "com.google.antigravity",
                    subagents: attachedSubagents,
                    agentID: .antigravity
                )
                candidates.append(MeonObservedSessionCandidate(
                    item: item,
                    isActivelyRunningNow: isDBRunning || anySubRunning,
                    activityWatermark: activityWatermark,
                    transcriptByteCount: transcriptByteCount
                ))
            }
        }

        // 2. Codex recent sessions
        if config.isAgentEnabled(.codex) {
            let codexIndexURL = home.appendingPathComponent(".codex/session_index.jsonl")
            if let codexAttrs = try? fm.attributesOfItem(atPath: codexIndexURL.path) {
                let codexIndexBytes = (codexAttrs[.size] as? NSNumber)?.uint64Value ?? 0
                let codexModifiedAt = codexAttrs[.modificationDate] as? Date
                let parsedCodexItems: [AgentSessionItem] = {
                    if let cached = passiveParseCache.cachedCodexIndex(
                        byteCount: codexIndexBytes,
                        modifiedAt: codexModifiedAt
                    ) {
                        return cached
                    }
                    guard let text = try? String(contentsOf: codexIndexURL, encoding: .utf8) else {
                        return []
                    }
                    let parsed = MeonAgentActivityParser.parseCodexSessionIndex(jsonlText: text, limit: 16, now: now)
                    passiveParseCache.storeCodexIndex(
                        byteCount: codexIndexBytes,
                        modifiedAt: codexModifiedAt,
                        items: parsed
                    )
                    return parsed
                }()
                for var item in parsedCodexItems {
                    if seenIDs.contains(item.id) { continue }
                    seenIDs.insert(item.id)
                    let isCodexActive = now.timeIntervalSince(item.updatedAt) < 90 && item.updatedAt >= launchDate.addingTimeInterval(-30)
                    if !isCodexActive && item.state.isActive {
                        item.state = .idle
                    } else if isCodexActive && !item.state.isActive {
                        item.state = .running
                    }
                    // Never pass shared codexIndexBytes for unmatched Codex index rows so 1 new session never wakes historical ones
                    candidates.append(MeonObservedSessionCandidate(
                        item: item,
                        isActivelyRunningNow: isCodexActive,
                        activityWatermark: item.updatedAt,
                        transcriptByteCount: 0
                    ))
                }
            }
        }

        return PassiveDiscoveryResult(
            candidates: candidates,
            antigravityReadFailed: antigravityReadFailed
        )
    }

    private struct SQLiteConversationSummary {
        let conversationID: String
        let title: String
        let preview: String
        let status: String
        let notFullyIdle: Bool
        let modifiedAt: Date
    }

    private struct SQLiteSubagentSummary {
        let conversationID: String
        let parentConversationID: String
        let agentName: String
        let title: String
        let status: String
        let notFullyIdle: Bool
        let modifiedAt: Date
    }

    nonisolated private static func openReadOnlySQLite(dbURL: URL) -> OpaquePointer? {
        var db: OpaquePointer?
        let primaryFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        if sqlite3_open_v2(dbURL.path, &db, primaryFlags, nil) == SQLITE_OK, let opened = db {
            sqlite3_busy_timeout(opened, 200)
            return opened
        }
        if let failed = db {
            sqlite3_close(failed)
            db = nil
        }
        // Only fall back to immutable URI when standard read-only open failed
        let fallbackURI = dbURL.absoluteString + "?immutable=1"
        let uriFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        if sqlite3_open_v2(fallbackURI, &db, uriFlags, nil) == SQLITE_OK, let opened = db {
            sqlite3_busy_timeout(opened, 200)
            return opened
        }
        if let db { sqlite3_close(db) }
        return nil
    }

    nonisolated private static func sqliteTableColumns(db: OpaquePointer, table: String) -> Set<String>? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(\(table));", -1, &stmt, nil) == SQLITE_OK,
              let stmt else {
            return nil
        }
        defer { sqlite3_finalize(stmt) }
        var cols = Set<String>()
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW {
                if let namePtr = sqlite3_column_text(stmt, 1) {
                    cols.insert(String(cString: namePtr).lowercased())
                }
            } else if rc == SQLITE_DONE {
                break
            } else {
                return nil
            }
        }
        return cols
    }

    nonisolated private static func readAntigravitySQLiteSubagents(dbURL: URL, limit: Int) -> [SQLiteSubagentSummary]? {
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return [] }
        guard let db = openReadOnlySQLite(dbURL: dbURL) else { return nil }
        defer { sqlite3_close(db) }

        guard let csCols = sqliteTableColumns(db: db, table: "conversation_summaries"), !csCols.isEmpty,
              let cpCols = sqliteTableColumns(db: db, table: "conversation_parents") else {
            return nil
        }

        let cpChildCol = cpCols.contains("child_conversation_id")
            ? "child_conversation_id"
            : (cpCols.contains("conversation_id") ? "conversation_id" : nil)
        let cpParentCol = cpCols.contains("parent_conversation_id")
            ? "parent_conversation_id"
            : (cpCols.contains("parent_id") ? "parent_id" : nil)
        let csMatchCol = csCols.contains("id") && cpChildCol == "child_conversation_id" && !csCols.contains("conversation_id")
            ? "id"
            : "conversation_id"

        let sql: String
        if let cpChildCol, let cpParentCol {
            let joinExpr: String
            if csCols.contains("id") && csCols.contains("conversation_id") {
                joinExpr = "(lower(cp.\(cpChildCol)) = lower(cs.conversation_id) OR lower(cp.\(cpChildCol)) = lower(CAST(cs.id AS TEXT)))"
            } else {
                joinExpr = "lower(cp.\(cpChildCol)) = lower(cs.\(csMatchCol))"
            }
            sql = """
            SELECT cs.conversation_id,
                   coalesce(nullif(trim(cs.parent_conversation_id), ''), trim(CAST(cp.\(cpParentCol) AS TEXT))) AS resolved_parent_id,
                   trim(cs.agent_name),
                   substr(coalesce(nullif(trim(cs.title), ''), cs.preview), 1, 120),
                   cs.status,
                   cs.not_fully_idle,
                   cs.last_modified_time
            FROM conversation_summaries cs
            LEFT JOIN conversation_parents cp ON \(joinExpr)
            WHERE cs.killed = 0
              AND coalesce(nullif(trim(cs.parent_conversation_id), ''), trim(CAST(cp.\(cpParentCol) AS TEXT)), '') != ''
            ORDER BY cs.last_modified_time DESC
            LIMIT \(max(1, min(64, limit)));
            """
        } else {
            sql = """
            SELECT cs.conversation_id,
                   trim(cs.parent_conversation_id) AS resolved_parent_id,
                   trim(cs.agent_name),
                   substr(coalesce(nullif(trim(cs.title), ''), cs.preview), 1, 120),
                   cs.status,
                   cs.not_fully_idle,
                   cs.last_modified_time
            FROM conversation_summaries cs
            WHERE cs.killed = 0
              AND coalesce(trim(cs.parent_conversation_id), '') != ''
            ORDER BY cs.last_modified_time DESC
            LIMIT \(max(1, min(64, limit)));
            """
        }

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
        defer { sqlite3_finalize(stmt) }

        var rows: [SQLiteSubagentSummary] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW {
                let cid = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
                let parentID = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
                guard !cid.isEmpty, !parentID.isEmpty else { continue }
                let agentName = (sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let rawTitle = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
                let title = rawTitle.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                let status = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
                let notIdle = sqlite3_column_int(stmt, 5) != 0
                let modStr = sqlite3_column_text(stmt, 6).map { String(cString: $0) } ?? ""
                let modifiedAt = parseSQLiteTimestamp(modStr) ?? Date.distantPast

                rows.append(SQLiteSubagentSummary(
                    conversationID: cid,
                    parentConversationID: parentID,
                    agentName: agentName,
                    title: title,
                    status: status,
                    notFullyIdle: notIdle,
                    modifiedAt: modifiedAt
                ))
            } else if rc == SQLITE_DONE {
                break
            } else {
                return nil
            }
        }
        return rows
    }

    nonisolated private static func readAntigravitySQLiteSummaries(dbURL: URL, limit: Int) -> [SQLiteConversationSummary]? {
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return [] }
        guard let db = openReadOnlySQLite(dbURL: dbURL) else { return nil }
        defer { sqlite3_close(db) }

        guard let csCols = sqliteTableColumns(db: db, table: "conversation_summaries"), !csCols.isEmpty,
              let cpCols = sqliteTableColumns(db: db, table: "conversation_parents") else {
            return nil
        }

        let cpChildCol = cpCols.contains("child_conversation_id")
            ? "child_conversation_id"
            : (cpCols.contains("conversation_id") ? "conversation_id" : nil)
        let notExistsClause: String = {
            guard let cpChildCol else { return "" }
            if csCols.contains("id") && csCols.contains("conversation_id") {
                return "AND NOT EXISTS (SELECT 1 FROM conversation_parents cp WHERE cp.\(cpChildCol) = cs.id OR lower(cp.\(cpChildCol)) = lower(cs.conversation_id))"
            } else if csCols.contains("id") {
                return "AND NOT EXISTS (SELECT 1 FROM conversation_parents cp WHERE cp.\(cpChildCol) = cs.id)"
            } else {
                return "AND NOT EXISTS (SELECT 1 FROM conversation_parents cp WHERE lower(cp.\(cpChildCol)) = lower(cs.conversation_id))"
            }
        }()

        let sql = """
        SELECT cs.conversation_id,
               substr(coalesce(nullif(trim(cs.title), ''), cs.preview), 1, 200),
               substr(trim(cs.preview), 1, 140),
               cs.status,
               cs.not_fully_idle,
               cs.last_modified_time
        FROM conversation_summaries cs
        WHERE (cs.parent_conversation_id = '' OR cs.parent_conversation_id IS NULL)
          AND cs.killed = 0
          \(notExistsClause)
        ORDER BY cs.last_modified_time DESC
        LIMIT \(max(1, min(32, limit)));
        """

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
        defer { sqlite3_finalize(stmt) }

        var rows: [SQLiteConversationSummary] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW {
                let cid = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
                guard !cid.isEmpty else { continue }
                let rawTitle = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
                let rawPreview = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
                let status = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
                let notIdle = sqlite3_column_int(stmt, 4) != 0
                let modStr = sqlite3_column_text(stmt, 5).map { String(cString: $0) } ?? ""

                let title = rawTitle.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                let preview = rawPreview.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                let modifiedAt = parseSQLiteTimestamp(modStr) ?? Date.distantPast

                rows.append(SQLiteConversationSummary(
                    conversationID: cid,
                    title: title,
                    preview: preview,
                    status: status,
                    notFullyIdle: notIdle,
                    modifiedAt: modifiedAt
                ))
            } else if rc == SQLITE_DONE {
                break
            } else {
                return nil
            }
        }
        return rows
    }

    nonisolated private static func parseSQLiteTimestamp(_ raw: String) -> Date? {
        guard !raw.isEmpty else { return nil }
        return MeonAgentActivityParser.parseISO8601Fast(raw)
    }

    nonisolated static func readTailText(url: URL, maxBytes: UInt64) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let endOffset = try? handle.seekToEnd(), endOffset > 0 else { return nil }
        let start = endOffset > maxBytes ? (endOffset - maxBytes) : 0
        guard (try? handle.seek(toOffset: start)) != nil,
              let data = try? handle.read(upToCount: Int(min(endOffset - start, maxBytes))),
              !data.isEmpty
        else { return nil }

        var slice = data[...]
        if start > 0 {
            if let newlineIdx = slice.firstIndex(of: 0x0A) {
                let nextIdx = slice.index(after: newlineIdx)
                slice = slice[nextIdx...]
            } else {
                while let first = slice.first, (first & 0xC0) == 0x80 {
                    slice = slice.dropFirst()
                }
            }
        }
        return String(decoding: slice, as: UTF8.self)
    }

    // MARK: - Local Unix Domain Socket (~/Library/Application Support/MeonBar/agent-activity.sock)

    private func startUnixSocketServer() {
        if acceptSource != nil || serverFD >= 0 {
            stopUnixSocketServer()
        }
        let sockURL = URL(fileURLWithPath: Self.defaultSocketPath)
        let dir = sockURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        socketPath = sockURL.path
        Darwin.unlink(sockURL.path)

        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(sockURL.path.utf8CString)
        guard pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
            Darwin.close(fd)
            return
        }
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { dst in
                for i in 0..<pathBytes.count { dst[i] = pathBytes[i] }
            }
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, len) }
        }
        guard bindRes == 0, Darwin.listen(fd, 16) == 0 else {
            Darwin.close(fd)
            return
        }

        var boundStat = Darwin.stat()
        if Darwin.fstat(fd, &boundStat) == 0, boundStat.st_ino != 0 {
            serverSocketInode = boundStat.st_ino
        } else if Darwin.lstat(sockURL.path, &boundStat) == 0 {
            serverSocketInode = boundStat.st_ino
        } else {
            serverSocketInode = 0
        }

        _ = Darwin.fcntl(fd, F_SETFL, O_NONBLOCK)
        serverFD = fd
        socketListening = true

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue.global(qos: .utility))
        source.setEventHandler { [weak self] in
            self?.acceptPendingConnections(listenFD: fd)
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }
        source.resume()
        acceptSource = source
    }

    private func stopUnixSocketServer() {
        if let source = acceptSource {
            acceptSource = nil
            serverFD = -1
            source.cancel()
        } else if serverFD >= 0 {
            Darwin.close(serverFD)
            serverFD = -1
        }
        for (_, fd) in pendingClientFDs { Darwin.close(fd) }
        pendingClientFDs.removeAll()

        let pathToUnlink = socketPath
        let expectedInode = serverSocketInode
        serverSocketInode = 0
        if !pathToUnlink.isEmpty, expectedInode != 0 {
            var pathSt = Darwin.stat()
            if Darwin.lstat(pathToUnlink, &pathSt) == 0, pathSt.st_ino == expectedInode {
                Darwin.unlink(pathToUnlink)
            }
        }
        socketListening = false
    }

    nonisolated private func acceptPendingConnections(listenFD: Int32) {
        while true {
            var clientAddr = sockaddr_un()
            var clientLen = socklen_t(MemoryLayout<sockaddr_un>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.accept(listenFD, $0, &clientLen)
                }
            }
            if clientFD < 0 { break }

            // Prevent SIGPIPE on peer hangup
            var one: Int32 = 1
            _ = Darwin.setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

            // Clear inherited O_NONBLOCK from listenFD so bounded read/write use socket timeouts cleanly
            let flags = Darwin.fcntl(clientFD, F_GETFL, 0)
            if flags >= 0 && (flags & O_NONBLOCK) != 0 {
                _ = Darwin.fcntl(clientFD, F_SETFL, flags & ~O_NONBLOCK)
            }

            // Set 2s receive timeout and 1s send timeout
            var rcvTimeout = timeval(tv_sec: 2, tv_usec: 0)
            _ = Darwin.setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &rcvTimeout, socklen_t(MemoryLayout<timeval>.size))
            var sndTimeout = timeval(tv_sec: 1, tv_usec: 0)
            _ = Darwin.setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &sndTimeout, socklen_t(MemoryLayout<timeval>.size))

            DispatchQueue.global(qos: .utility).async { [weak self] in
                self?.handleClient(fd: clientFD)
            }
        }
    }

    nonisolated private func handleClient(fd: Int32) {
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &chunk, chunk.count)
            if n < 0 {
                if errno == EINTR { continue }
                break
            }
            if n == 0 { break }
            buffer.append(contentsOf: chunk[0..<n])
            if buffer.contains(0x0A) || buffer.count > 65536 { break }
        }
        guard let lineData = buffer.split(separator: 0x0A).first.map({ Data($0) }) ?? (buffer.isEmpty ? nil : buffer),
              let event = MeonAgentActivityParser.parseSocketEvent(data: lineData) else {
            Darwin.close(fd)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else {
                Darwin.close(fd)
                return
            }
            self.applySocketEvent(event, clientFD: fd)
        }
    }

    private func applySocketEvent(_ event: MeonAgentActivityParser.SocketEvent, clientFD: Int32) {
        let cfg = layoutStore?.config ?? .default
        guard cfg.isAgentEnabled(id: event.agentID.rawValue) else {
            if event.awaitDecision {
                Self.writePassthroughAndClose(fd: clientFD, requestID: event.requestID)
            } else {
                Darwin.close(clientFD)
            }
            return
        }

        let inlineAllowed = cfg.isInlineApprovalEnabled(id: event.agentID.rawValue)

        if let parentID = event.parentSessionID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !parentID.isEmpty {
            let parentKey = "\(event.provider.rawValue):\(parentID)"
            let evtLower = event.eventName.lowercased()
            let subState: AgentSessionState = {
                if evtLower.contains("stopfailure") || evtLower.contains("error") { return .error }
                if evtLower.contains("stop") || evtLower.contains("sessionend") || evtLower.contains("idle") { return .completed }
                if evtLower.contains("question") { return .waitingQuestion }
                if evtLower.contains("approval") || evtLower.contains("permission") { return .waitingApproval }
                if evtLower.contains("compact") { return .compacting }
                return .running
            }()
            var subs = socketSubagentsByParent[parentKey] ?? [:]
            var sub = subs[event.sessionID] ?? AgentSubagentItem(
                id: event.sessionID,
                parentID: parentKey,
                provider: event.provider,
                name: event.subagentName ?? event.title ?? "子 Agent",
                model: event.model,
                state: subState,
                detail: event.detail,
                startedAt: Date(),
                updatedAt: Date()
            )
            if let name = event.subagentName ?? event.title, !name.isEmpty { sub.name = name }
            if let model = event.model, !model.isEmpty { sub.model = model }
            if let detail = event.detail, !detail.isEmpty { sub.detail = detail }
            sub.state = subState
            sub.updatedAt = Date()
            subs[event.sessionID] = sub
            socketSubagentsByParent[parentKey] = subs
            admissionTracker.admitLive(id: parentKey)
            if event.awaitDecision {
                Self.writePassthroughAndClose(fd: clientFD, requestID: event.requestID)
            } else {
                Darwin.close(clientFD)
            }
            refreshPassiveSessions()
            return
        }

        let key = "\(event.provider.rawValue):\(event.sessionID)"
        var item = socketSessions[key] ?? AgentSessionItem(
            id: key,
            provider: event.provider,
            title: event.title ?? "\(event.agentID.displayName) 会话",
            model: event.model,
            state: .running,
            updatedAt: Date(),
            startedAt: Date(),
            jumpBundleID: event.jumpBundleID,
            agentID: event.agentID
        )
        item.agentID = event.agentID
        if let jumpBundle = event.jumpBundleID, !jumpBundle.isEmpty {
            item.jumpBundleID = jumpBundle
        }
        if let title = event.title, !title.isEmpty { item.title = title }
        if let model = event.model, !model.isEmpty { item.model = model }
        if let tokens = event.tokens {
            item.tokensThisTurn = tokens
            item.totalTokens = tokens
        }
        if let detail = event.detail, !detail.isEmpty { item.detail = detail }
        item.updatedAt = Date()

        let evtLower = event.eventName.lowercased()
        if evtLower.contains("stopfailure") || evtLower.contains("error") {
            clearPendingRequest(on: &item, sendPassthrough: true)
            item.state = .error
            Darwin.close(clientFD)
        } else if evtLower.contains("stop") || evtLower.contains("sessionend") || evtLower.contains("idle") {
            clearPendingRequest(on: &item, sendPassthrough: true)
            item.state = .completed
            Darwin.close(clientFD)
        } else if evtLower.contains("compact") {
            clearPendingRequest(on: &item, sendPassthrough: true)
            item.state = .compacting
            Darwin.close(clientFD)
        } else if evtLower.contains("question") {
            clearPendingRequest(on: &item, sendPassthrough: true)
            let reqID = event.requestID ?? UUID().uuidString
            let holdClient = event.awaitDecision && inlineAllowed
            item.state = .waitingQuestion
            item.pendingRequest = AgentInteractionRequest(
                id: reqID,
                kind: .question,
                summary: event.summary ?? "等待你的回复",
                detail: event.detail,
                toolName: event.toolName,
                options: event.options,
                canInlineRespond: holdClient
            )
            if holdClient {
                pendingClientFDs[reqID] = clientFD
            } else if event.awaitDecision {
                Self.writePassthroughAndClose(fd: clientFD, requestID: reqID)
            } else {
                Darwin.close(clientFD)
            }
        } else if evtLower.contains("approval") || evtLower.contains("permission") {
            clearPendingRequest(on: &item, sendPassthrough: true)
            let reqID = event.requestID ?? UUID().uuidString
            let holdClient = event.awaitDecision && inlineAllowed
            item.state = .waitingApproval
            item.pendingRequest = AgentInteractionRequest(
                id: reqID,
                kind: .approval,
                summary: event.summary ?? "请求执行权限",
                detail: event.detail,
                toolName: event.toolName,
                options: event.options,
                canInlineRespond: holdClient
            )
            if holdClient {
                pendingClientFDs[reqID] = clientFD
            } else if event.awaitDecision {
                Self.writePassthroughAndClose(fd: clientFD, requestID: reqID)
            } else {
                Darwin.close(clientFD)
            }
        } else {
            clearPendingRequest(on: &item, sendPassthrough: true)
            item.state = .running
            Darwin.close(clientFD)
        }

        admissionTracker.admitLive(id: key)
        socketSessions[key] = item
        refreshPassiveSessions()
    }
}
