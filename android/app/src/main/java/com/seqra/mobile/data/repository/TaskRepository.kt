package com.seqra.mobile.data.repository

import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.data.model.DailyPlacementMutationType
import com.seqra.mobile.data.model.DailyPlacementReorderItem
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.SeqraModule
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskConflictSnapshot
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.data.model.defaultProgress
import com.seqra.mobile.data.model.needsPush
import com.seqra.mobile.data.model.PendingDailyPlacementMutation
import com.seqra.mobile.data.remote.PushResult
import com.seqra.mobile.data.remote.DailyPlacementReorderRequest
import com.seqra.mobile.data.remote.SeqraApiClient
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Instant
import java.time.LocalDate
import java.util.UUID

class TaskRepository(
    private val apiClient: SeqraApiClient,
    private val settingsDataStore: SettingsDataStore,
) {
    private val _tasks = MutableStateFlow<List<SeqraTask>>(emptyList())
    val tasks: StateFlow<List<SeqraTask>> = _tasks.asStateFlow()
    private val _modules = MutableStateFlow<List<SeqraModule>>(emptyList())
    val modules: StateFlow<List<SeqraModule>> = _modules.asStateFlow()
    private val _dailyPlacements = MutableStateFlow<List<DailyTaskPlacement>>(emptyList())
    val dailyPlacements: StateFlow<List<DailyTaskPlacement>> = _dailyPlacements.asStateFlow()
    private val _serverDailyPlacements = MutableStateFlow<List<DailyTaskPlacement>>(emptyList())
    val serverDailyPlacements: StateFlow<List<DailyTaskPlacement>> = _serverDailyPlacements.asStateFlow()
    private val _pendingDailyPlacementMutations = MutableStateFlow<List<PendingDailyPlacementMutation>>(emptyList())
    val pendingDailyPlacementMutations: StateFlow<List<PendingDailyPlacementMutation>> = _pendingDailyPlacementMutations.asStateFlow()
    private var hasPulledRemoteTasks = false
    private val dailyPlacementSyncMutex = Mutex()

    data class DailyPlacementSyncResult(
        val succeeded: Int,
        val failed: Int,
        val remaining: Int,
        val error: Throwable? = null,
    )

    suspend fun restoreCachedTasks() {
        val serverUrl = currentServerUrl()
        val cachedTasks = settingsDataStore.cachedTasks(serverUrl).first()
        val cachedDailyPlacements = settingsDataStore.cachedDailyPlacements(serverUrl).first()
        val cachedModules = settingsDataStore.cachedModules(serverUrl).first()
        val pendingMutations = settingsDataStore.pendingDailyPlacementMutations(serverUrl).first()
        if (!cachedTasks.isNullOrEmpty()) {
            _tasks.value = cachedTasks
            hasPulledRemoteTasks = true
        } else {
            _tasks.value = emptyList()
        }
        _serverDailyPlacements.value = cachedDailyPlacements.orEmpty()
        _pendingDailyPlacementMutations.value = pendingMutations
        recomputeEffectivePlacements()
        _modules.value = cachedModules.orEmpty()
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
        _serverDailyPlacements.value = result.dailyPlacements
        _pendingDailyPlacementMutations.value = settingsDataStore.pendingDailyPlacementMutations(serverUrl).first()
        recomputeEffectivePlacements()
        saveSnapshot(remoteTasks, serverUrl)
        saveDailyPlacementSnapshot(result.dailyPlacements, serverUrl)
        saveModuleSnapshot(result.modules, serverUrl)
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

    suspend fun addTaskToDailyBoard(date: String, taskId: String): DailyTaskPlacement? {
        val normalizedDate = date.take(10)
        if (normalizedDate.isBlank() || taskId.isBlank()) return null
        val serverUrl = currentServerUrl()
        val existing = _dailyPlacements.value.firstOrNull {
            it.date == normalizedDate && it.taskId == taskId && it.deletedAt == null
        }
        if (existing != null) return existing

        val pendingWithoutRemove = _pendingDailyPlacementMutations.value.filterNot {
            it.type == DailyPlacementMutationType.REMOVE && it.taskId == taskId && it.date == normalizedDate
        }
        if (pendingWithoutRemove.size != _pendingDailyPlacementMutations.value.size) {
            persistPendingMutations(serverUrl, pendingWithoutRemove)
        }

        val now = SeqraDateFormats.timestamp.format(Instant.now())
        val sortOrder = _dailyPlacements.value
            .filter { it.date == normalizedDate && it.deletedAt == null }
            .maxOfOrNull { it.sortOrder }
            ?.plus(1)
            ?: 0
        val placement = DailyTaskPlacement(
            id = "local-${UUID.randomUUID()}",
            date = normalizedDate,
            taskId = taskId,
            sortOrder = sortOrder,
            createdAt = now,
            updatedAt = now,
            deletedAt = null,
        )
        val mutation = PendingDailyPlacementMutation(
            type = DailyPlacementMutationType.ADD,
            placementId = placement.id,
            taskId = taskId,
            date = normalizedDate,
            sortOrder = sortOrder,
            serverUrl = serverUrl,
        )
        appendDailyPlacementMutation(mutation)
        return placement
    }

    suspend fun removeTaskFromDailyBoard(placementId: String, date: String, taskId: String) {
        val serverUrl = currentServerUrl()
        val now = SeqraDateFormats.timestamp.format(Instant.now())
        val placement = _dailyPlacements.value.firstOrNull {
            it.id == placementId || (it.date == date && it.taskId == taskId && it.deletedAt == null)
        }
        if (placement == null) return
        val pending = _pendingDailyPlacementMutations.value.toMutableList()
        if (placement.id.startsWith("local-")) {
            pending.removeAll { mutation ->
                mutation.type == DailyPlacementMutationType.ADD &&
                    (mutation.placementId == placement.id || (mutation.taskId == taskId && mutation.date == date))
            }
            pending.replaceAll { mutation ->
                if (mutation.type != DailyPlacementMutationType.REORDER || mutation.date != date) mutation
                else mutation.copy(items = mutation.items.filterNot { it.taskId == taskId || it.placementId == placement.id })
            }
        } else {
            pending += PendingDailyPlacementMutation(
                type = DailyPlacementMutationType.REMOVE,
                placementId = placement.id,
                taskId = taskId,
                date = date,
                serverUrl = serverUrl,
                createdAt = now,
                updatedAt = now,
            )
        }
        replaceDailyPlacementMutations(pending)
    }

    suspend fun reorderDailyBoard(date: String, orderedPlacementIds: List<String>) {
        val serverUrl = currentServerUrl()
        val effective = _dailyPlacements.value.filter { it.date == date && it.deletedAt == null }
        val byId = effective.associateBy { it.id }
        val items = orderedPlacementIds.mapIndexedNotNull { index, id ->
            byId[id]?.let { placement ->
                DailyPlacementReorderItem(taskId = placement.taskId, placementId = placement.id, sortOrder = index)
            }
        }
        if (items.isEmpty()) return
        val mutation = PendingDailyPlacementMutation(
            type = DailyPlacementMutationType.REORDER,
            date = date,
            items = items,
            serverUrl = serverUrl,
        )
        val next = _pendingDailyPlacementMutations.value
            .filterNot { it.type == DailyPlacementMutationType.REORDER && it.date == date } + mutation
        replaceDailyPlacementMutations(next)
    }

    suspend fun syncPendingDailyPlacementMutations(
        serverUrl: String,
        manual: Boolean = false,
    ): DailyPlacementSyncResult = dailyPlacementSyncMutex.withLock {
        val normalizedUrl = serverUrl.trim().trimEnd('/')
        if (currentServerUrl() != normalizedUrl) return@withLock DailyPlacementSyncResult(0, 0, 0)
        var pending = _pendingDailyPlacementMutations.value
        val nowEpochMs = System.currentTimeMillis()
        val candidates = pending.filter { it.state == com.seqra.mobile.data.model.MutationState.PENDING || it.state == com.seqra.mobile.data.model.MutationState.FAILED }
            .filter { manual || (it.retryCount < 3 && (it.nextRetryAtEpochMs == null || it.nextRetryAtEpochMs <= nowEpochMs)) }
        var succeeded = 0
        var failure: Throwable? = null

        for (mutation in candidates.sortedBy { it.createdAt }) {
            if (currentServerUrl() != normalizedUrl) break
            val syncing = mutation.copy(state = com.seqra.mobile.data.model.MutationState.SYNCING, lastError = null)
            pending = pending.map { if (it.id == mutation.id) syncing else it }
            persistPendingMutations(normalizedUrl, pending)
            try {
                when (mutation.type) {
                    DailyPlacementMutationType.ADD -> {
                        val taskId = mutation.taskId ?: error("ADD mutation 缺少 taskId")
                        val serverPlacement = apiClient.addDailyPlacement(normalizedUrl, mutation.date, taskId)
                        _serverDailyPlacements.value = _serverDailyPlacements.value
                            .filterNot { it.date == serverPlacement.date && it.taskId == serverPlacement.taskId }
                            .plus(serverPlacement)
                        pending = pending
                            .filterNot { it.id == mutation.id }
                            .map { item ->
                                if (item.placementId == mutation.placementId) item.copy(placementId = serverPlacement.id)
                                else item
                            }
                    }
                    DailyPlacementMutationType.REMOVE -> {
                        val placementId = mutation.placementId?.takeUnless { it.startsWith("local-") }
                        if (placementId != null) {
                            apiClient.removeDailyPlacement(normalizedUrl, placementId)
                            val now = SeqraDateFormats.timestamp.format(Instant.now())
                            _serverDailyPlacements.value = _serverDailyPlacements.value.map { placement ->
                                if (placement.id == placementId) placement.copy(deletedAt = now, updatedAt = now) else placement
                            }
                        }
                        pending = pending.filterNot { it.id == mutation.id }
                    }
                    DailyPlacementMutationType.REORDER -> {
                        val mapped = mutation.items.map { item ->
                            val placement = _serverDailyPlacements.value.firstOrNull {
                                it.date == mutation.date && it.deletedAt == null &&
                                    (it.id == item.placementId || it.taskId == item.taskId)
                            } ?: error("排序项尚未获得 Server placement id: ${item.taskId}")
                            DailyPlacementReorderRequest(item.taskId, placement.id, item.sortOrder)
                        }
                        apiClient.reorderDailyPlacements(normalizedUrl, mutation.date, mapped)
                        _serverDailyPlacements.value = _serverDailyPlacements.value.map { placement ->
                            val item = mutation.items.firstOrNull { it.taskId == placement.taskId && placement.date == mutation.date }
                            if (item == null) placement else placement.copy(sortOrder = item.sortOrder)
                        }
                        pending = pending.filterNot { it.id == mutation.id }
                    }
                }
                succeeded += 1
                persistPendingMutations(normalizedUrl, pending)
            } catch (error: Throwable) {
                failure = error
                val nextRetryCount = mutation.retryCount + 1
                val retryDelayMs = when (nextRetryCount) {
                    1 -> 5_000L
                    2 -> 15_000L
                    else -> Long.MAX_VALUE
                }
                val failed = mutation.copy(
                    state = com.seqra.mobile.data.model.MutationState.FAILED,
                    retryCount = nextRetryCount,
                    nextRetryAtEpochMs = if (retryDelayMs == Long.MAX_VALUE) null else System.currentTimeMillis() + retryDelayMs,
                    lastError = error.message ?: error.toString(),
                    updatedAt = SeqraDateFormats.timestamp.format(Instant.now()),
                )
                pending = pending.map { if (it.id == mutation.id) failed else it }
                persistPendingMutations(normalizedUrl, pending)
                break
            }
        }
        recomputeEffectivePlacements()
        DailyPlacementSyncResult(succeeded, if (failure == null) 0 else 1, pending.size, failure)
    }

    private suspend fun appendDailyPlacementMutation(mutation: PendingDailyPlacementMutation) {
        replaceDailyPlacementMutations(_pendingDailyPlacementMutations.value + mutation)
    }

    private suspend fun replaceDailyPlacementMutations(mutations: List<PendingDailyPlacementMutation>) {
        val serverUrl = currentServerUrl()
        val normalized = mutations.filter { it.serverUrl == serverUrl }
        persistPendingMutations(serverUrl, normalized)
    }

    private suspend fun persistPendingMutations(serverUrl: String, mutations: List<PendingDailyPlacementMutation>) {
        if (currentServerUrl() != serverUrl) return
        _pendingDailyPlacementMutations.value = mutations
        settingsDataStore.saveDailyPlacementMutations(serverUrl, mutations)
        recomputeEffectivePlacements()
    }

    private fun recomputeEffectivePlacements() {
        _dailyPlacements.value = DailyPlacementReducer.reduce(
            _serverDailyPlacements.value,
            _pendingDailyPlacementMutations.value,
        )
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

    suspend fun prepareConflictKeepLocal(taskId: String): SeqraTask? {
        val task = _tasks.value.firstOrNull { it.id == taskId } ?: return null
        val prepared = ConflictResolutionMapper.prepareLocalTask(task)
        _tasks.value = _tasks.value.map { if (it.id == taskId) prepared else it }
        saveSnapshot(_tasks.value, currentServerUrl())
        return prepared
    }

    suspend fun applyConflictRemote(snapshot: TaskConflictSnapshot): SeqraTask? {
        val remoteTask = ConflictResolutionMapper.remoteSnapshotToTask(snapshot) ?: return null
        if (_tasks.value.none { it.id == remoteTask.id }) return null
        _tasks.value = _tasks.value.map { if (it.id == remoteTask.id) remoteTask else it }
        saveSnapshot(_tasks.value, currentServerUrl())
        return remoteTask
    }

    suspend fun markConflict(taskId: String): SeqraTask? {
        var conflicted: SeqraTask? = null
        _tasks.value = _tasks.value.map { task ->
            if (task.id == taskId) task.copy(syncStatus = TaskSyncStatus.CONFLICT).also { conflicted = it } else task
        }
        saveSnapshot(_tasks.value, currentServerUrl())
        return conflicted
    }

    private suspend fun saveSnapshot(tasks: List<SeqraTask>, serverUrl: String) {
        settingsDataStore.saveTaskSnapshot(tasks, serverUrl)
    }

    private suspend fun saveDailyPlacementSnapshot(placements: List<DailyTaskPlacement>, serverUrl: String) {
        settingsDataStore.saveDailyPlacementSnapshot(placements, serverUrl)
    }

    private suspend fun saveModuleSnapshot(modules: List<SeqraModule>, serverUrl: String) {
        settingsDataStore.saveModuleSnapshot(modules, serverUrl)
    }

    private suspend fun currentServerUrl(): String {
        return settingsDataStore.pairingInfo.first().serverUrl
    }
}
