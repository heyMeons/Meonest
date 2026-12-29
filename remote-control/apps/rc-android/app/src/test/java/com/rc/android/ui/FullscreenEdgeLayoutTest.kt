package com.rc.android.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FullscreenEdgeLayoutTest {

    private val density = 3f
    private fun dp(v: Float): Float = v * density

    @Test
    fun portraitWithoutSideCutoutsDocksBothSidesSymmetricallyAt8dpAndFlushHandles() {
        val screenW = dp(390f)
        val screenH = dp(844f)
        val topCutout = listOf(RectPx(dp(180f), 0f, dp(210f), dp(36f)))
        val topSafe = computeTopCenterSafePx(screenW, topCutout, landscape = false, density = density)

        val right = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dp(46f),
            dockHeightPx = dp(296f),
            topSafePx = topSafe,
            bottomReservedPx = 0f,
            landscape = false,
            density = density,
            cutoutRects = topCutout,
        )
        val left = computeSideDockPlacement(
            side = DockSide.Left,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dp(46f),
            dockHeightPx = dp(270f),
            topSafePx = topSafe,
            bottomReservedPx = 0f,
            landscape = false,
            density = density,
            cutoutRects = topCutout,
        )

        assertEquals(dp(8f), right.sideMarginPx, 0.01f)
        assertEquals(screenW - dp(46f) - dp(8f), right.expandedX, 0.01f)
        assertEquals(screenW - dp(30f), right.tabVisualX, 0.01f)
        assertFalse(right.shiftedUpForCornerCutout)

        assertEquals(dp(8f), left.sideMarginPx, 0.01f)
        assertEquals(dp(8f), left.expandedX, 0.01f)
        assertEquals(0f, left.tabVisualX, 0.01f)
        assertFalse(left.shiftedUpForCornerCutout)
    }

    @Test
    fun foldableUnfoldedLandscapeTopCorner51dpCutoutDoesNotPushBottomCapsulesAwayFromEdge() {
        // Xiaomi 18 Fold unfolded landscape: 51dp punch-hole strictly in the top-left corner,
        // hundreds of dp above the bottom-anchored docks.
        val screenW = dp(826f)
        val screenH = dp(733f)
        val topLeftCornerCutout = listOf(RectPx(0f, 0f, dp(51f), dp(51f)))
        val topSafe = computeTopCenterSafePx(screenW, topLeftCornerCutout, landscape = true, density = density)

        val left = computeSideDockPlacement(
            side = DockSide.Left,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dp(44f),
            dockHeightPx = dp(260f),
            topSafePx = topSafe,
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = topLeftCornerCutout,
        )
        val right = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dp(44f),
            dockHeightPx = dp(258f),
            topSafePx = topSafe,
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = topLeftCornerCutout,
        )

        // Regression guard against the legacy 51dp + 20dp = 71dp floating bug.
        assertEquals(dp(8f), left.sideMarginPx, 0.01f)
        assertEquals(dp(8f), right.sideMarginPx, 0.01f)
        assertEquals(dp(8f), left.expandedX, 0.01f)
        assertEquals(screenW - dp(44f) - dp(8f), right.expandedX, 0.01f)
    }

    @Test
    fun bottomCornerSmallCutoutLightTouchShiftsDockUpWhileKeeping8dpEdgeMargin() {
        val screenW = dp(800f)
        val screenH = dp(700f)
        val dockH = dp(152f)
        // Base bottom margin in landscape is 24dp -> initial bottom = 700 - 24 = 676dp.
        // Corner cutout top at 660dp overlaps by 16dp + 4dp pad = 20dp <= 28dp max shift.
        val cornerCutout = listOf(RectPx(0f, dp(660f), dp(42f), screenH))

        val left = computeSideDockPlacement(
            side = DockSide.Left,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dp(44f),
            dockHeightPx = dockH,
            topSafePx = dp(6f),
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = cornerCutout,
        )

        assertTrue(left.shiftedUpForCornerCutout)
        assertEquals(dp(8f), left.sideMarginPx, 0.01f)
        assertEquals(dp(8f), left.expandedX, 0.01f)
        assertTrue(left.expandedY + dockH + dp(4f) <= dp(660f) + 0.01f)
    }

    @Test
    fun landscape90And270CenteredSideCutoutAvoidsOnlyCollidingSideSymmetrically() {
        val screenW = dp(844f)
        val screenH = dp(390f)
        val dockW = dp(44f)
        val dockH = dp(152f)
        val cutoutDepth = dp(38f)

        // Rotation 90°: physical camera cutout centered along the left bezel, intersecting dock Y span.
        val leftCutouts = listOf(RectPx(0f, dp(160f), cutoutDepth, dp(260f)))
        val leftAt90 = computeSideDockPlacement(
            side = DockSide.Left,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dockW,
            dockHeightPx = dockH,
            topSafePx = dp(6f),
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = leftCutouts,
        )
        val rightAt90 = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dockW,
            dockHeightPx = dockH,
            topSafePx = dp(6f),
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = leftCutouts,
        )

        assertFalse(leftAt90.shiftedUpForCornerCutout)
        assertEquals(cutoutDepth + dp(6f), leftAt90.sideMarginPx, 0.01f)
        assertEquals(dp(8f), rightAt90.sideMarginPx, 0.01f)

        // Rotation 270°: symmetric mirror on the right bezel.
        val rightCutouts = listOf(RectPx(screenW - cutoutDepth, dp(160f), screenW, dp(260f)))
        val leftAt270 = computeSideDockPlacement(
            side = DockSide.Left,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dockW,
            dockHeightPx = dockH,
            topSafePx = dp(6f),
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = rightCutouts,
        )
        val rightAt270 = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dockW,
            dockHeightPx = dockH,
            topSafePx = dp(6f),
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = rightCutouts,
        )

        assertEquals(dp(8f), leftAt270.sideMarginPx, 0.01f)
        assertEquals(cutoutDepth + dp(6f), rightAt270.sideMarginPx, 0.01f)
        assertEquals(leftAt90.sideMarginPx, rightAt270.sideMarginPx, 0.01f)
    }

    @Test
    fun collapsedEdgeAutoHideHandleAlwaysFlush0dpAndShiftsVerticallyAroundCutout() {
        val screenW = dp(844f)
        val screenH = dp(390f)
        val tabW = dp(30f)
        val tabH = dp(54f)
        // Dock center is around y = 390 - 24 - 152/2 = 290dp; place a cutout directly across that Y.
        val rightCutout = RectPx(screenW - dp(40f), dp(255f), screenW, dp(315f))

        val placement = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = dp(44f),
            dockHeightPx = dp(152f),
            topSafePx = dp(6f),
            bottomReservedPx = 0f,
            landscape = true,
            density = density,
            cutoutRects = listOf(rightCutout),
            tabVisualWidthPx = tabW,
            tabVisualHeightPx = tabH,
        )

        // Visual outer edge strictly flush with screenW (0dp gap).
        assertEquals(screenW, placement.tabVisualX + tabW, 0.01f)
        // Must clear the cutout vertically with >= 8dp separation (either above or below).
        val clearedAbove = placement.tabVisualY + tabH <= rightCutout.top - dp(8f) + 0.01f
        val clearedBelow = placement.tabVisualY >= rightCutout.bottom + dp(8f) - 0.01f
        assertTrue("Expected handle to clear cutout vertically by >=8dp", clearedAbove || clearedBelow)
    }

    @Test
    fun topCenterSafePxOnlyReactsToTopCenterCutoutsAndIgnoresCornerPunchHoles() {
        val phoneW = dp(390f)
        val centerPunchHole = listOf(RectPx(dp(180f), 0f, dp(210f), dp(42f)))
        assertEquals(
            dp(42f) + dp(6f),
            computeTopCenterSafePx(phoneW, centerPunchHole, landscape = false, density = density),
            0.01f,
        )

        val foldableW = dp(740f)
        val topRightCornerHole = listOf(RectPx(dp(660f), 0f, dp(710f), dp(51f)))
        assertEquals(
            dp(10f),
            computeTopCenterSafePx(foldableW, topRightCornerHole, landscape = false, density = density),
            0.01f,
        )
        assertEquals(
            dp(6f),
            computeTopCenterSafePx(foldableW, topRightCornerHole, landscape = true, density = density),
            0.01f,
        )
    }

    @Test
    fun edgeExclusionRectIsBottomAnchoredWithin200dpQuotaAndTightWhenCollapsed() {
        val screenW = dp(390f)
        val screenH = dp(844f)
        val scrollH = dp(128f)
        val gap = dp(10f)
        val orb = dp(46f)
        val dockH = scrollH + gap + orb * 3f + gap * 2f // 296dp
        val placement = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = orb,
            dockHeightPx = dockH,
            topSafePx = dp(48f),
            bottomReservedPx = 0f,
            landscape = false,
            density = density,
            cutoutRects = emptyList(),
        )

        val expandedExcl = computeEdgeExclusionRect(
            side = DockSide.Right,
            visible = true,
            collapsed = false,
            placement = placement,
            dockWidthPx = orb,
            dockHeightPx = dockH,
            tabVisualWidthPx = dp(30f),
            tabVisualHeightPx = dp(54f),
            screenW = screenW,
            screenH = screenH,
            density = density,
        )
        assertNotNull(expandedExcl)
        assertTrue(expandedExcl!!.height <= dp(200f).toInt())
        val kbTop = (placement.expandedY + scrollH + gap).toInt()
        val enterBottom = (placement.expandedY + dockH).toInt()
        // Keyboard orb, mic orb, and Enter orb are 100% covered with >=14dp vertical margin.
        assertTrue("Top must cover keyboard orb + 14dp", expandedExcl.top <= kbTop - dp(14f).toInt())
        assertTrue("Bottom must cover Enter orb + 14dp", expandedExcl.bottom >= enterBottom + dp(14f).toInt())
        assertEquals(screenW.toInt(), expandedExcl.right)

        val collapsedExcl = computeEdgeExclusionRect(
            side = DockSide.Right,
            visible = true,
            collapsed = true,
            placement = placement,
            dockWidthPx = orb,
            dockHeightPx = dockH,
            tabVisualWidthPx = dp(30f),
            tabVisualHeightPx = dp(54f),
            screenW = screenW,
            screenH = screenH,
            density = density,
        )
        assertNotNull(collapsedExcl)
        assertEquals(dp(54f + 28f).toInt(), collapsedExcl!!.height)

        val hiddenExcl = computeEdgeExclusionRect(
            side = DockSide.Right,
            visible = false,
            collapsed = false,
            placement = placement,
            dockWidthPx = orb,
            dockHeightPx = dockH,
            tabVisualWidthPx = dp(30f),
            tabVisualHeightPx = dp(54f),
            screenW = screenW,
            screenH = screenH,
            density = density,
        )
        assertNull(hiddenExcl)
    }

    @Test
    fun horizontalBandCutoutInsetOnlyPushesCollidingBottomOverlaySide() {
        val screenW = dp(844f)
        val screenH = dp(390f)
        val topCornerHole = listOf(RectPx(0f, 0f, dp(51f), dp(51f)))
        val bottomBandTop = screenH - dp(200f)

        assertEquals(
            dp(6f),
            computeHorizontalBandCutoutInsetPx(
                side = DockSide.Left,
                screenW = screenW,
                bandTopPx = bottomBandTop,
                bandBottomPx = screenH,
                cutoutRects = topCornerHole,
                baseMarginPx = dp(6f),
                cutoutGapPx = dp(4f),
            ),
            0.01f,
        )

        val midLeftHole = listOf(RectPx(0f, dp(160f), dp(40f), dp(260f)))
        assertEquals(
            dp(44f),
            computeHorizontalBandCutoutInsetPx(
                side = DockSide.Left,
                screenW = screenW,
                bandTopPx = bottomBandTop,
                bandBottomPx = screenH,
                cutoutRects = midLeftHole,
                baseMarginPx = dp(6f),
                cutoutGapPx = dp(4f),
            ),
            0.01f,
        )
        assertEquals(
            dp(6f),
            computeHorizontalBandCutoutInsetPx(
                side = DockSide.Right,
                screenW = screenW,
                bandTopPx = bottomBandTop,
                bandBottomPx = screenH,
                cutoutRects = midLeftHole,
                baseMarginPx = dp(6f),
                cutoutGapPx = dp(4f),
            ),
            0.01f,
        )
    }

    @Test
    fun unfoldedPadLandscapeUses46dpOrbs32dpBottomAndZeroTopLeft51dpCutoutOffset() {
        // Xiaomi 18 Fold unfolded landscape (826x733dp, compactPhoneLandscape = false):
        // Keeps full 46dp orb width, 32dp bottom margin (not phone-compressed 24dp), and zero horizontal
        // deflection from the top-left 51dp punch-hole.
        val screenW = dp(826f)
        val screenH = dp(733f)
        val orbW = dp(46f)
        val leftDockH = dp(270f)
        val rightDockH = dp(296f)
        val topLeft51dpHole = listOf(RectPx(0f, 0f, dp(51f), dp(51f)))
        val topSafe = computeTopCenterSafePx(screenW, topLeft51dpHole, landscape = true, density = density)

        val left = computeSideDockPlacement(
            side = DockSide.Left,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = orbW,
            dockHeightPx = leftDockH,
            topSafePx = topSafe,
            bottomReservedPx = 0f,
            landscape = true,
            compactPhoneLandscape = false,
            density = density,
            cutoutRects = topLeft51dpHole,
        )
        val right = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = orbW,
            dockHeightPx = rightDockH,
            topSafePx = topSafe,
            bottomReservedPx = 0f,
            landscape = true,
            compactPhoneLandscape = false,
            density = density,
            cutoutRects = topLeft51dpHole,
        )

        // Zero horizontal offset from top-left 51dp cutout
        assertEquals(dp(8f), left.sideMarginPx, 0.01f)
        assertEquals(dp(8f), right.sideMarginPx, 0.01f)
        assertEquals(dp(8f), left.expandedX, 0.01f)
        assertEquals(screenW - orbW - dp(8f), right.expandedX, 0.01f)
        assertFalse(left.shiftedUpForCornerCutout)
        assertFalse(right.shiftedUpForCornerCutout)

        // Pad landscape bottom margin is 32dp (vs compact phone landscape 24dp)
        assertEquals(dp(32f), screenH - (left.expandedY + leftDockH), 0.01f)
        assertEquals(dp(32f), screenH - (right.expandedY + rightDockH), 0.01f)

        // Contrast: compact phone landscape (844x390dp, compactPhoneLandscape = true) keeps 24dp bottom
        val compactRight = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = dp(844f),
            screenH = dp(390f),
            dockWidthPx = dp(44f),
            dockHeightPx = dp(152f),
            topSafePx = dp(6f),
            bottomReservedPx = 0f,
            landscape = true,
            compactPhoneLandscape = true,
            density = density,
            cutoutRects = emptyList(),
        )
        assertEquals(dp(24f), dp(390f) - (compactRight.expandedY + dp(152f)), 0.01f)
    }

    @Test
    fun controlCenterWidensTo372dpAndAnchorsHorizontallyInPadLandscape() {
        assertEquals(372f, resolveControlCenterPopoverWidthDp(MobileFormMode.UnfoldedLandscape, 826f), 0.01f)
        assertEquals(334f, resolveControlCenterPopoverWidthDp(MobileFormMode.UnfoldedPortrait, 733f), 0.01f)
        assertEquals(334f, resolveControlCenterPopoverWidthDp(MobileFormMode.FoldedPhone, 390f), 0.01f)

        val screenW = dp(826f)
        val popoverW = dp(372f)
        val safeEdge = dp(12f)

        // Centered capsule anchor -> centered popover
        assertEquals(
            (screenW - popoverW) * 0.5f,
            computeControlCenterLeftXPx(MobileFormMode.UnfoldedLandscape, screenW, popoverW, screenW * 0.5f, safeEdge),
            0.01f,
        )
        // Right-docked / split top-right `⋯` anchor -> clamped to 12dp from right edge
        assertEquals(
            screenW - popoverW - safeEdge,
            computeControlCenterLeftXPx(MobileFormMode.UnfoldedLandscape, screenW, popoverW, screenW, safeEdge),
            0.01f,
        )
        // Left-docked capsule anchor -> clamped to 12dp from left edge
        assertEquals(
            safeEdge,
            computeControlCenterLeftXPx(MobileFormMode.UnfoldedLandscape, screenW, popoverW, dp(40f), safeEdge),
            0.01f,
        )
        // FoldedPhone always centers regardless of anchorXPx
        val phoneW = dp(390f)
        val phonePopW = dp(334f)
        assertEquals(
            (phoneW - phonePopW) * 0.5f,
            computeControlCenterLeftXPx(MobileFormMode.FoldedPhone, phoneW, phonePopW, phoneW, safeEdge),
            0.01f,
        )
    }
}
