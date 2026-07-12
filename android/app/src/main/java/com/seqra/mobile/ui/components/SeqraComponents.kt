package com.seqra.mobile.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import com.seqra.mobile.navigation.SeqraTab
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
import com.seqra.mobile.ui.theme.SeqraSpacing
import kotlin.math.roundToInt

@Composable
fun SeqraLiquidTabBar(
    current: SeqraTab,
    collapsed: Boolean = false,
    onCollapsedChange: (Boolean) -> Unit = {},
    onSelect: (SeqraTab) -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = if (collapsed) CircleShape else RoundedCornerShape(29.dp)
    Row(
        modifier = modifier
            .then(if (collapsed) Modifier.width(54.dp) else Modifier.fillMaxWidth())
            .shadow(3.dp, shape)
            .clip(shape)
            .background(MaterialTheme.colorScheme.surface.copy(alpha = .94f))
            .border(BorderStroke(1.dp, SeqraColors.tabStroke), shape)
            .padding(5.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (collapsed) {
            val tab = current
            SeqraCircleIconButton(icon = tab.icon, contentDescription = tab.title, onClick = { onCollapsedChange(false) })
        } else {
            SeqraTab.entries.forEach { tab ->
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(46.dp)
                        .clip(RoundedCornerShape(23.dp))
                        .background(if (tab == current) MaterialTheme.colorScheme.primary else Color.Transparent)
                        .clickable { onSelect(tab) },
                    contentAlignment = Alignment.Center,
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Icon(tab.icon, contentDescription = tab.title, modifier = Modifier.size(18.dp), tint = if (tab == current) Color.White else SeqraColors.tabInactive)
                        Text(tab.title, style = MaterialTheme.typography.labelSmall, color = if (tab == current) Color.White else SeqraColors.tabInactive)
                    }
                }
            }
        }
    }
}

@Composable
fun SeqraCircleIconButton(icon: ImageVector, contentDescription: String, onClick: () -> Unit, enabled: Boolean = true) {
    Box(
        modifier = Modifier
            .size(42.dp)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { Icon(icon, contentDescription = contentDescription, tint = if (enabled) MaterialTheme.colorScheme.onSurface else SeqraColors.tertiaryText) }
}

@Composable
fun SeqraCapsuleButton(text: String, onClick: () -> Unit, enabled: Boolean = true, selected: Boolean = false, icon: ImageVector? = null) {
    Row(
        modifier = Modifier
            .clip(SeqraRadius.pill.shape)
            .background(if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceVariant)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) Icon(icon, contentDescription = null, modifier = Modifier.size(16.dp), tint = if (selected) Color.White else MaterialTheme.colorScheme.primary)
        Text(text, style = MaterialTheme.typography.labelMedium, color = if (selected) Color.White else MaterialTheme.colorScheme.onSurface)
    }
}

@Composable
fun SeqraSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(14.dp)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier
            .clip(shape)
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = .72f))
            .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = .28f), shape)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = MaterialTheme.colorScheme.onSurface),
        decorationBox = { innerTextField ->
            Box {
                if (value.isBlank()) Text(placeholder, color = MaterialTheme.colorScheme.secondary)
                innerTextField()
            }
        },
    )
}

@Composable
fun SeqraDateBar(
    label: String,
    onPrevious: () -> Unit,
    onToday: () -> Unit,
    onNext: () -> Unit,
    modifier: Modifier = Modifier,
) {
    SeqraSurface(
        modifier = modifier,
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
                style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onSurface,
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
            SeqraCircleIconButton(Icons.Filled.ChevronRight, "后一天", onNext)
        }
    }
}

@Composable
fun <T> SeqraSegmentedControl(items: List<T>, selected: T, label: (T) -> String, onSelected: (T) -> Unit) {
    Row(
        modifier = Modifier
            .clip(SeqraRadius.pill.shape)
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        items.forEach { item ->
            SeqraCapsuleButton(label(item), { onSelected(item) }, selected = item == selected)
        }
    }
}

@Composable
fun SeqraCompactPopover(expanded: Boolean, onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    if (!expanded) return
    Popup(onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
        Column(
            modifier = Modifier
                .shadow(8.dp, RoundedCornerShape(14.dp))
                .clip(RoundedCornerShape(14.dp))
                .background(MaterialTheme.colorScheme.surface)
                .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = .28f), RoundedCornerShape(14.dp))
                .padding(6.dp),
            content = content,
        )
    }
}

@Composable
fun SeqraEmptyState(icon: ImageVector, title: String, message: String, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxSize().padding(SeqraSpacing.xl), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Box(Modifier.size(72.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary.copy(alpha = .10f)), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(40.dp), tint = MaterialTheme.colorScheme.primary)
        }
        Spacer(Modifier.height(SeqraSpacing.sm))
        Text(title, style = MaterialTheme.typography.titleMedium)
        Text(message, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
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

@Composable
fun SeqraSwipeActionRow(modifier: Modifier = Modifier, actionLabel: String = "移除", onSwiped: () -> Unit, content: @Composable () -> Unit) {
    var offset by remember { mutableFloatStateOf(0f) }
    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(SeqraRadius.lg))
            .background(SeqraColors.danger.copy(alpha = .12f))
            .pointerInput(Unit) {
                detectHorizontalDragGestures(
                    onHorizontalDrag = { _, drag -> offset = (offset + drag).coerceIn(-160f, 0f) },
                    onDragEnd = { if (offset < -90f) onSwiped(); offset = 0f },
                )
            },
        contentAlignment = Alignment.CenterEnd,
    ) {
        Row(Modifier.padding(end = 18.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Filled.DeleteOutline, contentDescription = actionLabel, tint = SeqraColors.danger)
            Text(actionLabel, color = SeqraColors.danger, style = MaterialTheme.typography.labelMedium)
        }
        Box(Modifier.fillMaxWidth().then(Modifier.padding(start = (-offset).roundToInt().dp))) { content() }
    }
}

private val Dp.shape: RoundedCornerShape get() = RoundedCornerShape(this)
