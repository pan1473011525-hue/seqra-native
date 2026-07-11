package com.seqra.mobile.data.repository

import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.SeqraModule
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.data.model.defaultProgress
import com.seqra.mobile.data.model.needsPush
import com.seqra.mobile.data.remote.PushResult
import com.seqra.mobile.data.remote.SeqraApiClient
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import java.time.Instant
import java.time.LocalDate

class TaskRepository(
    private val apiClient: SeqraApiClient,
    private val settingsDataStore: SettingsDataStore,
) {
    private val _tasks = MutableStateFlow<List<SeqraTask>>(emptyList())
    val tasks: StateFlow<List<SeqraTask>> = _tasks.asStateFlow()
    private val _modules = MutableStateFlow<List<SeqraModule>>(emptyList())
    val modules: StateFlow<List<SeqraModule>> = _modules.asStateFlow()
    private var hasPulledRemoteTasks = false

    suspend fun restoreCachedTasks() {
        val serverUrl = currentServerUrl()
        val cachedTasks = settingsDataStore.cachedTasks(serverUrl).first()
        if (!cachedTasks.isNullOrEmpty()) {
            _tasks.value = cachedTasks
            hasPulledRemoteTasks = true
        } else {
            _tasks.value = emptyList()
        }
    }

    suspend fun pullTasks(serverUrl: String): List<SeqraTask> {
        val result = apiClient.fetchTasks(serverUrl)
        val remoteTasks = result.tasks.map {
            it.copy(
                syncStatus = TaskSyncStatus.SYNCED,
                lastSyncedAt = SeqraDateFormats.timestamp.format(Instant.now()),
            )
        }
        hasPulledRemoteTasks = true
        _tasks.value = remoteTasks
        _modules.value = result.modules
        saveSnapshot(remoteTasks, serverUrl)
        return remoteTasks
    }

    suspend fun pushTasks(serverUrl: String, deviceId: String): PushResult {
        val currentTasks = _tasks.value
        val pending = currentTasks.filter { it.needsPush() }.ifEmpty {
            if (hasPulledRemoteTasks) emptyList() else currentTasks
        }
        val result = apiClient.pushTasks(serverUrl, deviceId, pending)
        _tasks.value = applyPushResult(currentTasks, result)
        saveSnapshot(_tasks.value, serverUrl)
        return result
    }

    fun applyPushResult(tasks: List<SeqraTask>, result: PushResult): List<SeqraTask> {
        val acceptedById = result.accepted.mapNotNull { item -> item.task?.let { it.id to it } }.toMap()
        val rejectedIds = result.rejected.mapNotNull { it.id }.toSet()
        val now = SeqraDateFormats.timestamp.format(Instant.now())

        return tasks.map { task ->
            when {
                acceptedById.containsKey(task.id) -> acceptedById.getValue(task.id)
                    .copy(syncStatus = TaskSyncStatus.SYNCED, lastSyncedAt = now)
                result.accepted.any { it.id == task.id } -> task.copy(
                    syncStatus = TaskSyncStatus.SYNCED,
                    lastSyncedAt = now,
                )
                rejectedIds.contains(task.id) -> task.copy(syncStatus = TaskSyncStatus.CONFLICT)
                else -> task
            }
        }
    }

    fun createAndroidDraft(moduleName: String): SeqraTask {
        val now = SeqraDateFormats.timestamp.format(Instant.now())
        return SeqraTask(
            title = "Android 同步测试 ${LocalDate.now()}",
            module = moduleName,
            owner = "我",
            startDate = SeqraDateFormats.day.format(LocalDate.now()),
            dueDate = SeqraDateFormats.day.format(LocalDate.now().plusDays(1)),
            status = TaskStatus.TODO,
            priority = TaskPriority.MEDIUM,
            progress = 0,
            note = "由 Seqra Android 产品壳子创建，等待推送到电脑。",
            createdAt = now,
            updatedAt = now,
            syncStatus = TaskSyncStatus.PENDING_CREATE,
            lastModifiedBy = "android",
        )
    }

    suspend fun addAndroidDraft(): SeqraTask? {
        val moduleName = _modules.value.firstOrNull()?.name ?: return null
        val task = createAndroidDraft(moduleName)
        _tasks.value = listOf(task) + _tasks.value
        saveSnapshot(_tasks.value, currentServerUrl())
        return task
    }

    suspend fun createTask(task: SeqraTask): SeqraTask {
        val now = SeqraDateFormats.timestamp.format(Instant.now())
        val newTask = task.copy(
            id = task.id.ifBlank { java.util.UUID.randomUUID().toString() },
            createdAt = task.createdAt ?: now,
            updatedAt = now,
            version = 1,
            syncStatus = TaskSyncStatus.PENDING_CREATE,
            lastModifiedBy = "android",
            progress = task.status.defaultProgress,
        )
        _tasks.value = listOf(newTask) + _tasks.value
        saveSnapshot(_tasks.value, currentServerUrl())
        return newTask
    }

    suspend fun updateTask(updatedTask: SeqraTask): SeqraTask? {
        val now = SeqraDateFormats.timestamp.format(Instant.now())
        var savedTask: SeqraTask? = null
        _tasks.value = _tasks.value.map { task ->
            if (task.id == updatedTask.id) {
                val nextSyncStatus = when (task.syncStatus) {
                    TaskSyncStatus.PENDING_CREATE -> TaskSyncStatus.PENDING_CREATE
                    TaskSyncStatus.PENDING_DELETE -> TaskSyncStatus.PENDING_DELETE
                    TaskSyncStatus.CONFLICT -> TaskSyncStatus.CONFLICT
                    else -> TaskSyncStatus.PENDING_UPDATE
                }
                updatedTask.copy(
                    updatedAt = now,
                    syncStatus = nextSyncStatus,
                    lastModifiedBy = "android",
                    version = task.version + 1,
                    progress = updatedTask.status.defaultProgress,
                ).also { savedTask = it }
            } else {
                task
            }
        }
        saveSnapshot(_tasks.value, currentServerUrl())
        return savedTask
    }

    suspend fun softDeleteTask(taskId: String): SeqraTask? {
        val now = SeqraDateFormats.timestamp.format(Instant.now())
        var deleted: SeqraTask? = null
        _tasks.value = _tasks.value.map { task ->
            if (task.id == taskId && task.deletedAt == null) {
                task.copy(
                    deletedAt = now,
                    updatedAt = now,
                    syncStatus = TaskSyncStatus.PENDING_DELETE,
                    lastModifiedBy = "android",
                ).also { deleted = it }
            } else {
                task
            }
        }
        saveSnapshot(_tasks.value, currentServerUrl())
        return deleted
    }

    suspend fun restoreTask(taskId: String): SeqraTask? {
        val now = SeqraDateFormats.timestamp.format(Instant.now())
        var restored: SeqraTask? = null
        _tasks.value = _tasks.value.map { task ->
            if (task.id == taskId && task.deletedAt != null) {
                task.copy(
                    deletedAt = null,
                    updatedAt = now,
                    syncStatus = TaskSyncStatus.PENDING_UPDATE,
                    lastModifiedBy = "android",
                ).also { restored = it }
            } else {
                task
            }
        }
        saveSnapshot(_tasks.value, currentServerUrl())
        return restored
    }

    suspend fun permanentlyDeleteTask(taskId: String) {
        _tasks.value = _tasks.value.filter { it.id != taskId }
        saveSnapshot(_tasks.value, currentServerUrl())
    }

    suspend fun updateTaskLocally(updatedTask: SeqraTask): SeqraTask? {
        var savedTask: SeqraTask? = null
        _tasks.value = _tasks.value.map { task ->
            if (task.id == updatedTask.id) {
                val nextSyncStatus = when (task.syncStatus) {
                    TaskSyncStatus.PENDING_CREATE -> TaskSyncStatus.PENDING_CREATE
                    TaskSyncStatus.PENDING_DELETE -> TaskSyncStatus.PENDING_DELETE
                    TaskSyncStatus.CONFLICT -> TaskSyncStatus.CONFLICT
                    TaskSyncStatus.PENDING_UPDATE,
                    TaskSyncStatus.SYNCED -> TaskSyncStatus.PENDING_UPDATE
                }
                updatedTask.copy(
                    updatedAt = SeqraDateFormats.timestamp.format(Instant.now()),
                    syncStatus = nextSyncStatus,
                    lastModifiedBy = "android",
                ).also { savedTask = it }
            } else {
                task
            }
        }
        saveSnapshot(_tasks.value, currentServerUrl())
        return savedTask
    }

    private suspend fun saveSnapshot(tasks: List<SeqraTask>, serverUrl: String) {
        settingsDataStore.saveTaskSnapshot(tasks, serverUrl)
    }

    private suspend fun currentServerUrl(): String {
        return settingsDataStore.pairingInfo.first().serverUrl
    }
}
