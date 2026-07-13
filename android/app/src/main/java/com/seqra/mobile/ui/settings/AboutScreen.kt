package com.seqra.mobile.ui.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Checklist
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material.icons.filled.ViewModule
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import com.seqra.mobile.BuildConfig
import com.seqra.mobile.ui.components.SeqraCircleIconButton
import com.seqra.mobile.ui.components.SeqraSettingsDivider
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraSpacing

@Composable
fun AboutScreen(onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        SeqraSecondaryPageTopBar("关于我们", onBack)
        LazyColumn(
            contentPadding = PaddingValues(horizontal = 20.dp, vertical = SeqraSpacing.xl),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xl),
        ) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    Box(Modifier.size(96.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(24.dp)).background(MaterialTheme.colorScheme.surfaceVariant), contentAlignment = Alignment.Center) {
                        Icon(Icons.Filled.CalendarMonth, "序格 Logo", modifier = Modifier.size(56.dp), tint = MaterialTheme.colorScheme.primary)
                    }
                    Column {
                        Text("序格", style = MaterialTheme.typography.headlineSmall)
                        Text("版本 ${BuildConfig.VERSION_NAME}", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.titleSmall)
                    }
                }
            }
            item {
                Text(
                    "序格用于把任务排期、看板推进、截止日期和待办清单放在同一个本地优先工具里。你可以在电脑上规划工作，在手机上查看、编辑、提醒和同步变更。",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyLarge,
                )
            }
            item {
                Text("能做什么", style = MaterialTheme.typography.titleLarge, color = MaterialTheme.colorScheme.secondary)
            }
            item {
                AboutFeature(Icons.Filled.ViewModule, SeqraColors.info, "看板排期", "按日程推进")
                SeqraSettingsDivider()
                AboutFeature(Icons.Filled.Checklist, SeqraColors.success, "待办管理", "按截止日期整理")
                SeqraSettingsDivider()
                AboutFeature(Icons.Filled.Notifications, SeqraColors.warning, "本地提醒", "截止当天通知")
                SeqraSettingsDivider()
                AboutFeature(Icons.Filled.Sync, MaterialTheme.colorScheme.primary, "局域网同步", "电脑和手机互通")
            }
        }
    }
}

@Composable
private fun AboutFeature(icon: ImageVector, tint: Color, title: String, detail: String) {
    Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(48.dp).clip(androidx.compose.foundation.shape.CircleShape).background(tint.copy(alpha = .13f)), contentAlignment = Alignment.Center) {
            Icon(icon, title, modifier = Modifier.size(24.dp), tint = tint)
        }
        Text(title, modifier = Modifier.weight(1f).padding(start = 16.dp), style = MaterialTheme.typography.titleMedium)
        Text(detail, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
    }
}
