package com.meon.watch.ui

import android.graphics.Typeface as AndroidTypeface
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.Typeface
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.meon.watch.model.QuotaTier

/**
 * Xiaomi HyperOS 4 Watch (`MiWearHome`) binary-aligned design tokens + `meon-ui-ux` 85:10:5 discipline.
 */
object HyperColors {
    val Canvas = Color(0xFF000000)          // miuix_color_black_solid_100 (melts into 1.46mm OLED bezel)
    val CardBg = Color(0xFF222222)          // attr/miwear_card_bg
    val CardPressed = Color(0xFF2E2E2F)     // color/card_bg (subtle surface step on press)
    val TrackBg = Color(0xFF3D3D40)         // color/card_progress_bar_background_color (@color/bg_404040)
    val Hairline = Color(0x16FFFFFF)        // 8.5% white hairline for expanded sub-rows

    val TextPrimary = Color(0xFFFFFFFF)     // color/card_title_color
    val TextSecondary = Color(0xCCFFFFFF)   // color/card_tag_color (80% white)
    val TextMuted = Color(0xFF999999)       // attr/miwear_card_app_color

    // 5% Single focal signal accents (Xiaomi HyperOS 4 native dark palette)
    val HyperBlue = Color(0xFF277AF7)       // miuix_color_blue_dark_primary_default
    val HyperBlueInk = Color(0xFF8CC0FF)    // Tinted text on blue pill (never muddy pure grey)
    val HyperBlueSurface = Color(0x2E277AF7)

    val ApricotAmber = Color(0xFFFFA30F)    // miuix_color_apricotorange_dark_level1
    val ApricotAmberInk = Color(0xFFFFCF86)
    val ApricotAmberSurface = Color(0x2EFFA30F)

    val AlertCoral = Color(0xFFFF4D4F)
    val AlertCoralInk = Color(0xFFFFA6A8)
    val AlertCoralSurface = Color(0x2EFF4D4F)

    fun accentFor(tier: QuotaTier): Color = when (tier) {
        QuotaTier.CRITICAL -> AlertCoral
        QuotaTier.WARNING -> ApricotAmber
        QuotaTier.HEALTHY, QuotaTier.TOKEN_ONLY -> HyperBlue
        QuotaTier.IDLE -> TextMuted
    }

    fun badgeInkFor(tier: QuotaTier): Color = when (tier) {
        QuotaTier.CRITICAL -> AlertCoralInk
        QuotaTier.WARNING -> ApricotAmberInk
        QuotaTier.HEALTHY, QuotaTier.TOKEN_ONLY -> HyperBlueInk
        QuotaTier.IDLE -> TextSecondary
    }

    fun badgeSurfaceFor(tier: QuotaTier): Color = when (tier) {
        QuotaTier.CRITICAL -> AlertCoralSurface
        QuotaTier.WARNING -> ApricotAmberSurface
        QuotaTier.HEALTHY, QuotaTier.TOKEN_ONLY -> HyperBlueSurface
        QuotaTier.IDLE -> Color(0x26FFFFFF)
    }
}

object HyperMotion {
    val EaseOut = CubicBezierEasing(0.22f, 1.0f, 0.36f, 1.0f)
    val EaseExit = CubicBezierEasing(0.55f, 0.0f, 1.0f, 0.45f)
}

object HyperTypography {
    private fun miTypeface(familyName: String, style: Int = AndroidTypeface.NORMAL): FontFamily =
        runCatching {
            FontFamily(Typeface(AndroidTypeface.create(familyName, style)))
        }.getOrDefault(FontFamily.SansSerif)

    val MiRegular: FontFamily by lazy { miTypeface("mipro") }
    val MiMedium: FontFamily by lazy { miTypeface("mipro-medium") }
    val MiDemiBold: FontFamily by lazy { miTypeface("mipro-demibold") }
    val MiSemiBold: FontFamily by lazy { miTypeface("mipro-semibold") }

    val HeroMetric: TextStyle by lazy {
        TextStyle(
            fontFamily = MiSemiBold,
            fontWeight = FontWeight.Bold,
            fontSize = 34.sp,
            lineHeight = 36.sp,
            letterSpacing = (-0.5).sp,
            fontFeatureSettings = "tnum",
            color = HyperColors.TextPrimary,
        )
    }

    val CardMetric: TextStyle by lazy {
        TextStyle(
            fontFamily = MiSemiBold,
            fontWeight = FontWeight.SemiBold,
            fontSize = 20.sp,
            lineHeight = 23.sp,
            fontFeatureSettings = "tnum",
            color = HyperColors.TextPrimary,
        )
    }

    val CardTitle: TextStyle by lazy {
        TextStyle(
            fontFamily = MiDemiBold,
            fontWeight = FontWeight.SemiBold,
            fontSize = 15.sp,
            lineHeight = 19.sp,
            color = HyperColors.TextPrimary,
        )
    }

    val BodyStrong: TextStyle by lazy {
        TextStyle(
            fontFamily = MiMedium,
            fontWeight = FontWeight.Medium,
            fontSize = 13.sp,
            lineHeight = 17.sp,
            fontFeatureSettings = "tnum",
            color = HyperColors.TextSecondary,
        )
    }

    val Caption: TextStyle by lazy {
        TextStyle(
            fontFamily = MiRegular,
            fontWeight = FontWeight.Normal,
            fontSize = 12.sp,
            lineHeight = 16.sp,
            fontFeatureSettings = "tnum",
            color = HyperColors.TextMuted,
        )
    }
}

/**
 * Watch native card surface (`20dp` corner radius, `#222222` surface).
 * Applies press feedback strictly to the inner child surface ("动子层不动父框") to prevent hit-box jitter.
 */
@Composable
fun HyperCard(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 20.dp,
    minHeight: Dp = 56.dp,
    contentPadding: PaddingValues = PaddingValues(horizontal = 13.dp, vertical = 11.dp),
    onClick: (() -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    var pressed by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.975f else 1.0f,
        animationSpec = tween(
            durationMillis = if (pressed) 90 else 160,
            easing = HyperMotion.EaseOut,
        ),
        label = "cardPressScale",
    )

    val shape = RoundedCornerShape(cornerRadius)
    val gestureModifier = if (onClick != null) {
        Modifier
            .semantics { role = Role.Button }
            .pointerInput(onClick) {
                detectTapGestures(
                    onPress = {
                        pressed = true
                        val released = tryAwaitRelease()
                        pressed = false
                        if (released) onClick()
                    },
                )
            }
    } else {
        Modifier
    }

    // Outer hit container stays stationary
    Box(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = minHeight)
            .then(gestureModifier),
    ) {
        // Inner visual surface animates scale & subtle tonal lift
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = minHeight)
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                }
                .clip(shape)
                .background(if (pressed) HyperColors.CardPressed else HyperColors.CardBg)
                .padding(contentPadding),
            content = content,
        )
    }
}

/**
 * Watch native right-rim curved scroll indicator (`InfiniteIndicator` style, 3.5dp rim inset).
 */
@Composable
fun HyperCurvedScrollIndicator(
    listState: LazyListState,
    visible: Boolean,
    modifier: Modifier = Modifier,
) {
    val alpha by animateFloatAsState(
        targetValue = if (visible) 1f else 0f,
        animationSpec = tween(
            durationMillis = if (visible) 140 else 220,
            easing = if (visible) HyperMotion.EaseOut else HyperMotion.EaseExit,
        ),
        label = "scrollArcAlpha",
    )

    val metrics by remember {
        derivedStateOf {
            val info = listState.layoutInfo
            val total = info.totalItemsCount.coerceAtLeast(1)
            val visibleItems = info.visibleItemsInfo
            if (visibleItems.isEmpty() || total <= 1) {
                0f to 1f
            } else {
                val fractionVisible = (visibleItems.size.toFloat() / total.toFloat()).coerceIn(0.22f, 0.85f)
                val firstIdx = listState.firstVisibleItemIndex.toFloat()
                val firstHeight = visibleItems.first().size.coerceAtLeast(1)
                val subOffset = (listState.firstVisibleItemScrollOffset.toFloat() / firstHeight).coerceIn(0f, 1f)
                val maxStart = (total - visibleItems.size).coerceAtLeast(1).toFloat()
                val progress = ((firstIdx + subOffset) / maxStart).coerceIn(0f, 1f)
                progress to fractionVisible
            }
        }
    }

    if (alpha <= 0.01f) return

    Canvas(
        modifier = modifier
            .fillMaxSize()
            .graphicsLayer { this.alpha = alpha },
    ) {
        val insetPx = 5.5.dp.toPx()
        val strokePx = 3.2.dp.toPx()
        val diameter = size.minDimension - insetPx * 2f
        if (diameter <= 0f) return@Canvas
        val topLeft = Offset((size.width - diameter) / 2f, (size.height - diameter) / 2f)
        val arcSize = Size(diameter, diameter)

        val totalSweep = 40f
        val trackStart = -totalSweep / 2f // Centered at 0 deg (3 o'clock right rim)

        drawArc(
            color = Color(0x33FFFFFF),
            startAngle = trackStart,
            sweepAngle = totalSweep,
            useCenter = false,
            topLeft = topLeft,
            size = arcSize,
            style = Stroke(width = strokePx, cap = StrokeCap.Round),
        )

        val (progress, thumbShare) = metrics
        val thumbSweep = (totalSweep * thumbShare).coerceIn(10f, totalSweep)
        val thumbStart = trackStart + (totalSweep - thumbSweep) * progress

        drawArc(
            color = Color(0xE6FFFFFF),
            startAngle = thumbStart,
            sweepAngle = thumbSweep,
            useCenter = false,
            topLeft = topLeft,
            size = arcSize,
            style = Stroke(width = strokePx, cap = StrokeCap.Round),
        )
    }
}

/**
 * Crisp 1.6dp vector refresh icon (zero emoji usage).
 */
@Composable
fun HyperRefreshGlyph(
    tint: Color,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier) {
        val stroke = 1.6.dp.toPx()
        val r = size.minDimension * 0.34f
        val c = Offset(size.width / 2f, size.height / 2f)
        drawArc(
            color = tint,
            startAngle = -55f,
            sweepAngle = 285f,
            useCenter = false,
            topLeft = Offset(c.x - r, c.y - r),
            size = Size(r * 2f, r * 2f),
            style = Stroke(width = stroke, cap = StrokeCap.Round),
        )
        // Arrowhead at top-right (~ -55 deg)
        val tipX = c.x + r * 0.62f
        val tipY = c.y - r * 0.78f
        val arm = r * 0.42f
        drawLine(
            color = tint,
            start = Offset(tipX - arm, tipY - arm * 0.1f),
            end = Offset(tipX, tipY),
            strokeWidth = stroke,
            cap = StrokeCap.Round,
        )
        drawLine(
            color = tint,
            start = Offset(tipX + arm * 0.12f, tipY + arm * 0.95f),
            end = Offset(tipX, tipY),
            strokeWidth = stroke,
            cap = StrokeCap.Round,
        )
    }
}
