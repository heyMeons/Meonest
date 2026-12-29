package com.rc.android.ui

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Rect as AndroidRect
import android.os.Build
import android.os.SystemClock
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardReturn
import androidx.compose.material.icons.rounded.Keyboard
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.rc.android.audio.VoiceInputMode
import com.rc.android.audio.VoicePushToTalkController
import com.rc.android.input.HapticRole
import com.rc.android.input.HapticStyle
import com.rc.android.input.VirtualGamepadHaptics
import kotlinx.coroutines.delay
import kotlin.math.floor
import kotlin.math.roundToInt

private const val VOICE_CAPSULE_AUTO_TUCK_MS = 8_000L

/**
 * Shared press-and-hold push-to-talk pointer gesture modifier used by:
 * 1) Floating right-edge [VoiceInputCapsuleOverlay]
 * 2) `MorphKeyboardBar`'s inline Draft Box mic button
 * 3) `RemoteKeyBar`'s PC full-keyboard mic key
 */
internal fun Modifier.voicePushToTalkPointer(
    context: Context,
    controller: VoicePushToTalkController,
    voiceMode: VoiceInputMode,
    hostVoiceMicSupported: Boolean,
    isEn: Boolean,
    onTouchActivity: () -> Unit = {},
    onRequestRecordPermission: () -> Unit,
    onLaunchFallbackVoiceActivity: () -> Boolean,
    onSendText: (String) -> Unit,
    onShowToast: (String) -> Unit,
): Modifier = this.pointerInput(controller, voiceMode, hostVoiceMicSupported, isEn) {
    awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false)
        down.consume()
        val pointerId = down.id
        onTouchActivity()

        val hasPerm = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasPerm) {
            VirtualGamepadHaptics.playKeyHaptic(
                context = context,
                role = HapticRole.SHOULDER,
                strength = 0.5f,
                style = HapticStyle.CRISP,
                preview = true,
            )
            onRequestRecordPermission()
            while (true) {
                val ev = awaitPointerEvent()
                ev.changes.forEach { it.consume() }
                if (ev.changes.none { it.pressed }) break
            }
            onTouchActivity()
            return@awaitEachGesture
        }

        val started = controller.start(
            mode = voiceMode,
            hostVoiceMicSupported = hostVoiceMicSupported,
            isEn = isEn,
            onSendText = onSendText,
            onShowToast = onShowToast,
            onFallbackVoiceActivity = onLaunchFallbackVoiceActivity,
        )
        if (!started) {
            while (true) {
                val ev = awaitPointerEvent()
                ev.changes.forEach { it.consume() }
                if (ev.changes.none { it.pressed }) break
            }
            onTouchActivity()
            return@awaitEachGesture
        }

        VirtualGamepadHaptics.playKeyHaptic(
            context = context,
            role = HapticRole.SHOULDER,
            strength = 0.75f,
            style = HapticStyle.CRISP,
            preview = true,
        )

        var canceled = false
        try {
            while (true) {
                val ev = awaitPointerEvent()
                val ch = ev.changes.firstOrNull { it.id == pointerId }
                ev.changes.forEach { it.consume() }
                if (ch == null || !ch.pressed) {
                    break
                }
            }
        } catch (_: Throwable) {
            canceled = true
        } finally {
            controller.stop(cancel = canceled)
            onTouchActivity()
            VirtualGamepadHaptics.playKeyHaptic(
                context = context,
                role = HapticRole.SHOULDER,
                strength = 0.4f,
                style = HapticStyle.CRISP,
                preview = true,
            )
        }
    }
}

/**
 * Right-edge push-to-talk Voice + dedicated Send/Enter vertical dock & live recognition banner.
 *
 * - Option 1 architecture (Voice `[🎤]` stacked above dedicated Send/Enter `[⏎]` with 10.dp gap):
 *   supports multi-sentence continuous dictation to AI agents without mode-switching mis-submits,
 *   while keeping one-tap Enter always within right-thumb reach.
 * - Unclipped shadow container (`24.dp` transparent bleed inside AnimatedVisibility) guarantees
 *   drop shadows and active voice rings are never sliced off at container edges.
 */
@Composable
internal fun VoiceInputCapsuleOverlay(
    visible: Boolean,
    showFloatingTrigger: Boolean = true,
    showKeyboardOrb: Boolean = false,
    showPortraitScrollStrip: Boolean = false,
    floatingKeyboardActive: Boolean = false,
    systemImeActive: Boolean = false,
    onTapKeyboardOrb: () -> Unit = {},
    onCommitFloatingKeyboard: () -> Unit = {},
    onCommitSystemIme: () -> Unit = {},
    onEnsureCursorReady: () -> Unit = {},
    onWheel: (delta: Int, horizontal: Boolean) -> Unit = { _, _ -> },
    onStartScrollFling: (vxUnitsPerSec: Float, vyUnitsPerSec: Float) -> Unit = { _, _ -> },
    onCancelScrollFling: () -> Unit = {},
    controller: VoicePushToTalkController,
    voiceMode: VoiceInputMode,
    hostVoiceMicSupported: Boolean,
    edgeAutoHide: Boolean,
    tutorialActive: Boolean,
    expandTrigger: Int,
    landscape: Boolean,
    compactPhoneLandscape: Boolean = landscape,
    screenW: Float,
    screenH: Float,
    topSafePx: Float,
    bottomReservedPx: Float,
    cutoutRects: List<RectPx> = emptyList(),
    onRequestRecordPermission: () -> Unit,
    onLaunchFallbackVoiceActivity: () -> Boolean,
    onSendText: (String) -> Unit,
    onSendEnter: () -> Unit,
    onShowToast: (String) -> Unit,
    onGestureExclusionRectChange: ((AndroidRect?) -> Unit)? = null,
) {
    val s = RcL10n.current
    val context = LocalContext.current
    val density = LocalDensity.current
    val hostView = LocalView.current

    val isRecording = controller.isRecording
    val voiceLevel = controller.voiceLevel
    val liveTranscript = controller.liveTranscript

    var collapsedToEdge by remember { mutableStateOf(false) }
    var scrollActive by remember { mutableStateOf(false) }
    var keyboardMenuPhase by remember { mutableStateOf(KeyboardOrbGesturePhase.Idle) }
    var keyboardMenuSelection by remember { mutableStateOf<KeyboardOrbOption?>(null) }
    val keyboardMenuActive = keyboardMenuPhase == KeyboardOrbGesturePhase.PendingTap ||
        keyboardMenuPhase == KeyboardOrbGesturePhase.MenuExpanded
    val keyboardMenuExpanded = keyboardMenuPhase == KeyboardOrbGesturePhase.MenuExpanded
    var lastTouchMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var wasRecording by remember { mutableStateOf(false) }
    var readyToSendUntilMs by remember { mutableLongStateOf(0L) }

    LaunchedEffect(isRecording) {
        if (isRecording) {
            wasRecording = true
        } else if (wasRecording) {
            wasRecording = false
            readyToSendUntilMs = System.currentTimeMillis() + 6_000L
        }
    }

    var isSendReady by remember { mutableStateOf(false) }
    LaunchedEffect(readyToSendUntilMs) {
        val now = System.currentTimeMillis()
        if (readyToSendUntilMs > now) {
            isSendReady = true
            delay(readyToSendUntilMs - now)
            if (System.currentTimeMillis() >= readyToSendUntilMs) {
                isSendReady = false
            }
        } else {
            isSendReady = false
        }
    }

    LaunchedEffect(edgeAutoHide, tutorialActive) {
        if (!edgeAutoHide || tutorialActive) {
            collapsedToEdge = false
        }
        lastTouchMs = System.currentTimeMillis()
    }

    LaunchedEffect(expandTrigger) {
        if (expandTrigger > 0) {
            collapsedToEdge = false
            lastTouchMs = System.currentTimeMillis()
        }
    }

    LaunchedEffect(visible, showFloatingTrigger) {
        if (!visible && controller.isRecording) {
            controller.stop(cancel = true)
        }
        if (!visible || !showFloatingTrigger) {
            keyboardMenuPhase = KeyboardOrbGesturePhase.Idle
            keyboardMenuSelection = null
        }
    }

    // Auto-tuck into the right screen edge ONLY when edgeAutoHide is enabled, no tutorial is up, and idle.
    LaunchedEffect(
        visible,
        showFloatingTrigger,
        edgeAutoHide,
        tutorialActive,
        collapsedToEdge,
        isRecording,
        scrollActive,
        keyboardMenuActive,
        lastTouchMs,
    ) {
        if (!visible || !showFloatingTrigger || !edgeAutoHide || tutorialActive || collapsedToEdge || isRecording || scrollActive || keyboardMenuActive) {
            return@LaunchedEffect
        }
        delay(VOICE_CAPSULE_AUTO_TUCK_MS)
        if (!isRecording && !scrollActive && !keyboardMenuActive && edgeAutoHide && !tutorialActive) {
            collapsedToEdge = true
        }
    }

    val latestVoiceMode by rememberUpdatedState(voiceMode)
    val latestSupported by rememberUpdatedState(hostVoiceMicSupported)
    val latestIsEn by rememberUpdatedState(s.isEn)
    val latestOnReqPerm by rememberUpdatedState(onRequestRecordPermission)
    val latestOnFallbackAct by rememberUpdatedState(onLaunchFallbackVoiceActivity)
    val latestOnSendText by rememberUpdatedState(onSendText)
    val latestOnSendEnter by rememberUpdatedState(onSendEnter)
    val latestOnShowToast by rememberUpdatedState(onShowToast)
    val latestOnTapKeyboardOrb by rememberUpdatedState(onTapKeyboardOrb)
    val latestOnCommitFloatingKeyboard by rememberUpdatedState(onCommitFloatingKeyboard)
    val latestOnCommitSystemIme by rememberUpdatedState(onCommitSystemIme)

    // Geometry: vertical [Optional Scroll Strip] + [Optional Keyboard Orb] + Voice + Enter dock
    // anchored in the right-thumb zone with 2D cutout-aware 8dp docking & unclipped shadow bleed.
    // Only compact phone landscape shrinks to 44dp orbs / 24dp bottom; unfolded Pad landscape keeps
    // comfortable 46dp orbs and 32dp bottom margin.
    val btnSizeDp = if (compactPhoneLandscape) 44.dp else 46.dp
    val screenHDpForDock = with(density) { screenH.toDp() }
    val scrollStripHeightDp = if (compactPhoneLandscape && screenHDpForDock < 480.dp) 96.dp else 128.dp
    val pairGapDp = 10.dp
    val orbCount = if (showKeyboardOrb) 3 else 2
    val orbsHeightDp = btnSizeDp * orbCount + pairGapDp * (orbCount - 1)
    val baseBottomDp = when {
        compactPhoneLandscape -> 24.dp
        landscape -> 32.dp
        else -> 36.dp
    }
    val estBaseBottomPx = maxOf(
        with(density) { baseBottomDp.toPx() },
        bottomReservedPx + with(density) { 12.dp.toPx() },
    )
    val estAvailDockHPx = (screenH - estBaseBottomPx - (topSafePx + with(density) { 8.dp.toPx() })).coerceAtLeast(0f)
    val fullDockWithScrollPx = with(density) { (scrollStripHeightDp + pairGapDp + orbsHeightDp).toPx() }
    val effectiveShowScrollStrip = showPortraitScrollStrip && estAvailDockHPx >= fullDockWithScrollPx
    val dockHeightDp = if (effectiveShowScrollStrip) {
        scrollStripHeightDp + pairGapDp + orbsHeightDp
    } else {
        orbsHeightDp
    }
    val shadowBleedDp = 24.dp

    val btnSizePx = with(density) { btnSizeDp.toPx() }
    val dockHeightPx = with(density) { dockHeightDp.toPx() }
    val shadowBleedPx = with(density) { shadowBleedDp.toPx() }
    val tabHitW = 44.dp
    val tabHitH = 72.dp
    val tabVisualW = 30.dp
    val tabVisualH = 54.dp
    val tabBleedDp = 12.dp
    val tabVisualWPx = with(density) { tabVisualW.toPx() }
    val tabVisualHPx = with(density) { tabVisualH.toPx() }

    val placement = computeSideDockPlacement(
        side = DockSide.Right,
        screenW = screenW,
        screenH = screenH,
        dockWidthPx = btnSizePx,
        dockHeightPx = dockHeightPx,
        topSafePx = topSafePx,
        bottomReservedPx = bottomReservedPx,
        landscape = landscape,
        density = density.density,
        cutoutRects = cutoutRects,
        tabVisualWidthPx = tabVisualWPx,
        tabVisualHeightPx = tabVisualHPx,
        compactPhoneLandscape = compactPhoneLandscape,
    )
    val expandedX = placement.expandedX
    val expandedY = placement.expandedY
    val tabVisualY = placement.tabVisualY
    val tabShape = RoundedCornerShape(topStart = 14.dp, bottomStart = 14.dp, topEnd = 0.dp, bottomEnd = 0.dp)
    val isRightCollapsed = collapsedToEdge && !isRecording && !keyboardMenuActive

    // Protect the right-edge dock (bottom-anchored within Android's 200dp quota so the keyboard orb,
    // mic, and Enter are 100% shielded from right-bezel Back gestures; collapsed excludes handle only).
    val latestOnExclChange by rememberUpdatedState(onGestureExclusionRectChange)
    SideEffect {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val bounds = computeEdgeExclusionRect(
                side = DockSide.Right,
                visible = visible && showFloatingTrigger,
                collapsed = isRightCollapsed,
                placement = placement,
                dockWidthPx = btnSizePx,
                dockHeightPx = dockHeightPx,
                tabVisualWidthPx = tabVisualWPx,
                tabVisualHeightPx = tabVisualHPx,
                screenW = screenW,
                screenH = screenH,
                density = density.density,
            )
            val rightRect = bounds?.let { AndroidRect(it.left, it.top, it.right, it.bottom) }
            val reporter = latestOnExclChange
            if (reporter != null) {
                reporter(rightRect)
            } else {
                val desired = if (rightRect != null) listOf(rightRect) else emptyList()
                if (hostView.systemGestureExclusionRects != desired) {
                    hostView.systemGestureExclusionRects = desired
                }
            }
        }
    }
    DisposableEffect(hostView) {
        onDispose {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val reporter = latestOnExclChange
                if (reporter != null) {
                    reporter(null)
                } else {
                    runCatching { hostView.systemGestureExclusionRects = emptyList() }
                }
            }
        }
    }

    val rightOrigin = TransformOrigin(1f, 0.5f)
    val slideOffsetPx = (btnSizePx + placement.sideMarginPx).roundToInt()
    val capEnter = fadeIn(tween(180, easing = RcMotion.EaseOut)) +
        scaleIn(animationSpec = tween(200, easing = RcMotion.EaseOut), initialScale = 0.86f, transformOrigin = rightOrigin) +
        slideInHorizontally(animationSpec = tween(200, easing = RcMotion.EaseOut)) { slideOffsetPx }
    val capExit = fadeOut(tween(140, easing = RcMotion.EaseExit)) +
        scaleOut(animationSpec = tween(140, easing = RcMotion.EaseExit), targetScale = 0.88f, transformOrigin = rightOrigin) +
        slideOutHorizontally(animationSpec = tween(140, easing = RcMotion.EaseExit)) { slideOffsetPx }

    val tabEnter = fadeIn(tween(180, delayMillis = 40, easing = RcMotion.EaseOut)) +
        slideInHorizontally(animationSpec = tween(180, easing = RcMotion.EaseOut)) { it }
    val tabExit = fadeOut(tween(110, easing = RcMotion.EaseExit)) +
        slideOutHorizontally(animationSpec = tween(110, easing = RcMotion.EaseExit)) { it }

    // 1) Tucked Right-Bezel Microphone Pill Tab (0dp flush to physical right edge, 21dp vertical / 26dp inner bleed)
    val tabOuterWPx = with(density) { (tabHitW + tabBleedDp).toPx() }
    val tabVertBleedPx = with(density) { 21.dp.toPx() }
    AnimatedVisibility(
        visible = visible && showFloatingTrigger && isRightCollapsed,
        enter = tabEnter,
        exit = tabExit,
        modifier = Modifier.offset {
            IntOffset(
                (screenW - tabOuterWPx).roundToInt(),
                (tabVisualY - tabVertBleedPx).roundToInt(),
            )
        },
    ) {
        Box(
            modifier = Modifier.padding(top = tabBleedDp, bottom = tabBleedDp, start = tabBleedDp),
        ) {
            Box(
                modifier = Modifier
                    .size(width = tabHitW, height = tabHitH)
                    .semantics { contentDescription = if (s.isEn) "Expand voice input" else "展开语音输入" }
                    .pointerInput(Unit) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            down.consume()
                            lastTouchMs = System.currentTimeMillis()
                            collapsedToEdge = false
                            VirtualGamepadHaptics.playKeyHaptic(
                                context = context,
                                role = HapticRole.SHOULDER,
                                strength = 0.45f,
                                style = HapticStyle.CRISP,
                                preview = true,
                            )
                            while (true) {
                                val ev = awaitPointerEvent()
                                ev.changes.forEach { it.consume() }
                                if (ev.changes.none { it.pressed }) break
                            }
                        }
                    },
                contentAlignment = Alignment.CenterEnd,
            ) {
                FloatingGlass(
                    cornerRadius = 14.dp,
                    shape = tabShape,
                    darkOverlay = true,
                    elevation = 8.dp,
                    modifier = Modifier.size(width = tabVisualW, height = tabVisualH),
                ) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Icon(
                            imageVector = Icons.Rounded.Mic,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }
            }
        }
    }

    // 2) Expanded Vertical Dock: [Optional Scroll Strip] + [Unified Keyboard Orb] + [🎤 Hold Voice] + [⏎ Send / Enter]
    //    Wrapped in `shadowBleedDp` transparent padding so drop shadows & voice rings NEVER clip.
    AnimatedVisibility(
        visible = visible && showFloatingTrigger && !isRightCollapsed,
        enter = capEnter,
        exit = capExit,
        modifier = Modifier.offset {
            IntOffset(
                (expandedX - shadowBleedPx).roundToInt(),
                (expandedY - shadowBleedPx).roundToInt(),
            )
        },
    ) {
        val pressScale by animateFloatAsState(
            targetValue = if (isRecording) 1.07f else 1f,
            animationSpec = spring(dampingRatio = 0.78f, stiffness = 520f),
            label = "voicePillScale",
        )
        val pulseLevel by animateFloatAsState(
            targetValue = if (isRecording) voiceLevel.coerceIn(0.06f, 1f) else 0f,
            animationSpec = tween(70),
            label = "voiceLevelPulse",
        )

        var sendPressed by remember { mutableStateOf(false) }
        val sendScale by animateFloatAsState(
            targetValue = if (sendPressed) 0.93f else 1f,
            animationSpec = tween(90, easing = RcMotion.EaseOut),
            label = "voiceSendScale",
        )

        Column(
            modifier = Modifier
                .padding(shadowBleedDp)
                .width(btnSizeDp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(pairGapDp),
        ) {
            // Optional One-Handed Scroll Strip (identical FloatingGlass material & capsule width);
            // softly fades while the keyboard dual-orb popup is open so the transient action pill
            // above the keyboard never visually overlaps the scroll strip.
            if (effectiveShowScrollStrip) {
                val scrollStripAlpha by animateFloatAsState(
                    targetValue = if (keyboardMenuExpanded) 0f else 1f,
                    animationSpec = tween(
                        durationMillis = if (keyboardMenuExpanded) 120 else 180,
                        easing = if (keyboardMenuExpanded) RcMotion.EaseExit else RcMotion.EaseOut,
                    ),
                    label = "scrollStripKbMenuAlpha",
                )
                Box(modifier = Modifier.graphicsLayer { alpha = scrollStripAlpha }) {
                    PortraitFloatingScrollStrip(
                        context = context,
                        isEn = s.isEn,
                        widthDp = btnSizeDp,
                        heightDp = scrollStripHeightDp,
                        onTouchActivity = {
                            collapsedToEdge = false
                            lastTouchMs = System.currentTimeMillis()
                        },
                        onActiveChange = { active ->
                            scrollActive = active
                            lastTouchMs = System.currentTimeMillis()
                        },
                        onEnsureCursorReady = onEnsureCursorReady,
                        onWheel = onWheel,
                        onStartScrollFling = onStartScrollFling,
                        onCancelScrollFling = onCancelScrollFling,
                    )
                }
            }

            // Unified Bottom-Right Keyboard Orb (Tap: Floating PC Keyboard / close active layer;
            // Hold >=280ms + Slide Left: System IME; stays mounted with alpha=0 while popup is open).
            if (showKeyboardOrb) {
                var kbPressed by remember { mutableStateOf(false) }
                val kbScale by animateFloatAsState(
                    targetValue = if (kbPressed && !keyboardMenuExpanded) 0.92f else 1f,
                    animationSpec = tween(90, easing = RcMotion.EaseOut),
                    label = "keyboardOrbScale",
                )
                val kbAnyActive = floatingKeyboardActive || systemImeActive
                val kbMachine = remember(density, btnSizeDp) {
                    KeyboardOrbGestureMachine(
                        KeyboardOrbGestureConfig.fromDp(
                            density = density.density,
                            btnSizeDp = btnSizeDp.value,
                        ),
                    )
                }
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(btnSizeDp)
                        .graphicsLayer {
                            scaleX = kbScale
                            scaleY = kbScale
                            alpha = if (keyboardMenuExpanded) 0f else 1f
                        }
                        .semantics { contentDescription = s.kbOrbToggleDesc }
                        .pointerInput(kbMachine) {
                            awaitEachGesture {
                                val down = awaitFirstDown(requireUnconsumed = false)
                                down.consume()
                                val pointerId = down.id
                                val downPos = down.position
                                val downMs = SystemClock.uptimeMillis()

                                kbMachine.onDown(downMs)
                                kbPressed = true
                                keyboardMenuPhase = kbMachine.phase
                                keyboardMenuSelection = kbMachine.selectedOption
                                collapsedToEdge = false
                                lastTouchMs = System.currentTimeMillis()

                                var finished = false
                                try {
                                    while (kbMachine.phase == KeyboardOrbGesturePhase.PendingTap) {
                                        val elapsed = SystemClock.uptimeMillis() - downMs
                                        val remaining = (KEYBOARD_ORB_LONG_PRESS_MS - elapsed).coerceAtLeast(0L)
                                        val pointerEvent = if (remaining > 0L) {
                                            withTimeoutOrNull(remaining) { awaitPointerEvent() }
                                        } else {
                                            null
                                        }
                                        if (pointerEvent == null) {
                                            val timeoutNowMs = resolveKeyboardOrbTimeoutMs(
                                                nowMs = SystemClock.uptimeMillis(),
                                                downMs = downMs,
                                            )
                                            val ev = kbMachine.onLongPressTimeout(timeoutNowMs)
                                            keyboardMenuPhase = kbMachine.phase
                                            keyboardMenuSelection = kbMachine.selectedOption
                                            if (ev == KeyboardOrbEvent.MenuOpened) {
                                                VirtualGamepadHaptics.playKeyHaptic(
                                                    context = context,
                                                    role = HapticRole.SHOULDER,
                                                    strength = 0.62f,
                                                    style = HapticStyle.CRISP,
                                                    preview = true,
                                                )
                                            }
                                            if (kbMachine.phase != KeyboardOrbGesturePhase.PendingTap) {
                                                break
                                            }
                                            continue
                                        }
                                        val ch = pointerEvent.changes.firstOrNull { it.id == pointerId }
                                        pointerEvent.changes.forEach { it.consume() }
                                        if (ch == null || !ch.pressed) {
                                            val upEv = kbMachine.onUp(SystemClock.uptimeMillis())
                                            finished = true
                                            when (upEv) {
                                                KeyboardOrbEvent.TapPrimary -> {
                                                    VirtualGamepadHaptics.playKeyHaptic(
                                                        context = context,
                                                        role = HapticRole.SHOULDER,
                                                        strength = 0.50f,
                                                        style = HapticStyle.CRISP,
                                                        preview = true,
                                                    )
                                                    latestOnTapKeyboardOrb()
                                                }
                                                is KeyboardOrbEvent.CommitOption -> {
                                                    when (upEv.option) {
                                                        KeyboardOrbOption.FloatingKeyboard -> latestOnCommitFloatingKeyboard()
                                                        KeyboardOrbOption.SystemIme -> latestOnCommitSystemIme()
                                                    }
                                                }
                                                else -> Unit
                                            }
                                            break
                                        }
                                        val dx = ch.position.x - downPos.x
                                        val dy = ch.position.y - downPos.y
                                        val moveEv = kbMachine.onMove(dx, dy, SystemClock.uptimeMillis())
                                        keyboardMenuPhase = kbMachine.phase
                                        keyboardMenuSelection = kbMachine.selectedOption
                                        if (moveEv == KeyboardOrbEvent.MenuOpened) {
                                            VirtualGamepadHaptics.playKeyHaptic(
                                                context = context,
                                                role = HapticRole.SHOULDER,
                                                strength = 0.62f,
                                                style = HapticStyle.CRISP,
                                                preview = true,
                                            )
                                            break
                                        }
                                    }

                                    while (!finished) {
                                        val ev = awaitPointerEvent()
                                        val ch = ev.changes.firstOrNull { it.id == pointerId }
                                        ev.changes.forEach { it.consume() }
                                        if (ch == null || !ch.pressed) {
                                            val upEv = kbMachine.onUp(SystemClock.uptimeMillis())
                                            finished = true
                                            when (upEv) {
                                                is KeyboardOrbEvent.CommitOption -> {
                                                    when (upEv.option) {
                                                        KeyboardOrbOption.FloatingKeyboard -> latestOnCommitFloatingKeyboard()
                                                        KeyboardOrbOption.SystemIme -> latestOnCommitSystemIme()
                                                    }
                                                }
                                                KeyboardOrbEvent.TapPrimary -> latestOnTapKeyboardOrb()
                                                else -> Unit
                                            }
                                            break
                                        }
                                        val dx = ch.position.x - downPos.x
                                        val dy = ch.position.y - downPos.y
                                        val moveEv = kbMachine.onMove(dx, dy, SystemClock.uptimeMillis())
                                        keyboardMenuPhase = kbMachine.phase
                                        keyboardMenuSelection = kbMachine.selectedOption
                                        if (moveEv is KeyboardOrbEvent.SelectionChanged && moveEv.option != null) {
                                            VirtualGamepadHaptics.playKeyHaptic(
                                                context = context,
                                                role = HapticRole.SHOULDER,
                                                strength = 0.38f,
                                                style = HapticStyle.CRISP,
                                                preview = true,
                                            )
                                        }
                                    }
                                } finally {
                                    if (!finished) {
                                        kbMachine.onCancel()
                                    }
                                    kbPressed = false
                                    keyboardMenuPhase = KeyboardOrbGesturePhase.Idle
                                    keyboardMenuSelection = null
                                    lastTouchMs = System.currentTimeMillis()
                                }
                            }
                        },
                ) {
                    FloatingGlassOrb(
                        size = btnSizeDp,
                        highlighted = kbPressed || kbAnyActive,
                        elevation = 12.dp,
                    ) {
                        if (systemImeActive) {
                            Text(
                                text = "Aa",
                                color = Color.White,
                                fontSize = if (compactPhoneLandscape) 15.sp else 16.sp,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1,
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Rounded.Keyboard,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(if (compactPhoneLandscape) 20.dp else 21.dp),
                            )
                        }
                    }
                }
            }

            // Hold-to-Speak Microphone (unified FloatingGlassOrb matching top capsule)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(btnSizeDp)
                    .semantics { contentDescription = if (s.isEn) "Hold to speak" else "按住说话" }
                    .voicePushToTalkPointer(
                        context = context,
                        controller = controller,
                        voiceMode = latestVoiceMode,
                        hostVoiceMicSupported = latestSupported,
                        isEn = latestIsEn,
                        onTouchActivity = {
                            collapsedToEdge = false
                            lastTouchMs = System.currentTimeMillis()
                        },
                        onRequestRecordPermission = {
                            collapsedToEdge = false
                            lastTouchMs = System.currentTimeMillis()
                            latestOnReqPerm()
                        },
                        onLaunchFallbackVoiceActivity = { latestOnFallbackAct() },
                        onSendText = { latestOnSendText(it) },
                        onShowToast = { latestOnShowToast(it) },
                    )
                    .graphicsLayer {
                        scaleX = pressScale
                        scaleY = pressScale
                    },
            ) {
                if (isRecording) {
                    val haloScale = 1.12f + pulseLevel * 0.22f
                    Box(
                        modifier = Modifier
                            .size(btnSizeDp)
                            .graphicsLayer {
                                scaleX = haloScale
                                scaleY = haloScale
                            }
                            .clip(CircleShape)
                            .background(RcInk.accent.copy(alpha = 0.16f + pulseLevel * 0.14f))
                            .border(
                                width = 1.dp,
                                color = RcInk.accent.copy(alpha = 0.48f + pulseLevel * 0.28f),
                                shape = CircleShape,
                            ),
                    )
                }

                FloatingGlassOrb(
                    size = btnSizeDp,
                    activeLight = isRecording,
                    elevation = if (isRecording) 14.dp else 12.dp,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Mic,
                        contentDescription = null,
                        tint = if (isRecording) RcInk.onAccent else Color.White,
                        modifier = Modifier.size(if (compactPhoneLandscape) 20.dp else 21.dp),
                    )
                }
            }

            // Bottom Button: Dedicated Send / Enter (`Scan.ENTER`, unified FloatingGlassOrb)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(btnSizeDp)
                    .graphicsLayer {
                        scaleX = sendScale
                        scaleY = sendScale
                    }
                    .semantics { contentDescription = if (s.isEn) "Send / Enter" else "发送回车" }
                    .pointerInput(Unit) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            down.consume()
                            sendPressed = true
                            collapsedToEdge = false
                            lastTouchMs = System.currentTimeMillis()
                            VirtualGamepadHaptics.playKeyHaptic(
                                context = context,
                                role = HapticRole.SHOULDER,
                                strength = 0.6f,
                                style = HapticStyle.CRISP,
                                preview = true,
                            )
                            val up = try {
                                waitForUpOrCancellation()
                            } finally {
                                sendPressed = false
                            }
                            lastTouchMs = System.currentTimeMillis()
                            if (up != null) {
                                readyToSendUntilMs = 0L
                                latestOnSendEnter()
                            }
                        }
                    },
            ) {
                FloatingGlassOrb(
                    size = btnSizeDp,
                    highlighted = sendPressed || isSendReady,
                    elevation = 12.dp,
                ) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Rounded.KeyboardReturn,
                        contentDescription = null,
                        tint = if (isSendReady) Color.White else Color(0xE8EBEBF5),
                        modifier = Modifier.size(if (compactPhoneLandscape) 18.dp else 19.dp),
                    )
                }
            }
        }
    }

    // 2b) Sibling High-Z Keyboard Action Popup (pure visual overlay, zero touch interception,
    //     zero layout jitter on the fixed-width Column above)
    if (showKeyboardOrb) {
        val kbOrbTopY = expandedY + if (effectiveShowScrollStrip) {
            with(density) { (scrollStripHeightDp + pairGapDp).toPx() }
        } else {
            0f
        }
        val popupGeo = computeKeyboardPopupGeometry(
            orbLeftX = expandedX,
            orbTopY = kbOrbTopY,
            btnSizePx = btnSizePx,
            screenW = screenW,
            screenH = screenH,
            topSafePx = topSafePx,
            density = density.density,
        )
        KeyboardOrbActionPopup(
            visible = visible && showFloatingTrigger && keyboardMenuExpanded,
            selection = keyboardMenuSelection,
            btnSizeDp = btnSizeDp,
            compactPhoneLandscape = compactPhoneLandscape,
            popupGeo = popupGeo,
            screenW = screenW,
            screenH = screenH,
            topSafePx = topSafePx,
            shadowBleedDp = shadowBleedDp,
        )
    }

    // 3) Live Listening & Partial Transcript Pill (top-centered to clear left cutout & top-left StatsHudBadge)
    val hudTopPx = (topSafePx + with(density) { 54.dp.toPx() }).roundToInt()
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .offset { IntOffset(0, hudTopPx) }
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.TopCenter,
    ) {
        AnimatedVisibility(
            visible = isRecording,
            enter = fadeIn(tween(140)) + slideInVertically(tween(160)) { -it / 3 },
            exit = fadeOut(tween(120)) + slideOutVertically(tween(140)) { -it / 3 },
        ) {
            val hintText = when {
                liveTranscript.isNotBlank() -> liveTranscript
                else -> if (s.isEn) "Listening…" else "聆听中…"
            }
            FloatingGlass(
                cornerRadius = 999.dp,
                darkOverlay = true,
                highlighted = true,
                elevation = 12.dp,
                modifier = Modifier.widthIn(max = 320.dp),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 13.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(RcInk.accent),
                    )
                    Text(
                        text = hintText,
                        color = Color.White,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

/**
 * Clamps the `withTimeoutOrNull` long-press wakeup timestamp to at least
 * `downMs + KEYBOARD_ORB_LONG_PRESS_MS` so 1ms scheduler/clock rounding never stalls `PendingTap`.
 */
internal fun resolveKeyboardOrbTimeoutMs(
    nowMs: Long,
    downMs: Long,
    longPressMs: Long = KEYBOARD_ORB_LONG_PRESS_MS,
): Long = maxOf(nowMs, downMs + longPressMs)

internal const val KEYBOARD_ORB_LABEL_GAP_DP = 8f
internal const val KEYBOARD_ORB_LABEL_EST_HEIGHT_DP = 28f
internal const val KEYBOARD_ORB_LABEL_SLOT_HEIGHT_DP = 56f

internal data class KeyboardOrbLabelPlacement(
    val placeBelow: Boolean,
    val slotTopYPx: Float,
    val labelTopYPx: Float,
    val labelBottomYPx: Float,
)

/**
 * Computes the vertical placement of the transient keyboard action micro-pill:
 * - Default: `8dp` above [popupGeo] (`Alignment.BottomEnd` inside a `56dp` slot).
 * - Automatic flip: when `popupTopY - labelGapPx - labelEstHPx < topSafePx` (e.g. short phone landscape
 *   with floating PC keyboard or System IME open pushing the right orbs near the top edge), flips cleanly
 *   below the dual-orb capsule (`popupTopY + popupHeightPx + labelGapPx`, `Alignment.TopEnd`) and clamps
 *   inside the screen bottom so the micro-pill is 100% unclipped.
 */
internal fun computeKeyboardOrbLabelPlacement(
    popupGeo: KeyboardPopupGeometry,
    screenH: Float,
    topSafePx: Float,
    density: Float,
    labelGapDp: Float = KEYBOARD_ORB_LABEL_GAP_DP,
    labelEstHeightDp: Float = KEYBOARD_ORB_LABEL_EST_HEIGHT_DP,
    labelSlotHeightDp: Float = KEYBOARD_ORB_LABEL_SLOT_HEIGHT_DP,
): KeyboardOrbLabelPlacement {
    val d = density.coerceAtLeast(0.5f)
    val safeH = screenH.coerceAtLeast(1f)
    val gapPx = labelGapDp * d
    val estHPx = labelEstHeightDp * d
    val slotHPx = maxOf(labelSlotHeightDp * d, estHPx)
    val bottomGuardPx = 4f * d

    val aboveLabelTopY = popupGeo.popupTopY - gapPx - estHPx
    val placeBelow = aboveLabelTopY < topSafePx

    return if (!placeBelow) {
        val labelBottomY = popupGeo.popupTopY - gapPx
        val slotTopY = labelBottomY - slotHPx
        KeyboardOrbLabelPlacement(
            placeBelow = false,
            slotTopYPx = slotTopY,
            labelTopYPx = labelBottomY - estHPx,
            labelBottomYPx = labelBottomY,
        )
    } else {
        val rawTopY = popupGeo.popupTopY + popupGeo.popupHeightPx + gapPx
        val maxTopY = (safeH - estHPx - bottomGuardPx).coerceAtLeast(topSafePx)
        val clampedTopY = rawTopY.coerceIn(topSafePx, maxTopY)
        KeyboardOrbLabelPlacement(
            placeBelow = true,
            slotTopYPx = clampedTopY,
            labelTopYPx = clampedTopY,
            labelBottomYPx = clampedTopY + estHPx,
        )
    }
}

/**
 * Pure visual dual-orb Liquid Glass popup anchored pixel-for-pixel over the bottom-right keyboard orb
 * while long-pressing (`>= 280ms`):
 * - Right slot (in place): Floating PC Keyboard (`Icons.Rounded.Keyboard`, default pre-selected)
 * - Left slot (`-btnSize - 10dp`): Phone System IME (`"Aa"`)
 * - Transient status micro-pill `8dp` above the dual-orb capsule (automatically flips below when near
 *   the top safe area, e.g. compact landscape with keyboard/IME open) confirms the hovered choice even
 *   under the user's thumb (zero text at rest).
 */
@Composable
private fun KeyboardOrbActionPopup(
    visible: Boolean,
    selection: KeyboardOrbOption?,
    btnSizeDp: Dp,
    compactPhoneLandscape: Boolean,
    popupGeo: KeyboardPopupGeometry,
    screenW: Float,
    screenH: Float,
    topSafePx: Float,
    shadowBleedDp: Dp,
) {
    val s = RcL10n.current
    val density = LocalDensity.current
    val shadowBleedPx = with(density) { shadowBleedDp.toPx() }
    val popupOrigin = TransformOrigin(1f, 0.5f)
    val popupEnter = fadeIn(tween(180, easing = RcMotion.EaseOut)) +
        scaleIn(tween(180, easing = RcMotion.EaseOut), initialScale = 0.95f, transformOrigin = popupOrigin)
    val popupExit = fadeOut(tween(120, easing = RcMotion.EaseExit)) +
        scaleOut(tween(120, easing = RcMotion.EaseExit), targetScale = 0.95f, transformOrigin = popupOrigin)

    var lastLabel by remember { mutableStateOf(s.kbOrbFloatingLabel) }
    var lastCancelled by remember { mutableStateOf(false) }
    if (visible) {
        lastCancelled = selection == null
        lastLabel = when (selection) {
            KeyboardOrbOption.FloatingKeyboard -> s.kbOrbFloatingLabel
            KeyboardOrbOption.SystemIme -> s.kbOrbSystemImeLabel
            null -> s.kbOrbCancelLabel
        }
    }

    // Transient status micro-pill 8dp above (or auto-flipped below when near top safe area);
    // tracks smoothly toward the left [Aa] slot when SystemIme is hovered so focus stays aligned.
    val labelSlotH = KEYBOARD_ORB_LABEL_SLOT_HEIGHT_DP.dp
    val labelPlacement = computeKeyboardOrbLabelPlacement(
        popupGeo = popupGeo,
        screenH = screenH,
        topSafePx = topSafePx,
        density = density.density,
    )
    val baseLabelEndPx = (screenW - popupGeo.popupRightX).coerceAtLeast(with(density) { 6.dp.toPx() })
    val slotShiftPx by animateFloatAsState(
        targetValue = if (selection == KeyboardOrbOption.SystemIme) {
            with(density) { (btnSizeDp + KEYBOARD_ORB_SLOT_GAP_DP.dp).toPx() * 0.5f }
        } else {
            0f
        },
        animationSpec = tween(140, easing = RcMotion.EaseOut),
        label = "kbPopupLabelShiftX",
    )
    val labelEndPadDp = with(density) {
        (baseLabelEndPx + slotShiftPx).coerceAtMost((screenW - 96.dp.toPx()).coerceAtLeast(baseLabelEndPx)).toDp()
    }
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .offset {
                IntOffset(
                    0,
                    labelPlacement.slotTopYPx.roundToInt(),
                )
            }
            .height(labelSlotH)
            .padding(start = 12.dp, end = labelEndPadDp),
        contentAlignment = if (labelPlacement.placeBelow) Alignment.TopEnd else Alignment.BottomEnd,
    ) {
        AnimatedVisibility(
            visible = visible,
            enter = popupEnter,
            exit = popupExit,
        ) {
            FloatingGlass(
                cornerRadius = 999.dp,
                darkOverlay = true,
                highlighted = false,
                elevation = 10.dp,
            ) {
                Text(
                    text = lastLabel,
                    color = if (lastCancelled) Color(0xB8EBEBF5) else Color.White,
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    softWrap = false,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                )
            }
        }
    }

    // Dual-orb concentric Liquid Glass pill (`4dp` padding -> `R_outer - 4dp = R_inner`)
    AnimatedVisibility(
        visible = visible,
        enter = popupEnter,
        exit = popupExit,
        modifier = Modifier.offset {
            IntOffset(
                (popupGeo.popupLeftX - shadowBleedPx).roundToInt(),
                (popupGeo.popupTopY - shadowBleedPx).roundToInt(),
            )
        },
    ) {
        val sysSelected = selection == KeyboardOrbOption.SystemIme
        val floatSelected = selection == KeyboardOrbOption.FloatingKeyboard

        val sysBg by animateColorAsState(
            targetValue = if (sysSelected) RcInk.accent else Color(0x18FFFFFF),
            animationSpec = tween(120, easing = RcMotion.EaseOut),
            label = "kbPopupSysBg",
        )
        val sysFg by animateColorAsState(
            targetValue = if (sysSelected) RcInk.onAccent else Color.White,
            animationSpec = tween(120, easing = RcMotion.EaseOut),
            label = "kbPopupSysFg",
        )
        val sysScale by animateFloatAsState(
            targetValue = if (sysSelected) 1.04f else 1f,
            animationSpec = tween(120, easing = RcMotion.EaseOut),
            label = "kbPopupSysScale",
        )

        val floatBg by animateColorAsState(
            targetValue = if (floatSelected) RcInk.accent else Color(0x18FFFFFF),
            animationSpec = tween(120, easing = RcMotion.EaseOut),
            label = "kbPopupFloatBg",
        )
        val floatFg by animateColorAsState(
            targetValue = if (floatSelected) RcInk.onAccent else Color.White,
            animationSpec = tween(120, easing = RcMotion.EaseOut),
            label = "kbPopupFloatFg",
        )
        val floatScale by animateFloatAsState(
            targetValue = if (floatSelected) 1.04f else 1f,
            animationSpec = tween(120, easing = RcMotion.EaseOut),
            label = "kbPopupFloatScale",
        )

        Box(modifier = Modifier.padding(shadowBleedDp)) {
            FloatingGlass(
                cornerRadius = 999.dp,
                darkOverlay = true,
                highlighted = true,
                elevation = 14.dp,
            ) {
                Row(
                    modifier = Modifier.padding(KEYBOARD_ORB_CONTAINER_PAD_DP.dp),
                    horizontalArrangement = Arrangement.spacedBy(KEYBOARD_ORB_SLOT_GAP_DP.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .size(btnSizeDp)
                            .graphicsLayer {
                                scaleX = sysScale
                                scaleY = sysScale
                            }
                            .clip(CircleShape)
                            .background(sysBg),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = "Aa",
                            color = sysFg,
                            fontSize = if (compactPhoneLandscape) 15.sp else 16.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                        )
                    }
                    Box(
                        modifier = Modifier
                            .size(btnSizeDp)
                            .graphicsLayer {
                                scaleX = floatScale
                                scaleY = floatScale
                            }
                            .clip(CircleShape)
                            .background(floatBg),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Keyboard,
                            contentDescription = null,
                            tint = floatFg,
                            modifier = Modifier.size(if (compactPhoneLandscape) 20.dp else 21.dp),
                        )
                    }
                }
            }
        }
    }
}

/**
 * Elongated Liquid Glass one-handed vertical scroll strip mounted above the 3 right-bottom orbs in
 * Portrait Fullscreen mode:
 * - Shares the exact `FloatingGlass` smoky slate-glass material, `165°` diagonal specular rim, top `22%` sheen,
 *   `12.dp` drop shadow, and `46.dp` capsule width (`R = 23.dp` end-cap curvature) of the 3 `FloatingGlassOrb`s below.
 * - Uses [TrackpadVerticalWheelMachine] (`+dy` 2-finger-matched natural scrolling, tactile detents, and momentum fling)
 *   with wall-clock `withFrameNanos` active illumination so transitions stay smooth even when system animations are disabled.
 */
@Composable
private fun PortraitFloatingScrollStrip(
    context: Context,
    isEn: Boolean,
    widthDp: Dp,
    heightDp: Dp,
    onTouchActivity: () -> Unit,
    onActiveChange: (Boolean) -> Unit,
    onEnsureCursorReady: () -> Unit,
    onWheel: (delta: Int, horizontal: Boolean) -> Unit,
    onStartScrollFling: (vxUnitsPerSec: Float, vyUnitsPerSec: Float) -> Unit,
    onCancelScrollFling: () -> Unit,
) {
    val density = LocalDensity.current
    val pillShape = RoundedCornerShape(999.dp)
    val currentOnTouch by rememberUpdatedState(onTouchActivity)
    val currentOnActive by rememberUpdatedState(onActiveChange)
    val currentOnEnsureCursor by rememberUpdatedState(onEnsureCursorReady)
    val currentOnWheel by rememberUpdatedState(onWheel)
    val currentOnStartFling by rememberUpdatedState(onStartScrollFling)
    val currentOnCancelFling by rememberUpdatedState(onCancelScrollFling)

    val wheelMachine = remember { TrackpadVerticalWheelMachine() }
    var isActive by remember { mutableStateOf(false) }
    var wheelPhasePx by remember { mutableFloatStateOf(0f) }
    var wheelTouchNormY by remember { mutableFloatStateOf(0.5f) }
    var activeFrac by remember { mutableFloatStateOf(0f) }

    LaunchedEffect(isActive) {
        val startFrac = activeFrac
        val targetFrac = if (isActive) 1f else 0f
        if (startFrac == targetFrac) return@LaunchedEffect
        val durMs = if (isActive) 140f else 180f
        val t0 = SystemClock.uptimeMillis()
        while (true) {
            var done = false
            withFrameNanos {
                val u = ((SystemClock.uptimeMillis() - t0).coerceAtLeast(0L).toFloat() / durMs).coerceIn(0f, 1f)
                // Smooth cubic ease-out on engage, ease-in-out settle on release
                val eased = if (isActive) 1f - (1f - u) * (1f - u) * (1f - u) else u * u * (3f - 2f * u)
                activeFrac = startFrac + (targetFrac - startFrac) * eased
                if (u >= 1f) {
                    activeFrac = targetFrac
                    done = true
                }
            }
            if (done) break
        }
    }

    FloatingGlass(
        cornerRadius = 999.dp,
        shape = pillShape,
        darkOverlay = true,
        highlighted = isActive,
        elevation = if (isActive) 14.dp else 12.dp,
        modifier = Modifier
            .size(width = widthDp, height = heightDp)
            .semantics {
                contentDescription = if (isEn) "One-handed Scroll Strip" else "单手滚轮条"
            }
            .pointerInput(Unit) {
                val densityScale = density.density
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    down.consume()
                    currentOnCancelFling()
                    currentOnEnsureCursor()
                    currentOnTouch()
                    currentOnActive(true)

                    val stripH = size.height.toFloat().coerceAtLeast(1f)
                    wheelMachine.onWheelDirectDown(down.position.y, stripH)
                    isActive = true
                    wheelTouchNormY = wheelMachine.touchNormY
                    VirtualGamepadHaptics.playKeyHaptic(
                        context = context,
                        role = HapticRole.SHOULDER,
                        strength = 0.52f,
                        style = HapticStyle.CRISP,
                        preview = true,
                    )

                    var prevTimeMs = SystemClock.uptimeMillis()
                    var lastMoveMs = prevTimeMs
                    var lastTickHapticMs = prevTimeMs
                    val pointerId = down.id

                    try {
                        while (true) {
                            val ev = awaitPointerEvent()
                            val change = ev.changes.firstOrNull { it.id == pointerId }
                                ?: ev.changes.firstOrNull { it.pressed }
                            if (change == null || !change.pressed) {
                                ev.changes.forEach { it.consume() }
                                break
                            }

                            // Compute raw delta BEFORE consuming (`positionChange()` zeroes out once consumed).
                            val dy = change.position.y - change.previousPosition.y
                            val curY = change.position.y
                            ev.changes.forEach { it.consume() }

                            val nowMs = SystemClock.uptimeMillis()
                            currentOnTouch()
                            if (dy != 0f) {
                                val dt = (nowMs - prevTimeMs).coerceAtLeast(1L)
                                lastMoveMs = nowMs
                                wheelMachine.onWheelDrag(
                                    dyPx = dy,
                                    currentYPx = curY,
                                    stripHeightPx = stripH,
                                    dtMs = dt,
                                    densityScale = densityScale,
                                    sendWheel = { step -> currentOnWheel(step, false) },
                                    onDetentTick = {
                                        if (nowMs - lastTickHapticMs >= 26L) {
                                            lastTickHapticMs = nowMs
                                            VirtualGamepadHaptics.playKeyHaptic(
                                                context = context,
                                                role = HapticRole.SHOULDER,
                                                strength = 0.26f,
                                                style = HapticStyle.CRISP,
                                                preview = true,
                                            )
                                        }
                                    },
                                )
                                wheelPhasePx = wheelMachine.scrollPhasePx
                                wheelTouchNormY = wheelMachine.touchNormY
                            } else {
                                wheelMachine.onWheelDrag(
                                    dyPx = 0f,
                                    currentYPx = curY,
                                    stripHeightPx = stripH,
                                    dtMs = 16L,
                                    densityScale = densityScale,
                                    sendWheel = {},
                                )
                                wheelTouchNormY = wheelMachine.touchNormY
                            }
                            prevTimeMs = nowMs
                        }
                    } finally {
                        val idleMs = (SystemClock.uptimeMillis() - lastMoveMs).coerceAtLeast(0L)
                        wheelMachine.onAllPointersUp(idleMs = idleMs) { vy ->
                            currentOnStartFling(0f, vy)
                        }
                        isActive = false
                        currentOnActive(false)
                    }
                }
            },
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val w = size.width
            val h = size.height
            val cx = w * 0.5f
            val tickSpacingPx = 8.dp.toPx().coerceAtLeast(5f)
            val endCapPad = 17.dp.toPx().coerceAtMost(h * 0.35f)
            val minorHalfW = (6.2.dp + 1.2.dp * activeFrac).toPx()
            val majorHalfW = (8.8.dp + 1.4.dp * activeFrac).toPx()
            val minorStroke = (1.15.dp + 0.2.dp * activeFrac).toPx()
            val majorStroke = (1.4.dp + 0.25.dp * activeFrac).toPx()
            val baseAlpha = 0.34f + 0.32f * activeFrac

            // Coherently indexed rolling ridges so major & minor ticks travel seamlessly with thumb motion
            var k = floor(((endCapPad - wheelPhasePx) / tickSpacingPx).toDouble()).toInt() - 1
            while (true) {
                val y = wheelPhasePx + k * tickSpacingPx
                if (y > h - endCapPad) break
                if (y >= endCapPad) {
                    val isMajor = ((k % 3) + 3) % 3 == 0
                    val halfW = if (isMajor) majorHalfW else minorHalfW
                    val strokeW = if (isMajor) majorStroke else minorStroke
                    val majorBoost = if (isMajor) 1.22f else 0.90f
                    val edgeDist = minOf(y - endCapPad, (h - endCapPad) - y)
                    val fade = (edgeDist / (tickSpacingPx * 1.45f)).coerceIn(0.24f, 1f)
                    drawLine(
                        color = Color.White.copy(alpha = (baseAlpha * majorBoost * fade).coerceIn(0f, 0.88f)),
                        start = Offset(cx - halfW, y),
                        end = Offset(cx + halfW, y),
                        strokeWidth = strokeW,
                        cap = StrokeCap.Round,
                    )
                }
                k++
            }

            // Subtle frosted thumb indicator along the right inner glass rail while touched
            if (activeFrac > 0.01f) {
                val thumbW = 3.2.dp.toPx()
                val thumbH = 20.dp.toPx().coerceAtMost((h - endCapPad * 2f).coerceAtLeast(8f))
                val thumbR = thumbW * 0.5f
                val minCenterY = endCapPad + thumbH * 0.5f
                val maxCenterY = (h - endCapPad - thumbH * 0.5f).coerceAtLeast(minCenterY)
                val thumbCenterY = minCenterY + (maxCenterY - minCenterY) * wheelTouchNormY
                val railCenterX = (w - 7.5.dp.toPx()).coerceAtLeast(cx + majorHalfW + 3.dp.toPx())
                drawRoundRect(
                    color = Color.White.copy(alpha = (0.88f * activeFrac).coerceIn(0f, 1f)),
                    topLeft = Offset(railCenterX - thumbW * 0.5f, thumbCenterY - thumbH * 0.5f),
                    size = Size(thumbW, thumbH),
                    cornerRadius = CornerRadius(thumbR, thumbR),
                )
            }
        }
    }
}

/**
 * Symmetric left-edge mirror of [VoiceInputCapsuleOverlay] for Fullscreen (portrait & landscape):
 * houses [PalmRestLeftOrbGroup] (`复制 / 粘贴 / 删除 / 展开所有窗口 / 退出远控`) with identical
 * `edgeAutoHide` tuck-to-bezel behavior, unclipped shadow bleed, and Android gesture exclusion reporting.
 */
@Composable
internal fun LeftQuickActionsOverlay(
    visible: Boolean,
    edgeAutoHide: Boolean,
    tutorialActive: Boolean,
    landscape: Boolean,
    compactPhoneLandscape: Boolean = landscape,
    screenW: Float,
    screenH: Float,
    topSafePx: Float,
    bottomReservedPx: Float,
    extraBottomOffsetDp: Dp = 0.dp,
    cutoutRects: List<RectPx> = emptyList(),
    onCopy: () -> Unit,
    onPaste: () -> Unit,
    onBackspace: () -> Unit,
    onShowAllWindows: () -> Unit,
    onRequestExitRemote: () -> Unit,
    onGestureExclusionRectChange: (AndroidRect?) -> Unit = {},
) {
    val s = RcL10n.current
    val context = LocalContext.current
    val density = LocalDensity.current

    var collapsedToEdge by remember { mutableStateOf(false) }
    var backspaceHolding by remember { mutableStateOf(false) }
    var lastTouchMs by remember { mutableLongStateOf(System.currentTimeMillis()) }

    LaunchedEffect(edgeAutoHide, tutorialActive) {
        if (!edgeAutoHide || tutorialActive) {
            collapsedToEdge = false
        }
        lastTouchMs = System.currentTimeMillis()
    }

    LaunchedEffect(visible, edgeAutoHide, tutorialActive, collapsedToEdge, backspaceHolding, lastTouchMs) {
        if (!visible || !edgeAutoHide || tutorialActive || collapsedToEdge || backspaceHolding) return@LaunchedEffect
        delay(VOICE_CAPSULE_AUTO_TUCK_MS)
        if (!backspaceHolding && edgeAutoHide && !tutorialActive) {
            collapsedToEdge = true
        }
    }

    val shadowBleedDp = 24.dp
    val baseBottomDp = when {
        compactPhoneLandscape -> 24.dp
        landscape -> 32.dp
        else -> 36.dp
    }
    val extraBottomOffsetPx = with(density) { extraBottomOffsetDp.toPx() }
    val shadowBleedPx = with(density) { shadowBleedDp.toPx() }
    val clearancePx = with(density) { 12.dp.toPx() }
    val baseBottomPx = maxOf(
        with(density) { baseBottomDp.toPx() } + extraBottomOffsetPx,
        bottomReservedPx + clearancePx,
    )
    val minTopY = topSafePx + with(density) { 8.dp.toPx() }
    val availHPx = (screenH - baseBottomPx - minTopY).coerceAtLeast(with(density) { 116.dp.toPx() })
    val layout = computeLeftQuickOrbLayout(
        availWidthDp = 112f,
        availHeightDp = with(density) { availHPx.toDp().value },
        preferredOrbSizeDp = if (compactPhoneLandscape) 44f else 46f,
        preferredGapDp = 10f,
    )
    val dockWidthPx = with(density) { layout.totalWidthDp.dp.toPx() }
    val dockHeightPx = with(density) { layout.totalHeightDp.dp.toPx() }

    val tabHitW = 44.dp
    val tabHitH = 72.dp
    val tabVisualW = 30.dp
    val tabVisualH = 54.dp
    val tabBleedDp = 12.dp
    val tabVisualWPx = with(density) { tabVisualW.toPx() }
    val tabVisualHPx = with(density) { tabVisualH.toPx() }

    val placement = computeSideDockPlacement(
        side = DockSide.Left,
        screenW = screenW,
        screenH = screenH,
        dockWidthPx = dockWidthPx,
        dockHeightPx = dockHeightPx,
        topSafePx = topSafePx,
        bottomReservedPx = bottomReservedPx,
        extraBottomOffsetPx = extraBottomOffsetPx,
        landscape = landscape,
        density = density.density,
        cutoutRects = cutoutRects,
        tabVisualWidthPx = tabVisualWPx,
        tabVisualHeightPx = tabVisualHPx,
        compactPhoneLandscape = compactPhoneLandscape,
    )
    val expandedX = placement.expandedX
    val expandedY = placement.expandedY
    val tabVisualY = placement.tabVisualY
    val tabShape = RoundedCornerShape(topStart = 0.dp, bottomStart = 0.dp, topEnd = 14.dp, bottomEnd = 14.dp)
    val isLeftCollapsed = collapsedToEdge && !backspaceHolding

    val latestOnExclChange by rememberUpdatedState(onGestureExclusionRectChange)
    SideEffect {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val bounds = computeEdgeExclusionRect(
                side = DockSide.Left,
                visible = visible,
                collapsed = isLeftCollapsed,
                placement = placement,
                dockWidthPx = dockWidthPx,
                dockHeightPx = dockHeightPx,
                tabVisualWidthPx = tabVisualWPx,
                tabVisualHeightPx = tabVisualHPx,
                screenW = screenW,
                screenH = screenH,
                density = density.density,
            )
            val leftRect = bounds?.let { AndroidRect(it.left, it.top, it.right, it.bottom) }
            latestOnExclChange(leftRect)
        }
    }
    DisposableEffect(Unit) {
        onDispose {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                latestOnExclChange(null)
            }
        }
    }

    val leftOrigin = TransformOrigin(0f, 0.5f)
    val leftSlideOffsetPx = -(dockWidthPx + placement.sideMarginPx).roundToInt()
    val capEnter = fadeIn(tween(180, easing = RcMotion.EaseOut)) +
        scaleIn(animationSpec = tween(200, easing = RcMotion.EaseOut), initialScale = 0.86f, transformOrigin = leftOrigin) +
        slideInHorizontally(animationSpec = tween(200, easing = RcMotion.EaseOut)) { leftSlideOffsetPx }
    val capExit = fadeOut(tween(140, easing = RcMotion.EaseExit)) +
        scaleOut(animationSpec = tween(140, easing = RcMotion.EaseExit), targetScale = 0.88f, transformOrigin = leftOrigin) +
        slideOutHorizontally(animationSpec = tween(140, easing = RcMotion.EaseExit)) { leftSlideOffsetPx }

    val tabEnter = fadeIn(tween(180, delayMillis = 40, easing = RcMotion.EaseOut)) +
        slideInHorizontally(animationSpec = tween(180, easing = RcMotion.EaseOut)) { -it }
    val tabExit = fadeOut(tween(110, easing = RcMotion.EaseExit)) +
        slideOutHorizontally(animationSpec = tween(110, easing = RcMotion.EaseExit)) { -it }

    // 1) Tucked Left-Bezel Handle Pill (0dp flush to physical left edge, 21dp vertical / 26dp inner bleed)
    val tabVertBleedPx = with(density) { 21.dp.toPx() }
    AnimatedVisibility(
        visible = visible && isLeftCollapsed,
        enter = tabEnter,
        exit = tabExit,
        modifier = Modifier.offset { IntOffset(0, (tabVisualY - tabVertBleedPx).roundToInt()) },
    ) {
        Box(
            modifier = Modifier.padding(top = tabBleedDp, bottom = tabBleedDp, end = tabBleedDp),
        ) {
            Box(
                modifier = Modifier
                    .size(width = tabHitW, height = tabHitH)
                    .semantics { contentDescription = if (s.isEn) "Expand quick actions" else "展开快捷操作" }
                    .pointerInput(Unit) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            down.consume()
                            lastTouchMs = System.currentTimeMillis()
                            collapsedToEdge = false
                            VirtualGamepadHaptics.playKeyHaptic(
                                context = context,
                                role = HapticRole.SHOULDER,
                                strength = 0.45f,
                                style = HapticStyle.CRISP,
                                preview = true,
                            )
                            while (true) {
                                val ev = awaitPointerEvent()
                                ev.changes.forEach { it.consume() }
                                if (ev.changes.none { it.pressed }) break
                            }
                        }
                    },
                contentAlignment = Alignment.CenterStart,
            ) {
                FloatingGlass(
                    cornerRadius = 14.dp,
                    shape = tabShape,
                    darkOverlay = true,
                    elevation = 8.dp,
                    modifier = Modifier.size(width = tabVisualW, height = tabVisualH),
                ) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        MissionControlWindowsIcon(
                            tint = Color.White,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }
            }
        }
    }

    // 2) Expanded Left Quick Actions Dock (unclipped shadow bleed container)
    AnimatedVisibility(
        visible = visible && !isLeftCollapsed,
        enter = capEnter,
        exit = capExit,
        modifier = Modifier.offset {
            IntOffset(
                (expandedX - shadowBleedPx).roundToInt(),
                (expandedY - shadowBleedPx).roundToInt(),
            )
        },
    ) {
        Box(modifier = Modifier.padding(shadowBleedDp)) {
            PalmRestLeftOrbGroup(
                context = context,
                isEn = s.isEn,
                layout = layout,
                elevation = 12.dp,
                onCopy = onCopy,
                onPaste = onPaste,
                onBackspace = onBackspace,
                onShowAllWindows = onShowAllWindows,
                onRequestExitRemote = onRequestExitRemote,
                onTouchActivity = {
                    collapsedToEdge = false
                    lastTouchMs = System.currentTimeMillis()
                },
                onBackspaceHoldingChange = { holding ->
                    backspaceHolding = holding
                    lastTouchMs = System.currentTimeMillis()
                },
            )
        }
    }
}
