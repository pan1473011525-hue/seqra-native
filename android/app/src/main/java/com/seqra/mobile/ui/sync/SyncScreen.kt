package com.seqra.mobile.ui.sync

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CloudDownload
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.viewmodel.ConnectionStatus
import com.seqra.mobile.viewmodel.SyncUiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SyncScreen(
    state: SyncUiState,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onBack: () -> Unit,
) {
    val statusColor = when (state.connectionStatus) {
        ConnectionStatus.CONNECTED -> SeqraColors.success
        ConnectionStatus.CHECKING -> SeqraColors.warning
        else -> SeqraColors.danger
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("同步") },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .padding(padding)
                .fillMaxSize()
                .padding(SeqraSpacing.md),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.md),
        ) {
            // Connection status
            SeqraPanel {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(
                        state.connectionStatus.label,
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
                }
            }

            // Sync stats
            SeqraPanel {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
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

            // Sync actions
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Button(
                    onClick = onPullTasks,
                    modifier = Modifier.weight(1f),
                    enabled = state.isPaired && !state.isWorking,
                ) {
                    Icon(Icons.Filled.CloudDownload, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(8.dp))
                    Text("拉取")
                }
                Button(
                    onClick = onPushTasks,
                    modifier = Modifier.weight(1f),
                    enabled = state.isPaired && !state.isWorking && state.hasLocalChanges,
                ) {
                    Icon(Icons.Filled.CloudUpload, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(8.dp))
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
