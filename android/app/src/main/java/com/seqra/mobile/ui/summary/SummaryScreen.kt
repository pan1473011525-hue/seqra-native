package com.seqra.mobile.ui.summary

import android.widget.Toast
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.dueLocalDate
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.theme.SeqraSpacing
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
    val copyToClipboard: (String, String) -> Unit = { text, message ->
        clipboardManager.setText(AnnotatedString(text))
        Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
    }

    Scaffold(
        topBar = { SeqraTopBar(title = "任务总结", onBack = onBack) },
        bottomBar = {
            Surface(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 18.dp, vertical = 8.dp),
                shape = androidx.compose.foundation.shape.RoundedCornerShape(29.dp),
                color = MaterialTheme.colorScheme.surface.copy(alpha = 0.92f),
                shadowElevation = 8.dp,
                border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.42f)),
            ) {
                Row(
                    modifier = Modifier.padding(5.dp),
                    horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                ) {
                    TextButton(
                        onClick = {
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
                        modifier = Modifier
                            .weight(1f)
                            .height(46.dp),
                    ) {
                        Text("复制汇报文本", color = MaterialTheme.colorScheme.onSurface)
                    }
                    TextButton(
                        onClick = {
                            copyToClipboard(
                                buildTableText(grouped = grouped, statusOrder = statusOrder),
                                "已复制表格",
                            )
                        },
                        modifier = Modifier
                            .weight(1f)
                            .height(46.dp),
                    ) {
                        Text("复制表格", color = MaterialTheme.colorScheme.onSurface)
                    }
                }
            }
        },
    ) { padding ->
        LazyColumn(
            modifier = Modifier.padding(padding),
            contentPadding = PaddingValues(SeqraSpacing.lg),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        ) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                        SummaryPeriod.entries.forEach { item ->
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
                        TextButton(onClick = { referenceDate = period.move(referenceDate, -1) }) {
                            Text("<")
                        }
                        Text(period.labelFor(referenceDate), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                        TextButton(onClick = { referenceDate = period.move(referenceDate, 1) }) {
                            Text(">")
                        }
                    }
                }
            }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    SummaryStat("总计", "${filteredTasks.size}", modifier = Modifier.weight(1f))
                    SummaryStat("已完成", "$doneCount", modifier = Modifier.weight(1f))
                    SummaryStat("推进中", "${grouped[TaskStatus.IN_PROGRESS]?.size ?: 0}", modifier = Modifier.weight(1f))
                }
                Spacer(Modifier.height(SeqraSpacing.xs))
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                    SummaryStat("规划中", "${grouped[TaskStatus.PLANNING]?.size ?: 0}", modifier = Modifier.weight(1f))
                    SummaryStat("待开始", "${grouped[TaskStatus.TODO]?.size ?: 0}", modifier = Modifier.weight(1f))
                    SummaryStat("完成率", "$doneRate%", modifier = Modifier.weight(1f))
                }
            }
            if (filteredTasks.isEmpty()) {
                item {
                    Box(modifier = Modifier.fillMaxWidth().padding(vertical = SeqraSpacing.xl), contentAlignment = Alignment.Center) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("当前周期暂无任务", style = MaterialTheme.typography.titleMedium)
                            Text("有开始或截止时间的任务会出现在这里", color = MaterialTheme.colorScheme.secondary)
                        }
                    }
                }
            } else {
                statusOrder.forEach { status ->
                    val items = grouped[status].orEmpty()
                    if (items.isNotEmpty()) {
                        item {
                            Row {
                                Text(status.label, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                                Spacer(Modifier.width(SeqraSpacing.xs))
                                Text("${items.size}", color = MaterialTheme.colorScheme.secondary)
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
}

@Composable
private fun SummaryStat(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
        Text(label, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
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
