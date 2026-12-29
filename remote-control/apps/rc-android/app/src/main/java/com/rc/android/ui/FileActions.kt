package com.rc.android.ui

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.text.format.Formatter
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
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
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.InsertDriveFile
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Link
import androidx.compose.material.icons.rounded.TextFields
import androidx.compose.material.icons.rounded.UploadFile
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.rc.android.model.DeviceItem
import com.rc.android.state.ActiveFileSend
import com.rc.android.state.FileSendPhase
import com.rc.android.state.RcViewModel
import com.rc.android.state.ReceivedText
import com.rc.android.state.computeTransferBytesPerSec
import com.rc.android.state.fileMime
import com.rc.android.state.formatTransferRate
import com.rc.android.state.validTransferText
import kotlinx.coroutines.delay

@Composable
internal fun BoxScope.SendTextDialog(
    targetName: String?,
    backdrop: GlassBackdrop? = null,
    onSend: (String) -> Boolean,
    onDismiss: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val open = targetName != null
    var displayName by remember { mutableStateOf("") }
    if (targetName != null) {
        displayName = targetName
    }
    var draft by remember { mutableStateOf("") }
    var fieldFocused by remember { mutableStateOf(false) }
    val valid = remember(draft) { validTransferText(draft) }
    val invalid = draft.isNotBlank() && !valid
    val focus = remember { FocusRequester() }
    val windowInfo = LocalWindowInfo.current
    val keyboard = LocalSoftwareKeyboardController.current
    var focusRequestedForTarget by remember(targetName) { mutableStateOf(false) }

    LaunchedEffect(targetName) {
        if (targetName != null) {
            draft = ""
            fieldFocused = false
        }
    }

    LaunchedEffect(targetName, windowInfo.isWindowFocused) {
        if (targetName != null && !focusRequestedForTarget && windowInfo.isWindowFocused) {
            focusRequestedForTarget = true
            withFrameNanos { }
            runCatching { focus.requestFocus() }
            keyboard?.show()
        }
    }

    val closeSheet = {
        keyboard?.hide()
        onDismiss()
    }

    BackHandler(enabled = open, onBack = closeSheet)

    AdaptiveModalOverlay(
        visible = open,
        onDismiss = closeSheet,
        scrimAlpha = if (c.isDark) 0.56f else 0.25f,
    ) { _, maxWidth, showGrabber ->
        LiquidGlassSheetContent(
            title = s.textSendTo(displayName),
            onDismiss = closeSheet,
            backdrop = backdrop,
            showGrabber = showGrabber,
            maxWidth = maxWidth,
        ) {
            val fieldShape = RoundedCornerShape(14.dp)
            val borderWidth = if (invalid || fieldFocused) 1.5.dp else 0.8.dp
            val borderColor = when {
                invalid -> c.red
                fieldFocused -> c.accent
                else -> c.separator
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(fieldShape)
                    .background(c.bgField)
                    .border(borderWidth, borderColor, fieldShape)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {
                        runCatching { focus.requestFocus() }
                        keyboard?.show()
                    }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            ) {
                if (draft.isEmpty()) {
                    Text(
                        text = s.textInputPlaceholder,
                        color = c.label3,
                        fontSize = 15.sp,
                        lineHeight = 21.sp,
                    )
                }
                BasicTextField(
                    value = draft,
                    onValueChange = { draft = it },
                    minLines = 3,
                    maxLines = 6,
                    textStyle = TextStyle(
                        color = c.label,
                        fontSize = 15.sp,
                        lineHeight = 21.sp,
                    ),
                    cursorBrush = SolidColor(c.accent),
                    modifier = Modifier
                        .fillMaxWidth()
                        .focusRequester(focus)
                        .onFocusChanged { fieldFocused = it.isFocused },
                )
            }

            if (invalid) {
                Text(
                    text = s.textInvalid,
                    color = c.redText,
                    fontSize = 12.5.sp,
                    modifier = Modifier.padding(horizontal = 4.dp),
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                LiquidSheetButton(
                    text = s.cancel,
                    onClick = closeSheet,
                    primary = false,
                    modifier = Modifier.weight(1f),
                )
                LiquidSheetButton(
                    text = s.textSend,
                    onClick = {
                        if (onSend(draft)) {
                            keyboard?.hide()
                            onDismiss()
                        }
                    },
                    primary = true,
                    enabled = valid,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
internal fun BoxScope.TextPreviewSheet(
    item: ReceivedText?,
    devices: List<DeviceItem>,
    darkOverlay: Boolean = false,
    onCopy: (ReceivedText) -> Unit,
    onOpenLink: (ReceivedText) -> Unit,
    onDismiss: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val palette = if (darkOverlay) DarkRcPalette else c
    val open = item != null
    var lastItem by remember { mutableStateOf<ReceivedText?>(null) }
    if (item != null) {
        lastItem = item
    }

    BackHandler(enabled = open, onBack = onDismiss)

    AnimatedVisibility(
        visible = open,
        enter = fadeIn(tween(180)),
        exit = fadeOut(tween(150)),
        modifier = Modifier.fillMaxSize(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(if (darkOverlay) Color(0x8F000000) else c.sheetBackdrop)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onDismiss,
                ),
        )
    }

    AnimatedVisibility(
        visible = open,
        enter = fadeIn(tween(180)) + scaleIn(
            initialScale = 0.94f,
            animationSpec = spring(
                dampingRatio = Spring.DampingRatioNoBouncy,
                stiffness = Spring.StiffnessMediumLow,
            ),
        ),
        exit = fadeOut(tween(140)) + scaleOut(targetScale = 0.96f, animationSpec = tween(140)),
        modifier = Modifier
            .align(Alignment.Center)
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 18.dp, vertical = 16.dp),
    ) {
        val current = lastItem ?: return@AnimatedVisibility
        val name = devices.firstOrNull { it.id == current.peer }?.name ?: current.peer.take(8)
        CompositionLocalProvider(LocalRcColors provides palette) {
            GlassModalSurface(
                cornerRadius = 24.dp,
                darkOverlay = darkOverlay,
                elevation = 24.dp,
                modifier = Modifier
                    .widthIn(max = 460.dp)
                    .fillMaxWidth()
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {},
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 18.dp, vertical = 18.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        LiquidIconTile(
                            icon = if (current.isLink) Icons.Rounded.Link else Icons.Rounded.TextFields,
                            tint = palette.label,
                            size = 38.dp,
                            cornerRadius = 11.dp,
                        )
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = s.textFrom(name),
                                color = palette.label,
                                fontSize = 16.5.sp,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = (-0.2).sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = s.textPreviewTitle,
                                color = palette.label2,
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(palette.bgField)
                                .liquidPress(pressedScale = 0.9f, onClick = onDismiss),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Close,
                                contentDescription = s.close,
                                tint = palette.label2,
                                modifier = Modifier.size(15.dp),
                            )
                        }
                    }

                    val wellShape = RoundedCornerShape(14.dp)
                    val wellBg = if (darkOverlay) Color(0x22FFFFFF) else palette.bgField
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 64.dp, max = 220.dp)
                            .clip(wellShape)
                            .background(wellBg)
                            .border(0.6.dp, palette.separator, wellShape)
                            .verticalScroll(rememberScrollState())
                            .padding(14.dp),
                    ) {
                        SelectionContainer {
                            Text(
                                text = current.text,
                                color = palette.label,
                                fontSize = 14.5.sp,
                                lineHeight = 21.sp,
                            )
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        if (current.isLink) {
                            LiquidSheetButton(
                                text = s.copyBtn,
                                onClick = { onCopy(current) },
                                primary = false,
                                darkOverlay = darkOverlay,
                                modifier = Modifier.weight(1f),
                            )
                            LiquidSheetButton(
                                text = s.textOpenLink,
                                onClick = { onOpenLink(current) },
                                primary = true,
                                darkOverlay = darkOverlay,
                                modifier = Modifier.weight(1f),
                            )
                        } else {
                            LiquidSheetButton(
                                text = s.close,
                                onClick = onDismiss,
                                primary = false,
                                darkOverlay = darkOverlay,
                                modifier = Modifier.weight(1f),
                            )
                            LiquidSheetButton(
                                text = s.copyBtn,
                                onClick = { onCopy(current) },
                                primary = true,
                                darkOverlay = darkOverlay,
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun BoxScope.FileReceiveConsent(
    vm: RcViewModel,
    devices: List<DeviceItem>,
    darkOverlay: Boolean = false,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val ctx = LocalContext.current
    val palette = if (darkOverlay) DarkRcPalette else c
    val pending by vm.pendingFiles.collectAsState()
    val busy by vm.receivingFiles.collectAsState()
    val activeEntry = pending.entries.firstOrNull { it.value.confirm && !it.value.hasFiles && it.key !in busy }
    val activeDevice = activeEntry?.let { (peer, _) ->
        devices.firstOrNull { it.id == peer && it.isOnline }
    }
    val open = activeEntry != null && activeDevice != null

    val declineActive: () -> Unit = {
        activeEntry?.let { (peer, offer) -> vm.declineFiles(peer, offer) }
    }

    BackHandler(enabled = open) {
        declineActive()
    }

    LaunchedEffect(activeEntry?.key, activeEntry?.value?.batch, open) {
        if (open) {
            delay(30_000)
            declineActive()
        }
    }

    AnimatedVisibility(
        visible = open,
        enter = fadeIn(tween(180)),
        exit = fadeOut(tween(150)),
        modifier = Modifier.fillMaxSize(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(if (darkOverlay) Color(0x8F000000) else c.sheetBackdrop)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = declineActive,
                ),
        )
    }

    AnimatedVisibility(
        visible = open,
        enter = fadeIn(tween(180)) + scaleIn(
            initialScale = 0.94f,
            animationSpec = spring(
                dampingRatio = Spring.DampingRatioNoBouncy,
                stiffness = Spring.StiffnessMediumLow,
            ),
        ),
        exit = fadeOut(tween(140)) + scaleOut(targetScale = 0.96f, animationSpec = tween(140)),
        modifier = Modifier
            .align(Alignment.Center)
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 18.dp, vertical = 16.dp),
    ) {
        val entry = activeEntry ?: return@AnimatedVisibility
        val device = activeDevice ?: return@AnimatedVisibility
        val (peer, offer) = entry
        val progress = remember(peer, offer.batch) { Animatable(1f) }
        LaunchedEffect(peer, offer.batch) {
            progress.snapTo(1f)
            progress.animateTo(
                targetValue = 0f,
                animationSpec = tween(durationMillis = 30_000, easing = LinearEasing),
            )
        }

        CompositionLocalProvider(LocalRcColors provides palette) {
            GlassModalSurface(
                cornerRadius = 24.dp,
                darkOverlay = darkOverlay,
                elevation = 24.dp,
                modifier = Modifier
                    .widthIn(max = 440.dp)
                    .fillMaxWidth()
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {},
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 18.dp, vertical = 18.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        if (offer.textCount > 0 && offer.count == offer.textCount) {
                            LiquidIconTile(
                                icon = Icons.Rounded.TextFields,
                                tint = palette.label,
                                size = 40.dp,
                                cornerRadius = 11.dp,
                            )
                        } else {
                            DeviceFormIcon(
                                form = device.form,
                                offline = false,
                                asking = false,
                                remembered = device.remembered,
                            )
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = if (offer.textCount > 0) s.textFrom(device.name) else s.fileReceiveTitle,
                                color = palette.label,
                                fontSize = 17.sp,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = (-0.2).sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (offer.count > offer.textCount) {
                                Text(
                                    text = s.filePendingSummary(
                                        device.name,
                                        offer.count,
                                        Formatter.formatFileSize(ctx, offer.bytes),
                                    ),
                                    color = palette.label2,
                                    fontSize = 13.sp,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.padding(top = 2.dp),
                                )
                            }
                        }
                    }

                    offer.textPreview?.takeIf { it.isNotBlank() }?.let { previewText ->
                        val wellShape = RoundedCornerShape(14.dp)
                        val wellBg = if (darkOverlay) Color(0x22FFFFFF) else palette.bgField
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(wellShape)
                                .background(wellBg)
                                .border(0.6.dp, palette.separator, wellShape)
                                .padding(horizontal = 14.dp, vertical = 11.dp),
                        ) {
                            Text(
                                text = previewText,
                                color = palette.label,
                                fontSize = 14.sp,
                                lineHeight = 20.sp,
                                maxLines = 4,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }

                    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(3.dp)
                                .clip(CircleShape)
                                .background(palette.separator),
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxHeight()
                                    .fillMaxWidth(progress.value.coerceIn(0f, 1f))
                                    .clip(CircleShape)
                                    .background(palette.accent.copy(alpha = 0.72f)),
                            )
                        }
                        Text(
                            text = s.fileConfirmCountdown,
                            color = palette.label3,
                            fontSize = 11.5.sp,
                        )
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        LiquidSheetButton(
                            text = s.cancel,
                            onClick = { vm.declineFiles(peer, offer) },
                            primary = false,
                            darkOverlay = darkOverlay,
                            modifier = Modifier.weight(1f),
                        )
                        LiquidSheetButton(
                            text = s.fileReceive,
                            onClick = { vm.receiveFiles(peer, offer) },
                            primary = true,
                            darkOverlay = darkOverlay,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun BoxScope.FileShareTarget(
    vm: RcViewModel,
    darkOverlay: Boolean = false,
    backdrop: GlassBackdrop? = null,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val ctx = LocalContext.current
    val palette = if (darkOverlay) DarkRcPalette else c
    val shared = vm.sharedItems.collectAsState().value
    val ui by vm.ui.collectAsState()
    val computers = remember(ui.devices) {
        ui.devices.filter { it.isOnline && it.form !in listOf("phone", "tablet") }
    }
    val ready = ui.localDeviceId.isNotEmpty()
    var scanning by remember(shared) { mutableStateOf(true) }
    val open = shared != null
    val dismiss = { vm.sharedItems.value = null }

    BackHandler(enabled = open, onBack = dismiss)

    // Startup and foreground already request a scan. Empty scans don't emit a devices callback.
    LaunchedEffect(shared, ready, scanning) {
        if (shared != null && ready && scanning) {
            delay(1500)
            scanning = false
        }
    }

    val posture = LocalMobileFormPosture.current
    var lastShared by remember { mutableStateOf(shared) }
    if (shared != null) {
        lastShared = shared
    }
    val listMaxHeight = when {
        posture.isCompactPhoneLandscape -> 180.dp
        posture.isUnfolded -> 300.dp
        else -> 260.dp
    }

    AdaptiveModalOverlay(
        visible = open,
        onDismiss = dismiss,
        darkOverlay = darkOverlay,
        scrimAlpha = if (darkOverlay || c.isDark) 0.56f else 0.25f,
    ) { _, maxWidth, showGrabber ->
        val current = lastShared ?: return@AdaptiveModalOverlay
        val title = if (current.text != null) s.textChooseTarget else s.fileSendTo(current.files.size)
        LiquidGlassSheetContent(
            title = title,
            onDismiss = dismiss,
            darkOverlay = darkOverlay,
            backdrop = backdrop,
            showGrabber = showGrabber,
            maxWidth = maxWidth,
        ) {
            CompositionLocalProvider(LocalRcColors provides palette) {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    current.text?.takeIf { it.isNotBlank() }?.let { sharedText ->
                        val wellShape = RoundedCornerShape(14.dp)
                        val wellBg = if (darkOverlay) Color(0x22FFFFFF) else palette.bgField
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(wellShape)
                                .background(wellBg)
                                .border(0.6.dp, palette.separator, wellShape)
                                .padding(horizontal = 14.dp, vertical = 10.dp),
                        ) {
                            Text(
                                text = sharedText,
                                color = palette.label,
                                fontSize = 13.5.sp,
                                lineHeight = 19.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }

                    if (computers.isNotEmpty()) {
                        Text(
                            text = s.fileChooseDeviceHint,
                            color = palette.label2,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.padding(horizontal = 4.dp),
                        )
                    }

                    val listShape = RoundedCornerShape(14.dp)
                    val listBg = if (darkOverlay) Color(0x14FFFFFF) else palette.bgField.copy(alpha = 0.65f)
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(listShape)
                            .background(listBg),
                    ) {
                        if (computers.isEmpty()) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 16.dp, vertical = 20.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                when {
                                    ui.initError != null -> Text(
                                        text = s.initFailedPrefix + ui.initError,
                                        color = palette.redText,
                                        fontSize = 13.sp,
                                    )
                                    scanning -> Row(
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        StatusDot(color = palette.label2, breathing = true, size = 7.dp)
                                        Spacer(Modifier.width(10.dp))
                                        Text(
                                            text = s.scanningLanEmpty,
                                            color = palette.label2,
                                            fontSize = 13.5.sp,
                                        )
                                    }
                                    else -> Text(
                                        text = s.fileOffline,
                                        color = palette.label2,
                                        fontSize = 13.5.sp,
                                    )
                                }
                            }
                        } else {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(max = listMaxHeight)
                                    .verticalScroll(rememberScrollState()),
                            ) {
                                computers.forEachIndexed { idx, device ->
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .liquidPress(pressedScale = 0.985f) {
                                                if (shared != null) {
                                                    if (current.text != null) {
                                                        vm.sendText(device.id, current.text)
                                                    } else {
                                                        vm.sendFiles(device.id, current.files)
                                                    }
                                                    dismiss()
                                                }
                                            }
                                            .padding(horizontal = 14.dp, vertical = 11.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        DeviceFormIcon(
                                            form = device.form,
                                            offline = false,
                                            asking = false,
                                            remembered = device.remembered,
                                        )
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = device.name,
                                                color = palette.label,
                                                fontSize = 15.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                            Text(
                                                text = device.shortId,
                                                color = palette.label2,
                                                fontSize = 12.sp,
                                                fontFamily = FontFamily.Monospace,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                        }
                                        Icon(
                                            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                                            contentDescription = null,
                                            tint = palette.label3,
                                            modifier = Modifier.size(18.dp),
                                        )
                                    }
                                    if (idx < computers.lastIndex) {
                                        HairlineDivider(modifier = Modifier.padding(start = 66.dp))
                                    }
                                }
                            }
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        LiquidSheetButton(
                            text = s.cancel,
                            onClick = dismiss,
                            primary = false,
                            darkOverlay = darkOverlay,
                            modifier = Modifier.weight(1f),
                        )
                        LiquidSheetButton(
                            text = s.fileRefresh,
                            onClick = {
                                scanning = true
                                vm.triggerScan(ctx)
                            },
                            primary = true,
                            enabled = ready && !scanning,
                            busy = ready && scanning && computers.isEmpty(),
                            darkOverlay = darkOverlay,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }
}

private sealed class HomeTransferEntry(val key: String) {
    class ActiveSend(
        val send: ActiveFileSend,
        val device: DeviceItem?,
    ) : HomeTransferEntry("send:${send.peer}:${send.jobId}")
    class TextItem(val item: ReceivedText) : HomeTransferEntry("text:${item.peer}:${item.id}")
    class PendingOffer(
        val peer: String,
        val offer: com.rc.android.state.PendingFiles,
        val device: DeviceItem,
    ) : HomeTransferEntry("offer:$peer:${offer.count}:${offer.bytes}")
    class ActivePull(
        val pull: com.rc.android.state.ActiveFilePull,
        val device: DeviceItem?,
    ) : HomeTransferEntry("pull:${pull.peer}:${pull.jobId}")
    class RecentFile(val file: com.rc.android.state.SavedFile) : HomeTransferEntry("recent:${file.uri}")
}

private fun buildHomeTransferEntries(
    devices: List<DeviceItem>,
    texts: List<ReceivedText>,
    pending: Map<String, com.rc.android.state.PendingFiles>,
    busy: Set<String>,
    activePulls: Map<String, com.rc.android.state.ActiveFilePull>,
    activeSends: Map<String, ActiveFileSend> = emptyMap(),
    recent: com.rc.android.state.SavedFile?,
): List<HomeTransferEntry> = buildList {
    activeSends.values
        .sortedByDescending { it.startedAtMs }
        .forEach { send ->
            val device = devices.firstOrNull { it.id == send.peer }
            add(HomeTransferEntry.ActiveSend(send, device))
        }
    texts.forEach { add(HomeTransferEntry.TextItem(it)) }
    pending.entries.forEach { (peer, offer) ->
        if (offer.confirm || offer.hasFiles || (offer.count == offer.textCount && peer in busy)) return@forEach
        val device = devices.firstOrNull { it.id == peer && it.isOnline } ?: return@forEach
        add(HomeTransferEntry.PendingOffer(peer, offer, device))
    }
    activePulls.values.forEach { pull ->
        if (pending[pull.peer]?.takeIf { !it.confirm && !it.hasFiles } != null) return@forEach
        val device = devices.firstOrNull { it.id == pull.peer }
        add(HomeTransferEntry.ActivePull(pull, device))
    }
    recent?.let { add(HomeTransferEntry.RecentFile(it)) }
}

internal fun hasVisibleFilePendingEntries(
    devices: List<DeviceItem>,
    texts: List<ReceivedText>,
    pending: Map<String, com.rc.android.state.PendingFiles>,
    busy: Set<String>,
    activePulls: Map<String, com.rc.android.state.ActiveFilePull>,
    activeSends: Map<String, ActiveFileSend> = emptyMap(),
    recent: com.rc.android.state.SavedFile?,
): Boolean = buildHomeTransferEntries(devices, texts, pending, busy, activePulls, activeSends, recent).isNotEmpty()

@Composable
internal fun FilePendingRows(
    devices: List<DeviceItem>,
    layoutSpec: HomeLayoutSpec = computeHomeLayoutSpec(390.dp),
) {
    val vm = viewModel<RcViewModel>()
    val pending by vm.pendingFiles.collectAsState()
    val busy by vm.receivingFiles.collectAsState()
    val activePulls by vm.activeFilePulls.collectAsState()
    val activeSends by RcViewModel.activeFileSends.collectAsState()
    val recent by vm.lastReceivedFile.collectAsState()
    val texts by RcViewModel.receivedTexts.collectAsState()
    val ctx = LocalContext.current
    val c = RcThemeColors.current
    val s = RcL10n.current

    val entries = buildHomeTransferEntries(
        devices = devices,
        texts = texts,
        pending = pending,
        busy = busy,
        activePulls = activePulls,
        activeSends = activeSends,
        recent = recent,
    )

    if (entries.isEmpty()) return

    val actionInset = layoutSpec.dividerStartInset - layoutSpec.rowStartPadding
    val cardModifier = if (layoutSpec.isExpanded) {
        Modifier.fillMaxSize()
    } else {
        Modifier.fillMaxWidth()
    }
    val cardArrangement = if (layoutSpec.isExpanded) {
        Arrangement.spacedBy(10.dp, Alignment.Top)
    } else {
        Arrangement.spacedBy(10.dp)
    }
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(layoutSpec.headerToContentGap),
    ) {
        HomeSectionHeader(
            title = s.fileIncomingSection,
            spec = layoutSpec,
        )
        HomeSectionGrid(
            items = entries,
            spec = layoutSpec,
            itemKey = { it.key },
            contentAlignment = Alignment.TopStart,
        ) { entry ->
            when (entry) {
                is HomeTransferEntry.ActiveSend -> {
                    val send = entry.send
                    val peerName = entry.device?.name ?: send.peer.take(8)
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
                        label = "uploadCardProgress",
                    )
                    val pct = send.progressPercent
                    val showPct = isDone || send.totalBytes > 0L
                    val subtitle = when (send.phase) {
                        FileSendPhase.Preparing -> s.filePreparingTo(peerName)
                        FileSendPhase.Sending -> s.fileSendingTo(peerName)
                        FileSendPhase.Completed -> s.fileSentTo(peerName)
                    }
                    val bytesSummary = if (send.totalBytes > 0L) {
                        "${Formatter.formatFileSize(ctx, send.doneBytes)} / ${Formatter.formatFileSize(ctx, send.totalBytes)}"
                    } else null
                    val detailLeft = when (send.phase) {
                        FileSendPhase.Preparing -> if (bytesSummary != null) "${s.filePreparingShort} · $bytesSummary" else s.filePreparingReading
                        FileSendPhase.Sending -> bytesSummary ?: s.fileSendingWaiting
                        FileSendPhase.Completed -> if (send.totalBytes > 0L) {
                            "${s.fileComplete} · ${Formatter.formatFileSize(ctx, send.totalBytes)}"
                        } else {
                            s.fileComplete
                        }
                    }
                    val rateText = if (send.phase == FileSendPhase.Sending) {
                        val elapsedMs = android.os.SystemClock.elapsedRealtime() - send.transferStartedAtMs
                        computeTransferBytesPerSec(send.doneBytes, elapsedMs)?.let(::formatTransferRate)
                    } else null
                    Column(
                        modifier = cardModifier
                            .padding(
                                start = layoutSpec.rowStartPadding,
                                end = layoutSpec.rowEndPadding,
                                top = 12.dp,
                                bottom = 12.dp,
                            ),
                        verticalArrangement = if (layoutSpec.isExpanded) Arrangement.SpaceBetween else Arrangement.spacedBy(8.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(layoutSpec.rowIconGap),
                        ) {
                            LiquidIconTile(
                                icon = if (isDone) Icons.Rounded.Check else Icons.Rounded.UploadFile,
                                tint = if (isDone) c.accent else c.label,
                                size = HomeLayoutDefaults.RowIconSize,
                                cornerRadius = 11.dp,
                            )
                            Column(
                                modifier = Modifier.weight(1f),
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                Text(
                                    text = send.label,
                                    color = c.label,
                                    fontSize = 14.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = subtitle,
                                    color = c.label2,
                                    fontSize = 12.5.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            if (showPct) {
                                Text(
                                    text = "$pct%",
                                    color = if (isDone) c.accent else c.label,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    style = TextStyle(fontFeatureSettings = "tnum"),
                                    maxLines = 1,
                                )
                            }
                        }
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(start = actionInset, top = if (layoutSpec.isExpanded) 10.dp else 0.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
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
                                        .fillMaxWidth(animatedFrac)
                                        .clip(CircleShape)
                                        .background(if (isPrep) c.accent.copy(alpha = 0.55f) else c.accent),
                                )
                            }
                        }
                    }
                }

                is HomeTransferEntry.TextItem -> {
                    val item = entry.item
                    val name = devices.firstOrNull { it.id == item.peer }?.name ?: item.peer.take(8)
                    Column(
                        modifier = cardModifier
                            .padding(
                                start = layoutSpec.rowStartPadding,
                                end = layoutSpec.rowEndPadding,
                                top = 12.dp,
                                bottom = 12.dp,
                            ),
                        verticalArrangement = if (layoutSpec.isExpanded) Arrangement.SpaceBetween else cardArrangement,
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(layoutSpec.rowIconGap),
                        ) {
                            LiquidIconTile(
                                icon = if (item.isLink) Icons.Rounded.Link else Icons.Rounded.TextFields,
                                tint = c.label,
                                size = HomeLayoutDefaults.RowIconSize,
                                cornerRadius = 11.dp,
                                modifier = Modifier.clickable(
                                    interactionSource = remember { MutableInteractionSource() },
                                    indication = null,
                                ) { vm.textPreview.value = item },
                            )
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable(
                                        interactionSource = remember { MutableInteractionSource() },
                                        indication = null,
                                    ) { vm.textPreview.value = item },
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                Text(
                                    text = s.textFrom(name),
                                    color = c.label,
                                    fontSize = 14.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = item.text,
                                    color = c.label2,
                                    fontSize = 13.5.sp,
                                    lineHeight = 18.5.sp,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = s.textTapToPreview,
                                    color = c.label3,
                                    fontSize = 11.5.sp,
                                )
                            }
                            SmallDismissButton(
                                contentDescription = s.close,
                                onClick = { vm.dismissText(ctx, item) },
                            )
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(
                                    start = actionInset,
                                    top = if (layoutSpec.isExpanded) 10.dp else 0.dp,
                                ),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            if (item.isLink) {
                                LiquidRowPillButton(
                                    text = s.textOpenLink,
                                    onClick = { vm.useText(ctx, item, open = true) },
                                    primary = true,
                                )
                                LiquidRowPillButton(
                                    text = s.copyBtn,
                                    onClick = { vm.useText(ctx, item, open = false) },
                                    primary = false,
                                )
                            } else {
                                LiquidRowPillButton(
                                    text = s.copyBtn,
                                    onClick = { vm.useText(ctx, item, open = false) },
                                    primary = true,
                                )
                            }
                        }
                    }
                }

                is HomeTransferEntry.PendingOffer -> {
                    val peer = entry.peer
                    val offer = entry.offer
                    val device = entry.device
                    val isBusy = peer in busy
                    Column(
                        modifier = cardModifier
                            .padding(
                                start = layoutSpec.rowStartPadding,
                                end = layoutSpec.rowEndPadding,
                                top = 12.dp,
                                bottom = 12.dp,
                            ),
                        verticalArrangement = if (layoutSpec.isExpanded) Arrangement.SpaceBetween else Arrangement.spacedBy(10.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(layoutSpec.rowIconGap),
                        ) {
                            LiquidIconTile(
                                icon = Icons.Rounded.Download,
                                tint = c.label,
                                size = HomeLayoutDefaults.RowIconSize,
                                cornerRadius = 11.dp,
                            )
                            Column(
                                modifier = Modifier.weight(1f),
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                Text(
                                    text = device.name,
                                    color = c.label,
                                    fontSize = 14.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = s.filePendingSummary(
                                        device.name,
                                        offer.count,
                                        Formatter.formatFileSize(ctx, offer.bytes),
                                    ),
                                    color = c.label2,
                                    fontSize = 13.sp,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            SmallDismissButton(
                                contentDescription = s.close,
                                onClick = { vm.declineFiles(peer, offer) },
                            )
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(
                                    start = actionInset,
                                    top = if (layoutSpec.isExpanded) 10.dp else 0.dp,
                                ),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            LiquidRowPillButton(
                                text = if (isBusy) s.fileRunning else s.fileReceive,
                                onClick = { vm.receiveFiles(peer, offer) },
                                primary = true,
                                enabled = !isBusy,
                            )
                        }
                    }
                }

                is HomeTransferEntry.ActivePull -> {
                    val pull = entry.pull
                    val device = entry.device
                    val peerName = device?.name ?: pull.peer.take(8)
                    val frac = if (pull.totalBytes > 0L) {
                        (pull.doneBytes.toFloat() / pull.totalBytes.toFloat()).coerceIn(0f, 1f)
                    } else {
                        0f
                    }
                    val pct = (frac * 100f).toInt().coerceIn(0, 100)
                    val progressSummary = if (pull.totalBytes > 0L) {
                        "${s.apkReceivingPct(pct)} · ${Formatter.formatFileSize(ctx, pull.doneBytes)} / ${Formatter.formatFileSize(ctx, pull.totalBytes)}"
                    } else {
                        s.apkReceivingPreparing
                    }
                    Column(
                        modifier = cardModifier
                            .padding(
                                start = layoutSpec.rowStartPadding,
                                end = layoutSpec.rowEndPadding,
                                top = 12.dp,
                                bottom = 12.dp,
                            ),
                        verticalArrangement = if (layoutSpec.isExpanded) Arrangement.SpaceBetween else Arrangement.spacedBy(8.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(layoutSpec.rowIconGap),
                        ) {
                            LiquidIconTile(
                                icon = Icons.Rounded.Download,
                                tint = c.label,
                                size = HomeLayoutDefaults.RowIconSize,
                                cornerRadius = 11.dp,
                            )
                            Column(
                                modifier = Modifier.weight(1f),
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                Text(
                                    text = peerName,
                                    color = c.label,
                                    fontSize = 14.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = s.fileRunning,
                                    color = c.label2,
                                    fontSize = 12.5.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(start = actionInset, top = if (layoutSpec.isExpanded) 10.dp else 0.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Text(
                                text = progressSummary,
                                color = c.label2,
                                fontSize = 12.5.sp,
                                style = TextStyle(fontFeatureSettings = "tnum"),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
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
                                        .fillMaxWidth(frac.coerceAtLeast(0.04f))
                                        .clip(CircleShape)
                                        .background(c.accent),
                                )
                            }
                        }
                    }
                }

                is HomeTransferEntry.RecentFile -> {
                    val file = entry.file
                    val isApk = file.name.endsWith(".apk", ignoreCase = true)
                    Column(
                        modifier = cardModifier
                            .padding(
                                start = layoutSpec.rowStartPadding,
                                end = layoutSpec.rowEndPadding,
                                top = 12.dp,
                                bottom = 12.dp,
                            ),
                        verticalArrangement = if (layoutSpec.isExpanded) Arrangement.SpaceBetween else Arrangement.spacedBy(10.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(layoutSpec.rowIconGap),
                        ) {
                            LiquidIconTile(
                                icon = Icons.AutoMirrored.Rounded.InsertDriveFile,
                                tint = c.label,
                                size = HomeLayoutDefaults.RowIconSize,
                                cornerRadius = 11.dp,
                            )
                            Column(
                                modifier = Modifier.weight(1f),
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                Text(
                                    text = s.fileComplete,
                                    color = c.label2,
                                    fontSize = 12.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = s.fileReceived(file.name),
                                    color = c.label,
                                    fontSize = 14.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            SmallDismissButton(
                                contentDescription = s.close,
                                onClick = { vm.lastReceivedFile.value = null },
                            )
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(
                                    start = actionInset,
                                    top = if (layoutSpec.isExpanded) 10.dp else 0.dp,
                                ),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            LiquidRowPillButton(
                                text = if (isApk) s.fileInstall else s.fileOpen,
                                onClick = {
                                    try {
                                        if (isApk && !ctx.packageManager.canRequestPackageInstalls()) {
                                            ctx.startActivity(
                                                Intent(
                                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                                    Uri.parse("package:${ctx.packageName}"),
                                                ),
                                            )
                                        } else {
                                            val mime = if (isApk) {
                                                fileMime(file.name)
                                            } else {
                                                ctx.contentResolver.getType(file.uri) ?: fileMime(file.name)
                                            }
                                            ctx.startActivity(
                                                Intent(Intent.ACTION_VIEW)
                                                    .setDataAndType(file.uri, mime)
                                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
                                            )
                                        }
                                    } catch (_: ActivityNotFoundException) {
                                        vm.showToast(s.fileNoViewer)
                                    } catch (e: SecurityException) {
                                        vm.showToast(s.fileOpenFailed(e.message))
                                    }
                                },
                                primary = true,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun ActiveUploadBanner(
    sends: Map<String, ActiveFileSend>,
    devices: List<DeviceItem>,
    visible: Boolean,
    darkOverlay: Boolean,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val ctx = LocalContext.current
    val palette = if (darkOverlay) DarkRcPalette else c
    val primary = sends.values.minByOrNull { it.startedAtMs }
    var lastSend by remember { mutableStateOf<ActiveFileSend?>(null) }
    var lastTaskCount by remember { mutableStateOf(0) }
    if (primary != null) {
        lastSend = primary
        lastTaskCount = sends.size
    }

    AnimatedVisibility(
        visible = visible && primary != null,
        enter = fadeIn(tween(180)) + slideInVertically(initialOffsetY = { -it / 2 }),
        exit = fadeOut(tween(150)) + slideOutVertically(targetOffsetY = { -it / 2 }),
        modifier = modifier,
    ) {
        val current = lastSend ?: return@AnimatedVisibility
        val peerName = devices.firstOrNull { it.id == current.peer }?.name ?: current.peer.take(8)
        val isDone = current.phase == FileSendPhase.Completed
        val isPrep = current.phase == FileSendPhase.Preparing
        val targetFrac = when {
            isDone -> 1f
            current.totalBytes > 0L -> current.progressFraction.coerceAtLeast(0.03f)
            else -> 0.08f
        }
        val animatedFrac by animateFloatAsState(
            targetValue = targetFrac,
            animationSpec = tween(durationMillis = 120, easing = LinearEasing),
            label = "uploadBannerProgress",
        )
        val pct = current.progressPercent
        val showPct = isDone || current.totalBytes > 0L
        val extraSuffix = if (lastTaskCount > 1) " · ${s.fileUploadQueueExtra(lastTaskCount - 1)}" else ""
        val bytesSummary = if (current.totalBytes > 0L) {
            "${Formatter.formatFileSize(ctx, current.doneBytes)} / ${Formatter.formatFileSize(ctx, current.totalBytes)}"
        } else null
        val rateText = if (current.phase == FileSendPhase.Sending) {
            val elapsedMs = android.os.SystemClock.elapsedRealtime() - current.transferStartedAtMs
            computeTransferBytesPerSec(current.doneBytes, elapsedMs)?.let(::formatTransferRate)
        } else null
        val subtitleLeft = when (current.phase) {
            FileSendPhase.Preparing -> if (bytesSummary != null) {
                "${s.filePreparingShort} · $bytesSummary$extraSuffix"
            } else {
                "${s.filePreparingTo(peerName)}$extraSuffix"
            }
            FileSendPhase.Sending -> if (bytesSummary != null) {
                "$bytesSummary$extraSuffix"
            } else {
                "${s.fileSendingTo(peerName)}$extraSuffix"
            }
            FileSendPhase.Completed -> buildString {
                append(s.fileSentTo(peerName))
                if (current.totalBytes > 0L) append(" · ").append(Formatter.formatFileSize(ctx, current.totalBytes))
                append(extraSuffix)
            }
        }

        CompositionLocalProvider(LocalRcColors provides palette) {
            GlassModalSurface(
                cornerRadius = 22.dp,
                darkOverlay = darkOverlay,
                elevation = 14.dp,
                modifier = Modifier.widthIn(max = 440.dp),
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 13.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        LiquidIconTile(
                            icon = if (isDone) Icons.Rounded.Check else Icons.Rounded.UploadFile,
                            tint = if (isDone) palette.accent else palette.label,
                            size = 34.dp,
                            cornerRadius = 10.dp,
                        )
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            Text(
                                text = current.label,
                                color = palette.label,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = subtitleLeft,
                                    color = palette.label2,
                                    fontSize = 11.5.sp,
                                    style = TextStyle(fontFeatureSettings = "tnum"),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f, fill = false),
                                )
                                if (rateText != null) {
                                    Text(
                                        text = rateText,
                                        color = palette.label3,
                                        fontSize = 11.5.sp,
                                        style = TextStyle(fontFeatureSettings = "tnum"),
                                        maxLines = 1,
                                    )
                                }
                            }
                        }
                        if (showPct) {
                            Text(
                                text = "$pct%",
                                color = if (isDone) palette.accent else palette.label,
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
                            .height(3.dp)
                            .clip(CircleShape)
                            .background(palette.bgField),
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxHeight()
                                .fillMaxWidth(animatedFrac)
                                .clip(CircleShape)
                                .background(if (isPrep) palette.accent.copy(alpha = 0.55f) else palette.accent),
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun IncomingTextBanner(
    item: ReceivedText?,
    devices: List<DeviceItem>,
    darkOverlay: Boolean,
    onPreview: (ReceivedText) -> Unit,
    onAction: (ReceivedText) -> Unit,
    onDismiss: (ReceivedText) -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val palette = if (darkOverlay) DarkRcPalette else c
    var lastItem by remember { mutableStateOf<ReceivedText?>(null) }
    if (item != null) {
        lastItem = item
    }

    AnimatedVisibility(
        visible = item != null,
        enter = fadeIn(tween(180)) + slideInVertically(initialOffsetY = { -it / 2 }),
        exit = fadeOut(tween(150)) + slideOutVertically(targetOffsetY = { -it / 2 }),
        modifier = modifier,
    ) {
        val current = lastItem ?: return@AnimatedVisibility
        val name = devices.firstOrNull { it.id == current.peer }?.name ?: current.peer.take(8)
        CompositionLocalProvider(LocalRcColors provides palette) {
            GlassModalSurface(
                cornerRadius = 22.dp,
                darkOverlay = darkOverlay,
                elevation = 14.dp,
                modifier = Modifier.widthIn(max = 440.dp),
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                        ) { onPreview(current) }
                        .padding(start = 12.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    LiquidIconTile(
                        icon = if (current.isLink) Icons.Rounded.Link else Icons.Rounded.TextFields,
                        tint = palette.label,
                        size = 34.dp,
                        cornerRadius = 10.dp,
                    )
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(1.dp),
                    ) {
                        Text(
                            text = s.textFrom(name),
                            color = palette.label,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = current.text,
                            color = palette.label2,
                            fontSize = 12.sp,
                            lineHeight = 16.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    LiquidRowPillButton(
                        text = if (current.isLink) s.textOpenLink else s.copyBtn,
                        onClick = { onAction(current) },
                        primary = true,
                        darkOverlay = darkOverlay,
                    )
                    SmallDismissButton(
                        contentDescription = s.close,
                        onClick = { onDismiss(current) },
                    )
                }
            }
        }
    }
}

@Composable
private fun GlassModalSurface(
    cornerRadius: Dp,
    darkOverlay: Boolean,
    elevation: Dp,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    val palette = if (darkOverlay) DarkRcPalette else RcThemeColors.current
    val shape = RoundedCornerShape(cornerRadius)
    val rim = Brush.linearGradient(
        0.0f to palette.rimHi,
        0.35f to palette.rimMid,
        0.65f to Color.Transparent,
        1.0f to palette.rimLo,
    )
    val shadowColor = if (palette.isDark) Color(0x9E000000) else Color(0x3D19243E)
    val modalBg = if (palette.isDark) Color(0xF51C1D24) else Color(0xFAFFFFFF)
    Box(
        modifier = modifier
            .shadow(
                elevation = elevation,
                shape = shape,
                ambientColor = shadowColor,
                spotColor = shadowColor,
            )
            .clip(shape)
            .background(modalBg)
            .border(width = 1.dp, brush = rim, shape = shape),
        content = content,
    )
}

@Composable
private fun SmallDismissButton(
    contentDescription: String,
    onClick: () -> Unit,
) {
    val c = RcThemeColors.current
    Box(
        modifier = Modifier
            .size(44.dp)
            .clip(CircleShape)
            .liquidPress(pressedScale = 0.88f, onClick = onClick)
            .semantics { this.contentDescription = contentDescription },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(26.dp)
                .clip(CircleShape)
                .background(c.bgField),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.Rounded.Close,
                contentDescription = null,
                tint = c.label2,
                modifier = Modifier.size(13.dp),
            )
        }
    }
}
