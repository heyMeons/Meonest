package com.rc.android.ui

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.layout.navigationBarsPadding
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
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.AttachFile
import androidx.compose.material.icons.rounded.TextFields
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PowerSettingsNew
import androidx.compose.material.icons.rounded.QrCodeScanner
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.model.DeviceItem
import com.rc.android.model.RcUiState
import com.rc.android.state.AGY_DASHBOARD_URL
import com.rc.android.state.AgentToolItem
import com.rc.android.state.AgentToolsStore
import com.rc.android.state.RcViewModel
import com.rc.android.state.extractAgentUrl
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DevicesScreen(
    state: RcUiState,
    onRefreshScan: () -> Unit,
    @Suppress("UNUSED_PARAMETER") onToggleOrientation: () -> Unit,
    onPasteCode: (String) -> Unit,
    onClearPasteFeedback: () -> Unit,
    onOpenScanner: () -> Unit,
    openAddSheetTrigger: Int = 0,
    animationsActive: Boolean = true,
    onSelectDevice: (DeviceItem) -> Unit,
    onRememberDevice: (DeviceItem) -> Unit,
    onAgreeRemember: (DeviceItem) -> Unit,
    onRefuseRemember: (DeviceItem) -> Unit,
    onCancelRemember: (DeviceItem) -> Unit,
    onForgetDevice: (DeviceItem) -> Unit,
    onRenameDevice: (DeviceItem, String) -> Unit,
    onRetryDevice: (DeviceItem) -> Unit,
    onWakeDevice: (DeviceItem) -> Unit,
    onOpenSettings: () -> Unit,
    onOpenAgentTool: (AgentToolItem) -> Unit = {},
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val fileVm: RcViewModel = androidx.lifecycle.viewmodel.compose.viewModel()
    LaunchedEffect(context) {
        AgentToolsStore.ensureLoaded(context)
    }
    val agentTools by AgentToolsStore.items.collectAsState()
    val pendingSendPeerId = rememberSaveable { mutableStateOf<String?>(null) }
    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { files ->
        takeFileSendPeer(pendingSendPeerId)?.let { fileVm.sendFiles(it, files) }
    }
    val sendFiles: (DeviceItem) -> Unit = { device ->
        if (!device.isOnline) {
            fileVm.showToast(s.fileTargetOffline)
        } else if (pendingSendPeerId.value == null) {
            pendingSendPeerId.value = device.id
            filePicker.launch(arrayOf("*/*"))
        }
    }
    var textPeer by remember { mutableStateOf<String?>(null) }
    val sendText: (DeviceItem) -> Unit = { device ->
        if (device.isOnline) textPeer = device.id else fileVm.showToast(s.fileTargetOffline)
    }
    val incomingTexts by RcViewModel.receivedTexts.collectAsState()
    val pendingFiles by fileVm.pendingFiles.collectAsState()
    val busyFiles by fileVm.receivingFiles.collectAsState()
    val activePulls by fileVm.activeFilePulls.collectAsState()
    val activeSends by RcViewModel.activeFileSends.collectAsState()
    val recentFile by fileVm.lastReceivedFile.collectAsState()
    val scope = rememberCoroutineScope()
    val posture = LocalMobileFormPosture.current
    val listState = rememberLazyListState()
    val rightListState = rememberLazyListState()
    var lastSeenSendKeys by remember { mutableStateOf(activeSends.keys) }
    LaunchedEffect(activeSends.keys, posture.usePadTwoPane) {
        val added = activeSends.keys - lastSeenSendKeys
        lastSeenSendKeys = activeSends.keys
        if (added.isNotEmpty()) {
            if (posture.usePadTwoPane) {
                if (rightListState.firstVisibleItemIndex > 0) {
                    rightListState.animateScrollToItem(0)
                }
            } else if (listState.firstVisibleItemIndex > 0) {
                listState.animateScrollToItem(0)
            }
        }
    }
    val pullState = rememberPullToRefreshState()
    val glassBackdrop = rememberGlassBackdrop()

    var addSheetOpen by remember { mutableStateOf(false) }
    var agentEditorState by remember { mutableStateOf<AgentEditorState?>(null) }
    var pendingForgetDevice by remember { mutableStateOf<DeviceItem?>(null) }
    var codeText by remember { mutableStateOf("") }
    var isRefreshing by remember { mutableStateOf(false) }
    var renamingDeviceId by remember { mutableStateOf<String?>(null) }

    val handleForgetRequest: (DeviceItem) -> Unit = { dev ->
        if (dev.remembered) {
            pendingForgetDevice = dev
        } else {
            onForgetDevice(dev)
        }
    }

    val submitPasteOrAgentUrl: (String) -> Unit = { raw ->
        if (extractAgentUrl(raw) != null && AgentToolsStore.saveOrImport(context, raw) != null) {
            addSheetOpen = false
            codeText = ""
            onClearPasteFeedback()
            fileVm.showToast(s.agentAddedToast)
        } else {
            onPasteCode(raw)
        }
    }

    LaunchedEffect(openAddSheetTrigger) {
        if (openAddSheetTrigger > 0) {
            onClearPasteFeedback()
            addSheetOpen = true
        }
    }

    val topBarStuck by remember {
        derivedStateOf {
            listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 6 ||
                rightListState.firstVisibleItemIndex > 0 || rightListState.firstVisibleItemScrollOffset > 6
        }
    }
    val topBarBg by animateColorAsState(
        targetValue = if (topBarStuck) c.navStuck else Color.Transparent,
        animationSpec = tween(220),
        label = "devTopBarBg",
    )

    LaunchedEffect(state.pasteFeedback) {
        val fb = state.pasteFeedback
        if (fb != null && fb.ok && addSheetOpen) {
            delay(850L)
            addSheetOpen = false
            codeText = ""
            onClearPasteFeedback()
        }
    }

    BackHandler(
        enabled = pendingForgetDevice != null ||
            addSheetOpen ||
            agentEditorState != null ||
            textPeer != null ||
            renamingDeviceId != null,
    ) {
        when {
            pendingForgetDevice != null -> pendingForgetDevice = null
            textPeer != null -> textPeer = null
            agentEditorState != null -> agentEditorState = null
            renamingDeviceId != null -> renamingDeviceId = null
            else -> {
                addSheetOpen = false
                onClearPasteFeedback()
            }
        }
    }

    // Match android-v2.html: active/checking/asking/unreach/refused stay in 可用电脑, offline goes to 离线.
    val activeDevices = remember(state.devices) {
        state.devices.filter { it.status != "offline" || it.ask == "in" }
    }
    val offlineDevices = remember(state.devices) {
        state.devices.filter { it.status == "offline" && it.ask != "in" }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .glassBackdropSource(
                    glassBackdrop,
                    active = addSheetOpen ||
                        agentEditorState != null ||
                        textPeer != null ||
                        pendingForgetDevice != null,
                ),
        ) {
            AmbientWallpaperBackground()

            BoxWithConstraints(
                modifier = Modifier
                    .fillMaxSize()
                    .navigationBarsPadding()
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)),
            ) {
                val availableWidth = maxWidth
                val layoutSpec = remember(availableWidth, posture.mode) {
                    computeHomeLayoutSpec(availableWidth, posture.mode)
                }

                Column(modifier = Modifier.fillMaxSize()) {
                    // Minimalist Apple Liquid Glass top bar: title left, [Scan QR in Pad 2-pane] + and ⚙ right,
                    // strictly aligned to the exact same maxContentWidth & horizontalPadding as the grid below.
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(topBarBg)
                            .statusBarsPadding(),
                    ) {
                        HomeAlignedContainer(spec = layoutSpec) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(56.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = "Meonow",
                                    color = c.label,
                                    fontSize = 21.sp,
                                    fontWeight = FontWeight.Bold,
                                    letterSpacing = (-0.5).sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier
                                        .weight(1f)
                                        .padding(start = 4.dp),
                                )
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    if (layoutSpec.usePadTwoPane) {
                                        LiquidNavCircleButton(
                                            onClick = onOpenScanner,
                                            contentDescription = s.scannerScanShort,
                                        ) {
                                            Icon(
                                                imageVector = Icons.Rounded.QrCodeScanner,
                                                contentDescription = null,
                                                tint = c.label,
                                                modifier = Modifier.size(17.5.dp),
                                            )
                                        }
                                    }
                                    DevicesAddButton(
                                        contentDescription = s.addComputerDesc,
                                        onClick = {
                                            onClearPasteFeedback()
                                            addSheetOpen = true
                                        },
                                        onLongClick = onOpenScanner,
                                    )
                                    LiquidNavCircleButton(
                                        onClick = onOpenSettings,
                                        contentDescription = s.settings,
                                    ) {
                                        GearIcon(tint = c.label, size = 17.5.dp, strokeWidth = 1.65.dp)
                                    }
                                }
                            }
                        }
                        if (topBarStuck) {
                            HairlineDivider()
                        }
                    }

                    val density = LocalDensity.current
                    val haptics = LocalHapticFeedback.current
                    val pullFraction = pullState.distanceFraction.coerceAtLeast(0f)
                    val readyToRefresh = pullFraction >= 1f && !isRefreshing
                    // Pure continuous iOS rubber-band displacement: the entire device list tracks the finger
                    // with zero jump between drag, refreshing rest (pullFraction == 1f), and release spring-back.
                    val pullOffsetDp = if (pullFraction <= 1f) {
                        (pullFraction * 58f).dp
                    } else {
                        val extra = pullFraction - 1f
                        (58f + (extra / (1f + extra * 0.85f)) * 50f).dp
                    }
                    val pullOffsetPx = with(density) { pullOffsetDp.toPx() }

                    LaunchedEffect(readyToRefresh) {
                        if (readyToRefresh) {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        }
                    }

                    PullToRefreshBox(
                        isRefreshing = isRefreshing,
                        onRefresh = {
                            if (!isRefreshing) {
                                isRefreshing = true
                                onRefreshScan()
                                scope.launch {
                                    delay(920L)
                                    isRefreshing = false
                                }
                            }
                        },
                        state = pullState,
                        // No Material floating ball: the whole page translates smoothly with inline Apple header.
                        indicator = {},
                        modifier = Modifier.fillMaxSize(),
                    ) {
                        Box(
                            modifier = Modifier.fillMaxSize(),
                            contentAlignment = Alignment.TopCenter,
                        ) {
                            // Inline Apple-style pull header strictly clipped inside the revealed gap above the displaced list
                            if (pullOffsetDp > 1.dp) {
                                val headerProgress = (pullOffsetDp.value / 42f).coerceIn(0f, 1f)
                                val headerScale = 0.84f + 0.16f * headerProgress
                                Box(
                                    modifier = Modifier
                                        .align(Alignment.TopCenter)
                                        .fillMaxWidth()
                                        .height(pullOffsetDp)
                                        .clipToBounds(),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .graphicsLayer {
                                                alpha = headerProgress
                                                scaleX = headerScale
                                                scaleY = headerScale
                                            },
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        if (isRefreshing) {
                                            CircularProgressIndicator(
                                                color = c.label2,
                                                strokeWidth = 2.dp,
                                                modifier = Modifier.size(15.dp),
                                            )
                                        } else {
                                            Canvas(modifier = Modifier.size(15.dp)) {
                                                val stroke = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round)
                                                val sweep = (pullFraction.coerceIn(0f, 1f) * 270f).coerceAtLeast(24f)
                                                drawArc(
                                                    color = c.label2,
                                                    startAngle = -90f + pullFraction * 120f,
                                                    sweepAngle = sweep,
                                                    useCenter = false,
                                                    style = stroke,
                                                )
                                            }
                                        }
                                        Spacer(Modifier.width(8.dp))
                                        Text(
                                            text = when {
                                                isRefreshing -> s.scanningLan
                                                readyToRefresh -> s.releaseToRefresh
                                                else -> s.pullToRefresh
                                            },
                                            color = c.label2,
                                            fontSize = 12.5.sp,
                                            fontWeight = FontWeight.Medium,
                                        )
                                    }
                                }
                            }

                            val listHorizontalPadding = layoutSpec.effectiveHorizontalPadding(availableWidth)
                            val hasFileDelivery = hasVisibleFilePendingEntries(
                                devices = state.devices,
                                texts = incomingTexts,
                                pending = pendingFiles,
                                busy = busyFiles,
                                activePulls = activePulls,
                                activeSends = activeSends,
                                recent = recentFile,
                            )

                            if (layoutSpec.usePadTwoPane) {
                                // Pad Landscape Two-Pane Home:
                                // Left Main Pane (weight 1.35f): Available & Offline Computers
                                // Right Auxiliary Pane (weight 1f): Incoming/Active Transfers + Agent Tools
                                val rightPaneSpec = remember(layoutSpec) {
                                    layoutSpec.copy(
                                        widthClass = HomeWidthClass.Compact,
                                        columns = 1,
                                    )
                                }
                                Row(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .graphicsLayer { translationY = pullOffsetPx }
                                        .padding(horizontal = listHorizontalPadding),
                                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                                ) {
                                    BoxWithConstraints(
                                        modifier = Modifier
                                            .weight(1.35f)
                                            .fillMaxHeight(),
                                    ) {
                                        val leftPaneTwoCols = maxWidth >= 540.dp
                                        val leftPaneSpec = remember(layoutSpec, leftPaneTwoCols) {
                                            layoutSpec.copy(
                                                widthClass = if (leftPaneTwoCols) HomeWidthClass.Expanded else HomeWidthClass.Compact,
                                                columns = if (leftPaneTwoCols) 2 else 1,
                                            )
                                        }
                                        LazyColumn(
                                            state = listState,
                                            modifier = Modifier.fillMaxSize(),
                                            contentPadding = PaddingValues(top = 8.dp, bottom = 42.dp),
                                            verticalArrangement = Arrangement.spacedBy(leftPaneSpec.sectionGap),
                                        ) {
                                            if (state.initError != null) {
                                                item(key = "init_error") {
                                                    HomeFullWidthBanner(spec = leftPaneSpec) {
                                                        Text(
                                                            text = "${s.initFailedPrefix}${state.initError}",
                                                            color = c.redText,
                                                            fontSize = 13.sp,
                                                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 14.dp),
                                                        )
                                                    }
                                                }
                                            }
                                            if (activeDevices.isNotEmpty()) {
                                                item(key = "active_group") {
                                                    DeviceGroupSection(
                                                        title = s.availableComputers,
                                                        devices = activeDevices,
                                                        layoutSpec = leftPaneSpec,
                                                        isOfflineSection = false,
                                                        animationsActive = animationsActive,
                                                        renamingDeviceId = renamingDeviceId,
                                                        onStartRename = { renamingDeviceId = it.id },
                                                        onCommitRename = { dev, newName ->
                                                            renamingDeviceId = null
                                                            if (newName.trim() != dev.name) {
                                                                onRenameDevice(dev, newName)
                                                            }
                                                        },
                                                        onCancelRename = { renamingDeviceId = null },
                                                        onSelectDevice = onSelectDevice,
                                                        onRememberDevice = onRememberDevice,
                                                        onAgreeRemember = onAgreeRemember,
                                                        onRefuseRemember = onRefuseRemember,
                                                        onCancelRemember = onCancelRemember,
                                                        onForgetDevice = handleForgetRequest,
                                                        onRetryDevice = onRetryDevice,
                                                        onWakeDevice = onWakeDevice,
                                                        onSendFiles = sendFiles,
                                                        onSendText = sendText,
                                                    )
                                                }
                                            } else if (state.devices.isEmpty()) {
                                                item(key = "empty_scanning") {
                                                    Column(
                                                        modifier = Modifier.fillMaxWidth(),
                                                        verticalArrangement = Arrangement.spacedBy(leftPaneSpec.headerToContentGap),
                                                    ) {
                                                        HomeSectionHeader(
                                                            title = s.availableComputers,
                                                            spec = leftPaneSpec,
                                                            trailingText = s.countDevices(0),
                                                        )
                                                        HomeFullWidthBanner(spec = leftPaneSpec) {
                                                            Row(
                                                                modifier = Modifier
                                                                    .fillMaxWidth()
                                                                    .padding(horizontal = 18.dp, vertical = 24.dp),
                                                                horizontalArrangement = Arrangement.Center,
                                                                verticalAlignment = Alignment.CenterVertically,
                                                            ) {
                                                                StatusDot(color = c.label2, breathing = animationsActive, size = 7.dp)
                                                                Spacer(Modifier.width(10.dp))
                                                                Text(
                                                                    text = s.scanningLanEmpty,
                                                                    color = c.label2,
                                                                    fontSize = 13.5.sp,
                                                                )
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                            if (offlineDevices.isNotEmpty()) {
                                                item(key = "offline_group") {
                                                    DeviceGroupSection(
                                                        title = s.offlineComputers,
                                                        devices = offlineDevices,
                                                        layoutSpec = leftPaneSpec,
                                                        isOfflineSection = true,
                                                        animationsActive = animationsActive,
                                                        renamingDeviceId = renamingDeviceId,
                                                        onStartRename = { renamingDeviceId = it.id },
                                                        onCommitRename = { dev, newName ->
                                                            renamingDeviceId = null
                                                            if (newName.trim() != dev.name) {
                                                                onRenameDevice(dev, newName)
                                                            }
                                                        },
                                                        onCancelRename = { renamingDeviceId = null },
                                                        onSelectDevice = onSelectDevice,
                                                        onRememberDevice = onRememberDevice,
                                                        onAgreeRemember = onAgreeRemember,
                                                        onRefuseRemember = onRefuseRemember,
                                                        onCancelRemember = onCancelRemember,
                                                        onForgetDevice = handleForgetRequest,
                                                        onRetryDevice = onRetryDevice,
                                                        onWakeDevice = onWakeDevice,
                                                        onSendFiles = sendFiles,
                                                        onSendText = sendText,
                                                    )
                                                }
                                            }
                                        }
                                    }

                                    LazyColumn(
                                        state = rightListState,
                                        modifier = Modifier
                                            .weight(1f)
                                            .fillMaxHeight(),
                                        contentPadding = PaddingValues(top = 8.dp, bottom = 42.dp),
                                        verticalArrangement = Arrangement.spacedBy(rightPaneSpec.sectionGap),
                                    ) {
                                        if (hasFileDelivery) {
                                            item(key = "file_delivery") {
                                                FilePendingRows(
                                                    devices = state.devices,
                                                    layoutSpec = rightPaneSpec,
                                                )
                                            }
                                        }
                                        item(key = "agent_tools_group") {
                                            AgentToolsGroupSection(
                                                items = agentTools,
                                                layoutSpec = rightPaneSpec,
                                                onConnect = { item ->
                                                    onOpenAgentTool(item)
                                                },
                                                onCopyLink = { item ->
                                                    copyAgentLinkToClipboard(clipboard, item.url)
                                                    fileVm.showToast(s.agentLinkCopied)
                                                },
                                                onOpenAdd = {
                                                    agentEditorState = AgentEditorState(editing = null)
                                                },
                                                onOpenEdit = { item ->
                                                    agentEditorState = AgentEditorState(editing = item)
                                                },
                                                onRemove = { item ->
                                                    AgentToolsStore.remove(context, item.id)
                                                },
                                                onQuickAddAgyAccount = {
                                                    AgentToolsStore.saveOrImport(
                                                        context = context,
                                                        rawInput = AGY_DASHBOARD_URL,
                                                        customName = "Antigravity",
                                                    )
                                                },
                                            )
                                        }
                                    }
                                }
                            } else {
                                LazyColumn(
                                    state = listState,
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .graphicsLayer { translationY = pullOffsetPx },
                                    contentPadding = PaddingValues(
                                        start = listHorizontalPadding,
                                        end = listHorizontalPadding,
                                        top = 8.dp,
                                        bottom = 42.dp,
                                    ),
                                    verticalArrangement = Arrangement.spacedBy(layoutSpec.sectionGap),
                                ) {
                                    if (hasFileDelivery) {
                                        item(key = "file_delivery") {
                                            FilePendingRows(
                                                devices = state.devices,
                                                layoutSpec = layoutSpec,
                                            )
                                        }
                                    }
                                    if (state.initError != null) {
                                        item(key = "init_error") {
                                            HomeFullWidthBanner(spec = layoutSpec) {
                                                Text(
                                                    text = "${s.initFailedPrefix}${state.initError}",
                                                    color = c.redText,
                                                    fontSize = 13.sp,
                                                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 14.dp),
                                                )
                                            }
                                        }
                                    }

                                    if (activeDevices.isNotEmpty()) {
                                        item(key = "active_group") {
                                            DeviceGroupSection(
                                                title = s.availableComputers,
                                                devices = activeDevices,
                                                layoutSpec = layoutSpec,
                                                isOfflineSection = false,
                                                animationsActive = animationsActive,
                                                renamingDeviceId = renamingDeviceId,
                                                onStartRename = { renamingDeviceId = it.id },
                                                onCommitRename = { dev, newName ->
                                                    renamingDeviceId = null
                                                    if (newName.trim() != dev.name) {
                                                        onRenameDevice(dev, newName)
                                                    }
                                                },
                                                onCancelRename = { renamingDeviceId = null },
                                                onSelectDevice = onSelectDevice,
                                                onRememberDevice = onRememberDevice,
                                                onAgreeRemember = onAgreeRemember,
                                                onRefuseRemember = onRefuseRemember,
                                                onCancelRemember = onCancelRemember,
                                                onForgetDevice = handleForgetRequest,
                                                onRetryDevice = onRetryDevice,
                                                onWakeDevice = onWakeDevice,
                                                onSendFiles = sendFiles,
                                                onSendText = sendText,
                                            )
                                        }
                                    } else if (state.devices.isEmpty()) {
                                        item(key = "empty_scanning") {
                                            Column(
                                                modifier = Modifier.fillMaxWidth(),
                                                verticalArrangement = Arrangement.spacedBy(layoutSpec.headerToContentGap),
                                            ) {
                                                HomeSectionHeader(
                                                    title = s.availableComputers,
                                                    spec = layoutSpec,
                                                    trailingText = s.countDevices(0),
                                                )
                                                HomeFullWidthBanner(spec = layoutSpec) {
                                                    Row(
                                                        modifier = Modifier
                                                            .fillMaxWidth()
                                                            .padding(horizontal = 18.dp, vertical = 24.dp),
                                                        horizontalArrangement = Arrangement.Center,
                                                        verticalAlignment = Alignment.CenterVertically,
                                                    ) {
                                                        StatusDot(color = c.label2, breathing = animationsActive, size = 7.dp)
                                                        Spacer(Modifier.width(10.dp))
                                                        Text(
                                                            text = s.scanningLanEmpty,
                                                            color = c.label2,
                                                            fontSize = 13.5.sp,
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    if (offlineDevices.isNotEmpty()) {
                                        item(key = "offline_group") {
                                            DeviceGroupSection(
                                                title = s.offlineComputers,
                                                devices = offlineDevices,
                                                layoutSpec = layoutSpec,
                                                isOfflineSection = true,
                                                animationsActive = animationsActive,
                                                renamingDeviceId = renamingDeviceId,
                                                onStartRename = { renamingDeviceId = it.id },
                                                onCommitRename = { dev, newName ->
                                                    renamingDeviceId = null
                                                    if (newName.trim() != dev.name) {
                                                        onRenameDevice(dev, newName)
                                                    }
                                                },
                                                onCancelRename = { renamingDeviceId = null },
                                                onSelectDevice = onSelectDevice,
                                                onRememberDevice = onRememberDevice,
                                                onAgreeRemember = onAgreeRemember,
                                                onRefuseRemember = onRefuseRemember,
                                                onCancelRemember = onCancelRemember,
                                                onForgetDevice = handleForgetRequest,
                                                onRetryDevice = onRetryDevice,
                                                onWakeDevice = onWakeDevice,
                                                onSendFiles = sendFiles,
                                                onSendText = sendText,
                                            )
                                        }
                                    }

                                    item(key = "agent_tools_group") {
                                        AgentToolsGroupSection(
                                            items = agentTools,
                                            layoutSpec = layoutSpec,
                                            onConnect = { item ->
                                                onOpenAgentTool(item)
                                            },
                                            onCopyLink = { item ->
                                                copyAgentLinkToClipboard(clipboard, item.url)
                                                fileVm.showToast(s.agentLinkCopied)
                                            },
                                            onOpenAdd = {
                                                agentEditorState = AgentEditorState(editing = null)
                                            },
                                            onOpenEdit = { item ->
                                                agentEditorState = AgentEditorState(editing = item)
                                            },
                                            onRemove = { item ->
                                                AgentToolsStore.remove(context, item.id)
                                            },
                                            onQuickAddAgyAccount = {
                                                AgentToolsStore.saveOrImport(
                                                    context = context,
                                                    rawInput = AGY_DASHBOARD_URL,
                                                    customName = "Antigravity",
                                                )
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Adaptive 3-state Add Device Modal (FoldedPhone 500dp sheet / UnfoldedPortrait 580dp sheet / Pad 520dp dialog)
        AdaptiveModalOverlay(
            visible = addSheetOpen,
            onDismiss = {
                addSheetOpen = false
                onClearPasteFeedback()
            },
            phoneMaxWidth = HomeLayoutDefaults.SheetMaxWidth,
            unfoldedPortraitMaxWidth = HomeLayoutDefaults.UnfoldedPortraitSheetMaxWidth,
            padMaxWidth = HomeLayoutDefaults.PadDialogMaxWidth,
        ) { _, modalMaxWidth, showGrabber ->
            var fieldFocused by remember { mutableStateOf(false) }

            LiquidGlassSheetContent(
                title = s.addSheetTitle,
                onDismiss = {
                    addSheetOpen = false
                    onClearPasteFeedback()
                },
                backdrop = glassBackdrop,
                showGrabber = showGrabber,
                maxWidth = modalMaxWidth,
            ) {
                // Hero "扫一扫连接" card (Quiet Graphite neutral surface + solid primary icon tile)
                val heroShape = RoundedCornerShape(18.dp)
                val heroIconShadow = if (c.isDark) Color(0x66000000) else Color(0x2619233A)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(heroShape)
                        .background(c.bgField)
                        .border(0.6.dp, c.separator, heroShape)
                        .liquidPress(pressedScale = 0.975f) {
                            addSheetOpen = false
                            onClearPasteFeedback()
                            onOpenScanner()
                        }
                        .padding(horizontal = 14.dp, vertical = 13.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(13.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(44.dp)
                            .shadow(
                                elevation = 6.dp,
                                shape = RoundedCornerShape(13.dp),
                                ambientColor = heroIconShadow,
                                spotColor = heroIconShadow,
                            )
                            .clip(RoundedCornerShape(13.dp))
                            .background(
                                Brush.verticalGradient(listOf(c.primaryTop, c.primaryBottom)),
                            ),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.QrCodeScanner,
                            contentDescription = null,
                            tint = c.onPrimary,
                            modifier = Modifier.size(22.dp),
                        )
                    }
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = s.scanHeroTitle,
                            color = c.label,
                            fontSize = 15.5.sp,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = (-0.15).sp,
                        )
                        Text(
                            text = s.scanHeroSubtitle,
                            color = c.label2,
                            fontSize = 12.sp,
                            lineHeight = 16.sp,
                            modifier = Modifier.padding(top = 2.dp),
                        )
                    }
                    Icon(
                        imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                        contentDescription = null,
                        tint = c.label3,
                        modifier = Modifier.size(18.dp),
                    )
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 2.dp, vertical = 1.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Box(Modifier.weight(1f).height(0.5.dp).background(c.separator))
                    Text(
                        text = s.addSheetOr,
                        color = c.label3,
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                    )
                    Box(Modifier.weight(1f).height(0.5.dp).background(c.separator))
                }

                val fieldShape = RoundedCornerShape(14.dp)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(48.dp)
                        .clip(fieldShape)
                        .background(c.bgField)
                        .then(
                            if (fieldFocused) {
                                Modifier.border(1.5.dp, c.accent, fieldShape)
                            } else {
                                Modifier
                            },
                        )
                        .padding(horizontal = 14.dp),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    if (codeText.isEmpty()) {
                        Text(
                            text = s.pastePlaceholder,
                            color = c.label3,
                            fontSize = 14.sp,
                        )
                    }
                    BasicTextField(
                        value = codeText,
                        onValueChange = { codeText = it },
                        singleLine = true,
                        textStyle = TextStyle(
                            color = c.label,
                            fontSize = 14.sp,
                            fontFamily = FontFamily.Monospace,
                        ),
                        cursorBrush = SolidColor(c.accent),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(
                            onDone = {
                                val target = codeText.trim()
                                if (target.isNotEmpty() && !state.pasteBusy) {
                                    submitPasteOrAgentUrl(target)
                                }
                            },
                        ),
                        modifier = Modifier
                            .fillMaxWidth()
                            .onFocusChanged { fieldFocused = it.isFocused },
                    )
                }

                state.pasteFeedback?.let { fb ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.padding(horizontal = 4.dp),
                    ) {
                        if (fb.ok) {
                            Icon(
                                imageVector = Icons.Rounded.Check,
                                contentDescription = null,
                                tint = c.greenText,
                                modifier = Modifier.size(15.dp),
                            )
                        }
                        Text(
                            text = fb.message,
                            color = if (fb.ok) c.greenText else c.redText,
                            fontSize = 12.5.sp,
                        )
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .heightIn(min = 46.dp)
                            .clip(RoundedCornerShape(15.dp))
                            .background(c.bgField)
                            .liquidPress(pressedScale = 0.96f) {
                                val clipText = clipboard.getText()?.text?.trim().orEmpty()
                                if (clipText.isNotEmpty()) {
                                    codeText = clipText
                                }
                            }
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = s.pasteFromClipboard,
                            color = c.label,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }

                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .heightIn(min = 46.dp)
                            .alpha(if (state.pasteBusy) 0.65f else 1f)
                            .clip(RoundedCornerShape(15.dp))
                            .background(Brush.verticalGradient(listOf(c.primaryTop, c.primaryBottom)))
                            .liquidPress(enabled = !state.pasteBusy, pressedScale = 0.96f) {
                                val target = codeText.trim().ifEmpty {
                                    clipboard.getText()?.text?.trim().orEmpty().also { codeText = it }
                                }
                                submitPasteOrAgentUrl(target)
                            }
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (state.pasteBusy) {
                            CircularProgressIndicator(
                                color = c.onPrimary,
                                strokeWidth = 2.dp,
                                modifier = Modifier.size(18.dp),
                            )
                        } else {
                            Text(
                                text = s.btnAdd,
                                color = c.onPrimary,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                        }
                    }
                }
            }
        }

        AgentToolEditorOverlay(
            editorState = agentEditorState,
            existingItems = agentTools,
            backdrop = glassBackdrop,
            onSave = { rawUrl, customName, editingId ->
                val saved = AgentToolsStore.saveOrImport(
                    context = context,
                    rawInput = rawUrl,
                    customName = customName,
                    editingId = editingId,
                )
                if (saved != null && editingId == null) {
                    fileVm.showToast(s.agentAddedToast)
                }
                saved != null
            },
            onDismiss = { agentEditorState = null },
        )

        val textPeerName = textPeer?.let { peer ->
            state.devices.firstOrNull { it.id == peer }?.name ?: peer.take(8)
        }
        SendTextDialog(
            targetName = textPeerName,
            backdrop = glassBackdrop,
            onSend = { draft -> textPeer?.let { fileVm.sendText(it, draft) } ?: false },
            onDismiss = { textPeer = null },
        )

        ForgetComputerConfirmOverlay(
            device = pendingForgetDevice,
            backdrop = glassBackdrop,
            onConfirm = { target ->
                pendingForgetDevice = null
                onForgetDevice(target)
            },
            onDismiss = { pendingForgetDevice = null },
        )
    }
}

@Composable
private fun ForgetComputerConfirmOverlay(
    device: DeviceItem?,
    backdrop: GlassBackdrop,
    onConfirm: (DeviceItem) -> Unit,
    onDismiss: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val visible = device != null
    var displayed by remember { mutableStateOf<DeviceItem?>(null) }
    if (device != null) {
        displayed = device
    }

    AnimatedVisibility(
        visible = visible,
        enter = fadeIn(tween(170, easing = RcMotion.EaseOut)),
        exit = fadeOut(tween(125, easing = RcMotion.EaseExit)),
        modifier = Modifier.fillMaxSize(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(c.sheetBackdrop)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onDismiss,
                )
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)),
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
                val target = displayed ?: return@AnimatedVisibility
                FloatingGlass(
                    cornerRadius = 22.dp,
                    darkOverlay = c.isDark,
                    highlighted = c.isDark,
                    elevation = 20.dp,
                    backdrop = backdrop,
                    modifier = Modifier
                        .padding(horizontal = 24.dp)
                        .widthIn(min = 264.dp, max = 336.dp)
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
                            text = s.forgetConfirmTitle,
                            color = c.label,
                            fontSize = 16.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            textAlign = TextAlign.Center,
                        )
                        Text(
                            text = s.forgetConfirmMessage(target.name),
                            color = c.label2,
                            fontSize = 13.sp,
                            lineHeight = 18.sp,
                            textAlign = TextAlign.Center,
                        )
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = 4.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            val btnShape = RoundedCornerShape(12.dp)
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = 44.dp)
                                    .clip(btnShape)
                                    .background(c.bgField)
                                    .border(0.6.dp, c.separator, btnShape)
                                    .liquidPress(pressedScale = 0.95f, onClick = onDismiss)
                                    .padding(horizontal = 10.dp, vertical = 10.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = s.cancel,
                                    color = c.label,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = 44.dp)
                                    .clip(btnShape)
                                    .background(Color(0xFFD93829))
                                    .liquidPress(pressedScale = 0.95f) { onConfirm(target) }
                                    .padding(horizontal = 10.dp, vertical = 10.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = s.forgetConfirmBtn,
                                    color = Color.White,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun DevicesAddButton(
    contentDescription: String,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
) {
    val c = RcThemeColors.current
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val plusScaleState = animateFloatAsState(
        targetValue = if (pressed) 0.90f else 1f,
        animationSpec = if (pressed) tween(70) else spring(0.66f, 460f),
        label = "plusScale",
    )
    val plusRim = Brush.linearGradient(
        0.0f to c.rimHi,
        0.36f to c.rimMid,
        0.66f to Color.Transparent,
        1.0f to c.rimLo,
    )
    val plusShadow = if (c.isDark) Color(0x66000000) else Color(0x2619233A)
    Box(
        modifier = Modifier
            .size(36.dp)
            .graphicsLayer {
                val s = plusScaleState.value
                scaleX = s
                scaleY = s
            }
            .shadow(
                elevation = if (c.isDark) 6.dp else 5.dp,
                shape = CircleShape,
                ambientColor = plusShadow,
                spotColor = plusShadow,
            )
            .clip(CircleShape)
            .background(c.navBtnBg)
            .border(width = 0.85.dp, brush = plusRim, shape = CircleShape)
            .combinedClickable(
                interactionSource = interaction,
                indication = null,
                onClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    onClick()
                },
                onLongClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    onLongClick()
                },
            ),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = Icons.Rounded.Add,
            contentDescription = contentDescription,
            tint = c.label,
            modifier = Modifier.size(19.dp),
        )
    }
}

internal fun takeFileSendPeer(pending: MutableState<String?>): String? =
    pending.value.also { pending.value = null }

@Composable
private fun DeviceGroupSection(
    title: String,
    devices: List<DeviceItem>,
    layoutSpec: HomeLayoutSpec,
    isOfflineSection: Boolean,
    animationsActive: Boolean,
    renamingDeviceId: String?,
    onStartRename: (DeviceItem) -> Unit,
    onCommitRename: (DeviceItem, String) -> Unit,
    onCancelRename: () -> Unit,
    onSelectDevice: (DeviceItem) -> Unit,
    onRememberDevice: (DeviceItem) -> Unit,
    onAgreeRemember: (DeviceItem) -> Unit,
    onRefuseRemember: (DeviceItem) -> Unit,
    onCancelRemember: (DeviceItem) -> Unit,
    onForgetDevice: (DeviceItem) -> Unit,
    onRetryDevice: (DeviceItem) -> Unit,
    onWakeDevice: (DeviceItem) -> Unit,
    onSendFiles: (DeviceItem) -> Unit,
    onSendText: (DeviceItem) -> Unit,
) {
    val s = RcL10n.current
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(layoutSpec.headerToContentGap),
    ) {
        HomeSectionHeader(
            title = title,
            spec = layoutSpec,
            trailingText = s.countDevices(devices.size),
        )

        HomeSectionGrid(
            items = devices,
            spec = layoutSpec,
            itemKey = { it.id },
            muted = isOfflineSection,
        ) { device ->
            DeviceRow(
                device = device,
                layoutSpec = layoutSpec,
                isRenaming = renamingDeviceId == device.id,
                animationsActive = animationsActive,
                onStartRename = { onStartRename(device) },
                onCommitRename = { onCommitRename(device, it) },
                onCancelRename = onCancelRename,
                onSelect = { onSelectDevice(device) },
                onRemember = { onRememberDevice(device) },
                onAgree = { onAgreeRemember(device) },
                onRefuse = { onRefuseRemember(device) },
                onCancelAsk = { onCancelRemember(device) },
                onForget = { onForgetDevice(device) },
                onRetry = { onRetryDevice(device) },
                onWake = { onWakeDevice(device) },
                onSendFiles = { onSendFiles(device) },
                onSendText = { onSendText(device) },
            )
        }
    }
}

@Composable
private fun DeviceRow(
    device: DeviceItem,
    layoutSpec: HomeLayoutSpec,
    isRenaming: Boolean,
    animationsActive: Boolean,
    onStartRename: () -> Unit,
    onCommitRename: (String) -> Unit,
    onCancelRename: () -> Unit,
    onSelect: () -> Unit,
    onRemember: () -> Unit,
    onAgree: () -> Unit,
    onRefuse: () -> Unit,
    onCancelAsk: () -> Unit,
    onForget: () -> Unit,
    onRetry: () -> Unit,
    onWake: () -> Unit,
    onSendFiles: () -> Unit,
    onSendText: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val askIn = device.ask == "in"
    val askOut = device.ask == "out"
    var checkingWakeReady by remember(device.id, device.status) {
        mutableStateOf(device.status != "checking")
    }
    LaunchedEffect(device.id, device.status) {
        if (device.status == "checking") {
            checkingWakeReady = false
            delay(3_000L)
            checkingWakeReady = true
        } else {
            checkingWakeReady = true
        }
    }
    val isOffline = device.status == "offline" && !askIn
    val isWakingOffline = !device.isOnline && !askIn && device.waking
    val isWakeableOffline = !device.isOnline &&
        !askIn &&
        !askOut &&
        device.canWake &&
        device.isComputer &&
        (device.status != "checking" || checkingWakeReady || device.waking)
    val isUnreachOrRefused = !askIn && (device.status == "unreachable" || device.status == "refused")
    val canTapRow = !isRenaming && (device.isOnline || device.status == "checking" || isUnreachOrRefused || askIn)
    var menuExpanded by remember { mutableStateOf(false) }

    // Quiet Graphite surface discipline: keep pairing request cards on the exact same
    // grouped glass surface without edge-clipping accent bars or full-row gradient washes.
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .alpha(if (isOffline && !isWakingOffline) 0.78f else 1f)
            .liquidPress(
                enabled = canTapRow,
                pressedScale = 0.988f,
                onClick = {
                    when {
                        askIn -> onAgree()
                        device.isOnline || device.status == "checking" -> onSelect()
                        isUnreachOrRefused -> onRetry()
                    }
                },
            ),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = layoutSpec.rowMinHeight)
                .padding(
                    start = layoutSpec.rowStartPadding,
                    end = layoutSpec.rowEndPadding,
                    top = 12.dp,
                    bottom = 12.dp,
                ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(layoutSpec.rowIconGap),
        ) {
        DeviceFormIcon(
            form = device.form,
            offline = isOffline,
            asking = askIn,
            remembered = device.remembered,
        )

        Column(modifier = Modifier.weight(1f)) {
            if (isRenaming) {
                InlineRenameField(
                    initialName = device.name,
                    onCommit = onCommitRename,
                    onCancel = onCancelRename,
                )
            } else {
                Text(
                    text = device.name,
                    color = c.label,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = (-0.15).sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            Spacer(Modifier.height(2.dp))

            // Subtitle strictly following android-v2.html: no "需电脑确认", no "· 已记住"
            val dotColor: Color? = when {
                askIn || askOut -> c.warn
                device.status == "checking" || isWakingOffline -> c.warn
                device.isOnline && device.path == "public" -> c.warn
                device.isOnline -> c.green
                isUnreachOrRefused -> c.red
                else -> null
            }
            val dotBreathing = askIn || askOut || device.status == "checking" || isWakingOffline || (device.isOnline && device.path == "public")
            val subText = when {
                askIn -> s.statusAsking
                askOut -> s.statusSentRemember
                isWakingOffline -> s.statusWaking
                device.status == "checking" -> s.statusChecking
                device.status == "unreachable" -> s.statusUnreachable
                device.status == "refused" -> device.error.ifEmpty { s.statusRefused }
                isOffline -> s.statusOffline
                device.isOnline && device.path == "public" -> s.statusTryingDirect
                device.isOnline -> buildString {
                    val kind = when (device.path) {
                        "direct" -> s.statusDirect
                        "relay" -> s.statusRelay
                        else -> if (s.isEn) "Online" else "在线"
                    }
                    append(kind)
                    if (device.rttMs > 0) {
                        append(" · ${device.rttMs} ms")
                    }
                }
                else -> s.statusOffline
            }
            val subColor = when {
                askIn || isWakingOffline -> c.warnText
                isUnreachOrRefused -> c.redText
                else -> c.label2
            }

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                if (dotColor != null) {
                    StatusDot(color = dotColor, breathing = dotBreathing && animationsActive, size = 7.dp)
                }
                Text(
                    text = subText,
                    color = subColor,
                    fontSize = 12.5.sp,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                    maxLines = if (device.status == "refused" && device.error.isNotEmpty()) 2 else 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        // Right controls
        when {
            askIn -> {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    RowPillButton(
                        label = s.btnRefuse,
                        fg = c.label,
                        bg = c.bgField,
                        onClick = onRefuse,
                    )
                    RowPillButton(
                        label = s.btnAgree,
                        fg = c.onPrimary,
                        bgBrush = Brush.verticalGradient(listOf(c.primaryTop, c.primaryBottom)),
                        onClick = onAgree,
                    )
                }
            }
            askOut -> {
                RowPillButton(
                    label = s.cancel,
                    fg = c.label,
                    bg = c.bgField,
                    onClick = onCancelAsk,
                )
            }
            isUnreachOrRefused -> {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (isWakeableOffline) {
                        LiquidNavCircleButton(
                            onClick = { if (!device.waking) onWake() },
                            contentDescription = if (device.waking) s.btnWaking else s.btnWake,
                            size = 32.dp,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.PowerSettingsNew,
                                contentDescription = null,
                                tint = if (device.waking) c.warnText else c.label,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }
                    LiquidNavCircleButton(
                        onClick = onRetry,
                        contentDescription = s.retry,
                        size = 32.dp,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Refresh,
                            contentDescription = null,
                            tint = c.label,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                    DeviceMenuAnchor(
                        device = device,
                        expanded = menuExpanded,
                        onExpandedChange = { menuExpanded = it },
                        onRename = onStartRename,
                        onRemember = onRemember,
                        onCancelAsk = onCancelAsk,
                        onRetry = onRetry,
                        onWake = onWake,
                        onForget = onForget,
                        onSendFiles = onSendFiles,
                        onSendText = onSendText,
                    )
                }
            }
            else -> {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (!device.remembered && device.isOnline) {
                        RowPillButton(
                            label = s.btnRemember,
                            fg = c.label,
                            bg = c.bgField,
                            onClick = onRemember,
                        )
                    } else if (device.remembered && device.isOnline && device.isComputer) {
                        val rowVm: RcViewModel = androidx.lifecycle.viewmodel.compose.viewModel()
                        LiquidNavCircleButton(
                            onClick = { rowVm.openRemoteFiles(device.id) },
                            contentDescription = if (s.isEn) "Browse computer files" else "浏览电脑文件",
                            size = 32.dp,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.FolderOpen,
                                contentDescription = null,
                                tint = c.label,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    } else if (isWakeableOffline) {
                        LiquidNavCircleButton(
                            onClick = { if (!device.waking) onWake() },
                            contentDescription = if (device.waking) s.btnWaking else s.btnWake,
                            size = 32.dp,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.PowerSettingsNew,
                                contentDescription = null,
                                tint = if (device.waking) c.warnText else c.label,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }
                    DeviceMenuAnchor(
                        device = device,
                        expanded = menuExpanded,
                        onExpandedChange = { menuExpanded = it },
                        onRename = onStartRename,
                        onRemember = onRemember,
                        onCancelAsk = onCancelAsk,
                        onRetry = onRetry,
                        onWake = onWake,
                        onForget = onForget,
                        onSendFiles = onSendFiles,
                        onSendText = onSendText,
                    )
                }
            }
        }
        }
    }
}

@Composable
private fun InlineRenameField(
    initialName: String,
    onCommit: (String) -> Unit,
    onCancel: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val focusManager = LocalFocusManager.current
    val windowInfo = LocalWindowInfo.current
    val keyboard = LocalSoftwareKeyboardController.current
    val requester = remember { FocusRequester() }
    var value by remember(initialName) {
        mutableStateOf(TextFieldValue(initialName, selection = TextRange(0, initialName.length)))
    }
    var hadFocus by remember { mutableStateOf(false) }
    var committed by remember { mutableStateOf(false) }
    var focusRequested by remember { mutableStateOf(false) }

    LaunchedEffect(windowInfo.isWindowFocused) {
        if (!focusRequested && windowInfo.isWindowFocused) {
            focusRequested = true
            withFrameNanos { }
            runCatching { requester.requestFocus() }
            keyboard?.show()
        }
    }

    fun finishCommit() {
        if (committed) return
        committed = true
        onCommit(value.text)
    }

    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        val shape = RoundedCornerShape(8.dp)
        Box(
            modifier = Modifier
                .weight(1f)
                .height(28.dp)
                .clip(shape)
                .background(c.bgField)
                .border(1.2.dp, c.label3, shape)
                .padding(horizontal = 7.dp),
            contentAlignment = Alignment.CenterStart,
        ) {
            BasicTextField(
                value = value,
                onValueChange = { next ->
                    val cleaned = next.text.replace("\n", "").take(64)
                    value = next.copy(text = cleaned)
                },
                singleLine = true,
                textStyle = TextStyle(
                    color = c.label,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                ),
                cursorBrush = SolidColor(c.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(
                    onDone = {
                        finishCommit()
                        focusManager.clearFocus()
                    },
                ),
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(requester)
                    .onFocusChanged { st ->
                        if (hadFocus && !st.isFocused) {
                            finishCommit()
                        }
                        if (st.isFocused) hadFocus = true
                    },
            )
        }
        Box(
            modifier = Modifier
                .size(26.dp)
                .clip(CircleShape)
                .background(c.bgField)
                .liquidPress(pressedScale = 0.88f) {
                    committed = true
                    focusManager.clearFocus()
                    onCancel()
                },
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.Rounded.Close,
                contentDescription = if (s.isEn) "Cancel rename" else "取消重命名",
                tint = c.label2,
                modifier = Modifier.size(14.dp),
            )
        }
    }
}

@Composable
private fun DeviceMenuAnchor(
    device: DeviceItem,
    expanded: Boolean,
    onExpandedChange: (Boolean) -> Unit,
    onRename: () -> Unit,
    onRemember: () -> Unit,
    onCancelAsk: () -> Unit,
    onRetry: () -> Unit,
    onWake: () -> Unit,
    onForget: () -> Unit,
    onSendFiles: () -> Unit,
    onSendText: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val menuVm: RcViewModel = androidx.lifecycle.viewmodel.compose.viewModel()
    val canWakeNow = !device.isOnline && device.canWake && device.isComputer
    val canRecheck = device.status == "offline" || device.status == "unreachable" || device.status == "refused"
    val canRemove = device.remembered || canRecheck
    val canRemember = !device.remembered && device.isOnline && device.ask == "none"
    Box {
        Box(
            modifier = Modifier
                .size(32.dp)
                .clip(CircleShape)
                .liquidPress(pressedScale = 0.88f) { onExpandedChange(true) },
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.Rounded.MoreHoriz,
                contentDescription = if (s.isEn) "Device actions" else "设备操作",
                tint = c.label2,
                modifier = Modifier.size(18.dp),
            )
        }

        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { onExpandedChange(false) },
            offset = DpOffset(x = 0.dp, y = 4.dp),
            containerColor = Color.Transparent,
            shadowElevation = 0.dp,
            tonalElevation = 0.dp,
        ) {
            val popShape = RoundedCornerShape(18.dp)
            val popFill = if (c.isDark) {
                Brush.verticalGradient(listOf(Color(0xF5252730), Color(0xF01B1C23)))
            } else {
                Brush.verticalGradient(listOf(Color(0xFCFFFFFF), Color(0xF7F7F8FC)))
            }
            val popRim = Brush.linearGradient(
                0.0f to c.rimHi,
                0.35f to c.rimMid,
                0.65f to Color.Transparent,
                1.0f to c.rimLo,
            )
            Box(
                modifier = Modifier
                    .widthIn(min = 216.dp, max = 252.dp)
                    .shadow(
                        elevation = 16.dp,
                        shape = popShape,
                        ambientColor = if (c.isDark) Color(0x99000000) else Color(0x2E19243E),
                        spotColor = if (c.isDark) Color(0x99000000) else Color(0x2E19243E),
                    )
                    .clip(popShape)
                    .background(popFill)
                    .border(width = 0.9.dp, brush = popRim, shape = popShape),
            ) {
                Column(modifier = Modifier.padding(6.dp)) {
                    if (device.form != "phone" && device.form != "tablet") {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            if (device.remembered) {
                                SendTile(
                                    label = if (s.isEn) "Browse" else "电脑文件",
                                    icon = Icons.Rounded.FolderOpen,
                                ) {
                                    onExpandedChange(false)
                                    menuVm.openRemoteFiles(device.id)
                                }
                            }
                            SendTile(s.fileSend, Icons.Rounded.AttachFile) {
                                onExpandedChange(false)
                                onSendFiles()
                            }
                            SendTile(s.textTile, Icons.Rounded.TextFields) {
                                onExpandedChange(false)
                                onSendText()
                            }
                        }
                        HairlineDivider(modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp))
                    }
                    PopoverMenuItem(
                        label = s.menuRename,
                        icon = Icons.Rounded.Edit,
                        onClick = {
                            onExpandedChange(false)
                            onRename()
                        },
                    )
                    if (canRemember) {
                        PopoverMenuItem(
                            label = if (s.isEn) "Remember Computer" else "记住这台电脑",
                            icon = Icons.Rounded.Check,
                            onClick = {
                                onExpandedChange(false)
                                onRemember()
                            },
                        )
                    }
                    if (device.ask == "out") {
                        PopoverMenuItem(
                            label = if (s.isEn) "Cancel Request" else "取消记住请求",
                            icon = Icons.Rounded.Close,
                            onClick = {
                                onExpandedChange(false)
                                onCancelAsk()
                            },
                        )
                    }
                    if (device.isComputer) {
                        val wakeSub: String? = when {
                            device.waking -> if (s.isEn) "Waiting for computer…" else "正在等待电脑上线…"
                            device.isOnline -> if (s.isEn) "Computer is already online" else "当前已在线"
                            !device.remembered -> if (s.isEn) "Remember computer first" else "需先互点「记住」配对"
                            !device.canWake -> if (s.isEn) "Connect once while online to learn MAC" else "需先在线连接一次学习网卡地址"
                            else -> null
                        }
                        PopoverMenuItem(
                            label = if (device.waking) s.btnWaking else s.menuWake,
                            subtitle = wakeSub,
                            icon = Icons.Rounded.PowerSettingsNew,
                            dimmed = !canWakeNow,
                            onClick = {
                                onExpandedChange(false)
                                when {
                                    canWakeNow -> if (!device.waking) onWake()
                                    device.isOnline -> menuVm.showToast(
                                        if (s.isEn) "This computer is already online" else "该电脑当前已在线，无需唤醒"
                                    )
                                    !device.remembered -> menuVm.showToast(
                                        if (s.isEn) "Remember this computer while online first" else "请先在电脑在线时互点「记住」后再使用远程唤醒"
                                    )
                                    else -> menuVm.showToast(
                                        if (s.isEn) "Connect once while the computer is online to learn its NIC MAC address"
                                        else "尚未记录该电脑的网卡物理地址，请先在电脑在线时连接一次（或配置同局域网自建中转）"
                                    )
                                }
                            },
                        )
                    }
                    if (canRecheck) {
                        PopoverMenuItem(
                            label = s.menuRecheck,
                            icon = Icons.Rounded.Refresh,
                            onClick = {
                                onExpandedChange(false)
                                onRetry()
                            },
                        )
                    }
                    if (canRemove) {
                        HairlineDivider(modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp))
                        PopoverMenuItem(
                            label = if (device.remembered) s.menuForget else s.menuRemove,
                            icon = Icons.Rounded.DeleteOutline,
                            destructive = true,
                            onClick = {
                                onExpandedChange(false)
                                onForget()
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.SendTile(label: String, icon: ImageVector, onClick: () -> Unit) {
    val c = RcThemeColors.current
    Column(
        Modifier
            .weight(1f)
            .clip(RoundedCornerShape(12.dp))
            .background(c.bgField)
            .liquidPress(pressedScale = 0.97f, onClick = onClick)
            .padding(vertical = 9.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(icon, contentDescription = null, tint = c.label, modifier = Modifier.size(21.dp))
        Text(label, color = c.label, fontSize = 13.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun PopoverMenuItem(
    label: String,
    icon: ImageVector,
    subtitle: String? = null,
    destructive: Boolean = false,
    dimmed: Boolean = false,
    onClick: () -> Unit,
) {
    val c = RcThemeColors.current
    val baseFg = if (destructive) c.redText else c.label
    val fg = if (dimmed) baseFg.copy(alpha = 0.50f) else baseFg
    val baseTint = if (destructive) c.redText else c.label2
    val iconTint = if (dimmed) baseTint.copy(alpha = 0.45f) else baseTint
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 42.dp)
            .clip(RoundedCornerShape(12.dp))
            .liquidPress(pressedScale = 0.97f, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = if (subtitle != null) 6.dp else 0.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = iconTint,
            modifier = Modifier.size(18.dp),
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = label,
                color = fg,
                fontSize = 14.5.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!subtitle.isNullOrEmpty()) {
                Text(
                    text = subtitle,
                    color = c.label3,
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun RowPillButton(
    label: String,
    fg: Color,
    bg: Color = Color.Transparent,
    bgBrush: Brush? = null,
    icon: ImageVector? = null,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(999.dp)
    Row(
        modifier = Modifier
            .heightIn(min = 32.dp)
            .clip(shape)
            .then(
                if (bgBrush != null) Modifier.background(bgBrush) else Modifier.background(bg),
            )
            .liquidPress(pressedScale = 0.92f, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (icon != null) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = fg,
                modifier = Modifier.size(13.5.dp),
            )
        }
        Text(
            text = label,
            color = fg,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
        )
    }
}
