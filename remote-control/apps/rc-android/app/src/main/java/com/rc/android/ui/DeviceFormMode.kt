package com.rc.android.ui

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.window.layout.WindowMetricsCalculator
import kotlin.math.roundToInt

/**
 * Canonical 3-state foldable & mobile display classification:
 * 1. [FoldedPhone]: Cover screen, regular phone, or multi-window split narrow pane (portrait or landscape).
 * 2. [UnfoldedPortrait]: Unfolded foldable inner display in portrait — mobile ergonomics + large-screen density.
 * 3. [UnfoldedLandscape]: Unfolded foldable inner display in landscape or landscape tablet — Pad/tablet interaction model.
 */
enum class MobileFormMode {
    FoldedPhone,
    UnfoldedPortrait,
    UnfoldedLandscape,
}

/** Minimum short side when a physical [FoldingFeature] is present (handles 1.3x scaling on foldables, excludes Flip/split). */
internal const val UNFOLDED_MIN_SHORT_SIDE_WITH_FOLD_DP = 500f

/** Minimum short side without a reported [FoldingFeature] (handles OEMs hiding crease at 180° FLAT & tablets, excludes all cover/phones <= 485dp). */
internal const val UNFOLDED_MIN_SHORT_SIDE_DP = 540f

/** Minimum landscape width required before enabling 2-pane Pad layouts (protects 1.3x scaled narrow inner screens). */
internal const val PAD_TWO_PANE_MIN_WIDTH_DP = 740f

/**
 * Single source of truth for classifying the current window into one of the three mobile/foldable states.
 * Pure & deterministic for JVM unit tests.
 */
fun resolveMobileFormMode(
    widthDp: Float,
    heightDp: Float,
    hasFoldingFeature: Boolean,
): MobileFormMode {
    if (!widthDp.isFinite() || !heightDp.isFinite() || widthDp <= 0f || heightDp <= 0f) {
        return MobileFormMode.FoldedPhone
    }
    val shortSideDp = minOf(widthDp, heightDp)
    val minShort = if (hasFoldingFeature) UNFOLDED_MIN_SHORT_SIDE_WITH_FOLD_DP else UNFOLDED_MIN_SHORT_SIDE_DP
    if (shortSideDp < minShort) return MobileFormMode.FoldedPhone
    return if (widthDp > heightDp) MobileFormMode.UnfoldedLandscape else MobileFormMode.UnfoldedPortrait
}

/**
 * Snapshot of the active window's device posture, true window metrics (before system-bar subtraction),
 * and hardware crease state. Provided once at the top of [com.rc.android.MainActivity].
 */
data class MobileFormPosture(
    val mode: MobileFormMode = MobileFormMode.FoldedPhone,
    val windowWidthDp: Float = 390f,
    val windowHeightDp: Float = 844f,
    val isLandscape: Boolean = false,
    val foldCrease: FoldCreaseInfo = FoldCreaseInfo(),
) {
    val isFoldedPhone: Boolean get() = mode == MobileFormMode.FoldedPhone
    val isUnfolded: Boolean get() = mode != MobileFormMode.FoldedPhone
    val isUnfoldedPortrait: Boolean get() = mode == MobileFormMode.UnfoldedPortrait
    val isUnfoldedLandscape: Boolean get() = mode == MobileFormMode.UnfoldedLandscape

    /** True ONLY on a rotated cover/regular phone screen (short height, < 500–540dp). Never true on Pad landscape. */
    val isCompactPhoneLandscape: Boolean get() = isFoldedPhone && isLandscape

    /** True when the unfolded landscape Pad viewport is wide enough (>= 740dp) for comfortable 2-pane layouts. */
    val usePadTwoPane: Boolean get() = isUnfoldedLandscape && windowWidthDp >= PAD_TWO_PANE_MIN_WIDTH_DP
}

val LocalMobileFormPosture = compositionLocalOf { MobileFormPosture() }

/**
 * Canonical modal/sheet presentation style derived from [MobileFormPosture].
 */
enum class ModalPresentation {
    /** Compact mobile phone bottom sheet (`<= 500dp`, bottom slide, grabber handle). */
    PhoneBottomSheet,

    /** Unfolded portrait large mobile bottom sheet (`<= 580–600dp`, bottom slide, grabber handle). */
    LargeBottomSheet,

    /** Unfolded landscape Pad or fullscreen dark-overlay centered floating dialog (scale-in, no grabber). */
    PadCenteredDialog,
}

fun resolveModalPresentation(
    posture: MobileFormPosture,
    darkOverlay: Boolean = false,
): ModalPresentation = when {
    darkOverlay -> ModalPresentation.PadCenteredDialog
    posture.isUnfoldedLandscape -> ModalPresentation.PadCenteredDialog
    posture.isUnfoldedPortrait -> ModalPresentation.LargeBottomSheet
    else -> ModalPresentation.PhoneBottomSheet
}

/**
 * Target Mac virtual-display resolution specification aligned to the 3 foldable modes.
 * Only unfolded Pad landscape (`UnfoldedLandscape`) requests 1.5x crisp HiDPI scaling;
 * folded cover screens (portrait or landscape), unfolded portrait, and 50/50 split all use 1.0x.
 */
data class MacDesiredResolutionSpec(
    val widthPx: Int,
    val heightPx: Int,
    val scaleMultiplier: Float,
)

fun computeDesiredMacResolutionSpec(
    formMode: MobileFormMode,
    isLandscape: Boolean,
    laptopSplitActive: Boolean,
    panelShortPx: Int,
    panelLongPx: Int,
): MacDesiredResolutionSpec {
    val safeShort = panelShortPx.coerceAtLeast(320)
    val safeLong = panelLongPx.coerceAtLeast(safeShort)
    return when {
        laptopSplitActive -> MacDesiredResolutionSpec(
            widthPx = safeLong,
            heightPx = safeShort,
            scaleMultiplier = 1.0f,
        )
        formMode == MobileFormMode.UnfoldedLandscape -> MacDesiredResolutionSpec(
            widthPx = (safeLong * 1.5f).roundToInt(),
            heightPx = (safeShort * 1.5f).roundToInt(),
            scaleMultiplier = 1.5f,
        )
        isLandscape -> MacDesiredResolutionSpec(
            widthPx = safeLong,
            heightPx = safeShort,
            scaleMultiplier = 1.0f,
        )
        else -> MacDesiredResolutionSpec(
            widthPx = safeShort,
            heightPx = safeLong,
            scaleMultiplier = 1.0f,
        )
    }
}

private tailrec fun Context.findPostureActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findPostureActivity()
    else -> null
}

/**
 * Computes live [MobileFormPosture] from [WindowMetricsCalculator] (true window bounds before status/nav bar
 * subtraction, avoiding near-square orientation inversion) combined with Jetpack [FoldCreaseInfo].
 */
@Composable
internal fun rememberMobileFormPosture(foldCrease: FoldCreaseInfo): MobileFormPosture {
    val context = LocalContext.current
    val config = LocalConfiguration.current
    val density = LocalDensity.current.density.coerceAtLeast(1f)
    val activity = remember(context) { context.findPostureActivity() }

    // Re-evaluate whenever configuration (size, orientation, density, folding) or crease state changes.
    return remember(
        activity,
        config.screenWidthDp,
        config.screenHeightDp,
        config.orientation,
        config.densityDpi,
        density,
        foldCrease,
    ) {
        val (wDp, hDp) = if (activity != null) {
            val bounds = WindowMetricsCalculator.getOrCreate().computeCurrentWindowMetrics(activity).bounds
            if (bounds.width() > 0 && bounds.height() > 0) {
                (bounds.width() / density) to (bounds.height() / density)
            } else {
                config.screenWidthDp.toFloat() to config.screenHeightDp.toFloat()
            }
        } else {
            config.screenWidthDp.toFloat() to config.screenHeightDp.toFloat()
        }
        val mode = resolveMobileFormMode(
            widthDp = wDp,
            heightDp = hDp,
            hasFoldingFeature = foldCrease.hasFold,
        )
        MobileFormPosture(
            mode = mode,
            windowWidthDp = wDp,
            windowHeightDp = hDp,
            isLandscape = wDp > hDp,
            foldCrease = foldCrease,
        )
    }
}

/**
 * Unified adaptive modal overlay:
 * - [ModalPresentation.PhoneBottomSheet] / [ModalPresentation.LargeBottomSheet]: slides up from bottom with grabber.
 * - [ModalPresentation.PadCenteredDialog]: centered floating modal with `0.95f -> 1f` EaseOut scale and no grabber.
 * Scrim click is attached BEFORE horizontal safe-area insets so even cutout margins dismiss cleanly.
 */
@Composable
internal fun AdaptiveModalOverlay(
    visible: Boolean,
    onDismiss: () -> Unit,
    darkOverlay: Boolean = false,
    phoneMaxWidth: Dp = HomeLayoutDefaults.SheetMaxWidth,
    unfoldedPortraitMaxWidth: Dp = HomeLayoutDefaults.UnfoldedPortraitSheetMaxWidth,
    padMaxWidth: Dp = HomeLayoutDefaults.PadDialogMaxWidth,
    scrimAlpha: Float = 0.36f,
    content: @Composable (presentation: ModalPresentation, maxWidth: Dp, showGrabber: Boolean) -> Unit,
) {
    val posture = LocalMobileFormPosture.current
    val presentation = resolveModalPresentation(posture, darkOverlay)
    val isCentered = presentation == ModalPresentation.PadCenteredDialog
    val modalMaxWidth = when (presentation) {
        ModalPresentation.PhoneBottomSheet -> phoneMaxWidth
        ModalPresentation.LargeBottomSheet -> unfoldedPortraitMaxWidth
        ModalPresentation.PadCenteredDialog -> padMaxWidth
    }

    AnimatedVisibility(
        visible = visible,
        enter = fadeIn(tween(180, easing = RcMotion.EaseOut)),
        exit = fadeOut(tween(130, easing = RcMotion.EaseExit)),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = scrimAlpha))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onDismiss,
                )
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                .imePadding()
                .then(if (isCentered) Modifier.padding(20.dp) else Modifier),
            contentAlignment = if (isCentered) Alignment.Center else Alignment.BottomCenter,
        ) {
            AnimatedVisibility(
                visible = visible,
                enter = if (isCentered) {
                    fadeIn(tween(200, easing = RcMotion.EaseOut)) +
                        scaleIn(tween(220, easing = RcMotion.EaseOut), initialScale = 0.95f)
                } else {
                    slideInVertically(tween(260, easing = RcMotion.EaseOut)) { it / 2 } +
                        fadeIn(tween(200, easing = RcMotion.EaseOut))
                },
                exit = if (isCentered) {
                    fadeOut(tween(130, easing = RcMotion.EaseExit)) +
                        scaleOut(tween(130, easing = RcMotion.EaseExit), targetScale = 0.96f)
                } else {
                    slideOutVertically(tween(170, easing = RcMotion.EaseExit)) { it / 2 } +
                        fadeOut(tween(130, easing = RcMotion.EaseExit))
                },
            ) {
                Box(
                    modifier = if (isCentered) {
                        Modifier
                    } else {
                        Modifier
                            .navigationBarsPadding()
                            .padding(horizontal = 10.dp, vertical = 10.dp)
                    },
                ) {
                    content(presentation, modalMaxWidth, !isCentered)
                }
            }
        }
    }
}
