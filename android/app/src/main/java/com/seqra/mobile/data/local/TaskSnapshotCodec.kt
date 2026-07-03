package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import org.json.JSONArray
import org.json.JSONObject

object TaskSnapshotCodec {
    fun encode(tasks: List<SeqraTask>): String =
        JSONArray(tasks.map { it.toJson() }).toString()

    fun decode(raw: String): List<SeqraTask> {
        if (raw.isBlank()) return emptyList()
        val data = JSONArray(raw)
        return (0 until data.length()).mapNotNull { index ->
            data.optJSONObject(index)?.toTask()
        }
    }
}

private fun SeqraTask.toJson(): JSONObject =
    JSONObject()
        .put("id", id)
        .put("title", title)
        .put("module", module)
        .put("owner", owner)
        .put("startDate", startDate)
        .put("dueDate", dueDate)
        .put("status", status.raw)
        .put("priority", priority?.raw)
        .put("progress", progress)
        .put("note", note)
        .put("updatedAt", updatedAt)
        .put("noteColor", noteColor)
        .put("createdAt", createdAt)
        .put("deletedAt", deletedAt)
        .put("sortOrder", sortOrder)
        .put("version", version)
        .put("syncStatus", syncStatus.raw)
        .put("lastModifiedBy", lastModifiedBy)
        .put("lastSyncedAt", lastSyncedAt)

private fun JSONObject.toTask(): SeqraTask =
    SeqraTask(
        id = optString("id"),
        title = optString("title"),
        module = optString("module"),
        owner = optString("owner", "我"),
        startDate = nullableString("startDate"),
        dueDate = nullableString("dueDate"),
        status = TaskStatus.from(nullableString("status")),
        priority = nullableString("priority")?.let(TaskPriority::from),
        progress = optInt("progress", 0).coerceIn(0, 100),
        note = nullableString("note"),
        updatedAt = nullableString("updatedAt"),
        noteColor = optString("noteColor", "paper"),
        createdAt = nullableString("createdAt"),
        deletedAt = nullableString("deletedAt"),
        sortOrder = optDouble("sortOrder", 0.0),
        version = optInt("version", 1),
        syncStatus = TaskSyncStatus.from(nullableString("syncStatus")),
        lastModifiedBy = optString("lastModifiedBy", "android"),
        lastSyncedAt = nullableString("lastSyncedAt"),
    )

private fun JSONObject.nullableString(name: String): String? =
    if (has(name) && !isNull(name)) optString(name).ifBlank { null } else null
