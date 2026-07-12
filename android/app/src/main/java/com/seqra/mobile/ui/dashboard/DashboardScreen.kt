package com.seqra.mobile.ui.dashboard

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.dueLocalDate
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.components.SeqraTaskCardDensity
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

private enum class BoardPeriod(val label: String) {
    Week("周"),
    Month("月"),
    Quarter("季度"),
    All("全览"),
}

private enum class BoardSortMode(val label: String) {
    Deadline("按截止日期"),
    Priority("按优先级"),
    Status("按进度"),
}

private enum class BoardCompletionFilter(val label: String) {
    Unfinished("未完成"),
    Done("已完成"),
}

@Composable
fun DashboardScreen(
    activeTasks: List<SeqraTask>,
    onNewTask: () -> Unit,
    onOpenTask: (String) -> Unit,
) {
    var period by rememberSaveable { mutableStateOf(BoardPeriod.Week) }
    var sortMode by rememberSaveable { mutableStateOf(BoardSortMode.Deadline) }
    var completionFilter by rememberSaveable { mutableStateOf(BoardCompletionFilter.Unfinished) }
    var searchQuery by rememberSaveable { mutableStateOf("") }
    var showSearchDialog by rememberSaveable { mutableStateOf(false) }

    val today = LocalDate.now()
    val periodTasks = activeTasks
        .filter { period.includes(it, today) }
        .filter {
            when (completionFilter) {
                BoardCompletionFilter.Unfinished -> it.status != TaskStatus.DONE
                BoardCompletionFilter.Done -> it.status == TaskStatus.DONE
            }
        }
        .filter {
            searchQuery.isBlank() ||
                it.title.contains(searchQuery, ignoreCase = true) ||
                it.module.contains(searchQuery, ignoreCase = true) ||
                it.owner.contains(searchQuery, ignoreCase = true)
        }
        .sortedWith(sortMode.comparator())

    Scaffold(
        topBar = {
            Column(modifier = Modifier.padding(horizontal = SeqraSpacing.lg, vertical = SeqraSpacing.sm)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("任务看板", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                        Text(
                            period.subtitle(today),
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                    IconButton(onClick = { showSearchDialog = true }) {
                        Icon(Icons.Filled.Search, contentDescription = "搜索任务")
                    }
                    IconButton(onClick = { sortMode = sortMode.next() }) {
                        Icon(Icons.AutoMirrored.Filled.Sort, contentDescription = "切换排序")
                    }
                    IconButton(onClick = onNewTask) {
                        Icon(Icons.Filled.Add, contentDescription = "新建任务")
                    }
                }
                Spacer(Modifier.height(SeqraSpacing.sm))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                ) {
                    BoardPeriod.entries.forEach { item ->
                        FilterChip(
                            selected = period == item,
                            onClick = { period = item },
                            label = { Text(item.label) },
                        )
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(sortMode.label, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                    FilterChip(
                        selected = true,
                        onClick = { completionFilter = completionFilter.next() },
                        label = { Text(completionFilter.label) },
                    )
                }
            }
        },
    ) { padding ->
        if (periodTasks.isEmpty()) {
            Box(
                modifier = Modifier
                    .padding(padding)
                    .fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("这个周期暂无任务", style = MaterialTheme.typography.titleMedium)
                    Text(
                        if (searchQuery.isBlank()) "点击右上角 + 创建任务" else "请调整搜索、周期或完成状态筛选",
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding),
                contentPadding = PaddingValues(horizontal = SeqraSpacing.lg, vertical = SeqraSpacing.xs),
                verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                item {
                    Text("周期任务", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                }
                items(periodTasks, key = { it.id }) { task ->
                    SeqraTaskCard(task = task, density = SeqraTaskCardDensity.Board, onClick = { onOpenTask(task.id) })
                }
            }
        }
    }

    if (showSearchDialog) {
        AlertDialog(
            onDismissRequest = { showSearchDialog = false },
            title = { Text("搜索任务") },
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

private fun BoardPeriod.includes(task: SeqraTask, anchor: LocalDate): Boolean {
    if (this == BoardPeriod.All) return true
    val start = task.startLocalDate()
    val end = task.dueLocalDate().coerceAtLeast(start)
    val range = dateRange(anchor)
    return !start.isAfter(range.endInclusive) && !end.isBefore(range.start)
}

private fun BoardPeriod.dateRange(anchor: LocalDate): ClosedRange<LocalDate> {
    return when (this) {
        BoardPeriod.Week -> {
            val weekStart = anchor.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
            weekStart..weekStart.plusDays(6)
        }
        BoardPeriod.Month -> anchor.withDayOfMonth(1)..anchor.withDayOfMonth(anchor.lengthOfMonth())
        BoardPeriod.Quarter -> {
            val quarterStartMonth = ((anchor.monthValue - 1) / 3) * 3 + 1
            val start = LocalDate.of(anchor.year, quarterStartMonth, 1)
            start..start.plusMonths(3).minusDays(1)
        }
        BoardPeriod.All -> LocalDate.MIN..LocalDate.MAX
    }
}

private fun BoardPeriod.subtitle(anchor: LocalDate): String {
    return when (this) {
        BoardPeriod.Week -> {
            val range = dateRange(anchor)
            "${range.start.monthValue}.${range.start.dayOfMonth} - ${range.endInclusive.monthValue}.${range.endInclusive.dayOfMonth}"
        }
        BoardPeriod.Month -> "${anchor.year}年${anchor.monthValue}月"
        BoardPeriod.Quarter -> "${anchor.year} Q${((anchor.monthValue - 1) / 3) + 1}"
        BoardPeriod.All -> "全部未删除任务"
    }
}

private fun BoardPeriod.next(): BoardPeriod {
    val all = BoardPeriod.entries
    return all[(all.indexOf(this) + 1) % all.size]
}

private fun BoardSortMode.next(): BoardSortMode {
    val all = BoardSortMode.entries
    return all[(all.indexOf(this) + 1) % all.size]
}

private fun BoardSortMode.comparator(): Comparator<SeqraTask> {
    return when (this) {
        BoardSortMode.Deadline -> compareBy<SeqraTask> { it.dueLocalDate() }.thenBy { it.title }
        BoardSortMode.Priority -> compareByDescending<SeqraTask> { it.priority?.ordinal ?: -1 }.thenBy { it.dueLocalDate() }
        BoardSortMode.Status -> compareBy<SeqraTask> { it.status.ordinal }.thenBy { it.dueLocalDate() }
    }
}

private fun BoardCompletionFilter.next(): BoardCompletionFilter {
    val all = BoardCompletionFilter.entries
    return all[(all.indexOf(this) + 1) % all.size]
}

private fun SeqraTask.startLocalDate(): LocalDate = com.seqra.mobile.data.model.SeqraDateFormats.parseDay(startDate)
