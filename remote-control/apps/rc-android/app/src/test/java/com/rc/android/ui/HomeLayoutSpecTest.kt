package com.rc.android.ui

import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HomeLayoutSpecTest {

    @Test
    fun compactViewportsUseSingleColumnGroupedSpec() {
        for (w in listOf(320.dp, 360.dp, 412.dp, 599.dp)) {
            val spec = computeHomeLayoutSpec(w)
            assertEquals(HomeWidthClass.Compact, spec.widthClass)
            assertEquals(1, spec.columns)
            assertFalse(spec.isExpanded)
            assertEquals(HomeLayoutDefaults.CompactHorizontalPadding, spec.horizontalPadding)
            assertEquals(HomeLayoutDefaults.CompactCardRadius, spec.cardCornerRadius)
            assertEquals(HomeLayoutDefaults.DividerStartInset, spec.dividerStartInset)
        }
    }

    @Test
    fun expandedViewportsUseTwoColumnEqualWidthGridSpec() {
        for (w in listOf(600.dp, 720.dp, 840.dp, 1080.dp)) {
            val spec = computeHomeLayoutSpec(w)
            assertEquals(HomeWidthClass.Expanded, spec.widthClass)
            assertEquals(2, spec.columns)
            assertTrue(spec.isExpanded)
            assertEquals(HomeLayoutDefaults.ExpandedHorizontalPadding, spec.horizontalPadding)
            assertEquals(HomeLayoutDefaults.ExpandedMaxContentWidth, spec.maxContentWidth)
            assertEquals(HomeLayoutDefaults.ExpandedCardRadius, spec.cardCornerRadius)
            assertEquals(HomeLayoutDefaults.GridGap, spec.gridGap)
        }
    }

    @Test
    fun dividerInsetMatchesOpticalTextStartAxis() {
        val expected = HomeLayoutDefaults.RowStartPadding +
            HomeLayoutDefaults.RowIconSize +
            HomeLayoutDefaults.RowIconGap
        assertEquals(68.dp, expected)
        assertEquals(expected, computeHomeLayoutSpec(390.dp).dividerStartInset)
        assertEquals(expected, computeHomeLayoutSpec(840.dp).dividerStartInset)
    }

    @Test
    fun gridRowPartitionPreservesOrderAndColumnBounds() {
        assertEquals(emptyList<List<Int>>(), partitionHomeGridRows(emptyList<Int>(), 2))
        assertEquals(listOf(listOf(1)), partitionHomeGridRows(listOf(1), 2))
        assertEquals(listOf(listOf(1, 2)), partitionHomeGridRows(listOf(1, 2), 2))
        assertEquals(listOf(listOf(1, 2), listOf(3)), partitionHomeGridRows(listOf(1, 2, 3), 2))
        assertEquals(listOf(listOf(1), listOf(2), listOf(3)), partitionHomeGridRows(listOf(1, 2, 3), 1))
    }

    @Test
    fun effectiveHorizontalPaddingMatchesAlignedContainerAcrossWidths() {
        // Compact 390dp (< 600dp): uses base compact horizontal padding (16dp)
        assertEquals(16.dp, computeHomeLayoutSpec(390.dp).effectiveHorizontalPadding(390.dp))
        // Expanded 840dp (<= 920dp): uses base expanded horizontal padding (24dp)
        assertEquals(24.dp, computeHomeLayoutSpec(840.dp).effectiveHorizontalPadding(840.dp))
        // Wide tablet 1200dp (> 920dp): centers 920dp track -> (1200 - 920)/2 + 24 = 164dp
        assertEquals(164.dp, computeHomeLayoutSpec(1200.dp).effectiveHorizontalPadding(1200.dp))
    }

    @Test
    fun threeStateFoldedPhoneSpecHandlesPortraitAndCoverLandscape() {
        val portrait = computeHomeLayoutSpec(390.dp, MobileFormMode.FoldedPhone)
        assertEquals(MobileFormMode.FoldedPhone, portrait.formMode)
        assertEquals(HomeWidthClass.Compact, portrait.widthClass)
        assertEquals(1, portrait.columns)
        assertEquals(HomeLayoutDefaults.CompactMaxContentWidth, portrait.maxContentWidth)
        assertEquals(HomeLayoutDefaults.CompactHorizontalPadding, portrait.horizontalPadding)
        assertEquals(HomeLayoutDefaults.SheetMaxWidth, portrait.sheetMaxWidth)
        assertEquals(4, portrait.hubAiMaxItems)
        assertFalse(portrait.usePadTwoPane)
        assertFalse(portrait.settingsTwoColumn)

        // Rotated cover screen (844dp wide) stays FoldedPhone: allows compact 2-col home grid, never enables Pad 2-pane
        val coverLandscape = computeHomeLayoutSpec(844.dp, MobileFormMode.FoldedPhone)
        assertEquals(MobileFormMode.FoldedPhone, coverLandscape.formMode)
        assertEquals(HomeWidthClass.Expanded, coverLandscape.widthClass)
        assertEquals(2, coverLandscape.columns)
        assertEquals(HomeLayoutDefaults.CompactHorizontalPadding, coverLandscape.horizontalPadding)
        assertEquals(16.dp, coverLandscape.sectionGap)
        assertEquals(HomeLayoutDefaults.SheetMaxWidth, coverLandscape.sheetMaxWidth)
        assertEquals(4, coverLandscape.hubAiMaxItems)
        assertFalse(coverLandscape.usePadTwoPane)
        assertFalse(coverLandscape.settingsTwoColumn)
    }

    @Test
    fun threeStateUnfoldedPortraitSpecUsesMobileDensityAndNeverSplitsSettings() {
        val spec = computeHomeLayoutSpec(733.dp, MobileFormMode.UnfoldedPortrait)
        assertEquals(MobileFormMode.UnfoldedPortrait, spec.formMode)
        assertEquals(HomeWidthClass.Expanded, spec.widthClass)
        assertEquals(2, spec.columns)
        assertEquals(HomeLayoutDefaults.UnfoldedPortraitMaxContentWidth, spec.maxContentWidth)
        assertEquals(HomeLayoutDefaults.UnfoldedPortraitHorizontalPadding, spec.horizontalPadding)
        assertEquals(HomeLayoutDefaults.UnfoldedPortraitSheetMaxWidth, spec.sheetMaxWidth)
        assertEquals(6, spec.hubAiMaxItems)
        assertFalse(spec.usePadTwoPane)
        assertFalse(spec.settingsTwoColumn)

        // 1.3x zoomed inner portrait (564dp) stays 2-column with 580dp sheet & 6 AI items
        val zoomed = computeHomeLayoutSpec(564.dp, MobileFormMode.UnfoldedPortrait)
        assertEquals(2, zoomed.columns)
        assertEquals(HomeLayoutDefaults.UnfoldedPortraitSheetMaxWidth, zoomed.sheetMaxWidth)
        assertEquals(6, zoomed.hubAiMaxItems)
        assertFalse(zoomed.usePadTwoPane)
        assertFalse(zoomed.settingsTwoColumn)

        // Extra-narrow unfolded portrait (< 520dp) safely falls back to 1 column
        val narrow = computeHomeLayoutSpec(500.dp, MobileFormMode.UnfoldedPortrait)
        assertEquals(HomeWidthClass.Compact, narrow.widthClass)
        assertEquals(1, narrow.columns)
        assertEquals(HomeLayoutDefaults.CompactCardRadius, narrow.cardCornerRadius)
        assertEquals(6, narrow.hubAiMaxItems)
    }

    @Test
    fun threeStateUnfoldedLandscapeSpecEnablesPadTwoPaneAndFallsBackBelow740dp() {
        // Xiaomi 18 Fold unfolded landscape (826dp) & tablet (1280dp)
        for (w in listOf(740.dp, 826.dp, 1280.dp)) {
            val spec = computeHomeLayoutSpec(w, MobileFormMode.UnfoldedLandscape)
            assertEquals(MobileFormMode.UnfoldedLandscape, spec.formMode)
            assertEquals(HomeWidthClass.Expanded, spec.widthClass)
            assertEquals(2, spec.columns)
            assertEquals(HomeLayoutDefaults.PadMaxContentWidth, spec.maxContentWidth)
            assertEquals(HomeLayoutDefaults.ExpandedHorizontalPadding, spec.horizontalPadding)
            assertEquals(HomeLayoutDefaults.PadDialogMaxWidth, spec.sheetMaxWidth)
            assertEquals(8, spec.hubAiMaxItems)
            assertTrue("Expected usePadTwoPane=true at $w", spec.usePadTwoPane)
            assertTrue("Expected settingsTwoColumn=true at $w", spec.settingsTwoColumn)
        }

        // High-zoom landscape (< 740dp, e.g. 635dp at 1.3x scale or 739dp boundary) safely disables 2-pane
        for (w in listOf(635.dp, 739.dp)) {
            val spec = computeHomeLayoutSpec(w, MobileFormMode.UnfoldedLandscape)
            assertEquals(MobileFormMode.UnfoldedLandscape, spec.formMode)
            assertEquals(HomeLayoutDefaults.PadDialogMaxWidth, spec.sheetMaxWidth)
            assertEquals(8, spec.hubAiMaxItems)
            assertFalse("Expected usePadTwoPane=false at $w", spec.usePadTwoPane)
            assertFalse("Expected settingsTwoColumn=false at $w", spec.settingsTwoColumn)
        }

        // Alignment math on 1280dp tablet with 1040dp Pad track: (1280 - 1040)/2 + 24 = 144dp
        val tabletSpec = computeHomeLayoutSpec(1280.dp, MobileFormMode.UnfoldedLandscape)
        assertEquals(144.dp, tabletSpec.effectiveHorizontalPadding(1280.dp))
    }
}
