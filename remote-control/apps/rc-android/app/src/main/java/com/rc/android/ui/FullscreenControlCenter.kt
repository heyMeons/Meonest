package com.rc.android.ui

import android.os.SystemClock
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.VolumeOff
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.DesktopMac
import androidx.compose.material.icons.rounded.DesktopWindows
import androidx.compose.material.icons.rounded.Keyboard
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Mouse
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.PowerSettingsNew
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Shield
import androidx.compose.material.icons.rounded.SportsEsports
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.rc.android.audio.VoiceInputMode
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.input.VirtualGamepadHaptics
import com.rc.android.input.VirtualGamepadLayoutConfig
import com.rc.android.model.AudioState
import com.rc.android.model.GDRIVER_FAILED
import com.rc.android.model.GDRIVER_INSTALLED
import com.rc.android.model.GDRIVER_INSTALLING
import com.rc.android.model.GDRIVER_NOT_INSTALLED
import com.rc.android.model.LiveStats
import com.rc.android.model.MAX_VIRTUAL_DISPLAYS
import com.rc.android.model.QualityPrefs
import com.rc.android.model.RcUiState
import com.rc.android.model.SessionPhase
import com.rc.android.model.TouchMode
import kotlin.math.roundToInt

internal enum class ControlCenterPage {
    Root,
    Display,
    Quality,
    Audio,
    VoiceInput,
    Gamepad,
    Security,
    KeyboardShortcuts,
    General,
    Guide,
}

/**
 * Computes the Control Center popover width for the active [MobileFormMode]:
 * - [MobileFormMode.UnfoldedLandscape] (Pad): widened to `372dp` for breathing room.
 * - [MobileFormMode.FoldedPhone] / [MobileFormMode.UnfoldedPortrait]: compact `334dp`.
 * Always respects `12dp` horizontal safe edges on both sides.
 */
internal fun resolveControlCenterPopoverWidthDp(
    formMode: MobileFormMode,
    screenWidthDp: Float,
): Float {
    val maxPopoverW = (screenWidthDp - 24f).coerceAtLeast(240f)
    val preferredW = if (formMode == MobileFormMode.UnfoldedLandscape) 372f else 334f
    return minOf(preferredW, maxPopoverW)
}

/**
 * Computes the horizontal left offset (`px`) for the Control Center popover:
 * - [MobileFormMode.UnfoldedLandscape] with non-null [anchorXPx]: centers horizontally on [anchorXPx]
 *   (e.g. top capsule center or split top-right `⋯`) and clamps strictly within `[safeEdgePx, screenW - popoverW - safeEdgePx]`.
 * - Other modes or null anchor: horizontally centered with `safeEdgePx` guards.
 */
internal fun computeControlCenterLeftXPx(
    formMode: MobileFormMode,
    screenWPx: Float,
    popoverWPx: Float,
    anchorXPx: Float?,
    safeEdgePx: Float,
): Float {
    val maxLeft = (screenWPx - popoverWPx - safeEdgePx).coerceAtLeast(safeEdgePx)
    if (formMode != MobileFormMode.UnfoldedLandscape || anchorXPx == null || !anchorXPx.isFinite()) {
        return ((screenWPx - popoverWPx) * 0.5f).coerceIn(safeEdgePx, maxLeft)
    }
    return (anchorXPx - popoverWPx * 0.5f).coerceIn(safeEdgePx, maxLeft)
}

@Composable
internal fun FullscreenControlCenterPopover(
    state: RcUiState,
    liveStats: State<LiveStats>,
    menuPage: ControlCenterPage,
    onCaptureMouse: (() -> Unit)?,
    onNavigate: (ControlCenterPage) -> Unit,
    gamepadLayout: VirtualGamepadLayoutConfig,
    onGamepadLayoutChange: (VirtualGamepadLayoutConfig) -> Unit,
    onSelectMonitor: (Int) -> Unit,
    onOpenCreateVirtualDisplay: () -> Unit,
    onCloseVirtualDisplay: (String) -> Unit,
    onSetMonitorDpi: (String, Int) -> Unit,
    onToggleRememberMonitorDpi: () -> Unit,
    onUpdateQuality: ((QualityPrefs) -> QualityPrefs) -> Unit,
    onToggleAudioEnabled: () -> Unit,
    onSetAudioVolume: (Int, Boolean) -> Unit,
    onToggleHostAudioMute: () -> Unit,
    onSetHostAudioVolume: (Int, Boolean) -> Unit,
    onSetAudioLossless: (Boolean) -> Unit,
    onSetAudioChannels: (Int) -> Unit,
    onToggleVirtualGamepad: (Boolean) -> Unit,
    onStartEditGamepadLayout: () -> Unit,
    onInstallGamepadDriver: () -> Unit,
    onTogglePrivacyScreen: () -> Unit,
    onToggleAutoPrivacy: () -> Unit,
    onToggleLockOnDisconnect: () -> Unit,
    onSendCtrlAltDel: () -> Unit,
    onDisconnect: () -> Unit,
    edgeAutoHide: Boolean,
    onToggleEdgeAutoHide: (Boolean) -> Unit,
    laptopSplitActive: Boolean = false,
    onToggleLaptopSplit: (Boolean) -> Unit = {},
    onFoldableLaptopAutoChange: (Boolean) -> Unit = {},
    orientationLocked: Boolean = false,
    onToggleOrientation: () -> Unit = {},
    onPinchZoomChange: (Boolean) -> Unit = {},
    onNativeMultiTouchChange: (Boolean) -> Unit,
    morphOrder: List<String>,
    onMorphOrderChange: (List<String>) -> Unit,
    customMorphKeys: List<MorphShortcutDef>,
    onAddCustomMorphKey: (MorphShortcutDef) -> Unit,
    onDeleteCustomMorphKey: (String) -> Unit,
    morphWidthPct: Int,
    onMorphWidthPctChange: (Int) -> Unit,
    onResetMorphShortcuts: () -> Unit,
    onReplayTouchDemo: () -> Unit,
    onResetOnboarding: () -> Unit,
    onShowToast: (String) -> Unit,
    voiceMode: VoiceInputMode = VoiceInputMode.Auto,
    onVoiceModeChange: (VoiceInputMode) -> Unit = {},
    onActivateVoiceInput: () -> Unit = {},
    onOpenRemoteFiles: () -> Unit = {},
    trackpadHapticPct: Int = DEFAULT_TRACKPAD_HAPTIC_PCT,
    onTrackpadHapticPctChange: (Int) -> Unit = {},
    onOpenShortcutBar: () -> Unit = {},
    formMode: MobileFormMode = LocalMobileFormPosture.current.mode,
    anchorXPx: Float? = null,
    showFoldableOptions: Boolean = formMode != MobileFormMode.FoldedPhone,
) {
    val s = RcL10n.current
    val cfg = LocalConfiguration.current
    val density = LocalDensity.current
    val maxPopoverH = (cfg.screenHeightDp.dp - 88.dp).coerceAtLeast(180.dp)
    val canCreateVirtualDisplay = state.sessionPhase == SessionPhase.Connected &&
        state.monitors.count { it.isVirtual } < MAX_VIRTUAL_DISPLAYS

    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val availWPx = constraints.maxWidth.toFloat().coerceAtLeast(1f)
        val availWDp = with(density) { availWPx.toDp().value }
        val popoverW = resolveControlCenterPopoverWidthDp(formMode, availWDp).dp
        val popoverWPx = with(density) { popoverW.toPx() }
        val safeEdgePx = with(density) { 12.dp.toPx() }
        val leftXPx = computeControlCenterLeftXPx(
            formMode = formMode,
            screenWPx = availWPx,
            popoverWPx = popoverWPx,
            anchorXPx = anchorXPx,
            safeEdgePx = safeEdgePx,
        )

        FloatingGlass(
            cornerRadius = 26.dp,
            darkOverlay = true,
            elevation = 20.dp,
            modifier = Modifier
                .offset { IntOffset(leftXPx.roundToInt(), 0) }
                .width(popoverW)
                .heightIn(max = maxPopoverH),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {}
                    .padding(start = 13.dp, end = 13.dp, top = 11.dp, bottom = 10.dp),
            ) {
            AnimatedContent(
                targetState = menuPage,
                transitionSpec = {
                    val goingForward = targetState != ControlCenterPage.Root && initialState == ControlCenterPage.Root
                    if (goingForward) {
                        (fadeIn(tween(150)) + slideInHorizontally(tween(170)) { it / 5 }) togetherWith
                            (fadeOut(tween(110)) + slideOutHorizontally(tween(150)) { -it / 6 })
                    } else {
                        (fadeIn(tween(150)) + slideInHorizontally(tween(170)) { -it / 5 }) togetherWith
                            (fadeOut(tween(110)) + slideOutHorizontally(tween(150)) { it / 6 })
                    }
                },
                label = "controlCenterPage",
            ) { page ->
                when (page) {
                    ControlCenterPage.Root -> ControlCenterRootPage(
                        state = state,
                        liveStats = liveStats,
                        canCreateVirtualDisplay = canCreateVirtualDisplay,
                        onSelectMonitor = onSelectMonitor,
                        onOpenCreateVirtualDisplay = onOpenCreateVirtualDisplay,
                        onToggleAudioEnabled = onToggleAudioEnabled,
                        onSetAudioVolume = onSetAudioVolume,
                        onToggleHostAudioMute = onToggleHostAudioMute,
                        onSetHostAudioVolume = onSetHostAudioVolume,
                        morphOrderCount = morphOrder.size,
                        onNavigate = onNavigate,
                        voiceMode = voiceMode,
                        onOpenRemoteFiles = onOpenRemoteFiles,
                    )

                    ControlCenterPage.Display -> ControlCenterDisplayPage(
                        state = state,
                        onSetMonitorDpi = onSetMonitorDpi,
                        onToggleRememberMonitorDpi = onToggleRememberMonitorDpi,
                        canCreate = canCreateVirtualDisplay,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                        onSelectMonitor = onSelectMonitor,
                        onCloseVirtualDisplay = onCloseVirtualDisplay,
                        onOpenCreateVirtualDisplay = onOpenCreateVirtualDisplay,
                    )

                    ControlCenterPage.Quality -> ControlCenterQualityPage(
                        state = state,
                        liveStats = liveStats,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                        onUpdateQuality = onUpdateQuality,
                    )

                    ControlCenterPage.Audio -> ControlCenterAudioPage(
                        audio = state.audio,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                        onSetLossless = onSetAudioLossless,
                        onSetChannels = onSetAudioChannels,
                    )

                    ControlCenterPage.VoiceInput -> ControlCenterVoiceInputPage(
                        voiceMode = voiceMode,
                        onVoiceModeChange = onVoiceModeChange,
                        onActivateVoiceInput = onActivateVoiceInput,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                    )

                    ControlCenterPage.Gamepad -> ControlCenterGamepadPage(
                        virtualGamepadOpen = state.virtualGamepadOpen,
                        gamepadDriverStatus = state.gamepadDriverStatus,
                        gamepadDriverError = state.gamepadDriverError,
                        layout = gamepadLayout,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                        onToggleGamepad = onToggleVirtualGamepad,
                        onStartEditLayout = onStartEditGamepadLayout,
                        onLayoutChange = onGamepadLayoutChange,
                        onInstallDriver = onInstallGamepadDriver,
                    )

                    ControlCenterPage.Security -> ControlCenterSecurityPage(
                        state = state,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                        onTogglePrivacyScreen = onTogglePrivacyScreen,
                        onToggleAutoPrivacy = onToggleAutoPrivacy,
                        onToggleLockOnDisconnect = onToggleLockOnDisconnect,
                        onSendCtrlAltDel = onSendCtrlAltDel,
                        onDisconnect = onDisconnect,
                        onShowToast = onShowToast,
                    )

                    ControlCenterPage.KeyboardShortcuts -> Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        MorphShortcutCustomizerContent(
                            isEn = s.isEn,
                            order = morphOrder,
                            customKeys = customMorphKeys,
                            onAddCustomKey = onAddCustomMorphKey,
                            onDeleteCustomKey = onDeleteCustomMorphKey,
                            widthPct = morphWidthPct,
                            onWidthPctChange = onMorphWidthPctChange,
                            onBack = { onNavigate(ControlCenterPage.Root) },
                            onOrderChange = onMorphOrderChange,
                            onResetDefault = onResetMorphShortcuts,
                            onShowToast = onShowToast,
                            macHost = state.hostMac,
                        )
                        P2MenuSep(verticalPadding = 2.dp)
                        P2ActionRow(
                            title = s.kbOrbShortcutBarBtn,
                            trailingIcon = Icons.Rounded.Keyboard,
                            onClick = onOpenShortcutBar,
                        )
                    }

                    ControlCenterPage.General -> ControlCenterGeneralPage(
                        state = state,
                        edgeAutoHide = edgeAutoHide,
                        onToggleEdgeAutoHide = onToggleEdgeAutoHide,
                        showFoldableOptions = showFoldableOptions,
                        laptopSplitActive = laptopSplitActive,
                        onToggleLaptopSplit = onToggleLaptopSplit,
                        onFoldableLaptopAutoChange = onFoldableLaptopAutoChange,
                        orientationLocked = orientationLocked,
                        onToggleOrientation = onToggleOrientation,
                        onPinchZoomChange = onPinchZoomChange,
                        onNativeMultiTouchChange = onNativeMultiTouchChange,
                        trackpadHapticPct = trackpadHapticPct,
                        onTrackpadHapticPctChange = onTrackpadHapticPctChange,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                    )

                    ControlCenterPage.Guide -> ControlCenterGuidePage(
                        activeMode = state.touchMode,
                        isEn = s.isEn,
                        onBack = { onNavigate(ControlCenterPage.Root) },
                        onReplayTouchDemo = onReplayTouchDemo,
                        onResetGuide = onResetOnboarding,
                        macHost = state.hostMac,
                    )
                }
            }
        }
        }
    }
}

@Composable
private fun ControlCenterRootPage(
    state: RcUiState,
    liveStats: State<LiveStats>,
    canCreateVirtualDisplay: Boolean,
    onSelectMonitor: (Int) -> Unit,
    onOpenCreateVirtualDisplay: () -> Unit,
    onToggleAudioEnabled: () -> Unit,
    onSetAudioVolume: (Int, Boolean) -> Unit,
    onToggleHostAudioMute: () -> Unit,
    onSetHostAudioVolume: (Int, Boolean) -> Unit,
    morphOrderCount: Int,
    onNavigate: (ControlCenterPage) -> Unit,
    voiceMode: VoiceInputMode = VoiceInputMode.Auto,
    onOpenRemoteFiles: () -> Unit = {},
) {
    val s = RcL10n.current
    val stats = liveStats.value
    val fallbackPc = if (s.isEn) "Computer" else "电脑"
    val deviceTitle = state.activeDevice?.name?.ifBlank { fallbackPc } ?: fallbackPc
    val resSummary = when (state.quality.resPreset) {
        0 -> s.fsAuto
        1 -> s.fsNative
        else -> "${state.quality.resPreset}p"
    }
    val fpsSummary = if (state.quality.fpsPreset == 0) s.fsAuto else "${state.quality.fpsPreset}fps"
    val qualitySummary = "$resSummary · $fpsSummary"
    val monitorCountSummary = if (s.isEn) "${state.monitors.size}" else "${state.monitors.size} 屏"

    Column(modifier = Modifier.fillMaxWidth()) {
        // Header: green dot + device name + live fps · ms stats
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 7.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            StatusDot(color = Color(0xFF30D158), size = 7.dp)
            Text(
                text = deviceTitle,
                color = Color.White,
                fontSize = 14.sp,
                lineHeight = 17.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = "${stats.fps} fps · ${stats.rttMs} ms",
                color = Color(0x94EBEBF5),
                fontSize = 11.sp,
                lineHeight = 14.sp,
                style = TextStyle(fontFeatureSettings = "tnum"),
                maxLines = 1,
            )
        }
        P2MenuSep(verticalPadding = 0.dp)
        Spacer(modifier = Modifier.height(7.dp))

        // Current monitor segmented switcher + "+" button + "管理 ›" link
        P2SubHeaderLinkRow(
            left = s.fsCurrentDisplay,
            right = s.fsManage,
            onRightClick = { onNavigate(ControlCenterPage.Display) },
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (state.monitors.isNotEmpty()) {
                val monOptions = state.monitors.mapIndexed { idx, m ->
                    idx to s.monitorDisplayName(m)
                }
                P2SegmentedBar(
                    options = monOptions,
                    selectedValue = state.currentMonitorIndex.coerceIn(0, state.monitors.lastIndex),
                    onSelect = onSelectMonitor,
                    modifier = Modifier.weight(1f),
                )
            } else {
                Text(
                    text = s.vdNoDisplayTitle,
                    color = Color(0x80EBEBF5),
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
            }
            if (!state.hostMac) Box(
                modifier = Modifier
                    .size(34.dp)
                    .clip(CircleShape)
                    .background(if (canCreateVirtualDisplay) Color(0x17FFFFFF) else Color(0x0DFFFFFF))
                    .border(0.75.dp, Color(0x1FFFFFFF), CircleShape)
                    .alpha(if (canCreateVirtualDisplay) 1f else 0.45f)
                    .semantics { contentDescription = s.createVirtualDisplay }
                    .then(
                        if (canCreateVirtualDisplay) {
                            Modifier.liquidPress(pressedScale = 0.9f, onClick = onOpenCreateVirtualDisplay)
                        } else {
                            Modifier
                        },
                    ),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Add,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(16.dp),
                )
            }
        }

        P2MenuSep()

        // Audio section: summary link to aud subpage + dual volume sliders (Host speaker / Stream to phone)
        P2SubHeaderLinkRow(
            left = s.fsAudio,
            right = state.audio.statusSummary,
            onRightClick = { onNavigate(ControlCenterPage.Audio) },
        )
        P2AudioSliderRow(
            label = s.fsHostSpeaker,
            volume = state.audio.displayHostVolume,
            active = state.audio.displayHostVolume > 0,
            mutedAccent = Color(0xFFFF9F0A),
            onToggleMute = onToggleHostAudioMute,
            onSetVolume = onSetHostAudioVolume,
        )
        Spacer(modifier = Modifier.height(2.dp))
        P2AudioSliderRow(
            label = s.fsStreamToPhone,
            volume = state.audio.displayVolume,
            active = state.audio.enabled && state.audio.volume > 0,
            mutedAccent = RcInk.secondary,
            onToggleMute = onToggleAudioEnabled,
            onSetVolume = onSetAudioVolume,
        )

        P2MenuSep()

        // Navigation rows (concise titles + right summary, zero redundant caption clutter)
        P2NavRow(
            icon = if (state.hostMac) Icons.Rounded.DesktopMac else Icons.Rounded.DesktopWindows,
            title = if (state.hostMac) s.fsNavDisplayTitleMac else s.fsNavDisplayTitle,
            summary = monitorCountSummary,
            onClick = { onNavigate(ControlCenterPage.Display) },
        )
        P2NavRow(
            icon = Icons.Rounded.Tune,
            title = s.fsNavQualityTitle,
            summary = qualitySummary,
            onClick = { onNavigate(ControlCenterPage.Quality) },
        )
        if (!state.hostMac) P2NavRow(
            icon = Icons.Rounded.SportsEsports,
            title = s.fsNavGamepadTitle,
            summary = if (state.virtualGamepadOpen) s.fsStateOn else s.fsStateOff,
            onClick = { onNavigate(ControlCenterPage.Gamepad) },
        )
        P2NavRow(
            icon = Icons.Rounded.Shield,
            title = s.fsNavSecurityTitle,
            summary = if (state.privacyScreen) s.fsPrivacyOnShort else s.fsSystemControlShort,
            onClick = { onNavigate(ControlCenterPage.Security) },
        )
        P2NavRow(
            icon = Icons.Rounded.FolderOpen,
            title = if (s.isEn) "Computer Files" else "电脑文件",
            summary = "",
            onClick = onOpenRemoteFiles,
        )
        P2NavRow(
            icon = Icons.Rounded.Keyboard,
            title = if (s.isEn) "Keyboard Shortcuts" else "键盘快捷键",
            summary = if (s.isEn) "$morphOrderCount" else "$morphOrderCount 键",
            onClick = { onNavigate(ControlCenterPage.KeyboardShortcuts) },
        )

        P2NavRow(
            icon = Icons.Rounded.Mic,
            title = if (s.isEn) "Voice Input" else "语音输入",
            summary = when (voiceMode) {
                VoiceInputMode.Auto -> if (s.isEn) "Auto" else "电脑输入法"
                VoiceInputMode.LocalStt -> if (s.isEn) "Phone" else "手机识别"
                VoiceInputMode.HostVirtualMic -> if (s.isEn) "Host" else "电脑传音"
            },
            onClick = { onNavigate(ControlCenterPage.VoiceInput) },
        )

        P2NavRow(
            icon = Icons.Rounded.Settings,
            title = s.fsNavGeneralTitle,
            summary = "",
            onClick = { onNavigate(ControlCenterPage.General) },
        )

        P2NavRow(
            icon = Icons.Rounded.TouchApp,
            title = if (s.isEn) "Guide" else "操作指南",
            summary = if (state.touchMode == TouchMode.Direct) {
                if (s.isEn) "Direct" else "直触"
            } else {
                if (s.isEn) "Trackpad" else "触控板"
            },
            onClick = { onNavigate(ControlCenterPage.Guide) },
        )
    }
}

@Composable
private fun ControlCenterGeneralPage(
    state: RcUiState,
    edgeAutoHide: Boolean,
    onToggleEdgeAutoHide: (Boolean) -> Unit,
    showFoldableOptions: Boolean,
    laptopSplitActive: Boolean,
    onToggleLaptopSplit: (Boolean) -> Unit,
    onFoldableLaptopAutoChange: (Boolean) -> Unit,
    orientationLocked: Boolean = false,
    onToggleOrientation: () -> Unit,
    onPinchZoomChange: (Boolean) -> Unit,
    onNativeMultiTouchChange: (Boolean) -> Unit,
    trackpadHapticPct: Int,
    onTrackpadHapticPctChange: (Int) -> Unit,
    onBack: () -> Unit,
) {
    val s = RcL10n.current
    val isLandNow = LocalMobileFormPosture.current.isLandscape

    Column(modifier = Modifier.fillMaxWidth()) {
        P2SubHeader(
            title = s.fsNavGeneralTitle,
            onBack = onBack,
        )

        if (showFoldableOptions) {
            P2ToggleRow(
                title = if (s.isEn) "Foldable Laptop Mode" else "折叠笔记本模式",
                checked = laptopSplitActive,
                onCheckedChange = onToggleLaptopSplit,
            )
            P2ToggleRow(
                title = if (s.isEn) "Auto Tabletop Split" else "半折自动分屏",
                checked = state.foldableLaptopAuto,
                onCheckedChange = onFoldableLaptopAutoChange,
            )
        }
        P2ToggleRow(
            title = if (s.isEn) "Lock Screen Orientation" else "锁定当前屏幕方向",
            subtitle = if (orientationLocked) {
                if (s.isEn) {
                    if (isLandNow) "Locked in landscape" else "Locked in portrait"
                } else {
                    if (isLandNow) "已锁定横屏，不再自动切换" else "已锁定竖屏，不再自动切换"
                }
            } else {
                if (s.isEn) "Auto-rotates with phone" else "跟随手机横竖屏自动切换"
            },
            checked = orientationLocked,
            onCheckedChange = { onToggleOrientation() },
        )

        P2MenuSep()

        P2ToggleRow(
            title = if (s.isEn) "Pinch Zoom" else "双指缩放",
            checked = state.pinchZoomEnabled,
            onCheckedChange = onPinchZoomChange,
        )
        P2ToggleRow(
            title = if (s.isEn) "Edge Pill Auto-Hide" else "贴边自动收起",
            checked = edgeAutoHide,
            onCheckedChange = onToggleEdgeAutoHide,
        )
        if (!state.hostMac) {
            P2ToggleRow(
                title = if (s.isEn) "Native multi-touch" else "原生多点触控",
                subtitle = if (!state.hostSupportsMultiTouch) {
                    if (s.isEn) "Requires a supported Windows host and input permission" else "需受支持的 Windows 被控端与输入权限"
                } else {
                    null
                },
                checked = state.nativeMultiTouch,
                enabled = state.hostSupportsMultiTouch,
                onCheckedChange = onNativeMultiTouchChange,
            )
        }

        P2MenuSep()

        P2TrackpadHapticSliderRow(
            label = if (s.isEn) "Trackpad Haptics" else "触控板震动",
            offLabel = if (s.isEn) "Off" else "关",
            pct = trackpadHapticPct,
            onPctChange = onTrackpadHapticPctChange,
        )
    }
}

@Composable
private fun ControlCenterDisplayPage(
    state: RcUiState,
    canCreate: Boolean,
    onBack: () -> Unit,
    onSelectMonitor: (Int) -> Unit,
    onCloseVirtualDisplay: (String) -> Unit,
    onSetMonitorDpi: (String, Int) -> Unit,
    onToggleRememberMonitorDpi: () -> Unit,
    onOpenCreateVirtualDisplay: () -> Unit,
) {
    val s = RcL10n.current
    Column(modifier = Modifier.fillMaxWidth()) {
        val monitors = state.monitors
        val currentIndex = state.currentMonitorIndex
        P2SubHeader(title = if (state.hostMac) s.fsNavDisplayTitleMac else s.fsNavDisplayTitle, onBack = onBack)
        P2SectionLabel(s.fsAllDisplays)

        if (monitors.isEmpty()) {
            Text(
                text = s.vdNoDisplayTitle,
                color = Color(0x80EBEBF5),
                fontSize = 12.sp,
                modifier = Modifier.padding(vertical = 8.dp),
            )
        } else {
            monitors.forEachIndexed { i, m ->
                val isCurrent = i == currentIndex
                val baseName = s.monitorDisplayName(m)
                val title = if (m.width > 0 && m.height > 0) {
                    "$baseName · ${m.width}×${m.height}"
                } else {
                    baseName
                }
                val kind = s.monitorKind(m.kind)
                val spec = buildString {
                    append("${m.hz} Hz${m.scaleLabel}")
                    if (m.isVirtual) {
                        append(" · ${s.monVirtual}")
                        if (kind.isNotEmpty()) append(" ($kind)")
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null,
                            ) { onSelectMonitor(i) },
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Text(
                                text = title,
                                color = Color.White,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (isCurrent) {
                                Text(
                                    text = "● ${s.fsCurrentBadge}",
                                    color = Color(0xFF30D158),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                )
                            }
                        }
                        Text(
                            text = spec,
                            color = Color(0x80EBEBF5),
                            fontSize = 11.sp,
                            style = TextStyle(fontFeatureSettings = "tnum"),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(top = 2.dp),
                        )
                    }

                    if (m.isVirtual && !state.hostMac) {
                        P2PillButton(
                            label = s.fsRemove,
                            danger = true,
                            onClick = { onCloseVirtualDisplay(m.id) },
                        )
                    } else {
                        P2PillButton(
                            label = if (isCurrent) s.fsInUse else s.fsSwitch,
                            primary = isCurrent,
                            onClick = { onSelectMonitor(i) },
                        )
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(6.dp))
        if (state.dpiMonitor != null && !state.hostMac) {
            MonitorDpiRow(
                state = state,
                onSet = onSetMonitorDpi,
                onToggleRememberMonitorDpi = onToggleRememberMonitorDpi,
                darkSurface = true,
            )
            Spacer(modifier = Modifier.height(6.dp))
        }
        // Full-width bottom "+ 新建虚拟屏" button
        if (!state.hostMac) Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 38.dp)
                .clip(RoundedCornerShape(999.dp))
                .background(if (canCreate) Color(0x17FFFFFF) else Color(0x0DFFFFFF))
                .border(0.9.dp, Color(0x33FFFFFF), RoundedCornerShape(999.dp))
                .alpha(if (canCreate) 1f else 0.45f)
                .then(
                    if (canCreate) {
                        Modifier.liquidPress(pressedScale = 0.97f, onClick = onOpenCreateVirtualDisplay)
                    } else {
                        Modifier
                    },
                )
                .padding(horizontal = 12.dp, vertical = 6.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = "＋ ${s.createVirtualDisplay}",
                color = Color.White,
                fontSize = 12.5.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun ControlCenterQualityPage(
    state: RcUiState,
    liveStats: State<LiveStats>,
    onBack: () -> Unit,
    onUpdateQuality: ((QualityPrefs) -> QualityPrefs) -> Unit,
) {
    val s = RcL10n.current
    val q = state.quality
    val stats = liveStats.value
    val showRouteOption = state.ownRelayCount > 0 || state.activeDevice?.hasSelfHostedRelay == true
    val pathLabel = when (stats.pathKind) {
        "direct" -> s.statusDirect
        "relay" -> s.statusRelay
        "public" -> if (s.isEn) "Trying direct" else "等待直连"
        else -> ""
    }

    val resOptions = remember(s) {
        listOf(
            0 to s.fsAuto,
            1 to s.fsNative,
            1440 to "1440p",
            1080 to "1080p",
            720 to "720p",
        )
    }
    val fpsOptions = remember(s) {
        listOf(
            0 to s.fsAuto,
            30 to "30",
            60 to "60",
            90 to "90",
            120 to "120",
            144 to "144",
        )
    }
    val brOptions = remember(s) {
        listOf(
            0 to s.fsAuto,
            5 to "5M",
            10 to "10M",
            20 to "20M",
            40 to "40M",
            80 to "80M",
        )
    }
    val chromaOptions = remember(s) {
        listOf(
            0 to s.fsChromaSave,
            1 to s.fsChromaSharp,
        )
    }

    Column(modifier = Modifier.fillMaxWidth()) {
        P2SubHeader(title = s.fsNavQualityTitle, onBack = onBack)

        P2SectionLabel(s.fsResolution)
        P2SegmentedBar(
            options = resOptions,
            selectedValue = q.resPreset,
            onSelect = { v -> onUpdateQuality { it.copy(resPreset = v) } },
            modifier = Modifier.padding(bottom = 10.dp),
        )

        P2SectionLabel("${s.fsFps} (fps)")
        P2SegmentedBar(
            options = fpsOptions,
            selectedValue = q.fpsPreset,
            compactText = true,
            onSelect = { v -> onUpdateQuality { it.copy(fpsPreset = v) } },
            modifier = Modifier.padding(bottom = 10.dp),
        )

        P2SectionLabel(s.fsBitrateLimit)
        P2SegmentedBar(
            options = brOptions,
            selectedValue = q.mbpsPreset,
            compactText = true,
            onSelect = { v -> onUpdateQuality { it.copy(mbpsPreset = v) } },
            modifier = Modifier.padding(bottom = 4.dp),
        )

        P2MenuSep()

        P2SectionLabel(s.fsChromaTitle)
        P2SegmentedBar(
            options = chromaOptions,
            selectedValue = if (q.yuv444) 1 else 0,
            onSelect = { v -> onUpdateQuality { it.copy(yuv444 = v == 1) } },
            modifier = Modifier.padding(bottom = 6.dp),
        )

        if (showRouteOption) {
            P2ToggleRow(
                title = s.fsRelayOnlyTitle,
                subtitle = if (pathLabel.isNotEmpty()) {
                    "${s.fsRelayOnlySub} · ${if (s.isEn) "Now: $pathLabel" else "当前：$pathLabel"}"
                } else {
                    s.fsRelayOnlySub
                },
                checked = q.relayOnly,
                onCheckedChange = { on -> onUpdateQuality { it.copy(relayOnly = on) } },
            )
        }

        P2ToggleRow(
            title = s.fsShowStatsHudTitle,
            checked = q.showStatsHud,
            onCheckedChange = { on -> onUpdateQuality { it.copy(showStatsHud = on) } },
        )
    }
}

@Composable
private fun ControlCenterAudioPage(
    audio: AudioState,
    onBack: () -> Unit,
    onSetLossless: (Boolean) -> Unit,
    onSetChannels: (Int) -> Unit,
) {
    val s = RcL10n.current
    val codecOptions = remember(s) {
        listOf(
            0 to s.fsAudioStd,
            1 to s.fsAudioLosslessShort,
        )
    }
    val channelOptions = remember(s) {
        listOf(
            2 to s.fsStereo,
            1 to s.fsMono,
        )
    }
    Column(modifier = Modifier.fillMaxWidth()) {
        P2SubHeader(title = s.fsAudioSubTitle, onBack = onBack)

        P2SectionLabel(s.fsAudioCodec)
        P2SegmentedBar(
            options = codecOptions,
            selectedValue = if (audio.lossless) 1 else 0,
            onSelect = { onSetLossless(it == 1) },
            modifier = Modifier.padding(bottom = 10.dp),
        )

        P2SectionLabel(s.fsAudioChannel)
        P2SegmentedBar(
            options = channelOptions,
            selectedValue = audio.channels,
            onSelect = { onSetChannels(it) },
        )
    }
}

@Composable
private fun ControlCenterVoiceInputPage(
    voiceMode: VoiceInputMode,
    onVoiceModeChange: (VoiceInputMode) -> Unit,
    onActivateVoiceInput: () -> Unit,
    onBack: () -> Unit,
) {
    val s = RcL10n.current
    val haptics = LocalHapticFeedback.current
    val modes = listOf(
        VoiceInputMode.Auto to (if (s.isEn) "Auto · Computer IME" else "默认 · 电脑输入法"),
        VoiceInputMode.HostVirtualMic to (if (s.isEn) "Computer Virtual Mic" else "仅电脑传音"),
        VoiceInputMode.LocalStt to (if (s.isEn) "Phone Speech Recognition" else "备用 · 手机识别"),
    )
    Column(modifier = Modifier.fillMaxWidth()) {
        P2SubHeader(
            title = if (s.isEn) "Voice Input" else "语音输入",
            onBack = onBack,
        )
        modes.forEachIndexed { index, (mode, label) ->
            val selected = voiceMode == mode
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (selected) Color(0x22FFFFFF) else Color.Transparent)
                    .clickable {
                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onVoiceModeChange(mode)
                    }
                    .padding(horizontal = 10.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = label,
                    color = if (selected) Color.White else Color(0xCCEBEBF5),
                    fontSize = 13.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (selected) {
                    Text(
                        text = "✓",
                        color = Color.White,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold,
                    )
                }
            }
            if (index < modes.lastIndex) {
                Spacer(modifier = Modifier.height(3.dp))
            }
        }
        P2MenuSep()
        P2ActionRow(
            title = if (s.isEn) "Show Right-Edge Voice Button" else "展开右侧语音按钮",
            trailingText = "›",
            onClick = onActivateVoiceInput,
        )
    }
}

@Composable
private fun ControlCenterGamepadPage(
    virtualGamepadOpen: Boolean,
    gamepadDriverStatus: Int,
    gamepadDriverError: String,
    layout: VirtualGamepadLayoutConfig,
    onBack: () -> Unit,
    onToggleGamepad: (Boolean) -> Unit,
    onStartEditLayout: () -> Unit,
    onLayoutChange: (VirtualGamepadLayoutConfig) -> Unit,
    onInstallDriver: () -> Unit,
) {
    val s = RcL10n.current
    val context = LocalContext.current
    var lastPreviewMs by remember { mutableLongStateOf(0L) }

    Column(modifier = Modifier.fillMaxWidth()) {
        P2SubHeader(title = s.fsNavGamepadTitle, onBack = onBack)

        P2ToggleRow(
            title = s.fsShowGamepad,
            subtitle = s.fsShowGamepadSub,
            checked = virtualGamepadOpen,
            onCheckedChange = onToggleGamepad,
        )

        val lockForced = layout.pureGamepadMode
        P2ToggleRow(
            title = if (s.isEn) "Lock Touch (No Mouse)" else "防误触锁定（屏蔽鼠标）",
            subtitle = if (lockForced) {
                if (s.isEn) "Locked on in Pure Gamepad mode" else "纯手柄模式下强制开启，防止误触桌面"
            } else {
                if (s.isEn) "Block stray touches outside gamepad buttons" else "拦截空白区触摸，滑出按键也不会甩飞鼠标"
            },
            checked = layout.effectiveLockTouch,
            enabled = !lockForced,
            onCheckedChange = { next ->
                onLayoutChange(layout.copy(lockTouch = next))
            },
        )

        P2ToggleRow(
            title = if (s.isEn) "Pure Gamepad (Black Screen)" else "纯手柄模式（黑屏省电）",
            subtitle = if (s.isEn) "OLED black background, controls only" else "手机纯黑省电只显示按键，无线当手柄用",
            checked = layout.pureGamepadMode,
            onCheckedChange = { next ->
                onLayoutChange(layout.copy(pureGamepadMode = next))
                if (next && !virtualGamepadOpen) {
                    onToggleGamepad(true)
                }
            },
        )

        Spacer(modifier = Modifier.height(6.dp))
        P2ActionRow(
            title = s.fsEditGamepadLayout,
            trailingText = if (s.isEn) "Position · Size · Per-key feel ›" else "位置 · 大小 · 单键手感 ›",
            onClick = onStartEditLayout,
        )
        Spacer(modifier = Modifier.height(6.dp))

        // Overall transparency (0% = fully opaque, 100% = fully transparent)
        val transparency = (1f - layout.alpha).coerceIn(0f, 1f)
        val transparencyPct = (transparency * 100f).roundToInt().coerceIn(0, 100)
        P2GamepadSliderRow(
            label = s.fsGpOpacity,
            valueText = "$transparencyPct%",
            fraction = transparency,
            onFractionChange = { f ->
                onLayoutChange(layout.withAlpha(1f - f.coerceIn(0f, 1f)))
            },
        )

        Spacer(modifier = Modifier.height(6.dp))

        // Game rumble strength (0%–100% / Off) with live preview
        val rumPct = (layout.rumbleStrength * 100f).roundToInt().coerceIn(0, 100)
        P2GamepadSliderRow(
            label = s.fsGpGameRumble,
            valueText = if (rumPct == 0) (if (s.isEn) "Off" else "关") else "$rumPct%",
            fraction = layout.rumbleStrength.coerceIn(0f, 1f),
            onFractionChange = { f ->
                val updated = layout.withRumbleStrength(f)
                onLayoutChange(updated)
                val now = SystemClock.elapsedRealtime()
                if (f > 0.01f && now - lastPreviewMs >= 160L) {
                    lastPreviewMs = now
                    VirtualGamepadHaptics.playRumblePreview(context, f)
                }
            },
        )

        P2MenuSep()

        // Real ViGEmBus driver status row
        val driverSub = when (gamepadDriverStatus) {
            GDRIVER_INSTALLED -> s.fsGpDriverReadySub
            GDRIVER_NOT_INSTALLED -> s.fsGpDriverMissingSub
            GDRIVER_INSTALLING -> s.fsGpDriverInstallingSub
            GDRIVER_FAILED -> gamepadDriverError.ifBlank { s.fsGpDriverFailedSub }
            else -> s.fsGpDriverUnknownSub
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = s.fsGpDriverTitle,
                    color = Color.White,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = driverSub,
                    color = if (gamepadDriverStatus == GDRIVER_FAILED) Color(0xFFFF6961) else Color(0x80EBEBF5),
                    fontSize = 11.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 2.dp),
                )
            }
            when (gamepadDriverStatus) {
                GDRIVER_INSTALLED -> {
                    P2StatusBadge(text = s.fsGpDriverReadyBadge, accentGreen = true)
                }
                GDRIVER_NOT_INSTALLED -> {
                    P2PillButton(
                        label = s.btnInstallGamepadDriver,
                        primary = true,
                        onClick = onInstallDriver,
                    )
                }
                GDRIVER_INSTALLING -> {
                    Box(
                        modifier = Modifier
                            .heightIn(min = 32.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(Color(0x14FFFFFF))
                            .border(0.75.dp, Color(0x1FFFFFFF), RoundedCornerShape(999.dp))
                            .padding(horizontal = 12.dp, vertical = 6.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        CircularProgressIndicator(
                            color = Color.White,
                            strokeWidth = 2.dp,
                            modifier = Modifier.size(14.dp),
                        )
                    }
                }
                GDRIVER_FAILED -> {
                    P2PillButton(
                        label = s.retry,
                        danger = true,
                        onClick = onInstallDriver,
                    )
                }
                else -> {
                    P2StatusBadge(text = s.fsGpDriverOldBadge, accentGreen = false)
                }
            }
        }
    }
}

@Composable
private fun ControlCenterSecurityPage(
    state: RcUiState,
    onBack: () -> Unit,
    onTogglePrivacyScreen: () -> Unit,
    onToggleAutoPrivacy: () -> Unit,
    onToggleLockOnDisconnect: () -> Unit,
    onSendCtrlAltDel: () -> Unit,
    onDisconnect: () -> Unit,
    onShowToast: (String) -> Unit,
) {
    val s = RcL10n.current
    val canTogglePrivacy = state.sessionPhase == SessionPhase.Connected &&
        state.privacyAllowed &&
        state.pendingPrivacy == null
    val lockForced = state.privacyScreen
    val privacySub = when {
        !state.privacyAllowed -> s.privacyNoPerm
        state.pendingPrivacy == true -> s.privacyStarting
        state.pendingPrivacy == false -> s.privacyStopping
        state.privacyScreen -> s.privacyOnDesc
        else -> s.privacyOffDesc
    }

    Column(modifier = Modifier.fillMaxWidth()) {
        P2SubHeader(title = s.fsNavSecurityTitle, onBack = onBack)

        P2ToggleRow(
            title = s.privacyScreen,
            subtitle = privacySub,
            checked = state.pendingPrivacy ?: state.privacyScreen,
            enabled = canTogglePrivacy,
            onCheckedChange = { onTogglePrivacyScreen() },
        )

        P2ToggleRow(
            title = s.privacyAutoEnable,
            subtitle = if (s.isEn) "Auto-enable privacy screen next time you connect" else "下次连入该主机时自动启用隐私屏",
            checked = state.vdisplayPref.autoPrivacy,
            enabled = state.privacyAllowed,
            onCheckedChange = { onToggleAutoPrivacy() },
        )

        P2ToggleRow(
            title = s.lockOnDisconnect,
            subtitle = when {
                lockForced -> s.fsPrivacyForcedLockSub
                state.hostMac -> s.fsLockOnDiscMacSub
                else -> s.fsLockOnDiscNormalSub
            },
            checked = state.vdisplayPref.lockOnDisconnect || lockForced,
            enabled = state.privacyAllowed && !lockForced,
            lockedBadge = if (lockForced) s.fsPrivacyLockedBadge else null,
            onDisabledClick = if (lockForced) {
                { onShowToast(s.fsPrivacyForcedLockSub) }
            } else {
                null
            },
            onCheckedChange = { onToggleLockOnDisconnect() },
        )

        P2MenuSep()

        if (state.hostMac) {
            P2ActionRow(
                title = s.fsForceQuitMac,
                trailingText = "⌥⌘Esc",
                onClick = onSendCtrlAltDel,
            )
        } else {
            P2ActionRow(
                title = s.fsSendCtrlAltDel,
                trailingText = s.fsSecurityScreenHint,
                onClick = onSendCtrlAltDel,
            )
        }
        Spacer(modifier = Modifier.height(6.dp))
        P2ActionRow(
            title = s.fsDisconnectRemote,
            danger = true,
            trailingIcon = Icons.Rounded.PowerSettingsNew,
            onClick = onDisconnect,
        )
    }
}

@Composable
private fun P2SubHeader(
    title: String,
    onBack: () -> Unit,
) {
    val s = RcL10n.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .clip(CircleShape)
                .background(Color(0x1AFFFFFF))
                .border(0.75.dp, Color(0x1FFFFFFF), CircleShape)
                .semantics { contentDescription = s.back }
                .liquidPress(pressedScale = 0.92f, onClick = onBack),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowLeft,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(17.dp),
            )
        }
        Text(
            text = title,
            color = Color.White,
            fontSize = 14.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
    P2MenuSep(verticalPadding = 0.dp)
    Spacer(modifier = Modifier.height(10.dp))
}

@Composable
private fun P2SubHeaderLinkRow(
    left: String,
    right: String,
    onRightClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 2.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = left,
            color = Color(0x8FEBEBF5),
            fontSize = 11.5.sp,
            lineHeight = 14.sp,
            fontWeight = FontWeight.Normal,
            maxLines = 1,
        )
        Spacer(modifier = Modifier.weight(1f))
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(999.dp))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onRightClick,
                )
                .padding(horizontal = 2.dp, vertical = 1.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = right,
                color = Color(0xBDFFFFFF),
                fontSize = 11.5.sp,
                lineHeight = 14.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = 176.dp),
            )
            Icon(
                imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                contentDescription = null,
                tint = Color(0x94FFFFFF),
                modifier = Modifier.size(14.dp),
            )
        }
    }
}

@Composable
private fun P2SectionLabel(text: String) {
    Text(
        text = text,
        color = Color(0x8FEBEBF5),
        fontSize = 11.5.sp,
        lineHeight = 14.sp,
        fontWeight = FontWeight.Normal,
        maxLines = 1,
        modifier = Modifier.padding(start = 2.dp, bottom = 4.dp),
    )
}

@Composable
private fun P2MenuSep(verticalPadding: Dp = 6.dp) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = verticalPadding)
            .height(0.75.dp)
            .background(Color(0x17FFFFFF)),
    )
}

@Composable
private fun P2NavRow(
    icon: ImageVector,
    title: String,
    subtitle: String? = null,
    summary: String,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .liquidPress(pressedScale = 0.98f, onClick = onClick)
            .padding(horizontal = 4.dp, vertical = 5.5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        Box(
            modifier = Modifier
                .size(26.dp)
                .clip(CircleShape)
                .background(Color(0x17FFFFFF)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = Color(0xE6FFFFFF),
                modifier = Modifier.size(14.dp),
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                color = Color.White,
                fontSize = 13.sp,
                lineHeight = 16.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!subtitle.isNullOrEmpty()) {
                Text(
                    text = subtitle,
                    color = Color(0x80EBEBF5),
                    fontSize = 11.sp,
                    lineHeight = 14.5.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = summary,
                color = Color(0x94EBEBF5),
                fontSize = 11.5.sp,
                lineHeight = 14.sp,
                maxLines = 1,
            )
            Icon(
                imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                contentDescription = null,
                tint = Color(0x8CEBEBF5),
                modifier = Modifier.size(14.dp),
            )
        }
    }
}

@Composable
private fun P2ToggleRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    subtitle: String? = null,
    enabled: Boolean = true,
    lockedBadge: String? = null,
    onDisabledClick: (() -> Unit)? = null,
) {
    val haptics = LocalHapticFeedback.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .alpha(if (enabled || lockedBadge != null) 1f else 0.55f)
            .clip(RoundedCornerShape(10.dp))
            .then(
                when {
                    enabled -> Modifier
                        .semantics { role = Role.Switch }
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                        ) {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onCheckedChange(!checked)
                        }
                    onDisabledClick != null -> Modifier.clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClick = onDisabledClick,
                    )
                    else -> Modifier
                },
            )
            .padding(horizontal = 4.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = title,
                    color = Color.White,
                    fontSize = 13.sp,
                    lineHeight = 16.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (lockedBadge != null) {
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(Color(0x1AFFFFFF))
                            .padding(horizontal = 7.dp, vertical = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(3.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Lock,
                            contentDescription = null,
                            tint = Color(0xC7FFFFFF),
                            modifier = Modifier.size(10.dp),
                        )
                        Text(
                            text = lockedBadge,
                            color = Color(0xC7FFFFFF),
                            fontSize = 11.sp,
                            lineHeight = 13.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                        )
                    }
                }
            }
            if (!subtitle.isNullOrEmpty()) {
                Text(
                    text = subtitle,
                    color = Color(0x80EBEBF5),
                    fontSize = 11.sp,
                    lineHeight = 14.5.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 1.dp),
                )
            }
        }
        P2Switch(
            checked = checked,
            enabled = enabled,
            interactive = false,
            onCheckedChange = onCheckedChange,
            onDisabledClick = onDisabledClick,
        )
    }
}

@Composable
private fun P2ActionRow(
    title: String,
    trailingText: String? = null,
    trailingIcon: ImageVector? = null,
    danger: Boolean = false,
    onClick: () -> Unit,
) {
    val bg = if (danger) Color(0x14FF453A) else Color(0x0FFFFFFF)
    val border = if (danger) Color(0x33FF453A) else Color(0x14FFFFFF)
    val contentColor = if (danger) Color(0xFFFF6961) else Color.White

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(bg)
            .border(0.75.dp, border, RoundedCornerShape(14.dp))
            .liquidPress(pressedScale = 0.98f, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = title,
            color = contentColor,
            fontSize = 12.5.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        if (trailingText != null) {
            Text(
                text = trailingText,
                color = contentColor.copy(alpha = 0.58f),
                fontSize = 11.5.sp,
                maxLines = 1,
            )
        }
        if (trailingIcon != null) {
            Icon(
                imageVector = trailingIcon,
                contentDescription = null,
                tint = contentColor,
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

@Composable
private fun P2PillButton(
    label: String,
    primary: Boolean = false,
    danger: Boolean = false,
    onClick: () -> Unit,
) {
    val bg = when {
        primary -> Color.White
        danger -> Color(0x1FFF453A)
        else -> Color(0x1FFFFFFF)
    }
    val border = when {
        primary -> Color.White
        danger -> Color(0x3DFF453A)
        else -> Color(0x24FFFFFF)
    }
    val textColor = when {
        primary -> Color(0xFF111111)
        danger -> Color(0xFFFF6961)
        else -> Color.White
    }
    Box(
        modifier = Modifier
            .heightIn(min = 32.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(bg)
            .border(0.75.dp, border, RoundedCornerShape(999.dp))
            .liquidPress(pressedScale = 0.94f, onClick = onClick)
            .padding(horizontal = 11.dp, vertical = 5.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            color = textColor,
            fontSize = 11.5.sp,
            fontWeight = if (primary) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
        )
    }
}

@Composable
private fun P2StatusBadge(
    text: String,
    accentGreen: Boolean,
) {
    val bg = if (accentGreen) Color(0x1F30D158) else Color(0x14FFFFFF)
    val border = if (accentGreen) Color(0x4030D158) else Color(0x1FFFFFFF)
    val color = if (accentGreen) Color(0xFF30D158) else Color(0xD1EBEBF5)
    Box(
        modifier = Modifier
            .heightIn(min = 28.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(bg)
            .border(0.75.dp, border, RoundedCornerShape(999.dp))
            .padding(horizontal = 11.dp, vertical = 4.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            color = color,
            fontSize = 11.5.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
        )
    }
}

@Composable
private fun P2Switch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    enabled: Boolean = true,
    interactive: Boolean = true,
    onDisabledClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val haptics = LocalHapticFeedback.current
    val trackW = 36.dp
    val trackH = 20.dp
    val pad = 2.dp
    val knobSize = 16.dp
    val track by animateColorAsState(
        targetValue = if (checked) Color(0xE8FFFFFF) else Color(0x22FFFFFF),
        animationSpec = tween(180),
        label = "p2SwitchTrack",
    )
    val rim by animateColorAsState(
        targetValue = if (checked) Color(0x00FFFFFF) else Color(0x2AFFFFFF),
        animationSpec = tween(180),
        label = "p2SwitchRim",
    )
    val knobColor by animateColorAsState(
        targetValue = if (checked) Color(0xFF18191D) else Color(0xB8FFFFFF),
        animationSpec = tween(180),
        label = "p2SwitchKnobColor",
    )
    val knobX by animateDpAsState(
        targetValue = if (checked) trackW - pad * 2 - knobSize else 0.dp,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = 460f),
        label = "p2SwitchKnobX",
    )
    Box(
        modifier = modifier
            .size(width = trackW, height = trackH)
            .alpha(if (enabled) 1f else 0.68f)
            .clip(CircleShape)
            .background(track)
            .border(0.75.dp, rim, CircleShape)
            .then(
                if (interactive) {
                    Modifier.clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {
                        if (enabled) {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onCheckedChange(!checked)
                        } else {
                            onDisabledClick?.invoke()
                        }
                    }
                } else {
                    Modifier
                },
            )
            .padding(pad),
    ) {
        Box(
            modifier = Modifier
                .offset(x = knobX)
                .size(knobSize)
                .clip(CircleShape)
                .background(knobColor),
        )
    }
}

@Composable
private fun P2SegmentedBar(
    options: List<Pair<Int, String>>,
    selectedValue: Int,
    onSelect: (Int) -> Unit,
    compactText: Boolean = false,
    modifier: Modifier = Modifier,
) {
    if (options.isEmpty()) return
    val currentOnSelect by rememberUpdatedState(onSelect)
    val haptics = LocalHapticFeedback.current
    val selectedIndex = options.indexOfFirst { it.first == selectedValue }.coerceAtLeast(0)
    val thumbPosState = animateFloatAsState(
        targetValue = selectedIndex.toFloat(),
        animationSpec = spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow),
        label = "p2SegThumb",
    )
    val density = LocalDensity.current
    var rowHeightPx by remember { mutableIntStateOf(0) }
    val pillShape = RoundedCornerShape(999.dp)
    BoxWithConstraints(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 34.dp)
            .clip(pillShape)
            .background(Color(0x13FFFFFF))
            .border(0.75.dp, Color(0x17FFFFFF), pillShape)
            .padding(3.dp),
    ) {
        val segW = maxWidth / options.size
        val thumbH = if (rowHeightPx > 0) with(density) { rowHeightPx.toDp() } else 28.dp
        Box(
            modifier = Modifier
                .align(Alignment.CenterStart)
                .offset { IntOffset((segW.toPx() * thumbPosState.value).roundToInt(), 0) }
                .width(segW)
                .height(thumbH)
                .clip(pillShape)
                .background(
                    Brush.verticalGradient(
                        listOf(Color(0x42FFFFFF), Color(0x24FFFFFF)),
                    ),
                )
                .border(0.75.dp, Color(0x38FFFFFF), pillShape),
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .onSizeChanged { rowHeightPx = it.height },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            options.forEachIndexed { i, (value, label) ->
                key(value) {
                    val selected = i == selectedIndex
                    val showSep = i > 0 && i != selectedIndex && i - 1 != selectedIndex
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .heightIn(min = 28.dp)
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null,
                            ) {
                                if (!selected) {
                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    currentOnSelect(value)
                                }
                            }
                            .padding(horizontal = 3.dp, vertical = 5.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (showSep) {
                            Box(
                                modifier = Modifier
                                    .align(Alignment.CenterStart)
                                    .width(0.75.dp)
                                    .height(14.dp)
                                    .background(Color(0x1FFFFFFF)),
                            )
                        }
                        Text(
                            text = label,
                            color = if (selected) Color.White else Color(0xADFFFFFF),
                            fontSize = if (compactText) 11.sp else 11.5.sp,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun P2AudioSliderRow(
    label: String,
    volume: Int,
    active: Boolean,
    mutedAccent: Color,
    onToggleMute: () -> Unit,
    onSetVolume: (Int, Boolean) -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    val currentOnSetVolume by rememberUpdatedState(onSetVolume)
    var dragging by remember { mutableStateOf(false) }
    var dragFraction by remember { mutableStateOf(volume / 100f) }

    val shownVolume = if (dragging) (dragFraction * 100f).roundToInt().coerceIn(0, 100) else volume
    val activeFraction = if (dragging) dragFraction.coerceIn(0f, 1f) else (volume / 100f).coerceIn(0f, 1f)
    val isNowActive = if (dragging) shownVolume > 0 else active

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(
            modifier = Modifier
                .size(32.dp)
                .clip(CircleShape)
                .liquidPress(pressedScale = 0.88f, onClick = onToggleMute),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = if (isNowActive) {
                    Icons.AutoMirrored.Rounded.VolumeUp
                } else {
                    Icons.AutoMirrored.Rounded.VolumeOff
                },
                contentDescription = label,
                tint = if (isNowActive) RcInk.primary else mutedAccent,
                modifier = Modifier.size(15.dp),
            )
        }
        Text(
            text = label,
            color = Color(0xB8EBEBF5),
            fontSize = 11.5.sp,
            lineHeight = 14.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.widthIn(min = 56.dp, max = 82.dp),
        )
        P2Slider(
            fraction = activeFraction,
            dragging = dragging,
            accentColor = if (isNowActive) Color(0xFFF5F5F7) else mutedAccent,
            onDragStart = { frac ->
                dragging = true
                dragFraction = frac
                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                currentOnSetVolume((frac * 100f).roundToInt().coerceIn(0, 100), false)
            },
            onDragMove = { frac, changed ->
                dragFraction = frac
                if (changed) {
                    currentOnSetVolume((frac * 100f).roundToInt().coerceIn(0, 100), false)
                }
            },
            onDragEnd = { frac ->
                dragging = false
                dragFraction = frac
                currentOnSetVolume((frac * 100f).roundToInt().coerceIn(0, 100), true)
            },
            modifier = Modifier.weight(1f),
        )
        Text(
            text = "$shownVolume%",
            color = RcInk.primary,
            fontSize = 11.5.sp,
            lineHeight = 14.sp,
            style = TextStyle(fontFeatureSettings = "tnum"),
            textAlign = TextAlign.End,
            maxLines = 1,
            modifier = Modifier.widthIn(min = 34.dp),
        )
    }
}

@Composable
private fun P2GamepadSliderRow(
    label: String,
    valueText: String,
    fraction: Float,
    onFractionChange: (Float) -> Unit,
) {
    val currentOnChange by rememberUpdatedState(onFractionChange)
    var dragging by remember { mutableStateOf(false) }

    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(
            text = label,
            color = Color(0x8FEBEBF5),
            fontSize = 11.5.sp,
            modifier = Modifier.padding(start = 2.dp),
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            P2Slider(
                fraction = fraction,
                dragging = dragging,
                accentColor = Color(0xFFF5F5F7),
                onDragStart = { frac ->
                    dragging = true
                    currentOnChange(frac)
                },
                onDragMove = { frac, _ ->
                    currentOnChange(frac)
                },
                onDragEnd = { frac ->
                    dragging = false
                    currentOnChange(frac)
                },
                modifier = Modifier.weight(1f),
            )
            Text(
                text = valueText,
                color = RcInk.primary,
                fontSize = 12.sp,
                style = TextStyle(fontFeatureSettings = "tnum"),
                textAlign = TextAlign.End,
                maxLines = 1,
                modifier = Modifier.widthIn(min = 36.dp),
            )
        }
    }
}

@Composable
private fun P2TrackpadHapticSliderRow(
    label: String,
    offLabel: String,
    pct: Int,
    onPctChange: (Int) -> Unit,
) {
    val context = LocalContext.current
    val currentOnPctChange by rememberUpdatedState(onPctChange)
    val clampedPct = pct.coerceIn(0, 100)
    val isActive = clampedPct > 0
    var dragging by remember { mutableStateOf(false) }
    var lastPreviewPct by remember { mutableStateOf(clampedPct) }
    var lastPreviewMs by remember { mutableLongStateOf(0L) }

    fun applyFraction(frac: Float, preview: Boolean) {
        val nextPct = (frac.coerceIn(0f, 1f) * 100f).roundToInt().coerceIn(0, 100)
        currentOnPctChange(nextPct)
        if (preview && nextPct > 0 && nextPct != lastPreviewPct) {
            val now = SystemClock.uptimeMillis()
            if (now - lastPreviewMs >= 38L) {
                lastPreviewMs = now
                lastPreviewPct = nextPct
                VirtualGamepadHaptics.playTrackpadDotGrain(context, nextPct / 100f)
            }
        } else if (nextPct == 0) {
            lastPreviewPct = 0
        }
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 2.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = label,
            color = Color.White,
            fontSize = 13.sp,
            fontWeight = FontWeight.Normal,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        P2Slider(
            fraction = (clampedPct / 100f).coerceIn(0f, 1f),
            dragging = dragging,
            accentColor = if (isActive) Color(0xFFF5F5F7) else RcInk.secondary,
            onDragStart = { frac ->
                dragging = true
                lastPreviewPct = -1
                applyFraction(frac, preview = true)
            },
            onDragMove = { frac, _ ->
                applyFraction(frac, preview = true)
            },
            onDragEnd = { frac ->
                dragging = false
                applyFraction(frac, preview = false)
            },
            modifier = Modifier.weight(1f),
        )
        Text(
            text = if (isActive) "$clampedPct%" else offLabel,
            color = if (isActive) RcInk.primary else Color(0x80EBEBF5),
            fontSize = 11.5.sp,
            style = TextStyle(fontFeatureSettings = "tnum"),
            textAlign = TextAlign.End,
            maxLines = 1,
            modifier = Modifier.widthIn(min = 34.dp),
        )
    }
}

@Composable
internal fun P2Slider(
    fraction: Float,
    dragging: Boolean,
    accentColor: Color,
    onDragStart: (Float) -> Unit,
    onDragMove: (Float, Boolean) -> Unit,
    onDragEnd: (Float) -> Unit,
    modifier: Modifier = Modifier,
    trackColor: Color = RcInk.fill,
    thumbBorderColor: Color? = null,
) {
    val thumbSize = 17.dp
    val trackHeight = 4.dp
    val density = LocalDensity.current
    val thumbRadiusPx = with(density) { (thumbSize / 2).toPx() }
    val currentOnStart by rememberUpdatedState(onDragStart)
    val currentOnMove by rememberUpdatedState(onDragMove)
    val currentOnEnd by rememberUpdatedState(onDragEnd)
    val thumbScale by animateFloatAsState(
        targetValue = if (dragging) 1.12f else 1f,
        animationSpec = spring(dampingRatio = 0.8f, stiffness = Spring.StiffnessMediumLow),
        label = "p2SliderThumb",
    )

    BoxWithConstraints(
        modifier = modifier
            .height(28.dp)
            .pointerInput(thumbRadiusPx) {
                fun xToFraction(xPx: Float): Float {
                    val travel = (size.width.toFloat() - 2f * thumbRadiusPx).coerceAtLeast(1f)
                    return ((xPx - thumbRadiusPx) / travel).coerceIn(0f, 1f)
                }

                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    down.consume()
                    var lastFrac = xToFraction(down.position.x)
                    var lastPct = (lastFrac * 100f).roundToInt().coerceIn(0, 100)
                    currentOnStart(lastFrac)
                    try {
                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id }
                                ?: event.changes.firstOrNull()
                                ?: break
                            if (!change.pressed) {
                                change.consume()
                                break
                            }
                            if (change.positionChange() != androidx.compose.ui.geometry.Offset.Zero) {
                                change.consume()
                                lastFrac = xToFraction(change.position.x)
                                val pct = (lastFrac * 100f).roundToInt().coerceIn(0, 100)
                                val changed = pct != lastPct
                                lastPct = pct
                                currentOnMove(lastFrac, changed)
                            }
                        }
                    } finally {
                        currentOnEnd(lastFrac)
                    }
                }
            },
        contentAlignment = Alignment.CenterStart,
    ) {
        val clamped = fraction.coerceIn(0f, 1f)
        val usableWidth = (maxWidth - thumbSize).coerceAtLeast(0.dp)

        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(trackHeight)
                .align(Alignment.Center),
        ) {
            val r = size.height / 2f
            drawRoundRect(
                color = trackColor,
                cornerRadius = CornerRadius(r, r),
                size = size,
            )
            val travelPx = (size.width - 2f * thumbRadiusPx).coerceAtLeast(0f)
            val fillWidth = (thumbRadiusPx + travelPx * clamped).coerceIn(0f, size.width)
            if (clamped > 0f && fillWidth > 0f) {
                drawRoundRect(
                    color = accentColor,
                    cornerRadius = CornerRadius(r, r),
                    size = Size(fillWidth, size.height),
                )
            }
        }

        Box(
            modifier = Modifier
                .offset(x = usableWidth * clamped)
                .size(thumbSize)
                .scale(thumbScale)
                .shadow(3.dp, CircleShape)
                .clip(CircleShape)
                .background(Color.White)
                .then(
                    if (thumbBorderColor != null) {
                        Modifier.border(0.5.dp, thumbBorderColor, CircleShape)
                    } else {
                        Modifier
                    },
                ),
        )
    }
}
