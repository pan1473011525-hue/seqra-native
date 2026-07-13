package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.PairedServerProfile
import org.json.JSONArray
import org.json.JSONObject

object PairedServerProfileCodec {
    fun encode(profiles: List<PairedServerProfile>): String = JSONArray(profiles.map { profile ->
        JSONObject()
            .put("id", profile.id)
            .put("serverUrl", profile.serverUrl)
            .put("displayName", profile.displayName)
            .put("instanceId", profile.instanceId)
            .put("lastConnectedAt", profile.lastConnectedAt)
            .put("lastUsedAt", profile.lastUsedAt)
            .put("createdAt", profile.createdAt)
    }).toString()

    fun decode(raw: String): List<PairedServerProfile> {
        if (raw.isBlank()) return emptyList()
        return runCatching {
            val array = JSONArray(raw)
            (0 until array.length()).mapNotNull { index ->
                array.optJSONObject(index)?.let { json ->
                    val id = json.optString("id").ifBlank { return@let null }
                    val url = json.optString("serverUrl").ifBlank { return@let null }
                    PairedServerProfile(
                        id = id,
                        serverUrl = url,
                        displayName = json.optString("displayName").ifBlank { null },
                        instanceId = json.optString("instanceId").ifBlank { null },
                        lastConnectedAt = json.optString("lastConnectedAt").ifBlank { null },
                        lastUsedAt = json.optString("lastUsedAt").ifBlank { null },
                        createdAt = json.optString("createdAt"),
                    )
                }
            }
        }.getOrDefault(emptyList())
    }
}
