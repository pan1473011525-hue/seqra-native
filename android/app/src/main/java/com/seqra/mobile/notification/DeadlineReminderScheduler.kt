package com.seqra.mobile.notification

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.seqra.mobile.data.local.NotificationPreferences
import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.data.model.SeqraDateFormats
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId

/** Keeps Android alarm state in sync with the repository's current task snapshot. */
class DeadlineReminderScheduler(
    private val context: Context,
    private val settingsDataStore: SettingsDataStore,
    private val notificationManager: SeqraNotificationManager = SeqraNotificationManager(context),
) {
    private val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    suspend fun sync(tasks: List<SeqraTask>, preferences: NotificationPreferences) {
        val eligible = if (preferences.deadlineEnabled) tasks.filter(::isEligible) else emptyList()
        val eligibleIds = eligible.map { it.id }.toSet()
        settingsDataStore.scheduledDeadlineTaskIds().minus(eligibleIds).forEach(::cancel)
        eligible.forEach(::schedule)
        settingsDataStore.saveScheduledDeadlineTaskIds(eligibleIds)
    }

    fun cancel(taskId: String) {
        alarmManager.cancel(pendingIntent(taskId, ""))
        notificationManager.cancelDeadlineReminder(taskId)
    }

    private fun schedule(task: SeqraTask) {
        val triggerAt = triggerAt(task.dueDate) ?: run { cancel(task.id); return }
        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent(task.id, task.title))
    }

    private fun pendingIntent(taskId: String, title: String): PendingIntent = PendingIntent.getBroadcast(
        context,
        taskId.hashCode(),
        Intent(context, DeadlineReminderReceiver::class.java)
            .setAction(DeadlineReminderReceiver.ACTION_REMIND)
            .putExtra(DeadlineReminderReceiver.EXTRA_TASK_ID, taskId)
            .putExtra(DeadlineReminderReceiver.EXTRA_TASK_TITLE, title),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun isEligible(task: SeqraTask): Boolean =
        task.deletedAt == null && task.status != TaskStatus.DONE && !task.dueDate.isNullOrBlank()

    private fun triggerAt(dueDate: String?): Long? = runCatching {
        val date = LocalDate.parse(dueDate, SeqraDateFormats.day)
        if (date.isBefore(LocalDate.now())) {
            null
        } else {
            val scheduled = LocalDateTime.of(date, LocalTime.of(9, 0))
                .atZone(ZoneId.systemDefault())
                .toInstant()
                .toEpochMilli()
            maxOf(scheduled, System.currentTimeMillis() + 60_000L)
        }
    }.getOrNull()
}
