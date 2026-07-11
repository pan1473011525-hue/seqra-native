package com.seqra.mobile.ui.dashboard

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Today
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.ui.components.SeqraQuickActionCard
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.LocalDate

@Composable
fun DashboardScreen(
    activeTasks: List<SeqraTask>,
    onNewTask: () -> Unit,
    onOpenTask: (String) -> Unit,
    onToday: () -> Unit,
    onTodo: () -> Unit,
    onSummary: () -> Unit,
) {
    val today = LocalDate.now()
    val todayTasks = activeTasks.filter { it.dueDate == today.toString() }
    val recentTasks = activeTasks
        .sortedByDescending { it.updatedAt }
        .take(5)

    Scaffold(
        topBar = {
            // Fixed header: title + "+" button
            Column(modifier = Modifier.padding(horizontal = SeqraSpacing.md, vertical = SeqraSpacing.sm)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("序格", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                        Text(
                            today.toString(),
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                    IconButton(onClick = onNewTask) {
                        Icon(Icons.Filled.Add, contentDescription = "新建任务")
                    }
                }
                Spacer(Modifier.height(SeqraSpacing.sm))
                // Quick actions — fixed below header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                ) {
                    SeqraQuickActionCard(
                        modifier = Modifier.weight(1f),
                        icon = Icons.Filled.Today,
                        title = "今日",
                        subtitle = "${todayTasks.size} 项",
                        onClick = onToday,
                    )
                    SeqraQuickActionCard(
                        modifier = Modifier.weight(1f),
                        icon = null,
                        title = "待办",
                        subtitle = "${activeTasks.size} 项",
                        onClick = onTodo,
                    )
                    SeqraQuickActionCard(
                        modifier = Modifier.weight(1f),
                        icon = null,
                        title = "统计",
                        subtitle = "",
                        onClick = onSummary,
                    )
                }
            }
        },
    ) { padding ->
        if (activeTasks.isEmpty()) {
            Box(
                modifier = Modifier
                    .padding(padding)
                    .fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("暂无任务", style = MaterialTheme.typography.titleMedium)
                    Text(
                        "点击右上角 + 创建第一个任务",
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding),
                contentPadding = PaddingValues(horizontal = SeqraSpacing.md, vertical = SeqraSpacing.xs),
                verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                if (todayTasks.isNotEmpty()) {
                    item {
                        Text("今日任务", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    }
                    items(todayTasks, key = { it.id }) { task ->
                        SeqraTaskCard(task = task, onClick = { onOpenTask(task.id) })
                    }
                }
                if (recentTasks.isNotEmpty()) {
                    item {
                        Text("最近任务", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    }
                    items(recentTasks, key = { it.id }) { task ->
                        SeqraTaskCard(task = task, onClick = { onOpenTask(task.id) })
                    }
                }
            }
        }
    }
}
