package com.seqra.mobile.ui.today

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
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
fun TodayScreen(
    activeTasks: List<SeqraTask>,
    onNewTask: () -> Unit,
    onOpenTask: (String) -> Unit,
    onBack: () -> Unit,
) {
    val today = LocalDate.now().toString()
    val todayTasks = activeTasks.filter { it.dueDate == today }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("今日任务") },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    IconButton(onClick = onNewTask) {
                        Icon(Icons.Filled.Add, contentDescription = "新建")
                    }
                },
            )
        },
    ) { padding ->
        if (todayTasks.isEmpty()) {
            Box(
                modifier = Modifier
                    .padding(padding)
                    .fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("今日暂无任务", style = MaterialTheme.typography.titleMedium)
                    Text(
                        "创建新任务时将截止日期设为今天",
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
                        "${todayTasks.size} 项今日任务",
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.primary,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
                items(todayTasks, key = { it.id }) { task ->
                    SeqraTaskCard(task = task, onClick = { onOpenTask(task.id) })
                }
            }
        }
    }
}
