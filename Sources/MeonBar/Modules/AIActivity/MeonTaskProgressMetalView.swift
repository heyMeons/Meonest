import AppKit
import MetalKit
import QuartzCore
import MeonBarModulesCore
import SwiftUI
import simd

enum MeonMetalSharedContext {
    static let device: MTLDevice? = MTLCreateSystemDefaultDevice()
    static let commandQueue: MTLCommandQueue? = device?.makeCommandQueue()
}

// Exact byte-for-byte mirror of ActivityStateSmokeUniforms in CodexActivityStateSmokeShader.txt
private struct MeonStateSmokeUniforms {
    var resolution: SIMD2<Float>
    var frontPosition: Float
    var pulse: Float
    var fieldTime: Float
    var effectTime: Float
    var turbulence: Float
    var energy: Float
    var diffusion: Float
    var diffusionSpeed: Float
    var diffusionSpeedVariation: Float
    var grain: Float
    var effectStyle: Float
    var completionFillProgress: Float
    var completionEffectHighlight: Float
    var completionDarkening: Float
    var completionSmokeOpacity: Float
    var completionActive: Float
    var quantumWeights: SIMD4<Float>
    var quantumClock: SIMD4<Float>
    var quantumEnabled: SIMD4<Float>
    var opacityStopPositions: SIMD4<Float>
    var opacityStopOpacities: SIMD4<Float>
    var background: SIMD4<Float>
    var deepColor: SIMD4<Float>
    var midColor: SIMD4<Float>
    var highlightColor: SIMD4<Float>
}

struct MeonSmokeVisualProfile: Equatable, Hashable {
    let cacheID: String
    let deep: SIMD4<Float>
    let mid: SIMD4<Float>
    let highlight: SIMD4<Float>
    let weights: SIMD4<Float>
    let velocity: SIMD2<Float>
    let rate: Float
    let turbulence: Float
    let energy: Float
    let diffusion: Float
    let failure: Float
    let isCompleted: Bool
    let preferredFPS: Int

    static func from(state: AgentSessionState) -> MeonSmokeVisualProfile {
        switch state {
        case .thinking:
            return .init(
                cacheID: "state-thinking",
                deep: SIMD4<Float>(0.20, 0.12, 0.68, 1),
                mid: SIMD4<Float>(0.50, 0.23, 0.88, 1),
                highlight: SIMD4<Float>(0.34, 0.57, 1.00, 1),
                weights: SIMD4<Float>(0, 0, 1, 0),
                velocity: SIMD2<Float>(-0.8, 0),
                rate: 1.0, turbulence: 0.34, energy: 0.86, diffusion: 0.82, failure: 0, isCompleted: false, preferredFPS: 20
            )
        case .running:
            return .init(
                cacheID: "state-running",
                deep: SIMD4<Float>(0.05, 0.28, 0.52, 1),
                mid: SIMD4<Float>(0.10, 0.54, 0.84, 1),
                highlight: SIMD4<Float>(0.26, 0.80, 1.00, 1),
                weights: SIMD4<Float>(0, 1, 0, 0),
                velocity: SIMD2<Float>(-16, 0),
                rate: 1.5, turbulence: 0.58, energy: 1.0, diffusion: 1.0, failure: 0, isCompleted: false, preferredFPS: 20
            )
        case .compacting:
            return .init(
                cacheID: "state-compacting",
                deep: SIMD4<Float>(0.50, 0.53, 0.57, 1),
                mid: SIMD4<Float>(0.68, 0.72, 0.77, 1),
                highlight: SIMD4<Float>(0.88, 0.92, 0.98, 1),
                weights: SIMD4<Float>(0, 0, 1, 0),
                velocity: SIMD2<Float>(-0.8, 0),
                rate: 1.0, turbulence: 0.26, energy: 0.82, diffusion: 0.08, failure: 0, isCompleted: false, preferredFPS: 18
            )
        case .waitingApproval, .waitingQuestion:
            return .init(
                cacheID: "state-attention",
                deep: SIMD4<Float>(0.55, 0.21, 0.02, 1),
                mid: SIMD4<Float>(0.95, 0.46, 0.05, 1),
                highlight: SIMD4<Float>(1.00, 0.78, 0.22, 1),
                weights: SIMD4<Float>(0, 0, 0, 1),
                velocity: .zero,
                rate: 1.0, turbulence: 0.20, energy: 0.90, diffusion: 0.55, failure: 0, isCompleted: false, preferredFPS: 18
            )
        case .completed:
            return .init(
                cacheID: "state-completed",
                deep: SIMD4<Float>(0.02, 0.38, 0.22, 1),
                mid: SIMD4<Float>(0.05, 0.70, 0.40, 1),
                highlight: SIMD4<Float>(0.36, 0.95, 0.65, 1),
                weights: SIMD4<Float>(0, 0.3, 0.4, 0),
                velocity: SIMD2<Float>(-2, 0),
                rate: 0.45, turbulence: 0.12, energy: 0.70, diffusion: 0.30, failure: 0, isCompleted: true, preferredFPS: 12
            )
        case .error:
            return .init(
                cacheID: "state-error",
                deep: SIMD4<Float>(0.55, 0.01, 0.05, 1),
                mid: SIMD4<Float>(0.92, 0.08, 0.14, 1),
                highlight: SIMD4<Float>(1.00, 0.36, 0.22, 1),
                weights: .zero,
                velocity: .zero,
                rate: 0.38, turbulence: 0.62, energy: 0.98, diffusion: 0.92, failure: 1, isCompleted: false, preferredFPS: 18
            )
        case .idle:
            return .init(
                cacheID: "state-idle",
                deep: SIMD4<Float>(0.12, 0.23, 0.42, 1),
                mid: SIMD4<Float>(0.25, 0.35, 0.58, 1),
                highlight: SIMD4<Float>(0.44, 0.56, 0.75, 1),
                weights: .zero,
                velocity: .zero,
                rate: 0.0, turbulence: 0.12, energy: 0.45, diffusion: 0.25, failure: 0, isCompleted: false, preferredFPS: 12
            )
        }
    }

    /// Strict 3-tier status palette for AI Quota Dock icon:
    /// healthy/ample = green or blue, < 50% = yellow warning, <= 15% = red alert.
    static func forQuota(visual: MeonQuotaTileVisual) -> MeonSmokeVisualProfile {
        switch visual.tier {
        case .critical:
            return .init(
                cacheID: "quota-critical",
                deep: SIMD4<Float>(0.50, 0.04, 0.06, 1),
                mid: SIMD4<Float>(0.88, 0.14, 0.16, 1),
                highlight: SIMD4<Float>(1.00, 0.38, 0.28, 1),
                weights: SIMD4<Float>(0, 0.80, 0.20, 0),
                velocity: SIMD2<Float>(-7.0, 0),
                rate: 0.95, turbulence: 0.42, energy: 0.88, diffusion: 0.80, failure: 0.5, isCompleted: false, preferredFPS: 14
            )
        case .warning:
            return .init(
                cacheID: "quota-warning",
                deep: SIMD4<Float>(0.48, 0.30, 0.02, 1),
                mid: SIMD4<Float>(0.88, 0.62, 0.06, 1),
                highlight: SIMD4<Float>(1.00, 0.84, 0.24, 1),
                weights: SIMD4<Float>(0, 0.75, 0.25, 0),
                velocity: SIMD2<Float>(-6.0, 0),
                rate: 0.85, turbulence: 0.36, energy: 0.84, diffusion: 0.78, failure: 0, isCompleted: false, preferredFPS: 12
            )
        case .idle:
            return .init(
                cacheID: "quota-idle",
                deep: SIMD4<Float>(0.08, 0.20, 0.42, 1),
                mid: SIMD4<Float>(0.18, 0.38, 0.70, 1),
                highlight: SIMD4<Float>(0.42, 0.66, 0.92, 1),
                weights: SIMD4<Float>(0, 0.50, 0.25, 0),
                velocity: SIMD2<Float>(-1.8, 0),
                rate: 0.40, turbulence: 0.22, energy: 0.62, diffusion: 0.45, failure: 0, isCompleted: false, preferredFPS: 12
            )
        case .healthy:
            // >= 75% emerald green, 50-74% Apple blue — strictly green/blue when healthy
            if visual.fillFraction >= 0.75 {
                return .init(
                    cacheID: "quota-healthy-green",
                    deep: SIMD4<Float>(0.03, 0.30, 0.20, 1),
                    mid: SIMD4<Float>(0.08, 0.62, 0.36, 1),
                    highlight: SIMD4<Float>(0.34, 0.90, 0.60, 1),
                    weights: SIMD4<Float>(0, 0.85, 0.25, 0),
                    velocity: SIMD2<Float>(-5.5, 0),
                    rate: 0.75, turbulence: 0.34, energy: 0.82, diffusion: 0.76, failure: 0, isCompleted: false, preferredFPS: 12
                )
            }
            return .init(
                cacheID: "quota-healthy-blue",
                deep: SIMD4<Float>(0.05, 0.22, 0.54, 1),
                mid: SIMD4<Float>(0.12, 0.48, 0.88, 1),
                highlight: SIMD4<Float>(0.38, 0.78, 1.00, 1),
                weights: SIMD4<Float>(0, 0.85, 0.25, 0),
                velocity: SIMD2<Float>(-5.5, 0),
                rate: 0.75, turbulence: 0.34, energy: 0.82, diffusion: 0.76, failure: 0, isCompleted: false, preferredFPS: 12
            )
        case .tokenOnly:
            return .init(
                cacheID: "quota-token-blue",
                deep: SIMD4<Float>(0.05, 0.22, 0.54, 1),
                mid: SIMD4<Float>(0.12, 0.48, 0.88, 1),
                highlight: SIMD4<Float>(0.38, 0.78, 1.00, 1),
                weights: SIMD4<Float>(0, 0.85, 0.25, 0),
                velocity: SIMD2<Float>(-5.0, 0),
                rate: 0.70, turbulence: 0.32, energy: 0.80, diffusion: 0.74, failure: 0, isCompleted: false, preferredFPS: 12
            )
        }
    }

    /// Strict 3-tier health/thermal palette for System Monitor Dock icon:
    /// cool = emerald green, moderate = Apple blue, warm = yellow warning, hot = red alert.
    static func forSystemMonitor(visual: MeonTelemetryOrbVisual) -> MeonSmokeVisualProfile {
        switch visual.tier {
        case .cool:
            return .init(
                cacheID: "sysmon-cool",
                deep: SIMD4<Float>(0.03, 0.30, 0.22, 1),
                mid: SIMD4<Float>(0.08, 0.58, 0.38, 1),
                highlight: SIMD4<Float>(0.32, 0.86, 0.62, 1),
                weights: SIMD4<Float>(0, 0.80, 0.25, 0),
                velocity: SIMD2<Float>(-4.5, 0),
                rate: 0.55, turbulence: 0.30, energy: 0.78, diffusion: 0.70, failure: 0, isCompleted: false, preferredFPS: 12
            )
        case .moderate:
            return .init(
                cacheID: "sysmon-moderate",
                deep: SIMD4<Float>(0.05, 0.22, 0.52, 1),
                mid: SIMD4<Float>(0.12, 0.48, 0.86, 1),
                highlight: SIMD4<Float>(0.38, 0.78, 1.00, 1),
                weights: SIMD4<Float>(0, 0.85, 0.25, 0),
                velocity: SIMD2<Float>(-6.5, 0),
                rate: 0.75, turbulence: 0.36, energy: 0.84, diffusion: 0.78, failure: 0, isCompleted: false, preferredFPS: 12
            )
        case .warm:
            return .init(
                cacheID: "sysmon-warm",
                deep: SIMD4<Float>(0.48, 0.30, 0.02, 1),
                mid: SIMD4<Float>(0.88, 0.62, 0.06, 1),
                highlight: SIMD4<Float>(1.00, 0.84, 0.24, 1),
                weights: SIMD4<Float>(0, 0.85, 0.25, 0),
                velocity: SIMD2<Float>(-8.0, 0),
                rate: 0.95, turbulence: 0.42, energy: 0.88, diffusion: 0.84, failure: 0, isCompleted: false, preferredFPS: 12
            )
        case .hot:
            return .init(
                cacheID: "sysmon-hot",
                deep: SIMD4<Float>(0.50, 0.04, 0.06, 1),
                mid: SIMD4<Float>(0.88, 0.14, 0.16, 1),
                highlight: SIMD4<Float>(1.00, 0.38, 0.28, 1),
                weights: SIMD4<Float>(0, 0.85, 0.25, 0),
                velocity: SIMD2<Float>(-9.5, 0),
                rate: 1.10, turbulence: 0.48, energy: 0.94, diffusion: 0.88, failure: 0.6, isCompleted: false, preferredFPS: 14
            )
        }
    }
}

private enum MeonStateSmokePipeline {
    private static let lock = NSLock()
    private static var pipelines: [String: MTLRenderPipelineState] = [:]

    static func pipeline(device: MTLDevice, pixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        let key = "\(device.registryID)-\(pixelFormat.rawValue)"
        lock.lock()
        if let hit = pipelines[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        guard let url = Bundle.main.url(
            forResource: "CodexActivityStateSmokeShader",
            withExtension: "txt",
            subdirectory: "Shaders"
        ),
              let source = try? String(contentsOf: url, encoding: .utf8),
              let library = try? device.makeLibrary(source: source, options: MTLCompileOptions()),
              let vertex = library.makeFunction(name: "activityStateSmokeVertex"),
              let fragment = library.makeFunction(name: "activityStateSmokeFragment")
        else {
            return nil
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "MeonBar State Smoke"
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        guard let built = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }

        lock.lock()
        let final = pipelines[key] ?? built
        pipelines[key] = final
        lock.unlock()
        return final
    }
}

private final class MeonStateSmokeRenderer: NSObject, MTKViewDelegate {
    private let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let inFlightSemaphore = DispatchSemaphore(value: 2)
    private var profile: MeonSmokeVisualProfile
    private var effect: MeonTaskProgressEffect
    private var progressFraction: Float
    private var smoothedDeep: SIMD4<Float>
    private var smoothedMid: SIMD4<Float>
    private var smoothedHighlight: SIMD4<Float>
    private var smoothedWeights: SIMD4<Float>
    private var smoothedProgress: Float
    private var lastFrameAt = CACurrentMediaTime()
    // Phase-aligned with MeonStateSmokeOffscreenRenderer so static->live handoff after a card flip is pixel-identical.
    private var fieldTime: Double = 1.85
    private var effectTime: Double = 1.45
    private var pulsePhase: Double = asin((0.62 - 0.5) / 0.35)
    private var quantumPos = SIMD2<Double>.zero
    private var quantumPhase: Double = 0
    private var reduceMotion = false
    private var playbackEnabled = true

    @inline(__always)
    private static func wrapNonNegative(_ value: Double, period: Double) -> Double {
        let rem = value.truncatingRemainder(dividingBy: period)
        return rem < 0 ? rem + period : rem
    }

    init?(view: MTKView, profile: MeonSmokeVisualProfile, effect: MeonTaskProgressEffect, progress: Float) {
        guard let device = MeonMetalSharedContext.device,
              let queue = MeonMetalSharedContext.commandQueue,
              let pipeline = MeonStateSmokePipeline.pipeline(device: device, pixelFormat: .bgra8Unorm)
        else {
            return nil
        }

        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.preferredFramesPerSecond = profile.preferredFPS
        view.enableSetNeedsDisplay = true
        view.isPaused = true
        view.framebufferOnly = true
        view.wantsLayer = true
        view.layer?.isOpaque = false
        (view.layer as? CAMetalLayer)?.maximumDrawableCount = 3

        self.commandQueue = queue
        self.pipeline = pipeline
        self.profile = profile
        self.effect = effect
        self.progressFraction = progress
        self.smoothedDeep = profile.deep
        self.smoothedMid = profile.mid
        self.smoothedHighlight = profile.highlight
        self.smoothedWeights = profile.weights
        self.smoothedProgress = progress
        self.quantumPos = SIMD2<Double>(Double(profile.velocity.x) * 0.6, 0)
        self.quantumPhase = Double(profile.rate) * 1.4
        super.init()
        view.delegate = self
    }

    func update(profile: MeonSmokeVisualProfile, effect: MeonTaskProgressEffect, progress: Float, playback: Bool, reduceMotion: Bool, in view: MTKView) {
        self.profile = profile
        self.effect = effect
        self.progressFraction = progress
        self.playbackEnabled = playback
        self.reduceMotion = reduceMotion
        if view.preferredFramesPerSecond != profile.preferredFPS {
            view.preferredFramesPerSecond = profile.preferredFPS
        }
        let shouldPause = !playback || reduceMotion
        if view.isPaused != shouldPause {
            lastFrameAt = CACurrentMediaTime()
            view.enableSetNeedsDisplay = shouldPause
            view.isPaused = shouldPause
        }
        if view.isPaused, playback {
            view.needsDisplay = true
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let win = view.window,
              win.isVisible,
              win.occlusionState.contains(.visible),
              !view.isHiddenOrHasHiddenAncestor,
              view.bounds.width >= 1,
              view.bounds.height >= 1,
              view.drawableSize.width > 0,
              view.drawableSize.height > 0
        else {
            return
        }
        guard inFlightSemaphore.wait(timeout: .now()) == .success else {
            return
        }
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)
        else {
            inFlightSemaphore.signal()
            return
        }

        let now = CACurrentMediaTime()
        let dt = reduceMotion ? 0.0 : min(max(now - lastFrameAt, 0.0), 0.1)
        lastFrameAt = now

        let prof = profile
        if reduceMotion || dt <= 0 {
            smoothedDeep = prof.deep
            smoothedMid = prof.mid
            smoothedHighlight = prof.highlight
            smoothedWeights = prof.weights
            smoothedProgress = progressFraction
        } else {
            let blend = Float(1.0 - exp(-dt * 9.5))
            smoothedDeep += (prof.deep - smoothedDeep) * blend
            smoothedMid += (prof.mid - smoothedMid) * blend
            smoothedHighlight += (prof.highlight - smoothedHighlight) * blend
            smoothedWeights += (prof.weights - smoothedWeights) * blend
            smoothedProgress += (progressFraction - smoothedProgress) * blend
        }

        let effectiveRate = Double(max(0.2, prof.rate))
        fieldTime = Self.wrapNonNegative(fieldTime + dt * effectiveRate, period: 256.0)
        effectTime = Self.wrapNonNegative(effectTime + dt * Double(prof.rate), period: 256.0)
        pulsePhase = Self.wrapNonNegative(pulsePhase + dt * effectiveRate * 2.2, period: .pi * 2.0)
        quantumPos.x = (quantumPos.x + Double(prof.velocity.x) * dt).truncatingRemainder(dividingBy: 4096.0 * 2.35)
        quantumPhase = Self.wrapNonNegative(quantumPhase + Double(prof.rate) * dt, period: 256.0)

        let frontPos = max(0.08, min(0.95, smoothedProgress))
        let pulse = Float(0.5 + 0.35 * sin(pulsePhase))

        var uniforms = MeonStateSmokeUniforms(
            resolution: SIMD2<Float>(Float(view.drawableSize.width), Float(view.drawableSize.height)),
            frontPosition: frontPos,
            pulse: pulse,
            fieldTime: Float(fieldTime),
            effectTime: Float(effectTime),
            turbulence: prof.turbulence,
            energy: prof.energy,
            diffusion: prof.diffusion,
            diffusionSpeed: 1.55,
            diffusionSpeedVariation: 0.25,
            grain: 0.01,
            effectStyle: effect.shaderIndex,
            completionFillProgress: prof.isCompleted ? 1 : 0,
            completionEffectHighlight: 0,
            completionDarkening: 0,
            completionSmokeOpacity: prof.isCompleted ? 0.2 : 1,
            completionActive: prof.isCompleted ? 1 : 0,
            quantumWeights: smoothedWeights,
            quantumClock: SIMD4<Float>(Float(quantumPos.x), Float(quantumPos.y), Float(quantumPhase), prof.failure),
            quantumEnabled: SIMD4<Float>(1, 1, 0, 0),
            opacityStopPositions: SIMD4<Float>(0, 1.0 / 3.0, 2.0 / 3.0, 1),
            opacityStopOpacities: SIMD4<Float>(0.50, 2.0 / 3.0, 5.0 / 6.0, 1),
            background: SIMD4<Float>(19.0 / 255.0, 16.0 / 255.0, 25.0 / 255.0, 1),
            deepColor: smoothedDeep,
            midColor: smoothedMid,
            highlightColor: smoothedHighlight
        )

        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MeonStateSmokeUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        let sem = inFlightSemaphore
        commandBuffer.addCompletedHandler { _ in
            sem.signal()
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}

private final class MeonStateSmokeMTKView: MTKView {
    private var smokeRenderer: MeonStateSmokeRenderer?
    private var requestedProfile: MeonSmokeVisualProfile
    private var requestedEffect: MeonTaskProgressEffect
    private var requestedProgress: Float
    private var requestedReduceMotion = false
    private var windowObservers: [NSObjectProtocol] = []
    var isRendererAvailable: Bool { smokeRenderer != nil }

    init(frame: NSRect, profile: MeonSmokeVisualProfile, effect: MeonTaskProgressEffect, progress: Float) {
        self.requestedProfile = profile
        self.requestedEffect = effect
        self.requestedProgress = progress
        super.init(frame: frame, device: nil)
        smokeRenderer = MeonStateSmokeRenderer(view: self, profile: profile, effect: effect, progress: progress)
    }

    deinit {
        removeWindowObservers()
        isPaused = true
        delegate = nil
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(profile: MeonSmokeVisualProfile, effect: MeonTaskProgressEffect, progress: Float, reduceMotion: Bool) {
        requestedProfile = profile
        requestedEffect = effect
        requestedProgress = progress
        requestedReduceMotion = reduceMotion
        synchronizePlayback()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        installWindowObservers()
        synchronizeScale()
        synchronizePlayback()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        synchronizeScale()
    }

    override func viewDidHide() {
        super.viewDidHide()
        synchronizePlayback()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        synchronizePlayback()
    }

    override func layout() {
        super.layout()
        synchronizeScale()
        synchronizePlayback()
    }

    private func installWindowObservers() {
        removeWindowObservers()
        guard let window else { return }
        let nc = NotificationCenter.default
        let willClose = nc.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isPaused = true
            }
        }
        let occlusion = nc.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.synchronizePlayback()
            }
        }
        windowObservers = [willClose, occlusion]
    }

    private func removeWindowObservers() {
        let nc = NotificationCenter.default
        for token in windowObservers {
            nc.removeObserver(token)
        }
        windowObservers.removeAll()
    }

    private func synchronizePlayback() {
        let winVisible = window?.isVisible == true && (window?.occlusionState.contains(.visible) == true)
        let hasSize = bounds.width >= 1 && bounds.height >= 1
        let visible = winVisible && !isHiddenOrHasHiddenAncestor && hasSize
        smokeRenderer?.update(
            profile: requestedProfile,
            effect: requestedEffect,
            progress: requestedProgress,
            playback: visible,
            reduceMotion: requestedReduceMotion,
            in: self
        )
    }

    private func synchronizeScale() {
        guard let window else { return }
        autoResizeDrawable = false
        layer?.contentsScale = window.backingScaleFactor
        layer?.minificationFilter = .linear
        layer?.magnificationFilter = .linear
        let backing = convertToBacking(bounds).size
        let rawW = backing.width.isFinite ? backing.width : 1
        let rawH = backing.height.isFinite ? backing.height : 1
        let size = CGSize(width: max(1, ceil(rawW)), height: max(1, ceil(rawH)))
        if drawableSize != size {
            drawableSize = size
            if isPaused && !isHiddenOrHasHiddenAncestor { needsDisplay = true }
        }
    }
}

private struct MeonStateSmokeRepresentable: NSViewRepresentable {
    let profile: MeonSmokeVisualProfile
    let effect: MeonTaskProgressEffect
    let progressFraction: Float
    let reduceMotion: Bool
    @Binding var metalUnavailable: Bool

    func makeNSView(context: Context) -> MeonStateSmokeMTKView {
        let view = MeonStateSmokeMTKView(frame: .zero, profile: profile, effect: effect, progress: progressFraction)
        if !view.isRendererAvailable {
            DispatchQueue.main.async { metalUnavailable = true }
        }
        return view
    }

    func updateNSView(_ nsView: MeonStateSmokeMTKView, context: Context) {
        nsView.update(profile: profile, effect: effect, progress: progressFraction, reduceMotion: reduceMotion)
    }
}

/// Renders QuotaView's actual Metal StateSmoke / QuantumNoise / LiquidWave shader directly
/// to an offscreen GPU texture for snapshots, thumbnails, and reduced-motion views.
@MainActor
private enum MeonStateSmokeOffscreenRenderer {
    private static let maxCacheEntries = 112

    private struct CacheKey: Hashable {
        let cacheID: String
        let effectRaw: String
        let progressBucket: Int
        let widthPx: Int
        let heightPx: Int
    }

    private static var cache: [CacheKey: NSImage] = [:]
    private static var cacheOrder: [CacheKey] = []

    static func render(
        profile: MeonSmokeVisualProfile,
        effect: MeonTaskProgressEffect,
        progress: Float,
        size: CGSize
    ) -> NSImage? {
        let safeW = max(24, size.width.isFinite ? size.width : 24)
        let safeH = max(16, size.height.isFinite ? size.height : 16)
        let widthPx = max(1, min(1024, Int(ceil(safeW * 2.0))))
        let heightPx = max(1, min(512, Int(ceil(safeH * 2.0))))
        let safeProgress = progress.isFinite ? max(0, min(1, progress)) : 0.5
        let progressBucket = Int((safeProgress * 100.0).rounded())
        let key = CacheKey(
            cacheID: profile.cacheID,
            effectRaw: effect.rawValue,
            progressBucket: progressBucket,
            widthPx: widthPx,
            heightPx: heightPx
        )
        if let hit = cache[key] { return hit }

        guard let device = MeonMetalSharedContext.device,
              let queue = MeonMetalSharedContext.commandQueue,
              let pipeline = MeonStateSmokePipeline.pipeline(device: device, pixelFormat: .bgra8Unorm)
        else {
            return nil
        }

        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: widthPx,
            height: heightPx,
            mipmapped: false
        )
        texDesc.usage = [.renderTarget]
        texDesc.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: texDesc) else { return nil }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        let prof = profile
        let frontPos = max(0.08, min(0.95, safeProgress))
        var uniforms = MeonStateSmokeUniforms(
            resolution: SIMD2<Float>(Float(widthPx), Float(heightPx)),
            frontPosition: frontPos,
            pulse: 0.62,
            fieldTime: 1.85,
            effectTime: 1.45,
            turbulence: prof.turbulence,
            energy: prof.energy,
            diffusion: prof.diffusion,
            diffusionSpeed: 1.55,
            diffusionSpeedVariation: 0.25,
            grain: 0.01,
            effectStyle: effect.shaderIndex,
            completionFillProgress: prof.isCompleted ? 1 : 0,
            completionEffectHighlight: 0,
            completionDarkening: 0,
            completionSmokeOpacity: prof.isCompleted ? 0.2 : 1,
            completionActive: prof.isCompleted ? 1 : 0,
            quantumWeights: prof.weights,
            quantumClock: SIMD4<Float>(prof.velocity.x * 0.6, 0, prof.rate * 1.4, prof.failure),
            quantumEnabled: SIMD4<Float>(1, 1, 0, 0),
            opacityStopPositions: SIMD4<Float>(0, 1.0 / 3.0, 2.0 / 3.0, 1),
            opacityStopOpacities: SIMD4<Float>(0.50, 2.0 / 3.0, 5.0 / 6.0, 1),
            background: SIMD4<Float>(19.0 / 255.0, 16.0 / 255.0, 25.0 / 255.0, 1),
            deepColor: prof.deep,
            midColor: prof.mid,
            highlightColor: prof.highlight
        )

        guard let commandBuffer = queue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass)
        else {
            return nil
        }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MeonStateSmokeUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let bytesPerRow = widthPx * 4
        var buffer = Data(count: bytesPerRow * heightPx)
        buffer.withUnsafeMutableBytes { raw in
            guard let ptr = raw.baseAddress else { return }
            texture.getBytes(ptr, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, widthPx, heightPx), mipmapLevel: 0)
        }

        guard let provider = CGDataProvider(data: buffer as CFData),
              let cgImage = CGImage(
                width: widthPx,
                height: heightPx,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: bytesPerRow,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              )
        else {
            return nil
        }

        let image = NSImage(cgImage: cgImage, size: NSSize(width: safeW, height: safeH))
        if cache[key] == nil {
            while cacheOrder.count >= maxCacheEntries {
                let evicted = cacheOrder.removeFirst()
                cache.removeValue(forKey: evicted)
            }
            cacheOrder.append(key)
        }
        cache[key] = image
        return image
    }
}

struct MeonTaskProgressBackgroundView: View {
    let profile: MeonSmokeVisualProfile
    let effect: MeonTaskProgressEffect
    var progressFraction: Double = 0.56
    var verticalFill: Bool = false
    var animated: Bool = true

    init(
        state: AgentSessionState,
        effect: MeonTaskProgressEffect,
        progressFraction: Double = 0.56,
        animated: Bool = true
    ) {
        self.profile = MeonSmokeVisualProfile.from(state: state)
        self.effect = effect
        self.progressFraction = progressFraction
        self.verticalFill = false
        self.animated = animated
    }

    init(
        profile: MeonSmokeVisualProfile,
        effect: MeonTaskProgressEffect,
        progressFraction: Double = 0.56,
        verticalFill: Bool = false,
        animated: Bool = true
    ) {
        self.profile = profile
        self.effect = effect
        self.progressFraction = progressFraction
        self.verticalFill = verticalFill
        self.animated = animated
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @State private var metalUnavailable = false

    var body: some View {
        let useStaticMetal = !animated || isSnapshotRender || reduceMotion
        ZStack {
            // Cached GPU Metal frame always backs the card so static<->live MTKView transitions never flash blank.
            GeometryReader { geo in
                if let rendered = MeonStateSmokeOffscreenRenderer.render(
                    profile: profile,
                    effect: effect,
                    progress: Float(progressFraction),
                    size: geo.size
                ) {
                    Image(nsImage: rendered)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    minimalNoGPUGradient
                }
            }

            if !useStaticMetal && !metalUnavailable {
                MeonStateSmokeRepresentable(
                    profile: profile,
                    effect: effect,
                    progressFraction: Float(progressFraction),
                    reduceMotion: reduceMotion,
                    metalUnavailable: $metalUnavailable
                )
            }
        }
        .rotationEffect(verticalFill ? .degrees(-90) : .zero)
        .allowsHitTesting(false)
    }

    private var minimalNoGPUGradient: some View {
        let prof = profile
        let deep = Color(red: Double(prof.deep.x), green: Double(prof.deep.y), blue: Double(prof.deep.z))
        let mid = Color(red: Double(prof.mid.x), green: Double(prof.mid.y), blue: Double(prof.mid.z))
        return LinearGradient(
            colors: [deep.opacity(0.65), mid.opacity(0.32), .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}
