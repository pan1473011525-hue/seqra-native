package com.seqra.mobile.data.remote

import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.SeqraModule
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.data.model.defaultProgress
import com.seqra.mobile.data.model.ConnectionFailureKind
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.time.Instant
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.suspendCancellableCoroutine

data class HealthResult(
    val name: String,
    val version: String,
    val syncGuardVersion: String,
    val serverId: String? = null,
)

data class PairingVerificationResult(
    val deviceId: String,
    val serverUrl: String,
    val deviceName: String,
    val pairedAt: String,
)

data class PushItemResult(
    val id: String?,
    val status: String?,
    val reason: String?,
    val clientVersion: Int?,
    val serverVersion: Int?,
    val task: SeqraTask?,
)

data class PushResult(
    val accepted: List<PushItemResult>,
    val rejected: List<PushItemResult>,
)

data class TaskPullResult(
    val tasks: List<SeqraTask>,
    val modules: List<SeqraModule>,
    val dailyPlacements: List<DailyTaskPlacement>,
)

data class DailyPlacementReorderRequest(
    val taskId: String,
    val placementId: String,
    val sortOrder: Int,
)

class SeqraApiClient {
    private val client = OkHttpClient.Builder()
        .connectTimeout(3, TimeUnit.SECONDS)
        .readTimeout(3, TimeUnit.SECONDS)
        .writeTimeout(3, TimeUnit.SECONDS)
        .callTimeout(5, TimeUnit.SECONDS)
        .build()

    suspend fun health(serverUrl: String): HealthResult {
        val body = getJson("$serverUrl/health")
        if (!body.optBoolean("ok", false) || body.optString("service") != EXPECTED_SERVICE_NAME) {
            throw SeqraApiException(ConnectionFailureKind.PROTOCOL, "不是有效的 Seqra 服务")
        }
        if (body.optString("syncGuardVersion") != EXPECTED_SYNC_GUARD_VERSION) {
            throw SeqraApiException(ConnectionFailureKind.PROTOCOL, "同步服务版本不兼容")
        }
        val data = body.optJSONObject("data") ?: body
        return HealthResult(
            name = data.optString("name", data.optString("service", "seqra-lan-server")),
            version = data.optString("version"),
            syncGuardVersion = data.optString("syncGuardVersion"),
            serverId = data.optString("serverId").ifBlank { null },
        )
    }

    suspend fun fetchTasks(serverUrl: String): TaskPullResult {
        val body = getJson("$serverUrl/api/v1/tasks?includeDeleted=1")
        val data = body.optJSONArray("data") ?: JSONArray()
        val tasks = (0 until data.length()).mapNotNull { index ->
            data.optJSONObject(index)?.toSeqraTask()
        }
        val modules = body.optJSONArray("modules").toSeqraModules()
        val dailyPlacements = body.optJSONArray("daily_task_placements").toDailyTaskPlacements()
        return TaskPullResult(tasks = tasks, modules = modules, dailyPlacements = dailyPlacements)
    }

    suspend fun pushTasks(serverUrl: String, deviceId: String, tasks: List<SeqraTask>): PushResult {
        val payload = JSONObject()
            .put("tasks", JSONArray(tasks.map { it.toPushJson() }))
            .put("deviceId", deviceId.ifBlank { "android-unknown" })
            .put("userId", "local_user")
            .put("platform", "android")

        val body = postJson("$serverUrl/api/v1/sync/push", payload)
        val data = body.getJSONObject("data")
        return PushResult(
            accepted = data.optJSONArray("accepted").toPushItems(),
            rejected = data.optJSONArray("rejected").toPushItems(),
        )
    }

    suspend fun addDailyPlacement(serverUrl: String, date: String, taskId: String): DailyTaskPlacement {
        val body = postJson(
            "$serverUrl/api/v1/daily-task-placements",
            JSONObject().put("date", date).put("task_id", taskId),
        )
        return body.optJSONObject("data")?.toDailyTaskPlacement()
            ?: throw SeqraApiException(ConnectionFailureKind.PROTOCOL, "添加今日任务响应缺少 placement")
    }

    suspend fun verifyPairing(serverUrl: String, pairingCode: String, deviceName: String): PairingVerificationResult {
        val body = postJson(
            "$serverUrl/api/v1/pairing/verify",
            JSONObject()
                .put("pairingCode", pairingCode)
                .put("deviceName", deviceName)
                .put("platform", "android"),
        )
        val data = body.optJSONObject("data")
            ?: throw SeqraApiException(ConnectionFailureKind.PROTOCOL, "配对响应缺少 data")
        val deviceId = data.optString("deviceId").ifBlank {
            throw SeqraApiException(ConnectionFailureKind.PROTOCOL, "配对响应缺少 deviceId")
        }
        return PairingVerificationResult(
            deviceId = deviceId,
            serverUrl = data.optString("serverURL", serverUrl),
            deviceName = data.optString("deviceName", deviceName),
            pairedAt = data.optString("pairedAt"),
        )
    }

    suspend fun removeDailyPlacement(serverUrl: String, placementId: String) {
        val request = Request.Builder()
            .url("$serverUrl/api/v1/daily-task-placements/$placementId")
            .delete()
            .build()
        client.executeJson(request)
    }

    suspend fun reorderDailyPlacements(
        serverUrl: String,
        date: String,
        items: List<DailyPlacementReorderRequest>,
    ) {
        val payload = JSONObject()
            .put("date", date)
            .put("items", JSONArray(items.map { item ->
                JSONObject().put("id", item.placementId).put("sort_order", item.sortOrder)
            }))
        val body = payload.toString().toRequestBody("application/json".toMediaType())
        val request = Request.Builder()
            .url("$serverUrl/api/v1/daily-task-placements/reorder")
            .patch(body)
            .build()
        client.executeJson(request)
    }

    private suspend fun getJson(url: String): JSONObject {
        val request = Request.Builder().url(url).get().build()
        return client.executeJson(request)
    }

    private suspend fun postJson(url: String, payload: JSONObject): JSONObject {
        val body = payload.toString().toRequestBody("application/json".toMediaType())
        val request = Request.Builder().url(url).post(body).build()
        return client.executeJson(request)
    }

    private suspend fun OkHttpClient.executeJson(request: Request): JSONObject =
        suspendCancellableCoroutine { cont ->
            val call = newCall(request)
            cont.invokeOnCancellation { call.cancel() }
            call.enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) {
                    if (!cont.isCancelled) {
                        cont.resumeWithException(
                            SeqraApiException(ConnectionFailureKind.NETWORK, e.message ?: "网络请求失败", e),
                        )
                    }
                }

                override fun onResponse(call: Call, response: Response) {
                    response.use {
                        val text = it.body?.string().orEmpty()
                        if (!it.isSuccessful) {
                            cont.resumeWithException(
                                SeqraApiException(ConnectionFailureKind.PROTOCOL, "HTTP ${it.code}: $text"),
                            )
                            return
                        }
                        val json = runCatching { JSONObject(text) }.getOrElse { error ->
                            cont.resumeWithException(
                                SeqraApiException(ConnectionFailureKind.PROTOCOL, "响应不是有效 JSON", error),
                            )
                            return
                        }
                        if (json.has("ok") && !json.optBoolean("ok")) {
                            cont.resumeWithException(
                                SeqraApiException(
                                    ConnectionFailureKind.PROTOCOL,
                                    json.optString("message", "Seqra server error"),
                                ),
                            )
                            return
                        }
                        cont.resume(json)
                    }
                }
            })
        }

    companion object {
        const val EXPECTED_SERVICE_NAME = "seqra-lan-server"
        const val EXPECTED_SYNC_GUARD_VERSION = "ios-desktop-field-guard-2026-06-30b"
    }
}

private fun JSONArray?.toPushItems(): List<PushItemResult> {
    if (this == null) return emptyList()
    return (0 until length()).mapNotNull { index ->
        optJSONObject(index)?.let { json ->
            PushItemResult(
                id = json.optString("id").ifBlank { null },
                status = json.optString("status").ifBlank { null },
                reason = json.optString("reason").ifBlank { null },
                clientVersion = json.optionalInt("clientVersion"),
                serverVersion = json.optionalInt("serverVersion"),
                task = json.optJSONObject("task")?.toSeqraTask(),
            )
        }
    }

}

private fun JSONArray?.toSeqraModules(): List<SeqraModule> {
    if (this == null) return emptyList()
    return (0 until length()).mapNotNull { index ->
        optJSONObject(index)?.let { json ->
            val name = json.optString("name").trim()
            if (name.isBlank()) {
                null
            } else {
                SeqraModule(
                    id = json.optString("id"),
                    name = name,
                    sortOrder = json.optDouble("sort_order", 0.0),
                )
            }
        }
    }
}

private fun JSONArray?.toDailyTaskPlacements(): List<DailyTaskPlacement> {
    if (this == null) return emptyList()
    return (0 until length()).mapNotNull { index ->
        optJSONObject(index)?.toDailyTaskPlacement()
    }
}

private fun JSONObject.toDailyTaskPlacement(): DailyTaskPlacement? {
    val id = optString("id").trim()
    val date = optString("date").take(10)
    val taskId = optString("task_id", optString("taskId")).trim()
    if (id.isBlank() || date.isBlank() || taskId.isBlank()) return null
    return DailyTaskPlacement(
        id = id,
        date = date,
        taskId = taskId,
        sortOrder = optInt("sort_order", optInt("sortOrder", 0)),
        createdAt = nullableString("created_at") ?: nullableString("createdAt"),
        updatedAt = nullableString("updated_at") ?: nullableString("updatedAt"),
        deletedAt = nullableString("deleted_at") ?: nullableString("deletedAt"),
    )
}

private fun JSONObject.optionalInt(name: String): Int? =
    if (has(name) && !isNull(name)) optInt(name) else null

private fun JSONObject.nullableString(name: String): String? =
    if (has(name) && !isNull(name)) optString(name).ifBlank { null } else null

private fun JSONObject.toSeqraTask(): SeqraTask {
    val status = TaskStatus.from(optString("status"))
    return SeqraTask(
        id = optString("id"),
        title = optString("title"),
        module = optString("module"),
        owner = optString("owner_name", optString("owner", "我")),
        priority = TaskPriority.from(optString("priority")),
        status = status,
        progress = if (status == TaskStatus.DONE) 100 else status.defaultProgress,
        noteColor = optString("note_color", "paper"),
        note = optString("description"),
        startDate = optString("start_date").ifBlank { null },
        dueDate = optString("due_date").ifBlank { null },
        createdAt = optString("created_at").ifBlank { SeqraDateFormats.timestamp.format(Instant.now()) },
        updatedAt = optString("updated_at").ifBlank { SeqraDateFormats.timestamp.format(Instant.now()) },
        deletedAt = if (isNull("deleted_at")) null else optString("deleted_at"),
        sortOrder = optDouble("sort_order", 0.0),
        version = optionalInt("version") ?: 1,
        syncStatus = TaskSyncStatus.from(optString("sync_status")),
        lastModifiedBy = optString("last_modified_by", "desktop"),
        lastSyncedAt = SeqraDateFormats.timestamp.format(Instant.now()),
    )
}

private fun SeqraTask.toPushJson(): JSONObject {
    if (deletedAt != null) {
        return JSONObject()
            .put("id", id)
            .put("deleted_at", deletedAt)
            .put("updated_at", updatedAt ?: SeqraDateFormats.timestamp.format(Instant.now()))
            .put("version", version)
            .put("last_modified_by", lastModifiedBy)
            .put("sync_status", syncStatus.raw)
    }

    return JSONObject()
        .put("id", id)
        .put("title", title)
        .put("description", note.orEmpty())
        .put("module", module)
        .put("status", status.raw)
        .put("priority", priority?.raw ?: TaskPriority.MEDIUM.raw)
        .put("note_color", noteColor)
        .put("owner_id", "local_user")
        .put("owner_name", owner)
        .put("start_date", startDate ?: SeqraDateFormats.day.format(java.time.LocalDate.now()))
        .put("due_date", dueDate ?: SeqraDateFormats.day.format(java.time.LocalDate.now()))
        .put("created_at", createdAt ?: SeqraDateFormats.timestamp.format(Instant.now()))
        .put("updated_at", updatedAt ?: SeqraDateFormats.timestamp.format(Instant.now()))
        .put("deleted_at", JSONObject.NULL)
        .put("version", version)
        .put("last_modified_by", lastModifiedBy)
        .put("sync_status", syncStatus.raw)
}
