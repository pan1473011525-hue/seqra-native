package com.seqra.mobile.data.local

import android.content.Context
import android.util.Log
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.seqra.mobile.data.model.SeqraTask
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import java.util.UUID

private val Context.seqraDataStore by preferencesDataStore(name = "seqra_pairing")

data class PairingInfo(
    val serverUrl: String = "",
    val deviceId: String = "",
) {
    val hostPort: String
        get() = serverUrl.removePrefix("http://").removePrefix("https://")
    val ip: String
        get() = hostPort.substringBefore(":")
    val port: String
        get() = hostPort.substringAfter(":", "")
}

class SettingsDataStore(private val context: Context) {
    private val serverUrlKey = stringPreferencesKey("server_url")
    private val deviceIdKey = stringPreferencesKey("device_id")
    private val taskSnapshotKey = stringPreferencesKey("task_snapshot_json")

    val pairingInfo: Flow<PairingInfo> = context.seqraDataStore.data.map { prefs ->
        PairingInfo(
            serverUrl = prefs[serverUrlKey].orEmpty(),
            deviceId = prefs[deviceIdKey].orEmpty(),
        )
    }

    val cachedTasks: Flow<List<SeqraTask>?> = context.seqraDataStore.data.map { prefs ->
        val raw = prefs[taskSnapshotKey].orEmpty()
        if (raw.isBlank()) {
            null
        } else {
            runCatching { TaskSnapshotCodec.decode(raw) }
                .onFailure { Log.e("SeqraCache", "Failed to decode cached task snapshot", it) }
                .getOrNull()
        }
    }

    suspend fun saveServerUrl(rawValue: String) {
        val normalized = normalizeServerUrl(rawValue)
        context.seqraDataStore.edit { prefs ->
            prefs[serverUrlKey] = normalized
            if (prefs[deviceIdKey].isNullOrBlank()) {
                prefs[deviceIdKey] = "android-${UUID.randomUUID()}"
            }
        }
    }

    suspend fun saveTaskSnapshot(tasks: List<SeqraTask>) {
        context.seqraDataStore.edit { prefs ->
            prefs[taskSnapshotKey] = TaskSnapshotCodec.encode(tasks)
        }
    }

    private fun normalizeServerUrl(rawValue: String): String {
        val trimmed = rawValue.trim().trimEnd('/')
        if (trimmed.isBlank()) return ""
        return if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            trimmed
        } else {
            "http://$trimmed"
        }
    }
}
