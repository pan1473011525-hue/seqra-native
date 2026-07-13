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
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.ui.components.SeqraCapsuleButton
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
    resolving: Boolean = false,
    errorMessage: String? = null,
    onKeepLocal: () -> Unit = {},
    onKeepRemote: () -> Unit = {},
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val windowInfo = LocalSeqraWindowInfo.current
    var confirmation by remember { mutableStateOf<ConflictResolutionChoice?>(null) }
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
                item {
                        Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                            Text(
                                text = "选择保留的版本",
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.SemiBold,
                            )
                            if (!errorMessage.isNullOrBlank()) {
                                Text(
                                    text = errorMessage,
                                    color = MaterialTheme.colorScheme.error,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                            if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) {
                                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                                    ResolutionButton(
                                        text = "保留手机版本",
                                        enabled = !resolving,
                                        onClick = { confirmation = ConflictResolutionChoice.Local },
                                    )
                                    ResolutionButton(
                                        text = "保留电脑版本",
                                        enabled = !resolving && snapshot.remoteTaskSnapshot != null,
                                        onClick = { confirmation = ConflictResolutionChoice.Remote },
                                    )
                                }
                            } else {
                                Row(horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm)) {
                                    ResolutionButton(
                                        text = "保留手机版本",
                                        enabled = !resolving,
                                        modifier = Modifier.weight(1f),
                                        onClick = { confirmation = ConflictResolutionChoice.Local },
                                    )
                                    ResolutionButton(
                                        text = "保留电脑版本",
                                        enabled = !resolving && snapshot.remoteTaskSnapshot != null,
                                        modifier = Modifier.weight(1f),
                                        onClick = { confirmation = ConflictResolutionChoice.Remote },
                                    )
                                }
                            }
                            if (snapshot.remoteTaskSnapshot == null) {
                                Text(
                                    text = "电脑版本快照不可用，暂不能覆盖手机版本。",
                                    color = MaterialTheme.colorScheme.secondary,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                }
            }
        }
    }
    confirmation?.let { choice ->
        ConflictResolutionConfirmationDialog(
            choice = choice,
            resolving = resolving,
            onDismiss = { if (!resolving) confirmation = null },
            onConfirm = {
                confirmation = null
                if (choice == ConflictResolutionChoice.Local) onKeepLocal() else onKeepRemote()
            },
        )
    }
}

private enum class ConflictResolutionChoice { Local, Remote }

@Composable
private fun ResolutionButton(
    text: String,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    SeqraCapsuleButton(
        text = text,
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.fillMaxWidth(),
    )
}

@Composable
private fun ConflictResolutionConfirmationDialog(
    choice: ConflictResolutionChoice,
    resolving: Boolean,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    val isLocal = choice == ConflictResolutionChoice.Local
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        SeqraSurface(
            modifier = Modifier
                .padding(horizontal = 20.dp)
                .widthIn(min = 300.dp, max = 420.dp)
                .wrapContentHeight(),
            shadow = 2.dp,
        ) {
            Column(
                modifier = Modifier.padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            ) {
                Text(
                    text = if (isLocal) "保留手机版本？" else "保留电脑版本？",
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    text = if (isLocal) {
                        "将当前手机内容提交到电脑。若电脑版本已再次变化，冲突会继续保留。"
                    } else {
                        "将电脑快照应用到手机，当前手机内容会被替换。"
                    },
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.secondary,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
                ) {
                    SeqraCapsuleButton(
                        text = "取消",
                        onClick = onDismiss,
                        enabled = !resolving,
                        modifier = Modifier.weight(1f),
                        compact = true,
                    )
                    SeqraCapsuleButton(
                        text = if (resolving) "处理中" else "确认",
                        onClick = onConfirm,
                        enabled = !resolving,
                        selected = true,
                        modifier = Modifier.weight(1f),
                        compact = true,
                    )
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
