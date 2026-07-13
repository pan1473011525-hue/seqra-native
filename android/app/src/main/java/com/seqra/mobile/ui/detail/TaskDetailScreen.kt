package com.seqra.mobile.ui.detail

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarToday
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Event
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.RadioButtonUnchecked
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.components.SeqraFormActionButton
import com.seqra.mobile.ui.components.SeqraFormTextField
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.SeqraSurface
import com.seqra.mobile.ui.theme.ColorPresetMapper
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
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
        containerColor = Color.Transparent,
        topBar = { TaskDetailTopBar(onClose = onBack) },
    ) { padding ->
        if (task == null) {
            Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.Center) {
                SeqraPanel {
                    Text("任务不存在或已被删除", style = MaterialTheme.typography.titleMedium)
                    Text("可能已经被拉取结果覆盖、删除，或不在当前任务列表中。", color = MaterialTheme.colorScheme.secondary)
                }
            }
            return@Scaffold
        }

        var selectedStatus by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(task.status) }
        var note by rememberSaveable(task.id, task.updatedAt) { mutableStateOf(task.note.orEmpty()) }
        val responsive = LocalSeqraResponsiveDimensions.current
        val pageHorizontalPadding = if (responsive.screenHorizontalPadding < 16.dp) 20.dp else responsive.screenHorizontalPadding
        val colorPreset = ColorPresetMapper.fromKey(task.noteColor)
        val canApply = selectedStatus != task.status || note != task.note.orEmpty()

        Column(
            modifier = Modifier
                .padding(padding)
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = pageHorizontalPadding, vertical = responsive.sectionSpacing),
            verticalArrangement = Arrangement.spacedBy(responsive.sectionSpacing),
        ) {
            TaskDetailSummary(task = task, accent = colorPreset.accent)

            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    DetailMetric(Icons.Filled.Event, SeqraColors.info, "开始日期", task.startDate ?: "未定", Modifier.weight(1f))
                    DetailMetric(Icons.Filled.CalendarToday, SeqraColors.warning, "截止日期", task.dueDate ?: "未定", Modifier.weight(1f))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    DetailMetric(Icons.Filled.Flag, priorityColor(task.priority?.label), "优先级", task.priority?.label ?: "无优先级", Modifier.weight(1f))
                    DetailMetric(Icons.Filled.Event, MaterialTheme.colorScheme.primary, "进度", task.status.label, Modifier.weight(1f))
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("状态", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Text("完整修改请点编辑", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
                }
                TaskStatus.entries.chunked(2).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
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

            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("便签", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Text("快速更新", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
                }
                SeqraSurface(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(SeqraRadius.lg),
                    shadow = 0.dp,
                ) {
                    SeqraFormTextField(
                        value = note,
                        onValueChange = { note = it },
                        label = "便签内容",
                        showLabel = false,
                        placeholder = "补充任务说明、推进记录或上下文",
                        modifier = Modifier.fillMaxWidth().heightIn(min = 156.dp).padding(SeqraSpacing.xs),
                        minLines = 5,
                        singleLine = false,
                        maxLines = 8,
                    )
                }
            }

            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                SeqraFormActionButton(
                    "应用调整",
                    { onSaveQuickEdit(selectedStatus, note) },
                    modifier = Modifier.weight(1f),
                    selected = true,
                    enabled = canApply,
                )
                SeqraFormActionButton("编辑完整信息", onEdit, modifier = Modifier.weight(1f))
            }
            SeqraFormActionButton("删除任务", onDelete, modifier = Modifier.fillMaxWidth(), destructive = true)
            Spacer(Modifier.height(SeqraSpacing.md))
        }
    }
}

@Composable
private fun TaskDetailTopBar(onClose: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        DetailHeaderCapsule("关闭", onClose)
        Text(
            "任务详情",
            modifier = Modifier.weight(1f),
            textAlign = TextAlign.Center,
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold,
        )
        Spacer(Modifier.width(76.dp))
    }
}

@Composable
private fun DetailHeaderCapsule(text: String, onClick: () -> Unit) {
    val shape = RoundedCornerShape(999.dp)
    Box(
        modifier = Modifier.width(76.dp).heightIn(min = 48.dp).clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .width(76.dp)
                .height(36.dp)
                .clip(shape)
                .background(MaterialTheme.colorScheme.surface.copy(alpha = .76f))
                .border(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = .30f), shape),
            contentAlignment = Alignment.Center,
        ) {
            Text(text, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun TaskDetailSummary(task: SeqraTask, accent: Color) {
    SeqraSurface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(22.dp),
        cardBackground = ColorPresetMapper.fromKey(task.noteColor).background.copy(alpha = .58f),
        stroke = accent.copy(alpha = .28f),
        shadow = 0.dp,
    ) {
        Row(modifier = Modifier.fillMaxWidth().padding(20.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Box(
                modifier = Modifier.width(6.dp).height(120.dp).clip(RoundedCornerShape(999.dp)).background(accent),
            )
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.Top) {
                    Text(task.title, modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    DetailStatusTag(task.status)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DetailMetadataPill(Icons.Filled.Folder, task.module, MaterialTheme.colorScheme.primary)
                    DetailMetadataPill(Icons.Filled.Person, task.owner, SeqraColors.success)
                }
            }
        }
    }
}

@Composable
private fun DetailStatusTag(status: TaskStatus) {
    val color = statusColor(status)
    Row(
        modifier = Modifier.clip(RoundedCornerShape(999.dp)).background(color.copy(alpha = .12f)).padding(horizontal = 11.dp, vertical = 7.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(color))
        Text(status.label, color = color, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun DetailMetadataPill(icon: ImageVector, text: String, color: Color) {
    Row(
        modifier = Modifier.clip(RoundedCornerShape(999.dp)).background(color.copy(alpha = .12f)).border(1.dp, color.copy(alpha = .18f), RoundedCornerShape(999.dp)).padding(horizontal = 10.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(text, color = color, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun DetailMetric(icon: ImageVector, color: Color, label: String, value: String, modifier: Modifier = Modifier) {
    SeqraSurface(
        modifier = modifier.height(106.dp),
        shape = RoundedCornerShape(18.dp),
        cardBackground = MaterialTheme.colorScheme.surface.copy(alpha = .76f),
        stroke = MaterialTheme.colorScheme.outline.copy(alpha = .28f),
        shadow = 0.dp,
    ) {
        Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(icon, contentDescription = label, modifier = Modifier.size(22.dp), tint = color)
            Text(label, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold)
            Text(value, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun DetailStatusButton(text: String, color: Color, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(999.dp)
    SeqraSurface(
        modifier = modifier.height(58.dp),
        shape = shape,
        cardBackground = if (selected) color else MaterialTheme.colorScheme.surface.copy(alpha = .68f),
        stroke = if (selected) color else MaterialTheme.colorScheme.outline.copy(alpha = .28f),
        shadow = 0.dp,
        onClick = onClick,
    ) {
        Row(Modifier.fillMaxSize().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Icon(if (selected) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked, contentDescription = null, tint = if (selected) Color.White else color, modifier = Modifier.size(22.dp))
            Spacer(Modifier.width(8.dp))
            Text(text, color = if (selected) Color.White else color, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun statusColor(status: TaskStatus): Color = when (status) {
    TaskStatus.TODO -> MaterialTheme.colorScheme.secondary
    TaskStatus.PLANNING -> MaterialTheme.colorScheme.primary
    TaskStatus.IN_PROGRESS -> SeqraColors.warning
    TaskStatus.DONE -> SeqraColors.success
}

private fun priorityColor(label: String?): Color = when (label) {
    "高" -> SeqraColors.danger
    "低" -> SeqraColors.success
    else -> SeqraColors.warning
}
