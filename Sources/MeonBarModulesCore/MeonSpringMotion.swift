import Foundation

/// Physically parameterized second-order damped harmonic oscillator (`response` + `dampingRatio`),
/// shared across Dock auto-hide/wake, Popover expand/retract/resize, and App Drawer transitions.
public struct MeonSpringParameters: Sendable, Equatable {
    /// Undamped natural period in seconds (`ω₀ = 2π / response`).
    public let response: Double
    /// Damping ratio `ζ` (`< 1` underdamped elastic, `= 1` critically damped, `> 1` overdamped).
    public let dampingRatio: Double

    public init(response: Double, dampingRatio: Double) {
        self.response = response.isFinite ? max(0.05, response) : 0.34
        self.dampingRatio = dampingRatio.isFinite ? max(0.05, dampingRatio) : 0.80
    }

    public var naturalFrequency: Double {
        (2.0 * Double.pi) / response
    }

    /// Equivalent `CASpringAnimation` stiffness for unit mass (`mass = 1.0`).
    public var caStiffness: Double {
        let w0 = naturalFrequency
        return w0 * w0
    }

    /// Equivalent `CASpringAnimation` damping coefficient for unit mass (`mass = 1.0`).
    public var caDamping: Double {
        2.0 * dampingRatio * naturalFrequency
    }

    /// Whole-product Dock + Capsule rising from the bottom screen edge: brisk initial lift with a
    /// delicate ~2pt tactile elastic crest and velvety settle.
    public static let dockExpand = MeonSpringParameters(response: 0.38, dampingRatio: 0.75)

    /// Whole-product Dock + Capsule retracting into the bottom screen edge: taut, silky suction
    /// downward without bouncing back into view.
    public static let dockRetract = MeonSpringParameters(response: 0.28, dampingRatio: 0.90)

    /// Fast fullscreen-transition retract when hiding for non-instant space transitions.
    public static let dockFullscreenRetract = MeonSpringParameters(response: 0.19, dampingRatio: 0.95)

    /// Popovers & App Drawer unfurling from their anchor chip / capsule with subtle elastic bloom.
    public static let popoverExpand = MeonSpringParameters(response: 0.33, dampingRatio: 0.73)

    /// Popovers & App Drawer drawing back into their anchor chip / capsule as window alpha dissolves.
    public static let popoverRetract = MeonSpringParameters(response: 0.24, dampingRatio: 0.92)

    /// Smooth elastic frame glide when expanding/collapsing sections inside an open popover.
    public static let popoverResize = MeonSpringParameters(response: 0.30, dampingRatio: 0.82)

    /// Stacked multi-task inline Dock card cycle: crisp peel + silky back-to-front promotion without text bounce.
    public static let inlineDeckCycle = MeonSpringParameters(response: 0.48, dampingRatio: 0.86)
}

// MARK: - Inline Multi-Task Stacked Card Deck Kinematics

public struct MeonDeckCardPose: Sendable, Equatable {
    /// Uniform card scale (`1.0` at front focal plane, tapering down for receding back cards, slight `1.02` forward approach on exit).
    public let scale: Double
    /// Vertical center offset in 1x points inside the 54pt Dock slot (`+` downward, `-` upward).
    public let yOffset: Double
    /// Overall card opacity (`0...1`).
    public let opacity: Double
    /// Foreground typography & icon opacity (`0...1`), suppressed while tucked in back so no glyph clips on the 3pt top lip.
    public let contentOpacity: Double
    /// Optical depth-attenuation scrim (`0...1`) darkening receding cards behind the active card.
    public let scrimDim: Double
    /// Optical defocus blur radius in 1x points for outgoing peel card (`0` at rest so back rims stay Retina-sharp).
    public let cardBlur: Double
    /// Subtle focal-plane entry blur on incoming foreground text (`0` when settled).
    public let contentBlur: Double
    /// Forward 3D X-axis peel tilt in degrees (`0` on/behind stage, negative tilting forward-down on exit).
    public let pitchDegrees: Double
    /// Extra top-edge specular rim brightness (`0...1`) so stacked lips read clearly on dark glass.
    public let topRimBoost: Double
    /// Upward ambient-occlusion shadow opacity separating stacked card lips.
    public let shadowOpacity: Double
    /// Explicit Z-order priority (higher renders closer to viewer).
    public let zIndex: Double

    public init(
        scale: Double,
        yOffset: Double,
        opacity: Double,
        contentOpacity: Double,
        scrimDim: Double,
        cardBlur: Double,
        contentBlur: Double,
        pitchDegrees: Double,
        topRimBoost: Double,
        shadowOpacity: Double,
        zIndex: Double
    ) {
        self.scale = scale
        self.yOffset = yOffset
        self.opacity = opacity
        self.contentOpacity = contentOpacity
        self.scrimDim = scrimDim
        self.cardBlur = cardBlur
        self.contentBlur = contentBlur
        self.pitchDegrees = pitchDegrees
        self.topRimBoost = topRimBoost
        self.shadowOpacity = shadowOpacity
        self.zIndex = zIndex
    }
}

/// Pure, continuous 2.5D kinematic model for the multi-task inline Dock card deck.
/// Supports arbitrary fractional `cursor` positions (60Hz / 120Hz ProMotion, mid-flight retargeting,
/// and both forward `cursor += 1` and reverse `cursor -= 1` cycling with zero boundary seam).
public enum MeonStackedDeckKinematics {
    @inline(__always)
    private static func smoothstep(_ t: Double) -> Double {
        let u = min(1.0, max(0.0, t))
        return u * u * (3.0 - 2.0 * u)
    }

    @inline(__always)
    private static func easeOutQuad(_ t: Double) -> Double {
        let u = min(1.0, max(0.0, t))
        return 1.0 - (1.0 - u) * (1.0 - u)
    }

    public static func maxVisibleBackDepth(activeCount: Int) -> Int {
        guard activeCount > 1 else { return 0 }
        return min(2, activeCount - 1)
    }

    /// Maps any integer card token (positive, zero, or negative) safely into `0 ..< activeCount`.
    public static func sessionIndex(forToken token: Int, activeCount: Int) -> Int {
        guard activeCount > 0 else { return 0 }
        let rem = token % activeCount
        return rem >= 0 ? rem : rem + activeCount
    }

    /// Returns monotonically ordered card tokens (back-to-front) whose opacity is non-zero at `cursor`.
    public static func visibleTokens(cursor: Double, activeCount: Int) -> [Int] {
        guard activeCount > 0, cursor.isFinite else { return [0] }
        if activeCount == 1 {
            return [Int(cursor.rounded())]
        }
        let maxBack = maxVisibleBackDepth(activeCount: activeCount)
        let low = Int(floor(cursor)) - 1
        let high = Int(ceil(cursor)) + maxBack + 1
        var tokens: [Int] = []
        tokens.reserveCapacity(maxBack + 3)
        for token in (low...high).reversed() {
            let depth = Double(token) - cursor
            if depth > -0.76 && depth < Double(maxBack) + 0.98 {
                tokens.append(token)
            }
        }
        return tokens
    }

    /// Evaluates the continuous 2.5D pose for a card at `depth = Double(token) - cursor`.
    /// - `depth == 0`: front active card on stage
    /// - `depth > 0`: stacked back cards (`1.0`, `2.0`, ...) waiting behind the active card
    /// - `depth < 0`: outgoing front card peeling forward-down and dissolving out of focal plane
    public static func evaluatePose(
        depth rawDepth: Double,
        activeCount: Int,
        hoverFan rawHoverFan: Double = 0.0
    ) -> MeonDeckCardPose {
        let maxBack = maxVisibleBackDepth(activeCount: activeCount)
        guard maxBack > 0, rawDepth.isFinite else {
            return MeonDeckCardPose(
                scale: 1.0,
                yOffset: 0.0,
                opacity: 1.0,
                contentOpacity: 1.0,
                scrimDim: 0.0,
                cardBlur: 0.0,
                contentBlur: 0.0,
                pitchDegrees: 0.0,
                topRimBoost: 0.0,
                shadowOpacity: 0.0,
                zIndex: 100.0
            )
        }

        let fan = min(1.0, max(0.0, rawHoverFan.isFinite ? rawHoverFan : 0.0))
        let zIndex = 100.0 - rawDepth * 10.0

        if rawDepth < 0.0 {
            // Region 1: Outgoing front card ("一出") — forward-down peel & depth-of-field dissolve.
            let u = min(1.0, -rawDepth)
            let fadeU = min(1.0, u / 0.72)
            let opacity = 1.0 - smoothstep(fadeU)
            let yOffset = 1.0 + 7.4 * easeOutQuad(u)
            let scale = 1.0 + 0.020 * easeOutQuad(u)
            let pitch = -6.0 * easeOutQuad(u)
            let cardBlur = 2.0 * fadeU * fadeU
            return MeonDeckCardPose(
                scale: scale,
                yOffset: yOffset,
                opacity: opacity,
                contentOpacity: 1.0,
                scrimDim: 0.0,
                cardBlur: cardBlur,
                contentBlur: 0.0,
                pitchDegrees: pitch,
                topRimBoost: 0.0,
                shadowOpacity: 0.30 * opacity,
                zIndex: zIndex
            )
        }

        // Region 2 & 3: Stacked deck (`depth >= 0`), continuous polynomial across `0 ... maxBack + 1`.
        // At depth=0: y=+1.0 (bottom 46.0pt in 54pt bar); depth=1: y=-3.55 (top lip peeks ~3.5pt);
        // depth=2: y=-7.40 (top lip peeks ~2.8pt above depth=1, still >3.8pt clear of Dock top rim).
        let d = rawDepth
        let scale = max(0.76, 1.0 - 0.054 * d)
        let yOffset = 1.0 - (4.85 + 0.65 * fan) * d + (0.35 + 0.06 * fan) * d * d
        let scrimDim = min(0.66, 1.0 - pow(0.66, d))

        let baseOpacity: Double = {
            if d <= 1.0 {
                return 1.0 - 0.06 * d
            }
            return max(0.0, 0.94 - 0.16 * (d - 1.0))
        }()

        let opacity: Double = {
            let limit = Double(maxBack)
            if d <= limit {
                return baseOpacity
            }
            let overflow = min(1.0, d - limit)
            return baseOpacity * (1.0 - smoothstep(overflow))
        }()

        let contentFadeT = min(1.0, max(0.0, d / 0.76))
        let contentOpacity = 1.0 - smoothstep(contentFadeT)
        let contentBlur = d <= 0.03 ? 0.0 : min(1.5, (d - 0.03) * 1.6)
        let topRimBoost = min(0.24, 0.16 * smoothstep(min(1.0, d)))
        let shadowOpacity = max(0.0, (0.30 - 0.10 * d)) * min(1.0, opacity)

        return MeonDeckCardPose(
            scale: scale,
            yOffset: yOffset,
            opacity: opacity,
            contentOpacity: contentOpacity,
            scrimDim: scrimDim,
            cardBlur: 0.0,
            contentBlur: contentBlur,
            pitchDegrees: 0.0,
            topRimBoost: topRimBoost,
            shadowOpacity: shadowOpacity,
            zIndex: zIndex
        )
    }
}

public struct MeonSpringState: Sendable, Equatable {
    public let value: Double
    public let velocity: Double
    public let isSettled: Bool

    public init(value: Double, velocity: Double, isSettled: Bool) {
        self.value = value
        self.velocity = velocity
        self.isSettled = isSettled
    }
}

/// Closed-form analytical damped spring evaluator. Frame-rate independent (60Hz / 120Hz ProMotion)
/// and preserves exact continuous velocity when an in-flight expand/retract is reversed mid-air.
public struct MeonSpringSolver: Sendable, Equatable {
    public let from: Double
    public let to: Double
    public let initialVelocity: Double
    public let parameters: MeonSpringParameters
    public let positionEpsilon: Double
    public let velocityEpsilon: Double
    public let maxDuration: Double

    public init(
        from: Double,
        to: Double,
        initialVelocity: Double = 0,
        parameters: MeonSpringParameters,
        positionEpsilon: Double = 0.16,
        velocityEpsilon: Double = 1.2,
        maxDuration: Double? = nil
    ) {
        self.from = from.isFinite ? from : to
        self.to = to.isFinite ? to : 0
        self.initialVelocity = initialVelocity.isFinite ? initialVelocity : 0
        self.parameters = parameters
        self.positionEpsilon = max(1e-5, positionEpsilon)
        self.velocityEpsilon = max(1e-4, velocityEpsilon)
        self.maxDuration = maxDuration ?? max(0.35, parameters.response * 3.2)
    }

    public func evaluate(at elapsed: Double) -> MeonSpringState {
        guard elapsed.isFinite else {
            return MeonSpringState(value: to, velocity: 0, isSettled: true)
        }
        let x0 = from - to
        let v0 = initialVelocity
        if abs(x0) <= positionEpsilon && abs(v0) <= velocityEpsilon {
            return MeonSpringState(value: to, velocity: 0, isSettled: true)
        }
        if elapsed <= 0 {
            return MeonSpringState(value: from, velocity: v0, isSettled: false)
        }
        if elapsed >= maxDuration {
            return MeonSpringState(value: to, velocity: 0, isSettled: true)
        }

        let w0 = parameters.naturalFrequency
        let zeta = parameters.dampingRatio
        let t = elapsed

        let displacement: Double
        let velocity: Double

        if zeta < 0.9999 {
            // Underdamped elastic oscillation
            let wd = w0 * sqrt(1.0 - zeta * zeta)
            let envelope = exp(-zeta * w0 * t)
            let cosTerm = cos(wd * t)
            let sinTerm = sin(wd * t)
            let b = (v0 + zeta * w0 * x0) / wd
            displacement = envelope * (x0 * cosTerm + b * sinTerm)
            velocity = envelope * (v0 * cosTerm - ((w0 * w0 * x0 + zeta * w0 * v0) / wd) * sinTerm)
        } else if zeta <= 1.0001 {
            // Critically damped
            let envelope = exp(-w0 * t)
            let c2 = v0 + w0 * x0
            displacement = envelope * (x0 + c2 * t)
            velocity = envelope * (v0 - w0 * c2 * t)
        } else {
            // Overdamped
            let gamma = w0 * sqrt(zeta * zeta - 1.0)
            let r1 = -w0 * zeta + gamma
            let r2 = -w0 * zeta - gamma
            let c1 = (v0 - r2 * x0) / (2.0 * gamma)
            let c2 = x0 - c1
            let e1 = exp(r1 * t)
            let e2 = exp(r2 * t)
            displacement = c1 * e1 + c2 * e2
            velocity = c1 * r1 * e1 + c2 * r2 * e2
        }

        if !displacement.isFinite || !velocity.isFinite {
            return MeonSpringState(value: to, velocity: 0, isSettled: true)
        }
        if abs(displacement) <= positionEpsilon && abs(velocity) <= velocityEpsilon {
            return MeonSpringState(value: to, velocity: 0, isSettled: true)
        }
        return MeonSpringState(value: to + displacement, velocity: velocity, isSettled: false)
    }

    /// Smooth cubic ease-out opacity ramp during an expand (`startOpacity -> 1.0`) so Liquid Glass
    /// materializes crisply in the opening phase while the spring settles its final elastic crest.
    public static func expandOpacity(
        startOpacity: Double,
        elapsed: Double,
        fadeDuration: Double = 0.18
    ) -> Double {
        let clampedStart = min(1.0, max(0.0, startOpacity.isFinite ? startOpacity : 0.0))
        guard elapsed.isFinite, elapsed > 0 else { return clampedStart }
        let dur = max(0.04, fadeDuration)
        if elapsed >= dur { return 1.0 }
        let u = min(1.0, max(0.0, elapsed / dur))
        let eased = 1.0 - pow(1.0 - u, 3.0)
        return min(1.0, max(0.0, clampedStart + (1.0 - clampedStart) * eased))
    }

    /// Smooth opacity dissolution during a retract (`startOpacity -> 0.0`) synchronized with spatial
    /// travel toward the hidden offset so `orderOut(nil)` occurs at `alpha == 0` with zero visual cut.
    public static func retractOpacity(
        startOpacity: Double,
        progressTowardHidden: Double
    ) -> Double {
        let clampedStart = min(1.0, max(0.0, startOpacity.isFinite ? startOpacity : 1.0))
        let p = min(1.0, max(0.0, progressTowardHidden.isFinite ? progressTowardHidden : 1.0))
        // Reaches 0 slightly ahead of full geometric hide (at ~92% travel) so the bezel edge dissolves cleanly.
        let normalized = min(1.0, p / 0.92)
        let remaining = pow(1.0 - normalized, 1.35)
        return min(1.0, max(0.0, clampedStart * remaining))
    }
}
