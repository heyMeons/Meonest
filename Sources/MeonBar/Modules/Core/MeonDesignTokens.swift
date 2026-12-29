import AppKit
import MeonBarModulesCore
import SwiftUI

// MARK: - Snapshot & Live Surface Appearance Environment

private struct MeonIsSnapshotRenderKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

struct MeonSurfacePreferences: Equatable, Sendable {
    var material: MeonSurfaceMaterial = .liquidGlass
    var glassDegree: Double = 0.45
    var glassTint: Double = 0.18

    init(
        material: MeonSurfaceMaterial = .liquidGlass,
        glassDegree: Double = 0.45,
        glassTint: Double = 0.18
    ) {
        self.material = material
        self.glassDegree = glassDegree
        self.glassTint = glassTint
    }

    init(config: MeonBarLayoutConfig) {
        self.material = config.surfaceMaterial
        self.glassDegree = config.glassDegree
        self.glassTint = config.glassTint
    }
}

private struct MeonSurfacePreferencesKey: EnvironmentKey {
    static let defaultValue = MeonSurfacePreferences()
}

extension EnvironmentValues {
    var meonIsSnapshotRender: Bool {
        get { self[MeonIsSnapshotRenderKey.self] }
        set { self[MeonIsSnapshotRenderKey.self] = newValue }
    }

    var meonSurfacePreferences: MeonSurfacePreferences {
        get { self[MeonSurfacePreferencesKey.self] }
        set { self[MeonSurfacePreferencesKey.self] = newValue }
    }
}

// MARK: - Canonical Design Tokens (Liquid-Glass-Design-Spec & QuotaView)

enum MeonRadius {
    static let xs: CGFloat = 8
    static let sm: CGFloat = 10
    static let md: CGFloat = 12
    static let lg: CGFloat = 14
    static let xl: CGFloat = 16
    static let xxl: CGFloat = 22
    static let xxxl: CGFloat = 24
    static let xxxxl: CGFloat = 26
}

enum MeonSpace {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s2_5: CGFloat = 10
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
}

/// Canonical popover width tiers so every Dock widget popup shares predictable geometry.
enum MeonPopoverWidth {
    /// Standard single-column popover width (AI Quota, Action Mail, System Monitor, Remote Suite).
    static let standard: CGFloat = 440
    /// Wide multi-metadata popover width (AI Activity session board).
    static let wide: CGFloat = 488
}

/// Unified 4-step popover typography scale (minimum 11pt, tabular numerals on telemetry/counts).
enum MeonTypography {
    static let popoverTitle = Font.system(size: 14, weight: .semibold)
    static let sectionKicker = Font.system(size: 11, weight: .semibold)
    static let rowTitle = Font.system(size: 13, weight: .semibold)
    static let rowBody = Font.system(size: 12, weight: .regular)
    static let meta = Font.system(size: 11.5, weight: .medium).monospacedDigit()
    static let telemetry = Font.system(size: 11, weight: .semibold).monospacedDigit()
}

enum MeonAccent {
    static let blue = Color(red: 0.36, green: 0.58, blue: 0.98)       // #5C94FA
    static let emerald = Color(red: 0.30, green: 0.86, blue: 0.56)    // #4CDB90
    static let emeraldGlassTint = Color(red: 0.18, green: 0.86, blue: 0.48).opacity(0.40)
    static let emeraldSolidFallback = Color(red: 0.161, green: 0.722, blue: 0.420) // #29B86B
    static let amber = Color(red: 0.98, green: 0.75, blue: 0.32)      // #FABE52
    static let violet = Color(red: 0.68, green: 0.56, blue: 1.00)     // #AD8FFF
    static let cyan = Color(red: 0.32, green: 0.82, blue: 0.92)       // #52D1EB
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.46)      // #FF7A75

    static func adaptiveBlue(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? blue : Color(red: 0.14, green: 0.41, blue: 0.88)
    }

    static func adaptiveEmerald(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? emerald : Color(red: 0.08, green: 0.58, blue: 0.33)
    }

    static func adaptiveAmber(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? amber : Color(red: 0.78, green: 0.45, blue: 0.04)
    }

    static func adaptiveViolet(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? violet : Color(red: 0.42, green: 0.28, blue: 0.86)
    }

    static func adaptiveCyan(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? cyan : Color(red: 0.05, green: 0.52, blue: 0.68)
    }

    static func adaptiveCoral(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? coral : Color(red: 0.84, green: 0.21, blue: 0.20)
    }
}

enum MeonAuroraPreset {
    case brandBlue
    case substageIndigo
    case activeEmerald
    case warningAmber

    var stops: (Color, Color, Color) {
        switch self {
        case .brandBlue:
            return (
                Color(red: 0.15, green: 0.39, blue: 0.92),
                Color(red: 0.22, green: 0.74, blue: 0.97),
                Color(red: 0.31, green: 0.27, blue: 0.90)
            )
        case .substageIndigo:
            return (
                Color(red: 0.26, green: 0.22, blue: 0.79),
                Color(red: 0.51, green: 0.55, blue: 0.97),
                Color(red: 0.43, green: 0.16, blue: 0.85)
            )
        case .activeEmerald:
            return (
                Color(red: 0.02, green: 0.59, blue: 0.41),
                Color(red: 0.20, green: 0.83, blue: 0.60),
                Color(red: 0.01, green: 0.52, blue: 0.78)
            )
        case .warningAmber:
            return (
                Color(red: 0.76, green: 0.25, blue: 0.05),
                Color(red: 0.98, green: 0.57, blue: 0.24),
                Color(red: 0.75, green: 0.09, blue: 0.36)
            )
        }
    }

    var radialAccent: Color {
        switch self {
        case .brandBlue, .substageIndigo: return MeonAccent.blue
        case .activeEmerald: return MeonAccent.emerald
        case .warningAmber: return MeonAccent.amber
        }
    }
}

struct MeonSurfaceTokens {
    let isDark: Bool
    let scrimTop: Color
    let scrimBottom: Color
    let insetCard: Color
    let insetCardEmphasized: Color
    let statusPill: Color
    let segmentTrack: Color
    let segmentThumb: Color
    let inputField: Color
    let inkPrimary: Color
    let inkSecondary: Color
    let inkTertiary: Color
    let cardBorder: Color
    let hairlineDivider: Color
    let windowTopLitStops: [Color]
    let capsuleIdleFill: Color
    let capsuleHoverFill: Color
    let capsuleIdleRim: [Color]

    static func resolved(
        colorScheme: ColorScheme,
        reduceTransparency: Bool,
        highContrast: Bool
    ) -> MeonSurfaceTokens {
        if colorScheme == .dark {
            let scrimA = reduceTransparency ? 0.98 : 0.84
            let scrimB = reduceTransparency ? 0.98 : 0.90
            return MeonSurfaceTokens(
                isDark: true,
                scrimTop: Color(white: 0.062).opacity(scrimA),
                scrimBottom: Color(white: 0.080).opacity(scrimB),
                insetCard: Color.black.opacity(reduceTransparency ? 0.38 : 0.18),
                insetCardEmphasized: Color.black.opacity(reduceTransparency ? 0.46 : 0.26),
                statusPill: Color.black.opacity(reduceTransparency ? 0.38 : 0.20),
                segmentTrack: Color.black.opacity(reduceTransparency ? 0.42 : 0.24),
                segmentThumb: Color.white.opacity(0.15),
                inputField: Color.black.opacity(reduceTransparency ? 0.48 : 0.30),
                inkPrimary: Color.white.opacity(0.96),
                inkSecondary: Color.white.opacity(0.68),
                inkTertiary: Color.white.opacity(0.50),
                cardBorder: Color.white.opacity(highContrast ? 0.28 : 0.065),
                hairlineDivider: Color.white.opacity(highContrast ? 0.20 : 0.065),
                windowTopLitStops: highContrast
                    ? [Color.white.opacity(0.44), Color.white.opacity(0.20), Color.white.opacity(0.06)]
                    : [Color.white.opacity(0.32), Color.white.opacity(0.11), Color.white.opacity(0.05)],
                capsuleIdleFill: Color.white.opacity(reduceTransparency ? 0.14 : 0.06),
                capsuleHoverFill: Color.white.opacity(reduceTransparency ? 0.22 : 0.14),
                capsuleIdleRim: [Color.white.opacity(highContrast ? 0.34 : 0.18), Color.white.opacity(0.04)]
            )
        } else {
            let scrimA = reduceTransparency ? 0.97 : 0.72
            let scrimB = reduceTransparency ? 0.97 : 0.84
            return MeonSurfaceTokens(
                isDark: false,
                scrimTop: Color.white.opacity(scrimA),
                scrimBottom: Color(white: 0.96).opacity(scrimB),
                insetCard: Color.white.opacity(reduceTransparency ? 0.92 : 0.44),
                insetCardEmphasized: Color.white.opacity(reduceTransparency ? 0.95 : 0.58),
                statusPill: Color.black.opacity(reduceTransparency ? 0.09 : 0.055),
                segmentTrack: Color.black.opacity(reduceTransparency ? 0.10 : 0.065),
                segmentThumb: Color.white.opacity(0.92),
                inputField: Color.white.opacity(reduceTransparency ? 0.95 : 0.72),
                inkPrimary: Color.black.opacity(0.90),
                inkSecondary: Color.black.opacity(0.66),
                inkTertiary: Color.black.opacity(0.55),
                cardBorder: Color.black.opacity(highContrast ? 0.24 : 0.065),
                hairlineDivider: Color.black.opacity(highContrast ? 0.16 : 0.065),
                windowTopLitStops: highContrast
                    ? [Color.white.opacity(0.92), Color.black.opacity(0.18), Color.black.opacity(0.10)]
                    : [Color.white.opacity(0.82), Color.white.opacity(0.32), Color.black.opacity(0.06)],
                capsuleIdleFill: Color.white.opacity(reduceTransparency ? 0.72 : 0.38),
                capsuleHoverFill: Color.white.opacity(reduceTransparency ? 0.88 : 0.58),
                capsuleIdleRim: [Color.white.opacity(highContrast ? 0.85 : 0.68), Color.black.opacity(highContrast ? 0.18 : 0.07)]
            )
        }
    }
}

// MARK: - Glass Grouping & Aurora Layer

struct MeonGlassGroup<Content: View>: View {
    let spacing: CGFloat
    let usesLiquidGlass: Bool
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    var body: some View {
        if #available(macOS 26.0, *), !isSnapshotRender, usesLiquidGlass, !reduceTransparency {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

struct MeonAuroraBackdropView: View {
    let preset: MeonAuroraPreset
    let isDark: Bool

    var body: some View {
        let stops = preset.stops
        ZStack {
            if #available(macOS 15.0, *) {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                        [0.0, 0.5], [0.55, 0.42], [1.0, 0.5],
                        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0],
                    ],
                    colors: [
                        stops.0.opacity(0.55), stops.1.opacity(0.48), stops.2.opacity(0.50),
                        stops.2.opacity(0.32), stops.1.opacity(0.26), stops.0.opacity(0.30),
                        Color.clear, Color.clear, Color.clear,
                    ]
                )
            } else {
                LinearGradient(
                    colors: [stops.0.opacity(0.45), stops.1.opacity(0.25), Color.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            RadialGradient(
                colors: [preset.radialAccent.opacity(isDark ? 0.18 : 0.12), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.0),
                startRadius: 10,
                endRadius: 280
            )
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Layer 3: Concentric Inset Cards, Surface Groups & Liquid Glass Specular Rim

/// Two-pixel corner-modulated specular rim (`↖↘` bright diagonal key/caustic, `↗↙` recessed cut)
/// matching macOS 26 Liquid Glass optics across popovers, live toasts, and preview stages.
struct MeonLiquidGlassRim: View {
    let cornerRadius: CGFloat
    let isDark: Bool
    var highContrast: Bool = false

    var body: some View {
        let lineWidth: CGFloat = 0.6
        let peakOpacity: Double = highContrast ? 0.88 : (isDark ? 0.78 : 0.94)
        let innerOpacity: Double = highContrast ? 0.32 : (isDark ? 0.24 : 0.36)
        let edgeLevel: Double = isDark ? 0.32 : 0.44
        let cornerCut: Double = 0.90
        let spreadRadius = max(38, cornerRadius * 3.5)

        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(peakOpacity), lineWidth: lineWidth)
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .inset(by: lineWidth)
                .strokeBorder(Color.white.opacity(innerOpacity), lineWidth: lineWidth)
        }
        .mask {
            ZStack {
                Color.white.opacity(edgeLevel)
                RadialGradient(colors: [.white, .white.opacity(0)], center: .topLeading, startRadius: 0, endRadius: spreadRadius)
                RadialGradient(colors: [.white, .white.opacity(0)], center: .bottomTrailing, startRadius: 0, endRadius: spreadRadius)
                RadialGradient(colors: [.white.opacity(cornerCut), .white.opacity(0)], center: .topTrailing, startRadius: 0, endRadius: spreadRadius)
                    .blendMode(.destinationOut)
                RadialGradient(colors: [.white.opacity(cornerCut), .white.opacity(0)], center: .bottomLeading, startRadius: 0, endRadius: spreadRadius)
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
        }
        .allowsHitTesting(false)
    }
}

struct MeonInsetCard<Content: View>: View {
    /// Concentric default (`24pt` outer shell - `12pt` padding = `12pt` inner card).
    var radius: CGFloat = MeonRadius.md
    var padding: CGFloat = 12
    var accentBorder: Color? = nil
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tokens.insetCard, in: shape)
            .overlay(
                shape.strokeBorder(accentBorder ?? tokens.cardBorder, lineWidth: accentBorder == nil ? 0.5 : 0.75)
            )
    }
}

/// Grouped surface container ("Surfaces over Borders") for multi-row lists separated by `MeonHairlineDivider`.
/// Avoids wrapping every individual list item in its own bordered box.
struct MeonSurfaceGroup<Content: View>: View {
    var radius: CGFloat = MeonRadius.md
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tokens.insetCard, in: shape)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(tokens.cardBorder, lineWidth: 0.5)
        )
    }
}

struct MeonHairlineDivider: View {
    var horizontalInset: CGFloat = 10

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
        Rectangle()
            .fill(tokens.hairlineDivider)
            .frame(height: 0.5)
            .padding(.horizontal, horizontalInset)
    }
}

// MARK: - Symmetrical Dual Concentric Ring & Shimmer

struct MeonConcentricRingGlyph: View {
    let outerFraction: Double
    let outerColor: Color
    let innerFraction: Double?
    let innerColor: Color
    var size: CGFloat = 18

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let track = colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.11)
        let outerTrim = max(0.03, min(1.0, outerFraction))
        let outerLine = max(1.8, size * 0.13)
        let innerLine = max(1.6, size * 0.11)
        let innerSize = size * 0.56

        ZStack {
            Circle()
                .stroke(track, lineWidth: outerLine)
            Circle()
                .trim(from: 0, to: outerTrim)
                .stroke(outerColor, style: StrokeStyle(lineWidth: outerLine, lineCap: .round))
                .rotationEffect(.degrees(-90))

            if let innerFraction {
                let innerTrim = max(0.03, min(1.0, innerFraction))
                Circle()
                    .stroke(track, lineWidth: innerLine)
                    .frame(width: innerSize, height: innerSize)
                Circle()
                    .trim(from: 0, to: innerTrim)
                    .stroke(innerColor, style: StrokeStyle(lineWidth: innerLine, lineCap: .round))
                    .frame(width: innerSize, height: innerSize)
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
    }
}

struct MeonShimmerText: View {
    let text: String
    let active: Bool
    var font: Font = .system(size: 11, weight: .medium)
    var baseColor: Color = .primary
    var highlightColor: Color = MeonAccent.cyan

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    var body: some View {
        let animates = active && !reduceMotion && !isSnapshotRender
        Text(text)
            .font(font)
            .foregroundStyle(baseColor)
            .lineLimit(1)
            .overlay {
                if animates {
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                        let cycle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
                        let phase = CGFloat(cycle * 1.8 - 0.6)
                        GeometryReader { geo in
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: highlightColor.opacity(0.85), location: 0.5),
                                    .init(color: .clear, location: 1.0),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: max(28, geo.size.width * 0.42))
                            .offset(x: phase * (geo.size.width + 40))
                        }
                        .mask(Text(text).font(font).lineLimit(1))
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}

// MARK: - Layer 4: Badges, Status Pills, Segmented Tracks & Glass Buttons

struct MeonLuminousBadge: View {
    let text: String
    var tint: Color = MeonAccent.emeraldGlassTint
    var solidFallback: Color = MeonAccent.emeraldSolidFallback
    let usesLiquidGlass: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    var body: some View {
        let label = Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.98))
            .padding(.horizontal, 8)
            .frame(height: 20)

        if colorScheme == .dark, #available(macOS 26.0, *), !isSnapshotRender, usesLiquidGlass, !reduceTransparency {
            label
                .glassEffect(.clear.tint(tint).interactive(false), in: Capsule(style: .continuous))
                .materialActiveAppearance(.active)
                .environment(\.appearsActive, true)
        } else if colorScheme == .light {
            label
                .background(solidFallback, in: Capsule(style: .continuous))
        } else {
            label
                .background(
                    LinearGradient(
                        colors: [solidFallback.opacity(0.95), solidFallback.opacity(0.78)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Capsule(style: .continuous)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
                )
        }
    }
}

struct MeonStatusPill: View {
    let dotColor: Color
    let text: String
    var glow: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
                .shadow(color: glow ? dotColor.opacity(0.65) : .clear, radius: 3)
            Text(text)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(tokens.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(tokens.statusPill, in: RoundedRectangle(cornerRadius: MeonRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MeonRadius.sm, style: .continuous)
                .strokeBorder(tokens.cardBorder, lineWidth: 0.5)
        )
    }
}

struct MeonSegmentedPillPicker<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selection: Option
    var compact: Bool = false

    @Namespace private var thumbNamespace
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tokens = MeonSurfaceTokens.resolved(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            highContrast: contrast == .increased
        )
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let selected = selection == value
                Button {
                    guard selection != value else { return }
                    if reduceMotion {
                        selection = value
                    } else {
                        withAnimation(MeonMotion.tabSpring) {
                            selection = value
                        }
                    }
                } label: {
                    Text(title)
                        .font(.system(size: compact ? 10.5 : 11.5, weight: selected ? .semibold : .medium).monospacedDigit())
                        .foregroundStyle(selected ? tokens.inkPrimary : tokens.inkSecondary)
                        .padding(.horizontal, compact ? 9 : 11)
                        .frame(height: compact ? 22 : 24)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: compact ? 7 : 8, style: .continuous)
                                    .fill(tokens.segmentThumb)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: compact ? 7 : 8, style: .continuous)
                                            .strokeBorder(tokens.cardBorder, lineWidth: 0.5)
                                    )
                                    .matchedGeometryEffect(id: "meonSegmentThumb", in: thumbNamespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(tokens.segmentTrack, in: RoundedRectangle(cornerRadius: compact ? 9 : 10, style: .continuous))
    }
}

enum MeonGlassButtonKind {
    case primary
    case secondary
    case compactPrimary
    case compactSecondary
    case circularIcon
}

struct MeonGlassButtonStyle: ButtonStyle {
    let kind: MeonGlassButtonKind
    let usesLiquidGlass: Bool
    var accentTint: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    func makeBody(configuration: Configuration) -> some View {
        MeonGlassButtonBody(
            configuration: configuration,
            kind: kind,
            usesLiquidGlass: usesLiquidGlass && !isSnapshotRender,
            accentTint: accentTint,
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            reduceMotion: reduceMotion,
            highContrast: contrast == .increased,
            isEnabled: isEnabled
        )
    }
}

private struct MeonGlassButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let kind: MeonGlassButtonKind
    let usesLiquidGlass: Bool
    let accentTint: Color?
    let colorScheme: ColorScheme
    let reduceTransparency: Bool
    let reduceMotion: Bool
    let highContrast: Bool
    let isEnabled: Bool

    @State private var isHovered = false

    private var isPrimary: Bool { kind == .primary || kind == .compactPrimary }
    private var isCircular: Bool { kind == .circularIcon }

    private var height: CGFloat {
        switch kind {
        case .primary, .secondary: return 36
        case .compactPrimary, .compactSecondary: return 26
        case .circularIcon: return 28
        }
    }

    private var cornerRadius: CGFloat {
        switch kind {
        case .primary, .secondary: return 11
        case .compactPrimary, .compactSecondary: return 8
        case .circularIcon: return 14
        }
    }

    var body: some View {
        let pressed = configuration.isPressed
        // Zero hover scale jitter; tactile 90ms scale-down only on active press.
        let scale: CGFloat = reduceMotion ? 1.0 : (pressed ? (isCircular ? 0.95 : 0.98) : 1.0)

        let baseContent = configuration.label
            .font(.system(size: isCircular ? 11.5 : (kind == .compactPrimary || kind == .compactSecondary ? 11.5 : 12.5), weight: .semibold))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, isCircular ? 0 : (kind == .compactPrimary || kind == .compactSecondary ? 10 : 14))
            .frame(width: isCircular ? 28 : nil, height: height)

        Group {
            if isCircular {
                styledBackground(baseContent, shape: Circle(), pressed: pressed)
                    .contentShape(Circle())
            } else {
                let btnShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                styledBackground(
                    baseContent,
                    shape: btnShape,
                    pressed: pressed
                )
                .contentShape(btnShape)
            }
        }
        .scaleEffect(scale)
        .animation(reduceMotion ? nil : MeonMotion.hoverMicro, value: isHovered)
        .animation(reduceMotion ? nil : MeonMotion.pressMicro, value: pressed)
        .onHover { isHovered = $0 }
    }

    private var foregroundColor: Color {
        if !isEnabled {
            return colorScheme == .dark ? Color.white.opacity(0.35) : Color.black.opacity(0.35)
        }
        if isPrimary && accentTint == nil {
            return colorScheme == .dark ? Color(red: 0.06, green: 0.06, blue: 0.06) : Color.white
        }
        if isPrimary {
            return Color.white.opacity(0.96)
        }
        return colorScheme == .dark ? Color.white.opacity(isHovered ? 0.98 : 0.88) : Color.black.opacity(0.86)
    }

    @ViewBuilder
    private func styledBackground<S: InsettableShape>(_ content: some View, shape: S, pressed: Bool) -> some View {
        let tintColor: Color = {
            if let accentTint {
                let opacity = pressed ? 0.88 : (isHovered ? 0.78 : (isPrimary ? 0.72 : 0.22))
                return accentTint.opacity(isEnabled ? opacity : 0.18)
            }
            if isPrimary {
                if colorScheme == .dark {
                    let w = !isEnabled ? 0.38 : (pressed ? 0.80 : (isHovered ? 0.98 : 0.92))
                    return Color.white.opacity(w)
                } else {
                    let opacity = !isEnabled ? 0.35 : (pressed ? 0.85 : (isHovered ? 0.95 : 0.88))
                    return MeonAccent.adaptiveBlue(colorScheme).opacity(opacity)
                }
            } else {
                let baseAlpha: Double = colorScheme == .dark
                    ? (!isEnabled ? 0.04 : (pressed ? 0.20 : (isHovered ? 0.15 : 0.09)))
                    : (!isEnabled ? 0.04 : (pressed ? 0.16 : (isHovered ? 0.12 : 0.07)))
                return (colorScheme == .dark ? Color.white : Color.black).opacity(baseAlpha)
            }
        }()

        if #available(macOS 26.0, *), usesLiquidGlass, !reduceTransparency {
            content
                .glassEffect(.clear.tint(tintColor).interactive(true), in: shape)
                .materialActiveAppearance(.active)
                .environment(\.appearsActive, true)
                .overlay {
                    if highContrast {
                        shape.strokeBorder(Color.white.opacity(0.30), lineWidth: 0.5)
                    }
                }
        } else {
            content
                .background(tintColor, in: shape)
                .overlay(
                    shape.strokeBorder(
                        (colorScheme == .dark ? Color.white : Color.black).opacity(highContrast ? 0.30 : 0.16),
                        lineWidth: 0.5
                    )
                )
        }
    }
}

/// High-contrast macOS switch that stays vivid and legible in both Light/Dark modes and non-activating panels.
struct MeonNativeSwitchStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        let trackFill: Color = {
            if on {
                return colorScheme == .dark
                    ? Color(red: 0.20, green: 0.84, blue: 0.46)
                    : Color(red: 0.16, green: 0.76, blue: 0.40)
            }
            return colorScheme == .dark
                ? Color.white.opacity(0.24)
                : Color.black.opacity(0.20)
        }()
        let borderColor: Color = colorScheme == .dark
            ? Color.white.opacity(on ? 0.18 : 0.14)
            : Color.black.opacity(on ? 0.08 : 0.12)

        Button {
            configuration.isOn.toggle()
        } label: {
            Capsule(style: .continuous)
                .fill(trackFill)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(borderColor, lineWidth: 0.5)
                )
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle()
                        .fill(Color.white)
                        .shadow(color: Color.black.opacity(0.22), radius: 1.5, x: 0, y: 0.75)
                        .frame(width: 13, height: 13)
                        .padding(2)
                }
                .frame(width: 30, height: 17)
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.82), value: on)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1.0 : 0.45)
        .accessibilityValue(on ? "开" : "关")
    }
}

extension View {
    func meonGlassTextShadow(colorScheme: ColorScheme, enabled: Bool) -> some View {
        shadow(
            color: enabled
                ? (colorScheme == .dark ? Color.black.opacity(0.32) : Color.white.opacity(0.45))
                : .clear,
            radius: enabled ? 2 : 0,
            x: 0,
            y: enabled ? 0.5 : 0
        )
    }
}
