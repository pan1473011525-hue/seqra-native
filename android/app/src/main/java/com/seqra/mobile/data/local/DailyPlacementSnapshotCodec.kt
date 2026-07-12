package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.DailyTaskPlacement
import org.json.JSONArray
import org.json.JSONObject

object DailyPlacementSnapshotCodec {
    fun encode(placements: List<DailyTaskPlacement>): String =
        JSONArray(placements.map { it.toJson() }).toString()

    fun decode(raw: String): List<DailyTaskPlacement> {
        if (raw.isBlank()) return emptyList()
        val data = JSONArray(raw)
        return (0 until data.length()).mapNotNull { index ->
            data.optJSONObject(index)?.toPlacement()
        }
    }
}

private fun DailyTaskPlacement.toJson(): JSONObject =
    JSONObject()
        .put("id", id)
        .put("date", date)
        .put("taskId", taskId)
        .put("sortOrder", sortOrder)
        .put("createdAt", createdAt)
        .put("updatedAt", updatedAt)
        .put("deletedAt", deletedAt)

private fun JSONObject.toPlacement(): DailyTaskPlacement? {
    val date = nullableString("date") ?: return null
    val taskId = nullableString("taskId") ?: return null
    return DailyTaskPlacement(
        id = optString("id").ifBlank { "local-${java.util.UUID.randomUUID()}" },
        date = date,
        taskId = taskId,
        sortOrder = optInt("sortOrder", 0),
        createdAt = nullableString("createdAt"),
        updatedAt = nullableString("updatedAt"),
        deletedAt = nullableString("deletedAt"),
    )
}

private fun JSONObject.nullableString(name: String): String? =
    if (has(name) && !isNull(name)) optString(name).ifBlank { null } else null
