package com.seqra.mobile.data.repository

import com.seqra.mobile.data.local.PendingConflictQueue
import com.seqra.mobile.data.local.PendingConflictSnapshotStorage
import com.seqra.mobile.data.local.TaskConflictSnapshotCodec
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.remote.PushItemResult
import com.seqra.mobile.data.remote.PushResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ConflictDetectionMapperTest {
    @Test
    fun conflictResponseCreatesLocalAndRemoteSnapshot() {
        val local = sampleTask("task-1", version = 4, title = "手机版本")
        val remote = sampleTask("task-1", version = 5, title = "电脑版本").copy(lastModifiedBy = "macbook")
        val result = PushResult(
            accepted = emptyList(),
            rejected = listOf(
                PushItemResult(
                    id = "task-1",
                    status = "conflict",
                    reason = "version_conflict",
                    clientVersion = 4,
                    serverVersion = 5,
                    task = remote,
                ),
            ),
        )

        val report = ConflictDetectionMapper.mapPushResult(listOf(local), result, "now")

        assertEquals(1, report.snapshots.size)
        assertEquals("手机版本", report.snapshots.single().localTaskSnapshot.title)
        assertEquals("电脑版本", report.snapshots.single().remoteTaskSnapshot?.title)
        assertEquals(4, report.snapshots.single().localVersion)
        assertEquals(5, report.snapshots.single().remoteVersion)
        assertEquals("macbook", report.snapshots.single().remoteDevice)
    }

    @Test
    fun conflictConditionWithVersionsIsMappedEvenWithoutConflictReason() {
        val result = PushResult(
            accepted = emptyList(),
            rejected = listOf(
                PushItemResult(
                    id = "task-1",
                    status = "rejected",
                    reason = "stale task",
                    clientVersion = 2,
                    serverVersion = 3,
                    task = null,
                ),
            ),
        )

        val report = ConflictDetectionMapper.mapPushResult(
            listOf(sampleTask("task-1", version = 2)),
            result,
            "now",
        )

        assertEquals(1, report.snapshots.size)
        assertEquals(1, report.missingRemoteSnapshots)
        assertNull(report.snapshots.single().remoteTaskSnapshot)
    }

    @Test
    fun missingRemoteSnapshotDoesNotDeleteLocalTask() {
        val local = sampleTask("task-1", version = 2)
        val result = PushResult(
            accepted = emptyList(),
            rejected = listOf(PushItemResult("task-1", "conflict", "conflict", 2, 3, null)),
        )

        val report = ConflictDetectionMapper.mapPushResult(listOf(local), result, "now")

        assertEquals(local.id, report.snapshots.single().localTaskSnapshot.taskId)
        assertEquals(local.title, report.snapshots.single().localTaskSnapshot.title)
        assertEquals(1, report.missingRemoteSnapshots)
    }

    @Test
    fun malformedResponseIsSkippedAndReported() {
        val result = PushResult(
            accepted = emptyList(),
            rejected = listOf(PushItemResult(null, "conflict", "version_conflict", null, null, null)),
        )

        val report = ConflictDetectionMapper.mapPushResult(emptyList(), result, "now")

        assertTrue(report.snapshots.isEmpty())
        assertEquals(1, report.malformedItems)
    }

    @Test
    fun unknownLocalTaskIsSkippedWithoutInventingLocalSnapshot() {
        val result = PushResult(
            accepted = emptyList(),
            rejected = listOf(PushItemResult("unknown", "conflict", "conflict", 1, 2, null)),
        )

        val report = ConflictDetectionMapper.mapPushResult(emptyList(), result, "now")

        assertTrue(report.snapshots.isEmpty())
        assertEquals(1, report.unknownLocalTasks)
    }

    @Test
    fun acceptedSuccessDoesNotCreateConflictSnapshot() {
        val result = PushResult(
            accepted = listOf(PushItemResult("task-1", "accepted", null, null, 2, sampleTask("task-1", 2))),
            rejected = emptyList(),
        )

        val report = ConflictDetectionMapper.mapPushResult(listOf(sampleTask("task-1", 1)), result, "now")

        assertTrue(report.snapshots.isEmpty())
        assertEquals(0, report.missingRemoteSnapshots)
        assertEquals(0, report.malformedItems)
    }

    @Test
    fun mappedConflictIsInsertedIntoQueue() = runBlocking {
        val queue = PendingConflictQueue(FakeStorage())
        val result = PushResult(
            accepted = emptyList(),
            rejected = listOf(
                PushItemResult(
                    id = "task-1",
                    status = "conflict",
                    reason = "version_conflict",
                    clientVersion = 2,
                    serverVersion = 3,
                    task = sampleTask("task-1", version = 3, title = "电脑版本"),
                ),
            ),
        )

        ConflictDetectionMapper.mapAndEnqueue(
            localTasks = listOf(sampleTask("task-1", version = 2)),
            result = result,
            serverUrl = "http://desktop.local:3100",
            createdAt = "now",
            queue = queue,
        )

        assertEquals(listOf("task-1"), queue.load("http://desktop.local:3100").map { it.taskId })
    }

    private class FakeStorage : PendingConflictSnapshotStorage {
        private val values = mutableMapOf<String, String>()

        override suspend fun load(serverUrl: String): List<TaskConflictSnapshot> =
            TaskConflictSnapshotCodec.decodeAll(values[serverUrl].orEmpty())

        override suspend fun save(serverUrl: String, snapshots: List<TaskConflictSnapshot>) {
            values[serverUrl] = TaskConflictSnapshotCodec.encodeAll(snapshots)
        }

        override suspend fun clear(serverUrl: String) {
            values.remove(serverUrl)
        }
    }

    private fun sampleTask(id: String, version: Int, title: String = "任务") = SeqraTask(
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
        lastModifiedBy = "android",
    )
}
