package com.seqra.mobile.data.repository

import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.PendingDailyPlacementMutation

object DailyPlacementReducer {
    fun reduce(
        serverPlacements: List<DailyTaskPlacement>,
        pendingMutations: List<PendingDailyPlacementMutation>,
    ): List<DailyTaskPlacement> {
        val result = linkedMapOf<String, DailyTaskPlacement>()
        serverPlacements
            .asSequence()
            .filter { it.deletedAt == null }
            .sortedWith(placementComparator())
            .forEach { placement ->
                val key = placement.date to placement.taskId
                if (result.values.none { it.date == key.first && it.taskId == key.second }) {
                    result[placement.id] = placement
                }
            }

        val active = pendingMutations.sortedBy { it.updatedAt }
        val removes = active.filter { it.type == com.seqra.mobile.data.model.DailyPlacementMutationType.REMOVE }
        val removedIds = removes.mapNotNull { it.placementId }.toSet()
        val removedTaskDates = removes.mapNotNull { mutation ->
            mutation.taskId?.let { it to mutation.date }
        }.toSet()
        result.entries.removeIf { (_, placement) ->
            placement.id in removedIds || (placement.taskId to placement.date) in removedTaskDates
        }

        active.filter { it.type == com.seqra.mobile.data.model.DailyPlacementMutationType.ADD }
            .forEach { mutation ->
                val taskId = mutation.taskId ?: return@forEach
                val key = taskId to mutation.date
                if (key !in result.values.map { it.taskId to it.date }.toSet() && key !in removedTaskDates) {
                    val placement = DailyTaskPlacement(
                        id = mutation.placementId ?: "local-${mutation.id}",
                        date = mutation.date,
                        taskId = taskId,
                        sortOrder = mutation.sortOrder ?: (result.values.filter { it.date == mutation.date }.maxOfOrNull { it.sortOrder } ?: -1) + 1,
                        createdAt = mutation.createdAt,
                        updatedAt = mutation.updatedAt,
                    )
                    result[placement.id] = placement
                }
            }

        active.filter { it.type == com.seqra.mobile.data.model.DailyPlacementMutationType.REORDER }
            .groupBy { it.date }
            .values
            .forEach { mutations ->
                val latest = mutations.maxByOrNull { it.updatedAt } ?: return@forEach
                latest.items.forEach { item ->
                    result.values.firstOrNull { placement ->
                        placement.date == latest.date && (placement.taskId == item.taskId || placement.id == item.placementId)
                    }?.let { placement ->
                        result[placement.id] = placement.copy(sortOrder = item.sortOrder, updatedAt = latest.updatedAt)
                    }
                }
            }

        return result.values.sortedWith(placementComparator())
    }

    private fun placementComparator(): Comparator<DailyTaskPlacement> =
        compareBy<DailyTaskPlacement> { it.date }
            .thenBy { it.sortOrder }
            .thenBy { it.createdAt.orEmpty() }
            .thenBy { it.id }
            .thenBy { it.taskId }
}
