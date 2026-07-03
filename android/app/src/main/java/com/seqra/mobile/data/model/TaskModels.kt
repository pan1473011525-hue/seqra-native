package com.seqra.mobile.data.model

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.UUID

enum class TaskPriority(val raw: String, val label: String) {
    LOW("低", "低"),
    MEDIUM("中", "中"),
    HIGH("高", "高");

    companion object {
        fun from(raw: String?) = entries.firstOrNull { it.raw == raw || it.name == raw } ?: MEDIUM
    }
}

enum class TaskStatus(val raw: String, val label: String) {
    TODO("待开始", "待开始"),
    PLANNING("规划中", "规划中"),
    IN_PROGRESS("推进中", "推进中"),
    DONE("已完成", "已完成");

    companion object {
        fun from(raw: String?) = entries.firstOrNull { it.raw == raw || it.label == raw || it.name == raw }
            ?: if (raw == "进行中") IN_PROGRESS else TODO
    }
}

enum class TaskSyncStatus(val raw: String) {
    SYNCED("synced"),
    PENDING_CREATE("pending_create"),
    PENDING_UPDATE("pending_update"),
    PENDING_DELETE("pending_delete"),
    CONFLICT("conflict");

    companion object {
        fun from(raw: String?) = entries.firstOrNull { it.raw == raw || it.name == raw } ?: SYNCED
    }
}

data class SeqraTask(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val module: String,
    val owner: String = "我",
    val startDate: String? = SeqraDateFormats.day.format(LocalDate.now()),
    val dueDate: String? = SeqraDateFormats.day.format(LocalDate.now()),
    val status: TaskStatus = TaskStatus.TODO,
    val priority: TaskPriority? = TaskPriority.MEDIUM,
    val progress: Int = status.defaultProgress,
    val note: String? = null,
    val updatedAt: String? = SeqraDateFormats.timestamp.format(Instant.now()),
    val noteColor: String = "paper",
    val createdAt: String? = SeqraDateFormats.timestamp.format(Instant.now()),
    val deletedAt: String? = null,
    val sortOrder: Double = 0.0,
    val version: Int = 1,
    val syncStatus: TaskSyncStatus = TaskSyncStatus.PENDING_CREATE,
    val lastModifiedBy: String = "android",
    val lastSyncedAt: String? = null,
)

val TaskStatus.defaultProgress: Int
    get() = when (this) {
        TaskStatus.TODO -> 0
        TaskStatus.PLANNING -> 25
        TaskStatus.IN_PROGRESS -> 60
        TaskStatus.DONE -> 100
    }

fun SeqraTask.needsPush(): Boolean {
    if (syncStatus != TaskSyncStatus.SYNCED || lastSyncedAt == null) return true
    val updated = SeqraDateFormats.parseInstant(updatedAt)
    val synced = SeqraDateFormats.parseInstant(lastSyncedAt)
    return updated > synced
}

fun SeqraTask.dueLocalDate(): LocalDate = SeqraDateFormats.parseDay(dueDate)

object SeqraDateFormats {
    val day: DateTimeFormatter = DateTimeFormatter.ISO_LOCAL_DATE
    val timestamp: DateTimeFormatter = DateTimeFormatter.ISO_INSTANT

    fun parseDay(value: String?): LocalDate {
        if (value.isNullOrBlank()) return LocalDate.now()
        return runCatching { LocalDate.parse(value.take(10), day) }.getOrDefault(LocalDate.now())
    }

    fun parseInstant(value: String?): Instant {
        if (value.isNullOrBlank()) return Instant.now()
        return runCatching { Instant.parse(value) }
            .recoverCatching { LocalDate.parse(value.take(10), day).atStartOfDay().toInstant(ZoneOffset.UTC) }
            .getOrDefault(Instant.now())
    }
}

object MockTasks {
    val tasks = listOf(
        SeqraTask(
            title = "梳理 Android 同步入口",
            module = "移动端",
            owner = "我",
            startDate = "2026-06-29",
            dueDate = "2026-07-03",
            status = TaskStatus.IN_PROGRESS,
            priority = TaskPriority.HIGH,
            progress = 60,
            note = "先把设置页入口、状态反馈和任务列表壳子跑顺。",
            syncStatus = TaskSyncStatus.SYNCED,
            lastModifiedBy = "desktop",
            lastSyncedAt = "2026-07-03T02:10:00Z",
        ),
        SeqraTask(
            title = "补齐配对电脑流程草图",
            module = "同步",
            owner = "产品",
            startDate = "2026-07-01",
            dueDate = "2026-07-04",
            status = TaskStatus.PLANNING,
            priority = TaskPriority.MEDIUM,
            progress = 25,
            note = "扫码和自动发现后续再接，当前保留可编辑电脑地址。",
            syncStatus = TaskSyncStatus.SYNCED,
            lastModifiedBy = "desktop",
            lastSyncedAt = "2026-07-03T02:10:00Z",
        ),
        SeqraTask(
            title = "确认 Android 端视觉基线",
            module = "视觉",
            owner = "设计",
            startDate = "2026-07-02",
            dueDate = "2026-07-05",
            status = TaskStatus.TODO,
            priority = TaskPriority.MEDIUM,
            progress = 0,
            note = "浅色优先，大圆角卡片，后续再精修 flatglass。",
            syncStatus = TaskSyncStatus.SYNCED,
            lastModifiedBy = "desktop",
            lastSyncedAt = "2026-07-03T02:10:00Z",
        ),
        SeqraTask(
            title = "整理回收站展示字段",
            module = "数据",
            owner = "我",
            startDate = "2026-07-03",
            dueDate = "2026-07-08",
            status = TaskStatus.DONE,
            priority = TaskPriority.LOW,
            progress = 100,
            note = "本轮只显示数量，详情页后续补。",
            deletedAt = null,
            syncStatus = TaskSyncStatus.SYNCED,
            lastModifiedBy = "desktop",
            lastSyncedAt = "2026-07-03T02:10:00Z",
        ),
    )
}
