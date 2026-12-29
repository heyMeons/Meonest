import MeonBarModulesCore
import SwiftUI

@inline(__always)
private func safePercentInt(_ value: Double) -> Int {
    guard value.isFinite else { return 0 }
    return Int(max(0.0, min(100.0, value)).rounded())
}

struct MeonAIQuotaChip: View {
    @ObservedObject var store: MeonAIQuotaStore
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let isHovered: Bool
    var isPopupOpen: Bool = false
    var orbAnimated: Bool = true
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let snap = store.primarySnapshot
        let visual = MeonQuotaTileVisual.from(snapshot: snap, fallbackProvider: store.primaryProvider)

        let alertDot: Color? = {
            switch visual.tier {
            case .critical: return MeonAccent.coral
            case .warning: return MeonAccent.amber
            case .healthy, .tokenOnly, .idle: return nil
            }
        }()

        MeonDockIconTile(
            dockScale: dockScale,
            isHovered: isHovered,
            isPopupOpen: isPopupOpen,
            indicatorColor: alertDot,
            action: onTap
        ) { artSize, cornerRadius in
            let tileShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

            ZStack {
                tileShape
                    .fill(Color(red: 0.075, green: 0.063, blue: 0.098))

                MeonTaskProgressBackgroundView(
                    profile: .forQuota(visual: visual),
                    effect: layoutStore.config.dockIconEffect,
                    progressFraction: visual.fillFraction,
                    verticalFill: true,
                    animated: orbAnimated
                )

                // Subtle central depth vignette so numerals stay sharp without dulling the shader
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.black.opacity(0.28),
                                Color.black.opacity(0.08),
                                Color.clear,
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: artSize * 0.45
                        )
                    )
                    .frame(width: artSize, height: artSize)

                VStack(spacing: -0.5 * dockScale) {
                    Text(visual.primaryText)
                        .font(.system(size: artSize * 0.33, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.96))
                        .shadow(color: Color.black.opacity(0.80), radius: 1.4, x: 0, y: 0.5)

                    Text(visual.secondaryText)
                        .font(.system(size: artSize * 0.22, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.68))
                        .shadow(color: Color.black.opacity(0.80), radius: 1.2, x: 0, y: 0.5)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .frame(width: artSize * 0.86)
            }
            .frame(width: artSize, height: artSize)
            .clipShape(tileShape)
            .overlay(
                tileShape.strokeBorder(
                    Color.white.opacity(colorScheme == .dark ? 0.14 : 0.18),
                    lineWidth: 0.6
                )
            )
        }
        .accessibilityLabel("AI 用量")
        .accessibilityValue("\(visual.provider.displayName) \(visual.primaryText) \(visual.secondaryText)")
    }
}

struct MeonAIQuotaPopoverView: View {
    @ObservedObject var store: MeonAIQuotaStore
    let usesLiquidGlass: Bool
    let arrow: StackPopupArrowModel
    let onPanelSizeChange: (CGSize) -> Void

    @State private var showResetConfirm = false
    @State private var expandedIDs: Set<String> = []
    @State private var collapsedPrimaryID: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonPopoverDismiss) private var dismissPopover

    private var surfaceTokens: MeonSurfaceTokens {
        MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
    }

    private func isRowExpanded(_ snap: AIProviderQuotaSnapshot, isPrimary: Bool) -> Bool {
        if isPrimary {
            return collapsedPrimaryID != snap.id
        }
        return expandedIDs.contains(snap.id)
    }

    private func toggleRow(_ snap: AIProviderQuotaSnapshot, isPrimary: Bool) {
        let applyToggle = {
            if isPrimary {
                collapsedPrimaryID = (collapsedPrimaryID == snap.id) ? nil : snap.id
            } else if expandedIDs.contains(snap.id) {
                expandedIDs.remove(snap.id)
            } else {
                expandedIDs.insert(snap.id)
            }
        }
        if reduceMotion {
            applyToggle()
        } else {
            withAnimation(MeonMotion.expandSpring) {
                applyToggle()
            }
        }
    }

    var body: some View {
        let visible = store.visibleSnapshots
        let primarySnap = visible.first

        MeonPopoverShell(
            title: "AI 用量",
            subtitle: visible.isEmpty ? nil : "\(visible.count) 个工具",
            width: MeonPopoverWidth.standard,
            maxHeight: 700,
            usesLiquidGlass: usesLiquidGlass,
            auroraPreset: .brandBlue,
            arrow: arrow,
            onPanelSizeChange: onPanelSizeChange,
            onRefresh: { store.refresh(forceRemote: true) },
            isRefreshing: store.isRefreshing,
            refreshHelp: "刷新",
            onOpenSettings: {
                dismissPopover?()
                NotificationCenter.default.post(
                    name: Notification.Name("local.meon.meonbar.openSettingsRequested"),
                    object: SettingsTab.aiProviders.rawValue
                )
            },
            settingsHelp: "AI 工具设置"
        ) {
            VStack(alignment: .leading, spacing: 13) {
                summaryStrip

                MeonHairlineDivider(horizontalInset: 0)

                if let notice = store.noticeMessage {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(surfaceTokens.inkSecondary)
                            .frame(width: 5, height: 5)
                        Text(notice)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                    }
                }

                if visible.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("暂无已启用的 AI 工具")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(surfaceTokens.inkPrimary)
                        Text("在设置 › AI 工具中开启本地已安装的工具即可汇总用量")
                            .font(.system(size: 11))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(visible.enumerated()), id: \.element.id) { index, snap in
                            if index > 0 {
                                MeonHairlineDivider(horizontalInset: 0)
                            }
                            let isPrimary = snap.id == primarySnap?.id
                            let expanded = isRowExpanded(snap, isPrimary: isPrimary)
                            accordionProviderRow(snap, isPrimary: isPrimary, expanded: expanded)
                        }
                    }
                }

                MeonHairlineDivider(horizontalInset: 0)

                MeonTokenHeatmapCard(buckets: store.aggregateDailyHistory)

                if visible.contains(where: { $0.provider == .codex }) {
                    MeonHairlineDivider(horizontalInset: 0)
                    resetActionCard
                }
            }
        }
        .onAppear {
            store.refresh(forceRemote: false)
        }
    }

    private var summaryStrip: some View {
        let safeCost = store.aggregateEstimatedCostUSD.isFinite ? store.aggregateEstimatedCostUSD : 0
        return HStack(spacing: 16) {
            statTile(
                title: "今日 Tokens",
                value: MeonAIQuotaParser.formatTokens(store.aggregateTodayTokens)
            )
            statTile(
                title: "30 天 Tokens",
                value: MeonAIQuotaParser.formatTokens(store.aggregateThirtyDayTokens)
            )
            statTile(
                title: "估算成本",
                value: String(format: "$%.2f", safeCost)
            )
        }
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(surfaceTokens.inkSecondary)
            Text(value)
                .font(.system(size: 17, weight: .bold).monospacedDigit())
                .foregroundStyle(surfaceTokens.inkPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func accordionProviderRow(_ snap: AIProviderQuotaSnapshot, isPrimary: Bool, expanded: Bool) -> some View {
        let isConfiguredPrimary = snap.provider == store.primaryProvider

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    toggleRow(snap, isPrimary: isPrimary)
                } label: {
                    HStack(spacing: 9) {
                        MeonProviderBrandIcon(provider: snap.provider, size: 22, muted: !snap.isAvailable)

                        HStack(spacing: 6) {
                            Text(snap.provider.displayName)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(surfaceTokens.inkPrimary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            if let plan = snap.planName {
                                Text(plan)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(
                                        colorScheme == .dark
                                            ? surfaceTokens.inkSecondary
                                            : Color(red: 0.31, green: 0.29, blue: 0.78)
                                    )
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        colorScheme == .dark
                                            ? surfaceTokens.statusPill
                                            : Color(red: 0.35, green: 0.34, blue: 0.84).opacity(0.10),
                                        in: Capsule()
                                    )
                                    .fixedSize()
                            }

                            if isPrimary {
                                Text("主显")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(
                                        colorScheme == .dark
                                            ? surfaceTokens.inkSecondary
                                            : Color(red: 0.00, green: 0.42, blue: 0.88)
                                    )
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        colorScheme == .dark
                                            ? surfaceTokens.statusPill
                                            : Color(red: 0.00, green: 0.48, blue: 1.00).opacity(0.11),
                                        in: Capsule()
                                    )
                                    .fixedSize()
                            }
                        }

                        if let acc = snap.accountLabel, !acc.isEmpty {
                            Text(acc)
                                .font(.system(size: 11))
                                .foregroundStyle(expanded ? surfaceTokens.inkSecondary : surfaceTokens.inkTertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer(minLength: 6)

                        if !expanded {
                            collapsedQuotaSummary(for: snap)
                                .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .trailing)))
                        }
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if expanded && !isConfiguredPrimary {
                    Button("设为主显") {
                        store.primaryProvider = snap.provider
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .trailing)))
                }

                Button {
                    toggleRow(snap, isPrimary: isPrimary)
                } label: {
                    MeonDisclosureChevron(
                        isExpanded: expanded,
                        size: 10.5,
                        color: surfaceTokens.inkTertiary
                    )
                }
                .buttonStyle(.plain)
            }

            MeonCollapsibleSection(
                isExpanded: expanded,
                topSpacing: 8,
                bottomSpacing: 2,
                alwaysMounted: true
            ) {
                VStack(alignment: .leading, spacing: 9) {
                    quotaBodySection(for: snap)

                    if snap.isSecondaryAccount && snap.usageSummary == .empty {
                        Text("本地工作区 Token 用量已合并计入主账号")
                            .font(.system(size: 10.5))
                            .foregroundStyle(surfaceTokens.inkTertiary)
                    } else {
                        HStack(spacing: 14) {
                            HStack(spacing: 5) {
                                Text("今日用量")
                                    .foregroundStyle(surfaceTokens.inkTertiary)
                                Text("\(MeonAIQuotaParser.formatTokens(snap.usageSummary.todayTokens)) tok")
                                    .fontWeight(.medium)
                                    .foregroundStyle(surfaceTokens.inkSecondary)
                            }
                            Spacer(minLength: 8)
                            HStack(spacing: 5) {
                                Text("近 30 天")
                                    .foregroundStyle(surfaceTokens.inkTertiary)
                                Text("\(MeonAIQuotaParser.formatTokens(snap.usageSummary.thirtyDayTokens)) tok")
                                    .fontWeight(.medium)
                                    .foregroundStyle(surfaceTokens.inkSecondary)
                            }
                        }
                        .font(.system(size: 10.5).monospacedDigit())
                    }
                }
            }
        }
        .padding(.vertical, 1)
    }

    @ViewBuilder
    private func collapsedQuotaSummary(for snap: AIProviderQuotaSnapshot) -> some View {
        let fiveH = snap.primaryFiveHour
        let modelGroups = snap.quotaModelGroups
        let weeklyWin = snap.primaryWeekly
        let fiveHourWin = snap.primaryQuotaWindows.first(where: { $0.windowKind == "5h" })

        if modelGroups.count > 1 {
            HStack(spacing: 5) {
                ForEach(Array(modelGroups.prefix(2).enumerated()), id: \.element.id) { gIdx, grp in
                    if gIdx > 0 {
                        Text("·")
                            .font(.system(size: 11))
                            .foregroundStyle(surfaceTokens.inkTertiary)
                    }
                    let bWin = grp.bottleneckWindow
                    Text(grp.title ?? "额度")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(surfaceTokens.inkTertiary)
                    if let bWin {
                        Text("\(safePercentInt(bWin.remainingPercent))%")
                            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(collapsedPercentTextColor(for: bWin.alertLevel))
                    }
                }
            }
            .fixedSize()
        } else if let weeklyWin, let fiveHourWin {
            HStack(spacing: 5) {
                Text("周限")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(surfaceTokens.inkTertiary)
                Text("\(safePercentInt(weeklyWin.remainingPercent))%")
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(collapsedPercentTextColor(for: weeklyWin.alertLevel))
                Text("·")
                    .font(.system(size: 11))
                    .foregroundStyle(surfaceTokens.inkTertiary)
                Text("5h")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(surfaceTokens.inkTertiary)
                Text("\(safePercentInt(fiveHourWin.remainingPercent))%")
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(collapsedPercentTextColor(for: fiveHourWin.alertLevel))
            }
            .fixedSize()
        } else if let singleWin = weeklyWin ?? fiveHourWin ?? fiveH {
            Text("\(safePercentInt(singleWin.remainingPercent))%")
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(collapsedPercentTextColor(for: singleWin.alertLevel))
                .fixedSize()
        } else {
            Text(snap.usageSummary.todayTokens > 0
                 ? "今日 \(MeonAIQuotaParser.formatTokens(snap.usageSummary.todayTokens)) tok"
                 : snap.statusText)
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(surfaceTokens.inkSecondary)
                .lineLimit(1)
        }
    }

    private var resetActionCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("重置额度")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(surfaceTokens.inkPrimary)
                Spacer()
                Button("复制 /limit-reset") {
                    if reduceMotion {
                        showResetConfirm.toggle()
                    } else {
                        withAnimation(MeonMotion.expandSpring) {
                            showResetConfirm.toggle()
                        }
                    }
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
            }

            MeonCollapsibleSection(
                isExpanded: showResetConfirm,
                topSpacing: 8,
                alwaysMounted: true
            ) {
                HStack(spacing: 8) {
                    Text("仅复制指令，需在终端手动确认")
                        .font(.system(size: 10.5))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                    Spacer()
                    Button("确认") {
                        store.copyResetCommand()
                        if reduceMotion {
                            showResetConfirm = false
                        } else {
                            withAnimation(MeonMotion.expandSpring) {
                                showResetConfirm = false
                            }
                        }
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass))
                    Button("取消") {
                        if reduceMotion {
                            showResetConfirm = false
                        } else {
                            withAnimation(MeonMotion.expandSpring) {
                                showResetConfirm = false
                            }
                        }
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                }
            }
        }
    }

    @ViewBuilder
    private func quotaBodySection(for snap: AIProviderQuotaSnapshot) -> some View {
        let groups = snap.quotaModelGroups
        if groups.isEmpty {
            VStack(spacing: 9) {
                unreportedQuotaSlotRow(label: "5h")
                unreportedQuotaSlotRow(label: "周限")
            }
        } else if groups.count == 1, let single = groups.first {
            quotaGroupRows(group: single, snapID: snap.id, showGroupHeader: false)
        } else {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { idx, group in
                    if idx > 0 {
                        Rectangle()
                            .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05))
                            .frame(height: 0.5)
                    }
                    quotaGroupRows(group: group, snapID: snap.id, showGroupHeader: true)
                }
            }
        }
    }

    @ViewBuilder
    private func quotaGroupRows(group: AIQuotaModelGroup, snapID: String, showGroupHeader: Bool) -> some View {
        let slots = orderedGroupSlots(for: group, snapID: snapID, compactLabels: showGroupHeader)
        VStack(alignment: .leading, spacing: 6) {
            if showGroupHeader, let title = group.title, !title.isEmpty {
                HStack(spacing: 6) {
                    Circle()
                        .fill(groupIndicatorColor(for: group))
                        .frame(width: 6.5, height: 6.5)
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(group.isUntouched ? surfaceTokens.inkSecondary : surfaceTokens.inkPrimary)
                    Spacer()
                }
            }

            VStack(spacing: 7) {
                ForEach(slots) { slot in
                    if let win = slot.window {
                        quotaWindowRow(win, displayLabel: slot.displayLabel, isUntouchedGroup: showGroupHeader && group.isUntouched)
                    } else {
                        unreportedQuotaSlotRow(label: slot.displayLabel)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func quotaWindowRow(_ win: AIQuotaWindow, displayLabel: String, isUntouchedGroup: Bool) -> some View {
        let safePct = win.remainingPercent.isFinite ? win.remainingPercent : 0
        let remaining = max(0, min(1, safePct / 100.0))
        let pace = win.weeklyPace()
        let countdownText: String? = {
            guard win.resetAt != nil else { return nil }
            let formatted = MeonAIQuotaParser.formatResetCountdown(resetAt: win.resetAt)
            return formatted == "—" ? nil : formatted
        }()

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(displayLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                Spacer()
                if let countdownText {
                    Text(countdownText)
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(surfaceTokens.inkTertiary)
                }
                Text("\(safePercentInt(win.remainingPercent))%")
                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                    .foregroundStyle(quotaPercentTextColor(for: win.alertLevel))
            }

            GeometryReader { geo in
                let barFill = quotaBarColor(for: win.alertLevel, mutedUntouched: isUntouchedGroup)
                let trackFill = colorScheme == .dark
                    ? Color.white.opacity(0.11)
                    : (isUntouchedGroup ? Color.black.opacity(0.08) : barFill.opacity(0.16))

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(trackFill)
                        .frame(height: 5)

                    Capsule(style: .continuous)
                        .fill(barFill)
                        .frame(width: max(4, geo.size.width * remaining), height: 5)

                    if let pace {
                        let rawX = geo.size.width * pace.tickPositionFraction
                        let clampedX = max(2, min(max(2, geo.size.width - 2), rawX))
                        ZStack {
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(colorScheme == .dark ? Color.black.opacity(0.72) : Color.white.opacity(0.94))
                                .frame(width: 3.6, height: 11)
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .fill(colorScheme == .dark ? Color.white.opacity(0.96) : Color(red: 0.14, green: 0.18, blue: 0.26))
                                .frame(width: 1.8, height: 9.5)
                        }
                        .offset(x: clampedX - 1.8)
                        .help("\(pace.dayProgressText) · 匀速参考应剩 \(pace.expectedRemainingPercent)%")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .frame(height: pace != nil ? 11 : 5)

            if let pace {
                VStack(spacing: 3) {
                    HStack(spacing: 8) {
                        Text(pace.dayProgressText)
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(surfaceTokens.inkSecondary)
                        Spacer(minLength: 8)
                        Text(pace.balanceText)
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(paceBalanceColor(for: pace))
                    }

                    if let budgetText = pace.budgetText {
                        HStack(spacing: 8) {
                            Text(budgetText)
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(surfaceTokens.inkTertiary)
                            Spacer(minLength: 8)
                            if let projText = pace.projectionText {
                                Text(projText)
                                    .font(.system(size: 10.5, weight: pace.willLastUntilReset ? .regular : .medium).monospacedDigit())
                                    .foregroundStyle(paceProjectionColor(for: pace))
                            }
                        }
                    }
                }
                .padding(.top, 1)
            }
        }
    }

    private func unreportedQuotaSlotRow(label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                Spacer()
                Text("暂未上报")
                    .font(.system(size: 10.5))
                    .foregroundStyle(surfaceTokens.inkTertiary)
            }

            Capsule(style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08))
                .frame(height: 5)
        }
    }

    private func groupIndicatorColor(for group: AIQuotaModelGroup) -> Color {
        if group.isUntouched {
            return surfaceTokens.inkTertiary.opacity(0.55)
        }
        let alert = group.bottleneckWindow?.alertLevel ?? .normal
        switch alert {
        case .critical:
            return MeonAccent.adaptiveCoral(colorScheme)
        case .warning:
            return MeonAccent.adaptiveAmber(colorScheme)
        case .normal:
            return colorScheme == .dark
                ? MeonAccent.cyan
                : Color(red: 0.06, green: 0.48, blue: 0.96)
        }
    }

    private func paceBalanceColor(for pace: AIWeeklyPaceSummary) -> Color {
        switch pace.status {
        case .surplus:
            return MeonAccent.adaptiveEmerald(colorScheme)
        case .deficit:
            return pace.deltaFraction <= -0.15
                ? MeonAccent.adaptiveCoral(colorScheme)
                : MeonAccent.adaptiveAmber(colorScheme)
        case .steady, .early:
            return surfaceTokens.inkSecondary
        }
    }

    private func paceProjectionColor(for pace: AIWeeklyPaceSummary) -> Color {
        if pace.remainingPercent <= 0.1 {
            return MeonAccent.adaptiveCoral(colorScheme)
        }
        return pace.willLastUntilReset
            ? surfaceTokens.inkTertiary
            : MeonAccent.adaptiveAmber(colorScheme)
    }

    private func quotaBarColor(for level: QuotaAlertLevel, mutedUntouched: Bool = false) -> Color {
        if mutedUntouched {
            return colorScheme == .dark
                ? Color.white.opacity(0.54)
                : Color(red: 0.24, green: 0.36, blue: 0.52).opacity(0.82)
        }
        if colorScheme == .dark {
            return level == .critical ? MeonAccent.adaptiveCoral(.dark) : Color.white.opacity(0.88)
        }
        switch level {
        case .normal: return Color(red: 0.16, green: 0.74, blue: 0.35)
        case .warning: return Color(red: 0.95, green: 0.55, blue: 0.02)
        case .critical: return Color(red: 0.92, green: 0.20, blue: 0.18)
        }
    }

    private func quotaPercentTextColor(for level: QuotaAlertLevel) -> Color {
        switch level {
        case .normal:
            return surfaceTokens.inkPrimary
        case .warning:
            return colorScheme == .dark ? surfaceTokens.inkPrimary : Color(red: 0.86, green: 0.46, blue: 0.00)
        case .critical:
            return colorScheme == .dark ? MeonAccent.adaptiveCoral(.dark) : Color(red: 0.88, green: 0.18, blue: 0.16)
        }
    }

    private func collapsedPercentTextColor(for level: QuotaAlertLevel) -> Color {
        if colorScheme == .dark {
            return level == .critical ? MeonAccent.adaptiveCoral(.dark) : surfaceTokens.inkPrimary
        }
        switch level {
        case .normal: return Color(red: 0.12, green: 0.62, blue: 0.28)
        case .warning: return Color(red: 0.86, green: 0.46, blue: 0.00)
        case .critical: return Color(red: 0.88, green: 0.18, blue: 0.16)
        }
    }

    private struct CanonicalQuotaSlot: Identifiable {
        let id: String
        let displayLabel: String
        let window: AIQuotaWindow?
    }

    /// Orders slots within a model group with `5h` above `周限` so the 2-line weekly pace summary
    /// sits cleanly at the bottom of the group right beneath the `周限` bar.
    private func orderedGroupSlots(
        for group: AIQuotaModelGroup,
        snapID: String,
        compactLabels: Bool
    ) -> [CanonicalQuotaSlot] {
        let fiveH = group.fiveHourWindow
        let weekly = group.weeklyWindow
        if fiveH != nil || weekly != nil {
            let fiveLabel = compactLabels ? "5h" : (fiveH?.label ?? "5h")
            let weekLabel = compactLabels ? "周限" : (weekly?.label ?? "周限")
            return [
                CanonicalQuotaSlot(id: "\(group.id)-5h", displayLabel: fiveLabel, window: fiveH),
                CanonicalQuotaSlot(id: "\(group.id)-weekly", displayLabel: weekLabel, window: weekly),
            ]
        }
        if !group.windows.isEmpty {
            return group.windows.prefix(2).map {
                CanonicalQuotaSlot(id: "\(group.id)-\($0.id)", displayLabel: $0.label, window: $0)
            }
        }
        return [
            CanonicalQuotaSlot(id: "\(snapID)-5h", displayLabel: "5h", window: nil),
            CanonicalQuotaSlot(id: "\(snapID)-weekly", displayLabel: "周限", window: nil),
        ]
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
}

// MARK: - QuotaView 14×7 Daily Token Activity Heatmap

struct MeonTokenHeatmapCard: View {
    let buckets: [AIDailyTokenBucket]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var surfaceTokens: MeonSurfaceTokens {
        MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
    }

    private static let heatmapWindowDays = 14 * 7

    private var windowedBuckets: [AIDailyTokenBucket] {
        if buckets.count >= Self.heatmapWindowDays {
            return Array(buckets.suffix(Self.heatmapWindowDays))
        }
        let padCount = max(0, Self.heatmapWindowDays - buckets.count)
        let pad = (0..<padCount).map { idx in
            AIDailyTokenBucket(dayKey: "pad-\(idx)", tokens: 0)
        }
        return pad + buckets
    }

    private var gridWeeks: [[AIDailyTokenBucket]] {
        let source = windowedBuckets
        return stride(from: 0, to: source.count, by: 7).map { idx in
            Array(source[idx..<min(idx + 7, source.count)])
        }
    }

    private var maxDailyTokens: Int64 {
        max(1, windowedBuckets.map(\.tokens).max() ?? 1)
    }

    private var activeDaysCount: Int {
        windowedBuckets.filter { $0.tokens > 0 }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Token 活动")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                Spacer()
                Text("活跃 \(activeDaysCount) 天")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(
                        (colorScheme == .light && activeDaysCount > 0)
                            ? Color(red: 0.12, green: 0.62, blue: 0.28)
                            : surfaceTokens.inkTertiary
                    )
            }

            HStack(spacing: 4.5) {
                ForEach(Array(gridWeeks.enumerated()), id: \.offset) { _, week in
                    VStack(spacing: 4) {
                        ForEach(week) { bucket in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(cellColor(tokens: bucket.tokens))
                                .frame(maxWidth: .infinity)
                                .frame(height: 12.5)
                        }
                    }
                }
            }
        }
    }

    private func cellColor(tokens: Int64) -> Color {
        if colorScheme == .dark {
            guard tokens > 0 else { return Color.white.opacity(0.08) }
            let ratio = min(1.0, Double(tokens) / Double(maxDailyTokens))
            if ratio < 0.25 { return Color.white.opacity(0.28) }
            if ratio < 0.50 { return Color.white.opacity(0.50) }
            if ratio < 0.78 { return Color.white.opacity(0.72) }
            return Color.white.opacity(0.94)
        } else {
            guard tokens > 0 else { return Color.black.opacity(0.055) }
            let ratio = min(1.0, Double(tokens) / Double(maxDailyTokens))
            if ratio < 0.25 { return Color(red: 0.74, green: 0.93, blue: 0.80) }
            if ratio < 0.50 { return Color(red: 0.48, green: 0.86, blue: 0.61) }
            if ratio < 0.78 { return Color(red: 0.20, green: 0.78, blue: 0.38) }
            return Color(red: 0.10, green: 0.62, blue: 0.27)
        }
    }
}
