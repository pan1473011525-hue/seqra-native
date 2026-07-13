package com.seqra.mobile.ui.sync

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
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
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.ui.theme.SeqraWindowWidthClass

@Composable
fun ConflictListScreen(
    snapshots: List<TaskConflictSnapshot>,
    onBack: () -> Unit,
    resolving: Boolean = false,
    errorMessage: String? = null,
    onKeepLocal: (String) -> Unit = {},
    onKeepRemote: (String) -> Unit = {},
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    Column(modifier = Modifier.fillMaxSize()) {
        SeqraTopBar(title = "同步冲突", onBack = onBack)
        Text(
            text = "逐条对比手机和电脑的差异，或直接选择保留哪一端。",
            modifier = Modifier.padding(
                start = dimensions.screenHorizontalPadding,
                end = dimensions.screenHorizontalPadding,
                top = SeqraSpacing.xs,
            ),
            color = MaterialTheme.colorScheme.secondary,
            style = MaterialTheme.typography.bodyMedium,
        )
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
                    ConflictListItem(
                        snapshot = snapshot,
                        resolving = resolving,
                        errorMessage = errorMessage,
                        onKeepLocal = { onKeepLocal(snapshot.taskId) },
                        onKeepRemote = { onKeepRemote(snapshot.taskId) },
                    )
                }
            }
        }
    }
}

@Composable
private fun ConflictListItem(
    snapshot: TaskConflictSnapshot,
    resolving: Boolean,
    errorMessage: String?,
    onKeepLocal: () -> Unit,
    onKeepRemote: () -> Unit,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    val windowInfo = LocalSeqraWindowInfo.current
    var confirmation by remember { mutableStateOf<ConflictResolutionChoice?>(null) }

    SeqraSurface(
        modifier = Modifier.fillMaxWidth(),
        stroke = MaterialTheme.colorScheme.outline.copy(alpha = 0.24f),
        shadow = 0.5.dp,
    ) {
        Column(
            modifier = Modifier.padding(dimensions.cardPadding),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs),
        ) {
            Text(
                text = snapshot.localTaskSnapshot.title.ifBlank { snapshot.taskId },
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = "冲突时间：${snapshot.createdAt} · 手机 v${snapshot.localVersion} / 电脑 v${snapshot.remoteVersion ?: "?"}",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.secondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            val diffs = TaskConflictDiffMapper.map(snapshot.localTaskSnapshot, snapshot.remoteTaskSnapshot)
            if (snapshot.remoteTaskSnapshot == null) {
                Text(
                    text = "电脑版本快照不可用，暂不能覆盖手机版本。",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodySmall,
                )
            } else if (diffs.isEmpty()) {
                Text(
                    text = "未发现可展示的字段差异。",
                    color = MaterialTheme.colorScheme.secondary,
                    style = MaterialTheme.typography.bodySmall,
                )
            } else if (windowInfo.widthClass == SeqraWindowWidthClass.Compact) {
                Column(verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs)) {
                    ConflictDiffSideSurface(
                        title = "手机版本",
                        diffs = diffs,
                        local = true,
                        actionText = "保留手机版本",
                        actionEnabled = !resolving,
                        onAction = { confirmation = ConflictResolutionChoice.Local },
                    )
                    ConflictDiffSideSurface(
                        title = "电脑版本",
                        diffs = diffs,
                        local = false,
                        actionText = "保留电脑版本",
                        actionEnabled = !resolving && snapshot.canKeepRemote,
                        onAction = { confirmation = ConflictResolutionChoice.Remote },
                    )
                }
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(dimensions.itemSpacing)) {
                    ConflictDiffSideSurface(
                        title = "手机版本",
                        diffs = diffs,
                        local = true,
                        actionText = "保留手机版本",
                        actionEnabled = !resolving,
                        modifier = Modifier.weight(1f),
                        onAction = { confirmation = ConflictResolutionChoice.Local },
                    )
                    ConflictDiffSideSurface(
                        title = "电脑版本",
                        diffs = diffs,
                        local = false,
                        actionText = "保留电脑版本",
                        actionEnabled = !resolving && snapshot.canKeepRemote,
                        modifier = Modifier.weight(1f),
                        onAction = { confirmation = ConflictResolutionChoice.Remote },
                    )
                }
            }
            if (!errorMessage.isNullOrBlank()) {
                Text(
                    text = errorMessage,
                    color = MaterialTheme.colorScheme.error,
                    style = MaterialTheme.typography.bodySmall,
                )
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

@Composable
private fun ConflictDiffSideSurface(
    title: String,
    diffs: List<TaskConflictDiff>,
    local: Boolean,
    actionText: String,
    actionEnabled: Boolean,
    modifier: Modifier = Modifier,
    onAction: () -> Unit,
) {
    SeqraSurface(
        modifier = modifier.fillMaxWidth(),
        stroke = MaterialTheme.colorScheme.outline.copy(alpha = 0.24f),
        shadow = 0.5.dp,
    ) {
        Column(
            modifier = Modifier.padding(LocalSeqraResponsiveDimensions.current.cardPadding),
            verticalArrangement = Arrangement.spacedBy(SeqraSpacing.xs),
        ) {
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            diffs.forEach { diff ->
                val value = if (local) diff.localValue else diff.remoteValue
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        text = diff.label,
                        color = MaterialTheme.colorScheme.secondary,
                        style = MaterialTheme.typography.labelSmall,
                    )
                    Text(
                        text = value ?: "未设置",
                        style = MaterialTheme.typography.bodySmall,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            SeqraCapsuleButton(
                text = actionText,
                onClick = onAction,
                enabled = actionEnabled,
                modifier = Modifier.fillMaxWidth(),
                compact = true,
            )
        }
    }
}

private enum class ConflictResolutionChoice { Local, Remote }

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
