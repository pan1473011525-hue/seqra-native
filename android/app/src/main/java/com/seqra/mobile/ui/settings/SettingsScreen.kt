package com.seqra.mobile.ui.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CloudDownload
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.viewmodel.SyncUiState

@Composable
fun SettingsScreen(
    state: SyncUiState,
    onServerInput: (String) -> Unit,
    onSaveServer: () -> Unit,
    onTestConnection: () -> Unit,
    onTestPairingAddress: (String, String) -> Unit,
    onSavePairingAddress: (String, String) -> Unit,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onRecycleBin: () -> Unit,
    onFeedbackShown: () -> Unit,
) {
    val snackbarHostState = remember { SnackbarHostState() }
    var showPairingDialog by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(state.feedbackMessage) {
        state.feedbackMessage?.let {
            snackbarHostState.showSnackbar(it)
            onFeedbackShown()
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        SnackbarHost(hostState = snackbarHostState)
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = SeqraSpacing.md),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
        ) {
            item {
                Text(
                    "设置",
                    modifier = Modifier.padding(top = SeqraSpacing.sm, bottom = SeqraSpacing.xs),
                    style = MaterialTheme.typography.titleLarge,
                )
            }
            item {
                PairedComputerCard(
                    state = state,
                    onTestConnection = onTestConnection,
                )
            }
            item {
                SettingsSection("任务同步") {
                    SettingsInlineRow(
                        icon = Icons.Filled.CloudDownload,
                        title = "拉取任务",
                        subtitle = "从电脑拉取最新任务到手机",
                        actionTitle = "拉取",
                        enabled = !state.isWorking,
                        primary = true,
                        onAction = onPullTasks,
                    )
                    SettingsInlineRow(
                        icon = Icons.Filled.CloudUpload,
                        title = "推送到电脑",
                        subtitle = if (state.hasLocalChanges) {
                            "有 ${state.pendingCount} 项本地修改待推送"
                        } else {
                            "将手机任务变更推送到电脑"
                        },
                        actionTitle = "推送",
                        enabled = !state.isWorking,
                        onAction = onPushTasks,
                    )
                    SettingsInlineRow(
                        icon = Icons.Filled.Link,
                        title = "配对电脑",
                        subtitle = "手动输入或更换电脑端 IP / 端口",
                        actionTitle = "配对",
                        enabled = !state.isWorking,
                        onAction = { showPairingDialog = true },
                    )
                }
            }
            item {
                SettingsSection("数据") {
                    SettingsInlineRow(Icons.Filled.Delete, "回收站", "${state.deletedTasks.size} 项", "查看", onAction = onRecycleBin)
                }
            }
            item {
                SettingsSection("通用") {
                    SettingsInlineRow(Icons.Filled.DarkMode, "外观设置", "跟随系统，后续接入完整主题切换", null)
                    SettingsInlineRow(Icons.Filled.Notifications, "通知设置", "本地提醒", null)
                    SettingsInlineRow(Icons.Filled.Info, "关于我们", "序格 Android v1.4.1", null)
                }
            }
        }
    }

    if (showPairingDialog) {
        PairingDialog(
            state = state,
            onDismiss = { showPairingDialog = false },
            onTestConnection = onTestPairingAddress,
            onSave = { ip, port ->
                onSavePairingAddress(ip, port)
                showPairingDialog = false
            },
        )
    }
}

@Composable
private fun PairedComputerCard(
    state: SyncUiState,
    onTestConnection: () -> Unit,
) {
    SeqraPanel(
        contentPadding = SeqraSpacing.lg,
        verticalSpacing = SeqraSpacing.md,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .size(58.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.13f)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    Icons.Filled.Link,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(29.dp),
                )
            }
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(if (state.isPaired) "已配对电脑" else "未配对电脑", style = MaterialTheme.typography.titleMedium)
                Text(
                    state.pairing.hostPort.ifBlank { "尚未保存电脑地址" },
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            AssistChip(
                onClick = onTestConnection,
                enabled = !state.isWorking && state.isPaired,
                label = { Text(state.connectionStatus.label) },
                leadingIcon = {
                    if (state.isWorking) {
                        CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                    } else {
                        Icon(Icons.Filled.Refresh, contentDescription = null)
                    }
                },
            )
        }
        val statusColor = if (state.lastError == null) SeqraColors.success else SeqraColors.danger
        Text(
            text = listOfNotNull(state.lastError ?: state.lastStatus, state.lastPullText).joinToString(" · "),
            color = statusColor,
            style = MaterialTheme.typography.bodyMedium,
        )
    }
}

@Composable
private fun SettingsSection(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
        Text(
            title,
            modifier = Modifier.padding(start = SeqraSpacing.xs, top = SeqraSpacing.sm),
            style = MaterialTheme.typography.labelMedium,
            color = SeqraColors.tertiaryText,
            fontWeight = FontWeight.Bold,
        )
        SeqraPanel(
            contentPadding = 0.dp,
            verticalSpacing = 0.dp,
        ) {
            content()
        }
    }
}

@Composable
private fun SettingsInlineRow(
    icon: ImageVector,
    title: String,
    subtitle: String,
    actionTitle: String? = null,
    enabled: Boolean = true,
    primary: Boolean = false,
    onAction: (() -> Unit)? = null,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = SeqraSpacing.md, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(38.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(rowTint(icon).copy(alpha = 0.13f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = rowTint(icon), modifier = Modifier.size(21.dp))
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall)
            Text(subtitle, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
        }
        if (actionTitle != null && onAction != null) {
            if (primary) {
                Button(onClick = onAction, enabled = enabled) {
                    Text(actionTitle, fontWeight = FontWeight.SemiBold)
                }
            } else {
                OutlinedButton(onClick = onAction, enabled = enabled) {
                    Text(actionTitle, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
private fun PairingDialog(
    state: SyncUiState,
    onDismiss: () -> Unit,
    onTestConnection: (String, String) -> Unit,
    onSave: (String, String) -> Unit,
) {
    var ip by rememberSaveable(state.pairing.hostPort) { mutableStateOf(state.pairing.ip) }
    var port by rememberSaveable(state.pairing.hostPort) { mutableStateOf(state.pairing.port.ifBlank { "3100" }) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("配对电脑") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                Text(
                    "输入电脑端局域网地址。扫码配对和自动发现尚未实装。",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                )
                OutlinedTextField(
                    value = ip,
                    onValueChange = { ip = it.trim() },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    label = { Text("IP") },
                    placeholder = { Text("10.100.31.188") },
                )
                OutlinedTextField(
                    value = port,
                    onValueChange = { port = it.filter(Char::isDigit).take(5) },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    label = { Text("端口") },
                    placeholder = { Text("3100") },
                )
                if (!state.lastError.isNullOrBlank()) {
                    Text(state.lastError, color = SeqraColors.danger, style = MaterialTheme.typography.bodyMedium)
                }
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("取消")
            }
        },
        confirmButton = {
            Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                TextButton(onClick = { onTestConnection(ip, port) }, enabled = !state.isWorking) {
                    Text("测试连接")
                }
                Button(onClick = { onSave(ip, port) }, enabled = !state.isWorking) {
                    Text("保存")
                }
            }
        },
    )
}

@Composable
private fun rowTint(icon: ImageVector): Color = when (icon) {
    Icons.Filled.CloudDownload -> MaterialTheme.colorScheme.primary
    Icons.Filled.CloudUpload -> SeqraColors.success
    Icons.Filled.Link -> MaterialTheme.colorScheme.tertiary
    Icons.Filled.Delete -> SeqraColors.danger
    Icons.Filled.Notifications -> SeqraColors.warning
    else -> MaterialTheme.colorScheme.secondary
}
