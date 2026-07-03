package com.seqra.mobile.ui.detail

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.StatusPill
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
import com.seqra.mobile.ui.theme.SeqraSpacing
import kotlin.math.roundToInt

@Composable
fun TaskDetailScreen(
    task: SeqraTask?,
    onBack: () -> Unit,
    onSaveQuickEdit: (TaskStatus, Int, String?) -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(SeqraSpacing.md),
        verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
            }
            Text("任务详情", style = MaterialTheme.typography.titleLarge)
        }

        if (task == null) {
            EmptyTaskDetail()
            return@Column
        }

        var selectedStatus by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(task.status) }
        var progress by rememberSaveable(task.id, task.updatedAt) { mutableIntStateOf(task.progress.coerceIn(0, 100)) }
        var note by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(task.note.orEmpty()) }
        var savedHint by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(false) }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        ) {
            SeqraPanel {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                    verticalAlignment = Alignment.Top,
                ) {
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        Text(task.title, style = MaterialTheme.typography.titleLarge)
                        Text(
                            "${task.module} · ${task.owner}",
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodyMedium,
                        )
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
                DetailRow("模块分类", task.module)
                DetailRow("负责人", task.owner)
                DetailRow("开始日期", task.startDate ?: "未定")
                DetailRow("截止日期", task.dueDate ?: "未定")
                DetailRow("状态", task.status.label)
                DetailRow("优先级", task.priority?.label ?: "无优先级")
                DetailRow("进度", "${task.progress.coerceIn(0, 100)}%")
                DetailRow("便签", task.note?.ifBlank { null } ?: "无")
            }

            SeqraPanel {
                Text("快速编辑", style = MaterialTheme.typography.titleMedium)
                Text("状态", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskStatus.entries.forEach { status ->
                        FilterChip(
                            selected = selectedStatus == status,
                            onClick = {
                                selectedStatus = status
                                if (status == TaskStatus.DONE) progress = 100
                            },
                            label = { Text(status.label) },
                        )
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    Text("进度", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                    Text("$progress%", style = MaterialTheme.typography.titleSmall)
                }
                Slider(
                    value = progress.toFloat(),
                    onValueChange = { progress = it.roundToInt().coerceIn(0, 100) },
                    valueRange = 0f..100f,
                    steps = 19,
                )
                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 4,
                    label = { Text("便签内容") },
                    placeholder = { Text("补充任务说明、推进记录或上下文") },
                )
                Button(
                    onClick = {
                        onSaveQuickEdit(selectedStatus, progress, note)
                        savedHint = true
                    },
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text("应用调整", fontWeight = FontWeight.SemiBold)
                }
            }
            Spacer(Modifier.height(SeqraSpacing.md))
        }
    }
}

@Composable
private fun EmptyTaskDetail() {
    SeqraPanel {
        Text("任务不存在或已被删除", style = MaterialTheme.typography.titleMedium)
        Text(
            "可能已经被拉取结果覆盖、删除，或不在当前任务列表中。",
            color = MaterialTheme.colorScheme.secondary,
            style = MaterialTheme.typography.bodyMedium,
        )
    }
}

@Composable
private fun DetailRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        verticalAlignment = Alignment.Top,
    ) {
        Text(
            label,
            modifier = Modifier.weight(0.34f),
            color = MaterialTheme.colorScheme.secondary,
            style = MaterialTheme.typography.bodyMedium,
        )
        Text(
            value,
            modifier = Modifier.weight(0.66f),
            style = MaterialTheme.typography.bodyMedium,
        )
    }
}
