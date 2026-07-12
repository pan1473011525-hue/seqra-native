package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.SeqraModule
import org.json.JSONArray
import org.json.JSONObject

object ModuleListCodec {
    fun encode(modules: List<SeqraModule>): String {
        val arr = JSONArray()
        modules.forEach { m ->
            arr.put(JSONObject().apply {
                put("id", m.id)
                put("name", m.name)
                put("sortOrder", m.sortOrder)
            })
        }
        return arr.toString()
    }

    fun decode(raw: String): List<SeqraModule> {
        val arr = JSONArray(raw)
        val result = mutableListOf<SeqraModule>()
        for (i in 0 until arr.length()) {
            val obj = arr.getJSONObject(i)
            val name = obj.optString("name", "")
            if (name.isNotBlank()) {
                result.add(
                    SeqraModule(
                        id = obj.optString("id", ""),
                        name = name,
                        sortOrder = obj.optDouble("sortOrder", 0.0),
                    )
                )
            }
        }
        return result
    }
}
