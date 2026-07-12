package com.seqra.mobile.ui.recyclebin

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DeleteForever
import androidx.compose.material.icons.filled.Restore
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.theme.SeqraSpacing

@Composable
fun RecycleBinScreen(
    deletedTasks: List<SeqraTask>,
    onRestore: (String) -> Unit,
    onPermanentlyDelete: (String) -> Unit,
    onBack: () -> Unit,
) {
    Scaffold(
        topBar = { SeqraTopBar(title = "回收站 (${deletedTasks.size})", onBack = onBack) },
    ) { padding ->
        if (deletedTasks.isEmpty()) {
            Box(
                modifier = Modifier
                    .padding(padding)
                    .fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Text("回收站为空", style = MaterialTheme.typography.bodyLarge)
            }
        } else {
            LazyColumn(
                modifier = Modifier.padding(padding),
                contentPadding = PaddingValues(SeqraSpacing.md),
                verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs),
            ) {
                items(deletedTasks, key = { it.id }) { task ->
                    SeqraPanel {
                        Column {
                            Text(
                                text = task.title,
                                style = MaterialTheme.typography.titleMedium,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Spacer(Modifier.height(SeqraSpacing.xxs))
                            Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                                Text(
                                    text = task.module,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                                Text(
                                    text = "删除于 ${task.deletedAt?.take(10) ?: ""}",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.error,
                                )
                            }
                            Spacer(Modifier.height(SeqraSpacing.xs))
                            Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                                OutlinedButton(onClick = { onRestore(task.id) }) {
                                    Icon(Icons.Filled.Restore, contentDescription = null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(SeqraSpacing.xxs))
                                    Text("恢复")
                                }
                                OutlinedButton(
                                    onClick = { onPermanentlyDelete(task.id) },
                                    colors = ButtonDefaults.outlinedButtonColors(
                                        contentColor = MaterialTheme.colorScheme.error,
                                    ),
                                ) {
                                    Icon(Icons.Filled.DeleteForever, contentDescription = null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(SeqraSpacing.xxs))
                                    Text("永久删除")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
