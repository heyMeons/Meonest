import AppKit
import MeonBarModulesCore
import SwiftUI

// MARK: - Right-Wing Dock Icon Tile

struct MeonActionMailChip: View {
    @ObservedObject var store: MeonActionMailStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let isHovered: Bool
    var isPopupOpen: Bool = false
    var dockIconEffect: MeonTaskProgressEffect = .stateSmoke
    var orbAnimated: Bool = true
    let onTap: () -> Void

    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    private static let ephemeralSmokeProfile = MeonSmokeVisualProfile(
        cacheID: "action-mail-ephemeral",
        deep: SIMD4<Float>(0.05, 0.24, 0.54, 1),
        mid: SIMD4<Float>(0.12, 0.48, 0.92, 1),
        highlight: SIMD4<Float>(0.42, 0.82, 1.00, 1),
        weights: SIMD4<Float>(0.25, 0.75, 0.20, 0),
        velocity: SIMD2<Float>(-6.0, 0),
        rate: 0.90,
        turbulence: 0.34,
        energy: 0.84,
        diffusion: 0.76,
        failure: 0,
        isCompleted: false,
        preferredFPS: 14
    )

    var body: some View {
        let snap = store.snapshot
        let actionCount = store.isConfigured ? snap.dockActionBadgeCount : 0
        let hasEphemeral = store.isConfigured && snap.hasFreshVerificationOrMagicLink
        let hasCritical = store.isConfigured && snap.hasCriticalDecision

        let dotColor: Color? = {
            if store.lastError != nil { return MeonAccent.coral }
            if hasEphemeral { return MeonAccent.emerald }
            if hasCritical { return MeonAccent.amber }
            if actionCount > 0 { return MeonAccent.blue }
            return nil
        }()

        let badgeText: String? = actionCount > 0 ? (actionCount > 99 ? "99+" : "\(actionCount)") : nil

        MeonDockIconTile(
            dockScale: dockScale,
            isHovered: isHovered,
            isPopupOpen: isPopupOpen,
            indicatorColor: dotColor,
            badgeText: badgeText,
            action: onTap
        ) { artSize, cornerRadius in
            let tileShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let isCobaltPlate = hasEphemeral || hasCritical

            let plateColors: [Color] = isCobaltPlate
                ? [Color(red: 0.18, green: 0.36, blue: 0.94), Color(red: 0.10, green: 0.20, blue: 0.70)]
                : [Color(white: 0.99), Color(white: 0.89)]

            let glyphSize = artSize * 0.70
            let cobalt = Color(nsColor: MenuGlassIconView.blue)
            let backTint: Color = isCobaltPlate ? Color.white.opacity(0.95) : cobalt
            let darkGlass: Color = isCobaltPlate ? Color.white.opacity(0.55) : Color(nsColor: MenuGlassIconView.darkGlassBlue)

            ZStack {
                tileShape
                    .fill(LinearGradient(colors: plateColors, startPoint: .top, endPoint: .bottom))

                if hasEphemeral {
                    MeonTaskProgressBackgroundView(
                        profile: Self.ephemeralSmokeProfile,
                        effect: dockIconEffect,
                        progressFraction: 0.95,
                        verticalFill: false,
                        animated: orbAnimated && !isSnapshotRender
                    )
                }

                MenuGlassIconView(
                    glyph: .actionMail,
                    size: glyphSize,
                    tint: backTint,
                    darkGlass: darkGlass,
                    isDark: isCobaltPlate
                )
            }
            .frame(width: artSize, height: artSize)
            .clipShape(tileShape)
            .overlay(
                tileShape.strokeBorder(
                    isCobaltPlate ? Color.white.opacity(0.24) : Color.black.opacity(0.08),
                    lineWidth: 0.55
                )
            )
        }
        .accessibilityLabel("邮件")
        .accessibilityValue(actionCount > 0 ? "\(actionCount) 项待处理" : "无待办")
    }
}

// MARK: - 4-Layer Action Mail Popover

struct MeonActionMailPopoverView: View {
    @ObservedObject var store: MeonActionMailStore
    let usesLiquidGlass: Bool
    let arrow: StackPopupArrowModel
    let onPanelSizeChange: (CGSize) -> Void

    @State private var quickEmailDraft: String = ""
    @State private var quickAppPasswordDraft: String = ""
    @State private var showQuickPassword: Bool = false

    @State private var invoicesExpanded: Bool = false
    @State private var travelExpanded: Bool = false
    @State private var subscriptionsExpanded: Bool = false
    @State private var mutedNoiseExpanded: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.meonPopoverDismiss) private var dismissPopover

    private var tokens: MeonSurfaceTokens {
        MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
    }

    var body: some View {
        let snap = store.snapshot
        let aurora: MeonAuroraPreset = {
            if store.lastError != nil || snap.hasCriticalDecision { return .warningAmber }
            if snap.hasFreshVerificationOrMagicLink { return .activeEmerald }
            return .brandBlue
        }()

        MeonPopoverShell(
            title: "邮件",
            subtitle: headerSubtitle,
            width: MeonPopoverWidth.standard,
            maxHeight: 590,
            defaultBodyHeight: store.isConfigured ? 410 : 250,
            usesLiquidGlass: usesLiquidGlass,
            auroraPreset: aurora,
            arrow: arrow,
            onPanelSizeChange: onPanelSizeChange,
            onRefresh: store.isConfigured ? { store.refreshNow() } : nil,
            isRefreshing: store.isSyncing,
            refreshHelp: "同步",
            onOpenSettings: {
                dismissPopover?()
                NotificationCenter.default.post(
                    name: Notification.Name("local.meon.meonbar.openSettingsRequested"),
                    object: SettingsTab.actionMail.rawValue
                )
            },
            settingsHelp: "邮件设置"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if let err = store.lastError {
                    MeonInsetCard(padding: 10, accentBorder: MeonAccent.adaptiveCoral(colorScheme).opacity(0.45)) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))
                            Text(err)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(tokens.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else if let notice = store.lastNotice {
                    Text(notice)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MeonAccent.adaptiveEmerald(colorScheme))
                        .padding(.horizontal, 4)
                }

                if !store.isConfigured {
                    quickConnectCard
                } else {
                    connectedContent(snap)
                }
            }
        }
    }

    private var headerSubtitle: String? {
        guard store.isConfigured else { return "未连接账号" }
        if store.isSyncing { return "同步中…" }
        let count = store.snapshot.dockActionBadgeCount
        return count > 0 ? "\(count) 项待处理" : store.config.accountEmail
    }

    // MARK: - Empty / Quick Connect Card

    private var quickConnectCard: some View {
        MeonInsetCard(padding: 14) {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("连接 Gmail 收件箱")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tokens.inkPrimary)
                    Spacer()
                    Button("获取应用密码 ↗") {
                        if let url = URL(string: "https://myaccount.google.com/apppasswords") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MeonAccent.adaptiveBlue(colorScheme))
                }

                TextField("you@gmail.com", text: $quickEmailDraft)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onAppear {
                        if quickEmailDraft.isEmpty {
                            quickEmailDraft = store.config.accountEmail
                        }
                    }

                HStack(spacing: 6) {
                    MeonASCIIPasswordField(
                        placeholder: "16 位 Google 应用专用密码（自动去空格）",
                        text: $quickAppPasswordDraft,
                        isRevealed: showQuickPassword,
                        isEnabled: true,
                        onSubmit: submitQuickConnect
                    )
                    .frame(height: 22)

                    Button {
                        showQuickPassword.toggle()
                    } label: {
                        Image(systemName: showQuickPassword ? "eye.slash" : "eye")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(tokens.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .help(showQuickPassword ? "隐藏密码" : "显示密码")
                }

                Button(action: submitQuickConnect) {
                    Text("连接收件箱")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .primary, usesLiquidGlass: usesLiquidGlass))
                .disabled(
                    quickEmailDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || MeonActionMailConfig.sanitizeAppPassword(quickAppPasswordDraft).count < 8
                )
            }
        }
    }

    private func submitQuickConnect() {
        let email = quickEmailDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let pwd = MeonActionMailConfig.sanitizeAppPassword(quickAppPasswordDraft)
        guard !email.isEmpty, pwd.count >= 8 else { return }
        store.saveCredentialsAndConnect(email: email, appPassword: pwd, aiAPIKey: nil)
        quickAppPasswordDraft = ""
    }

    // MARK: - 4-Layer Connected Feed

    @ViewBuilder
    private func connectedContent(_ snap: ActionMailSnapshot) -> some View {
        // Layer 1: Ephemeral Verification Codes, Magic Links & Self Sign-in
        let topEphemeralPrimaryID = snap.ephemeralCards.first(where: { $0.isHighPriorityPopupTrigger })?.id
        let topDecisionPrimaryID: String? = topEphemeralPrimaryID == nil ? snap.decisionCards.first?.id : nil

        if !snap.ephemeralCards.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(snap.ephemeralCards) { card in
                    ephemeralCardView(card, isPrimaryCTA: card.id == topEphemeralPrimaryID)
                }
            }
        }

        // Layer 2: Pending Decisions — single quiet SurfaceGroup ("Surfaces over Borders")
        if !snap.decisionCards.isEmpty {
            MeonSurfaceGroup {
                ForEach(Array(snap.decisionCards.enumerated()), id: \.element.id) { index, card in
                    if index > 0 {
                        MeonHairlineDivider(horizontalInset: 12)
                    }
                    decisionCardView(card, isPrimaryCTA: card.id == topDecisionPrimaryID)
                        .padding(12)
                }
            }
        } else if snap.ephemeralCards.isEmpty {
            MeonInsetCard(padding: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(MeonAccent.adaptiveEmerald(colorScheme))
                        .frame(width: 7, height: 7)
                    Text(store.isSyncing ? "正在扫描收件箱…" : "暂无待处理邮件")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(tokens.inkSecondary)
                    Spacer()
                }
            }
        }

        // Layer 3: Consolidated Drawers — single quiet SurfaceGroup
        let hasInvoices = !snap.invoices.isEmpty
        let hasTravel = !snap.travelItems.isEmpty
        let hasSubscriptions = !snap.subscriptionGroups.isEmpty
        if hasInvoices || hasTravel || hasSubscriptions {
            MeonSurfaceGroup {
                if hasInvoices {
                    invoiceDrawerRow(snap.invoices, totalRMB: snap.totalInvoiceAmountRMB)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                if hasInvoices && (hasTravel || hasSubscriptions) {
                    MeonHairlineDivider(horizontalInset: 12)
                }
                if hasTravel {
                    travelDrawerRow(snap.travelItems)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                if hasTravel && hasSubscriptions {
                    MeonHairlineDivider(horizontalInset: 12)
                }
                if hasSubscriptions {
                    subscriptionDrawerRow(
                        snap.subscriptionGroups,
                        oneClickCount: snap.oneClickUnsubscribeGroups.count,
                        totalCount: snap.totalSubscriptionMessages
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            }
        }

        // Layer 4: Auto-Muted Routine Noise Footer
        if !snap.autoMutedItems.isEmpty {
            mutedNoiseFooter(snap.autoMutedItems)
        }
    }

    // MARK: - Layer 1 Views (Ephemeral)

    @ViewBuilder
    private func ephemeralCardView(_ card: ActionMailEphemeralCard, isPrimaryCTA: Bool) -> some View {
        switch card.payload {
        case let .verificationCode(code):
            MeonInsetCard(padding: 12) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(card.serviceName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MeonAccent.adaptiveEmerald(colorScheme))
                        Text(code)
                            .font(.system(size: 20, weight: .bold, design: .monospaced))
                            .foregroundStyle(tokens.inkPrimary)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 8)
                    Button {
                        store.copyAndArchiveEphemeral(card)
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(
                        MeonGlassButtonStyle(
                            kind: isPrimaryCTA ? .compactPrimary : .compactSecondary,
                            usesLiquidGlass: usesLiquidGlass,
                            accentTint: isPrimaryCTA ? MeonAccent.adaptiveEmerald(colorScheme) : nil
                        )
                    )
                }
            }
            .background(
                MeonAccent.adaptiveEmerald(colorScheme).opacity(colorScheme == .dark ? 0.07 : 0.06),
                in: RoundedRectangle(cornerRadius: MeonRadius.md, style: .continuous)
            )

        case let .magicLink(_, buttonTitle):
            MeonInsetCard(
                padding: 12,
                accentBorder: MeonAccent.adaptiveBlue(colorScheme).opacity(0.40)
            ) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(card.serviceName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(MeonAccent.adaptiveBlue(colorScheme))
                        Text(card.subject)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(tokens.inkPrimary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Button(buttonTitle) {
                        store.openMagicLinkAndArchive(card)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: isPrimaryCTA ? .compactPrimary : .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                }
            }

        case let .routineSignIn(detail):
            MeonInsetCard(padding: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tokens.inkSecondary)
                    Text(detail)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(tokens.inkSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Button("本人操作") {
                        store.acknowledgeSignInAndArchive(card)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                }
            }
        }
    }

    // MARK: - Layer 2 Views (Decisions)

    @ViewBuilder
    private func decisionCardView(_ card: ActionMailDecisionCard, isPrimaryCTA: Bool) -> some View {
        let ctaKind: MeonGlassButtonKind = isPrimaryCTA ? .compactPrimary : .compactSecondary

        Group {
            switch card.kind {
            case let .figmaAccessOrSeat(requester, targetName, isPaidSeat, _):
                HStack(spacing: 10) {
                    decisionLeadingIcon(
                        "paintbrush.pointed.fill",
                        semanticAccent: isPaidSeat ? MeonAccent.adaptiveAmber(colorScheme) : nil
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text("Figma · \(requester)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(tokens.inkSecondary)
                                .lineLimit(1)
                            if isPaidSeat {
                                Text("付费席位")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(MeonAccent.adaptiveAmber(colorScheme))
                            }
                        }
                        Text(targetName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(tokens.inkPrimary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Button("去审批") {
                        store.executePrimaryDecision(card)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: ctaKind, usesLiquidGlass: usesLiquidGlass))
                    archiveIconButton { store.archiveDecisionCard(card) }
                }

            case let .figmaCommentDigest(fileName, latestActor, totalCount, _, _):
                HStack(spacing: 10) {
                    decisionLeadingIcon("bubble.left.and.bubble.right.fill")
                    VStack(alignment: .leading, spacing: 3) {
                        Text(fileName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(tokens.inkPrimary)
                            .lineLimit(1)
                        Text(
                            latestActor == "已开通权限"
                                ? (totalCount > 1 ? "已开通权限及 \(totalCount) 条协作动态" : "已开通设计稿访问权限")
                                : (totalCount > 1 ? "\(latestActor) 等 \(totalCount) 条设计稿评论" : "\(latestActor) 留下了评论")
                        )
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(tokens.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Button("打开设计稿") {
                        store.executePrimaryDecision(card)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: ctaKind, usesLiquidGlass: usesLiquidGlass))
                    archiveIconButton { store.archiveDecisionCard(card) }
                }

            case let .ecommerceDeadline(platform, actionTitle, _):
                HStack(spacing: 10) {
                    decisionLeadingIcon("shippingbox.and.arrow.backward.fill", semanticAccent: MeonAccent.adaptiveAmber(colorScheme))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(platform)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MeonAccent.adaptiveAmber(colorScheme))
                        Text(actionTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(tokens.inkPrimary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 6)
                    Button("去处理") {
                        store.executePrimaryDecision(card)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: ctaKind, usesLiquidGlass: usesLiquidGlass))
                    archiveIconButton { store.archiveDecisionCard(card) }
                }

            case let .accountAlert(severity, title, subtitle, _):
                let color = severity == .critical ? MeonAccent.adaptiveCoral(colorScheme) : MeonAccent.adaptiveAmber(colorScheme)
                HStack(spacing: 10) {
                    decisionLeadingIcon(
                        severity == .critical ? "exclamationmark.octagon.fill" : "bell.badge.fill",
                        semanticAccent: color
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(color)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(tokens.inkPrimary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 6)
                    Button("查看") {
                        store.executePrimaryDecision(card)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    archiveIconButton { store.archiveDecisionCard(card) }
                }

            case let .scheduleInvite(organizer, title, _):
                HStack(spacing: 10) {
                    decisionLeadingIcon("calendar.badge.clock")
                    VStack(alignment: .leading, spacing: 3) {
                        Text(organizer)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(tokens.inkSecondary)
                        Text(title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(tokens.inkPrimary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 6)
                    Button("查看邀约") {
                        store.executePrimaryDecision(card)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    archiveIconButton { store.archiveDecisionCard(card) }
                }

            case let .humanReply(senderName, _, summary, suggestedReplies, _, _, _):
                let isReplying = store.activeReplyCardID == card.id
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        decisionLeadingIcon("person.crop.circle.badge.questionmark")
                        VStack(alignment: .leading, spacing: 3) {
                            Text("要回 \(senderName) 的邮件吗？")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(tokens.inkPrimary)
                                .lineLimit(1)
                            Text(summary)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(tokens.inkSecondary)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 6)
                        HStack(spacing: 5) {
                            Button(isReplying ? "收起" : "回") {
                                withAnimation(MeonMotion.expandSpring) {
                                    store.toggleInlineReply(for: card, initialText: suggestedReplies.first ?? "")
                                }
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: ctaKind, usesLiquidGlass: usesLiquidGlass))

                            Button("不回") {
                                store.archiveDecisionCard(card)
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                        }
                    }

                    MeonCollapsibleSection(isExpanded: isReplying, topSpacing: 10, alwaysMounted: false) {
                        VStack(alignment: .leading, spacing: 8) {
                            if !suggestedReplies.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(Array(suggestedReplies.prefix(2).enumerated()), id: \.offset) { idx, draft in
                                            Button(idx == 0 ? "肯定推进" : "委婉改期") {
                                                store.replyDraftText = draft
                                            }
                                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                                        }
                                    }
                                }
                            }

                            TextField("输入回复内容（确认后才会发出）", text: $store.replyDraftText, axis: .vertical)
                                .lineLimit(2...4)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11.5))

                            HStack {
                                Button("在 Gmail 中打开 ↗") {
                                    store.openMailURL(card.gmailWebURL)
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(tokens.inkSecondary)

                                Spacer()

                                Button(store.isSendingReply ? "发送中…" : "确认发送") {
                                    store.sendConfirmedInlineReply(for: card)
                                }
                                .buttonStyle(
                                    MeonGlassButtonStyle(
                                        kind: .compactPrimary,
                                        usesLiquidGlass: usesLiquidGlass,
                                        accentTint: MeonAccent.adaptiveBlue(colorScheme)
                                    )
                                )
                                .disabled(store.isSendingReply || store.replyDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                    }
                }
            }
        }
    }

    private func decisionLeadingIcon(_ symbol: String, semanticAccent: Color? = nil) -> some View {
        let fg = semanticAccent ?? tokens.inkSecondary
        let bg = semanticAccent.map { $0.opacity(0.14) } ?? tokens.statusPill
        return Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(fg)
            .frame(width: 26, height: 26)
            .background(bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func archiveIconButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "checkmark")
        }
        .buttonStyle(MeonGlassButtonStyle(kind: .circularIcon, usesLiquidGlass: usesLiquidGlass))
        .help("已读并归档")
    }

    // MARK: - Layer 3 Views (Consolidated Drawers)

    private func invoiceDrawerRow(_ items: [ActionMailInvoiceItem], totalRMB: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(MeonMotion.expandSpring) {
                        invoicesExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(tokens.inkSecondary)
                            .frame(width: 16)
                        Text(totalRMB > 0 ? String(format: "待存电子发票 %d 张 · ¥%.2f", items.count, totalRMB) : "待存电子发票 \(items.count) 张")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(tokens.inkPrimary)
                        MeonDisclosureChevron(isExpanded: invoicesExpanded, color: tokens.inkTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 6)

                Button("全部存 PDF") {
                    store.saveAllInvoicesAndArchive()
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                .disabled(store.isBatchWorking)
            }

            MeonCollapsibleSection(isExpanded: invoicesExpanded, topSpacing: 8) {
                VStack(spacing: 6) {
                    ForEach(items) { inv in
                        HStack(spacing: 8) {
                            Text(inv.merchant)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(tokens.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if let amt = inv.amountText {
                                Text(amt)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(tokens.inkSecondary)
                            }
                            Button("存盘") {
                                store.saveInvoiceAndArchive(inv)
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                        }
                    }
                }
            }
        }
    }

    private func travelDrawerRow(_ items: [ActionMailTravelItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(MeonMotion.expandSpring) {
                    travelExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "airplane")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tokens.inkSecondary)
                        .frame(width: 16)
                    Text("行程、签证与票务凭证 (\(items.count))")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(tokens.inkPrimary)
                    Spacer()
                    MeonDisclosureChevron(isExpanded: travelExpanded, color: tokens.inkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            MeonCollapsibleSection(isExpanded: travelExpanded, topSpacing: 8) {
                VStack(spacing: 7) {
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.provider)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(tokens.inkSecondary)
                                Text(item.title)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(tokens.inkPrimary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if let code = item.referenceCode {
                                Button(code) {
                                    store.copyReferenceCode(code)
                                }
                                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                                .help("点击复制凭证单号")
                            } else {
                                Button("查看") {
                                    store.openMailURL(item.gmailWebURL)
                                }
                                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                            }
                        }
                    }
                }
            }
        }
    }

    private func subscriptionDrawerRow(
        _ groups: [ActionMailSubscriptionGroup],
        oneClickCount: Int,
        totalCount: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(MeonMotion.expandSpring) {
                        subscriptionsExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "envelope.badge")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(tokens.inkSecondary)
                            .frame(width: 16)
                        Text("订阅与营销 (\(groups.count) 家 · \(totalCount) 封)")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(tokens.inkPrimary)
                        MeonDisclosureChevron(isExpanded: subscriptionsExpanded, color: tokens.inkTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 6)

                if oneClickCount > 0 {
                    Button("一键退订 \(oneClickCount) 家") {
                        store.batchUnsubscribeAllOneClick()
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    .disabled(store.isBatchWorking)
                }
            }

            MeonCollapsibleSection(isExpanded: subscriptionsExpanded, topSpacing: 8) {
                VStack(spacing: 7) {
                    ForEach(groups.prefix(12)) { grp in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(grp.senderName) (\(grp.uids.count))")
                                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(tokens.inkPrimary)
                                    .lineLimit(1)
                                Text(grp.latestSubject)
                                    .font(.system(size: 11))
                                    .foregroundStyle(tokens.inkTertiary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Button(grp.unsubscribeMethod?.supportsSilentOneClick == true ? "退订" : (grp.unsubscribeMethod != nil ? "网页退订" : "静默")) {
                                store.unsubscribeGroup(grp)
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))

                            Button("留") {
                                store.whitelistSender(email: grp.senderEmail)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(tokens.inkTertiary)
                            .help("加入白名单，不再归为营销邮件")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Layer 4 View (Auto-Muted Routine Noise Log)

    private func mutedNoiseFooter(_ items: [ActionMailMutedItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(MeonMotion.expandSpring) {
                    mutedNoiseExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "speaker.slash.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(tokens.inkTertiary)
                    Text("已自动静默 \(items.count) 封条款 / 退款 / 收据通知")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(tokens.inkTertiary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(tokens.inkTertiary)
                        .rotationEffect(.degrees(mutedNoiseExpanded ? 90 : 0))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            MeonCollapsibleSection(isExpanded: mutedNoiseExpanded, topSpacing: 4) {
                MeonInsetCard(padding: 9) {
                    VStack(spacing: 6) {
                        ForEach(items.prefix(8)) { item in
                            HStack(spacing: 6) {
                                Text(item.reason.rawValue)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(tokens.inkTertiary)
                                Text(item.subject)
                                    .font(.system(size: 11))
                                    .foregroundStyle(tokens.inkSecondary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Button("撤回") {
                                    store.restoreMutedItemToInbox(item)
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(MeonAccent.adaptiveBlue(colorScheme))
                            }
                        }
                    }
                }
            }
        }
    }
}
