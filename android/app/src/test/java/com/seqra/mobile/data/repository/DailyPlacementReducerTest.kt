package com.seqra.mobile.data.repository

import com.seqra.mobile.data.model.DailyPlacementMutationType
import com.seqra.mobile.data.model.DailyPlacementReorderItem
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.PendingDailyPlacementMutation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DailyPlacementReducerTest {
    private val url = "http://server:3100"
    private val date = "2026-07-13"

    @Test fun serverOnly() = assertEquals(listOf("p1"), ids(DailyPlacementReducer.reduce(listOf(server("p1", "t1", 0)), emptyList())))
    @Test fun pendingAdd() {
        val result = reduce(listOf(add("t2", "local-2", 1)))
        assertEquals(listOf("t1", "t2"), result.map { it.taskId })
        assertTrue(result.last().id.startsWith("local-"))
    }
    @Test fun pendingRemoveHidesServerPlacement() = assertFalse(reduce(listOf(remove("t1", "p1"))).any { it.id == "p1" })
    @Test fun addThenRemoveCancelsLocalPlacement() {
        val mutations = listOf(add("t2", "local-2", 1), remove("t2", "local-2"))
        assertFalse(reduce(mutations).any { it.taskId == "t2" })
    }
    @Test fun addThenReorderUsesFinalOrder() {
        val result = reduce(listOf(add("t2", "local-2", 1), reorder("t2", 0), reorder("t2", 3)))
        assertEquals(listOf("t1", "t2"), result.map { it.taskId })
        assertEquals(3, result.last().sortOrder)
    }
    @Test fun serverReorderUsesTaskIdMapping() {
        val result = reduce(listOf(reorder("t1", 4)))
        assertEquals(4, result.single().sortOrder)
    }
    @Test fun multipleReordersKeepLatest() {
        val result = reduce(listOf(reorder("t1", 4), reorder("t1", 2)))
        assertEquals(2, result.single().sortOrder)
    }
    @Test fun pullSnapshotDoesNotErasePendingRemove() {
        val pulled = listOf(server("p1", "t1", 0), server("p2", "t2", 1))
        assertEquals(listOf("t2"), DailyPlacementReducer.reduce(pulled, listOf(remove("t1", "p1"))).map { it.taskId })
    }
    @Test fun pullSnapshotDoesNotErasePendingAdd() {
        val pulled = listOf(server("p1", "t1", 0))
        assertEquals(listOf("t1", "t2"), DailyPlacementReducer.reduce(pulled, listOf(add("t2", "local-2", 1))).map { it.taskId })
    }
    @Test fun duplicateTaskAndDateIsDeduplicated() {
        val result = DailyPlacementReducer.reduce(listOf(server("p1", "t1", 0), server("p2", "t1", 1)), emptyList())
        assertEquals(1, result.size)
    }
    @Test fun localAddIsNotDuplicatedAfterServerSnapshot() {
        val result = DailyPlacementReducer.reduce(listOf(server("server-1", "t2", 1)), listOf(add("t2", "local-2", 0)))
        assertEquals(1, result.count { it.taskId == "t2" })
        assertEquals("server-1", result.single { it.taskId == "t2" }.id)
    }
    @Test fun stableSortUsesSortOrderThenId() {
        val result = DailyPlacementReducer.reduce(listOf(server("b", "t2", 0), server("a", "t1", 0)), emptyList())
        assertEquals(listOf("a", "b"), ids(result))
    }

    private fun reduce(mutations: List<PendingDailyPlacementMutation>) =
        DailyPlacementReducer.reduce(listOf(server("p1", "t1", 0)), mutations)

    private fun server(id: String, taskId: String, sortOrder: Int) = DailyTaskPlacement(id = id, date = date, taskId = taskId, sortOrder = sortOrder, createdAt = "2026-07-13T00:00:00Z")
    private fun add(taskId: String, placementId: String, sortOrder: Int) = PendingDailyPlacementMutation(type = DailyPlacementMutationType.ADD, placementId = placementId, taskId = taskId, date = date, sortOrder = sortOrder, serverUrl = url)
    private fun remove(taskId: String, placementId: String) = PendingDailyPlacementMutation(type = DailyPlacementMutationType.REMOVE, placementId = placementId, taskId = taskId, date = date, serverUrl = url)
    private fun reorder(taskId: String, sortOrder: Int) = PendingDailyPlacementMutation(type = DailyPlacementMutationType.REORDER, date = date, serverUrl = url, items = listOf(DailyPlacementReorderItem(taskId = taskId, sortOrder = sortOrder)))
    private fun ids(placements: List<DailyTaskPlacement>) = placements.map { it.id }
}
