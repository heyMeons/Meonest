import AppKit
import CoreImage
import MeonBarModulesCore
import SwiftUI

// MARK: - Crisp Native QR Code Generator

private enum RCQRCodeGenerator {
    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    static func image(for text: String) -> NSImage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return nil
        }
        filter.setValue(Data(trimmed.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 7.0, y: 7.0))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
    }
}

// MARK: - Dock Tile Chip

struct MeonRemoteSuiteChip: View {
    @ObservedObject var store: MeonRemoteSuiteStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let isHovered: Bool
    var isPopupOpen: Bool = false
    var dockIconEffect: MeonTaskProgressEffect = .stateSmoke
    var orbAnimated: Bool = true
    let onTap: () -> Void

    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    private static let activeSessionSmokeProfile = MeonSmokeVisualProfile(
        cacheID: "remote-session-active",
        deep: SIMD4<Float>(0.02, 0.34, 0.22, 1),
        mid: SIMD4<Float>(0.06, 0.68, 0.42, 1),
        highlight: SIMD4<Float>(0.34, 0.94, 0.66, 1),
        weights: SIMD4<Float>(0, 0.85, 0.25, 0),
        velocity: SIMD2<Float>(-7.0, 0),
        rate: 0.95,
        turbulence: 0.38,
        energy: 0.88,
        diffusion: 0.78,
        failure: 0,
        isCompleted: false,
        preferredFPS: 14
    )

    var body: some View {
        let snap = store.rcSnapshot
        let sessions = snap.activeSessionCount
        let uuActive = store.uuSessionActive
        let level = store.suiteLevel
        let hasDisplayOverride = (snap.mainDisplay?.canRestore == true) || !snap.vdisplays.isEmpty || store.config.autoFollowUU
        let hasPrivacyOrSleepGuard = snap.privacyActive || store.config.autoSleepEnabled

        let dotColor: Color? = {
            if store.showBatterySleepWarning { return MeonAccent.coral }
            if sessions > 0 || uuActive || level == .allOn { return MeonAccent.emerald }
            if level == .partial || hasDisplayOverride { return MeonAccent.amber }
            return nil
        }()

        let badge: String? = sessions > 0 ? "\(sessions)" : (uuActive ? "UU" : nil)
        let policyFlags = [
            hasDisplayOverride || (snap.mainDisplay?.autoPhone == true),
            hasPrivacyOrSleepGuard,
            store.sleepDisabled,
        ]

        MeonDockIconTile(
            dockScale: dockScale,
            isHovered: isHovered,
            isPopupOpen: isPopupOpen,
            indicatorColor: dotColor,
            badgeText: badge,
            action: onTap
        ) { artSize, cornerRadius in
            let tileShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let isEmerald = sessions > 0 || uuActive || level == .allOn
            let isCobaltPlate = !isEmerald && (level == .partial || hasDisplayOverride)

            let plateColors: [Color] = {
                if isEmerald {
                    return [Color(red: 0.05, green: 0.32, blue: 0.22), Color(red: 0.03, green: 0.20, blue: 0.14)]
                }
                if isCobaltPlate {
                    return [Color(red: 0.19, green: 0.36, blue: 0.94), Color(red: 0.11, green: 0.21, blue: 0.72)]
                }
                return [Color(white: 0.99), Color(white: 0.89)]
            }()

            let glyphSize = artSize * 0.70
            let cobalt = Color(nsColor: MenuGlassIconView.blue)
            let isDarkPlate = isEmerald || isCobaltPlate
            let backTint: Color = isDarkPlate ? Color.white.opacity(0.95) : cobalt
            let darkGlass: Color = isDarkPlate ? Color.white.opacity(0.55) : Color(nsColor: MenuGlassIconView.darkGlassBlue)

            ZStack {
                tileShape
                    .fill(LinearGradient(colors: plateColors, startPoint: .top, endPoint: .bottom))

                if sessions > 0 {
                    MeonTaskProgressBackgroundView(
                        profile: Self.activeSessionSmokeProfile,
                        effect: dockIconEffect,
                        progressFraction: 0.96,
                        verticalFill: false,
                        animated: orbAnimated && !isSnapshotRender
                    )
                } else if level == .allOn {
                    tileShape
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.14, green: 0.80, blue: 0.48), Color(red: 0.05, green: 0.58, blue: 0.42)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }

                MenuGlassIconView(
                    glyph: .displays,
                    size: glyphSize,
                    tint: backTint,
                    darkGlass: darkGlass,
                    isDark: isDarkPlate
                )
                .offset(y: -artSize * 0.04)

                HStack(spacing: 2.5 * dockScale) {
                    ForEach(0..<3, id: \.self) { idx in
                        let lit = sessions > 0 || policyFlags[idx]
                        Capsule()
                            .fill(
                                isDarkPlate
                                    ? (lit ? Color.white.opacity(0.96) : Color.white.opacity(0.28))
                                    : (lit ? cobalt : Color.black.opacity(0.18))
                            )
                            .frame(width: 4.0 * dockScale, height: 2.2 * dockScale)
                    }
                }
                .offset(y: artSize * 0.33)
            }
            .clipShape(tileShape)
        }
        .accessibilityLabel("远控")
    }
}

// MARK: - Dual-Tab Liquid Glass Popover

struct MeonRemoteSuitePopoverView: View {
    enum RemoteTab: String, CaseIterable, Hashable {
        case connect
        case display
    }

    private enum DeviceInlineDraftMode: Equatable {
        case quickText(deviceID: String)
        case rename(deviceID: String)
    }

    @ObservedObject var store: MeonRemoteSuiteStore
    let usesLiquidGlass: Bool
    let arrow: StackPopupArrowModel
    let initialTab: RemoteTab
    let onPanelSizeChange: (CGSize) -> Void

    @State private var showsQuickSettings: Bool
    @State private var showsQRCode = false
    @State private var outboundCode = ""
    @State private var inlineDraftMode: DeviceInlineDraftMode?
    @State private var inlineDraftText = ""
    @State private var showsCustomResolutionEditor = false
    @State private var customWidthText = "3544"
    @State private var customHeightText = "2508"
    @State private var customHiDPI = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.meonPopoverDismiss) private var dismissPopover
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    init(
        store: MeonRemoteSuiteStore,
        usesLiquidGlass: Bool,
        arrow: StackPopupArrowModel,
        initialTab: RemoteTab = .connect,
        onPanelSizeChange: @escaping (CGSize) -> Void
    ) {
        self.store = store
        self.usesLiquidGlass = usesLiquidGlass
        self.arrow = arrow
        self.initialTab = initialTab
        self.onPanelSizeChange = onPanelSizeChange
        self._showsQuickSettings = State(initialValue: initialTab == .display)
    }

    private var surfaceTokens: MeonSurfaceTokens {
        MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
    }

    private var auroraPreset: MeonAuroraPreset {
        if store.showBatterySleepWarning { return .warningAmber }
        if store.activeSessionCount > 0 || store.suiteLevel == .allOn { return .activeEmerald }
        if store.suiteLevel == .partial { return .warningAmber }
        return .brandBlue
    }

    private var headerSubtitle: String {
        let snap = store.rcSnapshot
        if let host = snap.hosting {
            return "被控中 · \(host.peerName)"
        }
        if let firstView = snap.viewing.first {
            return "\(firstView.stateLabel) · \(firstView.peerName)"
        }
        let hostLabel = snap.shownName.isEmpty ? (snap.daemonOnline ? "在线待命" : "服务未启动") : snap.shownName
        let lid = store.clamshellClosed ? "合盖" : "开盖"
        let pwr = store.onACPower
            ? ((snap.daemonOnline && snap.stayAwake) ? "插电防休眠" : "已插电")
            : "电池"
        return "\(hostLabel) · \(lid) · \(pwr)"
    }

    var body: some View {
        let hasGuardianAction = store.activeCount > 0 || store.hasSuspendedSnapshot
        MeonPopoverShell(
            title: "远控",
            subtitle: headerSubtitle,
            width: MeonPopoverWidth.standard,
            maxHeight: 780,
            defaultBodyHeight: 160,
            usesLiquidGlass: usesLiquidGlass,
            auroraPreset: auroraPreset,
            arrow: arrow,
            onPanelSizeChange: onPanelSizeChange,
            onRefresh: {
                store.refreshRCSnapshot(mintCodeIfNeeded: true)
                store.refreshSystemProbe()
            },
            refreshHelp: "刷新设备与远控状态",
            onOpenSettings: {
                dismissPopover?()
                NotificationCenter.default.post(
                    name: Notification.Name("local.meon.meonbar.openSettingsRequested"),
                    object: SettingsTab.remoteControl.rawValue
                )
            },
            settingsHelp: "远控服务设置",
            footer: hasGuardianAction ? {
                AnyView(footerBar)
            } : nil
        ) {
            VStack(alignment: .leading, spacing: 13) {
                topStatusBanners
                mainRemoteContent
            }
            .animation(reduceMotion ? nil : MeonMotion.expandSpring, value: store.lastNotice)
            .animation(reduceMotion ? nil : MeonMotion.expandSpring, value: inlineDraftMode)
            .onAppear {
                if !isSnapshotRender && initialTab == .connect && showsQuickSettings {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        showsQuickSettings = false
                        showsQRCode = false
                        showsCustomResolutionEditor = false
                    }
                }
                store.setPopoverVisible(true)
            }
            .onDisappear {
                store.setPopoverVisible(false)
            }
        }
    }

    // MARK: - Top Conditional Banners

    @ViewBuilder
    private var topStatusBanners: some View {
        let snap = store.rcSnapshot

        if store.showBatterySleepWarning {
            MeonInsetCard(padding: 11, accentBorder: MeonAccent.adaptiveCoral(colorScheme).opacity(0.65)) {
                HStack(spacing: 10) {
                    Image(systemName: "battery.25percent")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("电池供电中 · 合盖防休眠仍开启")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))
                        Text("未插电合盖可能持续发热耗电")
                            .font(.system(size: 10.5))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                    }

                    Spacer(minLength: 6)

                    Button("恢复休眠") {
                        store.setLidPolicy(enabled: false)
                    }
                    .buttonStyle(
                        MeonGlassButtonStyle(
                            kind: .compactPrimary,
                            usesLiquidGlass: usesLiquidGlass,
                            accentTint: MeonAccent.adaptiveCoral(colorScheme)
                        )
                    )
                    .disabled(store.lidPolicyBusy)
                }
            }
        }

        if snap.daemonOnline && (!snap.screenRecordingGranted || !snap.accessibilityGranted) {
            MeonInsetCard(padding: 10, accentBorder: MeonAccent.adaptiveAmber(colorScheme).opacity(0.55)) {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MeonAccent.adaptiveAmber(colorScheme))

                    Text(!snap.screenRecordingGranted && !snap.accessibilityGranted ? "缺少屏幕录制与辅助功能权限" : (!snap.screenRecordingGranted ? "缺少屏幕录制权限" : "缺少辅助功能键鼠权限"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if !snap.screenRecordingGranted {
                        Button("授权录屏") {
                            store.openPermissionSettings("screen")
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    }
                    if !snap.accessibilityGranted {
                        Button("授权键鼠") {
                            store.openPermissionSettings("input")
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    }
                }
            }
        }

        if let host = snap.hosting {
            MeonInsetCard(padding: 10, accentBorder: MeonAccent.adaptiveEmerald(colorScheme).opacity(0.55)) {
                HStack(spacing: 9) {
                    MeonStatusDot(color: MeonAccent.adaptiveEmerald(colorScheme), size: 7, pulse: true)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(host.peerName) 正在控制本机")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(surfaceTokens.inkPrimary)
                            .lineLimit(1)
                        if snap.privacyActive {
                            Text("防窥黑幕与本地键鼠锁定中")
                                .font(.system(size: 10.5))
                                .foregroundStyle(MeonAccent.adaptiveEmerald(colorScheme))
                        }
                    }

                    Spacer(minLength: 6)

                    Button(snap.privacyActive ? "解除防窥" : "防窥黑屏") {
                        store.toggleSessionPrivacy()
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))

                    Button("断开") {
                        store.disconnectActiveHosting()
                    }
                    .buttonStyle(
                        MeonGlassButtonStyle(
                            kind: .compactSecondary,
                            usesLiquidGlass: usesLiquidGlass,
                            accentTint: MeonAccent.adaptiveCoral(colorScheme)
                        )
                    )
                }
            }
        } else if let viewSession = snap.viewing.first {
            MeonInsetCard(padding: 10, accentBorder: MeonAccent.adaptiveEmerald(colorScheme).opacity(0.45)) {
                HStack(spacing: 8) {
                    MeonStatusDot(color: MeonAccent.adaptiveEmerald(colorScheme), size: 7, pulse: true)
                    Text("\(viewSession.stateLabel)：\(viewSession.peerName)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                        .lineLimit(1)
                    Spacer()
                }
            }
        }

        if let conflict = store.externalConflictMessage {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))
                Text("\(conflict)，请勿双开")
                    .font(.system(size: 11.5))
                    .foregroundStyle(surfaceTokens.inkPrimary)
            }
        }

        if let notice = store.lastNotice {
            Text(notice)
                .font(.system(size: 11.5))
                .foregroundStyle(surfaceTokens.inkSecondary)
                .lineLimit(2)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: - Single-Page Devices & Collapsible Quick Settings Drawer

    private var quickSettingsCollapsedSummary: String {
        let snap = store.rcSnapshot
        var activeTags: [String] = []
        if snap.mainDisplay?.canRestore == true {
            activeTags.append("已切分辨率")
        } else if snap.mainDisplay?.autoPhone == true {
            activeTags.append("手机自动切屏")
        }
        if !snap.vdisplays.isEmpty {
            activeTags.append("虚拟屏 ×\(snap.vdisplays.count)")
        } else if store.config.autoFollowUU {
            activeTags.append("仅虚拟屏")
        }
        if store.config.autoSleepEnabled {
            activeTags.append("自动熄屏")
        }
        if store.sleepDisabled {
            activeTags.append("合盖不睡")
        }
        if activeTags.isEmpty {
            return "连接码 · 显示与守护"
        }
        return activeTags.prefix(2).joined(separator: " · ")
    }

    private func toggleQuickSettings() {
        let applyToggle = {
            showsQuickSettings.toggle()
            if !showsQuickSettings {
                showsQRCode = false
                showsCustomResolutionEditor = false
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

    @ViewBuilder
    private var mainRemoteContent: some View {
        let snap = store.rcSnapshot

        if !store.daemonEnabled {
            MeonInsetCard(padding: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "power.circle")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                    Text("远控后台服务已停用")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                    Spacer()
                    Button("启动远控") {
                        store.setDaemonEnabled(true)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass))
                }
            }
        } else {
            // 1. Primary Group: My Devices (Sole group visible on wake)
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Text("我的设备")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkSecondary)

                    if !snap.devices.isEmpty {
                        Text("\(snap.devices.filter(\.isOnline).count)/\(snap.devices.count) 在线")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(surfaceTokens.inkTertiary)
                    }
                    Spacer()
                }

                if snap.devices.isEmpty {
                    Text("暂无设备，展开下方「便捷设置」查看本机连接码或连接远端设备")
                        .font(.system(size: 12))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                        .padding(.vertical, 6)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(snap.devices.enumerated()), id: \.element.id) { index, device in
                            if index > 0 {
                                MeonHairlineDivider(horizontalInset: 0)
                                    .padding(.vertical, 7)
                            }
                            deviceRow(device)
                        }
                    }
                }
            }

            // 2. Active File Transfer Jobs & Received Text Inbox
            let visibleJobs = store.fileTransferJobs.filter { $0.isActive }
            if !visibleJobs.isEmpty {
                MeonHairlineDivider(horizontalInset: 0)
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(visibleJobs) { job in
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.up.doc")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(surfaceTokens.inkSecondary)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(job.label)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(surfaceTokens.inkPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(Int((job.progressFraction * 100).rounded()))%")
                                        .font(.system(size: 10.5).monospacedDigit())
                                        .foregroundStyle(surfaceTokens.inkSecondary)
                                }
                                ProgressView(value: job.progressFraction)
                                    .progressViewStyle(.linear)
                                    .controlSize(.small)
                            }

                            Button {
                                store.cancelFileJob(job)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(surfaceTokens.inkTertiary)
                            }
                            .buttonStyle(.plain)
                            .help("取消传输")
                        }
                    }
                }
            }

            if let latestText = store.receivedTextInbox.first {
                MeonHairlineDivider(horizontalInset: 0)
                HStack(spacing: 8) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 12))
                        .foregroundStyle(MeonAccent.adaptiveEmerald(colorScheme))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("来自 \(latestText.sender)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                        Text(latestText.text)
                            .font(.system(size: 11.5))
                            .foregroundStyle(surfaceTokens.inkPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("复制") {
                        store.copyReceivedText(latestText)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))

                    Button {
                        store.dismissReceivedText(latestText.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(surfaceTokens.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }

            MeonHairlineDivider(horizontalInset: 0)

            // 3. Collapsible Quick Settings Drawer (Connection Codes + Display & Power Guards)
            quickSettingsDrawer
        }
    }

    @ViewBuilder
    private var quickSettingsDrawer: some View {
        let snap = store.rcSnapshot

        VStack(alignment: .leading, spacing: 0) {
            Button {
                toggleQuickSettings()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkSecondary)

                    Text("便捷设置")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)

                    Spacer(minLength: 8)

                    if !showsQuickSettings {
                        Text(quickSettingsCollapsedSummary)
                            .font(.system(size: 11))
                            .foregroundStyle(surfaceTokens.inkTertiary)
                            .lineLimit(1)
                            .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .trailing)))
                    }

                    MeonDisclosureChevron(
                        isExpanded: showsQuickSettings,
                        size: 10.5,
                        color: surfaceTokens.inkTertiary
                    )
                }
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            MeonCollapsibleSection(
                isExpanded: showsQuickSettings,
                topSpacing: 10,
                bottomSpacing: 2,
                alwaysMounted: true
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    // Local Connection Code Card
                    MeonInsetCard(padding: 10) {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 8) {
                                Text("本机连接码")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(surfaceTokens.inkSecondary)

                                Spacer()

                                Button {
                                    if reduceMotion {
                                        showsQRCode.toggle()
                                    } else {
                                        withAnimation(MeonMotion.expandSpring) {
                                            showsQRCode.toggle()
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "qrcode")
                                            .font(.system(size: 11, weight: .semibold))
                                        Text(showsQRCode ? "收起码" : "扫码")
                                            .font(.system(size: 11, weight: .medium))
                                    }
                                    .foregroundStyle(surfaceTokens.inkSecondary)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    store.refreshConnectionCode()
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(surfaceTokens.inkSecondary)
                                        .frame(width: 22, height: 22)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(store.isIssuingCode)
                                .help("刷新临时连接码")
                            }

                            HStack(spacing: 10) {
                                if let code = store.primaryConnectionCode {
                                    Text(code.compactDisplay)
                                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(surfaceTokens.inkPrimary)
                                        .lineLimit(1)
                                        .textSelection(.enabled)
                                } else {
                                    Text(snap.daemonOnline ? "正在生成临时连接码…" : "正在启动远控引擎…")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(surfaceTokens.inkSecondary)
                                }

                                Spacer(minLength: 8)

                                Button("复制连接码") {
                                    store.copyConnectionCode()
                                }
                                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                                .disabled(store.primaryConnectionCode == nil)
                            }
                            .frame(height: 26)

                            MeonCollapsibleSection(
                                isExpanded: showsQRCode && store.primaryConnectionCode != nil,
                                topSpacing: 4,
                                alwaysMounted: false
                            ) {
                                if let fullCode = store.primaryConnectionCode?.fullCode,
                                   let qrImg = RCQRCodeGenerator.image(for: fullCode) {
                                    HStack {
                                        Spacer()
                                        Image(nsImage: qrImg)
                                            .interpolation(.none)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 132, height: 132)
                                            .padding(8)
                                            .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        Spacer()
                                    }
                                }
                            }
                        }
                    }

                    // Outbound Connect Input
                    HStack(spacing: 8) {
                        HStack(spacing: 7) {
                            Image(systemName: "link")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(surfaceTokens.inkTertiary)

                            TextField("粘贴对方连接码 rc1…", text: $outboundCode)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(surfaceTokens.inkPrimary)
                                .onSubmit {
                                    submitOutboundCode()
                                }

                            if !outboundCode.isEmpty {
                                Button {
                                    outboundCode = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(surfaceTokens.inkTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(
                            surfaceTokens.insetCard,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(surfaceTokens.cardBorder, lineWidth: 0.5)
                        )

                        Button("连接") {
                            submitOutboundCode()
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass))
                        .disabled(outboundCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isConnectingCode)
                    }

                    MeonHairlineDivider(horizontalInset: 0)

                    displayAndPrivacySection
                }
            }
        }
    }

    @ViewBuilder
    private func deviceRow(_ device: RCDeviceItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                remoteIconCircle(
                    symbol: device.symbolName,
                    active: device.isOnline || device.isWaking,
                    lightTint: device.isOnline
                        ? Color(red: 0.05, green: 0.50, blue: 0.96)
                        : (device.isWaking
                            ? Color(red: 0.96, green: 0.62, blue: 0.04)
                            : surfaceTokens.inkSecondary)
                )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(device.displayName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(surfaceTokens.inkPrimary)
                            .lineLimit(1)

                        if device.autoAccept {
                            Text("免确认")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(surfaceTokens.inkSecondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(surfaceTokens.statusPill, in: Capsule())
                        }
                    }

                    HStack(spacing: 5) {
                        Circle()
                            .fill(
                                device.isOnline
                                    ? MeonAccent.adaptiveEmerald(colorScheme)
                                    : (device.isWaking
                                        ? MeonAccent.adaptiveAmber(colorScheme)
                                        : surfaceTokens.inkTertiary.opacity(0.45))
                            )
                            .frame(width: 5.5, height: 5.5)

                        Text(device.connectionBadgeText)
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(
                                (!device.isOnline && device.isWaking)
                                    ? MeonAccent.adaptiveAmber(colorScheme)
                                    : surfaceTokens.inkSecondary
                            )
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: 5) {
                    if device.supportsRemoteHost {
                        if device.isOnline {
                            Button("远控") {
                                store.connectDesktop(to: device)
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                        } else if device.canWake {
                            Button {
                                store.wakeDevice(device)
                            } label: {
                                HStack(spacing: 3.5) {
                                    Image(systemName: "power")
                                        .font(.system(size: 9.5, weight: .bold))
                                    Text(device.isWaking ? "唤醒中…" : "唤醒")
                                }
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                            .disabled(device.isWaking)
                            .help(device.isWaking ? "正在发送唤醒包并等待上线" : "通过局域网或同局域网自建中转发送远程唤醒（Wake-on-LAN）")
                        } else {
                            HStack(spacing: 0) {
                                Button {
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Image(systemName: "power")
                                            .font(.system(size: 9.5, weight: .bold))
                                        Text("唤醒")
                                    }
                                }
                                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                                .disabled(true)
                            }
                            .contentShape(Rectangle())
                            .help("需先成功连接一次该电脑以学习网卡 MAC，或配置同局域网自建中转")
                        }

                        deviceActionIconButton(symbol: "folder", help: "发送文件或文件夹", disabled: !device.isOnline) {
                            store.chooseAndSendFiles(to: device)
                        }

                        deviceActionIconButton(symbol: "terminal", help: "打开远程终端", disabled: !device.isOnline) {
                            store.openRemoteTerminal(to: device)
                        }
                    } else {
                        deviceActionIconButton(symbol: "folder", help: "发送文件", disabled: !device.isOnline) {
                            store.chooseAndSendFiles(to: device)
                        }

                        deviceActionIconButton(symbol: "text.bubble", help: "发送快捷文本", disabled: !device.isOnline) {
                            inlineDraftText = ""
                            inlineDraftMode = .quickText(deviceID: device.id)
                        }
                    }

                    Menu {
                        if device.supportsRemoteHost && !device.isOnline {
                            if device.canWake {
                                Button(device.isWaking ? "正在唤醒…" : "远程唤醒电脑") {
                                    store.wakeDevice(device)
                                }
                                .disabled(device.isWaking)
                            } else {
                                Button("远程唤醒电脑（暂不可用）") {}
                                    .disabled(true)
                                Text("需先成功连接一次该电脑以学习网卡 MAC，或配置同局域网自建中转")
                            }

                            Divider()
                        }

                        Button("发送剪贴板文本") {
                            store.sendClipboardText(to: device)
                        }
                        .disabled(!device.isOnline)

                        Button("发送快捷文本…") {
                            inlineDraftText = ""
                            inlineDraftMode = .quickText(deviceID: device.id)
                        }
                        .disabled(!device.isOnline)

                        Divider()

                        if device.listed {
                            Button(device.autoAccept ? "关闭免确认连入" : "允许免确认连入") {
                                store.toggleAutoAccept(for: device)
                            }
                        } else if device.remember == "-" {
                            Button("加入常用设备") {
                                store.requestRemember(device: device)
                            }
                        }

                        Button("重命名…") {
                            inlineDraftText = device.displayName
                            inlineDraftMode = .rename(deviceID: device.id)
                        }

                        Divider()

                        Button("移除设备", role: .destructive) {
                            store.removeDevice(device)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                            .frame(width: 24, height: 26)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }

            if device.remember == "in" {
                HStack(spacing: 8) {
                    Text("对方请求加入常用设备")
                        .font(.system(size: 11))
                        .foregroundStyle(MeonAccent.adaptiveAmber(colorScheme))
                    Spacer()
                    Button("同意") {
                        store.agreeRemember(device: device)
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    Button("拒绝") {
                        store.refuseRemember(device: device)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                }
                .padding(.leading, 36)
            }

            if inlineDraftMode == .quickText(deviceID: device.id) {
                inlineEditorBar(
                    placeholder: "输入发往 \(device.displayName) 的文本…",
                    confirmLabel: "发送"
                ) { text in
                    store.sendQuickText(text, to: device)
                }
            } else if inlineDraftMode == .rename(deviceID: device.id) {
                inlineEditorBar(
                    placeholder: "设备备注名称",
                    confirmLabel: "保存"
                ) { text in
                    store.renameDevice(device, newName: text)
                }
            }
        }
    }

    @ViewBuilder
    private func inlineEditorBar(
        placeholder: String,
        confirmLabel: String,
        onCommit: @escaping (String) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            TextField(placeholder, text: $inlineDraftText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(surfaceTokens.inkPrimary)
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(surfaceTokens.insetCard, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(surfaceTokens.cardBorder, lineWidth: 0.5)
                )
                .onSubmit {
                    onCommit(inlineDraftText)
                    inlineDraftMode = nil
                }

            Button(confirmLabel) {
                onCommit(inlineDraftText)
                inlineDraftMode = nil
            }
            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))

            Button("取消") {
                inlineDraftMode = nil
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(surfaceTokens.inkSecondary)
        }
        .padding(.leading, 36)
    }

    @ViewBuilder
    private func deviceActionIconButton(
        symbol: String,
        help: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(disabled ? surfaceTokens.inkTertiary : surfaceTokens.inkPrimary)
                .frame(width: 26, height: 26)
                .background(
                    surfaceTokens.statusPill.opacity(disabled ? 0.45 : 0.9),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(surfaceTokens.cardBorder, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: - Tab 2: Display & Privacy Guards

    @ViewBuilder
    private var displayAndPrivacySection: some View {
        let snap = store.rcSnapshot
        let md = snap.mainDisplay
        let presets = RCResolutionPreset.allPresets(
            maxNativeW: md?.maxNativePixelW ?? 5120,
            maxNativeH: md?.maxNativePixelH ?? 2880
        )
        let foldPresets = presets.filter(\.isFoldableGroup)
        let standardPresets = presets.filter { !$0.isFoldableGroup }
        let matchedPresetID: String = {
            if showsCustomResolutionEditor { return "custom" }
            guard let md else { return presets.first?.id ?? "custom" }
            let longSide = max(md.targetPixelW, md.targetPixelH)
            let shortSide = min(md.targetPixelW, md.targetPixelH)
            if let hit = presets.first(where: {
                max($0.pixelW, $0.pixelH) == longSide
                    && min($0.pixelW, $0.pixelH) == shortSide
                    && $0.hiDPI == md.targetHiDPI
            }) {
                return hit.id
            }
            return "custom"
        }()
        let isPortraitOrientation: Bool = {
            guard let md else { return false }
            if md.canRestore {
                return md.curPixelH > md.curPixelW
            }
            return md.targetPixelH > md.targetPixelW
        }()

        // 1. Main Display Resolution & Auto Phone Switch
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                remoteIconCircle(
                    symbol: "aspectratio",
                    active: (md?.canRestore == true) || (md?.autoPhone == true),
                    lightTint: Color(red: 0.02, green: 0.52, blue: 0.98)
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("主屏分辨率")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                    Text(md?.currentSummary ?? "读取显示器参数中…")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(surfaceTokens.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)

                if md?.canRestore == true {
                    Button("恢复原屏") {
                        store.restoreMainDisplayNow()
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                } else if let md, !md.atTarget {
                    Button("立即切换") {
                        store.applyMainDisplayNow()
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("预设比例")
                        .font(.system(size: 11.5))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { matchedPresetID },
                        set: { newID in
                            let applyPresetChange = {
                                if newID == "custom" {
                                    if let md {
                                        customWidthText = "\(md.targetPixelW)"
                                        customHeightText = "\(md.targetPixelH)"
                                        customHiDPI = md.targetHiDPI
                                    }
                                    showsCustomResolutionEditor = true
                                } else if let preset = presets.first(where: { $0.id == newID }) {
                                    showsCustomResolutionEditor = false
                                    store.setMainDisplayTarget(
                                        width: preset.pixelW,
                                        height: preset.pixelH,
                                        hiDPI: preset.hiDPI
                                    )
                                }
                            }
                            if reduceMotion {
                                applyPresetChange()
                            } else {
                                withAnimation(MeonMotion.expandSpring) {
                                    applyPresetChange()
                                }
                            }
                        }
                    )) {
                        Section("Xiaomi 18 Fold 折叠屏") {
                            ForEach(foldPresets) { p in
                                Text("\(p.title) (\(p.subtitle))").tag(p.id)
                            }
                        }
                        Section("平板与桌面常用") {
                            ForEach(standardPresets) { p in
                                Text("\(p.title) · \(p.subtitle)").tag(p.id)
                            }
                        }
                        Divider()
                        if let md, !presets.contains(where: {
                            max($0.pixelW, $0.pixelH) == max(md.targetPixelW, md.targetPixelH)
                                && min($0.pixelW, $0.pixelH) == min(md.targetPixelW, md.targetPixelH)
                                && $0.hiDPI == md.targetHiDPI
                        }) {
                            Text("自定义 · \(md.targetPixelW)×\(md.targetPixelH)").tag("custom")
                        } else {
                            Text("自定义分辨率…").tag("custom")
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(maxWidth: 260, alignment: .trailing)
                }

                MeonCollapsibleSection(
                    isExpanded: showsCustomResolutionEditor,
                    topSpacing: 2,
                    alwaysMounted: false
                ) {
                    HStack(spacing: 6) {
                        TextField("宽", text: $customWidthText)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                            .frame(width: 62)
                        Text("×")
                            .font(.system(size: 11))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                        TextField("高", text: $customHeightText)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                            .frame(width: 62)
                        Toggle("HiDPI", isOn: $customHiDPI)
                            .controlSize(.small)
                            .font(.system(size: 11))
                        Spacer()
                        Button("设定") {
                            let w = Int(customWidthText) ?? 3544
                            let h = Int(customHeightText) ?? 2508
                            if reduceMotion {
                                showsCustomResolutionEditor = false
                            } else {
                                withAnimation(MeonMotion.expandSpring) {
                                    showsCustomResolutionEditor = false
                                }
                            }
                            store.setMainDisplayTarget(width: w, height: h, hiDPI: customHiDPI)
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    }
                }

                HStack(spacing: 8) {
                    Text("屏幕方向")
                        .font(.system(size: 11.5))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                    Spacer()
                    HStack(spacing: 4) {
                        orientationSwitchButton(
                            title: "横屏",
                            symbol: "rectangle",
                            selected: !isPortraitOrientation,
                            disabled: md == nil
                        ) {
                            store.setMainDisplayOrientation(landscape: true)
                        }
                        orientationSwitchButton(
                            title: "竖屏",
                            symbol: "rectangle.portrait",
                            selected: isPortraitOrientation,
                            disabled: md == nil
                        ) {
                            store.setMainDisplayOrientation(landscape: false)
                        }
                    }
                    .padding(2)
                    .background(surfaceTokens.segmentTrack, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(surfaceTokens.cardBorder, lineWidth: 0.5)
                    )
                }

                HStack(spacing: 8) {
                    Text("手机连入自动切换（断开还原）")
                        .font(.system(size: 11.5))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { md?.autoPhone ?? false },
                        set: { store.setMainDisplayAutoPhone($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(MeonNativeSwitchStyle())
                    .disabled(md == nil)
                }
            }
            .padding(.leading, 36)
        }

        MeonHairlineDivider(horizontalInset: 0)

        // 2. Extended Virtual Displays & Hardware Physical-Off Mode
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                remoteIconCircle(
                    symbol: "display.2",
                    active: !snap.vdisplays.isEmpty || store.config.autoFollowUU,
                    lightTint: Color(red: 0.35, green: 0.34, blue: 0.86)
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("虚拟显示器")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                    Text(snap.vdisplays.isEmpty ? "最多添加 4 块扩展屏" : "已添加 \(snap.vdisplays.count) 块扩展屏")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(surfaceTokens.inkSecondary)
                }
                Spacer()

                Menu {
                    Section("Xiaomi 18 Fold 比例") {
                        ForEach(foldPresets) { p in
                            Button("\(p.title) · \(p.pixelW)×\(p.pixelH)") {
                                store.addExtendedVirtualDisplay(width: p.pixelW, height: p.pixelH)
                            }
                        }
                    }
                    Section("标准桌面") {
                        Button("1080p · 1920×1080") {
                            store.addExtendedVirtualDisplay(width: 1920, height: 1080)
                        }
                        Button("2K · 2560×1440") {
                            store.addExtendedVirtualDisplay(width: 2560, height: 1440)
                        }
                        Button("4K · 3840×2160") {
                            store.addExtendedVirtualDisplay(width: 3840, height: 2160)
                        }
                    }
                } label: {
                    Text("+ 扩展屏")
                        .font(.system(size: 11, weight: .medium))
                }
                .menuStyle(.borderedButton)
                .controlSize(.small)
                .fixedSize()
                .disabled(snap.vdisplays.count >= 4 || !snap.daemonOnline)
            }

            VStack(alignment: .leading, spacing: 7) {
                ForEach(snap.vdisplays) { vd in
                    HStack(spacing: 8) {
                        Text("#\(vd.slot) · \(vd.width)×\(vd.height) @ \(vd.hz)Hz")
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(surfaceTokens.inkPrimary)
                        Text(vd.kindBadge)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(surfaceTokens.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(surfaceTokens.statusPill, in: Capsule())
                        Spacer()
                        Button("卸载") {
                            store.closeExtendedVirtualDisplay(vd)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MeonAccent.adaptiveCoral(colorScheme))
                    }
                }

                HStack(spacing: 8) {
                    Text("仅用虚拟屏（关闭本机屏幕显示）")
                        .font(.system(size: 11.5))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { store.config.autoFollowUU },
                        set: { active in
                            if active {
                                store.updateVirtualDisplayMode("virtual-only")
                            }
                            store.setVirtualDisplay(active: active)
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(MeonNativeSwitchStyle())
                }
            }
            .padding(.leading, 36)
        }

        MeonHairlineDivider(horizontalInset: 0)

        // 3. Sleep & Power Guards
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                remoteIconCircle(
                    symbol: "moon.stars",
                    active: store.config.autoSleepEnabled,
                    lightTint: Color(red: 0.35, green: 0.34, blue: 0.84)
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("外接屏自动熄屏")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                    Text("静止 \(store.config.idleMinutes) 分钟后熄屏")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(surfaceTokens.inkSecondary)
                }
                Spacer()
                Picker("", selection: Binding(
                    get: { RemoteSuiteConfig.normalizeBlackoutMode(store.config.blackoutMode) },
                    set: { store.setBlackoutMode($0) }
                )) {
                    Text("安全黑幕").tag("blackout")
                    Text("信号断开").tag("soft-disconnect")
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()

                Toggle("", isOn: Binding(
                    get: { store.config.autoSleepEnabled },
                    set: { store.setAutoSleep(enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(MeonNativeSwitchStyle())
            }

            HStack(spacing: 10) {
                remoteIconCircle(
                    symbol: "cup.and.saucer",
                    active: snap.daemonOnline && snap.stayAwake && store.onACPower,
                    lightTint: Color(red: 0.08, green: 0.62, blue: 0.66)
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("插电保持在线")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                    Text(
                        store.onACPower
                            ? (snap.stayAwake ? "生效中 · 熄屏后主机不自动休眠" : "已关闭 · 熄屏后按系统设置休眠")
                            : "未插电 · 电池下自动恢复休眠"
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(surfaceTokens.inkSecondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { snap.stayAwake },
                    set: { store.setStayAwake($0) }
                ))
                .labelsHidden()
                .toggleStyle(MeonNativeSwitchStyle())
                .disabled(!snap.daemonOnline)
            }

            HStack(spacing: 10) {
                remoteIconCircle(
                    symbol: "laptopcomputer",
                    active: store.sleepDisabled,
                    lightTint: Color(red: 0.14, green: 0.68, blue: 0.30)
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("合盖防休眠")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                    Text(store.onACPower ? "无外接屏时合盖也不睡（需授权）" : "未插电，已禁用")
                        .font(.system(size: 11))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                }
                Spacer()
                if store.lidPolicyBusy {
                    ProgressView()
                        .controlSize(.mini)
                }
                Toggle("", isOn: Binding(
                    get: { store.sleepDisabled },
                    set: { store.setLidPolicy(enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(MeonNativeSwitchStyle())
                .disabled(store.lidPolicyBusy || (!store.sleepDisabled && !store.onACPower))
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 8) {
            Text(store.activeCount > 0 ? "远控与防休眠运行中" : "已暂停")
                .font(MeonTypography.meta)
                .foregroundStyle(surfaceTokens.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            if store.activeCount > 0 {
                Button("暂停") {
                    store.suspendAllRestrictions()
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
            } else if store.hasSuspendedSnapshot {
                Button("恢复") {
                    store.restoreLastRestrictions()
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
            }
        }
        .frame(height: 28)
    }

    // MARK: - Subviews & Actions

    private func submitOutboundCode() {
        let code = outboundCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        store.connectWithCode(code)
        outboundCode = ""
    }

    @ViewBuilder
    private func orientationSwitchButton(
        title: String,
        symbol: String,
        selected: Bool,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? surfaceTokens.inkPrimary : surfaceTokens.inkSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                selected ? surfaceTokens.segmentThumb : Color.clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(selected ? surfaceTokens.cardBorder : Color.clear, lineWidth: 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    @ViewBuilder
    private func remoteIconCircle(symbol: String, active: Bool, lightTint: Color) -> some View {
        let fg: Color = colorScheme == .dark
            ? (active ? surfaceTokens.inkPrimary : surfaceTokens.inkSecondary)
            : lightTint.opacity(active ? 1.0 : 0.82)
        let bg: Color = colorScheme == .dark
            ? surfaceTokens.statusPill
            : lightTint.opacity(active ? 0.18 : 0.11)

        Image(systemName: symbol)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(fg)
            .frame(width: 26, height: 26)
            .background(bg, in: Circle())
    }
}
