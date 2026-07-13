package com.seqra.mobile.ui.editor

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.clickable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.widthIn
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
import com.seqra.mobile.ui.components.SeqraFormTextField
import com.seqra.mobile.ui.components.SeqraSurface
import com.seqra.mobile.ui.theme.ColorPresetMapper
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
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
                EditorFieldRow("任务名称") {
                    EditorTextCapsuleField(
                        value = title,
                        onValueChange = { title = it.take(11) },
                    )
                }
                EditorFieldRow("模块") {
                    Box(
                        modifier = Modifier
                            .wrapContentWidth()
                            .onGloballyPositioned { coordinates ->
                                val bounds = coordinates.boundsInWindow()
                                moduleAnchorBounds = IntRect(bounds.left.toInt(), bounds.top.toInt(), bounds.right.toInt(), bounds.bottom.toInt())
                            },
                    ) {
                        EditorInfoCapsule(
                            text = module.ifBlank { "暂无模块" },
                            onClick = { if (moduleNames.isNotEmpty()) showModulePicker = !showModulePicker },
                            enabled = moduleNames.isNotEmpty(),
                            modifier = Modifier.wrapContentWidth(),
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
                }
                EditorFieldRow("负责人") {
                    EditorTextCapsuleField(
                        value = owner,
                        onValueChange = { owner = it.take(11) },
                    )
                }
                EditorFieldRow("开始日期") {
                    EditorInfoCapsule("$startDate", { showStartDatePicker = true }, modifier = Modifier.wrapContentWidth())
                }
                EditorFieldRow("截止日期") {
                    EditorInfoCapsule("$dueDate", { showDueDatePicker = true }, modifier = Modifier.wrapContentWidth())
                }
            }

            EditorSection("状态") {
                Text("优先级", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskPriority.entries.forEach { p ->
                        EditorOptionButton(
                            text = p.label,
                            color = priorityColor(p),
                            selected = priority == p,
                            onClick = { priority = p },
                            modifier = Modifier.width(76.dp),
                        )
                    }
                }
                Text("进度", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TaskStatus.entries.forEach { s ->
                        EditorOptionButton(
                            text = s.label,
                            color = statusColor(s),
                            selected = status == s,
                            onClick = { status = s },
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
                Text("卡片颜色", style = MaterialTheme.typography.labelLarge)
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    ColorPresetMapper.presets.chunked(3).forEach { row ->
                        Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                            row.forEach { preset ->
                                EditorOptionButton(
                                    text = preset.displayName,
                                    onClick = { noteColor = preset.key },
                                    color = preset.accent,
                                    backgroundColor = preset.background,
                                    selected = noteColor == preset.key,
                                    modifier = Modifier.weight(1f),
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
        SeqraDatePickerDialog(
            state = dpState,
            onDismiss = { showStartDatePicker = false },
            onConfirm = {
                dpState.selectedDateMillis?.let { millis ->
                    startDate = Instant.ofEpochMilli(millis)
                        .atZone(java.time.ZoneOffset.UTC)
                        .toLocalDate()
                        .format(DateTimeFormatter.ISO_LOCAL_DATE)
                }
                showStartDatePicker = false
            },
        )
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
        SeqraDatePickerDialog(
            state = dpState,
            onDismiss = { showDueDatePicker = false },
            onConfirm = {
                dpState.selectedDateMillis?.let { millis ->
                    dueDate = Instant.ofEpochMilli(millis)
                        .atZone(java.time.ZoneOffset.UTC)
                        .toLocalDate()
                        .format(DateTimeFormatter.ISO_LOCAL_DATE)
                }
                showDueDatePicker = false
            },
        )
    }
}

@Composable
private fun EditorFieldRow(
    label: String,
    content: @Composable () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, modifier = Modifier.width(80.dp), style = MaterialTheme.typography.labelLarge)
        Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
            content()
        }
    }
}

@Composable
private fun EditorInfoCapsule(
    text: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    modifier: Modifier = Modifier,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    Box(
        modifier = modifier
            .heightIn(min = dimensions.buttonMinTouchHeight)
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        SeqraSurface(
            modifier = Modifier.wrapContentWidth().heightIn(min = dimensions.buttonVisualHeight),
            shape = RoundedCornerShape(14.dp),
            cardBackground = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = if (enabled) .72f else .40f),
            stroke = MaterialTheme.colorScheme.outline.copy(alpha = if (enabled) .22f else .14f),
            shadow = 0.dp,
        ) {
            Text(
                text = text,
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp),
                style = MaterialTheme.typography.labelMedium,
                color = if (enabled) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurface.copy(alpha = .50f),
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                maxLines = 1,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun EditorTextCapsuleField(
    value: String,
    onValueChange: (String) -> Unit,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    Box(
        modifier = Modifier
            .wrapContentWidth()
            .heightIn(min = dimensions.buttonMinTouchHeight),
        contentAlignment = Alignment.Center,
    ) {
        SeqraSurface(
            modifier = Modifier.wrapContentWidth().heightIn(min = dimensions.buttonVisualHeight),
            shape = RoundedCornerShape(14.dp),
            cardBackground = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = .72f),
            stroke = MaterialTheme.colorScheme.outline.copy(alpha = .22f),
            shadow = 0.dp,
        ) {
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = MaterialTheme.typography.labelMedium.copy(
                    color = MaterialTheme.colorScheme.onSurface,
                    fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                    textAlign = androidx.compose.ui.text.style.TextAlign.End,
                ),
                modifier = Modifier
                    .padding(horizontal = 14.dp, vertical = 6.dp),
            )
        }
    }
}

@Composable
private fun EditorOptionButton(
    text: String,
    color: Color,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    backgroundColor: Color? = null,
) {
    Box(
        modifier = modifier.height(48.dp),
        contentAlignment = Alignment.Center,
    ) {
        SeqraSurface(
            modifier = Modifier.fillMaxWidth().height(32.dp),
            shape = RoundedCornerShape(14.dp),
            cardBackground = backgroundColor ?: color.copy(alpha = if (selected) .24f else .12f),
            stroke = if (selected) color.copy(alpha = .62f) else color.copy(alpha = .28f),
            shadow = 0.dp,
            onClick = onClick,
        ) {
            Box(Modifier.fillMaxSize().padding(horizontal = 8.dp), contentAlignment = Alignment.Center) {
                Text(
                    text,
                    color = MaterialTheme.colorScheme.onSurface,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun priorityColor(priority: TaskPriority): Color = when (priority) {
    TaskPriority.HIGH -> SeqraColors.danger
    TaskPriority.MEDIUM -> SeqraColors.warning
    TaskPriority.LOW -> SeqraColors.success
}

@Composable
private fun statusColor(status: TaskStatus): Color = when (status) {
    TaskStatus.TODO -> MaterialTheme.colorScheme.secondary
    TaskStatus.PLANNING -> MaterialTheme.colorScheme.primary
    TaskStatus.IN_PROGRESS -> SeqraColors.warning
    TaskStatus.DONE -> SeqraColors.success
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SeqraDatePickerDialog(
    state: DatePickerState,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            modifier = Modifier.wrapContentSize(),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                modifier = Modifier.widthIn(max = 420.dp).wrapContentHeight().padding(8.dp),
            ) {
                DatePicker(state = state, showModeToggle = false)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                ) {
                    SeqraCapsuleButton("取消", onDismiss, compact = true)
                    SeqraCapsuleButton("确定", onConfirm, selected = true, compact = true)
                }
            }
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

@Composable
private fun EditorSection(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    Text(title, style = MaterialTheme.typography.titleMedium)
    Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm), content = content)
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
