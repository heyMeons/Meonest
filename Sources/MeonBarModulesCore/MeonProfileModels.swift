import CoreGraphics
import Foundation

public enum MeonWidgetID: String, CaseIterable, Codable, Identifiable, Sendable {
    case aiActivity
    case aiQuota
    case actionMail
    case systemMonitor
    case remoteSuite

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .aiActivity: return "AI 任务"
        case .aiQuota: return "AI 用量"
        case .actionMail: return "邮件"
        case .systemMonitor: return "系统监控"
        case .remoteSuite: return "远控"
        }
    }

    public var settingsTitle: String { title }

    public var settingsSubtitle: String {
        switch self {
        case .aiActivity: return "会话运行进度与待确认提醒"
        case .aiQuota: return "实时配额余量与 Token 统计"
        case .actionMail: return "验证码、发票与重要邮件处理"
        case .systemMonitor: return "硬件状态与后台进程排行"
        case .remoteSuite: return "设备连接、虚拟屏与防休眠"
        }
    }

    public var settingsSymbol: String {
        switch self {
        case .aiActivity: return "sparkles"
        case .aiQuota: return "chart.bar.fill"
        case .actionMail: return "tray.full.fill"
        case .systemMonitor: return "cpu"
        case .remoteSuite: return "display.2"
        }
    }

    public var dockHoverTitle: String { title }

    /// Initial default placement only; users can freely move any widget to `.left` or `.right`.
    public var defaultZone: MeonWidgetZone {
        switch self {
        case .aiActivity, .aiQuota:
            return .left
        case .actionMail, .systemMonitor, .remoteSuite:
            return .right
        }
    }

    public var zone: MeonWidgetZone { defaultZone }
}

public enum MeonWidgetZone: String, Codable, CaseIterable, Identifiable, Sendable {
    case left
    case right

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .left: return "左侧"
        case .right: return "右侧"
        }
    }

    public var opposite: MeonWidgetZone {
        self == .left ? .right : .left
    }
}

/// Unified peripheral Dock item (widgets, file shelf, pinned folders, and Trash) that can be freely
/// ordered on either the `.left` or `.right` side of the center running-apps divider.
public enum MeonDockSlotItem: Hashable, Identifiable, Sendable, Codable {
    case widget(MeonWidgetID)
    case shelf
    case folder(String)
    case trash

    public var id: String { rawToken }

    public var rawToken: String {
        switch self {
        case let .widget(w): return "widget:\(w.rawValue)"
        case .shelf: return "shelf"
        case let .folder(path): return "folder:\(path)"
        case .trash: return "trash"
        }
    }

    public init?(rawToken: String) {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "shelf" {
            self = .shelf
        } else if trimmed == "trash" {
            self = .trash
        } else if trimmed.hasPrefix("widget:"),
                  let w = MeonWidgetID(rawValue: String(trimmed.dropFirst("widget:".count))) {
            self = .widget(w)
        } else if trimmed.hasPrefix("folder:") {
            let rawPath = String(trimmed.dropFirst("folder:".count))
            let cleaned = Self.normalizePath(rawPath)
            guard !cleaned.isEmpty else { return nil }
            self = .folder(cleaned)
        } else if let w = MeonWidgetID(rawValue: trimmed) {
            self = .widget(w)
        } else {
            return nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let token = try container.decode(String.self)
        guard let parsed = Self(rawToken: token) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid MeonDockSlotItem token: \(token)")
        }
        self = parsed
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawToken)
    }

    public var shortTitle: String {
        switch self {
        case let .widget(w):
            return w.title
        case .shelf:
            return "中转站"
        case let .folder(path):
            let display = FileManager.default.displayName(atPath: path)
            if !display.isEmpty { return display }
            let last = URL(fileURLWithPath: path).lastPathComponent
            return last.isEmpty ? path : last
        case .trash:
            return "废纸篓"
        }
    }

    public static func normalizePath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let expanded = (trimmed as NSString).expandingTildeInPath
        let standardized = (expanded as NSString).standardizingPath
        if standardized.count > 1 && standardized.hasSuffix("/") {
            return String(standardized.dropLast())
        }
        return standardized
    }
}

public struct DockWaveStripExpansion: Equatable, Sendable {
    public let poses: [DockWaveItemPose]
    public let leftExpansion: CGFloat
    public let rightExpansion: CGFloat
    public let totalExpansion: CGFloat
    private let itemCenters: [CGFloat]
    private let itemHalfSlots: [CGFloat]
    private let itemDeltas: [CGFloat]

    public static let zero = DockWaveStripExpansion(
        poses: [],
        leftExpansion: 0,
        rightExpansion: 0,
        totalExpansion: 0,
        itemCenters: [],
        itemHalfSlots: [],
        itemDeltas: []
    )

    public init(
        poses: [DockWaveItemPose],
        leftExpansion: CGFloat,
        rightExpansion: CGFloat,
        totalExpansion: CGFloat,
        itemCenters: [CGFloat] = [],
        itemHalfSlots: [CGFloat] = [],
        itemDeltas: [CGFloat] = []
    ) {
        self.poses = poses
        self.leftExpansion = leftExpansion
        self.rightExpansion = rightExpansion
        self.totalExpansion = totalExpansion
        self.itemCenters = itemCenters
        self.itemHalfSlots = itemHalfSlots
        self.itemDeltas = itemDeltas
    }

    /// Horizontal shift (`>= 0`) for non-magnifying elements (such as vertical zone dividers) at `restX`
    /// inside an expanding strip whose leading edge simultaneously moves left by `leftExpansion`.
    public func cumulativeOffset(at restX: CGFloat) -> CGFloat {
        guard totalExpansion > 0.001, !itemCenters.isEmpty else { return 0 }
        var sum: CGFloat = 0
        for j in itemCenters.indices {
            let d = itemDeltas[j]
            guard d > 0 else { continue }
            let h = itemHalfSlots[j]
            let leftEdge = itemCenters[j] - h
            let alpha = min(max((restX - leftEdge) / max(1.0, 2.0 * h), 0.0), 1.0)
            sum += d * alpha
        }
        return sum
    }
}

public struct DockWaveItemPose: Equatable, Sendable {
    public let scale: CGFloat
    public let offsetX: CGFloat

    public static let identity = DockWaveItemPose(scale: 1.0, offsetX: 0.0)

    public init(scale: CGFloat, offsetX: CGFloat) {
        self.scale = scale
        self.offsetX = offsetX
    }
}

/// Closed-form macOS native Dock raised-cosine wave magnification with cursor fixed-point neighbor parting.
public enum DockWaveMagnificationMath {
    public static func evaluate(
        pointerX: CGFloat?,
        restCenters: [CGFloat],
        restWidths: [CGFloat]? = nil,
        baseIconSize: CGFloat,
        maxIconSize: CGFloat,
        waveStrength: CGFloat = 1.0
    ) -> [DockWaveItemPose] {
        guard !restCenters.isEmpty else { return [] }
        let clampedStrength = min(max(waveStrength, 0), 1)
        guard let x = pointerX,
              x.isFinite,
              baseIconSize > 0,
              clampedStrength > 0.001 else {
            return Array(repeating: .identity, count: restCenters.count)
        }
        let maxExtraWidth = max(0, maxIconSize - baseIconSize) * clampedStrength
        guard maxExtraWidth > 0.05 else {
            return Array(repeating: .identity, count: restCenters.count)
        }

        let radius = max(baseIconSize * 2.65, 88.0 * (baseIconSize / 40.0))
        let spreadFactor: CGFloat = 0.84

        var scales = Array(repeating: CGFloat(1.0), count: restCenters.count)
        var deltas = Array(repeating: CGFloat(0.0), count: restCenters.count)
        var halfSlots = Array(repeating: baseIconSize * 0.5, count: restCenters.count)

        for i in restCenters.indices {
            let itemWidth = max(baseIconSize, restWidths.flatMap { i < $0.count ? $0[i] : nil } ?? baseIconSize)
            halfSlots[i] = itemWidth * 0.5
            let excessHalf = max(0, itemWidth * 0.5 - baseIconSize * 0.5)
            let dist = max(0, abs(x - restCenters[i]) - excessHalf)
            if dist < radius {
                let u = dist / radius
                let c = cos((.pi * 0.5) * u)
                let weight = c * c
                let itemPeakRatio = 1.0 + (maxExtraWidth / itemWidth)
                let s = 1.0 + (itemPeakRatio - 1.0) * weight
                scales[i] = s
                deltas[i] = (s - 1.0) * itemWidth * spreadFactor
            }
        }

        func cumulativeExpansion(at t: CGFloat) -> CGFloat {
            var sum: CGFloat = 0
            for j in restCenters.indices {
                let d = deltas[j]
                guard d > 0 else { continue }
                let h = halfSlots[j]
                let leftEdge = restCenters[j] - h
                let alpha = min(max((t - leftEdge) / max(1.0, 2.0 * h), 0.0), 1.0)
                sum += d * alpha
            }
            return sum
        }

        let pointerAnchorExpansion = cumulativeExpansion(at: x)
        var poses: [DockWaveItemPose] = []
        poses.reserveCapacity(restCenters.count)
        for i in restCenters.indices {
            let offset = cumulativeExpansion(at: restCenters[i]) - pointerAnchorExpansion
            poses.append(DockWaveItemPose(scale: scales[i], offsetX: offset))
        }
        return poses
    }

    /// Evaluates cursor-fixed-point Dock wave magnification together with exact outward panel expansion:
    /// - The Dock glass plate widens left by `leftExpansion` and right by `rightExpansion` (`totalExpansion = left + right`).
    /// - Each item shifts inside the leading-anchored strip by `offsetX = cumulativeExpansion(restCenter) >= 0`,
    ///   so on screen the hovered icon stays pinned under the cursor (`-leftExpansion + leftExpansion == 0`)
    ///   while outer icons never clip at either end of the bar.
    public static func evaluateExpandingStrip(
        pointerX: CGFloat?,
        restCenters: [CGFloat],
        restWidths: [CGFloat]? = nil,
        baseIconSize: CGFloat,
        maxIconSize: CGFloat,
        waveStrength: CGFloat = 1.0
    ) -> DockWaveStripExpansion {
        guard !restCenters.isEmpty else { return .zero }
        let clampedStrength = min(max(waveStrength, 0), 1)
        guard let x = pointerX,
              x.isFinite,
              baseIconSize > 0,
              clampedStrength > 0.001 else {
            return DockWaveStripExpansion(
                poses: Array(repeating: .identity, count: restCenters.count),
                leftExpansion: 0,
                rightExpansion: 0,
                totalExpansion: 0
            )
        }
        let maxExtraWidth = max(0, maxIconSize - baseIconSize) * clampedStrength
        guard maxExtraWidth > 0.05 else {
            return DockWaveStripExpansion(
                poses: Array(repeating: .identity, count: restCenters.count),
                leftExpansion: 0,
                rightExpansion: 0,
                totalExpansion: 0
            )
        }

        let radius = max(baseIconSize * 2.65, 88.0 * (baseIconSize / 40.0))
        let spreadFactor: CGFloat = 0.84

        var scales = Array(repeating: CGFloat(1.0), count: restCenters.count)
        var deltas = Array(repeating: CGFloat(0.0), count: restCenters.count)
        var halfSlots = Array(repeating: baseIconSize * 0.5, count: restCenters.count)
        var totalDelta: CGFloat = 0

        for i in restCenters.indices {
            let itemWidth = max(baseIconSize, restWidths.flatMap { i < $0.count ? $0[i] : nil } ?? baseIconSize)
            halfSlots[i] = itemWidth * 0.5
            let excessHalf = max(0, itemWidth * 0.5 - baseIconSize * 0.5)
            let dist = max(0, abs(x - restCenters[i]) - excessHalf)
            if dist < radius {
                let u = dist / radius
                let c = cos((.pi * 0.5) * u)
                let weight = c * c
                let itemPeakRatio = 1.0 + (maxExtraWidth / itemWidth)
                let s = 1.0 + (itemPeakRatio - 1.0) * weight
                let d = (s - 1.0) * itemWidth * spreadFactor
                scales[i] = s
                deltas[i] = d
                totalDelta += d
            }
        }

        func cumulativeExpansion(at t: CGFloat) -> CGFloat {
            var sum: CGFloat = 0
            for j in restCenters.indices {
                let d = deltas[j]
                guard d > 0 else { continue }
                let h = halfSlots[j]
                let leftEdge = restCenters[j] - h
                let alpha = min(max((t - leftEdge) / max(1.0, 2.0 * h), 0.0), 1.0)
                sum += d * alpha
            }
            return sum
        }

        let leftExp = min(max(cumulativeExpansion(at: x), 0), totalDelta)
        let rightExp = max(0, totalDelta - leftExp)
        var poses: [DockWaveItemPose] = []
        poses.reserveCapacity(restCenters.count)
        for i in restCenters.indices {
            poses.append(DockWaveItemPose(scale: scales[i], offsetX: cumulativeExpansion(at: restCenters[i])))
        }
        return DockWaveStripExpansion(
            poses: poses,
            leftExpansion: leftExp,
            rightExpansion: rightExp,
            totalExpansion: totalDelta,
            itemCenters: restCenters,
            itemHalfSlots: halfSlots,
            itemDeltas: deltas
        )
    }
}

public enum MeonTaskProgressEffect: String, CaseIterable, Codable, Identifiable, Sendable {
    case stateSmoke
    case diamondFront
    case quantumNoise
    case liquidWave
    case honeycomb
    case fiberThreads
    case auroraCurtain
    case pulseMatrix

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .stateSmoke: return "状态烟雾"
        case .diamondFront: return "晶钻前沿"
        case .quantumNoise: return "量子噪点"
        case .liquidWave: return "液态涌浪"
        case .honeycomb: return "蜂巢晶格"
        case .fiberThreads: return "流光丝缕"
        case .auroraCurtain: return "极光帷幕"
        case .pulseMatrix: return "脉冲矩阵"
        }
    }

    public var shaderIndex: Float {
        switch self {
        case .stateSmoke: return 0
        case .diamondFront: return 1
        case .quantumNoise: return 2
        case .liquidWave: return 3
        case .honeycomb: return 4
        case .fiberThreads: return 5
        case .auroraCurtain: return 6
        case .pulseMatrix: return 7
        }
    }

    public static func deterministicFallback(forSessionID id: String) -> MeonTaskProgressEffect {
        let all = Self.allCases
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in id.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100000001b3
        }
        return all[Int(hash % UInt64(all.count))]
    }
}

/// Assigns a random GPU progress shader to each active AI task/turn, keeping it rock-steady while
/// the task runs, avoiding collisions across concurrent active tasks, and picking a fresh non-repeating
/// effect whenever a new task or new turn begins.
public struct MeonTaskEffectAssigner: Sendable {
    public private(set) var activeAssignments: [String: MeonTaskProgressEffect] = [:]
    private var lastEffectBySession: [String: MeonTaskProgressEffect] = [:]
    private var historyOrder: [String] = []

    public init() {}

    public mutating func reconcile(activeSessionIDs: [String]) {
        var rng = SystemRandomNumberGenerator()
        reconcile(activeSessionIDs: activeSessionIDs, using: &rng)
    }

    public mutating func reconcile<R: RandomNumberGenerator>(
        activeSessionIDs: [String],
        using rng: inout R
    ) {
        let activeSet = Set(activeSessionIDs)

        for (id, prevEffect) in activeAssignments where !activeSet.contains(id) {
            recordHistory(id: id, effect: prevEffect)
            activeAssignments.removeValue(forKey: id)
        }

        let all = MeonTaskProgressEffect.allCases
        for id in activeSessionIDs where activeAssignments[id] == nil {
            let inUse = Set(activeAssignments.values)
            let previous = lastEffectBySession[id]

            let unusedAndDifferent = all.filter { !inUse.contains($0) && $0 != previous }
            let unusedOnly = all.filter { !inUse.contains($0) }
            let differentOnly = all.filter { $0 != previous }

            let pool: [MeonTaskProgressEffect]
            if !unusedAndDifferent.isEmpty {
                pool = unusedAndDifferent
            } else if !unusedOnly.isEmpty {
                pool = unusedOnly
            } else if !differentOnly.isEmpty {
                pool = differentOnly
            } else {
                pool = all
            }

            let chosen = pool.randomElement(using: &rng) ?? .quantumNoise
            activeAssignments[id] = chosen
        }
    }

    public func resolvedEffect(
        forSessionID id: String,
        config: MeonBarLayoutConfig
    ) -> MeonTaskProgressEffect {
        guard config.randomizeProgressEffect else {
            return config.progressEffect
        }
        return activeAssignments[id] ?? MeonTaskProgressEffect.deterministicFallback(forSessionID: id)
    }

    private mutating func recordHistory(id: String, effect: MeonTaskProgressEffect) {
        if lastEffectBySession[id] == nil {
            while historyOrder.count >= 64 {
                let evicted = historyOrder.removeFirst()
                lastEffectBySession.removeValue(forKey: evicted)
            }
            historyOrder.append(id)
        }
        lastEffectBySession[id] = effect
    }
}

public enum MeonSurfaceMaterial: String, CaseIterable, Codable, Identifiable, Sendable {
    case liquidGlass
    case classic

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .liquidGlass: return "液态玻璃"
        case .classic: return "经典纯色"
        }
    }

    public var subtitle: String {
        switch self {
        case .liquidGlass: return "半透明光学折射底板"
        case .classic: return "高对比不透明纯色底板"
        }
    }
}

/// Full mainstream AI Agent catalog modeled on QuotaView's AgentIntegrationSettings.
public enum MeonAgentID: String, CaseIterable, Codable, Identifiable, Sendable {
    case antigravity
    case codex
    case claudeCode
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
        case .claudeCode: return "Claude Code"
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

    public var iconResourceName: String {
        switch self {
        case .antigravity: return "antigravity"
        case .codex: return "codex"
        case .claudeCode: return "claude"
        case .cursor: return "cursor"
        case .geminiCLI: return "geminicli"
        case .openCode: return "opencode"
        case .dsh: return "dsh"
        case .kimiCode: return "kimicode"
        case .copilotCLI: return "copilotcli"
        case .devinDesktop, .devinCLI: return "devin"
        case .grokBuild: return "grokbuild"
        case .qoder: return "qoder"
        case .orca: return "orca"
        case .pi: return "pi"
        case .t3Code: return "t3code"
        case .workBuddy: return "workbuddy"
        case .zCode: return "zcode"
        }
    }

    public var usesApplicationArtwork: Bool {
        switch self {
        case .antigravity, .codex, .claudeCode, .dsh, .geminiCLI, .grokBuild, .kimiCode, .openCode, .orca, .qoder, .t3Code, .zCode:
            return true
        case .cursor, .copilotCLI, .devinDesktop, .devinCLI, .pi, .workBuddy:
            return false
        }
    }

    public var supportsInlineApproval: Bool {
        switch self {
        case .antigravity, .codex, .claudeCode, .openCode, .dsh, .devinDesktop, .devinCLI:
            return true
        default:
            return false
        }
    }

    public var quotaProvider: AIProviderKind? {
        switch self {
        case .antigravity: return .antigravity
        case .codex: return .codex
        case .claudeCode: return .claude
        case .cursor: return .cursor
        case .geminiCLI: return .geminiCLI
        case .openCode: return .openCode
        case .dsh: return .dsh
        case .kimiCode: return .kimiCode
        case .copilotCLI: return .copilotCLI
        case .devinDesktop: return .devinDesktop
        case .devinCLI: return .devinCLI
        case .grokBuild: return .grokBuild
        case .qoder: return .qoder
        case .orca: return .orca
        case .pi: return .pi
        case .t3Code: return .t3Code
        case .workBuddy: return .workBuddy
        case .zCode: return .zCode
        }
    }

    public static func from(provider: AIProviderKind) -> MeonAgentID {
        switch provider {
        case .antigravity: return .antigravity
        case .codex: return .codex
        case .claude: return .claudeCode
        case .cursor: return .cursor
        case .geminiCLI: return .geminiCLI
        case .openCode: return .openCode
        case .dsh: return .dsh
        case .kimiCode: return .kimiCode
        case .copilotCLI: return .copilotCLI
        case .devinDesktop: return .devinDesktop
        case .devinCLI: return .devinCLI
        case .grokBuild: return .grokBuild
        case .qoder: return .qoder
        case .orca: return .orca
        case .pi: return .pi
        case .t3Code: return .t3Code
        case .workBuddy: return .workBuddy
        case .zCode: return .zCode
        }
    }

    public var configPathDisplay: String {
        switch self {
        case .antigravity: return "~/.gemini/antigravity"
        case .codex: return "~/.codex"
        case .claudeCode: return "~/.claude"
        case .cursor: return "~/.cursor"
        case .geminiCLI: return "~/.gemini"
        case .openCode: return "~/.local/share/opencode"
        case .dsh: return "~/.dsh"
        case .kimiCode: return "~/.kimi"
        case .copilotCLI: return "~/.copilot"
        case .devinDesktop: return "~/Library/Application Support/Devin"
        case .devinCLI: return "~/.config/devin"
        case .grokBuild: return "~/.grok"
        case .qoder: return "~/.qoder"
        case .orca: return "~/Library/Application Support/Orca"
        case .pi: return "~/.pi"
        case .t3Code: return "~/Library/Application Support/T3 Code"
        case .workBuddy: return "~/Library/Application Support/WorkBuddy"
        case .zCode: return "~/.zcode"
        }
    }

    public var detectAppBundleIDs: [String] {
        switch self {
        case .antigravity: return ["com.google.antigravity"]
        case .codex: return ["com.openai.codex"]
        case .claudeCode: return ["com.anthropic.claudefordesktop"]
        case .cursor: return ["com.todesktop.230313mzl4w4u92"]
        case .openCode: return ["ai.opencode.desktop"]
        case .dsh: return ["com.deepseek.dsh", "com.deepseek.harness"]
        case .devinDesktop: return ["ai.cognition.devin", "com.cognition.devin"]
        case .qoder: return ["com.qoder.app", "com.qoder.ide"]
        case .orca: return ["so.orca.Orca", "com.orca.app"]
        case .t3Code: return ["gg.t3.code", "com.t3tools.t3code"]
        case .workBuddy: return ["cn.workbuddy.app"]
        default: return []
        }
    }

    public var detectCLIBinaries: [String] {
        switch self {
        case .antigravity: return ["agy"]
        case .codex: return ["codex"]
        case .claudeCode: return ["claude"]
        case .cursor: return ["cursor", "cursor-agent"]
        case .geminiCLI: return ["gemini"]
        case .openCode: return ["opencode"]
        case .dsh: return ["dsh"]
        case .kimiCode: return ["kimi"]
        case .copilotCLI: return ["copilot"]
        case .devinCLI: return ["devin"]
        case .grokBuild: return ["grok"]
        case .qoder: return ["qoder"]
        case .pi: return ["pi"]
        case .zCode: return ["zcode"]
        default: return []
        }
    }

    public var capabilitySummary: String {
        switch self {
        case .antigravity: return "任务 · 额度 · 快捷审批"
        case .codex: return "任务 · 额度 · Hook 审批"
        case .claudeCode: return "任务 · 额度 · 终端跳转"
        case .cursor: return "任务 · 额度"
        case .geminiCLI: return "终端会话 · 额度"
        case .openCode: return "任务 · 额度 · 快捷回复"
        case .dsh: return "任务 · 额度 · 快捷审批"
        case .kimiCode: return "终端会话 · 额度"
        case .copilotCLI: return "命令行会话"
        case .devinDesktop: return "桌面任务 · 快捷审批"
        case .devinCLI: return "命令行任务 · 快捷审批"
        case .grokBuild: return "本地构建会话"
        case .qoder: return "本地任务"
        case .orca: return "桌面任务"
        case .pi: return "终端会话"
        case .t3Code: return "桌面任务"
        case .workBuddy: return "桌面任务"
        case .zCode: return "命令行会话"
        }
    }

    public static let defaultEnabledIDs: [String] = [
        MeonAgentID.antigravity.rawValue,
        MeonAgentID.codex.rawValue,
        MeonAgentID.claudeCode.rawValue,
        MeonAgentID.openCode.rawValue,
        MeonAgentID.dsh.rawValue,
        MeonAgentID.cursor.rawValue,
        MeonAgentID.geminiCLI.rawValue,
    ]

    public static let defaultInlineApprovalIDs: [String] = [
        MeonAgentID.antigravity.rawValue,
        MeonAgentID.codex.rawValue,
        MeonAgentID.claudeCode.rawValue,
        MeonAgentID.openCode.rawValue,
        MeonAgentID.dsh.rawValue,
    ]
}

public struct MeonBarLayoutConfig: Codable, Equatable, Sendable {
    public var leftWidgets: [MeonWidgetID]
    public var rightWidgets: [MeonWidgetID]
    public var leftZoneOrder: [MeonWidgetID]
    public var rightZoneOrder: [MeonWidgetID]
    public var leftSlotOrder: [MeonDockSlotItem]
    public var rightSlotOrder: [MeonDockSlotItem]
    public var hoverMagnificationEnabled: Bool
    public var hoverMaxIconSize: Double
    public var autoPopupLiveAlerts: Bool
    public var autoPopupDurationSeconds: Int
    public var randomizeProgressEffect: Bool
    public var progressEffect: MeonTaskProgressEffect
    public var dockIconEffect: MeonTaskProgressEffect
    public var surfaceMaterial: MeonSurfaceMaterial
    public var glassDegree: Double
    public var glassTint: Double
    public var enabledAgentIDs: [String]
    public var inlineApprovalAgentIDs: [String]
    public var hookSocketEnabled: Bool

    public static let glassDegreeRange: ClosedRange<Double> = 0.2...0.8
    public static let glassTintRange: ClosedRange<Double> = 0.0...0.55
    public static let autoPopupDurationRange: ClosedRange<Int> = 3...15
    public static let minIconSizeRange: ClosedRange<Double> = 28...64
    public static let hoverMaxIconSizeRange: ClosedRange<Double> = 28...68
    public static let defaultHoverMaxIconSize: Double = 56

    public init(
        leftWidgets: [MeonWidgetID],
        rightWidgets: [MeonWidgetID],
        leftZoneOrder: [MeonWidgetID]? = nil,
        rightZoneOrder: [MeonWidgetID]? = nil,
        leftSlotOrder: [MeonDockSlotItem]? = nil,
        rightSlotOrder: [MeonDockSlotItem]? = nil,
        hoverMagnificationEnabled: Bool = true,
        hoverMaxIconSize: Double = MeonBarLayoutConfig.defaultHoverMaxIconSize,
        autoPopupLiveAlerts: Bool = true,
        autoPopupDurationSeconds: Int = 5,
        randomizeProgressEffect: Bool = true,
        progressEffect: MeonTaskProgressEffect = .quantumNoise,
        dockIconEffect: MeonTaskProgressEffect = .stateSmoke,
        surfaceMaterial: MeonSurfaceMaterial = .liquidGlass,
        glassDegree: Double = 0.45,
        glassTint: Double = 0.18,
        enabledAgentIDs: [String] = MeonAgentID.defaultEnabledIDs,
        inlineApprovalAgentIDs: [String] = MeonAgentID.defaultInlineApprovalIDs,
        hookSocketEnabled: Bool = true
    ) {
        let normalized = Self.normalizeZonesAndOrders(
            enabledLeft: leftWidgets,
            enabledRight: rightWidgets,
            leftOrder: leftZoneOrder,
            rightOrder: rightZoneOrder,
            rawLeftSlots: leftSlotOrder,
            rawRightSlots: rightSlotOrder
        )
        self.leftWidgets = normalized.leftWidgets
        self.rightWidgets = normalized.rightWidgets
        self.leftZoneOrder = normalized.leftOrder
        self.rightZoneOrder = normalized.rightOrder
        self.leftSlotOrder = normalized.leftSlots
        self.rightSlotOrder = normalized.rightSlots
        self.hoverMagnificationEnabled = hoverMagnificationEnabled
        self.hoverMaxIconSize = Self.clampHoverMaxIconSize(hoverMaxIconSize)
        self.autoPopupLiveAlerts = autoPopupLiveAlerts
        self.autoPopupDurationSeconds = Self.clampDuration(autoPopupDurationSeconds)
        self.randomizeProgressEffect = randomizeProgressEffect
        self.progressEffect = progressEffect
        self.dockIconEffect = dockIconEffect
        self.surfaceMaterial = surfaceMaterial
        self.glassDegree = Self.clampDegree(glassDegree)
        self.glassTint = Self.clampTint(glassTint)
        self.enabledAgentIDs = Self.deduplicateStrings(enabledAgentIDs)
        self.inlineApprovalAgentIDs = Self.deduplicateStrings(inlineApprovalAgentIDs)
        self.hookSocketEnabled = hookSocketEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case leftWidgets
        case rightWidgets
        case leftZoneOrder
        case rightZoneOrder
        case leftSlotOrder
        case rightSlotOrder
        case hoverMagnificationEnabled
        case hoverMaxIconSize
        case autoPopupLiveAlerts
        case autoPopupDurationSeconds
        case randomizeProgressEffect
        case progressEffect
        case dockIconEffect
        case surfaceMaterial
        case glassDegree
        case glassTint
        case enabledAgentIDs
        case inlineApprovalAgentIDs
        case hookSocketEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawLeft = try c.decodeIfPresent([MeonWidgetID].self, forKey: .leftWidgets) ?? [.aiActivity, .aiQuota]
        let rawRight = try c.decodeIfPresent([MeonWidgetID].self, forKey: .rightWidgets) ?? [.actionMail, .systemMonitor, .remoteSuite]
        let rawLeftOrder = try c.decodeIfPresent([MeonWidgetID].self, forKey: .leftZoneOrder)
        let rawRightOrder = try c.decodeIfPresent([MeonWidgetID].self, forKey: .rightZoneOrder)
        let rawLeftSlots = try c.decodeIfPresent([MeonDockSlotItem].self, forKey: .leftSlotOrder)
        let rawRightSlots = try c.decodeIfPresent([MeonDockSlotItem].self, forKey: .rightSlotOrder)
        let normalized = Self.normalizeZonesAndOrders(
            enabledLeft: rawLeft,
            enabledRight: rawRight,
            leftOrder: rawLeftOrder,
            rightOrder: rawRightOrder,
            rawLeftSlots: rawLeftSlots,
            rawRightSlots: rawRightSlots
        )
        self.leftWidgets = normalized.leftWidgets
        self.rightWidgets = normalized.rightWidgets
        self.leftZoneOrder = normalized.leftOrder
        self.rightZoneOrder = normalized.rightOrder
        self.leftSlotOrder = normalized.leftSlots
        self.rightSlotOrder = normalized.rightSlots
        self.hoverMagnificationEnabled = try c.decodeIfPresent(Bool.self, forKey: .hoverMagnificationEnabled) ?? true
        let rawMaxSize = try c.decodeIfPresent(Double.self, forKey: .hoverMaxIconSize) ?? Self.defaultHoverMaxIconSize
        self.hoverMaxIconSize = Self.clampHoverMaxIconSize(rawMaxSize)
        self.autoPopupLiveAlerts = try c.decodeIfPresent(Bool.self, forKey: .autoPopupLiveAlerts) ?? true
        let dur = try c.decodeIfPresent(Int.self, forKey: .autoPopupDurationSeconds) ?? 5
        self.autoPopupDurationSeconds = Self.clampDuration(dur)
        self.randomizeProgressEffect = try c.decodeIfPresent(Bool.self, forKey: .randomizeProgressEffect) ?? true
        self.progressEffect = try c.decodeIfPresent(MeonTaskProgressEffect.self, forKey: .progressEffect) ?? .quantumNoise
        self.dockIconEffect = try c.decodeIfPresent(MeonTaskProgressEffect.self, forKey: .dockIconEffect) ?? .stateSmoke
        self.surfaceMaterial = try c.decodeIfPresent(MeonSurfaceMaterial.self, forKey: .surfaceMaterial) ?? .liquidGlass
        let deg = try c.decodeIfPresent(Double.self, forKey: .glassDegree) ?? 0.45
        self.glassDegree = Self.clampDegree(deg)
        let tint = try c.decodeIfPresent(Double.self, forKey: .glassTint) ?? 0.18
        self.glassTint = Self.clampTint(tint)
        let rawEnabled = try c.decodeIfPresent([String].self, forKey: .enabledAgentIDs) ?? MeonAgentID.defaultEnabledIDs
        self.enabledAgentIDs = Self.deduplicateStrings(rawEnabled)
        let rawInline = try c.decodeIfPresent([String].self, forKey: .inlineApprovalAgentIDs) ?? MeonAgentID.defaultInlineApprovalIDs
        self.inlineApprovalAgentIDs = Self.deduplicateStrings(rawInline)
        self.hookSocketEnabled = try c.decodeIfPresent(Bool.self, forKey: .hookSocketEnabled) ?? true
    }

    public func zone(of widget: MeonWidgetID) -> MeonWidgetZone {
        leftZoneOrder.contains(widget) ? .left : .right
    }

    public func zone(of slot: MeonDockSlotItem) -> MeonWidgetZone {
        leftSlotOrder.contains(slot) ? .left : .right
    }

    public func isWidgetEnabled(_ widget: MeonWidgetID) -> Bool {
        leftWidgets.contains(widget) || rightWidgets.contains(widget)
    }

    public mutating func setWidget(_ widget: MeonWidgetID, enabled: Bool) {
        var enabledSet = Set(leftWidgets).union(rightWidgets)
        if enabled {
            enabledSet.insert(widget)
        } else {
            enabledSet.remove(widget)
        }
        syncDerivedWidgetLists(enabledSet: enabledSet)
    }

    public mutating func moveWidget(_ widget: MeonWidgetID, to targetZone: MeonWidgetZone, at index: Int? = nil) {
        let enabledSet = Set(leftWidgets).union(rightWidgets)
        let slot = MeonDockSlotItem.widget(widget)
        leftSlotOrder.removeAll { $0 == slot }
        rightSlotOrder.removeAll { $0 == slot }
        switch targetZone {
        case .left:
            let slotIndex = Self.slotInsertionIndex(forWidgetIndex: index, in: leftSlotOrder, defaultEnd: true)
            leftSlotOrder.insert(slot, at: slotIndex)
        case .right:
            let slotIndex = Self.slotInsertionIndex(forWidgetIndex: index, in: rightSlotOrder, defaultEnd: false)
            rightSlotOrder.insert(slot, at: slotIndex)
        }
        syncDerivedWidgetLists(enabledSet: enabledSet)
    }

    public mutating func reorderWidget(_ widget: MeonWidgetID, relativeTo target: MeonWidgetID, after: Bool) {
        reorderSlot(.widget(widget), relativeTo: .widget(target), after: after)
    }

    public mutating func moveSlot(_ slot: MeonDockSlotItem, to targetZone: MeonWidgetZone, at index: Int? = nil) {
        let enabledSet = Set(leftWidgets).union(rightWidgets)
        leftSlotOrder.removeAll { $0 == slot }
        rightSlotOrder.removeAll { $0 == slot }
        switch targetZone {
        case .left:
            let insertAt = min(max(index ?? leftSlotOrder.count, 0), leftSlotOrder.count)
            leftSlotOrder.insert(slot, at: insertAt)
        case .right:
            let insertAt = min(max(index ?? 0, 0), rightSlotOrder.count)
            rightSlotOrder.insert(slot, at: insertAt)
        }
        syncDerivedWidgetLists(enabledSet: enabledSet)
    }

    public mutating func reorderSlot(_ slot: MeonDockSlotItem, relativeTo target: MeonDockSlotItem, after: Bool) {
        guard slot != target else { return }
        let enabledSet = Set(leftWidgets).union(rightWidgets)
        let targetZone = zone(of: target)
        leftSlotOrder.removeAll { $0 == slot }
        rightSlotOrder.removeAll { $0 == slot }
        switch targetZone {
        case .left:
            if let idx = leftSlotOrder.firstIndex(of: target) {
                let insertAt = min(max(after ? idx + 1 : idx, 0), leftSlotOrder.count)
                leftSlotOrder.insert(slot, at: insertAt)
            } else {
                leftSlotOrder.append(slot)
            }
        case .right:
            if let idx = rightSlotOrder.firstIndex(of: target) {
                let insertAt = min(max(after ? idx + 1 : idx, 0), rightSlotOrder.count)
                rightSlotOrder.insert(slot, at: insertAt)
            } else {
                rightSlotOrder.append(slot)
            }
        }
        syncDerivedWidgetLists(enabledSet: enabledSet)
    }

    /// Synchronizes `.folder(path)` entries with the live `PinnedFolderStore` list while preserving
    /// whatever zone and relative placement the user has chosen for existing folders.
    public mutating func reconcilePinnedFolders(_ folderPaths: [String], trashBeforeFoldersHint: Bool = false) {
        let normalizedPaths = Self.deduplicateStrings(
            folderPaths.map(MeonDockSlotItem.normalizePath).filter { !$0.isEmpty }
        )
        let validSet = Set(normalizedPaths)

        leftSlotOrder.removeAll { slot in
            if case let .folder(path) = slot { return !validSet.contains(path) }
            return false
        }
        rightSlotOrder.removeAll { slot in
            if case let .folder(path) = slot { return !validSet.contains(path) }
            return false
        }

        let existing = Set((leftSlotOrder + rightSlotOrder).compactMap { slot -> String? in
            if case let .folder(path) = slot { return path }
            return nil
        })

        for path in normalizedPaths where !existing.contains(path) {
            let folderSlot = MeonDockSlotItem.folder(path)
            if !trashBeforeFoldersHint, let trashIdx = rightSlotOrder.firstIndex(of: .trash) {
                rightSlotOrder.insert(folderSlot, at: trashIdx)
            } else if !trashBeforeFoldersHint, let trashIdx = leftSlotOrder.firstIndex(of: .trash), rightSlotOrder.isEmpty {
                leftSlotOrder.insert(folderSlot, at: trashIdx)
            } else {
                rightSlotOrder.append(folderSlot)
            }
        }
    }

    public var orderedFolderPaths: [String] {
        (leftSlotOrder + rightSlotOrder).compactMap { slot in
            if case let .folder(path) = slot { return path }
            return nil
        }
    }

    private mutating func syncDerivedWidgetLists(enabledSet: Set<MeonWidgetID>) {
        leftZoneOrder = leftSlotOrder.compactMap {
            if case let .widget(w) = $0 { return w }
            return nil
        }
        rightZoneOrder = rightSlotOrder.compactMap {
            if case let .widget(w) = $0 { return w }
            return nil
        }
        leftWidgets = leftZoneOrder.filter { enabledSet.contains($0) }
        rightWidgets = rightZoneOrder.filter { enabledSet.contains($0) }
    }

    private static func slotInsertionIndex(
        forWidgetIndex widgetIndex: Int?,
        in slots: [MeonDockSlotItem],
        defaultEnd: Bool
    ) -> Int {
        guard let widgetIndex else {
            return defaultEnd ? slots.count : 0
        }
        if widgetIndex <= 0 { return 0 }
        var seenWidgets = 0
        for (slotIdx, item) in slots.enumerated() {
            if case .widget = item {
                if seenWidgets == widgetIndex {
                    return slotIdx
                }
                seenWidgets += 1
            }
        }
        return slots.count
    }

    public static func canonicalAgentID(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = MeonAgentID(rawValue: trimmed) {
            return exact.rawValue
        }
        switch trimmed.lowercased() {
        case "claude", "claude-code", "claudecode":
            return MeonAgentID.claudeCode.rawValue
        case "agy", "antigravity":
            return MeonAgentID.antigravity.rawValue
        case "codex":
            return MeonAgentID.codex.rawValue
        case "opencode":
            return MeonAgentID.openCode.rawValue
        case "dsh", "deepseek":
            return MeonAgentID.dsh.rawValue
        case "cursor":
            return MeonAgentID.cursor.rawValue
        case "gemini", "geminicli", "gemini-cli":
            return MeonAgentID.geminiCLI.rawValue
        case "kimi", "kimicode", "kimi-code":
            return MeonAgentID.kimiCode.rawValue
        case "copilot", "copilotcli", "copilot-cli":
            return MeonAgentID.copilotCLI.rawValue
        case "devindesktop", "devin-desktop":
            return MeonAgentID.devinDesktop.rawValue
        case "devin", "devincli", "devin-cli":
            return MeonAgentID.devinCLI.rawValue
        case "grok", "grokbuild", "grok-build":
            return MeonAgentID.grokBuild.rawValue
        case "qoder":
            return MeonAgentID.qoder.rawValue
        case "orca":
            return MeonAgentID.orca.rawValue
        case "pi":
            return MeonAgentID.pi.rawValue
        case "t3", "t3code", "t3-code":
            return MeonAgentID.t3Code.rawValue
        case "workbuddy", "work-buddy":
            return MeonAgentID.workBuddy.rawValue
        case "zcode", "z-code":
            return MeonAgentID.zCode.rawValue
        default:
            return trimmed
        }
    }

    public func isAgentEnabled(id: String) -> Bool {
        let canonical = Self.canonicalAgentID(id)
        return enabledAgentIDs.contains { Self.canonicalAgentID($0) == canonical }
    }

    public func isAgentEnabled(_ agent: MeonAgentID) -> Bool {
        isAgentEnabled(id: agent.rawValue)
    }

    public func isAgentEnabled(provider: AIProviderKind) -> Bool {
        isAgentEnabled(MeonAgentID.from(provider: provider))
    }

    public func isInlineApprovalEnabled(id: String) -> Bool {
        let canonical = Self.canonicalAgentID(id)
        if let agent = MeonAgentID(rawValue: canonical), !agent.supportsInlineApproval {
            return false
        }
        return inlineApprovalAgentIDs.contains { Self.canonicalAgentID($0) == canonical }
    }

    public func isInlineApprovalEnabled(_ agent: MeonAgentID) -> Bool {
        isInlineApprovalEnabled(id: agent.rawValue)
    }

    public func isInlineApprovalEnabled(provider: AIProviderKind) -> Bool {
        isInlineApprovalEnabled(MeonAgentID.from(provider: provider))
    }

    private static func normalizeZonesAndOrders(
        enabledLeft: [MeonWidgetID],
        enabledRight: [MeonWidgetID],
        leftOrder: [MeonWidgetID]?,
        rightOrder: [MeonWidgetID]?,
        rawLeftSlots: [MeonDockSlotItem]? = nil,
        rawRightSlots: [MeonDockSlotItem]? = nil
    ) -> (
        leftWidgets: [MeonWidgetID],
        rightWidgets: [MeonWidgetID],
        leftOrder: [MeonWidgetID],
        rightOrder: [MeonWidgetID],
        leftSlots: [MeonDockSlotItem],
        rightSlots: [MeonDockSlotItem]
    ) {
        // 1. Deduplicate enabled lists WITHOUT restricting by defaultZone: any widget may live on either side.
        var enabledSeen = Set<MeonWidgetID>()
        var cleanEnabledLeft: [MeonWidgetID] = []
        for widget in enabledLeft where enabledSeen.insert(widget).inserted {
            cleanEnabledLeft.append(widget)
        }
        var cleanEnabledRight: [MeonWidgetID] = []
        for widget in enabledRight where enabledSeen.insert(widget).inserted {
            cleanEnabledRight.append(widget)
        }

        // 2. Build complete disjoint partition across (finalLeftOrder, finalRightOrder) & unified slots.
        var slotSeen = Set<MeonDockSlotItem>()
        var finalLeftSlots: [MeonDockSlotItem] = []
        var finalRightSlots: [MeonDockSlotItem] = []

        if let rawLeftSlots, let rawRightSlots {
            for item in rawLeftSlots where slotSeen.insert(item).inserted {
                finalLeftSlots.append(item)
            }
            for item in rawRightSlots where slotSeen.insert(item).inserted {
                finalRightSlots.append(item)
            }
        } else {
            var orderSeen = Set<MeonWidgetID>()
            if let leftOrder, let rightOrder {
                for w in leftOrder where orderSeen.insert(w).inserted {
                    let s = MeonDockSlotItem.widget(w)
                    slotSeen.insert(s)
                    finalLeftSlots.append(s)
                }
                for w in rightOrder where orderSeen.insert(w).inserted {
                    let s = MeonDockSlotItem.widget(w)
                    slotSeen.insert(s)
                    finalRightSlots.append(s)
                }
            } else {
                for w in cleanEnabledLeft where orderSeen.insert(w).inserted {
                    let s = MeonDockSlotItem.widget(w)
                    slotSeen.insert(s)
                    finalLeftSlots.append(s)
                }
                for w in cleanEnabledRight where orderSeen.insert(w).inserted {
                    let s = MeonDockSlotItem.widget(w)
                    slotSeen.insert(s)
                    finalRightSlots.append(s)
                }
            }
        }

        // Ensure every enabled widget resides on its enabled side if omitted.
        for w in cleanEnabledLeft where slotSeen.insert(.widget(w)).inserted {
            finalLeftSlots.append(.widget(w))
        }
        for w in cleanEnabledRight where slotSeen.insert(.widget(w)).inserted {
            finalRightSlots.append(.widget(w))
        }

        // Append any remaining (currently disabled) widgets to their defaultZone.
        for w in MeonWidgetID.allCases where slotSeen.insert(.widget(w)).inserted {
            if w.defaultZone == .left {
                finalLeftSlots.append(.widget(w))
            } else {
                finalRightSlots.append(.widget(w))
            }
        }

        // Ensure `.shelf` and `.trash` each appear exactly once across the unified left/right slots.
        if slotSeen.insert(.shelf).inserted {
            finalLeftSlots.append(.shelf)
        }
        if slotSeen.insert(.trash).inserted {
            finalRightSlots.append(.trash)
        }

        let finalLeftOrder = finalLeftSlots.compactMap {
            if case let .widget(w) = $0 { return w }
            return nil
        }
        let finalRightOrder = finalRightSlots.compactMap {
            if case let .widget(w) = $0 { return w }
            return nil
        }

        let enabledSet = Set(cleanEnabledLeft).union(cleanEnabledRight)
        let resolvedLeft = finalLeftOrder.filter { enabledSet.contains($0) }
        let resolvedRight = finalRightOrder.filter { enabledSet.contains($0) }
        return (resolvedLeft, resolvedRight, finalLeftOrder, finalRightOrder, finalLeftSlots, finalRightSlots)
    }

    private static func deduplicateStrings(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for val in values where seen.insert(val).inserted {
            out.append(val)
        }
        return out
    }

    public static func clampHoverMaxIconSize(_ value: Double) -> Double {
        guard value.isFinite else { return defaultHoverMaxIconSize }
        return min(max(value.rounded(), hoverMaxIconSizeRange.lowerBound), hoverMaxIconSizeRange.upperBound)
    }

    public static func clampDegree(_ value: Double) -> Double {
        guard value.isFinite else { return 0.45 }
        return min(max(value, glassDegreeRange.lowerBound), glassDegreeRange.upperBound)
    }

    public static func clampTint(_ value: Double) -> Double {
        guard value.isFinite else { return 0.18 }
        return min(max(value, glassTintRange.lowerBound), glassTintRange.upperBound)
    }

    public static func clampDuration(_ value: Int) -> Int {
        min(max(value, autoPopupDurationRange.lowerBound), autoPopupDurationRange.upperBound)
    }

    public static let `default` = MeonBarLayoutConfig(
        leftWidgets: [.aiActivity, .aiQuota],
        rightWidgets: [.actionMail, .systemMonitor, .remoteSuite],
        autoPopupLiveAlerts: true,
        autoPopupDurationSeconds: 5,
        progressEffect: .quantumNoise,
        dockIconEffect: .stateSmoke,
        surfaceMaterial: .liquidGlass,
        glassDegree: 0.45,
        glassTint: 0.18,
        enabledAgentIDs: MeonAgentID.defaultEnabledIDs,
        inlineApprovalAgentIDs: MeonAgentID.defaultInlineApprovalIDs,
        hookSocketEnabled: true
    )
}
