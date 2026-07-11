package com.seqra.mobile.ui.editor

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskEditorScreen(
    existingTask: SeqraTask?,
    onSave: (SeqraTask) -> Unit,
    onBack: () -> Unit,
) {
    val isEditing = existingTask != null

    var title by remember { mutableStateOf(existingTask?.title ?: "") }
    var module by remember { mutableStateOf(existingTask?.module ?: "手机端") }
    var owner by remember { mutableStateOf(existingTask?.owner ?: "我") }
    var startDate by remember { mutableStateOf(existingTask?.startDate ?: SeqraDateFormats.day.format(LocalDate.now())) }
    var dueDate by remember { mutableStateOf(existingTask?.dueDate ?: SeqraDateFormats.day.format(LocalDate.now().plusDays(1))) }
    var status by remember { mutableStateOf(existingTask?.status ?: TaskStatus.TODO) }
    var priority by remember { mutableStateOf(existingTask?.priority ?: TaskPriority.MEDIUM) }
    var note by remember { mutableStateOf(existingTask?.note ?: "") }
    var noteColor by remember { mutableStateOf(existingTask?.noteColor ?: "paper") }

    var showStartDatePicker by remember { mutableStateOf(false) }
    var showDueDatePicker by remember { mutableStateOf(false) }

    Scaffold(
        topBar = {
            SeqraTopBar(
                title = if (isEditing) "编辑任务" else "新建任务",
                onBack = onBack,
                actions = {
                    TextButton(
                        onClick = {
                            if (title.isNotBlank()) {
                                onSave(buildTask(existingTask, title, module, owner, startDate, dueDate, status, priority, note, noteColor))
                            }
                        },
                        enabled = title.isNotBlank(),
                    ) {
                        Text("保存")
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(SeqraSpacing.md),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        ) {
            EditorPanel("任务信息") {
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    label = { Text("任务名称 *") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                )
                OutlinedTextField(
                    value = module,
                    onValueChange = { module = it },
                    label = { Text("模块分类") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                )
                OutlinedTextField(
                    value = owner,
                    onValueChange = { owner = it },
                    label = { Text("负责人") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    OutlinedButton(onClick = { showStartDatePicker = true }, modifier = Modifier.weight(1f)) {
                        Text("开始 $startDate")
                    }
                    OutlinedButton(onClick = { showDueDatePicker = true }, modifier = Modifier.weight(1f)) {
                        Text("截止 $dueDate")
                    }
                }
            }

            EditorPanel("状态") {
                Text("优先级", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskPriority.entries.forEach { p ->
                        FilterChip(
                            selected = priority == p,
                            onClick = { priority = p },
                            label = { Text(p.label) },
                        )
                    }
                }
                Text("进度", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskStatus.entries.forEach { s ->
                        FilterChip(
                            selected = status == s,
                            onClick = { status = s },
                            label = { Text(s.label) },
                        )
                    }
                }
                Text("卡片颜色", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    val colors = listOf("paper", "red", "orange", "yellow", "green", "blue", "purple")
                    colors.forEach { c ->
                        FilterChip(
                            selected = noteColor == c,
                            onClick = { noteColor = c },
                            label = { Text(c) },
                        )
                    }
                }
            }

            EditorPanel("便签") {
                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    label = { Text("备注") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 118.dp),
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
                TextButton(onClick = {
                    dpState.selectedDateMillis?.let { millis ->
                        startDate = Instant.ofEpochMilli(millis)
                            .atZone(java.time.ZoneOffset.UTC)
                            .toLocalDate()
                            .format(DateTimeFormatter.ISO_LOCAL_DATE)
                    }
                    showStartDatePicker = false
                }) { Text("确定") }
            },
            dismissButton = {
                TextButton(onClick = { showStartDatePicker = false }) { Text("取消") }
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
                TextButton(onClick = {
                    dpState.selectedDateMillis?.let { millis ->
                        dueDate = Instant.ofEpochMilli(millis)
                            .atZone(java.time.ZoneOffset.UTC)
                            .toLocalDate()
                            .format(DateTimeFormatter.ISO_LOCAL_DATE)
                    }
                    showDueDatePicker = false
                }) { Text("确定") }
            },
            dismissButton = {
                TextButton(onClick = { showDueDatePicker = false }) { Text("取消") }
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
        noteColor = noteColor,
        updatedAt = now,
    )
}
