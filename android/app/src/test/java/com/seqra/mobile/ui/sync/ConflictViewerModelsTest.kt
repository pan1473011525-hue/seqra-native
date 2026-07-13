package com.seqra.mobile.ui.sync

import com.seqra.mobile.data.model.SeqraTaskSnapshot
import com.seqra.mobile.data.model.TaskConflictSnapshot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ConflictViewerModelsTest {
    @Test
    fun emptyConflictListProducesNoItems() {
        val items = emptyList<TaskConflictSnapshot>().map { it.toListItemPresentation() }

        assertTrue(items.isEmpty())
    }

    @Test
    fun multipleConflictsProduceOneItemPerTask() {
        val items = listOf(snapshot("task-1", version = 2), snapshot("task-2", version = 3))
            .map { it.toListItemPresentation() }

        assertEquals(listOf("task-1", "task-2"), items.map { it.taskId })
        assertEquals(listOf(2, 3), items.map { it.localVersion })
    }

    @Test
    fun snapshotDisplayIncludesRequestedFields() {
        val fields = snapshot("task-1").toFieldPresentations()

        assertEquals(
            listOf("标题", "模块", "负责人", "状态", "优先级", "日期", "备注"),
            fields.map { it.label },
        )
        assertEquals("任务 task-1", fields.first { it.label == "标题" }.local)
        assertEquals("内容生产", fields.first { it.label == "模块" }.remote)
    }

    @Test
    fun missingRemoteSnapshotUsesReadOnlyPlaceholder() {
        val fields = snapshot("task-1").copy(remoteTaskSnapshot = null).toFieldPresentations()

        assertTrue(fields.all { it.remote == "暂无远端快照" })
    }

    @Test
    fun resolutionActionsExposeRemoteChoiceOnlyWhenSnapshotExists() {
        assertTrue(snapshot("task-1").canKeepRemote)
        assertTrue(!snapshot("task-2").copy(remoteTaskSnapshot = null).canKeepRemote)
    }

    private fun snapshot(taskId: String, version: Int = 2): TaskConflictSnapshot {
        val local = task(taskId, version = version)
        return TaskConflictSnapshot(
            id = taskId,
            taskId = taskId,
            localVersion = version,
            remoteVersion = version + 1,
            localUpdatedAt = local.updatedAt,
            remoteUpdatedAt = "2026-07-13T10:00:00Z",
            localTaskSnapshot = local,
            remoteTaskSnapshot = task(taskId, version = version + 1).copy(title = "电脑版本"),
            remoteDevice = "desktop",
            createdAt = "2026-07-13T10:00:00Z",
        )
    }

    private fun task(taskId: String, version: Int) = SeqraTaskSnapshot(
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
}
