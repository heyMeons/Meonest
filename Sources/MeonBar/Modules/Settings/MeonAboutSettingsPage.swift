import AppKit
import SwiftUI

// MARK: - Meon Suite "About" Page (Playful Trio Sticker Stage + Shared-'n' Fusion + Flat Ecosystem Flow)

struct MeonAboutSettingsPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hoveredProduct: MeonSuiteProduct? = nil

    private var versionAndBuildLabel: String {
        let short = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
        let build = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
        return "v\(short) (\(build))"
    }

    private var buildDateLabel: String? {
        guard let exe = Bundle.main.executableURL,
              let date = try? exe.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "构建于 \(formatter.string(from: date))"
    }

    private var copyrightText: String {
        if let raw = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String,
           !raw.isEmpty {
            return raw.replacingOccurrences(of: "MeonBar", with: "Meonest")
        }
        return "Copyright © 2026 Meon · 基于 Tungsten Edge、QuotaView 与 Remote Control 构建 (GPL-3.0 / AGPL-3.0)"
    }

    private var mascotBlue: Color {
        colorScheme == .dark
            ? Color(red: 0.36, green: 0.64, blue: 1.00)
            : Color(red: 0.12, green: 0.43, blue: 0.94)
    }

    private var propOrange: Color {
        colorScheme == .dark
            ? Color(red: 1.00, green: 0.57, blue: 0.21)
            : Color(red: 0.92, green: 0.45, blue: 0.10)
    }

    private var stagePrimaryInk: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.97, blue: 1.00)
            : Color(red: 0.08, green: 0.12, blue: 0.20)
    }

    private var stageSecondaryInk: Color {
        colorScheme == .dark
            ? Color(red: 0.75, green: 0.81, blue: 0.90)
            : Color(red: 0.22, green: 0.29, blue: 0.41)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            heroStickerStage

            familyNamingSection

            ecosystemCompositionSection

            buildAndOpenSourceSection
        }
    }

    // MARK: - 1. Hero Trio Sticker Stage (All 3 Faces & Orange Props 100% Unoccluded + Named Together)

    private var heroStickerStage: some View {
        let stageShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [
                        Color(red: 0.105, green: 0.135, blue: 0.20),
                        Color(red: 0.08, green: 0.105, blue: 0.155),
                    ]
                    : [
                        Color(red: 0.938, green: 0.958, blue: 0.988),
                        Color(red: 0.884, green: 0.916, blue: 0.966),
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            MeonIconSkyMotifsBackdrop(isDark: colorScheme == .dark, propOrange: propOrange)
                .allowsHitTesting(false)

            VStack(spacing: 12) {
                // Three die-cut stickers grouped in a playful open arc — zero occlusion on eyes or props
                HStack(alignment: .bottom, spacing: 18) {
                    heroStickerItem(
                        product: .meonow,
                        roleTag: "手机端",
                        side: 64,
                        cornerRadius: 15,
                        borderWidth: 2.8,
                        tilt: -4.5,
                        isPrimary: false
                    )

                    heroStickerItem(
                        product: .meonest,
                        roleTag: "桌面端",
                        side: 78,
                        cornerRadius: 18,
                        borderWidth: 3.2,
                        tilt: 0.0,
                        isPrimary: true
                    )

                    heroStickerItem(
                        product: .meonum,
                        roleTag: "手表端",
                        side: 64,
                        cornerRadius: 15,
                        borderWidth: 2.8,
                        tilt: 4.5,
                        isPrimary: false
                    )
                }

                VStack(spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Meonest")
                            .font(.system(size: 22, weight: .bold))
                            .tracking(-0.35)
                            .foregroundStyle(stagePrimaryInk)

                        Text(versionAndBuildLabel)
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(stagePrimaryInk.opacity(0.78))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.11) : Color.white.opacity(0.78))
                            )
                            .textSelection(.enabled)
                    }

                    Text("常驻 Mac 底部的液态玻璃小窝，安放你的 AI 任务、额度与跨端远控")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(stageSecondaryInk)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 15)
            .frame(maxWidth: .infinity)
        }
        .clipShape(stageShape)
        .overlay(
            stageShape.strokeBorder(
                colorScheme == .dark ? Color.white.opacity(0.10) : Color(red: 0.16, green: 0.24, blue: 0.38).opacity(0.10),
                lineWidth: 0.75
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Meon 三端产品家族图标与版本信息")
    }

    private func heroStickerItem(
        product: MeonSuiteProduct,
        roleTag: String,
        side: CGFloat,
        cornerRadius: CGFloat,
        borderWidth: CGFloat,
        tilt: Double,
        isPrimary: Bool
    ) -> some View {
        let isHovered = hoveredProduct == product
        let tileShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let outerShape = RoundedRectangle(cornerRadius: cornerRadius + borderWidth, style: .continuous)

        return VStack(spacing: 6) {
            Image(nsImage: MeonBrandAssets.suiteSquareIcon(for: product))
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .scaledToFill()
                .frame(width: side, height: side)
                .clipShape(tileShape)
                .padding(borderWidth)
                .background(Color.white, in: outerShape)
                .overlay(
                    outerShape.strokeBorder(
                        isPrimary
                            ? propOrange.opacity(colorScheme == .dark ? 0.80 : 0.65)
                            : Color.black.opacity(colorScheme == .dark ? 0.22 : 0.08),
                        lineWidth: isPrimary ? 1.4 : 0.6
                    )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.13),
                    radius: isPrimary ? 8 : 5,
                    y: isPrimary ? 3.5 : 2.5
                )
                .rotationEffect(.degrees(isHovered ? 0 : tilt))
                .offset(y: isHovered ? -3 : 0)
                .animation(reduceMotion ? nil : MeonMotion.hoverMicro, value: isHovered)

            HStack(spacing: 4) {
                if isPrimary {
                    Circle()
                        .fill(propOrange)
                        .frame(width: 5, height: 5)
                }
                Text(product.displayName)
                    .font(.system(size: 12, weight: isPrimary ? .bold : .semibold))
                    .foregroundStyle(stagePrimaryInk)
                Text(roleTag)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(stageSecondaryInk)
            }
        }
        .onHover { hovering in
            if hovering {
                hoveredProduct = product
            } else if hoveredProduct == product {
                hoveredProduct = nil
            }
        }
    }

    // MARK: - 2. Shared-'n' Naming & 3-Product Lineup (Concise, Zero Self-Narration, Rare [n] Highlight)

    private var familyNamingSection: some View {
        MeonSettingsSection(title: "名字怎么来的 · 家族三端") {
            MeonSettingsNote(
                text: "个人词根 Meon 与三个英文动作词共用尾字母 n 咬合成词，念起来圆润轻快，一眼看懂每端各司其职："
            )

            MeonSettingsCard {
                ForEach(Array(MeonSuiteCatalog.all.enumerated()), id: \.element.product) { index, item in
                    if index > 0 {
                        MeonSettingsDivider()
                    }
                    productMatrixRow(item)
                }
            }
        }
    }

    private func productMatrixRow(_ item: MeonSuiteCatalog.Entry) -> some View {
        let iconShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let isCurrentApp = item.product == .meonest

        return HStack(alignment: .center, spacing: 12) {
            Image(nsImage: MeonBrandAssets.suiteSquareIcon(for: item.product))
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 40, height: 40)
                .clipShape(iconShape)
                .overlay(
                    iconShape.strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08),
                        lineWidth: 0.6
                    )
                )

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 7) {
                    Text(item.product.displayName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.primary)

                    Text(item.platformLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    if isCurrentApp {
                        Text("本机")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(mascotBlue)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(
                                mascotBlue.opacity(colorScheme == .dark ? 0.16 : 0.10),
                                in: Capsule(style: .continuous)
                            )
                    }

                    Spacer(minLength: 4)

                    MeonCompactWordEquation(
                        suffixAfterN: item.suffixAfterN,
                        englishWord: item.englishWord,
                        chineseKeyword: item.chineseKeyword,
                        mascotBlue: mascotBlue,
                        propOrange: propOrange,
                        isDark: colorScheme == .dark
                    )
                }

                Text(item.oneLineValue)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - 3. Ecosystem Composition (Single-Layer Flat Stage + Die-Cut Orange Prop Stickers + Vector Arcs)

    private var ecosystemCompositionSection: some View {
        MeonSettingsSection(title: "一窝双端 · 生态协同") {
            MeonSettingsCard {
                MeonFlatEcosystemStage(
                    mascotBlue: mascotBlue,
                    propOrange: propOrange,
                    isDark: colorScheme == .dark
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
        }
    }

    // MARK: - 4. Build Metadata & Open-Source Attribution (Consistent Card Surface + Clean Single-Line License Tags)

    private var buildAndOpenSourceSection: some View {
        MeonSettingsSection(title: "版本与开源致谢") {
            MeonSettingsCard {
                MeonSettingsSymbolRow(
                    title: "Meonest 应用包",
                    subtitle: [
                        Bundle.main.bundleIdentifier ?? "local.meon.meonbar",
                        versionAndBuildLabel,
                        buildDateLabel,
                    ]
                    .compactMap { $0 }
                    .joined(separator: " · "),
                    symbol: "shippingbox.fill"
                ) {
                    Button("在访达中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }
                    .controlSize(.small)
                }

                MeonSettingsDivider()

                openSourceRow(
                    title: "Tungsten Edge",
                    subtitle: "moonbai-studio / tungsten-edge · 原生底栏交互与图标规范 (GPL-3.0)",
                    url: "https://github.com/moonbai-studio/tungsten-edge"
                )

                MeonSettingsDivider()

                openSourceRow(
                    title: "QuotaView",
                    subtitle: "Duoasa / QuotaView · Metal 光球、进度着色器与设置排版 (GPL-3.0)",
                    url: "https://github.com/Duoasa/QuotaView"
                )

                MeonSettingsDivider()

                openSourceRow(
                    title: "Remote Control",
                    subtitle: "Peteroooooooo / remote-control · Rust & iroh 跨平台远控引擎 (AGPL-3.0)",
                    url: "https://github.com/Peteroooooooo/remote-control"
                )

                MeonSettingsDivider()

                openSourceRow(
                    title: "Liquid Glass Design Spec",
                    subtitle: "Duoasa / Liquid-Glass-Design-Spec · 液态玻璃分层视觉规范 (MIT)",
                    url: "https://github.com/Duoasa/Liquid-Glass-Design-Spec"
                )
            }

            MeonSettingsNote(text: copyrightText)
        }
    }

    private func openSourceRow(title: String, subtitle: String, url: String) -> some View {
        MeonSettingsSymbolRow(
            title: title,
            subtitle: subtitle,
            symbol: "chevron.left.forwardslash.chevron.right"
        ) {
            Link(destination: URL(string: url)!) {
                Label("访问", systemImage: "arrow.up.right")
            }
            .controlSize(.small)
        }
    }
}

// MARK: - Suite Copy & Etymology Catalog

private enum MeonSuiteCatalog {
    struct Entry {
        let product: MeonSuiteProduct
        let suffixAfterN: String
        let englishWord: String
        let chineseKeyword: String
        let platformLabel: String
        let oneLineValue: String
    }

    static let all: [Entry] = [
        Entry(
            product: .meonest,
            suffixAfterN: "est",
            englishWord: "nest",
            chineseKeyword: "小窝",
            platformLabel: "macOS",
            oneLineValue: "接替系统底部程序坞，聚合 AI 实时进度、额度热力图、邮件分拣与硬件体征。"
        ),
        Entry(
            product: .meonow,
            suffixAfterN: "ow",
            englishWord: "now",
            chineseKeyword: "此刻",
            platformLabel: "iOS / Android",
            oneLineValue: "出门在外打开即连回 Mac 远控键鼠与文件，内置常驻登录的移动 Agent 工作台。"
        ),
        Entry(
            product: .meonum,
            suffixAfterN: "um",
            englishWord: "num",
            chineseKeyword: "数字",
            platformLabel: "watchOS / 澎湃 OS",
            oneLineValue: "只干一件事的极简腕上伴侣，不掏手机、抬腕一眼看清 AI 工具剩余额度数字。"
        ),
    ]
}

// MARK: - Shared-'n' Word-Fusion Visual Formula Pill (Single Rare Appearance Per Product)

private struct MeonCompactWordEquation: View {
    let suffixAfterN: String
    let englishWord: String
    let chineseKeyword: String
    let mascotBlue: Color
    let propOrange: Color
    let isDark: Bool

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 1) {
                Text("Meo")
                    .foregroundStyle(mascotBlue)
                Text("n")
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 0.5)
                    .background(propOrange, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                Text(suffixAfterN)
                    .foregroundStyle(propOrange)
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))

            Text("· \(englishWord) \(chineseKeyword)")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Color.primary.opacity(isDark ? 0.075 : 0.045),
            in: Capsule(style: .continuous)
        )
    }
}

// MARK: - Single-Layer Ecosystem Flow Stage (Zero Inner Sub-Cards, Pure Prop Stickers + Vector Curved Arrows)

private enum MeonOrangePropKind {
    case dockNest
    case cursorNow
    case ringNum
}

private struct MeonFlatEcosystemStage: View {
    let mascotBlue: Color
    let propOrange: Color
    let isDark: Bool

    var body: some View {
        VStack(spacing: 14) {
            // Top visual relay row: 3 free-standing die-cut orange prop stickers linked by smooth vector arcs
            HStack(alignment: .center, spacing: 6) {
                propStickerNode(
                    kind: .cursorNow,
                    title: "Meonow",
                    scene: "离席 · 即刻接管",
                    detail: "加密直连回桌面小窝\n远控桌面与移动 Agent",
                    isCenterHub: false
                )

                MeonCurvedRelayArrow(
                    label: "双向远控",
                    tint: mascotBlue,
                    bidirectional: true
                )
                .frame(width: 54, height: 42)
                .offset(y: -16)

                propStickerNode(
                    kind: .dockNest,
                    title: "Meonest",
                    scene: "在桌前 · 常驻底座",
                    detail: "凭据与数据只留本机\n统筹状态与远控宿主",
                    isCenterHub: true
                )

                MeonCurvedRelayArrow(
                    label: "按需只读",
                    tint: propOrange,
                    bidirectional: false
                )
                .frame(width: 54, height: 42)
                .offset(y: -16)

                propStickerNode(
                    kind: .ringNum,
                    title: "Meonum",
                    scene: "行进间 · 抬腕轻瞄",
                    detail: "锁屏只读脱敏快照\n拉完即断零后台耗电",
                    isCenterHub: false
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func propStickerNode(
        kind: MeonOrangePropKind,
        title: String,
        scene: String,
        detail: String,
        isCenterHub: Bool
    ) -> some View {
        VStack(spacing: 6) {
            MeonDieCutPropSticker(kind: kind, isDark: isDark)
                .frame(width: 46, height: 46)

            Text(title)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(isCenterHub ? mascotBlue : .primary)

            Text(scene)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isCenterHub ? propOrange : Color.primary.opacity(0.78))

            Text(detail)
                .font(.system(size: 11.5))
                .lineSpacing(2.5)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
}

/// Smooth curved vector relay connector with crisp drawn arrowheads (replacing ASCII `<---->` text hacks).
private struct MeonCurvedRelayArrow: View {
    let label: String
    let tint: Color
    let bidirectional: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .fixedSize()

            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                let left = CGPoint(x: 4, y: h * 0.68)
                let right = CGPoint(x: w - 4, y: h * 0.68)
                let ctrl = CGPoint(x: w * 0.5, y: h * 0.14)

                var curve = Path()
                curve.move(to: left)
                curve.addQuadCurve(to: right, control: ctrl)
                ctx.stroke(
                    curve,
                    with: .color(tint.opacity(0.72)),
                    style: StrokeStyle(lineWidth: 1.75, lineCap: .round, dash: bidirectional ? [] : [4, 3])
                )

                // Right arrowhead aligned to tangent from ctrl -> right
                drawArrowhead(ctx: &ctx, tip: right, from: ctrl, color: tint)
                if bidirectional {
                    drawArrowhead(ctx: &ctx, tip: left, from: ctrl, color: tint)
                }
            }
            .frame(height: 18)
        }
    }

    private func drawArrowhead(ctx: inout GraphicsContext, tip: CGPoint, from: CGPoint, color: Color) {
        let angle = atan2(tip.y - from.y, tip.x - from.x)
        let len: CGFloat = 5.5
        let spread: CGFloat = 0.52
        var head = Path()
        head.move(to: CGPoint(x: tip.x - len * cos(angle - spread), y: tip.y - len * sin(angle - spread)))
        head.addLine(to: tip)
        head.addLine(to: CGPoint(x: tip.x - len * cos(angle + spread), y: tip.y - len * sin(angle + spread)))
        ctx.stroke(head, with: .color(color), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
    }
}

/// Free-standing die-cut sticker rendering of the 3 bright-orange props from the icons
/// (white die-cut sticker rim + warm 3D orange prop — zero nested card background box!).
private struct MeonDieCutPropSticker: View {
    let kind: MeonOrangePropKind
    let isDark: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let orangeTop = Color(red: 1.00, green: 0.58, blue: 0.19)
            let orangeDeep = Color(red: 0.87, green: 0.38, blue: 0.06)
            let cream = Color(red: 1.00, green: 0.96, blue: 0.90)
            let stickerRim = Color.white

            ctx.addFilter(.shadow(color: Color.black.opacity(isDark ? 0.34 : 0.12), radius: 3, x: 0, y: 1.5))

            switch kind {
            case .dockNest:
                let barRect = CGRect(x: w * 0.08, y: h * 0.24, width: w * 0.84, height: h * 0.54)
                let barPath = Path(roundedRect: barRect, cornerRadius: h * 0.15)
                ctx.stroke(barPath, with: .color(stickerRim), style: StrokeStyle(lineWidth: 4.5, lineJoin: .round))
                ctx.fill(
                    barPath,
                    with: .linearGradient(
                        Gradient(colors: [orangeTop, orangeDeep]),
                        startPoint: CGPoint(x: w * 0.5, y: barRect.minY),
                        endPoint: CGPoint(x: w * 0.5, y: barRect.maxY)
                    )
                )
                let tileSide = w * 0.185
                let tileY = barRect.minY + barRect.height * 0.17
                let startX = w * 0.175
                let gap = (w * 0.65 - tileSide * 3.0) * 0.5
                for idx in 0..<3 {
                    let tx = startX + CGFloat(idx) * (tileSide + gap)
                    let tRect = CGRect(x: tx, y: tileY, width: tileSide, height: tileSide)
                    ctx.fill(Path(roundedRect: tRect, cornerRadius: tileSide * 0.26), with: .color(cream))
                }
                let dotR = w * 0.034
                let dotY = barRect.maxY - barRect.height * 0.13
                for idx in 0..<3 {
                    let dx = w * 0.5 + CGFloat(idx - 1) * (w * 0.105)
                    let dRect = CGRect(x: dx - dotR, y: dotY - dotR, width: dotR * 2, height: dotR * 2)
                    ctx.fill(Path(ellipseIn: dRect), with: .color(Color.white.opacity(idx == 0 ? 1.0 : 0.50)))
                }

            case .cursorNow:
                var arrow = Path()
                arrow.move(to: CGPoint(x: w * 0.80, y: h * 0.18))
                arrow.addLine(to: CGPoint(x: w * 0.20, y: h * 0.44))
                arrow.addLine(to: CGPoint(x: w * 0.42, y: h * 0.55))
                arrow.addLine(to: CGPoint(x: w * 0.31, y: h * 0.78))
                arrow.addLine(to: CGPoint(x: w * 0.47, y: h * 0.85))
                arrow.addLine(to: CGPoint(x: w * 0.57, y: h * 0.62))
                arrow.addLine(to: CGPoint(x: w * 0.74, y: h * 0.73))
                arrow.closeSubpath()
                ctx.stroke(arrow, with: .color(stickerRim), style: StrokeStyle(lineWidth: 4.8, lineJoin: .round))
                ctx.fill(
                    arrow,
                    with: .linearGradient(
                        Gradient(colors: [orangeTop, orangeDeep]),
                        startPoint: CGPoint(x: w * 0.20, y: h * 0.18),
                        endPoint: CGPoint(x: w * 0.80, y: h * 0.85)
                    )
                )

            case .ringNum:
                let discRect = CGRect(x: w * 0.15, y: h * 0.15, width: w * 0.70, height: h * 0.70)
                let discPath = Path(ellipseIn: discRect)
                ctx.stroke(discPath, with: .color(stickerRim), lineWidth: 4.8)
                ctx.fill(
                    discPath,
                    with: .linearGradient(
                        Gradient(colors: [orangeTop, orangeDeep]),
                        startPoint: CGPoint(x: discRect.minX, y: discRect.minY),
                        endPoint: CGPoint(x: discRect.maxX, y: discRect.maxY)
                    )
                )
                let innerRect = discRect.insetBy(dx: w * 0.135, dy: h * 0.135)
                ctx.stroke(Path(ellipseIn: innerRect), with: .color(Color.black.opacity(0.16)), lineWidth: w * 0.06)

                var quotaArc = Path()
                quotaArc.addArc(
                    center: CGPoint(x: w * 0.5, y: h * 0.5),
                    radius: w * 0.22,
                    startAngle: .degrees(-72),
                    endAngle: .degrees(46),
                    clockwise: false
                )
                ctx.stroke(quotaArc, with: .color(cream), style: StrokeStyle(lineWidth: w * 0.085, lineCap: .round))
            }
        }
    }
}

/// Decorative sky-and-cloud canvas borrowing the puffy bottom clouds and luminous 4-point sparkles
/// directly from the three icon backgrounds (with luminous warm starlight in Dark Mode).
private struct MeonIconSkyMotifsBackdrop: View {
    let isDark: Bool
    let propOrange: Color

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let cloudBack = isDark ? Color.white.opacity(0.038) : Color.white.opacity(0.48)
            let cloudFront = isDark ? Color.white.opacity(0.065) : Color.white.opacity(0.80)
            let mainSparkle = isDark
                ? Color(red: 1.00, green: 0.95, blue: 0.86).opacity(0.86)
                : Color.white.opacity(0.96)
            let accentSparkle = isDark
                ? propOrange.opacity(0.82)
                : Color(red: 1.00, green: 0.64, blue: 0.28).opacity(0.55)

            // Upper-left gentle cloud puff
            var topCloud = Path()
            topCloud.addEllipse(in: CGRect(x: -10, y: 16, width: 44, height: 26))
            topCloud.addEllipse(in: CGRect(x: 18, y: 10, width: 36, height: 28))
            topCloud.addEllipse(in: CGRect(x: 40, y: 18, width: 28, height: 20))
            ctx.fill(topCloud, with: .color(cloudBack))

            // Back cloud wave along bottom
            var backWave = Path()
            let backPuffs: [(CGFloat, CGFloat, CGFloat)] = [
                (0.02, 0.89, 34), (0.15, 0.86, 40), (0.30, 0.91, 36),
                (0.50, 0.93, 34), (0.70, 0.91, 36), (0.85, 0.86, 42), (0.97, 0.85, 38),
            ]
            for (xr, yr, r) in backPuffs {
                backWave.addEllipse(in: CGRect(x: w * xr - r, y: h * yr - r * 0.6, width: r * 2, height: r * 1.6))
            }
            ctx.fill(backWave, with: .color(cloudBack))

            // Front puffy cloud rim along bottom corners
            var frontWave = Path()
            let frontPuffs: [(CGFloat, CGFloat, CGFloat)] = [
                (0.04, 0.97, 28), (0.14, 0.94, 34), (0.25, 0.97, 28),
                (0.76, 0.97, 28), (0.87, 0.94, 34), (0.97, 0.96, 30),
            ]
            for (xr, yr, r) in frontPuffs {
                frontWave.addEllipse(in: CGRect(x: w * xr - r, y: h * yr - r * 0.55, width: r * 2, height: r * 1.4))
            }
            ctx.fill(frontWave, with: .color(cloudFront))

            // Three crisp 4-point vector sparkles in upper-right sky + 1 tiny balance sparkle on upper-left
            ctx.fill(fourPointStarPath(cx: w - 32, cy: 26, radius: 9.5), with: .color(mainSparkle))
            ctx.fill(fourPointStarPath(cx: w - 50, cy: 17, radius: 5.2), with: .color(accentSparkle))
            ctx.fill(fourPointStarPath(cx: w - 19, cy: 42, radius: 5.6), with: .color(mainSparkle.opacity(0.78)))
            ctx.fill(fourPointStarPath(cx: 76, cy: 22, radius: 4.8), with: .color(mainSparkle.opacity(0.65)))
        }
    }

    private func fourPointStarPath(cx: CGFloat, cy: CGFloat, radius: CGFloat) -> Path {
        let waist = radius * 0.25
        var p = Path()
        p.move(to: CGPoint(x: cx, y: cy - radius))
        p.addQuadCurve(to: CGPoint(x: cx + radius, y: cy), control: CGPoint(x: cx + waist, y: cy - waist))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy + radius), control: CGPoint(x: cx + waist, y: cy + waist))
        p.addQuadCurve(to: CGPoint(x: cx - radius, y: cy), control: CGPoint(x: cx - waist, y: cy + waist))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy - radius), control: CGPoint(x: cx - waist, y: cy - waist))
        p.closeSubpath()
        return p
    }
}
