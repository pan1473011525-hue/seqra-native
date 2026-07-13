package com.seqra.mobile.data.repository

import com.seqra.mobile.data.local.PendingConflictQueue
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.toConflictSnapshot
import com.seqra.mobile.data.remote.PushItemResult
import com.seqra.mobile.data.remote.PushResult

data class ConflictMappingReport(
    val snapshots: List<TaskConflictSnapshot> = emptyList(),
    val missingRemoteSnapshots: Int = 0,
    val malformedItems: Int = 0,
    val unknownLocalTasks: Int = 0,
)

/**
 * Maps the existing Push response into local conflict evidence.
 * It does not alter the server response or task version semantics.
 */
object ConflictDetectionMapper {
    fun mapPushResult(
        localTasks: List<SeqraTask>,
        result: PushResult,
        createdAt: String,
        remoteTasks: List<SeqraTask> = emptyList(),
    ): ConflictMappingReport {
        val localById = localTasks.associateBy { it.id }
        val remoteById = remoteTasks.associateBy { it.id }
        val snapshots = mutableListOf<TaskConflictSnapshot>()
        var missingRemoteSnapshots = 0
        var malformedItems = 0
        var unknownLocalTasks = 0

        result.rejected.forEach { item ->
            if (!isVersionConflict(item)) return@forEach

            val taskId = item.id?.takeIf { it.isNotBlank() }
            if (taskId == null) {
                malformedItems += 1
                return@forEach
            }

            val local = localById[taskId]
            if (local == null) {
                unknownLocalTasks += 1
                return@forEach
            }

            val remote = item.task?.takeIf { it.id == taskId } ?: remoteById[taskId]
            if (remote == null) missingRemoteSnapshots += 1

            snapshots += TaskConflictSnapshot.from(
                local = local,
                remote = remote,
                remoteDevice = remote?.lastModifiedBy,
                createdAt = createdAt,
            )
        }

        return ConflictMappingReport(
            snapshots = snapshots,
            missingRemoteSnapshots = missingRemoteSnapshots,
            malformedItems = malformedItems,
            unknownLocalTasks = unknownLocalTasks,
        )
    }

    fun enrichRemoteSnapshots(
        snapshots: List<TaskConflictSnapshot>,
        remoteTasks: List<SeqraTask>,
    ): List<TaskConflictSnapshot> {
        val remoteById = remoteTasks.associateBy { it.id }
        return snapshots.map { snapshot ->
            if (snapshot.remoteTaskSnapshot != null) {
                snapshot
            } else {
                val remote = remoteById[snapshot.taskId]
                if (remote == null) {
                    snapshot
                } else {
                    snapshot.copy(
                        remoteVersion = remote.version,
                        remoteUpdatedAt = remote.updatedAt,
                        remoteTaskSnapshot = remote.toConflictSnapshot(),
                        remoteDevice = remote.lastModifiedBy,
                    )
                }
            }
        }
    }

    fun isVersionConflict(item: PushItemResult): Boolean {
        val reason = item.reason?.lowercase()
        val status = item.status?.lowercase()
        return reason == "version_conflict" ||
            reason == "conflict" ||
            status == "version_conflict" ||
            status == "conflict" ||
            (item.clientVersion != null && item.serverVersion != null)
    }

    suspend fun mapAndEnqueue(
        localTasks: List<SeqraTask>,
        result: PushResult,
        remoteTasks: List<SeqraTask> = emptyList(),
        serverUrl: String,
        createdAt: String,
        queue: PendingConflictQueue,
    ): ConflictMappingReport {
        val report = mapPushResult(localTasks, result, createdAt, remoteTasks)
        report.snapshots.forEach { snapshot ->
            queue.upsert(serverUrl, snapshot)
        }
        return report
    }
}
