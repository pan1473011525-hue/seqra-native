package com.seqra.mobile.ui.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CloudDownload
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.ui.window.Dialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Dp
import com.seqra.mobile.ui.components.SeqraPanel
import com.seqra.mobile.ui.components.SeqraCapsuleButton
import com.seqra.mobile.ui.components.SeqraSurface
import com.seqra.mobile.ui.components.SeqraSearchField
import com.seqra.mobile.ui.components.SeqraLiquidBarController
import com.seqra.mobile.ui.components.SeqraLiquidScrollEffect
import com.seqra.mobile.ui.components.SeqraLiquidBarPauseEffect
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.data.model.ConnectionState
import com.seqra.mobile.viewmodel.SyncUiState

@Composable
fun SettingsScreen(
    state: SyncUiState,
    liquidBarController: SeqraLiquidBarController,
    contentBottomPadding: Dp = 0.dp,
    onServerInput: (String) -> Unit,
    onSaveServer: () -> Unit,
    onTestConnection: () -> Unit,
    onTestPairingAddress: (String, String) -> Unit,
    onSavePairingAddress: (String, String) -> Unit,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onRetryDailyPlacementSync: () -> Unit,
    onRecycleBin: () -> Unit,
    onFeedbackShown: () -> Unit,
) {
    val snackbarHostState = remember { SnackbarHostState() }
    var showPairingDialog by rememberSaveable { mutableStateOf(false) }
    val listState = rememberLazyListState()
    SeqraLiquidScrollEffect(listState, liquidBarController)
    SeqraLiquidBarPauseEffect(liquidBarController, showPairingDialog)

    LaunchedEffect(state.feedbackMessage) {
        state.feedbackMessage?.let {
            snackbarHostState.showSnackbar(it)
            onFeedbackShown()
        }
    }

    Column(modifier = Modifier.fillMaxSize().background(Color.Transparent)) {
        SnackbarHost(hostState = snackbarHostState)
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = SeqraSpacing.md)
                .nestedScroll(liquidBarController.nestedScrollConnection),
            state = listState,
            contentPadding = PaddingValues(bottom = contentBottomPadding),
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
                    SettingsDivider()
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
                    if (state.pendingDailyPlacementCount > 0 || state.failedDailyPlacementCount > 0) {
                        SettingsDivider()
                        SettingsInlineRow(
                            icon = Icons.Filled.Refresh,
                            title = "今日任务",
                            subtitle = if (state.failedDailyPlacementCount > 0) {
                                "同步失败，${state.pendingDailyPlacementCount} 项待重试"
                            } else {
                                "${state.pendingDailyPlacementCount} 项待同步"
                            },
                            actionTitle = "重试",
                            enabled = !state.isWorking,
                            onAction = onRetryDailyPlacementSync,
                        )
                    }
                    SettingsDivider()
                    SettingsInlineRow(
                        icon = Icons.Filled.DesktopWindows,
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
                    SettingsDivider()
                    SettingsInlineRow(Icons.Filled.Notifications, "通知设置", "本地提醒", null)
                    SettingsDivider()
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
                    Icons.Filled.DesktopWindows,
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
            SeqraCapsuleButton("重新检测", onTestConnection, enabled = !state.isWorking && state.isPaired, icon = Icons.Filled.Refresh)
        }
        val statusColor = when (state.connectionState) {
            ConnectionState.CONNECTED -> SeqraColors.success
            ConnectionState.CHECKING -> SeqraColors.warning
            ConnectionState.IDLE,
            ConnectionState.UNCONFIGURED -> MaterialTheme.colorScheme.secondary
            ConnectionState.DISCONNECTED,
            ConnectionState.ERROR -> SeqraColors.danger
        }
        Text(
            text = "状态：${state.connectionState.label}",
            color = statusColor,
            style = MaterialTheme.typography.bodyMedium,
        )
        Text(
            text = listOfNotNull(state.lastError ?: state.lastStatus, state.lastPullText).joinToString(" · "),
            color = statusColor,
            style = MaterialTheme.typography.bodyMedium,
        )
        state.lastCheckedAt?.let { checkedAt ->
            Text("最后检测：$checkedAt", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall)
        }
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
        SeqraSurface(
            shape = RoundedCornerShape(26.dp),
            shadow = 2.dp,
        ) {
            Column {
            content()
            }
        }
    }
}

@Composable
private fun SettingsDivider() {
    Box(
        Modifier.fillMaxWidth().padding(start = 54.dp).height(1.dp)
            .background(MaterialTheme.colorScheme.outline.copy(alpha = .14f)),
    )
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
            SeqraCapsuleButton(actionTitle, onAction, enabled = enabled, selected = primary)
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

    Dialog(onDismissRequest = onDismiss) {
        SeqraSurface(
            modifier = Modifier.fillMaxWidth().padding(24.dp),
            shape = RoundedCornerShape(26.dp),
            shadow = 8.dp,
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                Text("配对电脑", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                Text(
                    "输入电脑端局域网地址。扫码配对和自动发现尚未实装。",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                )
                SeqraSearchField(
                    value = ip,
                    onValueChange = { ip = it.trim() },
                    modifier = Modifier.fillMaxWidth(),
                    placeholder = "IP，例如 10.100.31.188",
                )
                SeqraSearchField(
                    value = port,
                    onValueChange = { port = it.filter(Char::isDigit).take(5) },
                    modifier = Modifier.fillMaxWidth(),
                    placeholder = "端口，例如 3100",
                )
                if (!state.lastError.isNullOrBlank()) {
                    Text(state.lastError, color = SeqraColors.danger, style = MaterialTheme.typography.bodyMedium)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                SeqraCapsuleButton("测试连接", { onTestConnection(ip, port) }, enabled = !state.isWorking)
                SeqraCapsuleButton("保存", { onSave(ip, port) }, enabled = !state.isWorking, selected = true)
            }
        }
    }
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
