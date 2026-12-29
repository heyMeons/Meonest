package com.rc.android.ui

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.core.view.ViewCompat
import kotlin.math.abs
import kotlin.math.roundToInt

/** Pure-Kotlin 2D pixel rectangle for JVM-testable cutout and exclusion calculations. */
internal data class RectPx(
    val left: Float,
    val top: Float,
    val right: Float,
    val bottom: Float,
) {
    val width: Float get() = (right - left).coerceAtLeast(0f)
    val height: Float get() = (bottom - top).coerceAtLeast(0f)
}

/** Pure-Kotlin integer bounds matching `android.graphics.Rect` without Android runtime deps. */
internal data class IntRectBounds(
    val left: Int,
    val top: Int,
    val right: Int,
    val bottom: Int,
) {
    val width: Int get() = (right - left).coerceAtLeast(0)
    val height: Int get() = (bottom - top).coerceAtLeast(0)
}

internal enum class DockSide { Left, Right }

internal data class SideDockPlacement(
    val expandedX: Float,
    val expandedY: Float,
    val tabVisualX: Float,
    val tabVisualY: Float,
    val sideMarginPx: Float,
    val shiftedUpForCornerCutout: Boolean,
)

internal const val FULLSCREEN_SIDE_BASE_MARGIN_DP = 8f
internal const val FULLSCREEN_CUTOUT_GAP_DP = 6f
internal const val FULLSCREEN_CORNER_SHIFT_MAX_DP = 28f
internal const val FULLSCREEN_TAB_CUTOUT_GAP_DP = 8f
internal const val FULLSCREEN_EXCLUSION_MARGIN_DP = 14f
internal const val FULLSCREEN_EXCLUSION_MAX_HEIGHT_DP = 200f

private fun sameSideCutouts(
    side: DockSide,
    screenW: Float,
    cutoutRects: List<RectPx>,
): List<RectPx> = cutoutRects.filter { r ->
    if (r.width <= 0f || r.height <= 0f) return@filter false
    when (side) {
        DockSide.Left -> r.left <= 2f && r.right > 0f && r.right < screenW * 0.25f
        DockSide.Right -> r.right >= screenW - 2f && r.left < screenW && r.left > screenW * 0.75f
    }
}

private fun overlapsVertical(rect: RectPx, topPx: Float, bottomPx: Float): Boolean =
    rect.bottom > topPx && rect.top < bottomPx

/**
 * Pure 2D cutout-aware placement solver for left/right fullscreen floating capsule docks.
 *
 * - Base horizontal edge margin is strictly `8dp` in immersive fullscreen (no navigationBar inset).
 * - Only cutouts on [side] whose 2D Y-range intersects the dock's vertical span trigger avoidance.
 * - A small bottom-corner cutout (`height < 25% screenH`) that can be cleared by nudging the dock
 *   up `<= 28dp` shifts Y instead of pushing the dock away from the bezel.
 * - Collapsed `edgeAutoHide` handles ALWAYS stay `0dp` flush against the physical bezel and shift
 *   vertically along the edge (`+8dp`) if a physical cutout intersects their Y span.
 */
internal fun computeSideDockPlacement(
    side: DockSide,
    screenW: Float,
    screenH: Float,
    dockWidthPx: Float,
    dockHeightPx: Float,
    topSafePx: Float,
    bottomReservedPx: Float,
    extraBottomOffsetPx: Float = 0f,
    landscape: Boolean,
    density: Float,
    cutoutRects: List<RectPx>,
    tabVisualWidthPx: Float = 30f * density,
    tabVisualHeightPx: Float = 54f * density,
    compactPhoneLandscape: Boolean = landscape,
): SideDockPlacement {
    val safeW = screenW.coerceAtLeast(1f)
    val safeH = screenH.coerceAtLeast(1f)
    val d = density.coerceAtLeast(0.5f)

    val baseSideMarginPx = FULLSCREEN_SIDE_BASE_MARGIN_DP * d
    val clearancePx = 12f * d
    val baseBottomDp = when {
        compactPhoneLandscape -> 24f
        landscape -> 32f
        else -> 36f
    }
    val baseBottomPx = maxOf(
        baseBottomDp * d + extraBottomOffsetPx,
        bottomReservedPx + clearancePx,
    )
    val minTopY = topSafePx + 8f * d
    val maxBotY = (safeH - bottomReservedPx - dockHeightPx - clearancePx).coerceAtLeast(minTopY)
    val initialExpandedY = (safeH - baseBottomPx - dockHeightPx).coerceIn(minTopY, maxBotY)

    val sideCutouts = sameSideCutouts(side, safeW, cutoutRects)
    val dockYPad = 4f * d
    val colliding = sideCutouts.filter { r ->
        overlapsVertical(r, initialExpandedY - dockYPad, initialExpandedY + dockHeightPx + dockYPad)
    }

    var expandedY = initialExpandedY
    var sideMarginPx = baseSideMarginPx
    var shiftedUpForCornerCutout = false

    if (colliding.isNotEmpty()) {
        val allSmallCornerCutouts = colliding.all { it.height < safeH * 0.25f }
        val minCutoutTop = colliding.minOf { it.top }
        val candidateY = minCutoutTop - dockHeightPx - dockYPad
        val deltaUp = initialExpandedY - candidateY
        val maxShiftPx = FULLSCREEN_CORNER_SHIFT_MAX_DP * d
        val candidateClear = candidateY >= minTopY &&
            sideCutouts.none { r -> overlapsVertical(r, candidateY - dockYPad, candidateY + dockHeightPx + dockYPad) }

        if (allSmallCornerCutouts && deltaUp > 0f && deltaUp <= maxShiftPx && candidateClear) {
            expandedY = candidateY
            sideMarginPx = baseSideMarginPx
            shiftedUpForCornerCutout = true
        } else {
            val collidingDepth = colliding.maxOf { r ->
                when (side) {
                    DockSide.Left -> r.right
                    DockSide.Right -> safeW - r.left
                }
            }
            sideMarginPx = maxOf(baseSideMarginPx, collidingDepth + FULLSCREEN_CUTOUT_GAP_DP * d)
        }
    }

    val maxExpandedX = (safeW - dockWidthPx).coerceAtLeast(0f)
    val expandedX = when (side) {
        DockSide.Left -> sideMarginPx.coerceIn(0f, maxExpandedX)
        DockSide.Right -> (safeW - dockWidthPx - sideMarginPx).coerceIn(0f, maxExpandedX)
    }

    // Collapsed edgeAutoHide handle: ALWAYS 0dp flush against the physical screen edge.
    val tabVisualX = when (side) {
        DockSide.Left -> 0f
        DockSide.Right -> (safeW - tabVisualWidthPx).coerceAtLeast(0f)
    }
    val centerY = expandedY + dockHeightPx * 0.5f
    val maxTabY = (safeH - tabVisualHeightPx - 8f * d).coerceAtLeast(minTopY)
    val idealTabY = (centerY - tabVisualHeightPx * 0.5f).coerceIn(minTopY, maxTabY)
    val tabPadPx = 6f * d
    val tabShiftGapPx = FULLSCREEN_TAB_CUTOUT_GAP_DP * d
    val tabColliding = sideCutouts.filter { r ->
        overlapsVertical(r, idealTabY - tabPadPx, idealTabY + tabVisualHeightPx + tabPadPx)
    }

    val tabVisualY = if (tabColliding.isEmpty()) {
        idealTabY
    } else {
        val blockTop = tabColliding.minOf { it.top }
        val blockBottom = tabColliding.maxOf { it.bottom }
        val downY = blockBottom + tabShiftGapPx
        val upY = blockTop - tabVisualHeightPx - tabShiftGapPx
        // Keep >= 44dp clearance from curved screen bottom corners when shifting away from a mid cutout.
        val maxCornerSafeTabY = (safeH - tabVisualHeightPx - 44f * d).coerceAtLeast(minTopY)
        val downCornerSafe = downY <= maxCornerSafeTabY &&
            sideCutouts.none { r -> overlapsVertical(r, downY - tabPadPx, downY + tabVisualHeightPx + tabPadPx) }
        val downFits = downY <= maxTabY &&
            sideCutouts.none { r -> overlapsVertical(r, downY - tabPadPx, downY + tabVisualHeightPx + tabPadPx) }
        val upFits = upY >= minTopY &&
            sideCutouts.none { r -> overlapsVertical(r, upY - tabPadPx, upY + tabVisualHeightPx + tabPadPx) }
        when {
            downCornerSafe -> downY
            upFits -> upY
            downFits -> downY
            downY <= maxTabY -> downY
            upY >= minTopY -> upY
            else -> {
                val clampedDown = downY.coerceIn(minTopY, maxTabY)
                val clampedUp = upY.coerceIn(minTopY, maxTabY)
                val downDist = abs(clampedDown - idealTabY)
                val upDist = abs(clampedUp - idealTabY)
                if (downDist <= upDist) clampedDown else clampedUp
            }
        }
    }

    return SideDockPlacement(
        expandedX = expandedX,
        expandedY = expandedY,
        tabVisualX = tabVisualX,
        tabVisualY = tabVisualY,
        sideMarginPx = sideMarginPx,
        shiftedUpForCornerCutout = shiftedUpForCornerCutout,
    )
}

/**
 * 2D top-center cutout collision solver for the centered top capsule & floating banners.
 * Only cutouts overlapping the top center band `[25%, 75%]` push `topSafePx` downward; corner
 * punch-holes on foldable inner displays leave the top capsule compact (`6dp` land / `10dp` port).
 */
internal fun computeTopCenterSafePx(
    screenW: Float,
    cutoutRects: List<RectPx>,
    landscape: Boolean,
    density: Float,
): Float {
    val safeW = screenW.coerceAtLeast(1f)
    val d = density.coerceAtLeast(0.5f)
    val centerLeft = safeW * 0.25f
    val centerRight = safeW * 0.75f
    val colliding = cutoutRects.filter { r ->
        r.width > 0f &&
            r.height > 0f &&
            r.top <= 2f &&
            r.bottom > 0f &&
            r.right > centerLeft &&
            r.left < centerRight
    }
    val basePx = (if (landscape) 6f else 10f) * d
    if (colliding.isEmpty()) return basePx
    val maxBottom = colliding.maxOf { it.bottom }
    return maxOf(6f * d, maxBottom + FULLSCREEN_CUTOUT_GAP_DP * d)
}

/**
 * 2D horizontal cutout inset for any edge-adjacent bottom overlay (e.g., `VirtualPanJoystick`,
 * landscape `RemoteKeyBar`). Only applies cutout depth when a cutout on [side] overlaps the
 * overlay's vertical band `[bandTopPx, bandBottomPx]`.
 */
internal fun computeHorizontalBandCutoutInsetPx(
    side: DockSide,
    screenW: Float,
    bandTopPx: Float,
    bandBottomPx: Float,
    cutoutRects: List<RectPx>,
    baseMarginPx: Float,
    cutoutGapPx: Float,
): Float {
    val safeW = screenW.coerceAtLeast(1f)
    val colliding = sameSideCutouts(side, safeW, cutoutRects).filter { r ->
        overlapsVertical(r, bandTopPx, bandBottomPx)
    }
    if (colliding.isEmpty()) return baseMarginPx
    val depth = colliding.maxOf { r ->
        when (side) {
            DockSide.Left -> r.right
            DockSide.Right -> safeW - r.left
        }
    }
    return maxOf(baseMarginPx, depth + cutoutGapPx)
}

/**
 * Computes Android 10+ `systemGestureExclusionRects` bounds within the strict `200dp` per-edge quota:
 * - Collapsed: excludes only the handle's vertical range `±14dp`.
 * - Expanded: uses **bottom-anchored** clamping (`clampedTop = maxOf(rawTop, rawBottom - 200dp)`)
 *   so the bottom-right keyboard orb (tap / long-press + slide left), mic, Enter, and left bottom
 *   actions are 100% protected from system edge-back gesture hijacking.
 */
internal fun computeEdgeExclusionRect(
    side: DockSide,
    visible: Boolean,
    collapsed: Boolean,
    placement: SideDockPlacement,
    dockWidthPx: Float,
    dockHeightPx: Float,
    tabVisualWidthPx: Float,
    tabVisualHeightPx: Float,
    screenW: Float,
    screenH: Float,
    density: Float,
): IntRectBounds? {
    if (!visible) return null
    val d = density.coerceAtLeast(0.5f)
    val screenWInt = screenW.roundToInt().coerceAtLeast(1)
    val screenHInt = screenH.roundToInt().coerceAtLeast(1)
    val exclMarginPx = (FULLSCREEN_EXCLUSION_MARGIN_DP * d).roundToInt()
    val maxExclHeightPx = (FULLSCREEN_EXCLUSION_MAX_HEIGHT_DP * d).roundToInt()

    val (activeTop, activeBottom, left, right) = if (collapsed) {
        val top = placement.tabVisualY
        val bottom = placement.tabVisualY + tabVisualHeightPx
        when (side) {
            DockSide.Left -> Quad(
                top,
                bottom,
                0,
                ((placement.tabVisualX + tabVisualWidthPx).roundToInt() + exclMarginPx).coerceAtMost(screenWInt),
            )
            DockSide.Right -> Quad(
                top,
                bottom,
                (placement.tabVisualX.roundToInt() - exclMarginPx).coerceAtLeast(0),
                screenWInt,
            )
        }
    } else {
        val top = placement.expandedY
        val bottom = placement.expandedY + dockHeightPx
        when (side) {
            DockSide.Left -> Quad(
                top,
                bottom,
                0,
                ((placement.expandedX + dockWidthPx).roundToInt() + exclMarginPx).coerceAtMost(screenWInt),
            )
            DockSide.Right -> Quad(
                top,
                bottom,
                (placement.expandedX.roundToInt() - exclMarginPx).coerceAtLeast(0),
                screenWInt,
            )
        }
    }

    val rawTop = (activeTop.roundToInt() - exclMarginPx).coerceAtLeast(0)
    val rawBottom = (activeBottom.roundToInt() + exclMarginPx).coerceAtMost(screenHInt)
    val clampedTop = maxOf(rawTop, rawBottom - maxExclHeightPx).coerceAtLeast(0)

    if (rawBottom <= clampedTop || right <= left) return null
    return IntRectBounds(left = left, top = clampedTop, right = right, bottom = rawBottom)
}

private data class Quad(val a: Float, val b: Float, val c: Int, val d: Int)

/**
 * Observes Compose `WindowInsets.displayCutout` changes and reads the real 2D
 * `DisplayCutout.boundingRects` from the root window insets without overriding any view listener.
 */
@Composable
internal fun rememberDisplayCutoutRects(rootSizePx: IntSize): List<RectPx> {
    val density = LocalDensity.current
    val view = LocalView.current
    val leftInset = WindowInsets.displayCutout.getLeft(density, LayoutDirection.Ltr)
    val topInset = WindowInsets.displayCutout.getTop(density)
    val rightInset = WindowInsets.displayCutout.getRight(density, LayoutDirection.Ltr)
    val bottomInset = WindowInsets.displayCutout.getBottom(density)
    return remember(view, rootSizePx, leftInset, topInset, rightInset, bottomInset) {
        val rects = ViewCompat.getRootWindowInsets(view)?.displayCutout?.boundingRects.orEmpty()
        rects.mapNotNull { r ->
            if (r.right > r.left && r.bottom > r.top) {
                RectPx(
                    left = r.left.toFloat(),
                    top = r.top.toFloat(),
                    right = r.right.toFloat(),
                    bottom = r.bottom.toFloat(),
                )
            } else {
                null
            }
        }
    }
}
