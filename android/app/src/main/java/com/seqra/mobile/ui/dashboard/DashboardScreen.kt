package com.seqra.mobile.ui.dashboard

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.border
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.dueLocalDate
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.components.SeqraTaskCardDensity
import com.seqra.mobile.ui.components.SeqraSwipeActionCard
import com.seqra.mobile.ui.components.SeqraSwipeActionType
import com.seqra.mobile.ui.components.SeqraCapsuleButton
import com.seqra.mobile.ui.components.SeqraHeaderIconButton
import com.seqra.mobile.ui.components.SeqraEmptyState
import com.seqra.mobile.ui.components.SeqraCompactPopover
import com.seqra.mobile.ui.components.SeqraSegmentedControl
import com.seqra.mobile.ui.components.SeqraSearchField
import com.seqra.mobile.ui.components.SeqraLiquidBarController
import com.seqra.mobile.ui.components.SeqraLiquidScrollEffect
import com.seqra.mobile.ui.components.SeqraLiquidBarPauseEffect
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.LocalSeqraWindowInfo
import com.seqra.mobile.ui.theme.SeqraWindowWidthClass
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
    liquidBarController: SeqraLiquidBarController,
    contentBottomPadding: Dp = 0.dp,
    onNewTask: () -> Unit,
    onOpenTask: (String) -> Unit,
    onDeleteTask: (String) -> Unit,
) {
    var period by rememberSaveable { mutableStateOf(BoardPeriod.Week) }
    var sortMode by rememberSaveable { mutableStateOf(BoardSortMode.Deadline) }
    var completionFilter by rememberSaveable { mutableStateOf(BoardCompletionFilter.Unfinished) }
    var searchQuery by rememberSaveable { mutableStateOf("") }
    var showSearchDialog by rememberSaveable { mutableStateOf(false) }
    var showSortPopover by rememberSaveable { mutableStateOf(false) }
    var showCompletionPopover by rememberSaveable { mutableStateOf(false) }
    var completionPopoverAnchor by remember { mutableStateOf(IntRect.Zero) }
    val listState = rememberLazyListState()
    val responsive = LocalSeqraResponsiveDimensions.current
    val windowInfo = LocalSeqraWindowInfo.current
    SeqraLiquidScrollEffect(listState, liquidBarController)
    SeqraLiquidBarPauseEffect(liquidBarController, showSearchDialog || showSortPopover || showCompletionPopover)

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
                it.owner.contains(searchQuery, ignoreCase = true) ||
                it.note.orEmpty().contains(searchQuery, ignoreCase = true)
        }
        .sortedWith(sortMode.comparator())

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
                    Column(modifier = Modifier.weight(1f)) {
                        Text("任务看板", style = if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) MaterialTheme.typography.titleLarge else MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                        Text(
                            period.subtitle(today),
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                    SeqraHeaderIconButton(Icons.Filled.Search, "搜索任务", onClick = { showSearchDialog = true })
                    Box {
                        SeqraHeaderIconButton(Icons.AutoMirrored.Filled.Sort, "排序", onClick = { showSortPopover = true })
                        SeqraCompactPopover(showSortPopover, { showSortPopover = false }) {
                            BoardSortMode.entries.forEach { mode ->
                                SeqraCapsuleButton(mode.label, { sortMode = mode; showSortPopover = false }, selected = sortMode == mode)
                            }
                        }
                    }
                    SeqraHeaderIconButton(Icons.Filled.Add, "新建任务", onClick = onNewTask)
                }
                Spacer(Modifier.height(responsive.itemSpacing))
                SeqraSegmentedControl(
                    items = BoardPeriod.entries,
                    selected = period,
                    label = { it.label },
                    onSelected = { period = it },
                    modifier = Modifier.fillMaxWidth(),
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("排序：${sortMode.label}", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold)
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
                SeqraEmptyState(Icons.Filled.Search, "这个周期暂无任务", if (searchQuery.isBlank()) "点击右上角 + 创建任务" else "请调整搜索、周期或完成状态筛选")
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding).nestedScroll(liquidBarController.nestedScrollConnection),
                state = listState,
                contentPadding = PaddingValues(start = responsive.screenHorizontalPadding, top = responsive.itemSpacing, end = responsive.screenHorizontalPadding, bottom = contentBottomPadding),
                verticalArrangement = Arrangement.spacedBy(responsive.itemSpacing),
            ) {
                item {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            "周期任务",
                            style = MaterialTheme.typography.labelLarge,
                            color = MaterialTheme.colorScheme.secondary,
                            fontWeight = FontWeight.SemiBold,
                        )
                        Box(
                            modifier = Modifier
                                .heightIn(min = 44.dp)
                                .onGloballyPositioned { coord ->
                                    val bounds = coord.boundsInWindow()
                                    completionPopoverAnchor = IntRect(
                                        bounds.left.toInt(),
                                        bounds.top.toInt(),
                                        bounds.right.toInt(),
                                        bounds.bottom.toInt(),
                                    )
                                }
                                .clickable(
                                    interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() },
                                    indication = null,
                                    onClick = { showCompletionPopover = true },
                                ),
                            contentAlignment = Alignment.Center,
                        ) {
                            Row(
                            modifier = Modifier
                                    .height(36.dp)
                                    .clip(androidx.compose.foundation.shape.RoundedCornerShape(50))
                                    .background(MaterialTheme.colorScheme.primary.copy(alpha = .12f))
                                    .border(1.dp, MaterialTheme.colorScheme.primary.copy(alpha = .18f), androidx.compose.foundation.shape.RoundedCornerShape(50))
                                    .padding(horizontal = 12.dp),
                                horizontalArrangement = Arrangement.Center,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    completionFilter.label,
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.primary,
                                )
                                Spacer(Modifier.width(2.dp))
                                Icon(Icons.Filled.ExpandMore, contentDescription = null, modifier = Modifier.size(16.dp), tint = MaterialTheme.colorScheme.primary)
                            }
                            SeqraCompactPopover(
                                expanded = showCompletionPopover,
                                onDismiss = { showCompletionPopover = false },
                                anchorBounds = completionPopoverAnchor,
                            ) {
                                BoardCompletionFilter.entries.forEach { filter ->
                                    SeqraCapsuleButton(
                                        filter.label,
                                        { completionFilter = filter; showCompletionPopover = false },
                                        selected = completionFilter == filter,
                                    )
                                }
                            }
                        }
                    }
                }
                items(periodTasks, key = { it.id }) { task ->
                    SeqraSwipeActionCard(
                        actionType = SeqraSwipeActionType.DELETE,
                        onAction = { onDeleteTask(task.id) },
                    ) {
                        SeqraTaskCard(task = task, density = SeqraTaskCardDensity.Board, onClick = { onOpenTask(task.id) })
                    }
                }
            }
        }
    }

    if (showSearchDialog) {
        AlertDialog(
            onDismissRequest = { showSearchDialog = false },
            title = { Text("搜索任务") },
            text = {
                SeqraSearchField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    placeholder = "任务、模块、负责人、备注",
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            dismissButton = {
                SeqraCapsuleButton("清除", { searchQuery = "" })
            },
            confirmButton = {
                SeqraCapsuleButton("完成", { showSearchDialog = false }, selected = true)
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

private fun BoardSortMode.comparator(): Comparator<SeqraTask> {
    return when (this) {
        BoardSortMode.Deadline -> compareBy<SeqraTask> { it.dueLocalDate() }.thenBy { it.title }
        BoardSortMode.Priority -> compareByDescending<SeqraTask> { it.priority?.ordinal ?: -1 }.thenBy { it.dueLocalDate() }
        BoardSortMode.Status -> compareBy<SeqraTask> { it.status.ordinal }.thenBy { it.dueLocalDate() }
    }
}

private fun SeqraTask.startLocalDate(): LocalDate = com.seqra.mobile.data.model.SeqraDateFormats.parseDay(startDate)
