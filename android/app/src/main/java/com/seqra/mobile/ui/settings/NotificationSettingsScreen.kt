package com.seqra.mobile.ui.settings

import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CalendarToday
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.local.NotificationPreferences
import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.notification.SeqraNotificationManager
import com.seqra.mobile.ui.components.SeqraCircleIconButton
import com.seqra.mobile.ui.components.SeqraSettingsDivider
import com.seqra.mobile.ui.components.SeqraSettingsRow
import com.seqra.mobile.ui.components.SeqraSwitch
import com.seqra.mobile.ui.theme.SeqraSpacing
import kotlinx.coroutines.launch

@Composable
fun NotificationSettingsScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    val appContext = context.applicationContext
    val dataStore = remember(appContext) { SettingsDataStore(appContext) }
    val preferences by dataStore.notificationPreferences.collectAsState(initial = NotificationPreferences())
    val scheduledCount by dataStore.scheduledDeadlineTaskCount.collectAsState(initial = 0)
    val scope = rememberCoroutineScope()
    val notificationManager = remember(appContext) { SeqraNotificationManager(appContext) }
    val isAllowed = notificationManager.hasNotificationPermission()

    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        SeqraSecondaryPageTopBar("通知设置", onBack)
        LazyColumn(
            contentPadding = PaddingValues(horizontal = 20.dp, vertical = SeqraSpacing.md),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xl),
        ) {
            item {
                NotificationPlainSection("提醒") {
                    NotificationToggleRow("同步结果提示", preferences.syncEnabled) { enabled ->
                        scope.launch { dataStore.saveNotificationPreferences(preferences.copy(syncEnabled = enabled)) }
                    }
                    SeqraSettingsDivider()
                    NotificationToggleRow("截止日期提醒", preferences.deadlineEnabled) { enabled ->
                        scope.launch { dataStore.saveNotificationPreferences(preferences.copy(deadlineEnabled = enabled)) }
                    }
                    Text(
                        "截止日期提醒会在任务截止当天上午 9 点提醒；如果当天 9 点已过，会在开启后约 1 分钟内提醒。",
                        modifier = Modifier.padding(top = 8.dp),
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
            item {
                NotificationPlainSection("状态") {
                    SeqraSettingsRow(
                        icon = Icons.Filled.Notifications,
                        title = "系统授权",
                        subtitle = "管理 Android 通知权限",
                        actionTitle = if (isAllowed) "已允许" else "未允许",
                        onAction = {
                            context.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                            })
                        },
                        primary = isAllowed,
                    )
                    SeqraSettingsDivider()
                    SeqraSettingsRow(
                        icon = Icons.Filled.CalendarToday,
                        title = "已排提醒",
                        subtitle = "等待触发的截止日期提醒",
                        actionTitle = "$scheduledCount 项",
                        onAction = {},
                    )
                }
            }
        }
    }
}

@Composable
fun SeqraSecondaryPageTopBar(title: String, onBack: () -> Unit) {
    Box(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp)) {
        SeqraCircleIconButton(Icons.AutoMirrored.Filled.ArrowBack, "返回", onBack)
        Text(title, modifier = Modifier.align(Alignment.Center), style = MaterialTheme.typography.titleLarge)
    }
}

@Composable
private fun NotificationPlainSection(title: String, content: @Composable ColumnScope.() -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.secondary)
        Column(content = content)
    }
}

@Composable
private fun NotificationToggleRow(title: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(title, modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
        SeqraSwitch(checked = checked, onCheckedChange = onCheckedChange, contentDescription = title)
    }
}
