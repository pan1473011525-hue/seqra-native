package com.seqra.mobile.ui.summary

import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.InsertChart
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.dueLocalDate
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.components.SeqraEmptyState
import com.seqra.mobile.ui.components.SeqraSegmentedControl
import com.seqra.mobile.ui.components.SeqraSummaryActionBar
import com.seqra.mobile.ui.components.SeqraLiquidBarController
import com.seqra.mobile.ui.components.SeqraLiquidScrollEffect
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters

private enum class SummaryPeriod(val label: String) {
    Week("周"),
    Month("月"),
    Quarter("季度"),
    Year("年"),
}

@Composable
fun SummaryScreen(
    tasks: List<SeqraTask>,
    liquidBarController: SeqraLiquidBarController,
    onBack: () -> Unit,
    onOpenTask: (String) -> Unit,
) {
    var period by rememberSaveable { mutableStateOf(SummaryPeriod.Week) }
    var referenceDate by rememberSaveable { mutableStateOf(LocalDate.now()) }
    val context = LocalContext.current
    val clipboardManager = LocalClipboardManager.current
    val activeTasks = tasks.filter { it.deletedAt == null }
    val bounds = period.bounds(referenceDate)
    val filteredTasks = activeTasks.filter { it.overlaps(bounds) }
    val grouped = filteredTasks.groupBy { it.status }
    val statusOrder = listOf(TaskStatus.DONE, TaskStatus.IN_PROGRESS, TaskStatus.PLANNING, TaskStatus.TODO)
    val doneCount = grouped[TaskStatus.DONE]?.size ?: 0
    val doneRate = if (filteredTasks.isEmpty()) 0 else doneCount * 100 / filteredTasks.size
    val listState = rememberLazyListState()
    val responsive = LocalSeqraResponsiveDimensions.current
    SeqraLiquidScrollEffect(listState, liquidBarController)
    val navigationInset = with(androidx.compose.ui.platform.LocalDensity.current) {
        androidx.compose.foundation.layout.WindowInsets.navigationBars.getBottom(this).toDp()
    }
    val contentBottomPadding = responsive.liquidBarExpandedHeight + navigationInset + responsive.sectionSpacing * 2
    val pageHorizontalPadding = if (responsive.screenHorizontalPadding < 16.dp) 20.dp else responsive.screenHorizontalPadding
    val copyToClipboard: (String, String) -> Unit = { text, message ->
        clipboardManager.setText(AnnotatedString(text))
        Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
    }

    Box(Modifier.fillMaxSize()) {
        Scaffold(
            containerColor = Color.Transparent,
            topBar = { SeqraTopBar(title = "任务总结", onBack = onBack) },
        ) { padding ->
            LazyColumn(
                modifier = Modifier.padding(padding).nestedScroll(liquidBarController.nestedScrollConnection),
                state = listState,
                contentPadding = PaddingValues(start = pageHorizontalPadding, top = responsive.sectionSpacing, end = pageHorizontalPadding, bottom = contentBottomPadding),
                verticalArrangement = Arrangement.spacedBy(responsive.itemSpacing),
            ) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    SeqraSegmentedControl(
                        SummaryPeriod.entries,
                        period,
                        { it.label },
                        { period = it },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        SummaryPeriodChevron(Icons.Filled.ChevronLeft, "上一周期") { referenceDate = period.move(referenceDate, -1) }
                        Text(period.labelFor(referenceDate), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                        SummaryPeriodChevron(Icons.Filled.ChevronRight, "下一周期") { referenceDate = period.move(referenceDate, 1) }
                    }
                }
            }
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    SummaryMetric("总计", "${filteredTasks.size}", Modifier.weight(1f))
                    SummaryMetric("已完成", "${grouped[TaskStatus.DONE]?.size ?: 0}", Modifier.weight(1f))
                    SummaryMetric("推进中", "${grouped[TaskStatus.IN_PROGRESS]?.size ?: 0}", Modifier.weight(1f))
                    SummaryMetric("规划中", "${grouped[TaskStatus.PLANNING]?.size ?: 0}", Modifier.weight(1f))
                    SummaryMetric("待开始", "${grouped[TaskStatus.TODO]?.size ?: 0}", Modifier.weight(1f))
                    SummaryMetric("完成率", "$doneRate%", Modifier.weight(1f))
                }
            }
            if (filteredTasks.isEmpty()) {
                item {
                    Box(modifier = Modifier.fillMaxWidth().padding(vertical = SeqraSpacing.xl), contentAlignment = Alignment.Center) {
                        SeqraEmptyState(Icons.Filled.InsertChart, "当前周期暂无任务", "有开始或截止时间的任务会出现在这里")
                    }
                }
            } else {
                statusOrder.forEach { status ->
                    val items = grouped[status].orEmpty()
                    if (items.isNotEmpty()) {
                        item {
                            Row {
                                Text(status.label, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold)
                                Spacer(Modifier.width(SeqraSpacing.xs))
                                Text("${items.size}", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
                            }
                        }
                        items(items, key = { it.id }) { task ->
                            SeqraTaskCard(task = task, onClick = { onOpenTask(task.id) })
                        }
                    }
                }
            }
            }
        }
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .windowInsetsPadding(androidx.compose.foundation.layout.WindowInsets.navigationBars)
                .fillMaxWidth()
                .padding(start = pageHorizontalPadding, end = pageHorizontalPadding, bottom = responsive.sectionSpacing),
            contentAlignment = Alignment.Center,
        ) {
        SeqraSummaryActionBar(
            collapsed = liquidBarController.state == com.seqra.mobile.ui.components.SeqraLiquidBarState.Collapsed,
            onCollapsedChange = { collapsed ->
                if (!collapsed) liquidBarController.expand()
            },
            onCopyReport = {
                copyToClipboard(
                    buildReportText(
                        period = period,
                        referenceDate = referenceDate,
                        bounds = bounds,
                        grouped = grouped,
                        statusOrder = statusOrder,
                        totalCount = filteredTasks.size,
                        doneCount = doneCount,
                        doneRate = doneRate,
                    ),
                    "已复制汇报文本",
                )
            },
            onCopyTable = {
                copyToClipboard(buildTableText(grouped = grouped, statusOrder = statusOrder), "已复制表格")
            },
            modifier = Modifier.widthIn(max = responsive.liquidBarMaxWidth).fillMaxWidth(),
        )
        }
    }
}

@Composable
private fun SummaryMetric(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier.padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(value, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, maxLines = 1)
        Text(label, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.labelSmall, textAlign = TextAlign.Center, maxLines = 1)
    }
}

@Composable
private fun SummaryPeriodChevron(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
) {
    Box(
        modifier = Modifier.size(48.dp).clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription, modifier = Modifier.size(30.dp), tint = MaterialTheme.colorScheme.primary)
    }
}

private fun SeqraTask.overlaps(bounds: ClosedRange<LocalDate>): Boolean {
    val start = com.seqra.mobile.data.model.SeqraDateFormats.parseDay(startDate)
    val end = dueLocalDate().coerceAtLeast(start)
    return !start.isAfter(bounds.endInclusive) && !end.isBefore(bounds.start)
}

private fun SummaryPeriod.bounds(anchor: LocalDate): ClosedRange<LocalDate> {
    return when (this) {
        SummaryPeriod.Week -> {
            val start = anchor.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
            start..start.plusDays(6)
        }
        SummaryPeriod.Month -> anchor.withDayOfMonth(1)..anchor.withDayOfMonth(anchor.lengthOfMonth())
        SummaryPeriod.Quarter -> {
            val startMonth = ((anchor.monthValue - 1) / 3) * 3 + 1
            val start = LocalDate.of(anchor.year, startMonth, 1)
            start..start.plusMonths(3).minusDays(1)
        }
        SummaryPeriod.Year -> LocalDate.of(anchor.year, 1, 1)..LocalDate.of(anchor.year, 12, 31)
    }
}

private fun SummaryPeriod.move(anchor: LocalDate, delta: Long): LocalDate {
    return when (this) {
        SummaryPeriod.Week -> anchor.plusWeeks(delta)
        SummaryPeriod.Month -> anchor.plusMonths(delta)
        SummaryPeriod.Quarter -> anchor.plusMonths(delta * 3)
        SummaryPeriod.Year -> anchor.plusYears(delta)
    }
}

private fun SummaryPeriod.labelFor(anchor: LocalDate): String {
    return when (this) {
        SummaryPeriod.Week -> {
            val range = bounds(anchor)
            "${range.start.monthValue}.${range.start.dayOfMonth} - ${range.endInclusive.monthValue}.${range.endInclusive.dayOfMonth}"
        }
        SummaryPeriod.Month -> "${anchor.year}年${anchor.monthValue}月"
        SummaryPeriod.Quarter -> "${anchor.year}年Q${((anchor.monthValue - 1) / 3) + 1}"
        SummaryPeriod.Year -> "${anchor.year}年"
    }
}

private fun buildReportText(
    period: SummaryPeriod,
    referenceDate: LocalDate,
    bounds: ClosedRange<LocalDate>,
    grouped: Map<TaskStatus, List<SeqraTask>>,
    statusOrder: List<TaskStatus>,
    totalCount: Int,
    doneCount: Int,
    doneRate: Int,
): String {
    val lines = mutableListOf<String>()
    lines += period.titleFor(referenceDate)
    lines += ""
    lines += "${bounds.start.formatReportDate()} - ${bounds.endInclusive.formatReportDate()}"
    lines += ""
    lines += "总计：$totalCount"
    lines += "已完成：$doneCount"
    statusOrder.filter { it != TaskStatus.DONE }.forEach { status ->
        lines += "${status.label}：${grouped[status]?.size ?: 0}"
    }
    lines += "完成率：$doneRate%"
    lines += ""

    statusOrder.forEach { status ->
        val items = grouped[status].orEmpty()
        if (items.isNotEmpty()) {
            lines += "【${status.label}】"
            items.forEachIndexed { index, task ->
                lines += listOf(
                    "${index + 1}. ${task.title}",
                    "   模块：${task.module}",
                    "   负责人：${task.owner}",
                    "   截止：${task.dueDate ?: "未定"}",
                    task.note?.takeIf { it.isNotBlank() }?.let { "   备注：${it.cleanCellText()}" },
                ).filterNotNull().joinToString("\n")
            }
            lines += ""
        }
    }
    return lines.joinToString("\n").trimEnd()
}

private fun buildTableText(
    grouped: Map<TaskStatus, List<SeqraTask>>,
    statusOrder: List<TaskStatus>,
): String {
    val lines = mutableListOf("名称\t模块\t负责人\t状态\t开始\t截止\t备注")
    statusOrder.forEach { status ->
        grouped[status].orEmpty().forEach { task ->
            lines += listOf(
                task.title,
                task.module,
                task.owner,
                task.status.label,
                task.startDate ?: "",
                task.dueDate ?: "",
                task.note.orEmpty(),
            ).joinToString("\t") { it.cleanCellText() }
        }
    }
    return lines.joinToString("\n")
}

private fun SummaryPeriod.titleFor(anchor: LocalDate): String {
    return when (this) {
        SummaryPeriod.Week -> "本周工作总结"
        SummaryPeriod.Month -> "${anchor.year}年${anchor.monthValue}月工作总结"
        SummaryPeriod.Quarter -> "${anchor.year}年第${((anchor.monthValue - 1) / 3) + 1}季度工作总结"
        SummaryPeriod.Year -> "${anchor.year}年度工作总结"
    }
}

private fun LocalDate.formatReportDate(): String = format(DateTimeFormatter.ofPattern("yyyy.M.d"))

private fun String.cleanCellText(): String =
    replace('\n', ' ')
        .replace('\t', ' ')
        .trim()
