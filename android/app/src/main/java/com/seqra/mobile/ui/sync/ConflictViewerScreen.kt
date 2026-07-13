package com.seqra.mobile.ui.sync

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.ui.components.SeqraEmptyState
import com.seqra.mobile.ui.components.SeqraSurface
import com.seqra.mobile.ui.components.SeqraTopBar
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.LocalSeqraWindowInfo
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.ui.theme.SeqraWindowWidthClass

@Composable
fun ConflictListScreen(
    snapshots: List<TaskConflictSnapshot>,
    onBack: () -> Unit,
    onOpenDetail: (String) -> Unit,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    Column(modifier = Modifier.fillMaxSize()) {
        SeqraTopBar(title = "同步冲突", onBack = onBack)
        if (snapshots.isEmpty()) {
            SeqraEmptyState(
                icon = Icons.Filled.Warning,
                title = "暂无同步冲突",
                message = "任务版本一致，暂时不需要处理。",
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(
                    start = dimensions.screenHorizontalPadding,
                    end = dimensions.screenHorizontalPadding,
                    top = SeqraSpacing.sm,
                    bottom = SeqraSpacing.xl,
                ),
                verticalArrangement = Arrangement.spacedBy(dimensions.itemSpacing),
            ) {
                items(snapshots, key = { it.taskId }) { snapshot ->
                    ConflictListItem(snapshot = snapshot, onClick = { onOpenDetail(snapshot.taskId) })
                }
            }
        }
    }
}

@Composable
private fun ConflictListItem(
    snapshot: TaskConflictSnapshot,
    onClick: () -> Unit,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val item = snapshot.toListItemPresentation()
    SeqraSurface(
        modifier = Modifier
            .fillMaxWidth()
            .widthIn(max = dimensions.contentMaxWidth)
            .clickable(onClick = onClick),
        stroke = MaterialTheme.colorScheme.outline.copy(alpha = 0.28f),
        shadow = 0.5.dp,
    ) {
        Column(
            modifier = Modifier.padding(dimensions.cardPadding),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs),
        ) {
            Text(
                text = item.title,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = "冲突时间：${item.createdAt}",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.secondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                VersionPill("手机 v${item.localVersion}", MaterialTheme.colorScheme.primary)
                VersionPill("电脑 v${item.remoteVersion ?: "?"}", SeqraColors.warning)
            }
        }
    }
}

@Composable
private fun VersionPill(text: String, color: Color) {
    Text(
        text = text,
        modifier = Modifier.padding(vertical = 2.dp),
        color = color,
        style = MaterialTheme.typography.labelMedium,
        fontWeight = FontWeight.SemiBold,
    )
}

@Composable
fun ConflictDetailScreen(
    snapshot: TaskConflictSnapshot?,
    onBack: () -> Unit,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val windowInfo = LocalSeqraWindowInfo.current
    Column(modifier = Modifier.fillMaxSize()) {
        SeqraTopBar(title = "冲突详情", onBack = onBack)
        if (snapshot == null) {
            SeqraEmptyState(
                icon = Icons.Filled.Warning,
                title = "冲突记录不存在",
                message = "该冲突可能已被清理。",
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(
                    start = dimensions.screenHorizontalPadding,
                    end = dimensions.screenHorizontalPadding,
                    top = SeqraSpacing.sm,
                    bottom = SeqraSpacing.xl,
                ),
                verticalArrangement = Arrangement.spacedBy(dimensions.itemSpacing),
            ) {
                item {
                    Text(
                        text = snapshot.localTaskSnapshot.title.ifBlank { snapshot.taskId },
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.padding(bottom = SeqraSpacing.xs),
                    )
                }
                item {
                    if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) {
                        Column(verticalArrangement = Arrangement.spacedBy(dimensions.itemSpacing)) {
                            ConflictVersionPanel("手机版本", snapshot, local = true)
                            ConflictVersionPanel("电脑版本", snapshot, local = false)
                        }
                    } else {
                        Row(horizontalArrangement = Arrangement.spacedBy(dimensions.itemSpacing)) {
                            ConflictVersionPanel("手机版本", snapshot, local = true, modifier = Modifier.weight(1f))
                            ConflictVersionPanel("电脑版本", snapshot, local = false, modifier = Modifier.weight(1f))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ConflictVersionPanel(
    title: String,
    snapshot: TaskConflictSnapshot,
    local: Boolean,
    modifier: Modifier = Modifier,
) {
    val taskSnapshot = if (local) snapshot.localTaskSnapshot else snapshot.remoteTaskSnapshot
    val fields = snapshot.toFieldPresentations()
    SeqraSurface(
        modifier = modifier.fillMaxWidth(),
        stroke = MaterialTheme.colorScheme.outline.copy(alpha = 0.28f),
        shadow = 0.5.dp,
    ) {
        Column(
            modifier = Modifier.padding(LocalSeqraResponsiveDimensions.current.cardPadding),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
        ) {
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            if (taskSnapshot == null) {
                Text(
                    "暂无远端快照",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                )
            } else {
                fields.forEach { field ->
                    val value = if (local) field.local else field.remote
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            field.label,
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.secondary,
                        )
                        Text(
                            value.ifBlank { "未设置" },
                            style = MaterialTheme.typography.bodyMedium,
                            maxLines = 4,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}
