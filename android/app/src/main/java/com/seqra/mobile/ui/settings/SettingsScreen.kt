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
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CloudDownload
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material.icons.filled.WifiOff
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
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
import androidx.compose.foundation.border
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Dp
import com.seqra.mobile.ui.components.SeqraSettingsSection
import com.seqra.mobile.ui.components.SeqraSettingsRow
import com.seqra.mobile.ui.components.SeqraSettingsDivider
import com.seqra.mobile.ui.components.SeqraComputerGlyph
import com.seqra.mobile.ui.components.SeqraFormActionButton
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
import com.seqra.mobile.ui.theme.LocalSeqraWindowInfo
import com.seqra.mobile.ui.theme.SeqraWindowWidthClass
import com.seqra.mobile.ui.theme.ThemeMode
import com.seqra.mobile.data.model.ConnectionState
import com.seqra.mobile.data.model.PairingPayload
import com.seqra.mobile.data.model.PairingPayloadParser
import com.seqra.mobile.data.model.PairingVerificationState
import com.seqra.mobile.data.model.PairedServerProfile
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.viewmodel.SyncUiState
import com.seqra.mobile.ui.pairing.SeqraQrScanner

@Composable
fun SettingsScreen(
    state: SyncUiState,
    themeMode: ThemeMode,
    onThemeModeChange: (ThemeMode) -> Unit,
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
    conflictSnapshots: List<TaskConflictSnapshot> = emptyList(),
    onOpenConflictViewer: () -> Unit = {},
    onOpenNotificationSettings: () -> Unit = {},
    onOpenAbout: () -> Unit = {},
    onFeedbackShown: () -> Unit,
) {
    val snackbarHostState = remember { SnackbarHostState() }
    var showPairingDialog by rememberSaveable { mutableStateOf(false) }
    var showQrScanner by rememberSaveable { mutableStateOf(false) }
    var showUnpairConfirmation by rememberSaveable { mutableStateOf(false) }
    var showThemeDialog by rememberSaveable { mutableStateOf(false) }
    var pairingInputError by rememberSaveable { mutableStateOf<String?>(null) }
    val listState = rememberLazyListState()
    val responsive = LocalSeqraResponsiveDimensions.current
    val pageHorizontalPadding = if (responsive.screenHorizontalPadding < 16.dp) 20.dp else responsive.screenHorizontalPadding
    SeqraLiquidScrollEffect(listState, liquidBarController)
    SeqraLiquidBarPauseEffect(liquidBarController, showPairingDialog || showUnpairConfirmation || showThemeDialog)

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
                .padding(horizontal = pageHorizontalPadding)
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
                )
            }
            item {
                SeqraSettingsSection("任务同步") {
                    SeqraSettingsRow(
                        icon = Icons.Filled.CloudDownload,
                        title = "拉取任务",
                        subtitle = "从电脑拉取最新任务到手机",
                        actionTitle = "拉取任务",
                        enabled = !state.isWorking,
                        primary = true,
                        onAction = onPullTasks,
                    )
                    SeqraSettingsDivider()
                    SeqraSettingsRow(
                        icon = Icons.Filled.CloudUpload,
                        title = "推送到电脑",
                        subtitle = if (state.hasLocalChanges) {
                            "有 ${state.pendingCount} 项本地修改待推送"
                        } else {
                            "将手机任务变更推送到电脑"
                        },
                        actionTitle = "推送到电脑",
                        enabled = !state.isWorking,
                        onAction = onPushTasks,
                    )
                    SeqraSettingsDivider()
                    SeqraSettingsRow(
                        icon = Icons.Filled.QrCodeScanner,
                        title = "扫码配对",
                        subtitle = "扫描电脑端二维码连接 Seqra",
                        actionTitle = "扫码配对",
                        enabled = !state.isWorking,
                        onAction = { showQrScanner = true },
                    )
                    if (state.pendingDailyPlacementCount > 0 || state.failedDailyPlacementCount > 0) {
                        SeqraSettingsDivider()
                        SeqraSettingsRow(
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
                }
            }
            item {
                SeqraSettingsSection("数据") {
                    SeqraSettingsRow(
                        icon = Icons.Filled.Warning,
                        title = "同步冲突",
                        subtitle = if (conflictSnapshots.isEmpty()) "暂无未解决冲突" else "${conflictSnapshots.size} 项任务需要查看",
                        actionTitle = "查看",
                        enabled = true,
                        onAction = onOpenConflictViewer,
                    )
                    SeqraSettingsDivider()
                    SeqraSettingsRow(Icons.Filled.Delete, "回收站", "${state.deletedTasks.size} 项", "查看", onAction = onRecycleBin)
                }
            }
            item {
                SeqraSettingsSection("通用") {
                    SeqraSettingsRow(
                        icon = Icons.Filled.DarkMode,
                        title = "外观",
                        subtitle = themeMode.label,
                        actionTitle = "更改",
                        onAction = { showThemeDialog = true },
                    )
                    SeqraSettingsDivider()
                    SeqraSettingsRow(Icons.Filled.Notifications, "通知设置", "本地提醒", "查看", onAction = onOpenNotificationSettings)
                    SeqraSettingsDivider()
                    SeqraSettingsRow(Icons.Filled.Info, "关于我们", "序格 Android", "查看", onAction = onOpenAbout)
                }
            }
            if (state.pairedServerProfiles.size > 1) {
                item {
                    SeqraSettingsSection("最近配对电脑") {
                        state.pairedServerProfiles.filterNot { it.id == state.activeProfileId }.forEach { profile ->
                            SeqraSettingsRow(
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
    if (showUnpairConfirmation) {
        UnpairConfirmationDialog(
            state = state,
            onConfirm = {
                showUnpairConfirmation = false
                onClearActivePairing()
            },
            onCancel = { showUnpairConfirmation = false },
        )
    }
    if (showThemeDialog) {
        ThemeModeDialog(
            selected = themeMode,
            onSelect = { mode ->
                onThemeModeChange(mode)
                showThemeDialog = false
            },
            onDismiss = { showThemeDialog = false },
        )
    }
}

@Composable
private fun ThemeModeDialog(
    selected: ThemeMode,
    onSelect: (ThemeMode) -> Unit,
    onDismiss: () -> Unit,
) {
    SettingsDialogSurface(onDismiss = onDismiss) {
        Text("外观", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
        Text(
            "选择 Seqra 的显示方式。跟随系统会随设备外观变化。",
            color = MaterialTheme.colorScheme.secondary,
            style = MaterialTheme.typography.bodyMedium,
        )
        ThemeMode.entries.forEach { mode ->
            SeqraSettingsRow(
                icon = Icons.Filled.DarkMode,
                title = mode.label,
                subtitle = when (mode) {
                    ThemeMode.SYSTEM -> "使用设备当前外观"
                    ThemeMode.LIGHT -> "始终使用浅色外观"
                    ThemeMode.DARK -> "始终使用深色外观"
                },
                actionTitle = if (mode == selected) "已选" else "选择",
                primary = mode == selected,
                selected = mode == selected,
                onAction = { onSelect(mode) },
            )
        }
    }
}

@Composable
private fun PairedComputerCard(
    state: SyncUiState,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val activeProfile = state.pairedServerProfiles.firstOrNull { it.id == state.activeProfileId }
    val statusColor = when (state.connectionState) {
        ConnectionState.CONNECTED -> SeqraColors.success
        ConnectionState.CHECKING -> SeqraColors.warning
        ConnectionState.IDLE,
        ConnectionState.UNCONFIGURED -> MaterialTheme.colorScheme.secondary
        ConnectionState.DISCONNECTED,
        ConnectionState.ERROR -> SeqraColors.danger
    }
    SeqraSurface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(dimensions.cardCornerRadius + 8.dp),
        shadow = 1.dp,
    ) {
        Column(
            modifier = Modifier.fillMaxWidth().padding(dimensions.cardPadding + 4.dp),
            verticalArrangement = Arrangement.spacedBy(dimensions.itemSpacing),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(dimensions.itemSpacing),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier
                        .size(56.dp)
                        .clip(RoundedCornerShape(18.dp))
                        .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.13f)),
                    contentAlignment = Alignment.Center,
                ) {
                    SeqraComputerGlyph(Modifier.size(34.dp), contentDescription = "配对电脑")
                }
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(activeProfile?.displayName ?: if (state.isPaired) "已配对电脑" else "未配对电脑", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, maxLines = 2)
                    Text(
                        state.pairing.hostPort.ifBlank { "尚未保存电脑地址" },
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                        maxLines = 2,
                        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    )
                }
                ConnectionStatusPill(
                    text = state.connectionState.label,
                    color = statusColor,
                    connected = state.connectionState == ConnectionState.CONNECTED,
                )
            }
        }
    }
}

@Composable
private fun ConnectionStatusPill(
    text: String,
    color: Color,
    connected: Boolean,
) {
    val shape = RoundedCornerShape(999.dp)
    Row(
        modifier = Modifier
            .height(40.dp)
            .clip(shape)
            .background(color.copy(alpha = .11f))
            .border(1.dp, color.copy(alpha = .20f), shape)
            .padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            imageVector = if (connected) Icons.Filled.Wifi else Icons.Filled.WifiOff,
            contentDescription = null,
            tint = color,
            modifier = Modifier.size(18.dp),
        )
        Text(text, color = color, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

@Composable
private fun SettingsDialogSurface(
    onDismiss: () -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    val windowInfo = LocalSeqraWindowInfo.current
    val minWidth = if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) 320.dp else 360.dp
    val maxWidth = when (windowInfo.widthClass) {
        SeqraWindowWidthClass.Compact -> 360.dp
        SeqraWindowWidthClass.Medium -> 420.dp
        SeqraWindowWidthClass.Expanded -> 480.dp
    }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 16.dp, vertical = 24.dp),
            contentAlignment = Alignment.Center,
        ) {
            SeqraSurface(
                modifier = Modifier
                    .widthIn(min = minWidth, max = maxWidth)
                    .wrapContentHeight(),
                shape = RoundedCornerShape(26.dp),
                shadow = 4.dp,
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                    content = content,
                )
            }
        }
    }
}

@Composable
private fun UnpairConfirmationDialog(
    state: SyncUiState,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
) {
    val pendingTotal = state.pendingCount + state.pendingDailyPlacementCount
    SettingsDialogSurface(onDismiss = onCancel) {
                Text("解除当前配对？", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                Text(
                    if (pendingTotal > 0) {
                        "当前有 $pendingTotal 项本地变更待同步。解除配对会保留历史配置、缓存和待同步队列。"
                    } else {
                        "只解除当前电脑，不会删除任务、历史配置或其他电脑的数据。"
                    },
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    SeqraCapsuleButton("取消", onCancel, compact = true)
                    SeqraFormActionButton("确认解除", onConfirm, modifier = Modifier.weight(1f), destructive = true)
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
    var ip by rememberSaveable(state.pairing.hostPort) { mutableStateOf(state.pairing.ip) }
    var port by rememberSaveable(state.pairing.hostPort) { mutableStateOf(state.pairing.port.ifBlank { "3100" }) }

    SettingsDialogSurface(onDismiss = onDismiss) {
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
                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    SeqraCapsuleButton("扫码配对", onScan, enabled = !state.isWorking, selected = true)
                    SeqraCapsuleButton("测试连接", { onTestConnection(ip, port) }, enabled = !state.isWorking)
                    SeqraCapsuleButton("验证地址", { onVerifyManual("$ip:$port") }, enabled = !state.isWorking)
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
    SettingsDialogSurface(onDismiss = onCancel) {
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
