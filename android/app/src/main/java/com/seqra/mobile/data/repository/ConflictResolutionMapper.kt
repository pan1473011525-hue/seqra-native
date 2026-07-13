package com.seqra.mobile.data.repository

import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.SeqraTaskSnapshot
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import java.time.Instant
import java.time.format.DateTimeFormatter

/** Pure local transformations used by the conflict resolution workflow. */
object ConflictResolutionMapper {
    fun prepareLocalTask(task: SeqraTask): SeqraTask = task.copy(
        syncStatus = TaskSyncStatus.PENDING_UPDATE,
        lastModifiedBy = "android",
    )

    fun remoteSnapshotToTask(
        snapshot: TaskConflictSnapshot,
        now: String = DateTimeFormatter.ISO_INSTANT.format(Instant.now()),
    ): SeqraTask? = snapshot.remoteTaskSnapshot?.toTask(now)
}

private fun SeqraTaskSnapshot.toTask(now: String): SeqraTask = SeqraTask(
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
    updatedAt = updatedAt ?: now,
    deletedAt = deletedAt,
    sortOrder = sortOrder,
    version = version,
    syncStatus = TaskSyncStatus.SYNCED,
    lastModifiedBy = lastModifiedBy ?: "server",
    lastSyncedAt = now,
)
