package com.rc.android.ui

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FoldableLaptopLayoutTest {

    @Test
    fun threeStateLaptopAutoActivationEnforcesPreciseBoundaries() {
        val halfFold = FoldCreaseInfo(
            hasFoldFeature = true,
            isHorizontal = true,
            isHalfOpened = true,
            boundsTopPx = 1088,
            boundsBottomPx = 1112,
        )
        val flatHorizontal = FoldCreaseInfo(
            hasFoldFeature = true,
            isHorizontal = true,
            isHalfOpened = false,
            boundsTopPx = 1096,
            boundsBottomPx = 1104,
        )
        val flatVertical = FoldCreaseInfo(
            hasFoldFeature = true,
            isHorizontal = false,
            isHalfOpened = false,
            boundsTopPx = 0,
            boundsBottomPx = 2480,
        )
        val halfFoldVertical = FoldCreaseInfo(
            hasFoldFeature = true,
            isHorizontal = false,
            isHalfOpened = true,
            boundsTopPx = 0,
            boundsBottomPx = 2480,
        )
        val noFold = FoldCreaseInfo()

        assertTrue(halfFold.hasFold)
        assertFalse(noFold.hasFold)

        // 1. FoldedPhone: ALWAYS false (even if crease somehow reports tabletop half-fold or manual override lingers)
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.FoldedPhone, crease = halfFold))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.FoldedPhone, crease = flatHorizontal))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.FoldedPhone, crease = noFold))
        assertFalse(
            resolveLaptopSplitActive(
                manualOverride = true,
                autoEnabled = true,
                formMode = MobileFormMode.FoldedPhone,
                crease = halfFold,
            ),
        )

        // 2. UnfoldedLandscape (Pad): ONLY tabletop half-fold auto-triggers; 180° FLAT defaults to Pad fullscreen
        assertTrue(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedLandscape, crease = halfFold))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = false, formMode = MobileFormMode.UnfoldedLandscape, crease = halfFold))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedLandscape, crease = flatHorizontal))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedLandscape, crease = flatVertical))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedLandscape, crease = halfFoldVertical))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedLandscape, crease = noFold))

        // 3. UnfoldedPortrait: tabletop half-fold auto-triggers; 180° FLAT defaults to full large-screen view
        assertTrue(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedPortrait, crease = halfFold))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = false, formMode = MobileFormMode.UnfoldedPortrait, crease = halfFold))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedPortrait, crease = flatHorizontal))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedPortrait, crease = flatVertical))
        assertFalse(shouldAutoActivateLaptopMode(autoEnabled = true, formMode = MobileFormMode.UnfoldedPortrait, crease = noFold))
    }

    @Test
    fun manualOverridePinsOrDismissesLaptopModeOnUnfoldedStatesOnly() {
        val halfFold = FoldCreaseInfo(
            hasFoldFeature = true,
            isHorizontal = true,
            isHalfOpened = true,
            boundsTopPx = 1090,
            boundsBottomPx = 1110,
        )
        // Manual one-tap toggle ON works on both 180° FLAT UnfoldedLandscape and UnfoldedPortrait
        assertTrue(
            resolveLaptopSplitActive(
                manualOverride = true,
                autoEnabled = false,
                formMode = MobileFormMode.UnfoldedLandscape,
                crease = FoldCreaseInfo(),
            ),
        )
        assertTrue(
            resolveLaptopSplitActive(
                manualOverride = true,
                autoEnabled = false,
                formMode = MobileFormMode.UnfoldedPortrait,
                crease = FoldCreaseInfo(),
            ),
        )
        // Manual exit cleanly dismisses even during tabletop half-fold
        assertFalse(
            resolveLaptopSplitActive(
                manualOverride = false,
                autoEnabled = true,
                formMode = MobileFormMode.UnfoldedLandscape,
                crease = halfFold,
            ),
        )
        assertFalse(
            resolveLaptopSplitActive(
                manualOverride = false,
                autoEnabled = true,
                formMode = MobileFormMode.UnfoldedPortrait,
                crease = halfFold,
            ),
        )
        // Auto resolution delegates to 3-state policy when manualOverride == null
        assertTrue(
            resolveLaptopSplitActive(
                manualOverride = null,
                autoEnabled = true,
                formMode = MobileFormMode.UnfoldedLandscape,
                crease = halfFold,
            ),
        )
        assertFalse(
            resolveLaptopSplitActive(
                manualOverride = null,
                autoEnabled = true,
                formMode = MobileFormMode.UnfoldedLandscape,
                crease = FoldCreaseInfo(hasFoldFeature = true, isHorizontal = true, isHalfOpened = false),
            ),
        )
    }

    @Test
    fun splitGeometryGivesEntireUpperHalfToMonitorAndAvoidsPhysicalCrease() {
        val geoMid = computeLaptopSplitGeometry(
            screenHeightPx = 2200,
            topSafePx = 12,
            navBottomPx = 40,
            hingeBreathingGapPx = 0,
            minPaneHeightPx = 360,
            crease = FoldCreaseInfo(),
        )
        assertEquals(1100, geoMid.creaseCenterYPx)
        assertEquals(0, geoMid.seamHeightPx)
        assertEquals(1100, geoMid.topMonitorHeightPx)
        assertEquals(1100, geoMid.seamBottomPx)
        assertEquals(1100, geoMid.bottomKeyboardHeightPx)
        assertEquals(2200, geoMid.topMonitorHeightPx + geoMid.seamHeightPx + geoMid.bottomKeyboardHeightPx)

        val geoHinge = computeLaptopSplitGeometry(
            screenHeightPx = 2200,
            topSafePx = 12,
            navBottomPx = 40,
            hingeBreathingGapPx = 6,
            minPaneHeightPx = 360,
            crease = FoldCreaseInfo(
                hasFoldFeature = true,
                isHorizontal = true,
                isHalfOpened = true,
                boundsTopPx = 1072,
                boundsBottomPx = 1108,
            ),
        )
        assertEquals(1090, geoHinge.creaseCenterYPx)
        assertEquals(1066, geoHinge.topMonitorHeightPx)
        assertEquals(1114, geoHinge.seamBottomPx)
        assertTrue(geoHinge.seamTopPx <= 1072 && geoHinge.seamBottomPx >= 1108)
        assertEquals(2200, geoHinge.topMonitorHeightPx + geoHinge.seamHeightPx + geoHinge.bottomKeyboardHeightPx)
    }

    @Test
    fun twoModePolicyKeepsOnlyKeyboardAndTrackpadOrFullTrackpad() {
        assertEquals(2, LaptopDeckMode.entries.size)
        assertEquals(LaptopDeckMode.KeyboardAndTrackpad, LaptopDeckMode.fromPrefKey(null))
        assertEquals(LaptopDeckMode.KeyboardAndTrackpad, LaptopDeckMode.fromPrefKey("split"))
        assertEquals(LaptopDeckMode.FullTrackpad, LaptopDeckMode.fromPrefKey("trackpad"))
        // Legacy "keyboard" preference safely migrates to combined Keyboard + Trackpad
        assertEquals(LaptopDeckMode.KeyboardAndTrackpad, LaptopDeckMode.fromPrefKey("keyboard"))

        assertEquals(
            LaptopDeckMode.KeyboardAndTrackpad,
            resolveEffectiveLaptopDeckMode(LaptopDeckMode.KeyboardAndTrackpad, bottomDeckHeightDp = 280f),
        )
        assertEquals(
            LaptopDeckMode.FullTrackpad,
            resolveEffectiveLaptopDeckMode(LaptopDeckMode.FullTrackpad, bottomDeckHeightDp = 280f),
        )
    }

    @Test
    fun dotMatrixGridHasStrictlyEqualTopBottomLeftRightMargins() {
        for ((w, h) in listOf(417f to 193f, 523.4f to 241.8f, 640f to 312f)) {
            val grid = computeEqualMarginDotGrid(
                widthPx = w,
                heightPx = h,
                marginPx = 24f,
                targetStepPx = 19f,
            )
            assertTrue(grid.cols >= 2 && grid.rows >= 2)
            assertEquals(24f, grid.leftMarginPx, 0.001f)
            assertEquals(24f, grid.rightMarginPx, 0.001f)
            assertEquals(24f, grid.topMarginPx, 0.001f)
            assertEquals(24f, grid.bottomMarginPx, 0.001f)
            assertTrue(abs(grid.stepXPx - 19f) < 1.0f)
            assertTrue(abs(grid.stepYPx - 19f) < 1.0f)
        }
    }

    @Test
    fun rightEdgeScrollWheelMatchesTwoFingerDirectionAndLifecycle() {
        val wheel = TrackpadVerticalWheelMachine()
        assertEquals(TrackpadWheelState.IdleVisible, wheel.state)
        assertTrue(wheel.isVisible)
        assertFalse(wheel.isActive)

        // 1. Auto-hide when first touch starts in non-wheel trackpad area
        assertFalse(
            wheel.isPointInWheelZone(
                xPx = 180f,
                yPx = 100f,
                padWidthPx = 420f,
                padHeightPx = 220f,
                wheelZoneWidthPx = 84f,
                verticalInsetPx = 12f,
            ),
        )
        wheel.onNonWheelTrackpadDown()
        assertEquals(TrackpadWheelState.AutoHidden, wheel.state)
        assertFalse(wheel.isVisible)

        // 2. Auto-show as soon as finger lifts
        wheel.onAllPointersUp()
        assertEquals(TrackpadWheelState.IdleVisible, wheel.state)
        assertTrue(wheel.isVisible)

        // 3. Direct activate immediately when touching the right-edge scroll wheel zone
        assertTrue(
            wheel.isPointInWheelZone(
                xPx = 395f,
                yPx = 110f,
                padWidthPx = 420f,
                padHeightPx = 220f,
                wheelZoneWidthPx = 84f,
                verticalInsetPx = 12f,
            ),
        )
        wheel.onWheelDirectDown(yPx = 100f, stripHeightPx = 200f)
        assertEquals(TrackpadWheelState.DirectActive, wheel.state)
        assertTrue(wheel.isActive)

        // Sliding finger downward (dy > 0) matches 2-finger downward swipe (`+dy` natural scroll)
        val emitted = mutableListOf<Int>()
        var ticks = 0
        wheel.onWheelDrag(
            dyPx = 50f,
            currentYPx = 150f,
            stripHeightPx = 200f,
            dtMs = 16L,
            densityScale = 2.0f,
            sendWheel = { emitted += it },
            onDetentTick = { ticks++ },
        )
        assertTrue(emitted.isNotEmpty() && emitted.sum() > 0)
        assertEquals(1, ticks)

        // Sliding finger upward (dy < 0) matches 2-finger upward swipe (`-dy` natural scroll)
        emitted.clear()
        wheel.onWheelDrag(
            dyPx = -40f,
            currentYPx = 110f,
            stripHeightPx = 200f,
            dtMs = 16L,
            densityScale = 2.0f,
            sendWheel = { emitted += it },
            onDetentTick = { ticks++ },
        )
        assertTrue(emitted.isNotEmpty() && emitted.sum() < 0)

        var flingVy = 0f
        wheel.onAllPointersUp(idleMs = 12L) { vy -> flingVy = vy }
        assertTrue(flingVy < 0f)
        assertEquals(TrackpadWheelState.IdleVisible, wheel.state)
        assertTrue(wheel.isVisible)
        assertFalse(wheel.isActive)
    }

    @Test
    fun perDotMeteorMatrixPreservesInitialClickSizeAndTapersTailFromWideToThin() {
        val matrix = TrackpadPerDotMatrix()
        val spec = matrix.ensureGrid(
            wPx = 420f,
            hPx = 220f,
            marginPx = 24f,
            targetStepPx = 19f,
        )
        assertTrue(spec.cols >= 18 && spec.rows >= 9)
        assertTrue(matrix.energies.all { it == 0f })

        // 1. Initial click at row 4, col 2 lights up full 54px radius dome (center + 2 flank rows)
        val centerRow = 4
        val startX = spec.firstXPx + 2 * spec.stepXPx
        val startY = spec.firstYPx + centerRow * spec.stepYPx
        matrix.onDown(pointerId = 1L, xPx = startX, yPx = startY, exciteRadiusPx = 54f)
        assertTrue(matrix.hasActivePointers())
        assertEquals(1.0f, matrix.energies[centerRow * spec.cols + 2], 0.01f)
        // Outer flank row 2 steps away (`~38px < 54px`) is vividly lit on initial press
        val initialFlank2 = matrix.energies[(centerRow + 2) * spec.cols + 2]
        assertTrue("Expected initial press dome to reach 2nd flank row", initialFlank2 > 0.50f)

        // 2. Swipe horizontally from col 2 to col 14 across several frames so col 4 becomes the tail
        // and col 14 is the live meteor head:
        var curCol = 2
        repeat(6) {
            val nextCol = curCol + 2
            matrix.onMove(
                pointerId = 1L,
                xPx = spec.firstXPx + nextCol * spec.stepXPx,
                yPx = startY,
                exciteRadiusPx = 54f,
                subStepPx = 5f,
            )
            matrix.stepFrame(dtMs = 55L, exciteRadiusPx = 54f)
            curCol = nextCol
        }

        // Count active lit rows (`energy > 0.08f`) at the live meteor head (col 14) vs mid-tail (col 6) vs far-tail (col 2)
        fun litRowSpanAtCol(col: Int): Int =
            (0 until spec.rows).count { r -> matrix.energies[r * spec.cols + col] > 0.08f }

        val headWidth = litRowSpanAtCol(14)
        val midTailWidth = litRowSpanAtCol(8)
        val farTailWidth = litRowSpanAtCol(2)
        assertTrue("Expected wide meteor head (>=5 rows), got $headWidth", headWidth >= 5)
        assertTrue(
            "Expected meteor tail to taper narrower behind head (head=$headWidth, mid=$midTailWidth, far=$farTailWidth)",
            headWidth > midTailWidth && midTailWidth > farTailWidth && farTailWidth == 1,
        )

        // 3. Lift finger -> centerline spine lingers smoothly then decays completely back to 0f
        matrix.onAllUp()
        assertFalse(matrix.hasActivePointers())
        assertTrue(matrix.stepFrame(dtMs = 240L, exciteRadiusPx = 54f))
        assertTrue(matrix.energies[centerRow * spec.cols + 14] > 0.55f)

        var guard = 0
        while (matrix.stepFrame(dtMs = 100L, exciteRadiusPx = 54f) && guard < 60) {
            guard++
        }
        assertTrue(guard in 20..55)
        assertTrue(matrix.energies.all { it == 0f })
    }

    @Test
    fun dotBoundGranularHapticsSuppressJitterAndReTriggerAcrossGlowingTrail() {
        val matrix = TrackpadPerDotMatrix()
        val spec = matrix.ensureGrid(
            wPx = 420f,
            hPx = 220f,
            marginPx = 24f,
            targetStepPx = 20f,
        )
        val y = spec.firstYPx + 3 * spec.stepYPx
        val x0 = spec.firstXPx + 2 * spec.stepXPx
        matrix.onDown(pointerId = 7L, xPx = x0, yPx = y, exciteRadiusPx = 52f)

        // 1. Sub-millimeter jitter around cell midpoint must NOT chatter haptic ticks
        val midPlusTiny = x0 + spec.stepXPx * 0.52f
        val midMinusTiny = x0 + spec.stepXPx * 0.48f
        assertEquals(0, matrix.onMove(7L, midPlusTiny, y, exciteRadiusPx = 52f, subStepPx = 4f))
        assertEquals(0, matrix.onMove(7L, midMinusTiny, y, exciteRadiusPx = 52f, subStepPx = 4f))

        // 2. Sliding forward across 4 new dots triggers 4 discrete dot-lighting ticks
        val x4 = spec.firstXPx + 6 * spec.stepXPx
        assertEquals(4, matrix.onMove(7L, x4, y, exciteRadiusPx = 52f, subStepPx = 4f))

        // 3. Immediately scrubbing backward over still-glowing trail dots STILL triggers 4 granular ticks (zero dead zone!)
        assertEquals(4, matrix.onMove(7L, x0, y, exciteRadiusPx = 52f, subStepPx = 4f))
    }

    @Test
    fun leftQuickOrbLayoutAdaptsCleanlyAcrossAllModesWithoutClipping() {
        // 1. Portrait Fullscreen
        val portraitFs = computeLeftQuickOrbLayout(120f, 760f, 46f, 10f)
        assertFalse(portraitFs.twoColumns)
        assertEquals(46f, portraitFs.orbSizeDp, 0.01f)
        assertTrue(portraitFs.totalWidthDp <= 120.01f && portraitFs.totalHeightDp <= 760.01f)

        // 2. Landscape Fullscreen Unfolded Fold
        val landscapeFold = computeLeftQuickOrbLayout(120f, 620f, 44f, 10f)
        assertFalse(landscapeFold.twoColumns)
        assertEquals(44f, landscapeFold.orbSizeDp, 0.01f)

        // 3. Landscape Fullscreen Bar Phone with PC Full Keyboard open
        val landscapeKb = computeLeftQuickOrbLayout(120f, 140f, 44f, 10f)
        assertTrue(landscapeKb.twoColumns)
        assertTrue(landscapeKb.orbSizeDp >= 32f)
        assertTrue(landscapeKb.totalWidthDp <= 120.01f && landscapeKb.totalHeightDp <= 140.01f)

        // 4. Portrait Split FullTrackpad (3 orbs: Backspace / Show All / Leave)
        val splitTrackpad = computeLeftQuickOrbLayout(68f, 350f, 46f, 10f, includeCopyPaste = false)
        assertFalse(splitTrackpad.twoColumns)
        assertEquals(46f, splitTrackpad.orbSizeDp, 0.01f)

        // 5. Portrait Split KeyboardAndTrackpad on bar phone (3 orbs)
        val splitPhoneKb = computeLeftQuickOrbLayout(68f, 245f, 40f, 6f, includeCopyPaste = false)
        assertFalse(splitPhoneKb.twoColumns)
        assertEquals(40f, splitPhoneKb.orbSizeDp, 0.01f)
        assertTrue(splitPhoneKb.totalWidthDp <= 68.01f && splitPhoneKb.totalHeightDp <= 245.01f)

        // 6. Portrait Split KeyboardAndTrackpad on unfolded Fold (3 orbs stay single column!)
        val splitFoldKb = computeLeftQuickOrbLayout(115f, 132f, 40f, 6f, includeCopyPaste = false)
        assertFalse(splitFoldKb.twoColumns)
        assertEquals(40f, splitFoldKb.orbSizeDp, 0.01f)
        assertTrue(splitFoldKb.totalHeightDp <= 132.01f)

        // 7. Absolute trackpad height floor (3 orbs stay single column cleanly)
        val floor = computeLeftQuickOrbLayout(100f, 116f, 40f, 6f, includeCopyPaste = false)
        assertFalse(floor.twoColumns)
        assertTrue(floor.orbSizeDp >= 36f)
        assertTrue(floor.totalHeightDp <= 116.01f)

        // 8. 5-orb tight-bound layout (Fullscreen fallback) switches cleanly to 2 columns
        val fullFiveTight = computeLeftQuickOrbLayout(115f, 132f, 40f, 6f, includeCopyPaste = true)
        assertTrue(fullFiveTight.twoColumns)
        assertTrue(fullFiveTight.orbSizeDp >= 36f)
        assertTrue(fullFiveTight.totalWidthDp <= 115.01f && fullFiveTight.totalHeightDp <= 132.01f)
    }
}
