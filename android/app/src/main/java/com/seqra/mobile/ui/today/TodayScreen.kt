package com.seqra.mobile.ui.today

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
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
import com.seqra.mobile.ui.theme.SeqraSpacing
import java.time.LocalDate
import java.time.format.DateTimeFormatter

@Composable
fun TodayScreen(
    activeTasks: List<SeqraTask>,
    onOpenTask: (String) -> Unit,
    onSummary: () -> Unit,
) {
    var selectedDate by rememberSaveable { mutableStateOf(LocalDate.now()) }
    val todayItems = emptyList<SeqraTask>()
    val isToday = selectedDate == LocalDate.now()

    Scaffold(
        topBar = {
            Column(modifier = Modifier.padding(horizontal = SeqraSpacing.md, vertical = SeqraSpacing.sm)) {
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
                        TextButton(onClick = {}) {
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
                    Spacer(Modifier.height(SeqraSpacing.xs))
                    Text(
                        "今日排布数据接入后将在这里显示",
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding),
                contentPadding = PaddingValues(SeqraSpacing.md),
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
            }
        }
    }
}
