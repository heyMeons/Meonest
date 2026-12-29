package com.rc.android.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.state.AGENT_KIND_ANTIGRAVITY
import com.rc.android.state.AGY_DASHBOARD_URL
import com.rc.android.state.AgentToolItem
import com.rc.android.state.extractAgentUrl
import com.rc.android.state.formatAgentSubtitle
import com.rc.android.state.inferAgentName
import kotlinx.coroutines.delay

internal data class AgentEditorState(
    val editing: AgentToolItem? = null,
)

@Composable
internal fun AgentToolsGroupSection(
    items: List<AgentToolItem>,
    layoutSpec: HomeLayoutSpec,
    onConnect: (AgentToolItem) -> Unit,
    onCopyLink: (AgentToolItem) -> Unit,
    onOpenAdd: () -> Unit,
    onOpenEdit: (AgentToolItem) -> Unit,
    onRemove: (AgentToolItem) -> Unit,
    onQuickAddAgyAccount: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(layoutSpec.headerToContentGap),
    ) {
        HomeSectionHeader(
            title = s.agentToolsSection,
            spec = layoutSpec,
            trailingAction = {
                Box(
                    modifier = Modifier
                        .sizeIn(minWidth = 36.dp, minHeight = 32.dp)
                        .clip(CircleShape)
                        .liquidPress(pressedScale = 0.90f, onClick = onOpenAdd),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        modifier = Modifier
                            .size(28.dp)
                            .clip(CircleShape)
                            .background(c.navBtnBg)
                            .border(0.85.dp, c.iconTileRim, CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Add,
                            contentDescription = s.agentAddDesc,
                            tint = c.label,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }
            },
        )

        if (items.isEmpty()) {
            HomeFullWidthBanner(spec = layoutSpec) {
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
                    AgentToolIcon(kind = AGENT_KIND_ANTIGRAVITY)
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = "Antigravity",
                            color = c.label,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = if (s.isEn) "Google Account or paste link" else "Google 账号直连或粘贴链接",
                            color = c.label2,
                            fontSize = 12.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    AgentSmallPillButton(
                        label = if (s.isEn) "Enable" else "启用",
                        primary = true,
                        onClick = onQuickAddAgyAccount,
                    )
                    LiquidNavCircleButton(
                        onClick = onOpenAdd,
                        contentDescription = s.agentAddDesc,
                        size = 32.dp,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.ContentPaste,
                            contentDescription = null,
                            tint = c.label,
                            modifier = Modifier.size(15.dp),
                        )
                    }
                }
            }
        } else {
            HomeSectionGrid(
                items = items,
                spec = layoutSpec,
                itemKey = { it.id },
            ) { item ->
                AgentToolRow(
                    item = item,
                    layoutSpec = layoutSpec,
                    onConnect = { onConnect(item) },
                    onCopyLink = { onCopyLink(item) },
                    onEdit = { onOpenEdit(item) },
                    onRemove = { onRemove(item) },
                )
            }
        }
    }
}

@Composable
private fun AgentToolRow(
    item: AgentToolItem,
    layoutSpec: HomeLayoutSpec,
    onConnect: () -> Unit,
    onCopyLink: () -> Unit,
    onEdit: () -> Unit,
    onRemove: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val haptics = LocalHapticFeedback.current
    var copiedJustNow by remember(item.id) { mutableStateOf(false) }
    var menuExpanded by remember(item.id) { mutableStateOf(false) }

    LaunchedEffect(copiedJustNow) {
        if (copiedJustNow) {
            delay(1_350L)
            copiedJustNow = false
        }
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .liquidPress(
                pressedScale = 0.988f,
                onClick = onConnect,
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
            AgentToolIcon(kind = item.kind)

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = item.name,
                    color = c.label,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = (-0.15).sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Spacer(Modifier.height(2.dp))
                // No fake live green dot: reserved strictly for actively probed computers above
                Text(
                    text = formatAgentSubtitle(item.url, s.isEn),
                    color = c.label2,
                    fontSize = 12.5.sp,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                LiquidNavCircleButton(
                    onClick = {
                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        copiedJustNow = true
                        onCopyLink()
                    },
                    contentDescription = s.agentMenuCopyLink,
                    size = 32.dp,
                ) {
                    Icon(
                        imageVector = if (copiedJustNow) Icons.Rounded.Check else Icons.Rounded.ContentCopy,
                        contentDescription = null,
                        tint = if (copiedJustNow) c.greenText else c.label,
                        modifier = Modifier.size(15.dp),
                    )
                }

                Box {
                    Box(
                        modifier = Modifier
                            .size(32.dp)
                            .clip(CircleShape)
                            .liquidPress(pressedScale = 0.88f) { menuExpanded = true },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.MoreHoriz,
                            contentDescription = s.agentMenuEdit,
                            tint = c.label2,
                            modifier = Modifier.size(18.dp),
                        )
                    }

                    DropdownMenu(
                        expanded = menuExpanded,
                        onDismissRequest = { menuExpanded = false },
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
                                .widthIn(min = 196.dp, max = 236.dp)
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
                                AgentMenuRow(
                                    label = s.agentBtnConnect,
                                    icon = Icons.Rounded.PlayArrow,
                                    onClick = {
                                        menuExpanded = false
                                        onConnect()
                                    },
                                )
                                AgentMenuRow(
                                    label = s.agentMenuCopyLink,
                                    icon = Icons.Rounded.ContentCopy,
                                    onClick = {
                                        menuExpanded = false
                                        copiedJustNow = true
                                        onCopyLink()
                                    },
                                )
                                AgentMenuRow(
                                    label = s.agentMenuEdit,
                                    icon = Icons.Rounded.Edit,
                                    onClick = {
                                        menuExpanded = false
                                        onEdit()
                                    },
                                )
                                HairlineDivider(modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp))
                                AgentMenuRow(
                                    label = s.menuRemove,
                                    icon = Icons.Rounded.DeleteOutline,
                                    destructive = true,
                                    onClick = {
                                        menuExpanded = false
                                        onRemove()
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

/**
 * Monochrome Apple Liquid Glass tile (`40.dp`, `11.dp` radius) matching [DeviceFormIcon]
 * to preserve Quiet Chrome `85:10:5` balance and exact `68.dp` hairline alignment.
 */
@Composable
internal fun AgentToolIcon(
    kind: String,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val tileShape = RoundedCornerShape(11.dp)
    val iconTint = c.label

    Box(
        modifier = modifier
            .size(40.dp)
            .clip(tileShape)
            .background(Brush.verticalGradient(listOf(c.iconTileTop, c.iconTileBottom)))
            .border(
                width = 0.6.dp,
                brush = Brush.verticalGradient(
                    0.0f to c.iconTileRim,
                    0.45f to c.iconTileRing,
                    1.0f to c.iconTileRing,
                ),
                shape = tileShape,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(modifier = Modifier.size(22.dp)) {
            val u = size.minDimension / 24f
            val stroke = Stroke(
                width = 1.65f * u,
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
            )
            val fill = iconTint.copy(alpha = 0.10f)
            if (kind == AGENT_KIND_ANTIGRAVITY) {
                // Clean geometric Antigravity Agent window + ascending delta prism glyph
                val cr = CornerRadius(2.4f * u, 2.4f * u)
                drawRoundRect(
                    color = fill,
                    topLeft = Offset(3.5f * u, 4.0f * u),
                    size = Size(17f * u, 16f * u),
                    cornerRadius = cr,
                )
                drawRoundRect(
                    color = iconTint,
                    topLeft = Offset(3.5f * u, 4.0f * u),
                    size = Size(17f * u, 16f * u),
                    cornerRadius = cr,
                    style = stroke,
                )
                val apex = Path().apply {
                    moveTo(12f * u, 7.6f * u)
                    lineTo(16.4f * u, 16.0f * u)
                    moveTo(12f * u, 7.6f * u)
                    lineTo(7.6f * u, 16.0f * u)
                    moveTo(9.1f * u, 13.5f * u)
                    lineTo(14.9f * u, 13.5f * u)
                }
                drawPath(path = apex, color = iconTint, style = stroke)
            } else {
                // Terminal prompt window `>_` for custom web agent tools
                val cr = CornerRadius(2.2f * u, 2.2f * u)
                drawRoundRect(
                    color = fill,
                    topLeft = Offset(3.5f * u, 4.5f * u),
                    size = Size(17f * u, 15f * u),
                    cornerRadius = cr,
                )
                drawRoundRect(
                    color = iconTint,
                    topLeft = Offset(3.5f * u, 4.5f * u),
                    size = Size(17f * u, 15f * u),
                    cornerRadius = cr,
                    style = stroke,
                )
                val prompt = Path().apply {
                    moveTo(7.5f * u, 9.5f * u)
                    lineTo(10.5f * u, 12f * u)
                    lineTo(7.5f * u, 14.5f * u)
                    moveTo(12.5f * u, 14.5f * u)
                    lineTo(16.2f * u, 14.5f * u)
                }
                drawPath(path = prompt, color = iconTint, style = stroke)
            }
        }
    }
}

@Composable
private fun AgentMenuRow(
    label: String,
    icon: ImageVector,
    destructive: Boolean = false,
    onClick: () -> Unit,
) {
    val c = RcThemeColors.current
    val fg = if (destructive) c.redText else c.label
    val tint = if (destructive) c.redText else c.label2
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 42.dp)
            .clip(RoundedCornerShape(12.dp))
            .liquidPress(pressedScale = 0.97f, onClick = onClick)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(18.dp),
        )
        Text(
            text = label,
            color = fg,
            fontSize = 14.5.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun AgentSmallPillButton(
    label: String,
    primary: Boolean,
    onClick: () -> Unit,
) {
    val c = RcThemeColors.current
    val shape = RoundedCornerShape(999.dp)
    Box(
        modifier = Modifier
            .heightIn(min = 32.dp)
            .clip(shape)
            .then(
                if (primary) {
                    Modifier.background(Brush.verticalGradient(listOf(c.primaryTop, c.primaryBottom)))
                } else {
                    Modifier.background(c.bgField)
                },
            )
            .liquidPress(pressedScale = 0.93f, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            color = if (primary) c.onPrimary else c.label,
            fontSize = 12.5.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
        )
    }
}

@Composable
internal fun BoxScope.AgentToolEditorOverlay(
    editorState: AgentEditorState?,
    existingItems: List<AgentToolItem>,
    backdrop: GlassBackdrop,
    onSave: (rawUrl: String, customName: String, editingId: String?) -> Boolean,
    onDismiss: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val clipboard = LocalClipboardManager.current
    val focusManager = LocalFocusManager.current
    val visible = editorState != null

    var urlText by remember(editorState) {
        mutableStateOf(editorState?.editing?.url.orEmpty())
    }
    var nameText by remember(editorState) {
        mutableStateOf(editorState?.editing?.name.orEmpty())
    }
    var errorText by remember(editorState) {
        mutableStateOf<String?>(null)
    }

    // Auto-prefill from clipboard when opening Add sheet if clipboard already holds an Agent link
    LaunchedEffect(editorState) {
        if (editorState != null && editorState.editing == null && urlText.isBlank()) {
            val clip = clipboard.getText()?.text?.trim().orEmpty()
            val extracted = extractAgentUrl(clip)
            if (extracted != null && existingItems.none { it.url.equals(extracted, ignoreCase = true) }) {
                urlText = extracted
                nameText = inferAgentName(extracted, clip)
            }
        }
    }

    var lastEditorState by remember { mutableStateOf<AgentEditorState?>(null) }
    if (editorState != null) {
        lastEditorState = editorState
    }

    val closeOverlay = {
        focusManager.clearFocus()
        onDismiss()
    }

    AdaptiveModalOverlay(
        visible = visible,
        onDismiss = closeOverlay,
        scrimAlpha = if (c.isDark) 0.56f else 0.25f,
    ) { _, maxWidth, showGrabber ->
        val editing = lastEditorState?.editing
        var urlFocused by remember { mutableStateOf(false) }
        var nameFocused by remember { mutableStateOf(false) }

        fun submitSave() {
            var candidateUrl = urlText.trim()
            var candidateName = nameText.trim()
            if (candidateUrl.isEmpty()) {
                val clip = clipboard.getText()?.text?.trim().orEmpty()
                val extracted = extractAgentUrl(clip)
                if (extracted != null) {
                    candidateUrl = extracted
                    urlText = extracted
                    if (candidateName.isEmpty()) {
                        candidateName = inferAgentName(extracted, clip)
                        nameText = candidateName
                    }
                }
            }
            if (onSave(candidateUrl, candidateName, editing?.id)) {
                errorText = null
                focusManager.clearFocus()
                onDismiss()
            } else {
                errorText = s.agentInvalidUrl
            }
        }

        LiquidGlassSheetContent(
            title = if (editing == null) s.agentSheetAddTitle else s.agentSheetEditTitle,
            onDismiss = closeOverlay,
            backdrop = backdrop,
            showGrabber = showGrabber,
            maxWidth = maxWidth,
        ) {
            val hasAgyDashboard = existingItems.any { it.url.equals(AGY_DASHBOARD_URL, ignoreCase = true) }
            if (editing == null && !hasAgyDashboard && !urlText.equals(AGY_DASHBOARD_URL, ignoreCase = true)) {
                Row(
                    modifier = Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(c.bgField)
                        .border(0.75.dp, c.rimMid, RoundedCornerShape(12.dp))
                        .liquidPress(pressedScale = 0.97f) {
                            urlText = AGY_DASHBOARD_URL
                            if (nameText.isBlank()) nameText = "Antigravity"
                            errorText = null
                        }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Add,
                        contentDescription = null,
                        tint = c.accent,
                        modifier = Modifier.size(15.dp),
                    )
                    Text(
                        text = s.agentPresetAgyAccount,
                        color = c.label,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                    )
                }
            }

            val fieldShape = RoundedCornerShape(14.dp)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp)
                    .clip(fieldShape)
                    .background(c.bgField)
                    .then(
                        if (urlFocused) Modifier.border(1.5.dp, c.accent, fieldShape) else Modifier,
                    )
                    .padding(horizontal = 14.dp)
                    .clipToBounds(),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (urlText.isEmpty()) {
                    Text(
                        text = s.agentUrlPlaceholder,
                        color = c.label3,
                        fontSize = 13.5.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                BasicTextField(
                    value = urlText,
                    onValueChange = {
                        urlText = it.replace("\n", " ")
                        if (errorText != null) errorText = null
                    },
                    singleLine = true,
                    textStyle = TextStyle(
                        color = c.label,
                        fontSize = 13.5.sp,
                        fontFamily = FontFamily.Monospace,
                    ),
                    cursorBrush = SolidColor(c.accent),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clipToBounds()
                        .onFocusChanged { urlFocused = it.isFocused },
                )
            }

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp)
                    .clip(fieldShape)
                    .background(c.bgField)
                    .then(
                        if (nameFocused) Modifier.border(1.5.dp, c.accent, fieldShape) else Modifier,
                    )
                    .padding(horizontal = 14.dp)
                    .clipToBounds(),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (nameText.isEmpty()) {
                    Text(
                        text = s.agentNamePlaceholder,
                        color = c.label3,
                        fontSize = 14.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                BasicTextField(
                    value = nameText,
                    onValueChange = { nameText = it.replace("\n", "").take(48) },
                    singleLine = true,
                    textStyle = TextStyle(
                        color = c.label,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                    cursorBrush = SolidColor(c.accent),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { submitSave() }),
                    modifier = Modifier
                        .fillMaxWidth()
                        .onFocusChanged { nameFocused = it.isFocused },
                )
            }

            errorText?.let { msg ->
                Text(
                    text = msg,
                    color = c.redText,
                    fontSize = 12.5.sp,
                    modifier = Modifier.padding(horizontal = 4.dp),
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(46.dp)
                        .clip(RoundedCornerShape(15.dp))
                        .background(c.bgField)
                        .liquidPress(pressedScale = 0.96f) {
                            val clip = clipboard.getText()?.text?.trim().orEmpty()
                            if (clip.isNotEmpty()) {
                                val extracted = extractAgentUrl(clip)
                                urlText = extracted ?: clip
                                if (extracted != null && nameText.isBlank()) {
                                    nameText = inferAgentName(extracted, clip)
                                }
                                errorText = null
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = s.pasteFromClipboard,
                        color = c.label,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                }

                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(46.dp)
                        .clip(RoundedCornerShape(15.dp))
                        .background(Brush.verticalGradient(listOf(c.primaryTop, c.primaryBottom)))
                        .liquidPress(pressedScale = 0.96f) { submitSave() },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = s.agentBtnSave,
                        color = c.onPrimary,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            }
        }
    }
}

internal fun copyAgentLinkToClipboard(
    clipboard: androidx.compose.ui.platform.ClipboardManager,
    url: String,
) {
    clipboard.setText(AnnotatedString(url))
}
