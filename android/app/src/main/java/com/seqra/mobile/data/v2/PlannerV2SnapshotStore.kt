package com.seqra.mobile.data.v2

import android.content.Context
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import kotlinx.coroutines.flow.first
import org.json.JSONArray
import org.json.JSONObject

private val Context.plannerV2DataStore by preferencesDataStore("seqra_planner_v2")

/** Atomic local persistence for the 2.0 product model. No legacy module cache is read. */
class PlannerV2SnapshotStore(private val context: Context) {
    private val snapshotKey = stringPreferencesKey("planner_v2_snapshot")
    suspend fun load(): PlannerV2Data = context.plannerV2DataStore.data.first()[snapshotKey]?.let(::decode) ?: PlannerV2Data()
    suspend fun save(data: PlannerV2Data) { PlannerV2Validator.validate(data); context.plannerV2DataStore.edit { it[snapshotKey] = encode(data) } }
    private fun encode(data: PlannerV2Data) = JSONObject().put("tasks", JSONArray(data.tasks.map { it.json() })).put("spaces", JSONArray(data.spaces.map { it.json() })).put("spaceModules", JSONArray(data.spaceModules.map { it.json() })).toString()
    private fun decode(raw: String): PlannerV2Data = runCatching { JSONObject(raw).let { root -> PlannerV2Data(root.optJSONArray("tasks").objectsTyped { it.task() }, root.optJSONArray("spaces").objectsTyped { it.space() }, root.optJSONArray("spaceModules").objectsTyped { it.module() }) } }.getOrDefault(PlannerV2Data())
    @Suppress("UNCHECKED_CAST") private fun <T> JSONArray?.objectsTyped(map: (JSONObject) -> T): List<T> = (0 until (this?.length() ?: 0)).mapNotNull { this?.optJSONObject(it)?.let(map) }
    private fun JSONObject.task() = TaskV2(id=getString("id"),title=getString("title"),note=optString("note"),owner=optString("owner","我"),startDate=getString("startDate"),dueDate=getString("dueDate"),status=TaskStatus.from(optString("status")),priority=TaskPriority.from(optString("priority")),noteColor=optString("noteColor","paper"),sortOrder=optDouble("sortOrder"),spaceId=optString("spaceId").ifBlank{null},spaceModuleId=optString("spaceModuleId").ifBlank{null},cycleId=optString("cycleId").ifBlank{null},parentTaskId=optString("parentTaskId").ifBlank{null},stepOrder=optDouble("stepOrder"),createdAt=getString("createdAt"),updatedAt=getString("updatedAt"),deletedAt=optString("deletedAt").ifBlank{null},version=optInt("version",1),syncStatus=TaskSyncStatus.from(optString("syncStatus")),lastModifiedBy=optString("lastModifiedBy","android"))
    private fun JSONObject.space() = SpaceV2(getString("id"),getString("name"),optString("description"),getString("createdAt"),getString("updatedAt"),optString("deletedAt").ifBlank{null})
    private fun JSONObject.module() = SpaceModuleV2(getString("id"),getString("spaceId"),getString("name"),optDouble("sortOrder"),getString("createdAt"),getString("updatedAt"),optString("deletedAt").ifBlank{null})
    private fun TaskV2.json()=JSONObject().put("id",id).put("title",title).put("note",note).put("owner",owner).put("startDate",startDate).put("dueDate",dueDate).put("status",status.raw).put("priority",priority.raw).put("noteColor",noteColor).put("sortOrder",sortOrder).put("spaceId",spaceId).put("spaceModuleId",spaceModuleId).put("cycleId",cycleId).put("parentTaskId",parentTaskId).put("stepOrder",stepOrder).put("createdAt",createdAt).put("updatedAt",updatedAt).put("deletedAt",deletedAt).put("version",version).put("syncStatus",syncStatus.raw).put("lastModifiedBy",lastModifiedBy)
    private fun SpaceV2.json()=JSONObject().put("id",id).put("name",name).put("description",description).put("createdAt",createdAt).put("updatedAt",updatedAt).put("deletedAt",deletedAt)
    private fun SpaceModuleV2.json()=JSONObject().put("id",id).put("spaceId",spaceId).put("name",name).put("sortOrder",sortOrder).put("createdAt",createdAt).put("updatedAt",updatedAt).put("deletedAt",deletedAt)
}
