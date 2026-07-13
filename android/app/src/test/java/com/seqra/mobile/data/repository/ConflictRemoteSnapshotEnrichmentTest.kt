package com.seqra.mobile.data.repository

import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.remote.PushItemResult
import com.seqra.mobile.data.remote.PushResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test

class ConflictRemoteSnapshotEnrichmentTest {
    @Test
    fun pushConflictAndFetchSuccessWritesRemoteSnapshot() {
        val local = sampleTask("task-1", "手机", 2)
        val remote = sampleTask("task-1", "电脑", 3)
        val report = ConflictDetectionMapper.mapPushResult(
            localTasks = listOf(local),
            result = conflictResult("task-1", clientVersion = 2, serverVersion = 3),
            createdAt = "now",
            remoteTasks = listOf(remote),
        )

        assertEquals("电脑", report.snapshots.single().remoteTaskSnapshot?.title)
        assertEquals(3, report.snapshots.single().remoteVersion)
        assertEquals(0, report.missingRemoteSnapshots)
    }

    @Test
    fun fetchFailureKeepsLocalOnlyConflict() {
        val local = sampleTask("task-1", "手机", 2)
        val report = ConflictDetectionMapper.mapPushResult(
            localTasks = listOf(local),
            result = conflictResult("task-1", clientVersion = 2, serverVersion = 3),
            createdAt = "now",
            remoteTasks = emptyList(),
        )

        assertNull(report.snapshots.single().remoteTaskSnapshot)
        assertEquals(1, report.missingRemoteSnapshots)
        assertEquals("手机", report.snapshots.single().localTaskSnapshot.title)
    }

    @Test
    fun multipleConflictsMapToMatchingRemoteTasks() {
        val locals = listOf(sampleTask("task-1", "手机一", 2), sampleTask("task-2", "手机二", 4))
        val remotes = listOf(sampleTask("task-2", "电脑二", 5), sampleTask("task-1", "电脑一", 3))
        val report = ConflictDetectionMapper.mapPushResult(
            localTasks = locals,
            result = PushResult(
                accepted = emptyList(),
                rejected = listOf(
                    conflictItem("task-1", 2, 3),
                    conflictItem("task-2", 4, 5),
                ),
            ),
            createdAt = "now",
            remoteTasks = remotes,
        )

        val byId = report.snapshots.associateBy { it.taskId }
        assertEquals("电脑一", byId.getValue("task-1").remoteTaskSnapshot?.title)
        assertEquals("电脑二", byId.getValue("task-2").remoteTaskSnapshot?.title)
    }

    @Test
    fun missingRemoteTaskDoesNotReplaceLocalSnapshot() {
        val local = sampleTask("task-1", "手机", 2)
        val snapshot = TaskConflictSnapshot.from(local, remote = null, remoteDevice = null, createdAt = "now")

        val enriched = ConflictDetectionMapper.enrichRemoteSnapshots(
            snapshots = listOf(snapshot),
            remoteTasks = listOf(sampleTask("other", "其他任务", 9)),
        ).single()

        assertSame(snapshot, enriched)
        assertEquals("手机", enriched.localTaskSnapshot.title)
        assertNull(enriched.remoteTaskSnapshot)
    }

    @Test
    fun existingRemoteSnapshotIsNotOverwrittenDuringRefresh() {
        val local = sampleTask("task-1", "手机", 2)
        val originalRemote = sampleTask("task-1", "原电脑版本", 3)
        val newerRemote = sampleTask("task-1", "新电脑版本", 4)
        val snapshot = TaskConflictSnapshot.from(local, originalRemote, "mac", "now")

        val refreshed = ConflictDetectionMapper.enrichRemoteSnapshots(listOf(snapshot), listOf(newerRemote)).single()

        assertSame(snapshot, refreshed)
        assertEquals("原电脑版本", refreshed.remoteTaskSnapshot?.title)
    }

    private fun conflictResult(id: String, clientVersion: Int, serverVersion: Int) = PushResult(
        accepted = emptyList(),
        rejected = listOf(conflictItem(id, clientVersion, serverVersion)),
    )

    private fun conflictItem(id: String, clientVersion: Int, serverVersion: Int) = PushItemResult(
        id = id,
        status = "conflict",
        reason = "version_conflict",
        clientVersion = clientVersion,
        serverVersion = serverVersion,
        task = null,
    )

    private fun sampleTask(id: String, title: String, version: Int) = SeqraTask(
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
        noteColor = "sage",
        version = version,
        updatedAt = "2026-07-13T09:00:00Z",
        lastModifiedBy = "desktop",
    )
}
