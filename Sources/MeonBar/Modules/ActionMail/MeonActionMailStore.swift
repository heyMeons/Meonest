import AppKit
import Combine
import Foundation
import MeonBarModulesCore

private struct ActionMailDiskCache: Codable {
    var messages: [ActionMailRawMessage]
    var aiOverrides: [UInt64: ActionMailAIEnrichment]
    var surfacedEphemeralUIDs: [UInt64]
    var autoArchivedNoiseUIDs: [UInt64]
    var lastSyncedAt: Date?
}

@MainActor
final class MeonActionMailStore: ObservableObject {
    @Published private(set) var config: MeonActionMailConfig
    @Published private(set) var hasStoredAppPassword: Bool = false
    @Published private(set) var hasStoredAIKey: Bool = false
    @Published private(set) var snapshot: ActionMailSnapshot = .empty
    @Published private(set) var isSyncing: Bool = false
    @Published private(set) var lastError: String?
    @Published private(set) var lastNotice: String?

    // Inline reply composer state
    @Published var activeReplyCardID: String?
    @Published var replyDraftText: String = ""
    @Published private(set) var isSendingReply: Bool = false
    @Published private(set) var isBatchWorking: Bool = false

    // OpenAI-compatible AI endpoint test state
    @Published private(set) var isTestingAIEndpoint: Bool = false
    @Published private(set) var aiTestStatusText: String?
    @Published private(set) var aiTestSucceeded: Bool = false

    // Full Historical Inbox Scan & Cleanup state
    @Published var historyScanIncludeAllMail: Bool = true
    @Published private(set) var historyScannedMailbox: String = "INBOX"
    @Published private(set) var isAuditingHistory: Bool = false
    @Published private(set) var historyScanProgress: (scanned: Int, total: Int)?
    @Published private(set) var historicalReport: ActionMailHistoricalAuditReport?
    @Published var selectedHistoricalCategories: Set<ActionMailHistoricalCategory> = Set(ActionMailHistoricalCategory.allCases)
    @Published var excludedHistoricalGroupIDs: Set<String> = []
    @Published var alsoUnsubscribeDuringHistoryCleanup: Bool = true
    @Published private(set) var isExecutingHistoryCleanup: Bool = false
    @Published private(set) var historyCleanupStatusText: String?

    /// Emits whenever a brand-new unseen OTP or Magic Link arrives so `TaskbarScreenOrchestrator` can auto-open the ambient popover.
    @Published private(set) var ambientPopupToken: UUID?

    private let defaults: UserDefaults
    private let transport = MeonGmailTransport()
    private var pollTimer: Timer?
    private var historyScanTask: Task<Void, Never>?
    private var started = false
    private var isPreviewSession = false

    private var cachedMessages: [ActionMailRawMessage] = []
    private var aiOverrides: [UInt64: ActionMailAIEnrichment] = [:]
    private var surfacedEphemeralUIDs: Set<UInt64> = []
    private var autoArchivedNoiseUIDs: Set<UInt64> = []
    private var locallyDismissedUIDs: Set<UInt64> = []

    private static let configDefaultsKey = "meonbar.actionMail.config.v1"

    private static var cacheFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base
            .appendingPathComponent("MeonBar", isDirectory: true)
            .appendingPathComponent("action-mail-cache.json")
    }

    var isConfigured: Bool {
        !config.accountEmail.isEmpty && hasStoredAppPassword
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.configDefaultsKey),
           let decoded = try? JSONDecoder().decode(MeonActionMailConfig.self, from: data) {
            self.config = decoded
        } else {
            self.config = MeonActionMailConfig()
        }
        reloadVaultStatus()
        loadDiskCache()
    }

    func start(forPreview: Bool = false) {
        guard !started else { return }
        started = true
        isPreviewSession = forPreview
        if forPreview {
            seedPreviewShowcase()
            return
        }
        reloadVaultStatus()
        reschedulePolling()
        if isConfigured {
            Task { await performSync(manual: false) }
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        historyScanTask?.cancel()
        historyScanTask = nil
        started = false
    }

    func seedPreviewShowcase() {
        snapshot = ActionMailSnapshot.previewShowcase()
        hasStoredAppPassword = true
        if config.accountEmail.isEmpty {
            var next = config
            next.accountEmail = "alice@example.com"
            config = next
        }
    }

    // MARK: - Configuration & Vault Management

    func updateConfig(_ mutate: (inout MeonActionMailConfig) -> Void) {
        var next = config
        mutate(&next)
        next = MeonActionMailConfig(
            accountEmail: next.accountEmail,
            imapHost: next.imapHost,
            imapPort: next.imapPort,
            smtpHost: next.smtpHost,
            smtpPort: next.smtpPort,
            pollIntervalSeconds: next.pollIntervalSeconds,
            lookbackDays: next.lookbackDays,
            autoCopyVerificationCodes: next.autoCopyVerificationCodes,
            autoPopupOnEphemeralMail: next.autoPopupOnEphemeralMail,
            autoArchiveRoutineNoise: next.autoArchiveRoutineNoise,
            invoiceSaveDirectory: next.invoiceSaveDirectory,
            enableAIEnrichment: next.enableAIEnrichment,
            aiBaseURL: next.aiBaseURL,
            aiModel: next.aiModel,
            mutedSenders: next.mutedSenders,
            whitelistedSenders: next.whitelistedSenders
        )
        config = next
        if let encoded = try? JSONEncoder().encode(next) {
            defaults.set(encoded, forKey: Self.configDefaultsKey)
        }
        reclassifyFromCache()
        if started && !isPreviewSession {
            reschedulePolling()
        }
    }

    func saveCredentialsAndConnect(email: String, appPassword: String?, aiAPIKey: String?) {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        var secrets = MeonActionMailVault.load()
        if let appPassword, !appPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            secrets.appPassword = MeonActionMailConfig.sanitizeAppPassword(appPassword)
        }
        if let aiAPIKey {
            let trimmed = aiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                secrets.aiAPIKey = trimmed
            }
        }
        do {
            try MeonActionMailVault.save(secrets)
            reloadVaultStatus()
            updateConfig { $0.accountEmail = cleanEmail }
            lastError = nil
            showTransientNotice("凭据已加密保存")
            if !isPreviewSession, appPassword != nil {
                Task { await performSync(manual: true) }
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func saveAIEndpointSettings(baseURL: String, model: String, apiKeyDraft: String?) {
        if let apiKeyDraft, !apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var secrets = MeonActionMailVault.load()
            secrets.aiAPIKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            try? MeonActionMailVault.save(secrets)
            reloadVaultStatus()
        }
        updateConfig {
            $0.aiBaseURL = baseURL
            $0.aiModel = model
        }
        aiTestStatusText = "接口配置已保存"
        aiTestSucceeded = true
    }

    func testAIEndpoint(baseURL: String, model: String, apiKeyDraft: String) {
        guard !isTestingAIEndpoint else { return }
        let draftKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveKey = draftKey.isEmpty ? MeonActionMailVault.load().aiAPIKey : draftKey
        let cleanBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? MeonActionMailConfig.defaultAIBaseURL : baseURL
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? MeonActionMailConfig.defaultAIModel : model

        isTestingAIEndpoint = true
        aiTestStatusText = "正在测试连通性…"
        Task {
            do {
                let status = try await transport.testOpenAICompatibleEndpoint(
                    baseURL: cleanBase,
                    apiKey: effectiveKey,
                    model: cleanModel
                )
                self.isTestingAIEndpoint = false
                self.aiTestSucceeded = true
                self.aiTestStatusText = status
                if !draftKey.isEmpty {
                    self.saveAIEndpointSettings(baseURL: cleanBase, model: cleanModel, apiKeyDraft: draftKey)
                }
            } catch {
                self.isTestingAIEndpoint = false
                self.aiTestSucceeded = false
                self.aiTestStatusText = error.localizedDescription
            }
        }
    }

    func clearAIKey() {
        var secrets = MeonActionMailVault.load()
        secrets.aiAPIKey = ""
        try? MeonActionMailVault.save(secrets)
        reloadVaultStatus()
        aiTestStatusText = nil
        showTransientNotice("已移除 AI 接口密钥，仅使用本地零延迟规则引擎")
    }

    func disconnectAccount() {
        MeonActionMailVault.clear()
        reloadVaultStatus()
        cachedMessages = []
        aiOverrides = [:]
        locallyDismissedUIDs = []
        historicalReport = nil
        snapshot = .empty
        lastError = nil
        try? FileManager.default.removeItem(at: Self.cacheFileURL)
        showTransientNotice("已断开邮箱连接并清除本地缓存")
    }

    func refreshNow() {
        if isPreviewSession {
            seedPreviewShowcase()
            showTransientNotice("已刷新预览数据")
            return
        }
        Task { await performSync(manual: true) }
    }

    // MARK: - Full Historical Inbox Scan & Batch Cleanup

    func startFullHistoricalInboxScan() {
        guard isConfigured, !isAuditingHistory, !isExecutingHistoryCleanup else { return }
        if isPreviewSession {
            historicalReport = ActionMailHistoricalAuditReport(
                totalScanned: 4531,
                protectedCount: 1412,
                buckets: [
                    ActionMailHistoricalBucket(category: .marketingAndSubscriptions, senderGroups: snapshot.subscriptionGroups),
                ]
            )
            return
        }

        let secrets = MeonActionMailVault.load()
        guard !secrets.appPassword.isEmpty else { return }
        let cfg = config

        isAuditingHistory = true
        historyScanProgress = (0, 0)
        historyCleanupStatusText = nil
        lastError = nil

        historyScanTask?.cancel()
        let includeAll = historyScanIncludeAllMail
        historyScanTask = Task {
            do {
                let (mailboxName, allHeaders) = try await transport.fetchAllInboxHeadersForHistoricalAudit(
                    includeArchivedAllMail: includeAll,
                    config: cfg,
                    appPassword: secrets.appPassword
                ) { scanned, total in
                    Task { @MainActor [weak self] in
                        self?.historyScanProgress = (scanned, total)
                    }
                }
                let report = MeonActionMailClassifier.auditHistoricalInbox(
                    messages: allHeaders,
                    config: cfg,
                    now: Date()
                )
                self.historyScannedMailbox = mailboxName
                self.historicalReport = report
                self.selectedHistoricalCategories = Set(report.buckets.map(\.category))
                self.excludedHistoricalGroupIDs = []
                self.isAuditingHistory = false
                self.historyScanProgress = nil
            } catch is CancellationError {
                self.isAuditingHistory = false
                self.historyScanProgress = nil
            } catch {
                self.isAuditingHistory = false
                self.historyScanProgress = nil
                self.lastError = error.localizedDescription
            }
        }
    }

    func cancelHistoricalScan() {
        historyScanTask?.cancel()
        historyScanTask = nil
        isAuditingHistory = false
        historyScanProgress = nil
    }

    var selectedHistoricalCleanupUIDs: [UInt64] {
        guard let report = historicalReport else { return [] }
        var uids: [UInt64] = []
        for bucket in report.buckets where selectedHistoricalCategories.contains(bucket.category) {
            for grp in bucket.senderGroups where !excludedHistoricalGroupIDs.contains(bucketGroupKey(bucket.category, grp)) {
                uids.append(contentsOf: grp.uids)
            }
        }
        return uids
    }

    func bucketGroupKey(_ category: ActionMailHistoricalCategory, _ group: ActionMailSubscriptionGroup) -> String {
        "\(category.rawValue)|\(group.id)"
    }

    func isHistoricalGroupSelected(_ category: ActionMailHistoricalCategory, _ group: ActionMailSubscriptionGroup) -> Bool {
        selectedHistoricalCategories.contains(category)
            && !excludedHistoricalGroupIDs.contains(bucketGroupKey(category, group))
    }

    func toggleHistoricalGroup(_ category: ActionMailHistoricalCategory, _ group: ActionMailSubscriptionGroup, selected: Bool) {
        let key = bucketGroupKey(category, group)
        if selected {
            selectedHistoricalCategories.insert(category)
            excludedHistoricalGroupIDs.remove(key)
        } else {
            excludedHistoricalGroupIDs.insert(key)
        }
    }

    func executeSelectedHistoricalCleanup(moveToTrash: Bool) {
        guard let report = historicalReport, !isExecutingHistoryCleanup else { return }
        let targetUIDs = selectedHistoricalCleanupUIDs
        guard !targetUIDs.isEmpty else { return }

        if isPreviewSession {
            historicalReport = nil
            historyCleanupStatusText = moveToTrash
                ? "已将 \(targetUIDs.count) 封邮件移入废纸篓（30天内可恢复）"
                : "已归档 \(targetUIDs.count) 封历史邮件"
            return
        }

        let secrets = MeonActionMailVault.load()
        let cfg = config
        isExecutingHistoryCleanup = true
        lastError = nil

        // Collect RFC 8058 One-Click unsubscribe targets if marketing bucket is selected
        var oneClickUnsubURLs: [URL] = []
        if alsoUnsubscribeDuringHistoryCleanup,
           selectedHistoricalCategories.contains(.marketingAndSubscriptions),
           let mktBucket = report.buckets.first(where: { $0.category == .marketingAndSubscriptions }) {
            for grp in mktBucket.senderGroups where !excludedHistoricalGroupIDs.contains(bucketGroupKey(.marketingAndSubscriptions, grp)) {
                if case let .rfc8058OneClick(url) = grp.unsubscribeMethod {
                    oneClickUnsubURLs.append(url)
                }
            }
        }

        Task {
            var unsubCount = 0
            if !oneClickUnsubURLs.isEmpty {
                self.historyCleanupStatusText = "正在静默退订 \(oneClickUnsubURLs.count) 个活跃订阅源…"
                for url in oneClickUnsubURLs {
                    if (try? await transport.executeRFC8058OneClickUnsubscribe(url: url)) != nil {
                        unsubCount += 1
                    }
                }
            }

            let actionVerb = moveToTrash ? "移入废纸篓" : "归档"
            self.historyCleanupStatusText = "正在批量\(actionVerb) 0 / \(targetUIDs.count) 封…"

            do {
                let srcBox = self.historyScannedMailbox
                if moveToTrash {
                    try await transport.moveMessagesToTrash(
                        uids: targetUIDs,
                        sourceMailbox: srcBox,
                        config: cfg,
                        appPassword: secrets.appPassword
                    ) { done, total in
                        Task { @MainActor [weak self] in
                            self?.historyCleanupStatusText = "正在批量移入废纸篓 \(done) / \(total) 封…"
                        }
                    }
                } else {
                    try await transport.archiveMessages(
                        uids: targetUIDs,
                        sourceMailbox: srcBox,
                        config: cfg,
                        appPassword: secrets.appPassword
                    ) { done, total in
                        Task { @MainActor [weak self] in
                            self?.historyCleanupStatusText = "正在批量归档 \(done) / \(total) 封…"
                        }
                    }
                }

                // Prune cleaned UIDs from current report & live popover cache
                let cleanedSet = Set(targetUIDs)
                for u in cleanedSet { self.locallyDismissedUIDs.insert(u) }
                self.cachedMessages.removeAll { cleanedSet.contains($0.uid) }
                self.reclassifyFromCache()
                self.saveDiskCache()

                let remainingBuckets: [ActionMailHistoricalBucket] = report.buckets.compactMap { b in
                    let remGroups = b.senderGroups.compactMap { g -> ActionMailSubscriptionGroup? in
                        let remUIDs = g.uids.filter { !cleanedSet.contains($0) }
                        guard !remUIDs.isEmpty else { return nil }
                        return ActionMailSubscriptionGroup(
                            senderEmail: g.senderEmail,
                            senderName: g.senderName,
                            uids: remUIDs,
                            unreadCount: min(g.unreadCount, remUIDs.count),
                            latestSubject: g.latestSubject,
                            latestReceivedAt: g.latestReceivedAt,
                            unsubscribeMethod: g.unsubscribeMethod
                        )
                    }
                    guard !remGroups.isEmpty else { return nil }
                    return ActionMailHistoricalBucket(category: b.category, senderGroups: remGroups)
                }

                self.historicalReport = ActionMailHistoricalAuditReport(
                    totalScanned: max(0, report.totalScanned - cleanedSet.count),
                    protectedCount: report.protectedCount,
                    buckets: remainingBuckets,
                    scannedAt: Date()
                )
                self.isExecutingHistoryCleanup = false
                let unsubSuffix = unsubCount > 0 ? "（并同步退订 \(unsubCount) 家活跃源）" : ""
                self.historyCleanupStatusText = moveToTrash
                    ? "已将 \(cleanedSet.count) 封邮件移入 Gmail 废纸篓（30天内可恢复）\(unsubSuffix)"
                    : "已将 \(cleanedSet.count) 封历史邮件归档移出收件箱\(unsubSuffix)"
            } catch {
                self.isExecutingHistoryCleanup = false
                self.lastError = error.localizedDescription
            }
        }
    }

    // MARK: - Popover Card Actions

    func copyAndArchiveEphemeral(_ card: ActionMailEphemeralCard) {
        if case let .verificationCode(code) = card.payload {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
            showTransientNotice("已复制验证码 \(code) 并归档邮件")
        }
        archiveUIDsOptimistically([card.uid])
    }

    func openMagicLinkAndArchive(_ card: ActionMailEphemeralCard) {
        if case let .magicLink(url, _) = card.payload {
            NSWorkspace.shared.open(url)
            showTransientNotice("已打开验证链接并归档邮件")
        }
        archiveUIDsOptimistically([card.uid])
    }

    func acknowledgeSignInAndArchive(_ card: ActionMailEphemeralCard) {
        showTransientNotice("已确认登录通知并归档")
        archiveUIDsOptimistically([card.uid])
    }

    func executePrimaryDecision(_ card: ActionMailDecisionCard) {
        switch card.kind {
        case let .figmaAccessOrSeat(_, _, _, approvalURL):
            openURLWithFallback(primary: approvalURL, fallback: card.gmailWebURL)
        case let .figmaCommentDigest(fileName, _, count, desktopURL, webURL):
            let hasFigmaDesktop = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.figma.Desktop") != nil
            if hasFigmaDesktop {
                if let desktopURL {
                    NSWorkspace.shared.open(desktopURL)
                } else if let webURL {
                    // Unwrap click.figma.com 302 redirect into figma:// desktop deep link when Figma.app is installed
                    Task {
                        if let resolved = await transport.resolveFirstRedirectLocation(webURL),
                           let deep = MeonActionMailClassifier.convertToFigmaDesktopURL(resolved) {
                            NSWorkspace.shared.open(deep)
                        } else {
                            NSWorkspace.shared.open(webURL)
                        }
                    }
                } else if let fallback = card.gmailWebURL {
                    NSWorkspace.shared.open(fallback)
                }
            } else {
                // Direct 0ms jump to "View in Figma" link in default browser
                openURLWithFallback(primary: webURL, fallback: card.gmailWebURL)
            }
            showTransientNotice("已直达 \(fileName) 并归档 \(count) 封通知")
            archiveUIDsOptimistically(card.uids)
        case let .ecommerceDeadline(_, _, detailURL):
            openURLWithFallback(primary: detailURL, fallback: card.gmailWebURL)
        case let .accountAlert(_, _, _, actionURL):
            openURLWithFallback(primary: actionURL, fallback: card.gmailWebURL)
        case let .scheduleInvite(_, _, meetingURL):
            openURLWithFallback(primary: meetingURL, fallback: card.gmailWebURL)
        case let .humanReply(_, _, _, suggested, _, _, _):
            toggleInlineReply(for: card, initialText: suggested.first ?? "")
        }
    }

    func archiveDecisionCard(_ card: ActionMailDecisionCard) {
        if activeReplyCardID == card.id {
            activeReplyCardID = nil
            replyDraftText = ""
        }
        archiveUIDsOptimistically(card.uids)
        showTransientNotice("已标为已读并归档")
    }

    func toggleInlineReply(for card: ActionMailDecisionCard, initialText: String = "") {
        if activeReplyCardID == card.id {
            activeReplyCardID = nil
            replyDraftText = ""
        } else {
            activeReplyCardID = card.id
            replyDraftText = initialText
        }
    }

    func sendConfirmedInlineReply(for card: ActionMailDecisionCard) {
        guard case let .humanReply(senderName, senderEmail, _, _, replySubject, messageIDHeader, referencesHeader) = card.kind else {
            return
        }
        let body = replyDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !isSendingReply else { return }

        if isPreviewSession {
            activeReplyCardID = nil
            replyDraftText = ""
            archiveUIDsOptimistically(card.uids)
            showTransientNotice("已发送回复给 \(senderName) 并归档会话")
            return
        }

        let secrets = MeonActionMailVault.load()
        isSendingReply = true
        lastError = nil
        let cfg = config
        Task {
            do {
                try await transport.sendSMTPMail(
                    to: senderEmail,
                    subject: replySubject,
                    body: body,
                    inReplyTo: messageIDHeader,
                    references: referencesHeader,
                    config: cfg,
                    appPassword: secrets.appPassword
                )
                self.isSendingReply = false
                self.activeReplyCardID = nil
                self.replyDraftText = ""
                self.archiveUIDsOptimistically(card.uids)
                self.showTransientNotice("已发送回复给 \(senderName) 并归档原邮件")
            } catch {
                self.isSendingReply = false
                self.lastError = error.localizedDescription
            }
        }
    }

    // MARK: - Drawers: Electronic Invoices, Travel & Subscriptions

    func saveInvoiceAndArchive(_ item: ActionMailInvoiceItem) {
        Task {
            let savedCount = await downloadInvoiceItem(item)
            if savedCount > 0 {
                archiveUIDsOptimistically([item.uid])
                showTransientNotice("已保存 \(item.merchant) 发票至 \(config.invoiceSaveDirectory)")
            } else if let dl = item.downloadURL ?? item.gmailWebURL {
                NSWorkspace.shared.open(dl)
                showTransientNotice("已打开 \(item.merchant) 开票下载页")
            }
        }
    }

    func saveAllInvoicesAndArchive() {
        let items = snapshot.invoices
        guard !items.isEmpty, !isBatchWorking else { return }
        if isPreviewSession {
            archiveUIDsOptimistically(items.map(\.uid))
            showTransientNotice("已批量归集 \(items.count) 张电子发票至 \(config.invoiceSaveDirectory)")
            return
        }
        isBatchWorking = true
        Task {
            var archivedUIDs: [UInt64] = []
            var openedLinks = 0
            for item in items {
                let count = await downloadInvoiceItem(item)
                if count > 0 {
                    archivedUIDs.append(item.uid)
                } else if let url = item.downloadURL {
                    NSWorkspace.shared.open(url)
                    openedLinks += 1
                }
            }
            isBatchWorking = false
            if !archivedUIDs.isEmpty {
                archiveUIDsOptimistically(archivedUIDs)
            }
            let folderURL = URL(fileURLWithPath: monthInvoiceDirectoryPath(), isDirectory: true)
            if FileManager.default.fileExists(atPath: folderURL.path) {
                NSWorkspace.shared.activateFileViewerSelecting([folderURL])
            }
            if openedLinks > 0 {
                showTransientNotice("已落盘 \(archivedUIDs.count) 张 PDF，并打开 \(openedLinks) 个外部电票链接")
            } else {
                showTransientNotice("已批量落盘 \(archivedUIDs.count) 张发票 PDF 并归档")
            }
        }
    }

    func copyReferenceCode(_ code: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        showTransientNotice("已复制凭证号 \(code)")
    }

    func unsubscribeGroup(_ group: ActionMailSubscriptionGroup) {
        if isPreviewSession {
            archiveUIDsOptimistically(group.uids)
            showTransientNotice("已退订 \(group.senderName) 并清理 \(group.uids.count) 封邮件")
            return
        }

        switch group.unsubscribeMethod {
        case let .rfc8058OneClick(url):
            Task {
                do {
                    try await transport.executeRFC8058OneClickUnsubscribe(url: url)
                    self.archiveUIDsOptimistically(group.uids)
                    self.showTransientNotice("已静默退订 \(group.senderName) 并归档 \(group.uids.count) 封邮件")
                } catch {
                    self.lastError = error.localizedDescription
                }
            }
        case let .mailto(address, subject, body):
            let secrets = MeonActionMailVault.load()
            let cfg = config
            Task {
                do {
                    try await transport.sendSMTPMail(
                        to: address,
                        subject: subject ?? "Unsubscribe",
                        body: body ?? "Unsubscribe",
                        config: cfg,
                        appPassword: secrets.appPassword
                    )
                    self.archiveUIDsOptimistically(group.uids)
                    self.showTransientNotice("已发送退订指令给 \(group.senderName) 并归档")
                } catch {
                    self.lastError = error.localizedDescription
                }
            }
        case let .webPage(url):
            NSWorkspace.shared.open(url)
            showTransientNotice("已打开 \(group.senderName) 退订页面")
        case nil:
            muteSenderLocallyAndArchive(email: group.senderEmail, uids: group.uids)
        }
    }

    func batchUnsubscribeAllOneClick() {
        let targets = snapshot.oneClickUnsubscribeGroups
        guard !targets.isEmpty, !isBatchWorking else { return }
        if isPreviewSession {
            let allUIDs = targets.flatMap(\.uids)
            archiveUIDsOptimistically(allUIDs)
            showTransientNotice("已一键退订 \(targets.count) 个订阅源（共 \(allUIDs.count) 封）")
            return
        }

        isBatchWorking = true
        let secrets = MeonActionMailVault.load()
        let cfg = config
        Task {
            var succeededUIDs: [UInt64] = []
            var succeededSenders = 0
            for grp in targets {
                do {
                    switch grp.unsubscribeMethod {
                    case let .rfc8058OneClick(url):
                        try await transport.executeRFC8058OneClickUnsubscribe(url: url)
                        succeededUIDs.append(contentsOf: grp.uids)
                        succeededSenders += 1
                    case let .mailto(address, subject, body):
                        try await transport.sendSMTPMail(
                            to: address,
                            subject: subject ?? "Unsubscribe",
                            body: body ?? "Unsubscribe",
                            config: cfg,
                            appPassword: secrets.appPassword
                        )
                        succeededUIDs.append(contentsOf: grp.uids)
                        succeededSenders += 1
                    default:
                        break
                    }
                } catch {
                    continue
                }
            }
            self.isBatchWorking = false
            if !succeededUIDs.isEmpty {
                self.archiveUIDsOptimistically(succeededUIDs)
                self.showTransientNotice("已一键退订 \(succeededSenders) 家订阅源并归档 \(succeededUIDs.count) 封邮件")
            } else {
                self.lastError = "一键退订请求未能完成，可展开列表单独退订或静默屏蔽"
            }
        }
    }

    func muteSenderLocallyAndArchive(email: String, uids: [UInt64]) {
        updateConfig { cfg in
            cfg.mutedSenders.append(email.lowercased())
        }
        archiveUIDsOptimistically(uids)
        showTransientNotice("已将 \(email) 加入本地静默过滤，后续来信自动归档")
    }

    func whitelistSender(email: String) {
        updateConfig { cfg in
            cfg.whitelistedSenders.append(email.lowercased())
            cfg.mutedSenders.removeAll { $0 == email.lowercased() }
        }
        if let report = historicalReport {
            let cleanEmail = email.lowercased()
            let updatedBuckets = report.buckets.compactMap { b -> ActionMailHistoricalBucket? in
                let rem = b.senderGroups.filter { $0.senderEmail.lowercased() != cleanEmail }
                return rem.isEmpty ? nil : ActionMailHistoricalBucket(category: b.category, senderGroups: rem)
            }
            historicalReport = ActionMailHistoricalAuditReport(
                totalScanned: report.totalScanned,
                protectedCount: report.protectedCount,
                buckets: updatedBuckets,
                scannedAt: report.scannedAt
            )
        }
        showTransientNotice("已将 \(email) 加入保留白名单")
    }

    func unmuteSender(email: String) {
        updateConfig { cfg in
            cfg.mutedSenders.removeAll { $0 == email.lowercased() }
        }
    }

    func restoreMutedItemToInbox(_ item: ActionMailMutedItem) {
        if item.reason == .userMuted {
            unmuteSender(email: item.senderEmail)
        } else {
            whitelistSender(email: item.senderEmail)
        }
        guard !isPreviewSession else {
            showTransientNotice("已撤回静默并移回收件箱")
            return
        }
        let secrets = MeonActionMailVault.load()
        let cfg = config
        Task {
            try? await transport.restoreMessageToInbox(
                uid: item.uid,
                subject: item.subject,
                config: cfg,
                appPassword: secrets.appPassword
            )
            await performSync(manual: false)
        }
    }

    func openMailURL(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Sync Pipeline

    private func performSync(manual: Bool) async {
        guard isConfigured, !isSyncing else { return }
        let secrets = MeonActionMailVault.load()
        guard !secrets.appPassword.isEmpty else { return }

        isSyncing = true
        if manual { lastError = nil }
        let cfg = config

        do {
            let fetched = try await transport.fetchRecentInboxMessages(
                config: cfg,
                appPassword: secrets.appPassword
            )
            let visible = fetched.filter { !locallyDismissedUIDs.contains($0.uid) }

            // Optional L1 OpenAI-compatible enrichment (AIHubMix / DeepSeek / OpenAI) for human candidates
            if cfg.enableAIEnrichment, !secrets.aiAPIKey.isEmpty {
                let preliminary = MeonActionMailClassifier.classify(
                    messages: visible,
                    config: cfg,
                    aiOverrides: aiOverrides
                )
                let humanUIDs = preliminary.decisionCards
                    .compactMap { card -> UInt64? in
                        if case .humanReply = card.kind { return card.uids.first }
                        return nil
                    }
                    .filter { aiOverrides[$0] == nil }
                    .prefix(4)

                for uid in humanUIDs {
                    if let rawMsg = visible.first(where: { $0.uid == uid }),
                       let enriched = await transport.enrichHumanCandidateWithOpenAICompatible(
                           message: rawMsg,
                           baseURL: cfg.aiBaseURL,
                           apiKey: secrets.aiAPIKey,
                           model: cfg.aiModel
                       ) {
                        aiOverrides[uid] = enriched
                    }
                }
            }

            let now = Date()
            let nextSnapshot = MeonActionMailClassifier.classify(
                messages: visible,
                config: cfg,
                aiOverrides: aiOverrides,
                now: now
            )

            var shouldTriggerPopup = false
            for card in nextSnapshot.ephemeralCards where card.isHighPriorityPopupTrigger {
                let isRecent = now.timeIntervalSince(card.receivedAt) <= 8 * 60
                if isRecent, surfacedEphemeralUIDs.insert(card.uid).inserted {
                    shouldTriggerPopup = true
                    if cfg.autoCopyVerificationCodes,
                       case let .verificationCode(code) = card.payload {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(code, forType: .string)
                        showTransientNotice("新验证码 \(code) 已自动复制到剪贴板")
                    }
                }
            }

            if cfg.autoArchiveRoutineNoise {
                let freshNoiseUIDs = nextSnapshot.autoMutedItems
                    .map(\.uid)
                    .filter { autoArchivedNoiseUIDs.insert($0).inserted }
                if !freshNoiseUIDs.isEmpty {
                    Task {
                        try? await transport.archiveMessages(
                            uids: freshNoiseUIDs,
                            config: cfg,
                            appPassword: secrets.appPassword
                        )
                    }
                }
            }

            self.cachedMessages = visible
            self.snapshot = nextSnapshot
            self.lastError = nil
            self.isSyncing = false
            saveDiskCache()

            if shouldTriggerPopup, cfg.autoPopupOnEphemeralMail {
                self.ambientPopupToken = UUID()
            }
        } catch {
            self.isSyncing = false
            self.lastError = error.localizedDescription
        }
    }

    private func archiveUIDsOptimistically(_ uids: [UInt64]) {
        guard !uids.isEmpty else { return }
        for u in uids { locallyDismissedUIDs.insert(u) }
        cachedMessages.removeAll { locallyDismissedUIDs.contains($0.uid) }
        if isPreviewSession {
            var next = snapshot
            let set = Set(uids)
            next.ephemeralCards.removeAll { set.contains($0.uid) }
            next.decisionCards.removeAll { !$0.uids.filter({ !set.contains($0) }).isEmpty ? false : true }
            next.invoices.removeAll { set.contains($0.uid) }
            next.travelItems.removeAll { set.contains($0.uid) }
            next.subscriptionGroups.removeAll { set.isSuperset(of: $0.uids) }
            snapshot = next
            return
        }
        reclassifyFromCache()
        saveDiskCache()

        let secrets = MeonActionMailVault.load()
        let cfg = config
        Task {
            do {
                try await transport.archiveMessages(uids: uids, config: cfg, appPassword: secrets.appPassword)
            } catch {
                self.lastError = error.localizedDescription
            }
        }
    }

    private func downloadInvoiceItem(_ item: ActionMailInvoiceItem) async -> Int {
        let dirPath = monthInvoiceDirectoryPath(for: item.receivedAt)
        let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let secrets = MeonActionMailVault.load()
        var saved = 0

        if !item.pdfParts.isEmpty,
           let blobs = try? await transport.fetchFullMessagePDFPayloads(
               uid: item.uid,
               config: config,
               appPassword: secrets.appPassword
           ) {
            for (idx, blob) in blobs.enumerated() {
                let targetName = buildCleanInvoiceFilename(item: item, fallback: blob.filename, index: idx)
                let dst = dirURL.appendingPathComponent(targetName)
                if (try? blob.data.write(to: dst, options: .atomic)) != nil {
                    saved += 1
                }
            }
        }

        if saved == 0, let link = item.downloadURL {
            let session = URLSession(configuration: .ephemeral)
            if let (data, resp) = try? await session.data(from: link),
               data.count > 256 {
                let mime = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
                let isPDFMagic = data.starts(with: Data("%PDF".utf8))
                if isPDFMagic || mime.contains("application/pdf") {
                    let dst = dirURL.appendingPathComponent(buildCleanInvoiceFilename(item: item, fallback: "invoice.pdf", index: 0))
                    if (try? data.write(to: dst, options: .atomic)) != nil {
                        saved += 1
                    }
                }
            }
        }

        return saved
    }

    private func monthInvoiceDirectoryPath(for date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM"
        return (config.resolvedInvoiceDirectoryPath as NSString).appendingPathComponent(fmt.string(from: date))
    }

    private func buildCleanInvoiceFilename(item: ActionMailInvoiceItem, fallback: String, index: Int) -> String {
        let safeMerchant = item.merchant
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let amtPrefix = item.amountText.map { "\($0)_" } ?? ""
        let suffix = index > 0 ? "_\(index + 1)" : ""
        let base = "\(amtPrefix)\(safeMerchant.isEmpty ? "电子发票" : safeMerchant)_\(item.uid)\(suffix).pdf"
        return base.isEmpty ? fallback : base
    }

    private func openURLWithFallback(primary: URL?, fallback: URL?) {
        if let primary {
            NSWorkspace.shared.open(primary)
        } else if let fallback {
            NSWorkspace.shared.open(fallback)
        }
    }

    private func reloadVaultStatus() {
        let secrets = MeonActionMailVault.load()
        hasStoredAppPassword = !secrets.appPassword.isEmpty
        hasStoredAIKey = !secrets.aiAPIKey.isEmpty
    }

    private func reschedulePolling() {
        pollTimer?.invalidate()
        pollTimer = nil
        guard isConfigured, !isPreviewSession else { return }
        let interval = TimeInterval(config.pollIntervalSeconds)
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.performSync(manual: false)
            }
        }
    }

    private func reclassifyFromCache() {
        guard !isPreviewSession else { return }
        guard !cachedMessages.isEmpty || snapshot.lastSyncedAt != nil else { return }
        snapshot = MeonActionMailClassifier.classify(
            messages: cachedMessages,
            config: config,
            aiOverrides: aiOverrides,
            now: Date()
        )
    }

    private func loadDiskCache() {
        guard let data = try? Data(contentsOf: Self.cacheFileURL),
              let cache = try? JSONDecoder().decode(ActionMailDiskCache.self, from: data) else {
            return
        }
        cachedMessages = cache.messages
        aiOverrides = cache.aiOverrides
        surfacedEphemeralUIDs = Set(cache.surfacedEphemeralUIDs)
        autoArchivedNoiseUIDs = Set(cache.autoArchivedNoiseUIDs)
        snapshot = MeonActionMailClassifier.classify(
            messages: cachedMessages,
            config: config,
            aiOverrides: aiOverrides,
            now: Date()
        )
        snapshot.lastSyncedAt = cache.lastSyncedAt
    }

    private func saveDiskCache() {
        let cache = ActionMailDiskCache(
            messages: cachedMessages,
            aiOverrides: aiOverrides,
            surfacedEphemeralUIDs: Array(surfacedEphemeralUIDs.suffix(300)),
            autoArchivedNoiseUIDs: Array(autoArchivedNoiseUIDs.suffix(500)),
            lastSyncedAt: snapshot.lastSyncedAt
        )
        guard let data = try? JSONEncoder().encode(cache) else { return }
        let dir = Self.cacheFileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: Self.cacheFileURL, options: .atomic)
    }

    private func showTransientNotice(_ message: String) {
        lastNotice = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if self?.lastNotice == message {
                self?.lastNotice = nil
            }
        }
    }
}
