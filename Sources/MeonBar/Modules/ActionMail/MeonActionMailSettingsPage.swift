import AppKit
import MeonBarModulesCore
import SwiftUI

struct MeonActionMailSettingsPage: View {
    @ObservedObject var store: MeonActionMailStore

    @State private var emailDraft: String = ""
    @State private var appPasswordDraft: String = ""
    @State private var showAppPassword: Bool = false

    @State private var aiBaseURLDraft: String = ""
    @State private var aiModelDraft: String = ""
    @State private var aiKeyDraft: String = ""
    @State private var showAIKey: Bool = false

    @State private var invoiceDirDraft: String = ""

    @State private var expandedHistoryCategories: Set<ActionMailHistoricalCategory> = []
    @State private var pendingTrashConfirmation: Bool = false

    private static let pollChoices: [Int] = [30, 45, 60, 120, 300]
    private static let lookbackChoices: [Int] = [7, 14, 30, 60]

    var body: some View {
        VStack(alignment: .leading, spacing: MeonSettingsMetrics.sectionSpacing) {
            if let err = store.lastError {
                Text(err)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(nsColor: .systemRed))
                    .padding(.horizontal, MeonSettingsMetrics.cardInset)
            } else if let notice = store.lastNotice {
                Text(notice)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, MeonSettingsMetrics.cardInset)
            }

            // 1. Account & Encrypted Vault
            MeonSettingsSection(title: "Gmail 账号") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "连接状态",
                        subtitle: store.isConfigured
                            ? store.config.accountEmail
                            : "使用 16 位 Google 应用专用密码连接",
                        symbol: store.isConfigured ? "checkmark.seal.fill" : "envelope.badge.shield.half.filled",
                        iconColor: Color(nsColor: store.isConfigured ? .systemGreen : .systemBlue)
                    ) {
                        HStack(spacing: 8) {
                            Button("获取应用密码 ↗") {
                                if let url = URL(string: "https://myaccount.google.com/apppasswords") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            if store.isConfigured {
                                Button("断开") {
                                    store.disconnectAccount()
                                }
                            }
                        }
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "Gmail 邮箱地址",
                        symbol: "at",
                        iconColor: Color(nsColor: .systemIndigo)
                    ) {
                        TextField("you@gmail.com", text: $emailDraft)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                            .onAppear {
                                if emailDraft.isEmpty {
                                    emailDraft = store.config.accountEmail
                                }
                            }
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "应用专用密码",
                        subtitle: store.hasStoredAppPassword ? "已保存（输入新密码可覆盖）" : "粘贴时自动去除空格",
                        symbol: "key.fill",
                        iconColor: Color(nsColor: .systemMint)
                    ) {
                        HStack(spacing: 6) {
                            MeonASCIIPasswordField(
                                placeholder: store.hasStoredAppPassword ? "••••••••••••••••" : "xxxx xxxx xxxx xxxx",
                                text: $appPasswordDraft,
                                isRevealed: showAppPassword,
                                isEnabled: true,
                                onSubmit: saveAccountCredentials
                            )
                            .frame(width: 146, height: 22)

                            Button {
                                showAppPassword.toggle()
                            } label: {
                                Image(systemName: showAppPassword ? "eye.slash" : "eye")
                            }
                            .buttonStyle(.borderless)

                            Button(store.isConfigured ? "保存" : "连接") {
                                saveAccountCredentials()
                            }
                            .fixedSize()
                            .disabled(
                                emailDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    || (!store.hasStoredAppPassword && MeonActionMailConfig.sanitizeAppPassword(appPasswordDraft).count < 8)
                            )
                        }
                    }
                }
            }

            // 2. Full Historical Inbox Audit & Batch Cleanup
            MeonSettingsSection(title: "历史邮件清理") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "扫描历史邮件",
                        subtitle: historicalHeaderSubtitle,
                        symbol: "sparkles.rectangle.stack.fill",
                        iconColor: Color(nsColor: .systemOrange)
                    ) {
                        HStack(spacing: 8) {
                            Picker("", selection: $store.historyScanIncludeAllMail) {
                                Text("全邮箱").tag(true)
                                Text("仅收件箱").tag(false)
                            }
                            .labelsHidden()
                            .frame(width: 96)
                            .disabled(store.isAuditingHistory || store.isExecutingHistoryCleanup)

                            if store.isAuditingHistory {
                                Button("停止") {
                                    store.cancelHistoricalScan()
                                }
                            } else {
                                Button(store.historicalReport == nil ? "开始扫描" : "重新扫描") {
                                    pendingTrashConfirmation = false
                                    store.startFullHistoricalInboxScan()
                                }
                                .disabled(!store.isConfigured || store.isExecutingHistoryCleanup)
                            }
                        }
                    }

                    if let prog = store.historyScanProgress, store.isAuditingHistory {
                        MeonSettingsDivider()
                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(
                                value: prog.total > 0 ? Double(prog.scanned) : 0,
                                total: prog.total > 0 ? Double(prog.total) : 1
                            )
                            .progressViewStyle(.linear)
                            Text(prog.total > 0 ? "正在扫描并分类：\(prog.scanned) / \(prog.total) 封…" : "正在读取收件箱列表…")
                                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, MeonSettingsMetrics.cardInset)
                        .padding(.vertical, 10)
                    }

                    if let status = store.historyCleanupStatusText {
                        MeonSettingsDivider()
                        HStack(spacing: 8) {
                            if store.isExecutingHistoryCleanup {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color(nsColor: .systemGreen))
                            }
                            Text(status)
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .padding(.horizontal, MeonSettingsMetrics.cardInset)
                        .padding(.vertical, 10)
                    }

                    if let report = store.historicalReport {
                        historicalAuditResultView(report)
                    }
                }
            }

            // 3. Automation & Invoice Vault
            MeonSettingsSection(title: "自动处理与发票") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "自动复制验证码",
                        symbol: "doc.on.clipboard.fill",
                        iconColor: Color(nsColor: .systemGreen)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { store.config.autoCopyVerificationCodes },
                            set: { val in store.updateConfig { $0.autoCopyVerificationCodes = val } }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "收到验证码时自动弹出",
                        subtitle: "不抢占当前窗口输入焦点",
                        symbol: "sparkles.tv",
                        iconColor: Color(nsColor: .systemBlue)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { store.config.autoPopupOnEphemeralMail },
                            set: { val in store.updateConfig { $0.autoPopupOnEphemeralMail = val } }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "自动归档条款更新、退款通知与问卷",
                        symbol: "speaker.slash.circle.fill",
                        iconColor: Color(nsColor: .systemPurple)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { store.config.autoArchiveRoutineNoise },
                            set: { val in store.updateConfig { $0.autoArchiveRoutineNoise = val } }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "发票保存目录",
                        subtitle: "按月份子文件夹自动归档",
                        symbol: "folder.fill.badge.plus",
                        iconColor: Color(nsColor: .systemTeal)
                    ) {
                        HStack(spacing: 6) {
                            TextField("~/Downloads/Invoices", text: $invoiceDirDraft)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 175)
                                .onAppear {
                                    if invoiceDirDraft.isEmpty {
                                        invoiceDirDraft = store.config.invoiceSaveDirectory
                                    }
                                }
                                .onSubmit {
                                    let path = invoiceDirDraft
                                    store.updateConfig { $0.invoiceSaveDirectory = path }
                                }

                            Button("打开") {
                                let path = store.config.resolvedInvoiceDirectoryPath
                                try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
                                NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
                            }
                        }
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "同步频率与范围",
                        symbol: "clock.arrow.2.circlepath",
                        iconColor: Color(nsColor: .systemOrange)
                    ) {
                        HStack(spacing: 8) {
                            Picker("", selection: Binding(
                                get: { store.config.pollIntervalSeconds },
                                set: { val in store.updateConfig { $0.pollIntervalSeconds = val } }
                            )) {
                                ForEach(Self.pollChoices, id: \.self) { sec in
                                    Text("每 \(sec) 秒").tag(sec)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 96)

                            Picker("", selection: Binding(
                                get: { store.config.lookbackDays },
                                set: { val in store.updateConfig { $0.lookbackDays = val } }
                            )) {
                                ForEach(Self.lookbackChoices, id: \.self) { days in
                                    Text("近 \(days) 天").tag(days)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 88)
                        }
                    }
                }
            }

            // 4. OpenAI-Compatible AI Endpoint (AIHubMix / DeepSeek / OpenRouter / OpenAI)
            MeonSettingsSection(title: "AI 摘要与回复草稿") {
                MeonSettingsCard {
                    MeonSettingsSymbolRow(
                        title: "启用邮件摘要与回复草稿",
                        subtitle: "支持 OpenAI 兼容接口；验证码与发票均在本地处理",
                        symbol: "wand.and.stars",
                        iconColor: Color(nsColor: .systemCyan)
                    ) {
                        Toggle("", isOn: Binding(
                            get: { store.config.enableAIEnrichment },
                            set: { val in store.updateConfig { $0.enableAIEnrichment = val } }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "接口地址",
                        symbol: "network",
                        iconColor: Color(nsColor: .systemBlue)
                    ) {
                        TextField(MeonActionMailConfig.defaultAIBaseURL, text: $aiBaseURLDraft)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                            .onAppear {
                                if aiBaseURLDraft.isEmpty {
                                    aiBaseURLDraft = store.config.aiBaseURL
                                }
                            }
                            .onSubmit(commitAIEndpointFields)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "模型名称",
                        symbol: "cpu",
                        iconColor: Color(nsColor: .systemIndigo)
                    ) {
                        TextField(MeonActionMailConfig.defaultAIModel, text: $aiModelDraft)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                            .onAppear {
                                if aiModelDraft.isEmpty {
                                    aiModelDraft = store.config.aiModel
                                }
                            }
                            .onSubmit(commitAIEndpointFields)
                    }

                    MeonSettingsDivider()

                    MeonSettingsSymbolRow(
                        title: "API Key",
                        subtitle: aiKeySubtitle,
                        symbol: "lock.rectangle.on.rectangle",
                        iconColor: Color(nsColor: store.aiTestSucceeded ? .systemGreen : .systemBlue)
                    ) {
                        HStack(spacing: 6) {
                            MeonASCIIPasswordField(
                                placeholder: store.hasStoredAIKey ? "••••••••••••••••" : "sk-...",
                                text: $aiKeyDraft,
                                isRevealed: showAIKey,
                                isEnabled: true,
                                onSubmit: commitAIEndpointFields
                            )
                            .frame(width: 132, height: 22)

                            Button {
                                showAIKey.toggle()
                            } label: {
                                Image(systemName: showAIKey ? "eye.slash" : "eye")
                            }
                            .buttonStyle(.borderless)

                            Button("保存") {
                                commitAIEndpointFields()
                            }
                            .fixedSize()

                            Button(store.isTestingAIEndpoint ? "测试中…" : "测试") {
                                store.testAIEndpoint(
                                    baseURL: aiBaseURLDraft,
                                    model: aiModelDraft,
                                    apiKeyDraft: aiKeyDraft
                                )
                                aiKeyDraft = ""
                            }
                            .fixedSize()
                            .disabled(store.isTestingAIEndpoint || (!store.hasStoredAIKey && aiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))

                            if store.hasStoredAIKey {
                                Button("清除") {
                                    store.clearAIKey()
                                }
                                .fixedSize()
                            }
                        }
                    }
                }
            }

            // 5. Local Mute & Whitelist Rules
            if !store.config.mutedSenders.isEmpty {
                MeonSettingsSection(title: "已静默发件人") {
                    MeonSettingsCard {
                        ForEach(Array(store.config.mutedSenders.enumerated()), id: \.element) { idx, sender in
                            if idx > 0 { MeonSettingsDivider() }
                            MeonSettingsSymbolRow(
                                title: sender,
                                symbol: "speaker.slash",
                                iconColor: Color(nsColor: .systemGray)
                            ) {
                                Button("移除") {
                                    store.unmuteSender(email: sender)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var historicalHeaderSubtitle: String {
        if !store.isConfigured {
            return "连接 Gmail 后可扫描并批量清理历史通知与推广"
        }
        if let report = store.historicalReport {
            return "已扫描 \(report.totalScanned) 封 · 保护 \(report.protectedCount) 封重要邮件"
        }
        return "自动保留发票、行程与真人往来，筛选历史订阅与过期验证码"
    }

    private var aiKeySubtitle: String {
        if let status = store.aiTestStatusText {
            return status
        }
        return store.hasStoredAIKey ? "已保存" : "未配置时使用本地摘要"
    }

    // MARK: - Historical Cleanup Interactive Breakdown

    @ViewBuilder
    private func historicalAuditResultView(_ report: ActionMailHistoricalAuditReport) -> some View {
        if report.buckets.isEmpty {
            MeonSettingsDivider()
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(Color(nsColor: .systemGreen))
                Text("收件箱非常干净，未发现可清理的历史无价值邮件（共保护 \(report.protectedCount) 封正常邮件）。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, MeonSettingsMetrics.cardInset)
            .padding(.vertical, 12)
        } else {
            ForEach(report.buckets) { bucket in
                MeonSettingsDivider()
                historicalBucketSection(bucket)
            }

            let selectedCount = store.selectedHistoricalCleanupUIDs.count
            MeonSettingsDivider()
            VStack(alignment: .leading, spacing: 10) {
                if store.selectedHistoricalCategories.contains(.marketingAndSubscriptions) {
                    Toggle("清理时同步退订支持一键退订的营销邮件", isOn: $store.alsoUnsubscribeDuringHistoryCleanup)
                        .font(.system(size: 11.5))
                        .controlSize(.small)
                }

                if pendingTrashConfirmation {
                    HStack(spacing: 8) {
                        Image(systemName: "trash.circle.fill")
                            .foregroundStyle(Color(nsColor: .systemOrange))
                        Text("确认将选中的 \(selectedCount) 封邮件移入 Gmail 废纸篓？（30 天内可随时在 Gmail 恢复）")
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        Spacer()
                        Button("取消") {
                            pendingTrashConfirmation = false
                        }
                        Button("确认移入废纸篓") {
                            pendingTrashConfirmation = false
                            store.executeSelectedHistoricalCleanup(moveToTrash: true)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(nsColor: .systemRed))
                    }
                } else {
                    HStack(spacing: 10) {
                        Text("已勾选 \(selectedCount) 封历史邮件")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)

                        Spacer()

                        Button("归档选中项（移出收件箱）") {
                            store.executeSelectedHistoricalCleanup(moveToTrash: false)
                        }
                        .disabled(selectedCount == 0 || store.isExecutingHistoryCleanup)

                        Button("移入废纸篓（删除）") {
                            pendingTrashConfirmation = true
                        }
                        .disabled(selectedCount == 0 || store.isExecutingHistoryCleanup)
                    }
                }
            }
            .padding(.horizontal, MeonSettingsMetrics.cardInset)
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private func historicalBucketSection(_ bucket: ActionMailHistoricalBucket) -> some View {
        let isCatSelected = store.selectedHistoricalCategories.contains(bucket.category)
        let isExpanded = expandedHistoryCategories.contains(bucket.category)
        let activeCountInBucket = bucket.senderGroups
            .filter { store.isHistoricalGroupSelected(bucket.category, $0) }
            .reduce(0) { $0 + $1.uids.count }

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Toggle("", isOn: Binding(
                    get: { isCatSelected && activeCountInBucket > 0 },
                    set: { on in
                        pendingTrashConfirmation = false
                        if on {
                            store.selectedHistoricalCategories.insert(bucket.category)
                            for g in bucket.senderGroups {
                                store.excludedHistoricalGroupIDs.remove(store.bucketGroupKey(bucket.category, g))
                            }
                        } else {
                            store.selectedHistoricalCategories.remove(bucket.category)
                        }
                    }
                ))
                .labelsHidden()

                Image(systemName: bucket.category.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .systemBlue))
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(bucket.category.title)（\(activeCountInBucket) / \(bucket.totalMessages) 封 · \(bucket.senderGroups.count) 组）")
                        .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    Text(bucket.category.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(isExpanded ? "收起明细" : "展开明细") {
                    if isExpanded {
                        expandedHistoryCategories.remove(bucket.category)
                    } else {
                        expandedHistoryCategories.insert(bucket.category)
                    }
                }
                .controlSize(.small)
            }
            .padding(.horizontal, MeonSettingsMetrics.cardInset)
            .padding(.vertical, 10)

            if isExpanded {
                VStack(spacing: 6) {
                    ForEach(bucket.senderGroups.prefix(40)) { grp in
                        HStack(spacing: 8) {
                            Toggle("", isOn: Binding(
                                get: { store.isHistoricalGroupSelected(bucket.category, grp) },
                                set: { val in
                                    pendingTrashConfirmation = false
                                    store.toggleHistoricalGroup(bucket.category, grp, selected: val)
                                }
                            ))
                            .labelsHidden()
                            .controlSize(.small)

                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(grp.senderName) · \(grp.uids.count) 封")
                                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                    .lineLimit(1)
                                Text(grp.latestSubject.isEmpty ? grp.senderEmail : "\(grp.senderEmail) · \(grp.latestSubject)")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 6)

                            if bucket.category == .marketingAndSubscriptions {
                                Button("永久保留") {
                                    store.whitelistSender(email: grp.senderEmail)
                                }
                                .buttonStyle(.borderless)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, MeonSettingsMetrics.cardInset + 18)
                        .padding(.vertical, 2)
                    }
                }
                .padding(.bottom, 10)
            }
        }
    }

    private func saveAccountCredentials() {
        let email = emailDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { return }
        let pwd: String? = appPasswordDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : appPasswordDraft
        store.saveCredentialsAndConnect(email: email, appPassword: pwd, aiAPIKey: nil)
        appPasswordDraft = ""
    }

    private func commitAIEndpointFields() {
        let base = aiBaseURLDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? MeonActionMailConfig.defaultAIBaseURL
            : aiBaseURLDraft
        let model = aiModelDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? MeonActionMailConfig.defaultAIModel
            : aiModelDraft
        let key: String? = aiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : aiKeyDraft
        store.saveAIEndpointSettings(baseURL: base, model: model, apiKeyDraft: key)
        aiKeyDraft = ""
    }
}
