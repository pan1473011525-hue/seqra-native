package com.seqra.mobile.data.repository

import com.seqra.mobile.data.model.MockTasks
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.data.model.needsPush
import com.seqra.mobile.data.remote.PushResult
import com.seqra.mobile.data.remote.SeqraApiClient
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.time.Instant
import java.time.LocalDate

class TaskRepository(
    private val apiClient: SeqraApiClient,
) {
    private val _tasks = MutableStateFlow(MockTasks.tasks)
    val tasks: StateFlow<List<SeqraTask>> = _tasks.asStateFlow()
    private var hasPulledRemoteTasks = false

    suspend fun pullTasks(serverUrl: String): List<SeqraTask> {
        val remoteTasks = apiClient.fetchTasks(serverUrl).map {
            it.copy(
                syncStatus = TaskSyncStatus.SYNCED,
                lastSyncedAt = SeqraDateFormats.timestamp.format(Instant.now()),
            )
        }
        hasPulledRemoteTasks = true
        _tasks.value = remoteTasks
        return remoteTasks
    }

    suspend fun pushTasks(serverUrl: String, deviceId: String): PushResult {
        val currentTasks = _tasks.value
        val pending = currentTasks.filter { it.needsPush() }.ifEmpty {
            if (hasPulledRemoteTasks) emptyList() else currentTasks
        }
        val result = apiClient.pushTasks(serverUrl, deviceId, pending)
        _tasks.value = applyPushResult(currentTasks, result)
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
                rejectedIds.contains(task.id) -> task.copy(syncStatus = TaskSyncStatus.CONFLICT)
                else -> task
            }
        }
    }

    fun createAndroidDraft(): SeqraTask {
        val now = SeqraDateFormats.timestamp.format(Instant.now())
        return SeqraTask(
            title = "Android 同步测试 ${LocalDate.now()}",
            module = "手机端",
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

    fun addAndroidDraft(): SeqraTask {
        val task = createAndroidDraft()
        _tasks.value = listOf(task) + _tasks.value
        return task
    }

    fun updateTaskLocally(updatedTask: SeqraTask): SeqraTask? {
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
        return savedTask
    }
}
