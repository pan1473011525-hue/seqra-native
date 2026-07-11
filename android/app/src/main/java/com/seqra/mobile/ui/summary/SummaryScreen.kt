package com.seqra.mobile.ui.summary

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.LocalDate
import java.time.temporal.WeekFields
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SummaryScreen(
    tasks: List<SeqraTask>,
    onBack: () -> Unit,
) {
    val activeTasks = tasks.filter { it.deletedAt == null }
    val completedTasks = activeTasks.filter { it.status == TaskStatus.DONE }
    val recentlyCompleted = completedTasks
        .sortedByDescending { it.updatedAt }
        .take(10)

    val today = LocalDate.now()
    val weekStart = today.with(WeekFields.of(Locale.getDefault()).dayOfWeek(), 1)
    val monthStart = today.withDayOfMonth(1)

    val thisWeekCompleted = completedTasks.count {
        runCatching { LocalDate.parse(it.updatedAt?.take(10)).isAfter(weekStart.minusDays(1)) }.getOrDefault(false)
    }
    val thisMonthCompleted = completedTasks.count {
        runCatching { LocalDate.parse(it.updatedAt?.take(10)).isAfter(monthStart.minusDays(1)) }.getOrDefault(false)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("任务统计") },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
            )
        },
    ) { padding ->
        LazyColumn(
            modifier = Modifier.padding(padding),
            contentPadding = PaddingValues(SeqraSpacing.md),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        ) {
            // Stats cards
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    StatCard(modifier = Modifier.weight(1f), label = "全部任务", value = "${activeTasks.size}")
                    StatCard(modifier = Modifier.weight(1f), label = "已完成", value = "${completedTasks.size}")
                    StatCard(modifier = Modifier.weight(1f), label = "进行中", value = "${activeTasks.size - completedTasks.size}")
                }
            }

            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    StatCard(modifier = Modifier.weight(1f), label = "本周完成", value = "$thisWeekCompleted")
                    StatCard(modifier = Modifier.weight(1f), label = "本月完成", value = "$thisMonthCompleted")
                }
            }

            // Recently completed
            if (recentlyCompleted.isNotEmpty()) {
                item {
                    Text("最近完成", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                }
                items(recentlyCompleted, key = { it.id }) { task ->
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier.padding(16.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(task.title, style = MaterialTheme.typography.bodyLarge)
                                Text(
                                    "${task.module} · 完成于 ${task.updatedAt?.take(10) ?: ""}",
                                    color = MaterialTheme.colorScheme.secondary,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                            AssistChip(
                                onClick = {},
                                label = { Text("已完成") },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun StatCard(
    modifier: Modifier = Modifier,
    label: String,
    value: String,
) {
    Card(modifier = modifier) {
        Column(
            modifier = Modifier.padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(value, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text(label, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
        }
    }
}
