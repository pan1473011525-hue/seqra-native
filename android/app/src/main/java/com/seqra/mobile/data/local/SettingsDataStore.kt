package com.seqra.mobile.data.local

import android.content.Context
import android.util.Log
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.PendingDailyPlacementMutation
import com.seqra.mobile.data.model.PairedServerProfile
import com.seqra.mobile.data.model.SeqraModule
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.ui.theme.ThemeMode
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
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

data class NotificationPreferences(
    val syncEnabled: Boolean = true,
    val deadlineEnabled: Boolean = true,
)

class SettingsDataStore(private val context: Context) {
    private val serverUrlKey = stringPreferencesKey("server_url")
    private val deviceIdKey = stringPreferencesKey("device_id")
    private val pairedProfilesKey = stringPreferencesKey("paired_server_profiles")
    private val activeProfileIdKey = stringPreferencesKey("active_profile_id")
    private val themeModeKey = stringPreferencesKey("theme_mode")
    private val notificationSyncEnabledKey = booleanPreferencesKey("notification_sync_enabled")
    private val notificationDeadlineEnabledKey = booleanPreferencesKey("notification_deadline_enabled")
    private val scheduledDeadlineTaskIdsKey = stringPreferencesKey("notification_deadline_scheduled_task_ids")

    val pairingInfo: Flow<PairingInfo> = context.seqraDataStore.data.map { prefs ->
        PairingInfo(
            serverUrl = prefs[serverUrlKey].orEmpty(),
            deviceId = prefs[deviceIdKey].orEmpty(),
        )
    }

    val pairedServerProfiles: Flow<List<PairedServerProfile>> = context.seqraDataStore.data.map { prefs ->
        PairedServerProfileCodec.decode(prefs[pairedProfilesKey].orEmpty())
    }

    val activeProfileId: Flow<String?> = context.seqraDataStore.data.map { prefs -> prefs[activeProfileIdKey] }

    val themeMode: Flow<ThemeMode> = context.seqraDataStore.data.map { prefs ->
        ThemeMode.fromStorage(prefs[themeModeKey])
    }

    val notificationPreferences: Flow<NotificationPreferences> = context.seqraDataStore.data.map { prefs ->
        NotificationPreferences(
            syncEnabled = prefs[notificationSyncEnabledKey] ?: true,
            deadlineEnabled = prefs[notificationDeadlineEnabledKey] ?: true,
        )
    }

    suspend fun saveNotificationPreferences(preferences: NotificationPreferences) {
        context.seqraDataStore.edit { prefs ->
            prefs[notificationSyncEnabledKey] = preferences.syncEnabled
            prefs[notificationDeadlineEnabledKey] = preferences.deadlineEnabled
        }
    }

    suspend fun scheduledDeadlineTaskIds(): Set<String> = context.seqraDataStore.data.first()[scheduledDeadlineTaskIdsKey]
        .orEmpty()
        .split(',')
        .filter { it.isNotBlank() }
        .toSet()

    suspend fun saveScheduledDeadlineTaskIds(taskIds: Set<String>) {
        context.seqraDataStore.edit { prefs ->
            prefs[scheduledDeadlineTaskIdsKey] = taskIds.sorted().joinToString(",")
        }
    }

    val scheduledDeadlineTaskCount: Flow<Int> = context.seqraDataStore.data.map { prefs ->
        prefs[scheduledDeadlineTaskIdsKey].orEmpty().split(',').count { it.isNotBlank() }
    }

    suspend fun saveThemeMode(themeMode: ThemeMode) {
        context.seqraDataStore.edit { prefs ->
            prefs[themeModeKey] = themeMode.storageValue
        }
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

    suspend fun savePairedServerProfile(profile: PairedServerProfile, deviceId: String?) {
        val normalized = normalizeServerUrl(profile.serverUrl)
        context.seqraDataStore.edit { prefs ->
            val existing = PairedServerProfileCodec.decode(prefs[pairedProfilesKey].orEmpty())
            val next = existing
                .filterNot { it.id == profile.id || it.serverUrl == normalized || (profile.instanceId != null && it.instanceId == profile.instanceId) }
                .plus(profile.copy(serverUrl = normalized))
            prefs[pairedProfilesKey] = PairedServerProfileCodec.encode(next)
            prefs[activeProfileIdKey] = profile.id
            prefs[serverUrlKey] = normalized
            if (!deviceId.isNullOrBlank()) prefs[deviceIdKey] = deviceId
            else if (prefs[deviceIdKey].isNullOrBlank()) prefs[deviceIdKey] = "android-${UUID.randomUUID()}"
        }
    }

    suspend fun activatePairedServerProfile(profile: PairedServerProfile, deviceId: String? = null) {
        savePairedServerProfile(profile, deviceId)
    }

    suspend fun clearActivePairing() {
        context.seqraDataStore.edit { prefs ->
            prefs.remove(serverUrlKey)
            prefs.remove(deviceIdKey)
            prefs.remove(activeProfileIdKey)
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

    suspend fun loadConflictSnapshots(serverUrl: String): List<TaskConflictSnapshot> {
        val raw = context.seqraDataStore.data
            .first()[stringPreferencesKey(conflictSnapshotKey(serverUrl))]
            .orEmpty()
        return TaskConflictSnapshotCodec.decodeAll(raw)
    }

    suspend fun saveConflictSnapshots(serverUrl: String, snapshots: List<TaskConflictSnapshot>) {
        context.seqraDataStore.edit { prefs ->
            prefs[stringPreferencesKey(conflictSnapshotKey(serverUrl))] =
                TaskConflictSnapshotCodec.encodeAll(snapshots)
        }
    }

    suspend fun clearConflictSnapshots(serverUrl: String) {
        context.seqraDataStore.edit { prefs ->
            prefs.remove(stringPreferencesKey(conflictSnapshotKey(serverUrl)))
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

    private fun conflictSnapshotKey(serverUrl: String): String {
        val normalized = normalizeServerUrl(serverUrl).ifBlank { "unpaired" }
        return "conflict_snapshots_$normalized"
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
