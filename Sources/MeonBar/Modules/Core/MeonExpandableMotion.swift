import SwiftUI

/// Unified motion tokens for in-card disclosures, tab transitions, micro-interactions, and popover height morphs.
enum MeonMotion {
    /// Exponential ease-out curve for crisp, non-bouncy entrances and layout transitions (`cubic-bezier(0.22, 1, 0.36, 1)`).
    static func easeOut(_ duration: Double = 0.22) -> Animation {
        .timingCurve(0.22, 1.0, 0.36, 1.0, duration: duration)
    }

    /// Clean exit curve (~70% of enter duration, `cubic-bezier(0.55, 0, 1, 0.45)`).
    static func easeExit(_ duration: Double = 0.16) -> Animation {
        .timingCurve(0.55, 0.0, 1.0, 0.45, duration: duration)
    }

    /// Hover luminance/surface shift (`120ms`).
    static let hoverMicro: Animation = .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.12)

    /// Active press tactile feedback (`90ms`).
    static let pressMicro: Animation = .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.09)

    /// Balanced, velvety spring for expanding/collapsing card sections and morphing popover height
    /// (`ζ = 0.84` avoids text-row oscillation while preserving organic physical elasticity).
    static let expandSpring: Animation = .spring(response: 0.30, dampingFraction: 0.86, blendDuration: 0.06)

    /// Crisp chevron rotation and pill thumb glide.
    static let chevronSpring: Animation = .spring(response: 0.26, dampingFraction: 0.82, blendDuration: 0.05)

    /// Segmented tab selection & discrete content height morph.
    static let tabSpring: Animation = .spring(response: 0.26, dampingFraction: 0.86, blendDuration: 0.06)
}

/// Reports how many `MeonCollapsibleSection` instances inside a popover are actively mid-transition,
/// allowing `MeonPopoverShell` to lock 1:1 to their 120Hz `MeonRevealLayout` height ticks without
/// double-spring lag, while still springing discrete height changes (e.g., tab switches).
struct MeonPopoverActiveRevealCountKey: PreferenceKey {
    static let defaultValue: Int = 0
    static func reduce(value: inout Int, nextValue: () -> Int) {
        value += nextValue()
    }
}

/// `Animatable` layout container that progressively interpolates a subview's layout height between
/// `0` and `naturalHeight * progress` on every display frame (60Hz / 120Hz ProMotion), keeping the
/// subview top-anchored beneath its header with a subtle 4pt unfurl glide.
struct MeonRevealLayout: Layout, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let width = proposal.width
        let natural = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let effectiveProgress = max(0, progress)
        return CGSize(
            width: width ?? natural.width,
            height: natural.height * effectiveProgress
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard let subview = subviews.first else { return }
        let natural = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        let clamped = min(1.0, max(0.0, progress))
        let yGlide = -4.0 * (1.0 - clamped)
        subview.place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + yGlide),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: natural.height)
        )
    }
}

/// Fades opacity smoothly in sync with `MeonRevealLayout`'s `Animatable` progress so collapsing
/// content dissolves cleanly before reaching zero height and expanding content materializes silkily.
private struct MeonRevealOpacityModifier: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let clamped = min(1.0, max(0.0, progress))
        // Dissolve slightly ahead of total geometric closure (0...0.12 stays transparent)
        let alpha = min(1.0, max(0.0, (clamped - 0.10) / 0.82))
        content.opacity(Double(alpha))
    }
}

/// Reusable progressive expand/collapse container for accordion cards, inline confirmations, QR codes,
/// and settings disclosures. Eliminates abrupt `if isExpanded` view pops and drives outer card height
/// smoothly frame-by-frame.
struct MeonCollapsibleSection<Content: View>: View {
    let isExpanded: Bool
    var topSpacing: CGFloat = 0
    var bottomSpacing: CGFloat = 0
    /// Set `true` for high-frequency popover accordions (2–4 rows) so first-frame expand has zero
    /// view-mount latency; set `false` for long lists (e.g. 18 settings rows) to unmount after collapse settles.
    var alwaysMounted: Bool = false
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    @State private var visualProgress: CGFloat
    @State private var isMounted: Bool
    @State private var isTransitioning: Bool = false
    @State private var transitionToken: Int = 0

    init(
        isExpanded: Bool,
        topSpacing: CGFloat = 0,
        bottomSpacing: CGFloat = 0,
        alwaysMounted: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isExpanded = isExpanded
        self.topSpacing = topSpacing
        self.bottomSpacing = bottomSpacing
        self.alwaysMounted = alwaysMounted
        self.content = content
        self._visualProgress = State(initialValue: isExpanded ? 1.0 : 0.0)
        self._isMounted = State(initialValue: alwaysMounted || isExpanded)
    }

    var body: some View {
        let instantMode = reduceMotion || isSnapshotRender
        let activeProgress: CGFloat = instantMode ? (isExpanded ? 1.0 : 0.0) : visualProgress
        let shouldRenderBody = alwaysMounted || isMounted || isExpanded

        Group {
            if shouldRenderBody {
                MeonRevealLayout(progress: activeProgress) {
                    content()
                        .padding(.top, topSpacing)
                        .padding(.bottom, bottomSpacing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .modifier(MeonRevealOpacityModifier(progress: activeProgress))
                .clipped()
                .allowsHitTesting(isExpanded)
                .accessibilityHidden(!isExpanded)
            }
        }
        .preference(key: MeonPopoverActiveRevealCountKey.self, value: isTransitioning ? 1 : 0)
        .onChange(of: isExpanded) { _, nextExpanded in
            transitionToken &+= 1
            let token = transitionToken

            if reduceMotion || isSnapshotRender {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isTransitioning = false
                    visualProgress = nextExpanded ? 1.0 : 0.0
                    isMounted = alwaysMounted || nextExpanded
                }
                return
            }

            if nextExpanded && !isMounted {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isMounted = true
                    visualProgress = 0.0
                }
            }

            isTransitioning = true
            // Defer by one micro-turn only if we just mounted from unmounted state so SwiftUI commits
            // initial `progress = 0` before interpolating `0 -> 1`.
            let triggerSpring = {
                guard transitionToken == token else { return }
                withAnimation(MeonMotion.expandSpring) {
                    visualProgress = nextExpanded ? 1.0 : 0.0
                }
            }

            if nextExpanded && !alwaysMounted && visualProgress == 0 {
                DispatchQueue.main.async(execute: triggerSpring)
            } else {
                triggerSpring()
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
                guard transitionToken == token else { return }
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isTransitioning = false
                    if !nextExpanded && !alwaysMounted {
                        isMounted = false
                    }
                }
            }
        }
    }
}

/// Persistent disclosure chevron that smoothly rotates `0° <-> -180°` instead of swapping SF Symbols.
struct MeonDisclosureChevron: View {
    let isExpanded: Bool
    var size: CGFloat = 10.5
    var color: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(color)
            .rotationEffect(.degrees(isExpanded ? -180 : 0))
            .animation(reduceMotion ? nil : MeonMotion.chevronSpring, value: isExpanded)
            .frame(width: 18, height: 20)
            .contentShape(Rectangle())
    }
}
