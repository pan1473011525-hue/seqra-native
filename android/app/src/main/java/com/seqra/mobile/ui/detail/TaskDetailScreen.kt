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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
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
                    IconButton(onClick = onEdit) {
                        Icon(Icons.Filled.Edit, contentDescription = "编辑")
                    }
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

            SeqraPanel {
                Text("完整信息", style = MaterialTheme.typography.titleMedium)
                if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) {
                    Column(verticalArrangement = Arrangement.spacedBy(responsive.itemSpacing)) {
                        DetailMetric("开始日期", task.startDate ?: "未定")
                        DetailMetric("截止日期", task.dueDate ?: "未定")
                    }
                } else Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    DetailMetric("开始日期", task.startDate ?: "未定", modifier = Modifier.weight(1f))
                    DetailMetric("截止日期", task.dueDate ?: "未定", modifier = Modifier.weight(1f))
                }
                if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) {
                    Column(verticalArrangement = Arrangement.spacedBy(responsive.itemSpacing)) {
                        DetailMetric("优先级", task.priority?.label ?: "无优先级")
                        DetailMetric("进度", task.status.label)
                    }
                } else Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    DetailMetric("优先级", task.priority?.label ?: "无优先级", modifier = Modifier.weight(1f))
                    DetailMetric("进度", task.status.label, modifier = Modifier.weight(1f))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    DetailMetric("卡片颜色", colorPreset.displayName, modifier = Modifier.weight(1f))
                    Spacer(Modifier.weight(1f))
                }
            }

            SeqraPanel {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("快速推进", style = MaterialTheme.typography.titleMedium)
                    Text("完整修改请点编辑", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                }
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskStatus.entries.chunked(2).forEach { row ->
                        Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                            row.forEach { s ->
                                FilterChip(
                                    modifier = Modifier.weight(1f),
                                    selected = selectedStatus == s,
                                    onClick = { selectedStatus = s },
                                    label = { Text(s.label) },
                                )
                            }
                            if (row.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                }
            }

            SeqraPanel {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("便签", style = MaterialTheme.typography.titleMedium)
                    Text("快速更新", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                }
                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 4,
                    label = { Text("便签内容") },
                    placeholder = { Text("补充任务说明、推进记录或上下文") },
                )
                Button(onClick = { onSaveQuickEdit(selectedStatus, note); savedHint = true }, modifier = Modifier.fillMaxWidth()) {
                    Text("应用调整", fontWeight = FontWeight.SemiBold)
                }
            }

            OutlinedButton(onClick = onDelete, modifier = Modifier.fillMaxWidth()) {
                Text("删除任务", color = MaterialTheme.colorScheme.error)
            }
            Spacer(Modifier.height(SeqraSpacing.md))
        }
    }
}

@Composable
private fun DetailMetric(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xxs),
    ) {
        Text(label, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.labelMedium)
        Text(value, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
    }
}
