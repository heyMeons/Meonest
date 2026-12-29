package com.rc.android.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DeviceFormModeTest {

    @Test
    fun xiaomi18FoldFourPosturesClassifyAccurately() {
        // Cover screen portrait (390x844) -> FoldedPhone
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(widthDp = 390f, heightDp = 844f, hasFoldingFeature = false),
        )
        val coverPortrait = MobileFormPosture(
            mode = resolveMobileFormMode(390f, 844f, false),
            windowWidthDp = 390f,
            windowHeightDp = 844f,
            isLandscape = false,
        )
        assertTrue(coverPortrait.isFoldedPhone)
        assertFalse(coverPortrait.isUnfolded)
        assertFalse(coverPortrait.isCompactPhoneLandscape)
        assertFalse(coverPortrait.usePadTwoPane)

        // Cover screen rotated landscape (844x390) -> MUST stay FoldedPhone (never misclassified as Pad!)
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(widthDp = 844f, heightDp = 390f, hasFoldingFeature = false),
        )
        val coverLandscape = MobileFormPosture(
            mode = resolveMobileFormMode(844f, 390f, false),
            windowWidthDp = 844f,
            windowHeightDp = 390f,
            isLandscape = true,
        )
        assertTrue(coverLandscape.isFoldedPhone)
        assertFalse(coverLandscape.isUnfolded)
        assertTrue(coverLandscape.isCompactPhoneLandscape)
        assertFalse(coverLandscape.usePadTwoPane)

        // Inner screen portrait (733x826) -> UnfoldedPortrait (with or without reported FoldingFeature)
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(widthDp = 733f, heightDp = 826f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(widthDp = 733f, heightDp = 826f, hasFoldingFeature = false),
        )
        val innerPortrait = MobileFormPosture(
            mode = resolveMobileFormMode(733f, 826f, true),
            windowWidthDp = 733f,
            windowHeightDp = 826f,
            isLandscape = false,
        )
        assertTrue(innerPortrait.isUnfolded)
        assertTrue(innerPortrait.isUnfoldedPortrait)
        assertFalse(innerPortrait.isCompactPhoneLandscape)
        assertFalse(innerPortrait.usePadTwoPane)

        // Inner screen landscape (826x733) -> UnfoldedLandscape (Pad mode)
        assertEquals(
            MobileFormMode.UnfoldedLandscape,
            resolveMobileFormMode(widthDp = 826f, heightDp = 733f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.UnfoldedLandscape,
            resolveMobileFormMode(widthDp = 826f, heightDp = 733f, hasFoldingFeature = false),
        )
        val innerLandscape = MobileFormPosture(
            mode = resolveMobileFormMode(826f, 733f, true),
            windowWidthDp = 826f,
            windowHeightDp = 733f,
            isLandscape = true,
        )
        assertTrue(innerLandscape.isUnfolded)
        assertTrue(innerLandscape.isUnfoldedLandscape)
        assertFalse(innerLandscape.isCompactPhoneLandscape)
        assertTrue(innerLandscape.usePadTwoPane)
    }

    @Test
    fun highDisplayScaling13xPreservesUnfoldedClassificationAndGuardsPadTwoPane() {
        // Xiaomi 18 Fold at 1.3x HyperOS display zoom: ~564x635 (portrait) and ~635x564 (landscape)
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(widthDp = 564f, heightDp = 635f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(widthDp = 564f, heightDp = 635f, hasFoldingFeature = false),
        )

        val scaledLandscapeMode = resolveMobileFormMode(widthDp = 635f, heightDp = 564f, hasFoldingFeature = true)
        assertEquals(MobileFormMode.UnfoldedLandscape, scaledLandscapeMode)
        assertEquals(
            MobileFormMode.UnfoldedLandscape,
            resolveMobileFormMode(widthDp = 635f, heightDp = 564f, hasFoldingFeature = false),
        )
        // Below PAD_TWO_PANE_MIN_WIDTH_DP (740dp): stays UnfoldedLandscape without enabling 2-pane cramming
        val scaledLandscapePosture = MobileFormPosture(
            mode = scaledLandscapeMode,
            windowWidthDp = 635f,
            windowHeightDp = 564f,
            isLandscape = true,
        )
        assertTrue(scaledLandscapePosture.isUnfoldedLandscape)
        assertFalse(scaledLandscapePosture.isCompactPhoneLandscape)
        assertFalse(scaledLandscapePosture.usePadTwoPane)
    }

    @Test
    fun zFoldFlipSplitScreenAndTabletsClassifyCorrectly() {
        // Z Fold with 1.3x display zoom: short side ~515dp requires FoldingFeature to stay unfolded
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(widthDp = 515f, heightDp = 620f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.UnfoldedLandscape,
            resolveMobileFormMode(widthDp = 620f, heightDp = 515f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(widthDp = 515f, heightDp = 620f, hasFoldingFeature = false),
        )

        // Clamshell Flip phone (has fold crease, but short side 412dp < 500dp) -> always FoldedPhone
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(widthDp = 412f, heightDp = 915f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(widthDp = 915f, heightDp = 412f, hasFoldingFeature = true),
        )

        // Multi-window split narrow pane on unfolded inner display (408x733) -> FoldedPhone
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(widthDp = 408f, heightDp = 733f, hasFoldingFeature = false),
        )
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(widthDp = 408f, heightDp = 733f, hasFoldingFeature = true),
        )

        // Standard tablets without folding feature
        assertEquals(
            MobileFormMode.UnfoldedLandscape,
            resolveMobileFormMode(widthDp = 1280f, heightDp = 800f, hasFoldingFeature = false),
        )
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(widthDp = 800f, heightDp = 1280f, hasFoldingFeature = false),
        )
    }

    @Test
    fun squareThresholdAndInvalidInputsAreHandledSafely() {
        // Exact square inner display defaults to portrait (widthDp > heightDp is false)
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(widthDp = 700f, heightDp = 700f, hasFoldingFeature = false),
        )

        // Exact short-side thresholds
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(499.9f, 700f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(500f, 700f, hasFoldingFeature = true),
        )
        assertEquals(
            MobileFormMode.FoldedPhone,
            resolveMobileFormMode(539.9f, 700f, hasFoldingFeature = false),
        )
        assertEquals(
            MobileFormMode.UnfoldedPortrait,
            resolveMobileFormMode(540f, 700f, hasFoldingFeature = false),
        )

        // Zero, negative, NaN, and infinite dimensions always fall back safely to FoldedPhone
        val invalidInputs = listOf(
            0f to 800f,
            800f to 0f,
            -390f to 844f,
            844f to -390f,
            Float.NaN to 800f,
            800f to Float.NaN,
            Float.POSITIVE_INFINITY to 800f,
            800f to Float.NEGATIVE_INFINITY,
        )
        for ((w, h) in invalidInputs) {
            assertEquals(
                "Expected FoldedPhone for ($w, $h)",
                MobileFormMode.FoldedPhone,
                resolveMobileFormMode(w, h, hasFoldingFeature = true),
            )
            assertEquals(
                "Expected FoldedPhone for ($w, $h)",
                MobileFormMode.FoldedPhone,
                resolveMobileFormMode(w, h, hasFoldingFeature = false),
            )
        }
    }

    @Test
    fun resolveModalPresentationCoversAllSixCombinations() {
        val folded = MobileFormPosture(mode = MobileFormMode.FoldedPhone, windowWidthDp = 390f, windowHeightDp = 844f)
        val portrait = MobileFormPosture(mode = MobileFormMode.UnfoldedPortrait, windowWidthDp = 733f, windowHeightDp = 826f)
        val landscape = MobileFormPosture(
            mode = MobileFormMode.UnfoldedLandscape,
            windowWidthDp = 826f,
            windowHeightDp = 733f,
            isLandscape = true,
        )

        assertEquals(ModalPresentation.PhoneBottomSheet, resolveModalPresentation(folded, darkOverlay = false))
        assertEquals(ModalPresentation.PadCenteredDialog, resolveModalPresentation(folded, darkOverlay = true))

        assertEquals(ModalPresentation.LargeBottomSheet, resolveModalPresentation(portrait, darkOverlay = false))
        assertEquals(ModalPresentation.PadCenteredDialog, resolveModalPresentation(portrait, darkOverlay = true))

        assertEquals(ModalPresentation.PadCenteredDialog, resolveModalPresentation(landscape, darkOverlay = false))
        assertEquals(ModalPresentation.PadCenteredDialog, resolveModalPresentation(landscape, darkOverlay = true))
    }

    @Test
    fun computeDesiredMacResolutionSpecCoversAllFiveScenarios() {
        // 1. Folded cover screen portrait -> 1.0x portrait
        val outerPortrait = computeDesiredMacResolutionSpec(
            formMode = MobileFormMode.FoldedPhone,
            isLandscape = false,
            laptopSplitActive = false,
            panelShortPx = 1080,
            panelLongPx = 2520,
        )
        assertEquals(MacDesiredResolutionSpec(widthPx = 1080, heightPx = 2520, scaleMultiplier = 1.0f), outerPortrait)

        // 2. Folded cover screen landscape -> 1.0x landscape (must NOT boost to 1.5x ant-sized text)
        val outerLandscape = computeDesiredMacResolutionSpec(
            formMode = MobileFormMode.FoldedPhone,
            isLandscape = true,
            laptopSplitActive = false,
            panelShortPx = 1080,
            panelLongPx = 2520,
        )
        assertEquals(MacDesiredResolutionSpec(widthPx = 2520, heightPx = 1080, scaleMultiplier = 1.0f), outerLandscape)

        // 3. Unfolded inner portrait fullscreen -> 1.0x portrait
        val innerPortrait = computeDesiredMacResolutionSpec(
            formMode = MobileFormMode.UnfoldedPortrait,
            isLandscape = false,
            laptopSplitActive = false,
            panelShortPx = 1672,
            panelLongPx = 2364,
        )
        assertEquals(MacDesiredResolutionSpec(widthPx = 1672, heightPx = 2364, scaleMultiplier = 1.0f), innerPortrait)

        // 4. Unfolded inner landscape Pad fullscreen -> ONLY mode requesting 1.5x crisp HiDPI landscape
        val innerLandscape = computeDesiredMacResolutionSpec(
            formMode = MobileFormMode.UnfoldedLandscape,
            isLandscape = true,
            laptopSplitActive = false,
            panelShortPx = 1672,
            panelLongPx = 2364,
        )
        assertEquals(MacDesiredResolutionSpec(widthPx = 3546, heightPx = 2508, scaleMultiplier = 1.5f), innerLandscape)

        // 5. 50/50 laptop split (from either landscape or portrait unfolded) -> 1.0x landscape
        val splitFromLand = computeDesiredMacResolutionSpec(
            formMode = MobileFormMode.UnfoldedLandscape,
            isLandscape = true,
            laptopSplitActive = true,
            panelShortPx = 1672,
            panelLongPx = 2364,
        )
        val splitFromPort = computeDesiredMacResolutionSpec(
            formMode = MobileFormMode.UnfoldedPortrait,
            isLandscape = false,
            laptopSplitActive = true,
            panelShortPx = 1672,
            panelLongPx = 2364,
        )
        assertEquals(MacDesiredResolutionSpec(widthPx = 2364, heightPx = 1672, scaleMultiplier = 1.0f), splitFromLand)
        assertEquals(MacDesiredResolutionSpec(widthPx = 2364, heightPx = 1672, scaleMultiplier = 1.0f), splitFromPort)

        // Defensive clamp for tiny/degenerate panel sizes
        val clamped = computeDesiredMacResolutionSpec(
            formMode = MobileFormMode.FoldedPhone,
            isLandscape = false,
            laptopSplitActive = false,
            panelShortPx = 100,
            panelLongPx = 50,
        )
        assertEquals(MacDesiredResolutionSpec(widthPx = 320, heightPx = 320, scaleMultiplier = 1.0f), clamped)
    }
}
