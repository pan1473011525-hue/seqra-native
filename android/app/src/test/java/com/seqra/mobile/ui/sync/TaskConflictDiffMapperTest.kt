package com.seqra.mobile.ui.sync

import com.seqra.mobile.data.model.SeqraTaskSnapshot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskConflictDiffMapperTest {
    @Test
    fun noDifferenceReturnsEmpty() {
        val snapshot = task("same")

        assertTrue(TaskConflictDiffMapper.map(snapshot, snapshot).isEmpty())
    }

    @Test
    fun titleDifferenceIsReported() {
        val diffs = TaskConflictDiffMapper.map(task("手机"), task("电脑"))

        assertEquals(listOf(TaskConflictDiffField.TITLE), diffs.map { it.field })
        assertEquals("手机", diffs.single().localValue)
        assertEquals("电脑", diffs.single().remoteValue)
    }

    @Test
    fun multipleDifferencesKeepProductFieldOrder() {
        val local = task("任务", module = "模块一", note = "手机备注")
        val remote = task("任务", module = "模块二", note = "电脑备注", priority = "低", status = "已完成")

        val fields = TaskConflictDiffMapper.map(local, remote).map { it.field }

        assertEquals(
            listOf(
                TaskConflictDiffField.MODULE,
                TaskConflictDiffField.PRIORITY,
                TaskConflictDiffField.STATUS,
                TaskConflictDiffField.NOTE,
            ),
            fields,
        )
    }

    @Test
    fun nullValueDifferenceIsReported() {
        val diffs = TaskConflictDiffMapper.map(task("任务", note = null), task("任务", note = "电脑备注"))

        assertEquals(TaskConflictDiffField.NOTE, diffs.single().field)
        assertEquals(null, diffs.single().localValue)
        assertEquals("电脑备注", diffs.single().remoteValue)
    }

    @Test
    fun missingRemoteSnapshotHasNoDisplayDiffs() {
        assertTrue(TaskConflictDiffMapper.map(task("任务"), null).isEmpty())
    }

    private fun task(
        title: String,
        module: String = "内容生产",
        note: String? = "便签",
        priority: String? = "高",
        status: String = "推进中",
    ) = SeqraTaskSnapshot(
        taskId = "task-1",
        title = title,
        module = module,
        owner = "我",
        startDate = "2026-07-13",
        dueDate = "2026-07-20",
        status = status,
        priority = priority,
        progress = 60,
        note = note,
        noteColor = "sage",
        createdAt = "2026-07-01T09:00:00Z",
        updatedAt = "2026-07-13T09:00:00Z",
        deletedAt = null,
        sortOrder = 0.0,
        version = 2,
        lastModifiedBy = "android",
    )
}
