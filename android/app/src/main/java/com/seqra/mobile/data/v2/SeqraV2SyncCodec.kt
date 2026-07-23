package com.seqra.mobile.data.v2

import org.json.JSONArray
import org.json.JSONObject

/** Wire-only codec for protocol v3. It purposefully has no flat module field. */
object SeqraV2SyncCodec {
    const val protocolVersion = 3
    fun pushPayload(data: PlannerV2Data, deviceId: String) = JSONObject()
        .put("syncProtocolVersion", protocolVersion).put("modelRevision", 3)
        .put("platform", "android").put("deviceId", deviceId).put("userId", "local_user")
        .put("tasks", JSONArray(data.tasks.filter { it.syncStatus.raw != "synced" }.map { it.serverJson() }))
        .put("spaces", JSONArray(data.spaces.map { it.serverJson() }))
        .put("spaceModules", JSONArray(data.spaceModules.map { it.serverJson() }))
    private fun TaskV2.serverJson()=JSONObject().put("id",id).put("title",title).put("description",note).put("status",status.raw).put("priority",priority.raw).put("note_color",noteColor).put("owner_name",owner).put("project_id",spaceId).put("space_module_id",spaceModuleId).put("cycle_id",cycleId).put("parent_task_id",parentTaskId).put("step_order",stepOrder).put("start_date",startDate).put("due_date",dueDate).put("created_at",createdAt).put("updated_at",updatedAt).put("deleted_at",deletedAt).put("version",version).put("sync_status",syncStatus.raw).put("last_modified_by",lastModifiedBy).put("sort_order",sortOrder)
    private fun SpaceV2.serverJson()=JSONObject().put("id",id).put("name",name).put("description",description).put("created_at",createdAt).put("updated_at",updatedAt).put("deleted_at",deletedAt)
    private fun SpaceModuleV2.serverJson()=JSONObject().put("id",id).put("project_id",spaceId).put("name",name).put("sort_order",sortOrder).put("created_at",createdAt).put("updated_at",updatedAt).put("deleted_at",deletedAt)
}
