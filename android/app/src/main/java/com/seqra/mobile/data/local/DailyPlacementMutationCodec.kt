package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.DailyPlacementMutationType
import com.seqra.mobile.data.model.DailyPlacementReorderItem
import com.seqra.mobile.data.model.MutationState
import com.seqra.mobile.data.model.PendingDailyPlacementMutation
import org.json.JSONArray
import org.json.JSONObject

object DailyPlacementMutationCodec {
    fun encode(mutations: List<PendingDailyPlacementMutation>): String =
        JSONArray(mutations.map { it.toJson() }).toString()

    fun decode(raw: String): List<PendingDailyPlacementMutation> {
        if (raw.isBlank()) return emptyList()
        return runCatching {
            val data = JSONArray(raw)
            (0 until data.length()).mapNotNull { index ->
                data.optJSONObject(index)?.toMutation()
            }
        }.getOrDefault(emptyList())
    }
}

private fun PendingDailyPlacementMutation.toJson(): JSONObject = JSONObject()
    .put("id", id)
    .put("type", type.raw)
    .put("placementId", placementId)
    .put("taskId", taskId)
    .put("date", date)
    .put("sortOrder", sortOrder)
    .put("items", JSONArray(items.map { item ->
        JSONObject()
            .put("taskId", item.taskId)
            .put("placementId", item.placementId)
            .put("sortOrder", item.sortOrder)
    }))
    .put("createdAt", createdAt)
    .put("updatedAt", updatedAt)
    .put("serverUrl", serverUrl)
    .put("retryCount", retryCount)
    .put("nextRetryAtEpochMs", nextRetryAtEpochMs)
    .put("lastError", lastError)
    .put("state", state.raw)

private fun JSONObject.toMutation(): PendingDailyPlacementMutation? {
    val id = optString("id").ifBlank { return null }
    val type = DailyPlacementMutationType.from(optString("type")) ?: return null
    val date = optString("date").ifBlank { return null }
    val serverUrl = optString("serverUrl").ifBlank { return null }
    val items = optJSONArray("items")?.let { array ->
        (0 until array.length()).mapNotNull { index ->
            array.optJSONObject(index)?.let { item ->
                val taskId = item.optString("taskId").ifBlank { return@let null }
                DailyPlacementReorderItem(
                    taskId = taskId,
                    placementId = item.optString("placementId").ifBlank { null },
                    sortOrder = item.optInt("sortOrder", 0),
                )
            }
        }
    }.orEmpty()
    return PendingDailyPlacementMutation(
        id = id,
        type = type,
        placementId = optString("placementId").ifBlank { null },
        taskId = optString("taskId").ifBlank { null },
        date = date,
        sortOrder = if (has("sortOrder") && !isNull("sortOrder")) optInt("sortOrder") else null,
        items = items,
        createdAt = optString("createdAt"),
        updatedAt = optString("updatedAt").ifBlank { optString("createdAt") },
        serverUrl = serverUrl,
        retryCount = optInt("retryCount", 0),
        nextRetryAtEpochMs = if (has("nextRetryAtEpochMs") && !isNull("nextRetryAtEpochMs")) optLong("nextRetryAtEpochMs") else null,
        lastError = optString("lastError").ifBlank { null },
        state = MutationState.from(optString("state")),
    )
}
