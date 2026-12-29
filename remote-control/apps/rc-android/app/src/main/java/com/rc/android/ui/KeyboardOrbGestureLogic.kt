package com.rc.android.ui

import kotlin.math.abs
import kotlin.math.hypot

internal const val KEYBOARD_ORB_LONG_PRESS_MS = 280L
internal const val KEYBOARD_ORB_PENDING_SLOP_DP = 16f
internal const val KEYBOARD_ORB_SLOT_GAP_DP = 10f
internal const val KEYBOARD_ORB_CONTAINER_PAD_DP = 4f
internal const val KEYBOARD_ORB_HYSTERESIS_DP = 5f
internal const val KEYBOARD_ORB_CANCEL_VERTICAL_DP = 56f
internal const val KEYBOARD_ORB_CANCEL_RIGHT_DP = 36f

internal enum class KeyboardOrbOption {
    FloatingKeyboard,
    SystemIme,
}

internal enum class KeyboardOrbGesturePhase {
    Idle,
    PendingTap,
    MenuExpanded,
    Cancelled,
}

internal sealed class KeyboardOrbEvent {
    data object None : KeyboardOrbEvent()
    data object TapPrimary : KeyboardOrbEvent()
    data object MenuOpened : KeyboardOrbEvent()
    data class SelectionChanged(val option: KeyboardOrbOption?) : KeyboardOrbEvent()
    data class CommitOption(val option: KeyboardOrbOption) : KeyboardOrbEvent()
    data object CancelMenu : KeyboardOrbEvent()
}

internal data class KeyboardOrbGestureConfig(
    val longPressMs: Long = KEYBOARD_ORB_LONG_PRESS_MS,
    val pendingSlopPx: Float,
    val optionStepPx: Float,
    val hysteresisPx: Float,
    val cancelVerticalPx: Float,
    val cancelRightPx: Float,
) {
    companion object {
        fun fromDp(
            density: Float,
            btnSizeDp: Float,
            slotGapDp: Float = KEYBOARD_ORB_SLOT_GAP_DP,
        ): KeyboardOrbGestureConfig {
            val d = density.coerceAtLeast(0.5f)
            return KeyboardOrbGestureConfig(
                longPressMs = KEYBOARD_ORB_LONG_PRESS_MS,
                pendingSlopPx = KEYBOARD_ORB_PENDING_SLOP_DP * d,
                optionStepPx = (btnSizeDp + slotGapDp) * d,
                hysteresisPx = KEYBOARD_ORB_HYSTERESIS_DP * d,
                cancelVerticalPx = KEYBOARD_ORB_CANCEL_VERTICAL_DP * d,
                cancelRightPx = KEYBOARD_ORB_CANCEL_RIGHT_DP * d,
            )
        }
    }
}

/**
 * Pure Kotlin single-finger continuous gesture state machine for the bottom-right keyboard orb:
 * - Short tap (`< 280ms`, travel `<= 16dp`): emits [KeyboardOrbEvent.TapPrimary].
 * - Hold (`>= 280ms`): opens the 2-slot horizontal capsule with [KeyboardOrbOption.FloatingKeyboard]
 *   pre-selected in place; sliding left past `midX - 5dp` switches to [KeyboardOrbOption.SystemIme]
 *   with `±5dp` hysteresis and no narrow left bound (fast leftward flicks stay locked on System IME).
 * - Moving `|dy| > 56dp` or `dx > 36dp` enters cancel (`selectedOption = null`); returning re-selects.
 */
internal class KeyboardOrbGestureMachine(
    private val config: KeyboardOrbGestureConfig,
) {
    var phase: KeyboardOrbGesturePhase = KeyboardOrbGesturePhase.Idle
        private set

    var selectedOption: KeyboardOrbOption? = null
        private set

    private var downTimeMs: Long = 0L
    private var lastDxPx: Float = 0f
    private var lastDyPx: Float = 0f

    fun onDown(nowMs: Long) {
        phase = KeyboardOrbGesturePhase.PendingTap
        selectedOption = null
        downTimeMs = nowMs
        lastDxPx = 0f
        lastDyPx = 0f
    }

    fun onLongPressTimeout(nowMs: Long): KeyboardOrbEvent {
        if (phase != KeyboardOrbGesturePhase.PendingTap) return KeyboardOrbEvent.None
        if (nowMs - downTimeMs < config.longPressMs) return KeyboardOrbEvent.None
        phase = KeyboardOrbGesturePhase.MenuExpanded
        selectedOption = KeyboardOrbOption.FloatingKeyboard
        return KeyboardOrbEvent.MenuOpened
    }

    fun onMove(dxPx: Float, dyPx: Float, nowMs: Long): KeyboardOrbEvent {
        lastDxPx = dxPx
        lastDyPx = dyPx
        return when (phase) {
            KeyboardOrbGesturePhase.PendingTap -> {
                val dist = hypot(dxPx, dyPx)
                if (dist > config.pendingSlopPx) {
                    if (nowMs - downTimeMs >= config.longPressMs) {
                        phase = KeyboardOrbGesturePhase.MenuExpanded
                        selectedOption = resolveSelection(dxPx, dyPx, KeyboardOrbOption.FloatingKeyboard)
                        KeyboardOrbEvent.MenuOpened
                    } else {
                        phase = KeyboardOrbGesturePhase.Cancelled
                        selectedOption = null
                        KeyboardOrbEvent.None
                    }
                } else if (nowMs - downTimeMs >= config.longPressMs) {
                    phase = KeyboardOrbGesturePhase.MenuExpanded
                    selectedOption = KeyboardOrbOption.FloatingKeyboard
                    KeyboardOrbEvent.MenuOpened
                } else {
                    KeyboardOrbEvent.None
                }
            }
            KeyboardOrbGesturePhase.MenuExpanded -> {
                val next = resolveSelection(dxPx, dyPx, selectedOption)
                if (next != selectedOption) {
                    selectedOption = next
                    KeyboardOrbEvent.SelectionChanged(next)
                } else {
                    KeyboardOrbEvent.None
                }
            }
            KeyboardOrbGesturePhase.Idle,
            KeyboardOrbGesturePhase.Cancelled,
            -> KeyboardOrbEvent.None
        }
    }

    fun onUp(nowMs: Long): KeyboardOrbEvent {
        val prevPhase = phase
        val prevSelection = selectedOption
        val elapsed = nowMs - downTimeMs
        reset()
        return when (prevPhase) {
            KeyboardOrbGesturePhase.PendingTap -> {
                if (elapsed < config.longPressMs) {
                    KeyboardOrbEvent.TapPrimary
                } else {
                    KeyboardOrbEvent.CommitOption(KeyboardOrbOption.FloatingKeyboard)
                }
            }
            KeyboardOrbGesturePhase.MenuExpanded -> {
                if (prevSelection != null) {
                    KeyboardOrbEvent.CommitOption(prevSelection)
                } else {
                    KeyboardOrbEvent.CancelMenu
                }
            }
            KeyboardOrbGesturePhase.Idle,
            KeyboardOrbGesturePhase.Cancelled,
            -> KeyboardOrbEvent.None
        }
    }

    fun onCancel(): KeyboardOrbEvent {
        val wasMenu = phase == KeyboardOrbGesturePhase.MenuExpanded
        reset()
        return if (wasMenu) KeyboardOrbEvent.CancelMenu else KeyboardOrbEvent.None
    }

    private fun reset() {
        phase = KeyboardOrbGesturePhase.Idle
        selectedOption = null
        downTimeMs = 0L
        lastDxPx = 0f
        lastDyPx = 0f
    }

    private fun resolveSelection(
        dxPx: Float,
        dyPx: Float,
        current: KeyboardOrbOption?,
    ): KeyboardOrbOption? {
        if (abs(dyPx) > config.cancelVerticalPx || dxPx > config.cancelRightPx) {
            return null
        }
        val midX = -config.optionStepPx * 0.5f
        val leftThreshold = midX - config.hysteresisPx
        val rightThreshold = midX + config.hysteresisPx
        return when (current) {
            KeyboardOrbOption.FloatingKeyboard -> {
                if (dxPx <= leftThreshold) KeyboardOrbOption.SystemIme else KeyboardOrbOption.FloatingKeyboard
            }
            KeyboardOrbOption.SystemIme -> {
                if (dxPx >= rightThreshold) KeyboardOrbOption.FloatingKeyboard else KeyboardOrbOption.SystemIme
            }
            null -> {
                if (dxPx <= midX) KeyboardOrbOption.SystemIme else KeyboardOrbOption.FloatingKeyboard
            }
        }
    }
}

internal data class KeyboardLayerState(
    val floatingKeyboardOpen: Boolean,
    val systemImeOpen: Boolean,
)

/**
 * Tap semantics for the bottom-right keyboard orb:
 * - Floating keyboard open -> close cleanly.
 * - System IME open -> close System IME cleanly (never slams floating keyboard onto dismissing IME).
 * - Both closed -> open floating PC keyboard.
 */
internal fun resolveKeyboardOrbTapAction(current: KeyboardLayerState): KeyboardLayerState = when {
    current.floatingKeyboardOpen -> KeyboardLayerState(floatingKeyboardOpen = false, systemImeOpen = false)
    current.systemImeOpen -> KeyboardLayerState(floatingKeyboardOpen = false, systemImeOpen = false)
    else -> KeyboardLayerState(floatingKeyboardOpen = true, systemImeOpen = false)
}

/**
 * Long-press menu commit semantics: atomically activates the chosen keyboard layer and closes
 * the other; committing an already-open layer keeps it open without accidentally toggling it off.
 */
internal fun resolveKeyboardOrbCommitAction(
    current: KeyboardLayerState,
    option: KeyboardOrbOption,
): KeyboardLayerState = when (option) {
    KeyboardOrbOption.FloatingKeyboard -> KeyboardLayerState(floatingKeyboardOpen = true, systemImeOpen = false)
    KeyboardOrbOption.SystemIme -> KeyboardLayerState(floatingKeyboardOpen = false, systemImeOpen = true)
}

internal data class KeyboardPopupGeometry(
    val popupLeftX: Float,
    val popupRightX: Float,
    val popupTopY: Float,
    val popupWidthPx: Float,
    val popupHeightPx: Float,
)

/**
 * Anchors the 2-slot horizontal keyboard action popup pixel-for-pixel over the right-edge orb
 * (`popupRightX = (orbLeftX + btnSizePx + 4dp).coerceAtMost(screenW - 2dp)`) and clamps within
 * horizontal/vertical screen edges so the capsule never clips even at tight `6dp..8dp` edge margins.
 */
internal fun computeKeyboardPopupGeometry(
    orbLeftX: Float,
    orbTopY: Float,
    btnSizePx: Float,
    screenW: Float,
    screenH: Float,
    topSafePx: Float,
    density: Float,
    slotGapDp: Float = KEYBOARD_ORB_SLOT_GAP_DP,
    containerPadDp: Float = KEYBOARD_ORB_CONTAINER_PAD_DP,
): KeyboardPopupGeometry {
    val d = density.coerceAtLeast(0.5f)
    val safeW = screenW.coerceAtLeast(1f)
    val safeH = screenH.coerceAtLeast(1f)
    val padPx = containerPadDp * d
    val gapPx = slotGapDp * d
    val edgeGuardPx = 2f * d

    val popupWidthPx = btnSizePx * 2f + gapPx + padPx * 2f
    val popupHeightPx = btnSizePx + padPx * 2f

    val desiredRightX = (orbLeftX + btnSizePx + padPx).coerceAtMost(safeW - edgeGuardPx)
    val leftX = (desiredRightX - popupWidthPx).coerceAtLeast(edgeGuardPx)
    val rightX = (leftX + popupWidthPx).coerceAtMost(safeW - edgeGuardPx)
    val maxTopY = (safeH - popupHeightPx - edgeGuardPx).coerceAtLeast(topSafePx)
    val topY = (orbTopY - padPx).coerceIn(topSafePx, maxTopY)

    return KeyboardPopupGeometry(
        popupLeftX = leftX,
        popupRightX = rightX,
        popupTopY = topY,
        popupWidthPx = popupWidthPx,
        popupHeightPx = popupHeightPx,
    )
}
