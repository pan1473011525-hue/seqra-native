package com.seqra.mobile.ui.theme

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

enum class SeqraWindowWidthClass { Compact, Medium, Expanded }

@Immutable
data class SeqraWindowInfo(
    val widthClass: SeqraWindowWidthClass,
    val heightDp: Int,
    val availableWidthDp: Int,
) {
    val isCompact: Boolean get() = widthClass == SeqraWindowWidthClass.Compact
    val isTabletLike: Boolean get() = widthClass != SeqraWindowWidthClass.Compact
    val isLandscape: Boolean get() = availableWidthDp > heightDp
}

val LocalSeqraWindowInfo = compositionLocalOf {
    SeqraWindowInfo(SeqraWindowWidthClass.Compact, 0, 0)
}

@Immutable
data class SeqraResponsiveDimensions(
    val screenHorizontalPadding: Dp,
    val screenTopPadding: Dp,
    val sectionSpacing: Dp,
    val itemSpacing: Dp,
    val cardPadding: Dp,
    val cardCornerRadius: Dp,
    val buttonVisualHeight: Dp,
    val buttonMinTouchHeight: Dp,
    val iconButtonVisualSize: Dp,
    val iconButtonTouchSize: Dp,
    val liquidBarExpandedHeight: Dp,
    val liquidBarCollapsedSize: Dp,
    val liquidBarItemHeight: Dp,
    val liquidBarIconSize: Dp,
    val liquidBarMaxWidth: Dp,
    val contentMaxWidth: Dp,
    val formMaxWidth: Dp,
    val popoverMaxWidth: Dp,
    val dialogMaxWidth: Dp,
    val capsuleVisualHeight: Dp,
    val capsuleHorizontalPadding: Dp,
    val capsuleIconSize: Dp,
    val segmentedControlHeight: Dp,
    val statusPillHorizontalPadding: Dp,
    val searchFieldHorizontalPadding: Dp,
    val searchFieldVerticalPadding: Dp,
    val dateBarHeight: Dp,
)

val LocalSeqraResponsiveDimensions = compositionLocalOf {
    SeqraResponsiveDimensions(
        12.dp, 12.dp, 12.dp, 8.dp, 12.dp, 14.dp,
        36.dp, 48.dp, 32.dp, 48.dp,
        50.dp, 50.dp, 40.dp, 17.dp, 360.dp,
        720.dp, 560.dp, 280.dp, 480.dp,
        32.dp, 10.dp, 14.dp, 48.dp, 10.dp, 12.dp, 10.dp, 48.dp,
    )
}

@Composable
fun rememberSeqraWindowInfo(): SeqraWindowInfo {
    val configuration = LocalConfiguration.current
    return remember(configuration.screenWidthDp, configuration.screenHeightDp) {
        val width = configuration.screenWidthDp
        val widthClass = seqraWindowWidthClassFor(width)
        SeqraWindowInfo(widthClass, configuration.screenHeightDp, width)
    }
}

fun seqraWindowWidthClassFor(widthDp: Int): SeqraWindowWidthClass = when {
    widthDp < 600 -> SeqraWindowWidthClass.Compact
    widthDp < 840 -> SeqraWindowWidthClass.Medium
    else -> SeqraWindowWidthClass.Expanded
}

@Composable
fun rememberSeqraResponsiveDimensions(info: SeqraWindowInfo = LocalSeqraWindowInfo.current): SeqraResponsiveDimensions = remember(info.widthClass) {
    seqraResponsiveDimensionsFor(info.widthClass)
}

fun seqraResponsiveDimensionsFor(widthClass: SeqraWindowWidthClass): SeqraResponsiveDimensions = when (widthClass) {
        SeqraWindowWidthClass.Compact -> SeqraResponsiveDimensions(
            screenHorizontalPadding = 12.dp,
            screenTopPadding = 8.dp,
            sectionSpacing = 12.dp,
            itemSpacing = 8.dp,
            cardPadding = 12.dp,
            cardCornerRadius = 14.dp,
            buttonVisualHeight = 34.dp,
            buttonMinTouchHeight = 48.dp,
            iconButtonVisualSize = 32.dp,
            iconButtonTouchSize = 48.dp,
            liquidBarExpandedHeight = 50.dp,
            liquidBarCollapsedSize = 50.dp,
            liquidBarItemHeight = 40.dp,
            liquidBarIconSize = 16.dp,
            liquidBarMaxWidth = 320.dp,
            contentMaxWidth = 720.dp,
            formMaxWidth = 560.dp,
            popoverMaxWidth = 280.dp,
            dialogMaxWidth = 480.dp,
            capsuleVisualHeight = 32.dp,
            capsuleHorizontalPadding = 10.dp,
            capsuleIconSize = 14.dp,
            segmentedControlHeight = 48.dp,
            statusPillHorizontalPadding = 10.dp,
            searchFieldHorizontalPadding = 12.dp,
            searchFieldVerticalPadding = 10.dp,
            dateBarHeight = 48.dp,
        )
        SeqraWindowWidthClass.Medium -> SeqraResponsiveDimensions(
            screenHorizontalPadding = 20.dp,
            screenTopPadding = 12.dp,
            sectionSpacing = 16.dp,
            itemSpacing = 12.dp,
            cardPadding = 16.dp,
            cardCornerRadius = 16.dp,
            buttonVisualHeight = 38.dp,
            buttonMinTouchHeight = 48.dp,
            iconButtonVisualSize = 34.dp,
            iconButtonTouchSize = 52.dp,
            liquidBarExpandedHeight = 54.dp,
            liquidBarCollapsedSize = 52.dp,
            liquidBarItemHeight = 44.dp,
            liquidBarIconSize = 18.dp,
            liquidBarMaxWidth = 500.dp,
            contentMaxWidth = 800.dp,
            formMaxWidth = 620.dp,
            popoverMaxWidth = 320.dp,
            dialogMaxWidth = 560.dp,
            capsuleVisualHeight = 36.dp,
            capsuleHorizontalPadding = 14.dp,
            capsuleIconSize = 16.dp,
            segmentedControlHeight = 52.dp,
            statusPillHorizontalPadding = 14.dp,
            searchFieldHorizontalPadding = 14.dp,
            searchFieldVerticalPadding = 12.dp,
            dateBarHeight = 52.dp,
        )
        SeqraWindowWidthClass.Expanded -> SeqraResponsiveDimensions(
            screenHorizontalPadding = 24.dp,
            screenTopPadding = 12.dp,
            sectionSpacing = 20.dp,
            itemSpacing = 12.dp,
            cardPadding = 20.dp,
            cardCornerRadius = 16.dp,
            buttonVisualHeight = 42.dp,
            buttonMinTouchHeight = 48.dp,
            iconButtonVisualSize = 36.dp,
            iconButtonTouchSize = 52.dp,
            liquidBarExpandedHeight = 56.dp,
            liquidBarCollapsedSize = 54.dp,
            liquidBarItemHeight = 46.dp,
            liquidBarIconSize = 18.dp,
            liquidBarMaxWidth = 560.dp,
            contentMaxWidth = 920.dp,
            formMaxWidth = 680.dp,
            popoverMaxWidth = 360.dp,
            dialogMaxWidth = 640.dp,
            capsuleVisualHeight = 36.dp,
            capsuleHorizontalPadding = 16.dp,
            capsuleIconSize = 18.dp,
            segmentedControlHeight = 52.dp,
            statusPillHorizontalPadding = 16.dp,
            searchFieldHorizontalPadding = 16.dp,
            searchFieldVerticalPadding = 12.dp,
            dateBarHeight = 52.dp,
        )
}

@Composable
fun SeqraResponsiveRoot(content: @Composable () -> Unit) {
    val info = rememberSeqraWindowInfo()
    val dimensions = rememberSeqraResponsiveDimensions(info)
    CompositionLocalProvider(
        LocalSeqraWindowInfo provides info,
        LocalSeqraResponsiveDimensions provides dimensions,
        content = content,
    )
}

@Composable
fun SeqraResponsiveContent(
    modifier: Modifier = Modifier,
    maxWidth: Dp = LocalSeqraResponsiveDimensions.current.contentMaxWidth,
    content: @Composable () -> Unit,
) {
    Box(modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
        Box(Modifier.fillMaxWidth().widthIn(max = maxWidth), content = { content() })
    }
}
