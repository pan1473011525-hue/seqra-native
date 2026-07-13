package com.seqra.mobile.ui.today

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.components.SeqraCapsuleButton
import com.seqra.mobile.ui.components.SeqraCircleIconButton
import com.seqra.mobile.ui.components.SeqraEmptyState
import com.seqra.mobile.ui.components.SeqraSwipeActionRow
import com.seqra.mobile.ui.components.SeqraSurface
import com.seqra.mobile.ui.components.SeqraDateBar
import com.seqra.mobile.ui.components.SeqraSearchField
import com.seqra.mobile.ui.components.SeqraLiquidBarController
import com.seqra.mobile.ui.components.SeqraLiquidScrollEffect
import com.seqra.mobile.ui.components.SeqraLiquidBarPauseEffect
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import java.time.LocalDate
import java.time.format.DateTimeFormatter

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TodayScreen(
    activeTasks: List<SeqraTask>,
    dailyPlacements: List<DailyTaskPlacement>,
    liquidBarController: SeqraLiquidBarController,
    contentBottomPadding: Dp = 0.dp,
    onOpenTask: (String) -> Unit,
    onSummary: () -> Unit,
    onAddDailyPlacement: (String, String) -> Unit,
    onRemoveDailyPlacement: (String, String, String) -> Unit,
    pendingDailyPlacementCount: Int = 0,
    failedDailyPlacementCount: Int = 0,
    onRetryDailyPlacementSync: () -> Unit = {},
    onReorderDailyPlacement: (String, List<String>) -> Unit = { _, _ -> },
) {
    var selectedDate by rememberSaveable { mutableStateOf(LocalDate.now()) }
    var showAddSheet by rememberSaveable { mutableStateOf(false) }
    val listState = rememberLazyListState()
    val responsive = LocalSeqraResponsiveDimensions.current
    SeqraLiquidScrollEffect(listState, liquidBarController)
    SeqraLiquidBarPauseEffect(liquidBarController, showAddSheet)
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
        modifier = Modifier.fillMaxSize(),
        containerColor = Color.Transparent,
        contentWindowInsets = WindowInsets.statusBars,
        topBar = {
            Column(modifier = Modifier.padding(horizontal = responsive.screenHorizontalPadding, vertical = responsive.screenTopPadding)) {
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
                    if (pendingDailyPlacementCount > 0 || failedDailyPlacementCount > 0) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.End,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                if (failedDailyPlacementCount > 0) "同步失败 · ${pendingDailyPlacementCount} 项待同步" else "${pendingDailyPlacementCount} 项待同步",
                                color = if (failedDailyPlacementCount > 0) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.primary,
                                style = MaterialTheme.typography.labelMedium,
                            )
                            if (failedDailyPlacementCount > 0) {
                                Spacer(Modifier.width(SeqraSpacing.xs))
                                SeqraCapsuleButton("重试", onRetryDailyPlacementSync, compact = true)
                            }
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        SeqraCapsuleButton("任务总结", onSummary)
                        SeqraCapsuleButton("添加", { showAddSheet = true }, icon = Icons.Filled.Add)
                    }
                }
                Spacer(Modifier.height(SeqraSpacing.sm))
                SeqraDateBar(
                    label = selectedDate.format(DateTimeFormatter.ofPattern("yyyy年M月d日")),
                    onPrevious = { selectedDate = selectedDate.minusDays(1) },
                    onToday = { selectedDate = LocalDate.now() },
                    onNext = { selectedDate = selectedDate.plusDays(1) },
                )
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
                SeqraEmptyState(Icons.Filled.CalendarMonth, if (isToday) "今天还没有任务" else "当天没有任务", "稍后可以从任务看板加入今日任务")
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding).nestedScroll(liquidBarController.nestedScrollConnection),
                state = listState,
                contentPadding = PaddingValues(
                    start = responsive.screenHorizontalPadding,
                    top = responsive.sectionSpacing,
                    end = responsive.screenHorizontalPadding,
                    bottom = contentBottomPadding,
                ),
                verticalArrangement = Arrangement.spacedBy(responsive.itemSpacing),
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
                    val itemIndex = todayItems.indexOfFirst { it.placement.id == item.placement.id }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        SeqraSwipeActionRow(
                            modifier = Modifier.weight(1f),
                            onSwiped = { onRemoveDailyPlacement(item.placement.id, item.placement.date, item.task.id) },
                        ) {
                            SeqraTaskCard(
                                task = item.task,
                                onClick = { onOpenTask(item.task.id) },
                            )
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            SeqraCircleIconButton(
                                Icons.Filled.KeyboardArrowUp,
                                "上移 ${item.task.title}",
                                enabled = itemIndex > 0,
                                onClick = {
                                    val ids = todayItems.map { it.placement.id }.toMutableList()
                                    ids[itemIndex] = ids[itemIndex - 1].also { ids[itemIndex - 1] = ids[itemIndex] }
                                    onReorderDailyPlacement(dateString, ids)
                                },
                            )
                            SeqraCircleIconButton(
                                Icons.Filled.KeyboardArrowDown,
                                "下移 ${item.task.title}",
                                enabled = itemIndex >= 0 && itemIndex < todayItems.lastIndex,
                                onClick = {
                                    val ids = todayItems.map { it.placement.id }.toMutableList()
                                    ids[itemIndex] = ids[itemIndex + 1].also { ids[itemIndex + 1] = ids[itemIndex] }
                                    onReorderDailyPlacement(dateString, ids)
                                },
                            )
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
                SeqraCapsuleButton("关闭", onDismiss)
            }

            SeqraSearchField(
                value = searchText,
                onValueChange = { searchText = it },
                modifier = Modifier.fillMaxWidth(),
                placeholder = "搜索任务",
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
                            SeqraSurface {
                                Row(Modifier.fillMaxWidth().padding(SeqraSpacing.sm), verticalAlignment = Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) {
                                        Text(task.title, maxLines = 2, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.SemiBold)
                                        Text(listOf(task.module, task.owner).filter { it.isNotBlank() }.joinToString(" · "), maxLines = 1, overflow = TextOverflow.Ellipsis, color = MaterialTheme.colorScheme.secondary)
                                    }
                                    SeqraCapsuleButton("添加", { onAdd(task.id) }, selected = true)
                                }
                            }
                    }
                }
            }
        }
    }
}
