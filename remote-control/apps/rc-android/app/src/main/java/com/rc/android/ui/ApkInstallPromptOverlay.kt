package com.rc.android.ui

import android.content.res.Configuration
import android.text.format.Formatter
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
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
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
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
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.model.AppLayer
import com.rc.android.state.ApkInstallPhase
import com.rc.android.state.ApkInstallSession
import com.rc.android.state.RcViewModel
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

private val ProximityEnterEasing = CubicBezierEasing(0.22f, 1.0f, 0.36f, 1.0f)
private val ProximityExitEasing = CubicBezierEasing(0.55f, 0.0f, 1.0f, 0.45f)

/**
 * iOS AirPods / HyperOS proximity-style bottom APK package card + collapsible floating bubble/orb.
 *
 * Flow:
 * 1. Incoming `.apk` pops up a compact bottom proximity card showing App Icon, App Name, and Version.
 * 2. Tapping "接收" morphs the primary button in-place into a live dual-contrast progress bar (`0%..100%`),
 *    then seamlessly turns into "安装" upon completion.
 * 3. "取消" is always present; tapping it (or swiping down / tapping scrim / Back) tucks the package
 *    into a draggable edge-snapping Liquid Glass floating bubble/orb so the user can re-open it anytime.
 */
@Composable
internal fun BoxScope.ApkInstallPromptOverlay(
    vm: RcViewModel,
    layer: AppLayer,
    darkOverlay: Boolean = false,
) {
    val session by vm.apkInstallSession.collectAsState()
    val ctx = LocalContext.current

    ApkInstallPromptHost(
        session = session,
        layer = layer,
        darkOverlay = darkOverlay,
        onAcceptOrRetry = { vm.acceptApkInstallSession() },
        onInstall = { vm.installReadyApk(ctx) },
        onMinimize = { vm.minimizeApkInstallSession() },
        onExpand = { vm.expandApkInstallSession() },
    )
}

@Composable
internal fun BoxScope.ApkInstallPromptHost(
    session: ApkInstallSession?,
    layer: AppLayer,
    darkOverlay: Boolean,
    onAcceptOrRetry: () -> Unit,
    onInstall: () -> Unit,
    onMinimize: () -> Unit,
    onExpand: () -> Unit,
) {
    val baseColors = RcThemeColors.current
    val palette = if (darkOverlay) DarkRcPalette else baseColors
    val posture = LocalMobileFormPosture.current
    val isPadCentered = posture.isUnfoldedLandscape
    val cardMaxWidth = when (posture.mode) {
        MobileFormMode.FoldedPhone -> 384.dp
        MobileFormMode.UnfoldedPortrait -> 420.dp
        MobileFormMode.UnfoldedLandscape -> 420.dp
    }

    var retainedSession by remember { mutableStateOf<ApkInstallSession?>(null) }
    if (session != null) {
        retainedSession = session
    }

    val cardOpen = session != null && !session.minimized
    val bubbleVisible = session != null && session.minimized

    BackHandler(enabled = cardOpen, onBack = onMinimize)

    // Scrim backdrop behind expanded proximity card (clickable attached before insets so cutout edges dismiss cleanly)
    AnimatedVisibility(
        visible = cardOpen,
        enter = fadeIn(tween(durationMillis = 220, easing = ProximityEnterEasing)),
        exit = fadeOut(tween(durationMillis = 160, easing = ProximityExitEasing)),
        modifier = Modifier.fillMaxSize(),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    when {
                        darkOverlay -> Color(0x78000000)
                        palette.isDark -> Color(0x72000000)
                        else -> Color(0x3D0F1420)
                    },
                )
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onMinimize,
                ),
        )
    }

    // Tri-modal card: FoldedPhone (384dp) & UnfoldedPortrait (420dp) slide from bottom with grabber;
    // UnfoldedLandscape (Pad) floats centered (420dp, scaleIn 0.95f, no grabber).
    if (isPadCentered) {
        AnimatedVisibility(
            visible = cardOpen,
            enter = scaleIn(
                initialScale = 0.95f,
                animationSpec = tween(durationMillis = 220, easing = ProximityEnterEasing),
            ) + fadeIn(tween(durationMillis = 200, easing = ProximityEnterEasing)),
            exit = scaleOut(
                targetScale = 0.95f,
                animationSpec = tween(durationMillis = 155, easing = ProximityExitEasing),
            ) + fadeOut(tween(durationMillis = 140, easing = ProximityExitEasing)),
            modifier = Modifier
                .align(Alignment.Center)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 16.dp),
        ) {
            val active = retainedSession ?: return@AnimatedVisibility
            CompositionLocalProvider(LocalRcColors provides palette) {
                ApkProximityBottomCard(
                    session = active,
                    onAcceptOrRetry = onAcceptOrRetry,
                    onInstall = onInstall,
                    onMinimize = onMinimize,
                    centeredPad = true,
                    cardMaxWidth = cardMaxWidth,
                )
            }
        }
    } else {
        AnimatedVisibility(
            visible = cardOpen,
            enter = slideInVertically(
                initialOffsetY = { (it * 0.72f).roundToInt() },
                animationSpec = tween(durationMillis = 280, easing = ProximityEnterEasing),
            ) + scaleIn(
                initialScale = 0.96f,
                animationSpec = tween(durationMillis = 280, easing = ProximityEnterEasing),
            ) + fadeIn(tween(durationMillis = 200, easing = ProximityEnterEasing)),
            exit = slideOutVertically(
                targetOffsetY = { (it * 0.65f).roundToInt() },
                animationSpec = tween(durationMillis = 185, easing = ProximityExitEasing),
            ) + scaleOut(
                targetScale = 0.94f,
                animationSpec = tween(durationMillis = 185, easing = ProximityExitEasing),
            ) + fadeOut(tween(durationMillis = 155, easing = ProximityExitEasing)),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                .navigationBarsPadding()
                .padding(horizontal = 12.dp, vertical = 12.dp),
        ) {
            val active = retainedSession ?: return@AnimatedVisibility
            CompositionLocalProvider(LocalRcColors provides palette) {
                ApkProximityBottomCard(
                    session = active,
                    onAcceptOrRetry = onAcceptOrRetry,
                    onInstall = onInstall,
                    onMinimize = onMinimize,
                    centeredPad = false,
                    cardMaxWidth = cardMaxWidth,
                )
            }
        }
    }

    // Minimized floating bubble / orb
    if (retainedSession != null) {
        ApkMinimizedFloatingBubble(
            visible = bubbleVisible,
            session = retainedSession!!,
            layer = layer,
            darkOverlay = darkOverlay,
            onClick = onExpand,
        )
    }
}

@Composable
internal fun ApkProximityBottomCard(
    session: ApkInstallSession,
    onAcceptOrRetry: () -> Unit,
    onInstall: () -> Unit,
    onMinimize: () -> Unit,
    modifier: Modifier = Modifier,
    centeredPad: Boolean = false,
    cardMaxWidth: Dp = 384.dp,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val ctx = LocalContext.current
    val cfg = LocalConfiguration.current
    val posture = LocalMobileFormPosture.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val compactLandscape = !centeredPad && (
        posture.isCompactPhoneLandscape ||
            (cfg.orientation == Configuration.ORIENTATION_LANDSCAPE && cfg.screenHeightDp < 460)
        )

    val dragOffsetY = remember { Animatable(0f) }
    val dismissThresholdPx = with(density) { 56.dp.toPx() }
    LaunchedEffect(session.minimized, centeredPad) {
        if (!session.minimized || centeredPad) {
            dragOffsetY.snapTo(0f)
        }
    }

    val rawProgress = session.progressFraction
    val animatedProgress by animateFloatAsState(
        targetValue = when (session.phase) {
            is ApkInstallPhase.Downloading -> rawProgress.coerceAtLeast(0.035f)
            is ApkInstallPhase.Ready -> 1f
            else -> 0f
        },
        animationSpec = tween(durationMillis = 160, easing = ProximityEnterEasing),
        label = "apkDownloadProgress",
    )

    // Outer radius - 16.dp horizontal/bottom padding = concentric button radius (32->16 bottom, 30->14 centered Pad)
    val cardRadius = if (centeredPad) 30.dp else 32.dp
    val buttonRadius = if (centeredPad) 14.dp else 16.dp
    val cardShape = RoundedCornerShape(cardRadius)
    val cardRim = Brush.linearGradient(
        0.0f to c.rimHi,
        0.35f to c.rimMid,
        0.65f to Color.Transparent,
        1.0f to c.rimLo,
    )
    val shadowColor = if (c.isDark) Color(0x8A000000) else Color(0x33141C2E)
    val cardBg = if (c.isDark) Color(0xF5191A20) else Color(0xFCFFFFFF)

    Box(
        modifier = modifier
            .widthIn(max = cardMaxWidth)
            .fillMaxWidth()
            .then(
                if (centeredPad) {
                    Modifier
                } else {
                    Modifier
                        .graphicsLayer {
                            translationY = dragOffsetY.value.coerceAtLeast(0f)
                        }
                        .pointerInput(dismissThresholdPx) {
                            detectVerticalDragGestures(
                                onVerticalDrag = { change, dragAmount ->
                                    val next = (dragOffsetY.value + dragAmount).coerceAtLeast(0f)
                                    if (next > 0f || dragOffsetY.value > 0f) {
                                        change.consume()
                                        scope.launch { dragOffsetY.snapTo(next) }
                                    }
                                },
                                onDragEnd = {
                                    if (dragOffsetY.value >= dismissThresholdPx) {
                                        onMinimize()
                                    } else {
                                        scope.launch {
                                            dragOffsetY.animateTo(
                                                targetValue = 0f,
                                                animationSpec = spring(
                                                    dampingRatio = Spring.DampingRatioNoBouncy,
                                                    stiffness = Spring.StiffnessMedium,
                                                ),
                                            )
                                        }
                                    }
                                },
                                onDragCancel = {
                                    scope.launch { dragOffsetY.animateTo(0f) }
                                },
                            )
                        }
                },
            )
            .shadow(
                elevation = if (c.isDark) 24.dp else 18.dp,
                shape = cardShape,
                ambientColor = shadowColor,
                spotColor = shadowColor,
            )
            .clip(cardShape)
            .background(cardBg)
            .border(width = 1.dp, brush = cardRim, shape = cardShape)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
            ) {}
            .padding(
                start = 16.dp,
                end = 16.dp,
                top = if (centeredPad) 24.dp else 12.dp,
                bottom = 16.dp,
            ),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (!centeredPad) {
                // Top swipe grabber (hidden in Pad centered modal)
                Box(
                    modifier = Modifier
                        .width(36.dp)
                        .height(4.dp)
                        .clip(RoundedCornerShape(2.dp))
                        .background(c.label3.copy(alpha = 0.45f)),
                )

                Spacer(Modifier.height(if (compactLandscape) 12.dp else 20.dp))
            }

            // Hero Stage: App/File Icon + Title + Version/File Meta & Byte Progress
            ApkSquircleIcon(
                iconBitmap = session.iconBitmap,
                isApkPackage = session.isApkPackage,
                size = if (compactLandscape) 56.dp else 72.dp,
                cornerRadius = if (compactLandscape) 14.dp else 18.dp,
            )

            Spacer(Modifier.height(if (compactLandscape) 12.dp else 16.dp))

            Text(
                text = session.appName,
                color = c.label,
                fontSize = if (compactLandscape) 17.sp else 19.sp,
                lineHeight = if (compactLandscape) 22.sp else 24.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.3).sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 8.dp),
            )

            Spacer(Modifier.height(6.dp))

            val versionTag = session.versionLabel
                ?: if (session.isApkPackage) s.apkPackageFallbackVersion else (if (s.isEn) "File" else "文件")
            val readyActionText = if (session.isApkPackage) s.fileInstall else s.fileOpen
            val totalSizeStr = remember(session.effectiveTotalBytes) {
                if (session.effectiveTotalBytes > 0L) {
                    Formatter.formatFileSize(ctx, session.effectiveTotalBytes)
                } else {
                    ""
                }
            }

            when (val p = session.phase) {
                is ApkInstallPhase.Pending -> {
                    val meta = if (totalSizeStr.isNotEmpty()) "$versionTag · $totalSizeStr" else versionTag
                    Text(
                        text = meta,
                        color = c.label2,
                        fontSize = 13.5.sp,
                        lineHeight = 18.sp,
                        fontWeight = FontWeight.Medium,
                        style = TextStyle(fontFeatureSettings = "tnum"),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center,
                    )
                }

                is ApkInstallPhase.Downloading -> {
                    val doneStr = Formatter.formatFileSize(ctx, session.downloadedBytes)
                    val byteProgress = if (totalSizeStr.isNotEmpty()) {
                        "$versionTag · $doneStr / $totalSizeStr"
                    } else {
                        "$versionTag · $doneStr"
                    }
                    Text(
                        text = byteProgress,
                        color = c.label2,
                        fontSize = 13.5.sp,
                        lineHeight = 18.sp,
                        fontWeight = FontWeight.Medium,
                        style = TextStyle(fontFeatureSettings = "tnum"),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center,
                    )
                }

                is ApkInstallPhase.Ready -> {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        StatusDot(color = c.green, size = 6.5.dp)
                        Text(
                            text = "$versionTag · ${s.apkReadyStatus}",
                            color = c.label2,
                            fontSize = 13.5.sp,
                            lineHeight = 18.sp,
                            fontWeight = FontWeight.Medium,
                            style = TextStyle(fontFeatureSettings = "tnum"),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }

                is ApkInstallPhase.Failed -> {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            text = versionTag,
                            color = c.label2,
                            fontSize = 13.5.sp,
                            lineHeight = 18.sp,
                            fontWeight = FontWeight.Medium,
                            style = TextStyle(fontFeatureSettings = "tnum"),
                            maxLines = 1,
                        )
                        Text(
                            text = p.reason,
                            color = c.redText,
                            fontSize = 12.5.sp,
                            lineHeight = 17.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.padding(horizontal = 8.dp),
                        )
                    }
                }
            }

            Spacer(Modifier.height(if (compactLandscape) 16.dp else 24.dp))

            val pctInt = (rawProgress * 100f).roundToInt().coerceIn(0, 100)
            val downloadingLabel = if (session.effectiveTotalBytes > 0L) {
                s.apkReceivingPct(pctInt)
            } else {
                s.apkReceivingPreparing
            }

            if (compactLandscape) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    ApkSecondaryCancelButton(
                        text = s.cancel,
                        cornerRadius = buttonRadius,
                        onClick = onMinimize,
                        modifier = Modifier.weight(0.38f),
                    )
                    ApkPrimaryMorphButton(
                        phase = session.phase,
                        receiveText = s.fileReceive,
                        downloadingText = downloadingLabel,
                        installText = readyActionText,
                        retryText = s.retry,
                        progressFraction = animatedProgress,
                        cornerRadius = buttonRadius,
                        onAcceptOrRetry = onAcceptOrRetry,
                        onInstall = onInstall,
                        modifier = Modifier.weight(0.62f),
                    )
                }
            } else {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    ApkPrimaryMorphButton(
                        phase = session.phase,
                        receiveText = s.fileReceive,
                        downloadingText = downloadingLabel,
                        installText = readyActionText,
                        retryText = s.retry,
                        progressFraction = animatedProgress,
                        cornerRadius = buttonRadius,
                        onAcceptOrRetry = onAcceptOrRetry,
                        onInstall = onInstall,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    ApkSecondaryCancelButton(
                        text = s.cancel,
                        cornerRadius = buttonRadius,
                        onClick = onMinimize,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
        }
    }
}

/**
 * Primary 48.dp large button that smoothly transitions across `Pending` ("接收") →
 * `Downloading` (dual-layer `clipRect` progress bar with crisp 14:1 contrast across the fill edge) →
 * `Ready` ("安装") / `Failed` ("重试") with zero height or width jump.
 */
@Composable
private fun ApkPrimaryMorphButton(
    phase: ApkInstallPhase,
    receiveText: String,
    downloadingText: String,
    installText: String,
    retryText: String,
    progressFraction: Float,
    cornerRadius: Dp,
    onAcceptOrRetry: () -> Unit,
    onInstall: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val shape = RoundedCornerShape(cornerRadius)
    val primaryBrush = remember(c.primaryTop, c.primaryBottom) {
        Brush.verticalGradient(listOf(c.primaryTop, c.primaryBottom))
    }

    when (phase) {
        is ApkInstallPhase.Downloading -> {
            val clamped = progressFraction.coerceIn(0f, 1f)
            Box(
                modifier = modifier
                    .height(48.dp)
                    .clip(shape)
                    .background(c.bgField)
                    .border(width = 0.6.dp, color = c.separator, shape = shape)
                    .semantics {
                        contentDescription = downloadingText
                    },
                contentAlignment = Alignment.Center,
            ) {
                // Base unfilled label (readable over bgField)
                Text(
                    text = downloadingText,
                    color = c.label,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                // Clipped filled foreground layer (identical geometry & text, inverted onPrimary ink)
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .drawWithContent {
                            val fillRight = (size.width * clamped).coerceIn(0f, size.width)
                            if (fillRight > 0.5f) {
                                clipRect(left = 0f, top = 0f, right = fillRight, bottom = size.height) {
                                    drawRect(brush = primaryBrush)
                                    this@drawWithContent.drawContent()
                                }
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = downloadingText,
                        color = c.onPrimary,
                        fontSize = 15.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        style = TextStyle(fontFeatureSettings = "tnum"),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }

        else -> {
            val label = when (phase) {
                is ApkInstallPhase.Pending -> receiveText
                is ApkInstallPhase.Ready -> installText
                is ApkInstallPhase.Failed -> retryText
                is ApkInstallPhase.Downloading -> downloadingText
            }
            val clickAction = when (phase) {
                is ApkInstallPhase.Ready -> onInstall
                else -> onAcceptOrRetry
            }
            Box(
                modifier = modifier
                    .height(48.dp)
                    .clip(shape)
                    .background(primaryBrush)
                    .semantics { role = Role.Button }
                    .liquidPress(pressedScale = 0.97f, onClick = clickAction)
                    .padding(horizontal = 16.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = label,
                    color = c.onPrimary,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun ApkSecondaryCancelButton(
    text: String,
    cornerRadius: Dp,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val shape = RoundedCornerShape(cornerRadius)
    Box(
        modifier = modifier
            .height(48.dp)
            .clip(shape)
            .background(c.bgField)
            .semantics { role = Role.Button }
            .liquidPress(pressedScale = 0.97f, onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            color = c.label,
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/**
 * High-resolution rounded squircle App Icon with crisp inner specular hairline; falls back to a
 * bespoke monochrome Graphite package emblem when a third-party APK's icon is not yet on disk.
 */
@Composable
internal fun ApkSquircleIcon(
    iconBitmap: ImageBitmap?,
    size: Dp,
    cornerRadius: Dp,
    isApkPackage: Boolean = true,
    modifier: Modifier = Modifier,
) {
    val c = RcThemeColors.current
    val shape = RoundedCornerShape(cornerRadius)
    val shadowColor = if (c.isDark) Color(0x66000000) else Color(0x2419233A)
    val rimColor = if (c.isDark) Color(0x26FFFFFF) else Color(0x18000000)

    Box(
        modifier = modifier
            .size(size)
            .shadow(
                elevation = if (c.isDark) 8.dp else 6.dp,
                shape = shape,
                ambientColor = shadowColor,
                spotColor = shadowColor,
            )
            .clip(shape)
            .background(Brush.verticalGradient(listOf(c.iconTileTop, c.iconTileBottom)))
            .border(width = 0.75.dp, color = rimColor, shape = shape),
        contentAlignment = Alignment.Center,
    ) {
        if (iconBitmap != null) {
            Image(
                bitmap = iconBitmap,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            val glyphTint = c.label
            Canvas(modifier = Modifier.size(size * 0.48f)) {
                val w = this.size.width
                val h = this.size.height
                val strokeW = (this.size.minDimension * 0.085f).coerceAtLeast(2f)
                val stroke = Stroke(width = strokeW, cap = StrokeCap.Round, join = StrokeJoin.Round)
                if (isApkPackage) {
                    // Clean rounded app container + downward install arrow
                    drawRoundRect(
                        color = glyphTint.copy(alpha = 0.10f),
                        topLeft = Offset(w * 0.08f, h * 0.08f),
                        size = Size(w * 0.84f, h * 0.84f),
                        cornerRadius = CornerRadius(w * 0.22f, h * 0.22f),
                    )
                    drawRoundRect(
                        color = glyphTint.copy(alpha = 0.82f),
                        topLeft = Offset(w * 0.08f, h * 0.08f),
                        size = Size(w * 0.84f, h * 0.84f),
                        cornerRadius = CornerRadius(w * 0.22f, h * 0.22f),
                        style = stroke,
                    )
                } else {
                    // Folded document sheet + downward receive arrow for general files
                    val doc = Path().apply {
                        moveTo(w * 0.20f, h * 0.08f)
                        lineTo(w * 0.62f, h * 0.08f)
                        lineTo(w * 0.82f, h * 0.28f)
                        lineTo(w * 0.82f, h * 0.92f)
                        lineTo(w * 0.20f, h * 0.92f)
                        close()
                    }
                    drawPath(path = doc, color = glyphTint.copy(alpha = 0.10f))
                    drawPath(path = doc, color = glyphTint.copy(alpha = 0.84f), style = stroke)
                }
                drawLine(
                    color = glyphTint,
                    start = Offset(w * 0.50f, h * 0.30f),
                    end = Offset(w * 0.50f, h * 0.68f),
                    strokeWidth = strokeW,
                    cap = StrokeCap.Round,
                )
                val arrowHead = Path().apply {
                    moveTo(w * 0.35f, h * 0.55f)
                    lineTo(w * 0.50f, h * 0.70f)
                    lineTo(w * 0.65f, h * 0.55f)
                }
                drawPath(path = arrowHead, color = glyphTint, style = stroke)
            }
        }
    }
}

/**
 * Collapsible floating bubble / orb that lives on the app edge after the user taps "取消".
 *
 * - On `Devices` / `Hub`: true edge-docked `48.dp` half-pill drawer tab (`[28dp Squircle Icon] 待接收 / 58% / 待安装`)
 *   flush against the screen edge (`x = 0` or `x = screenW - tabW`) so it never intrudes into list cards,
 *   morphing smoothly into a full rounded pill while dragged mid-air.
 * - On `Fullscreen`: `46.dp` monochrome `FloatingGlassOrb` matching the exact size and smoky slate-glass
 *   material of the right-edge voice/enter orbs (monochrome vector glyph + quiet `1.6.dp` white progress arc
 *   or `6.dp` semantic dot, zero colorful bitmap or glowing green halo stealing focus from the remote desktop).
 */
@Composable
internal fun ApkMinimizedFloatingBubble(
    visible: Boolean,
    session: ApkInstallSession,
    layer: AppLayer,
    darkOverlay: Boolean,
    onClick: () -> Unit,
) {
    val c = RcThemeColors.current
    val s = RcL10n.current
    val density = LocalDensity.current
    val layoutDirection = LocalLayoutDirection.current
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val isPureOrb = layer == AppLayer.Fullscreen

    val statusTopPx = with(density) { WindowInsets.statusBars.asPaddingValues().calculateTopPadding().toPx() }
    val navBottomPx = with(density) { WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding().toPx() }
    val cutoutLeftPx = WindowInsets.displayCutout.getLeft(density, layoutDirection).toFloat()
    val cutoutRightPx = WindowInsets.displayCutout.getRight(density, layoutDirection).toFloat()
    val orbEdgeMarginPx = with(density) { 12.dp.toPx() }
    val cutoutGapPx = with(density) { 6.dp.toPx() }
    // Edge-docked half-pill sits flush at 0px when clear, and clears physical display cutouts in landscape.
    val leftMarginPx = when {
        isPureOrb -> cutoutLeftPx + orbEdgeMarginPx
        cutoutLeftPx > 0f -> cutoutLeftPx + cutoutGapPx
        else -> 0f
    }
    val rightMarginPx = when {
        isPureOrb -> cutoutRightPx + orbEdgeMarginPx
        cutoutRightPx > 0f -> cutoutRightPx + cutoutGapPx
        else -> 0f
    }

    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
        val containerW = constraints.maxWidth.toFloat()
        val containerH = constraints.maxHeight.toFloat()
        var bubbleSize by remember { mutableStateOf(IntSize.Zero) }

        val defaultY = remember(containerH, layer, statusTopPx, navBottomPx, bubbleSize.height) {
            val bh = (if (bubbleSize.height > 0) bubbleSize.height else with(density) { 48.dp.roundToPx() }).toFloat()
            val minY = statusTopPx + with(density) { 12.dp.toPx() }
            val maxY = (containerH - navBottomPx - bh - with(density) { 16.dp.toPx() }).coerceAtLeast(minY)
            when (layer) {
                AppLayer.Fullscreen -> (statusTopPx + with(density) { 58.dp.toPx() }).coerceIn(minY, maxY)
                AppLayer.Hub -> (containerH - navBottomPx - bh - with(density) { 92.dp.toPx() }).coerceIn(minY, maxY)
                AppLayer.Devices -> (containerH - navBottomPx - bh - with(density) { 28.dp.toPx() }).coerceIn(minY, maxY)
            }
        }

        var dockedLeft by remember { mutableStateOf(false) }
        var customYRatio by remember { mutableFloatStateOf(-1f) }
        val dragDeltaX = remember { Animatable(0f) }
        val dragDeltaY = remember { Animatable(0f) }
        var isDragging by remember { mutableStateOf(false) }

        val bw = (if (bubbleSize.width > 0) bubbleSize.width else with(density) { (if (isPureOrb) 46.dp else 112.dp).roundToPx() }).toFloat()
        val bh = (if (bubbleSize.height > 0) bubbleSize.height else with(density) { (if (isPureOrb) 46.dp else 48.dp).roundToPx() }).toFloat()
        val minY = statusTopPx + with(density) { 10.dp.toPx() }
        val maxY = (containerH - navBottomPx - bh - with(density) { 14.dp.toPx() }).coerceAtLeast(minY)
        val minX = leftMarginPx.coerceAtMost((containerW - bw).coerceAtLeast(0f))
        val maxX = (containerW - bw - rightMarginPx).coerceAtLeast(minX)

        val anchorX = if (dockedLeft) minX else maxX
        val anchorY = if (customYRatio >= 0f && maxY > minY) {
            (minY + customYRatio * (maxY - minY)).coerceIn(minY, maxY)
        } else {
            defaultY
        }

        val liveX = (anchorX + dragDeltaX.value).coerceIn(minX, maxX)
        val liveY = (anchorY + dragDeltaY.value).coerceIn(minY, maxY)

        val rawProgress = session.progressFraction
        val smoothProgress by animateFloatAsState(
            targetValue = when (session.phase) {
                is ApkInstallPhase.Downloading -> rawProgress.coerceAtLeast(0.05f)
                is ApkInstallPhase.Ready -> 1f
                else -> 0f
            },
            animationSpec = tween(durationMillis = 160, easing = ProximityEnterEasing),
            label = "apkBubbleProgress",
        )

        val pctInt = (rawProgress * 100f).roundToInt().coerceIn(0, 100)
        val statusLabel = when (session.phase) {
            is ApkInstallPhase.Pending -> s.apkBubblePending
            is ApkInstallPhase.Downloading -> "$pctInt%"
            is ApkInstallPhase.Ready -> if (session.isApkPackage) s.apkBubbleReady else s.fileBubbleReady
            is ApkInstallPhase.Failed -> s.apkBubbleRetry
        }

        AnimatedVisibility(
            visible = visible,
            enter = scaleIn(
                initialScale = 0.90f,
                animationSpec = tween(durationMillis = 220, easing = ProximityEnterEasing),
            ) + fadeIn(tween(durationMillis = 180, easing = ProximityEnterEasing)),
            exit = scaleOut(
                targetScale = 0.90f,
                animationSpec = tween(durationMillis = 140, easing = ProximityExitEasing),
            ) + fadeOut(tween(durationMillis = 130, easing = ProximityExitEasing)),
            modifier = Modifier
                .offset { IntOffset(liveX.roundToInt(), liveY.roundToInt()) }
                .onSizeChanged { bubbleSize = it }
                .pointerInput(containerW, containerH, bw, bh, minX, maxX, minY, maxY, dockedLeft, anchorX, anchorY) {
                    detectDragGestures(
                        onDragStart = {
                            isDragging = true
                        },
                        onDrag = { change, dragAmount ->
                            change.consume()
                            scope.launch {
                                dragDeltaX.snapTo(dragDeltaX.value + dragAmount.x)
                                dragDeltaY.snapTo(dragDeltaY.value + dragAmount.y)
                            }
                        },
                        onDragEnd = {
                            isDragging = false
                            val finalCenterX = (anchorX + dragDeltaX.value) + bw / 2f
                            val nextLeft = finalCenterX < containerW / 2f
                            val settledY = (anchorY + dragDeltaY.value).coerceIn(minY, maxY)
                            val nextAnchorX = if (nextLeft) minX else maxX
                            val residualX = (anchorX + dragDeltaX.value) - nextAnchorX
                            val residualY = (anchorY + dragDeltaY.value) - settledY
                            dockedLeft = nextLeft
                            customYRatio = if (maxY > minY) {
                                ((settledY - minY) / (maxY - minY)).coerceIn(0f, 1f)
                            } else {
                                -1f
                            }
                            scope.launch {
                                dragDeltaX.snapTo(residualX)
                                dragDeltaY.snapTo(residualY)
                                launch {
                                    dragDeltaX.animateTo(
                                        targetValue = 0f,
                                        animationSpec = spring(dampingRatio = 0.82f, stiffness = 420f),
                                    )
                                }
                                launch {
                                    dragDeltaY.animateTo(
                                        targetValue = 0f,
                                        animationSpec = spring(dampingRatio = 0.85f, stiffness = 460f),
                                    )
                                }
                            }
                        },
                        onDragCancel = {
                            isDragging = false
                            scope.launch {
                                dragDeltaX.animateTo(0f)
                                dragDeltaY.animateTo(0f)
                            }
                        },
                    )
                },
        ) {
            if (isPureOrb) {
                // Fullscreen remote desktop: exact 46.dp monochrome smoky glass orb matching VoiceInputCapsule
                FloatingGlassOrb(
                    size = 46.dp,
                    elevation = if (isDragging) 16.dp else 10.dp,
                    modifier = Modifier
                        .semantics {
                            role = Role.Button
                            contentDescription = "${session.appName} · $statusLabel"
                        }
                        .liquidPress(
                            pressedScale = 0.94f,
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onClick()
                            },
                        ),
                ) {
                    if (session.phase is ApkInstallPhase.Downloading) {
                        Canvas(modifier = Modifier.fillMaxSize().padding(3.5.dp)) {
                            val strokePx = 1.6.dp.toPx()
                            drawArc(
                                color = Color(0x26FFFFFF),
                                startAngle = -90f,
                                sweepAngle = 360f,
                                useCenter = false,
                                style = Stroke(width = strokePx, cap = StrokeCap.Round),
                            )
                            drawArc(
                                color = Color(0xE8FFFFFF),
                                startAngle = -90f,
                                sweepAngle = (smoothProgress * 360f).coerceIn(18f, 360f),
                                useCenter = false,
                                style = Stroke(width = strokePx, cap = StrokeCap.Round),
                            )
                        }
                    }

                    // Monochrome crisp package/download arrow glyph matching sibling orbs
                    Canvas(modifier = Modifier.size(19.dp)) {
                        val w = size.width
                        val h = size.height
                        val sw = 1.75.dp.toPx()
                        val st = Stroke(width = sw, cap = StrokeCap.Round, join = StrokeJoin.Round)
                        val ink = Color(0xF2F5F5F7)
                        drawLine(
                            color = ink,
                            start = Offset(w * 0.50f, h * 0.16f),
                            end = Offset(w * 0.50f, h * 0.66f),
                            strokeWidth = sw,
                            cap = StrokeCap.Round,
                        )
                        val arrow = Path().apply {
                            moveTo(w * 0.30f, h * 0.48f)
                            lineTo(w * 0.50f, h * 0.68f)
                            lineTo(w * 0.70f, h * 0.48f)
                        }
                        drawPath(path = arrow, color = ink, style = st)
                        val tray = Path().apply {
                            moveTo(w * 0.18f, h * 0.66f)
                            lineTo(w * 0.18f, h * 0.84f)
                            lineTo(w * 0.82f, h * 0.84f)
                            lineTo(w * 0.82f, h * 0.66f)
                        }
                        drawPath(path = tray, color = ink, style = st)
                    }

                    val badgeColor = when (session.phase) {
                        is ApkInstallPhase.Ready -> Color(0xFF30D158)
                        is ApkInstallPhase.Failed -> Color(0xFFFF453A)
                        else -> null
                    }
                    if (badgeColor != null) {
                        Box(
                            modifier = Modifier
                                .align(Alignment.TopEnd)
                                .padding(top = 8.dp, end = 8.dp)
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(badgeColor),
                        )
                    }
                }
            } else {
                // Devices / Hub: edge-docked half-pill when flush, full pill when offset past display cutout or dragging
                val flushLeft = dockedLeft && !isDragging && leftMarginPx == 0f
                val flushRight = !dockedLeft && !isDragging && rightMarginPx == 0f
                val tabShape = when {
                    flushLeft -> RoundedCornerShape(topStart = 0.dp, bottomStart = 0.dp, topEnd = 24.dp, bottomEnd = 24.dp)
                    flushRight -> RoundedCornerShape(topStart = 24.dp, bottomStart = 24.dp, topEnd = 0.dp, bottomEnd = 0.dp)
                    else -> RoundedCornerShape(24.dp)
                }
                val useDarkGlass = darkOverlay || c.isDark
                val labelColor = if (useDarkGlass) Color.White else c.label

                FloatingGlass(
                    cornerRadius = 24.dp,
                    shape = tabShape,
                    darkOverlay = darkOverlay,
                    elevation = if (isDragging) 18.dp else 10.dp,
                    modifier = Modifier
                        .semantics {
                            role = Role.Button
                            contentDescription = "${session.appName} · $statusLabel"
                        }
                        .liquidPress(
                            pressedScale = 0.96f,
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onClick()
                            },
                        ),
                ) {
                    Box {
                        Row(
                            modifier = Modifier
                                .height(48.dp)
                                .padding(
                                    start = if (dockedLeft && !isDragging) 10.dp else 10.dp,
                                    end = if (!dockedLeft && !isDragging) 12.dp else 14.dp,
                                ),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            ApkCompactTileIcon(
                                iconBitmap = session.iconBitmap,
                                size = 28.dp,
                                cornerRadius = 7.dp,
                            )
                            if (session.phase is ApkInstallPhase.Ready) {
                                StatusDot(color = c.green, size = 6.dp)
                            } else if (session.phase is ApkInstallPhase.Failed) {
                                StatusDot(color = c.red, size = 6.dp)
                            }
                            Text(
                                text = statusLabel,
                                color = labelColor,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                style = TextStyle(fontFeatureSettings = "tnum"),
                                maxLines = 1,
                            )
                        }

                        if (session.phase is ApkInstallPhase.Downloading) {
                            Box(
                                modifier = Modifier
                                    .align(Alignment.BottomStart)
                                    .matchParentSize(),
                                contentAlignment = Alignment.BottomStart,
                            ) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth(smoothProgress.coerceIn(0.06f, 1f))
                                        .height(2.dp)
                                        .background(if (useDarkGlass) Color(0xD9FFFFFF) else c.accent),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ApkCompactTileIcon(
    iconBitmap: ImageBitmap?,
    size: Dp,
    cornerRadius: Dp,
) {
    val c = RcThemeColors.current
    val shape = RoundedCornerShape(cornerRadius)
    val rimColor = if (c.isDark) Color(0x22FFFFFF) else Color(0x14000000)
    Box(
        modifier = Modifier
            .size(size)
            .clip(shape)
            .background(Brush.verticalGradient(listOf(c.iconTileTop, c.iconTileBottom)))
            .border(width = 0.6.dp, color = rimColor, shape = shape),
        contentAlignment = Alignment.Center,
    ) {
        if (iconBitmap != null) {
            Image(
                bitmap = iconBitmap,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            val glyphTint = c.label
            Canvas(modifier = Modifier.size(size * 0.56f)) {
                val w = this.size.width
                val h = this.size.height
                val sw = 1.6.dp.toPx()
                drawLine(
                    color = glyphTint,
                    start = Offset(w * 0.50f, h * 0.18f),
                    end = Offset(w * 0.50f, h * 0.72f),
                    strokeWidth = sw,
                    cap = StrokeCap.Round,
                )
                val arrow = Path().apply {
                    moveTo(w * 0.30f, h * 0.52f)
                    lineTo(w * 0.50f, h * 0.74f)
                    lineTo(w * 0.70f, h * 0.52f)
                }
                drawPath(
                    path = arrow,
                    color = glyphTint,
                    style = Stroke(width = sw, cap = StrokeCap.Round, join = StrokeJoin.Round),
                )
            }
        }
    }
}
