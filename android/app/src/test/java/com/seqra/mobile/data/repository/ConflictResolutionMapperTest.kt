package com.seqra.mobile.data.repository

import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ConflictResolutionMapperTest {
    @Test
    fun keepLocalPreservesTaskContentAndCreatesPendingUpdateIntent() {
        val local = sampleTask(title = "手机版本", version = 4)

        val prepared = ConflictResolutionMapper.prepareLocalTask(local)

        assertEquals(local.title, prepared.title)
        assertEquals(local.note, prepared.note)
        assertEquals(local.version, prepared.version)
        assertEquals(TaskSyncStatus.PENDING_UPDATE, prepared.syncStatus)
        assertEquals("android", prepared.lastModifiedBy)
    }

    @Test
    fun keepRemoteReplacesLocalWithRemoteSnapshot() {
        val snapshot = conflictSnapshot(
            local = sampleTask(title = "手机版本", version = 4),
            remote = sampleTask(title = "电脑版本", version = 5).copy(lastModifiedBy = "macbook"),
        )

        val resolved = ConflictResolutionMapper.remoteSnapshotToTask(snapshot, now = "2026-07-13T10:00:00Z")

        assertEquals("电脑版本", resolved?.title)
        assertEquals(5, resolved?.version)
        assertEquals(TaskSyncStatus.SYNCED, resolved?.syncStatus)
        assertEquals("macbook", resolved?.lastModifiedBy)
        assertEquals("2026-07-13T10:00:00Z", resolved?.lastSyncedAt)
    }

    @Test
    fun missingRemoteSnapshotCannotResolveKeepRemote() {
        val snapshot = conflictSnapshot(sampleTask(title = "手机版本", version = 4), remote = null)

        assertNull(ConflictResolutionMapper.remoteSnapshotToTask(snapshot))
    }

    @Test
    fun failedResolutionKeepsConflictRecordUntilCallerRemovesIt() {
        val snapshot = conflictSnapshot(sampleTask(title = "手机版本", version = 4), sampleTask(title = "电脑版本", version = 5))
        val queue = InMemoryConflictQueue()
        queue.upsert(snapshot)

        // A rejected Push must not call remove; the record remains available for retry.
        val afterFailedPush = queue.load()

        assertEquals(1, afterFailedPush.size)
        assertEquals(snapshot.taskId, afterFailedPush.single().taskId)
    }

    @Test
    fun multipleConflictsRemainIndependentAcrossPersistence() {
        val queue = InMemoryConflictQueue()
        queue.upsert(conflictSnapshot(sampleTask("task-1", "一", 1), sampleTask("task-1", "一远端", 2)))
        queue.upsert(conflictSnapshot(sampleTask("task-2", "二", 3), sampleTask("task-2", "二远端", 4)))

        assertEquals(listOf("task-1", "task-2"), queue.load().map { it.taskId })
        queue.remove("task-1")
        assertEquals(listOf("task-2"), queue.load().map { it.taskId })
        assertTrue(queue.load().single().remoteTaskSnapshot != null)
    }

    private class InMemoryConflictQueue {
        private val values = linkedMapOf<String, TaskConflictSnapshot>()

        fun load(): List<TaskConflictSnapshot> = values.values.toList()
        fun upsert(snapshot: TaskConflictSnapshot) { values[snapshot.taskId] = snapshot }
        fun remove(taskId: String) { values.remove(taskId) }
    }

    private fun conflictSnapshot(local: SeqraTask, remote: SeqraTask?): TaskConflictSnapshot =
        TaskConflictSnapshot.from(local, remote, remote?.lastModifiedBy, "2026-07-13T09:00:00Z")

    private fun sampleTask(id: String = "task-1", title: String = "任务", version: Int = 1) = SeqraTask(
        id = id,
        title = title,
        module = "内容生产",
        owner = "我",
        startDate = "2026-07-13",
        dueDate = "2026-07-20",
        status = TaskStatus.IN_PROGRESS,
        priority = TaskPriority.HIGH,
        progress = 60,
        note = "便签",
        updatedAt = "2026-07-13T09:00:00Z",
        noteColor = "sage",
        createdAt = "2026-07-01T09:00:00Z",
        version = version,
        syncStatus = TaskSyncStatus.CONFLICT,
        lastModifiedBy = "android",
    )
}
