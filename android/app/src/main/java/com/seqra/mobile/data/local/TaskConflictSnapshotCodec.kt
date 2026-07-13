package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.SeqraTaskSnapshot
import com.seqra.mobile.data.model.TaskConflictSnapshot
import org.json.JSONArray
import org.json.JSONObject

/** Codec for local conflict evidence; it never serializes a server request. */
object TaskConflictSnapshotCodec {
    fun encode(snapshot: TaskConflictSnapshot): String = snapshot.toJson().toString()

    fun decode(raw: String): TaskConflictSnapshot? = runCatching {
        if (raw.isBlank()) return null
        JSONObject(raw).toConflictSnapshot()
    }.getOrNull()

    fun encodeAll(snapshots: List<TaskConflictSnapshot>): String =
        JSONArray(snapshots.map { it.toJson() }).toString()

    fun decodeAll(raw: String): List<TaskConflictSnapshot> {
        if (raw.isBlank()) return emptyList()
        return runCatching {
            val array = JSONArray(raw)
            (0 until array.length()).mapNotNull { index ->
                array.optJSONObject(index)?.toConflictSnapshot()
            }
        }.getOrDefault(emptyList())
    }
}

private fun TaskConflictSnapshot.toJson(): JSONObject = JSONObject()
    .put("id", id)
    .put("taskId", taskId)
    .put("localVersion", localVersion)
    .put("remoteVersion", remoteVersion)
    .put("localUpdatedAt", localUpdatedAt)
    .put("remoteUpdatedAt", remoteUpdatedAt)
    .put("localTaskSnapshot", localTaskSnapshot.toJson())
    .put("remoteTaskSnapshot", remoteTaskSnapshot?.toJson())
    .put("remoteDevice", remoteDevice)
    .put("createdAt", createdAt)

private fun JSONObject.toConflictSnapshot(): TaskConflictSnapshot? {
    val id = optString("id").ifBlank { return null }
    val taskId = optString("taskId").ifBlank { return null }
    val local = optJSONObject("localTaskSnapshot")?.toTaskSnapshot() ?: return null
    val remote = optJSONObject("remoteTaskSnapshot")?.toTaskSnapshot()
    return TaskConflictSnapshot(
        id = id,
        taskId = taskId,
        localVersion = optInt("localVersion", local.version),
        remoteVersion = nullableInt("remoteVersion"),
        localUpdatedAt = nullableString("localUpdatedAt"),
        remoteUpdatedAt = nullableString("remoteUpdatedAt"),
        localTaskSnapshot = local,
        remoteTaskSnapshot = remote,
        remoteDevice = nullableString("remoteDevice"),
        createdAt = optString("createdAt"),
    )
}

private fun SeqraTaskSnapshot.toJson(): JSONObject = JSONObject()
    .put("taskId", taskId)
    .put("title", title)
    .put("module", module)
    .put("owner", owner)
    .put("startDate", startDate)
    .put("dueDate", dueDate)
    .put("status", status)
    .put("priority", priority)
    .put("progress", progress)
    .put("note", note)
    .put("noteColor", noteColor)
    .put("createdAt", createdAt)
    .put("updatedAt", updatedAt)
    .put("deletedAt", deletedAt)
    .put("sortOrder", sortOrder)
    .put("version", version)
    .put("lastModifiedBy", lastModifiedBy)

private fun JSONObject.toTaskSnapshot(): SeqraTaskSnapshot? {
    val taskId = optString("taskId").ifBlank { return null }
    return SeqraTaskSnapshot(
        taskId = taskId,
        title = optString("title"),
        module = optString("module"),
        owner = optString("owner", "我"),
        startDate = nullableString("startDate"),
        dueDate = nullableString("dueDate"),
        status = optString("status"),
        priority = nullableString("priority"),
        progress = optInt("progress", 0),
        note = nullableString("note"),
        noteColor = optString("noteColor", "paper"),
        createdAt = nullableString("createdAt"),
        updatedAt = nullableString("updatedAt"),
        deletedAt = nullableString("deletedAt"),
        sortOrder = optDouble("sortOrder", 0.0),
        version = optInt("version", 1),
        lastModifiedBy = nullableString("lastModifiedBy"),
    )
}

private fun JSONObject.nullableString(name: String): String? =
    if (has(name) && !isNull(name)) optString(name).ifBlank { null } else null

private fun JSONObject.nullableInt(name: String): Int? =
    if (has(name) && !isNull(name)) optInt(name) else null
