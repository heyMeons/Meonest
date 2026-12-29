import SwiftUI

/// 严格对齐 macOS 原生 Dock 图标与 Tungsten Edge `ShelfTrayArt` 的无边框、无外投影视觉规范：
/// `40×54` 槽位、`32.5pt` (`bareIconVisibleSlot`) 可见图形区、`0.215` 连续圆角、底缘锚定 `1.08×` 轻幅悬停放大。
/// 外框不叠加灰框、彩色描边、高光片或毛玻璃雾化层；每个模块各自以不透明满色底板或纯净金属光球呈现。
struct MeonDockIconTile<Artwork: View>: View {
    let dockScale: CGFloat
    let isHovered: Bool
    var isPopupOpen: Bool = false
    var indicatorColor: Color? = nil
    var badgeText: String? = nil
    let action: () -> Void
    @ViewBuilder let artwork: (_ artSize: CGFloat, _ cornerRadius: CGFloat) -> Artwork

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dockWaveMagnificationActive) private var waveActive

    var body: some View {
        let slotW = ChipPillMetrics.cardWidth * dockScale
        let slotH = ChipPillMetrics.chipHeight * dockScale
        let artSize = ChipPillMetrics.bareIconVisibleSlot * dockScale
        let cornerRadius = artSize * 0.215

        let dotColor: Color? = {
            if isPopupOpen {
                return colorScheme == .dark ? Color.white.opacity(0.92) : Color.black.opacity(0.68)
            }
            return indicatorColor
        }()

        Button(action: action) {
            artwork(artSize, cornerRadius)
                .frame(width: artSize, height: artSize)
                .scaleEffect(
                    (reduceMotion || waveActive) ? 1.0 : (isHovered ? 1.08 : 1.0),
                    anchor: UnitPoint(x: 0.5, y: 0.92)
                )
                .animation((reduceMotion || waveActive) ? nil : .spring(response: 0.25, dampingFraction: 0.72), value: isHovered)
                .frame(width: slotW, height: slotH)
                .overlay(alignment: .topTrailing) {
                    if let badgeText, !badgeText.isEmpty {
                        ChipBadgeView(text: badgeText, scale: dockScale)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let dotColor {
                        Capsule()
                            .fill(dotColor)
                            .frame(
                                width: (isPopupOpen ? ChipPillMetrics.frontWindowBarWidth : ChipPillMetrics.runningDotSize) * dockScale,
                                height: (isPopupOpen ? ChipPillMetrics.frontWindowBarHeight : ChipPillMetrics.runningDotSize) * dockScale
                            )
                            .padding(.bottom, ChipPillMetrics.runningDotBottomPadding * dockScale)
                            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.74), value: isPopupOpen)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
