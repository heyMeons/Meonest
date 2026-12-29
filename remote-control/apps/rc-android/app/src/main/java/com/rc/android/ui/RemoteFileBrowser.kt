package com.rc.android.ui

import android.text.format.Formatter
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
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
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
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
import androidx.compose.foundation.layout.imePadding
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.InsertDriveFile
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.Android
import androidx.compose.material.icons.rounded.AudioFile
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.DesktopMac
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.FolderZip
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.InstallMobile
import androidx.compose.material.icons.rounded.Movie
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.UploadFile
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.model.DeviceItem
import com.rc.android.state.RcViewModel
import com.rc.android.state.RemoteBrowserState
import com.rc.android.state.RemoteDirEntry
import com.rc.android.state.RemoteDirRoot
import com.rc.android.state.SavedFile
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
internal fun BoxScope.RemoteFileBrowserOverlay(
    vm: RcViewModel,
    devices: List<DeviceItem>,
    darkOverlay: Boolean,
) {
    val browser by vm.remoteBrowser.collectAsState()
    val pulling by RcViewModel.activeRemotePulls.collectAsState()
    val pulled by RcViewModel.pulledRemoteFiles.collectAsState()

    var lastState by remember { mutableStateOf<RemoteBrowserState?>(null) }
    if (browser != null) {
        lastState = browser
    }
    val open = browser != null
    val posture = LocalMobileFormPosture.current
    val presentation = resolveModalPresentation(posture, darkOverlay)
    val cfg = LocalConfiguration.current
    val screenW = posture.windowWidthDp.takeIf { it > 0f }?.dp ?: cfg.screenWidthDp.dp
    val screenH = posture.windowHeightDp.takeIf { it > 0f }?.dp ?: cfg.screenHeightDp.dp

    val isPadCentered = presentation == ModalPresentation.PadCenteredDialog
    val usePadTwoPane = isPadCentered && screenW >= 640.dp
    val useUnfoldedFolderGrid = presentation == ModalPresentation.LargeBottomSheet

    var uploadPeer by remember { mutableStateOf<String?>(null) }
    val uploadPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        val target = uploadPeer
        uploadPeer = null
        if (target != null && uris.isNotEmpty()) {
            vm.sendFiles(target, uris)
        }
    }

    BackHandler(enabled = open) {
        val cur = browser
        if (cur?.parent != null && !cur.loading) {
            vm.loadRemoteDir(cur.peer, cur.parent)
        } else {
            vm.closeRemoteFiles()
        }
    }

    val palette = if (darkOverlay) DarkRcPalette else RcThemeColors.current

    // Scrim click is attached directly on the full-screen box BEFORE any safeDrawing insets so cutout edges dismiss cleanly.
    AnimatedVisibility(
        visible = open,
        enter = fadeIn(tween(180)),
        exit = fadeOut(tween(140)),
        modifier = Modifier.fillMaxSize(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(if (darkOverlay) Color(0x88000000) else palette.sheetBackdrop)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = vm::closeRemoteFiles,
                ),
        )
    }

    if (isPadCentered) {
        val padMaxWidth = if (usePadTwoPane) 760.dp else HomeLayoutDefaults.PadDialogMaxWidth
        val padMaxHeight = (screenH - 56.dp).coerceIn(260.dp, 620.dp)
        AnimatedVisibility(
            visible = open,
            enter = fadeIn(tween(180)) + scaleIn(
                initialScale = 0.95f,
                animationSpec = spring(
                    dampingRatio = Spring.DampingRatioNoBouncy,
                    stiffness = Spring.StiffnessMediumLow,
                ),
            ),
            exit = fadeOut(tween(140)) + scaleOut(targetScale = 0.96f, animationSpec = tween(140)),
            modifier = Modifier
                .align(Alignment.Center)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
                .padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
            val current = lastState ?: return@AnimatedVisibility
            RemoteFileBrowserCard(
                state = current,
                devices = devices,
                darkOverlay = darkOverlay,
                pulling = pulling,
                pulled = pulled,
                maxCardHeight = padMaxHeight,
                showGrabber = false,
                usePadTwoPane = usePadTwoPane,
                useFolderGrid = false,
                compactHeight = posture.isCompactPhoneLandscape,
                onNavigateDir = { path -> vm.loadRemoteDir(current.peer, path) },
                onToggleHidden = { vm.loadRemoteDir(current.peer, current.path, !current.showHidden) },
                onRefresh = { vm.loadRemoteDir(current.peer, current.path, current.showHidden) },
                onUploadToHost = {
                    uploadPeer = current.peer
                    uploadPicker.launch(arrayOf("*/*"))
                },
                onPullEntry = { entry -> vm.pullRemoteFile(current.peer, entry) },
                onOpenSaved = { ctx, saved -> vm.openSavedFile(ctx, saved) },
                onDismiss = vm::closeRemoteFiles,
                modifier = Modifier.widthIn(max = padMaxWidth),
            )
        }
    } else {
        val sheetMaxWidth = if (useUnfoldedFolderGrid) 600.dp else HomeLayoutDefaults.SheetMaxWidth
        val sheetMaxHeight = if (useUnfoldedFolderGrid) {
            (screenH * 0.84f).coerceAtLeast(460.dp)
        } else {
            (screenH * 0.78f).coerceAtLeast(360.dp)
        }
        AnimatedVisibility(
            visible = open,
            enter = slideInVertically(
                initialOffsetY = { it / 2 },
                animationSpec = spring(
                    dampingRatio = Spring.DampingRatioNoBouncy,
                    stiffness = Spring.StiffnessMediumLow,
                ),
            ) + fadeIn(tween(180)),
            exit = slideOutVertically(
                targetOffsetY = { it / 2 },
                animationSpec = tween(160),
            ) + fadeOut(tween(140)),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
                .padding(horizontal = 10.dp, vertical = 10.dp),
        ) {
            val current = lastState ?: return@AnimatedVisibility
            RemoteFileBrowserCard(
                state = current,
                devices = devices,
                darkOverlay = false,
                pulling = pulling,
                pulled = pulled,
                maxCardHeight = sheetMaxHeight,
                showGrabber = true,
                usePadTwoPane = false,
                useFolderGrid = useUnfoldedFolderGrid,
                compactHeight = posture.isCompactPhoneLandscape,
                onNavigateDir = { path -> vm.loadRemoteDir(current.peer, path) },
                onToggleHidden = { vm.loadRemoteDir(current.peer, current.path, !current.showHidden) },
                onRefresh = { vm.loadRemoteDir(current.peer, current.path, current.showHidden) },
                onUploadToHost = {
                    uploadPeer = current.peer
                    uploadPicker.launch(arrayOf("*/*"))
                },
                onPullEntry = { entry -> vm.pullRemoteFile(current.peer, entry) },
                onOpenSaved = { ctx, saved -> vm.openSavedFile(ctx, saved) },
                onDismiss = vm::closeRemoteFiles,
                modifier = Modifier.widthIn(max = sheetMaxWidth),
            )
        }
    }
}

@Composable
private fun RemoteFileBrowserCard(
    state: RemoteBrowserState,
    devices: List<DeviceItem>,
    darkOverlay: Boolean,
    pulling: Set<String>,
    pulled: Map<String, SavedFile>,
    maxCardHeight: Dp,
    showGrabber: Boolean,
    usePadTwoPane: Boolean,
    useFolderGrid: Boolean,
    compactHeight: Boolean,
    onNavigateDir: (String) -> Unit,
    onToggleHidden: () -> Unit,
    onRefresh: () -> Unit,
    onUploadToHost: () -> Unit,
    onPullEntry: (RemoteDirEntry) -> Unit,
    onOpenSaved: (android.content.Context, SavedFile) -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val palette = if (darkOverlay) DarkRcPalette else RcThemeColors.current
    val s = RcL10n.current
    val isEn = s.isEn
    val ctx = LocalContext.current
    val hostName = devices.firstOrNull { it.id == state.peer }?.name
        ?: if (isEn) "Computer" else "远程电脑"

    // Reset filter whenever peer OR directory path changes (covers Up arrow, BackHandler, root pills, and folder taps).
    var query by remember(state.peer, state.path) { mutableStateOf("") }

    val filteredEntries = remember(state.entries, query) {
        val q = query.trim()
        if (q.isEmpty()) state.entries
        else state.entries.filter { it.name.contains(q, ignoreCase = true) }
    }

    val activeRootKey = remember(state.path, state.roots) {
        state.roots
            .filter {
                state.path == it.path ||
                    state.path.startsWith(it.path.trimEnd('/', '\\') + "/") ||
                    state.path.startsWith(it.path.trimEnd('/', '\\') + "\\")
            }
            .maxByOrNull { it.path.length }
            ?.path
    }

    val shape = RoundedCornerShape(26.dp)
    val rim = Brush.linearGradient(
        0.0f to palette.rimHi,
        0.35f to palette.rimMid,
        0.65f to Color.Transparent,
        1.0f to palette.rimLo,
    )
    val shadowColor = if (palette.isDark) Color(0xA6000000) else Color(0x3D19243E)
    val cardBg = if (palette.isDark) Color(0xF5191B22) else Color(0xFCFFFFFF)
    val bodySurfaceBg = if (palette.isDark) Color(0x3D101218) else palette.bg.copy(alpha = 0.72f)
    val sidebarSurfaceBg = if (palette.isDark) Color(0x360C0E14) else palette.bg.copy(alpha = 0.65f)
    val showTwoPane = usePadTwoPane && (state.roots.isNotEmpty() || state.loading)

    CompositionLocalProvider(LocalRcColors provides palette) {
        Box(
            modifier = modifier
                .fillMaxWidth()
                .then(
                    if (showTwoPane) {
                        Modifier.height(maxCardHeight)
                    } else {
                        Modifier.heightIn(max = maxCardHeight)
                    },
                )
                .shadow(elevation = 24.dp, shape = shape, ambientColor = shadowColor, spotColor = shadowColor)
                .clip(shape)
                .background(cardBg)
                .border(width = 1.dp, brush = rim, shape = shape)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                ) {},
        ) {
            if (showTwoPane) {
                Row(
                    modifier = Modifier.fillMaxSize(),
                ) {
                    // Left 168.dp Root Locations Sidebar
                    Column(
                        modifier = Modifier
                            .width(168.dp)
                            .fillMaxHeight()
                            .background(sidebarSurfaceBg)
                            .padding(horizontal = 10.dp, vertical = 14.dp),
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 8.dp, vertical = 2.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            Text(
                                text = hostName,
                                color = palette.label,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = (-0.2).sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = if (isEn) "Locations" else "快捷位置",
                                color = palette.label3,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                            )
                        }

                        Spacer(Modifier.height(10.dp))

                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                                .verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(3.dp),
                        ) {
                            for (root in state.roots) {
                                val selected = root.path == activeRootKey
                                RemoteSidebarRootRow(
                                    root = root,
                                    selected = selected,
                                    isEn = isEn,
                                    palette = palette,
                                    onClick = {
                                        query = ""
                                        onNavigateDir(root.path)
                                    },
                                )
                            }
                        }
                    }

                    // Hairline vertical separator between sidebar and main workspace
                    Box(
                        modifier = Modifier
                            .width(0.6.dp)
                            .fillMaxHeight()
                            .background(palette.separator),
                    )

                    // Right Main Workspace: Back + Breadcrumb + Icon Action Cluster + Search + High-Density List
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .padding(horizontal = 14.dp, vertical = 13.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        RemoteBrowserHeaderRow(
                            title = currentFolderTitle(state, hostName, isEn),
                            compactPath = state.path.takeIf { it.isNotEmpty() }?.let { compactHostPath(it, state.roots) },
                            canGoUp = state.parent != null,
                            showHidden = state.showHidden,
                            palette = palette,
                            isEn = isEn,
                            onGoUp = {
                                state.parent?.let { parentPath ->
                                    query = ""
                                    onNavigateDir(parentPath)
                                }
                            },
                            onUploadToHost = onUploadToHost,
                            onToggleHidden = onToggleHidden,
                            onRefresh = onRefresh,
                            onDismiss = onDismiss,
                        )

                        RemoteBrowserSearchBar(
                            query = query,
                            onQueryChange = { query = it },
                            palette = palette,
                            isEn = isEn,
                        )

                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                                .clip(RoundedCornerShape(12.dp))
                                .background(bodySurfaceBg),
                        ) {
                            RemoteBrowserContentBody(
                                state = state,
                                filteredEntries = filteredEntries,
                                query = query,
                                onClearQuery = { query = "" },
                                pulling = pulling,
                                pulled = pulled,
                                palette = palette,
                                isEn = isEn,
                                useFolderGrid = false,
                                onNavigateDir = { path ->
                                    query = ""
                                    onNavigateDir(path)
                                },
                                onRefresh = onRefresh,
                                onPullEntry = onPullEntry,
                                onOpenSaved = { saved -> onOpenSaved(ctx, saved) },
                                fillViewport = true,
                            )
                        }
                    }
                }
            } else {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(
                            start = 14.dp,
                            end = 14.dp,
                            top = if (showGrabber) 10.dp else 13.dp,
                            bottom = 13.dp,
                        ),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    if (showGrabber) {
                        Box(
                            modifier = Modifier
                                .align(Alignment.CenterHorizontally)
                                .width(36.dp)
                                .height(4.5.dp)
                                .clip(RoundedCornerShape(3.dp))
                                .background(palette.label3.copy(alpha = 0.55f)),
                        )
                    }

                    RemoteBrowserHeaderRow(
                        title = hostName,
                        compactPath = state.path.takeIf { it.isNotEmpty() }?.let { compactHostPath(it, state.roots) },
                        canGoUp = state.parent != null,
                        showHidden = state.showHidden,
                        palette = palette,
                        isEn = isEn,
                        onGoUp = {
                            state.parent?.let { parentPath ->
                                query = ""
                                onNavigateDir(parentPath)
                            }
                        },
                        onUploadToHost = onUploadToHost,
                        onToggleHidden = onToggleHidden,
                        onRefresh = onRefresh,
                        onDismiss = onDismiss,
                    )

                    // Quick-Jump Root Pills (下载 · 桌面 · 文稿 · 图片 · 主目录 · 磁盘)
                    if (state.roots.isNotEmpty()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            for (root in state.roots) {
                                val selected = root.path == activeRootKey
                                val pillShape = RoundedCornerShape(999.dp)
                                val lightSelected = !palette.isDark && selected
                                if (lightSelected) {
                                    Box(
                                        modifier = Modifier
                                            .heightIn(min = 32.dp)
                                            .clip(pillShape)
                                            .background(palette.accent)
                                            .liquidPress(pressedScale = 0.94f) {
                                                query = ""
                                                onNavigateDir(root.path)
                                            }
                                            .padding(horizontal = 12.dp, vertical = 6.dp),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Text(
                                            text = localizedRootLabel(root, isEn),
                                            color = palette.onPrimary,
                                            fontSize = 12.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            style = TextStyle(platformStyle = PlatformTextStyle(includeFontPadding = false)),
                                        )
                                    }
                                } else {
                                    FloatingGlass(
                                        cornerRadius = 999.dp,
                                        darkOverlay = palette.isDark,
                                        highlighted = selected,
                                        elevation = if (selected) 4.dp else 1.dp,
                                        modifier = Modifier
                                            .heightIn(min = 32.dp)
                                            .liquidPress(pressedScale = 0.94f) {
                                                query = ""
                                                onNavigateDir(root.path)
                                            },
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .clip(pillShape)
                                                .padding(horizontal = 12.dp, vertical = 6.dp),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Text(
                                                text = localizedRootLabel(root, isEn),
                                                color = if (selected) palette.label else palette.label2,
                                                fontSize = 12.5.sp,
                                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                                style = TextStyle(platformStyle = PlatformTextStyle(includeFontPadding = false)),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    RemoteBrowserSearchBar(
                        query = query,
                        onQueryChange = { query = it },
                        palette = palette,
                        isEn = isEn,
                    )

                    // Directory Content Body (concentric radius 26.dp - 14.dp = 12.dp, frameless tonal surface)
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f, fill = false)
                            .heightIn(min = if (compactHeight) 120.dp else 180.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(bodySurfaceBg),
                    ) {
                        RemoteBrowserContentBody(
                            state = state,
                            filteredEntries = filteredEntries,
                            query = query,
                            onClearQuery = { query = "" },
                            pulling = pulling,
                            pulled = pulled,
                            palette = palette,
                            isEn = isEn,
                            useFolderGrid = useFolderGrid,
                            onNavigateDir = { path ->
                                query = ""
                                onNavigateDir(path)
                            },
                            onRefresh = onRefresh,
                            onPullEntry = onPullEntry,
                            onOpenSaved = { saved -> onOpenSaved(ctx, saved) },
                            fillViewport = false,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun RemoteBrowserHeaderRow(
    title: String,
    compactPath: String?,
    canGoUp: Boolean,
    showHidden: Boolean,
    palette: RcColorPalette,
    isEn: Boolean,
    onGoUp: () -> Unit,
    onUploadToHost: () -> Unit,
    onToggleHidden: () -> Unit,
    onRefresh: () -> Unit,
    onDismiss: () -> Unit,
) {
    val s = RcL10n.current
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (canGoUp) {
            GlassCircleIconAction(
                icon = Icons.AutoMirrored.Rounded.ArrowBack,
                contentDescription = if (isEn) "Up" else "上一级",
                darkOverlay = palette.isDark,
                onClick = onGoUp,
            )
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(1.dp),
        ) {
            Text(
                text = title,
                color = palette.label,
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.2).sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!compactPath.isNullOrEmpty()) {
                Text(
                    text = compactPath,
                    color = palette.label2,
                    fontSize = 11.5.sp,
                    fontFamily = FontFamily.Monospace,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        GlassCircleIconAction(
            icon = Icons.Rounded.UploadFile,
            contentDescription = if (isEn) "Send file to computer" else "发送手机文件到电脑",
            darkOverlay = palette.isDark,
            onClick = onUploadToHost,
        )
        GlassCircleIconAction(
            icon = if (showHidden) Icons.Rounded.Visibility else Icons.Rounded.VisibilityOff,
            contentDescription = if (isEn) "Toggle hidden files" else "显示隐藏文件",
            darkOverlay = palette.isDark,
            highlighted = showHidden,
            onClick = onToggleHidden,
        )
        GlassCircleIconAction(
            icon = Icons.Rounded.Refresh,
            contentDescription = s.fileRefresh,
            darkOverlay = palette.isDark,
            onClick = onRefresh,
        )
        GlassCircleIconAction(
            icon = Icons.Rounded.Close,
            contentDescription = s.close,
            darkOverlay = palette.isDark,
            onClick = onDismiss,
        )
    }
}

@Composable
private fun RemoteBrowserSearchBar(
    query: String,
    onQueryChange: (String) -> Unit,
    palette: RcColorPalette,
    isEn: Boolean,
) {
    val s = RcL10n.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(palette.bgField)
            .border(0.7.dp, palette.separator, RoundedCornerShape(12.dp))
            .padding(start = 10.dp, end = if (query.isNotEmpty()) 0.dp else 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        Icon(
            imageVector = Icons.Rounded.Search,
            contentDescription = null,
            tint = palette.label3,
            modifier = Modifier.size(16.dp),
        )
        Box(
            modifier = Modifier.weight(1f),
            contentAlignment = Alignment.CenterStart,
        ) {
            if (query.isEmpty()) {
                Text(
                    text = if (isEn) "Filter…" else "筛选文件名…",
                    color = palette.label3,
                    fontSize = 13.sp,
                    maxLines = 1,
                )
            }
            BasicTextField(
                value = query,
                onValueChange = onQueryChange,
                singleLine = true,
                textStyle = TextStyle(
                    color = palette.label,
                    fontSize = 13.sp,
                ),
                cursorBrush = SolidColor(palette.label),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        if (query.isNotEmpty()) {
            Box(
                modifier = Modifier
                    .size(44.dp)
                    .clip(CircleShape)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) { onQueryChange("") },
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(20.dp)
                        .clip(CircleShape)
                        .background(palette.separator),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Close,
                        contentDescription = s.fileBrowserClearFilter,
                        tint = palette.label2,
                        modifier = Modifier.size(13.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun RemoteSidebarRootRow(
    root: RemoteDirRoot,
    selected: Boolean,
    isEn: Boolean,
    palette: RcColorPalette,
    onClick: () -> Unit,
) {
    val itemShape = RoundedCornerShape(10.dp)
    val bgColor = if (selected) palette.accent else Color.Transparent
    val contentColor = if (selected) palette.onPrimary else palette.label2

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 38.dp)
            .clip(itemShape)
            .background(bgColor)
            .liquidPress(pressedScale = 0.96f, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        Icon(
            imageVector = rootIcon(root),
            contentDescription = null,
            tint = contentColor,
            modifier = Modifier.size(17.dp),
        )
        Text(
            text = localizedRootLabel(root, isEn),
            color = contentColor,
            fontSize = 13.5.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun RemoteBrowserContentBody(
    state: RemoteBrowserState,
    filteredEntries: List<RemoteDirEntry>,
    query: String,
    onClearQuery: () -> Unit,
    pulling: Set<String>,
    pulled: Map<String, SavedFile>,
    palette: RcColorPalette,
    isEn: Boolean,
    useFolderGrid: Boolean,
    onNavigateDir: (String) -> Unit,
    onRefresh: () -> Unit,
    onPullEntry: (RemoteDirEntry) -> Unit,
    onOpenSaved: (SavedFile) -> Unit,
    fillViewport: Boolean,
) {
    val s = RcL10n.current
    when {
        state.loading && state.entries.isEmpty() -> {
            Box(
                modifier = if (fillViewport) {
                    Modifier.fillMaxSize()
                } else {
                    Modifier
                        .fillMaxWidth()
                        .height(220.dp)
                },
                contentAlignment = Alignment.Center,
            ) {
                CircularProgressIndicator(
                    color = palette.label2,
                    strokeWidth = 2.2.dp,
                    modifier = Modifier.size(24.dp),
                )
            }
        }

        state.error != null -> {
            Column(
                modifier = (if (fillViewport) Modifier.fillMaxSize() else Modifier.fillMaxWidth())
                    .padding(horizontal = 20.dp, vertical = 36.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically),
            ) {
                Text(
                    text = state.error,
                    color = palette.redText,
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.Medium,
                    textAlign = TextAlign.Center,
                )
                GlassCircleIconAction(
                    icon = Icons.Rounded.Refresh,
                    contentDescription = s.retry,
                    darkOverlay = palette.isDark,
                    onClick = onRefresh,
                )
            }
        }

        filteredEntries.isEmpty() -> {
            val trimmedQuery = query.trim()
            Column(
                modifier = (if (fillViewport) Modifier.fillMaxSize() else Modifier.fillMaxWidth().heightIn(min = 180.dp))
                    .padding(horizontal = 20.dp, vertical = 28.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Text(
                    text = if (trimmedQuery.isNotEmpty()) {
                        s.fileBrowserNoMatch(trimmedQuery)
                    } else {
                        if (isEn) "Empty folder" else "空文件夹"
                    },
                    color = palette.label2,
                    fontSize = 13.5.sp,
                    textAlign = TextAlign.Center,
                )
                if (trimmedQuery.isNotEmpty()) {
                    Spacer(Modifier.height(12.dp))
                    LiquidRowPillButton(
                        text = s.fileBrowserClearFilter,
                        onClick = onClearQuery,
                        darkOverlay = palette.isDark,
                    )
                }
            }
        }

        else -> {
            val folders = remember(filteredEntries, useFolderGrid) {
                if (useFolderGrid) filteredEntries.filter { it.isDir } else emptyList()
            }
            val files = remember(filteredEntries, useFolderGrid) {
                if (useFolderGrid) filteredEntries.filter { !it.isDir } else filteredEntries
            }
            val folderRows = remember(folders) { folders.chunked(2) }

            LazyColumn(
                modifier = (if (fillViewport) Modifier.fillMaxSize() else Modifier.fillMaxWidth())
                    .alpha(if (state.loading) 0.6f else 1f),
                contentPadding = PaddingValues(vertical = if (useFolderGrid && folders.isNotEmpty()) 6.dp else 4.dp),
            ) {
                if (useFolderGrid && folderRows.isNotEmpty()) {
                    itemsIndexed(
                        items = folderRows,
                        key = { _, row -> "dirrow:${row.first().path}" },
                    ) { _, rowItems ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(IntrinsicSize.Min)
                                .padding(horizontal = 8.dp, vertical = 3.dp),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            rowItems.forEach { folder ->
                                RemoteDirFolderGridTile(
                                    entry = folder,
                                    isEn = isEn,
                                    onClick = { onNavigateDir(folder.path) },
                                    modifier = Modifier
                                        .weight(1f)
                                        .fillMaxHeight(),
                                )
                            }
                            if (rowItems.size == 1) {
                                Spacer(modifier = Modifier.weight(1f))
                            }
                        }
                    }

                    if (files.isNotEmpty()) {
                        item(key = "dirs_files_divider") {
                            HairlineDivider(
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                            )
                        }
                    }
                }

                itemsIndexed(
                    items = files,
                    key = { _, item -> item.path },
                ) { index, entry ->
                    val pullKey = "${state.peer}|${entry.path}"
                    val isPulling = pullKey in pulling
                    val savedFile = pulled[pullKey]
                    RemoteDirEntryRow(
                        entry = entry,
                        isPulling = isPulling,
                        savedFile = savedFile,
                        darkOverlay = palette.isDark,
                        isEn = isEn,
                        onTapRow = {
                            if (entry.isDir) {
                                onNavigateDir(entry.path)
                            } else if (savedFile != null) {
                                onOpenSaved(savedFile)
                            } else if (!isPulling) {
                                onPullEntry(entry)
                            }
                        },
                        onPrimaryAction = {
                            when {
                                entry.isDir -> onNavigateDir(entry.path)
                                savedFile != null -> onOpenSaved(savedFile)
                                !isPulling -> onPullEntry(entry)
                            }
                        },
                    )
                    if (index < files.lastIndex) {
                        HairlineDivider(modifier = Modifier.padding(start = 56.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun RemoteDirFolderGridTile(
    entry: RemoteDirEntry,
    isEn: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val tileShape = RoundedCornerShape(10.dp)
    val tileBg = if (c.isDark) Color(0x16FFFFFF) else c.bgCard

    Row(
        modifier = modifier
            .heightIn(min = 48.dp)
            .clip(tileShape)
            .background(tileBg)
            .border(0.6.dp, c.separator, tileShape)
            .liquidPress(pressedScale = 0.975f, onClick = onClick)
            .padding(horizontal = 9.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(
            modifier = Modifier
                .size(30.dp)
                .clip(RoundedCornerShape(8.dp))
                .background(c.bgField)
                .border(0.5.dp, c.separator, RoundedCornerShape(8.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.Rounded.Folder,
                contentDescription = null,
                tint = if (c.isDark) Color(0xFF7CC4FF) else Color(0xFF007AFF),
                modifier = Modifier.size(17.dp),
            )
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(1.dp),
        ) {
            Text(
                text = entry.name,
                color = c.label,
                fontSize = 13.5.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (entry.modifiedMs > 0L) {
                Text(
                    text = formatShortModified(entry.modifiedMs, isEn),
                    color = c.label2,
                    fontSize = 11.sp,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        Icon(
            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
            contentDescription = null,
            tint = c.label3,
            modifier = Modifier.size(16.dp),
        )
    }
}

@Composable
private fun RemoteDirEntryRow(
    entry: RemoteDirEntry,
    isPulling: Boolean,
    savedFile: SavedFile?,
    darkOverlay: Boolean,
    isEn: Boolean,
    onTapRow: () -> Unit,
    onPrimaryAction: () -> Unit,
) {
    val c = RcThemeColors.current
    val ctx = LocalContext.current
    val isApk = !entry.isDir && entry.name.endsWith(".apk", ignoreCase = true)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .liquidPress(pressedScale = 0.99f, onClick = onTapRow)
            .padding(start = 12.dp, end = 10.dp, top = 9.dp, bottom = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp),
    ) {
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(c.bgField)
                .border(0.6.dp, c.separator, RoundedCornerShape(10.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = entryIcon(entry),
                contentDescription = null,
                tint = when {
                    entry.isDir -> if (c.isDark) Color(0xFF7CC4FF) else Color(0xFF007AFF)
                    isApk -> c.green
                    else -> c.label2
                },
                modifier = Modifier.size(19.dp),
            )
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = entry.name,
                color = c.label,
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            val metaText = buildString {
                if (!entry.isDir) {
                    append(Formatter.formatFileSize(ctx, entry.len))
                }
                if (entry.modifiedMs > 0L) {
                    if (isNotEmpty()) append(" · ")
                    append(formatShortModified(entry.modifiedMs, isEn))
                }
            }
            if (metaText.isNotEmpty()) {
                Text(
                    text = metaText,
                    color = c.label2,
                    fontSize = 11.5.sp,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        when {
            entry.isDir -> {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                    contentDescription = null,
                    tint = c.label3,
                    modifier = Modifier.size(19.dp),
                )
            }

            isPulling -> {
                Box(
                    modifier = Modifier.size(34.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(
                        color = c.label,
                        strokeWidth = 2.dp,
                        modifier = Modifier.size(18.dp),
                    )
                }
            }

            savedFile != null -> {
                GlassCircleIconAction(
                    icon = if (isApk) Icons.Rounded.InstallMobile else Icons.AutoMirrored.Rounded.OpenInNew,
                    contentDescription = if (isApk) {
                        if (isEn) "Install" else "安装"
                    } else {
                        if (isEn) "Open" else "打开"
                    },
                    darkOverlay = darkOverlay,
                    highlighted = true,
                    tint = c.green,
                    onClick = onPrimaryAction,
                )
            }

            else -> {
                GlassCircleIconAction(
                    icon = Icons.Rounded.Download,
                    contentDescription = if (isEn) "Download to phone" else "下载到手机",
                    darkOverlay = darkOverlay,
                    onClick = onPrimaryAction,
                )
            }
        }
    }
}

@Composable
private fun GlassCircleIconAction(
    icon: ImageVector,
    contentDescription: String,
    darkOverlay: Boolean,
    highlighted: Boolean = false,
    tint: Color? = null,
    onClick: () -> Unit,
) {
    val c = RcThemeColors.current
    val solidLightActive = !darkOverlay && highlighted && tint == null
    if (solidLightActive) {
        Box(
            modifier = Modifier
                .size(34.dp)
                .shadow(
                    elevation = 3.dp,
                    shape = CircleShape,
                    ambientColor = Color(0x3319243E),
                    spotColor = Color(0x3319243E),
                )
                .clip(CircleShape)
                .background(c.accent)
                .semantics { this.contentDescription = contentDescription }
                .liquidPress(pressedScale = 0.90f, onClick = onClick),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = c.onPrimary,
                modifier = Modifier.size(17.dp),
            )
        }
    } else {
        FloatingGlass(
            shape = CircleShape,
            darkOverlay = darkOverlay,
            highlighted = highlighted,
            elevation = 3.dp,
            modifier = Modifier
                .size(34.dp)
                .semantics { this.contentDescription = contentDescription }
                .liquidPress(pressedScale = 0.90f, onClick = onClick),
        ) {
            Box(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = tint ?: c.label,
                    modifier = Modifier.size(17.dp),
                )
            }
        }
    }
}

private fun localizedRootLabel(root: RemoteDirRoot, isEn: Boolean): String {
    if (isEn) return root.label
    return when (root.key) {
        "downloads" -> "下载"
        "desktop" -> "桌面"
        "documents" -> "文稿"
        "pictures" -> "图片"
        "home" -> "主目录"
        "volumes" -> "磁盘"
        else -> root.label
    }
}

private fun rootIcon(root: RemoteDirRoot): ImageVector = when (root.key) {
    "downloads" -> Icons.Rounded.Download
    "desktop" -> Icons.Rounded.DesktopMac
    "documents" -> Icons.Rounded.Description
    "pictures" -> Icons.Rounded.Image
    "home" -> Icons.Rounded.Home
    "volumes" -> Icons.Rounded.Storage
    else -> Icons.Rounded.Folder
}

private fun currentFolderTitle(
    state: RemoteBrowserState,
    hostName: String,
    isEn: Boolean,
): String {
    if (state.path.isEmpty()) return hostName
    val exactRoot = state.roots.firstOrNull { it.path == state.path }
    if (exactRoot != null) return localizedRootLabel(exactRoot, isEn)
    val trimmed = state.path.trimEnd('/', '\\')
    if (trimmed.isEmpty()) return state.path
    val leaf = trimmed.substringAfterLast('/').substringAfterLast('\\')
    return leaf.ifEmpty { hostName }
}

private fun compactHostPath(path: String, roots: List<RemoteDirRoot>): String {
    val home = roots.firstOrNull { it.key == "home" }?.path
    if (!home.isNullOrEmpty() && path.startsWith(home)) {
        val rest = path.removePrefix(home)
        return if (rest.isEmpty()) "~" else "~$rest"
    }
    return path
}

private fun entryIcon(entry: RemoteDirEntry): ImageVector {
    if (entry.isDir) return Icons.Rounded.Folder
    val ext = entry.name.substringAfterLast('.', "").lowercase(Locale.ROOT)
    return when (ext) {
        "apk" -> Icons.Rounded.Android
        "png", "jpg", "jpeg", "webp", "gif", "heic", "svg", "bmp", "ico" -> Icons.Rounded.Image
        "mp4", "mov", "mkv", "webm", "avi", "m4v" -> Icons.Rounded.Movie
        "mp3", "m4a", "wav", "flac", "aac", "ogg", "opus" -> Icons.Rounded.AudioFile
        "zip", "rar", "7z", "tar", "gz", "tgz", "xz", "dmg", "iso", "pkg" -> Icons.Rounded.FolderZip
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "json", "kt", "rs", "swift", "py", "html", "css", "js", "ts" ->
            Icons.Rounded.Description
        else -> Icons.AutoMirrored.Rounded.InsertDriveFile
    }
}

private fun formatShortModified(ms: Long, isEn: Boolean): String {
    val now = System.currentTimeMillis()
    val diff = now - ms
    return when {
        diff in 0 until 60_000L -> if (isEn) "Just now" else "刚刚"
        diff in 60_000L until 3_600_000L -> {
            val m = diff / 60_000L
            if (isEn) "${m}m ago" else "$m 分钟前"
        }
        SameDayCheck.isSameDay(now, ms) -> SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(ms))
        SameDayCheck.isSameYear(now, ms) -> SimpleDateFormat("MM-dd HH:mm", Locale.getDefault()).format(Date(ms))
        else -> SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(Date(ms))
    }
}

private object SameDayCheck {
    fun isSameDay(aMs: Long, bMs: Long): Boolean {
        val fmt = SimpleDateFormat("yyyyDDD", Locale.US)
        return fmt.format(Date(aMs)) == fmt.format(Date(bMs))
    }

    fun isSameYear(aMs: Long, bMs: Long): Boolean {
        val fmt = SimpleDateFormat("yyyy", Locale.US)
        return fmt.format(Date(aMs)) == fmt.format(Date(bMs))
    }
}
