package com.rc.android.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class KeyboardOrbGestureLogicTest {

    private val density = 3f
    private fun dp(v: Float): Float = v * density

    private fun newMachine(btnSizeDp: Float = 46f): KeyboardOrbGestureMachine =
        KeyboardOrbGestureMachine(
            KeyboardOrbGestureConfig.fromDp(
                density = density,
                btnSizeDp = btnSizeDp,
            ),
        )

    @Test
    fun shortTapUnder280msTriggersTapPrimaryAndToleratesSmallWiggle() {
        val m = newMachine()
        m.onDown(nowMs = 1_000L)
        assertEquals(KeyboardOrbGesturePhase.PendingTap, m.phase)
        // Small wiggle <= 16dp keeps PendingTap alive
        assertEquals(KeyboardOrbEvent.None, m.onMove(dxPx = dp(-12f), dyPx = dp(10f), nowMs = 1_120L))
        assertEquals(KeyboardOrbGesturePhase.PendingTap, m.phase)

        assertEquals(KeyboardOrbEvent.TapPrimary, m.onUp(nowMs = 1_180L))
        assertEquals(KeyboardOrbGesturePhase.Idle, m.phase)
    }

    @Test
    fun movingPast16dpSlopBefore280msCancelsTapWithoutFiring() {
        val m = newMachine()
        m.onDown(nowMs = 1_000L)
        assertEquals(KeyboardOrbEvent.None, m.onMove(dxPx = dp(-18f), dyPx = 0f, nowMs = 1_100L))
        assertEquals(KeyboardOrbGesturePhase.Cancelled, m.phase)
        assertEquals(KeyboardOrbEvent.None, m.onLongPressTimeout(nowMs = 1_300L))
        assertEquals(KeyboardOrbEvent.None, m.onUp(nowMs = 1_320L))
        assertEquals(KeyboardOrbGesturePhase.Idle, m.phase)
    }

    @Test
    fun holding280msExpandsMenuPreSelectingFloatingKeyboardAndCommitsOnRelease() {
        val m = newMachine()
        m.onDown(nowMs = 2_000L)
        assertEquals(KeyboardOrbEvent.None, m.onLongPressTimeout(nowMs = 2_279L))
        assertEquals(KeyboardOrbEvent.MenuOpened, m.onLongPressTimeout(nowMs = 2_280L))
        assertEquals(KeyboardOrbGesturePhase.MenuExpanded, m.phase)
        assertEquals(KeyboardOrbOption.FloatingKeyboard, m.selectedOption)

        assertEquals(
            KeyboardOrbEvent.CommitOption(KeyboardOrbOption.FloatingKeyboard),
            m.onUp(nowMs = 2_400L),
        )
        assertEquals(KeyboardOrbGesturePhase.Idle, m.phase)
    }

    @Test
    fun slideLeftHysteresisSwitchesOnceAndLargeFlingStaysLockedOnSystemIme() {
        val m = newMachine(btnSizeDp = 46f)
        // optionStep = 46 + 10 = 56dp -> midX = -28dp; hysteresis = ±5dp -> left <= -33dp, right >= -23dp
        m.onDown(nowMs = 3_000L)
        assertEquals(KeyboardOrbEvent.MenuOpened, m.onLongPressTimeout(nowMs = 3_280L))

        // Inside deadband (-31dp > -33dp): stays FloatingKeyboard with no chatter
        assertEquals(KeyboardOrbEvent.None, m.onMove(dxPx = dp(-31f), dyPx = 0f, nowMs = 3_320L))
        assertEquals(KeyboardOrbOption.FloatingKeyboard, m.selectedOption)

        // Crosses left threshold (-33.5dp): exactly one SelectionChanged(SystemIme)
        assertEquals(
            KeyboardOrbEvent.SelectionChanged(KeyboardOrbOption.SystemIme),
            m.onMove(dxPx = dp(-33.5f), dyPx = 0f, nowMs = 3_340L),
        )
        assertEquals(KeyboardOrbOption.SystemIme, m.selectedOption)

        // Jittering within ±5dp around midpoint (-25dp < -23dp) does NOT flip back
        assertEquals(KeyboardOrbEvent.None, m.onMove(dxPx = dp(-25f), dyPx = dp(4f), nowMs = 3_360L))
        assertEquals(KeyboardOrbOption.SystemIme, m.selectedOption)

        // Large leftward blind fling (-180dp) stays firmly locked on SystemIme
        assertEquals(KeyboardOrbEvent.None, m.onMove(dxPx = dp(-180f), dyPx = dp(-12f), nowMs = 3_380L))
        assertEquals(KeyboardOrbOption.SystemIme, m.selectedOption)

        // Sliding back past right threshold (-22dp >= -23dp) returns to FloatingKeyboard once
        assertEquals(
            KeyboardOrbEvent.SelectionChanged(KeyboardOrbOption.FloatingKeyboard),
            m.onMove(dxPx = dp(-22f), dyPx = 0f, nowMs = 3_400L),
        )
        assertEquals(KeyboardOrbOption.FloatingKeyboard, m.selectedOption)

        // Slide left again and release -> commits SystemIme
        assertEquals(
            KeyboardOrbEvent.SelectionChanged(KeyboardOrbOption.SystemIme),
            m.onMove(dxPx = dp(-60f), dyPx = 0f, nowMs = 3_420L),
        )
        assertEquals(
            KeyboardOrbEvent.CommitOption(KeyboardOrbOption.SystemIme),
            m.onUp(nowMs = 3_450L),
        )
    }

    @Test
    fun verticalOrRightEscapeEntersCancelZoneReEntryReselectsAndInterruptResets() {
        val m = newMachine()
        m.onDown(nowMs = 4_000L)
        m.onLongPressTimeout(nowMs = 4_280L)

        // Move up past 56dp -> cancel
        assertEquals(
            KeyboardOrbEvent.SelectionChanged(null),
            m.onMove(dxPx = dp(-10f), dyPx = dp(-58f), nowMs = 4_310L),
        )
        assertNull(m.selectedOption)

        // Return to left half -> re-selects SystemIme
        assertEquals(
            KeyboardOrbEvent.SelectionChanged(KeyboardOrbOption.SystemIme),
            m.onMove(dxPx = dp(-45f), dyPx = dp(-10f), nowMs = 4_340L),
        )
        assertEquals(KeyboardOrbOption.SystemIme, m.selectedOption)

        // Move right past +36dp -> cancel
        assertEquals(
            KeyboardOrbEvent.SelectionChanged(null),
            m.onMove(dxPx = dp(38f), dyPx = 0f, nowMs = 4_370L),
        )
        assertEquals(KeyboardOrbEvent.CancelMenu, m.onUp(nowMs = 4_400L))
        assertEquals(KeyboardOrbGesturePhase.Idle, m.phase)

        // Gesture cancellation while expanded resets safely
        m.onDown(nowMs = 5_000L)
        m.onLongPressTimeout(nowMs = 5_280L)
        assertEquals(KeyboardOrbEvent.CancelMenu, m.onCancel())
        assertEquals(KeyboardOrbGesturePhase.Idle, m.phase)
        assertNull(m.selectedOption)
    }

    @Test
    fun tapAndCommitStateTransitionsAreAtomicAndFlickerFree() {
        val idle = KeyboardLayerState(floatingKeyboardOpen = false, systemImeOpen = false)
        val floatingOpen = KeyboardLayerState(floatingKeyboardOpen = true, systemImeOpen = false)
        val imeOpen = KeyboardLayerState(floatingKeyboardOpen = false, systemImeOpen = true)

        // Tap semantics
        assertEquals(floatingOpen, resolveKeyboardOrbTapAction(idle))
        assertEquals(idle, resolveKeyboardOrbTapAction(floatingOpen))
        assertEquals(idle, resolveKeyboardOrbTapAction(imeOpen))

        // Long-press commit semantics
        assertEquals(imeOpen, resolveKeyboardOrbCommitAction(floatingOpen, KeyboardOrbOption.SystemIme))
        assertEquals(floatingOpen, resolveKeyboardOrbCommitAction(imeOpen, KeyboardOrbOption.FloatingKeyboard))
        assertEquals(floatingOpen, resolveKeyboardOrbCommitAction(floatingOpen, KeyboardOrbOption.FloatingKeyboard))
        assertEquals(imeOpen, resolveKeyboardOrbCommitAction(imeOpen, KeyboardOrbOption.SystemIme))
    }

    @Test
    fun popupGeometryClampsInsideTightEdgesAndExclusionProtectsKeyboardOrb() {
        val screenW = dp(390f)
        val screenH = dp(844f)
        val btnSizePx = dp(46f)
        val tightSidePad = dp(6f)
        val orbLeftX = screenW - btnSizePx - tightSidePad
        val orbTopY = dp(600f)

        val geo = computeKeyboardPopupGeometry(
            orbLeftX = orbLeftX,
            orbTopY = orbTopY,
            btnSizePx = btnSizePx,
            screenW = screenW,
            screenH = screenH,
            topSafePx = dp(48f),
            density = density,
        )

        // Width = 46*2 + 10 + 4*2 = 110dp
        assertEquals(dp(110f), geo.popupWidthPx, 0.01f)
        assertTrue(geo.popupRightX <= screenW - dp(2f) + 0.01f)
        assertTrue(geo.popupLeftX >= dp(2f) - 0.01f)

        // Landscape 44dp button -> width = 44*2 + 10 + 4*2 = 106dp
        val landGeo = computeKeyboardPopupGeometry(
            orbLeftX = dp(844f) - dp(44f) - dp(8f),
            orbTopY = dp(200f),
            btnSizePx = dp(44f),
            screenW = dp(844f),
            screenH = dp(390f),
            topSafePx = dp(6f),
            density = density,
        )
        assertEquals(dp(106f), landGeo.popupWidthPx, 0.01f)
        assertTrue(landGeo.popupRightX <= dp(844f) - dp(2f) + 0.01f)

        // Verify portrait 128dp scroll strip + 46dp keyboard orb + mic + enter stays within 200dp exclusion
        // and protects the full keyboard orb ± 14dp for leftward long-press swipe.
        val scrollH = dp(128f)
        val gap = dp(10f)
        val dockH = scrollH + gap + btnSizePx * 3f + gap * 2f
        val placement = computeSideDockPlacement(
            side = DockSide.Right,
            screenW = screenW,
            screenH = screenH,
            dockWidthPx = btnSizePx,
            dockHeightPx = dockH,
            topSafePx = dp(48f),
            bottomReservedPx = 0f,
            landscape = false,
            density = density,
            cutoutRects = emptyList(),
        )
        val excl = computeEdgeExclusionRect(
            side = DockSide.Right,
            visible = true,
            collapsed = false,
            placement = placement,
            dockWidthPx = btnSizePx,
            dockHeightPx = dockH,
            tabVisualWidthPx = dp(30f),
            tabVisualHeightPx = dp(54f),
            screenW = screenW,
            screenH = screenH,
            density = density,
        )
        assertNotNull(excl)
        assertTrue(excl!!.height <= dp(200f).toInt())
        val kbTop = (placement.expandedY + scrollH + gap).toInt()
        val kbBottom = (kbTop + btnSizePx).toInt()
        assertTrue(excl.top <= kbTop - dp(14f).toInt())
        assertTrue(excl.bottom >= kbBottom + dp(14f).toInt())
    }

    @Test
    fun longPressTimeoutBoundaryAt280msAndEarlyWakeupClampAlwaysExpandMenu() {
        val m = newMachine()
        val downMs = 10_000L
        m.onDown(nowMs = downMs)

        // Simulate 1ms early coroutine/clock wakeup (`downMs + 279L`): clamping to `downMs + 280L`
        // guarantees `onLongPressTimeout` transitions out of PendingTap and never stalls the popup.
        val clampedEarlyMs = resolveKeyboardOrbTimeoutMs(nowMs = downMs + 279L, downMs = downMs)
        assertEquals(downMs + KEYBOARD_ORB_LONG_PRESS_MS, clampedEarlyMs)
        assertEquals(KeyboardOrbEvent.MenuOpened, m.onLongPressTimeout(nowMs = clampedEarlyMs))
        assertEquals(KeyboardOrbGesturePhase.MenuExpanded, m.phase)
        assertEquals(KeyboardOrbOption.FloatingKeyboard, m.selectedOption)

        // Exact 280ms boundary directly triggers MenuOpened; later wakeup preserves real clock.
        val m2 = newMachine()
        m2.onDown(nowMs = downMs)
        assertEquals(KeyboardOrbEvent.MenuOpened, m2.onLongPressTimeout(nowMs = downMs + 280L))
        assertEquals(KeyboardOrbGesturePhase.MenuExpanded, m2.phase)
        assertEquals(downMs + 295L, resolveKeyboardOrbTimeoutMs(nowMs = downMs + 295L, downMs = downMs))
    }

    @Test
    fun microPillLabelStaysAboveWhenRoomExistsAndFlipsBelowNearTopSafeEdge() {
        // 1. Portrait with ample top room: micro-pill sits 8dp above the dual-orb capsule
        val portGeo = computeKeyboardPopupGeometry(
            orbLeftX = dp(390f - 46f - 8f),
            orbTopY = dp(600f),
            btnSizePx = dp(46f),
            screenW = dp(390f),
            screenH = dp(844f),
            topSafePx = dp(48f),
            density = density,
        )
        val portLabel = computeKeyboardOrbLabelPlacement(
            popupGeo = portGeo,
            screenH = dp(844f),
            topSafePx = dp(48f),
            density = density,
        )
        assertFalse(portLabel.placeBelow)
        assertEquals(portGeo.popupTopY - dp(8f), portLabel.labelBottomYPx, 0.01f)
        assertTrue(portLabel.labelTopYPx >= dp(48f))

        // 2. Short phone landscape with keyboard/IME pushing the keyboard orb to minTopY = 14dp:
        //    popupTopY = 10dp -> above micro-pill would clip at -26dp < topSafePx (6dp),
        //    so it must automatically flip below `popupTopY + popupHeightPx + 8dp` cleanly inside screen.
        val landTopSafe = dp(6f)
        val landScreenH = dp(390f)
        val landGeo = computeKeyboardPopupGeometry(
            orbLeftX = dp(844f - 44f - 8f),
            orbTopY = dp(14f),
            btnSizePx = dp(44f),
            screenW = dp(844f),
            screenH = landScreenH,
            topSafePx = landTopSafe,
            density = density,
        )
        val landLabel = computeKeyboardOrbLabelPlacement(
            popupGeo = landGeo,
            screenH = landScreenH,
            topSafePx = landTopSafe,
            density = density,
        )
        assertTrue("Expected micro-pill to flip below popup near top edge", landLabel.placeBelow)
        assertEquals(landGeo.popupTopY + landGeo.popupHeightPx + dp(8f), landLabel.labelTopYPx, 0.01f)
        assertEquals(landLabel.labelTopYPx, landLabel.slotTopYPx, 0.01f)
        assertTrue(landLabel.labelTopYPx >= landTopSafe)
        assertTrue(landLabel.labelBottomYPx <= landScreenH - dp(4f) + 0.01f)

        // 3. Extreme short height clamp: flipped micro-pill never overflows below screen bottom
        val tinyScreenH = dp(84f)
        val tinyLabel = computeKeyboardOrbLabelPlacement(
            popupGeo = landGeo,
            screenH = tinyScreenH,
            topSafePx = landTopSafe,
            density = density,
        )
        assertTrue(tinyLabel.placeBelow)
        assertTrue(tinyLabel.labelTopYPx >= landTopSafe)
        assertTrue(tinyLabel.labelBottomYPx <= tinyScreenH - dp(4f) + 0.01f)
    }
}
