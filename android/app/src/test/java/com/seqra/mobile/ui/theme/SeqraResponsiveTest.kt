package com.seqra.mobile.ui.theme

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import androidx.compose.ui.unit.dp

class SeqraResponsiveTest {
    @Test fun width360IsCompact() = assertEquals(SeqraWindowWidthClass.Compact, seqraWindowWidthClassFor(360))
    @Test fun width393IsCompact() = assertEquals(SeqraWindowWidthClass.Compact, seqraWindowWidthClassFor(393))
    @Test fun width599IsCompact() = assertEquals(SeqraWindowWidthClass.Compact, seqraWindowWidthClassFor(599))
    @Test fun width600IsMedium() = assertEquals(SeqraWindowWidthClass.Medium, seqraWindowWidthClassFor(600))
    @Test fun width700IsMedium() = assertEquals(SeqraWindowWidthClass.Medium, seqraWindowWidthClassFor(700))
    @Test fun width839IsMedium() = assertEquals(SeqraWindowWidthClass.Medium, seqraWindowWidthClassFor(839))
    @Test fun width840IsExpanded() = assertEquals(SeqraWindowWidthClass.Expanded, seqraWindowWidthClassFor(840))
    @Test fun width1280IsExpanded() = assertEquals(SeqraWindowWidthClass.Expanded, seqraWindowWidthClassFor(1280))
    @Test fun compactPaddingIsSmallerThanExpanded() = assertTrue(seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Compact).screenHorizontalPadding < seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Expanded).screenHorizontalPadding)
    @Test fun compactVisualButtonIsSmallerThanExpanded() = assertTrue(seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Compact).buttonVisualHeight < seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Expanded).buttonVisualHeight)
    @Test fun allTouchTargetsMeet48dp() = SeqraWindowWidthClass.entries.forEach { assertTrue(seqraResponsiveDimensionsFor(it).buttonMinTouchHeight >= 48.dp) }
    @Test fun iconTouchTargetMeets48dp() = SeqraWindowWidthClass.entries.forEach { assertTrue(seqraResponsiveDimensionsFor(it).iconButtonTouchSize >= 48.dp) }
    @Test fun compactLiquidBarIsBounded() = assertTrue(seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Compact).liquidBarMaxWidth <= 420.dp)
    @Test fun expandedContentHasMaxWidth() = assertTrue(seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Expanded).contentMaxWidth < 1000.dp)
    @Test fun dialogWidthIsBounded() = SeqraWindowWidthClass.entries.forEach { assertTrue(seqraResponsiveDimensionsFor(it).dialogMaxWidth <= 640.dp) }
    @Test fun mediumIsBetweenCompactAndExpanded() {
        val c = seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Compact)
        val m = seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Medium)
        val e = seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Expanded)
        assertTrue(c.screenHorizontalPadding <= m.screenHorizontalPadding)
        assertTrue(m.screenHorizontalPadding <= e.screenHorizontalPadding)
    }
    @Test fun compactCardPaddingIsReduced() = assertTrue(seqraResponsiveDimensionsFor(SeqraWindowWidthClass.Compact).cardPadding < 16.dp)
    @Test fun liquidBarCollapsedSizeIsNotBelowTouchTarget() = SeqraWindowWidthClass.entries.forEach { assertTrue(seqraResponsiveDimensionsFor(it).liquidBarCollapsedSize >= 48.dp) }
    @Test fun widthClassOnlyUsesWindowWidth() = assertEquals(SeqraWindowWidthClass.Expanded, seqraWindowWidthClassFor(1000))
}
