package com.seqra.mobile.ui.sync

import com.seqra.mobile.data.model.SeqraTaskSnapshot
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus

data class ConflictListItemPresentation(
    val taskId: String,
    val title: String,
    val createdAt: String,
    val localVersion: Int,
    val remoteVersion: Int?,
)

data class ConflictFieldPresentation(
    val label: String,
    val local: String,
    val remote: String,
)

fun TaskConflictSnapshot.toListItemPresentation(): ConflictListItemPresentation =
    ConflictListItemPresentation(
        taskId = taskId,
        title = localTaskSnapshot.title.ifBlank { taskId },
        createdAt = createdAt,
        localVersion = localVersion,
        remoteVersion = remoteVersion,
    )

fun TaskConflictSnapshot.toFieldPresentations(): List<ConflictFieldPresentation> {
    val remote = remoteTaskSnapshot
    return listOf(
        ConflictFieldPresentation("标题", localTaskSnapshot.title, remote?.title ?: "暂无远端快照"),
        ConflictFieldPresentation("模块", localTaskSnapshot.module, remote?.module ?: "暂无远端快照"),
        ConflictFieldPresentation("负责人", localTaskSnapshot.owner, remote?.owner ?: "暂无远端快照"),
        ConflictFieldPresentation("状态", localTaskSnapshot.status, remote?.status ?: "暂无远端快照"),
        ConflictFieldPresentation("优先级", localTaskSnapshot.priority.orEmpty(), remote?.priority ?: "暂无远端快照"),
        ConflictFieldPresentation("日期", formatDates(localTaskSnapshot), remote?.let(::formatDates) ?: "暂无远端快照"),
        ConflictFieldPresentation("备注", localTaskSnapshot.note.orEmpty(), remote?.note ?: "暂无远端快照"),
    )
}

private fun formatDates(snapshot: SeqraTaskSnapshot): String =
    listOfNotNull(snapshot.startDate, snapshot.dueDate).joinToString(" → ").ifBlank { "未设置" }

fun TaskConflictSnapshot.toLocalTaskForDisplay(): SeqraTask = localTaskSnapshot.toTaskForDisplay()

val TaskConflictSnapshot.canKeepRemote: Boolean
    get() = remoteTaskSnapshot != null

private fun SeqraTaskSnapshot.toTaskForDisplay(): SeqraTask = SeqraTask(
    id = taskId,
    title = title,
    module = module,
    owner = owner,
    startDate = startDate,
    dueDate = dueDate,
    status = TaskStatus.from(status),
    priority = priority?.let(TaskPriority::from),
    progress = progress,
    note = note,
    noteColor = noteColor,
    createdAt = createdAt,
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    sortOrder = sortOrder,
    version = version,
    syncStatus = TaskSyncStatus.CONFLICT,
    lastModifiedBy = lastModifiedBy ?: "android",
)
