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
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.dueLocalDate
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.LocalDate

private enum class TodoFilter(val label: String) {
    All("全部"),
    Active("未完成"),
    Done("已完成"),
}

@Composable
fun TodoScreen(
    tasks: List<SeqraTask>,
    onOpenTask: (String) -> Unit,
) {
    var filter by rememberSaveable { mutableStateOf(TodoFilter.All) }
    var searchQuery by rememberSaveable { mutableStateOf("") }
    var selectedModule by rememberSaveable { mutableStateOf<String?>(null) }

    val modules = tasks.map { it.module }.distinct().sorted()

    val filtered = tasks
        .filter {
            val matchesFilter = when (filter) {
                TodoFilter.All -> true
                TodoFilter.Active -> it.status != TaskStatus.DONE
                TodoFilter.Done -> it.status == TaskStatus.DONE
            }
            val matchesSearch = searchQuery.isBlank() ||
                it.title.contains(searchQuery, ignoreCase = true) ||
                it.module.contains(searchQuery, ignoreCase = true) ||
                (it.note?.contains(searchQuery, ignoreCase = true) == true)
            val matchesModule = selectedModule == null || it.module == selectedModule
            matchesFilter && matchesSearch && matchesModule
        }
        .sortedBy { it.dueLocalDate() }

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
                Text("待办", style = MaterialTheme.typography.titleLarge)

                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    placeholder = { Text("搜索标题、模块、备注") },
                    leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
                )

                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TodoFilter.entries.forEach { item ->
                        FilterChip(
                            selected = filter == item,
                            onClick = { filter = item },
                            label = { Text(item.label, fontWeight = FontWeight.SemiBold) },
                        )
                    }
                }

                if (modules.isNotEmpty()) {
                    Text("模块", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.secondary)
                    Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        FilterChip(
                            selected = selectedModule == null,
                            onClick = { selectedModule = null },
                            label = { Text("全部", fontWeight = FontWeight.SemiBold) },
                        )
                        modules.forEach { m ->
                            FilterChip(
                                selected = selectedModule == m,
                                onClick = { selectedModule = if (selectedModule == m) null else m },
                                label = { Text("$m (${tasks.count { it.module == m && it.deletedAt == null }})") },
                            )
                        }
                    }
                }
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
                        Text(
                            title,
                            style = MaterialTheme.typography.titleMedium,
                            color = if (isOverdue) SeqraColors.danger else MaterialTheme.colorScheme.onSurface,
                            fontWeight = if (isOverdue) FontWeight.Bold else FontWeight.Normal,
                        )
                    }
                    items(groupTasks, key = { it.id }) { task ->
                        SeqraTaskCard(task, onClick = { onOpenTask(task.id) })
                    }
                }
            }
        }
    }
}

private fun groupedTodos(tasks: List<SeqraTask>): List<Pair<String, List<SeqraTask>>> {
    val today = LocalDate.now()
    val tomorrow = today.plusDays(1)
    val weekEnd = today.plusDays(7)
    val yesterday = today.minusDays(1)

    val buckets = linkedMapOf(
        "已逾期" to tasks.filter { it.dueLocalDate() <= yesterday },
        "今天截止" to tasks.filter { it.dueLocalDate() == today },
        "明天截止" to tasks.filter { it.dueLocalDate() == tomorrow },
        "本周稍后" to tasks.filter { it.dueLocalDate() > tomorrow && it.dueLocalDate() <= weekEnd },
        "稍后" to tasks.filter { it.dueLocalDate() > weekEnd },
    )
    return buckets.filter { it.value.isNotEmpty() }.map { it.key to it.value }
}
