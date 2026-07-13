package com.seqra.mobile.ui.today

import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TodayAddSheetFilteringTest {
    @Test fun emptyCandidatesWhenAllTasksAreDoneOrAlreadyAdded() {
        val tasks = listOf(task("done", "已完成", TaskStatus.DONE), task("added", "已在今日"))
        val placements = listOf(DailyTaskPlacement(date = "2026-07-13", taskId = "added"))
        assertTrue(filterTodayAddCandidates(tasks, placements, "").isEmpty())
    }

    @Test fun searchNoResultReturnsEmpty() {
        assertTrue(filterTodayAddCandidates(listOf(task("one", "整理周报")), emptyList(), "不存在").isEmpty())
    }

    @Test fun searchMatchesTitleModuleAndOwner() {
        val tasks = listOf(task("title", "发布版本", module = "产品"), task("module", "普通任务", module = "设计"), task("owner", "普通任务", owner = "小林"))
        assertEquals("title", filterTodayAddCandidates(tasks, emptyList(), "版本").single().id)
        assertEquals("module", filterTodayAddCandidates(tasks, emptyList(), "设计").single().id)
        assertEquals("owner", filterTodayAddCandidates(tasks, emptyList(), "小林").single().id)
    }

    @Test fun existingTodayTaskIsExcluded() {
        val tasks = listOf(task("keep", "可添加"), task("existing", "已在今日"))
        val placements = listOf(DailyTaskPlacement(date = "2026-07-13", taskId = "existing"))
        assertEquals(listOf("keep"), filterTodayAddCandidates(tasks, placements, "").map { it.id })
    }

    @Test fun completedTaskIsExcluded() {
        val tasks = listOf(task("done", "完成", TaskStatus.DONE), task("todo", "待办"))
        assertEquals(listOf("todo"), filterTodayAddCandidates(tasks, emptyList(), "").map { it.id })
    }

    @Test fun longTitleRemainsAResultForTwoLineRendering() {
        val longTitle = "这是一个足够长的任务标题，用于验证添加到今日列表的结果不会在筛选阶段被截断"
        assertEquals(longTitle, filterTodayAddCandidates(listOf(task("long", longTitle)), emptyList(), "足够长").single().title)
    }

    private fun task(id: String, title: String, status: TaskStatus = TaskStatus.TODO, module: String = "模块", owner: String = "我") =
        SeqraTask(id = id, title = title, module = module, owner = owner, status = status)
}
