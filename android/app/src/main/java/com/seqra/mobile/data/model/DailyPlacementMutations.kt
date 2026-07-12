package com.seqra.mobile.data.model

import java.time.Instant
import java.util.UUID

enum class DailyPlacementMutationType(val raw: String) {
    ADD("add"),
    REMOVE("remove"),
    REORDER("reorder"),
    ;

    companion object {
        fun from(raw: String?): DailyPlacementMutationType? = entries.firstOrNull { it.raw == raw }
    }
}

enum class MutationState(val raw: String) {
    PENDING("pending"),
    SYNCING("syncing"),
    FAILED("failed"),
    ;

    companion object {
        fun from(raw: String?): MutationState = entries.firstOrNull { it.raw == raw } ?: PENDING
    }
}

data class DailyPlacementReorderItem(
    val taskId: String,
    val placementId: String? = null,
    val sortOrder: Int,
)

data class PendingDailyPlacementMutation(
    val id: String = UUID.randomUUID().toString(),
    val type: DailyPlacementMutationType,
    val placementId: String? = null,
    val taskId: String? = null,
    val date: String,
    val sortOrder: Int? = null,
    val items: List<DailyPlacementReorderItem> = emptyList(),
    val createdAt: String = SeqraDateFormats.timestamp.format(Instant.now()),
    val updatedAt: String = createdAt,
    val serverUrl: String,
    val retryCount: Int = 0,
    val nextRetryAtEpochMs: Long? = null,
    val lastError: String? = null,
    val state: MutationState = MutationState.PENDING,
)
