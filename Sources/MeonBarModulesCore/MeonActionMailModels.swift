import Foundation

// MARK: - User Configuration

public struct MeonActionMailConfig: Codable, Equatable, Sendable {
    public var accountEmail: String
    public var imapHost: String
    public var imapPort: UInt16
    public var smtpHost: String
    public var smtpPort: UInt16
    public var pollIntervalSeconds: Int
    public var lookbackDays: Int
    public var autoCopyVerificationCodes: Bool
    public var autoPopupOnEphemeralMail: Bool
    public var autoArchiveRoutineNoise: Bool
    public var invoiceSaveDirectory: String
    public var enableAIEnrichment: Bool
    public var aiBaseURL: String
    public var aiModel: String
    public var mutedSenders: [String]
    public var whitelistedSenders: [String]

    public static let pollIntervalRange: ClosedRange<Int> = 20...300
    public static let lookbackDaysRange: ClosedRange<Int> = 3...60
    public static let defaultAIBaseURL = "https://aihubmix.com/v1"
    public static let defaultAIModel = "gpt-4o-mini"

    public init(
        accountEmail: String = "",
        imapHost: String = "imap.gmail.com",
        imapPort: UInt16 = 993,
        smtpHost: String = "smtp.gmail.com",
        smtpPort: UInt16 = 465,
        pollIntervalSeconds: Int = 45,
        lookbackDays: Int = 14,
        autoCopyVerificationCodes: Bool = true,
        autoPopupOnEphemeralMail: Bool = true,
        autoArchiveRoutineNoise: Bool = true,
        invoiceSaveDirectory: String = "~/Downloads/Invoices",
        enableAIEnrichment: Bool = true,
        aiBaseURL: String = MeonActionMailConfig.defaultAIBaseURL,
        aiModel: String = MeonActionMailConfig.defaultAIModel,
        mutedSenders: [String] = [],
        whitelistedSenders: [String] = []
    ) {
        self.accountEmail = accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        self.imapHost = imapHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "imap.gmail.com" : imapHost.trimmingCharacters(in: .whitespacesAndNewlines)
        self.imapPort = imapPort == 0 ? 993 : imapPort
        self.smtpHost = smtpHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "smtp.gmail.com" : smtpHost.trimmingCharacters(in: .whitespacesAndNewlines)
        self.smtpPort = smtpPort == 0 ? 465 : smtpPort
        self.pollIntervalSeconds = Self.clampPollInterval(pollIntervalSeconds)
        self.lookbackDays = Self.clampLookbackDays(lookbackDays)
        self.autoCopyVerificationCodes = autoCopyVerificationCodes
        self.autoPopupOnEphemeralMail = autoPopupOnEphemeralMail
        self.autoArchiveRoutineNoise = autoArchiveRoutineNoise
        let dir = invoiceSaveDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        self.invoiceSaveDirectory = dir.isEmpty ? "~/Downloads/Invoices" : dir
        self.enableAIEnrichment = enableAIEnrichment
        let cleanBase = aiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.aiBaseURL = cleanBase.isEmpty ? Self.defaultAIBaseURL : cleanBase
        let model = aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        self.aiModel = model.isEmpty ? Self.defaultAIModel : model
        self.mutedSenders = Self.normalizeRuleList(mutedSenders)
        self.whitelistedSenders = Self.normalizeRuleList(whitelistedSenders)
    }

    private enum CodingKeys: String, CodingKey {
        case accountEmail, imapHost, imapPort, smtpHost, smtpPort
        case pollIntervalSeconds, lookbackDays
        case autoCopyVerificationCodes, autoPopupOnEphemeralMail, autoArchiveRoutineNoise
        case invoiceSaveDirectory
        case enableAIEnrichment, enableGeminiEnrichment
        case aiBaseURL, aiModel, geminiModel
        case mutedSenders, whitelistedSenders
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let email = try c.decodeIfPresent(String.self, forKey: .accountEmail) ?? ""
        let imapH = try c.decodeIfPresent(String.self, forKey: .imapHost) ?? "imap.gmail.com"
        let imapP = try c.decodeIfPresent(UInt16.self, forKey: .imapPort) ?? 993
        let smtpH = try c.decodeIfPresent(String.self, forKey: .smtpHost) ?? "smtp.gmail.com"
        let smtpP = try c.decodeIfPresent(UInt16.self, forKey: .smtpPort) ?? 465
        let poll = try c.decodeIfPresent(Int.self, forKey: .pollIntervalSeconds) ?? 45
        let lookback = try c.decodeIfPresent(Int.self, forKey: .lookbackDays) ?? 14
        let autoCopy = try c.decodeIfPresent(Bool.self, forKey: .autoCopyVerificationCodes) ?? true
        let autoPop = try c.decodeIfPresent(Bool.self, forKey: .autoPopupOnEphemeralMail) ?? true
        let autoMute = try c.decodeIfPresent(Bool.self, forKey: .autoArchiveRoutineNoise) ?? true
        let invDir = try c.decodeIfPresent(String.self, forKey: .invoiceSaveDirectory) ?? "~/Downloads/Invoices"
        let enableAI = try c.decodeIfPresent(Bool.self, forKey: .enableAIEnrichment)
            ?? (try c.decodeIfPresent(Bool.self, forKey: .enableGeminiEnrichment))
            ?? true
        let baseURL = try c.decodeIfPresent(String.self, forKey: .aiBaseURL) ?? Self.defaultAIBaseURL
        let model = try c.decodeIfPresent(String.self, forKey: .aiModel) ?? Self.defaultAIModel
        let muted = try c.decodeIfPresent([String].self, forKey: .mutedSenders) ?? []
        let white = try c.decodeIfPresent([String].self, forKey: .whitelistedSenders) ?? []

        self.init(
            accountEmail: email,
            imapHost: imapH,
            imapPort: imapP,
            smtpHost: smtpH,
            smtpPort: smtpP,
            pollIntervalSeconds: poll,
            lookbackDays: lookback,
            autoCopyVerificationCodes: autoCopy,
            autoPopupOnEphemeralMail: autoPop,
            autoArchiveRoutineNoise: autoMute,
            invoiceSaveDirectory: invDir,
            enableAIEnrichment: enableAI,
            aiBaseURL: baseURL,
            aiModel: model,
            mutedSenders: muted,
            whitelistedSenders: white
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(accountEmail, forKey: .accountEmail)
        try c.encode(imapHost, forKey: .imapHost)
        try c.encode(imapPort, forKey: .imapPort)
        try c.encode(smtpHost, forKey: .smtpHost)
        try c.encode(smtpPort, forKey: .smtpPort)
        try c.encode(pollIntervalSeconds, forKey: .pollIntervalSeconds)
        try c.encode(lookbackDays, forKey: .lookbackDays)
        try c.encode(autoCopyVerificationCodes, forKey: .autoCopyVerificationCodes)
        try c.encode(autoPopupOnEphemeralMail, forKey: .autoPopupOnEphemeralMail)
        try c.encode(autoArchiveRoutineNoise, forKey: .autoArchiveRoutineNoise)
        try c.encode(invoiceSaveDirectory, forKey: .invoiceSaveDirectory)
        try c.encode(enableAIEnrichment, forKey: .enableAIEnrichment)
        try c.encode(aiBaseURL, forKey: .aiBaseURL)
        try c.encode(aiModel, forKey: .aiModel)
        try c.encode(mutedSenders, forKey: .mutedSenders)
        try c.encode(whitelistedSenders, forKey: .whitelistedSenders)
    }

    public static func resolveChatCompletionsURL(baseURL: String) -> URL? {
        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        if trimmed.lowercased().hasSuffix("/chat/completions") {
            return URL(string: trimmed)
        }
        if let url = URL(string: trimmed), url.path.isEmpty || url.path == "/" {
            return URL(string: trimmed + "/v1/chat/completions")
        }
        return URL(string: trimmed + "/chat/completions")
    }

    /// Xiaomi MiMo (`mimo-v2.6-flash` / `mimo-v2.6-pro`) enables reasoning chain by default;
    /// passing `"thinking": {"type": "disabled"}` avoids latency and token-budget truncation for short JSON tasks.
    public static func shouldDisableThinking(model: String, baseURL: String) -> Bool {
        let lowerModel = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowerBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lowerModel.contains("mimo") || lowerBase.contains("xiaomimimo")
    }

    /// Strips `<think>...</think>` reasoning blocks and Markdown code fences before extracting a `{...}` JSON object.
    public static func extractModelJSONObject(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let regex = try? NSRegularExpression(pattern: #"(?is)<think>.*?</think>"#) {
            let range = NSRange(s.startIndex..<s.endIndex, in: s)
            s = regex.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let strayClose = s.range(of: "</think>", options: [.caseInsensitive, .backwards]) {
            s = String(s[strayClose.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if s.lowercased().hasPrefix("<think>"),
                  let brace = s.firstIndex(of: "{") {
            s = String(s[brace...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if s.hasPrefix("```") {
            if let firstNewline = s.firstIndex(of: "\n") {
                s = String(s[s.index(after: firstNewline)...])
            }
            if let closing = s.range(of: "```", options: .backwards) {
                s = String(s[..<closing.lowerBound])
            }
        }
        if let firstBrace = s.firstIndex(of: "{"),
           let lastBrace = s.lastIndex(of: "}"),
           firstBrace <= lastBrace {
            return String(s[firstBrace...lastBrace])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func clampPollInterval(_ value: Int) -> Int {
        min(max(value, pollIntervalRange.lowerBound), pollIntervalRange.upperBound)
    }

    public static func clampLookbackDays(_ value: Int) -> Int {
        min(max(value, lookbackDaysRange.lowerBound), lookbackDaysRange.upperBound)
    }

    public static func sanitizeAppPassword(_ raw: String) -> String {
        raw.filter { !$0.isWhitespace && $0 != "\0" }
    }

    public static func normalizeRuleList(_ items: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in items {
            let clean = item.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !clean.isEmpty, seen.insert(clean).inserted else { continue }
            result.append(clean)
        }
        return result
    }

    public func isSenderMuted(_ email: String) -> Bool {
        let lower = email.lowercased()
        for rule in mutedSenders {
            if rule.hasPrefix("@") {
                if lower.hasSuffix(rule) { return true }
            } else if lower == rule {
                return true
            }
        }
        return false
    }

    public func isSenderWhitelisted(_ email: String) -> Bool {
        let lower = email.lowercased()
        for rule in whitelistedSenders {
            if rule.hasPrefix("@") {
                if lower.hasSuffix(rule) { return true }
            } else if lower == rule {
                return true
            }
        }
        return false
    }

    public var resolvedInvoiceDirectoryPath: String {
        NSString(string: invoiceSaveDirectory).expandingTildeInPath
    }
}

// MARK: - Raw Mail & MIME Structures

public struct ActionMailPDFPart: Codable, Equatable, Sendable {
    public let sectionID: String
    public let filename: String
    public let encoding: String
    public let inlineBase64: String?

    public init(sectionID: String, filename: String, encoding: String = "BASE64", inlineBase64: String? = nil) {
        self.sectionID = sectionID
        self.filename = filename
        self.encoding = encoding
        self.inlineBase64 = inlineBase64
    }
}

public struct ExtractedMailLink: Codable, Equatable, Sendable {
    public let label: String
    public let url: URL

    public init(label: String, url: URL) {
        self.label = label
        self.url = url
    }
}

public struct ActionMailRawMessage: Codable, Equatable, Sendable, Identifiable {
    public let uid: UInt64
    public let gmailMessageHexID: String?
    public let gmailThreadID: String?
    public let senderName: String
    public let senderEmail: String
    public let subject: String
    public let bodyText: String
    public let extractedLinks: [ExtractedMailLink]
    public let pdfParts: [ActionMailPDFPart]
    public let receivedAt: Date
    public let isUnread: Bool
    public let listUnsubscribeHeader: String?
    public let listUnsubscribePostHeader: String?
    public let precedenceHeader: String?
    public let messageIDHeader: String?
    public let referencesHeader: String?

    public var id: UInt64 { uid }

    public init(
        uid: UInt64,
        gmailMessageHexID: String? = nil,
        gmailThreadID: String? = nil,
        senderName: String,
        senderEmail: String,
        subject: String,
        bodyText: String,
        extractedLinks: [ExtractedMailLink] = [],
        pdfParts: [ActionMailPDFPart] = [],
        receivedAt: Date,
        isUnread: Bool = true,
        listUnsubscribeHeader: String? = nil,
        listUnsubscribePostHeader: String? = nil,
        precedenceHeader: String? = nil,
        messageIDHeader: String? = nil,
        referencesHeader: String? = nil
    ) {
        self.uid = uid
        self.gmailMessageHexID = gmailMessageHexID
        self.gmailThreadID = gmailThreadID
        self.senderName = senderName
        self.senderEmail = senderEmail.lowercased()
        self.subject = subject
        self.bodyText = bodyText
        self.extractedLinks = extractedLinks
        self.pdfParts = pdfParts
        self.receivedAt = receivedAt
        self.isUnread = isUnread
        self.listUnsubscribeHeader = listUnsubscribeHeader
        self.listUnsubscribePostHeader = listUnsubscribePostHeader
        self.precedenceHeader = precedenceHeader
        self.messageIDHeader = messageIDHeader
        self.referencesHeader = referencesHeader
    }

    public var gmailWebURL: URL? {
        if let hex = gmailMessageHexID, !hex.isEmpty {
            return URL(string: "https://mail.google.com/mail/u/0/#inbox/\(hex)")
        }
        let encoded = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://mail.google.com/mail/u/0/#search/\(encoded)")
    }

    public var displaySender: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return senderEmail.split(separator: "@").first.map(String.init) ?? senderEmail
    }
}

// MARK: - Unsubscribe Directives

public enum ActionMailUnsubscribeMethod: Codable, Equatable, Sendable {
    case rfc8058OneClick(URL)
    case mailto(address: String, subject: String?, body: String?)
    case webPage(URL)

    public var supportsSilentOneClick: Bool {
        switch self {
        case .rfc8058OneClick, .mailto:
            return true
        case .webPage:
            return false
        }
    }
}

// MARK: - AI Enrichment Override

public struct ActionMailAIEnrichment: Codable, Equatable, Sendable {
    public enum Category: String, Codable, Sendable {
        case needReply = "need_reply"
        case criticalNotice = "critical_notice"
        case routineIgnore = "routine_ignore"
    }

    public let category: Category
    public let summary: String
    public let suggestedReplies: [String]

    public init(category: Category, summary: String, suggestedReplies: [String] = []) {
        self.category = category
        self.summary = summary
        self.suggestedReplies = suggestedReplies
    }
}

// MARK: - 4-Layer Action Cards & Drawers

public struct ActionMailEphemeralCard: Equatable, Sendable, Identifiable {
    public enum Payload: Equatable, Sendable {
        case verificationCode(code: String)
        case magicLink(url: URL, buttonTitle: String)
        case routineSignIn(detail: String)
    }

    public let id: String
    public let uid: UInt64
    public let serviceName: String
    public let subject: String
    public let receivedAt: Date
    public let gmailWebURL: URL?
    public let payload: Payload

    public init(
        uid: UInt64,
        serviceName: String,
        subject: String,
        receivedAt: Date,
        gmailWebURL: URL?,
        payload: Payload
    ) {
        self.id = "ephemeral-\(uid)"
        self.uid = uid
        self.serviceName = serviceName
        self.subject = subject
        self.receivedAt = receivedAt
        self.gmailWebURL = gmailWebURL
        self.payload = payload
    }

    public var isHighPriorityPopupTrigger: Bool {
        switch payload {
        case .verificationCode, .magicLink:
            return true
        case .routineSignIn:
            return false
        }
    }
}

public struct ActionMailDecisionCard: Equatable, Sendable, Identifiable {
    public enum AlertSeverity: String, Codable, Equatable, Sendable {
        case critical
        case warning
        case normal
    }

    public enum Kind: Equatable, Sendable {
        case figmaAccessOrSeat(requester: String, targetName: String, isPaidSeat: Bool, approvalURL: URL?)
        case figmaCommentDigest(fileName: String, latestActor: String, totalCount: Int, desktopURL: URL?, webURL: URL?)
        case ecommerceDeadline(platform: String, actionTitle: String, detailURL: URL?)
        case accountAlert(severity: AlertSeverity, title: String, subtitle: String, actionURL: URL?)
        case scheduleInvite(organizer: String, title: String, meetingURL: URL?)
        case humanReply(
            senderName: String,
            senderEmail: String,
            summary: String,
            suggestedReplies: [String],
            replySubject: String,
            messageIDHeader: String?,
            referencesHeader: String?
        )
    }

    public let id: String
    public let uids: [UInt64]
    public let receivedAt: Date
    public let gmailWebURL: URL?
    public let kind: Kind

    public init(
        id: String,
        uids: [UInt64],
        receivedAt: Date,
        gmailWebURL: URL?,
        kind: Kind
    ) {
        self.id = id
        self.uids = uids
        self.receivedAt = receivedAt
        self.gmailWebURL = gmailWebURL
        self.kind = kind
    }

    public var isCritical: Bool {
        switch kind {
        case let .figmaAccessOrSeat(_, _, isPaidSeat, _):
            return isPaidSeat
        case .ecommerceDeadline:
            return true
        case let .accountAlert(severity, _, _, _):
            return severity == .critical
        default:
            return false
        }
    }
}

public struct ActionMailInvoiceItem: Equatable, Sendable, Identifiable {
    public let uid: UInt64
    public let merchant: String
    public let amountValue: Double?
    public let amountText: String?
    public let invoiceNumber: String?
    public let pdfParts: [ActionMailPDFPart]
    public let downloadURL: URL?
    public let receivedAt: Date
    public let gmailWebURL: URL?

    public var id: UInt64 { uid }

    public init(
        uid: UInt64,
        merchant: String,
        amountValue: Double?,
        amountText: String?,
        invoiceNumber: String?,
        pdfParts: [ActionMailPDFPart],
        downloadURL: URL?,
        receivedAt: Date,
        gmailWebURL: URL?
    ) {
        self.uid = uid
        self.merchant = merchant
        self.amountValue = amountValue
        self.amountText = amountText
        self.invoiceNumber = invoiceNumber
        self.pdfParts = pdfParts
        self.downloadURL = downloadURL
        self.receivedAt = receivedAt
        self.gmailWebURL = gmailWebURL
    }
}

public struct ActionMailTravelItem: Equatable, Sendable, Identifiable {
    public let uid: UInt64
    public let provider: String
    public let title: String
    public let referenceCode: String?
    public let receivedAt: Date
    public let gmailWebURL: URL?

    public var id: UInt64 { uid }

    public init(
        uid: UInt64,
        provider: String,
        title: String,
        referenceCode: String?,
        receivedAt: Date,
        gmailWebURL: URL?
    ) {
        self.uid = uid
        self.provider = provider
        self.title = title
        self.referenceCode = referenceCode
        self.receivedAt = receivedAt
        self.gmailWebURL = gmailWebURL
    }
}

public struct ActionMailSubscriptionGroup: Equatable, Sendable, Identifiable {
    public let senderEmail: String
    public let senderName: String
    public let uids: [UInt64]
    public let unreadCount: Int
    public let latestSubject: String
    public let latestReceivedAt: Date
    public let unsubscribeMethod: ActionMailUnsubscribeMethod?

    public var id: String { senderEmail }

    public init(
        senderEmail: String,
        senderName: String,
        uids: [UInt64],
        unreadCount: Int,
        latestSubject: String,
        latestReceivedAt: Date,
        unsubscribeMethod: ActionMailUnsubscribeMethod?
    ) {
        self.senderEmail = senderEmail
        self.senderName = senderName
        self.uids = uids
        self.unreadCount = unreadCount
        self.latestSubject = latestSubject
        self.latestReceivedAt = latestReceivedAt
        self.unsubscribeMethod = unsubscribeMethod
    }
}

public struct ActionMailMutedItem: Equatable, Sendable, Identifiable {
    public enum Reason: String, Codable, Equatable, Sendable {
        case termsUpdate = "条款更新"
        case refundCompleted = "退款到账"
        case paidReceipt = "常规收据"
        case survey = "调查问卷"
        case userMuted = "静默名单"
    }

    public let uid: UInt64
    public let senderName: String
    public let senderEmail: String
    public let subject: String
    public let reason: Reason
    public let receivedAt: Date
    public let gmailWebURL: URL?

    public var id: UInt64 { uid }

    public init(
        uid: UInt64,
        senderName: String,
        senderEmail: String,
        subject: String,
        reason: Reason,
        receivedAt: Date,
        gmailWebURL: URL?
    ) {
        self.uid = uid
        self.senderName = senderName
        self.senderEmail = senderEmail
        self.subject = subject
        self.reason = reason
        self.receivedAt = receivedAt
        self.gmailWebURL = gmailWebURL
    }
}

public struct ActionMailSnapshot: Equatable, Sendable {
    public var ephemeralCards: [ActionMailEphemeralCard]
    public var decisionCards: [ActionMailDecisionCard]
    public var invoices: [ActionMailInvoiceItem]
    public var travelItems: [ActionMailTravelItem]
    public var subscriptionGroups: [ActionMailSubscriptionGroup]
    public var autoMutedItems: [ActionMailMutedItem]
    public var lastSyncedAt: Date?

    public init(
        ephemeralCards: [ActionMailEphemeralCard] = [],
        decisionCards: [ActionMailDecisionCard] = [],
        invoices: [ActionMailInvoiceItem] = [],
        travelItems: [ActionMailTravelItem] = [],
        subscriptionGroups: [ActionMailSubscriptionGroup] = [],
        autoMutedItems: [ActionMailMutedItem] = [],
        lastSyncedAt: Date? = nil
    ) {
        self.ephemeralCards = ephemeralCards
        self.decisionCards = decisionCards
        self.invoices = invoices
        self.travelItems = travelItems
        self.subscriptionGroups = subscriptionGroups
        self.autoMutedItems = autoMutedItems
        self.lastSyncedAt = lastSyncedAt
    }

    public static let empty = ActionMailSnapshot()

    /// Only ephemeral & decision items count toward the Dock badge; drawers and noise never cause badge anxiety.
    public var dockActionBadgeCount: Int {
        ephemeralCards.count + decisionCards.count
    }

    public var hasFreshVerificationOrMagicLink: Bool {
        ephemeralCards.contains { $0.isHighPriorityPopupTrigger }
    }

    public var hasCriticalDecision: Bool {
        decisionCards.contains { $0.isCritical }
    }

    public var totalSubscriptionMessages: Int {
        subscriptionGroups.reduce(0) { $0 + $1.uids.count }
    }

    public var oneClickUnsubscribeGroups: [ActionMailSubscriptionGroup] {
        subscriptionGroups.filter { $0.unsubscribeMethod?.supportsSilentOneClick == true }
    }

    public var totalInvoiceAmountRMB: Double {
        invoices.compactMap(\.amountValue).reduce(0, +)
    }

    public static func previewShowcase(now: Date = Date()) -> ActionMailSnapshot {
        ActionMailSnapshot(
            ephemeralCards: [
                ActionMailEphemeralCard(
                    uid: 9101,
                    serviceName: "Acme Cloud",
                    subject: "Acme Cloud 登录验证码",
                    receivedAt: now.addingTimeInterval(-45),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b101"),
                    payload: .verificationCode(code: "123456")
                ),
            ],
            decisionCards: [
                ActionMailDecisionCard(
                    id: "figma-access-9102",
                    uids: [9102],
                    receivedAt: now.addingTimeInterval(-900),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b102"),
                    kind: .figmaAccessOrSeat(
                        requester: "Acme Studio",
                        targetName: "Acme_Design_System",
                        isPaidSeat: false,
                        approvalURL: URL(string: "https://www.figma.com/files")
                    )
                ),
                ActionMailDecisionCard(
                    id: "figma-comments-acme",
                    uids: [9103, 9104, 9105, 9106],
                    receivedAt: now.addingTimeInterval(-1800),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b106"),
                    kind: .figmaCommentDigest(
                        fileName: "Acme_Design_System",
                        latestActor: "Alex Chen",
                        totalCount: 4,
                        desktopURL: URL(string: "figma://file/ExampleFile01/Acme_Design_System"),
                        webURL: URL(string: "https://www.figma.com/design/ExampleFile01/Acme_Design_System")
                    )
                ),
                ActionMailDecisionCard(
                    id: "ecom-9107",
                    uids: [9107],
                    receivedAt: now.addingTimeInterval(-5400),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b107"),
                    kind: .ecommerceDeadline(
                        platform: "淘宝售后",
                        actionTitle: "卖家已同意协议，需寄回退货并填单号",
                        detailURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b107")
                    )
                ),
                ActionMailDecisionCard(
                    id: "human-9108",
                    uids: [9108],
                    receivedAt: now.addingTimeInterval(-7200),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b108"),
                    kind: .humanReply(
                        senderName: "林晓",
                        senderEmail: "alex.lin@example.com",
                        summary: "约周四下午 15:00 沟通产品设计合作细节",
                        suggestedReplies: [
                            "好的，周四下午 15:00 没问题，届时线上见。",
                            "周四下午已有安排，看周五同时间方便吗？",
                        ],
                        replySubject: "Re: 产品设计合作沟通",
                        messageIDHeader: "<msg-9108@example.com>",
                        referencesHeader: "<msg-9108@example.com>"
                    )
                ),
            ],
            invoices: [
                ActionMailInvoiceItem(
                    uid: 9201,
                    merchant: "示例餐饮有限公司",
                    amountValue: 383.40,
                    amountText: "¥383.40",
                    invoiceNumber: "0000000000000001",
                    pdfParts: [ActionMailPDFPart(sectionID: "2", filename: "示例餐饮_383.40.pdf")],
                    downloadURL: nil,
                    receivedAt: now.addingTimeInterval(-14_400),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b201")
                ),
                ActionMailInvoiceItem(
                    uid: 9202,
                    merchant: "晴空茶室电子发票",
                    amountValue: 268.00,
                    amountText: "¥268.00",
                    invoiceNumber: nil,
                    pdfParts: [ActionMailPDFPart(sectionID: "2", filename: "晴空茶室_268.00.pdf")],
                    downloadURL: nil,
                    receivedAt: now.addingTimeInterval(-28_800),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b202")
                ),
            ],
            travelItems: [
                ActionMailTravelItem(
                    uid: 9301,
                    provider: "Global Visa Center",
                    title: "申根签证申请状态已更新",
                    referenceCode: "REF000101",
                    receivedAt: now.addingTimeInterval(-36_000),
                    gmailWebURL: URL(string: "https://mail.google.com/mail/u/0/#inbox/19b301")
                ),
            ],
            subscriptionGroups: [
                ActionMailSubscriptionGroup(
                    senderEmail: "trip.com@newsletter.trip.com",
                    senderName: "Trip.com",
                    uids: [9401, 9402, 9403, 9404],
                    unreadCount: 4,
                    latestSubject: "雙12第2週開始：免費預訂日韓酒店",
                    latestReceivedAt: now.addingTimeInterval(-3600),
                    unsubscribeMethod: .rfc8058OneClick(URL(string: "https://newsletter.trip.com/unsub")!)
                ),
                ActionMailSubscriptionGroup(
                    senderEmail: "no-reply@mail.instagram.com",
                    senderName: "Instagram",
                    uids: [9405, 9406, 9407],
                    unreadCount: 3,
                    latestSubject: "看看你关注的用户分享的内容",
                    latestReceivedAt: now.addingTimeInterval(-7200),
                    unsubscribeMethod: .rfc8058OneClick(URL(string: "https://mail.instagram.com/unsub")!)
                ),
                ActionMailSubscriptionGroup(
                    senderEmail: "support@codepen.io",
                    senderName: "CodePen Spark",
                    uids: [9408, 9409],
                    unreadCount: 2,
                    latestSubject: "[CodePen Spark] AI Skills & SVG",
                    latestReceivedAt: now.addingTimeInterval(-18_000),
                    unsubscribeMethod: .rfc8058OneClick(URL(string: "https://codepen.io/unsub")!)
                ),
            ],
            autoMutedItems: [
                ActionMailMutedItem(
                    uid: 9501,
                    senderName: "Figma",
                    senderEmail: "support+notifications@figma.com",
                    subject: "We’re updating Figma’s Terms of Service",
                    reason: .termsUpdate,
                    receivedAt: now.addingTimeInterval(-10_000),
                    gmailWebURL: nil
                ),
                ActionMailMutedItem(
                    uid: 9502,
                    senderName: "淘宝网",
                    senderEmail: "news@new.mail.taobao.com",
                    subject: "极速退款成功请注意查收",
                    reason: .refundCompleted,
                    receivedAt: now.addingTimeInterval(-20_000),
                    gmailWebURL: nil
                ),
            ],
            lastSyncedAt: now
        )
    }
}

// MARK: - RFC 2047, RFC 8058 & MIME Parser

public enum MeonMailMIMEParser {
    public struct ParsedMIMEBody: Equatable, Sendable {
        public let plainText: String
        public let links: [ExtractedMailLink]
        public let pdfParts: [ActionMailPDFPart]

        public init(plainText: String, links: [ExtractedMailLink], pdfParts: [ActionMailPDFPart]) {
            self.plainText = plainText
            self.links = links
            self.pdfParts = pdfParts
        }
    }

    /// Unfolds multi-line RFC 5322 headers and returns a lowercased-key dictionary.
    public static func parseHeaders(_ rawBlock: String) -> [String: String] {
        let normalized = rawBlock.replacingOccurrences(of: "\r\n", with: "\n")
        var unfoldedLines: [String] = []
        for line in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            if let first = line.first, (first == " " || first == "\t"), !unfoldedLines.isEmpty {
                let continuation = line.drop(while: { $0 == " " || $0 == "\t" })
                unfoldedLines[unfoldedLines.count - 1] += " " + continuation
            } else {
                unfoldedLines.append(String(line))
            }
        }

        var dict: [String: String] = [:]
        for line in unfoldedLines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            if let existing = dict[key], key == "list-unsubscribe" {
                dict[key] = existing + ", " + val
            } else {
                dict[key] = val
            }
        }
        return dict
    }

    /// Decodes RFC 2047 encoded words (`=?UTF-8?B?...?=` / `=?UTF-8?Q?...?=`), joining adjacent encoded words cleanly.
    public static func decodeRFC2047(_ raw: String) -> String {
        guard raw.contains("=?") else { return raw }
        let pattern = #"=\?([^?\s]+)\?([bBqQ])\?([^?]*)\?="#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return raw }

        // Collapse whitespace only between adjacent encoded-words per RFC 2047 §6.2
        let collapsedBetweenWords: String = {
            let betweenPattern = #"(\?=)\s+(=\?)"#
            guard let bw = try? NSRegularExpression(pattern: betweenPattern) else { return raw }
            return bw.stringByReplacingMatches(
                in: raw,
                range: NSRange(raw.startIndex..., in: raw),
                withTemplate: "$1$2"
            )
        }()

        let ns = collapsedBetweenWords as NSString
        let matches = regex.matches(in: collapsedBetweenWords, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return raw }

        struct Segment {
            let isEncoded: Bool
            let charset: String
            let bytes: Data
            let literal: String
        }

        var segments: [Segment] = []
        var cursor = 0
        for m in matches {
            if m.range.location > cursor {
                let prefix = ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                segments.append(Segment(isEncoded: false, charset: "", bytes: Data(), literal: prefix))
            }
            let charset = ns.substring(with: m.range(at: 1)).lowercased()
            let encoding = ns.substring(with: m.range(at: 2)).uppercased()
            let payload = ns.substring(with: m.range(at: 3))

            let decodedData: Data? = {
                if encoding == "B" {
                    return Data(base64Encoded: payload, options: .ignoreUnknownCharacters)
                } else {
                    let underscoreToSpace = payload.replacingOccurrences(of: "_", with: " ")
                    return decodeQuotedPrintableBytes(underscoreToSpace)
                }
            }()

            if let data = decodedData {
                if let last = segments.last, last.isEncoded, last.charset == charset {
                    var merged = last.bytes
                    merged.append(data)
                    segments[segments.count - 1] = Segment(isEncoded: true, charset: charset, bytes: merged, literal: "")
                } else {
                    segments.append(Segment(isEncoded: true, charset: charset, bytes: data, literal: ""))
                }
            } else {
                segments.append(Segment(isEncoded: false, charset: "", bytes: Data(), literal: ns.substring(with: m.range)))
            }
            cursor = m.range.location + m.range.length
        }
        if cursor < ns.length {
            segments.append(Segment(isEncoded: false, charset: "", bytes: Data(), literal: ns.substring(from: cursor)))
        }

        var out = ""
        for seg in segments {
            if seg.isEncoded {
                out += decodeBytes(seg.bytes, charset: seg.charset)
            } else {
                out += seg.literal
            }
        }
        return out
    }

    public static func parseFromHeader(_ raw: String) -> (name: String, email: String) {
        let decoded = decodeRFC2047(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        if let lt = decoded.lastIndex(of: "<"),
           let gt = decoded[lt...].firstIndex(of: ">"),
           gt > decoded.index(after: lt) {
            let email = decoded[decoded.index(after: lt)..<gt]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            var name = decoded[..<lt]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if name.lowercased() == email { name = "" }
            return (name, email)
        }
        let cleaned = decoded.trimmingCharacters(in: CharacterSet(charactersIn: "\"'<> "))
        return ("", cleaned.lowercased())
    }

    public static func parseUnsubscribeDirective(
        listUnsubscribe: String?,
        listUnsubscribePost: String?
    ) -> ActionMailUnsubscribeMethod? {
        guard let raw = listUnsubscribe, !raw.isEmpty else { return nil }
        let pattern = #"<([^>]+)>"#
        let targets: [String]
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            if !matches.isEmpty {
                targets = matches.map { ns.substring(with: $0.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines) }
            } else {
                targets = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
        } else {
            targets = [raw.trimmingCharacters(in: .whitespacesAndNewlines)]
        }

        let isOneClickPost = (listUnsubscribePost ?? "")
            .lowercased()
            .contains("list-unsubscribe=one-click")

        var httpsURL: URL?
        var mailtoParsed: ActionMailUnsubscribeMethod?

        for item in targets {
            if item.lowercased().hasPrefix("https://") || item.lowercased().hasPrefix("http://"),
               let url = URL(string: item) {
                if httpsURL == nil { httpsURL = url }
            } else if item.lowercased().hasPrefix("mailto:") {
                if let comps = URLComponents(string: item), !comps.path.isEmpty {
                    let subj = comps.queryItems?.first(where: { $0.name.lowercased() == "subject" })?.value
                    let body = comps.queryItems?.first(where: { $0.name.lowercased() == "body" })?.value
                    mailtoParsed = .mailto(address: comps.path, subject: subj, body: body)
                }
            }
        }

        if isOneClickPost, let url = httpsURL {
            return .rfc8058OneClick(url)
        }
        if let mailtoParsed {
            return mailtoParsed
        }
        if let url = httpsURL {
            return .webPage(url)
        }
        return nil
    }

    public static func parseMIMEContent(
        rawBody: String,
        contentTypeHeader: String?,
        transferEncodingHeader: String? = nil
    ) -> ParsedMIMEBody {
        var plainChunks: [String] = []
        var htmlChunks: [String] = []
        var pdfParts: [ActionMailPDFPart] = []

        walkMIMEPart(
            rawPart: rawBody,
            overrideContentType: contentTypeHeader,
            overrideEncoding: transferEncodingHeader,
            sectionPrefix: "",
            plainChunks: &plainChunks,
            htmlChunks: &htmlChunks,
            pdfParts: &pdfParts
        )

        var links: [ExtractedMailLink] = []
        let combinedHTML = htmlChunks.joined(separator: "\n")
        if !combinedHTML.isEmpty {
            links.append(contentsOf: extractAnchorLinks(fromHTML: combinedHTML))
        }

        var text = plainChunks.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty, !combinedHTML.isEmpty {
            text = stripHTMLToPlainText(combinedHTML)
        }

        // Supplement bare HTTPS URLs found in plain text
        for bareURL in extractBareURLs(from: text) {
            if !links.contains(where: { $0.url == bareURL }) {
                links.append(ExtractedMailLink(label: bareURL.host ?? "链接", url: bareURL))
            }
        }

        return ParsedMIMEBody(plainText: text, links: links, pdfParts: pdfParts)
    }

    private static func walkMIMEPart(
        rawPart: String,
        overrideContentType: String?,
        overrideEncoding: String?,
        sectionPrefix: String,
        plainChunks: inout [String],
        htmlChunks: inout [String],
        pdfParts: inout [ActionMailPDFPart]
    ) {
        let headers: [String: String]
        let payload: String
        if let overrideContentType {
            headers = [
                "content-type": overrideContentType,
                "content-transfer-encoding": overrideEncoding ?? "",
            ]
            payload = rawPart
        } else {
            let normalized = rawPart.replacingOccurrences(of: "\r\n", with: "\n")
            if let splitRange = normalized.range(of: "\n\n") {
                headers = parseHeaders(String(normalized[..<splitRange.lowerBound]))
                payload = String(normalized[splitRange.upperBound...])
            } else {
                headers = [:]
                payload = normalized
            }
        }

        let ct = headers["content-type"] ?? "text/plain; charset=utf-8"
        let ctLower = ct.lowercased()
        let cte = (headers["content-transfer-encoding"] ?? "").lowercased()
        let disp = headers["content-disposition"] ?? ""

        if ctLower.contains("multipart/"), let boundary = extractMIMEParameter("boundary", from: ct) {
            let delimiter = "--" + boundary
            let normalized = payload.replacingOccurrences(of: "\r\n", with: "\n")
            let rawPieces = normalized.components(separatedBy: delimiter)
            if rawPieces.count > 1 {
                var idx = 0
                for piece in rawPieces.dropFirst() {
                    let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.hasPrefix("--") || trimmed.isEmpty { continue }
                    idx += 1
                    let childSection = sectionPrefix.isEmpty ? "\(idx)" : "\(sectionPrefix).\(idx)"
                    let cleanPiece = piece.hasPrefix("\n") ? String(piece.dropFirst()) : piece
                    walkMIMEPart(
                        rawPart: cleanPiece,
                        overrideContentType: nil,
                        overrideEncoding: nil,
                        sectionPrefix: childSection,
                        plainChunks: &plainChunks,
                        htmlChunks: &htmlChunks,
                        pdfParts: &pdfParts
                    )
                }
                return
            }
        }

        let rawFilename = extractMIMEParameter("filename", from: disp)
            ?? extractMIMEParameter("name", from: ct)
            ?? ""
        let decodedFilename = decodeRFC2047(rawFilename)

        if ctLower.contains("application/pdf") || decodedFilename.lowercased().hasSuffix(".pdf") {
            let compactB64 = payload.filter { !$0.isWhitespace }
            let fname = decodedFilename.isEmpty ? "invoice.pdf" : decodedFilename
            pdfParts.append(
                ActionMailPDFPart(
                    sectionID: sectionPrefix.isEmpty ? "1" : sectionPrefix,
                    filename: fname,
                    encoding: cte.isEmpty ? "BASE64" : cte.uppercased(),
                    inlineBase64: compactB64.isEmpty ? nil : compactB64
                )
            )
            return
        }

        let charset = (extractMIMEParameter("charset", from: ct) ?? "utf-8").lowercased()
        let decodedText = decodeTransferEncodedText(payload, encoding: cte, charset: charset)
        if ctLower.contains("text/html") {
            htmlChunks.append(decodedText)
        } else if ctLower.contains("text/plain") || (!ctLower.contains("image/") && !ctLower.contains("application/")) {
            plainChunks.append(decodedText)
        }
    }

    public static func extractMIMEParameter(_ name: String, from headerValue: String) -> String? {
        guard !headerValue.isEmpty else { return nil }
        let pattern = "(?i)\\b\(NSRegularExpression.escapedPattern(for: name))\\s*=\\s*(?:\"([^\"]+)\"|([^;\\s]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = headerValue as NSString
        guard let m = regex.firstMatch(in: headerValue, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        if m.range(at: 1).location != NSNotFound {
            return ns.substring(with: m.range(at: 1))
        }
        if m.range(at: 2).location != NSNotFound {
            return ns.substring(with: m.range(at: 2))
        }
        return nil
    }

    public static func decodeTransferEncodedText(_ payload: String, encoding: String, charset: String) -> String {
        let enc = encoding.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if enc == "base64" {
            if let data = Data(base64Encoded: payload, options: .ignoreUnknownCharacters) {
                return decodeBytes(data, charset: charset)
            }
        } else if enc == "quoted-printable" {
            let data = decodeQuotedPrintableBytes(payload)
            return decodeBytes(data, charset: charset)
        }
        return payload
    }

    public static func decodeQuotedPrintableBytes(_ raw: String) -> Data {
        let softStripped = raw
            .replacingOccurrences(of: "=\r\n", with: "")
            .replacingOccurrences(of: "=\n", with: "")
        let utf8 = Array(softStripped.utf8)
        var out = Data()
        out.reserveCapacity(utf8.count)
        var i = 0
        while i < utf8.count {
            if utf8[i] == 0x3D, i + 2 < utf8.count,
               let hi = hexNibble(utf8[i + 1]),
               let lo = hexNibble(utf8[i + 2]) {
                out.append((hi << 4) | lo)
                i += 3
            } else {
                out.append(utf8[i])
                i += 1
            }
        }
        return out
    }

    private static func hexNibble(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: return byte - 0x30
        case 0x41...0x46: return byte - 0x41 + 10
        case 0x61...0x66: return byte - 0x61 + 10
        default: return nil
        }
    }

    private static func decodeBytes(_ data: Data, charset: String) -> String {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        let cfEnc = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
        if cfEnc != kCFStringEncodingInvalidId {
            let nsEnc = CFStringConvertEncodingToNSStringEncoding(cfEnc)
            if let decoded = String(data: data, encoding: String.Encoding(rawValue: nsEnc)) {
                return decoded
            }
        }
        let gbEnc = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let gb = String(data: data, encoding: String.Encoding(rawValue: gbEnc)) {
            return gb
        }
        return String(decoding: data, as: UTF8.self)
    }

    public static func stripHTMLToPlainText(_ html: String) -> String {
        var working = html
        // Remove <style> and <script> blocks
        if let blockRegex = try? NSRegularExpression(pattern: #"(?is)<(script|style)\b[^>]*>.*?</\1>"#) {
            working = blockRegex.stringByReplacingMatches(
                in: working,
                range: NSRange(working.startIndex..., in: working),
                withTemplate: " "
            )
        }
        if let brRegex = try? NSRegularExpression(pattern: #"(?i)<(br|p|div|tr|li|h[1-6])\b[^>]*>"#) {
            working = brRegex.stringByReplacingMatches(
                in: working,
                range: NSRange(working.startIndex..., in: working),
                withTemplate: "\n"
            )
        }
        if let tagRegex = try? NSRegularExpression(pattern: #"<[^>]+>"#) {
            working = tagRegex.stringByReplacingMatches(
                in: working,
                range: NSRange(working.startIndex..., in: working),
                withTemplate: " "
            )
        }
        working = decodeBasicHTMLEntities(working)
        let lines = working
            .components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    private static func extractAnchorLinks(fromHTML html: String) -> [ExtractedMailLink] {
        let pattern = #"(?is)<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = html as NSString
        var out: [ExtractedMailLink] = []
        var seen = Set<String>()
        for m in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let rawHref = decodeBasicHTMLEntities(ns.substring(with: m.range(at: 1))).trimmingCharacters(in: .whitespacesAndNewlines)
            guard rawHref.lowercased().hasPrefix("https://") || rawHref.lowercased().hasPrefix("http://"),
                  let url = URL(string: rawHref),
                  seen.insert(rawHref).inserted else {
                continue
            }
            let innerHTML = ns.substring(with: m.range(at: 2))
            let label = stripHTMLToPlainText(innerHTML).trimmingCharacters(in: .whitespacesAndNewlines)
            out.append(ExtractedMailLink(label: label, url: url))
        }
        return out
    }

    private static func extractBareURLs(from text: String) -> [URL] {
        let pattern = #"https?://[^\s<>"')\]}>]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        var urls: [URL] = []
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let raw = ns.substring(with: m.range).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
            if let u = URL(string: raw) {
                urls.append(u)
            }
        }
        return urls
    }

    private static func decodeBasicHTMLEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
    }
}

// MARK: - L0 Deterministic Email Classifier (Tailored to Meon's Real Gmail Corpus)

public enum MeonActionMailClassifier {
    private static let ephemeralOTPWindow: TimeInterval = 25 * 60
    private static let ephemeralSignInWindow: TimeInterval = 3 * 3600

    public static func classify(
        messages: [ActionMailRawMessage],
        config: MeonActionMailConfig = MeonActionMailConfig(),
        aiOverrides: [UInt64: ActionMailAIEnrichment] = [:],
        now: Date = Date()
    ) -> ActionMailSnapshot {
        let sorted = messages.sorted { $0.receivedAt > $1.receivedAt }

        var ephemeralCards: [ActionMailEphemeralCard] = []
        var decisionCards: [ActionMailDecisionCard] = []
        var invoices: [ActionMailInvoiceItem] = []
        var travelItems: [ActionMailTravelItem] = []
        var autoMutedItems: [ActionMailMutedItem] = []

        struct FigmaCommentBucket {
            var fileName: String
            var latestActor: String
            var uids: [UInt64]
            var latestAt: Date
            var desktopURL: URL?
            var webURL: URL?
            var gmailWebURL: URL?
        }
        var figmaBuckets: [String: FigmaCommentBucket] = [:]
        var figmaOrder: [String] = []

        struct SubAcc {
            var senderName: String
            var senderEmail: String
            var uids: [UInt64]
            var unreadCount: Int
            var latestSubject: String
            var latestAt: Date
            var method: ActionMailUnsubscribeMethod?
        }
        var subBuckets: [String: SubAcc] = [:]

        for msg in sorted {
            let emailLower = msg.senderEmail.lowercased()
            let subj = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let subjLower = subj.lowercased()
            let bodySample = String(msg.bodyText.prefix(2000))
            let combinedLower = (subj + "\n" + bodySample).lowercased()

            // 0. User-configured explicit mute list
            if config.isSenderMuted(emailLower) {
                autoMutedItems.append(
                    ActionMailMutedItem(
                        uid: msg.uid,
                        senderName: msg.displaySender,
                        senderEmail: emailLower,
                        subject: subj,
                        reason: .userMuted,
                        receivedAt: msg.receivedAt,
                        gmailWebURL: msg.gmailWebURL
                    )
                )
                continue
            }

            // 1. Ephemeral OTP / Temporary Login Code (strictly L0 local; never sent to LLM)
            if let otp = extractVerificationCode(subject: subj, body: bodySample, senderEmail: emailLower) {
                let age = now.timeIntervalSince(msg.receivedAt)
                if age <= ephemeralOTPWindow {
                    ephemeralCards.append(
                        ActionMailEphemeralCard(
                            uid: msg.uid,
                            serviceName: cleanServiceName(msg),
                            subject: subj,
                            receivedAt: msg.receivedAt,
                            gmailWebURL: msg.gmailWebURL,
                            payload: .verificationCode(code: otp)
                        )
                    )
                } else {
                    autoMutedItems.append(
                        ActionMailMutedItem(
                            uid: msg.uid,
                            senderName: msg.displaySender,
                            senderEmail: emailLower,
                            subject: subj,
                            reason: .paidReceipt,
                            receivedAt: msg.receivedAt,
                            gmailWebURL: msg.gmailWebURL
                        )
                    )
                }
                continue
            }

            // 2. Ephemeral Magic Link / Email Activation / Password Reset Link
            if let magic = extractMagicVerificationLink(msg: msg, subjectLower: subjLower) {
                let age = now.timeIntervalSince(msg.receivedAt)
                if age <= ephemeralSignInWindow {
                    ephemeralCards.append(
                        ActionMailEphemeralCard(
                            uid: msg.uid,
                            serviceName: cleanServiceName(msg),
                            subject: subj,
                            receivedAt: msg.receivedAt,
                            gmailWebURL: msg.gmailWebURL,
                            payload: .magicLink(url: magic.url, buttonTitle: magic.buttonTitle)
                        )
                    )
                }
                continue
            }

            // 3. Mailer-Daemon Bounce Alert (High-priority red decision card)
            if emailLower.contains("mailer-daemon@") || emailLower.contains("postmaster@")
                || subjLower.contains("delivery status notification") {
                decisionCards.append(
                    ActionMailDecisionCard(
                        id: "bounce-\(msg.uid)",
                        uids: [msg.uid],
                        receivedAt: msg.receivedAt,
                        gmailWebURL: msg.gmailWebURL,
                        kind: .accountAlert(
                            severity: .critical,
                            title: "发件退信告警（对方未收到）",
                            subtitle: subj.isEmpty ? "请检查收件地址或附件体积" : subj,
                            actionURL: msg.gmailWebURL
                        )
                    )
                )
                continue
            }

            // 4. L0 Silent Noise (Terms of Service / Privacy updates, Satisfaction surveys, Completed Taobao refunds)
            if let muteReason = matchRoutineAutoMuteNoise(subject: subj, subjectLower: subjLower, senderEmail: emailLower) {
                autoMutedItems.append(
                    ActionMailMutedItem(
                        uid: msg.uid,
                        senderName: msg.displaySender,
                        senderEmail: emailLower,
                        subject: subj,
                        reason: muteReason,
                        receivedAt: msg.receivedAt,
                        gmailWebURL: msg.gmailWebURL
                    )
                )
                continue
            }

            // 5. Figma Design Collaboration (Access / Seat requests vs File Comment Digest)
            if emailLower.hasSuffix("figma.com") {
                if let accessCard = classifyFigmaAccessOrSeat(msg: msg, subject: subj, subjectLower: subjLower) {
                    decisionCards.append(accessCard)
                    continue
                }
                if let commentHit = parseFigmaCommentNotification(msg: msg, subject: subj) {
                    let key = commentHit.fileName.lowercased()
                    if var existing = figmaBuckets[key] {
                        existing.uids.append(msg.uid)
                        if existing.desktopURL == nil, let d = commentHit.desktopURL { existing.desktopURL = d }
                        if existing.webURL == nil, let w = commentHit.webURL { existing.webURL = w }
                        figmaBuckets[key] = existing
                    } else {
                        figmaOrder.append(key)
                        figmaBuckets[key] = FigmaCommentBucket(
                            fileName: commentHit.fileName,
                            latestActor: commentHit.actor,
                            uids: [msg.uid],
                            latestAt: msg.receivedAt,
                            desktopURL: commentHit.desktopURL,
                            webURL: commentHit.webURL,
                            gmailWebURL: msg.gmailWebURL
                        )
                    }
                    continue
                }
            }

            // 6. Electronic Invoices (电子发票 / 报销凭证)
            if let invoiceItem = classifyElectronicInvoice(msg: msg, subject: subj, combinedLower: combinedLower) {
                invoices.append(invoiceItem)
                continue
            }

            // 7. E-commerce Deadlines (退货 / 维权举证 / 换货查收)
            if let ecomCard = classifyEcommerceDeadline(msg: msg, subject: subj, senderEmail: emailLower) {
                decisionCards.append(ecomCard)
                continue
            }

            // 8. Critical Account Lifecycle & Renewal Warnings vs Routine Sign-in Notices
            if let secResult = classifySecurityAndAccountLifecycle(msg: msg, subject: subj, subjectLower: subjLower, combinedLower: combinedLower, now: now) {
                switch secResult {
                case let .ephemeral(card):
                    ephemeralCards.append(card)
                case let .decision(card):
                    decisionCards.append(card)
                case let .muted(item):
                    autoMutedItems.append(item)
                }
                continue
            }

            // 9. Travel, Visa & Concert Lottery (VFS, l-tike, Flights, Hotels, Car Rental, Airbnb Host)
            if let travel = classifyTravelAndTicket(msg: msg, subject: subj, senderEmail: emailLower, combinedLower: combinedLower) {
                travelItems.append(travel)
                continue
            }

            // 10. Interviews & Feishu / Calendar Invites
            if let inviteCard = classifyInterviewOrSchedule(msg: msg, subject: subj, senderEmail: emailLower, combinedLower: combinedLower) {
                decisionCards.append(inviteCard)
                continue
            }

            // 11. Subscriptions & Marketing Blasts (List-Unsubscribe / Bulk / Known Promo Domains)
            let unsubMethod = MeonMailMIMEParser.parseUnsubscribeDirective(
                listUnsubscribe: msg.listUnsubscribeHeader,
                listUnsubscribePost: msg.listUnsubscribePostHeader
            )
            let isBulkHeader = (msg.precedenceHeader ?? "").lowercased().contains("bulk")
                || (msg.precedenceHeader ?? "").lowercased().contains("list")
            if !config.isSenderWhitelisted(emailLower),
               unsubMethod != nil || isBulkHeader || isLikelyAutomatedMarketingSender(emailLower) {
                if var acc = subBuckets[emailLower] {
                    acc.uids.append(msg.uid)
                    if msg.isUnread { acc.unreadCount += 1 }
                    if acc.method == nil, let unsubMethod { acc.method = unsubMethod }
                    subBuckets[emailLower] = acc
                } else {
                    subBuckets[emailLower] = SubAcc(
                        senderName: msg.displaySender,
                        senderEmail: emailLower,
                        uids: [msg.uid],
                        unreadCount: msg.isUnread ? 1 : 0,
                        latestSubject: subj,
                        latestAt: msg.receivedAt,
                        method: unsubMethod
                    )
                }
                continue
            }

            // 12. Standard Paid Receipts -> Silent Noise Log
            if isRoutinePaidReceipt(subjectLower: subjLower, senderEmail: emailLower) {
                autoMutedItems.append(
                    ActionMailMutedItem(
                        uid: msg.uid,
                        senderName: msg.displaySender,
                        senderEmail: emailLower,
                        subject: subj,
                        reason: .paidReceipt,
                        receivedAt: msg.receivedAt,
                        gmailWebURL: msg.gmailWebURL
                    )
                )
                continue
            }

            // 13. AI Override or Human Reply Candidate
            if let ai = aiOverrides[msg.uid] {
                switch ai.category {
                case .routineIgnore:
                    autoMutedItems.append(
                        ActionMailMutedItem(
                            uid: msg.uid,
                            senderName: msg.displaySender,
                            senderEmail: emailLower,
                            subject: subj,
                            reason: .paidReceipt,
                            receivedAt: msg.receivedAt,
                            gmailWebURL: msg.gmailWebURL
                        )
                    )
                case .criticalNotice:
                    decisionCards.append(
                        ActionMailDecisionCard(
                            id: "ai-notice-\(msg.uid)",
                            uids: [msg.uid],
                            receivedAt: msg.receivedAt,
                            gmailWebURL: msg.gmailWebURL,
                            kind: .accountAlert(
                                severity: .normal,
                                title: msg.displaySender,
                                subtitle: ai.summary,
                                actionURL: selectBestActionURL(from: msg.extractedLinks, fallback: msg.gmailWebURL)
                            )
                        )
                    )
                case .needReply:
                    decisionCards.append(
                        makeHumanReplyCard(
                            msg: msg,
                            summary: ai.summary,
                            suggestedReplies: ai.suggestedReplies
                        )
                    )
                }
                continue
            }

            if !isNoReplyAutomatedAddress(emailLower) {
                let fallbackSummary = summarizeFirstSentence(subject: subj, body: bodySample)
                decisionCards.append(
                    makeHumanReplyCard(
                        msg: msg,
                        summary: fallbackSummary,
                        suggestedReplies: [
                            "收到，我确认一下稍后回复你。",
                            "已查收，按这个方案推进即可，谢谢！",
                        ]
                    )
                )
            }
        }

        // Materialize aggregated Figma comment cards in chronological recency
        for key in figmaOrder {
            guard let bucket = figmaBuckets[key] else { continue }
            decisionCards.append(
                ActionMailDecisionCard(
                    id: "figma-comments-\(key)",
                    uids: bucket.uids,
                    receivedAt: bucket.latestAt,
                    gmailWebURL: bucket.gmailWebURL,
                    kind: .figmaCommentDigest(
                        fileName: bucket.fileName,
                        latestActor: bucket.latestActor,
                        totalCount: bucket.uids.count,
                        desktopURL: bucket.desktopURL,
                        webURL: bucket.webURL
                    )
                )
            )
        }

        decisionCards.sort { lhs, rhs in
            if lhs.isCritical != rhs.isCritical { return lhs.isCritical && !rhs.isCritical }
            return lhs.receivedAt > rhs.receivedAt
        }

        let subscriptionGroups = subBuckets.values
            .map {
                ActionMailSubscriptionGroup(
                    senderEmail: $0.senderEmail,
                    senderName: $0.senderName,
                    uids: $0.uids,
                    unreadCount: $0.unreadCount,
                    latestSubject: $0.latestSubject,
                    latestReceivedAt: $0.latestAt,
                    unsubscribeMethod: $0.method
                )
            }
            .sorted { lhs, rhs in
                if lhs.uids.count != rhs.uids.count { return lhs.uids.count > rhs.uids.count }
                return lhs.latestReceivedAt > rhs.latestReceivedAt
            }

        return ActionMailSnapshot(
            ephemeralCards: ephemeralCards,
            decisionCards: decisionCards,
            invoices: invoices,
            travelItems: travelItems,
            subscriptionGroups: subscriptionGroups,
            autoMutedItems: autoMutedItems,
            lastSyncedAt: now
        )
    }

    // MARK: -Figma URL Helper

    public static func convertToFigmaDesktopURL(_ url: URL) -> URL? {
        guard let host = url.host?.lowercased(), host.hasSuffix("figma.com") else { return nil }
        let path = url.path
        let prefixes = ["/design/", "/file/", "/proto/", "/board/"]
        guard prefixes.contains(where: { path.hasPrefix($0) }) else { return nil }
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        comps?.scheme = "figma"
        comps?.host = String(path.dropFirst().split(separator: "/").first ?? "file")
        if let firstSlash = path.dropFirst().firstIndex(of: "/") {
            comps?.path = String(path[firstSlash...])
        }
        return comps?.url
    }

    // MARK: - Rule Helpers

    public static func extractVerificationCode(subject: String, body: String, senderEmail: String) -> String? {
        // Never treat invoices, order receipts, or marketing discounts as OTP
        let combined = subject + "\n" + body
        let lower = combined.lowercased()
        if subject.contains("电子发票") || subject.contains("发票号码") || subject.contains("订单") || subject.contains("收据") {
            return nil
        }

        let hasOTPKeyword = lower.contains("验证码")
            || lower.contains("驗證碼")
            || lower.contains("确认码")
            || lower.contains("身份验证令牌")
            || lower.contains("verification code")
            || lower.contains("security code")
            || lower.contains("login code")
            || lower.contains("temp login code")
            || lower.contains("one-time")
            || senderEmail.hasPrefix("verify@")
            || senderEmail.hasPrefix("verification@")

        guard hasOTPKeyword else { return nil }

        // 1. Bracketed numeric code in subject: `[123456]示例登录验证码` or `[703987] Verification Code`
        if let m = firstRegexCapture(#"\[(\d{4,8})\]"#, in: subject) {
            return m
        }
        // 2. Leading code in subject: `27280138 is your security code` / `962899 is your verification code`
        if let m = firstRegexCapture(#"(?i)\b(\d{4,8})\s+is\s+your\b"#, in: combined) {
            return m
        }
        // 3. Alphanumeric temp login token: `Your demoapp temp login code is DemoToken123456`
        if let m = firstRegexCapture(#"(?i)login\s+code\s+is\s+([A-Za-z0-9]{6,24})\b"#, in: combined) {
            return m
        }
        // 4. Explicit Chinese/English cue followed by 4-8 digits
        let cuePattern = #"(?i)(?:验证码|驗證碼|确认码|身份验证令牌|verification\s+code|security\s+code)[：:\s为是]*([0-9]{4,8})\b"#
        if let m = firstRegexCapture(cuePattern, in: combined) {
            return m
        }
        // 5. Fallback standalone 6-digit code in short verification message (excluding years 2018-2035)
        if let regex = try? NSRegularExpression(pattern: #"(?<![0-9A-Za-z#])(\d{6})(?![0-9A-Za-z])"#) {
            let ns = combined as NSString
            for match in regex.matches(in: combined, range: NSRange(location: 0, length: ns.length)) {
                let candidate = ns.substring(with: match.range(at: 1))
                if !candidate.hasPrefix("202") && !candidate.hasPrefix("199") {
                    return candidate
                }
            }
        }
        return nil
    }

    private static func extractMagicVerificationLink(
        msg: ActionMailRawMessage,
        subjectLower: String
    ) -> (url: URL, buttonTitle: String)? {
        let isVerifySubject = subjectLower.contains("确认你的邮箱")
            || subjectLower.contains("确认您的电子邮箱")
            || subjectLower.contains("请确认修改您的邮箱")
            || subjectLower.contains("验证您的帐户")
            || subjectLower.contains("验证 discord 的电子邮件")
            || subjectLower.contains("激活您的")
            || subjectLower.contains("重置密码")
            || subjectLower.contains("密码重设")
            || subjectLower.contains("设置密码")
            || subjectLower.contains("verify your email")
            || subjectLower.contains("verify your ")
            || subjectLower.contains("confirm your account")
            || subjectLower.contains("account activation")
            || subjectLower.contains("activate your ")
            || subjectLower.contains("email confirmation")
            || subjectLower.contains("confirmation instructions")
            || subjectLower.contains("完成验证码挑战")

        guard isVerifySubject else { return nil }

        let actionLinkKeywords = ["verify", "confirm", "activate", "reset", "token", "auth", "确认", "验证", "激活", "重设"]
        let candidate = msg.extractedLinks.first { link in
            let l = (link.label + " " + link.url.absoluteString).lowercased()
            guard !l.contains("unsubscribe") && !l.contains("privacy") && !l.contains("terms") else { return false }
            return actionLinkKeywords.contains { l.contains($0) }
        } ?? msg.extractedLinks.first { link in
            let u = link.url.absoluteString.lowercased()
            return !u.contains("unsubscribe") && !u.contains("privacy") && !u.contains("terms")
        }

        guard let target = candidate else { return nil }
        let title = (subjectLower.contains("密码") || subjectLower.contains("password")) ? "打开重置链接" : "一键完成验证"
        return (target.url, title)
    }

    private static func matchRoutineAutoMuteNoise(
        subject: String,
        subjectLower: String,
        senderEmail: String
    ) -> ActionMailMutedItem.Reason? {
        // Terms of service / Privacy policy updates
        if (subject.contains("服务条款") && (subject.contains("更新") || subject.contains("更改")))
            || (subject.contains("隐私政策") && subject.contains("更新"))
            || (subject.contains("隐私保护政策") && subject.contains("更新"))
            || (subject.contains("隐私设置") && subject.contains("更新"))
            || subjectLower.contains("updating figma’s terms")
            || subjectLower.contains("updating our terms")
            || subjectLower.contains("terms of service") && subjectLower.contains("update")
            || subjectLower.contains("updated our privacy")
            || subjectLower.contains("updates to our user privacy")
            || subjectLower.contains("list of subprocessors") {
            return .termsUpdate
        }

        // Completed e-commerce refunds (zero action required)
        if subject.contains("极速退款成功") || subject.contains("退款已经成功") {
            return .refundCompleted
        }

        // Satisfaction surveys & post-trip questionnaires
        if senderEmail.contains("surveys.tmall.com")
            || senderEmail.contains("alisurvey@")
            || senderEmail.contains("marketresearch")
            || senderEmail.contains("onlineresearch@")
            || subject.contains("满意度调查")
            || subject.contains("满意度调研")
            || subject.contains("快来评价天猫服务")
            || subject.contains("你的购买体验如何")
            || subjectLower.contains("customer opinion survey")
            || subjectLower.contains("how did we do?")
            || subjectLower.contains("we’d love to hear from you") {
            return .survey
        }

        return nil
    }

    /// Picks the primary Figma CTA button URL (e.g. `"View in Figma"` wrapped in `click.figma.com/ls/click?...`
    /// or a direct `www.figma.com/design/...` URL), skipping header logos and footer unsubscribe/settings links.
    public static func selectPrimaryFigmaActionURL(from links: [ExtractedMailLink]) -> URL? {
        let primaryLabels = [
            "view in figma",
            "open in figma",
            "reply in figma",
            "view comment",
            "view file",
            "open file",
            "approve",
            "review request",
            "view request",
            "manage seats",
            "在 figma 中查看",
            "打开 figma",
        ]
        let footerNoise = [
            "unsubscribe",
            "notification settings",
            "email settings",
            "manage preferences",
            "privacy",
            "terms",
            "help center",
            "取消订阅",
            "退订",
        ]

        if let ctaHit = links.first(where: { link in
            let lbl = link.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !lbl.isEmpty, !footerNoise.contains(where: { lbl.contains($0) }) else { return false }
            return primaryLabels.contains(where: { lbl.contains($0) })
        }) {
            return ctaHit.url
        }

        if let directHit = links.first(where: { link in
            guard let host = link.url.host?.lowercased(), host.hasSuffix("figma.com") else { return false }
            let p = link.url.path
            return p.hasPrefix("/design/") || p.hasPrefix("/file/") || p.hasPrefix("/board/") || p.hasPrefix("/proto/") || p.hasPrefix("/files")
        }) {
            return directHit.url
        }

        if let labeledFigma = links.first(where: { link in
            guard let host = link.url.host?.lowercased(), host.hasSuffix("figma.com") else { return false }
            let lbl = link.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let u = link.url.absoluteString.lowercased()
            guard !lbl.isEmpty,
                  !footerNoise.contains(where: { lbl.contains($0) || u.contains($0) }) else {
                return false
            }
            return true
        }) {
            return labeledFigma.url
        }

        return links.first(where: { link in
            guard let host = link.url.host?.lowercased(), host.hasSuffix("figma.com") else { return false }
            let u = link.url.absoluteString.lowercased()
            return !footerNoise.contains(where: { u.contains($0) })
        })?.url
    }

    public static func selectBestActionURL(from links: [ExtractedMailLink], fallback: URL?) -> URL? {
        let banned = ["unsubscribe", "privacy", "terms", "policies.google.com", "support.google.com", "退订", "取消订阅", "隐私"]
        let positiveLabels = ["view", "open", "accept", "approve", "confirm", "review", "join", "查看", "打开", "接受", "确认", "处理", "退货", "前往"]

        let clean = links.filter { link in
            let lbl = link.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let u = link.url.absoluteString.lowercased()
            if lbl.contains("@") && !lbl.contains(" ") { return false }
            return !banned.contains(where: { lbl.contains($0) || u.contains($0) })
        }

        if let cta = clean.first(where: { link in
            let lbl = link.label.lowercased()
            return positiveLabels.contains(where: { lbl.contains($0) })
        }) {
            return cta.url
        }

        if let labeled = clean.first(where: { !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return labeled.url
        }

        return clean.first?.url ?? fallback
    }

    private static func classifyFigmaAccessOrSeat(
        msg: ActionMailRawMessage,
        subject: String,
        subjectLower: String
    ) -> ActionMailDecisionCard? {
        if subjectLower.contains("requesting a full seat") || subjectLower.contains("requesting a ") && subjectLower.contains("seat") {
            let requester = firstRegexCapture(#"(?i)(?:reminder:\s*)?(.+?)\s+is\s+requesting"#, in: subject) ?? "团队成员"
            let url = selectPrimaryFigmaActionURL(from: msg.extractedLinks) ?? msg.gmailWebURL
            return ActionMailDecisionCard(
                id: "figma-seat-\(msg.uid)",
                uids: [msg.uid],
                receivedAt: msg.receivedAt,
                gmailWebURL: msg.gmailWebURL,
                kind: .figmaAccessOrSeat(
                    requester: requester,
                    targetName: "申请 Full Seat 付费席位",
                    isPaidSeat: true,
                    approvalURL: url
                )
            )
        }

        if let req = firstRegexCapture(#"(?i)^(edit|view)\s+request\s+from\s+(.+)$"#, in: subject) {
            let isEdit = subjectLower.hasPrefix("edit")
            let actor = firstRegexCapture(#"(?i)^(?:edit|view)\s+request\s+from\s+(.+)$"#, in: subject) ?? req
            let url = selectPrimaryFigmaActionURL(from: msg.extractedLinks) ?? msg.gmailWebURL
            return ActionMailDecisionCard(
                id: "figma-req-\(msg.uid)",
                uids: [msg.uid],
                receivedAt: msg.receivedAt,
                gmailWebURL: msg.gmailWebURL,
                kind: .figmaAccessOrSeat(
                    requester: actor,
                    targetName: isEdit ? "申请设计稿编辑权限" : "申请设计稿查看权限",
                    isPaidSeat: false,
                    approvalURL: url
                )
            )
        }

        return nil
    }

    private static func parseFigmaCommentNotification(
        msg: ActionMailRawMessage,
        subject: String
    ) -> (fileName: String, actor: String, desktopURL: URL?, webURL: URL?)? {
        let emailLower = msg.senderEmail.lowercased()
        let patterns: [(String, Int, Int)] = [
            (#"^(.+?)\s+(?:mentioned you|left a comment|replied to a thread)\s+in\s+(.+)$"#, 1, 2),
            (#"^(\d+\s+new\s+comments?)\s+in\s+(.+)$"#, 1, 2),
            (#"^(.+?)\s+is\s+ready\s+for\s+dev\s+in\s+(.+)$"#, 1, 2),
        ]

        var matchedActor: String?
        var matchedFile: String?
        for (pat, actorIdx, fileIdx) in patterns {
            if let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
               let m = regex.firstMatch(in: subject, range: NSRange(subject.startIndex..., in: subject)) {
                let ns = subject as NSString
                matchedActor = ns.substring(with: m.range(at: actorIdx)).trimmingCharacters(in: .whitespaces)
                matchedFile = ns.substring(with: m.range(at: fileIdx)).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        if matchedFile == nil {
            if let sharedFile = firstRegexCapture(#"(?i)you\s+can\s+now\s+(?:view|edit)\s+the\s+["“](.+?)["”]\s+file"#, in: subject) {
                matchedFile = sharedFile.trimmingCharacters(in: .whitespaces)
                matchedActor = "已开通权限"
            } else if let invitedActor = firstRegexCapture(#"(?i)^(.+?)\s+invited\s+you\s+to\s+(?:view|edit)\s+"#, in: subject),
                      let invitedFile = firstRegexCapture(#"(?i)invited\s+you\s+to\s+(?:view|edit)\s+["“]?(.+?)["”]?$"#, in: subject) {
                matchedActor = invitedActor.trimmingCharacters(in: .whitespaces)
                matchedFile = invitedFile.trimmingCharacters(in: .whitespaces)
            }
        }

        if matchedFile == nil, emailLower.hasPrefix("comments-") {
            matchedActor = msg.displaySender.replacingOccurrences(of: " via Figma", with: "")
            matchedFile = subject.isEmpty ? "Figma 协作设计稿" : subject
        }

        guard let fileName = matchedFile, !fileName.isEmpty else { return nil }
        let actor = (matchedActor?.isEmpty == false) ? matchedActor! : msg.displaySender.replacingOccurrences(of: " via Figma", with: "")
        let webURL = selectPrimaryFigmaActionURL(from: msg.extractedLinks)
        let desktopURL = webURL.flatMap { convertToFigmaDesktopURL($0) }
        return (fileName, actor, desktopURL, webURL)
    }

    private static func classifyElectronicInvoice(
        msg: ActionMailRawMessage,
        subject: String,
        combinedLower: String
    ) -> ActionMailInvoiceItem? {
        let email = msg.senderEmail.lowercased()
        let isInvoiceSender = email.contains("fapiao")
            || email.contains("shbwdzfp.com")
            || email.contains("nuonuo.com")
            || email.contains("invoice")
            || email.contains("haidilao.com")
            || email.contains("sf-epiaotong.com")
        let hasInvoiceKeyword = subject.contains("电子发票")
            || subject.contains("发票号码")
            || subject.contains("电子报销凭证")
            || subject.contains("行程报销单")
            || subject.contains("的发票")

        guard isInvoiceSender || hasInvoiceKeyword else { return nil }

        let combined = subject + "\n" + msg.bodyText
        let merchant: String = {
            if let m = firstRegexCapture(#"【电子发票】(.+?)(?:[（(]\s*(?:发票金额|价税合计|金额)|$)"#, in: subject) {
                return m.trimmingCharacters(in: .whitespaces)
            }
            if let m = firstRegexCapture(#"收到一张【([^】]+)】开具的发票"#, in: subject) {
                return m.trimmingCharacters(in: .whitespaces)
            }
            if let m = firstRegexCapture(#"【销方[：:]\s*([^】]+)】"#, in: subject) {
                return m.trimmingCharacters(in: .whitespaces)
            }
            return msg.displaySender
        }()

        var amountValue: Double?
        var amountText: String?
        if let rawAmt = firstRegexCapture(#"(?:发票金额|价税合计|金额)[：:\s¥￥]*([0-9]+(?:\.[0-9]{1,2})?)\s*元?"#, in: combined)
            ?? firstRegexCapture(#"[¥￥]\s*([0-9]+\.[0-9]{2})"#, in: combined),
           let val = Double(rawAmt) {
            amountValue = val
            amountText = String(format: "¥%.2f", val)
        }

        let invNo = firstRegexCapture(#"发票号码[：:\s]*([0-9]{8,24})"#, in: combined)
        let pdfLink = msg.extractedLinks.first { link in
            let u = link.url.absoluteString.lowercased()
            let l = link.label.lowercased()
            return u.contains(".pdf") || u.contains("fapiao") || u.contains("invoice") || u.contains("nuonuo") || u.contains("bwjf")
                || l.contains("下载") || l.contains("发票") || l.contains("pdf")
        }?.url

        _ = combinedLower
        return ActionMailInvoiceItem(
            uid: msg.uid,
            merchant: merchant,
            amountValue: amountValue,
            amountText: amountText,
            invoiceNumber: invNo,
            pdfParts: msg.pdfParts,
            downloadURL: pdfLink,
            receivedAt: msg.receivedAt,
            gmailWebURL: msg.gmailWebURL
        )
    }

    private static func classifyEcommerceDeadline(
        msg: ActionMailRawMessage,
        subject: String,
        senderEmail: String
    ) -> ActionMailDecisionCard? {
        guard senderEmail.contains("taobao.com") || senderEmail.contains("tmall.com") || senderEmail.contains("jd.com") else {
            return nil
        }
        let actionableKeywords = ["需要您退货", "请及时提供举证", "确认收货超时", "换货通知", "维权已处理"]
        guard actionableKeywords.contains(where: { subject.contains($0) }) else { return nil }

        let platform = senderEmail.contains("tmall.com") ? "天猫售后" : "淘宝售后"
        return ActionMailDecisionCard(
            id: "ecom-\(msg.uid)",
            uids: [msg.uid],
            receivedAt: msg.receivedAt,
            gmailWebURL: msg.gmailWebURL,
            kind: .ecommerceDeadline(
                platform: platform,
                actionTitle: subject,
                detailURL: selectBestActionURL(from: msg.extractedLinks, fallback: msg.gmailWebURL)
            )
        )
    }

    private enum SecurityClassification {
        case ephemeral(ActionMailEphemeralCard)
        case decision(ActionMailDecisionCard)
        case muted(ActionMailMutedItem)
    }

    private static func classifySecurityAndAccountLifecycle(
        msg: ActionMailRawMessage,
        subject: String,
        subjectLower: String,
        combinedLower: String,
        now: Date
    ) -> SecurityClassification? {
        // Critical lifecycle / quota / shutdown / deletion / renewal warnings
        let isCriticalLifecycle = subject.contains("储存空间已满")
            || (subject.contains("最后通知") && subject.contains("删除"))
            || subjectLower.contains("scheduled for deletion")
            || subjectLower.contains("account deletion")
            || subjectLower.contains("inactive asset cleanup")
            || subjectLower.contains("is shutting down on")
            || subject.contains("终止服务公告")
            || subject.contains("下线通知")
            || subjectLower.contains("removed from the") && subjectLower.contains("organization")
            || subjectLower.contains("action required:")
            || subject.contains("产品赎回")
            || subject.contains("域名过期")

        if isCriticalLifecycle {
            return .decision(
                ActionMailDecisionCard(
                    id: "lifecycle-\(msg.uid)",
                    uids: [msg.uid],
                    receivedAt: msg.receivedAt,
                    gmailWebURL: msg.gmailWebURL,
                    kind: .accountAlert(
                        severity: .critical,
                        title: "\(cleanServiceName(msg)) · 需尽快处理",
                        subtitle: subject,
                        actionURL: selectBestActionURL(from: msg.extractedLinks, fallback: msg.gmailWebURL)
                    )
                )
            )
        }

        // Upcoming auto-renewal warning (before money is charged!)
        let isRenewalWarning = subject.contains("天后向你收取")
            || subject.contains("天后向您收取")
            || subjectLower.contains("subscription renewal reminder")
            || subject.contains("域名续费通知")
        if isRenewalWarning {
            return .decision(
                ActionMailDecisionCard(
                    id: "renewal-\(msg.uid)",
                    uids: [msg.uid],
                    receivedAt: msg.receivedAt,
                    gmailWebURL: msg.gmailWebURL,
                    kind: .accountAlert(
                        severity: .warning,
                        title: "\(cleanServiceName(msg)) · 即将自动扣费/续期",
                        subtitle: subject,
                        actionURL: selectBestActionURL(from: msg.extractedLinks, fallback: msg.gmailWebURL)
                    )
                )
            )
        }

        // Routine device login / OAuth grant notices
        let isRoutineLoginOrOAuth = subject.contains("共享了一些 Google 账号数据")
            || (subject.contains("登录了 iCloud") && !combinedLower.contains("unknown"))
            || subjectLower.contains("new sign-in to your")
            || subjectLower.contains("new login to ")
            || subject.contains("新登录通知")
            || subject.contains("登入 X 的新活動")
            || subject.contains("登入 Twitter 的新活動")
            || subject.contains("访问权限已更新")
            || subjectLower.contains("please review this sign in")

        if isRoutineLoginOrOAuth {
            if now.timeIntervalSince(msg.receivedAt) <= ephemeralSignInWindow {
                return .ephemeral(
                    ActionMailEphemeralCard(
                        uid: msg.uid,
                        serviceName: cleanServiceName(msg),
                        subject: subject,
                        receivedAt: msg.receivedAt,
                        gmailWebURL: msg.gmailWebURL,
                        payload: .routineSignIn(detail: subject)
                    )
                )
            } else {
                return .muted(
                    ActionMailMutedItem(
                        uid: msg.uid,
                        senderName: msg.displaySender,
                        senderEmail: msg.senderEmail,
                        subject: subject,
                        reason: .paidReceipt,
                        receivedAt: msg.receivedAt,
                        gmailWebURL: msg.gmailWebURL
                    )
                )
            }
        }

        return nil
    }

    private static func classifyTravelAndTicket(
        msg: ActionMailRawMessage,
        subject: String,
        senderEmail: String,
        combinedLower: String
    ) -> ActionMailTravelItem? {
        // Never match promotional travel newsletters
        guard senderEmail != "trip.com@newsletter.trip.com",
              senderEmail != "discover@airbnb.com",
              !senderEmail.contains("news@email.cathaypacific.com") else {
            return nil
        }

        let isTravelOrTicket = senderEmail.contains("vfsglobal.com")
            || senderEmail.contains("vfshelpline.com")
            || senderEmail.contains("l-tike.com")
            || senderEmail.contains("finnair.com")
            || senderEmail.contains("notification.cathaypacific.com")
            || senderEmail.contains("klook.com")
            || senderEmail == "automated@airbnb.com"
            || senderEmail == "express@airbnb.com"
            || senderEmail.hasSuffix("@service.trip.com")
            || senderEmail.hasSuffix("@carservice.trip.com")
            || senderEmail == "hk_htl_noreply@trip.com"
            || senderEmail == "overseas_rsv@trip.com"
            || senderEmail.hasPrefix("car") && senderEmail.hasSuffix("trip.com")
            || subject.contains("抽選結果")
            || subject.contains("特典を発送")
            || combinedLower.contains("flight reminder")
            || combinedLower.contains("rental agreement number")

        guard isTravelOrTicket else { return nil }

        let combined = subject + "\n" + msg.bodyText
        let refCode = firstRegexCapture(#"(?i)(?:订单编号|订单号|Agreement Number|Booking ID|Reference)[：:\s#]*([A-Z0-9-]{5,18})"#, in: combined)
            ?? firstRegexCapture(#"\b(CX\d{3,4}|AY\d{3,4}|ABW\d{6}|UQJ\d{6})\b"#, in: combined)

        return ActionMailTravelItem(
            uid: msg.uid,
            provider: cleanServiceName(msg),
            title: subject.isEmpty ? "行程 / 订单通知" : subject,
            referenceCode: refCode,
            receivedAt: msg.receivedAt,
            gmailWebURL: msg.gmailWebURL
        )
    }

    private static func classifyInterviewOrSchedule(
        msg: ActionMailRawMessage,
        subject: String,
        senderEmail: String,
        combinedLower: String
    ) -> ActionMailDecisionCard? {
        let isHiringOrCalendar = senderEmail.contains("mokahr.com")
            || senderEmail.contains("hire.feishu.cn")
            || senderEmail.contains("calendar.feishu.cn")
            || subject.contains("面试邀约")
            || subject.contains("面试邀请")
            || subject.contains("面试提醒")
            || combinedLower.contains("zoom.us/j/")
            || combinedLower.contains("vc.feishu.cn/j/")
            || combinedLower.contains("meet.google.com/")

        guard isHiringOrCalendar else { return nil }
        // Pure "application received thank you" goes to low noise
        if subject.contains("简历投递感谢") { return nil }

        let meetingLink = msg.extractedLinks.first { link in
            let u = link.url.absoluteString.lowercased()
            return u.contains("feishu.cn") || u.contains("zoom.us") || u.contains("meet.google.com") || u.contains("mokahr.com")
        }?.url ?? msg.gmailWebURL

        return ActionMailDecisionCard(
            id: "schedule-\(msg.uid)",
            uids: [msg.uid],
            receivedAt: msg.receivedAt,
            gmailWebURL: msg.gmailWebURL,
            kind: .scheduleInvite(
                organizer: cleanServiceName(msg),
                title: subject.isEmpty ? "日程 / 面试邀约" : subject,
                meetingURL: meetingLink
            )
        )
    }

    private static func isRoutinePaidReceipt(subjectLower: String, senderEmail: String) -> Bool {
        subjectLower.contains("receipt for subscription payment")
            || subjectLower.contains("apple 提供的收据")
            || subjectLower.contains("电子收据")
            || subjectLower.contains("交易收据")
            || subjectLower.contains("交易流水")
            || subjectLower.contains("easypark receipt")
            || subjectLower.contains("kvittun")
            || (senderEmail.contains("lemonsqueezy") && subjectLower.contains("receipt"))
            || (senderEmail.contains("paddle.com") && subjectLower.contains("收据"))
    }

    private static func isLikelyAutomatedMarketingSender(_ email: String) -> Bool {
        let prefixes = ["newsletter@", "marketing@", "news@", "discover@", "recommendations@", "updates@", "events@", "apac-events@", "education@", "announcements@", "pinterest-recommendations@"]
        if prefixes.contains(where: { email.hasPrefix($0) }) { return true }
        let domains = [
            "@newsletter.", "@em1.", "@emktng.", "@mailer.", "@creators.gumroad.com",
            "@mail.instagram.com", "@priority.instagram.com", "maimai.mobi",
            "e.shutterstock.com", "mobbin.com", "mobbin.design", "uplabs.com",
            "n.dribbble.com", "rebrandy.net", "explore.pinterest.com", "ideas.pinterest.com",
            "inspire.pinterest.com", "discover.pinterest.com", "ls.graphics", "drop.space",
            "pixelbuddha.net", "dealjumbo.com", "news.maxon.net", "lottiefiles.com",
            "eventgo.ca", "shadowsocks.com", "lovart.ai", "mail.disneyplus.com",
            "ccsvcad@message.cmbchina.com", "e.starbucks.com.cn", "e1.starbucks.com.cn",
            "edm.lanhuapp.com", "insideapple.apple.com", "emails.wix.com",
        ]
        return domains.contains { email.contains($0) }
    }

    private static func isNoReplyAutomatedAddress(_ email: String) -> Bool {
        let markers = ["noreply", "no-reply", "no_reply", "donotreply", "do_not_reply", "do-not-reply", "notifications@", "notification@", "automated@", "system@", "mailer-daemon@"]
        return markers.contains { email.contains($0) }
    }

    private static func makeHumanReplyCard(
        msg: ActionMailRawMessage,
        summary: String,
        suggestedReplies: [String]
    ) -> ActionMailDecisionCard {
        let replySubj = msg.subject.lowercased().hasPrefix("re:") || msg.subject.hasPrefix("回复：")
            ? msg.subject
            : "Re: \(msg.subject)"
        let refs: String? = {
            if let existing = msg.referencesHeader, let mid = msg.messageIDHeader {
                return "\(existing) \(mid)"
            }
            return msg.messageIDHeader ?? msg.referencesHeader
        }()
        return ActionMailDecisionCard(
            id: "reply-\(msg.uid)",
            uids: [msg.uid],
            receivedAt: msg.receivedAt,
            gmailWebURL: msg.gmailWebURL,
            kind: .humanReply(
                senderName: msg.displaySender,
                senderEmail: msg.senderEmail,
                summary: summary,
                suggestedReplies: suggestedReplies,
                replySubject: replySubj,
                messageIDHeader: msg.messageIDHeader,
                referencesHeader: refs
            )
        )
    }

    private static func summarizeFirstSentence(subject: String, body: String) -> String {
        let cleanBody = body
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { line in
                !line.isEmpty && !line.hasPrefix(">") && !line.hasPrefix("On ") && !line.contains("写道：")
            } ?? ""
        let candidate = cleanBody.isEmpty ? subject : cleanBody
        if candidate.count <= 40 { return candidate }
        return String(candidate.prefix(39)) + "…"
    }

    private static func cleanServiceName(_ msg: ActionMailRawMessage) -> String {
        let raw = msg.displaySender
            .replacingOccurrences(of: " via Figma", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.isEmpty && !raw.contains("@") { return raw }
        let domain = msg.senderEmail.split(separator: "@").last.map(String.init) ?? msg.senderEmail
        let parts = domain.split(separator: ".")
        if parts.count >= 2 {
            return parts[parts.count - 2].capitalized
        }
        return domain
    }

    private static func firstRegexCapture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 2,
              m.range(at: 1).location != NSNotFound else {
            return nil
        }
        return ns.substring(with: m.range(at: 1))
    }

    // MARK: - Full Historical Inbox Cleanup Audit

    public static func auditHistoricalInbox(
        messages: [ActionMailRawMessage],
        config: MeonActionMailConfig = MeonActionMailConfig(),
        now: Date = Date()
    ) -> ActionMailHistoricalAuditReport {
        let sorted = messages.sorted { $0.receivedAt > $1.receivedAt }
        let staleAuthAge: TimeInterval = 24 * 3600
        let staleFigmaAge: TimeInterval = 30 * 86400

        struct GroupAcc {
            var senderName: String
            var senderEmail: String
            var uids: [UInt64]
            var unreadCount: Int
            var latestSubject: String
            var latestAt: Date
            var method: ActionMailUnsubscribeMethod?
        }

        var buckets: [ActionMailHistoricalCategory: [String: GroupAcc]] = [:]
        var protectedCount = 0

        func record(_ cat: ActionMailHistoricalCategory, msg: ActionMailRawMessage, method: ActionMailUnsubscribeMethod? = nil, groupKeyOverride: String? = nil, groupNameOverride: String? = nil) {
            var map = buckets[cat] ?? [:]
            let key = groupKeyOverride ?? msg.senderEmail.lowercased()
            let name = groupNameOverride ?? msg.displaySender
            if var acc = map[key] {
                acc.uids.append(msg.uid)
                if msg.isUnread { acc.unreadCount += 1 }
                if acc.method == nil, let method { acc.method = method }
                map[key] = acc
            } else {
                map[key] = GroupAcc(
                    senderName: name,
                    senderEmail: msg.senderEmail.lowercased(),
                    uids: [msg.uid],
                    unreadCount: msg.isUnread ? 1 : 0,
                    latestSubject: msg.subject,
                    latestAt: msg.receivedAt,
                    method: method
                )
            }
            buckets[cat] = map
        }

        for msg in sorted {
            let emailLower = msg.senderEmail.lowercased()
            let subj = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let subjLower = subj.lowercased()
            let age = now.timeIntervalSince(msg.receivedAt)

            // Always protect electronic invoices, real paid receipts, travel/visa/lottery bookings, and bounce alerts
            if classifyElectronicInvoice(msg: msg, subject: subj, combinedLower: subjLower) != nil
                || isRoutinePaidReceipt(subjectLower: subjLower, senderEmail: emailLower)
                || classifyTravelAndTicket(msg: msg, subject: subj, senderEmail: emailLower, combinedLower: subjLower) != nil
                || emailLower.contains("mailer-daemon@") {
                protectedCount += 1
                continue
            }

            // 1. User-muted senders
            if config.isSenderMuted(emailLower) {
                record(.marketingAndSubscriptions, msg: msg)
                continue
            }

            // 2. Expired OTP / Verification / Activation / Password Reset / Routine Sign-in (> 24h old)
            let isAuthOrOTP = extractVerificationCode(subject: subj, body: msg.bodyText, senderEmail: emailLower) != nil
                || isVerificationOrActivationSubject(subjLower)
                || isRoutineSignInOrOAuthSubject(subject: subj, subjectLower: subjLower)
            if isAuthOrOTP {
                if age > staleAuthAge {
                    record(.expiredAuthAndSignIn, msg: msg)
                } else {
                    protectedCount += 1
                }
                continue
            }

            // 3. Terms of Service updates, satisfaction surveys & completed refund notifications
            if matchRoutineAutoMuteNoise(subject: subj, subjectLower: subjLower, senderEmail: emailLower) != nil {
                record(.termsSurveysAndRefundNotices, msg: msg)
                continue
            }

            // 4. Stale Figma comment threads (> 30 days old)
            if emailLower.hasSuffix("figma.com") {
                if classifyFigmaAccessOrSeat(msg: msg, subject: subj, subjectLower: subjLower) != nil {
                    protectedCount += 1
                    continue
                }
                if let commentHit = parseFigmaCommentNotification(msg: msg, subject: subj) {
                    if age > staleFigmaAge {
                        record(
                            .staleFigmaNotifications,
                            msg: msg,
                            groupKeyOverride: "figma-file:\(commentHit.fileName.lowercased())",
                            groupNameOverride: "Figma · \(commentHit.fileName)"
                        )
                    } else {
                        protectedCount += 1
                    }
                    continue
                }
            }

            // 5. Marketing & Subscriptions (respecting user whitelist!)
            let unsubMethod = MeonMailMIMEParser.parseUnsubscribeDirective(
                listUnsubscribe: msg.listUnsubscribeHeader,
                listUnsubscribePost: msg.listUnsubscribePostHeader
            )
            let isBulkHeader = (msg.precedenceHeader ?? "").lowercased().contains("bulk")
                || (msg.precedenceHeader ?? "").lowercased().contains("list")
            if !config.isSenderWhitelisted(emailLower),
               unsubMethod != nil || isBulkHeader || isLikelyAutomatedMarketingSender(emailLower) {
                record(.marketingAndSubscriptions, msg: msg, method: unsubMethod)
                continue
            }

            protectedCount += 1
        }

        let orderedCategories = ActionMailHistoricalCategory.allCases
        let builtBuckets: [ActionMailHistoricalBucket] = orderedCategories.compactMap { cat in
            guard let map = buckets[cat], !map.isEmpty else { return nil }
            let groups = map.map { key, acc in
                ActionMailSubscriptionGroup(
                    senderEmail: key,
                    senderName: acc.senderName,
                    uids: acc.uids,
                    unreadCount: acc.unreadCount,
                    latestSubject: acc.latestSubject,
                    latestReceivedAt: acc.latestAt,
                    unsubscribeMethod: acc.method
                )
            }
            .sorted { lhs, rhs in
                if lhs.uids.count != rhs.uids.count { return lhs.uids.count > rhs.uids.count }
                return lhs.latestReceivedAt > rhs.latestReceivedAt
            }
            return ActionMailHistoricalBucket(category: cat, senderGroups: groups)
        }

        return ActionMailHistoricalAuditReport(
            totalScanned: messages.count,
            protectedCount: protectedCount,
            buckets: builtBuckets,
            scannedAt: now
        )
    }

    private static func isVerificationOrActivationSubject(_ subjectLower: String) -> Bool {
        subjectLower.contains("验证码")
            || subjectLower.contains("驗證碼")
            || subjectLower.contains("确认你的邮箱")
            || subjectLower.contains("确认您的电子邮箱")
            || subjectLower.contains("验证您的")
            || subjectLower.contains("激活您的")
            || subjectLower.contains("重置密码")
            || subjectLower.contains("密码重设")
            || subjectLower.contains("verify your ")
            || subjectLower.contains("confirm your ")
            || subjectLower.contains("account activation")
            || subjectLower.contains("activate your ")
            || subjectLower.contains("security code")
            || subjectLower.contains("verification code")
            || subjectLower.contains("temp login code")
    }

    private static func isRoutineSignInOrOAuthSubject(subject: String, subjectLower: String) -> Bool {
        subject.contains("共享了一些 Google 账号数据")
            || subject.contains("登录了 iCloud")
            || subject.contains("安全提醒")
            || subjectLower.contains("new sign-in to your")
            || subjectLower.contains("new login to ")
            || subject.contains("新登录通知")
            || subject.contains("登入 X 的新活動")
            || subject.contains("登入 Twitter 的新活動")
            || subject.contains("访问权限已更新")
            || subjectLower.contains("please review this sign in")
    }
}

// MARK: - Historical Audit Models

public enum ActionMailHistoricalCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case marketingAndSubscriptions
    case expiredAuthAndSignIn
    case termsSurveysAndRefundNotices
    case staleFigmaNotifications

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .marketingAndSubscriptions:
            return "营销推广与历史订阅"
        case .expiredAuthAndSignIn:
            return "过期验证码、激活与登录提醒"
        case .termsSurveysAndRefundNotices:
            return "条款更新、调研问卷与已完结退款"
        case .staleFigmaNotifications:
            return "30 天前的历史项目 Figma 评论"
        }
    }

    public var subtitle: String {
        switch self {
        case .marketingAndSubscriptions:
            return "从未互动或已停发的推广周刊、素材促销与社区算法推送"
        case .expiredAuthAndSignIn:
            return "超过 24 小时的一次性验证码、账号激活与常规登录提醒"
        case .termsSurveysAndRefundNotices:
            return "各平台隐私条款变更、满意度问卷及无需操作的退款成功通知"
        case .staleFigmaNotifications:
            return "一个月前旧设计稿积累的碎片化评论邮件（建议归档移出收件箱）"
        }
    }

    public var symbolName: String {
        switch self {
        case .marketingAndSubscriptions: return "megaphone.fill"
        case .expiredAuthAndSignIn: return "key.slash.fill"
        case .termsSurveysAndRefundNotices: return "doc.badge.gearshape.fill"
        case .staleFigmaNotifications: return "bubble.left.and.bubble.right.fill"
        }
    }
}

public struct ActionMailHistoricalBucket: Equatable, Sendable, Identifiable {
    public let category: ActionMailHistoricalCategory
    public let senderGroups: [ActionMailSubscriptionGroup]

    public var id: String { category.rawValue }

    public init(category: ActionMailHistoricalCategory, senderGroups: [ActionMailSubscriptionGroup]) {
        self.category = category
        self.senderGroups = senderGroups
    }

    public var totalMessages: Int {
        senderGroups.reduce(0) { $0 + $1.uids.count }
    }
}

public struct ActionMailHistoricalAuditReport: Equatable, Sendable {
    public let totalScanned: Int
    public let protectedCount: Int
    public let buckets: [ActionMailHistoricalBucket]
    public let scannedAt: Date

    public init(
        totalScanned: Int,
        protectedCount: Int,
        buckets: [ActionMailHistoricalBucket],
        scannedAt: Date = Date()
    ) {
        self.totalScanned = totalScanned
        self.protectedCount = protectedCount
        self.buckets = buckets
        self.scannedAt = scannedAt
    }

    public var totalCleanableMessages: Int {
        buckets.reduce(0) { $0 + $1.totalMessages }
    }
}
