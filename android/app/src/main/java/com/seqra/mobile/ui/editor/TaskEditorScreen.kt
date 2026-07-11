package com.seqra.mobile.ui.editor

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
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

    val datePickerState = rememberDatePickerState()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(if (isEditing) "编辑任务" else "新建任务") },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // 标题
            OutlinedTextField(
                value = title,
                onValueChange = { title = it },
                label = { Text("标题 *") },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
            )

            // 模块
            OutlinedTextField(
                value = module,
                onValueChange = { module = it },
                label = { Text("模块") },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
            )

            // 负责人
            OutlinedTextField(
                value = owner,
                onValueChange = { owner = it },
                label = { Text("负责人") },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
            )

            // 开始日期
            OutlinedTextField(
                value = startDate,
                onValueChange = {},
                label = { Text("开始日期") },
                modifier = Modifier.fillMaxWidth(),
                readOnly = true,
                enabled = false,
            )
            TextButton(onClick = { showStartDatePicker = true }) {
                Text("选择开始日期")
            }

            // 截止日期
            OutlinedTextField(
                value = dueDate,
                onValueChange = {},
                label = { Text("截止日期") },
                modifier = Modifier.fillMaxWidth(),
                readOnly = true,
                enabled = false,
            )
            TextButton(onClick = { showDueDatePicker = true }) {
                Text("选择截止日期")
            }

            // 优先级
            Text("优先级", style = MaterialTheme.typography.labelLarge)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TaskPriority.entries.forEach { p ->
                    FilterChip(
                        selected = priority == p,
                        onClick = { priority = p },
                        label = { Text(p.label) },
                    )
                }
            }

            // 状态
            Text("状态", style = MaterialTheme.typography.labelLarge)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TaskStatus.entries.forEach { s ->
                    FilterChip(
                        selected = status == s,
                        onClick = { status = s },
                        label = { Text(s.label) },
                    )
                }
            }

            // 便签颜色
            Text("便签颜色", style = MaterialTheme.typography.labelLarge)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                val colors = listOf("paper", "red", "orange", "yellow", "green", "blue", "purple")
                colors.forEach { c ->
                    FilterChip(
                        selected = noteColor == c,
                        onClick = { noteColor = c },
                        label = { Text(c) },
                    )
                }
            }

            // 备注
            OutlinedTextField(
                value = note,
                onValueChange = { note = it },
                label = { Text("备注") },
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 100.dp),
                maxLines = 8,
            )

            // 保存按钮
            Button(
                onClick = {
                    if (title.isNotBlank()) {
                        val now = SeqraDateFormats.timestamp.format(Instant.now())
                        val task = (existingTask ?: SeqraTask(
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
                        onSave(task)
                    }
                },
                modifier = Modifier.fillMaxWidth(),
                enabled = title.isNotBlank(),
            ) {
                Text("保存")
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
