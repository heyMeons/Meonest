import AppKit
import MetalKit
import QuartzCore
import MeonBarModulesCore
import SwiftUI
import simd

enum MeonOrbVisualState: String, Equatable {
    case standby
    case thinking
    case working
    case compactingContext
    case awaitingConfirmation
    case completed
    case error

    static func from(sessionState: AgentSessionState) -> MeonOrbVisualState {
        switch sessionState {
        case .thinking: return .thinking
        case .running: return .working
        case .waitingApproval, .waitingQuestion: return .awaitingConfirmation
        case .compacting: return .compactingContext
        case .completed: return .completed
        case .idle: return .standby
        case .error: return .error
        }
    }

    var primarySwiftUIColor: Color { rippleConfig.primary.swiftUIColor }
    var secondarySwiftUIColor: Color { rippleConfig.secondary.swiftUIColor }
    var accentSwiftUIColor: Color { rippleConfig.accent.swiftUIColor }
    var statusTintColor: Color { rippleConfig.secondary.swiftUIColor }
}

// MARK: - QuotaView RippleGlow Shader Contract (CodexActivityRippleGlow.swift)

private enum MeonRippleGlowContract {
    static let sphereRadius: Float = 0.535
    static let contourDeformation: Float = 0
    static let approvedSpeedMultiplier: Float = 1.5
    static let sizeX = 0
    static let sizeY = 1
    static let time = 2
    static let speed = 3
    static let radius = 4
    static let warp = 6
    static let ridgeAmount = 7
    static let sharpness = 8
    static let exposure = 14
    static let style = 15
    static let glassEnabled = 19
    static let contourDeformationIdx = 21
    static let colorA = 32
    static let colorB = 36
    static let colorC = 40
    static let colorD = 44
    static let highlightColor = 48
    static let shellInner = 52
    static let shellMid = 56
    static let shellEdge = 60
    static let completionAmount = 128
    static let completionPhase = 129
    static let cardCompletion = 130
}

private let rippleGlowUniformSeed: [Float] = [
    1, 1, 0, 0.8199999928474426, 0.7200000286102295, 0.36000001430511475, 3.200000047683716, 0.5,
    2.200000047683716, 0.11999999731779099, 0.2800000011920929, 0.30000001192092896, 0.5699999928474426, 0.18000000715255737, 2, 9,
    0.004999999888241291, 0, 0, 1, 0.49000000953674316, 0, 2, 0.41999998688697815,
    0.7699999809265137, 0.23000000417232513, 65, 0, 0, 1, 0.2199999988079071, 0.25,
    1, 0.8470588326454163, 0.41960784792900085, 1, 0.5098039507865906, 0.95686274766922, 1, 1,
    1, 0.48235294222831726, 0.8352941274642944, 1, 0.5568627715110779, 0.42352941632270813, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1,
    0.6078431606292725, 0.95686274766922, 1, 1, 0.772549033164978, 0.6627451181411743, 1, 1,
    0.9176470637321472, 0.95686274766922, 1, 1, 0.8627451062202454, 0.9176470637321472, 1, 1,
    0.0117647061124444, 0.01568627543747425, 0.03529411926865578, 1, 0.5843137502670288, 0.42352941632270813, 1, 1,
    0.9686274528503418, 0.9843137264251709, 1, 1, 0.9372549057006836, 0.9647058844566345, 0.9921568632125854, 1,
    0.8784313797950745, 0.9333333373069763, 0.9764705896377563, 1, 0.8313725590705872, 0.9019607901573181, 0.9686274528503418, 1,
    0.7333333492279053, 0.8352941274642944, 0.9529411792755127, 1, 0.6509804129600525, 0.7803921699523926, 0.9411764740943909, 1,
    0.529411792755127, 0.6901960968971252, 0.9215686321258545, 1, 0.43529412150382996, 0.6196078658103943, 0.9098039269447327, 1,
    0.43529412150382996, 0.6196078658103943, 0.9098039269447327, 1, 0.43529412150382996, 0.6196078658103943, 0.9098039269447327, 1,
    0.43529412150382996, 0.6196078658103943, 0.9098039269447327, 1, 0.43529412150382996, 0.6196078658103943, 0.9098039269447327, 1,
]

private struct RippleGlowRGBA: Equatable, Hashable {
    let red: Float
    let green: Float
    let blue: Float
    let alpha: Float

    init(_ red: Float, _ green: Float, _ blue: Float, _ alpha: Float = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    var swiftUIColor: Color {
        Color(red: Double(red), green: Double(green), blue: Double(blue))
    }
}

private struct RippleGlowConfiguration: Equatable, Hashable {
    let primary: RippleGlowRGBA
    let secondary: RippleGlowRGBA
    let accent: RippleGlowRGBA
    let upperHighlight: RippleGlowRGBA
    let highlight: RippleGlowRGBA
    let speed: Float
    let warp: Float
    let ridgeAmount: Float
    let sharpness: Float
    let exposure: Float

    func uniforms(completed: Bool = false) -> [Float] {
        var result = rippleGlowUniformSeed + [completed ? 1 : 0, 0, 0, 0]
        result[MeonRippleGlowContract.speed] = speed * MeonRippleGlowContract.approvedSpeedMultiplier
        result[MeonRippleGlowContract.radius] = MeonRippleGlowContract.sphereRadius
        result[MeonRippleGlowContract.warp] = warp
        result[MeonRippleGlowContract.ridgeAmount] = ridgeAmount
        result[MeonRippleGlowContract.sharpness] = sharpness
        result[MeonRippleGlowContract.exposure] = exposure
        result[MeonRippleGlowContract.style] = 9
        result[MeonRippleGlowContract.glassEnabled] = 1
        result[MeonRippleGlowContract.contourDeformationIdx] = MeonRippleGlowContract.contourDeformation
        result.setRGBA(primary, at: MeonRippleGlowContract.colorA)
        result.setRGBA(secondary, at: MeonRippleGlowContract.colorB)
        result.setRGBA(accent, at: MeonRippleGlowContract.colorC)
        result.setRGBA(upperHighlight, at: MeonRippleGlowContract.colorD)
        result.setRGBA(highlight, at: MeonRippleGlowContract.highlightColor)
        result.setRGBA(highlight, at: MeonRippleGlowContract.shellInner)
        result.setRGBA(accent, at: MeonRippleGlowContract.shellMid)
        result.setRGBA(secondary, at: MeonRippleGlowContract.shellEdge)
        return result
    }
}

private extension Array where Element == Float {
    mutating func setRGBA(_ c: RippleGlowRGBA, at offset: Int) {
        self[offset] = c.red
        self[offset + 1] = c.green
        self[offset + 2] = c.blue
        self[offset + 3] = c.alpha
    }
}

private extension MeonOrbVisualState {
    var rippleConfig: RippleGlowConfiguration {
        switch self {
        case .standby:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.12, 0.23, 0.42),
                secondary: RippleGlowRGBA(0.25, 0.35, 0.58),
                accent: RippleGlowRGBA(0.44, 0.56, 0.75),
                upperHighlight: RippleGlowRGBA(0.66, 0.76, 0.94),
                highlight: RippleGlowRGBA(0.90, 0.94, 1.00),
                speed: 0.32, warp: 1.9, ridgeAmount: 0.28, sharpness: 1.8, exposure: 1.55
            )
        case .thinking:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.20, 0.12, 0.68),
                secondary: RippleGlowRGBA(0.50, 0.23, 0.88),
                accent: RippleGlowRGBA(0.34, 0.57, 1.00),
                upperHighlight: RippleGlowRGBA(0.79, 0.48, 1.00),
                highlight: RippleGlowRGBA(0.96, 0.91, 1.00),
                speed: 0.82, warp: 3.2, ridgeAmount: 0.50, sharpness: 2.2, exposure: 2.00
            )
        case .working:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.04, 0.30, 0.78),
                secondary: RippleGlowRGBA(0.02, 0.65, 0.90),
                accent: RippleGlowRGBA(0.28, 0.94, 0.84),
                upperHighlight: RippleGlowRGBA(0.64, 1.00, 0.96),
                highlight: RippleGlowRGBA(0.92, 1.00, 1.00),
                speed: 1.15, warp: 3.8, ridgeAmount: 0.68, sharpness: 2.5, exposure: 2.05
            )
        case .compactingContext:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.50, 0.56, 0.66),
                secondary: RippleGlowRGBA(0.82, 0.86, 0.93),
                accent: RippleGlowRGBA(0.98, 0.98, 1.00),
                upperHighlight: RippleGlowRGBA(0.68, 0.76, 0.90),
                highlight: RippleGlowRGBA(1.00, 1.00, 1.00),
                speed: 0.72, warp: 2.9, ridgeAmount: 0.62, sharpness: 2.6, exposure: 1.82
            )
        case .awaitingConfirmation:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.55, 0.21, 0.02),
                secondary: RippleGlowRGBA(0.95, 0.46, 0.05),
                accent: RippleGlowRGBA(1.00, 0.78, 0.22),
                upperHighlight: RippleGlowRGBA(1.00, 0.56, 0.12),
                highlight: RippleGlowRGBA(1.00, 0.94, 0.72),
                speed: 0.48, warp: 2.3, ridgeAmount: 0.38, sharpness: 2.0, exposure: 1.86
            )
        case .completed:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.02, 0.38, 0.22),
                secondary: RippleGlowRGBA(0.05, 0.70, 0.40),
                accent: RippleGlowRGBA(0.36, 0.95, 0.65),
                upperHighlight: RippleGlowRGBA(0.54, 1.00, 0.79),
                highlight: RippleGlowRGBA(0.90, 1.00, 0.95),
                speed: 0.28, warp: 1.8, ridgeAmount: 0.30, sharpness: 1.8, exposure: 1.70
            )
        case .error:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.55, 0.01, 0.05),
                secondary: RippleGlowRGBA(0.92, 0.08, 0.14),
                accent: RippleGlowRGBA(1.00, 0.36, 0.22),
                upperHighlight: RippleGlowRGBA(1.00, 0.58, 0.18),
                highlight: RippleGlowRGBA(1.00, 0.88, 0.82),
                speed: 0.96, warp: 3.9, ridgeAmount: 0.74, sharpness: 2.8, exposure: 1.98
            )
        }
    }
}

private extension MeonTelemetryOrbVisual {
    var rippleConfig: RippleGlowConfiguration {
        switch tier {
        case .cool:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.06, 0.22, 0.44),
                secondary: RippleGlowRGBA(0.10, 0.56, 0.86),
                accent: RippleGlowRGBA(0.34, 0.88, 0.96),
                upperHighlight: RippleGlowRGBA(0.70, 0.94, 1.00),
                highlight: RippleGlowRGBA(0.94, 0.98, 1.00),
                speed: motionSpeed, warp: 2.0, ridgeAmount: 0.32, sharpness: 1.9, exposure: 1.48
            )
        case .moderate:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.04, 0.28, 0.54),
                secondary: RippleGlowRGBA(0.06, 0.68, 0.78),
                accent: RippleGlowRGBA(0.28, 0.94, 0.78),
                upperHighlight: RippleGlowRGBA(0.64, 0.98, 0.92),
                highlight: RippleGlowRGBA(0.94, 1.00, 0.98),
                speed: motionSpeed, warp: 2.8, ridgeAmount: 0.46, sharpness: 2.1, exposure: 1.64
            )
        case .warm:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.48, 0.20, 0.03),
                secondary: RippleGlowRGBA(0.92, 0.48, 0.06),
                accent: RippleGlowRGBA(1.00, 0.78, 0.24),
                upperHighlight: RippleGlowRGBA(1.00, 0.64, 0.18),
                highlight: RippleGlowRGBA(1.00, 0.95, 0.78),
                speed: motionSpeed, warp: 3.3, ridgeAmount: 0.56, sharpness: 2.3, exposure: 1.72
            )
        case .hot:
            return RippleGlowConfiguration(
                primary: RippleGlowRGBA(0.52, 0.04, 0.08),
                secondary: RippleGlowRGBA(0.92, 0.14, 0.16),
                accent: RippleGlowRGBA(1.00, 0.44, 0.24),
                upperHighlight: RippleGlowRGBA(1.00, 0.62, 0.26),
                highlight: RippleGlowRGBA(1.00, 0.90, 0.84),
                speed: motionSpeed, warp: 3.8, ridgeAmount: 0.66, sharpness: 2.5, exposure: 1.80
            )
        }
    }
}

private enum MeonRippleGlowPipeline {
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
            forResource: "CodexActivityRippleGlowShader",
            withExtension: "txt",
            subdirectory: "Shaders"
        ),
              let raw = try? String(contentsOf: url, encoding: .utf8),
              let composed = composeCompletionShader(raw),
              let library = try? device.makeLibrary(source: composed, options: MTLCompileOptions()),
              let vertex = library.makeFunction(name: "vs_main"),
              let fragment = library.makeFunction(name: "fs_main")
        else {
            return nil
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "MeonBar Ripple Glow Orb"
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        if let attachment = descriptor.colorAttachments[0] {
            attachment.isBlendingEnabled = true
            attachment.sourceRGBBlendFactor = .sourceAlpha
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        guard let built = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }

        lock.lock()
        let final = pipelines[key] ?? built
        pipelines[key] = final
        lock.unlock()
        return final
    }

    private static func composeCompletionShader(_ source: String) -> String? {
        let fields = "    metal::float4 paletteStop11_;"
        let entry = "fragment fs_mainOutput fs_main("
        let output = "metal::float4(_e2.xyz * fit, metal::clamp(alpha, 0.0, 1.0) * fit)"
        let bend = "    float mainY_1 = (mainAmplitude * envelope_1) * metal::sin((q_5.x * 1.1) + drift_1);"
        let core = "(_e191.xyz * whiteCore) * (0.18 + (0.1 * low))"
        guard source.contains(fields),
              source.contains(entry),
              source.contains(output),
              source.contains(bend),
              source.contains(core)
        else {
            return nil
        }
        return source
            .replacingOccurrences(of: bend, with: bend + "\n" + cardFold)
            .replacingOccurrences(of: core, with: "(_e191.xyz * whiteCore) * metal::mix(0.18 + 0.1 * low, 0.84, foldAmount)")
            .replacingOccurrences(of: fields, with: fields + "\n    metal::float4 completion;")
            .replacingOccurrences(of: entry, with: function + "\n" + entry)
            .replacingOccurrences(
                of: output,
                with: "metal::float4(qvCompletionLight(_e2.xyz, uv_4 / rad_3, u) * fit, metal::clamp(alpha, 0.0, 1.0) * fit)"
            )
    }

    private static let cardFold = #"""
        float foldAmount = metal::saturate(u.completion.x * u.completion.y * u.completion.z);
        if (foldAmount > 0.0) {
            float x = metal::clamp(p_5.x, -0.43, 0.44) + 0.12;
            float down = -0.97 * x;
            float up = 1.11 * x;
            float checkY = -0.28 + 0.5 * (down + up + metal::sqrt((down-up)*(down-up) + 0.0036));
            float overhang = metal::max(-0.43 - p_5.x, p_5.x - 0.44);
            float ends = 1.0 - metal::smoothstep(-0.014, 0.067, overhang);

            q_5.y -= foldAmount * checkY / scale_1;
            mainY_1 *= 1.0 - foldAmount;
            bandAmplitude *= 1.0 - 0.96 * foldAmount;
            envelope_1 = metal::mix(envelope_1, ends, foldAmount);
        }
    """#

    private static let function = #"""
    float qvCheckSegment(metal::float2 p, metal::float2 a, metal::float2 b) {
        metal::float2 edge = b - a;
        float t = metal::clamp(metal::dot(p - a, edge) / metal::dot(edge, edge), 0.0, 1.0);
        return metal::length(p - a - edge * t);
    }

    metal::float3 qvCompletionLight(metal::float3 base, metal::float2 p, constant Uniforms& u) {
        float amount = metal::clamp(u.completion.x, 0.0, 1.0);
        if (amount < 0.001 || u.completion.z > 0.5) return base;
        float phase = u.completion.y;
        float check = metal::smoothstep(0.25, 0.35, phase)
            * (1.0 - metal::smoothstep(0.85, 0.975, phase)) * amount;
        metal::float2 joint = metal::float2(-0.12, -0.28);
        float distance = metal::min(
            qvCheckSegment(p, metal::float2(-0.43, 0.02), joint),
            qvCheckSegment(p, joint, metal::float2(0.44, 0.34)));
        float antialias = metal::max(metal::fwidth(distance), 0.008);
        float stroke = 1.0 - metal::smoothstep(0.075 - antialias, 0.075 + antialias, distance);
        float glow = metal::exp(-distance * distance / 0.018) * 0.24;
        float inside = 1.0 - metal::smoothstep(0.72, 0.94, metal::length(p));
        metal::float3 resting = u.colorA.xyz * (0.24 + 0.14 * (p.y + 1.0));
        metal::float3 color = metal::mix(base, resting, check * inside);
        return metal::mix(color, u.highlightColor.xyz, metal::min(stroke * 0.94 + glow, 1.0) * check * inside);
    }
    """#
}

/// Renders QuotaView's actual Metal RippleGlow shader directly to an offscreen GPU texture
/// so static snapshots and reduced-motion states never degrade into crude SwiftUI drawings.
@MainActor
private enum MeonRippleOrbOffscreenRenderer {
    private static let maxCacheEntries = 48

    private struct CacheKey: Hashable {
        let config: RippleGlowConfiguration
        let pixelSide: Int
        let checkmark: Bool
    }

    private static var cache: [CacheKey: NSImage] = [:]
    private static var cacheOrder: [CacheKey] = []

    static func render(
        config: RippleGlowConfiguration,
        canvasSide: CGFloat,
        completed: Bool,
        representativeTime: Float
    ) -> NSImage? {
        let safeCanvas = canvasSide.isFinite ? canvasSide : 32
        let pixelSide = max(32, min(512, Int(ceil(max(1, safeCanvas) * 3.0))))
        let key = CacheKey(config: config, pixelSide: pixelSide, checkmark: completed)
        if let hit = cache[key] { return hit }

        guard let device = MeonMetalSharedContext.device,
              let queue = MeonMetalSharedContext.commandQueue,
              let pipeline = MeonRippleGlowPipeline.pipeline(device: device, pixelFormat: .bgra8Unorm)
        else {
            return nil
        }

        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: pixelSide,
            height: pixelSide,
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

        var uniforms = config.uniforms(completed: completed)
        uniforms[MeonRippleGlowContract.sizeX] = Float(pixelSide)
        uniforms[MeonRippleGlowContract.sizeY] = Float(pixelSide)
        uniforms[MeonRippleGlowContract.time] = representativeTime
        if completed {
            uniforms[MeonRippleGlowContract.completionAmount] = 1.0
            uniforms[MeonRippleGlowContract.completionPhase] = 0.48
        }

        guard let commandBuffer = queue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass)
        else {
            return nil
        }
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            encoder.setFragmentBytes(base, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let bytesPerRow = pixelSide * 4
        var buffer = Data(count: bytesPerRow * pixelSide)
        buffer.withUnsafeMutableBytes { raw in
            guard let ptr = raw.baseAddress else { return }
            texture.getBytes(ptr, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, pixelSide, pixelSide), mipmapLevel: 0)
        }

        guard let provider = CGDataProvider(data: buffer as CFData),
              let cgImage = CGImage(
                width: pixelSide,
                height: pixelSide,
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

        let image = NSImage(cgImage: cgImage, size: NSSize(width: safeCanvas, height: safeCanvas))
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

    static func representativeTime(for state: MeonOrbVisualState) -> Float {
        switch state {
        case .working: return 2.15
        case .thinking: return 1.45
        case .awaitingConfirmation: return 0.90
        case .completed: return 0.40
        case .compactingContext: return 1.20
        case .standby: return 1.60
        case .error: return 1.10
        }
    }
}

private final class MeonRippleOrbRenderer: NSObject, MTKViewDelegate {
    private static let transitionDuration: CFTimeInterval = 0.42

    private let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let inFlightSemaphore = DispatchSemaphore(value: 2)
    private var activeConfig: RippleGlowConfiguration
    private var activeCompleted: Bool
    private var transitionFrom: [Float]
    private var transitionTarget: [Float]
    private var scratchUniforms: [Float]
    private var transitionStartedAt = CACurrentMediaTime()
    private var lastFrameAt = CACurrentMediaTime()
    private var motionPhase: Double = 0
    private var completionElapsed: Double = 3.6 // Start completed orb inside QuotaView's 4s crisp checkmark hold
    private var reduceMotion = false
    var prefersCheckmarkHold = true

    init?(view: MTKView, initialConfig: RippleGlowConfiguration, completed: Bool) {
        guard let device = MeonMetalSharedContext.device,
              let queue = MeonMetalSharedContext.commandQueue,
              let pipeline = MeonRippleGlowPipeline.pipeline(device: device, pixelFormat: .bgra8Unorm)
        else {
            return nil
        }

        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.preferredFramesPerSecond = initialConfig.speed < 0.6 ? 18 : 24
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.framebufferOnly = true
        view.wantsLayer = true
        view.layer?.isOpaque = false
        (view.layer as? CAMetalLayer)?.maximumDrawableCount = 3

        let initial = initialConfig.uniforms(completed: completed)
        self.commandQueue = queue
        self.pipeline = pipeline
        self.activeConfig = initialConfig
        self.activeCompleted = completed
        self.transitionFrom = initial
        self.transitionTarget = initial
        self.scratchUniforms = initial
        super.init()
        view.delegate = self
    }

    func setConfig(_ config: RippleGlowConfiguration, completed: Bool, in view: MTKView) {
        guard activeConfig != config || activeCompleted != completed else { return }
        let now = CACurrentMediaTime()
        let uniforms = config.uniforms(completed: completed)
        if reduceMotion {
            transitionFrom = uniforms
            transitionTarget = uniforms
        } else {
            updateInterpolatedUniforms(at: now)
            transitionFrom = scratchUniforms
            transitionTarget = uniforms
        }
        transitionStartedAt = now
        if completed && !activeCompleted { completionElapsed = 3.6 }
        activeConfig = config
        activeCompleted = completed
        view.preferredFramesPerSecond = config.speed < 0.6 ? 18 : 24
        if view.isPaused, view.window?.isVisible == true {
            view.needsDisplay = true
        }
    }

    func setPlayback(_ enabled: Bool, reduceMotion: Bool, in view: MTKView) {
        self.reduceMotion = reduceMotion
        let shouldPause = reduceMotion || !enabled
        if view.isPaused != shouldPause {
            lastFrameAt = CACurrentMediaTime()
            view.enableSetNeedsDisplay = shouldPause
            view.isPaused = shouldPause
        }
        if view.isPaused, enabled {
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
        let dt = reduceMotion ? 0 : min(max(now - lastFrameAt, 0), 0.1)
        lastFrameAt = now

        updateInterpolatedUniforms(at: now)
        let speed = Double(max(scratchUniforms[MeonRippleGlowContract.speed], 0.001))
        let phasePeriod = 65536.0 * speed
        let rawPhase = (motionPhase + dt * speed).truncatingRemainder(dividingBy: phasePeriod)
        motionPhase = rawPhase < 0 ? rawPhase + phasePeriod : rawPhase
        let rawTime = (motionPhase / speed).truncatingRemainder(dividingBy: 65536.0)
        let wrappedTime = rawTime < 0 ? rawTime + 65536.0 : rawTime
        scratchUniforms[MeonRippleGlowContract.sizeX] = Float(view.drawableSize.width)
        scratchUniforms[MeonRippleGlowContract.sizeY] = Float(view.drawableSize.height)
        scratchUniforms[MeonRippleGlowContract.time] = Float(wrappedTime)

        if activeCompleted {
            if prefersCheckmarkHold {
                scratchUniforms[MeonRippleGlowContract.completionPhase] = 0.48
            } else {
                completionElapsed = (completionElapsed + dt).truncatingRemainder(dividingBy: 8.0)
                scratchUniforms[MeonRippleGlowContract.completionPhase] = Float(completionElapsed / 8.0)
            }
        }

        encoder.setRenderPipelineState(pipeline)
        scratchUniforms.withUnsafeBytes { bytes in
            guard let address = bytes.baseAddress else { return }
            encoder.setFragmentBytes(address, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        let sem = inFlightSemaphore
        commandBuffer.addCompletedHandler { _ in
            sem.signal()
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    private func updateInterpolatedUniforms(at time: CFTimeInterval) {
        let raw = min(max((time - transitionStartedAt) / Self.transitionDuration, 0), 1)
        let progress = Float(raw * raw * (3 - 2 * raw))
        if progress >= 1 {
            for idx in scratchUniforms.indices {
                scratchUniforms[idx] = transitionTarget[idx]
            }
            return
        }
        for idx in scratchUniforms.indices {
            let from = transitionFrom[idx]
            scratchUniforms[idx] = from + (transitionTarget[idx] - from) * progress
        }
    }
}

private final class MeonRippleOrbMTKView: MTKView {
    private var renderer: MeonRippleOrbRenderer?
    private var requestedPlayback = true
    private var requestedReduceMotion = false
    private var windowObservers: [NSObjectProtocol] = []

    var isRendererAvailable: Bool { renderer != nil }

    init(frame: NSRect, initialConfig: RippleGlowConfiguration, completed: Bool) {
        super.init(frame: frame, device: nil)
        renderer = MeonRippleOrbRenderer(view: self, initialConfig: initialConfig, completed: completed)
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

    func update(config: RippleGlowConfiguration, completed: Bool, reduceMotion: Bool) {
        requestedReduceMotion = reduceMotion
        renderer?.setConfig(config, completed: completed, in: self)
        synchronizePlayback()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        installWindowObservers()
        synchronizeDrawableScale()
        synchronizePlayback()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        synchronizeDrawableScale()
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
        synchronizeDrawableScale()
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

    private func synchronizeDrawableScale() {
        guard let window else { return }
        autoResizeDrawable = false
        layer?.contentsScale = window.backingScaleFactor
        layer?.minificationFilter = .linear
        layer?.magnificationFilter = .linear
        let backing = convertToBacking(bounds).size
        let rawW = backing.width.isFinite ? backing.width : 1
        let rawH = backing.height.isFinite ? backing.height : 1
        let pixels = CGSize(width: max(1, ceil(rawW)), height: max(1, ceil(rawH)))
        if pixels.width > 0, pixels.height > 0, drawableSize != pixels {
            drawableSize = pixels
            if isPaused && !isHiddenOrHasHiddenAncestor { needsDisplay = true }
        }
    }

    private func synchronizePlayback() {
        let winVisible = window?.isVisible == true && (window?.occlusionState.contains(.visible) == true)
        let hasSize = bounds.width >= 1 && bounds.height >= 1
        let visible = requestedPlayback && winVisible && !isHiddenOrHasHiddenAncestor && hasSize
        renderer?.setPlayback(visible, reduceMotion: requestedReduceMotion, in: self)
    }
}

private final class MeonRippleOrbHostNSView: NSView {
    private let orbView: MeonRippleOrbMTKView
    var isRendererAvailable: Bool { orbView.isRendererAvailable }

    init(config: RippleGlowConfiguration, completed: Bool) {
        orbView = MeonRippleOrbMTKView(frame: .zero, initialConfig: config, completed: completed)
        super.init(frame: .zero)
        clipsToBounds = false
        orbView.clipsToBounds = false
        addSubview(orbView)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        // QuotaView renders the sphere at radius 0.535 inside a larger canvas so its outer aura breathes.
        let side = min(bounds.width, bounds.height) / CGFloat(MeonRippleGlowContract.sphereRadius)
        let next = CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        if orbView.frame != next {
            orbView.frame = next
        }
        orbView.layoutSubtreeIfNeeded()
    }

    func update(config: RippleGlowConfiguration, completed: Bool, reduceMotion: Bool) {
        orbView.update(config: config, completed: completed, reduceMotion: reduceMotion)
    }
}

private struct MeonRippleOrbRepresentable: NSViewRepresentable {
    let config: RippleGlowConfiguration
    let completed: Bool
    let reduceMotion: Bool
    @Binding var metalUnavailable: Bool

    func makeNSView(context: Context) -> MeonRippleOrbHostNSView {
        let view = MeonRippleOrbHostNSView(config: config, completed: completed)
        if !view.isRendererAvailable {
            DispatchQueue.main.async { metalUnavailable = true }
        }
        return view
    }

    func updateNSView(_ nsView: MeonRippleOrbHostNSView, context: Context) {
        nsView.update(config: config, completed: completed, reduceMotion: reduceMotion)
    }
}

struct MeonActivityOrbView: View {
    let state: MeonOrbVisualState
    var size: CGFloat = 22
    var showsCheckmarkOverlayOnCompleted: Bool = true
    var animated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @State private var metalUnavailable = false

    var body: some View {
        let cfg = state.rippleConfig
        let canvasSide = size / CGFloat(MeonRippleGlowContract.sphereRadius)
        let useStaticMetal = !animated || isSnapshotRender || reduceMotion

        ZStack {
            if !useStaticMetal && !metalUnavailable {
                MeonRippleOrbRepresentable(
                    config: cfg,
                    completed: state == .completed && showsCheckmarkOverlayOnCompleted,
                    reduceMotion: reduceMotion,
                    metalUnavailable: $metalUnavailable
                )
            } else if let rendered = MeonRippleOrbOffscreenRenderer.render(
                config: cfg,
                canvasSide: canvasSide,
                completed: state == .completed && showsCheckmarkOverlayOnCompleted,
                representativeTime: MeonRippleOrbOffscreenRenderer.representativeTime(for: state)
            ) {
                Image(nsImage: rendered)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: canvasSide, height: canvasSide)
            } else {
                minimalNoGPUFallback
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }

    /// Minimal emergency fallback only if Metal device creation fails completely.
    private var minimalNoGPUFallback: some View {
        let cfg = state.rippleConfig
        return Circle()
            .fill(
                RadialGradient(
                    colors: [cfg.accent.swiftUIColor, cfg.primary.swiftUIColor],
                    center: .center,
                    startRadius: 1,
                    endRadius: size * 0.52
                )
            )
            .frame(width: size, height: size)
    }
}

/// System Monitor live Metal crystal orb sharing QuotaView's RippleGlow shader pipeline.
struct MeonTelemetryOrbView: View {
    let visual: MeonTelemetryOrbVisual
    var size: CGFloat = 32
    var animated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @State private var metalUnavailable = false

    private var representativeTime: Float {
        switch visual.tier {
        case .cool: return 1.55
        case .moderate: return 1.95
        case .warm: return 1.15
        case .hot: return 2.35
        }
    }

    var body: some View {
        let cfg = visual.rippleConfig
        let canvasSide = size / CGFloat(MeonRippleGlowContract.sphereRadius)
        let useStaticMetal = !animated || isSnapshotRender || reduceMotion

        ZStack {
            if !useStaticMetal && !metalUnavailable {
                MeonRippleOrbRepresentable(
                    config: cfg,
                    completed: false,
                    reduceMotion: reduceMotion,
                    metalUnavailable: $metalUnavailable
                )
            } else if let rendered = MeonRippleOrbOffscreenRenderer.render(
                config: cfg,
                canvasSide: canvasSide,
                completed: false,
                representativeTime: representativeTime
            ) {
                Image(nsImage: rendered)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: canvasSide, height: canvasSide)
            } else {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [cfg.accent.swiftUIColor, cfg.primary.swiftUIColor],
                            center: .center,
                            startRadius: 1,
                            endRadius: size * 0.52
                        )
                    )
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}
