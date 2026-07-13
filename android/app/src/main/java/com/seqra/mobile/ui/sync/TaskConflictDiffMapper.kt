package com.seqra.mobile.ui.sync

import com.seqra.mobile.data.model.SeqraTaskSnapshot

enum class TaskConflictDiffField(val label: String) {
    TITLE("标题"),
    MODULE("模块"),
    OWNER("负责人"),
    START_DATE("开始日期"),
    DUE_DATE("截止日期"),
    PRIORITY("优先级"),
    STATUS("状态"),
    NOTE_COLOR("卡片颜色"),
    NOTE("备注"),
}

data class TaskConflictDiff(
    val field: TaskConflictDiffField,
    val localValue: String?,
    val remoteValue: String?,
) {
    val label: String get() = this.field.label
}

object TaskConflictDiffMapper {
    fun map(
        localTaskSnapshot: SeqraTaskSnapshot,
        remoteTaskSnapshot: SeqraTaskSnapshot?,
    ): List<TaskConflictDiff> {
        if (remoteTaskSnapshot == null) return emptyList()
        return listOf(
            diff(TaskConflictDiffField.TITLE, localTaskSnapshot.title, remoteTaskSnapshot.title),
            diff(TaskConflictDiffField.MODULE, localTaskSnapshot.module, remoteTaskSnapshot.module),
            diff(TaskConflictDiffField.OWNER, localTaskSnapshot.owner, remoteTaskSnapshot.owner),
            diff(TaskConflictDiffField.START_DATE, localTaskSnapshot.startDate, remoteTaskSnapshot.startDate),
            diff(TaskConflictDiffField.DUE_DATE, localTaskSnapshot.dueDate, remoteTaskSnapshot.dueDate),
            diff(TaskConflictDiffField.PRIORITY, localTaskSnapshot.priority, remoteTaskSnapshot.priority),
            diff(TaskConflictDiffField.STATUS, localTaskSnapshot.status, remoteTaskSnapshot.status),
            diff(TaskConflictDiffField.NOTE_COLOR, localTaskSnapshot.noteColor, remoteTaskSnapshot.noteColor),
            diff(TaskConflictDiffField.NOTE, localTaskSnapshot.note, remoteTaskSnapshot.note),
        ).filterNotNull()
    }

    private fun diff(
        field: TaskConflictDiffField,
        localValue: String?,
        remoteValue: String?,
    ): TaskConflictDiff? = if (localValue != remoteValue) {
        TaskConflictDiff(field, localValue, remoteValue)
    } else {
        null
    }
}
