package com.rc.android.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rc.android.model.HINT_LOCKED
import com.rc.android.model.HINT_LOCK_NEEDS_REBIND
import com.rc.android.model.HINT_LOCK_UNLOCK_FAILED

internal enum class LockNoticeKind {
    NeedsRebind,
    UnlockFailed,
    MacNoAccessibility,
}

@Immutable
internal data class LockNoticeSpec(
    val kind: LockNoticeKind,
    val title: String,
    val detail: String,
)

internal fun resolveLockNoticeSpec(
    hintCode: Int,
    hostMac: Boolean,
    hasFirstFrame: Boolean,
    strings: RcStrings,
): LockNoticeSpec? = when {
    hintCode == HINT_LOCK_NEEDS_REBIND -> LockNoticeSpec(
        kind = LockNoticeKind.NeedsRebind,
        title = strings.lockNoticeNeedsRebindTitle,
        detail = strings.lockNoticeNeedsRebindDetail,
    )

    hintCode == HINT_LOCK_UNLOCK_FAILED -> LockNoticeSpec(
        kind = LockNoticeKind.UnlockFailed,
        title = strings.lockNoticeUnlockFailedTitle,
        detail = strings.lockNoticeUnlockFailedDetail,
    )

    hintCode == HINT_LOCKED && hostMac && hasFirstFrame -> LockNoticeSpec(
        kind = LockNoticeKind.MacNoAccessibility,
        title = strings.lockNoticeNoAccessibilityTitle,
        detail = strings.lockNoticeNoAccessibilityDetail,
    )

    else -> null
}

private val LockNoticeEnterEasing = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
private val LockNoticeExitEasing = CubicBezierEasing(0.55f, 0f, 1f, 0.45f)

/**
 * Persistent, non-blocking Liquid Glass notice floated over the live macOS lock screen.
 * Intentionally carries zero clickable / pointerInput / focusable modifiers so touch gestures
 * and remote password typing pass straight through uninterrupted, and disappears automatically
 * as soon as the Mac unlocks.
 */
@Composable
internal fun LockScreenGlassNoticeOverlay(
    spec: LockNoticeSpec?,
    visible: Boolean,
    compact: Boolean = false,
    modifier: Modifier = Modifier,
) {
    var lastSpec by remember { mutableStateOf<LockNoticeSpec?>(null) }
    if (spec != null) {
        lastSpec = spec
    }
    val shown = spec ?: lastSpec

    AnimatedVisibility(
        visible = visible && shown != null,
        enter = fadeIn(tween(240, easing = LockNoticeEnterEasing)) +
            slideInVertically(tween(240, easing = LockNoticeEnterEasing)) { -it / 4 } +
            scaleIn(
                animationSpec = tween(240, easing = LockNoticeEnterEasing),
                initialScale = 0.96f,
                transformOrigin = TransformOrigin(0.5f, 0f),
            ),
        exit = fadeOut(tween(160, easing = LockNoticeExitEasing)) +
            scaleOut(
                animationSpec = tween(160, easing = LockNoticeExitEasing),
                targetScale = 0.97f,
                transformOrigin = TransformOrigin(0.5f, 0f),
            ),
        modifier = modifier,
    ) {
        if (shown != null) {
            LockScreenGlassNoticeCard(spec = shown, compact = compact)
        }
    }
}

@Composable
internal fun LockScreenGlassNoticeCard(
    spec: LockNoticeSpec,
    compact: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val isWarning = spec.kind != LockNoticeKind.MacNoAccessibility
    val badgeBg = if (isWarning) Color(0x28FFB340) else Color(0x28FF6B6B)
    val badgeBorder = if (isWarning) Color(0x47FFC46B) else Color(0x47FF8585)
    val iconTint = if (isWarning) Color(0xFFFFC46B) else Color(0xFFFF8F8F)
    val iconVector = when (spec.kind) {
        LockNoticeKind.NeedsRebind -> Icons.Rounded.Key
        LockNoticeKind.UnlockFailed, LockNoticeKind.MacNoAccessibility -> Icons.Rounded.Lock
    }

    val density = LocalDensity.current
    val largeFont = density.fontScale >= 1.2f

    FloatingGlass(
        modifier = modifier.widthIn(max = if (compact) 280.dp else 364.dp),
        cornerRadius = if (compact) 999.dp else 26.dp,
        darkOverlay = true,
        elevation = if (compact) 8.dp else 12.dp,
    ) {
        if (compact) {
            Row(
                modifier = Modifier.padding(start = 7.dp, end = 13.dp, top = 6.dp, bottom = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Box(
                    modifier = Modifier
                        .size(22.dp)
                        .clip(CircleShape)
                        .background(badgeBg)
                        .border(0.6.dp, badgeBorder, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = iconVector,
                        contentDescription = null,
                        tint = iconTint,
                        modifier = Modifier.size(13.dp),
                    )
                }
                Text(
                    text = spec.title,
                    color = Color.White,
                    fontSize = 11.5.sp,
                    lineHeight = 15.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        } else {
            val padV = if (largeFont) 8.dp else 9.dp
            Row(
                modifier = Modifier.padding(start = 10.dp, end = 16.dp, top = padV, bottom = padV),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Box(
                    modifier = Modifier
                        .size(30.dp)
                        .clip(CircleShape)
                        .background(badgeBg)
                        .border(0.6.dp, badgeBorder, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = iconVector,
                        contentDescription = null,
                        tint = iconTint,
                        modifier = Modifier.size(16.dp),
                    )
                }
                Column(
                    modifier = Modifier.weight(1f, fill = false),
                    verticalArrangement = Arrangement.spacedBy(1.5.dp),
                ) {
                    Text(
                        text = spec.title,
                        color = Color.White,
                        fontSize = 13.sp,
                        lineHeight = 16.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = spec.detail,
                        color = Color(0xDBE5EAF5),
                        fontSize = 11.5.sp,
                        lineHeight = 15.sp,
                        fontWeight = FontWeight.Normal,
                        maxLines = if (largeFont) 1 else 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}
