package com.seqra.mobile.ui.detail

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarToday
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.SeqraWindowWidthClass
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.components.StatusPill
import com.seqra.mobile.ui.components.SeqraCapsuleButton
import com.seqra.mobile.ui.components.SeqraCircleIconButton
import com.seqra.mobile.ui.components.SeqraFormActionButton
import com.seqra.mobile.ui.components.SeqraFormTextField
import com.seqra.mobile.ui.components.SeqraSurface
import com.seqra.mobile.ui.theme.ColorPresetMapper
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
import com.seqra.mobile.ui.theme.SeqraSpacing

@Composable
fun TaskDetailScreen(
    task: SeqraTask?,
    onBack: () -> Unit,
    onSaveQuickEdit: (TaskStatus, String?) -> Unit,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
) {
    Scaffold(
        topBar = {
            SeqraTopBar(
                title = "任务详情",
                onBack = onBack,
                actions = {
                    SeqraCircleIconButton(Icons.Filled.Edit, "编辑", onEdit)
                },
            )
        },
    ) { padding ->
        if (task == null) {
            Box(
                modifier = Modifier.padding(padding).fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                SeqraPanel {
                    Text("任务不存在或已被删除", style = MaterialTheme.typography.titleMedium)
                    Text(
                        "可能已经被拉取结果覆盖、删除，或不在当前任务列表中。",
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
            return@Scaffold
        }

        var selectedStatus by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(task.status) }
        var note by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(task.note.orEmpty()) }
        var savedHint by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(false) }
        val colorPreset = ColorPresetMapper.fromKey(task.noteColor)
        val responsive = LocalSeqraResponsiveDimensions.current
        val windowInfo = com.seqra.mobile.ui.theme.LocalSeqraWindowInfo.current

        Column(
            modifier = Modifier
                .padding(padding)
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = responsive.screenHorizontalPadding, vertical = responsive.sectionSpacing),
            verticalArrangement = Arrangement.spacedBy(responsive.sectionSpacing),
        ) {
            SeqraPanel {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                    verticalAlignment = Alignment.Top,
                ) {
                    Box(
                        modifier = Modifier
                            .width(6.dp)
                            .height(72.dp)
                            .clip(RoundedCornerShape(SeqraRadius.sm))
                            .background(colorPreset.accent),
                    )
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        Text(task.title, style = MaterialTheme.typography.titleLarge)
                        Text("${task.module} · ${task.owner}", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                    }
                    StatusPill(task.status)
                }
                if (task.syncStatus != TaskSyncStatus.SYNCED || savedHint) {
                    Text(
                        "已修改，待推送",
                        modifier = Modifier
                            .clip(RoundedCornerShape(SeqraRadius.pill))
                            .background(SeqraColors.warning.copy(alpha = 0.14f))
                            .padding(horizontal = 10.dp, vertical = 5.dp),
                        color = SeqraColors.warning,
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    DetailMetric(Icons.Filled.CalendarToday, "开始日期", task.startDate ?: "未定", modifier = Modifier.weight(1f))
                    DetailMetric(Icons.Filled.CalendarToday, "截止日期", task.dueDate ?: "未定", modifier = Modifier.weight(1f))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    DetailMetric(Icons.Filled.Flag, "优先级", task.priority?.label ?: "无优先级", modifier = Modifier.weight(1f))
                    DetailMetric(Icons.Filled.Person, "负责人", task.owner, modifier = Modifier.weight(1f))
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("状态", style = MaterialTheme.typography.titleMedium)
                }
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskStatus.entries.chunked(2).forEach { row ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs),
                        ) {
                            row.forEach { status ->
                                DetailStatusButton(
                                    text = status.label,
                                    color = statusColor(status),
                                    selected = selectedStatus == status,
                                    onClick = { selectedStatus = status },
                                    modifier = Modifier.weight(1f),
                                )
                            }
                        }
                    }
                }
            }

            SeqraPanel {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("便签", style = MaterialTheme.typography.titleMedium)
                    Text("快速更新", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                }
                SeqraFormTextField(
                    value = note,
                    onValueChange = { note = it },
                    label = "便签内容",
                    placeholder = "补充任务说明、推进记录或上下文",
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 4,
                    singleLine = false,
                    maxLines = 8,
                )
                SeqraFormActionButton("应用调整", { onSaveQuickEdit(selectedStatus, note); savedHint = true }, modifier = Modifier.fillMaxWidth(), selected = true)
            }

            SeqraFormActionButton("删除任务", onDelete, modifier = Modifier.fillMaxWidth(), destructive = true)
            Spacer(Modifier.height(SeqraSpacing.md))
        }
    }
}

@Composable
private fun DetailMetric(
    icon: ImageVector,
    label: String,
    value: String,
    modifier: Modifier = Modifier,
) {
    SeqraSurface(
        modifier = modifier.height(92.dp),
        shape = RoundedCornerShape(SeqraRadius.md),
        cardBackground = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = .72f),
        stroke = MaterialTheme.colorScheme.outline.copy(alpha = .20f),
        shadow = 0.dp,
    ) {
        Column(
            modifier = Modifier.fillMaxSize().padding(12.dp),
            verticalArrangement = Arrangement.Center,
        ) {
            Icon(
                imageVector = icon,
                contentDescription = label,
                modifier = Modifier.size(18.dp),
                tint = MaterialTheme.colorScheme.secondary,
            )
            Text(label, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.labelMedium)
            Text(value, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun DetailStatusButton(
    text: String,
    color: androidx.compose.ui.graphics.Color,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    SeqraSurface(
        modifier = modifier.height(48.dp),
        shape = RoundedCornerShape(SeqraRadius.md),
        cardBackground = color.copy(alpha = if (selected) .22f else .10f),
        stroke = color.copy(alpha = if (selected) .44f else .20f),
        shadow = 0.dp,
        onClick = onClick,
    ) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text(text, color = color, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun statusColor(status: TaskStatus): androidx.compose.ui.graphics.Color = when (status) {
    TaskStatus.TODO -> MaterialTheme.colorScheme.secondary
    TaskStatus.PLANNING -> MaterialTheme.colorScheme.primary
    TaskStatus.IN_PROGRESS -> SeqraColors.warning
    TaskStatus.DONE -> SeqraColors.success
}
