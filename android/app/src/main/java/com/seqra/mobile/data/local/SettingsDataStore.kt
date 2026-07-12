package com.seqra.mobile.data.local

import android.content.Context
import android.util.Log
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.PendingDailyPlacementMutation
import com.seqra.mobile.data.model.SeqraModule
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

    val pairingInfo: Flow<PairingInfo> = context.seqraDataStore.data.map { prefs ->
        PairingInfo(
            serverUrl = prefs[serverUrlKey].orEmpty(),
            deviceId = prefs[deviceIdKey].orEmpty(),
        )
    }

    fun cachedTasks(serverUrl: String): Flow<List<SeqraTask>?> =
        context.seqraDataStore.data.map { prefs ->
            val key = cacheKey(serverUrl)
            val raw = prefs[stringPreferencesKey(key)].orEmpty()
            if (raw.isBlank()) {
                null
            } else {
                runCatching { TaskSnapshotCodec.decode(raw) }
                    .onFailure { Log.e("SeqraCache", "Failed to decode cached task snapshot for $key", it) }
                    .getOrNull()
            }
        }

    fun cachedDailyPlacements(serverUrl: String): Flow<List<DailyTaskPlacement>?> =
        context.seqraDataStore.data.map { prefs ->
            val key = placementCacheKey(serverUrl)
            val raw = prefs[stringPreferencesKey(key)].orEmpty()
            if (raw.isBlank()) {
                null
            } else {
                runCatching { DailyPlacementSnapshotCodec.decode(raw) }
                    .onFailure { Log.e("SeqraCache", "Failed to decode cached daily placement snapshot for $key", it) }
                    .getOrNull()
            }
        }

    fun cachedModules(serverUrl: String): Flow<List<SeqraModule>?> =
        context.seqraDataStore.data.map { prefs ->
            val key = moduleCacheKey(serverUrl)
            val raw = prefs[stringPreferencesKey(key)].orEmpty()
            if (raw.isBlank()) {
                null
            } else {
                runCatching { ModuleListCodec.decode(raw) }
                    .onFailure { Log.e("SeqraCache", "Failed to decode cached modules for $key", it) }
                    .getOrNull()
            }
        }

    fun pendingDailyPlacementMutations(serverUrl: String): Flow<List<PendingDailyPlacementMutation>> =
        context.seqraDataStore.data.map { prefs ->
            val raw = prefs[stringPreferencesKey(mutationCacheKey(serverUrl))].orEmpty()
            DailyPlacementMutationCodec.decode(raw).filter { it.serverUrl == normalizeServerUrl(serverUrl) }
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

    suspend fun saveTaskSnapshot(tasks: List<SeqraTask>, serverUrl: String) {
        val key = cacheKey(serverUrl)
        context.seqraDataStore.edit { prefs ->
            prefs[stringPreferencesKey(key)] = TaskSnapshotCodec.encode(tasks)
        }
    }

    suspend fun saveDailyPlacementSnapshot(placements: List<DailyTaskPlacement>, serverUrl: String) {
        val key = placementCacheKey(serverUrl)
        context.seqraDataStore.edit { prefs ->
            prefs[stringPreferencesKey(key)] = DailyPlacementSnapshotCodec.encode(placements)
        }
    }

    suspend fun saveDailyPlacementMutations(serverUrl: String, mutations: List<PendingDailyPlacementMutation>) {
        val key = mutationCacheKey(serverUrl)
        context.seqraDataStore.edit { prefs ->
            prefs[stringPreferencesKey(key)] = DailyPlacementMutationCodec.encode(mutations)
        }
    }

    suspend fun clearDailyPlacementMutations(serverUrl: String) {
        context.seqraDataStore.edit { prefs ->
            prefs.remove(stringPreferencesKey(mutationCacheKey(serverUrl)))
        }
    }

    suspend fun saveModuleSnapshot(modules: List<SeqraModule>, serverUrl: String) {
        val key = moduleCacheKey(serverUrl)
        context.seqraDataStore.edit { prefs ->
            prefs[stringPreferencesKey(key)] = ModuleListCodec.encode(modules)
        }
    }

    private fun cacheKey(serverUrl: String): String {
        val normalized = serverUrl.trim().trimEnd('/').lowercase().ifBlank { "unpaired" }
        return "cache_tasks_${normalized.hashCode().toString(36)}"
    }

    private fun placementCacheKey(serverUrl: String): String {
        val normalized = serverUrl.trim().trimEnd('/').lowercase().ifBlank { "unpaired" }
        return "cache_daily_placements_${normalized.hashCode().toString(36)}"
    }

    private fun moduleCacheKey(serverUrl: String): String {
        val normalized = serverUrl.trim().trimEnd('/').lowercase().ifBlank { "unpaired" }
        return "cache_modules_${normalized.hashCode().toString(36)}"
    }

    private fun mutationCacheKey(serverUrl: String): String {
        val normalized = serverUrl.trim().trimEnd('/').lowercase().ifBlank { "unpaired" }
        return "cache_daily_mutations_${normalized.hashCode().toString(36)}"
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
