import AppKit
import MeonBarModulesCore
import SwiftUI

private struct MeonElasticInlineWidthDriver<Content: View>: View, Animatable {
    var progress: CGFloat
    let chipID: String
    let collapsedWidth: CGFloat
    let expandedWidth: CGFloat
    @ViewBuilder let content: (_ liveWidth: CGFloat, _ progress: CGFloat) -> Content

    @Environment(\.labelBoxWidthTick) private var labelBoxWidthTick

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let liveWidth = max(collapsedWidth, collapsedWidth + (expandedWidth - collapsedWidth) * progress)
        let _ = labelBoxWidthTick(chipID, liveWidth)
        content(liveWidth, progress)
    }
}

struct MeonAgentActivityChip: View {
    @ObservedObject var store: MeonAgentActivityStore
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    let isHovered: Bool
    var isPopupOpen: Bool = false
    var orbAnimated: Bool = true
    var allowInlineExpansion: Bool = true
    var previewOrbStateOverride: MeonOrbVisualState? = nil
    var onInlineWidthWillChange: (([String: CGFloat]) -> Void)? = nil
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @State private var rotationStep: Int = 0
    @State private var deckCursor: Double = 0.0
    @State private var hoverScrollMonitor: Any?
    @State private var scrollAccumulator: CGFloat = 0
    @State private var lastScrollFlipAt: TimeInterval = 0
    @State private var inlineExpansionProgress: CGFloat = 0
    @State private var heldDepartingSessions: [AgentSessionItem] = []
    @State private var didSeedExpansionState = false

    private static let inlineWidthFollowKey = "meon-aiActivity-inline"
    private static let expandSpring: Animation = .spring(response: 0.36, dampingFraction: 0.80)
    private static let collapseSpring: Animation = .spring(response: 0.28, dampingFraction: 0.88)

    private static let deckCycleAnimation: Animation = .spring(
        response: MeonSpringParameters.inlineDeckCycle.response,
        dampingFraction: MeonSpringParameters.inlineDeckCycle.dampingRatio,
        blendDuration: 0.08
    )

    var body: some View {
        let active = store.activeSessions
        let wantsExpanded = allowInlineExpansion && !active.isEmpty
        let compactW = ChipPillMetrics.cardWidth * dockScale
        let expandedW: CGFloat = 248 * dockScale
        let slotH = ChipPillMetrics.chipHeight * dockScale

        if !allowInlineExpansion || isSnapshotRender || reduceMotion {
            if wantsExpanded {
                inlineActiveCard(active: active)
                    .accessibilityLabel("AI 任务")
            } else {
                compactOrbTile
                    .accessibilityLabel("AI 任务")
            }
        } else {
            let effectiveProgress = didSeedExpansionState ? inlineExpansionProgress : (wantsExpanded ? 1.0 : 0.0)
            let displaySessions = !active.isEmpty ? active : heldDepartingSessions

            MeonElasticInlineWidthDriver(
                progress: effectiveProgress,
                chipID: Self.inlineWidthFollowKey,
                collapsedWidth: compactW,
                expandedWidth: expandedW
            ) { liveWidth, p in
                let clampedP = min(max(p, 0), 1)
                let showCardLayer = clampedP > 0.02 && !displaySessions.isEmpty
                let showOrbLayer = clampedP < 0.72 || displaySessions.isEmpty
                let orbAlpha = Double(max(0, min(1, 1.0 - clampedP * 1.85)))
                let cardAlpha = Double(max(0, min(1, (clampedP - 0.06) / 0.56)))

                ZStack(alignment: .leading) {
                    if showCardLayer {
                        inlineActiveCard(active: displaySessions)
                            .frame(width: expandedW, height: slotH, alignment: .leading)
                            .opacity(cardAlpha)
                            .scaleEffect(
                                0.94 + 0.06 * min(1.04, max(0, p)),
                                anchor: UnitPoint(x: 0.08, y: 0.5)
                            )
                    }

                    if showOrbLayer {
                        compactOrbTile
                            .opacity(orbAlpha)
                            .scaleEffect(1.0 - 0.08 * clampedP, anchor: .center)
                    }
                }
                .frame(width: liveWidth, height: slotH, alignment: .leading)
                .clipped()
            }
            .accessibilityLabel("AI 任务")
            .onAppear {
                if !didSeedExpansionState {
                    didSeedExpansionState = true
                    inlineExpansionProgress = wantsExpanded ? 1.0 : 0.0
                    if !active.isEmpty {
                        heldDepartingSessions = active
                    }
                }
            }
            .onChange(of: active) { _, nextActive in
                if !nextActive.isEmpty {
                    heldDepartingSessions = nextActive
                }
            }
            .onChange(of: wantsExpanded) { wasExpanded, nowExpanded in
                guard wasExpanded != nowExpanded else { return }
                didSeedExpansionState = true
                let currentLiveWidth = compactW + (expandedW - compactW) * inlineExpansionProgress
                onInlineWidthWillChange?([Self.inlineWidthFollowKey: currentLiveWidth])
                withAnimation(nowExpanded ? Self.expandSpring : Self.collapseSpring) {
                    inlineExpansionProgress = nowExpanded ? 1.0 : 0.0
                }
            }
        }
    }

    private func advanceDeck(by delta: Int) {
        guard delta != 0 else { return }
        rotationStep += delta
        if reduceMotion || isSnapshotRender {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                deckCursor = Double(rotationStep)
            }
        } else {
            withAnimation(Self.deckCycleAnimation) {
                deckCursor = Double(rotationStep)
            }
        }
    }

    private func updateHoverScrollMonitor(enabled: Bool) {
        if !enabled {
            if let monitor = hoverScrollMonitor {
                NSEvent.removeMonitor(monitor)
                hoverScrollMonitor = nil
            }
            scrollAccumulator = 0
            return
        }
        guard hoverScrollMonitor == nil else { return }
        scrollAccumulator = 0
        hoverScrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            // Ignore inertial momentum tail so one finger flick advances cleanly by one card.
            guard event.momentumPhase == [] else { return nil }
            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY
            guard abs(dy) > abs(dx) * 1.35, abs(dy) > 0.05 else {
                return event
            }
            if event.phase == .began {
                scrollAccumulator = 0
            }
            let now = CACurrentMediaTime()
            guard now - lastScrollFlipAt >= 0.26 else { return nil }

            if event.hasPreciseScrollingDeltas {
                scrollAccumulator += dy
                let threshold: CGFloat = 14.0
                if abs(scrollAccumulator) >= threshold {
                    let step = scrollAccumulator < 0 ? 1 : -1
                    scrollAccumulator = 0
                    lastScrollFlipAt = now
                    advanceDeck(by: step)
                }
            } else {
                let step = dy < 0 ? 1 : -1
                scrollAccumulator = 0
                lastScrollFlipAt = now
                advanceDeck(by: step)
            }
            return nil
        }
    }

    @ViewBuilder
    private func inlineActiveCard(active: [AgentSessionItem]) -> some View {
        let slotW: CGFloat = 248 * dockScale
        let slotH = ChipPillMetrics.chipHeight * dockScale
        let hoverFanTarget: Double = (!reduceMotion && isHovered && active.count > 1) ? 1.0 : 0.0

        Button(action: onTap) {
            Color.clear
                .frame(width: slotW, height: slotH)
                .modifier(
                    MeonInlineStackedDeckStageModifier(
                        cursor: (reduceMotion || isSnapshotRender) ? Double(rotationStep) : deckCursor,
                        hoverFan: hoverFanTarget,
                        active: active,
                        dockScale: dockScale,
                        isHovered: isHovered,
                        progressEffectForSession: { sessionID in
                            store.resolvedProgressEffect(for: sessionID, config: layoutStore.config)
                        },
                        reduceMotion: reduceMotion,
                        isSnapshotRender: isSnapshotRender
                    )
                )
                .scaleEffect(
                    reduceMotion ? 1.0 : (isHovered ? 1.02 : 1.0),
                    anchor: UnitPoint(x: 0.5, y: 0.90)
                )
                .animation(
                    reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.78),
                    value: isHovered
                )
                .overlay(alignment: .bottom) {
                    if isPopupOpen || store.confirmationCount > 0 || store.errorCount > 0 {
                        let barColor: Color = {
                            if isPopupOpen {
                                return colorScheme == .dark ? Color.white.opacity(0.92) : Color.black.opacity(0.68)
                            }
                            return store.confirmationCount > 0 ? MeonAccent.amber : MeonAccent.coral
                        }()
                        Capsule()
                            .fill(barColor)
                            .frame(
                                width: (isPopupOpen ? ChipPillMetrics.frontWindowBarWidth : ChipPillMetrics.runningDotSize) * dockScale,
                                height: (isPopupOpen ? ChipPillMetrics.frontWindowBarHeight : ChipPillMetrics.runningDotSize) * dockScale
                            )
                            .padding(.bottom, ChipPillMetrics.runningDotBottomPadding * dockScale)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: "\(active.count)-\(isHovered)") {
            guard active.count > 1, !isHovered, !isSnapshotRender else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_500_000_000)
                guard !Task.isCancelled else { break }
                advanceDeck(by: 1)
            }
        }
        .onChange(of: isHovered) { _, hovering in
            updateHoverScrollMonitor(enabled: hovering && active.count > 1 && !isSnapshotRender)
        }
        .onChange(of: active.count) { _, newCount in
            if newCount <= 1 {
                updateHoverScrollMonitor(enabled: false)
            } else if isHovered && !isSnapshotRender {
                updateHoverScrollMonitor(enabled: true)
            }
        }
        .onDisappear {
            updateHoverScrollMonitor(enabled: false)
        }
    }

    private var compactOrbTile: some View {
        let confirmations = store.confirmationCount
        let errors = store.errorCount
        let running = store.runningCount
        let state = previewOrbStateOverride ?? store.orbVisualState

        let dotColor: Color? = {
            if confirmations > 0 { return MeonAccent.amber }
            if errors > 0 || state == .error { return MeonAccent.coral }
            switch state {
            case .error: return MeonAccent.coral
            case .thinking: return MeonAccent.violet
            case .working: return MeonAccent.cyan
            case .compactingContext: return Color.white.opacity(0.75)
            case .completed: return MeonAccent.emerald
            case .awaitingConfirmation: return MeonAccent.amber
            case .standby: return running > 0 ? MeonAccent.blue : nil
            }
        }()

        let badgeText: String? = {
            if confirmations > 0 { return "\(confirmations)" }
            if errors > 0 || state == .error { return "!" }
            return nil
        }()

        return MeonDockIconTile(
            dockScale: dockScale,
            isHovered: isHovered,
            isPopupOpen: isPopupOpen,
            indicatorColor: dotColor,
            badgeText: badgeText,
            action: onTap
        ) { artSize, _ in
            // Pure untrapped QuotaView RippleGlow Metal orb floating directly on the Dock
            MeonActivityOrbView(state: state, size: artSize * 0.98, animated: orbAnimated)
        }
    }
}

private struct MeonInlineStackedDeckStageModifier: ViewModifier, Animatable {
    var cursor: Double
    var hoverFan: Double
    let active: [AgentSessionItem]
    let dockScale: CGFloat
    let isHovered: Bool
    let progressEffectForSession: (String) -> MeonTaskProgressEffect
    let reduceMotion: Bool
    let isSnapshotRender: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(cursor, hoverFan) }
        set {
            cursor = newValue.first
            hoverFan = newValue.second
        }
    }

    func body(content: Content) -> some View {
        let count = active.count
        let settledToken = Int(cursor.rounded())
        let isInFlight = abs(cursor - Double(settledToken)) > 0.006
        let tokens = MeonStackedDeckKinematics.visibleTokens(cursor: cursor, activeCount: count)

        content.overlay {
            ZStack {
                ForEach(tokens, id: \.self) { token in
                    let idx = MeonStackedDeckKinematics.sessionIndex(forToken: token, activeCount: count)
                    let item = active[idx]
                    let depth = Double(token) - cursor
                    let pose = MeonStackedDeckKinematics.evaluatePose(
                        depth: depth,
                        activeCount: count,
                        hoverFan: hoverFan
                    )
                    let isLiveFront = !isInFlight && token == settledToken
                    deckCard(
                        item: item,
                        sessionIndex: idx,
                        totalCount: count,
                        pose: pose,
                        isLiveFront: isLiveFront
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func deckCard(
        item: AgentSessionItem,
        sessionIndex: Int,
        totalCount: Int,
        pose: MeonDeckCardPose,
        isLiveFront: Bool
    ) -> some View {
        let isMulti = totalCount > 1
        let slotW: CGFloat = 248 * dockScale
        let cardH: CGFloat = (isMulti ? 36.0 : 38.0) * dockScale
        let radius: CGFloat = 11 * dockScale
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        let statusColor: Color = {
            if item.state == .error { return MeonAccent.coral }
            if item.state.needsAttention { return MeonAccent.amber }
            if item.state == .thinking { return Color(red: 0.64, green: 0.70, blue: 1.00) }
            if item.state == .running { return MeonAccent.cyan }
            return Color.white.opacity(0.86)
        }()

        let rimGradient: LinearGradient = {
            if item.state == .error {
                return LinearGradient(
                    colors: [
                        MeonAccent.coral.opacity(min(0.92, 0.72 + pose.topRimBoost * 0.6)),
                        MeonAccent.coral.opacity(0.52)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            if item.state.needsAttention {
                return LinearGradient(
                    colors: [
                        MeonAccent.amber.opacity(min(0.92, 0.72 + pose.topRimBoost * 0.6)),
                        MeonAccent.amber.opacity(0.52)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            let topAlpha = min(0.60, (isHovered ? 0.34 : 0.23) + pose.topRimBoost * 1.25)
            let bottomAlpha = isHovered ? 0.22 : 0.14
            return LinearGradient(
                colors: [Color.white.opacity(topAlpha), Color.white.opacity(bottomAlpha)],
                startPoint: .top,
                endPoint: .bottom
            )
        }()

        let elapsedText = MeonAgentActivityParser.formatSessionElapsed(
            startedAt: item.startedAt,
            updatedAt: item.updatedAt,
            state: item.state
        )

        ZStack {
            ZStack {
                shape.fill(Color(red: 0.048, green: 0.056, blue: 0.086).opacity(isMulti ? 0.86 : 0.78))
                MeonTaskProgressBackgroundView(
                    state: item.state,
                    effect: progressEffectForSession(item.id),
                    progressFraction: item.state == .thinking ? 0.52 : 0.66,
                    animated: isLiveFront && !reduceMotion && !isSnapshotRender
                )
                .opacity(0.66)
                if pose.scrimDim > 0.004 {
                    // Frosted top-lip glaze + depth darkening so receding cards read as tactile layered glass in Dark & Light modes.
                    shape.fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(0.13 * min(1.0, pose.scrimDim * 2.4)), location: 0.0),
                                .init(color: Color(red: 0.04, green: 0.05, blue: 0.09).opacity(pose.scrimDim * 0.72), location: 0.24),
                                .init(color: Color(red: 0.02, green: 0.03, blue: 0.06).opacity(pose.scrimDim), location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .clipShape(shape)

            if pose.contentOpacity > 0.01 {
                VStack(alignment: .leading, spacing: (isMulti ? 1.5 : 2.0) * dockScale) {
                    HStack(spacing: 5 * dockScale) {
                        Text(item.title)
                            .font(.system(size: 11.5 * dockScale, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.96))
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if isMulti {
                            Text("\(sessionIndex + 1)/\(totalCount)")
                                .font(.system(size: 9 * dockScale, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.82))
                                .padding(.horizontal, 5 * dockScale)
                                .padding(.vertical, 1 * dockScale)
                                .background(Color.white.opacity(0.15), in: Capsule())
                        }

                        MeonProviderBrandIcon(provider: item.provider, size: 13 * dockScale)
                    }

                    HStack(spacing: 4 * dockScale) {
                        Text(item.state.label)
                            .font(.system(size: 10 * dockScale, weight: .semibold))
                            .foregroundStyle(statusColor)
                            .fixedSize()

                        if let detail = item.detail, !detail.isEmpty {
                            Text("· \(detail)")
                                .font(.system(size: 10 * dockScale))
                                .foregroundStyle(Color.white.opacity(0.74))
                                .lineLimit(1)
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                        } else {
                            Spacer(minLength: 4)
                        }

                        if let elapsedText {
                            Text(elapsedText)
                                .font(.system(size: 9.5 * dockScale).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.56))
                                .fixedSize()
                        }
                    }
                }
                .padding(.horizontal, 10 * dockScale)
                .modifier(MeonOptionalBlurModifier(radius: CGFloat(pose.contentBlur) * dockScale))
                .opacity(pose.contentOpacity)
            }
        }
        .frame(width: slotW, height: cardH)
        .clipShape(shape)
        .overlay(shape.strokeBorder(rimGradient, lineWidth: 0.75))
        .shadow(
            color: Color.black.opacity(isMulti ? pose.shadowOpacity : 0),
            radius: 2.5 * dockScale,
            x: 0,
            y: -1.2 * dockScale
        )
        .modifier(MeonOptionalCardPeelModifier(
            pitchDegrees: pose.pitchDegrees,
            blurRadius: CGFloat(pose.cardBlur) * dockScale
        ))
        .scaleEffect(CGFloat(pose.scale))
        .offset(y: CGFloat(pose.yOffset) * dockScale)
        .opacity(pose.opacity)
        .zIndex(pose.zIndex)
    }
}

private struct MeonOptionalBlurModifier: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        if radius > 0.03 {
            content.blur(radius: radius)
        } else {
            content
        }
    }
}

private struct MeonOptionalCardPeelModifier: ViewModifier {
    let pitchDegrees: Double
    let blurRadius: CGFloat

    func body(content: Content) -> some View {
        if abs(pitchDegrees) > 0.05 || blurRadius > 0.03 {
            content
                .rotation3DEffect(
                    .degrees(pitchDegrees),
                    axis: (x: 1, y: 0, z: 0),
                    anchor: .bottom,
                    perspective: 0.42
                )
                .blur(radius: blurRadius > 0.03 ? blurRadius : 0)
        } else {
            content
        }
    }
}

struct MeonAILiveToastBanner: View {
    let banner: AgentActivityBanner
    @ObservedObject var store: MeonAgentActivityStore
    let usesLiquidGlass: Bool
    let onOpenBoard: () -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @Environment(\.meonSurfacePreferences) private var surfacePrefs

    private var surfaceTokens: MeonSurfaceTokens {
        MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
    }

    private var orbState: MeonOrbVisualState {
        switch banner.kind {
        case .newTask: return .working
        case .awaitingConfirmation: return .awaitingConfirmation
        case .completed: return .completed
        case .error: return .error
        }
    }

    private var auroraPreset: MeonAuroraPreset {
        switch banner.kind {
        case .newTask: return .brandBlue
        case .awaitingConfirmation: return .warningAmber
        case .completed: return .activeEmerald
        case .error: return .warningAmber
        }
    }

    private var accentColor: Color {
        switch banner.kind {
        case .newTask: return MeonAccent.adaptiveBlue(colorScheme)
        case .awaitingConfirmation: return MeonAccent.adaptiveAmber(colorScheme)
        case .completed: return MeonAccent.adaptiveEmerald(colorScheme)
        case .error: return MeonAccent.adaptiveCoral(colorScheme)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let isClassic = !usesLiquidGlass || surfacePrefs.material == .classic || reduceTransparency
        let usesNativeLiveGlass: Bool = {
            if #available(macOS 26.0, *), !isClassic, !isSnapshotRender { return true }
            return false
        }()
        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 11) {
                MeonActivityOrbView(state: orbState, size: 30)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            MeonProviderBrandIcon(provider: banner.provider, size: 13)
                            Text(banner.provider.displayName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(surfaceTokens.inkPrimary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(surfaceTokens.statusPill, in: Capsule())

                        Text(banner.kind.kickerTitle)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(accentColor)
                    }

                    Text(banner.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(surfaceTokens.inkPrimary)
                        .lineLimit(1)

                    MeonShimmerText(
                        text: banner.detail,
                        active: banner.kind == .newTask,
                        font: .system(size: 11.5),
                        baseColor: surfaceTokens.inkSecondary,
                        highlightColor: MeonAccent.cyan
                    )
                    .lineLimit(2)
                }

                Spacer(minLength: 6)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(MeonGlassButtonStyle(kind: .circularIcon, usesLiquidGlass: usesLiquidGlass))
                .help("关闭")
            }

            if let req = banner.request {
                if let detail = req.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(surfaceTokens.inkSecondary)
                        .lineLimit(2)
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(surfaceTokens.inputField, in: RoundedRectangle(cornerRadius: MeonRadius.xs, style: .continuous))
                }

                if req.kind == .question {
                    MeonGlassGroup(spacing: 8, usesLiquidGlass: usesLiquidGlass) {
                        HStack(spacing: 8) {
                            Button("打开回复") {
                                onOpenBoard()
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass))

                            Spacer()

                            Button("关闭") {
                                onDismiss()
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                        }
                    }
                } else if req.canInlineRespond {
                    MeonGlassGroup(spacing: 8, usesLiquidGlass: usesLiquidGlass) {
                        HStack(spacing: 8) {
                            Button("允许") {
                                store.respondToRequest(sessionID: banner.sessionID, requestID: req.id, outcome: "allow")
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.adaptiveEmerald(colorScheme)))

                            Button("本会话") {
                                store.respondToRequest(sessionID: banner.sessionID, requestID: req.id, outcome: "allow_session")
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))

                            Button("拒绝") {
                                store.respondToRequest(sessionID: banner.sessionID, requestID: req.id, outcome: "deny")
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.adaptiveCoral(colorScheme)))

                            Spacer()

                            Button("详情") {
                                onOpenBoard()
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [accentColor.opacity(0.85), accentColor.opacity(0.25)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(height: 2.5)

                        Button("查看") {
                            onOpenBoard()
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accentColor.opacity(0.85), accentColor.opacity(0.25)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 2.5)

                    Button("查看") {
                        onOpenBoard()
                    }
                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                }
            }
        }
        .padding(14)
        .frame(width: 400)
        .clipShape(shape)
        .background {
            FloatingAuroraPlate(
                auroraPreset: auroraPreset,
                tokens: surfaceTokens,
                isDark: colorScheme == .dark,
                reduceTransparency: reduceTransparency,
                isSnapshotRender: isSnapshotRender,
                usesLiquidGlass: usesLiquidGlass,
                cornerRadius: 18
            )
        }
        .overlay {
            if usesNativeLiveGlass {
                EmptyView()
            } else if !isClassic {
                MeonLiquidGlassRim(
                    cornerRadius: 18,
                    isDark: colorScheme == .dark,
                    highContrast: contrast == .increased
                )
            } else {
                shape.strokeBorder(
                    LinearGradient(colors: surfaceTokens.windowTopLitStops, startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.75
                )
            }
        }
        .meonShellShadow(
            visible: !usesNativeLiveGlass,
            color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.14),
            radius: 18,
            x: 0,
            y: 8
        )
    }
}

// MARK: - QuotaView-Authentic Task List Popover

struct MeonAgentActivityPopoverView: View {
    @ObservedObject var store: MeonAgentActivityStore
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let usesLiquidGlass: Bool
    let arrow: StackPopupArrowModel
    let onPanelSizeChange: (CGSize) -> Void

    @State private var onlyAttention = false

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

    private var filteredSessions: [AgentSessionItem] {
        if onlyAttention {
            return store.sessions.filter { $0.state.needsAttention }
        }
        return store.sessions
    }

    private var primarySessionID: String? {
        filteredSessions.first(where: { $0.state.isActive || $0.state.needsAttention })?.id
    }

    private var footerStatusSummary: String {
        var parts: [String] = []
        if store.thinkingCount > 0 { parts.append("\(store.thinkingCount) 思考中") }
        if store.workingCount > 0 { parts.append("\(store.workingCount) 工作中") }
        if store.confirmationCount > 0 { parts.append("\(store.confirmationCount) 待确认") }
        if store.errorCount > 0 { parts.append("\(store.errorCount) 异常") }
        if store.completedCount > 0 { parts.append("\(store.completedCount) 已完成") }
        return parts.isEmpty ? "待机" : parts.joined(separator: " · ")
    }

    var body: some View {
        MeonPopoverShell(
            title: "AI 任务",
            subtitle: store.sessions.isEmpty ? nil : footerStatusSummary,
            width: MeonPopoverWidth.wide,
            maxHeight: 590,
            defaultBodyHeight: 160,
            usesLiquidGlass: usesLiquidGlass,
            auroraPreset: store.attentionCount > 0 ? .warningAmber : .substageIndigo,
            arrow: arrow,
            onPanelSizeChange: onPanelSizeChange,
            onRefresh: { store.refreshPassiveSessions() },
            refreshHelp: "刷新会话",
            onOpenSettings: {
                dismissPopover?()
                NotificationCenter.default.post(
                    name: Notification.Name("local.meon.meonbar.openSettingsRequested"),
                    object: SettingsTab.aiProviders.rawValue
                )
            },
            settingsHelp: "AI 工具设置",
            headerAccessory: {
                AnyView(
                    MeonSegmentedPillPicker(
                        options: [(false, "全部"), (true, "待确认")],
                        selection: $onlyAttention,
                        compact: true
                    )
                )
            },
            footer: store.clearableCount > 0 ? {
                AnyView(
                    HStack(spacing: 8) {
                        Text("\(store.sessions.count) 个会话")
                            .font(MeonTypography.meta)
                            .foregroundStyle(surfaceTokens.inkSecondary)

                        Spacer(minLength: 8)

                        Button("清空已完成 (\(store.clearableCount))") {
                            store.clearCompletedSessions()
                        }
                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                    }
                )
            } : nil
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if let notice = store.lastNotice {
                    MeonInsetCard(padding: 10, accentBorder: MeonAccent.adaptiveEmerald(colorScheme).opacity(0.45)) {
                        Text(notice)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(MeonAccent.adaptiveEmerald(colorScheme))
                    }
                }

                if filteredSessions.isEmpty {
                    MeonInsetCard(padding: 16) {
                        HStack(spacing: 12) {
                            MeonActivityOrbView(state: .standby, size: 30)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(onlyAttention ? "暂无待确认任务" : "暂无活跃会话")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(surfaceTokens.inkPrimary)
                                if !onlyAttention {
                                    Text("仅监测运行中、新建或重新运行的会话")
                                        .font(.system(size: 11))
                                        .foregroundStyle(surfaceTokens.inkSecondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                } else {
                    VStack(spacing: 8) {
                        ForEach(filteredSessions) { item in
                            MeonQuotaTaskCard(
                                item: item,
                                isPrimaryProgressCard: item.id == primarySessionID,
                                progressEffect: store.resolvedProgressEffect(for: item.id, config: layoutStore.config),
                                usesLiquidGlass: usesLiquidGlass,
                                onJump: { store.jumpToSession(item) },
                                onRespond: { reqID, outcome, answer in
                                    store.respondToRequest(sessionID: item.id, requestID: reqID, outcome: outcome, answerText: answer)
                                }
                            )
                        }
                    }
                }
            }
        }
    }
}

private struct MeonQuotaTaskCard: View {
    let item: AgentSessionItem
    let isPrimaryProgressCard: Bool
    let progressEffect: MeonTaskProgressEffect
    let usesLiquidGlass: Bool
    let onJump: () -> Void
    let onRespond: (String, String, String?) -> Void

    @State private var replyText = ""
    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var orbState: MeonOrbVisualState {
        MeonOrbVisualState.from(sessionState: item.state)
    }

    private var showsProgressShader: Bool {
        item.state.isActive || item.state.needsAttention
    }

    private var showsLeadingOrb: Bool {
        item.state.isActive || item.state.needsAttention
    }

    private var cardBackgroundFill: Color {
        if item.state == .completed || item.state == .idle {
            return Color(red: 0.065, green: 0.072, blue: 0.102).opacity(isHovered ? 0.88 : 0.82)
        }
        return Color(red: 0.050, green: 0.058, blue: 0.088).opacity(isHovered ? 0.92 : 0.88)
    }

    private var cardBasePlate: Color {
        Color.black.opacity(0.24)
    }

    private var statusColor: Color {
        switch item.state {
        case .thinking: return Color(red: 0.62, green: 0.68, blue: 1.00)
        case .running: return MeonAccent.cyan
        case .completed: return MeonAccent.emerald
        case .waitingApproval, .waitingQuestion: return MeonAccent.amber
        case .compacting: return Color.white.opacity(0.88)
        case .error: return MeonAccent.coral
        case .idle: return Color.white.opacity(0.58)
        }
    }

    var body: some View {
        let primaryInk = Color.white.opacity(0.96)
        let secondaryInk = Color.white.opacity(0.68)
        let shape = RoundedRectangle(cornerRadius: MeonRadius.md, style: .continuous)
        let borderColor: Color = {
            if item.state == .error { return MeonAccent.coral.opacity(0.52) }
            if item.state.needsAttention { return MeonAccent.amber.opacity(0.52) }
            if isHovered { return Color.white.opacity(0.22) }
            return Color.white.opacity(0.12)
        }()

        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    if showsLeadingOrb {
                        MeonActivityOrbView(state: orbState, size: 22)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        // Row 1: Bold Title + Model | Elapsed + Official Icon
                        HStack(spacing: 6) {
                            Text(item.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(primaryInk)
                                .lineLimit(1)

                            Spacer(minLength: 8)

                            HStack(spacing: 6) {
                                if let model = item.model, !model.isEmpty {
                                    Text(model)
                                        .lineLimit(1)
                                        .foregroundStyle(secondaryInk)
                                }

                                if let elapsed = MeonAgentActivityParser.formatSessionElapsed(
                                    startedAt: item.startedAt,
                                    updatedAt: item.updatedAt,
                                    state: item.state
                                ) {
                                    if item.model != nil {
                                        Rectangle()
                                            .fill(Color.white.opacity(0.20))
                                            .frame(width: 1, height: 9)
                                    }
                                    Text(elapsed)
                                        .monospacedDigit()
                                        .foregroundStyle(secondaryInk)
                                }

                                if isHovered {
                                    Image(systemName: "arrow.up.forward.square")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(primaryInk)
                                        .frame(width: 16, height: 16)
                                } else {
                                    MeonProviderBrandIcon(provider: item.provider, size: 16)
                                }
                            }
                            .font(.system(size: 11))
                            .fixedSize(horizontal: true, vertical: false)
                        }

                        // Row 2: Colored Status · Detail Shimmer + [Rate Icon] tok/s | total tok
                        HStack(spacing: 6) {
                            Text(item.state.label)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(statusColor)
                                .fixedSize()

                            if let detail = item.detail, !detail.isEmpty {
                                Text("·")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(secondaryInk)
                                MeonShimmerText(
                                    text: detail,
                                    active: item.state.isActive,
                                    font: .system(size: 11.5),
                                    baseColor: secondaryInk,
                                    highlightColor: MeonAccent.cyan
                                )
                                .lineLimit(1)
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                            } else {
                                Spacer(minLength: 4)
                            }

                            if item.outputRateTokPerSec != nil || (item.totalTokens ?? item.tokensThisTurn ?? 0) > 0 {
                                HStack(spacing: 5) {
                                    if let rate = item.outputRateTokPerSec, rate.isFinite, rate >= 1 {
                                        let safeRate = Int(min(rate, 999_999).rounded())
                                        HStack(spacing: 3) {
                                            Image(systemName: MeonAgentActivityParser.outputRateSymbolName(for: rate))
                                                .font(.system(size: 11))
                                                .foregroundStyle(secondaryInk)
                                            Text("\(safeRate) tok/s")
                                        }
                                        if (item.totalTokens ?? item.tokensThisTurn ?? 0) > 0 {
                                            Rectangle()
                                                .fill(Color.white.opacity(0.20))
                                                .frame(width: 1, height: 9)
                                        }
                                    }
                                    if let tok = item.totalTokens ?? item.tokensThisTurn, tok > 0 {
                                        Text("\(MeonAIQuotaParser.formatTokens(tok)) tok")
                                    }
                                }
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(secondaryInk)
                                .fixedSize(horizontal: true, vertical: false)
                                .layoutPriority(1)
                            }
                        }
                    }
                }

                if !item.subagents.isEmpty {
                    subagentStrip(item.subagents)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onJump()
            }

            if let req = item.pendingRequest {
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 0.5)

                VStack(alignment: .leading, spacing: 8) {
                    Text(req.summary)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(MeonAccent.amber)
                    if let detail = req.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .lineLimit(3)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: MeonRadius.xs, style: .continuous))
                    }

                    if req.canInlineRespond {
                        if req.kind == .approval {
                            MeonGlassGroup(spacing: 8, usesLiquidGlass: usesLiquidGlass) {
                                HStack(spacing: 8) {
                                    Button("允许") {
                                        onRespond(req.id, "allow", nil)
                                    }
                                    .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.emerald))
                                    Button("本会话") {
                                        onRespond(req.id, "allow_session", nil)
                                    }
                                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                                    Button("拒绝") {
                                        onRespond(req.id, "deny", nil)
                                    }
                                    .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass, accentTint: MeonAccent.coral))
                                }
                            }
                        } else {
                            if !req.options.isEmpty {
                                HStack(spacing: 6) {
                                    ForEach(req.options, id: \.self) { opt in
                                        Button(opt) {
                                            onRespond(req.id, "answer", opt)
                                        }
                                        .buttonStyle(MeonGlassButtonStyle(kind: .compactSecondary, usesLiquidGlass: usesLiquidGlass))
                                    }
                                }
                            }
                            HStack(spacing: 8) {
                                TextField("输入回复…", text: $replyText)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 10)
                                    .frame(height: 30)
                                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: MeonRadius.xs, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: MeonRadius.xs, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                                    )
                                Button("发送") {
                                    let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !text.isEmpty else { return }
                                    onRespond(req.id, "answer", text)
                                    replyText = ""
                                }
                                .buttonStyle(MeonGlassButtonStyle(kind: .compactPrimary, usesLiquidGlass: usesLiquidGlass))
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                shape.fill(cardBasePlate)
                shape.fill(cardBackgroundFill)
                if showsProgressShader {
                    MeonTaskProgressBackgroundView(
                        state: item.state,
                        effect: progressEffect,
                        progressFraction: item.state == .thinking ? 0.54 : 0.66
                    )
                    .opacity(0.68)
                }
            }
            .clipShape(shape)
        }
        .overlay(
            shape.strokeBorder(borderColor, lineWidth: item.state.needsAttention ? 0.9 : 0.6)
        )
        .environment(\.colorScheme, .dark)
        .onHover { isHovered = $0 }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isHovered)
    }

    @ViewBuilder
    private func subagentStrip(_ subagents: [AgentSubagentItem]) -> some View {
        let primaryProvider = subagents.first?.provider ?? item.provider
        let tooltip = subagents.map { sub in
            [
                sub.name,
                sub.model.map { "(\($0))" },
                sub.state.label,
                MeonAgentActivityParser.formatSessionElapsed(startedAt: sub.startedAt, updatedAt: sub.updatedAt, state: sub.state),
                sub.detail,
            ]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        }.joined(separator: "\n")

        VStack(alignment: .leading, spacing: 6) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 0.5)

            HStack(spacing: 7) {
                HStack(spacing: 5) {
                    MeonProviderBrandIcon(provider: primaryProvider, size: 13)
                    (Text("\(primaryProvider.displayName) 子 Agent (")
                        + Text("\(subagents.count)")
                            .fontWeight(.semibold)
                            .foregroundColor(Color.white.opacity(0.92))
                        + Text(")"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.58))
                }
                .fixedSize(horizontal: true, vertical: false)

                subagentSummaryText(subagents)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
        .help(tooltip)
    }

    private func subagentSummaryText(_ subagents: [AgentSubagentItem]) -> Text {
        subagents.enumerated().reduce(Text("")) { acc, pair in
            let (idx, sub) = pair
            let sep = idx > 0 ? Text("  ·  ").foregroundColor(Color.white.opacity(0.32)) : Text("")
            let nameText = Text(sub.name)
                .fontWeight(.semibold)
                .foregroundColor(Color.white.opacity(0.88))
            let modelText = (sub.model?.isEmpty == false)
                ? Text(" (\(sub.model!))").foregroundColor(Color.white.opacity(0.48))
                : Text("")
            let stateColor: Color = {
                if sub.state == .completed { return MeonAccent.emerald }
                if sub.state == .error { return MeonAccent.coral }
                if sub.state.needsAttention { return MeonAccent.amber }
                return Color.white.opacity(0.70)
            }()
            let stateText = Text(" \(sub.state.label)").foregroundColor(stateColor)
            let elapsedStr = MeonAgentActivityParser.formatSessionElapsed(
                startedAt: sub.startedAt,
                updatedAt: sub.updatedAt,
                state: sub.state
            )
            let elapsedText = elapsedStr.map {
                Text(" · \($0)").foregroundColor(Color.white.opacity(0.48))
            } ?? Text("")
            return acc + sep + nameText + modelText + stateText + elapsedText
        }
    }
}
