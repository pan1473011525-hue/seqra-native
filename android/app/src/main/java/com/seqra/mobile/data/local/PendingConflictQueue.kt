package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.TaskConflictSnapshot

/**
 * Persistence boundary for task conflicts. This queue is intentionally
 * separate from task mutations and DailyPlacement mutations.
 */
class PendingConflictQueue(private val storage: PendingConflictSnapshotStorage) {
    constructor(settingsDataStore: SettingsDataStore) : this(
        SettingsDataStorePendingConflictSnapshotStorage(settingsDataStore),
    )

    suspend fun load(serverUrl: String): List<TaskConflictSnapshot> = storage.load(serverUrl)

    suspend fun upsert(serverUrl: String, snapshot: TaskConflictSnapshot) {
        val next = load(serverUrl)
            .filterNot { it.taskId == snapshot.taskId }
            .plus(snapshot)
        storage.save(serverUrl, next)
    }

    suspend fun remove(serverUrl: String, taskId: String) {
        val next = load(serverUrl).filterNot { it.taskId == taskId }
        storage.save(serverUrl, next)
    }

    suspend fun removeAll(serverUrl: String) {
        storage.save(serverUrl, emptyList())
    }

    suspend fun clear(serverUrl: String) {
        storage.clear(serverUrl)
    }
}

interface PendingConflictSnapshotStorage {
    suspend fun load(serverUrl: String): List<TaskConflictSnapshot>
    suspend fun save(serverUrl: String, snapshots: List<TaskConflictSnapshot>)
    suspend fun clear(serverUrl: String)
}

private class SettingsDataStorePendingConflictSnapshotStorage(
    private val settingsDataStore: SettingsDataStore,
) : PendingConflictSnapshotStorage {
    override suspend fun load(serverUrl: String): List<TaskConflictSnapshot> =
        settingsDataStore.loadConflictSnapshots(serverUrl)

    override suspend fun save(serverUrl: String, snapshots: List<TaskConflictSnapshot>) {
        settingsDataStore.saveConflictSnapshots(serverUrl, snapshots)
    }

    override suspend fun clear(serverUrl: String) {
        settingsDataStore.clearConflictSnapshots(serverUrl)
    }
}
