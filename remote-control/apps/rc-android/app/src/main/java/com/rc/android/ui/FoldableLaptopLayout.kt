package com.rc.android.ui

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** Minimum `smallestScreenWidthDp` identifying an unfolded foldable inner display or tablet. */
internal const val FOLDABLE_INNER_MIN_SW_DP = 580

/**
 * Two streamlined lower-deck interaction modes in 50/50 Foldable Laptop Mode:
 * 1. [KeyboardAndTrackpad]: Top Touch-Bar/Fn row + 5-row 1:1 compact keyboard + centered dot-matrix trackpad + flanking orbs.
 * 2. [FullTrackpad]: Top Touch-Bar/Fn row + full-height centered dot-matrix trackpad + flanking orbs (keyboard collapsed).
 */
internal enum class LaptopDeckMode(val prefKey: String) {
    KeyboardAndTrackpad("split"),
    FullTrackpad("trackpad"),
    ;

    companion object {
        fun fromPrefKey(key: String?): LaptopDeckMode =
            if (key == FullTrackpad.prefKey) FullTrackpad else KeyboardAndTrackpad
    }
}

/**
 * Resolves the effective lower-deck mode (2-mode system: [LaptopDeckMode.KeyboardAndTrackpad] or [LaptopDeckMode.FullTrackpad]).
 */
@Suppress("UNUSED_PARAMETER")
internal fun resolveEffectiveLaptopDeckMode(
    preferred: LaptopDeckMode,
    bottomDeckHeightDp: Float,
): LaptopDeckMode = preferred

/**
 * Strictly symmetric dot-matrix layout specification guaranteeing all 4 margins
 * (`left`, `right`, `top`, `bottom`) equal [marginPx] while keeping horizontal and vertical
 * dot pitch (`stepXPx`, `stepYPx`) closely matched to `targetStepPx`.
 */
internal data class EqualMarginDotGrid(
    val marginPx: Float,
    val cols: Int,
    val rows: Int,
    val stepXPx: Float,
    val stepYPx: Float,
    val widthPx: Float,
    val heightPx: Float,
) {
    val firstXPx: Float get() = marginPx
    val firstYPx: Float get() = marginPx
    val lastXPx: Float get() = if (cols > 1) marginPx + (cols - 1) * stepXPx else widthPx * 0.5f
    val lastYPx: Float get() = if (rows > 1) marginPx + (rows - 1) * stepYPx else heightPx * 0.5f
    val leftMarginPx: Float get() = firstXPx
    val rightMarginPx: Float get() = widthPx - lastXPx
    val topMarginPx: Float get() = firstYPx
    val bottomMarginPx: Float get() = heightPx - lastYPx
}

internal fun computeEqualMarginDotGrid(
    widthPx: Float,
    heightPx: Float,
    marginPx: Float,
    targetStepPx: Float,
): EqualMarginDotGrid {
    val safeStep = targetStepPx.coerceAtLeast(4f)
    val clampedMargin = marginPx.coerceAtLeast(2f).coerceAtMost(minOf(widthPx, heightPx) * 0.45f)
    val innerW = (widthPx - clampedMargin * 2f).coerceAtLeast(0f)
    val innerH = (heightPx - clampedMargin * 2f).coerceAtLeast(0f)
    if (innerW < safeStep || innerH < safeStep) {
        return EqualMarginDotGrid(
            marginPx = clampedMargin,
            cols = 1,
            rows = 1,
            stepXPx = 0f,
            stepYPx = 0f,
            widthPx = widthPx,
            heightPx = heightPx,
        )
    }
    val intervalsX = (innerW / safeStep).roundToInt().coerceAtLeast(1)
    val intervalsY = (innerH / safeStep).roundToInt().coerceAtLeast(1)
    return EqualMarginDotGrid(
        marginPx = clampedMargin,
        cols = intervalsX + 1,
        rows = intervalsY + 1,
        stepXPx = innerW / intervalsX.toFloat(),
        stepYPx = innerH / intervalsY.toFloat(),
        widthPx = widthPx,
        heightPx = heightPx,
    )
}

/**
 * Snapshot of the physical foldable hinge / crease reported by Jetpack WindowManager.
 */
data class FoldCreaseInfo(
    val hasFoldFeature: Boolean = false,
    val isHorizontal: Boolean = false,
    val isHalfOpened: Boolean = false,
    val boundsTopPx: Int = 0,
    val boundsBottomPx: Int = 0,
) {
    /** Alias matching [rememberMobileFormPosture]'s `hasFoldingFeature` check. */
    val hasFold: Boolean
        get() = hasFoldFeature

    /** True when the foldable is half-folded (`HALF_OPENED`) across a horizontal crease (tabletop laptop posture). */
    val isTabletopHalfFold: Boolean
        get() = hasFoldFeature && isHorizontal && isHalfOpened

    val rawHeightPx: Int
        get() = if (hasFoldFeature && isHorizontal) (boundsBottomPx - boundsTopPx).coerceAtLeast(0) else 0
}

/**
 * Clean crease-avoiding pixel layout for 50/50 Foldable Laptop Mode:
 * - Zone 1 (Top Monitor): `0 .. seamTopPx` (`topMonitorHeightPx` — 100% of display above the physical fold crease)
 * - Physical Crease Valley: `seamTopPx .. seamBottomPx` (`seamHeightPx` — empty non-interactive fold valley, `0` when flat)
 * - Zone 2 (Lower Laptop Deck): `seamBottomPx .. screenHeightPx` (`bottomKeyboardHeightPx` — Touch-Bar/Fn row + Keyboard/Trackpad)
 */
internal data class LaptopSplitGeometry(
    val creaseCenterYPx: Int,
    val seamTopPx: Int,
    val seamBottomPx: Int,
    val topMonitorHeightPx: Int,
    val seamHeightPx: Int,
    val bottomKeyboardHeightPx: Int,
)

/**
 * Canonical 3-state policy deciding whether 50/50 Laptop Mode should auto-activate:
 * - [MobileFormMode.FoldedPhone]: ALWAYS `false` (cover/regular phone or narrow split pane never auto-splits).
 * - [MobileFormMode.UnfoldedLandscape]: ONLY physical tabletop half-fold (`HALF_OPENED && isHorizontal`)
 *   auto-activates; 180° FLAT always defaults to full Pad fullscreen (top capsule keeps one-tap toggle).
 * - [MobileFormMode.UnfoldedPortrait]: ONLY physical tabletop half-fold (`HALF_OPENED && isHorizontal`)
 *   auto-activates; 180° FLAT defaults to full large-screen view + top capsule `LaptopMac` one-tap toggle.
 */
internal fun shouldAutoActivateLaptopMode(
    autoEnabled: Boolean,
    formMode: MobileFormMode,
    crease: FoldCreaseInfo,
): Boolean {
    if (!autoEnabled) return false
    return when (formMode) {
        MobileFormMode.FoldedPhone -> false
        MobileFormMode.UnfoldedLandscape -> crease.isTabletopHalfFold
        MobileFormMode.UnfoldedPortrait -> crease.isTabletopHalfFold
    }
}

/**
 * Resolves effective 50/50 Laptop Mode state for the 3-state [MobileFormMode] model:
 * - [MobileFormMode.FoldedPhone]: ALWAYS `false` regardless of manual override or hinge posture.
 * - Unfolded states: [manualOverride] (`true` = manually pinned ON, `false` = manually exited in current posture)
 *   overrides [shouldAutoActivateLaptopMode].
 */
internal fun resolveLaptopSplitActive(
    manualOverride: Boolean?,
    autoEnabled: Boolean,
    formMode: MobileFormMode,
    crease: FoldCreaseInfo,
): Boolean {
    if (formMode == MobileFormMode.FoldedPhone) return false
    if (manualOverride != null) return manualOverride
    return shouldAutoActivateLaptopMode(
        autoEnabled = autoEnabled,
        formMode = formMode,
        crease = crease,
    )
}

/**
 * Legacy compatibility overload kept for existing external callers. Prefer the 3-state
 * [shouldAutoActivateLaptopMode] overload taking [MobileFormMode].
 */
internal fun shouldAutoActivateLaptopMode(
    autoEnabled: Boolean,
    isFoldableInnerScreen: Boolean,
    crease: FoldCreaseInfo,
    @Suppress("UNUSED_PARAMETER") rotatedOnInnerScreen: Boolean,
): Boolean = shouldAutoActivateLaptopMode(
    autoEnabled = autoEnabled,
    formMode = if (isFoldableInnerScreen) MobileFormMode.UnfoldedLandscape else MobileFormMode.FoldedPhone,
    crease = crease,
)

/**
 * Legacy compatibility overload kept for existing external callers. Prefer the 3-state
 * [resolveLaptopSplitActive] overload taking [MobileFormMode].
 */
internal fun resolveLaptopSplitActive(
    manualOverride: Boolean?,
    autoEnabled: Boolean,
    isFoldableInnerScreen: Boolean,
    crease: FoldCreaseInfo,
    @Suppress("UNUSED_PARAMETER") rotatedOnInnerScreen: Boolean,
): Boolean = resolveLaptopSplitActive(
    manualOverride = manualOverride,
    autoEnabled = autoEnabled,
    formMode = if (isFoldableInnerScreen) MobileFormMode.UnfoldedLandscape else MobileFormMode.FoldedPhone,
    crease = crease,
)

/**
 * Computes the crease-avoiding 50/50 split:
 * - Gives 100% of pixels above the physical fold crease (`boundsTopPx`) to the top desktop monitor.
 * - Starts the lower interactive deck strictly below the physical fold crease (`boundsBottomPx` + optional `hingeBreathingGapPx`)
 *   so no keycap or toolbar button ever sits inside the curved hinge valley.
 */
internal fun computeLaptopSplitGeometry(
    screenHeightPx: Int,
    topSafePx: Int,
    navBottomPx: Int,
    hingeBreathingGapPx: Int = 0,
    minPaneHeightPx: Int,
    crease: FoldCreaseInfo,
): LaptopSplitGeometry {
    val safeScreenH = screenHeightPx.coerceAtLeast(1)
    val hasValidCrease = crease.hasFoldFeature && crease.isHorizontal && crease.boundsBottomPx > 0
    val rawCenter = if (hasValidCrease) {
        (crease.boundsTopPx + crease.boundsBottomPx) / 2
    } else {
        safeScreenH / 2
    }
    val minCenter = (safeScreenH * 0.38f).roundToInt()
    val maxCenter = (safeScreenH * 0.62f).roundToInt().coerceAtLeast(minCenter)
    val creaseCenterY = rawCenter.coerceIn(minCenter, maxCenter)

    val rawValleyH = (crease.rawHeightPx + hingeBreathingGapPx * 2)
        .coerceAtMost((safeScreenH * 0.14f).roundToInt().coerceAtLeast(0))

    val minTop = (topSafePx + minPaneHeightPx).coerceAtMost(safeScreenH / 2)
    val maxBottom = (safeScreenH - navBottomPx - minPaneHeightPx).coerceAtLeast(minTop + rawValleyH)

    val idealTop = if (hasValidCrease) {
        crease.boundsTopPx - hingeBreathingGapPx
    } else {
        creaseCenterY - rawValleyH / 2
    }
    val seamTop = idealTop.coerceIn(minTop, (maxBottom - rawValleyH).coerceAtLeast(minTop))
    val seamBottom = (seamTop + rawValleyH).coerceAtMost(safeScreenH)
    val seamH = (seamBottom - seamTop).coerceAtLeast(0)
    val bottomH = (safeScreenH - seamBottom).coerceAtLeast(1)

    return LaptopSplitGeometry(
        creaseCenterYPx = creaseCenterY,
        seamTopPx = seamTop,
        seamBottomPx = seamBottom,
        topMonitorHeightPx = seamTop.coerceAtLeast(1),
        seamHeightPx = seamH,
        bottomKeyboardHeightPx = bottomH,
    )
}

private tailrec fun Context.findHostActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findHostActivity()
    else -> null
}

/**
 * Observes Jetpack WindowManager's [WindowInfoTracker] for live foldable hinge posture & crease bounds.
 */
@Composable
internal fun rememberFoldCreaseInfo(): State<FoldCreaseInfo> {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val activity = remember(context) { context.findHostActivity() }
    val state = remember { mutableStateOf(FoldCreaseInfo()) }

    LaunchedEffect(activity, lifecycleOwner) {
        val act = activity ?: return@LaunchedEffect
        val tracker = runCatching { WindowInfoTracker.getOrCreate(act) }.getOrNull() ?: return@LaunchedEffect
        lifecycleOwner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            runCatching {
                tracker.windowLayoutInfo(act).collect { info ->
                    val fold = info.displayFeatures.filterIsInstance<FoldingFeature>().firstOrNull()
                    state.value = if (fold == null) {
                        FoldCreaseInfo()
                    } else {
                        FoldCreaseInfo(
                            hasFoldFeature = true,
                            isHorizontal = fold.orientation == FoldingFeature.Orientation.HORIZONTAL,
                            isHalfOpened = fold.state == FoldingFeature.State.HALF_OPENED,
                            boundsTopPx = fold.bounds.top,
                            boundsBottomPx = fold.bounds.bottom,
                        )
                    }
                }
            }
        }
    }
    return state
}

/**
 * Three interaction states for the right-edge vertical scroll wheel strip inside the trackpad:
 * 1. [IdleVisible]: Finger lifted — scroll wheel strip glides gracefully back into view.
 * 2. [AutoHidden]: First touch landed on the main non-wheel trackpad area — wheel smoothly tucks
 *    into the right edge so cursor sweeps can use 100% of the trackpad width without snagging.
 * 3. [DirectActive]: First touch landed directly on the wheel strip — immediately illuminates,
 *    fires crisp haptic feedback, and streams 2-finger-equivalent vertical page scroll deltas.
 */
internal enum class TrackpadWheelState {
    IdleVisible,
    AutoHidden,
    DirectActive,
}

internal const val TRACKPAD_WHEEL_UNITS_PER_DP = 5.0f
internal const val TRACKPAD_WHEEL_SEND_STEP_UNITS = 14f
internal const val TRACKPAD_WHEEL_DETENT_UNITS = 110f

/**
 * Pure state machine & accumulator for the trackpad right-edge vertical scroll wheel strip.
 * Matches the exact natural scroll direction & momentum curve of 2-finger vertical trackpad swipes.
 */
internal class TrackpadVerticalWheelMachine {
    var state: TrackpadWheelState = TrackpadWheelState.IdleVisible
        private set

    var scrollPhasePx: Float = 0f
        private set

    var touchNormY: Float = 0.5f
        private set

    private var wheelAccumUnits: Float = 0f
    private var detentAccumUnits: Float = 0f
    private var velUnitsPerSec: Float = 0f

    val isVisible: Boolean
        get() = state != TrackpadWheelState.AutoHidden

    val isActive: Boolean
        get() = state == TrackpadWheelState.DirectActive

    fun isPointInWheelZone(
        xPx: Float,
        yPx: Float,
        padWidthPx: Float,
        padHeightPx: Float,
        wheelZoneWidthPx: Float,
        verticalInsetPx: Float = 0f,
    ): Boolean {
        if (padWidthPx <= wheelZoneWidthPx * 2f || padHeightPx <= verticalInsetPx * 2f) return false
        return xPx >= (padWidthPx - wheelZoneWidthPx) &&
            yPx >= verticalInsetPx &&
            yPx <= (padHeightPx - verticalInsetPx)
    }

    /** Called when first pointer touches down on the main non-wheel trackpad area. */
    fun onNonWheelTrackpadDown() {
        if (state == TrackpadWheelState.IdleVisible) {
            state = TrackpadWheelState.AutoHidden
        }
    }

    /** Called immediately when first pointer touches directly on the right-edge scroll wheel strip. */
    fun onWheelDirectDown(yPx: Float, stripHeightPx: Float) {
        state = TrackpadWheelState.DirectActive
        wheelAccumUnits = 0f
        detentAccumUnits = 0f
        velUnitsPerSec = 0f
        updateTouchNormY(yPx, stripHeightPx)
    }

    /**
     * Feeds vertical drag delta while [state] == [TrackpadWheelState.DirectActive].
     * Uses `+dyPx` matching `TwoFingerScrollEngine` so sliding up/down scrolls the page
     * identically to a 2-finger vertical swipe on the trackpad.
     */
    fun onWheelDrag(
        dyPx: Float,
        currentYPx: Float,
        stripHeightPx: Float,
        dtMs: Long,
        densityScale: Float,
        sendWheel: (delta: Int) -> Unit,
        onDetentTick: () -> Unit = {},
    ) {
        if (state != TrackpadWheelState.DirectActive) return
        updateTouchNormY(currentYPx, stripHeightPx)
        if (dyPx == 0f) return

        scrollPhasePx += dyPx
        val scale = densityScale.coerceAtLeast(0.01f)
        val dUnits = (dyPx / scale) * TRACKPAD_WHEEL_UNITS_PER_DP
        wheelAccumUnits += dUnits
        detentAccumUnits += dUnits

        if (dtMs in 1L..120L) {
            val instV = dUnits * 1000f / dtMs.toFloat()
            velUnitsPerSec = velUnitsPerSec * 0.44f + instV * 0.56f
        } else {
            velUnitsPerSec = 0f
        }

        if (abs(wheelAccumUnits) >= TRACKPAD_WHEEL_SEND_STEP_UNITS) {
            val step = wheelAccumUnits.toInt()
            wheelAccumUnits -= step.toFloat()
            if (step != 0) sendWheel(step)
        }

        if (abs(detentAccumUnits) >= TRACKPAD_WHEEL_DETENT_UNITS) {
            detentAccumUnits %= TRACKPAD_WHEEL_DETENT_UNITS
            onDetentTick()
        }
    }

    /** Called when all pointers lift from either the main trackpad or the wheel strip. */
    fun onAllPointersUp(
        idleMs: Long = 0L,
        onFling: (vyUnitsPerSec: Float) -> Unit = {},
    ) {
        if (state == TrackpadWheelState.DirectActive) {
            if (abs(wheelAccumUnits) >= 1f) {
                wheelAccumUnits = 0f
            }
            val vy = velUnitsPerSec
            velUnitsPerSec = 0f
            if (idleMs <= 95L && abs(vy) >= 160f) {
                onFling(vy.coerceIn(-3000f, 3000f))
            }
        }
        wheelAccumUnits = 0f
        detentAccumUnits = 0f
        state = TrackpadWheelState.IdleVisible
    }

    private fun updateTouchNormY(yPx: Float, stripHeightPx: Float) {
        val safeH = stripHeightPx.coerceAtLeast(1f)
        touchNormY = (yPx / safeH).coerceIn(0.08f, 0.92f)
    }
}

/** Default trackpad dot-matrix granular haptic strength (`0..100`, where `0` = completely off). */
internal const val DEFAULT_TRACKPAD_HAPTIC_PCT = 38

/** Meteor centerline spine phosphor time constant (ms): keeps the core trajectory glowing long & silky. */
internal const val TRACKPAD_METEOR_SPINE_TAU_MS = 680f

/** Meteor outer-head rim phosphor time constant (ms): wide head contracts rapidly into a thin tapering tail. */
internal const val TRACKPAD_METEOR_RIM_TAU_MS = 50f

/** Minimum interval (ms) between consecutive linear-motor grain pulses so fast swipes stay crisp & particulate. */
internal const val TRACKPAD_GRAIN_MIN_INTERVAL_MS = 14L

/**
 * Per-dot meteor luminescence & tactile dot-ignition engine for the Precision Trackpad:
 * 1. Stores energy (`0f..1f`) and radial decay time-constant (`decayTauMs`) directly on every physical dot in
 *    [EqualMarginDotGrid] (zero sample-ring eviction, zero heap allocations during 120Hz sliding).
 * 2. Initial touch/click illuminates the full `exciteRadiusPx` dome; during sliding, centerline spine dots receive
 *    long persistence ([TRACKPAD_METEOR_SPINE_TAU_MS]) while outer flank dots decay rapidly ([TRACKPAD_METEOR_RIM_TAU_MS]),
 *    sculpting an authentic tapering meteor ("流星") whose tail progressively narrows, shrinks, and fades out.
 * 3. Binds granular haptic ticks `1:1` to stepping onto and lighting up new physical matrix dots `(row, col)`,
 *    with distance hysteresis (`0.16 * pitch`) so stationary holds never chatter while continuous sliding produces
 *    a machined particulate surface feel ("颗粒感").
 */
internal class TrackpadPerDotMatrix {
    var widthPx: Float = 0f
        private set
    var heightPx: Float = 0f
        private set
    var grid: EqualMarginDotGrid? = null
        private set
    var energies: FloatArray = FloatArray(0)
        private set
    var decayTauMs: FloatArray = FloatArray(0)
        private set

    private val activePointers = HashMap<Long, Pair<Float, Float>>(4)
    private val lastPointerPos = HashMap<Long, Pair<Float, Float>>(4)
    private val lastPointerDotIdx = HashMap<Long, Int>(4)

    fun ensureGrid(
        wPx: Float,
        hPx: Float,
        marginPx: Float,
        targetStepPx: Float,
    ): EqualMarginDotGrid {
        val existing = grid
        if (existing != null && widthPx == wPx && heightPx == hPx) {
            return existing
        }
        val spec = computeEqualMarginDotGrid(
            widthPx = wPx,
            heightPx = hPx,
            marginPx = marginPx,
            targetStepPx = targetStepPx,
        )
        widthPx = wPx
        heightPx = hPx
        grid = spec
        val total = (spec.rows * spec.cols).coerceAtLeast(1)
        if (energies.size != total) {
            energies = FloatArray(total)
            decayTauMs = FloatArray(total)
        } else {
            energies.fill(0f)
            decayTauMs.fill(0f)
        }
        lastPointerDotIdx.clear()
        return spec
    }

    fun activePointerPositions(): Collection<Pair<Float, Float>> = activePointers.values

    fun hasActivePointers(): Boolean = activePointers.isNotEmpty()

    fun onDown(
        pointerId: Long,
        xPx: Float,
        yPx: Float,
        exciteRadiusPx: Float,
    ) {
        val pt = xPx to yPx
        activePointers[pointerId] = pt
        lastPointerPos[pointerId] = pt
        exciteAt(xPx, yPx, exciteRadiusPx)
        nearestDotIndexWithinReach(xPx, yPx)?.let { idx ->
            lastPointerDotIdx[pointerId] = idx
        }
    }

    /**
     * Excites all matrix dots along the interpolated segment from the pointer's previous position to `(xPx, yPx)`
     * and returns the count of newly entered & illuminated physical matrix dots along this move step.
     */
    fun onMove(
        pointerId: Long,
        xPx: Float,
        yPx: Float,
        exciteRadiusPx: Float,
        subStepPx: Float,
    ): Int {
        val cur = xPx to yPx
        activePointers[pointerId] = cur
        val prev = lastPointerPos[pointerId]
        if (prev == null) {
            lastPointerPos[pointerId] = cur
            exciteAt(xPx, yPx, exciteRadiusPx)
            nearestDotIndexWithinReach(xPx, yPx)?.let { lastPointerDotIdx[pointerId] = it }
            return 0
        }

        val dx = xPx - prev.first
        val dy = yPx - prev.second
        val dist = hypot(dx, dy)
        if (dist < 0.5f) {
            exciteAt(xPx, yPx, exciteRadiusPx)
            return 0
        }

        val safeStep = subStepPx.coerceAtLeast(2f)
        val steps = ceil(dist / safeStep).toInt().coerceIn(1, 72)
        var newlyLit = 0
        for (i in 1..steps) {
            val t = i.toFloat() / steps.toFloat()
            val sx = prev.first + dx * t
            val sy = prev.second + dy * t
            exciteAt(sx, sy, exciteRadiusPx)
            if (advancePointerDotWithHysteresis(pointerId, sx, sy)) {
                newlyLit++
            }
        }
        lastPointerPos[pointerId] = cur
        return newlyLit
    }

    fun onUp(pointerId: Long) {
        activePointers.remove(pointerId)
        lastPointerPos.remove(pointerId)
        lastPointerDotIdx.remove(pointerId)
    }

    fun onAllUp() {
        activePointers.clear()
        lastPointerPos.clear()
        lastPointerDotIdx.clear()
    }

    /**
     * Advances differential per-dot meteor decay by [dtMs] and refreshes held pointers so initial press
     * halos keep their full radius while held. Outer flank dots decay fast and centerline spine dots
     * linger long, naturally tapering the trailing wake from wide head -> thin tail -> pinpoint vanish.
     */
    fun stepFrame(
        dtMs: Long,
        exciteRadiusPx: Float,
    ): Boolean {
        val dt = dtMs.coerceAtLeast(1L).toFloat()
        var anyLit = false
        val arr = energies
        val taus = decayTauMs
        for (i in arr.indices) {
            val cur = arr[i]
            if (cur <= 0f) continue
            val tau = taus[i].coerceAtLeast(40f)
            val next = cur * exp(-dt / tau)
            if (next >= 0.012f) {
                arr[i] = next
                anyLit = true
            } else {
                arr[i] = 0f
                taus[i] = 0f
            }
        }
        if (activePointers.isNotEmpty()) {
            for ((_, p) in activePointers) {
                exciteAt(p.first, p.second, exciteRadiusPx)
            }
            anyLit = true
        }
        return anyLit
    }

    private fun exciteAt(xPx: Float, yPx: Float, radiusPx: Float) {
        val spec = grid ?: return
        val arr = energies
        val taus = decayTauMs
        if (arr.isEmpty() || spec.cols <= 0 || spec.rows <= 0) return
        val r = radiusPx.coerceAtLeast(4f)
        val rSq = r * r
        val invR = 1f / r
        val tauSpan = TRACKPAD_METEOR_SPINE_TAU_MS - TRACKPAD_METEOR_RIM_TAU_MS
        val stepX = spec.stepXPx.coerceAtLeast(1f)
        val stepY = spec.stepYPx.coerceAtLeast(1f)
        val colStart = floor((xPx - r - spec.firstXPx) / stepX).toInt().coerceIn(0, spec.cols - 1)
        val colEnd = ceil((xPx + r - spec.firstXPx) / stepX).toInt().coerceIn(0, spec.cols - 1)
        val rowStart = floor((yPx - r - spec.firstYPx) / stepY).toInt().coerceIn(0, spec.rows - 1)
        val rowEnd = ceil((yPx + r - spec.firstYPx) / stepY).toInt().coerceIn(0, spec.rows - 1)

        for (row in rowStart..rowEnd) {
            val dy = (spec.firstYPx + row * spec.stepYPx) - yPx
            val dySq = dy * dy
            val rowBase = row * spec.cols
            for (col in colStart..colEnd) {
                val dx = (spec.firstXPx + col * spec.stepXPx) - xPx
                val dSq = dx * dx + dySq
                if (dSq < rSq) {
                    val u = 1f - dSq / rSq
                    // Keep exact initial press area & dome profile (`u^0.80`), while assigning steep radial
                    // persistence (`tauNew`: 680ms at spine -> 50ms at rim) so even short ~300ms swipes taper 5 -> 3 -> 1!
                    val eNew = u.pow(0.80f)
                    val rNorm = (sqrt(dSq) * invR).coerceIn(0f, 1f)
                    val closeness = 1f - rNorm
                    val tauNew = TRACKPAD_METEOR_RIM_TAU_MS + tauSpan * closeness.pow(4.6f)

                    val idx = rowBase + col
                    val prevE = arr[idx]
                    val prevImpulse = prevE * taus[idx]
                    val newImpulse = eNew * tauNew
                    val nextE = if (eNew > prevE) eNew else prevE
                    arr[idx] = nextE
                    if (nextE > 0f) {
                        taus[idx] = (if (newImpulse > prevImpulse) newImpulse else prevImpulse) / nextE
                    }
                }
            }
        }
    }

    private fun nearestDotIndexWithinReach(xPx: Float, yPx: Float): Int? {
        val spec = grid ?: return null
        if (spec.cols <= 0 || spec.rows <= 0) return null
        val stepX = if (spec.stepXPx > 0.5f) spec.stepXPx else 1f
        val stepY = if (spec.stepYPx > 0.5f) spec.stepYPx else 1f
        val col = ((xPx - spec.firstXPx) / stepX).roundToInt().coerceIn(0, spec.cols - 1)
        val row = ((yPx - spec.firstYPx) / stepY).roundToInt().coerceIn(0, spec.rows - 1)
        val dotX = spec.firstXPx + col * spec.stepXPx
        val dotY = spec.firstYPx + row * spec.stepYPx
        val maxReach = maxOf(stepX, stepY) * 1.15f
        if (hypot(xPx - dotX, yPx - dotY) > maxReach) return null
        return row * spec.cols + col
    }

    private fun advancePointerDotWithHysteresis(pointerId: Long, xPx: Float, yPx: Float): Boolean {
        val spec = grid ?: return false
        if (spec.cols <= 0 || spec.rows <= 0) return false
        val stepX = if (spec.stepXPx > 0.5f) spec.stepXPx else 1f
        val stepY = if (spec.stepYPx > 0.5f) spec.stepYPx else 1f
        val candCol = ((xPx - spec.firstXPx) / stepX).roundToInt().coerceIn(0, spec.cols - 1)
        val candRow = ((yPx - spec.firstYPx) / stepY).roundToInt().coerceIn(0, spec.rows - 1)
        val candDotX = spec.firstXPx + candCol * spec.stepXPx
        val candDotY = spec.firstYPx + candRow * spec.stepYPx
        val candDist = hypot(xPx - candDotX, yPx - candDotY)
        val maxReach = maxOf(stepX, stepY) * 1.15f
        if (candDist > maxReach) return false

        val candIdx = candRow * spec.cols + candCol
        val prevIdx = lastPointerDotIdx[pointerId]
        if (prevIdx == null) {
            lastPointerDotIdx[pointerId] = candIdx
            return false
        }
        if (candIdx == prevIdx) return false

        val prevRow = prevIdx / spec.cols
        val prevCol = prevIdx % spec.cols
        val prevDotX = spec.firstXPx + prevCol * spec.stepXPx
        val prevDotY = spec.firstYPx + prevRow * spec.stepYPx
        val prevDist = hypot(xPx - prevDotX, yPx - prevDotY)
        val hysteresisPx = minOf(stepX, stepY) * 0.16f
        if (candDist + hysteresisPx <= prevDist) {
            lastPointerDotIdx[pointerId] = candIdx
            return true
        }
        return false
    }
}

internal data class LeftQuickOrbLayout(
    val twoColumns: Boolean,
    val orbSizeDp: Float,
    val rowGapDp: Float,
    val colGapDp: Float,
    val totalWidthDp: Float,
    val totalHeightDp: Float,
)

/**
 * Computes a non-clipping layout for the left quick-action cluster:
 * - When [includeCopyPaste] is `false` (50/50 split mode, where Row 0 already has Copy & Paste):
 *   always lays out a clean single vertical column of 3 orbs [Backspace, ShowAllWindows, LeaveRemote].
 * - When [includeCopyPaste] is `true` (Fullscreen):
 *   Default (single column, top -> bottom): [Copy, Paste, Backspace, ShowAllWindows, LeaveRemote].
 *   Compact 2-column fallback when vertical room is tight:
 *   Outer left column = [Backspace, ShowAllWindows, LeaveRemote];
 *   Inner right column (top-aligned, keeping open space beside LeaveRemote to avoid mis-taps) = [Copy, Paste].
 */
internal fun computeLeftQuickOrbLayout(
    availWidthDp: Float,
    availHeightDp: Float,
    preferredOrbSizeDp: Float = 46f,
    preferredGapDp: Float = 10f,
    includeCopyPaste: Boolean = true,
): LeftQuickOrbLayout {
    val safeW = availWidthDp.coerceAtLeast(24f)
    val safeH = availHeightDp.coerceAtLeast(112f)
    val prefOrb = preferredOrbSizeDp.coerceIn(32f, 52f)
    val prefGap = preferredGapDp.coerceIn(4f, 14f)

    if (!includeCopyPaste) {
        val fullThreeH = prefOrb * 3f + prefGap * 2f
        if (safeH >= fullThreeH && safeW >= prefOrb) {
            return LeftQuickOrbLayout(
                twoColumns = false,
                orbSizeDp = prefOrb,
                rowGapDp = prefGap,
                colGapDp = 0f,
                totalWidthDp = prefOrb,
                totalHeightDp = fullThreeH,
            )
        }
        val tightGap = if (safeH >= 124f) minOf(prefGap, 5f) else 4f
        val fitOrb = ((safeH - tightGap * 2f) / 3f).coerceIn(28f, minOf(prefOrb, safeW))
        return LeftQuickOrbLayout(
            twoColumns = false,
            orbSizeDp = fitOrb,
            rowGapDp = tightGap,
            colGapDp = 0f,
            totalWidthDp = fitOrb,
            totalHeightDp = fitOrb * 3f + tightGap * 2f,
        )
    }

    // 1. Full preferred single vertical column of 5 orbs
    val fullSingleH = prefOrb * 5f + prefGap * 4f
    if (safeH >= fullSingleH && safeW >= prefOrb) {
        return LeftQuickOrbLayout(
            twoColumns = false,
            orbSizeDp = prefOrb,
            rowGapDp = prefGap,
            colGapDp = 0f,
            totalWidthDp = prefOrb,
            totalHeightDp = fullSingleH,
        )
    }

    // 2. Slightly tighter single vertical column if each orb stays >= 38dp
    val tightSingleGap = minOf(prefGap, 7f)
    val fitSingleOrb = ((safeH - tightSingleGap * 4f) / 5f).coerceAtMost(prefOrb)
    if (fitSingleOrb >= 38f && safeW >= fitSingleOrb) {
        return LeftQuickOrbLayout(
            twoColumns = false,
            orbSizeDp = fitSingleOrb,
            rowGapDp = tightSingleGap,
            colGapDp = 0f,
            totalWidthDp = fitSingleOrb,
            totalHeightDp = fitSingleOrb * 5f + tightSingleGap * 4f,
        )
    }

    // 3. Compact 2-column cluster (3 rows tall x 2 cols wide)
    val colGap = if (safeW >= 92f) 8f else 5f
    val rowGap = if (safeH >= 136f) 6f else 4f
    val maxOrbW = ((safeW - colGap) / 2f).coerceAtMost(prefOrb)
    val maxOrbH = ((safeH - rowGap * 2f) / 3f).coerceAtMost(prefOrb)
    val twoColOrb = minOf(maxOrbW, maxOrbH)
    if (twoColOrb >= 32f) {
        return LeftQuickOrbLayout(
            twoColumns = true,
            orbSizeDp = twoColOrb,
            rowGapDp = rowGap,
            colGapDp = colGap,
            totalWidthDp = twoColOrb * 2f + colGap,
            totalHeightDp = twoColOrb * 3f + rowGap * 2f,
        )
    }

    // 4. Defensive fallback for extreme narrow + short bounds
    val fbGap = 4f
    val fbOrb = ((safeH - fbGap * 4f) / 5f).coerceIn(24f, minOf(prefOrb, safeW))
    return LeftQuickOrbLayout(
        twoColumns = false,
        orbSizeDp = fbOrb,
        rowGapDp = fbGap,
        colGapDp = 0f,
        totalWidthDp = fbOrb,
        totalHeightDp = fbOrb * 5f + fbGap * 4f,
    )
}
