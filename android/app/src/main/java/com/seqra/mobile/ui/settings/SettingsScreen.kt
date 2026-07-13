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
import androidx.compose.foundation.layout.widthIn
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
import androidx.compose.material.icons.filled.Search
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
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.data.model.ConnectionState
import com.seqra.mobile.data.model.PairingPayload
import com.seqra.mobile.data.model.PairingPayloadParser
import com.seqra.mobile.data.model.PairingVerificationState
import com.seqra.mobile.data.model.PairedServerProfile
import com.seqra.mobile.data.discovery.SeqraServerDiscovery
import com.seqra.mobile.data.discovery.DiscoveryStatus
import com.seqra.mobile.viewmodel.SyncUiState
import com.seqra.mobile.ui.pairing.SeqraQrScanner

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
    onCheckPairingCandidate: (PairingPayload) -> Unit,
    onConfirmPairing: () -> Unit,
    onCancelPairingCandidate: () -> Unit,
    onClearActivePairing: () -> Unit,
    onActivatePairedProfile: (PairedServerProfile) -> Unit,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onRetryDailyPlacementSync: () -> Unit,
    onRecycleBin: () -> Unit,
    onFeedbackShown: () -> Unit,
) {
    val snackbarHostState = remember { SnackbarHostState() }
    var showPairingDialog by rememberSaveable { mutableStateOf(false) }
    var showQrScanner by rememberSaveable { mutableStateOf(false) }
    var pairingInputError by rememberSaveable { mutableStateOf<String?>(null) }
    val listState = rememberLazyListState()
    val responsive = LocalSeqraResponsiveDimensions.current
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
                .padding(horizontal = responsive.screenHorizontalPadding)
                .nestedScroll(liquidBarController.nestedScrollConnection),
            state = listState,
            contentPadding = PaddingValues(bottom = contentBottomPadding),
            verticalArrangement = Arrangement.spacedBy(responsive.itemSpacing),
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
                    onUnpair = onClearActivePairing,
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
                    SettingsDivider()
                    SettingsInlineRow(
                        icon = Icons.Filled.Search,
                        title = "搜索附近电脑",
                        subtitle = if (SeqraServerDiscovery.status == DiscoveryStatus.BLOCKED_SERVER_ADVERTISEMENT) {
                            "电脑端尚未发布 NSD/mDNS 服务，暂不可用"
                        } else {
                            "搜索同一局域网内的 Seqra 服务"
                        },
                        actionTitle = null,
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
            if (state.pairedServerProfiles.size > 1) {
                item {
                    SettingsSection("最近配对电脑") {
                        state.pairedServerProfiles.filterNot { it.id == state.activeProfileId }.forEach { profile ->
                            SettingsInlineRow(
                                icon = Icons.Filled.DesktopWindows,
                                title = profile.displayName ?: "Seqra 电脑",
                                subtitle = profile.serverUrl,
                                actionTitle = "切换",
                                enabled = !state.isWorking,
                                onAction = { onActivatePairedProfile(profile) },
                            )
                        }
                    }
                }
            }
        }
    }

    if (showPairingDialog) {
        PairingDialog(
            state = state,
            onDismiss = { showPairingDialog = false },
            onTestConnection = onTestPairingAddress,
            onScan = {
                pairingInputError = null
                showPairingDialog = false
                showQrScanner = true
            },
            onVerifyManual = { raw ->
                val result = PairingPayloadParser.parseManual(raw)
                if (result.isValid) {
                    showPairingDialog = false
                    onCheckPairingCandidate(result.payload!!)
                } else {
                    pairingInputError = "地址无效：${result.error}"
                }
            },
            inputError = pairingInputError,
        )
    }
    if (showQrScanner) {
        Dialog(onDismissRequest = { showQrScanner = false }) {
            SeqraQrScanner(
                onCode = { raw ->
                    showQrScanner = false
                    val result = PairingPayloadParser.parseQr(raw)
                    if (result.isValid) onCheckPairingCandidate(result.payload!!)
                    else pairingInputError = "二维码无效：${result.error}"
                },
                onCancel = { showQrScanner = false },
            )
        }
    }
    if (state.pairingVerificationState == PairingVerificationState.READY_FOR_CONFIRMATION ||
        state.pairingVerificationState == PairingVerificationState.CHECKING ||
        state.pairingVerificationState == PairingVerificationState.SAVING) {
        PairingConfirmationDialog(
            state = state,
            onConfirm = onConfirmPairing,
            onCancel = onCancelPairingCandidate,
        )
    }
}

@Composable
private fun PairedComputerCard(
    state: SyncUiState,
    onTestConnection: () -> Unit,
    onUnpair: () -> Unit,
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
        if (state.isPaired) {
            SeqraCapsuleButton("解除当前配对", onUnpair, enabled = !state.isWorking)
        }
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
    onScan: () -> Unit,
    onVerifyManual: (String) -> Unit,
    inputError: String?,
) {
    val responsive = LocalSeqraResponsiveDimensions.current
    var ip by rememberSaveable(state.pairing.hostPort) { mutableStateOf(state.pairing.ip) }
    var port by rememberSaveable(state.pairing.hostPort) { mutableStateOf(state.pairing.port.ifBlank { "3100" }) }

    Dialog(onDismissRequest = onDismiss) {
        SeqraSurface(
            modifier = Modifier.fillMaxWidth().widthIn(max = responsive.dialogMaxWidth).padding(responsive.screenHorizontalPadding),
            shape = RoundedCornerShape(26.dp),
            shadow = 8.dp,
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                Text("配对电脑", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                Text(
                    "扫码或输入电脑端局域网地址。连接会先验证，再由你确认保存。",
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
                inputError?.let {
                    Text(it, color = SeqraColors.danger, style = MaterialTheme.typography.bodyMedium)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                SeqraCapsuleButton("扫码配对", onScan, enabled = !state.isWorking, selected = true)
                SeqraCapsuleButton("测试连接", { onTestConnection(ip, port) }, enabled = !state.isWorking)
                SeqraCapsuleButton("验证地址", { onVerifyManual("$ip:$port") }, enabled = !state.isWorking)
            }
        }
    }
}

@Composable
private fun PairingConfirmationDialog(
    state: SyncUiState,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
) {
    val candidate = state.pairingCandidate ?: return
    val responsive = LocalSeqraResponsiveDimensions.current
    Dialog(onDismissRequest = onCancel) {
        SeqraSurface(
            modifier = Modifier.fillMaxWidth().widthIn(max = responsive.dialogMaxWidth).padding(responsive.screenHorizontalPadding),
            shape = RoundedCornerShape(26.dp),
            shadow = 8.dp,
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                Text("确认配对", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                Text(candidate.serverName ?: "Seqra 电脑", style = MaterialTheme.typography.titleMedium)
                Text(candidate.serverUrl, color = MaterialTheme.colorScheme.secondary)
                Text(
                    state.pairingVerificationMessage ?: "已验证服务身份。确认后会保存配置并拉取初始数据。",
                    color = MaterialTheme.colorScheme.secondary,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    SeqraCapsuleButton("取消", onCancel, enabled = state.pairingVerificationState != PairingVerificationState.SAVING)
                    SeqraCapsuleButton("确认配对", onConfirm, enabled = state.pairingVerificationState == PairingVerificationState.READY_FOR_CONFIRMATION, selected = true)
                }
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
