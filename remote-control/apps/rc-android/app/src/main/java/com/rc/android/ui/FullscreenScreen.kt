package com.rc.android.ui

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Rect as AndroidRect
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.speech.RecognizerIntent
import android.view.PointerIcon as AndroidPointerIcon
import android.view.Surface
import android.view.ViewTreeObserver
import android.view.inputmethod.InputMethodManager
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.displayCutoutPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.pointerInteropFilter
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.app.ActivityCompat
import com.rc.android.audio.VoiceInputMode
import com.rc.android.audio.VoiceInputStore
import com.rc.android.audio.VoicePushToTalkController
import com.rc.android.input.ExternalMouseState
import com.rc.android.input.GameMouseCapture
import com.rc.android.input.GameMouseCursor
import com.rc.android.input.HapticRole
import com.rc.android.input.HapticStyle
import com.rc.android.input.VirtualGamepadHaptics
import com.rc.android.input.VirtualGamepadLayoutConfig
import com.rc.android.input.VirtualGamepadLayoutStore
import com.rc.android.input.gameMouseCursor
import com.rc.android.model.GDRIVER_FAILED
import com.rc.android.model.GDRIVER_INSTALLED
import com.rc.android.model.GDRIVER_INSTALLING
import com.rc.android.model.GDRIVER_UNKNOWN
import com.rc.android.model.HINT_MAC_PERMISSION
import com.rc.android.model.HINT_NO_DISPLAY
import com.rc.android.model.HINT_RDP
import com.rc.android.model.HostCursor
import com.rc.android.model.isBlockingHint
import com.rc.android.model.LiveStats
import com.rc.android.model.QualityPrefs
import com.rc.android.model.RcUiState
import com.rc.android.model.SessionPhase
import com.rc.android.model.TouchMode
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.hypot
import kotlin.math.roundToInt

private typealias ModState = KeyBarModState

@OptIn(ExperimentalLayoutApi::class, ExperimentalComposeUiApi::class)
@Composable
fun FullscreenScreen(
    state: RcUiState,
    liveStats: State<LiveStats>,
    hostCursor: State<HostCursor>,
    menuExpanded: Boolean,
    onMenuExpandedChange: (Boolean) -> Unit,
    onReturnToHub: () -> Unit,
    onDisconnect: () -> Unit,
    orientationLocked: Boolean = false,
    onToggleOrientation: () -> Unit,
    onSetTouchMode: (TouchMode) -> Unit,
    onNativeMultiTouchChange: (Boolean) -> Unit,
    onTouchFrame: (IntArray) -> Unit,
    onUpdateQuality: ((QualityPrefs) -> QualityPrefs) -> Unit,
    onToggleAudioEnabled: () -> Unit,
    onSetAudioVolume: (Int, Boolean) -> Unit,
    onToggleHostAudioMute: () -> Unit,
    onSetHostAudioVolume: (Int, Boolean) -> Unit,
    onSetAudioLossless: (Boolean) -> Unit,
    onSetAudioChannels: (Int) -> Unit,
    onSelectMonitor: (Int) -> Unit,
    onOpenCreateVirtualDisplay: () -> Unit,
    onCloseVirtualDisplay: (String) -> Unit,
    onSetMonitorDpi: (String, Int) -> Unit,
    onToggleRememberMonitorDpi: () -> Unit = {},
    onInstallVirtualDisplayDriver: () -> Unit,
    onTogglePrivacyScreen: () -> Unit = {},
    onToggleAutoPrivacy: () -> Unit = {},
    onToggleLockOnDisconnect: () -> Unit = {},
    onMouseMove: (Float, Float) -> Unit,
    onMouseButton: (Int, Boolean) -> Unit,
    externalMouseState: ExternalMouseState = remember { ExternalMouseState() },
    gameMouse: GameMouseCapture? = null,
    onPen: (Int, Float, Float, Float, Int, Int, Int) -> Unit,
    onWheel: (Int, Boolean) -> Unit,
    onSendText: (String) -> Unit,
    onSendKey: (Int, Boolean) -> Unit,
    onTapKey: (Int) -> Unit,
    onTapChord: (Int, Int) -> Unit,
    onShowToast: (String) -> Unit,
    onToggleVirtualGamepad: (Boolean) -> Unit = {},
    onVirtualGamepadState: (Int, Int, Int, Int, Int, Int, Int) -> Unit = { _, _, _, _, _, _, _ -> },
    onInstallGamepadDriver: () -> Unit = {},
    onDismissGamepadDriverBanner: () -> Unit = {},
    onSurfaceReady: (Surface) -> Unit,
    onSurfaceDestroyed: (Surface) -> Unit,
    onPinchZoomChange: (Boolean) -> Unit = {},
    onFoldableLaptopAutoChange: (Boolean) -> Unit = {},
    initialInputBarOpen: Boolean = false,
    voiceExpandNonce: Int = 0,
) {
    val s = RcL10n.current
    val config = LocalConfiguration.current
    val posture = LocalMobileFormPosture.current
    val density = LocalDensity.current
    val haptics = LocalHapticFeedback.current
    val focusManager = LocalFocusManager.current
    val imeBottomPx = WindowInsets.ime.getBottom(density)
    val imeTargetBottomPx = WindowInsets.imeAnimationTarget.getBottom(density)
    val imeVisible = imeBottomPx > 0
    // Floating keyboards take no bottom inset, so their visibility has to come from the
    // insets' visible state rather than their height.
    val imeShown = WindowInsets.isImeVisible
    val imeTargetVisible = imeTargetBottomPx > 0 || (imeShown && imeBottomPx == 0)

    val hasHardwareKeyboard = config.keyboard == Configuration.KEYBOARD_QWERTY &&
        config.hardKeyboardHidden == Configuration.HARDKEYBOARDHIDDEN_NO

    var lastCapsuleTouchMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var capsuleDimmed by remember { mutableStateOf(false) }
    var inputBarOpen by remember { mutableStateOf(initialInputBarOpen) }
    var morphImeMode by remember { mutableStateOf(MorphImeMode.None) }
    var pcKeyboardOpen by remember { mutableStateOf(false) }
    var directImeView by remember { mutableStateOf<RemoteDirectImeView?>(null) }
    var morphPosResetTick by remember { mutableIntStateOf(0) }
    var draftTapNonce by remember { mutableIntStateOf(0) }
    var directImeRequestNonce by remember { mutableIntStateOf(0) }
    var kbDraftField by remember { mutableStateOf(TextFieldValue(MORPH_DRAFT_SENTINEL, TextRange(1))) }
    val morphCtx = LocalContext.current
    val hostComposeView = LocalView.current
    val sendNativeFrame by rememberUpdatedState(onTouchFrame)
    val nativeInput = remember(hostComposeView) {
        NativeTouchInput(
            schedule = { hostComposeView.postOnAnimation(it) },
            send = { sendNativeFrame(it) },
            scheduleDelayed = { r, delayMs -> hostComposeView.postDelayed(r, delayMs) },
            cancelDelayed = { r -> hostComposeView.removeCallbacks(r) },
        )
    }
    // A Mac host has its own shortcut catalogue, order and custom keys; a Windows host keeps MorphKeyStore's.
    val morphKeys = morphKeySet(state.hostMac)
    var customMorphKeys by remember(morphKeys) { mutableStateOf(morphKeys.loadCustomKeys(morphCtx)) }
    var morphOrder by remember(morphKeys) { mutableStateOf(morphKeys.loadOrder(morphCtx, customMorphKeys)) }
    var morphWidthPct by remember { mutableIntStateOf(MorphKeyStore.loadWidthPct(morphCtx)) }
    var onboardingResetTick by remember { mutableIntStateOf(0) }
    var touchTutorialVisible by remember { mutableStateOf(false) }
    var kbTutorialVisible by remember { mutableStateOf(false) }
    var gamepadTutorialVisible by remember { mutableStateOf(false) }
    var externalMouseActive by remember { mutableStateOf(false) }
    val gameMouseAvailable = gameMouse != null && state.sessionPhase == SessionPhase.Connected &&
        state.hasFirstFrame && !inputBarOpen && !pcKeyboardOpen && morphImeMode == MorphImeMode.None &&
        !imeShown && !state.createDisplayOpen &&
        !state.virtualGamepadOpen && !touchTutorialVisible && !kbTutorialVisible && !gamepadTutorialVisible
    LaunchedEffect(gameMouseAvailable, menuExpanded) {
        if (!gameMouseAvailable || menuExpanded) gameMouse?.release()
    }
    LaunchedEffect(state.sessionPhase) {
        if (state.sessionPhase != SessionPhase.Connected) {
            externalMouseActive = false
            gameMouse?.resetSession()
        }
    }
    DisposableEffect(gameMouse, state.activeDevice?.id) { onDispose { gameMouse?.resetSession() } }
    DisposableEffect(gameMouse, state.activeDevice?.id, state.currentMonitorIndex) {
        onDispose {
            externalMouseActive = false
            gameMouse?.releaseByUser()
        }
    }
    BackHandler(enabled = gameMouse?.armed == true) { gameMouse?.releaseByUser() }

    var everConnected by remember { mutableStateOf(false) }
    var wasReconnect by remember { mutableStateOf(false) }
    LaunchedEffect(state.sessionPhase) {
        if (state.sessionPhase == SessionPhase.Connected) {
            everConnected = true
        } else if (everConnected) {
            wasReconnect = true
        }
    }
    LaunchedEffect(
        state.sessionPhase,
        state.hasFirstFrame,
        wasReconnect,
        menuExpanded,
        inputBarOpen,
        pcKeyboardOpen,
        morphImeMode,
        state.virtualGamepadOpen,
        state.createDisplayOpen,
        onboardingResetTick,
    ) {
        if (state.sessionPhase == SessionPhase.Connected &&
            state.hasFirstFrame &&
            !wasReconnect &&
            !menuExpanded &&
            !inputBarOpen &&
            !pcKeyboardOpen &&
            morphImeMode == MorphImeMode.None &&
            !state.virtualGamepadOpen &&
            !state.createDisplayOpen &&
            !touchTutorialVisible &&
            OnboardingStore.shouldShow(morphCtx, OnboardingModule.FullscreenTouch, state.devices.size)
        ) {
            delay(420L)
            if (OnboardingStore.shouldShow(morphCtx, OnboardingModule.FullscreenTouch, state.devices.size)) {
                touchTutorialVisible = true
            }
        }
    }
    val morphFocusRequester = remember { FocusRequester() }
    val keyboardController = LocalSoftwareKeyboardController.current

    fun forceShowDraftIme() {
        runCatching { morphFocusRequester.requestFocus() }
        keyboardController?.show()
        hostComposeView.post {
            runCatching { morphFocusRequester.requestFocus() }
            keyboardController?.show()
            val imm = morphCtx.getSystemService(android.content.Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.showSoftInput(hostComposeView, InputMethodManager.SHOW_IMPLICIT)
        }
        hostComposeView.postDelayed({
            if (morphImeMode == MorphImeMode.Draft) {
                runCatching { morphFocusRequester.requestFocus() }
                keyboardController?.show()
                val imm = morphCtx.getSystemService(android.content.Context.INPUT_METHOD_SERVICE) as? InputMethodManager
                imm?.showSoftInput(hostComposeView, InputMethodManager.SHOW_IMPLICIT)
            }
        }, 120L)
    }

    /** P3 Morphing Capsule: toggles the shortcut & draft bar WITHOUT disturbing independent keyboard layers. */
    fun toggleKeyboard() {
        onMenuExpandedChange(false)
        if (inputBarOpen) {
            inputBarOpen = false
            if (morphImeMode == MorphImeMode.Draft) {
                morphImeMode = MorphImeMode.None
                focusManager.clearFocus()
                keyboardController?.hide()
            }
        } else {
            if (state.virtualGamepadOpen) onToggleVirtualGamepad(false)
            inputBarOpen = true
        }
    }
    var imeEverShownForBar by remember { mutableStateOf(false) }
    // Where the user last tapped in direct-touch mode (stream coords), so the picture can be
    // pushed up to keep that spot above the keyboard.
    var lastTapNormX by remember { mutableFloatStateOf(0.5f) }
    var lastTapNormY by remember { mutableFloatStateOf(0.5f) }

    // Unified modifier state machine (Ctrl/Alt/Shift/Win):
    // - Short tap (<350ms): one-shot Armed toggle (zero premature KeyDown) or Win Start Menu tap
    // - Long press (350ms): haptic buzz + Locked sticky (or Win Armed wait)
    // - Hold + companion key/mouse/wheel: live two-handed HoldChord, released on lift
    val modStates = remember { mutableStateMapOf<Int, ModState>() }
    val currentOnSendKey by rememberUpdatedState(onSendKey)
    val currentOnSendText by rememberUpdatedState(onSendText)
    val currentOnTapKey by rememberUpdatedState(onTapKey)
    val currentHostMac by rememberUpdatedState(state.hostMac)

    val modMachine = remember {
        ModifierStateMachine(
            states = modStates,
            onSendKey = { scan, down -> currentOnSendKey(scan, down) },
            onTapKey = { scan -> currentOnTapKey(scan) },
            onSendText = { text -> currentOnSendText(text) },
            macHost = { currentHostMac },
        )
    }

    fun releaseArmedModifiers() = modMachine.releaseArmed()

    fun releaseAllModifiers() = modMachine.releaseAll()

    fun closeAllKeyboardLayers() {
        inputBarOpen = false
        pcKeyboardOpen = false
        morphImeMode = MorphImeMode.None
        directImeView?.hideKeyboard()
        focusManager.clearFocus()
        keyboardController?.hide()
        releaseAllModifiers()
    }

    fun toggleStickyModifier(scan: Int) {
        modMachine.onModifierDown(scan)
        modMachine.onModifierUp(scan)
    }

    DisposableEffect(hostComposeView, modMachine) {
        // MainActivity sends ReleaseAll on this same window-focus loss. Reset on the UI thread
        // in the focus event itself, not on a later composition after new input could arrive.
        val listener = ViewTreeObserver.OnWindowFocusChangeListener { focused ->
            if (!focused) {
                externalMouseActive = false
                nativeInput.cancel()
                modMachine.resetAfterGlobalRelease()
            }
        }
        val observer = hostComposeView.viewTreeObserver
        observer.addOnWindowFocusChangeListener(listener)
        if (!hostComposeView.hasWindowFocus()) modMachine.resetAfterGlobalRelease()
        onDispose {
            // A floating observer may be merged into the window observer during attach.
            val current = if (observer.isAlive) observer else hostComposeView.viewTreeObserver
            current.removeOnWindowFocusChangeListener(listener)
            releaseAllModifiers()
        }
    }

    fun sendDraftToRemote(text: String, withEnter: Boolean) {
        // When sending a draft without explicit Enter (withEnter = false), strip trailing newlines
        // and send internal newlines as Shift+Enter so we ONLY type text into the remote PC input
        // box without accidentally triggering Enter / auto-submitting in chat apps.
        val body = if (withEnter) text else text.trimEnd('\r', '\n')
        val run = StringBuilder()
        for (ch in body) {
            when (ch) {
                '\r' -> Unit
                '\n' -> {
                    if (run.isNotEmpty()) currentOnSendText(run.toString())
                    run.clear()
                    if (withEnter) {
                        currentOnTapKey(Scan.ENTER)
                    } else {
                        onTapChord(Scan.SHIFT, Scan.ENTER)
                    }
                }
                '\t' -> {
                    if (run.isNotEmpty()) currentOnSendText(run.toString())
                    run.clear()
                    currentOnTapKey(Scan.TAB)
                }
                else -> run.append(ch)
            }
        }
        if (run.isNotEmpty()) currentOnSendText(run.toString())
        if (withEnter) currentOnTapKey(Scan.ENTER)
        releaseArmedModifiers()
    }

    fun sendModifierChordText(text: String) {
        modMachine.fireModifierChordText(text)
    }

    var videoContainerSize by remember { mutableStateOf(IntSize.Zero) }
    var zoomScale by remember { mutableFloatStateOf(1f) }
    var panX by remember { mutableFloatStateOf(0f) }
    var panY by remember { mutableFloatStateOf(0f) }

    var cursorNormX by remember { mutableFloatStateOf(0.5f) }
    var cursorNormY by remember { mutableFloatStateOf(0.5f) }

    val scope = rememberCoroutineScope()

    var tapPos by remember { mutableStateOf<Offset?>(null) }
    var tapIsRight by remember { mutableStateOf(false) }
    val rippleProgress = remember { Animatable(1f) }

    fun triggerRipple(pos: Offset, isRight: Boolean = false) {
        tapPos = pos
        tapIsRight = isRight
        scope.launch {
            rippleProgress.snapTo(0f)
            rippleProgress.animateTo(1f, tween(210, easing = FastOutSlowInEasing))
        }
    }

    var longPressAnchor by remember { mutableStateOf<Offset?>(null) }
    val longPressProgress = remember { Animatable(0f) }
    var longPressRingJob by remember { mutableStateOf<Job?>(null) }
    fun cancelLongPressRing() {
        longPressRingJob?.cancel()
        longPressRingJob = null
        longPressAnchor = null
    }
    fun startLongPressRing(pos: Offset, totalMs: Long = GESTURE_LONG_PRESS_MS) {
        longPressRingJob?.cancel()
        longPressAnchor = pos
        longPressRingJob = scope.launch {
            longPressProgress.snapTo(0f)
            delay(GESTURE_LONG_PRESS_RING_DELAY_MS)
            longPressProgress.animateTo(
                targetValue = 1f,
                animationSpec = tween(
                    durationMillis = (totalMs - GESTURE_LONG_PRESS_RING_DELAY_MS).toInt().coerceAtLeast(1),
                    easing = LinearEasing,
                ),
            )
        }
    }

    var directHoldArmedPos by remember { mutableStateOf<Offset?>(null) }
    var directDragPos by remember { mutableStateOf<Offset?>(null) }
    var scrollFlingJob by remember { mutableStateOf<Job?>(null) }
    fun cancelScrollFling() {
        scrollFlingJob?.cancel()
        scrollFlingJob = null
    }
    val flingOnWheel by rememberUpdatedState(onWheel)
    fun startScrollFling(vxUnitsPerSec: Float, vyUnitsPerSec: Float) {
        scrollFlingJob?.cancel()
        scrollFlingJob = scope.launch {
            var vx = vxUnitsPerSec
            var vy = vyUnitsPerSec
            var accumX = 0f
            var accumY = 0f
            val stepMs = 16L
            val dtSec = stepMs / 1000f
            while (kotlin.math.abs(vx) >= 40f || kotlin.math.abs(vy) >= 40f) {
                delay(stepMs)
                accumX += vx * dtSec
                accumY += vy * dtSec
                if (kotlin.math.abs(accumY) >= 20f) {
                    val step = accumY.toInt()
                    accumY -= step.toFloat()
                    flingOnWheel(step, false)
                }
                if (kotlin.math.abs(accumX) >= 20f) {
                    val step = accumX.toInt()
                    accumX -= step.toFloat()
                    flingOnWheel(step, true)
                }
                vx *= 0.88f
                vy *= 0.88f
            }
        }
    }

    // The "hold reached" buzz: a heavy click the hand clearly feels, unlike the light
    // long-press haptic some phones barely play.
    val context = LocalContext.current
    val isGamepadCompact = config.screenWidthDp < 560
    var gamepadEditing by remember { mutableStateOf(false) }
    var gamepadLayout by remember(isGamepadCompact) {
        mutableStateOf(VirtualGamepadLayoutStore.load(context, isGamepadCompact))
    }
    fun updateGamepadLayout(next: VirtualGamepadLayoutConfig) {
        gamepadLayout = next
        VirtualGamepadLayoutStore.save(context, isGamepadCompact, next)
    }

    var menuPage by remember { mutableStateOf(ControlCenterPage.Root) }
    var pendingMenuPage by remember { mutableStateOf<ControlCenterPage?>(null) }
    fun openControlCenter(page: ControlCenterPage = ControlCenterPage.Root) {
        pendingMenuPage = page
        menuPage = page
        gamepadEditing = false
        onMenuExpandedChange(true)
    }
    LaunchedEffect(menuExpanded) {
        if (menuExpanded) {
            menuPage = pendingMenuPage ?: ControlCenterPage.Root
            pendingMenuPage = null
            gamepadEditing = false
        }
    }
    LaunchedEffect(state.virtualGamepadOpen) {
        if (!state.virtualGamepadOpen) {
            gamepadEditing = false
        }
    }
    // No gamepad driver on a Mac host: never leave the virtual gamepad up there.
    LaunchedEffect(state.hostMac, state.virtualGamepadOpen) {
        if (state.hostMac && state.virtualGamepadOpen) onToggleVirtualGamepad(false)
    }
    BackHandler(enabled = menuExpanded) {
        if (menuPage != ControlCenterPage.Root) {
            menuPage = ControlCenterPage.Root
        } else {
            onMenuExpandedChange(false)
        }
    }
    BackHandler(enabled = gamepadEditing && !menuExpanded) {
        gamepadEditing = false
    }
    BackHandler(enabled = state.virtualGamepadOpen && gamepadLayout.pureGamepadMode && !gamepadEditing && !menuExpanded) {
        updateGamepadLayout(gamepadLayout.copy(pureGamepadMode = false))
    }

    val vibrator = remember(context) {
        if (Build.VERSION.SDK_INT >= 31) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Vibrator::class.java)
        }
    }
    fun holdBuzz() {
        val v = vibrator
        if (v == null || !v.hasVibrator()) {
            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            return
        }
        runCatching { v.vibrate(VibrationEffect.createPredefined(VibrationEffect.EFFECT_HEAVY_CLICK)) }
            .onFailure { haptics.performHapticFeedback(HapticFeedbackType.LongPress) }
    }

    // Set once the user touches the screen: from then on window updates from the PC no longer
    // re-frame the view or move the cursor back to the window's centre. Reset per window/monitor.
    // (A plain state, not keyed, so gesture handlers that outlive a window switch still see it.)
    val nativeMode = state.nativeMultiTouch && state.hostSupportsMultiTouch && state.touchMode == TouchMode.Direct &&
        state.sessionPhase == SessionPhase.Connected
    // Removing a surface, opening the controls or changing display must end the gesture on its old target.
    val nativeInteractive = nativeMode && !menuExpanded && !state.createDisplayOpen &&
        !touchTutorialVisible && !kbTutorialVisible && !gamepadTutorialVisible
    DisposableEffect(
        nativeInteractive,
        state.currentMonitorIndex,
        state.streamMeta.width,
        state.streamMeta.height,
        videoContainerSize,
    ) {
        onDispose { nativeInput.cancel() }
    }
    var userAdjustedViewport by remember { mutableStateOf(false) }
    LaunchedEffect(nativeMode, state.activeWindow?.hwnd, state.currentMonitorIndex) {
        userAdjustedViewport = nativeMode
        if (nativeMode) { zoomScale = 1f; panX = 0f; panY = 0f }
    }
    LaunchedEffect(state.pinchZoomEnabled) {
        if (!state.pinchZoomEnabled && (zoomScale > 1f || panX != 0f || panY != 0f)) {
            zoomScale = 1f
            panX = 0f
            panY = 0f
        }
    }

    fun applyInitialWindowFocus(size: IntSize) {
        if (nativeMode || !state.pinchZoomEnabled || size.width <= 0 || size.height <= 0) return
        val win = state.activeWindow
        if (win == null) {
            if (!userAdjustedViewport) {
                zoomScale = 1f
                panX = 0f
                panY = 0f
            }
            return
        }
        if (userAdjustedViewport) return
        if (!win.hasBounds || win.monitor != state.currentMonitorIndex) {
            zoomScale = 1f
            panX = 0f
            panY = 0f
            return
        }
        // Use the target monitor's known pixel dimensions immediately so switching from a
        // portrait monitor to a landscape monitor (or vice versa) pre-frames the tapped window
        // BEFORE its first keyframe arrives — zero unzoomed full-desktop flash.
        val mon = state.monitors.getOrNull(win.monitor)
        val focusSw = if (mon != null && mon.width > 0 && mon.height > 0) mon.width else state.streamMeta.width
        val focusSh = if (mon != null && mon.width > 0 && mon.height > 0) mon.height else state.streamMeta.height
        val focus = computeWindowAutoFocus(
            rx = win.rx,
            ry = win.ry,
            rw = win.rw,
            rh = win.rh,
            cw = size.width.toFloat(),
            ch = size.height.toFloat(),
            sw = focusSw,
            sh = focusSh,
        )
        if (focus != null) {
            zoomScale = focus.zoomScale
            panX = focus.panX
            panY = focus.panY
            cursorNormX = (win.rx + win.rw * 0.5f).coerceIn(0f, 1f)
            cursorNormY = (win.ry + win.rh * 0.5f).coerceIn(0f, 1f)
        }
    }

    LaunchedEffect(
        state.activeWindow?.hwnd,
        state.activeWindow?.rx,
        state.activeWindow?.ry,
        state.activeWindow?.rw,
        state.activeWindow?.rh,
        state.currentMonitorIndex,
        state.monitors,
        state.streamMeta.width,
        state.streamMeta.height,
        videoContainerSize,
    ) {
        applyInitialWindowFocus(videoContainerSize)
    }

    LaunchedEffect(state.activeWindow?.hwnd) {
        val win = state.activeWindow
        if (win != null && win.hasBounds) {
            cursorNormX = (win.rx + win.rw * 0.5f).coerceIn(0f, 1f)
            cursorNormY = (win.ry + win.rh * 0.5f).coerceIn(0f, 1f)
        } else {
            cursorNormX = 0.5f
            cursorNormY = 0.5f
        }
    }

    // Dual isolated IME modes (Direct vs Draft) + independent PC Full Keyboard.
    LaunchedEffect(morphImeMode, pcKeyboardOpen, draftTapNonce, directImeRequestNonce) {
        if (morphImeMode != MorphImeMode.None && !pcKeyboardOpen) {
            imeEverShownForBar = false
        }
    }
    LaunchedEffect(inputBarOpen) {
        if (!inputBarOpen && morphImeMode == MorphImeMode.Draft) {
            morphImeMode = MorphImeMode.None
            focusManager.clearFocus()
            keyboardController?.hide()
        }
    }
    LaunchedEffect(inputBarOpen, pcKeyboardOpen, morphImeMode) {
        if (!inputBarOpen && !pcKeyboardOpen && morphImeMode == MorphImeMode.None) {
            releaseAllModifiers()
        }
    }

    // If the user dismisses the Android System IME using its own hide key while in Direct or Draft mode,
    // reset morphImeMode cleanly regardless of whether MorphBar is open.
    LaunchedEffect(imeShown, imeTargetVisible, morphImeMode, hasHardwareKeyboard, draftTapNonce, directImeRequestNonce) {
        if (morphImeMode == MorphImeMode.None || hasHardwareKeyboard) return@LaunchedEffect
        if (imeShown || imeTargetVisible) {
            imeEverShownForBar = true
        }
        if (imeEverShownForBar && !imeTargetVisible) {
            delay(320L)
            if (morphImeMode != MorphImeMode.None && !imeTargetVisible) {
                morphImeMode = MorphImeMode.None
                directImeView?.hideKeyboard()
                focusManager.clearFocus()
            }
        }
    }

    // Back closes one layer at a time: Direct/Draft IME -> PC Full Keyboard -> MorphBar.
    BackHandler(enabled = (inputBarOpen || pcKeyboardOpen || morphImeMode != MorphImeMode.None) && !menuExpanded) {
        when {
            morphImeMode != MorphImeMode.None -> {
                morphImeMode = MorphImeMode.None
                directImeView?.hideKeyboard()
                focusManager.clearFocus()
                keyboardController?.hide()
            }
            pcKeyboardOpen -> pcKeyboardOpen = false
            else -> {
                inputBarOpen = false
                directImeView?.hideKeyboard()
                focusManager.clearFocus()
                keyboardController?.hide()
            }
        }
    }

    LaunchedEffect(lastCapsuleTouchMs, menuExpanded, inputBarOpen) {
        if (menuExpanded || inputBarOpen) {
            capsuleDimmed = false
        } else {
            // Wake only for a fresh capsule tap; touching the remote screen immediately dims/tucks it away.
            if (System.currentTimeMillis() - lastCapsuleTouchMs < 400L) capsuleDimmed = false
            delay(3_500L)
            capsuleDimmed = true
        }
    }

    val capsuleAlpha by animateFloatAsState(
        targetValue = if (capsuleDimmed && !menuExpanded && !inputBarOpen) 0.62f else 1f,
        animationSpec = tween(220),
        label = "capsuleAlpha",
    )
    // Keep capsule size steady between active & dimmed states to avoid jarring layout jitter.
    val capsuleGrow = 1f
    fun grow(small: Float, big: Float) = small + (big - small) * capsuleGrow

    var pcKbHeightPx by remember { mutableIntStateOf(0) }
    var morphBarHeightPx by remember { mutableIntStateOf(0) }

    // Foldable 50/50 Laptop Mode: unified 3-state MobileFormPosture + physical tabletop half-fold trigger.
    val foldCrease = posture.foldCrease
    val isFoldableInner = posture.isUnfolded
    var manualLaptopOverride by remember { mutableStateOf<Boolean?>(null) }
    var laptopDraftOpen by remember { mutableStateOf(false) }
    var laptopDeckMode by remember { mutableStateOf(LaptopDeckPrefs.loadMode(morphCtx)) }
    var laptopToolbarExpanded by remember { mutableStateOf(LaptopDeckPrefs.loadToolbarExpanded(morphCtx)) }
    var trackpadHapticPct by remember { mutableIntStateOf(LaptopDeckPrefs.loadTrackpadHapticPct(morphCtx)) }
    var disconnectConfirmOpen by remember { mutableStateOf(false) }
    var lastSentMacResolutionSpec by remember { mutableStateOf("") }

    BackHandler(enabled = disconnectConfirmOpen) {
        disconnectConfirmOpen = false
    }

    // Reset manualLaptopOverride on FoldedPhone or whenever physical posture/hinge state transitions,
    // so unfolding or entering/exiting tabletop half-fold responds automatically again.
    var prevPostureKey by remember {
        mutableStateOf(
            listOf(
                posture.mode,
                foldCrease.hasFoldFeature,
                foldCrease.isHorizontal,
                foldCrease.isHalfOpened,
            ),
        )
    }
    LaunchedEffect(
        posture.mode,
        foldCrease.hasFoldFeature,
        foldCrease.isHorizontal,
        foldCrease.isHalfOpened,
    ) {
        if (posture.isFoldedPhone) {
            manualLaptopOverride = false
        }
        val nextKey = listOf(
            posture.mode,
            foldCrease.hasFoldFeature,
            foldCrease.isHorizontal,
            foldCrease.isHalfOpened,
        )
        if (nextKey != prevPostureKey) {
            prevPostureKey = nextKey
            manualLaptopOverride = if (posture.isFoldedPhone) false else null
        }
    }

    val laptopSplitActive = !state.virtualGamepadOpen && resolveLaptopSplitActive(
        manualOverride = manualLaptopOverride,
        autoEnabled = state.foldableLaptopAuto,
        formMode = posture.mode,
        crease = foldCrease,
    )
    LaunchedEffect(laptopSplitActive) {
        if (laptopSplitActive) {
            closeAllKeyboardLayers()
        } else {
            laptopDraftOpen = false
        }
        // Reset pan if unzoomed, or clamp cleanly to the resized monitor viewport.
        if (zoomScale <= 1.02f) {
            zoomScale = 1f
            panX = 0f
            panY = 0f
        }
    }

    // Unified viewport lift for both System IME (Direct mode) and built-in PC Full Keyboard:
    // - Draft box typing does not violently jump the remote desktop.
    // - Only lifts when the focused cursor is actually covered by the bottom keyboard.
    // - Caps lift at 38% of viewport height and accounts for the top MorphKeyBar height.
    val liftMarginPx = with(density) { 20.dp.toPx() }
    // Only lift for System IME in Direct mode (never in Draft or during IME dismiss when mode is None).
    val shouldLiftForIme = !laptopSplitActive && imeVisible && morphImeMode == MorphImeMode.Direct
    val coveredPx = if (laptopSplitActive) 0 else maxOf(
        if (shouldLiftForIme) imeBottomPx else 0,
        if (pcKeyboardOpen) pcKbHeightPx else 0,
    )
    val topCoveredPx = if (laptopSplitActive || !inputBarOpen) 0 else morphBarHeightPx
    val rawImeLiftY by remember(
        coveredPx,
        topCoveredPx,
        liftMarginPx,
        state.touchMode,
        state.streamMeta.width,
        state.streamMeta.height,
    ) {
        derivedStateOf {
            if ((coveredPx <= 0 && topCoveredPx <= 0) || videoContainerSize.height <= 0) {
                0f
            } else {
                val focusNormX = if (state.touchMode == TouchMode.Direct) lastTapNormX else cursorNormX
                val focusNormY = if (state.touchMode == TouchMode.Direct) lastTapNormY else cursorNormY
                val ch = videoContainerSize.height.toFloat()
                val curScreen = mapStreamToScreen(
                    nx = focusNormX,
                    ny = focusNormY,
                    cw = videoContainerSize.width.toFloat(),
                    ch = ch,
                    sw = state.streamMeta.width,
                    sh = state.streamMeta.height,
                    scale = zoomScale,
                    px = panX,
                    py = panY,
                )
                val visibleTop = topCoveredPx + liftMarginPx
                val visibleBottom = (ch - coveredPx - liftMarginPx).coerceAtLeast(visibleTop)
                val maxLiftPx = (ch * 0.38f).coerceAtMost(coveredPx.toFloat())
                when {
                    curScreen == null -> 0f
                    curScreen.y > visibleBottom -> -(curScreen.y - visibleBottom).coerceAtMost(maxLiftPx)
                    curScreen.y < visibleTop -> (visibleTop - curScreen.y).coerceAtMost(topCoveredPx.toFloat())
                    else -> 0f
                }
            }
        }
    }
    val imeLiftY by animateFloatAsState(
        targetValue = rawImeLiftY,
        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
        label = "imeLiftY",
    )

    val currentState by rememberUpdatedState(state)
    // Only a show/hide change recomposes; the position is read at placement / draw time.
    val hostCursorVisible by remember(hostCursor) { derivedStateOf { hostCursor.value.visible } }
    val currentMenuExpanded by rememberUpdatedState(menuExpanded)
    val currentOnMenuExpandedChange by rememberUpdatedState(onMenuExpandedChange)
    val currentOnMouseMove by rememberUpdatedState(onMouseMove)
    LaunchedEffect(laptopSplitActive) {
        if (laptopSplitActive && state.touchMode == TouchMode.Direct && !hostCursorVisible) {
            cursorNormX = lastTapNormX
            cursorNormY = lastTapNormY
            currentOnMouseMove(cursorNormX, cursorNormY)
        }
    }
    val currentOnMouseButton by rememberUpdatedState { btn: Int, down: Boolean ->
        if (down) modMachine.promoteHeldModifiersForChord()
        onMouseButton(btn, down)
    }
    val currentOnPen by rememberUpdatedState(onPen)
    val currentOnWheel by rememberUpdatedState { delta: Int, horizontal: Boolean ->
        modMachine.promoteHeldModifiersForChord()
        onWheel(delta, horizontal)
    }

    // IMPORTANT: Always compute panY + imeLiftY inside a function reading Compose MutableState/State
    // directly rather than capturing a stale local `val` into `pointerInput` closures!
    fun liveEffectivePanY(): Float = panY + imeLiftY

    val doubleTapMaxDistPx = with(density) { 44.dp.toPx() }
    val pinchSlopPx = with(density) { 18.dp.toPx() }
    val autoPanMarginPx = with(density) { 28.dp.toPx() }
    val edgeMarginPx = with(density) { 48.dp.toPx() }
    val edgeMaxStepPx = with(density) { 14.dp.toPx() }

    fun liveStreamToScreen(nx: Float, ny: Float): Offset? = mapStreamToScreen(
        nx = nx,
        ny = ny,
        cw = videoContainerSize.width.toFloat(),
        ch = videoContainerSize.height.toFloat(),
        sw = currentState.streamMeta.width,
        sh = currentState.streamMeta.height,
        scale = zoomScale,
        px = panX,
        py = liveEffectivePanY(),
    )

    fun liveMapToStream(offset: Offset, clamp: Boolean = true): Pair<Float, Float>? = mapScreenToStream(
        offset = offset,
        cw = videoContainerSize.width.toFloat(),
        ch = videoContainerSize.height.toFloat(),
        sw = currentState.streamMeta.width,
        sh = currentState.streamMeta.height,
        scale = zoomScale,
        px = panX,
        py = liveEffectivePanY(),
        clamp = clamp,
    )

    fun liveClampPan(px: Float, py: Float, scale: Float): Pair<Float, Float> = clampPanOffset(
        px = px,
        py = py,
        scale = scale,
        cw = videoContainerSize.width.toFloat(),
        ch = videoContainerSize.height.toFloat(),
        sw = currentState.streamMeta.width,
        sh = currentState.streamMeta.height,
    )

    fun liveAutoPanForCursor(nx: Float, ny: Float) {
        if (zoomScale <= 1.02f) return
        val pos = liveStreamToScreen(nx, ny) ?: return
        val cw = videoContainerSize.width.toFloat()
        val ch = videoContainerSize.height.toFloat()
        var nextPanX = panX
        var nextPanY = panY
        if (pos.x < autoPanMarginPx) nextPanX += (autoPanMarginPx - pos.x)
        else if (pos.x > cw - autoPanMarginPx) nextPanX -= (pos.x - (cw - autoPanMarginPx))
        if (pos.y < autoPanMarginPx) nextPanY += (autoPanMarginPx - pos.y)
        else if (pos.y > ch - autoPanMarginPx) nextPanY -= (pos.y - (ch - autoPanMarginPx))
        if (nextPanX != panX || nextPanY != panY) {
            val (cx, cy) = liveClampPan(nextPanX, nextPanY, zoomScale)
            panX = cx
            panY = cy
        }
    }

    fun applyVentoTrackpadDelta(dx: Float, dy: Float, dtMs: Float, sendNow: (Float, Float) -> Unit) {
        val st = currentState
        val sw = st.streamMeta.width.coerceAtLeast(1).toFloat()
        val sh = st.streamMeta.height.coerceAtLeast(1).toFloat()
        val cw = videoContainerSize.width.toFloat().coerceAtLeast(1f)
        val ch = videoContainerSize.height.toFloat().coerceAtLeast(1f)
        val (vidW, vidH) = computeVideoRect(cw, ch, sw.toInt(), sh.toInt()) ?: (cw to ch)
        val effW = (vidW * zoomScale).coerceAtLeast(1f)
        val effH = (vidH * zoomScale).coerceAtLeast(1f)

        val distPx = hypot(dx, dy)
        val speedDpPerMs = (distPx / density.density) / dtMs.coerceAtLeast(1f)
        // Vento-inspired nonlinear micro-precision curve:
        // slow precision (0.45x) -> comfortable mid (1.15x) -> fast flick (2.45x)
        var curveGain = when {
            speedDpPerMs < 0.16f -> 0.45f + (speedDpPerMs / 0.16f) * 0.35f
            speedDpPerMs < 0.55f -> 0.80f + ((speedDpPerMs - 0.16f) / 0.39f) * 0.65f
            else -> (1.45f + (speedDpPerMs - 0.55f) * 1.15f).coerceAtMost(2.45f)
        }
        // Hover Assist: gentle magnetic damping over interactive links, resize handles & text fields
        if (st.cursorMetaKind != 0 && speedDpPerMs < 0.28f) {
            curveGain *= 0.78f
        }

        // Isotropic physical scaling: identical thumb travel moves identical Windows pixels on X & Y
        val winPxPerScreenPx = minOf(sw / effW, sh / effH)
        val step = 1.15f * curveGain * winPxPerScreenPx
        val nextX = (cursorNormX + dx * step / sw).coerceIn(0f, 1f)
        val nextY = (cursorNormY + dy * step / sh).coerceIn(0f, 1f)
        cursorNormX = nextX
        cursorNormY = nextY
        liveAutoPanForCursor(nextX, nextY)
        sendNow(nextX, nextY)
    }

    fun applyLocalPinchPan(
        centroid: Offset,
        prevCentroid: Offset?,
        span: Float,
        prevSpan: Float,
        recenterCursor: Boolean = true,
    ) {
        if (!currentState.pinchZoomEnabled) return
        userAdjustedViewport = true
        val ratio = if (prevSpan > 1f) (span / prevSpan).coerceIn(0.75f, 1.35f) else 1f
        val newScale = (zoomScale * ratio).coerceIn(1f, 6.0f)
        val cw = videoContainerSize.width.toFloat().coerceAtLeast(1f)
        val ch = videoContainerSize.height.toFloat().coerceAtLeast(1f)
        val dx = if (prevCentroid != null) centroid.x - prevCentroid.x else 0f
        val dy = if (prevCentroid != null) centroid.y - prevCentroid.y else 0f
        val scaleFactor = if (zoomScale > 0f) newScale / zoomScale else 1f
        val rawPanX = (panX - (centroid.x - cw * 0.5f)) * scaleFactor + (centroid.x - cw * 0.5f) + dx
        val rawPanY = (panY - (centroid.y - ch * 0.5f)) * scaleFactor + (centroid.y - ch * 0.5f) + dy
        if (newScale <= 1.02f) {
            zoomScale = 1f
            panX = 0f
            panY = 0f
        } else {
            val (cxPan, cyPan) = liveClampPan(rawPanX, rawPanY, newScale)
            zoomScale = newScale
            panX = cxPan
            panY = cyPan
            if (!recenterCursor) return
            // If pinch/pan moved the old cursor off-screen, bring it into the visible center
            // so the next trackpad touch never snaps the viewport back to the previous corner.
            val curPos = liveStreamToScreen(cursorNormX, cursorNormY)
            if (curPos == null || curPos.x < 0f || curPos.x > cw || curPos.y < 0f || curPos.y > ch) {
                val centerNorm = liveMapToStream(Offset(cw * 0.5f, ch * 0.5f))
                if (centerNorm != null) {
                    cursorNormX = centerNorm.first
                    cursorNormY = centerNorm.second
                    currentOnMouseMove(centerNorm.first, centerNorm.second)
                }
            }
        }
    }

    fun applyLocalPan(dx: Float, dy: Float) {
        if (zoomScale <= 1.02f) return
        userAdjustedViewport = true
        val (cxPan, cyPan) = liveClampPan(panX + dx, panY + dy, zoomScale)
        panX = cxPan
        panY = cyPan
    }

    fun computeEdgeAutoPanTarget(pos: Offset): Pair<Float, Float>? {
        if (zoomScale <= 1.02f) return null
        val cw = videoContainerSize.width.toFloat()
        val ch = videoContainerSize.height.toFloat()
        if (cw <= 0f || ch <= 0f) return null
        fun step(v: Float, size: Float): Float = when {
            v < edgeMarginPx -> edgeMaxStepPx * (1f - v.coerceAtLeast(0f) / edgeMarginPx)
            v > size - edgeMarginPx -> -edgeMaxStepPx * (1f - (size - v).coerceAtLeast(0f) / edgeMarginPx)
            else -> 0f
        }
        val dx = step(pos.x, cw)
        val dy = step(pos.y, ch)
        if (dx == 0f && dy == 0f) return null
        val (nx, ny) = liveClampPan(panX + dx, panY + dy, zoomScale)
        if (nx == panX && ny == panY) return null
        return nx to ny
    }

    /**
     * While selecting with a finger near the screen edge, slides the zoomed picture that way so
     * the selection can go past what is visible. True when the picture moved.
     */
    fun edgeAutoPan(pos: Offset): Boolean {
        val (nx, ny) = computeEdgeAutoPanTarget(pos) ?: return false
        userAdjustedViewport = true
        panX = nx
        panY = ny
        return true
    }

    val currentToggleKeyboard by rememberUpdatedState {
        if (laptopSplitActive && laptopDeckMode == LaptopDeckMode.FullTrackpad) {
            laptopDeckMode = LaptopDeckMode.KeyboardAndTrackpad
            LaptopDeckPrefs.saveMode(morphCtx, LaptopDeckMode.KeyboardAndTrackpad)
        } else if (!laptopSplitActive) {
            toggleKeyboard()
        }
    }
    val gestureBridge = remember(scope, density, haptics, doubleTapMaxDistPx, pinchSlopPx, hostCursor) {
        FullscreenGestureBridge(
            scope = scope,
            density = density,
            haptics = haptics,
            doubleTapMaxDistPx = doubleTapMaxDistPx,
            pinchSlopPx = pinchSlopPx,
            hostCursor = hostCursor,
            currentState = { currentState },
            currentMenuExpanded = { currentMenuExpanded },
            onMenuExpandedChange = { currentOnMenuExpandedChange(it) },
            onExternalMouseActiveChange = { externalMouseActive = it },
            onCapsuleDimmed = { capsuleDimmed = true },
            onDismissDraftIme = {
                if (morphImeMode == MorphImeMode.Draft) {
                    morphImeMode = MorphImeMode.None
                    focusManager.clearFocus()
                    keyboardController?.hide()
                }
            },
            onUserAdjustedViewport = { userAdjustedViewport = true },
            cursorNormX = { cursorNormX },
            cursorNormY = { cursorNormY },
            setCursorNorm = { x, y ->
                cursorNormX = x
                cursorNormY = y
            },
            setLastTapNorm = { x, y ->
                lastTapNormX = x
                lastTapNormY = y
            },
            liveStreamToScreen = ::liveStreamToScreen,
            liveMapToStream = ::liveMapToStream,
            applyVentoTrackpadDelta = ::applyVentoTrackpadDelta,
            applyLocalPinchPan = ::applyLocalPinchPan,
            applyLocalPan = ::applyLocalPan,
            computeEdgeAutoPanTarget = ::computeEdgeAutoPanTarget,
            edgeAutoPan = ::edgeAutoPan,
            onCancelScrollFling = ::cancelScrollFling,
            onStartScrollFling = ::startScrollFling,
            onCancelLongPressRing = ::cancelLongPressRing,
            onStartLongPressRing = ::startLongPressRing,
            onDirectHoldArmedPos = { directHoldArmedPos = it },
            onDirectDragPos = { directDragPos = it },
            triggerRipple = ::triggerRipple,
            holdBuzz = ::holdBuzz,
            onMouseMove = { nx, ny -> currentOnMouseMove(nx, ny) },
            onMouseButton = { btn, down -> currentOnMouseButton(btn, down) },
            onPen = { kind, nx, ny, pressure, tiltX, tiltY, flags ->
                currentOnPen(kind, nx, ny, pressure, tiltX, tiltY, flags)
            },
            onWheel = { delta, horiz -> currentOnWheel(delta, horiz) },
            onReleaseModifiers = ::releaseArmedModifiers,
            onToggleKeyboard = { currentToggleKeyboard() },
        )
    }

    val nativeTouchSlopPx = LocalViewConfiguration.current.touchSlop
    val nativeHoldDragSlopPx = with(density) { DIRECT_HOLD_DRAG_SLOP_DP.dp.toPx() }
    val nativeHoldCallbacks = remember(nativeInput) {
        object : NativeTouchHoldCallbacks {
            override fun onLongPressStart(pos: Offset, totalMs: Long) {
                capsuleDimmed = true
                if (morphImeMode == MorphImeMode.Draft) {
                    morphImeMode = MorphImeMode.None
                    focusManager.clearFocus()
                    keyboardController?.hide()
                }
                startLongPressRing(pos, totalMs)
            }
            override fun onLongPressCancel() {
                cancelLongPressRing()
            }
            override fun onHoldArmed(pos: Offset) {
                cancelLongPressRing()
                holdBuzz()
                directHoldArmedPos = pos
            }
            override fun onHoldCleared() {
                directHoldArmedPos = null
            }
            override fun onRightClick(pos: Offset, normX: Float, normY: Float) {
                directHoldArmedPos = null
                triggerRipple(pos, isRight = true)
                cursorNormX = normX
                cursorNormY = normY
                lastTapNormX = normX
                lastTapNormY = normY
                currentOnMouseMove(normX, normY)
                currentOnMouseButton(1, true)
                currentOnMouseButton(1, false)
                releaseArmedModifiers()
            }
        }
    }
    SideEffect {
        nativeInput.touchSlopPx = nativeTouchSlopPx
        nativeInput.holdDragSlopPx = nativeHoldDragSlopPx
        nativeInput.holdCallbacks = nativeHoldCallbacks
    }

    LaunchedEffect(state.remoteRelativeMouse, externalMouseActive, gameMouseAvailable, menuExpanded, gameMouse?.granted) {
        gameMouse?.syncRemote(
            root = hostComposeView,
            remoteActive = state.remoteRelativeMouse,
            externalMouseActive = externalMouseActive,
            available = gameMouseAvailable && !menuExpanded,
        )
    }
    val mouseCursor = gameMouseCursor(
        gameMouse?.armed == true,
        state.remoteRelativeMouse,
        gameMouse?.absoluteFallback == true,
        state.cursorVisible,
    )
    val hiddenMousePointerIcon = remember(context) {
        val nativeIcon = runCatching {
            val emptyBmp = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
            AndroidPointerIcon.create(emptyBmp, 0f, 0f)
        }.getOrElse {
            AndroidPointerIcon.getSystemIcon(context, AndroidPointerIcon.TYPE_NULL)
        }
        PointerIcon(nativeIcon)
    }

    DisposableEffect(externalMouseState) {
        onDispose {
            externalMouseState.releaseAll(currentOnMouseButton)
        }
    }

    var rootSizePx by remember { mutableStateOf(IntSize.Zero) }
    val capCfg = LocalConfiguration.current
    val capLandscape = posture.isLandscape
    val (fallbackScreenW, fallbackScreenH) = remember(context, capCfg.orientation, capCfg.screenWidthDp, capCfg.screenHeightDp) {
        val wm = context.getSystemService(android.view.WindowManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && wm != null) {
            val b = wm.currentWindowMetrics.bounds
            b.width().toFloat() to b.height().toFloat()
        } else {
            val dm = context.resources.displayMetrics
            dm.widthPixels.toFloat() to dm.heightPixels.toFloat()
        }
    }
    val screenW = (if (rootSizePx.width > 0) rootSizePx.width.toFloat() else fallbackScreenW).coerceAtLeast(1f)
    val screenH = (if (rootSizePx.height > 0) rootSizePx.height.toFloat() else fallbackScreenH).coerceAtLeast(1f)
    val cutoutRects = rememberDisplayCutoutRects(rootSizePx)
    val edgePadPx = with(density) { 2.dp.toPx() }
    val topSafePx = computeTopCenterSafePx(
        screenW = screenW,
        cutoutRects = cutoutRects,
        landscape = capLandscape,
        density = density.density,
    )
    val bottomSafePx = with(density) { 4.dp.toPx() }
    val navBottomInsetPx = WindowInsets.navigationBars.getBottom(density)
    val laptopGeo = computeLaptopSplitGeometry(
        screenHeightPx = screenH.roundToInt().coerceAtLeast(1),
        topSafePx = topSafePx.roundToInt(),
        navBottomPx = navBottomInsetPx,
        hingeBreathingGapPx = if (foldCrease.hasFoldFeature && foldCrease.isHorizontal) {
            with(density) { 2.dp.toPx() }.roundToInt()
        } else {
            0
        },
        minPaneHeightPx = with(density) { 140.dp.toPx() }.roundToInt(),
        crease = foldCrease,
    )
    val lowerDeckHeightDp = with(density) { laptopGeo.bottomKeyboardHeightPx.toDp().value }
    val laptopHasTrackpad = laptopSplitActive

    val (panelShort1x, panelLong1x) = remember(context, rootSizePx, posture.mode) {
        val wm = context.getSystemService(android.view.WindowManager::class.java)
        val (rawW, rawH) = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && wm != null) {
            val b = wm.maximumWindowMetrics.bounds
            b.width() to b.height()
        } else {
            val dm = context.resources.displayMetrics
            dm.widthPixels to dm.heightPixels
        }
        val effW = if (rawW > 0) rawW else rootSizePx.width
        val effH = if (rawH > 0) rawH else rootSizePx.height
        val s1 = (minOf(effW, effH) and 1.inv()).coerceIn(720, 4320)
        val l1 = (maxOf(effW, effH) and 1.inv()).coerceIn(1280, 7680)
        s1 to l1
    }

    LaunchedEffect(state.sessionPhase) {
        if (state.sessionPhase != SessionPhase.Connected) {
            lastSentMacResolutionSpec = ""
        }
    }

    // 3-State Automatic Resolution Linkage for macOS Host:
    // 1) 50/50 Split Mode (`laptopSplitActive == true`) -> 1x landscape
    // 2) FoldedPhone (portrait or landscape) -> 1x (never scales cover landscape to 1.5x ant text)
    // 3) UnfoldedPortrait -> 1x portrait
    // 4) UnfoldedLandscape (Pad fullscreen) -> 1.5x landscape HiDPI
    LaunchedEffect(
        state.sessionPhase,
        state.hostMac,
        posture.mode,
        posture.isLandscape,
        laptopSplitActive,
        panelShort1x,
        panelLong1x,
    ) {
        if (state.sessionPhase != SessionPhase.Connected || !state.hostMac) return@LaunchedEffect
        if (panelShort1x <= 0 || panelLong1x <= 0) return@LaunchedEffect
        val resSpec = computeDesiredMacResolutionSpec(
            formMode = posture.mode,
            isLandscape = posture.isLandscape,
            laptopSplitActive = laptopSplitActive,
            panelShortPx = panelShort1x,
            panelLongPx = panelLong1x,
        )
        val alignMask = if (resSpec.scaleMultiplier > 1.0f) 3.inv() else 1.inv()
        val alignedW = (resSpec.widthPx and alignMask).coerceIn(720, 7680)
        val alignedH = (resSpec.heightPx and alignMask).coerceIn(720, 7680)
        val desiredSpec = "${alignedW}x${alignedH}"
        if (desiredSpec != lastSentMacResolutionSpec) {
            // Debounce transient orientation/fold-hinge/size layout settles on fullscreen entry
            // so the Mac virtual display & encoder are reconfigured once instead of 3x back-to-back.
            delay(220L)
            lastSentMacResolutionSpec = desiredSpec
            onSetMonitorDpi("__main_aspect__:$desiredSpec", 200)
        }
    }

    fun enterPortraitFullscreen() {
        manualLaptopOverride = false
        closeAllKeyboardLayers()
        if (state.hostMac && panelShort1x > 0 && panelLong1x > 0) {
            val resSpec = computeDesiredMacResolutionSpec(
                formMode = posture.mode,
                isLandscape = posture.isLandscape,
                laptopSplitActive = false,
                panelShortPx = panelShort1x,
                panelLongPx = panelLong1x,
            )
            val alignMask = if (resSpec.scaleMultiplier > 1.0f) 3.inv() else 1.inv()
            val alignedW = (resSpec.widthPx and alignMask).coerceIn(720, 7680)
            val alignedH = (resSpec.heightPx and alignMask).coerceIn(720, 7680)
            val spec = "${alignedW}x${alignedH}"
            if (spec != lastSentMacResolutionSpec) {
                lastSentMacResolutionSpec = spec
                onSetMonitorDpi("__main_aspect__:$spec", 200)
            }
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(if (laptopSplitActive) Color(0xFF08090C) else Color.Black)
            .onSizeChanged { rootSizePx = it },
    ) {
        // Zone 1 (in Laptop Mode: Top 50% Monitor above the fold; otherwise Fullscreen Edge-to-Edge Canvas)
        val topMonitorShape = RoundedCornerShape(bottomStart = 14.dp, bottomEnd = 14.dp)
        Box(
            modifier = Modifier
                .then(
                    if (laptopSplitActive) {
                        Modifier
                            .align(Alignment.TopCenter)
                            .fillMaxWidth()
                            .height(with(density) { laptopGeo.topMonitorHeightPx.toDp() })
                            .clip(topMonitorShape)
                            .background(Color.Black)
                            .border(0.6.dp, Color(0x1FFFFFFF), topMonitorShape)
                    } else {
                        Modifier.fillMaxSize()
                    },
                )
                .clipToBounds()
                .onSizeChanged { newSize ->
                    videoContainerSize = newSize
                    applyInitialWindowFocus(newSize)
                    if (zoomScale > 1.02f) {
                        val (cx, cy) = clampPanOffset(
                            px = panX,
                            py = panY,
                            scale = zoomScale,
                            cw = newSize.width.toFloat(),
                            ch = newSize.height.toFloat(),
                            sw = state.streamMeta.width,
                            sh = state.streamMeta.height,
                        )
                        panX = cx
                        panY = cy
                    }
                },
        ) {
            VideoSurface(
                streamWidth = state.streamMeta.width,
                streamHeight = state.streamMeta.height,
                onSurfaceReady = onSurfaceReady,
                onSurfaceDestroyed = onSurfaceDestroyed,
                zoomScale = zoomScale,
                panX = panX,
                panY = liveEffectivePanY(),
                cornerRadius = 0.dp,
                hideSystemPointer = true,
                modifier = Modifier.fillMaxSize(),
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .pointerHoverIcon(
                        if (mouseCursor == GameMouseCursor.NATIVE) PointerIcon.Default else hiddenMousePointerIcon,
                        overrideDescendants = true,
                    )
                    .externalMousePointerInput(externalMouseState, gameMouse, gestureBridge)
                    .then(
                        if (nativeInteractive) {
                            Modifier.pointerInteropFilter { ev ->
                                nativeInput.motion(ev, ::liveMapToStream)
                            }
                        } else {
                            Modifier
                        },
                    )
                    .trackpadGestureInput(
                        allowDirectMultiTouch = true,
                        bridge = gestureBridge,
                    ),
            )
            FullscreenCursorOverlay(
                mouseCursor = mouseCursor,
                state = state,
                externalMouseActive = externalMouseActive,
                hostCursor = hostCursor,
                hostCursorVisible = hostCursorVisible,
                videoContainerSize = videoContainerSize,
                zoomScale = zoomScale,
                cursorNormX = { cursorNormX },
                cursorNormY = { cursorNormY },
                liveStreamToScreen = ::liveStreamToScreen,
                forceLocalCursor = laptopHasTrackpad,
            )
            FullscreenTapRippleOverlay(
                tapPos = tapPos,
                tapIsRight = tapIsRight,
                rippleProgress = rippleProgress,
                longPressAnchor = longPressAnchor,
                longPressProgress = longPressProgress,
                directHoldArmedPos = directHoldArmedPos,
                directDragPos = directDragPos,
            )

            val lockNoticeSpec = resolveLockNoticeSpec(
                hintCode = state.hintCode,
                hostMac = state.hostMac,
                hasFirstFrame = state.hasFirstFrame,
                strings = s,
            )
            val lockNoticeVisible = lockNoticeSpec != null &&
                !menuExpanded &&
                !isBlockingHint(state.hintCode, state.hostMac, state.hasFirstFrame)
            val topSafeDp = with(density) { topSafePx.toDp() }
            LockScreenGlassNoticeOverlay(
                spec = lockNoticeSpec,
                visible = lockNoticeVisible,
                compact = false,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .then(
                        if (laptopSplitActive) {
                            Modifier
                                .windowInsetsPadding(WindowInsets.displayCutout.only(WindowInsetsSides.Top))
                                .padding(top = 8.dp, start = 14.dp, end = 14.dp)
                        } else {
                            Modifier.padding(top = topSafeDp + 54.dp, start = 14.dp, end = 14.dp)
                        },
                    ),
            )

            val showConnectingOverlay = state.hintCode == 0 && (
                state.sessionPhase == SessionPhase.Connecting ||
                    state.sessionPhase == SessionPhase.WaitingConsent ||
                    (state.sessionPhase == SessionPhase.Connected && !state.hasFirstFrame)
                )
            if (showConnectingOverlay) {
                val statusText = when (state.sessionPhase) {
                    SessionPhase.WaitingConsent -> s.hubWaitingConsent
                    SessionPhase.Connected -> s.hubLoadingFrame
                    else -> state.sessionMessage.ifBlank { s.hubConnecting }
                }
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color(0xD90B0C10)),
                    contentAlignment = Alignment.Center,
                ) {
                    FloatingGlass(
                        cornerRadius = 24.dp,
                        darkOverlay = true,
                        elevation = 16.dp,
                        modifier = Modifier
                            .padding(horizontal = 24.dp)
                            .widthIn(min = 220.dp, max = 340.dp),
                    ) {
                        androidx.compose.foundation.layout.Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 22.dp, vertical = 20.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(12.dp),
                        ) {
                            Text(
                                text = state.activeDevice?.name.orEmpty(),
                                color = Color.White,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                            )
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(14.dp),
                                    strokeWidth = 1.8.dp,
                                    color = Color(0xCCFFFFFF),
                                )
                                Text(
                                    text = statusText,
                                    color = Color(0xB3EBEBF5),
                                    fontSize = 13.sp,
                                    textAlign = TextAlign.Center,
                                )
                            }
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(Color(0x22FFFFFF))
                                    .liquidPress(pressedScale = 0.94f) { onReturnToHub() }
                                    .padding(horizontal = 16.dp, vertical = 8.dp),
                            ) {
                                Text(
                                    text = s.fsConnectingBackHub,
                                    color = Color.White,
                                    fontSize = 12.5.sp,
                                    fontWeight = FontWeight.Medium,
                                )
                            }
                        }
                    }
                }
            }

            if (state.hintCode == HINT_NO_DISPLAY) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color(0xCC0B0C10)),
                    contentAlignment = Alignment.Center,
                ) {
                    if (state.hostMac) {
                        MacNoDisplayHintContent(compact = false)
                    } else {
                        NoDisplayHintContent(
                            vdriverStatus = state.vdriverStatus,
                            vdriverError = state.vdriverError,
                            compact = false,
                            onInstallDriver = onInstallVirtualDisplayDriver,
                            onOpenCreate = onOpenCreateVirtualDisplay,
                        )
                    }
                }
            } else if (state.hintCode == HINT_RDP || state.hintCode == HINT_MAC_PERMISSION) {
                val fallbackHint = if (state.hintCode == HINT_MAC_PERMISSION) {
                    s.fsHintMacPermFallback
                } else {
                    s.fsHintRdpFallback
                }
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color(0xCC0B0C10)),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = state.hintMessage.ifBlank { fallbackHint },
                        color = Color(0xFFFFC865),
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .widthIn(max = 420.dp)
                            .padding(horizontal = 24.dp),
                    )
                }
            }
        }

        // Optional lightweight live FPS + RTT HUD badge in Fullscreen (never intercepts touch)
        if (state.quality.showStatsHud) {
            StatsHudBadge(liveStats, Modifier.align(Alignment.TopStart))
        }

        // Virtual Gamepad overlay: sits ABOVE the remote video canvas so lockTouch / pureGamepadMode
        // shields & black OLED backdrop cover only the video canvas, and BELOW the floating capsule /
        // Control Center so controls are never blocked or hidden.
        AnimatedVisibility(
            visible = state.virtualGamepadOpen && !menuExpanded && !state.hostMac,
            enter = fadeIn(tween(160)),
            exit = fadeOut(tween(130)),
            modifier = Modifier.fillMaxSize(),
        ) {
            VirtualGamepadOverlay(
                onStateChange = onVirtualGamepadState,
                editing = gamepadEditing,
                onEditingChange = { gamepadEditing = it },
                layout = gamepadLayout,
                onLayoutChange = { updateGamepadLayout(it) },
            )
        }

        if (gameMouse?.armed == true) {
            FloatingGlass(
                cornerRadius = 999.dp,
                darkOverlay = true,
                elevation = 12.dp,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .navigationBarsPadding()
                    .padding(8.dp)
                    .liquidPress(pressedScale = 0.94f) { gameMouse.releaseByUser() },
            ) {
                Text(
                    text = if (gameMouse.granted) {
                        if (s.isEn) "Release mouse · Esc" else "释放鼠标 · Esc"
                    } else if (s.isEn) "Cancel capture" else "取消捕获",
                    color = Color.White,
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
                )
            }
        }

        // Tap-outside scrim for floating menu (in normal full-canvas mode, sits below the top capsule)
        if (menuExpanded && !laptopSplitActive) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {
                        capsuleDimmed = true
                        onMenuExpandedChange(false)
                    },
            )
        }

        var edgeAutoHide by remember(context) {
            mutableStateOf(CapsuleLayoutStore.isEdgeAutoHide(context))
        }
        var voiceMode by remember(context) {
            mutableStateOf(VoiceInputStore.loadMode(context))
        }
        var voiceExpandTrigger by remember { mutableIntStateOf(voiceExpandNonce) }
        val voiceController = remember(context) {
            VoicePushToTalkController(context.applicationContext)
        }
        DisposableEffect(voiceController) {
            onDispose { voiceController.release() }
        }
        val latestOnShowToastVoice by rememberUpdatedState(onShowToast)
        val latestOnSendTextVoice by rememberUpdatedState(onSendText)
        val latestIsEnVoice by rememberUpdatedState(s.isEn)
        LaunchedEffect(voiceExpandNonce) {
            if (voiceExpandNonce > 0) {
                voiceExpandTrigger += 1
                latestOnShowToastVoice(
                    if (latestIsEnVoice) "Hold the right-edge mic or keyboard mic to speak"
                    else "按住右侧麦克风按钮或键盘栏语音键即可输入",
                )
            }
        }
        val recordPermissionLauncher = rememberLauncherForActivityResult(
            contract = ActivityResultContracts.RequestPermission(),
        ) { granted ->
            voiceExpandTrigger += 1
            if (granted) {
                latestOnShowToastVoice(
                    if (latestIsEnVoice) "Microphone ready — hold the mic button to speak"
                    else "麦克风已授权，按住麦克风按钮即可说话输入",
                )
            } else {
                val act = context as? Activity
                val permanentlyDenied = act != null &&
                    !ActivityCompat.shouldShowRequestPermissionRationale(act, Manifest.permission.RECORD_AUDIO)
                if (permanentlyDenied) {
                    latestOnShowToastVoice(
                        if (latestIsEnVoice) "Enable Microphone permission in App Settings"
                        else "请在系统应用设置中开启麦克风权限",
                    )
                    runCatching {
                        context.startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", context.packageName, null),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                    }
                } else {
                    latestOnShowToastVoice(
                        if (latestIsEnVoice) "Microphone permission is required for voice input"
                        else "需要麦克风权限才能使用语音输入",
                    )
                }
            }
        }
        val fallbackVoiceActivityLauncher = rememberLauncherForActivityResult(
            contract = ActivityResultContracts.StartActivityForResult(),
        ) { res ->
            if (res.resultCode == Activity.RESULT_OK) {
                val spoken = res.data
                    ?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                    ?.firstOrNull()
                    ?.trim()
                    .orEmpty()
                if (spoken.isNotEmpty()) {
                    latestOnSendTextVoice(spoken)
                }
            }
        }
        val launchSystemVoiceActivity: () -> Boolean = {
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                putExtra(
                    RecognizerIntent.EXTRA_PROMPT,
                    if (latestIsEnVoice) "Speak to type on remote computer" else "请说话，识别后自动输入到远程电脑",
                )
            }
            runCatching {
                fallbackVoiceActivityLauncher.launch(intent)
                true
            }.getOrDefault(false)
        }
        val previewMorphBar = menuExpanded && menuPage == ControlCenterPage.KeyboardShortcuts
        val popoverTopPadDpState = remember { mutableStateOf(52.dp) }
        val popoverAnchorXPxState = remember { mutableStateOf<Float?>(null) }
        val fsVm: com.rc.android.state.RcViewModel = androidx.lifecycle.viewmodel.compose.viewModel()

        if (laptopSplitActive) {
            FoldableLaptopLowerDeck(
                state = state,
                isPortrait = !capLandscape,
                zoomScale = zoomScale,
                context = context,
                deckHeightDp = lowerDeckHeightDp,
                deckMode = laptopDeckMode,
                onSelectDeckMode = { nextMode ->
                    if (state.touchMode == TouchMode.Direct && !hostCursorVisible) {
                        cursorNormX = lastTapNormX
                        cursorNormY = lastTapNormY
                        currentOnMouseMove(cursorNormX, cursorNormY)
                    }
                    laptopDeckMode = nextMode
                    LaptopDeckPrefs.saveMode(context, nextMode)
                },
                toolbarExpanded = laptopToolbarExpanded,
                onToggleToolbarExpanded = {
                    val next = !laptopToolbarExpanded
                    laptopToolbarExpanded = next
                    LaptopDeckPrefs.saveToolbarExpanded(context, next)
                },
                voiceController = voiceController,
                voiceMode = voiceMode,
                modStates = modStates,
                draftOpen = laptopDraftOpen,
                onToggleDraft = { laptopDraftOpen = !laptopDraftOpen },
                onDismissDraft = { laptopDraftOpen = false },
                onSendDraft = { text, withEnter -> sendDraftToRemote(text, withEnter) },
                onToggleModifier = { toggleStickyModifier(it) },
                onModifierDown = modMachine::onModifierDown,
                onModifierLongPress = modMachine::onModifierLongPress,
                onModifierUp = modMachine::onModifierUp,
                onKey = { scan -> modMachine.fireKey(scan) },
                onSendEnter = { modMachine.fireKey(Scan.ENTER) },
                onEnterPortraitFullscreen = ::enterPortraitFullscreen,
                orientationLocked = orientationLocked,
                onToggleOrientation = onToggleOrientation,
                onResetZoom = {
                    userAdjustedViewport = true
                    zoomScale = 1f
                    panX = 0f
                    panY = 0f
                },
                onShowAllWindows = {
                    if (state.hostMac) {
                        onTapKey(SCAN_MAC_MISSION_CONTROL)
                    } else {
                        modMachine.fireChord(listOf(Scan.WIN), Scan.TAB)
                    }
                },
                onRequestExitRemote = {
                    disconnectConfirmOpen = true
                },
                onSwitchRemoteIme = {
                    if (state.hostMac) {
                        modMachine.fireChord(listOf(MacScan.CONTROL), Scan.SPACE)
                    } else {
                        modMachine.fireChord(listOf(Scan.WIN), Scan.SPACE)
                    }
                },
                onCopyShortcut = {
                    modMachine.fireChord(listOf(Scan.CTRL), charToScan('c'))
                },
                onPasteShortcut = {
                    modMachine.fireChord(listOf(Scan.CTRL), charToScan('v'))
                },
                onUndoShortcut = {
                    modMachine.fireChord(listOf(Scan.CTRL), charToScan('z'))
                },
                onCycleMonitor = {
                    if (state.monitors.size > 1) {
                        onSelectMonitor((state.currentMonitorIndex + 1) % state.monitors.size)
                    }
                },
                onToggleAudioEnabled = onToggleAudioEnabled,
                onOpenRemoteFiles = {
                    state.activeDevice?.id?.let { fsVm.openRemoteFiles(it) }
                },
                onOpenSettings = {
                    popoverTopPadDpState.value = 18.dp
                    popoverAnchorXPxState.value = screenW
                    openControlCenter(ControlCenterPage.Root)
                },
                onReturnToHub = onReturnToHub,
                onRequestRecordPermission = {
                    recordPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                },
                onLaunchFallbackVoiceActivity = launchSystemVoiceActivity,
                onSendVoiceText = { recognized -> sendDraftToRemote(recognized, false) },
                onShowToast = onShowToast,
                onEnsureCursorReady = { currentOnMouseMove(cursorNormX, cursorNormY) },
                onWheel = { delta, horiz -> currentOnWheel(delta, horiz) },
                onStartScrollFling = ::startScrollFling,
                onCancelScrollFling = ::cancelScrollFling,
                trackpadHapticStrength = (trackpadHapticPct / 100f).coerceIn(0f, 1f),
                trackpadGestureModifier = Modifier.trackpadGestureInput(
                    allowDirectMultiTouch = false,
                    bridge = gestureBridge,
                ),
                modifier = Modifier
                    .offset { IntOffset(0, laptopGeo.seamBottomPx) }
                    .fillMaxWidth()
                    .height(with(density) { laptopGeo.bottomKeyboardHeightPx.toDp() }),
            )
        } else {
            FullscreenCapsuleOverlay(
                state = state,
                screenW = screenW,
                screenH = screenH,
                edgePadPx = edgePadPx,
                topSafePx = topSafePx,
                bottomSafePx = bottomSafePx,
                capsuleAlpha = capsuleAlpha,
                capsuleGrow = capsuleGrow,
                capsuleDimmed = capsuleDimmed,
                edgeAutoHide = edgeAutoHide,
                menuExpanded = menuExpanded,
                menuPage = menuPage,
                inputBarOpen = inputBarOpen,
                previewMorphBar = previewMorphBar,
                zoomScale = zoomScale,
                popoverTopPadDpState = popoverTopPadDpState,
                onTouchCapsule = { lastCapsuleTouchMs = System.currentTimeMillis() },
                onUndimCapsule = {
                    lastCapsuleTouchMs = System.currentTimeMillis()
                    capsuleDimmed = false
                },
                onReturnToHub = onReturnToHub,
                onSetTouchMode = onSetTouchMode,
                onShowToast = onShowToast,
                onResetZoom = {
                    userAdjustedViewport = true
                    zoomScale = 1f
                    panX = 0f
                    panY = 0f
                },
                orientationLocked = orientationLocked,
                onToggleOrientation = onToggleOrientation,
                showLaptopToggle = isFoldableInner,
                laptopSplitActive = laptopSplitActive,
                onToggleLaptopSplit = {
                    manualLaptopOverride = !laptopSplitActive
                },
                onMenuExpandedChange = onMenuExpandedChange,
                onOpenControlCenter = ::openControlCenter,
                compactPhoneLandscape = posture.isCompactPhoneLandscape,
                popoverAnchorXPxState = popoverAnchorXPxState,
            )
        }

        if (menuExpanded && laptopSplitActive) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {
                        capsuleDimmed = true
                        onMenuExpandedChange(false)
                    },
            )
        }

        // Apple Control Center 1+4 Unified Popover Menu (dynamically clears the top capsule or live keyboard preview,
        // widened to 372dp and anchored horizontally to the top capsule / split `⋯` in UnfoldedLandscape Pad mode).
        val ccPopoverPivotX = if (posture.isUnfoldedLandscape && popoverAnchorXPxState.value != null && screenW > 1f) {
            val estPopoverWPx = with(density) {
                resolveControlCenterPopoverWidthDp(posture.mode, screenW / density.density).dp.toPx()
            }
            val estLeftPx = computeControlCenterLeftXPx(
                formMode = posture.mode,
                screenWPx = screenW,
                popoverWPx = estPopoverWPx,
                anchorXPx = popoverAnchorXPxState.value,
                safeEdgePx = with(density) { 12.dp.toPx() },
            )
            ((estLeftPx + estPopoverWPx * 0.5f) / screenW).coerceIn(0.15f, 0.85f)
        } else {
            0.5f
        }
        AnimatedVisibility(
            visible = menuExpanded,
            enter = fadeIn(tween(150)) + scaleIn(
                initialScale = 0.92f,
                transformOrigin = TransformOrigin(ccPopoverPivotX, 0f),
                animationSpec = spring(
                    dampingRatio = Spring.DampingRatioNoBouncy,
                    stiffness = Spring.StiffnessMedium,
                ),
            ),
            exit = fadeOut(tween(120)) + scaleOut(
                targetScale = 0.94f,
                transformOrigin = TransformOrigin(ccPopoverPivotX, 0f),
            ),
            modifier = Modifier
                .align(Alignment.TopStart)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(top = popoverTopPadDpState.value, bottom = 12.dp),
        ) {
            FullscreenControlCenterPopover(
                state = state,
                liveStats = liveStats,
                menuPage = menuPage,
                onCaptureMouse = if (!gameMouseAvailable) null else ({
                    onMenuExpandedChange(false)
                    gameMouse?.start(hostComposeView) {
                        onShowToast(if (s.isEn) "Mouse capture unavailable" else "当前无法捕获鼠标")
                    }
                }),
                onNavigate = { menuPage = it },
                gamepadLayout = gamepadLayout,
                onGamepadLayoutChange = { updateGamepadLayout(it) },
                onSelectMonitor = { idx ->
                    onSelectMonitor(idx)
                },
                onOpenCreateVirtualDisplay = {
                    onMenuExpandedChange(false)
                    onOpenCreateVirtualDisplay()
                },
                onCloseVirtualDisplay = onCloseVirtualDisplay,
                onSetMonitorDpi = onSetMonitorDpi,
                onToggleRememberMonitorDpi = onToggleRememberMonitorDpi,
                onUpdateQuality = onUpdateQuality,
                onToggleAudioEnabled = onToggleAudioEnabled,
                onSetAudioVolume = onSetAudioVolume,
                onToggleHostAudioMute = onToggleHostAudioMute,
                onSetHostAudioVolume = onSetHostAudioVolume,
                onSetAudioLossless = onSetAudioLossless,
                onSetAudioChannels = onSetAudioChannels,
                onToggleVirtualGamepad = { next ->
                    if (next) {
                        closeAllKeyboardLayers()
                    }
                    onToggleVirtualGamepad(next)
                },
                onStartEditGamepadLayout = {
                    if (state.gamepadDriverStatus == GDRIVER_UNKNOWN) {
                        onToggleVirtualGamepad(true)
                    } else {
                        closeAllKeyboardLayers()
                        onMenuExpandedChange(false)
                        onToggleVirtualGamepad(true)
                        gamepadEditing = true
                    }
                },
                onInstallGamepadDriver = onInstallGamepadDriver,
                onTogglePrivacyScreen = onTogglePrivacyScreen,
                onToggleAutoPrivacy = onToggleAutoPrivacy,
                onToggleLockOnDisconnect = onToggleLockOnDisconnect,
                onSendCtrlAltDel = if (state.hostMac) {
                    {
                        // A Mac has no Ctrl+Alt+Del: its counterpart is Force Quit, ⌥⌘Esc (Alt+Ctrl+Esc).
                        onSendKey(MacScan.OPTION, true)
                        onSendKey(MacScan.COMMAND, true)
                        onSendKey(Scan.ESC, true)
                        onSendKey(Scan.ESC, false)
                        onSendKey(MacScan.COMMAND, false)
                        onSendKey(MacScan.OPTION, false)
                        onShowToast(s.fsSentForceQuitMac)
                    }
                } else {
                    {
                        onSendKey(Scan.CTRL, true)
                        onSendKey(Scan.ALT, true)
                        onSendKey(Scan.DELETE, true)
                        onSendKey(Scan.DELETE, false)
                        onSendKey(Scan.ALT, false)
                        onSendKey(Scan.CTRL, false)
                        onShowToast(s.fsSentCtrlAltDel)
                    }
                },
                onDisconnect = {
                    onMenuExpandedChange(false)
                    disconnectConfirmOpen = true
                },
                edgeAutoHide = edgeAutoHide,
                laptopSplitActive = laptopSplitActive,
                onToggleLaptopSplit = { wantSplit ->
                    manualLaptopOverride = wantSplit
                    if (wantSplit) {
                        onMenuExpandedChange(false)
                    }
                },
                onFoldableLaptopAutoChange = onFoldableLaptopAutoChange,
                orientationLocked = orientationLocked,
                onToggleOrientation = onToggleOrientation,
                onOpenRemoteFiles = {
                    onMenuExpandedChange(false)
                    state.activeDevice?.id?.let { fsVm.openRemoteFiles(it) }
                },
                onPinchZoomChange = onPinchZoomChange,
                onNativeMultiTouchChange = onNativeMultiTouchChange,
                onToggleEdgeAutoHide = { next ->
                    edgeAutoHide = next
                    CapsuleLayoutStore.setEdgeAutoHide(context, next)
                },
                morphOrder = morphOrder,
                onMorphOrderChange = { next ->
                    morphOrder = next
                    morphKeys.saveOrder(context, next)
                },
                customMorphKeys = customMorphKeys,
                onAddCustomMorphKey = { created ->
                    val nextCustom = customMorphKeys + created
                    customMorphKeys = nextCustom
                    morphKeys.saveCustomKeys(context, nextCustom)
                    val nextOrder = morphOrder + created.id
                    morphOrder = nextOrder
                    morphKeys.saveOrder(context, nextOrder)
                    onShowToast(if (s.isEn) "Added ${created.labelEn}" else "已添加 ${created.labelEn}")
                },
                onDeleteCustomMorphKey = { id ->
                    val nextCustom = customMorphKeys.filter { it.id != id }
                    customMorphKeys = nextCustom
                    morphKeys.saveCustomKeys(context, nextCustom)
                    if (id in morphOrder) {
                        val nextOrder = morphOrder.filter { it != id }.ifEmpty { morphKeys.defaultIds }
                        morphOrder = nextOrder
                        morphKeys.saveOrder(context, nextOrder)
                    }
                },
                morphWidthPct = morphWidthPct,
                onMorphWidthPctChange = { next ->
                    morphWidthPct = next
                    MorphKeyStore.saveWidthPct(context, next)
                },
                onResetMorphShortcuts = {
                    morphOrder = morphKeys.defaultIds
                    morphKeys.saveOrder(context, morphKeys.defaultIds)
                    morphWidthPct = DEFAULT_MORPH_WIDTH_PCT
                    MorphKeyStore.clearWidthPct(context)
                    MorphKeyStore.clearPos(context, capLandscape)
                    morphPosResetTick++
                    onShowToast(if (s.isEn) "Shortcuts, width & position reset" else "已恢复默认快捷键、宽度与位置")
                },
                onReplayTouchDemo = {
                    onMenuExpandedChange(false)
                    touchTutorialVisible = true
                },
                onResetOnboarding = {
                    OnboardingStore.resetAll(context)
                    wasReconnect = false
                    onboardingResetTick++
                    onShowToast(if (s.isEn) "All tutorials reset" else "已重置全部教学提示")
                },
                onShowToast = onShowToast,
                voiceMode = voiceMode,
                onVoiceModeChange = { nextMode ->
                    voiceMode = nextMode
                    VoiceInputStore.saveMode(context, nextMode)
                },
                onActivateVoiceInput = {
                    onMenuExpandedChange(false)
                    voiceExpandTrigger += 1
                    onShowToast(
                        if (s.isEn) "Hold the right-edge mic or keyboard mic to speak"
                        else "按住右侧麦克风按钮或键盘栏语音键即可说话输入",
                    )
                },
                trackpadHapticPct = trackpadHapticPct,
                onTrackpadHapticPctChange = { nextPct ->
                    val clamped = nextPct.coerceIn(0, 100)
                    trackpadHapticPct = clamped
                    LaptopDeckPrefs.saveTrackpadHapticPct(context, clamped)
                },
                onOpenShortcutBar = {
                    onMenuExpandedChange(false)
                    if (state.virtualGamepadOpen) onToggleVirtualGamepad(false)
                    inputBarOpen = true
                },
                formMode = posture.mode,
                anchorXPx = popoverAnchorXPxState.value,
                showFoldableOptions = isFoldableInner,
            )
        }

        // Left-Thumb Pan Joystick (Trackpad mode only when zoomed in; Direct mode pans directly with 1 finger)
        val isLandscape = posture.isLandscape
        val joySizeDp = if (isLandscape) 100f else 98f
        val wheelBottomPad = when {
            posture.isCompactPhoneLandscape -> 24.dp
            posture.isLandscape -> 32.dp
            else -> 36.dp
        }
        val joySizePx = with(density) { joySizeDp.dp.toPx() }
        val wheelBottomPx = with(density) { wheelBottomPad.toPx() }
        val wheelStartPadDp = with(density) {
            computeHorizontalBandCutoutInsetPx(
                side = DockSide.Left,
                screenW = screenW,
                bandTopPx = (screenH - wheelBottomPx - joySizePx).coerceAtLeast(0f),
                bandBottomPx = screenH,
                cutoutRects = cutoutRects,
                baseMarginPx = 12.dp.toPx(),
                cutoutGapPx = 6.dp.toPx(),
            ).toDp()
        }
        AnimatedVisibility(
            visible = !laptopSplitActive && zoomScale > 1.05f && state.touchMode == TouchMode.Trackpad && !menuExpanded && !state.virtualGamepadOpen && !pcKeyboardOpen && !imeVisible,
            enter = fadeIn(tween(150)) + scaleIn(
                initialScale = 0.82f,
                animationSpec = spring(
                    dampingRatio = Spring.DampingRatioNoBouncy,
                    stiffness = Spring.StiffnessMedium,
                ),
            ),
            exit = fadeOut(tween(120)) + scaleOut(targetScale = 0.84f),
            modifier = Modifier
                .align(Alignment.BottomStart)
                .padding(start = wheelStartPadDp, bottom = wheelBottomPad),
        ) {
            var lastJoyMouseSyncMs by remember { mutableLongStateOf(0L) }
            VirtualPanJoystick(
                outerSizeDp = joySizeDp,
                onPanVelocity = { nx, ny, dtSec ->
                    val cw = videoContainerSize.width.toFloat().coerceAtLeast(1f)
                    val ch = videoContainerSize.height.toFloat().coerceAtLeast(1f)
                    val maxSpeed = maxOf(cw, ch) * 0.92f
                    val dx = -nx * maxSpeed * dtSec
                    val dy = -ny * maxSpeed * dtSec
                    if (dx != 0f || dy != 0f) {
                        userAdjustedViewport = true
                        val prevPanX = panX
                        val prevPanY = panY
                        val (cx, cy) = liveClampPan(prevPanX + dx, prevPanY + dy, zoomScale)
                        panX = cx
                        panY = cy

                        val st = currentState
                        if (st.touchMode == TouchMode.Trackpad) {
                            // The cursor keeps its spot on the phone screen: the PC desktop slides
                            // under it, so it moves across the desktop by the same amount as the view.
                            val nowMs = SystemClock.uptimeMillis()
                            val actualDx = cx - prevPanX
                            val actualDy = cy - prevPanY
                            val (vidW, vidH) = computeVideoRect(cw, ch, st.streamMeta.width, st.streamMeta.height)
                                ?: (cw to ch)
                            val effW = (vidW * zoomScale).coerceAtLeast(1f)
                            val effH = (vidH * zoomScale).coerceAtLeast(1f)
                            val shiftedX = (cursorNormX - actualDx / effW).coerceIn(0f, 1f)
                            val shiftedY = (cursorNormY - actualDy / effH).coerceIn(0f, 1f)
                            cursorNormX = shiftedX
                            cursorNormY = shiftedY
                            if (nowMs - lastJoyMouseSyncMs >= 16L) {
                                currentOnMouseMove(shiftedX, shiftedY)
                                lastJoyMouseSyncMs = nowMs
                            }
                        }
                    }
                },
                onRelease = {
                    if (currentState.touchMode == TouchMode.Trackpad) {
                        // Send the final position that throttling may have skipped.
                        currentOnMouseMove(cursorNormX, cursorNormY)
                    }
                },
            )
        }

        val showGamepadDriverBanner = !menuExpanded &&
            !state.gamepadDriverBannerDismissed &&
            state.gamepadDriverStatus != GDRIVER_UNKNOWN &&
            state.gamepadDriverStatus != GDRIVER_INSTALLED &&
            (state.virtualGamepadOpen ||
                state.physicalGamepadCount > 0 ||
                state.gamepadDriverStatus == GDRIVER_INSTALLING ||
                state.gamepadDriverStatus == GDRIVER_FAILED)
        GamepadDriverBanner(
            visible = showGamepadDriverBanner && !state.hostMac,
            status = state.gamepadDriverStatus,
            error = state.gamepadDriverError,
            onInstall = onInstallGamepadDriver,
            onDismiss = onDismissGamepadDriverBanner,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .displayCutoutPadding()
                .padding(top = (8f + grow(38f, 42f) + 10f).dp, start = 14.dp, end = 14.dp),
        )

        // P3 Morphing Capsule Keyboard (in-place morph from main capsule + independent bottom PC keyboard + customizer)
        val screenHDp = config.screenHeightDp.toFloat()
        val compactKeys = posture.isCompactPhoneLandscape || (!posture.isUnfolded && screenHDp < 480f)
        val isWideMorph = capLandscape || posture.isUnfolded || config.screenWidthDp >= 560
        var morphSavedPos by remember(capLandscape, morphPosResetTick) {
            mutableStateOf(MorphKeyStore.loadPos(context, capLandscape))
        }
        var morphMeasured by remember { mutableStateOf(IntSize.Zero) }
        var morphCoords by remember { mutableStateOf<LayoutCoordinates?>(null) }
        var morphGrabRect by remember { mutableStateOf<Rect?>(null) }
        var morphDraftRect by remember { mutableStateOf<Rect?>(null) }
        var morphKeysRect by remember { mutableStateOf<Rect?>(null) }
        var morphDragging by remember { mutableStateOf(false) }
        var morphDragPos by remember { mutableStateOf(Offset.Zero) }
        LaunchedEffect(morphMeasured) {
            if (morphMeasured.height > 0) morphBarHeightPx = morphMeasured.height
        }

        val morphPadPx = with(density) { 8.dp.toPx() }
        val morphW = morphMeasured.width.toFloat().coerceAtLeast(1f)
        val morphH = morphMeasured.height.toFloat().coerceAtLeast(with(density) { 44.dp.toPx() })
        val botReservedPx = maxOf(
            if (imeVisible) imeBottomPx.toFloat() else 0f,
            if (pcKeyboardOpen) pcKbHeightPx.toFloat() else 0f,
        )

        // Coordinate left + right Android gesture exclusion rects together so neither edge wipes the other.
        var rightDockExclusionRect by remember { mutableStateOf<AndroidRect?>(null) }
        var leftDockExclusionRect by remember { mutableStateOf<AndroidRect?>(null) }
        SideEffect {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val combined = listOfNotNull(rightDockExclusionRect, leftDockExclusionRect)
                if (hostComposeView.systemGestureExclusionRects != combined) {
                    hostComposeView.systemGestureExclusionRects = combined
                }
            }
        }
        DisposableEffect(hostComposeView) {
            onDispose {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    runCatching { hostComposeView.systemGestureExclusionRects = emptyList() }
                }
            }
        }

        // Right-Edge Push-to-Talk Voice + Unified Keyboard Orb + Send/Enter Dock (2D cutout-aware, zero shadow clipping):
        val anyTutorialUp = touchTutorialVisible || kbTutorialVisible || gamepadTutorialVisible
        val compactPhoneKeyboardOrImeOpen = posture.isCompactPhoneLandscape &&
            (pcKeyboardOpen || imeVisible || morphImeMode == MorphImeMode.Direct)
        val systemImeActive = morphImeMode == MorphImeMode.Direct || (morphImeMode == MorphImeMode.Draft && imeShown)
        fun applyKeyboardLayerTransition(next: KeyboardLayerState, requestImePop: Boolean = false) {
            if (next.floatingKeyboardOpen || next.systemImeOpen) {
                onMenuExpandedChange(false)
                if (state.virtualGamepadOpen) onToggleVirtualGamepad(false)
            }
            pcKeyboardOpen = next.floatingKeyboardOpen
            if (next.systemImeOpen) {
                focusManager.clearFocus()
                morphImeMode = MorphImeMode.Direct
                if (requestImePop) {
                    imeEverShownForBar = false
                    directImeRequestNonce++
                }
            } else {
                morphImeMode = MorphImeMode.None
                directImeView?.hideKeyboard()
                focusManager.clearFocus()
                keyboardController?.hide()
            }
        }
        VoiceInputCapsuleOverlay(
            visible = !menuExpanded && !state.virtualGamepadOpen,
            showFloatingTrigger = !laptopSplitActive,
            showKeyboardOrb = !laptopSplitActive,
            showPortraitScrollStrip = !laptopSplitActive && !compactPhoneKeyboardOrImeOpen,
            floatingKeyboardActive = pcKeyboardOpen,
            systemImeActive = systemImeActive,
            onTapKeyboardOrb = {
                val next = resolveKeyboardOrbTapAction(
                    KeyboardLayerState(
                        floatingKeyboardOpen = pcKeyboardOpen,
                        systemImeOpen = systemImeActive,
                    ),
                )
                applyKeyboardLayerTransition(next)
            },
            onCommitFloatingKeyboard = {
                val next = resolveKeyboardOrbCommitAction(
                    KeyboardLayerState(
                        floatingKeyboardOpen = pcKeyboardOpen,
                        systemImeOpen = systemImeActive,
                    ),
                    KeyboardOrbOption.FloatingKeyboard,
                )
                applyKeyboardLayerTransition(next)
            },
            onCommitSystemIme = {
                val next = resolveKeyboardOrbCommitAction(
                    KeyboardLayerState(
                        floatingKeyboardOpen = pcKeyboardOpen,
                        systemImeOpen = systemImeActive,
                    ),
                    KeyboardOrbOption.SystemIme,
                )
                applyKeyboardLayerTransition(next, requestImePop = true)
            },
            onEnsureCursorReady = {
                if (state.touchMode == TouchMode.Direct) {
                    if (!hostCursorVisible) {
                        currentOnMouseMove(lastTapNormX, lastTapNormY)
                    }
                } else {
                    currentOnMouseMove(cursorNormX, cursorNormY)
                }
            },
            onWheel = { delta, horiz -> currentOnWheel(delta, horiz) },
            onStartScrollFling = ::startScrollFling,
            onCancelScrollFling = ::cancelScrollFling,
            controller = voiceController,
            voiceMode = voiceMode,
            hostVoiceMicSupported = state.hostVoiceMicSupported,
            edgeAutoHide = edgeAutoHide,
            tutorialActive = anyTutorialUp,
            expandTrigger = voiceExpandTrigger,
            landscape = capLandscape,
            compactPhoneLandscape = posture.isCompactPhoneLandscape,
            screenW = screenW,
            screenH = screenH,
            topSafePx = topSafePx,
            bottomReservedPx = botReservedPx,
            cutoutRects = cutoutRects,
            onRequestRecordPermission = {
                recordPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
            },
            onLaunchFallbackVoiceActivity = launchSystemVoiceActivity,
            onSendText = { recognized -> sendDraftToRemote(recognized, false) },
            onSendEnter = { modMachine.fireKey(Scan.ENTER) },
            onShowToast = onShowToast,
            onGestureExclusionRectChange = { rightDockExclusionRect = it },
        )
        // Left-edge quick actions mirroring the split deck palm rest (`复制 / 粘贴 / 删除 / 展开所有窗口 / 退出远控`),
        // with symmetric `edgeAutoHide` tuck-to-bezel behavior in portrait & landscape fullscreen.
        val panJoystickUp = zoomScale > 1.05f && state.touchMode == TouchMode.Trackpad && !pcKeyboardOpen && !imeVisible
        LeftQuickActionsOverlay(
            visible = !laptopSplitActive && !menuExpanded && !state.virtualGamepadOpen,
            edgeAutoHide = edgeAutoHide,
            tutorialActive = anyTutorialUp,
            landscape = capLandscape,
            compactPhoneLandscape = posture.isCompactPhoneLandscape,
            screenW = screenW,
            screenH = screenH,
            topSafePx = topSafePx,
            bottomReservedPx = botReservedPx,
            extraBottomOffsetDp = if (panJoystickUp) (joySizeDp + 16f).dp else 0.dp,
            cutoutRects = cutoutRects,
            onCopy = { modMachine.fireChord(listOf(Scan.CTRL), charToScan('c')) },
            onPaste = { modMachine.fireChord(listOf(Scan.CTRL), charToScan('v')) },
            onBackspace = { modMachine.fireKey(Scan.BACKSPACE) },
            onShowAllWindows = {
                if (state.hostMac) {
                    onTapKey(SCAN_MAC_MISSION_CONTROL)
                } else {
                    modMachine.fireChord(listOf(Scan.WIN), Scan.TAB)
                }
            },
            onRequestExitRemote = { disconnectConfirmOpen = true },
            onGestureExclusionRectChange = { leftDockExclusionRect = it },
        )

        val maxMorphX = (screenW - morphW - morphPadPx).coerceAtLeast(morphPadPx)
        val maxMorphY = (screenH - botReservedPx - morphH - morphPadPx).coerceAtLeast(topSafePx)
        val defaultMorphX = ((screenW - morphW) / 2f).coerceIn(morphPadPx, maxMorphX)
        val defaultMorphY = topSafePx
        val baseMorphX = morphSavedPos?.let { (it.x * screenW - morphW / 2f).coerceIn(morphPadPx, maxMorphX) } ?: defaultMorphX
        val baseMorphY = morphSavedPos?.let { (it.y * screenH - morphH / 2f).coerceIn(topSafePx, maxMorphY) } ?: defaultMorphY
        val curMorphX = if (morphDragging) morphDragPos.x else baseMorphX
        val curMorphY = if (morphDragging) morphDragPos.y else baseMorphY
        val latestCurMorphX by rememberUpdatedState(curMorphX)
        val latestCurMorphY by rememberUpdatedState(curMorphY)
        val latestMaxMorphX by rememberUpdatedState(maxMorphX)
        val latestMaxMorphY by rememberUpdatedState(maxMorphY)
        val latestMorphW by rememberUpdatedState(morphW)
        val latestMorphH by rememberUpdatedState(morphH)
        val latestScreenW by rememberUpdatedState(screenW)
        val latestScreenH by rememberUpdatedState(screenH)
        val latestTopSafePx by rememberUpdatedState(topSafePx)
        val latestIsLandscape by rememberUpdatedState(capLandscape)
        val capDragSlopPx = with(density) { 8.dp.toPx() }

        // Fire any of the 43 P3 shortcuts (sticky modifiers, single keys, 2-key or 3-key chords).
        fun hitMorphShortcut(def: MorphShortcutDef) {
            if (def.modifierScan != null) {
                toggleStickyModifier(def.modifierScan)
                return
            }
            if (def.mods.isEmpty()) {
                modMachine.fireKey(def.scan)
            } else {
                modMachine.fireChord(def.mods, def.scan)
            }
        }

        val availableMorphWidthDp = (config.screenWidthDp - 16).coerceAtLeast(240)
        val morphMaxWidthDp = if (isWideMorph) {
            (availableMorphWidthDp * (morphWidthPct / 100f))
                .roundToInt()
                .coerceIn(minOf(360, availableMorphWidthDp), availableMorphWidthDp)
                .dp
        } else {
            availableMorphWidthDp.dp
        }
        val displayMorphX = if (previewMorphBar) defaultMorphX else curMorphX
        val displayMorphY = if (previewMorphBar) topSafePx else curMorphY
        AnimatedVisibility(
            visible = !laptopSplitActive && ((inputBarOpen && !menuExpanded) || previewMorphBar),
            enter = fadeIn(tween(150)) + scaleIn(
                initialScale = 0.88f,
                animationSpec = spring(dampingRatio = 0.78f, stiffness = 520f),
            ),
            exit = fadeOut(tween(100)) + scaleOut(targetScale = 0.90f, animationSpec = tween(100)),
            modifier = Modifier
                .offset { IntOffset(displayMorphX.roundToInt(), displayMorphY.roundToInt()) }
                .alpha(if (previewMorphBar) 0.72f else 1f)
                .widthIn(max = morphMaxWidthDp)
                .onSizeChanged { morphMeasured = it }
                .onGloballyPositioned { morphCoords = it }
                .pointerInput(previewMorphBar) {
                    if (previewMorphBar) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                            down.consume()
                            while (true) {
                                val ev = awaitPointerEvent(PointerEventPass.Initial)
                                ev.changes.forEach { it.consume() }
                                if (ev.changes.none { it.pressed }) break
                            }
                        }
                        return@pointerInput
                    }
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                        val sc = morphCoords?.takeIf { it.isAttached } ?: return@awaitEachGesture
                        val downRoot = sc.localToRoot(down.position)
                        val isGrab = morphGrabRect?.contains(downRoot) == true
                        if (!isGrab) {
                            // Never hijack Draft Box (scroll/paste/select) or shortcut keys (300ms repeat/scroll).
                            if (morphDraftRect?.contains(downRoot) == true) return@awaitEachGesture
                            if (morphKeysRect?.contains(downRoot) == true) return@awaitEachGesture
                        }
                        val pid = down.id
                        var lastRoot = downRoot
                        if (isGrab) {
                            // 0ms instant drag on top grab bar, armed as soon as finger slides > 6dp
                            // (never steals a stationary tap or accidentally hides the IME).
                            val grabSlopPx = with(density) { 6.dp.toPx() }
                            var started = false
                            while (true) {
                                val ev = awaitPointerEvent(PointerEventPass.Initial)
                                val ch = ev.changes.firstOrNull { it.id == pid } ?: break
                                if (!ch.pressed) break
                                val cc = morphCoords?.takeIf { it.isAttached } ?: break
                                lastRoot = cc.localToRoot(ch.position)
                                if ((lastRoot - downRoot).getDistance() >= grabSlopPx) {
                                    ch.consume()
                                    started = true
                                    break
                                }
                            }
                            if (!started) return@awaitEachGesture
                        } else {
                            val aborted = withTimeoutOrNull(200L) {
                                while (true) {
                                    val ev = awaitPointerEvent(PointerEventPass.Initial)
                                    val ch = ev.changes.firstOrNull { it.id == pid } ?: return@withTimeoutOrNull true
                                    if (!ch.pressed) return@withTimeoutOrNull true
                                    val cc = morphCoords?.takeIf { it.isAttached } ?: return@withTimeoutOrNull true
                                    lastRoot = cc.localToRoot(ch.position)
                                    if ((lastRoot - downRoot).getDistance() > capDragSlopPx) return@withTimeoutOrNull true
                                }
                                @Suppress("UNREACHABLE_CODE") true
                            } ?: false
                            if (aborted) return@awaitEachGesture
                        }
                        morphDragging = true
                        morphImeMode = MorphImeMode.None
                        directImeView?.hideKeyboard()
                        focusManager.clearFocus()
                        keyboardController?.hide()
                        val startX = latestCurMorphX
                        val startY = latestCurMorphY
                        val startFinger = lastRoot
                        morphDragPos = Offset(startX, startY)
                        VirtualGamepadHaptics.playKeyHaptic(
                            context = context,
                            role = HapticRole.SHOULDER,
                            strength = 0.5f,
                            style = HapticStyle.CRISP,
                            preview = true,
                        )
                        try {
                            while (true) {
                                val ev = awaitPointerEvent(PointerEventPass.Initial)
                                val ch = ev.changes.firstOrNull { it.id == pid } ?: break
                                ch.consume()
                                if (!ch.pressed) break
                                val cc = morphCoords?.takeIf { it.isAttached } ?: continue
                                val cur = cc.localToRoot(ch.position)
                                val nx = (startX + (cur.x - startFinger.x)).coerceIn(morphPadPx, latestMaxMorphX)
                                val ny = (startY + (cur.y - startFinger.y)).coerceIn(latestTopSafePx, latestMaxMorphY)
                                morphDragPos = Offset(nx, ny)
                            }
                        } finally {
                            val saved = Offset(
                                ((morphDragPos.x + latestMorphW / 2f) / latestScreenW).coerceIn(0.05f, 0.95f),
                                ((morphDragPos.y + latestMorphH / 2f) / latestScreenH).coerceIn(0.05f, 0.95f),
                            )
                            morphSavedPos = saved
                            MorphKeyStore.savePos(context, latestIsLandscape, saved)
                            morphDragging = false
                        }
                    }
                },
        ) {
            MorphKeyboardBar(
                isWide = isWideMorph,
                isPhoneLandscape = posture.isCompactPhoneLandscape,
                isEn = s.isEn,
                draftField = kbDraftField,
                onDraftFieldChange = { kbDraftField = it },
                imeMode = if (previewMorphBar) MorphImeMode.None else morphImeMode,
                dragging = if (previewMorphBar) false else morphDragging,
                shortcutOrder = morphOrder,
                customKeys = customMorphKeys,
                modStates = if (previewMorphBar) emptyMap() else modStates,
                focusRequester = morphFocusRequester,
                onBackToCapsule = {
                    if (previewMorphBar) return@MorphKeyboardBar
                    inputBarOpen = false
                    if (morphImeMode == MorphImeMode.Draft) {
                        morphImeMode = MorphImeMode.None
                        focusManager.clearFocus()
                        keyboardController?.hide()
                    }
                },
                onBackToShortcuts = {
                    // Wide takeover [⚡]: collapse back to shortcut single-row, hide IME, keep draft!
                    morphImeMode = MorphImeMode.None
                    directImeView?.hideKeyboard()
                    focusManager.clearFocus()
                    keyboardController?.hide()
                },
                onFocusDraftInput = {
                    pcKeyboardOpen = false
                    directImeView?.clearFocus()
                    morphImeMode = MorphImeMode.Draft
                    draftTapNonce++
                    forceShowDraftIme()
                },
                onDraftFocusChanged = { focused ->
                    if (focused) {
                        pcKeyboardOpen = false
                        directImeView?.clearFocus()
                        morphImeMode = MorphImeMode.Draft
                        keyboardController?.show()
                    }
                },
                onSendDraft = { text, withEnter ->
                    sendDraftToRemote(text, withEnter)
                },
                onClearDraft = {
                    kbDraftField = TextFieldValue(MORPH_DRAFT_SENTINEL, TextRange(1))
                    if (morphImeMode == MorphImeMode.Draft) {
                        draftTapNonce++
                        forceShowDraftIme()
                    }
                },
                onEmptyBackspace = {
                    onTapKey(Scan.BACKSPACE)
                },
                onHitShortcut = { def -> hitMorphShortcut(def) },
                onModifierDown = modMachine::onModifierDown,
                onModifierLongPress = modMachine::onModifierLongPress,
                onModifierUp = modMachine::onModifierUp,
                onGrabBoundsChanged = { rect -> morphGrabRect = rect },
                onDraftBoxBoundsChanged = { rect -> morphDraftRect = rect },
                onKeysStripBoundsChanged = { rect -> morphKeysRect = rect },
                maxWidthDp = morphMaxWidthDp,
                macHost = state.hostMac,
                voiceButtonContent = if (previewMorphBar) null else ({
                    val slimBar = posture.isCompactPhoneLandscape
                    val rec = voiceController.isRecording
                    FloatingGlassOrb(
                        size = if (slimBar) 20.dp else 24.dp,
                        activeLight = rec,
                        elevation = 0.dp,
                        modifier = Modifier
                            .semantics { contentDescription = if (s.isEn) "Hold to speak" else "按住语音输入" }
                            .voicePushToTalkPointer(
                                context = context,
                                controller = voiceController,
                                voiceMode = voiceMode,
                                hostVoiceMicSupported = state.hostVoiceMicSupported,
                                isEn = s.isEn,
                                onRequestRecordPermission = {
                                    recordPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                },
                                onLaunchFallbackVoiceActivity = launchSystemVoiceActivity,
                                onSendText = { recognized -> sendDraftToRemote(recognized, false) },
                                onShowToast = onShowToast,
                            ),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Mic,
                            contentDescription = null,
                            tint = if (rec) RcInk.onAccent else Color.White,
                            modifier = Modifier.size(if (slimBar) 12.5.dp else 14.5.dp),
                        )
                    }
                }),
            )
        }

        // Module 3: First-open MorphKeyboardBar spotlight tutorial
        LaunchedEffect(inputBarOpen, menuExpanded, imeVisible, touchTutorialVisible, onboardingResetTick) {
            if (inputBarOpen && !menuExpanded && !imeVisible && !touchTutorialVisible && !kbTutorialVisible) {
                if (OnboardingStore.shouldShow(context, OnboardingModule.MorphKeyboard)) {
                    delay(260L)
                    if (inputBarOpen && !menuExpanded && !imeVisible && OnboardingStore.shouldShow(context, OnboardingModule.MorphKeyboard)) {
                        kbTutorialVisible = true
                    }
                }
            }
        }
        // Module 4: First-open Virtual Gamepad teaching overlay
        LaunchedEffect(state.virtualGamepadOpen, menuExpanded, gamepadEditing, touchTutorialVisible, onboardingResetTick) {
            if (state.virtualGamepadOpen && !menuExpanded && !gamepadEditing && !touchTutorialVisible && !gamepadTutorialVisible) {
                if (OnboardingStore.shouldShow(context, OnboardingModule.VirtualGamepad)) {
                    delay(280L)
                    if (state.virtualGamepadOpen && !menuExpanded && !gamepadEditing && OnboardingStore.shouldShow(context, OnboardingModule.VirtualGamepad)) {
                        gamepadTutorialVisible = true
                    }
                }
            }
        }

        val morphBarBottomDp = with(density) { (curMorphY + morphH).toDp() } + 10.dp
        AnimatedVisibility(
            visible = kbTutorialVisible && inputBarOpen && !menuExpanded && !imeVisible,
            enter = fadeIn(tween(180)),
            exit = fadeOut(tween(140)),
            modifier = Modifier.fillMaxSize(),
        ) {
            MorphKeyboardTutorialOverlay(
                isEn = s.isEn,
                barBottomDp = morphBarBottomDp,
                onDismiss = {
                    kbTutorialVisible = false
                    OnboardingStore.markSeen(context, OnboardingModule.MorphKeyboard)
                },
            )
        }

        AnimatedVisibility(
            visible = gamepadTutorialVisible && state.virtualGamepadOpen && !menuExpanded && !gamepadEditing,
            enter = fadeIn(tween(180)),
            exit = fadeOut(tween(140)),
            modifier = Modifier.fillMaxSize(),
        ) {
            VirtualGamepadTutorialOverlay(
                isEn = s.isEn,
                onDismiss = {
                    gamepadTutorialVisible = false
                    OnboardingStore.markSeen(context, OnboardingModule.VirtualGamepad)
                },
            )
        }

        // Module 2: Vivid animated full-screen touch gesture tutorial
        AnimatedVisibility(
            visible = touchTutorialVisible && !menuExpanded,
            enter = fadeIn(tween(200)),
            exit = fadeOut(tween(150)),
            modifier = Modifier.fillMaxSize(),
        ) {
            FullscreenGestureTutorialOverlay(
                initialMode = state.touchMode,
                isEn = s.isEn,
                isLandscape = isLandscape,
                onDismiss = {
                    touchTutorialVisible = false
                    OnboardingStore.markSeen(context, OnboardingModule.FullscreenTouch)
                },
            )
        }

        // Hidden 1dp native IME sink for Direct IME mode (`Aa` button): ONLY mounted when
        // morphImeMode == MorphImeMode.Direct so Draft box & Direct IME are 100% isolated.
        val latestMorphImeMode by rememberUpdatedState(morphImeMode)
        val directImeListener = remember {
            object : RemoteDirectImeView.Listener {
                override fun onCommitText(text: String, withEnter: Boolean) {
                    sendDraftToRemote(text, withEnter)
                }

                override fun onKey(scan: Int) {
                    modMachine.fireKey(scan)
                }

                override fun onModifierChordText(text: String) {
                    sendModifierChordText(text)
                }

                override fun modifierActive(): Boolean = modMachine.hasActiveModifier()

                override fun onFocused() {}
            }
        }
        if (!laptopSplitActive && morphImeMode == MorphImeMode.Direct && !menuExpanded) {
            AndroidView(
                factory = { ctx ->
                    RemoteDirectImeView(ctx).also {
                        it.listener = directImeListener
                        directImeView = it
                    }
                },
                update = { view ->
                    view.listener = directImeListener
                },
                modifier = Modifier.size(1.dp),
            )
            LaunchedEffect(directImeView, directImeRequestNonce) {
                val view = directImeView ?: return@LaunchedEffect
                imeEverShownForBar = false
                view.post { view.showKeyboard() }
                delay(100L)
                if (latestMorphImeMode == MorphImeMode.Direct) {
                    view.showKeyboard()
                }
            }
            DisposableEffect(Unit) {
                onDispose {
                    if (latestMorphImeMode == MorphImeMode.None) {
                        directImeView?.hideKeyboard()
                    }
                    directImeView = null
                }
            }
        }

        // Independent Bottom-Docked PC Full Keyboard (2D bottom-segment cutout avoidance in landscape)
        val kbEstHeightPx = if (pcKbHeightPx > 0) {
            pcKbHeightPx.toFloat()
        } else {
            val estDp = when (posture.mode) {
                MobileFormMode.UnfoldedLandscape -> 290.dp
                MobileFormMode.UnfoldedPortrait -> 276.dp
                MobileFormMode.FoldedPhone -> if (compactKeys) 196.dp else 238.dp
            }
            with(density) { estDp.toPx() }
        }
        val kbLeftPadDp = with(density) {
            computeHorizontalBandCutoutInsetPx(
                side = DockSide.Left,
                screenW = screenW,
                bandTopPx = (screenH - kbEstHeightPx).coerceAtLeast(0f),
                bandBottomPx = screenH,
                cutoutRects = cutoutRects,
                baseMarginPx = 6.dp.toPx(),
                cutoutGapPx = 4.dp.toPx(),
            ).toDp()
        }
        val kbRightPadDp = with(density) {
            computeHorizontalBandCutoutInsetPx(
                side = DockSide.Right,
                screenW = screenW,
                bandTopPx = (screenH - kbEstHeightPx).coerceAtLeast(0f),
                bandBottomPx = screenH,
                cutoutRects = cutoutRects,
                baseMarginPx = 6.dp.toPx(),
                cutoutGapPx = 4.dp.toPx(),
            ).toDp()
        }
        AnimatedVisibility(
            visible = !laptopSplitActive && pcKeyboardOpen && !menuExpanded,
            enter = fadeIn(tween(140)) + slideInVertically(tween(160), initialOffsetY = { it / 2 }),
            exit = fadeOut(tween(90)) + slideOutVertically(tween(110), targetOffsetY = { it / 2 }),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(start = kbLeftPadDp, end = kbRightPadDp, top = 4.dp, bottom = 4.dp)
                .onSizeChanged { pcKbHeightPx = it.height },
        ) {
            RemoteKeyBar(
                compact = compactKeys,
                phoneKeyboardOn = false,
                pcKeyboardOpen = true,
                hasHardwareKeyboard = hasHardwareKeyboard,
                modStates = modStates,
                activeTab = KbTab.Pc,
                suspendDirectIme = true,
                onToggleModifier = { toggleStickyModifier(it) },
                onModifierDown = modMachine::onModifierDown,
                onModifierLongPress = modMachine::onModifierLongPress,
                onModifierUp = modMachine::onModifierUp,
                onKey = { scan ->
                    modMachine.fireKey(scan)
                },
                onChord = { mod, key ->
                    modMachine.fireChord(listOf(mod), key)
                },
                onSendDraft = { text, withEnter ->
                    sendDraftToRemote(text, withEnter)
                },
                onModifierChordText = { text ->
                    sendModifierChordText(text)
                },
                onDraftFocused = {},
                onTogglePhoneKeyboard = {},
                onTogglePcKeyboard = { pcKeyboardOpen = !pcKeyboardOpen },
                onSendKey = onSendKey,
                onCollapse = { pcKeyboardOpen = false },
                onShowToast = onShowToast,
                macHost = state.hostMac,
                formMode = posture.mode,
                voiceKeyContent = { keyH ->
                    val rec = voiceController.isRecording
                    Box(
                        modifier = Modifier
                            .width(28.dp)
                            .height(keyH)
                            .clip(RoundedCornerShape(7.dp))
                            .background(if (rec) RcInk.accent else Color(0x26FFFFFF))
                            .border(0.5.dp, if (rec) Color.White else Color(0x33FFFFFF), RoundedCornerShape(7.dp))
                            .semantics { contentDescription = if (s.isEn) "Hold to speak" else "按住语音输入" }
                            .voicePushToTalkPointer(
                                context = context,
                                controller = voiceController,
                                voiceMode = voiceMode,
                                hostVoiceMicSupported = state.hostVoiceMicSupported,
                                isEn = s.isEn,
                                onRequestRecordPermission = {
                                    recordPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                },
                                onLaunchFallbackVoiceActivity = launchSystemVoiceActivity,
                                onSendText = { recognized -> sendDraftToRemote(recognized, false) },
                                onShowToast = onShowToast,
                            ),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Mic,
                            contentDescription = null,
                            tint = if (rec) RcInk.onAccent else Color.White,
                            modifier = Modifier.size(14.dp),
                        )
                    }
                },
            )
        }

        DisconnectConfirmOverlay(
            visible = disconnectConfirmOpen,
            deviceName = state.activeDevice?.name.orEmpty(),
            isEn = s.isEn,
            onDismiss = { disconnectConfirmOpen = false },
            onConfirmDisconnect = {
                disconnectConfirmOpen = false
                onDisconnect()
            },
        )
    }
}
