package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.toConflictSnapshot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskConflictSnapshotCodecTest {
    @Test
    fun snapshotEncodeDecodeRoundTrips() {
        val snapshot = TaskConflictSnapshot.from(
            local = sampleTask(id = "local", version = 4),
            remote = sampleTask(id = "remote", version = 5, title = "电脑版本"),
            remoteDevice = "macbook",
            createdAt = "2026-07-13T10:00:00Z",
        )

        assertEquals(snapshot, TaskConflictSnapshotCodec.decode(TaskConflictSnapshotCodec.encode(snapshot)))
    }

    @Test
    fun taskMappingCopiesComparableTaskFields() {
        val task = sampleTask(id = "task-1", version = 7)

        val mapped = task.toConflictSnapshot()

        assertEquals(task.id, mapped.taskId)
        assertEquals(task.title, mapped.title)
        assertEquals(task.module, mapped.module)
        assertEquals(task.owner, mapped.owner)
        assertEquals(task.status.raw, mapped.status)
        assertEquals(task.priority?.raw, mapped.priority)
        assertEquals(task.note, mapped.note)
        assertEquals(task.version, mapped.version)
        assertEquals(task.lastModifiedBy, mapped.lastModifiedBy)
    }

    @Test
    fun nullableRemoteSnapshotRoundTrips() {
        val snapshot = TaskConflictSnapshot.from(
            local = sampleTask(id = "task-1", version = 2),
            remote = null,
            remoteDevice = null,
            createdAt = "now",
        )

        val decoded = TaskConflictSnapshotCodec.decode(TaskConflictSnapshotCodec.encode(snapshot))

        assertNotNull(decoded)
        assertNull(decoded?.remoteTaskSnapshot)
        assertNull(decoded?.remoteVersion)
        assertNull(decoded?.remoteDevice)
    }

    @Test
    fun missingRemoteSnapshotIsHandledWithoutInventingRemoteTask() {
        val snapshot = TaskConflictSnapshot.from(
            local = sampleTask(id = "task-1", version = 2),
            remote = null,
            remoteDevice = "desktop",
            createdAt = "now",
        )
        val encoded = TaskConflictSnapshotCodec.encode(snapshot)
            .replace("\"remoteTaskSnapshot\":null,", "")

        val decoded = TaskConflictSnapshotCodec.decode(encoded)

        assertNotNull(decoded)
        assertNull(decoded?.remoteTaskSnapshot)
        assertEquals("desktop", decoded?.remoteDevice)
    }

    @Test
    fun malformedSnapshotReturnsNull() {
        assertNull(TaskConflictSnapshotCodec.decode("not-json"))
        assertTrue(TaskConflictSnapshotCodec.decodeAll("not-json").isEmpty())
    }

    private fun sampleTask(
        id: String,
        version: Int,
        title: String = "手机版本",
    ) = SeqraTask(
        id = id,
        title = title,
        module = "内容生产",
        owner = "我",
        startDate = "2026-07-13",
        dueDate = "2026-07-20",
        status = TaskStatus.IN_PROGRESS,
        priority = TaskPriority.HIGH,
        progress = 60,
        note = "保留本地便签",
        updatedAt = "2026-07-13T09:00:00Z",
        noteColor = "sage",
        createdAt = "2026-07-01T09:00:00Z",
        version = version,
        lastModifiedBy = "android",
    )
}
