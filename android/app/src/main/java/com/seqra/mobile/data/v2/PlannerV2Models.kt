package com.seqra.mobile.data.v2

import com.seqra.mobile.data.model.TaskPriority
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import java.time.Instant
import java.util.UUID

/** macOS 2.0 is the sole product contract for all new Android features. */
data class SpaceV2(val id: String = UUID.randomUUID().toString(), val name: String, val description: String = "", val createdAt: String = Instant.now().toString(), val updatedAt: String = Instant.now().toString(), val deletedAt: String? = null)
data class SpaceModuleV2(val id: String = UUID.randomUUID().toString(), val spaceId: String, val name: String, val sortOrder: Double = 0.0, val createdAt: String = Instant.now().toString(), val updatedAt: String = Instant.now().toString(), val deletedAt: String? = null)
data class TaskV2(val id: String = UUID.randomUUID().toString(), val title: String, val note: String = "", val owner: String = "我", val startDate: String, val dueDate: String, val status: TaskStatus = TaskStatus.TODO, val priority: TaskPriority = TaskPriority.MEDIUM, val noteColor: String = "paper", val sortOrder: Double = 0.0, val spaceId: String? = null, val spaceModuleId: String? = null, val cycleId: String? = null, val parentTaskId: String? = null, val stepOrder: Double = 0.0, val createdAt: String = Instant.now().toString(), val updatedAt: String = Instant.now().toString(), val deletedAt: String? = null, val version: Int = 1, val syncStatus: TaskSyncStatus = TaskSyncStatus.PENDING_CREATE, val lastModifiedBy: String = "android")
data class PlannerV2Data(val tasks: List<TaskV2> = emptyList(), val spaces: List<SpaceV2> = emptyList(), val spaceModules: List<SpaceModuleV2> = emptyList())

object PlannerV2Validator {
    fun validate(data: PlannerV2Data) {
        val ids = hashSetOf<String>()
        val taskById = data.tasks.associateBy { it.id }
        val modules = data.spaceModules.filter { it.deletedAt == null }.associateBy { it.id }
        data.tasks.forEach { task ->
            require(ids.add(task.id)) { "Duplicate task id: ${task.id}" }
            require(task.startDate <= task.dueDate) { "Invalid date range: ${task.id}" }
            task.spaceModuleId?.let { moduleId ->
                val branch = requireNotNull(modules[moduleId]) { "Missing branch: ${task.id}" }
                require(task.spaceId == branch.spaceId) { "Branch outside space: ${task.id}" }
            }
            task.parentTaskId?.let { parentId ->
                val parent = requireNotNull(taskById[parentId]) { "Missing parent: ${task.id}" }
                require(parent.parentTaskId == null) { "Nested step: ${task.id}" }
            }
        }
    }
}
