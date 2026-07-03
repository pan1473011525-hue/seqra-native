package com.seqra.mobile.ui.board

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.ui.components.SeqraTaskCard
import com.seqra.mobile.ui.theme.SeqraSpacing

private enum class BoardRange(val label: String) {
    Week("周"),
    Month("月"),
    Quarter("季度"),
    All("全览"),
}

@Composable
fun BoardScreen(
    tasks: List<SeqraTask>,
    onNewTask: () -> Unit,
    onOpenTask: (String) -> Unit,
) {
    var selectedRange by rememberSaveable { mutableStateOf(BoardRange.Week) }

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(SeqraSpacing.md),
        verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
    ) {
        item {
            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("任务看板", style = MaterialTheme.typography.titleLarge)
                        Text("6/29 - 7/5", color = MaterialTheme.colorScheme.secondary)
                    }
                    IconButton(onClick = {}) { Icon(Icons.Filled.Search, contentDescription = "搜索") }
                    IconButton(onClick = {}) { Icon(Icons.AutoMirrored.Filled.Sort, contentDescription = "排序") }
                    IconButton(onClick = onNewTask) { Icon(Icons.Filled.Add, contentDescription = "新增") }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    BoardRange.entries.forEach { range ->
                        FilterChip(
                            selected = selectedRange == range,
                            onClick = { selectedRange = range },
                            label = { Text(range.label, fontWeight = FontWeight.SemiBold) },
                        )
                    }
                }
            }
        }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("周期任务", style = MaterialTheme.typography.titleMedium)
                Text(
                    "按当前周期展示任务卡片，后续接入真实周期筛选。",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
        }
        items(tasks, key = { it.id }) { task ->
            SeqraTaskCard(task, onClick = { onOpenTask(task.id) })
        }
    }
}
