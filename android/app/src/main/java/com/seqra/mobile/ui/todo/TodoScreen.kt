package com.seqra.mobile.ui.todo

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.dueLocalDate
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

private enum class TodoFilter(val label: String) {
    All("全部"),
    Planning("规划中"),
    Active("推进中"),
}

private enum class TodoSortMode(val label: String) {
    Deadline("截止日期"),
    CreatedAt("创建时间"),
    Priority("优先级"),
    UpdatedAt("更新时间"),
}

@Composable
fun TodoScreen(
    tasks: List<SeqraTask>,
    onOpenTask: (String) -> Unit,
) {
    var filter by rememberSaveable { mutableStateOf(TodoFilter.All) }
    var searchQuery by rememberSaveable { mutableStateOf("") }
    var showSearchDialog by rememberSaveable { mutableStateOf(false) }
    var sortMode by rememberSaveable { mutableStateOf(TodoSortMode.Deadline) }
    var showSortMenu by rememberSaveable { mutableStateOf(false) }

    val filtered = tasks
        .filter {
            if (it.deletedAt != null || it.status == TaskStatus.DONE) {
                return@filter false
            }
            val matchesFilter = when (filter) {
                TodoFilter.All -> true
                TodoFilter.Planning -> it.status == TaskStatus.TODO || it.status == TaskStatus.PLANNING
                TodoFilter.Active -> it.status == TaskStatus.IN_PROGRESS
            }
            val matchesSearch = searchQuery.isBlank() ||
                it.title.contains(searchQuery, ignoreCase = true) ||
                it.module.contains(searchQuery, ignoreCase = true) ||
                it.owner.contains(searchQuery, ignoreCase = true)
            matchesFilter && matchesSearch
        }
        .sortedWith(sortMode.comparator())

    val groups = groupedTodos(filtered)

    Scaffold(
        topBar = {
            Column(
                modifier = Modifier.padding(
                    start = SeqraSpacing.md,
                    end = SeqraSpacing.md,
                    top = SeqraSpacing.md,
                ),
                verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("待办", style = MaterialTheme.typography.titleLarge)
                        Text(
                            "按 deadline 自动分组，先处理最紧的任务",
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                    IconButton(onClick = { showSearchDialog = true }) {
                        Icon(Icons.Filled.Search, contentDescription = "搜索待办")
                    }
                    Box {
                        IconButton(onClick = { showSortMenu = true }) {
                            Icon(Icons.AutoMirrored.Filled.Sort, contentDescription = "切换排序")
                        }
                        DropdownMenu(
                            expanded = showSortMenu,
                            onDismissRequest = { showSortMenu = false },
                        ) {
                            TodoSortMode.entries.forEach { mode ->
                                DropdownMenuItem(
                                    text = { Text(mode.label) },
                                    onClick = {
                                        sortMode = mode
                                        showSortMenu = false
                                    },
                                )
                            }
                        }
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TodoFilter.entries.forEach { item ->
                        FilterChip(
                            selected = filter == item,
                            onClick = { filter = item },
                            label = { Text(item.label, fontWeight = FontWeight.SemiBold) },
                        )
                    }
                }
                Text("排序：${sortMode.label}", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
            }
        },
    ) { padding ->
        if (filtered.isEmpty()) {
            Box(
                modifier = Modifier
                    .padding(padding)
                    .fillMaxSize(),
                contentAlignment = androidx.compose.ui.Alignment.Center,
            ) {
                Text(
                    "没有匹配的任务",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyLarge,
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding),
                contentPadding = PaddingValues(horizontal = SeqraSpacing.md),
                verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                groups.forEach { (title, groupTasks) ->
                    item {
                        val isOverdue = title == "已逾期"
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                        ) {
                            Text(
                                title,
                                style = MaterialTheme.typography.titleMedium,
                                color = if (isOverdue) SeqraColors.danger else MaterialTheme.colorScheme.onSurface,
                                fontWeight = if (isOverdue) FontWeight.Bold else FontWeight.Normal,
                            )
                            Text(
                                "${groupTasks.size}",
                                color = MaterialTheme.colorScheme.secondary,
                                style = MaterialTheme.typography.bodyMedium,
                            )
                        }
                    }
                    items(groupTasks, key = { it.id }) { task ->
                        SeqraTaskCard(task, onClick = { onOpenTask(task.id) })
                    }
                }
            }
        }
    }

    if (showSearchDialog) {
        AlertDialog(
            onDismissRequest = { showSearchDialog = false },
            title = { Text("搜索待办") },
            text = {
                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    singleLine = true,
                    label = { Text("任务、模块、负责人") },
                )
            },
            dismissButton = {
                TextButton(onClick = { searchQuery = "" }) {
                    Text("清除")
                }
            },
            confirmButton = {
                TextButton(onClick = { showSearchDialog = false }) {
                    Text("完成")
                }
            },
        )
    }
}

private fun TodoSortMode.comparator(): Comparator<SeqraTask> {
    return when (this) {
        TodoSortMode.Deadline -> compareBy<SeqraTask> { it.dueLocalDate() }.thenBy { it.title }
        TodoSortMode.CreatedAt -> compareBy<SeqraTask> { SeqraDateFormats.parseInstant(it.createdAt) }.thenBy { it.dueLocalDate() }
        TodoSortMode.Priority -> compareByDescending<SeqraTask> { it.priority?.ordinal ?: -1 }.thenBy { it.dueLocalDate() }
        TodoSortMode.UpdatedAt -> compareByDescending<SeqraTask> { SeqraDateFormats.parseInstant(it.updatedAt) }.thenBy { it.dueLocalDate() }
    }
}

private fun groupedTodos(tasks: List<SeqraTask>): List<Pair<String, List<SeqraTask>>> {
    val today = LocalDate.now()
    val weekEnd = today.with(TemporalAdjusters.nextOrSame(DayOfWeek.SUNDAY))

    val buckets = linkedMapOf(
        "已逾期" to tasks.filter { it.dueLocalDate() < today },
        "今日" to tasks.filter { it.dueLocalDate() == today },
        "本周稍后" to tasks.filter { it.dueLocalDate() > today && it.dueLocalDate() <= weekEnd },
        "以后" to tasks.filter { it.dueLocalDate() > weekEnd },
    )
    return buckets.filter { it.value.isNotEmpty() }.map { it.key to it.value }
}
