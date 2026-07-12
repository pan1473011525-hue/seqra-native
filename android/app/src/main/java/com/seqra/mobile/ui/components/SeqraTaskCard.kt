package com.seqra.mobile.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarToday
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.ui.theme.ColorPresetMapper
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
import com.seqra.mobile.ui.theme.SeqraSpacing

enum class SeqraTaskCardDensity {
    Board,
    Todo,
}

@Composable
fun SeqraTaskCard(
    task: SeqraTask,
    modifier: Modifier = Modifier,
    density: SeqraTaskCardDensity = SeqraTaskCardDensity.Todo,
    onClick: (() -> Unit)? = null,
) {
    val colorPreset = ColorPresetMapper.fromKey(task.noteColor)
    Card(
        modifier = modifier
            .fillMaxWidth()
            .height(if (density == SeqraTaskCardDensity.Board) 132.dp else 124.dp),
        onClick = onClick ?: {},
        enabled = onClick != null,
        shape = RoundedCornerShape(SeqraRadius.lg),
        colors = CardDefaults.cardColors(containerColor = colorPreset.background),
        elevation = CardDefaults.cardElevation(defaultElevation = 2.dp),
        border = BorderStroke(1.dp, colorPreset.accent.copy(alpha = 0.32f)),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(SeqraSpacing.md),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(
                modifier = Modifier
                    .width(5.dp)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(4.dp))
                    .background(priorityColor(task.priority)),
            )
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(if (density == SeqraTaskCardDensity.Board) SeqraSpacing.sm else 9.dp),
            ) {
                Row(
                    verticalAlignment = Alignment.Top,
                ) {
                    Text(
                        text = task.title,
                        modifier = Modifier.weight(1f),
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    StatusPill(task.status)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    IconText(Icons.Filled.Folder, task.module, Modifier.weight(1f, fill = false))
                    Dot()
                    IconText(Icons.Filled.Person, task.owner, Modifier.weight(1f, fill = false))
                    Dot()
                    IconText(Icons.Filled.CalendarToday, compactDate(task.dueDate), Modifier.weight(1f, fill = false))
                }
                if (!task.note.isNullOrBlank()) {
                    Text(
                        text = task.note.orEmpty(),
                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.82f),
                        style = MaterialTheme.typography.bodySmall,
                        fontWeight = androidx.compose.ui.text.font.FontWeight.Medium,
                        maxLines = if (density == SeqraTaskCardDensity.Board) 2 else 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun IconText(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    text: String,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xxs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.secondary)
        Text(
            text,
            color = MaterialTheme.colorScheme.secondary,
            style = MaterialTheme.typography.bodySmall,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun Dot() {
    Text("·", color = MaterialTheme.colorScheme.secondary.copy(alpha = 0.58f), style = MaterialTheme.typography.bodySmall)
}

private fun priorityColor(priority: TaskPriority?) = when (priority) {
    TaskPriority.HIGH -> SeqraColors.danger
    TaskPriority.MEDIUM -> SeqraColors.warning
    TaskPriority.LOW -> SeqraColors.success
    null -> SeqraColors.info
}

private fun compactDate(value: String?): String {
    val raw = value?.takeIf { it.length >= 10 } ?: return "未定"
    val month = raw.substring(5, 7).trimStart('0').ifBlank { "0" }
    val day = raw.substring(8, 10).trimStart('0').ifBlank { "0" }
    return "$month.$day"
}
