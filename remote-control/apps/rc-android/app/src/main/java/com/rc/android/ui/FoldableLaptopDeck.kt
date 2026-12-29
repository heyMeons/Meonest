package com.rc.android.ui

import android.content.Context
import android.os.SystemClock
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Backspace
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.KeyboardReturn
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.automirrored.rounded.VolumeOff
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.outlined.DesktopMac
import androidx.compose.material.icons.outlined.DesktopWindows
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.EditNote
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.OpenInFull
import androidx.compose.material.icons.rounded.PowerSettingsNew
import androidx.compose.material.icons.rounded.ScreenLockRotation
import androidx.compose.material.icons.rounded.ScreenRotation
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PointMode
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.audio.VoiceInputMode
import com.rc.android.audio.VoicePushToTalkController
import com.rc.android.input.HapticRole
import com.rc.android.input.HapticStyle
import com.rc.android.input.VirtualGamepadHaptics
import com.rc.android.model.RcUiState
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Special pseudo-scan code used on the Mac/PC Laptop Deck for the `🌐` Input Source switch key. */
private const val LAPTOP_SCAN_SWITCH_IME = -101

/** Pseudo-scan code intercepted by macOS `Injector::key` to toggle Mission Control ("展开所有窗口"). */
internal const val SCAN_MAC_MISSION_CONTROL = 0xE073

internal object LaptopDeckPrefs {
    private const val PREFS = "rc_foldable_laptop"
    private const val KEY_MODE = "deck_mode_v2"
    private const val KEY_TOOLBAR_EXPANDED = "toolbar_expanded_v1"
    private const val KEY_TRACKPAD_HAPTIC_PCT = "trackpad_haptic_pct_v1"

    fun loadMode(context: Context): LaptopDeckMode =
        LaptopDeckMode.fromPrefKey(
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_MODE, null),
        )

    fun saveMode(context: Context, mode: LaptopDeckMode) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_MODE, mode.prefKey).apply()
    }

    fun loadToolbarExpanded(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_TOOLBAR_EXPANDED, true)

    fun saveToolbarExpanded(context: Context, expanded: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_TOOLBAR_EXPANDED, expanded).apply()
    }

    fun loadTrackpadHapticPct(context: Context): Int =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getInt(KEY_TRACKPAD_HAPTIC_PCT, DEFAULT_TRACKPAD_HAPTIC_PCT)
            .coerceIn(0, 100)

    fun saveTrackpadHapticPct(context: Context, pct: Int) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putInt(KEY_TRACKPAD_HAPTIC_PCT, pct.coerceIn(0, 100)).apply()
    }
}

private data class LaptopKey(
    val label: String,
    val scan: Int,
    val weight: Float = 1f,
    val repeat: Boolean = false,
    val mod: Boolean = false,
    val caps: Boolean = false,
    val isLetter: Boolean = false,
    val shiftLabel: String? = null,
    val accentTint: Boolean = false,
)

private fun laptopLetters(row: String, base: Int): List<LaptopKey> = row.mapIndexed { idx, ch ->
    LaptopKey(
        label = ch.lowercase(),
        scan = base + idx,
        isLetter = true,
        shiftLabel = ch.uppercase(),
    )
}

/** Function-key span revealed in Row 0 when the icon toolbar collapses left (`F1..F12 + ⌦/Del`). */
private val MacFunctionSpanKeys: List<LaptopKey> =
    (1..12).map { LaptopKey("F$it", Scan.f(it)) } +
        LaptopKey("⌦", Scan.DELETE, weight = 1.15f, repeat = true)

private val PcFunctionSpanKeys: List<LaptopKey> =
    (1..12).map { LaptopKey("F$it", Scan.f(it)) } +
        LaptopKey("⌦", Scan.DELETE, weight = 1.15f, repeat = true)

/** 5-row proportional MacBook main keyboard (`Caps` text label, uniform 1:1 row height). */
private val MacLaptopMainRows: List<List<LaptopKey>> = listOf(
    listOf(LaptopKey("`", 0x29, shiftLabel = "~")) +
        "1234567890".mapIndexed { i, c ->
            LaptopKey(c.toString(), 0x02 + i, shiftLabel = ")!@#$%^&*(".let { s -> s[(i + 1) % 10].toString() })
        } +
        listOf(
            LaptopKey("-", 0x0C, shiftLabel = "_"),
            LaptopKey("=", 0x0D, shiftLabel = "+"),
            LaptopKey("⌫", Scan.BACKSPACE, weight = 1.65f, repeat = true),
        ),
    listOf(LaptopKey("tab", Scan.TAB, weight = 1.45f)) +
        laptopLetters("qwertyuiop", 0x10) +
        listOf(
            LaptopKey("[", 0x1A, shiftLabel = "{"),
            LaptopKey("]", 0x1B, shiftLabel = "}"),
            LaptopKey("\\", 0x2B, weight = 1.2f, shiftLabel = "|"),
        ),
    listOf(LaptopKey("Caps", Scan.CAPS, weight = 1.75f, caps = true)) +
        laptopLetters("asdfghjkl", 0x1E) +
        listOf(
            LaptopKey(";", 0x27, shiftLabel = ":"),
            LaptopKey("'", 0x28, shiftLabel = "\""),
            LaptopKey("⏎", Scan.ENTER, weight = 1.95f, accentTint = true),
        ),
    listOf(LaptopKey("⇧", MacScan.SHIFT, weight = 2.25f, mod = true)) +
        laptopLetters("zxcvbnm", 0x2C) +
        listOf(
            LaptopKey(",", 0x33, shiftLabel = "<"),
            LaptopKey(".", 0x34, shiftLabel = ">"),
            LaptopKey("/", 0x35, shiftLabel = "?"),
            LaptopKey("↑", Scan.UP, weight = 1.1f, repeat = true),
            LaptopKey("⇧", MacScan.SHIFT, weight = 1.25f, mod = true),
        ),
    listOf(
        LaptopKey("IME", LAPTOP_SCAN_SWITCH_IME, weight = 1.05f),
        LaptopKey("⌃", MacScan.CONTROL, weight = 1.1f, mod = true),
        LaptopKey("⌥", MacScan.OPTION, weight = 1.1f, mod = true),
        LaptopKey("⌘", MacScan.COMMAND, weight = 1.35f, mod = true),
        LaptopKey("", Scan.SPACE, weight = 4.65f, repeat = true),
        LaptopKey("⌘", MacScan.RIGHT_COMMAND, weight = 1.35f, mod = true),
        LaptopKey("←", Scan.LEFT, weight = 1.0f, repeat = true),
        LaptopKey("↓", Scan.DOWN, weight = 1.0f, repeat = true),
        LaptopKey("→", Scan.RIGHT, weight = 1.0f, repeat = true),
    ),
)

/** 5-row proportional Windows/Linux PC main keyboard (`Caps` text label, uniform 1:1 row height). */
private val PcLaptopMainRows: List<List<LaptopKey>> = listOf(
    listOf(LaptopKey("`", 0x29, shiftLabel = "~")) +
        "1234567890".mapIndexed { i, c ->
            LaptopKey(c.toString(), 0x02 + i, shiftLabel = ")!@#$%^&*(".let { s -> s[(i + 1) % 10].toString() })
        } +
        listOf(
            LaptopKey("-", 0x0C, shiftLabel = "_"),
            LaptopKey("=", 0x0D, shiftLabel = "+"),
            LaptopKey("⌫", Scan.BACKSPACE, weight = 1.65f, repeat = true),
        ),
    listOf(LaptopKey("Tab", Scan.TAB, weight = 1.45f)) +
        laptopLetters("qwertyuiop", 0x10) +
        listOf(
            LaptopKey("[", 0x1A, shiftLabel = "{"),
            LaptopKey("]", 0x1B, shiftLabel = "}"),
            LaptopKey("\\", 0x2B, weight = 1.2f, shiftLabel = "|"),
        ),
    listOf(LaptopKey("Caps", Scan.CAPS, weight = 1.75f, caps = true)) +
        laptopLetters("asdfghjkl", 0x1E) +
        listOf(
            LaptopKey(";", 0x27, shiftLabel = ":"),
            LaptopKey("'", 0x28, shiftLabel = "\""),
            LaptopKey("⏎", Scan.ENTER, weight = 1.95f, accentTint = true),
        ),
    listOf(LaptopKey("⇧", Scan.SHIFT, weight = 2.25f, mod = true)) +
        laptopLetters("zxcvbnm", 0x2C) +
        listOf(
            LaptopKey(",", 0x33, shiftLabel = "<"),
            LaptopKey(".", 0x34, shiftLabel = ">"),
            LaptopKey("/", 0x35, shiftLabel = "?"),
            LaptopKey("↑", Scan.UP, weight = 1.1f, repeat = true),
            LaptopKey("Home", Scan.HOME, weight = 1.25f),
        ),
    listOf(
        LaptopKey("Ctrl", Scan.CTRL, weight = 1.25f, mod = true),
        LaptopKey("Win", Scan.WIN, weight = 1.15f, mod = true),
        LaptopKey("Alt", Scan.ALT, weight = 1.15f, mod = true),
        LaptopKey("", Scan.SPACE, weight = 5.05f, repeat = true),
        LaptopKey("IME", LAPTOP_SCAN_SWITCH_IME, weight = 1.0f),
        LaptopKey("←", Scan.LEFT, weight = 1.0f, repeat = true),
        LaptopKey("↓", Scan.DOWN, weight = 1.0f, repeat = true),
        LaptopKey("→", Scan.RIGHT, weight = 1.0f, repeat = true),
        LaptopKey("End", Scan.END, weight = 1.0f),
    ),
)

/**
 * Unified Lower-Half Foldable Laptop Deck sitting strictly below the physical fold crease:
 * - Row 0 (uniform 1:1 row height): Fixed `[esc]` + `[‹/›]` collapse toggle + Pure-Icon Liquid Glass Toolbar
 *   (or `F1..F12 + ⌦` in-place when collapsed) + Single Top-Right Expand/Collapse Keyboard Toggle Button.
 * - Two modes:
 *   1) [LaptopDeckMode.KeyboardAndTrackpad] (Default): 5-row 1:1 uniform compact keyboard +
 *      expanded equal-margin glowing dot-matrix trackpad + left (`展开所有窗口`, `退出远控`) & right (`🎤`, `⏎`) `FloatingGlassOrb` pairs.
 *   2) [LaptopDeckMode.FullTrackpad]: Keyboard collapsed, full-height centered dot-matrix trackpad + identical left/right orbs.
 */
@Composable
internal fun FoldableLaptopLowerDeck(
    state: RcUiState,
    isPortrait: Boolean,
    zoomScale: Float,
    context: Context,
    deckHeightDp: Float,
    deckMode: LaptopDeckMode,
    onSelectDeckMode: (LaptopDeckMode) -> Unit,
    toolbarExpanded: Boolean,
    onToggleToolbarExpanded: () -> Unit,
    voiceController: VoicePushToTalkController,
    voiceMode: VoiceInputMode,
    modStates: Map<Int, KeyBarModState>,
    draftOpen: Boolean,
    onToggleDraft: () -> Unit,
    onDismissDraft: () -> Unit,
    onSendDraft: (text: String, withEnter: Boolean) -> Unit,
    onToggleModifier: (Int) -> Unit,
    onModifierDown: (Int) -> Long,
    onModifierLongPress: (Int, Long) -> Boolean,
    onModifierUp: (Int, Boolean, Long) -> Unit,
    onKey: (Int) -> Unit,
    onSendEnter: () -> Unit,
    onEnterPortraitFullscreen: () -> Unit,
    orientationLocked: Boolean = false,
    onToggleOrientation: () -> Unit,
    onResetZoom: () -> Unit,
    onShowAllWindows: () -> Unit,
    onRequestExitRemote: () -> Unit,
    onSwitchRemoteIme: () -> Unit,
    onCopyShortcut: () -> Unit,
    onPasteShortcut: () -> Unit,
    onUndoShortcut: () -> Unit,
    onCycleMonitor: () -> Unit,
    onToggleAudioEnabled: () -> Unit,
    onOpenRemoteFiles: () -> Unit = {},
    onOpenSettings: () -> Unit,
    onReturnToHub: () -> Unit,
    onRequestRecordPermission: () -> Unit,
    onLaunchFallbackVoiceActivity: () -> Boolean,
    onSendVoiceText: (String) -> Unit,
    onShowToast: (String) -> Unit,
    onEnsureCursorReady: () -> Unit = {},
    onWheel: (delta: Int, horizontal: Boolean) -> Unit = { _, _ -> },
    onStartScrollFling: (vxUnitsPerSec: Float, vyUnitsPerSec: Float) -> Unit = { _, _ -> },
    onCancelScrollFling: () -> Unit = {},
    trackpadHapticStrength: Float = DEFAULT_TRACKPAD_HAPTIC_PCT / 100f,
    trackpadGestureModifier: Modifier,
    modifier: Modifier = Modifier,
) {
    val s = RcL10n.current
    val isEn = s.isEn
    val effectiveMode = resolveEffectiveLaptopDeckMode(deckMode, deckHeightDp)
    val keyboardExpanded = effectiveMode == LaptopDeckMode.KeyboardAndTrackpad

    val shiftActive = (modStates[Scan.SHIFT] ?: KeyBarModState.Off) != KeyBarModState.Off
    var capsOn by remember { mutableStateOf(false) }
    val mainRows = if (state.hostMac) MacLaptopMainRows else PcLaptopMainRows
    val fnRowKeys = if (state.hostMac) MacFunctionSpanKeys else PcFunctionSpanKeys
    val deckShape = RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp)

    val currentOnKey by rememberUpdatedState(onKey)
    val currentOnSwitchIme by rememberUpdatedState(onSwitchRemoteIme)

    val isRecording = voiceController.isRecording
    var wasRecording by remember { mutableStateOf(false) }
    var readyToSendUntilMs by remember { mutableLongStateOf(0L) }
    var isSendReady by remember { mutableStateOf(false) }

    LaunchedEffect(isRecording) {
        if (isRecording) {
            wasRecording = true
        } else if (wasRecording) {
            wasRecording = false
            readyToSendUntilMs = System.currentTimeMillis() + 6_000L
        }
    }
    LaunchedEffect(readyToSendUntilMs) {
        val now = System.currentTimeMillis()
        if (readyToSendUntilMs > now) {
            isSendReady = true
            delay(readyToSendUntilMs - now)
            if (System.currentTimeMillis() >= readyToSendUntilMs) isSendReady = false
        } else {
            isSendReady = false
        }
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxWidth()
            .clip(deckShape)
            .background(
                Brush.verticalGradient(
                    listOf(Color(0xFF13151B), Color(0xFF0C0D11)),
                ),
            )
            .border(0.75.dp, Color(0x1FFFFFFF), deckShape)
            .pointerInput(Unit) {
                awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() }
            }
            // Lower deck starts at `y = seamBottomPx` (screen midpoint), never at `y = 0`.
            // Do NOT use `.displayCutoutPadding()` here: Compose's unconsumed `displayCutout.top`
            // reports the top-edge selfie punch-hole (~51dp), injecting a dead blank gap above Row 0!
            .windowInsetsPadding(
                WindowInsets.navigationBars.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal),
            )
            .padding(start = 8.dp, end = 8.dp, top = 6.dp, bottom = 5.dp),
    ) {
        val keyGap = 3.5.dp
        val rowGap = 3.dp
        val sectionGap = 4.dp
        val innerW = maxWidth.coerceAtLeast(160.dp)
        val innerH = maxHeight.coerceAtLeast(160.dp)
        // 1:1 letter-key square width (`tab` 1.45 + 10 letters 10.0 + `[` `]` `\` 3.2 = 14.65 units, 13 gaps)
        val unitLetterKeyWidthDp = ((innerW - keyGap * 13) / 14.65f).coerceAtLeast(24.dp)
        // Reserve a 116.dp floor for the lower trackpad on ultra-short landscape splits without
        // flattening true 1:1 square letter keys (`~37–42dp`) in default portrait split!
        val maxAllowedRowHeightDp = ((innerH - sectionGap * 2 - rowGap * 4 - 116.dp) / 6f).coerceAtLeast(28.dp)
        val uniformRowHeightDp = minOf(unitLetterKeyWidthDp, maxAllowedRowHeightDp)

        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(sectionGap),
        ) {
            // Row 0: [esc] + [‹/›] + (Pure-Icon Liquid Glass Toolbar OR F1..F12+⌦) + [Single Collapse/Expand Keyboard Toggle]
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(uniformRowHeightDp.coerceAtLeast(28.dp)),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                // 1. Always-visible `esc` key
                FixedEscKeyCap(
                    label = if (state.hostMac) "esc" else "Esc",
                    onPress = { currentOnKey(Scan.ESC) },
                )

                // 2. Left collapse / expand toggle button (`‹` collapses toolbar left -> exposes F1..F12)
                FloatingGlass(
                    cornerRadius = 8.5.dp,
                    darkOverlay = true,
                    highlighted = !toolbarExpanded,
                    elevation = 4.dp,
                    modifier = Modifier
                        .width(28.dp)
                        .fillMaxHeight()
                        .semantics {
                            contentDescription = if (toolbarExpanded) {
                                if (isEn) "Collapse toolbar to F-keys" else "收起工具栏显示 F 键"
                            } else {
                                if (isEn) "Expand toolbar" else "展开工具栏"
                            }
                        }
                        .liquidPress(pressedScale = 0.92f, onClick = onToggleToolbarExpanded),
                ) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Icon(
                            imageVector = if (toolbarExpanded) {
                                Icons.AutoMirrored.Rounded.KeyboardArrowLeft
                            } else {
                                Icons.AutoMirrored.Rounded.KeyboardArrowRight
                            },
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(15.5.dp),
                        )
                    }
                }

                // 3. Middle Span: Expanded = Hug-Content Pure-Icon Liquid Glass Toolbar; Collapsed = F1..F12 + ⌦
                if (toolbarExpanded) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight(),
                        contentAlignment = Alignment.CenterStart,
                    ) {
                        FloatingGlass(
                            cornerRadius = 9.5.dp,
                            darkOverlay = true,
                            elevation = 6.dp,
                            modifier = Modifier.fillMaxHeight(),
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxHeight()
                                    .horizontalScroll(rememberScrollState())
                                    .padding(horizontal = 4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                // Portrait only: "全屏" switches computer resolution to match phone portrait & closes keyboard.
                                // Landscape omits "全屏" and keeps only "转向" to eliminate redundant overlap.
                                if (isPortrait) {
                                    TouchBarIconAction(
                                        icon = Icons.Rounded.OpenInFull,
                                        contentDescription = if (isEn) "Portrait fullscreen" else "竖屏全屏",
                                        onClick = onEnterPortraitFullscreen,
                                    )
                                }
                                TouchBarIconAction(
                                    icon = if (orientationLocked) Icons.Rounded.ScreenLockRotation else Icons.Rounded.ScreenRotation,
                                    contentDescription = if (orientationLocked) {
                                        if (isEn) "Unlock rotation" else "恢复自动旋转"
                                    } else {
                                        if (isEn) "Lock orientation" else "锁定当前方向"
                                    },
                                    active = orientationLocked,
                                    onClick = onToggleOrientation,
                                )
                                if (zoomScale > 1.02f) {
                                    Box(
                                        modifier = Modifier
                                            .height(23.dp)
                                            .clip(RoundedCornerShape(7.dp))
                                            .background(Color(0x36FFFFFF))
                                            .border(0.6.dp, Color(0x75FFFFFF), RoundedCornerShape(7.dp))
                                            .semantics { contentDescription = if (isEn) "Reset zoom" else "重置缩放" }
                                            .liquidPress(pressedScale = 0.92f, onClick = onResetZoom)
                                            .padding(horizontal = 7.dp),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Text(
                                            text = String.format(java.util.Locale.US, "%.1f×", zoomScale),
                                            color = Color.White,
                                            fontSize = 10.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            style = TextStyle(
                                                fontFeatureSettings = "tnum",
                                                platformStyle = PlatformTextStyle(includeFontPadding = false),
                                            ),
                                        )
                                    }
                                }

                                TouchBarHairline()

                                TouchBarIconAction(
                                    icon = Icons.Rounded.ContentCopy,
                                    contentDescription = if (isEn) "Copy" else "复制",
                                    onClick = onCopyShortcut,
                                )
                                TouchBarIconAction(
                                    icon = Icons.Rounded.ContentPaste,
                                    contentDescription = if (isEn) "Paste" else "粘贴",
                                    onClick = onPasteShortcut,
                                )
                                TouchBarIconAction(
                                    icon = Icons.AutoMirrored.Rounded.Undo,
                                    contentDescription = if (isEn) "Undo" else "撤销",
                                    onClick = onUndoShortcut,
                                )
                                TouchBarIconAction(
                                    icon = Icons.Rounded.EditNote,
                                    contentDescription = if (isEn) "Draft input" else "草稿输入",
                                    active = draftOpen,
                                    onClick = onToggleDraft,
                                )
                                if (state.monitors.size > 1) {
                                    TouchBarIconAction(
                                        icon = if (state.hostMac) Icons.Outlined.DesktopMac else Icons.Outlined.DesktopWindows,
                                        contentDescription = if (isEn) "Switch display" else "切换显示器",
                                        onClick = onCycleMonitor,
                                    )
                                }

                                TouchBarHairline()

                                val audioActive = state.audio.enabled && state.audio.volume > 0
                                TouchBarIconAction(
                                    icon = if (audioActive) {
                                        Icons.AutoMirrored.Rounded.VolumeUp
                                    } else {
                                        Icons.AutoMirrored.Rounded.VolumeOff
                                    },
                                    contentDescription = if (audioActive) {
                                        if (isEn) "Mute remote audio" else "静音电脑同传声音"
                                    } else {
                                        if (isEn) "Unmute remote audio" else "开启电脑同传声音"
                                    },
                                    dimmed = !audioActive,
                                    onClick = onToggleAudioEnabled,
                                )
                                TouchBarIconAction(
                                    icon = Icons.Rounded.FolderOpen,
                                    contentDescription = if (isEn) "Computer files" else "电脑文件",
                                    onClick = onOpenRemoteFiles,
                                )
                                TouchBarIconAction(
                                    icon = Icons.Rounded.GridView,
                                    contentDescription = if (isEn) "Window Hub" else "工作台",
                                    onClick = onReturnToHub,
                                )
                                TouchBarIconAction(
                                    icon = Icons.Rounded.MoreHoriz,
                                    contentDescription = if (isEn) "Control Center" else "控制中心",
                                    onClick = onOpenSettings,
                                )
                            }
                        }
                    }
                } else {
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight(),
                        horizontalArrangement = Arrangement.spacedBy(3.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        fnRowKeys.forEach { key ->
                            LaptopKeyCap(
                                key = key,
                                shift = shiftActive,
                                capsOn = capsOn,
                                modStates = modStates,
                                onToggleModifier = onToggleModifier,
                                onModifierDown = onModifierDown,
                                onModifierLongPress = onModifierLongPress,
                                onModifierUp = onModifierUp,
                                onPress = { currentOnKey(key.scan) },
                            )
                        }
                    }
                }

                // 4. Right Fixed: Single Toggle Button to Collapse / Expand Keyboard (replaces 3-mode tab bar)
                LaptopKeyboardToggleButton(
                    keyboardExpanded = keyboardExpanded,
                    isEn = isEn,
                    onToggle = {
                        VirtualGamepadHaptics.playKeyHaptic(
                            context = context,
                            role = HapticRole.SHOULDER,
                            strength = 0.45f,
                            style = HapticStyle.CRISP,
                            preview = true,
                        )
                        val next = if (keyboardExpanded) {
                            LaptopDeckMode.FullTrackpad
                        } else {
                            LaptopDeckMode.KeyboardAndTrackpad
                        }
                        onSelectDeckMode(next)
                    },
                )
            }

            // Optional inline Liquid Glass Draft strip
            AnimatedVisibility(
                visible = draftOpen,
                enter = expandVertically(tween(150, easing = RcMotion.EaseOut)) + fadeIn(tween(130)),
                exit = shrinkVertically(tween(110, easing = RcMotion.EaseExit)) + fadeOut(tween(90)),
            ) {
                LaptopInlineDraftBar(
                    isEn = isEn,
                    onSend = { text, withEnter -> onSendDraft(text, withEnter) },
                    onClose = onDismissDraft,
                )
            }

            // 5-Row Uniform 1:1 Compact Main Keyboard (collapses smoothly when toggled to FullTrackpad)
            AnimatedVisibility(
                visible = keyboardExpanded,
                enter = expandVertically(tween(210, easing = RcMotion.EaseOut)) + fadeIn(tween(170, easing = RcMotion.EaseOut)),
                exit = shrinkVertically(tween(150, easing = RcMotion.EaseExit)) + fadeOut(tween(115, easing = RcMotion.EaseExit)),
            ) {
                val kbTotalHeight = uniformRowHeightDp * 5 + rowGap * 4
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(kbTotalHeight),
                    verticalArrangement = Arrangement.spacedBy(rowGap),
                ) {
                    mainRows.forEach { rowKeys ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(uniformRowHeightDp),
                            horizontalArrangement = Arrangement.spacedBy(keyGap),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            rowKeys.forEach { key ->
                                LaptopKeyCap(
                                    key = key,
                                    shift = shiftActive,
                                    capsOn = capsOn,
                                    modStates = modStates,
                                    onToggleModifier = onToggleModifier,
                                    onModifierDown = onModifierDown,
                                    onModifierLongPress = onModifierLongPress,
                                    onModifierUp = onModifierUp,
                                    onPress = {
                                        when {
                                            key.scan == LAPTOP_SCAN_SWITCH_IME -> currentOnSwitchIme()
                                            key.caps -> {
                                                capsOn = !capsOn
                                                currentOnKey(Scan.CAPS)
                                            }
                                            else -> currentOnKey(key.scan)
                                        }
                                    },
                                )
                            }
                        }
                    }
                }
            }

            // Palm-Rest Zone: Left Orbs (`展开所有窗口` + `退出远控`) + Expanded Dot-Matrix Trackpad + Right Orbs (`🎤` + `⏎`)
            val isFullTrackpad = !keyboardExpanded
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .padding(top = if (isFullTrackpad) 2.dp else 1.dp),
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                // Left Palm-Rest Flank: [删除 / 展开所有窗口 / 退出远控] (Row 0 toolbar already has Copy & Paste)
                BoxWithConstraints(
                    modifier = Modifier
                        .then(if (isFullTrackpad) Modifier.width(68.dp) else Modifier.weight(1f))
                        .fillMaxHeight()
                        .padding(bottom = if (isFullTrackpad) 16.dp else 2.dp),
                    contentAlignment = if (isFullTrackpad) Alignment.BottomCenter else Alignment.Center,
                ) {
                    val leftLayout = computeLeftQuickOrbLayout(
                        availWidthDp = maxWidth.value,
                        availHeightDp = maxHeight.value,
                        preferredOrbSizeDp = if (isFullTrackpad) 46f else 40f,
                        preferredGapDp = if (isFullTrackpad) 10f else 6f,
                        includeCopyPaste = false,
                    )
                    PalmRestLeftOrbGroup(
                        context = context,
                        isEn = isEn,
                        layout = leftLayout,
                        elevation = 8.dp,
                        includeCopyPaste = false,
                        onBackspace = { currentOnKey(Scan.BACKSPACE) },
                        onShowAllWindows = onShowAllWindows,
                        onRequestExitRemote = onRequestExitRemote,
                    )
                }

                // Center Balanced Rectangular Trackpad:
                // - Equal 4-side margin micro-dot matrix
                // - Press luminescence & decaying silky comet halo trail
                // - Right-edge vertical scroll wheel with graceful EaseExit / EaseOut choreography
                DotMatrixTrackpadSurface(
                    context = context,
                    isEn = isEn,
                    trackpadHapticStrength = trackpadHapticStrength,
                    onEnsureCursorReady = onEnsureCursorReady,
                    onWheel = onWheel,
                    onStartScrollFling = onStartScrollFling,
                    onCancelScrollFling = onCancelScrollFling,
                    trackpadGestureModifier = trackpadGestureModifier,
                    modifier = Modifier
                        .then(
                            if (isFullTrackpad) {
                                Modifier.weight(1f).widthIn(max = 640.dp)
                            } else {
                                Modifier.weight(3.35f).widthIn(max = 480.dp)
                            },
                        )
                        .fillMaxHeight(),
                )

                // Right Palm-Rest Flank: Top [🎤 Hold Voice] + Bottom [⏎ Send/Enter] (unified FloatingGlassOrb)
                Box(
                    modifier = Modifier
                        .then(if (isFullTrackpad) Modifier.width(68.dp) else Modifier.weight(1f))
                        .fillMaxHeight()
                        .padding(bottom = if (isFullTrackpad) 16.dp else 2.dp),
                    contentAlignment = if (isFullTrackpad) Alignment.BottomCenter else Alignment.Center,
                ) {
                    PalmRestRightVoiceOrbPair(
                        context = context,
                        isEn = isEn,
                        compact = !isFullTrackpad,
                        voiceController = voiceController,
                        voiceMode = voiceMode,
                        hostVoiceMicSupported = state.hostVoiceMicSupported,
                        isSendReady = isSendReady,
                        onClearSendReady = { readyToSendUntilMs = 0L },
                        onRequestRecordPermission = onRequestRecordPermission,
                        onLaunchFallbackVoiceActivity = onLaunchFallbackVoiceActivity,
                        onSendVoiceText = onSendVoiceText,
                        onSendEnter = onSendEnter,
                        onShowToast = onShowToast,
                    )
                }
            }
        }
    }
}

/**
 * Secondary confirmation modal rendered in unified Liquid Glass before disconnecting from the remote computer.
 */
@Composable
internal fun DisconnectConfirmOverlay(
    visible: Boolean,
    deviceName: String,
    isEn: Boolean,
    onDismiss: () -> Unit,
    onConfirmDisconnect: () -> Unit,
) {
    AnimatedVisibility(
        visible = visible,
        enter = fadeIn(tween(170, easing = RcMotion.EaseOut)),
        exit = fadeOut(tween(125, easing = RcMotion.EaseExit)),
        modifier = Modifier.fillMaxSize(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color(0x8C06070A))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onDismiss,
                ),
            contentAlignment = Alignment.Center,
        ) {
            AnimatedVisibility(
                visible = visible,
                enter = scaleIn(
                    initialScale = 0.94f,
                    animationSpec = tween(190, easing = RcMotion.EaseOut),
                ) + fadeIn(tween(170, easing = RcMotion.EaseOut)),
                exit = scaleOut(
                    targetScale = 0.96f,
                    animationSpec = tween(125, easing = RcMotion.EaseExit),
                ) + fadeOut(tween(120, easing = RcMotion.EaseExit)),
            ) {
                FloatingGlass(
                    cornerRadius = 22.dp,
                    darkOverlay = true,
                    highlighted = true,
                    elevation = 20.dp,
                    modifier = Modifier
                        .padding(horizontal = 24.dp)
                        .widthIn(min = 260.dp, max = 316.dp)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                        ) {},
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 20.dp, vertical = 18.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Text(
                            text = if (isEn) "Leave Remote Session?" else "退出远控？",
                            color = Color.White,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.SemiBold,
                            textAlign = TextAlign.Center,
                        )
                        if (deviceName.isNotBlank()) {
                            Text(
                                text = if (isEn) {
                                    "Disconnect from $deviceName and return to Devices."
                                } else {
                                    "将断开与「$deviceName」的当前远控连接。"
                                },
                                color = Color(0xB3EBEBF5),
                                fontSize = 12.5.sp,
                                lineHeight = 17.sp,
                                textAlign = TextAlign.Center,
                            )
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = 4.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(38.dp)
                                    .clip(RoundedCornerShape(11.dp))
                                    .background(Color(0x22FFFFFF))
                                    .border(0.65.dp, Color(0x2EFFFFFF), RoundedCornerShape(11.dp))
                                    .liquidPress(pressedScale = 0.95f, onClick = onDismiss),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = if (isEn) "Cancel" else "取消",
                                    color = Color.White,
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.Medium,
                                )
                            }
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(38.dp)
                                    .clip(RoundedCornerShape(11.dp))
                                    .background(Color(0xFFFF453A))
                                    .liquidPress(pressedScale = 0.95f, onClick = onConfirmDisconnect),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = if (isEn) "Leave" else "退出远控",
                                    color = Color.White,
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

private class CachedDotPointsHolder {
    var widthPx: Float = -1f
    var heightPx: Float = -1f
    var points: List<Offset> = emptyList()
}

/**
 * Evaluates a standard CSS `cubic-bezier(x1, y1, x2, y2)` at progress `u` (`0f..1f`),
 * used by our wall-clock `withFrameNanos` scroll-wheel transition so entrance & exit curves
 * always play smoothly at 120Hz even on HyperOS / Android devices with `animator_duration_scale == 0`.
 */
private fun evalCubicBezier(u: Float, x1: Float, y1: Float, x2: Float, y2: Float): Float {
    if (u <= 0f) return 0f
    if (u >= 1f) return 1f
    var lo = 0f
    var hi = 1f
    var s = u
    repeat(8) {
        val inv = 1f - s
        val bx = 3f * inv * inv * s * x1 + 3f * inv * s * s * x2 + s * s * s
        val dx = 3f * inv * inv * x1 + 6f * inv * s * (x2 - x1) + 3f * s * s * (1f - x2)
        if (kotlin.math.abs(bx - u) < 1e-4f) return@repeat
        if (bx < u) lo = s else hi = s
        s = if (dx > 1e-4f) {
            (s - (bx - u) / dx).coerceIn(lo, hi)
        } else {
            (lo + hi) * 0.5f
        }
    }
    val inv = 1f - s
    return (3f * inv * inv * s * y1 + 3f * inv * s * s * y2 + s * s * s).coerceIn(0f, 1f)
}

private fun easeExitBezier(u: Float): Float = evalCubicBezier(u, 0.55f, 0f, 1f, 0.45f)
private fun easeOutBezier(u: Float): Float = evalCubicBezier(u, 0.22f, 1f, 0.36f, 1f)

/**
 * Centered MacBook-proportioned precision trackpad featuring:
 * 1. Strictly equal 4-side margin Cartesian micro-dot matrix (zero static gradient shadow or vignette).
 * 2. Per-dot phosphor luminescence & decaying silky comet halo trail (`tau = 540ms`) + `1:1` dot-ignition granular haptics.
 * 3. Right-edge vertical scroll wheel strip with 2-finger-matched natural page scrolling, direct vibrator haptics,
 *    and graceful asymmetrical `EaseExit` (`220ms` tuck) / `EaseOut` (`80ms` anti-strobe breath + `320ms` unfurl) motion.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
private fun DotMatrixTrackpadSurface(
    context: Context,
    isEn: Boolean,
    trackpadHapticStrength: Float,
    onEnsureCursorReady: () -> Unit,
    onWheel: (delta: Int, horizontal: Boolean) -> Unit,
    onStartScrollFling: (vxUnitsPerSec: Float, vyUnitsPerSec: Float) -> Unit,
    onCancelScrollFling: () -> Unit,
    trackpadGestureModifier: Modifier,
    modifier: Modifier = Modifier,
) {
    val padShape = RoundedCornerShape(16.dp)
    val density = LocalDensity.current
    val currentHapticStrength by rememberUpdatedState(trackpadHapticStrength)
    val currentOnEnsureCursor by rememberUpdatedState(onEnsureCursorReady)
    val currentOnWheel by rememberUpdatedState(onWheel)
    val currentOnStartFling by rememberUpdatedState(onStartScrollFling)
    val currentOnCancelFling by rememberUpdatedState(onCancelScrollFling)

    val wheelMachine = remember { TrackpadVerticalWheelMachine() }
    var wheelState by remember { mutableStateOf(wheelMachine.state) }
    var wheelPhasePx by remember { mutableFloatStateOf(0f) }
    var wheelTouchNormY by remember { mutableFloatStateOf(0.5f) }

    // Wall-clock 120Hz entrance & exit choreography (immune to system `animator_duration_scale == 0`!):
    val isActive = wheelState == TrackpadWheelState.DirectActive
    var wheelReveal by remember { mutableFloatStateOf(1f) }
    var wheelActiveFrac by remember { mutableFloatStateOf(0f) }

    LaunchedEffect(wheelState) {
        val startReveal = wheelReveal
        val startActive = wheelActiveFrac
        val targetReveal = if (wheelState == TrackpadWheelState.AutoHidden) 0f else 1f
        val targetActive = if (wheelState == TrackpadWheelState.DirectActive) 1f else 0f

        val revealDelayMs = if (wheelState == TrackpadWheelState.IdleVisible && startReveal < 0.92f) 80L else 0L
        val revealDurMs = when (wheelState) {
            TrackpadWheelState.AutoHidden -> 220f
            TrackpadWheelState.IdleVisible -> 320f
            TrackpadWheelState.DirectActive -> 150f
        }
        val activeDurMs = if (wheelState == TrackpadWheelState.DirectActive) 140f else 180f
        val useExitCurve = wheelState == TrackpadWheelState.AutoHidden
        val t0 = SystemClock.uptimeMillis()

        while (true) {
            var finished = false
            withFrameNanos {
                val elapsed = (SystemClock.uptimeMillis() - t0).coerceAtLeast(0L)
                val revElapsed = (elapsed - revealDelayMs).coerceAtLeast(0L).toFloat()
                val rawRevU = if (elapsed < revealDelayMs) 0f else (revElapsed / revealDurMs).coerceIn(0f, 1f)
                val easedRev = if (useExitCurve) easeExitBezier(rawRevU) else easeOutBezier(rawRevU)
                wheelReveal = startReveal + (targetReveal - startReveal) * easedRev

                val rawActU = (elapsed.toFloat() / activeDurMs).coerceIn(0f, 1f)
                val easedAct = if (targetActive > startActive) easeOutBezier(rawActU) else easeExitBezier(rawActU)
                wheelActiveFrac = startActive + (targetActive - startActive) * easedAct

                if (rawRevU >= 1f && rawActU >= 1f) {
                    wheelReveal = targetReveal
                    wheelActiveFrac = targetActive
                    finished = true
                }
            }
            if (finished) break
        }
    }

    val retractOffsetPx = with(density) { 26.dp.toPx() }
    val wheelAlpha = wheelReveal.coerceIn(0f, 1f)
    val wheelSlidePx = (1f - wheelAlpha) * retractOffsetPx
    val wheelScaleX = 0.72f + 0.28f * wheelAlpha
    val wheelScaleY = 0.78f + 0.22f * wheelAlpha
    val wheelVisualWidthDp = 15f + 6f * wheelActiveFrac
    val wheelBgColor = lerp(Color(0xDE1C2029), Color(0xF52C3242), wheelActiveFrac)
    val wheelBorderColor = lerp(Color(0x36FFFFFF), Color(0xB3FFFFFF), wheelActiveFrac)
    val wheelThumbAlpha = (0.94f * wheelActiveFrac).coerceIn(0f, 1f)

    val marginPx = with(density) { 12.dp.toPx() }
    val targetStepPx = with(density) { 9.5.dp.toPx() }
    val exciteRadiusPx = with(density) { 27.dp.toPx() }
    val subStepPx = with(density) { 2.6.dp.toPx() }

    // Conflated wakeup channel + monotonic draw tick: zero boolean toggle race, zero idle CPU/GPU cost.
    val dotMatrix = remember { TrackpadPerDotMatrix() }
    val cachedPoints = remember { CachedDotPointsHolder() }
    val glowWakeChannel = remember { Channel<Unit>(Channel.CONFLATED) }
    val glowDrawTick = remember { mutableIntStateOf(0) }

    LaunchedEffect(glowWakeChannel, exciteRadiusPx) {
        while (true) {
            glowWakeChannel.receive()
            var lastFrameMs = SystemClock.uptimeMillis()
            while (true) {
                var keepGoing = false
                withFrameNanos {
                    val now = SystemClock.uptimeMillis()
                    val dt = (now - lastFrameMs).coerceIn(1L, 48L)
                    lastFrameMs = now
                    keepGoing = dotMatrix.stepFrame(
                        dtMs = dt,
                        exciteRadiusPx = exciteRadiusPx,
                    )
                    glowDrawTick.intValue++
                }
                if (!keepGoing) break
            }
        }
    }

    Box(
        modifier = modifier
            .clip(padShape)
            .background(Color(0xFF14161C))
            .border(0.75.dp, Color(0x1FFFFFFF), padShape),
    ) {
        // Layer 0: Equal-margin Cartesian dot-matrix + per-dot phosphor luminescence & decaying comet halo trail
        Canvas(modifier = Modifier.fillMaxSize()) {
            // Unconditional draw-phase subscription on line 1 so Compose never drops frame invalidations!
            val drawTick = glowDrawTick.intValue
            if (drawTick < 0) return@Canvas

            val w = size.width
            val h = size.height
            if (w <= 8f || h <= 8f) return@Canvas

            val spec = dotMatrix.ensureGrid(
                wPx = w,
                hPx = h,
                marginPx = marginPx,
                targetStepPx = targetStepPx,
            )
            if (cachedPoints.widthPx != w || cachedPoints.heightPx != h) {
                val pts = ArrayList<Offset>(spec.rows * spec.cols)
                for (r in 0 until spec.rows) {
                    val y = spec.firstYPx + r * spec.stepYPx
                    for (c in 0 until spec.cols) {
                        pts.add(Offset(spec.firstXPx + c * spec.stepXPx, y))
                    }
                }
                cachedPoints.widthPx = w
                cachedPoints.heightPx = h
                cachedPoints.points = pts
            }

            val dotBaseRadius = 1.05.dp.toPx()
            if (cachedPoints.points.isNotEmpty()) {
                drawPoints(
                    points = cachedPoints.points,
                    pointMode = PointMode.Points,
                    color = Color.White.copy(alpha = 0.105f),
                    strokeWidth = dotBaseRadius * 2f,
                    cap = StrokeCap.Round,
                )
            }

            // 1) Sub-surface optical diffusion aura under active touch points
            val activePts = dotMatrix.activePointerPositions()
            if (activePts.isNotEmpty()) {
                val bloomR = 38.dp.toPx()
                for ((px, py) in activePts) {
                    val p = Offset(px, py)
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(
                                Color(0xFFD6E6FF).copy(alpha = 0.115f),
                                Color(0xFFD6E6FF).copy(alpha = 0.038f),
                                Color.Transparent,
                            ),
                            center = p,
                            radius = bloomR,
                        ),
                        radius = bloomR,
                        center = p,
                    )
                }
            }

            // 2) Per-dot meteor luminescence: wide glowing head tapering into a thin, shrinking tail
            val energies = dotMatrix.energies
            val cols = spec.cols
            if (cols <= 0 || energies.isEmpty()) return@Canvas

            val haloExtraR = 7.2.dp.toPx()
            val coronaExtraR = 3.0.dp.toPx()
            val coreExtraR = 0.90.dp.toPx()

            for (idx in energies.indices) {
                val e = energies[idx]
                if (e <= 0.012f) continue
                val r = idx / cols
                val c = idx - r * cols
                val center = Offset(
                    spec.firstXPx + c * spec.stepXPx,
                    spec.firstYPx + r * spec.stepYPx,
                )
                // Halo & corona radii scale >linearly (`e^1.15` / `e^1.05`) so initial head (`e=1`) keeps
                // full lush width while fading tail dots physically shrink into fine pinpoints as they vanish!
                drawCircle(
                    color = Color(0xFFD4E5FF).copy(alpha = (0.34f * e.pow(1.05f)).coerceIn(0f, 0.36f)),
                    radius = dotBaseRadius + haloExtraR * e.pow(1.15f),
                    center = center,
                )
                drawCircle(
                    color = Color(0xFFECF3FF).copy(alpha = (0.56f * e.pow(1.02f)).coerceIn(0f, 0.58f)),
                    radius = dotBaseRadius + coronaExtraR * e.pow(1.08f),
                    center = center,
                )
                drawCircle(
                    color = Color.White.copy(alpha = (0.95f * e.pow(0.85f)).coerceIn(0f, 0.98f)),
                    radius = dotBaseRadius + coreExtraR * e,
                    center = center,
                )
            }
        }

        // Layer 1 (Bottom Interactive Sibling): Main trackpad gesture surface.
        // Non-wheel touches auto-hide the right-edge scroll wheel, excite the per-dot comet trail,
        // and fire 1:1 dot-bound granular haptics whenever new matrix dots light up.
        val wheelZoneWidthPx = with(density) { 42.dp.toPx() }
        Box(
            modifier = Modifier
                .fillMaxSize()
                .semantics {
                    contentDescription = if (isEn) "Precision Trackpad" else "触控板"
                }
                .pointerInput(Unit) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                        val padW = size.width.toFloat()
                        val padH = size.height.toFloat()
                        val hitWheelWhileVisible = wheelMachine.state != TrackpadWheelState.AutoHidden &&
                            wheelMachine.isPointInWheelZone(
                                xPx = down.position.x,
                                yPx = down.position.y,
                                padWidthPx = padW,
                                padHeightPx = padH,
                                wheelZoneWidthPx = wheelZoneWidthPx,
                                verticalInsetPx = 0f,
                            )
                        if (down.isConsumed || hitWheelWhileVisible) {
                            return@awaitEachGesture
                        }

                        wheelMachine.onNonWheelTrackpadDown()
                        wheelState = wheelMachine.state
                        if (padW > 8f && padH > 8f) {
                            dotMatrix.ensureGrid(padW, padH, marginPx, targetStepPx)
                        }
                        dotMatrix.onDown(
                            pointerId = down.id.value,
                            xPx = down.position.x,
                            yPx = down.position.y,
                            exciteRadiusPx = exciteRadiusPx,
                        )
                        glowDrawTick.intValue++
                        glowWakeChannel.trySend(Unit)

                        var lastGrainHapticMs = 0L
                        try {
                            do {
                                val ev = awaitPointerEvent(pass = PointerEventPass.Initial)
                                var newlyLitCount = 0
                                for (ch in ev.changes) {
                                    if (ch.pressed) {
                                        for (hist in ch.historical) {
                                            newlyLitCount += dotMatrix.onMove(
                                                pointerId = ch.id.value,
                                                xPx = hist.position.x,
                                                yPx = hist.position.y,
                                                exciteRadiusPx = exciteRadiusPx,
                                                subStepPx = subStepPx,
                                            )
                                        }
                                        newlyLitCount += dotMatrix.onMove(
                                            pointerId = ch.id.value,
                                            xPx = ch.position.x,
                                            yPx = ch.position.y,
                                            exciteRadiusPx = exciteRadiusPx,
                                            subStepPx = subStepPx,
                                        )
                                    } else {
                                        dotMatrix.onUp(ch.id.value)
                                    }
                                }
                                if (newlyLitCount > 0) {
                                    val strength = currentHapticStrength
                                    if (strength > 0.005f) {
                                        val nowMs = SystemClock.uptimeMillis()
                                        if (nowMs - lastGrainHapticMs >= TRACKPAD_GRAIN_MIN_INTERVAL_MS) {
                                            lastGrainHapticMs = nowMs
                                            VirtualGamepadHaptics.playTrackpadDotGrain(context, strength)
                                        }
                                    }
                                }
                                glowDrawTick.intValue++
                                glowWakeChannel.trySend(Unit)
                            } while (ev.changes.any { it.pressed })
                        } finally {
                            dotMatrix.onAllUp()
                            glowDrawTick.intValue++
                            glowWakeChannel.trySend(Unit)
                            wheelMachine.onAllPointersUp()
                            wheelState = wheelMachine.state
                        }
                    }
                }
                .then(trackpadGestureModifier),
        )

        // Layer 2 (Top Interactive Sibling, Rightmost Edge): Vertical Scroll Wheel Strip (`42.dp` comfortable thumb hit zone).
        // Captures touches in `PointerEventPass.Initial` before Layer 1 when visible, and passes straight through when AutoHidden.
        Box(
            contentAlignment = Alignment.CenterEnd,
            modifier = Modifier
                .align(Alignment.CenterEnd)
                .width(42.dp)
                .fillMaxHeight()
                .semantics {
                    contentDescription = if (isEn) "Vertical Scroll Wheel" else "触控滚轮"
                }
                .pointerInput(Unit) {
                    val densityScale = density.density
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                        if (wheelMachine.state == TrackpadWheelState.AutoHidden) {
                            // Let full-width trackpad sweep pass through unimpeded while wheel is tucked.
                            return@awaitEachGesture
                        }
                        down.consume()
                        currentOnCancelFling()
                        currentOnEnsureCursor()

                        val stripH = size.height.toFloat().coerceAtLeast(1f)
                        wheelMachine.onWheelDirectDown(down.position.y, stripH)
                        wheelState = wheelMachine.state
                        wheelTouchNormY = wheelMachine.touchNormY
                        VirtualGamepadHaptics.playKeyHaptic(
                            context = context,
                            role = HapticRole.SHOULDER,
                            strength = 0.56f,
                            style = HapticStyle.CRISP,
                            preview = true,
                        )

                        var prevTimeMs = SystemClock.uptimeMillis()
                        var lastMoveMs = prevTimeMs
                        var lastTickHapticMs = prevTimeMs
                        val pointerId = down.id

                        try {
                            while (true) {
                                val ev = awaitPointerEvent(pass = PointerEventPass.Initial)
                                val change = ev.changes.firstOrNull { it.id == pointerId }
                                    ?: ev.changes.firstOrNull { it.pressed }
                                if (change == null || !change.pressed) {
                                    ev.changes.forEach { it.consume() }
                                    break
                                }

                                // Compute raw delta BEFORE consuming, because `positionChange()` returns 0 once consumed!
                                val dy = change.position.y - change.previousPosition.y
                                val curY = change.position.y
                                ev.changes.forEach { it.consume() }

                                val nowMs = SystemClock.uptimeMillis()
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
                            wheelState = wheelMachine.state
                        }
                    }
                }
                .padding(vertical = 8.dp, horizontal = 5.dp)
                .graphicsLayer {
                    transformOrigin = TransformOrigin(1f, 0.5f)
                    alpha = wheelAlpha
                    translationX = wheelSlidePx
                    scaleX = wheelScaleX
                    scaleY = wheelScaleY
                },
        ) {
            val pillShape = RoundedCornerShape(999.dp)
            Box(
                modifier = Modifier
                    .width(wheelVisualWidthDp.dp)
                    .fillMaxHeight()
                    .clip(pillShape)
                    .background(wheelBgColor)
                    .border(
                        width = if (isActive) 1.dp else 0.75.dp,
                        color = wheelBorderColor,
                        shape = pillShape,
                    ),
            ) {
                // Direct Canvas (never stale-caches `isActive`, `wheelPhasePx`, or `wheelTouchNormY`!)
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val w = size.width
                    val h = size.height
                    val cx = w * 0.5f
                    val tickSpacingPx = 7.5.dp.toPx().coerceAtLeast(5f)
                    val tickHalfW = (w * if (isActive) 0.28f else 0.24f).coerceAtLeast(2f)
                    val tickStroke = (if (isActive) 1.35.dp else 1.1.dp).toPx()
                    val endCapPad = 8.5.dp.toPx()

                    val wrappedOffset = ((wheelPhasePx % tickSpacingPx) + tickSpacingPx) % tickSpacingPx
                    var y = endCapPad + wrappedOffset - tickSpacingPx
                    val baseAlpha = if (isActive) 0.62f else 0.32f
                    while (y <= h - endCapPad) {
                        if (y >= endCapPad) {
                            val edgeDist = minOf(y - endCapPad, (h - endCapPad) - y)
                            val fadeFactor = (edgeDist / (tickSpacingPx * 1.35f)).coerceIn(0.26f, 1f)
                            drawLine(
                                color = Color.White.copy(alpha = baseAlpha * fadeFactor),
                                start = Offset(cx - tickHalfW, y),
                                end = Offset(cx + tickHalfW, y),
                                strokeWidth = tickStroke,
                                cap = StrokeCap.Round,
                            )
                        }
                        y += tickSpacingPx
                    }

                    if (wheelThumbAlpha > 0.01f) {
                        val thumbW = (w - 5.dp.toPx()).coerceAtLeast(4.5f)
                        val thumbH = 22.dp.toPx().coerceAtMost((h - endCapPad * 2f).coerceAtLeast(8f))
                        val thumbRadius = thumbW * 0.5f
                        val minCenterY = endCapPad + thumbH * 0.5f
                        val maxCenterY = (h - endCapPad - thumbH * 0.5f).coerceAtLeast(minCenterY)
                        val thumbCenterY = minCenterY + (maxCenterY - minCenterY) * wheelTouchNormY
                        drawRoundRect(
                            color = Color.White.copy(alpha = wheelThumbAlpha),
                            topLeft = Offset(cx - thumbW * 0.5f, thumbCenterY - thumbH * 0.5f),
                            size = Size(thumbW, thumbH),
                            cornerRadius = CornerRadius(thumbRadius, thumbRadius),
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun PalmRestLeftOrbGroup(
    context: Context,
    isEn: Boolean,
    layout: LeftQuickOrbLayout,
    elevation: Dp = 8.dp,
    includeCopyPaste: Boolean = true,
    onCopy: () -> Unit = {},
    onPaste: () -> Unit = {},
    onBackspace: () -> Unit,
    onShowAllWindows: () -> Unit,
    onRequestExitRemote: () -> Unit,
    onTouchActivity: () -> Unit = {},
    onBackspaceHoldingChange: (Boolean) -> Unit = {},
) {
    val orbSize = layout.orbSizeDp.dp
    val rowGap = layout.rowGapDp.dp
    val colGap = layout.colGapDp.dp
    val iconSize = (layout.orbSizeDp * 0.43f).coerceIn(15f, 20f).dp

    val copyOrb: @Composable () -> Unit = {
        LeftQuickIconOrb(
            context = context,
            orbSize = orbSize,
            elevation = elevation,
            contentDescription = if (isEn) "Copy" else "复制",
            icon = Icons.Rounded.ContentCopy,
            iconSize = iconSize,
            onTouchActivity = onTouchActivity,
            onClick = onCopy,
        )
    }
    val pasteOrb: @Composable () -> Unit = {
        LeftQuickIconOrb(
            context = context,
            orbSize = orbSize,
            elevation = elevation,
            contentDescription = if (isEn) "Paste" else "粘贴",
            icon = Icons.Rounded.ContentPaste,
            iconSize = iconSize,
            onTouchActivity = onTouchActivity,
            onClick = onPaste,
        )
    }
    val backspaceOrb: @Composable () -> Unit = {
        LeftQuickBackspaceOrb(
            context = context,
            orbSize = orbSize,
            elevation = elevation,
            contentDescription = if (isEn) "Delete / Backspace" else "删除",
            iconSize = iconSize,
            onTouchActivity = onTouchActivity,
            onHoldingChange = onBackspaceHoldingChange,
            onBackspace = onBackspace,
        )
    }
    val showAllWindowsOrb: @Composable () -> Unit = {
        FloatingGlassOrb(
            size = orbSize,
            elevation = elevation,
            modifier = Modifier
                .semantics { contentDescription = if (isEn) "Show All Windows" else "展开所有窗口" }
                .liquidPress(
                    pressedScale = 0.92f,
                    onClick = {
                        onTouchActivity()
                        VirtualGamepadHaptics.playKeyHaptic(
                            context = context,
                            role = HapticRole.SHOULDER,
                            strength = 0.5f,
                            style = HapticStyle.CRISP,
                            preview = true,
                        )
                        onShowAllWindows()
                    },
                ),
        ) {
            MissionControlWindowsIcon(
                tint = Color.White,
                modifier = Modifier.size(iconSize),
            )
        }
    }
    val leaveRemoteOrb: @Composable () -> Unit = {
        LeftQuickIconOrb(
            context = context,
            orbSize = orbSize,
            elevation = elevation,
            contentDescription = if (isEn) "Leave Remote Session" else "退出远控",
            icon = Icons.Rounded.PowerSettingsNew,
            iconSize = iconSize,
            tint = Color(0xF0FFFFFF),
            onTouchActivity = onTouchActivity,
            onClick = onRequestExitRemote,
        )
    }

    if (!includeCopyPaste) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(rowGap),
        ) {
            backspaceOrb()
            showAllWindowsOrb()
            leaveRemoteOrb()
        }
    } else if (layout.twoColumns) {
        Row(
            verticalAlignment = Alignment.Top,
            horizontalArrangement = Arrangement.spacedBy(colGap),
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(rowGap),
            ) {
                backspaceOrb()
                showAllWindowsOrb()
                leaveRemoteOrb()
            }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(rowGap),
            ) {
                copyOrb()
                pasteOrb()
            }
        }
    } else {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(rowGap),
        ) {
            copyOrb()
            pasteOrb()
            backspaceOrb()
            showAllWindowsOrb()
            leaveRemoteOrb()
        }
    }
}

@Composable
private fun LeftQuickIconOrb(
    context: Context,
    orbSize: Dp,
    elevation: Dp,
    contentDescription: String,
    icon: ImageVector,
    iconSize: Dp,
    tint: Color = Color.White,
    onTouchActivity: () -> Unit,
    onClick: () -> Unit,
) {
    FloatingGlassOrb(
        size = orbSize,
        elevation = elevation,
        modifier = Modifier
            .semantics { this.contentDescription = contentDescription }
            .liquidPress(
                pressedScale = 0.92f,
                onClick = {
                    onTouchActivity()
                    VirtualGamepadHaptics.playKeyHaptic(
                        context = context,
                        role = HapticRole.SHOULDER,
                        strength = 0.5f,
                        style = HapticStyle.CRISP,
                        preview = true,
                    )
                    onClick()
                },
            ),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(iconSize),
        )
    }
}

@Composable
private fun LeftQuickBackspaceOrb(
    context: Context,
    orbSize: Dp,
    elevation: Dp,
    contentDescription: String,
    iconSize: Dp,
    onTouchActivity: () -> Unit,
    onHoldingChange: (Boolean) -> Unit,
    onBackspace: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var pressed by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.92f else 1f,
        animationSpec = tween(90, easing = RcMotion.EaseOut),
        label = "leftBackspaceOrbScale",
    )
    val latestOnTouchActivity by rememberUpdatedState(onTouchActivity)
    val latestOnHoldingChange by rememberUpdatedState(onHoldingChange)
    val latestOnBackspace by rememberUpdatedState(onBackspace)

    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(orbSize)
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .semantics { this.contentDescription = contentDescription }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    down.consume()
                    pressed = true
                    latestOnHoldingChange(true)
                    latestOnTouchActivity()
                    VirtualGamepadHaptics.playKeyHaptic(
                        context = context,
                        role = HapticRole.SHOULDER,
                        strength = 0.5f,
                        style = HapticStyle.CRISP,
                        preview = true,
                    )
                    latestOnBackspace()
                    val repeatJob = scope.launch {
                        delay(380L)
                        while (true) {
                            latestOnBackspace()
                            VirtualGamepadHaptics.playKeyHaptic(
                                context = context,
                                role = HapticRole.SHOULDER,
                                strength = 0.25f,
                                style = HapticStyle.CRISP,
                                preview = true,
                            )
                            delay(55L)
                        }
                    }
                    try {
                        waitForUpOrCancellation()
                    } finally {
                        repeatJob.cancel()
                        pressed = false
                        latestOnHoldingChange(false)
                        latestOnTouchActivity()
                    }
                }
            },
    ) {
        FloatingGlassOrb(
            size = orbSize,
            highlighted = pressed,
            elevation = elevation,
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Rounded.Backspace,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(iconSize),
            )
        }
    }
}

@Composable
private fun PalmRestRightVoiceOrbPair(
    context: Context,
    isEn: Boolean,
    compact: Boolean,
    voiceController: VoicePushToTalkController,
    voiceMode: VoiceInputMode,
    hostVoiceMicSupported: Boolean,
    isSendReady: Boolean,
    onClearSendReady: () -> Unit,
    onRequestRecordPermission: () -> Unit,
    onLaunchFallbackVoiceActivity: () -> Boolean,
    onSendVoiceText: (String) -> Unit,
    onSendEnter: () -> Unit,
    onShowToast: (String) -> Unit,
) {
    val orbSize = if (compact) 42.dp else 46.dp
    val gap = if (compact) 8.dp else 10.dp
    val isRecording = voiceController.isRecording
    val voiceLevel = voiceController.voiceLevel

    val pressScale by animateFloatAsState(
        targetValue = if (isRecording) 1.07f else 1f,
        animationSpec = spring(dampingRatio = 0.78f, stiffness = 520f),
        label = "palmVoiceScale",
    )
    val pulseLevel by animateFloatAsState(
        targetValue = if (isRecording) voiceLevel.coerceIn(0.06f, 1f) else 0f,
        animationSpec = tween(70),
        label = "palmVoicePulse",
    )
    var sendPressed by remember { mutableStateOf(false) }
    val sendScale by animateFloatAsState(
        targetValue = if (sendPressed) 0.92f else 1f,
        animationSpec = tween(90, easing = RcMotion.EaseOut),
        label = "palmSendScale",
    )

    val latestVoiceMode by rememberUpdatedState(voiceMode)
    val latestSupported by rememberUpdatedState(hostVoiceMicSupported)
    val latestOnReqPerm by rememberUpdatedState(onRequestRecordPermission)
    val latestOnFallback by rememberUpdatedState(onLaunchFallbackVoiceActivity)
    val latestOnSendVoiceText by rememberUpdatedState(onSendVoiceText)
    val latestOnSendEnter by rememberUpdatedState(onSendEnter)
    val latestOnShowToast by rememberUpdatedState(onShowToast)

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(gap),
    ) {
        // Top Orb: Push-to-Talk Voice (`FloatingGlassOrb`)
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(orbSize)
                .semantics { contentDescription = if (isEn) "Hold to speak" else "按住说话" }
                .voicePushToTalkPointer(
                    context = context,
                    controller = voiceController,
                    voiceMode = latestVoiceMode,
                    hostVoiceMicSupported = latestSupported,
                    isEn = isEn,
                    onRequestRecordPermission = { latestOnReqPerm() },
                    onLaunchFallbackVoiceActivity = { latestOnFallback() },
                    onSendText = { latestOnSendVoiceText(it) },
                    onShowToast = { latestOnShowToast(it) },
                )
                .graphicsLayer {
                    scaleX = pressScale
                    scaleY = pressScale
                },
        ) {
            if (isRecording) {
                val haloScale = 1.14f + pulseLevel * 0.22f
                Box(
                    modifier = Modifier
                        .size(orbSize)
                        .graphicsLayer {
                            scaleX = haloScale
                            scaleY = haloScale
                        }
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.16f + pulseLevel * 0.14f))
                        .border(
                            width = 1.dp,
                            color = Color.White.copy(alpha = 0.48f + pulseLevel * 0.28f),
                            shape = CircleShape,
                        ),
                )
            }
            FloatingGlassOrb(
                size = orbSize,
                activeLight = isRecording,
                elevation = if (isRecording) 12.dp else 8.dp,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Mic,
                    contentDescription = null,
                    tint = if (isRecording) Color(0xFF141519) else Color.White,
                    modifier = Modifier.size(if (compact) 19.dp else 20.5.dp),
                )
            }
        }

        // Bottom Orb: Dedicated Send / Enter (`FloatingGlassOrb`)
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(orbSize)
                .graphicsLayer {
                    scaleX = sendScale
                    scaleY = sendScale
                }
                .semantics { contentDescription = if (isEn) "Send / Enter" else "发送回车" }
                .pointerInput(Unit) {
                    awaitEachGesture {
                        awaitFirstDown(requireUnconsumed = false).consume()
                        sendPressed = true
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
                        if (up != null) {
                            onClearSendReady()
                            latestOnSendEnter()
                        }
                    }
                },
        ) {
            FloatingGlassOrb(
                size = orbSize,
                highlighted = sendPressed || isSendReady,
                elevation = 8.dp,
            ) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.KeyboardReturn,
                    contentDescription = null,
                    tint = if (isSendReady) Color.White else Color(0xE6EBEBF5),
                    modifier = Modifier.size(if (compact) 17.5.dp else 19.dp),
                )
            }
        }
    }
}

@Composable
private fun TouchBarHairline() {
    Box(
        modifier = Modifier
            .padding(horizontal = 2.dp)
            .width(0.75.dp)
            .height(14.dp)
            .background(Color(0x28FFFFFF)),
    )
}

@Composable
private fun TouchBarIconAction(
    icon: ImageVector,
    contentDescription: String,
    active: Boolean = false,
    dimmed: Boolean = false,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(7.dp)
    Box(
        modifier = Modifier
            .fillMaxHeight()
            .widthIn(min = 34.dp)
            .semantics { this.contentDescription = contentDescription }
            .liquidPress(pressedScale = 0.90f, onClick = onClick)
            .padding(vertical = 3.dp)
            .clip(shape)
            .background(if (active) Color(0x36FFFFFF) else Color.Transparent)
            .then(
                if (active) {
                    Modifier.border(0.65.dp, Color(0x75FFFFFF), shape)
                } else {
                    Modifier
                },
            ),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = when {
                active -> Color.White
                dimmed -> Color(0x78EBEBF5)
                else -> Color(0xF0FFFFFF)
            },
            modifier = Modifier.size(15.5.dp),
        )
    }
}

@Composable
private fun FixedEscKeyCap(
    label: String,
    onPress: () -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    var pressed by remember { mutableStateOf(false) }
    val currentOnPress by rememberUpdatedState(onPress)
    val shape = RoundedCornerShape(7.5.dp)

    Box(
        modifier = Modifier
            .width(40.dp)
            .fillMaxHeight()
            .shadow(if (pressed) 0.dp else 1.5.dp, shape)
            .clip(shape)
            .background(if (pressed) Color(0xFF343846) else Color(0xFF1D2028))
            .border(0.65.dp, if (pressed) Color(0x66FFFFFF) else Color(0x2BFFFFFF), shape)
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false).consume()
                    pressed = true
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    currentOnPress()
                    try {
                        waitForUpOrCancellation()
                    } finally {
                        pressed = false
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            color = Color.White,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            style = TextStyle(platformStyle = PlatformTextStyle(includeFontPadding = false)),
        )
    }
}

/**
 * Single top-right Liquid Glass button that collapses or expands the 5-row keyboard in place
 * (`KeyboardAndTrackpad` <-> `FullTrackpad`), using the unified [SplitDeckModeIcon].
 */
@Composable
private fun LaptopKeyboardToggleButton(
    keyboardExpanded: Boolean,
    isEn: Boolean,
    onToggle: () -> Unit,
) {
    FloatingGlass(
        cornerRadius = 9.dp,
        darkOverlay = true,
        highlighted = keyboardExpanded,
        elevation = 5.dp,
        modifier = Modifier
            .width(34.dp)
            .fillMaxHeight()
            .semantics {
                contentDescription = if (keyboardExpanded) {
                    if (isEn) "Collapse keyboard" else "收起键盘"
                } else {
                    if (isEn) "Expand keyboard and trackpad" else "展开键盘和触控板"
                }
            }
            .liquidPress(pressedScale = 0.91f, onClick = onToggle),
    ) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            SplitDeckModeIcon(
                tint = if (keyboardExpanded) Color.White else Color(0xC8EBEBF5),
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

/**
 * Crisp vector icon depicting upper mini-keyboard keys + lower mini-trackpad rectangle (`展开/收起键盘和触控板`).
 * Shared between Row-0 top-right toggle and Portrait Fullscreen right-edge expand orb.
 */
@Composable
internal fun SplitDeckModeIcon(
    tint: Color,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier) {
        val w = size.width
        val h = size.height
        val stroke = Stroke(width = 1.35.dp.toPx(), cap = StrokeCap.Round)
        val dotR = 0.9.dp.toPx()
        for (row in 0..1) {
            val y = h * (0.16f + row * 0.17f)
            for (col in 0..3) {
                val x = w * (0.16f + col * 0.226f)
                drawCircle(color = tint, radius = dotR, center = Offset(x, y))
            }
        }
        drawRoundRect(
            color = tint,
            topLeft = Offset(w * 0.18f, h * 0.50f),
            size = Size(w * 0.64f, h * 0.38f),
            cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx()),
            style = stroke,
        )
    }
}

/**
 * Crisp Apple Mission Control / Exposé 3-window overview vector icon ("展开所有窗口").
 */
@Composable
internal fun MissionControlWindowsIcon(
    tint: Color,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier) {
        val w = size.width
        val h = size.height
        val stroke = Stroke(width = 1.35.dp.toPx(), cap = StrokeCap.Round)
        val r = CornerRadius(1.9.dp.toPx(), 1.9.dp.toPx())
        // Top-left primary window card
        drawRoundRect(
            color = tint,
            topLeft = Offset(w * 0.10f, h * 0.15f),
            size = Size(w * 0.44f, h * 0.32f),
            cornerRadius = r,
            style = stroke,
        )
        // Top-right companion window card
        drawRoundRect(
            color = tint,
            topLeft = Offset(w * 0.61f, h * 0.18f),
            size = Size(w * 0.29f, h * 0.27f),
            cornerRadius = r,
            style = stroke,
        )
        // Bottom centered window card
        drawRoundRect(
            color = tint,
            topLeft = Offset(w * 0.23f, h * 0.56f),
            size = Size(w * 0.54f, h * 0.30f),
            cornerRadius = r,
            style = stroke,
        )
    }
}

@Composable
private fun LaptopInlineDraftBar(
    isEn: Boolean,
    onSend: (String, Boolean) -> Unit,
    onClose: () -> Unit,
) {
    var text by remember { mutableStateOf("") }
    val focusRequester = remember { FocusRequester() }
    val kb = LocalSoftwareKeyboardController.current
    LaunchedEffect(Unit) {
        runCatching { focusRequester.requestFocus() }
        kb?.show()
    }
    FloatingGlass(
        cornerRadius = 11.dp,
        darkOverlay = true,
        elevation = 4.dp,
        modifier = Modifier
            .fillMaxWidth()
            .height(33.dp),
    ) {
        Row(
            modifier = Modifier
                .fillMaxSize()
                .padding(start = 10.dp, end = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            Box(
                modifier = Modifier.weight(1f),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (text.isEmpty()) {
                    Text(
                        text = if (isEn) "Type…" else "输入…",
                        color = Color(0x78EBEBF5),
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                BasicTextField(
                    value = text,
                    onValueChange = { text = it },
                    singleLine = true,
                    textStyle = TextStyle(color = Color.White, fontSize = 12.5.sp),
                    cursorBrush = SolidColor(RcInk.accent),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(
                        onSend = {
                            if (text.isNotEmpty()) {
                                onSend(text, false)
                                text = ""
                            }
                        },
                    ),
                    modifier = Modifier
                        .fillMaxWidth()
                        .focusRequester(focusRequester),
                )
            }
            Box(
                modifier = Modifier
                    .size(24.dp)
                    .clip(CircleShape)
                    .background(if (text.isNotEmpty()) Color(0xFFF5F5F7) else Color(0x1FFFFFFF))
                    .semantics { contentDescription = if (isEn) "Send" else "发送" }
                    .clickable(enabled = text.isNotEmpty()) {
                        onSend(text, false)
                        text = ""
                    },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.ArrowUpward,
                    contentDescription = null,
                    tint = if (text.isNotEmpty()) Color(0xFF141519) else Color(0x73FFFFFF),
                    modifier = Modifier.size(14.5.dp),
                )
            }
            Box(
                modifier = Modifier
                    .size(24.dp)
                    .clip(CircleShape)
                    .background(Color(0x1AFFFFFF))
                    .semantics { contentDescription = if (isEn) "Close" else "关闭" }
                    .clickable {
                        kb?.hide()
                        onClose()
                    },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Close,
                    contentDescription = null,
                    tint = Color(0xCCEBEBF5),
                    modifier = Modifier.size(14.dp),
                )
            }
        }
    }
}

@Composable
private fun RowScope.LaptopKeyCap(
    key: LaptopKey,
    shift: Boolean,
    capsOn: Boolean,
    modStates: Map<Int, KeyBarModState>,
    onToggleModifier: (Int) -> Unit,
    onModifierDown: (Int) -> Long,
    onModifierLongPress: (Int, Long) -> Boolean,
    onModifierUp: (Int, Boolean, Long) -> Unit,
    onPress: () -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    var pressed by remember { mutableStateOf(false) }

    val highlight = when {
        key.mod -> modStates[key.scan] ?: KeyBarModState.Off
        key.caps && capsOn -> KeyBarModState.Armed
        else -> KeyBarModState.Off
    }

    val shape = RoundedCornerShape(7.dp)
    val bg = when {
        highlight == KeyBarModState.Locked -> Color(0xFFF5F5F7)
        highlight == KeyBarModState.Armed -> Color(0x42FFFFFF)
        pressed -> Color(0xFF343846)
        key.accentTint -> Color(0xFF2A2D37)
        key.mod || key.caps || !key.isLetter && key.shiftLabel == null -> Color(0xFF1A1C23)
        else -> Color(0xFF22252E)
    }
    val borderColor = when {
        highlight == KeyBarModState.Locked -> Color.White
        highlight == KeyBarModState.Armed -> Color(0x8CFFFFFF)
        pressed -> Color(0x66FFFFFF)
        key.accentTint -> Color(0x38FFFFFF)
        else -> Color(0x24FFFFFF)
    }
    val fgColor = if (highlight == KeyBarModState.Locked) Color(0xFF121317) else Color.White

    val currentOnDown by rememberUpdatedState { onModifierDown(key.scan) }
    val currentOnLongPress by rememberUpdatedState { g: Long -> onModifierLongPress(key.scan, g) }
    val currentOnUp by rememberUpdatedState { c: Boolean, g: Long -> onModifierUp(key.scan, c, g) }
    val currentOnPress by rememberUpdatedState(onPress)
    val currentOnToggleMod by rememberUpdatedState { onToggleModifier(key.scan) }

    val gestureMod = if (key.mod) {
        Modifier.pointerInput(key.scan) {
            awaitEachGesture {
                awaitFirstDown(requireUnconsumed = false).consume()
                pressed = true
                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                val gesture = currentOnDown()
                val lpJob = scope.launch {
                    delay(MODIFIER_LONG_PRESS_MS)
                    if (currentOnLongPress(gesture)) {
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    }
                }
                val up = try {
                    waitForUpOrCancellation()
                } finally {
                    lpJob.cancel()
                    pressed = false
                }
                currentOnUp(up == null, gesture)
            }
        }
    } else {
        Modifier.pointerInput(key.scan, key.repeat) {
            awaitEachGesture {
                awaitFirstDown(requireUnconsumed = false).consume()
                pressed = true
                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                if (key.mod) currentOnToggleMod() else currentOnPress()
                var repeatJob: Job? = null
                if (key.repeat) {
                    repeatJob = scope.launch {
                        delay(380L)
                        while (true) {
                            currentOnPress()
                            delay(42L)
                        }
                    }
                }
                try {
                    waitForUpOrCancellation()
                } finally {
                    repeatJob?.cancel()
                    pressed = false
                }
            }
        }
    }

    Box(
        modifier = Modifier
            .weight(key.weight)
            .fillMaxHeight()
            .shadow(if (pressed) 0.dp else 1.2.dp, shape)
            .clip(shape)
            .background(bg)
            .border(0.6.dp, borderColor, shape)
            .then(gestureMod)
            .padding(horizontal = 2.dp, vertical = 1.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (key.isLetter) {
            val upper = shift xor capsOn
            Text(
                text = if (upper) key.shiftLabel ?: key.label.uppercase() else key.label.uppercase(),
                color = if (upper) fgColor else fgColor.copy(alpha = 0.94f),
                fontSize = 12.5.sp,
                fontWeight = if (upper) FontWeight.Bold else FontWeight.Medium,
                maxLines = 1,
                softWrap = false,
                style = TextStyle(platformStyle = PlatformTextStyle(includeFontPadding = false)),
            )
        } else if (key.shiftLabel != null) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Text(
                    text = key.shiftLabel,
                    color = if (shift) fgColor else fgColor.copy(alpha = 0.48f),
                    fontSize = if (shift) 10.5.sp else 8.2.sp,
                    fontWeight = if (shift) FontWeight.Bold else FontWeight.Normal,
                    fontFamily = FontFamily.Monospace,
                    maxLines = 1,
                    softWrap = false,
                    style = TextStyle(platformStyle = PlatformTextStyle(includeFontPadding = false)),
                )
                Text(
                    text = key.label,
                    color = if (shift) fgColor.copy(alpha = 0.48f) else fgColor,
                    fontSize = if (shift) 8.2.sp else 11.sp,
                    fontWeight = if (shift) FontWeight.Normal else FontWeight.SemiBold,
                    fontFamily = FontFamily.Monospace,
                    maxLines = 1,
                    softWrap = false,
                    style = TextStyle(platformStyle = PlatformTextStyle(includeFontPadding = false)),
                )
            }
        } else if (key.scan == LAPTOP_SCAN_SWITCH_IME) {
            Icon(
                imageVector = Icons.Rounded.Language,
                contentDescription = if (RcL10n.current.isEn) "Switch Input Source" else "切换输入法",
                tint = fgColor.copy(alpha = 0.90f),
                modifier = Modifier.size(14.5.dp),
            )
        } else if (key.label.isNotEmpty()) {
            val fontSp = when {
                key.label.startsWith("F") && key.label.length >= 2 -> 9.8.sp
                key.label == "Caps" -> 10.8.sp
                key.label.length >= 4 -> 10.2.sp
                key.label.length >= 3 -> 10.8.sp
                else -> 12.5.sp
            }
            Text(
                text = key.label,
                color = fgColor,
                fontSize = fontSp,
                fontWeight = if (highlight != KeyBarModState.Off || key.accentTint) FontWeight.SemiBold else FontWeight.Medium,
                maxLines = 1,
                softWrap = false,
                overflow = TextOverflow.Clip,
                style = TextStyle(platformStyle = PlatformTextStyle(includeFontPadding = false)),
            )
        }
    }
}
