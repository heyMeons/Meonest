package com.rc.android.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Window width classification for the Meonow Home (`DevicesScreen`) layout.
 */
enum class HomeWidthClass {
    /** Portrait phones & folded outer screens (`< 600dp`): single inset grouped column. */
    Compact,

    /** Landscape phones, unfolded foldables & tablets (`>= 600dp`): 2-column equal-width grid. */
    Expanded,
}

/**
 * Single source of truth for the Meonow Home (`DevicesScreen`) responsive layout tokens.
 *
 * Design contract (enforced across all current and future Home sections):
 * 1. Top bar inner content, pull-to-refresh header, and every section share the exact same
 *    [maxContentWidth] and [horizontalPadding] via [HomeAlignedContainer].
 * 2. Every repeatable item list (computers, agent tools, incoming file/text items, and any
 *    future feature entries) MUST render through [HomeSectionGrid]:
 *    - Compact (`1` column): merged inside one `22dp` [LiquidGlassGroup] with `68dp`-aligned dividers.
 *    - Expanded (`2` columns): equal-width `weight(1f)` + equal-height (`IntrinsicSize.Min`) `20dp`
 *      cards with `12dp` column/row gaps. Fixed dp card widths are forbidden.
 * 3. Only explicit status/empty banners (init error, scanning empty state, empty setup prompt)
 *    may span full width via [HomeFullWidthBanner].
 */
data class HomeLayoutSpec(
    val widthClass: HomeWidthClass,
    val columns: Int,
    val maxContentWidth: Dp,
    val horizontalPadding: Dp,
    val sectionGap: Dp,
    val headerToContentGap: Dp,
    val gridGap: Dp,
    val cardCornerRadius: Dp,
    val rowMinHeight: Dp,
    val rowStartPadding: Dp,
    val rowEndPadding: Dp,
    val rowIconGap: Dp,
    val dividerStartInset: Dp,
    val headerHorizontalInset: Dp,
    val sheetMaxWidth: Dp,
    val formMode: MobileFormMode = MobileFormMode.FoldedPhone,
    val usePadTwoPane: Boolean = false,
    val settingsTwoColumn: Boolean = false,
    val hubAiMaxItems: Int = 4,
) {
    val isExpanded: Boolean get() = columns > 1

    /**
     * Effective horizontal padding for an edge-to-edge scrollable container (such as `LazyColumn`)
     * so its inner items align to the exact same left/right optical edges as [HomeAlignedContainer]
     * at every viewport width (including wide tablets `> maxContentWidth`), while preserving
     * full-width touch scrolling and overscroll.
     */
    fun effectiveHorizontalPadding(availableWidth: Dp): Dp =
        ((availableWidth - maxContentWidth) / 2f).coerceAtLeast(0.dp) + horizontalPadding
}

object HomeLayoutDefaults {
    val ExpandedBreakpoint: Dp = 600.dp
    val CompactMaxContentWidth: Dp = 600.dp
    val UnfoldedPortraitMaxContentWidth: Dp = 760.dp
    val ExpandedMaxContentWidth: Dp = 920.dp
    val PadMaxContentWidth: Dp = 1040.dp
    val CompactHorizontalPadding: Dp = 16.dp
    val UnfoldedPortraitHorizontalPadding: Dp = 20.dp
    val ExpandedHorizontalPadding: Dp = 24.dp
    val CompactCardRadius: Dp = 22.dp
    val ExpandedCardRadius: Dp = 20.dp
    val GridGap: Dp = 12.dp
    val RowMinHeight: Dp = 68.dp
    val RowStartPadding: Dp = 15.dp
    val RowEndPadding: Dp = 12.dp
    val RowIconSize: Dp = 40.dp
    val RowIconGap: Dp = 13.dp
    // Exact optical text-start axis: 15dp start padding + 40dp icon tile + 13dp gap = 68dp.
    val DividerStartInset: Dp = RowStartPadding + RowIconSize + RowIconGap
    val HeaderHorizontalInset: Dp = 12.dp
    val HeaderMinHeight: Dp = 32.dp
    val SheetMaxWidth: Dp = 500.dp
    val UnfoldedPortraitSheetMaxWidth: Dp = 580.dp
    val PadDialogMaxWidth: Dp = 520.dp
}

/**
 * Computes the canonical 3-state [HomeLayoutSpec] combining [availableWidth] and [formMode]:
 * - [MobileFormMode.FoldedPhone]: portrait 1-col (`600dp`), rotated cover landscape compact 2-col (`16dp` pad, no Pad 2-pane).
 * - [MobileFormMode.UnfoldedPortrait]: 2-col equal-height cards (`maxW=760dp, pad=20dp, sheet=580dp, hubAiMax=6`).
 * - [MobileFormMode.UnfoldedLandscape]: Pad layout (`maxW=1040dp, pad=24dp, dialog=520dp, hubAiMax=8`, 2-pane when `>= 740dp`).
 */
fun computeHomeLayoutSpec(
    availableWidth: Dp,
    formMode: MobileFormMode,
): HomeLayoutSpec {
    return when (formMode) {
        MobileFormMode.UnfoldedLandscape -> {
            val wideTwoPane = availableWidth >= PAD_TWO_PANE_MIN_WIDTH_DP.dp
            HomeLayoutSpec(
                widthClass = HomeWidthClass.Expanded,
                columns = 2,
                maxContentWidth = HomeLayoutDefaults.PadMaxContentWidth,
                horizontalPadding = HomeLayoutDefaults.ExpandedHorizontalPadding,
                sectionGap = 20.dp,
                headerToContentGap = 8.dp,
                gridGap = HomeLayoutDefaults.GridGap,
                cardCornerRadius = HomeLayoutDefaults.ExpandedCardRadius,
                rowMinHeight = HomeLayoutDefaults.RowMinHeight,
                rowStartPadding = HomeLayoutDefaults.RowStartPadding,
                rowEndPadding = HomeLayoutDefaults.RowEndPadding,
                rowIconGap = HomeLayoutDefaults.RowIconGap,
                dividerStartInset = HomeLayoutDefaults.DividerStartInset,
                headerHorizontalInset = HomeLayoutDefaults.HeaderHorizontalInset,
                sheetMaxWidth = HomeLayoutDefaults.PadDialogMaxWidth,
                formMode = MobileFormMode.UnfoldedLandscape,
                usePadTwoPane = wideTwoPane,
                settingsTwoColumn = wideTwoPane,
                hubAiMaxItems = 8,
            )
        }
        MobileFormMode.UnfoldedPortrait -> {
            val cols = if (availableWidth >= 520.dp) 2 else 1
            HomeLayoutSpec(
                widthClass = if (cols > 1) HomeWidthClass.Expanded else HomeWidthClass.Compact,
                columns = cols,
                maxContentWidth = HomeLayoutDefaults.UnfoldedPortraitMaxContentWidth,
                horizontalPadding = HomeLayoutDefaults.UnfoldedPortraitHorizontalPadding,
                sectionGap = 18.dp,
                headerToContentGap = 8.dp,
                gridGap = HomeLayoutDefaults.GridGap,
                cardCornerRadius = if (cols > 1) HomeLayoutDefaults.ExpandedCardRadius else HomeLayoutDefaults.CompactCardRadius,
                rowMinHeight = HomeLayoutDefaults.RowMinHeight,
                rowStartPadding = HomeLayoutDefaults.RowStartPadding,
                rowEndPadding = HomeLayoutDefaults.RowEndPadding,
                rowIconGap = HomeLayoutDefaults.RowIconGap,
                dividerStartInset = HomeLayoutDefaults.DividerStartInset,
                headerHorizontalInset = HomeLayoutDefaults.HeaderHorizontalInset,
                sheetMaxWidth = HomeLayoutDefaults.UnfoldedPortraitSheetMaxWidth,
                formMode = MobileFormMode.UnfoldedPortrait,
                usePadTwoPane = false,
                settingsTwoColumn = false,
                hubAiMaxItems = 6,
            )
        }
        MobileFormMode.FoldedPhone -> {
            val compactLand = availableWidth >= HomeLayoutDefaults.ExpandedBreakpoint
            HomeLayoutSpec(
                widthClass = if (compactLand) HomeWidthClass.Expanded else HomeWidthClass.Compact,
                columns = if (compactLand) 2 else 1,
                maxContentWidth = if (compactLand) HomeLayoutDefaults.ExpandedMaxContentWidth else HomeLayoutDefaults.CompactMaxContentWidth,
                horizontalPadding = HomeLayoutDefaults.CompactHorizontalPadding,
                sectionGap = if (compactLand) 16.dp else 20.dp,
                headerToContentGap = 8.dp,
                gridGap = HomeLayoutDefaults.GridGap,
                cardCornerRadius = if (compactLand) HomeLayoutDefaults.ExpandedCardRadius else HomeLayoutDefaults.CompactCardRadius,
                rowMinHeight = HomeLayoutDefaults.RowMinHeight,
                rowStartPadding = HomeLayoutDefaults.RowStartPadding,
                rowEndPadding = HomeLayoutDefaults.RowEndPadding,
                rowIconGap = HomeLayoutDefaults.RowIconGap,
                dividerStartInset = HomeLayoutDefaults.DividerStartInset,
                headerHorizontalInset = HomeLayoutDefaults.HeaderHorizontalInset,
                sheetMaxWidth = HomeLayoutDefaults.SheetMaxWidth,
                formMode = MobileFormMode.FoldedPhone,
                usePadTwoPane = false,
                settingsTwoColumn = false,
                hubAiMaxItems = 4,
            )
        }
    }
}

/**
 * Backward-compatible single-argument overload computing [HomeLayoutSpec] purely from [availableWidth].
 */
fun computeHomeLayoutSpec(availableWidth: Dp): HomeLayoutSpec {
    val expanded = availableWidth >= HomeLayoutDefaults.ExpandedBreakpoint
    return if (expanded) {
        HomeLayoutSpec(
            widthClass = HomeWidthClass.Expanded,
            columns = 2,
            maxContentWidth = HomeLayoutDefaults.ExpandedMaxContentWidth,
            horizontalPadding = HomeLayoutDefaults.ExpandedHorizontalPadding,
            sectionGap = 24.dp,
            headerToContentGap = 8.dp,
            gridGap = HomeLayoutDefaults.GridGap,
            cardCornerRadius = HomeLayoutDefaults.ExpandedCardRadius,
            rowMinHeight = HomeLayoutDefaults.RowMinHeight,
            rowStartPadding = HomeLayoutDefaults.RowStartPadding,
            rowEndPadding = HomeLayoutDefaults.RowEndPadding,
            rowIconGap = HomeLayoutDefaults.RowIconGap,
            dividerStartInset = HomeLayoutDefaults.DividerStartInset,
            headerHorizontalInset = HomeLayoutDefaults.HeaderHorizontalInset,
            sheetMaxWidth = HomeLayoutDefaults.SheetMaxWidth,
        )
    } else {
        HomeLayoutSpec(
            widthClass = HomeWidthClass.Compact,
            columns = 1,
            maxContentWidth = HomeLayoutDefaults.CompactMaxContentWidth,
            horizontalPadding = HomeLayoutDefaults.CompactHorizontalPadding,
            sectionGap = 22.dp,
            headerToContentGap = 8.dp,
            gridGap = HomeLayoutDefaults.GridGap,
            cardCornerRadius = HomeLayoutDefaults.CompactCardRadius,
            rowMinHeight = HomeLayoutDefaults.RowMinHeight,
            rowStartPadding = HomeLayoutDefaults.RowStartPadding,
            rowEndPadding = HomeLayoutDefaults.RowEndPadding,
            rowIconGap = HomeLayoutDefaults.RowIconGap,
            dividerStartInset = HomeLayoutDefaults.DividerStartInset,
            headerHorizontalInset = HomeLayoutDefaults.HeaderHorizontalInset,
            sheetMaxWidth = HomeLayoutDefaults.SheetMaxWidth,
        )
    }
}

/**
 * Partitions [items] into grid rows matching [columns]. Used by [HomeSectionGrid] and tested directly.
 */
internal fun <T> partitionHomeGridRows(items: List<T>, columns: Int): List<List<T>> {
    if (items.isEmpty()) return emptyList()
    val safeCols = columns.coerceAtLeast(1)
    return items.chunked(safeCols)
}

/**
 * Centered container enforcing the exact same horizontal bounds and margins across the Home
 * top bar and all scroll body sections.
 */
@Composable
internal fun HomeAlignedContainer(
    spec: HomeLayoutSpec,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    Box(
        modifier = modifier.fillMaxWidth(),
        contentAlignment = Alignment.TopCenter,
    ) {
        Box(
            modifier = Modifier
                .widthIn(max = spec.maxContentWidth)
                .fillMaxWidth()
                .padding(horizontal = spec.horizontalPadding),
            content = content,
        )
    }
}

/**
 * Unified Home section header with consistent optical height (`32dp` min), left inset (`12dp`),
 * typography, and optional trailing count or action button.
 */
@Composable
internal fun HomeSectionHeader(
    title: String,
    spec: HomeLayoutSpec,
    modifier: Modifier = Modifier,
    trailingText: String? = null,
    trailingAction: (@Composable () -> Unit)? = null,
) {
    val c = RcThemeColors.current
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = HomeLayoutDefaults.HeaderMinHeight)
            .padding(
                start = spec.headerHorizontalInset,
                end = if (trailingAction != null) 8.dp else spec.headerHorizontalInset,
            ),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = title,
            color = c.label2,
            fontSize = 12.5.sp,
            fontWeight = FontWeight.Medium,
            letterSpacing = 0.1.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        if (trailingAction != null) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (!trailingText.isNullOrEmpty()) {
                    Text(
                        text = trailingText,
                        color = c.label3,
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        style = TextStyle(fontFeatureSettings = "tnum"),
                        maxLines = 1,
                    )
                }
                trailingAction()
            }
        } else if (!trailingText.isNullOrEmpty()) {
            Text(
                text = trailingText,
                color = c.label3,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Medium,
                style = TextStyle(fontFeatureSettings = "tnum"),
                maxLines = 1,
            )
        }
    }
}

/**
 * Canonical responsive grid for Home entity cards:
 * - Compact (`1` col): single inset-grouped [LiquidGlassGroup] with `68dp` hairline dividers.
 * - Expanded (`2` cols): equal-width (`weight(1f)`) and equal-height (`IntrinsicSize.Min`)
 *   independent [LiquidGlassGroup] cards aligned cleanly to the 2-column grid.
 */
@Composable
internal fun <T> HomeSectionGrid(
    items: List<T>,
    spec: HomeLayoutSpec,
    itemKey: (T) -> Any,
    muted: Boolean = false,
    contentAlignment: Alignment = Alignment.CenterStart,
    itemContent: @Composable (T) -> Unit,
) {
    if (items.isEmpty()) return
    if (spec.isExpanded) {
        val rows = partitionHomeGridRows(items, spec.columns)
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(spec.gridGap),
        ) {
            rows.forEach { rowItems ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(IntrinsicSize.Min),
                    horizontalArrangement = Arrangement.spacedBy(spec.gridGap),
                ) {
                    rowItems.forEach { item ->
                        key(itemKey(item)) {
                            LiquidGlassGroup(
                                muted = muted,
                                cornerRadius = spec.cardCornerRadius,
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight(),
                            ) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .fillMaxHeight(),
                                    contentAlignment = contentAlignment,
                                ) {
                                    itemContent(item)
                                }
                            }
                        }
                    }
                    repeat(spec.columns - rowItems.size) {
                        Spacer(modifier = Modifier.weight(1f))
                    }
                }
            }
        }
    } else {
        LiquidGlassGroup(
            muted = muted,
            cornerRadius = spec.cardCornerRadius,
        ) {
            items.forEachIndexed { idx, item ->
                key(itemKey(item)) {
                    itemContent(item)
                }
                if (idx < items.lastIndex) {
                    HairlineDivider(modifier = Modifier.padding(start = spec.dividerStartInset))
                }
            }
        }
    }
}

/**
 * Explicit full-width container reserved strictly for Home empty states and system banners
 * (never for repeatable entity/feature cards).
 */
@Composable
internal fun HomeFullWidthBanner(
    spec: HomeLayoutSpec,
    modifier: Modifier = Modifier,
    muted: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    LiquidGlassGroup(
        muted = muted,
        cornerRadius = spec.cardCornerRadius,
        modifier = modifier.fillMaxWidth(),
        content = content,
    )
}
