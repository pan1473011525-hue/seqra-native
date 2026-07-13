package com.seqra.mobile.ui.editor

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.clickable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.SeqraWindowWidthClass
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.SeqraModule
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.components.SeqraCapsuleButton
import com.seqra.mobile.ui.components.SeqraCompactPopover
import com.seqra.mobile.ui.components.SeqraFormActionButton
import com.seqra.mobile.ui.components.SeqraFormTextField
import com.seqra.mobile.ui.theme.ColorPresetMapper
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskEditorScreen(
    existingTask: SeqraTask?,
    modules: List<SeqraModule>,
    onSave: (SeqraTask) -> Unit,
    onBack: () -> Unit,
) {
    val isEditing = existingTask != null
    val moduleNames = remember(modules) {
        modules.sortedWith(compareBy<SeqraModule> { it.sortOrder }.thenBy { it.name }).map { it.name }
    }

    var title by remember { mutableStateOf(existingTask?.title ?: "") }
    var module by remember(existingTask?.id, moduleNames) {
        mutableStateOf(
            existingTask?.module?.takeIf { it.isNotBlank() }
                ?: moduleNames.firstOrNull()
                ?: "",
        )
    }
    var owner by remember { mutableStateOf(existingTask?.owner ?: "我") }
    var startDate by remember { mutableStateOf(existingTask?.startDate ?: SeqraDateFormats.day.format(LocalDate.now())) }
    var dueDate by remember { mutableStateOf(existingTask?.dueDate ?: SeqraDateFormats.day.format(LocalDate.now().plusDays(1))) }
    var status by remember { mutableStateOf(existingTask?.status ?: TaskStatus.TODO) }
    var priority by remember { mutableStateOf(existingTask?.priority ?: TaskPriority.MEDIUM) }
    var note by remember { mutableStateOf(existingTask?.note ?: "") }
    var noteColor by remember { mutableStateOf(ColorPresetMapper.canonicalKey(existingTask?.noteColor)) }

    var showStartDatePicker by remember { mutableStateOf(false) }
    var showDueDatePicker by remember { mutableStateOf(false) }
    var showModulePicker by remember { mutableStateOf(false) }
    var moduleAnchorBounds by remember { mutableStateOf<IntRect?>(null) }
    val canSave = title.isNotBlank() && module.isNotBlank()
    val responsive = LocalSeqraResponsiveDimensions.current
    val windowInfo = com.seqra.mobile.ui.theme.LocalSeqraWindowInfo.current

    Scaffold(
        topBar = {
            SeqraTopBar(
                title = if (isEditing) "编辑任务" else "新建任务",
                onBack = onBack,
                actions = {
                    SeqraCapsuleButton(
                        text = "保存",
                        onClick = {
                            if (canSave) {
                                onSave(buildTask(existingTask, title, module, owner, startDate, dueDate, status, priority, note, noteColor))
                            }
                        },
                        enabled = canSave,
                        selected = true,
                        compact = true,
                    )
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = responsive.screenHorizontalPadding, vertical = responsive.sectionSpacing),
            verticalArrangement = Arrangement.spacedBy(responsive.sectionSpacing),
        ) {
            EditorPanel("任务信息") {
                SeqraFormTextField(
                    value = title,
                    onValueChange = { title = it },
                    label = "任务名称 *",
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                )
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .onGloballyPositioned { coordinates ->
                            val bounds = coordinates.boundsInWindow()
                            moduleAnchorBounds = IntRect(bounds.left.toInt(), bounds.top.toInt(), bounds.right.toInt(), bounds.bottom.toInt())
                        }
                        .clickable(enabled = moduleNames.isNotEmpty()) {
                            showModulePicker = !showModulePicker
                        },
                ) {
                    SeqraFormTextField(
                        value = module.ifBlank { "暂无模块" },
                        onValueChange = {},
                        readOnly = true,
                        enabled = moduleNames.isNotEmpty(),
                        label = "模块分类",
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = true,
                        trailingContent = {
                            Icon(Icons.Filled.ExpandMore, contentDescription = "选择模块", tint = MaterialTheme.colorScheme.secondary)
                        },
                    )
                    SeqraCompactPopover(
                        expanded = showModulePicker,
                        onDismiss = { showModulePicker = false },
                        anchorBounds = moduleAnchorBounds,
                    ) {
                        moduleNames.forEach { option ->
                            SeqraCapsuleButton(option, { module = option; showModulePicker = false }, selected = module == option, compact = true)
                        }
                    }
                }
                SeqraFormTextField(
                    value = owner,
                    onValueChange = { owner = it },
                    label = "负责人",
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                )
                if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) {
                    Column(verticalArrangement = Arrangement.spacedBy(responsive.itemSpacing)) {
                        SeqraFormActionButton("开始 $startDate", { showStartDatePicker = true }, modifier = Modifier.fillMaxWidth())
                        SeqraFormActionButton("截止 $dueDate", { showDueDatePicker = true }, modifier = Modifier.fillMaxWidth())
                    }
                } else Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    SeqraFormActionButton("开始 $startDate", { showStartDatePicker = true }, modifier = Modifier.weight(1f))
                    SeqraFormActionButton("截止 $dueDate", { showDueDatePicker = true }, modifier = Modifier.weight(1f))
                }
            }

            EditorPanel("状态") {
                Text("优先级", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskPriority.entries.forEach { p ->
                        SeqraCapsuleButton(p.label, { priority = p }, selected = priority == p, compact = true)
                    }
                }
                Text("进度", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskStatus.entries.forEach { s ->
                        SeqraCapsuleButton(s.label, { status = s }, selected = status == s, compact = true)
                    }
                }
                Text("卡片颜色", style = MaterialTheme.typography.labelLarge)
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    ColorPresetMapper.presets.chunked(3).forEach { row ->
                        Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                            row.forEach { preset ->
                                SeqraFormActionButton(
                                    text = preset.displayName,
                                    onClick = { noteColor = preset.key },
                                    modifier = Modifier.weight(1f),
                                    selected = noteColor == preset.key,
                                )
                            }
                            repeat(3 - row.size) {
                                Spacer(Modifier.weight(1f))
                            }
                        }
                    }
                }
            }

            EditorPanel("便签") {
                SeqraFormTextField(
                    value = note,
                    onValueChange = { note = it },
                    label = "备注",
                    placeholder = "补充任务说明、推进记录或上下文",
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) 96.dp else 118.dp),
                    singleLine = false,
                    minLines = 4,
                    maxLines = 8,
                )
            }
        }
    }

    // 日期选择器
    if (showStartDatePicker) {
        val dpState = rememberDatePickerState(
            initialSelectedDateMillis = runCatching {
                LocalDate.parse(startDate, DateTimeFormatter.ISO_LOCAL_DATE)
                    .atStartOfDay(java.time.ZoneOffset.UTC)
                    .toInstant()
                    .toEpochMilli()
            }.getOrDefault(System.currentTimeMillis())
        )
        DatePickerDialog(
            onDismissRequest = { showStartDatePicker = false },
            confirmButton = {
                SeqraCapsuleButton(text = "确定", onClick = {
                    dpState.selectedDateMillis?.let { millis ->
                        startDate = Instant.ofEpochMilli(millis)
                            .atZone(java.time.ZoneOffset.UTC)
                            .toLocalDate()
                            .format(DateTimeFormatter.ISO_LOCAL_DATE)
                    }
                    showStartDatePicker = false
                }, selected = true, compact = true)
            },
            dismissButton = {
                SeqraCapsuleButton("取消", { showStartDatePicker = false }, compact = true)
            },
        ) {
            DatePicker(state = dpState)
        }
    }

    if (showDueDatePicker) {
        val dpState = rememberDatePickerState(
            initialSelectedDateMillis = runCatching {
                LocalDate.parse(dueDate, DateTimeFormatter.ISO_LOCAL_DATE)
                    .atStartOfDay(java.time.ZoneOffset.UTC)
                    .toInstant()
                    .toEpochMilli()
            }.getOrDefault(System.currentTimeMillis())
        )
        DatePickerDialog(
            onDismissRequest = { showDueDatePicker = false },
            confirmButton = {
                SeqraCapsuleButton(text = "确定", onClick = {
                    dpState.selectedDateMillis?.let { millis ->
                        dueDate = Instant.ofEpochMilli(millis)
                            .atZone(java.time.ZoneOffset.UTC)
                            .toLocalDate()
                            .format(DateTimeFormatter.ISO_LOCAL_DATE)
                    }
                    showDueDatePicker = false
                }, selected = true, compact = true)
            },
            dismissButton = {
                SeqraCapsuleButton("取消", { showDueDatePicker = false }, compact = true)
            },
        ) {
            DatePicker(state = dpState)
        }
    }
}

@Composable
private fun EditorPanel(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
        Text(title, style = MaterialTheme.typography.titleMedium)
        SeqraPanel(content = content)
    }
}

private fun buildTask(
    existingTask: SeqraTask?,
    title: String,
    module: String,
    owner: String,
    startDate: String,
    dueDate: String,
    status: TaskStatus,
    priority: TaskPriority,
    note: String,
    noteColor: String,
): SeqraTask {
    val now = SeqraDateFormats.timestamp.format(Instant.now())
    return (existingTask ?: SeqraTask(
        id = UUID.randomUUID().toString(),
        title = title,
        module = module,
    )).copy(
        title = title,
        module = module,
        owner = owner.ifBlank { "我" },
        startDate = startDate.ifBlank { null },
        dueDate = dueDate.ifBlank { null },
        status = status,
        priority = priority,
        note = note.ifBlank { null },
        noteColor = ColorPresetMapper.canonicalKey(noteColor),
        updatedAt = now,
    )
}
