package com.seqra.mobile.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.InsertChart
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.TableChart
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDp
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.updateTransition
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.seqra.mobile.navigation.SeqraTab
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.SeqraSelectionTokens
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

enum class SeqraLiquidBarState { Expanded, Collapsed }

class SeqraLiquidBarController internal constructor(private val thresholdPx: Float) {
    var state by mutableStateOf(SeqraLiquidBarState.Expanded)
        private set
    var interactionPaused by mutableStateOf(false)
        private set

    private var accumulatedDelta = 0f

    val nestedScrollConnection = object : NestedScrollConnection {
        override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
            if (!interactionPaused && available.y != 0f) onScrollDelta(available.y)
            return Offset.Zero
        }

        override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
            if (!interactionPaused && consumed.y != 0f) onScrollDelta(consumed.y)
            return Offset.Zero
        }
    }

    private fun onScrollDelta(delta: Float) {
        if (kotlin.math.abs(delta) < 1f) return
        accumulatedDelta = if (delta < 0) {
            if (state == SeqraLiquidBarState.Expanded) accumulatedDelta - delta else 0f
        } else {
            if (state == SeqraLiquidBarState.Collapsed) accumulatedDelta + delta else 0f
        }
        if (state == SeqraLiquidBarState.Expanded && accumulatedDelta >= thresholdPx) {
            state = SeqraLiquidBarState.Collapsed
            accumulatedDelta = 0f
        } else if (state == SeqraLiquidBarState.Collapsed && delta > 0 && accumulatedDelta >= thresholdPx * .65f) {
            expand()
        }
    }

    fun expand() {
        state = SeqraLiquidBarState.Expanded
        accumulatedDelta = 0f
    }

    fun pauseInteraction(paused: Boolean) {
        interactionPaused = paused
    }
}

@Composable
fun rememberSeqraLiquidBarController(): SeqraLiquidBarController {
    val density = androidx.compose.ui.platform.LocalDensity.current
    return remember { SeqraLiquidBarController(with(density) { 36.dp.toPx() }) }
}

@Composable
fun SeqraLiquidScrollEffect(listState: LazyListState, controller: SeqraLiquidBarController) {
    LaunchedEffect(listState, controller) {
        snapshotFlow {
            listState.firstVisibleItemIndex == 0 && listState.firstVisibleItemScrollOffset == 0
        }.collect { atTop ->
            if (atTop) controller.expand()
        }
    }
}

@Composable
fun SeqraLiquidBarPauseEffect(controller: SeqraLiquidBarController, paused: Boolean) {
    androidx.compose.runtime.SideEffect { controller.pauseInteraction(paused) }
}

@Composable
fun SeqraLiquidBar(
    collapsed: Boolean,
    onCollapsedChange: (Boolean) -> Unit,
    collapsedIcon: ImageVector,
    collapsedContentDescription: String,
    modifier: Modifier = Modifier,
    expandedContent: @Composable RowScope.() -> Unit,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val transition = updateTransition(collapsed, label = "liquid-bar")
    BoxWithConstraints(modifier = modifier, contentAlignment = Alignment.CenterEnd) {
        val width by transition.animateDp(
            transitionSpec = { tween(200, easing = FastOutSlowInEasing) },
            label = "width",
        ) { if (it) dimensions.liquidBarCollapsedSize else maxWidth.coerceAtMost(dimensions.liquidBarMaxWidth) }
        val height by transition.animateDp(
            transitionSpec = { tween(200, easing = FastOutSlowInEasing) },
            label = "height",
        ) { if (it) dimensions.liquidBarCollapsedSize else dimensions.liquidBarExpandedHeight }
        val radius by transition.animateDp(
            transitionSpec = { tween(200, easing = FastOutSlowInEasing) },
            label = "corner-radius",
        ) { if (it) dimensions.liquidBarCollapsedSize / 2 else dimensions.liquidBarExpandedHeight / 2 }
        val expandedAlpha by transition.animateFloat(
            transitionSpec = { tween(120, easing = FastOutSlowInEasing) },
            label = "expanded-alpha",
        ) { if (it) 0f else 1f }
        val collapsedAlpha by transition.animateFloat(
            transitionSpec = { tween(160, delayMillis = 40, easing = FastOutSlowInEasing) },
            label = "collapsed-alpha",
        ) { if (it) 1f else 0f }
        val shape = RoundedCornerShape(radius)
        Box(
            modifier = Modifier
                .width(width)
                .height(height)
                .shadow(1.5.dp, shape)
                .clip(shape)
                .background(MaterialTheme.colorScheme.surface.copy(alpha = if (androidx.compose.foundation.isSystemInDarkTheme()) .58f else .74f))
                .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = if (androidx.compose.foundation.isSystemInDarkTheme()) .20f else .25f), shape),
            contentAlignment = Alignment.Center,
        ) {
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(5.dp)
                    .graphicsLayer { alpha = expandedAlpha },
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                verticalAlignment = Alignment.CenterVertically,
                content = expandedContent,
            )
            Box(
                modifier = Modifier
                    .size(dimensions.liquidBarCollapsedSize)
                    .graphicsLayer { alpha = collapsedAlpha }
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.primary.copy(alpha = .92f))
                    .clickable { onCollapsedChange(false) },
                contentAlignment = Alignment.Center,
            ) {
                Icon(collapsedIcon, collapsedContentDescription, tint = Color.White, modifier = Modifier.size(dimensions.liquidBarIconSize))
            }
        }
    }
}

@Composable
fun SeqraLiquidTabBar(
    current: SeqraTab,
    collapsed: Boolean = false,
    onCollapsedChange: (Boolean) -> Unit = {},
    onSelect: (SeqraTab) -> Unit,
    modifier: Modifier = Modifier,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    SeqraLiquidBar(
        collapsed = collapsed,
        onCollapsedChange = onCollapsedChange,
        collapsedIcon = current.icon,
        collapsedContentDescription = current.title,
        modifier = modifier,
    ) {
        SeqraTab.entries.forEach { tab ->
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(dimensions.liquidBarItemHeight)
                    .clip(RoundedCornerShape(23.dp))
                    .background(if (tab == current) MaterialTheme.colorScheme.primary else Color.Transparent)
                    .clickable { onSelect(tab) },
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(tab.icon, contentDescription = tab.title, modifier = Modifier.size(dimensions.liquidBarIconSize), tint = if (tab == current) Color.White else SeqraColors.tabInactive)
                    Text(tab.title, style = MaterialTheme.typography.labelSmall, color = if (tab == current) Color.White else SeqraColors.tabInactive)
                }
            }
        }
    }
}

@Composable
fun SeqraSummaryActionBar(
    collapsed: Boolean,
    onCollapsedChange: (Boolean) -> Unit,
    onCopyReport: () -> Unit,
    onCopyTable: () -> Unit,
    modifier: Modifier = Modifier,
) {
    SeqraLiquidBar(
        collapsed = collapsed,
        onCollapsedChange = onCollapsedChange,
        collapsedIcon = Icons.Filled.InsertChart,
        collapsedContentDescription = "展开总结操作",
        modifier = modifier,
    ) {
        SeqraLiquidActionItem(
            text = "复制汇报文本",
            onClick = onCopyReport,
            icon = Icons.Filled.ContentCopy,
            modifier = Modifier.weight(1f),
        )
        SeqraLiquidActionItem(
            text = "复制表格",
            onClick = onCopyTable,
            icon = Icons.Filled.TableChart,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
fun SeqraLiquidActionItem(
    text: String,
    icon: ImageVector,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    Row(
        modifier = modifier
            .fillMaxHeight()
            .clip(RoundedCornerShape(23.dp))
            .background(if (pressed) MaterialTheme.colorScheme.onSurface.copy(alpha = .06f) else Color.Transparent)
            .clickable(enabled = enabled, interactionSource = interactionSource, indication = null, onClick = onClick)
            .padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp), tint = MaterialTheme.colorScheme.primary)
        Spacer(Modifier.width(6.dp))
        Text(text, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurface, maxLines = 1)
    }
}

@Composable
fun SeqraCircleIconButton(
    icon: ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    selected: Boolean = false,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    Box(
        modifier = Modifier
            .size(dimensions.iconButtonTouchSize)
            .clickable(enabled = enabled, interactionSource = interactionSource, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(dimensions.iconButtonVisualSize)
                .graphicsLayer { scaleX = if (pressed) SeqraSelectionTokens.pressedScale else 1f; scaleY = if (pressed) SeqraSelectionTokens.pressedScale else 1f; alpha = if (enabled) 1f else SeqraSelectionTokens.disabledAlpha }
                .clip(CircleShape)
                .background(
                    if (selected) MaterialTheme.colorScheme.primary.copy(alpha = if (pressed) SeqraSelectionTokens.selectedPressedSurfaceAlpha else SeqraSelectionTokens.selectedSurfaceAlpha)
                    else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = if (pressed) .62f else .84f),
                )
                .border(
                    width = 1.dp,
                    color = if (selected) MaterialTheme.colorScheme.primary.copy(alpha = SeqraSelectionTokens.selectedBorderAlpha) else MaterialTheme.colorScheme.outline.copy(alpha = .28f),
                    shape = CircleShape,
                ),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = contentDescription, modifier = Modifier.size(dimensions.iconButtonVisualSize * .48f), tint = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface)
        }
    }
}

/**
 * The square-glass action used by the Dashboard and Todo headers.  It keeps the
 * iOS-style visible control substantial while its outer box preserves a 48dp+
 * touch target.
 */
@Composable
fun SeqraHeaderIconButton(
    icon: ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    modifier: Modifier = Modifier,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val visualSize = if (dimensions.iconButtonVisualSize <= 32.dp) 44.dp else 48.dp
    val shape = RoundedCornerShape(18.dp)
    Box(
        modifier = modifier
            .size(dimensions.iconButtonTouchSize)
            .clickable(enabled = enabled, interactionSource = interactionSource, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(visualSize)
                .graphicsLayer {
                    val scale = if (pressed) SeqraSelectionTokens.pressedScale else 1f
                    scaleX = scale
                    scaleY = scale
                    alpha = if (enabled) 1f else SeqraSelectionTokens.disabledAlpha
                }
                .clip(shape)
                .background(MaterialTheme.colorScheme.surface.copy(alpha = .74f))
                .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = .34f), shape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                icon,
                contentDescription = contentDescription,
                modifier = Modifier.size(24.dp),
                tint = MaterialTheme.colorScheme.onSurface,
            )
        }
    }
}

/** Fixed-size pill reserved for page header actions. */
@Composable
fun SeqraHeaderActionButton(
    icon: ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    text: String? = null,
    enabled: Boolean = true,
    modifier: Modifier = Modifier,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val shape = RoundedCornerShape(SeqraRadius.pill)
    val headerWidth = if (text == null) 72.dp else 96.dp
    Box(
        modifier = modifier
            .width(headerWidth)
            .heightIn(min = 48.dp)
            .clickable(enabled = enabled, interactionSource = interactionSource, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier
                .width(headerWidth)
                .height(dimensions.liquidBarItemHeight)
                .graphicsLayer {
                    val scale = if (pressed) SeqraSelectionTokens.pressedScale else 1f
                    scaleX = scale
                    scaleY = scale
                    alpha = if (enabled) 1f else SeqraSelectionTokens.disabledAlpha
                }
                .clip(shape)
                .background(MaterialTheme.colorScheme.primary.copy(alpha = if (pressed) .82f else 1f))
                .padding(horizontal = dimensions.capsuleHorizontalPadding),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, contentDescription = contentDescription, modifier = Modifier.size(dimensions.liquidBarIconSize), tint = Color.White)
            if (text != null) {
                Spacer(Modifier.width(5.dp))
                Text(text, style = MaterialTheme.typography.labelSmall, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
fun SeqraCapsuleButton(
    text: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    selected: Boolean = false,
    icon: ImageVector? = null,
    compact: Boolean = false,
    accentColor: Color? = null,
    fillVisualWidth: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val horizontalPad = if (compact) dimensions.capsuleHorizontalPadding - 2.dp else dimensions.capsuleHorizontalPadding
    val verticalPad = if (compact) 2.dp else 4.dp
    val textStyle = if (compact) MaterialTheme.typography.labelSmall else MaterialTheme.typography.labelMedium
    val iconSize = if (compact) dimensions.capsuleIconSize - 2.dp else dimensions.capsuleIconSize
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val accent = accentColor ?: if (selected) MaterialTheme.colorScheme.primary else null
    Box(
        modifier = modifier
            .heightIn(min = dimensions.buttonMinTouchHeight)
            .clickable(enabled = enabled, interactionSource = interactionSource, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier
                .then(if (fillVisualWidth) Modifier.fillMaxWidth() else Modifier)
                .heightIn(min = dimensions.capsuleVisualHeight)
                .graphicsLayer { scaleX = if (pressed) SeqraSelectionTokens.pressedScale else 1f; scaleY = if (pressed) SeqraSelectionTokens.pressedScale else 1f; alpha = if (enabled) 1f else SeqraSelectionTokens.disabledAlpha }
                .clip(SeqraRadius.pill.shape)
                .background(
                    if (accent != null) accent.copy(alpha = if (pressed) SeqraSelectionTokens.selectedPressedSurfaceAlpha else SeqraSelectionTokens.selectedSurfaceAlpha)
                    else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = if (pressed) .62f else .78f),
                )
                .border(
                    width = 1.dp,
                    color = if (accent != null) accent.copy(alpha = SeqraSelectionTokens.selectedBorderAlpha) else MaterialTheme.colorScheme.outline.copy(alpha = .28f),
                    shape = SeqraRadius.pill.shape,
                )
                .padding(horizontal = horizontalPad, vertical = verticalPad),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
        if (icon != null) Icon(icon, contentDescription = null, modifier = Modifier.size(iconSize), tint = accent ?: MaterialTheme.colorScheme.secondary)
        Text(text, style = textStyle, color = accent ?: MaterialTheme.colorScheme.onSurface)
        }
    }
}

@Composable
fun SeqraSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    onClear: (() -> Unit)? = null,
    onImeAction: (() -> Unit)? = null,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val shape = RoundedCornerShape(14.dp)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { onImeAction?.invoke() }),
        modifier = modifier
            .clip(shape)
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = .72f))
            .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = .28f), shape)
            .heightIn(min = dimensions.buttonMinTouchHeight)
            .padding(horizontal = dimensions.searchFieldHorizontalPadding, vertical = dimensions.searchFieldVerticalPadding),
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = MaterialTheme.colorScheme.onSurface),
        decorationBox = { innerTextField ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Filled.Search, contentDescription = "搜索", modifier = Modifier.size(18.dp), tint = MaterialTheme.colorScheme.secondary)
                Spacer(Modifier.width(8.dp))
                Box(Modifier.weight(1f)) {
                    if (value.isBlank()) Text(placeholder, color = MaterialTheme.colorScheme.secondary)
                    innerTextField()
                }
                if (onClear != null && value.isNotBlank()) {
                    Box(
                        modifier = Modifier.size(48.dp).clickable(onClick = onClear),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Filled.Close, contentDescription = "清除", modifier = Modifier.size(18.dp), tint = MaterialTheme.colorScheme.secondary)
                    }
                }
            }
        },
    )
}

@Composable
fun SeqraFormTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    enabled: Boolean = true,
    readOnly: Boolean = false,
    singleLine: Boolean = true,
    minLines: Int = 1,
    maxLines: Int = if (singleLine) 1 else Int.MAX_VALUE,
    showLabel: Boolean = true,
    textAlign: TextAlign = TextAlign.Start,
    inputTextStyle: TextStyle? = null,
    trailingContent: (@Composable () -> Unit)? = null,
) {
    val shape = RoundedCornerShape(14.dp)
    val resolvedTextStyle = inputTextStyle ?: MaterialTheme.typography.bodyLarge
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        enabled = enabled,
        readOnly = readOnly,
        singleLine = singleLine,
        minLines = minLines,
        maxLines = maxLines,
        modifier = modifier
            .heightIn(min = 48.dp)
            .clip(shape)
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = if (enabled) .72f else .40f))
            .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = if (enabled) .24f else .14f), shape)
            .padding(horizontal = 14.dp, vertical = 9.dp),
        textStyle = resolvedTextStyle.copy(color = MaterialTheme.colorScheme.onSurface, textAlign = textAlign),
        decorationBox = { innerTextField ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    if (showLabel && label.isNotBlank()) {
                        Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.secondary)
                    }
                    Box {
                        if (value.isBlank() && !placeholder.isNullOrBlank()) {
                            Text(placeholder, color = MaterialTheme.colorScheme.secondary, style = resolvedTextStyle.copy(color = MaterialTheme.colorScheme.secondary, textAlign = textAlign), modifier = Modifier.fillMaxWidth())
                        }
                        innerTextField()
                    }
                }
                trailingContent?.invoke()
            }
        },
    )
}

@Composable
fun SeqraFormActionButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    selected: Boolean = false,
    destructive: Boolean = false,
    textAlign: TextAlign = TextAlign.Center,
) {
    val shape = RoundedCornerShape(14.dp)
    Box(
        modifier = modifier
            .heightIn(min = LocalSeqraResponsiveDimensions.current.buttonMinTouchHeight)
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = LocalSeqraResponsiveDimensions.current.buttonVisualHeight)
                .clip(shape)
                .background(
                    when {
                        selected -> MaterialTheme.colorScheme.primary
                        destructive -> MaterialTheme.colorScheme.error.copy(alpha = .10f)
                        else -> MaterialTheme.colorScheme.surfaceVariant.copy(alpha = .72f)
                    },
                )
                .border(1.dp, if (destructive) MaterialTheme.colorScheme.error.copy(alpha = .28f) else MaterialTheme.colorScheme.outline.copy(alpha = .22f), shape)
                .padding(horizontal = 14.dp, vertical = 6.dp),
            horizontalArrangement = if (textAlign == TextAlign.End) Arrangement.End else Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text,
                style = MaterialTheme.typography.labelMedium,
                color = when {
                    selected -> Color.White
                    destructive -> MaterialTheme.colorScheme.error
                    else -> MaterialTheme.colorScheme.onSurface
                },
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                textAlign = textAlign,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
fun SeqraDateBar(
    label: String,
    onPrevious: () -> Unit,
    onToday: () -> Unit,
    onNext: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    SeqraSurface(
        modifier = modifier.heightIn(min = dimensions.dateBarHeight),
        shape = RoundedCornerShape(14.dp),
        cardBackground = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = .72f),
        shadow = 0.dp,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SeqraCircleIconButton(Icons.Filled.ChevronLeft, "前一天", onPrevious)
            Text(
                label,
                modifier = Modifier.weight(1f).clickable(onClick = onToday),
                style = if (dimensions.buttonVisualHeight <= 34.dp) MaterialTheme.typography.titleSmall else MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onSurface,
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
            SeqraCircleIconButton(Icons.Filled.ChevronRight, "后一天", onNext)
        }
    }
}

@Composable
fun <T> SeqraSegmentedControl(
    items: List<T>,
    selected: T,
    label: (T) -> String,
    onSelected: (T) -> Unit,
    modifier: Modifier = Modifier,
    equalWeightItems: Boolean = true,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(dimensions.segmentedControlHeight)
            .clip(SeqraRadius.pill.shape)
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = .62f))
            .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = .24f), SeqraRadius.pill.shape)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        items.forEach { item ->
            SeqraLiquidSegmentItem(
                label(item),
                { onSelected(item) },
                selected = item == selected,
                modifier = if (equalWeightItems) Modifier.weight(1f) else Modifier,
            )
        }
    }
}

@Composable
private fun SeqraLiquidSegmentItem(
    text: String,
    onClick: () -> Unit,
    selected: Boolean,
    modifier: Modifier = Modifier,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    Box(
        modifier = modifier
            .heightIn(min = dimensions.buttonMinTouchHeight)
            .clickable(enabled = true, interactionSource = interactionSource, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(dimensions.liquidBarItemHeight)
                .clip(RoundedCornerShape(23.dp))
                .background(
                    if (selected) MaterialTheme.colorScheme.primary.copy(alpha = if (pressed) .82f else 1f)
                    else Color.Transparent,
                )
                .padding(horizontal = dimensions.capsuleHorizontalPadding),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text,
                style = MaterialTheme.typography.labelSmall,
                color = if (selected) Color.White else SeqraColors.tabInactive,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
fun SeqraCompactPopover(
    expanded: Boolean,
    onDismiss: () -> Unit,
    anchorBounds: IntRect? = null,
    offset: IntOffset = IntOffset.Zero,
    content: @Composable ColumnScope.() -> Unit,
) {
    if (!expanded) return
    val density = androidx.compose.ui.platform.LocalDensity.current
    val positionProvider = anchorBounds?.let { bounds ->
        remember(bounds, density) {
            object : PopupPositionProvider {
                override fun calculatePosition(
                    anchorBounds: IntRect,
                    windowSize: IntSize,
                    layoutDirection: LayoutDirection,
                    popupContentSize: IntSize,
                ): IntOffset {
                    val spacing = with(density) { 6.dp.roundToPx() }
                    val x = (bounds.right - popupContentSize.width)
                        .coerceIn(0, (windowSize.width - popupContentSize.width).coerceAtLeast(0))
                    val y = (bounds.bottom + spacing)
                        .coerceIn(0, (windowSize.height - popupContentSize.height).coerceAtLeast(0))
                    return IntOffset(x, y)
                }
            }
        }
    }
    if (positionProvider != null) {
        Popup(popupPositionProvider = positionProvider, onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
            SeqraPopoverSurface(content)
        }
    } else {
        Popup(offset = offset, onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
            SeqraPopoverSurface(content)
        }
    }
}

@Composable
private fun SeqraPopoverSurface(content: @Composable ColumnScope.() -> Unit) {
        Column(
            modifier = Modifier
                .shadow(4.dp, RoundedCornerShape(14.dp))
                .clip(RoundedCornerShape(14.dp))
                .background(MaterialTheme.colorScheme.surface)
                .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = .28f), RoundedCornerShape(14.dp))
                .padding(6.dp),
            content = content,
        )
}

@Composable
fun SeqraEmptyState(icon: ImageVector, title: String, message: String, modifier: Modifier = Modifier) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val compact = dimensions.buttonVisualHeight <= 34.dp
    Column(modifier.fillMaxSize().padding(if (compact) dimensions.cardPadding else SeqraSpacing.xl), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Box(Modifier.size(if (compact) 56.dp else 72.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary.copy(alpha = .10f)), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = title, modifier = Modifier.size(if (compact) 30.dp else 40.dp), tint = MaterialTheme.colorScheme.primary)
        }
        Spacer(Modifier.height(if (compact) dimensions.itemSpacing else SeqraSpacing.sm))
        Text(title, style = if (compact) MaterialTheme.typography.titleSmall else MaterialTheme.typography.titleMedium, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        Text(message, color = MaterialTheme.colorScheme.secondary, style = if (compact) MaterialTheme.typography.bodySmall else MaterialTheme.typography.bodyMedium, textAlign = androidx.compose.ui.text.style.TextAlign.Center, maxLines = 3, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

@Composable
fun SeqraSwitch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    contentDescription: String? = null,
) {
    val trackColor = if (checked) SeqraColors.success else MaterialTheme.colorScheme.outline.copy(alpha = .34f)
    Box(
        modifier = modifier
            .width(64.dp)
            .heightIn(min = 48.dp)
            .clickable(enabled = enabled) { onCheckedChange(!checked) },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .width(56.dp)
                .height(32.dp)
                .clip(RoundedCornerShape(999.dp))
                .background(trackColor.copy(alpha = if (checked) .95f else .58f))
                .border(1.dp, trackColor.copy(alpha = .54f), RoundedCornerShape(999.dp)),
        ) {
            Box(
                modifier = Modifier
                    .align(if (checked) Alignment.CenterEnd else Alignment.CenterStart)
                    .padding(horizontal = 3.dp)
                    .size(26.dp)
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.surface),
            )
        }
    }
}

@Composable
fun SeqraSurface(
    modifier: Modifier = Modifier,
    shape: RoundedCornerShape = RoundedCornerShape(SeqraRadius.lg),
    cardBackground: Color = MaterialTheme.colorScheme.surface,
    noteWash: Color? = null,
    stroke: Color = MaterialTheme.colorScheme.outline.copy(alpha = .30f),
    shadow: Dp = 2.dp,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    Box(
        modifier = modifier
            .shadow(shadow, shape)
            .clip(shape)
            .background(cardBackground)
            .then(if (noteWash != null) Modifier.background(noteWash.copy(alpha = .50f)) else Modifier)
            .border(1.dp, stroke, shape)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier),
        content = { content() },
    )
}

enum class SeqraSwipeActionType {
    DELETE,
    REMOVE_FROM_TODAY,
    NONE,
}

/**
 * iOS-style reveal action: the action is a fixed layer behind the card while
 * only the card translates left. It never takes width from the card's layout.
 */
@Composable
fun SeqraSwipeActionCard(
    actionType: SeqraSwipeActionType,
    onAction: () -> Unit,
    modifier: Modifier = Modifier,
    actionHeight: Dp = 132.dp,
    content: @Composable () -> Unit,
) {
    if (actionType == SeqraSwipeActionType.NONE) {
        Box(modifier = modifier) { content() }
        return
    }

    val density = LocalDensity.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val revealPx = with(density) { (116.dp + 12.dp).toPx() }
    val offset = remember(actionType) { Animatable(0f) }
    val progress = (-offset.value / revealPx).coerceIn(0f, 1f)
    val label = if (actionType == SeqraSwipeActionType.DELETE) "删除" else "移除"

    Box(
        modifier = modifier.fillMaxWidth(),
        contentAlignment = Alignment.CenterEnd,
    ) {
        SeqraSwipeActionBlock(
            label = label,
            modifier = Modifier
                .width(116.dp)
                .height(actionHeight)
                .graphicsLayer {
                    alpha = .35f + progress * .65f
                    scaleX = .92f + progress * .08f
                    scaleY = .92f + progress * .08f
                },
            onClick = onAction,
        )
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .offset { IntOffset(offset.value.roundToInt(), 0) }
                .pointerInput(actionType) {
                    detectHorizontalDragGestures(
                        onDragStart = { scope.launch { offset.stop() } },
                        onHorizontalDrag = { change, dragAmount ->
                            change.consume()
                            scope.launch { offset.snapTo((offset.value + dragAmount).coerceIn(-revealPx, 0f)) }
                        },
                        onDragEnd = {
                            scope.launch {
                                offset.animateTo(
                                    if (offset.value <= -revealPx * .45f) -revealPx else 0f,
                                    animationSpec = spring(stiffness = Spring.StiffnessMediumLow, dampingRatio = Spring.DampingRatioMediumBouncy),
                                )
                            }
                        },
                        onDragCancel = {
                            scope.launch {
                                offset.animateTo(0f, animationSpec = spring(stiffness = Spring.StiffnessMediumLow, dampingRatio = Spring.DampingRatioMediumBouncy))
                            }
                        },
                    )
                },
        ) { content() }
    }
}

@Composable
private fun SeqraSwipeActionBlock(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(22.dp)
    Box(
        modifier = modifier
            .clip(shape)
            .background(SeqraColors.danger.copy(alpha = .92f))
            .border(1.dp, SeqraColors.danger.copy(alpha = .72f), shape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Icon(Icons.Filled.DeleteOutline, contentDescription = label, modifier = Modifier.size(28.dp), tint = Color.White)
            Spacer(Modifier.height(8.dp))
            Text(label, color = Color.White, style = MaterialTheme.typography.labelMedium, fontWeight = androidx.compose.ui.text.font.FontWeight.Bold)
        }
    }
}

private val Dp.shape: RoundedCornerShape get() = RoundedCornerShape(this)
