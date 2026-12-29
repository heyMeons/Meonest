import AppKit
import SwiftUI

// QuotaView-inspired Settings rhythm: neutral canvas/card palette, 52pt rows,
// 24pt section breathing room, concentric 24pt -> 14pt Liquid Glass nesting.
enum MeonSettingsMetrics {
    static let windowWidth: CGFloat = 780
    static let windowHeight: CGFloat = 620
    static let minWindowHeight: CGFloat = 580
    static let sidebarWidth: CGFloat = 188
    static let headerHeight: CGFloat = 52
    static let outerCornerRadius: CGFloat = 24
    static let quitButtonInset: CGFloat = 10
    static let quitButtonCornerRadius: CGFloat = outerCornerRadius - quitButtonInset // 14pt concentric
    static let contentMaxWidth: CGFloat = 540
    static let contentInset: CGFloat = 24
    static let pageTopInset: CGFloat = 24
    static let pageBottomInset: CGFloat = 28
    static let sectionSpacing: CGFloat = 24
    static let itemSpacing: CGFloat = 12
    static let headingSpacing: CGFloat = 8
    static let cardInset: CGFloat = 10
    static let cardCornerRadius: CGFloat = 12
    static let rowMinHeight: CGFloat = 52
    static let rowVerticalInset: CGFloat = 8
    static let detailIconSize: CGFloat = 20
    static let agentIconSize: CGFloat = 26
    static let iconGap: CGFloat = 11
    static let iconInset: CGFloat = 11
    static let titleFont = Font.system(size: 13, weight: .medium)
    static let detailFont = Font.system(size: 12)
}

enum MeonSettingsPalette {
    static let canvas = adaptive(
        light: NSColor(srgbRed: 0.965, green: 0.965, blue: 0.965, alpha: 1),
        dark: NSColor(srgbRed: 30.0 / 255.0, green: 30.0 / 255.0, blue: 30.0 / 255.0, alpha: 1)
    )
    static let group = adaptive(
        light: .controlBackgroundColor,
        dark: NSColor(srgbRed: 42.0 / 255.0, green: 42.0 / 255.0, blue: 42.0 / 255.0, alpha: 1)
    )
    static let sidebarFallback = adaptive(
        light: NSColor(srgbRed: 0.925, green: 0.925, blue: 0.935, alpha: 1),
        dark: NSColor(srgbRed: 24.0 / 255.0, green: 24.0 / 255.0, blue: 26.0 / 255.0, alpha: 1)
    )

    private static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }
}

private struct MeonSettingsVisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .sidebar
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        if view.material != material { view.material = material }
        if view.blendingMode != blendingMode { view.blendingMode = blendingMode }
    }
}

struct MeonSettingsSidebarBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    var body: some View {
        Group {
            if isSnapshotRender || reduceTransparency {
                Rectangle().fill(MeonSettingsPalette.sidebarFallback)
            } else {
                MeonSettingsVisualEffectView(material: .sidebar, blendingMode: .behindWindow)
            }
        }
        .allowsHitTesting(false)
    }
}

struct MeonSettingsBadgeIcon: View {
    enum Style {
        /// Colorful System-Settings navigation icon in left sidebar.
        case sidebar
        /// Quiet 85:10:5 monochrome graphite badge inside detail cards.
        case row
    }

    let symbol: String
    var color: Color = Color(nsColor: .systemGray)
    var size: CGFloat = MeonSettingsMetrics.detailIconSize
    var style: Style = .row

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var inset: CGFloat { (size * 3.0 / 22.0).rounded() }
    private var symbolSize: CGFloat { max(10, size - inset * 2.0) }
    private var cornerRadius: CGFloat { size * 5.0 / 22.0 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Image(systemName: symbol)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: symbolSize, weight: .medium))
            .foregroundStyle(style == .sidebar ? Color.white : Color.primary.opacity(0.76))
            .frame(width: symbolSize, height: symbolSize)
            .padding(inset)
            .frame(width: size, height: size)
            .fixedSize()
            .background {
                if style == .sidebar {
                    shape.fill(color.gradient)
                } else {
                    shape.fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                }
            }
            .overlay {
                if style == .sidebar {
                    shape.strokeBorder(.white.opacity(contrast == .increased ? 0.55 : 0.18), lineWidth: 0.5)
                } else {
                    shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.25 : 0.06), lineWidth: 0.5)
                }
            }
            .accessibilityHidden(true)
    }
}

struct MeonSettingsSection<Content: View, Accessory: View>: View {
    let title: String
    let accessory: Accessory
    let content: Content

    init(
        title: String,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    init(
        title: String,
        @ViewBuilder content: () -> Content
    ) where Accessory == EmptyView {
        self.title = title
        self.accessory = EmptyView()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MeonSettingsMetrics.headingSpacing) {
            HStack(alignment: .center, spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 8)

                accessory
            }
            .padding(.horizontal, MeonSettingsMetrics.cardInset)

            VStack(alignment: .leading, spacing: MeonSettingsMetrics.itemSpacing) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MeonSettingsCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MeonSettingsMetrics.cardCornerRadius, style: .continuous)
        let borderColor = contrast == .increased
            ? Color(nsColor: .separatorColor)
            : (colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.06))

        VStack(spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MeonSettingsPalette.group, in: shape)
        .overlay(
            shape.strokeBorder(borderColor, lineWidth: contrast == .increased ? 1.0 : 0.5)
        )
        .clipShape(shape)
    }
}

struct MeonSettingsRow<Icon: View, Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: MeonSettingsMetrics.iconGap) {
            icon()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(MeonSettingsMetrics.titleFont)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(MeonSettingsMetrics.detailFont)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
                .controlSize(.small)
        }
        .padding(.leading, MeonSettingsMetrics.iconInset)
        .padding(.trailing, MeonSettingsMetrics.cardInset)
        .padding(.vertical, MeonSettingsMetrics.rowVerticalInset)
        .frame(maxWidth: .infinity, minHeight: MeonSettingsMetrics.rowMinHeight)
        .contentShape(Rectangle())
    }
}

struct MeonSettingsSymbolRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    var iconColor: Color = Color(nsColor: .systemGray)
    @ViewBuilder let control: () -> Control

    var body: some View {
        MeonSettingsRow(title: title, subtitle: subtitle) {
            if let symbol {
                MeonSettingsBadgeIcon(symbol: symbol, color: iconColor, size: MeonSettingsMetrics.detailIconSize)
            }
        } control: {
            control()
        }
    }
}

struct MeonSettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor).opacity(0.65))
            .frame(height: 0.5)
            .padding(.horizontal, MeonSettingsMetrics.cardInset)
            .accessibilityHidden(true)
    }
}

struct MeonSettingsNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(MeonSettingsMetrics.detailFont)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, MeonSettingsMetrics.cardInset)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MeonSettingsSidebarRowButtonStyle: ButtonStyle {
    let selected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let fillOpacity: Double = {
            if configuration.isPressed { return colorScheme == .dark ? 0.18 : 0.13 }
            if selected { return colorScheme == .dark ? 0.14 : 0.09 }
            if hovered { return colorScheme == .dark ? 0.07 : 0.05 }
            return 0
        }()

        configuration.label
            .background(Color.primary.opacity(fillOpacity), in: shape)
            .contentShape(shape)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: hovered)
            .onHover { hovered = $0 }
            .onDisappear { hovered = false }
    }
}

struct MeonSettingsHistoryCapsule: ViewModifier {
    let interactive: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), !isSnapshotRender, !reduceTransparency {
            content
                .glassEffect(.clear.interactive(interactive), in: Capsule())
        } else {
            content
                .background {
                    if reduceTransparency || isSnapshotRender {
                        Capsule().fill(MeonSettingsPalette.group)
                    } else {
                        Capsule().fill(.regularMaterial)
                    }
                }
                .overlay {
                    Capsule()
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10),
                            lineWidth: 0.5
                        )
                        .allowsHitTesting(false)
                }
        }
    }
}

struct MeonSettingsDestructiveGlassButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.meonIsSnapshotRender) private var isSnapshotRender
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: MeonSettingsMetrics.quitButtonCornerRadius, style: .continuous)
        let ink = colorScheme == .light
            ? Color(red: 0.58, green: 0.10, blue: 0.13)
            : Color(red: 1.0, green: 0.80, blue: 0.79)
        let tintOpacity: Double = colorScheme == .light
            ? (pressed ? 0.28 : (hovered ? 0.21 : 0.14))
            : (pressed ? 0.36 : (hovered ? 0.28 : 0.18))
        let tint = Color(nsColor: .systemRed).opacity(tintOpacity)

        let label = configuration.label
            .foregroundStyle(ink)
            .contentShape(shape)

        Group {
            if #available(macOS 26.0, *), !isSnapshotRender, !reduceTransparency {
                label
                    .glassEffect(.clear.tint(tint).interactive(true), in: shape)
            } else {
                label
                    .background {
                        if reduceTransparency || isSnapshotRender {
                            shape.fill(MeonSettingsPalette.group)
                        } else {
                            shape.fill(.regularMaterial)
                        }
                        shape.fill(tint)
                    }
                    .overlay(
                        shape.strokeBorder(Color(nsColor: .systemRed).opacity(colorScheme == .dark ? 0.28 : 0.22), lineWidth: 0.5)
                    )
                    .clipShape(shape)
            }
        }
        .scaleEffect(reduceMotion ? 1.0 : (pressed ? 0.98 : 1.0))
        .animation(reduceMotion ? nil : MeonMotion.hoverMicro, value: hovered)
        .animation(reduceMotion ? nil : MeonMotion.pressMicro, value: pressed)
        .onHover { hovered = $0 }
        .onDisappear { hovered = false }
    }
}

// MARK: - QuotaView Appearance, Tick Slider & Radio Controls

struct MeonSettingsRadioRow: View {
    let title: String
    var subtitle: String? = nil
    let selected: Bool
    var symbol: String? = nil
    var iconColor: Color = Color(nsColor: .systemBlue)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MeonSettingsRow(title: title, subtitle: subtitle) {
                if let symbol {
                    MeonSettingsBadgeIcon(symbol: symbol, color: iconColor, size: MeonSettingsMetrics.detailIconSize)
                }
            } control: {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(selected ? Color.accentColor : Color(nsColor: .tertiaryLabelColor))
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct MeonSettingsTickSlider: View {
    let title: String
    var subtitle: String? = nil
    let symbol: String
    var iconColor: Color = Color(nsColor: .systemBlue)
    @Binding var value: Double
    let range: ClosedRange<Double>
    let leadingLabel: String
    let trailingLabel: String
    var tickCount: Int = 5

    private var percentText: String {
        let span = max(0.001, range.upperBound - range.lowerBound)
        let rawPct = (value - range.lowerBound) / span * 100.0
        let pct = rawPct.isFinite ? Int(rawPct.rounded()) : 0
        return "\(max(0, min(100, pct)))%"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: MeonSettingsMetrics.iconGap) {
                MeonSettingsBadgeIcon(symbol: symbol, color: iconColor, size: MeonSettingsMetrics.detailIconSize)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(MeonSettingsMetrics.titleFont)
                        .foregroundStyle(.primary)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(MeonSettingsMetrics.detailFont)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text(percentText)
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

            VStack(spacing: 3) {
                Slider(value: $value, in: range)
                    .controlSize(.small)

                HStack {
                    ForEach(0..<tickCount, id: \.self) { idx in
                        if idx > 0 { Spacer() }
                        Capsule()
                            .fill(Color(nsColor: .tertiaryLabelColor).opacity(0.55))
                            .frame(width: 1.5, height: idx == 0 || idx == tickCount - 1 ? 6 : 4)
                    }
                }
                .padding(.horizontal, 8.5)

                HStack {
                    Text(leadingLabel)
                    Spacer()
                    Text(trailingLabel)
                }
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }
            .padding(.leading, MeonSettingsMetrics.detailIconSize + MeonSettingsMetrics.iconGap)
        }
        .padding(.leading, MeonSettingsMetrics.iconInset)
        .padding(.trailing, MeonSettingsMetrics.cardInset)
        .padding(.vertical, 10)
    }
}

struct MeonAppearanceThumbnail: View {
    let modeRawValue: String // "light" | "dark" | "system"
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            if modeRawValue == "system" {
                abstractWindowTile(dark: false).mask {
                    HStack(spacing: 0) { Rectangle(); Color.clear }
                }
                abstractWindowTile(dark: true).mask {
                    HStack(spacing: 0) { Color.clear; Rectangle() }
                }
            } else {
                abstractWindowTile(dark: modeRawValue == "dark")
            }
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                Color.black.opacity(colorScheme == .dark ? 0.28 : 0.10),
                lineWidth: 0.5
            )
        }
        .accessibilityHidden(true)
    }

    private func abstractWindowTile(dark: Bool) -> some View {
        GeometryReader { geometry in
            let w = max(1, geometry.size.width)
            let h = max(1, geometry.size.height)
            let insetX = max(10, w * 0.14)
            let insetY = max(8, h * 0.18)
            let windowShape = RoundedRectangle(cornerRadius: 7, style: .continuous)

            let canvasColors: [Color] = dark
                ? [Color(white: 0.245), Color(white: 0.205)]
                : [Color(white: 0.93), Color(white: 0.89)]
            let titlebarFill = dark ? Color(white: 0.155) : Color(white: 0.965)
            let bodyFill = dark ? Color(white: 0.115) : Color.white
            let windowRim = dark ? Color.white.opacity(0.06) : Color.black.opacity(0.06)
            let hairline = dark ? Color.white.opacity(0.07) : Color.black.opacity(0.06)
            let dotFill = dark ? Color.white.opacity(0.28) : Color.black.opacity(0.20)
            let primaryBarFill = dark ? Color.white.opacity(0.32) : Color.black.opacity(0.20)
            let secondaryBarFill = dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)

            ZStack(alignment: .topLeading) {
                LinearGradient(colors: canvasColors, startPoint: .top, endPoint: .bottom)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { _ in
                            Circle().fill(dotFill).frame(width: 3.5, height: 3.5)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 7)
                    .frame(height: 13)
                    .background(titlebarFill)

                    Rectangle().fill(hairline).frame(height: 0.5)

                    VStack(alignment: .leading, spacing: 4) {
                        Capsule().fill(primaryBarFill).frame(width: 30, height: 4)
                        Capsule().fill(secondaryBarFill).frame(width: 20, height: 3)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 7)
                    .padding(.top, 7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(bodyFill)
                }
                .frame(width: w + 16, height: h + 16, alignment: .topLeading)
                .clipShape(windowShape)
                .overlay { windowShape.strokeBorder(windowRim, lineWidth: 0.5) }
                .shadow(color: Color.black.opacity(dark ? 0.34 : 0.10), radius: dark ? 5 : 4, y: 1.5)
                .offset(x: insetX, y: insetY)
            }
            .frame(width: w, height: h)
            .clipped()
        }
    }
}

/// Crisp macOS switch style that maintains clear Accent-ON vs Quiet-Neutral-OFF visual polarity
/// across dark/light appearances even when the Settings window is unfocused while testing the Dock.
struct MeonAccentSwitchStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn
        let offTrack = colorScheme == .dark
            ? Color.white.opacity(0.14)
            : Color.black.opacity(0.11)
        let trackFill = isOn ? Color.accentColor : offTrack

        Button {
            withAnimation(.spring(response: 0.20, dampingFraction: 0.86)) {
                configuration.isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(trackFill)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isOn ? Color.white.opacity(0.14) : Color.primary.opacity(0.08),
                                lineWidth: 0.5
                            )
                    )

                Circle()
                    .fill(Color.white)
                    .frame(width: 14.5, height: 14.5)
                    .shadow(color: Color.black.opacity(0.22), radius: 1.2, y: 0.6)
                    .padding(2)
            }
            .frame(width: 32, height: 18.5)
            .opacity(isEnabled ? 1.0 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? "已开启" : "已关闭")
    }
}
