package com.seqra.mobile.data.model

/**
 * Immutable task content captured at the moment a sync conflict is detected.
 *
 * This is a local conflict-review model. It is not part of the server wire
 * payload and does not change [SeqraTask].
 */
data class SeqraTaskSnapshot(
    val taskId: String,
    val title: String,
    val module: String,
    val owner: String,
    val startDate: String?,
    val dueDate: String?,
    val status: String,
    val priority: String?,
    val progress: Int,
    val note: String?,
    val noteColor: String,
    val createdAt: String?,
    val updatedAt: String?,
    val deletedAt: String?,
    val sortOrder: Double,
    val version: Int,
    val lastModifiedBy: String?,
)

/**
 * Local-only evidence needed to explain and resolve one task sync conflict.
 * The remote snapshot may be absent when the server only returned conflict
 * metadata and did not include a complete task payload.
 */
data class TaskConflictSnapshot(
    val id: String,
    val taskId: String,
    val localVersion: Int,
    val remoteVersion: Int?,
    val localUpdatedAt: String?,
    val remoteUpdatedAt: String?,
    val localTaskSnapshot: SeqraTaskSnapshot,
    val remoteTaskSnapshot: SeqraTaskSnapshot?,
    val remoteDevice: String?,
    val createdAt: String,
) {
    companion object {
        fun from(
            local: SeqraTask,
            remote: SeqraTask?,
            remoteDevice: String?,
            createdAt: String,
            id: String = local.id,
        ): TaskConflictSnapshot = TaskConflictSnapshot(
            id = id,
            taskId = local.id,
            localVersion = local.version,
            remoteVersion = remote?.version,
            localUpdatedAt = local.updatedAt,
            remoteUpdatedAt = remote?.updatedAt,
            localTaskSnapshot = local.toConflictSnapshot(),
            remoteTaskSnapshot = remote?.toConflictSnapshot(),
            remoteDevice = remoteDevice,
            createdAt = createdAt,
        )
    }
}

fun SeqraTask.toConflictSnapshot(): SeqraTaskSnapshot = SeqraTaskSnapshot(
    taskId = id,
    title = title,
    module = module,
    owner = owner,
    startDate = startDate,
    dueDate = dueDate,
    status = status.raw,
    priority = priority?.raw,
    progress = progress,
    note = note,
    noteColor = noteColor,
    createdAt = createdAt,
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    sortOrder = sortOrder,
    version = version,
    lastModifiedBy = lastModifiedBy,
)
