import AppKit
import MeonBarModulesCore
import SwiftUI

private struct DockWaveMagnificationActiveKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var dockWaveMagnificationActive: Bool {
        get { self[DockWaveMagnificationActiveKey.self] }
        set { self[DockWaveMagnificationActiveKey.self] = newValue }
    }
}

@MainActor
final class DockWaveMagnificationDriver: ObservableObject {
    struct WaveRenderState: Equatable {
        var pointerLocalX: CGFloat?
        var isInsideBar: Bool
        var wavePresence: CGFloat
        var leftExpansion: CGFloat
        var rightExpansion: CGFloat
        var totalExpansion: CGFloat

        static let idle = WaveRenderState(
            pointerLocalX: nil,
            isInsideBar: false,
            wavePresence: 0,
            leftExpansion: 0,
            rightExpansion: 0,
            totalExpansion: 0
        )
    }

    /// Single atomic `@Published` state snapshot so every icon's `scale` / `offsetX` and the Liquid Glass
    /// backdrop's `leftExpansion` / `rightExpansion` commit together in one Core Animation transaction.
    @Published private(set) var state = WaveRenderState.idle

    var pointerLocalX: CGFloat? { state.pointerLocalX }
    var isInsideBar: Bool { state.isInsideBar }
    var wavePresence: CGFloat { state.wavePresence }
    var currentLeftExpansion: CGFloat { state.leftExpansion }
    var currentRightExpansion: CGFloat { state.rightExpansion }
    var currentTotalExpansion: CGFloat { state.totalExpansion }

    private(set) var lastPointerLocalX: CGFloat?
    private(set) var orderedKeys: [String] = []
    private(set) var restCenters: [CGFloat] = []
    private(set) var restWidths: [CGFloat] = []
    private(set) var dividerRestCenters: [String: CGFloat] = [:]
    private(set) var indexByKey: [String: Int] = [:]

    /// Un-magnified visible Dock plate screen rect (`PanelCoordinator` writes this on every rest layout).
    var restPlateScreenRect: CGRect = .zero
    /// Live expansion hook (`(leftExtra, rightExtra)` in points) used ONLY to slide the trailing Drawer capsule
    /// clear of the expanded glass bar while keeping `dockPanel` itself 100% motionless.
    var onExpansionChange: ((CGFloat, CGFloat) -> Void)?

    private var baseIconSizeForEnvelope: CGFloat = 40
    private var maxIconSizeForEnvelope: CGFloat = 56
    private var waveEnabledForEnvelope = false
    private var presenceVelocity: CGFloat = 0
    private var envelopeTimer: Timer?
    private var lastEnvelopeTickTime: CFTimeInterval = 0
    private var lastEmittedLeft: CGFloat = 0
    private var lastEmittedRight: CGFloat = 0

    private struct CacheSignature: Equatable {
        let pointerDecimillipoints: Int
        let baseMillipoints: Int
        let maxMillipoints: Int
        let strengthDecimilli: Int
        let count: Int
    }

    private var cachedSignature: CacheSignature?
    private var cachedExpansion: DockWaveStripExpansion = .zero

    func configureWaveParameters(baseIconSize: CGFloat, maxIconSize: CGFloat, enabled: Bool) {
        let changed = abs(baseIconSize - baseIconSizeForEnvelope) > 0.05
            || abs(maxIconSize - maxIconSizeForEnvelope) > 0.05
            || enabled != waveEnabledForEnvelope
        baseIconSizeForEnvelope = baseIconSize
        maxIconSizeForEnvelope = maxIconSize
        waveEnabledForEnvelope = enabled
        if !enabled && (state.wavePresence > 0 || state.totalExpansion > 0) {
            stopEnvelopeTimer()
            presenceVelocity = 0
            commitState(pointerX: nil, inside: false, presence: 0)
        } else if changed && (state.isInsideBar || state.wavePresence > 0.001) {
            commitState(pointerX: state.pointerLocalX, inside: state.isInsideBar, presence: state.wavePresence)
        }
    }

    func updateRestGeometry(from hoverFrames: [String: CGRect]) {
        // Freeze rest geometry while the wave is actively expanded so transient preference updates
        // never contaminate the un-magnified baseline centers.
        if state.isInsideBar || state.wavePresence > 0.01, !orderedKeys.isEmpty {
            return
        }

        var dividers: [String: CGFloat] = [:]
        let items: [(key: String, midX: CGFloat, width: CGFloat)] = hoverFrames.compactMap { key, rect in
            guard rect.width > 0.5, rect.height > 1 else { return nil }
            if key.hasPrefix("zone-divider-") || key.hasPrefix("meon-divider-") {
                dividers[key] = rect.midX
                return nil
            }
            guard rect.width > 2 else { return nil }
            return (key, rect.midX, rect.width)
        }
        .sorted { lhs, rhs in
            if abs(lhs.midX - rhs.midX) > 0.01 { return lhs.midX < rhs.midX }
            return lhs.key < rhs.key
        }

        let newKeys = items.map(\.key)
        let newCenters = items.map(\.midX)
        let newWidths = items.map(\.width)

        var geometryChanged = newKeys != orderedKeys || dividers.count != dividerRestCenters.count
        if !geometryChanged {
            for i in newCenters.indices {
                if abs(newCenters[i] - restCenters[i]) > 0.25 || abs(newWidths[i] - restWidths[i]) > 0.25 {
                    geometryChanged = true
                    break
                }
            }
        }
        if !geometryChanged {
            for (k, mid) in dividers {
                if let old = dividerRestCenters[k], abs(old - mid) <= 0.25 { continue }
                geometryChanged = true
                break
            }
        }
        guard geometryChanged else { return }

        orderedKeys = newKeys
        restCenters = newCenters
        restWidths = newWidths
        dividerRestCenters = dividers
        var map: [String: Int] = [:]
        map.reserveCapacity(newKeys.count)
        for (idx, k) in newKeys.enumerated() {
            map[k] = idx
        }
        indexByKey = map
        cachedSignature = nil
    }

    func updatePointer(localX: CGFloat?, active: Bool, reduceMotion: Bool = false) {
        if active, let x = localX, x.isFinite {
            lastPointerLocalX = x
            let movedEnough = state.pointerLocalX.map { abs($0 - x) >= 0.05 } ?? true
            let nextPointer = movedEnough ? x : (state.pointerLocalX ?? x)
            let enteredNow = !state.isInsideBar

            if reduceMotion {
                stopEnvelopeTimer()
                presenceVelocity = 0
                commitState(pointerX: nextPointer, inside: true, presence: 1.0)
            } else {
                if state.wavePresence < 0.999 || envelopeTimer != nil || enteredNow {
                    startEnvelopeSpring()
                }
                if movedEnough || enteredNow {
                    commitState(pointerX: nextPointer, inside: true, presence: state.wavePresence)
                }
            }
        } else {
            let exitedNow = state.isInsideBar
            if reduceMotion {
                stopEnvelopeTimer()
                presenceVelocity = 0
                commitState(pointerX: nil, inside: false, presence: 0)
            } else if exitedNow || state.wavePresence > 0.001 {
                if exitedNow {
                    commitState(pointerX: nil, inside: false, presence: state.wavePresence)
                }
                startEnvelopeSpring()
            }
        }
    }

    private func startEnvelopeSpring() {
        guard envelopeTimer == nil else { return }
        lastEnvelopeTickTime = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stepEnvelopeSpring()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        envelopeTimer = timer
    }

    private func stopEnvelopeTimer() {
        envelopeTimer?.invalidate()
        envelopeTimer = nil
    }

    private func stepEnvelopeSpring() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(max(now - lastEnvelopeTickTime, 1.0 / 240.0), 1.0 / 30.0))
        lastEnvelopeTickTime = now

        let target: CGFloat = (state.isInsideBar && waveEnabledForEnvelope) ? 1.0 : 0.0
        // Critically damped (zeta = 1.0): silky smooth rise & collapse with zero bounce overshoot.
        let omega: CGFloat = target > state.wavePresence ? 28.0 : 34.0
        let zeta: CGFloat = 1.0
        let displacement = state.wavePresence - target
        let accel = -omega * omega * displacement - 2.0 * zeta * omega * presenceVelocity
        presenceVelocity += accel * dt
        let next = min(1.0, max(0.0, state.wavePresence + presenceVelocity * dt))

        if abs(next - target) < 0.002 && abs(presenceVelocity) < 0.015 {
            presenceVelocity = 0
            stopEnvelopeTimer()
            commitState(pointerX: state.pointerLocalX, inside: state.isInsideBar, presence: target)
            return
        }

        commitState(pointerX: state.pointerLocalX, inside: state.isInsideBar, presence: next)
    }

    private func evaluateCurrent(
        pointerX: CGFloat?,
        baseIconSize: CGFloat,
        maxIconSize: CGFloat,
        waveStrength: CGFloat
    ) -> DockWaveStripExpansion {
        let clampedStrength = min(max(waveStrength, 0), 1)
        guard !restCenters.isEmpty,
              let x = pointerX ?? (clampedStrength > 0.001 ? lastPointerLocalX : nil),
              clampedStrength > 0.001,
              maxIconSize > baseIconSize + 0.25 else {
            return .zero
        }

        let sig = CacheSignature(
            pointerDecimillipoints: Int((x * 1000).rounded()),
            baseMillipoints: Int((baseIconSize * 100).rounded()),
            maxMillipoints: Int((maxIconSize * 100).rounded()),
            strengthDecimilli: Int((clampedStrength * 10000).rounded()),
            count: restCenters.count
        )
        if cachedSignature != sig {
            cachedExpansion = DockWaveMagnificationMath.evaluateExpandingStrip(
                pointerX: x,
                restCenters: restCenters,
                restWidths: restWidths,
                baseIconSize: baseIconSize,
                maxIconSize: maxIconSize,
                waveStrength: clampedStrength
            )
            cachedSignature = sig
        }
        return cachedExpansion
    }

    private func commitState(pointerX: CGFloat?, inside: Bool, presence: CGFloat) {
        let clampedPresence = min(max(presence, 0), 1)
        let exp: DockWaveStripExpansion = waveEnabledForEnvelope
            ? evaluateCurrent(
                pointerX: pointerX,
                baseIconSize: baseIconSizeForEnvelope,
                maxIconSize: maxIconSizeForEnvelope,
                waveStrength: clampedPresence
            )
            : .zero

        let nextState = WaveRenderState(
            pointerLocalX: pointerX,
            isInsideBar: inside,
            wavePresence: clampedPresence,
            leftExpansion: exp.leftExpansion,
            rightExpansion: exp.rightExpansion,
            totalExpansion: exp.totalExpansion
        )
        if state != nextState {
            state = nextState
        }
        if abs(exp.leftExpansion - lastEmittedLeft) > 0.05
            || abs(exp.rightExpansion - lastEmittedRight) > 0.05 {
            lastEmittedLeft = exp.leftExpansion
            lastEmittedRight = exp.rightExpansion
            onExpansionChange?(exp.leftExpansion, exp.rightExpansion)
        }
    }

    /// Stationary-window cursor-fixed-point pose (`offsetX == 0` under the cursor, negative to the left,
    /// positive to the right) so `dockPanel` never needs to move its `NSWindow` frame during hover.
    func pose(
        for key: String,
        baseIconSize: CGFloat,
        maxIconSize: CGFloat,
        waveStrength: CGFloat
    ) -> DockWaveItemPose {
        guard let idx = indexByKey[key], idx < restCenters.count else {
            return .identity
        }
        let exp = evaluateCurrent(
            pointerX: state.pointerLocalX,
            baseIconSize: baseIconSize,
            maxIconSize: maxIconSize,
            waveStrength: waveStrength
        )
        guard idx < exp.poses.count else { return .identity }
        let raw = exp.poses[idx]
        return DockWaveItemPose(scale: raw.scale, offsetX: raw.offsetX - exp.leftExpansion)
    }

    func dividerOffset(
        for key: String,
        baseIconSize: CGFloat,
        maxIconSize: CGFloat,
        waveStrength: CGFloat
    ) -> CGFloat {
        guard let restX = dividerRestCenters[key] else { return 0 }
        let exp = evaluateCurrent(
            pointerX: state.pointerLocalX,
            baseIconSize: baseIconSize,
            maxIconSize: maxIconSize,
            waveStrength: waveStrength
        )
        return exp.cumulativeOffset(at: restX) - exp.leftExpansion
    }
}

private struct DockWaveMagnificationContainerModifier: ViewModifier {
    let itemKey: String
    @ObservedObject var driver: DockWaveMagnificationDriver
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isDragCarrierSnapshot) private var isDragCarrierSnapshot

    func body(content: Content) -> some View {
        let cfg = layoutStore.config
        let baseIconSize = ChipPillMetrics.cardWidth * dockScale
        let maxAllowed = baseIconSize + 28.0 * dockScale
        let maxIconSize = min(maxAllowed, max(baseIconSize, CGFloat(cfg.hoverMaxIconSize)))
        let enabled = !reduceMotion
            && !isDragCarrierSnapshot
            && cfg.hoverMagnificationEnabled
            && maxIconSize > baseIconSize + 0.25

        let pose: DockWaveItemPose = enabled
            ? driver.pose(
                for: itemKey,
                baseIconSize: baseIconSize,
                maxIconSize: maxIconSize,
                waveStrength: min(max(driver.wavePresence, 0), 1)
            )
            : .identity

        content
            .scaleEffect(
                pose.scale,
                anchor: UnitPoint(x: 0.5, y: ChipPillMetrics.visibleIconBottomFraction)
            )
            .offset(x: pose.offsetX)
            .zIndex(pose.scale > 1.002 ? Double(pose.scale) : 0)
    }
}

private struct DockWaveDividerOffsetModifier: ViewModifier {
    let dividerKey: String
    @ObservedObject var driver: DockWaveMagnificationDriver
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isDragCarrierSnapshot) private var isDragCarrierSnapshot

    func body(content: Content) -> some View {
        let cfg = layoutStore.config
        let baseIconSize = ChipPillMetrics.cardWidth * dockScale
        let maxAllowed = baseIconSize + 28.0 * dockScale
        let maxIconSize = min(maxAllowed, max(baseIconSize, CGFloat(cfg.hoverMaxIconSize)))
        let enabled = !reduceMotion
            && !isDragCarrierSnapshot
            && cfg.hoverMagnificationEnabled
            && maxIconSize > baseIconSize + 0.25

        let dx: CGFloat = enabled
            ? driver.dividerOffset(
                for: dividerKey,
                baseIconSize: baseIconSize,
                maxIconSize: maxIconSize,
                waveStrength: min(max(driver.wavePresence, 0), 1)
            )
            : 0

        content.offset(x: dx)
    }
}

/// Leaf backdrop container that stretches the Liquid Glass Dock plate (`[-leftExpansion, restWidth + rightExpansion]`)
/// in the exact same Core Animation transaction as the magnified icons without touching `DockStripView.body`
/// or moving `dockPanel`'s `NSWindow` frame.
struct DockWaveExpandingBackdropView<Plate: View>: View {
    @ObservedObject var driver: DockWaveMagnificationDriver
    @ObservedObject var layoutStore: MeonBarLayoutStore
    let dockScale: CGFloat
    @ViewBuilder let plate: () -> Plate

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let cfg = layoutStore.config
        let baseIconSize = ChipPillMetrics.cardWidth * dockScale
        let maxAllowed = baseIconSize + 28.0 * dockScale
        let maxIconSize = min(maxAllowed, max(baseIconSize, CGFloat(cfg.hoverMaxIconSize)))
        let enabled = !reduceMotion
            && cfg.hoverMagnificationEnabled
            && maxIconSize > baseIconSize + 0.25
        let leftExtra = enabled ? max(0, driver.state.leftExpansion) : 0
        let rightExtra = enabled ? max(0, driver.state.rightExpansion) : 0

        GeometryReader { geo in
            plate()
                .frame(
                    width: max(1, geo.size.width + leftExtra + rightExtra),
                    height: max(1, geo.size.height)
                )
                .offset(x: -leftExtra)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func dockWaveMagnification(
        itemKey: String,
        driver: DockWaveMagnificationDriver,
        layoutStore: MeonBarLayoutStore,
        dockScale: CGFloat
    ) -> some View {
        modifier(
            DockWaveMagnificationContainerModifier(
                itemKey: itemKey,
                driver: driver,
                layoutStore: layoutStore,
                dockScale: dockScale
            )
        )
    }

    func dockWaveDividerOffset(
        dividerKey: String,
        driver: DockWaveMagnificationDriver,
        layoutStore: MeonBarLayoutStore,
        dockScale: CGFloat
    ) -> some View {
        modifier(
            DockWaveDividerOffsetModifier(
                dividerKey: dividerKey,
                driver: driver,
                layoutStore: layoutStore,
                dockScale: dockScale
            )
        )
    }
}

/// Compact quick-add folder tile placed next to Trash when no folder is pinned yet,
/// giving 1-click access to pin `~/Downloads` or pick any custom folder right on the bar.
struct QuickAddFolderChip: View {
    let scale: CGFloat
    let isHovered: Bool
    let canPinDownloads: Bool
    let onPinDownloads: () -> Void
    let onChooseFolder: () -> Void
    let onOpenLayoutSettings: () -> Void
    let onHideQuickTile: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dockWaveMagnificationActive) private var waveActive
    @State private var isPressed = false
    @State private var hostView: NSView?

    var body: some View {
        let slotW = ChipPillMetrics.cardWidth * scale
        let slotH = ChipPillMetrics.chipHeight * scale
        let artSize = ChipPillMetrics.bareIconVisibleSlot * scale
        let cornerRadius = artSize * 0.215
        let isDark = colorScheme == .dark

        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isDark
                            ? [Color(white: 0.25, opacity: 0.92), Color(white: 0.16, opacity: 0.94)]
                            : [Color(white: 0.97, opacity: 0.94), Color(white: 0.88, opacity: 0.94)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    style: StrokeStyle(lineWidth: 1.0, dash: [3.2 * scale, 2.2 * scale])
                )
                .foregroundStyle(isDark ? Color.white.opacity(0.32) : Color.black.opacity(0.22))

            Image(systemName: "folder.badge.plus")
                .font(.system(size: artSize * 0.45, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isDark ? Color(nsColor: .systemCyan) : Color(nsColor: .systemBlue))
        }
        .frame(width: artSize, height: artSize)
        .scaleEffect(!waveActive && isHovered ? 1.08 : 1.0, anchor: .bottom)
        .frame(width: slotW, height: slotH)
        .chipPressScale(isPressed)
        .contentShape(Rectangle())
        .background(AnchorNSViewReader { view in hostView = view })
        .onTapGesture {
            popUpMenu()
        }
        .chipPressGesture(isPressed: $isPressed)
        .nativeContextMenu { buildMenu() }
        .help("添加常用文件夹")
        .accessibilityLabel("添加常用文件夹")
    }

    private func popUpMenu() {
        let menu = buildMenu()
        if let view = hostView {
            let pt = NSPoint(x: view.bounds.midX, y: view.bounds.maxY + 6)
            menu.popUp(positioning: nil, at: pt, in: view)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        if canPinDownloads {
            let pinDL = ClosureMenuItem("添加「下载」", handler: onPinDownloads)
            pinDL.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(pinDL)
        }
        let choose = ClosureMenuItem("添加文件夹…", handler: onChooseFolder)
        choose.image = NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: nil)
        menu.addItem(choose)
        menu.addItem(.separator())
        let settings = ClosureMenuItem("底栏布局…", handler: onOpenLayoutSettings)
        settings.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)
        menu.addItem(settings)
        menu.addItem(ClosureMenuItem("隐藏此快捷入口", handler: onHideQuickTile))
        return menu
    }
}

struct MeonSettingsWindowDockChip: View {
    let scale: CGFloat
    let isHovered: Bool
    let isKeyWindow: Bool
    let isMiniaturized: Bool
    let showsFrontWindowBar: Bool
    let onTap: () -> Void
    let onFocus: () -> Void
    let onToggleMinimize: () -> Void
    let onCloseWindow: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dockWaveMagnificationActive) private var waveActive
    @State private var isPressed = false

    private static var appIcon: NSImage {
        MeonBrandAssets.desktopAppIcon
    }

    var body: some View {
        let slotW = ChipPillMetrics.cardWidth * scale
        let slotH = ChipPillMetrics.chipHeight * scale
        let iconSide = ChipPillMetrics.bareIconSlot * scale
        let isDark = colorScheme == .dark
        let drawsFrontBar = showsFrontWindowBar && isKeyWindow && !isMiniaturized
        let indicatorWidth = (drawsFrontBar ? ChipPillMetrics.frontWindowBarWidth : ChipPillMetrics.runningDotSize) * scale
        let indicatorHeight = (drawsFrontBar ? ChipPillMetrics.frontWindowBarHeight : ChipPillMetrics.runningDotSize) * scale
        let indicatorColor: Color = isDark
            ? Color.white.opacity(drawsFrontBar ? 0.92 : (isMiniaturized ? 0.42 : 0.72))
            : Color.black.opacity(drawsFrontBar ? 0.68 : (isMiniaturized ? 0.34 : 0.56))

        ZStack {
            Image(nsImage: Self.appIcon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: iconSide, height: iconSide)
                .opacity(isMiniaturized ? 0.76 : 1.0)
                .scaleEffect(!waveActive && isHovered ? 1.08 : 1.0, anchor: .bottom)
        }
        .frame(width: slotW, height: slotH)
        .overlay(alignment: .bottom) {
            Capsule(style: .continuous)
                .fill(indicatorColor)
                .frame(width: indicatorWidth, height: indicatorHeight)
                .padding(.bottom, ChipPillMetrics.runningDotBottomPadding * scale)
                .animation(.easeOut(duration: ChipPillMetrics.frontWindowBarAnimation), value: drawsFrontBar)
        }
        .chipPressScale(isPressed)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
        .chipPressGesture(isPressed: $isPressed)
        .nativeContextMenu { buildMenu() }
        .help("Meonest 设置")
        .accessibilityLabel("Meonest 设置")
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let showTitle = isMiniaturized ? "恢复设置窗口" : "显示 Meonest 设置"
        let showItem = ClosureMenuItem(showTitle, handler: onFocus)
        showItem.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        menu.addItem(showItem)

        let minTitle = isMiniaturized ? "取消最小化" : "最小化"
        let minItem = ClosureMenuItem(minTitle, handler: onToggleMinimize)
        minItem.image = NSImage(systemSymbolName: "minus.rectangle", accessibilityDescription: nil)
        menu.addItem(minItem)

        menu.addItem(.separator())

        let closeItem = ClosureMenuItem("关闭设置窗口", handler: onCloseWindow)
        closeItem.image = NSImage(systemSymbolName: "xmark.circle", accessibilityDescription: nil)
        menu.addItem(closeItem)
        return menu
    }
}

private struct AnchorNSViewReader: NSViewRepresentable {
    let onResolve: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { onResolve(view) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { onResolve(nsView) }
    }
}
