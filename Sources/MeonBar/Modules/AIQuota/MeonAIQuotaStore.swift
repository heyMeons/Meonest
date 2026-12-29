import AppKit
import Combine
import CryptoKit
import Darwin
import Foundation
import MeonBarModulesCore
import SQLite3

private struct CodexPersistedLiveQuotaCache: Codable, Sendable {
    let accountHash: String
    let planName: String?
    let windows: [AIQuotaWindow]
    let resetCreditsAvailable: Int?
    let observedAt: Date
}

private actor CodexLiveQuotaCoordinator {
    static let shared = CodexLiveQuotaCoordinator()

    private static let refreshInterval: TimeInterval = 180
    private static let authFailureBackoff: TimeInterval = 600

    private var memoryCache: CodexPersistedLiveQuotaCache?
    private var didLoadDiskCache = false
    private var lastAuthFailedAccountHash: String?
    private var lastAuthFailedFileMtime: Date?
    private var lastAuthFailedAt: Date?

    private static var cacheFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("MeonBar", isDirectory: true)
            .appendingPathComponent("codex-live-quota-cache.json")
    }

    private func loadDiskCacheIfNeeded() {
        guard !didLoadDiskCache else { return }
        didLoadDiskCache = true
        let url = Self.cacheFileURL
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(CodexPersistedLiveQuotaCache.self, from: data) else {
            return
        }
        memoryCache = decoded
    }

    private func saveCache(_ entry: CodexPersistedLiveQuotaCache) {
        memoryCache = entry
        let url = Self.cacheFileURL
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(entry) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func resolveQuotaSnapshot(
        home: URL,
        accountEmail: String?,
        allowNetwork: Bool,
        forceRemote: Bool
    ) async -> AIProviderQuotaSnapshot? {
        loadDiskCacheIfNeeded()

        let authURL = home.appendingPathComponent(".codex/auth.json")
        guard let authData = try? Data(contentsOf: authURL),
              let root = try? JSONSerialization.jsonObject(with: authData) as? [String: Any],
              let tokens = root["tokens"] as? [String: Any],
              let accessToken = (tokens["access_token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !accessToken.isEmpty else {
            return nil
        }

        let accountID = (tokens["account_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let identitySeed = "\(accountID ?? "")|\(accountEmail?.lowercased() ?? "")|\(accessToken.suffix(24))"
        let accountHash = SHA256.hash(data: Data(identitySeed.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let authMtime = (try? authURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate

        let now = Date()
        let matchingCache = (memoryCache?.accountHash == accountHash) ? memoryCache : nil

        if !allowNetwork {
            return Self.snapshot(from: matchingCache, accountEmail: accountEmail)
        }

        if !forceRemote,
           let cached = matchingCache,
           now.timeIntervalSince(cached.observedAt) < Self.refreshInterval {
            return Self.snapshot(from: cached, accountEmail: accountEmail)
        }

        if !forceRemote,
           lastAuthFailedAccountHash == accountHash,
           lastAuthFailedFileMtime == authMtime,
           let failedAt = lastAuthFailedAt,
           now.timeIntervalSince(failedAt) < Self.authFailureBackoff {
            return Self.snapshot(from: matchingCache, accountEmail: accountEmail)
        }

        var req = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
        req.httpMethod = "GET"
        req.timeoutInterval = 6
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        if let accountID, !accountID.isEmpty {
            req.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
        }
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("codex-cli", forHTTPHeaderField: "User-Agent")

        let fetched = await Self.performEphemeralRequest(req, home: home)
        switch fetched {
        case let .success(data, statusCode):
            if statusCode == 401 || statusCode == 403 {
                lastAuthFailedAccountHash = accountHash
                lastAuthFailedFileMtime = authMtime
                lastAuthFailedAt = now
                return Self.snapshot(from: matchingCache, accountEmail: accountEmail)
            }
            guard (200..<300).contains(statusCode),
                  let parsed = MeonAIQuotaParser.parseCodexWhamUsageResponse(
                      data: data,
                      accountLabel: accountEmail,
                      now: now
                  ),
                  !parsed.windows.isEmpty else {
                return Self.snapshot(from: matchingCache, accountEmail: accountEmail)
            }
            lastAuthFailedAccountHash = nil
            lastAuthFailedAt = nil
            let entry = CodexPersistedLiveQuotaCache(
                accountHash: accountHash,
                planName: parsed.planName,
                windows: parsed.windows,
                resetCreditsAvailable: parsed.resetCreditsAvailable,
                observedAt: now
            )
            saveCache(entry)
            return parsed

        case .transportFailure:
            return Self.snapshot(from: matchingCache, accountEmail: accountEmail)
        }
    }

    private enum FetchOutcome {
        case success(Data, Int)
        case transportFailure
    }

    private static func performEphemeralRequest(_ request: URLRequest, home: URL) async -> FetchOutcome {
        let baseConfig = URLSessionConfiguration.ephemeral
        baseConfig.timeoutIntervalForRequest = 6
        baseConfig.timeoutIntervalForResource = 8
        baseConfig.httpShouldSetCookies = false

        let session = URLSession(configuration: baseConfig)
        defer { session.finishTasksAndInvalidate() }
        if let (data, resp) = try? await session.data(for: request),
           let http = resp as? HTTPURLResponse {
            return .success(data, http.statusCode)
        }

        // Fallback to HTTP_PROXY / HTTPS_PROXY declared in `~/.codex/config.toml` if direct/system proxy failed
        if let proxy = readCodexConfiguredHTTPProxy(home: home) {
            let proxyConfig = URLSessionConfiguration.ephemeral
            proxyConfig.timeoutIntervalForRequest = 6
            proxyConfig.timeoutIntervalForResource = 8
            proxyConfig.httpShouldSetCookies = false
            proxyConfig.connectionProxyDictionary = [
                "HTTPEnable": 1,
                "HTTPProxy": proxy.host,
                "HTTPPort": proxy.port,
                "HTTPSEnable": 1,
                "HTTPSProxy": proxy.host,
                "HTTPSPort": proxy.port,
            ]
            let proxySession = URLSession(configuration: proxyConfig)
            defer { proxySession.finishTasksAndInvalidate() }
            if let (data, resp) = try? await proxySession.data(for: request),
               let http = resp as? HTTPURLResponse {
                return .success(data, http.statusCode)
            }
        }

        return .transportFailure
    }

    private static func readCodexConfiguredHTTPProxy(home: URL) -> (host: String, port: Int)? {
        let cfgURL = home.appendingPathComponent(".codex/config.toml")
        guard let text = try? String(contentsOf: cfgURL, encoding: .utf8) else { return nil }
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#") else { continue }
            let lowered = line.lowercased()
            guard lowered.hasPrefix("https_proxy") || lowered.hasPrefix("http_proxy"),
                  let eqIdx = line.firstIndex(of: "=") else { continue }
            var val = line[line.index(after: eqIdx)...].trimmingCharacters(in: .whitespaces)
            if val.hasPrefix("\""), val.hasSuffix("\""), val.count >= 2 {
                val.removeFirst()
                val.removeLast()
            }
            if let comps = URLComponents(string: val),
               let host = comps.host, !host.isEmpty,
               let port = comps.port, port > 0 {
                return (host, port)
            }
        }
        return nil
    }

    private static func snapshot(
        from cached: CodexPersistedLiveQuotaCache?,
        accountEmail: String?
    ) -> AIProviderQuotaSnapshot? {
        guard let cached, !cached.windows.isEmpty else { return nil }
        return AIProviderQuotaSnapshot(
            provider: .codex,
            accountLabel: accountEmail,
            planName: cached.planName,
            windows: cached.windows,
            usageSummary: .empty,
            resetCreditsAvailable: cached.resetCreditsAvailable,
            observedAt: cached.observedAt,
            statusText: "已同步 Codex 实时限额",
            isAvailable: true
        )
    }
}

@MainActor
final class MeonAIQuotaStore: ObservableObject {
    @Published private(set) var snapshots: [AIProviderQuotaSnapshot] = []
    @Published private(set) var runningProviders: Set<AIProviderKind> = []
    @Published var primaryProvider: AIProviderKind {
        didSet { defaults.set(primaryProvider.rawValue, forKey: "meonbar.aiQuota.primaryProvider") }
    }
    @Published private(set) var lastUpdatedAt: Date?
    @Published private(set) var isRefreshing = false
    @Published private(set) var noticeMessage: String?

    private struct LiveProviderTokenFloor: Equatable {
        var todayTokens: Int64 = 0
        var thirtyDayTokens: Int64 = 0
        var count30d: Int = 0
        var latestObservedAt: Date?
    }

    private let defaults: UserDefaults
    private weak var layoutStore: MeonBarLayoutStore?
    private var timer: Timer?
    private var runningProvidersDebounceTask: Task<Void, Never>?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var liveTokenFloors: [AIProviderKind: LiveProviderTokenFloor] = [:]
    private var pendingForcedRefresh = false
    private var isShowcaseMode = false

    init(defaults: UserDefaults = .standard, layoutStore: MeonBarLayoutStore? = nil) {
        self.defaults = defaults
        self.layoutStore = layoutStore
        let saved = defaults.string(forKey: "meonbar.aiQuota.primaryProvider")
            .flatMap(AIProviderKind.init(rawValue:)) ?? .antigravity
        self.primaryProvider = saved
    }

    private var enabledProviderSet: Set<AIProviderKind>? {
        guard let cfg = layoutStore?.config else { return nil }
        return Set(AIProviderKind.allCases.filter { cfg.isAgentEnabled(provider: $0) })
    }

    private var mergedSnapshots: [AIProviderQuotaSnapshot] {
        guard !liveTokenFloors.isEmpty, !isShowcaseMode else { return snapshots }
        let todayKey = Self.makeDayKeyFormatter(calendar: .current).string(from: Calendar.current.startOfDay(for: Date()))
        return snapshots.map { snap in
            guard !snap.isSecondaryAccount,
                  let floor = liveTokenFloors[snap.provider],
                  (floor.todayTokens > snap.usageSummary.todayTokens || floor.thirtyDayTokens > snap.usageSummary.thirtyDayTokens) else {
                return snap
            }
            let nextToday = max(snap.usageSummary.todayTokens, floor.todayTokens)
            let nextThirty = max(snap.usageSummary.thirtyDayTokens, max(nextToday, floor.thirtyDayTokens))
            let nextCount = max(snap.usageSummary.requestCount30d, floor.count30d)
            var nextHistory = snap.usageSummary.dailyHistory
            if nextToday > 0 {
                if let idx = nextHistory.lastIndex(where: { $0.dayKey == todayKey }) {
                    if nextToday > nextHistory[idx].tokens {
                        nextHistory[idx] = AIDailyTokenBucket(dayKey: todayKey, tokens: nextToday)
                    }
                } else if nextHistory.isEmpty {
                    nextHistory = [AIDailyTokenBucket(dayKey: todayKey, tokens: nextToday)]
                }
            }
            let nextUsage = AIUsageSummary(
                todayTokens: nextToday,
                thirtyDayTokens: nextThirty,
                estimatedCostUSD30d: snap.usageSummary.estimatedCostUSD30d,
                requestCount30d: nextCount,
                dailyHistory: nextHistory
            )
            let nextStatus: String = {
                if !snap.windows.isEmpty { return snap.statusText }
                if nextToday > 0 { return "今日 \(MeonAIQuotaParser.formatTokens(nextToday)) tok" }
                if nextThirty > 0 { return "30 天 \(MeonAIQuotaParser.formatTokens(nextThirty)) tok" }
                return snap.isAvailable ? snap.statusText : "本地用量监测"
            }()
            let dupPart: Int? = {
                guard let hashIdx = snap.id.lastIndex(of: "#") else { return nil }
                return Int(snap.id[snap.id.index(after: hashIdx)...])
            }()
            return AIProviderQuotaSnapshot(
                provider: snap.provider,
                accountLabel: snap.accountLabel,
                planName: snap.planName,
                windows: snap.windows,
                usageSummary: nextUsage,
                resetCreditsAvailable: snap.resetCreditsAvailable,
                observedAt: [snap.observedAt, floor.latestObservedAt].compactMap { $0 }.max(),
                statusText: nextStatus,
                isAvailable: true,
                duplicateIndex: dupPart,
                isSecondaryAccount: snap.isSecondaryAccount
            )
        }
    }

    private var enabledSnapshots: [AIProviderQuotaSnapshot] {
        let source = mergedSnapshots
        guard let allowed = enabledProviderSet else { return source }
        return source.filter { allowed.contains($0.provider) }
    }

    /// Deduplicates workspace-shared usage summaries by provider so multi-account providers never multiply global totals.
    private var deduplicatedUsageSnapshots: [AIProviderQuotaSnapshot] {
        var seenProviders = Set<AIProviderKind>()
        var result: [AIProviderQuotaSnapshot] = []
        let candidates = enabledSnapshots.sorted { lhs, rhs in
            if lhs.isSecondaryAccount != rhs.isSecondaryAccount {
                return !lhs.isSecondaryAccount
            }
            return lhs.id < rhs.id
        }
        for snap in candidates where seenProviders.insert(snap.provider).inserted {
            result.append(snap)
        }
        return result
    }

    var visibleSnapshots: [AIProviderQuotaSnapshot] {
        MeonAIQuotaFilter.visibleConnectedSnapshots(
            all: mergedSnapshots,
            runningProviders: runningProviders,
            primaryProvider: primaryProvider,
            enabledProviders: enabledProviderSet
        )
    }

    var primarySnapshot: AIProviderQuotaSnapshot? {
        let active = enabledSnapshots
        return visibleSnapshots.first
            ?? active.first(where: { $0.provider == primaryProvider && $0.isAvailable })
            ?? active.first(where: { $0.isAvailable })
            ?? active.first
    }

    var aggregateTodayTokens: Int64 {
        deduplicatedUsageSnapshots.reduce(0) { $0 + $1.usageSummary.todayTokens }
    }

    var aggregateThirtyDayTokens: Int64 {
        deduplicatedUsageSnapshots.reduce(0) { $0 + $1.usageSummary.thirtyDayTokens }
    }

    var aggregateEstimatedCostUSD: Double {
        deduplicatedUsageSnapshots.reduce(0) { acc, snap in
            let cost = snap.usageSummary.estimatedCostUSD30d
            return acc + (cost.isFinite ? cost : 0)
        }
    }

    var aggregateDailyHistory: [AIDailyTokenBucket] {
        var totalsByDay: [String: Int64] = [:]
        var orderedKeys: [String] = []
        for snap in deduplicatedUsageSnapshots {
            for bucket in snap.usageSummary.dailyHistory {
                if totalsByDay[bucket.dayKey] == nil {
                    orderedKeys.append(bucket.dayKey)
                }
                totalsByDay[bucket.dayKey, default: 0] += bucket.tokens
            }
        }
        if orderedKeys.isEmpty {
            return []
        }
        return orderedKeys.sorted().map { AIDailyTokenBucket(dayKey: $0, tokens: totalsByDay[$0] ?? 0) }
    }

    func handleLayoutConfigChanged() {
        objectWillChange.send()
    }

    func makeWatchQuotaPayload(
        sessions: [AgentSessionItem],
        hostName: String = Host.current().localizedName ?? "Mac",
        now: Date = Date()
    ) -> MeonWatchQuotaPayload {
        MeonWatchQuotaPayload.build(
            visibleSnapshots: visibleSnapshots,
            allEnabledSnapshots: enabledSnapshots,
            primaryProvider: primaryProvider,
            runningProviders: runningProviders,
            aggregateTodayTokens: aggregateTodayTokens,
            aggregateThirtyDayTokens: aggregateThirtyDayTokens,
            aggregateCostUSD30d: aggregateEstimatedCostUSD,
            sessions: sessions,
            hostName: hostName,
            now: now
        )
    }

    func updateLiveSessionUsage(from sessions: [AgentSessionItem], now: Date = Date()) {
        guard !isShowcaseMode else { return }
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86_400)

        var nextFloors: [AIProviderKind: LiveProviderTokenFloor] = [:]
        for item in sessions {
            let tok = max(item.totalTokens ?? 0, item.tokensThisTurn ?? 0)
            guard tok > 0, item.updatedAt >= thirtyDaysAgo else { continue }
            var cur = nextFloors[item.provider] ?? LiveProviderTokenFloor()
            cur.thirtyDayTokens += tok
            cur.count30d += 1
            if item.updatedAt >= startOfToday {
                cur.todayTokens += tok
            }
            if cur.latestObservedAt == nil || item.updatedAt > cur.latestObservedAt! {
                cur.latestObservedAt = item.updatedAt
            }
            nextFloors[item.provider] = cur
        }
        if nextFloors != liveTokenFloors {
            liveTokenFloors = nextFloors
            objectWillChange.send()
        }
    }

    func start(layoutStore: MeonBarLayoutStore? = nil) {
        if let layoutStore {
            self.layoutStore = layoutStore
        }
        installWorkspaceObservers()
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        runningProvidersDebounceTask?.cancel()
        runningProvidersDebounceTask = nil
        removeWorkspaceObservers()
    }

    func refresh(forceRemote: Bool = false) {
        guard !isShowcaseMode else { return }
        if isRefreshing {
            if forceRemote {
                pendingForcedRefresh = true
            }
            return
        }
        isRefreshing = true
        let runningApps = NSWorkspace.shared.runningApplications
        let bundleIDs = runningApps.compactMap { $0.bundleIdentifier?.lowercased() }
        let appNames = runningApps.compactMap { $0.localizedName?.lowercased() }
        let allowNetwork = !CommandLine.arguments.contains("--render-snapshots")

        Task.detached(priority: .utility) {
            let loaded = await Self.collectAllProvidersReadOnly(
                allowNetwork: allowNetwork,
                forceRemote: forceRemote
            )
            let detected = Self.detectRunningProviders(runningAppBundleIDs: bundleIDs, runningAppNames: appNames)
            await MainActor.run { [weak self] in
                guard let self, !self.isShowcaseMode else { return }
                self.snapshots = loaded
                self.runningProviders = detected
                self.lastUpdatedAt = Date()
                self.isRefreshing = false
                if self.pendingForcedRefresh {
                    self.pendingForcedRefresh = false
                    self.refresh(forceRemote: true)
                }
            }
        }
    }

    func seedPreviewMultiRunningProviders() {
        isShowcaseMode = true
        let now = Date()
        let reset5h = now.addingTimeInterval(3600 + 41 * 60)
        let resetWeek = now.addingTimeInterval(3 * 86400 + 23 * 3600)
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let dayFmt = Self.makeDayKeyFormatter(calendar: cal)
        let sampleHistory: [AIDailyTokenBucket] = stride(from: 97, through: 0, by: -1).compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: startOfToday) else { return nil }
            let wave = (offset % 7 == 5) ? Int64(0) : Int64(((offset * 37 + 19) % 11) * 140_000)
            let tokens = offset == 0 ? Int64(320_000) : (offset < 34 ? wave : (offset % 4 == 0 ? wave / 2 : 0))
            return AIDailyTokenBucket(dayKey: dayFmt.string(from: day), tokens: tokens)
        }
        let resetAgyWeek = now.addingTimeInterval(1 * 86_400 + 22 * 3_600)
        snapshots = [
            AIProviderQuotaSnapshot(
                provider: .antigravity,
                accountLabel: "alice@example.com",
                windows: [
                    AIQuotaWindow(id: "agy-gw", label: "Gemini 周限", windowKind: "weekly", remainingPercent: 51, resetAt: resetAgyWeek, groupKey: "gemini", groupTitle: "Gemini"),
                    AIQuotaWindow(id: "agy-g5", label: "Gemini 5h", windowKind: "5h", remainingPercent: 81, resetAt: reset5h, groupKey: "gemini", groupTitle: "Gemini"),
                    AIQuotaWindow(id: "agy-cw", label: "Claude/GPT 周限", windowKind: "weekly", remainingPercent: 100, resetAt: nil, groupKey: "claude", groupTitle: "Claude/GPT"),
                    AIQuotaWindow(id: "agy-c5", label: "Claude/GPT 5h", windowKind: "5h", remainingPercent: 100, resetAt: nil, groupKey: "claude", groupTitle: "Claude/GPT"),
                ],
                usageSummary: AIUsageSummary(
                    todayTokens: 320_000,
                    thirtyDayTokens: 18_400_000,
                    estimatedCostUSD30d: 12.6,
                    requestCount30d: 42,
                    dailyHistory: sampleHistory
                ),
                observedAt: now,
                statusText: "已读取本地快照",
                isAvailable: true
            ),
            AIProviderQuotaSnapshot(
                provider: .claude,
                accountLabel: nil,
                windows: [],
                usageSummary: AIUsageSummary(todayTokens: 145_000, thirtyDayTokens: 3_200_000, estimatedCostUSD30d: 0, requestCount30d: 12),
                observedAt: now,
                statusText: "今日 145.0K tok",
                isAvailable: true
            ),
            AIProviderQuotaSnapshot(
                provider: .codex,
                accountLabel: "alice@example.com",
                planName: "Plus",
                windows: [
                    AIQuotaWindow(id: "cdx-w", label: "Codex 周限", windowKind: "weekly", remainingPercent: 88, resetAt: resetWeek),
                    AIQuotaWindow(id: "cdx-5h", label: "Codex 5h", windowKind: "5h", remainingPercent: 100, resetAt: nil),
                ],
                usageSummary: AIUsageSummary(todayTokens: 332_315, thirtyDayTokens: 18_200_000, estimatedCostUSD30d: 0, requestCount30d: 8),
                observedAt: now,
                statusText: "已同步 Codex 实时限额",
                isAvailable: true
            ),
            AIProviderQuotaSnapshot(
                provider: .dsh,
                accountLabel: nil,
                windows: [],
                usageSummary: AIUsageSummary(todayTokens: 0, thirtyDayTokens: 11_700_000, estimatedCostUSD30d: 0, requestCount30d: 20),
                observedAt: now,
                statusText: "30 天 11.7M tok",
                isAvailable: true
            ),
        ]
        runningProviders = [.antigravity]
        lastUpdatedAt = now
    }

    private func installWorkspaceObservers() {
        removeWorkspaceObservers()
        let nc = NSWorkspace.shared.notificationCenter
        let launch = nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.scheduleDebouncedRunningProvidersRefresh() }
        }
        let terminate = nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.scheduleDebouncedRunningProvidersRefresh() }
        }
        workspaceObservers = [launch, terminate]
    }

    private func removeWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        for token in workspaceObservers { nc.removeObserver(token) }
        workspaceObservers.removeAll()
    }

    private func scheduleDebouncedRunningProvidersRefresh() {
        guard !isShowcaseMode else { return }
        runningProvidersDebounceTask?.cancel()
        runningProvidersDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.refreshRunningProvidersOnly()
        }
    }

    private func refreshRunningProvidersOnly() {
        guard !isShowcaseMode else { return }
        let runningApps = NSWorkspace.shared.runningApplications
        let bundleIDs = runningApps.compactMap { $0.bundleIdentifier?.lowercased() }
        let appNames = runningApps.compactMap { $0.localizedName?.lowercased() }
        Task.detached(priority: .utility) {
            let detected = Self.detectRunningProviders(runningAppBundleIDs: bundleIDs, runningAppNames: appNames)
            await MainActor.run { [weak self] in
                guard let self, !self.isShowcaseMode else { return }
                if self.runningProviders != detected {
                    self.runningProviders = detected
                }
            }
        }
    }

    nonisolated static func isAgentInstalledLocally(
        _ agent: MeonAgentID,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let fm = FileManager.default
        let homePath = home.path
        let binDirs = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(homePath)/.local/bin",
            "\(homePath)/.npm-global/bin",
            "\(homePath)/.bun/bin",
            "\(homePath)/.cargo/bin",
        ]

        for bid in agent.detectAppBundleIDs {
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) != nil {
                return true
            }
        }
        for bin in agent.detectCLIBinaries {
            if binDirs.contains(where: { fm.isExecutableFile(atPath: "\($0)/\(bin)") }) {
                return true
            }
        }
        if agent == .geminiCLI {
            // `~/.gemini` is shared with Antigravity (`~/.gemini/antigravity`), so check Gemini CLI's own files.
            let geminiMarkers = [
                ".gemini/settings.json",
                ".gemini/oauth_creds.json",
                ".gemini/google_accounts.json",
                ".gemini/tmp",
            ]
            return geminiMarkers.contains { fm.fileExists(atPath: home.appendingPathComponent($0).path) }
        }
        let expanded = NSString(string: agent.configPathDisplay).expandingTildeInPath
        return fm.fileExists(atPath: expanded)
    }

    nonisolated private static func matchProvider(executableBase base: String) -> AIProviderKind? {
        switch base {
        case "antigravity", "agy": return .antigravity
        case "codex": return .codex
        case "claude", "claude-code": return .claude
        case "cursor", "cursor-agent": return .cursor
        case "gemini": return .geminiCLI
        case "opencode": return .openCode
        case "dsh": return .dsh
        case "kimi": return .kimiCode
        case "copilot": return .copilotCLI
        case "devin": return .devinCLI
        case "grok": return .grokBuild
        case "qoder": return .qoder
        case "orca": return .orca
        case "pi": return .pi
        case "t3code": return .t3Code
        case "workbuddy": return .workBuddy
        case "zcode": return .zCode
        default: return nil
        }
    }

    nonisolated private static func inspectInterpreterArgsProvider(pid: pid_t) -> AIProviderKind? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var buf = [UInt8](repeating: 0, count: 8192)
        var size = buf.count
        let rc = Darwin.sysctl(&mib, 3, &buf, &size, nil, 0)
        guard rc == 0 || (errno == ENOMEM && size > MemoryLayout<Int32>.size),
              size > MemoryLayout<Int32>.size else {
            return nil
        }
        let validLen = min(size, buf.count)
        var argc: Int32 = 0
        _ = withUnsafeMutableBytes(of: &argc) { dst in
            buf.withUnsafeBytes { src in
                memcpy(dst.baseAddress!, src.baseAddress!, MemoryLayout<Int32>.size)
            }
        }
        guard argc > 0 else { return nil }

        var idx = MemoryLayout<Int32>.size
        // Skip saved exec_path and padding NULs
        while idx < validLen && buf[idx] != 0 { idx += 1 }
        while idx < validLen && buf[idx] == 0 { idx += 1 }

        let maxArgsToInspect = min(Int(argc), 6)
        for _ in 0..<maxArgsToInspect {
            guard idx < validLen else { break }
            let start = idx
            while idx < validLen && buf[idx] != 0 { idx += 1 }
            if idx > start {
                let arg = String(decoding: buf[start..<idx], as: UTF8.self)
                let base = URL(fileURLWithPath: arg).lastPathComponent.lowercased()
                if let matched = matchProvider(executableBase: base) {
                    return matched
                }
            }
            while idx < validLen && buf[idx] == 0 { idx += 1 }
        }
        return nil
    }

    nonisolated private static func detectRunningProviders(
        runningAppBundleIDs: [String],
        runningAppNames: [String]
    ) -> Set<AIProviderKind> {
        var found = Set<AIProviderKind>()
        for agent in MeonAgentID.allCases {
            guard let provider = agent.quotaProvider else { continue }
            for targetBID in agent.detectAppBundleIDs {
                let lowered = targetBID.lowercased()
                if runningAppBundleIDs.contains(where: { $0 == lowered || $0.hasPrefix(lowered + ".") }) {
                    found.insert(provider)
                }
            }
        }
        for bid in runningAppBundleIDs {
            if bid.contains("antigravity") { found.insert(.antigravity) }
            if bid.contains("openai.codex") || bid.hasSuffix(".codex") { found.insert(.codex) }
            if bid.contains("claudefordesktop") || bid.contains("anthropic.claude") { found.insert(.claude) }
            if bid.contains("opencode") { found.insert(.openCode) }
            if bid.contains("deepseek.dsh") || bid.contains("deepseek.harness") { found.insert(.dsh) }
        }
        for name in runningAppNames {
            if name == "antigravity" { found.insert(.antigravity) }
            if name == "codex" { found.insert(.codex) }
            if name == "claude" || name == "claude code" { found.insert(.claude) }
            if name == "cursor" { found.insert(.cursor) }
            if name == "opencode" { found.insert(.openCode) }
            if name == "dsh" || name == "deepseek harness" { found.insert(.dsh) }
            if name == "devin" { found.insert(.devinDesktop) }
            if name == "qoder" { found.insert(.qoder) }
            if name == "orca" { found.insert(.orca) }
            if name == "t3 code" { found.insert(.t3Code) }
            if name == "workbuddy" { found.insert(.workBuddy) }
        }

        // Zero-subprocess native sysctl scan of current user's processes (including node/python CLI wrappers)
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: Darwin.getuid())]
        var neededSize = 0
        guard Darwin.sysctl(&mib, 4, nil, &neededSize, nil, 0) == 0, neededSize > 0 else {
            return found
        }
        let allocCount = (neededSize + neededSize / 4) / MemoryLayout<kinfo_proc>.stride + 8
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: allocCount)
        var actualSize = allocCount * MemoryLayout<kinfo_proc>.stride
        guard Darwin.sysctl(&mib, 4, &procs, &actualSize, nil, 0) == 0 else {
            return found
        }
        let procCount = actualSize / MemoryLayout<kinfo_proc>.stride
        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)

        for i in 0..<procCount {
            let pid = procs[i].kp_proc.p_pid
            guard pid > 0 else { continue }

            var base = ""
            let pathLen = Darwin.proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
            if pathLen > 0 {
                let fullPath = String(cString: pathBuf)
                base = URL(fileURLWithPath: fullPath).lastPathComponent.lowercased()
            } else {
                var commTuple = procs[i].kp_proc.p_comm
                base = withUnsafePointer(to: &commTuple) { ptr in
                    ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) {
                        String(cString: $0).lowercased()
                    }
                }
            }
            guard !base.isEmpty else { continue }

            if let direct = matchProvider(executableBase: base) {
                found.insert(direct)
                continue
            }

            if base == "node" || base == "bun" || base == "deno" || base == "python" || base.hasPrefix("python3") {
                if let wrapped = inspectInterpreterArgsProvider(pid: pid) {
                    found.insert(wrapped)
                }
            }
        }
        return found
    }

    func copyResetCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("/limit-reset", forType: .string)
        noticeMessage = "已复制 /limit-reset"
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if self?.noticeMessage?.contains("/limit-reset") == true {
                self?.noticeMessage = nil
            }
        }
    }

    nonisolated private static func collectAllProvidersReadOnly(
        allowNetwork: Bool,
        forceRemote: Bool
    ) async -> [AIProviderQuotaSnapshot] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let now = Date()
        var list: [AIProviderQuotaSnapshot] = []

        list.append(contentsOf: readAntigravity(home: home).map { $0.normalizedForCurrentTime(now: now) })
        let codexSnap = await readCodex(home: home, allowNetwork: allowNetwork, forceRemote: forceRemote)
        list.append(codexSnap.normalizedForCurrentTime(now: now))
        list.append(readClaude(home: home))
        list.append(readOpenCode(home: home))
        list.append(readDSH(home: home))
        list.append(readGeminiCLI(home: home))

        let specializedAgents: Set<MeonAgentID> = [
            .antigravity, .codex, .claudeCode, .openCode, .dsh, .geminiCLI,
        ]
        for agent in MeonAgentID.allCases where !specializedAgents.contains(agent) {
            list.append(readGenericAgent(agent, home: home))
        }
        return list
    }

    nonisolated private static func readAntigravity(home: URL) -> [AIProviderQuotaSnapshot] {
        let agyDir = home.appendingPathComponent(".gemini/antigravity/plugin_data/agy-powertools")
        let quotaURL = agyDir.appendingPathComponent("quota-snapshots.json")
        let timelineURL = agyDir.appendingPathComponent("account-timeline.json")
        let usageURL = agyDir.appendingPathComponent("usage-history-cache.json")

        let usage: AIUsageSummary
        if let usageData = try? Data(contentsOf: usageURL) {
            usage = MeonAIQuotaParser.parseAntigravityUsageHistory(data: usageData)
        } else {
            usage = .empty
        }

        let qData = try? Data(contentsOf: quotaURL)
        let tlData = try? Data(contentsOf: timelineURL)
        if let activeSnap = MeonAIQuotaParser.resolveActiveAntigravitySnapshot(
            snapshotsData: qData,
            timelineData: tlData,
            usageSummary: usage
        ) {
            return [activeSnap]
        }

        let installed = isAgentInstalledLocally(.antigravity, home: home)
        let status: String = {
            if !installed { return "未安装" }
            if usage.todayTokens > 0 { return "今日 \(MeonAIQuotaParser.formatTokens(usage.todayTokens)) tok" }
            if usage.thirtyDayTokens > 0 { return "30 天 \(MeonAIQuotaParser.formatTokens(usage.thirtyDayTokens)) tok" }
            return "本地用量监测"
        }()

        return [AIProviderQuotaSnapshot(
            provider: .antigravity,
            usageSummary: usage,
            statusText: status,
            isAvailable: installed || usage.requestCount30d > 0
        )]
    }

    nonisolated private static func readCodex(
        home: URL,
        allowNetwork: Bool,
        forceRemote: Bool
    ) async -> AIProviderQuotaSnapshot {
        let email = extractCodexAccountEmail(home: home)
        let whamSnap = await CodexLiveQuotaCoordinator.shared.resolveQuotaSnapshot(
            home: home,
            accountEmail: email,
            allowNetwork: allowNetwork,
            forceRemote: forceRemote
        )
        let cacheURL = home
            .appendingPathComponent("Library/Application Support/QuotaView/codex-usage-cache.json")
        let cacheSnap: AIProviderQuotaSnapshot? = {
            guard let data = try? Data(contentsOf: cacheURL) else { return nil }
            return MeonAIQuotaParser.parseQuotaViewCodexUsageCache(data: data, accountLabel: email)
        }()

        // Scan any uncompressed rollout JSONL as a live override when newer than QuotaView cache
        let jsonlSnap = scanNewestCodexRolloutJSONL(sessionsDir: home.appendingPathComponent(".codex/sessions"))

        let sqliteUsage = readCodexSQLiteUsage(home: home)

        // Authoritative priority: official `wham/usage` for the active account -> newer live rollout JSONL -> QuotaView disk cache fallback
        let preferredQuotaSource: AIProviderQuotaSnapshot? = {
            if let w = whamSnap, !w.windows.isEmpty {
                if let j = jsonlSnap, !j.windows.isEmpty,
                   (j.observedAt ?? .distantPast) > (w.observedAt ?? .distantPast) {
                    return j
                }
                return w
            }
            switch (cacheSnap, jsonlSnap) {
            case let (c?, j?):
                if !j.windows.isEmpty, (j.observedAt ?? .distantPast) > (c.observedAt ?? .distantPast) {
                    return j
                }
                return !c.windows.isEmpty ? c : j
            case let (c?, nil):
                return c
            case let (nil, j?):
                return j
            case (nil, nil):
                return nil
            }
        }()

        let windows = preferredQuotaSource?.windows ?? []
        let planName = preferredQuotaSource?.planName ?? whamSnap?.planName ?? cacheSnap?.planName ?? jsonlSnap?.planName
        let credits = whamSnap?.resetCreditsAvailable ?? jsonlSnap?.resetCreditsAvailable ?? cacheSnap?.resetCreditsAvailable
        let observedAt = [whamSnap?.observedAt, cacheSnap?.observedAt, jsonlSnap?.observedAt].compactMap { $0 }.max()

        // Merge 98-day history & totals (cache + sqlite + live rollout)
        var dailyByKey: [String: Int64] = [:]
        for bucket in (cacheSnap?.usageSummary.dailyHistory ?? []) {
            dailyByKey[bucket.dayKey] = max(dailyByKey[bucket.dayKey] ?? 0, bucket.tokens)
        }
        for (k, v) in sqliteUsage.dailyTotals {
            dailyByKey[k] = max(dailyByKey[k] ?? 0, v)
        }

        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let formatter = Self.makeDayKeyFormatter(calendar: cal)
        var mergedHistory: [AIDailyTokenBucket] = []
        mergedHistory.reserveCapacity(98)
        for offset in stride(from: 97, through: 0, by: -1) {
            if let day = cal.date(byAdding: .day, value: -offset, to: startOfToday) {
                let key = formatter.string(from: day)
                mergedHistory.append(AIDailyTokenBucket(dayKey: key, tokens: dailyByKey[key] ?? 0))
            }
        }

        let todayTokens = max(
            cacheSnap?.usageSummary.todayTokens ?? 0,
            max(sqliteUsage.today, jsonlSnap?.usageSummary.todayTokens ?? 0)
        )
        let thirtyDayTokens = max(
            cacheSnap?.usageSummary.thirtyDayTokens ?? 0,
            max(sqliteUsage.thirtyDay, jsonlSnap?.usageSummary.thirtyDayTokens ?? 0)
        )
        let requestCount30d = max(
            cacheSnap?.usageSummary.requestCount30d ?? 0,
            sqliteUsage.count30d
        )

        let installed = isAgentInstalledLocally(.codex, home: home)
        let hasData = !windows.isEmpty || thirtyDayTokens > 0 || todayTokens > 0

        if hasData {
            let status: String = {
                if !windows.isEmpty { return "已同步 Codex 限额" }
                if todayTokens > 0 { return "今日 \(MeonAIQuotaParser.formatTokens(todayTokens)) tok" }
                if thirtyDayTokens > 0 { return "30 天 \(MeonAIQuotaParser.formatTokens(thirtyDayTokens)) tok" }
                return "本地用量监测"
            }()
            return AIProviderQuotaSnapshot(
                provider: .codex,
                accountLabel: email,
                planName: planName,
                windows: windows,
                usageSummary: AIUsageSummary(
                    todayTokens: todayTokens,
                    thirtyDayTokens: thirtyDayTokens,
                    estimatedCostUSD30d: 0,
                    requestCount30d: requestCount30d,
                    dailyHistory: mergedHistory
                ),
                resetCreditsAvailable: credits,
                observedAt: observedAt,
                statusText: status,
                isAvailable: true
            )
        }

        return AIProviderQuotaSnapshot(
            provider: .codex,
            accountLabel: email,
            statusText: installed ? "本地用量监测" : "未安装",
            isAvailable: installed
        )
    }

    nonisolated private static func scanNewestCodexRolloutJSONL(sessionsDir: URL) -> AIProviderQuotaSnapshot? {
        guard let enumerator = FileManager.default.enumerator(
            at: sessionsDir,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        var latestFile: (url: URL, date: Date)?
        for case let url as URL in enumerator where url.pathExtension == "jsonl" {
            if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
               values.isRegularFile == true,
               let date = values.contentModificationDate {
                if latestFile == nil || date > latestFile!.date {
                    latestFile = (url, date)
                }
            }
        }
        guard let latest = latestFile,
              let text = try? String(contentsOf: latest.url, encoding: .utf8) else {
            return nil
        }
        return MeonAIQuotaParser.parseCodexSessionTelemetry(jsonlText: text)
    }

    /// Reads ONLY the public display `email` claim from `~/.codex/auth.json` JWT `id_token` payload.
    /// Never retains, logs, or returns any secret token fields.
    nonisolated private static func extractCodexAccountEmail(home: URL) -> String? {
        let authURL = home.appendingPathComponent(".codex/auth.json")
        guard let data = try? Data(contentsOf: authURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = root["tokens"] as? [String: Any],
              let jwt = tokens["id_token"] as? String else {
            return nil
        }
        let segments = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3, !segments[0].isEmpty, !segments[1].isEmpty else { return nil }
        var b64 = String(segments[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = b64.count % 4
        if remainder > 0 {
            b64.append(String(repeating: "=", count: 4 - remainder))
        }
        guard let payloadData = Data(base64Encoded: b64),
              let payload = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
              let email = (payload["email"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !email.isEmpty else {
            return nil
        }
        return email
    }

    nonisolated private static func locateNewestCodexStateSQLite(codexDir: URL) -> URL? {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: codexDir,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var best: (url: URL, modifiedAt: Date, version: Int)?
        for url in entries {
            let name = url.lastPathComponent
            guard name.hasPrefix("state_"), name.hasSuffix(".sqlite") else { continue }
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true else { continue }
            let modDate = values.contentModificationDate ?? .distantPast
            let verPart = name.dropFirst("state_".count).dropLast(".sqlite".count)
            let version = Int(verPart) ?? 0
            if let cur = best {
                if modDate > cur.modifiedAt || (modDate == cur.modifiedAt && version > cur.version) {
                    best = (url, modDate, version)
                }
            } else {
                best = (url, modDate, version)
            }
        }
        return best?.url
    }

    nonisolated private static func readCodexSQLiteUsage(
        home: URL,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (today: Int64, thirtyDay: Int64, count30d: Int, dailyTotals: [String: Int64]) {
        let codexDir = home.appendingPathComponent(".codex")
        guard let dbURL = locateNewestCodexStateSQLite(codexDir: codexDir) else {
            return (0, 0, 0, [:])
        }
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return (0, 0, 0, [:])
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 200)

        let startOfToday = calendar.startOfDay(for: now)
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86400)
        let ninetyEightDaysAgo = calendar.date(byAdding: .day, value: -97, to: startOfToday) ?? startOfToday.addingTimeInterval(-97 * 86400)
        let cutoffSec = Int64(ninetyEightDaysAgo.timeIntervalSince1970)

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(
            db,
            "SELECT updated_at, tokens_used FROM threads WHERE updated_at >= ?1 AND tokens_used > 0",
            -1,
            &stmt,
            nil
        ) == SQLITE_OK, let stmt else {
            return (0, 0, 0, [:])
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, cutoffSec)

        let formatter = Self.makeDayKeyFormatter(calendar: calendar)
        var dailyTotals: [String: Int64] = [:]
        var todayTokens: Int64 = 0
        var thirtyTokens: Int64 = 0
        var count30d = 0

        while sqlite3_step(stmt) == SQLITE_ROW {
            let tsSec = sqlite3_column_int64(stmt, 0)
            let tokens = sqlite3_column_int64(stmt, 1)
            guard tokens > 0 else { continue }
            let date = Date(timeIntervalSince1970: Double(tsSec))
            let key = formatter.string(from: date)
            dailyTotals[key, default: 0] += tokens
            if date >= thirtyDaysAgo {
                thirtyTokens += tokens
                count30d += 1
            }
            if date >= startOfToday {
                todayTokens += tokens
            }
        }
        return (todayTokens, thirtyTokens, count30d, dailyTotals)
    }

    nonisolated private static func makeDayKeyFormatter(calendar: Calendar = .current) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    nonisolated private static func readClaude(home: URL) -> AIProviderQuotaSnapshot {
        let installed = isAgentInstalledLocally(.claudeCode, home: home)
        let claudeDir = home.appendingPathComponent(".claude")
        let projectsDir = claudeDir.appendingPathComponent("projects")
        guard installed || FileManager.default.fileExists(atPath: claudeDir.path) else {
            return AIProviderQuotaSnapshot(provider: .claude, statusText: "未安装", isAvailable: false)
        }

        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86400)
        let ninetyEightDaysAgo = cal.date(byAdding: .day, value: -97, to: startOfToday) ?? startOfToday.addingTimeInterval(-97 * 86400)

        var files: [(url: URL, date: Date)] = []
        if let enumFiles = FileManager.default.enumerator(
            at: projectsDir,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumFiles where url.pathExtension == "jsonl" {
                guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                      values.isRegularFile == true else { continue }
                let d = values.contentModificationDate ?? Date.distantPast
                files.append((url, d))
            }
        }
        let sorted = files.sorted { $0.date > $1.date }
        let candidateFiles = sorted.filter { $0.date >= ninetyEightDaysAgo }.prefix(64)

        let formatter = Self.makeDayKeyFormatter(calendar: cal)
        var dailyTotals: [String: Int64] = [:]
        var todayTokens: Int64 = 0
        var thirtyDayTokens: Int64 = 0
        var requestCount30d = 0
        var latestObservedAt: Date? = sorted.first?.date

        for entry in candidateFiles {
            guard let text = MeonAgentActivityStore.readTailText(url: entry.url, maxBytes: 2 * 1024 * 1024) else {
                continue
            }
            for line in text.split(whereSeparator: \.isNewline) {
                guard line.contains("usage"),
                      let data = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                let usage = ((obj["message"] as? [String: Any])?["usage"] as? [String: Any])
                    ?? (obj["usage"] as? [String: Any])
                guard let usage else { continue }

                guard let tsRaw = (obj["timestamp"] as? String) ?? (obj["createdAt"] as? String),
                      let entryDate = MeonAgentActivityParser.parseISO8601Fast(tsRaw) else {
                    continue
                }

                let inTok = (usage["input_tokens"] as? NSNumber)?.int64Value ?? 0
                let cacheReadTok = (usage["cache_read_input_tokens"] as? NSNumber)?.int64Value ?? 0
                let cacheCreateTok = (usage["cache_creation_input_tokens"] as? NSNumber)?.int64Value ?? 0
                let outTok = (usage["output_tokens"] as? NSNumber)?.int64Value ?? 0
                let total = inTok + cacheReadTok + cacheCreateTok + outTok
                guard total > 0 else { continue }

                if latestObservedAt == nil || entryDate > latestObservedAt! {
                    latestObservedAt = entryDate
                }
                if entryDate >= ninetyEightDaysAgo {
                    let key = formatter.string(from: entryDate)
                    dailyTotals[key, default: 0] += total
                }
                if entryDate >= thirtyDaysAgo {
                    thirtyDayTokens += total
                    requestCount30d += 1
                }
                if entryDate >= startOfToday {
                    todayTokens += total
                }
            }
        }

        var history: [AIDailyTokenBucket] = []
        history.reserveCapacity(98)
        for offset in stride(from: 97, through: 0, by: -1) {
            if let day = cal.date(byAdding: .day, value: -offset, to: startOfToday) {
                let key = formatter.string(from: day)
                history.append(AIDailyTokenBucket(dayKey: key, tokens: dailyTotals[key] ?? 0))
            }
        }

        let status = todayTokens > 0
            ? "今日 \(MeonAIQuotaParser.formatTokens(todayTokens)) tok"
            : (thirtyDayTokens > 0 ? "30 天 \(MeonAIQuotaParser.formatTokens(thirtyDayTokens)) tok" : "本地用量监测")
        return AIProviderQuotaSnapshot(
            provider: .claude,
            accountLabel: nil,
            usageSummary: AIUsageSummary(
                todayTokens: todayTokens,
                thirtyDayTokens: thirtyDayTokens,
                estimatedCostUSD30d: 0,
                requestCount30d: requestCount30d,
                dailyHistory: history
            ),
            observedAt: latestObservedAt,
            statusText: status,
            isAvailable: installed || !sorted.isEmpty
        )
    }

    nonisolated private static func readOpenCode(home: URL) -> AIProviderQuotaSnapshot {
        let installed = isAgentInstalledLocally(.openCode, home: home)
        let dbURL = home.appendingPathComponent(".local/share/opencode/opencode.db")
        guard FileManager.default.fileExists(atPath: dbURL.path) else {
            return AIProviderQuotaSnapshot(
                provider: .openCode,
                statusText: installed ? "本地用量监测" : "未安装",
                isAvailable: installed
            )
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return AIProviderQuotaSnapshot(
                provider: .openCode,
                accountLabel: nil,
                usageSummary: .empty,
                statusText: "本地用量监测",
                isAvailable: true
            )
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 200)

        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86400)
        let ninetyEightDaysAgo = cal.date(byAdding: .day, value: -97, to: startOfToday) ?? startOfToday.addingTimeInterval(-97 * 86400)
        let cutoffMs = Int64(ninetyEightDaysAgo.timeIntervalSince1970 * 1000.0)

        var stmt: OpaquePointer?
        let sql = """
        SELECT time_updated,
               COALESCE(tokens_input, 0) + COALESCE(tokens_output, 0) + COALESCE(tokens_reasoning, 0) + COALESCE(tokens_cache_read, 0) + COALESCE(tokens_cache_write, 0),
               COALESCE(cost, 0)
        FROM session_v2
        WHERE time_updated >= ?1
        """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return AIProviderQuotaSnapshot(
                provider: .openCode,
                accountLabel: nil,
                usageSummary: .empty,
                statusText: "本地用量监测",
                isAvailable: true
            )
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, cutoffMs)

        let formatter = Self.makeDayKeyFormatter(calendar: cal)
        var dailyTotals: [String: Int64] = [:]
        var todayTokens: Int64 = 0
        var thirtyTokens: Int64 = 0
        var costUSD: Double = 0
        var count30d = 0
        var latestDate: Date?

        while sqlite3_step(stmt) == SQLITE_ROW {
            let tsMs = sqlite3_column_int64(stmt, 0)
            let tokens = sqlite3_column_int64(stmt, 1)
            let cost = sqlite3_column_double(stmt, 2)
            let date = Date(timeIntervalSince1970: Double(tsMs) / 1000.0)
            if latestDate == nil || date > latestDate! {
                latestDate = date
            }
            guard tokens > 0 else { continue }
            let key = formatter.string(from: date)
            dailyTotals[key, default: 0] += tokens
            if date >= thirtyDaysAgo {
                thirtyTokens += tokens
                if cost.isFinite { costUSD += cost }
                count30d += 1
            }
            if date >= startOfToday {
                todayTokens += tokens
            }
        }

        var history: [AIDailyTokenBucket] = []
        history.reserveCapacity(98)
        for offset in stride(from: 97, through: 0, by: -1) {
            if let day = cal.date(byAdding: .day, value: -offset, to: startOfToday) {
                let key = formatter.string(from: day)
                history.append(AIDailyTokenBucket(dayKey: key, tokens: dailyTotals[key] ?? 0))
            }
        }

        let status = todayTokens > 0
            ? "今日 \(MeonAIQuotaParser.formatTokens(todayTokens)) tok"
            : (thirtyTokens > 0 ? "30 天 \(MeonAIQuotaParser.formatTokens(thirtyTokens)) tok" : "本地用量监测")

        return AIProviderQuotaSnapshot(
            provider: .openCode,
            accountLabel: nil,
            usageSummary: AIUsageSummary(
                todayTokens: todayTokens,
                thirtyDayTokens: thirtyTokens,
                estimatedCostUSD30d: costUSD,
                requestCount30d: count30d,
                dailyHistory: history
            ),
            observedAt: latestDate,
            statusText: status,
            isAvailable: true
        )
    }

    nonisolated private static func readDSH(home: URL) -> AIProviderQuotaSnapshot {
        let fm = FileManager.default
        let installed = isAgentInstalledLocally(.dsh, home: home)
        let dshRoot = home.appendingPathComponent(".dsh")
        guard installed || fm.fileExists(atPath: dshRoot.path) else {
            return AIProviderQuotaSnapshot(provider: .dsh, statusText: "未安装", isAvailable: false)
        }

        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86_400)
        let ninetyEightDaysAgo = cal.date(byAdding: .day, value: -97, to: startOfToday) ?? startOfToday.addingTimeInterval(-97 * 86_400)
        let cutoffMs = Int64(ninetyEightDaysAgo.timeIntervalSince1970 * 1000.0)
        let formatter = Self.makeDayKeyFormatter(calendar: cal)

        var dailyTotals: [String: Int64] = [:]
        var todayTokens: Int64 = 0
        var thirtyTokens: Int64 = 0
        var count30d = 0
        var latestDate: Date?
        var seenSessions = Set<String>()

        // 1. Per-call millisecond usage ledger in `~/.dsh/bot/usage.sqlite`
        let usageDBURL = dshRoot.appendingPathComponent("bot/usage.sqlite")
        if fm.fileExists(atPath: usageDBURL.path) {
            var db: OpaquePointer?
            if sqlite3_open_v2(usageDBURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK, let db {
                defer { sqlite3_close(db) }
                sqlite3_busy_timeout(db, 200)

                // Record all sessions tracked in usage.sqlite so projected session cache doesn't double-count them
                var sessStmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT DISTINCT session FROM calls WHERE session IS NOT NULL", -1, &sessStmt, nil) == SQLITE_OK,
                   let sessStmt {
                    defer { sqlite3_finalize(sessStmt) }
                    while sqlite3_step(sessStmt) == SQLITE_ROW {
                        if let cStr = sqlite3_column_text(sessStmt, 0) {
                            seenSessions.insert(String(cString: cStr))
                        }
                    }
                }

                var stmt: OpaquePointer?
                let sql = """
                SELECT time,
                       COALESCE(input, 0) + COALESCE(cache_read, 0) + COALESCE(cache_write, 0) + COALESCE(output, 0)
                FROM calls
                WHERE time >= ?1
                """
                if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
                    defer { sqlite3_finalize(stmt) }
                    sqlite3_bind_int64(stmt, 1, cutoffMs)

                    while sqlite3_step(stmt) == SQLITE_ROW {
                        let tsMs = sqlite3_column_int64(stmt, 0)
                        let tokens = sqlite3_column_int64(stmt, 1)
                        let date = Date(timeIntervalSince1970: Double(tsMs) / 1000.0)
                        if latestDate == nil || date > latestDate! {
                            latestDate = date
                        }
                        guard tokens > 0 else { continue }
                        let key = formatter.string(from: date)
                        dailyTotals[key, default: 0] += tokens
                        if date >= thirtyDaysAgo {
                            thirtyTokens += tokens
                            count30d += 1
                        }
                        if date >= startOfToday {
                            todayTokens += tokens
                        }
                    }
                }
            }
        }

        // 2. Projected desktop session summaries in `~/.dsh/storages/session_projcache/sessions/*.json`
        let projCacheDir = dshRoot.appendingPathComponent("storages/session_projcache/sessions")
        if let entries = try? fm.contentsOfDirectory(
            at: projCacheDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for url in entries where url.pathExtension == "json" {
                let sessionID = url.deletingPathExtension().lastPathComponent
                if seenSessions.contains(sessionID) { continue }
                guard let data = try? Data(contentsOf: url),
                      let parsed = MeonAIQuotaParser.parseDSHProjectedSessionUsage(data: data) else {
                    continue
                }
                if let obs = parsed.observedAt, latestDate == nil || obs > latestDate! {
                    latestDate = obs
                }
                guard parsed.totalTokens > 0, let obs = parsed.observedAt, obs >= ninetyEightDaysAgo else {
                    continue
                }
                let key = formatter.string(from: obs)
                dailyTotals[key, default: 0] += parsed.totalTokens
                if obs >= thirtyDaysAgo {
                    thirtyTokens += parsed.totalTokens
                    count30d += 1
                }
                if obs >= startOfToday {
                    todayTokens += parsed.totalTokens
                }
            }
        }

        var history: [AIDailyTokenBucket] = []
        history.reserveCapacity(98)
        for offset in stride(from: 97, through: 0, by: -1) {
            if let day = cal.date(byAdding: .day, value: -offset, to: startOfToday) {
                let key = formatter.string(from: day)
                history.append(AIDailyTokenBucket(dayKey: key, tokens: dailyTotals[key] ?? 0))
            }
        }

        let status = todayTokens > 0
            ? "今日 \(MeonAIQuotaParser.formatTokens(todayTokens)) tok"
            : (thirtyTokens > 0 ? "30 天 \(MeonAIQuotaParser.formatTokens(thirtyTokens)) tok" : "本地用量监测")

        return AIProviderQuotaSnapshot(
            provider: .dsh,
            accountLabel: nil,
            usageSummary: AIUsageSummary(
                todayTokens: todayTokens,
                thirtyDayTokens: thirtyTokens,
                estimatedCostUSD30d: 0,
                requestCount30d: count30d,
                dailyHistory: history
            ),
            observedAt: latestDate,
            statusText: status,
            isAvailable: true
        )
    }

    nonisolated private static func readGeminiCLI(home: URL) -> AIProviderQuotaSnapshot {
        let installed = isAgentInstalledLocally(.geminiCLI, home: home)
        guard installed else {
            return AIProviderQuotaSnapshot(provider: .geminiCLI, statusText: "未安装", isAvailable: false)
        }

        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86_400)
        let ninetyEightDaysAgo = cal.date(byAdding: .day, value: -97, to: startOfToday) ?? startOfToday.addingTimeInterval(-97 * 86_400)
        let formatter = Self.makeDayKeyFormatter(calendar: cal)

        var dailyTotals: [String: Int64] = [:]
        var todayTokens: Int64 = 0
        var thirtyTokens: Int64 = 0
        var count30d = 0
        var latestDate: Date?

        let tmpDir = home.appendingPathComponent(".gemini/tmp")
        if let enumerator = FileManager.default.enumerator(
            at: tmpDir,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            var chatFiles: [(url: URL, date: Date)] = []
            for case let url as URL in enumerator
            where url.pathExtension == "json" && url.lastPathComponent.hasPrefix("session-") {
                if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                   values.isRegularFile == true {
                    let modDate = values.contentModificationDate ?? .distantPast
                    if modDate >= ninetyEightDaysAgo {
                        chatFiles.append((url, modDate))
                    }
                }
            }
            for entry in chatFiles.sorted(by: { $0.date > $1.date }).prefix(64) {
                guard let data = try? Data(contentsOf: entry.url),
                      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let messages = root["messages"] as? [[String: Any]] else {
                    continue
                }
                for msg in messages {
                    guard let tokObj = msg["tokens"] as? [String: Any] else { continue }
                    let total = (tokObj["total"] as? NSNumber)?.int64Value ?? {
                        let inp = (tokObj["input"] as? NSNumber)?.int64Value ?? 0
                        let out = (tokObj["output"] as? NSNumber)?.int64Value ?? 0
                        let cached = (tokObj["cached"] as? NSNumber)?.int64Value ?? 0
                        let thoughts = (tokObj["thoughts"] as? NSNumber)?.int64Value ?? 0
                        return inp + out + cached + thoughts
                    }()
                    guard total > 0 else { continue }
                    let msgDate = (msg["timestamp"] as? String).flatMap(MeonAgentActivityParser.parseISO8601Fast) ?? entry.date
                    if latestDate == nil || msgDate > latestDate! {
                        latestDate = msgDate
                    }
                    if msgDate >= ninetyEightDaysAgo {
                        dailyTotals[formatter.string(from: msgDate), default: 0] += total
                    }
                    if msgDate >= thirtyDaysAgo {
                        thirtyTokens += total
                        count30d += 1
                    }
                    if msgDate >= startOfToday {
                        todayTokens += total
                    }
                }
            }
        }

        var history: [AIDailyTokenBucket] = []
        if !dailyTotals.isEmpty {
            history.reserveCapacity(98)
            for offset in stride(from: 97, through: 0, by: -1) {
                if let day = cal.date(byAdding: .day, value: -offset, to: startOfToday) {
                    let key = formatter.string(from: day)
                    history.append(AIDailyTokenBucket(dayKey: key, tokens: dailyTotals[key] ?? 0))
                }
            }
        }

        let status = todayTokens > 0
            ? "今日 \(MeonAIQuotaParser.formatTokens(todayTokens)) tok"
            : (thirtyTokens > 0 ? "30 天 \(MeonAIQuotaParser.formatTokens(thirtyTokens)) tok" : "本地用量监测")

        return AIProviderQuotaSnapshot(
            provider: .geminiCLI,
            usageSummary: AIUsageSummary(
                todayTokens: todayTokens,
                thirtyDayTokens: thirtyTokens,
                estimatedCostUSD30d: 0,
                requestCount30d: count30d,
                dailyHistory: history
            ),
            observedAt: latestDate,
            statusText: status,
            isAvailable: true
        )
    }

    nonisolated private static func readGenericAgent(_ agent: MeonAgentID, home: URL) -> AIProviderQuotaSnapshot {
        let provider = agent.quotaProvider ?? .codex
        let installed = isAgentInstalledLocally(agent, home: home)
        return AIProviderQuotaSnapshot(
            provider: provider,
            usageSummary: .empty,
            statusText: installed ? "本地用量监测" : "未安装",
            isAvailable: installed
        )
    }
}
