package com.seqra.mobile.ui.sync

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CloudDownload
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.data.model.ConnectionState
import com.seqra.mobile.viewmodel.SyncUiState

@Composable
fun SyncScreen(
    state: SyncUiState,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onBack: () -> Unit,
) {
    val statusColor = when (state.connectionState) {
        ConnectionState.CONNECTED -> SeqraColors.success
        ConnectionState.CHECKING -> SeqraColors.warning
        else -> SeqraColors.danger
    }

    Scaffold(
        topBar = { SeqraTopBar(title = "同步", onBack = onBack) },
    ) { padding ->
        Column(
            modifier = Modifier
                .padding(padding)
                .fillMaxSize()
                .padding(SeqraSpacing.md),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        ) {
            SeqraPanel {
                Column(modifier = Modifier.fillMaxWidth()) {
                    Text("连接状态", style = MaterialTheme.typography.titleMedium)
                    Text(
                        state.connectionState.label,
                        style = MaterialTheme.typography.titleLarge,
                        color = statusColor,
                        fontWeight = FontWeight.Bold,
                    )
                    if (state.isPaired) {
                        Text(
                            state.pairing.hostPort,
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    } else {
                        Text(
                            "请先在设置中配对电脑",
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                    if (!state.lastHealth.isNullOrBlank()) {
                        Text(
                            state.lastHealth,
                            color = MaterialTheme.colorScheme.secondary,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                    state.lastCheckedAt?.let { checkedAt ->
                        Text("最后检测：$checkedAt", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
                    }
                }
            }

            SeqraPanel {
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    Text("同步信息", style = MaterialTheme.typography.titleMedium)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text("待推送", style = MaterialTheme.typography.bodyLarge)
                        Text("${state.pendingCount} 项", fontWeight = FontWeight.SemiBold)
                    }
                    if (!state.lastPullText.isNullOrBlank()) {
                        Text(state.lastPullText, color = MaterialTheme.colorScheme.secondary)
                    }
                    if (!state.lastStatus.isNullOrBlank()) {
                        Text(state.lastStatus, color = MaterialTheme.colorScheme.secondary)
                    }
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                Button(
                    onClick = onPullTasks,
                    modifier = Modifier.weight(1f),
                    enabled = state.isPaired && !state.isWorking,
                ) {
                    Icon(Icons.Filled.CloudDownload, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(SeqraSpacing.xs))
                    Text("拉取")
                }
                Button(
                    onClick = onPushTasks,
                    modifier = Modifier.weight(1f),
                    enabled = state.isPaired && !state.isWorking && state.hasLocalChanges,
                ) {
                    Icon(Icons.Filled.CloudUpload, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(SeqraSpacing.xs))
                    Text("推送")
                }
            }

            if (!state.lastError.isNullOrBlank()) {
                Text(
                    state.lastError,
                    color = SeqraColors.danger,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
        }
    }
}
