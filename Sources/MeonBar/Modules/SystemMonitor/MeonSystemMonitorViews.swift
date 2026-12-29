import MeonBarModulesCore
import SwiftUI

@inline(__always)
private func safeMetricInt(_ value: Double, clamp range: ClosedRange<Double> = -999.0...999_999.0) -> Int {
    guard value.isFinite else { return 0 }
    return Int(min(max(value, range.lowerBound), range.upperBound).rounded())
}

struct MeonSystemMonitorChip: View {
    @ObservedObject var store: MeonSystemMonitorStore
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let isHovered: Bool
    var isPopupOpen: Bool = false
    var orbAnimated: Bool = true
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let s = store.snapshot
        let visual = s.telemetryOrbVisual
        let sessionCount = s.sessionProcs.count
        let alertColor: Color? = {
            switch visual.tier {
            case .hot: return MeonAccent.coral
            case .warm: return MeonAccent.amber
            case .cool, .moderate: return nil
            }
        }()
        let dotColor: Color? = alertColor ?? (sessionCount > 0 ? MeonAccent.cyan : nil)

        MeonDockIconTile(
            dockScale: dockScale,
            isHovered: isHovered,
            isPopupOpen: isPopupOpen,
            indicatorColor: dotColor,
            action: onTap
        ) { artSize, cornerRadius in
            let tileShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let fillLevel = max(0.10, min(0.95, visual.cpuFraction))

            ZStack {
                tileShape
                    .fill(Color(red: 0.075, green: 0.063, blue: 0.098))

                MeonTaskProgressBackgroundView(
                    profile: .forSystemMonitor(visual: visual),
                    effect: layoutStore.config.dockIconEffect,
                    progressFraction: fillLevel,
                    verticalFill: true,
                    animated: orbAnimated
                )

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

                Group {
                    if let tempText = visual.temperatureText {
                        VStack(spacing: -1.0 * dockScale) {
                            Text(tempText)
                                .font(.system(size: artSize * 0.31, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.96))
                                .shadow(color: Color.black.opacity(0.80), radius: 1.4, x: 0, y: 0.5)

                            Text(visual.cpuPercentText)
                                .font(.system(size: artSize * 0.225, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.70))
                                .shadow(color: Color.black.opacity(0.80), radius: 1.2, x: 0, y: 0.5)
                        }
                    } else {
                        Text(visual.cpuPercentText)
                            .font(.system(size: artSize * 0.33, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.96))
                            .shadow(color: Color.black.opacity(0.80), radius: 1.4, x: 0, y: 0.5)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .frame(width: artSize * 0.84)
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
        .accessibilityLabel("系统监控")
        .accessibilityValue(
            visual.temperatureText.map { "\($0), CPU \(visual.cpuPercentText)" } ?? "CPU \(visual.cpuPercentText)"
        )
    }
}

struct MeonSystemMonitorPopoverView: View {
    @ObservedObject var store: MeonSystemMonitorStore
    let usesLiquidGlass: Bool
    let arrow: StackPopupArrowModel
    let onPanelSizeChange: (CGSize) -> Void

    @State private var tab: MonitorTab
    @State private var pendingForceQuit: SysProcessItem?
    @State private var pendingSessionKill: SysSessionProcItem?
    @AppStorage("meonbar.sysmon.visualStyle") private var visualStyleRaw: String = MeonSysMonVisualStyle.ring.rawValue
    @AppStorage("meonbar.sysmon.activeLens") private var activeLensRaw: String = MeonSysMonLens.memory.rawValue

    init(
        store: MeonSystemMonitorStore,
        usesLiquidGlass: Bool,
        arrow: StackPopupArrowModel,
        initialTab: MonitorTab = .system,
        onPanelSizeChange: @escaping (CGSize) -> Void
    ) {
        self.store = store
        self.usesLiquidGlass = usesLiquidGlass
        self.arrow = arrow
        self._tab = State(initialValue: initialTab)
        self.onPanelSizeChange = onPanelSizeChange
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.meonPopoverDismiss) private var dismissPopover

    private var surfaceTokens: MeonSurfaceTokens {
        MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
    }

    enum MonitorTab: String, CaseIterable {
        case system = "占 CPU"
        case memory = "占内存"
        case sessions = "AI 后台"
    }

    private var visualStyleBinding: Binding<MeonSysMonVisualStyle> {
        Binding(
            get: { MeonSysMonVisualStyle(rawValue: visualStyleRaw) ?? .ring },
            set: { visualStyleRaw = $0.rawValue }
        )
    }

    private var activeLensBinding: Binding<MeonSysMonLens> {
        Binding(
            get: { MeonSysMonLens(rawValue: activeLensRaw) ?? .memory },
            set: { activeLensRaw = $0.rawValue }
        )
    }

    var body: some View {
        let s = store.snapshot
        MeonPopoverShell(
            title: "系统监控",
            subtitle: headerSubtitle(s),
            width: MeonPopoverWidth.wide,
            maxHeight: 748,
            defaultBodyHeight: 580,
            usesLiquidGlass: usesLiquidGlass,
            auroraPreset: s.hasThermalOrMemoryAlert ? .warningAmber : .brandBlue,
            arrow: arrow,
            onPanelSizeChange: onPanelSizeChange,
            onRefresh: { store.refreshNow() },
            refreshHelp: "刷新",
            onOpenSettings: {
                dismissPopover?()
                NotificationCenter.default.post(
                    name: Notification.Name("local.meon.meonbar.openSettingsRequested"),
                    object: SettingsTab.advanced.rawValue
                )
            },
            settingsHelp: "底栏布局",
            headerAccessory: {
                AnyView(
                    MeonSegmentedPillPicker(
                        options: MeonSysMonVisualStyle.allCases.map { ($0, $0.title) },
                        selection: visualStyleBinding,
                        compact: true
                    )
                )
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if let notice = store.lastNotice {
                    Text(notice)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // 1. MetalForge Hero LED Matrix Card (Ring / Tiles / Columns)
                MeonMetalForgeMonitorStageCard(
                    snapshot: s,
                    visualStyle: visualStyleBinding,
                    activeLens: activeLensBinding
                )

                // 2. Plain-Chinese Hardware Vital Strip (Temperature/Fan, Network, Power/Battery, Load/Uptime)
                hardwareVitalsGrid(s)

                // 3. Process & AI Background Session Ranking
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        MeonSegmentedPillPicker(
                            options: MonitorTab.allCases.map { item in
                                let label = item == .sessions && !s.sessionProcs.isEmpty
                                    ? "\(item.rawValue) (\(s.sessionProcs.count))"
                                    : item.rawValue
                                return (item, label)
                            },
                            selection: $tab,
                            compact: false
                        )
                        Spacer()
                    }

                    MeonCollapsibleSection(
                        isExpanded: pendingForceQuit != nil || pendingSessionKill != nil,
                        alwaysMounted: false
                    ) {
                        if let target = pendingForceQuit {
                            confirmForceQuitCard(target)
                        } else if let sessionTarget = pendingSessionKill {
                            confirmSessionKillCard(sessionTarget)
                        }
                    }

                    MeonSurfaceGroup(radius: 12) {
                        processRankingContent(s)
                            .padding(10)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: store.lastNotice)
            .onAppear { store.refreshNow() }
            .onChange(of: tab) { _, _ in
                pendingForceQuit = nil
                pendingSessionKill = nil
            }
            .onChange(of: store.snapshot) { _, nextSnap in
                if let target = pendingForceQuit {
                    let liveAppPIDs = Set((nextSnap.topCpu + nextSnap.topMem).flatMap(\.pids))
                    if target.pids.allSatisfy({ !liveAppPIDs.contains($0) }) {
                        pendingForceQuit = nil
                    }
                }
                if let sessionTarget = pendingSessionKill {
                    let liveSessionPIDs = Set(nextSnap.sessionProcs.flatMap(\.pids))
                    if sessionTarget.pids.allSatisfy({ !liveSessionPIDs.contains($0) }) {
                        pendingSessionKill = nil
                    }
                }
            }
        }
    }

    private func headerSubtitle(_ s: SysMonitorSnapshot) -> String? {
        var parts: [String] = []
        if !s.chipName.isEmpty {
            parts.append(s.chipName)
        }
        if s.uptimeSeconds > 60 {
            parts.append("运行 \(MeonSystemMonitorParser.formatUptime(s.uptimeSeconds))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: - Plain-Chinese Hardware Vital Strip (2×2 Surface Group)

    private func hardwareVitalsGrid(_ s: SysMonitorSnapshot) -> some View {
        let thermal = thermalSummary(s)
        let network = networkSummary(s)
        let power = powerAndBatterySummary(s)
        let runtime = loadAndSwapSummary(s)

        return MeonSurfaceGroup(radius: 12) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    vitalCell(
                        symbol: "thermometer.medium",
                        title: "温度与风扇",
                        primary: thermal.primary,
                        secondary: thermal.secondary,
                        badge: thermal.badge,
                        badgeTint: thermal.tint
                    )
                    vitalVerticalHairline
                    vitalCell(
                        symbol: "arrow.up.arrow.down",
                        title: "实时网速",
                        primary: network.primary,
                        secondary: network.secondary,
                        badge: nil,
                        badgeTint: nil
                    )
                }

                MeonHairlineDivider(horizontalInset: 10)

                HStack(spacing: 0) {
                    vitalCell(
                        symbol: s.batteryPresent ? "bolt.batteryblock" : "bolt.fill",
                        title: s.batteryPresent ? "功耗与电池" : "整机供电",
                        primary: power.primary,
                        secondary: power.secondary,
                        badge: power.badge,
                        badgeTint: power.tint
                    )
                    vitalVerticalHairline
                    vitalCell(
                        symbol: "gauge.with.dots.needle.33percent",
                        title: "负载与交换",
                        primary: runtime.primary,
                        secondary: runtime.secondary,
                        badge: runtime.badge,
                        badgeTint: runtime.tint
                    )
                }
            }
        }
    }

    private var vitalVerticalHairline: some View {
        Rectangle()
            .fill(surfaceTokens.hairlineDivider)
            .frame(width: 0.5)
            .padding(.vertical, 8)
    }

    private func vitalCell(
        symbol: String,
        title: String,
        primary: String,
        secondary: String,
        badge: String?,
        badgeTint: Color?
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(surfaceTokens.inkTertiary)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                Spacer(minLength: 4)
                if let badge {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(badgeTint ?? surfaceTokens.inkSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background((badgeTint ?? surfaceTokens.inkTertiary).opacity(0.13), in: Capsule())
                }
            }

            Text(primary)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(surfaceTokens.inkPrimary)
                .lineLimit(1)

            Text(secondary)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(surfaceTokens.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func thermalSummary(_ s: SysMonitorSnapshot) -> (primary: String, secondary: String, badge: String, tint: Color) {
        let cpuT = s.cpuTempC.flatMap { ($0.isFinite && $0 > 0) ? safeMetricInt($0, clamp: 0...200) : nil }
        let gpuT = s.gpuTempC.flatMap { ($0.isFinite && $0 > 0) ? safeMetricInt($0, clamp: 0...200) : nil }
        let peak = max(cpuT ?? 0, gpuT ?? 0)

        let primary: String = {
            if let c = cpuT, let g = gpuT { return "CPU \(c)°C · GPU \(g)°C" }
            if let c = cpuT { return "处理器 \(c)°C" }
            if let g = gpuT { return "图形核心 \(g)°C" }
            return "温度传感器正常"
        }()

        let maxFan = s.fanRPMs.max() ?? 0
        let secondary: String = {
            if s.fanRPMs.isEmpty { return "被动静音散热" }
            if maxFan <= 50 { return "风扇静音停转" }
            return "风扇 \(maxFan) 转/分"
        }()

        if peak >= 85 {
            return (primary, secondary, "偏烫", MeonAccent.adaptiveCoral(colorScheme))
        } else if peak >= 70 {
            return (primary, secondary, "温热", MeonAccent.adaptiveAmber(colorScheme))
        }
        return (primary, secondary, "凉爽", MeonAccent.adaptiveEmerald(colorScheme))
    }

    private func networkSummary(_ s: SysMonitorSnapshot) -> (primary: String, secondary: String) {
        let down = MeonSystemMonitorParser.formatRate(s.netRxBytesPerSec)
        let up = MeonSystemMonitorParser.formatRate(s.netTxBytesPerSec)
        let active = (s.netRxBytesPerSec + s.netTxBytesPerSec) >= 10_240
        return (
            primary: "↓ \(down) · ↑ \(up)",
            secondary: active ? "物理网卡实时吞吐" : "网络当前空闲"
        )
    }

    private func powerAndBatterySummary(_ s: SysMonitorSnapshot) -> (primary: String, secondary: String, badge: String?, tint: Color?) {
        let wattsStr = s.systemWatts.flatMap { ($0.isFinite && $0 > 0) ? String(format: "%.1f W", $0) : nil }
        if !s.batteryPresent {
            return (
                primary: wattsStr.map { "整机功耗 \($0)" } ?? "外接交流电源",
                secondary: "桌面电源直供",
                badge: nil,
                tint: nil
            )
        }
        let primary = wattsStr.map { "整机 \($0) · 电量 \(s.batteryPercent)%" } ?? "电量 \(s.batteryPercent)%"
        let cyclePart = s.batteryCycleCount > 0 ? " · 循环 \(s.batteryCycleCount) 次" : ""
        let secondary = "电池健康 \(s.batteryHealthPercent)%\(cyclePart)"
        let lowBattery = s.batteryPercent <= 20 && s.chargeState == "battery"
        return (
            primary: primary,
            secondary: secondary,
            badge: chargeLabel(s.chargeState),
            tint: lowBattery ? MeonAccent.adaptiveCoral(colorScheme) : surfaceTokens.inkSecondary
        )
    }

    private func loadAndSwapSummary(_ s: SysMonitorSnapshot) -> (primary: String, secondary: String, badge: String, tint: Color) {
        let load1 = s.loadAverage.first ?? 0
        let primary = load1 > 0
            ? String(format: "平均负载 %.2f", load1)
            : "运行 \(MeonSystemMonitorParser.formatUptime(s.uptimeSeconds))"
        let swapStr = s.swapUsedBytes >= 16 * 1_048_576
            ? "虚拟交换 \(MeonSystemMonitorParser.formatBytes(s.swapUsedBytes))"
            : "虚拟交换 0 MB"
        let cores = max(1, s.cpuCores > 0 ? s.cpuCores : 10)
        let highSwapOrLoad = s.swapUsedBytes >= 4 * 1_073_741_824 || load1 > Double(cores) * 1.15
        return (
            primary: primary,
            secondary: swapStr,
            badge: highSwapOrLoad ? "繁忙" : "流畅",
            tint: highSwapOrLoad ? MeonAccent.adaptiveAmber(colorScheme) : MeonAccent.adaptiveEmerald(colorScheme)
        )
    }

    // MARK: - Process & AI Background Lists

    @ViewBuilder
    private func processRankingContent(_ s: SysMonitorSnapshot) -> some View {
        switch tab {
        case .system, .memory:
            let procs = tab == .system ? s.topCpu : s.topMem
            if procs.isEmpty {
                Text("采样中…")
                    .font(.system(size: 12))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(procs.prefix(5).enumerated()), id: \.element.id) { index, proc in
                        if index > 0 { MeonHairlineDivider(horizontalInset: 0) }
                        processRow(proc, highlightMemory: tab == .memory)
                    }
                }
            }
        case .sessions:
            if s.sessionProcs.isEmpty {
                Text("当前无 AI 后台进程")
                    .font(.system(size: 12))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(s.sessionProcs.enumerated()), id: \.element.id) { index, proc in
                        if index > 0 { MeonHairlineDivider(horizontalInset: 0) }
                        sessionProcRow(proc)
                    }
                }
            }
        }
    }

    private func processRow(_ proc: SysProcessItem, highlightMemory: Bool) -> some View {
        let memStr = MeonSystemMonitorParser.formatBytes(proc.memBytes)
        let cpuStr = String(format: "%.1f%%", proc.cpuPercent)
        let detailText = highlightMemory
            ? "内存 \(memStr) · CPU \(cpuStr)"
            : (proc.gpuPercent >= 0.5
                ? "CPU \(cpuStr) · GPU \(String(format: "%.1f%%", proc.gpuPercent)) · 内存 \(memStr)"
                : "CPU \(cpuStr) · 内存 \(memStr)")

        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(proc.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                        .lineLimit(1)
                    if !proc.canKill {
                        Text("系统")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(surfaceTokens.statusPill, in: Capsule())
                    }
                }
                Text(detailText)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(surfaceTokens.inkSecondary)
            }
            Spacer()
            if proc.canKill && !proc.pids.isEmpty {
                Button("强退") {
                    withAnimation(MeonMotion.expandSpring) {
                        pendingSessionKill = nil
                        pendingForceQuit = proc
                    }
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.adaptiveCoral(colorScheme)))
            }
        }
        .padding(.vertical, 2)
    }

    private func sessionProcRow(_ proc: SysSessionProcItem) -> some View {
        let fallbackTitle = proc.conversationId.isEmpty ? "后台进程" : "会话 \(proc.conversationId.prefix(8))"
        let primaryTitle = proc.conversationTitle.isEmpty ? fallbackTitle : proc.conversationTitle
        let procTag = proc.pids.count > 1 ? "\(proc.label) (\(proc.pids.count))" : proc.label
        let safeCPU = proc.cpuPercent.isFinite ? proc.cpuPercent : 0
        let subtitleLine = "\(procTag) · CPU \(String(format: "%.1f", safeCPU))% · 内存 \(MeonSystemMonitorParser.formatBytes(proc.memBytes))"

        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(primaryTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                        .lineLimit(1)
                    if !proc.canKill {
                        Text("系统")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(surfaceTokens.statusPill, in: Capsule())
                    }
                }
                Text(subtitleLine)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(surfaceTokens.inkSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if proc.canKill && !proc.pids.isEmpty {
                Button("关闭") {
                    withAnimation(MeonMotion.expandSpring) {
                        pendingForceQuit = nil
                        pendingSessionKill = proc
                    }
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.adaptiveCoral(colorScheme)))
            }
        }
        .padding(.vertical, 2)
    }

    private func confirmForceQuitCard(_ proc: SysProcessItem) -> some View {
        let isRisky = proc.name.localizedCaseInsensitiveContains("UURemote") || proc.name.localizedCaseInsensitiveContains("Antigravity")
        return MeonInsetCard(padding: 12, accentBorder: MeonAccent.adaptiveCoral(colorScheme).opacity(0.55)) {
            VStack(alignment: .leading, spacing: 8) {
                Text("强制退出「\(proc.name)」？")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))
                if isRisky {
                    Text("可能中断当前远控连接或活跃会话")
                        .font(.system(size: 11))
                        .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))
                }
                MeonGlassGroup(spacing: 8, usesLiquidGlass: usesLiquidGlass) {
                    HStack {
                        Spacer()
                        Button("取消") {
                            withAnimation(MeonMotion.expandSpring) { pendingForceQuit = nil }
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                        Button("强退") {
                            store.forceQuit(item: proc)
                            withAnimation(MeonMotion.expandSpring) { pendingForceQuit = nil }
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.adaptiveCoral(colorScheme)))
                    }
                }
            }
        }
    }

    private func confirmSessionKillCard(_ proc: SysSessionProcItem) -> some View {
        MeonInsetCard(padding: 12, accentBorder: MeonAccent.adaptiveCoral(colorScheme).opacity(0.55)) {
            VStack(alignment: .leading, spacing: 8) {
                Text("关闭后台进程「\(proc.label)」？")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))
                if !proc.command.isEmpty {
                    Text(proc.command)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                        .lineLimit(2)
                }
                MeonGlassGroup(spacing: 8, usesLiquidGlass: usesLiquidGlass) {
                    HStack {
                        Spacer()
                        Button("取消") {
                            withAnimation(MeonMotion.expandSpring) { pendingSessionKill = nil }
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                        Button("确认关闭") {
                            store.killSessionProc(proc)
                            withAnimation(MeonMotion.expandSpring) { pendingSessionKill = nil }
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.adaptiveCoral(colorScheme)))
                    }
                }
            }
        }
    }

    private func chargeLabel(_ raw: String) -> String {
        switch raw {
        case "charging": return "充电中"
        case "full": return "已充满"
        case "obc-hold": return "优化充电"
        case "plugged-idle": return "已插电"
        default: return "电池供电"
        }
    }
}
