package com.rc.android.ui

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

@Immutable
data class RcColorPalette(
    val isDark: Boolean,
    val bg: Color,
    val bgGrouped: Color,
    val bgGroupedMuted: Color,
    val bgCard: Color,
    val bgField: Color,
    val separator: Color,
    val label: Color,
    val label2: Color,
    val label3: Color,
    val accent: Color,
    val onPrimary: Color,
    val primaryTop: Color,
    val primaryBottom: Color,
    val accentTint: Color,
    val green: Color,
    val greenText: Color,
    val warn: Color,
    val warnText: Color,
    val red: Color,
    val redText: Color,
    val redTint: Color,
    val rimHi: Color,
    val rimMid: Color,
    val rimLo: Color,
    val navBtnBg: Color,
    val navStuck: Color,
    val iconTileTop: Color,
    val iconTileBottom: Color,
    val iconTileOff: Color,
    val iconTileRim: Color,
    val iconTileRing: Color,
    val trustBg: Color,
    val trustFg: Color,
    val trustCut: Color,
    val askGradA: Color,
    val askGradB: Color,
    val askGradC: Color,
    val dockBg: Color,
    val dockBorder: Color,
    val dockSpecularTop: Color,
    val dockSep: Color,
    val dockDot: Color,
    val segTrack: Color,
    val segThumb: Color,
    val sheetBg: Color,
    val sheetBorder: Color,
    val sheetBackdrop: Color,
    val popBg: Color,
    val popBorder: Color,
)

val DarkRcPalette = RcColorPalette(
    isDark = true,
    bg = Color(0xFF0D0E10),
    bgGrouped = Color(0xFF16171B),
    bgGroupedMuted = Color(0xFF121317),
    bgCard = Color(0xFF17181D),
    bgField = Color(0xFF202228),
    separator = Color(0x12FFFFFF),
    label = Color(0xFFF5F5F7),
    label2 = Color(0xB3EBEBF5),
    label3 = Color(0x8AEBEBF5),
    accent = Color(0xFFF5F5F7),
    onPrimary = Color(0xFF121316),
    primaryTop = Color(0xFFFFFFFF),
    primaryBottom = Color(0xFFE8E9ED),
    accentTint = Color(0x1CFFFFFF),
    green = Color(0xFF30D158),
    greenText = Color(0xFF30D158),
    warn = Color(0xFFFFD60A),
    warnText = Color(0xFFFFD60A),
    red = Color(0xFFFF453A),
    redText = Color(0xFFFF6961),
    redTint = Color(0x26FF453A),
    rimHi = Color(0x1CFFFFFF),
    rimMid = Color(0x0AFFFFFF),
    rimLo = Color(0x0FFFFFFF),
    navBtnBg = Color(0x17FFFFFF),
    navStuck = Color(0xD90E0F12),
    iconTileTop = Color(0x22FFFFFF),
    iconTileBottom = Color(0x12FFFFFF),
    iconTileOff = Color(0x0DFFFFFF),
    iconTileRim = Color(0x26FFFFFF),
    iconTileRing = Color(0x0FFFFFFF),
    trustBg = Color(0xFFF5F5F7),
    trustFg = Color(0xFF121316),
    trustCut = Color(0xFF16171B),
    askGradA = Color(0x33FFBA40),
    askGradB = Color(0x17FFAA32),
    askGradC = Color(0x06FFA028),
    dockBg = Color(0xCC1B1C21),
    dockBorder = Color(0x24FFFFFF),
    dockSpecularTop = Color(0x33FFFFFF),
    dockSep = Color(0x22FFFFFF),
    dockDot = Color(0xE6FFFFFF),
    segTrack = Color(0xFF202228),
    segThumb = Color(0xFF30333B),
    sheetBg = Color(0xF018191E),
    sheetBorder = Color(0x22FFFFFF),
    sheetBackdrop = Color(0x8F000000),
    popBg = Color(0xF01B1C22),
    popBorder = Color(0x24FFFFFF),
)

val LightRcPalette = RcColorPalette(
    isDark = false,
    bg = Color(0xFFF5F5F7),
    bgGrouped = Color(0xFFFFFFFF),
    bgGroupedMuted = Color(0xCCFFFFFF),
    bgCard = Color(0xFFFFFFFF),
    bgField = Color(0xFFE9E9EE),
    separator = Color(0x12000000),
    label = Color(0xFF18181A),
    label2 = Color(0xB83C3C43),
    label3 = Color(0x8F3C3C43),
    accent = Color(0xFF18181A),
    onPrimary = Color(0xFFFFFFFF),
    primaryTop = Color(0xFF26272B),
    primaryBottom = Color(0xFF16171A),
    accentTint = Color(0x0F000000),
    green = Color(0xFF28B84C),
    greenText = Color(0xFF1F8238),
    warn = Color(0xFFE68A00),
    warnText = Color(0xFFB36200),
    red = Color(0xFFFF3B30),
    redText = Color(0xFFD70015),
    redTint = Color(0x1AFF3B30),
    rimHi = Color(0x14000000),
    rimMid = Color(0x0A000000),
    rimLo = Color(0x12000000),
    navBtnBg = Color(0xEBFFFFFF),
    navStuck = Color(0xE6F5F5F7),
    iconTileTop = Color(0xFFF2F2F6),
    iconTileBottom = Color(0xFFE8E8EE),
    iconTileOff = Color(0x1C767680),
    iconTileRim = Color(0x14000000),
    iconTileRing = Color(0x0D000000),
    trustBg = Color(0xFF18181A),
    trustFg = Color(0xFFFFFFFF),
    trustCut = Color(0xFFFFFFFF),
    askGradA = Color(0x33FFB020),
    askGradB = Color(0x14FFB028),
    askGradC = Color(0x06FFB028),
    dockBg = Color(0xE6FFFFFF),
    dockBorder = Color(0x1A000000),
    dockSpecularTop = Color(0xFFFFFFFF),
    dockSep = Color(0x17000000),
    dockDot = Color(0xB8000000),
    segTrack = Color(0xFFE8E8ED),
    segThumb = Color(0xFFFFFFFF),
    sheetBg = Color(0xF7FAFAFC),
    sheetBorder = Color(0x14000000),
    sheetBackdrop = Color(0x400E1015),
    popBg = Color(0xF7FFFFFF),
    popBorder = Color(0x17000000),
)

val LocalRcColors = staticCompositionLocalOf { DarkRcPalette }

object RcThemeColors {
    val current: RcColorPalette
        @Composable get() = LocalRcColors.current
}

/** Canonical motion curves (`meon-ui-ux`: crisp exponential out, fast non-lingering exit). */
object RcMotion {
    val EaseOut = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
    val EaseExit = CubicBezierEasing(0.55f, 0f, 1f, 0.45f)
}

/**
 * Quiet architectural Graphite background (`85:10:5` neutral chrome):
 * zero neon cyan/violet/sunrise blobs — clean tonal separation for grouped surfaces.
 */
@Composable
fun AmbientWallpaperBackground(modifier: Modifier = Modifier) {
    val c = RcThemeColors.current
    Canvas(modifier = modifier.fillMaxSize()) {
        val w = size.width
        val h = size.height
        if (w <= 0f || h <= 0f) return@Canvas
        val diag = maxOf(w, h)
        if (c.isDark) {
            drawRect(
                brush = Brush.verticalGradient(
                    0.0f to Color(0xFF101114),
                    0.55f to Color(0xFF0D0E10),
                    1.0f to Color(0xFF0B0C0E),
                ),
            )
            drawRect(
                brush = Brush.radialGradient(
                    0.0f to Color(0x0DFFFFFF),
                    0.7f to Color.Transparent,
                    center = Offset(w * 0.50f, 0f),
                    radius = diag * 0.72f,
                ),
            )
        } else {
            drawRect(
                brush = Brush.verticalGradient(
                    0.0f to Color(0xFFF7F7F9),
                    0.6f to Color(0xFFF4F4F6),
                    1.0f to Color(0xFFEFEFF2),
                ),
            )
        }
    }
}

private val RcTypography = Typography(
    headlineMedium = TextStyle(
        fontWeight = FontWeight.SemiBold,
        fontSize = 22.sp,
        letterSpacing = (-0.4).sp,
    ),
    titleMedium = TextStyle(
        fontWeight = FontWeight.SemiBold,
        fontSize = 17.sp,
        letterSpacing = (-0.25).sp,
    ),
    bodyMedium = TextStyle(
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.Normal,
        fontSize = 11.sp,
    ),
)

@Composable
fun RcTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    strings: RcStrings = ZhRcStrings,
    content: @Composable () -> Unit,
) {
    val palette = if (darkTheme) DarkRcPalette else LightRcPalette
    val colorScheme = if (darkTheme) {
        darkColorScheme(
            primary = palette.accent,
            onPrimary = palette.onPrimary,
            background = palette.bg,
            onBackground = palette.label,
            surface = palette.bgGrouped,
            onSurface = palette.label,
            surfaceVariant = palette.bgCard,
            onSurfaceVariant = palette.label2,
            outline = palette.separator,
            error = palette.red,
        )
    } else {
        lightColorScheme(
            primary = palette.accent,
            onPrimary = palette.onPrimary,
            background = palette.bg,
            onBackground = palette.label,
            surface = palette.bgGrouped,
            onSurface = palette.label,
            surfaceVariant = palette.bgCard,
            onSurfaceVariant = palette.label2,
            outline = palette.separator,
            error = palette.red,
        )
    }

    CompositionLocalProvider(
        LocalRcColors provides palette,
        LocalRcStrings provides strings,
    ) {
        MaterialTheme(
            colorScheme = colorScheme,
            typography = RcTypography,
            content = content,
        )
    }
}
