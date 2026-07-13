package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.SeqraTaskSnapshot
import com.seqra.mobile.data.model.TaskConflictSnapshot
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PendingConflictQueueTest {
    @Test
    fun emptyQueueLoadsEmpty() = runBlocking {
        val queue = queue()

        assertTrue(queue.load("http://phone.local:3100").isEmpty())
    }

    @Test
    fun saveAndLoadPersistsSnapshots() = runBlocking {
        val queue = queue()
        val snapshot = snapshot("task-1", version = 2)

        queue.upsert("http://phone.local:3100", snapshot)

        assertEquals(listOf(snapshot), queue.load("http://phone.local:3100"))
    }

    @Test
    fun multipleConflictsAreKept() = runBlocking {
        val queue = queue()
        val url = "http://phone.local:3100"

        queue.upsert(url, snapshot("task-1", version = 2))
        queue.upsert(url, snapshot("task-2", version = 4))

        assertEquals(listOf("task-1", "task-2"), queue.load(url).map { it.taskId })
    }

    @Test
    fun upsertSameTaskReplacesWithoutDuplicate() = runBlocking {
        val queue = queue()
        val url = "http://phone.local:3100"

        queue.upsert(url, snapshot("task-1", version = 2))
        queue.upsert(url, snapshot("task-1", version = 3))

        assertEquals(1, queue.load(url).size)
        assertEquals(3, queue.load(url).single().localVersion)
    }

    @Test
    fun removeSingleConflict() = runBlocking {
        val queue = queue()
        val url = "http://phone.local:3100"
        queue.upsert(url, snapshot("task-1", version = 2))
        queue.upsert(url, snapshot("task-2", version = 3))

        queue.remove(url, "task-1")

        assertEquals(listOf("task-2"), queue.load(url).map { it.taskId })
    }

    @Test
    fun removeAllKeepsServerNamespaceEmpty() = runBlocking {
        val queue = queue()
        val url = "http://phone.local:3100"
        queue.upsert(url, snapshot("task-1", version = 2))

        queue.removeAll(url)

        assertTrue(queue.load(url).isEmpty())
        queue.upsert(url, snapshot("task-2", version = 3))
        assertEquals(listOf("task-2"), queue.load(url).map { it.taskId })
    }

    @Test
    fun clearAllRemovesStorageKey() = runBlocking {
        val storage = FakeStorage()
        val queue = PendingConflictQueue(storage)
        val url = "http://phone.local:3100"
        queue.upsert(url, snapshot("task-1", version = 2))

        queue.clear(url)

        assertTrue(queue.load(url).isEmpty())
        assertTrue(storage.clearedUrls.contains(url))
    }

    @Test
    fun serverUrlsAreIsolated() = runBlocking {
        val queue = queue()
        queue.upsert("http://one.local:3100", snapshot("task-1", version = 2))
        queue.upsert("http://two.local:3100", snapshot("task-2", version = 3))

        assertEquals(listOf("task-1"), queue.load("http://one.local:3100").map { it.taskId })
        assertEquals(listOf("task-2"), queue.load("http://two.local:3100").map { it.taskId })
    }

    @Test
    fun malformedStorageIsHandledByCodec() = runBlocking {
        val storage = FakeStorage()
        storage.rawByServer["http://one.local:3100"] = "not-json"

        val loaded = storage.load("http://one.local:3100")

        assertTrue(loaded.isEmpty())
    }

    private fun queue(): PendingConflictQueue = PendingConflictQueue(FakeStorage())

    private fun snapshot(taskId: String, version: Int): TaskConflictSnapshot {
        val task = SeqraTaskSnapshot(
            taskId = taskId,
            title = "任务 $taskId",
            module = "内容生产",
            owner = "我",
            startDate = "2026-07-13",
            dueDate = "2026-07-20",
            status = "推进中",
            priority = "高",
            progress = 60,
            note = "便签",
            noteColor = "sage",
            createdAt = "2026-07-01T09:00:00Z",
            updatedAt = "2026-07-13T09:00:00Z",
            deletedAt = null,
            sortOrder = 0.0,
            version = version,
            lastModifiedBy = "android",
        )
        return TaskConflictSnapshot(
            id = taskId,
            taskId = taskId,
            localVersion = version,
            remoteVersion = version + 1,
            localUpdatedAt = task.updatedAt,
            remoteUpdatedAt = "2026-07-13T10:00:00Z",
            localTaskSnapshot = task,
            remoteTaskSnapshot = task.copy(title = "电脑版本", version = version + 1),
            remoteDevice = "desktop",
            createdAt = "2026-07-13T10:00:00Z",
        )
    }

    private class FakeStorage : PendingConflictSnapshotStorage {
        val rawByServer = mutableMapOf<String, String>()
        val clearedUrls = mutableSetOf<String>()

        override suspend fun load(serverUrl: String): List<TaskConflictSnapshot> =
            TaskConflictSnapshotCodec.decodeAll(rawByServer[serverUrl].orEmpty())

        override suspend fun save(serverUrl: String, snapshots: List<TaskConflictSnapshot>) {
            rawByServer[serverUrl] = TaskConflictSnapshotCodec.encodeAll(snapshots)
        }

        override suspend fun clear(serverUrl: String) {
            clearedUrls += serverUrl
            rawByServer.remove(serverUrl)
        }
    }
}
