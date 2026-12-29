import Foundation

public enum AIProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case antigravity
    case codex
    case claude
    case cursor
    case geminiCLI
    case openCode
    case dsh
    case kimiCode
    case copilotCLI
    case devinDesktop
    case devinCLI
    case grokBuild
    case qoder
    case orca
    case pi
    case t3Code
    case workBuddy
    case zCode

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        case .claude: return "Claude Code"
        case .cursor: return "Cursor"
        case .geminiCLI: return "Gemini CLI"
        case .openCode: return "OpenCode"
        case .dsh: return "DeepSeek Harness"
        case .kimiCode: return "Kimi Code"
        case .copilotCLI: return "Copilot CLI"
        case .devinDesktop: return "Devin Desktop"
        case .devinCLI: return "Devin CLI"
        case .grokBuild: return "Grok Build"
        case .qoder: return "Qoder"
        case .orca: return "Orca"
        case .pi: return "Pi"
        case .t3Code: return "T3 Code"
        case .workBuddy: return "WorkBuddy"
        case .zCode: return "ZCode"
        }
    }

    public var shortLabel: String {
        switch self {
        case .antigravity: return "AGY"
        case .codex: return "CDX"
        case .claude: return "CLD"
        case .cursor: return "CUR"
        case .geminiCLI: return "GEM"
        case .openCode: return "OPC"
        case .dsh: return "DSH"
        case .kimiCode: return "KMI"
        case .copilotCLI: return "CPL"
        case .devinDesktop, .devinCLI: return "DVN"
        case .grokBuild: return "GRK"
        case .qoder: return "QDR"
        case .orca: return "ORC"
        case .pi: return "PI"
        case .t3Code: return "T3"
        case .workBuddy: return "WB"
        case .zCode: return "ZCD"
        }
    }

    public var symbolName: String {
        switch self {
        case .antigravity: return "sparkles"
        case .codex: return "terminal"
        case .claude: return "brain.head.profile"
        case .cursor: return "cursorarrow.rays"
        case .geminiCLI: return "sparkle"
        case .openCode: return "curlybraces"
        case .dsh: return "cpu"
        case .kimiCode: return "moon.stars"
        case .copilotCLI: return "airplane.circle"
        case .devinDesktop, .devinCLI: return "hammer"
        case .grokBuild: return "bolt.horizontal"
        case .qoder: return "chevron.left.forwardslash.chevron.right"
        case .orca: return "waveform.path"
        case .pi: return "function"
        case .t3Code: return "cube"
        case .workBuddy: return "person.2"
        case .zCode: return "terminal.fill"
        }
    }

    /// Canonicalizes a quota window's model pool key for primary vs secondary pool filtering.
    public func canonicalQuotaPoolKey(for window: AIQuotaWindow) -> String {
        if window.windowKind == "sparkWeekly" {
            return "spark"
        }
        let rawKey = window.groupKey?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if !rawKey.isEmpty, rawKey != "default" {
            if rawKey.contains("argon") { return "argon" }
            if rawKey.contains("spark") { return "spark" }
            if rawKey.contains("code_review") || rawKey.contains("codereview") { return "code_review" }
            if self == .antigravity || self == .geminiCLI {
                if rawKey.contains("claude") || rawKey.contains("gpt") || rawKey.contains("openai") || rawKey == "3p" || rawKey.hasPrefix("3p-") {
                    return "claude"
                }
                if rawKey.contains("gemini") {
                    return "gemini"
                }
            }
            return rawKey
        }

        let combined = "\(window.groupTitle ?? "") \(window.label) \(window.id)".lowercased()
        if combined.contains("spark") { return "spark" }
        if combined.contains("code_review") || combined.contains("code review") { return "code_review" }

        switch self {
        case .antigravity, .geminiCLI:
            if combined.contains("argon") { return "argon" }
            if combined.contains("claude") || combined.contains("gpt") || combined.contains("openai") || combined.contains("3p") {
                return "claude"
            }
            if combined.contains("gemini") { return "gemini" }
        case .codex:
            if combined.contains("claude") { return "claude" }
            if combined.contains("gemini") { return "gemini" }
        case .claude:
            if combined.contains("gemini") { return "gemini" }
            if combined.contains("gpt") || combined.contains("openai") { return "gpt" }
        default:
            if combined.contains("3p-") || combined.hasPrefix("3p ") { return "3p" }
        }
        return "default"
    }

    /// Preferred native model pool keys for this Agent tool's primary quota.
    public var preferredPrimaryQuotaPoolKeys: [String] {
        switch self {
        case .antigravity, .geminiCLI:
            return ["gemini"]
        case .codex:
            return ["codex", "gpt", "openai", "default"]
        case .claude:
            return ["claude", "anthropic", "default"]
        default:
            return [rawValue.lowercased(), "primary", "main", "default"]
        }
    }

    /// Returns true when `poolKey` represents an auxiliary or third-party model pool rather than this Agent tool's primary quota
    /// (for example `Claude/GPT` or `Argon` inside Antigravity, or `Spark` / `Code Review` inside Codex).
    public func isSecondaryQuotaPoolKey(_ poolKey: String) -> Bool {
        let key = poolKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if key == "spark" || key == "code_review" || key == "3p" || key.hasPrefix("3p-") || key == "argon" {
            return true
        }
        switch self {
        case .antigravity, .geminiCLI:
            return key == "claude" || key == "gpt" || key == "openai" || key == "anthropic"
        case .codex:
            return key == "claude" || key == "anthropic" || key == "gemini"
        case .claude:
            return key == "gemini" || key == "gpt" || key == "openai"
        default:
            return false
        }
    }
}

public enum QuotaAlertLevel: String, Codable, Sendable {
    case normal
    case warning
    case critical

    public static func from(remainingPercent: Double) -> QuotaAlertLevel {
        if remainingPercent <= 15 { return .critical }
        if remainingPercent < 50 { return .warning }
        return .normal
    }
}

public struct AIQuotaWindow: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let windowKind: String // "5h" | "weekly" | "sparkWeekly" | "custom"
    public let remainingPercent: Double
    public let resetAt: Date?
    public let groupKey: String?
    public let groupTitle: String?

    public init(
        id: String,
        label: String,
        windowKind: String,
        remainingPercent: Double,
        resetAt: Date?,
        groupKey: String? = nil,
        groupTitle: String? = nil
    ) {
        self.id = id
        self.label = label
        self.windowKind = windowKind
        let safePct = remainingPercent.isFinite ? remainingPercent : 0
        self.remainingPercent = max(0, min(100, safePct))
        self.resetAt = resetAt
        self.groupKey = groupKey
        self.groupTitle = groupTitle
    }

    public var alertLevel: QuotaAlertLevel {
        QuotaAlertLevel.from(remainingPercent: remainingPercent)
    }

    public func weeklyPace(now: Date = Date(), cycleDays: Int = 7) -> AIWeeklyPaceSummary? {
        guard windowKind == "weekly" else { return nil }
        return AIWeeklyPaceSummary.compute(
            remainingPercent: remainingPercent,
            resetAt: resetAt,
            cycleDays: cycleDays,
            now: now
        )
    }
}

public struct AIWeeklyPaceSummary: Equatable, Sendable {
    public enum Status: String, Codable, Equatable, Sendable {
        case early
        case surplus
        case steady
        case deficit
    }

    public let dayIndex: Int
    public let totalCycleDays: Int
    public let remainingPercent: Double
    public let expectedRemainingFraction: Double
    public let expectedRemainingPercent: Int
    public let tickPositionFraction: Double
    public let deltaFraction: Double
    public let deltaPercentInt: Int
    public let status: Status
    public let isFinalDay: Bool
    public let dailyBudgetPercent: Double
    public let projectedDaysLeft: Double?
    public let willLastUntilReset: Bool

    public var dayProgressText: String {
        "第 \(dayIndex) / \(totalCycleDays) 天"
    }

    public var balanceText: String {
        switch status {
        case .early:
            return "周期刚开始"
        case .surplus:
            return "结余 +\(deltaPercentInt)%"
        case .deficit:
            return "超支 -\(deltaPercentInt)%"
        case .steady:
            return "节奏平稳"
        }
    }

    public var budgetText: String? {
        guard status != .early else { return nil }
        if isFinalDay {
            return "最后一天剩余 \(Int(remainingPercent.rounded()))%"
        }
        if dailyBudgetPercent > 0 && dailyBudgetPercent < 1.0 {
            return "后续日均 <1%/天"
        }
        return "后续日均 \(Int(dailyBudgetPercent.rounded()))%/天"
    }

    public var projectionText: String? {
        guard status != .early else { return nil }
        if remainingPercent <= 0.1 {
            return "额度已耗尽"
        }
        guard let projectedDaysLeft else { return nil }
        if willLastUntilReset {
            return "预计可撑至重置"
        }
        if projectedDaysLeft < 1.0 {
            let hours = max(1, Int((projectedDaysLeft * 24.0).rounded()))
            return "预计约 \(hours) 小时耗尽"
        }
        return String(format: "预计约 %.1f 天耗尽", projectedDaysLeft)
    }

    public static func compute(
        remainingPercent: Double,
        resetAt: Date?,
        cycleDays: Int = 7,
        now: Date = Date()
    ) -> AIWeeklyPaceSummary? {
        guard remainingPercent.isFinite else { return nil }
        let clampedPct = max(0.0, min(100.0, remainingPercent))
        // Untouched 100% quota does not display weekly pacing noise
        guard clampedPct < 99.9 else { return nil }
        guard let resetAt else { return nil }
        let remainingSec = resetAt.timeIntervalSince(now)
        guard remainingSec.isFinite, remainingSec > 0 else { return nil }

        let daySec = 86_400.0
        let earlySec = 6.0 * 3_600.0
        let eps = 1e-9
        let safeCycleDays = max(1, cycleDays)
        let cycleDurationSec = Double(safeCycleDays) * daySec

        let clampedRemainingSec = min(cycleDurationSec, remainingSec)
        let elapsedSec = max(0.0, min(cycleDurationSec, cycleDurationSec - clampedRemainingSec))
        let elapsedDays = elapsedSec / daySec
        let remainingDays = clampedRemainingSec / daySec
        let dayIndex = min(safeCycleDays, max(1, Int(floor(elapsedDays)) + 1))

        let expectedRemainingFraction = max(0.0, min(1.0, clampedRemainingSec / cycleDurationSec))
        let remainingFraction = clampedPct / 100.0
        let usedFraction = max(0.0, min(1.0, 1.0 - remainingFraction))
        let deltaFraction = remainingFraction - expectedRemainingFraction
        let deltaPercentInt = Int((abs(deltaFraction) * 100.0).rounded())
        let expectedRemainingPercent = Int((expectedRemainingFraction * 100.0).rounded())
        let tickPositionFraction = min(0.98, max(0.02, expectedRemainingFraction))

        let status: Status = {
            if elapsedSec < earlySec { return .early }
            if deltaFraction >= 0.03 - eps { return .surplus }
            if deltaFraction <= -0.03 + eps { return .deficit }
            return .steady
        }()

        let isFinalDay = remainingDays > 0 && remainingDays < 1.0
        let dailyBudgetFraction = remainingDays >= 1.0
            ? (remainingFraction / remainingDays)
            : (remainingDays > 0 ? remainingFraction : 0)

        var projectedDaysLeft: Double?
        if elapsedSec >= earlySec && usedFraction >= 0.02 - eps && elapsedDays > 0 {
            let usedRatePerDay = usedFraction / elapsedDays
            if usedRatePerDay > 0 {
                projectedDaysLeft = min(99.0, remainingFraction / usedRatePerDay)
            }
        }
        let willLastUntilReset = projectedDaysLeft.map { $0 >= remainingDays - eps } ?? false

        return AIWeeklyPaceSummary(
            dayIndex: dayIndex,
            totalCycleDays: safeCycleDays,
            remainingPercent: clampedPct,
            expectedRemainingFraction: expectedRemainingFraction,
            expectedRemainingPercent: expectedRemainingPercent,
            tickPositionFraction: tickPositionFraction,
            deltaFraction: deltaFraction,
            deltaPercentInt: deltaPercentInt,
            status: status,
            isFinalDay: isFinalDay,
            dailyBudgetPercent: dailyBudgetFraction * 100.0,
            projectedDaysLeft: projectedDaysLeft,
            willLastUntilReset: willLastUntilReset
        )
    }
}

public struct AIQuotaModelGroup: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String?
    public let windows: [AIQuotaWindow]

    public init(id: String, title: String?, windows: [AIQuotaWindow]) {
        self.id = id
        self.title = title
        self.windows = windows
    }

    public var fiveHourWindow: AIQuotaWindow? {
        windows.first(where: { $0.windowKind == "5h" })
    }

    public var weeklyWindow: AIQuotaWindow? {
        windows.first(where: { $0.windowKind == "weekly" })
    }

    public var isUntouched: Bool {
        !windows.isEmpty && windows.allSatisfy { $0.remainingPercent >= 99.9 && $0.resetAt == nil }
    }

    public var bottleneckWindow: AIQuotaWindow? {
        windows.min { lhs, rhs in
            if abs(lhs.remainingPercent - rhs.remainingPercent) > 0.001 {
                return lhs.remainingPercent < rhs.remainingPercent
            }
            return lhs.windowKind == "5h" && rhs.windowKind != "5h"
        }
    }
}

public struct AIDailyTokenBucket: Codable, Equatable, Identifiable, Sendable {
    public let dayKey: String
    public let tokens: Int64
    public var id: String { dayKey }

    public init(dayKey: String, tokens: Int64) {
        self.dayKey = dayKey
        self.tokens = tokens
    }
}

public struct AIUsageSummary: Codable, Equatable, Sendable {
    public let todayTokens: Int64
    public let thirtyDayTokens: Int64
    public let estimatedCostUSD30d: Double
    public let requestCount30d: Int
    public let dailyHistory: [AIDailyTokenBucket]

    public init(
        todayTokens: Int64,
        thirtyDayTokens: Int64,
        estimatedCostUSD30d: Double,
        requestCount30d: Int,
        dailyHistory: [AIDailyTokenBucket] = []
    ) {
        self.todayTokens = todayTokens
        self.thirtyDayTokens = thirtyDayTokens
        self.estimatedCostUSD30d = estimatedCostUSD30d
        self.requestCount30d = requestCount30d
        self.dailyHistory = dailyHistory
    }

    public static let empty = AIUsageSummary(todayTokens: 0, thirtyDayTokens: 0, estimatedCostUSD30d: 0, requestCount30d: 0, dailyHistory: [])
}

public struct AIProviderQuotaSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let provider: AIProviderKind
    public let accountLabel: String?
    public let planName: String?
    public let windows: [AIQuotaWindow]
    public let usageSummary: AIUsageSummary
    public let resetCreditsAvailable: Int?
    public let observedAt: Date?
    public let statusText: String
    public let isAvailable: Bool
    public let isSecondaryAccount: Bool

    public static func makeID(
        provider: AIProviderKind,
        accountLabel: String?,
        duplicateIndex: Int? = nil
    ) -> String {
        let trimmed = accountLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let base = trimmed.isEmpty ? provider.rawValue : "\(provider.rawValue):\(trimmed.lowercased())"
        if let duplicateIndex, duplicateIndex > 0 {
            return "\(base)#\(duplicateIndex)"
        }
        return base
    }

    public init(
        provider: AIProviderKind,
        accountLabel: String? = nil,
        planName: String? = nil,
        windows: [AIQuotaWindow] = [],
        usageSummary: AIUsageSummary = .empty,
        resetCreditsAvailable: Int? = nil,
        observedAt: Date? = nil,
        statusText: String = "已连接",
        isAvailable: Bool = false,
        duplicateIndex: Int? = nil,
        isSecondaryAccount: Bool = false
    ) {
        self.id = Self.makeID(provider: provider, accountLabel: accountLabel, duplicateIndex: duplicateIndex)
        self.provider = provider
        self.accountLabel = accountLabel
        self.planName = planName
        self.windows = windows
        self.usageSummary = usageSummary
        self.resetCreditsAvailable = resetCreditsAvailable
        self.observedAt = observedAt
        self.statusText = statusText
        self.isAvailable = isAvailable
        self.isSecondaryAccount = isSecondaryAccount
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case provider
        case accountLabel
        case planName
        case windows
        case usageSummary
        case resetCreditsAvailable
        case observedAt
        case statusText
        case isAvailable
        case isSecondaryAccount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedProvider = try c.decode(AIProviderKind.self, forKey: .provider)
        let decodedAccount = try c.decodeIfPresent(String.self, forKey: .accountLabel)
        self.provider = decodedProvider
        self.accountLabel = decodedAccount
        self.id = try c.decodeIfPresent(String.self, forKey: .id)
            ?? Self.makeID(provider: decodedProvider, accountLabel: decodedAccount)
        self.planName = try c.decodeIfPresent(String.self, forKey: .planName)
        self.windows = try c.decodeIfPresent([AIQuotaWindow].self, forKey: .windows) ?? []
        self.usageSummary = try c.decodeIfPresent(AIUsageSummary.self, forKey: .usageSummary) ?? .empty
        self.resetCreditsAvailable = try c.decodeIfPresent(Int.self, forKey: .resetCreditsAvailable)
        self.observedAt = try c.decodeIfPresent(Date.self, forKey: .observedAt)
        self.statusText = try c.decodeIfPresent(String.self, forKey: .statusText) ?? "已连接"
        self.isAvailable = try c.decodeIfPresent(Bool.self, forKey: .isAvailable) ?? false
        self.isSecondaryAccount = try c.decodeIfPresent(Bool.self, forKey: .isSecondaryAccount) ?? false
    }

    /// Returns only the windows belonging to this provider's primary model quota pool
    /// (for example `Gemini` for Antigravity, excluding `Claude/GPT` and `Argon`).
    public var primaryQuotaWindows: [AIQuotaWindow] {
        guard !windows.isEmpty else { return [] }
        var orderedPoolKeys: [String] = []
        var windowsByPool: [String: [AIQuotaWindow]] = [:]

        for win in windows {
            let poolKey = provider.canonicalQuotaPoolKey(for: win)
            guard !provider.isSecondaryQuotaPoolKey(poolKey) else { continue }
            if windowsByPool[poolKey] == nil {
                orderedPoolKeys.append(poolKey)
            }
            windowsByPool[poolKey, default: []].append(win)
        }

        guard !orderedPoolKeys.isEmpty else { return [] }
        for preferred in provider.preferredPrimaryQuotaPoolKeys {
            if let matched = windowsByPool[preferred], !matched.isEmpty {
                return matched
            }
        }
        return windowsByPool[orderedPoolKeys[0]] ?? []
    }

    public var primaryFiveHour: AIQuotaWindow? {
        let pool = primaryQuotaWindows
        return pool.first(where: { $0.windowKind == "5h" }) ?? pool.first
    }

    public var primaryWeekly: AIQuotaWindow? {
        primaryQuotaWindows.first(where: { $0.windowKind == "weekly" })
    }

    public var worstAlertLevel: QuotaAlertLevel {
        let pool = primaryQuotaWindows
        if pool.contains(where: { $0.alertLevel == .critical }) { return .critical }
        if pool.contains(where: { $0.alertLevel == .warning }) { return .warning }
        return .normal
    }

    /// Partitions `windows` into distinct model capability pools (e.g. Antigravity's `Gemini` + `Claude/GPT`),
    /// always ordering the provider's primary pool first while preserving original insertion order otherwise.
    public var quotaModelGroups: [AIQuotaModelGroup] {
        guard !windows.isEmpty else { return [] }
        var orderedKeys: [String] = []
        var titlesByKey: [String: String?] = [:]
        var windowsByKey: [String: [AIQuotaWindow]] = [:]

        for win in windows {
            let key = (win.groupKey?.isEmpty == false) ? win.groupKey! : "default"
            if windowsByKey[key] == nil {
                orderedKeys.append(key)
                titlesByKey[key] = win.groupTitle
            } else if titlesByKey[key] == nil, let t = win.groupTitle {
                titlesByKey[key] = t
            }
            windowsByKey[key, default: []].append(win)
        }

        let preferredSet = Set(provider.preferredPrimaryQuotaPoolKeys)
        let sortedKeys = orderedKeys.enumerated().sorted { lhs, rhs in
            let lSample = windowsByKey[lhs.element]?.first
            let rSample = windowsByKey[rhs.element]?.first
            let lCanon = lSample.map { provider.canonicalQuotaPoolKey(for: $0) } ?? lhs.element.lowercased()
            let rCanon = rSample.map { provider.canonicalQuotaPoolKey(for: $0) } ?? rhs.element.lowercased()
            let lRank = preferredSet.contains(lCanon) ? 0 : (provider.isSecondaryQuotaPoolKey(lCanon) ? 2 : 1)
            let rRank = preferredSet.contains(rCanon) ? 0 : (provider.isSecondaryQuotaPoolKey(rCanon) ? 2 : 1)
            if lRank != rRank { return lRank < rRank }
            return lhs.offset < rhs.offset
        }.map(\.element)

        return sortedKeys.map { key in
            AIQuotaModelGroup(
                id: "\(id):group:\(key)",
                title: titlesByKey[key] ?? nil,
                windows: windowsByKey[key] ?? []
            )
        }
    }

    public func quotaTileVisual(now: Date = Date()) -> MeonQuotaTileVisual {
        MeonQuotaTileVisual.from(snapshot: self, fallbackProvider: provider, now: now)
    }

    /// Normalizes cached rate-limit windows whose `resetAt` has already elapsed relative to `now`
    /// so offline Agents do not display stale remaining percentages or perpetual "即将重置" countdowns.
    public func normalizedForCurrentTime(now: Date = Date()) -> AIProviderQuotaSnapshot {
        guard !windows.isEmpty else { return self }
        var changed = false
        let updatedWindows: [AIQuotaWindow] = windows.map { win in
            guard let resetAt = win.resetAt,
                  resetAt.timeIntervalSince(now) <= -60,
                  (observedAt ?? .distantPast) <= resetAt else {
                return win
            }
            changed = true
            return AIQuotaWindow(
                id: win.id,
                label: win.label,
                windowKind: win.windowKind,
                remainingPercent: 100.0,
                resetAt: nil,
                groupKey: win.groupKey,
                groupTitle: win.groupTitle
            )
        }
        guard changed else { return self }
        let dupPart: Int? = {
            guard let hashIdx = id.lastIndex(of: "#") else { return nil }
            return Int(id[id.index(after: hashIdx)...])
        }()
        return AIProviderQuotaSnapshot(
            provider: provider,
            accountLabel: accountLabel,
            planName: planName,
            windows: updatedWindows,
            usageSummary: usageSummary,
            resetCreditsAvailable: resetCreditsAvailable,
            observedAt: observedAt,
            statusText: statusText,
            isAvailable: isAvailable,
            duplicateIndex: dupPart,
            isSecondaryAccount: isSecondaryAccount
        )
    }
}

public enum MeonAIQuotaParser {
    @inline(__always)
    private static func safeRoundedInt(_ value: Double, clamp range: ClosedRange<Double> = -1_000_000_000...1_000_000_000) -> Int {
        guard value.isFinite else { return 0 }
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return Int(clamped.rounded())
    }

    public static func formatResetCountdown(resetAt: Date?, now: Date = Date()) -> String {
        guard let resetAt else { return "—" }
        let diff = resetAt.timeIntervalSince(now)
        guard diff.isFinite else { return "—" }
        if diff <= -60 { return "已重置" }
        if diff <= 0 { return "即将重置" }
        let seconds = Int(min(diff, Double(Int.max / 2)))
        if seconds <= 0 { return "即将重置" }
        let days = seconds / 86400
        let hours = (seconds % 86400) / 3600
        let minutes = (seconds % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(max(1, minutes))m"
    }

    public static func formatTokens(_ tokens: Int64) -> String {
        if tokens >= 1_000_000_000 {
            return String(format: "%.2fB", Double(tokens) / 1_000_000_000.0)
        }
        if tokens >= 1_000_000 {
            return String(format: "%.1fM", Double(tokens) / 1_000_000.0)
        }
        if tokens >= 1_000 {
            return String(format: "%.1fK", Double(tokens) / 1_000.0)
        }
        return "\(tokens)"
    }

    /// Parses `~/.gemini/antigravity/plugin_data/agy-powertools/quota-snapshots.json`,
    /// ordering entries by `observedAt` descending (newest active account first, deterministic key tie-break).
    public static func parseAntigravityQuotaSnapshots(data: Data, usageSummary: AIUsageSummary = .empty) -> [AIProviderQuotaSnapshot] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        var results: [AIProviderQuotaSnapshot] = []
        var seenBaseIDCounts: [String: Int] = [:]
        let sortedKeys = root.keys.sorted { lhs, rhs in
            let lObs = ((root[lhs] as? [String: Any])?["observedAt"] as? NSNumber)?.doubleValue ?? -Double.greatestFiniteMagnitude
            let rObs = ((root[rhs] as? [String: Any])?["observedAt"] as? NSNumber)?.doubleValue ?? -Double.greatestFiniteMagnitude
            if lObs != rObs { return lObs > rObs }
            return lhs < rhs
        }
        for key in sortedKeys {
            guard let entry = root[key] as? [String: Any] else { continue }
            let rawEmail = (entry["email"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let email = (rawEmail?.isEmpty == false) ? rawEmail! : key
            let observedAtMs = (entry["observedAt"] as? NSNumber)?.doubleValue
            let observedAt = observedAtMs.flatMap { $0.isFinite ? Date(timeIntervalSince1970: $0 / 1000.0) : nil }
            var windows: [AIQuotaWindow] = []
            let rawBuckets: [[String: Any]] = {
                if let direct = entry["buckets"] as? [[String: Any]], !direct.isEmpty {
                    return direct
                }
                if let groups = entry["groups"] as? [[String: Any]] {
                    var flattened: [[String: Any]] = []
                    for g in groups {
                        let gName = (g["displayName"] as? String) ?? ""
                        for var b in (g["buckets"] as? [[String: Any]] ?? []) {
                            if b["groupName"] == nil { b["groupName"] = gName }
                            flattened.append(b)
                        }
                    }
                    return flattened
                }
                return []
            }()

            for b in rawBuckets {
                guard let bucketId = b["bucketId"] as? String else { continue }
                let win = ((b["window"] as? String) == "weekly" || bucketId.lowercased().contains("weekly")) ? "weekly" : "5h"
                let rawPct = (b["remainingPercent"] as? NSNumber)?.doubleValue
                    ?? ((b["remainingFraction"] as? NSNumber).map { $0.doubleValue * 100.0 })
                    ?? 0
                let pct = rawPct.isFinite ? rawPct : 0
                let resetMs = (b["resetTimeMs"] as? NSNumber)?.doubleValue ?? (b["resetAt"] as? NSNumber)?.doubleValue
                let resetAt = resetMs.flatMap { ($0.isFinite && $0 > 0) ? Date(timeIntervalSince1970: $0 / 1000.0) : nil }
                let groupName = (b["groupName"] as? String) ?? ""
                let explicitKey = (b["groupKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let combinedLower = "\(groupName) \(bucketId) \(explicitKey ?? "")".lowercased()

                let resolvedGroup: (key: String, title: String) = {
                    if combinedLower.contains("argon") {
                        return ("argon", "Argon")
                    }
                    if combinedLower.contains("claude") || combinedLower.contains("gpt") || combinedLower.contains("openai") || combinedLower.contains("3p") {
                        return ("claude", "Claude/GPT")
                    }
                    if combinedLower.contains("gemini") {
                        return ("gemini", "Gemini")
                    }
                    let fallbackTitle = groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? bucketId : groupName
                    let fallbackKey = (explicitKey?.isEmpty == false) ? explicitKey! : fallbackTitle.lowercased()
                    return (fallbackKey, fallbackTitle)
                }()

                let winLabel = win == "weekly" ? "周限" : "5h"
                windows.append(AIQuotaWindow(
                    id: "\(email):\(bucketId)",
                    label: "\(resolvedGroup.title) \(winLabel)",
                    windowKind: win,
                    remainingPercent: pct,
                    resetAt: resetAt,
                    groupKey: resolvedGroup.key,
                    groupTitle: resolvedGroup.title
                ))
            }
            if !windows.isEmpty {
                let baseID = AIProviderQuotaSnapshot.makeID(provider: .antigravity, accountLabel: email)
                let dupIdx = seenBaseIDCounts[baseID, default: 0]
                seenBaseIDCounts[baseID] = dupIdx + 1
                let isPrimaryAccount = results.isEmpty
                results.append(AIProviderQuotaSnapshot(
                    provider: .antigravity,
                    accountLabel: email,
                    planName: nil,
                    windows: windows,
                    usageSummary: isPrimaryAccount ? usageSummary : .empty,
                    resetCreditsAvailable: nil,
                    observedAt: observedAt,
                    statusText: "已读取本地快照",
                    isAvailable: true,
                    duplicateIndex: dupIdx > 0 ? dupIdx : nil,
                    isSecondaryAccount: !isPrimaryAccount
                ))
            }
        }
        return results
    }

    /// Parses `~/.gemini/antigravity/plugin_data/agy-powertools/account-timeline.json` and returns
    /// the latest active signed-in Antigravity account email + switch timestamp (ms).
    public static func parseAntigravityActiveAccountTimeline(data: Data) -> (email: String, sinceMs: Double)? {
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return nil
        }
        var best: (email: String, sinceMs: Double)?
        for item in arr {
            guard let rawEmail = (item["email"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawEmail.isEmpty else { continue }
            let sinceMs = (item["sinceMs"] as? NSNumber)?.doubleValue ?? 0
            let safeSince = sinceMs.isFinite ? sinceMs : 0
            if let cur = best {
                if safeSince >= cur.sinceMs {
                    best = (rawEmail, safeSince)
                }
            } else {
                best = (rawEmail, safeSince)
            }
        }
        return best
    }

    /// Resolves the SINGLE currently active Antigravity account snapshot from `quota-snapshots.json`
    /// (which stores up to 32 historical offline accounts) and `account-timeline.json`, eliminating
    /// stale switched-away ghost accounts and alphabetical-order hijack.
    public static func resolveActiveAntigravitySnapshot(
        snapshotsData: Data?,
        timelineData: Data?,
        usageSummary: AIUsageSummary = .empty
    ) -> AIProviderQuotaSnapshot? {
        let allParsed: [AIProviderQuotaSnapshot] = snapshotsData
            .map { parseAntigravityQuotaSnapshots(data: $0, usageSummary: .empty) } ?? []
        let timelineActive = timelineData.flatMap { parseAntigravityActiveAccountTimeline(data: $0) }
        let newestSnap = allParsed.first

        func promoteToPrimary(_ snap: AIProviderQuotaSnapshot) -> AIProviderQuotaSnapshot {
            AIProviderQuotaSnapshot(
                provider: .antigravity,
                accountLabel: snap.accountLabel,
                planName: snap.planName,
                windows: snap.windows,
                usageSummary: usageSummary,
                resetCreditsAvailable: snap.resetCreditsAvailable,
                observedAt: snap.observedAt,
                statusText: snap.statusText,
                isAvailable: true,
                isSecondaryAccount: false
            )
        }

        if let tl = timelineActive {
            let tlLower = tl.email.lowercased()
            // If a different snapshot has an observedAt strictly after the timeline switch timestamp, prefer that fresher observation.
            if let newest = newestSnap,
               let newestObsMs = newest.observedAt.map({ $0.timeIntervalSince1970 * 1000.0 }),
               (newest.accountLabel?.lowercased() != tlLower),
               newestObsMs > tl.sinceMs + 1_000 {
                return promoteToPrimary(newest)
            }
            if let matched = allParsed.first(where: { $0.accountLabel?.lowercased() == tlLower }) {
                return promoteToPrimary(matched)
            }
            // Newly switched account whose first quota sample hasn't been flushed to quota-snapshots.json yet
            let switchedDate = tl.sinceMs > 0 ? Date(timeIntervalSince1970: tl.sinceMs / 1000.0) : nil
            return AIProviderQuotaSnapshot(
                provider: .antigravity,
                accountLabel: tl.email,
                windows: [],
                usageSummary: usageSummary,
                observedAt: switchedDate,
                statusText: "已切换账号 · 等待额度同步",
                isAvailable: true
            )
        }

        return newestSnap.map(promoteToPrimary)
    }

    /// Parses `~/.gemini/antigravity/plugin_data/agy-powertools/usage-history-cache.json`
    public static func parseAntigravityUsageHistory(data: Data, now: Date = Date(), calendar: Calendar = .current) -> AIUsageSummary {
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return .empty
        }
        let startOfToday = calendar.startOfDay(for: now)
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86400)
        let ninetyEightDaysAgo = calendar.date(byAdding: .day, value: -97, to: startOfToday) ?? startOfToday.addingTimeInterval(-97 * 86400)

        let dayFormatter = DateFormatter()
        dayFormatter.calendar = calendar
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.timeZone = calendar.timeZone
        dayFormatter.dateFormat = "yyyy-MM-dd"

        var dailyTotals: [String: Int64] = [:]
        var todayTokens: Int64 = 0
        var thirtyTokens: Int64 = 0
        var costUSD: Double = 0
        var count30d = 0

        for item in arr {
            guard let tsMs = (item["timestampMs"] as? NSNumber)?.doubleValue, tsMs.isFinite else { continue }
            let date = Date(timeIntervalSince1970: tsMs / 1000.0)
            let input = (item["inputTokens"] as? NSNumber)?.int64Value ?? 0
            let cacheRead = (item["cacheReadTokens"] as? NSNumber)?.int64Value ?? 0
            let output = (item["outputTokens"] as? NSNumber)?.int64Value ?? 0
            let total = input + cacheRead + output

            if date >= ninetyEightDaysAgo {
                let key = dayFormatter.string(from: date)
                dailyTotals[key, default: 0] += total
            }

            guard date >= thirtyDaysAgo else { continue }
            thirtyTokens += total
            count30d += 1
            if date >= startOfToday {
                todayTokens += total
            }
            // Conservative blended estimate per token when model-specific price isn't stored
            let estInputCost = Double(input) * 1.25 / 1_000_000.0
            let estCacheCost = Double(cacheRead) * 0.125 / 1_000_000.0
            let estOutputCost = Double(output) * 5.0 / 1_000_000.0
            costUSD += estInputCost + estCacheCost + estOutputCost
        }

        var history: [AIDailyTokenBucket] = []
        history.reserveCapacity(98)
        for offset in stride(from: 97, through: 0, by: -1) {
            if let day = calendar.date(byAdding: .day, value: -offset, to: startOfToday) {
                let key = dayFormatter.string(from: day)
                history.append(AIDailyTokenBucket(dayKey: key, tokens: dailyTotals[key] ?? 0))
            }
        }

        return AIUsageSummary(
            todayTokens: todayTokens,
            thirtyDayTokens: thirtyTokens,
            estimatedCostUSD30d: costUSD,
            requestCount30d: count30d,
            dailyHistory: history
        )
    }

    /// Parses latest `token_count` / `rate_limits` event lines from a Codex rollout `.jsonl`.
    public static func parseCodexSessionTelemetry(
        jsonlText: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> AIProviderQuotaSnapshot? {
        let lines = jsonlText.split(whereSeparator: \.isNewline)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        var latestTotalTokens: Int64 = 0
        var planType: String?
        var windows: [AIQuotaWindow] = []
        var creditsBalance: Int?
        var observedAt: Date?

        for rawLine in lines.reversed() {
            guard rawLine.contains("token_count") || rawLine.contains("rate_limits"),
                  let data = rawLine.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let payload = obj["payload"] as? [String: Any] else { continue }

            if let tsStr = obj["timestamp"] as? String {
                observedAt = MeonAgentActivityParser.parseISO8601Fast(tsStr)
                    ?? iso.date(from: tsStr)
            }
            if let info = payload["info"] as? [String: Any],
               let total = info["total_token_usage"] as? [String: Any] {
                latestTotalTokens = (total["total_tokens"] as? NSNumber)?.int64Value ?? 0
            }
            if let rl = payload["rate_limits"] as? [String: Any] {
                planType = rl["plan_type"] as? String
                if let secondary = rl["secondary"] as? [String: Any] {
                    let rawUsed = (secondary["used_percent"] as? NSNumber)?.doubleValue ?? 0
                    let usedPct = rawUsed.isFinite ? rawUsed : 0
                    let resetAtSec = (secondary["resets_at"] as? NSNumber)?.doubleValue
                    windows.append(AIQuotaWindow(
                        id: "codex:weekly",
                        label: "Codex 周限",
                        windowKind: "weekly",
                        remainingPercent: 100.0 - usedPct,
                        resetAt: resetAtSec.flatMap { $0.isFinite ? Date(timeIntervalSince1970: $0) : nil }
                    ))
                }
                if let primary = rl["primary"] as? [String: Any] {
                    let rawUsed = (primary["used_percent"] as? NSNumber)?.doubleValue ?? 0
                    let usedPct = rawUsed.isFinite ? rawUsed : 0
                    let resetAtSec = (primary["resets_at"] as? NSNumber)?.doubleValue
                    windows.append(AIQuotaWindow(
                        id: "codex:5h",
                        label: "Codex 5h",
                        windowKind: "5h",
                        remainingPercent: 100.0 - usedPct,
                        resetAt: resetAtSec.flatMap { $0.isFinite ? Date(timeIntervalSince1970: $0) : nil }
                    ))
                }
                if let credits = rl["credits"] as? [String: Any],
                   let balStr = credits["balance"] as? String,
                   let balInt = Int(balStr), balInt > 0 {
                    creditsBalance = balInt
                }
                break
            }
        }

        guard observedAt != nil || !windows.isEmpty else { return nil }
        let startOfToday = calendar.startOfDay(for: now)
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday.addingTimeInterval(86400)
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86400)

        let isToday: Bool
        let isWithin30d: Bool
        if let obs = observedAt {
            isToday = obs >= startOfToday && obs < endOfToday
            isWithin30d = obs >= thirtyDaysAgo && obs <= endOfToday
        } else {
            isToday = false
            isWithin30d = false
        }
        let todayTokens: Int64 = isToday ? latestTotalTokens : 0
        let month30dTokens: Int64 = isWithin30d ? latestTotalTokens : 0
        let requestCount30d: Int = (isWithin30d && latestTotalTokens > 0) ? 1 : 0
        let summary = AIUsageSummary(
            todayTokens: todayTokens,
            thirtyDayTokens: month30dTokens,
            estimatedCostUSD30d: 0,
            requestCount30d: requestCount30d
        )
        let status = windows.isEmpty
            ? "已同步会话用量（当前无实时限额字段）"
            : "已同步 Codex 限额"
        return AIProviderQuotaSnapshot(
            provider: .codex,
            accountLabel: nil,
            planName: planType?.capitalized,
            windows: windows,
            usageSummary: summary,
            resetCreditsAvailable: creditsBalance,
            observedAt: observedAt,
            statusText: status,
            isAvailable: true
        )
    }

    /// Parses OpenAI's official Codex OAuth usage endpoint (`GET https://chatgpt.com/backend-api/wham/usage`).
    public static func parseCodexWhamUsageResponse(
        data: Data,
        accountLabel: String? = nil,
        now: Date = Date()
    ) -> AIProviderQuotaSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let planName: String? = {
            guard let raw = (root["plan_type"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else { return nil }
            return raw.capitalized
        }()

        var windows: [AIQuotaWindow] = []
        if let rl = root["rate_limit"] as? [String: Any] {
            let limitReached = (rl["limit_reached"] as? Bool) ?? false
            let candidatePairs: [(key: String, dict: [String: Any])] = [
                ("secondary_window", rl["secondary_window"] as? [String: Any]),
                ("primary_window", rl["primary_window"] as? [String: Any]),
            ].compactMap { pair in
                guard let d = pair.1 else { return nil }
                return (pair.0, d)
            }

            for (key, winDict) in candidatePairs {
                let rawUsed: Double? = {
                    if let u = (winDict["used_percent"] as? NSNumber)?.doubleValue, u.isFinite {
                        return u
                    }
                    if let r = (winDict["remaining_percent"] as? NSNumber)?.doubleValue, r.isFinite {
                        return 100.0 - r
                    }
                    return limitReached ? 100.0 : nil
                }()
                guard let usedPct = rawUsed else { continue }
                let remaining = max(0.0, min(100.0, 100.0 - usedPct))

                let limitSec = (winDict["limit_window_seconds"] as? NSNumber)?.doubleValue ?? 0
                let resetAfterSec = (winDict["reset_after_seconds"] as? NSNumber)?.doubleValue ?? -1
                let isWeekly = limitSec >= 86_400 || (limitSec <= 0 && key == "secondary_window")
                let kind = isWeekly ? "weekly" : "5h"
                let label = isWeekly ? "Codex 周限" : "Codex 5h"

                // When used_percent == 0 and reset_after_seconds equals the full window duration,
                // no rolling window has started yet; avoid displaying a static 5h countdown.
                let isUnstartedWindow = usedPct <= 0.0001 && limitSec > 0 && resetAfterSec >= (limitSec - 5.0)
                let resetAt: Date? = {
                    guard !isUnstartedWindow else { return nil }
                    if let ts = (winDict["reset_at"] as? NSNumber)?.doubleValue, ts.isFinite, ts > 0 {
                        return Date(timeIntervalSince1970: ts)
                    }
                    if resetAfterSec.isFinite, resetAfterSec > 0 {
                        return now.addingTimeInterval(resetAfterSec)
                    }
                    return nil
                }()

                if !windows.contains(where: { $0.windowKind == kind }) {
                    windows.append(AIQuotaWindow(
                        id: "codex:\(kind)",
                        label: label,
                        windowKind: kind,
                        remainingPercent: remaining,
                        resetAt: resetAt
                    ))
                }
            }
        }

        windows.sort { lhs, rhs in
            let lRank = lhs.windowKind == "weekly" ? 0 : 1
            let rRank = rhs.windowKind == "weekly" ? 0 : 1
            return lRank < rRank
        }

        var creditsBalance: Int?
        if let credits = root["credits"] as? [String: Any] {
            if let balStr = credits["balance"] as? String,
               let balVal = Double(balStr), balVal.isFinite, balVal > 0 {
                creditsBalance = Int(balVal.rounded())
            } else if let balNum = (credits["balance"] as? NSNumber)?.doubleValue,
                      balNum.isFinite, balNum > 0 {
                creditsBalance = Int(balNum.rounded())
            }
        }

        guard !windows.isEmpty || planName != nil else {
            return nil
        }

        return AIProviderQuotaSnapshot(
            provider: .codex,
            accountLabel: accountLabel,
            planName: planName,
            windows: windows,
            usageSummary: .empty,
            resetCreditsAvailable: creditsBalance,
            observedAt: now,
            statusText: windows.isEmpty ? "本地用量监测" : "已同步 Codex 实时限额",
            isAvailable: true
        )
    }

    /// Parses QuotaView's synced Codex usage & quota cache (`codex-usage-cache.json`).
    /// Timestamps in this cache use Apple ReferenceDate (seconds since 2001-01-01).
    public static func parseQuotaViewCodexUsageCache(
        data: Data,
        accountLabel: String? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> AIProviderQuotaSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let quotasMap = root["quotas"] as? [String: [String: Any]] ?? [:]
        let accountsMap = root["accounts"] as? [String: [String: Any]] ?? [:]

        // Pick the most recently updated quota record
        let pickedQuota: (key: String, value: [String: Any])? = quotasMap.max { lhs, rhs in
            let lt = (lhs.value["lastUpdatedAt"] as? NSNumber)?.doubleValue ?? -Double.greatestFiniteMagnitude
            let rt = (rhs.value["lastUpdatedAt"] as? NSNumber)?.doubleValue ?? -Double.greatestFiniteMagnitude
            return lt < rt
        }

        var planName: String?
        var observedAt: Date?
        var windows: [AIQuotaWindow] = []

        if let qEntry = pickedQuota?.value {
            if let pt = (qEntry["planType"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !pt.isEmpty {
                planName = pt.capitalized
            }
            if let tsRef = (qEntry["lastUpdatedAt"] as? NSNumber)?.doubleValue, tsRef.isFinite {
                observedAt = Date(timeIntervalSinceReferenceDate: tsRef)
            }

            let rawWindows = qEntry["quotaWindows"] as? [[String: Any]] ?? []
            for item in rawWindows {
                let mins = (item["windowDurationMinutes"] as? NSNumber)?.intValue ?? 0
                let rem: Double? = {
                    if let r = (item["remainingPercent"] as? NSNumber)?.doubleValue, r.isFinite { return r }
                    if let u = (item["usedPercent"] as? NSNumber)?.doubleValue, u.isFinite { return 100.0 - u }
                    return nil
                }()
                guard let remainingPercent = rem else { continue }
                let resetAt = (item["resetsAt"] as? NSNumber).flatMap {
                    $0.doubleValue.isFinite ? Date(timeIntervalSinceReferenceDate: $0.doubleValue) : nil
                }

                let winID = (item["id"] as? String) ?? ""
                let isWeekly = mins >= 1440 || winID.lowercased().contains("secondary") || winID.lowercased().contains("week")
                let kind = isWeekly ? "weekly" : "5h"
                let label = isWeekly ? "Codex 周限" : "Codex 5h"
                if !windows.contains(where: { $0.windowKind == kind }) {
                    windows.append(AIQuotaWindow(
                        id: "codex:\(kind)",
                        label: label,
                        windowKind: kind,
                        remainingPercent: remainingPercent,
                        resetAt: resetAt
                    ))
                }
            }

            if windows.isEmpty,
               let topRem = (qEntry["remainingPercent"] as? NSNumber)?.doubleValue
                    ?? (qEntry["usedPercent"] as? NSNumber).map({ 100.0 - $0.doubleValue }),
               topRem.isFinite {
                let mins = (qEntry["windowDurationMinutes"] as? NSNumber)?.intValue ?? 300
                let isWeekly = mins >= 1440
                let kind = isWeekly ? "weekly" : "5h"
                let label = isWeekly ? "Codex 周限" : "Codex 5h"
                let resetAt = (qEntry["resetsAt"] as? NSNumber).flatMap {
                    $0.doubleValue.isFinite ? Date(timeIntervalSinceReferenceDate: $0.doubleValue) : nil
                }
                windows.append(AIQuotaWindow(
                    id: "codex:\(kind)",
                    label: label,
                    windowKind: kind,
                    remainingPercent: topRem,
                    resetAt: resetAt
                ))
            }
        }

        // Keep weekly before 5h to match Antigravity layout
        windows.sort { lhs, rhs in
            let lRank = lhs.windowKind == "weekly" ? 0 : 1
            let rRank = rhs.windowKind == "weekly" ? 0 : 1
            return lRank < rRank
        }

        // QuotaView stores `days[].date` at UTC midnight (`00:00:00Z`).
        // Decode bucket keys strictly in UTC so negative-UTC local timezones never shift buckets back 1 day.
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let utcDayFormatter = DateFormatter()
        utcDayFormatter.calendar = utcCalendar
        utcDayFormatter.locale = Locale(identifier: "en_US_POSIX")
        utcDayFormatter.timeZone = utcCalendar.timeZone
        utcDayFormatter.dateFormat = "yyyy-MM-dd"

        let startOfToday = calendar.startOfDay(for: now)
        let thirtyDaysAgoDay = calendar.date(byAdding: .day, value: -30, to: startOfToday) ?? startOfToday.addingTimeInterval(-30 * 86400)
        let ninetyEightDaysAgoDay = calendar.date(byAdding: .day, value: -97, to: startOfToday) ?? startOfToday.addingTimeInterval(-97 * 86400)

        let localDayFormatter = DateFormatter()
        localDayFormatter.calendar = calendar
        localDayFormatter.locale = Locale(identifier: "en_US_POSIX")
        localDayFormatter.timeZone = calendar.timeZone
        localDayFormatter.dateFormat = "yyyy-MM-dd"

        let todayKey = localDayFormatter.string(from: startOfToday)
        let thirtyDaysAgoKey = localDayFormatter.string(from: thirtyDaysAgoDay)
        let ninetyEightDaysAgoKey = localDayFormatter.string(from: ninetyEightDaysAgoDay)

        let targetAccounts: [[String: Any]] = {
            if let k = pickedQuota?.key, let matched = accountsMap[k] {
                return [matched]
            }
            return Array(accountsMap.values)
        }()

        var dailyTotals: [String: Int64] = [:]
        var todayTokens: Int64 = 0
        var thirtyTokens: Int64 = 0
        var activeDaysSet30d = Set<String>()

        for acct in targetAccounts {
            let days = acct["days"] as? [[String: Any]] ?? []
            for entry in days {
                guard let tsRef = (entry["date"] as? NSNumber)?.doubleValue, tsRef.isFinite else { continue }
                let date = Date(timeIntervalSinceReferenceDate: tsRef)
                let tokens = (entry["tokens"] as? NSNumber)?.int64Value
                    ?? (entry["totalTokens"] as? NSNumber)?.int64Value
                    ?? 0
                guard tokens > 0 else { continue }
                let entryKey = utcDayFormatter.string(from: date)
                if entryKey >= ninetyEightDaysAgoKey && entryKey <= todayKey {
                    dailyTotals[entryKey, default: 0] += tokens
                }
                if entryKey >= thirtyDaysAgoKey && entryKey <= todayKey {
                    thirtyTokens += tokens
                    activeDaysSet30d.insert(entryKey)
                }
                if entryKey == todayKey {
                    todayTokens += tokens
                }
            }
        }

        var history: [AIDailyTokenBucket] = []
        history.reserveCapacity(98)
        for offset in stride(from: 97, through: 0, by: -1) {
            if let day = calendar.date(byAdding: .day, value: -offset, to: startOfToday) {
                let key = localDayFormatter.string(from: day)
                history.append(AIDailyTokenBucket(dayKey: key, tokens: dailyTotals[key] ?? 0))
            }
        }

        let summary = AIUsageSummary(
            todayTokens: todayTokens,
            thirtyDayTokens: thirtyTokens,
            estimatedCostUSD30d: 0,
            requestCount30d: activeDaysSet30d.count,
            dailyHistory: history
        )

        guard !windows.isEmpty || thirtyTokens > 0 || todayTokens > 0 || observedAt != nil else {
            return nil
        }

        return AIProviderQuotaSnapshot(
            provider: .codex,
            accountLabel: accountLabel,
            planName: planName,
            windows: windows,
            usageSummary: summary,
            resetCreditsAvailable: nil,
            observedAt: observedAt,
            statusText: windows.isEmpty ? "本地用量监测" : "已同步 Codex 限额",
            isAvailable: !windows.isEmpty || thirtyTokens > 0 || todayTokens > 0
        )
    }

    /// Parses a DeepSeek Harness projected session cache file (`~/.dsh/storages/session_projcache/sessions/<id>.json`).
    public static func parseDSHProjectedSessionUsage(data: Data) -> (observedAt: Date?, totalTokens: Int64)? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let record = root["record"] as? [String: Any] else {
            return nil
        }
        let identity = record["identity"] as? [String: Any]
        let rows = record["rows"] as? [String: Any]

        let totals = (((rows?["tokenUsage"] as? [String: Any])?["val"] as? [String: Any])?["totals"] as? [String: Any])
        let uncachedIn = (totals?["uncachedInputTokens"] as? NSNumber)?.int64Value ?? 0
        let output = (totals?["outputTokens"] as? NSNumber)?.int64Value ?? 0
        let cacheRead = (totals?["cacheReadTokens"] as? NSNumber)?.int64Value ?? 0
        let cacheWrite = (totals?["cacheWriteTokens"] as? NSNumber)?.int64Value ?? 0
        let total = max(0, uncachedIn) + max(0, output) + max(0, cacheRead) + max(0, cacheWrite)

        let timeCtx = ((rows?["timeContext"] as? [String: Any])?["val"] as? [String: Any])
        let listMeta = ((rows?["sessionListMetadata"] as? [String: Any])?["val"] as? [String: Any])
        let tsMs = (timeCtx?["lastMessageTime"] as? NSNumber)?.doubleValue
            ?? (listMeta?["lastPromptAt"] as? NSNumber)?.doubleValue
            ?? (identity?["createdAt"] as? NSNumber)?.doubleValue
        let observedAt = tsMs.flatMap { ($0.isFinite && $0 > 0) ? Date(timeIntervalSince1970: $0 / 1000.0) : nil }

        return (observedAt: observedAt, totalTokens: total)
    }
}

public enum MeonAIQuotaFilter {
    /// Returns all user-enabled & locally connected (installed / has quota or usage data / currently running)
    /// Agent snapshots for the AI Usage popover, keeping the configured `primaryProvider` first even when offline.
    public static func visibleConnectedSnapshots(
        all: [AIProviderQuotaSnapshot],
        runningProviders: Set<AIProviderKind>,
        primaryProvider: AIProviderKind,
        enabledProviders: Set<AIProviderKind>? = nil
    ) -> [AIProviderQuotaSnapshot] {
        let connected = all.filter { snap in
            let isEnabled = enabledProviders?.contains(snap.provider) ?? true
            let isConnectedOrRunning = snap.isAvailable || runningProviders.contains(snap.provider)
            return isEnabled && isConnectedOrRunning
        }
        return sortSnapshots(connected, primaryProvider: primaryProvider)
    }

    public static func visibleRunningSnapshots(
        all: [AIProviderQuotaSnapshot],
        runningProviders: Set<AIProviderKind>,
        primaryProvider: AIProviderKind,
        enabledProviders: Set<AIProviderKind>? = nil
    ) -> [AIProviderQuotaSnapshot] {
        let running = all.filter { snap in
            runningProviders.contains(snap.provider) && (enabledProviders?.contains(snap.provider) ?? true)
        }
        return sortSnapshots(running, primaryProvider: primaryProvider)
    }

    private static func sortSnapshots(
        _ list: [AIProviderQuotaSnapshot],
        primaryProvider: AIProviderKind
    ) -> [AIProviderQuotaSnapshot] {
        list.sorted { lhs, rhs in
            let lhsPrimary = lhs.provider == primaryProvider
            let rhsPrimary = rhs.provider == primaryProvider
            if lhsPrimary != rhsPrimary { return lhsPrimary }
            let lhsHasWin = !lhs.windows.isEmpty
            let rhsHasWin = !rhs.windows.isEmpty
            if lhsHasWin != rhsHasWin { return lhsHasWin }
            let lhsHasUsage = lhs.usageSummary.thirtyDayTokens > 0 || lhs.usageSummary.todayTokens > 0
            let rhsHasUsage = rhs.usageSummary.thirtyDayTokens > 0 || rhs.usageSummary.todayTokens > 0
            if lhsHasUsage != rhsHasUsage { return lhsHasUsage }
            if lhs.isAvailable != rhs.isAvailable { return lhs.isAvailable }
            if lhs.provider != rhs.provider {
                return lhs.provider.displayName < rhs.provider.displayName
            }
            if lhs.isSecondaryAccount != rhs.isSecondaryAccount {
                return !lhs.isSecondaryAccount
            }
            return lhs.id < rhs.id
        }
    }
}

public struct MeonQuotaTileVisual: Equatable, Hashable, Sendable {
    public enum PaletteTier: String, Equatable, Hashable, Sendable {
        case healthy
        case warning
        case critical
        case tokenOnly
        case idle
    }

    public let provider: AIProviderKind
    public let tier: PaletteTier
    public let fillFraction: Double
    public let primaryText: String
    public let secondaryText: String
    public let motionSpeed: Float
    public let cacheKey: String

    public init(
        provider: AIProviderKind,
        tier: PaletteTier,
        fillFraction: Double,
        primaryText: String,
        secondaryText: String,
        motionSpeed: Float,
        cacheKey: String
    ) {
        self.provider = provider
        self.tier = tier
        self.fillFraction = fillFraction
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.motionSpeed = motionSpeed
        self.cacheKey = cacheKey
    }

    public static func from(
        snapshot: AIProviderQuotaSnapshot?,
        fallbackProvider: AIProviderKind,
        now: Date = Date()
    ) -> MeonQuotaTileVisual {
        let provider = snapshot?.provider ?? fallbackProvider
        let primaryWindows = snapshot?.primaryQuotaWindows ?? []

        let mostConstrainedWindow: AIQuotaWindow? = primaryWindows.min { lhs, rhs in
            if abs(lhs.remainingPercent - rhs.remainingPercent) > 0.001 {
                return lhs.remainingPercent < rhs.remainingPercent
            }
            return lhs.windowKind == "5h" && rhs.windowKind != "5h"
        }

        if let main = mostConstrainedWindow {
            let safeRemaining = main.remainingPercent.isFinite ? main.remainingPercent : 0
            let pct = max(0.0, min(100.0, safeRemaining))
            let tier: PaletteTier = {
                if pct <= 15.0 { return .critical }
                if pct < 50.0 { return .warning }
                return .healthy
            }()
            let rawFill = pct / 100.0
            let fillFraction = max(0.10, min(0.94, rawFill))
            let fillBucket = Int((fillFraction * 50.0).rounded())

            let secondaryText: String = {
                if let resetAt = main.resetAt {
                    let rawSecs = resetAt.timeIntervalSince(now)
                    if rawSecs.isFinite, rawSecs > 0 {
                        let secs = Int(min(rawSecs, Double(Int.max / 2)))
                        if secs >= 86_400 { return "\(secs / 86_400)d" }
                        if secs >= 3_600 { return "\(secs / 3_600)h" }
                        if secs >= 60 { return "\(secs / 60)m" }
                        return "<1m"
                    }
                }
                if main.windowKind == "5h", let weekly = snapshot?.primaryWeekly {
                    let safeWeekly = weekly.remainingPercent.isFinite ? weekly.remainingPercent : 0
                    return "周\(Int(max(0.0, min(100.0, safeWeekly)).rounded()))%"
                }
                return provider.shortLabel
            }()

            let motionSpeed: Float = {
                switch tier {
                case .critical: return 1.08
                case .warning: return 0.86
                case .healthy: return 0.62
                case .tokenOnly: return 0.56
                case .idle: return 0.42
                }
            }()

            return MeonQuotaTileVisual(
                provider: provider,
                tier: tier,
                fillFraction: fillFraction,
                primaryText: "\(Int(pct.rounded()))%",
                secondaryText: secondaryText,
                motionSpeed: motionSpeed,
                cacheKey: "\(tier.rawValue)-\(fillBucket)"
            )
        }

        if let today = snapshot?.usageSummary.todayTokens, today > 0 {
            return MeonQuotaTileVisual(
                provider: provider,
                tier: .tokenOnly,
                fillFraction: 0.58,
                primaryText: compactTileTokens(today),
                secondaryText: "今日",
                motionSpeed: 0.56,
                cacheKey: "tokenOnly-29"
            )
        }

        if let month30 = snapshot?.usageSummary.thirtyDayTokens, month30 > 0 {
            return MeonQuotaTileVisual(
                provider: provider,
                tier: .tokenOnly,
                fillFraction: 0.46,
                primaryText: compactTileTokens(month30),
                secondaryText: "30天",
                motionSpeed: 0.52,
                cacheKey: "tokenOnly-23"
            )
        }

        return MeonQuotaTileVisual(
            provider: provider,
            tier: .idle,
            fillFraction: 0.24,
            primaryText: "--",
            secondaryText: provider.shortLabel,
            motionSpeed: 0.42,
            cacheKey: "idle-12"
        )
    }

    private static func compactTileTokens(_ tokens: Int64) -> String {
        if tokens >= 1_000_000_000 {
            return String(format: "%.1fB", Double(tokens) / 1_000_000_000.0)
        }
        if tokens >= 10_000_000 {
            return "\(Int((Double(tokens) / 1_000_000.0).rounded()))M"
        }
        if tokens >= 1_000_000 {
            return String(format: "%.1fM", Double(tokens) / 1_000_000.0)
        }
        if tokens >= 1_000 {
            return "\(Int((Double(tokens) / 1_000.0).rounded()))K"
        }
        return "\(tokens)"
    }
}

// MARK: - Watch Telemetry Snapshot Export (Zero-Secret Desensitized Payload)

public struct MeonWatchPoolItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let fiveHourPercent: Double?
    public let fiveHourResetEpochMs: Int64?
    public let weeklyPercent: Double?
    public let weeklyResetEpochMs: Int64?
    public let bottleneckPercent: Double

    public init(
        id: String,
        title: String,
        fiveHourPercent: Double?,
        fiveHourResetEpochMs: Int64?,
        weeklyPercent: Double?,
        weeklyResetEpochMs: Int64?,
        bottleneckPercent: Double
    ) {
        self.id = id
        self.title = title
        self.fiveHourPercent = fiveHourPercent
        self.fiveHourResetEpochMs = fiveHourResetEpochMs
        self.weeklyPercent = weeklyPercent
        self.weeklyResetEpochMs = weeklyResetEpochMs
        self.bottleneckPercent = bottleneckPercent
    }
}

public struct MeonWatchProviderQuota: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let providerId: String
    public let shortLabel: String
    public let displayName: String
    public let accountHint: String?
    public let planName: String?
    public let isPrimary: Bool
    public let isRunning: Bool
    public let tier: String // healthy | warning | critical | tokenOnly | idle
    public let primaryDisplayText: String
    public let secondaryDisplayText: String
    public let bottleneckPercent: Double?
    public let bottleneckWindowKind: String?
    public let bottleneckResetEpochMs: Int64?
    public let fiveHourPercent: Double?
    public let fiveHourResetEpochMs: Int64?
    public let weeklyPercent: Double?
    public let weeklyResetEpochMs: Int64?
    public let paceStatus: String?
    public let paceText: String?
    public let projectionText: String?
    public let budgetText: String?
    public let resetCredits: Int?
    public let todayTokens: Int64
    public let thirtyDayTokens: Int64
    public let costUSD30d: Double
    public let statusText: String
    public let pools: [MeonWatchPoolItem]

    public init(
        id: String,
        providerId: String,
        shortLabel: String,
        displayName: String,
        accountHint: String?,
        planName: String?,
        isPrimary: Bool,
        isRunning: Bool,
        tier: String,
        primaryDisplayText: String,
        secondaryDisplayText: String,
        bottleneckPercent: Double?,
        bottleneckWindowKind: String?,
        bottleneckResetEpochMs: Int64?,
        fiveHourPercent: Double?,
        fiveHourResetEpochMs: Int64?,
        weeklyPercent: Double?,
        weeklyResetEpochMs: Int64?,
        paceStatus: String?,
        paceText: String?,
        projectionText: String?,
        budgetText: String?,
        resetCredits: Int?,
        todayTokens: Int64,
        thirtyDayTokens: Int64,
        costUSD30d: Double,
        statusText: String,
        pools: [MeonWatchPoolItem]
    ) {
        self.id = id
        self.providerId = providerId
        self.shortLabel = shortLabel
        self.displayName = displayName
        self.accountHint = accountHint
        self.planName = planName
        self.isPrimary = isPrimary
        self.isRunning = isRunning
        self.tier = tier
        self.primaryDisplayText = primaryDisplayText
        self.secondaryDisplayText = secondaryDisplayText
        self.bottleneckPercent = bottleneckPercent
        self.bottleneckWindowKind = bottleneckWindowKind
        self.bottleneckResetEpochMs = bottleneckResetEpochMs
        self.fiveHourPercent = fiveHourPercent
        self.fiveHourResetEpochMs = fiveHourResetEpochMs
        self.weeklyPercent = weeklyPercent
        self.weeklyResetEpochMs = weeklyResetEpochMs
        self.paceStatus = paceStatus
        self.paceText = paceText
        self.projectionText = projectionText
        self.budgetText = budgetText
        self.resetCredits = resetCredits
        self.todayTokens = todayTokens
        self.thirtyDayTokens = thirtyDayTokens
        self.costUSD30d = costUSD30d
        self.statusText = statusText
        self.pools = pools
    }
}

public struct MeonWatchActiveTask: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let providerId: String
    public let providerShort: String
    public let providerName: String
    public let title: String
    public let state: String
    public let stateLabel: String
    public let needsAttention: Bool
    public let updatedAtEpochMs: Int64

    public init(
        id: String,
        providerId: String,
        providerShort: String,
        providerName: String,
        title: String,
        state: String,
        stateLabel: String,
        needsAttention: Bool,
        updatedAtEpochMs: Int64
    ) {
        self.id = id
        self.providerId = providerId
        self.providerShort = providerShort
        self.providerName = providerName
        self.title = title
        self.state = state
        self.stateLabel = stateLabel
        self.needsAttention = needsAttention
        self.updatedAtEpochMs = updatedAtEpochMs
    }
}

public struct MeonWatchQuotaPayload: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let generatedAtEpochMs: Int64
    public let hostName: String
    public let primaryProviderId: String
    public let aggregateTodayTokens: Int64
    public let aggregateThirtyDayTokens: Int64
    public let aggregateCostUSD30d: Double
    public let activeTaskCount: Int
    public let attentionTaskCount: Int
    public let activeTasks: [MeonWatchActiveTask]
    public let providers: [MeonWatchProviderQuota]

    public init(
        schemaVersion: Int = 1,
        generatedAtEpochMs: Int64,
        hostName: String,
        primaryProviderId: String,
        aggregateTodayTokens: Int64,
        aggregateThirtyDayTokens: Int64,
        aggregateCostUSD30d: Double,
        activeTaskCount: Int,
        attentionTaskCount: Int,
        activeTasks: [MeonWatchActiveTask],
        providers: [MeonWatchProviderQuota]
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAtEpochMs = generatedAtEpochMs
        self.hostName = hostName
        self.primaryProviderId = primaryProviderId
        self.aggregateTodayTokens = aggregateTodayTokens
        self.aggregateThirtyDayTokens = aggregateThirtyDayTokens
        self.aggregateCostUSD30d = aggregateCostUSD30d
        self.activeTaskCount = activeTaskCount
        self.attentionTaskCount = attentionTaskCount
        self.activeTasks = activeTasks
        self.providers = providers
    }

    public static func sanitizeAccountHint(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let prefix = trimmed.split(separator: "@").first.map(String.init) ?? trimmed
        let clean = String(prefix.prefix(14))
        return clean.isEmpty ? nil : clean
    }

    public static func sanitizeIdentifier(_ raw: String) -> String {
        raw.split(separator: ":", omittingEmptySubsequences: false)
            .map { part in
                let text = String(part)
                guard text.contains("@"), let local = text.split(separator: "@").first else {
                    return text
                }
                return String(local.prefix(14))
            }
            .joined(separator: ":")
    }

    public static func build(
        visibleSnapshots: [AIProviderQuotaSnapshot],
        allEnabledSnapshots: [AIProviderQuotaSnapshot],
        primaryProvider: AIProviderKind,
        runningProviders: Set<AIProviderKind>,
        aggregateTodayTokens: Int64,
        aggregateThirtyDayTokens: Int64,
        aggregateCostUSD30d: Double,
        sessions: [AgentSessionItem],
        hostName: String,
        now: Date = Date()
    ) -> MeonWatchQuotaPayload {
        var ordered: [AIProviderQuotaSnapshot] = []
        var seenIDs = Set<String>()
        for snap in visibleSnapshots where seenIDs.insert(snap.id).inserted {
            ordered.append(snap)
        }
        for snap in allEnabledSnapshots where seenIDs.insert(snap.id).inserted {
            let hasSignal = !snap.windows.isEmpty
                || snap.usageSummary.todayTokens > 0
                || snap.usageSummary.thirtyDayTokens > 0
                || runningProviders.contains(snap.provider)
            if snap.isAvailable && hasSignal {
                ordered.append(snap)
            }
        }

        let providerCounts = Dictionary(grouping: ordered, by: \.provider).mapValues(\.count)
        let heroID = ordered.first(where: { $0.provider == primaryProvider && !$0.isSecondaryAccount })?.id
            ?? ordered.first?.id

        let providerItems: [MeonWatchProviderQuota] = ordered.map { rawSnap in
            let snap = rawSnap.normalizedForCurrentTime(now: now)
            let tile = snap.quotaTileVisual(now: now)
            let primaryPool = snap.primaryQuotaWindows
            let fiveH = primaryPool.first(where: { $0.windowKind == "5h" })
            let weekly = primaryPool.first(where: { $0.windowKind == "weekly" })
            let bottleneck = primaryPool.min { lhs, rhs in
                if abs(lhs.remainingPercent - rhs.remainingPercent) > 0.001 {
                    return lhs.remainingPercent < rhs.remainingPercent
                }
                return lhs.windowKind == "5h" && rhs.windowKind != "5h"
            }
            let pace = weekly?.weeklyPace(now: now)

            let pools: [MeonWatchPoolItem] = snap.quotaModelGroups.compactMap { grp in
                guard let b = grp.bottleneckWindow else { return nil }
                let fh = grp.fiveHourWindow
                let wk = grp.weeklyWindow
                let title = (grp.title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                    ?? snap.provider.displayName
                return MeonWatchPoolItem(
                    id: sanitizeIdentifier(grp.id),
                    title: title,
                    fiveHourPercent: fh?.remainingPercent,
                    fiveHourResetEpochMs: fh?.resetAt.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) },
                    weeklyPercent: wk?.remainingPercent,
                    weeklyResetEpochMs: wk?.resetAt.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) },
                    bottleneckPercent: b.remainingPercent
                )
            }

            let showAccountHint = (providerCounts[snap.provider] ?? 0) > 1
            return MeonWatchProviderQuota(
                id: sanitizeIdentifier(snap.id),
                providerId: snap.provider.rawValue,
                shortLabel: snap.provider.shortLabel,
                displayName: snap.provider.displayName,
                accountHint: showAccountHint ? sanitizeAccountHint(snap.accountLabel) : nil,
                planName: snap.planName,
                isPrimary: snap.id == heroID,
                isRunning: runningProviders.contains(snap.provider),
                tier: tile.tier.rawValue,
                primaryDisplayText: tile.primaryText,
                secondaryDisplayText: tile.secondaryText,
                bottleneckPercent: bottleneck?.remainingPercent,
                bottleneckWindowKind: bottleneck?.windowKind,
                bottleneckResetEpochMs: bottleneck?.resetAt.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) },
                fiveHourPercent: fiveH?.remainingPercent,
                fiveHourResetEpochMs: fiveH?.resetAt.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) },
                weeklyPercent: weekly?.remainingPercent,
                weeklyResetEpochMs: weekly?.resetAt.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) },
                paceStatus: pace?.status.rawValue,
                paceText: pace?.balanceText,
                projectionText: pace?.projectionText,
                budgetText: pace?.budgetText,
                resetCredits: snap.resetCreditsAvailable,
                todayTokens: snap.usageSummary.todayTokens,
                thirtyDayTokens: snap.usageSummary.thirtyDayTokens,
                costUSD30d: snap.usageSummary.estimatedCostUSD30d.isFinite ? snap.usageSummary.estimatedCostUSD30d : 0,
                statusText: snap.statusText,
                pools: pools
            )
        }

        let liveSessions = sessions.filter { $0.state.isActive || $0.state.needsAttention }
        let attentionCount = liveSessions.filter(\.state.needsAttention).count
        let activeCount = liveSessions.filter(\.state.isActive).count
        let sortedLive = liveSessions.sorted { lhs, rhs in
            if lhs.state.needsAttention != rhs.state.needsAttention {
                return lhs.state.needsAttention
            }
            return lhs.updatedAt > rhs.updatedAt
        }
        let taskItems: [MeonWatchActiveTask] = sortedLive.prefix(5).map { s in
            let cleanTitle = String(s.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(42))
            return MeonWatchActiveTask(
                id: s.id,
                providerId: s.provider.rawValue,
                providerShort: s.provider.shortLabel,
                providerName: s.provider.displayName,
                title: cleanTitle.isEmpty ? s.provider.displayName : cleanTitle,
                state: s.state.rawValue,
                stateLabel: s.state.label,
                needsAttention: s.state.needsAttention,
                updatedAtEpochMs: Int64((s.updatedAt.timeIntervalSince1970 * 1000.0).rounded())
            )
        }

        let cleanHost = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        return MeonWatchQuotaPayload(
            generatedAtEpochMs: Int64((now.timeIntervalSince1970 * 1000.0).rounded()),
            hostName: cleanHost.isEmpty ? "Mac" : cleanHost,
            primaryProviderId: primaryProvider.rawValue,
            aggregateTodayTokens: aggregateTodayTokens,
            aggregateThirtyDayTokens: aggregateThirtyDayTokens,
            aggregateCostUSD30d: aggregateCostUSD30d.isFinite ? aggregateCostUSD30d : 0,
            activeTaskCount: activeCount,
            attentionTaskCount: attentionCount,
            activeTasks: taskItems,
            providers: providerItems
        )
    }
}
