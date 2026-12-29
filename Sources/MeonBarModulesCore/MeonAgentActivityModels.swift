import Foundation

public enum AgentSessionState: String, Codable, Equatable, Sendable {
    case thinking
    case running
    case waitingApproval
    case waitingQuestion
    case compacting
    case completed
    case idle
    case error

    public var isActive: Bool {
        self == .thinking || self == .running || self == .compacting
    }

    public var needsAttention: Bool {
        self == .waitingApproval || self == .waitingQuestion || self == .error
    }

    public var label: String {
        switch self {
        case .thinking: return "思考中"
        case .running: return "工作中"
        case .waitingApproval: return "待审批"
        case .waitingQuestion: return "待回复"
        case .compacting: return "压缩中"
        case .completed: return "已完成"
        case .idle: return "空闲"
        case .error: return "异常"
        }
    }
}

public struct AgentInteractionRequest: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case approval
        case question
    }

    public let id: String
    public let kind: Kind
    public let summary: String
    public let detail: String?
    public let toolName: String?
    public let options: [String]
    public let canInlineRespond: Bool

    public init(
        id: String,
        kind: Kind,
        summary: String,
        detail: String? = nil,
        toolName: String? = nil,
        options: [String] = [],
        canInlineRespond: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.summary = summary
        self.detail = detail
        self.toolName = toolName
        self.options = options
        self.canInlineRespond = canInlineRespond
    }
}

public struct AgentSubagentItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let parentID: String
    public let provider: AIProviderKind
    public var name: String
    public var model: String?
    public var state: AgentSessionState
    public var detail: String?
    public var startedAt: Date?
    public var updatedAt: Date

    public init(
        id: String,
        parentID: String,
        provider: AIProviderKind,
        name: String,
        model: String? = nil,
        state: AgentSessionState,
        detail: String? = nil,
        startedAt: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.parentID = parentID
        self.provider = provider
        self.name = name
        self.model = model
        self.state = state
        self.detail = detail
        self.startedAt = startedAt
        self.updatedAt = updatedAt
    }
}

public struct AgentSessionItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let provider: AIProviderKind
    public var title: String
    public var model: String?
    public var state: AgentSessionState
    public var updatedAt: Date
    public var tokensThisTurn: Int64?
    public var detail: String?
    public var effort: String?
    public var startedAt: Date?
    public var outputRateTokPerSec: Double?
    public var totalTokens: Int64?
    public var pendingRequest: AgentInteractionRequest?
    public var jumpBundleID: String?
    public var subagents: [AgentSubagentItem]
    public var agentID: MeonAgentID?

    public var resolvedAgentID: MeonAgentID {
        agentID ?? MeonAgentID.from(provider: provider)
    }

    public init(
        id: String,
        provider: AIProviderKind,
        title: String,
        model: String? = nil,
        state: AgentSessionState,
        updatedAt: Date = Date(),
        tokensThisTurn: Int64? = nil,
        detail: String? = nil,
        effort: String? = nil,
        startedAt: Date? = nil,
        outputRateTokPerSec: Double? = nil,
        totalTokens: Int64? = nil,
        pendingRequest: AgentInteractionRequest? = nil,
        jumpBundleID: String? = nil,
        subagents: [AgentSubagentItem] = [],
        agentID: MeonAgentID? = nil
    ) {
        self.id = id
        self.provider = provider
        self.title = title
        self.model = model
        self.state = state
        self.updatedAt = updatedAt
        self.tokensThisTurn = tokensThisTurn
        self.detail = detail
        self.effort = effort
        self.startedAt = startedAt
        self.outputRateTokPerSec = outputRateTokPerSec
        self.totalTokens = totalTokens
        self.pendingRequest = pendingRequest
        self.jumpBundleID = jumpBundleID
        self.subagents = subagents
        self.agentID = agentID
    }

    private enum CodingKeys: String, CodingKey {
        case id, provider, title, model, state, updatedAt, tokensThisTurn
        case detail, effort, startedAt, outputRateTokPerSec, totalTokens
        case pendingRequest, jumpBundleID, subagents, agentID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        provider = try c.decode(AIProviderKind.self, forKey: .provider)
        title = try c.decode(String.self, forKey: .title)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        state = try c.decode(AgentSessionState.self, forKey: .state)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        tokensThisTurn = try c.decodeIfPresent(Int64.self, forKey: .tokensThisTurn)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        effort = try c.decodeIfPresent(String.self, forKey: .effort)
        startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt)
        outputRateTokPerSec = try c.decodeIfPresent(Double.self, forKey: .outputRateTokPerSec)
        totalTokens = try c.decodeIfPresent(Int64.self, forKey: .totalTokens)
        pendingRequest = try c.decodeIfPresent(AgentInteractionRequest.self, forKey: .pendingRequest)
        jumpBundleID = try c.decodeIfPresent(String.self, forKey: .jumpBundleID)
        subagents = try c.decodeIfPresent([AgentSubagentItem].self, forKey: .subagents) ?? []
        agentID = try c.decodeIfPresent(MeonAgentID.self, forKey: .agentID)
    }
}

public enum AgentActivityBannerKind: String, Codable, Equatable, Sendable {
    case newTask
    case awaitingConfirmation
    case completed
    case error

    public var kickerTitle: String {
        switch self {
        case .newTask: return "新任务启动"
        case .awaitingConfirmation: return "等待你的确认"
        case .completed: return "任务已完成"
        case .error: return "任务异常中断"
        }
    }
}

public struct AgentActivityBanner: Equatable, Identifiable, Sendable {
    public let id: String
    public let kind: AgentActivityBannerKind
    public let sessionID: String
    public let provider: AIProviderKind
    public let title: String
    public let detail: String
    public let request: AgentInteractionRequest?
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        kind: AgentActivityBannerKind,
        sessionID: String,
        provider: AIProviderKind,
        title: String,
        detail: String,
        request: AgentInteractionRequest? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.sessionID = sessionID
        self.provider = provider
        self.title = title
        self.detail = detail
        self.request = request
        self.createdAt = createdAt
    }
}

public struct AntigravityTranscriptMetrics: Equatable, Sendable {
    public let model: String?
    public let detail: String?
    public let totalTokens: Int64?
    public let outputRateTokPerSec: Double?
    public let turnStartedAt: Date?
    public let inferredState: AgentSessionState

    public init(
        model: String?,
        detail: String?,
        totalTokens: Int64?,
        outputRateTokPerSec: Double?,
        turnStartedAt: Date?,
        inferredState: AgentSessionState
    ) {
        self.model = model
        self.detail = detail
        self.totalTokens = totalTokens
        self.outputRateTokPerSec = outputRateTokPerSec
        self.turnStartedAt = turnStartedAt
        self.inferredState = inferredState
    }
}

public enum MeonAgentActivityParser {
    public struct SocketEvent: Equatable, Sendable {
        public let sessionID: String
        public let provider: AIProviderKind
        public let agentID: MeonAgentID
        public let eventName: String
        public let title: String?
        public let model: String?
        public let requestID: String?
        public let summary: String?
        public let detail: String?
        public let toolName: String?
        public let options: [String]
        public let tokens: Int64?
        public let awaitDecision: Bool
        public let parentSessionID: String?
        public let subagentName: String?
        public let termProgram: String?
        public let jumpBundleID: String?

        public init(
            sessionID: String,
            provider: AIProviderKind,
            agentID: MeonAgentID? = nil,
            eventName: String,
            title: String? = nil,
            model: String? = nil,
            requestID: String? = nil,
            summary: String? = nil,
            detail: String? = nil,
            toolName: String? = nil,
            options: [String] = [],
            tokens: Int64? = nil,
            awaitDecision: Bool = false,
            parentSessionID: String? = nil,
            subagentName: String? = nil,
            termProgram: String? = nil,
            jumpBundleID: String? = nil
        ) {
            self.sessionID = sessionID
            self.provider = provider
            self.agentID = agentID ?? MeonAgentID.from(provider: provider)
            self.eventName = eventName
            self.title = title
            self.model = model
            self.requestID = requestID
            self.summary = summary
            self.detail = detail
            self.toolName = toolName
            self.options = options
            self.tokens = tokens
            self.awaitDecision = awaitDecision
            self.parentSessionID = parentSessionID
            self.subagentName = subagentName
            self.termProgram = termProgram
            self.jumpBundleID = jumpBundleID
        }
    }

    public static func formatElapsed(since start: Date?, now: Date = Date()) -> String? {
        guard let start else { return nil }
        let rawSecs = now.timeIntervalSince(start)
        guard rawSecs.isFinite else { return nil }
        let secs = max(0, min(rawSecs, Double(Int.max / 2)))
        if secs < 60 { return "<1m" }
        let mins = Int(secs / 60)
        if mins < 60 { return "\(mins)m" }
        let hours = mins / 60
        let remMins = mins % 60
        return remMins > 0 ? "\(hours)h \(remMins)m" : "\(hours)h"
    }

    public static func formatSessionElapsed(
        startedAt: Date?,
        updatedAt: Date,
        state: AgentSessionState,
        now: Date = Date()
    ) -> String? {
        let start = startedAt ?? updatedAt
        let endReference: Date
        switch state {
        case .completed, .error, .idle:
            endReference = max(start, updatedAt)
        default:
            endReference = now
        }
        return formatElapsed(since: start, now: endReference)
    }

    public static func terminalBundleID(forTermProgram raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let lower = trimmed.lowercased()
        if lower == "apple_terminal" || lower == "terminal" || lower == "terminal.app" {
            return "com.apple.Terminal"
        }
        if lower == "iterm.app" || lower == "iterm2" || lower == "iterm" {
            return "com.googlecode.iterm2"
        }
        if lower == "ghostty" {
            return "com.mitchellh.ghostty"
        }
        if lower == "warpterminal" || lower == "warp" {
            return "dev.warp.Warp-Stable"
        }
        if lower == "wezterm" {
            return "com.github.wez.wezterm"
        }
        if lower == "alacritty" {
            return "org.alacritty"
        }
        if lower == "kitty" {
            return "net.kovidgoyal.kitty"
        }
        if lower == "vscode" {
            return "com.microsoft.VSCode"
        }
        if lower == "cursor" {
            return "com.todesktop.230313mzl4w4u92"
        }
        if lower == "antigravity" {
            return "com.google.antigravity"
        }
        // Accept explicit bundle identifier if well-formed
        if trimmed.contains("."), !trimmed.contains("/"), !trimmed.contains(" ") {
            return trimmed
        }
        return nil
    }

    public static func outputRateSymbolName(for tokPerSec: Double) -> String {
        if tokPerSec < 20 { return "tortoise.circle" }
        if tokPerSec < 60 { return "hare.circle" }
        if tokPerSec < 120 { return "car.circle" }
        return "airplane.circle"
    }

    private struct TranscriptStep {
        let rowType: String
        let createdAt: Date?
        let model: String?
        let inputTokens: Int64
        let cacheReadTokens: Int64
        let outputTokens: Int64
        let toolCalls: [[String: Any]]
        let content: String
        let thinking: String
    }

    public static func parseISO8601Fast(_ raw: String) -> Date? {
        let bytes = Array(raw.utf8)
        let count = bytes.count
        guard count >= 19 else { return nil }

        @inline(__always)
        func digit2(_ offset: Int) -> Int? {
            let a = Int(bytes[offset]) - 48
            let b = Int(bytes[offset + 1]) - 48
            guard (0...9).contains(a), (0...9).contains(b) else { return nil }
            return a * 10 + b
        }

        @inline(__always)
        func digit4(_ offset: Int) -> Int? {
            guard let hi = digit2(offset), let lo = digit2(offset + 2) else { return nil }
            return hi * 100 + lo
        }

        guard let year = digit4(0),
              bytes[4] == 45, // '-'
              let month = digit2(5),
              bytes[7] == 45, // '-'
              let day = digit2(8),
              bytes[10] == 84 || bytes[10] == 32, // 'T' or ' '
              let hour = digit2(11),
              bytes[13] == 58, // ':'
              let minute = digit2(14),
              bytes[16] == 58, // ':'
              let second = digit2(17),
              (1...12).contains(month),
              (1...31).contains(day),
              (0...23).contains(hour),
              (0...59).contains(minute),
              (0...60).contains(second)
        else {
            return nil
        }

        var idx = 19
        var fractionalSeconds: Double = 0
        if idx < count && bytes[idx] == 46 { // '.'
            idx += 1
            let fracStart = idx
            var scale = 0.1
            while idx < count {
                let d = Int(bytes[idx]) - 48
                guard (0...9).contains(d) else { break }
                fractionalSeconds += Double(d) * scale
                scale *= 0.1
                idx += 1
            }
            guard idx > fracStart else { return nil }
        }

        var tzOffsetSeconds = 0
        guard idx < count else { return nil }
        let tzChar = bytes[idx]
        if tzChar == 90 || tzChar == 122 { // 'Z' or 'z'
            idx += 1
        } else if tzChar == 43 || tzChar == 45 { // '+' or '-'
            let sign = tzChar == 43 ? 1 : -1
            idx += 1
            guard idx + 1 < count, let tzHour = digit2(idx), (0...23).contains(tzHour) else { return nil }
            idx += 2
            var tzMinute = 0
            if idx < count {
                if bytes[idx] == 58 { // ':'
                    idx += 1
                    guard idx + 1 < count, let m = digit2(idx), (0...59).contains(m) else { return nil }
                    tzMinute = m
                    idx += 2
                } else if idx + 1 < count, let m = digit2(idx) {
                    guard (0...59).contains(m) else { return nil }
                    tzMinute = m
                    idx += 2
                } else {
                    return nil
                }
            }
            tzOffsetSeconds = sign * (tzHour * 3600 + tzMinute * 60)
        } else {
            return nil
        }

        // Reject any trailing unconsumed characters
        guard idx == count else { return nil }

        var tmValue = tm()
        tmValue.tm_year = Int32(year - 1900)
        tmValue.tm_mon = Int32(month - 1)
        tmValue.tm_mday = Int32(day)
        tmValue.tm_hour = Int32(hour)
        tmValue.tm_min = Int32(minute)
        tmValue.tm_sec = Int32(second)
        tmValue.tm_isdst = 0
        let epoch = timegm(&tmValue)
        guard epoch != -1 || (year == 1969 && month == 12 && day == 31 && hour == 23 && minute == 59 && second == 59) else {
            return nil
        }
        // Reject overflowed calendar dates such as 2026-02-31 or non-leap 02-29
        guard tmValue.tm_year == Int32(year - 1900),
              tmValue.tm_mon == Int32(month - 1),
              tmValue.tm_mday == Int32(day)
        else {
            return nil
        }
        return Date(timeIntervalSince1970: Double(epoch) - Double(tzOffsetSeconds) + fractionalSeconds)
    }

    public static func parseAntigravityTranscriptTail(
        jsonlText: String,
        isRunningHint: Bool,
        recentlyModified: Bool = false,
        transcriptModifiedAt: Date? = nil
    ) -> AntigravityTranscriptMetrics {
        func parseDate(_ raw: String?) -> Date? {
            guard let raw, !raw.isEmpty else { return nil }
            return parseISO8601Fast(raw)
        }

        var steps: [TranscriptStep] = []
        for line in jsonlText.split(whereSeparator: \.isNewline) {
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let rowType = (obj["type"] as? String) ?? ""
            let createdAt = parseDate(obj["created_at"] as? String)
            let model = (obj["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let inTok = (obj["input_tokens"] as? NSNumber)?.int64Value ?? 0
            let cacheTok = (obj["cache_read_tokens"] as? NSNumber)?.int64Value ?? 0
            let outTok = (obj["output_tokens"] as? NSNumber)?.int64Value ?? 0
            let toolCalls = obj["tool_calls"] as? [[String: Any]] ?? []
            let content = (obj["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let thinking = (obj["thinking"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            steps.append(TranscriptStep(
                rowType: rowType,
                createdAt: createdAt,
                model: (model?.isEmpty == false) ? model : nil,
                inputTokens: inTok,
                cacheReadTokens: cacheTok,
                outputTokens: outTok,
                toolCalls: toolCalls,
                content: content,
                thinking: thinking
            ))
        }

        var lastUserDate: Date?
        var turnStartedAt: Date?
        var turnMeasuredOutputTokens: Int64 = 0
        var turnMeasuredDurationSec: Double = 0
        var latestTotalTokens: Int64 = 0
        var lastModel: String?
        var lastDetail: String?
        var lastEventType: String?
        var lastPlannerHasThinkingOnly = false
        var lastPlannerHasTools = false

        for i in steps.indices {
            let step = steps[i]
            lastEventType = step.rowType

            if step.rowType == "USER_INPUT" {
                lastUserDate = step.createdAt
                turnStartedAt = step.createdAt
                turnMeasuredOutputTokens = 0
                turnMeasuredDurationSec = 0
                lastDetail = nil
                lastPlannerHasThinkingOnly = false
                lastPlannerHasTools = false
                continue
            }

            guard step.rowType == "PLANNER_RESPONSE" else { continue }

            if turnStartedAt == nil { turnStartedAt = step.createdAt }
            if let model = step.model { lastModel = model }

            let inTok = step.inputTokens
            let cacheTok = step.cacheReadTokens
            let outTok = step.outputTokens
            if inTok > 0 || cacheTok > 0 || outTok > 0 {
                latestTotalTokens = inTok + cacheTok + outTok
            }

            // `created_at` on PLANNER_RESPONSE marks step start, so duration runs until the next
            // execution step (or transcript modification date for the trailing response).
            if outTok > 0, let start = step.createdAt {
                let endDate: Date? = {
                    if i + 1 < steps.count {
                        let next = steps[i + 1]
                        guard next.rowType != "USER_INPUT",
                              (!step.toolCalls.isEmpty || next.rowType == "GENERIC" || next.rowType == "PLANNER_RESPONSE") else {
                            return nil
                        }
                        return next.createdAt
                    }
                    return transcriptModifiedAt
                }()
                if let end = endDate {
                    let dt = end.timeIntervalSince(start)
                    if dt >= 0.25 && dt <= 180.0 {
                        let stepRate = Double(outTok) / dt
                        if !(dt < 2.0 && stepRate > 250.0), stepRate <= 450.0 {
                            turnMeasuredOutputTokens += outTok
                            turnMeasuredDurationSec += dt
                        }
                    }
                }
            }

            let toolCalls = step.toolCalls
            lastPlannerHasTools = !toolCalls.isEmpty
            lastPlannerHasThinkingOnly = !step.thinking.isEmpty && step.content.isEmpty && toolCalls.isEmpty

            if !step.content.isEmpty {
                lastDetail = sanitizeSnippet(step.content)
            } else if let focusCall = toolCalls.first(where: { ($0["name"] as? String) == "update_focus" }),
                      let focusText = extractFocusArgument(from: focusCall["arguments"]) {
                lastDetail = sanitizeSnippet(focusText)
            } else if let firstTool = toolCalls.first,
                      let toolName = firstTool["name"] as? String, !toolName.isEmpty {
                lastDetail = "调用 \(toolName)"
            } else if !step.thinking.isEmpty {
                lastDetail = sanitizeSnippet(step.thinking)
            }
        }

        let rate: Double? = {
            guard turnMeasuredOutputTokens > 0, turnMeasuredDurationSec >= 0.25 else { return nil }
            let raw = Double(turnMeasuredOutputTokens) / turnMeasuredDurationSec
            guard raw >= 1.0, raw <= 450.0 else { return nil }
            return raw
        }()

        let inferredState: AgentSessionState = {
            if isRunningHint {
                if lastEventType == "USER_INPUT" || lastPlannerHasThinkingOnly {
                    return .thinking
                }
                if lastPlannerHasTools {
                    return .running
                }
                return .thinking
            }
            if recentlyModified {
                return .completed
            }
            return .idle
        }()

        return AntigravityTranscriptMetrics(
            model: lastModel,
            detail: lastDetail,
            totalTokens: latestTotalTokens > 0 ? latestTotalTokens : nil,
            outputRateTokPerSec: rate,
            turnStartedAt: turnStartedAt ?? lastUserDate,
            inferredState: inferredState
        )
    }

    private static func extractFocusArgument(from rawArgs: Any?) -> String? {
        if let dict = rawArgs as? [String: Any],
           let focus = (dict["focus"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !focus.isEmpty {
            return focus
        }
        if let argStr = rawArgs as? String,
           let data = argStr.data(using: .utf8),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let focus = (dict["focus"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !focus.isEmpty {
            return focus
        }
        return nil
    }

    private static func sanitizeSnippet(_ text: String) -> String {
        let stripped = text
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "*", with: "")
        let collapsed = stripped
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        if collapsed.count <= 84 { return collapsed }
        return String(collapsed.prefix(84)) + "…"
    }

    public static func parseSocketEvent(data: Data) -> SocketEvent? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let payload = (obj["payload"] as? [String: Any]) ?? obj
        let sessionID = (payload["session_id"] as? String)
            ?? (payload["sessionId"] as? String)
            ?? (obj["session_id"] as? String)
            ?? "default-session"
        let rawProvider = ((payload["provider"] as? String) ?? (obj["provider"] as? String) ?? "codex").lowercased()
        let canonicalAgentStr = MeonBarLayoutConfig.canonicalAgentID(rawProvider)
        let agentID: MeonAgentID = {
            if let exact = MeonAgentID(rawValue: canonicalAgentStr) { return exact }
            if rawProvider.contains("claude") { return .claudeCode }
            if rawProvider.contains("antigravity") || rawProvider.contains("agy") { return .antigravity }
            if rawProvider.contains("opencode") { return .openCode }
            if rawProvider.contains("dsh") || rawProvider.contains("deepseek") { return .dsh }
            if rawProvider.contains("cursor") { return .cursor }
            if rawProvider.contains("gemini") { return .geminiCLI }
            if rawProvider.contains("kimi") { return .kimiCode }
            if rawProvider.contains("copilot") { return .copilotCLI }
            if rawProvider.contains("devin") { return .devinCLI }
            if rawProvider.contains("grok") { return .grokBuild }
            if rawProvider.contains("qoder") { return .qoder }
            if rawProvider.contains("orca") { return .orca }
            if rawProvider.contains("workbuddy") { return .workBuddy }
            if rawProvider.contains("t3") { return .t3Code }
            if rawProvider.contains("zcode") { return .zCode }
            return .codex
        }()
        let provider: AIProviderKind = agentID.quotaProvider ?? .codex

        let eventName = (payload["hook_event_name"] as? String)
            ?? (payload["event"] as? String)
            ?? (obj["kind"] as? String)
            ?? "Activity"
        let title = (payload["session_title"] as? String) ?? (payload["title"] as? String)
        let model = payload["model"] as? String
        let requestID = (obj["eventID"] as? String)
            ?? (payload["request_id"] as? String)
            ?? (payload["approval_id"] as? String)
            ?? (payload["interaction_id"] as? String)
        let summary = (payload["summary"] as? String) ?? (payload["question"] as? String) ?? (payload["tool_name"] as? String)
        let detail = (payload["detail"] as? String) ?? (payload["command"] as? String)
        let toolName = payload["tool_name"] as? String
        let options = (payload["options"] as? [String]) ?? []
        let tokens = (payload["output_tokens"] as? NSNumber)?.int64Value
            ?? (payload["tokens"] as? NSNumber)?.int64Value
        let awaitDecision = (obj["awaitDecision"] as? Bool) ?? (requestID != nil && (eventName.contains("Approval") || eventName.contains("Permission") || eventName.contains("Question")))
        let parentSessionID = (payload["parent_session_id"] as? String)
            ?? (payload["parentSessionId"] as? String)
            ?? (obj["parent_session_id"] as? String)
            ?? (obj["parentSessionId"] as? String)
        let subagentName = (payload["agent_name"] as? String)
            ?? (payload["subagent_name"] as? String)
            ?? (payload["role"] as? String)
        let envDict = (payload["env"] as? [String: Any]) ?? (obj["env"] as? [String: Any])
        let termProgram = (payload["term_program"] as? String)
            ?? (payload["termProgram"] as? String)
            ?? (payload["TERM_PROGRAM"] as? String)
            ?? (obj["term_program"] as? String)
            ?? (obj["termProgram"] as? String)
            ?? (obj["TERM_PROGRAM"] as? String)
            ?? (envDict?["TERM_PROGRAM"] as? String)
        let explicitBundleID = (payload["terminal_bundle_id"] as? String)
            ?? (payload["bundle_id"] as? String)
            ?? (obj["terminal_bundle_id"] as? String)
        let jumpBundleID = explicitBundleID.flatMap { terminalBundleID(forTermProgram: $0) }
            ?? terminalBundleID(forTermProgram: termProgram)

        return SocketEvent(
            sessionID: sessionID,
            provider: provider,
            agentID: agentID,
            eventName: eventName,
            title: title,
            model: model,
            requestID: requestID,
            summary: summary,
            detail: detail,
            toolName: toolName,
            options: options,
            tokens: tokens,
            awaitDecision: awaitDecision,
            parentSessionID: parentSessionID,
            subagentName: subagentName,
            termProgram: termProgram,
            jumpBundleID: jumpBundleID
        )
    }

    public static func parseCodexSessionIndex(
        jsonlText: String,
        limit: Int = 8,
        now: Date = Date()
    ) -> [AgentSessionItem] {
        var items: [AgentSessionItem] = []
        for line in jsonlText.split(whereSeparator: \.isNewline).suffix(limit) {
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = obj["id"] as? String else { continue }
            let title = (obj["thread_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let updatedAt = (obj["updated_at"] as? String).flatMap { parseISO8601Fast($0) } ?? Date.distantPast
            items.append(AgentSessionItem(
                id: "codex:\(id)",
                provider: .codex,
                title: (title?.isEmpty == false ? title! : "Codex 会话"),
                state: now.timeIntervalSince(updatedAt) < 120 ? .running : .idle,
                updatedAt: updatedAt,
                jumpBundleID: "com.openai.codex",
                agentID: .codex
            ))
        }
        return items.sorted { $0.updatedAt > $1.updatedAt }
    }
}

public struct MeonObservedSessionCandidate: Equatable, Sendable {
    public let item: AgentSessionItem
    public let isActivelyRunningNow: Bool
    public let activityWatermark: Date
    public let transcriptByteCount: UInt64

    public init(
        item: AgentSessionItem,
        isActivelyRunningNow: Bool,
        activityWatermark: Date,
        transcriptByteCount: UInt64 = 0
    ) {
        self.item = item
        self.isActivelyRunningNow = isActivelyRunningNow
        self.activityWatermark = activityWatermark
        self.transcriptByteCount = transcriptByteCount
    }
}

public struct MeonSessionAdmissionTracker: Sendable {
    public struct BaselineSnapshot: Equatable, Sendable {
        public var activityWatermark: Date
        public var transcriptByteCount: UInt64

        public init(activityWatermark: Date, transcriptByteCount: UInt64) {
            self.activityWatermark = activityWatermark
            self.transcriptByteCount = transcriptByteCount
        }
    }

    public let launchDate: Date
    public private(set) var hasSeededBaseline: Bool = false
    public private(set) var baselineByID: [String: BaselineSnapshot] = [:]
    public private(set) var admittedIDs: Set<String> = []

    public init(launchDate: Date = Date()) {
        self.launchDate = launchDate
    }

    public mutating func admitLive(id: String) {
        admittedIDs.insert(id)
    }

    public mutating func dismiss(ids: Set<String>, latestSnapshots: [String: BaselineSnapshot]) {
        admittedIDs.subtract(ids)
        for id in ids {
            if let snap = latestSnapshots[id] {
                baselineByID[id] = snap
            }
        }
    }

    public static let staleSocketActiveTimeoutSeconds: TimeInterval = 15 * 60

    public mutating func reconcile(
        candidates: [MeonObservedSessionCandidate],
        liveSocketSessions: [String: AgentSessionItem],
        liveSocketSubagentsByParent: [String: [AgentSubagentItem]] = [:],
        now: Date = Date()
    ) -> [AgentSessionItem] {
        var resolvedByID: [String: AgentSessionItem] = [:]
        var candidateSubagentsByParent: [String: [AgentSubagentItem]] = [:]
        var candidateItemsByID: [String: AgentSessionItem] = [:]
        for c in candidates {
            candidateSubagentsByParent[c.item.id] = c.item.subagents
            candidateItemsByID[c.item.id] = c.item
        }

        if !hasSeededBaseline {
            hasSeededBaseline = true
            for candidate in candidates {
                let id = candidate.item.id
                baselineByID[id] = BaselineSnapshot(
                    activityWatermark: candidate.activityWatermark,
                    transcriptByteCount: candidate.transcriptByteCount
                )
                let hasActiveSubagent = candidate.item.subagents.contains { $0.state.isActive || $0.state.needsAttention }
                if candidate.isActivelyRunningNow || hasActiveSubagent {
                    admittedIDs.insert(id)
                    resolvedByID[id] = candidate.item
                }
            }
        } else {
            for candidate in candidates {
                let id = candidate.item.id
                let currentSnap = BaselineSnapshot(
                    activityWatermark: candidate.activityWatermark,
                    transcriptByteCount: candidate.transcriptByteCount
                )
                let hasActiveSubagent = candidate.item.subagents.contains { $0.state.isActive || $0.state.needsAttention }

                if admittedIDs.contains(id) {
                    baselineByID[id] = currentSnap
                    var item = candidate.item
                    if !candidate.isActivelyRunningNow && !hasActiveSubagent && item.state == .idle {
                        item.state = .completed
                    }
                    resolvedByID[id] = item
                } else if let base = baselineByID[id] {
                    let watermarkAdvanced = candidate.activityWatermark > base.activityWatermark.addingTimeInterval(1.0)
                    let bytesGrew = candidate.transcriptByteCount > base.transcriptByteCount
                    if candidate.isActivelyRunningNow || hasActiveSubagent || watermarkAdvanced || bytesGrew {
                        admittedIDs.insert(id)
                        baselineByID[id] = currentSnap
                        var item = candidate.item
                        if !candidate.isActivelyRunningNow && !hasActiveSubagent && item.state == .idle {
                            item.state = .completed
                        }
                        resolvedByID[id] = item
                    }
                } else {
                    baselineByID[id] = currentSnap
                    let createdAfterLaunch = candidate.activityWatermark >= launchDate.addingTimeInterval(-5.0)
                    if candidate.isActivelyRunningNow || hasActiveSubagent || createdAfterLaunch {
                        admittedIDs.insert(id)
                        var item = candidate.item
                        if !candidate.isActivelyRunningNow && !hasActiveSubagent && item.state == .idle {
                            item.state = .completed
                        }
                        resolvedByID[id] = item
                    }
                }
            }
        }

        for (id, sockItem) in liveSocketSessions {
            if candidateItemsByID[id] == nil,
               sockItem.state.isActive,
               now.timeIntervalSince(sockItem.updatedAt) > Self.staleSocketActiveTimeoutSeconds {
                admittedIDs.remove(id)
                continue
            }
            admittedIDs.insert(id)
            var merged = sockItem
            if merged.subagents.isEmpty, let passiveSubs = candidateSubagentsByParent[id] {
                merged.subagents = passiveSubs
            }
            resolvedByID[id] = merged
        }

        for (parentID, rawSockSubs) in liveSocketSubagentsByParent {
            let sockSubs = rawSockSubs.filter { sub in
                !(sub.state.isActive && now.timeIntervalSince(sub.updatedAt) > Self.staleSocketActiveTimeoutSeconds)
            }
            guard !sockSubs.isEmpty else { continue }
            admittedIDs.insert(parentID)
            if var existing = resolvedByID[parentID] ?? candidateItemsByID[parentID] {
                var byID = Dictionary(existing.subagents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                for sub in sockSubs { byID[sub.id] = sub }
                existing.subagents = Array(byID.values).sorted { lhs, rhs in
                    let p0 = sortPriority(lhs.state)
                    let p1 = sortPriority(rhs.state)
                    if p0 != p1 { return p0 < p1 }
                    return lhs.updatedAt > rhs.updatedAt
                }
                resolvedByID[parentID] = existing
            }
        }

        let sorted = resolvedByID.values
            .filter { admittedIDs.contains($0.id) }
            .sorted { lhs, rhs in
                let p0 = sortPriority(lhs.state)
                let p1 = sortPriority(rhs.state)
                if p0 != p1 { return p0 < p1 }
                return lhs.updatedAt > rhs.updatedAt
            }
        return Array(sorted.prefix(16))
    }

    private func sortPriority(_ state: AgentSessionState) -> Int {
        if state.needsAttention { return 0 }
        if state.isActive { return 1 }
        if state == .completed { return 2 }
        return 3
    }
}
