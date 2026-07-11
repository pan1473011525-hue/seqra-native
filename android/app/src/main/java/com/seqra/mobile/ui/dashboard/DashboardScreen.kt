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
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.LocalDate

@OptIn(ExperimentalMaterial3Api::class)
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

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(SeqraSpacing.md),
        verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
    ) {
        // Header
        item {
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
        }

        // Quick actions
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                QuickActionCard(
                    modifier = Modifier.weight(1f),
                    icon = Icons.Filled.Today,
                    title = "今日",
                    subtitle = "${todayTasks.size} 项",
                    onClick = onToday,
                )
                QuickActionCard(
                    modifier = Modifier.weight(1f),
                    icon = null,
                    title = "待办",
                    subtitle = "${activeTasks.size} 项",
                    onClick = onTodo,
                )
                QuickActionCard(
                    modifier = Modifier.weight(1f),
                    icon = null,
                    title = "统计",
                    subtitle = "",
                    onClick = onSummary,
                )
            }
        }

        // Today's tasks
        if (todayTasks.isNotEmpty()) {
            item {
                Text("今日任务", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            }
            items(todayTasks, key = { it.id }) { task ->
                SeqraTaskCard(task = task, onClick = { onOpenTask(task.id) })
            }
        }

        // Recent tasks
        if (recentTasks.isNotEmpty()) {
            item {
                Text("最近任务", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            }
            items(recentTasks, key = { it.id }) { task ->
                SeqraTaskCard(task = task, onClick = { onOpenTask(task.id) })
            }
        }

        // Empty state
        if (activeTasks.isEmpty()) {
            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 48.dp),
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
            }
        }
    }
}

@Composable
private fun QuickActionCard(
    modifier: Modifier = Modifier,
    icon: androidx.compose.ui.graphics.vector.ImageVector?,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    Card(
        modifier = modifier,
        onClick = onClick,
    ) {
        Column(
            modifier = Modifier.padding(12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (icon != null) {
                Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                Spacer(Modifier.height(4.dp))
            }
            Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
            if (subtitle.isNotBlank()) {
                Text(subtitle, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}
