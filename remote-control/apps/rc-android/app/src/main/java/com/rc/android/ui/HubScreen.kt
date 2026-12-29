package com.rc.android.ui

import android.net.Uri
import android.text.format.Formatter
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.outlined.DesktopMac
import androidx.compose.material.icons.outlined.DesktopWindows
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.OpenInFull
import androidx.compose.material.icons.rounded.PowerSettingsNew
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.ScreenRotation
import androidx.compose.material.icons.rounded.TextFields
import androidx.compose.material.icons.rounded.UploadFile
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.model.LiveStats
import com.rc.android.model.RcUiState
import com.rc.android.model.SessionPhase
import com.rc.android.state.ActiveFileSend
import com.rc.android.state.FileSendPhase
import com.rc.android.state.HUB_CHECKING_WAKE_GATE_MS
import com.rc.android.state.HubHeroActionKind
import com.rc.android.state.HubHeroPresentation
import com.rc.android.state.HubHeroSecondaryKind
import com.rc.android.state.HubHeroTone
import com.rc.android.state.MacAiProviderQuota
import com.rc.android.state.MacAiTaskItem
import com.rc.android.state.MacHubSnapshotState
import com.rc.android.state.MacHubTelemetryParser
import com.rc.android.state.RcViewModel
import com.rc.android.state.computeTransferBytesPerSec
import com.rc.android.state.formatTransferRate
import com.rc.android.state.isHubRemoteActionReady
import com.rc.android.state.resolveHubHeroState
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

private enum class HubTransferLayoutStyle {
    /** Folded phone: unified single-surface 2x2 grid with hairline dividers (compact, zero box noise). */
    PhoneUnified2x2,

    /** Unfolded portrait & non-Mac landscape fallback: 4-across single-row bar. */
    SingleRowFour,

    /** Unfolded landscape Pad left pane: spacious 2x2 tiles. */
    PadTwoByTwo,
}

private enum class HubControlsLayoutStyle {
    /** Folded phone & Pad left pane: compact 2-row card without verbose subtitles. */
    TwoRowCompact,

    /** Unfolded portrait: single combined horizontal row (virtual display pills left + lock button right). */
    SingleRowCombined,
}

private enum class HubAiCockpitMode {
    /** Folded phone: single column, idle tasks collapse to 1-line strip, max 4 items. */
    PhoneSingleColumn,

    /** Unfolded portrait: 2-column equal-height cockpit (Tasks left | Quota right), max 6 items. */
    PortraitTwoColumnEqualHeight,

    /** Unfolded landscape Pad right pane: stacked Tasks (max 8) + full Quota (2-col grid when >= 500dp). */
    PadRightPane,
}

/**
 * 3-state foldable Mac Cockpit (`HubScreen`).
 *
 * Strictly ordered by user frequency:
 * - L1 · Connection & Power Hero (sole primary CTA: Fullscreen / Resume / Wake / Retry + attention banner).
 * - L2 · High-frequency zero-desktop tools (Quick Transfer + Mac minimalist controls).
 * - L3 · Mac AI real-time cockpit (Active Tasks + Quota; offline noise-reduced & idle-collapsed).
 *
 * Differentiated across all 3 foldable form modes:
 * - [MobileFormMode.FoldedPhone]: compact single-column (`maxW=600dp, pad=16dp`), L1+L2 above the fold.
 * - [MobileFormMode.UnfoldedPortrait]: horizontal Hero + 1x4 transfer + 1-row Mac controls + 2-col AI (`maxW=760dp, pad=20dp`).
 * - [MobileFormMode.UnfoldedLandscape]: Pad 2-pane cockpit (`maxW=1080dp, pad=24dp`; 43% Control Deck | 57% AI Cockpit).
 */
@Composable
internal fun HubScreen(
    state: RcUiState,
    liveStats: State<LiveStats>,
    hubSnapshot: MacHubSnapshotState?,
    onBackToDevices: () -> Unit,
    onEnterFullscreen: () -> Unit,
    onWakeDevice: () -> Unit,
    onRetryDevice: () -> Unit,
    onCancelConnect: () -> Unit,
    onDisconnectKeepingHub: () -> Unit,
    onRefreshHub: () -> Unit,
    onSendFiles: (List<Uri>) -> Unit,
    onSendClipboard: () -> Unit,
    onSendText: (String) -> Boolean,
    onOpenRemoteFiles: () -> Unit,
    onMacAction: (action: String, successToast: String, onResult: (Boolean) -> Unit) -> Unit,
    onShowToast: (String) -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val haptics = LocalHapticFeedback.current
    val posture = LocalMobileFormPosture.current
    val scope = rememberCoroutineScope()
    val activeDev = state.activeDevice ?: return
    val liveDevice = state.devices.firstOrNull { it.id == activeDev.id } ?: activeDev
    val deviceMissing = state.activeDeviceMissing
    val wakeTimedOut = state.hubWakeTimedOutPeer == liveDevice.id
    val stats = liveStats.value
    val isSessionLive = state.sessionPhase == SessionPhase.Connected || state.sessionPhase == SessionPhase.Paused
    val activeSnapshot = hubSnapshot?.takeIf { it.peer == liveDevice.id }
    val isMacHost = state.hostMac ||
        activeSnapshot?.telemetry != null ||
        liveDevice.name.contains("mac", ignoreCase = true)

    val activeSends by RcViewModel.activeFileSends.collectAsState()
    val peerSends = remember(activeSends, liveDevice.id) {
        activeSends.values
            .filter { it.peer == liveDevice.id }
            .sortedByDescending { it.startedAtMs }
    }

    var textDialogOpen by remember { mutableStateOf(false) }
    var selectedOrient by remember(liveDevice.id) { mutableStateOf<String?>(null) }
    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) onSendFiles(uris)
    }

    var checkingElapsedMs by remember(liveDevice.id, liveDevice.status) {
        mutableLongStateOf(0L)
    }
    LaunchedEffect(liveDevice.id, liveDevice.status, liveDevice.waking) {
        if (!liveDevice.isOnline && !liveDevice.waking && liveDevice.status == "checking") {
            checkingElapsedMs = 0L
            delay(HUB_CHECKING_WAKE_GATE_MS)
            checkingElapsedMs = HUB_CHECKING_WAKE_GATE_MS
        } else {
            checkingElapsedMs = 0L
        }
    }

    val linkHealth = remember(liveDevice, stats, s.isEn) {
        MacHubTelemetryParser.evaluateLinkHealth(liveDevice, stats, s.isEn)
    }
    val hero = remember(
        liveDevice,
        deviceMissing,
        state.sessionPhase,
        state.sessionMessage,
        linkHealth,
        checkingElapsedMs,
        wakeTimedOut,
        s,
    ) {
        resolveHubHeroState(
            device = liveDevice,
            deviceMissing = deviceMissing,
            sessionPhase = state.sessionPhase,
            sessionMessage = state.sessionMessage,
            linkHealth = linkHealth,
            checkingElapsedMs = checkingElapsedMs,
            wakeTimedOut = wakeTimedOut,
            strings = s,
        )
    }
    val remoteActionReady = isHubRemoteActionReady(liveDevice, state.sessionPhase, deviceMissing)
    val offlineActionToast = when {
        deviceMissing -> s.hubDeviceRemovedHint
        hero.canWakeNow -> s.hubActionOfflineWakeToast
        else -> s.hubActionOfflineToast
    }
    val attentionTaskCount = if (isMacHost) {
        activeSnapshot?.telemetry?.attentionTaskCount ?: 0
    } else {
        0
    }

    var prevHeroOnline by remember(liveDevice.id) { mutableStateOf<Boolean?>(null) }
    LaunchedEffect(liveDevice.id, hero.isHostOnline) {
        val prev = prevHeroOnline
        prevHeroOnline = hero.isHostOnline
        if (prev == false && hero.isHostOnline) {
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        }
    }

    val onPickFiles: () -> Unit = {
        if (!remoteActionReady) onShowToast(offlineActionToast) else filePicker.launch(arrayOf("*/*"))
    }
    val onSendClipboardGuarded: () -> Unit = {
        if (!remoteActionReady) onShowToast(offlineActionToast) else onSendClipboard()
    }
    val onOpenSendTextGuarded: () -> Unit = {
        if (!remoteActionReady) onShowToast(offlineActionToast) else textDialogOpen = true
    }
    val onOpenRemoteFilesGuarded: () -> Unit = {
        when {
            !remoteActionReady -> onShowToast(offlineActionToast)
            !liveDevice.remembered && !isSessionLive -> onShowToast(s.hubBrowseNeedRememberToast)
            else -> onOpenRemoteFiles()
        }
    }

    val glassBackdrop = rememberGlassBackdrop()
    val singleColListState = rememberLazyListState()

    Box(modifier = Modifier.fillMaxSize()) {
        AmbientWallpaperBackground()

        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .windowInsetsPadding(
                    WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom),
                ),
        ) {
            val availableWidth = maxWidth
            val layoutSpec = remember(availableWidth, posture.mode) {
                computeHomeLayoutSpec(availableWidth, posture.mode)
            }
            val usePadTwoPane = layoutSpec.usePadTwoPane && isMacHost
            val isUnfoldedPortrait = posture.isUnfoldedPortrait
            val isUnfoldedFallback = posture.isUnfoldedLandscape && !usePadTwoPane

            val hubContainerSpec = remember(layoutSpec, posture.mode, usePadTwoPane) {
                when {
                    usePadTwoPane -> layoutSpec.copy(
                        maxContentWidth = 1080.dp,
                        horizontalPadding = 24.dp,
                        sectionGap = 16.dp,
                    )
                    posture.isUnfoldedLandscape -> layoutSpec.copy(
                        maxContentWidth = 720.dp,
                        horizontalPadding = 24.dp,
                        sectionGap = 16.dp,
                    )
                    posture.isUnfoldedPortrait -> layoutSpec.copy(
                        maxContentWidth = 760.dp,
                        horizontalPadding = 20.dp,
                        sectionGap = 14.dp,
                    )
                    else -> layoutSpec.copy(
                        widthClass = HomeWidthClass.Compact,
                        columns = 1,
                        maxContentWidth = 600.dp,
                        horizontalPadding = 16.dp,
                        sectionGap = 14.dp,
                        cardCornerRadius = HomeLayoutDefaults.CompactCardRadius,
                    )
                }
            }
            val listHorizontalPadding = hubContainerSpec.effectiveHorizontalPadding(availableWidth)

            Column(modifier = Modifier.fillMaxSize()) {
                // Single-row compact top bar strictly aligned to active Hub container track
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding(),
                ) {
                    HomeAlignedContainer(spec = hubContainerSpec) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 52.dp)
                                .padding(vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            NavBackButton(onClick = onBackToDevices)
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = liveDevice.name,
                                    color = c.label,
                                    fontSize = 17.sp,
                                    fontWeight = FontWeight.Bold,
                                    letterSpacing = (-0.25).sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            if (isSessionLive) {
                                Box(
                                    modifier = Modifier
                                        .heightIn(min = 34.dp)
                                        .clip(RoundedCornerShape(999.dp))
                                        .background(c.bgField)
                                        .liquidPress(pressedScale = 0.94f, onClick = onDisconnectKeepingHub)
                                        .padding(horizontal = 12.dp, vertical = 6.dp),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Text(
                                        text = s.hubDisconnectShort,
                                        color = c.redText,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                }
                            }
                            LiquidNavCircleButton(
                                onClick = onRefreshHub,
                                contentDescription = s.fileRefresh,
                                size = 36.dp,
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Refresh,
                                    contentDescription = null,
                                    tint = c.label,
                                    modifier = Modifier.size(17.dp),
                                )
                            }
                        }
                    }
                }

                if (usePadTwoPane) {
                    // Pad 2-Pane Cockpit: Left 43% Control & Action Deck | Right 57% Mac AI Real-Time Cockpit
                    Row(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = listHorizontalPadding),
                        horizontalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        LazyColumn(
                            modifier = Modifier
                                .weight(0.43f)
                                .fillMaxHeight(),
                            contentPadding = PaddingValues(top = 6.dp, bottom = 36.dp),
                            verticalArrangement = Arrangement.spacedBy(hubContainerSpec.sectionGap),
                        ) {
                            item(key = "hub_hero") {
                                HubHeroCard(
                                    hero = hero,
                                    isMacHost = isMacHost,
                                    spec = hubContainerSpec,
                                    horizontalLayout = false,
                                    compactVertical = false,
                                    onEnterFullscreen = onEnterFullscreen,
                                    onWakeDevice = onWakeDevice,
                                    onRetryDevice = onRetryDevice,
                                    onCancelConnect = onCancelConnect,
                                    onBackToDevices = onBackToDevices,
                                )
                            }

                            item(key = "hub_transfer") {
                                HubTransferSection(
                                    spec = hubContainerSpec,
                                    layoutStyle = HubTransferLayoutStyle.PadTwoByTwo,
                                    peerSends = peerSends,
                                    peerName = liveDevice.name,
                                    remoteReady = remoteActionReady,
                                    onPickFiles = onPickFiles,
                                    onSendClipboard = onSendClipboardGuarded,
                                    onOpenSendText = onOpenSendTextGuarded,
                                    onOpenRemoteFiles = onOpenRemoteFilesGuarded,
                                )
                            }

                            item(key = "hub_controls") {
                                HubMacControlsSection(
                                    selectedOrient = selectedOrient,
                                    onSelectedOrientChange = { selectedOrient = it },
                                    remoteReady = remoteActionReady,
                                    offlineToast = offlineActionToast,
                                    spec = hubContainerSpec,
                                    layoutStyle = HubControlsLayoutStyle.TwoRowCompact,
                                    onMacAction = onMacAction,
                                    onShowToast = onShowToast,
                                )
                            }
                        }

                        BoxWithConstraints(
                            modifier = Modifier
                                .weight(0.57f)
                                .fillMaxHeight(),
                        ) {
                            val rightPaneTwoColProviders = maxWidth >= 500.dp
                            LazyColumn(
                                modifier = Modifier.fillMaxSize(),
                                contentPadding = PaddingValues(top = 6.dp, bottom = 36.dp),
                                verticalArrangement = Arrangement.spacedBy(hubContainerSpec.sectionGap),
                            ) {
                                item(key = "hub_ai_cockpit") {
                                    HubAiCockpitSection(
                                        snapshot = activeSnapshot,
                                        isHostOnline = hero.isHostOnline,
                                        spec = hubContainerSpec,
                                        mode = HubAiCockpitMode.PadRightPane,
                                        maxTasks = layoutSpec.hubAiMaxItems,
                                        maxProviders = Int.MAX_VALUE,
                                        twoColumnProviders = rightPaneTwoColProviders,
                                        onRefresh = onRefreshHub,
                                    )
                                }
                            }
                        }
                    }
                } else {
                    // Single-column flow: FoldedPhone / UnfoldedPortrait / UnfoldedLandscape fallback
                    val wideSingleCol = (isUnfoldedPortrait || isUnfoldedFallback) && availableWidth >= 520.dp
                    val transferStyle = if (wideSingleCol) {
                        HubTransferLayoutStyle.SingleRowFour
                    } else {
                        HubTransferLayoutStyle.PhoneUnified2x2
                    }
                    val controlsStyle = if (wideSingleCol) {
                        HubControlsLayoutStyle.SingleRowCombined
                    } else {
                        HubControlsLayoutStyle.TwoRowCompact
                    }
                    val aiMode = if (wideSingleCol) {
                        HubAiCockpitMode.PortraitTwoColumnEqualHeight
                    } else {
                        HubAiCockpitMode.PhoneSingleColumn
                    }
                    // Index of the AI cockpit item in this LazyColumn for smooth attention-banner jump.
                    val aiItemIndex = if (isMacHost) 3 else -1

                    LazyColumn(
                        state = singleColListState,
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(
                            start = listHorizontalPadding,
                            end = listHorizontalPadding,
                            top = 6.dp,
                            bottom = 36.dp,
                        ),
                        verticalArrangement = Arrangement.spacedBy(hubContainerSpec.sectionGap),
                    ) {
                        // L1: Hero Card (+ compact 1-line AI attention banner when approvals are waiting)
                        item(key = "hub_hero") {
                            Column(
                                modifier = Modifier.fillMaxWidth(),
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                HubHeroCard(
                                    hero = hero,
                                    isMacHost = isMacHost,
                                    spec = hubContainerSpec,
                                    horizontalLayout = wideSingleCol,
                                    compactVertical = posture.isFoldedPhone,
                                    onEnterFullscreen = onEnterFullscreen,
                                    onWakeDevice = onWakeDevice,
                                    onRetryDevice = onRetryDevice,
                                    onCancelConnect = onCancelConnect,
                                    onBackToDevices = onBackToDevices,
                                )

                                AnimatedVisibility(
                                    visible = isMacHost && attentionTaskCount > 0,
                                    enter = fadeIn(tween(200, easing = RcMotion.EaseOut)) +
                                        expandVertically(tween(200, easing = RcMotion.EaseOut)),
                                    exit = fadeOut(tween(140, easing = RcMotion.EaseExit)) +
                                        shrinkVertically(tween(140, easing = RcMotion.EaseExit)),
                                ) {
                                    HubAiAttentionBanner(
                                        count = attentionTaskCount,
                                        onClick = {
                                            if (aiItemIndex >= 0) {
                                                scope.launch {
                                                    singleColListState.animateScrollToItem(aiItemIndex)
                                                }
                                            }
                                        },
                                    )
                                }
                            }
                        }

                        // L2a: High-frequency Bidirectional Quick Transfer (+ Inline Active Uploads)
                        item(key = "hub_transfer") {
                            HubTransferSection(
                                spec = hubContainerSpec,
                                layoutStyle = transferStyle,
                                peerSends = peerSends,
                                peerName = liveDevice.name,
                                remoteReady = remoteActionReady,
                                onPickFiles = onPickFiles,
                                onSendClipboard = onSendClipboardGuarded,
                                onOpenSendText = onOpenSendTextGuarded,
                                onOpenRemoteFiles = onOpenRemoteFilesGuarded,
                            )
                        }

                        // L2b: Mac Minimalist Quick Controls (zero verbose subtitles)
                        if (isMacHost) {
                            item(key = "hub_controls") {
                                HubMacControlsSection(
                                    selectedOrient = selectedOrient,
                                    onSelectedOrientChange = { selectedOrient = it },
                                    remoteReady = remoteActionReady,
                                    offlineToast = offlineActionToast,
                                    spec = hubContainerSpec,
                                    layoutStyle = controlsStyle,
                                    onMacAction = onMacAction,
                                    onShowToast = onShowToast,
                                )
                            }
                        }

                        // L3: Mac AI Real-Time Cockpit (Tasks + Quota)
                        if (isMacHost) {
                            item(key = "hub_ai_cockpit") {
                                HubAiCockpitSection(
                                    snapshot = activeSnapshot,
                                    isHostOnline = hero.isHostOnline,
                                    spec = hubContainerSpec,
                                    mode = aiMode,
                                    maxTasks = layoutSpec.hubAiMaxItems,
                                    maxProviders = layoutSpec.hubAiMaxItems,
                                    twoColumnProviders = false,
                                    onRefresh = onRefreshHub,
                                )
                            }
                        }
                    }
                }
            }
        }

        SendTextDialog(
            targetName = if (textDialogOpen) liveDevice.name else null,
            backdrop = glassBackdrop,
            onSend = { text ->
                onSendText(text).also { ok ->
                    if (ok) textDialogOpen = false
                }
            },
            onDismiss = { textDialogOpen = false },
        )
    }
}

@Composable
private fun HubAiAttentionBanner(
    count: Int,
    onClick: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 38.dp)
            .clip(shape)
            .background(c.warn.copy(alpha = 0.14f))
            .border(width = 0.6.dp, color = c.warn.copy(alpha = 0.28f), shape = shape)
            .liquidPress(pressedScale = 0.985f, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        StatusDot(color = c.warn, breathing = true, size = 7.dp)
        Text(
            text = s.hubAiAttentionBanner(count),
            color = c.warnText,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun HubHeroTone.dotColor(): Color {
    val c = RcThemeColors.current
    return when (this) {
        HubHeroTone.Positive -> c.green
        HubHeroTone.Accent -> c.accent
        HubHeroTone.Warning -> c.warn
        HubHeroTone.Danger -> c.red
        HubHeroTone.Neutral -> c.label3
    }
}

@Composable
private fun HubHeroTone.textColor(): Color {
    val c = RcThemeColors.current
    return when (this) {
        HubHeroTone.Positive -> c.greenText
        HubHeroTone.Accent -> c.accent
        HubHeroTone.Warning -> c.warnText
        HubHeroTone.Danger -> c.redText
        HubHeroTone.Neutral -> c.label2
    }
}

@Composable
private fun HubHeroTone.badgeBackground(): Color {
    val c = RcThemeColors.current
    return when (this) {
        HubHeroTone.Positive -> c.green.copy(alpha = 0.14f)
        HubHeroTone.Accent -> c.accent.copy(alpha = 0.12f)
        HubHeroTone.Warning -> c.warn.copy(alpha = 0.14f)
        HubHeroTone.Danger -> c.redTint
        HubHeroTone.Neutral -> c.bgField
    }
}

@Composable
private fun HubHeroCard(
    hero: HubHeroPresentation,
    isMacHost: Boolean,
    spec: HomeLayoutSpec,
    horizontalLayout: Boolean,
    compactVertical: Boolean,
    onEnterFullscreen: () -> Unit,
    onWakeDevice: () -> Unit,
    onRetryDevice: () -> Unit,
    onCancelConnect: () -> Unit,
    onBackToDevices: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val dotColor = hero.dotTone.dotColor()

    // Anti-flicker progress gate: wait 300ms before showing spinner, dwell >= 400ms once shown.
    var showSpinner by remember { mutableStateOf(false) }
    var spinnerShownAtMs by remember { mutableLongStateOf(0L) }
    LaunchedEffect(hero.primaryShowsProgress) {
        if (hero.primaryShowsProgress) {
            if (!showSpinner) {
                delay(300L)
                spinnerShownAtMs = android.os.SystemClock.elapsedRealtime()
                showSpinner = true
            }
        } else if (showSpinner) {
            val elapsed = android.os.SystemClock.elapsedRealtime() - spinnerShownAtMs
            val remaining = (400L - elapsed).coerceAtLeast(0L)
            if (remaining > 0L) delay(remaining)
            showSpinner = false
        }
    }

    val ctaBg by animateColorAsState(
        targetValue = if (hero.primaryEnabled) c.accent else c.accent.copy(alpha = 0.55f),
        animationSpec = tween(durationMillis = 220, easing = RcMotion.EaseOut),
        label = "hubHeroCtaBg",
    )
    val ctaShape = RoundedCornerShape(12.dp)
    val primaryClick: () -> Unit = {
        when (hero.primaryAction) {
            HubHeroActionKind.EnterFullscreen -> onEnterFullscreen()
            HubHeroActionKind.Wake -> onWakeDevice()
            HubHeroActionKind.Retry -> onRetryDevice()
            HubHeroActionKind.BackToDevices -> onBackToDevices()
            HubHeroActionKind.None -> Unit
        }
    }
    val primaryIcon: ImageVector? = when (hero.primaryAction) {
        HubHeroActionKind.EnterFullscreen -> Icons.Rounded.OpenInFull
        HubHeroActionKind.Wake -> Icons.Rounded.PowerSettingsNew
        HubHeroActionKind.Retry -> Icons.Rounded.Refresh
        HubHeroActionKind.BackToDevices -> Icons.AutoMirrored.Rounded.ArrowBack
        HubHeroActionKind.None -> null
    }

    LiquidGlassGroup(cornerRadius = spec.cardCornerRadius) {
        if (horizontalLayout) {
            // UnfoldedPortrait / Landscape fallback: compact ~82dp horizontal Hero
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    LiquidIconTile(
                        icon = if (isMacHost) Icons.Outlined.DesktopMac else Icons.Outlined.DesktopWindows,
                        tint = if (hero.isHostOnline) c.label else c.label2,
                        size = 42.dp,
                        cornerRadius = 11.dp,
                    )
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(7.dp),
                        ) {
                            StatusDot(
                                color = dotColor,
                                breathing = hero.dotBreathing,
                                size = 8.dp,
                            )
                            Text(
                                text = hero.title,
                                color = c.label,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.SemiBold,
                                style = TextStyle(fontFeatureSettings = "tnum"),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false),
                            )
                        }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            hero.badges.forEach { badge ->
                                HubStatusPill(
                                    text = badge.text,
                                    textColor = badge.tone.textColor(),
                                    bgColor = badge.tone.badgeBackground(),
                                )
                            }
                        }
                    }

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        val ctaWidthModifier = if (hero.secondaryAction == HubHeroSecondaryKind.None) {
                            Modifier.width(204.dp)
                        } else {
                            Modifier.widthIn(min = 156.dp, max = 196.dp)
                        }
                        HubHeroPrimaryButton(
                            label = hero.primaryLabel,
                            icon = primaryIcon,
                            showSpinner = showSpinner,
                            enabled = hero.primaryEnabled,
                            bgColor = ctaBg,
                            shape = ctaShape,
                            minHeight = 46.dp,
                            onClick = primaryClick,
                            modifier = ctaWidthModifier,
                        )
                        HubHeroSecondaryButton(
                            kind = hero.secondaryAction,
                            shape = ctaShape,
                            minHeight = 46.dp,
                            onRetryDevice = onRetryDevice,
                            onCancelConnect = onCancelConnect,
                        )
                    }
                }

                AnimatedVisibility(
                    visible = !hero.hintText.isNullOrBlank(),
                    enter = fadeIn(tween(200, easing = RcMotion.EaseOut)) +
                        expandVertically(tween(200, easing = RcMotion.EaseOut)),
                    exit = fadeOut(tween(140, easing = RcMotion.EaseExit)) +
                        shrinkVertically(tween(140, easing = RcMotion.EaseExit)),
                ) {
                    Text(
                        text = hero.hintText.orEmpty(),
                        color = hero.hintTone.textColor(),
                        fontSize = 12.5.sp,
                        lineHeight = 17.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        } else {
            // FoldedPhone / Pad Left Pane: vertical Hero with golden-width CTA
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(if (compactVertical) 14.dp else 16.dp),
                verticalArrangement = Arrangement.spacedBy(if (compactVertical) 12.dp else 14.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    LiquidIconTile(
                        icon = if (isMacHost) Icons.Outlined.DesktopMac else Icons.Outlined.DesktopWindows,
                        tint = if (hero.isHostOnline) c.label else c.label2,
                        size = if (compactVertical) 40.dp else 44.dp,
                        cornerRadius = if (compactVertical) 11.dp else 12.dp,
                    )
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(7.dp),
                        ) {
                            StatusDot(
                                color = dotColor,
                                breathing = hero.dotBreathing,
                                size = 8.dp,
                            )
                            Text(
                                text = hero.title,
                                color = c.label,
                                fontSize = 15.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                style = TextStyle(fontFeatureSettings = "tnum"),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false),
                            )
                        }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            hero.badges.forEach { badge ->
                                HubStatusPill(
                                    text = badge.text,
                                    textColor = badge.tone.textColor(),
                                    bgColor = badge.tone.badgeBackground(),
                                )
                            }
                        }
                    }
                }

                AnimatedVisibility(
                    visible = !hero.hintText.isNullOrBlank(),
                    enter = fadeIn(tween(220, easing = RcMotion.EaseOut)) +
                        expandVertically(tween(220, easing = RcMotion.EaseOut)),
                    exit = fadeOut(tween(140, easing = RcMotion.EaseExit)) +
                        shrinkVertically(tween(140, easing = RcMotion.EaseExit)),
                ) {
                    Text(
                        text = hero.hintText.orEmpty(),
                        color = hero.hintTone.textColor(),
                        fontSize = 12.5.sp,
                        lineHeight = 17.5.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    HubHeroPrimaryButton(
                        label = hero.primaryLabel,
                        icon = primaryIcon,
                        showSpinner = showSpinner,
                        enabled = hero.primaryEnabled,
                        bgColor = ctaBg,
                        shape = ctaShape,
                        minHeight = if (compactVertical) 46.dp else 48.dp,
                        onClick = primaryClick,
                        modifier = Modifier.weight(1f),
                    )
                    HubHeroSecondaryButton(
                        kind = hero.secondaryAction,
                        shape = ctaShape,
                        minHeight = if (compactVertical) 46.dp else 48.dp,
                        onRetryDevice = onRetryDevice,
                        onCancelConnect = onCancelConnect,
                    )
                }
            }
        }
    }
}

@Composable
private fun HubHeroPrimaryButton(
    label: String,
    icon: ImageVector?,
    showSpinner: Boolean,
    enabled: Boolean,
    bgColor: Color,
    shape: RoundedCornerShape,
    minHeight: Dp,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    Box(
        modifier = modifier
            .heightIn(min = minHeight)
            .clip(shape)
            .background(bgColor)
            .liquidPress(
                enabled = enabled,
                pressedScale = 0.985f,
                onClick = onClick,
            )
            .padding(horizontal = 14.dp, vertical = 11.dp),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (showSpinner) {
                CircularProgressIndicator(
                    color = c.onPrimary,
                    strokeWidth = 2.dp,
                    modifier = Modifier.size(16.dp),
                )
            } else if (icon != null) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = c.onPrimary,
                    modifier = Modifier.size(17.dp),
                )
            }
            Text(
                text = label,
                color = c.onPrimary,
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun HubHeroSecondaryButton(
    kind: HubHeroSecondaryKind,
    shape: RoundedCornerShape,
    minHeight: Dp,
    onRetryDevice: () -> Unit,
    onCancelConnect: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    when (kind) {
        HubHeroSecondaryKind.RetryIcon -> {
            Box(
                modifier = Modifier
                    .size(minHeight)
                    .clip(shape)
                    .background(c.bgField)
                    .border(width = 0.6.dp, color = c.separator, shape = shape)
                    .liquidPress(pressedScale = 0.94f, onClick = onRetryDevice)
                    .semantics { contentDescription = s.hubRetryConnBtn },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Refresh,
                    contentDescription = null,
                    tint = c.label,
                    modifier = Modifier.size(19.dp),
                )
            }
        }
        HubHeroSecondaryKind.CancelConnect -> {
            Box(
                modifier = Modifier
                    .heightIn(min = minHeight)
                    .clip(shape)
                    .background(c.bgField)
                    .border(width = 0.6.dp, color = c.separator, shape = shape)
                    .liquidPress(pressedScale = 0.96f, onClick = onCancelConnect)
                    .padding(horizontal = 14.dp, vertical = 11.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = s.hubCancelConnectBtn,
                    color = c.label,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                )
            }
        }
        HubHeroSecondaryKind.None -> Unit
    }
}

@Composable
private fun HubAiCockpitSection(
    snapshot: MacHubSnapshotState?,
    isHostOnline: Boolean,
    spec: HomeLayoutSpec,
    mode: HubAiCockpitMode,
    maxTasks: Int,
    maxProviders: Int,
    twoColumnProviders: Boolean,
    onRefresh: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val telemetry = snapshot?.telemetry
    val isOfflineCached = !isHostOnline && telemetry != null
    val trailingAge = remember(telemetry?.generatedAtEpochMs, snapshot?.loading, isHostOnline, s.isEn) {
        when {
            telemetry != null -> MacHubTelemetryParser.formatRelativeAge(
                generatedAtEpochMs = telemetry.generatedAtEpochMs,
                nowEpochMs = System.currentTimeMillis(),
                isEn = s.isEn,
            )
            isHostOnline && snapshot?.loading == true -> s.hubAiSyncing
            else -> null
        }
    }

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(spec.headerToContentGap),
    ) {
        HomeSectionHeader(
            title = s.hubSectionAi,
            spec = spec,
            trailingText = trailingAge,
            trailingAction = if (isOfflineCached) {
                {
                    HubStatusPill(
                        text = s.hubAiOfflineCacheBadge,
                        textColor = c.label2,
                        bgColor = c.bgField,
                    )
                }
            } else {
                null
            },
        )

        // Offline noise reduction: when host is offline and no cached telemetry exists,
        // collapse into a single quiet strip instead of two large empty cards.
        if (!isHostOnline && telemetry == null) {
            LiquidGlassGroup(
                muted = true,
                cornerRadius = spec.cardCornerRadius,
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 46.dp)
                        .padding(horizontal = 15.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(9.dp),
                ) {
                    StatusDot(color = c.label3, breathing = false, size = 7.dp)
                    Text(
                        text = s.hubAiOfflineHint,
                        color = c.label2,
                        fontSize = 13.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        } else {
            val contentAlpha = if (isOfflineCached) 0.86f else 1f
            val tasks = telemetry?.activeTasks.orEmpty()

            when (mode) {
                HubAiCockpitMode.PortraitTwoColumnEqualHeight -> {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .alpha(contentAlpha)
                            .height(IntrinsicSize.Min),
                        horizontalArrangement = Arrangement.spacedBy(spec.gridGap),
                    ) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                        ) {
                            HubAiTasksCard(
                                snapshot = snapshot,
                                isHostOnline = isHostOnline,
                                spec = spec,
                                maxItems = maxTasks,
                                onRefresh = onRefresh,
                                modifier = Modifier.fillMaxSize(),
                            )
                        }
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                        ) {
                            HubAiQuotaCard(
                                snapshot = snapshot,
                                isHostOnline = isHostOnline,
                                spec = spec,
                                maxItems = maxProviders,
                                twoColumnProviders = false,
                                onRefresh = onRefresh,
                                modifier = Modifier.fillMaxSize(),
                            )
                        }
                    }
                }

                HubAiCockpitMode.PhoneSingleColumn -> {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .alpha(contentAlpha),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        if (telemetry != null && tasks.isEmpty()) {
                            HubAiTasksIdleStrip(spec = spec)
                        } else {
                            HubAiTasksCard(
                                snapshot = snapshot,
                                isHostOnline = isHostOnline,
                                spec = spec,
                                maxItems = maxTasks,
                                onRefresh = onRefresh,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                        HubAiQuotaCard(
                            snapshot = snapshot,
                            isHostOnline = isHostOnline,
                            spec = spec,
                            maxItems = maxProviders,
                            twoColumnProviders = false,
                            onRefresh = onRefresh,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }

                HubAiCockpitMode.PadRightPane -> {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .alpha(contentAlpha),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        if (telemetry != null && tasks.isEmpty()) {
                            HubAiTasksIdleStrip(spec = spec)
                        } else {
                            HubAiTasksCard(
                                snapshot = snapshot,
                                isHostOnline = isHostOnline,
                                spec = spec,
                                maxItems = maxTasks,
                                onRefresh = onRefresh,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                        HubAiQuotaCard(
                            snapshot = snapshot,
                            isHostOnline = isHostOnline,
                            spec = spec,
                            maxItems = maxProviders,
                            twoColumnProviders = twoColumnProviders,
                            onRefresh = onRefresh,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun HubAiTasksIdleStrip(spec: HomeLayoutSpec) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    LiquidGlassGroup(cornerRadius = spec.cardCornerRadius) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 44.dp)
                .padding(horizontal = 15.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = s.hubAiTasksTitle,
                color = c.label,
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
            )
            Text(
                text = s.hubAiIdleText,
                color = c.label2,
                fontSize = 12.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            HubStatusPill(
                text = s.hubAiAllIdleBadge,
                textColor = c.label3,
                bgColor = c.bgField,
            )
        }
    }
}

@Composable
private fun HubAiTasksCard(
    snapshot: MacHubSnapshotState?,
    isHostOnline: Boolean,
    spec: HomeLayoutSpec,
    maxItems: Int,
    onRefresh: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val telemetry = snapshot?.telemetry
    val tasks = telemetry?.activeTasks.orEmpty().take(maxItems)

    LiquidGlassGroup(
        cornerRadius = spec.cardCornerRadius,
        modifier = modifier,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 15.dp, vertical = 14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = s.hubAiTasksTitle,
                    color = c.label,
                    fontSize = 14.5.sp,
                    fontWeight = FontWeight.SemiBold,
                )
                if (telemetry != null) {
                    when {
                        telemetry.attentionTaskCount > 0 -> HubStatusPill(
                            text = s.hubAiAttentionBadge(telemetry.attentionTaskCount),
                            textColor = c.warnText,
                            bgColor = c.warn.copy(alpha = 0.14f),
                        )
                        telemetry.activeTaskCount > 0 -> HubStatusPill(
                            text = s.hubAiRunningBadge(telemetry.activeTaskCount),
                            textColor = c.accent,
                            bgColor = c.accent.copy(alpha = 0.12f),
                        )
                        else -> HubStatusPill(
                            text = s.hubAiAllIdleBadge,
                            textColor = c.label3,
                            bgColor = c.bgField,
                        )
                    }
                }
            }

            when {
                telemetry == null && !isHostOnline -> {
                    Text(
                        text = s.hubAiOfflineHint,
                        color = c.label2,
                        fontSize = 13.sp,
                    )
                }
                telemetry == null && snapshot?.loading == true -> {
                    Text(
                        text = s.hubAiSyncing,
                        color = c.label2,
                        fontSize = 13.sp,
                    )
                }
                telemetry == null -> {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text(
                            text = snapshot?.error ?: s.hubAiUnavailable,
                            color = c.label2,
                            fontSize = 13.sp,
                            modifier = Modifier.weight(1f),
                        )
                        Spacer(Modifier.width(8.dp))
                        LiquidRowPillButton(
                            text = s.hubAiRetry,
                            onClick = onRefresh,
                            primary = false,
                        )
                    }
                }
                tasks.isEmpty() -> {
                    Text(
                        text = s.hubAiIdleText,
                        color = c.label2,
                        fontSize = 13.sp,
                    )
                }
                else -> {
                    Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                        tasks.forEachIndexed { idx, task ->
                            HubAiTaskRow(task = task)
                            if (idx < tasks.lastIndex) {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HubAiTaskRow(task: MacAiTaskItem) {
    val c = RcThemeColors.current
    val (stateTextColor, stateBgColor) = when {
        task.needsAttention -> c.warnText to c.warn.copy(alpha = 0.14f)
        task.state == "error" -> c.redText to c.redTint
        else -> c.accent to c.accent.copy(alpha = 0.12f)
    }
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        Box(
            modifier = Modifier
                .padding(top = 1.dp)
                .clip(RoundedCornerShape(6.dp))
                .background(c.bgField)
                .padding(horizontal = 6.dp, vertical = 2.dp),
        ) {
            Text(
                text = task.providerShort,
                color = c.label2,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                fontFamily = FontFamily.Monospace,
                maxLines = 1,
            )
        }
        Text(
            text = task.title,
            color = c.label,
            fontSize = 13.5.sp,
            lineHeight = 18.5.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        HubStatusPill(
            text = task.stateLabel,
            textColor = stateTextColor,
            bgColor = stateBgColor,
        )
    }
}

@Composable
private fun HubAiQuotaCard(
    snapshot: MacHubSnapshotState?,
    isHostOnline: Boolean,
    spec: HomeLayoutSpec,
    maxItems: Int,
    twoColumnProviders: Boolean,
    onRefresh: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val telemetry = snapshot?.telemetry
    val allProviders = telemetry?.providers.orEmpty()
    val providers = if (maxItems == Int.MAX_VALUE) allProviders else allProviders.take(maxItems)

    LiquidGlassGroup(
        cornerRadius = spec.cardCornerRadius,
        modifier = modifier,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 15.dp, vertical = 14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = s.hubAiQuotaTitle,
                color = c.label,
                fontSize = 14.5.sp,
                fontWeight = FontWeight.SemiBold,
            )

            when {
                telemetry == null && !isHostOnline -> {
                    Text(
                        text = s.hubAiOfflineHint,
                        color = c.label2,
                        fontSize = 13.sp,
                    )
                }
                telemetry == null && snapshot?.loading == true -> {
                    Text(
                        text = s.hubAiSyncing,
                        color = c.label2,
                        fontSize = 13.sp,
                    )
                }
                providers.isEmpty() -> {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text(
                            text = snapshot?.error ?: s.hubAiUnavailable,
                            color = c.label2,
                            fontSize = 13.sp,
                            modifier = Modifier.weight(1f),
                        )
                        Spacer(Modifier.width(8.dp))
                        LiquidRowPillButton(
                            text = s.hubAiRetry,
                            onClick = onRefresh,
                            primary = false,
                        )
                    }
                }
                twoColumnProviders && providers.size >= 2 -> {
                    val rows = providers.chunked(2)
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        rows.forEachIndexed { rowIdx, pair ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(IntrinsicSize.Min),
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                Box(modifier = Modifier.weight(1f)) {
                                    HubAiProviderRow(provider = pair[0])
                                }
                                Box(
                                    modifier = Modifier
                                        .width(0.5.dp)
                                        .fillMaxHeight()
                                        .background(c.separator),
                                )
                                if (pair.size > 1) {
                                    Box(modifier = Modifier.weight(1f)) {
                                        HubAiProviderRow(provider = pair[1])
                                    }
                                } else {
                                    Spacer(modifier = Modifier.weight(1f))
                                }
                            }
                            if (rowIdx < rows.lastIndex) {
                                HairlineDivider()
                            }
                        }
                    }
                }
                else -> {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        providers.forEachIndexed { idx, provider ->
                            HubAiProviderRow(provider = provider)
                            if (idx < providers.lastIndex) {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HubAiProviderRow(provider: MacAiProviderQuota) {
    val c = RcThemeColors.current
    val barColor = when (provider.tier) {
        "critical" -> c.red
        "warning" -> c.warn
        else -> c.accent
    }
    val frac = (provider.bottleneckPercent / 100.0).toFloat().coerceIn(0f, 1f)
    val poolSummary = remember(provider.pools) {
        if (provider.pools.size > 1) {
            provider.pools.joinToString(" · ") { pl ->
                "${pl.title} ${pl.bottleneckPercent.roundToInt()}%"
            }
        } else null
    }

    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(
                text = provider.displayName,
                color = c.label,
                fontSize = 13.5.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
            if (!provider.planName.isNullOrBlank()) {
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(c.bgField)
                        .padding(horizontal = 5.dp, vertical = 1.dp),
                ) {
                    Text(
                        text = provider.planName,
                        color = c.label2,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                    )
                }
            }
            Spacer(Modifier.weight(1f))
            Text(
                text = provider.primaryDisplayText,
                color = c.label,
                fontSize = 14.sp,
                fontWeight = FontWeight.Bold,
                style = TextStyle(fontFeatureSettings = "tnum"),
                maxLines = 1,
            )
            if (provider.secondaryDisplayText.isNotEmpty()) {
                Text(
                    text = provider.secondaryDisplayText,
                    color = c.label3,
                    fontSize = 11.5.sp,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                    maxLines = 1,
                )
            }
        }

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(4.dp)
                .clip(CircleShape)
                .background(c.bgField),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(frac.coerceAtLeast(0.02f))
                    .clip(CircleShape)
                    .background(barColor),
            )
        }

        val metaLine = buildString {
            provider.paceText?.let { append(it) }
            if (poolSummary != null) {
                if (isNotEmpty()) append(" · ")
                append(poolSummary)
            }
        }
        if (metaLine.isNotEmpty()) {
            Text(
                text = metaLine,
                color = c.label2,
                fontSize = 11.5.sp,
                style = TextStyle(fontFeatureSettings = "tnum"),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

private data class HubQuickAction(
    val key: String,
    val label: String,
    val icon: ImageVector,
    val onClick: () -> Unit,
)

@Composable
private fun HubTransferSection(
    spec: HomeLayoutSpec,
    layoutStyle: HubTransferLayoutStyle,
    peerSends: List<ActiveFileSend>,
    peerName: String,
    remoteReady: Boolean,
    onPickFiles: () -> Unit,
    onSendClipboard: () -> Unit,
    onOpenSendText: () -> Unit,
    onOpenRemoteFiles: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val actions = listOf(
        HubQuickAction("file", s.hubActionSendFile, Icons.Rounded.UploadFile, onPickFiles),
        HubQuickAction("clip", s.hubActionSendClipboard, Icons.Rounded.ContentPaste, onSendClipboard),
        HubQuickAction("text", s.hubActionSendText, Icons.Rounded.TextFields, onOpenSendText),
        HubQuickAction("browse", s.hubActionBrowseFiles, Icons.Rounded.FolderOpen, onOpenRemoteFiles),
    )

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(spec.headerToContentGap),
    ) {
        HomeSectionHeader(
            title = s.hubSectionTransfer,
            spec = spec,
        )

        when (layoutStyle) {
            HubTransferLayoutStyle.PhoneUnified2x2 -> {
                // Single quiet grouped surface divided into 2x2 cells by hairlines (zero multi-box clutter)
                LiquidGlassGroup(cornerRadius = spec.cardCornerRadius) {
                    Column(modifier = Modifier.fillMaxWidth()) {
                        actions.chunked(2).forEachIndexed { rowIdx, pair ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(IntrinsicSize.Min),
                            ) {
                                HubTransferCell(
                                    action = pair[0],
                                    remoteReady = remoteReady,
                                    minHeight = 50.dp,
                                    iconSize = 30.dp,
                                    modifier = Modifier.weight(1f),
                                )
                                Box(
                                    modifier = Modifier
                                        .width(0.5.dp)
                                        .fillMaxHeight()
                                        .background(c.separator),
                                )
                                HubTransferCell(
                                    action = pair[1],
                                    remoteReady = remoteReady,
                                    minHeight = 50.dp,
                                    iconSize = 30.dp,
                                    modifier = Modifier.weight(1f),
                                )
                            }
                            if (rowIdx == 0) {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }

            HubTransferLayoutStyle.SingleRowFour -> {
                // UnfoldedPortrait / Landscape fallback: single-row 4-across unified strip
                LiquidGlassGroup(cornerRadius = spec.cardCornerRadius) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(IntrinsicSize.Min),
                    ) {
                        actions.forEachIndexed { idx, act ->
                            HubTransferCell(
                                action = act,
                                remoteReady = remoteReady,
                                minHeight = 54.dp,
                                iconSize = 30.dp,
                                modifier = Modifier.weight(1f),
                            )
                            if (idx < actions.lastIndex) {
                                Box(
                                    modifier = Modifier
                                        .width(0.5.dp)
                                        .fillMaxHeight()
                                        .background(c.separator),
                                )
                            }
                        }
                    }
                }
            }

            HubTransferLayoutStyle.PadTwoByTwo -> {
                // Pad left pane: spacious 2x2 independent glass tiles
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    actions.chunked(2).forEach { pair ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(IntrinsicSize.Min),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            pair.forEach { act ->
                                LiquidGlassGroup(
                                    cornerRadius = 18.dp,
                                    modifier = Modifier
                                        .weight(1f)
                                        .fillMaxHeight(),
                                ) {
                                    HubTransferCell(
                                        action = act,
                                        remoteReady = remoteReady,
                                        minHeight = 56.dp,
                                        iconSize = 32.dp,
                                        modifier = Modifier.fillMaxSize(),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        if (peerSends.isNotEmpty()) {
            Spacer(Modifier.height(2.dp))
            LiquidGlassGroup(cornerRadius = spec.cardCornerRadius) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    peerSends.forEachIndexed { idx, send ->
                        HubActiveSendInlineRow(send = send, peerName = peerName)
                        if (idx < peerSends.lastIndex) {
                            HairlineDivider(modifier = Modifier.padding(start = 64.dp))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HubTransferCell(
    action: HubQuickAction,
    remoteReady: Boolean,
    minHeight: Dp,
    iconSize: Dp,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    Row(
        modifier = modifier
            .heightIn(min = minHeight)
            .alpha(if (remoteReady) 1f else 0.45f)
            .liquidPress(pressedScale = 0.97f, onClick = action.onClick)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        LiquidIconTile(
            icon = action.icon,
            tint = c.label,
            size = iconSize,
            cornerRadius = 9.dp,
        )
        Text(
            text = action.label,
            color = c.label,
            fontSize = 13.5.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun HubActiveSendInlineRow(
    send: ActiveFileSend,
    peerName: String,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val ctx = LocalContext.current
    val isDone = send.phase == FileSendPhase.Completed
    val isPrep = send.phase == FileSendPhase.Preparing
    val targetFrac = when {
        isDone -> 1f
        send.totalBytes > 0L -> send.progressFraction.coerceAtLeast(0.03f)
        else -> 0.08f
    }
    val animatedFrac by animateFloatAsState(
        targetValue = targetFrac,
        animationSpec = tween(durationMillis = 120, easing = LinearEasing),
        label = "hubInlineUploadProgress",
    )
    val bytesText = if (send.totalBytes > 0L) {
        "${Formatter.formatFileSize(ctx, send.doneBytes)} / ${Formatter.formatFileSize(ctx, send.totalBytes)}"
    } else null
    val rateText = if (send.phase == FileSendPhase.Sending) {
        val elapsedMs = android.os.SystemClock.elapsedRealtime() - send.transferStartedAtMs
        computeTransferBytesPerSec(send.doneBytes, elapsedMs)?.let(::formatTransferRate)
    } else null
    val detailLeft = when (send.phase) {
        FileSendPhase.Preparing -> if (bytesText != null) "${s.filePreparingShort} · $bytesText" else s.filePreparingReading
        FileSendPhase.Sending -> bytesText ?: s.fileSendingTo(peerName)
        FileSendPhase.Completed -> if (send.totalBytes > 0L) {
            "${s.fileComplete} · ${Formatter.formatFileSize(ctx, send.totalBytes)}"
        } else s.fileComplete
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            LiquidIconTile(
                icon = if (isDone) Icons.Rounded.Check else Icons.Rounded.UploadFile,
                tint = if (isDone) c.accent else c.label,
                size = 36.dp,
                cornerRadius = 10.dp,
            )
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                Text(
                    text = send.label,
                    color = c.label,
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = detailLeft,
                        color = c.label2,
                        fontSize = 12.sp,
                        style = TextStyle(fontFeatureSettings = "tnum"),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (rateText != null) {
                        Spacer(Modifier.width(8.dp))
                        Text(
                            text = rateText,
                            color = c.label3,
                            fontSize = 12.sp,
                            style = TextStyle(fontFeatureSettings = "tnum"),
                            maxLines = 1,
                        )
                    }
                }
            }
            if (isDone || send.totalBytes > 0L) {
                Text(
                    text = "${send.progressPercent}%",
                    color = if (isDone) c.accent else c.label,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                    maxLines = 1,
                )
            }
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 46.dp)
                .height(4.dp)
                .clip(CircleShape)
                .background(c.bgField),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(animatedFrac)
                    .clip(CircleShape)
                    .background(if (isPrep) c.accent.copy(alpha = 0.55f) else c.accent),
            )
        }
    }
}

@Composable
private fun HubMacControlsSection(
    selectedOrient: String?,
    onSelectedOrientChange: (String?) -> Unit,
    remoteReady: Boolean,
    offlineToast: String,
    spec: HomeLayoutSpec,
    layoutStyle: HubControlsLayoutStyle,
    onMacAction: (action: String, successToast: String, onResult: (Boolean) -> Unit) -> Unit,
    onShowToast: (String) -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current

    val onLandscape: () -> Unit = {
        if (!remoteReady) {
            onShowToast(offlineToast)
        } else {
            onMacAction("display-landscape", s.hubActionLandscapeSent) { ok ->
                if (ok) onSelectedOrientChange("landscape")
            }
        }
    }
    val onPortrait: () -> Unit = {
        if (!remoteReady) {
            onShowToast(offlineToast)
        } else {
            onMacAction("display-portrait", s.hubActionPortraitSent) { ok ->
                if (ok) onSelectedOrientChange("portrait")
            }
        }
    }
    val onRestore: () -> Unit = {
        if (!remoteReady) {
            onShowToast(offlineToast)
        } else {
            onMacAction("display-restore", s.hubActionRestoreSent) { ok ->
                if (ok) onSelectedOrientChange(null)
            }
        }
    }
    val onLockMac: () -> Unit = {
        if (!remoteReady) {
            onShowToast(offlineToast)
        } else {
            onMacAction("lock-screen", s.hubActionLockSent) { }
        }
    }

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(spec.headerToContentGap),
    ) {
        HomeSectionHeader(
            title = s.hubSectionControls,
            spec = spec,
        )

        LiquidGlassGroup(cornerRadius = spec.cardCornerRadius) {
            BoxWithConstraints(
                modifier = Modifier
                    .fillMaxWidth()
                    .alpha(if (remoteReady) 1f else 0.45f),
            ) {
                val useSingleRow = layoutStyle == HubControlsLayoutStyle.SingleRowCombined && maxWidth >= 540.dp
                if (useSingleRow) {
                    // UnfoldedPortrait: single ~56dp combined bar (Virtual Display pills left + Lock button right)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 56.dp)
                            .padding(horizontal = 14.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.ScreenRotation,
                            contentDescription = null,
                            tint = if (selectedOrient != null) c.accent else c.label2,
                            modifier = Modifier.size(18.dp),
                        )
                        Text(
                            text = s.hubDisplayOrientShort,
                            color = c.label,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Row(
                            modifier = Modifier.weight(1f),
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            HubControlPillButton(
                                text = s.hubOrientLandscape,
                                active = selectedOrient == "landscape",
                                onClick = onLandscape,
                                modifier = Modifier.weight(1f),
                            )
                            HubControlPillButton(
                                text = s.hubOrientPortrait,
                                active = selectedOrient == "portrait",
                                onClick = onPortrait,
                                modifier = Modifier.weight(1f),
                            )
                            HubControlPillButton(
                                text = s.hubOrientRestore,
                                active = false,
                                onClick = onRestore,
                                modifier = Modifier.weight(1f),
                            )
                        }
                        Box(
                            modifier = Modifier
                                .width(0.5.dp)
                                .height(24.dp)
                                .background(c.separator),
                        )
                        HubLockPillButton(
                            label = s.hubLockMacShort,
                            onClick = onLockMac,
                        )
                    }
                } else {
                    // FoldedPhone & Pad Left Pane: compact 2-row card, zero verbose subtitles
                    Column(modifier = Modifier.fillMaxWidth()) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 14.dp, vertical = 11.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.ScreenRotation,
                                    contentDescription = null,
                                    tint = if (selectedOrient != null) c.accent else c.label2,
                                    modifier = Modifier.size(17.dp),
                                )
                                Text(
                                    text = s.hubDisplayOrientShort,
                                    color = c.label,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                HubControlPillButton(
                                    text = s.hubOrientLandscape,
                                    active = selectedOrient == "landscape",
                                    onClick = onLandscape,
                                    modifier = Modifier.weight(1f),
                                )
                                HubControlPillButton(
                                    text = s.hubOrientPortrait,
                                    active = selectedOrient == "portrait",
                                    onClick = onPortrait,
                                    modifier = Modifier.weight(1f),
                                )
                                HubControlPillButton(
                                    text = s.hubOrientRestore,
                                    active = false,
                                    onClick = onRestore,
                                    modifier = Modifier.weight(1f),
                                )
                            }
                        }

                        HairlineDivider(modifier = Modifier.padding(horizontal = 14.dp))

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 48.dp)
                                .padding(horizontal = 14.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Lock,
                                contentDescription = null,
                                tint = c.label2,
                                modifier = Modifier.size(17.dp),
                            )
                            Text(
                                text = s.hubLockMacShort,
                                color = c.label,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            HubControlPillButton(
                                text = s.hubLockMacBtn,
                                active = false,
                                onClick = onLockMac,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HubLockPillButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val shape = RoundedCornerShape(10.dp)
    Row(
        modifier = modifier
            .heightIn(min = 38.dp)
            .clip(shape)
            .background(c.bgField)
            .border(width = 1.dp, color = c.separator, shape = shape)
            .liquidPress(pressedScale = 0.95f, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(
            imageVector = Icons.Rounded.Lock,
            contentDescription = null,
            tint = c.label,
            modifier = Modifier.size(15.dp),
        )
        Text(
            text = label,
            color = c.label,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun HubControlPillButton(
    text: String,
    active: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    Box(
        modifier = modifier
            .heightIn(min = 36.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(if (active) c.accent else c.bgField)
            .border(
                width = 1.dp,
                color = if (active) c.accent else c.separator,
                shape = RoundedCornerShape(10.dp),
            )
            .liquidPress(pressedScale = 0.96f, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            color = if (active) c.onPrimary else c.label,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun HubStatusPill(
    text: String,
    textColor: Color,
    bgColor: Color,
) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(bgColor)
            .padding(horizontal = 8.dp, vertical = 2.5.dp),
    ) {
        Text(
            text = text,
            color = textColor,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
        )
    }
}

// Preserved pure math helper referenced by legacy HubLayoutTest suite.
internal data class DockMetrics(
    val tileDp: Float,
    val gapDp: Float,
    val needsScroll: Boolean,
)

internal fun computeDockMetrics(
    availW: Float,
    totalIcons: Int,
    compact: Boolean,
): DockMetrics {
    val baseTile = if (compact) 42f else 48f
    val minTile = if (compact) 34f else 38f
    val baseGap = if (compact) 6f else 8f
    val minGap = 4f
    val padH = if (compact) 8f else 10f
    val fixed = padH * 2f + 5f
    val fullNeed = fixed + totalIcons * (baseTile + baseGap)
    val minNeed = fixed + totalIcons * (minTile + minGap)
    return when {
        availW <= 0f || fullNeed <= availW -> DockMetrics(baseTile, baseGap, needsScroll = false)
        minNeed <= availW -> {
            val frac = ((availW - minNeed) / (fullNeed - minNeed).coerceAtLeast(1f)).coerceIn(0f, 1f)
            val t = (minTile + frac * (baseTile - minTile)).coerceIn(minTile, baseTile)
            val g = (minGap + frac * (baseGap - minGap)).coerceIn(minGap, baseGap)
            DockMetrics(t, g, needsScroll = false)
        }
        else -> DockMetrics(minTile, minGap, needsScroll = true)
    }
}
