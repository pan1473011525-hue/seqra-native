package com.seqra.mobile.ui.today

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.LocalDate
import java.time.format.DateTimeFormatter

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TodayScreen(
    activeTasks: List<SeqraTask>,
    dailyPlacements: List<DailyTaskPlacement>,
    onOpenTask: (String) -> Unit,
    onSummary: () -> Unit,
    onAddDailyPlacement: (String, String) -> Unit,
    onRemoveDailyPlacement: (String, String, String) -> Unit,
) {
    var selectedDate by rememberSaveable { mutableStateOf(LocalDate.now()) }
    var showAddSheet by rememberSaveable { mutableStateOf(false) }
    val dateString = selectedDate.format(DateTimeFormatter.ISO_LOCAL_DATE)
    val todayItems = remember(activeTasks, dailyPlacements, dateString) {
        dailyPlacements
            .filter { it.date == dateString && it.deletedAt == null }
            .sortedBy { it.sortOrder }
            .mapNotNull { placement ->
                activeTasks.firstOrNull { task -> task.id == placement.taskId }
                    ?.let { task -> TodayPlacementItem(placement, task) }
            }
    }
    val isToday = selectedDate == LocalDate.now()

    Scaffold(
        topBar = {
            Column(modifier = Modifier.padding(horizontal = SeqraSpacing.lg, vertical = SeqraSpacing.sm)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        Text("今日任务", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                        if (todayItems.isNotEmpty()) {
                            Text("${todayItems.size} 项", color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.bodyMedium)
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        TextButton(onClick = onSummary) {
                            Text("任务总结", fontWeight = FontWeight.SemiBold)
                        }
                        TextButton(onClick = { showAddSheet = true }) {
                            Text("添加", fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
                Spacer(Modifier.height(SeqraSpacing.sm))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TextButton(onClick = { selectedDate = selectedDate.minusDays(1) }) {
                        Text("<")
                    }
                    TextButton(onClick = { selectedDate = LocalDate.now() }) {
                        Text(selectedDate.format(DateTimeFormatter.ofPattern("yyyy年M月d日")))
                    }
                    TextButton(onClick = { selectedDate = selectedDate.plusDays(1) }) {
                        Text(">")
                    }
                }
            }
        },
    ) { padding ->
        if (todayItems.isEmpty()) {
            Box(
                modifier = Modifier
                    .padding(padding)
                    .fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(if (isToday) "今天还没有任务" else "当天没有任务", style = MaterialTheme.typography.titleMedium)
                    Text(
                        "稍后可以从任务看板加入今日任务",
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding),
                contentPadding = PaddingValues(SeqraSpacing.lg),
                verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                item {
                    Text(
                        "${todayItems.size} 项今日任务",
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.primary,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
                items(todayItems, key = { it.placement.id }) { item ->
                    Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        SeqraTaskCard(
                            task = item.task,
                            onClick = { onOpenTask(item.task.id) },
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.End,
                        ) {
                            TextButton(
                                onClick = {
                                    onRemoveDailyPlacement(item.placement.id, item.placement.date, item.task.id)
                                },
                            ) {
                                Text("从今日移除")
                            }
                        }
                    }
                }
            }
        }
    }

    if (showAddSheet) {
        AddToDailyBoardSheet(
            date = dateString,
            tasks = activeTasks,
            todayPlacements = dailyPlacements.filter { it.date == dateString && it.deletedAt == null },
            onDismiss = { showAddSheet = false },
            onAdd = { taskId ->
                onAddDailyPlacement(dateString, taskId)
                showAddSheet = false
            },
        )
    }
}

private data class TodayPlacementItem(
    val placement: DailyTaskPlacement,
    val task: SeqraTask,
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AddToDailyBoardSheet(
    date: String,
    tasks: List<SeqraTask>,
    todayPlacements: List<DailyTaskPlacement>,
    onDismiss: () -> Unit,
    onAdd: (String) -> Unit,
) {
    var searchText by rememberSaveable { mutableStateOf("") }
    val alreadyAddedIds = remember(todayPlacements) {
        todayPlacements.map { it.taskId }.toSet()
    }
    val availableTasks = remember(tasks, alreadyAddedIds) {
        tasks.filter { task ->
            task.deletedAt == null &&
                task.status != TaskStatus.DONE &&
                !alreadyAddedIds.contains(task.id)
        }
    }
    val filteredTasks = remember(availableTasks, searchText) {
        val query = searchText.trim().lowercase()
        if (query.isBlank()) {
            availableTasks
        } else {
            availableTasks.filter { task ->
                task.title.lowercase().contains(query) ||
                    task.module.lowercase().contains(query) ||
                    task.owner.lowercase().contains(query)
            }
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = SeqraSpacing.lg)
                .padding(bottom = SeqraSpacing.lg),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column {
                    Text("添加到今日", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    Text(date, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
                }
                TextButton(onClick = onDismiss) {
                    Text("关闭")
                }
            }

            OutlinedTextField(
                value = searchText,
                onValueChange = { searchText = it },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                label = { Text("搜索任务") },
            )

            if (filteredTasks.isEmpty()) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 180.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Text(
                        if (searchText.isBlank()) "暂无可添加任务" else "未找到匹配任务",
                        style = MaterialTheme.typography.titleMedium,
                    )
                    Text(
                        if (searchText.isBlank()) "所有未完成任务已在今日列表中" else "请尝试其他关键词",
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            } else {
                LazyColumn(
                    modifier = Modifier.heightIn(max = 460.dp),
                    verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs),
                ) {
                    items(filteredTasks, key = { it.id }) { task ->
                        ListItem(
                            headlineContent = {
                                Text(
                                    task.title,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            },
                            supportingContent = {
                                Text(
                                    listOf(task.module, task.owner).filter { it.isNotBlank() }.joinToString(" · "),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            },
                            trailingContent = {
                                TextButton(onClick = { onAdd(task.id) }) {
                                    Text("添加")
                                }
                            },
                        )
                    }
                }
            }
        }
    }
}
