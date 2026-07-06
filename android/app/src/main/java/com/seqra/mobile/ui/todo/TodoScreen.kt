package com.seqra.mobile.ui.todo

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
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
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.LocalDate

private enum class TodoFilter(val label: String) {
    All("全部"),
    InProgress("推进中"),
    Done("已完成"),
}

@Composable
fun TodoScreen(
    tasks: List<SeqraTask>,
    onOpenTask: (String) -> Unit,
) {
    var filter by rememberSaveable { mutableStateOf(TodoFilter.All) }
    val filtered = tasks
        .filter {
            when (filter) {
                TodoFilter.All -> true
                TodoFilter.InProgress -> it.status == TaskStatus.IN_PROGRESS || it.status == TaskStatus.PLANNING
                TodoFilter.Done -> it.status == TaskStatus.DONE
            }
        }
        .sortedBy { it.dueLocalDate() }
    val groups = groupedTodos(filtered)

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(SeqraSpacing.md),
        verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
    ) {
        item {
            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                Text("待办", style = MaterialTheme.typography.titleLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    TodoFilter.entries.forEach { item ->
                        FilterChip(
                            selected = filter == item,
                            onClick = { filter = item },
                            label = { Text(item.label, fontWeight = FontWeight.SemiBold) },
                        )
                    }
                }
            }
        }
        groups.forEach { (title, groupTasks) ->
            item {
                Text(title, style = MaterialTheme.typography.titleMedium)
            }
            items(groupTasks, key = { it.id }) { task ->
                SeqraTaskCard(task, onClick = { onOpenTask(task.id) })
            }
        }
    }
}

private fun groupedTodos(tasks: List<SeqraTask>): List<Pair<String, List<SeqraTask>>> {
    val today = LocalDate.now()
    val tomorrow = today.plusDays(1)
    val weekEnd = today.plusDays(7)
    val buckets = linkedMapOf(
        "今天截止" to tasks.filter { it.dueLocalDate() <= today },
        "明天截止" to tasks.filter { it.dueLocalDate() == tomorrow },
        "本周稍后" to tasks.filter { it.dueLocalDate() > tomorrow && it.dueLocalDate() <= weekEnd },
        "稍后" to tasks.filter { it.dueLocalDate() > weekEnd },
    )
    return buckets.filter { it.value.isNotEmpty() }.map { it.key to it.value }
}
