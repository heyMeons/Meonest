import CoreGraphics
import Foundation

struct WindowFrameMatchPolicy {
    static let tolerance: CGFloat = 24

    static func areClose(
        _ lhs: CGRect,
        _ rhs: CGRect,
        tolerance: CGFloat = Self.tolerance
    ) -> Bool {
        abs(lhs.origin.x - rhs.origin.x) <= tolerance
            && abs(lhs.origin.y - rhs.origin.y) <= tolerance
            && abs(lhs.width - rhs.width) <= tolerance
            && abs(lhs.height - rhs.height) <= tolerance
    }

    static func score(_ lhs: CGRect, _ rhs: CGRect) -> Int {
        let raw = abs(lhs.origin.x - rhs.origin.x)
            + abs(lhs.origin.y - rhs.origin.y)
            + abs(lhs.width - rhs.width)
            + abs(lhs.height - rhs.height)
        guard raw.isFinite, raw < CGFloat(Int.max) else { return Int.max }
        return max(0, Int(raw))
    }

    static func signature(for bounds: CGRect?) -> String {
        guard let bounds,
              bounds.origin.x.isFinite,
              bounds.origin.y.isFinite,
              bounds.width.isFinite,
              bounds.height.isFinite else { return "no-frame" }
        func clampedInt(_ value: CGFloat) -> Int {
            let rounded = value.rounded()
            guard rounded.isFinite else { return 0 }
            if rounded >= CGFloat(Int.max) { return Int.max }
            if rounded <= CGFloat(Int.min) { return Int.min }
            return Int(rounded)
        }
        return "\(clampedInt(bounds.origin.x)):\(clampedInt(bounds.origin.y)):\(clampedInt(bounds.width)):\(clampedInt(bounds.height))"
    }
}
