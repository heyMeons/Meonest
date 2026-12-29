import AppKit
import MeonBarGlassBridge
import MeonBarModulesCore
import SwiftUI

private struct MeonPopoverDismissKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

private struct MeonPopoverMaxHeightCapKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

private struct MeonPopoverOuterMarginKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

private struct MeonPopoverUsesFixedBottomStageKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var meonPopoverDismiss: (() -> Void)? {
        get { self[MeonPopoverDismissKey.self] }
        set { self[MeonPopoverDismissKey.self] = newValue }
    }

    var meonPopoverMaxHeightCap: CGFloat? {
        get { self[MeonPopoverMaxHeightCapKey.self] }
        set { self[MeonPopoverMaxHeightCapKey.self] = newValue }
    }

    var meonPopoverOuterMargin: CGFloat? {
        get { self[MeonPopoverOuterMarginKey.self] }
        set { self[MeonPopoverOuterMarginKey.self] = newValue }
    }

    var meonPopoverUsesFixedBottomStage: Bool {
        get { self[MeonPopoverUsesFixedBottomStageKey.self] }
        set { self[MeonPopoverUsesFixedBottomStageKey.self] = newValue }
    }
}

struct MeonPopoverShell<Content: View>: View {
    let title: String
    let subtitle: String?
    let width: CGFloat
    let maxHeight: CGFloat
    let defaultBodyHeight: CGFloat
    let usesLiquidGlass: Bool
    let auroraPreset: MeonAuroraPreset
    let arrow: StackPopupArrowModel
    let onPanelSizeChange: (CGSize) -> Void
    let onRefresh: (() -> Void)?
    let isRefreshing: Bool
    let refreshHelp: String
    let onOpenSettings: (() -> Void)?
    let settingsHelp: String
    @ViewBuilder let headerAccessory: () -> AnyView
    let footer: (() -> AnyView)?
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.meonPopoverDismiss) private var dismissAction
    @Environment(\.meonPopoverMaxHeightCap) private var maxHeightCap
    @Environment(\.meonPopoverOuterMargin) private var outerMarginOverride
    @Environment(\.meonPopoverUsesFixedBottomStage) private var usesFixedBottomStage
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @Environment(\.meonSurfacePreferences) private var surfacePrefs
    private typealias Metrics = StackPopupMetrics

    private var fixedHeaderHeight: CGFloat { 48 }
    private var fixedFooterHeight: CGFloat { 44 }

    @State private var measuredBodyHeight: CGFloat = 0
    @State private var reportedPlateSize: CGSize = .zero
    @State private var activeRevealCount: Int = 0
    @State private var didSettleInitialHeight: Bool = false

    init(
        title: String,
        subtitle: String? = nil,
        width: CGFloat = MeonPopoverWidth.standard,
        maxHeight: CGFloat = 540,
        defaultBodyHeight: CGFloat = 320,
        usesLiquidGlass: Bool,
        auroraPreset: MeonAuroraPreset = .brandBlue,
        arrow: StackPopupArrowModel,
        onPanelSizeChange: @escaping (CGSize) -> Void,
        onRefresh: (() -> Void)? = nil,
        isRefreshing: Bool = false,
        refreshHelp: String = "立即刷新",
        onOpenSettings: (() -> Void)? = nil,
        settingsHelp: String = "打开设置",
        @ViewBuilder headerAccessory: @escaping () -> AnyView = { AnyView(EmptyView()) },
        footer: (() -> AnyView)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.width = width
        self.maxHeight = maxHeight
        self.defaultBodyHeight = defaultBodyHeight
        self.usesLiquidGlass = usesLiquidGlass
        self.auroraPreset = auroraPreset
        self.arrow = arrow
        self.onPanelSizeChange = onPanelSizeChange
        self.onRefresh = onRefresh
        self.isRefreshing = isRefreshing
        self.refreshHelp = refreshHelp
        self.onOpenSettings = onOpenSettings
        self.settingsHelp = settingsHelp
        self.headerAccessory = headerAccessory
        self.footer = footer
        self.content = content
    }

    private var effectiveMaxHeight: CGFloat {
        maxHeightCap.map { min(maxHeight, $0) } ?? maxHeight
    }

    private var effectiveOuterMargin: CGFloat {
        outerMarginOverride ?? Metrics.panelMargin
    }

    var body: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
        let shellShape = RoundedRectangle(cornerRadius: MeonRadius.xxxl, style: .continuous)
        let headerH: CGFloat = fixedHeaderHeight
        let footerH: CGFloat = footer == nil ? 0 : fixedFooterHeight
        let dividerH: CGFloat = footer == nil ? 1 : 2
        let bodyBudget = max(160, effectiveMaxHeight - headerH - footerH - dividerH)
        let snappedBody: CGFloat = measuredBodyHeight > 1
            ? min((measuredBodyHeight * 2).rounded() / 2, bodyBudget)
            : min(defaultBodyHeight, bodyBudget)
        let needsScroll = measuredBodyHeight > bodyBudget + 0.5
        let plateSize = CGSize(
            width: ceil(width),
            height: min(effectiveMaxHeight, headerH + snappedBody + footerH + dividerH)
        )

        let isClassic = !usesLiquidGlass || surfacePrefs.material == .classic || reduceTransparency
        let usesNativeLiveGlass: Bool = {
            if #available(macOS 26.0, *), !isClassic, !isSnapshotRender { return true }
            return false
        }()
        let cardView = VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MeonSpace.s2) {
                HStack(alignment: .firstTextBaseline, spacing: MeonSpace.s2) {
                    Text(title)
                        .font(MeonTypography.popoverTitle)
                        .tracking(-0.15)
                        .foregroundStyle(tokens.inkPrimary)
                        .fixedSize()
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(MeonTypography.meta)
                            .foregroundStyle(tokens.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                MeonGlassGroup(spacing: 6, usesLiquidGlass: usesLiquidGlass) {
                    HStack(spacing: 6) {
                        headerAccessory()
                        if let onRefresh {
                            Button(action: onRefresh) {
                                if isRefreshing {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .circularIcon, usesLiquidGlass: usesLiquidGlass))
                            .disabled(isRefreshing)
                            .help(refreshHelp)
                        }
                        if let onOpenSettings {
                            Button(action: onOpenSettings) {
                                Image(systemName: "gearshape")
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .circularIcon, usesLiquidGlass: usesLiquidGlass))
                            .help(settingsHelp)
                        }
                        if let dismissAction {
                            Button(action: dismissAction) {
                                Image(systemName: "xmark")
                            }
                            .buttonStyle(MeonGlassButtonStyle(kind: .circularIcon, usesLiquidGlass: usesLiquidGlass))
                            .contentShape(Circle())
                            .help("收起 (Esc)")
                        }
                    }
                }
                .fixedSize()
            }
            .padding(.horizontal, MeonSpace.s4)
            .frame(height: fixedHeaderHeight)

            MeonHairlineDivider(horizontalInset: MeonSpace.s4)

            ScrollView(.vertical, showsIndicators: false) {
                content()
                    .padding(.horizontal, MeonSpace.s4)
                    .padding(.vertical, MeonSpace.s3)
                    .frame(width: width, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: MeonPopoverBodyHeightKey.self,
                                value: (geo.size.height * 2).rounded() / 2
                            )
                        }
                    )
            }
            .fixedSize(horizontal: false, vertical: !needsScroll)
            .frame(width: width)
            .frame(maxHeight: needsScroll ? bodyBudget : nil, alignment: .topLeading)
            .clipped()
            .mask {
                if needsScroll {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(
                            colors: [.black, .black.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 16)
                    }
                } else {
                    Color.black
                }
            }
            .scrollDisabled(!needsScroll)
            .onPreferenceChange(MeonPopoverActiveRevealCountKey.self) { count in
                activeRevealCount = count
            }
            .onPreferenceChange(MeonPopoverBodyHeightKey.self) { next in
                let aligned = (next * 2).rounded() / 2
                guard aligned > 1, abs(aligned - measuredBodyHeight) >= 0.5 else { return }
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    measuredBodyHeight = aligned
                }
            }

            if let footer {
                MeonHairlineDivider(horizontalInset: MeonSpace.s4)
                footer()
                    .padding(.horizontal, MeonSpace.s4)
                    .frame(height: fixedFooterHeight)
            }
        }
        .frame(width: width, alignment: .topLeading)
        .clipShape(shellShape)
        .background {
            FloatingAuroraPlate(
                auroraPreset: auroraPreset,
                tokens: tokens,
                isDark: colorScheme == .dark,
                reduceTransparency: reduceTransparency,
                isSnapshotRender: isSnapshotRender,
                usesLiquidGlass: usesLiquidGlass,
                cornerRadius: MeonRadius.xxxl
            )
        }
        .overlay {
            if usesNativeLiveGlass {
                EmptyView()
            } else if !isClassic {
                MeonLiquidGlassRim(
                    cornerRadius: MeonRadius.xxxl,
                    isDark: colorScheme == .dark,
                    highContrast: contrast == .increased
                )
            } else {
                shellShape.strokeBorder(
                    LinearGradient(
                        colors: tokens.windowTopLitStops,
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            }
        }
        .meonShellShadow(
            visible: !usesNativeLiveGlass,
            color: colorScheme == .dark ? Color.black.opacity(0.36) : Color.black.opacity(0.14),
            radius: 20,
            x: 0,
            y: 10
        )
        .onAppear {
            reportPlateSizeIfNeeded(plateSize)
            if !didSettleInitialHeight && !isSnapshotRender {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    didSettleInitialHeight = true
                }
            }
        }
        .onChange(of: plateSize) { _, next in
            reportPlateSizeIfNeeded(next)
        }
        .padding(.bottom, Metrics.arrowHeight)
        .padding(effectiveOuterMargin)

        if usesFixedBottomStage && !isSnapshotRender {
            let stageWidth = ceil(width) + 2 * effectiveOuterMargin
            let stageHeight = ceil(effectiveMaxHeight) + Metrics.arrowHeight + 2 * effectiveOuterMargin
            cardView
                .frame(width: stageWidth, height: stageHeight, alignment: .bottom)
        } else {
            cardView
        }
    }

    private func reportPlateSizeIfNeeded(_ plateSize: CGSize) {
        guard plateSize.width > 0, plateSize.height > 0 else { return }
        if abs(plateSize.height - reportedPlateSize.height) > 0.5 || abs(plateSize.width - reportedPlateSize.width) > 0.5 {
            reportedPlateSize = plateSize
            onPanelSizeChange(Metrics.panelSize(forPlate: plateSize))
        }
    }
}

extension View {
    /// Attaches nothing at all when `visible == false` — even `.shadow(color: .clear, radius: 0)` installs an
    /// offscreen `CAFilter` group in SwiftUI that disrupts `CABackdropLayer` sampling on macOS 26.
    @ViewBuilder
    func meonShellShadow(
        visible: Bool,
        color: Color,
        radius: CGFloat,
        x: CGFloat = 0,
        y: CGFloat = 0
    ) -> some View {
        if visible {
            shadow(color: color, radius: radius, x: x, y: y)
        } else {
            self
        }
    }
}

private struct MeonPopoverBodyHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

struct FloatingAuroraPlate: View {
    let auroraPreset: MeonAuroraPreset
    let tokens: MeonSurfaceTokens
    let isDark: Bool
    let reduceTransparency: Bool
    let isSnapshotRender: Bool
    var usesLiquidGlass: Bool = true
    var cornerRadius: CGFloat = MeonRadius.xxxl

    @Environment(\.meonSurfacePreferences) private var surfacePrefs

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isClassic = !usesLiquidGlass || surfacePrefs.material == .classic || reduceTransparency
        // glassDegree (0.2...0.8): higher degree = clearer crystal lensing; lower = deeper optical diffusion
        let degreeNorm = max(0.0, min(1.0, (surfacePrefs.glassDegree - 0.2) / 0.6))
        // glassTint (0.0...0.55): higher tint = stronger internal glass tint (below specular rim & refraction)
        let tintNorm = max(0.0, min(1.0, surfacePrefs.glassTint / 0.55))
        let blurRadius = 2.2 + (1.0 - degreeNorm) * 4.2 // 2.2pt crystal-liquid lensing <-> 6.4pt deep glass
        let darkTintAlpha = 0.14 + (1.0 - degreeNorm) * 0.12 + tintNorm * 0.22 // 0.14...0.48 (~0.36 at clear+maxTint)
        let lightTintAlpha = 0.06 + (1.0 - degreeNorm) * 0.10 + tintNorm * 0.14 // 0.06...0.30

        Group {
            if !isClassic {
                if #available(macOS 26.0, *), !isSnapshotRender {
                    // Use AppKit's native `NSGlassEffectView` (Dock variant 3 + curved -29.88 optical lensing +
                    // diagonal -25° CASDFKeyFillHighlightEffect + active window-state lock).
                    // NOTE: SwiftUI's `.glassEffect(.regular.tint(...))` renders a flat muddy slab with a
                    // detached outer black wireframe outline on macOS 26.5 — never use `.regular.tint` here.
                    MeonNativeLiquidGlassPlate(
                        cornerRadius: cornerRadius,
                        isDark: isDark,
                        blurRadius: blurRadius,
                        tintAlpha: isDark ? darkTintAlpha : lightTintAlpha
                    )
                } else if !isSnapshotRender {
                    AuroraHUDBlurView(isDark: isDark)
                        .clipShape(shape)
                } else {
                    // Offscreen `cacheDisplay` cannot sample GPU CABackdropLayer; simulate genuine
                    // translucent Liquid Glass refraction + diagonal caustic sheen over the stage backdrop.
                    let snapshotAlpha = isDark
                        ? (0.44 + darkTintAlpha * 0.40)
                        : (0.54 + lightTintAlpha * 0.34)
                    ZStack {
                        shape.fill(
                            isDark
                                ? Color(red: 0.070, green: 0.082, blue: 0.115).opacity(snapshotAlpha)
                                : Color(red: 0.965, green: 0.975, blue: 0.995).opacity(snapshotAlpha)
                        )
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(isDark ? 0.13 : 0.42), location: 0.0),
                                    .init(color: Color.white.opacity(isDark ? 0.03 : 0.10), location: 0.42),
                                    .init(color: Color.clear, location: 0.72),
                                    .init(color: Color.white.opacity(isDark ? 0.045 : 0.18), location: 1.0),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
            } else {
                shape.fill(
                    isDark
                        ? Color(red: 0.085, green: 0.092, blue: 0.112)
                        : Color(red: 0.96, green: 0.965, blue: 0.98)
                )
            }
        }
        .allowsHitTesting(false)
    }
}

@available(macOS 26.0, *)
private final class MeonActiveGlassEffectView: NSGlassEffectView {
    private var windowObservers: [NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeObservers()
        guard let window else { return }
        DispatchQueue.main.async { [weak self] in self?.refreshActiveState() }
        let names: [Notification.Name] = [
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSApplication.didBecomeActiveNotification,
            NSApplication.didResignActiveNotification,
        ]
        for name in names {
            let obj: Any? = (name == NSApplication.didBecomeActiveNotification || name == NSApplication.didResignActiveNotification) ? nil : window
            let token = NotificationCenter.default.addObserver(forName: name, object: obj, queue: .main) { [weak self] _ in
                self?.refreshActiveState()
            }
            windowObservers.append(token)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func refreshActiveState() {
        _ = TEDockGlassRefreshWindowState(self)
    }

    private func removeObservers() {
        for token in windowObservers {
            NotificationCenter.default.removeObserver(token)
        }
        windowObservers.removeAll()
    }

    deinit {
        removeObservers()
    }
}

@available(macOS 26.0, *)
private struct MeonNativeLiquidGlassPlate: NSViewRepresentable {
    let cornerRadius: CGFloat
    let isDark: Bool
    let blurRadius: Double
    let tintAlpha: Double

    func makeCoordinator() -> MeonPopoverGlassFilterObserver {
        MeonPopoverGlassFilterObserver()
    }

    func makeNSView(context: Context) -> MeonActiveGlassEffectView {
        let view = MeonActiveGlassEffectView()
        view.contentView = NSView()
        apply(to: view)
        context.coordinator.attach(to: view, blurRadius: blurRadius)
        return view
    }

    func updateNSView(_ view: MeonActiveGlassEffectView, context: Context) {
        apply(to: view)
        context.coordinator.attach(to: view, blurRadius: blurRadius)
    }

    static func dismantleNSView(_ view: MeonActiveGlassEffectView, coordinator: MeonPopoverGlassFilterObserver) {
        coordinator.stop()
    }

    private func apply(to view: MeonActiveGlassEffectView) {
        view.cornerRadius = cornerRadius
        let targetAppearance: NSAppearance.Name = isDark ? .darkAqua : .aqua
        if view.appearance?.name != targetAppearance {
            view.appearance = NSAppearance(named: targetAppearance)
        }
        if TEDockGlassSupportsSystemVariant() {
            _ = TEDockGlassSetSystemVariant(view, DockLiquidGlassConfiguration.dockSystemVariant)
        } else {
            view.style = .clear
        }
        if tintAlpha > 0.005 {
            view.tintColor = isDark
                ? NSColor(calibratedRed: 0.04, green: 0.048, blue: 0.072, alpha: tintAlpha)
                : NSColor(calibratedWhite: 0.98, alpha: tintAlpha)
        } else {
            view.tintColor = nil
        }
        view.refreshActiveState()
    }
}

private final class MeonPopoverGlassFilterObserver {
    private weak var view: NSView?
    private var viewObservation: NSKeyValueObservation?
    private var layerObservations: [ObjectIdentifier: [NSKeyValueObservation]] = [:]
    private var effectObservations: [ObjectIdentifier: NSObject] = [:]
    private var refreshScheduled = false
    private var blurRadius: Double = 3.0

    func attach(to view: NSView, blurRadius: Double) {
        if self.view !== view {
            stop()
            self.view = view
            viewObservation = view.observe(\.layer) { [weak self] _, _ in self?.scheduleRefresh() }
        }
        self.blurRadius = blurRadius
        scheduleRefresh()
    }

    func stop() {
        view = nil
        viewObservation = nil
        layerObservations.removeAll()
        effectObservations.removeAll()
    }

    private func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshScheduled = false
            self.refresh()
        }
    }

    private func refresh() {
        guard let root = view?.layer else {
            layerObservations.removeAll()
            effectObservations.removeAll()
            return
        }
        var pending = [root]
        var seen = Set<ObjectIdentifier>()
        while let layer = pending.popLast() {
            let id = ObjectIdentifier(layer)
            guard seen.insert(id).inserted else { continue }
            if layerObservations[id] == nil {
                layerObservations[id] = [
                    layer.observe(\.sublayers) { [weak self] _, _ in self?.scheduleRefresh() },
                    layer.observe(\.filters) { [weak self] _, _ in self?.scheduleRefresh() }
                ]
            }
            _ = TEDockGlassSetRefraction(
                layer,
                DockLiquidGlassConfiguration.dockInnerRefractionHeight,
                DockLiquidGlassConfiguration.dockInnerRefractionAmount
            )
            _ = TEDockGlassSetBlurRadius(layer, blurRadius)
            if effectObservations[id] == nil {
                effectObservations[id] = TEDockGlassObserveEffect(layer) { [weak self] in
                    self?.scheduleRefresh()
                }
            }
            _ = TEDockGlassSetHighlight(
                layer,
                DockLiquidGlassConfiguration.diagonalKeyAngle,
                DockLiquidGlassConfiguration.diagonalFillAngle,
                nil
            )
            pending.append(contentsOf: layer.sublayers ?? [])
        }
        layerObservations = layerObservations.filter { seen.contains($0.key) }
        effectObservations = effectObservations.filter { seen.contains($0.key) }
    }
}

private struct AuroraHUDBlurView: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = isDark ? .hudWindow : .popover
        view.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        let mat: NSVisualEffectView.Material = isDark ? .hudWindow : .popover
        if view.material != mat { view.material = mat }
        let appName: NSAppearance.Name = isDark ? .darkAqua : .aqua
        if view.appearance?.name != appName {
            view.appearance = NSAppearance(named: appName)
        }
    }
}

struct MeonCapsuleSurface<Content: View>: View {
    let dockScale: CGFloat
    let usesLiquidGlass: Bool
    var accentTint: Color? = nil
    var isEmphasized: Bool = false
    var isHovered: Bool = false
    let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    var body: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
        let active = isEmphasized || isHovered
        let cornerRadius = 13 * dockScale
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        let fillColor: Color = {
            if let accentTint {
                return accentTint.opacity(active ? (colorScheme == .dark ? 0.24 : 0.18) : (colorScheme == .dark ? 0.14 : 0.10))
            }
            return active ? tokens.capsuleHoverFill : tokens.capsuleIdleFill
        }()

        let rimGradient = LinearGradient(
            colors: accentTint.map { tint in
                [tint.opacity(active ? 0.55 : 0.36), tint.opacity(0.08)]
            } ?? tokens.capsuleIdleRim,
            startPoint: .top,
            endPoint: .bottom
        )

        let baseCapsule = content()
            .meonGlassTextShadow(colorScheme: colorScheme, enabled: usesLiquidGlass && !reduceTransparency)
            .padding(.horizontal, 10 * dockScale)
            .frame(height: 38 * dockScale)

        Group {
            if #available(macOS 26.0, *), usesLiquidGlass, !reduceTransparency, !isSnapshotRender, active {
                baseCapsule
                    .glassEffect(.clear.tint(fillColor).interactive(true), in: shape)
                    .materialActiveAppearance(.active)
                    .environment(\.appearsActive, true)
            } else {
                baseCapsule
                    .background(shape.fill(fillColor))
                    .overlay(
                        shape.strokeBorder(rimGradient, lineWidth: 0.5)
                    )
            }
        }
        .contentShape(shape)
        .animation(reduceMotion ? nil : MeonMotion.hoverMicro, value: active)
    }
}

struct MeonStatusDot: View {
    let color: Color
    var size: CGFloat = 6.5
    var pulse: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    var body: some View {
        let animates = pulse && !reduceMotion && !isSnapshotRender
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .shadow(color: color.opacity(0.55), radius: 2.5)
            .overlay {
                if animates {
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                        let progress = context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: 1.4) / 1.4
                        Circle()
                            .stroke(color.opacity(0.45 * (1.0 - progress)), lineWidth: 1.5)
                            .scaleEffect(1.0 + 0.85 * progress)
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}

struct MeonZoneDivider: View {
    let dockScale: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let midColor = colorScheme == .dark ? Color.white.opacity(0.22) : Color.black.opacity(0.16)
        LinearGradient(
            colors: [.clear, midColor, .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(width: 0.75, height: 22 * dockScale)
        .padding(.horizontal, 2 * dockScale)
        .allowsHitTesting(false)
    }
}
