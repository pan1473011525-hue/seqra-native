package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.DailyPlacementMutationType
import com.seqra.mobile.data.model.DailyPlacementReorderItem
import com.seqra.mobile.data.model.MutationState
import com.seqra.mobile.data.model.PendingDailyPlacementMutation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DailyPlacementMutationCodecTest {
    private val url = "http://server:3100"

    @Test fun addRoundTrips() = assertRoundTrip(PendingDailyPlacementMutation(type = DailyPlacementMutationType.ADD, taskId = "task-1", date = "2026-07-13", serverUrl = url))
    @Test fun removeRoundTrips() = assertRoundTrip(PendingDailyPlacementMutation(type = DailyPlacementMutationType.REMOVE, placementId = "p-1", taskId = "task-1", date = "2026-07-13", serverUrl = url))
    @Test fun reorderRoundTrips() = assertRoundTrip(PendingDailyPlacementMutation(type = DailyPlacementMutationType.REORDER, date = "2026-07-13", serverUrl = url, items = listOf(DailyPlacementReorderItem("task-1", "p-1", 0))))
    @Test fun serverUrlIsPreserved() = assertEquals(url, DailyPlacementMutationCodec.decode(DailyPlacementMutationCodec.encode(listOf(sample()))).single().serverUrl)
    @Test fun emptyListRoundTrips() = assertTrue(DailyPlacementMutationCodec.decode(DailyPlacementMutationCodec.encode(emptyList())).isEmpty())
    @Test fun malformedJsonReturnsEmpty() = assertTrue(DailyPlacementMutationCodec.decode("not-json").isEmpty())
    @Test fun orderIsPreserved() {
        val input = listOf(sample("1"), sample("2"))
        assertEquals(input.map { it.id }, DailyPlacementMutationCodec.decode(DailyPlacementMutationCodec.encode(input)).map { it.id })
    }
    @Test fun retryCountAndStateArePreserved() {
        val input = sample().copy(retryCount = 3, lastError = "timeout", state = MutationState.FAILED)
        assertEquals(input, DailyPlacementMutationCodec.decode(DailyPlacementMutationCodec.encode(listOf(input))).single())
    }

    private fun sample(id: String = "mutation-1") = PendingDailyPlacementMutation(
        id = id,
        type = DailyPlacementMutationType.ADD,
        taskId = "task-1",
        date = "2026-07-13",
        serverUrl = url,
    )

    private fun assertRoundTrip(input: PendingDailyPlacementMutation) {
        assertEquals(input, DailyPlacementMutationCodec.decode(DailyPlacementMutationCodec.encode(listOf(input))).single())
    }
}
